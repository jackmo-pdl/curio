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
            .curioFlexibleSheetFrame(idealWidth: 476, idealHeight: 590)
    }
}

struct CurioSettingsContent: View {
    @Bindable var store: WorkspaceStore
    var onClose: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.colorScheme) var colorScheme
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

    enum CatalogPacksParent: Hashable {
        case catalogKeys
        case security
    }

    enum Subpage: Hashable {
        case spreadsheetsAndExport
        case shortcuts
        case shortcutsActivity
        case catalogKeys
        case catalogPacks(from: CatalogPacksParent)
        case catalogCategories(from: CatalogPacksParent)
        case catalogPackDetail(pack: CurioCatalogPackMetadata, from: CatalogPacksParent)
        case security
        case storage
        case quickGuide
        case help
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
                return "Organize gear, warranties, books, subscriptions, research, or media into structured collections — describe any collection in plain English for 100% on-device AI field design, pick a template, or nest sub-collections cleanly."
            case .fieldsAndFormulas:
                return "Customize every collection with 27 specialized field types — including File / PDF attachments (searchable offline via Vision OCR), repeating Group fields, Conditional Visibility, Natural-Language Formulas, and Rollups."
            case .documentsAndLinks:
                return "Capture rich records with on-device Receipt/PDF field extraction, built-in Markdown & Checklist Page Notes, live [[card:...]] / [[view:...]] embeds, and two-way relational links."
            case .summaryExplorerCharts:
                return "Aggregate live totals in the Summary bar, switch between List, Gallery, Map, Table, Board, Calendar, Dashboard, and Swift Charts, or map physical storage bins and Avery QR box labels."
            case .spreadsheetsImportExport:
                return "Sync automatically across your Apple Account end-to-end encrypted via iCloud, round-trip tables with Numbers/Excel/Sheets, import Notion ZIPs, or export encrypted .curioarchive backups."
            case .shortcutsAndDataBridge:
                return "Automate Curio with 53 native Apple Shortcuts actions, 35 starter workflows, curio:// deep-link URLs, and an opt-in Local MCP Server (127.0.0.1) for Claude Desktop and Cursor."
            }
        }

        var steps: [(heading: String, detail: String)] {
            switch self {
            case .collections:
                return [
                    ("Create or Describe with On-Device AI", "Click + at the top of the sidebar (⇧⌘N). Describe what you want to track in plain English to auto-design fields 100% on-device, pick from 13 templates, or start blank."),
                    ("Nest Sub-collections", "When creating or editing a collection (⋯ → Edit → Edit Collection…), set Location to any parent collection to organize hierarchical trees."),
                    ("Customize Icon, Color & Protection", "Choose an SF Symbol badge, accent color, Online Catalog Auto-Fill domain, or lock sensitive vaults behind Touch ID & AES-256-GCM."),
                    ("Pin Key Records", "Pin important items or notes so they stay one click away inside the unified Pinned hub (⇧⌘P) at the top of your sidebar.")
                ]
            case .fieldsAndFormulas:
                return [
                    ("Open the Schema Designer", "Open any collection or item and press ⇧⌘F (or choose ⋯ → Fields) to add, edit, or reorder 27 field types."),
                    ("Attach Searchable PDFs & Date Alerts", "Add a File / PDF field for receipts, manuals, and contracts (indexed offline via Vision OCR), or enable local Expiry Reminders on any Date field."),
                    ("Draft Formulas in Plain English", "Inside any Formula field, describe a calculation (e.g. 'price with 8.25% tax' or 'days until warranty expires') or click {Field} tokens across 62 built-in functions."),
                    ("Aggregate with Rollups", "Add a Rollup field pointing to a Document Reference or Inverse Relationship field to calculate Count, Sum, Average, Min, or Max across linked records.")
                ]
            case .documentsAndLinks:
                return [
                    ("Add Items & Scan Receipts", "Press ⌘N to add an item and choose any receipt image or PDF to auto-fill prices, dates, titles, and serials on-device — or scan ISBN/UPC barcodes (⌥⌘B)."),
                    ("Built-In Page Notes & [[Embeds]]", "Every item includes a rich Markdown & Checklist (- [ ]) Page Notes canvas below its fields. In Notebooks, type [[ to link items or embed live [[card:...]] and [[view:...]] blocks."),
                    ("Two-Way Relational Links", "Add a Document Reference or Documents field targeting another collection with automatic reciprocal backlinks."),
                    ("Offline-Readable Safari Web Clips", "Share any web page from Safari into Curio to archive a clean, offline-readable Web Clip or promote it into a structured item.")
                ]
            case .summaryExplorerCharts:
                return [
                    ("Pin Live Totals to the Ribbon", "Click ⋯ → Summary to display live Sum, Average, Median, Min, Max, or Percent True metrics that recalculate immediately."),
                    ("Switch Across 7 Instant Views", "Switch between List (⇧⌘1), Gallery (⇧⌘G), Table (⇧⌘2), Board (⇧⌘3), Charts (⇧⌘4), Calendar (⇧⌘5), Map, and Dashboard without duplicating data."),
                    ("Storage Bins, Lending & QR Box Labels", "Press ⌥⌘L to open Storage, Lending & QR Box Labels — nest Room → Shelf → Box → Item, track loaned gear with due dates, and print Avery 5160 / 5163 / 22806 QR sticker sheets.")
                ]
            case .spreadsheetsImportExport:
                return [
                    ("Zero-QR Same-Apple-ID Encrypted Sync", "Devices signed into your Apple Account sync automatically end-to-end encrypted via iCloud, with optional QR pairing for Local Wi-Fi or separate accounts."),
                    ("Copy & Idempotent Paste (⌥⌘V)", "Press ⇧⌘C to copy a table for Numbers/Excel/Sheets, then press ⌥⌘V to upsert edited rows by Short ID or Title without duplicates."),
                    ("Import CSV, TSV & Notion ZIPs", "Import CSV/TSV files, Markdown tables, or Notion workspace export ZIPs with automatic type inference."),
                    ("Lossless & Encrypted Backups", "Export CSV, TSV, Markdown, lossless JSON, or AES-256-GCM encrypted .curioarchive workspace backups anytime.")
                ]
            case .shortcutsAndDataBridge:
                return [
                    ("53 Native Apple Shortcuts Actions", "Open Apple Shortcuts and search for 'Curio' to chain Create, Update, Search, Barcode Lookup, Calculate Summary, and Sync Spreadsheet."),
                    ("35 Ready-to-Add Starter Workflows", "Open Settings → Siri & Apple Shortcuts and click + Add beside any of Curio's 35 starter shortcuts."),
                    ("Opt-In Local MCP Server (127.0.0.1)", "Enable Local MCP Server in Settings → Siri & Apple Shortcuts to connect Claude Desktop or Cursor locally with Keychain Bearer authentication while keeping locked vaults and Secret fields protected.")
                ]
            }
        }

        var codeOrShortcutExample: String {
            switch self {
            case .collections:
                return "⇧⌘N  New / AI Collection    ⌘,  Settings\n⇧⌘P  Pinned Hub             ⌘[  Navigate Back"
            case .fieldsAndFormulas:
                return "ifelse({Duration} == \"Year\", {Amount} / 12, {Amount})\nround({Price} * 1.0825, 2)   |   ⇧⌘F  Manage Fields"
            case .documentsAndLinks:
                return "⌘N  New Item   ⌘E  Edit Item   ⌥⌘B  Barcode Studio\n[[Item Title]]   [[card:Item Title]]   [[view:Collection/View]]"
            case .summaryExplorerCharts:
                return "⇧⌘1 List  ⇧⌘G Gallery  ⇧⌘2 Table  ⇧⌘3 Board  ⇧⌘4 Charts  ⇧⌘5 Calendar\n⌥⌘L Storage, Lending & Avery QR Box Labels"
            case .spreadsheetsImportExport:
                return "⇧⌘C  Copy Active Table (TSV)\n⌥⌘V  Paste & Upsert Rows by Short ID / Title"
            case .shortcutsAndDataBridge:
                return "curio://add?collection=Subscriptions&title=Linear&Amount=10\nhttp://127.0.0.1:49152/mcp  (Opt-in Local macOS MCP)"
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
        .sheet(
            isPresented: Binding(
                get: { store.pendingFirstTimeDecryptionKey != nil },
                set: { if !$0 { store.pendingFirstTimeDecryptionKey = nil } }
            )
        ) {
            if let key = store.pendingFirstTimeDecryptionKey {
                MacFirstTimeDecryptionKeySheet(store: store, decryptionKey: key)
            }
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
        case "catalogPacks":
            subpage = .catalogPacks(from: .catalogKeys)
        case "catalogKeys":
            loadCatalogKeyDrafts()
            subpage = .catalogKeys
        case "quickGuide":
            subpage = .quickGuide
        case "help":
            subpage = .help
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
            } else if case .catalogPackDetail(_, let origin) = subpage {
                Button {
                    isNavigatingForward = false
                    CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                        subpage = .catalogPacks(from: origin)
                    }
                } label: {
                    CurioMacToolbarIcon("chevron.backward")
                        .frame(width: 24, height: 24)
                }
                .curioGlassButton(shape: .circle)
                .help("Back to Offline Catalog Packs")
                .accessibilityLabel("Back to Offline Catalog Packs")
            } else if case .catalogCategories(let origin) = subpage {
                Button {
                    isNavigatingForward = false
                    CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                        subpage = .catalogPacks(from: origin)
                    }
                } label: {
                    CurioMacToolbarIcon("chevron.backward")
                        .frame(width: 24, height: 24)
                }
                .curioGlassButton(shape: .circle)
                .help("Back to Offline Catalog Packs")
                .accessibilityLabel("Back to Offline Catalog Packs")
            } else if case .catalogPacks(let origin) = subpage {
                Button {
                    isNavigatingForward = false
                    CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                        subpage = (origin == .security) ? .security : .catalogKeys
                    }
                } label: {
                    CurioMacToolbarIcon("chevron.backward")
                        .frame(width: 24, height: 24)
                }
                .curioGlassButton(shape: .circle)
                .help(origin == .security ? "Back to Privacy & Security" : "Back to Catalog Packs & API Keys")
                .accessibilityLabel(origin == .security ? "Back to Privacy & Security" : "Back to Catalog Packs & API Keys")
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
                .font(CurioTypography.sheetTitle)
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
        .padding(.horizontal, CurioSpacing.lg)
        .frame(height: onClose == nil ? CurioTopBarMetrics.height : CurioSpacing.sheetHeaderHeight)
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
        case .catalogPacks: return "Offline Catalog Packs"
        case .catalogCategories: return "Included Categories"
        case .catalogPackDetail(let pack, _): return pack.cleanDisplayName
        case .security: return "Privacy & Security"
        case .storage: return "Storage"
        case .quickGuide: return "Quick Guide"
        case .help: return "Help"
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
                title: "Catalog Packs & API Keys",
                summary: "Offline Catalog Packs work right on your Mac with zero internet connection, while Music, Books, Apps, and Logos also work automatically when Online Mode is active.",
                steps: [
                    ("Offline Catalog Packs", "Open Offline Catalog Packs to inspect installed reference packs, import .json or .gz pack files offline, or download extra packs."),
                    ("Optional API Keys", "Add personal keys below only if you want extended TMDB film posters, Discogs vinyl pressings, Google Books editions, or Brave image search."),
                    ("Stored in Keychain Only", "Keys stay exclusively in your local macOS Keychain on this Mac. Leave a field blank and click Save to remove it.")
                ],
                example: nil
            )
        case .catalogPacks:
            return (
                title: "Offline Catalog Packs",
                summary: "Catalog packs store pre-cleaned reference items directly on your Mac so you can search and auto-fill movies, books, games, music, and artworks without connecting to the internet.",
                steps: [
                    ("100% On-Device Search", "Lookups happen locally on your Mac with zero network requests — even while Offline Mode is turned on."),
                    ("Offline File Import", "Use Import… to add .curiocatalog.json or .curiocatalog.json.gz pack files from Finder or AirDrop anytime."),
                    ("Verified Online Downloads", "Turn off Offline Mode temporarily in Privacy & Security if you want to check an online pack directory URL; every download is verified before installation.")
                ],
                example: nil
            )
        case .catalogCategories:
            return (
                title: "Included Categories",
                summary: "Counts reflect all offline items currently available across your built-in pack, imported packs, and saved online lookups.",
                steps: [],
                example: nil
            )
        case .catalogPackDetail(let pack, _):
            return (
                title: pack.cleanDisplayName,
                summary: pack.friendlyExplanation,
                steps: [
                    ("Integrity Verification", "Every catalog pack is verified with a cryptographic SHA-256 checksum before its items are added to your local catalog."),
                    ("Safe Removal", "Removing an imported pack or clearing saved lookups never deletes or alters any documents you have already saved in your collections.")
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
        case .help:
            return (
                title: "Help & Support",
                summary: "Replay the interactive Curio tutorial, open step-by-step guides and technical documentation, browse common FAQs, or contact support by email.",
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
                        hex: CurioSemanticAccentHex.settingsClassicBlue,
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
                        hex: CurioSemanticAccentHex.settingsClassicBlue,
                        title: "Siri & Apple Shortcuts"
                    ) {
                        isNavigatingForward = true
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) { subpage = .shortcuts }
                    }
                    Divider().padding(.leading, 54)
                    settingsRow(
                        icon: "sparkles",
                        hex: CurioSemanticAccentHex.settingsClassicBlue,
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
                        icon: "list.bullet.clipboard",
                        hex: CurioSemanticAccentHex.settingsClassicBlue,
                        title: "Lists"
                    ) {
                        onClose?()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                            store.showListsManagerSheet = true
                        }
                    }
                    Divider().padding(.leading, 54)
                    settingsRow(
                        icon: "barcode.viewfinder",
                        hex: CurioSemanticAccentHex.settingsClassicBlue,
                        title: "Barcode Studio"
                    ) {
                        onClose?()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                            store.openBarcodeStudio(tab: .scan)
                        }
                    }
                    Divider().padding(.leading, 54)
                    settingsRow(
                        icon: CurioPrivacyPolicy.shared.isOfflineModeEnabled ? "lock.shield.fill" : "wifi",
                        hex: CurioSemanticAccentHex.settingsClassicBlue,
                        title: "Privacy & Security",
                        value: CurioPrivacyPolicy.shared.isOfflineModeEnabled ? "Offline" : nil
                    ) {
                        isNavigatingForward = true
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) { subpage = .security }
                    }
                    Divider().padding(.leading, 54)
                    settingsRow(
                        icon: "externaldrive.fill",
                        hex: CurioSemanticAccentHex.settingsClassicBlue,
                        title: "Storage",
                        value: dbBytes > 0 ? ByteCountFormatter.string(fromByteCount: dbBytes, countStyle: .file) : nil
                    ) {
                        isNavigatingForward = true
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) { subpage = .storage }
                    }
                    Divider().padding(.leading, 54)
                    settingsRow(
                        icon: "crown.fill",
                        hex: CurioSemanticAccentHex.settingsClassicBlue,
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
                VStack(alignment: .leading, spacing: 6) {
                    CurioSectionHeader("Help")

                    VStack(spacing: 0) {
                        settingsRow(
                            icon: "sparkles",
                            hex: CurioSemanticAccentHex.settingsClassicBlue,
                            title: "Open Getting Started"
                        ) {
                            launchGettingStartedFromSettings()
                        }
                        Divider().padding(.leading, 54)
                        settingsRow(
                            icon: "book.fill",
                            hex: CurioSemanticAccentHex.settingsClassicBlue,
                            title: "Quick Guide"
                        ) {
                            selectedGuideTopic = nil
                            isNavigatingForward = true
                            CurioMotion.performStateChange(reduceMotion: reduceMotion) { subpage = .quickGuide }
                        }
                        Divider().padding(.leading, 54)
                        settingsRow(
                            icon: "questionmark.circle.fill",
                            hex: CurioSemanticAccentHex.settingsClassicBlue,
                            title: "Help & Tips"
                        ) {
                            isNavigatingForward = true
                            CurioMotion.performStateChange(reduceMotion: reduceMotion) { subpage = .help }
                        }
                        Divider().padding(.leading, 54)
                        settingsRow(
                            icon: "book.closed.fill",
                            hex: CurioSemanticAccentHex.settingsClassicBlue,
                            title: "Learn",
                            trailingSymbol: "arrow.up.right"
                        ) {
                            CurioMacHelpActions.openExternalURL(CurioHelpResources.learnURL)
                        }
                        Divider().padding(.leading, 54)
                        settingsRow(
                            icon: "doc.text.fill",
                            hex: CurioSemanticAccentHex.settingsClassicBlue,
                            title: "Documentation",
                            trailingSymbol: "arrow.up.right"
                        ) {
                            CurioMacHelpActions.openExternalURL(CurioHelpResources.documentationURL)
                        }
                        Divider().padding(.leading, 54)
                        settingsRow(
                            icon: "envelope.fill",
                            hex: CurioSemanticAccentHex.settingsClassicBlue,
                            title: "Contact",
                            trailingSymbol: "arrow.up.right"
                        ) {
                            CurioMacHelpActions.openSupportEmail(store: store)
                        }
                        .contextMenu {
                            Button("Copy Email Address") {
                                CurioMacHelpActions.copySupportEmail(store: store)
                            }
                        }
                    }
                    .curioGroupedCard(cornerRadius: 12)
                }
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
        trailingSymbol: String = "chevron.forward",
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                CurioSettingsBadgeIcon(systemName: icon, colorHex: hex)
                Text(title)
                    .font(CurioTypography.rowTitle)
                    .foregroundStyle(.primary)
                Spacer()
                if let value, !value.isEmpty {
                    Text(value)
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Image(systemName: trailingSymbol)
                    .font(trailingSymbol == "play.fill" ? CurioTypography.badge : CurioTypography.sectionHeader)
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
            .font(monospaced ? CurioTypography.codeCaption : CurioTypography.captionMeta)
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
            let totalCatalogItems = store.coreStore.localCatalogIndex.totalIndexedItems()
            ScrollView {
                VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                    CurioSectionHeader(
                        "Offline Catalog",
                        helpTitle: "Offline Catalog Packs",
                        helpMessage: "Offline catalog packs let you search and auto-fill items locally on your Mac without connecting to the internet, even while Offline Mode is enabled."
                    )

                    CurioFormCard {
                        explainedNavigationRow(
                            title: "Offline Catalog Packs",
                            trailingValue: "\(totalCatalogItems.formatted()) items",
                            helpTitle: "Offline Catalog Packs",
                            helpMessage: "Browse installed packs, view categories, import pack files from Finder, or download additional catalog packs."
                        ) {
                            isNavigatingForward = true
                            CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                subpage = .catalogPacks(from: .catalogKeys)
                            }
                        }
                    }

                    CurioSectionHeader(
                        "Optional API Keys",
                        helpTitle: "Optional Specialist Keys",
                        helpMessage: "You do not need any API keys to use Curio. Offline packs, Music, Books, Apps, and Logos work out of the box — add personal keys below only for specialist online sources."
                    )

                    CurioFormCard {
                        catalogSecretRow(
                            providerLabel: "TMDB",
                            placeholder: "API Key or Read Token",
                            helpTitle: "TMDB (Movies & TV)",
                            helpMessage: "Adds high-resolution movie and TV posters, cast credits, and release metadata from The Movie Database when Online Mode is active. Curio uses the TMDB API when configured, but is not endorsed or certified by TMDB.",
                            text: $tmdbKey
                        )

                        CurioFormDivider()

                        catalogSecretRow(
                            providerLabel: "Brandfetch",
                            placeholder: "Client ID or Logo.dev pk_…",
                            helpTitle: "Brandfetch / Logo.dev",
                            helpMessage: "Fetches high-resolution company icons and wordmarks when cataloging subscriptions, apps, or vendors online.",
                            text: $brandfetchKey
                        )

                        CurioFormDivider()

                        catalogSecretRow(
                            providerLabel: "Discogs",
                            placeholder: "Personal Token",
                            helpTitle: "Discogs (Vinyl & Music)",
                            helpMessage: "Unlocks detailed vinyl, CD, and cassette pressing editions, catalog numbers, and tracklists from Discogs.",
                            text: $discogsKey
                        )

                        CurioFormDivider()

                        catalogSecretRow(
                            providerLabel: "Google Books",
                            placeholder: "API Key",
                            helpTitle: "Google Books",
                            helpMessage: "Supplements Open Library book and ISBN searches with extra publisher editions, page counts, and book covers.",
                            text: $googleBooksKey
                        )

                        CurioFormDivider()

                        catalogSecretRow(
                            providerLabel: "Brave Search",
                            placeholder: "Web Image API Key",
                            helpTitle: "Brave Web Image Search",
                            helpMessage: "Lets you search web images directly inside Curio's cover and image picker using your own Brave Search API key.",
                            text: $braveSearchKey
                        )

                        CurioFormDivider()

                        catalogPlainTextRow(
                            providerLabel: "Proxy URL",
                            placeholder: "https://proxy.example.com",
                            helpTitle: "Custom Catalog Proxy URL",
                            helpMessage: "Optional self-hosted HTTPS proxy endpoint for routing online catalog requests through your own server instead of connecting directly to providers.",
                            text: $catalogProxyURL
                        )

                        CurioFormDivider()

                        CurioFormControlRow(
                            "Keychain Credentials",
                            helpTitle: "Local Keychain Storage",
                            helpMessage: "Saves your optional API keys exclusively in the macOS Keychain on this Mac. They are never synced to servers — clear any field and click Save to delete it.",
                            trailingInset: CurioFormMetrics.rowTrailingPadding
                        ) {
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

        case .catalogPacks(let origin):
            ScrollView {
                MacCatalogPacksManagerSection(
                    store: store,
                    onOpenCategories: {
                        isNavigatingForward = true
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            subpage = .catalogCategories(from: origin)
                        }
                    },
                    onSelectPack: { pack in
                        isNavigatingForward = true
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            subpage = .catalogPackDetail(pack: pack, from: origin)
                        }
                    }
                )
                .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
                .padding(.top, 4)
                .padding(.bottom, 22)
            }
            .curioFluidScroll { settingsHeaderBar }

        case .catalogCategories:
            catalogCategoriesSubpage

        case .catalogPackDetail(let pack, let origin):
            MacCatalogPackDetailSubpage(
                store: store,
                pack: pack,
                onPopAfterRemoval: {
                    isNavigatingForward = false
                    CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                        subpage = .catalogPacks(from: origin)
                    }
                }
            )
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

        case .help:
            helpCenterSubpage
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

    func explainedNavigationRow(
        title: String,
        trailingValue: String? = nil,
        helpTitle: String? = nil,
        helpMessage: String? = nil,
        helpSteps: [String] = [],
        action: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .center, spacing: 8) {
            HStack(spacing: 5) {
                Button(action: action) {
                    Text(title)
                        .font(CurioTypography.rowTitle)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)

                if let helpMessage {
                    CurioInfoTooltipButton(
                        title: helpTitle ?? title,
                        message: helpMessage,
                        steps: helpSteps
                    )
                }
            }

            Button(action: action) {
                HStack(spacing: 6) {
                    Spacer(minLength: 8)
                    if let trailingValue, !trailingValue.isEmpty {
                        Text(trailingValue)
                            .font(CurioTypography.rowTitle)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Image(systemName: "chevron.forward")
                        .font(CurioTypography.badge)
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                .contentShape(Rectangle())
            }
            .curioInteractiveRowStyle()
        }
        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
        .padding(.leading, CurioFormMetrics.rowLeadingPadding)
        .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
    }

    var catalogCategoriesSubpage: some View {
        let _ = store.coreStore.dataRevision
        let counts = store.coreStore.localCatalogIndex.categoryItemCounts()
        let activeCategories = CatalogCategory.allCases.filter { $0 != .customREST && (counts[$0] ?? 0) > 0 }

        return ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioFormCard {
                    if activeCategories.isEmpty {
                        CurioFormControlRow("No categories indexed yet", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                            EmptyView()
                        }
                    } else {
                        ForEach(Array(activeCategories.enumerated()), id: \.element.id) { idx, cat in
                            if idx > 0 {
                                CurioFormDivider()
                            }
                            HStack(spacing: 10) {
                                Image(systemName: cat.symbolName)
                                    .font(CurioTypography.rowTitleSelected)
                                    .foregroundStyle(Color.accentColor)
                                    .frame(width: 20)
                                Text(cat.displayName)
                                    .font(CurioTypography.rowTitle)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text((counts[cat] ?? 0).formatted())
                                    .font(CurioTypography.rowTitle)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                            .frame(minHeight: CurioFormMetrics.rowMinHeight)
                        }
                    }
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll { settingsHeaderBar }
    }

    func catalogSecretRow(
        providerLabel: String,
        placeholder: String,
        helpTitle: String? = nil,
        helpMessage: String? = nil,
        text: Binding<String>
    ) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                Text(providerLabel)
                    .font(CurioTypography.rowTitle)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if let helpMessage {
                    CurioInfoTooltipButton(
                        title: helpTitle ?? providerLabel,
                        message: helpMessage,
                        iconSize: 14,
                        hitDiameter: 22
                    )
                }
            }
            .frame(width: 118, alignment: .leading)

            SecureField(
                "",
                text: text,
                prompt: Text(placeholder).foregroundStyle(.secondary.opacity(0.55))
            )
            .textFieldStyle(.plain)
            .font(CurioTypography.rowTitle)
        }
        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
        .padding(.vertical, CurioFormMetrics.rowVerticalPadding)
    }

    func catalogPlainTextRow(
        providerLabel: String,
        placeholder: String,
        helpTitle: String? = nil,
        helpMessage: String? = nil,
        text: Binding<String>
    ) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                Text(providerLabel)
                    .font(CurioTypography.rowTitle)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if let helpMessage {
                    CurioInfoTooltipButton(
                        title: helpTitle ?? providerLabel,
                        message: helpMessage,
                        iconSize: 14,
                        hitDiameter: 22
                    )
                }
            }
            .frame(width: 118, alignment: .leading)

            TextField(
                "",
                text: text,
                prompt: Text(placeholder).foregroundStyle(.secondary.opacity(0.55))
            )
            .textFieldStyle(.plain)
            .font(CurioTypography.rowTitle)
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
        let totalOfflineItems = store.coreStore.localCatalogIndex.totalIndexedItems()

        return ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                // Card 1: Top Master Switch & Offline Catalog Access (Clean, Uncrowded Single-Line Rows with `i` & `>`)
                CurioFormCard {
                    CurioFormToggleRow(
                        "Offline Mode",
                        isOn: Binding(
                            get: { policy.isOfflineModeEnabled },
                            set: { newVal in
                                withAnimation(CurioSymbolMicroMotion.quickSpring) {
                                    policy.isOfflineModeEnabled = newVal
                                    store.privacyRefreshRevision &+= 1
                                }
                            }
                        ),
                        iconName: policy.isOfflineModeEnabled ? "lock.shield.fill" : "wifi",
                        iconColor: Color(hex: "#007AFF"),
                        helpTitle: "Offline Mode",
                        helpMessage: "Blocks all outbound internet and DNS connections from Curio. Your collections, notes, barcodes, and offline catalog packs continue working normally.",
                        helpSteps: [
                            "Keep ON for complete network isolation.",
                            "Turn OFF temporarily when you want online catalog auto-fill, online pack downloads, or Web Clips."
                        ]
                    )

                    CurioFormDivider()

                    CurioFormControlRow(
                        "Outbound Network Activity",
                        helpTitle: "Catalog Providers & Network Log",
                        helpMessage: "Choose which online catalog providers are permitted when Offline Mode is off, and inspect a live log of every network request made during this session.",
                        trailingInset: CurioFormMetrics.rowTrailingPadding
                    ) {
                        Button("Activity…") {
                            showNetworkActivitySheet = true
                        }
                        .curioPillButton()
                    }

                    CurioFormDivider()

                    explainedNavigationRow(
                        title: "Offline Catalog Packs",
                        trailingValue: "\(totalOfflineItems.formatted()) items",
                        helpTitle: "Offline Catalog Packs",
                        helpMessage: "Manage on-device reference packs so you can search and auto-fill movies, books, games, music, and artworks without connecting to the internet."
                    ) {
                        isNavigatingForward = true
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            subpage = .catalogPacks(from: .security)
                        }
                    }
                }

                // Card 2: Zero-Knowledge Encryption & Linked Devices
                CurioSectionHeader(
                    "Encryption & Sync",
                    helpTitle: "Zero-Knowledge Encryption & Sync",
                    helpMessage: "Curio uses no cloud accounts or central servers. Protected data is encrypted locally with keys that only you control."
                )

                CurioFormCard {
                    let macBioName = BiometricGate.biometricDisplayName
                    CurioFormToggleRow(
                        "App Lock (\(macBioName))",
                        isOn: Binding(
                            get: { policy.isAppLockEnabled },
                            set: { nextVal in
                                Task { @MainActor in
                                    _ = await store.setAppLockEnabled(nextVal)
                                }
                            }
                        ),
                        iconName: BiometricGate.biometricSymbolName,
                        iconColor: Color(hex: "#007AFF"),
                        helpTitle: "App Lock (\(macBioName))",
                        helpMessage: "Locks the entire Curio window behind \(macBioName) (or your Mac login password) when Curio launches, sleeps, or reaches your Auto-Lock timer."
                    )

                    CurioFormDivider()

                    CurioFormControlRow(
                        "Lock Curio Window",
                        helpTitle: "Lock Curio Immediately",
                        helpMessage: "Immediately locks the entire Curio app behind \(macBioName) and clears active decryption keys from memory.",
                        helpExample: "Keyboard Shortcut: ⌃⇧⌘L",
                        trailingInset: CurioFormMetrics.rowTrailingPadding
                    ) {
                        Button("Lock Curio") {
                            store.lockAppNow()
                        }
                        .curioPillButton()
                    }

                    CurioFormDivider()

                    CurioFormControlRow(
                        "Decryption Key & Passphrase",
                        helpTitle: "Decryption Key & RAM-Only Mode",
                        helpMessage: "View and back up your 28-character Decryption Key, or enable RAM-Only Passphrase Mode so your decryption key is removed from Keychain and lives in memory only while unlocked.",
                        trailingInset: CurioFormMetrics.rowTrailingPadding
                    ) {
                        Button("Manage…") {
                            showDecryptionKeySheet = true
                        }
                        .curioPillButton()
                    }

                    CurioFormDivider()

                    CurioFormControlRow(
                        "Linked Devices & QR Sync",
                        helpTitle: "Device-to-Device Sync",
                        helpMessage: "Pair your Mac, iPhone, or iPad via QR code to sync encrypted updates over your local Wi-Fi network or end-to-end encrypted iCloud relay.",
                        trailingInset: CurioFormMetrics.rowTrailingPadding
                    ) {
                        Button("Manage…") {
                            showLinkedDevicesSheet = true
                        }
                        .curioPillButton()
                    }

                    CurioFormDivider()

                    CurioFormControlRow(
                        "Auto-Lock",
                        helpTitle: "Automatic Re-Lock Timer",
                        helpMessage: "Controls how long unlocked protected collections and notebooks stay open while Curio is idle or in the background before requiring Touch ID or your passphrase again.",
                        trailingInset: CurioFormMetrics.switchTrailingPadding
                    ) {
                        Picker(
                            "",
                            selection: Binding(
                                get: { policy.autoLockTimeoutSeconds },
                                set: { newVal in
                                    Task { @MainActor in
                                        await store.configureAutoLockTimeout(newVal)
                                    }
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

                    CurioFormControlRow(
                        "Protected Sessions",
                        helpTitle: "Lock All Protected Items Now",
                        helpMessage: "Immediately locks every currently unlocked collection and notebook and wipes active session decryption keys from memory.",
                        helpExample: "Keyboard Shortcut: ⌃⌘L",
                        trailingInset: CurioFormMetrics.rowTrailingPadding
                    ) {
                        Button("Lock") {
                            store.lockAllProtectedCollections()
                            store.alertBannerMessage = "Locked all protected collections."
                        }
                        .curioPillButton()
                    }
                }

                // Card 3: Protected Collections (AES-256-GCM Record & Media Encryption at Rest)
                CurioSectionHeader(
                    "Protected Collections",
                    helpTitle: "Protected Collections & Notebooks",
                    helpMessage: "Turning on protection encrypts every document, note, field value, and image in that collection or notebook on disk using AES-256-GCM.",
                    helpSteps: [
                        "Requires Touch ID or your passphrase to view.",
                        "Automatically hidden from global search, widgets, and Shortcuts while locked."
                    ]
                )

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
                            iconColor: Color.curioSystemIconColor(hex: col.accentHex, colorScheme: colorScheme)
                        )
                        if idx < store.collections.count - 1 {
                            CurioFormDivider(leadingInset: 46)
                        }
                    }
                }

                // Card 4: Forensic Data Hygiene & Local Surface Controls
                CurioSectionHeader(
                    "Data Hygiene & Access",
                    helpTitle: "Data Hygiene & External Access",
                    helpMessage: "Control image metadata removal, screen privacy, external automation links, backup exclusions, and database space wiping."
                )

                CurioFormCard {
                    CurioFormToggleRow(
                        "Strip Photo GPS & Metadata",
                        isOn: Binding(
                            get: { policy.stripImageMetadataOnImport },
                            set: { newVal in
                                policy.stripImageMetadataOnImport = newVal
                                store.privacyRefreshRevision &+= 1
                            }
                        ),
                        helpTitle: "Strip Photo GPS & Camera Metadata",
                        helpMessage: "Automatically removes hidden GPS location coordinates, camera serial numbers, and EXIF timestamps from photos and cover images when you import them."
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
                        ),
                        helpTitle: "Privacy Blur When Inactive",
                        helpMessage: "Covers Curio with a blur shield whenever you switch to another app or open Mission Control so sensitive content isn't visible in window thumbnails."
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
                        ),
                        helpTitle: "Block Screenshots & Screen Sharing",
                        helpMessage: "Prevents macOS screenshots, screen recordings, and screen-sharing apps from capturing Curio's window contents."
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
                        ),
                        helpTitle: "Apple Shortcuts & Siri Access",
                        helpMessage: "Allows Siri and the Shortcuts app to run automations on collections you permit. You can configure per-collection permissions in Settings → Siri & Apple Shortcuts."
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
                        ),
                        helpTitle: "External curio:// Deep Links",
                        helpMessage: "Allows curio:// links clicked in other apps (such as Apple Notes, Reminders, or Raycast) to open documents or add new items."
                    )

                    if policy.allowExternalURLScheme {
                        CurioFormDivider()

                        CurioFormControlRow(
                            "URL Automation Token",
                            helpTitle: "URL Automation Security Token",
                            helpMessage: "External curio://add links that create or modify items must include this local token so untrusted websites or links cannot silently add records. Click Rotate anytime to invalidate old links.",
                            trailingInset: CurioFormMetrics.rowTrailingPadding
                        ) {
                            HStack(spacing: 6) {
                                Button("Copy Token") {
                                    let token = store.cipher.ensureURLAutomationToken()
                                    ConcealedClipboard.copySecret(token)
                                    store.alertBannerMessage = "Copied Keychain curio:// URL automation token (clears in 45s)."
                                }
                                .curioPillButton(compact: true)

                                Button("Rotate") {
                                    let token = store.cipher.rotateURLAutomationToken()
                                    ConcealedClipboard.copySecret(token)
                                    store.alertBannerMessage = "Rotated and copied new curio:// URL automation token (clears in 45s)."
                                }
                                .curioPillButton(compact: true)
                            }
                        }
                    }

                    if store.coreStore.blockedFreeTierShareSpoolCount > 0 {
                        CurioFormDivider()

                        CurioFormControlRow(
                            "Paused Shared Items (\(store.coreStore.blockedFreeTierShareSpoolCount))",
                            helpTitle: "Shared Items Paused at Free Limit",
                            helpMessage: "Items shared while a destination collection was at the 100-item Free limit remain encrypted in Curio's local spool until you unlock Curio Pro or clear them here.",
                            trailingInset: CurioFormMetrics.rowTrailingPadding
                        ) {
                            HStack(spacing: 6) {
                                Button("Retry") {
                                    store.coreStore.resetFreeTierBlockedShareSpoolNotifications()
                                    store.ingestPendingShareItems(silent: false)
                                    store.privacyRefreshRevision &+= 1
                                }
                                .curioPillButton(compact: true)

                                Button("Clear") {
                                    store.coreStore.discardBlockedFreeTierShareSpoolEntries()
                                    store.privacyRefreshRevision &+= 1
                                    store.alertBannerMessage = "Cleared paused shared items."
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
                        ),
                        helpTitle: "Exclude from Unencrypted System Backups",
                        helpMessage: "Marks Curio's local database folder so Time Machine skips it. You can still create password-encrypted .curioarchive backups anytime in Spreadsheets, Import & Export."
                    )

                    CurioFormDivider()

                    CurioFormControlRow(
                        "Wipe Deleted Free Space",
                        helpTitle: "Compact & Overwrite Deleted Space",
                        helpMessage: "Reclaims unused database file space and overwrites leftover pages from deleted items so old records cannot be recovered from free disk space.",
                        trailingInset: CurioFormMetrics.rowTrailingPadding
                    ) {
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

                    CurioFormControlRow(
                        "Security & Privacy Audit",
                        helpTitle: "Independent Privacy Verification",
                        helpMessage: "View live encryption settings alongside simple Terminal commands you can run yourself to verify Curio makes zero hidden network requests and stores zero plaintext secrets.",
                        trailingInset: CurioFormMetrics.rowTrailingPadding
                    ) {
                        Button("Verify…") {
                            showSecurityAuditSheet = true
                        }
                        .curioPillButton()
                    }

                    CurioFormDivider()

                    CurioFormControlRow(
                        "Local Diagnostics",
                        helpTitle: "Scrubbed Local Diagnostics",
                        helpMessage: "Inspect a local health report with all personal document titles, collection names, IDs, and file paths removed. Diagnostics never leave your Mac unless you choose to copy or share them.",
                        trailingInset: CurioFormMetrics.rowTrailingPadding
                    ) {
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
                    .font(CurioTypography.sheetTitle)
                Text("Save a portable copy of all collections, schemas, and records.")
                    .font(CurioTypography.secondaryMeta)
                    .foregroundStyle(.secondary)
            }

            CurioFormCard {
                CurioFormControlRow(
                    "Format",
                    helpTitle: "Backup Formats",
                    helpMessage: "Encrypted Archive (.curioarchive) uses AES-256-GCM with 600,000-round PBKDF2-HMAC-SHA256 — keep your passphrase or 28-character Decryption Key safe. JSON creates an unencrypted portable file.",
                    trailingInset: CurioFormMetrics.switchTrailingPadding
                ) {
                    Picker("Format", selection: $backupUseEncryption) {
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
                        .font(CurioTypography.rowTitle)
                        .accessibilityLabel("Backup Passphrase or Decryption Key")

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
                    .font(CurioTypography.sheetTitle)
                if let col = activeCol {
                    Text(col.name)
                        .font(CurioTypography.secondaryMeta)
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
                    Picker("Format", selection: $selectedExportFormat) {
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
                panel.allowedContentTypes = [.curioArchive, .data]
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

// MARK: - macOS Offline Catalog Packs & Pack Detail Subpages (Uncrowded Progressive Disclosure)

struct MacCatalogPacksManagerSection: View {
    @Bindable var store: WorkspaceStore
    var onOpenCategories: () -> Void
    var onSelectPack: (CurioCatalogPackMetadata) -> Void

    @State private var refreshNonce: Int = 0
    @State private var manifestURLInput: String = LocalCatalogIndex.defaultOfficialManifestURLString
    @State private var fetchedManifest: CurioCatalogManifest?
    @State private var fetchedManifestURL: URL?
    @State private var isFetchingManifest: Bool = false
    @State private var installingPackID: String?

    var body: some View {
        let _ = store.coreStore.dataRevision
        let _ = refreshNonce
        let index = store.coreStore.localCatalogIndex
        let totalItems = index.totalIndexedItems()
        let categoryCounts = index.categoryItemCounts()
        let activeCategoryCount = CatalogCategory.allCases.filter { $0 != .customREST && (categoryCounts[$0] ?? 0) > 0 }.count
        let packs = index.installedPacks()

        VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
            CurioSectionHeader(
                "Offline Catalog",
                helpTitle: "On-Device Reference Catalog",
                helpMessage: "Items stored in your offline catalog are available immediately when adding or auto-filling documents — with zero internet requests, even in Offline Mode."
            )

            CurioFormCard {
                CurioFormControlRow(
                    "Indexed Items",
                    helpTitle: "Indexed Offline Items",
                    helpMessage: "Total reference items stored locally on your Mac across built-in packs, imported packs, and saved lookups. All searches run locally on your device.",
                    trailingInset: CurioFormMetrics.rowTrailingPadding
                ) {
                    Text("\(totalItems.formatted())")
                        .font(CurioTypography.rowTitleSelected)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                if activeCategoryCount > 0 {
                    CurioFormDivider()

                    Button(action: onOpenCategories) {
                        HStack(spacing: 8) {
                            Text("Categories")
                                .font(CurioTypography.rowTitle)
                                .foregroundStyle(.primary)
                            Spacer()
                            Text("\(activeCategoryCount)")
                                .font(CurioTypography.rowTitle)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                            Image(systemName: "chevron.forward")
                                .font(CurioTypography.badge)
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                        .contentShape(Rectangle())
                    }
                    .curioInteractiveRowStyle()
                }

                CurioFormDivider()

                CurioFormControlRow(
                    "Import Pack File",
                    helpTitle: "Offline Pack File Import",
                    helpMessage: "Import a .curiocatalog.json or .curiocatalog.json.gz pack file directly from Finder or AirDrop. Works 100% offline without turning off Offline Mode.",
                    trailingInset: CurioFormMetrics.rowTrailingPadding
                ) {
                    Button("Import…") {
                        promptAndImportLocalPackFile()
                    }
                    .curioPillButton(prominent: true)
                }
            }

            if !packs.isEmpty {
                CurioSectionHeader(
                    "Installed Packs",
                    helpTitle: "Installed Catalog Packs",
                    helpMessage: "Click any pack to inspect its details, verification status, or remove imported packs without affecting your saved documents."
                )

                CurioFormCard {
                    ForEach(Array(packs.enumerated()), id: \.element.packID) { idx, pack in
                        if idx > 0 {
                            CurioFormDivider()
                        }
                        Button {
                            onSelectPack(pack)
                        } label: {
                            HStack(alignment: .center, spacing: 10) {
                                Text(pack.cleanDisplayName)
                                    .font(CurioTypography.rowTitle)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Spacer(minLength: 8)

                                Text("\(pack.itemCount.formatted()) items")
                                    .font(CurioTypography.secondaryMeta)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()

                                Image(systemName: "chevron.forward")
                                    .font(CurioTypography.badge)
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                            .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight)
                            .contentShape(Rectangle())
                        }
                        .curioInteractiveRowStyle()
                    }
                }
            }

            CurioSectionHeader(
                "Online Pack Directory",
                helpTitle: "Download Additional Packs",
                helpMessage: "Check an HTTPS pack directory URL to browse and install extra reference packs.",
                helpSteps: [
                    "Offline Mode must be turned off in Privacy & Security while checking or downloading online packs.",
                    "Every downloaded pack is automatically verified for file integrity before its items are indexed."
                ]
            )

            CurioFormCard {
                HStack(spacing: 8) {
                    TextField(
                        "",
                        text: $manifestURLInput,
                        prompt: Text("https://…/packs/v1/manifest.json")
                            .foregroundStyle(.secondary.opacity(0.55))
                    )
                    .textFieldStyle(.plain)
                    .font(CurioTypography.secondaryMeta)
                    .onSubmit { fetchRemoteManifest() }

                    if isFetchingManifest {
                        ProgressView().controlSize(.small)
                    } else {
                        Button("Check") {
                            fetchRemoteManifest()
                        }
                        .curioPillButton()
                        .disabled(manifestURLInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                .frame(minHeight: CurioFormMetrics.rowMinHeight)

                if let manifest = fetchedManifest, let baseURL = fetchedManifestURL {
                    ForEach(manifest.packs.filter { $0.packID != LocalCatalogIndex.bundledCorePackID }) { descriptor in
                        CurioFormDivider()
                        let installedMatch = packs.first { $0.packID == descriptor.packID }
                        let isUpToDate = installedMatch?.sha256.lowercased() == descriptor.sha256.lowercased()
                        let sizeLabel = ByteCountFormatter.string(fromByteCount: Int64(descriptor.byteCount), countStyle: .file)

                        HStack(alignment: .center, spacing: 8) {
                            Text(descriptor.cleanDisplayName)
                                .font(CurioTypography.rowTitleSelected)
                                .lineLimit(1)

                            CurioInfoTooltipButton(
                                title: descriptor.cleanDisplayName,
                                message: (descriptor.description?.isEmpty == false)
                                    ? descriptor.description!
                                    : "Contains \(descriptor.itemCount.formatted()) reference items (\(sizeLabel) download).",
                                steps: [
                                    "Items: \(descriptor.itemCount.formatted())",
                                    "Download Size: \(sizeLabel)"
                                ],
                                iconSize: 14,
                                hitDiameter: 22
                            )

                            Spacer(minLength: 8)

                            Text("\(descriptor.itemCount.formatted()) items")
                                .font(CurioTypography.secondaryMeta)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()

                            if installingPackID == descriptor.packID {
                                ProgressView().controlSize(.small)
                            } else if isUpToDate {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(CurioTypography.rowTitleSemibold)
                                    .foregroundStyle(.green)
                                    .help("Installed and up to date")
                            } else {
                                Button(installedMatch == nil ? "Install" : "Update") {
                                    installDescriptor(descriptor, relativeTo: baseURL)
                                }
                                .curioPillButton(prominent: true, compact: true)
                                .disabled(installingPackID != nil)
                            }
                        }
                        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                        .frame(minHeight: CurioFormMetrics.rowMinHeight)
                    }
                }
            }
        }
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
                    packNames.append(meta.cleanDisplayName)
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

    private func fetchRemoteManifest() {
        let trimmed = manifestURLInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            store.showUndoDeleteBanner = false
            store.alertBannerMessage = "Offline Mode is enabled. Use Import… for local files, or turn off Offline Mode in Privacy & Security to download packs."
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
                store.alertBannerMessage = "Installed \(meta.cleanDisplayName) (\(meta.itemCount.formatted()) items)."
            } catch {
                store.showUndoDeleteBanner = false
                store.alertBannerMessage = error.localizedDescription
            }
        }
    }
}

struct MacCatalogPackDetailSubpage: View {
    @Bindable var store: WorkspaceStore
    let pack: CurioCatalogPackMetadata
    var onPopAfterRemoval: () -> Void

    @State private var confirmRemoval: Bool = false

    var body: some View {
        let isBuiltIn = (pack.packID == LocalCatalogIndex.bundledCorePackID)
        let isOnlineCache = (pack.packID == LocalCatalogIndex.onlineCachePackID)

        ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioFormCard {
                    CurioFormControlRow(
                        "Type",
                        helpTitle: pack.cleanDisplayName,
                        helpMessage: pack.friendlyExplanation,
                        trailingInset: CurioFormMetrics.rowTrailingPadding
                    ) {
                        Text(pack.friendlyTypeLabel)
                            .font(CurioTypography.rowTitle)
                            .foregroundStyle(.secondary)
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Items", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Text(pack.itemCount.formatted())
                            .font(CurioTypography.rowTitleSelected)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }

                    CurioFormDivider()

                    CurioFormControlRow("Added", trailingInset: CurioFormMetrics.rowTrailingPadding) {
                        Text(pack.importedAt.formatted(date: .abbreviated, time: .omitted))
                            .font(CurioTypography.rowTitle)
                            .foregroundStyle(.secondary)
                    }

                    if !isOnlineCache {
                        CurioFormDivider()

                        CurioFormControlRow(
                            "Verification",
                            helpTitle: "Cryptographic Integrity Check",
                            helpMessage: "Curio verifies each pack's SHA-256 fingerprint before indexing so corrupted or tampered files are rejected automatically.",
                            helpExample: "SHA-256: \(pack.sha256)",
                            trailingInset: CurioFormMetrics.rowTrailingPadding
                        ) {
                            HStack(spacing: 8) {
                                Label("Verified", systemImage: "checkmark.seal.fill")
                                    .font(CurioTypography.secondaryMetaMedium)
                                    .foregroundStyle(.green)

                                Button("Copy Hash") {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(pack.sha256, forType: .string)
                                    store.alertBannerMessage = "Copied pack verification hash."
                                }
                                .curioPillButton(compact: true)
                            }
                        }
                    }

                    CurioFormDivider()

                    CurioFormControlRow(
                        "Technical Metadata",
                        helpTitle: "Pack Identifier & Pipeline",
                        helpMessage: "Internal identifier and curation pipeline metadata recorded when this pack was generated.",
                        helpExample: "ID: \(pack.packID)\nSource: \(pack.sourcePipeline)",
                        trailingInset: CurioFormMetrics.rowTrailingPadding
                    ) {
                        Text(pack.packID)
                            .font(CurioTypography.codeCaption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: 190, alignment: .trailing)
                    }
                }

                if !isBuiltIn {
                    CurioFormCard {
                        CurioFormControlRow(
                            isOnlineCache ? "Saved Online Lookups" : "Remove Catalog Pack",
                            helpTitle: isOnlineCache ? "Clear Saved Lookups" : "Remove Pack from Offline Catalog",
                            helpMessage: "Removes \(pack.itemCount.formatted()) entries from the offline search index. Any documents you have already created in your collections remain completely untouched.",
                            trailingInset: CurioFormMetrics.rowTrailingPadding
                        ) {
                            Button(isOnlineCache ? "Clear…" : "Remove…") {
                                confirmRemoval = true
                            }
                            .curioPillButton()
                        }
                    }
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .confirmationDialog(
            isOnlineCache ? "Clear Saved Online Lookups?" : "Remove \(pack.cleanDisplayName)?",
            isPresented: $confirmRemoval,
            titleVisibility: .visible
        ) {
            Button(isOnlineCache ? "Clear Saved Lookups" : "Remove Pack", role: .destructive) {
                if let removed = try? store.coreStore.removeCatalogPack(packID: pack.packID) {
                    store.showUndoDeleteBanner = false
                    store.alertBannerMessage = "Removed \(removed.formatted()) items from offline catalog."
                    onPopAfterRemoval()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Removes \(pack.itemCount.formatted()) items from offline catalog search. Your saved collection documents are unaffected.")
        }
    }
}
