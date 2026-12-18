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

// MARK: - macOS 6-Step First-Launch & Replayable Onboarding Tutorial Modal

public struct MacOnboardingTutorialSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    @State private var currentIndex: Int = 0
    @State private var movingForward: Bool = true

    private let steps = CurioTutorialStep.allSteps

    public init(store: WorkspaceStore) {
        self.store = store
    }

    private var currentStep: CurioTutorialStep {
        steps[min(max(0, currentIndex), steps.count - 1)]
    }

    private var isLastStep: Bool {
        currentIndex >= steps.count - 1
    }

    public var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 10)

            Divider()
                .opacity(0.55)

            ScrollView {
                stepContent(currentStep)
                    .id(currentStep.id)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .asymmetric(
                                insertion: .move(edge: movingForward ? .trailing : .leading).combined(with: .opacity),
                                removal: .move(edge: movingForward ? .leading : .trailing).combined(with: .opacity)
                            )
                    )
                    .padding(.horizontal, 22)
                    .padding(.top, 18)
                    .padding(.bottom, 18)
            }

            Divider()
                .opacity(0.55)

            bottomNavigationBar
                .padding(.horizontal, 20)
                .padding(.vertical, 13)
        }
        .frame(width: 524, height: 548)
        .onKeyPress(.leftArrow) {
            guard currentIndex > 0 else { return .ignored }
            goToStep(currentIndex - 1)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            guard !isLastStep else { return .ignored }
            goToStep(currentIndex + 1)
            return .handled
        }
    }

    private var topHeaderBar: some View {
        let step = currentStep
        return HStack(spacing: 10) {
            Button {
                completeAndClose()
            } label: {
                CurioMacToolbarIcon("xmark")
                    .frame(width: 24, height: 24)
            }
            .curioGlassButton(shape: .circle)
            .help("Close Tutorial")
            .accessibilityLabel("Close Tutorial")
            .keyboardShortcut(.cancelAction)

            HStack(spacing: 6) {
                Text("Step \(step.stepNumber) of \(steps.count)")
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(hex: step.accentHex))
                Text("·")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.tertiary)
                Text(step.badgeLabel)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(Color(hex: step.accentHex).opacity(colorScheme == .dark ? 0.18 : 0.10))
            )

            Spacer()

            if !isLastStep {
                Button("Skip") {
                    completeAndClose()
                }
                .curioPillButton(compact: true)
                .help("Skip tutorial")
            }
        }
    }

    private func stepContent(_ step: CurioTutorialStep) -> some View {
        VStack(spacing: 16) {
            VStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: step.accentHex), Color(hex: step.secondaryAccentHex)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 54, height: 54)
                        .shadow(color: Color(hex: step.accentHex).opacity(0.26), radius: 10, x: 0, y: 4)

                    Image(systemName: step.symbolName)
                        .font(.system(size: 23, weight: .semibold))
                        .foregroundStyle(.white)
                }

                Text(step.title)
                    .font(.system(size: 21, weight: .bold))
                    .tracking(-0.3)
                    .multilineTextAlignment(.center)

                Text(step.subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
            }

            CurioFormCard {
                ForEach(Array(step.highlights.enumerated()), id: \.element.id) { idx, item in
                    HStack(alignment: .top, spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color(hex: step.accentHex).opacity(colorScheme == .dark ? 0.20 : 0.12))
                                .frame(width: 30, height: 30)
                            Image(systemName: item.symbolName)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(Color(hex: step.accentHex))
                        }
                        .padding(.top, 1)

                        VStack(alignment: .leading, spacing: 2.5) {
                            Text(item.heading)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.primary)
                            Text(item.detail)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 11)

                    if idx < step.highlights.count - 1 {
                        CurioFormDivider(leadingInset: 56)
                    }
                }
            }

            HStack(alignment: .center, spacing: 8) {
                Image(systemName: "lightbulb.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color(hex: step.accentHex))
                Text(step.macTip)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.07 : 0.04))
            )
        }
    }

    private var bottomNavigationBar: some View {
        let accent = Color(hex: currentStep.accentHex)
        return HStack(spacing: 12) {
            if currentIndex > 0 {
                Button {
                    goToStep(currentIndex - 1)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.backward")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Back")
                    }
                }
                .curioPillButton()
            } else {
                Color.clear
                    .frame(width: 66, height: 28)
            }

            Spacer()

            HStack(spacing: 6) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { idx, step in
                    let isActive = (idx == currentIndex)
                    Button {
                        goToStep(idx)
                    } label: {
                        Capsule(style: .continuous)
                            .fill(isActive ? accent : Color.primary.opacity(0.18))
                            .frame(width: isActive ? 20 : 7, height: 7)
                            .contentShape(Rectangle().inset(by: -4))
                    }
                    .buttonStyle(.plain)
                    .help("Step \(step.stepNumber): \(step.title)")
                    .accessibilityLabel("Step \(step.stepNumber) of \(steps.count): \(step.title)")
                }
            }

            Spacer()

            Button {
                if isLastStep {
                    completeAndClose()
                } else {
                    goToStep(currentIndex + 1)
                }
            } label: {
                HStack(spacing: 5) {
                    Text(isLastStep ? "Get Started" : "Next")
                    Image(systemName: isLastStep ? "checkmark" : "chevron.forward")
                        .font(.system(size: 11, weight: .semibold))
                }
            }
            .curioPillButton(prominent: true)
            .keyboardShortcut(.defaultAction)
        }
    }

    private func goToStep(_ nextIndex: Int) {
        let clamped = min(max(0, nextIndex), steps.count - 1)
        guard clamped != currentIndex else { return }
        movingForward = clamped > currentIndex
        if reduceMotion {
            currentIndex = clamped
        } else {
            withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
                currentIndex = clamped
            }
        }
    }

    private func completeAndClose() {
        CurioOnboardingState.markTutorialCompleted()
        dismiss()
    }
}

// MARK: - macOS Settings -> Help Subpage (`CurioSettingsContent.helpCenterSubpage`)

extension CurioSettingsContent {
    var helpCenterSubpage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioFormCard {
                    HStack(alignment: .top, spacing: 12) {
                        CurioSettingsBadgeIcon(systemName: "questionmark.circle.fill", colorHex: "#5856D6")
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Curio Help & Support")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(.primary)
                            Text("Replay the interactive tutorial, explore step-by-step guides and technical documentation, or contact support directly.")
                                .font(.system(size: 12.5))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(CurioFormMetrics.rowLeadingPadding)
                }

                CurioSectionHeader("Tutorials & Guides")

                CurioFormCard {
                    settingsRow(
                        icon: "sparkles",
                        hex: "#007AFF",
                        title: "Run Tutorial",
                        trailingSymbol: "play.fill"
                    ) {
                        launchOnboardingTutorialFromSettings()
                    }
                    Divider().padding(.leading, 54)
                    settingsRow(
                        icon: "book.fill",
                        hex: "#34C759",
                        title: "Quick Guide"
                    ) {
                        selectedGuideTopic = nil
                        isNavigatingForward = true
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            subpage = .quickGuide
                        }
                    }
                    Divider().padding(.leading, 54)
                    settingsRow(
                        icon: "graduationcap.fill",
                        hex: "#FF9500",
                        title: "Learn",
                        value: "curiodb.app/learn",
                        trailingSymbol: "arrow.up.right"
                    ) {
                        CurioMacHelpActions.openExternalURL(CurioHelpResources.learnURL)
                    }
                    Divider().padding(.leading, 54)
                    settingsRow(
                        icon: "doc.text.magnifyingglass",
                        hex: "#00C7BE",
                        title: "Documentation",
                        value: "curiodb.app/docs",
                        trailingSymbol: "arrow.up.right"
                    ) {
                        CurioMacHelpActions.openExternalURL(CurioHelpResources.documentationURL)
                    }
                }

                CurioSectionHeader("Contact Support")

                CurioFormCard {
                    HStack(spacing: 12) {
                        CurioSettingsBadgeIcon(systemName: "envelope.fill", colorHex: "#AF52DE")

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Direct Email Support")
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(.primary)
                            Text(CurioHelpResources.supportEmail)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }

                        Spacer(minLength: 8)

                        HStack(spacing: 6) {
                            Button("Copy") {
                                CurioMacHelpActions.copySupportEmail(store: store)
                            }
                            .curioPillButton(compact: true)

                            Button("Email…") {
                                CurioMacHelpActions.openSupportEmail(store: store)
                            }
                            .curioPillButton(prominent: true, compact: true)
                        }
                    }
                    .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                    .padding(.vertical, 10)
                }

                CurioSectionHeader("Frequently Asked Questions")

                MacHelpFAQListCard()
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll { settingsHeaderBar }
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
    @State private var expandedIDs: Set<String> = [CurioHelpFAQItem.allItems.first?.id ?? ""]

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
                        HStack(alignment: .center, spacing: 12) {
                            CurioSettingsBadgeIcon(systemName: item.symbolName, colorHex: item.colorHex)
                            Text(item.question)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.forward")
                                .font(.system(size: 11.5, weight: .semibold))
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
                            .padding(.leading, 54)
                            .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
                            .padding(.bottom, 12)
                    }
                }

                if idx < items.count - 1 {
                    CurioFormDivider(leadingInset: 54)
                }
            }
        }
    }
}
