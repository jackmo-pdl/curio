import AppIntents
import AppKit
import CurioCore
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

@MainActor
final class CurioMacAppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private var lastForegroundSyncCheckAt: TimeInterval = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        if Bundle.main.bundlePath.hasSuffix(".app") {
            UNUserNotificationCenter.current().delegate = self
        }
        if CurioSyncSettings.shared.isEncryptediCloudRelayEnabled
            && !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            if ZeroKnowledgeiCloudRelay.isCloudKitContainerEntitled {
                NSApplication.shared.registerForRemoteNotifications()
            }
            CurioAppEnvironment.shared.activeStore.scheduleAutomaticSyncIfEnabled(delayNanoseconds: 700_000_000)
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil,
              CurioSyncSettings.shared.isEncryptediCloudRelayEnabled,
              !CurioPrivacyPolicy.shared.isOfflineModeEnabled else { return }
        let now = Date().timeIntervalSince1970
        guard now - lastForegroundSyncCheckAt >= 15 else { return }
        lastForegroundSyncCheckAt = now
        CurioAppEnvironment.shared.activeStore.scheduleAutomaticSyncIfEnabled(delayNanoseconds: 400_000_000)
    }

    func application(_ application: NSApplication, didReceiveRemoteNotification userInfo: [String: Any]) {
        guard CurioSyncSettings.shared.isEncryptediCloudRelayEnabled,
              !CurioPrivacyPolicy.shared.isOfflineModeEnabled else { return }
        CurioAppEnvironment.shared.activeStore.scheduleAutomaticSyncIfEnabled(delayNanoseconds: 250_000_000)
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let deepLink = response.notification.request.content.userInfo["curioDeepLink"] as? String
        if let deepLink, let url = URL(string: deepLink) {
            Task { @MainActor in
                CurioAppEnvironment.shared.activeStore.handleIncomingURL(url)
            }
        }
        completionHandler()
    }

    func applicationWillTerminate(_ notification: Notification) {
        let core = CurioAppEnvironment.shared.activeStore.coreStore
        for noteID in Array(core.ephemeralNewNoteIDs) {
            _ = core.discardEphemeralNoteIfEmpty(noteID, scheduleSync: false)
        }
    }
}

@main
struct CurioApp: App {
    @NSApplicationDelegateAdaptor(CurioMacAppDelegate.self) private var appDelegate
    @State private var store: WorkspaceStore
    
    init() {
        let env = CurioAppEnvironment.shared
        _store = State(initialValue: env.store)
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            CurioPrivacyPolicy.shared.useBlindShortcutAliases = false
            env.store.proStore.startLifecycleListeners()
            CurioShortcutsProvider.updateAppShortcutParameters()
            CurioTipKitCoordinator.configureIfNeeded()
        }
    }
    
    var body: some Scene {
        WindowGroup("Curio") {
            MainWorkspaceView(
                store: store,
                initialExpandedParentIDs: Set(store.collections.compactMap(\.parentID))
            )
            .ignoresSafeArea(.container, edges: .top)
            .frame(
                minWidth: CurioTopBarMetrics.windowMinWidth,
                minHeight: CurioTopBarMetrics.windowMinHeight
            )
            .ignoresSafeArea(.container, edges: .top)
            .onOpenURL { url in
                store.handleIncomingURL(url)
            }
            .fileImporter(
                isPresented: $store.requestCSVImportDialog,
                allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .plainText],
                allowsMultipleSelection: false
            ) { result in
                guard !store.isAppLocked else { return }
                if case .success(let urls) = result, let url = urls.first {
                    store.importCSVFile(from: url)
                }
            }
            .fileImporter(
                isPresented: $store.requestSpreadsheetSyncDialog,
                allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .plainText],
                allowsMultipleSelection: false
            ) { result in
                guard !store.isAppLocked else { return }
                if case .success(let urls) = result, let url = urls.first {
                    store.syncSpreadsheetFileIntoActiveCollection(from: url)
                }
            }
            .fileImporter(
                isPresented: $store.requestWorkspaceImportDialog,
                allowedContentTypes: [.curioArchive, .json, .data],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    if store.deferIncomingURLIfAppLocked(url) {
                        return
                    }
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    if let data = try? Data(contentsOf: url) {
                        store.importWorkspaceFileData(data)
                    }
                }
            }
        }
        .defaultSize(width: 1220, height: 780)
        .windowStyle(.hiddenTitleBar)
        .commands {
            let isLocked = store.isAppLocked
            // MARK: Curio App Menu
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    presentAppWindowAndOpenSettings(subpage: nil)
                }
                .keyboardShortcut(",", modifiers: [.command])
                .disabled(isLocked || store.isOnboardingTutorialActive)
            }
            
            // MARK: File Menu (Creation, CSV Import/Export & Workspace Backups)
            CommandGroup(replacing: .newItem) {
                Button(store.activeCollection?.containerKind.isNoteContainer == true ? "New Note" : "New Document…") {
                    if let active = store.activeCollection, active.containerKind.isNoteContainer {
                        _ = store.createAndSelectNewNote(in: active.id)
                    } else {
                        store.beginNewDocumentSheet()
                    }
                }
                .keyboardShortcut("n", modifiers: [.command])
                .disabled(isLocked || store.isOnboardingTutorialActive)
                
                Button("New Collection…") {
                    store.newCollectionDefaultParentID = nil
                    store.showNewCollectionSheet = true
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(isLocked || store.isOnboardingTutorialActive)
                
                Button("New Sub-collection…") {
                    if let active = store.activeCollection {
                        store.newCollectionDefaultParentID = active.id
                        store.showNewCollectionSheet = true
                    }
                }
                .disabled(isLocked || store.isOnboardingTutorialActive || store.activeCollection == nil || store.activeCollection?.containerKind != .collection)
                
                Divider()
                
                Button("New Quick Note") {
                    _ = store.createAndSelectNewNote()
                }
                .keyboardShortcut("n", modifiers: [.command, .option])
                .disabled(isLocked || store.isOnboardingTutorialActive)
                
                Button("New Notebook…") {
                    store.editingNotebookSheetTarget = nil
                    store.showNotebookEditorSheet = true
                }
                .disabled(isLocked || store.isOnboardingTutorialActive)

                Button("New Web Clip…") {
                    store.beginNewWebClipSheet()
                }
                .disabled(isLocked || store.isOnboardingTutorialActive)
                
                Divider()
                
                Button("Barcode Studio…") {
                    store.openBarcodeStudio(tab: .scan)
                }
                .keyboardShortcut("b", modifiers: [.command, .option])
                .disabled(isLocked || store.isOnboardingTutorialActive)

                Button("Storage, Lending & QR Labels…") {
                    store.openSpatialStorageModal(tab: .storage)
                }
                .keyboardShortcut("l", modifiers: [.command, .option])
                .disabled(isLocked || store.isOnboardingTutorialActive)
            }
            
            CommandGroup(after: .importExport) {
                Section {
                    Button("Import CSV…") {
                        store.requestCSVImportDialog = true
                    }
                    .keyboardShortcut("i", modifiers: [.command, .shift])
                    .disabled(isLocked)
                    
                    Button("Sync CSV into Collection…") {
                        store.requestSpreadsheetSyncDialog = true
                    }
                    .disabled(isLocked || store.activeCollection == nil)
                    
                    Button("Export CSV…") {
                        exportActiveCollectionCSV()
                    }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                    .disabled(isLocked || store.activeCollection == nil)
                }
                
                Menu("Workspace Backups") {
                    Button("Back Up Workspace…") {
                        store.requestBackupPromptFromMenu = true
                        presentAppWindowAndOpenSettings(subpage: "spreadsheetsAndExport")
                    }
                    
                    Button("Export Plaintext JSON Archive…") {
                        exportFullWorkspaceJSON()
                    }
                    
                    Button("Restore Backup…") {
                        store.requestWorkspaceImportDialog = true
                    }
                    
                    Divider()
                    
                    Button("Add Example Collections…") {
                        store.requestInstallExampleCollectionsConfirmation()
                    }
                }
                .disabled(isLocked)
            }
            
            // MARK: Edit Menu (Undo Delete, Table Copy/Paste & Find)
            CommandGroup(after: .undoRedo) {
                Button("Undo Delete Document") {
                    store.undoLastDelete()
                }
                .keyboardShortcut("z", modifiers: [.command])
                .disabled(
                    isLocked
                    || store.undoDeletedStack.isEmpty
                    || store.inlineDocumentEditSession != nil
                    || store.documentEditorSession != nil
                    || store.hasActiveModalSheet
                    || (NSApp.keyWindow?.firstResponder is NSText)
                )
                
                Button("Restore Deleted Item") {
                    store.undoLastDelete()
                }
                .keyboardShortcut("z", modifiers: [.command, .option])
                .disabled(isLocked || store.undoDeletedStack.isEmpty)
            }
            
            CommandGroup(after: .pasteboard) {
                Divider()
                
                Button("Copy Table") {
                    store.copyActiveCollectionAsTSVToClipboard()
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(isLocked || store.activeCollection == nil)
                
                Button("Paste Spreadsheet Rows") {
                    store.pasteSpreadsheetRowsFromClipboard()
                }
                .keyboardShortcut("v", modifiers: [.command, .option])
                .disabled(isLocked || store.activeCollection == nil)
            }
            
            CommandGroup(after: .textEditing) {
                Divider()
                
                Button("Find in Collection…") {
                    store.focusCollectionSearchTrigger += 1
                }
                .keyboardShortcut("f", modifiers: [.command])
                .disabled(isLocked)
                
                Button("Search All Collections…") {
                    store.searchScope = .allCollections
                    store.focusCollectionSearchTrigger += 1
                }
                .keyboardShortcut("k", modifiers: [.command])
                .disabled(isLocked)
            }
            
            // MARK: View Menu (Layout Modes, Inspector, Sidebar & Data Views)
            CommandGroup(replacing: .sidebar) {
                Button(store.isSidebarVisible ? "Hide Sidebar" : "Show Sidebar") {
                    store.isSidebarVisible.toggle()
                }
                .keyboardShortcut("s", modifiers: [.command, .control])
                .disabled(isLocked)
                
                Divider()
                
                Button("as List") {
                    store.setInlineWorkspaceMode(.list)
                }
                .keyboardShortcut("1", modifiers: [.command, .shift])
                .disabled(isLocked || store.showingFavoritesOnly || store.activeCollection == nil)
                
                Button("as Gallery") {
                    if store.activeInlineMode == .gallery {
                        store.setInlineWorkspaceMode(.list)
                    } else {
                        store.setInlineWorkspaceMode(.gallery)
                    }
                }
                .keyboardShortcut("g", modifiers: [.command, .shift])
                .disabled(isLocked || store.showingFavoritesOnly || store.activeCollection == nil)
                
                Button("as Table") {
                    store.setInlineWorkspaceMode(.table)
                }
                .keyboardShortcut("2", modifiers: [.command, .shift])
                .disabled(isLocked || store.showingFavoritesOnly || store.activeCollection == nil || store.activeCollection?.containerKind != .collection)
                
                Button("as Board") {
                    store.setInlineWorkspaceMode(.kanban)
                }
                .keyboardShortcut("3", modifiers: [.command, .shift])
                .disabled(isLocked || store.showingFavoritesOnly || store.activeCollection == nil || store.activeCollection?.containerKind != .collection)

                Button("as Calendar") {
                    store.setInlineWorkspaceMode(.calendar)
                }
                .keyboardShortcut("5", modifiers: [.command, .shift])
                .disabled(isLocked || store.showingFavoritesOnly || store.activeCollection == nil || store.activeCollection?.containerKind != .collection)
                
                Divider()
                
                Button("Show Charts…") {
                    store.showChartsSheet = true
                }
                .keyboardShortcut("4", modifiers: [.command, .shift])
                .disabled(isLocked || store.showingFavoritesOnly || store.activeCollection == nil || store.activeCollection?.containerKind != .collection)
                
                Button("Show Collection Map…") {
                    store.showCollectionMapSheet = true
                }
                .keyboardShortcut("m", modifiers: [.command, .shift])
                .disabled(
                    isLocked
                    || store.showingFavoritesOnly
                    || store.activeCollection == nil
                    || CurioCollectionMapResolver.anyAddressFields(in: store.activeFields).isEmpty
                )
                
                Divider()
                
                Button(store.isInspectorVisible ? "Hide Inspector" : "Show Inspector") {
                    if store.isActiveCollectionWideInlineMode {
                        if store.isInspectorVisible {
                            store.returnToInlineGalleryGrid()
                        } else if let doc = store.primarySelectedDocument ?? store.visibleDocuments.first {
                            store.openDocumentFromInlineGallery(doc.id)
                        }
                    } else {
                        store.isInspectorVisible.toggle()
                    }
                }
                .keyboardShortcut("i", modifiers: [.command, .option])
                .disabled(isLocked)
                
                Button("Customize Sidebar…") {
                    store.showSidebarCustomizeSheet = true
                }
                .disabled(isLocked)
            }
            
            // MARK: Go Menu (Home, Back, Pinned & Quick Collection Jump)
            CommandMenu("Go") {
                Button("Home") {
                    store.openWorkspaceHome()
                }
                .keyboardShortcut("h", modifiers: [.command, .shift])
                .disabled(isLocked)

                Button("Back") {
                    if store.isViewingDocumentFromGallery {
                        store.returnToInlineGalleryGrid()
                    } else {
                        store.navigateBack()
                    }
                }
                .keyboardShortcut("[", modifiers: [.command])
                .disabled(isLocked || (!store.canNavigateBack && !store.isViewingDocumentFromGallery))
                
                Button("Pinned Documents") {
                    store.openPinnedPage()
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])
                .disabled(isLocked)
                
                if !isLocked && !store.rootCollections.isEmpty {
                    Divider()
                    
                    Section("Collections") {
                        ForEach(store.rootCollections.prefix(12)) { col in
                            Button(col.name) {
                                store.selectCollection(col.id)
                            }
                        }
                    }
                }
            }
            
            // MARK: Collection Menu (Schema, Views, Lists & Summary — Disabled on Notes/Notebooks)
            CommandMenu("Collection") {
                Button(store.activeCollection?.containerKind == .notebook ? "Edit Notebook…" : "Edit Collection…") {
                    if let active = store.activeCollection {
                        if active.containerKind == .notebook {
                            store.editingNotebookSheetTarget = active
                            store.showNotebookEditorSheet = true
                        } else if active.containerKind == .collection {
                            store.editingCollection = active
                        }
                    }
                }
                .disabled(isLocked || store.activeCollection == nil || store.activeCollection?.containerKind == .quickNotesInbox)
                
                Button("New Saved View…") {
                    store.showNewViewSheet = true
                }
                .disabled(isLocked || store.activeCollection == nil || store.activeCollection?.containerKind != .collection)
                
                Divider()
                
                Button("Fields…") {
                    store.openFieldsInEditMode = false
                    store.showSchemaDesignerSheet = true
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .disabled(isLocked || store.activeCollection == nil || store.activeCollection?.containerKind != .collection)
                
                Button("Shared Lists…") {
                    store.showListsManagerSheet = true
                }
                .disabled(isLocked || store.activeCollection?.containerKind.isNoteContainer == true)
                
                Button("Summary Bar…") {
                    store.showSummaryConfigSheet = true
                }
                .disabled(isLocked || store.activeCollection == nil || store.activeCollection?.containerKind != .collection)
            }
            
            // MARK: Document Menu (Adapts to Note when a Note is Selected)
            CommandMenu("Document") {
                let isNoteSelected = store.activeCollection?.containerKind.isNoteContainer == true
                Button(store.inlineDocumentEditSession != nil ? "Done Editing Document" : "Edit Document") {
                    if store.inlineDocumentEditSession != nil {
                        store.requestCommitInlineDocumentEdit()
                    } else if let doc = store.primarySelectedDocument {
                        store.beginInlineDocumentEditing(for: doc.id)
                    }
                }
                .keyboardShortcut("e", modifiers: [.command])
                .disabled(isLocked || store.primarySelectedDocument == nil || isNoteSelected)
                
                Button(isNoteSelected ? "Duplicate Note" : "Duplicate Document") {
                    if let doc = store.primarySelectedDocument {
                        _ = store.duplicateDocument(docID: doc.id)
                    }
                }
                .keyboardShortcut("d", modifiers: [.command])
                .disabled(isLocked || store.primarySelectedDocument == nil)
                
                Button(
                    store.primarySelectedDocument?.isFavorite == true
                    ? (isNoteSelected ? "Unpin Note" : "Unpin Document")
                    : (isNoteSelected ? "Pin Note" : "Pin Document")
                ) {
                    if let doc = store.primarySelectedDocument {
                        store.toggleFavorite(docID: doc.id)
                    }
                }
                .disabled(isLocked || store.primarySelectedDocument == nil)
                
                Divider()
                
                Button("Auto-Fill…") {
                    store.commandPaletteInitialTab = 1
                    store.showCommandPaletteSheet = true
                }
                .keyboardShortcut("k", modifiers: [.command, .shift])
                .disabled(isLocked || isNoteSelected)
                
                Button("Quick Recipes…") {
                    store.openQuickRecipesSheet()
                }
                .keyboardShortcut("r", modifiers: [.command, .option])
                .disabled(isLocked || store.activeCollection == nil || store.activeCollection?.containerKind != .collection)
                
                Divider()
                
                Button(isNoteSelected ? "Delete Note" : "Delete Document", role: .destructive) {
                    store.deleteSelectedDocuments()
                }
                .disabled(isLocked || store.selectedDocumentIDs.isEmpty)
            }
            
            // MARK: Tools Menu (Device Sync, Vault Lock, Security, API Keys, Shortcuts & Integrations)
            CommandMenu("Tools") {
                Button("Linked Devices & Sync…") {
                    presentAppWindowAndOpenLinkedDevices()
                }
                .keyboardShortcut("s", modifiers: [.command, .option])
                .disabled(isLocked || store.isOnboardingTutorialActive)
                
                Button(store.isRunningSyncNow ? "Syncing Linked Devices…" : "Sync Linked Devices Now") {
                    Task { @MainActor in
                        await store.synchronizeLinkedDevicesNow()
                    }
                }
                .disabled(isLocked || !store.hasLinkedSyncPeers || store.isRunningSyncNow)
                
                Divider()
                
                Button("Lock Curio") {
                    store.lockAppNow()
                }
                .keyboardShortcut("l", modifiers: [.command, .control, .shift])
                .disabled(isLocked)
                
                Button("Lock Collections") {
                    store.lockAllProtectedCollections()
                }
                .keyboardShortcut("l", modifiers: [.command, .control])
                
                Button("Privacy & Security…") {
                    presentAppWindowAndOpenSettings(subpage: "security")
                }
                .disabled(isLocked)
                
                Divider()
                
                Button("Catalog API Keys…") {
                    presentAppWindowAndOpenSettings(subpage: "catalogKeys")
                }
                .disabled(isLocked)
                
                Button("Apple Shortcuts…") {
                    presentAppWindowAndOpenSettings(subpage: "shortcuts")
                }
                .disabled(isLocked)
                
                Button("Spreadsheet Settings…") {
                    presentAppWindowAndOpenSettings(subpage: "spreadsheetsAndExport")
                }
                .disabled(isLocked)
                
#if DEBUG
                Divider()
                Menu("UI Dataset Fixture (Debug)") {
                    ForEach(CurioDebugDatasetMode.allCases) { mode in
                        Button(mode.rawValue) {
                            do {
                                try CurioDebugDatasetSeeder.apply(mode, to: store)
                                store.alertBannerMessage = "Applied debug fixture: \(mode.rawValue)"
                            } catch {
                                store.alertBannerMessage = error.localizedDescription
                            }
                        }
                    }
                }
                .disabled(isLocked)
#endif
            }
            
            // MARK: Help Menu
            CommandGroup(replacing: .help) {
                Button("Open Getting Started Guide") {
                    NSApp.activate(ignoringOtherApps: true)
                    if let win = NSApp.windows.first(where: { $0.canBecomeKey }) {
                        win.makeKeyAndOrderFront(nil)
                    }
                    CurioFocusHelper.resignActiveTextInput()
                    store.openGettingStartedGuide()
                }
                .disabled(isLocked)

                Button("Start Interactive Guided Tour") {
                    NSApp.activate(ignoringOtherApps: true)
                    if let win = NSApp.windows.first(where: { $0.canBecomeKey }) {
                        win.makeKeyAndOrderFront(nil)
                    }
                    CurioFocusHelper.resignActiveTextInput()
                    store.startInteractiveGuidedTour()
                }
                .disabled(isLocked)
                
                Button("Show Welcome Screen…") {
                    NSApp.activate(ignoringOtherApps: true)
                    if let win = NSApp.windows.first(where: { $0.canBecomeKey }) {
                        win.makeKeyAndOrderFront(nil)
                    }
                    CurioFocusHelper.resignActiveTextInput()
                    store.replayOnboardingFromHelp()
                }
                .disabled(isLocked)

                Button("Reset Contextual Tips") {
                    NSApp.activate(ignoringOtherApps: true)
                    if let win = NSApp.windows.first(where: { $0.canBecomeKey }) {
                        win.makeKeyAndOrderFront(nil)
                    }
                    CurioFocusHelper.resignActiveTextInput()
                    store.resetContextualTipsFromSettings()
                }
                .disabled(isLocked)
                
                Button("Curio Quick Guide…") {
                    presentAppWindowAndOpenSettings(subpage: "quickGuide")
                }
                .keyboardShortcut("?", modifiers: [.command])
                .disabled(isLocked)
                
                Button("Curio Help…") {
                    presentAppWindowAndOpenSettings(subpage: "help")
                }
                .disabled(isLocked)
                
                Divider()
                
                Button("Learn (Website)") {
                    CurioMacHelpActions.openExternalURL(CurioHelpResources.learnURL)
                }
                
                Button("Documentation (Website)") {
                    CurioMacHelpActions.openExternalURL(CurioHelpResources.documentationURL)
                }
                
                Divider()
                
                Button("Contact Support…") {
                    CurioMacHelpActions.openSupportEmail(store: store)
                }
            }
        }
    }
    
    private func presentAppWindowAndOpenLinkedDevices() {
        guard !store.isAppLocked else { return }
        NSApp.activate(ignoringOtherApps: true)
        if let win = NSApp.windows.first(where: { $0.canBecomeKey }) {
            win.makeKeyAndOrderFront(nil)
        }
        CurioFocusHelper.resignActiveTextInput()
        store.openLinkedDevicesSheet()
    }
    
    private func presentAppWindowAndOpenSettings(subpage: String?) {
        guard !store.isAppLocked else { return }
        NSApp.activate(ignoringOtherApps: true)
        if let win = NSApp.windows.first(where: { $0.canBecomeKey }) {
            win.makeKeyAndOrderFront(nil)
        }
        CurioFocusHelper.resignActiveTextInput()
        store.openSettingsModal(subpage: subpage)
    }
    
    private func exportActiveCollectionCSV() {
        guard !store.isAppLocked, let payload = store.exportActiveCollectionCSV() else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = payload.filename
        panel.allowedContentTypes = [.commaSeparatedText]
        if panel.runModal() == .OK, let dest = panel.url {
            do {
                try payload.data.write(to: dest, options: .atomic)
                store.showUndoDeleteBanner = false
                store.alertBannerMessage = "Exported \(payload.filename)."
            } catch {
                store.showUndoDeleteBanner = false
                store.alertBannerMessage = error.localizedDescription
            }
        }
    }
    
    private func exportFullWorkspaceJSON() {
        guard !store.isAppLocked else { return }
        Task { @MainActor in
            guard !store.isAppLocked else { return }
            let hasLockedCols = store.collections.contains(where: \.isLocked)
            if hasLockedCols {
                let authed = (try? await BiometricGate.authenticate(reason: "Export unencrypted Plaintext JSON workspace archive")) ?? false
                guard authed else {
                    store.alertBannerMessage = CurioSecurityError.authenticationCancelled.localizedDescription
                    return
                }
            }
            do {
                let data = try store.exportFullWorkspaceArchiveData()
                let panel = NSSavePanel()
                panel.nameFieldStringValue = "Curio-Workspace-Backup.json"
                panel.allowedContentTypes = [.json]
                panel.message = hasLockedCols
                ? "Warning: Plaintext JSON archives do not encrypt non-secret fields. Use Encrypted Archive (.curioarchive) for protected collection backups."
                : nil
                if panel.runModal() == .OK, let dest = panel.url {
                    try data.write(to: dest, options: .atomic)
                    store.alertBannerMessage = "Saved plaintext JSON workspace export."
                }
            } catch {
                store.alertBannerMessage = error.localizedDescription
            }
        }
    }
}

