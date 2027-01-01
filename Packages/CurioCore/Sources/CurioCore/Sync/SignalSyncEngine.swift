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
            return "Unlock a protected collection first before linking a new device."
        case .transportError(let msg):
            return "Sync transport error: \(msg)"
        }
    }
}

// MARK: - 1. Hybrid Post-Quantum KEM (`XWingMLKEM768X25519` + `X25519` Fallback)

public enum SyncKEMAlgorithm: String, Codable, Sendable {
    case xwingMLKEM768X25519 = "XWing-MLKEM768-X25519"
    case x25519HKDF = "X25519-HKDF"
}

public enum HybridPostQuantumKEM {
    public static var canUseXWingRuntime: Bool {
        if #available(macOS 26.0, iOS 26.0, *) {
            return true
        }
        return false
    }

    public static var preferredAlgorithm: SyncKEMAlgorithm {
        canUseXWingRuntime ? .xwingMLKEM768X25519 : .x25519HKDF
    }

    public static func generateKeyPair(algorithm: SyncKEMAlgorithm = preferredAlgorithm) throws -> (privateKeyRep: Data, publicKeyRaw: Data, algorithm: SyncKEMAlgorithm) {
        switch algorithm {
        case .xwingMLKEM768X25519:
            if #available(macOS 26.0, iOS 26.0, *) {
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
            if #available(macOS 26.0, iOS 26.0, *) {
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
            if #available(macOS 26.0, iOS 26.0, *) {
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
    /// Classical X25519 public key advertised alongside `XWingMLKEM768X25519` so macOS 15 / iOS 18 peers can pair & rotate epochs seamlessly.
    public var fallbackX25519PublicKey: Data?
    public var linkedAt: Date
    public var lastSyncedAt: Date?

    public init(
        deviceID: UUID,
        deviceName: String,
        platform: String,
        ed25519PublicKey: Data,
        kemAlgorithm: SyncKEMAlgorithm,
        kemPublicKey: Data,
        fallbackX25519PublicKey: Data? = nil,
        linkedAt: Date = Date(),
        lastSyncedAt: Date? = nil
    ) {
        self.deviceID = deviceID
        self.deviceName = deviceName
        self.platform = platform
        self.ed25519PublicKey = ed25519PublicKey
        self.kemAlgorithm = kemAlgorithm
        self.kemPublicKey = kemPublicKey
        self.fallbackX25519PublicKey = fallbackX25519PublicKey
        self.linkedAt = linkedAt
        self.lastSyncedAt = lastSyncedAt
    }

    /// Domain-separated, length-prefixed v2 cryptographic commitment binding `deviceID`, `kemAlgorithm`,
    /// `ed25519PublicKey`, `kemPublicKey`, and `fallbackX25519PublicKey` (`SEC-20`).
    public var publicKeyFingerprint: Data {
        var hasher = SHA256()
        hasher.update(data: Data("CURIO-FP-V2:".utf8))
        Self.updateLengthPrefixed(&hasher, Data(deviceID.uuidString.uppercased().utf8))
        Self.updateLengthPrefixed(&hasher, Data(kemAlgorithm.rawValue.utf8))
        Self.updateLengthPrefixed(&hasher, ed25519PublicKey)
        Self.updateLengthPrefixed(&hasher, kemPublicKey)
        Self.updateLengthPrefixed(&hasher, fallbackX25519PublicKey ?? Data())
        return Data(hasher.finalize())
    }

    /// Legacy v1 fingerprint retained strictly for clean migration of v1 peers that lack `fallbackX25519PublicKey` (`SEC-20`).
    public var legacyV1PublicKeyFingerprint: Data {
        var hasher = SHA256()
        hasher.update(data: Data(deviceID.uuidString.uppercased().utf8))
        hasher.update(data: ed25519PublicKey)
        hasher.update(data: kemPublicKey)
        return Data(hasher.finalize())
    }

    static func appendLengthPrefixed(_ field: Data, to buffer: inout Data) {
        let len = UInt32(clamping: field.count)
        buffer.append(UInt8((len >> 24) & 0xFF))
        buffer.append(UInt8((len >> 16) & 0xFF))
        buffer.append(UInt8((len >> 8) & 0xFF))
        buffer.append(UInt8(len & 0xFF))
        buffer.append(field)
    }

    private static func updateLengthPrefixed(_ hasher: inout SHA256, _ field: Data) {
        let len = UInt32(clamping: field.count)
        let header = Data([
            UInt8((len >> 24) & 0xFF),
            UInt8((len >> 16) & 0xFF),
            UInt8((len >> 8) & 0xFF),
            UInt8(len & 0xFF)
        ])
        hasher.update(data: header)
        hasher.update(data: field)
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
        var identityMaterial = Data([0x00, 0x02]) // Version 2 tag binding KEM algorithm & fallback X25519 key (`SEC-20`)
        TrustedPeerDevice.appendLengthPrefixed(Data(device.deviceID.uuidString.uppercased().utf8), to: &identityMaterial)
        TrustedPeerDevice.appendLengthPrefixed(Data(device.kemAlgorithm.rawValue.utf8), to: &identityMaterial)
        TrustedPeerDevice.appendLengthPrefixed(device.ed25519PublicKey, to: &identityMaterial)
        TrustedPeerDevice.appendLengthPrefixed(device.kemPublicKey, to: &identityMaterial)
        TrustedPeerDevice.appendLengthPrefixed(device.fallbackX25519PublicKey ?? Data(), to: &identityMaterial)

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
            URLQueryItem(name: "exp", value: String(FieldValue.clampedInt64(expiresAt.timeIntervalSince1970)))
        ]
        if let localHost, !localHost.isEmpty, let localPort, localPort > 0 {
            items.append(URLQueryItem(name: "h", value: localHost))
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
public struct OfflinePairingOfferToken: Codable, Sendable, Equatable {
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

    /// Deterministic SHA-256 digest binding all cryptographic fields of this rotation envelope (`SEC-14`).
    public var deliveryDigestSHA256: Data {
        var material = Data("CURIO-ROT-DIGEST-V1|\(newEpochNumber)|\(senderDeviceID.uuidString.uppercased())|\(recipientDeviceID.uuidString.uppercased())|\(revokedDeviceID.uuidString.uppercased())|\(kemAlgorithm.rawValue)|".utf8)
        material.append(kemEncapsulatedKey)
        material.append(0x7C)
        material.append(sealedNewRootKey)
        material.append(0x7C)
        material.append(senderEd25519Signature)
        return Data(SHA256.hash(data: material))
    }
}

/// Ed25519-authenticated LAN pull challenge proving possession of a linked peer's private signing key
/// before `LocalPeerSyncService` produces or reveals any outbound sync envelope or epoch rotation (`SEC-14`).
public struct SignedLANPullAuth: Codable, Sendable, Equatable {
    public static let maxClockSkewMillis: Int64 = 300_000

    public var senderDeviceID: UUID
    public var targetDeviceID: UUID?
    public var nonce: UUID
    public var issuedAtUnixMillis: Int64
    public var ed25519Signature: Data

    public init(
        senderDeviceID: UUID,
        targetDeviceID: UUID?,
        nonce: UUID = UUID(),
        issuedAtUnixMillis: Int64,
        ed25519Signature: Data
    ) {
        self.senderDeviceID = senderDeviceID
        self.targetDeviceID = targetDeviceID
        self.nonce = nonce
        self.issuedAtUnixMillis = issuedAtUnixMillis
        self.ed25519Signature = ed25519Signature
    }

    public static func transcript(
        senderDeviceID: UUID,
        targetDeviceID: UUID?,
        nonce: UUID,
        issuedAtUnixMillis: Int64
    ) -> Data {
        let targetComponent = targetDeviceID?.uuidString.uppercased() ?? "*"
        return Data(
            "CURIO-LAN-PULL-V1|\(senderDeviceID.uuidString.uppercased())|\(targetComponent)|\(nonce.uuidString.uppercased())|\(issuedAtUnixMillis)".utf8
        )
    }
}

/// Ed25519-signed application-layer delivery receipt proving that a trusted peer authenticated, decrypted,
/// and committed a specific `PaddedSealedEnvelope` and/or `EpochRotationEnvelope` set (`SEC-14`).
public struct SyncDeliveryReceipt: Codable, Sendable, Equatable {
    public static let maxClockSkewMillis: Int64 = 300_000

    public var ackSenderDeviceID: UUID
    public var envelopeSenderDeviceID: UUID
    public var acknowledgedEpochNumber: UInt64?
    public var acknowledgedRatchetStep: UInt64?
    public var acknowledgedCiphertextSHA256: Data?
    public var acknowledgedRotationDigests: [Data]
    public var nonce: UUID
    public var issuedAtUnixMillis: Int64
    public var ed25519Signature: Data

    public init(
        ackSenderDeviceID: UUID,
        envelopeSenderDeviceID: UUID,
        acknowledgedEpochNumber: UInt64?,
        acknowledgedRatchetStep: UInt64?,
        acknowledgedCiphertextSHA256: Data?,
        acknowledgedRotationDigests: [Data] = [],
        nonce: UUID = UUID(),
        issuedAtUnixMillis: Int64,
        ed25519Signature: Data
    ) {
        self.ackSenderDeviceID = ackSenderDeviceID
        self.envelopeSenderDeviceID = envelopeSenderDeviceID
        self.acknowledgedEpochNumber = acknowledgedEpochNumber
        self.acknowledgedRatchetStep = acknowledgedRatchetStep
        self.acknowledgedCiphertextSHA256 = acknowledgedCiphertextSHA256
        self.acknowledgedRotationDigests = acknowledgedRotationDigests
        self.nonce = nonce
        self.issuedAtUnixMillis = issuedAtUnixMillis
        self.ed25519Signature = ed25519Signature
    }

    public static func transcript(
        ackSenderDeviceID: UUID,
        envelopeSenderDeviceID: UUID,
        acknowledgedEpochNumber: UInt64?,
        acknowledgedRatchetStep: UInt64?,
        acknowledgedCiphertextSHA256: Data?,
        acknowledgedRotationDigests: [Data],
        nonce: UUID,
        issuedAtUnixMillis: Int64
    ) -> Data {
        let epochStr = acknowledgedEpochNumber.map(String.init) ?? "-"
        let stepStr = acknowledgedRatchetStep.map(String.init) ?? "-"
        let cipherB64 = acknowledgedCiphertextSHA256?.base64EncodedString() ?? "-"
        let rotPart = acknowledgedRotationDigests.map { $0.base64EncodedString() }.sorted().joined(separator: ",")
        return Data(
            "CURIO-LAN-RECEIPT-V1|\(ackSenderDeviceID.uuidString.uppercased())|\(envelopeSenderDeviceID.uuidString.uppercased())|\(epochStr)|\(stepStr)|\(cipherB64)|\(rotPart)|\(nonce.uuidString.uppercased())|\(issuedAtUnixMillis)".utf8
        )
    }
}

public enum SyncRatchetChannel: String, Codable, Sendable {
    case mesh = "mesh"
}

/// Host/peer-signed cluster membership roster gossiped inside E2EE sync batches so spoke peers verify sibling spokes.
public struct SignedClusterRoster: Codable, Hashable, Sendable {
    public var epochNumber: UInt64
    public var signerDeviceID: UUID
    public var issuedAt: Date
    public var peers: [TrustedPeerDevice]
    public var ed25519Signature: Data

    public init(
        epochNumber: UInt64,
        signerDeviceID: UUID,
        issuedAt: Date = Date(),
        peers: [TrustedPeerDevice],
        ed25519Signature: Data
    ) {
        self.epochNumber = epochNumber
        self.signerDeviceID = signerDeviceID
        self.issuedAt = issuedAt
        self.peers = peers
        self.ed25519Signature = ed25519Signature
    }

    public static func transcript(
        epochNumber: UInt64,
        signerDeviceID: UUID,
        issuedAt: Date,
        peers: [TrustedPeerDevice]
    ) -> Data {
        let ts = FieldValue.clampedInt64(issuedAt.timeIntervalSince1970)
        var out = Data("CURIO-ROSTER-V2:\(epochNumber):\(signerDeviceID.uuidString.uppercased()):\(ts):".utf8)
        let sorted = peers.sorted { $0.deviceID.uuidString.uppercased() < $1.deviceID.uuidString.uppercased() }
        for peer in sorted {
            out.append(Data(peer.deviceID.uuidString.uppercased().utf8))
            out.append(peer.publicKeyFingerprint)
            if let fb = peer.fallbackX25519PublicKey {
                out.append(fb)
            }
        }
        return out
    }
}

public struct InboundRatchetCommitToken: Sendable {
    fileprivate let channel: SyncRatchetChannel
    fileprivate let epoch: UInt64
    fileprivate let senderID: UUID
    fileprivate let step: UInt64
    fileprivate let peerKey: String
    fileprivate let consumedSkippedId: String?
    fileprivate let updatedNextStep: UInt64?
    fileprivate let updatedChainKey: Data?
    fileprivate let newlySkippedKeysOrdered: [(key: String, value: Data)]
}

struct PersistedSyncKeyringState: Codable, Sendable {
    var localDeviceID: UUID
    var localDeviceName: String
    var localPlatform: String
    var ed25519PrivateKeyRaw: Data
    var ed25519PublicKeyRaw: Data
    var kemAlgorithm: SyncKEMAlgorithm
    var kemPrivateKeyRep: Data
    var kemPublicKeyRaw: Data
    var fallbackX25519PrivateKeyRaw: Data?
    var fallbackX25519PublicKeyRaw: Data?

    var epochNumber: UInt64
    var syncRootKeyData: Data
    var trustedPeers: [TrustedPeerDevice]

    // Mesh forward-secret ratchet chain state: key = "\(epochNumber):\(senderDeviceID.uuidString)"
    var senderNextStep: UInt64
    var senderChainKeyData: Data?
    var receiverNextStepByPeer: [String: UInt64]
    var receiverChainKeyByPeer: [String: Data]
    var skippedMessageKeys: [String: Data] // "\(epoch):\(senderUUID):\(step)" -> 32-byte one-time message key
    var lastExportedChangeSeq: Int64

    // Per-transport confirmed change-log cursors (`"mailbox:..."`, `"cloudkit"`, `"lan:<peerID>"`)
    var lastExportedSeqByTransport: [String: Int64] = [:]
    var pendingEpochRotations: [EpochRotationEnvelope] = []
    var deliveredRotationTransports: [String: [String]] = [:]
    var sameAppleIDClusterID: UUID? = nil
    var sameAppleIDClusterCreatedAtUnixMillis: Int64? = nil
    var revokedPeerDeviceIDs: [UUID] = []

    enum CodingKeys: String, CodingKey {
        case localDeviceID, localDeviceName, localPlatform
        case ed25519PrivateKeyRaw, ed25519PublicKeyRaw
        case kemAlgorithm, kemPrivateKeyRep, kemPublicKeyRaw
        case fallbackX25519PrivateKeyRaw, fallbackX25519PublicKeyRaw
        case epochNumber, syncRootKeyData, trustedPeers
        case senderNextStep, senderChainKeyData
        case receiverNextStepByPeer, receiverChainKeyByPeer, skippedMessageKeys
        case lastExportedChangeSeq
        case lastExportedSeqByTransport
        case pendingEpochRotations, deliveredRotationTransports
        case sameAppleIDClusterID, sameAppleIDClusterCreatedAtUnixMillis, revokedPeerDeviceIDs
    }

    init(
        localDeviceID: UUID,
        localDeviceName: String,
        localPlatform: String,
        ed25519PrivateKeyRaw: Data,
        ed25519PublicKeyRaw: Data,
        kemAlgorithm: SyncKEMAlgorithm,
        kemPrivateKeyRep: Data,
        kemPublicKeyRaw: Data,
        epochNumber: UInt64,
        syncRootKeyData: Data,
        trustedPeers: [TrustedPeerDevice],
        senderNextStep: UInt64,
        senderChainKeyData: Data?,
        receiverNextStepByPeer: [String: UInt64],
        receiverChainKeyByPeer: [String: Data],
        skippedMessageKeys: [String: Data],
        lastExportedChangeSeq: Int64,
        lastExportedSeqByTransport: [String: Int64] = [:],
        pendingEpochRotations: [EpochRotationEnvelope] = [],
        deliveredRotationTransports: [String: [String]] = [:],
        fallbackX25519PrivateKeyRaw: Data? = nil,
        fallbackX25519PublicKeyRaw: Data? = nil
    ) {
        self.localDeviceID = localDeviceID
        self.localDeviceName = localDeviceName
        self.localPlatform = localPlatform
        self.ed25519PrivateKeyRaw = ed25519PrivateKeyRaw
        self.ed25519PublicKeyRaw = ed25519PublicKeyRaw
        self.kemAlgorithm = kemAlgorithm
        self.kemPrivateKeyRep = kemPrivateKeyRep
        self.kemPublicKeyRaw = kemPublicKeyRaw
        self.fallbackX25519PrivateKeyRaw = fallbackX25519PrivateKeyRaw
        self.fallbackX25519PublicKeyRaw = fallbackX25519PublicKeyRaw
        self.epochNumber = epochNumber
        self.syncRootKeyData = syncRootKeyData
        self.trustedPeers = trustedPeers
        self.senderNextStep = senderNextStep
        self.senderChainKeyData = senderChainKeyData
        self.receiverNextStepByPeer = receiverNextStepByPeer
        self.receiverChainKeyByPeer = receiverChainKeyByPeer
        self.skippedMessageKeys = skippedMessageKeys
        self.lastExportedChangeSeq = lastExportedChangeSeq
        self.lastExportedSeqByTransport = lastExportedSeqByTransport
        self.pendingEpochRotations = pendingEpochRotations
        self.deliveredRotationTransports = deliveredRotationTransports
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        localDeviceID = try c.decode(UUID.self, forKey: .localDeviceID)
        localDeviceName = try c.decode(String.self, forKey: .localDeviceName)
        localPlatform = try c.decode(String.self, forKey: .localPlatform)
        ed25519PrivateKeyRaw = try c.decode(Data.self, forKey: .ed25519PrivateKeyRaw)
        ed25519PublicKeyRaw = try c.decode(Data.self, forKey: .ed25519PublicKeyRaw)
        kemAlgorithm = try c.decode(SyncKEMAlgorithm.self, forKey: .kemAlgorithm)
        kemPrivateKeyRep = try c.decode(Data.self, forKey: .kemPrivateKeyRep)
        kemPublicKeyRaw = try c.decode(Data.self, forKey: .kemPublicKeyRaw)
        fallbackX25519PrivateKeyRaw = try c.decodeIfPresent(Data.self, forKey: .fallbackX25519PrivateKeyRaw)
        fallbackX25519PublicKeyRaw = try c.decodeIfPresent(Data.self, forKey: .fallbackX25519PublicKeyRaw)
        epochNumber = try c.decode(UInt64.self, forKey: .epochNumber)
        syncRootKeyData = try c.decode(Data.self, forKey: .syncRootKeyData)
        trustedPeers = try c.decode([TrustedPeerDevice].self, forKey: .trustedPeers)
        senderNextStep = try c.decode(UInt64.self, forKey: .senderNextStep)
        senderChainKeyData = try c.decodeIfPresent(Data.self, forKey: .senderChainKeyData)
        receiverNextStepByPeer = try c.decode([String: UInt64].self, forKey: .receiverNextStepByPeer)
        receiverChainKeyByPeer = try c.decode([String: Data].self, forKey: .receiverChainKeyByPeer)
        skippedMessageKeys = try c.decode([String: Data].self, forKey: .skippedMessageKeys)
        lastExportedChangeSeq = try c.decode(Int64.self, forKey: .lastExportedChangeSeq)
        lastExportedSeqByTransport = try c.decodeIfPresent([String: Int64].self, forKey: .lastExportedSeqByTransport) ?? [:]
        pendingEpochRotations = try c.decodeIfPresent([EpochRotationEnvelope].self, forKey: .pendingEpochRotations) ?? []
        deliveredRotationTransports = try c.decodeIfPresent([String: [String]].self, forKey: .deliveredRotationTransports) ?? [:]
        sameAppleIDClusterID = try c.decodeIfPresent(UUID.self, forKey: .sameAppleIDClusterID)
        sameAppleIDClusterCreatedAtUnixMillis = try c.decodeIfPresent(Int64.self, forKey: .sameAppleIDClusterCreatedAtUnixMillis)
        revokedPeerDeviceIDs = try c.decodeIfPresent([UUID].self, forKey: .revokedPeerDeviceIDs) ?? []
    }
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
    private var transientReadOnlyDescriptor: TrustedPeerDevice?
    private var activePairingSecrets: [UUID: (opticalSecret: Data, expiresAt: Date)] = [:]

    /// Lazily resolves or provisions the local sync keyring only when Sync or Pairing is actually invoked,
    /// throwing on transient Keychain errors instead of ever falling back to a zero encryption key or `try!`.
    private func resolvedStateLocked() throws -> PersistedSyncKeyringState {
        if let existing = _state {
            return existing
        }
        let loaded = try loadOrCreateInitialStateLocked()
        _state = loaded
        return loaded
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
           var decoded = try? JSONDecoder().decode(PersistedSyncKeyringState.self, from: saved) {
            if decoded.fallbackX25519PrivateKeyRaw == nil || decoded.fallbackX25519PublicKeyRaw == nil {
                let fbPriv = Curve25519.KeyAgreement.PrivateKey()
                decoded.fallbackX25519PrivateKeyRaw = fbPriv.rawRepresentation
                decoded.fallbackX25519PublicKeyRaw = fbPriv.publicKey.rawRepresentation
                try? secretStore.writeData(try JSONEncoder().encode(decoded), account: accountKey)
            }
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
        let fbX25519 = Curve25519.KeyAgreement.PrivateKey()
        let rootBytes = try PBKDF2KeyDerivator.randomSalt(byteCount: 32)
        let resolvedPlatform: String = platform ?? {
            #if os(macOS)
            return "macOS"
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
            lastExportedChangeSeq: 0,
            fallbackX25519PrivateKeyRaw: fbX25519.rawRepresentation,
            fallbackX25519PublicKeyRaw: fbX25519.publicKey.rawRepresentation
        )
    }

    public var hasPersistedIdentityOrPeers: Bool {
        lock.lock()
        defer { lock.unlock() }
        if let s = _state {
            return !s.trustedPeers.isEmpty
        }
        return secretStore.hasAccount(accountKey)
    }

    public var localDeviceDescriptor: TrustedPeerDevice {
        lock.lock()
        defer { lock.unlock() }
        if let s = try? resolvedStateLocked() {
            return Self.makeDescriptor(from: s)
        }
        if let cached = transientReadOnlyDescriptor {
            return cached
        }
        let signingPriv = Curve25519.Signing.PrivateKey()
        let x25519Priv = Curve25519.KeyAgreement.PrivateKey()
        let fallback = TrustedPeerDevice(
            deviceID: UUID(),
            deviceName: defaultDeviceName ?? "Curio Device",
            platform: defaultPlatform ?? "Apple",
            ed25519PublicKey: signingPriv.publicKey.rawRepresentation,
            kemAlgorithm: .x25519HKDF,
            kemPublicKey: x25519Priv.publicKey.rawRepresentation
        )
        transientReadOnlyDescriptor = fallback
        return fallback
    }

    public var trustedPeers: [TrustedPeerDevice] {
        lock.lock()
        defer { lock.unlock() }
        if _state == nil && !secretStore.hasAccount(accountKey) {
            return []
        }
        return (try? resolvedStateLocked().trustedPeers) ?? []
    }

    public var currentEpochNumber: UInt64 {
        lock.lock()
        defer { lock.unlock() }
        if _state == nil && !secretStore.hasAccount(accountKey) {
            return 1
        }
        return (try? resolvedStateLocked().epochNumber) ?? 1
    }

    public var lastExportedChangeSeq: Int64 {
        get {
            lock.lock()
            defer { lock.unlock() }
            if _state == nil && !secretStore.hasAccount(accountKey) {
                return 0
            }
            return (try? resolvedStateLocked().lastExportedChangeSeq) ?? 0
        }
        set {
            lock.lock()
            defer { lock.unlock() }
            guard var s = try? resolvedStateLocked() else { return }
            s.lastExportedChangeSeq = newValue
            _state = s
            try? persistLocked(s)
        }
    }

    public func exportedChangeSeq(forTransport transportID: String?) -> Int64 {
        lock.lock()
        defer { lock.unlock() }
        if _state == nil && !secretStore.hasAccount(accountKey) {
            return 0
        }
        guard let s = try? resolvedStateLocked() else { return 0 }
        guard let transportID, !transportID.isEmpty else {
            return s.lastExportedChangeSeq
        }
        if transportID == "lan" || transportID.hasPrefix("lan:") {
            return s.lastExportedSeqByTransport[transportID] ?? 0
        }
        if s.lastExportedSeqByTransport.isEmpty {
            return s.lastExportedChangeSeq
        }
        return s.lastExportedSeqByTransport[transportID] ?? 0
    }

    public func commitExportedChangeSeq(_ seq: Int64, forTransport transportID: String?) throws {
        lock.lock()
        defer { lock.unlock() }
        var s = try resolvedStateLocked()
        if let transportID, !transportID.isEmpty {
            s.lastExportedSeqByTransport[transportID] = seq
            let isPointToPoint = (transportID == "lan" || transportID.hasPrefix("lan:"))
            if !isPointToPoint && seq > s.lastExportedChangeSeq {
                s.lastExportedChangeSeq = seq
            }
        } else {
            s.lastExportedChangeSeq = seq
        }
        _state = s
        try persistLocked(s)
    }

    /// Computes the highest `sync_change_log` sequence number guaranteed to be redundant across active peer transports
    /// so `CurioSyncCoordinator` can safely compact `sync_change_log` without starving slower peers (`SEC-20`).
    /// Note: transports at cursor `0` bootstrap via full live-table snapshot (`startSeq == 0`) rather than reading `sync_change_log`.
    public func minimumConfirmedExportedChangeSeq() -> Int64 {
        lock.lock()
        defer { lock.unlock() }
        if _state == nil && !secretStore.hasAccount(accountKey) {
            return 0
        }
        guard let s = try? resolvedStateLocked(), !s.trustedPeers.isEmpty else {
            return 0
        }
        let trustedPeerIDSet = Set(s.trustedPeers.map { $0.deviceID.uuidString.uppercased() })
        var activePositiveWatermarks: [Int64] = []
        if s.lastExportedChangeSeq > 0 {
            activePositiveWatermarks.append(s.lastExportedChangeSeq)
        }
        for (transportKey, seq) in s.lastExportedSeqByTransport where seq > 0 {
            if transportKey.hasPrefix("lan:") {
                let peerIDUpper = String(transportKey.dropFirst("lan:".count)).uppercased()
                guard trustedPeerIDSet.contains(peerIDUpper) else { continue }
            }
            activePositiveWatermarks.append(seq)
        }
        return activePositiveWatermarks.min() ?? 0
    }

    private static func rotationQueueKey(for rot: EpochRotationEnvelope) -> String {
        "\(rot.newEpochNumber):\(rot.recipientDeviceID.uuidString.uppercased())"
    }

    public var pendingEpochRotations: [EpochRotationEnvelope] {
        lock.lock()
        defer { lock.unlock() }
        if _state == nil && !secretStore.hasAccount(accountKey) {
            return []
        }
        return (try? resolvedStateLocked().pendingEpochRotations) ?? []
    }

    public func pendingEpochRotations(
        forTransport transportID: String,
        merging explicit: [EpochRotationEnvelope] = []
    ) -> [EpochRotationEnvelope] {
        lock.lock()
        defer { lock.unlock() }
        let persisted: [EpochRotationEnvelope]
        let deliveredMap: [String: [String]]
        if _state == nil && !secretStore.hasAccount(accountKey) {
            persisted = []
            deliveredMap = [:]
        } else if let s = try? resolvedStateLocked() {
            persisted = s.pendingEpochRotations
            deliveredMap = s.deliveredRotationTransports
        } else {
            persisted = []
            deliveredMap = [:]
        }

        var byKey: [String: EpochRotationEnvelope] = [:]
        var orderedKeys: [String] = []
        for rot in persisted {
            let key = Self.rotationQueueKey(for: rot)
            if deliveredMap[key]?.contains(transportID) == true {
                continue
            }
            if byKey[key] == nil {
                orderedKeys.append(key)
            }
            byKey[key] = rot
        }
        for rot in explicit {
            let key = Self.rotationQueueKey(for: rot)
            if deliveredMap[key]?.contains(transportID) == true {
                continue
            }
            if byKey[key] == nil {
                orderedKeys.append(key)
            }
            byKey[key] = rot
        }
        return orderedKeys.compactMap { byKey[$0] }
            .sorted { $0.newEpochNumber < $1.newEpochNumber }
    }

    public func confirmEpochRotationsDelivered(
        _ rotations: [EpochRotationEnvelope],
        forTransport transportID: String
    ) {
        guard !rotations.isEmpty, !transportID.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        guard var s = try? resolvedStateLocked() else { return }
        var didChange = false
        for rot in rotations {
            let key = Self.rotationQueueKey(for: rot)
            var list = s.deliveredRotationTransports[key] ?? []
            if !list.contains(transportID) {
                list.append(transportID)
                s.deliveredRotationTransports[key] = list
                didChange = true
            }
        }
        if didChange {
            _state = s
            try? persistLocked(s)
        }
    }

    /// Marks pending epoch rotations delivered to `transportID` strictly when their `deliveryDigestSHA256`
    /// is verified inside a peer-signed `SyncDeliveryReceipt` from `recipientDeviceID` (`SEC-14`).
    public func confirmVerifiedEpochRotationsDelivered(
        digests: [Data],
        recipientDeviceID: UUID,
        forTransport transportID: String
    ) {
        guard !digests.isEmpty, !transportID.isEmpty else { return }
        let digestSet = Set(digests)
        lock.lock()
        defer { lock.unlock() }
        guard var s = try? resolvedStateLocked() else { return }
        var didChange = false
        for rot in s.pendingEpochRotations where rot.recipientDeviceID == recipientDeviceID && digestSet.contains(rot.deliveryDigestSHA256) {
            let key = Self.rotationQueueKey(for: rot)
            var list = s.deliveredRotationTransports[key] ?? []
            if !list.contains(transportID) {
                list.append(transportID)
                s.deliveredRotationTransports[key] = list
                didChange = true
            }
        }
        if didChange {
            _state = s
            try? persistLocked(s)
        }
    }

    /// Signs a fresh `SignedLANPullAuth` challenge proving possession of this device's Ed25519 identity key (`SEC-14`).
    public func makeSignedLANPullAuth(
        targetDeviceID: UUID? = nil,
        nonce: UUID = UUID(),
        now: Date = Date()
    ) throws -> SignedLANPullAuth {
        lock.lock()
        defer { lock.unlock() }
        let s = try resolvedStateLocked()
        let issuedMillis = FieldValue.clampedInt64(now.timeIntervalSince1970 * 1000.0)
        let transcript = SignedLANPullAuth.transcript(
            senderDeviceID: s.localDeviceID,
            targetDeviceID: targetDeviceID,
            nonce: nonce,
            issuedAtUnixMillis: issuedMillis
        )
        let signingKey = try Curve25519.Signing.PrivateKey(rawRepresentation: s.ed25519PrivateKeyRaw)
        let sig = try signingKey.signature(for: transcript)
        return SignedLANPullAuth(
            senderDeviceID: s.localDeviceID,
            targetDeviceID: targetDeviceID,
            nonce: nonce,
            issuedAtUnixMillis: issuedMillis,
            ed25519Signature: sig
        )
    }

    /// Verifies a `SignedLANPullAuth` against `trustedPeers` and a ±5-minute freshness window (`SEC-14`).
    public func verifyLANPullAuth(_ auth: SignedLANPullAuth, now: Date = Date()) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let s = try? resolvedStateLocked() else { return false }
        guard auth.senderDeviceID != s.localDeviceID else { return false }
        if let explicitTarget = auth.targetDeviceID, explicitTarget != s.localDeviceID {
            return false
        }
        let nowMillis = FieldValue.clampedInt64(now.timeIntervalSince1970 * 1000.0)
        guard abs(nowMillis - auth.issuedAtUnixMillis) <= SignedLANPullAuth.maxClockSkewMillis else {
            return false
        }
        guard let trustedPeer = s.trustedPeers.first(where: { $0.deviceID == auth.senderDeviceID }),
              let pubKey = try? Curve25519.Signing.PublicKey(rawRepresentation: trustedPeer.ed25519PublicKey) else {
            return false
        }
        let transcript = SignedLANPullAuth.transcript(
            senderDeviceID: auth.senderDeviceID,
            targetDeviceID: auth.targetDeviceID,
            nonce: auth.nonce,
            issuedAtUnixMillis: auth.issuedAtUnixMillis
        )
        return pubKey.isValidSignature(auth.ed25519Signature, for: transcript)
    }

    /// Signs a `SyncDeliveryReceipt` proving that this device decrypted & committed `envelope` and/or `appliedRotations` (`SEC-14`).
    public func makeSignedLANDeliveryReceipt(
        forPeerID envelopeSenderDeviceID: UUID,
        acknowledgedEnvelope: PaddedSealedEnvelope?,
        acknowledgedRotations: [EpochRotationEnvelope] = [],
        nonce: UUID = UUID(),
        now: Date = Date()
    ) throws -> SyncDeliveryReceipt {
        lock.lock()
        defer { lock.unlock() }
        let s = try resolvedStateLocked()
        let issuedMillis = FieldValue.clampedInt64(now.timeIntervalSince1970 * 1000.0)
        let cipherHash = acknowledgedEnvelope.map { Data(SHA256.hash(data: $0.sealedCiphertext)) }
        let rotDigests = acknowledgedRotations.map(\.deliveryDigestSHA256)
        let transcript = SyncDeliveryReceipt.transcript(
            ackSenderDeviceID: s.localDeviceID,
            envelopeSenderDeviceID: envelopeSenderDeviceID,
            acknowledgedEpochNumber: acknowledgedEnvelope?.epochNumber,
            acknowledgedRatchetStep: acknowledgedEnvelope?.ratchetStep,
            acknowledgedCiphertextSHA256: cipherHash,
            acknowledgedRotationDigests: rotDigests,
            nonce: nonce,
            issuedAtUnixMillis: issuedMillis
        )
        let signingKey = try Curve25519.Signing.PrivateKey(rawRepresentation: s.ed25519PrivateKeyRaw)
        let sig = try signingKey.signature(for: transcript)
        return SyncDeliveryReceipt(
            ackSenderDeviceID: s.localDeviceID,
            envelopeSenderDeviceID: envelopeSenderDeviceID,
            acknowledgedEpochNumber: acknowledgedEnvelope?.epochNumber,
            acknowledgedRatchetStep: acknowledgedEnvelope?.ratchetStep,
            acknowledgedCiphertextSHA256: cipherHash,
            acknowledgedRotationDigests: rotDigests,
            nonce: nonce,
            issuedAtUnixMillis: issuedMillis,
            ed25519Signature: sig
        )
    }

    /// Verifies a peer-signed `SyncDeliveryReceipt` addressed to this device (`SEC-14`).
    public func verifyLANDeliveryReceipt(_ receipt: SyncDeliveryReceipt, now: Date = Date()) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let s = try? resolvedStateLocked() else { return false }
        guard receipt.ackSenderDeviceID != s.localDeviceID,
              receipt.envelopeSenderDeviceID == s.localDeviceID else {
            return false
        }
        let nowMillis = FieldValue.clampedInt64(now.timeIntervalSince1970 * 1000.0)
        guard abs(nowMillis - receipt.issuedAtUnixMillis) <= SyncDeliveryReceipt.maxClockSkewMillis else {
            return false
        }
        guard let trustedPeer = s.trustedPeers.first(where: { $0.deviceID == receipt.ackSenderDeviceID }),
              let pubKey = try? Curve25519.Signing.PublicKey(rawRepresentation: trustedPeer.ed25519PublicKey) else {
            return false
        }
        let transcript = SyncDeliveryReceipt.transcript(
            ackSenderDeviceID: receipt.ackSenderDeviceID,
            envelopeSenderDeviceID: receipt.envelopeSenderDeviceID,
            acknowledgedEpochNumber: receipt.acknowledgedEpochNumber,
            acknowledgedRatchetStep: receipt.acknowledgedRatchetStep,
            acknowledgedCiphertextSHA256: receipt.acknowledgedCiphertextSHA256,
            acknowledgedRotationDigests: receipt.acknowledgedRotationDigests,
            nonce: receipt.nonce,
            issuedAtUnixMillis: receipt.issuedAtUnixMillis
        )
        return pubKey.isValidSignature(receipt.ed25519Signature, for: transcript)
    }

    public func safetyNumber(with peer: TrustedPeerDevice) -> String {
        SafetyNumberGenerator.safetyNumber(between: localDeviceDescriptor, and: peer)
    }

    public func makeSignedClusterRoster() throws -> SignedClusterRoster? {
        lock.lock()
        defer { lock.unlock() }
        let s = try resolvedStateLocked()
        guard !s.trustedPeers.isEmpty else { return nil }
        let localDesc = Self.makeDescriptor(from: s)
        var allPeers = s.trustedPeers.filter { $0.deviceID != s.localDeviceID }
        allPeers.append(localDesc)
        let issuedAt = Date(timeIntervalSince1970: Double(FieldValue.clampedInt64(Date().timeIntervalSince1970)))
        let transcript = SignedClusterRoster.transcript(
            epochNumber: s.epochNumber,
            signerDeviceID: s.localDeviceID,
            issuedAt: issuedAt,
            peers: allPeers
        )
        let signingKey = try Curve25519.Signing.PrivateKey(rawRepresentation: s.ed25519PrivateKeyRaw)
        let sig = try signingKey.signature(for: transcript)
        return SignedClusterRoster(
            epochNumber: s.epochNumber,
            signerDeviceID: s.localDeviceID,
            issuedAt: issuedAt,
            peers: allPeers,
            ed25519Signature: sig
        )
    }

    public func ingestSignedClusterRoster(_ roster: SignedClusterRoster) throws {
        lock.lock()
        defer { lock.unlock() }
        var s = try resolvedStateLocked()
        guard roster.epochNumber == s.epochNumber else { return }
        if roster.signerDeviceID == s.localDeviceID { return }
        guard let trustedSigner = s.trustedPeers.first(where: { $0.deviceID == roster.signerDeviceID }) else {
            return
        }
        let signerPub = try Curve25519.Signing.PublicKey(rawRepresentation: trustedSigner.ed25519PublicKey)
        let transcript = SignedClusterRoster.transcript(
            epochNumber: roster.epochNumber,
            signerDeviceID: roster.signerDeviceID,
            issuedAt: roster.issuedAt,
            peers: roster.peers
        )
        guard signerPub.isValidSignature(roster.ed25519Signature, for: transcript) else {
            throw CurioSyncError.invalidSignature
        }

        var didChange = false
        for candidate in roster.peers where candidate.deviceID != s.localDeviceID {
            if let existingIdx = s.trustedPeers.firstIndex(where: { $0.deviceID == candidate.deviceID }) {
                if s.trustedPeers[existingIdx].publicKeyFingerprint != candidate.publicKeyFingerprint {
                    throw CurioSyncError.fingerprintMismatch
                }
            } else {
                s.trustedPeers.append(candidate)
                didChange = true
            }
        }
        if didChange {
            _state = s
            try persistLocked(s)
        }
    }

    // MARK: Step 1 (Host Mac) — Create QR Pairing Session

    public func createPairingSession(
        localHost: String? = nil,
        localPort: UInt16? = nil,
        ttlSeconds: TimeInterval = 300
    ) throws -> (descriptor: QRPairingSessionDescriptor, offlineOfferToken: String) {
        lock.lock()
        defer { lock.unlock() }

        let s = try resolvedStateLocked()
        let sessionID = UUID()
        let opticalSecret = try PBKDF2KeyDerivator.randomSalt(byteCount: 32)
        let localDesc = Self.makeDescriptor(from: s)
        let expires = Date().addingTimeInterval(ttlSeconds)
        activePairingSecrets[sessionID] = (opticalSecret, expires)

        let trimmedHost = localHost?.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasValidEndpoint = (trimmedHost?.isEmpty == false) && ((localPort ?? 0) > 0)
        let descriptor = QRPairingSessionDescriptor(
            sessionID: sessionID,
            hostDeviceID: localDesc.deviceID,
            hostName: localDesc.deviceName,
            hostFingerprintBase64URL: SyncBase64URL.encode(localDesc.publicKeyFingerprint),
            opticalSecretBase64URL: SyncBase64URL.encode(opticalSecret),
            localHost: hasValidEndpoint ? trimmedHost : nil,
            localPort: hasValidEndpoint ? localPort : nil,
            expiresAt: expires
        )
        let offer = try OfflinePairingOfferToken(descriptor: descriptor, hostDevice: localDesc).encodeToken()
        return (descriptor, offer)
    }

    /// SEC-15: Zero-wipes and invalidates all active optical QR pairing sessions (e.g. whenever Protected Collections or Full App Lock engage).
    public func cancelAllActivePairingSessions() {
        lock.lock()
        defer { lock.unlock() }
        guard !activePairingSecrets.isEmpty else { return }
        let keys = Array(activePairingSecrets.keys)
        for key in keys {
            if var entry = activePairingSecrets.removeValue(forKey: key) {
                entry.opticalSecret.resetBytes(in: 0..<entry.opticalSecret.count)
            }
        }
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

        let s = try resolvedStateLocked()
        let joinerDesc = Self.makeDescriptor(from: s)
        let transcript = Self.joinTranscript(
            sessionID: descriptor.sessionID,
            hostFingerprint: hostFP,
            joiner: joinerDesc
        )
        let mac = HMAC<SHA256>.authenticationCode(for: transcript, using: SymmetricKey(data: opticalSecret))
        let signingKey = try Curve25519.Signing.PrivateKey(rawRepresentation: s.ed25519PrivateKeyRaw)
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

        // SEC-15: Require the vault to be actively unlocked (`unlockedSymmetricKey != nil`) BEFORE consuming the
        // pairing session or reading/exporting `vaultRecoveryKey` / `vaultRawDEK` whenever an existing vault verifier exists!
        if vaultKeyManager.hasExistingVaultConfiguration {
            guard vaultKeyManager.unlockedSymmetricKey != nil else {
                throw CurioSyncError.vaultLockedCannotExportSecrets
            }
        }

        var s = try resolvedStateLocked()
        let now = Date()
        activePairingSecrets = activePairingSecrets.filter { $0.value.expiresAt > now }

        guard let session = activePairingSecrets[request.sessionID] else {
            throw CurioSyncError.pairingExpiredOrUnknown
        }

        let localDesc = Self.makeDescriptor(from: s)
        let matchesV2 = (request.expectedHostFingerprint == localDesc.publicKeyFingerprint)
        let matchesLegacyV1 = (localDesc.fallbackX25519PublicKey == nil && request.expectedHostFingerprint == localDesc.legacyV1PublicKeyFingerprint)
        guard matchesV2 || matchesLegacyV1 else {
            throw CurioSyncError.fingerprintMismatch
        }
        let matchedHostFP = matchesV2 ? localDesc.publicKeyFingerprint : localDesc.legacyV1PublicKeyFingerprint

        let transcript = Self.joinTranscript(
            sessionID: request.sessionID,
            hostFingerprint: matchedHostFP,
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

        // Consume single-use pairing secret only after vault-unlock + optical HMAC + signature checks pass (`SEC-15`).
        activePairingSecrets.removeValue(forKey: request.sessionID)

        // Resolve vault key material so locked collections stay encrypted at rest on both devices
        let recoveryKey = try? vaultKeyManager.ensureProvisionedAndReadRecoveryKey()
        let rawDEK: Data? = vaultKeyManager.unlockedSymmetricKey?.withUnsafeBytes { Data($0) }

        // Register joiner as a trusted peer
        var updatedPeers = s.trustedPeers.filter { $0.deviceID != request.joinerDevice.deviceID }
        updatedPeers.append(request.joinerDevice)
        s.trustedPeers = updatedPeers
        // Reset mesh export cursors and the newly paired device's LAN cursor to 0 so the newly paired device
        // receives an initial snapshot + cluster roster while preserving existing peers' confirmed LAN cursors!
        s.lastExportedChangeSeq = 0
        s.revokedPeerDeviceIDs.removeAll { $0 == request.joinerDevice.deviceID }
        let joinerLanKey = "lan:\(request.joinerDevice.deviceID.uuidString)"
        s.lastExportedSeqByTransport = s.lastExportedSeqByTransport.filter { key, _ in
            key.hasPrefix("lan:") && key != joinerLanKey
        }
        _state = s
        try persistLocked(s)

        var allClusterPeers = updatedPeers
        allClusterPeers.append(localDesc)

        let grantPayload = SyncEpochGrantPayload(
            epochNumber: s.epochNumber,
            syncRootKeyData: s.syncRootKeyData,
            vaultRecoveryKey: recoveryKey,
            vaultRawDEK: rawDEK,
            trustedPeers: allClusterPeers
        )
        let payloadJSON = try JSONEncoder().encode(grantPayload)

        // Post-Quantum Hybrid Key Encapsulation (`XWingMLKEM768X25519`, with classical X25519 fallback for macOS 15 / iOS 18 interoperability)
        let (kemResult, effectiveKEMAlgorithm): ((sharedSecret: SymmetricKey, encapsulated: Data), SyncKEMAlgorithm) = try {
            if request.joinerDevice.kemAlgorithm == .xwingMLKEM768X25519 && !HybridPostQuantumKEM.canUseXWingRuntime {
                guard let fbPub = request.joinerDevice.fallbackX25519PublicKey else {
                    throw CurioSyncError.kemFailure
                }
                let res = try HybridPostQuantumKEM.encapsulate(to: fbPub, algorithm: .x25519HKDF)
                return (res, .x25519HKDF)
            }
            let res = try HybridPostQuantumKEM.encapsulate(
                to: request.joinerDevice.kemPublicKey,
                algorithm: request.joinerDevice.kemAlgorithm
            )
            return (res, request.joinerDevice.kemAlgorithm)
        }()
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

        let hostSigning = try Curve25519.Signing.PrivateKey(rawRepresentation: s.ed25519PrivateKeyRaw)
        let hostSig = try hostSigning.signature(for: aad + combined)

        return SyncEpochGrantEnvelope(
            sessionID: request.sessionID,
            recipientDeviceID: request.joinerDevice.deviceID,
            hostDevice: localDesc,
            kemAlgorithm: effectiveKEMAlgorithm,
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
        // Verify host's public keys match the QR code's cryptographic commitment (`SEC-20`)!
        let matchesHostV2 = (envelope.hostDevice.publicKeyFingerprint == expectedHostFP)
        let matchesHostLegacyV1 = (envelope.hostDevice.fallbackX25519PublicKey == nil && envelope.hostDevice.legacyV1PublicKeyFingerprint == expectedHostFP)
        guard matchesHostV2 || matchesHostLegacyV1 else {
            throw CurioSyncError.fingerprintMismatch
        }

        lock.lock()
        defer { lock.unlock() }

        var s = try resolvedStateLocked()
        guard envelope.recipientDeviceID == s.localDeviceID else {
            throw CurioSyncError.invalidSignature
        }
        let canUseFallbackX25519 = (envelope.kemAlgorithm == .x25519HKDF && s.fallbackX25519PrivateKeyRaw != nil && s.fallbackX25519PublicKeyRaw != nil)
        guard envelope.kemAlgorithm == s.kemAlgorithm || canUseFallbackX25519 else {
            throw CurioSyncError.kemFailure
        }

        let aad = Self.grantAAD(
            sessionID: envelope.sessionID,
            host: envelope.hostDevice,
            recipientID: s.localDeviceID,
            encapsulated: envelope.kemEncapsulatedKey
        )
        let hostPub = try Curve25519.Signing.PublicKey(rawRepresentation: envelope.hostDevice.ed25519PublicKey)
        guard hostPub.isValidSignature(envelope.hostEd25519Signature, for: aad + envelope.sealedPayload) else {
            throw CurioSyncError.invalidSignature
        }

        // Decapsulate shared secret using device-local KEM private key (or classical X25519 fallback key when paired with an OS 15/18 peer)
        let sharedSecret: SymmetricKey
        if envelope.kemAlgorithm != s.kemAlgorithm,
           envelope.kemAlgorithm == .x25519HKDF,
           let fbPriv = s.fallbackX25519PrivateKeyRaw,
           let fbPub = s.fallbackX25519PublicKeyRaw {
            sharedSecret = try HybridPostQuantumKEM.decapsulate(
                encapsulated: envelope.kemEncapsulatedKey,
                privateKeyRep: fbPriv,
                publicKeyRaw: fbPub,
                algorithm: .x25519HKDF
            )
        } else {
            sharedSecret = try HybridPostQuantumKEM.decapsulate(
                encapsulated: envelope.kemEncapsulatedKey,
                privateKeyRep: s.kemPrivateKeyRep,
                publicKeyRaw: s.kemPublicKeyRaw,
                algorithm: s.kemAlgorithm
            )
        }
        let wrapKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: sharedSecret,
            salt: opticalSecret,
            info: Data("curio.pairing.grant.wrap.v1:\(envelope.sessionID.uuidString)".utf8),
            outputByteCount: 32
        )

        let box = try AES.GCM.SealedBox(combined: envelope.sealedPayload)
        let clearJSON = try AES.GCM.open(box, using: wrapKey, authenticating: aad)
        let payload = try JSONDecoder().decode(SyncEpochGrantPayload.self, from: clearJSON)

        // Provision vault key locally only when no conflicting local Vault verifier exists (never silently overwrite an existing local Vault key)
        if let rk = payload.vaultRecoveryKey, !vaultKeyManager.isRAMOnlyPassphraseMode {
            try? vaultKeyManager.restoreKeychainMode(withRecoveryKey: rk)
        } else if let rawDEK = payload.vaultRawDEK, rawDEK.count == 32 {
            try? vaultKeyManager.acceptEphemeralPeerDEK(rawDEK)
        }

        s.epochNumber = payload.epochNumber
        s.syncRootKeyData = payload.syncRootKeyData
        s.senderNextStep = 0
        s.senderChainKeyData = nil
        s.receiverNextStepByPeer = [:]
        s.receiverChainKeyByPeer = [:]
        s.skippedMessageKeys = [:]
        s.lastExportedChangeSeq = 0
        s.lastExportedSeqByTransport = [:]
        s.pendingEpochRotations.removeAll { $0.newEpochNumber <= payload.epochNumber }

        let otherPeers = payload.trustedPeers.filter { $0.deviceID != s.localDeviceID }
        let peerIDSet = Set(otherPeers.map(\.deviceID))
        s.revokedPeerDeviceIDs.removeAll { peerIDSet.contains($0) || $0 == s.localDeviceID }
        s.trustedPeers = otherPeers
        _state = s
        try persistLocked(s)
    }

    // MARK: Device Revocation & Post-Quantum Epoch Rotation

    /// Unlinks a device and rotates the workspace Sync Epoch Key, wrapping the new epoch key
    /// via `XWingMLKEM768X25519` exclusively for remaining trusted peers.
    public func unlinkPeerDevice(_ revokedDeviceID: UUID) throws -> [EpochRotationEnvelope] {
        lock.lock()
        defer { lock.unlock() }

        var s = try resolvedStateLocked()
        s.trustedPeers.removeAll { $0.deviceID == revokedDeviceID }
        if !s.revokedPeerDeviceIDs.contains(revokedDeviceID) {
            s.revokedPeerDeviceIDs.append(revokedDeviceID)
        }
        s.lastExportedSeqByTransport.removeValue(forKey: "lan:\(revokedDeviceID.uuidString)")
        s.epochNumber &+= 1
        s.syncRootKeyData = try PBKDF2KeyDerivator.randomSalt(byteCount: 32)
        s.senderNextStep = 0
        s.senderChainKeyData = nil
        s.receiverNextStepByPeer = [:]
        s.receiverChainKeyByPeer = [:]
        s.skippedMessageKeys = [:]

        let signingPriv = try Curve25519.Signing.PrivateKey(rawRepresentation: s.ed25519PrivateKeyRaw)
        var notices: [EpochRotationEnvelope] = []

        for peer in s.trustedPeers {
            let (kemRes, effectiveAlg): ((sharedSecret: SymmetricKey, encapsulated: Data), SyncKEMAlgorithm) = try {
                if peer.kemAlgorithm == .xwingMLKEM768X25519 && !HybridPostQuantumKEM.canUseXWingRuntime {
                    guard let fbPub = peer.fallbackX25519PublicKey else {
                        throw CurioSyncError.kemFailure
                    }
                    return (try HybridPostQuantumKEM.encapsulate(to: fbPub, algorithm: .x25519HKDF), .x25519HKDF)
                }
                return (try HybridPostQuantumKEM.encapsulate(to: peer.kemPublicKey, algorithm: peer.kemAlgorithm), peer.kemAlgorithm)
            }()
            let wrapKey = HKDF<SHA256>.deriveKey(
                inputKeyMaterial: kemRes.sharedSecret,
                salt: Data("curio.epoch.rotate.salt.v1".utf8),
                info: Data("curio.epoch.rotate.v1:\(s.epochNumber):\(peer.deviceID.uuidString)".utf8),
                outputByteCount: 32
            )
            let aad = Data("curio.rot:\(s.epochNumber):\(s.localDeviceID.uuidString):\(peer.deviceID.uuidString):\(revokedDeviceID.uuidString)".utf8)
            let sealed = try AES.GCM.seal(s.syncRootKeyData, using: wrapKey, authenticating: aad)
            guard let combined = sealed.combined else { continue }
            let sig = try signingPriv.signature(for: aad + kemRes.encapsulated + combined)
            notices.append(
                EpochRotationEnvelope(
                    newEpochNumber: s.epochNumber,
                    senderDeviceID: s.localDeviceID,
                    recipientDeviceID: peer.deviceID,
                    revokedDeviceID: revokedDeviceID,
                    kemAlgorithm: effectiveAlg,
                    kemEncapsulatedKey: kemRes.encapsulated,
                    sealedNewRootKey: combined,
                    senderEd25519Signature: sig
                )
            )
        }

        let activeTrustedIDs = Set(s.trustedPeers.map(\.deviceID))
        s.pendingEpochRotations.removeAll { !activeTrustedIDs.contains($0.recipientDeviceID) }
        s.pendingEpochRotations.append(contentsOf: notices)
        if s.pendingEpochRotations.count > 64 {
            s.pendingEpochRotations = Array(s.pendingEpochRotations.suffix(64))
        }
        let retainedKeys = Set(s.pendingEpochRotations.map { Self.rotationQueueKey(for: $0) })
        s.deliveredRotationTransports = s.deliveredRotationTransports.filter { retainedKeys.contains($0.key) }

        _state = s
        try persistLocked(s)
        return notices
    }

    public func applyEpochRotationNotice(_ notice: EpochRotationEnvelope) throws {
        lock.lock()
        defer { lock.unlock() }

        var s = try resolvedStateLocked()
        guard notice.recipientDeviceID == s.localDeviceID else { return }
        guard notice.newEpochNumber > s.epochNumber else { return }
        let canUseFallback = (notice.kemAlgorithm == .x25519HKDF && s.fallbackX25519PrivateKeyRaw != nil && s.fallbackX25519PublicKeyRaw != nil)
        guard notice.kemAlgorithm == s.kemAlgorithm || canUseFallback else {
            throw CurioSyncError.kemFailure
        }
        guard let senderPeer = s.trustedPeers.first(where: { $0.deviceID == notice.senderDeviceID }) else {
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

        let ss: SymmetricKey
        if notice.kemAlgorithm != s.kemAlgorithm,
           notice.kemAlgorithm == .x25519HKDF,
           let fbPriv = s.fallbackX25519PrivateKeyRaw,
           let fbPub = s.fallbackX25519PublicKeyRaw {
            ss = try HybridPostQuantumKEM.decapsulate(
                encapsulated: notice.kemEncapsulatedKey,
                privateKeyRep: fbPriv,
                publicKeyRaw: fbPub,
                algorithm: .x25519HKDF
            )
        } else {
            ss = try HybridPostQuantumKEM.decapsulate(
                encapsulated: notice.kemEncapsulatedKey,
                privateKeyRep: s.kemPrivateKeyRep,
                publicKeyRaw: s.kemPublicKeyRaw,
                algorithm: s.kemAlgorithm
            )
        }
        let wrapKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: ss,
            salt: Data("curio.epoch.rotate.salt.v1".utf8),
            info: Data("curio.epoch.rotate.v1:\(notice.newEpochNumber):\(s.localDeviceID.uuidString)".utf8),
            outputByteCount: 32
        )
        let box = try AES.GCM.SealedBox(combined: notice.sealedNewRootKey)
        let newRoot = try AES.GCM.open(box, using: wrapKey, authenticating: aad)
        guard newRoot.count == 32 else { throw CurioSyncError.kemFailure }

        s.trustedPeers.removeAll { $0.deviceID == notice.revokedDeviceID }
        if !s.revokedPeerDeviceIDs.contains(notice.revokedDeviceID) {
            s.revokedPeerDeviceIDs.append(notice.revokedDeviceID)
        }
        s.lastExportedSeqByTransport.removeValue(forKey: "lan:\(notice.revokedDeviceID.uuidString)")
        s.epochNumber = notice.newEpochNumber
        s.syncRootKeyData = newRoot
        s.senderNextStep = 0
        s.senderChainKeyData = nil
        s.receiverNextStepByPeer = [:]
        s.receiverChainKeyByPeer = [:]
        s.skippedMessageKeys = [:]
        s.pendingEpochRotations.removeAll { $0.newEpochNumber <= notice.newEpochNumber }
        let retainedKeys = Set(s.pendingEpochRotations.map { Self.rotationQueueKey(for: $0) })
        s.deliveredRotationTransports = s.deliveredRotationTransports.filter { retainedKeys.contains($0.key) }
        _state = s
        try persistLocked(s)
    }

    // MARK: Same-Apple-ID Zero-Knowledge Keychain Bootstrap & Peer Discovery

    public struct KeyringClusterSnapshot: Sendable {
        public var localDeviceID: UUID
        public var epochNumber: UInt64
        public var syncRootKeyData: Data
        public var sameAppleIDClusterID: UUID?
        public var clusterCreatedAtUnixMillis: Int64?
        public var trustedPeers: [TrustedPeerDevice]
        public var revokedPeerDeviceIDs: Set<UUID>
    }

    public func currentClusterSnapshot() throws -> KeyringClusterSnapshot {
        lock.lock()
        defer { lock.unlock() }
        let s = try resolvedStateLocked()
        return KeyringClusterSnapshot(
            localDeviceID: s.localDeviceID,
            epochNumber: s.epochNumber,
            syncRootKeyData: s.syncRootKeyData,
            sameAppleIDClusterID: s.sameAppleIDClusterID,
            clusterCreatedAtUnixMillis: s.sameAppleIDClusterCreatedAtUnixMillis,
            trustedPeers: s.trustedPeers,
            revokedPeerDeviceIDs: Set(s.revokedPeerDeviceIDs)
        )
    }

    public var currentOutboundRatchetStep: UInt64 {
        lock.lock()
        defer { lock.unlock() }
        return (try? resolvedStateLocked().senderNextStep) ?? 0
    }

    @discardableResult
    public func adoptSameAppleIDClusterSeed(_ seed: SameAppleIDCloudSyncSeed) throws -> Bool {
        guard seed.isWellFormed else { return false }
        lock.lock()
        defer { lock.unlock() }
        var s = try resolvedStateLocked()
        guard !seed.revokedDeviceIDs.contains(s.localDeviceID) else { return false }

        let keyChanged = (s.epochNumber != seed.epochNumber || s.syncRootKeyData != seed.syncRootKeyData)
        let mergedRevoked = Array(Set(s.revokedPeerDeviceIDs).union(seed.revokedDeviceIDs))
        let beforePeerCount = s.trustedPeers.count
        let revokedSet = Set(mergedRevoked)
        s.trustedPeers.removeAll { revokedSet.contains($0.deviceID) }
        let metadataChanged = (s.sameAppleIDClusterID != seed.clusterID)
            || (s.sameAppleIDClusterCreatedAtUnixMillis != seed.createdAtUnixMillis)
            || (Set(s.revokedPeerDeviceIDs) != revokedSet)
            || (s.trustedPeers.count != beforePeerCount)

        s.sameAppleIDClusterID = seed.clusterID
        s.sameAppleIDClusterCreatedAtUnixMillis = seed.createdAtUnixMillis
        s.revokedPeerDeviceIDs = mergedRevoked

        if keyChanged {
            s.epochNumber = seed.epochNumber
            s.syncRootKeyData = seed.syncRootKeyData
            s.senderNextStep = 0
            s.senderChainKeyData = nil
            s.receiverNextStepByPeer = [:]
            s.receiverChainKeyByPeer = [:]
            s.skippedMessageKeys = [:]
            s.lastExportedChangeSeq = 0
            s.lastExportedSeqByTransport.removeValue(forKey: "cloudkit")
            s.lastExportedSeqByTransport.removeValue(forKey: "icloud-drive")
            s.pendingEpochRotations.removeAll { $0.newEpochNumber <= seed.epochNumber }
        }
        if keyChanged || metadataChanged {
            _state = s
            try persistLocked(s)
        }
        return keyChanged
    }

    public func makeSignedSameAppleIDPeerCard(
        for seed: SameAppleIDCloudSyncSeed,
        now: Date = Date()
    ) throws -> SignedSameAppleIDPeerCard {
        lock.lock()
        defer { lock.unlock() }
        let s = try resolvedStateLocked()
        let peer = TrustedPeerDevice(
            deviceID: s.localDeviceID,
            deviceName: s.localDeviceName,
            platform: s.localPlatform,
            ed25519PublicKey: s.ed25519PublicKeyRaw,
            kemAlgorithm: s.kemAlgorithm,
            kemPublicKey: s.kemPublicKeyRaw,
            fallbackX25519PublicKey: s.fallbackX25519PublicKeyRaw,
            linkedAt: now
        )
        let millis = FieldValue.clampedInt64(now.timeIntervalSince1970 * 1000.0)
        let body = SignedSameAppleIDPeerCard.transcript(
            version: 1,
            clusterID: seed.clusterID,
            epochNumber: seed.epochNumber,
            peer: peer,
            announcedAtUnixMillis: millis
        )
        let signingPriv = try Curve25519.Signing.PrivateKey(rawRepresentation: s.ed25519PrivateKeyRaw)
        let sig = try signingPriv.signature(for: body)
        var macInput = body
        TrustedPeerDevice.appendLengthPrefixed(sig, to: &macInput)
        let mac = Data(HMAC<SHA256>.authenticationCode(for: macInput, using: seed.derivePeerAnnouncementAuthKey()))
        return SignedSameAppleIDPeerCard(
            version: 1,
            clusterID: seed.clusterID,
            epochNumber: seed.epochNumber,
            peer: peer,
            announcedAtUnixMillis: millis,
            ed25519SelfSignature: sig,
            clusterHMACTag: mac
        )
    }

    @discardableResult
    public func ingestVerifiedSameAppleIDPeer(
        _ card: SignedSameAppleIDPeerCard,
        activeSeed: SameAppleIDCloudSyncSeed
    ) throws -> Bool {
        guard card.verify(against: activeSeed) else { return false }
        lock.lock()
        defer { lock.unlock() }
        var s = try resolvedStateLocked()
        let peerID = card.peer.deviceID
        guard peerID != s.localDeviceID,
              !s.revokedPeerDeviceIDs.contains(peerID) else { return false }

        if let idx = s.trustedPeers.firstIndex(where: { $0.deviceID == peerID }) {
            let existing = s.trustedPeers[idx]
            let keysChanged = (existing.ed25519PublicKey != card.peer.ed25519PublicKey)
                || (existing.kemPublicKey != card.peer.kemPublicKey)
                || (existing.fallbackX25519PublicKey != card.peer.fallbackX25519PublicKey)
            if keysChanged || existing.deviceName != card.peer.deviceName || existing.platform != card.peer.platform {
                var updated = card.peer
                updated.linkedAt = existing.linkedAt
                updated.lastSyncedAt = existing.lastSyncedAt
                s.trustedPeers[idx] = updated
                if existing.ed25519PublicKey != card.peer.ed25519PublicKey {
                    let chainPrefix = "mesh:\(s.epochNumber):\(peerID.uuidString)"
                    s.receiverNextStepByPeer.removeValue(forKey: chainPrefix)
                    s.receiverChainKeyByPeer.removeValue(forKey: chainPrefix)
                }
                _state = s
                try persistLocked(s)
            }
            return false
        }

        s.trustedPeers.append(card.peer)
        s.lastExportedChangeSeq = 0
        s.lastExportedSeqByTransport.removeValue(forKey: "cloudkit")
        s.lastExportedSeqByTransport.removeValue(forKey: "icloud-drive")
        _state = s
        try persistLocked(s)
        return true
    }

    /// Explicit user-triggered reconnect when this device was previously unlinked: rotates a fresh local device identity
    /// and keypair so it can cleanly rejoin the Apple ID sync cluster without reusing a revoked device ID.
    @discardableResult
    public func rotateLocalDeviceIdentityForSameAppleIDReconnect() throws -> UUID {
        lock.lock()
        defer { lock.unlock() }
        let prev = try resolvedStateLocked()
        var fresh = try Self.makeFreshPersistedState(
            defaultDeviceName: prev.localDeviceName,
            platform: prev.localPlatform
        )
        fresh.revokedPeerDeviceIDs = prev.revokedPeerDeviceIDs.filter { $0 != fresh.localDeviceID }
        _state = fresh
        transientReadOnlyDescriptor = nil
        try persistLocked(fresh)
        return fresh.localDeviceID
    }

    // MARK: Forward-Secret Symmetric Hash Ratchet (`HKDF-SHA256`)

    fileprivate func nextOutboundMessageKeyAndSign(channel: SyncRatchetChannel = .mesh) throws -> (
        epoch: UInt64,
        senderID: UUID,
        step: UInt64,
        messageKey: SymmetricKey,
        blindIDKey: SymmetricKey,
        signingKey: Curve25519.Signing.PrivateKey
    ) {
        lock.lock()
        defer { lock.unlock() }

        var s = try resolvedStateLocked()
        let currentChain = s.senderChainKeyData
            ?? Self.deriveInitialChainKey(rootKeyData: s.syncRootKeyData, epoch: s.epochNumber, senderID: s.localDeviceID, channel: channel)
        let step = s.senderNextStep
        let (msgKeyData, nextChainData) = Self.ratchetStep(chainKey: currentChain, step: step)
        s.senderChainKeyData = nextChainData
        s.senderNextStep = step &+ 1
        _state = s
        try persistLocked(s)
        let blindKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: s.syncRootKeyData),
            salt: Data("curio.blind.id.v1".utf8),
            info: Data("epoch:\(s.epochNumber)".utf8),
            outputByteCount: 32
        )
        let sigKey = try Curve25519.Signing.PrivateKey(rawRepresentation: s.ed25519PrivateKeyRaw)
        return (s.epochNumber, s.localDeviceID, step, SymmetricKey(data: msgKeyData), blindKey, sigKey)
    }

    /// Unified per-peer skip window and deterministic FIFO skipped-key cache bounds (`SEC-16`).
    public static let maxSkippedStepsPerPeer: UInt64 = 256
    public static let maxCachedSkippedKeysPerPeer: Int = 256
    public static let maxTotalSkippedKeys: Int = 512

    private static func parseSkippedKeyComponents(_ key: String) -> (epoch: UInt64, peerPrefix: String, step: UInt64)? {
        let parts = key.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let ep = UInt64(parts[0]),
              let st = UInt64(parts[2]) else {
            return nil
        }
        return (ep, "\(parts[0]):\(parts[1])", st)
    }

    /// Derives the inbound message key and sender signing key WITHOUT mutating persisted ratchet state,
    /// so signature verification, AES-GCM decryption, and SQLite transaction commit must succeed before advancing!
    fileprivate func peekInboundMessageKey(
        epoch: UInt64,
        senderID: UUID,
        step: UInt64,
        channel: SyncRatchetChannel = .mesh
    ) throws -> (messageKey: SymmetricKey, senderSigningPub: Curve25519.Signing.PublicKey, commitToken: InboundRatchetCommitToken) {
        lock.lock()
        defer { lock.unlock() }

        let s = try resolvedStateLocked()
        guard epoch == s.epochNumber else {
            throw CurioSyncError.staleOrUnknownEpoch(epoch)
        }
        guard let peerIndex = s.trustedPeers.firstIndex(where: { $0.deviceID == senderID }) else {
            throw CurioSyncError.untrustedOrRevokedSender(senderID)
        }
        let senderPub = try Curve25519.Signing.PublicKey(rawRepresentation: s.trustedPeers[peerIndex].ed25519PublicKey)

        let peerKey = "\(epoch):\(senderID.uuidString)"
        let skippedId = "\(epoch):\(senderID.uuidString):\(step)"

        if let skippedData = s.skippedMessageKeys[skippedId] {
            let token = InboundRatchetCommitToken(
                channel: channel,
                epoch: epoch,
                senderID: senderID,
                step: step,
                peerKey: peerKey,
                consumedSkippedId: skippedId,
                updatedNextStep: nil,
                updatedChainKey: nil,
                newlySkippedKeysOrdered: []
            )
            return (SymmetricKey(data: skippedData), senderPub, token)
        }

        var expectedStep = s.receiverNextStepByPeer[peerKey] ?? 0
        guard step >= expectedStep else {
            throw CurioSyncError.replayOrDuplicateStep(step)
        }
        guard step - expectedStep <= Self.maxSkippedStepsPerPeer else {
            throw CurioSyncError.envelopeTamperedOrCorrupted
        }

        var chain = s.receiverChainKeyByPeer[peerKey]
            ?? Self.deriveInitialChainKey(rootKeyData: s.syncRootKeyData, epoch: epoch, senderID: senderID, channel: channel)

        var stagedSkippedOrdered: [(key: String, value: Data)] = []
        stagedSkippedOrdered.reserveCapacity(Int(step - expectedStep))
        while expectedStep < step {
            let (skippedMsg, nextChain) = Self.ratchetStep(chainKey: chain, step: expectedStep)
            stagedSkippedOrdered.append(("\(epoch):\(senderID.uuidString):\(expectedStep)", skippedMsg))
            chain = nextChain
            expectedStep &+= 1
        }

        let (targetMsgKey, finalNextChain) = Self.ratchetStep(chainKey: chain, step: step)
        let token = InboundRatchetCommitToken(
            channel: channel,
            epoch: epoch,
            senderID: senderID,
            step: step,
            peerKey: peerKey,
            consumedSkippedId: nil,
            updatedNextStep: step &+ 1,
            updatedChainKey: finalNextChain,
            newlySkippedKeysOrdered: stagedSkippedOrdered
        )
        return (SymmetricKey(data: targetMsgKey), senderPub, token)
    }

    func commitInboundMessageKey(_ token: InboundRatchetCommitToken) throws {
        lock.lock()
        defer { lock.unlock() }

        var s = try resolvedStateLocked()
        guard token.epoch == s.epochNumber else { return }
        if let peerIndex = s.trustedPeers.firstIndex(where: { $0.deviceID == token.senderID }) {
            s.trustedPeers[peerIndex].lastSyncedAt = Date()
        }

        if let skippedId = token.consumedSkippedId {
            s.skippedMessageKeys.removeValue(forKey: skippedId)
        } else if let nextStep = token.updatedNextStep, let nextChain = token.updatedChainKey {
            let currentNext = s.receiverNextStepByPeer[token.peerKey] ?? 0
            if nextStep > currentNext {
                for entry in token.newlySkippedKeysOrdered {
                    if let parsed = Self.parseSkippedKeyComponents(entry.key), parsed.step >= currentNext {
                        s.skippedMessageKeys[entry.key] = entry.value
                    }
                }
                s.receiverNextStepByPeer[token.peerKey] = nextStep
                s.receiverChainKeyByPeer[token.peerKey] = nextChain
            }
        }

        // SEC-16: Deterministic FIFO eviction (never `Dictionary.keys.first` randomized SipHash eviction!):
        // 1. Purge any stale-epoch keys first.
        let staleKeys = s.skippedMessageKeys.keys.filter { key in
            guard let parsed = Self.parseSkippedKeyComponents(key) else { return true }
            return parsed.epoch < s.epochNumber
        }
        for k in staleKeys {
            s.skippedMessageKeys.removeValue(forKey: k)
        }
        // 2. Enforce per-peer cache cap (`maxCachedSkippedKeysPerPeer = 256`) by evicting oldest lowest-step keys first.
        var keysByPeer: [String: [(key: String, step: UInt64)]] = [:]
        for key in s.skippedMessageKeys.keys {
            if let parsed = Self.parseSkippedKeyComponents(key) {
                keysByPeer[parsed.peerPrefix, default: []].append((key, parsed.step))
            }
        }
        for (_, var peerEntries) in keysByPeer where peerEntries.count > Self.maxCachedSkippedKeysPerPeer {
            peerEntries.sort { $0.step < $1.step }
            let overflow = peerEntries.count - Self.maxCachedSkippedKeysPerPeer
            for idx in 0..<overflow {
                s.skippedMessageKeys.removeValue(forKey: peerEntries[idx].key)
            }
        }
        // 3. Enforce global cache cap (`maxTotalSkippedKeys = 512`) deterministically by `(epoch ASC, step ASC, key ASC)`.
        if s.skippedMessageKeys.count > Self.maxTotalSkippedKeys {
            let sortedAll = s.skippedMessageKeys.keys.sorted { lhs, rhs in
                let lp = Self.parseSkippedKeyComponents(lhs) ?? (0, "", 0)
                let rp = Self.parseSkippedKeyComponents(rhs) ?? (0, "", 0)
                if lp.epoch != rp.epoch { return lp.epoch < rp.epoch }
                if lp.step != rp.step { return lp.step < rp.step }
                return lhs < rhs
            }
            let overflow = s.skippedMessageKeys.count - Self.maxTotalSkippedKeys
            for idx in 0..<overflow {
                s.skippedMessageKeys.removeValue(forKey: sortedAll[idx])
            }
        }

        _state = s
        try persistLocked(s)
    }

    private static func deriveInitialChainKey(
        rootKeyData: Data,
        epoch: UInt64,
        senderID: UUID,
        channel: SyncRatchetChannel
    ) -> Data {
        _ = channel
        let derived = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: rootKeyData),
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

    private static func makeDescriptor(from s: PersistedSyncKeyringState) -> TrustedPeerDevice {
        TrustedPeerDevice(
            deviceID: s.localDeviceID,
            deviceName: s.localDeviceName,
            platform: s.localPlatform,
            ed25519PublicKey: s.ed25519PublicKeyRaw,
            kemAlgorithm: s.kemAlgorithm,
            kemPublicKey: s.kemPublicKeyRaw,
            fallbackX25519PublicKey: s.fallbackX25519PublicKeyRaw
        )
    }

    private func persistLocked(_ s: PersistedSyncKeyringState) throws {
        let data = try JSONEncoder().encode(s)
        try secretStore.writeData(data, account: accountKey)
    }

    private static func joinTranscript(sessionID: UUID, hostFingerprint: Data, joiner: TrustedPeerDevice) -> Data {
        var d = Data("CURIO-PAIR-V2:".utf8)
        TrustedPeerDevice.appendLengthPrefixed(Data(sessionID.uuidString.uppercased().utf8), to: &d)
        TrustedPeerDevice.appendLengthPrefixed(hostFingerprint, to: &d)
        TrustedPeerDevice.appendLengthPrefixed(Data(joiner.deviceID.uuidString.uppercased().utf8), to: &d)
        TrustedPeerDevice.appendLengthPrefixed(Data(joiner.kemAlgorithm.rawValue.utf8), to: &d)
        TrustedPeerDevice.appendLengthPrefixed(joiner.ed25519PublicKey, to: &d)
        TrustedPeerDevice.appendLengthPrefixed(joiner.kemPublicKey, to: &d)
        TrustedPeerDevice.appendLengthPrefixed(joiner.fallbackX25519PublicKey ?? Data(), to: &d)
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
    public var channel: SyncRatchetChannel

    private enum CodingKeys: String, CodingKey {
        case blindedEnvelopeID
        case epochNumber
        case senderDeviceID
        case ratchetStep
        case paddedBucketSize
        case sealedCiphertext
        case senderSignature
        case channel
    }

    public init(
        blindedEnvelopeID: String,
        epochNumber: UInt64,
        senderDeviceID: UUID,
        ratchetStep: UInt64,
        paddedBucketSize: Int,
        sealedCiphertext: Data,
        senderSignature: Data,
        channel: SyncRatchetChannel = .mesh
    ) {
        self.blindedEnvelopeID = blindedEnvelopeID
        self.epochNumber = epochNumber
        self.senderDeviceID = senderDeviceID
        self.ratchetStep = ratchetStep
        self.paddedBucketSize = paddedBucketSize
        self.sealedCiphertext = sealedCiphertext
        self.senderSignature = senderSignature
        self.channel = channel
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        blindedEnvelopeID = try c.decode(String.self, forKey: .blindedEnvelopeID)
        epochNumber = try c.decode(UInt64.self, forKey: .epochNumber)
        senderDeviceID = try c.decode(UUID.self, forKey: .senderDeviceID)
        ratchetStep = try c.decode(UInt64.self, forKey: .ratchetStep)
        paddedBucketSize = try c.decode(Int.self, forKey: .paddedBucketSize)
        sealedCiphertext = try c.decode(Data.self, forKey: .sealedCiphertext)
        senderSignature = try c.decode(Data.self, forKey: .senderSignature)
        channel = try c.decodeIfPresent(SyncRatchetChannel.self, forKey: .channel) ?? .mesh
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(blindedEnvelopeID, forKey: .blindedEnvelopeID)
        try c.encode(epochNumber, forKey: .epochNumber)
        try c.encode(senderDeviceID, forKey: .senderDeviceID)
        try c.encode(ratchetStep, forKey: .ratchetStep)
        try c.encode(paddedBucketSize, forKey: .paddedBucketSize)
        try c.encode(sealedCiphertext, forKey: .sealedCiphertext)
        try c.encode(senderSignature, forKey: .senderSignature)
        if channel != .mesh {
            try c.encode(channel, forKey: .channel)
        }
    }

    /// Compresses, prefixes exact length, pads with CSPRNG bytes to a uniform bucket (`4 KB` / `64 KB` / `1 MB`),
    /// encrypts with the one-time ratcheted `AES-256-GCM` key, and assigns a blinded `HMAC` filename ID.
    public static func seal(
        plaintextJSON: Data,
        using keyring: CurioSyncKeyring,
        channel: SyncRatchetChannel = .mesh
    ) throws -> PaddedSealedEnvelope {
        let paddedPlaintext = try buildPaddedPlaintext(plaintextJSON)
        let targetBucket = paddedPlaintext.count

        let material = try keyring.nextOutboundMessageKeyAndSign(channel: channel)
        let aad = Self.envelopeAAD(
            epoch: material.epoch,
            senderID: material.senderID,
            step: material.step,
            bucketSize: targetBucket,
            channel: channel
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
            senderSignature: sig,
            channel: channel
        )
    }

    public func open(using keyring: CurioSyncKeyring, channel expectedChannel: SyncRatchetChannel? = nil) throws -> Data {
        let (plaintext, commitToken) = try openAndStageCommit(using: keyring, channel: expectedChannel)
        try keyring.commitInboundMessageKey(commitToken)
        return plaintext
    }

    /// Verifies Ed25519 signature, decrypts AES-256-GCM, and validates framing BEFORE committing the ratchet step.
    public func openAndStageCommit(
        using keyring: CurioSyncKeyring,
        channel expectedChannel: SyncRatchetChannel? = nil
    ) throws -> (plaintext: Data, commitToken: InboundRatchetCommitToken) {
        if let expectedChannel, expectedChannel != self.channel {
            throw CurioSyncError.invalidSignature
        }
        let resolvedChannel = expectedChannel ?? self.channel
        let aad = Self.envelopeAAD(
            epoch: epochNumber,
            senderID: senderDeviceID,
            step: ratchetStep,
            bucketSize: paddedBucketSize,
            channel: resolvedChannel
        )
        let (msgKey, senderPub, commitToken) = try keyring.peekInboundMessageKey(
            epoch: epochNumber,
            senderID: senderDeviceID,
            step: ratchetStep,
            channel: resolvedChannel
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

        let unpadded = try Self.unpadAndDecompressPlaintext(paddedPlaintext, expectedBucketSize: paddedBucketSize)
        return (unpadded, commitToken)
    }

    private static func buildPaddedPlaintext(_ plaintextJSON: Data) throws -> Data {
        let compressed = Self.compressLZFSE(plaintextJSON) ?? plaintextJSON
        let isCompressed: UInt8 = (compressed.count < plaintextJSON.count) ? 1 : 0
        let bodyBytes = isCompressed == 1 ? compressed : plaintextJSON
        let framedLength = 5 + bodyBytes.count
        let targetBucket = selectBucketSize(for: framedLength)

        var paddedPlaintext = Data(capacity: targetBucket)
        let countU32 = UInt32(bodyBytes.count).bigEndian
        paddedPlaintext.append(isCompressed)
        withUnsafeBytes(of: countU32) { paddedPlaintext.append(contentsOf: $0) }
        paddedPlaintext.append(bodyBytes)

        let padCount = targetBucket - paddedPlaintext.count
        if padCount > 0 {
            let randomPad = try PBKDF2KeyDerivator.randomSalt(byteCount: padCount)
            paddedPlaintext.append(randomPad)
        }
        return paddedPlaintext
    }

    private static func unpadAndDecompressPlaintext(_ paddedPlaintext: Data, expectedBucketSize: Int) throws -> Data {
        guard paddedPlaintext.count == expectedBucketSize, paddedPlaintext.count >= 5 else {
            throw CurioSyncError.envelopeTamperedOrCorrupted
        }
        let s0 = paddedPlaintext.startIndex
        let isCompressed = paddedPlaintext[s0] == 1
        // SEC-17: Alignment-safe byte-wise big-endian assembly (never `.load(as: UInt32.self)`!)
        let b0 = UInt32(paddedPlaintext[paddedPlaintext.index(s0, offsetBy: 1)])
        let b1 = UInt32(paddedPlaintext[paddedPlaintext.index(s0, offsetBy: 2)])
        let b2 = UInt32(paddedPlaintext[paddedPlaintext.index(s0, offsetBy: 3)])
        let b3 = UInt32(paddedPlaintext[paddedPlaintext.index(s0, offsetBy: 4)])
        let payloadLen = Int((b0 << 24) | (b1 << 16) | (b2 << 8) | b3)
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

    private static func envelopeAAD(
        epoch: UInt64,
        senderID: UUID,
        step: UInt64,
        bucketSize: Int,
        channel: SyncRatchetChannel
    ) -> Data {
        _ = channel
        return Data("CURIO-ENV-V1:\(epoch):\(senderID.uuidString.uppercased()):\(step):\(bucketSize)".utf8)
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

    private static let maxDecompressedEnvelopeBytes = 32 * 1024 * 1024

    private static func decompressLZFSE(_ data: Data) -> Data? {
        guard !data.isEmpty else { return Data() }
        var dstCap = min(max(data.count * 6, 8_192), maxDecompressedEnvelopeBytes)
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
            if dstCap >= maxDecompressedEnvelopeBytes {
                break
            }
            dstCap = min(dstCap * 4, maxDecompressedEnvelopeBytes)
        }
        return nil
    }
}

