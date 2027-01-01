import CurioCore
import SwiftUI
import TipKit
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

// MARK: - iOS / iPadOS Native Welcome `.fullScreenCover` + Sequential `TipKit` Walkthrough (`MobileWorkspaceStore`)

extension MobileWorkspaceStore {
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
            privacyRefreshRevision &+= 1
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

        selectedTab = 0
        showingPadWorkspaceHome = false
        if let guidesCol = collections.first(where: { $0.id == CurioTutorialGuideSpec.guidesCollectionID }) {
            selectedCollectionID = guidesCol.id
            inlineModeByCollectionID[guidesCol.id] = .list
            selectedDocumentID = documentsByID[CurioTutorialGuideSpec.startHereDocID]?.id
                ?? documents(in: guidesCol.id).first?.id
            collectionsNavPath = isCompactHorizontalLayout ? [.collection(guidesCol.id)] : []
        } else {
            collectionsNavPath = []
        }
        syncTipKitEligibilityState()
    }

    public func restorePreSavedTutorialGuidesAndPins() {
        ensurePreSavedTutorialGuidesInstalledIfNeeded(forcePinReset: true)
        openGettingStartedGuide()
        showToast("Restored Getting Started guides")
    }

    public func resetContextualTipsFromSettings() {
        let hasGuides = collections.contains(where: { $0.id == CurioTutorialGuideSpec.guidesCollectionID })
        CurioTipKitCoordinator.resetAllTips(
            hasCompletedOnboarding: tourCoordinator.hasCompletedTutorial,
            didSkipGettingStarted: tourCoordinator.didSkipInteractiveWalkthrough,
            hasGettingStartedCollection: hasGuides
        )
        showToast("Contextual tips reset")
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
        let current = inlineMode(for: collectionID)
        let next: MobileWorkspaceInlineMode = (current == .gallery) ? .list : .gallery
        setInlineMode(next, for: collectionID)
    }

    /// Step 2 Guided Tour helper: toggles the starter item's `Tried It` boolean field (or first boolean field) live.
    public func guidedTourTryCheckOffStarterItem(in collectionID: UUID) {
        let docs = documents(in: collectionID)
        let targetDoc = docs.first(where: { $0.id == CurioTutorialGuideSpec.startHereDocID }) ?? docs.first
        guard let doc = targetDoc else { return }
        let colFields = fields(for: collectionID)
        let boolField = colFields.first(where: { $0.id == CurioTutorialGuideSpec.completedFieldID })
            ?? colFields.first(where: { $0.kind == .checkbox })
        if let field = boolField {
            let currentlyChecked = (doc.values[field.id] == .boolean(true))
            updateDocumentField(doc.id, fieldID: field.id, value: .boolean(!currentlyChecked))
        }
    }

    /// Step 3 Guided Tour helper: navigates directly to the linked Welcome Quick Note in the Markdown Note Canvas.
    public func guidedTourOpenLinkedWelcomeNote() {
        ensurePreSavedTutorialGuidesInstalledIfNeeded()
        showingPadWorkspaceHome = false
        selectedTab = 0
        if let note = documentsByID[CurioTutorialGuideSpec.welcomeLinkedNoteID] {
            selectedCollectionID = note.collectionID
            selectedDocumentID = note.id
            collectionsNavPath = isCompactHorizontalLayout
                ? [.collection(note.collectionID), .document(note.id)]
                : [.document(note.id)]
            return
        }
        if let qnCol = collections.first(where: { $0.containerKind == .quickNotesInbox }),
           let firstNote = documents(in: qnCol.id).first {
            selectedCollectionID = qnCol.id
            selectedDocumentID = firstNote.id
            collectionsNavPath = isCompactHorizontalLayout
                ? [.collection(qnCol.id), .document(firstNote.id)]
                : [.document(firstNote.id)]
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
    /// dismisses Welcome immediately while keeping a quiet Getting Started `TipView` available on Home.
    public func skipWelcomeOnboarding() {
        exploreStarterWorkspaceFromWelcome()
    }

    /// Seeds a pre-filled sample collection tailored to `selectedInterest` and completes Welcome.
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
            privacyRefreshRevision &+= 1
            scheduleWidgetSnapshotRefresh()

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
            selectedTab = 0
            selectedCollectionID = seeded.collection.id
            inlineModeByCollectionID[seeded.collection.id] = .list
            selectedDocumentID = seeded.seededDocuments.first?.id
            collectionsNavPath = isCompactHorizontalLayout ? [.collection(seeded.collection.id)] : []
            UserDefaults.standard.set(false, forKey: CurioOnboardingState.didSkipWalkthroughDefaultsKey)
            tourCoordinator.finishAndPersistCompletion(presentHandoff: false)
            syncTipKitEligibilityState()
        } catch {
            showToast(error.localizedDescription)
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
            privacyRefreshRevision &+= 1
            scheduleWidgetSnapshotRefresh()
            isOnboardingTutorialActive = true
            isApplyingTutorialStepTransition = true
            selectedTab = 0
            selectedCollectionID = seeded.collection.id
            inlineModeByCollectionID[seeded.collection.id] = .list
            selectedDocumentID = seeded.focusDocumentID ?? seeded.seededDocuments.first?.id
            collectionsNavPath = isCompactHorizontalLayout ? [.collection(seeded.collection.id)] : []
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
            showToast(error.localizedDescription)
            openOnboardingTutorial()
        }
    }

    public func exploreStarterWorkspaceFromWelcome() {
        ensurePreSavedTutorialGuidesInstalledIfNeeded()
        tourCoordinator.exploreStarterWorkspaceNow()
        isOnboardingTutorialActive = false
        selectedTab = 0
        collectionsNavPath = []
        if let guidesCol = collections.first(where: { $0.id == CurioTutorialGuideSpec.guidesCollectionID }) ?? preferredTutorialCollection() {
            selectedCollectionID = guidesCol.id
            inlineModeByCollectionID[guidesCol.id] = .list
            selectedDocumentID = documents(in: guidesCol.id).first?.id
        }
        syncTipKitEligibilityState()
    }

    /// Cleanly removes an onboarding sample collection and sample Quick Note if present.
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
        privacyRefreshRevision &+= 1
        scheduleWidgetSnapshotRefresh()
        if let nextCol = preferredTutorialCollection() {
            selectedCollectionID = nextCol.id
            selectedDocumentID = documents(in: nextCol.id).first?.id
            collectionsNavPath = isCompactHorizontalLayout ? [.collection(nextCol.id)] : []
        } else {
            collectionsNavPath = []
        }
        syncTipKitEligibilityState()
    }

    public func replayOnboardingFromHelp() {
        prepareWorkspaceForTourSession()
        selectedTab = 0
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
        CurioMobileKeyboardDismisser.dismiss()
        barcodeStudioRequest = nil
        showGlobalBarcodeScannerSheet = false
        pendingQuickNewDocRequest = nil
        pendingURLDraftDocument = nil
        showProPaywallSheet = false
        isGlobalSearchPresented = false
        tutorialPresentedFieldsCollectionID = nil
        tutorialPresentedSummaryCollectionID = nil
        tutorialPresentedChartsCollectionID = nil
        activeTutorialModalSheetCount = 0
        _ = try? coreStore.ensureQuickNotesInitialized(scheduleSync: false)
        settingsNavigationResetID &+= 1
    }

    private func syncWorkspaceToCoordinatorStep(_ step: OnboardingTourCoordinator.Step) {
        guard !isApplyingTutorialStepTransition else { return }
        isApplyingTutorialStepTransition = true
        defer { isApplyingTutorialStepTransition = false }
        CurioMobileKeyboardDismisser.dismiss()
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
        CurioMobileKeyboardDismisser.dismiss()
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
        CurioMobileKeyboardDismisser.dismiss()
        let demoColID = resolvedTutorialCollection()?.id
        isApplyingTutorialStepTransition = true
        if presentHandoffCard {
            tourCoordinator.presentCompletionHandoffAndFinish()
        } else {
            tourCoordinator.finishAndPersistCompletion(presentHandoff: false)
        }
        isApplyingTutorialStepTransition = false

        tutorialPresentedFieldsCollectionID = nil
        tutorialPresentedSummaryCollectionID = nil
        tutorialPresentedChartsCollectionID = nil
        barcodeStudioRequest = nil
        activeTutorialModalSheetCount = 0
        isOnboardingTutorialActive = false
        selectedTab = 0

        if let demoColID {
            selectedCollectionID = demoColID
            selectedDocumentID = documents(in: demoColID).first?.id
            collectionsNavPath = isCompactHorizontalLayout ? [.collection(demoColID)] : []
        } else if let fallback = preferredTutorialCollection() {
            selectedCollectionID = fallback.id
            selectedDocumentID = documents(in: fallback.id).first?.id
            collectionsNavPath = []
        }
        syncTipKitEligibilityState()
    }

    public func createFirstCollectionFromOnboardingHandoff() {
        tourCoordinator.dismissCompletionHandoff()
        syncTipKitEligibilityState()
        selectedTab = 0
        collectionsNavPath = []
        showMobileNewCollectionSheetFromOnboarding = true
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
        privacyRefreshRevision &+= 1
        scheduleWidgetSnapshotRefresh()
        if let nextCol = preferredTutorialCollection() {
            selectedCollectionID = nextCol.id
            selectedDocumentID = documents(in: nextCol.id).first?.id
            collectionsNavPath = isCompactHorizontalLayout ? [.collection(nextCol.id)] : []
        } else {
            collectionsNavPath = []
        }
        syncTipKitEligibilityState()
    }

    internal func resolvedTutorialCollection() -> CollectionSchema? {
        if let tutID = tourCoordinator.tutorialCollectionID,
           let col = collections.first(where: { $0.id == tutID && $0.containerKind == .collection }),
           isCollectionAccessible(col) {
            return col
        }
        let targetName = tourCoordinator.activeInterestBlueprint.collectionName
        if let matchingNamed = collections.last(where: {
            $0.containerKind == .collection
                && isCollectionAccessible($0)
                && ($0.name.localizedCaseInsensitiveContains(targetName) || $0.name.localizedCaseInsensitiveContains("Sneaker"))
        }) {
            return matchingNamed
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
        tourCoordinator.syncSchemaProgress(coreStore.evaluateTutorialSneakerSchemaProgress(in: col.id))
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
                tutorialPresentedSummaryCollectionID = nil
                tutorialPresentedFieldsCollectionID = nil
                let seededDocs = coreStore.seedInitialTwoTutorialSneakersIfNeeded(in: targetID, scheduleSync: true)
                privacyRefreshRevision &+= 1
                scheduleWidgetSnapshotRefresh()
                selectedTab = 0
                selectedCollectionID = targetID
                inlineModeByCollectionID[targetID] = .list
                selectedDocumentID = seededDocs.first?.id
                collectionsNavPath = isCompactHorizontalLayout ? [.collection(targetID)] : []
            }
            _ = handleOnboardingWorkspaceEvent(.schemaProgressUpdated(progress))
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
            tutorialPresentedSummaryCollectionID = nil
            tutorialPresentedFieldsCollectionID = nil
            let seededDocs = coreStore.seedInitialTwoTutorialSneakersIfNeeded(in: targetID, scheduleSync: true)
            privacyRefreshRevision &+= 1
            scheduleWidgetSnapshotRefresh()
            selectedTab = 0
            selectedCollectionID = targetID
            inlineModeByCollectionID[targetID] = .list
            selectedDocumentID = seededDocs.first?.id
            collectionsNavPath = isCompactHorizontalLayout ? [.collection(targetID)] : []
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
        let colFields = fields(for: document.collectionID)
        let costField = colFields.first { $0.kind == .currency || $0.kind == .decimal }
        let enteredCost: Decimal? = costField.flatMap { cf in
            switch document.values[cf.id] {
            case .currency(let dec): return dec
            case .decimal(let d): return Decimal(d)
            case .integer(let i): return Decimal(i)
            default: return nil
            }
        }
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

    /// Opens Barcode Studio directly on the `Saved` tab when tapping a barcode inside a read-only Document,
    /// syncing the Document's barcode and ensuring the standalone encoded Barcode Studio guide is present right alongside it.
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
            title: doc.primaryTitle(fields: fields(for: doc.collectionID)),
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
        inlineEditingDocumentID = nil
        selectedTab = 0

        switch destination {
        case .createCollection:
            collectionsNavPath = []
        case .configureFieldsAndSummary:
            if let col = resolvedTutorialCollection() {
                selectedCollectionID = col.id
                tourCoordinator.syncSchemaProgress(coreStore.evaluateTutorialSneakerSchemaProgress(in: col.id))
                collectionsNavPath = isCompactHorizontalLayout ? [.collection(col.id)] : []
            }
        case .addSneakerDocument:
            tutorialPresentedFieldsCollectionID = nil
            tutorialPresentedSummaryCollectionID = nil
            if let col = resolvedTutorialCollection() {
                let seeded = tourCoordinator.tourMode == .fullBuilderFlow
                    ? coreStore.seedInitialTwoTutorialSneakersIfNeeded(in: col.id, scheduleSync: false)
                    : documents(in: col.id)
                selectedCollectionID = col.id
                inlineModeByCollectionID[col.id] = .list
                selectedDocumentID = seeded.first?.id
                collectionsNavPath = isCompactHorizontalLayout ? [.collection(col.id)] : []
            }
        case .exploreViewsAndTable, .exploreCharts:
            if let col = resolvedTutorialCollection() {
                selectedCollectionID = col.id
                collectionsNavPath = isCompactHorizontalLayout ? [.collection(col.id)] : []
            }
        case .linkNote, .generateInventoryBarcode:
            tutorialPresentedFieldsCollectionID = nil
            if let col = resolvedTutorialCollection() {
                selectedCollectionID = col.id
                inlineModeByCollectionID[col.id] = .list
                let focusDoc = resolvedTutorialFocusDocument(in: col.id)
                selectedDocumentID = focusDoc?.id
                if isCompactHorizontalLayout, let docID = focusDoc?.id {
                    collectionsNavPath = [.collection(col.id), .document(docID)]
                } else {
                    collectionsNavPath = isCompactHorizontalLayout ? [.collection(col.id)] : []
                }
            }
        case .addBarcodeField:
            if let col = resolvedTutorialCollection() {
                selectedCollectionID = col.id
                inlineModeByCollectionID[col.id] = .list
                selectedDocumentID = resolvedTutorialFocusDocument(in: col.id)?.id
                collectionsNavPath = isCompactHorizontalLayout ? [.collection(col.id)] : []
            }
        }
    }
}

// MARK: - Native Inline `TipView` Banner & List Row Inside the Active Collection (`CurioiOS`)

public struct MobileInlineWalkthroughTipBanner: View {
    @Bindable var store: MobileWorkspaceStore
    public let collectionID: UUID

    public init(store: MobileWorkspaceStore, collectionID: UUID) {
        self.store = store
        self.collectionID = collectionID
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

public struct MobileOptionalInlineTourHeader: View {
    @Bindable var store: MobileWorkspaceStore
    public let collectionID: UUID
    public var verticalPadding: CGFloat = 6

    public init(store: MobileWorkspaceStore, collectionID: UUID, verticalPadding: CGFloat = 6) {
        self.store = store
        self.collectionID = collectionID
        self.verticalPadding = verticalPadding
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
                insets: EdgeInsets(
                    top: verticalPadding,
                    leading: 16,
                    bottom: verticalPadding,
                    trailing: 16
                ),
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

public struct MobileSampleReadyInlineTipSection: View {
    @Bindable var store: MobileWorkspaceStore
    public let collectionID: UUID

    public init(store: MobileWorkspaceStore, collectionID: UUID) {
        self.store = store
        self.collectionID = collectionID
    }

    private var isStandardCollection: Bool {
        guard let col = store.collections.first(where: { $0.id == collectionID }) else {
            return false
        }
        return col.containerKind == .collection
    }

    public var body: some View {
        if !store.isOnboardingTutorialActive && isStandardCollection {
            CurioNativeCollectionTipListRow(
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

// MARK: - Root `.fullScreenCover` / `.sheet` Host for Single-Screen HIG Welcome Onboarding (`CurioiOS`)

private struct TutorialCollectionIDTarget: Identifiable {
    let id: UUID
}

private struct CurioMobileOnboardingHostModifier: ViewModifier {
    @Bindable var store: MobileWorkspaceStore
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    func body(content: Content) -> some View {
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
            .sheet(
                item: Binding<TutorialCollectionIDTarget?>(
                    get: { store.tutorialPresentedChartsCollectionID.map(TutorialCollectionIDTarget.init(id:)) },
                    set: { store.tutorialPresentedChartsCollectionID = $0?.id }
                )
            ) { target in
                if let col = store.collections.first(where: { $0.id == target.id }) {
                    MobileCollectionChartsSheet(
                        store: store,
                        collection: col,
                        docs: store.documents(in: col.id),
                        fields: store.fields(for: col.id)
                    )
                }
            }
            .sheet(isPresented: $store.showMobileNewCollectionSheetFromOnboarding) {
                MobileNewCollectionSheet(store: store, editingCollection: nil)
            }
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
                .presentationDetents(horizontalSizeClass == .compact ? [.large] : [.large])
                .presentationDragIndicator(.hidden)
                .interactiveDismissDisabled()
            }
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

// MARK: - iOS / iPadOS Settings -> Minimalist `Help` Page

struct MobileHelpSettingsPage: View {
    @Bindable var store: MobileWorkspaceStore
    var onOpenQuickGuide: (() -> Void)? = nil
    var onDismissModal: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expandedFAQIDs: Set<String> = []
    @State private var showQuickGuidePage: Bool = false

    private func dismissSettingsAndPerform(delay: TimeInterval = 0.18, _ action: @escaping @MainActor () -> Void) {
        if let onDismissModal {
            onDismissModal()
        } else {
            dismiss()
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            action()
        }
    }

    var body: some View {
        List {
            Section {
                helpActionRow(title: "Start Interactive Guided Tour", trailingSymbol: "chevron.forward") {
                    dismissSettingsAndPerform {
                        store.startInteractiveGuidedTour()
                    }
                }

                helpActionRow(title: "Open Getting Started Guide", trailingSymbol: "chevron.forward") {
                    dismissSettingsAndPerform {
                        store.openGettingStartedGuide()
                    }
                }

                helpActionRow(title: "Show Welcome Screen…", trailingSymbol: "chevron.forward") {
                    dismissSettingsAndPerform(delay: onDismissModal == nil ? 0.14 : 0.36) {
                        store.replayOnboardingFromHelp()
                    }
                }

                helpActionRow(title: "Restore Getting Started Guides", trailingSymbol: "chevron.forward") {
                    dismissSettingsAndPerform {
                        store.restorePreSavedTutorialGuidesAndPins()
                    }
                }

                helpActionRow(title: "Reset Contextual Tips", trailingSymbol: "arrow.counterclockwise") {
                    store.resetContextualTipsFromSettings()
                }

                helpActionRow(title: "Quick Guide", trailingSymbol: "chevron.forward") {
                    if let onOpenQuickGuide {
                        onOpenQuickGuide()
                    } else {
                        showQuickGuidePage = true
                    }
                }

                helpActionRow(title: "Learn", trailingSymbol: "arrow.up.right") {
                    CurioMobileHelpActions.openExternalURL(CurioHelpResources.learnURL)
                }

                helpActionRow(title: "Documentation", trailingSymbol: "arrow.up.right") {
                    CurioMobileHelpActions.openExternalURL(CurioHelpResources.documentationURL)
                }

                helpActionRow(
                    title: "Contact",
                    subtitle: CurioHelpResources.supportEmail,
                    trailingSymbol: "arrow.up.right"
                ) {
                    CurioMobileHelpActions.openSupportEmail(store: store)
                }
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
                    let isExpanded = expandedFAQIDs.contains(item.id)
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            withAnimation(reduceMotion ? .easeOut(duration: 0.14) : .snappy(duration: 0.20, extraBounce: 0)) {
                                if isExpanded {
                                    expandedFAQIDs.remove(item.id)
                                } else {
                                    expandedFAQIDs.insert(item.id)
                                }
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Text(item.question)
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 8)
                                CurioAppleTrailingAccessoryIcon(
                                    systemName: "chevron.forward",
                                    rotationDegrees: isExpanded ? 90 : 0
                                )
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(CurioMobileInteractiveRowButtonStyle())

                        if isExpanded {
                            Text(item.answer)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.bottom, 2)
                        }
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
        .navigationDestination(isPresented: $showQuickGuidePage) {
            QuickGuideSettingsPage()
        }
    }

    private func helpActionRow(
        title: String,
        subtitle: String? = nil,
        trailingSymbol: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body)
                        .foregroundStyle(.primary)
                    if let subtitle {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                CurioAppleTrailingAccessoryIcon(systemName: trailingSymbol)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(CurioMobileInteractiveRowButtonStyle())
    }
}

// MARK: - Document Detail Mentioned-in-Notes Section (`CurioiOS`)

public struct MobileDocumentLinkedNotesSection: View {
    @Bindable var store: MobileWorkspaceStore
    public let document: DocumentRecord
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    public init(store: MobileWorkspaceStore, document: DocumentRecord) {
        self.store = store
        self.document = document
    }

    public var body: some View {
        let linkedNotes = store.coreStore.notesMentioningDocument(document.id)
        let unlockedNotebooks = store.userNotebooks.filter { store.coreStore.isCollectionUnlocked($0) }
        let isSplit = (horizontalSizeClass == .regular)

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(
                    linkedNotes.isEmpty ? "Linked Notes" : "Linked Notes (\(linkedNotes.count))",
                    systemImage: "note.text"
                )
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)

                Spacer()

                if unlockedNotebooks.isEmpty {
                    Button {
                        store.createAndOpenLinkedNote(for: document, isSplitView: isSplit, embedPreviewCard: true)
                    } label: {
                        Label("New Linked Note", systemImage: "plus")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                } else {
                    Menu {
                        Button {
                            store.createAndOpenLinkedNote(for: document, isSplitView: isSplit, in: nil, embedPreviewCard: true)
                        } label: {
                            Label("New Page in Quick Notes", systemImage: "bolt.horizontal")
                        }

                        Divider()

                        Section("Notebooks") {
                            ForEach(unlockedNotebooks) { nb in
                                Button {
                                    store.createAndOpenLinkedNote(for: document, isSplitView: isSplit, in: nb.id, embedPreviewCard: true)
                                } label: {
                                    Label(nb.name, systemImage: nb.iconName)
                                }
                            }
                        }
                    } label: {
                        Label("New Linked Note", systemImage: "plus")
                            .font(.caption.weight(.semibold))
                    } primaryAction: {
                        store.createAndOpenLinkedNote(for: document, isSplitView: isSplit, embedPreviewCard: true)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                }
            }

            ForEach(linkedNotes) { note in
                let payload = store.coreStore.readNotePayload(for: note)
                let snippet = CurioNoteMarkdownEngine.cleanPreviewSnippet(from: payload.bodyMarkdown, maxLength: 80)
                let containerName = store.collections.first(where: { $0.id == note.collectionID })?.name
                Button {
                    store.selectedCollectionID = note.collectionID
                    store.selectedDocumentID = note.id
                    if horizontalSizeClass != .regular {
                        store.collectionsNavPath.append(.document(note.id))
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "note.text").foregroundStyle(Color(hex: "#FF9500"))
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(payload.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                if let containerName {
                                    Text(containerName)
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.primary.opacity(0.06), in: Capsule())
                                }
                            }
                            if !snippet.isEmpty {
                                Text(snippet).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer()
                        CurioAppleDisclosureChevron()
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
