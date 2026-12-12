import CurioCore
import SwiftUI

@main
struct CurioiOSApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var store: MobileWorkspaceStore = MobileWorkspaceStore.shared

    init() {
        CurioShortcutsRuntimeRegistry.shared.activeStore = MobileWorkspaceStore.shared
    }

    var body: some Scene {
        WindowGroup {
            CurioiOSRootView(store: store)
                .onOpenURL { url in
                    store.handleIncomingURL(url)
                }
                .onChange(of: scenePhase) { _, newPhase in
                    store.handleScenePhaseChange(newPhase)
                }
        }
    }
}
