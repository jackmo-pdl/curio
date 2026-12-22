import Foundation
import Observation

// MARK: - Production Onboarding State Machine (`CurioCore` — Shared Across Mac, iPhone & iPad)

@MainActor
@Observable
public final class OnboardingTourCoordinator {

    // MARK: - Strongly Typed Tour Steps & Phases

    public enum Step: Int, CaseIterable, Codable, Identifiable, Sendable {
        case makeCollection = 0
        case modifyFieldsAndLists = 1
        case addAndLinkItems = 2
        case viewsAndCharts = 3
        case barcodeStudio = 4
        case notesAndNotebooks = 5
        case webClips = 6
        case howItAllConnects = 7

        public var id: Int { rawValue }

        public var stepNumber: Int { rawValue + 1 }

        public var tutorialStep: CurioTutorialStep {
            CurioTutorialStep.allSteps[rawValue]
        }

        public var destination: CurioTutorialDestination {
            tutorialStep.destination
        }

        public var interactionMode: CurioTutorialInteractionMode {
            tutorialStep.interactionMode
        }

        public var requiresHandsOnTrigger: Bool {
            interactionMode == .handsOnRequired
        }

        public var next: Step? {
            Step(rawValue: rawValue + 1)
        }

        public var previous: Step? {
            Step(rawValue: rawValue - 1)
        }
    }

    public enum Phase: Equatable, Sendable {
        case inactive
        case welcome
        case step(Step)
    }

    // MARK: - Workspace Events (Selective Hands-On Triggers + Connected Creation Flow)

    public enum WorkspaceEvent: Equatable, Sendable {
        case collectionTemplateSelected(templateID: String, templateName: String)
        case collectionCreated(collectionID: UUID, name: String)
        case fieldInspectedOrMutated(fieldName: String)
        case selectListInspectedOrMutated(listName: String)
        case itemInlineValueUpdated(itemID: UUID)
        case itemPinnedToggled(itemID: UUID, isPinned: Bool)
        case relationalDocumentLinkFollowed(targetItemID: UUID)
        case inlineViewSwitched(viewName: String)
        case barcodeStudioInteracted(detail: String)
        case noteDocumentLinkInteracted(noteID: UUID?)
        case webClipPreviewInspected
        case securityOrSyncInspected
    }

    // MARK: - Observable State

    public private(set) var phase: Phase = .inactive
    public private(set) var satisfiedSteps: Set<Step> = []
    public private(set) var connectedTemplateID: String?
    public private(set) var connectedTemplateName: String?
    public private(set) var activeSchemaTabIsLists: Bool = false
    public private(set) var lastPayoffFeedback: String?
    public private(set) var triggerSatisfactionRevision: Int = 0

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored public var onStepChanged: (@MainActor (Step?) -> Void)?
    @ObservationIgnored public var onTourFinished: (@MainActor () -> Void)?

    // MARK: - Initialization & Progress Restoration

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        restorePersistedInFlightState()
    }

    private func restorePersistedInFlightState() {
        guard !CurioOnboardingState.hasCompletedTutorial(defaults: defaults) else {
            return
        }
        if let savedRaw = defaults.array(forKey: CurioOnboardingState.satisfiedStepsDefaultsKey) as? [Int] {
            satisfiedSteps = Set(savedRaw.compactMap(Step.init(rawValue:)))
        }
        connectedTemplateID = defaults.string(forKey: CurioOnboardingState.connectedTemplateIDDefaultsKey)
        connectedTemplateName = defaults.string(forKey: CurioOnboardingState.connectedTemplateNameDefaultsKey)
    }

    private func persistInFlightState() {
        switch phase {
        case .inactive:
            defaults.removeObject(forKey: CurioOnboardingState.activePhaseDefaultsKey)
            defaults.removeObject(forKey: CurioOnboardingState.activeStepRawDefaultsKey)
        case .welcome:
            defaults.set("welcome", forKey: CurioOnboardingState.activePhaseDefaultsKey)
            defaults.removeObject(forKey: CurioOnboardingState.activeStepRawDefaultsKey)
        case .step(let step):
            defaults.set("step", forKey: CurioOnboardingState.activePhaseDefaultsKey)
            defaults.set(step.rawValue, forKey: CurioOnboardingState.activeStepRawDefaultsKey)
        }
        defaults.set(satisfiedSteps.map(\.rawValue).sorted(), forKey: CurioOnboardingState.satisfiedStepsDefaultsKey)
        if let connectedTemplateID {
            defaults.set(connectedTemplateID, forKey: CurioOnboardingState.connectedTemplateIDDefaultsKey)
        } else {
            defaults.removeObject(forKey: CurioOnboardingState.connectedTemplateIDDefaultsKey)
        }
        if let connectedTemplateName {
            defaults.set(connectedTemplateName, forKey: CurioOnboardingState.connectedTemplateNameDefaultsKey)
        } else {
            defaults.removeObject(forKey: CurioOnboardingState.connectedTemplateNameDefaultsKey)
        }
    }

    // MARK: - Derived Convenience Properties

    public var isWelcomePresented: Bool {
        phase == .welcome
    }

    public var activeStep: Step? {
        if case .step(let step) = phase {
            return step
        }
        return nil
    }

    public var isTourActive: Bool {
        activeStep != nil
    }

    public var isAnyOnboardingVisible: Bool {
        phase != .inactive
    }

    public var activeStepIndex: Int {
        activeStep?.rawValue ?? 0
    }

    public var currentTutorialStep: CurioTutorialStep? {
        activeStep?.tutorialStep
    }

    public var isCurrentStepSatisfied: Bool {
        guard let step = activeStep else { return false }
        if !step.requiresHandsOnTrigger {
            return true
        }
        return satisfiedSteps.contains(step)
    }

    public var canManuallyAdvance: Bool {
        isCurrentStepSatisfied
    }

    public var hasCompletedTutorial: Bool {
        CurioOnboardingState.hasCompletedTutorial(defaults: defaults)
    }

    public var progressFraction: Double {
        guard let step = activeStep else { return 0 }
        return Double(step.stepNumber) / Double(Step.allCases.count)
    }

    // MARK: - Lifecycle Actions

    /// Auto-presents on first launch (resuming a mid-tour step if persisted, otherwise presenting the First-Open Welcome Card).
    @discardableResult
    public func presentOnFirstLaunchIfNeeded(
        isDefaultStorageRoot: Bool,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        arguments: [String] = ProcessInfo.processInfo.arguments
    ) -> Bool {
        guard CurioOnboardingState.shouldAutoPresentOnLaunch(
            isDefaultStorageRoot: isDefaultStorageRoot,
            defaults: defaults,
            environment: environment,
            arguments: arguments
        ) else {
            return false
        }

        if defaults.string(forKey: CurioOnboardingState.activePhaseDefaultsKey) == "step",
           let raw = defaults.object(forKey: CurioOnboardingState.activeStepRawDefaultsKey) as? Int,
           let resumedStep = Step(rawValue: raw) {
            phase = .step(resumedStep)
            onStepChanged?(resumedStep)
            return true
        }

        phase = .welcome
        lastPayoffFeedback = nil
        persistInFlightState()
        return true
    }

    public func presentWelcome() {
        lastPayoffFeedback = nil
        phase = .welcome
        persistInFlightState()
    }

    /// Launches the 8-step live interactive tour from the Welcome CTA or direct invocation.
    public func startTour(at initialStep: Step = .makeCollection) {
        lastPayoffFeedback = nil
        phase = .step(initialStep)
        persistInFlightState()
        onStepChanged?(initialStep)
    }

    /// Replays the 8-step interactive tour from `Settings -> Help` (`⌘?`).
    public func replayFromHelp() {
        satisfiedSteps.removeAll()
        connectedTemplateID = nil
        connectedTemplateName = nil
        activeSchemaTabIsLists = false
        lastPayoffFeedback = nil
        phase = .step(.makeCollection)
        persistInFlightState()
        onStepChanged?(.makeCollection)
    }

    /// Immediately enters the starter workspace from the Welcome Card or skips the active tour.
    public func skip() {
        finishAndPersistCompletion()
    }

    public func dismissTour() {
        skip()
    }

    public func exploreStarterWorkspaceNow() {
        finishAndPersistCompletion()
    }

    public func finishAndPersistCompletion() {
        let wasStepActive = isTourActive
        phase = .inactive
        lastPayoffFeedback = nil
        activeSchemaTabIsLists = false
        CurioOnboardingState.markTutorialCompleted(defaults: defaults)
        if wasStepActive {
            onStepChanged?(nil)
        }
        onTourFinished?()
    }

    // MARK: - Step Navigation

    public func setStep(_ step: Step) {
        lastPayoffFeedback = nil
        if step != .modifyFieldsAndLists {
            activeSchemaTabIsLists = false
        }
        phase = .step(step)
        persistInFlightState()
        onStepChanged?(step)
    }

    public func setStepIndex(_ index: Int) {
        let clamped = min(max(0, index), Step.allCases.count - 1)
        if let step = Step(rawValue: clamped) {
            setStep(step)
        }
    }

    public func goBack() {
        guard let current = activeStep, let prev = current.previous else { return }
        setStep(prev)
    }

    /// Advances when the current step is `.guidedOverview` or its hands-on trigger has been satisfied.
    @discardableResult
    public func advanceIfAllowed() -> Bool {
        guard let current = activeStep else { return false }
        guard canManuallyAdvance else { return false }
        if let next = current.next {
            setStep(next)
        } else {
            finishAndPersistCompletion()
        }
        return true
    }

    /// Accessible keyboard / VoiceOver escape hatch to step past a hands-on prompt without trapping assistive users.
    public func bypassCurrentHandsOnStep() {
        guard let current = activeStep else { return }
        satisfiedSteps.insert(current)
        if let next = current.next {
            setStep(next)
        } else {
            finishAndPersistCompletion()
        }
    }

    public func setSchemaPreviewTab(isLists: Bool) {
        activeSchemaTabIsLists = isLists
    }

    // MARK: - Event-Driven Hands-On Completion Engine

    /// Evaluates real user interactions from `CurioCore` and workspace views against the active step's trigger rules.
    @discardableResult
    public func handleWorkspaceEvent(_ event: WorkspaceEvent) -> Bool {
        guard let current = activeStep else { return false }

        switch (current, event) {
        case (.makeCollection, .collectionTemplateSelected(let templateID, let templateName)):
            connectedTemplateID = templateID
            connectedTemplateName = templateName
            activeSchemaTabIsLists = false
            return satisfyAndAdvance(
                step: .makeCollection,
                payoff: "\(templateName) schema ready"
            )

        case (.makeCollection, .collectionCreated(_, let name)):
            connectedTemplateName = name
            activeSchemaTabIsLists = false
            return satisfyAndAdvance(
                step: .makeCollection,
                payoff: "\(name) created"
            )

        case (.modifyFieldsAndLists, .fieldInspectedOrMutated(let fieldName)):
            return satisfyAndAdvance(
                step: .modifyFieldsAndLists,
                payoff: "\(fieldName) field configured"
            )

        case (.modifyFieldsAndLists, .selectListInspectedOrMutated(let listName)):
            activeSchemaTabIsLists = true
            return satisfyAndAdvance(
                step: .modifyFieldsAndLists,
                payoff: "\(listName) dropdown ready"
            )

        case (.addAndLinkItems, .itemInlineValueUpdated):
            return satisfyAndAdvance(
                step: .addAndLinkItems,
                payoff: "Live item value updated"
            )

        case (.addAndLinkItems, .itemPinnedToggled(_, let isPinned)):
            return satisfyAndAdvance(
                step: .addAndLinkItems,
                payoff: isPinned ? "Added to Pinned items" : "Updated Pinned items"
            )

        case (.addAndLinkItems, .relationalDocumentLinkFollowed):
            return satisfyAndAdvance(
                step: .addAndLinkItems,
                payoff: "Followed linked item"
            )

        case (.viewsAndCharts, .inlineViewSwitched(let viewName)):
            return satisfyAndAdvance(
                step: .viewsAndCharts,
                payoff: "Switched to \(viewName)"
            )

        case (.barcodeStudio, .barcodeStudioInteracted(let detail)):
            satisfiedSteps.insert(.barcodeStudio)
            lastPayoffFeedback = detail
            triggerSatisfactionRevision &+= 1
            persistInFlightState()
            return true

        case (.notesAndNotebooks, .noteDocumentLinkInteracted):
            return satisfyAndAdvance(
                step: .notesAndNotebooks,
                payoff: "Connected [[Document]] link"
            )

        case (.webClips, .webClipPreviewInspected):
            satisfiedSteps.insert(.webClips)
            lastPayoffFeedback = "Offline guard verified"
            triggerSatisfactionRevision &+= 1
            persistInFlightState()
            return true

        case (.howItAllConnects, .securityOrSyncInspected):
            satisfiedSteps.insert(.howItAllConnects)
            lastPayoffFeedback = "Local security ready"
            triggerSatisfactionRevision &+= 1
            persistInFlightState()
            return true

        default:
            return false
        }
    }

    private func satisfyAndAdvance(step: Step, payoff: String) -> Bool {
        satisfiedSteps.insert(step)
        triggerSatisfactionRevision &+= 1
        if let next = step.next {
            phase = .step(next)
            lastPayoffFeedback = payoff
            persistInFlightState()
            onStepChanged?(next)
        } else {
            finishAndPersistCompletion()
        }
        return true
    }
}
