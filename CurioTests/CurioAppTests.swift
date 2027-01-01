import AppKit
import CoreImage
import CurioCore
import Foundation
import SwiftUI
import Testing
@testable import Curio

@Suite("Curio App WorkspaceStore & Collections Database Workflow Tests")
@MainActor
struct CurioAppTests {

    @Test("WorkspaceStore seeds linked starter workspace, navigates cross-doc references, and enforces Free 100-doc cap")
    func workspaceLifecycleAndTierCap() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-app-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let memSecrets = InMemorySecretStore()
        let proStore = CurioProStore(secretStore: memSecrets)
        // Both Direct .dmg and Mac App Store builds start on the Free Tier (100 docs/collection)
        #expect(proStore.isProUnlocked == false)

        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: memSecrets,
            proStore: proStore
        )
        defer { store.coreStore.close() }

        #expect(store.userCollections.count == 5)
        #expect(store.collections.count == 6)
        let placesCol = try #require(store.collections.first { $0.name == "Places to Try" })
        let wishlistCol = try #require(store.collections.first { $0.name == "Wishlist & Gift Ideas" })
        let peopleCol = try #require(store.collections.first { $0.name == "People & Occasions" })
        #expect(store.inlineGalleryCollectionIDs.contains(wishlistCol.id))

        // Verify Summary Bar is OFF by default and customizable
        #expect(placesCol.showSummaryRibbon == false)

        store.selectCollection(placesCol.id)
        #expect(store.visibleDocuments.count == 4)
        // By default when opening a collection, no document is forced open and the right detail column stays closed
        #expect(store.selectedDocumentIDs.isEmpty == true)
        #expect(store.isInspectorVisible == false)

        // Verify Pinned page navigation + Back button returns to previous collection page
        let firstPin = try #require(store.allPinnedDocuments.first { $0.collectionID == placesCol.id })
        store.openPinnedPage(selectingDocumentID: firstPin.id)
        #expect(store.showingFavoritesOnly == true)
        #expect(store.primarySelectedDocument?.id == firstPin.id)
        #expect(store.isInspectorVisible == true)

        // If a document belonging to a collection is ALREADY open, opening that collection keeps it open!
        store.selectCollection(firstPin.collectionID)
        #expect(store.primarySelectedDocument?.id == firstPin.id)
        #expect(store.isInspectorVisible == true)

        // Closing the active document clears selection and closes the right detail column
        store.closeActiveDocument()
        #expect(store.selectedDocumentIDs.isEmpty == true)
        #expect(store.isInspectorVisible == false)

        store.openPinnedPage(selectingDocumentID: firstPin.id)
        store.navigateBack()
        #expect(store.showingFavoritesOnly == false)
        #expect(store.selectedCollectionID == placesCol.id)

        // Cross-document navigation + Back history
        let personDoc = try #require(store.orderedDocumentIDs.compactMap { store.documentsByID[$0] }.first { $0.collectionID == peopleCol.id })
        store.navigateToDocument(id: personDoc.id)
        #expect(store.selectedCollectionID == peopleCol.id)
        #expect(!store.navigationHistory.isEmpty)

        store.navigateBack()
        #expect(store.selectedCollectionID == placesCol.id)

        // Deep link curio://document?id=...
        let targetShortID = personDoc.shortID
        let deepURL = try #require(URL(string: "curio://document?id=\(targetShortID)"))
        store.handleIncomingURL(deepURL)
        #expect(store.primarySelectedDocument?.id == personDoc.id)

        // Verify Free Tier 100-doc cap vs Pro Lifetime unlock
        proStore.testingOverrideUnlocked = false
        #expect(proStore.canInsertDocuments(currentCountInCollection: 99, adding: 1) == true)
        #expect(proStore.canInsertDocuments(currentCountInCollection: 100, adding: 1) == false)

        // Enable Pro override and verify unlimited documents
        proStore.testingOverrideUnlocked = true
        #expect(proStore.canInsertDocuments(currentCountInCollection: 500, adding: 1) == true)
    }

    @Test("Collections Database workflow: Subscriptions template, grouped dividers, Summary pin-to-bottom, Edit Document, Duplicate & New Short ID")
    func collectionsDatabaseWorkflowParity() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-workflow-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore()
        )

        // Create Subscriptions collection from template
        let subCol = try #require(store.createCollectionFromTemplate(BuiltInTemplates.subscriptionsTemplate))
        #expect(store.selectedCollectionID == subCol.id)

        // Verify grouped field cards split into 3 clean cards: [Service, Icon], [Amount, Duration], [Weekly, Monthly, Yearly]
        let cardGroups = store.groupedFieldCards(for: subCol.id)
        #expect(cardGroups.count == 3)

        // Add "Netflix" ($10 / Month) via DocumentEditorSession (mirrors EditDocumentSheet Save)
        store.beginNewDocumentSheet(in: subCol.id)
        var session = try #require(store.documentEditorSession)
        let subFields = store.fieldsByCollection[subCol.id] ?? []
        let serviceField = try #require(subFields.first { $0.name == "Service" })
        let amountField = try #require(subFields.first { $0.name == "Amount" })
        let durationField = try #require(subFields.first { $0.name == "Duration" })
        let yearlyField = try #require(subFields.first { $0.name == "Yearly expense" })

        session.draftDocument.values[serviceField.id] = .text("Netflix")
        session.draftDocument.values[amountField.id] = .decimal(10.0)
        session.draftDocument.values[durationField.id] = .select("Month")
        store.commitDocumentEditorSession(session)

        let netflix = try #require(store.primarySelectedDocument)
        #expect(netflix.primaryTitle(fields: subFields) == "Netflix")
        #expect(store.displayString(for: yearlyField, on: netflix).contains("120"))

        // Verify Summary entry evaluates Monthly expense ($10.00) & Pin to bottom persists
        let summaryEntry = try #require(subCol.summaryEntries.first)
        #expect(store.evaluateSummaryEntry(summaryEntry, in: subCol).contains("10"))

        var pinnedBottomCol = subCol
        pinnedBottomCol.summaryPinnedToBottom = true
        store.updateCollection(pinnedBottomCol)
        #expect(store.activeCollection?.summaryPinnedToBottom == true)

        // Verify New Short ID regeneration persists cleanly
        let oldShortID = netflix.shortID
        store.regenerateShortID(docID: netflix.id)
        let updatedShortID = try #require(store.documentsByID[netflix.id]?.shortID)
        #expect(updatedShortID.count == 6)
        #expect(updatedShortID != oldShortID)

        // Verify Duplicate Document clones values cleanly
        let duplicated = try #require(store.duplicateDocument(docID: netflix.id))
        #expect(duplicated.id != netflix.id)
        #expect(store.visibleDocuments.count == 2)

        // Verify Shared Lists CRUD
        let sharedList = PicklistDefinition(
            name: "Billing Cycle",
            options: [PicklistOption(name: "Monthly", colorHex: "#007AFF")]
        )
        store.savePicklist(sharedList)
        #expect(store.picklists.count == 1)
        store.deletePicklist(sharedList.id)
        #expect(store.picklists.isEmpty)
    }

    @Test("Liquid Glass concentric geometry & Swift Charts data aggregation across formulas and categories")
    func liquidGlassAndChartsBuilder() throws {
        #expect(CurioConcentricMetrics.innerRadius(outer: 14, padding: 4, minimum: 6) == 10)
        #expect(CurioConcentricMetrics.innerRadius(outer: 13, padding: 11, minimum: 8) == 8)
        #expect(ViewLayoutMode.allCases.contains(.charts))
        #expect(ViewLayoutMode.charts.displayName == "Charts")

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-charts-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore()
        )
        let subCol = try #require(store.createCollectionFromTemplate(BuiltInTemplates.subscriptionsTemplate))
        let subFields = store.fieldsByCollection[subCol.id] ?? []
        let serviceField = try #require(subFields.first { $0.name == "Service" })
        let amountField = try #require(subFields.first { $0.name == "Amount" })
        let durationField = try #require(subFields.first { $0.name == "Duration" })
        let monthlyField = try #require(subFields.first { $0.name == "Monthly expense" })

        for (title, amt, dur) in [("Netflix", 10.0, "Month"), ("iCloud+", 2.99, "Month"), ("Domain", 24.0, "Year")] {
            store.beginNewDocumentSheet(in: subCol.id)
            var s = try #require(store.documentEditorSession)
            s.draftDocument.values[serviceField.id] = .text(title)
            s.draftDocument.values[amountField.id] = .decimal(amt)
            s.draftDocument.values[durationField.id] = .select(dur)
            store.commitDocumentEditorSession(s)
        }

        let docs = store.visibleDocuments
        #expect(CollectionChartBuilder.hasChartableData(fields: subFields, documents: docs) == true)

        let series = CollectionChartBuilder.buildMetricSeries(
            field: monthlyField,
            allFields: subFields,
            documents: docs,
            context: store.formulaContext
        )
        #expect(series.bars.count == 3)
        #expect(abs(series.total - 14.99) < 0.02)
        #expect(series.bars.first?.label == "Netflix")

        let catBuckets = CollectionChartBuilder.buildCategoryBuckets(
            field: durationField,
            options: store.resolvedOptions(for: durationField),
            documents: docs
        )
        #expect(catBuckets.first?.bucket == "Month")
        #expect(catBuckets.first?.count == 2)
    }

    @Test("Back button skips deleted collections cleanly and curio://add quick-capture creates documents")
    func backNavigationResilienceAndURLQuickCapture() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-back-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore()
        )
        let placesCol = try #require(store.collections.first { $0.name == "Places to Try" })
        store.selectCollection(placesCol.id, recordHistory: false)

        let transientCol = try #require(store.createBlankCollection(name: "Transient", iconName: "folder", accentHex: "#007AFF"))
        store.selectCollection(transientCol.id)
        store.openPinnedPage()

        // Delete the middle collection while on Pinned; navigateBack() must skip the deleted collection and land on Places to Try!
        store.deleteCollection(transientCol.id)
        store.openPinnedPage(recordHistory: false)
        #expect(store.canNavigateBack == true)
        store.navigateBack()
        #expect(store.showingFavoritesOnly == false)
        #expect(store.selectedCollectionID == placesCol.id)

        // Verify curio://add URL scheme quick capture (with Keychain URL Automation Token)
        let quickURL = try #require(URL(string: "curio://add?collection=Places%20to%20Try&title=Bavel&pinned=true"))
        let urlToken = store.ensureURLAutomationToken()
        store.handleIncomingURL(URL(string: "\(quickURL.absoluteString)&token=\(urlToken)")!)
        let bavel = try #require(store.findDocument(matching: "Bavel", in: placesCol.id))
        #expect(bavel.isFavorite == true)
    }

    @Test("Siri Shortcuts AppIntents execute CRUD, live Formula reads, Spreadsheet Sync, Summaries, and CSV Export")
    func shortcutsIntentsAndDataBridgeAPI() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-intents-bridge-\(UUID().uuidString)", isDirectory: true)
        defer {
            CurioAppEnvironment.shared.setTestingStoreOverride(nil)
            try? FileManager.default.removeItem(at: tempRoot)
        }

        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore()
        )
        CurioAppEnvironment.shared.setTestingStoreOverride(store)

        let subCol = try #require(store.createCollectionFromTemplate(BuiltInTemplates.subscriptionsTemplate))
        let colEntity = CurioCollectionEntity(
            id: subCol.id,
            name: subCol.name,
            documentCount: 0,
            iconName: subCol.iconName
        )

        // 1. Add Document via AppIntent (with multi-field Key=Value input)
        let addIntent = CurioAddDocumentIntent(
            collection: colEntity,
            title: "Linear",
            fieldsInput: "Amount = 10\nDuration = Month",
            isPinned: true
        )
        let addResult = try await addIntent.perform()
        let createdEntity = try #require(addResult.value)
        #expect(createdEntity.title == "Linear")
        #expect(createdEntity.isPinned == true)

        // 2. Unified Get Document Field Intent evaluates live Formula ('Yearly expense' = $120.00)!
        let getYearlyIntent = CurioGetDocumentValueIntent(
            document: createdEntity,
            fieldName: "Yearly expense"
        )
        let yearlyRes = try await getYearlyIntent.perform()
        #expect(yearlyRes.value?.contains("120") == true)

        // 3. Sync Spreadsheet Intent upserts existing row by Short ID + adds new row
        let tsvSync = """
        Short ID\tService\tAmount\tDuration
        \(createdEntity.shortID)\tLinear Pro\t14\tMonth
        \tiCloud+\t2.99\tMonth
        """
        let syncIntent = CurioSyncSpreadsheetIntent(
            collection: colEntity,
            spreadsheetText: tsvSync,
            addNewColumns: false
        )
        _ = try await syncIntent.perform()
        #expect(store.totalDocumentCount(in: subCol.id) == 2)

        // 4. Calculate Summary Intent computes Sum across Monthly expense ($16.99)
        let sumIntent = CurioCalculateSummaryIntent(
            collection: colEntity,
            metric: .sum,
            fieldName: "Monthly expense"
        )
        let sumRes = try await sumIntent.perform()
        #expect(sumRes.value?.contains("16.99") == true)

        // 5. Export Spreadsheet Intent returns populated CSV IntentFile
        let exportIntent = CurioExportSpreadsheetIntent(collection: colEntity, format: .csvExcel)
        let exportFile = try #require(try await exportIntent.perform().value)
        let exportedCSV = String(data: exportFile.data, encoding: .utf8) ?? ""
        #expect(exportedCSV.contains("Linear Pro"))
        #expect(exportedCSV.contains("iCloud+"))

        // 6. Local MCP Server Router security & read/write verification (replaces retired Local Data Bridge)
        let lockedMCP = CurioLocalMCPRouter.handleSingleMessage(["jsonrpc": "2.0", "id": 1, "method": "tools/list"], in: store.coreStore, security: CurioLocalMCPSecurityContext(isServerEnabled: true, allowWriteOperations: false, isAppLocked: true))
        #expect(((lockedMCP?["error"] as? [String: Any])?["code"] as? Int) == -32001)
        let disabledMCP = CurioLocalMCPRouter.handleSingleMessage(["jsonrpc": "2.0", "id": 2, "method": "tools/list"], in: store.coreStore, security: CurioLocalMCPSecurityContext(isServerEnabled: false, allowWriteOperations: false, isAppLocked: false))
        #expect(((disabledMCP?["error"] as? [String: Any])?["code"] as? Int) == -32000)
        let readOnlySec = CurioLocalMCPSecurityContext(isServerEnabled: true, allowWriteOperations: false, isAppLocked: false)
        let listResp = try #require(CurioLocalMCPRouter.handleSingleMessage(["jsonrpc": "2.0", "id": 3, "method": "tools/call", "params": ["name": "curio_query_items", "arguments": ["collection_id": subCol.id.uuidString]]], in: store.coreStore, security: readOnlySec))
        let listResult = listResp["result"] as? [String: Any]
        let listText = ((listResult?["content"] as? [[String: Any]])?.first?["text"] as? String) ?? ""
        #expect(listResult?["isError"] as? Bool != true)
        #expect(listText.contains("Linear Pro"))
        let writeDenied = try #require(CurioLocalMCPRouter.handleSingleMessage(["jsonrpc": "2.0", "id": 4, "method": "tools/call", "params": ["name": "curio_create_item", "arguments": ["collection_id": subCol.id.uuidString, "fields": ["Title": "Blocked"]]]], in: store.coreStore, security: readOnlySec))
        #expect((writeDenied["result"] as? [String: Any])?["isError"] as? Bool == true)
        let writeSec = CurioLocalMCPSecurityContext(isServerEnabled: true, allowWriteOperations: true, isAppLocked: false)
        let createResp = try #require(CurioLocalMCPRouter.handleSingleMessage(["jsonrpc": "2.0", "id": 5, "method": "tools/call", "params": ["name": "curio_create_item", "arguments": ["collection_id": subCol.id.uuidString, "fields": ["Title": "Raycast Pro", "Amount": "8", "Duration": "Month"]]]], in: store.coreStore, security: writeSec))
        #expect((createResp["result"] as? [String: Any])?["isError"] as? Bool != true)
        #expect(store.totalDocumentCount(in: subCol.id) == 3)
    }

    @Test("Advanced Fields workflow: Reciprocal Inverse Relationship creation, Quick-Create Linked Doc, Summary Rollup, Set/List Item, and Memoized Pinned Cache")
    func advancedFieldsAndMemoizedCacheWorkflow() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-adv-fields-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore()
        )

        let projectsCol = try #require(store.createBlankCollection(name: "Projects", iconName: "folder", accentHex: "#007AFF"))
        let tasksCol = try #require(store.createBlankCollection(name: "Tasks", iconName: "checkmark.circle", accentHex: "#34C759"))

        // Add Hours (Decimal) and Project (Document Reference -> Projects) on Tasks
        let hoursField = FieldDefinition(
            collectionID: tasksCol.id,
            name: "Hours",
            kind: .decimal,
            sortOrder: 1
        )
        store.saveField(hoursField)

        let projectRefField = FieldDefinition(
            collectionID: tasksCol.id,
            name: "Project",
            kind: .documentReference,
            sortOrder: 2,
            configuration: FieldConfiguration(targetCollectionID: projectsCol.id)
        )
        store.saveField(projectRefField)

        // Verify incomingReferenceCandidates detects Tasks -> Project on Projects
        let incoming = store.incomingReferenceCandidates(for: projectsCol.id)
        #expect(incoming.contains(where: { $0.collection.id == tasksCol.id && $0.field.id == projectRefField.id }))

        // Auto-create reciprocal Inverse Relationship field in Projects
        store.createReciprocalInverseFieldIfNeeded(
            sourceCollectionID: tasksCol.id,
            sourceField: projectRefField,
            customInverseName: "Project Tasks"
        )
        let projFields = store.fieldsByCollection[projectsCol.id] ?? []
        let invField = try #require(projFields.first { $0.name == "Project Tasks" && $0.kind == .inverseRelationship })

        // Verify targetFieldsForRelationshipField resolves Tasks' schema from the Inverse Relationship field
        let resolvedTargetFields = store.targetFieldsForRelationshipField(invField)
        #expect(resolvedTargetFields.contains(where: { $0.id == hoursField.id }))

        // Add Summary Rollup field ("Total Hours") on Projects summing Hours across Project Tasks
        let totalHoursSummary = FieldDefinition(
            collectionID: projectsCol.id,
            name: "Total Hours",
            kind: .summary,
            sortOrder: projFields.count,
            configuration: FieldConfiguration(
                rollupLinkFieldID: invField.id,
                rollupTargetFieldName: "Hours",
                rollupFunction: .sum
            )
        )
        store.saveField(totalHoursSummary)

        // Quick-create a target Project right from Tasks without switching collections
        let apollo = try #require(store.quickCreateLinkedDocument(in: projectsCol.id, title: "Apollo"))
        let taskTitleField = try #require((store.fieldsByCollection[tasksCol.id] ?? []).first { $0.isPrimaryTitle })

        _ = store.createDocument(
            in: tasksCol.id,
            initialValues: [
                taskTitleField.id: .text("Design Liquid Glass"),
                hoursField.id: .decimal(4.5),
                projectRefField.id: .documentRef(apollo.id)
            ]
        )
        _ = store.createDocument(
            in: tasksCol.id,
            initialValues: [
                taskTitleField.id: .text("Formula Engine"),
                hoursField.id: .decimal(3.5),
                projectRefField.id: .documentRef(apollo.id)
            ]
        )

        let refreshedApollo = try #require(store.documentsByID[apollo.id])
        #expect(store.displayString(for: invField, on: refreshedApollo).contains("Design Liquid Glass"))
        #expect(store.displayString(for: totalHoursSummary, on: refreshedApollo) == "8.00")

        var intFormattedSummary = totalHoursSummary
        intFormattedSummary.configuration.formulaFormat = "integer"
        store.saveField(intFormattedSummary)
        #expect(store.displayString(for: intFormattedSummary, on: refreshedApollo) == "8")

        // Verify memoized allPinnedDocuments updates immediately when pinning/unpinning
        let initialPinCount = store.allPinnedDocuments.count
        store.toggleFavorite(docID: apollo.id)
        #expect(store.allPinnedDocuments.count == initialPinCount + 1)
        #expect(store.allPinnedDocuments.contains(where: { $0.id == apollo.id }))
    }

    @Test("CurioProStore: App Store Free Tier default, 100-item per-collection cap, and debug test override")
    func appStoreProStoreFreeTierAndUnlockOverride() {
        let memSecrets = InMemorySecretStore()
        let proStore = CurioProStore(
            channel: .appStore,
            secretStore: memSecrets
        )
        #expect(proStore.channel == .appStore)
        #expect(proStore.isProUnlocked == false)
        #expect(proStore.remainingFreeDocuments(currentCountInCollection: 0) == 100)
        #expect(proStore.remainingFreeDocuments(currentCountInCollection: 99) == 1)
        #expect(proStore.remainingFreeDocuments(currentCountInCollection: 100) == 0)
        #expect(proStore.canInsertDocuments(currentCountInCollection: 99, adding: 1) == true)
        #expect(proStore.canInsertDocuments(currentCountInCollection: 99, adding: 2) == false)
        #expect(proStore.canInsertDocuments(currentCountInCollection: 100, adding: 1) == false)

        proStore.testingOverrideUnlocked = true
        #expect(proStore.isProUnlocked == true)
        #expect(proStore.canInsertDocuments(currentCountInCollection: 10_000, adding: 1) == true)
        #expect(proStore.canInsertDocuments(currentCountInCollection: 10_000, adding: 500) == true)

        proStore.testingOverrideUnlocked = false
        #expect(proStore.isProUnlocked == false)
        #expect(proStore.remainingFreeDocuments(currentCountInCollection: 50) == 50)
        #expect(proStore.canInsertDocuments(currentCountInCollection: 100, adding: 1) == false)
    }

    @Test("Modal popup fluid scroll preserves native Retina sharpness (zero NSScrollView CALayer.filters) and engages CABackdropLayer top header overlay on scroll")
    func modalPopupFluidScrollEdgeVariableBlur() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-scroll-blur-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let memSecrets = InMemorySecretStore()
        let proStore = CurioProStore(secretStore: memSecrets)
        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: memSecrets,
            proStore: proStore
        )

        let col = try #require(store.collections.first)
        store.selectCollection(col.id)
        let targetField = try #require(store.activeFields.first)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 452, height: 590),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        let hosting = NSHostingView(
            rootView: FieldsManagerSheet(store: store, initialEditingField: targetField)
                .environment(\.colorScheme, .light)
        )
        hosting.wantsLayer = true
        hosting.frame = NSRect(x: 0, y: 0, width: 452, height: 590)
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))

        defer {
            window.contentView = nil
            window.orderOut(nil)
        }

        func findScrollView(in view: NSView) -> NSScrollView? {
            if let sv = view as? NSScrollView { return sv }
            for sub in view.subviews {
                if let hit = findScrollView(in: sub) { return hit }
            }
            return nil
        }

        func findPassthroughOverlays(in view: NSView) -> [PassthroughVisualEffectView] {
            var out: [PassthroughVisualEffectView] = []
            if let pv = view as? PassthroughVisualEffectView, !pv.isHidden, pv.alphaValue > 0.01 {
                out.append(pv)
            }
            for sub in view.subviews {
                out.append(contentsOf: findPassthroughOverlays(in: sub))
            }
            return out
        }

        let scrollView = try #require(findScrollView(in: hosting))
        #expect(scrollView.verticalScrollElasticity == .allowed)
        // CRITICAL: NSScrollView must NEVER have CALayer.filters (prevents CoreImage offscreen bitmap blurriness!)
        #expect((scrollView.layer?.filters?.count ?? 0) == 0)

        let topInset = scrollView.contentInsets.top
        #expect(topInset >= 48)

        scrollView.contentView.postsBoundsChangedNotifications = true
        scrollView.contentView.scroll(to: NSPoint(x: 0, y: -topInset))
        scrollView.reflectScrolledClipView(scrollView.contentView)
        NotificationCenter.default.post(name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))

        // At top rest state: zero filters on NSScrollView, and top header pocket blur overlay is not engaged
        #expect((scrollView.layer?.filters?.count ?? 0) == 0)
        let topOverlaysAtRest = findPassthroughOverlays(in: hosting).filter { $0.bounds.height >= 60 }
        #expect(topOverlaysAtRest.isEmpty)

        // Scroll upward -> top header pocket PassthroughVisualEffectView engages while NSScrollView stays 100% filter-free!
        scrollView.contentView.scroll(to: NSPoint(x: 0, y: -topInset + 332))
        scrollView.reflectScrolledClipView(scrollView.contentView)
        NotificationCenter.default.post(name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.10))

        #expect((scrollView.layer?.filters?.count ?? 0) == 0)
        let activeTopOverlay = try #require(findPassthroughOverlays(in: hosting).first(where: { $0.bounds.height >= 60 }))
        #expect(activeTopOverlay.blendingMode == .withinWindow)
        #expect(activeTopOverlay.state == .active)
        #expect(activeTopOverlay.hitTest(NSPoint(x: 10, y: 10)) == nil)
        #expect(activeTopOverlay.bounds.height <= 96)
        #expect(activeTopOverlay.maskImage != nil)

        // Scroll back to top -> top header overlay disengages cleanly and NSScrollView remains 100% filter-free
        scrollView.contentView.scroll(to: NSPoint(x: 0, y: -topInset))
        scrollView.reflectScrolledClipView(scrollView.contentView)
        NotificationCenter.default.post(name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))

        #expect((scrollView.layer?.filters?.count ?? 0) == 0)
        #expect(findPassthroughOverlays(in: hosting).filter { $0.bounds.height >= 60 }.isEmpty)
    }

    @Test("MainWorkspaceView columns engage progressive S-curve top toolbar blur pockets on scroll with zero NSScrollView CALayer.filters")
    func workspaceColumnsProgressiveToolbarScrollBlur() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-workspace-scroll-blur-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let memSecrets = InMemorySecretStore()
        let proStore = CurioProStore(secretStore: memSecrets)
        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: memSecrets,
            proStore: proStore
        )
        _ = try store.installExampleCollections(overwriteExisting: false)

        let recipesCol = try #require(store.userCollections.first { $0.name == "Home & Recipes" })
        let gnocchiDoc = try #require(store.findDocument(matching: "Crispy Brown Butter Sage Gnocchi", in: recipesCol.id))
        store.selectCollection(recipesCol.id, selectingDocumentID: gnocchiDoc.id)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1220, height: 520),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        let hosting = NSHostingView(
            rootView: MainWorkspaceView(store: store)
                .environment(\.colorScheme, .light)
        )
        hosting.wantsLayer = true
        hosting.frame = NSRect(x: 0, y: 0, width: 1220, height: 520)
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.10))

        defer {
            window.contentView = nil
            window.orderOut(nil)
        }

        func collectScrollViews(in view: NSView) -> [NSScrollView] {
            var out: [NSScrollView] = []
            if let sv = view as? NSScrollView { out.append(sv) }
            for sub in view.subviews {
                out.append(contentsOf: collectScrollViews(in: sub))
            }
            return out
        }

        func collectPassthroughOverlays(in view: NSView) -> [PassthroughVisualEffectView] {
            var out: [PassthroughVisualEffectView] = []
            if let pv = view as? PassthroughVisualEffectView, !pv.isHidden, pv.alphaValue > 0.01 {
                out.append(pv)
            }
            for sub in view.subviews {
                out.append(contentsOf: collectPassthroughOverlays(in: sub))
            }
            return out
        }

        let scrollViews = collectScrollViews(in: hosting)
        #expect(scrollViews.count >= 3)
        for sv in scrollViews {
            let filterCount = sv.layer?.filters?.count ?? 0
            #expect(filterCount == 0)
        }

        // At top rest state: zero top header pocket overlays (`height >= 60`) are engaged
        #expect(collectPassthroughOverlays(in: hosting).filter { $0.bounds.height >= 60 }.isEmpty)

        // Scroll every column's NSScrollView upward -> progressive top toolbar pockets (`height 60...96`, `withinWindow`, S-curve `maskImage`) engage!
        for sv in scrollViews {
            let topInset = sv.contentInsets.top
            sv.contentView.postsBoundsChangedNotifications = true
            sv.contentView.scroll(to: NSPoint(x: 0, y: -topInset + 220))
            sv.reflectScrolledClipView(sv.contentView)
            NotificationCenter.default.post(name: NSView.boundsDidChangeNotification, object: sv.contentView)
        }
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.12))

        for sv in scrollViews {
            let filterCount = sv.layer?.filters?.count ?? 0
            #expect(filterCount == 0)
        }
        let engagedTopPockets = collectPassthroughOverlays(in: hosting).filter { $0.bounds.height >= 60 }
        #expect(engagedTopPockets.count >= 2)
        for pocket in engagedTopPockets {
            #expect(pocket.blendingMode == .withinWindow)
            #expect(pocket.state == .active)
            #expect(pocket.hitTest(NSPoint(x: 10, y: 10)) == nil)
            #expect(pocket.bounds.height <= 96)
            #expect(pocket.maskImage != nil)
        }
    }

    @Test("WorkspaceStore.installExampleCollections merges all 7 personal & business collections alongside starter collections without data loss")
    func installExampleCollectionsIntoWorkspaceStore() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-install-examples-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore()
        )
        defer { store.coreStore.close() }
        #expect(store.userCollections.count == 5)
        #expect(store.collections.count == 6)

        let added = try store.installExampleCollections(overwriteExisting: false)
        #expect(added == 7)
        #expect(store.userCollections.count == 12)
        #expect(store.collections.count == 13)
        #expect(store.picklists.count == 3)
        #expect(store.inlineGalleryCollectionIDs.contains(CurioExampleShowcase.inlineGalleryExampleCollectionID))

        // Verify Conditional Visibility rules in Subscriptions & Bills (Auto-Pay false vs true)
        let subsCol = try #require(store.collections.first { $0.name == "Subscriptions & Bills" })
        let subsFields = store.fieldsByCollection[subsCol.id] ?? []
        let trialField = try #require(subsFields.first { $0.name == "Manual Cancel / Trial Deadline" })
        let figmaTrial = try #require(store.findDocument(matching: "Figma", in: subsCol.id))
        let appleOne = try #require(store.findDocument(matching: "Apple One", in: subsCol.id))

        let figmaCards = store.groupedFieldCards(for: subsCol.id, evaluatingVisibilityFor: figmaTrial).flatMap { $0 }
        let appleCards = store.groupedFieldCards(for: subsCol.id, evaluatingVisibilityFor: appleOne).flatMap { $0 }
        #expect(figmaCards.contains(where: { $0.id == trialField.id }) == true)
        #expect(appleCards.contains(where: { $0.id == trialField.id }) == false)
    }

    @Test("Collection list related-document links resolve clickable targets and portrait book covers preserve full aspect ratio without right-side cutoff")
    func relatedDocumentListLinksAndUncroppedBookCovers() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-links-covers-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore()
        )
        _ = try store.installExampleCollections(overwriteExisting: false)

        let wishlistCol = try #require(store.collections.first { $0.name == "Wishlist & Gift Ideas" })
        let peopleCol = try #require(store.collections.first { $0.name == "People & Occasions" })
        let projectsCol = try #require(store.collections.first { $0.name == "Projects & SOWs" })

        // 1. Inverse relationship in People & Occasions ("Saved Ideas") resolves each linked gift idea individually
        let peopleFields = store.fieldsByCollection[peopleCol.id] ?? []
        var ideasBacklink = try #require(peopleFields.first { $0.name == "Saved Ideas" })
        ideasBacklink.showInTable = true
        ideasBacklink.configuration.showCaptionInList = false
        store.saveField(ideasBacklink)

        let maya = try #require(store.findDocument(matching: "Maya", in: peopleCol.id))
        let jordan = try #require(store.findDocument(matching: "Jordan", in: peopleCol.id))

        let mayaLinks = try #require(store.resolvedLinkedDocumentItems(for: ideasBacklink, on: maya))
        #expect(mayaLinks.count == 2)
        #expect(Set(mayaLinks.map(\.title)) == Set(["Fellow Ode Brew Grinder Gen 2", "Le Labo Santal 33 Eau de Parfum"]))

        let jordanLinks = try #require(store.resolvedLinkedDocumentItems(for: ideasBacklink, on: jordan))
        #expect(jordanLinks.count == 1)
        let duffelItem = try #require(jordanLinks.first)

        // Clicking a related-document link from People & Occasions navigates straight to that Idea in Wishlist & Gift Ideas
        store.selectCollection(peopleCol.id)
        store.navigateToDocument(id: duffelItem.id)
        #expect(store.selectedCollectionID == wishlistCol.id)
        #expect(store.primarySelectedDocument?.id == duffelItem.id)
        #expect(store.isInspectorVisible == true)

        // 2. Multi-document `.documents` field in Projects & SOWs also resolves clickable targets
        let projFields = store.fieldsByCollection[projectsCol.id] ?? []
        let deliverablesField = try #require(projFields.first { $0.name == "Deliverables" })
        let spatialProj = try #require(store.findDocument(matching: "Spatial Site Walkthrough", in: projectsCol.id))
        let deliverableLinks = try #require(store.resolvedLinkedDocumentItems(for: deliverablesField, on: spatialProj))
        #expect(deliverableLinks.count == 3)

        // 3. Portrait 2:3 book cover (320x480) + high-DPI metadata preserves exact pixel proportions with zero right-side cutoff
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let ctx = try #require(CGContext(
            data: nil,
            width: 320,
            height: 480,
            bitsPerComponent: 8,
            bytesPerRow: 320 * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        ctx.setFillColor(CGColor(srgbRed: 0.12, green: 0.28, blue: 0.62, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 320, height: 480))
        let cgBook = try #require(ctx.makeImage())
        let rep = NSBitmapImageRep(cgImage: cgBook)
        // Simulate a 300-DPI book scan whose point size (76.8 x 115.2) differs from pixel size (320 x 480)
        rep.size = NSSize(width: 76.8, height: 115.2)
        let pngData = try #require(rep.representation(using: .png, properties: [:]))

        let normalized = try #require(CurioDocumentShareHelper.normalizedPixelSizeImage(from: pngData))
        #expect(normalized.size.width == 320)
        #expect(normalized.size.height == 480)

        let listThumbDims = VaultThumbnailImage.fittedDimensions(for: normalized.size, maxWidth: 46, maxHeight: 56)
        #expect(abs(listThumbDims.height - 56) <= 0.5)
        #expect(abs((listThumbDims.width / listThumbDims.height) - (320.0 / 480.0)) < 0.02)

        let detailCoverDims = VaultThumbnailImage.fittedDimensions(for: normalized.size, maxWidth: 204, maxHeight: 188)
        #expect(abs(detailCoverDims.height - 188) <= 0.5)
        #expect(abs((detailCoverDims.width / detailCoverDims.height) - (320.0 / 480.0)) < 0.02)

        // Attach portrait image to Technics Turntable and verify MainWorkspaceView + Gallery render cleanly in NSHostingView without width overflow
        let wishFields = store.fieldsByCollection[wishlistCol.id] ?? []
        let photoField = try #require(wishFields.first { $0.name == "Photo" })
        let technics = try #require(store.findDocument(matching: "Technics", in: wishlistCol.id))
        store.attachImageData(pngData, filename: "technics-portrait.png", to: technics.id, fieldID: photoField.id)

        store.selectCollection(peopleCol.id, selectingDocumentID: maya.id)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1180, height: 760),
            styleMask: [.titled, .resizable],
            backing: .buffered,
            defer: false
        )
        let hosting = NSHostingView(rootView: MainWorkspaceView(store: store))
        hosting.frame = NSRect(x: 0, y: 0, width: 1180, height: 760)
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        defer {
            window.contentView = nil
            window.orderOut(nil)
        }
        #expect(hosting.bounds.width == 1180)
    }

    @Test("Craft-inspired Sidebar customization, optional icons, and Collection/Sub-collection reordering persist cleanly")
    func sidebarCustomizationAndCollectionReordering() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-sidebar-reorder-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let memSecrets = InMemorySecretStore()
        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: memSecrets
        )
        defer { store.coreStore.close() }
        _ = try store.installExampleCollections(overwriteExisting: false)

        // 1. Reorder root collections and sub-collections (under Client Accounts) and verify persistence
        let initialRoots = store.rootCollections
        #expect(initialRoots.count >= 4)
        let lastRoot = try #require(initialRoots.last)
        store.reorderSiblingContainers(parentID: nil, movingID: lastRoot.id, toIndex: 0)
        #expect(store.rootCollections.first?.id == lastRoot.id)

        let clientsCol = try #require(store.userCollections.first { $0.name == "Client Accounts" })
        let subCols = store.childCollections(of: clientsCol.id)
        #expect(subCols.count == 2)
        let secondSub = subCols[1]
        store.moveSiblingContainerByStep(secondSub.id, delta: -1)
        #expect(store.childCollections(of: clientsCol.id).first?.id == secondSub.id)

        // Toggle optional icon off on a collection and verify persistence
        var iconlessClients = try #require(store.collections.first { $0.id == clientsCol.id })
        iconlessClients.showsIcon = false
        store.updateCollection(iconlessClients)
        #expect(store.collections.first(where: { $0.id == clientsCol.id })?.showsIcon == false)

        // Reload fresh WorkspaceStore from disk to confirm Migration V6 (`shows_icon`, `sort_order`)
        let reloaded = try WorkspaceStore(storageRootURL: tempRoot, secretStore: memSecrets)
        defer { reloaded.coreStore.close() }
        #expect(reloaded.rootCollections.first?.id == lastRoot.id)
        #expect(reloaded.childCollections(of: clientsCol.id).first?.id == secondSub.id)
        #expect(reloaded.collections.first(where: { $0.id == clientsCol.id })?.showsIcon == false)

        // 2. Legacy SidebarCustomizationSettings JSON containing removed "notebooks" section decodes safely and normalizes required sections
        let legacyJSON = Data(#"{"visualStyle":"cards","iconMode":"minimalDots","sections":[{"kind":"notebooks","isVisible":true},{"kind":"collections","isVisible":true},{"kind":"pinned","isVisible":true}],"recentNotesLimit":4,"pinnedPreviewLimit":3,"showItemCounts":false}"#.utf8)
        let decodedSettings = try JSONDecoder().decode(SidebarCustomizationSettings.self, from: legacyJSON)
        #expect(decodedSettings.iconMode == .minimalDots)
        #expect(decodedSettings.sections.map(\.kind) == [.notes, .collections, .pinned])
        #expect(decodedSettings.pinnedPreviewLimit == 3)
        #expect(decodedSettings.showItemCounts == false)

        // 3. Customize Sidebar (Cards vs Classic, Icon Modes, Section Reordering) & host MainWorkspaceView
        reloaded.sidebarSettings.visualStyle = .cards
        reloaded.sidebarSettings.iconMode = .containersOnly
        reloaded.moveSidebarSection(.collections, delta: -1)
        reloaded.moveSidebarSection(.collections, delta: -1)
        #expect(reloaded.sidebarSettings.sections.first?.kind == .collections)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1180, height: 760),
            styleMask: [.titled, .resizable],
            backing: .buffered,
            defer: false
        )
        let hosting = NSHostingView(rootView: MainWorkspaceView(store: reloaded))
        hosting.frame = NSRect(x: 0, y: 0, width: 1180, height: 760)
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        defer {
            window.contentView = nil
            window.orderOut(nil)
        }
        #expect(hosting.bounds.width == 1180)
    }

    @Test("Unified 64pt macOS toolbar, traffic-light alignment, and controls never squish across compact, medium, and wide window sizes")
    func topBarEditButtonNeverSquishesAtMinimumWidths() throws {
        #expect(CurioTopBarMetrics.height == 64)
        #expect(CurioTopBarMetrics.controlHeight == 36)
        #expect(CurioTopBarMetrics.trafficLightsClearanceWidth == 96)
        #expect(CurioTopBarMetrics.windowMinWidth == 740)
        #expect(CurioTopBarMetrics.listColumnMinWidth == 284)

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-topbar-minwidth-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore()
        )
        _ = try store.installExampleCollections(overwriteExisting: false)

        let recipesCol = try #require(store.userCollections.first { $0.name == "Home & Recipes" })
        let gnocchiDoc = try #require(store.findDocument(matching: "Crispy Brown Butter Sage Gnocchi", in: recipesCol.id))
        store.selectCollection(recipesCol.id, selectingDocumentID: gnocchiDoc.id)

        let minWinHeight = CurioTopBarMetrics.windowMinHeight
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1220, height: minWinHeight),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        let hosting = NSHostingView(rootView: MainWorkspaceView(store: store))
        hosting.frame = NSRect(x: 0, y: 0, width: 1220, height: minWinHeight)
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        defer {
            window.contentView = nil
            window.orderOut(nil)
        }

        // Verify AppKit traffic lights align at the unified 64pt toolbar centerline (x = 19, 42, 65pt; centerY = 32pt)
        if let closeBtn = window.standardWindowButton(.closeButton),
           let minBtn = window.standardWindowButton(.miniaturizeButton),
           let zoomBtn = window.standardWindowButton(.zoomButton) {
            #expect(abs(closeBtn.frame.origin.x - 19) <= 1.0)
            #expect(abs(minBtn.frame.origin.x - 42) <= 1.0)
            #expect(abs(zoomBtn.frame.origin.x - 65) <= 1.0)
            let centerY = closeBtn.frame.midY
            #expect(abs(centerY - 32.0) <= 1.5)
        }

        func findIdentifiedViews(id: String, in view: NSView) -> [NSView] {
            var found: [NSView] = []
            if view.identifier?.rawValue == id {
                found.append(view)
            }
            for sub in view.subviews {
                found.append(contentsOf: findIdentifiedViews(id: id, in: sub))
            }
            return found
        }

        // Verify toolbar controls across compact (740pt), split (920pt), legacy (1060pt), standard (1220pt), and wide (1512pt) window sizes
        for testWidth: CGFloat in [740, 920, 1060, 1220, 1512] {
            window.setContentSize(NSSize(width: testWidth, height: minWinHeight))
            hosting.frame = NSRect(x: 0, y: 0, width: testWidth, height: minWinHeight)
            hosting.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))

            let editProbes = findIdentifiedViews(id: "curio.toolbar.editButton", in: hosting)
            #expect(!editProbes.isEmpty)
            for probe in editProbes {
                // Must remain exact 36×36 1:1 circular icon button AND strictly inside the window width (never overflowing off the right edge!)
                #expect(abs(probe.bounds.width - 36) <= 1.5)
                #expect(abs(probe.bounds.height - 36) <= 1.5)
                let editRectInWindow = probe.convert(probe.bounds, to: nil)
                #expect(editRectInWindow.maxX <= testWidth + 0.5)
            }

            // Sidebar stays visible at all window widths unless toggled by the `[Sidebar]` button, never narrower than 248pt,
            // and ALWAYS displays all 3 buttons (`[Sidebar]`, `[Settings]`, `[+]`)!
            let sidebarProbes = findIdentifiedViews(id: "curio.workspace.sidebar", in: hosting)
            #expect(sidebarProbes.count == 1)
            if let sidebarView = sidebarProbes.first {
                let rectInWindow = sidebarView.convert(sidebarView.bounds, to: nil)
                #expect(abs(rectInWindow.minX) <= 0.5)
                #expect(rectInWindow.width >= CurioTopBarMetrics.sidebarMinWidth - 0.5)
                #expect(abs(rectInWindow.height - minWinHeight) <= 1.5)
            }

            let syncProbes = findIdentifiedViews(id: "curio.sidebar.syncButton", in: hosting)
            #expect(syncProbes.count == 1)
            if let syncBtn = syncProbes.first {
                #expect(syncBtn.bounds.width >= 30)
            }

            let settingsProbes = findIdentifiedViews(id: "curio.sidebar.settingsButton", in: hosting)
            #expect(settingsProbes.count == 1)
            if let settingsBtn = settingsProbes.first {
                #expect(settingsBtn.bounds.width >= 30)
            }

            // Whenever the Document List column is visible in split view, it must NEVER shrink below 284pt!
            let listProbes = findIdentifiedViews(id: "curio.workspace.documentList", in: hosting)
            for listProbe in listProbes {
                #expect(listProbe.bounds.width >= CurioTopBarMetrics.listColumnMinWidth - 0.5)
            }

            // Every `⋯` / menu NSPopUpButton in the toolbar and cards must have a full, generous clickable frame (>= 26x24pt)
            func collectPopUpButtons(in view: NSView) -> [NSPopUpButton] {
                var out: [NSPopUpButton] = []
                if let pb = view as? NSPopUpButton, !pb.isHidden {
                    out.append(pb)
                }
                for sub in view.subviews {
                    out.append(contentsOf: collectPopUpButtons(in: sub))
                }
                return out
            }
            let popUpButtons = collectPopUpButtons(in: hosting)
            #expect(!popUpButtons.isEmpty)
            for pb in popUpButtons {
                #expect(pb.isEnabled)
                #expect(pb.bounds.width >= 26)
                #expect(pb.bounds.height >= 24)
            }
        }
    }

    @Test("CurioTrackpadSwipeManager & CurioTrackpadSwipeRow never recurse when closing open rows via outside click, scroll, row switch, or markRowOpened(nil)")
    func trackpadSwipeRowCloseNeverRecursesOrClobbersNewSelection() throws {
        let manager = CurioTrackpadSwipeManager(enableSystemEventMonitor: false)
        let rowAID = UUID()
        let rowBID = UUID()

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        let viewA = NSView(frame: NSRect(x: 0, y: 200, width: 400, height: 50))
        let viewB = NSView(frame: NSRect(x: 0, y: 120, width: 400, height: 50))
        container.addSubview(viewA)
        container.addSubview(viewB)
        window.contentView = container
        defer {
            window.contentView = nil
            window.orderOut(nil)
        }

        var offsetA: CGFloat = 0
        var offsetB: CGFloat = 0
        var closeCountA = 0
        var closeCountB = 0

        let tokenA1 = UUID()
        let entryA = CurioTrackpadSwipeManager.RegisteredRow(
            id: rowAID,
            token: tokenA1,
            probeView: viewA,
            getOffset: { offsetA },
            setOffsetImmediate: { offsetA = $0 },
            commitRelease: { _, _ in },
            closeAnimated: {
                closeCountA += 1
                offsetA = 0
                // Even if closeAnimated re-entrantly calls markRowOpened(nil) or markRowClosed(rowAID),
                // it must NEVER trigger infinite recursion or stack overflow!
                manager.markRowOpened(nil)
                manager.markRowClosed(rowAID)
            }
        )
        let entryB = CurioTrackpadSwipeManager.RegisteredRow(
            id: rowBID,
            probeView: viewB,
            getOffset: { offsetB },
            setOffsetImmediate: { offsetB = $0 },
            commitRelease: { _, _ in },
            closeAnimated: {
                closeCountB += 1
                offsetB = 0
                manager.markRowClosed(rowBID)
            }
        )

        manager.register(entryA)
        manager.register(entryB)
        #expect(manager.registeredRowCount == 2)

        // 1. Open row A, then click outside row A -> closes row A exactly once without recursion
        offsetA = CurioTrackpadSwipeManager.leftRevealSnap
        manager.markRowOpened(rowAID)
        #expect(manager.openRowID == rowAID)

        let didCloseOutside = manager.handleMouseDown(at: NSPoint(x: 20, y: 20), in: window)
        #expect(didCloseOutside == true)
        #expect(closeCountA == 1)
        #expect(offsetA == 0)
        #expect(manager.openRowID == nil)

        // 2. Open row A, then open row B -> closes row A once AND preserves row B as openRowID (never clobbered by A's close callback)
        offsetA = CurioTrackpadSwipeManager.rightRevealSnap
        manager.markRowOpened(rowAID)
        offsetB = CurioTrackpadSwipeManager.leftRevealSnap
        manager.markRowOpened(rowBID)
        #expect(closeCountA == 2)
        #expect(offsetA == 0)
        #expect(closeCountB == 0)
        #expect(offsetB == CurioTrackpadSwipeManager.leftRevealSnap)
        #expect(manager.openRowID == rowBID)

        // 3. Direct markRowOpened(nil) closes row B cleanly without recursion
        manager.markRowOpened(nil)
        #expect(closeCountB == 1)
        #expect(offsetB == 0)
        #expect(manager.openRowID == nil)

        // 4. Stale ProbeNSView token unregistration (e.g. async deinit of old view) must not unregister newly mounted view for same rowID
        let tokenA2 = UUID()
        let entryA2 = CurioTrackpadSwipeManager.RegisteredRow(
            id: rowAID,
            token: tokenA2,
            probeView: viewA,
            getOffset: { offsetA },
            setOffsetImmediate: { offsetA = $0 },
            commitRelease: { _, _ in },
            closeAnimated: { offsetA = 0 }
        )
        manager.register(entryA2)
        manager.unregister(id: rowAID, token: tokenA1) // stale token -> ignored
        #expect(manager.registeredRowCount == 2)
        manager.unregister(id: rowAID, token: tokenA2) // matching token -> removed
        #expect(manager.registeredRowCount == 1)

        // 5. Host live SwiftUI CurioTrackpadSwipeRow and verify opening + outside click never recurses
        let liveRowID = UUID()
        let hostView = NSHostingView(
            rootView: VStack(spacing: 12) {
                CurioTrackpadSwipeRow(
                    rowID: liveRowID,
                    isPinned: false,
                    isEnabled: true,
                    onTogglePin: {},
                    onShare: { _ in },
                    onDelete: {}
                ) {
                    Text("Swipeable Document Row")
                        .frame(width: 320, height: 44)
                }
                Spacer()
            }
            .frame(width: 400, height: 300)
        )
        hostView.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
        window.contentView = hostView
        hostView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.03))

        CurioTrackpadSwipeManager.shared.markRowOpened(liveRowID)
        #expect(CurioTrackpadSwipeManager.shared.openRowID == liveRowID)
        _ = CurioTrackpadSwipeManager.shared.handleMouseDown(at: NSPoint(x: 200, y: 10), in: window)
        #expect(CurioTrackpadSwipeManager.shared.openRowID == nil)
    }

    @Test("Trackpad swipe pin/delete is strictly active in List view only (never Table, Gallery, Board, or modal sheets) and uses reduced sensitivity")
    func trackpadSwipeRestrictedToListViewAndReducedSensitivity() throws {
        #expect(CurioTrackpadSwipeManager.horizontalLockMinDistance >= 14.0)
        #expect(CurioTrackpadSwipeManager.horizontalLockRatio >= 1.8)
        #expect(CurioTrackpadSwipeManager.trackpadDeltaGain <= 0.75)
        #expect(CurioTrackpadSwipeManager.leftFullDeleteThreshold <= -220)
        #expect(CurioTrackpadSwipeManager.rightFullPinThreshold >= 160)

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-swipe-list-only-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore()
        )
        _ = try store.installExampleCollections(overwriteExisting: false)
        let col = try #require(store.collections.first { $0.containerKind == .collection })
        store.selectCollection(col.id)
        store.setInlineWorkspaceMode(.list, for: col.id)

        let initialCount = store.visibleDocuments.count
        #expect(initialCount > 0)
        #expect(store.isTrackpadListSwipeAllowed == true)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1180, height: 760),
            styleMask: [.titled, .resizable],
            backing: .buffered,
            defer: false
        )
        let hostView = NSHostingView(rootView: MainWorkspaceView(store: store))
        hostView.frame = NSRect(x: 0, y: 0, width: 1180, height: 760)
        window.contentView = hostView
        hostView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        defer {
            window.contentView = nil
            window.orderOut(nil)
        }

        #expect(CurioTrackpadSwipeManager.shared.isWindowSwipeAllowed(window) == true)

        // Switching to Table, Gallery, or Board immediately disables trackpad swipe on the window
        for nonListMode in [WorkspaceInlineMode.table, .gallery, .kanban] {
            store.setInlineWorkspaceMode(nonListMode, for: col.id)
            hostView.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.04))

            #expect(store.isTrackpadListSwipeAllowed == false)
            #expect(CurioTrackpadSwipeManager.shared.isWindowSwipeAllowed(window) == false)
            #expect(CurioTrackpadSwipeManager.shared.activeRowID == nil)
            #expect(CurioTrackpadSwipeManager.shared.openRowID == nil)
            #expect(store.visibleDocuments.count == initialCount)
        }

        // Switching back to List view re-enables list swiping, except when a modal sheet or multi-select is active
        store.setInlineWorkspaceMode(.list, for: col.id)
        hostView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.04))
        #expect(store.isTrackpadListSwipeAllowed == true)
        #expect(CurioTrackpadSwipeManager.shared.isWindowSwipeAllowed(window) == true)

        store.showChartsSheet = true
        hostView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        #expect(store.isTrackpadListSwipeAllowed == false)
        #expect(CurioTrackpadSwipeManager.shared.isWindowSwipeAllowed(window) == false)
        store.showChartsSheet = false

        // Pinned page: List allows swipe, Masonry Gallery disables swipe
        store.openPinnedPage()
        store.pinnedLayoutMode = .list
        hostView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        #expect(store.isTrackpadListSwipeAllowed == true)
        #expect(CurioTrackpadSwipeManager.shared.isWindowSwipeAllowed(window) == true)

        store.pinnedLayoutMode = .masonry
        hostView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        #expect(store.isTrackpadListSwipeAllowed == false)
        #expect(CurioTrackpadSwipeManager.shared.isWindowSwipeAllowed(window) == false)
    }

    @Test("CollectionChartsView follows Apple HIG: full-width responsive slots, non-overlapping label gutters, unit-aware axes, and zero glass backdrop artifacts inside charts")
    func collectionChartsHIGLayoutAndZeroGlassArtifacts() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-charts-hig-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore()
        )
        _ = try store.installExampleCollections(overwriteExisting: false)

        let subsCol = try #require(store.collections.first { $0.name == "Subscriptions & Bills" })
        store.selectCollection(subsCol.id)

        let fields = store.fieldsByCollection[subsCol.id] ?? []
        let numFields = CollectionChartBuilder.numericFields(in: fields)
        let metricField = try #require(numFields.first)
        let docs = store.visibleDocuments
        #expect(docs.count == 6)

        // 1. Verify full-width responsive slot sizing for 6 items in a 912pt Explorer card (`960 - 48`):
        //    zero right-side dead space (`plotWidth == innerViewportWidth`), sleek <= 44pt bars, and >= 24pt label gutter!
        let metrics6 = CollectionChartBuilder.slotMetrics(itemCount: 6, availableCardWidth: 912)
        #expect(metrics6.plotWidth == metrics6.innerViewportWidth)
        #expect(metrics6.needsHorizontalScroll == false)
        #expect(metrics6.slotWidth - metrics6.labelWidth >= 24.0)
        #expect(metrics6.barWidth >= 24.0 && metrics6.barWidth <= 44.0)

        // 2. Verify horizontal scrolling engages cleanly when item count exceeds viewport capacity (e.g. 16 items)
        let metrics16 = CollectionChartBuilder.slotMetrics(itemCount: 16, availableCardWidth: 912)
        #expect(metrics16.needsHorizontalScroll == true)
        #expect(metrics16.plotWidth >= 16 * 132)
        #expect(metrics16.slotWidth - metrics16.labelWidth >= 24.0)

        // 3. Verify currency Y-axis tick formatting exposes currency symbol cleanly without `.00` clutter on whole units,
        //    and integer count axes never produce fractional document ticks
        let tick0 = CollectionChartBuilder.formatAxisTick(0, for: metricField)
        let tick100 = CollectionChartBuilder.formatAxisTick(100, for: metricField)
        #expect(tick0.contains("0"))
        #expect(tick100.contains("100"))
        #expect(!tick100.hasSuffix(".00"))

        let intTicks = CollectionChartBuilder.integerAxisTicks(maxCount: 2)
        #expect(intTicks == [0, 1, 2])

        // 4. Host live CollectionChartsView at Explorer sheet dimensions (960x640) and verify clean layout
        //    with zero NSGlassEffectView / CABackdropLayer glass views inside the chart content cards
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 960, height: 640),
            styleMask: [.titled, .resizable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        let hosting = NSHostingView(
            rootView: CollectionChartsView(store: store)
                .environment(\.colorScheme, .light)
        )
        hosting.frame = NSRect(x: 0, y: 0, width: 960, height: 640)
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.06))

        defer {
            window.contentView = nil
            window.orderOut(nil)
        }

        func findGlassViews(in view: NSView) -> [NSView] {
            var found: [NSView] = []
            let className = NSStringFromClass(type(of: view))
            // Scroll edge pockets use PassthroughVisualEffectView; chart cards & annotations must have ZERO Liquid Glass views
            if className.localizedCaseInsensitiveContains("Glass") {
                found.append(view)
            }
            for sub in view.subviews {
                found.append(contentsOf: findGlassViews(in: sub))
            }
            return found
        }

        #expect(hosting.bounds.width == 960)
        #expect(findGlassViews(in: hosting).isEmpty)

        // 5. Verify deeper analytics: Median/Min/Max, Category Sum/Average, Donut top-N grouping & angle lookup, and Quarter/Cumulative timeline
        let catField = try #require(CollectionChartBuilder.categoricalFields(in: fields).first)
        let richSeries = CollectionChartBuilder.buildRichMetricSeries(
            field: metricField,
            allFields: fields,
            documents: docs,
            context: store.formulaContext,
            sortOrder: .descending,
            limit: 10,
            colorByField: catField,
            colorOptions: store.resolvedOptions(for: catField)
        )
        #expect(richSeries.stats.count == 6)
        #expect(richSeries.stats.median >= richSeries.stats.minimum)
        #expect(richSeries.stats.median <= richSeries.stats.maximum)
        #expect(!richSeries.legend.isEmpty)

        let catSum = CollectionChartBuilder.buildAggregatedCategoryBuckets(
            categoryField: catField,
            options: store.resolvedOptions(for: catField),
            documents: docs,
            aggregation: .sum,
            measureField: metricField,
            context: store.formulaContext
        )
        #expect(!catSum.buckets.isEmpty)
        #expect(catSum.totalValue > 0)

        let donutSlices = CollectionChartBuilder.groupDonutSlices(
            catSum.buckets,
            maxSlices: 6,
            measureField: metricField,
            aggregation: .sum
        )
        #expect(!donutSlices.isEmpty)
        if let firstSlice = donutSlices.first {
            let hit = CollectionChartBuilder.sliceForAngle(firstSlice.value * 0.5, in: donutSlices)
            #expect(hit?.bucket == firstSlice.bucket)
        }

        if let dtField = CollectionChartBuilder.dateFields(in: fields).first {
            let quarterPoints = CollectionChartBuilder.buildRichTimeline(
                dateField: dtField,
                documents: docs,
                granularity: .quarter,
                aggregation: .sum,
                measureField: metricField,
                context: store.formulaContext
            )
            if let lastPt = quarterPoints.last, let firstPt = quarterPoints.first {
                #expect(lastPt.cumulativeValue >= firstPt.value)
            }
        }
    }

    @Test("Window & split-pane resize smoothness: step-free Search/Toolbar width curves, hysteresis-stabilized card grid reflow, and unified Gallery identity")
    func fluidWindowAndPaneResizeSmoothness() throws {
        // 1. Verify CurioGlobalSearchPill.continuousWidthSpec is strictly monotonic & step-free across 1pt increments (320...960pt)
        var previousIdeal = CurioGlobalSearchPill.continuousWidthSpec(for: 320).ideal
        for w in stride(from: CGFloat(321), through: CGFloat(960), by: 1.0) {
            let spec = CurioGlobalSearchPill.continuousWidthSpec(for: w)
            let delta = spec.ideal - previousIdeal
            // Never jumps backwards (`delta >= 0`) and never snaps discontinuously (`delta <= 1.0pt` per `1pt` of container resize!)
            #expect(delta >= -0.0001)
            #expect(delta <= 1.0)
            #expect(spec.min <= spec.ideal)
            #expect(spec.ideal == spec.max)
            previousIdeal = spec.ideal
        }

        // 2. Verify MainWorkspaceView.continuousColumnTwoToolbarWidth is C0-continuous across both rightWidth and listWidth sweeps
        var prevToolbarW = MainWorkspaceView.continuousColumnTwoToolbarWidth(
            in: 520,
            listWidth: 300,
            isSidebarVisible: true,
            hasBackButton: true
        )
        for rw in stride(from: CGFloat(521), through: CGFloat(960), by: 1.0) {
            let curW = MainWorkspaceView.continuousColumnTwoToolbarWidth(
                in: rw,
                listWidth: 300,
                isSidebarVisible: true,
                hasBackButton: true
            )
            #expect(abs(curW - prevToolbarW) <= 1.5)
            prevToolbarW = curW
        }

        // 3. Verify CurioFluidCardGridLayout hysteresis prevents 2<->3 column flicker near the 486pt boundary (`3 * 154 + 2 * 12`)
        #expect(CurioFluidCardGridLayout.resolvedColumnCount(for: 380, currentCount: nil) == 2)
        // Hovering just above 486pt (e.g. 488pt) stays at 2 columns until clearing +6pt hysteresis (492pt)
        #expect(CurioFluidCardGridLayout.resolvedColumnCount(for: 488, currentCount: 2) == 2)
        #expect(CurioFluidCardGridLayout.resolvedColumnCount(for: 493, currentCount: 2) == 3)
        // Hovering just below 486pt (e.g. 483pt) stays at 3 columns until dropping below -6pt hysteresis (480pt)
        #expect(CurioFluidCardGridLayout.resolvedColumnCount(for: 483, currentCount: 3) == 3)
        #expect(CurioFluidCardGridLayout.resolvedColumnCount(for: 479, currentCount: 3) == 2)
        #expect(CurioFluidCardGridLayout.resolvedColumnCount(for: 995, currentCount: 5) == 6)

        // 4. Host live Inline Gallery + Document Detail split workspace and sweep window sizes & Gallery open/close transitions
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-fluid-resize-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore()
        )
        _ = try store.installExampleCollections(overwriteExisting: false)

        let galleryColID = CurioExampleShowcase.inlineGalleryExampleCollectionID
        let galleryCol = try #require(store.collections.first { $0.id == galleryColID })
        store.selectCollection(galleryCol.id)
        #expect(store.isActiveCollectionInlineGallery == true)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 760),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        let hosting = NSHostingView(rootView: MainWorkspaceView(store: store))
        hosting.frame = NSRect(x: 0, y: 0, width: 1280, height: 760)
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        defer {
            window.contentView = nil
            window.orderOut(nil)
        }

        func findIdentifiedViews(id: String, in view: NSView) -> [NSView] {
            var found: [NSView] = []
            if view.identifier?.rawValue == id { found.append(view) }
            for sub in view.subviews {
                found.append(contentsOf: findIdentifiedViews(id: id, in: sub))
            }
            return found
        }

        // Full-width Gallery mounts `curio.workspace.documentList` cleanly across full rightWorkspaceWidth
        let fullWidthGalleryProbe = try #require(findIdentifiedViews(id: "curio.workspace.documentList", in: hosting).first)
        #expect(fullWidthGalleryProbe.bounds.width >= 900)

        // Open a document from Inline Gallery -> transitions into side-by-side Cards + Right Detail pane without unmounting Gallery probe!
        let firstGalleryDoc = try #require(store.visibleDocuments.first)
        store.openDocumentFromInlineGallery(firstGalleryDoc.id)
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        for testW: CGFloat in [980, 1120, 1280, 1480] {
            window.setContentSize(NSSize(width: testW, height: 760))
            hosting.frame = NSRect(x: 0, y: 0, width: testW, height: 760)
            hosting.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.04))

            let galleryProbes = findIdentifiedViews(id: "curio.workspace.documentList", in: hosting)
            #expect(galleryProbes.count == 1)
            if let gp = galleryProbes.first {
                #expect(gp.bounds.width >= CurioTopBarMetrics.listColumnMinWidth - 0.5)
            }

            let editProbes = findIdentifiedViews(id: "curio.toolbar.editButton", in: hosting)
            #expect(!editProbes.isEmpty)
            for ep in editProbes {
                #expect(abs(ep.bounds.width - 36) <= 1.5)
                #expect(abs(ep.bounds.height - 36) <= 1.5)
                let rectInWin = ep.convert(ep.bounds, to: nil)
                #expect(rectInWin.maxX <= testW + 0.5)
            }
        }

        // Return to full-width Gallery -> same `curio.workspace.documentList` pane expands smoothly back across the workspace
        store.returnToInlineGalleryGrid()
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.04))
        let regrownGalleryProbe = try #require(findIdentifiedViews(id: "curio.workspace.documentList", in: hosting).first)
        #expect(regrownGalleryProbe.bounds.width >= 1100)
    }

    @Test("Editing existing documents mounts EditDocumentSheet cleanly without workspace invalidation glitches or premature session teardown")
    func editExistingDocumentSheetPresentationAndDeferredDismiss() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-edit-existing-doc-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore()
        )
        _ = try store.installExampleCollections(overwriteExisting: false)

        let vinylCol = try #require(store.userCollections.first { $0.name == "Vinyl & Design Objects" })
        let braunDoc = try #require(store.findDocument(matching: "Braun TP 1 Portable Radio & Phono", in: vinylCol.id))
        store.selectCollection(vinylCol.id, selectingDocumentID: braunDoc.id)
        store.setInlineGalleryMode(true, for: vinylCol.id)
        store.openDocumentFromInlineGallery(braunDoc.id)

        #expect(!store.hasActiveModalSheet)

        store.beginEditDocumentSheet(for: braunDoc.id)
        let session = try #require(store.documentEditorSession)
        #expect(!session.isNewDocument)
        #expect(session.existingDocumentID == braunDoc.id)
        #expect(store.hasActiveModalSheet)

        // Render EditDocumentSheet on the existing rich document (artwork, color swatch, tags, group dimensions, currency)
        let sheetHost = NSHostingView(rootView: EditDocumentSheet(store: store, initialSession: session))
        sheetHost.frame = NSRect(x: 0, y: 0, width: 484, height: 590)
        sheetHost.layoutSubtreeIfNeeded()
        #expect(sheetHost.bounds.size == NSSize(width: 484, height: 590))

        // Saving with `clearSessionImmediately: false` persists updates while keeping session alive for smooth sheet dismiss animation
        var editedSession = session
        let fields = store.fieldsByCollection[vinylCol.id] ?? []
        let valueField = try #require(fields.first { $0.name == "Appraised Value" })
        editedSession.draftDocument.values[valueField.id] = .decimal(1925.50)

        let saved = store.commitDocumentEditorSession(editedSession, clearSessionImmediately: false)
        #expect(saved)
        #expect(store.documentEditorSession != nil)
        #expect(store.documentsByID[braunDoc.id]?.values[valueField.id]?.numericValue == 1925.50)

        store.documentEditorSession = nil
        #expect(!store.hasActiveModalSheet)
    }

    @Test("All toolbar and modal icon buttons enforce exact 1:1 circular geometry without oval stretching")
    func iconButtonsMaintainExactCircularGeometry() throws {
        func findIdentifiedView(id: String, in view: NSView) -> NSView? {
            if view.identifier?.rawValue == id { return view }
            for sub in view.subviews {
                if let hit = findIdentifiedView(id: id, in: sub) { return hit }
            }
            return nil
        }

        let probeHierarchy = HStack(spacing: 12) {
            CurioToolbarCircleButton(systemImage: "gearshape", helpText: "Settings") {}
                .background(CurioToolbarIdentifierProbe(id: "probe.toolbar.circleButton"))

            CurioToolbarCircleMenu(systemImage: "ellipsis", helpText: "Actions") {
                Button("Edit") {}
            }
            .background(CurioToolbarIdentifierProbe(id: "probe.toolbar.circleMenu"))

            Button {} label: {
                Image(systemName: "square.and.arrow.up")
                    .frame(width: 24, height: 22)
            }
            .curioGlassButton(shape: .circle)
            .background(CurioToolbarIdentifierProbe(id: "probe.modal.circleStandard"))

            Button {} label: {
                Image(systemName: "checkmark")
                    .frame(width: 22, height: 18)
            }
            .curioGlassButton(prominent: true, shape: .circle)
            .background(CurioToolbarIdentifierProbe(id: "probe.modal.circleProminent"))
        }
        .padding(20)

        let host = NSHostingView(rootView: probeHierarchy)
        host.frame = NSRect(x: 0, y: 0, width: 320, height: 100)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.03))

        let toolbarBtn = try #require(findIdentifiedView(id: "probe.toolbar.circleButton", in: host))
        #expect(abs(toolbarBtn.bounds.width - 36) <= 0.5)
        #expect(abs(toolbarBtn.bounds.height - 36) <= 0.5)
        #expect(abs(toolbarBtn.bounds.width - toolbarBtn.bounds.height) <= 0.01)

        let toolbarMenu = try #require(findIdentifiedView(id: "probe.toolbar.circleMenu", in: host))
        #expect(abs(toolbarMenu.bounds.width - 36) <= 0.5)
        #expect(abs(toolbarMenu.bounds.height - 36) <= 0.5)
        #expect(abs(toolbarMenu.bounds.width - toolbarMenu.bounds.height) <= 0.01)

        let modalStandard = try #require(findIdentifiedView(id: "probe.modal.circleStandard", in: host))
        #expect(abs(modalStandard.bounds.width - 32) <= 0.5)
        #expect(abs(modalStandard.bounds.height - 32) <= 0.5)
        #expect(abs(modalStandard.bounds.width - modalStandard.bounds.height) <= 0.01)

        let modalProminent = try #require(findIdentifiedView(id: "probe.modal.circleProminent", in: host))
        #expect(abs(modalProminent.bounds.width - 32) <= 0.5)
        #expect(abs(modalProminent.bounds.height - 32) <= 0.5)
        #expect(abs(modalProminent.bounds.width - modalProminent.bounds.height) <= 0.01)

        // Also verify inside a full MainWorkspaceView that sidebar Settings button is a standalone 36x36 circle (not a 78x36 capsule)
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-circle-workspace-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore()
        )
        let workspaceHost = NSHostingView(rootView: MainWorkspaceView(store: store))
        workspaceHost.frame = NSRect(x: 0, y: 0, width: 1220, height: 760)
        workspaceHost.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.04))

        let settingsProbe = try #require(findIdentifiedView(id: "curio.sidebar.settingsButton", in: workspaceHost))
        #expect(abs(settingsProbe.bounds.width - 36) <= 0.5)
        #expect(abs(settingsProbe.bounds.height - 36) <= 0.5)
        #expect(abs(settingsProbe.bounds.width - settingsProbe.bounds.height) <= 0.01)
    }

    @Test("Sidebar active collection highlight never blinks across document edit sheet open, save, or dismiss")
    func sidebarSelectionStaysActiveAcrossDocumentEditLifecycle() throws {
        // 1. Active main+key workspace window
        #expect(CurioWindowActiveAppearanceObserver.shouldShowActiveChrome(
            isAppActive: true,
            isMainWindow: true,
            isKeyWindow: true,
            hasAttachedSheet: false
        ))

        // 2. EditDocumentSheet begins attaching (`willBeginSheet`): parent resigns key while remaining main window with attached sheet
        #expect(CurioWindowActiveAppearanceObserver.shouldShowActiveChrome(
            isAppActive: true,
            isMainWindow: true,
            isKeyWindow: false,
            hasAttachedSheet: true
        ))

        // 3. Even on non-main window styles with an attached sheet, active chrome remains steady
        #expect(CurioWindowActiveAppearanceObserver.shouldShowActiveChrome(
            isAppActive: true,
            isMainWindow: false,
            isKeyWindow: false,
            hasAttachedSheet: true
        ))

        // 4. Sheet dismissal animation (`documentEditorSession == nil` before parent regains `keyWindow`): parent is still `isMainWindow == true`
        #expect(CurioWindowActiveAppearanceObserver.shouldShowActiveChrome(
            isAppActive: true,
            isMainWindow: true,
            isKeyWindow: false,
            hasAttachedSheet: false
        ))

        // 5. Secondary background window while another window is main+key stays dimmed
        #expect(!CurioWindowActiveAppearanceObserver.shouldShowActiveChrome(
            isAppActive: true,
            isMainWindow: false,
            isKeyWindow: false,
            hasAttachedSheet: false
        ))

        // 6. Switching away from Curio (`isAppActive == false`) dims sidebar selection cleanly
        #expect(!CurioWindowActiveAppearanceObserver.shouldShowActiveChrome(
            isAppActive: false,
            isMainWindow: true,
            isKeyWindow: true,
            hasAttachedSheet: true
        ))
    }

    @Test("Page & sidebar divider resize moves New Document button, Document Title, and Column 2 actions 1:1 with invariant spacing")
    func dividerResizeMovesTopBarControlsAndTitleInExactLockstep() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-divider-lockstep-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore()
        )
        _ = try store.installExampleCollections(overwriteExisting: false)

        let recipesCol = try #require(store.userCollections.first { $0.name == "Home & Recipes" })
        let gnocchiDoc = try #require(store.findDocument(matching: "Crispy Brown Butter Sage Gnocchi", in: recipesCol.id))
        store.selectCollection(recipesCol.id, selectingDocumentID: gnocchiDoc.id)

        let harness = LiveColumnWidthsHarness()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 760),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        let hosting = NSHostingView(rootView: HostedResizableWorkspace(store: store, harness: harness))
        hosting.frame = NSRect(x: 0, y: 0, width: 1280, height: 760)
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.04))

        defer {
            window.contentView = nil
            window.orderOut(nil)
        }

        func findIdentifiedView(id: String, in view: NSView) -> NSView? {
            if view.identifier?.rawValue == id { return view }
            for sub in view.subviews {
                if let hit = findIdentifiedView(id: id, in: sub) { return hit }
            }
            return nil
        }

        func measureToolbarLockstep() throws -> (dividerMidX: CGFloat, col2ActionsMaxX: CGFloat, composeMinX: CGFloat, composeMaxX: CGFloat, titleMinX: CGFloat) {
            let divider = try #require(findIdentifiedView(id: "curio.workspace.splitDivider", in: hosting))
            let col2Actions = try #require(findIdentifiedView(id: "curio.toolbar.collectionActionsButton", in: hosting))
            let compose = try #require(findIdentifiedView(id: "curio.toolbar.composeButton", in: hosting))
            let docTitle = try #require(findIdentifiedView(id: "curio.toolbar.documentTitle", in: hosting))

            let divRect = divider.convert(divider.bounds, to: hosting)
            let actionsRect = col2Actions.convert(col2Actions.bounds, to: hosting)
            let composeRect = compose.convert(compose.bounds, to: hosting)
            let titleRect = docTitle.convert(docTitle.bounds, to: hosting)

            return (divRect.midX, actionsRect.maxX, composeRect.minX, composeRect.maxX, titleRect.minX)
        }

        // 1. Live sweep of the page column divider (`284pt ... 500pt`) without RunLoop delay — must track 1:1 with zero spring lag
        var baseline: (dividerMidX: CGFloat, col2ActionsMaxX: CGFloat, composeMinX: CGFloat, composeMaxX: CGFloat, titleMinX: CGFloat)?
        for listW: CGFloat in [284, 308, 340, 388, 444, 500, 328] {
            harness.listWidth = listW
            hosting.layoutSubtreeIfNeeded()

            let m = try measureToolbarLockstep()
            let leftGap = m.dividerMidX - m.col2ActionsMaxX
            let rightGap = m.composeMinX - m.dividerMidX
            let titleGap = m.titleMinX - m.composeMaxX

            #expect(abs(leftGap - 12.0) <= 0.6)
            #expect(abs(rightGap - 12.0) <= 0.6)
            #expect(abs(titleGap - CurioTopBarMetrics.interGroupSpacing) <= 0.6)

            if let prev = baseline {
                let dividerDelta = m.dividerMidX - prev.dividerMidX
                let composeDelta = m.composeMinX - prev.composeMinX
                let titleDelta = m.titleMinX - prev.titleMinX
                let actionsDelta = m.col2ActionsMaxX - prev.col2ActionsMaxX

                #expect(abs(composeDelta - dividerDelta) <= 0.5)
                #expect(abs(titleDelta - dividerDelta) <= 0.5)
                #expect(abs(actionsDelta - dividerDelta) <= 0.5)
            }
            baseline = m
        }

        // 2. Live sweep of the sidebar ("tabs") divider (`248pt ... 360pt`) — page divider, New Document button, and Title move together 1:1
        baseline = nil
        for sideW: CGFloat in [248, 276, 312, 352, 268] {
            harness.sidebarWidth = sideW
            hosting.layoutSubtreeIfNeeded()

            let m = try measureToolbarLockstep()
            #expect(abs((m.composeMinX - m.dividerMidX) - 12.0) <= 0.6)
            #expect(abs((m.titleMinX - m.composeMaxX) - CurioTopBarMetrics.interGroupSpacing) <= 0.6)

            if let prev = baseline {
                let dividerDelta = m.dividerMidX - prev.dividerMidX
                #expect(abs((m.composeMinX - prev.composeMinX) - dividerDelta) <= 0.5)
                #expect(abs((m.titleMinX - prev.titleMinX) - dividerDelta) <= 0.5)
            }
            baseline = m
        }

        // 3. Verify identical 1:1 lockstep in Inline Gallery + Detail split mode (`284pt ... 560pt`)
        let galleryCol = try #require(store.collections.first { $0.id == CurioExampleShowcase.inlineGalleryExampleCollectionID })
        store.selectCollection(galleryCol.id)
        let firstGalleryDoc = try #require(store.visibleDocuments.first)
        store.openDocumentFromInlineGallery(firstGalleryDoc.id)
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.03))

        baseline = nil
        for galW: CGFloat in [284, 348, 420, 500] {
            harness.galleryWidth = galW
            hosting.layoutSubtreeIfNeeded()

            let m = try measureToolbarLockstep()
            #expect(abs((m.composeMinX - m.dividerMidX) - 12.0) <= 0.6)
            #expect(abs((m.titleMinX - m.composeMaxX) - CurioTopBarMetrics.interGroupSpacing) <= 0.6)

            if let prev = baseline {
                let dividerDelta = m.dividerMidX - prev.dividerMidX
                #expect(abs((m.composeMinX - prev.composeMinX) - dividerDelta) <= 0.5)
                #expect(abs((m.titleMinX - prev.titleMinX) - dividerDelta) <= 0.5)
            }
            baseline = m
        }
    }

    @Test("Design System 4pt spacing scale, unified 52pt sheet header, flexible sheet bounds, and WCAG swatch foreground contrast")
    func designSystem4ptGridFlexibleSheetsAndWCAGContrast() throws {
        // 1. 4pt base spacing scale & unified 52pt modal header invariants
        let spacingTokens: [CGFloat] = [
            CurioSpacing.xxs,
            CurioSpacing.xs,
            CurioSpacing.sm,
            CurioSpacing.md,
            CurioSpacing.lg,
            CurioSpacing.xl,
            CurioSpacing.xxl,
            CurioSpacing.sheetHeaderHeight
        ]
        #expect(CurioSpacing.sheetHeaderHeight == 52)
        for token in spacingTokens {
            #expect(token.truncatingRemainder(dividingBy: 4) == 0)
        }

        // 2. CurioFormMetrics align cleanly to the 4pt grid
        let formTokens: [CGFloat] = [
            CurioFormMetrics.sheetHorizontalPadding,
            CurioFormMetrics.cardSpacing,
            CurioFormMetrics.rowLeadingPadding,
            CurioFormMetrics.rowTrailingPadding,
            CurioFormMetrics.switchTrailingPadding,
            CurioFormMetrics.rowVerticalPadding,
            CurioFormMetrics.rowMinHeight
        ]
        for token in formTokens {
            #expect(token.truncatingRemainder(dividingBy: 4) == 0)
        }

        // 3. Luminance-aware accessible foregrounds guarantee WCAG contrast across all palette swatches in Light & Dark Mode
        func relativeLuminance(_ color: NSColor) -> Double {
            let rgb = color.usingColorSpace(.sRGB) ?? color
            func lin(_ c: CGFloat) -> Double {
                let v = Double(c)
                return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * lin(rgb.redComponent) + 0.7152 * lin(rgb.greenComponent) + 0.0722 * lin(rgb.blueComponent)
        }
        func contrastRatio(_ l1: Double, _ l2: Double) -> Double {
            let hi = max(l1, l2)
            let lo = min(l1, l2)
            return (hi + 0.05) / (lo + 0.05)
        }

        let lightCardLum = 1.0 // #FFFFFF grouped card surface
        let darkCardLum = relativeLuminance(NSColor(srgbRed: 0.145, green: 0.150, blue: 0.176, alpha: 1))
        for swatch in CurioColorPalette.collectionSwatches {
            let lightFg = NSColor(Color.curioAccessibleForeground(hex: swatch.hex, colorScheme: .light))
            let darkFg = NSColor(Color.curioAccessibleForeground(hex: swatch.hex, colorScheme: .dark))
            #expect(contrastRatio(relativeLuminance(lightFg), lightCardLum) >= 3.2)
            #expect(contrastRatio(relativeLuminance(darkFg), darkCardLum) >= 3.2)
        }

        // 4. Flexible modal sheet frame shrinks gracefully to compact bounds without overflowing smaller viewports
        let probeSheet = VStack(spacing: 0) {
            Text("Flexible Sheet Header")
                .font(CurioTypography.sheetTitle)
                .frame(height: CurioSpacing.sheetHeaderHeight)
            Spacer(minLength: 0)
        }
        .curioFlexibleSheetFrame(idealWidth: 520, idealHeight: 500)

        let compactHost = NSHostingView(rootView: probeSheet)
        compactHost.frame = NSRect(x: 0, y: 0, width: 416, height: 390)
        compactHost.layoutSubtreeIfNeeded()
        #expect(compactHost.bounds.width == 416)
        #expect(compactHost.bounds.height == 390)
    }

    @Test("Security Audit Batch D: App Lock dismisses every transient modal sheet & inline edit session, and credential clipboard helpers set ConcealedType")
    func securityAuditModalScrubbingAndConcealedClipboard() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-sec-batch-d-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore()
        )
        defer { store.close() }

        let col = try #require(store.collections.first)
        store.selectCollection(col.id)
        store.beginNewDocumentSheet(in: col.id)
        store.showCommandPaletteSheet = true
        store.showQuickRecipesSheet = true
        store.showNotebookEditorSheet = true
        store.editingNotebookSheetTarget = col
        store.showVaultPassphraseUnlockSheet = true
        store.showEncryptedRestorePromptSheet = true
        store.pendingEncryptedRestoreData = Data([0x01, 0x02])
        store.webImageSearchRequest = WebImageFieldSearchRequest(docID: UUID(), fieldID: UUID(), initialQuery: "Test")
        #expect(store.hasActiveModalSheet == true)

        store.lockAppNow()
        #expect(store.isAppLocked == true)
        #expect(store.hasActiveModalSheet == false)
        #expect(store.inlineDocumentEditSession == nil)
        #expect(store.pendingEncryptedRestoreData == nil)
        #expect(store.editingNotebookSheetTarget == nil)

        // Verify ConcealedClipboard and CurioBarcodeClipboardHelper mark credential payloads with ConcealedType + TransientType
        let concealedType = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
        let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

        ConcealedClipboard.copySecret("curio-test-secret-token", autoExpireSeconds: 0)
        #expect(NSPasteboard.general.types?.contains(concealedType) == true)
        #expect(NSPasteboard.general.types?.contains(transientType) == true)

        CurioBarcodeClipboardHelper.copyText("9780441172719")
        #expect(NSPasteboard.general.types?.contains(concealedType) == false)

        CurioBarcodeClipboardHelper.copyText("WIFI:T:WPA;S:StudioNet;P:UltraSecretPass123;;")
        #expect(NSPasteboard.general.types?.contains(concealedType) == true)
        #expect(NSPasteboard.general.types?.contains(transientType) == true)
        NSPasteboard.general.clearContents()
    }
}

@Observable
@MainActor
private final class LiveColumnWidthsHarness {
    var sidebarWidth: CGFloat = CurioTopBarMetrics.sidebarWidth
    var listWidth: CGFloat = CurioTopBarMetrics.listColumnDefaultWidth
    var galleryWidth: CGFloat = 396
}

private struct HostedResizableWorkspace: View {
    let store: WorkspaceStore
    @Bindable var harness: LiveColumnWidthsHarness

    var body: some View {
        MainWorkspaceView(
            store: store,
            sidebarWidthBinding: $harness.sidebarWidth,
            listWidthBinding: $harness.listWidth,
            galleryWidthBinding: $harness.galleryWidth
        )
    }
}

@Suite("Curio Workspace Stress & Break-UI Harness")
@MainActor
struct CurioWorkspaceStressAndBreakUITests {

    @Test("Break-UI debug fixtures (Empty, 1-Item, Worst-Case Strings/Tags/URLs) render across compact 740pt & wide 1480pt viewports in Light & Dark modes")
    func breakUIDatasetFixturesAndViewportSweep() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-breakui-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let memSecrets = InMemorySecretStore()
        let proStore = CurioProStore(channel: .appStore, secretStore: memSecrets, testingOverrideUnlocked: true)
        let store = try WorkspaceStore(storageRootURL: tempRoot, secretStore: memSecrets, proStore: proStore)
        defer { store.close() }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1220, height: 760),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        defer {
            window.contentView = nil
            window.orderOut(nil)
        }

        for mode in [CurioDebugDatasetMode.emptyState, .singleItem, .worstCaseValues] {
            try CurioDebugDatasetSeeder.apply(mode, to: store)

            for scheme in [ColorScheme.light, .dark] {
                for viewportSize in [NSSize(width: 740, height: 520), NSSize(width: 1480, height: 900)] {
                    let host = NSHostingView(
                        rootView: MainWorkspaceView(store: store)
                            .environment(\.colorScheme, scheme)
                    )
                    host.frame = NSRect(origin: .zero, size: viewportSize)
                    window.setContentSize(viewportSize)
                    window.contentView = host
                    host.layoutSubtreeIfNeeded()
                    #expect(host.bounds.size == viewportSize)
                }
            }
        }

        // Also mount CollectionChartsView and inline Table workspace on the Worst-Case dataset
        store.setInlineWorkspaceMode(.table)
        let explorerHost = NSHostingView(rootView: MainWorkspaceView(store: store))
        explorerHost.frame = NSRect(x: 0, y: 0, width: 960, height: 610)
        explorerHost.layoutSubtreeIfNeeded()
        #expect(explorerHost.bounds.width == 960)
        store.setInlineWorkspaceMode(.list)

        let chartsHost = NSHostingView(rootView: CollectionChartsView(store: store))
        chartsHost.frame = NSRect(x: 0, y: 0, width: 960, height: 610)
        chartsHost.layoutSubtreeIfNeeded()
        #expect(chartsHost.bounds.width == 960)
    }

    @Test("WorkspaceStore search, sort, Gallery layout & Chart aggregation stress on 400 populated records")
    func workspaceHighCountFilterSortAndGalleryStress() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-workspace-400-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let memSecrets = InMemorySecretStore()
        let proStore = CurioProStore(channel: .appStore, secretStore: memSecrets, testingOverrideUnlocked: true)
        let store = try WorkspaceStore(storageRootURL: tempRoot, secretStore: memSecrets, proStore: proStore)
        defer { store.close() }

        for existing in store.collections {
            try store.database.deleteCollection(id: existing.id)
        }

        let col = CollectionSchema(name: "Gallery & Filter Stress", iconName: "square.grid.2x2.fill", showSummaryRibbon: true)
        let titleF = FieldDefinition(collectionID: col.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let priceF = FieldDefinition(collectionID: col.id, name: "Price", kind: .currency, sortOrder: 1, showInTable: true, showInCard: true)
        let catF = FieldDefinition(collectionID: col.id, name: "Category", kind: .select, sortOrder: 2, showInTable: true, showInCard: true)
        let fields = [titleF, priceF, catF]

        var docs: [DocumentRecord] = []
        docs.reserveCapacity(400)
        let cats = ["Hardware", "Software", "Services", "Archival"]
        for i in 0..<400 {
            var vals: [UUID: FieldValue] = [:]
            vals[titleF.id] = .text("Asset #\(String(format: "%04d", i))")
            vals[priceF.id] = .decimal(Double((i % 80) + 1) * 25.0)
            vals[catF.id] = .select(cats[i % cats.count])
            docs.append(DocumentRecord(collectionID: col.id, isFavorite: i.isMultiple(of: 25), values: vals))
        }

        try store.importWorkspaceArchive(
            CurioWorkspaceArchive(collections: [col], picklists: [], fields: fields, savedViews: [], documents: docs)
        )
        store.selectCollection(col.id)
        #expect(store.visibleDocuments.count == 400)

        let queryStart = ContinuousClock.now
        store.searchQuery = "0250"
        let filtered = store.visibleDocuments
        store.searchQuery = ""
        let queryElapsed = ContinuousClock.now - queryStart
        #expect(filtered.count == 1)
        #expect(queryElapsed < .milliseconds(500))

        store.setInlineGalleryMode(true, for: col.id)
        let galleryHost = NSHostingView(rootView: MainWorkspaceView(store: store))
        galleryHost.frame = NSRect(x: 0, y: 0, width: 1280, height: 760)
        galleryHost.layoutSubtreeIfNeeded()
        #expect(galleryHost.bounds.width == 1280)
    }

    @Test("Known Vault Isolation Issues: Plaintext backup exfiltration, cross-collection formula leak, and unprotect data wipe")
    func vaultIsolationAndUnprotectDataLossRegressions() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-vault-isolation-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let memSecrets = InMemorySecretStore()
        let store = try WorkspaceStore(storageRootURL: tempRoot, secretStore: memSecrets)
        defer { store.close() }
        _ = try store.vaultKeyManager.resolveOrCreateActiveKey()

        let lockedCol = CollectionSchema(name: "Classified Vault", isLocked: true)
        let secretTitleF = FieldDefinition(collectionID: lockedCol.id, name: "Entry", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let secretNoteF = FieldDefinition(collectionID: lockedCol.id, name: "ClassifiedNote", kind: .text, sortOrder: 1)

        let publicCol = CollectionSchema(name: "Public Index", isLocked: false)
        let pubTitleF = FieldDefinition(collectionID: publicCol.id, name: "Item", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let refF = FieldDefinition(
            collectionID: publicCol.id,
            name: "VaultLink",
            kind: .documentReference,
            sortOrder: 1,
            configuration: FieldConfiguration(targetCollectionID: lockedCol.id)
        )
        let leakFormulaF = FieldDefinition(
            collectionID: publicCol.id,
            name: "LeakedSecret",
            kind: .formula,
            sortOrder: 2,
            configuration: FieldConfiguration(formulaExpression: "{VaultLink.ClassifiedNote}")
        )

        let canary = "TOP-SECRET-VAULT-CANARY-77419"
        let lockedDoc = DocumentRecord(
            collectionID: lockedCol.id,
            values: [secretTitleF.id: .text("Classified Doc"), secretNoteF.id: .text(canary)]
        )
        let publicDoc = DocumentRecord(
            collectionID: publicCol.id,
            values: [pubTitleF.id: .text("Public Pointer"), refF.id: .documentRef(lockedDoc.id)]
        )

        try store.database.upsertCollection(lockedCol)
        try store.database.upsertField(secretTitleF)
        try store.database.upsertField(secretNoteF)
        try store.database.upsertDocument(lockedDoc, collectionFields: [secretTitleF, secretNoteF], collectionIsLocked: true)

        try store.database.upsertCollection(publicCol)
        try store.database.upsertField(pubTitleF)
        try store.database.upsertField(refF)
        try store.database.upsertField(leakFormulaF)
        try store.database.upsertDocument(publicDoc, collectionFields: [pubTitleF, refF, leakFormulaF], collectionIsLocked: false)

        try store.reloadFromDatabase()
        store.lockAllProtectedCollections()
        #expect(store.isCollectionUnlocked(lockedCol) == false)

        // 1. Plaintext JSON backup export while locked redacts locked collections and never leaks `canary`
        let backupJSON = String(decoding: try store.exportFullWorkspaceArchiveData(), as: UTF8.self)
        #expect(!backupJSON.contains(canary))

        // 2. Cross-collection formula on an unlocked collection never reads `canary` from the locked collection while locked
        let hydratedPub = try #require(store.documentsByID[publicDoc.id])
        let leakedVal = FormulaAndSummaryEngine.evaluateField(leakFormulaF, for: hydratedPub, in: store.formulaContext).stringValue
        #expect(leakedVal != canary)

        // 3. Enabling RAM-only passphrase mode, locking session (`isVaultKeyAvailable == false`), and attempting `isLocked = false` preserves encrypted values!
        try store.vaultKeyManager.enableRAMOnlyPassphrase("Strong-Vault-Passphrase-99!", iterations: 10_000)
        store.lockAllProtectedCollections()
        try store.reloadFromDatabase()
        #expect(store.vaultKeyManager.isVaultKeyAvailable == false)

        var unprotected = lockedCol
        unprotected.isLocked = false
        store.updateCollection(unprotected)
        #expect(store.collections.first(where: { $0.id == lockedCol.id })?.isLocked == true)

        try store.unlockVaultWithPassphraseOrKey("Strong-Vault-Passphrase-99!")
        let afterUnprotect = store.documentsByID[lockedDoc.id]?.values[secretNoteF.id]?.stringValue
        #expect(afterUnprotect == canary)
    }

    @Test("CurioProStore defaults strictly to App Store IAP channel, rejects unverified Keychain blobs on cold launch, and respects Offline Mode")
    func proStoreOfflineGateAndColdStartStoreKitCache() async throws {
        let memSecrets = InMemorySecretStore()
        #expect(CurioDistributionChannel.current == .appStore)

        // Spoofed/unsigned JWT blobs in Keychain must NEVER auto-unlock CurioProStore on cold launch ([C-2] regression)
        let headerB64 = Data("{\"alg\":\"ES256\"}".utf8).base64EncodedString()
        let payloadB64 = Data("{\"productId\":\"com.curiodb.app.pro.lifetime\",\"originalTransactionId\":\"420001\"}".utf8).base64EncodedString()
        let sigB64 = Data(repeating: 0xAB, count: 64).base64EncodedString()
        try memSecrets.writeData(Data("\(headerB64).\(payloadB64).\(sigB64)".utf8), account: SecretFieldCipher.workerProAuthAccount)

        let coldAppStorePro = CurioProStore(channel: .appStore, secretStore: memSecrets)
        #expect(coldAppStorePro.isProUnlocked == false)
        #expect(coldAppStorePro.storeKitTransactionID == nil)

        let prevOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        CurioPrivacyPolicy.shared.isOfflineModeEnabled = true
        defer { CurioPrivacyPolicy.shared.isOfflineModeEnabled = prevOffline }
        await coldAppStorePro.refreshStoreKitState(forceProductFetch: false)
        #expect(coldAppStorePro.lifetimeProduct == nil)
    }

    @Test("curio://add without URL token presents pre-filled Draft Sheet instead of silent DB write, blocks .secret fields, and ignores curio-pair / seed-examples")
    func deepLinkSecurityDraftPreviewAndPairingGuard() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-deeplink-sec-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let memSecrets = InMemorySecretStore()
        let store = try WorkspaceStore(storageRootURL: tempRoot, secretStore: memSecrets)
        defer { store.close() }
        let col = try #require(store.createBlankCollection(name: "Logins", iconName: "key.fill", accentHex: "#007AFF"))
        let secretField = FieldDefinition(collectionID: col.id, name: "Password", kind: .secret, sortOrder: 1)
        store.saveField(secretField)

        // 1. Untokenized curio://add opens New Document Draft Sheet without writing silently to SQLite (and strips .secret values)
        let untokenizedURL = try #require(URL(string: "curio://add?collection=Logins&title=Untokenized%20Entry&Password=InjectedSecret"))
        store.handleIncomingURL(untokenizedURL)
        #expect(store.findDocument(matching: "Untokenized Entry", in: col.id) == nil)
        let draftSession = try #require(store.documentEditorSession)
        #expect(draftSession.isNewDocument == true)
        #expect(draftSession.draftDocument.values[secretField.id] == nil)
        store.documentEditorSession = nil

        // 2. Tokenized curio://add creates headlessly while still blocking .secret fields
        let validToken = store.ensureURLAutomationToken()
        let tokenizedURL = try #require(
            URL(string: "curio://add?collection=Logins&title=Tokenized%20Entry&Password=InjectedSecret&token=\(validToken)")
        )
        store.handleIncomingURL(tokenizedURL)
        let created = try #require(store.findDocument(matching: "Tokenized Entry", in: col.id))
        #expect(created.values[secretField.id] == nil)

        // 3. curio-pair:// and curio://seed-examples are ignored by OS URL handler
        let beforeColCount = store.collections.count
        store.handleIncomingURL(try #require(URL(string: "curio://seed-examples")))
        store.handleIncomingURL(try #require(URL(string: "curio-pair://v1?session=fake")))
        #expect(store.collections.count == beforeColCount)
        #expect(store.syncKeyring.trustedPeers.isEmpty)
    }

    @Test("1,284-item High-Volume dataset mounts Gallery, Table & Charts lazily and caps BarMark plot textures to Top-50 + Other")
    func highVolume1284DatasetLazyMountAndChartTextureCap() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-1284-lazy-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let memSecrets = InMemorySecretStore()
        let proStore = CurioProStore(channel: .appStore, secretStore: memSecrets, testingOverrideUnlocked: true)
        let store = try WorkspaceStore(storageRootURL: tempRoot, secretStore: memSecrets, proStore: proStore)
        defer { store.close() }

        try CurioDebugDatasetSeeder.apply(.largeVolume1284, to: store)
        #expect(store.visibleDocuments.count == 1_284)

        let col = try #require(store.activeCollection)
        let fields = store.activeFields
        let numField = try #require(CollectionChartBuilder.numericFields(in: fields).first)

        // 1. ChartMetricItemLimit.all caps plotted bars to Top-50 + "Other" (51 bars) while stats count all 1,284 items
        let allSeries = CollectionChartBuilder.buildRichMetricSeries(
            field: numField,
            allFields: fields,
            documents: store.visibleDocuments,
            context: store.formulaContext,
            sortOrder: .descending,
            limit: ChartMetricItemLimit.all.rawValue
        )
        #expect(allSeries.stats.count == 1_284)
        #expect(allSeries.bars.count == 51)
        #expect(allSeries.bars.last?.id == CollectionChartBuilder.otherTailSyntheticID)

        // 2. Plot geometry never exceeds Metal's 16,384px texture limit (<= 8,000pt at 2x Retina)
        let cappedMetrics = CollectionChartBuilder.slotMetrics(itemCount: 1_284, availableCardWidth: 960)
        #expect(cappedMetrics.plotWidth <= CollectionChartBuilder.maxSafePlotWidth)

        // 3. Mount Gallery, Table, and Charts on the 1,284-item dataset cleanly
        store.setInlineGalleryMode(true, for: col.id)
        let galleryHost = NSHostingView(rootView: MainWorkspaceView(store: store))
        galleryHost.frame = NSRect(x: 0, y: 0, width: 1280, height: 760)
        galleryHost.layoutSubtreeIfNeeded()
        #expect(galleryHost.bounds.width == 1280)

        store.activeLayout = .table
        let tableHost = NSHostingView(rootView: MainWorkspaceView(store: store))
        tableHost.frame = NSRect(x: 0, y: 0, width: 960, height: 610)
        tableHost.layoutSubtreeIfNeeded()
        #expect(tableHost.bounds.width == 960)

        let chartsHost = NSHostingView(rootView: CollectionChartsView(store: store))
        chartsHost.frame = NSRect(x: 0, y: 0, width: 960, height: 610)
        chartsHost.layoutSubtreeIfNeeded()
        #expect(chartsHost.bounds.width == 960)
    }

    @Test("In-place Detail editing (⌘E) edits inside Detail Pane without opening modal sheet and clamps narrow 280pt/320pt Break-UI layouts")
    func inPlaceDetailEditingAndNarrowBreakUILayout() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-inline-edit-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let memSecrets = InMemorySecretStore()
        let proStore = CurioProStore(channel: .appStore, secretStore: memSecrets, testingOverrideUnlocked: true)
        let store = try WorkspaceStore(storageRootURL: tempRoot, secretStore: memSecrets, proStore: proStore)
        defer { store.close() }

        try CurioDebugDatasetSeeder.apply(.worstCaseValues, to: store)
        let col = try #require(store.activeCollection)
        let targetDoc = try #require(store.visibleDocuments.first)
        let titleField = try #require(store.activeFields.first { $0.isPrimaryTitle })

        // 1. Read-only narrow 280pt & 320pt layout (90-char hyphenated tags, 130-char URLs/emails, 32-line codeBlock)
        store.selectedDocumentIDs = [targetDoc.id]
        store.isInspectorVisible = true
        let readHost280 = NSHostingView(rootView: DocumentDetailColumnView(store: store).frame(width: 280, height: 640))
        readHost280.frame = NSRect(x: 0, y: 0, width: 280, height: 640)
        readHost280.layoutSubtreeIfNeeded()
        #expect(readHost280.bounds.width == 280)

        // 2. Clicking Edit (⌘E) enters in-place Detail editing without opening a modal sheet
        store.beginInlineDocumentEditing(for: targetDoc.id)
        #expect(store.inlineDocumentEditSession?.existingDocumentID == targetDoc.id)
        #expect(store.documentEditorSession == nil)

        let editHost320 = NSHostingView(rootView: DocumentDetailColumnView(store: store).frame(width: 320, height: 640))
        editHost320.frame = NSRect(x: 0, y: 0, width: 320, height: 640)
        editHost320.layoutSubtreeIfNeeded()
        #expect(editHost320.bounds.width == 320)

        // 3. Committing inline edit saves changes and exits inline editing; ⌘N still opens creation sheet
        var editedSession = try #require(store.inlineDocumentEditSession)
        editedSession.draftDocument.values[titleField.id] = .text("Updated Inline Title")
        #expect(store.commitDocumentEditorSession(editedSession, clearSessionImmediately: false))
        store.cancelInlineDocumentEdit()
        #expect(store.inlineDocumentEditSession == nil)
        #expect(store.documentsByID[targetDoc.id]?.values[titleField.id]?.stringValue == "Updated Inline Title")

        store.beginNewDocumentSheet(in: col.id)
        #expect(store.documentEditorSession?.isNewDocument == true)
        store.documentEditorSession = nil
    }

    @Test("All 6 inline workspace modes (List, Gallery, Table, Board, Calendar, Dashboard) switch cleanly, clamp Table/Board scroll elasticity, and present Charts as a modal sheet")
    func inlineWorkspaceModesCycleAndSplitInspectorSelection() throws {
        func findNSScrollViews(in root: NSView) -> [NSScrollView] {
            var found: [NSScrollView] = []
            if let sv = root as? NSScrollView {
                found.append(sv)
            }
            for sub in root.subviews {
                found.append(contentsOf: findNSScrollViews(in: sub))
            }
            return found
        }

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-inline-modes-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let memSecrets = InMemorySecretStore()
        let proStore = CurioProStore(channel: .appStore, secretStore: memSecrets, testingOverrideUnlocked: true)
        let store = try WorkspaceStore(storageRootURL: tempRoot, secretStore: memSecrets, proStore: proStore)
        defer { store.close() }

        _ = try store.installExampleCollections(overwriteExisting: false)
        let subsCol = try #require(store.collections.first { $0.name == "Subscriptions & Bills" })
        store.selectCollection(subsCol.id)
        #expect(store.activeInlineMode == .list)
        let firstDoc = try #require(store.visibleDocuments.first)

        #expect(WorkspaceInlineMode.allCases == [.list, .gallery, .table, .kanban, .calendar, .dashboard])

        for mode in WorkspaceInlineMode.allCases {
            store.returnToInlineGalleryGrid()
            store.setInlineWorkspaceMode(mode, for: subsCol.id)
            #expect(store.activeInlineMode == mode)
            #expect(!store.hasActiveModalSheet)

            for width: CGFloat in [740, 1480] {
                let win = NSWindow(
                    contentRect: NSRect(x: 0, y: 0, width: width, height: 760),
                    styleMask: [.titled, .resizable, .fullSizeContentView],
                    backing: .buffered,
                    defer: false
                )
                win.isReleasedWhenClosed = false
                let host = NSHostingView(rootView: MainWorkspaceView(store: store))
                host.frame = NSRect(x: 0, y: 0, width: width, height: 760)
                win.contentView = host
                host.layoutSubtreeIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
                defer {
                    win.contentView = nil
                    win.orderOut(nil)
                }
                #expect(host.bounds.width == width)

                if mode == .table || mode == .kanban {
                    let scrollViews = findNSScrollViews(in: host)
                    #expect(!scrollViews.isEmpty)
                    #expect(scrollViews.contains { $0.verticalScrollElasticity == .none || $0.horizontalScrollElasticity == .none })
                }
            }

            if mode == .table || mode == .kanban {
                store.openDocumentFromInlineGallery(firstDoc.id)
                #expect(store.isInspectorVisible == true)
                #expect(store.primarySelectedDocument?.id == firstDoc.id)
            }
        }

        // Charts opens as a dedicated modal sheet rather than an inline workspace mode
        store.showChartsSheet = true
        #expect(store.hasActiveModalSheet == true)
        let modalChartsHost = NSHostingView(rootView: CollectionChartsSheet(store: store))
        modalChartsHost.frame = NSRect(x: 0, y: 0, width: 960, height: 660)
        modalChartsHost.layoutSubtreeIfNeeded()
        #expect(modalChartsHost.bounds.width == 960)
        store.showChartsSheet = false
        #expect(store.hasActiveModalSheet == false)
    }

    @Test("Destructive impact counts, Undo Delete banner, QuickRecipesSheet initial kind, and A -> B -> A sub-collection cycle guard")
    func destructiveSafeguardsUndoBannerAndSubcollectionCycleGuard() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-safeguards-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let memSecrets = InMemorySecretStore()
        let proStore = CurioProStore(channel: .appStore, secretStore: memSecrets, testingOverrideUnlocked: true)
        let store = try WorkspaceStore(storageRootURL: tempRoot, secretStore: memSecrets, proStore: proStore)
        defer { store.close() }

        _ = try store.installExampleCollections(overwriteExisting: false)

        // 1. Sub-collection A -> B -> A cycle is rejected at core store layer
        let parentCol = try #require(store.createBlankCollection(name: "Parent A"))
        let childCol = try #require(store.createBlankCollection(name: "Child B", parentID: parentCol.id))
        #expect(store.coreStore.isDescendantCollection(childCol.id, of: parentCol.id) == true)
        var cyclicParent = parentCol
        cyclicParent.parentID = childCol.id
        #expect(throws: Error.self) {
            try store.coreStore.updateCollection(cyclicParent)
        }

        // 2. Destructive impact prompt counts documents + sub-collections accurately
        _ = store.createDocument(in: parentCol.id)
        _ = store.createDocument(in: childCol.id)
        let colCounts = CurioDestructiveImpact.collectionDeletionCounts(collectionID: parentCol.id, in: store.coreStore)
        #expect(colCounts.subcollections == 1)
        #expect(colCounts.documents == 2)
        store.requestDeleteCollectionConfirmation(parentCol.id)
        #expect(store.pendingConfirmationPrompt?.message.contains("2 documents and 1 sub-collection") == true)
        store.pendingConfirmationPrompt = nil

        // 3. Field & Shared List impact counts
        let subsCol = try #require(store.collections.first { $0.name == "Subscriptions & Bills" })
        let subsFields = store.fieldsByCollection[subsCol.id] ?? []
        let costField = try #require(subsFields.first { $0.kind == .currency })
        let populated = CurioDestructiveImpact.fieldPopulatedValueCount(
            fieldID: costField.id,
            collectionID: subsCol.id,
            in: store.coreStore
        )
        #expect(populated > 0)
        if let list = store.picklists.first {
            let refs = CurioDestructiveImpact.picklistReferencingFieldCount(picklistID: list.id, in: store.coreStore)
            #expect(refs >= 1)
        }

        // 4. Document deletion triggers Undo Delete banner and undoLastDelete restores it
        store.selectCollection(subsCol.id)
        let docToDelete = try #require(store.visibleDocuments.first)
        store.deleteDocuments(ids: [docToDelete.id])
        #expect(store.showUndoDeleteBanner == true)
        #expect(store.documentsByID[docToDelete.id] == nil)
        store.undoLastDelete()
        #expect(store.showUndoDeleteBanner == false)
        #expect(store.documentsByID[docToDelete.id] != nil)

        // 5. QuickRecipesSheet honors initial kind and source document
        store.openQuickRecipesSheet(kind: .subscriptionQuickAdd, sourceDocumentID: docToDelete.id)
        #expect(store.quickRecipesInitialKind == .subscriptionQuickAdd)
        #expect(store.quickRecipesSourceDocumentID == docToDelete.id)
        let recipeHost = NSHostingView(rootView: QuickRecipesSheet(store: store))
        recipeHost.frame = NSRect(x: 0, y: 0, width: 520, height: 480)
        recipeHost.layoutSubtreeIfNeeded()
        #expect(recipeHost.bounds.width == 520)
        store.showQuickRecipesSheet = false
    }

    @Test("WCAG 2.1 AA foreground contrast (>= 4.5:1), human color names, Tab focus in PassiveSearchNSTextField, and RTL layout")
    func wcagContrastColorNamesKeyboardSearchFocusAndRTLLayout() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-a11y-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let memSecrets = InMemorySecretStore()
        let proStore = CurioProStore(channel: .appStore, secretStore: memSecrets, testingOverrideUnlocked: true)
        let store = try WorkspaceStore(storageRootURL: tempRoot, secretStore: memSecrets, proStore: proStore)
        defer { store.close() }

        // 1. Every palette swatch (including Yellow #FFCC00 & Teal #00C7BE) achieves >= 4.5:1 WCAG AA contrast in Light & Dark Mode
        for swatch in CurioColorPalette.collectionSwatches {
            #expect(!CurioColorAccessibility.colorName(forHex: swatch.hex).hasPrefix("Color #"))
            let lightRGB = CurioColorAccessibility.accessibleForegroundRGB(forHex: swatch.hex, colorScheme: .light)
            let lightLum = CurioColorAccessibility.relativeLuminance(r: lightRGB.r, g: lightRGB.g, b: lightRGB.b)
            let lightContrast = CurioColorAccessibility.contrastRatio(luminanceA: 1.0, luminanceB: lightLum)
            #expect(lightContrast >= 4.5)

            let darkRGB = CurioColorAccessibility.accessibleForegroundRGB(forHex: swatch.hex, colorScheme: .dark)
            let darkLum = CurioColorAccessibility.relativeLuminance(r: darkRGB.r, g: darkRGB.g, b: darkRGB.b)
            let darkBgLum = CurioColorAccessibility.relativeLuminance(r: 28.0 / 255.0, g: 28.0 / 255.0, b: 30.0 / 255.0)
            let darkContrast = CurioColorAccessibility.contrastRatio(luminanceA: darkLum, luminanceB: darkBgLum)
            #expect(darkContrast >= 4.5)
        }

        // 2. PassiveSearchNSTextField does not steal cold-mount focus, yet accepts firstResponder when focused in an NSWindow
        let testWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 80),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let searchTF = PassiveSearchNSTextField(frame: NSRect(x: 10, y: 10, width: 200, height: 28))
        testWindow.contentView?.addSubview(searchTF)
        #expect(searchTF.focusRingType == .default)
        #expect(searchTF.acceptsFirstResponder == false)
        searchTF.allowProgrammaticFocus = true
        #expect(testWindow.makeFirstResponder(searchTF) == true)

        // 3. RTL layoutDirection (.rightToLeft) & Reduce Motion mount MainWorkspaceView cleanly at 740pt & 1280pt
        for width: CGFloat in [740, 1280] {
            let rtlHost = NSHostingView(
                rootView: MainWorkspaceView(store: store)
                    .environment(\.layoutDirection, .rightToLeft)
            )
            rtlHost.frame = NSRect(x: 0, y: 0, width: width, height: 760)
            rtlHost.layoutSubtreeIfNeeded()
            #expect(rtlHost.bounds.width == width)
        }
    }

    @Test("Gallery cards & masonry grid reflow cleanly on item selection without overflowing horizontally at any split width")
    func gallerySelectionMasonryReflowStaysStrictlyInBounds() throws {
        func collectIdentifiedViews(prefix: String, in view: NSView) -> [NSView] {
            var matches: [NSView] = []
            if let raw = view.identifier?.rawValue, raw.hasPrefix(prefix) {
                matches.append(view)
            }
            for sub in view.subviews {
                matches.append(contentsOf: collectIdentifiedViews(prefix: prefix, in: sub))
            }
            return matches
        }

        // 1. Verify CurioAdaptiveCardsGridHost inside a vertical ScrollView shrinks from 920pt -> 372pt -> 260pt -> 212pt
        //    with 100% of cards staying strictly inside the container width (zero horizontal overflow).
        let heights: [CGFloat] = [132, 168, 124, 152, 132, 168, 140, 128]
        for targetW: CGFloat in [920, 372, 260, 212] {
            let gridHost = NSHostingView(
                rootView: ScrollView {
                    CurioAdaptiveCardsGridHost(
                        minCardWidth: targetW < 500 ? 124 : 154,
                        minColumns: targetW < 500 ? 1 : 2,
                        maxColumns: 6,
                        spacing: targetW < 500 ? 10 : 12,
                        availableWidth: targetW,
                        usesMasonryPlacement: true
                    ) {
                        ForEach(0..<heights.count, id: \.self) { idx in
                            RoundedRectangle(cornerRadius: 12)
                                .frame(height: heights[idx])
                                .background(CurioToolbarIdentifierProbe(id: "probe.gallery.card.\(idx)"))
                        }
                    }
                }
                .frame(width: targetW, height: 600)
            )
            gridHost.frame = NSRect(x: 0, y: 0, width: targetW, height: 600)
            gridHost.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))

            let cardViews = collectIdentifiedViews(prefix: "probe.gallery.card.", in: gridHost)
            #expect(cardViews.count == heights.count)
            for card in cardViews {
                let rectInRoot = card.convert(card.bounds, to: gridHost)
                #expect(rectInRoot.minX >= -0.5)
                #expect(rectInRoot.maxX <= targetW + 0.5)
            }
        }

        // 2. Verify clicking a gallery item in MainWorkspaceView keeps both Gallery cards and Document Detail visible across compact & wide windows
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-gallery-reflow-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = try WorkspaceStore(storageRootURL: tempRoot, secretStore: InMemorySecretStore())
        defer { store.close() }
        _ = try store.installExampleCollections(overwriteExisting: false)

        let galleryColID = CurioExampleShowcase.inlineGalleryExampleCollectionID
        store.selectCollection(galleryColID)
        let targetDoc = try #require(store.visibleDocuments.last)
        store.openDocumentFromInlineGallery(targetDoc.id)

        for winW: CGFloat in [860, 980, 1280] {
            let host = NSHostingView(rootView: MainWorkspaceView(store: store))
            host.frame = NSRect(x: 0, y: 0, width: winW, height: 740)
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))

            let galleryPanes = collectIdentifiedViews(prefix: "curio.workspace.documentList", in: host)
            #expect(galleryPanes.count == 1)
            let editButtons = collectIdentifiedViews(prefix: "curio.toolbar.editButton", in: host)
            #expect(!editButtons.isEmpty)
        }
    }

    @Test("App Store IAP-only channel, exact chart mark hit-testing without padding false positives, and disabled curio://activate license links")
    func appStoreIAPOnlyAndExactChartMarkHitTesting() throws {
        // 1. Shipping runtime channel is strictly .appStore (StoreKit 2 IAP only)
        #expect(CurioDistributionChannel.current == .appStore)

        // 2. Bar hit-testing activates strictly on the painted bar width & height — never in slot padding or empty sky above short bars
        let bars: [(id: String, centerX: CGFloat, topY: CGFloat, bottomY: CGFloat)] = [
            (id: "Active", centerX: 100, topY: 40, bottomY: 200),
            (id: "Paused", centerX: 260, topY: 160, bottomY: 200),
            (id: "ZeroVal", centerX: 320, topY: 200, bottomY: 200)
        ]
        let plotSize = CGSize(width: 360, height: 200)
        let barWidth: CGFloat = 36

        // Direct hit on bar body
        #expect(CollectionChartBuilder.hitTestBar(plotLocation: CGPoint(x: 100, y: 120), plotSize: plotSize, barWidth: barWidth, bars: bars) == "Active")
        #expect(CollectionChartBuilder.hitTestBar(plotLocation: CGPoint(x: 260, y: 180), plotSize: plotSize, barWidth: barWidth, bars: bars) == "Paused")
        // Hovering in horizontal padding between bars -> nil
        #expect(CollectionChartBuilder.hitTestBar(plotLocation: CGPoint(x: 180, y: 180), plotSize: plotSize, barWidth: barWidth, bars: bars) == nil)
        #expect(CollectionChartBuilder.hitTestBar(plotLocation: CGPoint(x: 120, y: 120), plotSize: plotSize, barWidth: barWidth, bars: bars) == nil)
        // Hovering in empty sky above short "Paused" bar (y=80 < topY=160) or above zero-height "ZeroVal" bar -> nil
        #expect(CollectionChartBuilder.hitTestBar(plotLocation: CGPoint(x: 260, y: 80), plotSize: plotSize, barWidth: barWidth, bars: bars) == nil)
        #expect(CollectionChartBuilder.hitTestBar(plotLocation: CGPoint(x: 320, y: 196), plotSize: plotSize, barWidth: barWidth, bars: bars) == nil)

        // 3. Donut hit-testing activates strictly on the 0.62R...R ring — never in the center hole or outer corners
        let slices = [
            ChartCategoryAggregatedBucketDatum(bucket: "Streaming", count: 3, value: 30, formattedValue: "$30", colorHex: "#007AFF"),
            ChartCategoryAggregatedBucketDatum(bucket: "Cloud", count: 1, value: 10, formattedValue: "$10", colorHex: "#34C759")
        ]
        let donutRect = CGRect(x: 0, y: 0, width: 200, height: 200) // R = 100, inner = 62
        // Center hole (100, 100) -> nil
        #expect(CollectionChartBuilder.hitTestDonutSlice(locationInOverlay: CGPoint(x: 100, y: 100), plotRect: donutRect, slices: slices) == nil)
        // Outer corner (10, 10) -> nil
        #expect(CollectionChartBuilder.hitTestDonutSlice(locationInOverlay: CGPoint(x: 10, y: 10), plotRect: donutRect, slices: slices) == nil)
        // 3 o'clock on painted ring (180, 100), clockwise 25% into Streaming (which spans 0%...75%) -> "Streaming"
        #expect(CollectionChartBuilder.hitTestDonutSlice(locationInOverlay: CGPoint(x: 180, y: 100), plotRect: donutRect, slices: slices) == "Streaming")
        // 9 o'clock on painted ring (20, 100), clockwise 75%...100% -> "Cloud"
        #expect(CollectionChartBuilder.hitTestDonutSlice(locationInOverlay: CGPoint(x: 20, y: 95), plotRect: donutRect, slices: slices) == "Cloud")

        // 4. Trend point hit-testing activates strictly near rendered markers
        let trendPts: [(id: String, x: CGFloat, y: CGFloat)] = [("Jan", 60, 110), ("Feb", 180, 50)]
        #expect(CollectionChartBuilder.hitTestTrendPoint(plotLocation: CGPoint(x: 65, y: 114), plotSize: plotSize, points: trendPts) == "Jan")
        #expect(CollectionChartBuilder.hitTestTrendPoint(plotLocation: CGPoint(x: 120, y: 80), plotSize: plotSize, points: trendPts) == nil)
    }

    @Test("Collections open natively in List View on launch, 4-way switcher cycles List/Gallery/Table/Board, and Notion-style Document Covers + Card Preview modes work end-to-end")
    func nativeListDefaultViewModeSwitcherAndDocumentCovers() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-gallery-persist-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let secrets = InMemorySecretStore()
        var recipesID: UUID!

        do {
            let store = try WorkspaceStore(storageRootURL: tempRoot, secretStore: secrets)
            defer { store.close() }
            _ = try store.installExampleCollections(overwriteExisting: false)

            let recipes = try #require(store.userCollections.first { $0.name == "Home & Recipes" })
            recipesID = recipes.id
            store.selectCollection(recipes.id)
            #expect(store.activeInlineMode == .list)

            // 1. Switch List -> Gallery -> Table -> Board
            store.setInlineWorkspaceMode(.gallery, for: recipes.id)
            #expect(store.activeInlineMode == .gallery)
            #expect(store.activeGalleryCardStyle == .framed)

            store.setGalleryCardStyle(.pillOverlay, for: recipes.id)
            #expect(store.activeGalleryCardStyle == .pillOverlay)

            store.setInlineWorkspaceMode(.table, for: recipes.id)
            #expect(store.activeInlineMode == .table)

            store.setInlineWorkspaceMode(.kanban, for: recipes.id)
            #expect(store.activeInlineMode == .kanban)

            // 2. Attach a Notion-style cover banner & test Card Preview modes
            let sampleDoc = try #require(store.visibleDocuments.first)
            let imgRep = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: 32,
                pixelsHigh: 20,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            )!
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: imgRep)
            NSColor.systemTeal.setFill()
            NSRect(x: 0, y: 0, width: 32, height: 20).fill()
            NSGraphicsContext.restoreGraphicsState()
            let pngData = try #require(imgRep.representation(using: .png, properties: [:]))

            store.attachImageData(
                pngData,
                filename: "notion-banner.png",
                to: sampleDoc.id,
                fieldID: DocumentRecord.coverBannerEncryptionContextID
            )
            let updatedDoc = try #require(store.documentsByID[sampleDoc.id])
            #expect(updatedDoc.coverBanner != nil)

            store.setCollectionCardPreviewMode(.contentPreview, for: recipes.id)
            let previewCol = try #require(store.collections.first { $0.id == recipes.id })
            #expect(previewCol.cardPreviewMode == .contentPreview)
            #expect(updatedDoc.resolvedCardPreviewMedia(in: previewCol, fields: store.activeFields) == nil)

            store.setCollectionCardPreviewMode(.documentCover, for: recipes.id)
            let coverPreviewCol = try #require(store.collections.first { $0.id == recipes.id })
            #expect(updatedDoc.resolvedCardPreviewMedia(in: coverPreviewCol, fields: store.activeFields)?.sha256 == updatedDoc.coverBanner?.sha256)
        }

        // 3. Re-open a fresh WorkspaceStore on the same SQLite directory -> ALL collections default natively to .list on launch!
        let reloaded = try WorkspaceStore(storageRootURL: tempRoot, secretStore: secrets)
        CurioAppEnvironment.shared.setTestingStoreOverride(reloaded)
        defer {
            CurioAppEnvironment.shared.setTestingStoreOverride(nil)
            reloaded.close()
        }
        for col in reloaded.userCollections {
            reloaded.selectCollection(col.id, recordHistory: false)
            #expect(reloaded.activeInlineMode == .list)
        }
        reloaded.selectCollection(recipesID, recordHistory: false)
        #expect(reloaded.activeGalleryCardStyle == .pillOverlay)

        // 4. Render native List, Table, Board, Gallery, Modal Charts, and Cover Banner views
        func findIdentifiedViews(prefix: String, in view: NSView) -> [NSView] {
            var found: [NSView] = []
            if let raw = view.identifier?.rawValue, raw.hasPrefix(prefix) {
                found.append(view)
            }
            for sub in view.subviews {
                found.append(contentsOf: findIdentifiedViews(prefix: prefix, in: sub))
            }
            return found
        }

        func renderViewPNG<V: View>(_ root: V, into url: URL?, width: CGFloat = 1240, height: CGFloat = 760, checkToolbar: Bool = true) {
            let win = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: width, height: height),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            win.isReleasedWhenClosed = false
            win.appearance = NSAppearance(named: .aqua)
            let host = NSHostingView(
                rootView: root
                    .environment(\.curioStaticSnapshotMode, true)
                    .environment(\.colorScheme, .light)
            )
            host.frame = NSRect(x: 0, y: 0, width: width, height: height)
            host.appearance = NSAppearance(named: .aqua)
            win.contentView = host
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.08))
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            defer {
                win.contentView = nil
                win.orderOut(nil)
            }

            if checkToolbar {
                let toggles = findIdentifiedViews(prefix: "curio.toolbar.browsingToggle", in: host)
                #expect(!toggles.isEmpty)
            }

            guard let url,
                  let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
            host.cacheDisplay(in: host.bounds, to: rep)
            if let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: url, options: .atomic)
            }
        }

        let outDir = ProcessInfo.processInfo.environment["CURIO_WALKTHROUGH_ASSET_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        if let outDir {
            try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        }

        reloaded.navigationHistory.removeAll()

        // 4a. Native 3-column List + Detail with Notion Cover Banner
        reloaded.selectCollection(recipesID, recordHistory: false)
        if let docWithCover = reloaded.visibleDocuments.first(where: { $0.coverBanner != nil }) ?? reloaded.visibleDocuments.first {
            reloaded.selectedDocumentIDs = [docWithCover.id]
            reloaded.isInspectorVisible = true
        }
        renderViewPNG(MainWorkspaceView(store: reloaded), into: outDir?.appendingPathComponent("native_list_and_cover.png"))

        // 4b. Full-width Apple-style Table View with pinned header
        if let subsCol = reloaded.userCollections.first(where: { $0.name == "Subscriptions & Bills" }) {
            reloaded.selectCollection(subsCol.id, recordHistory: false)
            reloaded.setInlineWorkspaceMode(.table, for: subsCol.id)
            renderViewPNG(MainWorkspaceView(store: reloaded), into: outDir?.appendingPathComponent("clamped_table_view.png"))

            // 4c. Full-width Reminders-style Board View
            reloaded.setInlineWorkspaceMode(.kanban, for: subsCol.id)
            renderViewPNG(MainWorkspaceView(store: reloaded), into: outDir?.appendingPathComponent("clamped_board_view.png"))

            // 4d. Dedicated Modal Charts Sheet
            renderViewPNG(CollectionChartsSheet(store: reloaded), into: outDir?.appendingPathComponent("modal_charts_sheet.png"), width: 960, height: 660, checkToolbar: false)
        }
    }

    @Test("HIG labeled form controls, Address / Map detail & collection views, and progressive collection options mount cleanly without network leaks")
    func higFormsAddressMapAndProgressiveDisclosureLayout() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-hig-forms-map-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let prevOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        CurioPrivacyPolicy.shared.isOfflineModeEnabled = true
        defer { CurioPrivacyPolicy.shared.isOfflineModeEnabled = prevOffline }

        let store = try WorkspaceStore(storageRootURL: tempRoot, secretStore: InMemorySecretStore())
        defer { store.close() }

        let studioCol = try #require(store.createBlankCollection(name: "Studios", iconName: "building.2", accentHex: "#007AFF"))
        var addrConfig = FieldConfiguration()
        addrConfig.documentMapDisplay = .small
        addrConfig.collectionMapDisplay = .large
        let locationField = FieldDefinition(
            collectionID: studioCol.id,
            name: "Location",
            kind: .address,
            sortOrder: 1,
            isRequired: true,
            configuration: addrConfig
        )
        let budgetField = FieldDefinition(
            collectionID: studioCol.id,
            name: "Monthly Rent",
            kind: .currency,
            sortOrder: 2,
            configuration: FieldConfiguration(currencyCode: "USD")
        )
        let codeField = FieldDefinition(
            collectionID: studioCol.id,
            name: "Door Code",
            kind: .secret,
            sortOrder: 3
        )
        store.saveField(locationField)
        store.saveField(budgetField)
        store.saveField(codeField)

        store.beginNewDocumentSheet(in: studioCol.id)
        var session = try #require(store.documentEditorSession)
        let titleField = try #require((store.fieldsByCollection[studioCol.id] ?? []).first { $0.isPrimaryTitle })
        session.draftDocument.values[titleField.id] = .text("Apple Park Visitor Center")
        session.draftDocument.values[locationField.id] = .address(
            AddressFieldValue(
                address: "10600 N Tantau Ave, Cupertino, CA 95014",
                label: "Visitor Center",
                latitude: 37.3327,
                longitude: -122.0053,
                mapDisplayOverride: .large
            )
        )
        session.draftDocument.values[budgetField.id] = .currency(Decimal(4200))

        // 1. Mount redesigned HIG EditDocumentSheet (labeled inputs, currency suffix, secret row, and Address / Map editor card)
        let editorHost = NSHostingView(rootView: EditDocumentSheet(store: store, initialSession: session))
        editorHost.frame = NSRect(x: 0, y: 0, width: 484, height: 590)
        editorHost.layoutSubtreeIfNeeded()
        #expect(editorHost.bounds.width == 484)

        #expect(store.commitDocumentEditorSession(session))
        let createdDoc = try #require(store.primarySelectedDocument)

        // 2. Mount DocumentDetailColumnView (read-only HIG Address card + inline 320pt narrow edit)
        store.selectedDocumentIDs = [createdDoc.id]
        store.isInspectorVisible = true
        for detailW: CGFloat in [320, 560] {
            let detailHost = NSHostingView(rootView: DocumentDetailColumnView(store: store).frame(width: detailW, height: 640))
            detailHost.frame = NSRect(x: 0, y: 0, width: detailW, height: 640)
            detailHost.layoutSubtreeIfNeeded()
            #expect(detailHost.bounds.width == detailW)
        }

        // 3. Mount Collection Map section & Full Collection Map Sheet (Offline Mode air-gap verified)
        let fields = store.fieldsByCollection[studioCol.id] ?? []
        let pinEntries = CurioCollectionMapResolver.collectPinEntries(documents: store.visibleDocuments, fields: fields)
        #expect(pinEntries.count == 1)
        #expect(pinEntries.first?.addressValue.label == "Visitor Center")

        let fullMapHost = NSHostingView(
            rootView: CurioCollectionFullMapSheet(
                collectionName: studioCol.name,
                accentHex: studioCol.accentHex,
                entries: pinEntries,
                onSelectDocument: { _ in }
            )
        )
        fullMapHost.frame = NSRect(x: 0, y: 0, width: 760, height: 560)
        fullMapHost.layoutSubtreeIfNeeded()
        #expect(fullMapHost.bounds.width == 760)

        // 4. Mount NewCollectionSheet in Edit mode (verifies progressive disclosure for Auto-Fill & Terminology)
        let editColHost = NSHostingView(rootView: NewCollectionSheet(store: store, editingCollection: studioCol))
        editColHost.frame = NSRect(x: 0, y: 0, width: 472, height: 550)
        editColHost.layoutSubtreeIfNeeded()
        #expect(editColHost.bounds.width == 472)
    }

    @Test("macOS vault lock dismisses open DocumentEditorSession modal, cross-collection search includes unlocked vaults, and curio://collections exits Pinned")
    func macOSVaultLockModalScrubSearchUnionAndCollectionsDeepLink() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-mac-lock-search-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let prevExternal = CurioPrivacyPolicy.shared.allowExternalURLScheme
        defer { CurioPrivacyPolicy.shared.allowExternalURLScheme = prevExternal }
        CurioPrivacyPolicy.shared.allowExternalURLScheme = true

        let store = try WorkspaceStore(storageRootURL: tempRoot, secretStore: InMemorySecretStore())
        defer { store.coreStore.close() }

        let openCol = try store.coreStore.createBlankCollection(name: "Public Notes", isLocked: false, scheduleSync: false)
        let vaultCol = try store.coreStore.createBlankCollection(name: "Protected Vault", isLocked: true, scheduleSync: false)
        let openTitle = try #require(store.fieldsByCollection[openCol.id]?.first(where: { $0.isPrimaryTitle }))
        let vaultTitle = try #require(store.fieldsByCollection[vaultCol.id]?.first(where: { $0.isPrimaryTitle }))

        _ = try store.coreStore.createDocument(in: openCol.id, initialValues: [openTitle.id: .text("Apollo Mission Summary")], scheduleSync: false)
        let vaultDoc = try #require(
            try store.coreStore.createDocument(in: vaultCol.id, initialValues: [vaultTitle.id: .text("Apollo Vault Credentials")], scheduleSync: false)
        )

        // Cross-collection search while vault is unlocked must return BOTH public FTS hit and unlocked protected vault hit
        store.selectCollection(openCol.id)
        store.searchQuery = "Apollo"
        let crossIDs = Set(store.crossCollectionSearchMatches.map(\.id))
        #expect(crossIDs.contains(vaultDoc.id))
        store.searchQuery = ""

        // Present modal editor on protected document, then lock -> modal editor session must dismiss immediately
        store.beginEditDocumentSheet(for: vaultDoc.id)
        #expect(store.documentEditorSession != nil)
        store.lockAllProtectedCollections()
        #expect(store.documentEditorSession == nil)

        // curio://collections deep link exits Pinned view
        store.showingFavoritesOnly = true
        store.handleIncomingURL(try #require(URL(string: "curio://collections")))
        #expect(store.showingFavoritesOnly == false)
    }

    @Test("macOS smooth fade truncation and scroll edge fade synchronize SwiftUI mask layers to native Retina scale")
    func macOSSmoothFadeTruncationRetinaMaskScale() throws {
        let testView = VStack(alignment: .leading, spacing: 10) {
            Text("Account: COMENITYBANK/MAURICES STATEMENT")
                .font(.system(size: 13, weight: .semibold))
                .curioSmoothFadeTruncation(fadeLength: 20)
                .frame(width: 150, alignment: .leading)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(0..<12, id: \.self) { idx in
                        Text("Tag \(idx)")
                            .padding(.horizontal, 10)
                    }
                }
            }
            .frame(width: 180, height: 28)
            .curioSmoothScrollFade(axes: .horizontal, fadeLength: 20)
        }
        .padding(12)
        .frame(width: 220, height: 100)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 100),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        let hosting = NSHostingView(rootView: testView)
        hosting.wantsLayer = true
        hosting.frame = NSRect(x: 0, y: 0, width: 220, height: 100)
        window.contentView = hosting
        defer {
            window.contentView = nil
            window.orderOut(nil)
        }

        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.12))

        let rootLayer = try #require(hosting.layer)
        var maskedLayerCount = 0

        func verifyMaskScales(in layer: CALayer) {
            if let mask = layer.mask {
                maskedLayerCount += 1
                #expect(layer.contentsScale >= 2.0)
                if layer.shouldRasterize {
                    #expect(layer.rasterizationScale >= 2.0)
                }

                func checkMaskSubtree(_ m: CALayer) {
                    #expect(m.contentsScale >= 2.0)
                    if m.shouldRasterize {
                        #expect(m.rasterizationScale >= 2.0)
                    }
                    for sub in m.sublayers ?? [] {
                        checkMaskSubtree(sub)
                    }
                }
                checkMaskSubtree(mask)
            }
            for sub in layer.sublayers ?? [] {
                verifyMaskScales(in: sub)
            }
        }

        verifyMaskScales(in: rootLayer)
        #expect(maskedLayerCount >= 1)
    }

    @Test("Apple Notes unified Note toolbar capsule metrics and ellipsis tag toggling")
    func appleNotesUnifiedToolbarCapsuleAndEllipsisTags() throws {
        #expect(CurioTopBarMetrics.iconFontSize == 13)
        #expect(CurioTopBarMetrics.iconFontWeight == .medium)
        #expect(CurioTopBarMetrics.iconImageScale == .large)

        func findIdentifiedView(id: String, in view: NSView) -> NSView? {
            if view.identifier?.rawValue == id { return view }
            for sub in view.subviews {
                if let hit = findIdentifiedView(id: id, in: sub) { return hit }
            }
            return nil
        }

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-apple-notes-toolbar-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore()
        )
        store.configureNotesOnLaunch()
        let qn = try #require(store.quickNotesCollection)
        let createdNote = try #require(
            store.createAndSelectNewNote(
                in: qn.id,
                title: "Toolbar Design Note",
                bodyMarkdown: "Testing unified Apple Notes capsule"
            )
        )

        let host = NSHostingView(rootView: MainWorkspaceView(store: store))
        host.frame = NSRect(x: 0, y: 0, width: 1280, height: 780)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        let composeCircle = try #require(findIdentifiedView(id: "curio.toolbar.composeButton", in: host))
        #expect(abs(composeCircle.bounds.width - 36) <= 0.5)
        #expect(abs(composeCircle.bounds.height - 36) <= 0.5)

        let noteCapsule = try #require(findIdentifiedView(id: "curio.toolbar.noteFormattingCapsule", in: host))
        #expect(abs(noteCapsule.bounds.width - 162) <= 0.5)
        #expect(abs(noteCapsule.bounds.height - 36) <= 0.5)

        // Regression check: Verify `paperclip` and `link` menu slots inside `MacNoteToolbarControlsCluster`
        // have strictly disjoint NSPopUpButton and ProbeNSView frames (no hover or menu-open highlight bleed).
        let isolatedWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 240, height: 80),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        let clusterHost = NSHostingView(
            rootView: MacNoteToolbarControlsCluster(store: store, note: createdNote)
                .padding(16)
        )
        clusterHost.frame = NSRect(x: 0, y: 0, width: 240, height: 80)
        isolatedWindow.contentView = clusterHost
        clusterHost.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.04))

        func collectSubviews<T: NSView>(of type: T.Type, in root: NSView) -> [T] {
            var found: [T] = []
            if let typed = root as? T {
                found.append(typed)
            }
            for child in root.subviews {
                found.append(contentsOf: collectSubviews(of: type, in: child))
            }
            return found
        }

        let isolatedCapsule = try #require(findIdentifiedView(id: "curio.toolbar.noteFormattingCapsule", in: clusterHost))
        let popupButtons = collectSubviews(of: NSPopUpButton.self, in: clusterHost)
            .sorted { $0.convert($0.bounds, to: isolatedCapsule).minX < $1.convert($1.bounds, to: isolatedCapsule).minX }
        #expect(popupButtons.count == 3)
        if popupButtons.count == 3 {
            let formatRect = popupButtons[0].convert(popupButtons[0].bounds, to: isolatedCapsule)
            let attachRect = popupButtons[1].convert(popupButtons[1].bounds, to: isolatedCapsule)
            let linkRect = popupButtons[2].convert(popupButtons[2].bounds, to: isolatedCapsule)
            #expect(formatRect.width >= 26 && formatRect.width <= 38.5)
            #expect(attachRect.width >= 26 && attachRect.width <= 38.5)
            #expect(linkRect.width >= 26 && linkRect.width <= 38.5)
            #expect(formatRect.height >= 24)
            #expect(attachRect.height >= 24)
            #expect(linkRect.height >= 24)
            #expect(!formatRect.intersects(attachRect))
            #expect(!attachRect.intersects(linkRect))
        }

        let menuProbes = collectSubviews(of: CurioMenuTrackingProbe.ProbeNSView.self, in: clusterHost)
            .sorted { $0.convert($0.bounds, to: isolatedCapsule).minX < $1.convert($1.bounds, to: isolatedCapsule).minX }
        #expect(menuProbes.count == 3)
        if menuProbes.count == 3 {
            let p0 = menuProbes[0].convert(menuProbes[0].bounds, to: isolatedCapsule)
            let p1 = menuProbes[1].convert(menuProbes[1].bounds, to: isolatedCapsule)
            let p2 = menuProbes[2].convert(menuProbes[2].bounds, to: isolatedCapsule)
            #expect(!p0.intersects(p1))
            #expect(!p1.intersects(p2))
        }

        // Verify Note block gutter layout invariant & multi-row block drag-reordering + numbered list renumbering
        #expect(CurioMacCraftBlockCanvasView.contentLeadingOffset == CurioMacCraftBlockCanvasView.leadingGutterWidth + CurioMacCraftBlockCanvasView.leadingGutterSpacing)
        var dragBlocks = CurioCraftBlockEditorEngine.parse("""
        1. First item
        2. Second item
        3. Third item
        """)
        #expect(dragBlocks.count == 3)
        let movedThirdID = dragBlocks[2].id
        let movedThird = dragBlocks.remove(at: 2)
        dragBlocks.insert(movedThird, at: 0)
        CurioCraftBlockEditorEngine.renumberLists(&dragBlocks)
        #expect(dragBlocks[0].id == movedThirdID)
        #expect(CurioCraftBlockEditorEngine.serialize(dragBlocks) == "1. Third item\n2. First item\n3. Second item")

        let shareEllipsisProbe = NSHostingView(
            rootView: CurioToolbarShareAndEllipsisCapsule(
                shareHelpText: "Share Note",
                menuHelpText: "Note Actions",
                onShare: { _ in }
            ) {
                Button("Pin Note") {}
            }
            .background(CurioToolbarIdentifierProbe(id: "probe.shareEllipsis"))
            .padding(12)
        )
        shareEllipsisProbe.frame = NSRect(x: 0, y: 0, width: 160, height: 80)
        shareEllipsisProbe.layoutSubtreeIfNeeded()
        let shareEllipsisView = try #require(findIdentifiedView(id: "probe.shareEllipsis", in: shareEllipsisProbe))
        #expect(abs(shareEllipsisView.bounds.width - 82) <= 0.5)
        #expect(abs(shareEllipsisView.bounds.height - 36) <= 0.5)

        // Toggling preset and custom tags while note canvas is open updates note payload immediately
        MacNoteToolbarControlsCluster.toggleNoteTag("Idea", for: createdNote, in: store)
        MacNoteToolbarControlsCluster.toggleNoteTag("#DesignReview", for: createdNote, in: store)
        RunLoop.main.run(until: Date().addingTimeInterval(0.03))

        var updatedDoc = try #require(store.documentsByID[createdNote.id])
        var tags = store.coreStore.readNotePayload(for: updatedDoc).tags
        #expect(tags.contains("Idea"))
        #expect(tags.contains("DesignReview"))

        // Toggling while note is closed also updates persisted tags cleanly
        store.closeActiveDocument()
        MacNoteToolbarControlsCluster.toggleNoteTag("Idea", for: updatedDoc, in: store)
        updatedDoc = try #require(store.documentsByID[createdNote.id])
        tags = store.coreStore.readNotePayload(for: updatedDoc).tags
        #expect(!tags.contains("Idea"))
        #expect(tags.contains("DesignReview"))
    }

    @Test("macOS WorkspaceStore routes curio://home, curio://scan, and charts=1 widget deep links to Workspace Home, Barcode Studio Scan, and inline Dashboard")
    func macWidgetDeepLinksHomeScanAndInlineDashboard() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-mac-widget-deeplinks-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let prevExternal = CurioPrivacyPolicy.shared.allowExternalURLScheme
        defer { CurioPrivacyPolicy.shared.allowExternalURLScheme = prevExternal }
        CurioPrivacyPolicy.shared.allowExternalURLScheme = true

        let store = try WorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: InMemorySecretStore()
        )
        defer { store.coreStore.close() }

        let col = try #require(store.userCollections.first)
        store.selectCollection(col.id)
        #expect(store.showingWorkspaceHome == false)

        let snap = store.coreStore.buildWidgetSnapshot()
        let colSummary = try #require(snap.unlockedCollections.first(where: { $0.id == col.id }))

        // 1. curio://home opens Workspace Home
        store.handleIncomingURL(snap.homeDeepLinkURL())
        #expect(store.showingWorkspaceHome == true)

        // 2. curio://collection?id=...&charts=true exits Workspace Home and activates inline .dashboard mode
        store.handleIncomingURL(colSummary.chartsDeepLinkURL())
        #expect(store.showingWorkspaceHome == false)
        #expect(store.selectedCollectionID == col.id)
        #expect(store.inlineModeByCollectionID[col.id] == .dashboard)

        // 3. curio://search?collection=...&q=... scopes and populates search query
        store.handleIncomingURL(snap.searchDeepLinkURL(collectionID: col.id, query: " Dieter Rams "))
        #expect(store.selectedCollectionID == col.id)
        #expect(store.searchScope == .currentCollection)
        #expect(store.searchQuery == "Dieter Rams")

        // 4. curio://scan?collection=... presents Barcode Studio on the Scan tab
        store.handleIncomingURL(snap.barcodeScanDeepLinkURL(collectionID: col.id))
        #expect(store.barcodeStudioRequest?.initialTab == .scan)

        // 4. Verify new widget configuration intent initializes cleanly
        let sampleEntity = CurioWidgetSampleSnapshot.placeholderSnapshot().unlockedCollections.first.map(CurioWidgetCollectionEntity.init(summary:))
        let rediscoverIntent = CurioSelectRediscoverWidgetIntent(collection: sampleEntity)
        #expect(rediscoverIntent.collection?.id == sampleEntity?.id)
        #expect(sampleEntity?.iconName.hasSuffix(".fill") == false)
    }
}
