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
    public static let activePhaseDefaultsKey = "curio.onboarding.activePhase.v2"
    public static let activeStepRawDefaultsKey = "curio.onboarding.activeStepRaw.v2"
    public static let satisfiedStepsDefaultsKey = "curio.onboarding.satisfiedSteps.v2"
    public static let connectedTemplateIDDefaultsKey = "curio.onboarding.connectedTemplateID.v2"
    public static let connectedTemplateNameDefaultsKey = "curio.onboarding.connectedTemplateName.v2"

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
        defaults.removeObject(forKey: connectedTemplateIDDefaultsKey)
        defaults.removeObject(forKey: connectedTemplateNameDefaultsKey)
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

// MARK: - First-Open Welcome Card Microcopy (Bullet-Only, 3-8 Words Per Line, Zero Paragraphs)

public enum CurioOnboardingWelcomeCopy {
    public static let offlineTrustPill = "Offline Mode ON · Zero accounts required"
    public static let onlineTrustPill = "Local Database · Zero accounts required"
    public static let headline = "Inventory what matters. Own every number."
    public static let bullets: [String] = [
        "Replace scattered notes and fragile spreadsheets",
        "Track home items, projects, and orders",
        "See live analytics across 6 inline views",
        "100% local on Mac, iPhone, and iPad",
        "Zero cloud logins or monthly subscriptions"
    ]
    public static let primaryCTA = "Start 8-Step Live Tour"
    public static let secondaryCTA = "Explore Starter Workspace Now"

    public static var allCopyLines: [String] {
        [offlineTrustPill, headline, primaryCTA, secondaryCTA] + bullets
    }
}

// MARK: - Live In-App Guided Walkthrough

public enum CurioTutorialInteractionMode: String, Codable, Equatable, Sendable {
    /// Non-obvious structural or relational mechanic requiring a real hands-on gesture (with accessible keyboard/VoiceOver bypass).
    case handsOnRequired
    /// Visually self-explanatory stage where Next / Done is unlocked immediately and live exploration is optional.
    case guidedOverview
}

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
            return "Fields & Select Lists"
        case .documentAndFields:
            return "Items & Linked Fields"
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
    public let interactionMode: CurioTutorialInteractionMode
    public let isConnectedCreationFlow: Bool
    public let title: String
    public let problemSolvedWhy: String
    public let bullets: [String]
    public let macActionPrompt: String
    public let padActionPrompt: String
    public let phoneActionPrompt: String
    public let macShortcutBadge: String?

    /// Backwards-compatible summary string composed from crisp bullets.
    public var summary: String {
        bullets.joined(separator: " · ")
    }

    /// Backwards-compatible Mac gesture hint.
    public var macHowTo: String {
        macActionPrompt
    }

    /// Backwards-compatible iPhone/iPad gesture hint.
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
            id: "make-collection",
            stepNumber: 1,
            destination: .newCollectionPreview,
            interactionMode: .handsOnRequired,
            isConnectedCreationFlow: true,
            title: "Make a Collection",
            problemSolvedWhy: "End scattered lists and messy spreadsheets",
            bullets: [
                "Store home gear, collections, or orders",
                "Pick a template or import CSV",
                "Free up to 100 items per collection"
            ],
            macActionPrompt: "Click a template or press ⇧⌘N",
            padActionPrompt: "Tap a starter template card",
            phoneActionPrompt: "Tap a starter template row",
            macShortcutBadge: "⇧⌘N"
        ),
        CurioTutorialStep(
            id: "modify-fields",
            stepNumber: 2,
            destination: .fieldsDesignerPreview,
            interactionMode: .handsOnRequired,
            isConnectedCreationFlow: true,
            title: "Modify Fields & Lists",
            problemSolvedWhy: "Flat notes lack custom fields and dropdowns",
            bullets: [
                "Shape items with 26 field types",
                "Build reusable dropdown options in Lists",
                "Compute totals with 62 built-in formula functions"
            ],
            macActionPrompt: "Click any field or Select List",
            padActionPrompt: "Tap any field or Select List",
            phoneActionPrompt: "Tap any field or Select List",
            macShortcutBadge: "⇧⌘F"
        ),
        CurioTutorialStep(
            id: "documents",
            stepNumber: 3,
            destination: .documentAndFields,
            interactionMode: .handsOnRequired,
            title: "Add & Link Items",
            problemSolvedWhy: "Disconnected receipts, SKUs, and project details",
            bullets: [
                "Update checkboxes, ratings, and prices inline",
                "Pin important items for instant access",
                "Link items across collections via Document fields"
            ],
            macActionPrompt: "Toggle Pin, press ⌘E, or click link",
            padActionPrompt: "Tap Pin, inline field, or link",
            phoneActionPrompt: "Tap Pin, inline field, or link",
            macShortcutBadge: "⌘E"
        ),
        CurioTutorialStep(
            id: "views-and-charts",
            stepNumber: 4,
            destination: .viewsAndCharts,
            interactionMode: .handsOnRequired,
            title: "Views & Charts",
            problemSolvedWhy: "No spreadsheet formulas needed for live analytics",
            bullets: [
                "Switch instantly across 6 inline views",
                "Compare List, Gallery, Map, Table, Board, Charts",
                "Spot values, margins, and trends immediately"
            ],
            macActionPrompt: "Switch toolbar view or press ⇧⌘G",
            padActionPrompt: "Tap toolbar switcher to change view",
            phoneActionPrompt: "Tap toolbar switcher to change view",
            macShortcutBadge: "⇧⌘G"
        ),
        CurioTutorialStep(
            id: "barcode-studio",
            stepNumber: 5,
            destination: .barcodeStudioPreview,
            interactionMode: .guidedOverview,
            title: "Barcode Studio",
            problemSolvedWhy: "Typing serials, ISBNs, and SKUs wastes hours",
            bullets: [
                "Scan products, books, and order labels",
                "Auto-fill from Offline Catalog Packs fast",
                "Generate or decode 1D and QR codes"
            ],
            macActionPrompt: "Try encoder chips or press ⌥⌘B",
            padActionPrompt: "Try encoder chips or tap Next",
            phoneActionPrompt: "Try encoder chips or tap Next",
            macShortcutBadge: "⌥⌘B"
        ),
        CurioTutorialStep(
            id: "notes",
            stepNumber: 6,
            destination: .notesPreview,
            interactionMode: .handsOnRequired,
            title: "Notes & Notebooks",
            problemSolvedWhy: "Working notes drift away from structured items",
            bullets: [
                "Jot Quick Notes beside your collections",
                "Connect items with two-way [[Document]] links",
                "Organize research inside custom local Notebooks"
            ],
            macActionPrompt: "Click [[Document]] link in Quick Notes ⌥⌘N",
            padActionPrompt: "Tap [[Document]] link chip in note",
            phoneActionPrompt: "Tap [[Document]] link chip in note",
            macShortcutBadge: "⌥⌘N"
        ),
        CurioTutorialStep(
            id: "web-clips",
            stepNumber: 7,
            destination: .webClipsPreview,
            interactionMode: .guidedOverview,
            title: "Web Clips",
            problemSolvedWhy: "Saved listings and receipts vanish in tabs",
            bullets: [
                "Capture Web Clips from Safari Share Sheet",
                "Send text straight via Share to Note",
                "Offline Mode blocks unapproved network traffic"
            ],
            macActionPrompt: "Offline guard active · Click Next",
            padActionPrompt: "Offline guard active · Tap Next",
            phoneActionPrompt: "Offline guard active · Tap Next",
            macShortcutBadge: nil
        ),
        CurioTutorialStep(
            id: "how-it-all-connects",
            stepNumber: 8,
            destination: .settingsAndSync,
            interactionMode: .guidedOverview,
            title: "How It All Connects",
            problemSolvedWhy: "Cloud lock-in, data harvesting, and monthly rent",
            bullets: [
                "Lock collections with Touch ID or Face ID",
                "Pair Mac, iPhone, and iPad via QR",
                "Automate with 53 Apple Shortcuts actions"
            ],
            macActionPrompt: "Replay anytime in Settings ⌘, or ⌘?",
            padActionPrompt: "Replay anytime in Settings → Help",
            phoneActionPrompt: "Replay anytime in Settings → Help",
            macShortcutBadge: "⌘?"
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
