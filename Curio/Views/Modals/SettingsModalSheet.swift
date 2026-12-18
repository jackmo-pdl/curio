import AppIntents
import AppKit
import CoreImage.CIFilterBuiltins
import CryptoKit
import CurioCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 9. `Settings` Modal Sheet (`media_...923f9c40.jpg`)

public struct SettingsModalSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) var dismiss

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        CurioSettingsContent(store: store, onClose: { dismiss() })
            .frame(width: 476, height: 590)
    }
}

struct CurioSettingsContent: View {
    @Bindable var store: WorkspaceStore
    var onClose: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State var subpage: Subpage?
    @State var selectedGuideTopic: QuickGuideTopic?
    @State var isNavigatingForward: Bool = true
    @State var tmdbKey: String = ""
    @State var brandfetchKey: String = ""
    @State var braveSearchKey: String = ""
    @State var discogsKey: String = ""
    @State var googleBooksKey: String = ""
    @State var catalogProxyURL: String = ""
    @State var showExportFormatPrompt: Bool = false
    @State var selectedExportFormat: SpreadsheetExportFormat = .csvExcelBOM
    @State var showBackupFormatPrompt: Bool = false
    @State var backupUseEncryption: Bool = true
    @State var backupSecretInput: String = ""
    @State var showNetworkActivitySheet: Bool = false
    @State var showDecryptionKeySheet: Bool = false
    @State var showSecurityAuditSheet: Bool = false
    @State var showLinkedDevicesSheet: Bool = false
    @State var showDiagnosticsSheet: Bool = false
    @State var exampleOverwritePrompt: CurioConfirmationAlertPrompt?

    enum Subpage: Equatable {
        case spreadsheetsAndExport
        case shortcuts
        case shortcutsActivity
        case catalogKeys
        case security
        case storage
        case quickGuide
    }

    enum QuickGuideTopic: String, CaseIterable, Identifiable {
        case collections
        case fieldsAndFormulas
        case documentsAndLinks
        case summaryExplorerCharts
        case spreadsheetsImportExport
        case shortcutsAndDataBridge

        var id: String { rawValue }

        var numberTitle: String {
            switch self {
            case .collections: return "1. Collections & Sub-collections"
            case .fieldsAndFormulas: return "2. Fields, Dividers & Formulas"
            case .documentsAndLinks: return "3. Documents & Cross-References"
            case .summaryExplorerCharts: return "4. Summary, Explorer & Charts"
            case .spreadsheetsImportExport: return "5. Spreadsheets, Import & Export"
            case .shortcutsAndDataBridge:
                return "6. Siri Shortcuts & Deep Links"
            }
        }

        var shortHeaderTitle: String {
            switch self {
            case .collections: return "Collections & Sub-collections"
            case .fieldsAndFormulas: return "Fields, Dividers & Formulas"
            case .documentsAndLinks: return "Documents & Cross-References"
            case .summaryExplorerCharts: return "Summary, Explorer & Charts"
            case .spreadsheetsImportExport: return "Spreadsheets, Import & Export"
            case .shortcutsAndDataBridge: return "Shortcuts & Deep Links"
            }
        }

        var iconName: String {
            switch self {
            case .collections: return "folder.fill.badge.plus"
            case .fieldsAndFormulas: return "slider.horizontal.3"
            case .documentsAndLinks: return "link.circle.fill"
            case .summaryExplorerCharts: return "chart.pie.fill"
            case .spreadsheetsImportExport: return "tablecells.fill"
            case .shortcutsAndDataBridge: return "sparkles.rectangle.stack.fill"
            }
        }

        var colorHex: String {
            switch self {
            case .collections: return "#007AFF"
            case .fieldsAndFormulas: return "#5856D6"
            case .documentsAndLinks: return "#34C759"
            case .summaryExplorerCharts: return "#FF9500"
            case .spreadsheetsImportExport: return "#00C7BE"
            case .shortcutsAndDataBridge: return "#AF52DE"
            }
        }

        var overview: String {
            switch self {
            case .collections:
                return "Organize books, subscriptions, research, inventory, or media into structured collections — and nest sub-collections cleanly inside parent folders in the sidebar."
            case .fieldsAndFormulas:
                return "Customize every collection with 23 specialized field types (including repeating Group fields), Conditional Visibility, visual card dividers, live Formulas, and Rollups."
            case .documentsAndLinks:
                return "Capture rich records with cover art, attachments, encrypted secrets, and two-way relational links that connect documents across collections."
            case .summaryExplorerCharts:
                return "Aggregate live totals in the Summary bar or switch into full-window Explorer mode for sortable Tables, visual Galleries, Kanban Boards, and Swift Charts."
            case .spreadsheetsImportExport:
                return "Round-trip tables effortlessly with Apple Numbers, Excel, and Google Sheets without creating duplicate rows, or archive your entire workspace as lossless JSON."
            case .shortcutsAndDataBridge:
                return "Automate Curio with 12 native Apple Shortcuts actions and zero-code curio:// quick-capture and deep-link URLs."
            }
        }

        var steps: [(heading: String, detail: String)] {
            switch self {
            case .collections:
                return [
                    ("Create a Collection", "Click the + button at the top of the left sidebar (or press ⇧⌘N). Pick a curated starter template or start from a blank custom schema."),
                    ("Nest Sub-collections", "When creating or editing a collection (⋯ → Edit → Edit Collection…), set Location to any parent collection to organize hierarchical trees."),
                    ("Customize Icon, Color & Sorting", "Choose an SF Symbol badge, accent color, default sort field, and optional Online Catalog Auto-Fill domain (Books, Movies, Music, Games, General)."),
                    ("Pin Key Records", "Pin important documents from any collection so they appear together inside the unified Pinned view (⇧⌘P) at the top of your sidebar.")
                ]
            case .fieldsAndFormulas:
                return [
                    ("Open the Schema Designer", "Open any collection or document and choose ⋯ → Fields to add, edit, or reorder fields."),
                    ("Configure Visual Hierarchy", "Toggle Show in List to surface key fields as subtitles in the middle column, and enable Add Divider After to group related fields into clean cards in the inspector."),
                    ("Write Live Formulas", "Add a Formula field and click token pills like {Amount} or {Author.Country} to compute math, conditionals, or date/text expressions on the fly."),
                    ("Aggregate with Rollups", "Add a Rollup field pointing to a Document Reference or Inverse Relationship field to calculate Count, Sum, Average, Min, or Max across linked records.")
                ]
            case .documentsAndLinks:
                return [
                    ("Add & Edit Documents", "Click the compose button (pencil in a square, ⌘N) in a collection or document to create a new document, or click the dials button (⌘E) next to it in a document to edit that document."),
                    ("Link Across Collections", "Add a Document Reference (single link) or Documents (multi-link) field targeting another collection — e.g., linking Books to Authors."),
                    ("Automatic Two-Way Relationships", "Keep 'Create reciprocal Inverse Relationship field' enabled when saving a link field so the target collection automatically lists every back-linked record."),
                    ("Auto-Fill Metadata & Cover Art", "Click ⋯ → Edit → Auto-Fill from Online Catalog… (or use Auto-Fill inside the document editor) to pull titles, creators, years, and artwork automatically.")
                ]
            case .summaryExplorerCharts:
                return [
                    ("Pin Live Totals to the List", "Click ⋯ → Summary in the middle column to choose Sum, Average, Median, Min, Max, or Count per field, and toggle Pin to Bottom for always-visible metrics."),
                    ("Switch View Modes", "Use the View Mode switcher or shortcuts to move between List (⇧⌘1), Gallery (⇧⌘G), Table (⇧⌘2), and Board (⇧⌘3)."),
                    ("Explore Charts Modal", "Click the Charts button in the toolbar, choose ⋯ → Charts…, or press ⇧⌘4 to open the interactive Bar, Donut, and Trend Charts sheet.")
                ]
            case .spreadsheetsImportExport:
                return [
                    ("Copy to Numbers / Excel / Sheets", "Press ⇧⌘C (or use Settings → Spreadsheets & Sync) to copy the active collection as tab-separated rows with evaluated Formulas."),
                    ("Idempotent Paste & Upsert", "Edit cells or add rows in your spreadsheet, copy them, and press ⌥⌘V in Curio. Rows match by Short ID or Title — updating existing records cleanly instead of duplicating them."),
                    ("Import or Sync .CSV / .TSV Files", "Import any CSV/TSV to auto-detect field types for a new collection, or sync a file directly into an existing collection."),
                    ("Multi-Format Export & Backups", "Open Settings → Export & Backups to export Excel-ready CSV, TSV, Markdown tables, JSON records, or a complete workspace backup archive.")
                ]
            case .shortcutsAndDataBridge:
                return [
                    ("Automate with Apple Shortcuts", "Open Apple Shortcuts and search for 'Curio' to chain Add Document, Auto-Fill from Online Catalog, Find Documents, Get Field, Calculate Summary, and Sync Spreadsheet."),
                    ("Add 1-Click Starter Shortcuts", "Open Settings → Siri & Apple Shortcuts and click + Add next to any of Curio's 12 actions to install a pre-built workflow."),
                    ("Capture Instantly via URL Scheme", "Invoke curio://add?collection=Name&title=Item&Field=Value from Raycast, Alfred, Obsidian, or browser bookmarklets.")
                ]
            }
        }

        var codeOrShortcutExample: String {
            switch self {
            case .collections:
                return "⇧⌘N  New Collection    ⌘,  Settings\n⇧⌘P  Pinned View       ⌘[  Navigate Back"
            case .fieldsAndFormulas:
                return "ifelse({Duration} == \"Year\", {Amount} / 12, {Amount})\nround({Price} * (1 - {Discount}), 2)"
            case .documentsAndLinks:
                return "⌘N   New Document      ⌘E  Edit Selected Document\n⌘F   Search Workspace  ⌥⌘I Toggle Detail Column"
            case .summaryExplorerCharts:
                return "⇧⌘1 List   ⇧⌘G Gallery   ⇧⌘2 Table   ⇧⌘3 Board   ⇧⌘4 Charts…"
            case .spreadsheetsImportExport:
                return "⇧⌘C  Copy Active Table (TSV)\n⌥⌘V  Paste & Upsert Rows by Short ID / Title"
            case .shortcutsAndDataBridge:
                return "curio://add?collection=Subscriptions&title=Linear&Amount=10\ncurio://open?id=AB12CD"
            }
        }

        var helpfulTips: [String] {
            switch self {
            case .collections:
                return [
                    "Right-click any collection in the sidebar for quick access to Fields, Charts, Copy Table, Sub-collections, and Touch ID Lock.",
                    "Collections locked with Password & Touch ID are automatically hidden from global search and Shortcuts until unlocked."
                ]
            case .fieldsAndFormulas:
                return [
                    "Password / Secret fields encrypt values with AES-GCM using a 256-bit key stored in your macOS Keychain.",
                    "Cross-collection dot syntax like {Publisher.Country} pulls values directly through Document Reference links."
                ]
            case .documentsAndLinks:
                return [
                    "Every document has a stable Short ID (visible in ⋯ → Copy URL) so external notes in Obsidian or Things can deep-link straight back to it.",
                    "Click any linked document chip in the inspector to jump directly to that record, then press ⌘[ to return."
                ]
            case .summaryExplorerCharts:
                return [
                    "Active search or quick-filter pills also scope Summary totals and CSV/TSV clipboard copies so you can analyze filtered subsets.",
                    "Kanban boards automatically group records by any Single-Select field in your collection."
                ]
            case .spreadsheetsImportExport:
                return [
                    "Keep the Short ID column when editing in Numbers or Excel if you plan to rename document titles and still want in-place updates on paste.",
                    "Encrypted Workspace Backups (.curioarchive) preserve all schemas, picklists, formulas, relationships, records, and attachments in a single portable file."
                ]
            case .shortcutsAndDataBridge:
                return [
                    "In Shortcuts' Add or Update Document action, pass multiple fields at once using simple 'Key = Value' lines.",
                    "You can disable Shortcuts & curio:// URL access anytime in Settings → Privacy & Security."
                ]
            }
        }
    }

    var body: some View {
        ZStack {
            if onClose == nil {
                CurioColumnBackground()
            }

            if let topic = selectedGuideTopic {
                quickGuideDetailPage(topic)
                    .transition(.curioSubpagePush(isForward: isNavigatingForward, reduceMotion: reduceMotion))
            } else if let subpage {
                subpageBody(subpage)
                    .id(subpage)
                    .transition(.curioSubpagePush(isForward: isNavigatingForward, reduceMotion: reduceMotion))
            } else {
                rootSettingsMenu
                    .transition(.curioSubpagePush(isForward: isNavigatingForward, reduceMotion: reduceMotion))
            }
        }
        .clipped()
        .onAppear {
            applyInitialSubpageIfNeeded()
        }
        .onChange(of: store.settingsInitialSubpage) { _, _ in
            applyInitialSubpageIfNeeded()
        }
        .sheet(isPresented: $showExportFormatPrompt) {
            exportFormatPromptSheet
        }
        .sheet(isPresented: $showBackupFormatPrompt) {
            backupFormatPromptSheet
        }
        .onAppear {
            if store.requestBackupPromptFromMenu {
                store.requestBackupPromptFromMenu = false
                backupUseEncryption = true
                backupSecretInput = ""
                Task { @MainActor in
                    showBackupFormatPrompt = true
                }
            }
        }
        .onChange(of: store.requestBackupPromptFromMenu) { _, requested in
            if requested {
                store.requestBackupPromptFromMenu = false
                backupUseEncryption = true
                backupSecretInput = ""
                showBackupFormatPrompt = true
            }
        }
        .sheet(isPresented: $showNetworkActivitySheet) {
            OutboundNetworkActivitySheet(store: store)
        }
        .sheet(isPresented: $showDecryptionKeySheet) {
            VaultDecryptionKeySheet(store: store)
        }
        .sheet(isPresented: $showSecurityAuditSheet) {
            PrivacyAuditProofSheet(store: store)
        }
        .sheet(isPresented: $showLinkedDevicesSheet) {
            LinkedDevicesSyncSheet(store: store)
        }
        .sheet(isPresented: $showDiagnosticsSheet) {
            LocalDiagnosticsReportSheet(store: store)
        }
    }

    func applyInitialSubpageIfNeeded() {
        guard let target = store.settingsInitialSubpage else { return }
        selectedGuideTopic = nil
        switch target {
        case "dataBridge", "shortcuts":
            subpage = .shortcuts
        case "shortcutsActivity":
            subpage = .shortcutsActivity
        case "spreadsheets", "exportBackups", "spreadsheetsAndExport":
            subpage = .spreadsheetsAndExport
        case "security", "privacy":
            subpage = .security
        case "catalogKeys", "catalogPacks":
            loadCatalogKeyDrafts()
            subpage = .catalogKeys
        case "quickGuide", "help":
            subpage = .quickGuide
        default:
            break
        }
        store.settingsInitialSubpage = nil
    }

    var settingsHeaderBar: some View {
        HStack(spacing: 10) {
            if selectedGuideTopic != nil {
                Button {
                    isNavigatingForward = false
                    CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                        selectedGuideTopic = nil
                    }
                } label: {
                    CurioMacToolbarIcon("chevron.backward")
                        .frame(width: 24, height: 24)
                }
                .curioGlassButton(shape: .circle)
                .help("Back to Quick Guide")
                .accessibilityLabel("Back to Quick Guide")
            } else if subpage == .shortcutsActivity {
                Button {
                    isNavigatingForward = false
                    CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                        subpage = .shortcuts
                    }
                } label: {
                    CurioMacToolbarIcon("chevron.backward")
                        .frame(width: 24, height: 24)
                }
                .curioGlassButton(shape: .circle)
                .help("Back to Siri & Apple Shortcuts")
                .accessibilityLabel("Back to Siri & Apple Shortcuts")
            } else if subpage != nil {
                Button {
                    isNavigatingForward = false
                    CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                        subpage = nil
                    }
                } label: {
                    CurioMacToolbarIcon("chevron.backward")
                        .frame(width: 24, height: 24)
                }
                .curioGlassButton(shape: .circle)
                .help("Back to Settings")
                .accessibilityLabel("Back to Settings")
            } else if let onClose {
                Button(action: onClose) {
                    CurioMacToolbarIcon("xmark")
                        .frame(width: 24, height: 24)
                }
                .curioGlassButton(shape: .circle)
                .help("Close")
                .accessibilityLabel("Close Settings")
                .keyboardShortcut(.cancelAction)
            }

            Text(headerTitle)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)

            Spacer()

            if let info = currentHeaderInfo {
                CurioHeaderInfoButton(
                    title: info.title,
                    summary: info.summary,
                    steps: info.steps,
                    example: info.example
                )
            }
        }
        .padding(.horizontal, 20)
        .frame(height: 52)
    }

    var headerTitle: String {
        if let topic = selectedGuideTopic {
            return topic.shortHeaderTitle
        }
        switch subpage {
        case .none: return "Settings"
        case .spreadsheetsAndExport: return "Spreadsheets, Import & Export"
        case .shortcuts: return "Siri & Apple Shortcuts"
        case .shortcutsActivity: return "Shortcuts Activity"
        case .catalogKeys: return "Catalog Packs & API Keys"
        case .security: return "Privacy & Security"
        case .storage: return "Storage"
        case .quickGuide: return "Quick Guide"
        }
    }

    var currentHeaderInfo: (title: String, summary: String, steps: [(heading: String, detail: String)], example: String?)? {
        if let topic = selectedGuideTopic {
            return (
                title: topic.shortHeaderTitle,
                summary: topic.overview,
                steps: Array(topic.steps.prefix(3)),
                example: topic.codeOrShortcutExample
            )
        }
        switch subpage {
        case .none:
            return nil
        case .spreadsheetsAndExport:
            return (
                title: "Spreadsheets, Import & Export",
                summary: "Copy, paste, sync, import, and export tabular data between Curio and Apple Numbers, Excel, or Google Sheets, or back up your entire workspace.",
                steps: [
                    ("Clipboard Sync (⇧⌘C / ⌥⌘V)", "Copy your active collection to the clipboard, edit or append rows in Numbers/Excel/Sheets, and Paste to upsert by Short ID or Title without duplicates."),
                    ("Import, Sync & Multi-Format Export", "Sync a .csv / .tsv file into your active collection, import a spreadsheet as a new collection, or click Export… to choose CSV, TSV, Markdown, or JSON."),
                    ("End-to-End Encrypted Backups", "Click Back Up… to create a zero-knowledge AES-256-GCM encrypted .curioarchive (PBKDF2 600,000 rounds) or a portable .json archive.")
                ],
                example: "Matched columns on Paste/Sync: Short ID, Title, and any Field Name."
            )
        case .shortcuts:
            return (
                title: "Siri & Apple Shortcuts",
                summary: "Automate Curio from macOS Shortcuts, Siri voice commands, Raycast, Alfred, or Markdown apps using native App Intents and curio:// URLs with per-collection access control.",
                steps: [
                    ("Per-Collection Access", "Set each collection to Allowed, Require Touch ID, or Hidden from Shortcuts. Protected and device-only collections default to Hidden."),
                    ("Local Quick Recipes", "Run built-in Quick Recipes 100% locally on your Mac without Apple Shortcuts or iCloud."),
                    ("Zero-Code URL Capture", "Open curio://add?... links from any launcher, script, or bookmarklet to add records instantly.")
                ],
                example: "curio://add?collection=Subscriptions&title=Linear&Amount=10&Duration=Month"
            )
        case .shortcutsActivity:
            return (
                title: "Shortcuts Activity (RAM-Only)",
                summary: "Inspect recent Apple Shortcuts & Siri actions executed during this session. Entries live strictly in volatile memory and are never written to disk.",
                steps: [
                    ("Verify Automation Access", "Review which action ran, which collection or alias was targeted, and whether access succeeded or was blocked."),
                    ("Ephemeral Audit Trail", "Quitting Curio or clicking Clear immediately purges the in-memory activity list.")
                ],
                example: nil
            )
        case .catalogKeys:
            return (
                title: "Catalog API Keys",
                summary: "Music, Books, Apps, Logos, and Web Image Search work automatically whenever Online Services are enabled. Add optional specialist keys below if you want extended TMDB film posters, Discogs vinyl pressings, or Google Books metadata.",
                steps: [
                    ("Film & Logos (TMDB + Brandfetch / Logo.dev)", "Add an optional TMDB key for textless 2:3 posters, or a publishable Brandfetch Client ID / Logo.dev pk_ key for light and dark wordmarks. This product uses the TMDB API when configured, but is not endorsed or certified by TMDB."),
                    ("This-Device-Only Keychain", "Keys are stored exclusively in your local macOS Keychain — leave any field blank and click Save to clear it.")
                ],
                example: nil
            )
        case .security:
            return (
                title: "Zero-Trust Privacy & Encryption",
                summary: "Curio runs with zero servers, zero accounts, and zero telemetry. Offline Mode is on by default, and protected collections encrypt every record and attachment on disk with AES-256-GCM.",
                steps: [
                    ("Offline Mode by Default", "Blocks all outbound HTTP and DNS requests until you explicitly allow Online Catalog Auto-Fill. Inspect or toggle individual providers via Activity…"),
                    ("28-Character Decryption Key & RAM-Only Mode", "Like Apple Advanced Data Protection and hardware crypto wallets, only your 28-character Decryption Key (or memorized RAM-Only Passphrase) can unlock encrypted data."),
                    ("Forensic Hygiene & Audit", "SQLite secure_delete overwrites deleted rows, photo GPS/EXIF metadata is stripped on import, and Verify… shows terminal commands to independently audit Curio.")
                ],
                example: "Shortcut: Press ⌃⌘L anytime to lock all protected collections immediately."
            )
        case .storage:
            return (
                title: "Local Storage & Media",
                summary: "Curio is 100% local-first. Your database runs on SQLite WAL mode with PRAGMA secure_delete = ON alongside content-addressed media attachments on your Mac.",
                steps: [
                    ("SQLite WAL Database", "Provides instant startup, full-text FTS5 indexing, and crash-safe atomic writes with zero cloud lock-in."),
                    ("Encrypted Media Storage", "Cover art and images strip GPS/EXIF metadata on import and encrypt on disk (AES-256-GCM) when stored inside a protected collection.")
                ],
                example: nil
            )
        case .quickGuide:
            return (
                title: "Curio Quick Guide",
                summary: "Click any topic card below to open a step-by-step walkthrough with keyboard shortcuts, syntax examples, and workflow tips.",
                steps: [],
                example: nil
            )
        }
    }

    // MARK: - Root Settings Menu (Apple System Settings Organization)

    var rootSettingsMenu: some View {
        let _ = store.privacyRefreshRevision
        let dbBytes = (try? FileManager.default.attributesOfItem(atPath: store.database.databaseURL.path)[.size] as? Int64) ?? 0

        return ScrollView {
            VStack(spacing: 14) {
                // Group 1: Spreadsheets, Import, Export & Backups (Unified)
                VStack(spacing: 0) {
                    settingsRow(
                        icon: "tablecells.fill",
                        hex: "#34C759",
                        title: "Spreadsheets, Import & Export"
                    ) {
                        isNavigatingForward = true
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) { subpage = .spreadsheetsAndExport }
                    }
                }
                .curioGroupedCard(cornerRadius: 12)

                // Group 2: Automation & Catalog APIs
                VStack(spacing: 0) {
                    settingsRow(
                        icon: "sparkles.rectangle.stack.fill",
                        hex: "#5856D6",
                        title: "Siri & Apple Shortcuts"
                    ) {
                        isNavigatingForward = true
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) { subpage = .shortcuts }
                    }
                    Divider().padding(.leading, 54)
                    settingsRow(
                        icon: "sparkles",
                        hex: "#007AFF",
                        title: "Catalog Packs & API Keys"
                    ) {
                        loadCatalogKeyDrafts()
                        isNavigatingForward = true
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) { subpage = .catalogKeys }
                    }
                }
                .curioGroupedCard(cornerRadius: 12)

                // Group 3: Workspace, Security, Storage & Curio Pro
                VStack(spacing: 0) {
                    settingsRow(
                        icon: "list.bullet.rectangle",
                        hex: "#32ADE6",
                        title: "Lists"
                    ) {
                        onClose?()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                            store.showListsManagerSheet = true
                        }
                    }
                    Divider().padding(.leading, 54)
                    settingsRow(
                        icon: "lock.shield.fill",
                        hex: "#007AFF",
                        title: "Privacy & Security",
                        value: CurioPrivacyPolicy.shared.isOfflineModeEnabled ? "Offline" : nil
                    ) {
                        isNavigatingForward = true
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) { subpage = .security }
                    }
                    Divider().padding(.leading, 54)
                    settingsRow(
                        icon: "externaldrive.fill",
                        hex: "#FF9500",
                        title: "Storage",
                        value: dbBytes > 0 ? ByteCountFormatter.string(fromByteCount: dbBytes, countStyle: .file) : nil
                    ) {
                        isNavigatingForward = true
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) { subpage = .storage }
                    }
                    Divider().padding(.leading, 54)
                    settingsRow(
                        icon: "crown.fill",
                        hex: "#5856D6",
                        title: "Curio Pro",
                        value: store.proStore.isProUnlocked ? "Lifetime Active" : "Free Tier"
                    ) {
                        onClose?()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                            store.showProPaywallSheet = true
                        }
                    }
                }
                .curioGroupedCard(cornerRadius: 12)

                // Group 4: Help
                VStack(spacing: 0) {
                    settingsRow(
                        icon: "book.fill",
                        hex: "#34C759",
                        title: "Quick Guide"
                    ) {
                        selectedGuideTopic = nil
                        isNavigatingForward = true
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) { subpage = .quickGuide }
                    }
                }
                .curioGroupedCard(cornerRadius: 12)
            }
            .padding(.horizontal, 18)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll { settingsHeaderBar }
    }

    func settingsRow(
        icon: String,
        hex: String,
        title: String,
        value: String? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                CurioSettingsBadgeIcon(systemName: icon, colorHex: hex)
                Text(title)
                    .font(.system(size: 13.5, weight: .regular))
                    .foregroundStyle(.primary)
                Spacer()
                if let value, !value.isEmpty {
                    Text(value)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                Image(systemName: "chevron.forward")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .curioInteractiveRowStyle()
    }

    func settingsFooterCaption(_ text: String, monospaced: Bool = false) -> some View {
        Text(text)
            .font(.system(size: 11.5, design: monospaced ? .monospaced : .default))
            .foregroundStyle(.secondary)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 6)
            .padding(.top, -6)
    }

    // MARK: - Subpage Router

    @ViewBuilder
    func subpageBody(_ page: Subpage) -> some View {
        switch page {
        case .spreadsheetsAndExport:
            spreadsheetsAndExportSubpage

        case .shortcuts:
            shortcutsGallerySubpage

        case .shortcutsActivity:
            shortcutsActivitySubpage

        case .security:
            securityAndPrivacySubpage

        case .catalogKeys:
            ScrollView {
                VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                    MacCatalogPacksManagerSection(store: store)

                    CurioSectionHeader("Optional Specialist Keys")

                    CurioFormCard {
                        catalogSecretRow(
                            providerLabel: "TMDB (Film)",
                            placeholder: "Optional API Key or Read Token",
                            text: $tmdbKey
                        )

                        CurioFormDivider()

                        catalogSecretRow(
                            providerLabel: "Brandfetch / Logo.dev",
                            placeholder: "Optional Client ID or pk_…",
                            text: $brandfetchKey
                        )

                        CurioFormDivider()

                        catalogSecretRow(
                            providerLabel: "Discogs",
                            placeholder: "Optional Personal Token",
                            text: $discogsKey
                        )

                        CurioFormDivider()

                        catalogSecretRow(
                            providerLabel: "Google Books",
                            placeholder: "Optional API Key",
                            text: $googleBooksKey
                        )

                        CurioFormDivider()

                        catalogSecretRow(
                            providerLabel: "Brave Search",
                            placeholder: "Optional Web Image API Key",
                            text: $braveSearchKey
                        )

                        CurioFormDivider()

                        catalogPlainTextRow(
                            providerLabel: "Proxy URL",
                            placeholder: "Optional https://proxy.example.com",
                            text: $catalogProxyURL
                        )

                        CurioFormDivider()

                        CurioFormControlRow("Keychain Credentials", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Button("Save") {
                                do {
                                    try store.cipher.saveAPIKey(tmdbKey, for: .tmdb)
                                    try store.cipher.saveAPIKey(brandfetchKey, for: .brandfetchClientID)
                                    try store.cipher.saveAPIKey(braveSearchKey, for: .braveSearch)
                                    try store.cipher.saveAPIKey(discogsKey, for: .discogs)
                                    try store.cipher.saveAPIKey(googleBooksKey, for: .googleBooks)
                                    try store.cipher.saveAPIKey(catalogProxyURL, for: .catalogProxyBaseURL)
                                    store.showUndoDeleteBanner = false
                                    store.alertBannerMessage = "Saved API keys to macOS Keychain."
                                } catch {
                                    store.showUndoDeleteBanner = false
                                    store.alertBannerMessage = error.localizedDescription
                                }
                            }
                            .curioPillButton(prominent: true)
                        }
                    }
                }
                .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                .padding(.top, 4)
                .padding(.bottom, 22)
            }
            .curioFluidScroll { settingsHeaderBar }

        case .storage:
            let dbBytes = (try? FileManager.default.attributesOfItem(atPath: store.database.databaseURL.path)[.size] as? Int64) ?? 0
            ScrollView {
                VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                    CurioFormCard {
                        CurioFormControlRow("Collections", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Text("\(store.collections.count)").foregroundStyle(.secondary)
                        }
                        CurioFormDivider()
                        CurioFormControlRow("Documents (Active View)", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Text("\(store.orderedDocumentIDs.count)").foregroundStyle(.secondary)
                        }
                        CurioFormDivider()
                        CurioFormControlRow("Database Size", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Text(ByteCountFormatter.string(fromByteCount: dbBytes, countStyle: .file)).foregroundStyle(.secondary)
                        }
                        CurioFormDivider()
                        CurioFormControlRow("Library Folder", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Button("Show in Finder") {
                                NSWorkspace.shared.activateFileViewerSelecting([store.database.databaseURL])
                            }
                            .curioPillButton()
                        }
                        CurioFormDivider()
                        CurioFormControlRow("Example Collections", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            Button("Add Examples…") {
                                let existingCount = CurioDestructiveImpact.existingExampleCollectionCount(in: store.coreStore)
                                let runInstall = {
                                    do {
                                        let count = try store.installExampleCollections(overwriteExisting: true)
                                        UserDefaults.standard.set(true, forKey: CurioExampleShowcase.seedDefaultsKey)
                                        store.showUndoDeleteBanner = false
                                        store.alertBannerMessage = "Loaded \(count) example collections and sample documents."
                                    } catch {
                                        store.showUndoDeleteBanner = false
                                        store.alertBannerMessage = error.localizedDescription
                                    }
                                }
                                if existingCount > 0 {
                                    exampleOverwritePrompt = CurioDestructiveImpact.exampleOverwritePrompt(
                                        existingCount: existingCount,
                                        onConfirm: runInstall
                                    )
                                } else {
                                    runInstall()
                                }
                            }
                            .curioPillButton()
                        }
                    }
                }
                .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                .padding(.top, 4)
                .padding(.bottom, 22)
            }
            .curioFluidScroll { settingsHeaderBar }
            .alert(
                exampleOverwritePrompt?.title ?? "Replace Example Collections?",
                isPresented: Binding(
                    get: { exampleOverwritePrompt != nil },
                    set: { if !$0 { exampleOverwritePrompt = nil } }
                )
            ) {
                Button("Cancel", role: .cancel) {
                    exampleOverwritePrompt = nil
                }
                if let prompt = exampleOverwritePrompt {
                    Button(prompt.confirmButtonTitle, role: .destructive) {
                        let action = prompt.onConfirm
                        exampleOverwritePrompt = nil
                        action()
                    }
                }
            } message: {
                if let prompt = exampleOverwritePrompt {
                    Text(prompt.message)
                }
            }

        case .quickGuide:
            quickGuideTopicsSubpage
        }
    }

    func loadCatalogKeyDrafts() {
        tmdbKey = store.cipher.loadAPIKey(for: .tmdb) ?? ""
        brandfetchKey = store.cipher.loadAPIKey(for: .brandfetchClientID) ?? ""
        braveSearchKey = store.cipher.loadAPIKey(for: .braveSearch) ?? ""
        discogsKey = store.cipher.loadAPIKey(for: .discogs) ?? ""
        googleBooksKey = store.cipher.loadAPIKey(for: .googleBooks) ?? ""
        catalogProxyURL = store.cipher.loadAPIKey(for: .catalogProxyBaseURL) ?? ""
    }

    func catalogSecretRow(
        providerLabel: String,
        placeholder: String,
        text: Binding<String>
    ) -> some View {
        HStack(spacing: 12) {
            Text(providerLabel)
                .font(.system(size: 13.5, weight: .regular))
                .foregroundStyle(.primary)
                .frame(width: 96, alignment: .leading)

            SecureField(
                "",
                text: text,
                prompt: Text(placeholder).foregroundStyle(.secondary.opacity(0.55))
            )
            .textFieldStyle(.plain)
            .font(.system(size: 13.5))
        }
        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
        .padding(.vertical, CurioFormMetrics.rowVerticalPadding)
    }

    func catalogPlainTextRow(
        providerLabel: String,
        placeholder: String,
        text: Binding<String>
    ) -> some View {
        HStack(spacing: 12) {
            Text(providerLabel)
                .font(.system(size: 13.5, weight: .regular))
                .foregroundStyle(.primary)
                .frame(width: 96, alignment: .leading)

            TextField(
                "",
                text: text,
                prompt: Text(placeholder).foregroundStyle(.secondary.opacity(0.55))
            )
            .textFieldStyle(.plain)
            .font(.system(size: 13.5))
        }
        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
        .padding(.vertical, CurioFormMetrics.rowVerticalPadding)
    }

    // MARK: - 1. Spreadsheets, Import & Export Subpage (Unified Apple System Settings Layout)

    var spreadsheetsAndExportSubpage: some View {
        let activeCol = store.activeSpreadsheetCollection

        return ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioSectionHeader(activeCol.map { "Active Collection (\($0.name))" } ?? "Active Collection (Select a Collection)")

                CurioFormCard {
                    CurioFormControlRow("Copy Table to Clipboard", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Copy") {
                            if let colID = activeCol?.id {
                                store.copyActiveCollectionAsTSVToClipboard(for: colID)
                            }
                        }
                        .curioPillButton()
                        .disabled(activeCol == nil)
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Paste & Sync Rows", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Paste") {
                            if let colID = activeCol?.id {
                                store.pasteSpreadsheetRowsFromClipboard(into: colID)
                            }
                        }
                        .curioPillButton()
                        .disabled(activeCol == nil)
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Sync Spreadsheet File", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Sync…") {
                            onClose?()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                                store.requestSpreadsheetSyncDialog = true
                            }
                        }
                        .curioPillButton()
                        .disabled(activeCol == nil)
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Export Collection", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Export…") {
                            showExportFormatPrompt = true
                        }
                        .curioPillButton()
                        .disabled(activeCol == nil)
                    }
                }

                CurioSectionHeader("New Collection")

                CurioFormCard {
                    CurioFormControlRow("Import Spreadsheet (.csv, .tsv)", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Import…") {
                            onClose?()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                                store.requestCSVImportDialog = true
                            }
                        }
                        .curioPillButton()
                    }
                }

                CurioSectionHeader("Workspace Backup")

                CurioFormCard {
                    CurioFormControlRow("Back Up Workspace", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Back Up…") {
                            backupSecretInput = ""
                            showBackupFormatPrompt = true
                        }
                        .curioPillButton()
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Restore from Backup", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Restore…") {
                            onClose?()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                                store.requestWorkspaceImportDialog = true
                            }
                        }
                        .curioPillButton()
                    }
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll { settingsHeaderBar }
    }

    // MARK: - 1B. Privacy & Security Subpage (Zero-Trust Apple System Settings Layout)

    var securityAndPrivacySubpage: some View {
        let _ = store.privacyRefreshRevision
        let policy = CurioPrivacyPolicy.shared

        return ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                // Card 1: Top Master Switch Card (Apple Wi-Fi / Lockdown Style)
                CurioFormCard {
                    CurioFormToggleRow(
                        "Offline Mode",
                        isOn: Binding(
                            get: { policy.isOfflineModeEnabled },
                            set: { newVal in
                                policy.isOfflineModeEnabled = newVal
                                store.privacyRefreshRevision &+= 1
                            }
                        ),
                        iconName: "wifi.slash",
                        iconColor: Color(hex: "#007AFF"),
                        subtitle: "Blocks all outbound internet & DNS connections"
                    )

                    CurioFormDivider()

                    CurioFormControlRow("Catalog Providers & Log", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Activity…") {
                            showNetworkActivitySheet = true
                        }
                        .curioPillButton()
                    }
                }

                // Card 2: Zero-Knowledge Encryption & Linked Devices
                CurioSectionHeader("Encryption & Sync")

                CurioFormCard {
                    CurioFormControlRow("Decryption Key & Passphrase", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Manage…") {
                            showDecryptionKeySheet = true
                        }
                        .curioPillButton()
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Linked Devices & QR Sync", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Manage…") {
                            showLinkedDevicesSheet = true
                        }
                        .curioPillButton()
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Auto-Lock", trailingInset: CurioFormMetrics.switchTrailingPadding) {
                        Picker(
                            "",
                            selection: Binding(
                                get: { policy.autoLockTimeoutSeconds },
                                set: { newVal in
                                    policy.autoLockTimeoutSeconds = newVal
                                    store.privacyRefreshRevision &+= 1
                                }
                            )
                        ) {
                            Text("Immediately").tag(1)
                            Text("After 1 Minute").tag(60)
                            Text("After 5 Minutes").tag(300)
                            Text("After 15 Minutes").tag(900)
                            Text("On Quit Only").tag(0)
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Protected Sessions", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Lock") {
                            store.lockAllProtectedCollections()
                            store.alertBannerMessage = "Locked all protected collections."
                        }
                        .curioPillButton()
                    }
                }

                // Card 3: Protected Collections (AES-256-GCM Record & Media Encryption at Rest)
                CurioSectionHeader("Protected Collections")

                CurioFormCard {
                    ForEach(Array(store.collections.enumerated()), id: \.element.id) { idx, col in
                        CurioFormToggleRow(
                            col.name,
                            isOn: Binding(
                                get: { col.isLocked },
                                set: { val in
                                    var copy = col
                                    copy.isLocked = val
                                    store.updateCollection(copy)
                                }
                            ),
                            iconName: col.iconName,
                            iconColor: Color(hex: col.accentHex)
                        )
                        if idx < store.collections.count - 1 {
                            CurioFormDivider(leadingInset: 46)
                        }
                    }
                }

                // Card 4: Forensic Data Hygiene & Local Surface Controls
                CurioSectionHeader("Data Hygiene & Access")

                CurioFormCard {
                    CurioFormToggleRow(
                        "Strip Photo GPS & Metadata",
                        isOn: Binding(
                            get: { policy.stripImageMetadataOnImport },
                            set: { newVal in
                                policy.stripImageMetadataOnImport = newVal
                                store.privacyRefreshRevision &+= 1
                            }
                        )
                    )

                    CurioFormDivider()

                    CurioFormToggleRow(
                        "Blur Protected Views in Background",
                        isOn: Binding(
                            get: { policy.blurWhenInactive },
                            set: { newVal in
                                policy.blurWhenInactive = newVal
                                store.privacyRefreshRevision &+= 1
                            }
                        )
                    )

                    CurioFormDivider()

                    CurioFormToggleRow(
                        "Block Screen Capture",
                        isOn: Binding(
                            get: { policy.blockScreenCapture },
                            set: { newVal in
                                policy.blockScreenCapture = newVal
                                store.applyWindowScreenCaptureProtection()
                            }
                        )
                    )

                    CurioFormDivider()

                    CurioFormToggleRow(
                        "Allow Apple Shortcuts & Siri",
                        isOn: Binding(
                            get: { policy.allowAppleShortcutsAccess },
                            set: { newVal in
                                policy.allowAppleShortcutsAccess = newVal
                                store.privacyRefreshRevision &+= 1
                            }
                        )
                    )

                    CurioFormDivider()

                    CurioFormToggleRow(
                        "Allow curio:// External Links",
                        isOn: Binding(
                            get: { policy.allowExternalURLScheme },
                            set: { newVal in
                                policy.allowExternalURLScheme = newVal
                                store.privacyRefreshRevision &+= 1
                            }
                        )
                    )

                    if policy.allowExternalURLScheme {
                        CurioFormDivider()

                        CurioFormControlRow("URL Automation Token", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            HStack(spacing: 6) {
                                Button("Copy Token") {
                                    let token = store.cipher.ensureURLAutomationToken()
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(token, forType: .string)
                                    store.alertBannerMessage = "Copied Keychain curio:// URL automation token."
                                }
                                .curioPillButton(compact: true)

                                Button("Rotate") {
                                    let token = store.cipher.rotateURLAutomationToken()
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(token, forType: .string)
                                    store.alertBannerMessage = "Rotated and copied new curio:// URL automation token."
                                }
                                .curioPillButton(compact: true)
                            }
                        }
                    }

                    CurioFormDivider()

                    CurioFormToggleRow(
                        "Exclude from System Backups",
                        isOn: Binding(
                            get: { policy.excludeFromSystemBackups },
                            set: { newVal in
                                policy.excludeFromSystemBackups = newVal
                                store.applyBackupExclusionPolicy()
                            }
                        )
                    )

                    CurioFormDivider()

                    CurioFormControlRow("Wipe Deleted Free Space", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Compact") {
                            do {
                                try store.database.compactAndWipeFreeSpace()
                                store.alertBannerMessage = "Compacted SQLite database and wiped free pages."
                            } catch {
                                store.alertBannerMessage = error.localizedDescription
                            }
                        }
                        .curioPillButton()
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Security & Privacy Audit", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Verify…") {
                            showSecurityAuditSheet = true
                        }
                        .curioPillButton()
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Local Diagnostics", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Button("Inspect…") {
                            showDiagnosticsSheet = true
                        }
                        .curioPillButton()
                    }
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll { settingsHeaderBar }
    }

    var backupFormatPromptSheet: some View {
        let trimmedSecret = backupSecretInput.trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Back Up Workspace")
                    .font(.system(size: 15, weight: .semibold))
                Text("Save a portable copy of all collections, schemas, and records.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
            }

            CurioFormCard {
                CurioFormControlRow(
                    "Format",
                    helpTitle: "Backup Formats",
                    helpMessage: "Encrypted Archive (.curioarchive) uses AES-256-GCM with 600,000-round PBKDF2-HMAC-SHA256 — keep your passphrase or 28-character Decryption Key safe. JSON creates an unencrypted portable file.",
                    trailingInset: CurioFormMetrics.switchTrailingPadding
                ) {
                    Picker("", selection: $backupUseEncryption) {
                        Text("Encrypted Archive").tag(true)
                        Text("JSON").tag(false)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }

                if backupUseEncryption {
                    CurioFormDivider()

                    HStack(spacing: 10) {
                        SecureField(
                            "",
                            text: $backupSecretInput,
                            prompt: Text("Passphrase or 28-character Decryption Key…")
                                .foregroundStyle(.secondary.opacity(0.6))
                        )
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))

                        if !store.vaultKeyManager.isRAMOnlyPassphraseMode {
                            Button("Use Key") {
                                Task {
                                    if let ok = try? await BiometricGate.authenticate(reason: "Use your Curio Decryption Key for encrypted backup"),
                                       ok,
                                       let rk = try? store.vaultKeyManager.ensureProvisionedAndReadRecoveryKey() {
                                        backupSecretInput = rk
                                    }
                                }
                            }
                            .curioPillButton(compact: true)
                        }
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .frame(minHeight: CurioFormMetrics.rowMinHeight)
                }
            }

            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") {
                    backupSecretInput = ""
                    showBackupFormatPrompt = false
                }
                .curioPillButton()
                .keyboardShortcut(.cancelAction)

                Button("Save…") {
                    let encrypt = backupUseEncryption
                    let secret = trimmedSecret
                    backupSecretInput = ""
                    showBackupFormatPrompt = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                        if encrypt {
                            exportEncryptedWorkspaceBackupArchive(secret: secret)
                        } else {
                            exportWorkspaceBackupArchive()
                        }
                    }
                }
                .curioPillButton(prominent: true)
                .keyboardShortcut(.defaultAction)
                .disabled(backupUseEncryption && trimmedSecret.count < 6)
            }
            .padding(.top, 2)
        }
        .padding(18)
        .frame(width: 400)
    }

    var exportFormatPromptSheet: some View {
        let activeCol = store.activeSpreadsheetCollection

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Export Collection")
                    .font(.system(size: 15, weight: .semibold))
                if let col = activeCol {
                    Text(col.name)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
            }

            CurioFormCard {
                CurioFormControlRow(
                    "Format",
                    helpTitle: "Export Formats",
                    helpMessage: exportFormatSubtitle(selectedExportFormat),
                    trailingInset: CurioFormMetrics.switchTrailingPadding
                ) {
                    Picker("", selection: $selectedExportFormat) {
                        Text("CSV").tag(SpreadsheetExportFormat.csvExcelBOM)
                        Text("TSV").tag(SpreadsheetExportFormat.tsv)
                        Text("Markdown").tag(SpreadsheetExportFormat.markdownTable)
                        Text("JSON").tag(SpreadsheetExportFormat.jsonRecords)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
            }

            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") {
                    showExportFormatPrompt = false
                }
                .curioPillButton()
                .keyboardShortcut(.cancelAction)

                Button("Export…") {
                    let chosenFormat = selectedExportFormat
                    let colID = activeCol?.id
                    showExportFormatPrompt = false
                    if let colID {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                            saveExportedCollection(colID, format: chosenFormat)
                        }
                    }
                }
                .curioPillButton(prominent: true)
                .keyboardShortcut(.defaultAction)
                .disabled(activeCol == nil)
            }
            .padding(.top, 2)
        }
        .padding(18)
        .frame(width: 356)
    }

    func exportFormatSubtitle(_ format: SpreadsheetExportFormat) -> String {
        switch format {
        case .csvUTF8, .csvExcelBOM:
            return "UTF-8 CSV formatted for Apple Numbers and Microsoft Excel."
        case .tsv:
            return "Tab-separated rows ideal for Google Sheets and text pipelines."
        case .markdownTable:
            return "Formatted Markdown table ready for Obsidian, Notion, or documentation."
        case .jsonRecords:
            return "Structured JSON records including evaluated Formula and Rollup values."
        }
    }

    func saveExportedCollection(_ collectionID: UUID, format: SpreadsheetExportFormat) {
        guard let payload = store.exportCollectionTable(
            collectionID: collectionID,
            format: format,
            useVisibleFilter: true
        ) else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = payload.filename
        switch format {
        case .csvUTF8, .csvExcelBOM:
            panel.allowedContentTypes = [.commaSeparatedText]
        case .tsv:
            panel.allowedContentTypes = [.tabSeparatedText, .plainText]
        case .markdownTable:
            panel.allowedContentTypes = [.plainText]
        case .jsonRecords:
            panel.allowedContentTypes = [.json]
        }
        if panel.runModal() == .OK, let dest = panel.url {
            do {
                try Data(payload.content.utf8).write(to: dest, options: .atomic)
                store.showUndoDeleteBanner = false
                store.alertBannerMessage = "Exported \(payload.filename)."
            } catch {
                store.showUndoDeleteBanner = false
                store.alertBannerMessage = error.localizedDescription
            }
        }
    }

    func exportWorkspaceBackupArchive() {
        Task { @MainActor in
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

    func exportEncryptedWorkspaceBackupArchive(secret: String) {
        Task { @MainActor in
            let requiresBiometricGate = store.collections.contains(where: \.isLocked)
                || store.fieldsByCollection.values.contains(where: { fields in
                    fields.contains(where: { $0.kind == .secret || ($0.kind == .group && $0.configuration.groupItemKind == .secret) })
                })
            if requiresBiometricGate {
                let authed = (try? await BiometricGate.authenticate(reason: "Authenticate to export protected collections and secrets")) ?? false
                guard authed else {
                    store.alertBannerMessage = CurioSecurityError.authenticationCancelled.localizedDescription
                    return
                }
            }
            do {
                let data = try store.exportEncryptedWorkspaceArchiveData(secret: secret)
                let panel = NSSavePanel()
                panel.nameFieldStringValue = "Curio-Workspace-Backup.curioarchive"
                if let archiveType = UTType("com.curiodb.archive") {
                    panel.allowedContentTypes = [archiveType, .data]
                } else {
                    panel.allowedContentTypes = [.data]
                }
                panel.allowsOtherFileTypes = true
                if panel.runModal() == .OK, let dest = panel.url {
                    try data.write(to: dest, options: .atomic)
                    store.alertBannerMessage = "Saved encrypted .curioarchive backup."
                }
            } catch {
                store.alertBannerMessage = error.localizedDescription
            }
        }
    }

}

// MARK: - macOS Offline Catalog Packs & HTTPS Manifest Sync Manager

struct MacCatalogPacksManagerSection: View {
    @Bindable var store: WorkspaceStore
    @State private var refreshNonce: Int = 0
    @State private var manifestURLInput: String = LocalCatalogIndex.defaultOfficialManifestURLString
    @State private var fetchedManifest: CurioCatalogManifest?
    @State private var fetchedManifestURL: URL?
    @State private var isFetchingManifest: Bool = false
    @State private var installingPackID: String?
    @State private var pendingRemovalPack: CurioCatalogPackMetadata?

    var body: some View {
        let _ = store.coreStore.dataRevision
        let _ = refreshNonce
        let index = store.coreStore.localCatalogIndex
        let totalItems = index.totalIndexedItems()
        let categoryCounts = index.categoryItemCounts()
        let packs = index.installedPacks()

        VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
            CurioSectionHeader("Offline Catalog Packs (Local FTS5)")

            CurioFormCard {
                CurioFormControlRow("Indexed Local Items", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                    HStack(spacing: 6) {
                        Text("\(totalItems.formatted())")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                        Text("Offline · < 2 ms")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                    }
                }

                if !categoryCounts.isEmpty {
                    CurioFormDivider()
                    CurioWrappingFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(CatalogCategory.allCases.filter { $0 != .customREST }, id: \.id) { cat in
                            let count = categoryCounts[cat] ?? 0
                            if count > 0 {
                                HStack(spacing: 4) {
                                    Image(systemName: cat.symbolName)
                                        .font(.system(size: 10, weight: .semibold))
                                    Text("\(cat.shortName): \(count.formatted())")
                                        .font(.system(size: 11, weight: .medium))
                                }
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(Color.primary.opacity(0.05), in: Capsule())
                            }
                        }
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 9)
                }

                CurioFormDivider()

                CurioFormControlRow("Local Pack File (.json / .gz)", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                    Button("Import Pack…") {
                        promptAndImportLocalPackFile()
                    }
                    .curioPillButton(prominent: true)
                    .help("Import a .curiocatalog.json or .curiocatalog.json.gz domain pack offline")
                }
            }

            if !packs.isEmpty {
                CurioSectionHeader("Installed Packs")

                CurioFormCard {
                    ForEach(Array(packs.enumerated()), id: \.element.packID) { idx, pack in
                        if idx > 0 {
                            CurioFormDivider()
                        }
                        HStack(alignment: .center, spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(pack.packName)
                                    .font(.system(size: 13, weight: .medium))
                                    .lineLimit(1)
                                Text(packSubtitle(for: pack))
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            if pack.packID == LocalCatalogIndex.bundledCorePackID {
                                Text("Built-In")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.primary.opacity(0.06), in: Capsule())
                            } else {
                                Button(pack.packID == LocalCatalogIndex.onlineCachePackID ? "Clear" : "Remove") {
                                    pendingRemovalPack = pack
                                }
                                .curioPillButton()
                                .controlSize(.small)
                            }
                        }
                        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                        .padding(.vertical, 9)
                    }
                }
            }

            CurioSectionHeader("Sync from HTTPS Manifest")

            CurioFormCard {
                HStack(spacing: 8) {
                    TextField(
                        "",
                        text: $manifestURLInput,
                        prompt: Text("https://…/packs/v1/manifest.json")
                            .foregroundStyle(.secondary.opacity(0.55))
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .onSubmit { fetchRemoteManifest() }

                    if isFetchingManifest {
                        ProgressView().controlSize(.small)
                    } else {
                        Button("Fetch") {
                            fetchRemoteManifest()
                        }
                        .curioPillButton()
                        .disabled(manifestURLInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                .padding(.vertical, 9)

                if let manifest = fetchedManifest, let baseURL = fetchedManifestURL {
                    ForEach(manifest.packs.filter { $0.packID != LocalCatalogIndex.bundledCorePackID }) { descriptor in
                        CurioFormDivider()
                        let installedMatch = packs.first { $0.packID == descriptor.packID }
                        let isUpToDate = installedMatch?.sha256.lowercased() == descriptor.sha256.lowercased()
                        HStack(alignment: .center, spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(descriptor.packName)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .lineLimit(1)
                                Text("\(descriptor.itemCount.formatted()) items · \(ByteCountFormatter.string(fromByteCount: Int64(descriptor.byteCount), countStyle: .file))")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                if let desc = descriptor.description, !desc.isEmpty {
                                    Text(desc)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(2)
                                }
                            }
                            Spacer(minLength: 8)
                            if installingPackID == descriptor.packID {
                                ProgressView().controlSize(.small)
                            } else if isUpToDate {
                                Label("Installed", systemImage: "checkmark.circle.fill")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.green)
                            } else {
                                Button(installedMatch == nil ? "Install" : "Update") {
                                    installDescriptor(descriptor, relativeTo: baseURL)
                                }
                                .curioPillButton(prominent: true)
                                .controlSize(.small)
                                .disabled(installingPackID != nil)
                            }
                        }
                        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                        .padding(.vertical, 9)
                    }
                }
            }
        }
        .confirmationDialog(
            pendingRemovalPack?.packID == LocalCatalogIndex.onlineCachePackID
                ? "Clear Cached Online Lookups?"
                : "Remove Catalog Pack?",
            isPresented: Binding(
                get: { pendingRemovalPack != nil },
                set: { if !$0 { pendingRemovalPack = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let target = pendingRemovalPack {
                Button(
                    target.packID == LocalCatalogIndex.onlineCachePackID ? "Clear Cache" : "Remove \(target.packName)",
                    role: .destructive
                ) {
                    removeInstalledPack(target)
                    pendingRemovalPack = nil
                }
            }
            Button("Cancel", role: .cancel) {
                pendingRemovalPack = nil
            }
        } message: {
            if let target = pendingRemovalPack {
                Text("Removes \(target.itemCount.formatted()) indexed catalog entries from the local FTS5 cache. Your saved collection documents are unaffected.")
            }
        }
    }

    private func packSubtitle(for pack: CurioCatalogPackMetadata) -> String {
        if pack.packID == LocalCatalogIndex.onlineCachePackID {
            return "\(pack.itemCount.formatted()) cached items · \(pack.sourcePipeline)"
        }
        let shortSHA = String(pack.sha256.prefix(10))
        return "\(pack.itemCount.formatted()) items · SHA-256 ✓ \(shortSHA)…"
    }

    private func promptAndImportLocalPackFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.json, .gzip, .data]
        panel.allowsOtherFileTypes = true
        panel.prompt = "Import Pack"
        panel.message = "Select one or more Curio Catalog Pack files (.curiocatalog.json or .curiocatalog.json.gz)"

        if panel.runModal() == .OK, !panel.urls.isEmpty {
            var importedTotal = 0
            var packNames: [String] = []
            for url in panel.urls {
                do {
                    let meta = try store.coreStore.importCatalogPackFile(from: url)
                    importedTotal += meta.itemCount
                    packNames.append(meta.packName)
                } catch {
                    store.showUndoDeleteBanner = false
                    store.alertBannerMessage = error.localizedDescription
                    return
                }
            }
            refreshNonce &+= 1
            store.showUndoDeleteBanner = false
            if packNames.count == 1, let first = packNames.first {
                store.alertBannerMessage = "Installed \(first) (\(importedTotal.formatted()) items)."
            } else {
                store.alertBannerMessage = "Installed \(packNames.count) catalog packs (\(importedTotal.formatted()) items)."
            }
        }
    }

    private func removeInstalledPack(_ pack: CurioCatalogPackMetadata) {
        do {
            let removed = try store.coreStore.removeCatalogPack(packID: pack.packID)
            refreshNonce &+= 1
            store.showUndoDeleteBanner = false
            store.alertBannerMessage = "Removed \(removed.formatted()) items from local catalog index."
        } catch {
            store.showUndoDeleteBanner = false
            store.alertBannerMessage = error.localizedDescription
        }
    }

    private func fetchRemoteManifest() {
        let trimmed = manifestURLInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            store.showUndoDeleteBanner = false
            store.alertBannerMessage = "Offline Mode is enabled. Use Import Pack… for local files, or turn off Offline Mode in Privacy & Security to sync over HTTPS."
            return
        }
        isFetchingManifest = true
        Task { @MainActor in
            defer { isFetchingManifest = false }
            do {
                let (manifest, url) = try await store.coreStore.fetchRemoteCatalogManifest(from: trimmed)
                fetchedManifest = manifest
                fetchedManifestURL = url
            } catch {
                store.showUndoDeleteBanner = false
                store.alertBannerMessage = error.localizedDescription
            }
        }
    }

    private func installDescriptor(_ descriptor: CurioCatalogManifestPackDescriptor, relativeTo baseURL: URL) {
        installingPackID = descriptor.packID
        Task { @MainActor in
            defer { installingPackID = nil }
            do {
                let meta = try await store.coreStore.installRemoteCatalogPack(descriptor, relativeTo: baseURL)
                refreshNonce &+= 1
                store.showUndoDeleteBanner = false
                store.alertBannerMessage = "Verified SHA-256 and installed \(meta.packName) (\(meta.itemCount.formatted()) items)."
            } catch {
                store.showUndoDeleteBanner = false
                store.alertBannerMessage = error.localizedDescription
            }
        }
    }
}
