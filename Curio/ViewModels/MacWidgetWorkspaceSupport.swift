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
            self?.performAfterAppUnlockIfNeeded {
                self?.presentMainWindowAndNewDocument(in: targetColID)
            }
        }
        router.onOpenBarcodeScanner = { [weak self] targetColID in
            self?.performAfterAppUnlockIfNeeded {
                self?.vaultSessionPresentBarcodeScanner(collectionID: targetColID)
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
            if #available(macOS 26.0, *) {
                ControlCenter.shared.reloadAllControls()
            }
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
        if #available(macOS 26.0, *) {
            ControlCenter.shared.reloadAllControls()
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

    internal func presentMainWindowAndNewDocument(in requestedCollectionID: UUID?) {
        activateMainWindow()
        guard !isAppLocked else { return }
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

    public func vaultSessionPresentBarcodeScanner(collectionID: UUID?) {
        activateMainWindow()
        guard !isAppLocked else { return }
        if let collectionID,
           let col = collections.first(where: { $0.id == collectionID }),
           isCollectionUnlocked(col) {
            selectCollection(col.id)
        }
        openBarcodeStudio(tab: .scan)
    }

    public func vaultSessionOpenWorkspaceHome() {
        activateMainWindow()
        openWorkspaceHome()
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

    internal func clearDeferredIncomingURL() {
        guard !pendingDeferredIncomingURLs.isEmpty else { return }
        let queued = pendingDeferredIncomingURLs
        pendingDeferredIncomingURLs.removeAll()
        for deferredURL in queued {
            cleanupStagedDeferredFileIfNeeded(deferredURL)
        }
    }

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

    // MARK: - Full-App Biometric Lock Sheet & Policy Helpers

    internal func dismissTransientSheetsForAppLock() {
        localMCPBiometricCollectionIDs.removeAll()
        showAppSettingsSheet = false
        showLinkedDevicesSheet = false
        barcodeStudioRequest = nil
        documentEditorSession = nil
        inlineDocumentEditSession = nil
        showNewCollectionSheet = false
        editingCollection = nil
        showSidebarCustomizeSheet = false
        showSchemaDesignerSheet = false
        showListsManagerSheet = false
        showSummaryConfigSheet = false
        showCollectionMapSheet = false
        showChartsSheet = false
        showNewViewSheet = false
        showCommandPaletteSheet = false
        showQuickRecipesSheet = false
        webImageSearchRequest = nil
        showNotebookEditorSheet = false
        editingNotebookSheetTarget = nil
        showVaultPassphraseUnlockSheet = false
        pendingUnlockCollectionID = nil
        pendingFirstTimeDecryptionKey = nil
        showEncryptedRestorePromptSheet = false
        pendingEncryptedRestoreData = nil
        pendingConfirmationPrompt = nil
        showProPaywallSheet = false
        showOfflineAutoFillConsentSheet = false
        pendingAutoFillAction = nil
        requestCSVImportDialog = false
        requestSpreadsheetSyncDialog = false
        requestWorkspaceImportDialog = false
        requestBackupPromptFromMenu = false
    }

    public func performAfterAppUnlockIfNeeded(_ action: @escaping @MainActor () -> Void) {
        guard isAppLocked else {
            action()
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let unlocked = await self.unlockAppWithBiometrics()
            if unlocked && !self.isAppLocked {
                action()
            }
        }
    }

    @discardableResult
    public func setAppLockEnabled(_ enabled: Bool) async -> Bool {
        let bioName = BiometricGate.biometricDisplayName
        let reason = enabled ? "Enable \(bioName) App Lock for Curio" : "Turn off \(bioName) App Lock"
        switch await BiometricGate.authenticateWithStatus(reason: reason) {
        case .authenticated:
            CurioPrivacyPolicy.shared.isAppLockEnabled = enabled
            if enabled {
                if !vaultKeyManager.isRAMOnlyPassphraseMode {
                    let key = try? vaultKeyManager.ensureProvisionedAndReadRecoveryKey()
                    if !CurioPrivacyPolicy.shared.hasAcknowledgedDecryptionKeyBackup,
                       let key, !key.isEmpty {
                        pendingFirstTimeDecryptionKey = key
                    }
                }
                alertBannerMessage = "Enabled \(bioName) App Lock."
            } else {
                isAppLocked = false
                appLockStatusMessage = nil
                alertBannerMessage = "Turned off \(bioName) App Lock."
            }
            refreshWidgetSnapshotNow()
            privacyRefreshRevision &+= 1
            return true
        case .cancelled:
            privacyRefreshRevision &+= 1
            return false
        case .unavailable(let message):
            privacyRefreshRevision &+= 1
            alertBannerMessage = message
            return false
        }
    }

    public func configureAutoLockTimeout(_ seconds: Int) async {
        CurioPrivacyPolicy.shared.autoLockTimeoutSeconds = seconds
        privacyRefreshRevision &+= 1
        guard !CurioPrivacyPolicy.shared.hasAcknowledgedDecryptionKeyBackup,
              !vaultKeyManager.isRAMOnlyPassphraseMode else {
            return
        }
        if vaultKeyManager.hasKeychainProvisionedKey {
            let status = await BiometricGate.authenticateWithStatus(
                reason: "View your 28-character Decryption Key for Auto-Lock"
            )
            if case .cancelled = status {
                return
            }
        }
        if let key = try? vaultKeyManager.ensureProvisionedAndReadRecoveryKey(), !key.isEmpty {
            pendingFirstTimeDecryptionKey = key
        }
    }
}
