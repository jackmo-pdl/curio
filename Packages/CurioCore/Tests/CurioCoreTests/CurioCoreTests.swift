import AppKit
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import CurioCore

@Suite("CurioCore Database, Relational Graph, Formulas & Security Suite")
struct CurioCoreTests {

    @Test("Showcase workspace persists cross-doc links, inverse backlinks, rollups, formulas & FTS5")
    func showcaseGraphAndFormulas() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let dbURL = tempDir.appendingPathComponent("curio.sqlite")
        let db = try CurioDatabase(databaseURL: dbURL)

        let archive = BuiltInTemplates.makeStarterShowcaseWorkspace()
        for col in archive.collections { try db.upsertCollection(col) }
        for field in archive.fields { try db.upsertField(field) }
        for view in archive.savedViews { try db.upsertSavedView(view) }

        let fieldsByCol = Dictionary(grouping: archive.fields, by: \.collectionID)
        let colsByID = Dictionary(uniqueKeysWithValues: archive.collections.map { ($0.id, $0) })
        // Insert targets (Authors) first, then Books & Gear (mirrors starter order)
        for doc in archive.documents {
            try db.upsertDocument(
                doc,
                collectionFields: fieldsByCol[doc.collectionID] ?? [],
                collectionIsLocked: colsByID[doc.collectionID]?.isLocked ?? false
            )
        }

        let loadedCollections = try db.fetchAllCollections()
        #expect(loadedCollections.count == 3)
        let authorsCol = try #require(loadedCollections.first(where: { $0.name == "Authors" }))
        let booksCol = try #require(loadedCollections.first(where: { $0.name == "Personal Library" }))
        // Sub-collection hierarchy check
        #expect(authorsCol.parentID == booksCol.id)

        let loadedFields = try db.fetchAllFields()
        let (loadedDocs, inverseIndex) = try db.fetchAllDocuments()
        #expect(loadedDocs.count == archive.documents.count)

        let context = FormulaEvaluationContext(
            fieldsByCollection: Dictionary(grouping: loadedFields, by: \.collectionID),
            documentsByID: Dictionary(uniqueKeysWithValues: loadedDocs.map { ($0.id, $0) }),
            inverseLinksIndex: inverseIndex
        )

        // Verify REF({Author}, "Country") formula on "Invisible Cities" -> "Italy"
        let bookFields = loadedFields.filter { $0.collectionID == booksCol.id }
        let invisibleCities = try #require(loadedDocs.first { $0.primaryTitle(fields: bookFields) == "Invisible Cities" })
        let authorCountryField = try #require(bookFields.first { $0.name == "Author Country" })
        let resolvedCountry = FormulaAndSummaryEngine.evaluateField(authorCountryField, for: invisibleCities, in: context)
        #expect(resolvedCountry == .text("Italy"))

        // Verify Inverse Relationship & Rollup Summary on "Ursula K. Le Guin" (304 + 387 = 691 pages)
        let authorFields = loadedFields.filter { $0.collectionID == authorsCol.id }
        let leGuin = try #require(loadedDocs.first { $0.primaryTitle(fields: authorFields) == "Ursula K. Le Guin" })
        let backlinkField = try #require(authorFields.first { $0.kind == .inverseRelationship })
        let linkedBooks = FormulaAndSummaryEngine.resolveLinkedDocuments(for: backlinkField, on: leGuin, in: context)
        #expect(linkedBooks.count == 2)

        let totalPagesRollup = try #require(authorFields.first { $0.name == "Total Pages Owned" })
        let rollupVal = FormulaAndSummaryEngine.evaluateField(totalPagesRollup, for: leGuin, in: context)
        #expect(rollupVal.numericValue == 691.0)

        // Verify Gear Formula: 2 * 999.00 = 1998.00
        let gearCol = try #require(loadedCollections.first { $0.name == "Studio & Gear" })
        let gearFields = loadedFields.filter { $0.collectionID == gearCol.id }
        let monitors = try #require(loadedDocs.first { $0.primaryTitle(fields: gearFields).contains("Neumann") })
        let lineTotalField = try #require(gearFields.first { $0.name == "Line Total" })
        let subtotal = FormulaAndSummaryEngine.evaluateField(lineTotalField, for: monitors, in: context)
        #expect(subtotal.numericValue == 1998.0)

        // Verify FTS5 prefix search finds "Disposs" -> The Dispossessed
        let ftsHits = try db.searchDocumentIDsFTS(query: "Disposs")
        #expect(ftsHits.count == 1)

        // Verify locking collection purges FTS5 entries so locked titles never leak!
        var lockedBooks = booksCol
        lockedBooks.isLocked = true
        try db.upsertCollection(lockedBooks)
        let ftsAfterLock = try db.searchDocumentIDsFTS(query: "Disposs")
        #expect(ftsAfterLock.isEmpty)
    }

    @Test("Formula cycle guard prevents infinite recursion")
    func formulaCycleDetection() {
        let colID = UUID()
        let fA = FieldDefinition(
            collectionID: colID,
            name: "Alpha",
            kind: .formula,
            configuration: FieldConfiguration(formulaExpression: "{Beta} + 1")
        )
        let fB = FieldDefinition(
            collectionID: colID,
            name: "Beta",
            kind: .formula,
            configuration: FieldConfiguration(formulaExpression: "{Alpha} + 1")
        )
        let doc = DocumentRecord(collectionID: colID)
        let ctx = FormulaEvaluationContext(
            fieldsByCollection: [colID: [fA, fB]],
            documentsByID: [doc.id: doc]
        )
        let result = FormulaAndSummaryEngine.evaluateField(fA, for: doc, in: ctx)
        // Must terminate cleanly without stack overflow
        #expect(!result.stringValue.isEmpty)
    }

    @Test("AES-256-GCM SecretFieldCipher round-trips and blocks cross-field AAD replay")
    func secretCipherRoundTripAndTamperCheck() throws {
        let memStore = InMemorySecretStore()
        let cipher = SecretFieldCipher(store: memStore)
        let colID = UUID()
        let fieldA = UUID()
        let fieldB = UUID()

        let envelope = try cipher.encrypt(
            plaintext: "CURIO-PRO-SECRET-9941",
            collectionID: colID,
            fieldID: fieldA
        )
        #expect(!envelope.combinedCiphertextBase64.contains("CURIO-PRO"))

        let decrypted = try cipher.decrypt(envelope: envelope, collectionID: colID, fieldID: fieldA)
        #expect(decrypted == "CURIO-PRO-SECRET-9941")

        // Attempting to replay ciphertext into fieldB must fail GCM tag verification!
        #expect(throws: CurioSecurityError.decryptionFailed) {
            _ = try cipher.decrypt(envelope: envelope, collectionID: colID, fieldID: fieldB)
        }
    }

    @Test("NetworkBoundaryGuard blocks non-HTTPS, metadata, loopback, and RFC1918 SSRF targets")
    func ssrfBoundaryValidation() throws {
        let blockedURLs = [
            "http://openlibrary.org/search.json",
            "https://localhost/admin",
            "https://127.0.0.1:8080/api",
            "https://169.254.169.254/latest/meta-data/",
            "https://10.0.0.12/internal",
            "https://172.16.5.4/secret",
            "https://192.168.1.1/router",
            "https://[::1]/loopback",
            "https://[::ffff:127.0.0.1]/mapped",
            "https://[fe80::1]/linklocal",
            "https://[fd00::1]/ula",
            "https://user:pass@openlibrary.org/search.json"
        ]

        for raw in blockedURLs {
            let url = try #require(URL(string: raw))
            #expect(throws: CurioSecurityError.self) {
                try NetworkBoundaryGuard.validateOutgoingHTTPSURL(url, resolveDNS: false)
            }
        }

        let safeURL = try #require(URL(string: "https://openlibrary.org/search.json?q=dune"))
        try NetworkBoundaryGuard.validateOutgoingHTTPSURL(safeURL, resolveDNS: false)
    }

    @Test("CSV codec neutralizes spreadsheet formula injection, preserves numbers, and strips secret fields")
    func csvFormulaNeutralizationAndRoundTrip() throws {
        #expect(CSVAndJSONCodec.neutralizeFormulaInjection("=CMD|'/C calc'!A0") == "'=CMD|'/C calc'!A0")
        #expect(CSVAndJSONCodec.neutralizeFormulaInjection("@SUM(A1:A5)") == "'@SUM(A1:A5)")
        #expect(CSVAndJSONCodec.neutralizeFormulaInjection("+IMPORTXML()") == "'+IMPORTXML()")
        #expect(CSVAndJSONCodec.neutralizeFormulaInjection("-49.95") == "-49.95")

        let col = CollectionSchema(name: "Test Export")
        let titleF = FieldDefinition(collectionID: col.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let secretF = FieldDefinition(collectionID: col.id, name: "API Secret", kind: .secret, sortOrder: 1)
        let doc = DocumentRecord(
            collectionID: col.id,
            values: [
                titleF.id: .text("=HYPERLINK(\"https://evil.test\")"),
                secretF.id: .secret(EncryptedSecretEnvelope(combinedCiphertextBase64: "YWJj"))
            ]
        )
        let ctx = FormulaEvaluationContext(fieldsByCollection: [col.id: [titleF, secretF]], documentsByID: [doc.id: doc])
        let csv = CSVAndJSONCodec.exportCSV(collection: col, fields: [titleF, secretF], documents: [doc], context: ctx)

        #expect(!csv.contains("API Secret"))
        #expect(csv.contains("'=HYPERLINK"))
    }

    @Test("MediaVault deduplicates images by SHA-256 and blocks path traversal")
    func mediaVaultDeduplicationAndPathTraversal() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-vault-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let vault = try MediaVault(rootDirectory: tempDir)

        // Generate a tiny valid 32x32 PNG in memory
        let image = NSImage(size: NSSize(width: 32, height: 32), flipped: false) { rect in
            NSColor.systemOrange.setFill()
            rect.fill()
            return true
        }
        let tiff = try #require(image.tiffRepresentation)
        let rep = try #require(NSBitmapImageRep(data: tiff))
        let pngData = try #require(rep.representation(using: .png, properties: [:]))

        let ref1 = try vault.ingestImageData(pngData, originalFilename: "cover1.png")
        let ref2 = try vault.ingestImageData(pngData, originalFilename: "duplicate.png")
        #expect(ref1.sha256 == ref2.sha256)
        #expect(ref1.width > 0)

        let thumbURL = try vault.thumbnailURL(for: ref1)
        #expect(FileManager.default.fileExists(atPath: thumbURL.path))

        // Path traversal must be rejected before touching filesystem!
        #expect(throws: CurioSecurityError.self) {
            _ = try vault.verifiedVaultChildURL(parent: vault.originalsDirectory, filename: "../../etc/passwd")
        }
    }

    @Test("SpreadsheetBridgeCodec supports TSV/Excel-BOM/Markdown/JSON export and idempotent Short ID + Title upsert")
    func spreadsheetBridgeRoundTripAndUpsert() throws {
        let col = CollectionSchema(name: "Subscriptions")
        let serviceF = FieldDefinition(collectionID: col.id, name: "Service", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let amountF = FieldDefinition(collectionID: col.id, name: "Amount", kind: .currency, sortOrder: 1)
        let doc1 = DocumentRecord(
            shortID: "NETFLX",
            collectionID: col.id,
            values: [serviceF.id: .text("Netflix"), amountF.id: .decimal(10.0)]
        )
        let ctx = FormulaEvaluationContext(
            fieldsByCollection: [col.id: [serviceF, amountF]],
            documentsByID: [doc1.id: doc1]
        )

        let tsv = SpreadsheetBridgeCodec.exportTable(
            collection: col,
            fields: [serviceF, amountF],
            documents: [doc1],
            context: ctx,
            format: .tsv
        )
        #expect(tsv.contains("Short ID\tService\tAmount"))
        #expect(tsv.contains("NETFLX\tNetflix\t10.0"))

        let md = SpreadsheetBridgeCodec.exportTable(
            collection: col,
            fields: [serviceF, amountF],
            documents: [doc1],
            context: ctx,
            format: .markdownTable
        )
        #expect(md.contains("| Short ID | Service | Amount |"))

        // Simulate editing inside Apple Numbers / Excel (renamed Netflix -> Netflix Standard via Short ID, added iCloud+, and added a new 'Billing' column)
        let editedTSV = """
        Short ID\tService\tAmount\tBilling
        NETFLX\tNetflix Standard\t15.49\tMonthly
        \tiCloud+\t2.99\tMonthly
        """
        let plan = try SpreadsheetBridgeCodec.planSpreadsheetUpsert(
            data: Data(editedTSV.utf8),
            into: col,
            existingFields: [serviceF, amountF],
            existingDocuments: [doc1],
            context: ctx,
            addNewColumns: true
        )
        #expect(plan.updatedDocuments.count == 1)
        #expect(plan.insertedDocuments.count == 1)
        #expect(plan.createdFields.count == 1)
        #expect(plan.createdFields.first?.name == "Billing")
        #expect(plan.updatedDocuments.first?.id == doc1.id)
        #expect(plan.updatedDocuments.first?.values[serviceF.id] == .text("Netflix Standard"))
        #expect(plan.updatedDocuments.first?.values[amountF.id] == .decimal(15.49))
    }

    @Test("Advanced Fields: Dot-notation {Link.Field}, Set INCLUDES/COUNT_ITEMS, LINK_MIN/MAX, Summary Rollup & Syntax Validation")
    func advancedRelationalSetAndFormulaEngine() throws {
        let authorsCol = CollectionSchema(name: "Authors")
        let booksCol = CollectionSchema(name: "Books")

        let authorNameF = FieldDefinition(collectionID: authorsCol.id, name: "Name", kind: .text, isPrimaryTitle: true)
        let authorCountryF = FieldDefinition(collectionID: authorsCol.id, name: "Country", kind: .text)

        let bookTitleF = FieldDefinition(collectionID: booksCol.id, name: "Title", kind: .text, isPrimaryTitle: true)
        let bookPagesF = FieldDefinition(collectionID: booksCol.id, name: "Pages", kind: .integer)
        let bookGenresF = FieldDefinition(collectionID: booksCol.id, name: "Genres", kind: .multiSelect)
        let bookAuthorRefF = FieldDefinition(
            collectionID: booksCol.id,
            name: "Author",
            kind: .documentReference,
            configuration: FieldConfiguration(targetCollectionID: authorsCol.id)
        )
        let bookDotFormulaF = FieldDefinition(
            collectionID: booksCol.id,
            name: "Origin Badge",
            kind: .formula,
            configuration: FieldConfiguration(
                formulaExpression: "IF(INCLUDES({Genres}, \"Sci-Fi\"), {Author.Country} + \" (\" + COUNT_ITEMS({Genres}) + \")\", \"Other\")"
            )
        )

        let authorBooksRelF = FieldDefinition(
            collectionID: authorsCol.id,
            name: "Written Books",
            kind: .inverseRelationship,
            configuration: FieldConfiguration(
                inverseSourceCollectionID: booksCol.id,
                inverseSourceFieldID: bookAuthorRefF.id
            )
        )
        let authorMaxPagesSummaryF = FieldDefinition(
            collectionID: authorsCol.id,
            name: "Longest Book Pages",
            kind: .summary,
            configuration: FieldConfiguration(
                formulaFormat: "integer",
                rollupLinkFieldID: authorBooksRelF.id,
                rollupTargetFieldName: "Pages",
                rollupFunction: .maximum
            )
        )

        let leGuin = DocumentRecord(
            collectionID: authorsCol.id,
            values: [authorNameF.id: .text("Ursula K. Le Guin"), authorCountryF.id: .text("USA")]
        )
        let dispossessed = DocumentRecord(
            collectionID: booksCol.id,
            values: [
                bookTitleF.id: .text("The Dispossessed"),
                bookPagesF.id: .integer(387),
                bookGenresF.id: .multiSelect(["Sci-Fi", "Political"]),
                bookAuthorRefF.id: .documentRef(leGuin.id)
            ]
        )
        let leftHand = DocumentRecord(
            collectionID: booksCol.id,
            values: [
                bookTitleF.id: .text("The Left Hand of Darkness"),
                bookPagesF.id: .integer(304),
                bookGenresF.id: .multiSelect(["Sci-Fi"]),
                bookAuthorRefF.id: .documentRef(leGuin.id)
            ]
        )

        let fieldsMap: [UUID: [FieldDefinition]] = [
            authorsCol.id: [authorNameF, authorCountryF, authorBooksRelF, authorMaxPagesSummaryF],
            booksCol.id: [bookTitleF, bookPagesF, bookGenresF, bookAuthorRefF, bookDotFormulaF]
        ]
        let ctx = FormulaEvaluationContext(
            fieldsByCollection: fieldsMap,
            documentsByID: [leGuin.id: leGuin, dispossessed.id: dispossessed, leftHand.id: leftHand],
            inverseLinksIndex: [
                .init(targetDocID: leGuin.id, sourceFieldID: bookAuthorRefF.id): [dispossessed.id, leftHand.id]
            ]
        )

        let badgeVal = FormulaAndSummaryEngine.evaluateField(bookDotFormulaF, for: dispossessed, in: ctx)
        #expect(badgeVal.formatted(for: bookDotFormulaF) == "USA (2)")

        let maxPagesVal = FormulaAndSummaryEngine.evaluateField(authorMaxPagesSummaryF, for: leGuin, in: ctx)
        #expect(maxPagesVal.formatted(for: authorMaxPagesSummaryF) == "387")

        // Validation diagnostics
        let okDiag = FormulaAndSummaryEngine.validateExpression(
            "{Author.Country}",
            collectionFields: fieldsMap[booksCol.id]!,
            fieldsByCollection: fieldsMap
        )
        #expect(okDiag == nil)

        let missingDiag = FormulaAndSummaryEngine.validateExpression(
            "{NonExistent} * 2",
            collectionFields: fieldsMap[booksCol.id]!,
            fieldsByCollection: fieldsMap
        )
        #expect(missingDiag?.contains("NonExistent") == true)
    }

    @Test("Locked collections encrypt all values at rest (zero plaintext in SQLite), support RAM-only passphrase & 28-char Decryption Key, and enable PRAGMA secure_delete")
    func zeroKnowledgeLockedCollectionAndRAMOnlyVault() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-zk-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let memSecrets = InMemorySecretStore()
        let vaultManager = CurioVaultKeyManager(store: memSecrets)
        let recoveryKey = try #require(try vaultManager.ensureProvisionedAndReadRecoveryKey())
        #expect(recoveryKey.count == 34) // 7 groups of 4 + 6 hyphens

        let dbURL = tempDir.appendingPathComponent("curio.sqlite")
        let db = try CurioDatabase(databaseURL: dbURL, vaultCipher: vaultManager)
        #expect(db.isSecureDeleteEnabled)

        let lockedCol = CollectionSchema(name: "Vault", isLocked: true)
        let titleF = FieldDefinition(collectionID: lockedCol.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let notesF = FieldDefinition(collectionID: lockedCol.id, name: "Notes", kind: .multilineText, sortOrder: 1)

        try db.upsertCollection(lockedCol)
        try db.upsertField(titleF)
        try db.upsertField(notesF)

        let canaryTitle = "SNOWDEN-PASSPORT-99182"
        let canaryNote = "SEED-PHRASE-ALPHA-BRAVO-7741"
        let doc = DocumentRecord(
            collectionID: lockedCol.id,
            values: [
                titleF.id: .text(canaryTitle),
                notesF.id: .text(canaryNote)
            ]
        )
        try db.upsertDocument(doc, collectionFields: [titleF, notesF], collectionIsLocked: true)
        try db.compactAndWipeFreeSpace()

        // Inspect raw bytes of curio.sqlite on disk: zero plaintext substrings may appear!
        let rawSQLiteBytes = try Data(contentsOf: dbURL)
        #expect(rawSQLiteBytes.range(of: Data(canaryTitle.utf8)) == nil)
        #expect(rawSQLiteBytes.range(of: Data(canaryNote.utf8)) == nil)
        #expect(try db.searchDocumentIDsFTS(query: "SNOWDEN").isEmpty)

        // Enable RAM-Only Passphrase Mode (unwrapped key purged from store)
        try vaultManager.enableRAMOnlyPassphrase("correct-horse-battery-staple", iterations: 10_000)
        #expect(vaultManager.isRAMOnlyPassphraseMode)
        #expect(try memSecrets.readData(account: "curio.vault.recovery_key.v1") == nil)

        // Lock volatile RAM session -> values must NOT hydrate into memory while locked
        vaultManager.lockVolatileSession()
        #expect(!vaultManager.isVaultKeyAvailable)
        let (docsWhileLocked, _) = try db.fetchAllDocuments()
        let lockedRecord = try #require(docsWhileLocked.first(where: { $0.id == doc.id }))
        #expect(lockedRecord.values.isEmpty)

        // Wrong passphrase must fail
        #expect(throws: CurioSecurityError.decryptionFailed) {
            try vaultManager.unlockWithPassphraseOrRecoveryKey("wrong-passphrase")
        }

        // Correct passphrase unwraps DEK in RAM and decrypts records
        try vaultManager.unlockWithPassphraseOrRecoveryKey("correct-horse-battery-staple")
        let (docsAfterPassphrase, _) = try db.fetchAllDocuments()
        let unlockedByPassphrase = try #require(docsAfterPassphrase.first(where: { $0.id == doc.id }))
        #expect(unlockedByPassphrase.values[titleF.id] == .text(canaryTitle))
        #expect(unlockedByPassphrase.values[notesF.id] == .text(canaryNote))

        // Lock again and recover using ONLY the 28-character Apple/Crypto-style Decryption Key!
        vaultManager.lockVolatileSession()
        try vaultManager.unlockWithPassphraseOrRecoveryKey(recoveryKey)
        let (docsAfterRecoveryKey, _) = try db.fetchAllDocuments()
        let unlockedByRecoveryKey = try #require(docsAfterRecoveryKey.first(where: { $0.id == doc.id }))
        #expect(unlockedByRecoveryKey.values[titleF.id] == .text(canaryTitle))
    }

    @Test("MediaVault strips GPS/EXIF metadata on import and encrypts locked-collection images on disk")
    func mediaVaultEXIFStrippingAndOnDiskEncryption() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-media-sec-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let vault = try MediaVault(rootDirectory: tempDir)

        // Build a synthetic JPEG carrying sensitive GPS coordinates & camera TIFF strings
        let image = NSImage(size: NSSize(width: 48, height: 48), flipped: false) { rect in
            NSColor.systemTeal.setFill()
            rect.fill()
            return true
        }
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let jpegWithEXIF = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(jpegWithEXIF, UTType.jpeg.identifier as CFString, 1, nil))
        let dirtyProps: [CFString: Any] = [
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 37.7749,
                kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 122.4194,
                kCGImagePropertyGPSLongitudeRef: "W"
            ],
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFMake: "Apple",
                kCGImagePropertyTIFFModel: "SecretPrototypePhone",
                kCGImagePropertyTIFFSoftware: "CameraSerial-998877"
            ]
        ]
        CGImageDestinationAddImage(dest, cgImage, dirtyProps as CFDictionary)
        #expect(CGImageDestinationFinalize(dest))
        let dirtyData = jpegWithEXIF as Data
        #expect(dirtyData.range(of: Data("SecretPrototypePhone".utf8)) != nil)

        // 1. Ingest with metadata stripping enabled
        let ref = try vault.ingestImageData(dirtyData, originalFilename: "photo.jpg", stripMetadata: true)
        let origURL = try vault.originalURL(for: ref)
        let storedCleanBytes = try Data(contentsOf: origURL)
        #expect(storedCleanBytes.range(of: Data("SecretPrototypePhone".utf8)) == nil)
        #expect(storedCleanBytes.range(of: Data("CameraSerial-998877".utf8)) == nil)

        let cleanSource = try #require(CGImageSourceCreateWithData(storedCleanBytes as CFData, nil))
        let cleanProps = (CGImageSourceCopyPropertiesAtIndex(cleanSource, 0, nil) as? [CFString: Any]) ?? [:]
        #expect(cleanProps[kCGImagePropertyGPSDictionary] == nil)

        // 2. Encrypt media on disk for a locked collection
        let memSecrets = InMemorySecretStore()
        let vaultManager = CurioVaultKeyManager(store: memSecrets)
        let key = try vaultManager.resolveOrCreateActiveKey()
        try vault.encryptMediaOnDisk(ref, using: key)
        #expect(vault.isMediaEncryptedOnDisk(ref))

        // Raw file on disk is now AES-256-GCM ciphertext (cannot be decoded as an image!)
        let encryptedOnDisk = try Data(contentsOf: origURL)
        #expect(encryptedOnDisk.starts(with: MediaVault.encryptedFileMagic))
        #expect(CGImageSourceCreateWithData(encryptedOnDisk as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) } == nil)

        // Without key -> throws .vaultLocked; with key -> decrypts cleanly in memory!
        #expect(throws: CurioSecurityError.vaultLocked) {
            _ = try vault.loadImageData(for: ref, preferOriginal: true, decryptionKey: nil)
        }
        let decryptedBytes = try vault.loadImageData(for: ref, preferOriginal: true, decryptionKey: key)
        let memSource = try #require(CGImageSourceCreateWithData(decryptedBytes as CFData, nil))
        #expect(CGImageSourceCreateImageAtIndex(memSource, 0, nil) != nil)
    }

    @Test("Encrypted .curioarchive backups reject wrong keys/tampering, and Offline Mode is ON by default blocking outbound sockets")
    func encryptedArchiveAndDefaultOfflineLockdown() async throws {
        // 1. Verify fresh PrivacyPolicy defaults Offline Mode ON and blocks outbound sockets immediately
        let suiteName = "curio.test.privacy.\(UUID().uuidString)"
        let isolatedDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let policy = CurioPrivacyPolicy(defaults: isolatedDefaults)
        #expect(policy.isOfflineModeEnabled == true)
        #expect(policy.stripImageMetadataOnImport == true)

        let req = URLRequest(url: try #require(URL(string: "https://openlibrary.org/search.json?q=dune")))
        await #expect(throws: CurioSecurityError.offlineModeActive) {
            _ = try await NetworkBoundaryGuard.secureFetch(request: req, policy: policy)
        }
        #expect(policy.recentOutboundRequests.first?.wasBlocked == true)

        // 2. Verify .curioarchive E2EE round-trip & tamper detection
        let archive = BuiltInTemplates.makeStarterShowcaseWorkspace()
        let encryptedData = try CSVAndJSONCodec.encodeEncryptedWorkspaceArchive(
            archive,
            secret: "K9P4-7W2M-Q8TX-3VF6-R5ND-HJ4C-8YBG",
            iterations: 10_000
        )
        #expect(CSVAndJSONCodec.isEncryptedWorkspaceArchive(encryptedData))
        #expect(encryptedData.range(of: Data("Invisible Cities".utf8)) == nil)

        #expect(throws: CurioSecurityError.invalidBackupArchive) {
            _ = try CSVAndJSONCodec.decodeEncryptedWorkspaceArchive(encryptedData, secret: "wrong-secret")
        }

        // Tamper with ciphertext inside JSON envelope
        var env = try JSONDecoder().decode(CSVAndJSONCodec.EncryptedArchiveEnvelope.self, from: encryptedData)
        var cipherBytes = try #require(Data(base64Encoded: env.combinedCiphertextBase64))
        cipherBytes[cipherBytes.count - 4] ^= 0xFF
        env.combinedCiphertextBase64 = cipherBytes.base64EncodedString()
        let tamperedData = try JSONEncoder().encode(env)
        #expect(throws: CurioSecurityError.invalidBackupArchive) {
            _ = try CSVAndJSONCodec.decodeEncryptedWorkspaceArchive(
                tamperedData,
                secret: "K9P4-7W2M-Q8TX-3VF6-R5ND-HJ4C-8YBG"
            )
        }

        let restored = try CSVAndJSONCodec.decodeEncryptedWorkspaceArchive(
            encryptedData,
            secret: "K9P4-7W2M-Q8TX-3VF6-R5ND-HJ4C-8YBG"
        )
        #expect(restored.collections.count == archive.collections.count)
        #expect(restored.documents.count == archive.documents.count)
    }
}
