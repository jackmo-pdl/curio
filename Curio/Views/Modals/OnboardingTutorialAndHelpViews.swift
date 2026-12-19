import AppKit
import CurioCore
import SwiftUI

// MARK: - Inline Preview Stage Model for macOS Live Walkthrough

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

// MARK: - macOS Live Guided Walkthrough Navigation Engine (`WorkspaceStore`)

extension WorkspaceStore {
    public func presentInitialOnboardingTutorialIfNeeded() {
        guard !didEvaluateInitialOnboardingTutorial else { return }
        guard !isAppLocked else { return }
        didEvaluateInitialOnboardingTutorial = true
        if CurioOnboardingState.shouldAutoPresentOnLaunch(isDefaultStorageRoot: isDefaultAppStorageRoot) {
            openOnboardingTutorial()
        }
    }

    public func openOnboardingTutorial() {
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
        if !isOnboardingTutorialActive {
            preTutorialInlineModes = inlineModeByCollectionID
            preTutorialInlineGalleryIDs = inlineGalleryCollectionIDs
            preTutorialCollectionID = selectedCollectionID
        }
        isOnboardingTutorialActive = true
        setOnboardingTutorialStep(0)
    }

    public func setOnboardingTutorialStep(_ index: Int) {
        let steps = CurioTutorialStep.allSteps
        guard !steps.isEmpty else { return }
        let clamped = min(max(0, index), steps.count - 1)
        onboardingTutorialStepIndex = clamped
        applyOnboardingTutorialDestination(steps[clamped].destination)
    }

    public func finishOnboardingTutorial() {
        CurioOnboardingState.markTutorialCompleted()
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

    private func restorePreTutorialInlineModes() {
        guard let savedModes = preTutorialInlineModes,
              let savedGallery = preTutorialInlineGalleryIDs else { return }
        isSyncingInlineModes = true
        inlineModeByCollectionID = savedModes
        inlineGalleryCollectionIDs = savedGallery
        isSyncingInlineModes = false
    }

    private func preferredTutorialCollection() -> CollectionSchema? {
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

    private func sampleBarcodeDeepLinkPayload() -> String {
        if let col = preferredTutorialCollection(),
           let doc = coreStore.documents(in: col.id).first {
            return "curio://open?id=\(doc.shortID)"
        }
        return "https://curiodb.app"
    }

    private func applyOnboardingTutorialDestination(_ destination: CurioTutorialDestination) {
        restorePreTutorialInlineModes()
        inlineDocumentEditSession = nil
        isSidebarVisible = true
        searchQuery = ""
        activeQuickSearchToken = nil

        switch destination {
        case .newCollectionPreview:
            newCollectionDefaultParentID = nil
            if let col = preferredTutorialCollection() {
                selectCollection(col.id, selectingDocumentID: nil, recordHistory: false)
                closeActiveDocument()
            }
            activeTutorialInlineStage = .newCollection

        case .fieldsDesignerPreview:
            if let col = preferredTutorialCollection() {
                selectCollection(col.id, selectingDocumentID: nil, recordHistory: false)
                closeActiveDocument()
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
            if let qn = (try? coreStore.ensureQuickNotesInitialized(scheduleSync: false)) ?? quickNotesCollection {
                let firstNoteID = documents(in: qn.id).first?.id
                selectCollection(qn.id, selectingDocumentID: firstNoteID, recordHistory: false)
                if firstNoteID != nil {
                    isInspectorVisible = true
                }
            }

        case .webClipsPreview:
            if !CurioPrivacyPolicy.shared.isOfflineModeEnabled,
               let wc = (try? coreStore.ensureWebClipsCollection(scheduleSync: false)) ?? webClipsCollection {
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

// MARK: - Inline Workspace Stage Host for Live Feature Previews (`MainWorkspaceView`)

public struct MacTutorialInlineStageHostView: View {
    @Bindable var store: WorkspaceStore
    public let stage: MacTutorialInlineStage
    public let availableWidth: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    public var body: some View {
        let sideBySideFits = availableWidth >= 900

        Group {
            switch stage {
            case .settings:
                CurioSettingsContent(store: store, onClose: nil)
                    .frame(maxWidth: 520)
                    .padding(.trailing, sideBySideFits ? 360 : 0)
                    .frame(width: availableWidth, alignment: .center)

            case .newCollection:
                inlineCardScrollContainer(sideBySideFits: sideBySideFits) {
                    NewCollectionSheet(store: store, editingCollection: nil)
                }

            case .fieldsDesigner:
                inlineCardScrollContainer(sideBySideFits: sideBySideFits) {
                    FieldsManagerSheet(store: store, initialEditMode: false)
                }

            case .barcodeStudio(let payload):
                inlineCardScrollContainer(sideBySideFits: sideBySideFits) {
                    MacBarcodeStudioSheet(
                        store: store,
                        request: MacBarcodeStudioRequest(
                            initialTab: .generate,
                            initialPayload: payload
                        )
                    )
                }

            case .webClipsOfflinePreview:
                inlineCardScrollContainer(sideBySideFits: sideBySideFits) {
                    MacTutorialWebClipsPreviewCard(store: store)
                }
            }
        }
    }

    private func inlineCardScrollContainer<Content: View>(
        sideBySideFits: Bool,
        @ViewBuilder content: () -> Content
    ) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack {
                content()
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(nsColor: .windowBackgroundColor))
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.08), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.28 : 0.08), radius: 16, x: 0, y: 6)
            }
            .padding(.top, CurioTopBarMetrics.height - 20)
            .padding(.bottom, sideBySideFits ? 28 : 210)
            .padding(.trailing, sideBySideFits ? 364 : 0)
            .frame(width: availableWidth)
        }
    }
}

private struct MacTutorialWebClipsPreviewCard: View {
    @Bindable var store: WorkspaceStore

    private static let sampleClips: [(title: String, domain: String, linkedTo: String)] = [
        ("Dieter Rams: Ten Principles for Good Design", "vitsoe.com", "Linked to: Design Library"),
        ("Sourdough Hydration & Fermentation Timing", "kingarthurbaking.com", "Linked to: Home & Recipes"),
        ("Matter 1.4 Thread Border Router Guide", "csa-iot.org", "Linked to: Quick Notes")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Web Clips")
                    .font(.system(size: 16, weight: .semibold))
                Spacer()
                Text(CurioPrivacyPolicy.shared.isOfflineModeEnabled ? "Offline Mode Active" : "Online")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            Text("Pages saved via Safari’s Save to Curio Share Sheet appear in Web Clips and can link straight to your collection documents and notes.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            CurioFormCard {
                ForEach(Array(Self.sampleClips.enumerated()), id: \.offset) { idx, clip in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(clip.title)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.primary)
                        HStack(spacing: 8) {
                            Text(clip.domain)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                            Text("·")
                                .foregroundStyle(.tertiary)
                            Text(clip.linkedTo)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 10)

                    if idx < Self.sampleClips.count - 1 {
                        CurioFormDivider()
                    }
                }
            }

            if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
                Text("Web Clips stays hidden while Offline Mode is on so zero network traffic occurs without your consent.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(22)
        .frame(width: 476)
    }
}

// MARK: - macOS Non-Blocking Floating Walkthrough Card

public struct MacOnboardingTutorialFloatingCard: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private let steps = CurioTutorialStep.allSteps

    public init(store: WorkspaceStore) {
        self.store = store
    }

    private var currentIndex: Int {
        min(max(0, store.onboardingTutorialStepIndex), steps.count - 1)
    }

    private var currentStep: CurioTutorialStep {
        steps[currentIndex]
    }

    private var isLastStep: Bool {
        currentIndex >= steps.count - 1
    }

    public var body: some View {
        let step = currentStep

        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Text("\(step.stepNumber) of \(steps.count)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                Spacer()

                if !isLastStep {
                    Button("Skip") {
                        closeTour()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                }

                Button {
                    closeTour()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Close Tutorial")
                .accessibilityLabel("Close Tutorial")
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(step.title)
                    .font(.system(size: 15.5, weight: .semibold))
                    .foregroundStyle(.primary)

                Text(step.summary)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.primary)
                    .lineSpacing(1.5)
                    .fixedSize(horizontal: false, vertical: true)

                Text(step.macHowTo)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineSpacing(1.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .id(step.id)

            Divider()
                .opacity(0.45)

            HStack(spacing: 10) {
                if currentIndex > 0 {
                    Button("Back") {
                        goTo(currentIndex - 1)
                    }
                    .curioPillButton(compact: true)
                } else {
                    Color.clear
                        .frame(width: 48, height: 24)
                }

                Spacer()

                HStack(spacing: 5) {
                    ForEach(Array(steps.enumerated()), id: \.element.id) { idx, item in
                        let isActive = (idx == currentIndex)
                        Button {
                            goTo(idx)
                        } label: {
                            Circle()
                                .fill(Color.primary.opacity(isActive ? 0.80 : 0.18))
                                .frame(width: 5.5, height: 5.5)
                                .contentShape(Rectangle().inset(by: -3))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Step \(item.stepNumber) of \(steps.count): \(item.title)")
                    }
                }

                Spacer()

                Button(isLastStep ? "Done" : "Next") {
                    if isLastStep {
                        closeTour()
                    } else {
                        goTo(currentIndex + 1)
                    }
                }
                .curioPillButton(prominent: true, compact: true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(width: 348)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.regularMaterial)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(nsColor: .windowBackgroundColor).opacity(colorScheme == .dark ? 0.82 : 0.88))
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.10), lineWidth: 1)
        )
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.36 : 0.14), radius: 18, x: 0, y: 6)
    }

    private func goTo(_ nextIndex: Int) {
        if reduceMotion {
            store.setOnboardingTutorialStep(nextIndex)
        } else {
            withAnimation(.easeInOut(duration: 0.18)) {
                store.setOnboardingTutorialStep(nextIndex)
            }
        }
    }

    private func closeTour() {
        if reduceMotion {
            store.finishOnboardingTutorial()
        } else {
            withAnimation(.easeInOut(duration: 0.16)) {
                store.finishOnboardingTutorial()
            }
        }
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
                store.openOnboardingTutorial()
            }
        } else {
            store.openOnboardingTutorial()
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
