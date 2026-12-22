import CurioCore
import Foundation
import Testing
@testable import Curio

@Suite("macOS Live Guided Walkthrough & Help Settings Suite")
@MainActor
struct OnboardingAndHelpAppTests {

    @Test("WorkspaceStore walks through all 8 connected live stages without opening a blocking modal sheet")
    func workspaceStoreLiveWalkthroughNavigation() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-mac-onboarding-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let prevOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        defer { CurioPrivacyPolicy.shared.isOfflineModeEnabled = prevOffline }
        CurioPrivacyPolicy.shared.isOfflineModeEnabled = true

        let store = try WorkspaceStore(storageRootURL: rootURL, secretStore: InMemorySecretStore())
        defer { store.close() }

        #expect(!store.isDefaultAppStorageRoot)
        store.presentInitialOnboardingTutorialIfNeeded()
        #expect(!store.isOnboardingTutorialActive)

        // Step 1: Make a Collection (inline NewCollectionSheet)
        store.openOnboardingTutorial()
        #expect(store.isOnboardingTutorialActive)
        #expect(!store.hasActiveModalSheet)
        #expect(store.onboardingTutorialStepIndex == 0)
        #expect(store.activeTutorialInlineStage == .newCollection)

        // Step 2: Modify Fields (inline FieldsManagerSheet)
        store.setOnboardingTutorialStep(1)
        #expect(store.activeTutorialInlineStage == .fieldsDesigner)

        // Step 3: Documents
        store.setOnboardingTutorialStep(2)
        #expect(store.activeTutorialInlineStage == nil)
        #expect(store.isInspectorVisible)
        #expect(!store.selectedDocumentIDs.isEmpty)

        // Step 4: Views & Charts
        store.setOnboardingTutorialStep(3)
        #expect(store.activeTutorialInlineStage == nil)
        #expect(store.activeInlineMode == .table)

        // Step 5: Barcode Studio
        store.setOnboardingTutorialStep(4)
        if case .barcodeStudio(let payload) = store.activeTutorialInlineStage {
            #expect(payload.hasPrefix("curio://open?id="))
        } else {
            Issue.record("Expected inline Barcode Studio stage on step 5")
        }

        // Step 6: Notes & Notebooks
        store.setOnboardingTutorialStep(5)
        #expect(store.activeTutorialInlineStage == nil)
        #expect(store.activeCollection?.containerKind == .quickNotesInbox)

        // Step 7: Web Clips (inline preview while Offline Mode is on)
        store.setOnboardingTutorialStep(6)
        #expect(store.activeTutorialInlineStage == .webClipsOfflinePreview)

        // Step 8: How It All Connects (inline Settings)
        store.setOnboardingTutorialStep(7)
        #expect(store.activeTutorialInlineStage == .settings)
        #expect(store.isShowingTutorialInlineSettings)

        // Finishing restores clean workspace state
        store.finishOnboardingTutorial()
        #expect(!store.isOnboardingTutorialActive)
        #expect(store.activeTutorialInlineStage == nil)
        #expect(!store.showingFavoritesOnly)

        store.openSettingsModal(subpage: "help")
        #expect(store.showAppSettingsSheet)
        #expect(store.settingsInitialSubpage == "help")
    }

    @Test("Live hands-on workspace mutations automatically advance OnboardingTourCoordinator and spotlight solver clamps cards clear of targets")
    func workspaceHandsOnEventsAndDynamicSpotlightPlacement() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-mac-hands-on-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let store = try WorkspaceStore(storageRootURL: rootURL, secretStore: InMemorySecretStore())
        defer { store.close() }

        store.replayOnboardingFromHelp()
        #expect(store.isOnboardingTutorialActive)
        #expect(store.tourCoordinator.activeStep == .makeCollection)

        // Connected Step 1 -> Step 2
        #expect(
            store.handleOnboardingWorkspaceEvent(
                .collectionTemplateSelected(templateID: "home-gear", templateName: "Home & Gear")
            )
        )
        #expect(store.onboardingTutorialStepIndex == 1)
        #expect(store.activeTutorialInlineStage == .fieldsDesigner)

        // Connected Step 2 -> Step 3 via Select List
        #expect(store.handleOnboardingWorkspaceEvent(.selectListInspectedOrMutated(listName: "Order Status")))
        #expect(store.onboardingTutorialStepIndex == 2)
        #expect(store.activeTutorialInlineStage == nil)

        // Step 3 -> Step 4 via real item Pin mutation
        let firstCol = try #require(store.preferredTutorialCollection())
        let firstDoc = try #require(store.coreStore.documents(in: firstCol.id).first)
        store.toggleFavorite(docID: firstDoc.id)
        #expect(store.onboardingTutorialStepIndex == 3)

        // Step 4 -> Step 5 via real inline view switch
        store.setInlineWorkspaceMode(.gallery, for: firstCol.id)
        #expect(store.onboardingTutorialStepIndex == 4)

        // Step 5 (Guided Overview) -> Step 6 -> Step 7 via real Quick Notes [[Document]] link insertion
        store.setOnboardingTutorialStep(5)
        store.performLiveQuickNoteDocumentLinkSample()
        #expect(store.onboardingTutorialStepIndex == 6)

        // Dynamic anchor placement keeps callout card clear of live target rect across Mac, iPad, and iPhone
        let target = CGRect(x: 320, y: 120, width: 180, height: 36)
        let macPlacement = CurioOnboardingResolvedPlacement.resolve(
            containerSize: CGSize(width: 1280, height: 820),
            cardSize: CGSize(width: 368, height: 244),
            targetRect: target,
            destination: .viewsAndCharts,
            formFactor: .macDesktop,
            topSafeMargin: 62,
            bottomSafeMargin: 20,
            leadingSidebarWidth: 240
        )
        #expect(macPlacement.pointerEdge == .leading)
        #expect(macPlacement.cardOrigin.x >= target.maxX)

        let phonePlacement = CurioOnboardingResolvedPlacement.resolve(
            containerSize: CGSize(width: 393, height: 852),
            cardSize: CGSize(width: 365, height: 244),
            targetRect: CGRect(x: 24, y: 110, width: 345, height: 44),
            destination: .newCollectionPreview,
            formFactor: .phoneCompact,
            topSafeMargin: 54,
            bottomSafeMargin: 62
        )
        #expect(phonePlacement.pointerEdge == .top)
        #expect(phonePlacement.cardOrigin.y >= 154)
    }
}
