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
    public static let tutorialCompletedDefaultsKey = "curio.onboarding.tutorialCompleted.v9"
    public static let activePhaseDefaultsKey = "curio.onboarding.activePhase.v9"
    public static let activeStepRawDefaultsKey = "curio.onboarding.activeStepRaw.v9"
    public static let satisfiedStepsDefaultsKey = "curio.onboarding.satisfiedSteps.v9"
    public static let tutorialCollectionIDDefaultsKey = "curio.onboarding.tutorialCollectionID.v9"
    public static let tutorialFocusDocumentIDDefaultsKey = "curio.onboarding.tutorialFocusDocID.v9"
    public static let selectedInterestDefaultsKey = "curio.onboarding.selectedInterest.v9"
    public static let tourModeDefaultsKey = "curio.onboarding.tourMode.v9"
    public static let didSkipWalkthroughDefaultsKey = "curio.onboarding.didSkipWalkthrough.v9"
    public static let demoNoteIDsDefaultsKey = "curio.onboarding.demoNoteIDs.v9"
    public static let activeSampleCollectionIDDefaultsKey = "curio.onboarding.activeSampleColID.v9"
    public static let activeSampleNoteIDDefaultsKey = "curio.onboarding.activeSampleNoteID.v9"
    public static let preSavedTutorialGuidesInstalledDefaultsKey = "curio.onboarding.preSavedTutorialGuidesInstalled.v1"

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
        defaults.removeObject(forKey: tourModeDefaultsKey)
        defaults.removeObject(forKey: demoNoteIDsDefaultsKey)
        // Purge any legacy v3/v4/v5/v6/v7/v8 in-flight tour keys on physical devices
        for suffix in ["v3", "v4", "v5", "v6", "v7", "v8"] {
            defaults.removeObject(forKey: "curio.onboarding.activePhase.\(suffix)")
            defaults.removeObject(forKey: "curio.onboarding.activeStepRaw.\(suffix)")
            defaults.removeObject(forKey: "curio.onboarding.satisfiedSteps.\(suffix)")
            defaults.removeObject(forKey: "curio.onboarding.tutorialCollectionID.\(suffix)")
            defaults.removeObject(forKey: "curio.onboarding.tutorialFocusDocID.\(suffix)")
        }
    }

    public static func selectedInterest(defaults: UserDefaults = .standard) -> CurioOnboardingInterest {
        if let raw = defaults.string(forKey: selectedInterestDefaultsKey),
           let parsed = CurioOnboardingInterest(rawValue: raw) {
            return parsed
        }
        return .collecting
    }

    public static func saveSelectedInterest(_ interest: CurioOnboardingInterest, defaults: UserDefaults = .standard) {
        defaults.set(interest.rawValue, forKey: selectedInterestDefaultsKey)
    }

    public static func didSkipInteractiveWalkthrough(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: didSkipWalkthroughDefaultsKey)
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

// MARK: - First-Open Welcome & Interest Personalization Copy

public enum CurioOnboardingWelcomeCopy {
    public static let offlineTrustPill = "100% Local & Private — No Account Required"
    public static let onlineTrustPill = "Local-First Workspace — No Account Required"
    public static let headline = "What would you like to organize first?"
    public static let subtitle = "Choose an interest to try an interactive, pre-filled collection—no blank spreadsheets."
    public static let bullets: [String] = [
        "Starts pre-filled with realistic items, photos, and automatic totals",
        "Switch across grouped Tables, Galleries, Charts, Barcodes, and [[Notes]]",
        "100% private on Mac, iPhone, and iPad—free up to 100 items per collection"
    ]
    public static let primaryCTA = "Explore Interactive Demo"
    public static let secondaryCTA = "Skip — Jump Straight In"

    public static var allCopyLines: [String] {
        [offlineTrustPill, headline, subtitle, primaryCTA, secondaryCTA] + bullets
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
            return "Collection"
        case .configureFieldsAndSummary:
            return "Fields & Summary"
        case .addSneakerDocument:
            return "Add Sneaker"
        case .exploreViewsAndTable:
            return "Summary & Views"
        case .exploreCharts:
            return "Live Charts"
        case .linkNote:
            return "Linked Notes"
        case .addBarcodeField:
            return "Barcode Field"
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
    public let mentalModelHeadline: String
    public let problemSolvedWhy: String
    public let bullets: [String]
    public let macActionPrompt: String
    public let padActionPrompt: String
    public let phoneActionPrompt: String
    public let macShortcutBadge: String?

    public var summary: String {
        bullets.joined(separator: " — ")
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
        mentalModelHeadline: String = "",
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
        self.mentalModelHeadline = mentalModelHeadline.isEmpty ? title : mentalModelHeadline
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
            mentalModelHeadline: "Start with a structured home.",
            problemSolvedWhy: "Give every item a structured home instead of scattered notes or fragile sheets.",
            bullets: [
                "\"Sneaker Collection\" comes pre-filled with Model Name, Designer, and Cost",
                "Free up to 100 items per collection on Mac, iPhone, and iPad"
            ],
            macActionPrompt: "Click + to create your collection",
            padActionPrompt: "Tap + to create your collection",
            phoneActionPrompt: "Tap + to create your collection",
            macShortcutBadge: "⇧⌘N"
        ),
        CurioTutorialStep(
            id: "add-condition-photo-summary",
            stepNumber: 2,
            destination: .configureFieldsAndSummary,
            interactionMode: .handsOnRequired,
            isConnectedCreationFlow: true,
            title: "Add Condition, Photo & Summary",
            mentalModelHeadline: "Track details, not walls of text.",
            problemSolvedWhy: "Dropdowns prevent messy typos, photos add visuals, and summaries total value automatically.",
            bullets: [
                "Add \"Condition\" (Single-Select) and \"Photo\" (Image) from 26 field types",
                "Add a \"Total Value\" Summary to sum Cost across all sneakers"
            ],
            macActionPrompt: "Add status tags, cover photos, and automatic value totals",
            padActionPrompt: "Add status tags, cover photos, and automatic value totals",
            phoneActionPrompt: "Add status tags, cover photos, and automatic value totals",
            macShortcutBadge: "⇧⌘F"
        ),
        CurioTutorialStep(
            id: "add-third-sneaker",
            stepNumber: 3,
            destination: .addSneakerDocument,
            interactionMode: .handsOnRequired,
            title: "Add an Item & Watch Totals Update",
            mentalModelHeadline: "Add once—totals update live.",
            problemSolvedWhy: "Fast structured entry feeds every total, table, and chart with zero extra work.",
            bullets: [
                "Starter items are already filled in your collection",
                "Add one item to watch your live summary recalculate instantly"
            ],
            macActionPrompt: "Click + to add an item",
            padActionPrompt: "Tap + to add an item",
            phoneActionPrompt: "Tap + to add an item",
            macShortcutBadge: "⌘N"
        ),
        CurioTutorialStep(
            id: "summary-and-views",
            stepNumber: 4,
            destination: .exploreViewsAndTable,
            interactionMode: .handsOnRequired,
            title: "One Collection, Six Instant Views",
            mentalModelHeadline: "One collection, six instant views.",
            problemSolvedWhy: "Totals recalculate instantly and one collection powers 6 inline views.",
            bullets: [
                "Your demo collection is already filled out with photos, tags, and live totals",
                "Switch views to see Gallery cards and Table rows grouped automatically"
            ],
            macActionPrompt: "Click View Switcher and choose Table",
            padActionPrompt: "Tap View Switcher and choose Table",
            phoneActionPrompt: "Tap View Switcher and choose Table",
            macShortcutBadge: "⇧⌘G"
        ),
        CurioTutorialStep(
            id: "view-charts",
            stepNumber: 5,
            destination: .exploreCharts,
            interactionMode: .handsOnRequired,
            title: "Explore Live Charts",
            mentalModelHeadline: "Spot patterns with zero formulas.",
            problemSolvedWhy: "See collection spend by category or status without writing spreadsheet formulas.",
            bullets: [
                "Compare totals and counts across Bar, Donut, and Trend charts",
                "Backed by 62 built-in formula functions for deeper analytics"
            ],
            macActionPrompt: "Click Charts to inspect your live breakdown",
            padActionPrompt: "Tap Charts to inspect your live breakdown",
            phoneActionPrompt: "Tap Charts to inspect your live breakdown",
            macShortcutBadge: nil
        ),
        CurioTutorialStep(
            id: "add-linked-note",
            stepNumber: 6,
            destination: .linkNote,
            interactionMode: .handsOnRequired,
            title: "Attach a Linked Note",
            mentalModelHeadline: "Connect rich notes to any item.",
            problemSolvedWhy: "Keep freeform notes, history, and takeaways tied to the exact item.",
            bullets: [
                "Creates a Quick Note connected with a two-way [[Item]] link",
                "Jump back and forth between notes and structured collection items"
            ],
            macActionPrompt: "Click New Linked Note on the item detail pane",
            padActionPrompt: "Tap New Linked Note on the item detail pane",
            phoneActionPrompt: "Tap New Linked Note on the item detail pane",
            macShortcutBadge: "⌥⌘N"
        ),
        CurioTutorialStep(
            id: "add-barcode-field",
            stepNumber: 7,
            destination: .addBarcodeField,
            interactionMode: .handsOnRequired,
            title: "Add an Inventory Barcode Field",
            mentalModelHeadline: "Adapt details anytime.",
            problemSolvedWhy: "Evolve your collection anytime as your inventory or library grows.",
            bullets: [
                "Open Fields and add a Barcode / QR Code field",
                "Displays scannable codes inside both item details and Table rows"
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
            title: "Generate Printable Label or QR",
            mentalModelHeadline: "Bridge physical & digital.",
            problemSolvedWhy: "Print box labels or QR passes to scan and jump straight back to any item.",
            bullets: [
                "Generate a scannable Code 128 or QR label ready to print or share",
                "Automate lookups anytime with 53 Apple Shortcuts actions"
            ],
            macActionPrompt: "Click Generate Barcode on the item, then click Use Barcode",
            padActionPrompt: "Tap Generate Barcode on the item, then tap Use Barcode",
            phoneActionPrompt: "Tap Generate Barcode on the item, then tap Use Barcode",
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
