import CurioCore
import Foundation
import Testing
@testable import Curio

@Suite("macOS Onboarding Tutorial & Help Settings Suite")
@MainActor
struct OnboardingAndHelpAppTests {

    @Test("WorkspaceStore opens onboarding tutorial on demand and transitions cleanly from Settings")
    func workspaceStoreOnboardingAndHelpRouting() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-mac-onboarding-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let store = try WorkspaceStore(storageRootURL: rootURL, secretStore: InMemorySecretStore())
        defer { store.close() }

        #expect(!store.isDefaultAppStorageRoot)
        store.presentInitialOnboardingTutorialIfNeeded()
        #expect(!store.showOnboardingTutorialSheet)

        store.openOnboardingTutorial()
        #expect(store.showOnboardingTutorialSheet)
        #expect(store.hasActiveModalSheet)

        store.showOnboardingTutorialSheet = false
        store.openSettingsModal(subpage: "help")
        #expect(store.showAppSettingsSheet)
        #expect(store.settingsInitialSubpage == "help")
    }
}
