import CurioCore
import SwiftUI

@main
struct CurioWatchApp: App {
    @State private var store = WatchWorkspaceStore.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        WatchSessionClient.shared.bind(to: WatchWorkspaceStore.shared)
    }

    var body: some Scene {
        WindowGroup {
            WatchRootView(store: store)
                .onOpenURL { url in
                    handleWatchDeepLink(url)
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase != .active {
                        store.lockAllProtectedCollections()
                        store.refreshComplicationSnapshot()
                    } else {
                        WatchSessionClient.shared.activateIfNeeded()
                    }
                }
        }
    }

    private func handleWatchDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "curio" else { return }
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let queryDict = Dictionary(
            uniqueKeysWithValues: (comps?.queryItems ?? []).compactMap { item -> (String, String)? in
                guard let v = item.value else { return nil }
                return (item.name, v)
            }
        )

        switch url.host?.lowercased() {
        case "collection":
            if let idStr = queryDict["id"], let uuid = UUID(uuidString: idStr) {
                store.selectedDestination = .collection(uuid)
            }
        case "timer", "stopwatch":
            store.selectedDestination = .activeStopwatch
        case "workflows":
            store.selectedDestination = .workflows
        case "workflow":
            store.selectedDestination = .workflows
            if let idStr = queryDict["id"],
               let uuid = UUID(uuidString: idStr),
               let preset = store.workflows.first(where: { $0.id == uuid }) {
                store.triggerWorkflow(preset)
            }
        default:
            break
        }
    }
}
