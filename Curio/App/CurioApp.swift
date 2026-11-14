import AppIntents
import AppKit
import CurioCore
import SwiftUI
import UniformTypeIdentifiers

@main
struct CurioApp: App {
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
            MainWorkspaceView(store: store)
                .frame(minWidth: 880, minHeight: 560)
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
        .defaultSize(width: 1180, height: 760)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    NSApp.activate(ignoringOtherApps: true)
                    if let win = NSApp.windows.first(where: { $0.canBecomeKey }) {
                        win.makeKeyAndOrderFront(nil)
                    }
                    CurioFocusHelper.resignActiveTextInput()
                    store.openSettingsModal(subpage: nil)
                }
                .keyboardShortcut(",", modifiers: [.command])
            }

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

                Divider()

                Menu("Spreadsheets") {
                    Button("Copy Table") {
                        store.copyActiveCollectionAsTSVToClipboard()
                    }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                    .disabled(store.activeCollection == nil)

                    Button("Paste Rows") {
                        store.pasteSpreadsheetRowsFromClipboard()
                    }
                    .keyboardShortcut("v", modifiers: [.command, .option])
                    .disabled(store.activeCollection == nil)

                    Divider()

                    Button("Import CSV…") {
                        store.requestCSVImportDialog = true
                    }
                    .keyboardShortcut("i", modifiers: [.command, .shift])

                    Button("Sync CSV…") {
                        store.requestSpreadsheetSyncDialog = true
                    }
                    .disabled(store.activeCollection == nil)

                    Button("Export CSV…") {
                        exportActiveCollectionCSV()
                    }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                    .disabled(store.activeCollection == nil)

                    Divider()

                    Button("Spreadsheet Settings…") {
                        store.openSettingsModal(subpage: "spreadsheetsAndExport")
                    }
                }

                Menu("Backups") {
                    Button("Back Up Workspace…") {
                        exportFullWorkspaceJSON()
                    }

                    Button("Restore Backup…") {
                        store.requestWorkspaceImportDialog = true
                    }
                }
            }

            CommandGroup(after: .undoRedo) {
                Button("Restore Deleted Item") {
                    store.undoLastDelete()
                }
                .keyboardShortcut("z", modifiers: [.command, .option])
                .disabled(store.undoDeletedStack.isEmpty)
            }

            CommandMenu("Collection") {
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

                Divider()

                Button("Filter…") {
                    store.focusCollectionSearchTrigger += 1
                }
                .keyboardShortcut("f", modifiers: [.command])

                Button("Search All…") {
                    store.commandPaletteInitialTab = 0
                    store.showCommandPaletteSheet = true
                }
                .keyboardShortcut("k", modifiers: [.command])

                Button("Auto-Fill…") {
                    store.commandPaletteInitialTab = 1
                    store.showCommandPaletteSheet = true
                }
                .keyboardShortcut("k", modifiers: [.command, .shift])

                Divider()

                Button("Fields…") {
                    store.openFieldsInEditMode = false
                    store.showSchemaDesignerSheet = true
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .disabled(store.activeCollection == nil)

                Button("Lists…") {
                    store.showListsManagerSheet = true
                }

                Button("Summary…") {
                    store.showSummaryConfigSheet = true
                }
                .disabled(store.activeCollection == nil)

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

                Divider()

                Button("Back") {
                    store.navigateBack()
                }
                .keyboardShortcut("[", modifiers: [.command])
                .disabled(!store.canNavigateBack)

                Button("Pinned") {
                    store.openPinnedPage()
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])

                Button("Shortcuts…") {
                    store.openSettingsModal(subpage: "shortcuts")
                }

                #if !CURIO_APP_STORE
                Button("Local API…") {
                    store.openSettingsModal(subpage: "dataBridge")
                }
                #endif

                Button("Privacy & Security…") {
                    store.openSettingsModal(subpage: "security")
                }

                Button("Lock Collections") {
                    store.lockAllProtectedCollections()
                }
                .keyboardShortcut("l", modifiers: [.command, .control])

                Divider()

                Button("Toggle Inspector") {
                    store.isInspectorVisible.toggle()
                }
                .keyboardShortcut("i", modifiers: [.command, .option])
            }
        }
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
