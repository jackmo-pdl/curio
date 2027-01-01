import AppKit
import CryptoKit
import CurioCore
import Foundation
import Testing
@testable import Curio

@Suite("Audit API App-Layer Critical & High Bug Regressions", .serialized)
@MainActor
struct AuditAPIAppBugTests {

    @Test("CURIO-024: WorkspaceStore.unlinkPeerDevice drops EpochRotationEnvelopes when offline, leaving remaining peers unable to decrypt subsequent syncs")
    func curio024_workspaceStoreOfflineUnlinkLosesEpochRotations() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-app-024-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let savedOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        let savedMailboxPath = CurioSyncSettings.shared.blindMailboxDirectoryPath
        let savedMailboxBookmark = CurioSyncSettings.shared.blindMailboxBookmarkData
        let savedICloudRelay = CurioSyncSettings.shared.isEncryptediCloudRelayEnabled
        let savedLocalPeer = CurioSyncSettings.shared.isLocalPeerSyncEnabled
        defer {
            CurioPrivacyPolicy.shared.isOfflineModeEnabled = savedOffline
            CurioSyncSettings.shared.blindMailboxDirectoryPath = savedMailboxPath
            CurioSyncSettings.shared.blindMailboxBookmarkData = savedMailboxBookmark
            CurioSyncSettings.shared.isEncryptediCloudRelayEnabled = savedICloudRelay
            CurioSyncSettings.shared.isLocalPeerSyncEnabled = savedLocalPeer
        }

        CurioPrivacyPolicy.shared.isOfflineModeEnabled = true
        CurioSyncSettings.shared.blindMailboxDirectoryPath = nil
        CurioSyncSettings.shared.blindMailboxBookmarkData = nil
        CurioSyncSettings.shared.isEncryptediCloudRelayEnabled = false
        CurioSyncSettings.shared.isLocalPeerSyncEnabled = false

        let storeA = try WorkspaceStore(
            storageRootURL: tempRoot.appendingPathComponent("hostA", isDirectory: true),
            secretStore: InMemorySecretStore()
        )
        let peerB = try CurioVaultSessionStore(
            storageRootURL: tempRoot.appendingPathComponent("peerB", isDirectory: true),
            secretStore: InMemorySecretStore()
        )
        let peerC = try CurioVaultSessionStore(
            storageRootURL: tempRoot.appendingPathComponent("peerC", isDirectory: true),
            secretStore: InMemorySecretStore()
        )
        defer {
            peerB.close()
            peerC.close()
        }

        // Link peerB and peerC to WorkspaceStore A
        let (descB, _) = try storeA.syncKeyring.createPairingSession()
        let grantB = try storeA.syncKeyring.approveJoinRequest(
            try peerB.syncKeyring.buildJoinRequest(from: descB),
            vaultKeyManager: storeA.vaultKeyManager
        )
        try peerB.syncKeyring.acceptEpochGrant(grantB, from: descB, vaultKeyManager: peerB.vaultKeyManager)

        let (descC, _) = try storeA.syncKeyring.createPairingSession()
        let grantC = try storeA.syncKeyring.approveJoinRequest(
            try peerC.syncKeyring.buildJoinRequest(from: descC),
            vaultKeyManager: storeA.vaultKeyManager
        )
        try peerC.syncKeyring.acceptEpochGrant(grantC, from: descC, vaultKeyManager: peerC.vaultKeyManager)

        // Unlink peerC while offline and without a mailbox path configured yet
        storeA.unlinkPeerDevice(peerC.syncKeyring.localDeviceDescriptor.deviceID)
        try await Task.sleep(nanoseconds: 80_000_000)
        #expect(storeA.syncKeyring.currentEpochNumber == 2)

        // Later, user connects/configures Blind Mailbox sync and runs Sync Now
        let mailboxDir = tempRoot.appendingPathComponent("mailbox", isDirectory: true)
        try FileManager.default.createDirectory(at: mailboxDir, withIntermediateDirectories: true)
        CurioSyncSettings.shared.blindMailboxDirectoryPath = mailboxDir.path

        await storeA.synchronizeLinkedDevicesNow()

        // Remaining peerB syncs against mailboxDir: must receive queued .curiorot notice and advance to epoch 2
        let pullResB = try BlindMailboxSyncRelay().synchronize(
            using: peerB.syncCoordinator,
            directoryURL: mailboxDir
        )

        do {
            #expect(peerB.syncKeyring.currentEpochNumber == 2)
            #expect(pullResB.pulled >= 1)
        }
    }

    @Test("CURIO-025: WorkspaceStore.synchronizeLinkedDevicesNow must resolve CurioSyncSettings.blindMailboxBookmarkData instead of relying solely on raw path string")
    func curio025_workspaceStoreResolvesBlindMailboxBookmarkDataAcrossMovesAndRelaunch() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-app-025-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let savedMailboxPath = CurioSyncSettings.shared.blindMailboxDirectoryPath
        let savedMailboxBookmark = CurioSyncSettings.shared.blindMailboxBookmarkData
        let savedICloudRelay = CurioSyncSettings.shared.isEncryptediCloudRelayEnabled
        let savedLocalPeer = CurioSyncSettings.shared.isLocalPeerSyncEnabled
        defer {
            CurioSyncSettings.shared.blindMailboxDirectoryPath = savedMailboxPath
            CurioSyncSettings.shared.blindMailboxBookmarkData = savedMailboxBookmark
            CurioSyncSettings.shared.isEncryptediCloudRelayEnabled = savedICloudRelay
            CurioSyncSettings.shared.isLocalPeerSyncEnabled = savedLocalPeer
        }

        CurioSyncSettings.shared.isEncryptediCloudRelayEnabled = false
        CurioSyncSettings.shared.isLocalPeerSyncEnabled = false

        let origMailboxDir = tempRoot.appendingPathComponent("OriginalMailbox", isDirectory: true)
        let movedMailboxDir = tempRoot.appendingPathComponent("MovedBookmarkedMailbox", isDirectory: true)
        try FileManager.default.createDirectory(at: origMailboxDir, withIntermediateDirectories: true)

        let bookmark = try origMailboxDir.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        try FileManager.default.moveItem(at: origMailboxDir, to: movedMailboxDir)

        // Bookmark resolves to movedMailboxDir, while blindMailboxDirectoryPath is nil / stale across relaunch
        CurioSyncSettings.shared.blindMailboxBookmarkData = bookmark
        CurioSyncSettings.shared.blindMailboxDirectoryPath = nil

        let storeA = try WorkspaceStore(
            storageRootURL: tempRoot.appendingPathComponent("hostA", isDirectory: true),
            secretStore: InMemorySecretStore()
        )
        let peerB = try CurioVaultSessionStore(
            storageRootURL: tempRoot.appendingPathComponent("peerB", isDirectory: true),
            secretStore: InMemorySecretStore()
        )
        defer { peerB.close() }

        let (descB, _) = try storeA.syncKeyring.createPairingSession()
        let grantB = try storeA.syncKeyring.approveJoinRequest(
            try peerB.syncKeyring.buildJoinRequest(from: descB),
            vaultKeyManager: storeA.vaultKeyManager
        )
        try peerB.syncKeyring.acceptEpochGrant(grantB, from: descB, vaultKeyManager: peerB.vaultKeyManager)

        await storeA.synchronizeLinkedDevicesNow()

        let syncedFiles = (try? FileManager.default.contentsOfDirectory(at: movedMailboxDir, includingPropertiesForKeys: nil)) ?? []
        let envCount = syncedFiles.filter { $0.pathExtension == "curioenv" }.count

        do {
            #expect(envCount >= 1)
        }
    }

    @Test("CURIO-039: CurioProStore cold launch in .appStore channel lacks Keychain-cached Pro entitlement before async StoreKit task completes")
    func curio039_coldLaunchCurioProStoreEntitlementRace() throws {
        let secrets = InMemorySecretStore()
        // Persist Pro worker/StoreKit entitlement evidence in Keychain prior to cold launch
        try secrets.writeData(Data("verified-storekit-jws".utf8), account: SecretFieldCipher.workerProAuthAccount)

        let coldLaunchProStore = CurioProStore(
            channel: .appStore,
            secretStore: secrets
        )

        do {
            #expect(coldLaunchProStore.isProUnlocked == true)
            #expect(coldLaunchProStore.canInsertDocuments(currentCountInCollection: 100, adding: 1) == true)
        }
    }

    @Test("macOS top-level Device Sync opens LinkedDevicesSyncSheet from root WorkspaceStore, routes curio://sync, and remains unlocked on Free Tier")
    func macTopLevelDeviceSyncRootSheetAndFreeTierSync() async throws {
        let rootDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-top-level-sync-\(UUID().uuidString)", isDirectory: true)
        let storeADir = rootDir.appendingPathComponent("storeA", isDirectory: true)
        let peerBDir = rootDir.appendingPathComponent("peerB", isDirectory: true)
        let mailboxDir = rootDir.appendingPathComponent("mailbox", isDirectory: true)
        try FileManager.default.createDirectory(at: storeADir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: peerBDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: mailboxDir, withIntermediateDirectories: true)
        let savedMailboxPath = CurioSyncSettings.shared.blindMailboxDirectoryPath
        let savedMailboxBookmark = CurioSyncSettings.shared.blindMailboxBookmarkData
        let savedICloudRelay = CurioSyncSettings.shared.isEncryptediCloudRelayEnabled
        let savedLocalPeer = CurioSyncSettings.shared.isLocalPeerSyncEnabled
        let savedAllowURL = CurioPrivacyPolicy.shared.allowExternalURLScheme
        defer {
            CurioSyncSettings.shared.blindMailboxDirectoryPath = savedMailboxPath
            CurioSyncSettings.shared.blindMailboxBookmarkData = savedMailboxBookmark
            CurioSyncSettings.shared.isEncryptediCloudRelayEnabled = savedICloudRelay
            CurioSyncSettings.shared.isLocalPeerSyncEnabled = savedLocalPeer
            CurioPrivacyPolicy.shared.allowExternalURLScheme = savedAllowURL
            try? FileManager.default.removeItem(at: rootDir)
        }

        CurioSyncSettings.shared.isEncryptediCloudRelayEnabled = false
        CurioSyncSettings.shared.isLocalPeerSyncEnabled = false

        let freeSecrets = InMemorySecretStore()
        let freeProStore = CurioProStore(
            channel: .appStore,
            secretStore: freeSecrets,
            testingOverrideUnlocked: false
        )
        #expect(freeProStore.isProUnlocked == false)

        let storeA = try WorkspaceStore(
            storageRootURL: storeADir,
            secretStore: freeSecrets,
            proStore: freeProStore
        )
        #expect(storeA.proStore.isProUnlocked == false)
        #expect(storeA.hasLinkedSyncPeers == false)
        #expect(storeA.linkedSyncPeerCount == 0)
        #expect(storeA.compactSyncStatusPillLabel == "Sync")
        #expect(storeA.homeSyncVisualState == .inactive)
        #expect(storeA.syncKeyring.hasPersistedIdentityOrPeers == false)
        #expect(storeA.showLinkedDevicesSheet == false)

        // 1. Direct root presentation via top-level sidebar / Workspace Home / Tools menu action
        storeA.openLinkedDevicesSheet()
        #expect(storeA.showLinkedDevicesSheet == true)
        #expect(storeA.hasActiveModalSheet == true)
        #expect(storeA.hasActiveModalSheetOrAlert == true)

        // 2. App Lock transient sheet dismissal clears showLinkedDevicesSheet
        storeA.dismissTransientSheetsForAppLock()
        #expect(storeA.showLinkedDevicesSheet == false)

        // 3. External URL routing (`curio://sync`) opens root LinkedDevicesSyncSheet
        CurioPrivacyPolicy.shared.allowExternalURLScheme = true
        storeA.handleIncomingURL(try #require(URL(string: "curio://sync")))
        #expect(storeA.showLinkedDevicesSheet == true)

        // 4. Pairing and Blind Mailbox sync work end-to-end on Free Tier without Curio Pro
        CurioSyncSettings.shared.blindMailboxBookmarkData = nil
        CurioSyncSettings.shared.blindMailboxDirectoryPath = mailboxDir.path

        let peerB = try CurioVaultSessionStore(storageRootURL: peerBDir, secretStore: InMemorySecretStore())
        defer { peerB.close() }
        let (descB, _) = try storeA.syncKeyring.createPairingSession()
        let grantB = try storeA.syncKeyring.approveJoinRequest(
            try peerB.syncKeyring.buildJoinRequest(from: descB),
            vaultKeyManager: storeA.vaultKeyManager
        )
        try peerB.syncKeyring.acceptEpochGrant(grantB, from: descB, vaultKeyManager: peerB.vaultKeyManager)

        #expect(storeA.hasLinkedSyncPeers == true)
        #expect(storeA.linkedSyncPeerCount == 1)
        #expect(storeA.syncToolbarHelpText.contains("1 linked device"))

        let prevLocal = CurioSyncSettings.shared.isLocalPeerSyncEnabled
        let previCloud = CurioSyncSettings.shared.isEncryptediCloudRelayEnabled
        defer {
            CurioSyncSettings.shared.isLocalPeerSyncEnabled = prevLocal
            CurioSyncSettings.shared.isEncryptediCloudRelayEnabled = previCloud
        }

        CurioSyncSettings.shared.isLocalPeerSyncEnabled = true
        CurioSyncSettings.shared.isEncryptediCloudRelayEnabled = true
        #expect(storeA.activeSyncModesSummary == "Local Wi-Fi + iCloud Relay")
        #expect(storeA.compactSyncStatusPillLabel == "1 Linked")
        #expect(storeA.homeSyncVisualState == .active)
        #expect(storeA.homeSyncStatusTooltip.contains("Sync Active"))

        storeA.lastSyncErrorMessage = "Simulated relay error"
        #expect(storeA.homeSyncVisualState == .error)
        #expect(storeA.homeSyncVisualState.symbolName == "exclamationmark.arrow.triangle.2.circlepath")
        #expect(storeA.homeSyncStatusTooltip.contains("Simulated relay error"))
        storeA.lastSyncErrorMessage = nil

        CurioSyncSettings.shared.isLocalPeerSyncEnabled = false
        CurioSyncSettings.shared.isEncryptediCloudRelayEnabled = false
        #expect(storeA.activeSyncModesSummary == "Off")
        #expect(storeA.compactSyncStatusPillLabel == "Paused")
        #expect(storeA.homeSyncVisualState == .inactive)

        CurioSyncSettings.shared.isLocalPeerSyncEnabled = prevLocal
        CurioSyncSettings.shared.isEncryptediCloudRelayEnabled = previCloud

        CurioTipKitCoordinator.configureIfNeeded(resetForTesting: true)
        #expect(CurioHomeSyncStatusTip.hasUsedSyncService == false)
        await storeA.synchronizeLinkedDevicesNow()
        #expect(CurioHomeSyncStatusTip.hasUsedSyncService == true)
        CurioTipKitCoordinator.setHomeSyncTipSurfaceReady(true)
        #expect(CurioHomeSyncStatusTip.isHomeReadyForSyncTip == true)
        let syncedFiles = (try? FileManager.default.contentsOfDirectory(at: mailboxDir, includingPropertiesForKeys: nil)) ?? []
        let envCount = syncedFiles.filter { $0.pathExtension == "curioenv" }.count
        #expect(envCount >= 1)
    }
}
