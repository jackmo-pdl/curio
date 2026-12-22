import AppKit
import CurioCore
import SwiftUI

// MARK: - Inline Interactive Stage Model for macOS Live Walkthrough

public enum MacTutorialInlineStage: Equatable {
    case newCollection
    case fieldsDesigner
    case barcodeStudio(payload: String)
    case webClipsOfflinePreview
    case settings
}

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

// MARK: - macOS Live Guided Walkthrough Navigation Engine (`WorkspaceStore` + `OnboardingTourCoordinator`)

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

    public func presentInitialOnboardingTutorialIfNeeded() {
        guard !didEvaluateInitialOnboardingTutorial else { return }
        guard !isAppLocked else { return }
        didEvaluateInitialOnboardingTutorial = true
        if tourCoordinator.presentOnFirstLaunchIfNeeded(isDefaultStorageRoot: isDefaultAppStorageRoot) {
            if let resumedStep = tourCoordinator.activeStep {
                prepareWorkspaceForTourSession()
                isOnboardingTutorialActive = true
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
        activeTutorialInlineStage = nil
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
            applyOnboardingTutorialDestination(.newCollectionPreview)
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
        withAnimation(reduceMotion ? .easeInOut(duration: 0.16) : .spring(duration: 0.38, bounce: 0.0)) {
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
        withAnimation(reduceMotion ? .easeInOut(duration: 0.16) : .spring(duration: 0.38, bounce: 0.0)) {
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
        isApplyingTutorialStepTransition = true
        tourCoordinator.finishAndPersistCompletion()
        isApplyingTutorialStepTransition = false
        CurioOnboardingHaptics.fireTourCompleted()

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(reduceMotion ? .easeOut(duration: 0.14) : .easeOut(duration: 0.20)) {
            restorePreTutorialInlineModes()
            let returnColID = preTutorialCollectionID
            preTutorialInlineModes = nil
            preTutorialInlineGalleryIDs = nil
            preTutorialCollectionID = nil
            activeTutorialInlineStage = nil
            isOnboardingTutorialActive = false

            showingFavoritesOnly = false
            if let colID = returnColID,
               let col = collections.first(where: { $0.id == colID }),
               isCollectionUnlocked(col),
               !(col.containerKind == .webClips && CurioPrivacyPolicy.shared.isOfflineModeEnabled) {
                selectCollection(colID, selectingDocumentID: nil, recordHistory: false)
            } else if let fallback = preferredTutorialCollection() {
                selectCollection(fallback.id, selectingDocumentID: nil, recordHistory: false)
            }
        }
    }

    private func restorePreTutorialInlineModes() {
        guard let savedModes = preTutorialInlineModes,
              let savedGallery = preTutorialInlineGalleryIDs else { return }
        isSyncingInlineModes = true
        inlineModeByCollectionID = savedModes
        inlineGalleryCollectionIDs = savedGallery
        isSyncingInlineModes = false
    }

    internal func preferredTutorialCollection() -> CollectionSchema? {
        let unlockedStandard = collections.filter {
            $0.containerKind == .collection && isCollectionUnlocked($0)
        }
        if let withDocs = unlockedStandard.first(where: { !coreStore.documents(in: $0.id).isEmpty }) {
            return withDocs
        }
        if let anyStandard = unlockedStandard.first {
            return anyStandard
        }
        return collections.first {
            isCollectionUnlocked($0)
                && !($0.containerKind == .webClips && CurioPrivacyPolicy.shared.isOfflineModeEnabled)
        }
    }

    internal func sampleBarcodeDeepLinkPayload() -> String {
        if let col = preferredTutorialCollection(),
           let doc = coreStore.documents(in: col.id).first {
            return "curio://open?id=\(doc.shortID)"
        }
        return "https://curiodb.app"
    }

    /// Executes a real `CurioCore` two-way `[[Document]]` link insertion inside `Quick Notes` for Step 6 hands-on completion.
    public func performLiveQuickNoteDocumentLinkSample() {
        guard let qn = quickNotesCollection ?? (try? coreStore.ensureQuickNotesInitialized(scheduleSync: false)) else {
            _ = handleOnboardingWorkspaceEvent(.noteDocumentLinkInteracted(noteID: nil))
            return
        }
        let targetTitle: String
        if let col = preferredTutorialCollection(),
           let doc = coreStore.documents(in: col.id).first {
            let fields = coreStore.fields(for: col.id)
            if let titleField = fields.first(where: \.isPrimaryTitle),
               case .text(let t) = doc.values[titleField.id],
               !t.isEmpty {
                targetTitle = t
            } else {
                targetTitle = col.name
            }
        } else {
            targetTitle = "Inventory Item"
        }

        let qnFields = coreStore.fields(for: qn.id)
        if let note = documents(in: qn.id).first,
           let bodyField = qnFields.first(where: { $0.kind == .multilineText }) ?? qnFields.first {
            let existing: String
            if case .text(let s) = note.values[bodyField.id] {
                existing = s
            } else {
                existing = ""
            }
            let updated = existing.contains("[[") ? existing : (existing.isEmpty ? "[[\(targetTitle)]]" : "\(existing)\n[[\(targetTitle)]]")
            updateDocumentValue(docID: note.id, fieldID: bodyField.id, value: .text(updated))
        } else {
            _ = handleOnboardingWorkspaceEvent(.noteDocumentLinkInteracted(noteID: nil))
        }
    }

    private func applyOnboardingTutorialDestination(_ destination: CurioTutorialDestination) {
        inlineDocumentEditSession = nil
        isSidebarVisible = true
        searchQuery = ""
        activeQuickSearchToken = nil

        switch destination {
        case .newCollectionPreview:
            newCollectionDefaultParentID = nil
            if let col = preferredTutorialCollection(), selectedCollectionID != col.id {
                selectCollection(col.id, selectingDocumentID: nil, recordHistory: false)
            }
            activeTutorialInlineStage = .newCollection

        case .fieldsDesignerPreview:
            if let col = preferredTutorialCollection(), selectedCollectionID != col.id {
                selectCollection(col.id, selectingDocumentID: nil, recordHistory: false)
            }
            activeTutorialInlineStage = .fieldsDesigner

        case .documentAndFields:
            activeTutorialInlineStage = nil
            if let col = preferredTutorialCollection() {
                setInlineWorkspaceMode(.list, for: col.id)
                let firstDocID = coreStore.documents(in: col.id).first?.id
                selectCollection(col.id, selectingDocumentID: firstDocID, recordHistory: false)
                if firstDocID != nil {
                    isInspectorVisible = true
                }
            }

        case .viewsAndCharts:
            activeTutorialInlineStage = nil
            if let col = preferredTutorialCollection() {
                selectCollection(col.id, selectingDocumentID: nil, recordHistory: false)
                closeActiveDocument()
                setInlineWorkspaceMode(col.containerKind == .collection ? .table : .gallery, for: col.id)
            }

        case .barcodeStudioPreview:
            activeTutorialInlineStage = .barcodeStudio(payload: sampleBarcodeDeepLinkPayload())

        case .notesPreview:
            activeTutorialInlineStage = nil
            if let qn = quickNotesCollection ?? (try? coreStore.ensureQuickNotesInitialized(scheduleSync: false)) {
                setInlineWorkspaceMode(.list, for: qn.id)
                let firstNoteID = documents(in: qn.id).first?.id
                selectCollection(qn.id, selectingDocumentID: firstNoteID, recordHistory: false)
                if firstNoteID != nil {
                    isInspectorVisible = true
                }
            }

        case .webClipsPreview:
            if !CurioPrivacyPolicy.shared.isOfflineModeEnabled,
               let wc = webClipsCollection ?? (try? coreStore.ensureWebClipsCollection(scheduleSync: false)) {
                activeTutorialInlineStage = nil
                let firstClipID = documents(in: wc.id).first?.id
                selectCollection(wc.id, selectingDocumentID: firstClipID, recordHistory: false)
                if firstClipID != nil {
                    isInspectorVisible = true
                }
            } else {
                activeTutorialInlineStage = .webClipsOfflinePreview
            }

        case .settingsAndSync:
            settingsInitialSubpage = nil
            activeTutorialInlineStage = .settings
        }
    }
}

// MARK: - Live Workspace Quick-Action Anchor Bar for Hands-On Steps 3, 4 & 6 (`MainWorkspaceView`)

public struct MacLiveOnboardingLiveWorkspaceBar: View {
    @Bindable var store: WorkspaceStore
    public let sidebarWidth: CGFloat

    public init(store: WorkspaceStore, sidebarWidth: CGFloat) {
        self.store = store
        self.sidebarWidth = sidebarWidth
    }

    public var body: some View {
        if let activeStep = store.tourCoordinator.activeStep {
            switch activeStep {
            case .addAndLinkItems:
                VStack {
                    HStack {
                        Spacer()
                        Button {
                            if let col = store.preferredTutorialCollection(),
                               let doc = store.coreStore.documents(in: col.id).first {
                                store.toggleFavorite(docID: doc.id)
                            } else {
                                _ = store.handleOnboardingWorkspaceEvent(.itemPinnedToggled(itemID: UUID(), isPinned: true))
                            }
                        } label: {
                            Label("Pin Starter Item", systemImage: "pin.fill")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .frame(height: 30)
                                .background(Color.blue, in: Capsule(style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .curioOnboardingAnchor(.addAndLinkItems, id: "macLivePinAction", shape: .capsule, priority: 25)
                        .padding(.top, CurioTopBarMetrics.height + 10)
                        .padding(.trailing, 24)
                    }
                    Spacer()
                }
            case .viewsAndCharts:
                VStack {
                    HStack(spacing: 6) {
                        Spacer()
                        ForEach([WorkspaceInlineMode.gallery, .kanban, .list], id: \.self) { mode in
                            Button {
                                store.setInlineWorkspaceMode(mode, for: store.selectedCollectionID)
                            } label: {
                                Label(mode.displayName, systemImage: mode.symbolName)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.primary)
                                    .padding(.horizontal, 11)
                                    .frame(height: 28)
                                    .background(.regularMaterial, in: Capsule(style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .curioOnboardingAnchor(.viewsAndCharts, id: "macLiveViewBar", shape: .capsule, priority: 20)
                    .padding(.top, CurioTopBarMetrics.height + 8)
                    .padding(.trailing, 24)
                    Spacer()
                }
            case .notesAndNotebooks:
                VStack {
                    HStack {
                        Spacer()
                        Button {
                            store.performLiveQuickNoteDocumentLinkSample()
                        } label: {
                            Label("Insert [[Document]] Link", systemImage: "link.badge.plus")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .frame(height: 30)
                                .background(Color.blue, in: Capsule(style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .curioOnboardingAnchor(.notesAndNotebooks, id: "macLiveNoteLinkAction", shape: .capsule, priority: 25)
                        .padding(.top, CurioTopBarMetrics.height + 10)
                        .padding(.trailing, 24)
                    }
                    Spacer()
                }
            default:
                EmptyView()
            }
        }
    }
}

// MARK: - Interactive Stage Host for Connected Flow (`Make a Collection -> Modify Fields & Lists`) & Overviews

public struct MacTutorialInlineStageHostView: View {
    @Bindable var store: WorkspaceStore
    public let stage: MacTutorialInlineStage
    public let availableWidth: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    public init(store: WorkspaceStore, stage: MacTutorialInlineStage, availableWidth: CGFloat) {
        self.store = store
        self.stage = stage
        self.availableWidth = availableWidth
    }

    private var stageCalloutOnLeading: Bool {
        switch stage {
        case .newCollection, .barcodeStudio, .webClipsOfflinePreview:
            return true
        case .fieldsDesigner, .settings:
            return false
        }
    }

    public var body: some View {
        let sideBySideFits = availableWidth >= 812

        ZStack {
            Group {
                switch stage {
                case .newCollection:
                    stageCardChrome {
                        MacTutorialNewCollectionPreviewCard(store: store)
                    }
                case .fieldsDesigner:
                    stageCardChrome {
                        MacTutorialFieldsPreviewCard(store: store)
                    }
                case .barcodeStudio(let payload):
                    stageCardChrome {
                        MacTutorialBarcodeStudioPreviewCard(store: store, payload: payload)
                    }
                case .webClipsOfflinePreview:
                    stageCardChrome {
                        MacTutorialWebClipsPreviewCard()
                    }
                case .settings:
                    stageCardChrome {
                        MacTutorialSettingsPreviewCard(store: store)
                    }
                }
            }
            .id(String(describing: stage))
            .transition(.opacity.combined(with: .scale(scale: 0.988)))
            .padding(.top, CurioTopBarMetrics.height - 16)
            .padding(.bottom, sideBySideFits ? 24 : 210)
            .padding(.leading, (sideBySideFits && stageCalloutOnLeading) ? 148 : 16)
            .padding(.trailing, (sideBySideFits && !stageCalloutOnLeading) ? 378 : 16)
            .frame(width: availableWidth, alignment: .center)
        }
        .animation(.easeInOut(duration: 0.28), value: stage)
    }

    private func stageCardChrome<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(nsColor: .windowBackgroundColor))
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.08), lineWidth: 0.85)
            )
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.28 : 0.08), radius: 16, x: 0, y: 6)
    }
}

private struct MacTutorialStageHeaderBar: View {
    let title: String
    var trailingSymbol: String? = nil

    var body: some View {
        HStack {
            Image(systemName: "sparkles")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.blue)
                .frame(width: 24, height: 24)
                .background(Color.blue.opacity(0.11), in: Circle())

            Spacer()

            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary)

            Spacer()

            if let trailingSymbol {
                Image(systemName: trailingSymbol)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.blue)
                    .frame(width: 24, height: 24)
                    .background(Color.blue.opacity(0.12), in: Circle())
            } else {
                Color.clear.frame(width: 24, height: 24)
            }
        }
    }
}

private struct MacTutorialNewCollectionPreviewCard: View {
    @Bindable var store: WorkspaceStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            MacTutorialStageHeaderBar(title: "New collection")

            HStack(spacing: 10) {
                Button {
                    _ = store.handleOnboardingWorkspaceEvent(
                        .collectionTemplateSelected(templateID: "custom", templateName: "Custom Inventory")
                    )
                } label: {
                    topActionTile(icon: "plus", title: "Custom", subtitle: "Start with Title field")
                }
                .buttonStyle(.plain)

                Button {
                    _ = store.handleOnboardingWorkspaceEvent(
                        .collectionTemplateSelected(templateID: "csv-import", templateName: "Spreadsheet Import")
                    )
                } label: {
                    topActionTile(icon: "tablecells.fill", title: "Import CSV", subtitle: "Create from spreadsheet")
                }
                .buttonStyle(.plain)
            }

            Text("Starter Templates — Click One to Configure Fields & Lists")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            let templates = Array(BuiltInTemplates.all.prefix(4))
            CurioFormCard {
                ForEach(Array(templates.enumerated()), id: \.element.id) { idx, bp in
                    Button {
                        _ = store.handleOnboardingWorkspaceEvent(
                            .collectionTemplateSelected(templateID: bp.id, templateName: bp.name)
                        )
                    } label: {
                        HStack(spacing: 11) {
                            Image(systemName: bp.iconName)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Color(hex: bp.accentHex))
                                .frame(width: 22)
                            Text(bp.name)
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "chevron.forward")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                        .frame(height: 38)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if idx < templates.count - 1 {
                        CurioFormDivider()
                    }
                }
            }
            .curioOnboardingAnchor(.makeCollection, id: "macTemplatesCard", shape: .roundedRect(CurioFormMetrics.cardCornerRadius), priority: 30)
        }
        .padding(18)
        .frame(width: 448)
    }

    private func topActionTile(icon: String, title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.blue)
            Text(title)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(.primary)
            Text(subtitle)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .curioGroupedCard(cornerRadius: 12)
    }
}

private struct MacTutorialFieldsPreviewCard: View {
    @Bindable var store: WorkspaceStore
    @State private var showingSelectLists: Bool = false

    private static let sampleKinds: [FieldKind] = [
        .currency, .barcode, .select, .documentReference, .formula
    ]

    private static let sampleSelectLists: [(name: String, options: String)] = [
        ("Order Status", "Listed · Sold · Packed · Shipped"),
        ("Location", "Studio · Home Office · Storage"),
        ("Condition", "Mint · Very Good · Fair")
    ]

    var body: some View {
        let contextName = store.tourCoordinator.connectedTemplateName ?? store.activeCollection?.name ?? "Collection"
        let existing = Array(store.activeFields.prefix(3))

        VStack(alignment: .leading, spacing: 13) {
            MacTutorialStageHeaderBar(title: "\(contextName) · Fields & Lists", trailingSymbol: "slider.horizontal.3")

            HStack(spacing: 6) {
                Button {
                    showingSelectLists = false
                    store.tourCoordinator.setSchemaPreviewTab(isLists: false)
                } label: {
                    Text("Fields (26 Types)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(!showingSelectLists ? .white : .primary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background(!showingSelectLists ? Color.blue : Color.primary.opacity(0.07), in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    showingSelectLists = true
                    store.tourCoordinator.setSchemaPreviewTab(isLists: true)
                } label: {
                    Text("Select Lists (Dropdowns)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(showingSelectLists ? .white : .primary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background(showingSelectLists ? Color.blue : Color.primary.opacity(0.07), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            if showingSelectLists {
                CurioFormCard {
                    ForEach(Array(Self.sampleSelectLists.enumerated()), id: \.offset) { idx, list in
                        Button {
                            _ = store.handleOnboardingWorkspaceEvent(.selectListInspectedOrMutated(listName: list.name))
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(list.name)
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    Text("Use List")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(Color.blue)
                                }
                                Text(list.options)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                            .padding(.vertical, 9)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if idx < Self.sampleSelectLists.count - 1 {
                            CurioFormDivider()
                        }
                    }
                }
                .curioOnboardingAnchor(.modifyFieldsAndLists, id: "macListsCard", shape: .roundedRect(CurioFormMetrics.cardCornerRadius), priority: 30)
            } else {
                if !existing.isEmpty {
                    CurioFormCard {
                        ForEach(Array(existing.enumerated()), id: \.element.id) { idx, field in
                            Button {
                                _ = store.handleOnboardingWorkspaceEvent(.fieldInspectedOrMutated(fieldName: field.name))
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: field.kind.symbolName)
                                        .font(.system(size: 13))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 20)
                                    Text(field.name)
                                        .font(.system(size: 13.5))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(field.kind.displayName)
                                        .font(.system(size: 12))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                                .frame(height: 36)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if idx < existing.count - 1 {
                                CurioFormDivider()
                            }
                        }
                    }
                }

                Text("Add Field Type — Click Any Field to Continue")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)

                CurioFormCard {
                    ForEach(Array(Self.sampleKinds.enumerated()), id: \.element.id) { idx, kind in
                        Button {
                            _ = store.handleOnboardingWorkspaceEvent(.fieldInspectedOrMutated(fieldName: kind.displayName))
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: kind.symbolName)
                                    .font(.system(size: 13))
                                    .foregroundStyle(Color.blue)
                                    .frame(width: 20)
                                Text(kind.displayName)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Color.blue)
                            }
                            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                            .frame(height: 34)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if idx < Self.sampleKinds.count - 1 {
                            CurioFormDivider()
                        }
                    }
                }
                .curioOnboardingAnchor(.modifyFieldsAndLists, id: "macFieldsCard", shape: .roundedRect(CurioFormMetrics.cardCornerRadius), priority: 30)
            }
        }
        .padding(18)
        .frame(width: 444)
    }
}

private struct MacTutorialBarcodeStudioPreviewCard: View {
    @Bindable var store: WorkspaceStore
    let payload: String

    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedSymbology: BarcodeSymbologyKind = .qr
    @State private var catalogMatchBanner: String?

    private var renderedPayload: String {
        switch selectedSymbology {
        case .ean13:
            return "9780441172719"
        case .code128:
            return "SKU-CURIO-034"
        default:
            return payload
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            MacTutorialStageHeaderBar(title: "Barcode Studio", trailingSymbol: "qrcode.viewfinder")

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    ForEach([BarcodeSymbologyKind.qr, .code128, .ean13], id: \.self) { sym in
                        let active = (selectedSymbology == sym)
                        Button {
                            selectedSymbology = sym
                            _ = store.handleOnboardingWorkspaceEvent(.barcodeStudioInteracted(detail: "Rendered \(sym.displayName)"))
                        } label: {
                            Text(sym.displayName)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(active ? .white : .primary)
                                .padding(.horizontal, 10)
                                .frame(height: 25)
                                .background(active ? Color.blue : Color.primary.opacity(0.07), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }

                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white)

                    if let cgImg = BarcodeEngine.renderCGImage(
                        payload: renderedPayload,
                        symbology: selectedSymbology,
                        qrCorrectionLevel: .medium,
                        targetPixelWidth: 320
                    ) {
                        Image(decorative: cgImg, scale: 1.0)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 220, maxHeight: 98)
                            .padding(.vertical, 10)
                    }
                }
                .frame(height: 118)
            }
            .padding(12)
            .curioGroupedCard(cornerRadius: 16)
            .curioOnboardingAnchor(.barcodeStudio, id: "macBarcodeCard", shape: .roundedRect(16), priority: 25)

            Button {
                catalogMatchBanner = "Offline Catalog Hit (< 2 ms) · Dune (9780441172719)"
                _ = store.handleOnboardingWorkspaceEvent(.barcodeStudioInteracted(detail: "Offline Catalog lookup < 2 ms"))
            } label: {
                HStack {
                    Image(systemName: "bolt.horizontal.circle.fill")
                        .foregroundStyle(Color.blue)
                    Text(catalogMatchBanner ?? "Test Offline Catalog Lookup (9780441172719)")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .frame(width: 452)
    }
}

private struct MacTutorialWebClipsPreviewCard: View {
    private static let sampleClips: [(title: String, meta: String)] = [
        ("Studio Monitor Warranty Terms", "Saved via Share Sheet · Linked to Gear"),
        ("Vintage Camera Listing Reference", "Saved via Share Sheet · Linked to Orders"),
        ("Supplier Price Sheet Excerpt", "Sent straight via Share to Note")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Web Clips & Share to Note")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Text(CurioPrivacyPolicy.shared.isOfflineModeEnabled ? "Offline Mode ON" : "Online Enabled")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CurioPrivacyPolicy.shared.isOfflineModeEnabled ? Color.green : Color.blue)
            }

            CurioFormCard {
                ForEach(Array(Self.sampleClips.enumerated()), id: \.offset) { idx, clip in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(clip.title)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.primary)
                        Text(clip.meta)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 10)

                    if idx < Self.sampleClips.count - 1 {
                        CurioFormDivider()
                    }
                }
            }
            .curioOnboardingAnchor(.webClips, id: "macWebClipsCard", shape: .roundedRect(CurioFormMetrics.cardCornerRadius), priority: 25)

            HStack(spacing: 6) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.green)
                Text("0 outbound packets while Offline Mode stays ON")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .frame(width: 452)
    }
}

private struct MacTutorialSettingsPreviewCard: View {
    @Bindable var store: WorkspaceStore

    private static let rows: [(icon: String, hex: String, title: String, value: String)] = [
        ("lock.shield.fill", "#007AFF", "Touch ID & AES-256-GCM Locks", "⌃⌘L"),
        ("qrcode", "#5856D6", "Encrypted QR Device Sync", "60-Digit Verify"),
        ("tablecells.fill", "#34C759", "Numbers, Excel & .curioarchive", "CSV · JSON"),
        ("questionmark.circle.fill", "#636366", "Help → Run Tutorial", "Replay Anytime")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            MacTutorialStageHeaderBar(title: "Settings, Security & Sync")

            CurioFormCard {
                ForEach(Array(Self.rows.enumerated()), id: \.offset) { idx, row in
                    HStack(spacing: 11) {
                        Image(systemName: row.icon)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color(hex: row.hex))
                            .frame(width: 22)
                        Text(row.title)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(row.value)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .frame(height: 40)

                    if idx < Self.rows.count - 1 {
                        CurioFormDivider()
                    }
                }
            }
            .curioOnboardingAnchor(.howItAllConnects, id: "macSettingsCard", shape: .roundedRect(CurioFormMetrics.cardCornerRadius), priority: 25)
        }
        .padding(18)
        .frame(width: 448)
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
            } else if store.isOnboardingTutorialActive {
                let resolvedTarget = CurioOnboardingResolvedPlacement.selectBestTargetRect(
                    from: anchors,
                    for: currentTypedStep,
                    in: proxy
                )
                let approxCardSize = CGSize(width: 368, height: 248)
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

/// Preserved public wrapper for compatibility with any external preview/test callers.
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
        let items = CurioHelpFAQItem.allItems
        CurioFormCard {
            ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                let isExpanded = expandedIDs.contains(item.id)
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            if isExpanded {
                                expandedIDs.remove(item.id)
                            } else {
                                expandedIDs.insert(item.id)
                            }
                        }
                    } label: {
                        HStack(alignment: .center, spacing: 10) {
                            Text(item.question)
                                .font(.system(size: 13))
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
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
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineSpacing(1.5)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                            .padding(.bottom, 11)
                    }
                }

                if idx < items.count - 1 {
                    CurioFormDivider()
                }
            }
        }
    }
}
