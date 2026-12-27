import CurioCore
import Foundation
import UIKit
import WidgetKit

// MARK: - iOS & iPadOS WidgetKit, Control Center & Home Screen Quick Actions Support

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
            refreshWidgetSnapshotNow()
        }
    }

    public func scheduleWidgetSnapshotRefresh(delayNanoseconds: UInt64 = 180_000_000) {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        widgetSnapshotDebounceTask?.cancel()
        widgetSnapshotDebounceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: delayNanoseconds)
            guard !Task.isCancelled else { return }
            self?.refreshWidgetSnapshotNow()
        }
    }

    public func refreshWidgetSnapshotNow() {
        coreStore.syncShareTargetCatalogToSpool()
        let snapshot = coreStore.buildWidgetSnapshot(useBlindAliases: CurioPrivacyPolicy.shared.useBlindShortcutAliases)
        try? snapshot.save(fallbackDirectoryURL: storageRootURL)
        snapshot.syncWidgetThumbnails(from: coreStore.mediaVault, fallbackDirectoryURL: storageRootURL)
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()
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
        selectedTab = 0
        selectedCollectionID = targetColID
        collectionsNavPath = [.collection(targetColID)]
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
            if selectedTab == 1 {
                selectedTab = 0
                if collectionsNavPath.last != .allPinned {
                    collectionsNavPath = [.allPinned]
                }
            }
        } else {
            if selectedTab == 4 {
                selectedTab = 0
                isGlobalSearchPresented = true
            } else if selectedTab == 0 && collectionsNavPath.last == .allPinned {
                collectionsNavPath.removeLast()
                selectedTab = 1
            }
        }
    }

    public func vaultSessionFocusGlobalSearch(collectionID: UUID?) {
        if !isCompactHorizontalLayout {
            selectedTab = 0
            if let collectionID {
                selectedCollectionID = collectionID
                collectionsNavPath = [.collection(collectionID)]
            } else {
                collectionsNavPath = []
                isGlobalSearchPresented = true
            }
        } else {
            if let collectionID {
                selectedCollectionID = collectionID
            }
            selectedTab = 4
            isGlobalSearchPresented = true
        }
    }

    public func vaultSessionOpenPinned() {
        if !isCompactHorizontalLayout {
            selectedTab = 1
        } else {
            selectedTab = 0
            collectionsNavPath = [.allPinned]
        }
    }

    public func vaultSessionOpenWebClips() {
        if !isCompactHorizontalLayout {
            openWebClipsOnPad()
        } else {
            openWebClipsOnPhone()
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
}
