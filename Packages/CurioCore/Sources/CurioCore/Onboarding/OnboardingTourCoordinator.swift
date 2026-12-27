import Foundation
import Observation

// MARK: - Production Real-App Personalized Onboarding State Machine (`CurioCore` — Shared Across Mac, iPhone & iPad)

@MainActor
@Observable
public final class OnboardingTourCoordinator {

    // MARK: - Tour Modes (5-Step Pre-Populated Interest Demo vs. 8-Step Full Builder)

    public enum TourMode: String, Codable, Equatable, Sendable {
        /// Primary user-facing walkthrough: opens a pre-populated collection tailored to the user's chosen
        /// `CurioOnboardingInterest` so they never face an empty database, then walks through 5 interactive beats.
        case prepopulatedInterestDemo = "prepopulated_interest_demo"
        /// Full 8-step builder track starting from collection creation (`startTour(at: .makeCollection)`).
        case fullBuilderFlow = "full_builder_flow"
    }

    public static let prepopulatedDemoTrackSteps: [Step] = [
        .cycleViews,
        .addThirdDocument,
        .viewCharts,
        .addLinkedNote,
        .generateBarcode
    ]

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

        public var shortMilestoneLabel: String {
            switch self {
            case .makeCollection:
                return "Create"
            case .configureFieldsAndSummary:
                return "Fields"
            case .cycleViews:
                return "Views"
            case .addThirdDocument:
                return "Add Item"
            case .viewCharts:
                return "Charts"
            case .addLinkedNote:
                return "[[Note]]"
            case .addBarcodeField:
                return "Barcode Field"
            case .generateBarcode:
                return "Barcode"
            }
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

    /// Fine-grained checklist progress inside Step 2 (`Add Condition, Photo & Summary`) in full builder mode.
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
    public private(set) var tourMode: TourMode = .fullBuilderFlow
    public private(set) var selectedInterest: CurioOnboardingInterest = .collecting
    public private(set) var satisfiedSteps: Set<Step> = []
    public private(set) var tutorialCollectionID: UUID?
    public private(set) var tutorialFocusDocumentID: UUID?
    public private(set) var demoNoteIDs: Set<UUID> = []
    public private(set) var isCompletionHandoffPresented: Bool = false
    public private(set) var completedDemoCollectionID: UUID?
    public private(set) var completedDemoNoteIDs: Set<UUID> = []
    public private(set) var schemaProgress: SchemaSetupProgress = SchemaSetupProgress()
    public private(set) var visitedViewModes: Set<String> = []
    public private(set) var didOpenChartsOnStep: Bool = false
    public private(set) var didCreateLinkedNoteOnStep: Bool = false
    public private(set) var didGenerateBarcodeOnStep: Bool = false
    public private(set) var lastPayoffFeedback: String?
    public private(set) var triggerSatisfactionRevision: Int = 0
    public private(set) var summaryPulseRevision: Int = 0

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored public var onStepChanged: (@MainActor (Step?) -> Void)?
    @ObservationIgnored public var onTourFinished: (@MainActor () -> Void)?

    // MARK: - Initialization & Progress Restoration

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.selectedInterest = CurioOnboardingState.selectedInterest(defaults: defaults)
        restorePersistedInFlightState()
    }

    private func restorePersistedInFlightState() {
        guard !CurioOnboardingState.hasCompletedTutorial(defaults: defaults) else {
            return
        }
        if let modeRaw = defaults.string(forKey: CurioOnboardingState.tourModeDefaultsKey),
           let parsedMode = TourMode(rawValue: modeRaw) {
            tourMode = parsedMode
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
        if let noteStrings = defaults.array(forKey: CurioOnboardingState.demoNoteIDsDefaultsKey) as? [String] {
            demoNoteIDs = Set(noteStrings.compactMap(UUID.init(uuidString:)))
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
        defaults.set(tourMode.rawValue, forKey: CurioOnboardingState.tourModeDefaultsKey)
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
        if !demoNoteIDs.isEmpty {
            defaults.set(demoNoteIDs.map(\.uuidString).sorted(), forKey: CurioOnboardingState.demoNoteIDsDefaultsKey)
        } else {
            defaults.removeObject(forKey: CurioOnboardingState.demoNoteIDsDefaultsKey)
        }
    }

    // MARK: - Interest Personalization & Track Metrics

    public func selectInterest(_ interest: CurioOnboardingInterest) {
        selectedInterest = interest
        CurioOnboardingState.saveSelectedInterest(interest, defaults: defaults)
    }

    public var activeInterestBlueprint: OnboardingInterestBlueprint {
        selectedInterest.blueprint
    }

    public var activeTrackSteps: [Step] {
        switch tourMode {
        case .prepopulatedInterestDemo:
            return Self.prepopulatedDemoTrackSteps
        case .fullBuilderFlow:
            return Step.allCases
        }
    }

    public var displayTotalSteps: Int {
        activeTrackSteps.count
    }

    public var displayStepNumber: Int {
        guard let current = activeStep else { return 1 }
        if let trackIndex = activeTrackSteps.firstIndex(of: current) {
            return trackIndex + 1
        }
        return current.stepNumber
    }

    public func nextTrackStep(after step: Step) -> Step? {
        let track = activeTrackSteps
        if let idx = track.firstIndex(of: step) {
            let nextIdx = idx + 1
            return nextIdx < track.count ? track[nextIdx] : nil
        }
        return step.next
    }

    public func previousTrackStep(before step: Step) -> Step? {
        let track = activeTrackSteps
        if let idx = track.firstIndex(of: step) {
            let prevIdx = idx - 1
            return prevIdx >= 0 ? track[prevIdx] : nil
        }
        return step.previous
    }

    public var nextStepInActiveTrack: Step? {
        guard let current = activeStep else { return nil }
        return nextTrackStep(after: current)
    }

    public var previousStepInActiveTrack: Step? {
        guard let current = activeStep else { return nil }
        return previousTrackStep(before: current)
    }

    public var isOnFinalTrackStep: Bool {
        guard let current = activeStep else { return false }
        return nextTrackStep(after: current) == nil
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
        phase != .inactive || isCompletionHandoffPresented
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

    public var didSkipInteractiveWalkthrough: Bool {
        CurioOnboardingState.didSkipInteractiveWalkthrough(defaults: defaults)
    }

    public func markGettingStartedOpened() {
        defaults.set(false, forKey: CurioOnboardingState.didSkipWalkthroughDefaultsKey)
    }

    public var progressFraction: Double {
        guard activeStep != nil else { return 0 }
        return Double(displayStepNumber) / Double(max(1, displayTotalSteps))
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

        isCompletionHandoffPresented = false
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
        isCompletionHandoffPresented = false
        lastPayoffFeedback = nil
        phase = .welcome
        persistInFlightState()
    }

    /// Starts the pre-populated 5-step interactive walkthrough on an already filled-out demo collection tailored to `interest`.
    public func startPrepopulatedInterestDemo(
        interest: CurioOnboardingInterest,
        collectionID: UUID,
        focusDocumentID: UUID?,
        starterNoteID: UUID? = nil
    ) {
        selectInterest(interest)
        resetTransientStepProgress()
        tourMode = .prepopulatedInterestDemo
        isCompletionHandoffPresented = false
        tutorialCollectionID = collectionID
        tutorialFocusDocumentID = focusDocumentID
        if let starterNoteID {
            demoNoteIDs.insert(starterNoteID)
        }
        satisfiedSteps = [.makeCollection, .configureFieldsAndSummary, .addBarcodeField]
        schemaProgress = SchemaSetupProgress(hasConditionDropdown: true, hasPhotoField: true, hasCostSummary: true)
        let firstStep = Self.prepopulatedDemoTrackSteps.first ?? .cycleViews
        phase = .step(firstStep)
        defaults.set(false, forKey: CurioOnboardingState.didSkipWalkthroughDefaultsKey)
        persistInFlightState()
        onStepChanged?(firstStep)
    }

    public func startTour(at initialStep: Step = .makeCollection) {
        if initialStep == .makeCollection {
            resetTransientStepProgress()
            tourMode = .fullBuilderFlow
        }
        isCompletionHandoffPresented = false
        lastPayoffFeedback = nil
        phase = .step(initialStep)
        defaults.set(false, forKey: CurioOnboardingState.didSkipWalkthroughDefaultsKey)
        persistInFlightState()
        onStepChanged?(initialStep)
    }

    public func replayFromHelp() {
        resetTransientStepProgress()
        tourMode = .fullBuilderFlow
        isCompletionHandoffPresented = false
        phase = .step(.makeCollection)
        persistInFlightState()
        onStepChanged?(.makeCollection)
    }

    private func resetTransientStepProgress() {
        satisfiedSteps.removeAll()
        tutorialCollectionID = nil
        tutorialFocusDocumentID = nil
        demoNoteIDs.removeAll()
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

    public func registerDemoNoteID(_ id: UUID) {
        demoNoteIDs.insert(id)
        persistInFlightState()
    }

    public func syncSchemaProgress(_ progress: SchemaSetupProgress) {
        schemaProgress = progress
    }

    public func skip() {
        if phase == .welcome {
            defaults.set(true, forKey: CurioOnboardingState.didSkipWalkthroughDefaultsKey)
        }
        finishAndPersistCompletion(presentHandoff: false)
    }

    public func dismissTour() {
        skip()
    }

    public func exploreStarterWorkspaceNow() {
        defaults.set(true, forKey: CurioOnboardingState.didSkipWalkthroughDefaultsKey)
        finishAndPersistCompletion(presentHandoff: false)
    }

    public func presentCompletionHandoffAndFinish() {
        defaults.set(false, forKey: CurioOnboardingState.didSkipWalkthroughDefaultsKey)
        finishAndPersistCompletion(presentHandoff: tourMode == .prepopulatedInterestDemo && tutorialCollectionID != nil)
    }

    public func dismissCompletionHandoff() {
        isCompletionHandoffPresented = false
        completedDemoCollectionID = nil
        completedDemoNoteIDs.removeAll()
    }

    public func finishAndPersistCompletion(presentHandoff: Bool = false) {
        let wasStepActive = isTourActive
        let capturedColID = tutorialCollectionID
        let capturedNotes = demoNoteIDs
        phase = .inactive
        lastPayoffFeedback = nil
        if presentHandoff, let capturedColID {
            completedDemoCollectionID = capturedColID
            completedDemoNoteIDs = capturedNotes
            isCompletionHandoffPresented = true
        } else {
            isCompletionHandoffPresented = false
            completedDemoCollectionID = nil
            completedDemoNoteIDs.removeAll()
        }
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
        guard let current = activeStep, let prev = previousTrackStep(before: current) else { return }
        setStep(prev)
    }

    @discardableResult
    public func advanceIfAllowed() -> Bool {
        guard let current = activeStep else { return false }
        guard canManuallyAdvance else { return false }
        if let next = nextTrackStep(after: current) {
            setStep(next)
        } else {
            finishAndPersistCompletion(presentHandoff: false)
        }
        return true
    }

    public func bypassCurrentHandsOnStep() {
        guard let current = activeStep else { return }
        satisfiedSteps.insert(current)
        if let next = nextTrackStep(after: current) {
            setStep(next)
        } else {
            finishAndPersistCompletion(presentHandoff: tourMode == .prepopulatedInterestDemo && tutorialCollectionID != nil)
        }
    }

    // MARK: - Real Workspace Event Completion Engine

    @discardableResult
    public func handleWorkspaceEvent(_ event: WorkspaceEvent) -> Bool {
        guard let current = activeStep else { return false }
        let bp = activeInterestBlueprint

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
                    payoff: "Starter \(bp.itemPluralName) loaded"
                )
            }
            if progress != previous {
                triggerSatisfactionRevision &+= 1
                if progress.hasConditionDropdown && !previous.hasConditionDropdown {
                    lastPayoffFeedback = "\(bp.categoryFieldName) dropdown saved (1/3) — add Image next"
                } else if progress.hasPhotoField && !previous.hasPhotoField {
                    lastPayoffFeedback = "\(bp.photoFieldName) field saved (2/3) — add \(bp.summaryTotalTitle) summary next"
                }
                persistInFlightState()
                return true
            }
            return false

        case (.addThirdDocument, .thirdDocumentSaved(let docID, let enteredCost)):
            tutorialFocusDocumentID = docID
            summaryPulseRevision &+= 1
            let payoffText: String = {
                if tourMode == .prepopulatedInterestDemo {
                    if let enteredCost, enteredCost > 0 {
                        return "Added \(bp.interactiveDraftItem.title) — \(bp.summaryTotalTitle) jumped to \(bp.formattedAfterAddTotal)!"
                    }
                    return "New \(bp.itemSingularName) saved — \(bp.summaryTotalTitle) updated live!"
                }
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
                lastPayoffFeedback = "Table grouped by \(bp.categoryFieldName)! Try Gallery/Board or continue Next"
                persistInFlightState()
                return true
            } else {
                lastPayoffFeedback = "Viewing \(normalized) — switch to Table to see automatic \(bp.categoryFieldName) groups"
                persistInFlightState()
                return true
            }

        case (.viewCharts, .chartsOpened):
            didOpenChartsOnStep = true
            satisfiedSteps.insert(.viewCharts)
            lastPayoffFeedback = "Charts live! Close Charts (✕) or continue Next to link a note"
            triggerSatisfactionRevision &+= 1
            persistInFlightState()
            return true

        case (.viewCharts, .chartsClosed):
            guard didOpenChartsOnStep else { return false }
            return satisfyAndAdvance(
                step: .viewCharts,
                payoff: "Charts explored — now tie a freeform note to this \(bp.itemSingularName)"
            )

        case (.addLinkedNote, .linkedNoteCreated(let noteID, let targetDocID)):
            demoNoteIDs.insert(noteID)
            if let targetDocID {
                tutorialFocusDocumentID = targetDocID
            }
            didCreateLinkedNoteOnStep = true
            satisfiedSteps.insert(.addLinkedNote)
            lastPayoffFeedback = "Linked note created! Follow the [[\(bp.itemSingularName.capitalized)]] chip or continue Next"
            triggerSatisfactionRevision &+= 1
            persistInFlightState()
            return true

        case (.addLinkedNote, .noteBacklinkFollowed(let targetDocID)):
            tutorialFocusDocumentID = targetDocID
            return satisfyAndAdvance(
                step: .addLinkedNote,
                payoff: "Returned via two-way [[Link]]"
            )

        case (.addBarcodeField, .barcodeFieldAdded(_, let fieldName)):
            return satisfyAndAdvance(
                step: .addBarcodeField,
                payoff: "\(fieldName) field added — ready to generate scannable labels"
            )

        case (.generateBarcode, .barcodeGeneratedForDocument(let docID, let payload)):
            tutorialFocusDocumentID = docID
            didGenerateBarcodeOnStep = true
            satisfiedSteps.insert(.generateBarcode)
            lastPayoffFeedback = "\(bp.barcodeFieldName) \(payload) attached in details & Table! Ready to Finish"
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
        if let next = nextTrackStep(after: currentOrFallback(step)) {
            phase = .step(next)
            lastPayoffFeedback = payoff
            persistInFlightState()
            onStepChanged?(next)
        } else {
            finishAndPersistCompletion(presentHandoff: tourMode == .prepopulatedInterestDemo && tutorialCollectionID != nil)
        }
        return true
    }

    private func currentOrFallback(_ step: Step) -> Step {
        activeStep ?? step
    }
}
