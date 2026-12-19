import CryptoKit
import CurioCore
import Foundation
import Testing
@testable import Curio

@Suite("CurioiOS MobileWorkspaceStore, Vault Lock, Deep Links & Spool Suite", .serialized)
@MainActor
struct CurioiOSAppTests {

    @Test("MobileWorkspaceStore creates collections, updates documents incrementally, and redacts locked vaults")
    func mobileWorkspaceCRUDAndVaultRedaction() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-ios-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let secrets = InMemorySecretStore()
        let proStore = CurioProStore(channel: .appStore, secretStore: secrets, testingOverrideUnlocked: true)
        let store = try MobileWorkspaceStore(storageRootURL: rootURL, secretStore: secrets, proStore: proStore)
        defer { store.coreStore.close() }

        let col = try store.coreStore.createBlankCollection(
            name: "Private Travel Vault",
            isLocked: true,
            scheduleSync: false
        )
        let titleField = try #require(store.fields(for: col.id).first(where: { $0.isPrimaryTitle }))
        let doc = try #require(
            try store.coreStore.createDocument(
                in: col.id,
                initialValues: [titleField.id: .text("Kyoto Passport Copy")],
                scheduleSync: false
            )
        )
        #expect(store.documentsByID[doc.id]?.values[titleField.id] == .text("Kyoto Passport Copy"))

        store.lockCollectionSession(col.id)
        #expect(!store.coreStore.isCollectionUnlocked(col))
        #expect(store.documentsByID[doc.id]?.values.isEmpty == true)
    }

    @Test("MobileWorkspaceStore routes curio:// search deep links and enforces Free Tier 100-item cap")
    func mobileDeepLinkRoutingAndFreeTierCap() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-ios-cap-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let prevExternal = CurioPrivacyPolicy.shared.allowExternalURLScheme
        defer { CurioPrivacyPolicy.shared.allowExternalURLScheme = prevExternal }
        CurioPrivacyPolicy.shared.allowExternalURLScheme = true

        let secrets = InMemorySecretStore()
        let freeProStore = CurioProStore(channel: .appStore, secretStore: secrets, testingOverrideUnlocked: false)
        let store = try MobileWorkspaceStore(storageRootURL: rootURL, secretStore: secrets, proStore: freeProStore)
        defer { store.coreStore.close() }

        var csvRows = ["Title,Price"]
        for i in 1...108 {
            csvRows.append("Item \(i),\(i).50")
        }
        let imported = try store.coreStore.importCSVDataAsCollection(
            Data(csvRows.joined(separator: "\n").utf8),
            suggestedName: "Gear List",
            freeTierCapPerCollection: CurioProStore.freeDocumentCapPerCollection,
            scheduleSync: false
        )
        #expect(imported.didCapRows)
        #expect(store.documents(in: imported.collection.id).count == 100)

        let searchURL = try #require(URL(string: "curio://search?q=Item%2042"))
        store.handleIncomingURL(searchURL)
        #expect(store.pendingGlobalSearchQuery == "Item 42")
        #expect(store.isGlobalSearchPresented)
    }

    @Test("WidgetConfigurationIntent convenience initializers bind @Parameter wrappers cleanly without WidgetKit assertion traps")
    func widgetConfigurationIntentsInitializeCleanly() {
        let sample = CurioWidgetSampleSnapshot.placeholderSnapshot()
        let firstCol = sample.unlockedCollections.first.map(CurioWidgetCollectionEntity.init(summary:))

        let selectIntent = SelectWidgetCollectionIntent(collection: firstCol)
        #expect(selectIntent.collection?.id == firstCol?.id)

        let galleryIntent = CurioGalleryWidgetConfigurationIntent(collection: firstCol, layoutStyle: .coverShelf)
        #expect(galleryIntent.layoutStyle == .coverShelf)

        let statsIntent = CurioStatsWidgetConfigurationIntent(collection: firstCol, smallFocus: .rediscoverPrompt)
        #expect(statsIntent.smallFocus == .rediscoverPrompt)

        let binderIntent = CurioBinderWidgetConfigurationIntent(target: nil, showWebClips: true, topBarColor: .blue)
        #expect(binderIntent.showWebClips == true)
        #expect(binderIntent.topBarColor == .blue)
    }

    @Test("iPad compact multitasking size-class transitions reconcile Pinned & Search tabs, parent deletion promotes sub-collections, and vault lock pops locked routes")
    func ipadCompactMultitaskingSubcollectionPromotionAndLockNavigation() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-ios-multitask-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let store = try MobileWorkspaceStore(storageRootURL: rootURL, secretStore: InMemorySecretStore())
        defer { store.coreStore.close() }

        // 1. Regular -> Compact iPad multitasking transitions
        store.updateHorizontalSizeClass(isCompact: false)
        store.vaultSessionOpenPinned()
        #expect(store.selectedTab == 1)

        // Resize iPad window into compact Split View / Slide Over -> tab 1 must migrate to tab 0 + .allPinned
        store.updateHorizontalSizeClass(isCompact: true)
        #expect(store.selectedTab == 0)
        #expect(store.collectionsNavPath.last == .allPinned)

        // Expand back to regular iPad width -> migrates back to tab 1 cleanly
        store.updateHorizontalSizeClass(isCompact: false)
        #expect(store.selectedTab == 1)

        // 2. Deleting parent collection promotes child sub-collection to rootCollections immediately
        let parent = try store.coreStore.createBlankCollection(name: "Media Hub", isLocked: false, scheduleSync: false)
        var child = try store.coreStore.createBlankCollection(name: "Audiophile Vinyl", isLocked: false, scheduleSync: false)
        child.parentID = parent.id
        try store.coreStore.updateCollection(child, scheduleSync: false)
        #expect(!store.rootCollections.contains(where: { $0.id == child.id }))

        try store.coreStore.deleteCollection(parent.id, scheduleSync: false)
        #expect(store.rootCollections.contains(where: { $0.id == child.id }))

        // 3. Vault lock scrubs locked collection/document from collectionsNavPath and selectedDocumentID
        let vault = try store.coreStore.createBlankCollection(name: "Private Passport Vault", isLocked: true, scheduleSync: false)
        let titleF = try #require(store.fields(for: vault.id).first(where: { $0.isPrimaryTitle }))
        let secretDoc = try #require(
            try store.coreStore.createDocument(in: vault.id, initialValues: [titleF.id: .text("Passport")], scheduleSync: false)
        )
        store.selectedDocumentID = secretDoc.id
        store.collectionsNavPath = [.collection(vault.id), .document(secretDoc.id)]

        store.lockAllProtectedCollections()
        #expect(store.selectedDocumentID == nil)
        #expect(store.collectionsNavPath.isEmpty)
    }

    @Test("MobileWorkspaceStore walks through all 5 live app destinations and exposes Help settings category")
    func mobileOnboardingTutorialAndHelpSettings() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-ios-onboarding-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let store = try MobileWorkspaceStore(storageRootURL: rootURL, secretStore: InMemorySecretStore())
        defer { store.coreStore.close() }
        store.updateHorizontalSizeClass(isCompact: true)

        #expect(!store.isDefaultAppStorageRoot)
        store.presentInitialOnboardingTutorialIfNeeded()
        #expect(!store.isOnboardingTutorialActive)

        // Step 1: Collections home
        store.openOnboardingTutorial()
        #expect(store.isOnboardingTutorialActive)
        #expect(store.onboardingTutorialStepIndex == 0)
        #expect(store.selectedTab == 0)
        #expect(store.collectionsNavPath.isEmpty)

        // Step 2: Document & Fields
        store.setOnboardingTutorialStep(1)
        #expect(store.selectedTab == 0)
        #expect(store.selectedDocumentID != nil)
        #expect(store.collectionsNavPath.count == 2)

        // Step 3: Views & Charts (Table mode)
        store.setOnboardingTutorialStep(2)
        #expect(store.selectedTab == 0)
        #expect(store.inlineMode(for: store.selectedCollectionID) == .table)

        // Step 4: Search
        store.setOnboardingTutorialStep(3)
        #expect(store.selectedTab == 4)

        // Step 5: Settings
        store.setOnboardingTutorialStep(4)
        #expect(store.selectedTab == 3)

        // Finish returns cleanly to Collections
        store.finishOnboardingTutorial()
        #expect(!store.isOnboardingTutorialActive)
        #expect(store.selectedTab == 0)
        #expect(store.collectionsNavPath.isEmpty)

        #expect(PadSettingsCategory.allCases.contains(.quickGuide))
        #expect(PadSettingsCategory.allCases.contains(.help))
        #expect(PadSettingsCategory.help.title == "Help")
    }
}
