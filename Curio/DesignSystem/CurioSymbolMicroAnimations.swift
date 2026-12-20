import SwiftUI
#if os(macOS)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

// MARK: - Shared SF Symbol Micro-Animations (iOS 18+ / macOS 15+, Reduce-Motion-Aware)

public enum CurioSymbolMicroMotion {
    public static let confirmGreen = Color(hex: "#10B981")
    public static let quickSpring = Animation.spring(duration: 0.24, bounce: 0.0)
    public static let revealSpring = Animation.spring(duration: 0.26, bounce: 0.0)

    @MainActor
    public static func fireLightImpact() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    @MainActor
    public static func fireErrorFeedback() {
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        #endif
    }
}

// MARK: - 1. Copy Confirmation Checkmark Morph (`doc.on.doc` ↔ `checkmark`)

private struct CurioCopyCheckmarkTransitionModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace.downUp))
    }
}

/// Self-contained Copy button that morphs `doc.on.doc` → `checkmark` for `1.2s` before morphing back.
public struct CurioCopyFeedbackButton: View {
    public enum VisualChrome: Sendable {
        case borderlessIcon
        case compactPill
        case labeledCapsule(normalTitle: String, copiedTitle: String)
    }

    public let chrome: VisualChrome
    public var normalSymbol: String = "doc.on.doc"
    public var iconFont: Font = .subheadline
    public var normalForeground: Color? = nil
    public var accessibilityTitle: String = "Copy"
    public var helpText: String? = "Copy"
    public var holdNanoseconds: UInt64 = 1_200_000_000
    public let onCopy: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var didCopy: Bool = false
    @State private var resetTask: Task<Void, Never>?

    public init(
        chrome: VisualChrome = .borderlessIcon,
        normalSymbol: String = "doc.on.doc",
        iconFont: Font = .subheadline,
        normalForeground: Color? = nil,
        accessibilityTitle: String = "Copy",
        helpText: String? = "Copy",
        holdNanoseconds: UInt64 = 1_200_000_000,
        onCopy: @escaping () -> Void
    ) {
        self.chrome = chrome
        self.normalSymbol = normalSymbol
        self.iconFont = iconFont
        self.normalForeground = normalForeground
        self.accessibilityTitle = accessibilityTitle
        self.helpText = helpText
        self.holdNanoseconds = holdNanoseconds
        self.onCopy = onCopy
    }

    public var body: some View {
        Button {
            onCopy()
            CurioSymbolMicroMotion.fireLightImpact()
            resetTask?.cancel()
            withAnimation(reduceMotion ? .easeOut(duration: 0.14) : CurioSymbolMicroMotion.quickSpring) {
                didCopy = true
            }
            resetTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: holdNanoseconds)
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? .easeOut(duration: 0.14) : .easeOut(duration: 0.2)) {
                    didCopy = false
                }
            }
        } label: {
            buttonLabel
        }
        .modifier(CurioCopyChromeButtonStyleModifier(chrome: chrome, didCopy: didCopy))
        .help(didCopy ? "Copied" : (helpText ?? accessibilityTitle))
        .accessibilityLabel(didCopy ? "Copied, \(accessibilityTitle)" : accessibilityTitle)
    }

    @ViewBuilder
    private var buttonLabel: some View {
        switch chrome {
        case .borderlessIcon, .compactPill:
            Image(systemName: didCopy ? "checkmark" : normalSymbol)
                .font(iconFont)
                .foregroundStyle(
                    didCopy
                        ? AnyShapeStyle(CurioSymbolMicroMotion.confirmGreen)
                        : (normalForeground.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.primary))
                )
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace.downUp))
        case .labeledCapsule(let normalTitle, let copiedTitle):
            HStack(spacing: 4.5) {
                Image(systemName: didCopy ? "checkmark" : normalSymbol)
                    .font(iconFont)
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace.downUp))
                Text(didCopy ? copiedTitle : normalTitle)
                    .font(.footnote.weight(.semibold))
            }
            .foregroundStyle(
                didCopy
                    ? AnyShapeStyle(CurioSymbolMicroMotion.confirmGreen)
                    : (normalForeground.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.secondary))
            )
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                Color.primary.opacity(didCopy ? 0.09 : 0.06),
                in: Capsule(style: .continuous)
            )
        }
    }
}

private struct CurioCopyChromeButtonStyleModifier: ViewModifier {
    let chrome: CurioCopyFeedbackButton.VisualChrome
    let didCopy: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        switch chrome {
        case .borderlessIcon:
            content.buttonStyle(.borderless)
        case .labeledCapsule:
            content.buttonStyle(.plain)
        case .compactPill:
            #if os(macOS)
            content.curioPillButton(compact: true)
            #else
            content
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    Color.primary.opacity(didCopy ? 0.09 : 0.06),
                    in: Capsule(style: .continuous)
                )
                .buttonStyle(.plain)
            #endif
        }
    }
}

// MARK: - 2. Vault Lock / Unlock Padlock Swing (`lock.fill` ↔ `lock.open.fill` + `.wiggle`)

public struct CurioVaultPadlockIcon: View {
    public let isUnlocked: Bool
    public var failedAttemptCount: Int = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(isUnlocked: Bool, failedAttemptCount: Int = 0) {
        self.isUnlocked = isUnlocked
        self.failedAttemptCount = failedAttemptCount
    }

    public var body: some View {
        Image(systemName: isUnlocked ? "lock.open.fill" : "lock.fill")
            .modifier(CurioLockSymbolEffectsModifier(failedAttemptCount: failedAttemptCount))
    }
}

private struct CurioLockSymbolEffectsModifier: ViewModifier {
    let failedAttemptCount: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content
                .contentTransition(.symbolEffect(.replace.upUp))
                .symbolEffect(.wiggle, options: .nonRepeating, value: failedAttemptCount)
        }
    }
}

// MARK: - 3. Secret Field Eye Reveal (`eye` ↔ `eye.slash` + Blur-to-Sharp Crossfade)

private struct CurioEyeRevealTransitionModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
    }
}

/// Persistent secret field display + morphing `eye` ↔ `eye.slash` toggle + `doc.on.doc` ↔ `checkmark` copy button.
public struct CurioAnimatedSecretValueRow: View {
    public let revealedText: String?
    public let fieldName: String
    public var redactedDots: String = "••••••••••••"
    public var plainFont: Font = .system(.body, design: .monospaced)
    public var redactedFont: Font = .body
    public var iconFont: Font = .subheadline
    public var usesCompactPillControls: Bool = false
    public var expandsSpacerBetweenValueAndControls: Bool = false
    public let onToggleReveal: () -> Void
    public let onCopyPlaintext: (String) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        revealedText: String?,
        fieldName: String,
        redactedDots: String = "••••••••••••",
        plainFont: Font = .system(.body, design: .monospaced),
        redactedFont: Font = .body,
        iconFont: Font = .subheadline,
        usesCompactPillControls: Bool = false,
        expandsSpacerBetweenValueAndControls: Bool = false,
        onToggleReveal: @escaping () -> Void,
        onCopyPlaintext: @escaping (String) -> Void
    ) {
        self.revealedText = revealedText
        self.fieldName = fieldName
        self.redactedDots = redactedDots
        self.plainFont = plainFont
        self.redactedFont = redactedFont
        self.iconFont = iconFont
        self.usesCompactPillControls = usesCompactPillControls
        self.expandsSpacerBetweenValueAndControls = expandsSpacerBetweenValueAndControls
        self.onToggleReveal = onToggleReveal
        self.onCopyPlaintext = onCopyPlaintext
    }

    private var isRevealed: Bool {
        revealedText != nil
    }

    public var body: some View {
        HStack(spacing: 10) {
            ZStack(alignment: .leading) {
                if let plain = revealedText {
                    Text(plain)
                        .font(plainFont)
                        .textSelection(.enabled)
                        .transition(
                            reduceMotion
                                ? .opacity
                                : .asymmetric(
                                    insertion: .opacity.combined(with: .scale(scale: 0.985, anchor: .leading)),
                                    removal: .opacity
                                )
                        )
                } else {
                    Text(redactedDots)
                        .font(redactedFont)
                        .foregroundStyle(.primary)
                        .transition(.opacity)
                }
            }
            .modifier(CurioSecretBlurUnredactModifier(isRevealed: isRevealed, reduceMotion: reduceMotion))

            if expandsSpacerBetweenValueAndControls {
                Spacer(minLength: 6)
            }

            if let plain = revealedText {
                CurioCopyFeedbackButton(
                    chrome: usesCompactPillControls ? .compactPill : .borderlessIcon,
                    iconFont: iconFont,
                    accessibilityTitle: "Copy \(fieldName)",
                    helpText: "Copy"
                ) {
                    onCopyPlaintext(plain)
                }
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }

            revealButton
        }
        .animation(reduceMotion ? .easeOut(duration: 0.14) : CurioSymbolMicroMotion.revealSpring, value: isRevealed)
    }

    @ViewBuilder
    private var revealButton: some View {
        let btn = Button {
            CurioSymbolMicroMotion.fireLightImpact()
            onToggleReveal()
        } label: {
            Image(systemName: isRevealed ? "eye.slash" : "eye")
                .font(iconFont)
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
        }
        .help(isRevealed ? "Hide" : "Reveal")
        .accessibilityLabel(isRevealed ? "Hide \(fieldName)" : "Reveal \(fieldName)")

        if usesCompactPillControls {
            #if os(macOS)
            btn.curioPillButton(compact: true)
            #else
            btn.buttonStyle(.borderless)
            #endif
        } else {
            btn.buttonStyle(.borderless)
        }
    }
}

private struct CurioSecretBlurUnredactModifier: ViewModifier {
    let isRevealed: Bool
    let reduceMotion: Bool
    @State private var unredactBlurRadius: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .blur(radius: reduceMotion ? 0 : unredactBlurRadius)
            .onChange(of: isRevealed) { _, _ in
                guard !reduceMotion else { return }
                unredactBlurRadius = 3.5
                withAnimation(.easeOut(duration: 0.22)) {
                    unredactBlurRadius = 0
                }
            }
    }
}

// MARK: - 4. Pin / Favorite Pop (`pin` ↔ `pin.fill` + `.bounce.up`)

private struct CurioPinSymbolEffectsModifier: ViewModifier {
    let isPinned: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func body(content: Content) -> some View {
        let base = content.sensoryFeedback(.selection, trigger: isPinned)
        if reduceMotion {
            base
        } else {
            base
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce.up, options: .nonRepeating, value: isPinned)
        }
    }
}

// MARK: - 5. View Switcher & General Symbol Replace Morph

private struct CurioSymbolReplaceTransitionModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
    }
}

// MARK: - 6. Inline Checklist & Table Checkbox Fill (`circle` ↔ `checkmark.circle.fill`)

public struct CurioAnimatedCheckboxGlyph: View {
    public let isChecked: Bool
    public var font: Font = .body
    public var checkedColor: Color = .accentColor
    public var uncheckedColor: Color = Color.secondary.opacity(0.55)
    public var playsSensoryFeedback: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        isChecked: Bool,
        font: Font = .body,
        checkedColor: Color = .accentColor,
        uncheckedColor: Color = Color.secondary.opacity(0.55),
        playsSensoryFeedback: Bool = false
    ) {
        self.isChecked = isChecked
        self.font = font
        self.checkedColor = checkedColor
        self.uncheckedColor = uncheckedColor
        self.playsSensoryFeedback = playsSensoryFeedback
    }

    public var body: some View {
        let glyph = Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
            .font(font)
            .foregroundStyle(isChecked ? checkedColor : uncheckedColor)
            .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace.downUp.byLayer))
            .animation(reduceMotion ? .easeOut(duration: 0.12) : CurioSymbolMicroMotion.quickSpring, value: isChecked)

        if playsSensoryFeedback {
            glyph.sensoryFeedback(.selection, trigger: isChecked)
        } else {
            glyph
        }
    }
}

// MARK: - 7. Air-Gapped / Offline Mode Shield Morph (`wifi` ↔ `lock.shield.fill`) & Active Sync Rotation

public struct CurioOfflineModeStatusIcon: View {
    public let isOffline: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(isOffline: Bool) {
        self.isOffline = isOffline
    }

    public var body: some View {
        Image(systemName: isOffline ? "lock.shield.fill" : "wifi")
            .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
            .animation(reduceMotion ? .easeOut(duration: 0.14) : CurioSymbolMicroMotion.quickSpring, value: isOffline)
    }
}

private struct CurioActiveSyncRotationModifier: ViewModifier {
    let isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .symbolEffect(.rotate.byLayer, options: .repeating, isActive: isActive && !reduceMotion)
    }
}

// MARK: - Public Convenience Modifiers

public extension View {
    func curioCopyCheckmarkTransition() -> some View {
        modifier(CurioCopyCheckmarkTransitionModifier())
    }

    func curioLockSymbolEffects(failedAttemptCount: Int = 0) -> some View {
        modifier(CurioLockSymbolEffectsModifier(failedAttemptCount: failedAttemptCount))
    }

    func curioEyeRevealTransition() -> some View {
        modifier(CurioEyeRevealTransitionModifier())
    }

    func curioPinSymbolEffects(isPinned: Bool) -> some View {
        modifier(CurioPinSymbolEffectsModifier(isPinned: isPinned))
    }

    func curioSymbolReplaceTransition() -> some View {
        modifier(CurioSymbolReplaceTransitionModifier())
    }

    func curioActiveSyncRotation(isActive: Bool) -> some View {
        modifier(CurioActiveSyncRotationModifier(isActive: isActive))
    }
}
