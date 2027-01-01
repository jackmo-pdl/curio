import AppKit
import CurioCore
import SwiftUI
import TipKit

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

// MARK: - macOS Native Welcome Sheet + Sequential `TipKit` Walkthrough Integration (`WorkspaceStore`)

extension WorkspaceStore {
    internal func configureOnboardingTourCoordinator() {
        tourCoordinator.onStepChanged = { [weak self] step in
            guard let self, !self.isApplyingTutorialStepTransition else { return }
            self.syncTipKitEligibilityState()
            if let step {
                self.syncWorkspaceToCoordinatorStep(step)
            }
        }
        tourCoordinator.onTourFinished = { [weak self] in
            self?.syncTipKitEligibilityState()
        }
        syncTipKitEligibilityState()
    }

    internal var activeOnboardingSampleCollectionID: UUID? {
        guard let str = UserDefaults.standard.string(forKey: CurioOnboardingState.activeSampleCollectionIDDefaultsKey) else {
            return nil
        }
        return UUID(uuidString: str)
    }

    internal func syncTipKitEligibilityState() {
        let hasGuides = collections.contains(where: { $0.id == CurioTutorialGuideSpec.guidesCollectionID })
        CurioTipKitCoordinator.syncEligibility(
            isOnboardingVisible: tourCoordinator.isWelcomePresented,
            isWalkthroughActive: isOnboardingTutorialActive,
            hasCompletedOnboarding: tourCoordinator.hasCompletedTutorial,
            didSkipGettingStarted: tourCoordinator.didSkipInteractiveWalkthrough,
            hasGettingStartedCollection: hasGuides
        )
    }

    public var isOnboardingWelcomePresented: Bool {
        tourCoordinator.isWelcomePresented && !isAppLocked
    }

    public func isTutorialStepActive(_ step: OnboardingTourCoordinator.Step) -> Bool {
        isOnboardingTutorialActive && !isAppLocked && tourCoordinator.activeStep == step
    }

    public func ensurePreSavedTutorialGuidesInstalledIfNeeded(
        defaults: UserDefaults = .standard,
        forcePinReset: Bool = false
    ) {
        let alreadyInstalled = defaults.bool(forKey: CurioTutorialGuideSpec.seededDefaultsKey)
        let hasGuidesCol = collections.contains(where: { $0.id == CurioTutorialGuideSpec.guidesCollectionID })
        guard forcePinReset || !alreadyInstalled || !hasGuidesCol else {
            return
        }
        if (try? coreStore.installPreSavedTutorialGuides(
            forceOverwrite: forcePinReset,
            scheduleSync: false
        )) != nil {
            defaults.set(true, forKey: CurioTutorialGuideSpec.seededDefaultsKey)
            defaults.set(true, forKey: CurioOnboardingState.preSavedTutorialGuidesInstalledDefaultsKey)
            invalidateCachedSidebarDocumentSnapshots()
            scheduleWidgetSnapshotRefresh()
        }
    }

    public func openGettingStartedGuide() {
        prepareWorkspaceForTourSession()
        ensurePreSavedTutorialGuidesInstalledIfNeeded()
        isOnboardingTutorialActive = false
        tourCoordinator.markGettingStartedOpened()
        UserDefaults.standard.set(false, forKey: CurioOnboardingState.didSkipWalkthroughDefaultsKey)
        CurioTipKitCoordinator.markGettingStartedOpened()

        if let guidesCol = collections.first(where: { $0.id == CurioTutorialGuideSpec.guidesCollectionID }) {
            isSummaryCollapsed = false
            setInlineWorkspaceMode(.list, for: guidesCol.id)
            let startDocID = documentsByID[CurioTutorialGuideSpec.startHereDocID]?.id
                ?? documents(in: guidesCol.id).first?.id
            selectCollection(guidesCol.id, selectingDocumentID: startDocID, recordHistory: true)
            if startDocID != nil {
                isInspectorVisible = true
            }
        }
        syncTipKitEligibilityState()
    }

    public func restorePreSavedTutorialGuidesAndPins() {
        ensurePreSavedTutorialGuidesInstalledIfNeeded(forcePinReset: true)
        openGettingStartedGuide()
        showUndoDeleteBanner = false
        alertBannerMessage = "Restored Getting Started guides."
    }

    public func resetContextualTipsFromSettings() {
        let hasGuides = collections.contains(where: { $0.id == CurioTutorialGuideSpec.guidesCollectionID })
        CurioTipKitCoordinator.resetAllTips(
            hasCompletedOnboarding: tourCoordinator.hasCompletedTutorial,
            didSkipGettingStarted: tourCoordinator.didSkipInteractiveWalkthrough,
            hasGettingStartedCollection: hasGuides
        )
        showUndoDeleteBanner = false
        alertBannerMessage = "Contextual tips have been reset."
    }

    public func presentInitialOnboardingTutorialIfNeeded() {
        guard !didEvaluateInitialOnboardingTutorial else { return }
        guard !isAppLocked else { return }
        didEvaluateInitialOnboardingTutorial = true
        if isDefaultAppStorageRoot {
            ensurePreSavedTutorialGuidesInstalledIfNeeded()
        }
        if tourCoordinator.presentOnFirstLaunchIfNeeded(isDefaultStorageRoot: isDefaultAppStorageRoot) {
            if let resumedStep = tourCoordinator.activeStep {
                prepareWorkspaceForTourSession()
                isOnboardingTutorialActive = true
                refreshTutorialProgressFromDatabaseIfNeeded()
                syncWorkspaceToCoordinatorStep(resumedStep)
            }
        }
        syncTipKitEligibilityState()
    }

    /// Applies the user's explicit first-launch connectivity selection from `CurioWelcomeOnboardingView`.
    public func applyWelcomeConnectivityChoice(
        _ mode: CurioWelcomeConnectivityMode,
        defaults: UserDefaults = .standard
    ) {
        CurioOnboardingState.markConnectivityModeSelected(defaults: defaults)
        let targetOffline = mode.setsOfflineModeEnabled
        if CurioPrivacyPolicy.shared.isOfflineModeEnabled != targetOffline {
            CurioPrivacyPolicy.shared.isOfflineModeEnabled = targetOffline
        } else {
            handleOfflineModeDidChange()
        }
        if !targetOffline {
            scheduleAutomaticSyncIfEnabled()
        }
    }

    public func currentWelcomeInitialConnectivityMode(
        defaults: UserDefaults = .standard
    ) -> CurioWelcomeConnectivityMode {
        CurioWelcomeConnectivityMode.defaultSelection(
            isCurrentlyOffline: CurioPrivacyPolicy.shared.isOfflineModeEnabled,
            hasExplicitlySelectedBefore: CurioOnboardingState.hasSelectedConnectivityMode(defaults: defaults)
        )
    }

    /// Primary CTA from `CurioWelcomeOnboardingView` ("Open Getting Started"):
    /// marks onboarding complete and opens the pre-loaded progressive "Getting Started" collection.
    public func completeWelcomeAndOpenGettingStarted() {
        prepareWorkspaceForTourSession()
        ensurePreSavedTutorialGuidesInstalledIfNeeded()
        UserDefaults.standard.set(false, forKey: CurioOnboardingState.didSkipWalkthroughDefaultsKey)
        tourCoordinator.finishAndPersistCompletion(presentHandoff: false)
        openGettingStartedGuide()
    }

    /// Launches the 5-step interactive Guided Tour powered strictly by native Apple `TipKit` `TipView` cards.
    public func startInteractiveGuidedTour() {
        prepareWorkspaceForTourSession()
        ensurePreSavedTutorialGuidesInstalledIfNeeded()
        UserDefaults.standard.set(false, forKey: CurioOnboardingState.didSkipWalkthroughDefaultsKey)
        tourCoordinator.finishAndPersistCompletion(presentHandoff: false)
        openGettingStartedGuide()
        CurioTipKitCoordinator.startGuidedTour()
    }

    /// Step 1 Guided Tour helper: flips between Gallery and List layout on `collectionID` live.
    public func guidedTourTrySwitchLayout(for collectionID: UUID) {
        let current = inlineModeByCollectionID[collectionID] ?? .list
        let target: WorkspaceInlineMode = (current == .gallery) ? .list : .gallery
        setInlineWorkspaceMode(target, for: collectionID)
    }

    /// Step 2 Guided Tour helper: checks off the starter item's `Tried It` boolean field (or first boolean field) live.
    public func guidedTourTryCheckOffStarterItem(in collectionID: UUID) {
        let docs = documents(in: collectionID)
        let targetDoc = docs.first(where: { $0.id == CurioTutorialGuideSpec.startHereDocID }) ?? docs.first
        guard let doc = targetDoc else { return }
        let colFields = fieldsByCollection[collectionID] ?? []
        let boolField = colFields.first(where: { $0.id == CurioTutorialGuideSpec.completedFieldID })
            ?? colFields.first(where: { $0.kind == .checkbox })
        if let field = boolField {
            let currentlyChecked = (doc.values[field.id] == .boolean(true))
            updateDocumentValue(docID: doc.id, fieldID: field.id, value: .boolean(!currentlyChecked))
        }
        isSummaryCollapsed = false
    }

    /// Step 3 Guided Tour helper: opens the linked Welcome Quick Note in the Markdown Note Canvas.
    public func guidedTourOpenLinkedWelcomeNote() {
        ensurePreSavedTutorialGuidesInstalledIfNeeded()
        if let note = documentsByID[CurioTutorialGuideSpec.welcomeLinkedNoteID] {
            selectCollection(note.collectionID, selectingDocumentID: note.id, recordHistory: true)
            return
        }
        if let qnCol = collections.first(where: { $0.containerKind == .quickNotesInbox }),
           let firstNote = documents(in: qnCol.id).first {
            selectCollection(qnCol.id, selectingDocumentID: firstNote.id, recordHistory: true)
        }
    }

    /// Step 4 Guided Tour helper: opens Barcode Studio on Create pre-filled with a live `curio://` QR deep link.
    public func guidedTourOpenBarcodeStudio() {
        coreStore.ensureTutorialStandaloneSavedBarcodesIfNeeded()
        openBarcodeStudio(
            tab: .generate,
            title: "Welcome Note Deep Link",
            payload: CurioTutorialGuideSpec.sampleQRDeepLinkPayload,
            symbology: .qr
        )
    }

    /// Secondary "Skip" action from `CurioWelcomeOnboardingView`:
    /// dismisses Welcome immediately while keeping a quiet Getting Started `TipView` available on Pinned/Home.
    public func skipWelcomeOnboarding() {
        exploreStarterWorkspaceFromWelcome()
    }

    /// Seeds a pre-populated sample collection tailored to `selectedInterest` and completes Welcome.
    public func completeWelcomeOnboardingWithInterestDemo() {
        prepareWorkspaceForTourSession()
        if isDefaultAppStorageRoot {
            ensurePreSavedTutorialGuidesInstalledIfNeeded()
        }
        let interest = tourCoordinator.selectedInterest
        do {
            let seeded = try coreStore.createPrepopulatedInterestDemoCollection(
                for: interest,
                scheduleSync: true
            )
            invalidateCachedSidebarDocumentSnapshots()
            UserDefaults.standard.set(
                seeded.collection.id.uuidString,
                forKey: CurioOnboardingState.activeSampleCollectionIDDefaultsKey
            )
            if let noteID = seeded.starterNoteID {
                UserDefaults.standard.set(
                    noteID.uuidString,
                    forKey: CurioOnboardingState.activeSampleNoteIDDefaultsKey
                )
            } else {
                UserDefaults.standard.removeObject(forKey: CurioOnboardingState.activeSampleNoteIDDefaultsKey)
            }

            isOnboardingTutorialActive = false
            isSummaryCollapsed = false
            setInlineWorkspaceMode(.list, for: seeded.collection.id)
            let firstDoc = seeded.seededDocuments.first?.id
            selectCollection(seeded.collection.id, selectingDocumentID: firstDoc, recordHistory: false)
            if firstDoc != nil {
                isInspectorVisible = true
            }
            UserDefaults.standard.set(false, forKey: CurioOnboardingState.didSkipWalkthroughDefaultsKey)
            tourCoordinator.finishAndPersistCompletion(presentHandoff: false)
            syncTipKitEligibilityState()
        } catch {
            alertBannerMessage = error.localizedDescription
            exploreStarterWorkspaceFromWelcome()
        }
    }

    /// Programmatic 5-step interest walkthrough entry point preserved for automated integration tests.
    public func startInteractiveTourFromWelcome() {
        prepareWorkspaceForTourSession()
        let interest = tourCoordinator.selectedInterest
        do {
            let seeded = try coreStore.createPrepopulatedInterestDemoCollection(
                for: interest,
                scheduleSync: true
            )
            invalidateCachedSidebarDocumentSnapshots()
            isOnboardingTutorialActive = true
            isApplyingTutorialStepTransition = true
            isSummaryCollapsed = false
            setInlineWorkspaceMode(.list, for: seeded.collection.id)
            let firstDoc = seeded.focusDocumentID ?? seeded.seededDocuments.first?.id
            selectCollection(seeded.collection.id, selectingDocumentID: firstDoc, recordHistory: false)
            if firstDoc != nil {
                isInspectorVisible = true
            }
            tourCoordinator.startPrepopulatedInterestDemo(
                interest: interest,
                collectionID: seeded.collection.id,
                focusDocumentID: seeded.focusDocumentID,
                starterNoteID: seeded.starterNoteID
            )
            onboardingTutorialStepIndex = (tourCoordinator.activeStep ?? .cycleViews).rawValue
            isApplyingTutorialStepTransition = false
            syncTipKitEligibilityState()
        } catch {
            alertBannerMessage = error.localizedDescription
            openOnboardingTutorial()
        }
    }

    public func exploreStarterWorkspaceFromWelcome() {
        ensurePreSavedTutorialGuidesInstalledIfNeeded()
        tourCoordinator.exploreStarterWorkspaceNow()
        isOnboardingTutorialActive = false
        if selectedCollectionID == nil && !showingFavoritesOnly {
            openPinnedPage(recordHistory: false)
        }
        syncTipKitEligibilityState()
    }

    /// Cleanly removes an onboarding sample collection and its sample Quick Note if present.
    public func removeActiveOnboardingSampleCollection() {
        let defaults = UserDefaults.standard
        let colID = defaults.string(forKey: CurioOnboardingState.activeSampleCollectionIDDefaultsKey)
            .flatMap(UUID.init(uuidString:))
        var notes = Set<UUID>()
        if let noteID = defaults.string(forKey: CurioOnboardingState.activeSampleNoteIDDefaultsKey)
            .flatMap(UUID.init(uuidString:)) {
            notes.insert(noteID)
        }
        defaults.removeObject(forKey: CurioOnboardingState.activeSampleCollectionIDDefaultsKey)
        defaults.removeObject(forKey: CurioOnboardingState.activeSampleNoteIDDefaultsKey)

        coreStore.removeOnboardingDemoArtifacts(
            collectionID: colID,
            noteIDs: notes,
            scheduleSync: true
        )
        invalidateCachedSidebarDocumentSnapshots()
        if let nextCol = preferredTutorialCollection() {
            let firstDoc = documents(in: nextCol.id).first?.id
            selectCollection(nextCol.id, selectingDocumentID: firstDoc, recordHistory: false)
        }
        syncTipKitEligibilityState()
    }

    public func replayOnboardingFromHelp() {
        prepareWorkspaceForTourSession()
        isOnboardingTutorialActive = false
        CurioTipKitCoordinator.resetPostWelcomeInteractionState()
        tourCoordinator.presentWelcome()
        syncTipKitEligibilityState()
    }

    public func openOnboardingTutorial() {
        prepareWorkspaceForTourSession()
        isOnboardingTutorialActive = true
        isApplyingTutorialStepTransition = true
        tourCoordinator.startTour(at: .makeCollection)
        onboardingTutorialStepIndex = 0
        applyOnboardingTutorialDestination(.createCollection)
        isApplyingTutorialStepTransition = false
        syncTipKitEligibilityState()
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
            showLinkedDevicesSheet = false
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
    }

    private func syncWorkspaceToCoordinatorStep(_ step: OnboardingTourCoordinator.Step) {
        guard !isApplyingTutorialStepTransition else { return }
        isApplyingTutorialStepTransition = true
        defer { isApplyingTutorialStepTransition = false }
        onboardingTutorialStepIndex = step.rawValue
        applyOnboardingTutorialDestination(step.destination)
    }

    public func setOnboardingTutorialStep(_ index: Int) {
        guard !isApplyingTutorialStepTransition else { return }
        let steps = CurioTutorialStep.allSteps
        guard !steps.isEmpty else { return }
        let clamped = min(max(0, index), steps.count - 1)
        isApplyingTutorialStepTransition = true
        defer { isApplyingTutorialStepTransition = false }
        if let typedStep = OnboardingTourCoordinator.Step(rawValue: clamped) {
            tourCoordinator.setStep(typedStep)
        }
        onboardingTutorialStepIndex = clamped
        applyOnboardingTutorialDestination(steps[clamped].destination)
    }

    public func goBackOnboardingTutorialStep() {
        guard let prev = tourCoordinator.previousStepInActiveTrack else { return }
        setOnboardingTutorialStep(prev.rawValue)
    }

    public func advanceOrFinishOnboardingTutorialFromCard() {
        if let next = tourCoordinator.nextStepInActiveTrack {
            setOnboardingTutorialStep(next.rawValue)
        } else {
            finishOnboardingTutorial(presentHandoffCard: tourCoordinator.tourMode == .prepopulatedInterestDemo)
        }
    }

    @discardableResult
    public func handleOnboardingWorkspaceEvent(_ event: OnboardingTourCoordinator.WorkspaceEvent) -> Bool {
        guard isOnboardingTutorialActive, !isApplyingTutorialStepTransition else { return false }
        let handled = tourCoordinator.handleWorkspaceEvent(event)
        if handled && !tourCoordinator.isTourActive {
            finishOnboardingTutorial(presentHandoffCard: tourCoordinator.isCompletionHandoffPresented)
        }
        return handled
    }

    public func finishOnboardingTutorial(presentHandoffCard: Bool = false) {
        CurioFocusHelper.resignActiveTextInput()
        let demoColID = resolvedTutorialCollection()?.id
        isApplyingTutorialStepTransition = true
        if presentHandoffCard {
            tourCoordinator.presentCompletionHandoffAndFinish()
        } else {
            tourCoordinator.finishAndPersistCompletion(presentHandoff: false)
        }
        isApplyingTutorialStepTransition = false

        showNewCollectionSheet = false
        showSchemaDesignerSheet = false
        showSummaryConfigSheet = false
        showChartsSheet = false
        barcodeStudioRequest = nil
        isOnboardingTutorialActive = false

        if let demoColID {
            let firstDoc = documents(in: demoColID).first?.id
            selectCollection(demoColID, selectingDocumentID: firstDoc, recordHistory: false)
            if firstDoc != nil {
                isInspectorVisible = true
            }
        } else if let fallback = preferredTutorialCollection() {
            selectCollection(fallback.id, selectingDocumentID: nil, recordHistory: false)
        }
        syncTipKitEligibilityState()
    }

    public func createFirstCollectionFromOnboardingHandoff() {
        tourCoordinator.dismissCompletionHandoff()
        syncTipKitEligibilityState()
        newCollectionDefaultParentID = nil
        editingCollection = nil
        showNewCollectionSheet = true
    }

    public func keepDemoCollectionFromOnboardingHandoff() {
        tourCoordinator.dismissCompletionHandoff()
        syncTipKitEligibilityState()
    }

    public func removeDemoCollectionFromOnboardingHandoff() {
        let targetColID = tourCoordinator.completedDemoCollectionID
        let targetNotes = tourCoordinator.completedDemoNoteIDs
        tourCoordinator.dismissCompletionHandoff()
        coreStore.removeOnboardingDemoArtifacts(
            collectionID: targetColID,
            noteIDs: targetNotes,
            scheduleSync: true
        )
        invalidateCachedSidebarDocumentSnapshots()
        if let nextCol = preferredTutorialCollection() {
            let firstDoc = documents(in: nextCol.id).first?.id
            selectCollection(nextCol.id, selectingDocumentID: firstDoc, recordHistory: false)
        }
        syncTipKitEligibilityState()
    }

    internal func resolvedTutorialCollection() -> CollectionSchema? {
        if let tutID = tourCoordinator.tutorialCollectionID,
           let col = collections.first(where: { $0.id == tutID && $0.containerKind == .collection }),
           isCollectionUnlocked(col) {
            return col
        }
        let targetName = tourCoordinator.activeInterestBlueprint.collectionName
        if let matchingNamed = collections.last(where: {
            $0.containerKind == .collection
                && isCollectionUnlocked($0)
                && ($0.name.localizedCaseInsensitiveContains(targetName) || $0.name.localizedCaseInsensitiveContains("Sneaker"))
        }) {
            return matchingNamed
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
        if let barcodeField = colFields.first(where: { $0.kind == .barcode }),
           let withoutBarcode = colDocs.last(where: { ($0.values[barcodeField.id]?.stringValue ?? "").isEmpty }) {
            return withoutBarcode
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
                showSummaryConfigSheet = false
                showSchemaDesignerSheet = false
                let seededDocs = coreStore.seedInitialTwoTutorialSneakersIfNeeded(in: targetID, scheduleSync: true)
                invalidateCachedSidebarDocumentSnapshots()
                isSummaryCollapsed = false
                setInlineWorkspaceMode(.list, for: targetID)
                selectCollection(targetID, selectingDocumentID: seededDocs.first?.id, recordHistory: false)
                if seededDocs.first != nil { isInspectorVisible = true }
            }
            _ = handleOnboardingWorkspaceEvent(.schemaProgressUpdated(progress))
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
            showSummaryConfigSheet = false
            showSchemaDesignerSheet = false
            let seededDocs = coreStore.seedInitialTwoTutorialSneakersIfNeeded(in: targetID, scheduleSync: true)
            invalidateCachedSidebarDocumentSnapshots()
            isSummaryCollapsed = false
            setInlineWorkspaceMode(.list, for: targetID)
            selectCollection(targetID, selectingDocumentID: seededDocs.first?.id, recordHistory: false)
            if seededDocs.first != nil { isInspectorVisible = true }
        }
        _ = handleOnboardingWorkspaceEvent(.schemaProgressUpdated(progress))
    }

    public func makeTutorialNewDocumentDraftIfApplicable(in collectionID: UUID) -> DocumentRecord? {
        guard isTutorialStepActive(.addThirdDocument) else { return nil }
        let targetID = tourCoordinator.tutorialCollectionID ?? collectionID
        guard collectionID == targetID else { return nil }
        return coreStore.makeInterestTutorialInteractiveDraft(
            in: collectionID,
            for: tourCoordinator.selectedInterest
        )
    }

    public func notifyTutorialDocumentCommitted(_ document: DocumentRecord, isNewDocument: Bool) {
        guard isOnboardingTutorialActive, isNewDocument,
              tourCoordinator.activeStep == .addThirdDocument else { return }
        let colFields = fieldsByCollection[document.collectionID] ?? []
        let costField = colFields.first { $0.kind == .currency || $0.kind == .decimal }
        let enteredCost: Decimal? = costField.flatMap { cf in
            switch document.values[cf.id] {
            case .currency(let dec): return dec
            case .decimal(let d): return Decimal(d)
            case .integer(let i): return Decimal(i)
            default: return nil
            }
        }
        isSummaryCollapsed = false
        _ = handleOnboardingWorkspaceEvent(.thirdDocumentSaved(documentID: document.id, enteredCost: enteredCost))
    }

    public func notifyTutorialChartsSheetVisibilityChanged(isOpen: Bool) {
        guard isOnboardingTutorialActive else { return }
        if isOpen {
            if tourCoordinator.activeStep == .cycleViews
                && tourCoordinator.isCurrentStepSatisfied
                && tourCoordinator.nextStepInActiveTrack == .viewCharts {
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
        CurioTipKitCoordinator.markNoteLinkUsed()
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

    public func openBarcodeStudioFromDocumentField(
        doc: DocumentRecord,
        field: FieldDefinition,
        payload: String
    ) {
        coreStore.syncDocumentBarcodesToSavedStudio(documentID: doc.id)
        coreStore.ensureTutorialStandaloneSavedBarcodesIfNeeded()
        let resolvedSym: BarcodeSymbologyKind = field.configuration.barcodeSymbology == .auto
            ? BarcodeEngine.inferSymbology(for: payload)
            : field.configuration.barcodeSymbology
        openBarcodeStudio(
            tab: .saved,
            title: doc.primaryTitle(fields: fieldsByCollection[doc.collectionID] ?? []),
            payload: "",
            symbology: resolvedSym
        )
    }

    public func openBarcodeGeneratorForDocumentField(
        doc: DocumentRecord,
        field: FieldDefinition,
        initialCodeOverride: String? = nil
    ) {
        let isTutorialBarcodeStep = isTutorialStepActive(.generateBarcode)
        let bp = tourCoordinator.activeInterestBlueprint
        let defaultCode: String = {
            if let override = initialCodeOverride, !override.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return override
            }
            if isTutorialBarcodeStep {
                return bp.interactiveDraftTargetBarcodeSKU
            }
            return "INV-\(doc.shortID.uppercased())"
        }()
        let resolvedSym: BarcodeSymbologyKind = {
            if field.configuration.barcodeSymbology != .auto {
                return field.configuration.barcodeSymbology
            }
            return isTutorialBarcodeStep ? bp.barcodeSymbology : .code128
        }()
        let colFields = fieldsByCollection[doc.collectionID] ?? []
        let docTitle = doc.primaryTitle(fields: colFields)

        openBarcodeStudio(
            tab: .generate,
            title: docTitle,
            payload: defaultCode,
            symbology: resolvedSym,
            targetLabel: docTitle
        ) { [weak self] nextCode, _ in
            guard let self else { return }
            self.updateDocumentValue(
                docID: doc.id,
                fieldID: field.id,
                value: nextCode.isEmpty ? .empty : .text(nextCode)
            )
            if !nextCode.isEmpty, self.isTutorialStepActive(.generateBarcode) {
                self.coreStore.backfillCompanionInterestDemoBarcodesIfNeeded(
                    in: doc.collectionID,
                    for: self.tourCoordinator.selectedInterest,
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
                tourCoordinator.syncSchemaProgress(coreStore.evaluateTutorialSneakerSchemaProgress(in: col.id))
            }
        case .addSneakerDocument:
            showSchemaDesignerSheet = false
            showSummaryConfigSheet = false
            showChartsSheet = false
            if let col = resolvedTutorialCollection() {
                if tourCoordinator.tourMode == .fullBuilderFlow {
                    _ = coreStore.seedInitialTwoTutorialSneakersIfNeeded(in: col.id, scheduleSync: false)
                }
                isSummaryCollapsed = false
                setInlineWorkspaceMode(.list, for: col.id)
                let firstDocID = documents(in: col.id).first?.id
                selectCollection(col.id, selectingDocumentID: firstDocID, recordHistory: false)
                if firstDocID != nil { isInspectorVisible = true }
            }
        case .exploreViewsAndTable, .exploreCharts:
            documentEditorSession = nil
            if let col = resolvedTutorialCollection(), selectedCollectionID != col.id {
                selectCollection(col.id, selectingDocumentID: documents(in: col.id).first?.id, recordHistory: false)
            }
        case .linkNote, .addBarcodeField, .generateInventoryBarcode:
            showChartsSheet = false
            showSchemaDesignerSheet = false
            if let col = resolvedTutorialCollection() {
                setInlineWorkspaceMode(.list, for: col.id)
                let focusDoc = resolvedTutorialFocusDocument(in: col.id)
                selectCollection(col.id, selectingDocumentID: focusDoc?.id, recordHistory: false)
                if focusDoc != nil { isInspectorVisible = true }
            }
        }
    }
}

// MARK: - Native Inline `TipView` Banner Inside the Active Collection (macOS)

public struct MacSampleReadyInlineTipBanner: View {
    @Bindable var store: WorkspaceStore
    public let collectionID: UUID
    public var insets: EdgeInsets

    public init(
        store: WorkspaceStore,
        collectionID: UUID,
        insets: EdgeInsets = EdgeInsets()
    ) {
        self.store = store
        self.collectionID = collectionID
        self.insets = insets
    }

    private var isStandardCollection: Bool {
        guard let col = store.collections.first(where: { $0.id == collectionID }) else {
            return false
        }
        return col.containerKind == .collection
    }

    public var body: some View {
        if !store.isOnboardingTutorialActive && isStandardCollection {
            CurioNativeCollectionTipGroupView(
                insets: insets,
                onOpenBarcodeStudio: {
                    store.openBarcodeStudio(tab: .scan, title: "", payload: "", symbology: .auto)
                },
                onTrySwitchLayout: {
                    store.guidedTourTrySwitchLayout(for: collectionID)
                },
                onTryCheckOffStarterItem: {
                    store.guidedTourTryCheckOffStarterItem(in: collectionID)
                },
                onOpenLinkedWelcomeNote: {
                    store.guidedTourOpenLinkedWelcomeNote()
                },
                onOpenBarcodeStudioForTour: {
                    store.guidedTourOpenBarcodeStudio()
                }
            )
        }
    }
}

public struct MacPinnedHomeGettingStartedTipBanner: View {
    @Bindable var store: WorkspaceStore

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        if !store.isOnboardingTutorialActive {
            CurioNativeHomeGettingStartedTipView(
                onOpenGettingStarted: {
                    store.openGettingStartedGuide()
                },
                onStartGuidedTour: {
                    store.startInteractiveGuidedTour()
                }
            )
        }
    }
}

// MARK: - macOS Root Welcome Sheet Host (Zero Custom Floating Overlays)

public struct MacOnboardingTutorialCalloutOverlay: View {
    @Bindable var store: WorkspaceStore

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .sheet(
                isPresented: Binding<Bool>(
                    get: { store.isOnboardingWelcomePresented },
                    set: { presented in
                        if !presented && store.isOnboardingWelcomePresented {
                            store.skipWelcomeOnboarding()
                        }
                    }
                )
            ) {
                CurioWelcomeOnboardingView(
                    initialConnectivityMode: store.currentWelcomeInitialConnectivityMode(),
                    onApplyConnectivityMode: { mode in
                        store.applyWelcomeConnectivityChoice(mode)
                    },
                    onGetStarted: {
                        store.completeWelcomeAndOpenGettingStarted()
                    },
                    onStartGuidedTour: {
                        store.startInteractiveGuidedTour()
                    },
                    onSkip: {
                        store.skipWelcomeOnboarding()
                    }
                )
                .interactiveDismissDisabled()
            }
    }
}

// MARK: - macOS Settings -> Minimalist `Help` Subpage

extension CurioSettingsContent {
    var helpCenterSubpage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioFormCard {
                    plainHelpRow(title: "Start Interactive Guided Tour", trailingSymbol: "chevron.forward") {
                        launchGuidedTourFromSettings()
                    }
                    CurioFormDivider()
                    plainHelpRow(title: "Open Getting Started Guide", trailingSymbol: "chevron.forward") {
                        launchGettingStartedFromSettings()
                    }
                    CurioFormDivider()
                    plainHelpRow(title: "Show Welcome Screen…", trailingSymbol: "chevron.forward") {
                        launchWelcomeSetupFromSettings()
                    }
                    CurioFormDivider()
                    plainHelpRow(title: "Restore Getting Started Guides", trailingSymbol: "chevron.forward") {
                        if let onClose {
                            onClose()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                                store.restorePreSavedTutorialGuidesAndPins()
                            }
                        } else {
                            store.restorePreSavedTutorialGuidesAndPins()
                        }
                    }
                    CurioFormDivider()
                    plainHelpRow(title: "Reset Contextual Tips", trailingSymbol: "arrow.counterclockwise") {
                        store.resetContextualTipsFromSettings()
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
                                .font(CurioTypography.rowTitle)
                                .foregroundStyle(.primary)
                            Text(CurioHelpResources.supportEmail)
                                .font(CurioTypography.secondaryMeta)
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
                    .font(CurioTypography.rowTitle)
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: trailingSymbol)
                    .font(CurioTypography.badge)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .curioInteractiveRowStyle()
    }

    func launchGuidedTourFromSettings() {
        if let onClose {
            onClose()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                store.startInteractiveGuidedTour()
            }
        } else {
            DispatchQueue.main.async {
                store.startInteractiveGuidedTour()
            }
        }
    }

    func launchGettingStartedFromSettings() {
        if let onClose {
            onClose()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                store.openGettingStartedGuide()
            }
        } else {
            DispatchQueue.main.async {
                store.openGettingStartedGuide()
            }
        }
    }

    func launchWelcomeSetupFromSettings() {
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
                                .font(CurioTypography.rowTitle)
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.forward")
                                .font(CurioTypography.badge)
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
                            .font(CurioTypography.secondaryMeta)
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
