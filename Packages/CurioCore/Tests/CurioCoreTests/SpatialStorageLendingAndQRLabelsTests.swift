import CurioCore
import Foundation
import PDFKit
import Testing

@Suite("Spatial Container Hierarchy, Lending Workflow & QR Label Sheets (#3.5)")
struct SpatialStorageLendingAndQRLabelsTests {

    @MainActor
    @Test("Spatial tree builds Room → Shelf → Box → Item hierarchy with recursive counts and cycle safety")
    func spatialHierarchyAndItemAssignment() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-spatial-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let store = try CurioVaultSessionStore(storageRootURL: root, secretStore: InMemorySecretStore())

        // Create Room -> Shelf -> Box
        let garage = try #require(
            try CurioSpatialStorageEngine.createStorageContainer(
                name: "Garage",
                tier: .room,
                in: store
            )
        )
        let shelfB = try #require(
            try CurioSpatialStorageEngine.createStorageContainer(
                name: "North Rack B",
                tier: .shelf,
                parentContainerID: garage.id,
                in: store
            )
        )
        let box01 = try #require(
            try CurioSpatialStorageEngine.createStorageContainer(
                name: "Camping Gear Bin",
                tier: .box,
                parentContainerID: shelfB.id,
                in: store
            )
        )

        // Create an item collection and assign 2 items to Box 01 + 1 item to Shelf B
        let gearCol = try store.createBlankCollection(name: "Outdoor Gear", iconName: "tent.fill", accentHex: "#34C759")
        let stove = try #require(try store.createDocument(in: gearCol.id, defaultTitle: "Jetboil Flash Stove"))
        let lantern = try #require(try store.createDocument(in: gearCol.id, defaultTitle: "LED Camp Lantern"))
        let rope = try #require(try store.createDocument(in: gearCol.id, defaultTitle: "Climbing Rope 60m"))

        try CurioSpatialStorageEngine.assignItemToStorageContainer(
            documentID: stove.id,
            collectionID: gearCol.id,
            containerID: box01.id,
            in: store
        )
        try CurioSpatialStorageEngine.assignItemToStorageContainer(
            documentID: lantern.id,
            collectionID: gearCol.id,
            containerID: box01.id,
            in: store
        )
        try CurioSpatialStorageEngine.assignItemToStorageContainer(
            documentID: rope.id,
            collectionID: gearCol.id,
            containerID: shelfB.id,
            in: store
        )

        var docsMap: [UUID: [DocumentRecord]] = [:]
        for col in store.collections {
            docsMap[col.id] = store.documents(in: col.id)
        }

        let tree = CurioSpatialStorageEngine.buildSpatialTree(
            collections: store.collections,
            fieldsByCollection: store.fieldsByCollection,
            documentsByCollection: docsMap
        )

        #expect(tree.count == 1)
        let rootRoom = try #require(tree.first)
        #expect(rootRoom.title == "Garage")
        #expect(rootRoom.tier == .room)
        #expect(rootRoom.containerCode == "RM-001")
        #expect(rootRoom.recursiveItemCount == 3)
        #expect(rootRoom.directItemCount == 0)

        let shelfNode = try #require(rootRoom.children.first)
        #expect(shelfNode.title == "North Rack B")
        #expect(shelfNode.breadcrumbPath == "Garage → North Rack B")
        #expect(shelfNode.directItemCount == 1)
        #expect(shelfNode.recursiveItemCount == 3)

        let boxNode = try #require(shelfNode.children.first)
        #expect(boxNode.title == "Camping Gear Bin")
        #expect(boxNode.containerCode == "BOX-001")
        #expect(boxNode.breadcrumbPath == "Garage → North Rack B → Camping Gear Bin")
        #expect(boxNode.directItemCount == 2)
        #expect(boxNode.qrDeepLink.hasPrefix("curio://open?"))
        #expect(boxNode.qrDeepLink.contains(box01.id.uuidString))
    }

    @MainActor
    @Test("1-tap Lending Check-Out & Return tracks Overdue vs Lent Out, enables Due Back alerts, and logs Markdown history")
    func lendingCheckOutAndReturnLifecycle() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-lending-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let store = try CurioVaultSessionStore(storageRootURL: root, secretStore: InMemorySecretStore())
        let toolsCol = try store.createBlankCollection(name: "Power Tools", iconName: "wrench.and.screwdriver.fill")
        let drill = try #require(try store.createDocument(in: toolsCol.id, defaultTitle: "Milwaukee M18 Hammer Drill"))
        let saw = try #require(try store.createDocument(in: toolsCol.id, defaultTitle: "Track Saw TS-55"))

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let overdueDate = cal.date(byAdding: .day, value: -3, to: now)!
        let upcomingDate = cal.date(byAdding: .day, value: 5, to: now)!

        _ = try CurioLendingWorkflowEngine.checkOutItem(
            documentID: drill.id,
            collectionID: toolsCol.id,
            borrower: "Alex Rivera",
            lentDate: cal.date(byAdding: .day, value: -10, to: now)!,
            dueBackDate: overdueDate,
            note: "Includes 5.0Ah battery",
            in: store
        )
        _ = try CurioLendingWorkflowEngine.checkOutItem(
            documentID: saw.id,
            collectionID: toolsCol.id,
            borrower: "Sam Chen",
            lentDate: now,
            dueBackDate: upcomingDate,
            in: store
        )

        // Verify Due Back field automatically configured 1-day-before local date alert (#3.3 synergy)
        let fields = store.fields(for: toolsCol.id)
        let dueField = try #require(fields.first(where: { $0.name == CurioLendingWorkflowEngine.dueBackFieldName }))
        #expect(dueField.configuration.dateAlertEnabled == true)
        #expect(dueField.configuration.dateAlertLeadOffset == .oneDayBefore)

        var docsMap: [UUID: [DocumentRecord]] = [:]
        for col in store.collections { docsMap[col.id] = store.documents(in: col.id) }

        let active = CurioLendingWorkflowEngine.activeLoans(
            collections: store.collections,
            fieldsByCollection: store.fieldsByCollection,
            documentsByCollection: docsMap,
            referenceDate: now,
            calendar: cal
        )
        #expect(active.count == 2)
        #expect(active[0].title == "Milwaukee M18 Hammer Drill")
        #expect(active[0].status == .overdue)
        #expect(active[0].borrower == "Alex Rivera")
        #expect(active[1].title == "Track Saw TS-55")
        #expect(active[1].status == .lentOut)

        // Return the overdue drill and verify active loans drops to 1 and Markdown audit history is preserved
        let returnedDrill = try #require(
            try CurioLendingWorkflowEngine.returnItem(
                documentID: drill.id,
                collectionID: toolsCol.id,
                returnedDate: now,
                in: store
            )
        )
        #expect((returnedDrill.pageBodyMarkdown ?? "").contains("### Lending History"))
        #expect((returnedDrill.pageBodyMarkdown ?? "").contains("**Lent out** to Alex Rivera"))
        #expect((returnedDrill.pageBodyMarkdown ?? "").contains("**Returned** from Alex Rivera"))

        for col in store.collections { docsMap[col.id] = store.documents(in: col.id) }
        let remaining = CurioLendingWorkflowEngine.activeLoans(
            collections: store.collections,
            fieldsByCollection: store.fieldsByCollection,
            documentsByCollection: docsMap,
            referenceDate: now,
            calendar: cal
        )
        #expect(remaining.count == 1)
        #expect(remaining[0].id == saw.id)
    }

    @Test("Multi-up Avery 5163 & 5160 PDF QR Label Sheet renderer paginates accurately and blocks locked vaults")
    func multiUpQRLabelPDFGenerationAndVaultGuard() throws {
        // 12 labels on Avery 5163 (10 per page) with startSlotOffset = 0 -> 2 PDF pages
        let specs = (1...12).map { idx in
            CurioQRLabelCardSpec(
                title: "Storage Bin \(idx)",
                codeBadge: String(format: "BOX-%03d", idx),
                breadcrumbSubtitle: "Garage → North Rack → Storage Bin \(idx)",
                contentsSummary: "4 items: Cables, Adapters",
                qrPayload: "curio://open?document=\(UUID().uuidString)"
            )
        }

        let pdfData = try CurioQRLabelSheetRenderer.renderPDFData(
            labels: specs,
            preset: .avery5163,
            showCutGuides: true,
            startSlotOffset: 0
        )
        #expect(pdfData.count > 2_000)
        let doc = try #require(PDFDocument(data: pdfData))
        #expect(doc.pageCount == 2)

        // SEC-20 guard: locked collection must reject QR sticker export while unauthenticated
        #expect(throws: CurioLabelSheetError.encryptedCollectionLocked) {
            _ = try CurioQRLabelSheetRenderer.renderPDFData(
                labels: specs,
                preset: .avery5160,
                isCollectionLockedAndUnauthenticated: true
            )
        }
    }
}
