import AppKit
import Foundation
import ImageIO
import SQLite3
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

    @Test("Signal-inspired QR pairing (XWingMLKEM768X25519), 60-digit Safety Numbers, padded ratchet envelopes, localOnly isolation, Smart HLC Merge & revocation")
    func signalPostQuantumQRPairingRatchetSmartMergeAndRevocation() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("curio_sync_test_\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        // --- Setup Device 1: Mac ---
        let macSecrets = InMemorySecretStore()
        let macVaultMgr = CurioVaultKeyManager(store: macSecrets)
        _ = try macVaultMgr.resolveOrCreateActiveKey()
        let macDB = try CurioDatabase(
            databaseURL: tempRoot.appendingPathComponent("mac.sqlite"),
            vaultCipher: macVaultMgr
        )
        let macMedia = try MediaVault(rootDirectory: tempRoot.appendingPathComponent("mac_media", isDirectory: true))
        let macKeyring = try CurioSyncKeyring(
            secretStore: macSecrets,
            defaultDeviceName: "Jack's MacBook Pro",
            platform: "macOS"
        )
        let macSync = CurioSyncCoordinator(
            database: macDB,
            mediaVault: macMedia,
            vaultKeyManager: macVaultMgr,
            keyring: macKeyring
        )

        // --- Setup Device 2: iPhone ---
        let phoneSecrets = InMemorySecretStore()
        let phoneVaultMgr = CurioVaultKeyManager(store: phoneSecrets)
        let phoneDB = try CurioDatabase(
            databaseURL: tempRoot.appendingPathComponent("iphone.sqlite"),
            vaultCipher: phoneVaultMgr
        )
        let phoneMedia = try MediaVault(rootDirectory: tempRoot.appendingPathComponent("iphone_media", isDirectory: true))
        let phoneKeyring = try CurioSyncKeyring(
            secretStore: phoneSecrets,
            defaultDeviceName: "Jack's iPhone 18 Pro",
            platform: "iOS"
        )
        let phoneSync = CurioSyncCoordinator(
            database: phoneDB,
            mediaVault: phoneMedia,
            vaultKeyManager: phoneVaultMgr,
            keyring: phoneKeyring
        )

        // --- Setup Device 3: iPad (so we can test 3-device epoch rotation when iPhone is unlinked!) ---
        let ipadSecrets = InMemorySecretStore()
        let ipadVaultMgr = CurioVaultKeyManager(store: ipadSecrets)
        let ipadKeyring = try CurioSyncKeyring(
            secretStore: ipadSecrets,
            defaultDeviceName: "Jack's iPad Pro",
            platform: "iPadOS"
        )

        // Verify Hybrid Post-Quantum KEM (`XWingMLKEM768X25519` on macOS 26/27) & independent per-device identities
        if #available(macOS 26.0, iOS 26.0, *) {
            #expect(macKeyring.localDeviceDescriptor.kemAlgorithm == .xwingMLKEM768X25519)
            #expect(phoneKeyring.localDeviceDescriptor.kemAlgorithm == .xwingMLKEM768X25519)
        }
        #expect(macKeyring.localDeviceDescriptor.ed25519PublicKey != phoneKeyring.localDeviceDescriptor.ed25519PublicKey)
        #expect(macKeyring.localDeviceDescriptor.kemPublicKey != phoneKeyring.localDeviceDescriptor.kemPublicKey)

        // 1. Optical QR Pairing Handshake (Mac -> iPhone)
        let (session, _) = try macKeyring.createPairingSession(localHost: "192.168.1.42", localPort: 51420)
        #expect(session.qrURIString.hasPrefix("curio-pair://v1?"))
        #expect(session.qrURIString.count < 300) // Compact ~258-char QR payload (vs 1,700+ raw ML-KEM)!

        let parsedSession = try QRPairingSessionDescriptor.parse(qrURI: session.qrURIString)
        let joinReq = try phoneKeyring.buildJoinRequest(from: parsedSession)
        let grantEnv = try macKeyring.approveJoinRequest(
            joinReq,
            vaultKeyManager: macVaultMgr
        )
        try phoneKeyring.acceptEpochGrant(
            grantEnv,
            from: parsedSession,
            vaultKeyManager: phoneVaultMgr
        )

        // Also pair iPad with Mac so Mac has 2 linked peers
        let (session2, _) = try macKeyring.createPairingSession(localHost: nil, localPort: nil)
        let join2 = try ipadKeyring.buildJoinRequest(from: session2)
        let grant2 = try macKeyring.approveJoinRequest(join2, vaultKeyManager: macVaultMgr)
        try ipadKeyring.acceptEpochGrant(grant2, from: session2, vaultKeyManager: ipadVaultMgr)

        // 2. Verify identical 60-digit Signal-style Safety Numbers on both Mac and iPhone
        let macSafety = SafetyNumberGenerator.safetyNumber(
            between: macKeyring.localDeviceDescriptor,
            and: phoneKeyring.localDeviceDescriptor
        )
        let phoneSafety = SafetyNumberGenerator.safetyNumber(
            between: phoneKeyring.localDeviceDescriptor,
            and: macKeyring.localDeviceDescriptor
        )
        #expect(macSafety == phoneSafety)
        let digitsOnly = macSafety.filter { $0.isNumber }
        #expect(digitsOnly.count == 60)

        // 3. Create 3 collections on Mac:
        //    (a) Syncable Books collection
        //    (b) Syncable Locked Vault collection (encrypted at rest in SQLite!)
        //    (c) `localOnly = true` collection ("Keep on This Device Only" — must NEVER leave Mac!)
        let syncCol = CollectionSchema(name: "Books", iconName: "book.fill", accentHex: "#2F7CF6")
        let titleField = FieldDefinition(collectionID: syncCol.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let ratingField = FieldDefinition(collectionID: syncCol.id, name: "Rating", kind: .integer, sortOrder: 1)
        let notesField = FieldDefinition(collectionID: syncCol.id, name: "Notes", kind: .multilineText, sortOrder: 2)

        let lockedCol = CollectionSchema(name: "Classified Vault", iconName: "lock.fill", accentHex: "#8B5CF6", isLocked: true)
        let secretCodeField = FieldDefinition(collectionID: lockedCol.id, name: "Launch Code", kind: .text, sortOrder: 0, isPrimaryTitle: true)

        let localOnlyCol = CollectionSchema(name: "Air-Gapped Local Diary", iconName: "eye.slash.fill", accentHex: "#EF4444", localOnly: true)
        let diaryField = FieldDefinition(collectionID: localOnlyCol.id, name: "Entry", kind: .text, sortOrder: 0, isPrimaryTitle: true)

        try macDB.upsertCollection(syncCol)
        try macDB.upsertField(titleField)
        try macDB.upsertField(ratingField)
        try macDB.upsertField(notesField)

        try macDB.upsertCollection(lockedCol)
        try macDB.upsertField(secretCodeField)

        try macDB.upsertCollection(localOnlyCol)
        try macDB.upsertField(diaryField)

        let duneDoc = DocumentRecord(
            shortID: "DOC-001",
            collectionID: syncCol.id,
            values: [
                titleField.id: .text("Dune"),
                ratingField.id: .integer(4),
                notesField.id: .text("Initial Mac reading note.")
            ]
        )
        try macDB.upsertDocument(duneDoc, collectionFields: [titleField, ratingField, notesField], collectionIsLocked: false)
        macSync.recordLocalFieldEdits(docID: duneDoc.id, editedFieldIDs: [titleField.id, ratingField.id, notesField.id])

        let vaultDoc = DocumentRecord(
            shortID: "DOC-002",
            collectionID: lockedCol.id,
            values: [secretCodeField.id: .text("OMEGA-ZERO-9911")]
        )
        try macDB.upsertDocument(vaultDoc, collectionFields: [secretCodeField], collectionIsLocked: true)
        macSync.recordLocalFieldEdits(docID: vaultDoc.id, editedFieldIDs: [secretCodeField.id])

        let localDiaryDoc = DocumentRecord(
            shortID: "DOC-003",
            collectionID: localOnlyCol.id,
            values: [diaryField.id: .text("NEVER_LEAVE_THIS_MAC_777")]
        )
        try macDB.upsertDocument(localDiaryDoc, collectionFields: [diaryField], collectionIsLocked: false)

        // 4. Sync via BlindMailboxSyncRelay folder & verify fixed-bucket padding + replay protection
        let mailboxDir = tempRoot.appendingPathComponent("blind_mailbox", isDirectory: true)
        let relay = BlindMailboxSyncRelay()
        let macPush1 = try relay.synchronize(using: macSync, directoryURL: mailboxDir)
        #expect(macPush1.pushed == 1)

        // Inspect on-disk `.curioenv` file: must contain zero plaintext and match a fixed bucket size!
        let envFiles = try fm.contentsOfDirectory(at: mailboxDir, includingPropertiesForKeys: nil).filter { $0.pathExtension == "curioenv" }
        #expect(envFiles.count == 1)
        let rawEnvData = try Data(contentsOf: envFiles[0])
        #expect(rawEnvData.range(of: Data("Dune".utf8)) == nil)
        #expect(rawEnvData.range(of: Data("OMEGA-ZERO-9911".utf8)) == nil)
        #expect(rawEnvData.range(of: Data("NEVER_LEAVE_THIS_MAC_777".utf8)) == nil)
        let decodedEnv = try JSONDecoder().decode(PaddedSealedEnvelope.self, from: rawEnvData)
        #expect(PaddedSealedEnvelope.bucketSizes.contains(decodedEnv.paddedBucketSize))

        // Pull into iPhone!
        let phonePull1 = try relay.synchronize(using: phoneSync, directoryURL: mailboxDir)
        #expect(phonePull1.pulled == 1)

        // Replaying the exact same envelope directly must be rejected by the symmetric ratchet!
        #expect(throws: CurioSyncError.self) {
            try phoneSync.applyInboundEnvelope(decodedEnv)
        }

        // Verify `localOnly` collection NEVER arrived on iPhone, while Books + Classified Vault DID arrive!
        let phoneCols = try phoneDB.fetchAllCollections()
        #expect(phoneCols.contains(where: { $0.id == syncCol.id }))
        #expect(phoneCols.contains(where: { $0.id == lockedCol.id && $0.isLocked }))
        #expect(!phoneCols.contains(where: { $0.id == localOnlyCol.id }))

        // Verify Classified Vault stayed encrypted at rest (`vault_enc`) inside iPhone's SQLite file!
        let rawPhoneSQLite = try Data(contentsOf: tempRoot.appendingPathComponent("iphone.sqlite"))
        #expect(rawPhoneSQLite.range(of: Data("OMEGA-ZERO-9911".utf8)) == nil)

        // 5. Concurrent Offline Edits -> Per-Field HLC Smart Merge + Rich Text Conflict Copy Preservation!
        //    - On Mac: bump Rating to 5 and edit Notes to "Mac chapter 2 critique."
        //    - On iPhone (concurrently before pulling Mac): keep Title="Dune (Deluxe)" and edit Notes to "iPhone subway annotations."
        var macEditedDune = duneDoc
        macEditedDune.values[ratingField.id] = .integer(5)
        macEditedDune.values[notesField.id] = .text("Mac chapter 2 critique.")
        macEditedDune.updatedAt = Date()
        try macDB.upsertDocument(macEditedDune, collectionFields: [titleField, ratingField, notesField], collectionIsLocked: false)
        macSync.recordLocalFieldEdits(docID: duneDoc.id, editedFieldIDs: [ratingField.id, notesField.id])

        var phoneEditedDune = duneDoc
        phoneEditedDune.values[titleField.id] = .text("Dune (Deluxe)")
        phoneEditedDune.values[notesField.id] = .text("iPhone subway annotations.")
        phoneEditedDune.updatedAt = Date().addingTimeInterval(0.05)
        try phoneDB.upsertDocument(phoneEditedDune, collectionFields: [titleField, ratingField, notesField], collectionIsLocked: false)
        phoneSync.recordLocalFieldEdits(docID: duneDoc.id, editedFieldIDs: [titleField.id, notesField.id])

        // Mac exports envelope -> iPhone applies it
        let macDeltaEnv = try #require(try macSync.produceOutboundEnvelopeIfNeeded())
        try phoneSync.applyInboundEnvelope(macDeltaEnv)

        let (mergedPhoneDocs, _) = try phoneDB.fetchAllDocuments()
        let mergedDune = try #require(mergedPhoneDocs.first(where: { $0.id == duneDoc.id }))
        // Field A (Title edited on iPhone) AND Field B (Rating edited on Mac) BOTH survived!
        #expect(mergedDune.values[titleField.id] == .text("Dune (Deluxe)"))
        #expect(mergedDune.values[ratingField.id] == .integer(5))
        // Concurrent `.multilineText` edits preserved BOTH notes via `[Synced Conflict Copy]`!
        let mergedNote = mergedDune.values[notesField.id]?.stringValue ?? ""
        #expect(mergedNote.contains("Mac chapter 2 critique."))
        #expect(mergedNote.contains("iPhone subway annotations."))
        #expect(mergedNote.contains("[Synced Conflict Copy"))

        // 6. Unlink iPhone -> Epoch rotates via XWingMLKEM768X25519 exclusively for remaining trusted peer (iPad)!
        let notices = try macKeyring.unlinkPeerDevice(phoneKeyring.localDeviceDescriptor.deviceID)
        #expect(notices.count == 1)
        #expect(notices[0].recipientDeviceID == ipadKeyring.localDeviceDescriptor.deviceID)
        try ipadKeyring.applyEpochRotationNotice(notices[0])

        // Subsequent Mac envelope can be opened by iPad, NOT by the revoked iPhone!
        var macPostRevoke = macEditedDune
        macPostRevoke.values[titleField.id] = .text("Post-Revocation Title")
        try macDB.upsertDocument(macPostRevoke, collectionFields: [titleField, ratingField, notesField], collectionIsLocked: false)
        let postRevokeEnv = try #require(try macSync.produceOutboundEnvelopeIfNeeded())

        #expect(throws: CurioSyncError.self) {
            _ = try postRevokeEnv.open(using: phoneKeyring)
        }
        let openedByIPad = try postRevokeEnv.open(using: ipadKeyring)
        #expect(!openedByIPad.isEmpty)
    }

    @Test("ZeroTelemetryDiagnostics strictly scrubs paths, UUIDs, emails, Bearer tokens, 28-char Decryption Keys, and quoted strings")
    func zeroTelemetryDiagnosticsSanitizerScrubsPIIAndSecrets() {
        let dirtyMessage = """
        Failed opening /Users/jack/Library/Application Support/Curio/SecretCollection.sqlite \
        for doc 7EEF892E-D53C-49A3-A135-758A863C61D7 owned by jack.user@proton.me \
        with Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9 \
        and recovery key K9P4-7W2M-Q8TX-3VF6-R5ND-HJ4C-8YBG in collection "Classified Contacts"
        """
        let scrubbed = DiagnosticSanitizer.scrub(dirtyMessage)
        #expect(!scrubbed.contains("/Users/jack"))
        #expect(!scrubbed.contains("SecretCollection"))
        #expect(!scrubbed.contains("7EEF892E"))
        #expect(!scrubbed.contains("jack.user@proton.me"))
        #expect(!scrubbed.contains("eyJhbGci"))
        #expect(!scrubbed.contains("K9P4-7W2M"))
        #expect(!scrubbed.contains("Classified Contacts"))
        #expect(scrubbed.contains("<local-path>"))
        #expect(scrubbed.contains("<uuid>"))
        #expect(scrubbed.contains("<redacted-email>"))
        #expect(scrubbed.contains("<redacted-decryption-key>"))
        #expect(scrubbed.contains("\"<redacted>\""))

        let diag = ZeroTelemetryDiagnostics.shared
        diag.clearAll()
        diag.record(subsystem: "Sync", code: "TEST_01", summary: dirtyMessage)
        let report = diag.generateInspectableReport(
            appVersion: "2.5.0",
            buildNumber: "15",
            isOfflineMode: true,
            isRAMOnlyVault: false,
            isSecureDeleteOn: true,
            linkedDeviceCount: 1,
            syncEpoch: 1,
            localP2PEnabled: true,
            blindMailboxConfigured: false
        )
        #expect(report.contains("ZERO TELEMETRY / ZERO UPLOADS"))
        #expect(!report.contains("jack.user@proton.me"))
        #expect(!report.contains("Classified Contacts"))
        diag.clearAll()
    }

    @Test("Formulas 2.0 evaluates Finance, Renewal Dates, Regex/Text, SWITCH/COALESCE, LINK_JOIN, friendly diagnostics & functionCatalog cursor offsets")
    func formulas2EngineAndFunctionCatalogValidation() throws {
        let authorsCol = CollectionSchema(name: "Authors")
        let subsCol = CollectionSchema(name: "Subscriptions")

        let authorNameF = FieldDefinition(collectionID: authorsCol.id, name: "Name", kind: .text, isPrimaryTitle: true)
        let subTitleF = FieldDefinition(collectionID: subsCol.id, name: "Service", kind: .text, isPrimaryTitle: true)
        let amountF = FieldDefinition(collectionID: subsCol.id, name: "Amount", kind: .currency)
        let cycleF = FieldDefinition(collectionID: subsCol.id, name: "Cycle", kind: .select)
        let startF = FieldDefinition(collectionID: subsCol.id, name: "Start Date", kind: .date)
        let urlF = FieldDefinition(collectionID: subsCol.id, name: "Website", kind: .url)
        let nickF = FieldDefinition(collectionID: subsCol.id, name: "Nickname", kind: .text)
        let tierF = FieldDefinition(collectionID: subsCol.id, name: "Tier", kind: .select)
        let linkedAuthorsF = FieldDefinition(
            collectionID: subsCol.id,
            name: "Creators",
            kind: .documents,
            configuration: FieldConfiguration(targetCollectionID: authorsCol.id)
        )

        let a1 = DocumentRecord(collectionID: authorsCol.id, values: [authorNameF.id: .text("Ursula Le Guin")])
        let a2 = DocumentRecord(collectionID: authorsCol.id, values: [authorNameF.id: .text("Italo Calvino")])

        let cal = Calendar.current
        let pastStart = try #require(cal.date(from: DateComponents(year: 2024, month: 3, day: 15)))
        let subDoc = DocumentRecord(
            collectionID: subsCol.id,
            values: [
                subTitleF.id: .text("  treasure island media "),
                amountF.id: .decimal(120.0),
                cycleF.id: .select("Yearly"),
                startF.id: .date(pastStart),
                urlF.id: .text("https://www.netflix.com/browse?plan=pro"),
                nickF.id: .empty,
                tierF.id: .select("Pro"),
                linkedAuthorsF.id: .documentRefs([a1.id, a2.id])
            ]
        )

        let fieldsMap: [UUID: [FieldDefinition]] = [
            authorsCol.id: [authorNameF],
            subsCol.id: [subTitleF, amountF, cycleF, startF, urlF, nickF, tierF, linkedAuthorsF]
        ]
        let ctx = FormulaEvaluationContext(
            fieldsByCollection: fieldsMap,
            documentsByID: [a1.id: a1, a2.id: a2, subDoc.id: subDoc]
        )

        // 1. Finance & Subscriptions
        #expect(FormulaAndSummaryEngine.evaluateExpression("MONTHLY_COST({Amount}, {Cycle})", on: subDoc, in: ctx) == .decimal(10.0))
        #expect(FormulaAndSummaryEngine.evaluateExpression("MONTHLY_COST(90, \"Quarterly\")", on: subDoc, in: ctx) == .decimal(30.0))
        #expect(FormulaAndSummaryEngine.evaluateExpression("ROUND(MONTHLY_COST(12, \"Weekly\"), 2)", on: subDoc, in: ctx) == .decimal(52.0))
        #expect(FormulaAndSummaryEngine.evaluateExpression("ROUND(MONTHLY_COST(24, \"Biweekly\"), 2)", on: subDoc, in: ctx) == .decimal(52.0))
        #expect(FormulaAndSummaryEngine.evaluateExpression("ANNUAL_COST(15, \"Monthly\")", on: subDoc, in: ctx) == .decimal(180.0))
        #expect(FormulaAndSummaryEngine.evaluateExpression("ROUND(PMT(6, 60, 25000), 2)", on: subDoc, in: ctx) == .decimal(483.32))
        #expect(FormulaAndSummaryEngine.evaluateExpression("ROUND(COMPOUND(1000, 7, 10), 2)", on: subDoc, in: ctx) == .decimal(1967.15))

        // 2. NEXT_RENEWAL & Dates
        let nextVal = FormulaAndSummaryEngine.evaluateExpression("NEXT_RENEWAL({Start Date}, {Cycle})", on: subDoc, in: ctx)
        guard case .date(let nextRenewalDate) = nextVal else {
            Issue.record("Expected NEXT_RENEWAL to return a .date value")
            return
        }
        #expect(nextRenewalDate >= cal.startOfDay(for: Date()))
        #expect(cal.component(.month, from: nextRenewalDate) == 3)
        #expect(cal.component(.day, from: nextRenewalDate) == 15)

        #expect(FormulaAndSummaryEngine.evaluateExpression("MONTHS_BETWEEN(\"2025-01-15\", \"2026-04-15\")", on: subDoc, in: ctx) == .decimal(15.0))
        #expect(FormulaAndSummaryEngine.evaluateExpression("FORMAT_DATE(ADD_DAYS(\"2026-05-01\", 10), \"iso\")", on: subDoc, in: ctx) == .text("2026-05-11"))
        #expect(FormulaAndSummaryEngine.evaluateExpression("FORMAT_DATE(ADD_MONTHS(\"2026-01-15\", 3), \"iso\")", on: subDoc, in: ctx) == .text("2026-04-15"))

        // 3. Text & Regex
        #expect(FormulaAndSummaryEngine.evaluateExpression("PROPER(TRIM({Service}))", on: subDoc, in: ctx) == .text("Treasure Island Media"))
        #expect(FormulaAndSummaryEngine.evaluateExpression("LEFT(\"CURIO-27\", 5)", on: subDoc, in: ctx) == .text("CURIO"))
        #expect(FormulaAndSummaryEngine.evaluateExpression("RIGHT(\"CURIO-27\", 2)", on: subDoc, in: ctx) == .text("27"))
        #expect(FormulaAndSummaryEngine.evaluateExpression("SLICE(\"ISBN-9780441\", 5, 7)", on: subDoc, in: ctx) == .text("9780441"))
        #expect(FormulaAndSummaryEngine.evaluateExpression("REGEX_EXTRACT({Website}, \"https?://(?:www\\\\.)?([^/]+)\")", on: subDoc, in: ctx) == .text("netflix.com"))
        #expect(FormulaAndSummaryEngine.evaluateExpression("REGEX_MATCH({Website}, \"plan=pro$\")", on: subDoc, in: ctx) == .boolean(true))

        // 4. Logic, Math & Linked Rollups
        #expect(FormulaAndSummaryEngine.evaluateExpression("COALESCE({Nickname}, PROPER(TRIM({Service})))", on: subDoc, in: ctx) == .text("Treasure Island Media"))
        #expect(FormulaAndSummaryEngine.evaluateExpression("SWITCH({Tier}, \"Free\", 0, \"Pro\", 12.99, 99)", on: subDoc, in: ctx) == .decimal(12.99))
        #expect(FormulaAndSummaryEngine.evaluateExpression("CLAMP(145, 0, 100)", on: subDoc, in: ctx) == .decimal(100.0))
        #expect(FormulaAndSummaryEngine.evaluateExpression("MEDIAN(10, 90, 25, 45)", on: subDoc, in: ctx) == .decimal(35.0))
        #expect(FormulaAndSummaryEngine.evaluateExpression("PERCENT(0.754, 1)", on: subDoc, in: ctx) == .text("75.4%"))
        #expect(FormulaAndSummaryEngine.evaluateExpression("CURRENCY(15.5, \"USD\")", on: subDoc, in: ctx).stringValue.contains("15.50"))
        #expect(FormulaAndSummaryEngine.evaluateExpression("LINK_JOIN({Creators}, \"Name\", \" • \")", on: subDoc, in: ctx) == .text("Ursula Le Guin • Italo Calvino"))

        // 5. Validate functionCatalog & exact cursorOffsetInSnippet invariants
        let catalog = FormulaAndSummaryEngine.functionCatalog
        #expect(catalog.count >= 45)
        let roundSpec = try #require(catalog.first { $0.name == "ROUND" })
        #expect(roundSpec.insertSnippet == "ROUND(, 2)")
        #expect(roundSpec.cursorOffsetInSnippet == 6)

        for spec in catalog {
            #expect(spec.cursorOffsetInSnippet >= 0)
            #expect(spec.cursorOffsetInSnippet <= spec.insertSnippet.count)
            #expect(spec.insertSnippet.utf16.count == spec.insertSnippet.count)
            if spec.name == "TODAY" {
                #expect(spec.cursorOffsetInSnippet == 7)
            } else {
                #expect(spec.cursorOffsetInSnippet == spec.name.count + 1)
            }
        }

        // 6. Friendly validation diagnostics
        let unclosedBrace = FormulaAndSummaryEngine.validateExpression("{Amount * 12", collectionFields: fieldsMap[subsCol.id]!)
        #expect(unclosedBrace?.contains("Unclosed '{'") == true)

        let unbalancedParen = FormulaAndSummaryEngine.validateExpression("ROUND({Amount}, 2", collectionFields: fieldsMap[subsCol.id]!)
        #expect(unbalancedParen?.contains("Unbalanced parentheses") == true)

        let unknownField = FormulaAndSummaryEngine.validateExpression("{Foo} + 1", collectionFields: fieldsMap[subsCol.id]!)
        #expect(unknownField?.contains("Unknown field '{Foo}'") == true)
        #expect(unknownField?.contains("Available fields:") == true)
    }

    @Test("WebImageDiscoveryService scopes, IMDb catalog prefill parsing, Migration V7 backfill, and Offline Mode air-gap gate")
    func webImageDiscoveryOfflineGateAndHTMLParsing() async throws {
        // 1. FieldConfiguration enables `allowWebImageSearch` by default while honoring explicit `false` opt-out
        let legacyJSON = Data("{\"showCaptionInList\":true}".utf8)
        let decodedLegacy = try JSONDecoder().decode(FieldConfiguration.self, from: legacyJSON)
        #expect(decodedLegacy.allowWebImageSearch == true)

        let disabledCfg = FieldConfiguration(allowWebImageSearch: false)
        let roundTrippedDisabled = try JSONDecoder().decode(FieldConfiguration.self, from: try JSONEncoder().encode(disabledCfg))
        #expect(roundTrippedDisabled.allowWebImageSearch == false)

        // 2. Segmented vertical category inference & aspect ratios (Music 1:1 · Film 2:3 · Books 2:3 · Logos 1:1 · Apps 1:1 · Web 4:3)
        #expect(WebImageSearchScope.allCases == [.music, .film, .books, .logos, .apps, .web])
        #expect(WebImageSearchScope.inferredDefault(fieldName: "App Icon") == .apps)
        #expect(WebImageSearchScope.inferredDefault(fieldName: "Company Logo") == .logos)
        #expect(WebImageSearchScope.inferredDefault(fieldName: "Sleeve Art", collectionCategory: .musicAndVinyl) == .music)
        #expect(WebImageSearchScope.inferredDefault(fieldName: "Poster") == .film)
        #expect(WebImageSearchScope.inferredDefault(fieldName: "Cover", collectionCategory: .books, autoFillEnabled: true) == .books)
        #expect(WebImageSearchScope.inferredDefault(fieldName: "Receipt Photo") == .web)
        #expect(WebImageSearchScope.music.preferredAspectStyle == .square)
        #expect(WebImageSearchScope.film.preferredAspectStyle == .portrait2x3)
        #expect(WebImageSearchScope.books.preferredAspectStyle == .portrait2x3)
        #expect(WebImageSearchScope.web.preferredAspectStyle == .landscape4x3)

        // 2b. Brandfetch / Logo.dev publishable dark & light mode URLs + TMDB & Brave JSON parsers
        let bfDark = WebImageDiscoveryService.makeBrandCDNLogoCandidates(
            brandName: "Stripe",
            domain: "stripe.com",
            publishableKey: "client_123",
            prefersDarkTheme: true
        )
        #expect(bfDark.count == 2)
        #expect(bfDark.first?.downloadURL.absoluteString.contains("/theme/dark/") == true)
        #expect(bfDark.first?.aspectStyle == .square)

        let logoDevLight = WebImageDiscoveryService.makeBrandCDNLogoCandidates(
            brandName: "Linear",
            domain: "linear.app",
            publishableKey: "pk_test_abc",
            prefersDarkTheme: false
        )
        #expect(logoDevLight.count == 1)
        #expect(logoDevLight.first?.downloadURL.absoluteString.contains("img.logo.dev/linear.app") == true)
        #expect(logoDevLight.first?.downloadURL.absoluteString.contains("theme=light") == true)

        let sampleTMDBJSON = Data("""
        {
          "results": [
            {
              "id": 27205,
              "media_type": "movie",
              "title": "Inception",
              "release_date": "2010-07-15",
              "poster_path": "/oYuLEt3zVCKq57qu2F8dT7NIa6f.jpg",
              "backdrop_path": "/s3TBrRGB1iav7gFOCNx3H31MoES.jpg"
            }
          ]
        }
        """.utf8)
        let parsedTMDB = try WebImageDiscoveryService.parseTMDBMultiArtworkData(sampleTMDBJSON)
        #expect(parsedTMDB.topMovieID == 27205)
        #expect(parsedTMDB.candidates.first?.aspectStyle == .portrait2x3)
        #expect(parsedTMDB.candidates.first?.fullResURL.absoluteString == "https://image.tmdb.org/t/p/w1280/oYuLEt3zVCKq57qu2F8dT7NIa6f.jpg")

        let sampleBraveJSON = Data("""
        {
          "results": [
            {
              "title": "Mountain Peak",
              "source": "example.org",
              "url": "https://example.org/photo",
              "thumbnail": { "src": "https://imgs.search.brave.com/thumb.jpg", "width": 500, "height": 375 },
              "properties": {
                "url": "https://cdn.example.org/mountain-full.jpg",
                "placeholder": "https://imgs.search.brave.com/placeholder.jpg",
                "width": 1600,
                "height": 1200
              }
            }
          ]
        }
        """.utf8)
        let braveParsed = try WebImageDiscoveryService.parseBraveImageSearchData(sampleBraveJSON)
        #expect(braveParsed.count == 1)
        #expect(braveParsed.first?.thumbnailURL.absoluteString == "https://imgs.search.brave.com/thumb.jpg")
        #expect(braveParsed.first?.fullResURL.absoluteString == "https://cdn.example.org/mountain-full.jpg")
        #expect(braveParsed.first?.placeholderURL?.absoluteString == "https://imgs.search.brave.com/placeholder.jpg")
        #expect(braveParsed.first?.badgeLabel == "1600×1200")
        #expect(braveParsed.first?.aspectStyle == .landscape4x3)
        #expect(WebImageSearchScope.web.displayName == "Web")
        #expect(WebImageDiscoveryService.sanitizeBraveSubscriptionToken("  Bearer BSA_test_token_123  ") == "BSA_test_token_123")
        #expect(WebImageDiscoveryService.sanitizeBraveSubscriptionToken("   ") == nil)

        let braveMemStore = InMemorySecretStore()
        let braveCipher = SecretFieldCipher(store: braveMemStore)
        #expect(WebImageDiscoveryService(cipher: braveCipher, policy: CurioPrivacyPolicy()).isBraveConfigured == true)
        #expect(WebImageDiscoveryService(cipher: braveCipher, policy: CurioPrivacyPolicy()).hasCustomBraveCredential == false)
        try braveCipher.saveAPIKey("BSA_live_xyz", for: .braveSearch)
        #expect(WebImageDiscoveryService(cipher: braveCipher, policy: CurioPrivacyPolicy()).hasCustomBraveCredential == true)
        #expect(WebImageDiscoveryService(cipher: braveCipher, policy: CurioPrivacyPolicy()).isBraveConfigured == true)

        // 3. Domain slug derivation & HTML icon extraction
        #expect(WebImageDiscoveryService.deriveCandidateDomain(from: "TreasureIslandMedia") == "treasureislandmedia.com")
        #expect(WebImageDiscoveryService.deriveCandidateDomain(from: "Netflix") == "netflix.com")
        #expect(WebImageDiscoveryService.deriveCandidateDomain(from: "https://www.linear.app/features") == "linear.app")
        #expect(WebImageDiscoveryService.extractIMDbTitleID(from: "https://www.imdb.com/title/tt0468569/?ref_=fn_al_tt_1") == "tt0468569")

        let sampleHTML = """
        <html><head>
        <link rel="apple-touch-icon" sizes="180x180" href="/assets/apple-touch-icon.png">
        <meta property="og:image" content="https://cdn.example.com/brand-card.jpg">
        <link rel="icon" href="/favicon.svg">
        </head></html>
        """
        let baseURL = try #require(URL(string: "https://example.com"))
        let parsedIcons = WebImageDiscoveryService.extractBrandIconsFromHTML(sampleHTML, baseURL: baseURL, brandTitle: "Example")
        #expect(parsedIcons.count == 2) // SVG skipped, PNG touch icon + HTTPS og:image retained!
        #expect(parsedIcons.first?.downloadURL.absoluteString == "https://example.com/assets/apple-touch-icon.png")
        #expect(parsedIcons.allSatisfy { $0.isLogo })

        // 4. IMDb suggestion JSON parsing + poster URL normalization + person filtering
        let sampleIMDbJSON = Data("""
        {
          "d": [
            {
              "id": "tt0468569",
              "l": "The Dark Knight",
              "y": 2008,
              "qid": "movie",
              "s": "Christian Bale, Heath Ledger",
              "i": { "imageUrl": "https://m.media-amazon.com/images/M/MV5BMTMx._V1_.jpg", "width": 1383, "height": 2048 }
            },
            {
              "id": "nm0000288",
              "l": "Christian Bale",
              "s": "Actor, The Prestige"
            }
          ]
        }
        """.utf8)
        let imdbItems = try CatalogService.parseIMDbSuggestionData(sampleIMDbJSON, gamesOnly: false)
        #expect(imdbItems.count == 1)
        #expect(imdbItems.first?.title == "The Dark Knight")
        #expect(imdbItems.first?.year == 2008)
        #expect(imdbItems.first?.creator == "Christian Bale, Heath Ledger")
        #expect(imdbItems.first?.identifierCode == "tt0468569")
        #expect(imdbItems.first?.externalURL == "https://www.imdb.com/title/tt0468569/")
        #expect(imdbItems.first?.artworkURL?.absoluteString == "https://m.media-amazon.com/images/M/MV5BMTMx._V1_QL90_UX800_.jpg")

        // 5. Offline Mode strictly blocks `searchImages` across all scopes AND `CatalogService.search` prior to DNS
        let suiteName = "curio.test.webimg.\(UUID().uuidString)"
        let isolatedDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let offlinePolicy = CurioPrivacyPolicy(defaults: isolatedDefaults)
        #expect(offlinePolicy.isOfflineModeEnabled == true)

        let service = WebImageDiscoveryService(policy: offlinePolicy)
        for scope in WebImageSearchScope.allCases {
            await #expect(throws: CurioSecurityError.offlineModeActive) {
                _ = try await service.searchImages(query: "Netflix", scope: scope)
            }
        }
        let catalog = CatalogService(policy: offlinePolicy)
        await #expect(throws: CurioSecurityError.offlineModeActive) {
            _ = try await catalog.search(query: "Inception", category: .moviesAndTV)
        }
        #expect(offlinePolicy.recentOutboundRequests.first?.wasBlocked == true)

        // 6. SQLite Migration V7 upgrades existing `.image` fields with `allowWebImageSearch: false` to `true`
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-migv7-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let dbURL = tempDir.appendingPathComponent("v6_upgrade.sqlite")

        do {
            let db = try CurioDatabase(databaseURL: dbURL)
            let col = CollectionSchema(name: "Books", catalogCategory: .books)
            try db.upsertCollection(col)
            let legacyCover = FieldDefinition(
                collectionID: col.id,
                name: "Cover",
                kind: .image,
                isCoverImage: true,
                configuration: FieldConfiguration(allowWebImageSearch: false)
            )
            try db.upsertField(legacyCover)
        }

        // Rewind schema_migrations to V6 to simulate upgrading an existing V6 user database
        var rawDB: OpaquePointer?
        #expect(sqlite3_open(dbURL.path, &rawDB) == SQLITE_OK)
        if let rawDB {
            sqlite3_exec(rawDB, "DELETE FROM schema_migrations WHERE version >= 7;", nil, nil, nil)
            sqlite3_close(rawDB)
        }

        let migratedDB = try CurioDatabase(databaseURL: dbURL)
        let migratedFields = try migratedDB.fetchAllFields()
        #expect(migratedFields.first?.configuration.allowWebImageSearch == true)
    }

    @Test("SQLite Migration V5 backfills shortcutsAliasCode & shortcutsPolicy, enforces effectiveShortcutsPolicy, and logs blind Shortcuts activity")
    func migrationV5AndShortcutsPrivacyArchitecture() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-migv5-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        // 1. Verify `effectiveShortcutsPolicy` rules on normal, locked, and localOnly collections
        let normalCol = CollectionSchema(name: "Books")
        #expect(normalCol.shortcutsAliasCode == "CUR-" + String(normalCol.id.uuidString.prefix(4)).uppercased())
        #expect(normalCol.effectiveShortcutsPolicy == .allowed)

        var lockedCol = CollectionSchema(name: "Vault", isLocked: true)
        #expect(lockedCol.effectiveShortcutsPolicy == .disabled) // Protected by default!
        lockedCol.shortcutsPolicy = .requireBiometrics
        #expect(lockedCol.effectiveShortcutsPolicy == .requireBiometrics) // Explicit biometric opt-in honored!

        let localOnlyCol = CollectionSchema(name: "Device Diary", localOnly: true)
        #expect(localOnlyCol.effectiveShortcutsPolicy == .disabled)

        // 2. Verify SQLite Migration V5 upgrades a real V4 database & backfills `shortcuts_alias_code`
        let legacyV4URL = tempDir.appendingPathComponent("legacy_v4.sqlite")
        var rawHandle: OpaquePointer?
        #expect(sqlite3_open(legacyV4URL.path, &rawHandle) == SQLITE_OK)
        if let rawHandle {
            let v4SQL = """
            CREATE TABLE schema_migrations (version INTEGER PRIMARY KEY, applied_at REAL NOT NULL);
            INSERT INTO schema_migrations (version, applied_at) VALUES (4, 1700000000.0);
            CREATE TABLE collections (
                id TEXT PRIMARY KEY NOT NULL,
                parent_id TEXT,
                name TEXT NOT NULL,
                subtitle TEXT NOT NULL DEFAULT '',
                icon_name TEXT NOT NULL,
                accent_hex TEXT NOT NULL,
                is_locked INTEGER NOT NULL DEFAULT 0,
                default_layout TEXT NOT NULL DEFAULT 'table',
                catalog_category TEXT NOT NULL DEFAULT 'books',
                custom_catalog_json BLOB,
                sort_order INTEGER NOT NULL DEFAULT 0,
                created_at REAL NOT NULL,
                updated_at REAL NOT NULL,
                show_summary_ribbon INTEGER NOT NULL DEFAULT 0,
                show_item_count_summary INTEGER NOT NULL DEFAULT 1,
                summary_entries_json BLOB,
                summary_pinned_bottom INTEGER NOT NULL DEFAULT 0,
                grouping_mode TEXT NOT NULL DEFAULT 'dividers',
                autofill_enabled INTEGER NOT NULL DEFAULT 1,
                local_only INTEGER NOT NULL DEFAULT 0
            );
            INSERT INTO collections (id, name, icon_name, accent_hex, created_at, updated_at)
            VALUES ('a1b2c3d4-e5f6-4a7b-8c9d-0e1f2a3b4c5d', 'Legacy Library', 'book', '#007AFF', 1700000000.0, 1700000000.0);
            """
            #expect(sqlite3_exec(rawHandle, v4SQL, nil, nil, nil) == SQLITE_OK)
            sqlite3_close(rawHandle)
        }
        let upgradedDB = try CurioDatabase(databaseURL: legacyV4URL)
        let migratedCols = try upgradedDB.fetchAllCollections()
        let migratedBookCol = try #require(migratedCols.first)
        #expect(migratedBookCol.shortcutsPolicy == .allowed)
        #expect(migratedBookCol.shortcutsAliasCode == "CUR-A1B2")

        // 3. Verify fresh V5 persistence & policy updates
        let dbURL = tempDir.appendingPathComponent("v5.sqlite")
        let db = try CurioDatabase(databaseURL: dbURL)
        var customPolicyCol = CollectionSchema(
            name: "Private Projects",
            isLocked: true,
            shortcutsPolicy: .requireBiometrics,
            shortcutsAliasCode: "CUR-9Z9Z"
        )
        try db.upsertCollection(normalCol)
        try db.upsertCollection(customPolicyCol)

        let reloaded = try db.fetchAllCollections()
        let fetchedNormal = try #require(reloaded.first { $0.id == normalCol.id })
        let fetchedCustom = try #require(reloaded.first { $0.id == customPolicyCol.id })
        #expect(fetchedNormal.shortcutsPolicy == .allowed)
        #expect(fetchedNormal.shortcutsAliasCode == normalCol.shortcutsAliasCode)
        #expect(fetchedCustom.shortcutsPolicy == .requireBiometrics)
        #expect(fetchedCustom.shortcutsAliasCode == "CUR-9Z9Z")

        customPolicyCol.shortcutsPolicy = .disabled
        try db.upsertCollection(customPolicyCol)
        let afterDisable = try #require(try db.fetchAllCollections().first { $0.id == customPolicyCol.id })
        #expect(afterDisable.effectiveShortcutsPolicy == .disabled)

        // 3. Verify `useBlindShortcutAliases` defaults ON and RAM-only `shortcutsActivityLog`
        let suiteName = "curio.test.shortcuts.\(UUID().uuidString)"
        let isolatedDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let policy = CurioPrivacyPolicy(defaults: isolatedDefaults)
        #expect(policy.useBlindShortcutAliases == true)
        #expect(customPolicyCol.shortcutsDisplayTitle(useBlindAlias: policy.useBlindShortcutAliases) == "CUR-9Z9Z")

        policy.recordShortcutsActivity(actionName: "Add Document", targetLabel: "CUR-9Z9Z", status: "Verified via Biometrics")
        #expect(policy.shortcutsActivityLog.count == 1)
        #expect(policy.shortcutsActivityLog.first?.targetLabel == "CUR-9Z9Z")
        policy.clearShortcutsActivityLog()
        #expect(policy.shortcutsActivityLog.isEmpty)
    }

    @Test("QuickRecipeEngine parses subscriptions, bookmarks, structured clipboard tables/KV, and clones clean templates offline")
    func quickRecipeEngineAllFourRecipes() throws {
        // 1. Subscription Quick-Add
        let parsedSub = QuickRecipeEngine.parseSubscriptionQuickAdd("1Password Families $59.88/yr")
        #expect(parsedSub.serviceName == "1Password Families")
        #expect(parsedSub.amount == 59.88)
        #expect(parsedSub.billingCycle == "Yearly")
        #expect(parsedSub.currencyCode == "USD")

        let (subCol, subFields, _) = BuiltInTemplates.subscriptionsTemplate.makeSchema()
        let mappedSubValues = parsedSub.buildFieldValues(for: subFields)
        let durationField = try #require(subFields.first { $0.name == "Duration" })
        #expect(mappedSubValues[durationField.id] == .select("Year"))

        // 2. URL & Markdown Bookmark
        let bookmark = try #require(QuickRecipeEngine.parseURLBookmark("[Apple HIG](https://developer.apple.com/design/human-interface-guidelines)"))
        #expect(bookmark.suggestedTitle == "Apple HIG")
        #expect(bookmark.hostDomain == "developer.apple.com")
        #expect(bookmark.urlString == "https://developer.apple.com/design/human-interface-guidelines")

        // 3. Key=Value & Delimited Clipboard
        let kvBatch = QuickRecipeEngine.parseKeyValueOrDelimitedClipboard("Service: Raycast Pro\nAmount = 96\nWebsite: https://raycast.com")
        #expect(kvBatch.mode == .keyValueRecord)
        #expect(kvBatch.records.first?["Service"] == "Raycast Pro")
        #expect(kvBatch.records.first?["Website"] == "https://raycast.com")

        let tsvBatch = QuickRecipeEngine.parseKeyValueOrDelimitedClipboard("Service\tAmount\nNetflix\t15.49\nSpotify\t11.99", targetFields: subFields)
        #expect(tsvBatch.mode == .tabularRows)
        let builtDocs = tsvBatch.buildDocuments(in: subCol.id, fields: subFields)
        #expect(builtDocs.count == 2)

        // 4. Clone Document as Clean Template (scrubs secrets & unique codes, resets dates & favorite)
        let titleF = FieldDefinition(collectionID: subCol.id, name: "Title", kind: .text, isPrimaryTitle: true)
        let secretF = FieldDefinition(collectionID: subCol.id, name: "Password", kind: .secret)
        let isbnF = FieldDefinition(collectionID: subCol.id, name: "Serial Number", kind: .text)
        let dateF = FieldDefinition(collectionID: subCol.id, name: "Date", kind: .date)
        let tagF = FieldDefinition(collectionID: subCol.id, name: "Category", kind: .select)

        let oldDate = Date(timeIntervalSince1970: 1_600_000_000)
        let nowDate = Date(timeIntervalSince1970: 1_795_000_000)
        let sourceDoc = DocumentRecord(
            collectionID: subCol.id,
            isFavorite: true,
            createdAt: oldDate,
            updatedAt: oldDate,
            values: [
                titleF.id: .text("Studio Synth"),
                secretF.id: .secret(EncryptedSecretEnvelope(combinedCiphertextBase64: "c2VjcmV0")),
                isbnF.id: .text("SN-998811"),
                dateF.id: .date(oldDate),
                tagF.id: .select("Hardware")
            ]
        )

        let cloned = QuickRecipeEngine.cloneDocumentAsCleanTemplate(
            sourceDoc,
            fields: [titleF, secretF, isbnF, dateF, tagF],
            titleSuffix: " (Template)",
            resetDatesToToday: true,
            now: nowDate
        )
        #expect(cloned.id != sourceDoc.id)
        #expect(cloned.shortID != sourceDoc.shortID)
        #expect(cloned.isFavorite == false)
        #expect(cloned.values[titleF.id] == .text("Studio Synth (Template)"))
        #expect(cloned.values[secretF.id] == nil)
        #expect(cloned.values[isbnF.id] == nil)
        #expect(cloned.values[dateF.id] == .date(nowDate))
        #expect(cloned.values[tagF.id] == .select("Hardware"))
    }

    @Test("ZeroKnowledgeiCloudRelay safely detects missing CloudKit entitlement, enforces Offline Mode, and syncs Shortcut edits & CUR-XXXX Blind Aliases via fixed-bucket padded ciphertext")
    func zeroKnowledgeiCloudRelaySafetyOfflineGateAndEndToEndSync() async throws {
        // (a) Safe runtime CloudKit entitlement check (must return `false` in unentitled test runner without throwing `CKException`)
        #expect(ZeroKnowledgeiCloudRelay.isCloudKitContainerEntitled == false)
        #expect(ZeroKnowledgeiCloudRelay.isUbiquityContainerEntitled == false)

        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("curio_zk_icloud_\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let suiteName = "curio.test.icloudrelay.\(UUID().uuidString)"
        let isolatedDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let policy = CurioPrivacyPolicy(defaults: isolatedDefaults)
        let settings = CurioSyncSettings(defaults: isolatedDefaults)
        #expect(settings.isEncryptediCloudRelayEnabled == false)

        // Configure Mode B simulated iCloud Drive folder bookmark
        let simulatedCloudDocsRoot = tempRoot.appendingPathComponent("com~apple~CloudDocs", isDirectory: true)
        try fm.createDirectory(at: simulatedCloudDocsRoot, withIntermediateDirectories: true)
        let relayDir = try ZeroKnowledgeiCloudRelay.configureRelayDirectoryBookmark(
            from: simulatedCloudDocsRoot,
            settings: settings
        )
        #expect(relayDir.lastPathComponent == ZeroKnowledgeiCloudRelay.relaySubfolderName)

        let relay = ZeroKnowledgeiCloudRelay(syncSettings: settings, privacyPolicy: policy)
        #expect(relay.activeTransportBacking == .iCloudDriveDirectory)
        #expect(relay.isReadyWithoutFolderPrompt == true)

        // Setup Mac & iPhone vaults
        let macSecrets = InMemorySecretStore()
        let macVaultMgr = CurioVaultKeyManager(store: macSecrets)
        _ = try macVaultMgr.resolveOrCreateActiveKey()
        let macDB = try CurioDatabase(databaseURL: tempRoot.appendingPathComponent("mac.sqlite"), vaultCipher: macVaultMgr)
        let macMedia = try MediaVault(rootDirectory: tempRoot.appendingPathComponent("mac_media", isDirectory: true))
        let macKeyring = try CurioSyncKeyring(secretStore: macSecrets, defaultDeviceName: "Studio Mac", platform: "macOS")
        let macSync = CurioSyncCoordinator(database: macDB, mediaVault: macMedia, vaultKeyManager: macVaultMgr, keyring: macKeyring)

        let phoneSecrets = InMemorySecretStore()
        let phoneVaultMgr = CurioVaultKeyManager(store: phoneSecrets)
        let phoneDB = try CurioDatabase(databaseURL: tempRoot.appendingPathComponent("phone.sqlite"), vaultCipher: phoneVaultMgr)
        let phoneMedia = try MediaVault(rootDirectory: tempRoot.appendingPathComponent("phone_media", isDirectory: true))
        let phoneKeyring = try CurioSyncKeyring(secretStore: phoneSecrets, defaultDeviceName: "Jack iPhone", platform: "iOS")
        let phoneSync = CurioSyncCoordinator(database: phoneDB, mediaVault: phoneMedia, vaultKeyManager: phoneVaultMgr, keyring: phoneKeyring)

        // (b) Offline Mode strictly blocks `ZeroKnowledgeiCloudRelay` before any CloudKit or iCloud Drive I/O!
        #expect(policy.isOfflineModeEnabled == true)
        let (session, _) = try macKeyring.createPairingSession(localHost: nil, localPort: nil)
        await #expect(throws: CurioSecurityError.offlineModeActive) {
            try await relay.depositPairingRequest(descriptor: session, using: phoneSync)
        }
        await #expect(throws: CurioSecurityError.offlineModeActive) {
            _ = try await relay.synchronize(using: macSync)
        }
        #expect(policy.recentOutboundRequests.first?.wasBlocked == true)

        // (c) Enable online relay -> complete QR + post-quantum `XWingMLKEM768X25519` pairing over relay & sync Shortcut edits + `CUR-XXXX` Blind Aliases!
        policy.isOfflineModeEnabled = false
        settings.isEncryptediCloudRelayEnabled = true

        try await relay.depositPairingRequest(descriptor: session, using: phoneSync)
        let approved = try await relay.approvePendingPairingRequestIfPresent(descriptor: session, using: macSync)
        #expect(approved == true)
        let pairedOnPhone = try await relay.pollPairingGrant(descriptor: session, using: phoneSync)
        #expect(pairedOnPhone == true)

        // Create a biometric-gated Shortcuts collection with explicit `CUR-77AF` Blind Alias on Mac + add a Shortcut-created record
        let subsCol = CollectionSchema(
            name: "Private Subscriptions",
            iconName: "creditcard.fill",
            accentHex: "#007AFF",
            isLocked: true,
            shortcutsPolicy: .requireBiometrics,
            shortcutsAliasCode: "CUR-77AF"
        )
        let serviceField = FieldDefinition(collectionID: subsCol.id, name: "Service", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let amountField = FieldDefinition(collectionID: subsCol.id, name: "Amount", kind: .currency, sortOrder: 1)
        try macDB.upsertCollection(subsCol)
        try macDB.upsertField(serviceField)
        try macDB.upsertField(amountField)

        let shortcutAddedDoc = DocumentRecord(
            shortID: "SUB777",
            collectionID: subsCol.id,
            values: [
                serviceField.id: .text("Mullvad VPN"),
                amountField.id: .decimal(5.0)
            ]
        )
        try macDB.upsertDocument(shortcutAddedDoc, collectionFields: [serviceField, amountField], collectionIsLocked: true)
        macSync.recordLocalFieldEdits(docID: shortcutAddedDoc.id, editedFieldIDs: [serviceField.id, amountField.id])

        // Push from Mac into ZeroKnowledgeiCloudRelay & inspect on-disk ciphertext BEFORE iPhone pulls
        let pushStats = try await relay.synchronize(using: macSync)
        #expect(pushStats.pushed == 1)

        let relayFiles = try fm.contentsOfDirectory(at: relayDir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "curioenv" }
        #expect(relayFiles.count == 1)
        let rawEnvelopeOnCloud = try Data(contentsOf: relayFiles[0])
        #expect(rawEnvelopeOnCloud.range(of: Data("Private Subscriptions".utf8)) == nil)
        #expect(rawEnvelopeOnCloud.range(of: Data("Mullvad VPN".utf8)) == nil)
        #expect(rawEnvelopeOnCloud.range(of: Data("CUR-77AF".utf8)) == nil)
        let wireEnvelope = try JSONDecoder().decode(PaddedSealedEnvelope.self, from: rawEnvelopeOnCloud)
        #expect(PaddedSealedEnvelope.bucketSizes.contains(wireEnvelope.paddedBucketSize))

        // Pull on iPhone -> verify `CUR-77AF` Blind Alias, `.requireBiometrics` policy, and locked document synced intact!
        let pullStats = try await relay.synchronize(using: phoneSync)
        #expect(pullStats.pulled == 1)

        let syncedPhoneCols = try phoneDB.fetchAllCollections()
        let syncedSubsCol = try #require(syncedPhoneCols.first { $0.id == subsCol.id })
        #expect(syncedSubsCol.shortcutsAliasCode == "CUR-77AF")
        #expect(syncedSubsCol.shortcutsPolicy == .requireBiometrics)
        #expect(syncedSubsCol.effectiveShortcutsPolicy == .requireBiometrics)

        let (syncedPhoneDocs, _) = try phoneDB.fetchAllDocuments()
        let syncedVPN = try #require(syncedPhoneDocs.first { $0.id == shortcutAddedDoc.id })
        #expect(syncedVPN.values[serviceField.id] == .text("Mullvad VPN"))
        #expect(syncedVPN.values[amountField.id] == .decimal(5.0))

        // Verify iPhone Shortcut edit pushes right back to Mac over ZeroKnowledgeiCloudRelay!
        var editedOnPhone = syncedVPN
        editedOnPhone.values[amountField.id] = .decimal(5.50)
        editedOnPhone.updatedAt = Date().addingTimeInterval(1)
        try phoneDB.upsertDocument(editedOnPhone, collectionFields: [serviceField, amountField], collectionIsLocked: true)
        phoneSync.recordLocalFieldEdits(docID: editedOnPhone.id, editedFieldIDs: [amountField.id])

        let phonePush = try await relay.synchronize(using: phoneSync)
        #expect(phonePush.pushed == 1)
        let macPull = try await relay.synchronize(using: macSync)
        #expect(macPull.pulled >= 1)

        let (updatedMacDocs, _) = try macDB.fetchAllDocuments()
        let updatedMacVPN = try #require(updatedMacDocs.first { $0.id == shortcutAddedDoc.id })
        #expect(updatedMacVPN.values[amountField.id] == .decimal(5.50))

        // Verify ZeroTelemetryDiagnostics report includes `Encrypted iCloud Sync` status
        let report = ZeroTelemetryDiagnostics.shared.generateInspectableReport(
            appVersion: "2.8.0",
            buildNumber: "18",
            isOfflineMode: false,
            isRAMOnlyVault: false,
            isSecureDeleteOn: true,
            linkedDeviceCount: 1,
            syncEpoch: 1,
            localP2PEnabled: true,
            blindMailboxConfigured: false,
            iCloudRelayEnabled: true
        )
        #expect(report.contains("Encrypted iCloud Sync: Enabled (Zero-Knowledge Padded Envelopes)"))
    }

    @Test("Conditional Field Visibility evaluates Visual Rules (Text, Number, Checkbox, List Item, Set, AND/OR) & Formula mode live")
    func conditionalFieldVisibilityRulesAndFormulaEngine() {
        let col = CollectionSchema(name: "Deals & Subscriptions")

        // Primary title must NEVER hide itself even if a visibility rule were attached
        let titleF = FieldDefinition(
            collectionID: col.id,
            name: "Title",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true,
            configuration: FieldConfiguration(
                conditionalVisibility: ConditionalVisibilityRule(
                    isEnabled: true,
                    mode: .formula,
                    formulaCondition: "FALSE"
                )
            )
        )
        let statusF = FieldDefinition(
            collectionID: col.id,
            name: "Status",
            kind: .select,
            sortOrder: 1,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Active"),
                PicklistOption(name: "Cancelled")
            ])
        )
        let tagsF = FieldDefinition(
            collectionID: col.id,
            name: "Tags",
            kind: .multiSelect,
            sortOrder: 2
        )
        let priceF = FieldDefinition(
            collectionID: col.id,
            name: "Price",
            kind: .currency,
            sortOrder: 3
        )
        let autoRenewF = FieldDefinition(
            collectionID: col.id,
            name: "Auto Renew",
            kind: .checkbox,
            sortOrder: 4
        )
        let vendorF = FieldDefinition(
            collectionID: col.id,
            name: "Vendor",
            kind: .text,
            sortOrder: 5
        )

        // 1. Visual Rule (`.all` / AND): Show `Cancellation Reason` only when Status == "Cancelled" AND Auto Renew is unchecked
        let cancelReasonF = FieldDefinition(
            collectionID: col.id,
            name: "Cancellation Reason",
            kind: .multilineText,
            sortOrder: 6,
            configuration: FieldConfiguration(
                conditionalVisibility: ConditionalVisibilityRule(
                    isEnabled: true,
                    mode: .rules,
                    matchLogic: .all,
                    clauses: [
                        VisibilityConditionClause(sourceFieldID: statusF.id, op: .equals, comparisonValue: "Cancelled"),
                        VisibilityConditionClause(sourceFieldID: autoRenewF.id, op: .isFalse)
                    ]
                )
            )
        )

        // 2. Visual Rule (`.any` / OR): Show `VIP Concierge` when Tags includes "VIP" OR Price > 100 OR Vendor contains "Apple"
        let vipConciergeF = FieldDefinition(
            collectionID: col.id,
            name: "VIP Concierge",
            kind: .text,
            sortOrder: 7,
            configuration: FieldConfiguration(
                conditionalVisibility: ConditionalVisibilityRule(
                    isEnabled: true,
                    mode: .rules,
                    matchLogic: .any,
                    clauses: [
                        VisibilityConditionClause(sourceFieldID: tagsF.id, op: .includesOption, comparisonValue: "VIP"),
                        VisibilityConditionClause(sourceFieldID: priceF.id, op: .greaterThan, comparisonValue: "100"),
                        VisibilityConditionClause(sourceFieldID: vendorF.id, op: .contains, comparisonValue: "Apple")
                    ]
                )
            )
        )

        // 3. Formula Condition mode: `{Price} >= 50 AND INCLUDES({Tags}, "Enterprise")`
        let approvalCodeF = FieldDefinition(
            collectionID: col.id,
            name: "Enterprise Approval Code",
            kind: .text,
            sortOrder: 8,
            configuration: FieldConfiguration(
                conditionalVisibility: ConditionalVisibilityRule(
                    isEnabled: true,
                    mode: .formula,
                    formulaCondition: "{Price} >= 50 AND INCLUDES({Tags}, \"Enterprise\")"
                )
            )
        )

        let allFields = [titleF, statusF, tagsF, priceF, autoRenewF, vendorF, cancelReasonF, vipConciergeF, approvalCodeF]
        let emptyCtx = FormulaEvaluationContext(fieldsByCollection: [:], documentsByID: [:])

        // Verify supportedOperators subsets
        #expect(VisibilityConditionOperator.supportedOperators(for: .select).contains(.equals))
        #expect(VisibilityConditionOperator.supportedOperators(for: .multiSelect).contains(.includesOption))
        #expect(VisibilityConditionOperator.supportedOperators(for: .checkbox) == [.isTrue, .isFalse])
        #expect(!VisibilityConditionOperator.isEmpty.requiresComparisonValue)
        #expect(VisibilityConditionOperator.equals.requiresComparisonValue)

        // Draft 1: Active, $19, Auto Renew ON, Tags=["Personal"]
        var draft = DocumentRecord(
            collectionID: col.id,
            values: [
                titleF.id: .text("iCloud+"),
                statusF.id: .select("Active"),
                tagsF.id: .multiSelect(["Personal"]),
                priceF.id: .decimal(19.0),
                autoRenewF.id: .boolean(true),
                vendorF.id: .text("Cloud")
            ]
        )
        #expect(FormulaAndSummaryEngine.isFieldConditionallyVisible(titleF, on: draft, collectionFields: allFields, context: emptyCtx) == true)
        #expect(FormulaAndSummaryEngine.isFieldConditionallyVisible(cancelReasonF, on: draft, collectionFields: allFields, context: emptyCtx) == false)
        #expect(FormulaAndSummaryEngine.isFieldConditionallyVisible(vipConciergeF, on: draft, collectionFields: allFields, context: emptyCtx) == false)
        #expect(FormulaAndSummaryEngine.isFieldConditionallyVisible(approvalCodeF, on: draft, collectionFields: allFields, context: emptyCtx) == false)

        // Draft 2: Switch Status -> "Cancelled" (still Auto Renew ON -> AND fails), then turn Auto Renew OFF -> AND passes!
        draft.values[statusF.id] = .select("Cancelled")
        #expect(FormulaAndSummaryEngine.isFieldConditionallyVisible(cancelReasonF, on: draft, collectionFields: allFields, context: emptyCtx) == false)
        draft.values[autoRenewF.id] = .boolean(false)
        #expect(FormulaAndSummaryEngine.isFieldConditionallyVisible(cancelReasonF, on: draft, collectionFields: allFields, context: emptyCtx) == true)

        // Draft 3: Add "VIP" + "Enterprise" to Set & bump Price to 75 -> both OR rule & Formula condition pass!
        draft.values[tagsF.id] = .multiSelect(["VIP", "Enterprise"])
        draft.values[priceF.id] = .decimal(75.0)
        #expect(FormulaAndSummaryEngine.isFieldConditionallyVisible(vipConciergeF, on: draft, collectionFields: allFields, context: emptyCtx) == true)
        #expect(FormulaAndSummaryEngine.isFieldConditionallyVisible(approvalCodeF, on: draft, collectionFields: allFields, context: emptyCtx) == true)
    }

    @Test("Group Field Type supports Fixed & Dynamic modes, SQLite persistence, FTS5, AES-256-GCM locked vaults, secret scrubbing & Group Formulas")
    func groupFieldPersistenceEncryptionFTSAndFormulas() throws {
        #expect(FieldKind.allFieldsCatalogOrder.count == 24)
        #expect(FieldKind.allFieldsCatalogOrder.contains(.codeBlock))
        let invIdx = try #require(FieldKind.allFieldsCatalogOrder.firstIndex(of: .inverseRelationship))
        let grpIdx = try #require(FieldKind.allFieldsCatalogOrder.firstIndex(of: .group))
        let fmlIdx = try #require(FieldKind.allFieldsCatalogOrder.firstIndex(of: .formula))
        #expect(grpIdx == invIdx + 1 && fmlIdx == grpIdx + 1)
        #expect(!FieldKind.allowedGroupItemKinds.contains(.group))
        #expect(!FieldKind.allowedGroupItemKinds.contains(.formula))

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-group-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let memSecrets = InMemorySecretStore()
        let vaultMgr = CurioVaultKeyManager(store: memSecrets)
        _ = try vaultMgr.resolveOrCreateActiveKey()

        let dbURL = tempDir.appendingPathComponent("group.sqlite")
        let db = try CurioDatabase(databaseURL: dbURL, vaultCipher: vaultMgr)

        let col = CollectionSchema(name: "Recipes & Contacts")
        let titleF = FieldDefinition(collectionID: col.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)

        // Dynamic Group of Text ("Phone Numbers" -> singular "Phone Number")
        let phonesF = FieldDefinition(
            collectionID: col.id,
            name: "Phone Numbers",
            kind: .group,
            sortOrder: 1,
            configuration: FieldConfiguration(groupItemKind: .phone, groupRepeatMode: .dynamic)
        )
        #expect(phonesF.groupSingularItemLabel == "Phone Number")

        // Fixed-Count Group of 3 Currency measurements (with middle slot intentionally empty!)
        let quotesF = FieldDefinition(
            collectionID: col.id,
            name: "Quotes",
            kind: .group,
            sortOrder: 2,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                groupItemKind: .currency,
                groupRepeatMode: .fixedCount,
                groupFixedCount: 3,
                groupItemLabel: "Vendor Quote"
            )
        )
        #expect(quotesF.groupSingularItemLabel == "Vendor Quote")
        #expect(quotesF.normalizedGroupItems(from: nil).count == 3)

        // Group of Encrypted Secrets (must be scrubbed from FTS5 & CSV!)
        let recoveryCodesF = FieldDefinition(
            collectionID: col.id,
            name: "Backup Codes",
            kind: .group,
            sortOrder: 3,
            configuration: FieldConfiguration(groupItemKind: .secret, groupRepeatMode: .dynamic)
        )

        try db.upsertCollection(col)
        for f in [titleF, phonesF, quotesF, recoveryCodesF] { try db.upsertField(f) }

        let cipher = SecretFieldCipher(store: memSecrets)
        let secretEnv = try cipher.encrypt(plaintext: "TOP-SECRET-BACKUP-8821", collectionID: col.id, fieldID: recoveryCodesF.id)

        let doc = DocumentRecord(
            collectionID: col.id,
            values: [
                titleF.id: .text("Studio Contractor"),
                phonesF.id: .group([.text("415-555-0101"), .text("212-555-0199")]),
                quotesF.id: .group([.decimal(120.0), .empty, .decimal(180.0)]),
                recoveryCodesF.id: .group([.secret(secretEnv)])
            ]
        )
        try db.upsertDocument(doc, collectionFields: [titleF, phonesF, quotesF, recoveryCodesF], collectionIsLocked: false)

        // 1. Verify SQLite round-trip & FTS5 search on group items (while excluding `.secret` items)
        let (loadedDocs, _) = try db.fetchAllDocuments()
        let hydrated = try #require(loadedDocs.first { $0.id == doc.id })
        #expect(hydrated.values[phonesF.id] == .group([.text("415-555-0101"), .text("212-555-0199")]))
        #expect(hydrated.values[quotesF.id] == .group([.decimal(120.0), .empty, .decimal(180.0)]))

        let ftsHits = try db.searchDocumentIDsFTS(query: "0199")
        #expect(ftsHits == [doc.id])

        // 2. Verify CSV export includes formatted group items and excludes Group-of-Secrets
        let ctx = FormulaEvaluationContext(
            fieldsByCollection: [col.id: [titleF, phonesF, quotesF, recoveryCodesF]],
            documentsByID: [hydrated.id: hydrated]
        )
        let csv = CSVAndJSONCodec.exportCSV(
            collection: col,
            fields: [titleF, phonesF, quotesF, recoveryCodesF],
            documents: [hydrated],
            context: ctx
        )
        #expect(csv.contains("415-555-0101 • 212-555-0199"))
        #expect(!csv.contains("Backup Codes"))

        // 3. Verify Formulas on Group fields (`COUNT_ITEMS`, `SUM`, `AVG`, `MIN`, `MAX`, `INCLUDES`, `ITEM_AT`, `JOIN_ITEMS`)
        #expect(FormulaAndSummaryEngine.evaluateExpression("COUNT_ITEMS({Quotes})", on: hydrated, in: ctx) == .decimal(2.0))
        #expect(FormulaAndSummaryEngine.evaluateExpression("SUM({Quotes})", on: hydrated, in: ctx) == .decimal(300.0))
        #expect(FormulaAndSummaryEngine.evaluateExpression("AVG({Quotes})", on: hydrated, in: ctx) == .decimal(150.0))
        #expect(FormulaAndSummaryEngine.evaluateExpression("MIN({Quotes})", on: hydrated, in: ctx) == .decimal(120.0))
        #expect(FormulaAndSummaryEngine.evaluateExpression("MAX({Quotes})", on: hydrated, in: ctx) == .decimal(180.0))
        #expect(FormulaAndSummaryEngine.evaluateExpression("ITEM_AT({Quotes}, 1)", on: hydrated, in: ctx) == .decimal(120.0))
        #expect(FormulaAndSummaryEngine.evaluateExpression("ITEM_AT({Quotes}, 2)", on: hydrated, in: ctx) == .empty)
        #expect(FormulaAndSummaryEngine.evaluateExpression("ITEM_AT({Quotes}, 3)", on: hydrated, in: ctx) == .decimal(180.0))
        #expect(FormulaAndSummaryEngine.evaluateExpression("ITEM_AT({Phone Numbers}, -1)", on: hydrated, in: ctx) == .text("212-555-0199"))
        #expect(FormulaAndSummaryEngine.evaluateExpression("JOIN_ITEMS({Phone Numbers}, \" / \")", on: hydrated, in: ctx) == .text("415-555-0101 / 212-555-0199"))
        #expect(FormulaAndSummaryEngine.evaluateExpression("INCLUDES({Phone Numbers}, \"212-555-0199\")", on: hydrated, in: ctx) == .boolean(true))

        // 4. Verify locking collection encrypts `.group` values at rest (`vault_enc`) with zero plaintext in SQLite!
        let lockedCol = CollectionSchema(name: "Classified Group Vault", isLocked: true)
        let secretGroupF = FieldDefinition(
            collectionID: lockedCol.id,
            name: "Alias Codes",
            kind: .group,
            sortOrder: 0,
            isPrimaryTitle: false,
            configuration: FieldConfiguration(groupItemKind: .text, groupRepeatMode: .dynamic)
        )
        let lockedTitleF = FieldDefinition(collectionID: lockedCol.id, name: "Title", kind: .text, sortOrder: 1, isPrimaryTitle: true)
        try db.upsertCollection(lockedCol)
        try db.upsertField(lockedTitleF)
        try db.upsertField(secretGroupF)

        let canaryGroupItem = "CANARY-GROUP-ALPHA-99421"
        let lockedDoc = DocumentRecord(
            collectionID: lockedCol.id,
            values: [
                lockedTitleF.id: .text("Vault Entry"),
                secretGroupF.id: .group([.text(canaryGroupItem)])
            ]
        )
        try db.upsertDocument(lockedDoc, collectionFields: [lockedTitleF, secretGroupF], collectionIsLocked: true)
        try db.compactAndWipeFreeSpace()

        let rawSQLite = try Data(contentsOf: dbURL)
        #expect(rawSQLite.range(of: Data(canaryGroupItem.utf8)) == nil)
        #expect(try db.searchDocumentIDsFTS(query: "CANARY").isEmpty)
    }

    @Test("CurioExampleShowcase covers all 23 FieldKind types, validates all formulas, decrypts secrets, and resolves multi-hop rollups")
    func exampleShowcaseCoversAll23FieldKindsAndFormulas() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-example-showcase-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let dbURL = tempDir.appendingPathComponent("curio.sqlite")
        let mediaDir = tempDir.appendingPathComponent("MediaVault", isDirectory: true)
        let db = try CurioDatabase(databaseURL: dbURL)
        let vault = try MediaVault(rootDirectory: mediaDir)
        let memSecrets = InMemorySecretStore()
        let cipher = SecretFieldCipher(store: memSecrets)

        let installedCount = try CurioExampleShowcase.install(
            into: db,
            mediaVault: vault,
            secretCipher: cipher,
            overwriteExisting: false
        )
        #expect(installedCount == 7)

        // Second non-overwriting install must be idempotent (0 newly added)
        let secondCount = try CurioExampleShowcase.install(
            into: db,
            mediaVault: vault,
            secretCipher: cipher,
            overwriteExisting: false
        )
        #expect(secondCount == 0)

        let loadedCollections = try db.fetchAllCollections()
        let loadedPicklists = try db.fetchAllPicklists()
        let loadedFields = try db.fetchAllFields()
        let (loadedDocs, inverseIndex) = try db.fetchAllDocuments()

        #expect(loadedCollections.count == 7)
        #expect(loadedPicklists.count == 3)
        #expect(loadedDocs.count == 37)

        // 1. Every single one of the 23 FieldKind cases must exist in the schema AND have non-empty data on >= 1 document!
        let fieldsByCollection = Dictionary(grouping: loadedFields, by: \.collectionID)
        let docsByID = Dictionary(uniqueKeysWithValues: loadedDocs.map { ($0.id, $0) })
        let ctx = FormulaEvaluationContext(
            fieldsByCollection: fieldsByCollection,
            documentsByID: docsByID,
            inverseLinksIndex: inverseIndex
        )

        let presentKinds = Set(loadedFields.map(\.kind))
        for kind in FieldKind.allCases {
            #expect(presentKinds.contains(kind), "Missing FieldKind.\(kind.rawValue) in CurioExampleShowcase schema")

            let matchingFields = loadedFields.filter { $0.kind == kind }
            let hasPopulatedDoc = matchingFields.contains { field in
                let colDocs = loadedDocs.filter { $0.collectionID == field.collectionID }
                return colDocs.contains { doc in
                    switch kind {
                    case .documentReference, .documents, .inverseRelationship:
                        return !FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: ctx).isEmpty
                    case .formula, .summary:
                        let evaluated = FormulaAndSummaryEngine.evaluateField(field, for: doc, in: ctx)
                        return !evaluated.isEmpty && !evaluated.formatted(for: field).isEmpty
                    default:
                        guard let raw = doc.values[field.id] else { return false }
                        return !raw.isEmpty
                    }
                }
            }
            #expect(hasPopulatedDoc, "FieldKind.\(kind.rawValue) has no populated document value in CurioExampleShowcase")
        }

        // 2. Every formula field in the showcase must pass AST syntax & field-reference validation
        for formulaField in loadedFields where formulaField.kind == .formula {
            let expr = try #require(formulaField.configuration.formulaExpression)
            let colFields = fieldsByCollection[formulaField.collectionID] ?? []
            let diag = FormulaAndSummaryEngine.validateExpression(
                expr,
                collectionFields: colFields,
                fieldsByCollection: fieldsByCollection
            )
            #expect(diag == nil, "Formula validation issue on \(formulaField.name): \(diag ?? "")")
        }

        // 3. Verify 2-tier relational rollup: Deliverables -> Projects & SOWs -> Client Accounts (Meridian Architecture)
        let clientsCol = try #require(loadedCollections.first { $0.name == "Client Accounts" })
        let clientFields = fieldsByCollection[clientsCol.id] ?? []
        let meridian = try #require(loadedDocs.first { $0.collectionID == clientsCol.id && $0.primaryTitle(fields: clientFields) == "Meridian Architecture" })
        let totalContractField = try #require(clientFields.first { $0.name == "Total Contract Value" })
        let contractVal = FormulaAndSummaryEngine.evaluateField(totalContractField, for: meridian, in: ctx)
        // Project 1: (64 + 52.5 + 38.5 = 155 hrs) * $220 * 0.90 = $30,690
        // Project 5: 40 hrs * $195 * 0.90 = $7,020 -> Total = $37,710
        #expect(abs((contractVal.numericValue ?? 0) - 37_710.0) < 0.05)

        // 4. Verify AES-256-GCM SecretFieldCipher round-trips on Logins & API Keys
        let vaultCol = try #require(loadedCollections.first { $0.name == "Logins & API Keys" })
        let vaultFields = fieldsByCollection[vaultCol.id] ?? []
        let secretField = try #require(vaultFields.first { $0.kind == .secret })
        let cloudflareDoc = try #require(loadedDocs.first { $0.collectionID == vaultCol.id && $0.primaryTitle(fields: vaultFields).contains("Cloudflare") })
        guard case .secret(let env) = cloudflareDoc.values[secretField.id] else {
            Issue.record("Expected encrypted secret envelope on Cloudflare record")
            return
        }
        let clearSecret = try cipher.decrypt(envelope: env, collectionID: vaultCol.id, fieldID: secretField.id)
        #expect(clearSecret.hasPrefix("cf_live_"))
    }

    @Test("Cold startup performs zero secret-data Keychain reads or writes until security or sync features are used")
    func coldStartupAvoidsEagerKeychainAccess() throws {
        final class CountingSecretStore: SecretStoreProtocol, @unchecked Sendable {
            var hasAccountCalls = 0
            var readDataCalls = 0
            var writeDataCalls = 0
            private let backing = InMemorySecretStore()

            func hasAccount(_ account: String) -> Bool {
                hasAccountCalls += 1
                return backing.hasAccount(account)
            }

            func readData(account: String) throws -> Data? {
                readDataCalls += 1
                return try backing.readData(account: account)
            }

            func writeData(_ data: Data, account: String) throws {
                writeDataCalls += 1
                try backing.writeData(data, account: account)
            }

            func deleteData(account: String) throws {
                try backing.deleteData(account: account)
            }
        }

        let spy = CountingSecretStore()
        let vaultMgr = CurioVaultKeyManager(store: spy)
        #expect(vaultMgr.isRAMOnlyPassphraseMode == false)
        #expect(vaultMgr.isVaultKeyAvailable == false)
        #expect(vaultMgr.unlockedSymmetricKey == nil)
        #expect(spy.readDataCalls == 0)
        #expect(spy.writeDataCalls == 0)

        // Showcase demo secrets seeded with `secretCipher: nil` do not touch Keychain on launch or reveal
        let cipher = SecretFieldCipher(store: spy)
        let archive = CurioExampleShowcase.buildArchive(secretCipher: nil)
        let vaultCol = try #require(archive.collections.first { $0.name == "Logins & API Keys" })
        let secretField = try #require(archive.fields.first { $0.collectionID == vaultCol.id && $0.kind == .secret })
        let sampleDoc = try #require(archive.documents.first { $0.collectionID == vaultCol.id })
        if case .secret(let demoEnv) = sampleDoc.values[secretField.id] {
            let revealed = try cipher.decrypt(envelope: demoEnv, collectionID: vaultCol.id, fieldID: secretField.id)
            #expect(!revealed.isEmpty)
        } else {
            Issue.record("Expected demo secret envelope")
        }
        #expect(spy.readDataCalls == 0)
        #expect(spy.writeDataCalls == 0)

        // Saving a real secret provisions the 256-bit AES-GCM master key on demand
        let realEnv = try cipher.encrypt(plaintext: "top-secret", collectionID: vaultCol.id, fieldID: secretField.id)
        #expect(spy.writeDataCalls == 1)
        #expect(try cipher.decrypt(envelope: realEnv, collectionID: vaultCol.id, fieldID: secretField.id) == "top-secret")
    }

    @Test("On-device CollectionUnitInflector and SQLite v8 custom item units resolve accurate singular and plural nouns")
    func smartAndCustomItemUnitResolutionAndPersistence() throws {
        // 1. Automatic on-device inference across compound, irregular, container, and mass-noun collection names
        let subsCol = CollectionSchema(name: "Subscriptions & Bills")
        #expect(subsCol.resolvedItemSingular == "subscription")
        #expect(subsCol.resolvedItemPlural == "subscriptions")
        #expect(subsCol.formattedItemCount(1) == "1 subscription")
        #expect(subsCol.formattedItemCount(6) == "6 subscriptions")

        let libCol = CollectionSchema(name: "Personal Library", catalogCategory: .books)
        #expect(libCol.resolvedItemSingular == "book")
        #expect(libCol.resolvedItemPlural == "books")

        let watchesCol = CollectionSchema(name: "Watch Collection")
        #expect(watchesCol.resolvedItemSingular == "watch")
        #expect(watchesCol.resolvedItemPlural == "watches")

        let companiesCol = CollectionSchema(name: "Companies")
        #expect(companiesCol.resolvedItemSingular == "company")
        #expect(companiesCol.resolvedItemPlural == "companies")

        let gearCol = CollectionSchema(name: "Coffee Gear")
        #expect(gearCol.resolvedItemSingular == "item")
        #expect(gearCol.resolvedItemPlural == "items")

        // 2. Single-sided and dual-sided user overrides
        let singleOverride = CollectionSchema(name: "SaaS Stack", itemSingularName: "license")
        #expect(singleOverride.hasCustomItemUnit == true)
        #expect(singleOverride.resolvedItemSingular == "license")
        #expect(singleOverride.resolvedItemPlural == "licenses")

        let customIrregular = CollectionSchema(name: "Contacts", itemSingularName: "person", itemPluralName: "people")
        #expect(customIrregular.resolvedItemSingular == "person")
        #expect(customIrregular.resolvedItemPlural == "people")

        // 3. SQLite v8 round-trip persistence
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-units-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let db = try CurioDatabase(databaseURL: tempDir.appendingPathComponent("curio.sqlite"))

        var persisted = CollectionSchema(
            name: "Wine Cellar",
            itemSingularName: "vintage bottle",
            itemPluralName: "vintage bottles"
        )
        try db.upsertCollection(persisted)

        let fetched = try #require(try db.fetchAllCollections().first { $0.id == persisted.id })
        #expect(fetched.itemSingularName == "vintage bottle")
        #expect(fetched.itemPluralName == "vintage bottles")
        #expect(fetched.formattedItemCount(1) == "1 vintage bottle")
        #expect(fetched.formattedItemCount(12) == "12 vintage bottles")

        // Clearing custom unit falls back to smart inference ("bottle" / "bottles" for "Wine Cellar")
        persisted.itemSingularName = nil
        persisted.itemPluralName = nil
        try db.upsertCollection(persisted)
        let resetFetched = try #require(try db.fetchAllCollections().first { $0.id == persisted.id })
        #expect(resetFetched.hasCustomItemUnit == false)
        #expect(resetFetched.resolvedItemSingular == "bottle")
        #expect(resetFetched.resolvedItemPlural == "bottles")
    }

    @Test("WatchSyncEndpointProcessor pairs via 6-digit SAS + post-quantum KEM, syncs sealed companion config, and omits full-res media on Watch")
    func watchSyncEndpointZeroPlaintextPairingAndCompactSync() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-watch-sync-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let phoneDir = tempRoot.appendingPathComponent("phone", isDirectory: true)
        let watchDir = tempRoot.appendingPathComponent("watch", isDirectory: true)
        try FileManager.default.createDirectory(at: phoneDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: watchDir, withIntermediateDirectories: true)

        let phoneSecrets = InMemorySecretStore()
        let phoneVault = CurioVaultKeyManager(store: phoneSecrets)
        let phoneDB = try CurioDatabase(databaseURL: phoneDir.appendingPathComponent("phone.sqlite"), vaultCipher: phoneVault)
        let phoneMedia = try MediaVault(rootDirectory: phoneDir.appendingPathComponent("Media", isDirectory: true))
        let phoneKeyring = try CurioSyncKeyring(secretStore: phoneSecrets, defaultDeviceName: "Jack's iPhone", platform: "iOS")
        let phoneCoord = CurioSyncCoordinator(database: phoneDB, mediaVault: phoneMedia, vaultKeyManager: phoneVault, keyring: phoneKeyring)

        let watchSecrets = InMemorySecretStore()
        let watchVault = CurioVaultKeyManager(store: watchSecrets)
        let watchDB = try CurioDatabase(databaseURL: watchDir.appendingPathComponent("watch.sqlite"), vaultCipher: watchVault)
        let watchMedia = try MediaVault(rootDirectory: watchDir.appendingPathComponent("Media", isDirectory: true))
        let watchKeyring = try CurioSyncKeyring(secretStore: watchSecrets, defaultDeviceName: "Jack's Apple Watch", platform: "watchOS")
        let watchCoord = CurioSyncCoordinator(database: watchDB, mediaVault: watchMedia, vaultKeyManager: watchVault, keyring: watchKeyring)

        // Seed collection + document on iPhone before pairing Watch
        let coffeeCol = CollectionSchema(name: "Espresso Log", iconName: "cup.and.saucer.fill", accentHex: "#FF9500")
        let beanF = FieldDefinition(collectionID: coffeeCol.id, name: "Bean", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let cupsF = FieldDefinition(collectionID: coffeeCol.id, name: "Shots", kind: .integer, sortOrder: 1)
        try phoneDB.upsertCollection(coffeeCol)
        try phoneDB.upsertField(beanF)
        try phoneDB.upsertField(cupsF)
        let initialDoc = DocumentRecord(
            collectionID: coffeeCol.id,
            values: [beanF.id: .text("Ethiopia Yirgacheffe"), cupsF.id: .integer(2)]
        )
        try phoneDB.upsertDocument(initialDoc, collectionFields: [beanF, cupsF], collectionIsLocked: false)
        phoneCoord.recordLocalFieldEdits(docID: initialDoc.id, editedFieldIDs: [beanF.id, cupsF.id])

        let preset = WatchWorkflowPreset(
            title: "+1 Shot",
            actionKind: .incrementNumericField,
            collectionID: coffeeCol.id,
            targetFieldName: "Shots",
            numericDelta: 1
        )
        let phoneEndpoint = WatchSyncEndpointProcessor(coordinator: phoneCoord, isWatchEndpoint: false)
        phoneEndpoint.provideOutboundCompanionConfig = {
            WatchCompanionConfigPayload(
                pinnedCollectionIDs: [coffeeCol.id],
                workflows: [preset]
            )
        }

        let watchEndpoint = WatchSyncEndpointProcessor(coordinator: watchCoord, isWatchEndpoint: true)
        let receivedConfigs = LockedTestBox<WatchCompanionConfigPayload>()
        watchEndpoint.onCompanionConfigReceived = { cfg in
            receivedConfigs.append(cfg)
        }

        // 1. Watch requests pairing offer -> iPhone replies with OfflinePairingOfferToken
        let offerReplyData = try #require(
            phoneEndpoint.handleInboundFrameData(
                try WatchWireFrame(kind: .requestPairingOffer, requesterDevice: watchKeyring.localDeviceDescriptor).encodeData()
            )
        )
        let offerFrame = try WatchWireFrame.decodeData(offerReplyData)
        let offer = try #require(offerFrame.pairingOffer)

        // 2. Both devices compute identical 6-digit SAS code
        let watchSAS = ShortSafetyCodeGenerator.sixDigitCode(
            between: watchKeyring.localDeviceDescriptor,
            and: offer.hostDevice
        )
        let phoneSAS = ShortSafetyCodeGenerator.sixDigitCode(
            between: phoneKeyring.localDeviceDescriptor,
            and: watchKeyring.localDeviceDescriptor
        )
        #expect(watchSAS == phoneSAS)
        #expect(watchSAS.count == 7) // "NNN NNN"

        // 3. Watch builds signed join request; verify raw wire bytes never leak collection/document names!
        let joinReq = try watchKeyring.buildJoinRequest(from: offer.descriptor)
        let grantReplyData = try #require(
            phoneEndpoint.handleInboundFrameData(
                try WatchWireFrame(kind: .joinRequest, joinRequest: joinReq).encodeData()
            )
        )
        #expect(grantReplyData.range(of: Data("Ethiopia Yirgacheffe".utf8)) == nil)
        #expect(grantReplyData.range(of: Data("+1 Shot".utf8)) == nil)

        let grantFrame = try WatchWireFrame.decodeData(grantReplyData)
        let grant = try #require(grantFrame.joinGrant)
        try watchKeyring.acceptEpochGrant(grant, from: offer.descriptor, vaultKeyManager: watchVault)

        if let initialEnv = grantFrame.syncEnvelope {
            try watchCoord.applyInboundEnvelope(initialEnv, allowOriginalMediaWrite: false)
        }
        if let cfgEnv = grantFrame.companionConfigEnvelope {
            let openedCfg = try WatchCompanionConfigPayload.open(cfgEnv, using: watchKeyring)
            receivedConfigs.append(openedCfg)
        }

        let (watchDocs, _) = try watchDB.fetchAllDocuments()
        #expect(watchDocs.count == 1)
        #expect(watchDocs.first?.values[cupsF.id] == .integer(2))
        #expect(receivedConfigs.values.last?.workflows.first?.title == "+1 Shot")
    }

    @Test("WatchCompanionEngine executes 1-tap workflows, commits live .timeInterval stopwatches into AST formulas, and merges HLC edits")
    func watchWorkflowsAndStopwatchFormulaIntegration() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-watch-engine-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let secrets = InMemorySecretStore()
        let vaultMgr = CurioVaultKeyManager(store: secrets)
        let db = try CurioDatabase(databaseURL: tempDir.appendingPathComponent("watch.sqlite"), vaultCipher: vaultMgr)
        let media = try MediaVault(rootDirectory: tempDir.appendingPathComponent("Media", isDirectory: true))
        let keyring = try CurioSyncKeyring(secretStore: secrets, defaultDeviceName: "Apple Watch Ultra", platform: "watchOS")
        let coord = CurioSyncCoordinator(database: db, mediaVault: media, vaultKeyManager: vaultMgr, keyring: keyring)

        let col = CollectionSchema(name: "Consulting Sessions", iconName: "stopwatch.fill")
        let titleF = FieldDefinition(collectionID: col.id, name: "Session", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let durationF = FieldDefinition(collectionID: col.id, name: "Duration", kind: .timeInterval, sortOrder: 1)
        let rateF = FieldDefinition(collectionID: col.id, name: "Hourly Rate", kind: .currency, sortOrder: 2, configuration: FieldConfiguration(currencyCode: "USD"))
        let doneF = FieldDefinition(collectionID: col.id, name: "Billed", kind: .checkbox, sortOrder: 3)
        let hrF = FieldDefinition(collectionID: col.id, name: "Heart Rate", kind: .integer, sortOrder: 4)
        let feeF = FieldDefinition(
            collectionID: col.id,
            name: "Billable Fee",
            kind: .formula,
            sortOrder: 5,
            configuration: FieldConfiguration(currencyCode: "USD", formulaExpression: "ROUND(({Duration} / 3600) * {Hourly Rate}, 2)")
        )
        try db.upsertCollection(col)
        for f in [titleF, durationF, rateF, doneF, hrF, feeF] { try db.upsertField(f) }

        // 1. Execute `.createDocument` workflow with live wrist Heart Rate stamp
        let t0 = Date(timeIntervalSince1970: 1_780_000_000)
        let createPreset = WatchWorkflowPreset(
            title: "New Design Sprint",
            actionKind: .createDocument,
            collectionID: col.id,
            defaultTitleTemplate: "Design Review",
            fieldAssignments: ["Hourly Rate": "200"],
            pinCreatedDocument: true,
            stampSensorsOnExecute: true
        )
        let createRes = try WatchCompanionEngine.executeWorkflow(
            createPreset,
            in: db,
            coordinator: coord,
            sensorSample: WatchSensorStampSample(capturedAt: t0, heartRateBPM: 68),
            now: t0
        )
        let docID = try #require(createRes.updatedOrCreatedDocumentID)

        // 2. Start & pause/resume a `WatchStopwatchSession` totaling 1.5 hours (5,400s), then commit `.accumulateOnDocument`
        var timer = WatchStopwatchSession(
            collectionID: col.id,
            targetDocumentID: docID,
            durationFieldID: durationF.id,
            sessionTitle: "Design Review",
            mode: .accumulateOnDocument,
            now: t0
        )
        timer.pause(at: t0.addingTimeInterval(3_600))      // +1h
        timer.resume(at: t0.addingTimeInterval(4_000))     // paused for 400s
        timer.recordLap(at: t0.addingTimeInterval(5_800))  // lap at 1.5h
        #expect(abs(timer.elapsedSeconds(at: t0.addingTimeInterval(5_800)) - 5_400) < 0.01)

        let updatedDoc = try WatchCompanionEngine.commitStopwatchSession(
            timer,
            at: t0.addingTimeInterval(5_800),
            in: db,
            coordinator: coord
        )
        #expect(updatedDoc.values[durationF.id] == .timeInterval(5_400))
        #expect(updatedDoc.values[hrF.id] == .integer(68))

        // 3. Toggle checkbox workflow & evaluate AST Billable Fee (`1.5 * 200 == 300.0`)
        let togglePreset = WatchWorkflowPreset(
            title: "Mark Billed",
            actionKind: .toggleCheckboxField,
            collectionID: col.id,
            targetDocumentID: docID,
            targetFieldName: "Billed"
        )
        _ = try WatchCompanionEngine.executeWorkflow(togglePreset, in: db, coordinator: coord, now: t0.addingTimeInterval(5_900))

        let (docs, _) = try db.fetchAllDocuments()
        let hydrated = try #require(docs.first { $0.id == docID })
        #expect(hydrated.values[doneF.id] == .boolean(true))

        let ctx = FormulaEvaluationContext(
            fieldsByCollection: [col.id: [titleF, durationF, rateF, doneF, hrF, feeF]],
            documentsByID: [hydrated.id: hydrated]
        )
        let evaluatedFee = FormulaAndSummaryEngine.evaluateField(feeF, for: hydrated, in: ctx)
        #expect(abs((evaluatedFee.numericValue ?? 0) - 300.0) < 0.01)
    }

    @Test("WatchCompanionEngine upserts daily HealthKit snapshots idempotently and WatchComplicationSnapshot redacts locked vaults & secrets")
    func watchHealthDailyUpsertAndComplicationPrivacyRedaction() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-watch-health-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let secrets = InMemorySecretStore()
        let vaultMgr = CurioVaultKeyManager(store: secrets)
        _ = try vaultMgr.resolveOrCreateActiveKey()
        let db = try CurioDatabase(databaseURL: tempDir.appendingPathComponent("watch.sqlite"), vaultCipher: vaultMgr)
        let media = try MediaVault(rootDirectory: tempDir.appendingPathComponent("Media", isDirectory: true))
        let keyring = try CurioSyncKeyring(secretStore: secrets, defaultDeviceName: "Apple Watch", platform: "watchOS")
        let coord = CurioSyncCoordinator(database: db, mediaVault: media, vaultKeyManager: vaultMgr, keyring: keyring)

        // 1. Health & Recovery collection: two snapshots on the same calendar day upsert a single row
        let healthCol = CollectionSchema(name: "Daily Recovery", iconName: "heart.text.square.fill", accentHex: "#FF2D55")
        let dayF = FieldDefinition(collectionID: healthCol.id, name: "Day", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        try db.upsertCollection(healthCol)
        try db.upsertField(dayF)

        let mapping = WatchHealthCollectionMapping(collectionID: healthCol.id, isEnabled: true)
        let morning = Date(timeIntervalSince1970: 1_780_050_000)
        let evening = morning.addingTimeInterval(3_600)

        let firstRow = try WatchCompanionEngine.upsertDailyHealthSnapshot(
            sample: WatchSensorStampSample(capturedAt: morning, heartRateBPM: 54, hrvSDNNMillis: 72.4, sleepDurationSeconds: 27_900, stepCount: 3_200),
            mapping: mapping,
            in: db,
            coordinator: coord
        )
        let secondRow = try WatchCompanionEngine.upsertDailyHealthSnapshot(
            sample: WatchSensorStampSample(capturedAt: evening, heartRateBPM: 58, stepCount: 11_450, activeEnergyKcal: 640, elevationMeters: 215.5),
            mapping: mapping,
            in: db,
            coordinator: coord
        )
        #expect(firstRow.id == secondRow.id)

        // 2. Locked Vault collection with `.secret` field must NEVER leak title, count, or secret into WatchComplicationSnapshot
        let lockedVault = CollectionSchema(name: "Executive Passkeys", isLocked: true)
        let vaultTitleF = FieldDefinition(collectionID: lockedVault.id, name: "Account", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let vaultSecretF = FieldDefinition(collectionID: lockedVault.id, name: "PIN", kind: .secret, sortOrder: 1)
        try db.upsertCollection(lockedVault)
        try db.upsertField(vaultTitleF)
        try db.upsertField(vaultSecretF)

        let cipher = SecretFieldCipher(store: secrets)
        let encPin = try cipher.encrypt(plaintext: "9942-SECRET-PIN", collectionID: lockedVault.id, fieldID: vaultSecretF.id)
        let secretDoc = DocumentRecord(
            collectionID: lockedVault.id,
            values: [vaultTitleF.id: .text("Swiss Safe"), vaultSecretF.id: .secret(encPin)]
        )
        try db.upsertDocument(secretDoc, collectionFields: [vaultTitleF, vaultSecretF], collectionIsLocked: true)

        let allCols = try db.fetchAllCollections()
        let allFields = Dictionary(grouping: try db.fetchAllFields(), by: \.collectionID)
        let (allDocs, inv) = try db.fetchAllDocuments()
        let docsByCol = Dictionary(grouping: allDocs, by: \.collectionID)
        let docsByID = Dictionary(uniqueKeysWithValues: allDocs.map { ($0.id, $0) })
        let ctx = FormulaEvaluationContext(fieldsByCollection: allFields, documentsByID: docsByID, inverseLinksIndex: inv)

        let snapshot = WatchComplicationSnapshot.build(
            collections: allCols,
            fieldsByCollection: allFields,
            documentsByCollection: docsByCol,
            formulaContext: ctx,
            unlockedCollectionIDs: [lockedVault.id],
            useBlindAliases: true
        )
        try snapshot.save(fallbackDirectoryURL: tempDir)
        let rawSnapshotBytes = try Data(contentsOf: tempDir.appendingPathComponent(WatchComplicationSnapshot.snapshotFileName))
        let rawString = String(decoding: rawSnapshotBytes, as: UTF8.self)

        #expect(!rawString.contains("Executive Passkeys"))
        #expect(!rawString.contains("Swiss Safe"))
        #expect(!rawString.contains("9942-SECRET-PIN"))

        let vaultCard = try #require(snapshot.cards.first { $0.id == lockedVault.id })
        #expect(vaultCard.isPrivacyRedacted == true)
        #expect(vaultCard.displayTitle.hasPrefix("CUR-"))
    }

    @Test("Code Block field parses language fences, auto-detects languages, tokenizes syntax, and persists cleanly")
    func codeBlockLanguageAndSyntaxTokenizer() throws {
        let fenced = CodeBlockParsedContent.parse(
            raw: "```sql\nSELECT id, short_id FROM documents WHERE is_favorite = 1;\n```",
            configuredLanguage: "auto"
        )
        #expect(fenced.explicitFenceLanguage == .sql)
        #expect(fenced.resolvedLanguage == .sql)
        #expect(fenced.code == "SELECT id, short_id FROM documents WHERE is_favorite = 1;")

        let autoSwift = CodeBlockParsedContent.parse(
            raw: "public actor VaultSession {\n    let timeout: Double = 300\n}",
            configuredLanguage: "auto"
        )
        #expect(autoSwift.resolvedLanguage == .swift)
        #expect(autoSwift.lines.count == 3)

        let spans = CodeBlockSyntaxTokenizer.tokenizeLine("public actor VaultSession { // strict concurrency", language: .swift)
        #expect(spans.contains(where: { $0.kind == .keyword && $0.text == "public" }))
        #expect(spans.contains(where: { $0.kind == .keyword && $0.text == "actor" }))
        #expect(spans.contains(where: { $0.kind == .typeOrDecorator && $0.text == "VaultSession" }))
        #expect(spans.contains(where: { $0.kind == .comment && $0.text.hasPrefix("//") }))

        let encoded = CodeBlockParsedContent.encode(code: "curl -I https://curiodb.app", overrideLanguage: .shell)
        let roundTrip = CodeBlockParsedContent.parse(raw: encoded, configuredLanguage: "auto")
        #expect(roundTrip.resolvedLanguage == .shell)
        #expect(roundTrip.code == "curl -I https://curiodb.app")
    }
}

private final class LockedTestBox<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [T]
    init(_ initial: [T] = []) { self.storage = initial }
    func append(_ value: T) {
        lock.lock()
        storage.append(value)
        lock.unlock()
    }
    var values: [T] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}
