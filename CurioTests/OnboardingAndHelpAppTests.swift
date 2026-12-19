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
}
