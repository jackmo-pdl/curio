import Foundation
import PDFKit
import Testing
@testable import CurioCore

@Suite("Category-Winner End-to-End Integration, Scale & UX Guides Stress Suite")
struct CategoryWinnerEndToEndStressTests {

    @MainActor
    @Test("Onboarding Getting Started guides, 8 walkthrough steps & 8 FAQs reflect complete v2.9.2 feature set")
    func onboardingGuidesAndHelpFAQsStayCurrentAndConsistent() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-e2e-guides-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let store = try CurioVaultSessionStore(storageRootURL: root, secretStore: InMemorySecretStore())
        defer { store.close() }

        let seededCount = try store.installPreSavedTutorialGuides(forceOverwrite: true)
        #expect(seededCount >= 5)

        let gsID = CurioTutorialGuideSpec.guidesCollectionID
        let docs = store.documents(in: gsID)
        #expect(docs.count == 5)
        #expect(docs.filter { $0.isFavorite }.count == 1)

        let fields = store.fields(for: gsID)
        let allGuideText = docs.map { doc in
            fields.compactMap { field in
                if case .text(let s) = doc.values[field.id] { return s }
                return nil
            }.joined(separator: " ")
        }.joined(separator: "\n")

        // Verify Getting Started teaches every category-defining differentiator clearly
        #expect(allGuideText.contains("27"))
        #expect(allGuideText.contains("File / PDF"))
        #expect(allGuideText.contains("Calendar"))
        #expect(allGuideText.contains("[[card:"))
        #expect(allGuideText.contains("[[view:"))
        #expect(allGuideText.contains("Avery"))
        #expect(allGuideText.contains("Local MCP"))

        // Verify Help FAQs have zero stale QR-only or default-Offline claims
        let faqs = CurioHelpFAQItem.allItems
        #expect(faqs.count >= 8)
        let combinedFAQText = faqs.map { "\($0.question) \($0.answer)" }.joined(separator: "\n")
        #expect(!combinedFAQText.contains("Offline Mode is ON by default"))
        #expect(combinedFAQText.contains("same Apple Account"))
        #expect(combinedFAQText.contains("127.0.0.1"))
        #expect(combinedFAQText.contains("100% on-device"))

        #expect(CurioTutorialStep.allSteps.count == 8)
    }

    @MainActor
    @Test("End-to-end 600-item AI Schema + Formula + Receipt Scan + Page Checklists + 245-Node Spatial Tree + Avery PDF + Local MCP Stress")
    func fullWorkspace600Items245SpatialBinsAndMCPSecurityStress() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-e2e-stress-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let secretStore = InMemorySecretStore()
        let store = try CurioVaultSessionStore(storageRootURL: root, secretStore: secretStore)
        defer { store.close() }

        // 1. On-Device AI Schema Generation -> Materialize Collection
        let blueprint = CurioSchemaIntelligenceGenerator.generateDeterministicSchema(
            fromPrompt: "Home appliances and studio gear with purchase price, purchase date, warranty expires, serial barcode, and room"
        )
        let gearCol = try CurioSchemaIntelligenceGenerator.materializeCollection(from: blueprint, in: store)
        var gearFields = store.fields(for: gearCol.id)
        let titleField = try #require(gearFields.first(where: { $0.isPrimaryTitle }))
        let priceField = try #require(gearFields.first(where: { $0.kind == .currency }))
        let expiryField = try #require(gearFields.first(where: { $0.name == "Warranty Expires" && $0.kind == .date }))
        #expect(expiryField.configuration.dateAlertEnabled == true)

        // Add File/PDF (.attachment), Secret (.secret), and AI-synthesized Formula (.formula) fields
        let manualField = FieldDefinition(
            collectionID: gearCol.id,
            name: "Manual & Receipt PDF",
            kind: .attachment,
            sortOrder: gearFields.count
        )
        try store.saveField(manualField, scheduleSync: false)

        let secretPinField = FieldDefinition(
            collectionID: gearCol.id,
            name: "Vault Service PIN",
            kind: .secret,
            sortOrder: gearFields.count + 1
        )
        try store.saveField(secretPinField, scheduleSync: false)

        gearFields = store.fields(for: gearCol.id)
        let taxFormulaSuggestion = CurioFormulaIntelligenceAssistant.generateDeterministicFormula(
            prompt: "\(priceField.name) with 8.25% sales tax",
            fields: gearFields
        )
        #expect(CurioFormulaIntelligenceAssistant.isValidFormulaSyntax(taxFormulaSuggestion.expression, fields: gearFields))

        var formulaConfig = FieldConfiguration()
        formulaConfig.formulaExpression = taxFormulaSuggestion.expression
        let totalWithTaxField = FieldDefinition(
            collectionID: gearCol.id,
            name: "Total With Tax",
            kind: .formula,
            sortOrder: gearFields.count + 2,
            configuration: formulaConfig
        )
        try store.saveField(totalWithTaxField, scheduleSync: false)
        gearFields = store.fields(for: gearCol.id)

        // 2. Verify Receipt OCR Extraction auto-fills schema fields & NEVER touches .secret fields
        let receiptSample = """
        B&H PHOTO VIDEO
        Purchase Date: 2026-04-18
        Sony FX3 Cinema Camera
        Subtotal $3898.00
        Total $3898.00
        Serial Number: SN-884920194821
        """
        let eligibleFields = gearFields.filter { $0.kind != .secret }
        let extractedCandidates = CurioReceiptAndShelfExtractor.extractDeterministicCandidates(
            from: receiptSample,
            fields: eligibleFields
        )
        #expect(!extractedCandidates.isEmpty)
        #expect(!extractedCandidates.contains(where: { $0.fieldID == secretPinField.id }))

        // 3. Populate 600 rich items with Page Body Markdown checklists, staggered Warranty dates & secrets
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        
        var createdItemIDs: [UUID] = []
        createdItemIDs.reserveCapacity(600)

        for idx in 0..<600 {
            let docID = UUID()
            let dayOffset = (idx % 60) - 10 // spans -10d overdue through +49d future
            let warrantyDate = cal.date(byAdding: .day, value: dayOffset, to: now)!
            let initialBody = """
            ## Maintenance Checklist #\(idx)
            - [ ] Clean optical sensor \(idx)
            - [x] Register serial warranty
            UniqueToken_\(idx == 42 ? "QUANTUM_CALIBRATED_LENS" : "STD")
            """
            let toggledBody = CurioNoteMarkdownEngine.toggleChecklistLine(in: initialBody, lineIndex: 1)
            let secretEnv = try store.cipher.encrypt(
                plaintext: "TOP-SECRET-PIN-\(idx)",
                collectionID: gearCol.id,
                fieldID: secretPinField.id,
                docID: docID
            )

            var doc = DocumentRecord(
                id: docID,
                collectionID: gearCol.id,
                pageBodyMarkdown: toggledBody,
                values: [
                    titleField.id: .text("Studio Unit #\(idx)"),
                    priceField.id: .currency(Decimal(100 + idx)),
                    expiryField.id: .date(warrantyDate),
                    secretPinField.id: .secret(secretEnv)
                ]
            )
            if idx == 0 {
                for cand in extractedCandidates where cand.fieldID != titleField.id {
                    doc.values[cand.fieldID] = cand.value
                }
            }
            _ = try store.upsertDocument(doc, scheduleSync: false)
            createdItemIDs.append(doc.id)
        }

        let allGearDocs = store.documents(in: gearCol.id)
        #expect(allGearDocs.count == 600)

        // Verify Page Body checklist toggle persisted & is searchable in SQLite FTS5 quickly
        let searchStart = ContinuousClock.now
        let ftsHits = try store.database.searchDocumentIDsFTS(query: "QUANTUM", collectionID: gearCol.id)
        let searchElapsed = searchStart.duration(to: ContinuousClock.now)
        #expect(ftsHits.count == 1)
        #expect(searchElapsed < .milliseconds(250))

        // Verify Date Intelligence resolves all 600 warranty events cleanly
        let calendarEvents = CurioDateIntelligenceEngine.resolveEvents(
            documents: allGearDocs,
            collection: gearCol,
            fields: store.fields(for: gearCol.id),
            referenceDate: now,
            calendar: cal
        )
        #expect(calendarEvents.count == 600)
        #expect(calendarEvents.contains(where: { $0.urgency == .overdue }))
        #expect(calendarEvents.contains(where: { $0.urgency == .today }))
        #expect(calendarEvents.contains(where: { $0.urgency == .upcomingSoon }))

        // 4. Build 245-Node Spatial Storage Tree (5 Rooms × 8 Shelves × 5 Boxes = 5 + 40 + 200 = 245 containers)
        var boxIDs: [UUID] = []
        boxIDs.reserveCapacity(200)

        for r in 1...5 {
            let room = try #require(
                try CurioSpatialStorageEngine.createStorageContainer(
                    name: "Studio Room \(r)",
                    tier: .room,
                    in: store
                )
            )
            for s in 1...8 {
                let shelf = try #require(
                    try CurioSpatialStorageEngine.createStorageContainer(
                        name: "Rack \(r)-\(s)",
                        tier: .shelf,
                        parentContainerID: room.id,
                        in: store
                    )
                )
                for b in 1...5 {
                    let box = try #require(
                        try CurioSpatialStorageEngine.createStorageContainer(
                            name: "Pelican Case \(r)-\(s)-\(b)",
                            tier: .box,
                            parentContainerID: shelf.id,
                            in: store
                        )
                    )
                    boxIDs.append(box.id)
                }
            }
        }
        #expect(boxIDs.count == 200)

        // Assign 200 items across the 200 boxes
        for i in 0..<200 {
            try CurioSpatialStorageEngine.assignItemToStorageContainer(
                documentID: createdItemIDs[i],
                collectionID: gearCol.id,
                containerID: boxIDs[i],
                in: store
            )
        }

        // Check out 12 items via Lending Desk (6 overdue, 6 upcoming) and return 4
        for i in 0..<12 {
            let dueOffset = i < 6 ? -4 : 6
            _ = try CurioLendingWorkflowEngine.checkOutItem(
                documentID: createdItemIDs[i],
                collectionID: gearCol.id,
                borrower: "Borrower \(i)",
                lentDate: cal.date(byAdding: .day, value: -10, to: now)!,
                dueBackDate: cal.date(byAdding: .day, value: dueOffset, to: now)!,
                note: "Location shoot \(i)",
                in: store
            )
        }
        for i in 0..<4 {
            _ = try CurioLendingWorkflowEngine.returnItem(
                documentID: createdItemIDs[i],
                collectionID: gearCol.id,
                returnedDate: now,
                in: store
            )
        }

        var docsByCol: [UUID: [DocumentRecord]] = [:]
        for col in store.collections {
            docsByCol[col.id] = store.documents(in: col.id)
        }

        let spatialTree = CurioSpatialStorageEngine.buildSpatialTree(
            collections: store.collections,
            fieldsByCollection: store.fieldsByCollection,
            documentsByCollection: docsByCol
        )
        #expect(spatialTree.count == 5)
        let totalAssignedAcrossRooms = spatialTree.reduce(0) { $0 + $1.recursiveItemCount }
        #expect(totalAssignedAcrossRooms == 200)

        let flatNodes = CurioSpatialStorageEngine.flattenTree(spatialTree)
        #expect(flatNodes.count == 245)

        let activeLoans = CurioLendingWorkflowEngine.activeLoans(
            collections: store.collections,
            fieldsByCollection: store.fieldsByCollection,
            documentsByCollection: docsByCol,
            referenceDate: now,
            calendar: cal
        )
        #expect(activeLoans.count == 8)
        #expect(activeLoans.filter { $0.status == .overdue }.count == 2)
        #expect(activeLoans.filter { $0.status == .lentOut }.count == 6)

        // Render all 245 QR box labels onto multi-page Avery 5160 (30-up -> ceil(245 / 30) = 9 pages)
        let labelSpecs = flatNodes.map(CurioQRLabelCardSpec.fromSpatialNode)
        let pdfData = try CurioQRLabelSheetRenderer.renderPDFData(
            labels: labelSpecs,
            preset: .avery5160,
            showCutGuides: true,
            startSlotOffset: 0
        )
        let renderedPDF = try #require(PDFDocument(data: pdfData))
        #expect(renderedPDF.pageCount == 9)

        // 5. Local MCP JSON-RPC 2.0 Verification (Queries 600-item collection while strictly redacting .secret PINs!)
        let hiddenVault = try store.createBlankCollection(
            name: "Classified Vault",
            shortcutsPolicy: .disabled,
            scheduleSync: false
        )

        let mcpSecurity = CurioLocalMCPSecurityContext(
            isServerEnabled: true,
            allowWriteOperations: false,
            isAppLocked: false
        )
        let queryResponse = try #require(
            CurioLocalMCPRouter.handleSingleMessage(
                [
                    "jsonrpc": "2.0",
                    "id": 99,
                    "method": "tools/call",
                    "params": [
                        "name": "curio_query_items",
                        "arguments": [
                            "collection_id": gearCol.id.uuidString,
                            "query": "QUANTUM_CALIBRATED_LENS",
                            "limit": 10
                        ] as [String: Any]
                    ] as [String: Any]
                ],
                in: store,
                security: mcpSecurity
            )
        )
        let resultDict = try #require(queryResponse["result"] as? [String: Any])
        let contentArr = try #require(resultDict["content"] as? [[String: Any]])
        let mcpPayloadText = try #require(contentArr.first?["text"] as? String)

        #expect(mcpPayloadText.contains("Studio Unit #42"))
        // Secret values & field names MUST NEVER leak over Local MCP (SEC-20)
        #expect(!mcpPayloadText.contains("TOP-SECRET-PIN"))
        #expect(!mcpPayloadText.contains("Vault Service PIN"))
        #expect(!mcpPayloadText.contains(hiddenVault.name))
    }
}
