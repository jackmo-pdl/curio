import AppIntents
import AppKit
import CurioCore
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class CurioMacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        if ZeroKnowledgeiCloudRelay.isCloudKitContainerEntitled
            && CurioSyncSettings.shared.isEncryptediCloudRelayEnabled
            && !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            NSApplication.shared.registerForRemoteNotifications()
        }
    }

    func application(_ application: NSApplication, didReceiveRemoteNotification userInfo: [String: Any]) {
        guard CurioSyncSettings.shared.isEncryptediCloudRelayEnabled,
              !CurioPrivacyPolicy.shared.isOfflineModeEnabled else { return }
        CurioAppEnvironment.shared.activeStore.scheduleAutomaticSyncIfEnabled(delayNanoseconds: 250_000_000)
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
            env.store.proStore.startLifecycleListeners()
            CurioShortcutsProvider.updateAppShortcutParameters()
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
                    if case .success(let urls) = result, let url = urls.first {
                        store.importCSVFile(from: url)
                    }
                }
                .fileImporter(
                    isPresented: $store.requestSpreadsheetSyncDialog,
                    allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .plainText],
                    allowsMultipleSelection: false
                ) { result in
                    if case .success(let urls) = result, let url = urls.first {
                        store.syncSpreadsheetFileIntoActiveCollection(from: url)
                    }
                }
                .fileImporter(
                    isPresented: $store.requestWorkspaceImportDialog,
                    allowedContentTypes: [.json, .data],
                    allowsMultipleSelection: false
                ) { result in
                    if case .success(let urls) = result, let url = urls.first {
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
            // MARK: Curio App Menu
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    presentAppWindowAndOpenSettings(subpage: nil)
                }
                .keyboardShortcut(",", modifiers: [.command])
            }

            // MARK: File Menu (Creation, CSV Import/Export & Workspace Backups)
            CommandGroup(replacing: .newItem) {
                Button("New Document…") {
                    store.beginNewDocumentSheet()
                }
                .keyboardShortcut("n", modifiers: [.command])

                Button("New Collection…") {
                    store.newCollectionDefaultParentID = nil
                    store.showNewCollectionSheet = true
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])

                Button("New Sub-collection…") {
                    if let active = store.activeCollection {
                        store.newCollectionDefaultParentID = active.id
                        store.showNewCollectionSheet = true
                    }
                }
                .disabled(store.activeCollection == nil)
            }

            CommandGroup(after: .importExport) {
                Section {
                    Button("Import CSV…") {
                        store.requestCSVImportDialog = true
                    }
                    .keyboardShortcut("i", modifiers: [.command, .shift])

                    Button("Sync CSV into Collection…") {
                        store.requestSpreadsheetSyncDialog = true
                    }
                    .disabled(store.activeCollection == nil)

                    Button("Export CSV…") {
                        exportActiveCollectionCSV()
                    }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                    .disabled(store.activeCollection == nil)
                }

                Menu("Workspace Backups") {
                    Button("Back Up Workspace…") {
                        exportFullWorkspaceJSON()
                    }

                    Button("Restore Backup…") {
                        store.requestWorkspaceImportDialog = true
                    }

                    Divider()

                    Button("Add Example Collections") {
                        do {
                            let count = try store.installExampleCollections(overwriteExisting: true)
                            UserDefaults.standard.set(true, forKey: CurioExampleShowcase.seedDefaultsKey)
                            store.alertBannerMessage = "Loaded \(count) example collections and sample documents."
                        } catch {
                            store.alertBannerMessage = error.localizedDescription
                        }
                    }
                }
            }

            // MARK: Edit Menu (Restore, Table Copy/Paste & Find)
            CommandGroup(after: .undoRedo) {
                Button("Restore Deleted Item") {
                    store.undoLastDelete()
                }
                .keyboardShortcut("z", modifiers: [.command, .option])
                .disabled(store.undoDeletedStack.isEmpty)
            }

            CommandGroup(after: .pasteboard) {
                Divider()

                Button("Copy Table") {
                    store.copyActiveCollectionAsTSVToClipboard()
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(store.activeCollection == nil)

                Button("Paste Spreadsheet Rows") {
                    store.pasteSpreadsheetRowsFromClipboard()
                }
                .keyboardShortcut("v", modifiers: [.command, .option])
                .disabled(store.activeCollection == nil)
            }

            CommandGroup(after: .textEditing) {
                Divider()

                Button("Find in Collection…") {
                    store.focusCollectionSearchTrigger += 1
                }
                .keyboardShortcut("f", modifiers: [.command])

                Button("Search All Collections…") {
                    store.searchScope = .allCollections
                    store.focusCollectionSearchTrigger += 1
                }
                .keyboardShortcut("k", modifiers: [.command])
            }

            // MARK: View Menu (Layout Modes, Inspector, Sidebar & Data Views)
            CommandGroup(after: .sidebar) {
                Button(store.isActiveCollectionInlineGallery ? "View as List" : "View as Gallery") {
                    store.toggleInlineGalleryMode()
                }
                .keyboardShortcut("g", modifiers: [.command, .shift])
                .disabled(store.showingFavoritesOnly || store.activeCollection == nil)

                Button(store.isInspectorVisible ? "Hide Inspector" : "Show Inspector") {
                    if store.isActiveCollectionInlineGallery {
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

                Button("Customize Sidebar…") {
                    store.showSidebarCustomizeSheet = true
                }

                Divider()

                Button("Explorer…") {
                    if store.activeLayout == .charts {
                        store.activeLayout = .table
                    }
                    store.showExplorerSheet = true
                }
                .keyboardShortcut("1", modifiers: [.command, .shift])
                .disabled(store.activeCollection == nil)

                Button("Charts…") {
                    store.activeLayout = .charts
                    store.showExplorerSheet = true
                }
                .disabled(store.activeCollection == nil)
            }

            // MARK: Go Menu (Back, Pinned & Quick Collection Jump)
            CommandMenu("Go") {
                Button("Back") {
                    if store.isViewingDocumentFromGallery {
                        store.returnToInlineGalleryGrid()
                    } else {
                        store.navigateBack()
                    }
                }
                .keyboardShortcut("[", modifiers: [.command])
                .disabled(!store.canNavigateBack && !store.isViewingDocumentFromGallery)

                Button("Pinned Documents") {
                    store.openPinnedPage()
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])

                if !store.rootCollections.isEmpty {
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

            // MARK: Collection Menu (Schema, Views, Lists & Summary)
            CommandMenu("Collection") {
                Button("Edit Collection…") {
                    if let active = store.activeCollection {
                        store.editingCollection = active
                    }
                }
                .disabled(store.activeCollection == nil)

                Button("New Saved View…") {
                    store.showNewViewSheet = true
                }
                .disabled(store.activeCollection == nil)

                Divider()

                Button("Fields…") {
                    store.openFieldsInEditMode = false
                    store.showSchemaDesignerSheet = true
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .disabled(store.activeCollection == nil)

                Button("Shared Lists…") {
                    store.showListsManagerSheet = true
                }

                Button("Summary Bar…") {
                    store.showSummaryConfigSheet = true
                }
                .disabled(store.activeCollection == nil)
            }

            // MARK: Document Menu (Selected Record Actions, Auto-Fill & Quick Recipes)
            CommandMenu("Document") {
                Button("Edit Document…") {
                    if let doc = store.primarySelectedDocument {
                        store.beginEditDocumentSheet(for: doc.id)
                    }
                }
                .keyboardShortcut("e", modifiers: [.command])
                .disabled(store.primarySelectedDocument == nil)

                Button("Duplicate Document") {
                    if let doc = store.primarySelectedDocument {
                        _ = store.duplicateDocument(docID: doc.id)
                    }
                }
                .keyboardShortcut("d", modifiers: [.command])
                .disabled(store.primarySelectedDocument == nil)

                Button(store.primarySelectedDocument?.isFavorite == true ? "Unpin Document" : "Pin Document") {
                    if let doc = store.primarySelectedDocument {
                        store.toggleFavorite(docID: doc.id)
                    }
                }
                .disabled(store.primarySelectedDocument == nil)

                Divider()

                Button("Auto-Fill…") {
                    store.commandPaletteInitialTab = 1
                    store.showCommandPaletteSheet = true
                }
                .keyboardShortcut("k", modifiers: [.command, .shift])

                Button("Quick Recipes…") {
                    store.openQuickRecipesSheet()
                }
                .keyboardShortcut("r", modifiers: [.command, .option])
                .disabled(store.activeCollection == nil)

                Divider()

                Button("Delete Document", role: .destructive) {
                    store.deleteSelectedDocuments()
                }
                .disabled(store.selectedDocumentIDs.isEmpty)
            }

            // MARK: Tools Menu (Vault Lock, Security, API Keys, Shortcuts & Integrations)
            CommandMenu("Tools") {
                Button("Lock Collections") {
                    store.lockAllProtectedCollections()
                }
                .keyboardShortcut("l", modifiers: [.command, .control])

                Button("Privacy & Security…") {
                    presentAppWindowAndOpenSettings(subpage: "security")
                }

                Divider()

                Button("Catalog API Keys…") {
                    presentAppWindowAndOpenSettings(subpage: "catalogKeys")
                }

                Button("Apple Shortcuts…") {
                    presentAppWindowAndOpenSettings(subpage: "shortcuts")
                }

                Button("Spreadsheet Settings…") {
                    presentAppWindowAndOpenSettings(subpage: "spreadsheetsAndExport")
                }

                #if !CURIO_APP_STORE
                Button("Local API…") {
                    presentAppWindowAndOpenSettings(subpage: "dataBridge")
                }
                #endif
            }

            // MARK: Help Menu
            CommandGroup(replacing: .help) {
                Button("Curio Quick Guide…") {
                    presentAppWindowAndOpenSettings(subpage: "quickGuide")
                }
                .keyboardShortcut("?", modifiers: [.command])
            }
        }
    }

    private func presentAppWindowAndOpenSettings(subpage: String?) {
        NSApp.activate(ignoringOtherApps: true)
        if let win = NSApp.windows.first(where: { $0.canBecomeKey }) {
            win.makeKeyAndOrderFront(nil)
        }
        CurioFocusHelper.resignActiveTextInput()
        store.openSettingsModal(subpage: subpage)
    }

    private func exportActiveCollectionCSV() {
        guard let payload = store.exportActiveCollectionCSV() else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = payload.filename
        panel.allowedContentTypes = [.commaSeparatedText]
        if panel.runModal() == .OK, let dest = panel.url {
            try? payload.data.write(to: dest, options: .atomic)
        }
    }

    private func exportFullWorkspaceJSON() {
        guard let data = try? store.exportFullWorkspaceArchiveData() else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Curio-Workspace-Backup.json"
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let dest = panel.url {
            try? data.write(to: dest, options: .atomic)
        }
    }
}
