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
    public static let hasSelectedConnectivityModeDefaultsKey = "curio.onboarding.hasSelectedConnectivityMode.v1"

    public static func hasSelectedConnectivityMode(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: hasSelectedConnectivityModeDefaultsKey)
    }

    public static func markConnectivityModeSelected(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: hasSelectedConnectivityModeDefaultsKey)
    }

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
                "Add \"Condition\" (Single-Select), \"Photo\" (Image), or \"Receipt\" (File / PDF) from 27 field types",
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
            problemSolvedWhy: "Fast structured entry feeds every total, table, calendar, and chart with zero extra work.",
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
            title: "One Collection, Seven Instant Views",
            mentalModelHeadline: "One collection, seven instant views.",
            problemSolvedWhy: "Totals recalculate instantly and one collection powers List, Gallery, Map, Table, Board, Calendar, and Charts.",
            bullets: [
                "Your demo collection is already filled out with photos, tags, and live totals",
                "Switch views to see Gallery cards, Table rows, and Calendar timelines automatically"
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
            problemSolvedWhy: "Keep freeform notes, checklists, and takeaways tied to the exact item.",
            bullets: [
                "Creates a Quick Note connected with a two-way [[Item]] link",
                "Every item also includes its own built-in Markdown & Checklist Page Notes canvas"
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
            problemSolvedWhy: "Print box labels or Avery QR sticker sheets to scan and jump straight back to any item or storage bin.",
            bullets: [
                "Generate a scannable Code 128 or QR label ready to print or share",
                "Map Room → Shelf → Box locations (⌥⌘L) and automate with 53 Apple Shortcuts actions"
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
            id: "device-sync",
            question: "How do I sync between Mac, iPhone, and iPad?",
            answer: "Devices signed into the same Apple Account sync automatically end-to-end encrypted via iCloud when Encrypted Sync & Clips is active. You can also pair across Local Wi-Fi or separate Apple Accounts anytime via QR code in Sync."
        ),
        CurioHelpFAQItem(
            id: "offline-mode",
            question: "How do Offline Mode, Web Clips, and Catalog Auto-Fill work?",
            answer: "Saved Web Clips and attachments remain 100% readable and searchable offline. Toggle Offline Mode in Settings → Privacy & Security anytime to enforce a strict air-gap or allow live catalog lookups and iCloud sync."
        ),
        CurioHelpFAQItem(
            id: "ai-schema-receipt",
            question: "Does Curio's AI Schema, Formula, or Receipt Scan use cloud servers?",
            answer: "Never. Describing a collection to generate fields, drafting formulas in plain English, and scanning receipts, PDFs, or shelf labels with Vision OCR all run 100% on-device with zero telemetry."
        ),
        CurioHelpFAQItem(
            id: "storage-qr-lending",
            question: "How do I map physical storage bins, track loans, or print QR box labels?",
            answer: "Open Storage, Lending & QR Box Labels (⌥⌘L on Mac or ⋯ → Storage, Lending & QR Box Labels… on iPhone/iPad) to nest Room → Shelf → Box → Item, check items out to borrowers, or export printable Avery 5160 / 5163 / 22806 QR sticker sheets."
        ),
        CurioHelpFAQItem(
            id: "locked-collections",
            question: "How do locked collections and Secret fields work?",
            answer: "Locked collections and Encrypted Password fields use AES-256-GCM on disk and stay hidden from global search, Shortcuts, and MCP until unlocked. Save your 28-character Decryption Key from Settings → Privacy & Security in a safe offline place."
        ),
        CurioHelpFAQItem(
            id: "spreadsheet-sync",
            question: "How do I import or update spreadsheets without duplicates?",
            answer: "Use Settings → Spreadsheets, Import & Export (or ⌥⌘V on Mac). Rows match by Short ID or Title so existing items update in place without creating duplicates."
        ),
        CurioHelpFAQItem(
            id: "local-mcp-server",
            question: "How do I connect Claude Desktop or Cursor to Curio on Mac?",
            answer: "Open Settings → Siri & Apple Shortcuts → Local MCP Server to turn on the 127.0.0.1 loopback server and copy your Keychain-authenticated configuration snippet. Disabled or locked collections and Secret fields are never exposed."
        ),
        CurioHelpFAQItem(
            id: "backups",
            question: "How do I back up my workspace or restore Curio Pro?",
            answer: "Export an encrypted .curioarchive or lossless JSON backup in Settings → Spreadsheets, Import & Export, and restore Curio Pro on any device signed into your Apple Account via Settings → Curio Pro → Restore Purchase."
        )
    ]
}

public enum CurioWelcomeConnectivityMode: String, CaseIterable, Identifiable, Sendable {
    case encryptedSyncAndClips
    case strictOfflineAirGap

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .encryptedSyncAndClips:
            return "Encrypted Sync & Clips"
        case .strictOfflineAirGap:
            return "Strict Offline Air-Gap"
        }
    }

    public var subtitle: String {
        switch self {
        case .encryptedSyncAndClips:
            return "Automatic E2EE Same-Apple-ID iCloud sync & Safari Web Clips."
        case .strictOfflineAirGap:
            return "Zero network packets — 100% local until enabled in Settings."
        }
    }

    public var symbolName: String {
        switch self {
        case .encryptedSyncAndClips:
            return "icloud.and.arrow.up.fill"
        case .strictOfflineAirGap:
            return "wifi.slash"
        }
    }

    public var setsOfflineModeEnabled: Bool {
        switch self {
        case .encryptedSyncAndClips:
            return false
        case .strictOfflineAirGap:
            return true
        }
    }

    public static func defaultSelection(
        isCurrentlyOffline: Bool,
        hasExplicitlySelectedBefore: Bool
    ) -> CurioWelcomeConnectivityMode {
        if hasExplicitlySelectedBefore {
            return isCurrentlyOffline ? .strictOfflineAirGap : .encryptedSyncAndClips
        }
        return .encryptedSyncAndClips
    }
}
