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

// MARK: - Live In-App Guided Walkthrough

public enum CurioTutorialDestination: String, CaseIterable, Equatable, Sendable {
    case newCollectionPreview
    case fieldsDesignerPreview
    case documentAndFields
    case viewsAndCharts
    case barcodeStudioPreview
    case notesPreview
    case webClipsPreview
    case settingsAndSync
}

/// Screen region where the tutorial callout card positions itself on each slide so it moves purposefully
/// across the workspace to emphasize the relevant UI without covering key controls.
public enum CurioTutorialCalloutZone: String, Equatable, Sendable {
    case top
    case bottom
    case topLeading
    case topTrailing
    case bottomLeading
    case bottomTrailing
}

/// Edge of the tutorial callout card carrying the directional pointer caret toward the highlighted UI feature.
public enum CurioTutorialPointerEdge: String, Equatable, Sendable {
    case top
    case bottom
    case leading
    case trailing
}

public extension CurioTutorialDestination {
    /// Callout card placement on wide layouts (macOS and iPad regular width).
    var wideCalloutZone: CurioTutorialCalloutZone {
        switch self {
        case .newCollectionPreview:
            return .topLeading
        case .fieldsDesignerPreview:
            return .topTrailing
        case .documentAndFields:
            return .bottomLeading
        case .viewsAndCharts:
            return .bottomTrailing
        case .barcodeStudioPreview:
            return .topLeading
        case .notesPreview:
            return .bottomTrailing
        case .webClipsPreview:
            return .topLeading
        case .settingsAndSync:
            return .bottomTrailing
        }
    }

    /// Directional pointer edge on wide layouts (macOS and iPad regular width).
    var widePointerEdge: CurioTutorialPointerEdge {
        switch self {
        case .newCollectionPreview:
            return .trailing
        case .fieldsDesignerPreview:
            return .leading
        case .documentAndFields:
            return .trailing
        case .viewsAndCharts:
            return .top
        case .barcodeStudioPreview:
            return .trailing
        case .notesPreview:
            return .top
        case .webClipsPreview:
            return .trailing
        case .settingsAndSync:
            return .leading
        }
    }

    /// Callout card placement on compact portrait layouts (iPhone).
    var compactCalloutZone: CurioTutorialCalloutZone {
        switch self {
        case .newCollectionPreview:
            return .bottom
        case .fieldsDesignerPreview:
            return .bottom
        case .documentAndFields:
            return .bottom
        case .viewsAndCharts:
            return .bottom
        case .barcodeStudioPreview:
            return .top
        case .notesPreview:
            return .bottom
        case .webClipsPreview:
            return .bottom
        case .settingsAndSync:
            return .top
        }
    }

    /// Directional pointer edge on compact portrait layouts (iPhone).
    var compactPointerEdge: CurioTutorialPointerEdge {
        switch self {
        case .newCollectionPreview:
            return .top
        case .fieldsDesignerPreview:
            return .top
        case .documentAndFields:
            return .top
        case .viewsAndCharts:
            return .top
        case .barcodeStudioPreview:
            return .bottom
        case .notesPreview:
            return .top
        case .webClipsPreview:
            return .top
        case .settingsAndSync:
            return .bottom
        }
    }

    /// Short plain-language label identifying the UI element emphasized on this slide.
    var focusTargetLabel: String {
        switch self {
        case .newCollectionPreview:
            return "Templates & CSV Import"
        case .fieldsDesignerPreview:
            return "Collection Fields"
        case .documentAndFields:
            return "Structured Document"
        case .viewsAndCharts:
            return "Toolbar View Switcher"
        case .barcodeStudioPreview:
            return "Barcode Studio"
        case .notesPreview:
            return "Quick Notes & Links"
        case .webClipsPreview:
            return "Saved Safari Clips"
        case .settingsAndSync:
            return "Settings, Lock & Sync"
        }
    }
}

public struct CurioTutorialStep: Identifiable, Equatable, Sendable {
    public let id: String
    public let stepNumber: Int
    public let destination: CurioTutorialDestination
    public let title: String
    public let summary: String
    public let macHowTo: String
    public let mobileHowTo: String

    public static let allSteps: [CurioTutorialStep] = [
        CurioTutorialStep(
            id: "make-collection",
            stepNumber: 1,
            destination: .newCollectionPreview,
            title: "Make a Collection",
            summary: "Start here: a collection stores one kind of item—like books, places, gear, or projects.",
            macHowTo: "Click + in the sidebar (⇧⌘N) to pick a starter template, import a CSV file, or build from scratch.",
            mobileHowTo: "Tap + in Collections to pick a starter template, import a CSV file, or build from scratch."
        ),
        CurioTutorialStep(
            id: "modify-fields",
            stepNumber: 2,
            destination: .fieldsDesignerPreview,
            title: "Modify Fields",
            summary: "Fields define what every document in a collection tracks—prices, dates, photos, formulas, or two-way links to other collections.",
            macHowTo: "Open any collection and choose ⋯ → Fields (⇧⌘F) to add, edit, or reorder fields.",
            mobileHowTo: "Open any collection and tap ⋯ → Fields to add, edit, or reorder fields."
        ),
        CurioTutorialStep(
            id: "documents",
            stepNumber: 3,
            destination: .documentAndFields,
            title: "Documents",
            summary: "Documents are the items inside a collection, structured by your fields and linked across related collections.",
            macHowTo: "Click the compose button (⌘N) to add a document, press ⌘E to edit it, or click a linked item to jump to it.",
            mobileHowTo: "Tap the compose button to add a document, tap Edit to update values, or tap a linked item to jump to it."
        ),
        CurioTutorialStep(
            id: "views-and-charts",
            stepNumber: 4,
            destination: .viewsAndCharts,
            title: "Views & Charts",
            summary: "Switch the same collection between List, Gallery, Table, Board, Map, or Charts—every view reads the same documents.",
            macHowTo: "Use the view buttons in the toolbar to switch layouts, or click ⋯ for Summary totals and Charts.",
            mobileHowTo: "Tap the view button in the toolbar to switch layouts, or tap ⋯ for Summary totals and Charts."
        ),
        CurioTutorialStep(
            id: "barcode-studio",
            stepNumber: 5,
            destination: .barcodeStudioPreview,
            title: "Barcode Studio",
            summary: "Scan ISBNs, serials, IDs, or QR codes to fill documents fast, or create scannable codes that open a document or note.",
            macHowTo: "Open Barcode Studio from Settings (⌥⌘B), then save any scanned or created code straight into a document or note.",
            mobileHowTo: "Open Barcode Studio from Collections (or ⋯ → Scan Barcode) and save codes directly to a document or note."
        ),
        CurioTutorialStep(
            id: "notes",
            stepNumber: 6,
            destination: .notesPreview,
            title: "Notes & Notebooks",
            summary: "Write freeform notes alongside your structured collections, and link notes directly to documents, barcodes, or web clips.",
            macHowTo: "Select Quick Notes in the sidebar (⌥⌘N) and type @ or click the link button to reference any document inline.",
            mobileHowTo: "Open Quick Notes or a Notebook in Collections and insert inline links to connect notes to your documents."
        ),
        CurioTutorialStep(
            id: "web-clips",
            stepNumber: 7,
            destination: .webClipsPreview,
            title: "Web Clips",
            summary: "Save articles, listings, or references from Safari into Curio and link them back to the documents and notes they support.",
            macHowTo: "Turn off Offline Mode in Settings → Privacy & Security to enable Web Clips, then share any page from Safari.",
            mobileHowTo: "Turn off Offline Mode in Settings → Privacy & Security to enable Web Clips, then share any page from Safari."
        ),
        CurioTutorialStep(
            id: "how-it-all-connects",
            stepNumber: 8,
            destination: .settingsAndSync,
            title: "How It All Connects",
            summary: "Collections structure your items, Notes add context, and Barcodes and Web Clips feed into both—all stored locally with biometric locks and QR sync.",
            macHowTo: "Use Settings (⌘,) to lock collections, pair devices by QR code, back up your workspace, or replay this tour in Help.",
            mobileHowTo: "Use Settings to lock collections, back up your workspace, or replay this tour in Help, and Sync to pair devices by QR code."
        )
    ]
}

// MARK: - Concise In-App Help Page FAQ Entries

public struct CurioHelpFAQItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let question: String
    public let answer: String

    public static let allItems: [CurioHelpFAQItem] = [
        CurioHelpFAQItem(
            id: "offline-mode",
            question: "How do I use online catalog auto-fill or Web Clips?",
            answer: "Offline Mode is on by default. Turn it off in Settings → Privacy & Security whenever you want live online lookups."
        ),
        CurioHelpFAQItem(
            id: "spreadsheet-sync",
            question: "How do I import or update spreadsheets without duplicates?",
            answer: "Use Settings → Spreadsheets, Import & Export. Rows match by Short ID or Title so existing items update in place."
        ),
        CurioHelpFAQItem(
            id: "locked-collections",
            question: "How do locked collections work?",
            answer: "Locked collections encrypt items on disk. Save your 28-character Decryption Key from Settings → Privacy & Security in a safe offline place."
        ),
        CurioHelpFAQItem(
            id: "device-sync",
            question: "How do I sync between Mac, iPhone, and iPad?",
            answer: "Open Sync (or Settings → Privacy & Security → Linked Devices on Mac) and scan the pairing QR code from your other device."
        ),
        CurioHelpFAQItem(
            id: "backups",
            question: "How do I back up my workspace?",
            answer: "Open Settings → Spreadsheets, Import & Export and choose Back Up Workspace to save an encrypted .curioarchive or JSON file."
        ),
        CurioHelpFAQItem(
            id: "restore-pro",
            question: "How do I restore Curio Pro on another device?",
            answer: "Open Settings → Curio Pro and choose Restore Purchase while signed into the same Apple Account."
        )
    ]
}
