import CurioCore
import SwiftUI
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

// MARK: - Single-Screen HIG / iOS 27 Welcome Sheet

public struct CurioWelcomeHighlightSpec: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    public let systemImage: String
    public let tint: Color

    public init(
        id: String,
        title: String,
        detail: String,
        systemImage: String,
        tint: Color
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.systemImage = systemImage
        self.tint = tint
    }

    public static let highlights: [CurioWelcomeHighlightSpec] = [
        CurioWelcomeHighlightSpec(
            id: "collections",
            title: "Collections Built Your Way",
            detail: "Tailor custom fields, checkboxes, and totals—then view items as a List, Gallery, Table, Board, or Chart.",
            systemImage: "square.grid.2x2.fill",
            tint: .indigo
        ),
        CurioWelcomeHighlightSpec(
            id: "connected",
            title: "Connected Notes, Clips & Codes",
            detail: "Link Markdown notes with [[ mentions, clip pages from Safari, and scan or create QR and product barcodes.",
            systemImage: "link.badge.plus",
            tint: .blue
        ),
        CurioWelcomeHighlightSpec(
            id: "privacy",
            title: "Private & On-Device",
            detail: "Everything lives locally on your device with no account required and optional Face ID or Touch ID locks.",
            systemImage: "lock.shield.fill",
            tint: .green
        )
    ]
}

/// Clean single-screen Apple HIG / iOS 27 first-launch Welcome sheet.
///
/// Introduces Curio's core value in three scannable highlights, offers an immediate Skip option,
/// and opens the interactive "Getting Started" collection when the user taps the primary button.
public struct CurioWelcomeOnboardingView: View {
    public let onGetStarted: () -> Void
    public let onSkip: () -> Void

    private let highlights = CurioWelcomeHighlightSpec.highlights

    public init(
        onGetStarted: @escaping () -> Void,
        onSkip: @escaping () -> Void
    ) {
        self.onGetStarted = onGetStarted
        self.onSkip = onSkip
    }

    public var body: some View {
        VStack(spacing: 0) {
            topDismissBar

            ViewThatFits(in: .vertical) {
                VStack(spacing: 0) {
                    Spacer(minLength: 8)
                    welcomeBodyContent
                    Spacer(minLength: 16)
                }

                ScrollView(.vertical, showsIndicators: false) {
                    welcomeBodyContent
                        .padding(.top, 8)
                        .padding(.bottom, 20)
                }
            }

            bottomActionSection
        }
        #if os(iOS)
        .background(Color(.systemBackground).ignoresSafeArea())
        #else
        .frame(width: 480, height: 520)
        .background(Color(nsColor: .windowBackgroundColor))
        #endif
    }

    private var topDismissBar: some View {
        HStack {
            Spacer()

            Button("Skip", action: onSkip)
                .buttonStyle(.plain)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Skip Welcome")
        }
        .padding(.horizontal, 24)
        .padding(.top, 14)
        .frame(height: 42)
    }

    private var welcomeBodyContent: some View {
        VStack(spacing: 24) {
            VStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.indigo, Color.accentColor],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 64, height: 64)
                        .shadow(color: Color.indigo.opacity(0.22), radius: 10, x: 0, y: 5)

                    Image(systemName: "sparkles.rectangle.stack.fill")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .accessibilityHidden(true)

                Text("Welcome to Curio")
                    #if os(iOS)
                    .font(.largeTitle.bold())
                    #else
                    .font(.title.bold())
                    #endif
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                Text("Your calm, customizable space for collections, notes, and everyday tracking.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 360)
            }
            .padding(.horizontal, 24)

            VStack(alignment: .leading, spacing: 18) {
                ForEach(highlights) { item in
                    CurioWelcomeHighlightRow(item: item)
                }
            }
            .frame(maxWidth: 400)
            .padding(.horizontal, 28)
        }
        .frame(maxWidth: .infinity)
    }

    private var bottomActionSection: some View {
        VStack(spacing: 10) {
            Text("A short Getting Started guide is ready in your library.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            primaryGetStartedButton
        }
        .frame(maxWidth: 400)
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 24)
    }

    @ViewBuilder
    private var primaryGetStartedButton: some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            Button(action: onGetStarted) {
                Text("Open Getting Started")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    #if os(iOS)
                    .padding(.vertical, 6)
                    #else
                    .padding(.vertical, 4)
                    #endif
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        } else {
            Button(action: onGetStarted) {
                Text("Open Getting Started")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    #if os(iOS)
                    .padding(.vertical, 6)
                    #else
                    .padding(.vertical, 4)
                    #endif
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        }
    }
}

private struct CurioWelcomeHighlightRow: View {
    let item: CurioWelcomeHighlightSpec

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: item.systemImage)
                .font(.headline.weight(.semibold))
                .foregroundStyle(item.tint)
                .frame(width: 36, height: 36)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(item.tint.opacity(0.14))
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(item.detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Preserved Anchor & Placement Types for Existing Programmatic Unit Tests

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
    /// No-op pass-through in UI: native `TipKit` `.popoverTip` and `TipView` replace all custom row/button outlines.
    func curioOnboardingAnchor(
        _ step: OnboardingTourCoordinator.Step,
        id: String = "primaryTarget",
        shape: CurioTutorialHighlightShape = .roundedRect(14),
        priority: Int = 10,
        isEnabled: Bool = true
    ) -> some View {
        self
    }

    /// No-op pass-through in UI: native `TipKit` `.popoverTip` and `TipView` replace all custom row/button outlines.
    func curioTutorialTarget(
        _ isActive: Bool,
        step: OnboardingTourCoordinator.Step,
        id: String = "primaryTarget",
        shape: CurioTutorialHighlightShape = .roundedRect(12),
        priority: Int = 30,
        lineWidth: CGFloat = 1.75,
        insetPadding: CGFloat = 2
    ) -> some View {
        self
    }

    func curioOnboardingSummaryPulse(revision: Int) -> some View {
        self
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
    public static func fireSelectionChanged() {
        #if os(iOS)
        UISelectionFeedbackGenerator().selectionChanged()
        #endif
    }

    public static func fireStepSatisfied() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    public static func fireTourCompleted() {
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }
}

public struct CurioOnboardingResolvedPlacement: Equatable, Sendable {
    public let cardOrigin: CGPoint
    public let pointerEdge: CurioTutorialPointerEdge
    public let caretOffset: CGFloat
    public let targetRect: CGRect?
    public let showsPointerCaret: Bool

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
        let horizontalMargin: CGFloat = (formFactor == .phoneCompact) ? 16 : 20
        let gap: CGFloat = 12
        let minX = horizontalMargin
        let maxX = max(minX, containerSize.width - cardSize.width - horizontalMargin)
        let minY = topSafeMargin
        let maxY = max(minY, containerSize.height - cardSize.height - bottomSafeMargin)

        if let rect = targetRect, rect.width > 6, rect.height > 6 {
            if formFactor == .phoneCompact {
                let centerX = min(max((containerSize.width - cardSize.width) * 0.5, minX), maxX)
                let dockedY = min(max(max(rect.maxY + gap, maxY), minY), maxY)
                return CurioOnboardingResolvedPlacement(
                    cardOrigin: CGPoint(x: centerX, y: dockedY),
                    pointerEdge: .top,
                    caretOffset: 0,
                    targetRect: rect,
                    showsPointerCaret: false
                )
            }
            let spaceTrailing = containerSize.width - horizontalMargin - rect.maxX
            if spaceTrailing >= cardSize.width + gap {
                return CurioOnboardingResolvedPlacement(
                    cardOrigin: CGPoint(
                        x: min(max(rect.maxX + gap, minX), maxX),
                        y: min(max(rect.midY - cardSize.height * 0.5, minY), maxY)
                    ),
                    pointerEdge: .leading,
                    caretOffset: 0,
                    targetRect: rect,
                    showsPointerCaret: true
                )
            }
        }
        return CurioOnboardingResolvedPlacement(
            cardOrigin: CGPoint(x: maxX, y: maxY),
            pointerEdge: .top,
            caretOffset: 0,
            targetRect: targetRect,
            showsPointerCaret: false
        )
    }
}
