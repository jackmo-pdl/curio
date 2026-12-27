import CryptoKit
@testable import CurioCore
import Foundation
import Testing

// MARK: - Wave 3 Security & Privacy Audit Defense-in-Depth Suite (`SEC-06`, `SEC-09`, `SEC-11`, `SEC-12`, `SEC-18`, `SEC-19`, `SEC-20`, `SEC-23`, `SEC-24`, `SEC-25`)

private final class FailingWriteSecretStore: SecretStoreProtocol, @unchecked Sendable {
    private let inner = InMemorySecretStore()
    var failNextWrites = false

    func hasAccount(_ account: String) -> Bool {
        inner.hasAccount(account)
    }

    func readData(account: String) throws -> Data? {
        try inner.readData(account: account)
    }

    func writeData(_ data: Data, account: String) throws {
        if failNextWrites {
            throw CurioSecurityError.encryptionFailed
        }
        try inner.writeData(data, account: account)
    }

    func deleteData(account: String) throws {
        try inner.deleteData(account: account)
    }
}

private final class Wave3InMemorySpoolKeychain: SpoolKeychainBackendProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var keyData: Data?

    func readSharedSpoolKey(service: String, account: String, accessGroup: String) -> SpoolKeychainReadResult {
        lock.lock()
        defer { lock.unlock() }
        if let keyData {
            return .keyData(keyData)
        }
        return .itemNotFound
    }

    func addSharedSpoolKey(_ keyData: Data, service: String, account: String, accessGroup: String) -> SpoolKeychainAddResult {
        lock.lock()
        defer { lock.unlock() }
        self.keyData = keyData
        return .added
    }
}

@Suite("Security & Privacy Audit Wave 3 Defense-in-Depth Suite (SEC-06..SEC-25)", .serialized)
struct SecurityPrivacyAuditWave3Tests {
    private func makeTempDir(prefix: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Curio-\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: - SEC-06: Cross-Collection Note Linking Redaction

    @Test("SEC-06: Linking a protected document into an unlocked notebook redacts the title, while unlocked Protected Notebooks auto-route securely")
    @MainActor
    func sec06_crossCollectionNoteLinkingRedactsProtectedTitlesInUnlockedNotebooks() throws {
        let root = try makeTempDir(prefix: "SEC06")
        defer { try? FileManager.default.removeItem(at: root) }

        let store = try CurioVaultSessionStore(storageRootURL: root, secretStore: InMemorySecretStore())
        defer { store.close() }

        let vaultCol = try store.createBlankCollection(name: "Executive Vault", isLocked: true, scheduleSync: false)
        let titleField = try #require(store.fields(for: vaultCol.id).first(where: { $0.isPrimaryTitle }))
        let secretTitle = "Classified Acquisition Target Omega"
        let vaultDoc = try #require(
            try store.createDocument(
                in: vaultCol.id,
                initialValues: [titleField.id: .text(secretTitle)],
                scheduleSync: false
            )
        )

        // 1. With no Protected Notebook present, createLinkedNote falls back to Quick Notes with an opaque redacted token.
        let quickLinkedNote = try store.createLinkedNote(for: vaultDoc.id, scheduleSync: false)
        let quickPayload = store.readNotePayload(for: quickLinkedNote)
        #expect(!quickPayload.title.contains(secretTitle))
        #expect(!quickPayload.bodyMarkdown.contains(secretTitle))
        #expect(quickPayload.bodyMarkdown.contains("[[doc:\(vaultDoc.shortID)]]"))

        // 2. appendDocumentLinkToNote into an unlocked Quick Note also redacts the protected document title.
        let anotherQuickNote = try store.createNote(
            in: nil,
            title: "Daily Scratchpad",
            bodyMarkdown: "Initial thoughts",
            scheduleSync: false
        )
        let updatedQuickNote = try store.appendDocumentLinkToNote(
            noteID: anotherQuickNote.id,
            targetDocumentID: vaultDoc.id,
            scheduleSync: false
        )
        let appendedPayload = store.readNotePayload(for: updatedQuickNote)
        #expect(!appendedPayload.bodyMarkdown.contains(secretTitle))
        #expect(appendedPayload.bodyMarkdown.contains("[[doc:\(vaultDoc.shortID)]]"))

        // 3. Once an unlocked Protected Notebook exists, createLinkedNote(for:in: nil) automatically routes into it.
        let protectedNotebook = try store.createNotebook(
            name: "Encrypted Research Notebook",
            iconName: "book.closed.fill",
            accentHex: "#5856D6",
            isLocked: true,
            scheduleSync: false
        )
        let routedNote = try store.createLinkedNote(for: vaultDoc.id, scheduleSync: false)
        #expect(routedNote.collectionID == protectedNotebook.id)
    }

    // MARK: - SEC-09, SEC-11 & SEC-12: Vault Mode Presence, Demo Secret Upgrade & Automation Token CSPRNG/Persistence

    @Test("SEC-09, SEC-11 & SEC-12: RAM-Only passphrase transition clears recovery-key presence, rebindSecretValue upgrades demo envelopes, and rotateURLAutomationToken never leaks unpersisted tokens")
    func sec09_11_12_passphrasePresenceDemoSecretUpgradeAndTokenPersistence() throws {
        // 1. SEC-09: Switching from Everyday Keychain Mode to RAM-Only Passphrase Mode deletes recoveryKeyAccount
        //    so `isRAMOnlyPassphraseMode` immediately reports `true` and `ensureProvisionedAndReadRecoveryKey()` returns `nil`.
        let memStore = InMemorySecretStore()
        let keyMgr = CurioVaultKeyManager(store: memStore)
        let rk = try #require(try keyMgr.ensureProvisionedAndReadRecoveryKey())
        #expect(!rk.isEmpty)
        #expect(!keyMgr.isRAMOnlyPassphraseMode)

        try keyMgr.enableRAMOnlyPassphrase("Correct-Horse-Battery-Staple-99!", iterations: 10_000)
        #expect(keyMgr.isRAMOnlyPassphraseMode)
        keyMgr.lockVolatileSession()
        #expect(!keyMgr.isVaultKeyAvailable)
        #expect(try keyMgr.ensureProvisionedAndReadRecoveryKey() == nil)
        try keyMgr.unlockWithPassphraseOrRecoveryKey("Correct-Horse-Battery-Staple-99!")
        #expect(keyMgr.isVaultKeyAvailable)

        // 2. SEC-11: `rebindSecretValue` upgrades `curio.demo.showcase` base64 envelopes to real AES-256-GCM
        //    `curio.vault.hkdf.v2` even on same-collection / same-field duplication whenever a Vault key is available.
        let cipher = SecretFieldCipher(store: memStore, vaultKeyManager: keyMgr)
        let colID = UUID()
        let fieldID = UUID()
        let srcDocID = UUID()
        let dstDocID = UUID()
        let demoPlain = "demo_vault_passphrase_fixture_123"
        let demoEnv = EncryptedSecretEnvelope(
            combinedCiphertextBase64: Data(demoPlain.utf8).base64EncodedString(),
            keyIdentifier: SecretFieldCipher.demoShowcaseKeyIdentifier
        )
        let upgraded = cipher.rebindSecretValue(
            .secret(demoEnv),
            fromCollectionID: colID,
            fromDocID: srcDocID,
            fromFieldID: fieldID,
            toCollectionID: colID,
            toDocID: dstDocID,
            toFieldID: fieldID
        )
        guard case .secret(let upgradedEnv) = upgraded else {
            Issue.record("Expected upgraded .secret FieldValue")
            return
        }
        #expect(upgradedEnv.keyIdentifier == SecretFieldCipher.vaultHKDFKeyIdentifier)
        #expect(upgradedEnv.combinedCiphertextBase64 != demoEnv.combinedCiphertextBase64)
        let decrypted = try cipher.decrypt(envelope: upgradedEnv, collectionID: colID, fieldID: fieldID, docID: dstDocID)
        #expect(decrypted == demoPlain)

        // 3. SEC-12: `rotateURLAutomationTokenThrowing()` propagates Keychain write failures, and `rotateURLAutomationToken()`
        //    never returns an unpersisted ephemeral token that fails `verifyURLAutomationToken`.
        let failingStore = FailingWriteSecretStore()
        let failingCipher = SecretFieldCipher(store: failingStore)
        failingStore.failNextWrites = true
        #expect(throws: CurioSecurityError.self) {
            _ = try failingCipher.rotateURLAutomationTokenThrowing()
        }
        #expect(failingCipher.rotateURLAutomationToken().isEmpty)

        failingStore.failNextWrites = false
        let persistedToken = try failingCipher.rotateURLAutomationTokenThrowing()
        #expect(persistedToken.hasPrefix("curio_url_"))
        #expect(failingCipher.verifyURLAutomationToken(persistedToken))

        // If a subsequent rotation fails to write to Keychain, the previously persisted token remains active & returned.
        failingStore.failNextWrites = true
        let fallbackToken = failingCipher.rotateURLAutomationToken()
        #expect(fallbackToken == persistedToken)
        #expect(failingCipher.verifyURLAutomationToken(persistedToken))
    }

    // MARK: - SEC-18: Atomic `applyInboundEnvelope` & Schema Entity Tombstones

    @Test("SEC-18: Deleted schema tombstones block lagging snapshot resurrection across collections, fields, picklists, saved views, and documents")
    @MainActor
    func sec18_deletedEntityTombstonesPreventLaggingSnapshotResurrection() throws {
        let dirA = try makeTempDir(prefix: "SEC18-A")
        let dirB = try makeTempDir(prefix: "SEC18-B")
        defer {
            try? FileManager.default.removeItem(at: dirA)
            try? FileManager.default.removeItem(at: dirB)
        }

        let storeA = try CurioVaultSessionStore(storageRootURL: dirA, secretStore: InMemorySecretStore())
        let storeB = try CurioVaultSessionStore(storageRootURL: dirB, secretStore: InMemorySecretStore())
        defer {
            storeA.close()
            storeB.close()
        }

        // Pair A <-> B
        let (desc, _) = try storeA.syncKeyring.createPairingSession()
        let req = try storeB.syncKeyring.buildJoinRequest(from: desc)
        let approval = try storeA.syncKeyring.approveJoinRequest(req, vaultKeyManager: storeA.vaultKeyManager)
        try storeB.syncKeyring.acceptEpochGrant(approval, from: desc, vaultKeyManager: storeB.vaultKeyManager)

        let colKeep = try storeA.createBlankCollection(name: "Active Projects", scheduleSync: false)
        let keepTitleField = try #require(storeA.fields(for: colKeep.id).first(where: { $0.isPrimaryTitle }))
        let doomedCol = try storeA.createBlankCollection(name: "Legacy Archive", scheduleSync: false)
        let doomedPicklist = PicklistDefinition(name: "Deprecated Statuses", options: [PicklistOption(name: "Old", colorHex: "#888888")])
        try storeA.savePicklist(doomedPicklist, scheduleSync: false)
        let doomedField = FieldDefinition(collectionID: colKeep.id, name: "Deprecated Notes", kind: .text, sortOrder: 2)
        try storeA.saveField(doomedField, scheduleSync: false)
        let doomedView = SavedViewDefinition(collectionID: colKeep.id, name: "Old Table View", layout: .table)
        try storeA.saveSavedView(doomedView, scheduleSync: false)
        let doomedDoc = try #require(
            try storeA.createDocument(
                in: colKeep.id,
                initialValues: [keepTitleField.id: .text("Obsolete Item")],
                scheduleSync: false
            )
        )

        // Initial full snapshot A -> B so B holds all 5 entities.
        let transportAB = "lan:\(storeB.syncKeyring.localDeviceDescriptor.deviceID.uuidString)"
        while let env1 = try storeA.syncCoordinator.produceOutboundEnvelopeIfNeeded(
            transportID: transportAB,
            deferCursorCommit: true
        ) {
            _ = try storeB.syncCoordinator.applyInboundEnvelope(env1)
            try storeA.syncCoordinator.confirmOutboundDelivery(forTransport: transportAB)
        }
        try storeB.reloadFromDatabase()
        #expect(storeB.collections.contains(where: { $0.id == doomedCol.id }))
        #expect(storeB.picklists.contains(where: { $0.id == doomedPicklist.id }))

        // Delete all 5 entities on A and sync the tombstones A -> B.
        try storeA.deleteDocuments(ids: [doomedDoc.id], scheduleSync: false)
        try storeA.deleteSavedView(doomedView.id, scheduleSync: false)
        try storeA.deleteField(doomedField.id, scheduleSync: false)
        try storeA.deletePicklist(doomedPicklist.id, scheduleSync: false)
        try storeA.deleteCollection(doomedCol.id, scheduleSync: false)

        while let env2 = try storeA.syncCoordinator.produceOutboundEnvelopeIfNeeded(
            transportID: transportAB,
            deferCursorCommit: true
        ) {
            _ = try storeB.syncCoordinator.applyInboundEnvelope(env2)
            try storeA.syncCoordinator.confirmOutboundDelivery(forTransport: transportAB)
        }
        try storeB.reloadFromDatabase()
        #expect(!storeB.collections.contains(where: { $0.id == doomedCol.id }))
        #expect(!storeB.picklists.contains(where: { $0.id == doomedPicklist.id }))
        #expect(!storeB.fields(for: colKeep.id).contains(where: { $0.id == doomedField.id }))
        #expect(!storeB.savedViews.contains(where: { $0.id == doomedView.id }))
        #expect(storeB.documentsByID[doomedDoc.id] == nil)

        // Simulate a lagging peer sending a `startSeq == 0` bootstrap snapshot containing all 5 deleted entities!
        let staleBatch = SyncDeltaBatch(
            senderDeviceName: "Lagging Peer",
            generatedAt: Date(timeIntervalSinceNow: -3600),
            upsertedCollections: [doomedCol],
            deletedCollectionIDs: [],
            upsertedPicklists: [doomedPicklist],
            deletedPicklistIDs: [],
            upsertedFields: [doomedField],
            deletedFieldIDs: [],
            upsertedSavedViews: [doomedView],
            deletedSavedViewIDs: [],
            upsertedDocuments: [SyncedDocumentPayload(record: doomedDoc, fieldHLCs: [:])],
            deletedDocumentIDs: [],
            mediaAssets: []
        )
        let staleBytes = try JSONEncoder().encode(staleBatch)
        let staleEnv = try PaddedSealedEnvelope.seal(
            plaintextJSON: staleBytes,
            using: storeA.syncKeyring
        )
        _ = try storeB.syncCoordinator.applyInboundEnvelope(staleEnv)
        try storeB.reloadFromDatabase()

        // None of the 5 tombstoned entities may resurrect!
        #expect(!storeB.collections.contains(where: { $0.id == doomedCol.id }))
        #expect(!storeB.picklists.contains(where: { $0.id == doomedPicklist.id }))
        #expect(!storeB.fields(for: colKeep.id).contains(where: { $0.id == doomedField.id }))
        #expect(!storeB.savedViews.contains(where: { $0.id == doomedView.id }))
        #expect(storeB.documentsByID[doomedDoc.id] == nil)
    }

    // MARK: - SEC-19 & SEC-20: Cleared-Field HLC, Peer v2 Fingerprint, Locked Row Metadata & Log Compaction

    @Test("SEC-19 & SEC-20: Cleared fields stamp valid local HLC, v2 fingerprint commits fallback key, locked documents scrub layout columns, and change log compacts")
    @MainActor
    func sec19_20_clearedFieldHLCPeerFingerprintLockedColumnsAndCompaction() throws {
        let root = try makeTempDir(prefix: "SEC19-20")
        defer { try? FileManager.default.removeItem(at: root) }

        let store = try CurioVaultSessionStore(storageRootURL: root, secretStore: InMemorySecretStore())
        defer { store.close() }

        // 1. SEC-19: Clearing a populated field stamps `field_hlc` with non-empty `device_id` and valid monotonic HLC.
        let openCol = try store.createBlankCollection(name: "Engineering", scheduleSync: false)
        let openTitleField = try #require(store.fields(for: openCol.id).first(where: { $0.isPrimaryTitle }))
        let notesField = FieldDefinition(collectionID: openCol.id, name: "Notes", kind: .text, sortOrder: 2)
        try store.saveField(notesField, scheduleSync: false)
        var doc = try #require(
            try store.createDocument(
                in: openCol.id,
                initialValues: [
                    openTitleField.id: .text("Spec v1"),
                    notesField.id: .text("Initial draft")
                ],
                scheduleSync: false
            )
        )
        let beforeMap = try store.database.fetchFieldHLCMap(for: doc.id)
        let beforeStamp = try #require(beforeMap[notesField.id])
        #expect(!beforeStamp.deviceID.isEmpty)

        doc.values.removeValue(forKey: notesField.id)
        doc.updatedAt = Date().addingTimeInterval(1)
        _ = try store.upsertDocument(doc, editedFieldIDs: [notesField.id], scheduleSync: false)

        let afterMap = try store.database.fetchFieldHLCMap(for: doc.id)
        let afterStamp = try #require(afterMap[notesField.id])
        #expect(!afterStamp.deviceID.isEmpty)
        #expect(afterStamp > beforeStamp)

        // 2. SEC-20 (a): `TrustedPeerDevice.publicKeyFingerprint` binds `kemAlgorithm` AND `fallbackX25519PublicKey`.
        let peerID = UUID()
        let edKey = Data(repeating: 0x11, count: 32)
        let kemKey = Data(repeating: 0x22, count: 1216)
        let fallbackA = Data(repeating: 0x33, count: 32)
        let fallbackB = Data(repeating: 0x44, count: 32)

        let peerA = TrustedPeerDevice(
            deviceID: peerID,
            deviceName: "Peer Mac",
            platform: "macOS",
            ed25519PublicKey: edKey,
            kemAlgorithm: .xwingMLKEM768X25519,
            kemPublicKey: kemKey,
            fallbackX25519PublicKey: fallbackA
        )
        let peerDowngradedFallback = TrustedPeerDevice(
            deviceID: peerID,
            deviceName: "Peer Mac",
            platform: "macOS",
            ed25519PublicKey: edKey,
            kemAlgorithm: .xwingMLKEM768X25519,
            kemPublicKey: kemKey,
            fallbackX25519PublicKey: fallbackB
        )
        let peerDowngradedAlg = TrustedPeerDevice(
            deviceID: peerID,
            deviceName: "Peer Mac",
            platform: "macOS",
            ed25519PublicKey: edKey,
            kemAlgorithm: .x25519HKDF,
            kemPublicKey: kemKey,
            fallbackX25519PublicKey: fallbackA
        )
        #expect(peerA.publicKeyFingerprint != peerDowngradedFallback.publicKeyFingerprint)
        #expect(peerA.publicKeyFingerprint != peerDowngradedAlg.publicKeyFingerprint)

        // 3. SEC-20 (b): Locked `documents` rows scrub plaintext `summary_title`, `summary_subtitle`, `card_style`,
        //    `cover_display_size`, and `card_preview_field_id` in raw SQLite while preserving them across lock/unlock!
        let rk = try #require(try store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey())
        let lockedCol = try store.createBlankCollection(name: "Classified Cards", isLocked: true, scheduleSync: false)
        let lockedTitleField = try #require(store.fields(for: lockedCol.id).first(where: { $0.isPrimaryTitle }))
        let previewField = FieldDefinition(collectionID: lockedCol.id, name: "Codeword", kind: .text, sortOrder: 2)
        try store.saveField(previewField, scheduleSync: false)
        var lockedDoc = try #require(
            try store.createDocument(
                in: lockedCol.id,
                initialValues: [
                    lockedTitleField.id: .text("Project Nightfall"),
                    previewField.id: .text("AURORA")
                ],
                scheduleSync: false
            )
        )
        lockedDoc.cardStyle = .pillOverlay
        lockedDoc.coverDisplaySize = .large
        lockedDoc.cardPreviewFieldID = previewField.id
        _ = try store.upsertDocument(lockedDoc, editedFieldIDs: [], scheduleSync: false)

        let sqliteURL = store.database.databaseURL
        let dbBytes = try Data(contentsOf: sqliteURL)
        let walBytes = (try? Data(contentsOf: URL(fileURLWithPath: sqliteURL.path + "-wal"))) ?? Data()
        let rawDisk = dbBytes + walBytes
        #expect(rawDisk.range(of: Data("Project Nightfall".utf8)) == nil)
        #expect(rawDisk.range(of: Data("pillOverlay".utf8)) == nil)

        // Lock and re-unlock: while locked, RAM holds only a scrubbed zero-value shell (`cardStyle == nil`, `values == [:]`);
        // upon unlock, the encrypted `curio.doc.meta.v1` envelope restores `cardStyle`, `coverDisplaySize`, and `cardPreviewFieldID`.
        _ = store.lockAllProtectedCollections()
        let lockedShell = try #require(store.documentsByID[lockedDoc.id])
        #expect(lockedShell.values.isEmpty)
        #expect(lockedShell.cardStyle == nil)
        #expect(lockedShell.coverDisplaySize == nil)
        #expect(lockedShell.cardPreviewFieldID == nil)
        try store.unlockVaultWithPassphraseOrKey(rk, targetCollectionID: lockedCol.id)
        let hydrated = try #require(store.documentsByID[lockedDoc.id])
        #expect(hydrated.cardStyle == .pillOverlay)
        #expect(hydrated.coverDisplaySize == .large)
        #expect(hydrated.cardPreviewFieldID == previewField.id)

        // 4. SEC-20 (c): `pruneChangeLog(throughSeq:)` compacts old rows while preserving the max sequence watermark.
        let maxSeqBefore = try store.database.maxChangeLogSequence()
        #expect(maxSeqBefore >= 4)
        try store.database.pruneChangeLog(throughSeq: maxSeqBefore - 1)
        let maxSeqAfter = try store.database.maxChangeLogSequence()
        #expect(maxSeqAfter == maxSeqBefore)
        let remaining = try store.database.fetchChangeLogEntries(afterSeq: 0)
        #expect(remaining.count == 1)
        #expect(remaining.first?.seq == maxSeqBefore)
    }

    // MARK: - SEC-23, SEC-24 & SEC-25: Share Image Sanitization, Audit Log Timestamp Fidelity & Offline Mode Broadcast

    @Test("SEC-23, SEC-24 & SEC-25: drainShareExtensionAuditEntries preserves original timestamps without mutating shared defaults, and Offline Mode broadcasts cancellation")
    func sec23_24_25_shareImageGuardAuditTimestampsAndOfflineModeNotification() throws {
        let root = try makeTempDir(prefix: "SEC23-25")
        defer { try? FileManager.default.removeItem(at: root) }

        // 1. SEC-23: Invalid / corrupted image payloads safely return nil from `downsampleAndSanitizeImage`.
        #expect(WebClipMetadataParser.downsampleAndSanitizeImage(Data()) == nil)
        #expect(WebClipMetadataParser.downsampleAndSanitizeImage(Data(repeating: 0xFF, count: 64)) == nil)

        // 2. SEC-24: Share Extension outbound audit entries preserve their exact original `timestamp` on host drain
        //    and isolated policy defaults do not mutate shared container Offline Mode state.
        let spool = WebClipSpoolQueue(
            overrideDirectoryURL: root,
            keychainBackend: Wave3InMemorySpoolKeychain()
        )
        spool.syncSharedPrivacyState(isOffline: false, isAppLockEnabled: false)
        #expect(!spool.isOfflineModeEnabledInSharedContainer())

        let historicalT1 = Date(timeIntervalSince1970: 1_700_111_222)
        let historicalT2 = Date(timeIntervalSince1970: 1_700_111_333)
        let recorded: [OutboundRequestLogEntry] = [
            OutboundRequestLogEntry(
                timestamp: historicalT2,
                host: "cdn.example.com",
                method: "GET",
                outcome: "200 OK",
                wasBlocked: false
            ),
            OutboundRequestLogEntry(
                timestamp: historicalT1,
                host: "example.com",
                method: "GET",
                outcome: "200 OK",
                wasBlocked: false
            )
        ]
        spool.recordShareExtensionAuditEntries(recorded)

        let hostSuite = "com.curiodb.tests.sec24.\(UUID().uuidString)"
        let hostDefaults = try #require(UserDefaults(suiteName: hostSuite))
        defer { hostDefaults.removePersistentDomain(forName: hostSuite) }
        let hostPolicy = CurioPrivacyPolicy(defaults: hostDefaults)

        spool.drainShareExtensionAuditEntries(into: hostPolicy)
        let drained = hostPolicy.recentOutboundRequests
        #expect(drained.count == 2)
        let timestamps = Set(drained.map { Int($0.timestamp.timeIntervalSince1970) })
        #expect(timestamps == Set([1_700_111_222, 1_700_111_333]))

        // 3. SEC-25: Toggling `isOfflineModeEnabled = true` synchronously broadcasts `.curioOfflineModeDidChange`
        //    with `userInfo["isOffline"] == true` so `CurioAddressGeocoderCache` cancels active `MKLocalSearch` handles.
        final class OfflineFlagRecorder: @unchecked Sendable {
            private let lock = NSLock()
            private var flags: [Bool] = []

            func append(_ flag: Bool) {
                lock.withLock {
                    flags.append(flag)
                }
            }

            var values: [Bool] {
                lock.withLock { flags }
            }
        }

        hostPolicy.isOfflineModeEnabled = false
        let observedOfflineFlags = OfflineFlagRecorder()
        let token = NotificationCenter.default.addObserver(
            forName: .curioOfflineModeDidChange,
            object: hostPolicy,
            queue: nil
        ) { note in
            if let flag = note.userInfo?["isOffline"] as? Bool {
                observedOfflineFlags.append(flag)
            }
        }
        defer { NotificationCenter.default.removeObserver(token) }

        hostPolicy.isOfflineModeEnabled = true
        #expect(observedOfflineFlags.values == [true])
    }
}
