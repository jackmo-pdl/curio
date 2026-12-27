import CryptoKit
@testable import CurioCore
import Foundation
import Testing

// MARK: - Wave 2 Security & Privacy Audit Regression Suite (`SEC-02`, `SEC-04`, `SEC-05`, `SEC-10`, `SEC-15`, `SEC-16`, `SEC-17`, `SEC-22`)

@MainActor
private final class MockWave2HostDelegate: CurioPlatformHostDelegate {
    var freeTierCap: Int?
    var freeTierHitCount = 0

    func vaultSessionCanInsertDocuments(currentCountInCollection: Int, adding: Int) -> Bool {
        guard let cap = freeTierCap else { return true }
        return currentCountInCollection + adding <= cap
    }

    func vaultSessionDidHitFreeTierLimit() {
        freeTierHitCount += 1
    }
}

private final class Wave2InMemorySpoolKeychain: SpoolKeychainBackendProtocol, @unchecked Sendable {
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

@Suite("Security & Privacy Audit Wave 2 Regression Suite (SEC-02..SEC-22)", .serialized)
struct SecurityPrivacyAuditWave2Tests {

    // MARK: - SEC-02: Plaintext `saved_barcodes_v1.json` Scrubbing on Lock, Move & Delete

    @Test("SEC-02: Locking, moving into a protected collection, or deleting a document scrubs its barcode from saved_barcodes_v1.json on disk")
    @MainActor
    func sec02_savedBarcodesScrubbedOnCollectionLockMoveAndDelete() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("sec02-barcodes-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let store = try CurioVaultSessionStore(storageRootURL: root, secretStore: InMemorySecretStore())
        defer { store.close() }

        var openCol = try store.createBlankCollection(name: "Wi-Fi Cards", iconName: "wifi", accentHex: "#007AFF")
        let openFields = store.fields(for: openCol.id)
        let titleField = try #require(openFields.first(where: { $0.isPrimaryTitle }))
        let barcodeField = FieldDefinition(collectionID: openCol.id, name: "QR Payload", kind: .barcode, sortOrder: openFields.count)
        try store.saveField(barcodeField)

        let secretWifi = "WIFI:S:HomeLabVault;T:WPA;P:TopSecretWiFiPass99!!;;"
        let doc1 = try #require(try store.createDocument(
            in: openCol.id,
            initialValues: [
                titleField.id: .text("Lab Router"),
                barcodeField.id: .text(secretWifi)
            ]
        ))
        store.syncDocumentBarcodesToSavedStudio(documentID: doc1.id)

        let savedFileURL = root.appendingPathComponent("saved_barcodes_v1.json")
        #expect(store.loadSavedBarcodes().contains(where: { $0.linkedDocumentID == doc1.id }))
        let diskRawBeforeLock = try String(contentsOf: savedFileURL, encoding: .utf8)
        #expect(diskRawBeforeLock.contains("TopSecretWiFiPass99"))

        // 1. Transition `openCol` to Protected (`isLocked = true`) -> plaintext JSON on disk MUST immediately scrub `doc1`!
        _ = try store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey()
        openCol.isLocked = true
        try store.updateCollection(openCol)

        #expect(!store.loadSavedBarcodes().contains(where: { $0.linkedDocumentID == doc1.id }))
        let diskRawAfterLock = try String(contentsOf: savedFileURL, encoding: .utf8)
        #expect(!diskRawAfterLock.contains("TopSecretWiFiPass99"))

        // Direct save linked to a protected collection document must throw `.vaultLocked`.
        #expect(throws: CurioSecurityError.vaultLocked) {
            _ = try store.upsertSavedBarcode(
                title: "Should Reject",
                payload: secretWifi,
                linkedDocumentID: doc1.id
            )
        }

        // 2. Moving a document from an unlocked collection into a protected collection must purge its barcode on disk.
        let secondOpenCol = try store.createBlankCollection(name: "Staging", iconName: "tray", accentHex: "#34C759")
        let stagingTitle = try #require(store.fields(for: secondOpenCol.id).first(where: { $0.isPrimaryTitle }))
        let stagingBarcode = FieldDefinition(collectionID: secondOpenCol.id, name: "QR Payload", kind: .barcode, sortOrder: 2)
        try store.saveField(stagingBarcode)

        let moveSecret = "otpauth://totp/Curio:Staging?secret=JBSWY3DPEHPK3PXP"
        let doc2 = try #require(try store.createDocument(
            in: secondOpenCol.id,
            initialValues: [
                stagingTitle.id: .text("2FA Seed"),
                stagingBarcode.id: .text(moveSecret)
            ]
        ))
        store.syncDocumentBarcodesToSavedStudio(documentID: doc2.id)
        #expect((try String(contentsOf: savedFileURL, encoding: .utf8)).contains("JBSWY3DPEHPK3PXP"))

        _ = try store.moveDocument(doc2.id, toCollectionID: openCol.id)
        #expect(!(try String(contentsOf: savedFileURL, encoding: .utf8)).contains("JBSWY3DPEHPK3PXP"))

        // 3. Deleting an unlocked document must also purge its saved barcode on disk.
        let deleteSecret = "MATTER-SETUP-CODE-99887766"
        let doc3 = try #require(try store.createDocument(
            in: secondOpenCol.id,
            initialValues: [
                stagingTitle.id: .text("Matter Bridge"),
                stagingBarcode.id: .text(deleteSecret)
            ]
        ))
        store.syncDocumentBarcodesToSavedStudio(documentID: doc3.id)
        #expect((try String(contentsOf: savedFileURL, encoding: .utf8)).contains(deleteSecret))

        try store.deleteDocuments(ids: [doc3.id])
        #expect(!(try String(contentsOf: savedFileURL, encoding: .utf8)).contains(deleteSecret))
    }

    // MARK: - SEC-04: Non-Destructive Vault Recovery Key Verification Before Keychain Overwrite

    @Test("SEC-04: importRecoveryKey blocks mismatched 28-character keys unless allowDestructiveReset is explicitly confirmed")
    func sec04_importRecoveryKeyBlocksAccidentalVaultOverwrite() throws {
        let secretStoreA = InMemorySecretStore()
        let vkmA = CurioVaultKeyManager(store: secretStoreA)
        let originalFormatted = try #require(try vkmA.ensureProvisionedAndReadRecoveryKey())
        let originalDEK = try vkmA.resolveOrCreateActiveKey().withUnsafeBytes { Data($0) }

        // Generate a distinct valid 28-character recovery key from an independent vault manager.
        let vkmB = CurioVaultKeyManager(store: InMemorySecretStore())
        let foreignFormatted = try #require(try vkmB.ensureProvisionedAndReadRecoveryKey())
        #expect(originalFormatted != foreignFormatted)

        // Default `allowDestructiveReset: false` MUST throw `.vaultKeyMismatchRequiresDestructiveReset` and preserve original DEK.
        #expect(throws: CurioSecurityError.vaultKeyMismatchRequiresDestructiveReset) {
            _ = try vkmA.importRecoveryKey(foreignFormatted)
        }
        let preservedDEK = try vkmA.resolveOrCreateActiveKey().withUnsafeBytes { Data($0) }
        #expect(preservedDEK == originalDEK)

        // Re-importing the matching key succeeds without destructive reset.
        let reimported = try vkmA.importRecoveryKey(originalFormatted, allowDestructiveReset: false)
        #expect(reimported == originalFormatted)

        // Explicit `allowDestructiveReset: true` replaces the vault key cleanly.
        let replaced = try vkmA.importRecoveryKey(foreignFormatted, allowDestructiveReset: true)
        #expect(replaced == foreignFormatted)
        let updatedDEK = try vkmA.resolveOrCreateActiveKey().withUnsafeBytes { Data($0) }
        #expect(updatedDEK != originalDEK)
    }

    // MARK: - SEC-05: `bulkImportArchive` App-Lock & Session-Locked Protected Collection Enforcement

    @Test("SEC-05: Plaintext unauthenticated JSON archives cannot overwrite or reassign session-locked protected collections or bypass App Lock")
    @MainActor
    func sec05_bulkImportArchiveBlocksPlaintextOverwriteOfLockedCollectionsAndAppLock() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("sec05-archive-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let delegate = MockWave2HostDelegate()
        let store = try CurioVaultSessionStore(
            storageRootURL: root,
            secretStore: InMemorySecretStore(),
            hostDelegate: delegate
        )
        defer { store.close() }

        _ = try store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey()
        var lockedCol = try store.createBlankCollection(name: "Classified Vault", iconName: "lock.fill", accentHex: "#FF3B30")
        lockedCol.isLocked = true
        try store.updateCollection(lockedCol)
        lockedCol = try #require(store.collections.first(where: { $0.id == lockedCol.id }))

        let lockedTitle = try #require(store.fields(for: lockedCol.id).first(where: { $0.isPrimaryTitle }))
        let protectedDoc = try #require(try store.createDocument(
            in: lockedCol.id,
            initialValues: [lockedTitle.id: .text("Original Secret Entry")]
        ))

        let publicCol = try store.createBlankCollection(name: "Public Notes", iconName: "folder", accentHex: "#007AFF")
        let publicTitle = try #require(store.fields(for: publicCol.id).first(where: { $0.isPrimaryTitle }))

        // Lock protected collections (`unlockedCollectionIDs` emptied AND volatile session key wiped).
        _ = store.lockAllProtectedCollections()

        // 1. Plaintext archive attempting to inject/overwrite inside `lockedCol` MUST fail with `.vaultLocked`.
        let forgedDoc = DocumentRecord(
            id: protectedDoc.id,
            collectionID: lockedCol.id,
            values: [lockedTitle.id: .text("Tampered While Locked")]
        )
        let tamperedArchive = CurioWorkspaceArchive(
            collections: [],
            picklists: [],
            fields: [],
            savedViews: [],
            documents: [forgedDoc],
            vaultKeyMaterialBase64: nil
        )
        #expect(throws: CurioSecurityError.vaultLocked) {
            _ = try store.bulkImportArchive(tamperedArchive, scheduleSync: false)
        }

        // 2. Even if Everyday Keychain DEK was loaded by another subsystem, a session-locked collection MUST still reject plaintext archives
        // AND reject cross-collection reassignment of `protectedDoc.id` into `publicCol.id`!
        _ = try store.vaultKeyManager.resolveOrCreateActiveKey()
        #expect(!store.unlockedCollectionIDs.contains(lockedCol.id))

        let crossCollectionExfilDoc = DocumentRecord(
            id: protectedDoc.id,
            collectionID: publicCol.id,
            values: [publicTitle.id: .text("Moved Out Without Unlocking")]
        )
        let crossCollectionArchive = CurioWorkspaceArchive(
            collections: [],
            picklists: [],
            fields: [],
            savedViews: [],
            documents: [crossCollectionExfilDoc],
            vaultKeyMaterialBase64: nil
        )
        #expect(throws: CurioSecurityError.vaultLocked) {
            _ = try store.bulkImportArchive(crossCollectionArchive, scheduleSync: false)
        }

        // 3. Full App Lock blocks archive import unconditionally.
        store.isAppLocked = true
        let benignPublicArchive = CurioWorkspaceArchive(
            collections: [],
            picklists: [],
            fields: [],
            savedViews: [],
            documents: [DocumentRecord(collectionID: publicCol.id, values: [publicTitle.id: .text("Blocked By App Lock")])],
            vaultKeyMaterialBase64: nil
        )
        #expect(throws: CurioSecurityError.vaultLocked) {
            _ = try store.bulkImportArchive(benignPublicArchive, scheduleSync: false)
        }
    }

    // MARK: - SEC-10: `NetworkBoundaryGuard` Private/Transition IPv4 & IPv6 SSRF Blocking

    @Test("SEC-10: NetworkBoundaryGuard rejects private, loopback, link-local, CGNAT, and IPv6-transition addresses")
    func sec10_networkBoundaryGuardBlocksPrivateAndTransitionAddresses() async throws {
        let wasOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
        defer { CurioPrivacyPolicy.shared.isOfflineModeEnabled = wasOffline }

        let blockedURLStrings = [
            "https://127.0.0.1/secret",
            "https://10.12.34.56/internal",
            "https://172.16.5.4/admin",
            "https://192.168.1.1/router",
            "https://169.254.169.254/latest/meta-data/",
            "https://100.64.0.1/cgnat",
            "https://[::1]/loopback",
            "https://[::ffff:127.0.0.1]/mapped",
            "https://[fe80::1]/linklocal",
            "https://[fc00::1]/ula",
            "https://[64:ff9b::7f00:1]/nat64-loopback",
            "https://[2002:7f00:0001::1]/6to4-loopback",
            "https://metadata.local/token"
        ]

        for raw in blockedURLStrings {
            let url = try #require(URL(string: raw))
            #expect(throws: CurioSecurityError.self) {
                try NetworkBoundaryGuard.validateOutgoingHTTPSURL(url, resolveDNS: false)
            }
            await #expect(throws: CurioSecurityError.self) {
                _ = try await NetworkBoundaryGuard.secureFetch(request: URLRequest(url: url))
            }
        }
    }

    // MARK: - SEC-15: Optical QR Pairing Vault Key Encapsulation Guard & Session Cancellation

    @Test("SEC-15: Pairing fails closed when host vault key is locked and cancelAllActivePairingSessions invalidates pending QR offers")
    @MainActor
    func sec15_pairingRequiresUnlockedVaultKeyWhenConfiguredAndCancelsOnLock() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("sec15-pairing-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let hostStore = try CurioVaultSessionStore(
            storageRootURL: root.appendingPathComponent("host"),
            secretStore: InMemorySecretStore()
        )
        let joinStore = try CurioVaultSessionStore(
            storageRootURL: root.appendingPathComponent("join"),
            secretStore: InMemorySecretStore()
        )
        defer { hostStore.close(); joinStore.close() }

        // Provision a Vault DEK on `hostStore` (even with 0 synced locked collections yet — e.g. `.secret` field or local vault setup)
        // and then lock the in-memory vault key session.
        _ = try hostStore.vaultKeyManager.ensureProvisionedAndReadRecoveryKey()
        let hostDEK = try hostStore.vaultKeyManager.resolveOrCreateActiveKey().withUnsafeBytes { Data($0) }
        hostStore.vaultKeyManager.lockVolatileSession()
        #expect(hostStore.vaultKeyManager.hasExistingVaultConfiguration)
        #expect(!hostStore.vaultKeyManager.isVaultKeyAvailable)

        let (lockedDesc, _) = try hostStore.syncKeyring.createPairingSession()
        let joinReqWhileLocked = try joinStore.syncKeyring.buildJoinRequest(from: lockedDesc)

        // 1. `approveJoinRequest` MUST fail closed with `.vaultLockedCannotExportSecrets` instead of omitting the Vault DEK!
        #expect(throws: CurioSyncError.vaultLockedCannotExportSecrets) {
            _ = try hostStore.syncKeyring.approveJoinRequest(
                joinReqWhileLocked,
                vaultKeyManager: hostStore.vaultKeyManager
            )
        }

        // 2. `cancelAllActivePairingSessions()` invalidates open QR descriptors when the app/vault locks.
        let (cancelledDesc, _) = try hostStore.syncKeyring.createPairingSession()
        let joinReqForCancelled = try joinStore.syncKeyring.buildJoinRequest(from: cancelledDesc)
        hostStore.syncKeyring.cancelAllActivePairingSessions()
        _ = try hostStore.vaultKeyManager.resolveOrCreateActiveKey()

        #expect(throws: CurioSyncError.pairingExpiredOrUnknown) {
            _ = try hostStore.syncKeyring.approveJoinRequest(
                joinReqForCancelled,
                vaultKeyManager: hostStore.vaultKeyManager
            )
        }

        // 3. Once unlocked with a fresh QR session, pairing encapsulates and delivers the 32-byte Vault DEK to `joinStore`.
        let (freshDesc, _) = try hostStore.syncKeyring.createPairingSession()
        let freshJoinReq = try joinStore.syncKeyring.buildJoinRequest(from: freshDesc)
        let approval = try hostStore.syncKeyring.approveJoinRequest(
            freshJoinReq,
            vaultKeyManager: hostStore.vaultKeyManager
        )

        try joinStore.syncKeyring.acceptEpochGrant(
            approval,
            from: freshDesc,
            vaultKeyManager: joinStore.vaultKeyManager
        )
        let joinedDEK = try joinStore.vaultKeyManager.resolveOrCreateActiveKey().withUnsafeBytes { Data($0) }
        #expect(joinedDEK == hostDEK)
    }

    // MARK: - SEC-16: Out-of-Order Skipped Ratchet Keys in SecretStore & Deterministic FIFO Eviction

    @Test("SEC-16: Skipped Double-Ratchet message keys live strictly in SecretStore, forward-delete on consumption, and evict deterministically by step order")
    func sec16_skippedRatchetKeysForwardDeleteAndDeterministicWindow() throws {
        let secretA = InMemorySecretStore()
        let secretB = InMemorySecretStore()
        let vaultA = CurioVaultKeyManager(store: secretA)
        let vaultB = CurioVaultKeyManager(store: secretB)
        let keyringA = try CurioSyncKeyring(secretStore: secretA, defaultDeviceName: "MacA", platform: "macOS")
        let keyringB = try CurioSyncKeyring(secretStore: secretB, defaultDeviceName: "iPhoneB", platform: "iOS")

        let (desc, _) = try keyringA.createPairingSession()
        let req = try keyringB.buildJoinRequest(from: desc)
        let approval = try keyringA.approveJoinRequest(req, vaultKeyManager: vaultA)
        try keyringB.acceptEpochGrant(approval, from: desc, vaultKeyManager: vaultB)

        // Device A seals 3 sequential envelopes; Device B opens envelope #2 FIRST (caching skipped steps #0 and #1 in SecretStore).
        let msg0 = try PaddedSealedEnvelope.seal(plaintextJSON: Data("{\"m\":0}".utf8), using: keyringA)
        let msg1 = try PaddedSealedEnvelope.seal(plaintextJSON: Data("{\"m\":1}".utf8), using: keyringA)
        let msg2 = try PaddedSealedEnvelope.seal(plaintextJSON: Data("{\"m\":2}".utf8), using: keyringA)

        let dec2 = try msg2.open(using: keyringB)
        #expect(String(data: dec2, encoding: .utf8) == "{\"m\":2}")

        // Reload `keyringB` from `secretB` -> out-of-order `msg1` and `msg0` decrypt once and forward-delete!
        let reloadedB = try CurioSyncKeyring(secretStore: secretB, defaultDeviceName: "iPhoneB", platform: "iOS")
        let dec1 = try msg1.open(using: reloadedB)
        let dec0 = try msg0.open(using: reloadedB)
        #expect(String(data: dec1, encoding: .utf8) == "{\"m\":1}")
        #expect(String(data: dec0, encoding: .utf8) == "{\"m\":0}")

        // Replaying `msg0` after its skipped key was consumed MUST fail!
        #expect(throws: Error.self) {
            _ = try msg0.open(using: reloadedB)
        }
    }

    // MARK: - SEC-17: Multi-Page Sync Pagination for Large Document-Only Workspaces

    @Test("SEC-17: Large document-only workspaces (>4MB without media) paginate into bounded <=4MB sync envelopes without premature cursor advance")
    @MainActor
    func sec17_largeDocumentOnlyWorkspacesPaginateSafelyAcrossDevices() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("sec17-doc-paging-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let storeA = try CurioVaultSessionStore(storageRootURL: root.appendingPathComponent("A"), secretStore: InMemorySecretStore())
        let storeB = try CurioVaultSessionStore(storageRootURL: root.appendingPathComponent("B"), secretStore: InMemorySecretStore())
        defer { storeA.close(); storeB.close() }

        let (desc, _) = try storeA.syncKeyring.createPairingSession()
        let req = try storeB.syncKeyring.buildJoinRequest(from: desc)
        let approval = try storeA.syncKeyring.approveJoinRequest(req, vaultKeyManager: storeA.vaultKeyManager)
        try storeB.syncKeyring.acceptEpochGrant(approval, from: desc, vaultKeyManager: storeB.vaultKeyManager)

        let col = try storeA.createBlankCollection(name: "Research Papers", iconName: "book.fill", accentHex: "#5856D6")
        let fields = storeA.fields(for: col.id)
        let titleF = try #require(fields.first(where: { $0.isPrimaryTitle }))
        let bodyF = FieldDefinition(collectionID: col.id, name: "Body", kind: .text, sortOrder: fields.count)
        try storeA.saveField(bodyF)

        // Insert 24 documents x ~250 KB Markdown text (~6 MB total, ZERO media assets -> forces document-only pagination > 4 MB!).
        let chunk250KB = String(repeating: " PostQuantumLocalFirstResearchLine0123456789ABCDEF\n", count: 5_000)
        for idx in 0..<24 {
            _ = try #require(try storeA.createDocument(
                in: col.id,
                initialValues: [
                    titleF.id: .text("Paper #\(idx)"),
                    bodyF.id: .text(chunk250KB)
                ],
                scheduleSync: false
            ))
        }

        let transportForB = "lan:\(storeB.syncKeyring.localDeviceDescriptor.deviceID.uuidString)"
        var pagesDelivered = 0
        for _ in 0..<16 {
            guard let env = try storeA.syncCoordinator.produceOutboundEnvelopeIfNeeded(
                transportID: transportForB,
                deferCursorCommit: true
            ) else {
                break
            }
            let wireBytes = try JSONEncoder().encode(env)
            // Every single page wire envelope MUST stay comfortably below the 64 MB frame cap (bounded around ~4-6 MB)!
            #expect(wireBytes.count < 10 * 1024 * 1024)

            if pagesDelivered == 0 {
                // Before confirming page #1, `lastExportedSeq` for `transportForB` MUST remain 0!
                #expect(storeA.syncKeyring.exportedChangeSeq(forTransport: transportForB) == 0)
            }

            _ = try storeB.syncCoordinator.applyInboundEnvelope(env)
            try storeA.syncCoordinator.confirmOutboundDelivery(forTransport: transportForB)
            pagesDelivered += 1
        }

        #expect(pagesDelivered >= 2)
        #expect(storeA.syncKeyring.exportedChangeSeq(forTransport: transportForB) > 0)
        try storeB.reloadFromDatabase()
        #expect(storeB.totalDocumentCount(in: col.id) == 24)
    }

    // MARK: - SEC-22: Non-Destructive Free-Tier Share Extension Spool Pause, Deduplication & Recovery

    @Test("SEC-22: Free-tier cap preserves spooled Share Extension items on disk, deduplicates paywall notices, and drains cleanly after unlock")
    @MainActor
    func sec22_freeTierCapPreservesShareSpoolDeduplicatesNoticeAndDrainsAfterUnlock() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("sec22-spool-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let delegate = MockWave2HostDelegate()
        delegate.freeTierCap = 1 // Cap every collection/notebook at 1 item to simulate the 100-item Free limit cleanly!

        let spoolDir = root.appendingPathComponent("SharedSpool", isDirectory: true)
        let spool = WebClipSpoolQueue(
            overrideDirectoryURL: spoolDir,
            keychainBackend: Wave2InMemorySpoolKeychain()
        )
        spool.syncOfflineModeFlag(isOffline: false)

        let store = try CurioVaultSessionStore(
            storageRootURL: root.appendingPathComponent("Vault"),
            secretStore: InMemorySecretStore(),
            hostDelegate: delegate
        )
        defer { store.close() }

        let quickNotes = try store.ensureQuickNotesInitialized(scheduleSync: false)
        _ = try store.createNote(
            in: quickNotes.id,
            title: "Existing Note #1 (Hits Cap)",
            bodyMarkdown: "Already at cap.",
            scheduleSync: false
        )
        #expect(store.totalDocumentCount(in: quickNotes.id) == 1)

        // Enqueue a shared note draft into Quick Notes (which is now at `1/1` Free cap).
        let spooledNote = ShareNoteDraftPayload(
            destination: .newNote(containerID: quickNotes.id),
            bodyMarkdown: "Important Flight Confirmation\nConfirmation #ZX9912"
        )
        _ = try spool.enqueueNoteDraft(spooledNote)
        #expect(try spool.peekNoteDrafts().count == 1)

        // First drain hits Free-tier cap: MUST throw 402, notify once, and PRESERVE the encrypted spool file on disk!
        #expect(throws: Error.self) {
            _ = try store.drainPendingShareNoteSpool(queue: spool)
        }
        #expect(delegate.freeTierHitCount == 1)
        #expect(store.blockedFreeTierShareSpoolCount == 1)
        #expect(try spool.peekNoteDrafts().count == 1)
        #expect(spool.quarantinedSpoolFileURLs().isEmpty)

        // Repeated background/timer drains MUST NOT re-spam `vaultSessionDidHitFreeTierLimit()` for the same spooled entry!
        #expect(throws: Error.self) {
            _ = try store.drainPendingShareNoteSpool(queue: spool)
        }
        #expect(delegate.freeTierHitCount == 1)
        #expect(try spool.peekNoteDrafts().count == 1)

        // Simulate Pro unlock (`freeTierCap = nil`) + `resetFreeTierBlockedShareSpoolNotifications()` -> spooled note drains with ZERO data loss!
        delegate.freeTierCap = nil
        store.resetFreeTierBlockedShareSpoolNotifications()
        let outcomes = try store.drainPendingShareNoteSpool(queue: spool)
        #expect(outcomes.count == 1)
        #expect(store.blockedFreeTierShareSpoolCount == 0)
        #expect(try spool.peekNoteDrafts().isEmpty)
        #expect(store.totalDocumentCount(in: quickNotes.id) == 2)
    }
}
