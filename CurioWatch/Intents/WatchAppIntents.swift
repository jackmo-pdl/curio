import AppIntents
import CurioCore
import Foundation

// MARK: - Apple Watch & Action Button AppIntents (`CurioWatch`)

/// 1. Run Top Wrist Workflow (optimized for Apple Watch Ultra Action Button & Siri).
public struct WatchRunPrimaryWorkflowIntent: AppIntent {
    public static let title: LocalizedStringResource = "Run Wrist Workflow"
    public static let description = IntentDescription(
        "Executes your top pinned Curio wrist workflow button (log item, increment counter, toggle habit, or start timer).",
        categoryName: "Watch Workflows"
    )

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = WatchWorkspaceStore.shared
        guard let preset = store.workflows.sorted(by: { $0.sortOrder < $1.sortOrder }).first else {
            return .result(dialog: "No wrist workflow buttons are configured in Curio yet.")
        }
        let sample = preset.stampSensorsOnExecute
            ? await WatchHealthAndSensorService.shared.captureLiveContextualSample()
            : nil
        store.triggerWorkflow(preset, sensorSample: sample)
        return .result(dialog: IntentDialog(stringLiteral: "Ran \(preset.title) in Curio."))
    }
}

/// 2. Start or Toggle Curio Stopwatch (Action Button `StartWorkout` / Productivity Shortcut).
public struct WatchToggleStopwatchIntent: AppIntent {
    public static let title: LocalizedStringResource = "Start or Pause Curio Stopwatch"
    public static let description = IntentDescription(
        "Starts a new Curio duration stopwatch on Apple Watch, or pauses/resumes the active session.",
        categoryName: "Timers"
    )
    public static let openAppWhenRun: Bool = true

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = WatchWorkspaceStore.shared
        if let active = store.activeStopwatch {
            store.togglePauseActiveStopwatch()
            let verb = active.isRunning ? "Paused" : "Resumed"
            return .result(dialog: IntentDialog(stringLiteral: "\(verb) \(active.sessionTitle)."))
        }
        guard let targetCol = store.watchVisibleCollections.first(where: { !$0.isLocked })
            ?? store.collections.first else {
            return .result(dialog: "Open Curio on Apple Watch to create or sync a collection first.")
        }
        store.startStopwatch(in: targetCol)
        let safeName = targetCol.shortcutsDisplayTitle(useBlindAlias: CurioPrivacyPolicy.shared.useBlindShortcutAliases)
        return .result(dialog: IntentDialog(stringLiteral: "Started Curio stopwatch in \(safeName)."))
    }
}

/// 3. Quick Capture Entry from Siri / Dictation on Apple Watch.
public struct WatchQuickCaptureIntent: AppIntent {
    public static let title: LocalizedStringResource = "Quick Capture on Watch"
    public static let description = IntentDescription(
        "Adds a timestamped item to your top pinned Curio collection on Apple Watch.",
        categoryName: "Quick Capture"
    )

    @Parameter(title: "Entry Text")
    public var entryTitle: String

    public init() {}

    public init(entryTitle: String) {
        self.entryTitle = entryTitle
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = WatchWorkspaceStore.shared
        guard let targetCol = store.watchVisibleCollections.first(where: { !$0.isLocked }) else {
            return .result(dialog: "Unlock or pin an unlocked collection on Apple Watch first.")
        }
        let clean = entryTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved = clean.isEmpty ? "Wrist Note" : clean
        _ = store.quickCreateDocument(in: targetCol, title: resolved)
        let safeCol = targetCol.shortcutsDisplayTitle(useBlindAlias: CurioPrivacyPolicy.shared.useBlindShortcutAliases)
        return .result(dialog: IntentDialog(stringLiteral: "Logged to \(safeCol)."))
    }
}

public struct CurioWatchShortcutsProvider: AppShortcutsProvider {
    public static var shortcutTileColor: ShortcutTileColor { .blue }

    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: WatchRunPrimaryWorkflowIntent(),
            phrases: [
                "Run workflow in \(.applicationName)",
                "Trigger wrist button in \(.applicationName)"
            ],
            shortTitle: "Run Workflow",
            systemImageName: "bolt.circle.fill"
        )

        AppShortcut(
            intent: WatchToggleStopwatchIntent(),
            phrases: [
                "Start stopwatch in \(.applicationName)",
                "Start timer in \(.applicationName)"
            ],
            shortTitle: "Curio Stopwatch",
            systemImageName: "stopwatch.fill"
        )

        AppShortcut(
            intent: WatchQuickCaptureIntent(),
            phrases: [
                "Quick log in \(.applicationName)",
                "Capture note in \(.applicationName)"
            ],
            shortTitle: "Quick Capture",
            systemImageName: "plus.circle.fill"
        )
    }
}
