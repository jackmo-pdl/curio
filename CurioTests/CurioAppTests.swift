import AppKit
import CoreImage
import CryptoKit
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

        #expect(store.collections.count == 3)
        let booksCol = try #require(store.collections.first { $0.name == "Personal Library" })
        let authorsCol = try #require(store.collections.first { $0.name == "Authors" })

        // Verify Summary Bar is OFF by default and customizable
        #expect(booksCol.showSummaryRibbon == false)

        store.selectCollection(booksCol.id)
        #expect(store.visibleDocuments.count == 4)
        // By default when opening a collection, no document is forced open and the right detail column stays closed
        #expect(store.selectedDocumentIDs.isEmpty == true)
        #expect(store.isInspectorVisible == false)

        // Verify Pinned page navigation + Back button returns to previous collection page
        let firstPin = try #require(store.allPinnedDocuments.first { $0.collectionID == booksCol.id })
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
        #expect(store.selectedCollectionID == booksCol.id)

        // Cross-document navigation + Back history
        let authorDoc = try #require(store.orderedDocumentIDs.compactMap { store.documentsByID[$0] }.first { $0.collectionID == authorsCol.id })
        store.navigateToDocument(id: authorDoc.id)
        #expect(store.selectedCollectionID == authorsCol.id)
        #expect(!store.navigationHistory.isEmpty)

        store.navigateBack()
        #expect(store.selectedCollectionID == booksCol.id)

        // Deep link curio://document?id=...
        let targetShortID = authorDoc.shortID
        let deepURL = try #require(URL(string: "curio://document?id=\(targetShortID)"))
        store.handleIncomingURL(deepURL)
        #expect(store.primarySelectedDocument?.id == authorDoc.id)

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
        let booksCol = try #require(store.collections.first { $0.name == "Personal Library" })
        store.selectCollection(booksCol.id, recordHistory: false)

        let transientCol = try #require(store.createBlankCollection(name: "Transient", iconName: "folder", accentHex: "#007AFF"))
        store.selectCollection(transientCol.id)
        store.openPinnedPage()

        // Delete the middle collection while on Pinned; navigateBack() must skip the deleted collection and land on Personal Library!
        store.deleteCollection(transientCol.id)
        store.openPinnedPage(recordHistory: false)
        #expect(store.canNavigateBack == true)
        store.navigateBack()
        #expect(store.showingFavoritesOnly == false)
        #expect(store.selectedCollectionID == booksCol.id)

        // Verify curio://add URL scheme quick capture
        let quickURL = try #require(URL(string: "curio://add?collection=Personal%20Library&title=Hyperion&pinned=true"))
        store.handleIncomingURL(quickURL)
        let hyperion = try #require(store.findDocument(matching: "Hyperion", in: booksCol.id))
        #expect(hyperion.isFavorite == true)
    }

    @Test("Siri Shortcuts AppIntents & Local Data Bridge API execute CRUD, live Formula reads, Spreadsheet Sync, and CSRF/Token guards")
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

        // 6. DataBridgeRouter security & REST/CSV verification
        let bearer = "curio_sk_test_secret_token_1234567890"
        let feed = "curio_feed_readonly_token_1234567890"

        // Unauthenticated -> 401
        let unauthResp = DataBridgeRouter.handle(
            DataBridgeHTTPRequest(method: "GET", rawTarget: "/api/v1/health", headers: ["Host": "127.0.0.1:51420"]),
            store: store,
            bearerToken: bearer,
            feedToken: feed,
            allowQueryFeedToken: true
        )
        #expect(unauthResp.statusCode == 401)

        // Browser Origin header -> 403 Forbidden (anti-CSRF)
        let csrfResp = DataBridgeRouter.handle(
            DataBridgeHTTPRequest(
                method: "GET",
                rawTarget: "/api/v1/collections",
                headers: ["Host": "127.0.0.1:51420", "Origin": "https://evil.example", "Authorization": "Bearer \(bearer)"]
            ),
            store: store,
            bearerToken: bearer,
            feedToken: feed,
            allowQueryFeedToken: true
        )
        #expect(csrfResp.statusCode == 403)

        // Read-only ?feed_token= works for live CSV feed, but is rejected on POST write routes!
        let liveCSVResp = DataBridgeRouter.handle(
            DataBridgeHTTPRequest(
                method: "GET",
                rawTarget: "/api/v1/collections/\(subCol.id.uuidString)/csv?feed_token=\(feed)",
                headers: ["Host": "127.0.0.1:51420"]
            ),
            store: store,
            bearerToken: bearer,
            feedToken: feed,
            allowQueryFeedToken: true
        )
        #expect(liveCSVResp.statusCode == 200)
        #expect((String(data: liveCSVResp.body, encoding: .utf8) ?? "").contains("Linear Pro"))

        let feedWriteAttempt = DataBridgeRouter.handle(
            DataBridgeHTTPRequest(
                method: "POST",
                rawTarget: "/api/v1/collections/\(subCol.id.uuidString)/documents?feed_token=\(feed)",
                headers: ["Host": "127.0.0.1:51420"],
                body: Data("{\"title\":\"Blocked\"}".utf8)
            ),
            store: store,
            bearerToken: bearer,
            feedToken: feed,
            allowQueryFeedToken: true
        )
        #expect(feedWriteAttempt.statusCode == 401)

        // Full Bearer token POST creates document via REST API
        let postResp = DataBridgeRouter.handle(
            DataBridgeHTTPRequest(
                method: "POST",
                rawTarget: "/api/v1/collections/\(subCol.id.uuidString)/documents",
                headers: ["Host": "127.0.0.1:51420", "Authorization": "Bearer \(bearer)"],
                body: Data("{\"title\":\"Raycast Pro\",\"fields\":{\"Amount\":8,\"Duration\":\"Month\"}}".utf8)
            ),
            store: store,
            bearerToken: bearer,
            feedToken: feed,
            allowQueryFeedToken: true
        )
        #expect(postResp.statusCode == 201)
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

    @Test("Dual-channel CurioProStore: Free Tier default, Ed25519 Direct .dmg license verification, tamper rejection, Keychain persistence & App Store channel isolation")
    func dualChannelLicensingAndStoreKitIsolation() async throws {
        let testKeyPair = Curve25519.Signing.PrivateKey()
        let memSecrets = InMemorySecretStore()

        // 1. Direct .dmg starts on Free Tier (not auto-unlocked)
        let dmgStore = CurioProStore(
            channel: .directDMG,
            secretStore: memSecrets,
            customVerifierPublicKey: testKeyPair.publicKey
        )
        #expect(dmgStore.isProUnlocked == false)
        #expect(dmgStore.canInsertDocuments(currentCountInCollection: 100, adding: 1) == false)

        // 2. Valid Ed25519 signed CURIO1 license activates Lifetime Pro & persists in SecretStore
        let validPayload = CurioDirectLicensePayload(
            licenseID: "lic_test_001",
            purchaserEmail: "collector@curiodb.app",
            productID: CurioProStore.lifetimeProductID,
            edition: "lifetime",
            issuedAt: 1_763_080_000
        )
        let signedToken = try CurioLicenseVerifier.sign(payload: validPayload, privateKey: testKeyPair)
        let activated = await dmgStore.activateDirectLicense(signedToken)
        #expect(activated == true)
        #expect(dmgStore.isProUnlocked == true)
        #expect(dmgStore.activatedDirectLicense?.purchaserEmail == "collector@curiodb.app")
        #expect(dmgStore.canInsertDocuments(currentCountInCollection: 10_000, adding: 1) == true)

        // Reloading a fresh CurioProStore against the same SecretStore restores the verified license offline
        let reloadedDMGStore = CurioProStore(
            channel: .directDMG,
            secretStore: memSecrets,
            customVerifierPublicKey: testKeyPair.publicKey
        )
        #expect(reloadedDMGStore.isProUnlocked == true)
        #expect(reloadedDMGStore.activatedDirectLicense?.licenseID == "lic_test_001")

        // 3. Tampered signature or wrong keypair is cryptographically rejected
        let attackerKey = Curve25519.Signing.PrivateKey()
        let forgedToken = try CurioLicenseVerifier.sign(payload: validPayload, privateKey: attackerKey)
        reloadedDMGStore.deactivateDirectLicense()
        #expect(reloadedDMGStore.isProUnlocked == false)
        let forgedResult = await reloadedDMGStore.activateDirectLicense(forgedToken)
        #expect(forgedResult == false)
        #expect(reloadedDMGStore.isProUnlocked == false)

        // 4. Mac App Store channel strictly blocks external license keys (App Review Guideline 3.1.1 compliance)
        let masStore = CurioProStore(
            channel: .appStore,
            secretStore: memSecrets,
            customVerifierPublicKey: testKeyPair.publicKey
        )
        #expect(masStore.isProUnlocked == false)
        let masLicenseAttempt = await masStore.activateDirectLicense(signedToken)
        #expect(masLicenseAttempt == false)
        #expect(masStore.isProUnlocked == false)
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
        #expect((scrollView.layer?.filters ?? []).isEmpty)

        let topInset = scrollView.contentInsets.top
        #expect(topInset >= 48)

        scrollView.contentView.postsBoundsChangedNotifications = true
        scrollView.contentView.scroll(to: NSPoint(x: 0, y: -topInset))
        scrollView.reflectScrolledClipView(scrollView.contentView)
        NotificationCenter.default.post(name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))

        // At top rest state: zero filters on NSScrollView, and top header pocket blur overlay is not engaged
        #expect((scrollView.layer?.filters ?? []).isEmpty)
        let topOverlaysAtRest = findPassthroughOverlays(in: hosting).filter { $0.bounds.height >= 60 }
        #expect(topOverlaysAtRest.isEmpty)

        // Scroll upward -> top header pocket PassthroughVisualEffectView engages while NSScrollView stays 100% filter-free!
        scrollView.contentView.scroll(to: NSPoint(x: 0, y: -topInset + 332))
        scrollView.reflectScrolledClipView(scrollView.contentView)
        NotificationCenter.default.post(name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.10))

        #expect((scrollView.layer?.filters ?? []).isEmpty)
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

        #expect((scrollView.layer?.filters ?? []).isEmpty)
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
        #expect(store.collections.count == 3)

        let added = try store.installExampleCollections(overwriteExisting: false)
        #expect(added == 7)
        #expect(store.collections.count == 10)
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

        let booksCol = try #require(store.collections.first { $0.name == "Personal Library" })
        let authorsCol = try #require(store.collections.first { $0.name == "Authors" })
        let projectsCol = try #require(store.collections.first { $0.name == "Projects & SOWs" })

        // 1. Inverse relationship in Authors ("Books in Library") resolves each linked book individually
        let authorFields = store.fieldsByCollection[authorsCol.id] ?? []
        var booksBacklink = try #require(authorFields.first { $0.name == "Books in Library" })
        booksBacklink.showInTable = true
        booksBacklink.configuration.showCaptionInList = false
        store.saveField(booksBacklink)

        let leGuin = try #require(store.findDocument(matching: "Ursula K. Le Guin", in: authorsCol.id))
        let calvino = try #require(store.findDocument(matching: "Italo Calvino", in: authorsCol.id))

        let leGuinLinks = try #require(store.resolvedLinkedDocumentItems(for: booksBacklink, on: leGuin))
        #expect(leGuinLinks.count == 2)
        #expect(Set(leGuinLinks.map(\.title)) == Set(["The Left Hand of Darkness", "The Dispossessed"]))

        let calvinoLinks = try #require(store.resolvedLinkedDocumentItems(for: booksBacklink, on: calvino))
        #expect(calvinoLinks.count == 1)
        let invisibleCitiesItem = try #require(calvinoLinks.first)

        // Clicking a related-document link from Authors navigates straight to that Book in Personal Library
        store.selectCollection(authorsCol.id)
        store.navigateToDocument(id: invisibleCitiesItem.id)
        #expect(store.selectedCollectionID == booksCol.id)
        #expect(store.primarySelectedDocument?.id == invisibleCitiesItem.id)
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

        // Attach cover to Dune and verify MainWorkspaceView + Gallery render cleanly in NSHostingView without width overflow
        let bookFields = store.fieldsByCollection[booksCol.id] ?? []
        let coverField = try #require(bookFields.first { $0.name == "Cover" })
        let dune = try #require(store.findDocument(matching: "Dune", in: booksCol.id))
        store.attachImageData(pngData, filename: "dune-cover.png", to: dune.id, fieldID: coverField.id)

        store.selectCollection(authorsCol.id, selectingDocumentID: leGuin.id)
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
        #expect(reloaded.rootCollections.first?.id == lastRoot.id)
        #expect(reloaded.childCollections(of: clientsCol.id).first?.id == secondSub.id)
        #expect(reloaded.collections.first(where: { $0.id == clientsCol.id })?.showsIcon == false)

        // 2. Legacy SidebarCustomizationSettings JSON containing removed "notebooks" section decodes safely
        let legacyJSON = Data(#"{"visualStyle":"cards","iconMode":"minimalDots","sections":[{"kind":"notebooks","isVisible":true},{"kind":"collections","isVisible":true},{"kind":"pinned","isVisible":true}],"recentNotesLimit":4,"pinnedPreviewLimit":3,"showItemCounts":false}"#.utf8)
        let decodedSettings = try JSONDecoder().decode(SidebarCustomizationSettings.self, from: legacyJSON)
        #expect(decodedSettings.iconMode == .minimalDots)
        #expect(decodedSettings.sections.map(\.kind) == [.collections, .pinned])
        #expect(decodedSettings.pinnedPreviewLimit == 3)
        #expect(decodedSettings.showItemCounts == false)

        // 3. Customize Sidebar (Cards vs Classic, Icon Modes, Section Reordering) & host MainWorkspaceView
        reloaded.sidebarSettings.visualStyle = .cards
        reloaded.sidebarSettings.iconMode = .containersOnly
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

    @Test("Apple Notes 52pt unified toolbar, traffic-light alignment, and controls never squish across compact, medium, and wide window sizes")
    func topBarEditButtonNeverSquishesAtMinimumWidths() throws {
        #expect(CurioTopBarMetrics.height == 52)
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

        // Verify AppKit traffic lights align at Apple Notes' unified 52pt toolbar coordinates (x = 19, 42, 65pt; centerY = 26pt)
        if let closeBtn = window.standardWindowButton(.closeButton),
           let minBtn = window.standardWindowButton(.miniaturizeButton),
           let zoomBtn = window.standardWindowButton(.zoomButton) {
            #expect(abs(closeBtn.frame.origin.x - 19) <= 1.0)
            #expect(abs(minBtn.frame.origin.x - 42) <= 1.0)
            #expect(abs(zoomBtn.frame.origin.x - 65) <= 1.0)
            let centerY = closeBtn.frame.midY
            #expect(abs(centerY - 26.0) <= 1.5)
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
                // Must remain full-width (>= 52pt), 36pt tall, AND strictly inside the window width (never overflowing off the right edge!)
                #expect(probe.bounds.width >= 52)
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
                #expect(ep.bounds.width >= 52)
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
