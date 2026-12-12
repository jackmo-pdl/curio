import Compression
import CryptoKit
import Foundation
import Network

// MARK: - Sync Errors & Configuration

public enum CurioSyncError: LocalizedError, Sendable, Equatable {
    case invalidPairingURI
    case pairingExpiredOrUnknown
    case fingerprintMismatch
    case invalidOpticalProof
    case invalidSignature
    case kemFailure
    case untrustedOrRevokedSender(UUID)
    case staleOrUnknownEpoch(UInt64)
    case replayOrDuplicateStep(UInt64)
    case envelopeTamperedOrCorrupted
    case vaultLockedCannotExportSecrets
    case transportError(String)

    public var errorDescription: String? {
        switch self {
        case .invalidPairingURI:
            return "Invalid Curio device-linking QR code or pairing token."
        case .pairingExpiredOrUnknown:
            return "This QR pairing code has expired. Generate a fresh code and scan again."
        case .fingerprintMismatch:
            return "Cryptographic public-key fingerprint mismatch (potential network interception blocked)."
        case .invalidOpticalProof:
            return "QR optical authentication proof failed."
        case .invalidSignature:
            return "Device Ed25519 signature verification failed."
        case .kemFailure:
            return "Post-quantum key encapsulation failed."
        case .untrustedOrRevokedSender:
            return "Rejected sync envelope from an unlinked or revoked device."
        case .staleOrUnknownEpoch(let ep):
            return "Sync envelope belongs to an outdated key epoch (\(ep))."
        case .replayOrDuplicateStep(let step):
            return "Ignored already-processed ratchet step (\(step))."
        case .envelopeTamperedOrCorrupted:
            return "Sealed sync envelope failed authentication or integrity verification."
        case .vaultLockedCannotExportSecrets:
            return "Unlock your Curio vault first before linking a new device."
        case .transportError(let msg):
            return "Sync transport error: \(msg)"
        }
    }
}

/// User-configurable sync preferences (local P2P allowed even while Internet Offline Mode is ON).
public final class CurioSyncSettings: @unchecked Sendable {
    public static let shared = CurioSyncSettings()

    private let lock = NSLock()
    private let defaults: UserDefaults

    private enum Keys {
        static let localP2PEnabled = "curio.sync.localP2PEnabled"
        static let encryptedICloudRelayEnabled = "curio.sync.encryptedICloudRelayEnabled"
        static let iCloudRelayBookmark = "curio.sync.iCloudRelayBookmarkData"
        static let iCloudRelayDisplayPath = "curio.sync.iCloudRelayFolderDisplayPath"
        static let downloadOriginalsAuto = "curio.sync.downloadOriginalsAutomatically"
        static let blindMailboxPath = "curio.sync.blindMailboxDirectoryPath"
        static let blindMailboxBookmark = "curio.sync.blindMailboxBookmarkData"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var isLocalPeerSyncEnabled: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            if defaults.object(forKey: Keys.localP2PEnabled) == nil {
                #if os(watchOS)
                return false
                #else
                return true
                #endif
            }
            return defaults.bool(forKey: Keys.localP2PEnabled)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.localP2PEnabled)
            lock.unlock()
        }
    }

    /// Opt-in 1-click Zero-Knowledge Encrypted iCloud Relay (`false` by default; requires Offline Mode to be OFF).
    public var isEncryptediCloudRelayEnabled: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            return defaults.bool(forKey: Keys.encryptedICloudRelayEnabled)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.encryptedICloudRelayEnabled)
            lock.unlock()
        }
    }

    public var iCloudRelayBookmarkData: Data? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return defaults.data(forKey: Keys.iCloudRelayBookmark)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.iCloudRelayBookmark)
            lock.unlock()
        }
    }

    public var iCloudRelayFolderDisplayPath: String? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return defaults.string(forKey: Keys.iCloudRelayDisplayPath)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.iCloudRelayDisplayPath)
            lock.unlock()
        }
    }

    public var downloadOriginalsAutomatically: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            if defaults.object(forKey: Keys.downloadOriginalsAuto) == nil {
                #if os(watchOS)
                return false
                #else
                return true
                #endif
            }
            return defaults.bool(forKey: Keys.downloadOriginalsAuto)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.downloadOriginalsAuto)
            lock.unlock()
        }
    }

    public var blindMailboxDirectoryPath: String? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return defaults.string(forKey: Keys.blindMailboxPath)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.blindMailboxPath)
            lock.unlock()
        }
    }

    public var blindMailboxBookmarkData: Data? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return defaults.data(forKey: Keys.blindMailboxBookmark)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.blindMailboxBookmark)
            lock.unlock()
        }
    }
}

// MARK: - 1. Hybrid Post-Quantum KEM (`XWingMLKEM768X25519` + `X25519` Fallback)

public enum SyncKEMAlgorithm: String, Codable, Sendable {
    case xwingMLKEM768X25519 = "XWing-MLKEM768-X25519"
    case x25519HKDF = "X25519-HKDF"
}

public enum HybridPostQuantumKEM {
    public static var preferredAlgorithm: SyncKEMAlgorithm {
        if #available(macOS 26.0, iOS 26.0, watchOS 26.0, *) {
            return .xwingMLKEM768X25519
        } else {
            return .x25519HKDF
        }
    }

    public static func generateKeyPair(algorithm: SyncKEMAlgorithm = preferredAlgorithm) throws -> (privateKeyRep: Data, publicKeyRaw: Data, algorithm: SyncKEMAlgorithm) {
        switch algorithm {
        case .xwingMLKEM768X25519:
            if #available(macOS 26.0, iOS 26.0, watchOS 26.0, *) {
                let priv = try XWingMLKEM768X25519.PrivateKey.generate()
                return (priv.integrityCheckedRepresentation, priv.publicKey.rawRepresentation, .xwingMLKEM768X25519)
            }
            fallthrough
        case .x25519HKDF:
            let priv = Curve25519.KeyAgreement.PrivateKey()
            return (priv.rawRepresentation, priv.publicKey.rawRepresentation, .x25519HKDF)
        }
    }

    public static func encapsulate(
        to peerPublicKeyRaw: Data,
        algorithm: SyncKEMAlgorithm
    ) throws -> (sharedSecret: SymmetricKey, encapsulated: Data) {
        switch algorithm {
        case .xwingMLKEM768X25519:
            if #available(macOS 26.0, iOS 26.0, watchOS 26.0, *) {
                let pub = try XWingMLKEM768X25519.PublicKey(rawRepresentation: peerPublicKeyRaw)
                let res = try pub.encapsulate()
                return (res.sharedSecret, res.encapsulated)
            }
            throw CurioSyncError.kemFailure
        case .x25519HKDF:
            let peerPub = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: peerPublicKeyRaw)
            let ephPriv = Curve25519.KeyAgreement.PrivateKey()
            let dh = try ephPriv.sharedSecretFromKeyAgreement(with: peerPub)
            let derived = dh.hkdfDerivedSymmetricKey(
                using: SHA256.self,
                salt: Data("curio.kem.x25519.salt.v1".utf8),
                sharedInfo: ephPriv.publicKey.rawRepresentation + peerPublicKeyRaw,
                outputByteCount: 32
            )
            return (derived, ephPriv.publicKey.rawRepresentation)
        }
    }

    public static func decapsulate(
        encapsulated: Data,
        privateKeyRep: Data,
        publicKeyRaw: Data,
        algorithm: SyncKEMAlgorithm
    ) throws -> SymmetricKey {
        switch algorithm {
        case .xwingMLKEM768X25519:
            if #available(macOS 26.0, iOS 26.0, watchOS 26.0, *) {
                let priv = try XWingMLKEM768X25519.PrivateKey(integrityCheckedRepresentation: privateKeyRep)
                return try priv.decapsulate(encapsulated)
            }
            throw CurioSyncError.kemFailure
        case .x25519HKDF:
            let priv = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: privateKeyRep)
            let ephPub = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: encapsulated)
            let dh = try priv.sharedSecretFromKeyAgreement(with: ephPub)
            return dh.hkdfDerivedSymmetricKey(
                using: SHA256.self,
                salt: Data("curio.kem.x25519.salt.v1".utf8),
                sharedInfo: encapsulated + publicKeyRaw,
                outputByteCount: 32
            )
        }
    }
}

// MARK: - 2. Device Identity & Signal-Style 60-Digit Safety Numbers

public struct TrustedPeerDevice: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID { deviceID }
    public var deviceID: UUID
    public var deviceName: String
    public var platform: String
    public var ed25519PublicKey: Data
    public var kemAlgorithm: SyncKEMAlgorithm
    public var kemPublicKey: Data
    public var linkedAt: Date
    public var lastSyncedAt: Date?

    public init(
        deviceID: UUID,
        deviceName: String,
        platform: String,
        ed25519PublicKey: Data,
        kemAlgorithm: SyncKEMAlgorithm,
        kemPublicKey: Data,
        linkedAt: Date = Date(),
        lastSyncedAt: Date? = nil
    ) {
        self.deviceID = deviceID
        self.deviceName = deviceName
        self.platform = platform
        self.ed25519PublicKey = ed25519PublicKey
        self.kemAlgorithm = kemAlgorithm
        self.kemPublicKey = kemPublicKey
        self.linkedAt = linkedAt
        self.lastSyncedAt = lastSyncedAt
    }

    /// Cryptographic commitment `SHA256(deviceID || ed25519PublicKey || kemPublicKey)` embedded in QR codes.
    public var publicKeyFingerprint: Data {
        var hasher = SHA256()
        hasher.update(data: Data(deviceID.uuidString.uppercased().utf8))
        hasher.update(data: ed25519PublicKey)
        hasher.update(data: kemPublicKey)
        return Data(hasher.finalize())
    }
}

/// Computes Signal-style iterated-SHA512 60-digit Safety Numbers (12 groups of 5 digits)
/// sorted canonically so both Mac and iPhone display the exact same verification number.
public enum SafetyNumberGenerator {
    private static let iterations = 5_200

    public static func safetyNumber(between deviceA: TrustedPeerDevice, and deviceB: TrustedPeerDevice) -> String {
        let halfA = thirtyDigitFingerprint(for: deviceA)
        let halfB = thirtyDigitFingerprint(for: deviceB)

        let ordered: [String]
        if deviceA.deviceID.uuidString.uppercased() <= deviceB.deviceID.uuidString.uppercased() {
            ordered = halfA + halfB
        } else {
            ordered = halfB + halfA
        }
        // Format as 3 rows of 4 five-digit groups (60 digits total)
        let rows = stride(from: 0, to: ordered.count, by: 4).map { idx in
            ordered[idx..<min(idx + 4, ordered.count)].joined(separator: " ")
        }
        return rows.joined(separator: "\n")
    }

    private static func thirtyDigitFingerprint(for device: TrustedPeerDevice) -> [String] {
        var identityMaterial = Data([0x00, 0x01]) // Version 1 tag
        identityMaterial.append(Data(device.deviceID.uuidString.uppercased().utf8))
        identityMaterial.append(device.ed25519PublicKey)
        identityMaterial.append(device.kemPublicKey)

        var digest = identityMaterial
        for _ in 0..<iterations {
            var h = SHA512()
            h.update(data: digest)
            h.update(data: identityMaterial)
            digest = Data(h.finalize())
        }

        let bytes = Array(digest)
        var groups: [String] = []
        groups.reserveCapacity(6)
        for chunkIndex in 0..<6 {
            let offset = chunkIndex * 5
            let val: UInt64 =
                (UInt64(bytes[offset]) << 32) |
                (UInt64(bytes[offset + 1]) << 24) |
                (UInt64(bytes[offset + 2]) << 16) |
                (UInt64(bytes[offset + 3]) << 8) |
                UInt64(bytes[offset + 4])
            groups.append(String(format: "%05llu", val % 100_000))
        }
        return groups
    }
}

// MARK: - 3. Optical QR Pairing Handshake & Forward-Secret Epoch / Ratchet Keyring

public struct QRPairingSessionDescriptor: Codable, Sendable, Equatable {
    public var sessionID: UUID
    public var hostDeviceID: UUID
    public var hostName: String
    public var hostFingerprintBase64URL: String
    public var opticalSecretBase64URL: String
    public var localHost: String?
    public var localPort: UInt16?
    public var expiresAt: Date

    /// Compact ~155-character URI rendered inside the QR code for instant iPhone camera scanning.
    public var qrURIString: String {
        var comps = URLComponents()
        comps.scheme = "curio-pair"
        comps.host = "v1"
        var items: [URLQueryItem] = [
            URLQueryItem(name: "sid", value: sessionID.uuidString),
            URLQueryItem(name: "hid", value: hostDeviceID.uuidString),
            URLQueryItem(name: "fp", value: hostFingerprintBase64URL),
            URLQueryItem(name: "sec", value: opticalSecretBase64URL),
            URLQueryItem(name: "name", value: hostName),
            URLQueryItem(name: "exp", value: String(Int64(expiresAt.timeIntervalSince1970)))
        ]
        if let localHost, !localHost.isEmpty {
            items.append(URLQueryItem(name: "h", value: localHost))
        }
        if let localPort, localPort > 0 {
            items.append(URLQueryItem(name: "p", value: String(localPort)))
        }
        comps.queryItems = items
        return comps.string ?? ""
    }

    public static func parse(qrURI: String) throws -> QRPairingSessionDescriptor {
        guard let comps = URLComponents(string: qrURI.trimmingCharacters(in: .whitespacesAndNewlines)),
              comps.scheme?.lowercased() == "curio-pair",
              comps.host?.lowercased() == "v1",
              let items = comps.queryItems else {
            throw CurioSyncError.invalidPairingURI
        }
        let dict = Dictionary(uniqueKeysWithValues: items.compactMap { item -> (String, String)? in
            guard let v = item.value else { return nil }
            return (item.name, v)
        })
        guard let sidStr = dict["sid"], let sid = UUID(uuidString: sidStr),
              let hidStr = dict["hid"], let hid = UUID(uuidString: hidStr),
              let fp = dict["fp"], !fp.isEmpty,
              let sec = dict["sec"], !sec.isEmpty,
              let expStr = dict["exp"], let expSec = Int64(expStr) else {
            throw CurioSyncError.invalidPairingURI
        }
        return QRPairingSessionDescriptor(
            sessionID: sid,
            hostDeviceID: hid,
            hostName: dict["name"] ?? "Mac",
            hostFingerprintBase64URL: fp,
            opticalSecretBase64URL: sec,
            localHost: dict["h"],
            localPort: dict["p"].flatMap { UInt16($0) },
            expiresAt: Date(timeIntervalSince1970: TimeInterval(expSec))
        )
    }
}

/// Self-contained offline pairing offer (for Simulator / Mac-to-Mac / air-gapped copy-paste pairing when not using LAN socket).
public struct OfflinePairingOfferToken: Codable, Sendable {
    public var descriptor: QRPairingSessionDescriptor
    public var hostDevice: TrustedPeerDevice

    public func encodeToken() throws -> String {
        let json = try JSONEncoder().encode(self)
        return "curio-offer://" + SyncBase64URL.encode(json)
    }

    public static func decodeToken(_ raw: String) throws -> OfflinePairingOfferToken {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("curio-offer://") else {
            throw CurioSyncError.invalidPairingURI
        }
        let b64 = String(trimmed.dropFirst("curio-offer://".count))
        guard let data = SyncBase64URL.decode(b64),
              let decoded = try? JSONDecoder().decode(OfflinePairingOfferToken.self, from: data) else {
            throw CurioSyncError.invalidPairingURI
        }
        return decoded
    }
}

public struct DevicePairingJoinRequest: Codable, Sendable {
    public var sessionID: UUID
    public var expectedHostFingerprint: Data
    public var joinerDevice: TrustedPeerDevice
    public var opticalHMACProof: Data
    public var ed25519Signature: Data

    public func encodeToken() throws -> String {
        let json = try JSONEncoder().encode(self)
        return "curio-join://" + SyncBase64URL.encode(json)
    }

    public static func decodeToken(_ raw: String) throws -> DevicePairingJoinRequest {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("curio-join://"),
              let data = SyncBase64URL.decode(String(trimmed.dropFirst("curio-join://".count))),
              let req = try? JSONDecoder().decode(DevicePairingJoinRequest.self, from: data) else {
            throw CurioSyncError.invalidPairingURI
        }
        return req
    }
}

public struct SyncEpochGrantPayload: Codable, Sendable {
    public var epochNumber: UInt64
    public var syncRootKeyData: Data
    public var vaultRecoveryKey: String?
    public var vaultRawDEK: Data?
    public var trustedPeers: [TrustedPeerDevice]
}

public struct SyncEpochGrantEnvelope: Codable, Sendable {
    public var sessionID: UUID
    public var recipientDeviceID: UUID
    public var hostDevice: TrustedPeerDevice
    public var kemAlgorithm: SyncKEMAlgorithm
    public var kemEncapsulatedKey: Data
    public var sealedPayload: Data
    public var hostEd25519Signature: Data

    public func encodeToken() throws -> String {
        let json = try JSONEncoder().encode(self)
        return "curio-grant://" + SyncBase64URL.encode(json)
    }

    public static func decodeToken(_ raw: String) throws -> SyncEpochGrantEnvelope {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("curio-grant://"),
              let data = SyncBase64URL.decode(String(trimmed.dropFirst("curio-grant://".count))),
              let env = try? JSONDecoder().decode(SyncEpochGrantEnvelope.self, from: data) else {
            throw CurioSyncError.invalidPairingURI
        }
        return env
    }
}

/// Post-Quantum wrapped epoch rotation notice issued to remaining trusted peers when a device is unlinked/revoked.
public struct EpochRotationEnvelope: Codable, Sendable {
    public var newEpochNumber: UInt64
    public var senderDeviceID: UUID
    public var recipientDeviceID: UUID
    public var revokedDeviceID: UUID
    public var kemAlgorithm: SyncKEMAlgorithm
    public var kemEncapsulatedKey: Data
    public var sealedNewRootKey: Data
    public var senderEd25519Signature: Data
}

private struct PersistedSyncKeyringState: Codable, Sendable {
    var localDeviceID: UUID
    var localDeviceName: String
    var localPlatform: String
    var ed25519PrivateKeyRaw: Data
    var ed25519PublicKeyRaw: Data
    var kemAlgorithm: SyncKEMAlgorithm
    var kemPrivateKeyRep: Data
    var kemPublicKeyRaw: Data

    var epochNumber: UInt64
    var syncRootKeyData: Data
    var trustedPeers: [TrustedPeerDevice]

    // Per-sender forward-secret ratchet chain state: key = "\(epochNumber):\(senderDeviceID.uuidString)"
    var senderNextStep: UInt64
    var senderChainKeyData: Data?
    var receiverNextStepByPeer: [String: UInt64]
    var receiverChainKeyByPeer: [String: Data]
    var skippedMessageKeys: [String: Data] // "\(epoch):\(senderUUID):\(step)" -> 32-byte one-time message key
    var lastExportedChangeSeq: Int64
}

/// Manages this device's hardware-bound `Ed25519` + `XWingMLKEM768X25519` keys, QR pairing sessions,
/// trusted peer list, epoch rotation, and forward-secret `HKDF-SHA256` ratchet chains.
public final class CurioSyncKeyring: @unchecked Sendable {
    private let secretStore: SecretStoreProtocol
    private let accountKey = "curio.sync.keyring.state.v1"
    private let defaultDeviceName: String?
    private let defaultPlatform: String?
    private let lock = NSLock()
    private var _state: PersistedSyncKeyringState?
    private var activePairingSecrets: [UUID: (opticalSecret: Data, expiresAt: Date)] = [:]

    /// Lazily resolves or provisions the local sync keyring only when Sync or Pairing is actually invoked,
    /// ensuring cold app startup never touches the macOS Keychain when Sync is off.
    private var state: PersistedSyncKeyringState {
        get {
            if let existing = _state {
                return existing
            }
            let resolved = (try? loadOrCreateInitialStateLocked()) ?? Self.makeFallbackEphemeralState(
                defaultDeviceName: defaultDeviceName,
                platform: defaultPlatform
            )
            _state = resolved
            return resolved
        }
        set {
            _state = newValue
        }
    }

    public init(
        secretStore: SecretStoreProtocol = KeychainSecretStore(),
        defaultDeviceName: String? = nil,
        platform: String? = nil
    ) throws {
        self.secretStore = secretStore
        self.defaultDeviceName = defaultDeviceName
        self.defaultPlatform = platform
        // Eagerly provision in-memory test stores; keep production Keychain 100% lazy until Sync/Pairing is used.
        if !(secretStore is KeychainSecretStore) {
            self._state = try loadOrCreateInitialStateLocked()
        }
    }

    private func loadOrCreateInitialStateLocked() throws -> PersistedSyncKeyringState {
        if secretStore.hasAccount(accountKey),
           let saved = try secretStore.readData(account: accountKey),
           let decoded = try? JSONDecoder().decode(PersistedSyncKeyringState.self, from: saved) {
            return decoded
        }
        let initial = try Self.makeFreshPersistedState(
            defaultDeviceName: defaultDeviceName,
            platform: defaultPlatform
        )
        try secretStore.writeData(try JSONEncoder().encode(initial), account: accountKey)
        return initial
    }

    private static func makeFreshPersistedState(
        defaultDeviceName: String?,
        platform: String?
    ) throws -> PersistedSyncKeyringState {
        let devID = UUID()
        let signingPriv = Curve25519.Signing.PrivateKey()
        let kem = try HybridPostQuantumKEM.generateKeyPair()
        let rootBytes = try PBKDF2KeyDerivator.randomSalt(byteCount: 32)
        let resolvedPlatform: String = platform ?? {
            #if os(macOS)
            return "macOS"
            #elseif os(watchOS)
            return "watchOS"
            #elseif os(iOS)
            return "iOS"
            #else
            return "Apple"
            #endif
        }()
        let fallbackHostName: String? = {
            #if os(macOS)
            return Host.current().localizedName
            #else
            return ProcessInfo.processInfo.hostName
            #endif
        }()
        let resolvedName = defaultDeviceName ?? fallbackHostName ?? resolvedPlatform

        return PersistedSyncKeyringState(
            localDeviceID: devID,
            localDeviceName: resolvedName,
            localPlatform: resolvedPlatform,
            ed25519PrivateKeyRaw: signingPriv.rawRepresentation,
            ed25519PublicKeyRaw: signingPriv.publicKey.rawRepresentation,
            kemAlgorithm: kem.algorithm,
            kemPrivateKeyRep: kem.privateKeyRep,
            kemPublicKeyRaw: kem.publicKeyRaw,
            epochNumber: 1,
            syncRootKeyData: rootBytes,
            trustedPeers: [],
            senderNextStep: 0,
            senderChainKeyData: nil,
            receiverNextStepByPeer: [:],
            receiverChainKeyByPeer: [:],
            skippedMessageKeys: [:],
            lastExportedChangeSeq: 0
        )
    }

    private static func makeFallbackEphemeralState(
        defaultDeviceName: String?,
        platform: String?
    ) -> PersistedSyncKeyringState {
        let signingPriv = Curve25519.Signing.PrivateKey()
        let fallbackKem = try! HybridPostQuantumKEM.generateKeyPair()
        return PersistedSyncKeyringState(
            localDeviceID: UUID(),
            localDeviceName: defaultDeviceName ?? "Mac",
            localPlatform: platform ?? "macOS",
            ed25519PrivateKeyRaw: signingPriv.rawRepresentation,
            ed25519PublicKeyRaw: signingPriv.publicKey.rawRepresentation,
            kemAlgorithm: fallbackKem.algorithm,
            kemPrivateKeyRep: fallbackKem.privateKeyRep,
            kemPublicKeyRaw: fallbackKem.publicKeyRaw,
            epochNumber: 1,
            syncRootKeyData: Data(repeating: 0, count: 32),
            trustedPeers: [],
            senderNextStep: 0,
            senderChainKeyData: nil,
            receiverNextStepByPeer: [:],
            receiverChainKeyByPeer: [:],
            skippedMessageKeys: [:],
            lastExportedChangeSeq: 0
        )
    }

    public var localDeviceDescriptor: TrustedPeerDevice {
        lock.lock()
        defer { lock.unlock() }
        return makeLocalDescriptorLocked()
    }

    public var trustedPeers: [TrustedPeerDevice] {
        lock.lock()
        defer { lock.unlock() }
        if _state == nil && !secretStore.hasAccount(accountKey) {
            return []
        }
        return state.trustedPeers
    }

    public var currentEpochNumber: UInt64 {
        lock.lock()
        defer { lock.unlock() }
        if _state == nil && !secretStore.hasAccount(accountKey) {
            return 1
        }
        return state.epochNumber
    }

    public var lastExportedChangeSeq: Int64 {
        get {
            lock.lock()
            defer { lock.unlock() }
            if _state == nil && !secretStore.hasAccount(accountKey) {
                return 0
            }
            return state.lastExportedChangeSeq
        }
        set {
            lock.lock()
            state.lastExportedChangeSeq = newValue
            try? persistLocked()
            lock.unlock()
        }
    }

    public func safetyNumber(with peer: TrustedPeerDevice) -> String {
        SafetyNumberGenerator.safetyNumber(between: localDeviceDescriptor, and: peer)
    }

    // MARK: Step 1 (Host Mac) — Create QR Pairing Session

    public func createPairingSession(
        localHost: String? = nil,
        localPort: UInt16? = nil,
        ttlSeconds: TimeInterval = 300
    ) throws -> (descriptor: QRPairingSessionDescriptor, offlineOfferToken: String) {
        lock.lock()
        defer { lock.unlock() }

        let sessionID = UUID()
        let opticalSecret = try PBKDF2KeyDerivator.randomSalt(byteCount: 32)
        let localDesc = makeLocalDescriptorLocked()
        let expires = Date().addingTimeInterval(ttlSeconds)
        activePairingSecrets[sessionID] = (opticalSecret, expires)

        let descriptor = QRPairingSessionDescriptor(
            sessionID: sessionID,
            hostDeviceID: localDesc.deviceID,
            hostName: localDesc.deviceName,
            hostFingerprintBase64URL: SyncBase64URL.encode(localDesc.publicKeyFingerprint),
            opticalSecretBase64URL: SyncBase64URL.encode(opticalSecret),
            localHost: localHost,
            localPort: localPort,
            expiresAt: expires
        )
        let offer = try OfflinePairingOfferToken(descriptor: descriptor, hostDevice: localDesc).encodeToken()
        return (descriptor, offer)
    }

    // MARK: Step 2 (Joining iPhone / Second Mac) — Build Signed + Optical-HMAC Join Request

    public func buildJoinRequest(from descriptor: QRPairingSessionDescriptor) throws -> DevicePairingJoinRequest {
        guard descriptor.expiresAt > Date() else {
            throw CurioSyncError.pairingExpiredOrUnknown
        }
        guard let hostFP = SyncBase64URL.decode(descriptor.hostFingerprintBase64URL),
              let opticalSecret = SyncBase64URL.decode(descriptor.opticalSecretBase64URL),
              hostFP.count == 32, opticalSecret.count == 32 else {
            throw CurioSyncError.invalidPairingURI
        }

        lock.lock()
        defer { lock.unlock() }

        let joinerDesc = makeLocalDescriptorLocked()
        let transcript = Self.joinTranscript(
            sessionID: descriptor.sessionID,
            hostFingerprint: hostFP,
            joiner: joinerDesc
        )
        let mac = HMAC<SHA256>.authenticationCode(for: transcript, using: SymmetricKey(data: opticalSecret))
        let signingKey = try Curve25519.Signing.PrivateKey(rawRepresentation: state.ed25519PrivateKeyRaw)
        let sig = try signingKey.signature(for: transcript)

        return DevicePairingJoinRequest(
            sessionID: descriptor.sessionID,
            expectedHostFingerprint: hostFP,
            joinerDevice: joinerDesc,
            opticalHMACProof: Data(mac),
            ed25519Signature: sig
        )
    }

    // MARK: Step 3 (Host Mac) — Verify Optical Proof & Encapsulate Sync/Vault Keys via `XWingMLKEM768X25519`

    public func approveJoinRequest(
        _ request: DevicePairingJoinRequest,
        vaultKeyManager: CurioVaultKeyManager
    ) throws -> SyncEpochGrantEnvelope {
        lock.lock()
        defer { lock.unlock() }

        let now = Date()
        activePairingSecrets = activePairingSecrets.filter { $0.value.expiresAt > now }

        guard let session = activePairingSecrets.removeValue(forKey: request.sessionID) else {
            throw CurioSyncError.pairingExpiredOrUnknown
        }

        let localDesc = makeLocalDescriptorLocked()
        guard request.expectedHostFingerprint == localDesc.publicKeyFingerprint else {
            throw CurioSyncError.fingerprintMismatch
        }

        let transcript = Self.joinTranscript(
            sessionID: request.sessionID,
            hostFingerprint: localDesc.publicKeyFingerprint,
            joiner: request.joinerDevice
        )

        // Constant-time HMAC verification proving physical optical QR scan
        let isOpticalValid = HMAC<SHA256>.isValidAuthenticationCode(
            request.opticalHMACProof,
            authenticating: transcript,
            using: SymmetricKey(data: session.opticalSecret)
        )
        guard isOpticalValid else {
            throw CurioSyncError.invalidOpticalProof
        }

        // Verify joiner's Ed25519 identity signature
        let joinerPub = try Curve25519.Signing.PublicKey(rawRepresentation: request.joinerDevice.ed25519PublicKey)
        guard joinerPub.isValidSignature(request.ed25519Signature, for: transcript) else {
            throw CurioSyncError.invalidSignature
        }

        // Resolve vault key material so locked collections stay encrypted at rest on both devices
        let recoveryKey = try? vaultKeyManager.ensureProvisionedAndReadRecoveryKey()
        let rawDEK: Data? = vaultKeyManager.unlockedSymmetricKey?.withUnsafeBytes { Data($0) }

        // Register joiner as a trusted peer
        var updatedPeers = state.trustedPeers.filter { $0.deviceID != request.joinerDevice.deviceID }
        updatedPeers.append(request.joinerDevice)
        state.trustedPeers = updatedPeers
        // Reset our export cursor to 0 so the newly paired device receives initial snapshot sync!
        state.lastExportedChangeSeq = 0
        try persistLocked()

        var allClusterPeers = updatedPeers
        allClusterPeers.append(localDesc)

        let grantPayload = SyncEpochGrantPayload(
            epochNumber: state.epochNumber,
            syncRootKeyData: state.syncRootKeyData,
            vaultRecoveryKey: recoveryKey,
            vaultRawDEK: rawDEK,
            trustedPeers: allClusterPeers
        )
        let payloadJSON = try JSONEncoder().encode(grantPayload)

        // Post-Quantum Hybrid Key Encapsulation (`XWingMLKEM768X25519`) to Joiner's Public Key!
        let kemResult = try HybridPostQuantumKEM.encapsulate(
            to: request.joinerDevice.kemPublicKey,
            algorithm: request.joinerDevice.kemAlgorithm
        )
        let wrapKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: kemResult.sharedSecret,
            salt: session.opticalSecret,
            info: Data("curio.pairing.grant.wrap.v1:\(request.sessionID.uuidString)".utf8),
            outputByteCount: 32
        )
        let aad = Self.grantAAD(
            sessionID: request.sessionID,
            host: localDesc,
            recipientID: request.joinerDevice.deviceID,
            encapsulated: kemResult.encapsulated
        )
        let sealed = try AES.GCM.seal(payloadJSON, using: wrapKey, authenticating: aad)
        guard let combined = sealed.combined else {
            throw CurioSyncError.kemFailure
        }

        let hostSigning = try Curve25519.Signing.PrivateKey(rawRepresentation: state.ed25519PrivateKeyRaw)
        let hostSig = try hostSigning.signature(for: aad + combined)

        return SyncEpochGrantEnvelope(
            sessionID: request.sessionID,
            recipientDeviceID: request.joinerDevice.deviceID,
            hostDevice: localDesc,
            kemAlgorithm: request.joinerDevice.kemAlgorithm,
            kemEncapsulatedKey: kemResult.encapsulated,
            sealedPayload: combined,
            hostEd25519Signature: hostSig
        )
    }

    // MARK: Step 4 (Joining iPhone / Second Mac) — Verify Host & Decapsulate `XWingMLKEM768X25519` Grant

    public func acceptEpochGrant(
        _ envelope: SyncEpochGrantEnvelope,
        from descriptor: QRPairingSessionDescriptor,
        vaultKeyManager: CurioVaultKeyManager
    ) throws {
        guard let expectedHostFP = SyncBase64URL.decode(descriptor.hostFingerprintBase64URL),
              let opticalSecret = SyncBase64URL.decode(descriptor.opticalSecretBase64URL) else {
            throw CurioSyncError.invalidPairingURI
        }
        // Verify host's public keys match the QR code's cryptographic commitment!
        guard envelope.hostDevice.publicKeyFingerprint == expectedHostFP else {
            throw CurioSyncError.fingerprintMismatch
        }

        lock.lock()
        defer { lock.unlock() }

        guard envelope.recipientDeviceID == state.localDeviceID else {
            throw CurioSyncError.invalidSignature
        }

        let aad = Self.grantAAD(
            sessionID: envelope.sessionID,
            host: envelope.hostDevice,
            recipientID: state.localDeviceID,
            encapsulated: envelope.kemEncapsulatedKey
        )
        let hostPub = try Curve25519.Signing.PublicKey(rawRepresentation: envelope.hostDevice.ed25519PublicKey)
        guard hostPub.isValidSignature(envelope.hostEd25519Signature, for: aad + envelope.sealedPayload) else {
            throw CurioSyncError.invalidSignature
        }

        // Decapsulate post-quantum `XWingMLKEM768X25519` shared secret using our device-local private key
        let sharedSecret = try HybridPostQuantumKEM.decapsulate(
            encapsulated: envelope.kemEncapsulatedKey,
            privateKeyRep: state.kemPrivateKeyRep,
            publicKeyRaw: state.kemPublicKeyRaw,
            algorithm: state.kemAlgorithm
        )
        let wrapKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: sharedSecret,
            salt: opticalSecret,
            info: Data("curio.pairing.grant.wrap.v1:\(envelope.sessionID.uuidString)".utf8),
            outputByteCount: 32
        )

        let box = try AES.GCM.SealedBox(combined: envelope.sealedPayload)
        let clearJSON = try AES.GCM.open(box, using: wrapKey, authenticating: aad)
        let payload = try JSONDecoder().decode(SyncEpochGrantPayload.self, from: clearJSON)

        // Provision vault key locally on this device (stays ThisDeviceOnly Keychain / Face ID gated)
        if let rk = payload.vaultRecoveryKey {
            _ = try? vaultKeyManager.importRecoveryKey(rk)
        }

        state.epochNumber = payload.epochNumber
        state.syncRootKeyData = payload.syncRootKeyData
        state.senderNextStep = 0
        state.senderChainKeyData = nil
        state.receiverNextStepByPeer = [:]
        state.receiverChainKeyByPeer = [:]
        state.skippedMessageKeys = [:]
        state.lastExportedChangeSeq = 0

        let otherPeers = payload.trustedPeers.filter { $0.deviceID != state.localDeviceID }
        state.trustedPeers = otherPeers
        try persistLocked()
    }

    // MARK: Device Revocation & Post-Quantum Epoch Rotation

    /// Unlinks a device and rotates the workspace Sync Epoch Key, wrapping the new epoch key
    /// via `XWingMLKEM768X25519` exclusively for remaining trusted peers.
    public func unlinkPeerDevice(_ revokedDeviceID: UUID) throws -> [EpochRotationEnvelope] {
        lock.lock()
        defer { lock.unlock() }

        state.trustedPeers.removeAll { $0.deviceID == revokedDeviceID }
        state.epochNumber &+= 1
        state.syncRootKeyData = try PBKDF2KeyDerivator.randomSalt(byteCount: 32)
        state.senderNextStep = 0
        state.senderChainKeyData = nil
        state.receiverNextStepByPeer = [:]
        state.receiverChainKeyByPeer = [:]
        state.skippedMessageKeys = [:]
        try persistLocked()

        let signingPriv = try Curve25519.Signing.PrivateKey(rawRepresentation: state.ed25519PrivateKeyRaw)
        var notices: [EpochRotationEnvelope] = []

        for peer in state.trustedPeers {
            let kemRes = try HybridPostQuantumKEM.encapsulate(to: peer.kemPublicKey, algorithm: peer.kemAlgorithm)
            let wrapKey = HKDF<SHA256>.deriveKey(
                inputKeyMaterial: kemRes.sharedSecret,
                salt: Data("curio.epoch.rotate.salt.v1".utf8),
                info: Data("curio.epoch.rotate.v1:\(state.epochNumber):\(peer.deviceID.uuidString)".utf8),
                outputByteCount: 32
            )
            let aad = Data("curio.rot:\(state.epochNumber):\(state.localDeviceID.uuidString):\(peer.deviceID.uuidString):\(revokedDeviceID.uuidString)".utf8)
            let sealed = try AES.GCM.seal(state.syncRootKeyData, using: wrapKey, authenticating: aad)
            guard let combined = sealed.combined else { continue }
            let sig = try signingPriv.signature(for: aad + kemRes.encapsulated + combined)
            notices.append(
                EpochRotationEnvelope(
                    newEpochNumber: state.epochNumber,
                    senderDeviceID: state.localDeviceID,
                    recipientDeviceID: peer.deviceID,
                    revokedDeviceID: revokedDeviceID,
                    kemAlgorithm: peer.kemAlgorithm,
                    kemEncapsulatedKey: kemRes.encapsulated,
                    sealedNewRootKey: combined,
                    senderEd25519Signature: sig
                )
            )
        }
        return notices
    }

    public func applyEpochRotationNotice(_ notice: EpochRotationEnvelope) throws {
        lock.lock()
        defer { lock.unlock() }

        guard notice.recipientDeviceID == state.localDeviceID else { return }
        guard notice.newEpochNumber > state.epochNumber else { return }
        guard let senderPeer = state.trustedPeers.first(where: { $0.deviceID == notice.senderDeviceID }) else {
            throw CurioSyncError.untrustedOrRevokedSender(notice.senderDeviceID)
        }

        let aad = Data("curio.rot:\(notice.newEpochNumber):\(notice.senderDeviceID.uuidString):\(notice.recipientDeviceID.uuidString):\(notice.revokedDeviceID.uuidString)".utf8)
        let senderPub = try Curve25519.Signing.PublicKey(rawRepresentation: senderPeer.ed25519PublicKey)
        guard senderPub.isValidSignature(
            notice.senderEd25519Signature,
            for: aad + notice.kemEncapsulatedKey + notice.sealedNewRootKey
        ) else {
            throw CurioSyncError.invalidSignature
        }

        let ss = try HybridPostQuantumKEM.decapsulate(
            encapsulated: notice.kemEncapsulatedKey,
            privateKeyRep: state.kemPrivateKeyRep,
            publicKeyRaw: state.kemPublicKeyRaw,
            algorithm: state.kemAlgorithm
        )
        let wrapKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: ss,
            salt: Data("curio.epoch.rotate.salt.v1".utf8),
            info: Data("curio.epoch.rotate.v1:\(notice.newEpochNumber):\(state.localDeviceID.uuidString)".utf8),
            outputByteCount: 32
        )
        let box = try AES.GCM.SealedBox(combined: notice.sealedNewRootKey)
        let newRoot = try AES.GCM.open(box, using: wrapKey, authenticating: aad)
        guard newRoot.count == 32 else { throw CurioSyncError.kemFailure }

        state.trustedPeers.removeAll { $0.deviceID == notice.revokedDeviceID }
        state.epochNumber = notice.newEpochNumber
        state.syncRootKeyData = newRoot
        state.senderNextStep = 0
        state.senderChainKeyData = nil
        state.receiverNextStepByPeer = [:]
        state.receiverChainKeyByPeer = [:]
        state.skippedMessageKeys = [:]
        try persistLocked()
    }

    // MARK: Forward-Secret Symmetric Hash Ratchet (`HKDF-SHA256`)

    fileprivate func nextOutboundMessageKeyAndSign() throws -> (
        epoch: UInt64,
        senderID: UUID,
        step: UInt64,
        messageKey: SymmetricKey,
        blindIDKey: SymmetricKey,
        signingKey: Curve25519.Signing.PrivateKey
    ) {
        lock.lock()
        defer { lock.unlock() }

        let currentChain: Data
        if let existing = state.senderChainKeyData {
            currentChain = existing
        } else {
            currentChain = deriveInitialChainKey(epoch: state.epochNumber, senderID: state.localDeviceID)
        }

        let step = state.senderNextStep
        let (msgKeyData, nextChainData) = Self.ratchetStep(chainKey: currentChain, step: step)

        // Immediately overwrite spent chain key in keyring state for forward secrecy!
        state.senderChainKeyData = nextChainData
        state.senderNextStep = step &+ 1
        try persistLocked()

        let blindKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: state.syncRootKeyData),
            salt: Data("curio.blind.id.v1".utf8),
            info: Data("epoch:\(state.epochNumber)".utf8),
            outputByteCount: 32
        )
        let sigKey = try Curve25519.Signing.PrivateKey(rawRepresentation: state.ed25519PrivateKeyRaw)
        return (state.epochNumber, state.localDeviceID, step, SymmetricKey(data: msgKeyData), blindKey, sigKey)
    }

    fileprivate func consumeInboundMessageKey(
        epoch: UInt64,
        senderID: UUID,
        step: UInt64
    ) throws -> (messageKey: SymmetricKey, senderSigningPub: Curve25519.Signing.PublicKey) {
        lock.lock()
        defer { lock.unlock() }

        guard epoch == state.epochNumber else {
            throw CurioSyncError.staleOrUnknownEpoch(epoch)
        }
        guard let peerIndex = state.trustedPeers.firstIndex(where: { $0.deviceID == senderID }) else {
            throw CurioSyncError.untrustedOrRevokedSender(senderID)
        }
        let senderPub = try Curve25519.Signing.PublicKey(rawRepresentation: state.trustedPeers[peerIndex].ed25519PublicKey)

        let peerKey = "\(epoch):\(senderID.uuidString)"
        let skippedId = "\(epoch):\(senderID.uuidString):\(step)"

        if let skippedData = state.skippedMessageKeys.removeValue(forKey: skippedId) {
            state.trustedPeers[peerIndex].lastSyncedAt = Date()
            try persistLocked()
            return (SymmetricKey(data: skippedData), senderPub)
        }

        var expectedStep = state.receiverNextStepByPeer[peerKey] ?? 0
        guard step >= expectedStep else {
            throw CurioSyncError.replayOrDuplicateStep(step)
        }
        // Bound max skipped steps to prevent DoS
        guard step - expectedStep <= 64 else {
            throw CurioSyncError.envelopeTamperedOrCorrupted
        }

        var chain = state.receiverChainKeyByPeer[peerKey]
            ?? deriveInitialChainKey(epoch: epoch, senderID: senderID)

        while expectedStep < step {
            let (skippedMsg, nextChain) = Self.ratchetStep(chainKey: chain, step: expectedStep)
            state.skippedMessageKeys["\(epoch):\(senderID.uuidString):\(expectedStep)"] = skippedMsg
            chain = nextChain
            expectedStep &+= 1
        }

        let (targetMsgKey, finalNextChain) = Self.ratchetStep(chainKey: chain, step: step)
        state.receiverChainKeyByPeer[peerKey] = finalNextChain
        state.receiverNextStepByPeer[peerKey] = step &+ 1
        state.trustedPeers[peerIndex].lastSyncedAt = Date()

        // Trim skipped-key cache if needed
        if state.skippedMessageKeys.count > 128, let firstKey = state.skippedMessageKeys.keys.first {
            state.skippedMessageKeys.removeValue(forKey: firstKey)
        }
        try persistLocked()
        return (SymmetricKey(data: targetMsgKey), senderPub)
    }

    private func deriveInitialChainKey(epoch: UInt64, senderID: UUID) -> Data {
        let derived = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: state.syncRootKeyData),
            salt: Data("curio.ratchet.root.v1:\(epoch)".utf8),
            info: Data("sender:\(senderID.uuidString.uppercased())".utf8),
            outputByteCount: 32
        )
        return derived.withUnsafeBytes { Data($0) }
    }

    private static func ratchetStep(chainKey: Data, step: UInt64) -> (messageKey: Data, nextChainKey: Data) {
        let ikm = SymmetricKey(data: chainKey)
        let msg = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: ikm,
            salt: Data("curio.ratchet.step.v1".utf8),
            info: Data("msg:\(step)".utf8),
            outputByteCount: 32
        )
        let next = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: ikm,
            salt: Data("curio.ratchet.step.v1".utf8),
            info: Data("next:\(step)".utf8),
            outputByteCount: 32
        )
        return (msg.withUnsafeBytes { Data($0) }, next.withUnsafeBytes { Data($0) })
    }

    private func makeLocalDescriptorLocked() -> TrustedPeerDevice {
        TrustedPeerDevice(
            deviceID: state.localDeviceID,
            deviceName: state.localDeviceName,
            platform: state.localPlatform,
            ed25519PublicKey: state.ed25519PublicKeyRaw,
            kemAlgorithm: state.kemAlgorithm,
            kemPublicKey: state.kemPublicKeyRaw
        )
    }

    private func persistLocked() throws {
        let data = try JSONEncoder().encode(state)
        try secretStore.writeData(data, account: accountKey)
    }

    private static func joinTranscript(sessionID: UUID, hostFingerprint: Data, joiner: TrustedPeerDevice) -> Data {
        var d = Data("CURIO-PAIR-V1:".utf8)
        d.append(Data(sessionID.uuidString.uppercased().utf8))
        d.append(hostFingerprint)
        d.append(Data(joiner.deviceID.uuidString.uppercased().utf8))
        d.append(joiner.ed25519PublicKey)
        d.append(joiner.kemPublicKey)
        return d
    }

    private static func grantAAD(sessionID: UUID, host: TrustedPeerDevice, recipientID: UUID, encapsulated: Data) -> Data {
        var d = Data("CURIO-GRANT-V1:".utf8)
        d.append(Data(sessionID.uuidString.uppercased().utf8))
        d.append(host.publicKeyFingerprint)
        d.append(Data(recipientID.uuidString.uppercased().utf8))
        d.append(encapsulated)
        return d
    }
}

// MARK: - 4. Fixed-Bucket Padded "Sealed Envelopes" (`4 KB` / `64 KB` / `1 MB`)

public struct PaddedSealedEnvelope: Codable, Sendable, Equatable {
    public static let bucketSizes: [Int] = [4_096, 65_536, 1_048_576]

    public var blindedEnvelopeID: String
    public var epochNumber: UInt64
    public var senderDeviceID: UUID
    public var ratchetStep: UInt64
    public var paddedBucketSize: Int
    public var sealedCiphertext: Data
    public var senderSignature: Data

    /// Compresses, prefixes exact length, pads with CSPRNG bytes to a uniform bucket (`4 KB` / `64 KB` / `1 MB`),
    /// encrypts with the one-time ratcheted `AES-256-GCM` key, and assigns a blinded `HMAC` filename ID.
    public static func seal(plaintextJSON: Data, using keyring: CurioSyncKeyring) throws -> PaddedSealedEnvelope {
        let compressed = Self.compressLZFSE(plaintextJSON) ?? plaintextJSON
        let framedLength = 5 + compressed.count // 1 compression flag byte + 4-byte big-endian length + payload
        let targetBucket = selectBucketSize(for: framedLength)

        var paddedPlaintext = Data(capacity: targetBucket)
        let isCompressed: UInt8 = (compressed.count < plaintextJSON.count) ? 1 : 0
        let bodyBytes = isCompressed == 1 ? compressed : plaintextJSON
        let countU32 = UInt32(bodyBytes.count).bigEndian
        paddedPlaintext.append(isCompressed)
        withUnsafeBytes(of: countU32) { paddedPlaintext.append(contentsOf: $0) }
        paddedPlaintext.append(bodyBytes)

        let padCount = targetBucket - paddedPlaintext.count
        if padCount > 0 {
            let randomPad = try PBKDF2KeyDerivator.randomSalt(byteCount: padCount)
            paddedPlaintext.append(randomPad)
        }

        let material = try keyring.nextOutboundMessageKeyAndSign()
        let aad = Self.envelopeAAD(
            epoch: material.epoch,
            senderID: material.senderID,
            step: material.step,
            bucketSize: targetBucket
        )
        let sealedBox = try AES.GCM.seal(paddedPlaintext, using: material.messageKey, authenticating: aad)
        guard let combined = sealedBox.combined else {
            throw CurioSyncError.envelopeTamperedOrCorrupted
        }

        let blindTag = HMAC<SHA256>.authenticationCode(for: Data(sealedBox.nonce), using: material.blindIDKey)
        let blindHex = Data(blindTag).prefix(16).map { String(format: "%02x", $0) }.joined()
        let sig = try material.signingKey.signature(for: aad + combined)

        return PaddedSealedEnvelope(
            blindedEnvelopeID: "env_\(blindHex)",
            epochNumber: material.epoch,
            senderDeviceID: material.senderID,
            ratchetStep: material.step,
            paddedBucketSize: targetBucket,
            sealedCiphertext: combined,
            senderSignature: sig
        )
    }

    public func open(using keyring: CurioSyncKeyring) throws -> Data {
        let aad = Self.envelopeAAD(
            epoch: epochNumber,
            senderID: senderDeviceID,
            step: ratchetStep,
            bucketSize: paddedBucketSize
        )
        let (msgKey, senderPub) = try keyring.consumeInboundMessageKey(
            epoch: epochNumber,
            senderID: senderDeviceID,
            step: ratchetStep
        )
        guard senderPub.isValidSignature(senderSignature, for: aad + sealedCiphertext) else {
            throw CurioSyncError.invalidSignature
        }

        let box = try AES.GCM.SealedBox(combined: sealedCiphertext)
        let paddedPlaintext: Data
        do {
            paddedPlaintext = try AES.GCM.open(box, using: msgKey, authenticating: aad)
        } catch {
            throw CurioSyncError.envelopeTamperedOrCorrupted
        }

        guard paddedPlaintext.count == paddedBucketSize, paddedPlaintext.count >= 5 else {
            throw CurioSyncError.envelopeTamperedOrCorrupted
        }
        let isCompressed = paddedPlaintext[paddedPlaintext.startIndex] == 1
        let lenBytes = paddedPlaintext.subdata(in: 1..<5)
        let payloadLen = Int(lenBytes.withUnsafeBytes { $0.load(as: UInt32.self).bigEndian })
        guard payloadLen >= 0, 5 + payloadLen <= paddedPlaintext.count else {
            throw CurioSyncError.envelopeTamperedOrCorrupted
        }
        let payloadSlice = paddedPlaintext.subdata(in: 5..<(5 + payloadLen))
        if isCompressed {
            guard let decompressed = Self.decompressLZFSE(payloadSlice) else {
                throw CurioSyncError.envelopeTamperedOrCorrupted
            }
            return decompressed
        }
        return payloadSlice
    }

    private static func selectBucketSize(for requiredBytes: Int) -> Int {
        for b in bucketSizes where requiredBytes <= b {
            return b
        }
        let oneMB = 1_048_576
        return ((requiredBytes + oneMB - 1) / oneMB) * oneMB
    }

    private static func envelopeAAD(epoch: UInt64, senderID: UUID, step: UInt64, bucketSize: Int) -> Data {
        Data("CURIO-ENV-V1:\(epoch):\(senderID.uuidString.uppercased()):\(step):\(bucketSize)".utf8)
    }

    private static func compressLZFSE(_ data: Data) -> Data? {
        guard !data.isEmpty else { return Data() }
        let dstCap = data.count + 512
        let dst = UnsafeMutablePointer<UInt8>.allocate(capacity: dstCap)
        defer { dst.deallocate() }
        let written: Int = data.withUnsafeBytes { srcRaw in
            guard let srcPtr = srcRaw.bindMemory(to: UInt8.self).baseAddress else { return 0 }
            return compression_encode_buffer(dst, dstCap, srcPtr, data.count, nil, COMPRESSION_LZFSE)
        }
        guard written > 0 else { return nil }
        return Data(bytes: dst, count: written)
    }

    private static func decompressLZFSE(_ data: Data) -> Data? {
        guard !data.isEmpty else { return Data() }
        var dstCap = max(data.count * 6, 8_192)
        for _ in 0..<5 {
            let dst = UnsafeMutablePointer<UInt8>.allocate(capacity: dstCap)
            let decoded: Int = data.withUnsafeBytes { srcRaw in
                guard let srcPtr = srcRaw.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(dst, dstCap, srcPtr, data.count, nil, COMPRESSION_LZFSE)
            }
            if decoded > 0 && decoded < dstCap {
                let out = Data(bytes: dst, count: decoded)
                dst.deallocate()
                return out
            }
            dst.deallocate()
            dstCap *= 4
        }
        return nil
    }
}

// MARK: - 5. Delta Sync Batch, HLC Smart Merge & Tiered Encrypted MediaVault

public struct SyncedMediaAssetPayload: Codable, Sendable {
    public var reference: MediaReference
    public var collectionIsLocked: Bool
    public var thumbnailPlaintextBytes: Data?
    public var originalPlaintextBytes: Data?
}

public struct SyncedDocumentPayload: Codable, Sendable {
    public var record: DocumentRecord
    public var fieldHLCs: [UUID: FieldHLCStamp]
}

public struct SyncDeltaBatch: Codable, Sendable {
    public var senderDeviceName: String
    public var generatedAt: Date
    public var upsertedCollections: [CollectionSchema]
    public var deletedCollectionIDs: [UUID]
    public var upsertedPicklists: [PicklistDefinition]
    public var deletedPicklistIDs: [UUID]
    public var upsertedFields: [FieldDefinition]
    public var deletedFieldIDs: [UUID]
    public var upsertedSavedViews: [SavedViewDefinition]
    public var deletedSavedViewIDs: [UUID]
    public var upsertedDocuments: [SyncedDocumentPayload]
    public var deletedDocumentIDs: [UUID]
    public var mediaAssets: [SyncedMediaAssetPayload]

    public var isEmpty: Bool {
        upsertedCollections.isEmpty &&
        deletedCollectionIDs.isEmpty &&
        upsertedPicklists.isEmpty &&
        deletedPicklistIDs.isEmpty &&
        upsertedFields.isEmpty &&
        deletedFieldIDs.isEmpty &&
        upsertedSavedViews.isEmpty &&
        deletedSavedViewIDs.isEmpty &&
        upsertedDocuments.isEmpty &&
        deletedDocumentIDs.isEmpty &&
        mediaAssets.isEmpty
    }
}

/// Monotonic Hybrid Logical Clock generator (`physicalMillis`, `counter`, `deviceID`).
public final class HybridLogicalClock: @unchecked Sendable {
    private let lock = NSLock()
    private var lastPhysicalMs: Int64 = 0
    private var counter: Int32 = 0
    public let deviceID: String

    public init(deviceID: UUID) {
        self.deviceID = deviceID.uuidString.uppercased()
    }

    public func tick(now: Date = Date()) -> FieldHLCStamp {
        lock.lock()
        defer { lock.unlock() }
        let wallMs = Int64(now.timeIntervalSince1970 * 1000.0)
        if wallMs > lastPhysicalMs {
            lastPhysicalMs = wallMs
            counter = 0
        } else {
            counter &+= 1
        }
        return FieldHLCStamp(physicalMillis: lastPhysicalMs, counter: counter, deviceID: deviceID)
    }

    public func observe(_ remote: FieldHLCStamp, now: Date = Date()) {
        lock.lock()
        defer { lock.unlock() }
        let wallMs = Int64(now.timeIntervalSince1970 * 1000.0)
        let maxPhys = max(wallMs, max(lastPhysicalMs, remote.physicalMillis))
        if maxPhys == lastPhysicalMs && maxPhys == remote.physicalMillis {
            counter = max(counter, remote.counter) &+ 1
        } else if maxPhys == lastPhysicalMs {
            counter &+= 1
        } else if maxPhys == remote.physicalMillis {
            lastPhysicalMs = maxPhys
            counter = remote.counter &+ 1
        } else {
            lastPhysicalMs = maxPhys
            counter = 0
        }
    }
}

/// Coordinates building padded sealed sync envelopes from SQLite `sync_change_log`
/// and applying incoming envelopes with per-field HLC Smart Merge + `"Keep on This Device Only"` isolation.
public final class CurioSyncCoordinator: @unchecked Sendable {
    public let database: CurioDatabase
    public let mediaVault: MediaVault
    public let vaultKeyManager: CurioVaultKeyManager
    public let keyring: CurioSyncKeyring
    public let hlc: HybridLogicalClock

    public init(
        database: CurioDatabase,
        mediaVault: MediaVault,
        vaultKeyManager: CurioVaultKeyManager,
        keyring: CurioSyncKeyring
    ) {
        self.database = database
        self.mediaVault = mediaVault
        self.vaultKeyManager = vaultKeyManager
        self.keyring = keyring
        self.hlc = HybridLogicalClock(deviceID: keyring.localDeviceDescriptor.deviceID)
    }

    /// Stamps HLC metadata for locally modified fields on a document.
    public func recordLocalFieldEdits(docID: UUID, editedFieldIDs: Set<UUID>) {
        guard !editedFieldIDs.isEmpty else { return }
        var map = (try? database.fetchFieldHLCMap(for: docID)) ?? [:]
        let stamp = hlc.tick()
        for fid in editedFieldIDs {
            map[fid] = stamp
        }
        try? database.upsertFieldHLCMap(map, for: docID)
    }

    /// Collects all unsynced mutations since `keyring.lastExportedChangeSeq` (excluding `localOnly` collections)
    /// and seals them into a padded, ratcheted `PaddedSealedEnvelope`. Returns `nil` if no syncable changes exist.
    public func produceOutboundEnvelopeIfNeeded(includeFullOriginals: Bool = true) throws -> PaddedSealedEnvelope? {
        guard !keyring.trustedPeers.isEmpty else { return nil }

        let allCols = try database.fetchAllCollections()
        let hasLockedSyncable = allCols.contains { $0.isLocked && !$0.localOnly }
        if hasLockedSyncable && !vaultKeyManager.isVaultKeyAvailable {
            throw CurioSyncError.vaultLockedCannotExportSecrets
        }

        let startSeq = keyring.lastExportedChangeSeq
        let maxSeq = try database.maxChangeLogSequence()
        let changes = try database.fetchChangeLogEntries(afterSeq: startSeq)
        guard startSeq == 0 || !changes.isEmpty else { return nil }

        let syncableCols = allCols.filter { !$0.localOnly }
        let syncableColIDs = Set(syncableCols.map(\.id))
        let lockedColIDs = Set(syncableCols.filter(\.isLocked).map(\.id))

        let allPicklists = try database.fetchAllPicklists()
        let allFields = try database.fetchAllFields().filter { syncableColIDs.contains($0.collectionID) }
        let allViews = try database.fetchAllSavedViews().filter { syncableColIDs.contains($0.collectionID) }
        let (fetchedDocs, _) = try database.fetchAllDocuments()
        let allDocs = fetchedDocs.filter { syncableColIDs.contains($0.collectionID) }

        let batch: SyncDeltaBatch
        if startSeq == 0 {
            // Initial full snapshot for newly linked peer (excluding `localOnly` collections!)
            var docPayloads: [SyncedDocumentPayload] = []
            var mediaPayloads: [SyncedMediaAssetPayload] = []
            var seenHashes: Set<String> = []

            for doc in allDocs {
                var hlcs = try database.fetchFieldHLCMap(for: doc.id)
                let fallbackStamp = FieldHLCStamp(
                    physicalMillis: Int64(doc.updatedAt.timeIntervalSince1970 * 1000.0),
                    counter: 0,
                    deviceID: hlc.deviceID
                )
                for fid in doc.values.keys where hlcs[fid] == nil {
                    hlcs[fid] = fallbackStamp
                }
                docPayloads.append(SyncedDocumentPayload(record: doc, fieldHLCs: hlcs))
                collectMediaPayloads(
                    from: doc,
                    isLocked: lockedColIDs.contains(doc.collectionID),
                    includeOriginals: includeFullOriginals,
                    seenHashes: &seenHashes,
                    into: &mediaPayloads
                )
            }

            batch = SyncDeltaBatch(
                senderDeviceName: keyring.localDeviceDescriptor.deviceName,
                generatedAt: Date(),
                upsertedCollections: syncableCols,
                deletedCollectionIDs: [],
                upsertedPicklists: allPicklists,
                deletedPicklistIDs: [],
                upsertedFields: allFields,
                deletedFieldIDs: [],
                upsertedSavedViews: allViews,
                deletedSavedViewIDs: [],
                upsertedDocuments: docPayloads,
                deletedDocumentIDs: [],
                mediaAssets: mediaPayloads
            )
        } else {
            // Incremental delta from `sync_change_log`
            let colsByID = Dictionary(uniqueKeysWithValues: syncableCols.map { ($0.id, $0) })
            let localOnlyColIDs = Set(allCols.filter(\.localOnly).map(\.id))
            let listsByID = Dictionary(uniqueKeysWithValues: allPicklists.map { ($0.id, $0) })
            let fieldsByID = Dictionary(uniqueKeysWithValues: allFields.map { ($0.id, $0) })
            let viewsByID = Dictionary(uniqueKeysWithValues: allViews.map { ($0.id, $0) })
            let docsByID = Dictionary(uniqueKeysWithValues: allDocs.map { ($0.id, $0) })

            var upCols: [UUID: CollectionSchema] = [:]
            var delCols: Set<UUID> = []
            var upLists: [UUID: PicklistDefinition] = [:]
            var delLists: Set<UUID> = []
            var upFields: [UUID: FieldDefinition] = [:]
            var delFields: Set<UUID> = []
            var upViews: [UUID: SavedViewDefinition] = [:]
            var delViews: Set<UUID> = []
            var upDocs: [UUID: DocumentRecord] = [:]
            var delDocs: Set<UUID> = []

            for c in changes {
                switch c.entityType {
                case "collection":
                    if localOnlyColIDs.contains(c.entityID) { continue }
                    if c.operation == "delete" {
                        upCols.removeValue(forKey: c.entityID)
                        delCols.insert(c.entityID)
                    } else if let col = colsByID[c.entityID] {
                        delCols.remove(c.entityID)
                        upCols[c.entityID] = col
                    }
                case "picklist":
                    if c.operation == "delete" {
                        upLists.removeValue(forKey: c.entityID)
                        delLists.insert(c.entityID)
                    } else if let list = listsByID[c.entityID] {
                        delLists.remove(c.entityID)
                        upLists[c.entityID] = list
                    }
                case "field":
                    if c.operation == "delete" {
                        upFields.removeValue(forKey: c.entityID)
                        delFields.insert(c.entityID)
                    } else if let f = fieldsByID[c.entityID] {
                        delFields.remove(c.entityID)
                        upFields[c.entityID] = f
                    }
                case "saved_view":
                    if c.operation == "delete" {
                        upViews.removeValue(forKey: c.entityID)
                        delViews.insert(c.entityID)
                    } else if let v = viewsByID[c.entityID] {
                        delViews.remove(c.entityID)
                        upViews[c.entityID] = v
                    }
                case "document":
                    if c.operation == "delete" {
                        upDocs.removeValue(forKey: c.entityID)
                        delDocs.insert(c.entityID)
                    } else if let d = docsByID[c.entityID] {
                        delDocs.remove(c.entityID)
                        upDocs[c.entityID] = d
                    }
                default:
                    break
                }
            }

            var docPayloads: [SyncedDocumentPayload] = []
            var mediaPayloads: [SyncedMediaAssetPayload] = []
            var seenHashes: Set<String> = []

            for doc in upDocs.values {
                var hlcs = try database.fetchFieldHLCMap(for: doc.id)
                let fallback = FieldHLCStamp(
                    physicalMillis: Int64(doc.updatedAt.timeIntervalSince1970 * 1000.0),
                    counter: 0,
                    deviceID: hlc.deviceID
                )
                for fid in doc.values.keys where hlcs[fid] == nil {
                    hlcs[fid] = fallback
                }
                docPayloads.append(SyncedDocumentPayload(record: doc, fieldHLCs: hlcs))
                collectMediaPayloads(
                    from: doc,
                    isLocked: lockedColIDs.contains(doc.collectionID),
                    includeOriginals: includeFullOriginals,
                    seenHashes: &seenHashes,
                    into: &mediaPayloads
                )
            }

            batch = SyncDeltaBatch(
                senderDeviceName: keyring.localDeviceDescriptor.deviceName,
                generatedAt: Date(),
                upsertedCollections: Array(upCols.values),
                deletedCollectionIDs: Array(delCols),
                upsertedPicklists: Array(upLists.values),
                deletedPicklistIDs: Array(delLists),
                upsertedFields: Array(upFields.values),
                deletedFieldIDs: Array(delFields),
                upsertedSavedViews: Array(upViews.values),
                deletedSavedViewIDs: Array(delViews),
                upsertedDocuments: docPayloads,
                deletedDocumentIDs: Array(delDocs),
                mediaAssets: mediaPayloads
            )
        }

        keyring.lastExportedChangeSeq = maxSeq
        if batch.isEmpty {
            return nil
        }
        let plaintextJSON = try JSONEncoder().encode(batch)
        return try PaddedSealedEnvelope.seal(plaintextJSON: plaintextJSON, using: keyring)
    }

    /// Opens, verifies, and merges a `PaddedSealedEnvelope` into `CurioDatabase` + `MediaVault`,
    /// preserving at-rest encryption for locked collections and performing per-field HLC Smart Merge.
    public func applyInboundEnvelope(
        _ envelope: PaddedSealedEnvelope,
        allowOriginalMediaWrite: Bool? = nil
    ) throws {
        let clearJSON = try envelope.open(using: keyring)
        let batch = try JSONDecoder().decode(SyncDeltaBatch.self, from: clearJSON)

        let existingCols = try database.fetchAllCollections()
        var colsByID = Dictionary(uniqueKeysWithValues: existingCols.map { ($0.id, $0) })

        try database.performRemoteSyncApply {
            // 1. Apply schema deletions & upserts (never overwriting a local `localOnly` collection)
            for delColID in batch.deletedCollectionIDs where colsByID[delColID]?.localOnly != true {
                try database.deleteCollection(id: delColID)
                colsByID.removeValue(forKey: delColID)
            }
            for col in batch.upsertedCollections where !col.localOnly {
                if let localCol = colsByID[col.id], localCol.localOnly {
                    continue
                }
                if let localCol = colsByID[col.id], localCol.updatedAt > col.updatedAt {
                    continue
                }
                try database.upsertCollection(col)
                colsByID[col.id] = col
            }

            for delListID in batch.deletedPicklistIDs {
                try database.deletePicklist(id: delListID)
            }
            for list in batch.upsertedPicklists {
                try database.upsertPicklist(list)
            }

            for delFieldID in batch.deletedFieldIDs {
                try database.deleteField(id: delFieldID)
            }
            for field in batch.upsertedFields where colsByID[field.collectionID]?.localOnly != true {
                try database.upsertField(field)
            }

            for delViewID in batch.deletedSavedViewIDs {
                try database.deleteSavedView(id: delViewID)
            }
            for view in batch.upsertedSavedViews where colsByID[view.collectionID]?.localOnly != true {
                try database.upsertSavedView(view)
            }

            // 2. Write tiered MediaVault assets (re-encrypting on disk if the collection is locked!)
            let activeVaultKey = vaultKeyManager.unlockedSymmetricKey
            let allowAutoOriginals = allowOriginalMediaWrite ?? CurioSyncSettings.shared.downloadOriginalsAutomatically
            for asset in batch.mediaAssets {
                try writeIncomingMediaAsset(
                    asset,
                    encryptionKey: asset.collectionIsLocked ? activeVaultKey : nil,
                    writeOriginals: allowAutoOriginals
                )
            }

            // 3. Per-Field HLC Smart Merge on Documents
            let allFields = try database.fetchAllFields()
            let fieldsByCol = Dictionary(grouping: allFields, by: \.collectionID)
            let fieldsByID = Dictionary(uniqueKeysWithValues: allFields.map { ($0.id, $0) })

            let (currentDocs, _) = try database.fetchAllDocuments()
            var docsByID = Dictionary(uniqueKeysWithValues: currentDocs.map { ($0.id, $0) })

            for delDocID in batch.deletedDocumentIDs {
                if let existing = docsByID[delDocID], colsByID[existing.collectionID]?.localOnly == true {
                    continue
                }
                try database.deleteDocuments(ids: [delDocID])
                docsByID.removeValue(forKey: delDocID)
            }

            // First pass without cross-document links (so forward references succeed), then second pass with links
            var mergedToPersist: [(DocumentRecord, [UUID: FieldHLCStamp])] = []

            for incomingPayload in batch.upsertedDocuments {
                let incoming = incomingPayload.record
                guard let targetCol = colsByID[incoming.collectionID], !targetCol.localOnly else { continue }

                for stamp in incomingPayload.fieldHLCs.values {
                    hlc.observe(stamp)
                }

                if var localDoc = docsByID[incoming.id] {
                    var localHLCs = try database.fetchFieldHLCMap(for: localDoc.id)
                    let localFallback = FieldHLCStamp(
                        physicalMillis: Int64(localDoc.updatedAt.timeIntervalSince1970 * 1000.0),
                        counter: 0,
                        deviceID: ""
                    )

                    let unionFieldIDs = Set(localDoc.values.keys).union(incoming.values.keys)
                    for fid in unionFieldIDs {
                        let remoteVal = incoming.values[fid]
                        let remoteStamp = incomingPayload.fieldHLCs[fid] ?? FieldHLCStamp(
                            physicalMillis: Int64(incoming.updatedAt.timeIntervalSince1970 * 1000.0),
                            counter: 0,
                            deviceID: ""
                        )
                        let localVal = localDoc.values[fid]
                        let localStamp = localHLCs[fid] ?? localFallback

                        if localVal == nil {
                            if let rv = remoteVal {
                                localDoc.values[fid] = rv
                                localHLCs[fid] = remoteStamp
                            }
                            continue
                        }
                        guard let rv = remoteVal, let lv = localVal else { continue }
                        if lv == rv {
                            localHLCs[fid] = max(localStamp, remoteStamp)
                            continue
                        }

                        // Rich Text / Code Block conflict preservation: if two different devices edited prose/code concurrently, keep both!
                        if (fieldsByID[fid]?.kind == .multilineText || fieldsByID[fid]?.kind == .codeBlock),
                           !localStamp.deviceID.isEmpty,
                           !remoteStamp.deviceID.isEmpty,
                           localStamp.deviceID != remoteStamp.deviceID,
                           case .text(let lText) = lv,
                           case .text(let rText) = rv,
                           !lText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                           !rText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                           !lText.contains(rText) && !rText.contains(lText) {
                            let primary = remoteStamp >= localStamp ? rText : lText
                            let secondary = remoteStamp >= localStamp ? lText : rText
                            let combinedNote = "\(primary)\n\n---\n[Synced Conflict Copy • \(batch.senderDeviceName)]\n\(secondary)"
                            localDoc.values[fid] = .text(combinedNote)
                            localHLCs[fid] = max(localStamp, remoteStamp)
                        } else if remoteStamp >= localStamp {
                            localDoc.values[fid] = rv
                            localHLCs[fid] = remoteStamp
                        }
                    }

                    if incoming.updatedAt > localDoc.updatedAt {
                        localDoc.isFavorite = incoming.isFavorite
                        localDoc.shortID = incoming.shortID
                        localDoc.updatedAt = incoming.updatedAt
                    }
                    mergedToPersist.append((localDoc, localHLCs))
                } else {
                    mergedToPersist.append((incoming, incomingPayload.fieldHLCs))
                }
            }

            // Persist pass 1 (scalars) + pass 2 (cross-doc links)
            for (doc, hlcs) in mergedToPersist {
                var scalarOnly = doc
                scalarOnly.values = doc.values.filter { _, v in
                    if case .documentRef = v { return false }
                    if case .documentRefs = v { return false }
                    return true
                }
                let isLocked = colsByID[doc.collectionID]?.isLocked ?? false
                try database.upsertDocument(
                    scalarOnly,
                    collectionFields: fieldsByCol[doc.collectionID] ?? [],
                    collectionIsLocked: isLocked
                )
                try database.upsertFieldHLCMap(hlcs, for: doc.id)
            }
            for (doc, _) in mergedToPersist {
                let hasLinks = doc.values.values.contains {
                    if case .documentRef = $0 { return true }
                    if case .documentRefs = $0 { return true }
                    if case .group(let items) = $0 {
                        return items.contains {
                            if case .documentRef = $0 { return true }
                            return false
                        }
                    }
                    return false
                }
                if hasLinks {
                    let isLocked = colsByID[doc.collectionID]?.isLocked ?? false
                    try database.upsertDocument(
                        doc,
                        collectionFields: fieldsByCol[doc.collectionID] ?? [],
                        collectionIsLocked: isLocked
                    )
                }
            }
        }
    }

    private func collectMediaPayloads(
        from doc: DocumentRecord,
        isLocked: Bool,
        includeOriginals: Bool,
        seenHashes: inout Set<String>,
        into list: inout [SyncedMediaAssetPayload]
    ) {
        let decKey = isLocked ? vaultKeyManager.unlockedSymmetricKey : nil

        func appendMediaRef(_ ref: MediaReference) {
            guard !seenHashes.contains(ref.sha256) else { return }
            seenHashes.insert(ref.sha256)
            let thumbBytes = try? mediaVault.loadImageData(for: ref, preferOriginal: false, decryptionKey: decKey)
            let origBytes = includeOriginals
                ? (try? mediaVault.loadImageData(for: ref, preferOriginal: true, decryptionKey: decKey))
                : nil
            list.append(
                SyncedMediaAssetPayload(
                    reference: ref,
                    collectionIsLocked: isLocked,
                    thumbnailPlaintextBytes: thumbBytes,
                    originalPlaintextBytes: origBytes
                )
            )
        }

        for val in doc.values.values {
            switch val {
            case .media(let ref):
                appendMediaRef(ref)
            case .group(let items):
                for item in items {
                    if case .media(let ref) = item {
                        appendMediaRef(ref)
                    }
                }
            default:
                break
            }
        }
    }

    private func writeIncomingMediaAsset(
        _ asset: SyncedMediaAssetPayload,
        encryptionKey: SymmetricKey?,
        writeOriginals: Bool
    ) throws {
        let thumbURL = try mediaVault.verifiedVaultChildURL(
            parent: mediaVault.thumbnailsDirectory,
            filename: asset.reference.relativeThumbnailName
        )
        if let thumbBytes = asset.thumbnailPlaintextBytes, !FileManager.default.fileExists(atPath: thumbURL.path) {
            try thumbBytes.write(to: thumbURL, options: .atomic)
        }

        if writeOriginals, let origBytes = asset.originalPlaintextBytes {
            let origURL = try mediaVault.verifiedVaultChildURL(
                parent: mediaVault.originalsDirectory,
                filename: asset.reference.relativeFileName
            )
            if !FileManager.default.fileExists(atPath: origURL.path) {
                try origBytes.write(to: origURL, options: .atomic)
            }
        }

        if asset.collectionIsLocked, let key = encryptionKey {
            try? mediaVault.encryptMediaOnDisk(asset.reference, using: key)
        }
    }
}

// MARK: - 6. Transport A: Blind Mailbox Folder Relay (iCloud Drive / Proton Drive / Syncthing / NAS)

public final class BlindMailboxSyncRelay: @unchecked Sendable {
    public init() {}

    /// Writes any pending outbound sealed envelope + rotation notices and ingests any unseen envelopes from linked peers.
    @discardableResult
    public func synchronize(
        using coordinator: CurioSyncCoordinator,
        directoryURL: URL,
        pendingRotations: [EpochRotationEnvelope] = []
    ) throws -> (pushed: Int, pulled: Int) {
        let fm = FileManager.default
        try fm.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        var pushed = 0
        var pulled = 0

        // 1. Write any pending epoch rotation notices
        for rot in pendingRotations {
            let data = try JSONEncoder().encode(rot)
            let fileURL = directoryURL.appendingPathComponent("rot_\(rot.newEpochNumber)_\(rot.recipientDeviceID.uuidString.prefix(8)).curiorot")
            try data.write(to: fileURL, options: .atomic)
        }

        // 2. First apply any incoming epoch rotation notices addressed to us
        let files = (try? fm.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: [.creationDateKey])) ?? []
        let localID = coordinator.keyring.localDeviceDescriptor.deviceID

        for url in files where url.pathExtension == "curiorot" {
            if let data = try? Data(contentsOf: url),
               let rot = try? JSONDecoder().decode(EpochRotationEnvelope.self, from: data),
               rot.recipientDeviceID == localID {
                try? coordinator.keyring.applyEpochRotationNotice(rot)
                try? fm.removeItem(at: url)
            }
        }

        // 3. Read & apply unseen `.curioenv` sealed envelopes sorted by ratchet step
        var candidateEnvelopes: [(url: URL, env: PaddedSealedEnvelope)] = []
        for url in files where url.pathExtension == "curioenv" {
            guard let data = try? Data(contentsOf: url),
                  let env = try? JSONDecoder().decode(PaddedSealedEnvelope.self, from: data),
                  env.senderDeviceID != localID else { continue }
            candidateEnvelopes.append((url, env))
        }
        candidateEnvelopes.sort { $0.env.ratchetStep < $1.env.ratchetStep }

        let totalTrustedPeers = coordinator.keyring.trustedPeers.count
        for item in candidateEnvelopes {
            do {
                try coordinator.applyInboundEnvelope(item.env)
                pulled += 1
                // In a 2-device cluster (Mac + iPhone), once the sole peer consumes the envelope, delete it immediately!
                if totalTrustedPeers <= 1 {
                    try? fm.removeItem(at: item.url)
                }
            } catch CurioSyncError.replayOrDuplicateStep {
                continue
            } catch {
                ZeroTelemetryDiagnostics.shared.record(
                    severity: .warning,
                    subsystem: "BlindMailboxSync",
                    code: "ENV_OPEN_SKIP",
                    summary: error.localizedDescription
                )
            }
        }

        // 4. Push our own outbound sealed envelope if we have unsynced changes
        if let outbound = try coordinator.produceOutboundEnvelopeIfNeeded(
            includeFullOriginals: CurioSyncSettings.shared.downloadOriginalsAutomatically
        ) {
            let encoded = try JSONEncoder().encode(outbound)
            let outURL = directoryURL.appendingPathComponent("\(outbound.blindedEnvelopeID).curioenv")
            try encoded.write(to: outURL, options: .atomic)
            pushed += 1
        }

        return (pushed, pulled)
    }
}

// MARK: - 7. Transport B: Direct Local Wi-Fi / Hotspot Peer-to-Peer (`_curiosync._tcp` via `Network.framework`)

public struct LocalPeerWireFrame: Codable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case joinRequest
        case joinGrant
        case syncEnvelope
        case syncAck
        case errorText
    }
    public var kind: Kind
    public var joinRequest: DevicePairingJoinRequest?
    public var joinGrant: SyncEpochGrantEnvelope?
    public var syncEnvelope: PaddedSealedEnvelope?
    public var message: String?
}

/// Zero-cloud local network listener & client (`_curiosync._tcp`).
/// Operates strictly over LAN / Personal Hotspot / USB without DNS or public internet traffic,
/// so it remains permitted even while Internet Offline Mode is enabled.
public final class LocalPeerSyncService: @unchecked Sendable {
    public static let bonjourServiceType = "_curiosync._tcp"

    private let queue = DispatchQueue(label: "com.curiodb.sync.localp2p", qos: .userInitiated)
    private var listener: NWListener?
    public private(set) var listeningPort: UInt16?
    public var onSyncApplied: (@Sendable () -> Void)?

    private let coordinator: CurioSyncCoordinator

    public init(coordinator: CurioSyncCoordinator) {
        self.coordinator = coordinator
    }

    public func startListening() {
        guard CurioSyncSettings.shared.isLocalPeerSyncEnabled else { return }
        if listener != nil { return }

        do {
            let params = NWParameters.tcp
            params.includePeerToPeer = true
            let nwListener = try NWListener(using: params)
            nwListener.service = NWListener.Service(
                name: coordinator.keyring.localDeviceDescriptor.deviceID.uuidString.prefix(12).description,
                type: Self.bonjourServiceType
            )
            nwListener.stateUpdateHandler = { [weak self] state in
                if case .ready = state, let port = nwListener.port?.rawValue {
                    self?.listeningPort = port
                }
            }
            nwListener.newConnectionHandler = { [weak self] conn in
                self?.handleInboundConnection(conn)
            }
            nwListener.start(queue: queue)
            self.listener = nwListener
        } catch {
            ZeroTelemetryDiagnostics.shared.record(
                severity: .warning,
                subsystem: "LocalPeerSync",
                code: "LISTEN_FAIL",
                summary: error.localizedDescription
            )
        }
    }

    public func stopListening() {
        listener?.cancel()
        listener = nil
        listeningPort = nil
    }

    /// Completes QR device pairing directly over Local Wi-Fi / Hotspot (`host:port` from QR URI).
    public func pairOverLocalNetwork(qrURI: String) async throws {
        let descriptor = try QRPairingSessionDescriptor.parse(qrURI: qrURI)
        guard let host = descriptor.localHost, let port = descriptor.localPort,
              let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw CurioSyncError.invalidPairingURI
        }
        let joinReq = try coordinator.keyring.buildJoinRequest(from: descriptor)
        let reqFrame = LocalPeerWireFrame(kind: .joinRequest, joinRequest: joinReq)

        let reply = try await sendSingleRequest(reqFrame, host: host, port: nwPort)
        guard reply.kind == .joinGrant, let grant = reply.joinGrant else {
            throw CurioSyncError.transportError(reply.message ?? "Peer rejected pairing request.")
        }
        try coordinator.keyring.acceptEpochGrant(
            grant,
            from: descriptor,
            vaultKeyManager: coordinator.vaultKeyManager
        )
        // If initial sync envelope came right behind or pull immediately:
        if let initialEnv = reply.syncEnvelope {
            try? coordinator.applyInboundEnvelope(initialEnv)
            onSyncApplied?()
        }
    }

    /// Discovers linked Curio peers via Bonjour (`_curiosync._tcp`) over Local Wi-Fi / Hotspot
    /// and exchanges forward-secret ratcheted sync envelopes directly peer-to-peer.
    @discardableResult
    public func syncWithDiscoveredBonjourPeers() async throws -> Int {
        guard CurioSyncSettings.shared.isLocalPeerSyncEnabled,
              !coordinator.keyring.trustedPeers.isEmpty else { return 0 }

        let trustedPrefixes = Set(coordinator.keyring.trustedPeers.map { String($0.deviceID.uuidString.prefix(12)) })
        let localPrefix = String(coordinator.keyring.localDeviceDescriptor.deviceID.uuidString.prefix(12))

        let endpoints: [NWEndpoint] = await withCheckedContinuation { continuation in
            let params = NWParameters.tcp
            params.includePeerToPeer = true
            let browser = NWBrowser(for: .bonjour(type: Self.bonjourServiceType, domain: nil), using: params)
            let finished = LockedFlag()
            let foundBox = LockedBox<[NWEndpoint]>([])

            browser.browseResultsChangedHandler = { results, _ in
                let matched = results.compactMap { res -> NWEndpoint? in
                    if case let .service(name, _, _, _) = res.endpoint,
                       name != localPrefix,
                       trustedPrefixes.contains(name) {
                        return res.endpoint
                    }
                    return nil
                }
                foundBox.set(matched)
            }
            browser.start(queue: queue)
            queue.asyncAfter(deadline: .now() + 0.9) {
                browser.cancel()
                if finished.trySet() {
                    continuation.resume(returning: foundBox.get())
                }
            }
        }

        guard !endpoints.isEmpty else { return 0 }
        let outEnv = try coordinator.produceOutboundEnvelopeIfNeeded(
            includeFullOriginals: CurioSyncSettings.shared.downloadOriginalsAutomatically
        )
        var syncedPeers = 0
        for endpoint in endpoints {
            let req = LocalPeerWireFrame(kind: outEnv != nil ? .syncEnvelope : .syncAck, syncEnvelope: outEnv)
            if let reply = try? await sendSingleEndpointRequest(req, endpoint: endpoint) {
                if let inEnv = reply.syncEnvelope {
                    try? coordinator.applyInboundEnvelope(inEnv)
                }
                syncedPeers += 1
            }
        }
        if syncedPeers > 0 {
            onSyncApplied?()
        }
        return syncedPeers
    }

    /// Discovers local LAN IPv4 address for embedding in the QR pairing URI (`192.168.x.x` / `172.20.10.x`).
    public static func primaryLocalIPv4Address() -> String? {
        var address: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = ptr {
            let interface = current.pointee
            if let sa = interface.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                if name.hasPrefix("en") || name.hasPrefix("bridge") {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(
                        sa,
                        socklen_t(sa.pointee.sa_len),
                        &hostname,
                        socklen_t(hostname.count),
                        nil,
                        0,
                        NI_NUMERICHOST
                    ) == 0 {
                        let bytes = hostname.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
                        let ip = String(decoding: bytes, as: UTF8.self)
                        if !ip.hasPrefix("127.") && !ip.hasPrefix("169.254.") {
                            address = ip
                            if name == "en0" { break }
                        }
                    }
                }
            }
            ptr = interface.ifa_next
        }
        return address
    }

    private func handleInboundConnection(_ conn: NWConnection) {
        conn.start(queue: queue)
        receiveFramedMessage(on: conn) { [weak self] result in
            guard let self else {
                conn.cancel()
                return
            }
            switch result {
            case .failure:
                conn.cancel()
            case .success(let frame):
                let response = self.processInboundFrame(frame)
                self.sendFramedMessage(response, on: conn) {
                    conn.cancel()
                }
            }
        }
    }

    private func processInboundFrame(_ frame: LocalPeerWireFrame) -> LocalPeerWireFrame {
        do {
            switch frame.kind {
            case .joinRequest:
                guard let req = frame.joinRequest else {
                    return LocalPeerWireFrame(kind: .errorText, message: "Missing join request.")
                }
                let grant = try coordinator.keyring.approveJoinRequest(
                    req,
                    vaultKeyManager: coordinator.vaultKeyManager
                )
                let initialEnv = try? coordinator.produceOutboundEnvelopeIfNeeded(includeFullOriginals: true)
                onSyncApplied?()
                return LocalPeerWireFrame(kind: .joinGrant, joinGrant: grant, syncEnvelope: initialEnv)

            case .syncEnvelope:
                guard let env = frame.syncEnvelope else {
                    return LocalPeerWireFrame(kind: .errorText, message: "Missing sync envelope.")
                }
                try coordinator.applyInboundEnvelope(env)
                let replyEnv = try? coordinator.produceOutboundEnvelopeIfNeeded(includeFullOriginals: true)
                onSyncApplied?()
                return LocalPeerWireFrame(kind: .syncAck, syncEnvelope: replyEnv)

            case .syncAck:
                let replyEnv = try? coordinator.produceOutboundEnvelopeIfNeeded(
                    includeFullOriginals: CurioSyncSettings.shared.downloadOriginalsAutomatically
                )
                return LocalPeerWireFrame(kind: .syncAck, syncEnvelope: replyEnv)

            default:
                return LocalPeerWireFrame(kind: .syncAck)
            }
        } catch {
            ZeroTelemetryDiagnostics.shared.record(
                severity: .warning,
                subsystem: "LocalPeerSync",
                code: "FRAME_ERR",
                summary: error.localizedDescription
            )
            return LocalPeerWireFrame(kind: .errorText, message: error.localizedDescription)
        }
    }

    private func sendSingleRequest(_ frame: LocalPeerWireFrame, host: String, port: NWEndpoint.Port) async throws -> LocalPeerWireFrame {
        try await sendSingleEndpointRequest(frame, endpoint: .hostPort(host: NWEndpoint.Host(host), port: port))
    }

    private func sendSingleEndpointRequest(_ frame: LocalPeerWireFrame, endpoint: NWEndpoint) async throws -> LocalPeerWireFrame {
        try await withCheckedThrowingContinuation { continuation in
            let params = NWParameters.tcp
            params.includePeerToPeer = true
            let conn = NWConnection(to: endpoint, using: params)
            let resumed = LockedFlag()

            conn.stateUpdateHandler = { [weak self] state in
                switch state {
                case .ready:
                    guard let strongSelf = self else { return }
                    strongSelf.sendFramedMessage(frame, on: conn) {
                        strongSelf.receiveFramedMessage(on: conn) { res in
                            conn.cancel()
                            guard resumed.trySet() else { return }
                            continuation.resume(with: res)
                        }
                    }
                case .failed(let err):
                    conn.cancel()
                    if resumed.trySet() {
                        continuation.resume(throwing: CurioSyncError.transportError(err.localizedDescription))
                    }
                default:
                    break
                }
            }
            conn.start(queue: queue)
        }
    }

    private func sendFramedMessage(_ frame: LocalPeerWireFrame, on conn: NWConnection, completion: @escaping @Sendable () -> Void) {
        guard let body = try? JSONEncoder().encode(frame) else {
            completion()
            return
        }
        var header = Data(capacity: 4 + body.count)
        let lenBE = UInt32(body.count).bigEndian
        withUnsafeBytes(of: lenBE) { header.append(contentsOf: $0) }
        header.append(body)
        conn.send(content: header, completion: .contentProcessed { _ in
            completion()
        })
    }

    private func receiveFramedMessage(on conn: NWConnection, completion: @escaping @Sendable (Result<LocalPeerWireFrame, Error>) -> Void) {
        conn.receive(minimumIncompleteLength: 4, maximumLength: 4) { data, _, _, err in
            if let err {
                completion(.failure(err))
                return
            }
            guard let data, data.count == 4 else {
                completion(.failure(CurioSyncError.envelopeTamperedOrCorrupted))
                return
            }
            let length = Int(data.withUnsafeBytes { $0.load(as: UInt32.self).bigEndian })
            guard length > 0, length <= 64 * 1024 * 1024 else {
                completion(.failure(CurioSyncError.envelopeTamperedOrCorrupted))
                return
            }
            conn.receive(minimumIncompleteLength: length, maximumLength: length) { body, _, _, bodyErr in
                if let bodyErr {
                    completion(.failure(bodyErr))
                    return
                }
                guard let body, body.count == length,
                      let decoded = try? JSONDecoder().decode(LocalPeerWireFrame.self, from: body) else {
                    completion(.failure(CurioSyncError.envelopeTamperedOrCorrupted))
                    return
                }
                completion(.success(decoded))
            }
        }
    }
}

private final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false
    func trySet() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if flag { return false }
        flag = true
        return true
    }
}

private final class LockedBox<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: T
    init(_ initial: T) { self.value = initial }
    func set(_ newValue: T) {
        lock.lock()
        value = newValue
        lock.unlock()
    }
    func get() -> T {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

// MARK: - URL-Safe Base64 Helper

public enum SyncBase64URL {
    public static func encode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    public static func decode(_ raw: String) -> Data? {
        var b64 = raw
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = b64.count % 4
        if rem > 0 {
            b64 += String(repeating: "=", count: 4 - rem)
        }
        return Data(base64Encoded: b64)
    }
}
