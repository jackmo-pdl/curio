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
        isShowingTutorialInlineSettings = false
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

    private func applyOnboardingTutorialDestination(_ destination: CurioTutorialDestination) {
        restorePreTutorialInlineModes()
        inlineDocumentEditSession = nil
        isSidebarVisible = true
        searchQuery = ""
        activeQuickSearchToken = nil

        switch destination {
        case .collections:
            isShowingTutorialInlineSettings = false
            if let col = preferredTutorialCollection() {
                selectCollection(col.id, selectingDocumentID: nil, recordHistory: false)
                setInlineWorkspaceMode(.list, for: col.id)
                closeActiveDocument()
            } else {
                showingFavoritesOnly = false
                closeActiveDocument()
            }

        case .documentAndFields:
            isShowingTutorialInlineSettings = false
            if let col = preferredTutorialCollection() {
                setInlineWorkspaceMode(.list, for: col.id)
                let firstDocID = coreStore.documents(in: col.id).first?.id
                selectCollection(col.id, selectingDocumentID: firstDocID, recordHistory: false)
                if firstDocID != nil {
                    isInspectorVisible = true
                }
            }

        case .viewsAndCharts:
            isShowingTutorialInlineSettings = false
            if let col = preferredTutorialCollection() {
                selectCollection(col.id, selectingDocumentID: nil, recordHistory: false)
                closeActiveDocument()
                setInlineWorkspaceMode(col.containerKind == .collection ? .table : .gallery, for: col.id)
            }

        case .searchAndPinned:
            isShowingTutorialInlineSettings = false
            openPinnedPage(recordHistory: false)

        case .settingsAndSync:
            settingsInitialSubpage = nil
            isShowingTutorialInlineSettings = true
        }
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

                HStack(spacing: 6) {
                    ForEach(Array(steps.enumerated()), id: \.element.id) { idx, item in
                        let isActive = (idx == currentIndex)
                        Button {
                            goTo(idx)
                        } label: {
                            Circle()
                                .fill(Color.primary.opacity(isActive ? 0.80 : 0.18))
                                .frame(width: 6, height: 6)
                                .contentShape(Rectangle().inset(by: -4))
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
