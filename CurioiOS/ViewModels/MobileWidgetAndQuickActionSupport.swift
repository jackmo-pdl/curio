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
            self?.presentQuickNewDocumentSheet(in: targetColID)
        }
        router.onOpenBarcodeScanner = { [weak self] targetColID in
            self?.presentGlobalBarcodeScanner(for: targetColID)
        }
        router.onOpenPinned = { [weak self] in
            self?.vaultSessionOpenPinned()
        }
        router.onLockProtectedVaults = { [weak self] in
            guard let self else { return false }
            self.lockAllProtectedCollections()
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
        switch kind {
        case .newDocument:
            presentQuickNewDocumentSheet(in: nil)
        case .scanBarcode:
            presentGlobalBarcodeScanner(for: nil)
        case .pinnedDocuments:
            vaultSessionOpenPinned()
        case .searchCollections:
            vaultSessionFocusGlobalSearch(collectionID: nil)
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
        let targetColID = resolveQuickCaptureCollectionID(preferredID: requestedCollectionID, preferCatalogAutoFill: true)
        guard targetColID != nil else {
            showToast("Unlock or create a collection first")
            return
        }
        pendingBarcodeTargetCollectionID = targetColID
        showGlobalBarcodeScannerSheet = true
    }

    public func handleCompletedGlobalBarcodeScan(_ scannedCode: String) {
        let targetID = pendingBarcodeTargetCollectionID
        pendingBarcodeTargetCollectionID = nil
        showGlobalBarcodeScannerSheet = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.presentQuickNewDocumentSheet(in: targetID, prefillCatalogQuery: scannedCode)
        }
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
}
