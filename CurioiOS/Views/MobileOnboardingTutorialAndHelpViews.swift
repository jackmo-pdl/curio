import CurioCore
import SwiftUI
import UIKit

// MARK: - Inline Interactive Stage Model for iOS / iPadOS Live Walkthrough

public enum MobileTutorialInlineStage: Equatable {
    case newCollection
    case fieldsDesigner(collectionID: UUID)
    case barcodeStudio(payload: String)
    case webClipsOfflinePreview
}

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

// MARK: - iOS / iPadOS Live Guided Walkthrough Navigation Engine (`MobileWorkspaceStore` + `OnboardingTourCoordinator`)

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
            applyOnboardingTutorialDestination(.newCollectionPreview)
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

        CurioMobileKeyboardDismisser.dismiss()
        if let typedStep = OnboardingTourCoordinator.Step(rawValue: clamped) {
            tourCoordinator.setStep(typedStep)
        }
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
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
        CurioMobileKeyboardDismisser.dismiss()
        isApplyingTutorialStepTransition = true
        tourCoordinator.finishAndPersistCompletion()
        isApplyingTutorialStepTransition = false
        CurioOnboardingHaptics.fireTourCompleted()

        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        withAnimation(reduceMotion ? .easeOut(duration: 0.14) : .easeOut(duration: 0.20)) {
            if let savedModes = preTutorialInlineModes {
                inlineModeByCollectionID = savedModes
            }
            let returnColID = preTutorialCollectionID
            preTutorialInlineModes = nil
            preTutorialCollectionID = nil
            activeTutorialInlineStage = nil
            isOnboardingTutorialActive = false

            selectedTab = 0
            collectionsNavPath = []
            if let colID = returnColID,
               let col = collections.first(where: { $0.id == colID }),
               isCollectionAccessible(col) {
                selectedCollectionID = colID
                selectedDocumentID = documents(in: colID).first?.id
            } else if let fallback = preferredTutorialCollection() {
                selectedCollectionID = fallback.id
                selectedDocumentID = documents(in: fallback.id).first?.id
            }
        }
    }

    internal func preferredTutorialCollection() -> CollectionSchema? {
        let unlockedStandard = collections.filter {
            $0.containerKind == .collection && isCollectionAccessible($0)
        }
        if let withDocs = unlockedStandard.first(where: { !documents(in: $0.id).isEmpty }) {
            return withDocs
        }
        if let anyStandard = unlockedStandard.first {
            return anyStandard
        }
        return collections.first { isCollectionAccessible($0) }
    }

    internal func sampleBarcodeDeepLinkPayload() -> String {
        if let col = preferredTutorialCollection(),
           let doc = documents(in: col.id).first {
            return "curio://open?id=\(doc.shortID)"
        }
        return "https://curiodb.app"
    }

    /// Inserts a real two-way `[[Document]]` link inside `Quick Notes` for Step 6 hands-on completion.
    public func performLiveQuickNoteDocumentLinkSample() {
        guard let qn = coreStore.quickNotesCollection ?? (try? coreStore.ensureQuickNotesInitialized(scheduleSync: false)) else {
            _ = handleOnboardingWorkspaceEvent(.noteDocumentLinkInteracted(noteID: nil))
            return
        }
        let targetTitle: String
        if let col = preferredTutorialCollection(),
           let doc = documents(in: col.id).first {
            let colFields = fields(for: col.id)
            if let titleField = colFields.first(where: \.isPrimaryTitle),
               case .text(let t) = doc.values[titleField.id],
               !t.isEmpty {
                targetTitle = t
            } else {
                targetTitle = col.name
            }
        } else {
            targetTitle = "Inventory Item"
        }

        let qnFields = fields(for: qn.id)
        if let note = documents(in: qn.id).first,
           let bodyField = qnFields.first(where: { $0.kind == .multilineText }) ?? qnFields.first {
            let existing: String
            if case .text(let s) = note.values[bodyField.id] {
                existing = s
            } else {
                existing = ""
            }
            let updated = existing.contains("[[") ? existing : (existing.isEmpty ? "[[\(targetTitle)]]" : "\(existing)\n[[\(targetTitle)]]")
            updateDocumentField(note.id, fieldID: bodyField.id, value: .text(updated))
        } else {
            _ = handleOnboardingWorkspaceEvent(.noteDocumentLinkInteracted(noteID: nil))
        }
    }

    private func applyOnboardingTutorialDestination(_ destination: CurioTutorialDestination) {
        inlineEditingDocumentID = nil

        switch destination {
        case .newCollectionPreview:
            selectedTab = 0
            collectionsNavPath = []
            activeTutorialInlineStage = .newCollection

        case .fieldsDesignerPreview:
            selectedTab = 0
            collectionsNavPath = []
            if let col = preferredTutorialCollection() {
                selectedCollectionID = col.id
                activeTutorialInlineStage = .fieldsDesigner(collectionID: col.id)
            } else {
                activeTutorialInlineStage = nil
            }

        case .documentAndFields:
            activeTutorialInlineStage = nil
            selectedTab = 0
            if let col = preferredTutorialCollection() {
                selectedCollectionID = col.id
                inlineModeByCollectionID[col.id] = .list
                let firstDocID = documents(in: col.id).first?.id
                selectedDocumentID = firstDocID
                if isCompactHorizontalLayout {
                    collectionsNavPath = firstDocID.map { [.document($0)] } ?? [.collection(col.id)]
                } else {
                    collectionsNavPath = []
                }
            }

        case .viewsAndCharts:
            activeTutorialInlineStage = nil
            selectedTab = 0
            if let col = preferredTutorialCollection() {
                selectedCollectionID = col.id
                selectedDocumentID = nil
                inlineModeByCollectionID[col.id] = (col.containerKind == .collection ? .table : .gallery)
                collectionsNavPath = isCompactHorizontalLayout ? [.collection(col.id)] : []
            }

        case .barcodeStudioPreview:
            selectedTab = 0
            collectionsNavPath = []
            activeTutorialInlineStage = .barcodeStudio(payload: sampleBarcodeDeepLinkPayload())

        case .notesPreview:
            activeTutorialInlineStage = nil
            selectedTab = 0
            if let qn = coreStore.quickNotesCollection ?? (try? coreStore.ensureQuickNotesInitialized(scheduleSync: false)) {
                selectedCollectionID = qn.id
                inlineModeByCollectionID[qn.id] = .list
                let firstNoteID = documents(in: qn.id).first?.id
                selectedDocumentID = firstNoteID
                if isCompactHorizontalLayout {
                    collectionsNavPath = firstNoteID.map { [.document($0)] } ?? [.collection(qn.id)]
                } else {
                    collectionsNavPath = []
                }
            }

        case .webClipsPreview:
            selectedTab = 0
            if !CurioPrivacyPolicy.shared.isOfflineModeEnabled,
               let wc = webClipsCollection ?? (try? coreStore.ensureWebClipsCollection(scheduleSync: false)) {
                activeTutorialInlineStage = nil
                selectedCollectionID = wc.id
                selectedDocumentID = documents(in: wc.id).first?.id
                collectionsNavPath = isCompactHorizontalLayout ? [.collection(wc.id)] : []
            } else {
                collectionsNavPath = []
                activeTutorialInlineStage = .webClipsOfflinePreview
            }

        case .settingsAndSync:
            activeTutorialInlineStage = nil
            collectionsNavPath = []
            settingsNavigationResetID &+= 1
            selectedTab = 3
        }
    }
}

// MARK: - Root Modifier for Non-Blocking Spotlight Anchor Walkthrough & First-Open Welcome (`CurioiOS`)

private struct CurioMobileOnboardingHostModifier: ViewModifier {
    @Bindable var store: MobileWorkspaceStore
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isPadRegular = (horizontalSizeClass == .regular)
        let isWelcome = store.isOnboardingWelcomePresented
        let isTourActive = store.isOnboardingTutorialActive && !store.isAppLocked

        ZStack {
            content
                .allowsHitTesting(!store.isAppLocked)

            if isTourActive, let stage = store.activeTutorialInlineStage {
                MobileTutorialInlineStageOverlay(
                    store: store,
                    stage: stage,
                    isPadRegular: isPadRegular
                )
                .id(String(describing: stage))
                .transition(.opacity)
                .zIndex(5)
            }

            if isTourActive, store.activeTutorialInlineStage == nil {
                MobileLiveOnboardingWorkspaceActionBar(
                    store: store,
                    isPadRegular: isPadRegular
                )
                .zIndex(12)
            }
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
            } else if isTourActive {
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
        .animation(reduceMotion ? .easeOut(duration: 0.16) : .easeInOut(duration: 0.26), value: store.activeTutorialInlineStage)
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

// MARK: - Non-Blocking Live Workspace Quick-Action Anchor Bar (Steps 3, 4 & 6 on iPhone & iPad)

private struct MobileLiveOnboardingWorkspaceActionBar: View {
    @Bindable var store: MobileWorkspaceStore
    let isPadRegular: Bool

    var body: some View {
        if let activeStep = store.tourCoordinator.activeStep {
            VStack {
                HStack {
                    Spacer()
                    switch activeStep {
                    case .addAndLinkItems:
                        Button {
                            if let col = store.preferredTutorialCollection(),
                               let doc = store.documents(in: col.id).first {
                                store.toggleFavorite(doc.id)
                            } else {
                                _ = store.handleOnboardingWorkspaceEvent(.itemPinnedToggled(itemID: UUID(), isPinned: true))
                            }
                        } label: {
                            Label("Pin Starter Item", systemImage: "pin.fill")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .frame(height: 34)
                                .background(Color.blue, in: Capsule(style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .curioOnboardingAnchor(.addAndLinkItems, id: "mobileLivePinAction", shape: .capsule, priority: 25)

                    case .viewsAndCharts:
                        HStack(spacing: 6) {
                            ForEach([MobileWorkspaceInlineMode.gallery, .kanban, .list], id: \.self) { mode in
                                Button {
                                    if let colID = store.selectedCollectionID ?? store.preferredTutorialCollection()?.id {
                                        store.setInlineMode(mode, for: colID)
                                    }
                                } label: {
                                    Label(mode.displayName, systemImage: mode.symbolName)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .padding(.horizontal, 11)
                                        .frame(height: 32)
                                        .background(.regularMaterial, in: Capsule(style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .curioOnboardingAnchor(.viewsAndCharts, id: "mobileLiveViewBar", shape: .capsule, priority: 20)

                    case .notesAndNotebooks:
                        Button {
                            store.performLiveQuickNoteDocumentLinkSample()
                        } label: {
                            Label("Insert [[Document]] Link", systemImage: "link.badge.plus")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .frame(height: 34)
                                .background(Color.blue, in: Capsule(style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .curioOnboardingAnchor(.notesAndNotebooks, id: "mobileLiveNoteLinkAction", shape: .capsule, priority: 25)

                    default:
                        EmptyView()
                    }
                }
                .padding(.top, isPadRegular ? 62 : 54)
                .padding(.horizontal, 16)

                Spacer()
            }
        }
    }
}

// MARK: - Interactive Inline Stages for Connected Flow (`Make a Collection -> Modify Fields & Lists`) & Overviews

private struct MobileTutorialInlineStageOverlay: View {
    @Bindable var store: MobileWorkspaceStore
    let stage: MobileTutorialInlineStage
    let isPadRegular: Bool

    var body: some View {
        GeometryReader { geo in
            let sideBySideFits = isPadRegular && geo.size.width >= 860

            ZStack(alignment: .top) {
                Color(.systemGroupedBackground)
                    .ignoresSafeArea()

                switch stage {
                case .newCollection:
                    MobileTutorialNewCollectionStageView(store: store)
                        .frame(maxWidth: isPadRegular ? 500 : .infinity)
                        .padding(.leading, sideBySideFits ? 372 : 0)
                        .frame(maxWidth: .infinity, alignment: .center)

                case .fieldsDesigner(let colID):
                    MobileTutorialFieldsStageView(store: store, collectionID: colID)
                        .frame(maxWidth: isPadRegular ? 500 : .infinity)
                        .padding(.trailing, sideBySideFits ? 372 : 0)
                        .frame(maxWidth: .infinity, alignment: .center)

                case .barcodeStudio(let payload):
                    MobileTutorialBarcodeStudioStageView(
                        store: store,
                        payload: payload,
                        isPadRegular: isPadRegular,
                        sideBySideFits: sideBySideFits
                    )

                case .webClipsOfflinePreview:
                    MobileTutorialWebClipsPreviewView()
                        .frame(maxWidth: isPadRegular ? 500 : .infinity)
                        .padding(.leading, sideBySideFits ? 372 : 0)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
        }
    }
}

private struct MobileTutorialStageNavHeader: View {
    let title: String
    var trailingSymbol: String? = nil

    var body: some View {
        HStack {
            Image(systemName: "sparkles")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.blue)
                .frame(width: 32, height: 32)
                .background(Color.blue.opacity(0.12), in: Circle())

            Spacer()

            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)

            Spacer()

            if let trailingSymbol {
                Image(systemName: trailingSymbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.blue)
                    .frame(width: 32, height: 32)
                    .background(Color.blue.opacity(0.12), in: Circle())
            } else {
                Color.clear.frame(width: 32, height: 32)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }
}

private struct MobileTutorialNewCollectionStageView: View {
    @Bindable var store: MobileWorkspaceStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            MobileTutorialStageNavHeader(title: "New collection")

            VStack(spacing: 0) {
                Button {
                    _ = store.handleOnboardingWorkspaceEvent(
                        .collectionTemplateSelected(templateID: "custom", templateName: "Custom Inventory")
                    )
                } label: {
                    stageRow(icon: "plus", colorHex: "#007AFF", title: "Custom")
                }
                .buttonStyle(.plain)

                Divider().padding(.leading, 46)

                Button {
                    _ = store.handleOnboardingWorkspaceEvent(
                        .collectionTemplateSelected(templateID: "csv-import", templateName: "Spreadsheet Import")
                    )
                } label: {
                    stageRow(icon: "tablecells.fill", colorHex: "#007AFF", title: "Import CSV")
                }
                .buttonStyle(.plain)
            }
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
            .padding(.horizontal, 16)

            VStack(alignment: .leading, spacing: 6) {
                Text("Templates — Tap One to Configure Fields & Lists")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 20)

                let templates = Array(BuiltInTemplates.all.prefix(4))
                VStack(spacing: 0) {
                    ForEach(Array(templates.enumerated()), id: \.element.id) { idx, bp in
                        Button {
                            _ = store.handleOnboardingWorkspaceEvent(
                                .collectionTemplateSelected(templateID: bp.id, templateName: bp.name)
                            )
                        } label: {
                            stageRow(icon: bp.iconName, colorHex: bp.accentHex, title: bp.name)
                        }
                        .buttonStyle(.plain)

                        if idx < templates.count - 1 {
                            Divider().padding(.leading, 46)
                        }
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                )
                .curioOnboardingAnchor(.makeCollection, id: "mobileTemplatesCard", shape: .roundedRect(14), priority: 30)
                .padding(.horizontal, 16)
            }

            Spacer(minLength: 0)
        }
    }

    private func stageRow(icon: String, colorHex: String, title: String) -> some View {
        HStack(spacing: 12) {
            CurioMobileBadgeIcon(systemName: icon, colorHex: colorHex)
            Text(title)
                .font(.body)
                .foregroundStyle(.primary)
            Spacer()
            CurioAppleDisclosureChevron()
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .contentShape(Rectangle())
    }
}

private struct MobileTutorialFieldsStageView: View {
    @Bindable var store: MobileWorkspaceStore
    let collectionID: UUID
    @State private var showingSelectLists: Bool = false

    private static let catalogPreviewKinds: [FieldKind] = [
        .currency, .barcode, .select, .documentReference, .formula
    ]

    private static let sampleSelectLists: [(name: String, options: String)] = [
        ("Order Status", "Listed · Sold · Packed · Shipped"),
        ("Location", "Studio · Home Office · Storage"),
        ("Condition", "Mint · Very Good · Fair")
    ]

    var body: some View {
        let contextName = store.tourCoordinator.connectedTemplateName ?? store.collections.first(where: { $0.id == collectionID })?.name ?? "Fields"
        let existing = Array(store.fields(for: collectionID).prefix(3))

        VStack(alignment: .leading, spacing: 12) {
            MobileTutorialStageNavHeader(title: "\(contextName) · Schema", trailingSymbol: "slider.horizontal.3")

            HStack(spacing: 8) {
                Button {
                    showingSelectLists = false
                    store.tourCoordinator.setSchemaPreviewTab(isLists: false)
                } label: {
                    Text("Fields (26 Types)")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(!showingSelectLists ? .white : .primary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background(!showingSelectLists ? Color.blue : Color(.tertiarySystemFill), in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    showingSelectLists = true
                    store.tourCoordinator.setSchemaPreviewTab(isLists: true)
                } label: {
                    Text("Select Lists")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(showingSelectLists ? .white : .primary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background(showingSelectLists ? Color.blue : Color(.tertiarySystemFill), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)

            if showingSelectLists {
                VStack(spacing: 0) {
                    ForEach(Array(Self.sampleSelectLists.enumerated()), id: \.offset) { idx, list in
                        Button {
                            _ = store.handleOnboardingWorkspaceEvent(.selectListInspectedOrMutated(listName: list.name))
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(list.name)
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    Text("Use List")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(Color.blue)
                                }
                                Text(list.options)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if idx < Self.sampleSelectLists.count - 1 {
                            Divider().padding(.leading, 14)
                        }
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                )
                .curioOnboardingAnchor(.modifyFieldsAndLists, id: "mobileListsCard", shape: .roundedRect(14), priority: 30)
                .padding(.horizontal, 16)
            } else {
                if !existing.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(existing.enumerated()), id: \.element.id) { idx, field in
                            Button {
                                _ = store.handleOnboardingWorkspaceEvent(.fieldInspectedOrMutated(fieldName: field.name))
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: field.kind.symbolName)
                                        .font(.body)
                                        .foregroundStyle(.secondary)
                                        .frame(width: 22)
                                    Text(field.name)
                                        .font(.body)
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(field.kind.displayName)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                    CurioAppleDisclosureChevron()
                                }
                                .padding(.horizontal, 14)
                                .frame(height: 42)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if idx < existing.count - 1 {
                                Divider().padding(.leading, 48)
                            }
                        }
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(.secondarySystemGroupedBackground))
                    )
                    .padding(.horizontal, 16)
                }

                VStack(spacing: 0) {
                    ForEach(Array(Self.catalogPreviewKinds.enumerated()), id: \.element.id) { idx, kind in
                        Button {
                            _ = store.handleOnboardingWorkspaceEvent(.fieldInspectedOrMutated(fieldName: kind.displayName))
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: kind.symbolName)
                                    .font(.body)
                                    .foregroundStyle(Color.blue)
                                    .frame(width: 22)
                                Text(kind.displayName)
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: "plus.circle.fill")
                                    .foregroundStyle(Color.blue)
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 40)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if idx < Self.catalogPreviewKinds.count - 1 {
                            Divider().padding(.leading, 48)
                        }
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                )
                .curioOnboardingAnchor(.modifyFieldsAndLists, id: "mobileFieldsCard", shape: .roundedRect(14), priority: 30)
                .padding(.horizontal, 16)
            }

            Spacer(minLength: 0)
        }
    }
}

private struct MobileTutorialBarcodeStudioStageView: View {
    @Bindable var store: MobileWorkspaceStore
    let payload: String
    let isPadRegular: Bool
    let sideBySideFits: Bool

    @State private var selectedSymbology: BarcodeSymbologyKind = .qr
    @State private var catalogHitBanner: String?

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
        VStack(spacing: 12) {
            MobileTutorialStageNavHeader(title: "Barcode Studio", trailingSymbol: "qrcode.viewfinder")

            Spacer()
                .frame(height: isPadRegular ? 12 : 212)

            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    ForEach([BarcodeSymbologyKind.qr, .code128, .ean13], id: \.self) { sym in
                        let active = (selectedSymbology == sym)
                        Button {
                            selectedSymbology = sym
                            _ = store.handleOnboardingWorkspaceEvent(.barcodeStudioInteracted(detail: "Rendered \(sym.displayName)"))
                        } label: {
                            Text(sym.displayName)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(active ? .white : .primary)
                                .padding(.horizontal, 12)
                                .frame(height: 28)
                                .background(active ? Color.blue : Color(.tertiarySystemFill), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }

                CurioBarcodePreviewCard(
                    payload: renderedPayload,
                    symbology: selectedSymbology,
                    qrCorrectionLevel: .medium,
                    displaySize: .compact,
                    showsActionRow: false
                )
                .curioOnboardingAnchor(.barcodeStudio, id: "mobileBarcodeCard", shape: .roundedRect(16), priority: 25)

                Button {
                    catalogHitBanner = "Offline Catalog Hit (< 2 ms) · Dune (9780441172719)"
                    _ = store.handleOnboardingWorkspaceEvent(.barcodeStudioInteracted(detail: "Offline Catalog lookup < 2 ms"))
                } label: {
                    HStack {
                        Image(systemName: "bolt.horizontal.circle.fill")
                            .foregroundStyle(Color.blue)
                        Text(catalogHitBanner ?? "Test Offline Catalog Lookup (9780441172719)")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.primary)
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 42)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(.secondarySystemGroupedBackground))
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: isPadRegular ? 470 : 540)
            .padding(.leading, sideBySideFits ? 372 : 0)
            .frame(maxWidth: .infinity, alignment: .center)

            Spacer(minLength: 16)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
    }
}

private struct MobileTutorialWebClipsPreviewView: View {
    private static let sampleClips: [(title: String, meta: String)] = [
        ("Studio Monitor Warranty Terms", "Saved via Share Sheet · Linked to Gear"),
        ("Vintage Camera Listing Reference", "Saved via Share Sheet · Linked to Orders"),
        ("Supplier Price Sheet Excerpt", "Sent straight via Share to Note")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            MobileTutorialStageNavHeader(title: "Web Clips & Share to Note")

            VStack(spacing: 0) {
                ForEach(Array(Self.sampleClips.enumerated()), id: \.offset) { idx, clip in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(clip.title)
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(clip.meta)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)

                    if idx < Self.sampleClips.count - 1 {
                        Divider().padding(.leading, 14)
                    }
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
            .curioOnboardingAnchor(.webClips, id: "mobileWebClipsCard", shape: .roundedRect(14), priority: 25)
            .padding(.horizontal, 16)

            HStack(spacing: 6) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.green)
                Text("0 outbound packets while Offline Mode stays ON")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 20)

            Spacer(minLength: 0)
        }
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
            let cardWidth: CGFloat = isPadRegular ? 368 : min(proxy.size.width - 28, 410)
            let approxCardSize = CGSize(width: cardWidth, height: 244)
            let placement = CurioOnboardingResolvedPlacement.resolve(
                containerSize: proxy.size,
                cardSize: approxCardSize,
                targetRect: resolvedTarget?.rect,
                destination: currentStep.destination,
                formFactor: formFactor,
                topSafeMargin: isPadRegular ? 58 : 54,
                bottomSafeMargin: isPadRegular ? 22 : (store.activeTutorialInlineStage == nil ? 62 : 18)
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

/// Preserved public wrapper for compatibility with any external preview/test callers.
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
