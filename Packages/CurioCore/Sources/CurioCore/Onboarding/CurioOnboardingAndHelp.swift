import Foundation

// MARK: - Official Help, Documentation, Learn & Support Endpoints

public enum CurioHelpResources {
    public static let supportEmail = "ryanmmcmillen@icloud.com"
    public static let learnURL = URL(string: "https://curiodb.app/learn/")!
    public static let documentationURL = URL(string: "https://curiodb.app/docs/")!
    public static let websiteHomeURL = URL(string: "https://curiodb.app/")!
    public static let privacyPolicyURL = URL(string: "https://curiodb.app/privacy.html")!
    public static let termsOfUseURL = URL(string: "https://curiodb.app/terms.html")!

    public static func supportMailtoURL(subject: String = "Curio Support") -> URL {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = supportEmail
        let trimmedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSubject.isEmpty {
            components.queryItems = [URLQueryItem(name: "subject", value: trimmedSubject)]
        }
        return components.url ?? URL(string: "mailto:\(supportEmail)")!
    }
}

// MARK: - First-Launch Tutorial Persistence & Test-Safe Auto-Presentation Gate

public enum CurioOnboardingState {
    public static let tutorialCompletedDefaultsKey = "curio.onboarding.tutorialCompleted.v1"

    public static func hasCompletedTutorial(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: tutorialCompletedDefaultsKey)
    }

    public static func markTutorialCompleted(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: tutorialCompletedDefaultsKey)
    }

    public static func resetTutorialCompletion(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: tutorialCompletedDefaultsKey)
    }

    public static func shouldAutoPresentOnLaunch(
        isDefaultStorageRoot: Bool,
        defaults: UserDefaults = .standard,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        arguments: [String] = ProcessInfo.processInfo.arguments
    ) -> Bool {
        if arguments.contains("-forceOnboardingTutorial") {
            return true
        }
        guard isDefaultStorageRoot else {
            return false
        }
        if environment["XCTestConfigurationFilePath"] != nil {
            return false
        }
        if arguments.contains("-FASTLANE_SNAPSHOT")
            || arguments.contains("-ui_testing")
            || arguments.contains("-skipOnboardingTutorial") {
            return false
        }
        return !hasCompletedTutorial(defaults: defaults)
    }
}

// MARK: - 6-Step Interactive App Tutorial Specification

public struct CurioTutorialHighlight: Identifiable, Equatable, Sendable {
    public let id: String
    public let symbolName: String
    public let heading: String
    public let detail: String

    public init(id: String, symbolName: String, heading: String, detail: String) {
        self.id = id
        self.symbolName = symbolName
        self.heading = heading
        self.detail = detail
    }
}

public struct CurioTutorialStep: Identifiable, Equatable, Sendable {
    public let id: String
    public let stepNumber: Int
    public let badgeLabel: String
    public let title: String
    public let subtitle: String
    public let symbolName: String
    public let accentHex: String
    public let secondaryAccentHex: String
    public let highlights: [CurioTutorialHighlight]
    public let macTip: String
    public let mobileTip: String

    public static let allSteps: [CurioTutorialStep] = [
        CurioTutorialStep(
            id: "welcome",
            stepNumber: 1,
            badgeLabel: "Welcome",
            title: "Welcome to Curio",
            subtitle: "Your local-first personal database for collections, notes, and private records — stored right on your device with zero accounts or cloud servers.",
            symbolName: "sparkles",
            accentHex: "#007AFF",
            secondaryAccentHex: "#5856D6",
            highlights: [
                CurioTutorialHighlight(
                    id: "offline-first",
                    symbolName: "wifi.slash",
                    heading: "Offline by Default",
                    detail: "Offline Mode starts turned on with zero telemetry or trackers. Your workspace runs locally and works anywhere without internet."
                ),
                CurioTutorialHighlight(
                    id: "starter-workspace",
                    symbolName: "square.stack.3d.up.fill",
                    heading: "Starter Collections Ready to Explore",
                    detail: "Browse pre-loaded example collections right away, modify them freely, or create your own from templates, CSV files, or scratch."
                ),
                CurioTutorialHighlight(
                    id: "multi-device",
                    symbolName: "laptopcomputer.and.iphone",
                    heading: "Built for Mac, iPhone & iPad",
                    detail: "Enjoy a native experience on every Apple platform with interactive widgets, Share Extension clipping, and Siri Shortcuts."
                )
            ],
            macTip: "Press ⌘, anytime to open Settings or ⌘? for the Quick Guide.",
            mobileTip: "Use the tab bar (or sidebar on iPad) to jump between Collections, Sync, Settings, and Search."
        ),
        CurioTutorialStep(
            id: "collections-notes",
            stepNumber: 2,
            badgeLabel: "Organize",
            title: "Collections, Sub-collections & Notes",
            subtitle: "Group books, places, subscriptions, home inventory, recipes, or client projects into structured collections and nested folders.",
            symbolName: "folder.fill.badge.plus",
            accentHex: "#007AFF",
            secondaryAccentHex: "#32ADE6",
            highlights: [
                CurioTutorialHighlight(
                    id: "templates",
                    symbolName: "wand.and.stars",
                    heading: "Curated Templates or Blank Schemas",
                    detail: "Start fast from built-in templates like Subscriptions, Books, Places, Vinyl, or Inventory — or design a custom schema."
                ),
                CurioTutorialHighlight(
                    id: "hierarchy-pins",
                    symbolName: "pin.fill",
                    heading: "Nested Sub-collections & Pinned Items",
                    detail: "Place sub-collections inside parent folders to stay organized, and pin key documents or notes for instant access."
                ),
                CurioTutorialHighlight(
                    id: "notes",
                    symbolName: "note.text",
                    heading: "Quick Notes & Notebooks",
                    detail: "Write rich notes with checklists, tables, code blocks, images, and clickable inline links to your collection documents."
                )
            ],
            macTip: "Press ⇧⌘N for a new collection, ⌘N for a new document, or ⌥⌘N for a Quick Note.",
            mobileTip: "Tap + in Collections to create a collection or notebook, and swipe right on any item to pin it."
        ),
        CurioTutorialStep(
            id: "fields-links-formulas",
            stepNumber: 3,
            badgeLabel: "Structure & Connect",
            title: "Fields, Links & Live Formulas",
            subtitle: "Tailor every collection with specialized field types, two-way relationships across collections, and live calculated formulas.",
            symbolName: "slider.horizontal.3",
            accentHex: "#5856D6",
            secondaryAccentHex: "#AF52DE",
            highlights: [
                CurioTutorialHighlight(
                    id: "field-types",
                    symbolName: "list.bullet.indent",
                    heading: "25 Specialized Field Types",
                    detail: "Combine Currency, Star Ratings, Apple Maps Addresses, Timers, Repeating Groups, Images, Shared Lists, and Encrypted Passwords."
                ),
                CurioTutorialHighlight(
                    id: "two-way-links",
                    symbolName: "link.circle.fill",
                    heading: "Two-Way Cross-Collection Links",
                    detail: "Connect documents across collections — such as Books to Authors or Projects to Contacts — with automatic reciprocal back-links."
                ),
                CurioTutorialHighlight(
                    id: "formulas-rollups",
                    symbolName: "function",
                    heading: "Live Formulas & Summary Rollups",
                    detail: "Calculate budgets, renewal dates, or linked totals automatically with 62 formula functions and conditional field visibility."
                )
            ],
            macTip: "Choose ⋯ → Fields (⇧⌘F) in any collection to add, reorder, or group fields with dividers.",
            mobileTip: "Open any collection and tap ⋯ → Fields to add fields, dividers, formulas, and visibility rules."
        ),
        CurioTutorialStep(
            id: "capture-catalogs-spreadsheets",
            stepNumber: 4,
            badgeLabel: "Fast Capture",
            title: "Catalogs, Barcodes & Spreadsheets",
            subtitle: "Add rich records in seconds using offline reference packs, optical barcode scanning, Safari web clipping, or CSV/TSV sync.",
            symbolName: "qrcode.viewfinder",
            accentHex: "#34C759",
            secondaryAccentHex: "#00C7BE",
            highlights: [
                CurioTutorialHighlight(
                    id: "catalog-packs",
                    symbolName: "shippingbox.fill",
                    heading: "Offline & Online Catalog Auto-Fill",
                    detail: "Auto-fill titles, creators, years, and cover art locally from Offline Catalog Packs, or turn off Offline Mode for live lookups."
                ),
                CurioTutorialHighlight(
                    id: "barcode-webclips",
                    symbolName: "barcode.viewfinder",
                    heading: "Barcode Studio & Safari Web Clips",
                    detail: "Scan & parse 1D/2D barcodes (ISBN, UPC, QR, and PDF417 IDs), generate multi-line codes, or clip web pages from any browser via Share."
                ),
                CurioTutorialHighlight(
                    id: "spreadsheet-sync",
                    symbolName: "tablecells.fill",
                    heading: "Duplicate-Free Spreadsheet Sync",
                    detail: "Import CSV/TSV files or copy and paste rows with Numbers, Excel, and Google Sheets — matching by Short ID or Title."
                )
            ],
            macTip: "Press ⇧⌘K to Auto-Fill, ⌥⌘B for Barcode Studio, ⇧⌘C to Copy Table, and ⌥⌘V to Paste Rows.",
            mobileTip: "Tap ⋯ → Scan Barcode in catalog collections, or use Settings → Spreadsheets, Import & Export."
        ),
        CurioTutorialStep(
            id: "views-charts-search",
            stepNumber: 5,
            badgeLabel: "Explore & Analyze",
            title: "Views, Charts, Maps & Search",
            subtitle: "Switch perspectives anytime without altering your data, track live collection totals, and find anything instantaneously.",
            symbolName: "chart.pie.fill",
            accentHex: "#FF9500",
            secondaryAccentHex: "#FF3B30",
            highlights: [
                CurioTutorialHighlight(
                    id: "view-modes",
                    symbolName: "rectangle.3.group.fill",
                    heading: "List, Gallery, Table, Board & Map",
                    detail: "Browse cover art in Gallery, edit dense grids in Table, organize stages on a Kanban Board, or view pins on Apple Maps."
                ),
                CurioTutorialHighlight(
                    id: "charts-summary",
                    symbolName: "chart.bar.xaxis",
                    heading: "Summary Bar & Interactive Charts",
                    detail: "Pin live Sums, Averages, Mins, Maxes, or Counts to your list and visualize trends with Bar, Donut, and Line charts."
                ),
                CurioTutorialHighlight(
                    id: "smart-views-search",
                    symbolName: "magnifyingglass",
                    heading: "Saved Smart Views & Global Search",
                    detail: "Save custom filter and sort combinations as Smart Views, or run instant full-text search across every unlocked collection."
                )
            ],
            macTip: "Switch views with ⇧⌘1 List, ⇧⌘G Gallery, ⇧⌘2 Table, ⇧⌘3 Board, ⇧⌘4 Charts, and ⌘K Search.",
            mobileTip: "Tap the view switcher in a collection toolbar, or open ⋯ → Charts and Summary."
        ),
        CurioTutorialStep(
            id: "security-sync-shortcuts",
            stepNumber: 6,
            badgeLabel: "Private & Connected",
            title: "Vault Security, QR Sync & Shortcuts",
            subtitle: "Encrypt sensitive collections on disk, sync directly across your own devices via QR code, and automate workflows.",
            symbolName: "lock.shield.fill",
            accentHex: "#00C7BE",
            secondaryAccentHex: "#007AFF",
            highlights: [
                CurioTutorialHighlight(
                    id: "encryption",
                    symbolName: "key.fill",
                    heading: "AES-256-GCM Protected Collections",
                    detail: "Gate private collections or the whole app with Touch ID, Face ID, or a RAM-only passphrase — backed by your 28-character Decryption Key."
                ),
                CurioTutorialHighlight(
                    id: "qr-sync",
                    symbolName: "qrcode",
                    heading: "End-to-End Encrypted QR Sync",
                    detail: "Link your Mac, iPhone, and iPad by scanning a QR code to sync post-quantum encrypted envelopes over Wi-Fi or iCloud Relay."
                ),
                CurioTutorialHighlight(
                    id: "automation",
                    symbolName: "sparkles.rectangle.stack.fill",
                    heading: "Siri Shortcuts, Widgets & Help",
                    detail: "Automate capture and queries with Apple Shortcuts and curio:// links — and replay this tutorial anytime in Settings → Help."
                )
            ],
            macTip: "Press ⌃⌘L to lock protected collections immediately, or visit Settings → Help whenever you need a refresher.",
            mobileTip: "Pair devices in the Sync tab, manage locks in Settings → Privacy & Security, and revisit Settings → Help anytime."
        )
    ]
}

// MARK: - In-App Help Page FAQ & Troubleshooting Entries

public struct CurioHelpFAQItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let symbolName: String
    public let colorHex: String
    public let question: String
    public let answer: String

    public static let allItems: [CurioHelpFAQItem] = [
        CurioHelpFAQItem(
            id: "offline-mode",
            symbolName: "wifi.slash",
            colorHex: "#007AFF",
            question: "Why does Offline Mode start turned on, and how do I use online auto-fill?",
            answer: "Curio enables Offline Mode by default so zero network requests leave your device unless you choose otherwise. Offline Catalog Packs work immediately while offline. To fetch live online catalog metadata, Web Clips, or Encrypted iCloud Relay updates, open Settings → Privacy & Security and toggle Offline Mode off."
        ),
        CurioHelpFAQItem(
            id: "spreadsheet-sync",
            symbolName: "tablecells.fill",
            colorHex: "#34C759",
            question: "How do I import or update spreadsheets without creating duplicate items?",
            answer: "Open Settings → Spreadsheets, Import & Export to import a .csv or .tsv file as a new collection, or copy and paste rows with Apple Numbers, Excel, or Google Sheets. Curio matches rows by Short ID or Title so existing documents update cleanly in place."
        ),
        CurioHelpFAQItem(
            id: "decryption-key",
            symbolName: "lock.shield.fill",
            colorHex: "#5856D6",
            question: "What happens when I lock a collection, and why should I save my 28-character Decryption Key?",
            answer: "Protected collections encrypt every field value and attached photo on disk with AES-256-GCM and hide them from search, widgets, and Shortcuts while locked. Because Curio runs zero servers, store your 28-character Decryption Key (found in Settings → Privacy & Security) in a safe offline place for recovery."
        ),
        CurioHelpFAQItem(
            id: "qr-device-sync",
            symbolName: "qrcode",
            colorHex: "#00C7BE",
            question: "How do I sync collections between my Mac, iPhone, and iPad?",
            answer: "On iPhone or iPad open the Sync tab, and on Mac open Settings → Privacy & Security → Linked Devices & QR Sync. Show a pairing QR code on one device and scan it (or paste the pairing link) on the other to establish an end-to-end encrypted sync channel."
        ),
        CurioHelpFAQItem(
            id: "backups",
            symbolName: "externaldrive.badge.checkmark",
            colorHex: "#FF9500",
            question: "How do I back up or transfer my entire workspace?",
            answer: "Open Settings → Spreadsheets, Import & Export and choose Back Up Workspace to save an AES-256-GCM encrypted .curioarchive file (or a portable JSON archive) containing all collections, schemas, lists, formulas, documents, and attachments."
        ),
        CurioHelpFAQItem(
            id: "restore-pro",
            symbolName: "crown.fill",
            colorHex: "#AF52DE",
            question: "How do I restore Curio Pro on another device?",
            answer: "Curio Free includes every feature for up to 100 documents per collection. If you unlocked Curio Pro (or share it via Apple Family Sharing), open Settings → Curio Pro on any Mac, iPhone, or iPad signed into your Apple Account and select Restore Purchase."
        )
    ]
}
