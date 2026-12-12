import CurioCore
import Foundation

/// Shared `@MainActor` coordinator ensuring the macOS app window, Siri / Apple Shortcuts (`AppIntents`),
/// URL deep links (`curio://`), and the Local Loopback Data Bridge API all operate on the exact same live `WorkspaceStore`.
@MainActor
public final class CurioAppEnvironment {
    public static let shared = CurioAppEnvironment()

    public private(set) var store: WorkspaceStore
    public private(set) var dataBridge: LocalDataBridgeServer
    private var testingStoreOverride: WorkspaceStore?

    private init() {
        let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        if isRunningTests {
            let testRoot = FileManager.default.temporaryDirectory
                .appendingPathComponent("CurioHostSandbox-\(UUID().uuidString)", isDirectory: true)
            let memSecrets = InMemorySecretStore()
            let sandboxStore = try! WorkspaceStore(storageRootURL: testRoot, secretStore: memSecrets)
            self.store = sandboxStore
            self.dataBridge = LocalDataBridgeServer(store: sandboxStore, secretStore: memSecrets)
        } else {
            let resolvedStore: WorkspaceStore
            do {
                resolvedStore = try WorkspaceStore()
            } catch {
                let fallbackRoot = FileManager.default.temporaryDirectory
                    .appendingPathComponent("CurioRecovery-\(UUID().uuidString)", isDirectory: true)
                resolvedStore = try! WorkspaceStore(
                    storageRootURL: fallbackRoot,
                    secretStore: InMemorySecretStore()
                )
                resolvedStore.alertBannerMessage = "Opened temporary recovery workspace: \(error.localizedDescription)"
            }
            self.store = resolvedStore
            self.dataBridge = LocalDataBridgeServer(store: resolvedStore)
        }
        CurioShortcutsRuntimeRegistry.shared.activeStore = self.store
    }

    /// Returns the active `WorkspaceStore` (or the isolated test override during unit test execution).
    public var activeStore: WorkspaceStore {
        testingStoreOverride ?? store
    }

    /// Temporarily binds an isolated `WorkspaceStore` so `AppIntents` can be unit-tested end-to-end without touching user data.
    public func setTestingStoreOverride(_ overrideStore: WorkspaceStore?) {
        self.testingStoreOverride = overrideStore
        CurioShortcutsRuntimeRegistry.shared.activeStore = overrideStore ?? store
    }
}
