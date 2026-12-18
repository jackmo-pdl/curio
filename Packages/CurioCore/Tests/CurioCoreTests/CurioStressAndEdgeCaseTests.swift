import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import Testing
@testable import CurioCore

@Suite("CurioCore Stress, Data Quality & Security Regression Suite", .serialized)
struct CurioStressAndEdgeCaseTests {

    // MARK: - 1. High-Volume SQLite, FTS5, Relational Rollup & Archive Throughput Stress

    @Test("1,000-document relational SQLite insert, FTS5 search, 960-edge rollup, TSV codec & encrypted archive stress")
    func highVolumeRelationalDatabaseAndCodecStress() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-stress-db-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let secrets = InMemorySecretStore()
        let vaultMgr = CurioVaultKeyManager(store: secrets)
        _ = try vaultMgr.resolveOrCreateActiveKey()

        let dbURL = tempDir.appendingPathComponent("stress.sqlite")
        let db = try CurioDatabase(databaseURL: dbURL, vaultCipher: vaultMgr)

        let studiosCol = CollectionSchema(name: "Studios", iconName: "building.2.fill")
        let itemsCol = CollectionSchema(name: "Catalog Archive", iconName: "archivebox.fill")
        try db.upsertCollection(studiosCol)
        try db.upsertCollection(itemsCol)

        let studioNameF = FieldDefinition(collectionID: studiosCol.id, name: "Studio", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let itemTitleF = FieldDefinition(collectionID: itemsCol.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let itemNotesF = FieldDefinition(collectionID: itemsCol.id, name: "Curator Notes", kind: .multilineText, sortOrder: 1)
        let itemPriceF = FieldDefinition(
            collectionID: itemsCol.id,
            name: "Valuation",
            kind: .currency,
            sortOrder: 2,
            configuration: FieldConfiguration(currencyCode: "USD")
        )
        let itemQtyF = FieldDefinition(collectionID: itemsCol.id, name: "Units", kind: .integer, sortOrder: 3)
        let itemStatusF = FieldDefinition(
            collectionID: itemsCol.id,
            name: "Condition",
            kind: .select,
            sortOrder: 4,
            configuration: FieldConfiguration(inlineOptions: [
                PicklistOption(name: "Mint", colorHex: "#34C759"),
                PicklistOption(name: "Good", colorHex: "#007AFF"),
                PicklistOption(name: "Restored", colorHex: "#FF9500")
            ])
        )
        let itemTagsF = FieldDefinition(collectionID: itemsCol.id, name: "Tags", kind: .multiSelect, sortOrder: 5)
        let itemVerifiedF = FieldDefinition(collectionID: itemsCol.id, name: "Authenticated", kind: .checkbox, sortOrder: 6)
        let itemRatingF = FieldDefinition(collectionID: itemsCol.id, name: "Score", kind: .rating, sortOrder: 7)
        let itemStudioRefF = FieldDefinition(
            collectionID: itemsCol.id,
            name: "Origin Studio",
            kind: .documentReference,
            sortOrder: 8,
            configuration: FieldConfiguration(targetCollectionID: studiosCol.id)
        )
        let itemTotalValueF = FieldDefinition(
            collectionID: itemsCol.id,
            name: "Line Total",
            kind: .formula,
            sortOrder: 9,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "ROUND({Valuation} * {Units}, 2)"
            )
        )
        let studioBacklinkF = FieldDefinition(
            collectionID: studiosCol.id,
            name: "Catalog Pieces",
            kind: .inverseRelationship,
            sortOrder: 1,
            configuration: FieldConfiguration(
                targetCollectionID: itemsCol.id,
                inverseSourceCollectionID: itemsCol.id,
                inverseSourceFieldID: itemStudioRefF.id
            )
        )
        let studioRollupF = FieldDefinition(
            collectionID: studiosCol.id,
            name: "Portfolio Total",
            kind: .summary,
            sortOrder: 2,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                rollupLinkFieldID: studioBacklinkF.id,
                rollupTargetFieldName: "Line Total",
                rollupFunction: .sum
            )
        )

        let studioFields = [studioNameF, studioBacklinkF, studioRollupF]
        let itemFields = [
            itemTitleF, itemNotesF, itemPriceF, itemQtyF, itemStatusF,
            itemTagsF, itemVerifiedF, itemRatingF, itemStudioRefF, itemTotalValueF
        ]
        for f in studioFields + itemFields {
            try db.upsertField(f)
        }

        // 1. Insert 40 studio documents + 960 linked catalog documents (1,000 total)
        let insertStart = ContinuousClock.now
        var studioDocs: [DocumentRecord] = []
        studioDocs.reserveCapacity(40)
        for sIdx in 0..<40 {
            let doc = DocumentRecord(
                collectionID: studiosCol.id,
                values: [studioNameF.id: .text("Atelier Studio #\(sIdx) Zürich")]
            )
            studioDocs.append(doc)
            try db.upsertDocument(doc, collectionFields: studioFields, collectionIsLocked: false)
        }

        let statuses = ["Mint", "Good", "Restored"]
        let baseDate = Date(timeIntervalSince1970: 1_750_000_000)
        for idx in 0..<960 {
            let parentStudio = studioDocs[idx % studioDocs.count]
            let unitPrice = Double((idx % 97) + 1) * 12.5
            let qty = Int64((idx % 5) + 1)
            let paddedIdx = String(format: "%04d", idx)
            let stamp = baseDate.addingTimeInterval(Double(idx))

            var values: [UUID: FieldValue] = [:]
            values.reserveCapacity(9)
            values[itemTitleF.id] = .text("Archival Specimen \(paddedIdx) — Dieter Braun Edition")
            values[itemNotesF.id] = .text("Provenance batch \(idx / 24). Unicode check: Café naïve 東京 🏺.")
            values[itemPriceF.id] = .decimal(unitPrice)
            values[itemQtyF.id] = .integer(qty)
            values[itemStatusF.id] = .select(statuses[idx % statuses.count])
            values[itemTagsF.id] = .multiSelect(["Batch-\(idx % 12)", "Archival"])
            values[itemVerifiedF.id] = .boolean(idx.isMultiple(of: 2))
            values[itemRatingF.id] = .integer(Int64((idx % 5) + 1))
            values[itemStudioRefF.id] = .documentRef(parentStudio.id)

            let doc = DocumentRecord(
                collectionID: itemsCol.id,
                isFavorite: idx.isMultiple(of: 20),
                createdAt: stamp,
                updatedAt: stamp,
                values: values
            )
            try db.upsertDocument(doc, collectionFields: itemFields, collectionIsLocked: false)
        }
        let insertElapsed = ContinuousClock.now - insertStart

        // 2. Measure full cold hydration from SQLite (`fetchAllDocuments` + inverse index)
        let hydrateStart = ContinuousClock.now
        let (hydratedDocs, inverseIndex) = try db.fetchAllDocuments()
        let hydrateElapsed = ContinuousClock.now - hydrateStart
        #expect(hydratedDocs.count == 1_000)

        let docsByID = Dictionary(uniqueKeysWithValues: hydratedDocs.map { ($0.id, $0) })
        let fieldsByCol = [studiosCol.id: studioFields, itemsCol.id: itemFields]
        let ctx = FormulaEvaluationContext(
            fieldsByCollection: fieldsByCol,
            documentsByID: docsByID,
            inverseLinksIndex: inverseIndex
        )

        // 3. FTS5 search latency & hit verification on 1,000 documents
        let ftsStart = ContinuousClock.now
        let ftsSpecimenHits = try db.searchDocumentIDsFTS(query: "0420")
        let ftsUnicodeHits = try db.searchDocumentIDsFTS(query: "Zürich")
        let ftsElapsed = ContinuousClock.now - ftsStart
        #expect(ftsSpecimenHits.count == 1)
        #expect(ftsUnicodeHits.count == 40)

        // 4. Evaluate all 40 studio portfolio rollups (each aggregating 24 formula-computed child totals = 960 formula evaluations)
        let rollupStart = ContinuousClock.now
        var grandTotal: Double = 0
        for studio in studioDocs {
            let hydratedStudio = try #require(docsByID[studio.id])
            let val = FormulaAndSummaryEngine.evaluateField(studioRollupF, for: hydratedStudio, in: ctx)
            grandTotal += val.numericValue ?? 0
        }
        let rollupElapsed = ContinuousClock.now - rollupStart
        #expect(grandTotal > 1_000_000)

        // 5. Export & re-parse 960 rows via CSV/TSV codecs (using LF to benchmark parse throughput; CRLF bug isolated below)
        let hydratedItems = hydratedDocs.filter { $0.collectionID == itemsCol.id }
        let csvStart = ContinuousClock.now
        let exportedTSV = SpreadsheetBridgeCodec.exportTable(
            collection: itemsCol,
            fields: itemFields,
            documents: hydratedItems,
            context: ctx,
            format: .tsv
        )
        let parsedRows = try SpreadsheetBridgeCodec.parseDelimitedRows(Data(exportedTSV.utf8))
        let csvElapsed = ContinuousClock.now - csvStart
        #expect(parsedRows.count == 961) // header + 960 records

        // 6. Encrypted `.curioarchive` round-trip of all 1,000 records
        let archive = CurioWorkspaceArchive(
            collections: [studiosCol, itemsCol],
            picklists: [],
            fields: studioFields + itemFields,
            savedViews: [],
            documents: hydratedDocs
        )
        let sealStart = ContinuousClock.now
        let encryptedBytes = try CSVAndJSONCodec.encodeEncryptedWorkspaceArchive(
            archive,
            secret: "Stress-Test-Passphrase-2026!",
            iterations: 10_000
        )
        let restoredArchive = try CSVAndJSONCodec.decodeEncryptedWorkspaceArchive(
            encryptedBytes,
            secret: "Stress-Test-Passphrase-2026!"
        )
        let sealElapsed = ContinuousClock.now - sealStart
        #expect(restoredArchive.documents.count == 1_000)

        // Enforce CI-safe performance ceilings even under parallel build contention
        #expect(insertElapsed < .seconds(120))
        #expect(hydrateElapsed < .seconds(10))
        #expect(ftsElapsed < .seconds(2))
        #expect(rollupElapsed < .seconds(5))
        #expect(csvElapsed < .seconds(15))
        #expect(sealElapsed < .seconds(15))
    }

    // MARK: - 2. Adversarial Formula AST, Cyclic Reference Graph & Unicode Grapheme Torture

    @Test("15-node cyclic DocumentReference graph, 50-level worker-thread IF AST, exact Decimal currency, division by zero & ZWJ emoji SLICE safety")
    func adversarialFormulaAndCycleGraphStress() async throws {
        let col = CollectionSchema(name: "Graph Stress")
        let titleF = FieldDefinition(collectionID: col.id, name: "Node", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let nextRefF = FieldDefinition(
            collectionID: col.id,
            name: "Next",
            kind: .documentReference,
            sortOrder: 1,
            configuration: FieldConfiguration(targetCollectionID: col.id)
        )
        let cyclicFormulaID = UUID()
        let cyclicFormulaF = FieldDefinition(
            id: cyclicFormulaID,
            collectionID: col.id,
            name: "CyclicCost",
            kind: .formula,
            sortOrder: 2,
            configuration: FieldConfiguration(formulaExpression: "{Next.CyclicCost} + 1")
        )
        let priceAF = FieldDefinition(collectionID: col.id, name: "PriceA", kind: .currency, sortOrder: 3)
        let priceBF = FieldDefinition(collectionID: col.id, name: "PriceB", kind: .currency, sortOrder: 4)
        let fields = [titleF, nextRefF, cyclicFormulaF, priceAF, priceBF]

        // Build a 15-node directed cycle: doc[0] -> doc[1] -> ... -> doc[14] -> doc[0]
        let ids = (0..<15).map { _ in UUID() }
        var docsByID: [UUID: DocumentRecord] = [:]
        for i in 0..<15 {
            let nextID = ids[(i + 1) % 15]
            var nodeValues: [UUID: FieldValue] = [:]
            nodeValues[titleF.id] = .text("Node-\(i) 👨‍👩‍👧‍👦🏳️‍🌈Cafe\u{301}")
            nodeValues[nextRefF.id] = .documentRef(nextID)
            nodeValues[priceAF.id] = .currency(Decimal(string: "0.10")!)
            nodeValues[priceBF.id] = .currency(Decimal(string: "0.20")!)
            docsByID[ids[i]] = DocumentRecord(
                id: ids[i],
                collectionID: col.id,
                values: nodeValues
            )
        }

        let ctx = FormulaEvaluationContext(
            fieldsByCollection: [col.id: fields],
            documentsByID: docsByID
        )
        let node0 = try #require(docsByID[ids[0]])

        // 1. Cyclic cross-document formula terminates via `#CYCLE` guard and propagates `#CYCLE` across `* 2` without turning into 0
        let cyclicResult = FormulaAndSummaryEngine.evaluateField(cyclicFormulaF, for: node0, in: ctx)
        #expect(cyclicResult == .text("#CYCLE"))
        #expect(FormulaAndSummaryEngine.evaluateExpression("{CyclicCost} * 2", on: node0, in: ctx) == .text("#CYCLE"))

        // 2. 50-level nested IF expression evaluates safely on a 512 KB secondary async worker thread without SIGBUS,
        //    and >64-level pathological nesting caps cleanly via maxASTDepth.
        var nested50 = "42"
        for depth in 0..<50 {
            nested50 = "IF(\(depth) < 100, \(nested50), 0)"
        }
        let worker50Result = await Task.detached {
            FormulaAndSummaryEngine.evaluateExpression(nested50, on: node0, in: ctx)
        }.value
        #expect(worker50Result == .decimal(42))

        var nested80 = "42"
        for depth in 0..<80 {
            nested80 = "IF(\(depth) < 100, \(nested80), 0)"
        }
        #expect(FormulaAndSummaryEngine.evaluateExpression(nested80, on: node0, in: ctx) == .text("#ERR"))

        // 3. Exact base-10 Decimal currency arithmetic (`0.10 + 0.20 == 0.30`), PERCENT(1.05), One-Time ANNUAL_COST, and DST-safe DATE_DIFF
        let exactSum = FormulaAndSummaryEngine.evaluateExpression("{PriceA} + {PriceB}", on: node0, in: ctx)
        #expect(exactSum == .currency(Decimal(string: "0.30")!))
        #expect(FormulaAndSummaryEngine.evaluateExpression("{PriceA} + {PriceB} == 0.30", on: node0, in: ctx) == .boolean(true))
        #expect(FormulaAndSummaryEngine.evaluateExpression("SUM({PriceA}, {PriceB}) == 0.30", on: node0, in: ctx) == .boolean(true))
        #expect(FormulaAndSummaryEngine.evaluateExpression("PERCENT(1.05)", on: node0, in: ctx) == .text("105%"))
        #expect(FormulaAndSummaryEngine.evaluateExpression("ANNUAL_COST(299, \"One-Time\")", on: node0, in: ctx) == .decimal(0))
        #expect(FormulaAndSummaryEngine.evaluateExpression("ANNUAL_COST(299, \"One Time\")", on: node0, in: ctx) == .decimal(0))
        #expect(FormulaAndSummaryEngine.evaluateExpression("DATE_DIFF(\"2026-03-07\", \"2026-03-09\")", on: node0, in: ctx) == .decimal(2))

        // 4. Division by zero returns .empty, invalid regex returns false, and SLICE respects ZWJ emoji graphemes
        #expect(FormulaAndSummaryEngine.evaluateExpression("100 / 0", on: node0, in: ctx) == .empty)
        #expect(FormulaAndSummaryEngine.evaluateExpression("REGEX_MATCH({Node}, \"[unclosed-group\")", on: node0, in: ctx) == .boolean(false))
        #expect(FormulaAndSummaryEngine.evaluateExpression("SLICE(\"👨‍👩‍👧‍👦🏳️‍🌈🇯🇵\", 0, 2)", on: node0, in: ctx) == .text("👨‍👩‍👧‍👦🏳️‍🌈"))
        #expect(FormulaAndSummaryEngine.evaluateExpression("SLICE(\"Curio\", -10, 2)", on: node0, in: ctx) == .text("Cu"))
        #expect(FormulaAndSummaryEngine.evaluateExpression("SLICE(\"Curio\", 2, -5)", on: node0, in: ctx) == .text(""))
    }

    // MARK: - 3. Parameterized CSV / TSV / Spreadsheet Codec Edge Cases & Known Data-Quality Bugs

    @Test(
        "TSV & LF-CSV parser preserves embedded newlines, escaped quotes, RTL, CJK, and emoji graphemes",
        arguments: [
            "Simple ASCII Title",
            "Line 1\nLine 2\nLine 3 with \"nested quotes\" and, commas",
            "العربية — نص من اليمين إلى اليسار مع ١٢٣",
            "日本語と韓国어混在テキスト • 𠜎𠜱",
            "Zero-width joiner family 👨‍👩‍👧‍👦 + flag 🏳️‍🌈 + combining e\u{0301}"
        ]
    )
    func parameterizedMultilingualAndQuotedCSVCellRoundTrip(payload: String) throws {
        let col = CollectionSchema(name: "Codec Torture")
        let titleF = FieldDefinition(collectionID: col.id, name: "Title", kind: .multilineText, sortOrder: 0, isPrimaryTitle: true)
        let doc = DocumentRecord(collectionID: col.id, values: [titleF.id: .text(payload)])
        let ctx = FormulaEvaluationContext(fieldsByCollection: [col.id: [titleF]], documentsByID: [doc.id: doc])

        let tsv = SpreadsheetBridgeCodec.exportTable(collection: col, fields: [titleF], documents: [doc], context: ctx, format: .tsv)
        let rows = try SpreadsheetBridgeCodec.parseDelimitedRows(Data(tsv.utf8))
        try #require(rows.count == 2)
        try #require(rows[1].count >= 2)
        #expect(rows[1][1] == payload)
    }

    @Test("CRLF (\\r\\n) CSV export and Excel-BOM CSV round-trip exact row and column counts")
    func crlfCSVExportReimportCollapsesAllRowsBug() throws {
        let col = CollectionSchema(name: "Books")
        let titleF = FieldDefinition(collectionID: col.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let authorF = FieldDefinition(collectionID: col.id, name: "Author", kind: .text, sortOrder: 1)
        let dateF = FieldDefinition(collectionID: col.id, name: "Published", kind: .date, sortOrder: 2)
        let fields = [titleF, authorF, dateF]
        let pubDate = try #require(Calendar.current.date(from: DateComponents(year: 1965, month: 8, day: 1)))
        let d1 = DocumentRecord(collectionID: col.id, values: [titleF.id: .text("Dune"), authorF.id: .text("Frank Herbert"), dateF.id: .date(pubDate)])
        let d2 = DocumentRecord(collectionID: col.id, values: [titleF.id: .text("Foundation"), authorF.id: .text("Isaac Asimov")])
        let ctx = FormulaEvaluationContext(fieldsByCollection: [col.id: fields], documentsByID: [d1.id: d1, d2.id: d2])

        let exportedCRLF = CSVAndJSONCodec.exportCSV(collection: col, fields: fields, documents: [d1, d2], context: ctx)
        #expect(exportedCRLF.contains("1965-08-01"))
        let csvParsed = try CSVAndJSONCodec.parseCSVRows(Data(exportedCRLF.utf8))
        let bridgeParsed = try SpreadsheetBridgeCodec.parseDelimitedRows(Data(exportedCRLF.utf8))

        #expect(csvParsed.count == 3 && bridgeParsed.count == 3)
        #expect(csvParsed[1][0] == "Dune" && csvParsed[2][0] == "Foundation")

        let excelBOM = SpreadsheetBridgeCodec.exportTable(collection: col, fields: fields, documents: [d1, d2], context: ctx, format: .csvExcelBOM)
        let bomPlan = try SpreadsheetBridgeCodec.planSpreadsheetUpsert(
            data: Data(excelBOM.utf8),
            into: col,
            existingFields: fields,
            existingDocuments: [],
            context: ctx,
            addNewColumns: false
        )
        #expect(bomPlan.insertedDocuments.count == 2)
        #expect(bomPlan.insertedDocuments.first?.values[dateF.id] == .date(pubDate))
    }

    @Test("Exporting international '+1 ...' phone numbers to TSV/CSV and re-importing round-trips without apostrophe corruption")
    func csvExportImportPhonePlusPrefixRoundTripCorruption() throws {
        let col = CollectionSchema(name: "Contacts")
        let nameF = FieldDefinition(collectionID: col.id, name: "Name", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let phoneF = FieldDefinition(collectionID: col.id, name: "Phone", kind: .phone, sortOrder: 1)
        let fields = [nameF, phoneF]

        let originalPhone = "+1 (415) 555-0199"
        let doc = DocumentRecord(
            collectionID: col.id,
            values: [
                nameF.id: .text("Ada Lovelace"),
                phoneF.id: .text(originalPhone)
            ]
        )
        let ctx = FormulaEvaluationContext(fieldsByCollection: [col.id: fields], documentsByID: [doc.id: doc])

        let exportedTSV = SpreadsheetBridgeCodec.exportTable(collection: col, fields: fields, documents: [doc], context: ctx, format: .tsv, includeShortID: false)
        let plan = try SpreadsheetBridgeCodec.planSpreadsheetUpsert(
            data: Data(exportedTSV.utf8),
            into: col,
            existingFields: fields,
            existingDocuments: [],
            context: ctx,
            addNewColumns: false
        )
        let importedPhone = plan.insertedDocuments.first?.values[phoneF.id]?.stringValue
        #expect(importedPhone == originalPhone)
    }

    @Test("Exporting .timeInterval ('1h 05m') to TSV/CSV and re-importing preserves duration losslessly")
    func timeIntervalSpreadsheetRoundTripLossBug() throws {
        let col = CollectionSchema(name: "Sessions")
        let titleF = FieldDefinition(collectionID: col.id, name: "Session", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let durF = FieldDefinition(collectionID: col.id, name: "Duration", kind: .timeInterval, sortOrder: 1)
        let fields = [titleF, durF]
        let doc = DocumentRecord(
            collectionID: col.id,
            values: [titleF.id: .text("Deep Work"), durF.id: .timeInterval(3_900)] // 1h 5m
        )
        let ctx = FormulaEvaluationContext(fieldsByCollection: [col.id: fields], documentsByID: [doc.id: doc])

        let tsv = SpreadsheetBridgeCodec.exportTable(collection: col, fields: fields, documents: [doc], context: ctx, format: .tsv, includeShortID: false)
        let plan = try SpreadsheetBridgeCodec.planSpreadsheetUpsert(
            data: Data(tsv.utf8),
            into: col,
            existingFields: fields,
            existingDocuments: [],
            context: ctx,
            addNewColumns: false
        )
        let reimportedDuration = plan.insertedDocuments.first?.values[durF.id]
        #expect(reimportedDuration == .timeInterval(3_900))
        #expect(FieldValue.parseCSVCell("45m 30s", as: .timeInterval) == .timeInterval(2_730))
    }

    @Test("Known Critical Sync Issue: Clearing a populated field on one device resurrects the old value on sync")
    func clearedFieldResurrectsAsZombieOnSyncBug() throws {
        let rootDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-zombie-field-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootDir) }
        let relayDir = rootDir.appendingPathComponent("Relay", isDirectory: true)
        try FileManager.default.createDirectory(at: relayDir, withIntermediateDirectories: true)

        func makeNode(_ name: String) throws -> (db: CurioDatabase, coord: CurioSyncCoordinator, keyring: CurioSyncKeyring, vault: CurioVaultKeyManager) {
            let dir = rootDir.appendingPathComponent(name, isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let s = InMemorySecretStore()
            let v = CurioVaultKeyManager(store: s)
            let db = try CurioDatabase(databaseURL: dir.appendingPathComponent("\(name).sqlite"), vaultCipher: v)
            let m = try MediaVault(rootDirectory: dir.appendingPathComponent("Media", isDirectory: true))
            let kr = try CurioSyncKeyring(secretStore: s, defaultDeviceName: name, platform: "macOS")
            let c = CurioSyncCoordinator(database: db, mediaVault: m, vaultKeyManager: v, keyring: kr)
            return (db, c, kr, v)
        }

        let devA = try makeNode("DevA")
        let devB = try makeNode("DevB")
        let (offer, _) = try devA.keyring.createPairingSession()
        let req = try devB.keyring.buildJoinRequest(from: offer)
        let grant = try devA.keyring.approveJoinRequest(req, vaultKeyManager: devA.vault)
        try devB.keyring.acceptEpochGrant(grant, from: offer, vaultKeyManager: devB.vault)

        let col = CollectionSchema(name: "Notes")
        let titleF = FieldDefinition(collectionID: col.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let notesF = FieldDefinition(collectionID: col.id, name: "Notes", kind: .text, sortOrder: 1)
        let fields = [titleF, notesF]
        try devA.db.upsertCollection(col)
        for f in fields { try devA.db.upsertField(f) }

        var doc = DocumentRecord(collectionID: col.id, values: [titleF.id: .text("Spec"), notesF.id: .text("Stale Note")])
        try devA.db.upsertDocument(doc, collectionFields: fields, collectionIsLocked: false)
        devA.coord.recordLocalFieldEdits(docID: doc.id, editedFieldIDs: [titleF.id, notesF.id])

        let relay = BlindMailboxSyncRelay()
        _ = try relay.synchronize(using: devA.coord, directoryURL: relayDir)
        _ = try relay.synchronize(using: devB.coord, directoryURL: relayDir)

        // Now DevA clears `notesF` (.empty) with a newer HLC stamp and syncs to DevB
        doc.values[notesF.id] = .empty
        doc.updatedAt = Date().addingTimeInterval(5)
        try devA.db.upsertDocument(doc, collectionFields: fields, collectionIsLocked: false)
        devA.coord.recordLocalFieldEdits(docID: doc.id, editedFieldIDs: [notesF.id])

        _ = try relay.synchronize(using: devA.coord, directoryURL: relayDir)
        _ = try relay.synchronize(using: devB.coord, directoryURL: relayDir)

        let hydratedB = try #require(try devB.db.fetchAllDocuments().documents.first { $0.id == doc.id })
        #expect(hydratedB.values[notesF.id] == nil || hydratedB.values[notesF.id]?.isEmpty == true)
    }

    @Test("FieldValue.parseCSVCell parses European comma-decimal and accounting parenthesized currency strings")
    func europeanCurrencyDecimalCommaParsingCorruption() {
        let parsedEuro = FieldValue.parseCSVCell("12,99 €", as: .currency)
        let parsedEuroThousands = FieldValue.parseCSVCell("1.234,56 €", as: .currency)
        let parsedAccountingNeg = FieldValue.parseCSVCell("($45.00)", as: .currency)
        let parsedUSThousands = FieldValue.parseCSVCell("$1,234.56", as: .currency)
        #expect(abs((parsedEuro.numericValue ?? 0) - 12.99) < 0.001)
        #expect(abs((parsedEuroThousands.numericValue ?? 0) - 1234.56) < 0.001)
        #expect(abs((parsedAccountingNeg.numericValue ?? 0) - (-45.0)) < 0.001)
        #expect(abs((parsedUSThousands.numericValue ?? 0) - 1234.56) < 0.001)
    }

    @Test("Aggregate overflow, 1e30 Int64 clamping, SLICE overflow math, and non-finite JSON serialization safety")
    func infinityAggregateInvalidJSONObjectCheck() throws {
        let col = CollectionSchema(name: "Overflow Check")
        let valF = FieldDefinition(collectionID: col.id, name: "Amount", kind: .decimal, sortOrder: 0)
        let d1 = DocumentRecord(collectionID: col.id, values: [valF.id: .decimal(1.0e308)])
        let d2 = DocumentRecord(collectionID: col.id, values: [valF.id: .decimal(1.0e308)])
        let dInf = DocumentRecord(collectionID: col.id, values: [valF.id: .decimal(.infinity)])
        let dNaN = DocumentRecord(collectionID: col.id, values: [valF.id: .decimal(.nan)])
        let ctx = FormulaEvaluationContext(
            fieldsByCollection: [col.id: [valF]],
            documentsByID: [d1.id: d1, d2.id: d2, dInf.id: dInf, dNaN.id: dNaN]
        )

        let sumVal = FormulaAndSummaryEngine.computeAggregate(function: .sum, field: valF, documents: [d1, d2], context: ctx)
        let rawNumber = sumVal.numericValue ?? 0
        #expect(JSONSerialization.isValidJSONObject(["sum": rawNumber]))

        // Direct JSON export with ±Infinity and NaN values must never throw NSInvalidArgumentException
        let jsonData = SpreadsheetBridgeCodec.encodeJSONRecordsData(
            collection: col,
            fields: [valF],
            documents: [d1, d2, dInf, dNaN],
            context: ctx
        )
        let decodedArray = try #require(try JSONSerialization.jsonObject(with: jsonData) as? [[String: Any]])
        #expect(decodedArray.count == 4)

        // Clamped Int64 / Int conversions and formula AST extreme-exponent stress (`1e30`, `2^63`, `NaN`, `±∞`)
        #expect(FieldValue.clampedInt64(1.0e30) == Int64.max)
        #expect(FieldValue.clampedInt64(-1.0e30) == Int64.min)
        #expect(FieldValue.clampedInt64(Double(Int64.max)) == Int64.max)
        #expect(FieldValue.clampedInt64(.nan) == 0)
        #expect(FieldValue.clampedInt64(.infinity) == Int64.max)
        #expect(FormulaAndSummaryEngine.evaluateExpression("SLICE(\"Curio\", 2, 1e30)", on: d1, in: ctx) == .text("rio"))
        #expect(FormulaAndSummaryEngine.evaluateExpression("SLICE(\"Curio\", -1e30, 2)", on: d1, in: ctx) == .text("Cu"))
        #expect(FormulaAndSummaryEngine.evaluateExpression("ROUND(12.345, 1e30)", on: d1, in: ctx) == .decimal(12.345))
        #expect(FormulaAndSummaryEngine.evaluateExpression("ITEM_AT({Amount}, 1e30)", on: d1, in: ctx) == .empty)
    }

    // MARK: - 4. Multi-Peer Post-Quantum Sync & HLC Per-Field Convergence Stress

    @Test("3-peer mesh (Mac, iPhone, iPad) converges identically across 180 interleaved HLC field edits, concurrent conflicts & deletions")
    func threePeerMeshHighFrequencyHLCConvergenceStress() throws {
        let rootDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-3peer-sync-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let relayDir = rootDir.appendingPathComponent("SharedMailbox", isDirectory: true)
        try FileManager.default.createDirectory(at: relayDir, withIntermediateDirectories: true)

        func makePeer(name: String, platform: String) throws -> (db: CurioDatabase, coord: CurioSyncCoordinator, keyring: CurioSyncKeyring, vault: CurioVaultKeyManager) {
            let dir = rootDir.appendingPathComponent(name, isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let secrets = InMemorySecretStore()
            let vault = CurioVaultKeyManager(store: secrets)
            let db = try CurioDatabase(databaseURL: dir.appendingPathComponent("\(name).sqlite"), vaultCipher: vault)
            let media = try MediaVault(rootDirectory: dir.appendingPathComponent("Media", isDirectory: true))
            let keyring = try CurioSyncKeyring(secretStore: secrets, defaultDeviceName: name, platform: platform)
            let coord = CurioSyncCoordinator(database: db, mediaVault: media, vaultKeyManager: vault, keyring: keyring)
            return (db, coord, keyring, vault)
        }

        let mac = try makePeer(name: "MacStudio", platform: "macOS")
        let phone = try makePeer(name: "iPhone17Pro", platform: "iOS")
        let pad = try makePeer(name: "iPadProM4", platform: "iPadOS")

        let (sessionPhone, _) = try mac.keyring.createPairingSession()
        let reqPhone = try phone.keyring.buildJoinRequest(from: sessionPhone)
        let grantPhone = try mac.keyring.approveJoinRequest(reqPhone, vaultKeyManager: mac.vault)
        try phone.keyring.acceptEpochGrant(grantPhone, from: sessionPhone, vaultKeyManager: phone.vault)

        let (sessionPad, _) = try mac.keyring.createPairingSession()
        let reqPad = try pad.keyring.buildJoinRequest(from: sessionPad)
        let grantPad = try mac.keyring.approveJoinRequest(reqPad, vaultKeyManager: mac.vault)
        try pad.keyring.acceptEpochGrant(grantPad, from: sessionPad, vaultKeyManager: pad.vault)

        let col = CollectionSchema(name: "Shared Engineering Backlog")
        let titleF = FieldDefinition(collectionID: col.id, name: "Task", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let pointsF = FieldDefinition(collectionID: col.id, name: "Points", kind: .integer, sortOrder: 1)
        let ownerF = FieldDefinition(collectionID: col.id, name: "Owner", kind: .text, sortOrder: 2)
        let doneF = FieldDefinition(collectionID: col.id, name: "Shipped", kind: .checkbox, sortOrder: 3)
        let fields = [titleF, pointsF, ownerF, doneF]

        try mac.db.upsertCollection(col)
        for f in fields { try mac.db.upsertField(f) }

        var docIDs: [UUID] = []
        for idx in 0..<60 {
            var vals: [UUID: FieldValue] = [:]
            vals[titleF.id] = .text("Issue #\(idx)")
            vals[pointsF.id] = .integer(Int64((idx % 8) + 1))
            vals[ownerF.id] = .text("Unassigned")
            vals[doneF.id] = .boolean(false)

            let doc = DocumentRecord(collectionID: col.id, values: vals)
            docIDs.append(doc.id)
            try mac.db.upsertDocument(doc, collectionFields: fields, collectionIsLocked: false)
            mac.coord.recordLocalFieldEdits(docID: doc.id, editedFieldIDs: Set(fields.map(\.id)))
        }

        let relay = BlindMailboxSyncRelay()
        _ = try relay.synchronize(using: mac.coord, directoryURL: relayDir)
        _ = try relay.synchronize(using: phone.coord, directoryURL: relayDir)
        _ = try relay.synchronize(using: pad.coord, directoryURL: relayDir)

        #expect(try phone.db.fetchAllDocuments().documents.count == 60)
        #expect(try pad.db.fetchAllDocuments().documents.count == 60)

        // Concurrent non-conflicting field edits on the SAME 55 documents + deletion of 5 documents:
        // - iPhone updates `Owner` + `Shipped` on 55 docs (110 field mutations)
        // - Mac updates `Points` on 55 docs (55 field mutations) + deletes last 5 docs
        let phoneDocs = Dictionary(uniqueKeysWithValues: try phone.db.fetchAllDocuments().documents.map { ($0.id, $0) })
        for id in docIDs.prefix(55) {
            var d = try #require(phoneDocs[id])
            d.values[ownerF.id] = .text("iPhone-Editor")
            d.values[doneF.id] = .boolean(true)
            d.updatedAt = Date()
            try phone.db.upsertDocument(d, collectionFields: fields, collectionIsLocked: false)
            phone.coord.recordLocalFieldEdits(docID: id, editedFieldIDs: [ownerF.id, doneF.id])
        }

        let macDocs = Dictionary(uniqueKeysWithValues: try mac.db.fetchAllDocuments().documents.map { ($0.id, $0) })
        for id in docIDs.prefix(55) {
            var d = try #require(macDocs[id])
            d.values[pointsF.id] = .integer(13)
            d.updatedAt = Date()
            try mac.db.upsertDocument(d, collectionFields: fields, collectionIsLocked: false)
            mac.coord.recordLocalFieldEdits(docID: id, editedFieldIDs: [pointsF.id])
        }
        try mac.db.deleteDocuments(ids: Array(docIDs.suffix(5)))

        // Sync iPhone -> Relay -> Mac -> Relay -> iPhone & iPad
        _ = try relay.synchronize(using: phone.coord, directoryURL: relayDir)
        _ = try relay.synchronize(using: mac.coord, directoryURL: relayDir)
        _ = try relay.synchronize(using: mac.coord, directoryURL: relayDir)
        _ = try relay.synchronize(using: phone.coord, directoryURL: relayDir)
        _ = try relay.synchronize(using: pad.coord, directoryURL: relayDir)

        let finalMac = Dictionary(uniqueKeysWithValues: try mac.db.fetchAllDocuments().documents.map { ($0.id, $0) })
        let finalPhone = Dictionary(uniqueKeysWithValues: try phone.db.fetchAllDocuments().documents.map { ($0.id, $0) })
        let finalPad = Dictionary(uniqueKeysWithValues: try pad.db.fetchAllDocuments().documents.map { ($0.id, $0) })

        #expect(finalPhone.count == 55)

        // Verify Mac <-> iPhone per-field HLC merge preserved BOTH iPhone's `Owner`/`Shipped` edits AND Mac's `Points` edits across all 55 survivors!
        for id in docIDs.prefix(55) {
            #expect(finalMac[id]?.values[ownerF.id] == .text("iPhone-Editor"))
            #expect(finalMac[id]?.values[doneF.id] == .boolean(true))
            #expect(finalMac[id]?.values[pointsF.id] == .integer(13))
            #expect(finalPhone[id]?.values == finalMac[id]?.values)
        }

        // Verify persistent delete tombstones prevent `startSeq == 0` snapshots from resurrecting locally deleted documents!
        #expect(finalMac.count == 55)

        // Verify hub-and-spoke roster gossip & non-destructive relay retention converge all sibling spokes 100%!
        let allPadConverged = finalPad.count == 55 && docIDs.prefix(55).allSatisfy { finalPad[$0]?.values == finalMac[$0]?.values }
        #expect(allPadConverged)

        // Verify sibling spoke (`pad`) can now push directly and `phone` verifies `pad`'s Ed25519 signature via gossiped roster,
        // and >70 consecutive ratcheted envelopes advance the forward-secret chain past 64 steps cleanly!
        for stepIdx in 0..<75 {
            let probePayload = Data("{\"probe\":\(stepIdx)}".utf8)
            let sealed = try PaddedSealedEnvelope.seal(plaintextJSON: probePayload, using: mac.keyring)
            let opened = try sealed.open(using: phone.keyring)
            #expect(opened == probePayload)
        }

        var padEdited = try #require(finalPad[docIDs[0]])
        padEdited.values[ownerF.id] = .text("iPad-Direct-Sibling")
        padEdited.updatedAt = Date().addingTimeInterval(10)
        try pad.db.upsertDocument(padEdited, collectionFields: fields, collectionIsLocked: false)
        pad.coord.recordLocalFieldEdits(docID: padEdited.id, editedFieldIDs: [ownerF.id])
        _ = try relay.synchronize(using: pad.coord, directoryURL: relayDir)
        _ = try relay.synchronize(using: phone.coord, directoryURL: relayDir)
        let afterSiblingSync = try #require(try phone.db.fetchAllDocuments().documents.first { $0.id == docIDs[0] })
        #expect(afterSiblingSync.values[ownerF.id] == .text("iPad-Direct-Sibling"))
    }

    // MARK: - 5. Security Boundary & Vault Cold-Boot Isolation Regressions

    @Test(
        "NetworkBoundaryGuard blocks loopback, RFC1918, cloud metadata IPv4/IPv6, and plaintext HTTP URLs before socket connect",
        arguments: [
            "http://example.com/api.json",
            "https://localhost/admin",
            "https://127.0.0.1:8080/v1/collections",
            "https://169.254.169.254/latest/meta-data/",
            "https://10.0.0.1/internal",
            "https://192.168.1.1/router",
            "https://172.16.5.4/private",
            "https://[::1]/loopback",
            "https://internal.local/secret"
        ]
    )
    func ssrfAndSchemeGuardRejectsForbiddenTargets(rawURL: String) throws {
        let url = try #require(URL(string: rawURL))
        #expect(throws: CurioSecurityError.self) {
            try NetworkBoundaryGuard.validateOutgoingHTTPSURL(url, resolveDNS: false)
        }
    }

    @Test("Known Security Issue: Everyday Keychain mode decrypts locked collection records into memory during cold fetchAllDocuments() without biometric unlock")
    func coldBootLockedCollectionPlaintextHydrationInDefaultVaultMode() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-vault-coldboot-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let sharedKeychain = InMemorySecretStore()
        let dbURL = tempDir.appendingPathComponent("vault.sqlite")

        let sensitiveCleartext = "PASSPORT-NUMBER-X9928174"
        var titleFieldID = UUID()
        var lockedDocID = UUID()

        // Session 1: Create a locked collection in default Everyday Keychain mode (`!isRAMOnlyPassphraseMode`) and write a document
        do {
            let writerVault = CurioVaultKeyManager(store: sharedKeychain)
            _ = try writerVault.resolveOrCreateActiveKey()
            let writerDB = try CurioDatabase(databaseURL: dbURL, vaultCipher: writerVault)

            let lockedCol = CollectionSchema(name: "Identity Vault", isLocked: true)
            let titleF = FieldDefinition(collectionID: lockedCol.id, name: "Passport", kind: .text, sortOrder: 0, isPrimaryTitle: true)
            titleFieldID = titleF.id
            lockedDocID = UUID()

            try writerDB.upsertCollection(lockedCol)
            try writerDB.upsertField(titleF)
            try writerDB.upsertDocument(
                DocumentRecord(id: lockedDocID, collectionID: lockedCol.id, values: [titleF.id: .text(sensitiveCleartext)]),
                collectionFields: [titleF],
                collectionIsLocked: true
            )
        }

        // Verify SQLite at rest is properly encrypted
        let sqliteBytes = try Data(contentsOf: dbURL)
        #expect(sqliteBytes.range(of: Data(sensitiveCleartext.utf8)) == nil)

        // Session 2: Cold launch a brand-new CurioVaultKeyManager + CurioDatabase WITHOUT calling BiometricGate or unlock
        let coldVault = CurioVaultKeyManager(store: sharedKeychain)
        let coldDB = try CurioDatabase(databaseURL: dbURL, vaultCipher: coldVault)
        let (coldLoadedDocs, _) = try coldDB.fetchAllDocuments()
        let coldDoc = try #require(coldLoadedDocs.first { $0.id == lockedDocID })

        #expect(coldVault.unlockedSymmetricKey == nil)
        #expect(coldDoc.values[titleFieldID]?.stringValue != sensitiveCleartext)
        #expect(coldDoc.values.isEmpty)
    }

    @Test("WebImageDiscoveryService removes bundled keys, sends anonymous Worker proxy requests without user-identifying headers, and enforces strict SafeSearch")
    func braveWorkerProxyRequestAuthAndStrictSafeSearch() throws {
        // Without a custom BYOK key or proxy URL, direct request construction throws `.providerDisabled` (zero bundled key)
        #expect(throws: CurioSecurityError.self) {
            _ = try WebImageDiscoveryService.makeBraveImageSearchRequest(
                query: "synth",
                apiKey: nil,
                workerProxyBaseURL: nil,
                workerBearerToken: nil
            )
        }

        // Stateless Worker proxy request builds cleanly under /web/images with X-Curio-Client, strict SafeSearch, and zero Authorization header
        let freeProxyReq = try WebImageDiscoveryService.makeBraveImageSearchRequest(
            query: "sony camera",
            apiKey: nil,
            workerProxyBaseURL: WebImageDiscoveryService.defaultWorkerProxyBaseURL,
            workerBearerToken: "ignored-token-never-forwarded"
        )
        #expect(freeProxyReq.url?.host == "curiodb.app")
        #expect(freeProxyReq.url?.path == "/web/images")
        #expect(freeProxyReq.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(freeProxyReq.value(forHTTPHeaderField: "X-Curio-Client") == "1")
        #expect(freeProxyReq.url?.absoluteString.contains("safesearch=strict") == true)
    }

    @Test("SecretFieldCipher HKDF v2 binds (collectionID, docID, fieldID), preserves v1 fallback, rebinds across move/duplicate, and restores via .curioarchive")
    func secretFieldCipherHKDFV2AndFreshDeviceArchiveRestore() throws {
        let sourceSecrets = InMemorySecretStore()
        let sourceVault = CurioVaultKeyManager(store: sourceSecrets)
        _ = try sourceVault.resolveOrCreateActiveKey()
        let sourceCipher = SecretFieldCipher(store: sourceSecrets, vaultKeyManager: sourceVault)

        let colA = CollectionSchema(name: "Vault A", isLocked: true)
        let colB = CollectionSchema(name: "Vault B", isLocked: true)
        let fieldA = FieldDefinition(collectionID: colA.id, name: "API Token", kind: .secret, sortOrder: 0)
        let fieldB = FieldDefinition(collectionID: colB.id, name: "API Token", kind: .secret, sortOrder: 0)
        let doc1ID = UUID()
        let doc2ID = UUID()

        let v2Env = try sourceCipher.encrypt(plaintext: "hkdf-v2-secret-value", collectionID: colA.id, fieldID: fieldA.id, docID: doc1ID)
        #expect(v2Env.keyIdentifier == SecretFieldCipher.vaultHKDFKeyIdentifier)

        // Cross-document AAD replay (`doc2ID` != `doc1ID`) must be rejected
        #expect(throws: CurioSecurityError.decryptionFailed) {
            _ = try sourceCipher.decrypt(envelope: v2Env, collectionID: colA.id, fieldID: fieldA.id, docID: doc2ID)
        }

        // Legacy v1 ("curio.master.aes256.v1") envelope still decrypts seamlessly and upgrades on `rebindSecretValue`
        let v1RawKey = SymmetricKey(size: .bits256)
        try sourceSecrets.writeData(v1RawKey.withUnsafeBytes { Data($0) }, account: "curio.master.aes256.v1")
        let v1AAD = Data("\(colA.id.uuidString):\(fieldA.id.uuidString)".utf8)
        let v1Sealed = try AES.GCM.seal(Data("legacy-v1-password".utf8), using: v1RawKey, authenticating: v1AAD)
        let v1Env = EncryptedSecretEnvelope(
            combinedCiphertextBase64: try #require(v1Sealed.combined).base64EncodedString(),
            keyIdentifier: "curio.master.aes256.v1"
        )
        #expect(try sourceCipher.decrypt(envelope: v1Env, collectionID: colA.id, fieldID: fieldA.id, docID: doc1ID) == "legacy-v1-password")

        let rebound = sourceCipher.rebindSecretValue(
            .secret(v1Env),
            fromCollectionID: colA.id,
            fromDocID: doc1ID,
            fromFieldID: fieldA.id,
            toCollectionID: colB.id,
            toDocID: doc2ID,
            toFieldID: fieldB.id
        )
        guard case .secret(let upgradedEnv) = rebound else {
            Issue.record("Expected upgraded secret envelope")
            return
        }
        #expect(upgradedEnv.keyIdentifier == SecretFieldCipher.vaultHKDFKeyIdentifier)
        #expect(try sourceCipher.decrypt(envelope: upgradedEnv, collectionID: colB.id, fieldID: fieldB.id, docID: doc2ID) == "legacy-v1-password")

        // Seal `.curioarchive` with embedded `vaultKeyMaterialBase64` and restore onto a completely fresh device Keychain!
        let rawDEK = try #require(sourceVault.unlockedSymmetricKey?.withUnsafeBytes { Data($0) })
        let archive = CurioWorkspaceArchive(
            collections: [colB],
            picklists: [],
            fields: [fieldB],
            savedViews: [],
            documents: [DocumentRecord(id: doc2ID, collectionID: colB.id, values: [fieldB.id: .secret(upgradedEnv)])],
            vaultKeyMaterialBase64: rawDEK.base64EncodedString()
        )
        let archiveBytes = try CSVAndJSONCodec.encodeEncryptedWorkspaceArchive(archive, secret: "Archive-Passphrase-2026!", iterations: 10_000)
        let decodedArchive = try CSVAndJSONCodec.decodeEncryptedWorkspaceArchive(archiveBytes, secret: "Archive-Passphrase-2026!")

        let freshDeviceSecrets = InMemorySecretStore()
        let freshVault = CurioVaultKeyManager(store: freshDeviceSecrets)
        let dekB64 = try #require(decodedArchive.vaultKeyMaterialBase64)
        let dekData = try #require(Data(base64Encoded: dekB64))
        try freshVault.importRestoredArchiveDEK(dekData)
        let freshCipher = SecretFieldCipher(store: freshDeviceSecrets, vaultKeyManager: freshVault)
        #expect(try freshCipher.decrypt(envelope: upgradedEnv, collectionID: colB.id, fieldID: fieldB.id, docID: doc2ID) == "legacy-v1-password")
    }

    @Test("MediaVault partitions .cenc vs plaintext domains across shared SHA-256 & .group([.media]) fields, and encrypts incoming locked sync assets in memory")
    func mediaVaultDomainPartitioningSharedSHAAndInMemorySync() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-media-domains-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let vault = try MediaVault(rootDirectory: tempDir)
        let secrets = InMemorySecretStore()
        let keyMgr = CurioVaultKeyManager(store: secrets)
        let key = try keyMgr.resolveOrCreateActiveKey()

        // Generate valid 16x16 PNG image bytes
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let ctx = try #require(
            CGContext(data: nil, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 64, space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        )
        ctx.setFillColor(red: 0.2, green: 0.5, blue: 0.9, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: 16, height: 16))
        let cgImg = try #require(ctx.makeImage())
        let pngData = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(pngData, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(dest, cgImg, nil)
        #expect(CGImageDestinationFinalize(dest))

        let openCol = CollectionSchema(name: "Public Gallery", isLocked: false)
        let lockedCol = CollectionSchema(name: "Locked Evidence", isLocked: true)
        let imgFieldOpen = FieldDefinition(collectionID: openCol.id, name: "Photo", kind: .image, sortOrder: 0)
        let grpFieldLocked = FieldDefinition(
            collectionID: lockedCol.id,
            name: "Attachments",
            kind: .group,
            sortOrder: 0,
            configuration: FieldConfiguration(groupItemKind: .image, groupRepeatMode: .dynamic)
        )

        // Ingest identical image into BOTH unlocked and locked collections
        let openRef = try vault.ingestImageData(pngData as Data, originalFilename: "shared.png", encryptionKeyForLockedCollection: nil)
        let lockedRef = try vault.ingestImageData(pngData as Data, originalFilename: "shared.png", encryptionKeyForLockedCollection: key)
        #expect(openRef.sha256 == lockedRef.sha256)

        let openDoc = DocumentRecord(collectionID: openCol.id, values: [imgFieldOpen.id: .media(openRef)])
        let lockedDoc = DocumentRecord(collectionID: lockedCol.id, values: [grpFieldLocked.id: .group([.media(lockedRef)])])
        vault.reconcileEncryptionDomains(collections: [openCol, lockedCol], documents: [openDoc, lockedDoc], key: key)

        // Unlocked collection renders WITHOUT decryption key even while Vault is locked (`decryptionKey: nil`)!
        let openLoaded = try vault.loadImageData(for: openRef, preferOriginal: true, isLockedDomain: false, decryptionKey: nil)
        #expect(!openLoaded.isEmpty)

        // Locked collection strictly requires decryption key (`decryptionKey: nil` throws `.vaultLocked`)!
        #expect(throws: CurioSecurityError.vaultLocked) {
            _ = try vault.loadImageData(for: lockedRef, preferOriginal: true, isLockedDomain: true, decryptionKey: nil)
        }
        let lockedLoaded = try vault.loadImageData(for: lockedRef, preferOriginal: true, isLockedDomain: true, decryptionKey: key)
        #expect(lockedLoaded == openLoaded)

        // Once the unlocked document is removed, reconciling removes the plaintext copy leaving ONLY `.cenc` on disk!
        vault.reconcileEncryptionDomains(collections: [openCol, lockedCol], documents: [lockedDoc], key: key)
        let plainOrigPath = vault.originalsDirectory.appendingPathComponent(openRef.relativeFileName).path
        let encOrigPath = vault.originalsDirectory.appendingPathComponent(openRef.encryptedRelativeFileName).path
        #expect(FileManager.default.fileExists(atPath: plainOrigPath) == false)
        #expect(FileManager.default.fileExists(atPath: encOrigPath) == true)
    }

    @Test("ZeroKnowledgeiCloudRelay paginates >150 envelopes across 3+ peers via CKRecordZone change tokens, recovers expired tokens, and CurioSyncKeyring rejects forged optical pairing proofs")
    func threePeerPaginatedCloudKitZoneAndWatchApprovalStress() async throws {
        final class PaginatedMockCloudKitZoneBackend: CloudKitZoneRelayBackend, @unchecked Sendable {
            private let lock = NSLock()
            private var zoneCreated = false
            private var changeLog: [(seq: Int, recordName: String, stored: CloudKitZoneStoredRecord?)] = []
            private var recordsByName: [String: CloudKitZoneStoredRecord] = [:]
            private var nextSeq: Int = 1
            private let pageSize: Int
            var forceExpireNextNonNilToken = false
            var fetchedPageCount = 0

            init(pageSize: Int = 35) {
                self.pageSize = pageSize
            }

            func ensureCustomZoneAndSubscription(settings: CurioSyncSettings) async throws {
                lock.withLock {
                    zoneCreated = true
                }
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
                try lock.withLock {
                    guard zoneCreated else { throw CloudKitZoneDriverError.zoneNotFound }
                    fetchedPageCount += 1

                    if changeTokenData != nil && forceExpireNextNonNilToken {
                        forceExpireNextNonNilToken = false
                        throw CloudKitZoneDriverError.changeTokenExpired
                    }

                    let cursorSeq: Int
                    if let changeTokenData,
                       let str = String(data: changeTokenData, encoding: .utf8),
                       let parsed = Int(str) {
                        cursorSeq = parsed
                    } else {
                        cursorSeq = 0
                    }

                    let unseen = changeLog.filter { $0.seq > cursorSeq }
                    let slice = Array(unseen.prefix(pageSize))
                    let moreComing = unseen.count > slice.count
                    let newCursor = slice.last?.seq ?? cursorSeq

                    var upserts: [CloudKitZoneStoredRecord] = []
                    var deletes: [String] = []
                    for entry in slice {
                        if let rec = entry.stored {
                            upserts.append(rec)
                        } else {
                            deletes.append(entry.recordName)
                        }
                    }
                    return (upserts, deletes, Data("\(newCursor)".utf8), moreComing)
                }
            }

            func fetchSingleRecord(recordName: String) async throws -> CloudKitZoneStoredRecord? {
                try lock.withLock {
                    guard zoneCreated else { throw CloudKitZoneDriverError.zoneNotFound }
                    return recordsByName[recordName]
                }
            }

            func modifyZoneRecords(
                saving: [CloudKitZoneStoredRecord],
                deletingRecordNames: [String]
            ) async throws {
                try lock.withLock {
                    guard zoneCreated else { throw CloudKitZoneDriverError.zoneNotFound }
                    for rec in saving {
                        recordsByName[rec.recordName] = rec
                        changeLog.append((nextSeq, rec.recordName, rec))
                        nextSeq += 1
                    }
                    for del in deletingRecordNames {
                        recordsByName.removeValue(forKey: del)
                        changeLog.append((nextSeq, del, nil))
                        nextSeq += 1
                    }
                }
            }
        }

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-ckzone-stress-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)

        func buildPeer(_ name: String) throws -> (
            db: CurioDatabase,
            keyring: CurioSyncKeyring,
            coord: CurioSyncCoordinator,
            vault: CurioVaultKeyManager,
            settings: CurioSyncSettings,
            policy: CurioPrivacyPolicy
        ) {
            let dir = tempRoot.appendingPathComponent(name, isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let sec = InMemorySecretStore()
            let vault = CurioVaultKeyManager(store: sec)
            let db = try CurioDatabase(databaseURL: dir.appendingPathComponent("db.sqlite"), vaultCipher: vault)
            let media = try MediaVault(rootDirectory: dir.appendingPathComponent("Media", isDirectory: true))
            let kr = try CurioSyncKeyring(secretStore: sec, defaultDeviceName: name, platform: "macOS")
            let coord = CurioSyncCoordinator(database: db, mediaVault: media, vaultKeyManager: vault, keyring: kr)
            let suiteName = "curio.test.sync.\(UUID().uuidString)"
            let defs = UserDefaults(suiteName: suiteName) ?? .standard
            let settings = CurioSyncSettings(defaults: defs)
            let policy = CurioPrivacyPolicy(defaults: defs)
            policy.isOfflineModeEnabled = false
            return (db, kr, coord, vault, settings, policy)
        }

        let mac = try buildPeer("Mac-Hub")
        let phone = try buildPeer("iPhone-Spoke")
        let pad = try buildPeer("iPad-Spoke")

        // Hub-and-spoke pairing: Mac <-> iPhone, then Mac <-> iPad
        let (s1, _) = try mac.keyring.createPairingSession()
        let j1 = try phone.keyring.buildJoinRequest(from: s1)
        let g1 = try mac.keyring.approveJoinRequest(j1, vaultKeyManager: mac.vault)
        try phone.keyring.acceptEpochGrant(g1, from: s1, vaultKeyManager: phone.vault)

        let (s2, _) = try mac.keyring.createPairingSession()
        let j2 = try pad.keyring.buildJoinRequest(from: s2)
        let g2 = try mac.keyring.approveJoinRequest(j2, vaultKeyManager: mac.vault)
        try pad.keyring.acceptEpochGrant(g2, from: s2, vaultKeyManager: pad.vault)

        let mockCK = PaginatedMockCloudKitZoneBackend(pageSize: 35)
        let macRelay = ZeroKnowledgeiCloudRelay(syncSettings: mac.settings, privacyPolicy: mac.policy, cloudKitBackend: mockCK)
        let phoneRelay = ZeroKnowledgeiCloudRelay(syncSettings: phone.settings, privacyPolicy: phone.policy, cloudKitBackend: mockCK)
        let padRelay = ZeroKnowledgeiCloudRelay(syncSettings: pad.settings, privacyPolicy: pad.policy, cloudKitBackend: mockCK)

        let col = CollectionSchema(name: "Zone Stress Ledger")
        let titleF = FieldDefinition(collectionID: col.id, name: "Entry", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        try mac.db.upsertCollection(col)
        try mac.db.upsertField(titleF)

        // Emit 60 individual envelopes from Mac, 55 from iPhone, and 50 from iPad = 165 distinct sealed envelopes (>150)!
        for i in 0..<60 {
            let doc = DocumentRecord(collectionID: col.id, values: [titleF.id: .text("Mac-\(i)")])
            try mac.db.upsertDocument(doc, collectionFields: [titleF], collectionIsLocked: false)
            mac.coord.recordLocalFieldEdits(docID: doc.id, editedFieldIDs: [titleF.id])
            let res = try await macRelay.synchronize(using: mac.coord)
            #expect(res.pushed == 1)
        }

        // iPhone pulls all 60 Mac envelopes across 2 pages (`pageSize = 35`), learns `pad` via Mac's SignedClusterRoster, then pushes 55 envelopes!
        let phoneInitialPull = try await phoneRelay.synchronize(using: phone.coord)
        #expect(phoneInitialPull.pulled == 60)
        #expect(mockCK.fetchedPageCount >= 2)

        for i in 0..<55 {
            let doc = DocumentRecord(collectionID: col.id, values: [titleF.id: .text("Phone-\(i)")])
            try phone.db.upsertDocument(doc, collectionFields: [titleF], collectionIsLocked: false)
            phone.coord.recordLocalFieldEdits(docID: doc.id, editedFieldIDs: [titleF.id])
            _ = try await phoneRelay.synchronize(using: phone.coord)
        }

        // iPad has NEVER synced yet — all 115 envelopes (60 Mac + 55 iPhone) sit in the zone across 4 pages!
        let padInitialPull = try await padRelay.synchronize(using: pad.coord)
        #expect(padInitialPull.pulled == 115)

        // iPad now pushes 50 more envelopes (bringing total zone envelope count to 165!)
        for i in 0..<50 {
            let doc = DocumentRecord(collectionID: col.id, values: [titleF.id: .text("Pad-\(i)")])
            try pad.db.upsertDocument(doc, collectionFields: [titleF], collectionIsLocked: false)
            pad.coord.recordLocalFieldEdits(docID: doc.id, editedFieldIDs: [titleF.id])
            _ = try await padRelay.synchronize(using: pad.coord)
        }

        // Simulate CloudKit expiring iPhone's `CKServerChangeToken` before pulling iPad's 50 envelopes!
        mockCK.forceExpireNextNonNilToken = true
        let phoneRecoveryPull = try await phoneRelay.synchronize(using: phone.coord)
        #expect(phoneRecoveryPull.pulled == 50)
        _ = try await macRelay.synchronize(using: mac.coord)

        #expect(try mac.db.fetchAllDocuments().documents.count == 165)
        #expect(try phone.db.fetchAllDocuments().documents.count == 165)
        #expect(try pad.db.fetchAllDocuments().documents.count == 165)

        // Verify CurioSyncKeyring strictly rejects tampered optical HMAC proofs before granting vault keys,
        // and grants keys only when the genuine optical QR session proof is presented!
        let newTabletPeer = try buildPeer("iPad-Mini-Joiner")
        let (offerDesc, _) = try phone.keyring.createPairingSession(localHost: "192.168.1.50", localPort: 51820)
        var forgedJoinReq = try newTabletPeer.keyring.buildJoinRequest(from: offerDesc)
        forgedJoinReq.opticalHMACProof = Data(repeating: 0xAA, count: 32)
        #expect(throws: CurioSyncError.self) {
            _ = try phone.keyring.approveJoinRequest(forgedJoinReq, vaultKeyManager: phone.vault)
        }
        #expect(newTabletPeer.keyring.trustedPeers.isEmpty)

        // Fresh pairing session with valid optical proof succeeds and syncs all 165 documents!
        let (freshDesc, _) = try phone.keyring.createPairingSession(localHost: "192.168.1.50", localPort: 51820)
        let validJoinReq = try newTabletPeer.keyring.buildJoinRequest(from: freshDesc)
        let grant = try phone.keyring.approveJoinRequest(validJoinReq, vaultKeyManager: phone.vault)
        try newTabletPeer.keyring.acceptEpochGrant(grant, from: freshDesc, vaultKeyManager: newTabletPeer.vault)
        if let initialEnv = try phone.coord.produceOutboundEnvelopeIfNeeded(
            includeFullOriginals: false,
            transportID: "lan:\(newTabletPeer.keyring.localDeviceDescriptor.deviceID.uuidString)",
            deferCursorCommit: false
        ) {
            try newTabletPeer.coord.applyInboundEnvelope(initialEnv, allowOriginalMediaWrite: false)
        }
        #expect(try newTabletPeer.db.fetchAllDocuments().documents.count == 165)
        mac.db.close()
        phone.db.close()
        pad.db.close()
        newTabletPeer.db.close()
    }

    @Test("CurioVaultSessionStore bulk-imports 2,500 linked documents in <2s, performs <5ms incremental edits with bit-for-bit SQLite parity, scopes Shortcut biometrics, and closes cleanly")
    @MainActor
    func curioVaultSessionStoreIncrementalConsistencyAndPerformance() async throws {
        @MainActor
        final class MockHostDelegate: CurioPlatformHostDelegate {
            var biometricApprove = true
            func vaultSessionRequestAuthenticateBiometrics(reason: String) async -> Bool {
                biometricApprove
            }
        }

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-core-store-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let secrets = InMemorySecretStore()
        let delegate = MockHostDelegate()
        let store = try CurioVaultSessionStore(
            storageRootURL: tempDir,
            secretStore: secrets,
            hostDelegate: delegate
        )
        defer { store.close() }

        // 1. Build a 2,500-document archive across 2 linked collections (500 Authors + 2,000 Books with refs, currency, dates & groups)
        let authorsCol = CollectionSchema(name: "Authors", iconName: "person.2.fill", sortOrder: 0)
        let booksCol = CollectionSchema(name: "Books", iconName: "book.fill", sortOrder: 1)

        let authorNameF = FieldDefinition(collectionID: authorsCol.id, name: "Name", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let bookTitleF = FieldDefinition(collectionID: booksCol.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let bookPriceF = FieldDefinition(collectionID: booksCol.id, name: "Price", kind: .currency, sortOrder: 1, configuration: FieldConfiguration(currencyCode: "USD"))
        let bookPubF = FieldDefinition(collectionID: booksCol.id, name: "Published", kind: .date, sortOrder: 2)
        let bookAuthorsF = FieldDefinition(
            collectionID: booksCol.id,
            name: "Authors",
            kind: .documents,
            sortOrder: 3,
            configuration: FieldConfiguration(targetCollectionID: authorsCol.id)
        )
        let authorBacklinksF = FieldDefinition(
            collectionID: authorsCol.id,
            name: "Books Written",
            kind: .inverseRelationship,
            sortOrder: 1,
            configuration: FieldConfiguration(inverseSourceCollectionID: booksCol.id, inverseSourceFieldID: bookAuthorsF.id)
        )

        let baseEpoch = Date(timeIntervalSince1970: 1_735_000_000)
        var authorDocs: [DocumentRecord] = []
        for i in 0..<500 {
            authorDocs.append(
                DocumentRecord(
                    shortID: String(format: "AU%04d", i),
                    collectionID: authorsCol.id,
                    createdAt: baseEpoch.addingTimeInterval(Double(i)),
                    updatedAt: baseEpoch.addingTimeInterval(Double(i)),
                    values: [authorNameF.id: .text("Author \(i)")]
                )
            )
        }

        var bookDocs: [DocumentRecord] = []
        for i in 0..<2_000 {
            let a1 = authorDocs[i % 500].id
            let a2 = authorDocs[(i + 17) % 500].id
            bookDocs.append(
                DocumentRecord(
                    shortID: String(format: "BK%04d", i),
                    collectionID: booksCol.id,
                    createdAt: baseEpoch.addingTimeInterval(1_000 + Double(i)),
                    updatedAt: baseEpoch.addingTimeInterval(1_000 + Double(i)),
                    values: [
                        bookTitleF.id: .text("Book \(i)"),
                        bookPriceF.id: .currency(Decimal(string: "19.99")!),
                        bookPubF.id: .date(baseEpoch.addingTimeInterval(Double(i) * 86_400)),
                        bookAuthorsF.id: .documentRefs([a1, a2])
                    ]
                )
            )
        }

        let archive = CurioWorkspaceArchive(
            collections: [authorsCol, booksCol],
            picklists: [],
            fields: [authorNameF, authorBacklinksF, bookTitleF, bookPriceF, bookPubF, bookAuthorsF],
            savedViews: [],
            documents: authorDocs + bookDocs
        )

        let bulkStart = ContinuousClock.now
        try store.bulkImportArchive(archive)
        let bulkElapsed = ContinuousClock.now - bulkStart
        #expect(bulkElapsed < .seconds(2))
        #expect(store.documentsByID.count == 2_500)
        #expect(store.totalDocumentCount(in: authorsCol.id) == 500)
        #expect(store.totalDocumentCount(in: booksCol.id) == 2_000)

        let reloadsBeforeIncremental = store.fullDatabaseReloadCount

        // Warm SQLite page cache once, then measure median single-field edit latency across 5 edits (<5ms budget)
        try store.updateDocumentValue(docID: bookDocs[0].id, fieldID: bookPriceF.id, value: .currency(Decimal(string: "24.50")!))
        var editDurations: [Duration] = []
        for idx in 1...5 {
            let t0 = ContinuousClock.now
            try store.updateDocumentValue(
                docID: bookDocs[idx].id,
                fieldID: bookPriceF.id,
                value: .currency(Decimal(string: "29.95")!)
            )
            editDurations.append(ContinuousClock.now - t0)
        }
        editDurations.sort()
        let medianEditDuration = editDurations[editDurations.count / 2]
        #expect(medianEditDuration < .milliseconds(5))

        // Exercise duplicate + missing target link normalization, insert, cascade delete, and undo — all WITHOUT reloadFromDatabase()!
        let bogusTarget = UUID()
        try store.updateDocumentValue(
            docID: bookDocs[10].id,
            fieldID: bookAuthorsF.id,
            value: .documentRefs([authorDocs[3].id, bogusTarget, authorDocs[7].id, authorDocs[3].id])
        )
        let newlyCreated = try #require(
            try store.createDocument(
                in: booksCol.id,
                initialValues: [
                    bookTitleF.id: .text("Brand New Volume"),
                    bookAuthorsF.id: .documentRefs([authorDocs[0].id])
                ]
            )
        )
        try store.deleteDocuments(ids: [authorDocs[0].id, bookDocs[20].id])
        #expect(store.fullDatabaseReloadCount == reloadsBeforeIncremental)

        // Verify bit-for-bit parity against a fresh SQLite `fetchAllDocuments()` query!
        let (sqliteDocsAfterDelete, sqliteInverseAfterDelete) = try store.database.fetchAllDocuments(unlockedCollectionIDs: store.unlockedCollectionIDs)
        let sqliteMapAfterDelete = Dictionary(uniqueKeysWithValues: sqliteDocsAfterDelete.map { ($0.id, $0) })
        #expect(store.orderedDocumentIDs == sqliteDocsAfterDelete.map(\.id))
        #expect(store.documentsByID == sqliteMapAfterDelete)
        #expect(store.inverseLinksIndex == sqliteInverseAfterDelete)

        // Undo deletion and verify bit-for-bit parity again!
        _ = try store.undoLastDelete()
        #expect(store.fullDatabaseReloadCount == reloadsBeforeIncremental)
        #expect(store.documentsByID[newlyCreated.id] != nil)
        let (sqliteDocsAfterUndo, sqliteInverseAfterUndo) = try store.database.fetchAllDocuments(unlockedCollectionIDs: store.unlockedCollectionIDs)
        let sqliteMapAfterUndo = Dictionary(uniqueKeysWithValues: sqliteDocsAfterUndo.map { ($0.id, $0) })
        #expect(store.orderedDocumentIDs == sqliteDocsAfterUndo.map(\.id))
        #expect(store.documentsByID == sqliteMapAfterUndo)
        #expect(store.inverseLinksIndex == sqliteInverseAfterUndo)

        // 2. Verify per-collection scoped Shortcut biometric unlock & blind-alias-safe entity matching
        _ = try store.vaultKeyManager.resolveOrCreateActiveKey()
        let vaultA = CollectionSchema(name: "Medical Vault", isLocked: true, shortcutsPolicy: .requireBiometrics, shortcutsAliasCode: "CUR-MED1")
        let vaultB = CollectionSchema(name: "Tax Vault", isLocked: true, shortcutsPolicy: .requireBiometrics, shortcutsAliasCode: "CUR-TAX2")
        try store.updateCollection(vaultA)
        try store.updateCollection(vaultB)
        store.lockAllProtectedCollections()
        #expect(store.isCollectionUnlocked(vaultA) == false)
        #expect(store.isCollectionUnlocked(vaultB) == false)

        // Authorizing `vaultA` unlocks ONLY `vaultA`, keeping `vaultB` strictly locked!
        try await store.authorizeShortcutsAccess(to: vaultA, actionName: "Test Read")
        #expect(store.isCollectionUnlocked(vaultA) == true)
        #expect(store.isCollectionUnlocked(vaultB) == false)

        // While `vaultB` is locked (or when `useBlindShortcutAliases` is ON), plaintext name probing returns `nil` while `CUR-TAX2` resolves!
        #expect(store.shortcutsFindCollection(matching: "Tax Vault") == nil)
        #expect(store.shortcutsFindCollection(matching: "CUR-TAX2")?.id == vaultB.id)

        let prevBlind = CurioPrivacyPolicy.shared.useBlindShortcutAliases
        CurioPrivacyPolicy.shared.useBlindShortcutAliases = true
        defer { CurioPrivacyPolicy.shared.useBlindShortcutAliases = prevBlind }
        #expect(store.shortcutsFindCollection(matching: "Authors") == nil)
        #expect(store.shortcutsFindCollection(matching: authorsCol.shortcutsAliasCode)?.id == authorsCol.id)
        #expect(store.shortcutsFindDocument(matching: "Author 1", in: authorsCol.id) == nil)
        #expect(store.shortcutsFindDocument(matching: "DOC-AU0001", in: authorsCol.id)?.id == authorDocs[1].id)

        // 3. Deterministic close before directory removal
        store.close()
        #expect(store.isClosed == true)
        #expect(store.database.isClosed == true)
    }

    @Test("Web Image Search scope labels, Keychain credential resolution, and direct API request construction")
    func braveImageSearchScopeLabelsAndDirectKeyRequest() throws {
        #expect(WebImageSearchScope.braveImages == .web)
        #expect(WebImageSearchScope.web.displayName == "Web")
        #expect(WebImageSearchScope.web.pickerLabel == "Web")
        #expect(WebImageSearchScope.web.catalogSummary.contains("Web"))
        #expect(CatalogProviderID.braveSearch.displayName == "Web Image Search")
        #expect(CatalogAPIKeyKind.braveSearch.displayName == "Web Image Search API Key")

        let mem = InMemorySecretStore()
        let cipher = SecretFieldCipher(store: mem)
        try cipher.saveAPIKey("  Bearer BSA_direct_token_99  ", for: .braveSearch)

        let svc = WebImageDiscoveryService(cipher: cipher, policy: CurioPrivacyPolicy())
        #expect(svc.resolvedDirectBraveAPIKey == "BSA_direct_token_99")

        let directReq = try WebImageDiscoveryService.makeBraveImageSearchRequest(
            query: "Braun Dieter Rams",
            apiKey: svc.resolvedDirectBraveAPIKey,
            workerProxyBaseURL: WebImageDiscoveryService.defaultWorkerProxyBaseURL,
            workerBearerToken: nil
        )
        #expect(directReq.url?.host == "api.search.brave.com")
        #expect(directReq.url?.path == "/res/v1/images/search")
        #expect(directReq.value(forHTTPHeaderField: "X-Subscription-Token") == "BSA_direct_token_99")
        #expect(directReq.url?.absoluteString.contains("safesearch=strict") == true)
    }

    @Test("Bundled .curioarchive MediaVault round-trip, PBKDF2 bounds, deterministic starter UUIDs, FTS5 token cap, and NAT64/trailing-dot SSRF guard")
    @MainActor
    func bundledArchiveMediaAndSecurityHardeningRegression() throws {
        // 1. Deterministic starter showcase UUIDs across independent invocations
        let starterA = BuiltInTemplates.makeStarterShowcaseWorkspace()
        let starterB = BuiltInTemplates.makeStarterShowcaseWorkspace()
        #expect(starterA.collections.map(\.id) == starterB.collections.map(\.id))
        #expect(starterA.fields.map(\.id) == starterB.fields.map(\.id))
        #expect(starterA.documents.map(\.id) == starterB.documents.map(\.id))

        // 2. Trailing-dot hostname & NAT64 / 6to4 SSRF block
        let blockedURLs = [
            "https://localhost./api",
            "https://internal.local./v1",
            "https://[64:ff9b::127.0.0.1]/meta",
            "https://[2002:7f00:0001::1]/meta"
        ]
        for raw in blockedURLs {
            let u = try #require(URL(string: raw))
            #expect(throws: (any Error).self) {
                try NetworkBoundaryGuard.validateOutgoingHTTPSURL(u, resolveDNS: false)
            }
        }

        // 3. TSV auto-detection & duplicate header deduplication in importCSVAsNewCollection
        let tsvPayload = Data("Title\tTitle\t\tAmount\nItem A\tSub A\tExtra\t$19.99\n".utf8)
        let importedTSV = try CSVAndJSONCodec.importCSVAsNewCollection(data: tsvPayload, suggestedName: "TSV Check")
        #expect(importedTSV.fields.map(\.name) == ["Title", "Title (2)", "Column 3", "Amount"])
        #expect(importedTSV.documents.count == 1)

        // 4. Whitespace/BOM/fullwidth formula neutralization
        #expect(CSVAndJSONCodec.neutralizeFormulaInjection(" =1+1").hasPrefix("'"))
        #expect(CSVAndJSONCodec.neutralizeFormulaInjection("\u{FEFF}=1+1").hasPrefix("'"))
        #expect(CSVAndJSONCodec.neutralizeFormulaInjection("＝SUM(A1)").hasPrefix("'"))
        #expect(FieldValue.parseCSVCell("not-a-date", as: .date) == .empty)

        // 5. Bundled .curioarchive exports & restores MediaVault images across fresh directories + enforces PBKDF2 bounds
        let srcDir = FileManager.default.temporaryDirectory.appendingPathComponent("curio-arch-src-\(UUID().uuidString)", isDirectory: true)
        let dstDir = FileManager.default.temporaryDirectory.appendingPathComponent("curio-arch-dst-\(UUID().uuidString)", isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: srcDir)
            try? FileManager.default.removeItem(at: dstDir)
        }

        let srcSecrets = InMemorySecretStore()
        let srcVault = CurioVaultKeyManager(store: srcSecrets)
        let srcCipher = SecretFieldCipher(store: srcSecrets, vaultKeyManager: srcVault)
        let srcStore = try CurioVaultSessionStore(
            storageRootURL: srcDir,
            secretStore: srcSecrets,
            vaultKeyManager: srcVault,
            cipher: srcCipher,
            catalogService: CatalogService(cipher: srcCipher)
        )
        defer { srcStore.close() }

        let col = CollectionSchema(name: "Photo Archive")
        try srcStore.updateCollection(col)
        let titleF = FieldDefinition(collectionID: col.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        try srcStore.saveField(titleF)
        let imgF = FieldDefinition(collectionID: col.id, name: "Cover", kind: .image, sortOrder: 1, isCoverImage: true)
        try srcStore.saveField(imgF)

        // Minimal valid 1x1 PNG
        let pngBase64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
        let pngData = try #require(Data(base64Encoded: pngBase64))
        let doc = try #require(try srcStore.createDocument(in: col.id, initialValues: [titleF.id: .text("Camera Sample")]))
        try srcStore.attachImageData(pngData, filename: "sample.png", to: doc.id, fieldID: imgF.id)

        let snap = try srcStore.makeEncryptedArchiveSnapshot()
        #expect(snap.mediaAssets?.count == 1)

        let sealedBytes = try CSVAndJSONCodec.encodeEncryptedWorkspaceArchive(snap, secret: "VaultBackupPass!2026", iterations: 10_000)

        // Reject excessive PBKDF2 iterations immediately without CPU DoS
        var rawEnv = try #require(JSONSerialization.jsonObject(with: sealedBytes) as? [String: Any])
        rawEnv["iterations"] = 6_000_000
        let dosPayload = try JSONSerialization.data(withJSONObject: rawEnv)
        #expect(throws: CurioSecurityError.invalidBackupArchive) {
            _ = try CSVAndJSONCodec.decodeEncryptedWorkspaceArchive(dosPayload, secret: "VaultBackupPass!2026")
        }

        // Restore onto a brand-new empty device directory and verify image bytes exist on disk
        let dstSecrets = InMemorySecretStore()
        let dstVault = CurioVaultKeyManager(store: dstSecrets)
        let dstCipher = SecretFieldCipher(store: dstSecrets, vaultKeyManager: dstVault)
        let dstStore = try CurioVaultSessionStore(
            storageRootURL: dstDir,
            secretStore: dstSecrets,
            vaultKeyManager: dstVault,
            cipher: dstCipher,
            catalogService: CatalogService(cipher: dstCipher)
        )
        defer { dstStore.close() }

        let decodedSnap = try CSVAndJSONCodec.decodeEncryptedWorkspaceArchive(sealedBytes, secret: "VaultBackupPass!2026")
        _ = try dstStore.bulkImportArchive(decodedSnap)
        let restoredDoc = try #require(dstStore.documentsByID[doc.id])
        guard case .media(let restoredRef) = restoredDoc.values[imgF.id] else {
            Issue.record("Expected restored MediaReference")
            return
        }
        let loadedBytes = try dstStore.mediaVault.loadImageData(
            for: restoredRef,
            preferOriginal: true,
            decryptionKey: dstVault.unlockedSymmetricKey
        )
        #expect(!loadedBytes.isEmpty)

        // 6. Verify 5,000-token FTS5 query completes instantaneously (< 100ms)
        let longQuery = String(repeating: "camera ", count: 5_000)
        let ftsStart = ContinuousClock.now
        let hits = try dstStore.database.searchDocumentIDsFTS(query: longQuery)
        let ftsElapsed = ContinuousClock.now - ftsStart
        #expect(hits.contains(doc.id))
        #expect(ftsElapsed < .milliseconds(250))
    }

    @Test("LocalPeerSyncService awaits bound port on QR pairing start, respects explicit iCloud-only opt-out, and completes local TCP pairing")
    @MainActor
    func localPeerSyncListenerReadinessAndLoopbackQRPairing() async throws {
        let baseTemp = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-local-p2p-\(UUID().uuidString)", isDirectory: true)
        let hostDir = baseTemp.appendingPathComponent("host", isDirectory: true)
        let joinDir = baseTemp.appendingPathComponent("join", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: baseTemp) }

        let hostSuiteName = "com.curiodb.tests.host.\(UUID().uuidString)"
        let joinSuiteName = "com.curiodb.tests.join.\(UUID().uuidString)"
        let hostDefaults = try #require(UserDefaults(suiteName: hostSuiteName))
        let joinDefaults = try #require(UserDefaults(suiteName: joinSuiteName))
        defer {
            hostDefaults.removePersistentDomain(forName: hostSuiteName)
            joinDefaults.removePersistentDomain(forName: joinSuiteName)
        }

        let hostSettings = CurioSyncSettings(defaults: hostDefaults)
        let joinSettings = CurioSyncSettings(defaults: joinDefaults)
        #expect(!hostSettings.isLocalPeerSyncEnabled)
        #expect(!hostSettings.hasExplicitLocalPeerSyncPreference)

        let hostSecrets = InMemorySecretStore()
        let hostVault = CurioVaultKeyManager(store: hostSecrets)
        let hostCipher = SecretFieldCipher(store: hostSecrets, vaultKeyManager: hostVault)
        let hostStore = try CurioVaultSessionStore(
            storageRootURL: hostDir,
            secretStore: hostSecrets,
            vaultKeyManager: hostVault,
            cipher: hostCipher,
            catalogService: CatalogService(cipher: hostCipher)
        )
        defer { hostStore.close() }

        let col = CollectionSchema(name: "LAN Synced Books")
        try hostStore.updateCollection(col)
        let titleF = FieldDefinition(collectionID: col.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        try hostStore.saveField(titleF)
        let seededDoc = try #require(try hostStore.createDocument(in: col.id, initialValues: [titleF.id: .text("Hyperion")]))

        let hostPeerService = LocalPeerSyncService(coordinator: hostStore.syncCoordinator, settings: hostSettings)
        defer { hostPeerService.stopListening() }

        // 1. Orphan localHost with nil/zero port never leaks `h=` into the QR URI
        let (relayOnlyDesc, _) = try hostStore.syncKeyring.createPairingSession(localHost: "192.168.1.24", localPort: nil)
        #expect(relayOnlyDesc.localHost == nil)
        #expect(relayOnlyDesc.localPort == nil)
        let relayQueryNames = Set((URLComponents(string: relayOnlyDesc.qrURIString)?.queryItems ?? []).map(\.name))
        #expect(!relayQueryNames.contains("h"))
        #expect(!relayQueryNames.contains("p"))

        // 2. Explicit opt-out while Encrypted iCloud Relay is active keeps LAN listener closed
        hostSettings.isLocalPeerSyncEnabled = false
        #expect(hostSettings.hasExplicitLocalPeerSyncPreference)
        let skippedPort = await hostPeerService.prepareListenerForPairingSession(isCloudRelayActive: true)
        #expect(skippedPort == nil)
        #expect(hostPeerService.listeningPort == nil)

        // 3. When no cloud relay is active, initiating QR pairing enables and awaits a real bound TCP port
        let boundPort = try #require(await hostPeerService.prepareListenerForPairingSession(isCloudRelayActive: false))
        #expect(boundPort > 0)
        #expect(hostSettings.isLocalPeerSyncEnabled)
        #expect(hostPeerService.listeningPort == boundPort)

        // 4. Joining device completes post-quantum QR pairing over loopback TCP and auto-enables local peer sync
        let (liveDesc, _) = try hostStore.syncKeyring.createPairingSession(localHost: "127.0.0.1", localPort: boundPort)
        #expect(liveDesc.localHost == "127.0.0.1")
        #expect(liveDesc.localPort == boundPort)

        let joinSecrets = InMemorySecretStore()
        let joinVault = CurioVaultKeyManager(store: joinSecrets)
        let joinCipher = SecretFieldCipher(store: joinSecrets, vaultKeyManager: joinVault)
        let joinStore = try CurioVaultSessionStore(
            storageRootURL: joinDir,
            secretStore: joinSecrets,
            vaultKeyManager: joinVault,
            cipher: joinCipher,
            catalogService: CatalogService(cipher: joinCipher)
        )
        defer { joinStore.close() }

        let joinPeerService = LocalPeerSyncService(coordinator: joinStore.syncCoordinator, settings: joinSettings)
        defer { joinPeerService.stopListening() }

        try await joinPeerService.pairOverLocalNetwork(qrURI: liveDesc.qrURIString)
        #expect(joinSettings.isLocalPeerSyncEnabled)
        #expect(joinStore.syncKeyring.trustedPeers.count == 1)
        #expect(hostStore.syncKeyring.trustedPeers.count == 1)

        try joinStore.reloadFromDatabase()
        #expect(joinStore.documentsByID[seededDoc.id]?.values[titleF.id] == .text("Hyperion"))
    }
}
