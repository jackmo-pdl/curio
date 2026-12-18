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
}
