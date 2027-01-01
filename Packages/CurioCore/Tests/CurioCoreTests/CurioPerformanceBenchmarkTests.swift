import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Testing
@testable import CurioCore

@Suite("CurioCore Performance Benchmark & Regression Suite", .serialized)
struct CurioPerformanceBenchmarkTests {

    @MainActor
    @Test("Baseline micro-benchmarks: 1,000-doc upsert/FTS5, documents(in:), formula visibility/sort, widget snapshot & FieldValue equality")
    func coreHotPathMicroBenchmarks() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-perf-bench-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let store = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: InMemorySecretStore())
        let colA = CollectionSchema(name: "Catalog A", iconName: "archivebox.fill", accentHex: "#007AFF")
        let colB = CollectionSchema(name: "Catalog B", iconName: "books.vertical.fill", accentHex: "#34C759")
        try store.database.upsertCollection(colA)
        try store.database.upsertCollection(colB)

        let titleA = FieldDefinition(collectionID: colA.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let priceA = FieldDefinition(
            collectionID: colA.id,
            name: "Price",
            kind: .currency,
            sortOrder: 1,
            configuration: FieldConfiguration(currencyCode: "USD")
        )
        let qtyA = FieldDefinition(collectionID: colA.id, name: "Qty", kind: .integer, sortOrder: 2)
        let totalA = FieldDefinition(
            collectionID: colA.id,
            name: "Total",
            kind: .formula,
            sortOrder: 3,
            configuration: FieldConfiguration(
                currencyCode: "USD",
                formulaExpression: "ROUND({Price} * {Qty}, 2)"
            )
        )
        let condA = FieldDefinition(
            collectionID: colA.id,
            name: "High Value Note",
            kind: .text,
            sortOrder: 4,
            configuration: FieldConfiguration(
                conditionalVisibility: ConditionalVisibilityRule(
                    isEnabled: true,
                    mode: .formula,
                    formulaCondition: "{Price} > 50"
                )
            )
        )
        let titleB = FieldDefinition(collectionID: colB.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)

        let colAFields = [titleA, priceA, qtyA, totalA, condA]
        let colBFields = [titleB]
        for field in colAFields + colBFields {
            try store.database.upsertField(field)
        }

        // Seed 1,000 documents across two collections
        for i in 0..<1_000 {
            let isA = i < 600
            let colID = isA ? colA.id : colB.id
            var values: [UUID: FieldValue] = [:]
            if isA {
                let priceVal = Decimal((i % 90) + 10) + Decimal(sign: .plus, exponent: -1, significand: 5)
                values[titleA.id] = .text("Artifact #\(i) Edition")
                values[priceA.id] = .currency(priceVal)
                values[qtyA.id] = .integer(Int64((i % 5) + 1))
                values[condA.id] = .text("Curated note \(i)")
            } else {
                values[titleB.id] = .text("Reference #\(i)")
            }
            let doc = DocumentRecord(
                collectionID: colID,
                isFavorite: i % 25 == 0,
                values: values
            )
            try store.database.upsertDocument(
                doc,
                collectionFields: isA ? colAFields : colBFields,
                collectionIsLocked: false
            )
        }
        try store.reloadFromDatabase()
        let reloadCountBeforeIncrementalUpserts = store.fullDatabaseReloadCount

        let clock = ContinuousClock()

        // 1. Single-document upsert + FTS5 update latency (50 iterations)
        let docsA = store.documents(in: colA.id)
        #expect(docsA.count == 600)
        var sampleDoc = docsA[0]
        let tUpsert = clock.measure {
            for i in 0..<50 {
                sampleDoc.values[titleA.id] = FieldValue.text("Artifact Updated \(i)")
                _ = try? store.upsertDocument(sampleDoc, editedFieldIDs: [titleA.id], scheduleSync: false)
            }
        }

        // 2. documents(in:) lookup throughput (200 iterations)
        var docsCountChecksum = 0
        let tDocsIn = clock.measure {
            for _ in 0..<200 {
                docsCountChecksum += store.documents(in: colA.id).count
            }
        }
        #expect(docsCountChecksum == 600 * 200)

        // 3. formulaContext + conditional visibility (600 docs)
        let ctx = store.formulaContext
        var visibleCount = 0
        let tCondVis = clock.measure {
            for doc in docsA {
                if FormulaAndSummaryEngine.isFieldConditionallyVisible(
                    condA,
                    on: doc,
                    collectionFields: colAFields,
                    context: ctx
                ) {
                    visibleCount += 1
                }
            }
        }
        #expect(visibleCount > 0)

        // 4. Formula evaluation across 600 docs
        var formulaSum = 0.0
        let tFormula = clock.measure {
            for doc in docsA {
                formulaSum += FormulaAndSummaryEngine.evaluateField(totalA, for: doc, in: ctx).numericValue ?? 0
            }
        }
        #expect(formulaSum > 0)

        // 5. Widget snapshot build (5 iterations)
        var snapshotCollections = 0
        let tWidget = clock.measure {
            for _ in 0..<5 {
                let snap = store.buildWidgetSnapshot()
                snapshotCollections = snap.collections.count
            }
        }
        #expect(snapshotCollections == 2)

        // 6. FieldValue numeric/currency equality & hashing (100,000 comparisons)
        let v1 = FieldValue.currency(Decimal(string: "42.50")!)
        let v2 = FieldValue.currency(Decimal(string: "42.50")!)
        let v3 = FieldValue.decimal(42.50)
        var eqHits = 0
        let tFieldEq = clock.measure {
            for _ in 0..<50_000 {
                if v1 == v2 { eqHits += 1 }
                if v1 == v3 { eqHits += 1 }
            }
        }
        #expect(eqHits == 100_000)

        // 7. Schwartzian formula sort throughput (600 docs by formula column)
        var sortedFirstID: UUID?
        let tSchwartzSort = clock.measure {
            for _ in 0..<10 {
                let sorted = store.sortedDocuments(docsA, by: totalA, ascending: false, context: ctx)
                sortedFirstID = sorted.first?.id
            }
        }
        #expect(sortedFirstID != nil)

        // 8. Database cold-reopen migration check latency (10 reopens of existing V14 DB)
        let dbURL = store.database.databaseURL
        let tDbOpen = clock.measure {
            for _ in 0..<10 {
                if let reopened = try? CurioDatabase(databaseURL: dbURL, vaultCipher: store.vaultKeyManager) {
                    reopened.close()
                }
            }
        }

        print(
            """
            [PERF BENCHMARK]
              50x upsertDocument(1k DB): \(tUpsert)
              200x documents(in:):       \(tDocsIn)
              600x condVisibility:       \(tCondVis)
              600x formulaEval:          \(tFormula)
              10x sortedDocuments(600):  \(tSchwartzSort)
              5x buildWidgetSnapshot:    \(tWidget)
              100k FieldValue.==:        \(tFieldEq)
              10x CurioDatabase.init:    \(tDbOpen)
            """
        )

        #expect(store.fullDatabaseReloadCount == reloadCountBeforeIncrementalUpserts)
    }

    @MainActor
    @Test("Phase 2 regressions: FieldValue cross-type equality/hashing, incremental store indexes, Schwartzian sort parity, and FTS5 rowid map")
    func phase2CorrectnessRegressions() throws {
        // 1. FieldValue cross-type .currency / .decimal equality and hash agreement
        let cur4250 = FieldValue.currency(Decimal(string: "42.50")!)
        let cur425 = FieldValue.currency(Decimal(string: "42.5")!)
        let dec425 = FieldValue.decimal(42.5)
        let decNegZero = FieldValue.decimal(-0.0)
        let curZero = FieldValue.currency(.zero)
        #expect(cur4250 == cur425)
        #expect(cur4250 == dec425)
        #expect(dec425 == cur4250)
        #expect(cur4250.hashValue == dec425.hashValue)
        #expect(decNegZero == curZero)
        #expect(decNegZero.hashValue == curZero.hashValue)
        #expect(FieldValue.decimal(.nan) == FieldValue.decimal(.nan))
        #expect(FieldValue.currency(.nan) == FieldValue.currency(.nan))
        #expect(FieldValue.currency(.nan) != FieldValue.decimal(.nan))

        // 2. Incremental per-collection & pinned indexes stay bit-for-bit synced across create, move, favorite toggle, and delete
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-phase2-reg-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let store = try CurioVaultSessionStore(storageRootURL: tempDir, secretStore: InMemorySecretStore())
        defer { store.close() }
        let col1 = CollectionSchema(name: "One", iconName: "folder", accentHex: "#007AFF")
        let col2 = CollectionSchema(name: "Two", iconName: "folder", accentHex: "#34C759")
        try store.database.upsertCollection(col1)
        try store.database.upsertCollection(col2)
        let f1 = FieldDefinition(collectionID: col1.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let num1 = FieldDefinition(collectionID: col1.id, name: "Score", kind: .decimal, sortOrder: 1)
        let f2 = FieldDefinition(collectionID: col2.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        try store.database.upsertField(f1)
        try store.database.upsertField(num1)
        try store.database.upsertField(f2)
        try store.reloadFromDatabase()

        var d1 = DocumentRecord(collectionID: col1.id, isFavorite: true, values: [f1.id: .text("Alpha Quartz"), num1.id: .decimal(10.5)])
        var d2 = DocumentRecord(collectionID: col1.id, isFavorite: false, values: [f1.id: .text("Beta Sapphire"), num1.id: .decimal(.nan)])
        var d3 = DocumentRecord(collectionID: col1.id, isFavorite: true, values: [f1.id: .text("Gamma Opal"), num1.id: .decimal(2.5)])
        d1 = try store.upsertDocument(d1, editedFieldIDs: [f1.id, num1.id], scheduleSync: false)
        d2 = try store.upsertDocument(d2, editedFieldIDs: [f1.id, num1.id], scheduleSync: false)
        d3 = try store.upsertDocument(d3, editedFieldIDs: [f1.id, num1.id], scheduleSync: false)

        #expect(store.documents(in: col1.id).count == 3)
        #expect(Set(store.orderedPinnedDocumentIDs) == Set([d1.id, d3.id]))

        // Schwartzian sort handles finite + NaN safely and matches ascending/descending numeric order
        let asc = store.sortedDocuments([d1, d2, d3], by: num1, ascending: true)
        let desc = store.sortedDocuments([d1, d2, d3], by: num1, ascending: false)
        #expect(asc.count == 3 && desc.count == 3)
        let finAsc = store.sortedDocuments([d1, d3], by: num1, ascending: true)
        #expect(finAsc.map(\.id) == [d3.id, d1.id])
        let finDesc = store.sortedDocuments([d1, d3], by: num1, ascending: false)
        #expect(finDesc.map(\.id) == [d1.id, d3.id])

        // Toggle favorite off on d1 & move d3 to col2
        d1.isFavorite = false
        _ = try store.upsertDocument(d1, editedFieldIDs: [], scheduleSync: false)
        #expect(store.orderedPinnedDocumentIDs == [d3.id])

        d3.collectionID = col2.id
        d3.values = [f2.id: .text("Gamma Moved Opal")]
        _ = try store.upsertDocument(d3, editedFieldIDs: [f2.id], scheduleSync: false)
        #expect(store.documents(in: col1.id).count == 2)
        #expect(store.documents(in: col2.id).map(\.id) == [d3.id])
        #expect(store.orderedPinnedDocumentIDs == [d3.id])

        // FTS5 rowid map updates & deletes cleanly including after compactAndWipeFreeSpace()
        #expect(try store.database.searchDocumentIDsFTS(query: "Alpha").contains(d1.id))
        #expect(try store.database.searchDocumentIDsFTS(query: "Moved").contains(d3.id))
        try store.database.compactAndWipeFreeSpace()
        #expect(try store.database.searchDocumentIDsFTS(query: "Alpha").contains(d1.id))
        try store.deleteDocuments(ids: [d1.id])
        #expect(store.documents(in: col1.id).map(\.id) == [d2.id])
        #expect(!(try store.database.searchDocumentIDsFTS(query: "Alpha").contains(d1.id)))
    }

    #if canImport(CoreGraphics)
    @Test("Phase 3: BarcodeEngine render NSCache hits, differentiates options, evicts on clear, and speeds up repeated renders")
    func phase3BarcodeRenderCacheBehavior() {
        BarcodeEngine.clearRenderCache()

        let payload = "CURIO-ITEM-00042-CACHE-TEST"
        let lowOpts = BarcodeGenerationOptions(qrCorrectionLevel: .low)
        let highOpts = BarcodeGenerationOptions(qrCorrectionLevel: .high)

        let first = BarcodeEngine.renderCGImage(
            payload: payload,
            symbology: .qr,
            options: lowOpts,
            targetPixelWidth: 360
        )
        let second = BarcodeEngine.renderCGImage(
            payload: payload,
            symbology: .qr,
            options: lowOpts,
            targetPixelWidth: 360
        )
        let differentOpts = BarcodeEngine.renderCGImage(
            payload: payload,
            symbology: .qr,
            options: highOpts,
            targetPixelWidth: 360
        )

        #expect(first != nil)
        #expect(second != nil)
        #expect(differentOpts != nil)
        if let first, let second, let differentOpts {
            #expect(ObjectIdentifier(first) == ObjectIdentifier(second))
            #expect(ObjectIdentifier(first) != ObjectIdentifier(differentOpts))
        }

        // Measure 50x warm renders vs 1x cold render
        let clock = ContinuousClock()
        BarcodeEngine.clearRenderCache()
        var coldImage: CGImage?
        let tCold = clock.measure {
            coldImage = BarcodeEngine.renderCGImage(
                payload: payload,
                symbology: .qr,
                options: lowOpts,
                targetPixelWidth: 480
            )
        }
        var warmHits = 0
        let tWarm50 = clock.measure {
            for _ in 0..<50 {
                if BarcodeEngine.renderCGImage(
                    payload: payload,
                    symbology: .qr,
                    options: lowOpts,
                    targetPixelWidth: 480
                ) != nil {
                    warmHits += 1
                }
            }
        }
        #expect(coldImage != nil)
        #expect(warmHits == 50)

        // Eviction forces a fresh CGImage allocation
        BarcodeEngine.clearRenderCache()
        let afterClear = BarcodeEngine.renderCGImage(
            payload: payload,
            symbology: .qr,
            options: lowOpts,
            targetPixelWidth: 480
        )
        #expect(afterClear != nil)
        if let coldImage, let afterClear {
            #expect(ObjectIdentifier(coldImage) != ObjectIdentifier(afterClear))
        }

        print("[PERF BENCHMARK] Barcode render 1x cold: \(tCold), 50x cached: \(tWarm50)")
    }
    #endif
    @Test("Phase 4: Incremental O(changed) delta SQLite sync, streaming media pages & hoisted formula regex/date formatters")
    @MainActor
    func phase4IncrementalDeltaSyncAndHotFormatters() throws {
        let hostDir = FileManager.default.temporaryDirectory.appendingPathComponent("curio_p4_host_\(UUID().uuidString)", isDirectory: true)
        let peerDir = FileManager.default.temporaryDirectory.appendingPathComponent("curio_p4_peer_\(UUID().uuidString)", isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: hostDir)
            try? FileManager.default.removeItem(at: peerDir)
        }

        let hostSecrets = InMemorySecretStore()
        let peerSecrets = InMemorySecretStore()
        let hostStore = try CurioVaultSessionStore(storageRootURL: hostDir, secretStore: hostSecrets)
        let peerStore = try CurioVaultSessionStore(storageRootURL: peerDir, secretStore: peerSecrets)
        defer {
            hostStore.close()
            peerStore.close()
        }

        // Pair host <-> peer via a shared cluster pairing session
        let (desc, _) = try hostStore.syncKeyring.createPairingSession()
        let req = try peerStore.syncKeyring.buildJoinRequest(from: desc)
        let approval = try hostStore.syncKeyring.approveJoinRequest(req, vaultKeyManager: hostStore.vaultKeyManager)
        try peerStore.syncKeyring.acceptEpochGrant(approval, from: desc, vaultKeyManager: peerStore.vaultKeyManager)

        // Create collection with title, text SKU, date text, formula regex + date format, and a link field
        let col = try hostStore.createBlankCollection(name: "Phase4 Inventory", scheduleSync: false)
        let titleF = try #require(hostStore.fields(for: col.id).first(where: { $0.isPrimaryTitle }))
        let skuF = FieldDefinition(collectionID: col.id, name: "SKU", kind: .text, sortOrder: 1)
        let dateStrF = FieldDefinition(collectionID: col.id, name: "DateText", kind: .text, sortOrder: 2)
        var linkConfig = FieldConfiguration()
        linkConfig.targetCollectionID = col.id
        let linkF = FieldDefinition(collectionID: col.id, name: "Related", kind: .documentReference, sortOrder: 3, configuration: linkConfig)
        let rxExtractF = FieldDefinition(
            collectionID: col.id,
            name: "Code",
            kind: .formula,
            sortOrder: 4,
            configuration: FieldConfiguration(formulaExpression: "REGEX_EXTRACT([SKU], \"SKU-([0-9]+)\")")
        )
        let fmtDateF = FieldDefinition(
            collectionID: col.id,
            name: "ISODay",
            kind: .formula,
            sortOrder: 5,
            configuration: FieldConfiguration(formulaExpression: "FORMAT_DATE([DateText], \"iso\")")
        )
        for f in [skuF, dateStrF, linkF, rxExtractF, fmtDateF] {
            try hostStore.saveField(f, scheduleSync: false)
        }

        // Populate 600 documents (with links on the last doc to verify link parity in fetchDocuments(ids:))
        var createdDocs: [DocumentRecord] = []
        createdDocs.reserveCapacity(600)
        for i in 0..<600 {
            var vals: [UUID: FieldValue] = [
                titleF.id: .text("Item \(i)"),
                skuF.id: .text("SKU-\(1000 + i)-ALPHA"),
                dateStrF.id: .text("2026-04-\(String(format: "%02d", (i % 28) + 1))")
            ]
            if i == 599, let firstDoc = createdDocs.first {
                vals[linkF.id] = .documentRef(firstDoc.id)
            }
            let doc = DocumentRecord(collectionID: col.id, values: vals)
            try hostStore.upsertDocument(doc, editedFieldIDs: Set(vals.keys), scheduleSync: false)
            createdDocs.append(doc)
        }

        // 1. Verify fetchDocuments(ids:) matches fetchAllDocuments() exactly (including cross-doc links)
        let targetIDs = [createdDocs[0].id, createdDocs[599].id]
        let (allDocs, _) = try hostStore.database.fetchAllDocuments()
        let allByID = Dictionary(uniqueKeysWithValues: allDocs.map { ($0.id, $0) })
        let subsetDocs = try hostStore.database.fetchDocuments(ids: targetIDs)
        #expect(subsetDocs.count == 2)
        for d in subsetDocs {
            #expect(allByID[d.id]?.values == d.values)
        }
        #expect(subsetDocs.first(where: { $0.id == createdDocs[599].id })?.values[linkF.id] == .documentRef(createdDocs[0].id))

        // 2. Complete initial sync to peer (exercising batched fetchAllFieldHLCMaps & streaming descriptor planner)
        let transportID = "lan:\(peerStore.syncKeyring.localDeviceDescriptor.deviceID.uuidString)"
        while let env = try hostStore.syncCoordinator.produceOutboundEnvelopeIfNeeded(
            transportID: transportID,
            deferCursorCommit: true
        ) {
            _ = try peerStore.syncCoordinator.applyInboundEnvelope(env)
            try hostStore.syncCoordinator.confirmOutboundDelivery(forTransport: transportID)
        }
        try peerStore.reloadFromDatabase()
        #expect(peerStore.documents(in: col.id).count == 600)

        // 3. Benchmark 10x incremental 1-document delta syncs on the 600-doc database (O(changed) path!)
        let clock = ContinuousClock()
        var targetDoc = createdDocs[42]
        let tDelta10 = clock.measure {
            for round in 0..<10 {
                targetDoc.values[titleF.id] = .text("Updated Item 42 r\(round)")
                targetDoc.updatedAt = Date()
                _ = try? hostStore.upsertDocument(targetDoc, editedFieldIDs: [titleF.id], scheduleSync: false)
                if let deltaEnv = try? hostStore.syncCoordinator.produceOutboundEnvelopeIfNeeded(
                    transportID: transportID,
                    deferCursorCommit: true
                ) {
                    _ = try? peerStore.syncCoordinator.applyInboundEnvelope(deltaEnv)
                    try? hostStore.syncCoordinator.confirmOutboundDelivery(forTransport: transportID)
                }
            }
        }
        try peerStore.reloadFromDatabase()
        #expect(peerStore.documentsByID[targetDoc.id]?.values[titleF.id] == FieldValue.text("Updated Item 42 r9"))

        // 4. Verify & benchmark hoisted regex + date formatters in FormulaAndSummaryEngine across all 600 docs
        let ctx = hostStore.formulaContext
        var extractedMatches = 0
        var formattedDates = 0
        let tFormula600 = clock.measure {
            for doc in createdDocs {
                if case .text(let code) = FormulaAndSummaryEngine.evaluateField(rxExtractF, for: doc, in: ctx), !code.isEmpty {
                    extractedMatches += 1
                }
                if case .text(let iso) = FormulaAndSummaryEngine.evaluateField(fmtDateF, for: doc, in: ctx), iso.hasPrefix("2026-04-") {
                    formattedDates += 1
                }
            }
        }
        #expect(extractedMatches == 600)
        #expect(formattedDates == 600)
        print("[PERF BENCHMARK] Phase 4: 10x 1-doc delta sync(600 DB): \(tDelta10), 600x regex+date formula: \(tFormula600)")
    }
}
