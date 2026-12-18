import AppKit
import CurioCore
import Foundation
import WidgetKit

// MARK: - macOS WidgetKit, Control Center & Action Router Support (`WorkspaceStore`)

@MainActor
extension WorkspaceStore {
    internal func configureWidgetsOnLaunch() {
        CurioLockVaultsDarwinNotifier.startObserving()

        let router = CurioWidgetActionRouter.shared
        router.onOpenNewDocument = { [weak self] targetColID in
            self?.presentMainWindowAndNewDocument(in: targetColID)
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
        if #available(macOS 26.0, *) {
            ControlCenter.shared.reloadAllControls()
        }
    }

    internal func presentMainWindowAndNewDocument(in requestedCollectionID: UUID?) {
        activateMainWindow()
        let resolvedID: UUID? = {
            if let requestedCollectionID,
               let col = collections.first(where: { $0.id == requestedCollectionID }),
               isCollectionUnlocked(col) {
                return col.id
            }
            if let activeID = selectedCollectionID,
               let activeCol = collections.first(where: { $0.id == activeID }),
               isCollectionUnlocked(activeCol) {
                return activeCol.id
            }
            return collections.first(where: { isCollectionUnlocked($0) })?.id
        }()
        if let resolvedID {
            selectCollection(resolvedID)
            beginNewDocumentSheet(in: resolvedID)
        }
    }

    private func activateMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        if let win = NSApp.windows.first(where: { $0.canBecomeKey }) {
            win.makeKeyAndOrderFront(nil)
        }
    }

    // MARK: Extended CurioPlatformHostDelegate Hooks

    public func vaultSessionPresentNewDocumentSheet(collectionID: UUID) {
        presentMainWindowAndNewDocument(in: collectionID)
    }

    public func vaultSessionFocusGlobalSearch(collectionID: UUID?) {
        activateMainWindow()
        if let collectionID {
            selectCollection(collectionID)
            searchScope = .currentCollection
        } else {
            searchScope = .allCollections
        }
        focusCollectionSearchTrigger &+= 1
    }

    public func vaultSessionOpenPinned() {
        activateMainWindow()
        openPinnedPage()
    }

    public func vaultSessionOpenWebClips() {
        activateMainWindow()
        openWebClipsSection()
    }

    // MARK: Extended CurioShortcutsHostStore Hooks

    public var shortcutsCoreVaultStore: CurioVaultSessionStore? { coreStore }

    public func shortcutsOpenSavedView(id: UUID) {
        activateMainWindow()
        if let view = savedViews.first(where: { $0.id == id }) {
            applySavedView(view)
        }
    }

    public func shortcutsOpenCollectionMap(id: UUID) {
        activateMainWindow()
        selectCollection(id)
        if collections.first(where: { $0.id == id })?.containerKind != .webClips {
            showCollectionMapSheet = true
        }
    }

    public func shortcutsOpenNewDocumentForm(
        collectionID: UUID,
        prefilledTitle: String?,
        namedFields: [String: String]
    ) {
        activateMainWindow()
        let hasPrefill = !namedFields.isEmpty
            || !(prefilledTitle?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        if hasPrefill {
            let draft = coreStore.buildPrefilledDraftDocument(
                in: collectionID,
                primaryTitle: prefilledTitle,
                namedFields: namedFields,
                isPinned: false
            )
            vaultSessionPresentURLDraft(collectionID: collectionID, draftDocument: draft)
        } else {
            presentMainWindowAndNewDocument(in: collectionID)
        }
    }
}
