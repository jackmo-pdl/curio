import CoreGraphics
import Foundation
import ImageIO
import SQLite3
import Testing
import UniformTypeIdentifiers
@testable import CurioCore

@Suite("CurioCore Database, Relational Graph, Formulas & Security Suite")
struct CurioCoreTests {

    private static func makeSolidCGImage(
        width: Int,
        height: Int,
        r: CGFloat = 0.18,
        g: CGFloat = 0.62,
        b: CGFloat = 0.78
    ) throws -> CGImage {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        let ctx = try #require(
            CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            )
        )
        ctx.setFillColor(red: r, green: g, blue: b, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try #require(ctx.makeImage())
    }

    private static func makeSolidPNGData(width: Int, height: Int) throws -> Data {
        let cgImage = try makeSolidCGImage(width: width, height: height)
        let out = NSMutableData()
        let dest = try #require(
            CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil)
        )
        CGImageDestinationAddImage(dest, cgImage, nil)
        #expect(CGImageDestinationFinalize(dest))
        return out as Data
    }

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
        #expect(loadedCollections.count == 5)
        let placesCol = try #require(loadedCollections.first(where: { $0.name == "Places to Try" }))
        let wishlistCol = try #require(loadedCollections.first(where: { $0.name == "Wishlist & Gift Ideas" }))
        let peopleCol = try #require(loadedCollections.first(where: { $0.name == "People & Occasions" }))
        // Sub-collection hierarchy check
        #expect(peopleCol.parentID == wishlistCol.id)
        #expect(placesCol.sortOrder == 0)

        let loadedFields = try db.fetchAllFields()
        let (loadedDocs, inverseIndex) = try db.fetchAllDocuments()
        #expect(loadedDocs.count == archive.documents.count)

        let context = FormulaEvaluationContext(
            fieldsByCollection: Dictionary(grouping: loadedFields, by: \.collectionID),
            documentsByID: Dictionary(uniqueKeysWithValues: loadedDocs.map { ($0.id, $0) }),
            inverseLinksIndex: inverseIndex
        )

        // Verify REF({For}, "Occasion") formula on "Fellow Ode Brew Grinder Gen 2" -> "Birthday"
        let wishFields = loadedFields.filter { $0.collectionID == wishlistCol.id }
        let odeGrinder = try #require(loadedDocs.first { $0.primaryTitle(fields: wishFields) == "Fellow Ode Brew Grinder Gen 2" })
        let occasionField = try #require(wishFields.first { $0.name == "Occasion" })
        let resolvedOccasion = FormulaAndSummaryEngine.evaluateField(occasionField, for: odeGrinder, in: context)
        #expect(resolvedOccasion == .text("Birthday"))

        // Verify Inverse Relationship & Rollup Summary on "Maya" ($345 + $235 = $580.00 planned budget)
        let peopleFields = loadedFields.filter { $0.collectionID == peopleCol.id }
        let maya = try #require(loadedDocs.first { $0.primaryTitle(fields: peopleFields) == "Maya" })
        let backlinkField = try #require(peopleFields.first { $0.kind == .inverseRelationship })
        let linkedIdeas = FormulaAndSummaryEngine.resolveLinkedDocuments(for: backlinkField, on: maya, in: context)
        #expect(linkedIdeas.count == 2)

        let plannedBudgetRollup = try #require(peopleFields.first { $0.name == "Planned Budget" })
        let rollupVal = FormulaAndSummaryEngine.evaluateField(plannedBudgetRollup, for: maya, in: context)
        #expect(rollupVal.numericValue == 580.0)

        // Verify Subscriptions Formula: $120.00 Yearly -> $10.00 Monthly Cost
        let subsCol = try #require(loadedCollections.first { $0.name == "Subscriptions & Trials" })
        let subsFields = loadedFields.filter { $0.collectionID == subsCol.id }
        let trialDoc = try #require(loadedDocs.first { $0.primaryTitle(fields: subsFields).contains("MasterClass") })
        let monthlyCostField = try #require(subsFields.first { $0.name == "Monthly Cost" })
        let monthlyVal = FormulaAndSummaryEngine.evaluateField(monthlyCostField, for: trialDoc, in: context)
        #expect(monthlyVal.numericValue == 10.0)

        // Verify FTS5 prefix search finds "Rigatoni" -> Spicy Calabrian Vodka Rigatoni
        let recipesCol = try #require(loadedCollections.first { $0.name == "Recipes & Drinks" })
        let ftsHits = try db.searchDocumentIDsFTS(query: "Rigatoni")
        #expect(ftsHits.count == 1)

        // Verify locking collection purges FTS5 entries so locked titles never leak!
        var lockedRecipes = recipesCol
        lockedRecipes.isLocked = true
        try db.upsertCollection(lockedRecipes)
        let ftsAfterLock = try db.searchDocumentIDsFTS(query: "Rigatoni")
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
        let pngData = try Self.makeSolidPNGData(width: 32, height: 32)
        #expect(!pngData.isEmpty)
        #expect(pngData.count > 8)
        #expect(Array(pngData.prefix(4)) == [0x89, 0x50, 0x4E, 0x47])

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
        let cgImage = try Self.makeSolidCGImage(width: 48, height: 48)
        #expect(cgImage.width == 48 && cgImage.height == 48)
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
        #expect(encryptedData.range(of: Data("Ceres Wood-Fired Pizza".utf8)) == nil)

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
        #expect(FieldKind.allFieldsCatalogOrder.count == 27)
        #expect(FieldKind.allFieldsCatalogOrder.contains(.attachment))
        #expect(FieldKind.allFieldsCatalogOrder.contains(.codeBlock))
        #expect(FieldKind.allFieldsCatalogOrder.contains(.barcode))
        #expect(FieldKind.allFieldsCatalogOrder.contains(.address))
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

        let wishlistCol = CollectionSchema(name: "Wishlist & Gift Ideas")
        #expect(wishlistCol.resolvedItemSingular == "item")
        #expect(wishlistCol.resolvedItemPlural == "items")

        let stressCol = CollectionSchema(name: "Stress & UI Verification")
        #expect(stressCol.resolvedItemSingular == "item")
        #expect(stressCol.resolvedItemPlural == "items")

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

    @Test("Sixty-digit safety numbers + post-quantum KEM pairing seal initial workspace envelopes with zero plaintext leakage and compact thumbnail-only option")
    func sixDigitSafetyCodeAndCompactThumbnailSyncOmitsFullOriginals() throws {
        let syncSandboxRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-compact-sync-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: syncSandboxRoot) }
        // Provision isolated Mac and iPhone peer directories
        let macNodeDir = syncSandboxRoot.appendingPathComponent("mac-node", isDirectory: true)
        let iosNodeDir = syncSandboxRoot.appendingPathComponent("ios-node", isDirectory: true)
        try FileManager.default.createDirectory(at: macNodeDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: iosNodeDir, withIntermediateDirectories: true)
        // Initialize Mac host coordinator
        let macKeyStore = InMemorySecretStore()
        let macVaultMgr = CurioVaultKeyManager(store: macKeyStore)
        let macDatabase = try CurioDatabase(databaseURL: macNodeDir.appendingPathComponent("mac.sqlite"), vaultCipher: macVaultMgr)
        let macMediaStore = try MediaVault(rootDirectory: macNodeDir.appendingPathComponent("Media", isDirectory: true))
        let macSyncRing = try CurioSyncKeyring(secretStore: macKeyStore, defaultDeviceName: "Studio Mac", platform: "macOS")
        let macSyncCoord = CurioSyncCoordinator(database: macDatabase, mediaVault: macMediaStore, vaultKeyManager: macVaultMgr, keyring: macSyncRing)
        // Initialize iPhone peer coordinator
        let iosKeyStore = InMemorySecretStore()
        let iosVaultMgr = CurioVaultKeyManager(store: iosKeyStore)
        let iosDatabase = try CurioDatabase(databaseURL: iosNodeDir.appendingPathComponent("ios.sqlite"), vaultCipher: iosVaultMgr)
        let iosMediaStore = try MediaVault(rootDirectory: iosNodeDir.appendingPathComponent("Media", isDirectory: true))
        let iosSyncRing = try CurioSyncKeyring(secretStore: iosKeyStore, defaultDeviceName: "iPhone Pro", platform: "iOS")
        let iosSyncCoord = CurioSyncCoordinator(database: iosDatabase, mediaVault: iosMediaStore, vaultKeyManager: iosVaultMgr, keyring: iosSyncRing)
        // Seed initial collection and record on Mac before pairing
        let roastSchema = CollectionSchema(name: "Espresso Log", iconName: "cup.and.saucer.fill", accentHex: "#FF9500")
        let roastTitleField = FieldDefinition(collectionID: roastSchema.id, name: "Bean", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let roastShotsField = FieldDefinition(collectionID: roastSchema.id, name: "Shots", kind: .integer, sortOrder: 1)
        try macDatabase.upsertCollection(roastSchema)
        try macDatabase.upsertField(roastTitleField)
        try macDatabase.upsertField(roastShotsField)
        let seededRecord = DocumentRecord(
            collectionID: roastSchema.id,
            values: [roastTitleField.id: .text("Ethiopia Yirgacheffe"), roastShotsField.id: .integer(2)]
        )
        try macDatabase.upsertDocument(seededRecord, collectionFields: [roastTitleField, roastShotsField], collectionIsLocked: false)
        macSyncCoord.recordLocalFieldEdits(docID: seededRecord.id, editedFieldIDs: [roastTitleField.id, roastShotsField.id])
        // Verify optical pairing offer and symmetric 60-digit safety number
        let (pairingDesc, encodedOffer) = try macSyncRing.createPairingSession(localHost: "192.168.1.40", localPort: 51820)
        let decodedOffer = try #require(try? OfflinePairingOfferToken.decodeToken(encodedOffer))
        #expect(decodedOffer.descriptor.sessionID == pairingDesc.sessionID)
        let iosSafety = SafetyNumberGenerator.safetyNumber(
            between: iosSyncRing.localDeviceDescriptor,
            and: decodedOffer.hostDevice
        )
        let macSafety = SafetyNumberGenerator.safetyNumber(
            between: macSyncRing.localDeviceDescriptor,
            and: iosSyncRing.localDeviceDescriptor
        )
        #expect(iosSafety == macSafety)
        #expect(iosSafety.filter(\.isNumber).count == 60)
        // Complete post-quantum KEM handshake
        let signedJoin = try iosSyncRing.buildJoinRequest(from: pairingDesc)
        let epochGrant = try #require(try? macSyncRing.approveJoinRequest(signedJoin, vaultKeyManager: macVaultMgr))
        try iosSyncRing.acceptEpochGrant(epochGrant, from: pairingDesc, vaultKeyManager: iosVaultMgr)
        #expect(macSyncRing.trustedPeers.count == 1)
        // Verify zero plaintext leakage on the wire
        let lanChannelID = "lan:\(iosSyncRing.localDeviceDescriptor.deviceID.uuidString)"
        let outboundBox = try #require(
            try macSyncCoord.produceOutboundEnvelopeIfNeeded(
                includeFullOriginals: false,
                transportID: lanChannelID,
                deferCursorCommit: true
            )
        )
        let serializedEnvelope = try JSONEncoder().encode(outboundBox)
        #expect(serializedEnvelope.range(of: Data("Ethiopia Yirgacheffe".utf8)) == nil)
        #expect(serializedEnvelope.range(of: Data("Espresso Log".utf8)) == nil)
        #expect(outboundBox.paddedBucketSize >= 4_096)
        // Confirm outbound delivery and apply on iOS peer
        try macSyncCoord.confirmOutboundDelivery(forTransport: lanChannelID)
        try iosSyncCoord.applyInboundEnvelope(outboundBox, allowOriginalMediaWrite: false)
        let (syncedRecords, _) = try iosDatabase.fetchAllDocuments()
        let firstSynced = try #require(syncedRecords.first)
        #expect(syncedRecords.count == 1)
        #expect(firstSynced.values[roastTitleField.id] == .text("Ethiopia Yirgacheffe"))
        #expect(firstSynced.values[roastShotsField.id] == .integer(2))
        #expect(iosSyncRing.trustedPeers.count == 1)
        macDatabase.close()
        iosDatabase.close()
    }
    // MARK: - Session Store Duration & Billing Formula Verification
    @Test("CurioVaultSessionStore updates .timeInterval durations and checkboxes incrementally and evaluates billable AST currency formulas")
    @MainActor
    func timeIntervalBillingFormulaAndVaultSessionIncrementalUpdates() throws {
        let billingSandboxDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-session-duration-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: billingSandboxDir) }
        // Provision unified core session store
        let sessionSecrets = InMemorySecretStore()
        let sessionRing = try CurioSyncKeyring(secretStore: sessionSecrets, defaultDeviceName: "Studio Mac", platform: "macOS")
        let sessionStore = try CurioVaultSessionStore(
            storageRootURL: billingSandboxDir,
            databaseFilename: "sessions.sqlite",
            secretStore: sessionSecrets,
            syncKeyring: sessionRing
        )
        defer { sessionStore.close() }
        // Define schema with .timeInterval, .currency, .checkbox, and .formula
        let consultingSchema = CollectionSchema(name: "Consulting Sessions", iconName: "clock.fill")
        let sessionNameField = FieldDefinition(collectionID: consultingSchema.id, name: "Session", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let elapsedField = FieldDefinition(collectionID: consultingSchema.id, name: "Duration", kind: .timeInterval, sortOrder: 1)
        let hourlyField = FieldDefinition(collectionID: consultingSchema.id, name: "Hourly Rate", kind: .currency, sortOrder: 2, configuration: FieldConfiguration(currencyCode: "USD"))
        let billedFlagField = FieldDefinition(collectionID: consultingSchema.id, name: "Billed", kind: .checkbox, sortOrder: 3)
        let totalFeeField = FieldDefinition(
            collectionID: consultingSchema.id,
            name: "Billable Fee",
            kind: .formula,
            sortOrder: 4,
            configuration: FieldConfiguration(currencyCode: "USD", formulaExpression: "ROUND(({Duration} / 3600) * {Hourly Rate}, 2)")
        )
        try sessionStore.database.upsertCollection(consultingSchema)
        for schemaField in [sessionNameField, elapsedField, hourlyField, billedFlagField, totalFeeField] {
            try sessionStore.database.upsertField(schemaField)
        }
        try sessionStore.reloadFromDatabase()
        // Insert initial 1h sprint record
        let sprintRecord = DocumentRecord(
            collectionID: consultingSchema.id,
            isFavorite: true,
            values: [
                sessionNameField.id: .text("Design Review"),
                elapsedField.id: .timeInterval(3_600),
                hourlyField.id: .currency(Decimal(200)),
                billedFlagField.id: .boolean(false)
            ]
        )
        try sessionStore.upsertDocument(sprintRecord)
        let cachedInitial = try #require(sessionStore.documentsByID[sprintRecord.id])
        #expect(cachedInitial.isFavorite == true)
        #expect(cachedInitial.values[elapsedField.id] == .timeInterval(3_600))
        // Update duration to 1.5h (5,400s) and mark Billed
        try sessionStore.updateDocumentValue(docID: sprintRecord.id, fieldID: elapsedField.id, value: .timeInterval(5_400))
        try sessionStore.updateDocumentValue(docID: sprintRecord.id, fieldID: billedFlagField.id, value: .boolean(true))
        let (persistedRows, _) = try sessionStore.database.fetchAllDocuments()
        let reloadedRow = try #require(persistedRows.first { $0.id == sprintRecord.id })
        #expect(reloadedRow.values[elapsedField.id] == .timeInterval(5_400))
        #expect(reloadedRow.values[billedFlagField.id] == .boolean(true))
        #expect(sessionStore.documentsByID[sprintRecord.id]?.values[elapsedField.id] == .timeInterval(5_400))
        #expect(sessionStore.documentsByID[sprintRecord.id]?.values[billedFlagField.id] == .boolean(true))
        let computedFee = FormulaAndSummaryEngine.evaluateField(totalFeeField, for: reloadedRow, in: sessionStore.formulaContext)
        #expect(abs((computedFee.numericValue ?? 0) - 300.0) < 0.01)
    }
    // MARK: - Widget Snapshot Privacy & Blind Alias Redaction
    @Test("CurioWidgetSnapshot redacts locked vaults and .secret fields on disk and honors blind shortcut aliases")
    func widgetSnapshotRedactsLockedVaultsSecretsAndSupportsBlindAliases() throws {
        let widgetSandboxDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-widget-privacy-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: widgetSandboxDir) }
        // Provision encrypted SQLite vault
        let widgetSecrets = InMemorySecretStore()
        let widgetVaultMgr = CurioVaultKeyManager(store: widgetSecrets)
        _ = try widgetVaultMgr.resolveOrCreateActiveKey()
        let widgetDB = try CurioDatabase(databaseURL: widgetSandboxDir.appendingPathComponent("widgets.sqlite"), vaultCipher: widgetVaultMgr)
        defer { widgetDB.close() }
        // Create unlocked collection containing a .secret field
        let openGearSchema = CollectionSchema(name: "Studio Gear", iconName: "camera.fill", accentHex: "#007AFF")
        let gearNameField = FieldDefinition(collectionID: openGearSchema.id, name: "Item", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let gearTokenField = FieldDefinition(collectionID: openGearSchema.id, name: "Serial Token", kind: .secret, sortOrder: 1, showInTable: true)
        try widgetDB.upsertCollection(openGearSchema)
        try widgetDB.upsertField(gearNameField)
        try widgetDB.upsertField(gearTokenField)
        // Create locked vault collection containing a .secret field
        let protectedVaultSchema = CollectionSchema(name: "Executive Passkeys", isLocked: true)
        let accountNameField = FieldDefinition(collectionID: protectedVaultSchema.id, name: "Account", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let accountPinField = FieldDefinition(collectionID: protectedVaultSchema.id, name: "PIN", kind: .secret, sortOrder: 1)
        try widgetDB.upsertCollection(protectedVaultSchema)
        try widgetDB.upsertField(accountNameField)
        try widgetDB.upsertField(accountPinField)
        // Seed documents in both collections
        let secretCipher = SecretFieldCipher(store: widgetSecrets)
        let sealedOpenToken = try secretCipher.encrypt(plaintext: "OPEN-COL-SECRET-7711", collectionID: openGearSchema.id, fieldID: gearTokenField.id)
        let openGearRecord = DocumentRecord(
            collectionID: openGearSchema.id,
            isFavorite: true,
            values: [gearNameField.id: .text("Leica Q3"), gearTokenField.id: .secret(sealedOpenToken)]
        )
        try widgetDB.upsertDocument(openGearRecord, collectionFields: [gearNameField, gearTokenField], collectionIsLocked: false)
        let sealedVaultPin = try secretCipher.encrypt(plaintext: "9942-SECRET-PIN", collectionID: protectedVaultSchema.id, fieldID: accountPinField.id)
        let protectedRecord = DocumentRecord(
            collectionID: protectedVaultSchema.id,
            isFavorite: true,
            values: [accountNameField.id: .text("Swiss Safe"), accountPinField.id: .secret(sealedVaultPin)]
        )
        try widgetDB.upsertDocument(protectedRecord, collectionFields: [accountNameField, accountPinField], collectionIsLocked: true)
        // Build and persist widget snapshot while protected vault is locked
        let fetchedSchemas = try widgetDB.fetchAllCollections()
        let groupedFields = Dictionary(grouping: try widgetDB.fetchAllFields(), by: \.collectionID)
        let (hydratedDocs, inverseIdx) = try widgetDB.fetchAllDocuments(unlockedCollectionIDs: [protectedVaultSchema.id])
        let groupedDocs = Dictionary(grouping: hydratedDocs, by: \.collectionID)
        let indexedDocs = Dictionary(uniqueKeysWithValues: hydratedDocs.map { ($0.id, $0) })
        let evalCtx = FormulaEvaluationContext(fieldsByCollection: groupedFields, documentsByID: indexedDocs, inverseLinksIndex: inverseIdx)
        let builtSnapshot = CurioWidgetSnapshot.build(
            collections: fetchedSchemas,
            fieldsByCollection: groupedFields,
            documentsByCollection: groupedDocs,
            formulaContext: evalCtx,
            unlockedCollectionIDs: [],
            useBlindAliases: true
        )
        try builtSnapshot.save(fallbackDirectoryURL: widgetSandboxDir, preferFallbackInTests: true)
        let serializedBytes = try Data(contentsOf: widgetSandboxDir.appendingPathComponent(CurioWidgetSnapshot.snapshotFileName))
        let serializedJSON = String(decoding: serializedBytes, as: UTF8.self)
        #expect(!serializedJSON.contains("Executive Passkeys"))
        #expect(!serializedJSON.contains("Swiss Safe"))
        #expect(!serializedJSON.contains("9942-SECRET-PIN"))
        #expect(!serializedJSON.contains("OPEN-COL-SECRET-7711"))
        let openCard = try #require(builtSnapshot.collections.first { $0.id == openGearSchema.id })
        let redactedCard = try #require(builtSnapshot.collections.first { $0.id == protectedVaultSchema.id })
        #expect(openCard.isPrivacyRedacted == false)
        #expect(openCard.displayTitle == "Studio Gear")
        #expect(redactedCard.isPrivacyRedacted == true)
        #expect(redactedCard.displayTitle.hasPrefix("CUR-"))
        #expect(redactedCard.itemCount == 0)
        #expect(builtSnapshot.pinnedItems.allSatisfy { $0.collectionID != protectedVaultSchema.id })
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

    @Test("FieldValue.safeClickableURL normalizes domains and blocks unsafe URI schemes, and web image errors never prompt for user API keys")
    func safeClickableURLAllowlistAndAutomaticWebImageMessages() {
        #expect(FieldValue.safeClickableURL(from: "apple.com")?.absoluteString == "https://apple.com")
        #expect(FieldValue.safeClickableURL(from: "linear.app/features")?.absoluteString == "https://linear.app/features")
        #expect(FieldValue.safeClickableURL(from: "localhost:8080/api")?.absoluteString == "https://localhost:8080/api")
        #expect(FieldValue.safeClickableURL(from: "https://curiodb.app/privacy.html")?.absoluteString == "https://curiodb.app/privacy.html")
        #expect(FieldValue.safeClickableURL(from: "curio://open?id=AB12CD")?.absoluteString == "curio://open?id=AB12CD")

        // Unsafe schemes & port/userinfo spoofing must be rejected on both macOS and iOS
        #expect(FieldValue.safeClickableURL(from: "file:///System/Applications/Calculator.app") == nil)
        #expect(FieldValue.safeClickableURL(from: "javascript:alert(1)") == nil)
        #expect(FieldValue.safeClickableURL(from: "javascript:80/alert(1)") == nil)
        #expect(FieldValue.safeClickableURL(from: "data:text/html,<h1>x</h1>") == nil)
        #expect(FieldValue.safeClickableURL(from: "data:1@evil.com") == nil)
        #expect(FieldValue.safeClickableURL(from: "mailto:1@example.com") == nil)
        #expect(FieldValue.safeClickableURL(from: "tel:18005550199") == nil)
        #expect(FieldValue.safeClickableURL(from: "smb://192.168.1.10/share") == nil)
        #expect(FieldValue.safeClickableURL(from: "hello") == nil)
        #expect(FieldValue.safeClickableURL(from: "   ") == nil)

        // Web image error copy must never ask users to paste a Brave Search API key
        for err: BraveImageSearchError in [.invalidAPIKey(401), .rateLimited, .proxyNotConfigured, .upstreamHTTP(502)] {
            let desc = err.errorDescription ?? ""
            #expect(!desc.localizedCaseInsensitiveContains("API key"))
            #expect(!desc.localizedCaseInsensitiveContains("paste"))
        }
    }

    @Test("CurioWidgetSnapshot computes rollups & pinned items while strictly redacting locked vaults, secrets, and disabled collections")
    @MainActor
    func widgetSnapshotRedactionRollupsAndURLRoutes() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-widget-snapshot-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let secrets = InMemorySecretStore()
        let store = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: secrets, sortCollectionsByOrder: true)
        _ = try store.vaultKeyManager.resolveOrCreateActiveKey()

        // 1. Unlocked Subscriptions collection with Summary Bar rollups + a `.secret` billing token field
        var subsCol = CollectionSchema(
            name: "Subscriptions",
            subtitle: "Recurring apps",
            iconName: "creditcard.fill",
            accentHex: "#007AFF",
            sortOrder: 0
        )
        let titleF = FieldDefinition(collectionID: subsCol.id, name: "Service", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let priceF = FieldDefinition(
            collectionID: subsCol.id,
            name: "Monthly",
            kind: .currency,
            sortOrder: 1,
            configuration: FieldConfiguration(currencyCode: "USD")
        )
        let secretCardF = FieldDefinition(collectionID: subsCol.id, name: "Card Last4", kind: .secret, sortOrder: 2)
        subsCol.summaryEntries = [
            CollectionSummaryEntry(title: "Monthly Total", fieldID: priceF.id, function: .sum),
            CollectionSummaryEntry(title: "Services", fieldID: nil, function: .count)
        ]
        try store.updateCollection(subsCol)
        try store.saveField(titleF)
        try store.saveField(priceF)
        try store.saveField(secretCardF)

        let encSecret = try store.cipher.encrypt(plaintext: "CARD-8841-TOPSECRET", collectionID: subsCol.id, fieldID: secretCardF.id)
        let doc1 = DocumentRecord(
            collectionID: subsCol.id,
            isFavorite: true,
            updatedAt: Date(timeIntervalSince1970: 1_780_100_000),
            values: [
                titleF.id: .text("Apple One"),
                priceF.id: .currency(Decimal(string: "19.95")!),
                secretCardF.id: .secret(encSecret)
            ]
        )
        let doc2 = DocumentRecord(
            collectionID: subsCol.id,
            isFavorite: false,
            updatedAt: Date(timeIntervalSince1970: 1_780_090_000),
            values: [
                titleF.id: .text("iCloud+"),
                priceF.id: .currency(Decimal(string: "9.99")!)
            ]
        )
        try store.upsertDocument(doc1)
        try store.upsertDocument(doc2)

        // 2. Locked Vault collection — EVEN when unlocked in volatile session RAM, snapshot must redact it!
        let vaultCol = CollectionSchema(name: "Private Vault Keys", isLocked: true, sortOrder: 1)
        let vTitleF = FieldDefinition(collectionID: vaultCol.id, name: "Item", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        try store.updateCollection(vaultCol)
        try store.saveField(vTitleF)
        store.unlockedCollectionIDs.insert(vaultCol.id)
        let vaultDoc = DocumentRecord(
            collectionID: vaultCol.id,
            isFavorite: true,
            updatedAt: Date(timeIntervalSince1970: 1_780_200_000),
            values: [vTitleF.id: .text("Master Recovery Phrase")]
        )
        try store.upsertDocument(vaultDoc)

        // 3. Unlocked collection with `shortcutsPolicy = .disabled` must be omitted from widgets
        let hiddenCol = CollectionSchema(
            name: "Hidden Internal Scratchpad",
            sortOrder: 2,
            shortcutsPolicy: .disabled
        )
        let hTitleF = FieldDefinition(collectionID: hiddenCol.id, name: "Note", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        try store.updateCollection(hiddenCol)
        try store.saveField(hTitleF)
        try store.upsertDocument(DocumentRecord(collectionID: hiddenCol.id, isFavorite: true, values: [hTitleF.id: .text("Do Not Surface")]))

        let snapshot = store.buildWidgetSnapshot(useBlindAliases: true, urlScheme: "curio")
        try snapshot.save(fallbackDirectoryURL: tempDir, preferFallbackInTests: true)

        let rawBytes = try Data(contentsOf: tempDir.appendingPathComponent(CurioWidgetSnapshot.snapshotFileName))
        let rawJSON = String(decoding: rawBytes, as: UTF8.self)

        // Zero secrets, zero locked vault names/items, zero disabled collection leaks
        #expect(!rawJSON.contains("CARD-8841-TOPSECRET"))
        #expect(!rawJSON.contains("Private Vault Keys"))
        #expect(!rawJSON.contains("Master Recovery Phrase"))
        #expect(!rawJSON.contains("Hidden Internal Scratchpad"))
        #expect(!rawJSON.contains("Do Not Surface"))

        let loaded = try #require(CurioWidgetSnapshot.load(appGroupIdentifier: "invalid.test.group", fallbackDirectoryURL: tempDir))
        #expect(loaded.hasProtectedVaults == true)
        #expect(loaded.unlockedProtectedCount == 1)
        #expect(loaded.unlockedCollections.count == 1)

        let subsCard = try #require(loaded.unlockedCollections.first)
        #expect(subsCard.displayTitle == "Subscriptions")
        #expect(subsCard.primaryRollupLabel == "Monthly Total")
        #expect(subsCard.primaryRollupValue.contains("29.94"))
        #expect(subsCard.secondaryRollups.first?.value == "2")
        #expect(subsCard.recentItems.first?.title == "Apple One")

        // Pinned items include only unlocked, non-disabled collections
        #expect(loaded.pinnedItems.count == 1)
        #expect(loaded.pinnedItems.first?.title == "Apple One")

        // Interactive widget/control URL routes
        let testPolicy = CurioPrivacyPolicy(defaults: UserDefaults(suiteName: "test.widget.routes.\(UUID().uuidString)")!)
        testPolicy.allowExternalURLScheme = true
        let newSheetRoute = store.routeIncomingCurioURL(
            subsCard.quickAddDeepLinkURL(scheme: "curio"),
            policy: testPolicy
        )
        if case .presentedNewDocumentSheet(let routedID) = newSheetRoute {
            #expect(routedID == subsCol.id)
        } else {
            Issue.record("Expected .presentedNewDocumentSheet route")
        }

        let scanRoute = store.routeIncomingCurioURL(
            loaded.barcodeScanDeepLinkURL(collectionID: subsCol.id),
            policy: testPolicy
        )
        if case .presentedBarcodeScanner(let scanColID) = scanRoute {
            #expect(scanColID == subsCol.id)
        } else {
            Issue.record("Expected .presentedBarcodeScanner route")
        }
    }

    @Test("iOS 27 CurioWidgetSnapshot builds chart trends, category slices, outlier ranges, 3-arc health, and purges locked cover thumbnails")
    @MainActor
    func ios27WidgetChartsGalleryStatsAndThumbnailPurge() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-widget-ios27-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let secrets = InMemorySecretStore()
        let store = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: secrets, sortCollectionsByOrder: true)
        _ = try store.vaultKeyManager.resolveOrCreateActiveKey()

        let gearCol = CollectionSchema(name: "Studio Gear", iconName: "camera.fill", accentHex: "#34C759", sortOrder: 0)
        let titleF = FieldDefinition(collectionID: gearCol.id, name: "Item", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let catF = FieldDefinition(
            collectionID: gearCol.id,
            name: "Category",
            kind: .select,
            sortOrder: 1,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Body", colorHex: "#007AFF", sortOrder: 0),
                PicklistOption(name: "Lens", colorHex: "#FF9500", sortOrder: 1)
            ])
        )
        let valF = FieldDefinition(
            collectionID: gearCol.id,
            name: "Price",
            kind: .currency,
            sortOrder: 2,
            configuration: FieldConfiguration(currencyCode: "USD")
        )
        let coverF = FieldDefinition(collectionID: gearCol.id, name: "Cover", kind: .image, sortOrder: 3, isCoverImage: true)
        let noteF = FieldDefinition(collectionID: gearCol.id, name: "Notes", kind: .multilineText, sortOrder: 4)
        try store.updateCollection(gearCol)
        for f in [titleF, catF, valF, coverF, noteF] { try store.saveField(f) }

        // Create a valid 24x24 bright PNG via CoreGraphics so MediaVault & GalleryCardContrastAnalyzer process it end-to-end
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(
            data: nil,
            width: 24,
            height: 24,
            bitsPerComponent: 8,
            bytesPerRow: 24 * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.setFillColor(red: 0.96, green: 0.96, blue: 0.98, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: 24, height: 24))
        let cgImg = try #require(ctx.makeImage())
        let pngBuf = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(pngBuf, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(dest, cgImg, nil)
        #expect(CGImageDestinationFinalize(dest))
        let mediaRef = try store.mediaVault.ingestImageData(pngBuf as Data, originalFilename: "camera.png")

        let samples: [(String, String, String, Bool, MediaReference?)] = [
            ("Peak Strap", "Lens", "65.00", false, nil),
            ("UV Filter", "Lens", "70.00", false, nil),
            ("50mm Summicron", "Lens", "95.00", true, nil),
            ("SD Card Pack", "Lens", "45.00", false, nil),
            ("Leica M6 TTL", "Body", "2850.00", true, mediaRef)
        ]
        for (idx, row) in samples.enumerated() {
            var vals: [UUID: FieldValue] = [
                titleF.id: .text(row.0),
                catF.id: .text(row.1),
                valF.id: .currency(Decimal(string: row.2)!),
                noteF.id: .text("Studio test note for \(row.0)")
            ]
            if let ref = row.4 { vals[coverF.id] = .media(ref) }
            let doc = DocumentRecord(
                collectionID: gearCol.id,
                isFavorite: row.3,
                createdAt: Date(timeIntervalSince1970: 1_770_000_000 + Double(idx * 2_600_000)),
                updatedAt: Date(timeIntervalSince1970: 1_770_000_000 + Double(idx * 2_600_000)),
                values: vals
            )
            try store.upsertDocument(doc)
        }

        let snap = store.buildWidgetSnapshot(useBlindAliases: false, urlScheme: "curio")
        snap.syncWidgetThumbnails(from: store.mediaVault, fallbackDirectoryURL: tempDir, preferFallbackInTests: true)

        let gearSummary = try #require(snap.unlockedCollections.first(where: { $0.id == gearCol.id }))
        #expect(gearSummary.trendPoints.count >= 3)
        #expect(gearSummary.categorySlices.count == 2)
        #expect(gearSummary.categorySlices.first?.label == "Body")
        #expect(gearSummary.categorySlices.first?.colorHex == "#007AFF")

        let outlier = try #require(gearSummary.outlierSummary)
        #expect(outlier.outlierCount >= 1)
        #expect(outlier.topOutlierTitle == "Leica M6 TTL")

        let health = try #require(gearSummary.healthArcs)
        #expect(health.overallScore > 70)
        #expect(health.monthlyAddedCounts.count == 12)
        #expect(snap.workspaceHealth?.overallScore == health.overallScore)
        #expect(!snap.rediscoverItems.isEmpty)

        // Bright cover image solved to dark contrast pill & exported to WidgetMedia/<sha>_w360.jpg
        let galleryLead = try #require(snap.galleryItems.first(where: { $0.coverMediaSHA256 == mediaRef.sha256 }))
        #expect(galleryLead.usesDarkContrastPill == true)
        let thumbURL = try #require(CurioWidgetSnapshot.widgetThumbnailURL(
            forSHA256: mediaRef.sha256,
            appGroupIdentifier: "invalid.test.group",
            fallbackDirectoryURL: tempDir
        ))
        #expect(FileManager.default.fileExists(atPath: thumbURL.path))

        // Locking the collection must immediately purge its exported widget thumbnail from WidgetMedia/
        var lockedGear = gearCol
        lockedGear.isLocked = true
        try store.updateCollection(lockedGear)
        let lockedSnap = store.buildWidgetSnapshot(useBlindAliases: false, urlScheme: "curio")
        lockedSnap.syncWidgetThumbnails(from: store.mediaVault, fallbackDirectoryURL: tempDir, preferFallbackInTests: true)
        #expect(lockedSnap.galleryItems.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: thumbURL.path))
    }

    @Test("SQLite Migration V10 persists CollectionBrowsingMode and GalleryCardStyle cleanly across round-trips and templates")
    func galleryBrowsingPersistenceAndMigrationV10() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-gallery-v10-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let dbURL = tempDir.appendingPathComponent("curio.sqlite3")
        do {
            let db = try CurioDatabase(databaseURL: dbURL)
            defer { db.close() }

            var col = CollectionSchema(
                name: "Cinema Archive",
                iconName: "film",
                accentHex: "#FF2D55",
                browsingMode: .gallery,
                galleryCardStyle: .pillOverlay
            )
            try db.upsertCollection(col)

            let fetched = try #require(try db.fetchAllCollections().first(where: { $0.id == col.id }))
            #expect(fetched.browsingMode == .gallery)
            #expect(fetched.galleryCardStyle == .pillOverlay)

            col.browsingMode = .list
            col.galleryCardStyle = .framed
            try db.upsertCollection(col)

            let updated = try #require(try db.fetchAllCollections().first(where: { $0.id == col.id }))
            #expect(updated.browsingMode == .list)
            #expect(updated.galleryCardStyle == .framed)
        }

        // Verify template & Web Clips defaults
        #expect(WebClipCollectionSpec.makeCollectionSchema().browsingMode == .gallery)
        #expect(BuiltInTemplates.booksTemplate.makeSchema().collection.browsingMode == .gallery)
        #expect(BuiltInTemplates.vinylTemplate.makeSchema().collection.browsingMode == .gallery)
        #expect(BuiltInTemplates.moviesTemplate.makeSchema().collection.browsingMode == .gallery)
        #expect(BuiltInTemplates.subscriptionsTemplate.makeSchema().collection.browsingMode == .list)
        #expect(BuiltInTemplates.subscriptionsTemplate.makeSchema().collection.galleryCardStyle == .framed)
    }

    @Test("GalleryCardContrastAnalyzer guarantees WCAG 2.1 AA/AAA contrast across dark, pure-white, vibrant, and split-tone images")
    func galleryCardContrastAnalyzerWCAGGuarantees() throws {
        func makeTestCGImage(
            width: Int = 64,
            height: Int = 48,
            pixelFill: (Int, Int) -> (UInt8, UInt8, UInt8)
        ) throws -> CGImage {
            var bytes = [UInt8](repeating: 255, count: width * height * 4)
            for y in 0..<height {
                for x in 0..<width {
                    let (r, g, b) = pixelFill(x, y)
                    let idx = (y * width + x) * 4
                    bytes[idx] = r
                    bytes[idx + 1] = g
                    bytes[idx + 2] = b
                    bytes[idx + 3] = 255
                }
            }
            let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
            let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            let ctx = try #require(
                CGContext(
                    data: &bytes,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: width * 4,
                    space: cs,
                    bitmapInfo: info
                )
            )
            return try #require(ctx.makeImage())
        }

        // 1. Dark studio backdrop -> White pill (`usesDarkPill == false`) + white adjacent text (>= 4.5:1 AA, >= 7.0:1 increased contrast)
        let darkImg = try makeTestCGImage { _, _ in (18, 22, 30) }
        let darkSpec = GalleryCardContrastAnalyzer.analyze(cgImage: darkImg)
        #expect(darkSpec.usesDarkPill == false)
        #expect(darkSpec.vignetteIsDark == true)
        #expect(darkSpec.pillTextContrastRatio >= 14.0)
        #expect(darkSpec.minimumAdjacentTextContrastRatio >= 4.5)

        let darkHighContrast = GalleryCardContrastAnalyzer.analyze(cgImage: darkImg, increasedContrast: true)
        #expect(darkHighContrast.minimumAdjacentTextContrastRatio >= 7.0)

        // 2. Pure white studio shot -> Dark charcoal pill (`usesDarkPill == true`) + dark adjacent ink (>= 4.5:1 AA, >= 7.0:1 increased contrast)
        let whiteImg = try makeTestCGImage { _, _ in (250, 250, 252) }
        let whiteSpec = GalleryCardContrastAnalyzer.analyze(cgImage: whiteImg)
        #expect(whiteSpec.usesDarkPill == true)
        #expect(whiteSpec.vignetteIsDark == false)
        #expect(whiteSpec.pillTextContrastRatio >= 14.0)
        #expect(whiteSpec.minimumAdjacentTextContrastRatio >= 4.5)

        let whiteHighContrast = GalleryCardContrastAnalyzer.analyze(cgImage: whiteImg, increasedContrast: true)
        #expect(whiteHighContrast.minimumAdjacentTextContrastRatio >= 7.0)

        // 3. Vibrant sunset orange (`BAD MONKEY`-style) -> high-contrast readable overlay
        let orangeImg = try makeTestCGImage { _, _ in (255, 94, 0) }
        let orangeSpec = GalleryCardContrastAnalyzer.analyze(cgImage: orangeImg)
        #expect(orangeSpec.pillTextContrastRatio >= 14.0)
        #expect(orangeSpec.minimumAdjacentTextContrastRatio >= 4.5)

        // 4. Split-tone adversarial bottom strip (left half pure white, right half pure black) -> still guarantees >= 4.5:1 everywhere
        let splitImg = try makeTestCGImage { x, _ in
            x < 32 ? (255, 255, 255) : (0, 0, 0)
        }
        let splitSpec = GalleryCardContrastAnalyzer.analyze(cgImage: splitImg)
        #expect(splitSpec.usesDarkPill == false)
        #expect(splitSpec.minimumAdjacentTextContrastRatio >= 4.5)
    }

    @Test("DocumentRecord.coverBanner, showAsDocumentBanner, and CollectionCardPreviewMode persist across unlocked & locked SQLite vaults")
    func documentCoverBannerAndCardPreviewModesPersistAndEncrypt() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("curio-cover-banner-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let memSecrets = InMemorySecretStore()
        let keyMgr = CurioVaultKeyManager(store: memSecrets)
        _ = try keyMgr.resolveOrCreateActiveKey()

        let dbURL = tempDir.appendingPathComponent("vault.sqlite")
        let db = try CurioDatabase(databaseURL: dbURL, vaultCipher: keyMgr)
        defer { db.close() }

        let bannerRef = MediaReference(sha256: String(repeating: "a", count: 64), fileExtension: "png", originalFilename: "banner.png", width: 1200, height: 420)
        let iconRef = MediaReference(sha256: String(repeating: "b", count: 64), fileExtension: "png", originalFilename: "icon.png", width: 96, height: 96)
        let posterRef = MediaReference(sha256: String(repeating: "c", count: 64), fileExtension: "png", originalFilename: "poster.png", width: 400, height: 600)

        var col = CollectionSchema(
            name: "Protected Studio Notes",
            iconName: "doc.richtext",
            accentHex: "#5856D6",
            isLocked: true,
            cardPreviewMode: .automatic
        )
        let titleF = FieldDefinition(collectionID: col.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        var iconF = FieldDefinition(collectionID: col.id, name: "Icon", kind: .image, sortOrder: 1, isCoverImage: true)
        let posterF = FieldDefinition(collectionID: col.id, name: "Poster", kind: .image, sortOrder: 2)

        try db.upsertCollection(col)
        try db.upsertField(titleF)
        try db.upsertField(iconF)
        try db.upsertField(posterF)

        // Regular .image fields (even with isCoverImage == true) must NOT become full-width document banners unless showAsDocumentBanner == true
        let docWithoutBanner = DocumentRecord(
            collectionID: col.id,
            coverBanner: nil,
            values: [titleF.id: .text("Note A"), iconF.id: .media(iconRef), posterF.id: .media(posterRef)]
        )
        #expect(docWithoutBanner.resolvedDocumentBannerMedia(fields: [titleF, iconF, posterF]) == nil)

        iconF.configuration.showAsDocumentBanner = true
        #expect(docWithoutBanner.resolvedDocumentBannerMedia(fields: [titleF, iconF, posterF])?.media == iconRef)
        iconF.configuration.showAsDocumentBanner = false

        // Per-document Notion coverBanner overrides and encrypts cleanly in locked SQLite vault
        let docWithBanner = DocumentRecord(
            collectionID: col.id,
            coverBanner: bannerRef,
            values: [titleF.id: .text("Note B"), iconF.id: .media(iconRef), posterF.id: .media(posterRef)]
        )
        try db.upsertDocument(docWithBanner, collectionFields: [titleF, iconF, posterF], collectionIsLocked: true)

        // Verify cardPreviewMode resolution across all 4 modes
        #expect(docWithBanner.resolvedCardPreviewMedia(in: col, fields: [titleF, iconF, posterF]) == iconRef)
        col.cardPreviewMode = .documentCover
        #expect(docWithBanner.resolvedCardPreviewMedia(in: col, fields: [titleF, iconF, posterF]) == bannerRef)
        col.cardPreviewMode = .specificImageField
        col.cardPreviewFieldID = posterF.id
        #expect(docWithBanner.resolvedCardPreviewMedia(in: col, fields: [titleF, iconF, posterF]) == posterRef)
        col.cardPreviewMode = .contentPreview
        #expect(docWithBanner.resolvedCardPreviewMedia(in: col, fields: [titleF, iconF, posterF]) == nil)
        try db.upsertCollection(col)

        let allFetchedCols = try db.fetchAllCollections()
        let fetchedCol = try #require(allFetchedCols.first(where: { $0.id == col.id }))
        #expect(fetchedCol.cardPreviewMode == CollectionCardPreviewMode.contentPreview)
        #expect(fetchedCol.cardPreviewFieldID == posterF.id)

        let (unlockedDocs, _) = try db.fetchAllDocuments(unlockedCollectionIDs: [col.id])
        let hydrated = try #require(unlockedDocs.first(where: { $0.id == docWithBanner.id }))
        #expect(hydrated.coverBanner == bannerRef)

        let (lockedDocs, _) = try db.fetchAllDocuments(unlockedCollectionIDs: [])
        let redacted = try #require(lockedDocs.first(where: { $0.id == docWithBanner.id }))
        #expect(redacted.coverBanner == nil)
    }

    @Test("Address / Map field parses coordinates offline, persists Small/Large map settings, encrypts locked vaults, indexes FTS5 & evaluates formulas")
    func addressMapFieldPersistenceEncryptionCodecsAndFormulas() throws {
        // 1. Offline coordinate & trailing-parenthesis parsing + bounds validation
        let directCoord = AddressFieldValue.parse(from: "37.3349, -122.0090")
        #expect(directCoord.hasValidCoordinates == true)
        #expect(abs((directCoord.latitude ?? 0) - 37.3349) < 0.0001)
        #expect(abs((directCoord.longitude ?? 0) - (-122.0090)) < 0.0001)

        let trailingCoord = AddressFieldValue.parse(from: "One Apple Park Way, Cupertino, CA (37.3349, -122.0090)")
        #expect(trailingCoord.address == "One Apple Park Way, Cupertino, CA")
        #expect(trailingCoord.hasValidCoordinates == true)
        #expect(trailingCoord.appleMapsURL?.host == "maps.apple.com")
        #expect(trailingCoord.appleMapsDirectionsURL?.host == "maps.apple.com")

        let invalidBounds = AddressFieldValue(address: "Out of Range", latitude: 95.0, longitude: -210.0)
        #expect(invalidBounds.hasValidCoordinates == false)
        #expect(invalidBounds.latitude == nil && invalidBounds.longitude == nil)
        #expect(invalidBounds.resolvedMapDisplay(fieldDefault: .large) == .large)

        var overridden = invalidBounds
        overridden.mapDisplayOverride = AddressMapDisplaySize.none
        #expect(overridden.resolvedMapDisplay(fieldDefault: .large) == AddressMapDisplaySize.none)

        // 2. SQLite round-trip, FTS5 indexing, Formulas, and locked AES-256-GCM vault sealing
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-address-map-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let secrets = InMemorySecretStore()
        let vaultMgr = CurioVaultKeyManager(store: secrets)
        _ = try vaultMgr.resolveOrCreateActiveKey()
        let dbURL = tempDir.appendingPathComponent("address.sqlite")
        let db = try CurioDatabase(databaseURL: dbURL, vaultCipher: vaultMgr)

        let placesCol = CollectionSchema(name: "Architecture Landmarks")
        let nameF = FieldDefinition(collectionID: placesCol.id, name: "Landmark", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let addrF = FieldDefinition(
            collectionID: placesCol.id,
            name: "Location",
            kind: .address,
            sortOrder: 1,
            configuration: FieldConfiguration(
                documentMapDisplay: .large,
                collectionMapDisplay: .small
            )
        )
        let inSFCheckF = FieldDefinition(
            collectionID: placesCol.id,
            name: "Is Bay Area",
            kind: .formula,
            sortOrder: 2,
            configuration: FieldConfiguration(formulaExpression: "CONTAINS({Location}, \"San Francisco\")")
        )

        try db.upsertCollection(placesCol)
        for f in [nameF, addrF, inSFCheckF] { try db.upsertField(f) }

        let placeValue = AddressFieldValue(
            address: "601 Montgomery St, San Francisco, CA 94111",
            label: "Transamerica Pyramid",
            latitude: 37.7952,
            longitude: -122.4028,
            mapDisplayOverride: .small
        )
        let doc = DocumentRecord(
            collectionID: placesCol.id,
            values: [
                nameF.id: .text("Transamerica Center"),
                addrF.id: .address(placeValue)
            ]
        )
        try db.upsertDocument(doc, collectionFields: [nameF, addrF, inSFCheckF], collectionIsLocked: false)

        let fetchedFields = try db.fetchAllFields()
        let hydratedAddrField = try #require(fetchedFields.first(where: { $0.id == addrF.id }))
        #expect(hydratedAddrField.configuration.documentMapDisplay == .large)
        #expect(hydratedAddrField.configuration.collectionMapDisplay == .small)

        let (loadedDocs, invIdx) = try db.fetchAllDocuments()
        let hydratedDoc = try #require(loadedDocs.first(where: { $0.id == doc.id }))
        #expect(hydratedDoc.values[addrF.id] == .address(placeValue))

        // FTS5 search finds both label and street address
        #expect(try db.searchDocumentIDsFTS(query: "Montgomery") == [doc.id])
        #expect(try db.searchDocumentIDsFTS(query: "Transamerica") == [doc.id])

        // Formula engine evaluates address summary cleanly
        let ctx = FormulaEvaluationContext(
            fieldsByCollection: [placesCol.id: [nameF, addrF, inSFCheckF]],
            documentsByID: [hydratedDoc.id: hydratedDoc],
            inverseLinksIndex: invIdx
        )
        #expect(FormulaAndSummaryEngine.evaluateField(inSFCheckF, for: hydratedDoc, in: ctx) == .boolean(true))

        // CSV import infers `.address` for "Headquarters" / "Street Address" while keeping "Email Address" as `.email`
        let csvSample = "Title,Headquarters,Email Address\r\nStudio A,\"500 Terry Francois Blvd, San Francisco, CA\",team@studio.example\r\n"
        let parsedCSV = try CSVAndJSONCodec.importCSVAsNewCollection(data: Data(csvSample.utf8), suggestedName: "Studios")
        #expect(parsedCSV.fields.first(where: { $0.name == "Headquarters" })?.kind == .address)
        #expect(parsedCSV.fields.first(where: { $0.name == "Email Address" })?.kind == .email)

        // Locked vault encrypts `.address` payload with zero plaintext canary bytes on disk
        let lockedCol = CollectionSchema(name: "Private Safe Houses", isLocked: true)
        let lTitle = FieldDefinition(collectionID: lockedCol.id, name: "Code", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let lAddr = FieldDefinition(collectionID: lockedCol.id, name: "Safe Address", kind: .address, sortOrder: 1)
        try db.upsertCollection(lockedCol)
        try db.upsertField(lTitle)
        try db.upsertField(lAddr)

        let canaryStreet = "9942-SECRET-ZURICH-BAHNHOFSTRASSE-CANARY"
        let lockedDoc = DocumentRecord(
            collectionID: lockedCol.id,
            values: [
                lTitle.id: .text("Site Alpha"),
                lAddr.id: .address(AddressFieldValue(address: canaryStreet, latitude: 47.3717, longitude: 8.5386))
            ]
        )
        try db.upsertDocument(lockedDoc, collectionFields: [lTitle, lAddr], collectionIsLocked: true)
        try db.compactAndWipeFreeSpace()

        let rawBytes = try Data(contentsOf: dbURL)
        #expect(rawBytes.range(of: Data(canaryStreet.utf8)) == nil)
        #expect(try db.searchDocumentIDsFTS(query: "BAHNHOFSTRASSE").isEmpty)
    }

    @Test("Smart Home Matter, Water Habit templates, and Showcase Shortcuts evaluate live formulas and redact secret pairing codes")
    func smartHomeHydrationTemplatesAndShowcaseShortcuts() throws {
        // 1. Smart Home & Matter Template: encrypted pairing code + QR photo + Days Since Battery Swap formula
        let (shCol, shFields, _) = BuiltInTemplates.smartHomeMatterTemplate.makeSchema()
        #expect(BuiltInTemplates.all.contains(where: { $0.id == "smarthome" }))

        let deviceField = try #require(shFields.first(where: { $0.name == "Device" }))
        let qrField = try #require(shFields.first(where: { $0.name == "Setup Sticker / QR Photo" }))
        let codeField = try #require(shFields.first(where: { $0.name == "Matter / Pairing Code" }))
        let swapDateField = try #require(shFields.first(where: { $0.name == "Last Battery Swap" }))
        let powerField = try #require(shFields.first(where: { $0.name == "Power / Battery" }))
        let daysSinceField = try #require(shFields.first(where: { $0.name == "Days Since Battery Swap" }))
        let healthField = try #require(shFields.first(where: { $0.name == "Battery Health" }))

        #expect(qrField.kind == .image && qrField.isCoverImage)
        #expect(codeField.kind == .secret)

        let tenDaysAgo = Date().addingTimeInterval(-10 * 86_400)
        let staleDaysAgo = Date().addingTimeInterval(-320 * 86_400)
        let sensorWithSwap = DocumentRecord(
            collectionID: shCol.id,
            values: [
                deviceField.id: .text("Aqara Door Sensor P2"),
                powerField.id: .select("CR123A"),
                codeField.id: .text("3497-0112-332"),
                swapDateField.id: .date(tenDaysAgo)
            ]
        )
        let staleSensor = DocumentRecord(
            collectionID: shCol.id,
            values: [
                deviceField.id: .text("Eve Motion"),
                powerField.id: .select("CR2032"),
                swapDateField.id: .date(staleDaysAgo)
            ]
        )
        let wiredPlugNoSwap = DocumentRecord(
            collectionID: shCol.id,
            values: [
                deviceField.id: .text("Eve Energy Smart Plug"),
                powerField.id: .select("Mains / Wired"),
                codeField.id: .text("1184-9920-441")
            ]
        )
        let shContext = FormulaEvaluationContext(
            fieldsByCollection: [shCol.id: shFields],
            documentsByID: [
                sensorWithSwap.id: sensorWithSwap,
                staleSensor.id: staleSensor,
                wiredPlugNoSwap.id: wiredPlugNoSwap
            ]
        )

        let evaluatedDays = FormulaAndSummaryEngine.evaluateField(daysSinceField, for: sensorWithSwap, in: shContext)
        #expect((evaluatedDays.numericValue ?? 0) >= 9 && (evaluatedDays.numericValue ?? 0) <= 11)
        let emptySwapDays = FormulaAndSummaryEngine.evaluateField(daysSinceField, for: wiredPlugNoSwap, in: shContext)
        #expect(emptySwapDays.numericValue == 0)
        #expect(FormulaAndSummaryEngine.evaluateField(healthField, for: sensorWithSwap, in: shContext).stringValue == "Good")
        #expect(FormulaAndSummaryEngine.evaluateField(healthField, for: staleSensor, in: shContext).stringValue == "Replace Soon")
        #expect(FormulaAndSummaryEngine.evaluateField(healthField, for: wiredPlugNoSwap, in: shContext).stringValue == "Wired")

        // Plaintext JSON/CSV export must strip the `.secret` Matter pairing code
        let safeFields = shFields.filter { $0.kind != .secret }
        let exportedJSON = String(
            data: SpreadsheetBridgeCodec.encodeJSONRecordsData(
                collection: shCol,
                fields: safeFields,
                documents: [sensorWithSwap],
                context: shContext
            ),
            encoding: .utf8
        ) ?? ""
        #expect(exportedJSON.contains("Aqara Door Sensor P2"))
        #expect(!exportedJSON.contains("3497-0112-332"))

        // 2. Water & Habit Log Template: live oz -> mL conversion + % of 64 oz goal + Summary Rollup
        let (hyCol, hyFields, _) = BuiltInTemplates.hydrationHabitTemplate.makeSchema()
        #expect(BuiltInTemplates.all.contains(where: { $0.id == "hydration" }))

        let entryField = try #require(hyFields.first(where: { $0.name == "Entry" }))
        let ozField = try #require(hyFields.first(where: { $0.name == "Amount (oz)" }))
        let mlField = try #require(hyFields.first(where: { $0.name == "Amount (mL)" }))
        let goalField = try #require(hyFields.first(where: { $0.name == "Share of 64 oz Goal" }))

        let drink1 = DocumentRecord(
            collectionID: hyCol.id,
            values: [entryField.id: .text("Morning Bottle"), ozField.id: .decimal(16)]
        )
        let drink2 = DocumentRecord(
            collectionID: hyCol.id,
            values: [entryField.id: .text("Post-Workout"), ozField.id: .decimal(32)]
        )
        let hyContext = FormulaEvaluationContext(
            fieldsByCollection: [hyCol.id: hyFields],
            documentsByID: [drink1.id: drink1, drink2.id: drink2]
        )

        let ml1 = FormulaAndSummaryEngine.evaluateField(mlField, for: drink1, in: hyContext)
        #expect(ml1.numericValue == 473)
        let goal1 = FormulaAndSummaryEngine.evaluateField(goalField, for: drink1, in: hyContext)
        #expect(goal1.formatted(for: goalField) == "25%")

        let totalOz = FormulaAndSummaryEngine.computeAggregate(
            function: .sum,
            field: ozField,
            documents: [drink1, drink2],
            context: hyContext
        )
        #expect(totalOz.numericValue == 48)

        // 3. Verify all 6 Showcase Shortcut specs & signed `.shortcut` files exist
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // CurioCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // CurioCore
            .deletingLastPathComponent() // Packages
            .deletingLastPathComponent() // repo root
        let shortcutsDir = repoRoot.appendingPathComponent("Curio/Resources/StarterShortcuts", isDirectory: true)

        #expect(CurioShortcutShowcaseCatalog.workflows.count == 8)
        for wf in CurioShortcutShowcaseCatalog.workflows {
            #expect(!wf.steps.isEmpty)
            #expect(!wf.automationTrigger.isEmpty)
            if let tplID = wf.recommendedTemplateID {
                #expect(BuiltInTemplates.all.contains(where: { $0.id == tplID }))
            }
            let fileURL = shortcutsDir.appendingPathComponent("\(wf.shortcutFileName).shortcut")
            let attrs = try FileManager.default.attributesOfItem(atPath: fileURL.path)
            let size = (attrs[.size] as? NSNumber)?.intValue ?? 0
            #expect(size > 1_000)
        }
    }

    @Test("Engaging BuiltInTemplates lineup and StarterWorkspaceShowcase evaluate live Maps, Gallery artwork, and collector/trip formulas")
    func engagingTemplatesAndStarterMediaShowcase() throws {
        // 1. Top of BuiltInTemplates.all leads with Places, Wishlist, Recipes, Subscriptions, Tasting, Collectibles & Trips
        let topIDs = Array(BuiltInTemplates.all.prefix(7).map(\.id))
        #expect(topIDs == ["places", "wishlist", "recipes", "subscriptions", "tasting", "collectibles", "trips"])

        // 2. Places & Restaurants template enables Collection & Document Apple Maps pins out of the box
        let (placesCol, placesFields, _) = BuiltInTemplates.placesTemplate.makeSchema()
        #expect(placesCol.resolvedItemSingular == "Place")
        let locField = try #require(placesFields.first(where: { $0.kind == .address }))
        #expect(locField.configuration.documentMapDisplay == .small)
        #expect(locField.configuration.collectionMapDisplay == .small)

        // 3. Watches, Sneakers & Grails template evaluates live Market Value - Paid Price Gain/Loss
        let (colCol, colFields, _) = BuiltInTemplates.collectiblesTemplate.makeSchema()
        #expect(colCol.browsingMode == .gallery)
        let paidF = try #require(colFields.first(where: { $0.name == "Paid Price" }))
        let marketF = try #require(colFields.first(where: { $0.name == "Market Value" }))
        let gainF = try #require(colFields.first(where: { $0.name == "Gain / Loss" }))
        let grailPiece = DocumentRecord(
            collectionID: colCol.id,
            values: [paidF.id: .decimal(420.00), marketF.id: .decimal(695.00)]
        )
        let colCtx = FormulaEvaluationContext(
            fieldsByCollection: [colCol.id: colFields],
            documentsByID: [grailPiece.id: grailPiece]
        )
        #expect(FormulaAndSummaryEngine.evaluateField(gainF, for: grailPiece, in: colCtx).numericValue == 275.0)

        // 4. Trips & Bucket List template evaluates Nights formula cleanly
        let (tripsCol, tripsFields, _) = BuiltInTemplates.tripsTemplate.makeSchema()
        let startF = try #require(tripsFields.first(where: { $0.name == "Start Date" }))
        let endF = try #require(tripsFields.first(where: { $0.name == "End Date" }))
        let nightsF = try #require(tripsFields.first(where: { $0.name == "Nights" }))
        let start = Date(timeIntervalSince1970: 1_780_000_000)
        let end = start.addingTimeInterval(5 * 86_400)
        let kyotoTrip = DocumentRecord(
            collectionID: tripsCol.id,
            values: [startF.id: .date(start), endF.id: .date(end)]
        )
        let tripsCtx = FormulaEvaluationContext(
            fieldsByCollection: [tripsCol.id: tripsFields],
            documentsByID: [kyotoTrip.id: kyotoTrip]
        )
        #expect(FormulaAndSummaryEngine.evaluateField(nightsF, for: kyotoTrip, in: tripsCtx).numericValue == 5.0)

        // 5. StarterWorkspaceShowcase generates offline card artwork in MediaVault and populates live Apple Maps coordinates
        let tempVaultDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-starter-vault-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempVaultDir) }
        let mediaVault = try MediaVault(rootDirectory: tempVaultDir)
        let starter = BuiltInTemplates.makeStarterShowcaseWorkspace(mediaVault: mediaVault)

        let mediaCount = starter.documents.reduce(0) { acc, doc in
            acc + doc.values.values.filter {
                if case .media = $0 { return true }
                return false
            }.count
        }
        #expect(mediaCount == 16)

        let mapPinCount = starter.documents.reduce(0) { acc, doc in
            acc + doc.values.values.filter {
                if case .address(let addr) = $0 {
                    return addr.latitude != nil && addr.longitude != nil
                }
                return false
            }.count
        }
        #expect(mapPinCount == 4)
    }

    @Test("Exclusive single Title field replacement demotes previous Title field in memory and SQLite")
    @MainActor
    func exclusiveSingleTitleFieldReplacement() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-single-title-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let secretStore = InMemorySecretStore()
        let keyring = try CurioSyncKeyring(secretStore: secretStore, defaultDeviceName: "TestMac", platform: "macOS")
        let session = try CurioVaultSessionStore(
            storageRootURL: tempDir,
            databaseFilename: "TitleExclusivity.sqlite",
            secretStore: secretStore,
            syncKeyring: keyring
        )

        let col = CollectionSchema(name: "Studio & Gear")
        try session.updateCollection(col, scheduleSync: false)

        let fieldA = FieldDefinition(collectionID: col.id, name: "Item Name", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let fieldB = FieldDefinition(collectionID: col.id, name: "Model", kind: .text, sortOrder: 1, showInTable: true)
        var fieldC = FieldDefinition(collectionID: col.id, name: "Serial Code", kind: .text, sortOrder: 2, showInTable: false, showInCard: false)
        try session.saveField(fieldA, scheduleSync: false)
        try session.saveField(fieldB, scheduleSync: false)
        try session.saveField(fieldC, scheduleSync: false)

        let doc = try session.upsertDocument(
            DocumentRecord(
                collectionID: col.id,
                values: [
                    fieldA.id: .text("MacBook Pro"),
                    fieldB.id: .text("M4 Max"),
                    fieldC.id: .text("MBP-2026-01")
                ]
            ),
            scheduleSync: false
        )
        #expect(doc.primaryTitle(fields: session.fieldsByCollection[col.id] ?? []) == "MacBook Pro")

        // Promote `fieldC` (which previously even had `showInList == false`) to `.title`
        fieldC.listStyle = .title
        #expect(fieldC.isPrimaryTitle == true)
        #expect(fieldC.showInList == true)
        try session.saveField(fieldC, scheduleSync: false)

        let liveFields = session.fieldsByCollection[col.id] ?? []
        let primaryFields = liveFields.filter(\.isPrimaryTitle)
        #expect(primaryFields.count == 1)
        #expect(primaryFields.first?.id == fieldC.id)
        #expect(liveFields.first(where: { $0.id == fieldA.id })?.isPrimaryTitle == false)
        #expect(liveFields.first(where: { $0.id == fieldA.id })?.listStyle == .detail)
        #expect(doc.primaryTitle(fields: liveFields) == "MBP-2026-01")

        // Verify SQLite persistence across reloadFromDatabase()
        try session.reloadFromDatabase()
        let reloadedFields = session.fieldsByCollection[col.id] ?? []
        #expect(reloadedFields.filter(\.isPrimaryTitle).map(\.id) == [fieldC.id])
        #expect(doc.primaryTitle(fields: reloadedFields) == "MBP-2026-01")
    }

    @Test("Show in list, Show in document, and Hide if empty visibility matrix across list rows and grouped document cards")
    @MainActor
    func fieldVisibilityAndHideIfEmptyMatrix() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-vis-matrix-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let secretStore = InMemorySecretStore()
        let keyring = try CurioSyncKeyring(secretStore: secretStore, defaultDeviceName: "TestPad", platform: "iPadOS")
        let session = try CurioVaultSessionStore(
            storageRootURL: tempDir,
            databaseFilename: "VisibilityMatrix.sqlite",
            secretStore: secretStore,
            syncKeyring: keyring
        )

        let col = CollectionSchema(name: "Gear")
        try session.updateCollection(col, scheduleSync: false)

        let titleF = FieldDefinition(collectionID: col.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)

        // 1. Both list + doc ON, hideIfEmpty ON, with addDividerAfter ON
        var hideEmptyBothF = FieldDefinition(collectionID: col.id, name: "Notes", kind: .text, sortOrder: 1)
        hideEmptyBothF.showInList = true
        hideEmptyBothF.showInDocument = true
        hideEmptyBothF.configuration.hideIfEmpty = true
        hideEmptyBothF.configuration.addDividerAfter = true

        // 2. Both list + doc ON, hideIfEmpty OFF
        var showEmptyBothF = FieldDefinition(collectionID: col.id, name: "Warranty", kind: .text, sortOrder: 2)
        showEmptyBothF.showInList = true
        showEmptyBothF.showInDocument = true
        showEmptyBothF.configuration.hideIfEmpty = false

        // 3. Document ONLY (showInList OFF, showInDocument ON), hideIfEmpty OFF
        var docOnlyEmptyF = FieldDefinition(collectionID: col.id, name: "Location", kind: .text, sortOrder: 3)
        docOnlyEmptyF.showInList = false
        docOnlyEmptyF.showInDocument = true
        docOnlyEmptyF.configuration.hideIfEmpty = false

        // 4. List ONLY (showInList ON, showInDocument OFF), hideIfEmpty OFF
        var listOnlyF = FieldDefinition(collectionID: col.id, name: "Category", kind: .text, sortOrder: 4)
        listOnlyF.showInList = true
        listOnlyF.showInDocument = false
        listOnlyF.configuration.hideIfEmpty = false

        // 5 & 6. Additional `showInList` fields to verify >3 list fields all display without cap
        var extraList1 = FieldDefinition(collectionID: col.id, name: "Quantity", kind: .integer, sortOrder: 5)
        extraList1.showInList = true
        extraList1.showInDocument = true
        var extraList2 = FieldDefinition(collectionID: col.id, name: "Unit Price", kind: .currency, sortOrder: 6)
        extraList2.showInList = true
        extraList2.showInDocument = true

        for f in [titleF, hideEmptyBothF, showEmptyBothF, docOnlyEmptyF, listOnlyF, extraList1, extraList2] {
            try session.saveField(f, scheduleSync: false)
        }

        let sparseDoc = try session.upsertDocument(
            DocumentRecord(
                collectionID: col.id,
                values: [
                    titleF.id: .text("Studio Monitor"),
                    hideEmptyBothF.id: .text("   "),
                    showEmptyBothF.id: .empty,
                    docOnlyEmptyF.id: .empty,
                    listOnlyF.id: .empty,
                    extraList1.id: .integer(2),
                    extraList2.id: .decimal(999)
                ]
            ),
            scheduleSync: false
        )

        let allFields = session.fieldsByCollection[col.id] ?? []
        let shownInListIDs = allFields
            .filter { session.shouldDisplayFieldInList($0, on: sparseDoc, collectionFields: allFields) }
            .map(\.id)

        // `hideEmptyBothF` (empty + hideIfEmpty=true) and `docOnlyEmptyF` (showInList=false) are excluded;
        // all 4 other `showInList` fields (including empty ones with hideIfEmpty=false) are included!
        #expect(shownInListIDs == [showEmptyBothF.id, listOnlyF.id, extraList1.id, extraList2.id])

        let shownInDocIDs = allFields
            .filter { session.shouldDisplayFieldInDocument($0, on: sparseDoc, collectionFields: allFields) }
            .map(\.id)
        #expect(shownInDocIDs == [titleF.id, showEmptyBothF.id, docOnlyEmptyF.id, extraList1.id, extraList2.id])

        // Verify groupedFieldCards excludes `hideEmptyBothF` and `listOnlyF` in read mode while preserving the divider after `hideEmptyBothF`
        let readCards = session.groupedFieldCards(
            for: col.id,
            includeHidden: false,
            editableOnly: false,
            evaluatingVisibilityFor: sparseDoc
        )
        #expect(readCards.count == 2)
        #expect(readCards[0].map(\.id) == [titleF.id])
        #expect(readCards[1].map(\.id) == [showEmptyBothF.id, docOnlyEmptyF.id, extraList1.id, extraList2.id])

        // Verify edit mode (`includeHidden: true, editableOnly: true`) still exposes `hideEmptyBothF` and `listOnlyF` for editing
        let editFieldIDs = session.groupedFieldCards(
            for: col.id,
            includeHidden: true,
            editableOnly: true,
            evaluatingVisibilityFor: sparseDoc
        ).flatMap { $0 }.map(\.id)
        #expect(editFieldIDs.contains(hideEmptyBothF.id))
        #expect(editFieldIDs.contains(listOnlyF.id))
    }

    @Test("CSV, Spreadsheet Sync, and Clipboard imports infer image_url columns, respect Offline Mode, deduplicate remote downloads, and ingest inline data:image URIs")
    @MainActor
    func csvAndDataImportImageLinksEndToEnd() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-csv-images-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let suiteName = "com.curiodb.tests.csvimages.\(UUID().uuidString)"
        let isolatedDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }
        let testPolicy = CurioPrivacyPolicy(defaults: isolatedDefaults)
        testPolicy.isOfflineModeEnabled = true

        // Generate a valid 24x24 PNG in memory
        let pngBytes = try Self.makeSolidPNGData(width: 24, height: 24)
        let inlineDataURI = "data:image/png;base64,\(pngBytes.base64EncodedString())"

        // 1. Verify SSRF & unsafe scheme rejection on image URL normalization + Cloudinary comma preservation
        #expect(FieldValue.normalizedRemoteImageURL(from: "file:///etc/passwd") == nil)
        #expect(FieldValue.normalizedRemoteImageURL(from: "http://127.0.0.1/shoe.png") == nil)
        #expect(FieldValue.normalizedRemoteImageURL(from: "https://192.168.1.50/shoe.jpg") == nil)
        #expect(FieldValue.normalizedRemoteImageURL(from: "shoe.jpg (http://images.stockx.com/images/Chicago.jpg)")?.absoluteString == "https://images.stockx.com/images/Chicago.jpg")
        let cloudinaryGroup = FieldValue.extractMultipleImageSources(
            from: "https://res.cloudinary.com/demo/image/upload/w_400,h_400,c_fill/shoe1.jpg; https://images.stockx.com/images/shoe2.jpg"
        )
        #expect(cloudinaryGroup.count == 2)
        #expect(cloudinaryGroup[0].contains("w_400,h_400,c_fill"))

        // 2. Sneaker-style CSV (`id,name,brand,retail_price_usd,image_url,website`)
        let csvText = """
        id,name,brand,retail_price_usd,image_url,website
        SNK-001,"Air Jordan 1 High OG ""Chicago\""",Jordan,65.00,https://images.stockx.com/images/Air-Jordan-1-OG-Chicago-1985-Product.jpg,https://stockx.com/air-jordan-1
        SNK-002,"Air Jordan 1 Retro ""ChicagoDuplicate\""",Jordan,190.00,https://images.stockx.com/images/Air-Jordan-1-OG-Chicago-1985-Product.jpg,https://stockx.com/air-jordan-1-retro
        SNK-003,Inline Data Sneaker,Nike,150.00,"\(inlineDataURI)",https://nike.com
        SNK-004,Broken Link Sneaker,Nike SB,130.00,https://images.stockx.com/images/missing-404.jpg,https://nike.com/sb
        """

        let session = try CurioVaultSessionStore(
            storageRootURL: tempDir,
            secretStore: InMemorySecretStore()
        )
        defer { session.close() }

        let fetchedURLBox = LockedTestBox<String>()
        session.customRemoteImageFetcher = { url in
            fetchedURLBox.append(url.absoluteString)
            if url.absoluteString.contains("missing-404") {
                throw CurioSecurityError.invalidImagePayload
            }
            return pngBytes
        }

        // Parse & import while global Offline Mode is ON (default)
        let prevGlobalOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        CurioPrivacyPolicy.shared.isOfflineModeEnabled = true
        defer { CurioPrivacyPolicy.shared.isOfflineModeEnabled = prevGlobalOffline }

        let imported = try session.importCSVDataAsCollection(
            Data(csvText.utf8),
            suggestedName: "Sneaker Collection",
            scheduleSync: false
        )
        let col = imported.collection
        let colFields = session.fields(for: col.id)

        let nameField = try #require(colFields.first(where: { $0.name == "name" }))
        let brandField = try #require(colFields.first(where: { $0.name == "brand" }))
        let imageField = try #require(colFields.first(where: { $0.name == "image_url" }))
        let websiteField = try #require(colFields.first(where: { $0.name == "website" }))

        #expect(nameField.isPrimaryTitle)
        #expect(brandField.isSubtitle)
        #expect(imageField.kind == .image && imageField.isCoverImage)
        #expect(websiteField.kind == .url)

        // Inline data:image URI ingests immediately even in Offline Mode, while remote URLs make 0 network requests!
        #expect(fetchedURLBox.values.isEmpty)
        #expect(session.pendingRemoteImageCount(in: col.id) == 3)
        let docsBeforeOnline = session.documents(in: col.id)
        let inlineDoc = try #require(docsBeforeOnline.first(where: { $0.primaryTitle(fields: colFields) == "Inline Data Sneaker" }))
        #expect(inlineDoc.resolvedCardPreviewMedia(in: col, fields: colFields) != nil)

        // Hydrating while testPolicy is offline still performs 0 network fetches
        let offlineHydrated = await session.hydratePendingRemoteImages(in: col.id, policy: testPolicy)
        #expect(offlineHydrated == 0)
        #expect(fetchedURLBox.values.isEmpty)

        // 3. Turn Offline Mode OFF on testPolicy -> remote images hydrate, duplicate URL is fetched ONLY ONCE!
        testPolicy.isOfflineModeEnabled = false
        let hydratedCount = await session.hydratePendingRemoteImages(in: col.id, policy: testPolicy)
        #expect(hydratedCount == 2)
        #expect(fetchedURLBox.values.count == 2) // 1 unique Chicago URL + 1 missing-404 URL

        let docsAfterOnline = session.documents(in: col.id)
        let snk1 = try #require(docsAfterOnline.first(where: { $0.primaryTitle(fields: colFields).contains("1 High OG") }))
        let snk2 = try #require(docsAfterOnline.first(where: { $0.primaryTitle(fields: colFields).contains("ChicagoDuplicate") }))
        let snk4 = try #require(docsAfterOnline.first(where: { $0.primaryTitle(fields: colFields) == "Broken Link Sneaker" }))

        let media1 = try #require(snk1.resolvedCardPreviewMedia(in: col, fields: colFields))
        let media2 = try #require(snk2.resolvedCardPreviewMedia(in: col, fields: colFields))
        #expect(media1.sha256 == media2.sha256)

        // Broken 404 link retains its URL text & records failure message without crashing sibling rows
        if case .text(let preservedURL) = snk4.values[imageField.id] {
            #expect(preservedURL == "https://images.stockx.com/images/missing-404.jpg")
            #expect(session.remoteImageFailureMessage(for: preservedURL) != nil)
        } else {
            Issue.record("Expected broken remote image URL to remain preserved on field")
        }

        // 4. Spreadsheet Sync with blank image cell preserves existing local MediaVault photo, while new row URL hydrates!
        let syncTSV = "name\tretail_price_usd\timage_url\nInline Data Sneaker\t175.00\t\nNew Grail\t220.00\thttps://images.stockx.com/images/New-Grail.jpg\n"
        let plan = try session.upsertSpreadsheetData(Data(syncTSV.utf8), into: col.id, scheduleSync: false)
        #expect(plan.updatedDocuments.count == 1)
        #expect(plan.insertedDocuments.count == 1)

        let updatedInlineDoc = try #require(session.documents(in: col.id).first(where: { $0.id == inlineDoc.id }))
        #expect(updatedInlineDoc.resolvedCardPreviewMedia(in: col, fields: colFields) != nil)

        let syncedHydrated = await session.hydratePendingRemoteImages(in: col.id, policy: testPolicy)
        #expect(syncedHydrated == 1)
        let newGrailDoc = try #require(session.documents(in: col.id).first(where: { $0.primaryTitle(fields: colFields) == "New Grail" }))
        #expect(newGrailDoc.resolvedCardPreviewMedia(in: col, fields: colFields) != nil)
    }

    @Test("CurioDatabase self-heals missing deleted_entities at V12 and createBlankCollection creates strictly a single Text Title field")
    @MainActor
    func selfHealsDeletedEntitiesTableAndBlankCollectionHasOnlyTitleTextField() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-selfheal-blank-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let dbURL = tempDir.appendingPathComponent("CurioLibrary.sqlite")
        let secrets = InMemorySecretStore()

        // 1. Seed a database, then drop `deleted_entities` while keeping `schema_migrations` at version 12
        do {
            let store = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: secrets)
            _ = try store.createCollectionFromTemplate(BuiltInTemplates.placesTemplate)
            store.close()

            var rawDB: OpaquePointer?
            #expect(sqlite3_open(dbURL.path, &rawDB) == SQLITE_OK)
            if let rawDB {
                _ = sqlite3_exec(rawDB, "DROP TABLE IF EXISTS deleted_entities;", nil, nil, nil)
                sqlite3_close(rawDB)
            }
        }

        // 2. Re-open CurioVaultSessionStore: `ensureLatestSchemaIntegrity()` must restore `deleted_entities`
        //    and `createBlankCollection` must succeed with strictly 1 Text (`Title`) field.
        let reopened = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: secrets)
        defer { reopened.close() }

        let blankCol = try reopened.createBlankCollection(name: "Scratchpad")
        let blankFields = reopened.fieldsByCollection[blankCol.id] ?? []
        #expect(blankFields.count == 1)
        #expect(blankFields.first?.name == "Title")
        #expect(blankFields.first?.kind == .text)
        #expect(blankFields.first?.isPrimaryTitle == true)
    }

    @Test("ChartFieldIntelligence excludes barcodes/IDs, separates intensive vs additive metrics, promotes years/eras, and bounds Donut center text")
    func chartFieldIntelligenceAndDonutCenterFitBounds() throws {
        // 1. DonutCenterFitGeometry enforces inscribed chord inside min(width, height) and hides text when hole is too small
        let phonePlot = DonutCenterFitGeometry(plotWidth: 320, plotHeight: 196, innerRadiusRatio: 0.62, radialClearance: 9.0)
        #expect(phonePlot.canDisplayText == true)
        #expect(phonePlot.outerDiameter == 196)
        // Inscribed box corners must lie strictly inside (innerRadius - radialClearance)
        let cornerRadius = hypot(phonePlot.maxChordWidth * 0.5, phonePlot.maxBoxHeight * 0.5)
        #expect(cornerRadius <= phonePlot.innerRadius - 8.5)

        let tinyPlot = DonutCenterFitGeometry(plotWidth: 260, plotHeight: 72, innerRadiusRatio: 0.62, radialClearance: 9.0)
        #expect(tinyPlot.canDisplayText == false)
        #expect(tinyPlot.maxChordWidth == 0)

        // 2. Sneaker collection schema with barcodes, anonymous 12-digit GTINs, calendar years, discrete era text, intensive size/rating, and additive price
        let col = CollectionSchema(name: "sneaker_collection", itemSingularName: "pair", itemPluralName: "pairs")
        let titleF = FieldDefinition(collectionID: col.id, name: "model_name", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let upcF = FieldDefinition(collectionID: col.id, name: "upc_barcode", kind: .integer, sortOrder: 1)
        let anonGtinF = FieldDefinition(collectionID: col.id, name: "product_tag", kind: .integer, sortOrder: 2)
        let yearF = FieldDefinition(collectionID: col.id, name: "release_year", kind: .integer, sortOrder: 3)
        let eraF = FieldDefinition(collectionID: col.id, name: "era", kind: .text, sortOrder: 4)
        let condF = FieldDefinition(collectionID: col.id, name: "condition", kind: .select, sortOrder: 5)
        let sizeF = FieldDefinition(collectionID: col.id, name: "shoe_size", kind: .decimal, sortOrder: 6)
        let ratingF = FieldDefinition(collectionID: col.id, name: "rating", kind: .rating, sortOrder: 7)
        let priceF = FieldDefinition(collectionID: col.id, name: "retail_price", kind: .currency, sortOrder: 8)
        let fields = [titleF, upcF, anonGtinF, yearF, eraF, condF, sizeF, ratingF, priceF]

        let sampleRows: [(String, Int64, Int64, Int64, String, String, Double, Double, Double)] = [
            ("Jordan 1 Chicago", 888256942149, 194955821041, 1985, "1980s", "Deadstock (DS)", 10.5, 5, 180),
            ("Jordan 3 Black Cement", 321633024364, 194955821042, 1994, "1990s", "VNDS (9.5/10)", 11.0, 5, 200),
            ("Dunk Low Panda", 261755108367, 194955821043, 2021, "2020s", "Used - Very Good", 10.0, 4, 110),
            ("Air Max 95 Neon", 196190519686, 194955821044, 1995, "1990s", "Deadstock (DS)", 10.5, 5, 175)
        ]
        let docs: [DocumentRecord] = sampleRows.map { row in
            DocumentRecord(
                collectionID: col.id,
                values: [
                    titleF.id: .text(row.0),
                    upcF.id: .integer(row.1),
                    anonGtinF.id: .integer(row.2),
                    yearF.id: .integer(row.3),
                    eraF.id: .text(row.4),
                    condF.id: .select(row.5),
                    sizeF.id: .decimal(row.6),
                    ratingF.id: .decimal(row.7),
                    priceF.id: .decimal(row.8)
                ]
            )
        }
        let ctx = FormulaEvaluationContext(
            fieldsByCollection: [col.id: fields],
            documentsByID: Dictionary(uniqueKeysWithValues: docs.map { ($0.id, $0) })
        )

        let profile = ChartFieldIntelligence.analyzeCollection(
            collection: col,
            fields: fields,
            documents: docs,
            context: ctx
        )

        // Barcodes & 12-digit GTINs must NEVER appear in summable, averagable, or category lists
        let summableIDs = Set(profile.summableFields.map(\.id))
        let averagableIDs = Set(profile.averagableFields.map(\.id))
        let categoryIDs = Set(profile.categoryFields.map(\.id))

        #expect(!summableIDs.contains(upcF.id))
        #expect(!averagableIDs.contains(upcF.id))
        #expect(!categoryIDs.contains(upcF.id))
        #expect(!summableIDs.contains(anonGtinF.id))
        #expect(!averagableIDs.contains(anonGtinF.id))

        // Additive price supports both Sum and Average; intensive shoe_size and rating support Average ONLY (never Sum)
        #expect(summableIDs.contains(priceF.id))
        #expect(averagableIDs.contains(priceF.id))
        #expect(!summableIDs.contains(sizeF.id))
        #expect(averagableIDs.contains(sizeF.id))
        #expect(!summableIDs.contains(ratingF.id))
        #expect(averagableIDs.contains(ratingF.id))

        // Calendar year and low-cardinality discrete text ("era") become group-by dimensions without comma formatting
        #expect(!summableIDs.contains(yearF.id))
        #expect(!averagableIDs.contains(yearF.id))
        #expect(categoryIDs.contains(yearF.id))
        #expect(categoryIDs.contains(eraF.id))
        #expect(profile.temporalYearFieldIDs.contains(yearF.id))
        #expect(ChartFieldIntelligence.categoryBucketNames(for: yearF, on: docs[0], temporalYearFieldIDs: profile.temporalYearFieldIDs) == ["1985"])

        // Smart suggestions never recommend barcodes or pair Average with Donut
        #expect(!profile.suggestions.isEmpty)
        for suggestion in profile.suggestions {
            #expect(suggestion.measureFieldID != upcF.id)
            #expect(suggestion.measureFieldID != anonGtinF.id)
            if suggestion.aggregation == .average {
                #expect(suggestion.style != .donut)
            }
        }

        // 3. CSV schema inference preserves leading-zero UPC barcodes and ZIP codes as .text instead of summable .integer
        let sneakerCSV = """
        model_name,upc_barcode,zip_code,retail_price
        Jordan 1,088825694214,02138,$180.00
        Dunk Low,032163302436,07030,$110.00
        """
        let imported = try CSVAndJSONCodec.importCSVAsNewCollection(
            data: Data(sneakerCSV.utf8),
            suggestedName: "Sneakers"
        )
        let importedUPC = try #require(imported.fields.first(where: { $0.name == "upc_barcode" }))
        let importedZIP = try #require(imported.fields.first(where: { $0.name == "zip_code" }))
        #expect(importedUPC.kind == .text)
        #expect(importedZIP.kind == .text)
        #expect(imported.documents.first?.values[importedUPC.id] == .text("088825694214"))
        #expect(imported.documents.first?.values[importedZIP.id] == .text("02138"))
    }

    @Test("CurioWidgetSnapshot home & search deep links route through CurioVaultSessionURLRouter and outline icon normalization maps legacy fill symbols")
    @MainActor
    func widgetDeepLinksWorkspaceHomeRoutingAndIconNormalization() throws {
        final class MockHomeHostDelegate: CurioPlatformHostDelegate {
            var openedHomeCount = 0
            var focusedSearchCollectionID: UUID?
            var focusedSearchQuery: String?
            var focusedSearchCount = 0
            var openedScannerCollectionID: UUID?
            var openedScannerCount = 0

            func vaultSessionRequestAuthenticateBiometrics(reason: String) async -> Bool { true }
            func vaultSessionScheduleAutomaticSync() {}
            func vaultSessionOpenWorkspaceHome() { openedHomeCount += 1 }
            func vaultSessionFocusGlobalSearch(collectionID: UUID?, query: String?) {
                focusedSearchCount += 1
                focusedSearchCollectionID = collectionID
                focusedSearchQuery = query
            }
            func vaultSessionPresentBarcodeScanner(collectionID: UUID?) {
                openedScannerCount += 1
                openedScannerCollectionID = collectionID
            }
        }

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-widget-home-route-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let prevExternal = CurioPrivacyPolicy.shared.allowExternalURLScheme
        defer { CurioPrivacyPolicy.shared.allowExternalURLScheme = prevExternal }
        CurioPrivacyPolicy.shared.allowExternalURLScheme = true

        let host = MockHomeHostDelegate()
        let store = try CurioVaultSessionStore(
            storageRootURL: tempDir,
            secretStore: InMemorySecretStore(),
            hostDelegate: host
        )
        defer { store.close() }

        let col = try store.createBlankCollection(name: "Design Archive", scheduleSync: false)
        let snap = store.buildWidgetSnapshot()

        let homeURL = snap.homeDeepLinkURL()
        #expect(homeURL.absoluteString == "curio://home")
        #expect(store.routeIncomingCurioURL(homeURL) == .openedWorkspaceHome)
        #expect(host.openedHomeCount == 1)

        let aliasHomeURL = try #require(URL(string: "curio://workspace-home"))
        #expect(store.routeIncomingCurioURL(aliasHomeURL) == .openedWorkspaceHome)
        #expect(host.openedHomeCount == 2)

        let searchURL = snap.searchDeepLinkURL(collectionID: col.id, query: " Dieter Rams ")
        #expect(store.routeIncomingCurioURL(searchURL) == .focusedSearch(collectionID: col.id))
        #expect(host.focusedSearchCount == 1)
        #expect(host.focusedSearchCollectionID == col.id)
        #expect(host.focusedSearchQuery == "Dieter Rams")

        let scanURL = snap.barcodeScanDeepLinkURL(collectionID: col.id)
        #expect(store.routeIncomingCurioURL(scanURL) == .presentedBarcodeScanner(collectionID: col.id))
        #expect(host.openedScannerCount == 1)
        #expect(host.openedScannerCollectionID == col.id)

        #expect(CurioCollectionIcons.outlineName(for: "book.closed.fill") == "book.closed")
        #expect(CurioCollectionIcons.outlineName(for: "opticaldisc.fill") == "opticaldisc")
        #expect(CurioCollectionIcons.outlineName(for: "folder.fill") == "folder")
        #expect(CurioCollectionIcons.outlineName(for: "pin.fill") == "pin")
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
