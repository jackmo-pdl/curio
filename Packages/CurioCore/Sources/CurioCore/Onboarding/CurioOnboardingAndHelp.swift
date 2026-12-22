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
    public static let activePhaseDefaultsKey = "curio.onboarding.activePhase.v3"
    public static let activeStepRawDefaultsKey = "curio.onboarding.activeStepRaw.v3"
    public static let satisfiedStepsDefaultsKey = "curio.onboarding.satisfiedSteps.v3"
    public static let tutorialCollectionIDDefaultsKey = "curio.onboarding.tutorialCollectionID.v3"
    public static let tutorialFocusDocumentIDDefaultsKey = "curio.onboarding.tutorialFocusDocID.v3"

    public static func hasCompletedTutorial(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: tutorialCompletedDefaultsKey)
    }

    public static func markTutorialCompleted(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: tutorialCompletedDefaultsKey)
        clearInFlightProgress(defaults: defaults)
    }

    public static func resetTutorialCompletion(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: tutorialCompletedDefaultsKey)
        clearInFlightProgress(defaults: defaults)
    }

    public static func clearInFlightProgress(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: activePhaseDefaultsKey)
        defaults.removeObject(forKey: activeStepRawDefaultsKey)
        defaults.removeObject(forKey: satisfiedStepsDefaultsKey)
        defaults.removeObject(forKey: tutorialCollectionIDDefaultsKey)
        defaults.removeObject(forKey: tutorialFocusDocumentIDDefaultsKey)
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

// MARK: - First-Open Welcome Card Copy

public enum CurioOnboardingWelcomeCopy {
    public static let offlineTrustPill = "Offline Mode ON · Zero accounts required"
    public static let onlineTrustPill = "Local Database · Zero accounts required"
    public static let headline = "Replace messy spreadsheets with one live database."
    public static let bullets: [String] = [
        "Build a real Sneaker Collection step by step",
        "Add custom fields, photos, and automatic value totals",
        "Switch across Condition-grouped tables, galleries, and charts",
        "Attach two-way linked notes and printable box barcodes",
        "100% local on Mac, iPhone, and iPad"
    ]
    public static let primaryCTA = "Start Interactive Tutorial"
    public static let secondaryCTA = "Skip Tutorial for Now"

    public static var allCopyLines: [String] {
        [offlineTrustPill, headline, primaryCTA, secondaryCTA] + bullets
    }
}

// MARK: - Live Real-App Guided Walkthrough Models

public enum CurioTutorialInteractionMode: String, Codable, Equatable, Sendable {
    /// Step guides the user to perform a real action in the app UI (with an accessible keyboard/VoiceOver Skip Step escape hatch).
    case handsOnRequired
    /// Step unlocks Next / Done right away while encouraging live exploration.
    case guidedOverview
}

public enum CurioTutorialDestination: String, CaseIterable, Equatable, Sendable {
    case createCollection
    case configureFieldsAndSummary
    case addSneakerDocument
    case exploreViewsAndTable
    case exploreCharts
    case linkNote
    case addBarcodeField
    case generateInventoryBarcode
}

/// Screen region where the tutorial callout card positions itself when fallback zone placement is used.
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
    var wideCalloutZone: CurioTutorialCalloutZone {
        switch self {
        case .createCollection:
            return .topLeading
        case .configureFieldsAndSummary:
            return .bottomTrailing
        case .addSneakerDocument:
            return .topTrailing
        case .exploreViewsAndTable:
            return .bottomTrailing
        case .exploreCharts:
            return .topTrailing
        case .linkNote:
            return .bottomLeading
        case .addBarcodeField:
            return .topTrailing
        case .generateInventoryBarcode:
            return .bottomLeading
        }
    }

    var widePointerEdge: CurioTutorialPointerEdge {
        switch self {
        case .createCollection:
            return .leading
        case .configureFieldsAndSummary:
            return .top
        case .addSneakerDocument:
            return .top
        case .exploreViewsAndTable:
            return .top
        case .exploreCharts:
            return .top
        case .linkNote:
            return .trailing
        case .addBarcodeField:
            return .top
        case .generateInventoryBarcode:
            return .trailing
        }
    }

    var compactCalloutZone: CurioTutorialCalloutZone {
        switch self {
        case .createCollection:
            return .bottom
        case .configureFieldsAndSummary:
            return .bottom
        case .addSneakerDocument:
            return .bottom
        case .exploreViewsAndTable:
            return .bottom
        case .exploreCharts:
            return .bottom
        case .linkNote:
            return .top
        case .addBarcodeField:
            return .bottom
        case .generateInventoryBarcode:
            return .top
        }
    }

    var compactPointerEdge: CurioTutorialPointerEdge {
        switch self {
        case .createCollection, .configureFieldsAndSummary, .addSneakerDocument, .exploreViewsAndTable, .exploreCharts, .addBarcodeField:
            return .top
        case .linkNote, .generateInventoryBarcode:
            return .bottom
        }
    }

    var focusTargetLabel: String {
        switch self {
        case .createCollection:
            return "New Collection"
        case .configureFieldsAndSummary:
            return "Fields & Summary"
        case .addSneakerDocument:
            return "New Document · $300"
        case .exploreViewsAndTable:
            return "Summary & Views"
        case .exploreCharts:
            return "Live Charts"
        case .linkNote:
            return "Linked Notes"
        case .addBarcodeField:
            return "Fields · Barcode"
        case .generateInventoryBarcode:
            return "Barcode Studio"
        }
    }
}

public struct CurioTutorialStep: Identifiable, Equatable, Sendable {
    public let id: String
    public let stepNumber: Int
    public let destination: CurioTutorialDestination
    public let interactionMode: CurioTutorialInteractionMode
    public let isConnectedCreationFlow: Bool
    public let title: String
    public let problemSolvedWhy: String
    public let bullets: [String]
    public let macActionPrompt: String
    public let padActionPrompt: String
    public let phoneActionPrompt: String
    public let macShortcutBadge: String?

    public var summary: String {
        bullets.joined(separator: " · ")
    }

    public var macHowTo: String {
        macActionPrompt
    }

    public var mobileHowTo: String {
        phoneActionPrompt
    }

    public init(
        id: String,
        stepNumber: Int,
        destination: CurioTutorialDestination,
        interactionMode: CurioTutorialInteractionMode,
        isConnectedCreationFlow: Bool = false,
        title: String,
        problemSolvedWhy: String,
        bullets: [String],
        macActionPrompt: String,
        padActionPrompt: String,
        phoneActionPrompt: String,
        macShortcutBadge: String? = nil
    ) {
        self.id = id
        self.stepNumber = stepNumber
        self.destination = destination
        self.interactionMode = interactionMode
        self.isConnectedCreationFlow = isConnectedCreationFlow
        self.title = title
        self.problemSolvedWhy = problemSolvedWhy
        self.bullets = bullets
        self.macActionPrompt = macActionPrompt
        self.padActionPrompt = padActionPrompt
        self.phoneActionPrompt = phoneActionPrompt
        self.macShortcutBadge = macShortcutBadge
    }

    public static let allSteps: [CurioTutorialStep] = [
        CurioTutorialStep(
            id: "create-sneaker-collection",
            stepNumber: 1,
            destination: .createCollection,
            interactionMode: .handsOnRequired,
            isConnectedCreationFlow: true,
            title: "Create Sneaker Collection",
            problemSolvedWhy: "Give every item a structured home instead of scattered notes or fragile sheets.",
            bullets: [
                "\"Sneaker Collection\" comes pre-filled with Model Name, Designer, and Cost",
                "Free up to 100 items per collection on Mac, iPhone, and iPad"
            ],
            macActionPrompt: "Click the glowing + button to create Sneaker Collection",
            padActionPrompt: "Tap the glowing + button to create Sneaker Collection",
            phoneActionPrompt: "Tap the glowing + button to create Sneaker Collection",
            macShortcutBadge: "⇧⌘N"
        ),
        CurioTutorialStep(
            id: "add-condition-photo-summary",
            stepNumber: 2,
            destination: .configureFieldsAndSummary,
            interactionMode: .handsOnRequired,
            isConnectedCreationFlow: true,
            title: "Add Condition, Photo & Summary",
            problemSolvedWhy: "Dropdowns prevent messy typos, photos add visuals, and summaries total value automatically.",
            bullets: [
                "Add \"Condition\" (Single-Select) and \"Photo\" (Image) from 26 field types",
                "Add a \"Total Value\" Summary to sum Cost across all sneakers"
            ],
            macActionPrompt: "Add Condition dropdown, Photo field, and Total Value summary",
            padActionPrompt: "Add Condition dropdown, Photo field, and Total Value summary",
            phoneActionPrompt: "Add Condition dropdown, Photo field, and Total Value summary",
            macShortcutBadge: "⇧⌘F"
        ),
        CurioTutorialStep(
            id: "add-third-sneaker",
            stepNumber: 3,
            destination: .addSneakerDocument,
            interactionMode: .handsOnRequired,
            title: "Add a 3rd Sneaker ($300)",
            problemSolvedWhy: "Fast structured entry feeds every total, table, and chart with zero extra work.",
            bullets: [
                "2 filled sneakers are already in your collection ($630.00 total)",
                "Click New Document — every field is pre-filled except Cost (enter 300)"
            ],
            macActionPrompt: "Click New Document, enter 300 for Cost, and click Save",
            padActionPrompt: "Tap New Document, enter 300 for Cost, and tap Save",
            phoneActionPrompt: "Tap New Document, enter 300 for Cost, and tap Save",
            macShortcutBadge: "⌘N"
        ),
        CurioTutorialStep(
            id: "summary-and-views",
            stepNumber: 4,
            destination: .exploreViewsAndTable,
            interactionMode: .handsOnRequired,
            title: "Live Summary & Condition Table",
            problemSolvedWhy: "Totals recalculate instantly and one collection powers 6 inline views.",
            bullets: [
                "Total Value automatically updated from $630.00 to $930.00",
                "Cycle views to inspect Gallery, Board, and Table grouped by Condition"
            ],
            macActionPrompt: "Switch views in the toolbar to view Table grouped by Condition",
            padActionPrompt: "Tap the toolbar View Switcher to open Table grouped by Condition",
            phoneActionPrompt: "Tap the toolbar View Switcher to open Table grouped by Condition",
            macShortcutBadge: "⇧⌘G"
        ),
        CurioTutorialStep(
            id: "view-charts",
            stepNumber: 5,
            destination: .exploreCharts,
            interactionMode: .handsOnRequired,
            title: "Explore Live Charts",
            problemSolvedWhy: "See collection spend by Condition or Designer without writing spreadsheet formulas.",
            bullets: [
                "Compare totals and counts across Bar, Donut, and Trend charts",
                "Backed by 62 built-in formula functions for deeper analytics"
            ],
            macActionPrompt: "Click the glowing Charts button to inspect your $930 breakdown",
            padActionPrompt: "Tap the glowing Charts button to inspect your $930 breakdown",
            phoneActionPrompt: "Tap the glowing Charts button to inspect your $930 breakdown",
            macShortcutBadge: nil
        ),
        CurioTutorialStep(
            id: "add-linked-note",
            stepNumber: 6,
            destination: .linkNote,
            interactionMode: .handsOnRequired,
            title: "Attach a Linked Note",
            problemSolvedWhy: "Keep sizing notes, release history, and receipts tied to the exact item.",
            bullets: [
                "Creates a Quick Note connected with a two-way [[Document]] link",
                "Jump back and forth between notes and structured sneaker records"
            ],
            macActionPrompt: "Click New Linked Note on the sneaker detail pane",
            padActionPrompt: "Tap New Linked Note on the sneaker detail pane",
            phoneActionPrompt: "Tap New Linked Note on the sneaker detail pane",
            macShortcutBadge: "⌥⌘N"
        ),
        CurioTutorialStep(
            id: "add-barcode-field",
            stepNumber: 7,
            destination: .addBarcodeField,
            interactionMode: .handsOnRequired,
            title: "Add an Inventory Barcode Field",
            problemSolvedWhy: "Evolve your database anytime as your collection or inventory grows.",
            bullets: [
                "Open Fields and add a Barcode / QR Code field to Sneaker Collection",
                "Displays scannable barcodes inside both item details and Table rows"
            ],
            macActionPrompt: "Click Fields and add a Barcode / QR Code field",
            padActionPrompt: "Tap Fields and add a Barcode / QR Code field",
            phoneActionPrompt: "Tap Fields and add a Barcode / QR Code field",
            macShortcutBadge: "⇧⌘F"
        ),
        CurioTutorialStep(
            id: "generate-shoebox-barcode",
            stepNumber: 8,
            destination: .generateInventoryBarcode,
            interactionMode: .handsOnRequired,
            title: "Generate Printable Shoebox Barcode",
            problemSolvedWhy: "Print box labels to track inventory and recognize pairs at a glance in tables.",
            bullets: [
                "Generate a scannable Code 128 label ready to print or attach",
                "Automate lookups anytime with 53 Apple Shortcuts actions"
            ],
            macActionPrompt: "Click Generate Barcode on the sneaker, then click Use Barcode",
            padActionPrompt: "Tap Generate Barcode on the sneaker, then tap Use Barcode",
            phoneActionPrompt: "Tap Generate Barcode on the sneaker, then tap Use Barcode",
            macShortcutBadge: "⌥⌘B"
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
