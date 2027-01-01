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
            detail: "Tailor custom fields, files, and rich item notes—then view items as a List, Gallery, Table, Board, or Chart.",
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
            detail: "Everything lives locally on your device with no Curio servers and optional Face ID or Touch ID locks.",
            systemImage: "lock.shield.fill",
            tint: .green
        )
    ]
}

/// Clean single-screen Apple HIG / iOS 27 first-launch Welcome sheet.
///
/// Introduces Curio's core value in three scannable highlights, lets the user explicitly choose
/// between Encrypted Sync & Clips vs. Strict Offline Air-Gap, and opens the interactive
/// "Getting Started" collection when the user taps the primary button.
public struct CurioWelcomeOnboardingView: View {
    public let onGetStarted: () -> Void
    public let onStartGuidedTour: (() -> Void)?
    public let onSkip: () -> Void
    public let onApplyConnectivityMode: ((CurioWelcomeConnectivityMode) -> Void)?

    @State private var connectivityMode: CurioWelcomeConnectivityMode

    private let highlights = CurioWelcomeHighlightSpec.highlights

    public init(
        initialConnectivityMode: CurioWelcomeConnectivityMode = .encryptedSyncAndClips,
        onApplyConnectivityMode: ((CurioWelcomeConnectivityMode) -> Void)? = nil,
        onGetStarted: @escaping () -> Void,
        onStartGuidedTour: (() -> Void)? = nil,
        onSkip: @escaping () -> Void
    ) {
        self._connectivityMode = State(initialValue: initialConnectivityMode)
        self.onApplyConnectivityMode = onApplyConnectivityMode
        self.onGetStarted = onGetStarted
        self.onStartGuidedTour = onStartGuidedTour
        self.onSkip = onSkip
    }

    public var body: some View {
        VStack(spacing: 0) {
            topDismissBar

            ViewThatFits(in: .vertical) {
                VStack(spacing: 0) {
                    Spacer(minLength: 6)
                    welcomeBodyContent
                    Spacer(minLength: 12)
                }

                ScrollView(.vertical, showsIndicators: false) {
                    welcomeBodyContent
                        .padding(.top, 6)
                        .padding(.bottom, 16)
                }
            }

            bottomActionSection
        }
        #if os(iOS)
        .background(Color(.systemBackground).ignoresSafeArea())
        #else
        .frame(width: 500, height: onStartGuidedTour == nil ? 610 : 642)
        .background(Color(nsColor: .windowBackgroundColor))
        #endif
    }

    private var topDismissBar: some View {
        HStack {
            Spacer()

            Button("Skip") {
                onApplyConnectivityMode?(connectivityMode)
                onSkip()
            }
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
        VStack(spacing: 18) {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.indigo, Color.accentColor],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 60, height: 60)
                        .shadow(color: Color.indigo.opacity(0.22), radius: 10, x: 0, y: 5)

                    Image(systemName: "sparkles.rectangle.stack.fill")
                        .font(CurioTypography.spotlightHeroIcon)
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
                    .frame(maxWidth: 370)
            }
            .padding(.horizontal, 24)

            VStack(alignment: .leading, spacing: 14) {
                ForEach(highlights) { item in
                    CurioWelcomeHighlightRow(item: item)
                }
            }
            .frame(maxWidth: 420)
            .padding(.horizontal, 28)

            connectivityChoiceSection
                .frame(maxWidth: 420)
                .padding(.horizontal, 28)
        }
        .frame(maxWidth: .infinity)
    }

    private var connectivityChoiceSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("NETWORK & SYNC MODE")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 4)

            VStack(spacing: 6) {
                ForEach(CurioWelcomeConnectivityMode.allCases) { mode in
                    CurioWelcomeConnectivityRow(
                        mode: mode,
                        isSelected: connectivityMode == mode
                    ) {
                        connectivityMode = mode
                    }
                }
            }
        }
    }

    private var bottomActionSection: some View {
        VStack(spacing: 8) {
            Text("You can switch between Encrypted Sync and Offline Air-Gap anytime in Settings.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            primaryGetStartedButton

            if let onStartGuidedTour {
                Button {
                    onApplyConnectivityMode?(connectivityMode)
                    onStartGuidedTour()
                } label: {
                    Label("Start Interactive Guided Tour", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                        .font(.subheadline.weight(.medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
                .padding(.top, 2)
                .accessibilityIdentifier("welcome.startGuidedTour")
            }
        }
        .frame(maxWidth: 420)
        .padding(.horizontal, 24)
        .padding(.top, 6)
        .padding(.bottom, onStartGuidedTour == nil ? 22 : 16)
    }

    @ViewBuilder
    private var primaryGetStartedButton: some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            Button {
                onApplyConnectivityMode?(connectivityMode)
                onGetStarted()
            } label: {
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
            Button {
                onApplyConnectivityMode?(connectivityMode)
                onGetStarted()
            } label: {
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

private struct CurioWelcomeConnectivityRow: View {
    let mode: CurioWelcomeConnectivityMode
    let isSelected: Bool
    let onSelect: () -> Void

    private var accent: Color {
        mode == .encryptedSyncAndClips ? .accentColor : .green
    }

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 12) {
                Image(systemName: mode.symbolName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isSelected ? accent : .secondary)
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill((isSelected ? accent : Color.secondary).opacity(0.14))
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(mode.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.primary)

                    Text(mode.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 6)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isSelected ? accent : .secondary.opacity(0.5))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? accent.opacity(0.09) : Color.primary.opacity(0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(isSelected ? accent.opacity(0.45) : Color.primary.opacity(0.08), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("welcome.connectivity.\(mode.rawValue)")
    }
}

private struct CurioWelcomeHighlightRow: View {
    let item: CurioWelcomeHighlightSpec

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: item.systemImage)
                .font(.headline.weight(.semibold))
                .foregroundStyle(item.tint)
                .frame(width: 34, height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(item.tint.opacity(0.14))
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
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
