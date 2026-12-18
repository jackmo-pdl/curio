import AppKit
import CryptoKit
import CurioCore
import Foundation
import Testing
@testable import Curio

@Suite("Audit Importing macOS App-Layer Bug Regressions", .serialized)
@MainActor
struct AuditImportingAppBugTests {

    @Test("CURIO-025: WorkspaceStore.synchronizeLinkedDevicesNow resolves persisted blindMailboxBookmarkData across folder moves and relaunches")
    func curio025WorkspaceStoreSynchronizeResolvesBlindMailboxBookmarkData() async throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory
            .appendingPathComponent("curio-app-audit-025-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let settings = CurioSyncSettings.shared
        let prevPath = settings.blindMailboxDirectoryPath
        let prevBookmark = settings.blindMailboxBookmarkData
        let prevICloud = settings.isEncryptediCloudRelayEnabled
        let prevP2P = settings.isLocalPeerSyncEnabled
        defer {
            settings.blindMailboxDirectoryPath = prevPath
            settings.blindMailboxBookmarkData = prevBookmark
            settings.isEncryptediCloudRelayEnabled = prevICloud
            settings.isLocalPeerSyncEnabled = prevP2P
        }

        settings.isEncryptediCloudRelayEnabled = false
        settings.isLocalPeerSyncEnabled = false

        let storeA = try WorkspaceStore(
            storageRootURL: tempRoot.appendingPathComponent("DeviceA", isDirectory: true),
            secretStore: InMemorySecretStore()
        )
        defer { storeA.close() }

        let storeB = try WorkspaceStore(
            storageRootURL: tempRoot.appendingPathComponent("DeviceB", isDirectory: true),
            secretStore: InMemorySecretStore()
        )
        defer { storeB.close() }

        // Pair Device A and Device B
        let (session, _) = try storeA.syncKeyring.createPairingSession(localHost: nil, localPort: nil)
        let joinReq = try storeB.syncKeyring.buildJoinRequest(from: session)
        let grant = try storeA.syncKeyring.approveJoinRequest(joinReq, vaultKeyManager: storeA.vaultKeyManager)
        try storeB.syncKeyring.acceptEpochGrant(grant, from: session, vaultKeyManager: storeB.vaultKeyManager)

        // Create a new collection + document on Device A and push an encrypted envelope to the Blind Mailbox folder
        let initialMailboxDir = tempRoot.appendingPathComponent("MailboxBeforeRelaunch", isDirectory: true)
        try fm.createDirectory(at: initialMailboxDir, withIntermediateDirectories: true)

        let colA = try storeA.coreStore.createBlankCollection(name: "Sandboxed Mailbox Imports", scheduleSync: false)
        let syncedDoc = try #require(
            try storeA.coreStore.createDocument(in: colA.id, defaultTitle: "Synced Across Relaunch", scheduleSync: false)
        )
        let pushResult = try storeA.blindMailboxRelay.synchronize(
            using: storeA.syncCoordinator,
            directoryURL: initialMailboxDir
        )
        #expect(pushResult.pushed >= 1)

        // Persist a bookmark to the selected folder; simulate relaunch where only bookmark access is valid (or folder moved)
        let bookmarkData = try initialMailboxDir.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        let relocatedMailboxDir = tempRoot.appendingPathComponent("MailboxAfterRelaunch", isDirectory: true)
        try fm.moveItem(at: initialMailboxDir, to: relocatedMailboxDir)

        settings.blindMailboxBookmarkData = bookmarkData
        settings.blindMailboxDirectoryPath = nil

        await storeB.synchronizeLinkedDevicesNow(silent: true)

        do {
            #expect(storeB.documentsByID[syncedDoc.id] != nil)
        }
    }

    @Test("CURIO-039: Cold-launch CurioProStore in App Store channel honors cached verified Pro entitlement before async StoreKit 2 task completes")
    func curio039ColdLaunchAppStoreProEntitlementCachePreventsCSVSpoolTruncation() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory
            .appendingPathComponent("curio-app-audit-039-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let secrets = InMemorySecretStore()
        // Simulate a verified StoreKit 2 Pro entitlement JWS/flag cached in Keychain from a previous launch
        try secrets.writeData(Data("verified-pro-entitlement".utf8), account: SecretFieldCipher.workerProAuthAccount)

        let proStore = CurioProStore(channel: .appStore, secretStore: secrets)
        let workspace = try WorkspaceStore(
            storageRootURL: tempRoot.appendingPathComponent("Vault", isDirectory: true),
            secretStore: secrets,
            proStore: proStore
        )
        defer { workspace.close() }

        let spoolQueue = WebClipSpoolQueue(
            overrideDirectoryURL: tempRoot.appendingPathComponent("Spool", isDirectory: true),
            overrideSymmetricKey: SymmetricKey(size: .bits256)
        )
        var csvLines = ["Title,Index"]
        for idx in 1...115 {
            csvLines.append("Row \(idx),\(idx)")
        }
        try spoolQueue.enqueueCSVImportDraft(
            ShareCSVImportDraftPayload(
                suggestedName: "ProColdLaunchImport",
                csvData: Data(csvLines.joined(separator: "\n").utf8)
            )
        )

        // Synchronous cold-launch spool drain runs before unstructured `checkCurrentEntitlements()` task resolves
        let effectiveCap = proStore.isProUnlocked ? nil : CurioProStore.freeDocumentCapPerCollection
        let importedCols = try workspace.coreStore.drainPendingShareCSVSpool(
            freeTierCapPerCollection: effectiveCap,
            queue: spoolQueue
        )
        let importedCol = try #require(importedCols.first)

        do {
            #expect(proStore.isProUnlocked == true)
            #expect(workspace.coreStore.documents(in: importedCol.id).count == 115)
        }
    }
}
