import CryptoKit
import Foundation

// MARK: - 1. 6-Digit Wrist Safety Code (`ShortSafetyCodeGenerator`)

/// Computes a human-glanceable 6-digit Short Authentication String (`123 456`)
/// canonically ordered across Watch and iPhone/Mac from both peers' `Ed25519` + `KEM` public key fingerprints.
public enum ShortSafetyCodeGenerator {
    public static func sixDigitCode(between deviceA: TrustedPeerDevice, and deviceB: TrustedPeerDevice) -> String {
        let full = SafetyNumberGenerator.safetyNumber(between: deviceA, and: deviceB)
        var hasher = SHA256()
        hasher.update(data: Data("CURIO-WATCH-SAS-V1:".utf8))
        hasher.update(data: Data(full.utf8))
        let digest = Array(hasher.finalize())
        let rawVal: UInt32 =
            (UInt32(digest[0]) << 24) |
            (UInt32(digest[1]) << 16) |
            (UInt32(digest[2]) << 8) |
            UInt32(digest[3])
        let sixDigits = rawVal % 1_000_000
        let high = sixDigits / 1_000
        let low = sixDigits % 1_000
        return String(format: "%03u %03u", high, low)
    }
}

// MARK: - 2. Sealed Companion Config Box (`WatchCompanionConfigPayload`)

/// Synced companion settings (Wrist Workflow Presets, Opt-in Health Mappings, and Watch-Pinned Collection IDs).
/// Always transmitted inside a forward-secret `PaddedSealedEnvelope` so `WCSession` / CloudKit never see plaintext config.
public struct WatchCompanionConfigPayload: Codable, Hashable, Sendable {
    public var updatedAt: Date
    public var pinnedCollectionIDs: [UUID]
    public var workflows: [WatchWorkflowPreset]
    public var healthMappings: [WatchHealthCollectionMapping]

    public init(
        updatedAt: Date = Date(),
        pinnedCollectionIDs: [UUID] = [],
        workflows: [WatchWorkflowPreset] = [],
        healthMappings: [WatchHealthCollectionMapping] = []
    ) {
        self.updatedAt = updatedAt
        self.pinnedCollectionIDs = pinnedCollectionIDs
        self.workflows = workflows
        self.healthMappings = healthMappings
    }

    public func seal(using keyring: CurioSyncKeyring) throws -> PaddedSealedEnvelope {
        let encoded = try JSONEncoder().encode(self)
        return try PaddedSealedEnvelope.seal(plaintextJSON: encoded, using: keyring)
    }

    public static func open(_ envelope: PaddedSealedEnvelope, using keyring: CurioSyncKeyring) throws -> WatchCompanionConfigPayload {
        let clear = try envelope.open(using: keyring)
        return try JSONDecoder().decode(WatchCompanionConfigPayload.self, from: clear)
    }
}

// MARK: - 3. Zero-Plaintext `WCSession` Binary Wire Frame (`WatchWireFrame`)

/// Binary wire frame exchanged over `WCSession.sendMessageData` / `transferUserInfo(["curio_frame": Data])`.
/// Contains strictly cryptographic pairing handshakes and forward-secret `PaddedSealedEnvelope` ciphertexts.
public struct WatchWireFrame: Codable, Sendable {
    public static let userInfoEnvelopeKey = "curio_frame"

    public enum Kind: String, Codable, Sendable {
        /// Watch asks paired iPhone for an ephemeral pairing offer so user can confirm the 6-digit SAS code.
        case requestPairingOffer
        /// iPhone replies with a fresh `OfflinePairingOfferToken` (`QRPairingSessionDescriptor` + host `TrustedPeerDevice`).
        case pairingOffer
        /// Watch submits signed `DevicePairingJoinRequest` after displaying/verifying the 6-digit SAS code.
        case joinRequest
        /// iPhone approves Watch and delivers post-quantum `SyncEpochGrantEnvelope` + initial `PaddedSealedEnvelope`.
        case joinGrant
        /// Bidirectional delta sync carrying ratcheted `PaddedSealedEnvelope` + optional sealed `WatchCompanionConfigPayload`.
        case syncEnvelope
        /// Sync acknowledgement + optional reverse delta `PaddedSealedEnvelope`.
        case syncAck
        /// Sanitized transport/pairing error string.
        case errorText
    }

    public var kind: Kind
    public var requesterDevice: TrustedPeerDevice?
    public var pairingOffer: OfflinePairingOfferToken?
    public var joinRequest: DevicePairingJoinRequest?
    public var joinGrant: SyncEpochGrantEnvelope?
    public var syncEnvelope: PaddedSealedEnvelope?
    public var companionConfigEnvelope: PaddedSealedEnvelope?
    public var message: String?

    public init(
        kind: Kind,
        requesterDevice: TrustedPeerDevice? = nil,
        pairingOffer: OfflinePairingOfferToken? = nil,
        joinRequest: DevicePairingJoinRequest? = nil,
        joinGrant: SyncEpochGrantEnvelope? = nil,
        syncEnvelope: PaddedSealedEnvelope? = nil,
        companionConfigEnvelope: PaddedSealedEnvelope? = nil,
        message: String? = nil
    ) {
        self.kind = kind
        self.requesterDevice = requesterDevice
        self.pairingOffer = pairingOffer
        self.joinRequest = joinRequest
        self.joinGrant = joinGrant
        self.syncEnvelope = syncEnvelope
        self.companionConfigEnvelope = companionConfigEnvelope
        self.message = message
    }

    public func encodeData() throws -> Data {
        try JSONEncoder().encode(self)
    }

    public static func decodeData(_ data: Data) throws -> WatchWireFrame {
        try JSONDecoder().decode(WatchWireFrame.self, from: data)
    }
}

// MARK: - 4. Deterministic Watch ↔ iPhone Encrypted Sync Endpoint (`WatchSyncEndpointProcessor`)

/// Transport-agnostic processor shared by `IOSWatchSessionBridge` (host) and `WatchSessionClient` (Watch companion).
/// Guarantees Watch peers never emit or store full-resolution original media blobs (`includeFullOriginals = false`).
public final class WatchSyncEndpointProcessor: @unchecked Sendable {
    public let coordinator: CurioSyncCoordinator
    public let isWatchEndpoint: Bool

    /// Optional hook allowing iPhone to require interactive user confirmation of the 6-digit SAS code before granting keys.
    public var shouldAutoApproveJoinRequest: (@Sendable (DevicePairingJoinRequest, String) -> Bool)?
    public var onCompanionConfigReceived: (@Sendable (WatchCompanionConfigPayload) -> Void)?
    public var provideOutboundCompanionConfig: (@Sendable () -> WatchCompanionConfigPayload?)?
    public var onSyncApplied: (@Sendable () -> Void)?

    public init(coordinator: CurioSyncCoordinator, isWatchEndpoint: Bool) {
        self.coordinator = coordinator
        self.isWatchEndpoint = isWatchEndpoint
    }

    /// Processes an incoming `WatchWireFrame` (as raw `Data`) and returns an optional response frame (`Data`).
    public func handleInboundFrameData(_ rawData: Data) -> Data? {
        guard let frame = try? WatchWireFrame.decodeData(rawData),
              let reply = processFrame(frame) else {
            return nil
        }
        return try? reply.encodeData()
    }

    public func processFrame(_ frame: WatchWireFrame) -> WatchWireFrame? {
        do {
            switch frame.kind {
            case .requestPairingOffer:
                let (desc, _) = try coordinator.keyring.createPairingSession(ttlSeconds: 300)
                let offer = OfflinePairingOfferToken(
                    descriptor: desc,
                    hostDevice: coordinator.keyring.localDeviceDescriptor
                )
                return WatchWireFrame(kind: .pairingOffer, pairingOffer: offer)

            case .pairingOffer:
                return nil

            case .joinRequest:
                guard let req = frame.joinRequest else {
                    return WatchWireFrame(kind: .errorText, message: "Missing Watch pairing join request.")
                }
                let sas = ShortSafetyCodeGenerator.sixDigitCode(
                    between: coordinator.keyring.localDeviceDescriptor,
                    and: req.joinerDevice
                )
                if let gate = shouldAutoApproveJoinRequest, !gate(req, sas) {
                    return WatchWireFrame(
                        kind: .errorText,
                        message: "Confirm pairing code \(sas) on your iPhone to finish linking Apple Watch."
                    )
                }
                let grant = try coordinator.keyring.approveJoinRequest(
                    req,
                    vaultKeyManager: coordinator.vaultKeyManager
                )
                let initialEnv = try? coordinator.produceOutboundEnvelopeIfNeeded(includeFullOriginals: false)
                let configEnv = try? provideOutboundCompanionConfig?()?.seal(using: coordinator.keyring)
                onSyncApplied?()
                return WatchWireFrame(
                    kind: .joinGrant,
                    joinGrant: grant,
                    syncEnvelope: initialEnv,
                    companionConfigEnvelope: configEnv
                )

            case .joinGrant:
                return nil

            case .syncEnvelope:
                if let env = frame.syncEnvelope {
                    try applyEnvelopeSafely(env)
                }
                if let cfgEnv = frame.companionConfigEnvelope,
                   let cfg = try? WatchCompanionConfigPayload.open(cfgEnv, using: coordinator.keyring) {
                    onCompanionConfigReceived?(cfg)
                }
                let replyEnv = try? coordinator.produceOutboundEnvelopeIfNeeded(includeFullOriginals: false)
                let replyCfg = (!isWatchEndpoint)
                    ? (try? provideOutboundCompanionConfig?()?.seal(using: coordinator.keyring))
                    : nil
                onSyncApplied?()
                return WatchWireFrame(
                    kind: .syncAck,
                    syncEnvelope: replyEnv,
                    companionConfigEnvelope: replyCfg
                )

            case .syncAck:
                var didApply = false
                if let env = frame.syncEnvelope {
                    try applyEnvelopeSafely(env)
                    didApply = true
                }
                if let cfgEnv = frame.companionConfigEnvelope,
                   let cfg = try? WatchCompanionConfigPayload.open(cfgEnv, using: coordinator.keyring) {
                    onCompanionConfigReceived?(cfg)
                    didApply = true
                }
                if didApply {
                    onSyncApplied?()
                }
                return nil

            case .errorText:
                return nil
            }
        } catch {
            ZeroTelemetryDiagnostics.shared.record(
                severity: .warning,
                subsystem: "WatchSyncBridge",
                code: "WATCH_FRAME_ERR",
                summary: error.localizedDescription
            )
            return WatchWireFrame(kind: .errorText, message: error.localizedDescription)
        }
    }

    /// Builds an outbound `syncEnvelope` wire frame suitable for `WCSession.sendMessageData` or `transferUserInfo`.
    public func makeOutboundSyncFrame() throws -> WatchWireFrame {
        let env = try coordinator.produceOutboundEnvelopeIfNeeded(includeFullOriginals: false)
        let cfgEnv = (!isWatchEndpoint)
            ? (try? provideOutboundCompanionConfig?()?.seal(using: coordinator.keyring))
            : nil
        return WatchWireFrame(
            kind: .syncEnvelope,
            syncEnvelope: env,
            companionConfigEnvelope: cfgEnv
        )
    }

    private func applyEnvelopeSafely(_ env: PaddedSealedEnvelope) throws {
        do {
            try coordinator.applyInboundEnvelope(
                env,
                allowOriginalMediaWrite: isWatchEndpoint ? false : nil
            )
        } catch CurioSyncError.replayOrDuplicateStep {
            // Safe idempotent skip when WCSession delivers both live message and queued transferUserInfo
        }
    }
}
