import AppKit
import CurioCore
import SwiftUI

// MARK: - macOS External Link & Support Email Helpers

@MainActor
enum CurioMacHelpActions {
    static func openExternalURL(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    static func openSupportEmail(store: WorkspaceStore) {
        let mailto = CurioHelpResources.supportMailtoURL()
        if !NSWorkspace.shared.open(mailto) {
            copySupportEmail(store: store)
        }
    }

    static func copySupportEmail(store: WorkspaceStore) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(CurioHelpResources.supportEmail, forType: .string)
        store.showUndoDeleteBanner = false
        store.alertBannerMessage = "Copied \(CurioHelpResources.supportEmail) to clipboard."
    }
}

// MARK: - macOS Real-App Guided Walkthrough Engine (`WorkspaceStore` + `OnboardingTourCoordinator`)

extension WorkspaceStore {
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

    /// True whenever the active step's target modal sheet is open on screen (so the parent window yields to the sheet's guide overlay).
    public var hasActiveTutorialGuidedModalSheet: Bool {
        guard isOnboardingTutorialActive, let step = tourCoordinator.activeStep else { return false }
        switch step {
        case .makeCollection:
            return showNewCollectionSheet
        case .configureFieldsAndSummary:
            return showSchemaDesignerSheet || showSummaryConfigSheet
        case .addThirdDocument:
            return documentEditorSession != nil
        case .viewCharts:
            return showChartsSheet
        case .addBarcodeField:
            return showSchemaDesignerSheet
        case .generateBarcode:
            return barcodeStudioRequest != nil
        case .cycleViews, .addLinkedNote:
            return false
        }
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
            return "Click the glowing + button next to Collections to create Sneaker Collection."
        case .configureFieldsAndSummary:
            let prog = tourCoordinator.schemaProgress
            if !prog.hasConditionDropdown {
                return "Click Fields in the toolbar to add your Condition dropdown."
            } else if !prog.hasPhotoField {
                return "Click Fields in the toolbar to add your Photo image field."
            } else {
                return "Click Summary (or Fields → Collection Summary) to add a Total Value calculation."
            }
        case .addThirdDocument:
            return "2 sneakers are filled ($630.00 total). Click the glowing New Document button to add a 3rd pair."
        case .cycleViews:
            if tourCoordinator.isCurrentStepSatisfied {
                return "Table is grouped by Condition! Feel free to try Gallery/Board or click Next for Charts."
            }
            return "Total Value auto-updated to $930.00! Click the glowing View Switcher and select Table."
        case .viewCharts:
            if tourCoordinator.isCurrentStepSatisfied {
                return "Charts explored! Click Next to attach a linked note."
            }
            return "Click the glowing Charts button in the toolbar to visualize your $930 collection."
        case .addLinkedNote:
            if activeCollection?.containerKind.isNoteContainer == true {
                return "Linked note created! Click the [[Sneaker]] link in the note (or Next) to return."
            }
            return "Click the glowing New Linked Note button in the right detail pane."
        case .addBarcodeField:
            return "Click the glowing Fields button in the toolbar to add a Barcode field."
        case .generateBarcode:
            if tourCoordinator.isCurrentStepSatisfied {
                return "Printable barcodes are now live in your sneaker fields and Table! Click Finish Tutorial."
            }
            return "Click Generate Barcode… on the sneaker's new Barcode field in the detail pane."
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
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(reduceMotion ? .easeOut(duration: 0.16) : .easeOut(duration: 0.26)) {
            isOnboardingTutorialActive = true
            tourCoordinator.replayFromHelp()
            syncWorkspaceToCoordinatorStep(.makeCollection)
        }
    }

    public func openOnboardingTutorial() {
        prepareWorkspaceForTourSession()
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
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
        CurioFocusHelper.resignActiveTextInput()
        if hasActiveModalSheet {
            showNewCollectionSheet = false
            editingCollection = nil
            showSidebarCustomizeSheet = false
            showSchemaDesignerSheet = false
            showListsManagerSheet = false
            showSummaryConfigSheet = false
            showChartsSheet = false
            showNewViewSheet = false
            documentEditorSession = nil
            showCommandPaletteSheet = false
            showAppSettingsSheet = false
            showProPaywallSheet = false
            showOfflineAutoFillConsentSheet = false
            showVaultPassphraseUnlockSheet = false
            showEncryptedRestorePromptSheet = false
            showQuickRecipesSheet = false
            webImageSearchRequest = nil
            showNotebookEditorSheet = false
            barcodeStudioRequest = nil
        }
        pendingFirstTimeDecryptionKey = nil
        _ = try? coreStore.ensureQuickNotesInitialized(scheduleSync: false)

        if !isOnboardingTutorialActive {
            preTutorialInlineModes = inlineModeByCollectionID
            preTutorialInlineGalleryIDs = inlineGalleryCollectionIDs
            preTutorialCollectionID = selectedCollectionID
        }
    }

    private func syncWorkspaceToCoordinatorStep(_ step: OnboardingTourCoordinator.Step) {
        guard !isApplyingTutorialStepTransition else { return }
        isApplyingTutorialStepTransition = true
        defer { isApplyingTutorialStepTransition = false }

        CurioFocusHelper.resignActiveTextInput()
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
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

        CurioFocusHelper.resignActiveTextInput()
        if let typedStep = OnboardingTourCoordinator.Step(rawValue: clamped) {
            tourCoordinator.setStep(typedStep)
        }
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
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
        CurioFocusHelper.resignActiveTextInput()
        let createdSneakerColID = resolvedTutorialCollection()?.id
        isApplyingTutorialStepTransition = true
        tourCoordinator.finishAndPersistCompletion()
        isApplyingTutorialStepTransition = false
        CurioOnboardingHaptics.fireTourCompleted()

        showNewCollectionSheet = false
        showSchemaDesignerSheet = false
        showSummaryConfigSheet = false
        showChartsSheet = false
        barcodeStudioRequest = nil

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(reduceMotion ? .easeOut(duration: 0.14) : .easeOut(duration: 0.20)) {
            preTutorialInlineModes = nil
            preTutorialInlineGalleryIDs = nil
            preTutorialCollectionID = nil
            isOnboardingTutorialActive = false
            showingFavoritesOnly = false

            if let sneakerColID = createdSneakerColID {
                let firstDoc = documents(in: sneakerColID).first?.id
                selectCollection(sneakerColID, selectingDocumentID: firstDoc, recordHistory: false)
                if firstDoc != nil {
                    isInspectorVisible = true
                }
            } else if let fallback = preferredTutorialCollection() {
                selectCollection(fallback.id, selectingDocumentID: nil, recordHistory: false)
            }
        }
    }

    // MARK: - Real-App Sneaker Collection Helpers & Event Hooks

    internal func resolvedTutorialCollection() -> CollectionSchema? {
        if let tutID = tourCoordinator.tutorialCollectionID,
           let col = collections.first(where: { $0.id == tutID && $0.containerKind == .collection }),
           isCollectionUnlocked(col) {
            return col
        }
        if let sneakerNamed = collections.last(where: {
            $0.containerKind == .collection
                && isCollectionUnlocked($0)
                && $0.name.localizedCaseInsensitiveContains("Sneaker")
        }) {
            return sneakerNamed
        }
        return preferredTutorialCollection()
    }

    internal func preferredTutorialCollection() -> CollectionSchema? {
        let unlockedStandard = collections.filter {
            $0.containerKind == .collection && isCollectionUnlocked($0)
        }
        if let withDocs = unlockedStandard.first(where: { !coreStore.documents(in: $0.id).isEmpty }) {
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
        let colFields = fieldsByCollection[collectionID] ?? []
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
        showsIcon: Bool,
        accentHex: String,
        parentID: UUID?
    ) -> CollectionSchema? {
        do {
            let created = try coreStore.createTutorialSneakerCollection(
                name: name,
                iconName: iconName,
                showsIcon: showsIcon,
                accentHex: accentHex,
                parentID: parentID,
                scheduleSync: true
            )
            invalidateCachedSidebarDocumentSnapshots()
            selectCollection(created.id, selectingDocumentID: nil, recordHistory: false)
            _ = handleOnboardingWorkspaceEvent(.collectionCreated(collectionID: created.id, name: created.name))
            return created
        } catch {
            alertBannerMessage = error.localizedDescription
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
            showSchemaDesignerSheet = false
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
        showSummaryConfigSheet = false
        showSchemaDesignerSheet = false
        let seededDocs = coreStore.seedInitialTwoTutorialSneakersIfNeeded(in: collectionID, scheduleSync: true)
        invalidateCachedSidebarDocumentSnapshots()
        isSummaryCollapsed = false
        setInlineWorkspaceMode(.list, for: collectionID)
        selectCollection(collectionID, selectingDocumentID: seededDocs.first?.id, recordHistory: false)
        if seededDocs.first != nil {
            isInspectorVisible = true
        }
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
        let colFields = fieldsByCollection[document.collectionID] ?? []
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
        isSummaryCollapsed = false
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
        let colFields = fieldsByCollection[doc.collectionID] ?? []
        let docTitle = doc.primaryTitle(fields: colFields)

        openBarcodeStudio(
            tab: .generate,
            payload: defaultCode,
            symbology: resolvedSym,
            targetLabel: "\(docTitle) · \(field.name)"
        ) { [weak self] nextCode, _ in
            guard let self else { return }
            self.updateDocumentValue(
                docID: doc.id,
                fieldID: field.id,
                value: nextCode.isEmpty ? .empty : .text(nextCode)
            )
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
        inlineDocumentEditSession = nil
        isSidebarVisible = true
        searchQuery = ""
        activeQuickSearchToken = nil

        switch destination {
        case .createCollection:
            showChartsSheet = false
            showSummaryConfigSheet = false
            showSchemaDesignerSheet = false
            barcodeStudioRequest = nil

        case .configureFieldsAndSummary:
            showChartsSheet = false
            if let col = resolvedTutorialCollection() {
                if selectedCollectionID != col.id {
                    selectCollection(col.id, selectingDocumentID: nil, recordHistory: false)
                }
                let progress = coreStore.evaluateTutorialSneakerSchemaProgress(in: col.id)
                tourCoordinator.syncSchemaProgress(progress)
            }

        case .addSneakerDocument:
            showSchemaDesignerSheet = false
            showSummaryConfigSheet = false
            showChartsSheet = false
            if let col = resolvedTutorialCollection() {
                _ = coreStore.seedInitialTwoTutorialSneakersIfNeeded(in: col.id, scheduleSync: false)
                isSummaryCollapsed = false
                setInlineWorkspaceMode(.list, for: col.id)
                let firstDocID = documents(in: col.id).first?.id
                selectCollection(col.id, selectingDocumentID: firstDocID, recordHistory: false)
                if firstDocID != nil {
                    isInspectorVisible = true
                }
            }

        case .exploreViewsAndTable:
            documentEditorSession = nil
            showChartsSheet = false
            if let col = resolvedTutorialCollection() {
                isSummaryCollapsed = false
                if selectedCollectionID != col.id {
                    selectCollection(col.id, selectingDocumentID: nil, recordHistory: false)
                }
            }

        case .exploreCharts:
            if let col = resolvedTutorialCollection(), selectedCollectionID != col.id {
                selectCollection(col.id, selectingDocumentID: nil, recordHistory: false)
            }

        case .linkNote:
            showChartsSheet = false
            if let col = resolvedTutorialCollection() {
                setInlineWorkspaceMode(.list, for: col.id)
                let focusDoc = resolvedTutorialFocusDocument(in: col.id)
                selectCollection(col.id, selectingDocumentID: focusDoc?.id, recordHistory: false)
                if focusDoc != nil {
                    isInspectorVisible = true
                }
            }

        case .addBarcodeField:
            showChartsSheet = false
            if let col = resolvedTutorialCollection() {
                setInlineWorkspaceMode(.list, for: col.id)
                let focusDoc = resolvedTutorialFocusDocument(in: col.id)
                selectCollection(col.id, selectingDocumentID: focusDoc?.id, recordHistory: false)
                if focusDoc != nil {
                    isInspectorVisible = true
                }
            }

        case .generateInventoryBarcode:
            showSchemaDesignerSheet = false
            if let col = resolvedTutorialCollection() {
                setInlineWorkspaceMode(.list, for: col.id)
                let focusDoc = resolvedTutorialFocusDocument(in: col.id)
                selectCollection(col.id, selectingDocumentID: focusDoc?.id, recordHistory: false)
                if focusDoc != nil {
                    isInspectorVisible = true
                }
            }
        }
    }
}

// MARK: - Reusable Modal-Sheet Spotlight Host Modifier (`NewCollection`, `Fields`, `Summary`, `Document`, `Charts`, `BarcodeStudio`)

private struct MacTutorialSheetOverlayModifier: ViewModifier {
    @Bindable var store: WorkspaceStore
    let activeForStep: OnboardingTourCoordinator.Step
    let title: String
    let instruction: String
    let checklistItems: [CurioTutorialChecklistPillItem]
    let topBarClearance: CGFloat
    let bottomClearance: CGFloat

    func body(content: Content) -> some View {
        let isActive = store.isTutorialStepActive(activeForStep)
        content.overlayPreferenceValue(CurioOnboardingAnchorPreferenceKey.self) { anchors in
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
    func curioMacTutorialModalGuide(
        store: WorkspaceStore,
        step: OnboardingTourCoordinator.Step,
        title: String,
        instruction: String,
        checklistItems: [CurioTutorialChecklistPillItem] = [],
        topBarClearance: CGFloat = 60,
        bottomClearance: CGFloat = 14
    ) -> some View {
        modifier(
            MacTutorialSheetOverlayModifier(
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

// MARK: - macOS Non-Blocking Dynamic Anchor Spotlight & Welcome Overlay

public struct MacOnboardingTutorialCalloutOverlay: View {
    @Bindable var store: WorkspaceStore
    public let sidebarWidth: CGFloat
    public let anchors: [CurioOnboardingSpotlightAnchor]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private let steps = CurioTutorialStep.allSteps

    public init(
        store: WorkspaceStore,
        sidebarWidth: CGFloat = 256,
        anchors: [CurioOnboardingSpotlightAnchor] = []
    ) {
        self.store = store
        self.sidebarWidth = sidebarWidth
        self.anchors = anchors
    }

    private var currentIndex: Int {
        min(max(0, store.onboardingTutorialStepIndex), max(0, steps.count - 1))
    }

    private var currentStep: CurioTutorialStep {
        steps[currentIndex]
    }

    private var currentTypedStep: OnboardingTourCoordinator.Step {
        OnboardingTourCoordinator.Step(rawValue: currentIndex) ?? .makeCollection
    }

    public var body: some View {
        GeometryReader { proxy in
            if store.tourCoordinator.isWelcomePresented && !store.isOnboardingTutorialActive {
                ZStack {
                    Color.black.opacity(colorScheme == .dark ? 0.24 : 0.08)
                        .ignoresSafeArea()
                        .onTapGesture {
                            store.exploreStarterWorkspaceFromWelcome()
                        }

                    CurioFirstOpenWelcomeCardView(
                        formFactor: .macDesktop,
                        onStartTour: {
                            store.startInteractiveTourFromWelcome()
                        },
                        onExploreWorkspace: {
                            store.exploreStarterWorkspaceFromWelcome()
                        }
                    )
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            } else if store.isOnboardingTutorialActive && !store.hasActiveTutorialGuidedModalSheet {
                let resolvedTarget = CurioOnboardingResolvedPlacement.selectBestTargetRect(
                    from: anchors,
                    for: currentTypedStep,
                    in: proxy
                )
                let approxCardSize = CGSize(width: 374, height: 252)
                let placement = CurioOnboardingResolvedPlacement.resolve(
                    containerSize: proxy.size,
                    cardSize: approxCardSize,
                    targetRect: resolvedTarget?.rect,
                    destination: currentStep.destination,
                    formFactor: .macDesktop,
                    topSafeMargin: CurioTopBarMetrics.height + 10,
                    bottomSafeMargin: 20,
                    leadingSidebarWidth: sidebarWidth
                )

                ZStack(alignment: .topLeading) {
                    if let hit = resolvedTarget {
                        CurioOnboardingSpotlightHaloView(rect: hit.rect, shape: hit.shape)
                    }

                    CurioOnboardingStepCalloutCardView(
                        coordinator: store.tourCoordinator,
                        step: currentStep,
                        formFactor: .macDesktop,
                        pointerEdge: placement.pointerEdge,
                        caretOffset: placement.caretOffset,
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
}

public struct MacOnboardingTutorialFloatingCard: View {
    @Bindable var store: WorkspaceStore
    public var pointerEdge: CurioTutorialPointerEdge = .top

    public init(store: WorkspaceStore, pointerEdge: CurioTutorialPointerEdge = .top) {
        self.store = store
        self.pointerEdge = pointerEdge
    }

    public var body: some View {
        let steps = CurioTutorialStep.allSteps
        let idx = min(max(0, store.onboardingTutorialStepIndex), steps.count - 1)
        CurioOnboardingStepCalloutCardView(
            coordinator: store.tourCoordinator,
            step: steps[idx],
            formFactor: .macDesktop,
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

// MARK: - macOS Settings -> Minimalist `Help` Subpage

extension CurioSettingsContent {
    var helpCenterSubpage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioFormCard {
                    plainHelpRow(title: "Run Tutorial", trailingSymbol: "chevron.forward") {
                        launchOnboardingTutorialFromSettings()
                    }
                    CurioFormDivider()
                    plainHelpRow(title: "Quick Guide", trailingSymbol: "chevron.forward") {
                        selectedGuideTopic = nil
                        isNavigatingForward = true
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            subpage = .quickGuide
                        }
                    }
                    CurioFormDivider()
                    plainHelpRow(title: "Learn", trailingSymbol: "arrow.up.right") {
                        CurioMacHelpActions.openExternalURL(CurioHelpResources.learnURL)
                    }
                    CurioFormDivider()
                    plainHelpRow(title: "Documentation", trailingSymbol: "arrow.up.right") {
                        CurioMacHelpActions.openExternalURL(CurioHelpResources.documentationURL)
                    }
                    CurioFormDivider()
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Contact")
                                .font(.system(size: 13.5))
                                .foregroundStyle(.primary)
                            Text(CurioHelpResources.supportEmail)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                        Spacer()
                        Button("Copy") {
                            CurioMacHelpActions.copySupportEmail(store: store)
                        }
                        .curioPillButton(compact: true)

                        Button("Email") {
                            CurioMacHelpActions.openSupportEmail(store: store)
                        }
                        .curioPillButton(prominent: true, compact: true)
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 10)
                }

                CurioSectionHeader("Common Questions")

                MacHelpFAQListCard()
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll { settingsHeaderBar }
    }

    private func plainHelpRow(
        title: String,
        trailingSymbol: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.system(size: 13.5))
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: trailingSymbol)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .curioInteractiveRowStyle()
    }

    func launchOnboardingTutorialFromSettings() {
        if let onClose {
            onClose()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                store.replayOnboardingFromHelp()
            }
        } else {
            DispatchQueue.main.async {
                store.replayOnboardingFromHelp()
            }
        }
    }
}

private struct MacHelpFAQListCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expandedIDs: Set<String> = []

    var body: some View {
        CurioFormCard {
            ForEach(Array(CurioHelpFAQItem.allItems.enumerated()), id: \.element.id) { idx, item in
                let isExpanded = expandedIDs.contains(item.id)
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        withAnimation(reduceMotion ? .easeOut(duration: 0.14) : CurioMotion.stateSpring) {
                            if isExpanded {
                                expandedIDs.remove(item.id)
                            } else {
                                expandedIDs.insert(item.id)
                            }
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Text(item.question)
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.forward")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.tertiary)
                                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        }
                        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .curioInteractiveRowStyle()

                    if isExpanded {
                        Text(item.answer)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                            .padding(.bottom, 11)
                    }
                }

                if idx < CurioHelpFAQItem.allItems.count - 1 {
                    CurioFormDivider()
                }
            }
        }
    }
}
