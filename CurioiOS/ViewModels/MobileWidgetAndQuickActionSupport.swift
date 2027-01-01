import CurioCore
import Foundation
import UIKit
import WidgetKit

// MARK: - iOS & iPadOS 5-Slot Navigation Tab Constants & Widget / Quick Action Support

public enum CurioMobileTab {
    /// Slot 1 on iPhone (`Home`) and SplitView workspace mode on iPad.
    public static let home: Int = 0
    /// `All Pinned` split-view mode on regular-width iPad.
    public static let padAllPinned: Int = 1
    /// `Sync` split-view mode on regular-width iPad.
    public static let padSync: Int = 2
    /// `Settings` split-view mode on regular-width iPad.
    public static let padSettings: Int = 3
    /// Trailing detached Liquid Glass `Search` tab on iPhone.
    public static let search: Int = 4
    /// Slot 2 on iPhone: dedicated decluttered `Collections` database tab.
    public static let collections: Int = 5
    /// Slot 3 on iPhone: dedicated `Notes` & lockable notebooks tab.
    public static let notes: Int = 6
    /// Slot 4 on iPhone: dedicated `Barcodes` saved library, generator & scanner tab.
    public static let barcodes: Int = 7
}

public struct MobileQuickNewDocRequest: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let collectionID: UUID
    public let prefillCatalogQuery: String?

    public init(id: UUID = UUID(), collectionID: UUID, prefillCatalogQuery: String? = nil) {
        self.id = id
        self.collectionID = collectionID
        self.prefillCatalogQuery = prefillCatalogQuery
    }
}

public enum CurioHomeScreenQuickActionKind: String, CaseIterable, Sendable {
    case newDocument = "com.curiodb.quickaction.newDocument"
    case scanBarcode = "com.curiodb.quickaction.scanBarcode"
    case pinnedDocuments = "com.curiodb.quickaction.pinnedDocuments"
    case searchCollections = "com.curiodb.quickaction.searchCollections"

    @MainActor
    public static func registerStaticQuickActions() {
        UIApplication.shared.shortcutItems = [
            UIApplicationShortcutItem(
                type: Self.newDocument.rawValue,
                localizedTitle: "New Document",
                localizedSubtitle: nil,
                icon: UIApplicationShortcutIcon(systemImageName: "plus.circle")
            ),
            UIApplicationShortcutItem(
                type: Self.scanBarcode.rawValue,
                localizedTitle: "Scan Barcode",
                localizedSubtitle: "ISBN & media lookup",
                icon: UIApplicationShortcutIcon(systemImageName: "barcode.viewfinder")
            ),
            UIApplicationShortcutItem(
                type: Self.pinnedDocuments.rawValue,
                localizedTitle: "Pinned Documents",
                localizedSubtitle: nil,
                icon: UIApplicationShortcutIcon(systemImageName: "pin")
            ),
            UIApplicationShortcutItem(
                type: Self.searchCollections.rawValue,
                localizedTitle: "Search Collections",
                localizedSubtitle: nil,
                icon: UIApplicationShortcutIcon(systemImageName: "magnifyingglass")
            )
        ]
    }
}

@MainActor
extension MobileWorkspaceStore {
    internal func configureWidgetsAndQuickActionsOnLaunch() {
        CurioLockVaultsDarwinNotifier.startObserving()

        let router = CurioWidgetActionRouter.shared
        router.onOpenNewDocument = { [weak self] targetColID in
            self?.performAfterAppUnlockIfNeeded {
                self?.presentQuickNewDocumentSheet(in: targetColID)
            }
        }
        router.onOpenBarcodeScanner = { [weak self] targetColID in
            self?.performAfterAppUnlockIfNeeded {
                self?.presentGlobalBarcodeScanner(for: targetColID)
            }
        }
        router.onOpenPinned = { [weak self] in
            self?.performAfterAppUnlockIfNeeded {
                self?.vaultSessionOpenPinned()
            }
        }
        router.onOpenWorkspaceHome = { [weak self] in
            self?.performAfterAppUnlockIfNeeded {
                self?.vaultSessionOpenWorkspaceHome()
            }
        }
        router.onOpenSearch = { [weak self] in
            self?.performAfterAppUnlockIfNeeded {
                self?.vaultSessionFocusGlobalSearch(collectionID: nil)
            }
        }
        router.onLockProtectedVaults = { [weak self] in
            guard let self else { return false }
            if CurioPrivacyPolicy.shared.isAppLockEnabled {
                self.lockAppNow()
            } else {
                self.lockAllProtectedCollections()
            }
            return true
        }

        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            CurioHomeScreenQuickActionKind.registerStaticQuickActions()
            scheduleWidgetSnapshotRefresh(delayNanoseconds: 50_000_000)
        }
    }

    public func scheduleWidgetSnapshotRefresh(delayNanoseconds: UInt64 = 300_000_000) {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        widgetSnapshotDebounceTask?.cancel()
        widgetSnapshotDebounceTask = Task { @MainActor [weak self] in
            if delayNanoseconds > 0 {
                try? await Task.sleep(nanoseconds: delayNanoseconds)
            }
            guard let self, !Task.isCancelled else { return }
            self.coreStore.syncShareTargetCatalogToSpool()
            let input = self.coreStore.makeWidgetSnapshotBuildInput(
                useBlindAliases: CurioPrivacyPolicy.shared.useBlindShortcutAliases
            )
            let rootURL = self.storageRootURL
            let worker = Task.detached(priority: .utility) {
                let snapshot = input.build()
                guard !Task.isCancelled else { return }
                try? snapshot.save(fallbackDirectoryURL: rootURL)
                guard !Task.isCancelled else { return }
                snapshot.syncWidgetThumbnails(from: input.mediaVault, fallbackDirectoryURL: rootURL)
            }
            await withTaskCancellationHandler {
                await worker.value
            } onCancel: {
                worker.cancel()
            }
            guard !Task.isCancelled else { return }
            self.reconcileLocalDateNotifications(requestPermissionIfNeeded: false)
            WidgetCenter.shared.reloadAllTimelines()
            ControlCenter.shared.reloadAllControls()
        }
    }

    public func refreshWidgetSnapshotNow() {
        widgetSnapshotDebounceTask?.cancel()
        widgetSnapshotDebounceTask = nil
        coreStore.syncShareTargetCatalogToSpool()
        let snapshot = coreStore.buildWidgetSnapshot(useBlindAliases: CurioPrivacyPolicy.shared.useBlindShortcutAliases)
        try? snapshot.save(fallbackDirectoryURL: storageRootURL)
        snapshot.syncWidgetThumbnails(from: coreStore.mediaVault, fallbackDirectoryURL: storageRootURL)
        reconcileLocalDateNotifications(requestPermissionIfNeeded: false)
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()
    }

    // MARK: - Multi-Stack Navigation Hygiene & Phone Tab Routing

    public func scrubAllNavigationPaths(_ isIncluded: (MobileNavigationRoute) -> Bool) {
        homeNavPath = homeNavPath.filter(isIncluded)
        collectionsTabNavPath = collectionsTabNavPath.filter(isIncluded)
        notesTabNavPath = notesTabNavPath.filter(isIncluded)
    }

    public func openCollectionsTabOnPhone() {
        showingPadWorkspaceHome = false
        selectedTab = CurioMobileTab.collections
        collectionsTabNavPath.removeAll()
    }

    public func openNotesTabOnPhone() {
        showingPadWorkspaceHome = false
        selectedTab = CurioMobileTab.notes
        notesTabNavPath.removeAll()
    }

    public func openBarcodesTabOnPhone() {
        showingPadWorkspaceHome = false
        selectedTab = CurioMobileTab.barcodes
    }

    // MARK: - Quick Action & Control Action Presentation

    public func handleHomeScreenQuickAction(typeIdentifier: String) -> Bool {
        guard let kind = CurioHomeScreenQuickActionKind(rawValue: typeIdentifier) else {
            return false
        }
        performAfterAppUnlockIfNeeded { [weak self] in
            guard let self else { return }
            switch kind {
            case .newDocument:
                self.presentQuickNewDocumentSheet(in: nil)
            case .scanBarcode:
                self.presentGlobalBarcodeScanner(for: nil)
            case .pinnedDocuments:
                self.vaultSessionOpenPinned()
            case .searchCollections:
                self.vaultSessionFocusGlobalSearch(collectionID: nil)
            }
        }
        return true
    }

    public func resolveQuickCaptureCollectionID(preferredID: UUID?, preferCatalogAutoFill: Bool = false) -> UUID? {
        if let preferredID,
           let col = collections.first(where: { $0.id == preferredID }),
           coreStore.isCollectionUnlocked(col),
           (col.containerKind != .webClips || !CurioPrivacyPolicy.shared.isOfflineModeEnabled) {
            return col.id
        }
        if let active = activeCollection,
           coreStore.isCollectionUnlocked(active),
           active.containerKind != .webClips,
           (!preferCatalogAutoFill || active.autoFillEnabled) {
            return active.id
        }
        if preferCatalogAutoFill,
           let catalogCol = collections.first(where: { coreStore.isCollectionUnlocked($0) && $0.autoFillEnabled && $0.containerKind != .webClips }) {
            return catalogCol.id
        }
        return collections.first(where: { coreStore.isCollectionUnlocked($0) && $0.containerKind != .webClips })?.id
            ?? collections.first(where: { coreStore.isCollectionUnlocked($0) })?.id
    }

    public func presentQuickNewDocumentSheet(in requestedCollectionID: UUID?, prefillCatalogQuery: String? = nil) {
        if isAppLocked {
            performAfterAppUnlockIfNeeded { [weak self] in
                self?.presentQuickNewDocumentSheet(in: requestedCollectionID, prefillCatalogQuery: prefillCatalogQuery)
            }
            return
        }
        guard let targetColID = resolveQuickCaptureCollectionID(preferredID: requestedCollectionID) else {
            showToast("Unlock or create a collection first")
            return
        }
        guard proStore.canInsertDocuments(currentCountInCollection: coreStore.totalDocumentCount(in: targetColID), adding: 1) else {
            showProPaywallSheet = true
            return
        }
        selectedTab = CurioMobileTab.home
        selectedCollectionID = targetColID
        homeNavPath = [.collection(targetColID)]
        pendingQuickNewDocRequest = MobileQuickNewDocRequest(
            collectionID: targetColID,
            prefillCatalogQuery: prefillCatalogQuery
        )
    }

    public func presentGlobalBarcodeScanner(for requestedCollectionID: UUID?) {
        if isAppLocked {
            performAfterAppUnlockIfNeeded { [weak self] in
                self?.presentGlobalBarcodeScanner(for: requestedCollectionID)
            }
            return
        }
        let targetColID = resolveQuickCaptureCollectionID(preferredID: requestedCollectionID, preferCatalogAutoFill: true)
        showGlobalBarcodeScannerSheet = false
        pendingBarcodeTargetCollectionID = nil
        openBarcodeStudio(
            tab: .scan,
            preferredCollectionID: targetColID
        )
    }

    public func handleCompletedGlobalBarcodeScan(_ scannedCode: String) {
        let targetID = pendingBarcodeTargetCollectionID
        pendingBarcodeTargetCollectionID = nil
        showGlobalBarcodeScannerSheet = false
        openBarcodeStudio(
            tab: .scan,
            payload: scannedCode,
            preferredCollectionID: targetID
        )
    }

    // MARK: Extended CurioPlatformHostDelegate Hooks

    public func vaultSessionPresentNewDocumentSheet(collectionID: UUID) {
        presentQuickNewDocumentSheet(in: collectionID)
    }

    public func vaultSessionPresentBarcodeScanner(collectionID: UUID?) {
        presentGlobalBarcodeScanner(for: collectionID)
    }

    public func updateHorizontalSizeClass(isCompact: Bool) {
        let wasCompact = isCompactHorizontalLayout
        isCompactHorizontalLayout = isCompact
        guard wasCompact != isCompact else { return }
        if isCompact {
            switch selectedTab {
            case CurioMobileTab.padAllPinned:
                selectedTab = CurioMobileTab.home
                if homeNavPath.last != .allPinned {
                    homeNavPath = [.allPinned]
                }
            case CurioMobileTab.padSync:
                selectedTab = CurioMobileTab.home
                openSyncHubModal()
            case CurioMobileTab.padSettings:
                selectedTab = CurioMobileTab.home
                openSettingsModal()
            default:
                break
            }
        } else {
            switch selectedTab {
            case CurioMobileTab.search:
                selectedTab = CurioMobileTab.home
                isGlobalSearchPresented = true
            case CurioMobileTab.home where homeNavPath.last == .allPinned:
                homeNavPath.removeLast()
                selectedTab = CurioMobileTab.padAllPinned
            case CurioMobileTab.collections:
                showingPadWorkspaceHome = false
                collectionsTabNavPath.removeAll()
                selectedTab = CurioMobileTab.home
            case CurioMobileTab.notes:
                showingPadWorkspaceHome = false
                if let active = activeCollection, active.containerKind.isNoteContainer {
                    // Keep active notebook focused in split view
                } else if let qn = quickNotesCollection {
                    selectedCollectionID = qn.id
                    selectedDocumentID = documents(in: qn.id).first?.id
                }
                notesTabNavPath.removeAll()
                selectedTab = CurioMobileTab.home
            case CurioMobileTab.barcodes:
                selectedTab = CurioMobileTab.home
            default:
                break
            }
        }
    }

    public func vaultSessionFocusGlobalSearch(collectionID: UUID?) {
        if !isCompactHorizontalLayout {
            selectedTab = CurioMobileTab.home
            if let collectionID {
                selectedCollectionID = collectionID
                homeNavPath = [.collection(collectionID)]
            } else {
                homeNavPath = []
                isGlobalSearchPresented = true
            }
        } else {
            if let collectionID {
                selectedCollectionID = collectionID
            }
            selectedTab = CurioMobileTab.search
            isGlobalSearchPresented = true
        }
    }

    public func vaultSessionOpenPinned() {
        if !isCompactHorizontalLayout {
            selectedTab = CurioMobileTab.padAllPinned
        } else {
            selectedTab = CurioMobileTab.home
            homeNavPath = [.allPinned]
        }
    }

    public func vaultSessionOpenWebClips() {
        if !isCompactHorizontalLayout {
            openWebClipsOnPad()
        } else {
            openWebClipsOnPhone()
        }
    }

    public func vaultSessionOpenWorkspaceHome() {
        if !isCompactHorizontalLayout {
            openPadWorkspaceHome()
        } else {
            showingPadWorkspaceHome = false
            selectedTab = CurioMobileTab.home
            homeNavPath.removeAll()
        }
    }

    public var shortcutsIsAppLocked: Bool {
        isAppLocked && !coreStore.hasEphemeralShortcutsAppUnlock
    }

    public func shortcutsUnlockAppForAction(
        actionName: String,
        persistForegroundUnlock: Bool = false
    ) async throws {
        coreStore.isAppLocked = isAppLocked
        try await coreStore.shortcutsUnlockAppForAction(
            actionName: actionName,
            persistForegroundUnlock: persistForegroundUnlock
        )
        if persistForegroundUnlock {
            clearDeferredIncomingURL()
            appLockStatusMessage = nil
            isAppLocked = false
            privacyRefreshRevision &+= 1
        }
    }

    // MARK: - Deferred Incoming URL Queue While App-Locked (`SEC-01`)

    private static let maxDeferredIncomingURLQueueDepth = 16

    internal func deferIncomingURLIfAppLocked(_ url: URL) -> Bool {
        guard isAppLocked else { return false }
        if url.isFileURL {
            enqueueDeferredIncomingURL(stageDeferredIncomingFileIfNeeded(url))
            return true
        }
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == "curio" || scheme == CurioRuntimeProfile.primaryURLScheme {
            enqueueDeferredIncomingURL(url)
        }
        return true
    }

    private func enqueueDeferredIncomingURL(_ url: URL) {
        while pendingDeferredIncomingURLs.count >= Self.maxDeferredIncomingURLQueueDepth {
            let evicted = pendingDeferredIncomingURLs.removeFirst()
            cleanupStagedDeferredFileIfNeeded(evicted)
        }
        pendingDeferredIncomingURLs.append(url)
    }

    private func cleanupStagedDeferredFileIfNeeded(_ url: URL) {
        if url.standardizedFileURL.path.contains("/CurioDeferredImports/") {
            try? FileManager.default.removeItem(at: url)
        }
    }

    private func stageDeferredIncomingFileIfNeeded(_ url: URL) -> URL {
        // Files in /Documents/Inbox/ are already owned by our sandbox container and remain preserved until replay.
        if Self.isDocumentsInboxURL(url) {
            return url
        }
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        guard accessed, let data = try? Data(contentsOf: url) else {
            return url
        }
        let stagingDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CurioDeferredImports", isDirectory: true)
        try? FileManager.default.createDirectory(
            at: stagingDir,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: NSNumber(value: Int16(0o700))]
        )
        let stagedURL = stagingDir.appendingPathComponent("\(UUID().uuidString)-\(url.lastPathComponent)")
        do {
            try data.write(to: stagedURL, options: .atomic)
            try? FileManager.default.setAttributes(
                [.posixPermissions: NSNumber(value: Int16(0o600))],
                ofItemAtPath: stagedURL.path
            )
            return stagedURL
        } catch {
            // Fall back to original URL if temporary staging directory is unavailable
            return url
        }
    }

    internal func replayDeferredIncomingURLAfterUnlock() {
        guard !isAppLocked, !pendingDeferredIncomingURLs.isEmpty else { return }
        let queued = pendingDeferredIncomingURLs
        pendingDeferredIncomingURLs.removeAll()
        for (index, deferredURL) in queued.enumerated() {
            if isAppLocked {
                for remaining in queued[index...] {
                    enqueueDeferredIncomingURL(remaining)
                }
                break
            }
            defer { cleanupStagedDeferredFileIfNeeded(deferredURL) }
            handleIncomingURL(deferredURL)
        }
    }

    internal func clearDeferredIncomingURL() {
        guard !pendingDeferredIncomingURLs.isEmpty else { return }
        let queued = pendingDeferredIncomingURLs
        pendingDeferredIncomingURLs.removeAll()
        for deferredURL in queued {
            cleanupStagedDeferredFileIfNeeded(deferredURL)
        }
    }

    // MARK: - Live Sync Status Pill & Top-Level Sync / Settings Modal Access

    public var linkedSyncPeerCount: Int {
        let _ = syncStatusRevision
        guard syncKeyring.hasPersistedIdentityOrPeers else { return 0 }
        return syncKeyring.trustedPeers.count
    }

    public var hasLinkedSyncPeers: Bool {
        linkedSyncPeerCount > 0
    }

    public var canRunSameAppleIDCloudAutoSync: Bool {
        let settings = CurioSyncSettings.shared
        return settings.isEncryptediCloudRelayEnabled
            && settings.isSameAppleIDAutoSyncEnabled
            && !CurioPrivacyPolicy.shared.isOfflineModeEnabled
            && iCloudRelay.isReadyWithoutFolderPrompt
    }

    public var isThisDeviceRevokedFromSameAppleIDSync: Bool {
        let _ = syncStatusRevision
        return iCloudRelay.isLocalDeviceRevokedFromSameAppleIDCluster
    }

    public func reconnectThisDeviceToSameAppleIDSync() {
        do {
            try syncKeyring.rotateLocalDeviceIdentityForSameAppleIDReconnect()
            lastSyncErrorMessage = nil
            lastSyncSummary = "Reconnecting to Encrypted iCloud Sync…"
            syncStatusRevision &+= 1
            Task { await synchronizeLinkedDevicesNow() }
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public var hasEnabledSyncMode: Bool {
        let _ = syncStatusRevision
        let syncSettings = CurioSyncSettings.shared
        return syncSettings.isLocalPeerSyncEnabled || syncSettings.isEncryptediCloudRelayEnabled
    }

    public var activeSyncModesSummary: String {
        let _ = syncStatusRevision
        let syncSettings = CurioSyncSettings.shared
        switch (syncSettings.isLocalPeerSyncEnabled, syncSettings.isEncryptediCloudRelayEnabled) {
        case (true, true):
            return "Local Wi-Fi + iCloud Relay"
        case (true, false):
            return "Local Wi-Fi"
        case (false, true):
            return "iCloud Relay"
        case (false, false):
            return "Off"
        }
    }

    public var compactSyncStatusPillLabel: String {
        let _ = syncStatusRevision
        if isSynchronizingInFlight {
            return "Syncing…"
        }
        let count = linkedSyncPeerCount
        guard count > 0 else {
            return "Sync"
        }
        guard hasEnabledSyncMode else {
            return "Paused"
        }
        return count == 1 ? "1 Linked" : "\(count) Linked"
    }

    public var hasSyncIssueOrFailure: Bool {
        let _ = syncStatusRevision
        if let err = lastSyncErrorMessage, !err.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return true
        }
        let count = linkedSyncPeerCount
        let syncSettings = CurioSyncSettings.shared
        let iCloudBlockedByOffline =
            count > 0
            && !syncSettings.isLocalPeerSyncEnabled
            && syncSettings.isEncryptediCloudRelayEnabled
            && CurioPrivacyPolicy.shared.isOfflineModeEnabled
            && (syncSettings.blindMailboxDirectoryPath?.isEmpty != false)
            && syncSettings.blindMailboxBookmarkData == nil
        return iCloudBlockedByOffline
    }

    public var homeSyncVisualState: CurioHomeSyncVisualState {
        let _ = syncStatusRevision
        if hasSyncIssueOrFailure {
            return .error
        }
        if isSynchronizingInFlight {
            return .active
        }
        let count = linkedSyncPeerCount
        guard count > 0, hasEnabledSyncMode else {
            return .inactive
        }
        return .active
    }

    public var homeSyncStatusSummaryTitle: String {
        let _ = syncStatusRevision
        switch homeSyncVisualState {
        case .error:
            return "Sync Issue"
        case .active:
            if isSynchronizingInFlight {
                return "Syncing…"
            }
            let count = linkedSyncPeerCount
            return count == 1 ? "Sync Active · 1 Linked" : "Sync Active · \(count) Linked"
        case .inactive:
            let count = linkedSyncPeerCount
            return count > 0 ? "Sync Paused" : "Not Syncing"
        }
    }

    public var homeSyncStatusDetailText: String {
        let _ = syncStatusRevision
        if let err = lastSyncErrorMessage, !err.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return err
        }
        if hasSyncIssueOrFailure {
            return "Offline Mode is blocking Encrypted iCloud Relay while Local Wi-Fi sync is off."
        }
        if isSynchronizingInFlight {
            return "Synchronizing encrypted changes with linked devices…"
        }
        let count = linkedSyncPeerCount
        guard count > 0 else {
            let syncSettings = CurioSyncSettings.shared
            if syncSettings.isEncryptediCloudRelayEnabled
                && syncSettings.isSameAppleIDAutoSyncEnabled
                && !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
                if iCloudRelay.isLocalDeviceRevokedFromSameAppleIDCluster {
                    return "This device was unlinked from your iCloud sync group. Open Sync Settings to reconnect."
                }
                return "Encrypted iCloud Sync is ready — turn on Encrypted iCloud Relay on your Mac, iPhone, or iPad to connect automatically."
            }
            return "No linked devices yet. Turn on Encrypted iCloud Relay for automatic Same-Apple-ID sync, or link via QR."
        }
        guard hasEnabledSyncMode else {
            return "\(count == 1 ? "1 linked device" : "\(count) linked devices") — all sync modes are currently off."
        }
        if let summary = lastSyncSummary, !summary.isEmpty {
            return "\(activeSyncModesSummary) · \(summary)"
        }
        return "Syncing via \(activeSyncModesSummary)."
    }

    public var homeSyncStatusTooltip: String {
        "\(homeSyncStatusSummaryTitle) — \(homeSyncStatusDetailText)"
    }

    public func setLocalPeerSyncEnabled(_ enabled: Bool) {
        CurioSyncSettings.shared.isLocalPeerSyncEnabled = enabled
        if enabled {
            localPeerSync.startListening()
            scheduleAutomaticSyncIfEnabled()
        } else {
            localPeerSync.stopListening()
        }
        CurioTipKitCoordinator.markSyncServiceUsed()
        syncStatusRevision &+= 1
    }

    public func openSyncHubModal() {
        if isAppLocked {
            performAfterAppUnlockIfNeeded { [weak self] in
                self?.openSyncHubModal()
            }
            return
        }
        guard !isOnboardingTutorialActive else { return }
        if showSettingsSheet {
            showSettingsSheet = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
                self?.showSyncHubSheet = true
            }
        } else {
            showSyncHubSheet = true
        }
    }

    public func openSettingsModal() {
        if isAppLocked {
            performAfterAppUnlockIfNeeded { [weak self] in
                self?.openSettingsModal()
            }
            return
        }
        guard !isOnboardingTutorialActive else { return }
        if showSyncHubSheet {
            showSyncHubSheet = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
                self?.showSettingsSheet = true
            }
        } else {
            showSettingsSheet = true
        }
    }

    internal func scheduleColdLaunchHousekeeping(
        shouldCheckLegacyShowcasePhotos: Bool,
        isUnderXCTest: Bool
    ) {
        if isUnderXCTest {
            if shouldCheckLegacyShowcasePhotos {
                _ = coreStore.upgradeLegacySyntheticShowcasePhotosIfNeeded()
            }
            applyBackupExclusionPolicy()
            return
        }

        let excludeFromBackup = CurioPrivacyPolicy.shared.excludeFromSystemBackups
        let rootURL = storageRootURL
        let dbURL = database.databaseURL
        let mediaURL = mediaVault.rootDirectory
        Task.detached(priority: .utility) {
            CurioVaultSessionStore.applyBackupExclusionPolicy(
                exclude: excludeFromBackup,
                storageRootURL: rootURL,
                databaseURL: dbURL,
                mediaRootURL: mediaURL
            )
        }

        if shouldCheckLegacyShowcasePhotos {
            let markerKey = "curio.perf.legacyShowcaseUpgradeChecked.v1." + rootURL.standardizedFileURL.path
            guard !UserDefaults.standard.bool(forKey: markerKey) else { return }
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard let self, !Task.isCancelled else { return }
                let upgraded = self.coreStore.upgradeLegacySyntheticShowcasePhotosIfNeeded()
                if upgraded == 0 && !self.collections.isEmpty {
                    UserDefaults.standard.set(true, forKey: markerKey)
                }
            }
        }
    }
}
