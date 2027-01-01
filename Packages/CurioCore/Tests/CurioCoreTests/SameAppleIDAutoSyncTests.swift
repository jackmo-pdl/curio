import Foundation
import Testing
@testable import CurioCore

/// Shared in-memory CloudKit `CurioZeroKnowledgeZone` simulator with realistic monotonic change tokens
/// so multiple simulated devices (`Mac`, `iPhone`, `iPad`) each maintain independent `CurioSyncSettings` cursors.
final class SharedMockCloudKitZoneServer: CloudKitZoneRelayBackend, @unchecked Sendable {
    private let lock = NSLock()
    private var nextVersion: Int = 1
    private var recordsByName: [String: (version: Int, record: CloudKitZoneStoredRecord)] = [:]
    private var deletionsByName: [String: Int] = [:]

    func allRawPayloads() -> [Data] {
        lock.withLock {
            recordsByName.values.map(\.record.payloadBytes)
        }
    }

    func recordNames() -> Set<String> {
        lock.withLock {
            Set(recordsByName.keys)
        }
    }

    func ensureCustomZoneAndSubscription(settings: CurioSyncSettings) async throws {
        settings.isCloudKitZoneCreated = true
    }

    func fetchZoneChangesPage(
        since changeTokenData: Data?
    ) async throws -> (
        changedRecords: [CloudKitZoneStoredRecord],
        deletedRecordNames: [String],
        nextChangeTokenData: Data?,
        moreComing: Bool
    ) {
        lock.withLock {
            let sinceVersion: Int
            if let changeTokenData,
               let str = String(data: changeTokenData, encoding: .utf8),
               let parsed = Int(str) {
                sinceVersion = parsed
            } else {
                sinceVersion = 0
            }

            let changed = recordsByName.values
                .filter { $0.version > sinceVersion }
                .sorted { $0.version < $1.version }
                .map(\.record)

            let deleted = deletionsByName
                .filter { $0.value > sinceVersion && recordsByName[$0.key] == nil }
                .map(\.key)

            let currentToken = Data("\(nextVersion - 1)".utf8)
            return (changed, deleted, currentToken, false)
        }
    }

    func fetchSingleRecord(recordName: String) async throws -> CloudKitZoneStoredRecord? {
        lock.withLock {
            recordsByName[recordName]?.record
        }
    }

    func modifyZoneRecords(
        saving: [CloudKitZoneStoredRecord],
        deletingRecordNames: [String]
    ) async throws {
        lock.withLock {
            for name in deletingRecordNames {
                recordsByName.removeValue(forKey: name)
                deletionsByName[name] = nextVersion
                nextVersion += 1
            }
            for rec in saving {
                deletionsByName.removeValue(forKey: rec.recordName)
                recordsByName[rec.recordName] = (nextVersion, rec)
                nextVersion += 1
            }
        }
    }
}

@Suite("Same-Apple-ID Zero-QR Encrypted iCloud Auto-Sync Tests", .serialized)
@MainActor
struct SameAppleIDAutoSyncTests {

    private func readSeed(from backend: InMemorySynchronizableKeychainBackend) throws -> SameAppleIDCloudSyncSeed? {
        switch backend.readSeedData() {
        case .found(let data):
            return try JSONDecoder().decode(SameAppleIDCloudSyncSeed.self, from: data)
        case .notFound, .notEntitled, .failure:
            return nil
        }
    }

    private func makeIsolatedDevice(
        name: String,
        platform: String,
        rootDir: URL,
        cloudServer: SharedMockCloudKitZoneServer? = nil,
        relayDir: URL? = nil,
        sharediCloudKeychain: SynchronizableKeychainBackendProtocol?
    ) throws -> (
        store: CurioVaultSessionStore,
        settings: CurioSyncSettings,
        privacy: CurioPrivacyPolicy,
        relay: ZeroKnowledgeiCloudRelay,
        cleanup: @Sendable () -> Void
    ) {
        let deviceDir = rootDir.appendingPathComponent(name.replacingOccurrences(of: " ", with: "_"), isDirectory: true)
        try FileManager.default.createDirectory(at: deviceDir, withIntermediateDirectories: true)

        let suiteName = "com.curiodb.tests.sameappleid.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let settings = CurioSyncSettings(defaults: defaults)
        settings.isEncryptediCloudRelayEnabled = true
        settings.isSameAppleIDAutoSyncEnabled = true

        let privacySuite = "com.curiodb.tests.privacy.\(UUID().uuidString)"
        let privacyDefaults = try #require(UserDefaults(suiteName: privacySuite))
        let privacy = CurioPrivacyPolicy(defaults: privacyDefaults)
        privacy.isOfflineModeEnabled = false

        let secrets = InMemorySecretStore()
        let keyring = try CurioSyncKeyring(secretStore: secrets, defaultDeviceName: name, platform: platform)
        let store = try CurioVaultSessionStore(
            storageRootURL: deviceDir,
            secretStore: secrets,
            syncKeyring: keyring
        )

        let relay = ZeroKnowledgeiCloudRelay(
            syncSettings: settings,
            privacyPolicy: privacy,
            customRelayDirectoryURL: relayDir,
            cloudKitBackend: cloudServer,
            synchronizableKeychainBackend: sharediCloudKeychain
        )

        let cleanup: @Sendable () -> Void = {
            UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
            UserDefaults(suiteName: privacySuite)?.removePersistentDomain(forName: privacySuite)
        }
        return (store, settings, privacy, relay, cleanup)
    }

    @Test("Zero-QR 3-Device Mesh (Mac + iPhone + iPad) & Sleeping First Device Snapshot Convergence")
    func zeroQRThreeDeviceMeshAndSleepingMacSnapshot() async throws {
        let tmpRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-same-appleid-3way-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let sharedKeychain = InMemorySynchronizableKeychainBackend()
        let cloudServer = SharedMockCloudKitZoneServer()

        let mac = try makeIsolatedDevice(
            name: "Jack's MacBook Pro",
            platform: "macOS",
            rootDir: tmpRoot,
            cloudServer: cloudServer,
            sharediCloudKeychain: sharedKeychain
        )
        let iphone = try makeIsolatedDevice(
            name: "Jack's iPhone",
            platform: "iOS",
            rootDir: tmpRoot,
            cloudServer: cloudServer,
            sharediCloudKeychain: sharedKeychain
        )
        let ipad = try makeIsolatedDevice(
            name: "Jack's iPad Pro",
            platform: "iPadOS",
            rootDir: tmpRoot,
            cloudServer: cloudServer,
            sharediCloudKeychain: sharedKeychain
        )
        defer {
            mac.store.close()
            iphone.store.close()
            ipad.store.close()
            mac.cleanup()
            iphone.cleanup()
            ipad.cleanup()
        }

        // 1. Mac creates a synced collection + a local-only collection, syncs once, and goes to sleep (ZERO QR code!)
        let invCol = CollectionSchema(name: "Studio Gear", localOnly: false)
        let titleField = FieldDefinition(collectionID: invCol.id, name: "Item", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        try mac.store.updateCollection(invCol)
        try mac.store.saveField(titleField)
        _ = try mac.store.createDocument(in: invCol.id, initialValues: [titleField.id: .text("Mac Studio M4 Max")])

        let localCol = CollectionSchema(name: "Private Mac Drafts", localOnly: true)
        let localTitle = FieldDefinition(collectionID: localCol.id, name: "Draft", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        try mac.store.updateCollection(localCol)
        try mac.store.saveField(localTitle)
        _ = try mac.store.createDocument(in: localCol.id, initialValues: [localTitle.id: .text("Never Leaves Mac")])

        let macInitialSync = try await mac.relay.synchronize(using: mac.store.syncCoordinator)
        #expect(macInitialSync.pushed >= 1)
        #expect(mac.store.syncKeyring.trustedPeers.isEmpty)

        // Verify zero-knowledge invariant on CloudKit payloads: no plaintext collection or item names leak!
        for payload in cloudServer.allRawPayloads() {
            let asUTF8 = String(decoding: payload, as: UTF8.self)
            #expect(!asUTF8.contains("Studio Gear"))
            #expect(!asUTF8.contains("Mac Studio M4 Max"))
            #expect(!asUTF8.contains("Private Mac Drafts"))
        }

        // 2. While Mac is completely asleep, brand-new iPhone turns on Encrypted iCloud Relay -> pulls Mac's snapshot immediately!
        let phoneFirstSync = try await iphone.relay.synchronize(using: iphone.store.syncCoordinator)
        #expect(phoneFirstSync.pulled >= 1)
        try iphone.store.reloadFromDatabase()

        #expect(iphone.store.syncKeyring.trustedPeers.count == 1)
        #expect(iphone.store.syncKeyring.trustedPeers.first?.deviceName == "Jack's MacBook Pro")
        #expect(iphone.store.collections.contains(where: { $0.name == "Studio Gear" }))
        #expect(!iphone.store.collections.contains(where: { $0.name == "Private Mac Drafts" }))
        let phoneDocs = iphone.store.documents(in: invCol.id)
        #expect(phoneDocs.count == 1)
        #expect(phoneDocs.first?.values[titleField.id] == .text("Mac Studio M4 Max"))

        // iPhone adds a second item while Mac is still asleep
        _ = try iphone.store.createDocument(in: invCol.id, initialValues: [titleField.id: .text("iPhone 17 Pro")])
        _ = try await iphone.relay.synchronize(using: iphone.store.syncCoordinator)

        // 3. Brand-new iPad turns on Encrypted iCloud Relay -> discovers BOTH Mac & iPhone and receives BOTH items!
        _ = try await ipad.relay.synchronize(using: ipad.store.syncCoordinator)
        try ipad.store.reloadFromDatabase()

        #expect(ipad.store.syncKeyring.trustedPeers.count == 2)
        let ipadDocs = ipad.store.documents(in: invCol.id)
        let ipadTitles = Set(ipadDocs.compactMap { $0.values[titleField.id] })
        #expect(ipadTitles == Set([FieldValue.text("Mac Studio M4 Max"), .text("iPhone 17 Pro")]))

        // iPad adds a third item
        _ = try ipad.store.createDocument(in: invCol.id, initialValues: [titleField.id: .text("Apple Pencil Pro")])
        _ = try await ipad.relay.synchronize(using: ipad.store.syncCoordinator)

        // 4. Mac wakes up and syncs -> discovers BOTH iPhone & iPad, converges on all 3 items, and Safety Numbers match!
        _ = try await mac.relay.synchronize(using: mac.store.syncCoordinator)
        _ = try await iphone.relay.synchronize(using: iphone.store.syncCoordinator)
        try mac.store.reloadFromDatabase()
        try iphone.store.reloadFromDatabase()

        #expect(mac.store.syncKeyring.trustedPeers.count == 2)
        #expect(iphone.store.syncKeyring.trustedPeers.count == 2)

        let macTitles = Set(mac.store.documents(in: invCol.id).compactMap { $0.values[titleField.id] })
        let phoneTitles = Set(iphone.store.documents(in: invCol.id).compactMap { $0.values[titleField.id] })
        let expectedAll: Set<FieldValue> = [.text("Mac Studio M4 Max"), .text("iPhone 17 Pro"), .text("Apple Pencil Pro")]
        #expect(macTitles == expectedAll)
        #expect(phoneTitles == expectedAll)

        let macSafetyForPhone = mac.store.syncKeyring.safetyNumber(with: iphone.store.syncKeyring.localDeviceDescriptor)
        let phoneSafetyForMac = iphone.store.syncKeyring.safetyNumber(with: mac.store.syncKeyring.localDeviceDescriptor)
        #expect(!macSafetyForPhone.isEmpty)
        #expect(macSafetyForPhone == phoneSafetyForMac)
    }

    @Test("Zero-QR Mode B iCloud Drive Folder Relay (.curiopeer + .curioenv)")
    func zeroQRiCloudDriveDirectoryRelayModeB() async throws {
        let tmpRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-same-appleid-modeb-\(UUID().uuidString)", isDirectory: true)
        let sharedDriveDir = tmpRoot.appendingPathComponent("CurioEncryptedRelay", isDirectory: true)
        try FileManager.default.createDirectory(at: sharedDriveDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let sharedKeychain = InMemorySynchronizableKeychainBackend()
        let mac = try makeIsolatedDevice(
            name: "Mac Mini",
            platform: "macOS",
            rootDir: tmpRoot,
            relayDir: sharedDriveDir,
            sharediCloudKeychain: sharedKeychain
        )
        let iphone = try makeIsolatedDevice(
            name: "iPhone Air",
            platform: "iOS",
            rootDir: tmpRoot,
            relayDir: sharedDriveDir,
            sharediCloudKeychain: sharedKeychain
        )
        defer {
            mac.store.close()
            iphone.store.close()
            mac.cleanup()
            iphone.cleanup()
        }

        let col = CollectionSchema(name: "Vinyl Records")
        let tf = FieldDefinition(collectionID: col.id, name: "Album", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        try mac.store.updateCollection(col)
        try mac.store.saveField(tf)
        _ = try mac.store.createDocument(in: col.id, initialValues: [tf.id: .text("Kind of Blue")])

        _ = try await mac.relay.synchronize(using: mac.store.syncCoordinator)
        _ = try await iphone.relay.synchronize(using: iphone.store.syncCoordinator)
        try iphone.store.reloadFromDatabase()

        #expect(iphone.store.syncKeyring.trustedPeers.count == 1)
        #expect(iphone.store.documents(in: col.id).first?.values[tf.id] == .text("Kind of Blue"))
    }

    @Test("Everyday Biometric Vault Key Syncs Automatically While RAM-Only Passphrase Mode (SEC-04) Scrubs & Never Uploads Vault Keys")
    func everydayVaultSyncVersusRAMOnlyPassphraseAirGap() async throws {
        let tmpRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-same-appleid-vault-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let sharedKeychain = InMemorySynchronizableKeychainBackend()
        let cloudServer = SharedMockCloudKitZoneServer()

        let mac = try makeIsolatedDevice(
            name: "Mac Vault Host",
            platform: "macOS",
            rootDir: tmpRoot,
            cloudServer: cloudServer,
            sharediCloudKeychain: sharedKeychain
        )
        let iphone = try makeIsolatedDevice(
            name: "iPhone Vault Peer",
            platform: "iOS",
            rootDir: tmpRoot,
            cloudServer: cloudServer,
            sharediCloudKeychain: sharedKeychain
        )
        defer {
            mac.store.close()
            iphone.store.close()
            mac.cleanup()
            iphone.cleanup()
        }

        // 1. Everyday Keychain Mode on Mac: create a Protected Collection (`isLocked: true`) with an encrypted secret field
        _ = try mac.store.vaultKeyManager.resolveOrCreateActiveKey()
        let vaultCol = CollectionSchema(name: "API Keys", isLocked: true)
        let titleField = FieldDefinition(collectionID: vaultCol.id, name: "Service", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let secretField = FieldDefinition(collectionID: vaultCol.id, name: "Secret Token", kind: .secret, sortOrder: 1)
        mac.store.unlockedCollectionIDs.insert(vaultCol.id)
        try mac.store.updateCollection(vaultCol)
        try mac.store.saveField(titleField)
        try mac.store.saveField(secretField)
        let createdSecretDoc = try mac.store.createDocumentWithNamedFields(
            in: vaultCol.id,
            primaryTitle: "Production Stripe",
            namedFields: ["Secret Token": "sk_live_zero_knowledge_vault_999"],
            allowSecretFields: true
        )

        _ = try await mac.relay.synchronize(using: mac.store.syncCoordinator)

        // Verify Synchronizable Keychain seed includes Everyday Vault recovery key
        let everydaySeed = try #require(try readSeed(from: sharedKeychain))
        #expect(everydaySeed.vaultRecoveryKey != nil || everydaySeed.vaultRawDEK != nil)

        // 2. iPhone joins via Same-Apple-ID sync: local session starts locked until biometric unlock, then decrypts WITHOUT 52-char entry!
        _ = try await iphone.relay.synchronize(using: iphone.store.syncCoordinator)
        #expect(iphone.store.unlockedCollectionIDs.isEmpty)
        _ = try iphone.store.vaultKeyManager.resolveOrCreateActiveKey()
        iphone.store.unlockedCollectionIDs.insert(vaultCol.id)
        try iphone.store.reloadFromDatabase()

        let syncedDoc = try #require(iphone.store.documentsByID[createdSecretDoc.id])
        guard case .secret(let syncedEnv) = syncedDoc.values[secretField.id] else {
            Issue.record("Expected synced EncryptedSecretEnvelope on iPhone")
            return
        }
        let decryptedPlaintext = try iphone.store.cipher.decrypt(
            envelope: syncedEnv,
            collectionID: vaultCol.id,
            fieldID: secretField.id,
            docID: syncedDoc.id
        )
        #expect(decryptedPlaintext == "sk_live_zero_knowledge_vault_999")

        // 3. SEC-04: Mac switches to RAM-Only Passphrase Mode -> synced Vault material MUST be scrubbed from Synchronizable Keychain!
        try mac.store.vaultKeyManager.enableRAMOnlyPassphrase("CorrectHorseBatteryStaple2026!", iterations: 1_000)
        _ = try await mac.relay.synchronize(using: mac.store.syncCoordinator)

        let postRAMSeed = try #require(try readSeed(from: sharedKeychain))
        #expect(postRAMSeed.vaultRecoveryKey == nil)
        #expect(postRAMSeed.vaultRawDEK == nil)
    }

    @Test("Unlinking a Device Revokes Auto-Rejoin Across Epoch Rotation Until Explicit Reconnect")
    func unlinkRevocationAndExplicitReconnect() async throws {
        let tmpRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-same-appleid-revoke-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let sharedKeychain = InMemorySynchronizableKeychainBackend()
        let cloudServer = SharedMockCloudKitZoneServer()

        let mac = try makeIsolatedDevice(
            name: "Mac Admin",
            platform: "macOS",
            rootDir: tmpRoot,
            cloudServer: cloudServer,
            sharediCloudKeychain: sharedKeychain
        )
        let iphone = try makeIsolatedDevice(
            name: "Lost iPhone",
            platform: "iOS",
            rootDir: tmpRoot,
            cloudServer: cloudServer,
            sharediCloudKeychain: sharedKeychain
        )
        defer {
            mac.store.close()
            iphone.store.close()
            mac.cleanup()
            iphone.cleanup()
        }

        let col = CollectionSchema(name: "Research Notes")
        let tf = FieldDefinition(collectionID: col.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        try mac.store.updateCollection(col)
        try mac.store.saveField(tf)
        _ = try mac.store.createDocument(in: col.id, initialValues: [tf.id: .text("Before Unlink")])

        _ = try await mac.relay.synchronize(using: mac.store.syncCoordinator)
        _ = try await iphone.relay.synchronize(using: iphone.store.syncCoordinator)
        _ = try await mac.relay.synchronize(using: mac.store.syncCoordinator)
        #expect(mac.store.syncKeyring.trustedPeers.count == 1)

        // Mac unlinks Lost iPhone!
        let oldPhoneID = iphone.store.syncKeyring.localDeviceDescriptor.deviceID
        let rotations = try mac.store.syncKeyring.unlinkPeerDevice(oldPhoneID)
        mac.relay.notifyPeerUnlinked(oldPhoneID, using: mac.store.syncCoordinator)
        #expect(mac.store.syncKeyring.currentEpochNumber == 2)

        // Mac writes a post-revocation confidential document in Epoch 2
        _ = try mac.store.createDocument(in: col.id, initialValues: [tf.id: .text("Epoch 2 Confidential")])
        _ = try await mac.relay.synchronize(using: mac.store.syncCoordinator, pendingRotations: rotations)

        // Lost iPhone attempts to sync -> marked revoked, CANNOT adopt Epoch 2 key or decrypt "Epoch 2 Confidential"!
        _ = try await iphone.relay.synchronize(using: iphone.store.syncCoordinator)
        try iphone.store.reloadFromDatabase()
        #expect(iphone.relay.isLocalDeviceRevokedFromSameAppleIDCluster == true)
        let revokedTitles = Set(iphone.store.documents(in: col.id).compactMap { $0.values[tf.id] })
        #expect(!revokedTitles.contains(.text("Epoch 2 Confidential")))

        // User finds their iPhone and explicitly taps "Reconnect This Device"
        try iphone.store.syncKeyring.rotateLocalDeviceIdentityForSameAppleIDReconnect()
        #expect(iphone.store.syncKeyring.localDeviceDescriptor.deviceID != oldPhoneID)

        _ = try await iphone.relay.synchronize(using: iphone.store.syncCoordinator)
        _ = try await mac.relay.synchronize(using: mac.store.syncCoordinator)
        _ = try await iphone.relay.synchronize(using: iphone.store.syncCoordinator)
        try iphone.store.reloadFromDatabase()

        #expect(iphone.relay.isLocalDeviceRevokedFromSameAppleIDCluster == false)
        let reconnectedTitles = Set(iphone.store.documents(in: col.id).compactMap { $0.values[tf.id] })
        #expect(reconnectedTitles.contains(.text("Epoch 2 Confidential")))
    }

    @Test("Split-Brain Offline Seed Creation Converges Deterministically Without Data Loss")
    func splitBrainOfflineSeedConvergence() async throws {
        let tmpRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-same-appleid-splitbrain-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let keychainBeforeMergeA = InMemorySynchronizableKeychainBackend()
        let keychainBeforeMergeB = InMemorySynchronizableKeychainBackend()
        let cloudA = SharedMockCloudKitZoneServer()
        let cloudShared = SharedMockCloudKitZoneServer()

        let mac = try makeIsolatedDevice(
            name: "Offline Plane Mac",
            platform: "macOS",
            rootDir: tmpRoot,
            cloudServer: cloudA,
            sharediCloudKeychain: keychainBeforeMergeA
        )
        let ipad = try makeIsolatedDevice(
            name: "Offline Plane iPad",
            platform: "iPadOS",
            rootDir: tmpRoot,
            cloudServer: cloudShared,
            sharediCloudKeychain: keychainBeforeMergeB
        )
        defer {
            mac.store.close()
            ipad.store.close()
            mac.cleanup()
            ipad.cleanup()
        }

        // Mac initializes first at t=1_000, iPad initializes separately while offline at t=2_000
        _ = try SameAppleIDKeychainBootstrap.reconcile(
            keyring: mac.store.syncKeyring,
            vaultKeyManager: mac.store.vaultKeyManager,
            backend: keychainBeforeMergeA,
            now: Date(timeIntervalSince1970: 1.0)
        )
        _ = try SameAppleIDKeychainBootstrap.reconcile(
            keyring: ipad.store.syncKeyring,
            vaultKeyManager: ipad.store.vaultKeyManager,
            backend: keychainBeforeMergeB,
            now: Date(timeIntervalSince1970: 2.0)
        )

        let seedA = try #require(try readSeed(from: keychainBeforeMergeA))
        let seedB = try #require(try readSeed(from: keychainBeforeMergeB))
        #expect(seedA.clusterID != seedB.clusterID)
        #expect(seedA.supersedes(seedB) == true)

        let macCol = CollectionSchema(name: "Mac Flight Ideas")
        let ipadCol = CollectionSchema(name: "iPad Sketches")
        try mac.store.updateCollection(macCol)
        try ipad.store.updateCollection(ipadCol)

        // Both devices land and iCloud Keychain converges on the deterministic winner (`seedA`)
        let convergedKeychain = InMemorySynchronizableKeychainBackend()
        _ = convergedKeychain.writeSeedData(try JSONEncoder().encode(seedA))

        let macOnlineRelay = ZeroKnowledgeiCloudRelay(
            syncSettings: mac.settings,
            privacyPolicy: mac.privacy,
            cloudKitBackend: cloudShared,
            synchronizableKeychainBackend: convergedKeychain
        )
        let ipadOnlineRelay = ZeroKnowledgeiCloudRelay(
            syncSettings: ipad.settings,
            privacyPolicy: ipad.privacy,
            cloudKitBackend: cloudShared,
            synchronizableKeychainBackend: convergedKeychain
        )

        _ = try await macOnlineRelay.synchronize(using: mac.store.syncCoordinator)
        _ = try await ipadOnlineRelay.synchronize(using: ipad.store.syncCoordinator)
        _ = try await macOnlineRelay.synchronize(using: mac.store.syncCoordinator)
        try mac.store.reloadFromDatabase()
        try ipad.store.reloadFromDatabase()

        #expect((try? mac.store.syncKeyring.currentClusterSnapshot().sameAppleIDClusterID) == seedA.clusterID)
        #expect((try? ipad.store.syncKeyring.currentClusterSnapshot().sameAppleIDClusterID) == seedA.clusterID)
        #expect(mac.store.collections.contains(where: { $0.id == ipadCol.id }))
        #expect(ipad.store.collections.contains(where: { $0.id == macCol.id }))
    }

    @Test("Opt-Out Toggle (isSameAppleIDAutoSyncEnabled == false) & Offline Mode Air-Gap Strictly Suppress Keychain Bootstrap")
    func optOutToggleAndOfflineModeSuppressBootstrap() async throws {
        let tmpRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-same-appleid-optout-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let sharedKeychain = InMemorySynchronizableKeychainBackend()
        let cloudServer = SharedMockCloudKitZoneServer()

        let mac = try makeIsolatedDevice(
            name: "Manual QR Only Mac",
            platform: "macOS",
            rootDir: tmpRoot,
            cloudServer: cloudServer,
            sharediCloudKeychain: sharedKeychain
        )
        defer {
            mac.store.close()
            mac.cleanup()
        }

        // 1. User disables Automatic Same-Apple-ID Sync -> requires manual QR pairing only
        mac.settings.isSameAppleIDAutoSyncEnabled = false
        _ = try await mac.relay.synchronize(using: mac.store.syncCoordinator)
        #expect(try readSeed(from: sharedKeychain) == nil)
        #expect(cloudServer.recordNames().isEmpty)

        // 2. User enables Auto-Sync but enables Offline Mode -> hard-blocked by Offline Mode Air-Gap
        mac.settings.isSameAppleIDAutoSyncEnabled = true
        mac.privacy.isOfflineModeEnabled = true
        await #expect(throws: CurioSecurityError.self) {
            _ = try await mac.relay.synchronize(using: mac.store.syncCoordinator)
        }
        #expect(try readSeed(from: sharedKeychain) == nil)
    }
}
