import CurioCore
import SwiftUI
import UIKit

// MARK: - iOS / iPadOS External Link & Support Email Helpers

@MainActor
enum CurioMobileHelpActions {
    static func openExternalURL(_ url: URL) {
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }

    static func openSupportEmail(store: MobileWorkspaceStore) {
        let mailto = CurioHelpResources.supportMailtoURL()
        UIApplication.shared.open(mailto, options: [:]) { opened in
            if !opened {
                Task { @MainActor in
                    copySupportEmail(store: store)
                }
            }
        }
    }

    static func copySupportEmail(store: MobileWorkspaceStore) {
        UIPasteboard.general.string = CurioHelpResources.supportEmail
        store.showToast("Copied \(CurioHelpResources.supportEmail)")
    }
}

// MARK: - iOS / iPadOS Real-App Guided Walkthrough Engine (`MobileWorkspaceStore` + `OnboardingTourCoordinator`)

extension MobileWorkspaceStore {
    internal func configureOnboardingTourCoordinator() {
        tourCoordinator.onStepChanged = { [weak self] step in
            guard let self, !self.isApplyingTutorialStepTransition else { return }
            if let step {
                self.syncWorkspaceToCoordinatorStep(step)
            }
        }
    }

    public var isOnboardingWelcomePresented: Bool {
        tourCoordinator.isWelcomePresented && !isAppLocked
    }

    public func isTutorialStepActive(_ step: OnboardingTourCoordinator.Step) -> Bool {
        isOnboardingTutorialActive && !isAppLocked && tourCoordinator.activeStep == step
    }

    public var activeTutorialDestination: CurioTutorialDestination? {
        guard isOnboardingTutorialActive, !isAppLocked else { return nil }
        if let active = tourCoordinator.activeStep {
            return active.destination
        }
        let steps = CurioTutorialStep.allSteps
        guard !steps.isEmpty else { return nil }
        let idx = min(max(0, onboardingTutorialStepIndex), steps.count - 1)
        return steps[idx].destination
    }

    public var hasActiveTutorialGuidedModalSheet: Bool {
        guard isOnboardingTutorialActive else { return false }
        return activeTutorialModalSheetCount > 0
            || tutorialPresentedFieldsCollectionID != nil
            || tutorialPresentedSummaryCollectionID != nil
            || barcodeStudioRequest != nil
    }

    public var tutorialStep2ChecklistPills: [CurioTutorialChecklistPillItem] {
        guard isTutorialStepActive(.configureFieldsAndSummary) else { return [] }
        let prog = tourCoordinator.schemaProgress
        let currentIndex: Int = !prog.hasConditionDropdown ? 0 : (!prog.hasPhotoField ? 1 : 2)
        return [
            CurioTutorialChecklistPillItem(
                id: "condition",
                title: "1. Condition",
                isDone: prog.hasConditionDropdown,
                isCurrent: currentIndex == 0 && !prog.hasConditionDropdown
            ),
            CurioTutorialChecklistPillItem(
                id: "photo",
                title: "2. Photo",
                isDone: prog.hasPhotoField,
                isCurrent: currentIndex == 1 && !prog.hasPhotoField
            ),
            CurioTutorialChecklistPillItem(
                id: "summary",
                title: "3. Total Value",
                isDone: prog.hasCostSummary,
                isCurrent: currentIndex == 2 && !prog.hasCostSummary
            )
        ]
    }

    public var liveWorkspaceTutorialPromptOverride: String? {
        guard isOnboardingTutorialActive, let step = tourCoordinator.activeStep else { return nil }
        switch step {
        case .makeCollection:
            return "Tap the glowing + button to create Sneaker Collection."
        case .configureFieldsAndSummary:
            let prog = tourCoordinator.schemaProgress
            if !prog.hasConditionDropdown {
                return "Tap the glowing Fields button to add Condition."
            } else if !prog.hasPhotoField {
                return "Tap the glowing Fields button to add Photo."
            } else {
                return "Tap the glowing Fields button to add Total Value."
            }
        case .addThirdDocument:
            return "Tap the glowing compose button to add a 3rd sneaker."
        case .cycleViews:
            if tourCoordinator.isCurrentStepSatisfied {
                return "Table is grouped by Condition! Tap Next to continue."
            }
            return "Total Value updated to $930.00! Tap the glowing View Switcher and choose Table."
        case .viewCharts:
            if tourCoordinator.isCurrentStepSatisfied {
                return "Charts explored! Tap Next to attach a linked note."
            }
            return "Tap the glowing Charts button in the toolbar."
        case .addLinkedNote:
            if activeCollection?.containerKind.isNoteContainer == true {
                return "Tap the [[Sneaker]] link in the note (or Next) to jump back."
            }
            return "Tap the glowing New Linked Note button."
        case .addBarcodeField:
            return "Tap the glowing Fields button to add a Barcode field."
        case .generateBarcode:
            if tourCoordinator.isCurrentStepSatisfied {
                return "Barcodes are live in your fields and Table! Tap Finish."
            }
            return "Tap the glowing Generate Barcode… button on the sneaker."
        }
    }

    public func presentInitialOnboardingTutorialIfNeeded() {
        guard !didEvaluateInitialOnboardingTutorial else { return }
        guard !isAppLocked else { return }
        didEvaluateInitialOnboardingTutorial = true
        if tourCoordinator.presentOnFirstLaunchIfNeeded(isDefaultStorageRoot: isDefaultAppStorageRoot) {
            if let resumedStep = tourCoordinator.activeStep {
                prepareWorkspaceForTourSession()
                isOnboardingTutorialActive = true
                refreshTutorialProgressFromDatabaseIfNeeded()
                syncWorkspaceToCoordinatorStep(resumedStep)
            }
        }
    }

    public func startInteractiveTourFromWelcome() {
        openOnboardingTutorial()
    }

    public func exploreStarterWorkspaceFromWelcome() {
        tourCoordinator.exploreStarterWorkspaceNow()
        isOnboardingTutorialActive = false
    }

    public func replayOnboardingFromHelp() {
        prepareWorkspaceForTourSession()
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        withAnimation(reduceMotion ? .easeOut(duration: 0.16) : .easeOut(duration: 0.26)) {
            isOnboardingTutorialActive = true
            tourCoordinator.replayFromHelp()
            syncWorkspaceToCoordinatorStep(.makeCollection)
        }
    }

    public func openOnboardingTutorial() {
        prepareWorkspaceForTourSession()
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        withAnimation(reduceMotion ? .easeOut(duration: 0.16) : .easeOut(duration: 0.26)) {
            isOnboardingTutorialActive = true
            isApplyingTutorialStepTransition = true
            tourCoordinator.startTour(at: .makeCollection)
            onboardingTutorialStepIndex = 0
            applyOnboardingTutorialDestination(.createCollection)
            isApplyingTutorialStepTransition = false
        }
    }

    private func prepareWorkspaceForTourSession() {
        CurioMobileKeyboardDismisser.dismiss()
        barcodeStudioRequest = nil
        showGlobalBarcodeScannerSheet = false
        pendingQuickNewDocRequest = nil
        pendingURLDraftDocument = nil
        showProPaywallSheet = false
        isGlobalSearchPresented = false
        tutorialPresentedFieldsCollectionID = nil
        tutorialPresentedSummaryCollectionID = nil
        activeTutorialModalSheetCount = 0

        _ = try? coreStore.ensureQuickNotesInitialized(scheduleSync: false)

        if !isOnboardingTutorialActive {
            preTutorialInlineModes = inlineModeByCollectionID
            preTutorialCollectionID = selectedCollectionID
        }
        settingsNavigationResetID &+= 1
    }

    private func syncWorkspaceToCoordinatorStep(_ step: OnboardingTourCoordinator.Step) {
        guard !isApplyingTutorialStepTransition else { return }
        isApplyingTutorialStepTransition = true
        defer { isApplyingTutorialStepTransition = false }

        CurioMobileKeyboardDismisser.dismiss()
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        withAnimation(reduceMotion ? .easeInOut(duration: 0.16) : .spring(duration: 0.36, bounce: 0.0)) {
            onboardingTutorialStepIndex = step.rawValue
            applyOnboardingTutorialDestination(step.destination)
        }
    }

    public func setOnboardingTutorialStep(_ index: Int) {
        guard !isApplyingTutorialStepTransition else { return }
        let steps = CurioTutorialStep.allSteps
        guard !steps.isEmpty else { return }
        let clamped = min(max(0, index), steps.count - 1)
        isApplyingTutorialStepTransition = true
        defer { isApplyingTutorialStepTransition = false }

        CurioMobileKeyboardDismisser.dismiss()
        if let typedStep = OnboardingTourCoordinator.Step(rawValue: clamped) {
            tourCoordinator.setStep(typedStep)
        }
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        withAnimation(reduceMotion ? .easeInOut(duration: 0.16) : .spring(duration: 0.36, bounce: 0.0)) {
            onboardingTutorialStepIndex = clamped
            applyOnboardingTutorialDestination(steps[clamped].destination)
        }
    }

    @discardableResult
    public func handleOnboardingWorkspaceEvent(_ event: OnboardingTourCoordinator.WorkspaceEvent) -> Bool {
        guard isOnboardingTutorialActive, !isApplyingTutorialStepTransition else { return false }
        let handled = tourCoordinator.handleWorkspaceEvent(event)
        if handled {
            CurioOnboardingHaptics.fireStepSatisfied()
            if !tourCoordinator.isTourActive {
                finishOnboardingTutorial()
            }
        }
        return handled
    }

    public func finishOnboardingTutorial() {
        CurioMobileKeyboardDismisser.dismiss()
        let sneakerColID = resolvedTutorialCollection()?.id
        isApplyingTutorialStepTransition = true
        tourCoordinator.finishAndPersistCompletion()
        isApplyingTutorialStepTransition = false
        CurioOnboardingHaptics.fireTourCompleted()

        tutorialPresentedFieldsCollectionID = nil
        tutorialPresentedSummaryCollectionID = nil
        barcodeStudioRequest = nil
        activeTutorialModalSheetCount = 0

        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        withAnimation(reduceMotion ? .easeOut(duration: 0.14) : .easeOut(duration: 0.20)) {
            preTutorialInlineModes = nil
            preTutorialCollectionID = nil
            isOnboardingTutorialActive = false
            selectedTab = 0

            if let sneakerColID {
                selectedCollectionID = sneakerColID
                let firstDoc = documents(in: sneakerColID).first?.id
                selectedDocumentID = firstDoc
                collectionsNavPath = isCompactHorizontalLayout ? [.collection(sneakerColID)] : []
            } else if let fallback = preferredTutorialCollection() {
                selectedCollectionID = fallback.id
                selectedDocumentID = documents(in: fallback.id).first?.id
                collectionsNavPath = []
            }
        }
    }

    // MARK: - Real-App Sneaker Collection Helpers & Event Hooks (iPhone & iPad)

    internal func resolvedTutorialCollection() -> CollectionSchema? {
        if let tutID = tourCoordinator.tutorialCollectionID,
           let col = collections.first(where: { $0.id == tutID && $0.containerKind == .collection }),
           isCollectionAccessible(col) {
            return col
        }
        if let sneakerNamed = collections.last(where: {
            $0.containerKind == .collection
                && isCollectionAccessible($0)
                && $0.name.localizedCaseInsensitiveContains("Sneaker")
        }) {
            return sneakerNamed
        }
        return preferredTutorialCollection()
    }

    internal func preferredTutorialCollection() -> CollectionSchema? {
        let unlockedStandard = collections.filter {
            $0.containerKind == .collection && isCollectionAccessible($0)
        }
        if let withDocs = unlockedStandard.first(where: { !documents(in: $0.id).isEmpty }) {
            return withDocs
        }
        return unlockedStandard.first
    }

    internal func resolvedTutorialFocusDocument(in collectionID: UUID) -> DocumentRecord? {
        let colDocs = documents(in: collectionID)
        if let focusID = tourCoordinator.tutorialFocusDocumentID,
           let match = colDocs.first(where: { $0.id == focusID }) {
            return match
        }
        let colFields = fields(for: collectionID)
        if let titleField = colFields.first(where: \.isPrimaryTitle),
           let samba = colDocs.first(where: {
               ($0.values[titleField.id]?.stringValue ?? "").localizedCaseInsensitiveContains("Samba")
           }) {
            return samba
        }
        return colDocs.last ?? colDocs.first
    }

    internal func refreshTutorialProgressFromDatabaseIfNeeded() {
        guard let col = resolvedTutorialCollection() else { return }
        if tourCoordinator.tutorialCollectionID == nil {
            tourCoordinator.assignTutorialCollectionID(col.id)
        }
        let progress = coreStore.evaluateTutorialSneakerSchemaProgress(in: col.id)
        tourCoordinator.syncSchemaProgress(progress)
    }

    @discardableResult
    public func createTutorialSneakerCollectionFromSheet(
        name: String,
        iconName: String,
        accentHex: String,
        parentID: UUID?
    ) -> CollectionSchema? {
        do {
            let created = try coreStore.createTutorialSneakerCollection(
                name: name,
                iconName: iconName,
                showsIcon: true,
                accentHex: accentHex,
                parentID: parentID,
                scheduleSync: true
            )
            privacyRefreshRevision &+= 1
            scheduleWidgetSnapshotRefresh()
            selectedTab = 0
            selectedCollectionID = created.id
            if isCompactHorizontalLayout {
                collectionsNavPath = [.collection(created.id)]
            }
            _ = handleOnboardingWorkspaceEvent(.collectionCreated(collectionID: created.id, name: created.name))
            return created
        } catch {
            showToast(error.localizedDescription)
            return nil
        }
    }

    public func notifyTutorialFieldSaved(_ field: FieldDefinition) {
        guard isOnboardingTutorialActive else { return }
        if tourCoordinator.activeStep == .configureFieldsAndSummary {
            let targetID = tourCoordinator.tutorialCollectionID ?? field.collectionID
            let progress = coreStore.evaluateTutorialSneakerSchemaProgress(in: targetID)
            if progress.isAllComplete {
                finalizeStep2AndSeedInitialSneakers(in: targetID, progress: progress)
            } else {
                _ = handleOnboardingWorkspaceEvent(.schemaProgressUpdated(progress))
            }
        } else if tourCoordinator.activeStep == .addBarcodeField, field.kind == .barcode {
            tutorialPresentedFieldsCollectionID = nil
            _ = handleOnboardingWorkspaceEvent(.barcodeFieldAdded(fieldID: field.id, fieldName: field.name))
        }
    }

    public func notifyTutorialCollectionUpdated(_ collection: CollectionSchema) {
        guard isOnboardingTutorialActive,
              tourCoordinator.activeStep == .configureFieldsAndSummary else { return }
        let targetID = tourCoordinator.tutorialCollectionID ?? collection.id
        guard collection.id == targetID else { return }
        let progress = coreStore.evaluateTutorialSneakerSchemaProgress(in: targetID)
        if progress.isAllComplete {
            finalizeStep2AndSeedInitialSneakers(in: targetID, progress: progress)
        } else {
            _ = handleOnboardingWorkspaceEvent(.schemaProgressUpdated(progress))
        }
    }

    private func finalizeStep2AndSeedInitialSneakers(
        in collectionID: UUID,
        progress: OnboardingTourCoordinator.SchemaSetupProgress
    ) {
        tutorialPresentedSummaryCollectionID = nil
        tutorialPresentedFieldsCollectionID = nil
        let seededDocs = coreStore.seedInitialTwoTutorialSneakersIfNeeded(in: collectionID, scheduleSync: true)
        privacyRefreshRevision &+= 1
        scheduleWidgetSnapshotRefresh()
        selectedTab = 0
        selectedCollectionID = collectionID
        inlineModeByCollectionID[collectionID] = .list
        selectedDocumentID = seededDocs.first?.id
        collectionsNavPath = isCompactHorizontalLayout ? [.collection(collectionID)] : []
        _ = handleOnboardingWorkspaceEvent(.schemaProgressUpdated(progress))
    }

    public func makeTutorialNewDocumentDraftIfApplicable(in collectionID: UUID) -> DocumentRecord? {
        guard isTutorialStepActive(.addThirdDocument) else { return nil }
        let targetID = tourCoordinator.tutorialCollectionID ?? collectionID
        guard collectionID == targetID else { return nil }
        return coreStore.makeTutorialThirdSneakerDraft(in: collectionID)
    }

    public func notifyTutorialDocumentCommitted(_ document: DocumentRecord, isNewDocument: Bool) {
        guard isOnboardingTutorialActive, isNewDocument,
              tourCoordinator.activeStep == .addThirdDocument else { return }
        let colFields = fields(for: document.collectionID)
        let costField = colFields.first { $0.kind == .currency || $0.kind == .decimal }
        let enteredCost: Decimal? = costField.flatMap { cf in
            switch document.values[cf.id] {
            case .currency(let dec):
                return dec
            case .decimal(let d):
                return Decimal(d)
            case .integer(let i):
                return Decimal(i)
            default:
                return nil
            }
        }
        _ = handleOnboardingWorkspaceEvent(.thirdDocumentSaved(documentID: document.id, enteredCost: enteredCost))
    }

    public func notifyTutorialChartsSheetVisibilityChanged(isOpen: Bool) {
        guard isOnboardingTutorialActive else { return }
        if isOpen {
            if tourCoordinator.activeStep == .cycleViews && tourCoordinator.isCurrentStepSatisfied {
                setOnboardingTutorialStep(OnboardingTourCoordinator.Step.viewCharts.rawValue)
            }
            if tourCoordinator.activeStep == .viewCharts {
                _ = handleOnboardingWorkspaceEvent(.chartsOpened)
            }
        } else if tourCoordinator.activeStep == .viewCharts {
            _ = handleOnboardingWorkspaceEvent(.chartsClosed)
        }
    }

    public func notifyTutorialLinkedNoteCreated(noteID: UUID, targetDocumentID: UUID) {
        guard isOnboardingTutorialActive, tourCoordinator.activeStep == .addLinkedNote else { return }
        _ = handleOnboardingWorkspaceEvent(.linkedNoteCreated(noteID: noteID, targetDocumentID: targetDocumentID))
    }

    public func notifyTutorialNavigatedToDocument(_ targetDocID: UUID) {
        guard isOnboardingTutorialActive,
              tourCoordinator.activeStep == .addLinkedNote,
              let targetDoc = documentsByID[targetDocID],
              let col = collections.first(where: { $0.id == targetDoc.collectionID }),
              col.containerKind == .collection else { return }
        _ = handleOnboardingWorkspaceEvent(.noteBacklinkFollowed(targetDocumentID: targetDocID))
    }

    public func openBarcodeGeneratorForDocumentField(
        doc: DocumentRecord,
        field: FieldDefinition,
        initialCodeOverride: String? = nil
    ) {
        let isTutorialStep8 = isTutorialStepActive(.generateBarcode)
        let defaultCode: String = {
            if let override = initialCodeOverride, !override.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return override
            }
            if isTutorialStep8 {
                return SneakerTutorialSpec.thirdSneakerBarcodeSKU
            }
            return "INV-\(doc.shortID.uppercased())"
        }()
        let resolvedSym: BarcodeSymbologyKind = {
            if field.configuration.barcodeSymbology != .auto {
                return field.configuration.barcodeSymbology
            }
            return .code128
        }()

        let docTitle = doc.primaryTitle(fields: fields(for: doc.collectionID))

        openBarcodeStudio(
            tab: .generate,
            title: docTitle,
            payload: defaultCode,
            symbology: resolvedSym,
            targetLabel: docTitle
        ) { [weak self] nextCode, _ in
            guard let self else { return }
            self.updateDocumentField(doc.id, fieldID: field.id, value: nextCode.isEmpty ? .empty : .text(nextCode))
            if !nextCode.isEmpty, self.isTutorialStepActive(.generateBarcode) {
                self.coreStore.backfillCompanionTutorialSneakerBarcodesIfNeeded(
                    in: doc.collectionID,
                    barcodeFieldID: field.id,
                    excludingDocID: doc.id,
                    scheduleSync: true
                )
                _ = self.handleOnboardingWorkspaceEvent(
                    .barcodeGeneratedForDocument(documentID: doc.id, payload: nextCode)
                )
            }
        }
    }

    private func applyOnboardingTutorialDestination(_ destination: CurioTutorialDestination) {
        inlineEditingDocumentID = nil
        selectedTab = 0

        switch destination {
        case .createCollection:
            collectionsNavPath = []

        case .configureFieldsAndSummary:
            if let col = resolvedTutorialCollection() {
                selectedCollectionID = col.id
                let progress = coreStore.evaluateTutorialSneakerSchemaProgress(in: col.id)
                tourCoordinator.syncSchemaProgress(progress)
                if isCompactHorizontalLayout {
                    collectionsNavPath = [.collection(col.id)]
                } else {
                    collectionsNavPath = []
                }
            }

        case .addSneakerDocument:
            tutorialPresentedFieldsCollectionID = nil
            tutorialPresentedSummaryCollectionID = nil
            if let col = resolvedTutorialCollection() {
                let seeded = coreStore.seedInitialTwoTutorialSneakersIfNeeded(in: col.id, scheduleSync: false)
                selectedCollectionID = col.id
                inlineModeByCollectionID[col.id] = .list
                selectedDocumentID = seeded.first?.id
                collectionsNavPath = isCompactHorizontalLayout ? [.collection(col.id)] : []
            }

        case .exploreViewsAndTable:
            if let col = resolvedTutorialCollection() {
                selectedCollectionID = col.id
                inlineModeByCollectionID[col.id] = .list
                collectionsNavPath = isCompactHorizontalLayout ? [.collection(col.id)] : []
            }

        case .exploreCharts:
            if let col = resolvedTutorialCollection() {
                selectedCollectionID = col.id
                collectionsNavPath = isCompactHorizontalLayout ? [.collection(col.id)] : []
            }

        case .linkNote:
            if let col = resolvedTutorialCollection() {
                selectedCollectionID = col.id
                inlineModeByCollectionID[col.id] = .list
                let focusDoc = resolvedTutorialFocusDocument(in: col.id)
                selectedDocumentID = focusDoc?.id
                if isCompactHorizontalLayout {
                    if let docID = focusDoc?.id {
                        collectionsNavPath = [.collection(col.id), .document(docID)]
                    } else {
                        collectionsNavPath = [.collection(col.id)]
                    }
                } else {
                    collectionsNavPath = []
                }
            }

        case .addBarcodeField:
            if let col = resolvedTutorialCollection() {
                selectedCollectionID = col.id
                inlineModeByCollectionID[col.id] = .list
                let focusDoc = resolvedTutorialFocusDocument(in: col.id)
                selectedDocumentID = focusDoc?.id
                collectionsNavPath = isCompactHorizontalLayout ? [.collection(col.id)] : []
            }

        case .generateInventoryBarcode:
            tutorialPresentedFieldsCollectionID = nil
            if let col = resolvedTutorialCollection() {
                selectedCollectionID = col.id
                inlineModeByCollectionID[col.id] = .list
                let focusDoc = resolvedTutorialFocusDocument(in: col.id)
                selectedDocumentID = focusDoc?.id
                if isCompactHorizontalLayout {
                    if let docID = focusDoc?.id {
                        collectionsNavPath = [.collection(col.id), .document(docID)]
                    } else {
                        collectionsNavPath = [.collection(col.id)]
                    }
                } else {
                    collectionsNavPath = []
                }
            }
        }
    }
}

// MARK: - Reusable Modal-Sheet Spotlight Host Modifier (`CurioiOS`)

private struct MobileTutorialSheetOverlayModifier: ViewModifier {
    @Bindable var store: MobileWorkspaceStore
    let activeForStep: OnboardingTourCoordinator.Step
    let title: String
    let instruction: String
    let checklistItems: [CurioTutorialChecklistPillItem]
    let topBarClearance: CGFloat
    let bottomClearance: CGFloat

    func body(content: Content) -> some View {
        let isActive = store.isTutorialStepActive(activeForStep)
        content
            .onAppear {
                if store.isOnboardingTutorialActive {
                    store.activeTutorialModalSheetCount += 1
                }
            }
            .onDisappear {
                store.activeTutorialModalSheetCount = max(0, store.activeTutorialModalSheetCount - 1)
            }
            .overlayPreferenceValue(CurioOnboardingAnchorPreferenceKey.self) { anchors in
                if isActive {
                    CurioTutorialModalSheetGuideOverlay(
                        isActive: true,
                        step: activeForStep,
                        title: title,
                        instruction: instruction,
                        checklistItems: checklistItems,
                        topBarClearance: topBarClearance,
                        bottomClearance: bottomClearance,
                        anchors: anchors,
                        onSkipTutorial: {
                            store.finishOnboardingTutorial()
                        }
                    )
                }
            }
    }
}

public extension View {
    func curioMobileTutorialModalGuide(
        store: MobileWorkspaceStore,
        step: OnboardingTourCoordinator.Step,
        title: String,
        instruction: String,
        checklistItems: [CurioTutorialChecklistPillItem] = [],
        topBarClearance: CGFloat = 62,
        bottomClearance: CGFloat = 18
    ) -> some View {
        modifier(
            MobileTutorialSheetOverlayModifier(
                store: store,
                activeForStep: step,
                title: title,
                instruction: instruction,
                checklistItems: checklistItems,
                topBarClearance: topBarClearance,
                bottomClearance: bottomClearance
            )
        )
    }
}

// MARK: - Root Modifier for Non-Blocking Spotlight Anchor Walkthrough & First-Open Welcome (`CurioiOS`)

private struct TutorialCollectionIDTarget: Identifiable {
    let id: UUID
}

private struct CurioMobileOnboardingHostModifier: ViewModifier {
    @Bindable var store: MobileWorkspaceStore
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isPadRegular = (horizontalSizeClass == .regular)
        let isWelcome = store.isOnboardingWelcomePresented
        let isTourActive = store.isOnboardingTutorialActive && !store.isAppLocked

        content
            .allowsHitTesting(!store.isAppLocked)
            .sheet(
                item: Binding<TutorialCollectionIDTarget?>(
                    get: { store.tutorialPresentedFieldsCollectionID.map(TutorialCollectionIDTarget.init(id:)) },
                    set: { store.tutorialPresentedFieldsCollectionID = $0?.id }
                )
            ) { target in
                MobileFieldsManagerSheet(store: store, collectionID: target.id)
            }
            .sheet(
                item: Binding<TutorialCollectionIDTarget?>(
                    get: { store.tutorialPresentedSummaryCollectionID.map(TutorialCollectionIDTarget.init(id:)) },
                    set: { store.tutorialPresentedSummaryCollectionID = $0?.id }
                )
            ) { target in
                MobileSummaryConfigSheet(store: store, collectionID: target.id)
            }
            .overlayPreferenceValue(CurioOnboardingAnchorPreferenceKey.self) { anchors in
                if isWelcome && !isTourActive {
                    ZStack {
                        Color.black.opacity(colorScheme == .dark ? 0.28 : 0.10)
                            .ignoresSafeArea()
                            .onTapGesture {
                                store.exploreStarterWorkspaceFromWelcome()
                            }

                        CurioFirstOpenWelcomeCardView(
                            formFactor: isPadRegular ? .padRegular : .phoneCompact,
                            onStartTour: {
                                store.startInteractiveTourFromWelcome()
                            },
                            onExploreWorkspace: {
                                store.exploreStarterWorkspaceFromWelcome()
                            }
                        )
                        .padding(.horizontal, 16)
                    }
                    .transition(.opacity)
                } else if isTourActive && !store.hasActiveTutorialGuidedModalSheet {
                    MobileOnboardingTutorialCalloutOverlay(
                        store: store,
                        isPadRegular: isPadRegular,
                        anchors: anchors
                    )
                    .transition(.opacity)
                }
            }
            .animation(reduceMotion ? .easeOut(duration: 0.16) : .easeInOut(duration: 0.26), value: isWelcome)
            .animation(reduceMotion ? .easeOut(duration: 0.16) : .easeInOut(duration: 0.26), value: isTourActive)
            .onAppear {
                if !store.isAppLocked {
                    store.presentInitialOnboardingTutorialIfNeeded()
                }
            }
            .onChange(of: store.isAppLocked) { _, locked in
                if !locked {
                    store.presentInitialOnboardingTutorialIfNeeded()
                }
            }
    }
}

public extension View {
    func curioMobileOnboardingHost(store: MobileWorkspaceStore) -> some View {
        modifier(CurioMobileOnboardingHostModifier(store: store))
    }
}

// MARK: - Non-Blocking Dynamic Anchor Spotlight Callout Overlay (`CurioiOS`)

private struct MobileOnboardingTutorialCalloutOverlay: View {
    @Bindable var store: MobileWorkspaceStore
    let isPadRegular: Bool
    let anchors: [CurioOnboardingSpotlightAnchor]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let steps = CurioTutorialStep.allSteps

    private var currentIndex: Int {
        min(max(0, store.onboardingTutorialStepIndex), max(0, steps.count - 1))
    }

    private var currentStep: CurioTutorialStep {
        steps[currentIndex]
    }

    private var currentTypedStep: OnboardingTourCoordinator.Step {
        OnboardingTourCoordinator.Step(rawValue: currentIndex) ?? .makeCollection
    }

    var body: some View {
        let formFactor: CurioOnboardingFormFactor = isPadRegular ? .padRegular : .phoneCompact

        GeometryReader { proxy in
            let resolvedTarget = CurioOnboardingResolvedPlacement.selectBestTargetRect(
                from: anchors,
                for: currentTypedStep,
                in: proxy
            )
            let cardWidth: CGFloat = isPadRegular
                ? CurioOnboardingStepCalloutCardView.compactWideCardWidth
                : min(proxy.size.width - 32, CurioOnboardingStepCalloutCardView.compactPhoneMaxWidth)
            let approxCardSize = CGSize(
                width: cardWidth,
                height: CurioOnboardingStepCalloutCardView.estimatedCardHeight
            )
            let placement = CurioOnboardingResolvedPlacement.resolve(
                containerSize: proxy.size,
                cardSize: approxCardSize,
                targetRect: resolvedTarget?.rect,
                destination: currentStep.destination,
                formFactor: formFactor,
                topSafeMargin: isPadRegular ? 58 : 54,
                bottomSafeMargin: isPadRegular ? 22 : 68
            )

            ZStack(alignment: .topLeading) {
                if let hit = resolvedTarget {
                    CurioOnboardingSpotlightHaloView(rect: hit.rect, shape: hit.shape)
                }

                CurioOnboardingStepCalloutCardView(
                    coordinator: store.tourCoordinator,
                    step: currentStep,
                    formFactor: formFactor,
                    pointerEdge: placement.pointerEdge,
                    caretOffset: placement.caretOffset,
                    showsPointerCaret: placement.showsPointerCaret,
                    liveActionOverride: store.liveWorkspaceTutorialPromptOverride,
                    checklistItems: store.tutorialStep2ChecklistPills,
                    onPrevious: {
                        store.setOnboardingTutorialStep(currentIndex - 1)
                    },
                    onNextOrDone: {
                        if currentIndex >= steps.count - 1 {
                            store.finishOnboardingTutorial()
                        } else {
                            store.setOnboardingTutorialStep(currentIndex + 1)
                        }
                    },
                    onBypassHandsOn: {
                        store.tourCoordinator.bypassCurrentHandsOnStep()
                        if let next = store.tourCoordinator.activeStep {
                            store.setOnboardingTutorialStep(next.rawValue)
                        } else {
                            store.finishOnboardingTutorial()
                        }
                    },
                    onSkip: {
                        store.finishOnboardingTutorial()
                    }
                )
                .frame(width: cardWidth)
                .offset(x: placement.cardOrigin.x, y: placement.cardOrigin.y)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .animation(
                reduceMotion ? .easeInOut(duration: 0.16) : .spring(duration: 0.36, bounce: 0.0),
                value: currentIndex
            )
        }
    }
}

public struct MobileOnboardingTutorialFloatingCard: View {
    @Bindable var store: MobileWorkspaceStore
    public var pointerEdge: CurioTutorialPointerEdge = .top

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    public init(store: MobileWorkspaceStore, pointerEdge: CurioTutorialPointerEdge = .top) {
        self.store = store
        self.pointerEdge = pointerEdge
    }

    public var body: some View {
        let steps = CurioTutorialStep.allSteps
        let idx = min(max(0, store.onboardingTutorialStepIndex), steps.count - 1)
        CurioOnboardingStepCalloutCardView(
            coordinator: store.tourCoordinator,
            step: steps[idx],
            formFactor: horizontalSizeClass == .regular ? .padRegular : .phoneCompact,
            pointerEdge: pointerEdge,
            liveActionOverride: store.liveWorkspaceTutorialPromptOverride,
            checklistItems: store.tutorialStep2ChecklistPills,
            onPrevious: { store.setOnboardingTutorialStep(idx - 1) },
            onNextOrDone: {
                if idx >= steps.count - 1 {
                    store.finishOnboardingTutorial()
                } else {
                    store.setOnboardingTutorialStep(idx + 1)
                }
            },
            onBypassHandsOn: {
                store.tourCoordinator.bypassCurrentHandsOnStep()
            },
            onSkip: { store.finishOnboardingTutorial() }
        )
    }
}

// MARK: - iOS / iPadOS Settings -> Minimalist `Help` Page

struct MobileHelpSettingsPage: View {
    @Bindable var store: MobileWorkspaceStore
    var onOpenQuickGuide: (() -> Void)? = nil

    @State private var expandedFAQIDs: Set<String> = []

    var body: some View {
        List {
            Section {
                Button {
                    DispatchQueue.main.async {
                        store.replayOnboardingFromHelp()
                    }
                } label: {
                    HStack {
                        Text("Run Tutorial")
                            .foregroundStyle(.primary)
                        Spacer()
                        CurioAppleDisclosureChevron()
                    }
                }
                .buttonStyle(CurioMobileInteractiveRowButtonStyle())

                if let onOpenQuickGuide {
                    Button {
                        onOpenQuickGuide()
                    } label: {
                        HStack {
                            Text("Quick Guide")
                                .foregroundStyle(.primary)
                            Spacer()
                            CurioAppleDisclosureChevron()
                        }
                    }
                    .buttonStyle(CurioMobileInteractiveRowButtonStyle())
                } else {
                    NavigationLink("Quick Guide") {
                        QuickGuideSettingsPage()
                    }
                }

                Button {
                    CurioMobileHelpActions.openExternalURL(CurioHelpResources.learnURL)
                } label: {
                    HStack {
                        Text("Learn")
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(CurioMobileInteractiveRowButtonStyle())

                Button {
                    CurioMobileHelpActions.openExternalURL(CurioHelpResources.documentationURL)
                } label: {
                    HStack {
                        Text("Documentation")
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(CurioMobileInteractiveRowButtonStyle())

                Button {
                    CurioMobileHelpActions.openSupportEmail(store: store)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Contact")
                                .foregroundStyle(.primary)
                            Text(CurioHelpResources.supportEmail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(CurioMobileInteractiveRowButtonStyle())
                .contextMenu {
                    Button {
                        CurioMobileHelpActions.copySupportEmail(store: store)
                    } label: {
                        Label("Copy Email Address", systemImage: "doc.on.doc")
                    }
                }
            }

            Section {
                ForEach(CurioHelpFAQItem.allItems) { item in
                    DisclosureGroup(
                        isExpanded: Binding(
                            get: { expandedFAQIDs.contains(item.id) },
                            set: { expanded in
                                if expanded {
                                    expandedFAQIDs.insert(item.id)
                                } else {
                                    expandedFAQIDs.remove(item.id)
                                }
                            }
                        )
                    ) {
                        Text(item.answer)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 2)
                    } label: {
                        Text(item.question)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                    }
                }
            } header: {
                CurioMobileSectionHeader("Common Questions")
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Help")
        .navigationBarTitleDisplayMode(.inline)
    }
}
