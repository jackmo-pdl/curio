import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

// MARK: - Collections Database Swatches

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
        "fork.knife",
        "gift",
        "flame",
        "cup.and.saucer",
        "sparkles",
        "airplane",
        "mappin.and.ellipse",
        "clock.arrow.circlepath",
        "opticaldisc",
        "film",
        "gamecontroller",
        "creditcard",
        "shippingbox",
        "key",
        "person.crop.circle",
        "book.closed",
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
        case "fork.knife": return "Dining & Places"
        case "gift": return "Wishlist & Gifts"
        case "flame": return "Recipes & Cooking"
        case "cup.and.saucer": return "Coffee & Tasting"
        case "sparkles": return "Grails & Collectibles"
        case "airplane": return "Trips & Travel"
        case "mappin.and.ellipse": return "Map Pin"
        case "clock.arrow.circlepath": return "Subscriptions"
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
    /// Unified top bar height (`64pt`, vertical centerline `32pt`, `14pt` top/bottom margin around `36pt` controls)
    /// so window traffic lights, `36pt` circular buttons, shared action capsules, and the Search pill align with generous top breathing room.
    public static let height: CGFloat = 64
    /// Uniform height (`36pt`) for all circular toolbar buttons, shared icon capsules, text pills, and the Search bar (`8pt` top/bottom margin).
    public static let controlHeight: CGFloat = 36
    /// Uniform SF Symbol point size (`13pt` at `.large` symbol scale) inside `36pt` Liquid Glass toolbar and modal-header circles and capsules, matching Apple Notes `@2x` glyph geometry pixel-for-pixel.
    public static let iconFontSize: CGFloat = 13
    /// Uniform SF Symbol weight (`.medium`) matching Apple Notes' Liquid Glass toolbar symbols across macOS.
    public static let iconFontWeight: Font.Weight = .medium
    /// Uniform SF Symbol scale (`.large`) paired with `13pt .medium` to match Apple Notes' native toolbar proportions.
    public static let iconImageScale: Image.Scale = .large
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

/// Uniform macOS toolbar and modal-header SF Symbol (`13pt medium`, large scale) matching Apple Notes' Liquid Glass toolbar icons while preserving smooth symbol-replace micro-animations.
public struct CurioMacToolbarIcon: View {
    public let systemName: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ systemName: String) {
        self.systemName = systemName
    }

    public var body: some View {
        Image(systemName: systemName)
            .font(.system(size: CurioTopBarMetrics.iconFontSize, weight: CurioTopBarMetrics.iconFontWeight))
            .imageScale(CurioTopBarMetrics.iconImageScale)
            .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
    }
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
    /// Critically damped house spring (`damping = 1.0`, `response ≈ 0.18s`) — swift, crisp settle, zero overshoot.
    public static let fluidSpring = Animation.spring(duration: 0.18, bounce: 0.0)
    /// Snappy micro-interaction spring for press & selection feedback.
    public static let microSpring = Animation.spring(duration: 0.15, bounce: 0.0)
    /// Immediate tactile press spring (`0.13s`) for button clicks, pills, and card presses.
    public static let pressSpring = Animation.spring(duration: 0.13, bounce: 0.0)
    /// Swift, seamless ease-out curve for pointer hover illumination (`130ms`).
    public static let hoverAnimation = Animation.easeOut(duration: 0.13)
    /// Soft exhale curve when dismissing a tracked menu or hover highlight (`170ms`).
    public static let hoverReleaseAnimation = Animation.easeOut(duration: 0.17)
    /// Origin-aware soft bloom spring for popovers and anchored floating menus.
    public static let popoverSpring = Animation.spring(duration: 0.19, bounce: 0.0)
    /// Swift, seamless spring for opening collections, switching view modes, and opening documents.
    public static let pageSpring = Animation.spring(duration: 0.17, bounce: 0.0)
    /// Balanced state-change spring for inline editing, disclosure trees, subpages, and toasts.
    public static let stateSpring = Animation.spring(duration: 0.18, bounce: 0.0)
    /// Subtle momentum spring reserved for drag & sheet transitions.
    public static let momentumSpring = Animation.spring(duration: 0.30, bounce: 0.10)
    /// Velocity-preserving interactive spring (`response = 0.26s`, under 300ms, zero overshoot) so gallery/collection cards
    /// glide smoothly along 2D trajectories into new column slots during continuous live window or split-divider resizing.
    public static let cardReflowSpring = Animation.interactiveSpring(response: 0.26, dampingFraction: 0.90, blendDuration: 0.08)
    /// Fluid Liquid Glass spring for morphing toolbar pills (`Search` capsule ↔ circle) and smooth control transitions.
    public static let liquidGlassToolbarSpring = Animation.interactiveSpring(response: 0.20, dampingFraction: 0.90, blendDuration: 0.08)
    /// High-response Liquid Glass tracking spring that gives `[Edit]`, `[Share ⋯]`, and `[Search]` silky physical continuity
    /// as the right pane changes width without lagging behind live window edges.
    public static let liquidGlassTrackingSpring = Animation.interactiveSpring(response: 0.17, dampingFraction: 0.92, blendDuration: 0.06)

    public static func perform(reduceMotion: Bool, momentum: Bool = false, _ updates: () -> Void) {
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.14), updates)
        } else {
            withAnimation(momentum ? momentumSpring : fluidSpring, updates)
        }
    }

    public static func performPageTransition(reduceMotion: Bool, _ updates: () -> Void) {
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.14), updates)
        } else {
            withAnimation(pageSpring, updates)
        }
    }

    public static func performStateChange(reduceMotion: Bool, _ updates: () -> Void) {
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.14), updates)
        } else {
            withAnimation(stateSpring, updates)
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

    /// Crisp, physical Apple boundary bounce spring (`response: 0.30s, dampingFraction: 0.68`)
    /// when releasing a tab/column separator after pulling past its minimum or maximum stop.
    public static let separatorBounceSpring = Animation.spring(response: 0.30, dampingFraction: 0.68, blendDuration: 0.06)

    public static func performSeparatorBounce(reduceMotion: Bool, _ updates: () -> Void) {
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.14), updates)
        } else {
            withAnimation(separatorBounceSpring, updates)
        }
    }
}

// MARK: - Content Layer vs. Functional Liquid Glass Layer (Apple HIG: Materials)

/// Content-layer grouped card surface modeled after Collections Database's clean rounded cards,
/// using semantic elevated surfaces (zero glass-on-glass blur stacking) and concentric curvature.
public struct CurioGroupedCardModifier: ViewModifier {
    public var cornerRadius: CGFloat
    public var isSelected: Bool
    public var isHovered: Bool
    public var accentColor: Color
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    public init(
        cornerRadius: CGFloat = CurioConcentricMetrics.cardRadius,
        isSelected: Bool = false,
        isHovered: Bool = false,
        accentColor: Color = .accentColor
    ) {
        self.cornerRadius = cornerRadius
        self.isSelected = isSelected
        self.isHovered = isHovered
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
            if isHovered {
                return colorScheme == .dark
                    ? Color(red: 0.168, green: 0.175, blue: 0.204)
                    : Color(red: 0.986, green: 0.989, blue: 0.997)
            }
            if colorScheme == .dark {
                return Color(red: 0.145, green: 0.150, blue: 0.176)
            } else {
                return Color.white
            }
        }()

        let borderOpacity: Double = {
            if isSelected { return colorScheme == .dark ? 0.18 : 0.125 }
            if isHovered { return colorScheme == .dark ? 0.145 : 0.095 }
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
                color: Color.black.opacity(colorScheme == .dark ? (isHovered ? 0.25 : 0.20) : (isHovered ? 0.052 : 0.032)),
                radius: isHovered ? 6 : 4,
                x: 0,
                y: isHovered ? 2.2 : 1.5
            )
            .animation(CurioMotion.hoverAnimation, value: isHovered)
            .animation(CurioMotion.hoverAnimation, value: isSelected)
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
                .padding(.horizontal, 6)
                .padding(.vertical, 8)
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
struct CurioStaticSnapshotModeKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

public extension EnvironmentValues {
    var curioStaticSnapshotMode: Bool {
        get { self[CurioStaticSnapshotModeKey.self] }
        set { self[CurioStaticSnapshotModeKey.self] = newValue }
    }
}

struct CurioLiquidGlassCircleModifier: ViewModifier {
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
                .overlay(Circle().strokeBorder(colorScheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.08), lineWidth: 0.75))
        }
    }
}

struct CurioLiquidGlassCapsuleModifier: ViewModifier {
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
                .overlay(Capsule().strokeBorder(colorScheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.08), lineWidth: 0.75))
        }
    }
}

struct CurioModalCircleButtonStyle: ButtonStyle {
    var prominent: Bool
    var diameter: CGFloat
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        let hoverActive = isHovered && isEnabled
        let base = ZStack {
            if prominent {
                Circle()
                    .fill(Color.accentColor)
                    .brightness(configuration.isPressed ? -0.06 : (hoverActive ? 0.04 : 0))
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
                    )
                    .shadow(color: Color.black.opacity(hoverActive ? 0.18 : 0.14), radius: hoverActive ? 4.5 : 3.5, x: 0, y: 1)
            } else {
                Circle()
                    .fill(Color.primary.opacity(hoverActive ? (colorScheme == .dark ? 0.105 : 0.062) : 0))
                    .padding(2.5)
            }

            configuration.label
                .foregroundStyle(prominent ? Color.white : Color.primary.opacity(isEnabled ? 1.0 : 0.38))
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
        .scaleEffect(configuration.isPressed && !reduceMotion ? 0.955 : 1.0)
        .opacity(isEnabled ? 1.0 : 0.42)
        .animation(
            reduceMotion ? .linear(duration: 0.08) : CurioMotion.pressSpring,
            value: configuration.isPressed
        )
        .animation(CurioMotion.hoverAnimation, value: isHovered)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

struct CurioSnapshotGlassButtonStyle: ButtonStyle {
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
        let fg: Color = prominent ? .white : .primary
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
                .frame(width: CurioTopBarMetrics.controlHeight, height: CurioTopBarMetrics.controlHeight)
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

struct CurioGlassButtonModifier: ViewModifier {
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
        } else if reduceTransparency || staticSnapshotMode {
            content
                .buttonStyle(CurioSnapshotGlassButtonStyle(prominent: prominent, isCircle: false))
        } else if #available(macOS 26.0, *) {
            if prominent {
                content
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(shape)
            } else {
                content
                    .buttonStyle(.glass)
                    .buttonBorderShape(shape)
            }
        } else {
            if prominent {
                content
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(shape)
            } else {
                content
                    .buttonStyle(.bordered)
                    .buttonBorderShape(shape)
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
                        colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.08),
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
        isHovered: Bool = false,
        accentColor: Color = .accentColor
    ) -> some View {
        modifier(
            CurioGroupedCardModifier(
                cornerRadius: cornerRadius,
                isSelected: isSelected,
                isHovered: isHovered,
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

struct CurioGlassMorphIDModifier<ID: Hashable & Sendable>: ViewModifier {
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

struct CurioLiquidGlassGlideModifier: ViewModifier {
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

/// Deterministic, O(N) SwiftUI `Layout` for collection & gallery cards with shortest-column masonry packing
/// and hysteresis-stabilized column thresholds.
/// Replaces `LazyVGrid` so every card retains direct identity, fits strictly within `bounds.width` (zero horizontal overflow),
/// and springs cleanly along a smooth 2D trajectory whenever the gallery transitions between full-width and split-detail views.
public struct CurioFluidCardGridLayout: Layout {
    public var columnCount: Int
    private var columnProgress: CGFloat
    public var horizontalSpacing: CGFloat
    public var verticalSpacing: CGFloat
    public var usesMasonryPlacement: Bool

    public var animatableData: CGFloat {
        get { columnProgress }
        set { columnProgress = max(1.0, newValue) }
    }

    public init(
        columnCount: Int,
        columnProgress: CGFloat? = nil,
        horizontalSpacing: CGFloat = 12,
        verticalSpacing: CGFloat = 12,
        usesMasonryPlacement: Bool = true
    ) {
        let clampedCols = max(1, columnCount)
        self.columnCount = clampedCols
        self.columnProgress = max(1.0, columnProgress ?? CGFloat(clampedCols))
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
        self.usesMasonryPlacement = usesMasonryPlacement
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

    private func computeGridGeometry(
        in bounds: CGRect,
        columns rawCols: Int,
        subviews: Subviews,
        includeFrames: Bool
    ) -> (frames: [CGRect], totalHeight: CGFloat) {
        let count = subviews.count
        guard count > 0 else { return ([], 0) }

        let cols = max(1, rawCols)
        let cardWidth = max(1, (bounds.width - CGFloat(cols - 1) * horizontalSpacing) / CGFloat(cols))
        var frames: [CGRect] = includeFrames ? [] : []
        if includeFrames {
            frames.reserveCapacity(count)
        }

        if usesMasonryPlacement && cols > 1 {
            var columnHeights = Array(repeating: CGFloat(0), count: cols)
            var columnHasItems = Array(repeating: false, count: cols)
            for i in 0..<count {
                let sz = subviews[i].sizeThatFits(ProposedViewSize(width: cardWidth, height: nil))
                var targetCol = 0
                for c in 1..<cols where columnHeights[c] + 0.5 < columnHeights[targetCol] {
                    targetCol = c
                }
                let localY = columnHasItems[targetCol]
                    ? (columnHeights[targetCol] + verticalSpacing)
                    : columnHeights[targetCol]
                if includeFrames {
                    let x = bounds.minX + CGFloat(targetCol) * (cardWidth + horizontalSpacing)
                    frames.append(CGRect(x: x, y: bounds.minY + localY, width: cardWidth, height: sz.height))
                }
                columnHeights[targetCol] = localY + sz.height
                columnHasItems[targetCol] = true
            }
            return (frames, columnHeights.max() ?? 0)
        }

        var currentLocalY: CGFloat = 0
        var index = 0
        while index < count {
            let rowEnd = min(count, index + cols)
            var rowHeight: CGFloat = 0
            for i in index..<rowEnd {
                let sz = subviews[i].sizeThatFits(ProposedViewSize(width: cardWidth, height: nil))
                rowHeight = max(rowHeight, sz.height)
            }
            if includeFrames {
                let y = bounds.minY + currentLocalY
                for i in index..<rowEnd {
                    let col = i - index
                    let x = bounds.minX + CGFloat(col) * (cardWidth + horizontalSpacing)
                    frames.append(CGRect(x: x, y: y, width: cardWidth, height: rowHeight))
                }
            }
            currentLocalY += rowHeight
            if rowEnd < count {
                currentLocalY += verticalSpacing
            }
            index = rowEnd
        }
        return (frames, currentLocalY)
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let count = subviews.count
        let totalWidth = max(1, proposal.width ?? 360)
        guard count > 0 else {
            return CGSize(width: totalWidth, height: 0)
        }

        let probeBounds = CGRect(x: 0, y: 0, width: totalWidth, height: 0)
        let clampedP = max(1.0, columnProgress)
        let lowCols = max(1, Int(floor(clampedP)))
        let highCols = max(lowCols, Int(ceil(clampedP)))
        let t = clampedP - CGFloat(lowCols)

        if lowCols == highCols || t <= 0.001 || t >= 0.999 {
            let settledCols = (t >= 0.999) ? highCols : lowCols
            let (_, height) = computeGridGeometry(
                in: probeBounds,
                columns: settledCols,
                subviews: subviews,
                includeFrames: false
            )
            return CGSize(width: totalWidth, height: height)
        }

        let (_, lowHeight) = computeGridGeometry(
            in: probeBounds,
            columns: lowCols,
            subviews: subviews,
            includeFrames: false
        )
        let (_, highHeight) = computeGridGeometry(
            in: probeBounds,
            columns: highCols,
            subviews: subviews,
            includeFrames: false
        )
        let blendedHeight = lowHeight + (highHeight - lowHeight) * t
        return CGSize(width: totalWidth, height: blendedHeight)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let count = subviews.count
        guard count > 0 else { return }

        let clampedP = max(1.0, columnProgress)
        let lowCols = max(1, Int(floor(clampedP)))
        let highCols = max(lowCols, Int(ceil(clampedP)))
        let t = clampedP - CGFloat(lowCols)

        if lowCols == highCols || t <= 0.001 || t >= 0.999 {
            let settledCols = (t >= 0.999) ? highCols : lowCols
            let (frames, _) = computeGridGeometry(
                in: bounds,
                columns: settledCols,
                subviews: subviews,
                includeFrames: true
            )
            for i in 0..<frames.count {
                let f = frames[i]
                subviews[i].place(
                    at: f.origin,
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: f.width, height: f.height)
                )
            }
            return
        }

        let (lowFrames, _) = computeGridGeometry(
            in: bounds,
            columns: lowCols,
            subviews: subviews,
            includeFrames: true
        )
        let (highFrames, _) = computeGridGeometry(
            in: bounds,
            columns: highCols,
            subviews: subviews,
            includeFrames: true
        )

        for i in 0..<count {
            let lf = lowFrames[i]
            let hf = highFrames[i]
            let x = lf.minX + (hf.minX - lf.minX) * t
            let y = lf.minY + (hf.minY - lf.minY) * t
            let w = max(1, lf.width + (hf.width - lf.width) * t)
            let h = max(1, lf.height + (hf.height - lf.height) * t)
            subviews[i].place(
                at: CGPoint(x: x, y: y),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: w, height: h)
            )
        }
    }
}

/// Hosts `CurioFluidCardGridLayout` so cards retain structural identity and reposition along a smooth 2D spring curve
/// without ever overflowing horizontally when resizing the window or opening the side-by-side Document Detail pane.
public struct CurioAdaptiveCardsGridHost<Cards: View>: View {
    public let minCardWidth: CGFloat
    public let minColumns: Int
    public let maxColumns: Int
    public let spacing: CGFloat
    public let availableWidth: CGFloat?
    public let usesMasonryPlacement: Bool
    private let cards: () -> Cards

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var columnCount: Int
    @State private var hasInitializedColumns: Bool

    private let liveResizeHysteresis: CGFloat = 14

    public init(
        minCardWidth: CGFloat = 154,
        minColumns: Int = 2,
        maxColumns: Int = 6,
        spacing: CGFloat = 12,
        availableWidth: CGFloat? = nil,
        usesMasonryPlacement: Bool = true,
        @ViewBuilder cards: @escaping () -> Cards
    ) {
        self.minCardWidth = minCardWidth
        self.minColumns = minColumns
        self.maxColumns = maxColumns
        self.spacing = spacing
        self.availableWidth = availableWidth
        self.usesMasonryPlacement = usesMasonryPlacement
        self.cards = cards

        if let availableWidth, availableWidth > 10 {
            let initialCols = CurioFluidCardGridLayout.resolvedColumnCount(
                for: availableWidth,
                currentCount: nil,
                minCardWidth: minCardWidth,
                minColumns: minColumns,
                maxColumns: maxColumns,
                spacing: spacing
            )
            _columnCount = State(initialValue: initialCols)
            _hasInitializedColumns = State(initialValue: true)
        } else {
            _columnCount = State(initialValue: max(minColumns, min(maxColumns, 3)))
            _hasInitializedColumns = State(initialValue: false)
        }
    }

    private var activeColumnCount: Int {
        if !hasInitializedColumns, let explicitW = availableWidth, explicitW > 10 {
            return CurioFluidCardGridLayout.resolvedColumnCount(
                for: explicitW,
                currentCount: nil,
                minCardWidth: minCardWidth,
                minColumns: minColumns,
                maxColumns: maxColumns,
                spacing: spacing
            )
        }
        return max(minColumns, min(maxColumns, columnCount))
    }

    public var body: some View {
        let fixedWidth = availableWidth
        let resolvedCols = activeColumnCount

        CurioFluidCardGridLayout(
            columnCount: resolvedCols,
            columnProgress: CGFloat(resolvedCols),
            horizontalSpacing: spacing,
            verticalSpacing: spacing,
            usesMasonryPlacement: usesMasonryPlacement
        ) {
            cards()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(reduceMotion ? nil : CurioMotion.cardReflowSpring, value: resolvedCols)
        .onGeometryChange(for: Int.self) { proxy in
            Int(max(1, fixedWidth ?? proxy.size.width).rounded())
        } action: { roundedWidth in
            let liveWidth = CGFloat(roundedWidth)
            guard liveWidth > 10 else { return }

            if !hasInitializedColumns {
                let initialCols = CurioFluidCardGridLayout.resolvedColumnCount(
                    for: liveWidth,
                    currentCount: nil,
                    minCardWidth: minCardWidth,
                    minColumns: minColumns,
                    maxColumns: maxColumns,
                    spacing: spacing
                )
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    hasInitializedColumns = true
                    columnCount = initialCols
                }
                return
            }

            let clampedCurrent = max(minColumns, min(maxColumns, columnCount))
            let nextCols = CurioFluidCardGridLayout.resolvedColumnCount(
                for: liveWidth,
                currentCount: clampedCurrent,
                minCardWidth: minCardWidth,
                minColumns: minColumns,
                maxColumns: maxColumns,
                spacing: spacing,
                hysteresis: liveResizeHysteresis
            )
            guard nextCols != columnCount else { return }

            if reduceMotion {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    columnCount = nextCols
                }
            } else {
                var tx = Transaction(animation: CurioMotion.cardReflowSpring)
                tx.disablesAnimations = false
                tx.isContinuous = true
                withTransaction(tx) {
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
            CurioKeyboardFocusCoordinator.shared.installIfNeeded()
            CurioKeyboardFocusCoordinator.shared.scheduleClearNonTextButtonFocus(in: window)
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
            let isRTL = (win.windowTitlebarLayoutDirection == .rightToLeft) || (NSApp.userInterfaceLayoutDirection == .rightToLeft)
            let containerWidth: CGFloat = 90
            let containerOriginX: CGFloat = isRTL ? max(0, themeFrame.bounds.width - containerWidth) : 0
            let targetContainerRect = NSRect(
                x: containerOriginX,
                y: themeFrame.bounds.height - targetBarH,
                width: containerWidth,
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
            let btnW = closeBtn.frame.width
            let targetY = ((targetBarH - btnH) * 0.5).rounded()
            let xs: [(NSButton, CGFloat)] = isRTL
                ? [
                    (closeBtn, containerWidth - CurioTopBarMetrics.trafficLightsLeadingX - btnW),
                    (minBtn, containerWidth - (CurioTopBarMetrics.trafficLightsLeadingX + 23) - btnW),
                    (zoomBtn, containerWidth - (CurioTopBarMetrics.trafficLightsLeadingX + 46) - btnW)
                ]
                : [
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
