import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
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
        "book.pages",
        "bubble.left.and.text.bubble.right",
        "pencil.and.scribble",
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
        case "book.pages": return "Notebook"
        case "bubble.left.and.text.bubble.right": return "Meeting"
        case "pencil.and.scribble": return "Sketch"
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
    /// Unified top bar height (`52pt`, vertical centerline `26pt`) matching Apple Notes on macOS Liquid Glass
    /// so window traffic lights, `36pt` circular buttons, shared action capsules, and the Search pill align on one axis.
    public static let height: CGFloat = 52
    /// Uniform height (`36pt`) for all circular toolbar buttons, shared icon capsules, text pills, and the Search bar (`8pt` top/bottom margin).
    public static let controlHeight: CGFloat = 36
    /// Balanced SF Symbol point size (`15pt`) inside `36pt` Liquid Glass toolbar circles and capsules.
    public static let iconFontSize: CGFloat = 15
    /// Leading x-coordinate (`19pt`) of the red close button in Apple Notes' unified `52pt` toolbar (`19, 42, 65pt` -> ends at `79pt`).
    public static let trafficLightsLeadingX: CGFloat = 19
    /// Unobstructed leading space (`96pt` = `79pt` green trailing edge + `17pt` breathing gap) so `[Sidebar]` sits at `(x = 96..132pt, cy = 26pt)`
    /// whether the sidebar is open or collapsed — matching Apple Notes to the point.
    public static let trafficLightsClearanceWidth: CGFloat = 96
    /// Standard spacing (`10pt`) between distinct Liquid Glass button/capsule clusters in the top toolbar.
    public static let interGroupSpacing: CGFloat = 10
    /// Default and interactive resize bounds (`248..360pt`) of the full-height left sidebar column
    /// (`248pt` minimum ensures `[Sidebar]`, `[Settings]`, and `[+]` always fit comfortably without hiding or clipping).
    public static let sidebarWidth: CGFloat = 268
    public static let sidebarMinWidth: CGFloat = 248
    public static let sidebarMaxWidth: CGFloat = 360
    /// Interactive resize bounds (`284..500pt`) of Column 2 (Document / Notes list) so cards never wrap captions vertically;
    /// dragging past the snap threshold or shrinking below split capacity cleanly collapses the secondary pane instead of squishing.
    public static let listColumnDefaultWidth: CGFloat = 328
    public static let listColumnMinWidth: CGFloat = 284
    public static let listColumnCollapsedSidebarMinWidth: CGFloat = 284
    /// Drag threshold below which Column 2 snaps closed into full-width Document view.
    public static let listColumnSnapCloseThreshold: CGFloat = 196
    /// Maximum width of Column 2 when dragging the split divider.
    public static let listColumnMaxWidth: CGFloat = 500
    /// Minimum width of Column 3 (Document / Note detail) across compact, split-screen, and wide window sizes.
    public static let detailColumnMinWidth: CGFloat = 380
    /// Window width below which the sidebar auto-collapses first so Document List (`284pt`) + Detail (`380pt+`) never squish.
    public static let compactAutoCollapseSidebarThreshold: CGFloat = 948
    /// Minimum width & height the main macOS workspace window can be resized to (`740 x 520pt`), supporting half-screen tiling through full desktop widths.
    public static let windowMinWidth: CGFloat = 740
    public static let windowMinHeight: CGFloat = 520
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
    /// Swift, velocity-preserving spring (`response ≈ 0.21s`, near-critical damping) so gallery/collection cards
    /// glide immediately and seamlessly into new column slots during live window or split-divider resizing.
    public static let cardReflowSpring = Animation.spring(response: 0.21, dampingFraction: 0.92, blendDuration: 0.08)
    /// Fluid Liquid Glass spring for morphing toolbar pills (`Search` capsule ↔ circle) and smooth control transitions.
    public static let liquidGlassToolbarSpring = Animation.interactiveSpring(response: 0.25, dampingFraction: 0.88, blendDuration: 0.10)
    /// High-response Liquid Glass tracking spring that gives `[Edit]`, `[Share ⋯]`, and `[Search]` silky physical continuity
    /// as the right pane changes width without lagging behind live window edges.
    public static let liquidGlassTrackingSpring = Animation.interactiveSpring(response: 0.20, dampingFraction: 0.90, blendDuration: 0.08)

    public static func perform(reduceMotion: Bool, momentum: Bool = false, _ updates: () -> Void) {
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.14), updates)
        } else {
            withAnimation(momentum ? momentumSpring : fluidSpring, updates)
        }
    }

    public static func performCardReflow(reduceMotion: Bool, _ updates: () -> Void) {
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.12), updates)
        } else {
            withAnimation(cardReflowSpring, updates)
        }
    }

    public static func performLiquidToolbar(reduceMotion: Bool, _ updates: () -> Void) {
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.12), updates)
        } else {
            withAnimation(liquidGlassToolbarSpring, updates)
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

/// Craft-inspired sidebar island card modifier: groups Pinned, Notebooks, and Collections into clean rounded cards
/// with soft elevation over the translucent sidebar material (zero nested blur-on-blur artifacts).
public struct CurioSidebarSectionCardModifier: ViewModifier {
    public var isEnabled: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    public init(isEnabled: Bool = true) {
        self.isEnabled = isEnabled
    }

    public func body(content: Content) -> some View {
        if isEnabled {
            let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
            let fill: Color = colorScheme == .dark
                ? Color.white.opacity(0.055)
                : Color.white.opacity(0.68)
            let borderOpacity: Double = contrast == .increased
                ? (colorScheme == .dark ? 0.24 : 0.16)
                : (colorScheme == .dark ? 0.085 : 0.065)

            content
                .padding(.horizontal, 5)
                .padding(.vertical, 7)
                .background(shape.fill(fill))
                .overlay(
                    shape.strokeBorder(
                        colorScheme == .dark ? Color.white.opacity(borderOpacity) : Color.black.opacity(borderOpacity),
                        lineWidth: 0.75
                    )
                )
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.16 : 0.024),
                    radius: 3,
                    x: 0,
                    y: 1
                )
        } else {
            content
        }
    }
}

public extension View {
    func curioSidebarSectionCard(enabled: Bool = true) -> some View {
        modifier(CurioSidebarSectionCardModifier(isEnabled: enabled))
    }
}

/// Edge-to-edge full-height translucent sidebar surface modeled after Apple Notes on macOS:
/// leaves the top-left window traffic lights completely unobstructed (no rounded border cutting across 🔴🟡🟢)
/// while separating navigation from content with a crisp 1pt trailing hairline.
public struct CurioSidebarSurfaceModifier: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public func body(content: Content) -> some View {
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

private struct CurioLiquidGlassCircleModifier: ViewModifier {
    var tintColor: Color?
    var interactive: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.curioStaticSnapshotMode) private var staticSnapshotMode
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if reduceTransparency || staticSnapshotMode {
            content
                .background(
                    Circle()
                        .fill(
                            colorScheme == .dark
                                ? Color.white.opacity(0.09)
                                : Color.white.opacity(0.88)
                        )
                )
                .overlay(
                    Circle()
                        .strokeBorder(
                            colorScheme == .dark
                                ? Color.white.opacity(0.14)
                                : Color.black.opacity(0.075),
                            lineWidth: 0.75
                        )
                )
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.20 : 0.045),
                    radius: 3.5,
                    x: 0,
                    y: 1
                )
        } else if #available(macOS 26.0, *) {
            let base = Glass.regular
            let tinted = tintColor.map { base.tint($0.opacity(0.08)) } ?? base
            content.glassEffect(interactive ? tinted.interactive(true) : tinted, in: Circle())
        } else {
            content
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.75))
        }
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

private struct CurioModalCircleButtonStyle: ButtonStyle {
    var prominent: Bool
    var diameter: CGFloat
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        let base = ZStack {
            if prominent {
                Circle()
                    .fill(Color.accentColor)
                    .brightness(configuration.isPressed ? -0.06 : (isHovered ? 0.03 : 0))
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
                    )
                    .shadow(color: Color.black.opacity(0.14), radius: 3.5, x: 0, y: 1)
            } else if isHovered && isEnabled {
                Circle()
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.09 : 0.055))
                    .padding(2.5)
            }

            configuration.label
                .foregroundStyle(prominent ? Color.white : Color.primary.opacity(isEnabled ? 0.86 : 0.38))
        }
        .frame(width: diameter, height: diameter)
        .contentShape(Circle())

        Group {
            if prominent {
                base
            } else {
                base.curioLiquidGlassCircle(interactive: true)
            }
        }
        .frame(width: diameter, height: diameter)
        .fixedSize()
        .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1.0)
        .opacity(isEnabled ? 1.0 : 0.42)
        .animation(
            reduceMotion ? .linear(duration: 0.08) : CurioMotion.microSpring,
            value: configuration.isPressed
        )
        .onHover { hovering in
            isHovered = hovering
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
                ZStack {
                    Circle().fill(fill)
                    Circle().strokeBorder(borderColor, lineWidth: 0.75)
                    configuration.label.foregroundStyle(fg)
                }
                .frame(width: 32, height: 32)
                .fixedSize()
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
    var circleDiameter: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.curioStaticSnapshotMode) private var staticSnapshotMode

    func body(content: Content) -> some View {
        if isCircle {
            content
                .buttonStyle(CurioModalCircleButtonStyle(prominent: prominent, diameter: circleDiameter))
                .focusEffectDisabled()
        } else if reduceTransparency || staticSnapshotMode {
            content
                .buttonStyle(CurioSnapshotGlassButtonStyle(prominent: prominent, isCircle: false))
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

    func curioLiquidGlassCircle(tint: Color? = nil, interactive: Bool = true) -> some View {
        modifier(CurioLiquidGlassCircleModifier(tintColor: tint, interactive: interactive))
    }

    /// Applies `.buttonStyle(.glass)` (monochromatic functional control) or `.buttonStyle(.glassProminent)`
    /// with a rounded Apple `.capsule` border shape, or an exact 1:1 circular Liquid Glass button when `shape == .circle`.
    func curioGlassButton(
        prominent: Bool = false,
        shape: ButtonBorderShape = .capsule,
        circleDiameter: CGFloat = 32
    ) -> some View {
        modifier(
            CurioGlassButtonModifier(
                prominent: prominent,
                shape: shape,
                isCircle: shape == .circle,
                circleDiameter: circleDiameter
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

    @ViewBuilder
    func curioScrollEdgeSoft(for edges: Edge.Set) -> some View {
        if #available(macOS 26.0, *) {
            self.scrollEdgeEffectStyle(.soft, for: edges)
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
        edgeBlurLength: CGFloat = 28,
        pocketStyle: CurioScrollPocketStyle = .canvas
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
                pocketStyle: pocketStyle,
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
        edgeBlurLength: CGFloat = 28,
        pocketStyle: CurioScrollPocketStyle = .canvas,
        initialHeaderHeight: CGFloat = CurioTopBarMetrics.height,
        @ViewBuilder floatingTop: @escaping () -> Header
    ) -> some View {
        modifier(
            CurioFluidScrollModifier(
                axes: axes,
                edges: edges,
                edgeBlurLength: edgeBlurLength,
                pocketStyle: pocketStyle,
                initialHeaderHeight: initialHeaderHeight,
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
            GlassEffectContainer(spacing: min(2.0, max(0, spacing * 0.25))) {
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

public enum CurioGlassTransitionStyle: Sendable {
    case matchedGeometry
    case materialize
}

private struct CurioGlassMorphIDModifier<ID: Hashable & Sendable>: ViewModifier {
    let id: ID
    let namespace: Namespace.ID?
    let transitionStyle: CurioGlassTransitionStyle
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.curioStaticSnapshotMode) private var staticSnapshotMode

    func body(content: Content) -> some View {
        if let namespace {
            if reduceTransparency || staticSnapshotMode {
                content
            } else if #available(macOS 26.0, *) {
                content
                    .glassEffectID(id, in: namespace)
                    .glassEffectTransition(
                        transitionStyle == .matchedGeometry ? .matchedGeometry : .materialize
                    )
            } else {
                content.matchedGeometryEffect(id: id, in: namespace)
            }
        } else {
            content
        }
    }
}

/// Shared `GlassEffectContainer` cluster for top-bar Liquid Glass controls (`[Edit]`, `[Share ⋯]`, `[Search]`)
/// so all pills share one GPU backdrop pass and morph shapes/refractions fluidly while remaining crisp at rest.
public struct CurioLiquidGlassToolbarCluster<Content: View>: View {
    private let spacing: CGFloat
    private let coalescingSpacing: CGFloat
    private let content: () -> Content
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.curioStaticSnapshotMode) private var staticSnapshotMode

    public init(
        spacing: CGFloat = 8,
        coalescingSpacing: CGFloat? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.spacing = spacing
        self.coalescingSpacing = coalescingSpacing ?? min(2.0, max(0, spacing * 0.2))
        self.content = content
    }

    public var body: some View {
        if reduceTransparency || staticSnapshotMode {
            HStack(spacing: spacing) {
                content()
            }
        } else if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: coalescingSpacing) {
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

/// Animatable 120Hz spring follower that tracks a toolbar container's live width with zero timers or `@State` churn,
/// exposing both the spring-smoothed width (`smoothedWidth`) and the instantaneous normalized motion residual (`-1...1`)
/// so `[Edit]`, `[Share ⋯]`, and `[Search]` glide with physical Liquid Glass continuity and subtle specular catch-lights.
public struct CurioLiquidToolbarSpringReader<Content: View>: View, Animatable {
    public var animatedWidth: CGFloat
    private let liveWidth: CGFloat
    private let content: (_ smoothedWidth: CGFloat, _ normalizedMotion: CGFloat) -> Content

    nonisolated public var animatableData: CGFloat {
        get { animatedWidth }
        set { animatedWidth = newValue }
    }

    public init(
        targetWidth: CGFloat,
        liveWidth: CGFloat,
        @ViewBuilder content: @escaping (_ smoothedWidth: CGFloat, _ normalizedMotion: CGFloat) -> Content
    ) {
        self.animatedWidth = targetWidth
        self.liveWidth = liveWidth
        self.content = content
    }

    public var body: some View {
        let delta = liveWidth - animatedWidth
        let normalized = abs(delta) < 0.2 ? 0.0 : max(-1.0, min(1.0, delta / 40.0))
        content(animatedWidth, normalized)
    }
}

private struct CurioLiquidGlassGlideModifier: ViewModifier {
    var normalizedMotion: CGFloat
    var isCircle: Bool
    var stretchMultiplier: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.curioStaticSnapshotMode) private var staticSnapshotMode
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let speed = min(1.0, abs(normalizedMotion))
        if reduceMotion || reduceTransparency || staticSnapshotMode || speed < 0.015 {
            content
        } else {
            let stretch = speed * 0.014 * stretchMultiplier
            let scaleX = isCircle ? 1.0 : (1.0 + stretch)
            let scaleY = isCircle ? 1.0 : (1.0 / (1.0 + stretch * 0.85))
            let rimPeak = Double(speed) * (colorScheme == .dark ? 0.30 : 0.44)
            let movingRight = normalizedMotion < 0

            content
                .overlay {
                    if isCircle {
                        Circle()
                            .strokeBorder(
                                LinearGradient(
                                    colors: movingRight
                                        ? [Color.white.opacity(rimPeak * 0.35), Color.white.opacity(rimPeak)]
                                        : [Color.white.opacity(rimPeak), Color.white.opacity(rimPeak * 0.35)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.9
                            )
                            .allowsHitTesting(false)
                    } else {
                        Capsule(style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: movingRight
                                        ? [Color.white.opacity(rimPeak * 0.18), Color.white.opacity(rimPeak * 0.65), Color.white.opacity(rimPeak)]
                                        : [Color.white.opacity(rimPeak), Color.white.opacity(rimPeak * 0.65), Color.white.opacity(rimPeak * 0.18)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.9
                            )
                            .allowsHitTesting(false)
                    }
                }
                .scaleEffect(x: scaleX, y: scaleY, anchor: .center)
        }
    }
}

public extension View {
    /// Attaches a Liquid Glass morphing identity (`glassEffectID` + `glassEffectTransition` on macOS 26/27)
    /// so controls inside `CurioLiquidGlassToolbarCluster` smoothly morph and coalesce during resize transitions.
    func curioGlassMorphID<ID: Hashable & Sendable>(
        _ id: ID,
        in namespace: Namespace.ID?,
        transition: CurioGlassTransitionStyle = .matchedGeometry
    ) -> some View {
        modifier(
            CurioGlassMorphIDModifier(
                id: id,
                namespace: namespace,
                transitionStyle: transition
            )
        )
    }

    /// Applies subtle area-conserving Liquid Glass micro-tension and a velocity-reactive specular catch-light rim
    /// strictly while toolbar pills are actively gliding (`0` overhead and pixel-identical at rest).
    func curioLiquidGlassGlideEffect(
        normalizedMotion: CGFloat,
        isCircle: Bool = false,
        stretchMultiplier: CGFloat = 1.0
    ) -> some View {
        modifier(
            CurioLiquidGlassGlideModifier(
                normalizedMotion: normalizedMotion,
                isCircle: isCircle,
                stretchMultiplier: stretchMultiplier
            )
        )
    }
}

/// Deterministic, O(N) SwiftUI `Layout` for collection & gallery cards with hysteresis-stabilized column thresholds.
/// Replaces `LazyVGrid` so every card retains direct identity and springs swiftly along a smooth 2D trajectory
/// whenever the cards page grows or shrinks during window or split-column resizing.
public struct CurioFluidCardGridLayout: Layout {
    public var columnCount: Int
    public var horizontalSpacing: CGFloat
    public var verticalSpacing: CGFloat

    public init(
        columnCount: Int,
        horizontalSpacing: CGFloat = 12,
        verticalSpacing: CGFloat = 12
    ) {
        self.columnCount = max(1, columnCount)
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
    }

    /// Computes the responsive column count (`minColumns...maxColumns`) with `±hysteresis` deadband around each
    /// column threshold so dragging near a column boundary never chatters or flickers back and forth.
    public static func resolvedColumnCount(
        for innerWidth: CGFloat,
        currentCount: Int? = nil,
        minCardWidth: CGFloat = 154,
        minColumns: Int = 2,
        maxColumns: Int = 6,
        spacing: CGFloat = 12,
        hysteresis: CGFloat = 6
    ) -> Int {
        let safeW = max(1, innerWidth)
        let raw = Int(((safeW + spacing) / (minCardWidth + spacing)).rounded(.down))
        let unclampedTarget = max(minColumns, min(maxColumns, raw))

        guard let currentCount else {
            return unclampedTarget
        }
        let clampedCurrent = max(minColumns, min(maxColumns, currentCount))
        if unclampedTarget == clampedCurrent {
            return clampedCurrent
        }

        func minWidthRequired(for columns: Int) -> CGFloat {
            CGFloat(columns) * minCardWidth + CGFloat(max(0, columns - 1)) * spacing
        }

        if unclampedTarget > clampedCurrent {
            // Step up only once innerWidth clears the threshold plus hysteresis
            var confirmed = clampedCurrent
            for candidate in (clampedCurrent + 1)...unclampedTarget {
                if safeW >= minWidthRequired(for: candidate) + hysteresis {
                    confirmed = candidate
                } else {
                    break
                }
            }
            return confirmed
        } else {
            // Step down only once innerWidth drops below the current column threshold minus hysteresis
            var confirmed = clampedCurrent
            while confirmed > unclampedTarget {
                if safeW < minWidthRequired(for: confirmed) - hysteresis {
                    confirmed -= 1
                } else {
                    break
                }
            }
            return max(minColumns, confirmed)
        }
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let count = subviews.count
        let totalWidth = max(1, proposal.width ?? 360)
        guard count > 0 else {
            return CGSize(width: totalWidth, height: 0)
        }

        let cols = max(1, columnCount)
        let cardWidth = max(1, (totalWidth - CGFloat(cols - 1) * horizontalSpacing) / CGFloat(cols))
        var totalHeight: CGFloat = 0
        var index = 0

        while index < count {
            let rowEnd = min(count, index + cols)
            var rowHeight: CGFloat = 0
            for i in index..<rowEnd {
                let sz = subviews[i].sizeThatFits(ProposedViewSize(width: cardWidth, height: nil))
                rowHeight = max(rowHeight, sz.height)
            }
            if index > 0 {
                totalHeight += verticalSpacing
            }
            totalHeight += rowHeight
            index = rowEnd
        }

        return CGSize(width: totalWidth, height: totalHeight)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let count = subviews.count
        guard count > 0 else { return }

        let cols = max(1, columnCount)
        let cardWidth = max(1, (bounds.width - CGFloat(cols - 1) * horizontalSpacing) / CGFloat(cols))
        var currentY = bounds.minY
        var index = 0

        while index < count {
            let rowEnd = min(count, index + cols)
            var rowHeight: CGFloat = 0
            for i in index..<rowEnd {
                let sz = subviews[i].sizeThatFits(ProposedViewSize(width: cardWidth, height: nil))
                rowHeight = max(rowHeight, sz.height)
            }

            for i in index..<rowEnd {
                let col = i - index
                let x = bounds.minX + CGFloat(col) * (cardWidth + horizontalSpacing)
                subviews[i].place(
                    at: CGPoint(x: x, y: currentY),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: cardWidth, height: rowHeight)
                )
            }

            currentY += rowHeight + verticalSpacing
            index = rowEnd
        }
    }
}

/// Hosts `CurioFluidCardGridLayout` while decoupling per-pixel container width updates from card `body` evaluations:
/// card subviews only animate when `columnCount` crosses a hysteresis-stabilized threshold, flying swiftly via `CurioMotion.cardReflowSpring`.
public struct CurioAdaptiveCardsGridHost<Cards: View>: View {
    public let minCardWidth: CGFloat
    public let minColumns: Int
    public let maxColumns: Int
    public let spacing: CGFloat
    private let cards: () -> Cards

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var columnCount: Int = 3
    @State private var hasInitializedColumns: Bool = false

    public init(
        minCardWidth: CGFloat = 154,
        minColumns: Int = 2,
        maxColumns: Int = 6,
        spacing: CGFloat = 12,
        @ViewBuilder cards: @escaping () -> Cards
    ) {
        self.minCardWidth = minCardWidth
        self.minColumns = minColumns
        self.maxColumns = maxColumns
        self.spacing = spacing
        self.cards = cards
    }

    public var body: some View {
        CurioFluidCardGridLayout(
            columnCount: columnCount,
            horizontalSpacing: spacing,
            verticalSpacing: spacing
        ) {
            cards()
        }
        .onGeometryChange(for: Int.self) { proxy in
            Int((max(1, proxy.size.width) / 2.0).rounded())
        } action: { bucket in
            let liveWidth = CGFloat(bucket) * 2.0
            guard liveWidth > 10 else { return }
            if !hasInitializedColumns {
                hasInitializedColumns = true
                columnCount = CurioFluidCardGridLayout.resolvedColumnCount(
                    for: liveWidth,
                    currentCount: nil,
                    minCardWidth: minCardWidth,
                    minColumns: minColumns,
                    maxColumns: maxColumns,
                    spacing: spacing
                )
                return
            }
            let nextCols = CurioFluidCardGridLayout.resolvedColumnCount(
                for: liveWidth,
                currentCount: columnCount,
                minCardWidth: minCardWidth,
                minColumns: minColumns,
                maxColumns: maxColumns,
                spacing: spacing
            )
            if nextCols != columnCount {
                CurioMotion.performCardReflow(reduceMotion: reduceMotion) {
                    columnCount = nextCols
                }
            }
        }
    }
}

// MARK: - Apple Notes Unified 52pt Toolbar Controls & Window Control Aligner

/// Aligns the host `NSWindow`'s native red, yellow, and green traffic lights at Apple Notes' exact unified toolbar coordinates
/// (`x = 19, 42, 65pt`, `centerY = 26pt` from window top) while restricting `NSTitlebarContainerView` to `width = 90pt`
/// so custom Liquid Glass toolbar controls starting at `x = 96pt` receive 100% unobstructed hit-testing.
public struct CurioWindowTrafficLightAligner: NSViewRepresentable {
    public init() {}

    public final class AlignerNSView: NSView {
        private weak var observedWindow: NSWindow?

        public override func hitTest(_ point: NSPoint) -> NSView? { nil }

        public override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            installObserversIfNeeded()
            alignTrafficLights()
        }

        public override func layout() {
            super.layout()
            alignTrafficLights()
        }

        fileprivate func removeObservers() {
            NotificationCenter.default.removeObserver(self)
            observedWindow = nil
        }

        private func installObserversIfNeeded() {
            guard window !== observedWindow else { return }
            removeObservers()
            guard let win = window, win.sheetParent == nil else { return }
            observedWindow = win

            let names: [Notification.Name] = [
                NSWindow.didResizeNotification,
                NSWindow.didEndLiveResizeNotification,
                NSWindow.didBecomeKeyNotification,
                NSWindow.didResignKeyNotification,
                NSWindow.didExitFullScreenNotification,
                NSWindow.didEnterFullScreenNotification
            ]
            for name in names {
                NotificationCenter.default.addObserver(
                    self,
                    selector: #selector(handleWindowNotification(_:)),
                    name: name,
                    object: win
                )
            }
        }

        @objc private func handleWindowNotification(_ notification: Notification) {
            alignTrafficLights()
        }

        @MainActor
        func alignTrafficLights() {
            guard let win = window,
                  win.sheetParent == nil,
                  win.styleMask.contains(.titled),
                  !win.styleMask.contains(.fullScreen),
                  let closeBtn = win.standardWindowButton(.closeButton),
                  let minBtn = win.standardWindowButton(.miniaturizeButton),
                  let zoomBtn = win.standardWindowButton(.zoomButton),
                  let titlebarView = closeBtn.superview,
                  let titlebarContainer = titlebarView.superview,
                  let themeFrame = win.contentView?.superview else {
                return
            }

            if win.titleVisibility != .hidden {
                win.titleVisibility = .hidden
            }
            if !win.titlebarAppearsTransparent {
                win.titlebarAppearsTransparent = true
            }

            let targetBarH = CurioTopBarMetrics.height
            let targetContainerRect = NSRect(
                x: 0,
                y: themeFrame.bounds.height - targetBarH,
                width: 90,
                height: targetBarH
            )
            if abs(titlebarContainer.frame.origin.x - targetContainerRect.origin.x) > 0.5
                || abs(titlebarContainer.frame.origin.y - targetContainerRect.origin.y) > 0.5
                || abs(titlebarContainer.frame.width - targetContainerRect.width) > 0.5
                || abs(titlebarContainer.frame.height - targetContainerRect.height) > 0.5 {
                titlebarContainer.frame = targetContainerRect
            }
            if titlebarView.frame != titlebarContainer.bounds {
                titlebarView.frame = titlebarContainer.bounds
            }

            let btnH = closeBtn.frame.height
            let targetY = ((targetBarH - btnH) * 0.5).rounded()
            let xs: [(NSButton, CGFloat)] = [
                (closeBtn, CurioTopBarMetrics.trafficLightsLeadingX),
                (minBtn, CurioTopBarMetrics.trafficLightsLeadingX + 23),
                (zoomBtn, CurioTopBarMetrics.trafficLightsLeadingX + 46)
            ]
            for (btn, targetX) in xs {
                if abs(btn.frame.origin.x - targetX) > 0.5 || abs(btn.frame.origin.y - targetY) > 0.5 {
                    btn.setFrameOrigin(NSPoint(x: targetX, y: targetY))
                }
            }
        }
    }

    public func makeNSView(context: Context) -> AlignerNSView {
        AlignerNSView(frame: .zero)
    }

    public func updateNSView(_ nsView: AlignerNSView, context: Context) {
        nsView.alignTrafficLights()
    }

    public static func dismantleNSView(_ nsView: AlignerNSView, coordinator: ()) {
        nsView.removeObservers()
    }
}

/// Tracks whether the hosting `NSWindow` should render active chrome (e.g. accented sidebar selection)
/// WITHOUT flickering during modal sheet presentation, menu tracking, popovers, or sheet dismissal animations.
/// Unlike `@Environment(\.controlActiveState)` (which drops to `.inactive` on the parent window whenever an attached
/// sheet becomes `keyWindow`), a macOS workspace window remains `isMainWindow == true` throughout the entire lifecycle
/// of any attached sheet, popover, or save/open panel, and only dims when another app or another main window takes focus.
public struct CurioWindowActiveAppearanceObserver: NSViewRepresentable {
    public var onActiveStateChange: (Bool) -> Void

    public init(onActiveStateChange: @escaping (Bool) -> Void) {
        self.onActiveStateChange = onActiveStateChange
    }

    public static func shouldShowActiveChrome(
        isAppActive: Bool,
        isMainWindow: Bool,
        isKeyWindow: Bool,
        hasAttachedSheet: Bool
    ) -> Bool {
        isAppActive && (isMainWindow || isKeyWindow || hasAttachedSheet)
    }

    public final class ObserverNSView: NSView {
        var onActiveStateChange: ((Bool) -> Void)?
        private weak var observedWindow: NSWindow?
        private var lastReportedState: Bool?

        public override func hitTest(_ point: NSPoint) -> NSView? { nil }

        public override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            installObserversIfNeeded()
            evaluateAndReport()
        }

        fileprivate func removeObservers() {
            NotificationCenter.default.removeObserver(self)
            observedWindow = nil
        }

        private func installObserversIfNeeded() {
            guard window !== observedWindow else { return }
            removeObservers()
            guard let win = window else { return }
            observedWindow = win

            let center = NotificationCenter.default
            let winNotifications: [Notification.Name] = [
                NSWindow.didBecomeMainNotification,
                NSWindow.didResignMainNotification,
                NSWindow.didBecomeKeyNotification,
                NSWindow.didResignKeyNotification,
                NSWindow.willBeginSheetNotification,
                NSWindow.didEndSheetNotification
            ]
            for name in winNotifications {
                center.addObserver(self, selector: #selector(handleStateNotification(_:)), name: name, object: win)
            }

            let appNotifications: [Notification.Name] = [
                NSApplication.didBecomeActiveNotification,
                NSApplication.didResignActiveNotification
            ]
            for name in appNotifications {
                center.addObserver(self, selector: #selector(handleStateNotification(_:)), name: name, object: nil)
            }
        }

        @objc private func handleStateNotification(_ notification: Notification) {
            evaluateAndReport()
        }

        @MainActor
        func evaluateAndReport() {
            guard let win = window else { return }
            let hasSheet = win.attachedSheet != nil || !win.sheets.isEmpty
            let active = CurioWindowActiveAppearanceObserver.shouldShowActiveChrome(
                isAppActive: NSApp.isActive,
                isMainWindow: win.isMainWindow,
                isKeyWindow: win.isKeyWindow,
                hasAttachedSheet: hasSheet
            )
            if lastReportedState != active {
                lastReportedState = active
                onActiveStateChange?(active)
            }
        }
    }

    public func makeNSView(context: Context) -> ObserverNSView {
        let v = ObserverNSView(frame: .zero)
        v.onActiveStateChange = onActiveStateChange
        return v
    }

    public func updateNSView(_ nsView: ObserverNSView, context: Context) {
        nsView.onActiveStateChange = onActiveStateChange
        nsView.evaluateAndReport()
    }

    public static func dismantleNSView(_ nsView: ObserverNSView, coordinator: ()) {
        nsView.removeObservers()
    }
}

/// Pure SwiftUI empty-space background for the `52pt` unified toolbar that lets users drag the `NSWindow`
/// from any unoccupied toolbar area and double-click to zoom, WITHOUT inserting an AppKit `NSView` subview
/// that could intercept `hitTest` ahead of SwiftUI `Button`s or `Menu`s.
public struct CurioToolbarWindowDragArea: View {
    public init() {}

    public var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(WindowDragGesture())
            .onTapGesture(count: 2) {
                guard let win = NSApp.keyWindow ?? NSApp.mainWindow else { return }
                let action = UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") ?? "Maximize"
                if action == "Minimize" {
                    win.performMiniaturize(nil)
                } else if action != "None" {
                    win.performZoom(nil)
                }
            }
    }
}

/// Provides cached near-transparent `NSImage`s of exact point dimensions so AppKit-backed SwiftUI `Menu` (`NSPopUpButton`)
/// expands its native clickable `NSView.frame` across the entire `36x36pt` circle, `38x36pt` capsule slot, or `30x30pt` card button.
@MainActor
public enum CurioHitTargetImage {
    private struct SizeKey: Hashable {
        let w: Int
        let h: Int
    }

    private static var cache: [SizeKey: NSImage] = [:]

    public static func transparent(width: CGFloat, height: CGFloat) -> NSImage {
        let iw = max(8, Int(width.rounded()))
        let ih = max(8, Int(height.rounded()))
        let key = SizeKey(w: iw, h: ih)
        if let existing = cache[key] {
            return existing
        }
        let img = NSImage(size: NSSize(width: iw, height: ih), flipped: false) { rect in
            NSColor(white: 1.0, alpha: 0.004).setFill()
            rect.fill()
            return true
        }
        cache[key] = img
        return img
    }
}

/// Standalone `36x36pt` circular Liquid Glass toolbar button matching Apple Notes (`[Sidebar]`, `[Compose]`, `[Back]`).
public struct CurioToolbarCircleButton: View {
    public let systemImage: String
    public var iconSize: CGFloat
    public var iconWeight: Font.Weight
    public var isEnabled: Bool
    public var helpText: String
    public var accessibilityTitle: String
    public let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered: Bool = false

    public init(
        systemImage: String,
        iconSize: CGFloat = CurioTopBarMetrics.iconFontSize,
        iconWeight: Font.Weight = .regular,
        isEnabled: Bool = true,
        helpText: String,
        accessibilityTitle: String? = nil,
        action: @escaping () -> Void
    ) {
        self.systemImage = systemImage
        self.iconSize = iconSize
        self.iconWeight = iconWeight
        self.isEnabled = isEnabled
        self.helpText = helpText
        self.accessibilityTitle = accessibilityTitle ?? helpText
        self.action = action
    }

    public var body: some View {
        let size = CurioTopBarMetrics.controlHeight
        Button(action: action) {
            ZStack {
                if isHovered && isEnabled {
                    Circle()
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.09 : 0.055))
                        .padding(3)
                }
                Image(systemName: systemImage)
                    .font(.system(size: iconSize, weight: iconWeight))
                    .foregroundStyle(Color.primary.opacity(isEnabled ? 0.86 : 0.35))
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
        }
        .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
        .focusEffectDisabled()
        .disabled(!isEnabled)
        .frame(width: size, height: size)
        .fixedSize()
        .curioLiquidGlassCircle(interactive: true)
        .onHover { hovering in
            isHovered = hovering
        }
        .help(helpText)
        .accessibilityLabel(accessibilityTitle)
    }
}

/// Standalone `36x36pt` circular Liquid Glass menu button matching Apple Notes' `[⋯]` button with sub-pixel icon centering.
public struct CurioToolbarCircleMenu<MenuContent: View>: View {
    public let systemImage: String
    public var iconSize: CGFloat
    public var iconWeight: Font.Weight
    public var helpText: String
    public var accessibilityTitle: String
    private let menuContent: () -> MenuContent

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered: Bool = false

    public init(
        systemImage: String = "ellipsis",
        iconSize: CGFloat = CurioTopBarMetrics.iconFontSize,
        iconWeight: Font.Weight = .medium,
        helpText: String,
        accessibilityTitle: String? = nil,
        @ViewBuilder content: @escaping () -> MenuContent
    ) {
        self.systemImage = systemImage
        self.iconSize = iconSize
        self.iconWeight = iconWeight
        self.helpText = helpText
        self.accessibilityTitle = accessibilityTitle ?? helpText
        self.menuContent = content
    }

    public var body: some View {
        let size = CurioTopBarMetrics.controlHeight
        ZStack {
            if isHovered {
                Circle()
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.09 : 0.055))
                    .padding(3)
                    .allowsHitTesting(false)
            }

            Image(systemName: systemImage)
                .font(.system(size: iconSize, weight: iconWeight))
                .foregroundStyle(Color.primary.opacity(0.86))
                .allowsHitTesting(false)

            Menu {
                menuContent()
            } label: {
                Image(nsImage: CurioHitTargetImage.transparent(width: size, height: size))
                    .frame(width: size, height: size)
                    .contentShape(Circle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .focusEffectDisabled()
            .frame(width: size, height: size)
            .contentShape(Circle())
            .accessibilityLabel(accessibilityTitle)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .fixedSize()
        .curioLiquidGlassCircle(interactive: true)
        .onHover { hovering in
            isHovered = hovering
        }
        .help(helpText)
    }
}

/// Crisp `30x30pt` full-bounds clickable `⋯` action menu button for Document List and Gallery cards,
/// providing immediate hover feedback and zero dead margins around the `ellipsis` glyph.
public struct CurioCardEllipsisMenu<MenuContent: View>: View {
    public var size: CGFloat
    public var iconSize: CGFloat
    public var accessibilityTitle: String
    public var helpText: String
    private let menuContent: () -> MenuContent

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered: Bool = false

    public init(
        size: CGFloat = 30,
        iconSize: CGFloat = 13,
        accessibilityTitle: String,
        helpText: String = "More Actions",
        @ViewBuilder content: @escaping () -> MenuContent
    ) {
        self.size = size
        self.iconSize = iconSize
        self.accessibilityTitle = accessibilityTitle
        self.helpText = helpText
        self.menuContent = content
    }

    public var body: some View {
        ZStack {
            if isHovered {
                Circle()
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.07))
                    .padding(2)
                    .allowsHitTesting(false)
            }

            Image(systemName: "ellipsis")
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(isHovered ? Color.primary : Color.secondary)
                .allowsHitTesting(false)

            Menu {
                menuContent()
            } label: {
                Image(nsImage: CurioHitTargetImage.transparent(width: size, height: size))
                    .frame(width: size, height: size)
                    .contentShape(Circle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .focusEffectDisabled()
            .frame(width: size, height: size)
            .contentShape(Circle())
            .accessibilityLabel(accessibilityTitle)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .fixedSize()
        .onHover { hovering in
            isHovered = hovering
        }
        .help(helpText)
    }
}

/// Shared `36pt`-tall Liquid Glass capsule housing 2+ related icon actions (`[Share  ⋯]`, `[⋯  Compose]`, `[Settings  +]`),
/// matching Apple Notes' grouped toolbar pills with full-height `38x36pt` hit slots and inset hover highlights.
public struct CurioToolbarCapsuleGroup<Content: View>: View {
    private let content: () -> Content

    public init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    public var body: some View {
        HStack(spacing: 0) {
            content()
        }
        .padding(.horizontal, 1)
        .frame(height: CurioTopBarMetrics.controlHeight)
        .curioLiquidGlassCapsule(interactive: true)
        .fixedSize(horizontal: true, vertical: false)
    }
}

/// Interactive icon action slot inside `CurioToolbarCapsuleGroup` (`38x36pt` full-height hit target with `34x28pt` inner hover pill).
public struct CurioToolbarCapsuleIconButton: View {
    public let systemImage: String
    public var iconSize: CGFloat
    public var iconWeight: Font.Weight
    public var isEnabled: Bool
    public var helpText: String
    public var accessibilityTitle: String
    public let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered: Bool = false

    public init(
        systemImage: String,
        iconSize: CGFloat = CurioTopBarMetrics.iconFontSize,
        iconWeight: Font.Weight = .regular,
        isEnabled: Bool = true,
        helpText: String,
        accessibilityTitle: String? = nil,
        action: @escaping () -> Void
    ) {
        self.systemImage = systemImage
        self.iconSize = iconSize
        self.iconWeight = iconWeight
        self.isEnabled = isEnabled
        self.helpText = helpText
        self.accessibilityTitle = accessibilityTitle ?? helpText
        self.action = action
    }

    public var body: some View {
        let slotW: CGFloat = 38
        let slotH = CurioTopBarMetrics.controlHeight
        Button(action: action) {
            ZStack {
                if isHovered && isEnabled {
                    Capsule(style: .continuous)
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.068))
                        .frame(width: 34, height: 28)
                }
                Image(systemName: systemImage)
                    .font(.system(size: iconSize, weight: iconWeight))
                    .foregroundStyle(Color.primary.opacity(isEnabled ? 0.86 : 0.35))
            }
            .frame(width: slotW, height: slotH)
            .contentShape(Rectangle())
        }
        .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
        .focusEffectDisabled()
        .disabled(!isEnabled)
        .frame(width: slotW, height: slotH)
        .onHover { hovering in
            isHovered = hovering
        }
        .help(helpText)
        .accessibilityLabel(accessibilityTitle)
    }
}

/// Interactive menu slot inside `CurioToolbarCapsuleGroup` (`38x36pt` full-height `NSImage`-backed `NSPopUpButton` hit target).
public struct CurioToolbarCapsuleMenuButton<MenuContent: View>: View {
    public let systemImage: String
    public var iconSize: CGFloat
    public var iconWeight: Font.Weight
    public var helpText: String
    public var accessibilityTitle: String
    private let menuContent: () -> MenuContent

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered: Bool = false

    public init(
        systemImage: String = "ellipsis",
        iconSize: CGFloat = CurioTopBarMetrics.iconFontSize,
        iconWeight: Font.Weight = .medium,
        helpText: String,
        accessibilityTitle: String? = nil,
        @ViewBuilder content: @escaping () -> MenuContent
    ) {
        self.systemImage = systemImage
        self.iconSize = iconSize
        self.iconWeight = iconWeight
        self.helpText = helpText
        self.accessibilityTitle = accessibilityTitle ?? helpText
        self.menuContent = content
    }

    public var body: some View {
        let slotW: CGFloat = 38
        let slotH = CurioTopBarMetrics.controlHeight
        ZStack {
            if isHovered {
                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.068))
                    .frame(width: 34, height: 28)
                    .allowsHitTesting(false)
            }

            Image(systemName: systemImage)
                .font(.system(size: iconSize, weight: iconWeight))
                .foregroundStyle(Color.primary.opacity(0.86))
                .allowsHitTesting(false)

            Menu {
                menuContent()
            } label: {
                Image(nsImage: CurioHitTargetImage.transparent(width: slotW, height: slotH))
                    .frame(width: slotW, height: slotH)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .focusEffectDisabled()
            .frame(width: slotW, height: slotH)
            .contentShape(Rectangle())
            .accessibilityLabel(accessibilityTitle)
        }
        .frame(width: slotW, height: slotH)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
        }
        .help(helpText)
    }
}

/// Standalone `36pt`-tall text action capsule (`[Edit]`) keeping text separate from icon-only shared capsules (Liquid Glass HIG).
public struct CurioToolbarTextCapsuleButton: View {
    public let title: String
    public var isEnabled: Bool
    public var helpText: String
    public let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered: Bool = false

    public init(
        _ title: String,
        isEnabled: Bool = true,
        helpText: String,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.isEnabled = isEnabled
        self.helpText = helpText
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.primary.opacity(isEnabled ? 0.88 : 0.38))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 14)
                .frame(minWidth: 54, minHeight: CurioTopBarMetrics.controlHeight, maxHeight: CurioTopBarMetrics.controlHeight)
                .background {
                    if isHovered && isEnabled {
                        Capsule(style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.048))
                            .padding(3)
                    }
                }
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
        .focusEffectDisabled()
        .disabled(!isEnabled)
        .frame(height: CurioTopBarMetrics.controlHeight)
        .curioLiquidGlassCapsule(interactive: true)
        .fixedSize(horizontal: true, vertical: false)
        .onHover { hovering in
            isHovered = hovering
        }
        .help(helpText)
        .accessibilityLabel(title)
    }
}

/// Short `24pt` vertical hairline rendered inside the `52pt` unified toolbar when Column 2's header detaches from a narrow split column.
public struct CurioToolbarVerticalSeparator: View {
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.12))
            .frame(width: 1, height: 24)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct CurioToolbarPressButtonStyle: ButtonStyle {
    var reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1.0)
            .animation(
                reduceMotion ? .linear(duration: 0.08) : CurioMotion.microSpring,
                value: configuration.isPressed
            )
    }
}

// MARK: - Click-to-Focus Native Search Field (Prevents Unsolicited Blinking Caret on macOS)

public enum CurioFocusHelper {
    @MainActor
    public static func resignActiveTextInput() {
        guard let window = NSApp.keyWindow,
              let responder = window.firstResponder,
              responder is NSText || responder is NSTextField else {
            return
        }
        window.makeFirstResponder(nil)
    }
}

public final class PassiveSearchNSTextField: NSTextField {
    public var allowProgrammaticFocus: Bool = false
    public var onFocusStateChanged: ((Bool) -> Void)?

    public override var acceptsFirstResponder: Bool {
        allowProgrammaticFocus
    }

    public override func mouseDown(with event: NSEvent) {
        allowProgrammaticFocus = true
        window?.makeFirstResponder(self)
        onFocusStateChanged?(true)
        super.mouseDown(with: event)
    }

    public override func textDidBeginEditing(_ notification: Notification) {
        super.textDidBeginEditing(notification)
        onFocusStateChanged?(true)
    }

    public override func textDidEndEditing(_ notification: Notification) {
        allowProgrammaticFocus = false
        super.textDidEndEditing(notification)
        onFocusStateChanged?(false)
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
        onFocusStateChanged?(false)
    }
}

/// Clean macOS search input that NEVER steals initial `firstResponder` on window launch, page switch, or sheet close.
/// The cursor blinks ONLY after the user explicitly clicks inside the search bar (or presses `⌘F` / `⌘K`).
public struct ClickToFocusSearchField: NSViewRepresentable {
    public var placeholder: String
    @Binding public var text: String
    public var focusTrigger: Int = 0
    public var onFocusChange: ((Bool) -> Void)?

    public init(
        placeholder: String,
        text: Binding<String>,
        focusTrigger: Int = 0,
        onFocusChange: ((Bool) -> Void)? = nil
    ) {
        self.placeholder = placeholder
        self._text = text
        self.focusTrigger = focusTrigger
        self.onFocusChange = onFocusChange
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, onFocusChange: onFocusChange)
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
                .font: NSFont.systemFont(ofSize: 13, weight: .regular),
                .paragraphStyle: paragraph
            ]
        )
    }

    public func makeNSView(context: Context) -> PassiveSearchNSTextField {
        let tf = PassiveSearchNSTextField()
        tf.delegate = context.coordinator
        tf.onFocusStateChanged = { focused in
            context.coordinator.onFocusChange?(focused)
        }
        tf.isBordered = false
        tf.drawsBackground = false
        tf.focusRingType = .none
        tf.font = .systemFont(ofSize: 13, weight: .regular)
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
        context.coordinator.onFocusChange = onFocusChange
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
                context.coordinator.onFocusChange?(true)
            }
        }
    }

    public final class Coordinator: NSObject, NSTextFieldDelegate {
        var text: Binding<String>
        var onFocusChange: ((Bool) -> Void)?
        var lastFocusTrigger: Int = 0
        var lastPlaceholder: String = ""

        init(text: Binding<String>, onFocusChange: ((Bool) -> Void)?) {
            self.text = text
            self.onFocusChange = onFocusChange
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
                onFocusChange?(false)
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
private struct CurioElasticScrollBridge: NSViewRepresentable {
    let axes: Axis.Set

    final class ProbeView: NSView {
        var axes: Axis.Set = .vertical
        private weak var cachedScrollView: NSScrollView?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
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

    @State private var snapshot = CurioScrollGeometrySnapshot()
    @State private var measuredTopHeaderHeight: CGFloat
    @State private var boundaryBumpY: CGFloat = 0
    @State private var boundaryBumpX: CGFloat = 0
    @State private var lastBoundaryHapticTime: TimeInterval = 0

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
        self._measuredTopHeaderHeight = State(initialValue: initialHeaderHeight)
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
                snapshot = newVal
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
        let h = max(22.0, min(38.0, edgeBlurLength))
        return ZStack(alignment: .top) {
            CurioProgressiveBlurOverlay(solidFraction: 0.16, direction: .top, material: .headerView)
            LinearGradient(
                stops: [
                    .init(color: surfaceTint.opacity(0.68), location: 0.0),
                    .init(color: surfaceTint.opacity(0.38), location: 0.38),
                    .init(color: surfaceTint.opacity(0.12), location: 0.72),
                    .init(color: surfaceTint.opacity(0.0), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(height: h)
        .opacity(Double(min(1.0, activeTopProgress * 1.35)))
        .allowsHitTesting(false)
    }

    private var bottomEdgeBlurStrip: some View {
        let surfaceTint = resolvedSurfaceTint
        let h = max(24.0, min(34.0, edgeBlurLength))
        return ZStack(alignment: .bottom) {
            CurioProgressiveBlurOverlay(solidFraction: 0.14, direction: .bottom, material: .headerView)
            LinearGradient(
                stops: [
                    .init(color: surfaceTint.opacity(0.0), location: 0.0),
                    .init(color: surfaceTint.opacity(0.12), location: 0.28),
                    .init(color: surfaceTint.opacity(0.36), location: 0.62),
                    .init(color: surfaceTint.opacity(0.66), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(height: h)
        .opacity(Double(min(1.0, activeBottomProgress * 1.35)))
        .allowsHitTesting(false)
    }

    private func horizontalEdgeBlurStrip(
        direction: CurioProgressiveBlurOverlay.EdgeDirection,
        progress: CGFloat
    ) -> some View {
        let surfaceTint = resolvedSurfaceTint
        let w = max(16.0, min(34.0, edgeBlurLength))
        let isLeading = (direction == .leading)
        return ZStack(alignment: isLeading ? .leading : .trailing) {
            CurioProgressiveBlurOverlay(solidFraction: 0.12, direction: direction, material: .headerView)
            LinearGradient(
                stops: isLeading
                    ? [
                        .init(color: surfaceTint.opacity(0.62), location: 0.0),
                        .init(color: surfaceTint.opacity(0.24), location: 0.55),
                        .init(color: surfaceTint.opacity(0.0), location: 1.0)
                    ]
                    : [
                        .init(color: surfaceTint.opacity(0.0), location: 0.0),
                        .init(color: surfaceTint.opacity(0.24), location: 0.45),
                        .init(color: surfaceTint.opacity(0.62), location: 1.0)
                    ],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
        .frame(width: w)
        .opacity(Double(min(1.0, progress * 1.35)))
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
        guard uptime - lastBoundaryHapticTime > 0.32 else { return }
        lastBoundaryHapticTime = uptime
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

// MARK: - Apple Notes Fluid Two-Finger Trackpad Swipe Row (`CurioTrackpadSwipeRow`)

@MainActor
final class CurioTrackpadSwipeManager {
    static let shared = CurioTrackpadSwipeManager()

    @MainActor
    final class RegisteredRow {
        let id: UUID
        let token: UUID
        weak var probeView: NSView?
        var getOffset: () -> CGFloat
        var setOffsetImmediate: (CGFloat) -> Void
        var commitRelease: (_ finalOffset: CGFloat, _ velocityX: CGFloat) -> Void
        var closeAnimated: () -> Void

        init(
            id: UUID,
            token: UUID = UUID(),
            probeView: NSView?,
            getOffset: @escaping () -> CGFloat,
            setOffsetImmediate: @escaping (CGFloat) -> Void,
            commitRelease: @escaping (_ finalOffset: CGFloat, _ velocityX: CGFloat) -> Void,
            closeAnimated: @escaping () -> Void
        ) {
            self.id = id
            self.token = token
            self.probeView = probeView
            self.getOffset = getOffset
            self.setOffsetImmediate = setOffsetImmediate
            self.commitRelease = commitRelease
            self.closeAnimated = closeAnimated
        }

        func containsWindowPoint(_ pt: NSPoint, in window: NSWindow) -> Bool {
            guard let v = probeView, v.window === window, !v.isHiddenOrHasHiddenAncestor else { return false }
            let rectInWindow = v.convert(v.bounds, to: nil)
            return rectInWindow.contains(pt)
        }
    }

    private enum GestureAxis {
        case undecided
        case horizontal
        case vertical
    }

    private let enableSystemEventMonitor: Bool
    private var rows: [UUID: RegisteredRow] = [:]
    private var eventMonitor: Any?
    private(set) var activeRowID: UUID?
    private(set) var openRowID: UUID?
    private var closingRowIDs: Set<UUID> = []
    private var axis: GestureAxis = .undecided
    private var accumDX: CGFloat = 0
    private var accumDY: CGFloat = 0
    private var rawTranslationX: CGFloat = 0
    private var velocitySamples: [(time: TimeInterval, dx: CGFloat)] = []
    private var armedFullLeftDelete: Bool = false
    private var armedFullRightPin: Bool = false
    private var suppressMomentumFromHorizontalSwipe: Bool = false

    static let leftRevealSnap: CGFloat = -122
    static let leftFullDeleteThreshold: CGFloat = -188
    static let rightRevealSnap: CGFloat = 82
    static let rightFullPinThreshold: CGFloat = 128

    init(enableSystemEventMonitor: Bool = true) {
        self.enableSystemEventMonitor = enableSystemEventMonitor
    }

    var registeredRowCount: Int {
        rows.count
    }

    func register(_ row: RegisteredRow) {
        rows[row.id] = row
        ensureMonitorInstalled()
    }

    func unregister(id: UUID, token: UUID? = nil) {
        if let token, let existing = rows[id], existing.token != token {
            return
        }
        rows.removeValue(forKey: id)
        if activeRowID == id { resetGesture(cancelStrandedRow: false) }
        if openRowID == id { openRowID = nil }
        if rows.isEmpty {
            suppressMomentumFromHorizontalSwipe = false
            if let monitor = eventMonitor {
                NSEvent.removeMonitor(monitor)
                eventMonitor = nil
            }
        }
    }

    func markRowOpened(_ id: UUID?) {
        guard let id else {
            if closingRowIDs.isEmpty {
                closeOpenRow(except: nil)
            }
            return
        }
        let previousOpenID = openRowID
        openRowID = id
        if let prev = previousOpenID, prev != id {
            invokeCloseAnimatedIfNeeded(for: prev)
        }
    }

    func markRowClosed(_ id: UUID) {
        if openRowID == id {
            openRowID = nil
        }
    }

    func closeOpenRow(except keepID: UUID? = nil) {
        guard let prev = openRowID, prev != keepID else { return }
        openRowID = nil
        invokeCloseAnimatedIfNeeded(for: prev)
    }

    private func invokeCloseAnimatedIfNeeded(for id: UUID) {
        guard !closingRowIDs.contains(id) else { return }
        closingRowIDs.insert(id)
        defer { closingRowIDs.remove(id) }
        rows[id]?.closeAnimated()
    }

    private func ensureMonitorInstalled() {
        guard enableSystemEventMonitor, eventMonitor == nil else { return }
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self else { return event }
            return self.handleEvent(event)
        }
    }

    private static func rubberband(_ overshoot: CGFloat, dimension: CGFloat, constant: CGFloat = 0.55) -> CGFloat {
        (overshoot * dimension * constant) / (dimension + constant * abs(overshoot))
    }

    private func mapRawToDisplayOffset(_ raw: CGFloat) -> CGFloat {
        if raw < Self.leftRevealSnap {
            let extra = abs(raw - Self.leftRevealSnap)
            return Self.leftRevealSnap - Self.rubberband(extra, dimension: 220, constant: 0.58)
        } else if raw > Self.rightRevealSnap {
            let extra = raw - Self.rightRevealSnap
            return Self.rightRevealSnap + Self.rubberband(extra, dimension: 150, constant: 0.52)
        }
        return raw
    }

    @discardableResult
    func handleMouseDown(at locationInWindow: NSPoint, in window: NSWindow) -> Bool {
        if activeRowID != nil {
            resetGesture(cancelStrandedRow: true)
        }
        if let openID = openRowID, let openRow = rows[openID] {
            if !openRow.containsWindowPoint(locationInWindow, in: window) {
                closeOpenRow()
                return true
            }
        }
        return false
    }

    func handleEvent(_ event: NSEvent) -> NSEvent? {
        guard let window = event.window else { return event }

        if event.type == .leftMouseDown || event.type == .rightMouseDown {
            handleMouseDown(at: event.locationInWindow, in: window)
            return event
        }

        guard event.type == .scrollWheel, event.hasPreciseScrollingDeltas else {
            return event
        }

        // Consume post-release momentum belonging to a completed horizontal row swipe;
        // pass through momentum when no horizontal swipe was active.
        if activeRowID == nil && event.phase == [] && event.momentumPhase != [] {
            if suppressMomentumFromHorizontalSwipe {
                if event.momentumPhase == .ended || event.momentumPhase == .cancelled {
                    suppressMomentumFromHorizontalSwipe = false
                }
                return nil
            }
            return event
        }

        if event.phase == .began || event.phase == .mayBegin {
            suppressMomentumFromHorizontalSwipe = false
            resetGesture(cancelStrandedRow: true)
        }

        if axis == .vertical {
            if event.phase == .ended || event.phase == .cancelled {
                resetGesture(cancelStrandedRow: false)
            }
            return event
        }

        if axis == .undecided {
            guard event.phase == .began || event.phase == .changed else {
                return event
            }
            guard let hovered = rows.values.first(where: { $0.containsWindowPoint(event.locationInWindow, in: window) }) else {
                return event
            }

            accumDX += event.scrollingDeltaX
            accumDY += event.scrollingDeltaY

            if abs(accumDY) > abs(accumDX) && abs(accumDY) >= 3.0 {
                axis = .vertical
                closeOpenRow()
                return event
            }

            if abs(accumDX) > abs(accumDY) * 1.15 && abs(accumDX) >= 2.5 {
                axis = .horizontal
                activeRowID = hovered.id
                closeOpenRow(except: hovered.id)
                rawTranslationX = hovered.getOffset()
                armedFullLeftDelete = false
                armedFullRightPin = false
                velocitySamples.removeAll(keepingCapacity: true)
            } else {
                return event
            }
        }

        guard axis == .horizontal,
              let activeID = activeRowID,
              let row = rows[activeID] else {
            return event
        }

        if event.phase == .changed || event.phase == .began {
            rawTranslationX += event.scrollingDeltaX
            let displayX = mapRawToDisplayOffset(rawTranslationX)
            row.setOffsetImmediate(displayX)

            velocitySamples.append((event.timestamp, event.scrollingDeltaX))
            if velocitySamples.count > 6 {
                velocitySamples.removeFirst(velocitySamples.count - 6)
            }

            // Causal alignment haptics at full-swipe commit boundaries
            let nowFullLeft = displayX <= Self.leftFullDeleteThreshold
            if nowFullLeft != armedFullLeftDelete {
                armedFullLeftDelete = nowFullLeft
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }
            let nowFullRight = displayX >= Self.rightFullPinThreshold
            if nowFullRight != armedFullRightPin {
                armedFullRightPin = nowFullRight
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }
            return nil // Consume horizontal swipe so vertical ScrollView stays rock-solid!
        }

        if event.phase == .ended || event.phase == .cancelled {
            let velX = computeVelocityPtsPerSecond()
            let finalX = row.getOffset()
            suppressMomentumFromHorizontalSwipe = true
            resetGesture(cancelStrandedRow: false)
            row.commitRelease(finalX, velX)
            return nil
        }

        if event.momentumPhase != [] {
            return nil
        }

        return event
    }

    private func computeVelocityPtsPerSecond() -> CGFloat {
        guard velocitySamples.count >= 2,
              let first = velocitySamples.first,
              let last = velocitySamples.last else {
            return (velocitySamples.last?.dx ?? 0) * 60.0
        }
        let dt = max(0.008, last.time - first.time)
        let totalDX = velocitySamples.dropFirst().reduce(CGFloat(0)) { $0 + $1.dx }
        return totalDX / CGFloat(dt)
    }

    private func resetGesture(cancelStrandedRow: Bool = true) {
        let strandedID = cancelStrandedRow ? activeRowID : nil
        activeRowID = nil
        axis = .undecided
        accumDX = 0
        accumDY = 0
        rawTranslationX = 0
        armedFullLeftDelete = false
        armedFullRightPin = false
        velocitySamples.removeAll(keepingCapacity: true)

        if let strandedID,
           strandedID != openRowID,
           let row = rows[strandedID],
           abs(row.getOffset()) > 0.5 {
            invokeCloseAnimatedIfNeeded(for: strandedID)
        }
    }
}

private struct CurioSwipeRowProbe: NSViewRepresentable {
    let rowID: UUID
    let isEnabled: Bool
    let getOffset: () -> CGFloat
    let setOffsetImmediate: (CGFloat) -> Void
    let commitRelease: (CGFloat, CGFloat) -> Void
    let closeAnimated: () -> Void

    final class ProbeNSView: NSView {
        let token = UUID()
        var rowID: UUID?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        deinit {
            if let id = rowID {
                let viewToken = token
                Task { @MainActor in
                    CurioTrackpadSwipeManager.shared.unregister(id: id, token: viewToken)
                }
            }
        }
    }

    func makeNSView(context: Context) -> ProbeNSView {
        let v = ProbeNSView(frame: .zero)
        v.rowID = rowID
        return v
    }

    func updateNSView(_ nsView: ProbeNSView, context: Context) {
        if let previousID = nsView.rowID, previousID != rowID {
            CurioTrackpadSwipeManager.shared.unregister(id: previousID, token: nsView.token)
        }
        nsView.rowID = rowID
        if isEnabled {
            let entry = CurioTrackpadSwipeManager.RegisteredRow(
                id: rowID,
                token: nsView.token,
                probeView: nsView,
                getOffset: getOffset,
                setOffsetImmediate: setOffsetImmediate,
                commitRelease: commitRelease,
                closeAnimated: closeAnimated
            )
            CurioTrackpadSwipeManager.shared.register(entry)
        } else {
            CurioTrackpadSwipeManager.shared.unregister(id: rowID, token: nsView.token)
        }
    }

    static func dismantleNSView(_ nsView: ProbeNSView, coordinator: ()) {
        if let id = nsView.rowID {
            CurioTrackpadSwipeManager.shared.unregister(id: id, token: nsView.token)
            nsView.rowID = nil
        }
    }
}

/// Apple Notes–style fluid 1:1 two-finger trackpad swipe wrapper for Document rows:
/// - **Swipe Left**: slides row left to reveal a **blue circular `[Share]` button (`#007AFF`)** + **expanding red pill `[Delete]` button (`#FF3B30`)** (`v4_03.png`).
/// - **Swipe Right**: slides row right to reveal a **warm orange pill `[Pin / Unpin]` button (`#FF9500`)** (`v4_06.png`).
public struct CurioTrackpadSwipeRow<Content: View>: View {
    public let rowID: UUID
    public let isPinned: Bool
    public var isEnabled: Bool
    public let onTogglePin: () -> Void
    public let onShare: (NSView?) -> Void
    public let onDelete: () -> Void
    private let content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var offsetX: CGFloat = 0
    @State private var shareAnchorBox = CurioShareAnchorBox()

    public init(
        rowID: UUID,
        isPinned: Bool,
        isEnabled: Bool = true,
        onTogglePin: @escaping () -> Void,
        onShare: @escaping (NSView?) -> Void,
        onDelete: @escaping () -> Void,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.rowID = rowID
        self.isPinned = isPinned
        self.isEnabled = isEnabled
        self.onTogglePin = onTogglePin
        self.onShare = onShare
        self.onDelete = onDelete
        self.content = content
    }

    private var snapSpring: Animation {
        reduceMotion
            ? .easeOut(duration: 0.15)
            : .spring(response: 0.32, dampingFraction: 0.82, blendDuration: 0.10)
    }

    public var body: some View {
        ZStack {
            // 1. Swipe Right Reveal: Warm Orange Pin / Unpin Pill (`#FF9500`, `v4_06.png`)
            if offsetX > 1.5 {
                HStack(spacing: 0) {
                    let revealW = max(44, offsetX - 8)
                    let progress = min(1.0, max(0.0, offsetX / 68.0))
                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        onTogglePin()
                        closeRow()
                    } label: {
                        ZStack {
                            Capsule(style: .continuous)
                                .fill(Color(hex: "#FF9500"))
                            Image(systemName: isPinned ? "pin.slash.fill" : "pin.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                                .scaleEffect(0.75 + 0.25 * progress)
                        }
                        .frame(width: revealW, height: 36)
                        .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .accessibilityLabel(isPinned ? "Unpin Document" : "Pin Document")
                    .opacity(Double(min(1.0, offsetX / 24.0)))

                    Spacer(minLength: 0)
                }
                .padding(.leading, 2)
            }

            // 2. Swipe Left Reveal: Blue Share Circle (`#007AFF`) + Expanding Red Delete Pill (`#FF3B30`, `v4_03.png`)
            if offsetX < -1.5 {
                let pullLeft = abs(offsetX)
                let deepDeleteArmed = offsetX <= CurioTrackpadSwipeManager.leftFullDeleteThreshold
                let shareWidth: CGFloat = deepDeleteArmed ? 0 : 36
                let gapSpacing: CGFloat = deepDeleteArmed ? 0 : 8
                let redWidth = max(42, pullLeft - shareWidth - gapSpacing - 10)

                HStack(spacing: gapSpacing) {
                    Spacer(minLength: 0)

                    if !deepDeleteArmed {
                        Button {
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            let anchor = shareAnchorBox.view
                            onShare(anchor)
                            closeRow()
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(Color(hex: "#007AFF"))
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .offset(y: -0.5)
                            }
                            .frame(width: 36, height: 36)
                            .background(CurioShareAnchorView(box: shareAnchorBox))
                            .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                        .help("Share Document")
                        .accessibilityLabel("Share Document")
                        .transition(.scale.combined(with: .opacity))
                    }

                    Button {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        closeRow()
                        onDelete()
                    } label: {
                        ZStack {
                            Capsule(style: .continuous)
                                .fill(Color(hex: "#FF3B30"))
                            Image(systemName: "trash.fill")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .frame(width: redWidth, height: 36)
                        .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .help("Delete Document")
                    .accessibilityLabel("Delete Document")
                }
                .padding(.trailing, 2)
                .opacity(Double(min(1.0, pullLeft / 24.0)))
                .animation(.spring(response: 0.24, dampingFraction: 0.85), value: deepDeleteArmed)
            }

            // 3. Foreground Card Content (1:1 Direct Manipulation Transform)
            content()
                .offset(x: offsetX)
                .background(
                    CurioSwipeRowProbe(
                        rowID: rowID,
                        isEnabled: isEnabled,
                        getOffset: { offsetX },
                        setOffsetImmediate: { liveX in
                            var tx = Transaction()
                            tx.disablesAnimations = true
                            withTransaction(tx) {
                                offsetX = liveX
                            }
                        },
                        commitRelease: { finalX, velocityX in
                            handleRelease(finalOffset: finalX, velocityX: velocityX)
                        },
                        closeAnimated: {
                            closeRow(notifyManager: false)
                        }
                    )
                )
        }
        .onChange(of: isEnabled) { _, enabled in
            if !enabled && offsetX != 0 {
                closeRow()
            }
        }
    }

    private func closeRow(notifyManager: Bool = true) {
        withAnimation(snapSpring) {
            offsetX = 0
        }
        if notifyManager {
            CurioTrackpadSwipeManager.shared.markRowClosed(rowID)
        }
    }

    private func handleRelease(finalOffset: CGFloat, velocityX: CGFloat) {
        // Momentum projection: project resting endpoint along finger trajectory
        let projected = finalOffset + velocityX * 0.20

        if finalOffset <= CurioTrackpadSwipeManager.leftFullDeleteThreshold
            || (projected <= -235 && finalOffset <= -132) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(snapSpring) {
                offsetX = -320
            }
            CurioTrackpadSwipeManager.shared.markRowClosed(rowID)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                offsetX = 0
                onDelete()
            }
            return
        }

        if projected <= -56 {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(snapSpring) {
                offsetX = CurioTrackpadSwipeManager.leftRevealSnap
            }
            CurioTrackpadSwipeManager.shared.markRowOpened(rowID)
            return
        }

        if finalOffset >= CurioTrackpadSwipeManager.rightFullPinThreshold
            || (projected >= 175 && finalOffset >= 76) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            onTogglePin()
            closeRow()
            return
        }

        if projected >= 44 {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(snapSpring) {
                offsetX = CurioTrackpadSwipeManager.rightRevealSnap
            }
            CurioTrackpadSwipeManager.shared.markRowOpened(rowID)
            return
        }

        closeRow()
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
        textView.font = .monospacedSystemFont(ofSize: 12.5, weight: .regular)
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
