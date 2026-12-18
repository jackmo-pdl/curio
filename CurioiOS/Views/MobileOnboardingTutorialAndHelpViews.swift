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

// MARK: - Lightweight Root Modifier for iOS / iPadOS First-Launch & Replayable Tutorial

private struct CurioMobileOnboardingHostModifier: ViewModifier {
    @Bindable var store: MobileWorkspaceStore

    func body(content: Content) -> some View {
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
            .sheet(isPresented: $store.showOnboardingTutorialSheet, onDismiss: {
                CurioOnboardingState.markTutorialCompleted()
            }) {
                MobileOnboardingTutorialSheet(store: store)
            }
    }
}

public extension View {
    func curioMobileOnboardingHost(store: MobileWorkspaceStore) -> some View {
        modifier(CurioMobileOnboardingHostModifier(store: store))
    }
}

// MARK: - iOS / iPadOS 6-Step Interactive Onboarding Tutorial Sheet

public struct MobileOnboardingTutorialSheet: View {
    @Bindable var store: MobileWorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    @State private var currentIndex: Int = 0

    private let steps = CurioTutorialStep.allSteps

    public init(store: MobileWorkspaceStore) {
        self.store = store
    }

    private var currentStep: CurioTutorialStep {
        steps[min(max(0, currentIndex), steps.count - 1)]
    }

    private var isLastStep: Bool {
        currentIndex >= steps.count - 1
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TabView(selection: $currentIndex) {
                    ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                        tutorialPage(step)
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                bottomControlsBar
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        completeAndClose(withHaptic: false)
                    } label: {
                        CurioAppleToolbarIcon("xmark")
                    }
                    .accessibilityLabel("Close Tutorial")
                }

                ToolbarItem(placement: .principal) {
                    let step = currentStep
                    HStack(spacing: 5) {
                        Text("Step \(step.stepNumber) of \(steps.count)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color(hex: step.accentHex))
                        Text("·")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                        Text(step.badgeLabel)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Color(hex: step.accentHex).opacity(colorScheme == .dark ? 0.18 : 0.10),
                        in: Capsule()
                    )
                }

                ToolbarItem(placement: .topBarTrailing) {
                    if !isLastStep {
                        Button("Skip") {
                            completeAndClose(withHaptic: false)
                        }
                        .font(.subheadline.weight(.medium))
                    }
                }
            }
        }
    }

    private func tutorialPage(_ step: CurioTutorialStep) -> some View {
        ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: step.accentHex), Color(hex: step.secondaryAccentHex)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 64, height: 64)
                            .shadow(color: Color(hex: step.accentHex).opacity(0.26), radius: 12, x: 0, y: 5)

                        Image(systemName: step.symbolName)
                            .font(.system(size: 27, weight: .semibold))
                            .foregroundStyle(.white)
                            .accessibilityHidden(true)
                    }
                    .padding(.top, 8)

                    Text(step.title)
                        .font(.title2.weight(.bold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.primary)

                    Text(step.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)
                }

                VStack(spacing: 0) {
                    ForEach(Array(step.highlights.enumerated()), id: \.element.id) { idx, item in
                        HStack(alignment: .top, spacing: 13) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(Color(hex: step.accentHex).opacity(colorScheme == .dark ? 0.22 : 0.12))
                                    .frame(width: 34, height: 34)
                                Image(systemName: item.symbolName)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Color(hex: step.accentHex))
                                    .accessibilityHidden(true)
                            }
                            .padding(.top, 1)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.heading)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text(item.detail)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 13)

                        if idx < step.highlights.count - 1 {
                            Divider()
                                .padding(.leading, 63)
                        }
                    }
                }
                .background(
                    Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )

                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: "lightbulb.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color(hex: step.accentHex))
                        .padding(.top, 2)
                        .accessibilityHidden(true)
                    Text(step.mobileTip)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(
                    Color(.secondarySystemGroupedBackground).opacity(0.75),
                    in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                )
            }
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
    }

    private var bottomControlsBar: some View {
        let accent = Color(hex: currentStep.accentHex)
        return VStack(spacing: 14) {
            HStack(spacing: 8) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { idx, step in
                    let isActive = (idx == currentIndex)
                    Button {
                        navigateToStep(idx)
                    } label: {
                        Capsule(style: .continuous)
                            .fill(isActive ? accent : Color.primary.opacity(0.18))
                            .frame(width: isActive ? 22 : 8, height: 8)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 2)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Step \(step.stepNumber) of \(steps.count): \(step.title)")
                }
            }

            HStack(spacing: 12) {
                if currentIndex > 0 {
                    Button {
                        navigateToStep(currentIndex - 1)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "chevron.backward")
                                .font(.subheadline.weight(.semibold))
                            Text("Back")
                                .font(.body.weight(.semibold))
                        }
                        .foregroundStyle(.primary)
                        .frame(minWidth: 96, minHeight: 50)
                        .padding(.horizontal, 14)
                        .background(
                            Color(.secondarySystemGroupedBackground),
                            in: Capsule(style: .continuous)
                        )
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    if isLastStep {
                        completeAndClose(withHaptic: true)
                    } else {
                        navigateToStep(currentIndex + 1)
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(isLastStep ? "Get Started" : "Next")
                            .font(.body.weight(.semibold))
                        Image(systemName: isLastStep ? "checkmark" : "chevron.forward")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(accent, in: Capsule(style: .continuous))
                    .shadow(color: accent.opacity(0.24), radius: 8, y: 3)
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: 520)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 18)
        .background(
            Color(.systemGroupedBackground)
                .overlay(alignment: .top) {
                    Divider().opacity(0.45)
                }
        )
    }

    private func navigateToStep(_ nextIndex: Int) {
        let clamped = min(max(0, nextIndex), steps.count - 1)
        guard clamped != currentIndex else { return }
        if reduceMotion {
            currentIndex = clamped
        } else {
            withAnimation(.snappy(duration: 0.26, extraBounce: 0)) {
                currentIndex = clamped
            }
        }
    }

    private func completeAndClose(withHaptic: Bool) {
        if withHaptic {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        CurioOnboardingState.markTutorialCompleted()
        dismiss()
    }
}

// MARK: - iOS / iPadOS Settings -> `Help` Page (`MobileHelpSettingsPage`)

struct MobileHelpSettingsPage: View {
    @Bindable var store: MobileWorkspaceStore
    var onOpenQuickGuide: (() -> Void)? = nil

    @State private var expandedFAQIDs: Set<String> = [CurioHelpFAQItem.allItems.first?.id ?? ""]

    var body: some View {
        List {
            Section {
                HStack(alignment: .top, spacing: 12) {
                    CurioMobileBadgeIcon(systemName: "questionmark.circle.fill", colorHex: "#5856D6", size: 34)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Curio Help & Support")
                            .font(.subheadline.weight(.semibold))
                        Text("Replay the interactive tutorial, browse step-by-step guides and technical documentation, or email support directly.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                Button {
                    store.openOnboardingTutorial()
                } label: {
                    HStack(spacing: 12) {
                        CurioMobileBadgeIcon(systemName: "sparkles", colorHex: "#007AFF")
                        Text("Run Tutorial")
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "play.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(CurioMobileInteractiveRowButtonStyle())

                if let onOpenQuickGuide {
                    Button {
                        onOpenQuickGuide()
                    } label: {
                        HStack(spacing: 12) {
                            CurioMobileBadgeIcon(systemName: "book.fill", colorHex: "#34C759")
                            Text("Quick Guide")
                                .foregroundStyle(.primary)
                            Spacer()
                            CurioAppleDisclosureChevron()
                        }
                    }
                    .buttonStyle(CurioMobileInteractiveRowButtonStyle())
                } else {
                    NavigationLink {
                        QuickGuideSettingsPage()
                    } label: {
                        HStack(spacing: 12) {
                            CurioMobileBadgeIcon(systemName: "book.fill", colorHex: "#34C759")
                            Text("Quick Guide")
                        }
                    }
                }

                Button {
                    CurioMobileHelpActions.openExternalURL(CurioHelpResources.learnURL)
                } label: {
                    HStack(spacing: 12) {
                        CurioMobileBadgeIcon(systemName: "graduationcap.fill", colorHex: "#FF9500")
                        Text("Learn")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("curiodb.app/learn")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Image(systemName: "arrow.up.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(CurioMobileInteractiveRowButtonStyle())

                Button {
                    CurioMobileHelpActions.openExternalURL(CurioHelpResources.documentationURL)
                } label: {
                    HStack(spacing: 12) {
                        CurioMobileBadgeIcon(systemName: "doc.text.magnifyingglass", colorHex: "#00C7BE")
                        Text("Documentation")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("curiodb.app/docs")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Image(systemName: "arrow.up.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(CurioMobileInteractiveRowButtonStyle())
            } header: {
                CurioMobileSectionHeader("Tutorials & Guides")
            }
            .textCase(nil)

            Section {
                Button {
                    CurioMobileHelpActions.openSupportEmail(store: store)
                } label: {
                    HStack(spacing: 12) {
                        CurioMobileBadgeIcon(systemName: "envelope.fill", colorHex: "#AF52DE")
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Email Support")
                                .foregroundStyle(.primary)
                            Text(CurioHelpResources.supportEmail)
                                .font(.caption.monospaced())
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

                Button {
                    CurioMobileHelpActions.copySupportEmail(store: store)
                } label: {
                    Label("Copy Support Email", systemImage: "doc.on.doc")
                }
            } header: {
                CurioMobileSectionHeader("Contact Support")
            }
            .textCase(nil)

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
                            .padding(.vertical, 4)
                    } label: {
                        HStack(spacing: 12) {
                            CurioMobileBadgeIcon(systemName: item.symbolName, colorHex: item.colorHex)
                            Text(item.question)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                        }
                    }
                }
            } header: {
                CurioMobileSectionHeader("Frequently Asked Questions")
            }
            .textCase(nil)
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Help")
        .navigationBarTitleDisplayMode(.inline)
    }
}
