import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

// MARK: - Unified Form Card & Row Layout System (Consistent Left Labels + Right Controls/Toggles/Checkmarks)

public enum CurioFormMetrics {
    /// Consistent horizontal outer padding across all modal sheets and form editors (`16pt` on 4pt grid).
    public static let sheetHorizontalPadding: CGFloat = CurioSpacing.md
    /// Vertical spacing between grouped form cards (`12pt` on 4pt grid).
    public static let cardSpacing: CGFloat = CurioSpacing.sm
    /// Consistent corner radius across all form cards, input boxes, toggle cards, and option cards.
    public static let cardCornerRadius: CGFloat = 12
    /// Consistent left inset where all row titles and text inputs start (`16pt` on 4pt grid).
    public static let rowLeadingPadding: CGFloat = CurioSpacing.md
    /// Consistent right inset for checkmarks, captions, and custom trailing controls (`16pt` on 4pt grid).
    public static let rowTrailingPadding: CGFloat = CurioSpacing.md
    /// Trailing inset for AppKit-backed switches & menu pickers (`12pt` on 4pt grid, compensating for macOS bezel inset).
    public static let switchTrailingPadding: CGFloat = CurioSpacing.sm
    /// Vertical padding inside standard single-line form rows (`8pt` on 4pt grid).
    public static let rowVerticalPadding: CGFloat = CurioSpacing.xs
    /// Uniform minimum height across text inputs, toggle rows, checkmark rows, and picker rows (`40pt` on 4pt grid).
    public static let rowMinHeight: CGFloat = 40
}

/// Full-width grouped form card that guarantees leading alignment, uniform corner radius, and consistent width across all sheets.
public struct CurioFormCard<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .curioGroupedCard(cornerRadius: CurioFormMetrics.cardCornerRadius)
    }
}

/// Consistent hairline divider inset to match the left text axis inside `CurioFormCard`.
public struct CurioFormDivider: View {
    public var leadingInset: CGFloat

    public init(leadingInset: CGFloat = CurioFormMetrics.rowLeadingPadding) {
        self.leadingInset = leadingInset
    }

    public var body: some View {
        Divider()
            .padding(.leading, leadingInset)
    }
}

/// Standardized form toggle row: left-aligned label (with optional leading icon, `"i"` tooltip, and subtitle)
/// and a right-aligned switch pinned consistently near the right edge of the card, aligned with checkmarks.
public struct CurioFormToggleRow: View {
    public let title: String
    @Binding public var isOn: Bool
    public var iconName: String?
    public var iconColor: Color?
    public var subtitle: String?
    public var helpTitle: String?
    public var helpMessage: String?
    public var helpSteps: [String]
    public var helpExample: String?
    @Environment(\.curioStaticSnapshotMode) private var staticSnapshotMode
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        _ title: String,
        isOn: Binding<Bool>,
        iconName: String? = nil,
        iconColor: Color? = nil,
        subtitle: String? = nil,
        helpTitle: String? = nil,
        helpMessage: String? = nil,
        helpSteps: [String] = [],
        helpExample: String? = nil
    ) {
        self.title = title
        self._isOn = isOn
        self.iconName = iconName
        self.iconColor = iconColor
        self.subtitle = subtitle
        self.helpTitle = helpTitle
        self.helpMessage = helpMessage
        self.helpSteps = helpSteps
        self.helpExample = helpExample
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 12) {
            if let iconName {
                Image(systemName: iconName)
                    .font(CurioTypography.fieldValueMedium)
                    .foregroundStyle(iconColor ?? Color.accentColor)
                    .frame(width: 20)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Button {
                        withAnimation(CurioMotion.stateSpring) {
                            isOn.toggle()
                        }
                    } label: {
                        Text(title)
                            .font(CurioTypography.fieldValue)
                            .foregroundStyle(.primary)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if let helpMessage {
                        CurioInfoTooltipButton(
                            title: helpTitle ?? title,
                            message: helpMessage,
                            steps: helpSteps,
                            example: helpExample
                        )
                    }
                }

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 12)

            if staticSnapshotMode {
                ZStack(alignment: isOn ? .trailing : .leading) {
                    Capsule(style: .continuous)
                        .fill(
                            isOn
                                ? Color.accentColor
                                : (colorScheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.105))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    isOn
                                        ? Color.clear
                                        : (colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.06)),
                                    lineWidth: 0.75
                                )
                        )
                    Circle()
                        .fill(Color.white)
                        .frame(width: 18, height: 18)
                        .shadow(color: Color.black.opacity(0.18), radius: 1.5, x: 0, y: 1)
                        .padding(.horizontal, 2)
                }
                .frame(width: 38, height: 22)
                .accessibilityLabel(title)
            } else {
                Toggle(isOn: $isOn) {
                    EmptyView()
                }
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.regular)
                .fixedSize()
                .accessibilityLabel(title)
            }
        }
        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight, alignment: .leading)
        .padding(.leading, CurioFormMetrics.rowLeadingPadding)
        .padding(.trailing, CurioFormMetrics.switchTrailingPadding)
        .padding(.vertical, CurioFormMetrics.rowVerticalPadding)
    }
}

/// Standardized form selection row: left-aligned label (with optional icon & subtitle) and right-aligned checkmark.
public struct CurioFormCheckmarkRow: View {
    public let title: String
    public var subtitle: String?
    public var iconName: String?
    public var iconColor: Color = .accentColor
    public var helpTitle: String?
    public var helpMessage: String?
    public let isSelected: Bool
    public let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        _ title: String,
        subtitle: String? = nil,
        iconName: String? = nil,
        iconColor: Color = .accentColor,
        helpTitle: String? = nil,
        helpMessage: String? = nil,
        isSelected: Bool,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.iconName = iconName
        self.iconColor = iconColor
        self.helpTitle = helpTitle
        self.helpMessage = helpMessage
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Button {
                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                    action()
                }
            } label: {
                HStack(alignment: .center, spacing: 12) {
                    if let iconName {
                        Image(systemName: iconName)
                            .font(CurioTypography.sheetTitle.weight(.regular))
                            .foregroundStyle(iconColor)
                            .frame(width: 22)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(subtitle != nil ? CurioTypography.fieldValueMedium : CurioTypography.fieldValue)
                            .foregroundStyle(.primary)
                        if let subtitle, !subtitle.isEmpty {
                            Text(subtitle)
                                .font(CurioTypography.secondaryMeta)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    Spacer(minLength: 8)
                }
                .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(helpMessage ?? "")
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            if let helpMessage, !helpMessage.isEmpty {
                CurioInfoTooltipButton(
                    title: helpTitle ?? title,
                    message: helpMessage
                )
            }

            Image(systemName: "checkmark")
                .font(CurioTypography.sectionHeader)
                .foregroundStyle(Color.accentColor)
                .frame(width: 16)
                .opacity(isSelected ? 1.0 : 0.0)
                .scaleEffect(isSelected || reduceMotion ? 1.0 : 0.72)
                .animation(reduceMotion ? .easeOut(duration: 0.12) : CurioMotion.pressSpring, value: isSelected)
        }
        .padding(.leading, CurioFormMetrics.rowLeadingPadding)
        .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
        .padding(.vertical, helpMessage != nil ? 2 : 0)
    }
}

/// Standardized form row with a left-aligned label (plus optional `"i"` tooltip) and a right-aligned picker, menu, or value control.
public struct CurioFormControlRow<Trailing: View>: View {
    public let title: String
    public var secondaryLabelStyle: Bool
    public var helpTitle: String?
    public var helpMessage: String?
    public var helpSteps: [String]
    public var helpExample: String?
    public var trailingInset: CGFloat
    private let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        _ title: String,
        secondaryLabelStyle: Bool = false,
        helpTitle: String? = nil,
        helpMessage: String? = nil,
        helpSteps: [String] = [],
        helpExample: String? = nil,
        trailingInset: CGFloat = CurioFormMetrics.switchTrailingPadding,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.secondaryLabelStyle = secondaryLabelStyle
        self.helpTitle = helpTitle
        self.helpMessage = helpMessage
        self.helpSteps = helpSteps
        self.helpExample = helpExample
        self.trailingInset = trailingInset
        self.trailing = trailing()
    }

    private var labelHeader: some View {
        HStack(spacing: 4) {
            Text(title)
                .font(secondaryLabelStyle ? CurioTypography.rowTitle : CurioTypography.fieldValue)
                .foregroundStyle(secondaryLabelStyle ? .secondary : .primary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
            if let helpMessage {
                CurioInfoTooltipButton(
                    title: helpTitle ?? title,
                    message: helpMessage,
                    steps: helpSteps,
                    example: helpExample
                )
            }
        }
    }

    public var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    labelHeader
                    trailing
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    labelHeader
                        .fixedSize(horizontal: true, vertical: false)

                    Spacer(minLength: 12)

                    trailing
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight, alignment: .leading)
        .padding(.leading, CurioFormMetrics.rowLeadingPadding)
        .padding(.trailing, trailingInset)
        .padding(.vertical, CurioFormMetrics.rowVerticalPadding)
    }
}

/// Standardized single-line text input row for form cards (standalone full-width input with optional trailing caption).
public struct CurioFormTextInputRow: View {
    public let placeholder: String
    @Binding public var text: String
    public var trailingCaption: String?
    public var monospaced: Bool
    public var onSubmitAction: (() -> Void)?

    public init(
        _ placeholder: String,
        text: Binding<String>,
        trailingCaption: String? = nil,
        monospaced: Bool = false,
        onSubmitAction: (() -> Void)? = nil
    ) {
        self.placeholder = placeholder
        self._text = text
        self.trailingCaption = trailingCaption
        self.monospaced = monospaced
        self.onSubmitAction = onSubmitAction
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 12) {
            TextField(
                "",
                text: $text,
                prompt: Text(placeholder).foregroundStyle(.secondary.opacity(0.55))
            )
            .textFieldStyle(.plain)
            .font(monospaced ? CurioTypography.codeValue : CurioTypography.fieldValue)
            .accessibilityLabel(placeholder)
            .onSubmit {
                onSubmitAction?()
            }

            if let trailingCaption, !trailingCaption.isEmpty {
                Text(trailingCaption)
                    .font(CurioTypography.secondaryMeta)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight, alignment: .leading)
        .padding(.leading, CurioFormMetrics.rowLeadingPadding)
        .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
        .padding(.vertical, CurioFormMetrics.rowVerticalPadding)
    }
}

/// Apple HIG `GroupedFormStyle` / `LabeledContent` text input row:
/// keeps a persistent leading field label aligned across every row in a `CurioFormCard`
/// while pairing it with a clean prompt, optional required indicator, suffix unit, and inline format feedback.
public struct CurioFormLabeledTextFieldRow: View {
    public let title: String
    @Binding public var text: String
    public var prompt: String
    public var isRequired: Bool
    public var monospaced: Bool
    public var trailingAligned: Bool
    public var suffixCaption: String?
    public var validationWarning: String?
    public var onSubmitAction: (() -> Void)?

    public init(
        _ title: String,
        text: Binding<String>,
        prompt: String = "",
        isRequired: Bool = false,
        monospaced: Bool = false,
        trailingAligned: Bool = false,
        suffixCaption: String? = nil,
        validationWarning: String? = nil,
        onSubmitAction: (() -> Void)? = nil
    ) {
        self.title = title
        self._text = text
        self.prompt = prompt
        self.isRequired = isRequired
        self.monospaced = monospaced
        self.trailingAligned = trailingAligned
        self.suffixCaption = suffixCaption
        self.validationWarning = validationWarning
        self.onSubmitAction = onSubmitAction
    }

    private var resolvedPrompt: String {
        if !prompt.isEmpty { return prompt }
        return isRequired ? "Required" : ""
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 12) {
            HStack(spacing: 4) {
                Text(title)
                    .font(CurioTypography.fieldValue)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if isRequired {
                    Text("*")
                        .font(CurioTypography.rowTitleSemibold)
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                }
            }
            .frame(minWidth: 84, idealWidth: 112, maxWidth: 148, alignment: .leading)
            .help(title)

            if trailingAligned {
                Spacer(minLength: 4)
            }

            TextField(
                "",
                text: $text,
                prompt: Text(resolvedPrompt).foregroundStyle(.secondary.opacity(0.50))
            )
            .textFieldStyle(.plain)
            .multilineTextAlignment(trailingAligned ? .trailing : .leading)
            .font(monospaced ? CurioTypography.codeValue : CurioTypography.fieldValue)
            .accessibilityLabel(isRequired ? "\(title), required" : title)
            .onSubmit {
                onSubmitAction?()
            }

            if let validationWarning, !validationWarning.isEmpty {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(CurioTypography.secondaryMeta)
                    .foregroundStyle(.orange)
                    .help(validationWarning)
                    .accessibilityLabel(validationWarning)
            }

            if let suffixCaption, !suffixCaption.isEmpty {
                Text(suffixCaption)
                    .font(CurioTypography.secondaryMetaMedium)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight, alignment: .leading)
        .padding(.leading, CurioFormMetrics.rowLeadingPadding)
        .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
        .padding(.vertical, CurioFormMetrics.rowVerticalPadding)
    }
}

/// Apple HIG `GroupedFormStyle` secret input row: persistent leading label + masked/revealed value + reveal button.
public struct CurioFormLabeledSecureFieldRow: View {
    public let title: String
    @Binding public var text: String
    @Binding public var isRevealed: Bool
    public var prompt: String
    public var isRequired: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        _ title: String,
        text: Binding<String>,
        isRevealed: Binding<Bool>,
        prompt: String = "Enter secret…",
        isRequired: Bool = false
    ) {
        self.title = title
        self._text = text
        self._isRevealed = isRevealed
        self.prompt = prompt
        self.isRequired = isRequired
    }

    public var body: some View {
        let promptText = Text(prompt).foregroundStyle(.secondary.opacity(0.50))

        HStack(alignment: .center, spacing: 12) {
            HStack(spacing: 4) {
                Text(title)
                    .font(CurioTypography.fieldValue)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if isRequired {
                    Text("*")
                        .font(CurioTypography.rowTitleSemibold)
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                }
            }
            .frame(minWidth: 84, idealWidth: 112, maxWidth: 148, alignment: .leading)
            .help(title)

            if isRevealed {
                TextField("", text: $text, prompt: promptText)
                    .textFieldStyle(.plain)
                    .font(CurioTypography.codeValue)
                    .accessibilityLabel(isRequired ? "\(title), required" : title)
            } else {
                SecureField("", text: $text, prompt: promptText)
                    .textFieldStyle(.plain)
                    .font(CurioTypography.fieldValue)
                    .accessibilityLabel(isRequired ? "\(title), required" : title)
            }

            Button {
                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                    isRevealed.toggle()
                }
            } label: {
                Image(systemName: isRevealed ? "eye.slash" : "eye")
                    .font(CurioTypography.secondaryMetaMedium)
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isRevealed ? "Hide" : "Reveal")
            .accessibilityLabel(isRevealed ? "Hide \(title)" : "Reveal \(title)")
        }
        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight, alignment: .leading)
        .padding(.leading, CurioFormMetrics.rowLeadingPadding)
        .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
        .padding(.vertical, CurioFormMetrics.rowVerticalPadding)
    }
}

/// Calm, neutral grouped workspace canvas matching Collections Database (`#F2F3F7` light / `#131418` dark).
public struct CurioColumnBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    public init() {}

    public var body: some View {
        ZStack {
            if colorScheme == .dark {
                Color(red: 0.082, green: 0.086, blue: 0.102)
            } else {
                Color(red: 0.946, green: 0.949, blue: 0.966)
            }

            if !reduceTransparency {
                LinearGradient(
                    colors: [
                        Color.white.opacity(colorScheme == .dark ? 0.022 : 0.42),
                        Color.clear
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .ignoresSafeArea()
    }
}

/// Clean Apple-style colored SF Symbol icon (no surrounding box) used across Settings and pickers.
public struct CurioSettingsBadgeIcon: View {
    public let systemName: String
    public let colorHex: String
    @Environment(\.colorScheme) private var colorScheme

    public init(systemName: String, colorHex: String) {
        self.systemName = systemName
        self.colorHex = colorHex
    }

    public var body: some View {
        Image(systemName: systemName)
            .font(CurioTypography.sectionTitle.weight(.medium))
            .foregroundStyle(Color.curioSystemIconColor(hex: colorHex, colorScheme: colorScheme))
            .frame(width: 24, height: 24)
            .accessibilityHidden(true)
    }
}

public struct FluidInteractiveCardStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.99 : 1.0)
            .animation(
                reduceMotion ? .linear(duration: 0.08) : CurioMotion.microSpring,
                value: configuration.isPressed
            )
    }
}

// MARK: - Apple Progressive Scroll Edge Blur & Elastic Boundary Bounce System

public enum CurioScrollEdgeMaskStyle: Hashable, Sendable {
    case top
    case bottom
    case leading
    case trailing
    case headerPocket
}

public final class PassthroughVisualEffectView: NSVisualEffectView {
    public override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    public override var acceptsFirstResponder: Bool {
        false
    }
}

public enum CurioScrollPocketStyle: Hashable, Sendable {
    /// Matches `CurioColumnBackground` (`#F1F2F6` light / `#15161A` dark) used by workspace columns and modal sheets.
    case canvas
    /// Matches `CurioSidebarSurfaceModifier` translucent `.regularMaterial` sidebar backdrop.
    case sidebar
}

/// Non-interactive WindowServer `CABackdropLayer` (`NSVisualEffectView`, `blendingMode = .withinWindow`) edge overlay
/// masked by an exact cubic Hermite S-curve (`1.0` across `0 .. solidFraction`, tapering smoothly `1.0 -> 0.0` across the feather strip).
/// Never touches `NSScrollView.layer?.filters` or wraps `ScrollView` in `.mask`, preserving 100% native Retina 2x/3x font & vector sharpness!
public struct CurioProgressiveBlurOverlay: NSViewRepresentable {
    public enum EdgeDirection: Hashable, Sendable {
        case top
        case bottom
        case leading
        case trailing
    }

    public var solidFraction: CGFloat
    public var direction: EdgeDirection
    public var material: NSVisualEffectView.Material = .headerView

    public var isBottomEdge: Bool {
        get { direction == .bottom }
        set { direction = newValue ? .bottom : .top }
    }

    public init(
        solidFraction: CGFloat = 0,
        isBottomEdge: Bool = false,
        material: NSVisualEffectView.Material = .headerView
    ) {
        self.solidFraction = solidFraction
        self.direction = isBottomEdge ? .bottom : .top
        self.material = material
    }

    public init(
        solidFraction: CGFloat = 0,
        direction: EdgeDirection,
        material: NSVisualEffectView.Material = .headerView
    ) {
        self.solidFraction = solidFraction
        self.direction = direction
        self.material = material
    }

    private struct CacheKey: Hashable {
        let solidPermille: Int
        let direction: EdgeDirection
    }

    @MainActor
    private static var maskCache: [CacheKey: NSImage] = [:]

    @MainActor
    public static func sCurveMaskImage(solidFraction: CGFloat, isBottomEdge: Bool) -> NSImage {
        sCurveMaskImage(solidFraction: solidFraction, direction: isBottomEdge ? .bottom : .top)
    }

    @MainActor
    public static func sCurveMaskImage(solidFraction: CGFloat, direction: EdgeDirection) -> NSImage {
        let clampedSolid = min(0.92, max(0.0, solidFraction))
        let key = CacheKey(
            solidPermille: Int((clampedSolid * 200.0).rounded()),
            direction: direction
        )
        if let cached = maskCache[key] {
            return cached
        }

        let isHorizontal = (direction == .leading || direction == .trailing)
        let width = isHorizontal ? 256 : 4
        let height = isHorizontal ? 4 : 256
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let quantizedSolid = CGFloat(key.solidPermille) / 200.0

        guard let ctx = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return NSImage(size: NSSize(width: width, height: height))
        }

        if isHorizontal {
            for x in 0..<width {
                let normFromLeading = CGFloat(x) / CGFloat(width - 1)
                let distFromActiveEdge = (direction == .trailing) ? (1.0 - normFromLeading) : normFromLeading

                let alpha: CGFloat
                if distFromActiveEdge <= quantizedSolid {
                    alpha = 1.0
                } else {
                    let t = min(1.0, max(0.0, (distFromActiveEdge - quantizedSolid) / max(0.001, 1.0 - quantizedSolid)))
                    let smooth = t * t * (3.0 - 2.0 * t)
                    alpha = 1.0 - smooth
                }

                let aByte = UInt8(max(0, min(255, Int((alpha * 255.0).rounded()))))
                for row in 0..<height {
                    let idx = (row * width + x) * 4
                    pixels[idx + 0] = 0
                    pixels[idx + 1] = 0
                    pixels[idx + 2] = 0
                    pixels[idx + 3] = aByte
                }
            }
        } else {
            // In CGContext, y = height - 1 is the TOP of the NSView and y = 0 is the BOTTOM of the NSView.
            for y in 0..<height {
                let normFromBottom = CGFloat(y) / CGFloat(height - 1)
                let distFromActiveEdge = (direction == .bottom) ? normFromBottom : (1.0 - normFromBottom)

                let alpha: CGFloat
                if distFromActiveEdge <= quantizedSolid {
                    alpha = 1.0
                } else {
                    let t = min(1.0, max(0.0, (distFromActiveEdge - quantizedSolid) / max(0.001, 1.0 - quantizedSolid)))
                    let smooth = t * t * (3.0 - 2.0 * t) // Cubic Hermite S-curve
                    alpha = 1.0 - smooth
                }

                let aByte = UInt8(max(0, min(255, Int((alpha * 255.0).rounded()))))
                let bufRow = (height - 1) - y
                let rowBase = bufRow * width * 4
                for x in 0..<width {
                    let idx = rowBase + x * 4
                    pixels[idx + 0] = 0
                    pixels[idx + 1] = 0
                    pixels[idx + 2] = 0
                    pixels[idx + 3] = aByte
                }
            }
        }

        let image: NSImage
        if let cgImage = ctx.makeImage() {
            image = NSImage(cgImage: cgImage, size: NSSize(width: width, height: height))
        } else {
            image = NSImage(size: NSSize(width: width, height: height))
        }
        image.capInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
        image.resizingMode = .stretch
        maskCache[key] = image
        return image
    }

    public func makeNSView(context: Context) -> PassthroughVisualEffectView {
        let view = PassthroughVisualEffectView()
        view.blendingMode = .withinWindow
        view.material = material
        view.state = .active
        view.maskImage = Self.sCurveMaskImage(solidFraction: solidFraction, direction: direction)
        return view
    }

    public func updateNSView(_ nsView: PassthroughVisualEffectView, context: Context) {
        if nsView.material != material {
            nsView.material = material
        }
        if nsView.state != .active {
            nsView.state = .active
        }
        nsView.maskImage = Self.sCurveMaskImage(solidFraction: solidFraction, direction: direction)
    }
}

/// Configures the backing AppKit `NSScrollView` (`HostingScrollView`) STRICTLY for native trackpad rubber-banding (`scrollElasticity`).
/// Never sets `layerUsesCoreImageFilters` or `sv.layer?.filters`, keeping 100% native Retina subpixel/vector text rendering!
struct CurioElasticScrollBridge: NSViewRepresentable {
    let axes: Axis.Set

    final class ProbeView: NSView {
        var axes: Axis.Set = .vertical
        private weak var cachedScrollView: NSScrollView?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            CurioKeyboardFocusCoordinator.shared.installIfNeeded()
            CurioKeyboardFocusCoordinator.shared.scheduleClearNonTextButtonFocus(in: window)
            applyElasticityOnly()
        }

        override func layout() {
            super.layout()
            applyElasticityOnly()
        }

        func applyElasticityOnly() {
            guard let sv = resolveBackingScrollView() else { return }
            let wantV: NSScrollView.Elasticity = axes.contains(.vertical) ? .allowed : .automatic
            let wantH: NSScrollView.Elasticity = axes.contains(.horizontal) ? .allowed : .automatic
            if sv.verticalScrollElasticity != wantV { sv.verticalScrollElasticity = wantV }
            if sv.horizontalScrollElasticity != wantH { sv.horizontalScrollElasticity = wantH }
            if sv.layer?.filters?.isEmpty == false {
                sv.layer?.filters = nil
            }
        }

        private func resolveBackingScrollView() -> NSScrollView? {
            if let existing = cachedScrollView, existing.window != nil {
                return existing
            }
            var current: NSView? = superview
            for _ in 0..<4 {
                guard let container = current else { break }
                if let sv = container as? NSScrollView {
                    cachedScrollView = sv
                    return sv
                }
                if let hit = Self.findImmediateScrollView(in: container, depth: 0) {
                    cachedScrollView = hit
                    return hit
                }
                if container is NSClipView { break }
                current = container.superview
            }
            return nil
        }

        private static func findImmediateScrollView(in view: NSView, depth: Int) -> NSScrollView? {
            if let sv = view as? NSScrollView { return sv }
            guard depth <= 2, !(view is NSClipView) else { return nil }
            for sub in view.subviews {
                if let hit = findImmediateScrollView(in: sub, depth: depth + 1) {
                    return hit
                }
            }
            return nil
        }
    }

    func makeNSView(context: Context) -> ProbeView {
        let v = ProbeView(frame: .zero)
        v.axes = axes
        return v
    }

    func updateNSView(_ nsView: ProbeView, context: Context) {
        nsView.axes = axes
        nsView.applyElasticityOnly()
    }
}

/// Configures the backing AppKit `NSScrollView` for structured Table and Board panes so scroll stops crisply
/// at row 1 (`y == 0`) and column 1 (`x == 0`) without pulling headers/rows into empty space or bouncing when content fits.
struct CurioClampedScrollBridge: NSViewRepresentable {
    let axes: Axis.Set

    final class ClampedProbeView: NSView {
        var axes: Axis.Set = .vertical
        private weak var cachedScrollView: NSScrollView?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            CurioKeyboardFocusCoordinator.shared.installIfNeeded()
            CurioKeyboardFocusCoordinator.shared.scheduleClearNonTextButtonFocus(in: window)
            applyClampedElasticity()
        }

        override func layout() {
            super.layout()
            applyClampedElasticity()
        }

        func applyClampedElasticity() {
            guard let sv = resolveBackingScrollView() else { return }
            if sv.verticalScrollElasticity != .none { sv.verticalScrollElasticity = .none }
            if sv.horizontalScrollElasticity != .none { sv.horizontalScrollElasticity = .none }
            if sv.layer?.filters?.isEmpty == false {
                sv.layer?.filters = nil
            }
        }

        private func resolveBackingScrollView() -> NSScrollView? {
            if let existing = cachedScrollView, existing.window != nil {
                return existing
            }
            var current: NSView? = superview
            for _ in 0..<4 {
                guard let container = current else { break }
                if let sv = container as? NSScrollView {
                    cachedScrollView = sv
                    return sv
                }
                if let hit = Self.findImmediateScrollView(in: container, depth: 0) {
                    cachedScrollView = hit
                    return hit
                }
                if container is NSClipView { break }
                current = container.superview
            }
            return nil
        }

        private static func findImmediateScrollView(in view: NSView, depth: Int) -> NSScrollView? {
            if let sv = view as? NSScrollView { return sv }
            guard depth <= 2, !(view is NSClipView) else { return nil }
            for sub in view.subviews {
                if let hit = findImmediateScrollView(in: sub, depth: depth + 1) {
                    return hit
                }
            }
            return nil
        }
    }

    func makeNSView(context: Context) -> ClampedProbeView {
        let v = ClampedProbeView(frame: .zero)
        v.axes = axes
        return v
    }

    func updateNSView(_ nsView: ClampedProbeView, context: Context) {
        nsView.axes = axes
        nsView.applyClampedElasticity()
    }
}

public extension View {
    /// Applies size-gated, non-overshooting native scrolling to structured Table and Board panes so they only scroll
    /// when content exceeds the viewport and never pull down past row 1 or sideways past column 1.
    func curioClampedScroll(axes: Axis.Set = .vertical) -> some View {
        self
            .scrollBounceBehavior(.basedOnSize, axes: axes)
            .background(CurioClampedScrollBridge(axes: axes))
    }
}

struct CurioScrollGeometrySnapshot: Equatable, Sendable {
    var offsetX: CGFloat = 0
    var offsetY: CGFloat = 0
    var contentWidth: CGFloat = 0
    var contentHeight: CGFloat = 0
    var containerWidth: CGFloat = 0
    var containerHeight: CGFloat = 0
    var rawTopScrolled: CGFloat = 0
    var rawBottomRemaining: CGFloat = 0
    var rawLeadingScrolled: CGFloat = 0
    var rawTrailingRemaining: CGFloat = 0

    private static func quantize(_ value: CGFloat) -> CGFloat {
        value.rounded()
    }

    init() {}

    init(from geo: ScrollGeometry) {
        let topScrolled = geo.contentOffset.y + geo.contentInsets.top
        let bottomRem = (geo.contentSize.height + geo.contentInsets.bottom) - (geo.contentOffset.y + geo.containerSize.height)
        let leadScrolled = geo.contentOffset.x + geo.contentInsets.leading
        let trailRem = (geo.contentSize.width + geo.contentInsets.trailing) - (geo.contentOffset.x + geo.containerSize.width)

        self.offsetX = Self.quantize(geo.contentOffset.x)
        self.offsetY = Self.quantize(geo.contentOffset.y)
        self.contentWidth = Self.quantize(geo.contentSize.width)
        self.contentHeight = Self.quantize(geo.contentSize.height)
        self.containerWidth = Self.quantize(geo.containerSize.width)
        self.containerHeight = Self.quantize(geo.containerSize.height)
        self.rawTopScrolled = Self.quantize(topScrolled)
        self.rawBottomRemaining = Self.quantize(bottomRem)
        self.rawLeadingScrolled = Self.quantize(leadScrolled)
        self.rawTrailingRemaining = Self.quantize(trailRem)
    }

    var topProgress: CGFloat {
        min(1, max(0, rawTopScrolled / 22.0))
    }

    var bottomProgress: CGFloat {
        min(1, max(0, rawBottomRemaining / 22.0))
    }

    var leadingProgress: CGFloat {
        min(1, max(0, rawLeadingScrolled / 20.0))
    }

    var trailingProgress: CGFloat {
        min(1, max(0, rawTrailingRemaining / 20.0))
    }
}

private struct CurioScrollEdgeProgressState: Equatable {
    var topProgress: CGFloat = 0
    var bottomProgress: CGFloat = 0
    var leadingProgress: CGFloat = 0
    var trailingProgress: CGFloat = 0

    init() {}

    init(from snapshot: CurioScrollGeometrySnapshot, edges: Edge.Set) {
        @inline(__always)
        func quantize(_ value: CGFloat) -> CGFloat {
            let clamped = min(1, max(0, value))
            return (clamped * 50).rounded() / 50
        }
        self.topProgress = edges.contains(.top) ? quantize(snapshot.topProgress) : 0
        self.bottomProgress = edges.contains(.bottom) ? quantize(snapshot.bottomProgress) : 0
        self.leadingProgress = edges.contains(.leading) ? quantize(snapshot.leadingProgress) : 0
        self.trailingProgress = edges.contains(.trailing) ? quantize(snapshot.trailingProgress) : 0
    }
}

@MainActor
private final class CurioBoundaryHapticBox {
    var lastBoundaryHapticTime: TimeInterval = 0
}

public struct CurioFluidScrollModifier<FloatingTop: View>: ViewModifier {
    public let axes: Axis.Set
    public let edges: Edge.Set
    public let edgeBlurLength: CGFloat
    public let pocketStyle: CurioScrollPocketStyle
    public let hasFloatingTop: Bool
    private let floatingTop: () -> FloatingTop

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.curioStaticSnapshotMode) private var staticSnapshotMode
    @Environment(\.colorScheme) private var colorScheme

    @State private var edgeProgress = CurioScrollEdgeProgressState()
    @State private var measuredTopHeaderHeight: CGFloat
    @State private var boundaryBumpY: CGFloat = 0
    @State private var boundaryBumpX: CGFloat = 0
    @State private var hapticBox = CurioBoundaryHapticBox()

    public init(
        axes: Axis.Set,
        edges: Edge.Set,
        edgeBlurLength: CGFloat,
        pocketStyle: CurioScrollPocketStyle = .canvas,
        initialHeaderHeight: CGFloat = CurioTopBarMetrics.height,
        hasFloatingTop: Bool,
        @ViewBuilder floatingTop: @escaping () -> FloatingTop
    ) {
        self.axes = axes
        self.edges = edges
        self.edgeBlurLength = edgeBlurLength
        self.pocketStyle = pocketStyle
        self.hasFloatingTop = hasFloatingTop
        self.floatingTop = floatingTop
        self._measuredTopHeaderHeight = State(initialValue: initialHeaderHeight)
    }

    private var activeTopProgress: CGFloat {
        edgeProgress.topProgress
    }

    private var activeBottomProgress: CGFloat {
        edgeProgress.bottomProgress
    }

    private var activeLeadingProgress: CGFloat {
        edgeProgress.leadingProgress
    }

    private var activeTrailingProgress: CGFloat {
        edgeProgress.trailingProgress
    }

    private var resolvedTopHeaderHeight: CGFloat {
        max(36.0, measuredTopHeaderHeight.rounded())
    }

    /// Clear boundary slightly below the floating top buttons & title so scrolled content blurs & dissolves
    /// before reaching any header button or title.
    private var effectiveTopClearEnd: CGFloat {
        guard hasFloatingTop else { return 0 }
        return max(0, resolvedTopHeaderHeight - 4.0)
    }

    private var topFeatherHeight: CGFloat {
        min(36.0, max(28.0, 94.0 - effectiveTopClearEnd))
    }

    private var resolvedSurfaceTint: Color {
        switch pocketStyle {
        case .canvas:
            return colorScheme == .dark
                ? Color(red: 0.082, green: 0.086, blue: 0.102)
                : Color(red: 0.946, green: 0.949, blue: 0.966)
        case .sidebar:
            return colorScheme == .dark
                ? Color(red: 0.120, green: 0.125, blue: 0.148)
                : Color(red: 0.952, green: 0.955, blue: 0.968)
        }
    }

    private var pocketPeakTintOpacity: Double {
        switch pocketStyle {
        case .canvas:
            return colorScheme == .dark ? 0.90 : 0.88
        case .sidebar:
            return colorScheme == .dark ? 0.78 : 0.76
        }
    }

    public func body(content: Content) -> some View {
        let baseScroll = content
            .scrollBounceBehavior(.always, axes: axes)
            .curioScrollEdgeSoft(for: edges)
            .background(CurioElasticScrollBridge(axes: axes))
            .onScrollGeometryChange(for: CurioScrollGeometrySnapshot.self) { geo in
                CurioScrollGeometrySnapshot(from: geo)
            } action: { oldVal, newVal in
                let nextEdge = CurioScrollEdgeProgressState(from: newVal, edges: edges)
                if nextEdge != edgeProgress {
                    edgeProgress = nextEdge
                }
                handleBoundaryArrival(from: oldVal, to: newVal)
            }

        let insetScroll = Group {
            if hasFloatingTop {
                baseScroll.safeAreaInset(edge: .top, spacing: 0) {
                    Color.clear
                        .frame(height: resolvedTopHeaderHeight)
                        .allowsHitTesting(false)
                }
            } else {
                baseScroll
            }
        }

        // CRITICAL: Keep `insetScroll` 100% unmasked (`no .mask`, `no .drawingGroup()`, `no CALayer.filters`)
        // with exact integer `0` offset at rest so every row inside `ScrollView` renders at native Retina sharpness!
        insetScroll
            .offset(x: boundaryBumpX.rounded(), y: boundaryBumpY.rounded())
            .overlay(alignment: .leading) {
                if axes.contains(.horizontal),
                   edges.contains(.leading),
                   activeLeadingProgress > 0.01,
                   !reduceTransparency,
                   !staticSnapshotMode {
                    horizontalEdgeBlurStrip(direction: .leading, progress: activeLeadingProgress)
                }
            }
            .overlay(alignment: .trailing) {
                if axes.contains(.horizontal),
                   edges.contains(.trailing),
                   activeTrailingProgress > 0.01,
                   !reduceTransparency,
                   !staticSnapshotMode {
                    horizontalEdgeBlurStrip(direction: .trailing, progress: activeTrailingProgress)
                }
            }
            .overlay(alignment: .bottom) {
                if axes.contains(.vertical),
                   edges.contains(.bottom),
                   activeBottomProgress > 0.01,
                   !reduceTransparency,
                   !staticSnapshotMode {
                    bottomEdgeBlurStrip
                }
            }
            .overlay(alignment: .top) {
                if hasFloatingTop {
                    ZStack(alignment: .top) {
                        if activeTopProgress > 0.01 {
                            topHeaderPocketBlurStrip
                        }
                        floatingTop()
                            .onGeometryChange(for: CGFloat.self) { proxy in
                                proxy.size.height
                            } action: { newHeight in
                                let rounded = newHeight.rounded()
                                if newHeight > 1.0, abs(measuredTopHeaderHeight - rounded) > 0.5 {
                                    var tx = Transaction()
                                    tx.disablesAnimations = true
                                    withTransaction(tx) {
                                        measuredTopHeaderHeight = rounded
                                    }
                                }
                            }
                    }
                } else if axes.contains(.vertical),
                          edges.contains(.top),
                          activeTopProgress > 0.01,
                          !reduceTransparency,
                          !staticSnapshotMode {
                    topSimpleEdgeBlurStrip
                }
            }
    }

    @ViewBuilder
    private var topHeaderPocketBlurStrip: some View {
        let clearEnd = effectiveTopClearEnd
        let feather = topFeatherHeight
        let totalHeight = clearEnd + feather
        let solidRatio = totalHeight > 0 ? (clearEnd / totalHeight) : 0.60
        let engageOpacity = Double(min(1.0, activeTopProgress * 1.85))
        let surfaceTint = resolvedSurfaceTint
        let peak = pocketPeakTintOpacity

        if reduceTransparency {
            VStack(spacing: 0) {
                Rectangle()
                    .fill(surfaceTint)
                    .frame(height: resolvedTopHeaderHeight)
                Rectangle()
                    .fill(Color.primary.opacity(0.10))
                    .frame(height: 0.75)
            }
            .opacity(Double(min(1.0, activeTopProgress * 2.5)))
            .allowsHitTesting(false)
        } else if !staticSnapshotMode {
            ZStack(alignment: .top) {
                CurioProgressiveBlurOverlay(
                    solidFraction: solidRatio,
                    direction: .top,
                    material: .headerView
                )

                // Matching smooth S-curve surface tint fade so scrolled glyphs blur & dissolve completely before toolbar buttons/titles
                LinearGradient(
                    stops: [
                        .init(color: surfaceTint.opacity(peak), location: 0.0),
                        .init(color: surfaceTint.opacity(peak * 0.94), location: solidRatio),
                        .init(color: surfaceTint.opacity(peak * 0.66), location: solidRatio + (1.0 - solidRatio) * 0.26),
                        .init(color: surfaceTint.opacity(peak * 0.34), location: solidRatio + (1.0 - solidRatio) * 0.56),
                        .init(color: surfaceTint.opacity(peak * 0.10), location: solidRatio + (1.0 - solidRatio) * 0.82),
                        .init(color: surfaceTint.opacity(0.0), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .frame(height: totalHeight)
            .opacity(engageOpacity)
            .allowsHitTesting(false)
        }
    }

    private var topSimpleEdgeBlurStrip: some View {
        let surfaceTint = resolvedSurfaceTint
        let h = max(24.0, min(40.0, edgeBlurLength))
        return ZStack(alignment: .top) {
            CurioProgressiveBlurOverlay(solidFraction: 0.18, direction: .top, material: .headerView)
            LinearGradient(
                stops: [
                    .init(color: surfaceTint.opacity(0.95), location: 0.0),
                    .init(color: surfaceTint.opacity(0.76), location: 0.24),
                    .init(color: surfaceTint.opacity(0.44), location: 0.52),
                    .init(color: surfaceTint.opacity(0.14), location: 0.78),
                    .init(color: surfaceTint.opacity(0.0), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(height: h)
        .opacity(Double(min(1.0, activeTopProgress * 1.45)))
        .allowsHitTesting(false)
    }

    private var bottomEdgeBlurStrip: some View {
        let surfaceTint = resolvedSurfaceTint
        let h = max(26.0, min(38.0, edgeBlurLength))
        return ZStack(alignment: .bottom) {
            CurioProgressiveBlurOverlay(solidFraction: 0.16, direction: .bottom, material: .headerView)
            LinearGradient(
                stops: [
                    .init(color: surfaceTint.opacity(0.0), location: 0.0),
                    .init(color: surfaceTint.opacity(0.14), location: 0.22),
                    .init(color: surfaceTint.opacity(0.44), location: 0.48),
                    .init(color: surfaceTint.opacity(0.76), location: 0.76),
                    .init(color: surfaceTint.opacity(0.95), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(height: h)
        .opacity(Double(min(1.0, activeBottomProgress * 1.45)))
        .allowsHitTesting(false)
    }

    private func horizontalEdgeBlurStrip(
        direction: CurioProgressiveBlurOverlay.EdgeDirection,
        progress: CGFloat
    ) -> some View {
        let surfaceTint = resolvedSurfaceTint
        let w = max(20.0, min(36.0, edgeBlurLength))
        let isLeading = (direction == .leading)
        return ZStack(alignment: isLeading ? .leading : .trailing) {
            CurioProgressiveBlurOverlay(solidFraction: 0.16, direction: direction, material: .headerView)
            LinearGradient(
                stops: isLeading
                    ? [
                        .init(color: surfaceTint.opacity(0.94), location: 0.0),
                        .init(color: surfaceTint.opacity(0.66), location: 0.30),
                        .init(color: surfaceTint.opacity(0.28), location: 0.64),
                        .init(color: surfaceTint.opacity(0.0), location: 1.0)
                    ]
                    : [
                        .init(color: surfaceTint.opacity(0.0), location: 0.0),
                        .init(color: surfaceTint.opacity(0.28), location: 0.36),
                        .init(color: surfaceTint.opacity(0.66), location: 0.70),
                        .init(color: surfaceTint.opacity(0.94), location: 1.0)
                    ],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
        .frame(width: w)
        .opacity(Double(min(1.0, progress * 1.45)))
        .allowsHitTesting(false)
    }

    private func handleBoundaryArrival(from oldVal: CurioScrollGeometrySnapshot, to newVal: CurioScrollGeometrySnapshot) {
        // Ignore initial layout or content/viewport resize frames
        guard oldVal.contentHeight > 0 || oldVal.contentWidth > 0,
              abs(oldVal.contentHeight - newVal.contentHeight) < 1.0,
              abs(oldVal.containerHeight - newVal.containerHeight) < 1.0,
              abs(oldVal.contentWidth - newVal.contentWidth) < 1.0,
              abs(oldVal.containerWidth - newVal.containerWidth) < 1.0 else {
            return
        }

        // If AppKit's native trackpad rubber-banding is actively overshooting past the bound, stay at 0 so native 1:1 spring rules
        if newVal.rawBottomRemaining < -1.0 || newVal.rawTopScrolled < -1.0 {
            if boundaryBumpY != 0 {
                withAnimation(.easeOut(duration: 0.08)) { boundaryBumpY = 0 }
            }
        }
        if newVal.rawTrailingRemaining < -1.0 || newVal.rawLeadingScrolled < -1.0 {
            if boundaryBumpX != 0 {
                withAnimation(.easeOut(duration: 0.08)) { boundaryBumpX = 0 }
            }
        }

        let now = ProcessInfo.processInfo.systemUptime

        // Vertical bottom arrival (scrolling down to the bottom of the page)
        if axes.contains(.vertical) {
            let deltaY = newVal.offsetY - oldVal.offsetY
            let hitBottom = oldVal.rawBottomRemaining > 1.5 && newVal.rawBottomRemaining <= 0.5 && deltaY > 1.4
            let hitTop = oldVal.rawTopScrolled > 1.5 && newVal.rawTopScrolled <= 0.5 && deltaY < -1.4

            if hitBottom {
                fireSubtleBoundaryHaptic(at: now)
                // Synthesize crisp elastic bump when clamped (e.g., scroll wheel or non-momentum arrival)
                if !reduceMotion && newVal.rawBottomRemaining >= -0.5 {
                    let impulse = min(6.0, max(2.6, deltaY * 0.34))
                    triggerVerticalBump(-impulse)
                }
            } else if hitTop {
                fireSubtleBoundaryHaptic(at: now)
                if !reduceMotion && newVal.rawTopScrolled >= -0.5 {
                    let impulse = min(5.0, max(2.2, abs(deltaY) * 0.30))
                    triggerVerticalBump(impulse)
                }
            }
        }

        // Horizontal trailing/leading arrival
        if axes.contains(.horizontal) {
            let deltaX = newVal.offsetX - oldVal.offsetX
            let hitTrailing = oldVal.rawTrailingRemaining > 1.5 && newVal.rawTrailingRemaining <= 0.5 && deltaX > 1.4
            let hitLeading = oldVal.rawLeadingScrolled > 1.5 && newVal.rawLeadingScrolled <= 0.5 && deltaX < -1.4

            if hitTrailing {
                fireSubtleBoundaryHaptic(at: now)
                if !reduceMotion && newVal.rawTrailingRemaining >= -0.5 {
                    let impulse = min(5.0, max(2.2, deltaX * 0.30))
                    triggerHorizontalBump(-impulse)
                }
            } else if hitLeading {
                fireSubtleBoundaryHaptic(at: now)
                if !reduceMotion && newVal.rawLeadingScrolled >= -0.5 {
                    let impulse = min(5.0, max(2.2, abs(deltaX) * 0.30))
                    triggerHorizontalBump(impulse)
                }
            }
        }
    }

    private func fireSubtleBoundaryHaptic(at uptime: TimeInterval) {
        guard uptime - hapticBox.lastBoundaryHapticTime > 0.32 else { return }
        hapticBox.lastBoundaryHapticTime = uptime
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    private func triggerVerticalBump(_ delta: CGFloat) {
        withAnimation(.interpolatingSpring(stiffness: 420, damping: 24)) {
            boundaryBumpY = delta
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.055) {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.74, blendDuration: 0.08)) {
                boundaryBumpY = 0
            }
        }
    }

    private func triggerHorizontalBump(_ delta: CGFloat) {
        withAnimation(.interpolatingSpring(stiffness: 420, damping: 24)) {
            boundaryBumpX = delta
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.055) {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.74, blendDuration: 0.08)) {
                boundaryBumpX = 0
            }
        }
    }
}

// MARK: - Native macOS `NSSharingServicePicker` Popover Presenter & Anchor

@MainActor
public final class CurioShareAnchorBox {
    public weak var view: NSView?
    public init() {}
}

public struct CurioShareAnchorView: NSViewRepresentable {
    public let box: CurioShareAnchorBox

    public final class AnchorNSView: NSView {
        public override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    public init(box: CurioShareAnchorBox) {
        self.box = box
    }

    public func makeNSView(context: Context) -> AnchorNSView {
        let v = AnchorNSView(frame: .zero)
        if box.view == nil {
            box.view = v
        }
        return v
    }

    public func updateNSView(_ nsView: AnchorNSView, context: Context) {
        if !nsView.isHiddenOrHasHiddenAncestor || box.view == nil || box.view?.window == nil {
            box.view = nsView
        }
    }
}

@MainActor
public enum CurioSharingPresenter {
    /// Presents the native macOS `NSSharingServicePicker` popover (AirDrop, Mail, Messages, Notes, Shortcuts, Copy)
    /// anchored directly below `anchorView` (or at the current cursor location when invoked from a context menu).
    public static func present(items: [Any], relativeTo anchorView: NSView? = nil) {
        guard !items.isEmpty else { return }
        let picker = NSSharingServicePicker(items: items)
        if let anchorView, anchorView.window != nil, !anchorView.isHiddenOrHasHiddenAncestor {
            picker.show(relativeTo: anchorView.bounds, of: anchorView, preferredEdge: .minY)
            return
        }
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow,
              let contentView = window.contentView else {
            return
        }
        let winPoint = window.convertPoint(fromScreen: NSEvent.mouseLocation)
        let localPoint = contentView.convert(winPoint, from: nil)
        let rect = NSRect(origin: localPoint, size: NSSize(width: 2, height: 2))
        picker.show(relativeTo: rect, of: contentView, preferredEdge: .minY)
    }
}

// MARK: - Formulas 2.0 Cursor-Aware Monospaced Expression Editor (`CursorAwareFormulaTextField`)

/// Declarative insertion command targeting the exact live cursor/selection inside `CursorAwareFormulaTextField`.
public struct FormulaInsertRequest: Equatable, Sendable {
    public let id: UUID
    public let snippet: String
    public let cursorOffset: Int
    public let replaceEntireExpression: Bool

    public init(
        id: UUID = UUID(),
        snippet: String,
        cursorOffset: Int? = nil,
        replaceEntireExpression: Bool = false
    ) {
        self.id = id
        self.snippet = snippet
        self.cursorOffset = cursorOffset ?? (snippet as NSString).length
        self.replaceEntireExpression = replaceEntireExpression
    }
}

/// Native AppKit-backed monospaced formula editor that tracks live `selectedRange: NSRange` continuously,
/// disables curly smart-quote corruption (`"Monthly"` stays ASCII `"`), and inserts `{Field}` chips and
/// `FormulaFunctionSpec` snippets right at the caret (landing inside `ROUND(|, 2)` or `MONTHLY_COST(|, "Monthly")`)!
public struct CursorAwareFormulaTextField: NSViewRepresentable {
    @Binding public var text: String
    public var placeholder: String
    public var insertRequest: FormulaInsertRequest?

    public init(
        text: Binding<String>,
        placeholder: String,
        insertRequest: FormulaInsertRequest? = nil
    ) {
        self._text = text
        self.placeholder = placeholder
        self.insertRequest = insertRequest
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    public func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.hasHorizontalScroller = false

        let textView = NSTextView()
        textView.delegate = context.coordinator
        textView.drawsBackground = false
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        textView.textColor = .labelColor
        textView.insertionPointColor = .controlAccentColor
        textView.textContainerInset = NSSize(width: 4, height: 6)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 320, height: CGFloat.greatestFiniteMagnitude)
        textView.string = text

        let initialLen = (text as NSString).length
        context.coordinator.lastSelectedRange = NSRange(location: initialLen, length: 0)
        context.coordinator.textView = textView

        scrollView.documentView = textView
        return scrollView
    }

    public func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.text = $text
        guard let textView = nsView.documentView as? NSTextView else { return }
        context.coordinator.textView = textView

        if let req = insertRequest, context.coordinator.lastHandledRequestID != req.id {
            context.coordinator.lastHandledRequestID = req.id
            let currentNS = textView.string as NSString

            let newString: String
            let nextCaret: Int
            if req.replaceEntireExpression {
                newString = req.snippet
                let snippetLen = (req.snippet as NSString).length
                nextCaret = min(max(0, req.cursorOffset), snippetLen)
            } else {
                let rawSel = (textView.window?.firstResponder === textView)
                    ? textView.selectedRange()
                    : context.coordinator.lastSelectedRange
                let safeLoc = min(max(0, rawSel.location), currentNS.length)
                let safeLen = min(max(0, rawSel.length), currentNS.length - safeLoc)
                let safeRange = NSRange(location: safeLoc, length: safeLen)

                newString = currentNS.replacingCharacters(in: safeRange, with: req.snippet)
                let snippetLen = (req.snippet as NSString).length
                let clampedOffset = min(max(0, req.cursorOffset), snippetLen)
                nextCaret = safeLoc + clampedOffset
            }

            context.coordinator.isProgrammaticUpdate = true
            textView.string = newString
            let targetRange = NSRange(location: min(nextCaret, (newString as NSString).length), length: 0)
            textView.setSelectedRange(targetRange)
            context.coordinator.lastSelectedRange = targetRange
            context.coordinator.isProgrammaticUpdate = false

            if text != newString {
                text = newString
            }
            textView.window?.makeFirstResponder(textView)
            return
        }

        if textView.string != text && !context.coordinator.isProgrammaticUpdate {
            context.coordinator.isProgrammaticUpdate = true
            let prevSel = context.coordinator.lastSelectedRange
            textView.string = text
            let newLen = (text as NSString).length
            let clampedRange = NSRange(location: min(prevSel.location, newLen), length: 0)
            textView.setSelectedRange(clampedRange)
            context.coordinator.lastSelectedRange = clampedRange
            context.coordinator.isProgrammaticUpdate = false
        }
    }

    public final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        weak var textView: NSTextView?
        var lastSelectedRange: NSRange = NSRange(location: 0, length: 0)
        var lastHandledRequestID: UUID?
        var isProgrammaticUpdate: Bool = false

        init(text: Binding<String>) {
            self.text = text
        }

        public func textDidChange(_ notification: Notification) {
            guard !isProgrammaticUpdate, let tv = notification.object as? NSTextView else { return }
            lastSelectedRange = tv.selectedRange()
            if text.wrappedValue != tv.string {
                text.wrappedValue = tv.string
            }
        }

        public func textViewDidChangeSelection(_ notification: Notification) {
            guard !isProgrammaticUpdate, let tv = notification.object as? NSTextView else { return }
            lastSelectedRange = tv.selectedRange()
        }
    }
}

// MARK: - Zero-Blink Split Resize Cursor Lock & Progressive Boundary Fade Veil

/// Locks the macOS resize cursor across hover + active drag sessions and suspends `NSWindow` cursor-rect resets
/// during active separator dragging so fast mouse motion or pulling past a limit never blinks between `arrow` and `resizeLeftRight`.
@MainActor
public final class CurioResizeCursorController {
    public private(set) var isHovering: Bool = false
    public private(set) var isDragging: Bool = false
    public private(set) var isCursorActive: Bool = false
    private weak var lockedWindow: NSWindow?
    private let cursorProvider: () -> NSCursor
    private let applySystemCursor: Bool

    public init(
        applySystemCursor: Bool = true,
        cursor: @escaping () -> NSCursor = { .resizeLeftRight }
    ) {
        self.applySystemCursor = applySystemCursor
        self.cursorProvider = cursor
    }

    public func setHovering(_ hovering: Bool) {
        guard isHovering != hovering else { return }
        isHovering = hovering
        syncCursorState()
    }

    public func beginDrag(in window: NSWindow? = NSApp.keyWindow ?? NSApp.mainWindow) {
        if !isDragging {
            isDragging = true
            if applySystemCursor, let window, lockedWindow == nil {
                window.disableCursorRects()
                lockedWindow = window
            }
        }
        syncCursorState()
        if applySystemCursor {
            cursorProvider().set()
        }
    }

    public func updateDrag(in window: NSWindow? = NSApp.keyWindow ?? NSApp.mainWindow) {
        if !isDragging {
            beginDrag(in: window)
        } else if applySystemCursor {
            cursorProvider().set()
        }
    }

    public func endDrag() {
        guard isDragging else { return }
        isDragging = false
        if applySystemCursor, let win = lockedWindow {
            win.enableCursorRects()
            win.resetCursorRects()
            lockedWindow = nil
        }
        syncCursorState()
    }

    public func tearDown() {
        isHovering = false
        if isDragging {
            endDrag()
        } else {
            syncCursorState()
        }
    }

    private func syncCursorState() {
        let shouldShowResize = isHovering || isDragging
        if shouldShowResize && !isCursorActive {
            isCursorActive = true
            if applySystemCursor {
                cursorProvider().push()
            }
        } else if !shouldShowResize && isCursorActive {
            isCursorActive = false
            if applySystemCursor {
                NSCursor.pop()
            }
        } else if shouldShowResize && applySystemCursor {
            cursorProvider().set()
        }
    }
}

/// Subtle Apple progressive boundary-fade veil displayed along the compressed side of a split separator
/// strictly while the user drags past the separator's minimum (`tension < 0`) or maximum (`tension > 0`) stop.
public struct CurioSeparatorBoundaryFadeOverlay: View {
    public let tension: CGFloat
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.curioStaticSnapshotMode) private var staticSnapshotMode

    public init(tension: CGFloat) {
        self.tension = tension
    }

    public var body: some View {
        let magnitude = min(1.0, abs(tension))
        if magnitude > 0.01 {
            let compressingLeft = tension < 0
            let stripWidth: CGFloat = 26
            let peakAlpha = Double(magnitude) * (colorScheme == .dark ? 0.16 : 0.10)
            let midAlpha = peakAlpha * 0.42

            ZStack {
                if !reduceTransparency && !staticSnapshotMode {
                    CurioProgressiveBlurOverlay(
                        solidFraction: 0.08,
                        direction: compressingLeft ? .trailing : .leading,
                        material: .headerView
                    )
                    .opacity(Double(magnitude) * 0.36)
                }

                LinearGradient(
                    stops: compressingLeft
                        ? [
                            .init(color: Color.primary.opacity(0.0), location: 0.0),
                            .init(color: Color.primary.opacity(midAlpha * 0.45), location: 0.42),
                            .init(color: Color.primary.opacity(midAlpha), location: 0.76),
                            .init(color: Color.primary.opacity(peakAlpha), location: 1.0)
                        ]
                        : [
                            .init(color: Color.primary.opacity(peakAlpha), location: 0.0),
                            .init(color: Color.primary.opacity(midAlpha), location: 0.24),
                            .init(color: Color.primary.opacity(midAlpha * 0.45), location: 0.58),
                            .init(color: Color.primary.opacity(0.0), location: 1.0)
                        ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }
            .frame(width: stripWidth)
            .offset(x: compressingLeft ? -(stripWidth * 0.5) : (stripWidth * 0.5))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
