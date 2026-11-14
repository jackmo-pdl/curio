import CryptoKit
import CurioCore
import Foundation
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
}
