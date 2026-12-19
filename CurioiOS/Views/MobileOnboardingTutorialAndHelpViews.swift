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

// MARK: - iOS / iPadOS Live Guided Walkthrough Navigation Engine (`MobileWorkspaceStore`)

extension MobileWorkspaceStore {
    public func presentInitialOnboardingTutorialIfNeeded() {
        guard !didEvaluateInitialOnboardingTutorial else { return }
        guard !isAppLocked else { return }
        didEvaluateInitialOnboardingTutorial = true
        if CurioOnboardingState.shouldAutoPresentOnLaunch(isDefaultStorageRoot: isDefaultAppStorageRoot) {
            openOnboardingTutorial()
        }
    }

    public func openOnboardingTutorial() {
        if !isOnboardingTutorialActive {
            preTutorialInlineModes = inlineModeByCollectionID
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
        if let savedModes = preTutorialInlineModes {
            inlineModeByCollectionID = savedModes
        }
        let returnColID = preTutorialCollectionID
        preTutorialInlineModes = nil
        preTutorialCollectionID = nil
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

    private func preferredTutorialCollection() -> CollectionSchema? {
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

    private func applyOnboardingTutorialDestination(_ destination: CurioTutorialDestination) {
        if let savedModes = preTutorialInlineModes {
            inlineModeByCollectionID = savedModes
        }
        inlineEditingDocumentID = nil

        switch destination {
        case .collections:
            selectedTab = 0
            if let col = preferredTutorialCollection() {
                selectedCollectionID = col.id
                inlineModeByCollectionID[col.id] = .list
            }
            selectedDocumentID = nil
            collectionsNavPath = []

        case .documentAndFields:
            selectedTab = 0
            if let col = preferredTutorialCollection() {
                selectedCollectionID = col.id
                inlineModeByCollectionID[col.id] = .list
                let firstDocID = documents(in: col.id).first?.id
                selectedDocumentID = firstDocID
                if isCompactHorizontalLayout {
                    if let docID = firstDocID {
                        collectionsNavPath = [.collection(col.id), .document(docID)]
                    } else {
                        collectionsNavPath = [.collection(col.id)]
                    }
                } else {
                    collectionsNavPath = []
                }
            }

        case .viewsAndCharts:
            selectedTab = 0
            if let col = preferredTutorialCollection() {
                selectedCollectionID = col.id
                selectedDocumentID = nil
                inlineModeByCollectionID[col.id] = (col.containerKind == .collection ? .table : .gallery)
                if isCompactHorizontalLayout {
                    collectionsNavPath = [.collection(col.id)]
                } else {
                    collectionsNavPath = []
                }
            }

        case .searchAndPinned:
            if isCompactHorizontalLayout {
                selectedTab = 4
            } else {
                selectedTab = 1
            }

        case .settingsAndSync:
            selectedTab = 3
        }
    }
}

// MARK: - Lightweight Root Modifier for iOS / iPadOS Live Feature Walkthrough Card

private struct CurioMobileOnboardingHostModifier: ViewModifier {
    @Bindable var store: MobileWorkspaceStore
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    func body(content: Content) -> some View {
        let isPadRegular = (horizontalSizeClass == .regular)

        content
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
            .overlay(alignment: isPadRegular ? .bottomTrailing : .bottom) {
                if store.isOnboardingTutorialActive && !store.isAppLocked {
                    MobileOnboardingTutorialFloatingCard(store: store)
                        .padding(.horizontal, isPadRegular ? 20 : 14)
                        .padding(.bottom, isPadRegular ? 20 : 60)
                        .transition(.opacity)
                }
            }
    }
}

public extension View {
    func curioMobileOnboardingHost(store: MobileWorkspaceStore) -> some View {
        modifier(CurioMobileOnboardingHostModifier(store: store))
    }
}

// MARK: - iOS / iPadOS Non-Blocking Floating Walkthrough Card

public struct MobileOnboardingTutorialFloatingCard: View {
    @Bindable var store: MobileWorkspaceStore
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private let steps = CurioTutorialStep.allSteps

    public init(store: MobileWorkspaceStore) {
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
        let isPadRegular = (horizontalSizeClass == .regular)

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("\(step.stepNumber) of \(steps.count)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                Spacer()

                if !isLastStep {
                    Button("Skip") {
                        closeTour()
                    }
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                }

                Button {
                    closeTour()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 26, height: 26)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close Tutorial")
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(step.title)
                    .font(.headline)
                    .foregroundStyle(.primary)

                Text(step.summary)
                    .font(.footnote)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(step.mobileHowTo)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .id(step.id)

            Divider()
                .opacity(0.45)

            HStack(spacing: 10) {
                if currentIndex > 0 {
                    Button {
                        goTo(currentIndex - 1)
                    } label: {
                        Text("Back")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 14)
                            .frame(height: 34)
                            .background(
                                Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.08),
                                in: Capsule(style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                } else {
                    Color.clear
                        .frame(width: 56, height: 34)
                }

                Spacer()

                HStack(spacing: 7) {
                    ForEach(Array(steps.enumerated()), id: \.element.id) { idx, item in
                        let isActive = (idx == currentIndex)
                        Button {
                            goTo(idx)
                        } label: {
                            Circle()
                                .fill(Color.primary.opacity(isActive ? 0.80 : 0.18))
                                .frame(width: 6.5, height: 6.5)
                                .padding(.vertical, 6)
                                .padding(.horizontal, 1)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Step \(item.stepNumber) of \(steps.count): \(item.title)")
                    }
                }

                Spacer()

                Button {
                    if isLastStep {
                        closeTour()
                    } else {
                        goTo(currentIndex + 1)
                    }
                } label: {
                    Text(isLastStep ? "Done" : "Next")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color(.systemBackground))
                        .padding(.horizontal, 16)
                        .frame(height: 34)
                        .background(Color.primary, in: Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .frame(maxWidth: isPadRegular ? 360 : 440)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.regularMaterial)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(.secondarySystemBackground).opacity(colorScheme == .dark ? 0.86 : 0.90))
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.10), lineWidth: 1)
        )
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.36 : 0.14), radius: 16, x: 0, y: 6)
    }

    private func goTo(_ nextIndex: Int) {
        if reduceMotion {
            store.setOnboardingTutorialStep(nextIndex)
        } else {
            withAnimation(.easeInOut(duration: 0.20)) {
                store.setOnboardingTutorialStep(nextIndex)
            }
        }
    }

    private func closeTour() {
        if reduceMotion {
            store.finishOnboardingTutorial()
        } else {
            withAnimation(.easeInOut(duration: 0.18)) {
                store.finishOnboardingTutorial()
            }
        }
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
                    store.openOnboardingTutorial()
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
