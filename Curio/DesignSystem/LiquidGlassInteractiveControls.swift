import AppKit
import SwiftUI

// MARK: - Blur-Bridged Page & Subpage Transitions + Origin-Aware Popover Container

struct CurioBlurSettleModifier: ViewModifier {
    var opacity: Double
    var scale: CGFloat
    var yOffset: CGFloat
    var blurRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .opacity(opacity)
            .scaleEffect(scale)
            .offset(y: yOffset)
            .blur(radius: blurRadius)
    }
}

struct CurioHorizontalSlideBlurModifier: ViewModifier {
    var opacity: Double
    var xOffset: CGFloat
    var blurRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .opacity(opacity)
            .offset(x: xOffset)
            .blur(radius: blurRadius)
    }
}

public extension AnyTransition {
    /// Swift, GPU-composited cross-dissolve (`0pt` offscreen blur) so opening collections,
    /// switching view modes, or opening documents reacts immediately and seamlessly at 120Hz.
    static func curioPageDissolve(reduceMotion: Bool) -> AnyTransition {
        if reduceMotion {
            return .opacity
        }
        return .asymmetric(
            insertion: .modifier(
                active: CurioBlurSettleModifier(opacity: 0, scale: 0.996, yOffset: 0, blurRadius: 0),
                identity: CurioBlurSettleModifier(opacity: 1, scale: 1.0, yOffset: 0, blurRadius: 0)
            ),
            removal: .modifier(
                active: CurioBlurSettleModifier(opacity: 0, scale: 0.998, yOffset: 0, blurRadius: 0),
                identity: CurioBlurSettleModifier(opacity: 1, scale: 1.0, yOffset: 0, blurRadius: 0)
            )
        )
    }

    /// Directional Apple navigation push/pop transition for modal subpages (`Fields` ↔ `Edit field`, `Settings` ↔ subpages).
    static func curioSubpagePush(isForward: Bool, reduceMotion: Bool) -> AnyTransition {
        if reduceMotion {
            return .opacity
        }
        let enterX: CGFloat = isForward ? 14 : -14
        let exitX: CGFloat = isForward ? -12 : 12
        return .asymmetric(
            insertion: .modifier(
                active: CurioHorizontalSlideBlurModifier(opacity: 0, xOffset: enterX, blurRadius: 0),
                identity: CurioHorizontalSlideBlurModifier(opacity: 1, xOffset: 0, blurRadius: 0)
            ),
            removal: .modifier(
                active: CurioHorizontalSlideBlurModifier(opacity: 0, xOffset: exitX, blurRadius: 0),
                identity: CurioHorizontalSlideBlurModifier(opacity: 1, xOffset: 0, blurRadius: 0)
            )
        )
    }
}

/// Origin-aware entrance wrapper for SwiftUI `.popover` contents:
/// gently blooms from `scale(0.972)` + `opacity(0)` anchored toward the trigger edge.
public struct CurioFluidPopoverContainer<Content: View>: View {
    public var anchor: UnitPoint
    private let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.curioStaticSnapshotMode) private var staticSnapshotMode
    @State private var isPresentedVisually: Bool = false

    public init(anchor: UnitPoint = .top, @ViewBuilder content: () -> Content) {
        self.anchor = anchor
        self.content = content()
    }

    public var body: some View {
        let ready = isPresentedVisually || staticSnapshotMode
        content
            .opacity(ready ? 1.0 : 0.0)
            .scaleEffect(ready || reduceMotion ? 1.0 : 0.972, anchor: anchor)
            .offset(y: ready || reduceMotion ? 0 : (anchor.y <= 0.5 ? -2 : 2))
            .onAppear {
                guard !staticSnapshotMode else {
                    isPresentedVisually = true
                    return
                }
                if reduceMotion {
                    withAnimation(.easeOut(duration: 0.12)) {
                        isPresentedVisually = true
                    }
                } else {
                    withAnimation(CurioMotion.popoverSpring) {
                        isPresentedVisually = true
                    }
                }
            }
    }
}

// MARK: - AppKit Menu Lifecycle Probe (Smooth Press & Active State for SwiftUI `Menu` / Ellipsis Controls)

/// Observes `NSPopUpButton.willPopUpNotification` and `NSMenu.didEndTrackingNotification` for the co-located
/// AppKit popup button backing a SwiftUI `Menu`, giving `[⋯]` and toolbar menus tactile press feedback,
/// a soft luminous active highlight while the menu is open, and a gradual exhale when dismissed.
public struct CurioMenuTrackingProbe: NSViewRepresentable {
    @Binding public var isMenuOpen: Bool
    @Binding public var pressBounceActive: Bool
    public var isHovered: Binding<Bool>?

    public init(
        isMenuOpen: Binding<Bool>,
        pressBounceActive: Binding<Bool>,
        isHovered: Binding<Bool>? = nil
    ) {
        self._isMenuOpen = isMenuOpen
        self._pressBounceActive = pressBounceActive
        self.isHovered = isHovered
    }

    public final class ProbeNSView: NSView {
        var onMenuOpenChanged: ((Bool) -> Void)?
        var onPressPulse: (() -> Void)?
        var onHoverChanged: ((Bool) -> Void)?
        var tracksHoverInBounds: Bool = false
        private var isTrackingOurMenu: Bool = false
        private var hoverTrackingArea: NSTrackingArea?
        private var activeHoverMonitor: Any?
        private(set) var isPointerInsideBounds: Bool = false

        public override func hitTest(_ point: NSPoint) -> NSView? { nil }

        public override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let hoverTrackingArea {
                removeTrackingArea(hoverTrackingArea)
                self.hoverTrackingArea = nil
            }
            guard tracksHoverInBounds else { return }
            let area = NSTrackingArea(
                rect: bounds,
                options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
            addTrackingArea(area)
            hoverTrackingArea = area
        }

        public override func setFrameSize(_ newSize: NSSize) {
            super.setFrameSize(newSize)
            if tracksHoverInBounds && isPointerInsideBounds {
                refreshHoverFromWindowMouseLocation()
            }
        }

        public override func mouseEntered(with event: NSEvent) {
            super.mouseEntered(with: event)
            if tracksHoverInBounds {
                refreshHoverFromWindowMouseLocation()
            }
        }

        public override func mouseMoved(with event: NSEvent) {
            super.mouseMoved(with: event)
            if tracksHoverInBounds {
                refreshHoverFromWindowMouseLocation()
            }
        }

        public override func mouseExited(with event: NSEvent) {
            super.mouseExited(with: event)
            if tracksHoverInBounds {
                refreshHoverFromWindowMouseLocation()
            }
        }

        public override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard window != nil else {
                setPointerInsideBounds(false)
                return
            }
            let center = NotificationCenter.default
            center.addObserver(
                self,
                selector: #selector(handleWillPopUp(_:)),
                name: NSPopUpButton.willPopUpNotification,
                object: nil
            )
            center.addObserver(
                self,
                selector: #selector(handleDidEndTracking(_:)),
                name: NSMenu.didEndTrackingNotification,
                object: nil
            )
        }

        private func refreshHoverFromWindowMouseLocation() {
            guard tracksHoverInBounds,
                  let win = window,
                  !isHiddenOrHasHiddenAncestor,
                  bounds.width > 0,
                  bounds.height > 0 else {
                setPointerInsideBounds(false)
                return
            }
            let pointInWin = win.mouseLocationOutsideOfEventStream
            let localPoint = convert(pointInWin, from: nil)
            setPointerInsideBounds(bounds.contains(localPoint))
        }

        private func setPointerInsideBounds(_ inside: Bool) {
            if inside {
                installActiveHoverMonitorIfNeeded()
            } else {
                removeActiveHoverMonitor()
            }
            guard isPointerInsideBounds != inside else { return }
            isPointerInsideBounds = inside
            onHoverChanged?(inside)
        }

        private func installActiveHoverMonitorIfNeeded() {
            guard activeHoverMonitor == nil else { return }
            activeHoverMonitor = NSEvent.addLocalMonitorForEvents(
                matching: [.mouseMoved, .leftMouseDragged, .leftMouseDown, .rightMouseDown]
            ) { [weak self] event in
                self?.refreshHoverFromWindowMouseLocation()
                return event
            }
        }

        private func removeActiveHoverMonitor() {
            if let activeHoverMonitor {
                NSEvent.removeMonitor(activeHoverMonitor)
                self.activeHoverMonitor = nil
            }
        }

        fileprivate func tearDown() {
            NotificationCenter.default.removeObserver(self)
            removeActiveHoverMonitor()
            if isPointerInsideBounds {
                isPointerInsideBounds = false
                onHoverChanged?(false)
            }
            if isTrackingOurMenu {
                isTrackingOurMenu = false
                onMenuOpenChanged?(false)
            }
        }

        @objc private func handleWillPopUp(_ notification: Notification) {
            guard let popupView = notification.object as? NSView,
                  let win = window,
                  popupView.window === win else {
                return
            }
            let ourRectInWin = convert(bounds, to: nil)
            let popupRectInWin = popupView.convert(popupView.bounds, to: nil)
            let popupCenter = NSPoint(x: popupRectInWin.midX, y: popupRectInWin.midY)
            guard ourRectInWin.contains(popupCenter) else {
                return
            }
            isTrackingOurMenu = true
            onPressPulse?()
            onMenuOpenChanged?(true)
        }

        @objc private func handleDidEndTracking(_ notification: Notification) {
            if tracksHoverInBounds {
                DispatchQueue.main.async { [weak self] in
                    self?.refreshHoverFromWindowMouseLocation()
                }
            }
            guard isTrackingOurMenu else { return }
            isTrackingOurMenu = false
            onMenuOpenChanged?(false)
        }
    }

    public func makeNSView(context: Context) -> ProbeNSView {
        let view = ProbeNSView(frame: .zero)
        bindCallbacks(on: view)
        return view
    }

    public func updateNSView(_ nsView: ProbeNSView, context: Context) {
        bindCallbacks(on: nsView)
    }

    public static func dismantleNSView(_ nsView: ProbeNSView, coordinator: ()) {
        nsView.tearDown()
    }

    private func bindCallbacks(on view: ProbeNSView) {
        let shouldTrackHover = isHovered != nil
        if view.tracksHoverInBounds != shouldTrackHover {
            view.tracksHoverInBounds = shouldTrackHover
            view.updateTrackingAreas()
        }
        view.onHoverChanged = { hovering in
            guard let hoverBinding = isHovered else { return }
            if hoverBinding.wrappedValue != hovering {
                hoverBinding.wrappedValue = hovering
            }
        }
        view.onMenuOpenChanged = { open in
            if isMenuOpen != open {
                withAnimation(open ? CurioMotion.pressSpring : CurioMotion.hoverReleaseAnimation) {
                    isMenuOpen = open
                }
            }
        }
        view.onPressPulse = {
            withAnimation(CurioMotion.pressSpring) {
                pressBounceActive = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.13) {
                withAnimation(CurioMotion.fluidSpring) {
                    pressBounceActive = false
                }
            }
        }
    }
}

// MARK: - Interactive Row & Sidebar Button Styles (Gradual Hover Illumination + Soft Tactile Click)

/// Smooth hover and tactile press style for grouped form rows, settings rows, schema rows, and filter list buttons.
public struct CurioInteractiveRowButtonStyle: ButtonStyle {
    public var cornerRadius: CGFloat
    public var horizontalInset: CGFloat
    public var verticalInset: CGFloat
    public var pressScale: CGFloat

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    public init(
        cornerRadius: CGFloat = 0,
        horizontalInset: CGFloat = 0,
        verticalInset: CGFloat = 0,
        pressScale: CGFloat = 0.992
    ) {
        self.cornerRadius = cornerRadius
        self.horizontalInset = horizontalInset
        self.verticalInset = verticalInset
        self.pressScale = pressScale
    }

    public func makeBody(configuration: Configuration) -> some View {
        let isDark = colorScheme == .dark
        let fillOpacity: Double = {
            guard isEnabled else { return 0 }
            if configuration.isPressed {
                return isDark ? 0.095 : 0.058
            }
            if isHovered {
                return isDark ? 0.055 : 0.032
            }
            return 0
        }()

        configuration.label
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.primary.opacity(isEnabled ? max(0.001, fillOpacity) : 0))
                    .padding(.horizontal, horizontalInset)
                    .padding(.vertical, verticalInset)
            }
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .scaleEffect(configuration.isPressed && !reduceMotion ? pressScale : 1.0)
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

/// Smooth hover, selection crossfade, and gentle tactile press style for sidebar items (`Collections`, `All Pinned`, `Web Clips`, and quick-doc rows).
public struct CurioSidebarRowButtonStyle: ButtonStyle {
    public var isSelected: Bool
    public var isWindowActive: Bool
    public var cornerRadius: CGFloat
    public var usesSubtleActiveSelection: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    public init(
        isSelected: Bool,
        isWindowActive: Bool = true,
        cornerRadius: CGFloat = 9,
        usesSubtleActiveSelection: Bool = false
    ) {
        self.isSelected = isSelected
        self.isWindowActive = isWindowActive
        self.cornerRadius = cornerRadius
        self.usesSubtleActiveSelection = usesSubtleActiveSelection
    }

    public func makeBody(configuration: Configuration) -> some View {
        let isDark = colorScheme == .dark
        let backgroundFill: Color = {
            if isSelected {
                if usesSubtleActiveSelection {
                    return Color.primary.opacity(isDark ? (configuration.isPressed ? 0.16 : 0.12) : (configuration.isPressed ? 0.10 : 0.07))
                }
                if isWindowActive {
                    return Color.accentColor.opacity(configuration.isPressed ? 0.88 : 1.0)
                }
                return Color.primary.opacity(isDark ? 0.14 : 0.11)
            }
            if configuration.isPressed {
                return Color.primary.opacity(isDark ? 0.105 : 0.068)
            }
            if isHovered {
                return Color.primary.opacity(isDark ? 0.068 : 0.044)
            }
            return Color.clear
        }()

        configuration.label
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(backgroundFill)
            )
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.988 : 1.0)
            .animation(
                reduceMotion ? .linear(duration: 0.08) : CurioMotion.pressSpring,
                value: configuration.isPressed
            )
            .animation(CurioMotion.hoverAnimation, value: isHovered)
            .animation(CurioMotion.hoverAnimation, value: isSelected)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

public extension View {
    func curioInteractiveRowStyle(
        cornerRadius: CGFloat = 0,
        horizontalInset: CGFloat = 0,
        verticalInset: CGFloat = 0,
        pressScale: CGFloat = 0.992
    ) -> some View {
        buttonStyle(
            CurioInteractiveRowButtonStyle(
                cornerRadius: cornerRadius,
                horizontalInset: horizontalInset,
                verticalInset: verticalInset,
                pressScale: pressScale
            )
        )
    }

    func curioSidebarRowStyle(
        isSelected: Bool,
        isWindowActive: Bool = true,
        cornerRadius: CGFloat = 9,
        usesSubtleActiveSelection: Bool = false
    ) -> some View {
        buttonStyle(
            CurioSidebarRowButtonStyle(
                isSelected: isSelected,
                isWindowActive: isWindowActive,
                cornerRadius: cornerRadius,
                usesSubtleActiveSelection: usesSubtleActiveSelection
            )
        )
    }
}

// MARK: - Toolbar Hit Targets, Liquid Glass Buttons & Ellipsis Menus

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
    public var isProminent: Bool
    public var helpText: String
    public var accessibilityTitle: String
    public let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered: Bool = false

    public init(
        systemImage: String,
        iconSize: CGFloat = CurioTopBarMetrics.iconFontSize,
        iconWeight: Font.Weight = CurioTopBarMetrics.iconFontWeight,
        isEnabled: Bool = true,
        isProminent: Bool = false,
        helpText: String,
        accessibilityTitle: String? = nil,
        action: @escaping () -> Void
    ) {
        self.systemImage = systemImage
        self.iconSize = iconSize
        self.iconWeight = iconWeight
        self.isEnabled = isEnabled
        self.isProminent = isProminent
        self.helpText = helpText
        self.accessibilityTitle = accessibilityTitle ?? helpText
        self.action = action
    }

    public var body: some View {
        let size = CurioTopBarMetrics.controlHeight
        let hoverActive = isHovered && isEnabled
        let circleContent = Button(action: action) {
            ZStack {
                if isProminent {
                    Circle()
                        .fill(Color.accentColor)
                        .brightness(hoverActive ? 0.04 : 0)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
                        )
                } else {
                    Circle()
                        .fill(Color.primary.opacity(hoverActive ? (colorScheme == .dark ? 0.105 : 0.062) : 0))
                        .padding(2.5)
                }

                Image(systemName: systemImage)
                    .font(CurioTypography.icon(size: iconSize, weight: iconWeight))
                    .imageScale(CurioTopBarMetrics.iconImageScale)
                    .foregroundStyle(
                        isProminent
                            ? Color.white.opacity(isEnabled ? 1.0 : 0.45)
                            : Color.primary.opacity(isEnabled ? 1.0 : 0.35)
                    )
                    .scaleEffect(!reduceMotion && hoverActive && !isProminent ? 1.04 : 1.0)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
        }
        .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
        .disabled(!isEnabled)
        .frame(width: size, height: size)
        .fixedSize()

        Group {
            if isProminent {
                circleContent
                    .shadow(color: Color.black.opacity(hoverActive ? 0.18 : 0.13), radius: 4, x: 0, y: 1)
            } else {
                circleContent
                    .curioLiquidGlassCircle(interactive: true)
            }
        }
        .animation(CurioMotion.hoverAnimation, value: isHovered)
        .onHover { hovering in
            isHovered = hovering
        }
        .help(helpText)
        .accessibilityLabel(accessibilityTitle)
    }
}

/// Standalone `36x36pt` circular Liquid Glass menu button matching Apple Notes' `[⋯]` button with sub-pixel icon centering,
/// smooth hover illumination, tactile press compression, and luminous active tracking while open.
public struct CurioToolbarCircleMenu<MenuContent: View>: View {
    public let systemImage: String
    public var iconSize: CGFloat
    public var iconWeight: Font.Weight
    public var helpText: String
    public var accessibilityTitle: String
    private let menuContent: () -> MenuContent

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    @State private var isMenuOpen: Bool = false
    @State private var pressBounceActive: Bool = false

    public init(
        systemImage: String = "ellipsis",
        iconSize: CGFloat = CurioTopBarMetrics.iconFontSize,
        iconWeight: Font.Weight = CurioTopBarMetrics.iconFontWeight,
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
        let fillColor: Color = {
            if isMenuOpen {
                return Color.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.14)
            }
            if isHovered {
                return Color.primary.opacity(colorScheme == .dark ? 0.105 : 0.062)
            }
            return Color.clear
        }()

        ZStack {
            Circle()
                .fill(fillColor)
                .padding(2.5)
                .allowsHitTesting(false)

            Image(systemName: systemImage)
                .font(CurioTypography.icon(size: iconSize, weight: iconWeight))
                .imageScale(CurioTopBarMetrics.iconImageScale)
                .foregroundStyle(
                    isMenuOpen
                        ? Color.accentColor
                        : Color.primary
                )
                .scaleEffect(!reduceMotion && isHovered && !isMenuOpen ? 1.04 : 1.0)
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
            .frame(width: size, height: size)
            .contentShape(Circle())
            .accessibilityLabel(accessibilityTitle)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .fixedSize()
        .curioLiquidGlassCircle(interactive: true)
        .scaleEffect(!reduceMotion && pressBounceActive ? 0.94 : 1.0)
        .background(CurioMenuTrackingProbe(isMenuOpen: $isMenuOpen, pressBounceActive: $pressBounceActive))
        .animation(CurioMotion.hoverAnimation, value: isHovered)
        .animation(CurioMotion.pressSpring, value: isMenuOpen)
        .onHover { hovering in
            isHovered = hovering
        }
        .help(helpText)
    }
}

/// Interactive `38x36pt` action button slot inside a unified Apple Notes–style Liquid Glass toolbar capsule (no vertical divider hairlines),
/// preserving independent hover illumination, tactile press compression, and optional discrete symbol bounce.
public struct CurioToolbarCapsuleActionSlot: View {
    public let systemImage: String
    public var slotWidth: CGFloat
    public var isEnabled: Bool
    public var isActive: Bool
    public var showsStatusDot: Bool
    public var rotatesWhileActive: Bool
    public var playsSymbolBounceOnTap: Bool
    public var helpText: String
    public var accessibilityTitle: String
    public let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    @State private var bounceCount: Int = 0

    public init(
        systemImage: String,
        slotWidth: CGFloat = 38,
        isEnabled: Bool = true,
        isActive: Bool = false,
        showsStatusDot: Bool = false,
        rotatesWhileActive: Bool = false,
        playsSymbolBounceOnTap: Bool = false,
        helpText: String,
        accessibilityTitle: String? = nil,
        action: @escaping () -> Void
    ) {
        self.systemImage = systemImage
        self.slotWidth = slotWidth
        self.isEnabled = isEnabled
        self.isActive = isActive
        self.showsStatusDot = showsStatusDot
        self.rotatesWhileActive = rotatesWhileActive
        self.playsSymbolBounceOnTap = playsSymbolBounceOnTap
        self.helpText = helpText
        self.accessibilityTitle = accessibilityTitle ?? helpText
        self.action = action
    }

    public var body: some View {
        let height = CurioTopBarMetrics.controlHeight
        let hoverActive = isHovered && isEnabled
        let fillColor: Color = {
            if isActive {
                return Color.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.14)
            }
            if hoverActive {
                return Color.primary.opacity(colorScheme == .dark ? 0.105 : 0.062)
            }
            return Color.clear
        }()

        Button {
            if playsSymbolBounceOnTap && !reduceMotion {
                bounceCount &+= 1
            }
            action()
        } label: {
            ZStack {
                Capsule(style: .continuous)
                    .fill(fillColor)
                    .padding(2.5)

                Image(systemName: systemImage)
                    .font(CurioTypography.toolbarIcon)
                    .imageScale(CurioTopBarMetrics.iconImageScale)
                    .foregroundStyle(
                        isActive
                            ? Color.accentColor
                            : Color.primary.opacity(isEnabled ? 1.0 : 0.35)
                    )
                    .symbolEffect(.rotate, options: .repeating, isActive: rotatesWhileActive && !reduceMotion)
                    .overlay(alignment: .topTrailing) {
                        if showsStatusDot {
                            Circle()
                                .fill(Color(hex: "#34C759"))
                                .frame(width: 6, height: 6)
                                .offset(x: 4, y: -2)
                        }
                    }
                    .scaleEffect(!reduceMotion && hoverActive && !isActive ? 1.04 : 1.0)
            }
            .frame(width: slotWidth, height: height)
            .contentShape(Rectangle())
        }
        .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
        .disabled(!isEnabled)
        .frame(width: slotWidth, height: height)
        .animation(CurioMotion.hoverAnimation, value: isHovered)
        .animation(CurioMotion.pressSpring, value: isActive)
        .onHover { hovering in
            isHovered = hovering
        }
        .help(helpText)
        .accessibilityLabel(accessibilityTitle)
    }
}

/// Interactive `38x36pt` menu slot inside a unified Apple Notes–style Liquid Glass toolbar capsule (no vertical divider hairlines),
/// featuring AppKit menu tracking, active tinting while the menu or an anchored popover is open, hover lift, and press compression.
public struct CurioToolbarCapsuleMenuSlot<MenuContent: View>: View {
    public let systemImage: String
    public var slotWidth: CGFloat
    public var isEnabled: Bool
    public var isPopoverActive: Bool
    public var helpText: String
    public var accessibilityTitle: String
    private let menuContent: () -> MenuContent

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    @State private var isMenuOpen: Bool = false
    @State private var pressBounceActive: Bool = false

    public init(
        systemImage: String,
        slotWidth: CGFloat = 38,
        isEnabled: Bool = true,
        isPopoverActive: Bool = false,
        helpText: String,
        accessibilityTitle: String? = nil,
        @ViewBuilder content: @escaping () -> MenuContent
    ) {
        self.systemImage = systemImage
        self.slotWidth = slotWidth
        self.isEnabled = isEnabled
        self.isPopoverActive = isPopoverActive
        self.helpText = helpText
        self.accessibilityTitle = accessibilityTitle ?? helpText
        self.menuContent = content
    }

    public var body: some View {
        let height = CurioTopBarMetrics.controlHeight
        let activeOpen = (isMenuOpen || isPopoverActive) && isEnabled
        let hoverActive = isHovered && isEnabled
        let fillColor: Color = {
            if activeOpen {
                return Color.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.14)
            }
            if hoverActive {
                return Color.primary.opacity(colorScheme == .dark ? 0.105 : 0.062)
            }
            return Color.clear
        }()

        ZStack {
            Capsule(style: .continuous)
                .fill(fillColor)
                .padding(2.5)
                .allowsHitTesting(false)

            Image(systemName: systemImage)
                .font(CurioTypography.toolbarIcon)
                .imageScale(CurioTopBarMetrics.iconImageScale)
                .foregroundStyle(
                    activeOpen
                        ? Color.accentColor
                        : Color.primary.opacity(isEnabled ? 1.0 : 0.35)
                )
                .scaleEffect(!reduceMotion && hoverActive && !activeOpen ? 1.04 : 1.0)
                .allowsHitTesting(false)

            Menu {
                menuContent()
            } label: {
                // Square transparent image (`slotWidth - 11` = 27x27pt inside a 38x36pt slot) keeps `width >= height`
                // so AppKit preserves a full >=27pt vertical hit frame while NSPopUpButtonCell's +11pt horizontal margin
                // lands at <=38pt without overflowing into adjacent capsule slots.
                let hitSide = min(height, max(26, slotWidth - 11))
                Image(nsImage: CurioHitTargetImage.transparent(width: hitSide, height: hitSide))
                    .frame(width: hitSide, height: hitSide)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .disabled(!isEnabled)
            .frame(width: slotWidth, height: height)
            .contentShape(Rectangle())
            .accessibilityLabel(accessibilityTitle)
        }
        .frame(width: slotWidth, height: height)
        .contentShape(Rectangle())
        .fixedSize()
        .scaleEffect(!reduceMotion && pressBounceActive ? 0.93 : 1.0)
        .background(
            CurioMenuTrackingProbe(
                isMenuOpen: $isMenuOpen,
                pressBounceActive: $pressBounceActive,
                isHovered: $isHovered
            )
        )
        .animation(CurioMotion.hoverAnimation, value: isHovered)
        .animation(CurioMotion.pressSpring, value: activeOpen)
        .help(helpText)
    }
}

/// Crisp `30x30pt` full-bounds clickable `⋯` action menu button for Document List, Gallery, and Address cards,
/// providing gradual hover illumination, tactile press feedback, and a soft active halo while the popup menu is open.
public struct CurioCardEllipsisMenu<MenuContent: View>: View {
    public var size: CGFloat
    public var iconSize: CGFloat
    public var showsRestingBackground: Bool
    public var accessibilityTitle: String
    public var helpText: String
    private let menuContent: () -> MenuContent

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    @State private var isMenuOpen: Bool = false
    @State private var pressBounceActive: Bool = false

    public init(
        size: CGFloat = 30,
        iconSize: CGFloat = 13,
        showsRestingBackground: Bool = false,
        accessibilityTitle: String,
        helpText: String = "More Actions",
        @ViewBuilder content: @escaping () -> MenuContent
    ) {
        self.size = size
        self.iconSize = iconSize
        self.showsRestingBackground = showsRestingBackground
        self.accessibilityTitle = accessibilityTitle
        self.helpText = helpText
        self.menuContent = content
    }

    public var isInteracting: Bool {
        isHovered || isMenuOpen
    }

    public var body: some View {
        let isHighlighted = isHovered || isMenuOpen
        let fillColor: Color = {
            if isMenuOpen {
                return Color.accentColor.opacity(colorScheme == .dark ? 0.24 : 0.15)
            }
            if isHovered {
                return Color.primary.opacity(colorScheme == .dark ? 0.13 : 0.08)
            }
            if showsRestingBackground {
                return Color.primary.opacity(colorScheme == .dark ? 0.085 : 0.05)
            }
            return Color.clear
        }()

        ZStack {
            Circle()
                .fill(fillColor)
                .padding(showsRestingBackground ? 0 : 2)
                .allowsHitTesting(false)

            Image(systemName: "ellipsis")
                .font(CurioTypography.icon(size: iconSize, weight: .regular))
                .foregroundStyle(
                    isMenuOpen
                        ? Color.accentColor
                        : (isHighlighted ? Color.primary : Color.secondary)
                )
                .scaleEffect(!reduceMotion && isHighlighted ? 1.05 : 1.0)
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
            .frame(width: size, height: size)
            .contentShape(Circle())
            .accessibilityLabel(accessibilityTitle)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .fixedSize()
        .scaleEffect(!reduceMotion && pressBounceActive ? 0.92 : 1.0)
        .background(CurioMenuTrackingProbe(isMenuOpen: $isMenuOpen, pressBounceActive: $pressBounceActive))
        .animation(CurioMotion.hoverAnimation, value: isHovered)
        .animation(CurioMotion.pressSpring, value: isMenuOpen)
        .onHover { hovering in
            isHovered = hovering
        }
        .help(helpText)
    }
}

struct CurioToolbarPressButtonStyle: ButtonStyle {
    var reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.955 : 1.0)
            .animation(
                reduceMotion ? .linear(duration: 0.08) : CurioMotion.pressSpring,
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

/// Preserves full macOS keyboard `Tab` / `Shift+Tab` focus rings while preventing AppKit's
/// automatic initial `firstResponder` selection and pointer clicks from leaving unsolicited
/// blue focus circles around circular toolbar and modal buttons.
@MainActor
public final class CurioKeyboardFocusCoordinator: NSObject {
    public static let shared = CurioKeyboardFocusCoordinator()

    public private(set) var isKeyboardNavigationActive: Bool = false
    private var isInstalled: Bool = false

    private override init() {
        super.init()
    }

    public func installIfNeeded() {
        guard !isInstalled else { return }
        isInstalled = true

        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .leftMouseUp, .rightMouseDown]) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self else { return }
                switch event.type {
                case .keyDown:
                    if event.keyCode == 48 || event.charactersIgnoringModifiers == "\t" || event.charactersIgnoringModifiers == "\u{19}" {
                        self.isKeyboardNavigationActive = true
                    }
                case .leftMouseDown, .rightMouseDown:
                    self.isKeyboardNavigationActive = false
                case .leftMouseUp:
                    self.isKeyboardNavigationActive = false
                    self.scheduleClearNonTextButtonFocus(in: event.window)
                default:
                    break
                }
            }
            return event
        }

        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            NSWindow.didBecomeKeyNotification,
            NSWindow.willBeginSheetNotification,
            NSWindow.didEndSheetNotification
        ]
        for name in names {
            center.addObserver(self, selector: #selector(handleWindowFocusNotification(_:)), name: name, object: nil)
        }
    }

    @objc private func handleWindowFocusNotification(_ notification: Notification) {
        guard let win = notification.object as? NSWindow else { return }
        scheduleClearNonTextButtonFocus(in: win)
        if let sheet = win.attachedSheet {
            scheduleClearNonTextButtonFocus(in: sheet)
        }
    }

    public func scheduleClearNonTextButtonFocus(in window: NSWindow?) {
        guard let window else { return }
        DispatchQueue.main.async { [weak self, weak window] in
            guard let self, let window, !self.isKeyboardNavigationActive else { return }
            self.clearNonTextButtonFocusNow(in: window)
        }
    }

    public func clearNonTextButtonFocusNow(in window: NSWindow) {
        guard !isKeyboardNavigationActive,
              !NSWorkspace.shared.isVoiceOverEnabled,
              let responder = window.firstResponder,
              responder !== window else {
            return
        }
        if responder is NSText || responder is NSTextField || responder is NSDatePicker {
            return
        }
        window.makeFirstResponder(nil)
    }
}

public final class PassiveSearchNSTextField: NSTextField {
    public var allowProgrammaticFocus: Bool = false
    public var onFocusStateChanged: ((Bool) -> Void)?

    public override var acceptsFirstResponder: Bool {
        if allowProgrammaticFocus { return true }
        if let ev = NSApp.currentEvent, ev.type == .keyDown {
            if ev.keyCode == 48 || ev.charactersIgnoringModifiers == "\t" || ev.charactersIgnoringModifiers == "\u{19}" {
                return true
            }
        }
        return false
    }

    public override func becomeFirstResponder() -> Bool {
        allowProgrammaticFocus = true
        let ok = super.becomeFirstResponder()
        if ok {
            onFocusStateChanged?(true)
        }
        return ok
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
        tf.focusRingType = .default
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
        let hPad: CGFloat = compact ? 12 : 16
        let vPad: CGFloat = compact ? 4 : 6

        let labelFont: Font = compact
            ? (prominent ? CurioTypography.secondaryMetaMedium : CurioTypography.secondaryMeta)
            : (prominent ? CurioTypography.rowTitleSelected : CurioTypography.rowTitle)

        configuration.label
            .font(labelFont)
            .foregroundStyle(prominent ? Color.white : Color.primary)
            .frame(minWidth: compact ? nil : 58)
            .padding(.horizontal, hPad)
            .padding(.vertical, vPad)
            .background {
                if prominent {
                    Capsule(style: .continuous)
                        .fill(Color.accentColor)
                        .brightness(configuration.isPressed ? -0.06 : (isHovered ? 0.035 : 0))
                } else {
                    Capsule(style: .continuous)
                        .fill(surfaceFill(isDark: isDark, isPressed: configuration.isPressed))
                }
            }
            .contentShape(Capsule(style: .continuous))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.972 : 1.0)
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

    private func surfaceFill(isDark: Bool, isPressed: Bool) -> Color {
        if isDark {
            if isPressed { return Color.white.opacity(0.195) }
            return Color.white.opacity(isHovered ? 0.155 : 0.115)
        } else {
            if isPressed { return Color.black.opacity(0.12) }
            return Color.black.opacity(isHovered ? 0.088 : 0.062)
        }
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
                    .font(CurioTypography.cardTitle)
                    .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background {
                Capsule(style: .continuous)
                    .fill(colorScheme == .dark ? Color.white : Color(red: 0.11, green: 0.11, blue: 0.125))
                    .brightness(isHovered ? (colorScheme == .dark ? -0.045 : 0.065) : 0)
                    .overlay {
                        Capsule(style: .continuous)
                            .strokeBorder(
                                colorScheme == .dark ? Color.black.opacity(0.12) : Color.white.opacity(0.16),
                                lineWidth: 0.75
                            )
                    }
                    .shadow(
                        color: Color.black.opacity(colorScheme == .dark ? 0.28 : 0.14),
                        radius: isHovered ? 6.5 : 5,
                        x: 0,
                        y: isHovered ? 2.5 : 2
                    )
            }
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(FluidInteractiveCardStyle())
        .animation(CurioMotion.hoverAnimation, value: isHovered)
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
                .font(CurioTypography.cardTitle)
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

// MARK: - Liquid Glass "i" Info Buttons & Fluid Origin-Aware Popovers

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
            CurioMacToolbarIcon("info")
                .frame(width: 24, height: 24)
        }
        .curioGlassButton(shape: .circle)
        .help("About \(title)")
        .accessibilityLabel("About \(title)")
        .popover(isPresented: $isShowingPopover, arrowEdge: .bottom) {
            CurioFluidPopoverContainer(anchor: .top) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .font(CurioTypography.sheetTitle)
                            .foregroundStyle(Color.accentColor)
                        Text(title)
                            .font(CurioTypography.cardTitle)
                            .foregroundStyle(.primary)
                    }

                    Text(summary)
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if !steps.isEmpty {
                        Divider()

                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(Array(steps.enumerated()), id: \.offset) { idx, item in
                                HStack(alignment: .top, spacing: 8) {
                                    Text("\(idx + 1)")
                                        .font(CurioTypography.badgeRounded)
                                        .foregroundStyle(Color.accentColor)
                                        .frame(width: 18, height: 18)
                                        .background(
                                            Circle()
                                                .fill(Color.accentColor.opacity(0.12))
                                        )
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.heading)
                                            .font(CurioTypography.sectionHeader)
                                            .foregroundStyle(.primary)
                                        Text(item.detail)
                                            .font(CurioTypography.secondaryMeta)
                                            .foregroundStyle(.secondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                        }
                    }

                    if let example, !example.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(example)
                            .font(CurioTypography.codeCaption)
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
}

/// Tactile `"i"` info button with comfortable hit bounds, gradual hover halo, native macOS hover tooltip,
/// and a soft origin-aware explanation popover.
public struct CurioInfoTooltipButton: View {
    public let title: String
    public let message: String
    public var steps: [String]
    public var example: String?
    public var iconSize: CGFloat
    public var hitDiameter: CGFloat

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShowingPopover: Bool = false
    @State private var isHovered: Bool = false

    public init(
        title: String,
        message: String,
        steps: [String] = [],
        example: String? = nil,
        iconSize: CGFloat = 15,
        hitDiameter: CGFloat = 26
    ) {
        self.title = title
        self.message = message
        self.steps = steps
        self.example = example
        self.iconSize = iconSize
        self.hitDiameter = hitDiameter
    }

    public var body: some View {
        let isActive = isHovered || isShowingPopover

        Button {
            isShowingPopover.toggle()
        } label: {
            ZStack {
                Circle()
                    .fill(
                        isShowingPopover
                            ? Color.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.14)
                            : (isHovered ? Color.accentColor.opacity(colorScheme == .dark ? 0.15 : 0.095) : Color.clear)
                    )

                Image(systemName: isActive ? "info.circle.fill" : "info.circle")
                    .font(CurioTypography.icon(size: iconSize, weight: .medium))
                    .foregroundStyle(isActive ? Color.accentColor : Color.secondary.opacity(0.84))
                    .scaleEffect(!reduceMotion && isHovered && !isShowingPopover ? 1.05 : 1.0)
            }
            .frame(width: hitDiameter, height: hitDiameter)
            .contentShape(Circle())
        }
        .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
        .animation(CurioMotion.hoverAnimation, value: isHovered)
        .animation(CurioMotion.pressSpring, value: isShowingPopover)
        .onHover { hovering in
            isHovered = hovering
        }
        .help("\(title) — \(message)")
        .accessibilityLabel("Info: \(title)")
        .popover(isPresented: $isShowingPopover, arrowEdge: .bottom) {
            CurioFluidPopoverContainer(anchor: .top) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "info.circle.fill")
                            .font(CurioTypography.sheetTitle.weight(.regular))
                            .foregroundStyle(Color.accentColor)
                        Text(title)
                            .font(CurioTypography.rowTitleSemibold)
                            .foregroundStyle(.primary)
                    }

                    Text(message)
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if !steps.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(Array(steps.enumerated()), id: \.offset) { idx, step in
                                HStack(alignment: .top, spacing: 6) {
                                    Text("\(idx + 1).")
                                        .font(CurioTypography.sectionHeader)
                                        .foregroundStyle(Color.accentColor)
                                    Text(step)
                                        .font(CurioTypography.secondaryMeta)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .padding(.top, 2)
                    }

                    if let example, !example.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(example)
                            .font(CurioTypography.codeCaption)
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
                .frame(width: 336, alignment: .leading)
            }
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
            HStack(spacing: 4) {
                Text(title)
                    .font(CurioTypography.sectionHeader)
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
                    .font(CurioTypography.secondaryMeta)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, CurioSpacing.xxs)
        .padding(.horizontal, CurioSpacing.xxs)
    }
}
