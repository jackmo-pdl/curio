import AppIntents
import CurioCore
import SwiftUI
import UIKit
import UserNotifications

@MainActor
final class CurioiOSSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        if let shortcutItem = connectionOptions.shortcutItem {
            _ = MobileWorkspaceStore.shared.handleHomeScreenQuickAction(typeIdentifier: shortcutItem.type)
        }
    }

    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        let handled = MobileWorkspaceStore.shared.handleHomeScreenQuickAction(typeIdentifier: shortcutItem.type)
        completionHandler(handled)
    }
}

@MainActor
final class CurioiOSAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            UNUserNotificationCenter.current().delegate = self
        }
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil,
           ZeroKnowledgeiCloudRelay.isCloudKitContainerEntitled,
           CurioSyncSettings.shared.isEncryptediCloudRelayEnabled,
           !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            application.registerForRemoteNotifications()
        }
        return true
    }

    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        guard CurioSyncSettings.shared.isEncryptediCloudRelayEnabled,
              !CurioPrivacyPolicy.shared.isOfflineModeEnabled else {
            completionHandler(.noData)
            return
        }
        Task { @MainActor in
            await MobileWorkspaceStore.shared.synchronizeLinkedDevicesNow(silentToast: true)
            completionHandler(.newData)
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let deepLink = response.notification.request.content.userInfo["curioDeepLink"] as? String
        if let deepLink, let url = URL(string: deepLink) {
            Task { @MainActor in
                MobileWorkspaceStore.shared.handleIncomingURL(url)
            }
        }
        completionHandler()
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = CurioiOSSceneDelegate.self
        return config
    }
}

@main
struct CurioiOSApp: App {
    @UIApplicationDelegateAdaptor(CurioiOSAppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var store: MobileWorkspaceStore = MobileWorkspaceStore.shared
    @State private var externalRestoreSecret: String = ""

    init() {
        CurioMobileNavigationBarTypography.configureGlobalAppearance()
        let sharedStore = MobileWorkspaceStore.shared
        CurioShortcutsRuntimeRegistry.shared.activeStore = sharedStore
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            CurioPrivacyPolicy.shared.useBlindShortcutAliases = false
            sharedStore.proStore.startLifecycleListeners()
            CurioShortcutsProvider.updateAppShortcutParameters()
            CurioTipKitCoordinator.configureIfNeeded()
        }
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
                .alert("Decrypt .curioarchive", isPresented: $store.showExternalRestoreDecryptAlert) {
                    SecureField("Passphrase or 28-character Key", text: $externalRestoreSecret)
                    Button("Cancel", role: .cancel) {
                        externalRestoreSecret = ""
                        store.pendingExternalRestoreData = nil
                    }
                    Button("Restore") {
                        let secret = externalRestoreSecret
                        externalRestoreSecret = ""
                        if let data = store.pendingExternalRestoreData {
                            do {
                                let arch = try CSVAndJSONCodec.decodeEncryptedWorkspaceArchive(data, secret: secret)
                                try store.restoreWorkspaceArchive(arch)
                                store.showToast("Restored encrypted backup")
                            } catch {
                                store.showToast(error.localizedDescription)
                            }
                        }
                        store.pendingExternalRestoreData = nil
                    }
                } message: {
                    Text("Enter the passphrase or 28-character Decryption Key used to seal this backup.")
                }
        }
    }
}
