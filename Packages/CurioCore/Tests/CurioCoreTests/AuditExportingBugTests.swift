import CoreGraphics
import CryptoKit
@testable import CurioCore
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@Suite("Audit Exporting Critical & High Bug Regressions")
struct AuditExportingBugTests {

    // MARK: - Isolated Test Helpers

    @MainActor
    private final class MockBiometricHostDelegate: CurioPlatformHostDelegate {
        var biometricResult: Bool
        var biometricPromptCount: Int = 0
        var syncScheduleCount: Int = 0

        init(biometricResult: Bool = true) {
            self.biometricResult = biometricResult
        }

        func vaultSessionRequestAuthenticateBiometrics(reason: String) async -> Bool {
            _ = reason
            biometricPromptCount += 1
            return biometricResult
        }

        func vaultSessionScheduleAutomaticSync() {
            syncScheduleCount += 1
        }
    }

    private static func makeTempDir(prefix: String) -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
    }

    private static func makePNGData(seed: UInt8, dimension: Int = 16) throws -> Data {
        let pixelCount = dimension * dimension
        var pixels = [UInt8](repeating: 255, count: pixelCount * 4)
        for idx in 0..<pixelCount {
            let base = idx * 4
            pixels[base] = seed &+ UInt8(idx % 61)
            pixels[base + 1] = (seed &* 3) &+ UInt8((idx / dimension) % 53)
            pixels[base + 2] = 200 &- (seed % 90)
            pixels[base + 3] = 255
        }
        let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        let ctx = try #require(
            CGContext(
                data: &pixels,
                width: dimension,
                height: dimension,
                bitsPerComponent: 8,
                bytesPerRow: dimension * 4,
                space: cs,
                bitmapInfo: info
            )
        )
        let cgImage = try #require(ctx.makeImage())
        let out = NSMutableData()
        let dest = try #require(
            CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil)
        )
        CGImageDestinationAddImage(dest, cgImage, nil)
        #expect(CGImageDestinationFinalize(dest))
        return out as Data
    }

    @MainActor
    private static func pairStores(_ host: CurioVaultSessionStore, _ joiner: CurioVaultSessionStore) throws {
        let (descriptor, _) = try host.syncKeyring.createPairingSession()
        let request = try joiner.syncKeyring.buildJoinRequest(from: descriptor)
        let grant = try host.syncKeyring.approveJoinRequest(request, vaultKeyManager: host.vaultKeyManager)
        try joiner.syncKeyring.acceptEpochGrant(grant, from: descriptor, vaultKeyManager: joiner.vaultKeyManager)
    }

    // MARK: - Primary Critical & High Exporting Findings

    @Test("CURIO-002 (Part 1): Encrypted .curioarchive with >25 MB decompressed JSON must restore up to archive byte limit")
    func curio002_encryptedArchiveAbove25MBDecompressedJSONFailsRestore() throws {
        let col = CollectionSchema(name: "Photo Vault")
        let titleField = FieldDefinition(
            collectionID: col.id,
            name: "Title",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let doc = DocumentRecord(
            collectionID: col.id,
            values: [titleField.id: .text("High-Res Scan")]
        )
        let fakeSHA = String(repeating: "a", count: 64)
        let ref = MediaReference(
            sha256: fakeSHA,
            fileExtension: "jpg",
            originalFilename: "scan.jpg",
            width: 4000,
            height: 3000,
            byteSize: 20 * 1024 * 1024
        )
        // ~27 MB Base64 payload pushes decompressed JSON past maxImportBytes (25 MB) while staying well under maxArchiveBytes (250 MB)
        let largeBase64 = String(repeating: "A", count: 27 * 1024 * 1024)
        let archive = CurioWorkspaceArchive(
            collections: [col],
            picklists: [],
            fields: [titleField],
            savedViews: [],
            documents: [doc],
            mediaAssets: [
                BundledArchiveMediaAsset(reference: ref, originalBase64: largeBase64, thumbnailBase64: nil)
            ]
        )

        let backupSecret = "archive-restore-passphrase-2026"
        let encoded = try CSVAndJSONCodec.encodeEncryptedWorkspaceArchive(
            archive,
            secret: backupSecret,
            iterations: CSVAndJSONCodec.minArchivePBKDF2Iterations
        )
        #expect(encoded.count < CSVAndJSONCodec.maxArchiveBytes)
        #expect(CSVAndJSONCodec.isEncryptedWorkspaceArchive(encoded) == true)

        do {
            let restored = try CSVAndJSONCodec.decodeEncryptedWorkspaceArchive(encoded, secret: backupSecret)
            #expect(restored.collections.count == 1)
            #expect(restored.documents.count == 1)
            #expect(restored.mediaAssets?.first?.originalBase64?.count == largeBase64.count)
        }
    }

    @Test("CURIO-002 (Part 2): bulkImportArchive must stamp field_hlc edits so restored backups survive peer sync")
    @MainActor
    func curio002_bulkImportArchiveOmitsFieldHLCStampsAndLosesPostRestorePeerSync() throws {
        let rootA = Self.makeTempDir(prefix: "Curio002A")
        let rootB = Self.makeTempDir(prefix: "Curio002B")
        let mailboxDir = Self.makeTempDir(prefix: "Curio002Mailbox")
        defer {
            try? FileManager.default.removeItem(at: rootA)
            try? FileManager.default.removeItem(at: rootB)
            try? FileManager.default.removeItem(at: mailboxDir)
        }

        let storeA = try CurioVaultSessionStore(storageRootURL: rootA, secretStore: InMemorySecretStore())
        defer { storeA.close() }
        let storeB = try CurioVaultSessionStore(storageRootURL: rootB, secretStore: InMemorySecretStore())
        defer { storeB.close() }

        try Self.pairStores(storeA, storeB)
        let relay = BlindMailboxSyncRelay()

        let col = try storeA.createBlankCollection(name: "Projects", scheduleSync: false)
        let titleField = try #require(storeA.fields(for: col.id).first(where: { $0.isPrimaryTitle }))
        let notesField = try storeA.shortcutsUpsertField(in: col.id, name: "Status Note", kind: .text)

        var initialDoc = DocumentRecord(
            collectionID: col.id,
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_700_000_000),
            values: [
                titleField.id: .text("Apollo"),
                notesField.id: .text("Clean Backup Baseline")
            ]
        )
        initialDoc = try storeA.upsertDocument(
            initialDoc,
            editedFieldIDs: [titleField.id, notesField.id],
            scheduleSync: false
        )

        // Capture a backup snapshot at t0
        let backupSnapshot = try storeA.makeEncryptedArchiveSnapshot()

        // Sync baseline from A -> B
        _ = try relay.synchronize(using: storeA.syncCoordinator, directoryURL: mailboxDir)
        _ = try relay.synchronize(using: storeB.syncCoordinator, directoryURL: mailboxDir)
        try storeB.reloadFromDatabase()

        // Peer B makes an unwanted edit at t1 (> t0) before A restores the t0 backup at t2 (> t1)
        try storeB.updateDocumentValue(
            docID: initialDoc.id,
            fieldID: notesField.id,
            value: .text("Accidental Peer Corruption"),
            scheduleSync: false
        )
        _ = try relay.synchronize(using: storeB.syncCoordinator, directoryURL: mailboxDir)

        // User restores the clean backup onto Device A now (with scheduleSync == true)
        try storeA.deleteDocuments(ids: [initialDoc.id], recordUndo: false, scheduleSync: false)
        _ = try storeA.bulkImportArchive(backupSnapshot, scheduleSync: true)

        // Sync mailbox between A and B after the restore
        _ = try relay.synchronize(using: storeA.syncCoordinator, directoryURL: mailboxDir)
        try storeA.reloadFromDatabase()

        do {
            let postSyncDocA = try #require(storeA.documentsByID[initialDoc.id])
            #expect(postSyncDocA.values[notesField.id] == .text("Clean Backup Baseline"))
        }
    }

    @Test("CURIO-003: makeEncryptedArchiveSnapshot must throw vaultLocked instead of exporting empty shells and nil DEK when RAM-Only vault is locked")
    @MainActor
    func curio003_makeEncryptedArchiveSnapshotWhileRAMOnlyVaultLockedExportsEmptyShells() throws {
        let tmpRoot = Self.makeTempDir(prefix: "Curio003")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(storageRootURL: tmpRoot, secretStore: InMemorySecretStore())
        defer { store.close() }

        let lockedCol = try store.createBlankCollection(name: "Identity Vault", isLocked: true, scheduleSync: false)
        _ = try store.shortcutsUpsertField(in: lockedCol.id, name: "Passport Number", kind: .text)
        let doc = try store.createDocumentWithNamedFields(
            in: lockedCol.id,
            primaryTitle: "Primary Passport",
            namedFields: ["Passport Number": "P-9948123"],
            isPinned: true
        )
        let pngBytes = try Self.makePNGData(seed: 17)
        try store.attachDocumentCoverImageData(pngBytes, filename: "passport-cover.png", to: doc.id, scheduleSync: false)

        let vaultPassphrase = "ram-only-master-passphrase"
        try store.vaultKeyManager.enableRAMOnlyPassphrase(
            vaultPassphrase,
            iterations: CSVAndJSONCodec.minArchivePBKDF2Iterations
        )
        _ = store.lockAllProtectedCollections()

        #expect(store.vaultKeyManager.isRAMOnlyPassphraseMode == true)
        #expect(store.vaultKeyManager.isVaultKeyAvailable == false)

        do {
            #expect(throws: CurioSecurityError.vaultLocked) {
                _ = try store.makeEncryptedArchiveSnapshot()
            }
        }
    }

    @Test("CURIO-030: Locked vault sessions must hide locked document secret rows and block cipher decryption while locked")
    @MainActor
    func curio030_lockedVaultSessionStillDisplaysSecretFieldRowsAndPermitsCipherDecrypt() throws {
        let tmpRoot = Self.makeTempDir(prefix: "Curio030")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(storageRootURL: tmpRoot, secretStore: InMemorySecretStore())
        defer { store.close() }

        let lockedCol = try store.createBlankCollection(name: "Logins", isLocked: true, scheduleSync: false)
        let secretField = try store.shortcutsUpsertField(in: lockedCol.id, name: "Admin Password", kind: .secret)
        var groupSecretField = FieldDefinition(
            collectionID: lockedCol.id,
            name: "Recovery Codes",
            kind: .group,
            sortOrder: 2,
            configuration: FieldConfiguration(groupItemKind: .secret)
        )
        try store.saveField(groupSecretField, scheduleSync: false)
        groupSecretField = try #require(store.fields(for: lockedCol.id).first(where: { $0.id == groupSecretField.id }))

        let created = try store.createDocumentWithNamedFields(
            in: lockedCol.id,
            primaryTitle: "Production DB",
            namedFields: ["Admin Password": "correct-horse-staple"],
            allowSecretFields: true
        )
        let capturedEnvelope: EncryptedSecretEnvelope = try {
            guard case .secret(let env) = created.values[secretField.id] else {
                throw CurioSecurityError.encryptionFailed
            }
            return env
        }()

        // Simulate Auto-Lock / Manual Lock while the document detail view remains open
        _ = store.lockAllProtectedCollections()
        let lockedColAfter = try #require(store.collections.first(where: { $0.id == lockedCol.id }))
        let shellDoc = try #require(store.documentsByID[created.id])
        let colFields = store.fields(for: lockedCol.id)

        #expect(store.isCollectionUnlocked(lockedColAfter) == false)
        #expect(store.vaultKeyManager.isVaultKeyAvailable == false)
        #expect(shellDoc.values.isEmpty == true)

        do {
            #expect(store.shouldDisplayFieldInDocument(secretField, on: shellDoc, collectionFields: colFields) == false)
            #expect(store.shouldDisplayFieldInDocument(groupSecretField, on: shellDoc, collectionFields: colFields) == false)
            #expect(throws: CurioSecurityError.vaultLocked) {
                _ = try store.cipher.decrypt(
                    envelope: capturedEnvelope,
                    collectionID: lockedCol.id,
                    fieldID: secretField.id,
                    docID: created.id
                )
            }
        }
    }

    @Test("CURIO-031: Locking protected collections must purge temporaryDirectory/CurioExports plaintext export files")
    @MainActor
    func curio031_vaultLockMethodsNeverPurgeTemporaryCurioExports() throws {
        let tmpRoot = Self.makeTempDir(prefix: "Curio031")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(storageRootURL: tmpRoot, secretStore: InMemorySecretStore())
        defer { store.close() }

        let lockedCol = try store.createBlankCollection(name: "Medical Records", isLocked: true, scheduleSync: false)
        _ = try store.shortcutsUpsertField(in: lockedCol.id, name: "Diagnosis", kind: .text)
        _ = try store.createDocumentWithNamedFields(
            in: lockedCol.id,
            primaryTitle: "Annual Lab Panel",
            namedFields: ["Diagnosis": "Confidential Result"]
        )

        let exported = try #require(store.exportCollectionTable(collectionID: lockedCol.id, format: .csvUTF8))
        let exportsDir = FileManager.default.temporaryDirectory.appendingPathComponent("CurioExports", isDirectory: true)
        try FileManager.default.createDirectory(at: exportsDir, withIntermediateDirectories: true)
        let tempExportFile = exportsDir.appendingPathComponent("Curio031-\(UUID().uuidString)-\(exported.filename)")
        defer { try? FileManager.default.removeItem(at: tempExportFile) }

        try Data(exported.content.utf8).write(to: tempExportFile, options: .atomic)
        #expect(FileManager.default.fileExists(atPath: tempExportFile.path) == true)

        store.lockCollectionSession(lockedCol.id)
        _ = store.lockAllProtectedCollections()

        do {
            #expect(FileManager.default.fileExists(atPath: tempExportFile.path) == false)
        }
    }

    @Test("CURIO-032: exportPlaintextArchiveData must redact CustomRESTCatalogConfig credentials and avoid dangling unbundled MediaReferences")
    @MainActor
    func curio032_exportPlaintextArchiveDataLeaksCustomRESTCredentialsAndEmitsDanglingMediaRefs() throws {
        let srcRoot = Self.makeTempDir(prefix: "Curio032Src")
        let dstRoot = Self.makeTempDir(prefix: "Curio032Dst")
        defer {
            try? FileManager.default.removeItem(at: srcRoot)
            try? FileManager.default.removeItem(at: dstRoot)
        }

        let store = try CurioVaultSessionStore(storageRootURL: srcRoot, secretStore: InMemorySecretStore())
        defer { store.close() }

        var col = try store.createBlankCollection(
            name: "Vinyl Catalog",
            autoFillEnabled: true,
            catalogCategory: .customREST,
            scheduleSync: false
        )
        col.customCatalogConfig = CustomRESTCatalogConfig(
            name: "Private Music API",
            endpointTemplate: "https://catalog_user:BasicPass987@api.example.com/v1/search?token=TEST_API_TOKEN_999&api_key=TEST_QUERY_KEY_888&q={{query}}"
        )
        try store.updateCollection(col, scheduleSync: false)

        let doc = try store.createDocumentWithNamedFields(
            in: col.id,
            primaryTitle: "Kind of Blue",
            namedFields: [:]
        )
        let pngData = try Self.makePNGData(seed: 42)
        try store.attachImageData(pngData, filename: "sleeve.png", to: doc.id, scheduleSync: false)

        let exportedData = try store.exportPlaintextArchiveData()
        let exportedJSON = String(decoding: exportedData, as: UTF8.self)
        let decodedArchive = try CSVAndJSONCodec.decodeWorkspaceArchive(exportedData)

        let destStore = try CurioVaultSessionStore(storageRootURL: dstRoot, secretStore: InMemorySecretStore())
        defer { destStore.close() }
        _ = try destStore.bulkImportArchive(decodedArchive, scheduleSync: false)

        let restoredDoc = try #require(destStore.documentsByID[doc.id])
        let coverField = try #require(destStore.fields(for: col.id).first(where: { $0.kind == .image }))

        do {
            #expect(!exportedJSON.contains("TEST_API_TOKEN_999"))
            #expect(!exportedJSON.contains("TEST_QUERY_KEY_888"))
            #expect(!exportedJSON.contains("BasicPass987"))
            if case .media(let restoredRef) = restoredDoc.values[coverField.id] {
                let loadedBytes = try destStore.mediaVault.loadImageData(
                    for: restoredRef,
                    preferOriginal: true,
                    isLockedDomain: false,
                    decryptionKey: nil
                )
                #expect(!loadedBytes.isEmpty)
            }
        }
    }

    @Test("CURIO-033: Unhydrated pending remote image URLs must survive JSON export, CSV table export, and cross-collection moveDocument")
    @MainActor
    func curio033_pendingRemoteImageURLsDroppedInJSONExportTableExportAndCrossCollectionMove() throws {
        let tmpRoot = Self.makeTempDir(prefix: "Curio033")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(storageRootURL: tmpRoot, secretStore: InMemorySecretStore())
        defer { store.close() }

        let sourceCol = try store.createBlankCollection(name: "Wishlist", scheduleSync: false)
        let artworkField = try store.shortcutsUpsertField(in: sourceCol.id, name: "Artwork", kind: .image)

        let targetCol = try store.createBlankCollection(name: "Purchased", scheduleSync: false)
        let posterField = try store.shortcutsUpsertField(in: targetCol.id, name: "Poster", kind: .image)

        let pendingURL = "https://cdn.example.com/covers/synth-42.jpg"
        let titleField = try #require(store.fields(for: sourceCol.id).first(where: { $0.isPrimaryTitle }))
        let doc = try store.upsertDocument(
            DocumentRecord(
                collectionID: sourceCol.id,
                values: [
                    titleField.id: .text("Analog Synth"),
                    artworkField.id: .text(pendingURL)
                ]
            ),
            editedFieldIDs: [titleField.id, artworkField.id],
            scheduleSync: false
        )
        #expect(store.pendingRemoteImageCount(in: sourceCol.id) == 1)

        let sourceFields = store.fields(for: sourceCol.id)
        let jsonRecordsData = SpreadsheetBridgeCodec.encodeJSONRecordsData(
            collection: sourceCol,
            fields: sourceFields,
            documents: [doc],
            context: store.formulaContext
        )
        let rawJSONObj = try JSONSerialization.jsonObject(with: jsonRecordsData)
        guard let jsonArray = rawJSONObj as? [[String: Any]],
              let exportedFieldsObj = jsonArray.first?["fields"] as? [String: Any] else {
            Issue.record("Expected JSON array of record dictionaries from encodeJSONRecordsData")
            return
        }

        let csvExport = SpreadsheetBridgeCodec.exportTable(
            collection: sourceCol,
            fields: sourceFields,
            documents: [doc],
            context: store.formulaContext,
            format: .csvUTF8
        )

        let movedDoc = try #require(try store.moveDocument(doc.id, toCollectionID: targetCol.id, scheduleSync: false))

        do {
            #expect(exportedFieldsObj["Artwork"] as? String == pendingURL)
            #expect(csvExport.contains(pendingURL))
            #expect(movedDoc.values[posterField.id] == .text(pendingURL))
        }
    }

    @Test("CURIO-037: Unscoped shortcutsEligibleSavedViews(in: nil) must exclude .requireBiometrics collections without biometric auth")
    @MainActor
    func curio037_unscopedShortcutsEligibleSavedViewsBypassesRequireBiometricsPolicy() throws {
        let tmpRoot = Self.makeTempDir(prefix: "Curio037")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(storageRootURL: tmpRoot, secretStore: InMemorySecretStore())
        defer { store.close() }

        let openCol = try store.createBlankCollection(
            name: "Public Books",
            shortcutsPolicy: .allowed,
            scheduleSync: false
        )
        let bioCol = try store.createBlankCollection(
            name: "Executive Compensation",
            shortcutsPolicy: .requireBiometrics,
            scheduleSync: false
        )
        #expect(bioCol.effectiveShortcutsPolicy == .requireBiometrics)

        let openView = SavedViewDefinition(collectionID: openCol.id, name: "Favorites", layout: .table)
        let bioView = SavedViewDefinition(collectionID: bioCol.id, name: "Top Bonus Band", layout: .table)
        try store.saveSavedView(openView, scheduleSync: false)
        try store.saveSavedView(bioView, scheduleSync: false)

        // Verify sibling unscoped summary query properly blocks .requireBiometrics
        let unscopedSummaries = store.shortcutsEvaluatedSummaries(in: nil)
        #expect(!unscopedSummaries.contains(where: { $0.collectionID == bioCol.id }))

        let unscopedViews = store.shortcutsEligibleSavedViews(in: nil)
        #expect(unscopedViews.contains(where: { $0.id == openView.id }))

        do {
            #expect(!unscopedViews.contains(where: { $0.collectionID == bioCol.id }))
        }
    }

    // MARK: - Cross-Boundary Critical & High Findings Affecting Exporting

    @Test("CURIO-004: Exported .curioarchive restored onto a locked device with an existing local Vault DEK must rewrap .secret envelopes and .cenc media to the local DEK")
    @MainActor
    func curio004_crossDeviceEncryptedArchiveRestoreCausesSplitKeySecretAndMediaCorruption() throws {
        let rootA = Self.makeTempDir(prefix: "Curio004A")
        let rootB = Self.makeTempDir(prefix: "Curio004B")
        defer {
            try? FileManager.default.removeItem(at: rootA)
            try? FileManager.default.removeItem(at: rootB)
        }

        // Device A (Vault DEK K1) exports an encrypted backup containing both a .secret field and locked .cenc media
        let storeA = try CurioVaultSessionStore(storageRootURL: rootA, secretStore: InMemorySecretStore())
        defer { storeA.close() }

        let openColA = try storeA.createBlankCollection(name: "Server Credentials", isLocked: false, scheduleSync: false)
        let secretFieldA = try storeA.shortcutsUpsertField(in: openColA.id, name: "SSH Passphrase", kind: .secret)
        let secretDocA = try storeA.createDocumentWithNamedFields(
            in: openColA.id,
            primaryTitle: "Bastion Host",
            namedFields: ["SSH Passphrase": "alpha-bravo-charlie-delta"],
            allowSecretFields: true
        )

        let lockedColA = try storeA.createBlankCollection(name: "Private Scans", isLocked: true, scheduleSync: false)
        let imgFieldA = try storeA.shortcutsUpsertField(in: lockedColA.id, name: "Scan", kind: .image)
        let imgDocA = try storeA.createDocumentWithNamedFields(
            in: lockedColA.id,
            primaryTitle: "Deed Scan",
            namedFields: [:]
        )
        let pngBytes = try Self.makePNGData(seed: 91)
        try storeA.attachImageData(pngBytes, filename: "deed.png", to: imgDocA.id, fieldID: imgFieldA.id, scheduleSync: false)

        let snapshotA = try storeA.makeEncryptedArchiveSnapshot()
        let sealedArchive = try CSVAndJSONCodec.encodeEncryptedWorkspaceArchive(
            snapshotA,
            secret: "cross-device-backup-key",
            iterations: CSVAndJSONCodec.minArchivePBKDF2Iterations
        )

        // Device B already has its own distinct Vault DEK K2 provisioned
        let storeB = try CurioVaultSessionStore(storageRootURL: rootB, secretStore: InMemorySecretStore())
        defer { storeB.close() }
        let keyB = try #require(try storeB.vaultKeyManager.ensureProvisionedAndReadRecoveryKey())
        try storeB.unlockVaultWithPassphraseOrKey(keyB)

        let decodedOnB = try CSVAndJSONCodec.decodeEncryptedWorkspaceArchive(sealedArchive, secret: "cross-device-backup-key")
        _ = try storeB.bulkImportArchive(decodedOnB, scheduleSync: false)

        let restoredSecretDocB = try #require(storeB.documentsByID[secretDocA.id])
        let restoredEnvelopeB: EncryptedSecretEnvelope = try {
            guard case .secret(let env) = restoredSecretDocB.values[secretFieldA.id] else {
                throw CurioSecurityError.decryptionFailed
            }
            return env
        }()

        // Also test restoring onto a locked destination store C (provisioned with K3 != K1) where locked .cenc media falls back to K1 or throws vaultLocked
        let rootC = Self.makeTempDir(prefix: "Curio004C")
        defer { try? FileManager.default.removeItem(at: rootC) }
        let storeC = try CurioVaultSessionStore(storageRootURL: rootC, secretStore: InMemorySecretStore())
        defer { storeC.close() }
        let keyC = try #require(try storeC.vaultKeyManager.ensureProvisionedAndReadRecoveryKey())
        _ = storeC.lockAllProtectedCollections()
        #expect(storeC.vaultKeyManager.isVaultKeyAvailable == false)

        do {
            let decryptedSecret = try storeB.cipher.decrypt(
                envelope: restoredEnvelopeB,
                collectionID: openColA.id,
                fieldID: secretFieldA.id,
                docID: secretDocA.id
            )
            #expect(decryptedSecret == "alpha-bravo-charlie-delta")

            _ = try storeC.bulkImportArchive(decodedOnB, scheduleSync: false)
            try storeC.unlockVaultWithPassphraseOrKey(keyC)
            let restoredImgDocC = try #require(storeC.documentsByID[imgDocA.id])
            if case .media(let refC) = restoredImgDocC.values[imgFieldA.id] {
                let loadedImage = try storeC.mediaVault.loadImageData(
                    for: refC,
                    preferOriginal: true,
                    isLockedDomain: true,
                    decryptionKey: storeC.vaultKeyManager.unlockedSymmetricKey
                )
                #expect(!loadedImage.isEmpty)
            }
        }
    }

    @Test("CURIO-005: Restoring exported .curioarchive under Free Tier cap must never write truncated locked-collection media as plaintext")
    @MainActor
    func curio005_encryptedArchiveRestoreWithFreeTierCapLeaksTruncatedLockedMediaAsPlaintext() throws {
        let rootA = Self.makeTempDir(prefix: "Curio005A")
        let rootB = Self.makeTempDir(prefix: "Curio005B")
        defer {
            try? FileManager.default.removeItem(at: rootA)
            try? FileManager.default.removeItem(at: rootB)
        }

        let storeA = try CurioVaultSessionStore(storageRootURL: rootA, secretStore: InMemorySecretStore())
        defer { storeA.close() }

        let lockedCol = try storeA.createBlankCollection(name: "Locked Photos", isLocked: true, scheduleSync: false)
        let photoField = try storeA.shortcutsUpsertField(in: lockedCol.id, name: "Photo", kind: .image)

        var refs: [MediaReference] = []
        for idx in 0..<3 {
            let d = try storeA.createDocumentWithNamedFields(
                in: lockedCol.id,
                primaryTitle: "Private Photo \(idx + 1)",
                namedFields: [:]
            )
            let bytes = try Self.makePNGData(seed: UInt8(30 + idx * 19))
            try storeA.attachImageData(bytes, filename: "private-\(idx).png", to: d.id, fieldID: photoField.id, scheduleSync: false)
            let updated = try #require(storeA.documentsByID[d.id])
            guard case .media(let ref) = updated.values[photoField.id] else {
                Issue.record("Expected ingested media reference")
                return
            }
            refs.append(ref)
        }

        let exportedSnapshot = try storeA.makeEncryptedArchiveSnapshot()
        #expect(exportedSnapshot.mediaAssets?.count == 3)

        let storeB = try CurioVaultSessionStore(storageRootURL: rootB, secretStore: InMemorySecretStore())
        defer { storeB.close() }

        let didCap = try storeB.bulkImportArchive(exportedSnapshot, freeTierCapPerCollection: 2, scheduleSync: false)
        #expect(didCap == true)
        #expect(storeB.totalDocumentCount(in: lockedCol.id) == 2)

        // Identify the locked photo belonging to the document dropped by freeTierCapPerCollection
        let survivingSHAs = Set(
            storeB.documents(in: lockedCol.id).compactMap { doc -> String? in
                if case .media(let r) = doc.values[photoField.id] { return r.sha256 }
                return nil
            }
        )
        let cappedRef = try #require(refs.first(where: { !survivingSHAs.contains($0.sha256) }))
        let plaintextOriginalURL = try storeB.mediaVault.originalURL(for: cappedRef)

        do {
            #expect(FileManager.default.fileExists(atPath: plaintextOriginalURL.path) == false)
        }
    }

    @Test("CURIO-006: Importing a plaintext JSON archive while a sibling vault is unlocked must never downgrade a locked collection to isLocked == false")
    @MainActor
    func curio006_importingPlaintextArchiveWhileSiblingVaultUnlockedDowngradesLockedCollection() throws {
        let tmpRoot = Self.makeTempDir(prefix: "Curio006")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(storageRootURL: tmpRoot, secretStore: InMemorySecretStore())
        defer { store.close() }

        let lockedA = try store.createBlankCollection(name: "Classified Vault A", isLocked: true, scheduleSync: false)
        _ = try store.createDocumentWithNamedFields(in: lockedA.id, primaryTitle: "Encrypted Entry", namedFields: [:])
        let lockedB = try store.createBlankCollection(name: "Unlocked Sibling Vault B", isLocked: true, scheduleSync: false)

        // Lock only Collection A while Collection B keeps the session vault key active in RAM
        store.lockCollectionSession(lockedA.id)
        #expect(store.unlockedCollectionIDs.contains(lockedA.id) == false)
        #expect(store.unlockedCollectionIDs.contains(lockedB.id) == true)
        #expect(store.vaultKeyManager.isVaultKeyAvailable == true)

        // Simulate a plaintext JSON archive containing lockedA's UUID with isLocked == false
        var downgradedSchema = lockedA
        downgradedSchema.isLocked = false
        let fieldsA = store.fields(for: lockedA.id)
        let injectedDoc = DocumentRecord(
            collectionID: lockedA.id,
            values: Dictionary(uniqueKeysWithValues: fieldsA.filter(\.isPrimaryTitle).map { ($0.id, FieldValue.text("Injected Plaintext")) })
        )
        let plaintextArchive = CurioWorkspaceArchive(
            collections: [downgradedSchema],
            picklists: [],
            fields: fieldsA,
            savedViews: [],
            documents: [injectedDoc]
        )
        let jsonBytes = try CSVAndJSONCodec.encodeWorkspaceArchive(plaintextArchive)
        let decoded = try CSVAndJSONCodec.decodeWorkspaceArchive(jsonBytes)

        _ = try store.bulkImportArchive(decoded, scheduleSync: false)
        let persistedA = try #require(store.collections.first(where: { $0.id == lockedA.id }))

        do {
            #expect(persistedA.isLocked == true)
        }
    }

    @Test("CURIO-009: Locked .requireBiometrics collections must redact Shortcuts display titles even when useBlindShortcutAliases is false")
    @MainActor
    func curio009_lockedRequireBiometricsCollectionExposesPlaintextDisplayTitleWhenBlindAliasesDisabled() throws {
        let tmpRoot = Self.makeTempDir(prefix: "Curio009")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(storageRootURL: tmpRoot, secretStore: InMemorySecretStore())
        defer { store.close() }

        let taxCol = try store.createBlankCollection(
            name: "Tax Audit 2026",
            isLocked: true,
            shortcutsPolicy: .requireBiometrics,
            scheduleSync: false
        )
        _ = store.lockAllProtectedCollections()

        let lockedCol = try #require(store.collections.first(where: { $0.id == taxCol.id }))
        #expect(store.shortcutsIsCollectionUnlocked(lockedCol) == false)
        #expect(store.shortcutsEligibleCollections().contains(where: { $0.id == lockedCol.id }) == true)

        do {
            #expect(lockedCol.shortcutsDisplayTitle(useBlindAlias: false) == lockedCol.shortcutsAliasCode)
        }
    }

    @Test("CURIO-010: shortcutsAuthenticateBiometrics must short-circuit without prompting biometrics when RAM-Only vault is locked")
    @MainActor
    func curio010_headlessBiometricShortcutsAuthPromptsBeforeCheckingRAMOnlyMode() async throws {
        let tmpRoot = Self.makeTempDir(prefix: "Curio010")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let delegate = MockBiometricHostDelegate(biometricResult: true)
        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: InMemorySecretStore(),
            hostDelegate: delegate
        )
        defer { store.close() }

        let bioVault = try store.createBlankCollection(
            name: "RAM-Only Vault",
            isLocked: true,
            shortcutsPolicy: .requireBiometrics,
            scheduleSync: false
        )
        try store.vaultKeyManager.enableRAMOnlyPassphrase(
            "ram-only-shortcuts-pass",
            iterations: CSVAndJSONCodec.minArchivePBKDF2Iterations
        )
        _ = store.lockAllProtectedCollections()
        #expect(store.vaultKeyManager.isRAMOnlyPassphraseMode == true)
        #expect(store.vaultKeyManager.isVaultKeyAvailable == false)

        let authResult = await store.shortcutsAuthenticateBiometrics(
            for: bioVault,
            reason: "Export Protected Collection"
        )
        #expect(authResult == false)

        do {
            #expect(delegate.biometricPromptCount == 0)
        }
    }

    @Test("CURIO-020: Replacing an image and locking a collection must purge orphaned plaintext media files from MediaVault")
    @MainActor
    func curio020_lockingCollectionAfterImageReplacementLeavesOrphanedPlaintextMediaOnDisk() throws {
        let tmpRoot = Self.makeTempDir(prefix: "Curio020")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(storageRootURL: tmpRoot, secretStore: InMemorySecretStore())
        defer { store.close() }

        var col = try store.createBlankCollection(name: "Receipts", isLocked: false, scheduleSync: false)
        let imgField = try store.shortcutsUpsertField(in: col.id, name: "Scan", kind: .image)
        let doc = try store.createDocumentWithNamedFields(in: col.id, primaryTitle: "Receipt 1", namedFields: [:])

        let firstPNG = try Self.makePNGData(seed: 12)
        try store.attachImageData(firstPNG, filename: "first.png", to: doc.id, fieldID: imgField.id, scheduleSync: false)
        let firstRef: MediaReference = try {
            guard case .media(let ref) = store.documentsByID[doc.id]?.values[imgField.id] else {
                throw CurioSecurityError.invalidImagePayload
            }
            return ref
        }()
        let orphanedPlainOriginalURL = try store.mediaVault.originalURL(for: firstRef)
        #expect(FileManager.default.fileExists(atPath: orphanedPlainOriginalURL.path) == true)

        // Replace with a different image and then transition the collection to locked
        let secondPNG = try Self.makePNGData(seed: 77)
        try store.attachImageData(secondPNG, filename: "second.png", to: doc.id, fieldID: imgField.id, scheduleSync: false)

        col = try #require(store.collections.first(where: { $0.id == col.id }))
        col.isLocked = true
        try store.updateCollection(col, scheduleSync: false)

        do {
            #expect(FileManager.default.fileExists(atPath: orphanedPlainOriginalURL.path) == false)
        }
    }

    @Test("CURIO-021: Exporting and restoring sub-collections or partial plaintext archives with locked parents must not fail SQLite FOREIGN KEY constraints")
    @MainActor
    func curio021_exportAndRestoreSubCollectionsOrPartialPlaintextArchiveViolatesForeignKeyOrdering() throws {
        let srcRoot = Self.makeTempDir(prefix: "Curio021Src")
        let dstEncryptedRoot = Self.makeTempDir(prefix: "Curio021DstEnc")
        let dstPlainRoot = Self.makeTempDir(prefix: "Curio021DstPlain")
        defer {
            try? FileManager.default.removeItem(at: srcRoot)
            try? FileManager.default.removeItem(at: dstEncryptedRoot)
            try? FileManager.default.removeItem(at: dstPlainRoot)
        }

        let store = try CurioVaultSessionStore(
            storageRootURL: srcRoot,
            secretStore: InMemorySecretStore(),
            sortCollectionsByOrder: true
        )
        defer { store.close() }

        var personal = try store.createBlankCollection(name: "Personal", scheduleSync: false)
        personal.sortOrder = 0
        try store.updateCollection(personal, scheduleSync: false)

        var work = try store.createBlankCollection(name: "Work", isLocked: true, scheduleSync: false)
        work.sortOrder = 1
        try store.updateCollection(work, scheduleSync: false)

        // 0-based sibling sortOrder = 0 places child "Clients" BEFORE parent "Work" (sortOrder = 1) when sorted globally
        var clients = try store.createBlankCollection(name: "Clients", parentID: work.id, isLocked: false, scheduleSync: false)
        clients.sortOrder = 0
        try store.updateCollection(clients, scheduleSync: false)
        try store.reloadFromDatabase()

        let fullSnapshot = try store.makeEncryptedArchiveSnapshot()
        let plaintextData = try store.exportPlaintextArchiveData()
        let plaintextArchive = try CSVAndJSONCodec.decodeWorkspaceArchive(plaintextData)

        let destEnc = try CurioVaultSessionStore(storageRootURL: dstEncryptedRoot, secretStore: InMemorySecretStore())
        defer { destEnc.close() }

        let destPlain = try CurioVaultSessionStore(storageRootURL: dstPlainRoot, secretStore: InMemorySecretStore())
        defer { destPlain.close() }

        do {
            _ = try destEnc.bulkImportArchive(fullSnapshot, scheduleSync: false)
            #expect(destEnc.collections.count == 3)

            _ = try destPlain.bulkImportArchive(plaintextArchive, scheduleSync: false)
            #expect(destPlain.collections.contains(where: { $0.id == clients.id }))
        }
    }

    @Test("CURIO-034: Shortcuts typed extractors and formatted summary helpers return empty on pre-unlock DocumentRecord shells after biometric auth succeeds")
    @MainActor
    func curio034_preUnlockShellDocumentExportHelpersReturnEmptyAfterBiometricAuth() async throws {
        let tmpRoot = Self.makeTempDir(prefix: "Curio034")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let suiteName = "com.curiodb.tests.curio034.\(UUID().uuidString)"
        let isolatedDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }
        let isolatedPolicy = CurioPrivacyPolicy(defaults: isolatedDefaults)
        isolatedPolicy.allowAppleShortcutsAccess = true

        let delegate = MockBiometricHostDelegate(biometricResult: true)
        let store = try CurioVaultSessionStore(
            storageRootURL: tmpRoot,
            secretStore: InMemorySecretStore(),
            hostDelegate: delegate
        )
        defer { store.close() }

        let lockedCol = try store.createBlankCollection(
            name: "Invoices",
            isLocked: true,
            shortcutsPolicy: .requireBiometrics,
            scheduleSync: false
        )
        _ = try store.shortcutsUpsertField(in: lockedCol.id, name: "Amount", kind: .decimal)
        let created = try store.createDocumentWithNamedFields(
            in: lockedCol.id,
            primaryTitle: "Consulting Retainer",
            namedFields: ["Amount": "49.99"]
        )

        _ = store.lockAllProtectedCollections()

        // Pre-auth lookup returns value-type shell DocumentRecord with values == [:]
        let preAuthDoc = try #require(store.shortcutsFindDocument(matching: created.shortID, in: lockedCol.id))
        let currentCol = try #require(store.shortcutsCollection(id: lockedCol.id))
        #expect(preAuthDoc.values.isEmpty == true)

        try await store.authorizeShortcutsAccess(
            to: currentCol,
            actionName: "Get Decimal Value",
            policy: isolatedPolicy
        )
        #expect(store.isCollectionUnlocked(currentCol) == true)

        do {
            let extractedAmount = try store.shortcutsExtractDouble(fieldNamed: "Amount", on: preAuthDoc)
            #expect(extractedAmount == 49.99)
            let summary = store.shortcutsFormattedDocumentSummary(for: preAuthDoc)
            #expect(summary.contains("49.99"))
        }
    }

    @Test("CURIO-035: shortcutsUpsertField and shortcutsDeleteField must block .secret and .group([.secret]) type downgrade and deletion")
    @MainActor
    func curio035_shortcutsUpsertAndDeleteFieldAllowSecretSchemaDowngradeAndDeletion() throws {
        let tmpRoot = Self.makeTempDir(prefix: "Curio035")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(storageRootURL: tmpRoot, secretStore: InMemorySecretStore())
        defer { store.close() }

        let col = try store.createBlankCollection(name: "Smart Home", scheduleSync: false)
        let pinField = try store.shortcutsUpsertField(in: col.id, name: "Matter Pairing Code", kind: .secret)
        _ = try store.createDocumentWithNamedFields(
            in: col.id,
            primaryTitle: "Thread Border Router",
            namedFields: ["Matter Pairing Code": "3497-011-2332"],
            allowSecretFields: true
        )

        do {
            #expect(throws: CurioShortcutsActionError.fieldIsEncryptedSecret("Matter Pairing Code")) {
                _ = try store.shortcutsUpsertField(in: col.id, name: "Matter Pairing Code", kind: .text)
            }
            #expect(throws: CurioShortcutsActionError.fieldIsEncryptedSecret("Matter Pairing Code")) {
                try store.shortcutsDeleteField(id: pinField.id, in: col.id)
            }
        }
    }

    @Test("CURIO-036: Cross-collection formula spreadsheet exports and linked document extraction must enforce target disabled and requireBiometrics policies")
    @MainActor
    func curio036_crossCollectionFormulaAndLinkSpreadsheetExportBypassesTargetShortcutsPolicy() throws {
        let tmpRoot = Self.makeTempDir(prefix: "Curio036")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(storageRootURL: tmpRoot, secretStore: InMemorySecretStore())
        defer { store.close() }

        // Collection B is explicitly hidden from Shortcuts (.disabled)
        let disabledCompCol = try store.createBlankCollection(
            name: "Compensation",
            shortcutsPolicy: .disabled,
            scheduleSync: false
        )
        _ = try store.shortcutsUpsertField(in: disabledCompCol.id, name: "Salary", kind: .integer)
        let compDoc = try store.createDocumentWithNamedFields(
            in: disabledCompCol.id,
            primaryTitle: "Band L7",
            namedFields: ["Salary": "275000"]
        )

        // Collection C requires biometric auth (.requireBiometrics)
        let bioCol = try store.createBlankCollection(
            name: "Reviews",
            shortcutsPolicy: .requireBiometrics,
            scheduleSync: false
        )
        let bioDoc = try store.createDocumentWithNamedFields(
            in: bioCol.id,
            primaryTitle: "Confidential Performance Review",
            namedFields: [:]
        )

        // Collection A is .allowed and links to both Collection B and Collection C
        let directoryCol = try store.createBlankCollection(
            name: "Directory",
            shortcutsPolicy: .allowed,
            scheduleSync: false
        )
        _ = try store.shortcutsUpsertField(
            in: directoryCol.id,
            name: "CompLink",
            kind: .documentReference,
            targetCollectionID: disabledCompCol.id,
            createReciprocalInverse: false
        )
        _ = try store.shortcutsUpsertField(
            in: directoryCol.id,
            name: "LeakedSalary",
            kind: .formula,
            formulaExpression: "{CompLink.Salary}"
        )
        _ = try store.shortcutsUpsertField(
            in: directoryCol.id,
            name: "ReviewLink",
            kind: .documentReference,
            targetCollectionID: bioCol.id,
            createReciprocalInverse: false
        )

        let dirDoc = try store.createDocumentWithNamedFields(
            in: directoryCol.id,
            primaryTitle: "Alex Rivera",
            namedFields: [
                "CompLink": compDoc.shortID,
                "ReviewLink": bioDoc.shortID
            ]
        )

        let exportedSheet = try store.shortcutsExportSpreadsheet(collectionID: directoryCol.id, format: .csvUTF8)
        let extractedBioDocs = try store.shortcutsExtractLinkedDocuments(fieldNamed: "ReviewLink", on: dirDoc)

        do {
            #expect(!exportedSheet.content.contains("275000"))
            #expect(extractedBioDocs.isEmpty)
        }
    }

    @Test("CURIO-045: Exporting a table and upserting unchanged rows must preserve .address GPS coordinates, place labels, and mapDisplayOverride")
    func curio045_spreadsheetExportUpsertRoundTripWipesUnchangedAddressMetadata() throws {
        let col = CollectionSchema(name: "Landmarks")
        let titleField = FieldDefinition(
            collectionID: col.id,
            name: "Title",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let addressField = FieldDefinition(
            collectionID: col.id,
            name: "Location",
            kind: .address,
            sortOrder: 1
        )
        let originalAddress = AddressFieldValue(
            address: "1 Ferry Building, San Francisco, CA",
            label: "Ferry Building",
            latitude: 37.7955,
            longitude: -122.3937,
            mapDisplayOverride: .large
        )
        let doc = DocumentRecord(
            collectionID: col.id,
            values: [
                titleField.id: .text("Weekend Market"),
                addressField.id: .address(originalAddress)
            ]
        )
        let fields = [titleField, addressField]
        let ctx = FormulaEvaluationContext(
            fieldsByCollection: [col.id: fields],
            documentsByID: [doc.id: doc]
        )

        let exportedCSV = SpreadsheetBridgeCodec.exportTable(
            collection: col,
            fields: fields,
            documents: [doc],
            context: ctx,
            format: .csvUTF8,
            includeShortID: true,
            neutralizeFormulas: true
        )

        let plan = try SpreadsheetBridgeCodec.planSpreadsheetUpsert(
            data: Data(exportedCSV.utf8),
            into: col,
            existingFields: fields,
            existingDocuments: [doc],
            context: ctx,
            addNewColumns: false
        )
        let updatedDoc = try #require(plan.updatedDocuments.first)
        let roundTrippedAddress = AddressFieldValue.from(updatedDoc.values[addressField.id])

        do {
            #expect(roundTrippedAddress.label == "Ferry Building")
            #expect(roundTrippedAddress.address == "1 Ferry Building, San Francisco, CA")
            #expect(roundTrippedAddress.latitude == 37.7955)
            #expect(roundTrippedAddress.longitude == -122.3937)
            #expect(roundTrippedAddress.mapDisplayOverride == .large)
        }
    }

    @Test("CURIO-046: CSV export must neutralize +inf/-nan/+0x/fullwidth/CRLF formula triggers and strip '= / '@ escape prefixes on round-trip")
    func curio046_csvExportFormulaInjectionNeutralizationBypassesAndEscapePrefixRoundTripCorruption() throws {
        // 1. Direct export formula-injection neutralization bypasses
        let bypassPayloads = ["+inf", "-nan", "+0x1p4", "＋1+1", "\r\n=1+1"]

        // 2. Round-trip of neutralized '= cell, '@ header, and '@ link target
        let authorsCol = CollectionSchema(name: "Authors")
        let handleField = FieldDefinition(
            collectionID: authorsCol.id,
            name: "Handle",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let aliceDoc = DocumentRecord(
            collectionID: authorsCol.id,
            values: [handleField.id: .text("@alice")]
        )

        let notesCol = CollectionSchema(name: "Notes")
        let titleField = FieldDefinition(
            collectionID: notesCol.id,
            name: "Title",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let authorRefField = FieldDefinition(
            collectionID: notesCol.id,
            name: "@Author",
            kind: .documentReference,
            sortOrder: 1,
            configuration: FieldConfiguration(targetCollectionID: authorsCol.id)
        )
        let snippetField = FieldDefinition(
            collectionID: notesCol.id,
            name: "Snippet",
            kind: .text,
            sortOrder: 2
        )
        let noteDoc = DocumentRecord(
            collectionID: notesCol.id,
            values: [
                titleField.id: .text("Sheet Formula Note"),
                authorRefField.id: .documentRef(aliceDoc.id),
                snippetField.id: .text("=SUM(A1:A3)")
            ]
        )

        let notesFields = [titleField, authorRefField, snippetField]
        let ctx = FormulaEvaluationContext(
            fieldsByCollection: [
                authorsCol.id: [handleField],
                notesCol.id: notesFields
            ],
            documentsByID: [
                aliceDoc.id: aliceDoc,
                noteDoc.id: noteDoc
            ]
        )

        let exportedCSV = SpreadsheetBridgeCodec.exportTable(
            collection: notesCol,
            fields: notesFields,
            documents: [noteDoc],
            context: ctx,
            format: .csvUTF8,
            includeShortID: true,
            neutralizeFormulas: true
        )
        let plan = try SpreadsheetBridgeCodec.planSpreadsheetUpsert(
            data: Data(exportedCSV.utf8),
            into: notesCol,
            existingFields: notesFields,
            existingDocuments: [noteDoc],
            context: ctx,
            addNewColumns: true
        )
        let updatedNote = try #require(plan.updatedDocuments.first)

        do {
            for payload in bypassPayloads {
                #expect(CSVAndJSONCodec.neutralizeFormulaInjection(payload).hasPrefix("'"))
            }
            #expect(plan.createdFields.isEmpty)
            #expect(updatedNote.values[snippetField.id] == .text("=SUM(A1:A3)"))
            #expect(updatedNote.values[authorRefField.id] == .documentRef(aliceDoc.id))
        }
    }

    @Test("CURIO-047: CSV and table exports must serialize .decimal and .currency values without 4-decimal truncation")
    func curio047_csvAndTableExportTruncateHighPrecisionDecimals() throws {
        let col = CollectionSchema(name: "Micro Measurements")
        let titleField = FieldDefinition(
            collectionID: col.id,
            name: "Sample",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let readingField = FieldDefinition(
            collectionID: col.id,
            name: "Reading",
            kind: .decimal,
            sortOrder: 1
        )
        let unitPriceField = FieldDefinition(
            collectionID: col.id,
            name: "Unit Price",
            kind: .currency,
            sortOrder: 2,
            configuration: FieldConfiguration(currencyCode: "EUR")
        )

        let exactRate = try #require(Decimal(string: "0.000085", locale: Locale(identifier: "en_US_POSIX")))
        let doc = DocumentRecord(
            collectionID: col.id,
            values: [
                titleField.id: .text(" calibration-a "),
                readingField.id: .decimal(0.000045),
                unitPriceField.id: .currency(exactRate)
            ]
        )
        let fields = [titleField, readingField, unitPriceField]
        let ctx = FormulaEvaluationContext(
            fieldsByCollection: [col.id: fields],
            documentsByID: [doc.id: doc]
        )

        let rawCSV = CSVAndJSONCodec.exportCSV(
            collection: col,
            fields: fields,
            documents: [doc],
            context: ctx
        )
        let tableCSV = SpreadsheetBridgeCodec.exportTable(
            collection: col,
            fields: fields,
            documents: [doc],
            context: ctx,
            format: .csvUTF8
        )

        do {
            #expect(rawCSV.contains("0.000045"))
            #expect(rawCSV.contains("0.000085"))
            #expect(tableCSV.contains("0.000045"))
            #expect(tableCSV.contains("0.000085"))
        }
    }

    @Test("CURIO-049: Exporting and round-tripping .documents multi-links must preserve targets whose titles contain commas")
    func curio049_multiDocumentRelationshipExportRoundTripSplitsCommaTitlesAndDeletesLinks() throws {
        let placesCol = CollectionSchema(name: "Places")
        let placeNameField = FieldDefinition(
            collectionID: placesCol.id,
            name: "City",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let parisDoc = DocumentRecord(
            collectionID: placesCol.id,
            values: [placeNameField.id: .text("Paris, France")]
        )

        let tripsCol = CollectionSchema(name: "Trips")
        let tripTitleField = FieldDefinition(
            collectionID: tripsCol.id,
            name: "Trip",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let destinationsField = FieldDefinition(
            collectionID: tripsCol.id,
            name: "Destinations",
            kind: .documents,
            sortOrder: 1,
            configuration: FieldConfiguration(targetCollectionID: placesCol.id)
        )
        let tripDoc = DocumentRecord(
            collectionID: tripsCol.id,
            values: [
                tripTitleField.id: .text("Spring Itinerary"),
                destinationsField.id: .documentRefs([parisDoc.id])
            ]
        )

        let tripFields = [tripTitleField, destinationsField]
        let ctx = FormulaEvaluationContext(
            fieldsByCollection: [
                placesCol.id: [placeNameField],
                tripsCol.id: tripFields
            ],
            documentsByID: [
                parisDoc.id: parisDoc,
                tripDoc.id: tripDoc
            ]
        )

        let exportedCSV = SpreadsheetBridgeCodec.exportTable(
            collection: tripsCol,
            fields: tripFields,
            documents: [tripDoc],
            context: ctx,
            format: .csvUTF8
        )
        let plan = try SpreadsheetBridgeCodec.planSpreadsheetUpsert(
            data: Data(exportedCSV.utf8),
            into: tripsCol,
            existingFields: tripFields,
            existingDocuments: [tripDoc],
            context: ctx,
            addNewColumns: false
        )
        let updatedTrip = try #require(plan.updatedDocuments.first)

        do {
            #expect(updatedTrip.values[destinationsField.id] == .documentRefs([parisDoc.id]))
        }
    }

    @Test("CURIO-051: Parsing 2-digit year spreadsheet dates and exporting to CSV must emit 2026-05-01 instead of 0026-05-01")
    func curio051_twoDigitYearDateParseAndCSVExportProducesYear0026AD() {
        let col = CollectionSchema(name: "Milestones")
        let titleField = FieldDefinition(
            collectionID: col.id,
            name: "Name",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let dueField = FieldDefinition(
            collectionID: col.id,
            name: "Due Date",
            kind: .date,
            sortOrder: 1
        )
        let parsedDateValue = FieldValue.parseCSVCell("5/1/26", as: .date)
        let doc = DocumentRecord(
            collectionID: col.id,
            values: [
                titleField.id: .text("Launch"),
                dueField.id: parsedDateValue
            ]
        )
        let fields = [titleField, dueField]
        let ctx = FormulaEvaluationContext(
            fieldsByCollection: [col.id: fields],
            documentsByID: [doc.id: doc]
        )

        let exportedCSV = CSVAndJSONCodec.exportCSV(
            collection: col,
            fields: fields,
            documents: [doc],
            context: ctx
        )

        do {
            #expect(exportedCSV.contains("2026-05-01"))
        }
    }

    @Test("CURIO-052: Exported encodeJSONRecordsData single-document array envelopes, nested address JSON objects, and 'Key: URL?a=b' lines must round-trip without corruption")
    @MainActor
    func curio052_exportedDocumentJSONArrayEnvelopeAndNestedAddressObjectsFailDictionaryRoundTrip() throws {
        let tmpRoot = Self.makeTempDir(prefix: "Curio052")
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = try CurioVaultSessionStore(storageRootURL: tmpRoot, secretStore: InMemorySecretStore())
        defer { store.close() }

        let col = try store.createBlankCollection(name: "Offices", scheduleSync: false)
        let addrField = try store.shortcutsUpsertField(in: col.id, name: "HQ", kind: .address)
        let titleField = try #require(store.fields(for: col.id).first(where: { $0.isPrimaryTitle }))

        let sourceDoc = try store.upsertDocument(
            DocumentRecord(
                collectionID: col.id,
                values: [
                    titleField.id: .text("Cupertino Campus"),
                    addrField.id: .address(
                        AddressFieldValue(
                            address: "1 Infinite Loop",
                            label: "Main Ring",
                            latitude: 37.3318,
                            longitude: -122.0312
                        )
                    )
                ]
            ),
            editedFieldIDs: [titleField.id, addrField.id],
            scheduleSync: false
        )
        let targetDoc = try store.createDocumentWithNamedFields(
            in: col.id,
            primaryTitle: "Cloned Office",
            namedFields: [:]
        )

        let colFields = store.fields(for: col.id)
        let exportedRecordJSON = SpreadsheetBridgeCodec.encodeJSONRecordsData(
            collection: col,
            fields: colFields,
            documents: [sourceDoc],
            context: store.formulaContext
        )

        // Also extract the inner "fields" dictionary containing the nested HQ JSON object
        let rawTopObj = try JSONSerialization.jsonObject(with: exportedRecordJSON)
        guard let topArray = rawTopObj as? [[String: Any]],
              let innerFieldsDict = topArray.first?["fields"] as? [String: Any],
              let hqObj = innerFieldsDict["HQ"] else {
            Issue.record("Expected exported record JSON array with nested HQ object")
            return
        }
        let innerFieldsData = try JSONSerialization.data(withJSONObject: ["HQ": hqObj])
        let updatedViaFieldsObj = try store.shortcutsUpdateDocumentWithDictionaryJSON(
            docID: targetDoc.id,
            jsonData: innerFieldsData
        )
        let parsedAddr = AddressFieldValue.from(updatedViaFieldsObj.values[addrField.id])

        let kvParsed = SpreadsheetBridgeCodec.parseKeyValueAssignments("Website: https://video.example.com/watch?v=abc123")

        do {
            #expect(kvParsed["Website"] == "https://video.example.com/watch?v=abc123")
            #expect(!parsedAddr.address.contains("address ="))
            #expect(parsedAddr.latitude == 37.3318)
            let updatedFromExportEnvelope = try store.shortcutsUpdateDocumentWithDictionaryJSON(
                docID: targetDoc.id,
                jsonData: exportedRecordJSON
            )
            #expect(AddressFieldValue.from(updatedFromExportEnvelope.values[addrField.id]).latitude == 37.3318)
        }
    }
}
