import CurioCore
import Foundation
import Testing
@testable import Curio

@Suite("macOS Live Guided Walkthrough & Help Settings Suite")
@MainActor
struct OnboardingAndHelpAppTests {

    @Test("WorkspaceStore walks through all 5 live app destinations without opening a blocking modal sheet")
    func workspaceStoreLiveWalkthroughNavigation() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-mac-onboarding-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let store = try WorkspaceStore(storageRootURL: rootURL, secretStore: InMemorySecretStore())
        defer { store.close() }

        #expect(!store.isDefaultAppStorageRoot)
        store.presentInitialOnboardingTutorialIfNeeded()
        #expect(!store.isOnboardingTutorialActive)

        // Step 1: Collections
        store.openOnboardingTutorial()
        #expect(store.isOnboardingTutorialActive)
        #expect(!store.hasActiveModalSheet)
        #expect(store.onboardingTutorialStepIndex == 0)
        #expect(store.isSidebarVisible)
        #expect(!store.showingFavoritesOnly)
        #expect(!store.isInspectorVisible)
        #expect(!store.isShowingTutorialInlineSettings)

        // Step 2: Documents & Fields
        store.setOnboardingTutorialStep(1)
        #expect(store.onboardingTutorialStepIndex == 1)
        #expect(store.isInspectorVisible)
        #expect(!store.selectedDocumentIDs.isEmpty)

        // Step 3: Views & Charts
        store.setOnboardingTutorialStep(2)
        #expect(store.onboardingTutorialStepIndex == 2)
        #expect(store.activeInlineMode == .table)

        // Step 4: Search & Pinned
        store.setOnboardingTutorialStep(3)
        #expect(store.onboardingTutorialStepIndex == 3)
        #expect(store.showingFavoritesOnly)

        // Step 5: Privacy, Sync & Backups (inline Settings)
        store.setOnboardingTutorialStep(4)
        #expect(store.onboardingTutorialStepIndex == 4)
        #expect(store.isShowingTutorialInlineSettings)

        // Finishing restores clean workspace state
        store.finishOnboardingTutorial()
        #expect(!store.isOnboardingTutorialActive)
        #expect(!store.isShowingTutorialInlineSettings)
        #expect(!store.showingFavoritesOnly)

        store.openSettingsModal(subpage: "help")
        #expect(store.showAppSettingsSheet)
        #expect(store.settingsInitialSubpage == "help")
    }
}
