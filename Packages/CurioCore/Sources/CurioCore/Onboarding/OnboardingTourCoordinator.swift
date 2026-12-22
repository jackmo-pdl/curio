import Foundation
import Observation

// MARK: - Production Real-App Sneaker Onboarding State Machine (`CurioCore` — Shared Across Mac, iPhone & iPad)

@MainActor
@Observable
public final class OnboardingTourCoordinator {

    // MARK: - Strongly Typed Tour Steps & Phases

    public enum Step: Int, CaseIterable, Codable, Identifiable, Sendable {
        case makeCollection = 0
        case configureFieldsAndSummary = 1
        case addThirdDocument = 2
        case cycleViews = 3
        case viewCharts = 4
        case addLinkedNote = 5
        case addBarcodeField = 6
        case generateBarcode = 7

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

    /// Fine-grained checklist progress inside Step 2 (`Add Condition, Photo & Summary`).
    public struct SchemaSetupProgress: Equatable, Sendable {
        public var hasConditionDropdown: Bool
        public var hasPhotoField: Bool
        public var hasCostSummary: Bool

        public init(
            hasConditionDropdown: Bool = false,
            hasPhotoField: Bool = false,
            hasCostSummary: Bool = false
        ) {
            self.hasConditionDropdown = hasConditionDropdown
            self.hasPhotoField = hasPhotoField
            self.hasCostSummary = hasCostSummary
        }

        public var completedCount: Int {
            (hasConditionDropdown ? 1 : 0)
                + (hasPhotoField ? 1 : 0)
                + (hasCostSummary ? 1 : 0)
        }

        public var isAllComplete: Bool {
            hasConditionDropdown && hasPhotoField && hasCostSummary
        }
    }

    // MARK: - Real Workspace Events

    public enum WorkspaceEvent: Equatable, Sendable {
        case collectionCreated(collectionID: UUID, name: String)
        case schemaProgressUpdated(SchemaSetupProgress)
        case thirdDocumentSaved(documentID: UUID, enteredCost: Decimal?)
        case inlineViewSwitched(viewName: String)
        case chartsOpened
        case chartsClosed
        case linkedNoteCreated(noteID: UUID, targetDocumentID: UUID?)
        case noteBacklinkFollowed(targetDocumentID: UUID)
        case barcodeFieldAdded(fieldID: UUID, fieldName: String)
        case barcodeGeneratedForDocument(documentID: UUID, payload: String)
    }

    // MARK: - Observable State

    public private(set) var phase: Phase = .inactive
    public private(set) var satisfiedSteps: Set<Step> = []
    public private(set) var tutorialCollectionID: UUID?
    public private(set) var tutorialFocusDocumentID: UUID?
    public private(set) var schemaProgress: SchemaSetupProgress = SchemaSetupProgress()
    public private(set) var visitedViewModes: Set<String> = []
    public private(set) var didOpenChartsOnStep: Bool = false
    public private(set) var didCreateLinkedNoteOnStep: Bool = false
    public private(set) var didGenerateBarcodeOnStep: Bool = false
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
        if let colStr = defaults.string(forKey: CurioOnboardingState.tutorialCollectionIDDefaultsKey),
           let colUUID = UUID(uuidString: colStr) {
            tutorialCollectionID = colUUID
        }
        if let docStr = defaults.string(forKey: CurioOnboardingState.tutorialFocusDocumentIDDefaultsKey),
           let docUUID = UUID(uuidString: docStr) {
            tutorialFocusDocumentID = docUUID
        }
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
        if let tutorialCollectionID {
            defaults.set(tutorialCollectionID.uuidString, forKey: CurioOnboardingState.tutorialCollectionIDDefaultsKey)
        } else {
            defaults.removeObject(forKey: CurioOnboardingState.tutorialCollectionIDDefaultsKey)
        }
        if let tutorialFocusDocumentID {
            defaults.set(tutorialFocusDocumentID.uuidString, forKey: CurioOnboardingState.tutorialFocusDocumentIDDefaultsKey)
        } else {
            defaults.removeObject(forKey: CurioOnboardingState.tutorialFocusDocumentIDDefaultsKey)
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

    /// Expected next `FieldKind` when `Fields` is open during the guided flow.
    public var expectedFieldKindToAdd: FieldKind? {
        switch activeStep {
        case .configureFieldsAndSummary:
            if !schemaProgress.hasConditionDropdown {
                return .select
            }
            if !schemaProgress.hasPhotoField {
                return .image
            }
            return nil
        case .addBarcodeField:
            return .barcode
        default:
            return nil
        }
    }

    public var needsSummarySetupInStep2: Bool {
        activeStep == .configureFieldsAndSummary
            && schemaProgress.hasConditionDropdown
            && schemaProgress.hasPhotoField
            && !schemaProgress.hasCostSummary
    }

    // MARK: - Lifecycle Actions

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

    public func startTour(at initialStep: Step = .makeCollection) {
        if initialStep == .makeCollection {
            resetTransientStepProgress()
        }
        lastPayoffFeedback = nil
        phase = .step(initialStep)
        persistInFlightState()
        onStepChanged?(initialStep)
    }

    public func replayFromHelp() {
        resetTransientStepProgress()
        phase = .step(.makeCollection)
        persistInFlightState()
        onStepChanged?(.makeCollection)
    }

    private func resetTransientStepProgress() {
        satisfiedSteps.removeAll()
        tutorialCollectionID = nil
        tutorialFocusDocumentID = nil
        schemaProgress = SchemaSetupProgress()
        visitedViewModes.removeAll()
        didOpenChartsOnStep = false
        didCreateLinkedNoteOnStep = false
        didGenerateBarcodeOnStep = false
        lastPayoffFeedback = nil
    }

    public func assignTutorialCollectionID(_ id: UUID?) {
        tutorialCollectionID = id
        persistInFlightState()
    }

    public func assignTutorialFocusDocumentID(_ id: UUID?) {
        tutorialFocusDocumentID = id
        persistInFlightState()
    }

    public func syncSchemaProgress(_ progress: SchemaSetupProgress) {
        schemaProgress = progress
    }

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
        CurioOnboardingState.markTutorialCompleted(defaults: defaults)
        if wasStepActive {
            onStepChanged?(nil)
        }
        onTourFinished?()
    }

    // MARK: - Step Navigation

    public func setStep(_ step: Step) {
        lastPayoffFeedback = nil
        if step == .cycleViews {
            visitedViewModes.removeAll()
        } else if step == .viewCharts {
            didOpenChartsOnStep = false
        } else if step == .addLinkedNote {
            didCreateLinkedNoteOnStep = false
        } else if step == .generateBarcode {
            didGenerateBarcodeOnStep = false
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

    public func bypassCurrentHandsOnStep() {
        guard let current = activeStep else { return }
        satisfiedSteps.insert(current)
        if let next = current.next {
            setStep(next)
        } else {
            finishAndPersistCompletion()
        }
    }

    // MARK: - Real Workspace Event Completion Engine

    @discardableResult
    public func handleWorkspaceEvent(_ event: WorkspaceEvent) -> Bool {
        guard let current = activeStep else { return false }

        switch (current, event) {
        case (.makeCollection, .collectionCreated(let collectionID, let name)):
            tutorialCollectionID = collectionID
            schemaProgress = SchemaSetupProgress()
            return satisfyAndAdvance(
                step: .makeCollection,
                payoff: "\(name) created with preset fields"
            )

        case (.configureFieldsAndSummary, .schemaProgressUpdated(let progress)):
            let previous = schemaProgress
            schemaProgress = progress
            if progress.isAllComplete {
                return satisfyAndAdvance(
                    step: .configureFieldsAndSummary,
                    payoff: "2 sneakers loaded ($630.00 total)"
                )
            }
            if progress != previous {
                triggerSatisfactionRevision &+= 1
                if progress.hasConditionDropdown && !previous.hasConditionDropdown {
                    lastPayoffFeedback = "Condition dropdown saved (1/3) — add Image next"
                } else if progress.hasPhotoField && !previous.hasPhotoField {
                    lastPayoffFeedback = "Photo field saved (2/3) — add Total Value summary next"
                }
                persistInFlightState()
                return true
            }
            return false

        case (.addThirdDocument, .thirdDocumentSaved(let docID, let enteredCost)):
            tutorialFocusDocumentID = docID
            let payoffText: String = {
                if let enteredCost, enteredCost > 0 {
                    return "Added $300 sneaker — Total Value updated to $930.00!"
                }
                return "3rd sneaker added — Total Value updated!"
            }()
            return satisfyAndAdvance(
                step: .addThirdDocument,
                payoff: payoffText
            )

        case (.cycleViews, .inlineViewSwitched(let viewName)):
            let normalized = viewName.trimmingCharacters(in: .whitespacesAndNewlines)
            visitedViewModes.insert(normalized)
            triggerSatisfactionRevision &+= 1
            if normalized.caseInsensitiveCompare("Table") == .orderedSame
                || visitedViewModes.contains(where: { $0.caseInsensitiveCompare("Table") == .orderedSame }) {
                satisfiedSteps.insert(.cycleViews)
                lastPayoffFeedback = "Table grouped by Condition! Try Gallery/Board or click Next"
                persistInFlightState()
                return true
            } else {
                lastPayoffFeedback = "Viewing \(normalized) — now switch to Table (grouped by Condition)"
                persistInFlightState()
                return true
            }

        case (.viewCharts, .chartsOpened):
            didOpenChartsOnStep = true
            satisfiedSteps.insert(.viewCharts)
            lastPayoffFeedback = "Charts live! Close Charts (✕) or click Next to link a note"
            triggerSatisfactionRevision &+= 1
            persistInFlightState()
            return true

        case (.viewCharts, .chartsClosed):
            guard didOpenChartsOnStep else { return false }
            return satisfyAndAdvance(
                step: .viewCharts,
                payoff: "Charts explored — now attach a linked note"
            )

        case (.addLinkedNote, .linkedNoteCreated(_, let targetDocID)):
            if let targetDocID {
                tutorialFocusDocumentID = targetDocID
            }
            didCreateLinkedNoteOnStep = true
            satisfiedSteps.insert(.addLinkedNote)
            lastPayoffFeedback = "Linked note created! Click [[Sneaker]] chip or Next"
            triggerSatisfactionRevision &+= 1
            persistInFlightState()
            return true

        case (.addLinkedNote, .noteBacklinkFollowed(let targetDocID)):
            tutorialFocusDocumentID = targetDocID
            return satisfyAndAdvance(
                step: .addLinkedNote,
                payoff: "Returned via [[Document]] link"
            )

        case (.addBarcodeField, .barcodeFieldAdded(_, let fieldName)):
            return satisfyAndAdvance(
                step: .addBarcodeField,
                payoff: "\(fieldName) field added — ready to generate shoebox labels"
            )

        case (.generateBarcode, .barcodeGeneratedForDocument(let docID, let payload)):
            tutorialFocusDocumentID = docID
            didGenerateBarcodeOnStep = true
            satisfiedSteps.insert(.generateBarcode)
            lastPayoffFeedback = "Barcode \(payload) attached in field & table! Click Finish"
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
