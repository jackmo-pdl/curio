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

// MARK: - 5-Step Live In-App Guided Walkthrough

public enum CurioTutorialDestination: String, CaseIterable, Equatable, Sendable {
    case collections
    case documentAndFields
    case viewsAndCharts
    case searchAndPinned
    case settingsAndSync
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
            id: "collections",
            stepNumber: 1,
            destination: .collections,
            title: "Collections",
            summary: "Collections group related items—like books, places, subscriptions, or inventory—alongside notebooks for notes.",
            macHowTo: "Click + at the top of the sidebar (⇧⌘N) to add a collection from a template, CSV, or blank.",
            mobileHowTo: "Tap + at the top of Collections to add a collection from a template, CSV, or blank."
        ),
        CurioTutorialStep(
            id: "documents-and-fields",
            stepNumber: 2,
            destination: .documentAndFields,
            title: "Documents & Fields",
            summary: "Each document is an item in a collection, made up of fields like text, price, date, photo, link, or formula.",
            macHowTo: "Click the compose button (⌘N) to add a document, press ⌘E to edit values, or click ⋯ → Fields to edit fields.",
            mobileHowTo: "Tap the compose button to add a document, tap Edit to change values, or tap ⋯ → Fields to edit fields."
        ),
        CurioTutorialStep(
            id: "views-and-charts",
            stepNumber: 3,
            destination: .viewsAndCharts,
            title: "Views & Charts",
            summary: "View the same collection as a List, Gallery, Table, Board, Map, or Chart without changing your data.",
            macHowTo: "Use the view buttons in the toolbar to switch layouts, or click ⋯ for Summary totals and Charts.",
            mobileHowTo: "Tap the view button in the toolbar to switch layouts, or tap ⋯ for Summary totals and Charts."
        ),
        CurioTutorialStep(
            id: "search-and-pinned",
            stepNumber: 4,
            destination: .searchAndPinned,
            title: "Search & Pinned",
            summary: "Search across all unlocked collections at once, or pin key items so they stay handy in one list.",
            macHowTo: "Use the top-right search bar (⌘K) to find anything, or pin any document to keep it in Pinned.",
            mobileHowTo: "Use Search to find any item across collections, or swipe right on an item to pin it."
        ),
        CurioTutorialStep(
            id: "privacy-sync-backups",
            stepNumber: 5,
            destination: .settingsAndSync,
            title: "Privacy, Sync & Backups",
            summary: "Your data stays on your device offline by default, with biometric locks, QR device sync, and backups.",
            macHowTo: "Use Settings (⌘,) to lock collections, pair devices by QR code, export backups, or replay this tour in Help.",
            mobileHowTo: "Use Settings to lock collections, export backups, or replay this tour in Help, and Sync to pair devices by QR code."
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
