import CryptoKit
import Foundation
import Security

// MARK: - 1. Synchronizable Data Protection Keychain Backend (`$(AppIdentifierPrefix)com.curiodb.app.shared`)

/// Result of reading the Same-Apple-ID Encrypted iCloud Sync seed from Synchronizable Keychain.
public enum SynchronizableKeychainReadResult: Sendable, Equatable {
    case found(Data)
    case notFound
    case notEntitled
    case failure(OSStatus)
}

/// Pluggable backend for reading/writing the zero-knowledge Same-Apple-ID sync cluster seed
/// in Apple's end-to-end encrypted Synchronizable Data Protection Keychain (`kSecAttrSynchronizable: true`).
public protocol SynchronizableKeychainBackendProtocol: Sendable {
    /// True when the current build/runtime is entitled to use Synchronizable Data Protection Keychain.
    var isAvailable: Bool { get }
    func readSeedData() -> SynchronizableKeychainReadResult
    func writeSeedData(_ data: Data) -> OSStatus
    func deleteSeedData() -> OSStatus
}

/// Production Synchronizable Data Protection Keychain backend targeting `$(AppIdentifierPrefix)com.curiodb.app.shared`
/// across App Store macOS, iOS, and iPadOS builds.
///
/// Security invariants:
/// - On macOS, verifies `keychain-access-groups` entitlement via `SecTaskCopyValueForEntitlement` BEFORE calling `SecItem*`,
///   guaranteeing Direct `.dmg` and `swift test` runners never fall back to legacy `login.keychain-db` or trigger OS password prompts.
/// - Always passes `kSecUseDataProtectionKeychain: true` and `kSecAttrSynchronizable: true` so the item is protected
///   end-to-end by Apple iCloud Keychain escrow rather than server-readable CloudKit storage.
public struct SystemSynchronizableKeychainBackend: SynchronizableKeychainBackendProtocol {
    public static let sharedAccessGroupSuffix = ".com.curiodb.app.shared"
    public static let defaultService = "com.curiodb.app.sync.same-apple-id.v1"
    public static let defaultAccount = "cluster_seed_v1"

    public let service: String
    public let account: String

    public init(
        service: String = SystemSynchronizableKeychainBackend.defaultService,
        account: String = SystemSynchronizableKeychainBackend.defaultAccount
    ) {
        self.service = service
        self.account = account
    }

    public static func resolvedEntitledSharedAccessGroup() -> String? {
        #if os(macOS)
        guard let task = SecTaskCreateFromSelf(nil) else { return nil }
        guard let raw = SecTaskCopyValueForEntitlement(task, "keychain-access-groups" as CFString, nil) else {
            return nil
        }
        if let groups = raw as? [String] {
            return groups.first { $0.hasSuffix(sharedAccessGroupSuffix) }
        }
        return nil
        #else
        return nil
        #endif
    }

    public static func isCurrentProcessEntitled() -> Bool {
        #if os(macOS)
        return resolvedEntitledSharedAccessGroup() != nil
        #elseif os(iOS)
        if ProcessInfo.processInfo.environment["XCTestBundlePath"] != nil,
           Bundle.main.bundleIdentifier != "com.curiodb.app" {
            return false
        }
        return true
        #else
        return false
        #endif
    }

    public var isAvailable: Bool {
        Self.isCurrentProcessEntitled()
    }

    private func baseQuery() -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecUseDataProtectionKeychain as String: true,
            kSecAttrSynchronizable as String: kCFBooleanTrue as Any
        ]
        if let explicitGroup = Self.resolvedEntitledSharedAccessGroup() {
            query[kSecAttrAccessGroup as String] = explicitGroup
        }
        return query
    }

    public func readSeedData() -> SynchronizableKeychainReadResult {
        guard isAvailable else { return .notEntitled }
        var query = baseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        switch status {
        case errSecSuccess:
            if let data = item as? Data {
                return .found(data)
            }
            return .notFound
        case errSecItemNotFound:
            return .notFound
        case errSecMissingEntitlement:
            return .notEntitled
        default:
            return .failure(status)
        }
    }

    public func writeSeedData(_ data: Data) -> OSStatus {
        guard isAvailable else { return errSecMissingEntitlement }
        let query = baseQuery()
        let updateAttrs: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, updateAttrs as CFDictionary)
        if updateStatus == errSecSuccess {
            return errSecSuccess
        }
        if updateStatus == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            if addStatus == errSecDuplicateItem {
                return SecItemUpdate(query as CFDictionary, updateAttrs as CFDictionary)
            }
            return addStatus
        }
        return updateStatus
    }

    public func deleteSeedData() -> OSStatus {
        guard isAvailable else { return errSecMissingEntitlement }
        let status = SecItemDelete(baseQuery() as CFDictionary)
        if status == errSecItemNotFound {
            return errSecSuccess
        }
        return status
    }
}

/// Thread-safe in-memory Synchronizable Keychain backend for deterministic multi-device unit & integration tests.
public final class InMemorySynchronizableKeychainBackend: SynchronizableKeychainBackendProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var storedSeedData: Data?
    private var entitledFlag: Bool

    public init(initialSeedData: Data? = nil, isEntitled: Bool = true) {
        self.storedSeedData = initialSeedData
        self.entitledFlag = isEntitled
    }

    public var isAvailable: Bool {
        lock.lock()
        defer { lock.unlock() }
        return entitledFlag
    }

    public func setEntitled(_ entitled: Bool) {
        lock.lock()
        entitledFlag = entitled
        lock.unlock()
    }

    public func peekRawData() -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return storedSeedData
    }

    public func readSeedData() -> SynchronizableKeychainReadResult {
        lock.lock()
        defer { lock.unlock() }
        guard entitledFlag else { return .notEntitled }
        guard let data = storedSeedData else { return .notFound }
        return .found(data)
    }

    public func writeSeedData(_ data: Data) -> OSStatus {
        lock.lock()
        defer { lock.unlock() }
        guard entitledFlag else { return errSecMissingEntitlement }
        storedSeedData = data
        return errSecSuccess
    }

    public func deleteSeedData() -> OSStatus {
        lock.lock()
        defer { lock.unlock() }
        guard entitledFlag else { return errSecMissingEntitlement }
        storedSeedData = nil
        return errSecSuccess
    }
}

// MARK: - 2. `SameAppleIDCloudSyncSeed` (Stored Strictly in E2EE Synchronizable Keychain — NEVER in CloudKit)

/// Zero-knowledge Same-Apple-ID sync bootstrap seed synchronized exclusively through Apple's end-to-end encrypted
/// iCloud Keychain (`kSecAttrSynchronizable: true`). CloudKit never receives this struct or any key material.
public struct SameAppleIDCloudSyncSeed: Codable, Sendable, Equatable {
    public var version: Int
    public var clusterID: UUID
    public var epochNumber: UInt64
    public var syncRootKeyData: Data
    public var createdAtUnixMillis: Int64
    public var originDeviceID: UUID
    public var revokedDeviceIDs: [UUID]
    /// Present ONLY when Everyday Touch ID / Face ID Keychain Mode is active (`!isRAMOnlyPassphraseMode`).
    /// Strictly `nil` whenever RAM-Only Passphrase Mode is enabled.
    public var vaultRecoveryKey: String?
    /// Fallback 32-byte raw Vault DEK strictly for Everyday Keychain workspaces restored from `.curioarchive` without a Crockford string;
    /// strictly `nil` whenever RAM-Only Passphrase Mode is enabled.
    public var vaultRawDEK: Data?

    public init(
        version: Int = 1,
        clusterID: UUID = UUID(),
        epochNumber: UInt64,
        syncRootKeyData: Data,
        createdAtUnixMillis: Int64 = FieldValue.clampedInt64(Date().timeIntervalSince1970 * 1000.0),
        originDeviceID: UUID,
        revokedDeviceIDs: [UUID] = [],
        vaultRecoveryKey: String? = nil,
        vaultRawDEK: Data? = nil
    ) {
        self.version = version
        self.clusterID = clusterID
        self.epochNumber = epochNumber
        self.syncRootKeyData = syncRootKeyData
        self.createdAtUnixMillis = createdAtUnixMillis
        self.originDeviceID = originDeviceID
        self.revokedDeviceIDs = revokedDeviceIDs
        self.vaultRecoveryKey = vaultRecoveryKey
        self.vaultRawDEK = vaultRawDEK
    }

    public var isWellFormed: Bool {
        version == 1 && epochNumber >= 1 && syncRootKeyData.count == 32
    }

    /// Deterministic split-brain resolution when two offline devices independently initialized seeds
    /// before iCloud Keychain converged:
    /// 1. Higher `epochNumber` always wins (so revocations and post-quantum epoch rotations win).
    /// 2. Equal `epochNumber` with different `syncRootKeyData`: earlier `createdAtUnixMillis` (older established workspace) wins,
    ///    tie-breaking deterministically by lexicographically smaller `clusterID.uuidString.uppercased()`.
    public func supersedes(_ other: SameAppleIDCloudSyncSeed) -> Bool {
        if epochNumber != other.epochNumber {
            return epochNumber > other.epochNumber
        }
        if syncRootKeyData == other.syncRootKeyData && clusterID == other.clusterID {
            let selfRevoked = Set(revokedDeviceIDs)
            let otherRevoked = Set(other.revokedDeviceIDs)
            if selfRevoked != otherRevoked {
                return selfRevoked.count > otherRevoked.count
            }
            if vaultRecoveryKey != nil && other.vaultRecoveryKey == nil {
                return true
            }
            if vaultRawDEK != nil && other.vaultRawDEK == nil {
                return true
            }
            return false
        }
        if createdAtUnixMillis != other.createdAtUnixMillis {
            return createdAtUnixMillis < other.createdAtUnixMillis
        }
        return clusterID.uuidString.uppercased() < other.clusterID.uuidString.uppercased()
    }

    /// Derives a domain-separated 256-bit `HMAC-SHA256` key proving possession of `syncRootKeyData`
    /// without revealing `syncRootKeyData` or colliding with ratchet message keys.
    public func derivePeerAnnouncementAuthKey() -> SymmetricKey {
        HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: syncRootKeyData),
            salt: Data("curio.same-apple-id.peer-auth.v1".utf8),
            info: Data("cluster:\(clusterID.uuidString.uppercased()):epoch:\(epochNumber)".utf8),
            outputByteCount: 32
        )
    }
}

// MARK: - 3. `SignedSameAppleIDPeerCard` (Zero-Knowledge Authenticated Public Peer Announcement in CloudKit / Ubiquity)

/// Cryptographically authenticated public-key peer card published to `CurioZeroKnowledgeZone` (or `.curiopeer` in Mode B).
///
/// Contains ZERO collection names, ZERO user metadata, and ZERO secret keys — only the device's public `TrustedPeerDevice`
/// descriptor (padded/opaque), an `Ed25519` self-signature proving identity private-key possession, and an `HMAC-SHA256`
/// tag under `SameAppleIDCloudSyncSeed.derivePeerAnnouncementAuthKey()` proving possession of the active iCloud Keychain seed.
public struct SignedSameAppleIDPeerCard: Codable, Sendable, Equatable {
    public var version: Int
    public var clusterID: UUID
    public var epochNumber: UInt64
    public var peer: TrustedPeerDevice
    public var announcedAtUnixMillis: Int64
    public var ed25519SelfSignature: Data
    public var clusterHMACTag: Data

    public static func transcript(
        version: Int,
        clusterID: UUID,
        epochNumber: UInt64,
        peer: TrustedPeerDevice,
        announcedAtUnixMillis: Int64
    ) -> Data {
        var out = Data("CURIO-APPLEID-PEER-V1:".utf8)
        TrustedPeerDevice.appendLengthPrefixed(Data("\(version)".utf8), to: &out)
        TrustedPeerDevice.appendLengthPrefixed(Data(clusterID.uuidString.uppercased().utf8), to: &out)
        TrustedPeerDevice.appendLengthPrefixed(Data("\(epochNumber)".utf8), to: &out)
        TrustedPeerDevice.appendLengthPrefixed(Data("\(announcedAtUnixMillis)".utf8), to: &out)
        TrustedPeerDevice.appendLengthPrefixed(Data(peer.deviceID.uuidString.uppercased().utf8), to: &out)
        TrustedPeerDevice.appendLengthPrefixed(Data(peer.deviceName.utf8), to: &out)
        TrustedPeerDevice.appendLengthPrefixed(Data(peer.platform.utf8), to: &out)
        TrustedPeerDevice.appendLengthPrefixed(Data(peer.kemAlgorithm.rawValue.utf8), to: &out)
        TrustedPeerDevice.appendLengthPrefixed(peer.ed25519PublicKey, to: &out)
        TrustedPeerDevice.appendLengthPrefixed(peer.kemPublicKey, to: &out)
        TrustedPeerDevice.appendLengthPrefixed(peer.fallbackX25519PublicKey ?? Data(), to: &out)
        return out
    }

    public func verify(against seed: SameAppleIDCloudSyncSeed) -> Bool {
        guard version == 1,
              clusterID == seed.clusterID,
              epochNumber == seed.epochNumber,
              !seed.revokedDeviceIDs.contains(peer.deviceID),
              let signingPub = try? Curve25519.Signing.PublicKey(rawRepresentation: peer.ed25519PublicKey) else {
            return false
        }
        let body = Self.transcript(
            version: version,
            clusterID: clusterID,
            epochNumber: epochNumber,
            peer: peer,
            announcedAtUnixMillis: announcedAtUnixMillis
        )
        guard signingPub.isValidSignature(ed25519SelfSignature, for: body) else {
            return false
        }
        var macInput = body
        TrustedPeerDevice.appendLengthPrefixed(ed25519SelfSignature, to: &macInput)
        let authKey = seed.derivePeerAnnouncementAuthKey()
        return HMAC<SHA256>.isValidAuthenticationCode(
            clusterHMACTag,
            authenticating: macInput,
            using: authKey
        )
    }
}

// MARK: - 4. `SameAppleIDKeychainBootstrap` Coordinator

public struct SameAppleIDBootstrapReconcileResult: Sendable {
    public var activeSeed: SameAppleIDCloudSyncSeed?
    public var localPeerCard: SignedSameAppleIDPeerCard?
    public var didAdoptNewClusterKey: Bool
    public var isLocalDeviceRevoked: Bool
}

public enum SameAppleIDKeychainBootstrap {
    /// Synchronously scrubs `vaultRecoveryKey` and `vaultRawDEK` from any existing Same-Apple-ID Keychain seed
    /// whenever the user enables **RAM-Only Passphrase Mode** (`SEC-04`).
    public static func scrubSyncedVaultMaterialIfPresent(
        from backend: SynchronizableKeychainBackendProtocol = SystemSynchronizableKeychainBackend()
    ) {
        guard backend.isAvailable,
              case .found(let raw) = backend.readSeedData(),
              var decoded = try? JSONDecoder().decode(SameAppleIDCloudSyncSeed.self, from: raw),
              decoded.vaultRecoveryKey != nil || decoded.vaultRawDEK != nil else {
            return
        }
        decoded.vaultRecoveryKey = nil
        decoded.vaultRawDEK = nil
        if let updated = try? JSONEncoder().encode(decoded) {
            _ = backend.writeSeedData(updated)
        }
    }

    /// Reconciles the local `CurioSyncKeyring` and `CurioVaultKeyManager` with Apple's Synchronizable Data Protection Keychain,
    /// returning the active `SameAppleIDCloudSyncSeed` and a freshly authenticated `SignedSameAppleIDPeerCard` for this device.
    public static func reconcile(
        keyring: CurioSyncKeyring,
        vaultKeyManager: CurioVaultKeyManager,
        backend: SynchronizableKeychainBackendProtocol,
        now: Date = Date()
    ) throws -> SameAppleIDBootstrapReconcileResult {
        guard backend.isAvailable else {
            return SameAppleIDBootstrapReconcileResult(
                activeSeed: nil,
                localPeerCard: nil,
                didAdoptNewClusterKey: false,
                isLocalDeviceRevoked: false
            )
        }

        let localSnap = try keyring.currentClusterSnapshot()
        let isRAMOnly = vaultKeyManager.isRAMOnlyPassphraseMode
        let localRecoveryKey: String? = isRAMOnly ? nil : vaultKeyManager.readExistingKeychainRecoveryKeyIfPresent()
        let localRawDEK: Data? = (isRAMOnly || localRecoveryKey != nil) ? nil : vaultKeyManager.readExistingKeychainRawDEKIfPresent()

        let readResult = backend.readSeedData()
        switch readResult {
        case .notEntitled, .failure:
            return SameAppleIDBootstrapReconcileResult(
                activeSeed: nil,
                localPeerCard: nil,
                didAdoptNewClusterKey: false,
                isLocalDeviceRevoked: false
            )

        case .notFound:
            // First device in this Apple ID to enable Encrypted iCloud Sync -> publish local keyring's root key as the cluster seed!
            let freshSeed = SameAppleIDCloudSyncSeed(
                clusterID: localSnap.sameAppleIDClusterID ?? UUID(),
                epochNumber: localSnap.epochNumber,
                syncRootKeyData: localSnap.syncRootKeyData,
                createdAtUnixMillis: localSnap.clusterCreatedAtUnixMillis
                    ?? FieldValue.clampedInt64(now.timeIntervalSince1970 * 1000.0),
                originDeviceID: localSnap.localDeviceID,
                revokedDeviceIDs: Array(localSnap.revokedPeerDeviceIDs),
                vaultRecoveryKey: localRecoveryKey,
                vaultRawDEK: localRawDEK
            )
            let encoded = try JSONEncoder().encode(freshSeed)
            guard backend.writeSeedData(encoded) == errSecSuccess else {
                return SameAppleIDBootstrapReconcileResult(
                    activeSeed: nil,
                    localPeerCard: nil,
                    didAdoptNewClusterKey: false,
                    isLocalDeviceRevoked: false
                )
            }
            let didAdopt = try keyring.adoptSameAppleIDClusterSeed(freshSeed)
            let card = try keyring.makeSignedSameAppleIDPeerCard(for: freshSeed, now: now)
            return SameAppleIDBootstrapReconcileResult(
                activeSeed: freshSeed,
                localPeerCard: card,
                didAdoptNewClusterKey: didAdopt,
                isLocalDeviceRevoked: false
            )

        case .found(let rawData):
            guard var remoteSeed = try? JSONDecoder().decode(SameAppleIDCloudSyncSeed.self, from: rawData),
                  remoteSeed.isWellFormed else {
                // Corrupted entry -> replace cleanly with well-formed local seed
                let replacement = SameAppleIDCloudSyncSeed(
                    clusterID: localSnap.sameAppleIDClusterID ?? UUID(),
                    epochNumber: localSnap.epochNumber,
                    syncRootKeyData: localSnap.syncRootKeyData,
                    createdAtUnixMillis: FieldValue.clampedInt64(now.timeIntervalSince1970 * 1000.0),
                    originDeviceID: localSnap.localDeviceID,
                    revokedDeviceIDs: Array(localSnap.revokedPeerDeviceIDs),
                    vaultRecoveryKey: localRecoveryKey,
                    vaultRawDEK: localRawDEK
                )
                if let encoded = try? JSONEncoder().encode(replacement),
                   backend.writeSeedData(encoded) == errSecSuccess {
                    let didAdopt = try keyring.adoptSameAppleIDClusterSeed(replacement)
                    let card = try keyring.makeSignedSameAppleIDPeerCard(for: replacement, now: now)
                    return SameAppleIDBootstrapReconcileResult(
                        activeSeed: replacement,
                        localPeerCard: card,
                        didAdoptNewClusterKey: didAdopt,
                        isLocalDeviceRevoked: false
                    )
                }
                return SameAppleIDBootstrapReconcileResult(
                    activeSeed: nil,
                    localPeerCard: nil,
                    didAdoptNewClusterKey: false,
                    isLocalDeviceRevoked: false
                )
            }

            // Security check 1: If this device was explicitly unlinked/revoked by another device, never auto-rejoin silently!
            if remoteSeed.revokedDeviceIDs.contains(localSnap.localDeviceID) {
                return SameAppleIDBootstrapReconcileResult(
                    activeSeed: nil,
                    localPeerCard: nil,
                    didAdoptNewClusterKey: false,
                    isLocalDeviceRevoked: true
                )
            }

            // Security check 2: Split-brain / local-epoch-rotation convergence.
            // Only compare as a competing local cluster if THIS device already previously participated in a Same-Apple-ID cluster
            // or already has linked QR peers (e.g. local epoch rotation after unlinking a peer while offline).
            // A fresh standalone device (`sameAppleIDClusterID == nil && trustedPeers.isEmpty`) ALWAYS joins `remoteSeed`!
            var seedNeedsKeychainWrite = false
            if localSnap.sameAppleIDClusterID != nil || !localSnap.trustedPeers.isEmpty {
                let localCandidate = SameAppleIDCloudSyncSeed(
                    clusterID: localSnap.sameAppleIDClusterID ?? remoteSeed.clusterID,
                    epochNumber: localSnap.epochNumber,
                    syncRootKeyData: localSnap.syncRootKeyData,
                    createdAtUnixMillis: localSnap.clusterCreatedAtUnixMillis ?? remoteSeed.createdAtUnixMillis,
                    originDeviceID: localSnap.localDeviceID,
                    revokedDeviceIDs: Array(Set(remoteSeed.revokedDeviceIDs).union(localSnap.revokedPeerDeviceIDs)),
                    vaultRecoveryKey: isRAMOnly ? nil : (localRecoveryKey ?? remoteSeed.vaultRecoveryKey),
                    vaultRawDEK: isRAMOnly ? nil : (localRawDEK ?? remoteSeed.vaultRawDEK)
                )
                if localCandidate.supersedes(remoteSeed) {
                    remoteSeed = localCandidate
                    seedNeedsKeychainWrite = true
                }
            }

            // Security check 3: RAM-Only Passphrase Mode hygiene & Everyday Keychain Vault key sync.
            if isRAMOnly {
                if remoteSeed.vaultRecoveryKey != nil || remoteSeed.vaultRawDEK != nil {
                    remoteSeed.vaultRecoveryKey = nil
                    remoteSeed.vaultRawDEK = nil
                    seedNeedsKeychainWrite = true
                }
            } else {
                // Import synced Vault key onto this device if compatible (without unlocking UI biometric lock screen!)
                if let rk = remoteSeed.vaultRecoveryKey {
                    vaultKeyManager.adoptSyncedRecoveryKeyIfCompatible(rk)
                } else if let rawDEK = remoteSeed.vaultRawDEK {
                    vaultKeyManager.adoptSyncedRawDEKIfCompatible(rawDEK)
                }
                // Conversely, if this device just locked its first collection in Everyday Keychain Mode and `remoteSeed` doesn't have the Vault key yet, share it!
                if remoteSeed.vaultRecoveryKey == nil, let localRK = localRecoveryKey {
                    remoteSeed.vaultRecoveryKey = localRK
                    remoteSeed.vaultRawDEK = nil
                    seedNeedsKeychainWrite = true
                } else if remoteSeed.vaultRecoveryKey == nil, remoteSeed.vaultRawDEK == nil, let localRaw = localRawDEK {
                    remoteSeed.vaultRawDEK = localRaw
                    seedNeedsKeychainWrite = true
                }
            }

            if seedNeedsKeychainWrite, let encoded = try? JSONEncoder().encode(remoteSeed) {
                _ = backend.writeSeedData(encoded)
            }

            let didAdopt = try keyring.adoptSameAppleIDClusterSeed(remoteSeed)
            let card = try keyring.makeSignedSameAppleIDPeerCard(for: remoteSeed, now: now)
            return SameAppleIDBootstrapReconcileResult(
                activeSeed: remoteSeed,
                localPeerCard: card,
                didAdoptNewClusterKey: didAdopt,
                isLocalDeviceRevoked: false
            )
        }
    }

    /// Updates the Synchronizable Keychain seed immediately when a peer device is unlinked/revoked so:
    /// 1. The unlinked device sees `revokedDeviceIDs.contains(deviceID)` and cannot auto-rejoin.
    /// 2. Remaining and newly added Apple ID devices converge on the rotated post-quantum `(epochNumber, syncRootKeyData)`.
    public static func recordPeerRevocation(
        revokedDeviceID: UUID,
        keyring: CurioSyncKeyring,
        vaultKeyManager: CurioVaultKeyManager,
        backend: SynchronizableKeychainBackendProtocol,
        now: Date = Date()
    ) {
        guard backend.isAvailable,
              let snap = try? keyring.currentClusterSnapshot() else {
            return
        }
        let isRAMOnly = vaultKeyManager.isRAMOnlyPassphraseMode
        let localRK: String? = isRAMOnly ? nil : vaultKeyManager.readExistingKeychainRecoveryKeyIfPresent()
        let localRaw: Data? = (isRAMOnly || localRK != nil) ? nil : vaultKeyManager.readExistingKeychainRawDEKIfPresent()

        var existingRevoked = snap.revokedPeerDeviceIDs
        existingRevoked.insert(revokedDeviceID)
        var existingClusterID = snap.sameAppleIDClusterID ?? UUID()
        var createdMillis = snap.clusterCreatedAtUnixMillis ?? FieldValue.clampedInt64(now.timeIntervalSince1970 * 1000.0)

        if case .found(let raw) = backend.readSeedData(),
           let prev = try? JSONDecoder().decode(SameAppleIDCloudSyncSeed.self, from: raw) {
            existingClusterID = prev.clusterID
            createdMillis = prev.createdAtUnixMillis
            existingRevoked.formUnion(prev.revokedDeviceIDs)
        }

        let rotatedSeed = SameAppleIDCloudSyncSeed(
            clusterID: existingClusterID,
            epochNumber: snap.epochNumber,
            syncRootKeyData: snap.syncRootKeyData,
            createdAtUnixMillis: createdMillis,
            originDeviceID: snap.localDeviceID,
            revokedDeviceIDs: Array(existingRevoked),
            vaultRecoveryKey: localRK,
            vaultRawDEK: localRaw
        )
        if let encoded = try? JSONEncoder().encode(rotatedSeed) {
            _ = backend.writeSeedData(encoded)
        }
        _ = try? keyring.adoptSameAppleIDClusterSeed(rotatedSeed)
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
        static let cloudKitZoneChangeToken = "curio.sync.ckZoneChangeToken.v2"
        static let cloudKitZoneCreated = "curio.sync.ckZoneCreated.v2"
        static let sameAppleIDAutoSyncEnabled = "curio.sync.sameAppleIDAutoSyncEnabled"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var hasExplicitLocalPeerSyncPreference: Bool {
        lock.lock()
        defer { lock.unlock() }
        return defaults.object(forKey: Keys.localP2PEnabled) != nil
    }

    public var isLocalPeerSyncEnabled: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            if defaults.object(forKey: Keys.localP2PEnabled) == nil {
                return false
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

    /// Automatic Same-Apple-ID Encrypted iCloud Sync (`true` by default):
    /// bootstraps the shared zero-knowledge sync epoch key via E2EE iCloud Keychain (`kSecAttrSynchronizable`)
    /// so devices on the same Apple ID connect without scanning a QR code. Security maximalists can turn this OFF
    /// to require manual optical QR linking only.
    public var isSameAppleIDAutoSyncEnabled: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            if defaults.object(forKey: Keys.sameAppleIDAutoSyncEnabled) == nil {
                return true
            }
            return defaults.bool(forKey: Keys.sameAppleIDAutoSyncEnabled)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.sameAppleIDAutoSyncEnabled)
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
                return true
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

    public var cloudKitZoneChangeTokenData: Data? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return defaults.data(forKey: Keys.cloudKitZoneChangeToken)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.cloudKitZoneChangeToken)
            lock.unlock()
        }
    }

    public var isCloudKitZoneCreated: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            return defaults.bool(forKey: Keys.cloudKitZoneCreated)
        }
        set {
            lock.lock()
            defaults.set(newValue, forKey: Keys.cloudKitZoneCreated)
            lock.unlock()
        }
    }
}
