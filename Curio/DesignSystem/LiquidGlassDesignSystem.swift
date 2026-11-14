import AppKit
import SwiftUI

// MARK: - Hex Color Utility & Collections Database Swatches

public extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        case 3:
            (r, g, b) = (((int >> 8) & 0xF) * 17, ((int >> 4) & 0xF) * 17, (int & 0xF) * 17)
        default:
            (r, g, b) = (0, 122, 255)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: 1.0
        )
    }

    func toHexString() -> String {
        guard let nsColor = NSColor(self).usingColorSpace(.sRGB) else {
            return "#007AFF"
        }
        let r = Int((nsColor.redComponent * 255).rounded())
        let g = Int((nsColor.greenComponent * 255).rounded())
        let b = Int((nsColor.blueComponent * 255).rounded())
        return String(format: "#%02X%02X%02X", max(0, min(255, r)), max(0, min(255, g)), max(0, min(255, b)))
    }
}

public enum CurioColorPalette {
    /// Circular color swatches matching Collections Database's `New collection` palette.
    public static let collectionSwatches: [(name: String, hex: String)] = [
        ("Blue", "#007AFF"),
        ("Red", "#FF3B30"),
        ("Orange", "#FF9500"),
        ("Yellow", "#FFCC00"),
        ("Green", "#34C759"),
        ("Indigo", "#5856D6"),
        ("Purple", "#AF52DE"),
        ("Coral", "#FF6B8B"),
        ("Pink", "#FF2D55"),
        ("Teal", "#00C7BE"),
        ("Slate", "#64748B")
    ]

    public static let dropdownPresets: [(name: String, hex: String)] = collectionSwatches

    public static let collectionIcons: [String] = [
        "folder",
        "clock.arrow.circlepath",
        "book.closed",
        "person.crop.circle",
        "creditcard",
        "shippingbox",
        "key",
        "opticaldisc",
        "film",
        "gamecontroller",
        "note.text",
        "star",
        "tag",
        "briefcase",
        "house",
        "heart",
        "camera",
        "music.note.list",
        "graduationcap",
        "globe"
    ]

    public static func iconLabel(for symbol: String) -> String {
        switch symbol {
        case "folder": return "Folder"
        case "clock.arrow.circlepath": return "History"
        case "book.closed": return "Book"
        case "person.crop.circle": return "Person"
        case "creditcard": return "Card"
        case "shippingbox": return "Box"
        case "key": return "Key"
        case "opticaldisc": return "Disc"
        case "film": return "Film"
        case "gamecontroller": return "Controller"
        case "note.text": return "Note"
        case "star": return "Star"
        case "tag": return "Tag"
        case "briefcase": return "Work"
        case "house": return "Home"
        case "heart": return "Heart"
        case "camera": return "Camera"
        case "music.note.list": return "Music"
        case "graduationcap": return "Study"
        case "globe": return "Web"
        default: return "Icon"
        }
    }
}

// MARK: - Unified Top Toolbar & Concentric Metrics (Apple Notes / Liquid Glass HIG)

public enum CurioTopBarMetrics {
    /// Unified top bar height (`46pt`) across Sidebar, Collection List, and Document Detail columns
    /// so every top-level button and the Global Search pill align on one exact horizontal axis.
    public static let height: CGFloat = 46
    /// Unobstructed leading space (`78pt`) reserved for macOS red, yellow, and green traffic light buttons
    /// so `[Sidebar]` and `[Settings]` remain pinned at the exact same `(x, y)` coordinate whether the sidebar is open or closed.
    public static let trafficLightsClearanceWidth: CGFloat = 78
    /// Standard width of the full-height left sidebar column.
    public static let sidebarWidth: CGFloat = 248
}

public enum CurioConcentricMetrics {
    /// Sidebar row selection corner radius (`9pt` continuous).
    public static let sidebarRadius: CGFloat = 16
    /// Grouped content-layer card radius (`14pt` continuous, matching rounder Liquid Glass forms).
    public static let cardRadius: CGFloat = 14
    /// Compact list card radius (`13pt` continuous).
    public static let listCardRadius: CGFloat = 13

    /// Computes a concentric inner radius (`R_inner = max(minimum, R_outer - padding)`)
    /// so nested thumbnails and controls align optically with their parent container.
    public static func innerRadius(outer: CGFloat, padding: CGFloat, minimum: CGFloat = 6) -> CGFloat {
        max(minimum, outer - padding)
    }
}

// MARK: - Fluid Motion Springs (/apple-design)

public enum CurioMotion {
    /// Critically damped house spring (`damping = 1.0`, `response ≈ 0.30s`) — crisp settle, zero overshoot.
    public static let fluidSpring = Animation.spring(duration: 0.30, bounce: 0.0)
    /// Snappy micro-interaction spring for press & selection feedback.
    public static let microSpring = Animation.spring(duration: 0.18, bounce: 0.0)
    /// Subtle momentum spring reserved for drag & sheet transitions.
    public static let momentumSpring = Animation.spring(duration: 0.34, bounce: 0.12)

    public static func perform(reduceMotion: Bool, momentum: Bool = false, _ updates: () -> Void) {
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.14), updates)
        } else {
            withAnimation(momentum ? momentumSpring : fluidSpring, updates)
        }
    }
}

// MARK: - Content Layer vs. Functional Liquid Glass Layer (Apple HIG: Materials)

/// Content-layer grouped card surface modeled after Collections Database's clean rounded cards,
/// using semantic elevated surfaces (zero glass-on-glass blur stacking) and concentric curvature.
public struct CurioGroupedCardModifier: ViewModifier {
    public var cornerRadius: CGFloat
    public var isSelected: Bool
    public var accentColor: Color
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    public init(
        cornerRadius: CGFloat = CurioConcentricMetrics.cardRadius,
        isSelected: Bool = false,
        accentColor: Color = .accentColor
    ) {
        self.cornerRadius = cornerRadius
        self.isSelected = isSelected
        self.accentColor = accentColor
    }

    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let fillStyle: Color = {
            if isSelected {
                return colorScheme == .dark
                    ? Color(red: 0.205, green: 0.214, blue: 0.248)
                    : Color(red: 0.936, green: 0.944, blue: 0.962)
            }
            if colorScheme == .dark {
                return Color(red: 0.145, green: 0.150, blue: 0.176)
            } else {
                return Color.white
            }
        }()

        let borderOpacity: Double = {
            if isSelected { return colorScheme == .dark ? 0.16 : 0.11 }
            if contrast == .increased { return colorScheme == .dark ? 0.28 : 0.20 }
            return colorScheme == .dark ? 0.09 : 0.055
        }()

        content
            .background(shape.fill(fillStyle))
            .clipShape(shape)
            .overlay(
                shape.strokeBorder(
                    colorScheme == .dark ? Color.white.opacity(borderOpacity) : Color.black.opacity(borderOpacity),
                    lineWidth: 0.75
                )
            )
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.20 : 0.032),
                radius: 4,
                x: 0,
                y: 1.5
            )
    }
}

/// Edge-to-edge full-height translucent sidebar surface modeled after Apple Notes on macOS:
/// leaves the top-left window traffic lights completely unobstructed (no rounded border cutting across 🔴🟡🟢)
/// while separating navigation from content with a crisp 1pt trailing hairline.
public struct CurioSidebarSurfaceModifier: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.controlActiveState) private var controlActiveState

    public init() {}

    public func body(content: Content) -> some View {
        let isInactive = (controlActiveState == .inactive)
        let separatorColor = Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08)

        content
            .background {
                if reduceTransparency {
                    Rectangle()
                        .fill(
                            colorScheme == .dark
                                ? Color(red: 0.12, green: 0.125, blue: 0.148)
                                : Color(red: 0.955, green: 0.958, blue: 0.972)
                        )
                        .ignoresSafeArea()
                } else {
                    Rectangle()
                        .fill(.regularMaterial)
                        .opacity(isInactive ? 0.94 : 1.0)
                        .ignoresSafeArea()
                }
            }
            .overlay(alignment: .trailing) {
                Rectangle()
                    .fill(separatorColor)
                    .frame(width: 1)
                    .ignoresSafeArea()
            }
    }
}

/// Functional-layer Liquid Glass surface for floating bars, pills, and toasts.
private struct CurioStaticSnapshotModeKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

public extension EnvironmentValues {
    var curioStaticSnapshotMode: Bool {
        get { self[CurioStaticSnapshotModeKey.self] }
        set { self[CurioStaticSnapshotModeKey.self] = newValue }
    }
}

private struct CurioLiquidGlassCapsuleModifier: ViewModifier {
    var tintColor: Color?
    var interactive: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.curioStaticSnapshotMode) private var staticSnapshotMode
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if reduceTransparency || staticSnapshotMode {
            content
                .background(
                    Capsule()
                        .fill(
                            colorScheme == .dark
                                ? Color.white.opacity(0.085)
                                : Color.white.opacity(0.84)
                        )
                )
                .overlay(
                    Capsule()
                        .strokeBorder(
                            colorScheme == .dark
                                ? Color.white.opacity(0.14)
                                : Color.black.opacity(0.075),
                            lineWidth: 0.75
                        )
                )
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.18 : 0.035),
                    radius: 3,
                    x: 0,
                    y: 1
                )
        } else if #available(macOS 26.0, *) {
            let base = Glass.regular
            let tinted = tintColor.map { base.tint($0.opacity(0.08)) } ?? base
            content.glassEffect(interactive ? tinted.interactive(true) : tinted, in: Capsule())
        } else {
            content
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.75))
        }
    }
}

private struct CurioSnapshotGlassButtonStyle: ButtonStyle {
    var prominent: Bool
    var isCircle: Bool
    @Environment(\.colorScheme) private var colorScheme

    func makeBody(configuration: Configuration) -> some View {
        let fill: AnyShapeStyle = {
            if prominent {
                return AnyShapeStyle(Color.accentColor)
            }
            return AnyShapeStyle(
                colorScheme == .dark
                    ? Color.white.opacity(configuration.isPressed ? 0.14 : 0.09)
                    : Color.white.opacity(configuration.isPressed ? 0.94 : 0.82)
            )
        }()
        let fg: Color = prominent ? .white : .primary.opacity(0.82)
        let borderColor: Color = prominent
            ? Color.white.opacity(0.22)
            : (colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.08))

        Group {
            if isCircle {
                configuration.label
                    .foregroundStyle(fg)
                    .padding(4)
                    .background(Circle().fill(fill))
                    .overlay(Circle().strokeBorder(borderColor, lineWidth: 0.75))
            } else {
                configuration.label
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(fg)
                    .padding(.horizontal, prominent ? 11 : 7)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(fill))
                    .overlay(Capsule().strokeBorder(borderColor, lineWidth: 0.75))
            }
        }
        .shadow(
            color: Color.black.opacity(prominent ? 0.14 : (colorScheme == .dark ? 0.18 : 0.04)),
            radius: prominent ? 4 : 2.5,
            x: 0,
            y: 1
        )
    }
}

private struct CurioGlassButtonModifier: ViewModifier {
    var prominent: Bool
    var shape: ButtonBorderShape
    var isCircle: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.curioStaticSnapshotMode) private var staticSnapshotMode

    func body(content: Content) -> some View {
        if reduceTransparency || staticSnapshotMode {
            content
                .buttonStyle(CurioSnapshotGlassButtonStyle(prominent: prominent, isCircle: isCircle))
                .focusEffectDisabled()
        } else if #available(macOS 26.0, *) {
            if prominent {
                content
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(shape)
                    .focusEffectDisabled()
            } else {
                content
                    .buttonStyle(.glass)
                    .buttonBorderShape(shape)
                    .focusEffectDisabled()
            }
        } else {
            if prominent {
                content
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(shape)
                    .focusEffectDisabled()
            } else {
                content
                    .buttonStyle(.bordered)
                    .buttonBorderShape(shape)
                    .focusEffectDisabled()
            }
        }
    }
}

public struct LiquidGlassSurfaceModifier: ViewModifier {
    public var cornerRadius: CGFloat
    public var tintColor: Color?
    public var interactive: Bool
    public var clipInnerContent: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.curioStaticSnapshotMode) private var staticSnapshotMode
    @Environment(\.colorScheme) private var colorScheme

    public init(
        cornerRadius: CGFloat = 14,
        tintColor: Color? = nil,
        interactive: Bool = false,
        clipInnerContent: Bool = true
    ) {
        self.cornerRadius = cornerRadius
        self.tintColor = tintColor
        self.interactive = interactive
        self.clipInnerContent = clipInnerContent
    }

    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let base = Group {
            if clipInnerContent {
                content.clipShape(shape)
            } else {
                content
            }
        }

        if reduceTransparency || staticSnapshotMode {
            base
                .background(
                    shape.fill(
                        colorScheme == .dark
                            ? Color(red: 0.145, green: 0.152, blue: 0.180).opacity(0.96)
                            : Color.white.opacity(0.92)
                    )
                )
                .overlay(
                    shape.strokeBorder(
                        colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.08),
                        lineWidth: 0.75
                    )
                )
        } else if #available(macOS 26.0, *) {
            base.glassEffect(configuredGlass, in: shape)
        } else {
            base
                .background(.ultraThinMaterial, in: shape)
                .overlay(
                    shape.strokeBorder(
                        Color.white.opacity(colorScheme == .dark ? 0.16 : 0.65),
                        lineWidth: 0.75
                    )
                )
        }
    }

    @available(macOS 26.0, *)
    private var configuredGlass: Glass {
        var g = Glass.regular
        if let tintColor {
            g = g.tint(tintColor.opacity(0.08))
        }
        if interactive {
            g = g.interactive(true)
        }
        return g
    }
}

public extension View {
    /// Content-layer grouped card matching Collections Database's clean form & detail cards.
    func curioGroupedCard(
        cornerRadius: CGFloat = CurioConcentricMetrics.cardRadius,
        isSelected: Bool = false,
        accentColor: Color = .accentColor
    ) -> some View {
        modifier(
            CurioGroupedCardModifier(
                cornerRadius: cornerRadius,
                isSelected: isSelected,
                accentColor: accentColor
            )
        )
    }

    /// Full-height translucent sidebar surface with clean traffic-light clearance (Apple Notes pattern).
    func curioFloatingSidebar() -> some View {
        modifier(CurioSidebarSurfaceModifier())
    }

    /// Native macOS 26/27 Liquid Glass surface for floating bars, pills, and banners.
    func curioLiquidGlass(
        cornerRadius: CGFloat = 14,
        tint: Color? = nil,
        interactive: Bool = false,
        clipInnerContent: Bool = true
    ) -> some View {
        modifier(
            LiquidGlassSurfaceModifier(
                cornerRadius: cornerRadius,
                tintColor: tint,
                interactive: interactive,
                clipInnerContent: clipInnerContent
            )
        )
    }

    func curioLiquidGlassCapsule(tint: Color? = nil, interactive: Bool = true) -> some View {
        modifier(CurioLiquidGlassCapsuleModifier(tintColor: tint, interactive: interactive))
    }

    /// Applies `.buttonStyle(.glass)` (monochromatic functional control) or `.buttonStyle(.glassProminent)`
    /// with a rounded Apple `.capsule` (or `.circle`) border shape and `.focusEffectDisabled()`.
    func curioGlassButton(prominent: Bool = false, shape: ButtonBorderShape = .capsule) -> some View {
        modifier(
            CurioGlassButtonModifier(
                prominent: prominent,
                shape: shape,
                isCircle: shape == .circle
            )
        )
    }

    /// Applies a crisp, tactile Apple rounded-pill (`Capsule`) button style engineered to look refined
    /// inside cards, toolbars, and modal sheets in both Light and Dark appearances.
    func curioPillButton(prominent: Bool = false, compact: Bool = false) -> some View {
        self
            .buttonStyle(CurioPillButtonStyle(prominent: prominent, compact: compact))
            .focusEffectDisabled()
    }

    /// Soft scroll edge effect so content smoothly feathers as it scrolls beneath floating Liquid Glass headers.
    @ViewBuilder
    func curioScrollEdgeSoftTop() -> some View {
        if #available(macOS 26.0, *) {
            self.scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            self
        }
    }

    /// Apple progressive scroll-edge blur + soft feather + always-on elastic rubber-band & boundary bounce.
    /// Automatically blurs and gently dissolves any edge (`top`, `bottom`, `leading`, `trailing`) where scrolled content is hidden,
    /// enables native rubber-banding even on short pages, and adds a subtle spring boundary bump + Force Touch alignment feedback at the bottom/top.
    func curioFluidScroll(
        axes: Axis.Set = .vertical,
        edges: Edge.Set? = nil,
        edgeBlurLength: CGFloat = 24
    ) -> some View {
        let resolvedEdges: Edge.Set = edges ?? {
            var set: Edge.Set = []
            if axes.contains(.vertical) { set.formUnion([.top, .bottom]) }
            if axes.contains(.horizontal) { set.formUnion([.leading, .trailing]) }
            return set
        }()
        return modifier(
            CurioFluidScrollModifier(
                axes: axes,
                edges: resolvedEdges,
                edgeBlurLength: edgeBlurLength,
                hasFloatingTop: false,
                floatingTop: { EmptyView() }
            )
        )
    }

    /// Attaches a floating top header bar via `safeAreaInset(edge: .top)` with Apple's progressive within-window pocket blur
    /// as content glides underneath it, plus progressive bottom/side edge blur and elastic boundary bounce.
    func curioFluidScroll<Header: View>(
        axes: Axis.Set = .vertical,
        edges: Edge.Set = [.top, .bottom],
        edgeBlurLength: CGFloat = 24,
        @ViewBuilder floatingTop: @escaping () -> Header
    ) -> some View {
        modifier(
            CurioFluidScrollModifier(
                axes: axes,
                edges: edges,
                edgeBlurLength: edgeBlurLength,
                hasFloatingTop: true,
                floatingTop: floatingTop
            )
        )
    }

    /// Extends hero/cover artwork subtly into adjacent chrome where appropriate.
    @ViewBuilder
    func curioBackgroundExtensionEffect() -> some View {
        if #available(macOS 26.0, *) {
            self.backgroundExtensionEffect()
        } else {
            self
        }
    }

    /// Clips nested media or surfaces using `ConcentricRectangle` when available, or a concentric continuous radius.
    @ViewBuilder
    func curioConcentricClip(outerRadius: CGFloat, padding: CGFloat, minimum: CGFloat = 6) -> some View {
        let fallback = CurioConcentricMetrics.innerRadius(outer: outerRadius, padding: padding, minimum: minimum)
        if #available(macOS 26.0, *) {
            self.clipShape(ConcentricRectangle(corners: .concentric(minimum: .fixed(minimum)), isUniform: true))
        } else {
            self.clipShape(RoundedRectangle(cornerRadius: fallback, style: .continuous))
        }
    }
}

/// Groups logically related Liquid Glass controls so their specular highlights & shapes morph fluidly on macOS 26/27.
public struct CurioGlassCluster<Content: View>: View {
    private let spacing: CGFloat
    private let content: () -> Content
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.curioStaticSnapshotMode) private var staticSnapshotMode

    public init(spacing: CGFloat = 6, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    public var body: some View {
        if reduceTransparency || staticSnapshotMode {
            HStack(spacing: spacing) {
                content()
            }
        } else if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                HStack(spacing: spacing) {
                    content()
                }
            }
        } else {
            HStack(spacing: spacing) {
                content()
            }
        }
    }
}

// MARK: - Click-to-Focus Native Search Field (Prevents Unsolicited Blinking Caret on macOS)

public enum CurioFocusHelper {
    @MainActor
    public static func resignActiveTextInput() {
        NSApp.keyWindow?.makeFirstResponder(nil)
    }
}

public final class PassiveSearchNSTextField: NSTextField {
    public var allowProgrammaticFocus: Bool = false

    public override var acceptsFirstResponder: Bool {
        allowProgrammaticFocus
    }

    public override func mouseDown(with event: NSEvent) {
        allowProgrammaticFocus = true
        window?.makeFirstResponder(self)
        super.mouseDown(with: event)
    }

    public override func textDidEndEditing(_ notification: Notification) {
        allowProgrammaticFocus = false
        super.textDidEndEditing(notification)
    }

    public override func cancelOperation(_ sender: Any?) {
        if !stringValue.isEmpty {
            stringValue = ""
            if let delegate = delegate as? ClickToFocusSearchField.Coordinator {
                delegate.clearFromEscape()
            }
        }
        allowProgrammaticFocus = false
        window?.makeFirstResponder(nil)
    }
}

/// Clean macOS search input that NEVER steals initial `firstResponder` on window launch, page switch, or sheet close.
/// The cursor blinks ONLY after the user explicitly clicks inside the search bar (or presses `⌘F`).
public struct ClickToFocusSearchField: NSViewRepresentable {
    public var placeholder: String
    @Binding public var text: String
    public var focusTrigger: Int = 0

    public init(placeholder: String, text: Binding<String>, focusTrigger: Int = 0) {
        self.placeholder = placeholder
        self._text = text
        self.focusTrigger = focusTrigger
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    private static let subtlePlaceholderColor = NSColor(name: nil) { appearance in
        if appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua {
            return NSColor.white.withAlphaComponent(0.38)
        }
        return NSColor.black.withAlphaComponent(0.36)
    }

    private static func makeSubtlePlaceholder(_ text: String) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        return NSAttributedString(
            string: text,
            attributes: [
                .foregroundColor: subtlePlaceholderColor,
                .font: NSFont.systemFont(ofSize: 13.5, weight: .regular),
                .paragraphStyle: paragraph
            ]
        )
    }

    public func makeNSView(context: Context) -> PassiveSearchNSTextField {
        let tf = PassiveSearchNSTextField()
        tf.delegate = context.coordinator
        tf.isBordered = false
        tf.drawsBackground = false
        tf.focusRingType = .none
        tf.font = .systemFont(ofSize: 13.5, weight: .regular)
        tf.textColor = .labelColor
        tf.lineBreakMode = .byTruncatingTail
        tf.cell?.usesSingleLineMode = true
        tf.cell?.isScrollable = true
        tf.placeholderAttributedString = Self.makeSubtlePlaceholder(placeholder)
        context.coordinator.lastPlaceholder = placeholder
        tf.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return tf
    }

    public func updateNSView(_ nsView: PassiveSearchNSTextField, context: Context) {
        context.coordinator.text = $text
        if context.coordinator.lastPlaceholder != placeholder {
            context.coordinator.lastPlaceholder = placeholder
            nsView.placeholderAttributedString = Self.makeSubtlePlaceholder(placeholder)
        }
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
        if context.coordinator.lastFocusTrigger != focusTrigger {
            context.coordinator.lastFocusTrigger = focusTrigger
            if focusTrigger > 0 {
                nsView.allowProgrammaticFocus = true
                nsView.window?.makeFirstResponder(nsView)
            }
        }
    }

    public final class Coordinator: NSObject, NSTextFieldDelegate {
        var text: Binding<String>
        var lastFocusTrigger: Int = 0
        var lastPlaceholder: String = ""

        init(text: Binding<String>) {
            self.text = text
        }

        func clearFromEscape() {
            text.wrappedValue = ""
        }

        public func controlTextDidChange(_ obj: Notification) {
            guard let tf = obj.object as? NSTextField else { return }
            if text.wrappedValue != tf.stringValue {
                text.wrappedValue = tf.stringValue
            }
        }

        public func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                if let passive = control as? PassiveSearchNSTextField {
                    passive.allowProgrammaticFocus = false
                }
                control.window?.makeFirstResponder(nil)
                return true
            }
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                if let passive = control as? PassiveSearchNSTextField {
                    passive.cancelOperation(nil)
                    return true
                }
            }
            return false
        }
    }
}

// MARK: - Apple Pill Button Style & Label

/// Uniform Apple System Settings pill button style (matching macOS Settings `Details…`, `Connect`, `Open Tutorial…` controls):
/// borderless soft neutral capsule fill, clean 13pt regular label, zero icon/shortcut clutter, and tactile press feedback.
public struct CurioPillButtonStyle: ButtonStyle {
    public var prominent: Bool
    public var compact: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    public init(prominent: Bool = false, compact: Bool = false) {
        self.prominent = prominent
        self.compact = compact
    }

    public func makeBody(configuration: Configuration) -> some View {
        let isDark = colorScheme == .dark
        let hPad: CGFloat = compact ? 11 : 14
        let vPad: CGFloat = compact ? 4.5 : 5.5

        configuration.label
            .font(.system(size: compact ? 12 : 13, weight: prominent ? .medium : .regular))
            .foregroundStyle(prominent ? Color.white : Color.primary)
            .frame(minWidth: compact ? nil : 58)
            .padding(.horizontal, hPad)
            .padding(.vertical, vPad)
            .background {
                if prominent {
                    Capsule(style: .continuous)
                        .fill(Color.accentColor)
                        .brightness(configuration.isPressed ? -0.06 : (isHovered ? 0.03 : 0))
                } else {
                    Capsule(style: .continuous)
                        .fill(surfaceFill(isDark: isDark, isPressed: configuration.isPressed))
                }
            }
            .contentShape(Capsule(style: .continuous))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1.0)
            .opacity(isEnabled ? 1.0 : 0.42)
            .animation(
                reduceMotion ? .linear(duration: 0.08) : CurioMotion.microSpring,
                value: configuration.isPressed
            )
            .animation(.easeOut(duration: 0.1), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }

    private func surfaceFill(isDark: Bool, isPressed: Bool) -> Color {
        if isDark {
            if isPressed { return Color.white.opacity(0.19) }
            return Color.white.opacity(isHovered ? 0.15 : 0.115)
        } else {
            if isPressed { return Color.black.opacity(0.115) }
            return Color.black.opacity(isHovered ? 0.085 : 0.062)
        }
    }
}

/// Clean Apple pill button label (short title text; avoids icon/shortcut clutter inside action pills).
public struct CurioPillLabel: View {
    public let title: String
    public var fullWidth: Bool

    public init(
        _ title: String,
        systemImage: String? = nil,
        shortcut: String? = nil,
        fullWidth: Bool = false
    ) {
        self.title = title
        self.fullWidth = fullWidth
    }

    public var body: some View {
        Text(title)
            .lineLimit(1)
            .fixedSize(horizontal: !fullWidth, vertical: true)
            .frame(maxWidth: fullWidth ? .infinity : nil)
    }
}

/// Official Apple HIG `ShortcutsLink`-style capsule button for macOS (`ShortcutsLink` in `_AppIntents_SwiftUI` is iOS-only).
/// Renders the genuine macOS Shortcuts app icon alongside `"Open Shortcuts"` in Apple's high-contrast capsule pill.
public struct AppleShortcutsLinkButton: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    public init() {}

    public var body: some View {
        Button {
            let appURL = URL(fileURLWithPath: "/System/Applications/Shortcuts.app")
            if FileManager.default.fileExists(atPath: appURL.path) {
                NSWorkspace.shared.openApplication(at: appURL, configuration: NSWorkspace.OpenConfiguration())
            } else if let schemeURL = URL(string: "shortcuts://") {
                NSWorkspace.shared.open(schemeURL)
            }
        } label: {
            HStack(spacing: 8) {
                shortcutsAppGlyph
                Text("Open Shortcuts")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background {
                Capsule(style: .continuous)
                    .fill(colorScheme == .dark ? Color.white : Color(red: 0.11, green: 0.11, blue: 0.125))
                    .brightness(isHovered ? (colorScheme == .dark ? -0.04 : 0.06) : 0)
                    .overlay {
                        Capsule(style: .continuous)
                            .strokeBorder(
                                colorScheme == .dark ? Color.black.opacity(0.12) : Color.white.opacity(0.16),
                                lineWidth: 0.75
                            )
                    }
                    .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.28 : 0.14), radius: 5, x: 0, y: 2)
            }
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(FluidInteractiveCardStyle())
        .focusEffectDisabled()
        .onHover { hovering in
            isHovered = hovering
        }
        .help("Open the Apple Shortcuts app")
        .accessibilityLabel("Open Shortcuts")
    }

    @ViewBuilder
    private var shortcutsAppGlyph: some View {
        let appPath = "/System/Applications/Shortcuts.app"
        if FileManager.default.fileExists(atPath: appPath) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: appPath))
                .resizable()
                .interpolation(.high)
                .frame(width: 21, height: 21)
        } else {
            Image(systemName: "square.stack.3d.up.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color(hex: "#FF5E7E"), Color(hex: "#5856D6")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        }
    }
}

// MARK: - Liquid Glass "i" Info Buttons & Popovers

/// Circular Liquid Glass `"i"` button for top-right page headers that opens a structured overview & how-to popover.
public struct CurioHeaderInfoButton: View {
    public let title: String
    public let summary: String
    public var steps: [(heading: String, detail: String)]
    public var example: String?
    @State private var isShowingPopover: Bool = false

    public init(
        title: String,
        summary: String,
        steps: [(heading: String, detail: String)] = [],
        example: String? = nil
    ) {
        self.title = title
        self.summary = summary
        self.steps = steps
        self.example = example
    }

    public var body: some View {
        Button {
            isShowingPopover.toggle()
        } label: {
            Image(systemName: "info")
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 22, height: 22)
        }
        .curioGlassButton(shape: .circle)
        .help("About \(title)")
        .accessibilityLabel("About \(title)")
        .popover(isPresented: $isShowingPopover, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 7) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.primary)
                }

                Text(summary)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if !steps.isEmpty {
                    Divider()

                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(steps.enumerated()), id: \.offset) { idx, item in
                            HStack(alignment: .top, spacing: 8) {
                                Text("\(idx + 1)")
                                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(Color.accentColor)
                                    .frame(width: 18, height: 18)
                                    .background(
                                        Circle()
                                            .fill(Color.accentColor.opacity(0.12))
                                    )
                                VStack(alignment: .leading, spacing: 1.5) {
                                    Text(item.heading)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(.primary)
                                    Text(item.detail)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }

                if let example, !example.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(example)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.primary)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(0.055))
                        )
                        .textSelection(.enabled)
                }
            }
            .padding(16)
            .frame(width: 360, alignment: .leading)
        }
    }
}

/// Compact `"i"` info button with both native macOS hover tooltip and click-to-open explanation & usage popover.
public struct CurioInfoTooltipButton: View {
    public let title: String
    public let message: String
    public var steps: [String]
    public var example: String?
    @State private var isShowingPopover: Bool = false
    @State private var isHovered: Bool = false

    public init(title: String, message: String, steps: [String] = [], example: String? = nil) {
        self.title = title
        self.message = message
        self.steps = steps
        self.example = example
    }

    public var body: some View {
        Button {
            isShowingPopover.toggle()
        } label: {
            Image(systemName: isHovered || isShowingPopover ? "info.circle.fill" : "info.circle")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isHovered || isShowingPopover ? Color.accentColor : Color.secondary.opacity(0.8))
                .padding(2)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .onHover { hovering in
            isHovered = hovering
        }
        .help("\(title) — \(message)")
        .accessibilityLabel("Info: \(title)")
        .popover(isPresented: $isShowingPopover, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 13.5))
                        .foregroundStyle(Color.accentColor)
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                }

                Text(message)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if !steps.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(steps.enumerated()), id: \.offset) { idx, step in
                            HStack(alignment: .top, spacing: 6) {
                                Text("\(idx + 1).")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(Color.accentColor)
                                Text(step)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(.top, 2)
                }

                if let example, !example.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(example)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.primary)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(0.055))
                        )
                        .textSelection(.enabled)
                }
            }
            .padding(14)
            .frame(width: 330, alignment: .leading)
        }
    }
}

/// Standardized Title-Style Capitalization section header ("Adopting Liquid Glass", p. 6), with optional inline `"i"` tooltip.
public struct CurioSectionHeader: View {
    public let title: String
    public var subtitle: String?
    public var helpTitle: String?
    public var helpMessage: String?
    public var helpSteps: [String]
    public var helpExample: String?
    public var horizontalInset: CGFloat

    public init(
        _ title: String,
        subtitle: String? = nil,
        helpTitle: String? = nil,
        helpMessage: String? = nil,
        helpSteps: [String] = [],
        helpExample: String? = nil,
        horizontalInset: CGFloat = CurioFormMetrics.rowLeadingPadding
    ) {
        self.title = title
        self.subtitle = subtitle
        self.helpTitle = helpTitle
        self.helpMessage = helpMessage
        self.helpSteps = helpSteps
        self.helpExample = helpExample
        self.horizontalInset = horizontalInset
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                if let helpMessage {
                    CurioInfoTooltipButton(
                        title: helpTitle ?? title,
                        message: helpMessage,
                        steps: helpSteps,
                        example: helpExample
                    )
                }
            }
            if let subtitle, !subtitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(subtitle)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 4)
        .padding(.horizontal, 4)
    }
}

// MARK: - Unified Form Card & Row Layout System (Consistent Left Labels + Right Controls/Toggles/Checkmarks)

public enum CurioFormMetrics {
    /// Consistent horizontal outer padding across all modal sheets and form editors.
    public static let sheetHorizontalPadding: CGFloat = 18
    /// Vertical spacing between grouped form cards.
    public static let cardSpacing: CGFloat = 14
    /// Consistent corner radius across all form cards, input boxes, toggle cards, and option cards.
    public static let cardCornerRadius: CGFloat = 12
    /// Consistent left inset where all row titles and text inputs start.
    public static let rowLeadingPadding: CGFloat = 14
    /// Consistent right inset for checkmarks, captions, and custom trailing controls.
    public static let rowTrailingPadding: CGFloat = 14
    /// Trailing inset for AppKit-backed switches & menu pickers (compensates for macOS 2pt bezel inset so visible right edges align with checkmarks).
    public static let switchTrailingPadding: CGFloat = 12
    /// Vertical padding inside standard single-line form rows.
    public static let rowVerticalPadding: CGFloat = 9
    /// Uniform minimum height across text inputs, toggle rows, checkmark rows, and picker rows.
    public static let rowMinHeight: CGFloat = 42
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
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(iconColor ?? Color.accentColor)
                    .frame(width: 20)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .regular))
                        .foregroundStyle(.primary)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            isOn.toggle()
                        }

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
                        .font(.system(size: 11.5))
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
    public let isSelected: Bool
    public let action: () -> Void

    public init(
        _ title: String,
        subtitle: String? = nil,
        iconName: String? = nil,
        iconColor: Color = .accentColor,
        isSelected: Bool,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.iconName = iconName
        self.iconColor = iconColor
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 12) {
                if let iconName {
                    Image(systemName: iconName)
                        .font(.system(size: 15, weight: .regular))
                        .foregroundStyle(iconColor)
                        .frame(width: 22)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13.5, weight: subtitle != nil ? .medium : .regular))
                        .foregroundStyle(.primary)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: 12)

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight, alignment: .leading)
            .padding(.leading, CurioFormMetrics.rowLeadingPadding)
            .padding(.trailing, CurioFormMetrics.rowTrailingPadding)
            .padding(.vertical, CurioFormMetrics.rowVerticalPadding)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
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

    public var body: some View {
        HStack(alignment: .center, spacing: 12) {
            HStack(spacing: 5) {
                Text(title)
                    .font(.system(size: secondaryLabelStyle ? 13 : 13.5, weight: .regular))
                    .foregroundStyle(secondaryLabelStyle ? .secondary : .primary)
                if let helpMessage {
                    CurioInfoTooltipButton(
                        title: helpTitle ?? title,
                        message: helpMessage,
                        steps: helpSteps,
                        example: helpExample
                    )
                }
            }

            Spacer(minLength: 12)

            trailing
        }
        .frame(maxWidth: .infinity, minHeight: CurioFormMetrics.rowMinHeight, alignment: .leading)
        .padding(.leading, CurioFormMetrics.rowLeadingPadding)
        .padding(.trailing, trailingInset)
        .padding(.vertical, CurioFormMetrics.rowVerticalPadding)
    }
}

/// Standardized single-line text input row for form cards (supports optional right-aligned field caption like `Netflix       Service`).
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
            .font(.system(size: 13.5, design: monospaced ? .monospaced : .default))
            .onSubmit {
                onSubmitAction?()
            }

            if let trailingCaption, !trailingCaption.isEmpty {
                Text(trailingCaption)
                    .font(.system(size: 12.5))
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

/// Subtle badge icon used in the Settings modal (`Lists`, `Password`, `Import`, `Export`, `Storage usage`, etc.).
public struct CurioSettingsBadgeIcon: View {
    public let systemName: String
    public let colorHex: String

    public init(systemName: String, colorHex: String) {
        self.systemName = systemName
        self.colorHex = colorHex
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color(hex: colorHex).gradient)
                .frame(width: 28, height: 28)
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
        }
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

/// Hardware-composited AppKit `NSVisualEffectView` (`blendingMode = .withinWindow`) paired with a smooth gradient `maskImage`
/// so content scrolling beneath top headers, bottom edges, or horizontal edges progressively blurs without bleeding desktop wallpaper.
public struct CurioWithinWindowEdgeBlur: NSViewRepresentable {
    public let style: CurioScrollEdgeMaskStyle
    public var material: NSVisualEffectView.Material = .headerView

    public init(style: CurioScrollEdgeMaskStyle, material: NSVisualEffectView.Material = .headerView) {
        self.style = style
        self.material = material
    }

    @MainActor
    private static var cachedMasks: [CurioScrollEdgeMaskStyle: NSImage] = [:]

    @MainActor
    private static func maskImage(for style: CurioScrollEdgeMaskStyle) -> NSImage {
        if let existing = cachedMasks[style] {
            return existing
        }
        let isHorizontal = (style == .leading || style == .trailing)
        let width = isHorizontal ? 64 : 4
        let height = isHorizontal ? 4 : 64
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return NSImage(size: NSSize(width: width, height: height))
        }

        let colors: [CGColor]
        let locations: [CGFloat]
        if style == .headerPocket {
            colors = [
                CGColor(red: 0, green: 0, blue: 0, alpha: 0.98),
                CGColor(red: 0, green: 0, blue: 0, alpha: 0.92),
                CGColor(red: 0, green: 0, blue: 0, alpha: 0.58),
                CGColor(red: 0, green: 0, blue: 0, alpha: 0.18),
                CGColor(red: 0, green: 0, blue: 0, alpha: 0.0)
            ]
            locations = [0.0, 0.66, 0.80, 0.92, 1.0]
        } else {
            colors = [
                CGColor(red: 0, green: 0, blue: 0, alpha: 1.0),
                CGColor(red: 0, green: 0, blue: 0, alpha: 0.68),
                CGColor(red: 0, green: 0, blue: 0, alpha: 0.24),
                CGColor(red: 0, green: 0, blue: 0, alpha: 0.0)
            ]
            locations = [0.0, 0.36, 0.72, 1.0]
        }

        if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: locations) {
            let start: CGPoint
            let end: CGPoint
            switch style {
            case .top, .headerPocket:
                start = CGPoint(x: 0, y: CGFloat(height))
                end = CGPoint(x: 0, y: 0)
            case .bottom:
                start = CGPoint(x: 0, y: 0)
                end = CGPoint(x: 0, y: CGFloat(height))
            case .leading:
                start = CGPoint(x: 0, y: 0)
                end = CGPoint(x: CGFloat(width), y: 0)
            case .trailing:
                start = CGPoint(x: CGFloat(width), y: 0)
                end = CGPoint(x: 0, y: 0)
            }
            ctx.drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }

        let image: NSImage
        if let cgImage = ctx.makeImage() {
            image = NSImage(cgImage: cgImage, size: NSSize(width: width, height: height))
        } else {
            image = NSImage(size: NSSize(width: width, height: height))
        }
        image.capInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
        image.resizingMode = .stretch
        cachedMasks[style] = image
        return image
    }

    public func makeNSView(context: Context) -> PassthroughVisualEffectView {
        let view = PassthroughVisualEffectView()
        view.blendingMode = .withinWindow
        view.material = material
        view.state = .active
        view.maskImage = Self.maskImage(for: style)
        return view
    }

    public func updateNSView(_ nsView: PassthroughVisualEffectView, context: Context) {
        if nsView.material != material {
            nsView.material = material
        }
        nsView.maskImage = Self.maskImage(for: style)
    }
}

/// Ensures the backing AppKit `NSScrollView` enables elastic rubber-banding even when content is shorter than the viewport
/// (such as Settings root menu or compact forms), matching iOS & macOS System Settings feel.
private struct CurioElasticScrollBridge: NSViewRepresentable {
    let axes: Axis.Set

    final class ProbeView: NSView {
        var axes: Axis.Set = .vertical

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            applyElasticity()
        }

        override func layout() {
            super.layout()
            applyElasticity()
        }

        func applyElasticity() {
            guard let root = superview else { return }
            configureScrollViews(in: root, depth: 0)
        }

        private func configureScrollViews(in view: NSView, depth: Int) {
            guard depth <= 3 else { return }
            if let sv = view as? NSScrollView {
                let wantV: NSScrollView.Elasticity = axes.contains(.vertical) ? .allowed : .automatic
                let wantH: NSScrollView.Elasticity = axes.contains(.horizontal) ? .allowed : .automatic
                if sv.verticalScrollElasticity != wantV { sv.verticalScrollElasticity = wantV }
                if sv.horizontalScrollElasticity != wantH { sv.horizontalScrollElasticity = wantH }
                return
            }
            for sub in view.subviews {
                configureScrollViews(in: sub, depth: depth + 1)
            }
        }
    }

    func makeNSView(context: Context) -> ProbeView {
        let v = ProbeView(frame: .zero)
        v.axes = axes
        return v
    }

    func updateNSView(_ nsView: ProbeView, context: Context) {
        nsView.axes = axes
        nsView.applyElasticity()
    }
}

private struct CurioScrollGeometrySnapshot: Equatable, Sendable {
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
        (value * 2.0).rounded() / 2.0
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
        min(1, max(0, rawTopScrolled / 18.0))
    }

    var bottomProgress: CGFloat {
        min(1, max(0, rawBottomRemaining / 18.0))
    }

    var leadingProgress: CGFloat {
        min(1, max(0, rawLeadingScrolled / 16.0))
    }

    var trailingProgress: CGFloat {
        min(1, max(0, rawTrailingRemaining / 16.0))
    }
}

public struct CurioFluidScrollModifier<FloatingTop: View>: ViewModifier {
    public let axes: Axis.Set
    public let edges: Edge.Set
    public let edgeBlurLength: CGFloat
    public let hasFloatingTop: Bool
    private let floatingTop: () -> FloatingTop

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    @State private var snapshot = CurioScrollGeometrySnapshot()
    @State private var boundaryBumpY: CGFloat = 0
    @State private var boundaryBumpX: CGFloat = 0
    @State private var lastBoundaryHapticTime: TimeInterval = 0

    public init(
        axes: Axis.Set,
        edges: Edge.Set,
        edgeBlurLength: CGFloat,
        hasFloatingTop: Bool,
        @ViewBuilder floatingTop: @escaping () -> FloatingTop
    ) {
        self.axes = axes
        self.edges = edges
        self.edgeBlurLength = edgeBlurLength
        self.hasFloatingTop = hasFloatingTop
        self.floatingTop = floatingTop
    }

    private var activeTopProgress: CGFloat {
        edges.contains(.top) ? snapshot.topProgress : 0
    }

    private var activeBottomProgress: CGFloat {
        edges.contains(.bottom) ? snapshot.bottomProgress : 0
    }

    private var activeLeadingProgress: CGFloat {
        edges.contains(.leading) ? snapshot.leadingProgress : 0
    }

    private var activeTrailingProgress: CGFloat {
        edges.contains(.trailing) ? snapshot.trailingProgress : 0
    }

    public func body(content: Content) -> some View {
        let baseScroll = applyPlatformScrollEffects(to: content)
            .scrollBounceBehavior(.always, axes: axes)
            .background(CurioElasticScrollBridge(axes: axes))
            .onScrollGeometryChange(for: CurioScrollGeometrySnapshot.self) { geo in
                CurioScrollGeometrySnapshot(from: geo)
            } action: { oldVal, newVal in
                snapshot = newVal
                handleBoundaryArrival(from: oldVal, to: newVal)
            }

        let insetScroll = Group {
            if hasFloatingTop {
                baseScroll.safeAreaInset(edge: .top, spacing: 0) {
                    floatingTopContainer
                }
            } else {
                baseScroll
            }
        }

        insetScroll
            .offset(x: boundaryBumpX, y: boundaryBumpY)
            .mask {
                edgeFeatherMask
            }
            .overlay(alignment: .top) {
                if !hasFloatingTop && activeTopProgress > 0.01 && !reduceTransparency {
                    CurioWithinWindowEdgeBlur(style: .top)
                        .frame(height: edgeBlurLength)
                        .opacity(Double(activeTopProgress) * 0.90)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottom) {
                if activeBottomProgress > 0.01 && !reduceTransparency {
                    CurioWithinWindowEdgeBlur(style: .bottom)
                        .frame(height: edgeBlurLength + 2)
                        .opacity(Double(activeBottomProgress) * 0.90)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .leading) {
                if activeLeadingProgress > 0.01 && !reduceTransparency {
                    CurioWithinWindowEdgeBlur(style: .leading)
                        .frame(width: max(16, edgeBlurLength - 4))
                        .opacity(Double(activeLeadingProgress) * 0.88)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .trailing) {
                if activeTrailingProgress > 0.01 && !reduceTransparency {
                    CurioWithinWindowEdgeBlur(style: .trailing)
                        .frame(width: max(16, edgeBlurLength - 4))
                        .opacity(Double(activeTrailingProgress) * 0.88)
                        .allowsHitTesting(false)
                }
            }
    }

    @ViewBuilder
    private func applyPlatformScrollEffects<V: View>(to view: V) -> some View {
        if #available(macOS 26.0, *) {
            view.scrollEdgeEffectStyle(.soft, for: edges)
        } else {
            view
        }
    }

    private var floatingTopContainer: some View {
        floatingTop()
            .background(alignment: .top) {
                if activeTopProgress > 0.01 {
                    if reduceTransparency {
                        VStack(spacing: 0) {
                            Rectangle()
                                .fill(colorScheme == .dark ? Color(red: 0.12, green: 0.125, blue: 0.148) : Color(red: 0.95, green: 0.953, blue: 0.968))
                            Rectangle()
                                .fill(Color.primary.opacity(0.10))
                                .frame(height: 0.75)
                        }
                        .opacity(Double(activeTopProgress))
                        .allowsHitTesting(false)
                    } else {
                        CurioWithinWindowEdgeBlur(style: .headerPocket)
                            .padding(.bottom, -18)
                            .opacity(Double(activeTopProgress))
                            .allowsHitTesting(false)
                    }
                }
            }
    }

    /// Subtle outer-rim alpha feather on non-header scroll boundaries so text strokes & card borders dissolve softly
    /// into the `CurioWithinWindowEdgeBlur` layer instead of clipping along a razor-sharp pixel line.
    private var edgeFeatherMask: some View {
        GeometryReader { proxy in
            let w = max(1, proxy.size.width)
            let h = max(1, proxy.size.height)
            let topFade = (!hasFloatingTop && !reduceTransparency) ? (12.0 * activeTopProgress / h) : 0
            let botFade = (!reduceTransparency) ? (13.0 * activeBottomProgress / h) : 0
            let leadFade = (!reduceTransparency) ? (11.0 * activeLeadingProgress / w) : 0
            let trailFade = (!reduceTransparency) ? (11.0 * activeTrailingProgress / w) : 0

            ZStack {
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(topFade > 0.001 ? 0.22 : 1.0), location: 0.0),
                        .init(color: .black, location: min(0.25, max(0.0, topFade))),
                        .init(color: .black, location: max(0.75, min(1.0, 1.0 - botFade))),
                        .init(color: .black.opacity(botFade > 0.001 ? 0.22 : 1.0), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(leadFade > 0.001 ? 0.22 : 1.0), location: 0.0),
                        .init(color: .black, location: min(0.25, max(0.0, leadFade))),
                        .init(color: .black, location: max(0.75, min(1.0, 1.0 - trailFade))),
                        .init(color: .black.opacity(trailFade > 0.001 ? 0.22 : 1.0), location: 1.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }
        }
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
        guard uptime - lastBoundaryHapticTime > 0.32 else { return }
        lastBoundaryHapticTime = uptime
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    private func triggerVerticalBump(_ delta: CGFloat) {
        withAnimation(.easeOut(duration: 0.065)) {
            boundaryBumpY = delta
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.068) {
            withAnimation(.spring(duration: 0.28, bounce: 0.34)) {
                boundaryBumpY = 0
            }
        }
    }

    private func triggerHorizontalBump(_ delta: CGFloat) {
        withAnimation(.easeOut(duration: 0.065)) {
            boundaryBumpX = delta
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.068) {
            withAnimation(.spring(duration: 0.28, bounce: 0.34)) {
                boundaryBumpX = 0
            }
        }
    }
}
