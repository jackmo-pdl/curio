import CurioCore
import SwiftUI
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

// MARK: - Directional Spotlight & Anchor Preference System (Mac, iPhone & iPad)

public struct CurioOnboardingSpotlightAnchor {
    public let id: String
    public let step: OnboardingTourCoordinator.Step?
    public let bounds: Anchor<CGRect>
    public let shape: CurioTutorialHighlightShape
    public let priority: Int

    public init(
        id: String,
        step: OnboardingTourCoordinator.Step? = nil,
        bounds: Anchor<CGRect>,
        shape: CurioTutorialHighlightShape = .roundedRect(14),
        priority: Int = 10
    ) {
        self.id = id
        self.step = step
        self.bounds = bounds
        self.shape = shape
        self.priority = priority
    }
}

public struct CurioOnboardingAnchorPreferenceKey: PreferenceKey {
    public static var defaultValue: [CurioOnboardingSpotlightAnchor] { [] }

    public static func reduce(
        value: inout [CurioOnboardingSpotlightAnchor],
        nextValue: () -> [CurioOnboardingSpotlightAnchor]
    ) {
        value.append(contentsOf: nextValue())
    }
}

public extension View {
    /// Anchors a live workspace control as the directional spotlight target for a specific `OnboardingTourCoordinator.Step`.
    func curioOnboardingAnchor(
        _ step: OnboardingTourCoordinator.Step,
        id: String = "primaryTarget",
        shape: CurioTutorialHighlightShape = .roundedRect(14),
        priority: Int = 10,
        isEnabled: Bool = true
    ) -> some View {
        anchorPreference(key: CurioOnboardingAnchorPreferenceKey.self, value: .bounds) { anchor in
            isEnabled
                ? [CurioOnboardingSpotlightAnchor(id: id, step: step, bounds: anchor, shape: shape, priority: priority)]
                : []
        }
    }

    /// Outlines a real UI control with a pulsing luminous gradient halo AND anchors the tutorial spotlight callout to it.
    func curioTutorialTarget(
        _ isActive: Bool,
        step: OnboardingTourCoordinator.Step,
        id: String = "primaryTarget",
        shape: CurioTutorialHighlightShape = .roundedRect(12),
        priority: Int = 30,
        lineWidth: CGFloat = 2.1,
        insetPadding: CGFloat = 2
    ) -> some View {
        self
            .curioTutorialGradientOutline(
                isActive,
                shape: shape,
                lineWidth: lineWidth,
                insetPadding: insetPadding
            )
            .curioOnboardingAnchor(
                step,
                id: id,
                shape: shape,
                priority: priority,
                isEnabled: isActive
            )
    }
}

public enum CurioOnboardingFormFactor: Equatable, Sendable {
    case macDesktop
    case padRegular
    case phoneCompact
}

public struct CurioTutorialChecklistPillItem: Equatable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let isDone: Bool
    public let isCurrent: Bool

    public init(id: String, title: String, isDone: Bool, isCurrent: Bool) {
        self.id = id
        self.title = title
        self.isDone = isDone
        self.isCurrent = isCurrent
    }
}

@MainActor
public enum CurioOnboardingHaptics {
    public static func fireStepSatisfied() {
        #if os(iOS)
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        #elseif os(macOS)
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        #endif
    }

    public static func fireTourCompleted() {
        #if os(iOS)
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        #elseif os(macOS)
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .default)
        #endif
    }
}

public struct CurioOnboardingPointerCaret: Shape {
    public let edge: CurioTutorialPointerEdge

    public init(edge: CurioTutorialPointerEdge) {
        self.edge = edge
    }

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        switch edge {
        case .top:
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        case .bottom:
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        case .leading:
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        case .trailing:
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        }
        path.closeSubpath()
        return path
    }
}

public struct CurioOnboardingResolvedPlacement: Equatable, Sendable {
    public let cardOrigin: CGPoint
    public let pointerEdge: CurioTutorialPointerEdge
    public let caretOffset: CGFloat
    public let targetRect: CGRect?

    public static func resolve(
        containerSize: CGSize,
        cardSize: CGSize,
        targetRect: CGRect?,
        destination: CurioTutorialDestination,
        formFactor: CurioOnboardingFormFactor,
        topSafeMargin: CGFloat,
        bottomSafeMargin: CGFloat,
        leadingSidebarWidth: CGFloat = 0
    ) -> CurioOnboardingResolvedPlacement {
        let horizontalMargin: CGFloat = (formFactor == .phoneCompact) ? 14 : 20
        let gap: CGFloat = 12
        let minX = horizontalMargin
        let maxX = max(minX, containerSize.width - cardSize.width - horizontalMargin)
        let minY = topSafeMargin
        let maxY = max(minY, containerSize.height - cardSize.height - bottomSafeMargin)

        if let rect = targetRect,
           rect.width > 6,
           rect.height > 6,
           rect.maxX > 0,
           rect.maxY > 0,
           rect.minX < containerSize.width,
           rect.minY < containerSize.height {
            let spaceBelow = containerSize.height - bottomSafeMargin - rect.maxY
            let spaceAbove = rect.minY - topSafeMargin
            let spaceTrailing = containerSize.width - horizontalMargin - rect.maxX
            let spaceLeading = rect.minX - horizontalMargin

            if formFactor == .phoneCompact {
                let placeBelow = (spaceBelow >= cardSize.height + gap) || (spaceBelow >= spaceAbove)
                let rawX = rect.midX - (cardSize.width * 0.5)
                let clampedX = min(max(rawX, minX), maxX)
                let rawY = placeBelow ? (rect.maxY + gap) : (rect.minY - cardSize.height - gap)
                let clampedY = min(max(rawY, minY), maxY)
                let caret = min(max(rect.midX - (clampedX + cardSize.width * 0.5), -(cardSize.width * 0.36)), cardSize.width * 0.36)
                return CurioOnboardingResolvedPlacement(
                    cardOrigin: CGPoint(x: clampedX, y: clampedY),
                    pointerEdge: placeBelow ? .top : .bottom,
                    caretOffset: caret,
                    targetRect: rect
                )
            }

            // Wide layouts (Mac & iPad Regular): prefer side placement when room permits so vertical lists stay completely clear.
            if spaceTrailing >= cardSize.width + gap {
                let clampedX = min(max(rect.maxX + gap, minX), maxX)
                let clampedY = min(max(rect.midY - cardSize.height * 0.5, minY), maxY)
                let caret = min(max(rect.midY - (clampedY + cardSize.height * 0.5), -(cardSize.height * 0.34)), cardSize.height * 0.34)
                return CurioOnboardingResolvedPlacement(
                    cardOrigin: CGPoint(x: clampedX, y: clampedY),
                    pointerEdge: .leading,
                    caretOffset: caret,
                    targetRect: rect
                )
            } else if spaceLeading >= cardSize.width + gap {
                let clampedX = min(max(rect.minX - cardSize.width - gap, minX), maxX)
                let clampedY = min(max(rect.midY - cardSize.height * 0.5, minY), maxY)
                let caret = min(max(rect.midY - (clampedY + cardSize.height * 0.5), -(cardSize.height * 0.34)), cardSize.height * 0.34)
                return CurioOnboardingResolvedPlacement(
                    cardOrigin: CGPoint(x: clampedX, y: clampedY),
                    pointerEdge: .trailing,
                    caretOffset: caret,
                    targetRect: rect
                )
            } else if spaceBelow >= cardSize.height + gap || spaceBelow >= spaceAbove {
                let clampedX = min(max(rect.midX - cardSize.width * 0.5, minX), maxX)
                let clampedY = min(max(rect.maxY + gap, minY), maxY)
                let caret = min(max(rect.midX - (clampedX + cardSize.width * 0.5), -(cardSize.width * 0.36)), cardSize.width * 0.36)
                return CurioOnboardingResolvedPlacement(
                    cardOrigin: CGPoint(x: clampedX, y: clampedY),
                    pointerEdge: .top,
                    caretOffset: caret,
                    targetRect: rect
                )
            } else {
                let clampedX = min(max(rect.midX - cardSize.width * 0.5, minX), maxX)
                let clampedY = min(max(rect.minY - cardSize.height - gap, minY), maxY)
                let caret = min(max(rect.midX - (clampedX + cardSize.width * 0.5), -(cardSize.width * 0.36)), cardSize.width * 0.36)
                return CurioOnboardingResolvedPlacement(
                    cardOrigin: CGPoint(x: clampedX, y: clampedY),
                    pointerEdge: .bottom,
                    caretOffset: caret,
                    targetRect: rect
                )
            }
        }

        // Semantic Zone Fallback when no target anchor is mounted in the current viewport
        let zone = (formFactor == .phoneCompact) ? destination.compactCalloutZone : destination.wideCalloutZone
        let pointer = (formFactor == .phoneCompact) ? destination.compactPointerEdge : destination.widePointerEdge
        let leadingX = (formFactor == .macDesktop && leadingSidebarWidth > 40)
            ? min(max(minX, leadingSidebarWidth - 24), maxX)
            : minX
        let centerX = min(max((containerSize.width - cardSize.width) * 0.5, minX), maxX)

        let origin: CGPoint
        switch zone {
        case .top:
            origin = CGPoint(x: centerX, y: minY)
        case .bottom:
            origin = CGPoint(x: centerX, y: maxY)
        case .topLeading:
            origin = CGPoint(x: leadingX, y: minY)
        case .topTrailing:
            origin = CGPoint(x: maxX, y: minY)
        case .bottomLeading:
            origin = CGPoint(x: leadingX, y: maxY)
        case .bottomTrailing:
            origin = CGPoint(x: maxX, y: maxY)
        }
        return CurioOnboardingResolvedPlacement(
            cardOrigin: origin,
            pointerEdge: pointer,
            caretOffset: 0,
            targetRect: nil
        )
    }

    public static func selectBestTargetRect(
        from entries: [CurioOnboardingSpotlightAnchor],
        for step: OnboardingTourCoordinator.Step,
        in proxy: GeometryProxy
    ) -> (rect: CGRect, shape: CurioTutorialHighlightShape)? {
        let containerW = proxy.size.width
        let containerH = proxy.size.height
        let matchingExplicit = entries
            .filter { $0.step == step }
            .sorted { $0.priority > $1.priority }
        for candidate in matchingExplicit {
            let rect = proxy[candidate.bounds]
            if rect.width > 6, rect.height > 6,
               rect.maxX > 0, rect.maxY > 0,
               rect.minX < containerW, rect.minY < containerH {
                return (rect, candidate.shape)
            }
        }

        let fallbackHighlighted = entries
            .filter { $0.step == nil }
            .sorted { $0.priority > $1.priority }
        for candidate in fallbackHighlighted {
            let rect = proxy[candidate.bounds]
            if rect.width > 6, rect.height > 6,
               rect.maxX > 0, rect.maxY > 0,
               rect.minX < containerW, rect.minY < containerH {
                return (rect, candidate.shape)
            }
        }
        return nil
    }
}

// MARK: - Pulsing Pass-Through Spotlight Target Halo (`allowsHitTesting(false)`)

public struct CurioOnboardingSpotlightHaloView: View {
    public let rect: CGRect
    public let shape: CurioTutorialHighlightShape

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse: Bool = false

    public init(rect: CGRect, shape: CurioTutorialHighlightShape) {
        self.rect = rect
        self.shape = shape
    }

    public var body: some View {
        let padded = rect.insetBy(dx: -4, dy: -4)
        let outerPadded = rect.insetBy(dx: -8, dy: -8)

        ZStack {
            haloOutline(lineWidth: 2.8, extraRadius: 6)
                .frame(width: max(16, outerPadded.width), height: max(16, outerPadded.height))
                .opacity(reduceMotion ? 0.24 : (pulse ? 0.54 : 0.14))
                .blur(radius: reduceMotion ? 2 : (pulse ? 4.5 : 1.5))

            haloOutline(lineWidth: 2.3, extraRadius: 3)
                .frame(width: max(12, padded.width), height: max(12, padded.height))
        }
        .shadow(
            color: Color(hex: "#0A84FF").opacity(
                colorScheme == .dark
                    ? (pulse ? 0.65 : 0.36)
                    : (pulse ? 0.44 : 0.22)
            ),
            radius: pulse ? 14 : 8,
            x: 0,
            y: 2
        )
        .position(x: padded.midX, y: padded.midY)
        .allowsHitTesting(false)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.05).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }

    @ViewBuilder
    private func haloOutline(lineWidth: CGFloat, extraRadius: CGFloat) -> some View {
        switch shape {
        case .circle:
            Circle()
                .strokeBorder(CurioTutorialGradientPalette.outlineGradient, lineWidth: lineWidth)
        case .capsule:
            Capsule(style: .continuous)
                .strokeBorder(CurioTutorialGradientPalette.outlineGradient, lineWidth: lineWidth)
        case .roundedRect(let radius):
            RoundedRectangle(cornerRadius: radius + extraRadius, style: .continuous)
                .strokeBorder(CurioTutorialGradientPalette.outlineGradient, lineWidth: lineWidth)
        }
    }
}

// MARK: - First-Open Welcome Card

public struct CurioFirstOpenWelcomeCardView: View {
    public let isOfflineModeOn: Bool
    public let formFactor: CurioOnboardingFormFactor
    public let onStartTour: () -> Void
    public let onExploreWorkspace: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var isHeadlineFocused: Bool

    private static let bulletIcons: [String] = [
        "shoe.fill",
        "slider.horizontal.3",
        "chart.bar.xaxis",
        "barcode.viewfinder",
        "lock.shield.fill"
    ]

    public init(
        isOfflineModeOn: Bool = CurioPrivacyPolicy.shared.isOfflineModeEnabled,
        formFactor: CurioOnboardingFormFactor,
        onStartTour: @escaping () -> Void,
        onExploreWorkspace: @escaping () -> Void
    ) {
        self.isOfflineModeOn = isOfflineModeOn
        self.formFactor = formFactor
        self.onStartTour = onStartTour
        self.onExploreWorkspace = onExploreWorkspace
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 7) {
                Circle()
                    .fill(isOfflineModeOn ? Color.green : Color.blue)
                    .frame(width: 7.5, height: 7.5)
                Text(
                    isOfflineModeOn
                        ? CurioOnboardingWelcomeCopy.offlineTrustPill
                        : CurioOnboardingWelcomeCopy.onlineTrustPill
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(isOfflineModeOn ? Color.green : Color.blue)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule(style: .continuous)
                    .fill((isOfflineModeOn ? Color.green : Color.blue).opacity(colorScheme == .dark ? 0.18 : 0.11))
            )

            Text(CurioOnboardingWelcomeCopy.headline)
                .font(formFactor == .phoneCompact ? .title3.weight(.bold) : .title2.weight(.bold))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($isHeadlineFocused)

            VStack(alignment: .leading, spacing: 9) {
                ForEach(Array(CurioOnboardingWelcomeCopy.bullets.enumerated()), id: \.offset) { idx, line in
                    HStack(alignment: .center, spacing: 10) {
                        Image(systemName: Self.bulletIcons[idx % Self.bulletIcons.count])
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.blue)
                            .frame(width: 20)
                        Text(line)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.vertical, 2)

            VStack(spacing: 8) {
                Button(action: onStartTour) {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .font(.footnote.weight(.bold))
                        Text(CurioOnboardingWelcomeCopy.primaryCTA)
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: formFactor == .macDesktop ? 36 : 42)
                    .background(Color.blue, in: Capsule(style: .continuous))
                    .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)

                Button(action: onExploreWorkspace) {
                    Text(CurioOnboardingWelcomeCopy.secondaryCTA)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: formFactor == .macDesktop ? 30 : 36)
                        .background(Color.primary.opacity(0.06), in: Capsule(style: .continuous))
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(formFactor == .phoneCompact ? 18 : 22)
        .frame(maxWidth: formFactor == .phoneCompact ? 390 : 430)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.18 : 0.10), lineWidth: 0.9)
        )
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.45 : 0.18), radius: 24, x: 0, y: 10)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0.05 : 0.18)) {
                isHeadlineFocused = true
            }
        }
    }
}

// MARK: - Non-Blocking Liquid Glass Step Callout Card (Workspace Level)

public struct CurioOnboardingStepCalloutCardView: View {
    public let coordinator: OnboardingTourCoordinator
    public let step: CurioTutorialStep
    public let formFactor: CurioOnboardingFormFactor
    public let pointerEdge: CurioTutorialPointerEdge
    public let caretOffset: CGFloat
    public let liveActionOverride: String?
    public let checklistItems: [CurioTutorialChecklistPillItem]
    public let onPrevious: () -> Void
    public let onNextOrDone: () -> Void
    public let onBypassHandsOn: () -> Void
    public let onSkip: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @AccessibilityFocusState private var focusedStepID: String?

    public init(
        coordinator: OnboardingTourCoordinator,
        step: CurioTutorialStep,
        formFactor: CurioOnboardingFormFactor,
        pointerEdge: CurioTutorialPointerEdge,
        caretOffset: CGFloat = 0,
        liveActionOverride: String? = nil,
        checklistItems: [CurioTutorialChecklistPillItem] = [],
        onPrevious: @escaping () -> Void,
        onNextOrDone: @escaping () -> Void,
        onBypassHandsOn: @escaping () -> Void,
        onSkip: @escaping () -> Void
    ) {
        self.coordinator = coordinator
        self.step = step
        self.formFactor = formFactor
        self.pointerEdge = pointerEdge
        self.caretOffset = caretOffset
        self.liveActionOverride = liveActionOverride
        self.checklistItems = checklistItems
        self.onPrevious = onPrevious
        self.onNextOrDone = onNextOrDone
        self.onBypassHandsOn = onBypassHandsOn
        self.onSkip = onSkip
    }

    private var totalSteps: Int {
        CurioTutorialStep.allSteps.count
    }

    private var isLastStep: Bool {
        step.stepNumber >= totalSteps
    }

    private var actionPromptText: String {
        if let liveActionOverride, !liveActionOverride.isEmpty {
            return liveActionOverride
        }
        if let feedback = coordinator.lastPayoffFeedback, !feedback.isEmpty {
            return feedback
        }
        switch formFactor {
        case .macDesktop:
            return step.macActionPrompt
        case .padRegular:
            return step.padActionPrompt
        case .phoneCompact:
            return step.phoneActionPrompt
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            if pointerEdge == .top {
                CurioOnboardingPointerCaret(edge: .top)
                    .fill(CurioTutorialGradientPalette.accentDotGradient)
                    .frame(width: 16, height: 8)
                    .offset(x: caretOffset)
            }

            HStack(spacing: 0) {
                if pointerEdge == .leading {
                    CurioOnboardingPointerCaret(edge: .leading)
                        .fill(CurioTutorialGradientPalette.accentDotGradient)
                        .frame(width: 8, height: 16)
                        .offset(y: caretOffset)
                }

                cardInnerBody

                if pointerEdge == .trailing {
                    CurioOnboardingPointerCaret(edge: .trailing)
                        .fill(CurioTutorialGradientPalette.accentDotGradient)
                        .frame(width: 8, height: 16)
                        .offset(y: caretOffset)
                }
            }

            if pointerEdge == .bottom {
                CurioOnboardingPointerCaret(edge: .bottom)
                    .fill(CurioTutorialGradientPalette.accentDotGradient)
                    .frame(width: 16, height: 8)
                    .offset(x: caretOffset)
            }
        }
        .onAppear {
            focusedStepID = step.id
        }
        .onChange(of: step.id) { _, nextID in
            focusedStepID = nextID
        }
    }

    private var cardInnerBody: some View {
        let canAdvance = coordinator.canManuallyAdvance
        let isHandsOn = (step.interactionMode == .handsOnRequired)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("Step \(step.stepNumber) of \(totalSteps)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.blue)
                    .monospacedDigit()
                    .contentTransition(.numericText())

                Text("·")
                    .font(.caption)
                    .foregroundStyle(.tertiary)

                Text(step.destination.focusTargetLabel)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if !isLastStep {
                    Button("End Tour", action: onSkip)
                        .buttonStyle(.plain)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                Button(action: onSkip) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .background(Color.primary.opacity(0.07), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Close Tutorial")
            }

            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(step.title)
                        .font(formFactor == .macDesktop ? .system(size: 16, weight: .semibold) : .headline)
                        .foregroundStyle(.primary)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($focusedStepID, equals: step.id)

                    if let shortcut = step.macShortcutBadge, formFactor == .macDesktop {
                        Text(shortcut)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                }

                HStack(alignment: .top, spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color.blue)
                        .padding(.top, 2)
                    Text(step.problemSolvedWhy)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !checklistItems.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(checklistItems) { item in
                            HStack(spacing: 4) {
                                Image(systemName: item.isDone ? "checkmark.circle.fill" : (item.isCurrent ? "circle.inset.filled" : "circle"))
                                    .font(.system(size: 10, weight: .bold))
                                Text(item.title)
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundStyle(item.isDone ? Color.green : (item.isCurrent ? Color.blue : Color.secondary))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                            .background(
                                (item.isDone ? Color.green : (item.isCurrent ? Color.blue : Color.primary))
                                    .opacity(item.isDone || item.isCurrent ? 0.13 : 0.06),
                                in: Capsule()
                            )
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(step.bullets, id: \.self) { bullet in
                            HStack(alignment: .firstTextBaseline, spacing: 7) {
                                Circle()
                                    .fill(Color.blue.opacity(0.85))
                                    .frame(width: 4.5, height: 4.5)
                                    .padding(.top, 5)
                                Text(bullet)
                                    .font(formFactor == .macDesktop ? .system(size: 12.5, weight: .medium) : .footnote.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
            .id(step.id)

            HStack(alignment: .top, spacing: 7) {
                Image(systemName: (isHandsOn && !canAdvance) ? "hand.point.up.left.fill" : "checkmark.circle.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle((isHandsOn && !canAdvance) ? Color.blue : Color.green)
                    .padding(.top, 1.5)

                Text(actionPromptText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(((isHandsOn && !canAdvance) ? Color.blue : Color.green).opacity(colorScheme == .dark ? 0.17 : 0.10))
            )

            Divider()
                .opacity(0.45)

            HStack(spacing: 8) {
                if step.stepNumber > 1 {
                    Button(action: onPrevious) {
                        Text("Back")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 11)
                            .frame(height: formFactor == .macDesktop ? 27 : 32)
                            .background(Color.primary.opacity(0.08), in: Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                } else {
                    Color.clear
                        .frame(width: 48, height: formFactor == .macDesktop ? 27 : 32)
                }

                Spacer(minLength: 2)

                HStack(spacing: 4.5) {
                    ForEach(0..<totalSteps, id: \.self) { idx in
                        let isActive = (idx == step.stepNumber - 1)
                        let isSatisfied = coordinator.satisfiedSteps.contains { $0.rawValue == idx }
                        Capsule(style: .continuous)
                            .fill(
                                isActive
                                    ? AnyShapeStyle(CurioTutorialGradientPalette.accentDotGradient)
                                    : (isSatisfied
                                        ? AnyShapeStyle(Color.blue.opacity(0.55))
                                        : AnyShapeStyle(Color.primary.opacity(0.18)))
                            )
                            .frame(width: isActive ? 15 : 5.5, height: 5.5)
                    }
                }
                .accessibilityHidden(true)

                Spacer(minLength: 2)

                if canAdvance {
                    Button(action: onNextOrDone) {
                        Text(isLastStep ? "Finish Tutorial" : "Next")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .frame(height: formFactor == .macDesktop ? 28 : 34)
                            .background(Color.blue, in: Capsule(style: .continuous))
                            .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button(action: onBypassHandsOn) {
                        Text("Skip step")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .frame(height: formFactor == .macDesktop ? 27 : 32)
                            .background(Color.primary.opacity(0.07), in: Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Skip hands-on trigger and continue to next step")
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .frame(width: formFactor == .phoneCompact ? nil : 374)
        .frame(maxWidth: formFactor == .phoneCompact ? 410 : 374)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.18 : 0.11), lineWidth: 0.9)
        )
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.42 : 0.16), radius: 18, x: 0, y: 6)
    }
}

// MARK: - Compact Modal-Sheet Spotlight & Floating Guide Banner (Zero Obstruction Inside Open Sheets)

public struct CurioTutorialModalSheetGuideOverlay: View {
    public let isActive: Bool
    public let step: OnboardingTourCoordinator.Step?
    public let title: String
    public let instruction: String
    public let checklistItems: [CurioTutorialChecklistPillItem]
    public let topBarClearance: CGFloat
    public let bottomClearance: CGFloat
    public let anchors: [CurioOnboardingSpotlightAnchor]
    public let onPrimaryAction: (() -> Void)?
    public let primaryActionTitle: String?
    public let onSkipTutorial: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    public init(
        isActive: Bool,
        step: OnboardingTourCoordinator.Step?,
        title: String,
        instruction: String,
        checklistItems: [CurioTutorialChecklistPillItem] = [],
        topBarClearance: CGFloat = 60,
        bottomClearance: CGFloat = 14,
        anchors: [CurioOnboardingSpotlightAnchor] = [],
        primaryActionTitle: String? = nil,
        onPrimaryAction: (() -> Void)? = nil,
        onSkipTutorial: @escaping () -> Void
    ) {
        self.isActive = isActive
        self.step = step
        self.title = title
        self.instruction = instruction
        self.checklistItems = checklistItems
        self.topBarClearance = topBarClearance
        self.bottomClearance = bottomClearance
        self.anchors = anchors
        self.primaryActionTitle = primaryActionTitle
        self.onPrimaryAction = onPrimaryAction
        self.onSkipTutorial = onSkipTutorial
    }

    public var body: some View {
        if isActive, let step {
            GeometryReader { proxy in
                let hit = CurioOnboardingResolvedPlacement.selectBestTargetRect(
                    from: anchors,
                    for: step,
                    in: proxy
                )
                // Dock banner at top (below sheet header) if the glowing target sits in the lower 42% of the sheet; otherwise dock at bottom.
                let targetIsNearBottom: Bool = {
                    guard let rect = hit?.rect else { return false }
                    return rect.maxY > proxy.size.height * 0.58
                }()

                ZStack(alignment: .topLeading) {
                    if let hit {
                        CurioOnboardingSpotlightHaloView(rect: hit.rect, shape: hit.shape)
                    }

                    VStack(spacing: 0) {
                        if targetIsNearBottom {
                            Color.clear
                                .frame(height: topBarClearance)
                                .allowsHitTesting(false)
                            bannerCard(step: step)
                                .padding(.horizontal, 14)
                            Spacer(minLength: 0)
                                .allowsHitTesting(false)
                        } else {
                            Spacer(minLength: 0)
                                .allowsHitTesting(false)
                            bannerCard(step: step)
                                .padding(.horizontal, 14)
                                .padding(.bottom, bottomClearance)
                        }
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                }
            }
        }
    }

    private func bannerCard(step: OnboardingTourCoordinator.Step) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.blue)

                Text("Step \(step.stepNumber) of \(OnboardingTourCoordinator.Step.allCases.count) · \(title)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.blue)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if let primaryActionTitle, let onPrimaryAction {
                    Button(action: onPrimaryAction) {
                        Text(primaryActionTitle)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.blue, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Button(action: onSkipTutorial) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .background(Color.primary.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("End Tutorial")
            }

            if !checklistItems.isEmpty {
                HStack(spacing: 5) {
                    ForEach(checklistItems) { item in
                        HStack(spacing: 3.5) {
                            Image(systemName: item.isDone ? "checkmark.circle.fill" : (item.isCurrent ? "circle.inset.filled" : "circle"))
                                .font(.system(size: 9.5, weight: .bold))
                            Text(item.title)
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .foregroundStyle(item.isDone ? Color.green : (item.isCurrent ? Color.blue : Color.secondary))
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2.5)
                        .background(
                            (item.isDone ? Color.green : (item.isCurrent ? Color.blue : Color.primary))
                                .opacity(item.isDone || item.isCurrent ? 0.14 : 0.06),
                            in: Capsule()
                        )
                    }
                }
            }

            Text(instruction)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .frame(maxWidth: 460, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(CurioTutorialGradientPalette.outlineGradient, lineWidth: 1.2)
        )
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.45 : 0.18), radius: 14, x: 0, y: 5)
    }
}
