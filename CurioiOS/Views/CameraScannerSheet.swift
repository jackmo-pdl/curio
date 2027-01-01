@preconcurrency import AVFoundation
import CurioCore
import QuartzCore
import SwiftUI
import UIKit
import Vision
import VisionKit

/// Standard-capitalization section header (never ALL CAPS) matching Mac `CurioSectionHeader`.
public struct MobileSharePayload: Identifiable {
    public let id = UUID()
    public let items: [Any]

    public init(items: [Any]) {
        self.items = items
    }
}

public struct MobileActivityShareSheet: UIViewControllerRepresentable {
    public let payload: MobileSharePayload

    public init(payload: MobileSharePayload) {
        self.payload = payload
    }

    public func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: payload.items, applicationActivities: nil)
    }

    public func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

public struct CurioMobileSectionHeader: View {
    public let title: String

    public init(_ title: String) {
        self.title = title
    }

    public var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.vertical, 2)
            .textCase(nil)
    }
}

/// Apple Files–style collapsible section header with uniform `.subheadline.weight(.semibold)` sizing across all sections.
public struct CurioMobileCollapsibleSectionHeader: View {
    public let title: String
    @Binding public var isExpanded: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ title: String, isExpanded: Binding<Bool>) {
        self.title = title
        self._isExpanded = isExpanded
    }

    public var body: some View {
        Button {
            CurioMobileAppleMotion.performSection(reduceMotion: reduceMotion) {
                isExpanded.toggle()
            }
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .textCase(nil)
        .accessibilityLabel(title)
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
    }
}

// MARK: - Apple Files–Style Motion, Toolbar Icons, Disclosure Chevrons & Pencil/Pointer Hover Styles

public enum CurioMobileAppleMotion {
    /// Swift, zero-overshoot transition (`160ms`) matching folder & document switches in Apple's Files app.
    public static let selectionSpring = Animation.snappy(duration: 0.16, extraBounce: 0)
    /// Crisp section disclosure spring (`200ms`) for collapsible sidebar sections.
    public static let sectionSpring = Animation.snappy(duration: 0.20, extraBounce: 0)
    /// Immediate press feedback (`130ms`) for tactile buttons, rows, and cards.
    public static let pressSpring = Animation.spring(duration: 0.13, bounce: 0.0)
    /// Seamless pointer and Apple Pencil hover illumination (`130ms`).
    public static let hoverAnimation = Animation.easeOut(duration: 0.13)
    /// Featherlight crossfade (`190ms`) when moving across top-level tabs and Search.
    public static let tabFadeAnimation = Animation.easeInOut(duration: 0.19)

    @MainActor
    public static func performSelection(
        reduceMotion: Bool = UIAccessibility.isReduceMotionEnabled,
        _ updates: () -> Void
    ) {
        withAnimation(reduceMotion ? .easeOut(duration: 0.10) : selectionSpring, updates)
    }

    @MainActor
    public static func performSection(
        reduceMotion: Bool = UIAccessibility.isReduceMotionEnabled,
        _ updates: () -> Void
    ) {
        withAnimation(reduceMotion ? .easeOut(duration: 0.12) : sectionSpring, updates)
    }
}

// MARK: - Native UITabBarController Content Crossfade Bridge (Zero Delegate Override, Preserves Liquid Glass Tab Bar)

@MainActor
private enum CurioTabTransitionRegistry {
    private static let lastTabByController = NSMapTable<UITabBarController, NSNumber>.weakToStrongObjects()

    static func recordAndShouldCrossfade(tab: Int, on controller: UITabBarController) -> Bool {
        let previous = lastTabByController.object(forKey: controller)?.intValue
        lastTabByController.setObject(NSNumber(value: tab), forKey: controller)
        guard let previous else { return false }
        return previous != tab
    }
}

private final class CurioTabCrossfadeProbeViewController: UIViewController {
    var tabValue: Int = 0
    var selectedTab: Int = 0

    private final class ProbePassThroughView: UIView {
        var onWindowAttached: (() -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil {
                onWindowAttached?()
            }
        }
    }

    override func loadView() {
        let v = ProbePassThroughView(frame: .zero)
        v.isUserInteractionEnabled = false
        v.accessibilityElementsHidden = true
        v.backgroundColor = .clear
        v.onWindowAttached = { [weak self] in
            self?.triggerCrossfadeIfBecomingActive()
        }
        self.view = v
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        triggerCrossfadeIfBecomingActive()
    }

    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        if parent != nil {
            triggerCrossfadeIfBecomingActive()
        }
    }

    func triggerCrossfadeIfBecomingActive() {
        guard selectedTab == tabValue,
              let tbc = self.tabBarController,
              CurioTabTransitionRegistry.recordAndShouldCrossfade(tab: selectedTab, on: tbc) else {
            return
        }

        var target: UIView = tbc.selectedViewController?.view ?? self.view
        while let parent = target.superview,
              parent !== tbc.view,
              !tbc.tabBar.isDescendant(of: parent) {
            target = parent
        }
        guard target.window != nil else { return }

        let transition = CATransition()
        transition.type = .fade
        transition.duration = UIAccessibility.isReduceMotionEnabled ? 0.12 : 0.19
        transition.timingFunction = CAMediaTimingFunction(controlPoints: 0.25, 0.1, 0.25, 1.0)
        transition.isRemovedOnCompletion = true
        target.layer.add(transition, forKey: kCATransition)
    }
}

private struct CurioTabCrossfadeProbeRepresentable: UIViewControllerRepresentable {
    let tabValue: Int
    let selectedTab: Int

    func makeUIViewController(context: Context) -> CurioTabCrossfadeProbeViewController {
        let vc = CurioTabCrossfadeProbeViewController()
        vc.tabValue = tabValue
        vc.selectedTab = selectedTab
        return vc
    }

    func updateUIViewController(_ uiViewController: CurioTabCrossfadeProbeViewController, context: Context) {
        uiViewController.tabValue = tabValue
        uiViewController.selectedTab = selectedTab
        uiViewController.triggerCrossfadeIfBecomingActive()
    }
}

public extension View {
    /// Smoothly cross-dissolves tab page contents (including transitioning to/from Search) without touching `UITabBar` or its delegate.
    func curioSmoothTabCrossfade(tabValue: Int, selectedTab: Int) -> some View {
        self.background(
            CurioTabCrossfadeProbeRepresentable(tabValue: tabValue, selectedTab: selectedTab)
                .frame(width: 0, height: 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        )
    }
}

/// Uniform Apple toolbar SF Symbol matching the native iOS/iPadOS Apple Notes navigation bar & sidebar toggle (`sidebar.left`) medium-weight symbol configuration.
public struct CurioAppleToolbarIcon: View {
    public let systemName: String
    public var weight: Font.Weight? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ systemName: String, weight: Font.Weight? = nil) {
        self.systemName = systemName
        self.weight = weight
    }

    public var body: some View {
        Image(systemName: systemName)
            .fontWeight(weight ?? .medium)
    }
}

/// Floating Liquid Glass icon-only mode switcher (`Collections`, `Sync`, `Settings`) for the iPad sidebar.
public struct PadFloatingSidebarModeSwitcher: View {
    @Binding public var selectedTab: Int
    public let hasLinkedPeers: Bool
    public var isSyncing: Bool = false
    public let onSelectCollections: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var activePillNamespace

    public init(
        selectedTab: Binding<Int>,
        hasLinkedPeers: Bool,
        isSyncing: Bool = false,
        onSelectCollections: @escaping () -> Void
    ) {
        self._selectedTab = selectedTab
        self.hasLinkedPeers = hasLinkedPeers
        self.isSyncing = isSyncing
        self.onSelectCollections = onSelectCollections
    }

    private var activeSlot: Int {
        switch selectedTab {
        case 2: return 2
        case 3: return 3
        default: return 0
        }
    }

    public var body: some View {
        let items: [(slot: Int, symbol: String, label: String, showsDot: Bool)] = [
            (0, "folder", "Collections", false),
            (2, "arrow.triangle.2.circlepath", "Sync", hasLinkedPeers),
            (3, "gearshape", "Settings", false)
        ]

        let pillRow = HStack(spacing: 4) {
            ForEach(items, id: \.slot) { item in
                let isSelected = (activeSlot == item.slot)
                Button {
                    CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                        if item.slot == 0 {
                            onSelectCollections()
                        } else {
                            selectedTab = item.slot
                        }
                    }
                } label: {
                    ZStack {
                        if isSelected {
                            Capsule()
                                .fill(Color.accentColor.opacity(colorScheme == .dark ? 0.24 : 0.14))
                                .matchedGeometryEffect(id: "padSidebarModeActivePill", in: activePillNamespace)
                        }

                        Image(systemName: item.symbol)
                            .font(.body)
                            .imageScale(.large)
                            .foregroundStyle(isSelected ? Color.accentColor : .primary)
                            .overlay(alignment: .topTrailing) {
                                if item.showsDot {
                                    Circle()
                                        .fill(Color(hex: "#34C759"))
                                        .frame(width: 6, height: 6)
                                        .offset(x: 4, y: -2)
                                }
                            }
                    }
                    .frame(width: 52, height: 36)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityIdentifier(item.label)
                .accessibilityLabel(item.label)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)

        HStack {
            Spacer(minLength: 0)
            if #available(iOS 26.0, *) {
                pillRow
                    .glassEffect(.regular.interactive(), in: Capsule())
            } else {
                pillRow
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.08),
                                lineWidth: 0.75
                            )
                    )
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.24 : 0.08), radius: 12, y: 4)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, 10)
    }
}

/// Uniform trailing row accessory icon (`>` or `↗`) with identical `13.5pt` semibold `.tertiary` sizing and alignment.
public struct CurioAppleTrailingAccessoryIcon: View {
    public var systemName: String
    public var isSelected: Bool
    public var rotationDegrees: Double

    public init(systemName: String = "chevron.forward", isSelected: Bool = false, rotationDegrees: Double = 0) {
        self.systemName = systemName
        self.isSelected = isSelected
        self.rotationDegrees = rotationDegrees
    }

    public var body: some View {
        Image(systemName: systemName)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(isSelected ? AnyShapeStyle(Color.secondary) : AnyShapeStyle(.tertiary))
            .rotationEffect(.degrees(rotationDegrees))
            .frame(width: 16, height: 16, alignment: .center)
            .accessibilityHidden(true)
    }
}

public struct CurioAppleDisclosureChevron: View {
    public var isSelected: Bool = false

    public init(isSelected: Bool = false) {
        self.isSelected = isSelected
    }

    public var body: some View {
        CurioAppleTrailingAccessoryIcon(systemName: "chevron.forward", isSelected: isSelected)
    }
}

/// Swift tactile press + seamless Apple Pencil / trackpad pointer hover style for list & sidebar rows.
public struct CurioMobileInteractiveRowButtonStyle: ButtonStyle {
    public var cornerRadius: CGFloat
    public var showsHoverFill: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    public init(cornerRadius: CGFloat = 10, showsHoverFill: Bool = true) {
        self.cornerRadius = cornerRadius
        self.showsHoverFill = showsHoverFill
    }

    public func makeBody(configuration: Configuration) -> some View {
        let isDark = colorScheme == .dark
        let overlayOpacity: Double = {
            if configuration.isPressed {
                return isDark ? 0.10 : 0.065
            }
            if showsHoverFill && isHovered {
                return isDark ? 0.055 : 0.035
            }
            return 0
        }()

        configuration.label
            .contentShape(Rectangle())
            .background {
                if overlayOpacity > 0 {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(Color.primary.opacity(overlayOpacity))
                }
            }
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.99 : 1.0)
            .animation(
                reduceMotion ? .linear(duration: 0.07) : CurioMobileAppleMotion.pressSpring,
                value: configuration.isPressed
            )
            .animation(CurioMobileAppleMotion.hoverAnimation, value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
            .hoverEffect(.highlight)
    }
}

/// Swift tactile press + seamless Apple Pencil / trackpad pointer hover style for Gallery and Kanban cards.
public struct CurioMobileInteractiveCardButtonStyle: ButtonStyle {
    public var cornerRadius: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    public init(cornerRadius: CGFloat = 14) {
        self.cornerRadius = cornerRadius
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(isHovered && !configuration.isPressed ? 0.018 : 0)
            .scaleEffect(
                !reduceMotion
                    ? (configuration.isPressed ? 0.982 : (isHovered ? 1.006 : 1.0))
                    : 1.0
            )
            .animation(
                reduceMotion ? .linear(duration: 0.07) : CurioMobileAppleMotion.pressSpring,
                value: configuration.isPressed
            )
            .animation(CurioMobileAppleMotion.hoverAnimation, value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
            .contentShape(.hoverEffect, RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .hoverEffect(.highlight)
    }
}

/// Renders each `Show in list` field on its own individual line beneath a document's title (never dot-concatenated).
public struct CurioMobileDocumentListDetailLinesView: View {
    @Bindable var store: MobileWorkspaceStore
    public let document: DocumentRecord
    public let collection: CollectionSchema
    public let fields: [FieldDefinition]
    public var showCollectionSubtitle: Bool = false

    public init(
        store: MobileWorkspaceStore,
        document: DocumentRecord,
        collection: CollectionSchema,
        fields: [FieldDefinition],
        showCollectionSubtitle: Bool = false
    ) {
        self.store = store
        self.document = document
        self.collection = collection
        self.fields = fields
        self.showCollectionSubtitle = showCollectionSubtitle
    }

    private static func isRelatedDocField(_ field: FieldDefinition) -> Bool {
        switch field.kind {
        case .documentReference, .documents, .inverseRelationship:
            return true
        case .group:
            return (field.configuration.groupItemKind ?? .text) == .documentReference
        default:
            return false
        }
    }

    public var body: some View {
        let visibleListFields = fields.filter {
            store.coreStore.shouldDisplayFieldInList($0, on: document, collectionFields: fields)
        }

        if showCollectionSubtitle || !visibleListFields.isEmpty {
            VStack(alignment: .leading, spacing: 2.5) {
                if showCollectionSubtitle {
                    Text(collection.name)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                ForEach(visibleListFields) { field in
                    let isEmpty = store.coreStore.isFieldValueEmpty(field, on: document)
                    let rawVal = isEmpty ? "—" : store.displayString(for: field, on: document)
                    let isLink = !isEmpty && Self.isRelatedDocField(field)
                    let allowWrap = !isEmpty && (field.configuration.multipleLinesInList || isLink)

                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        if field.configuration.showCaptionInList {
                            Text("\(field.name):")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }

                        if allowWrap {
                            Text(rawVal)
                                .font(.footnote)
                                .foregroundStyle(isEmpty ? AnyShapeStyle(.tertiary) : (isLink ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.secondary)))
                                .lineLimit(3)
                        } else {
                            Text(rawVal)
                                .font(.footnote)
                                .foregroundStyle(isEmpty ? AnyShapeStyle(.tertiary) : (isLink ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.secondary)))
                                .curioSmoothFadeTruncation(fadeLength: 20)
                        }
                    }
                }
            }
        }
    }
}

/// Clean Apple-style colored SF Symbol icon (no surrounding box), matching Apple Notes / Files / Mail HIG.
public struct CurioMobileBadgeIcon: View {
    public let systemName: String
    public let colorHex: String
    public var size: CGFloat = 28
    public var isRotating: Bool = false
    @ScaledMetric(relativeTo: .body) private var scaleFactor: CGFloat = 1.0
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(systemName: String, colorHex: String, size: CGFloat = 28, isRotating: Bool = false) {
        self.systemName = systemName
        self.colorHex = colorHex
        self.size = size
        self.isRotating = isRotating
    }

    private var dynamicSymbolFont: Font {
        switch size {
        case ..<25:
            return .subheadline.weight(.medium)
        case 25..<30:
            return .body.weight(.medium)
        case 30..<35:
            return .title3.weight(.medium)
        case 35..<44:
            return .title2.weight(.medium)
        default:
            return .largeTitle.weight(.medium)
        }
    }

    public var body: some View {
        let scaledSize = size * scaleFactor
        Image(systemName: systemName)
            .font(dynamicSymbolFont)
            .foregroundStyle(Color.curioSystemIconColor(hex: colorHex, colorScheme: colorScheme))
            .frame(width: scaledSize, height: scaledSize)
            .accessibilityHidden(true)
    }
}

// MARK: - iOS / iPadOS Progressive Scroll Edge Fade & Crisp Boundary Bounce System

/// Non-interactive UIKit `UIVisualEffectView` progressive edge blur masked by a cached 256-step cubic Hermite S-curve `CGImage`.
/// Never wraps `ScrollView` / `List` / `Form` in `.mask`, preserving native 120Hz ProMotion scrolling and Retina text sharpness.
public struct CurioMobileProgressiveBlurView: UIViewRepresentable {
    public enum EdgeDirection: Hashable, Sendable {
        case top
        case bottom
        case leading
        case trailing
    }

    public var direction: EdgeDirection
    public var solidFraction: CGFloat
    public var blurStyle: UIBlurEffect.Style

    public init(
        direction: EdgeDirection,
        solidFraction: CGFloat = 0,
        blurStyle: UIBlurEffect.Style = .systemChromeMaterial
    ) {
        self.direction = direction
        self.solidFraction = solidFraction
        self.blurStyle = blurStyle
    }

    fileprivate struct MaskKey: Hashable {
        let solidPermille: Int
        let direction: EdgeDirection
    }

    @MainActor
    private static var maskCache: [MaskKey: UIImage] = [:]

    @MainActor
    fileprivate static func sCurveMaskImage(solidFraction: CGFloat, direction: EdgeDirection) -> UIImage {
        let clampedSolid = min(0.92, max(0.0, solidFraction))
        let key = MaskKey(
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
            return UIImage()
        }

        if isHorizontal {
            for col in 0..<width {
                let normFromLeading = CGFloat(col) / CGFloat(width - 1)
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
                    let idx = (row * width + col) * 4
                    pixels[idx + 3] = aByte
                }
            }
        } else {
            // In UIKit UIImageView, scanline row 0 of CGImage is rendered at the TOP (y = 0) and row height - 1 at the BOTTOM.
            for row in 0..<height {
                let normFromTop = CGFloat(row) / CGFloat(height - 1)
                let distFromActiveEdge = (direction == .bottom) ? (1.0 - normFromTop) : normFromTop
                let alpha: CGFloat
                if distFromActiveEdge <= quantizedSolid {
                    alpha = 1.0
                } else {
                    let t = min(1.0, max(0.0, (distFromActiveEdge - quantizedSolid) / max(0.001, 1.0 - quantizedSolid)))
                    let smooth = t * t * (3.0 - 2.0 * t)
                    alpha = 1.0 - smooth
                }
                let aByte = UInt8(max(0, min(255, Int((alpha * 255.0).rounded()))))
                let rowBase = row * width * 4
                for col in 0..<width {
                    pixels[rowBase + col * 4 + 3] = aByte
                }
            }
        }

        let img: UIImage
        if let cgImage = ctx.makeImage() {
            img = UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
        } else {
            img = UIImage()
        }
        maskCache[key] = img
        return img
    }

    public final class PassthroughMobileBlurView: UIView {
        private let effectView: UIVisualEffectView
        private let maskImageView: UIImageView
        private var currentStyle: UIBlurEffect.Style = .systemChromeMaterial
        private var lastBoundsSize: CGSize = .zero
        private var lastMaskImage: UIImage?

        override init(frame: CGRect) {
            self.effectView = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterial))
            self.maskImageView = UIImageView()
            super.init(frame: frame)
            isUserInteractionEnabled = false
            backgroundColor = .clear
            effectView.isUserInteractionEnabled = false
            maskImageView.contentMode = .scaleToFill
            addSubview(effectView)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        public override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            nil
        }

        public override func layoutSubviews() {
            super.layoutSubviews()
            syncGeometryAndMask(forceReassignMask: false)
        }

        func configure(style: UIBlurEffect.Style, maskImage: UIImage) {
            var maskChanged = false
            if currentStyle != style {
                currentStyle = style
                effectView.effect = UIBlurEffect(style: style)
                maskChanged = true
            }
            if lastMaskImage !== maskImage {
                lastMaskImage = maskImage
                maskImageView.image = maskImage
                maskChanged = true
            }
            syncGeometryAndMask(forceReassignMask: maskChanged)
        }

        private func syncGeometryAndMask(forceReassignMask: Bool) {
            guard bounds.width > 0.5, bounds.height > 0.5 else { return }
            if effectView.frame != bounds {
                effectView.frame = bounds
            }
            if forceReassignMask || maskImageView.frame != bounds || bounds.size != lastBoundsSize {
                lastBoundsSize = bounds.size
                maskImageView.frame = bounds
                effectView.mask = maskImageView
            }
        }
    }

    public func makeUIView(context: Context) -> PassthroughMobileBlurView {
        let view = PassthroughMobileBlurView(frame: .zero)
        let img = Self.sCurveMaskImage(solidFraction: solidFraction, direction: direction)
        view.configure(style: blurStyle, maskImage: img)
        return view
    }

    public func updateUIView(_ uiView: PassthroughMobileBlurView, context: Context) {
        let img = Self.sCurveMaskImage(solidFraction: solidFraction, direction: direction)
        uiView.configure(style: blurStyle, maskImage: img)
    }
}

private struct CurioMobileHorizontalFadeState: Equatable {
    var leadingRamp: CGFloat = 0
    var trailingRamp: CGFloat = 0
    var containerWidth: CGFloat = 0

    static func make(from geo: ScrollGeometry, fadeLength: CGFloat) -> CurioMobileHorizontalFadeState {
        let span = max(8, fadeLength)
        let containerW = max(0, geo.containerSize.width)
        let contentW = max(0, geo.contentSize.width)
        let rawOffset = geo.contentOffset.x + geo.contentInsets.leading
        let maxScroll = max(0, contentW - containerW)
        let leadingScrolled = max(0, rawOffset)
        let trailingRemaining = max(0, maxScroll - leadingScrolled)

        func quantize(_ value: CGFloat) -> CGFloat {
            let clamped = min(1, max(0, value))
            return (clamped * 50).rounded() / 50
        }

        return CurioMobileHorizontalFadeState(
            leadingRamp: quantize(leadingScrolled / span),
            trailingRamp: quantize(trailingRemaining / span),
            containerWidth: (containerW * 2).rounded() / 2
        )
    }
}

public struct CurioMobileFluidScrollModifier: ViewModifier {
    public let axes: Axis.Set
    public let edges: Edge.Set
    public let edgeFadeLength: CGFloat

    @Environment(\.displayScale) private var displayScale
    @State private var horizontalFade = CurioMobileHorizontalFadeState()

    public init(axes: Axis.Set, edges: Edge.Set, edgeFadeLength: CGFloat) {
        self.axes = axes
        self.edges = edges
        self.edgeFadeLength = edgeFadeLength
    }

    @ViewBuilder
    public func body(content: Content) -> some View {
        if axes == .horizontal {
            let lead = edges.contains(.leading) ? horizontalFade.leadingRamp : 0
            let trail = edges.contains(.trailing) ? horizontalFade.trailingRamp : 0
            let isMaskActive = horizontalFade.containerWidth > 1 && (lead > 0.005 || trail > 0.005)

            content
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .onScrollGeometryChange(for: CurioMobileHorizontalFadeState.self) { geo in
                    CurioMobileHorizontalFadeState.make(from: geo, fadeLength: edgeFadeLength)
                } action: { _, next in
                    horizontalFade = next
                }
                .curioSynchronizeRetinaMaskScale(
                    isActive: isMaskActive,
                    token: horizontalFade,
                    displayScale: displayScale
                )
                .mask {
                    horizontalEdgeFadeMask
                }
        } else {
            content
                .scrollBounceBehavior(.basedOnSize, axes: axes)
                .curioMobileSoftScrollEdges(edges.subtracting(.top))
        }
    }

    @ViewBuilder
    private var horizontalEdgeFadeMask: some View {
        let width = horizontalFade.containerWidth
        let lead = edges.contains(.leading) ? horizontalFade.leadingRamp : 0
        let trail = edges.contains(.trailing) ? horizontalFade.trailingRamp : 0

        if width <= 1 || (lead <= 0.005 && trail <= 0.005) {
            Color.black
        } else {
            let fadeFraction = min(0.24, max(0.03, edgeFadeLength / width))
            let leadEnd = fadeFraction
            let trailStart = max(leadEnd + 0.02, 1.0 - fadeFraction)
            let leadEdgeAlpha = Double(1.0 - lead)
            let leadMidAlpha = Double(1.0 - 0.55 * lead)
            let trailMidAlpha = Double(1.0 - 0.55 * trail)
            let trailEdgeAlpha = Double(1.0 - trail)

            LinearGradient(
                stops: [
                    .init(color: .black.opacity(leadEdgeAlpha), location: 0.0),
                    .init(color: .black.opacity(leadMidAlpha), location: leadEnd * 0.45),
                    .init(color: .black, location: leadEnd),
                    .init(color: .black, location: trailStart),
                    .init(color: .black.opacity(trailMidAlpha), location: trailStart + (1.0 - trailStart) * 0.55),
                    .init(color: .black.opacity(trailEdgeAlpha), location: 1.0)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
    }
}

public struct CurioMobileListEdgeBlurModifier: ViewModifier {
    public let edges: Edge.Set
    public let edgeBlurLength: CGFloat

    public init(edges: Edge.Set = [.top, .bottom], edgeBlurLength: CGFloat = 30) {
        self.edges = edges
        self.edgeBlurLength = edgeBlurLength
    }

    @ViewBuilder
    public func body(content: Content) -> some View {
        // Let UIKit's native UINavigationBar & UITabBar materials handle top/bottom chrome transitions
        // without double-stacking top scrollEdgeEffectStyle blurs over Large Titles or jiggering offsets.
        content
            .scrollBounceBehavior(.basedOnSize)
            .curioMobileSoftScrollEdges(edges.subtracting(.top))
    }
}

private struct CurioPadReadableColumnModifier: ViewModifier {
    var maxContentWidth: CGFloat = 680
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var containerWidth: CGFloat = 0

    func body(content: Content) -> some View {
        let extraInset: CGFloat = {
            guard horizontalSizeClass == .regular, containerWidth > maxContentWidth + 48 else {
                return 0
            }
            return ((containerWidth - maxContentWidth) * 0.5).rounded(.down)
        }()

        content
            .contentMargins(.horizontal, extraInset > 0 ? extraInset : nil, for: .scrollContent)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { newW in
                if abs(containerWidth - newW) > 1 {
                    containerWidth = newW
                }
            }
    }
}

/// Clamped single-axis `UIScrollView` bridge for Table and Board views on iOS / iPadOS:
/// disables rubber-band pull-down above row 1 and locks orthogonal gesture axes.
private struct CurioMobileClampedScrollBridge: UIViewRepresentable {
    let axes: Axis.Set

    final class ProbeUIView: UIView {
        var axes: Axis.Set = .vertical
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            configureBackingScrollView()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            configureBackingScrollView()
        }

        private func applyClamp(to sv: UIScrollView) {
            if sv.bounces { sv.bounces = false }
            if sv.alwaysBounceVertical { sv.alwaysBounceVertical = false }
            if sv.alwaysBounceHorizontal { sv.alwaysBounceHorizontal = false }
            if !sv.isDirectionalLockEnabled { sv.isDirectionalLockEnabled = true }
        }

        func configureBackingScrollView() {
            var cursor: UIView? = superview
            var depth = 0
            while let current = cursor, depth <= 5 {
                if let sv = current as? UIScrollView {
                    applyClamp(to: sv)
                    return
                }
                for sub in current.subviews {
                    if let sv = sub as? UIScrollView {
                        applyClamp(to: sv)
                        return
                    }
                }
                cursor = current.superview
                depth += 1
            }
        }
    }

    func makeUIView(context: Context) -> ProbeUIView {
        let v = ProbeUIView(frame: .zero)
        v.isUserInteractionEnabled = false
        v.axes = axes
        return v
    }

    func updateUIView(_ uiView: ProbeUIView, context: Context) {
        uiView.axes = axes
        uiView.configureBackingScrollView()
    }
}

// MARK: - Compact Adaptive Top Navigation Title Sizing

@MainActor
public enum CurioMobileNavigationBarTypography {
    public enum TitleSizingStyle: Equatable, Sendable {
        case compactDetail
        case prominentBrandHeader
    }

    public static let baseLargeTitlePointSize: CGFloat = 22
    public static let brandLargeTitlePointSize: CGFloat = 33

    public static func largeTitleFont(
        style: TitleSizingStyle = .compactDetail,
        compatibleWith traitCollection: UITraitCollection? = nil
    ) -> UIFont {
        switch style {
        case .prominentBrandHeader:
            let base = UIFont.systemFont(ofSize: brandLargeTitlePointSize, weight: .bold)
            let metrics = UIFontMetrics(forTextStyle: .largeTitle)
            if let traitCollection {
                return metrics.scaledFont(for: base, compatibleWith: traitCollection)
            }
            return metrics.scaledFont(for: base)
        case .compactDetail:
            let base = UIFont.systemFont(ofSize: baseLargeTitlePointSize, weight: .bold)
            let metrics = UIFontMetrics(forTextStyle: .title2)
            if let traitCollection {
                return metrics.scaledFont(for: base, compatibleWith: traitCollection)
            }
            return metrics.scaledFont(for: base)
        }
    }

    public static func configureGlobalAppearance() {
        let font = largeTitleFont(style: .prominentBrandHeader)
        UINavigationBar.appearance().largeTitleTextAttributes = [.font: font]
    }

    public static func apply(
        to navBar: UINavigationBar,
        style: TitleSizingStyle = .compactDetail
    ) {
        let targetFont = largeTitleFont(style: style, compatibleWith: navBar.traitCollection)

        if !matchesFont(navBar.largeTitleTextAttributes?[.font] as? UIFont, target: targetFont) {
            var attrs = navBar.largeTitleTextAttributes ?? [:]
            attrs[.font] = targetFont
            navBar.largeTitleTextAttributes = attrs
        }

        let standard = navBar.standardAppearance
        if !matchesFont(standard.largeTitleTextAttributes[.font] as? UIFont, target: targetFont) {
            let copy = standard.copy()
            copy.largeTitleTextAttributes[.font] = targetFont
            navBar.standardAppearance = copy
        }

        if let scrollEdge = navBar.scrollEdgeAppearance,
           !matchesFont(scrollEdge.largeTitleTextAttributes[.font] as? UIFont, target: targetFont) {
            let copy = scrollEdge.copy()
            copy.largeTitleTextAttributes[.font] = targetFont
            navBar.scrollEdgeAppearance = copy
        }

        if let compact = navBar.compactAppearance,
           !matchesFont(compact.largeTitleTextAttributes[.font] as? UIFont, target: targetFont) {
            let copy = compact.copy()
            copy.largeTitleTextAttributes[.font] = targetFont
            navBar.compactAppearance = copy
        }

        configureTitleLabels(in: navBar, insideControl: false)
    }

    private static func matchesFont(_ candidate: UIFont?, target: UIFont) -> Bool {
        guard let candidate else { return false }
        return abs(candidate.pointSize - target.pointSize) < 0.05
            && candidate.fontName == target.fontName
    }

    private static func configureTitleLabels(in view: UIView, insideControl: Bool) {
        let isControl = insideControl || (view is UIControl)
        if !isControl, let label = view as? UILabel {
            if !label.adjustsFontSizeToFitWidth {
                label.adjustsFontSizeToFitWidth = true
            }
            if abs(label.minimumScaleFactor - 0.70) > 0.001 {
                label.minimumScaleFactor = 0.70
            }
            if !label.allowsDefaultTighteningForTruncation {
                label.allowsDefaultTighteningForTruncation = true
            }
        }
        for subview in view.subviews {
            configureTitleLabels(in: subview, insideControl: isControl)
        }
    }
}

private struct CurioMobileNavigationTitleSizingBridge: UIViewControllerRepresentable {
    let titleKey: String
    var style: CurioMobileNavigationBarTypography.TitleSizingStyle = .compactDetail

    final class ProbeViewController: UIViewController {
        var lastTitleKey: String = ""
        var style: CurioMobileNavigationBarTypography.TitleSizingStyle = .compactDetail
        private var lastAppliedNavBarID: ObjectIdentifier?
        private var lastAppliedStyle: CurioMobileNavigationBarTypography.TitleSizingStyle?
        private var lastAppliedTitleKey: String?
        private var lastAppliedContentSizeCategory: UIContentSizeCategory?
        private var lastAppliedSubviewCount: Int = -1

        override func viewDidLoad() {
            super.viewDidLoad()
            view.isUserInteractionEnabled = false
            view.backgroundColor = .clear
            registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: Self, _) in
                self.syncNavigationBar(force: true)
            }
        }

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            syncNavigationBar()
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            syncNavigationBar(force: true)
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            syncNavigationBar()
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            syncNavigationBar()
        }

        func syncNavigationBar(scheduleFollowUp: Bool = false, force: Bool = false) {
            guard let navBar = resolveNavigationBar() else { return }
            let navBarID = ObjectIdentifier(navBar)
            let category = traitCollection.preferredContentSizeCategory
            let subviewCount = navBar.subviews.count
            let needsApply = force
                || lastAppliedNavBarID != navBarID
                || lastAppliedStyle != style
                || lastAppliedTitleKey != lastTitleKey
                || lastAppliedContentSizeCategory != category
                || lastAppliedSubviewCount != subviewCount
            guard needsApply else { return }

            CurioMobileNavigationBarTypography.apply(to: navBar, style: style)
            lastAppliedNavBarID = navBarID
            lastAppliedStyle = style
            lastAppliedTitleKey = lastTitleKey
            lastAppliedContentSizeCategory = category
            lastAppliedSubviewCount = navBar.subviews.count

            if scheduleFollowUp {
                DispatchQueue.main.async { [weak self] in
                    guard let self, let navBar = self.resolveNavigationBar() else { return }
                    CurioMobileNavigationBarTypography.apply(to: navBar, style: self.style)
                    self.lastAppliedSubviewCount = navBar.subviews.count
                }
            }
        }

        private func resolveNavigationBar() -> UINavigationBar? {
            if let navBar = navigationController?.navigationBar {
                return navBar
            }
            var cursor: UIViewController? = parent
            while let current = cursor {
                if let nav = current as? UINavigationController {
                    return nav.navigationBar
                }
                if let navBar = current.navigationController?.navigationBar {
                    return navBar
                }
                cursor = current.parent
            }
            return nil
        }
    }

    func makeUIViewController(context: Context) -> ProbeViewController {
        let vc = ProbeViewController()
        vc.lastTitleKey = titleKey
        vc.style = style
        return vc
    }

    func updateUIViewController(_ uiViewController: ProbeViewController, context: Context) {
        let changed = (uiViewController.lastTitleKey != titleKey || uiViewController.style != style)
        guard changed else { return }
        uiViewController.lastTitleKey = titleKey
        uiViewController.style = style
        uiViewController.syncNavigationBar(scheduleFollowUp: true, force: true)
    }
}

public extension View {
    /// Applies Curio's prominent Apple Large Title brand header sizing (`33pt` bold Dynamic Type) on root Home screens.
    func curioMobileBrandNavigationTitle(_ titleKey: String = "Curio") -> some View {
        background(
            CurioMobileNavigationTitleSizingBridge(titleKey: titleKey, style: .prominentBrandHeader)
                .frame(width: 0, height: 0)
                .allowsHitTesting(false)
        )
    }

    /// Applies Curio's compact, Dynamic Type–scaled navigation title typography and automatic shrink-to-fit
    /// so long document and collection names fit cleanly at the top without oversized large-title truncation.
    func curioMobileCompactNavigationTitle(_ titleKey: String = "") -> some View {
        background(
            CurioMobileNavigationTitleSizingBridge(titleKey: titleKey)
                .frame(width: 0, height: 0)
                .allowsHitTesting(false)
        )
    }

    /// Activates Apple's native Liquid Glass variable scroll-edge blur pocket on iOS 26.0+.
    @ViewBuilder
    func curioMobileSoftScrollEdges(_ edges: Edge.Set = .all) -> some View {
        if #available(iOS 26.0, *) {
            self.scrollEdgeEffectStyle(.soft, for: edges)
        } else {
            self
        }
    }

    /// Progressive top & bottom S-curve gradient blur pocket for `List` and `Form` scroll containers,
    /// keeping navigation bars, search bars, toolbar pills, and tab bars crisp and legible while scrolling.
    func curioMobileListEdgeBlur(
        edges: Edge.Set = [.top, .bottom],
        edgeBlurLength: CGFloat = 30
    ) -> some View {
        modifier(CurioMobileListEdgeBlurModifier(edges: edges, edgeBlurLength: edgeBlurLength))
    }

    /// Constrains wide iPad `List` / `Form` scroll content to a comfortable readable column width while leaving compact iPhone widths untouched.
    func curioPadReadableColumn(maxWidth: CGFloat = 680) -> some View {
        modifier(CurioPadReadableColumnModifier(maxContentWidth: maxWidth))
    }

    /// Clamps `ScrollView` elasticity for Table and Board panes so users cannot drag or pull headers/rows into empty space.
    /// Uses native Liquid Glass soft scroll edges instead of nested offscreen `.mask` passes for crisp 120Hz scrolling.
    func curioMobileClampedScroll(axes: Axis.Set = .vertical) -> some View {
        let softEdges: Edge.Set = axes.contains(.vertical) ? .bottom : [.leading, .trailing]
        return self
            .scrollBounceBehavior(.basedOnSize, axes: axes)
            .background(
                CurioMobileClampedScrollBridge(axes: axes)
                    .frame(width: 0, height: 0)
            )
            .curioMobileSoftScrollEdges(softEdges)
    }

    /// Progressive scroll edge blur (`0% → 100%` S-curve `UIVisualEffectView` backdrop blur + feather) as content enters and leaves the viewable area,
    /// paired with always-on crisp elastic bounce on vertical and horizontal scrolls.
    func curioMobileFluidScroll(
        axes: Axis.Set = .vertical,
        edges: Edge.Set? = nil,
        edgeFadeLength: CGFloat = 28
    ) -> some View {
        let resolvedEdges: Edge.Set = edges ?? {
            var set: Edge.Set = []
            if axes.contains(.vertical) { set.formUnion([.top, .bottom]) }
            if axes.contains(.horizontal) { set.formUnion([.leading, .trailing]) }
            return set
        }()
        return modifier(
            CurioMobileFluidScrollModifier(
                axes: axes,
                edges: resolvedEdges,
                edgeFadeLength: edgeFadeLength
            )
        )
    }
}

/// Top-right `"i"` (`info.circle`) progressive-disclosure guide button that opens a calm separate sheet
/// instead of crowding main screens with multi-line footers.
public struct MobileInfoGuideButton: View {
    public let title: String
    public let summary: String
    public var steps: [(heading: String, detail: String)] = []
    public var example: String? = nil

    @State private var showSheet: Bool = false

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
            showSheet = true
        } label: {
            CurioAppleToolbarIcon("info.circle")
        }
        .accessibilityLabel("About \(title)")
        .sheet(isPresented: $showSheet) {
            MobileInfoGuideSheet(
                title: title,
                summary: summary,
                steps: steps,
                example: example
            )
            .presentationDetents([.medium, .large])
        }
    }
}

public struct MobileInfoGuideSheet: View {
    public let title: String
    public let summary: String
    public var steps: [(heading: String, detail: String)]
    public var example: String?

    @Environment(\.dismiss) private var dismiss

    public var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .padding(.vertical, 2)
                }

                if !steps.isEmpty {
                    Section {
                        ForEach(Array(steps.enumerated()), id: \.offset) { idx, step in
                            HStack(alignment: .top, spacing: 12) {
                                Text("\(idx + 1)")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Color.accentColor)
                                    .frame(width: 22, height: 22)
                                    .background(Color.accentColor.opacity(0.14), in: Circle())

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(step.heading)
                                        .font(.subheadline.weight(.semibold))
                                    Text(step.detail)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    } header: {
                        CurioMobileSectionHeader("Details")
                    }
                    .textCase(nil)
                }

                if let example, !example.isEmpty {
                    Section {
                        Text(example)
                            .font(.system(.footnote, design: .monospaced))
                            .textSelection(.enabled)
                            .padding(.vertical, 2)
                    } header: {
                        CurioMobileSectionHeader("Example")
                    }
                    .textCase(nil)
                }
            }
            .listStyle(.insetGrouped)
            .curioMobileListEdgeBlur()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        CurioAppleToolbarIcon("xmark")
                    }
                    .accessibilityLabel("Done")
                }
            }
        }
    }
}

public enum MobileScannerMode {
    case qrDevicePairing
    case catalogBarcode
    case universalBarcode

    var title: String {
        switch self {
        case .qrDevicePairing: return "Scan QR Code"
        case .catalogBarcode: return "Scan Barcode"
        case .universalBarcode: return "Scan Barcode or QR"
        }
    }

    var placeholder: String {
        switch self {
        case .qrDevicePairing: return "curio-pair://v1?…"
        case .catalogBarcode, .universalBarcode: return "9780441172719, SKU, or link…"
        }
    }

    var symbologies: [VNBarcodeSymbology] {
        switch self {
        case .qrDevicePairing:
            return [.qr, .microQR]
        case .catalogBarcode:
            return [.ean13, .ean8, .upce, .itf14, .code128, .gs1DataBar, .gs1DataBarExpanded, .gs1DataBarLimited]
        case .universalBarcode:
            return BarcodeVisionDetector.allSupportedSymbologies
        }
    }
}

/// Minimalistic camera scanner with subtle rounded corner guides and a crisp green Liquid Glass checkmark confirmation.
public struct CameraScannerSheet: View {
    public let mode: MobileScannerMode
    public var onScannedPayload: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var cameraAuthStatus: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var recognizedCheckmarkVisible: Bool = false
    @State private var showManualEntryAlert: Bool = false
    @State private var manualInput: String = ""
    @State private var isTorchOn: Bool = false

    public init(mode: MobileScannerMode, onScannedPayload: @escaping (String) -> Void) {
        self.mode = mode
        self.onScannedPayload = onScannedPayload
    }

    private var canRunLiveCamera: Bool {
        AVCaptureDevice.default(for: .video) != nil && cameraAuthStatus == .authorized
    }

    private var deviceHasTorch: Bool {
        AVCaptureDevice.default(for: .video)?.hasTorch == true
    }

    public var body: some View {
        ZStack {
            // 1. True Full-Bleed Edge-to-Edge Camera or Dark Visual Intelligence Studio Canvas
            Group {
                if canRunLiveCamera {
                    CurioFullBleedLiveBarcodeCameraView(
                        symbologies: mode.symbologies,
                        isPaused: recognizedCheckmarkVisible
                    ) { scanned, _ in
                        completeWithCheckmark(scanned)
                    }
                } else {
                    LinearGradient(
                        colors: [
                            Color(red: 0.09, green: 0.095, blue: 0.12),
                            Color(red: 0.14, green: 0.13, blue: 0.15),
                            Color(red: 0.07, green: 0.075, blue: 0.095)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .overlay {
                        RadialGradient(
                            colors: [Color(hex: "#FFD60A").opacity(0.10), Color.clear],
                            center: .center,
                            startRadius: 10,
                            endRadius: 260
                        )
                    }
                }
            }
            .ignoresSafeArea()

            // 2. Center Warm-Gold Visual Intelligence Corner Reticle + Permission Prompt
            VStack(spacing: 18) {
                ScannerCornerGuidesShape(cornerRadius: 22, armLength: 34)
                    .stroke(
                        recognizedCheckmarkVisible ? Color(hex: "#34C759") : Color(hex: "#FFD60A"),
                        style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round)
                    )
                    .frame(
                        width: mode == .qrDevicePairing ? 236 : 284,
                        height: mode == .qrDevicePairing ? 236 : 184
                    )
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 2)

                if cameraAuthStatus == .denied,
                   let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                    Button {
                        UIApplication.shared.open(settingsURL)
                    } label: {
                        Label("Allow Camera in Settings", systemImage: "camera.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background(.ultraThinMaterial, in: Capsule())
                            .environment(\.colorScheme, .dark)
                    }
                    .buttonStyle(.plain)
                }
            }
            .offset(y: -22)

            // 3. Top & Bottom Floating Liquid Glass Full-Screen Controls
            VStack {
                HStack(spacing: 12) {
                    Button {
                        setTorch(false)
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(.ultraThinMaterial).environment(\.colorScheme, .dark))
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close Scanner")

                    Spacer()

                    Text(mode.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(Capsule().fill(.ultraThinMaterial).environment(\.colorScheme, .dark))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.20), lineWidth: 0.75))

                    Spacer()

                    if deviceHasTorch {
                        Button {
                            setTorch(!isTorchOn)
                        } label: {
                            Image(systemName: isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(isTorchOn ? Color(hex: "#FFD60A") : .white)
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(.ultraThinMaterial).environment(\.colorScheme, .dark))
                                .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75))
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Toggle Flashlight")
                        .accessibilityValue(isTorchOn ? "On" : "Off")
                    } else {
                        Button {
                            pasteOrPromptManualCode()
                        } label: {
                            Image(systemName: "doc.on.clipboard")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(.ultraThinMaterial).environment(\.colorScheme, .dark))
                                .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75))
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Paste or Enter Code")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                Spacer()

                VStack(spacing: 20) {
                    Button {
                        showManualEntryAlert = true
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: mode == .qrDevicePairing ? "qrcode.viewfinder" : "barcode.viewfinder")
                                .font(.subheadline.weight(.semibold))
                            Text(
                                mode == .qrDevicePairing
                                    ? "Scan Curio Pairing QR Code"
                                    : "Scan ISBN, UPC, or Barcode"
                            )
                            .font(.subheadline.weight(.medium))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .environment(\.colorScheme, .dark)
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.26), lineWidth: 0.85))
                        .shadow(color: .black.opacity(0.24), radius: 10, y: 4)
                    }
                    .buttonStyle(.plain)

                    HStack(spacing: 40) {
                        Button {
                            pasteOrPromptManualCode()
                        } label: {
                            VStack(spacing: 6) {
                                ZStack {
                                    Circle()
                                        .fill(.ultraThinMaterial)
                                        .environment(\.colorScheme, .dark)
                                        .frame(width: 48, height: 48)
                                        .overlay(Circle().strokeBorder(Color.white.opacity(0.24), lineWidth: 0.8))
                                    Image(systemName: "doc.on.clipboard")
                                        .font(.headline.weight(.medium))
                                        .foregroundStyle(.white)
                                }
                                Text("Paste")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.white.opacity(0.92))
                            }
                            .frame(width: 66)
                        }
                        .buttonStyle(.plain)

                        Button {
                            showManualEntryAlert = true
                        } label: {
                            ZStack {
                                Circle()
                                    .strokeBorder(Color.white.opacity(0.88), lineWidth: 3.5)
                                    .frame(width: 74, height: 74)
                                Circle()
                                    .fill(Color(red: 0.96, green: 0.95, blue: 0.93))
                                    .frame(width: 60, height: 60)
                                    .shadow(color: .black.opacity(0.22), radius: 4, y: 1)
                            }
                            .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Enter Code")

                        Button {
                            showManualEntryAlert = true
                        } label: {
                            VStack(spacing: 6) {
                                ZStack {
                                    Circle()
                                        .fill(.ultraThinMaterial)
                                        .environment(\.colorScheme, .dark)
                                        .frame(width: 48, height: 48)
                                        .overlay(Circle().strokeBorder(Color.white.opacity(0.24), lineWidth: 0.8))
                                    Image(systemName: "keyboard")
                                        .font(.headline.weight(.medium))
                                        .foregroundStyle(.white)
                                }
                                Text("Type")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.white.opacity(0.92))
                            }
                            .frame(width: 66)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 22)
            }

            if recognizedCheckmarkVisible {
                ZStack {
                    Circle()
                        .fill(.ultraThinMaterial)
                        .frame(width: 74, height: 74)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.55), lineWidth: 1.2))
                        .shadow(color: .black.opacity(0.22), radius: 14, y: 6)

                    Image(systemName: "checkmark.circle.fill")
                        .font(.largeTitle.weight(.semibold))
                        .imageScale(.large)
                        .foregroundStyle(.white, Color(hex: "#34C759"))
                }
                .transition(.scale(scale: 0.82).combined(with: .opacity))
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if cameraAuthStatus == .notDetermined {
                AVCaptureDevice.requestAccess(for: .video) { granted in
                    Task { @MainActor in
                        cameraAuthStatus = granted ? .authorized : .denied
                    }
                }
            }
        }
        .onDisappear {
            setTorch(false)
        }
        .alert(mode.title, isPresented: $showManualEntryAlert) {
            TextField(mode.placeholder, text: $manualInput)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Cancel", role: .cancel) {
                manualInput = ""
            }
            Button(mode == .qrDevicePairing ? "Link" : "Auto-Fill") {
                let cleaned = manualInput.trimmingCharacters(in: .whitespacesAndNewlines)
                manualInput = ""
                guard !cleaned.isEmpty else { return }
                completeWithCheckmark(cleaned)
            }
        }
    }

    private func pasteOrPromptManualCode() {
        if let clip = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
           !clip.isEmpty {
            completeWithCheckmark(clip)
        } else {
            showManualEntryAlert = true
        }
    }

    private func setTorch(_ enabled: Bool) {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            device.torchMode = enabled ? .on : .off
            device.unlockForConfiguration()
            isTorchOn = enabled
        } catch {
            isTorchOn = false
        }
    }

    private func completeWithCheckmark(_ payload: String) {
        guard !recognizedCheckmarkVisible else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.spring(duration: 0.24, bounce: 0.25)) {
            recognizedCheckmarkVisible = true
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 340_000_000)
            onScannedPayload(payload)
            dismiss()
        }
    }
}

/// Draws four subtle rounded corner brackets without noisy dashed borders.
private struct ScannerCornerGuidesShape: Shape {
    var cornerRadius: CGFloat = 20
    var armLength: CGFloat = 28

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let r = min(cornerRadius, min(rect.width, rect.height) * 0.25)
        let arm = min(armLength, min(rect.width, rect.height) * 0.35)

        path.move(to: CGPoint(x: rect.minX, y: rect.minY + arm))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        path.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + arm, y: rect.minY))

        path.move(to: CGPoint(x: rect.maxX - arm, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r), control: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + arm))

        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - arm))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - arm, y: rect.maxY))

        path.move(to: CGPoint(x: rect.minX + arm, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r), control: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - arm))

        return path
    }
}

// MARK: - Mobile Note Cover (Large / Small), Attached Photos, Barcode Cards & Web Clip Link Sheet

public struct MobileNoteCoverBannerView: View {
    @Bindable var store: MobileWorkspaceStore
    public let note: DocumentRecord
    public var onPickReplacementCover: () -> Void

    public init(
        store: MobileWorkspaceStore,
        note: DocumentRecord,
        onPickReplacementCover: @escaping () -> Void
    ) {
        self.store = store
        self.note = note
        self.onPickReplacementCover = onPickReplacementCover
    }

    public var body: some View {
        let latest = store.documentsByID[note.id] ?? note
        if let coverMedia = latest.coverBanner {
            let coverSize = latest.coverDisplaySize ?? .large
            let height: CGFloat = (coverSize == .large) ? 188 : 88
            let radius: CGFloat = (coverSize == .large) ? 18 : 14

            ZStack(alignment: .bottomTrailing) {
                MobileVaultThumbnailView(
                    store: store,
                    mediaRef: coverMedia,
                    collectionID: latest.collectionID,
                    preferOriginal: true,
                    maxPixelDimension: 1600
                ) { uiImg in
                    Image(uiImage: uiImg)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: height)
                        .clipped()
                } placeholder: {
                    Rectangle()
                        .fill(Color(.secondarySystemGroupedBackground))
                        .frame(maxWidth: .infinity)
                        .frame(height: height)
                }
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
                )

                HStack(spacing: 6) {
                    Button {
                        let next: NoteCoverDisplaySize = (coverSize == .large) ? .small : .large
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.snappy(duration: 0.20, extraBounce: 0)) {
                            try? store.coreStore.setNoteCoverDisplaySize(next, for: note.id)
                        }
                    } label: {
                        Label(
                            coverSize == .large ? "Small" : "Large",
                            systemImage: coverSize == .large ? "rectangle.compress.vertical" : "rectangle.expand.vertical"
                        )
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.ultraThinMaterial, in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Menu {
                        ForEach(NoteCoverDisplaySize.allCases) { sz in
                            Button {
                                withAnimation(.snappy(duration: 0.20, extraBounce: 0)) {
                                    try? store.coreStore.setNoteCoverDisplaySize(sz, for: note.id)
                                }
                            } label: {
                                Label(sz.displayName, systemImage: coverSize == sz ? "checkmark" : sz.symbolName)
                            }
                        }
                        Divider()
                        Button {
                            onPickReplacementCover()
                        } label: {
                            Label("Replace Cover…", systemImage: "photo")
                        }
                        Divider()
                        Button(role: .destructive) {
                            try? store.coreStore.removeNoteCover(for: note.id)
                        } label: {
                            Label("Remove Cover", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.primary)
                            .frame(width: 28, height: 28)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                }
                .padding(10)
            }
            .animation(.snappy(duration: 0.20, extraBounce: 0), value: coverSize)
            .contextMenu {
                ForEach(NoteCoverDisplaySize.allCases) { sz in
                    Button {
                        withAnimation(.snappy(duration: 0.20, extraBounce: 0)) {
                            try? store.coreStore.setNoteCoverDisplaySize(sz, for: note.id)
                        }
                    } label: {
                        Label(sz.displayName, systemImage: coverSize == sz ? "checkmark" : sz.symbolName)
                    }
                }
                Divider()
                Button {
                    onPickReplacementCover()
                } label: {
                    Label("Replace Cover…", systemImage: "photo")
                }
                Button(role: .destructive) {
                    try? store.coreStore.removeNoteCover(for: note.id)
                } label: {
                    Label("Remove Cover", systemImage: "trash")
                }
            }
        }
    }
}

public struct MobileNoteRichAttachmentsView: View {
    @Bindable var store: MobileWorkspaceStore
    public let note: DocumentRecord
    public let bodyMarkdown: String

    public init(store: MobileWorkspaceStore, note: DocumentRecord, bodyMarkdown: String) {
        self.store = store
        self.note = note
        self.bodyMarkdown = bodyMarkdown
    }

    public var body: some View {
        let latest = store.documentsByID[note.id] ?? note
        let attachedImages = store.coreStore.noteAttachedImages(for: latest)

        if !attachedImages.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                if !attachedImages.isEmpty {
                    let cols: [GridItem] = attachedImages.count == 1
                        ? [GridItem(.flexible())]
                        : [GridItem(.adaptive(minimum: 150, maximum: 280), spacing: 10)]
                    let itemHeight: CGFloat = attachedImages.count == 1 ? 210 : 140

                    LazyVGrid(columns: cols, spacing: 10) {
                        ForEach(attachedImages, id: \.sha256) { ref in
                            ZStack(alignment: .topTrailing) {
                                MobileVaultThumbnailView(
                                    store: store,
                                    mediaRef: ref,
                                    collectionID: latest.collectionID,
                                    preferOriginal: attachedImages.count == 1,
                                    maxPixelDimension: 1200
                                ) { uiImg in
                                    Image(uiImage: uiImg)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(maxWidth: .infinity)
                                        .frame(height: itemHeight)
                                        .clipped()
                                } placeholder: {
                                    Rectangle()
                                        .fill(Color(.secondarySystemGroupedBackground))
                                        .frame(maxWidth: .infinity)
                                        .frame(height: itemHeight)
                                }
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                                )

                                Button {
                                    try? store.coreStore.removeAttachedImageFromNote(sha256: ref.sha256, noteID: note.id)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(.primary)
                                        .frame(width: 24, height: 24)
                                        .background(.ultraThinMaterial, in: Circle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Remove Attached Image")
                                .padding(8)
                            }
                            .contextMenu {
                                Button {
                                    try? store.coreStore.setDocumentCoverBanner(ref, for: note.id)
                                    if (store.documentsByID[note.id]?.coverDisplaySize) == nil {
                                        try? store.coreStore.setNoteCoverDisplaySize(.large, for: note.id)
                                    }
                                } label: {
                                    Label("Use as Note Cover", systemImage: "photo.artframe")
                                }
                                Divider()
                                Button(role: .destructive) {
                                    try? store.coreStore.removeAttachedImageFromNote(sha256: ref.sha256, noteID: note.id)
                                } label: {
                                    Label("Remove Image", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

public struct MobileNoteWebClipPickerSheet: View {
    @Bindable var store: MobileWorkspaceStore
    public var onSelectClipLink: (String, CurioNoteInlineLinkTarget) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchQuery: String = ""

    public init(
        store: MobileWorkspaceStore,
        onSelectClipLink: @escaping (String, CurioNoteInlineLinkTarget) -> Void
    ) {
        self.store = store
        self.onSelectClipLink = onSelectClipLink
    }

    public var body: some View {
        let clips = store.coreStore.unlockedWebClipDocuments(matching: searchQuery, limit: 50)

        NavigationStack {
            List {
                if clips.isEmpty {
                    ContentUnavailableView(
                        "No Saved Web Clips",
                        systemImage: "globe",
                        description: Text("Save pages from Safari with the Curio Share Extension to link them in notes.")
                    )
                } else {
                    Section {
                        ForEach(clips, id: \.doc.id) { item in
                            Button {
                                onSelectClipLink(item.title, .document(qualifier: item.doc.shortID))
                                dismiss()
                            } label: {
                                HStack(spacing: 12) {
                                    CurioMobileBadgeIcon(systemName: "globe", colorHex: item.col.accentHex, size: 28)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title).font(.body).foregroundStyle(.primary)
                                        Text(item.subtitle).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .curioMobileListEdgeBlur()
            .searchable(text: $searchQuery, prompt: "Search web clips…")
            .navigationTitle("Link Web Clip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { CurioAppleToolbarIcon("xmark") }
                }
            }
        }
    }
}

public enum MobileNoteEditorAction {
    case toggleChecklist
    case applyLinePrefix(String)
    case wrapSelection(prefix: String, suffix: String, placeholder: String)
    case insertInlineText(String)
    case insertInlineLink(displayTitle: String, target: CurioNoteInlineLinkTarget)
    case insertBlock(CurioNoteCanvasBlock.Kind)
    case promoteSelectionToDocument
}

public struct MobileAppleNotesEditorView: UIViewRepresentable {
    @Binding public var text: String
    @Binding public var dynamicHeight: CGFloat
    public var showsPlaceholder: Bool = true
    public var minimumMeasuredHeight: CGFloat = 260
    public var focusTrigger: Int
    @Binding public var pendingAction: (id: UUID, action: MobileNoteEditorAction)?
    public var onBecameFocused: () -> Void = {}
    public var onInsertVisualBlock: (String, String, CurioNoteCanvasBlock.Kind) -> Void
    public var onActivateLink: (CurioNoteInlineLinkTarget, String) -> Void
    public var paragraphBlockID: UUID
    public var onPromoteSelection: (CurioNoteSelectionAnalysis) -> Void

    public init(
        text: Binding<String>,
        dynamicHeight: Binding<CGFloat>,
        showsPlaceholder: Bool = true,
        minimumMeasuredHeight: CGFloat = 260,
        focusTrigger: Int,
        pendingAction: Binding<(id: UUID, action: MobileNoteEditorAction)?>,
        onBecameFocused: @escaping () -> Void = {},
        onInsertVisualBlock: @escaping (String, String, CurioNoteCanvasBlock.Kind) -> Void,
        onActivateLink: @escaping (CurioNoteInlineLinkTarget, String) -> Void,
        paragraphBlockID: UUID = UUID(),
        onPromoteSelection: @escaping (CurioNoteSelectionAnalysis) -> Void = { _ in }
    ) {
        self._text = text
        self._dynamicHeight = dynamicHeight
        self.showsPlaceholder = showsPlaceholder
        self.minimumMeasuredHeight = minimumMeasuredHeight
        self.focusTrigger = focusTrigger
        self._pendingAction = pendingAction
        self.onBecameFocused = onBecameFocused
        self.onInsertVisualBlock = onInsertVisualBlock
        self.onActivateLink = onActivateLink
        self.paragraphBlockID = paragraphBlockID
        self.onPromoteSelection = onPromoteSelection
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    public func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.delegate = context.coordinator
        tv.isScrollEnabled = false
        tv.backgroundColor = .clear
        tv.textContainerInset = UIEdgeInsets(top: 2, left: 0, bottom: 10, right: 0)
        tv.textContainer.lineFragmentPadding = 0
        tv.textContainer.widthTracksTextView = true
        tv.textContainer.lineBreakMode = .byWordWrapping
        tv.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        tv.setContentHuggingPriority(.defaultLow, for: .horizontal)
        tv.smartQuotesType = .no
        tv.smartDashesType = .no
        tv.font = UIFont.systemFont(ofSize: 16, weight: .regular)
        tv.textColor = .label
        tv.linkTextAttributes = [
            .foregroundColor: UIColor.systemBlue
        ]

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = context.coordinator
        tv.addGestureRecognizer(tap)

        context.coordinator.hydrateAttributedMarkdown(text, into: tv)
        context.coordinator.recalculateHeight(for: tv)
        return tv
    }

    public func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let proposedWidth = proposal.width, proposedWidth.isFinite, proposedWidth > 40 else {
            return nil
        }
        let fitted = uiView.sizeThatFits(CGSize(width: proposedWidth, height: .greatestFiniteMagnitude))
        let minH = minimumMeasuredHeight
        let pad: CGFloat = minH >= 200 ? 32 : 8
        return CGSize(width: proposedWidth, height: max(minH, ceil(fitted.height) + pad))
    }

    public func updateUIView(_ uiView: UITextView, context: Context) {
        context.coordinator.parent = self
        if !context.coordinator.isMutatingFromDelegate {
            let currentSerialized = CurioNoteRichTextAttributedCodec.serializeMarkdown(from: uiView.textStorage)
            if currentSerialized != text {
                let sel = uiView.selectedRange
                context.coordinator.hydrateAttributedMarkdown(text, into: uiView)
                if sel.location + sel.length <= (uiView.text as NSString).length {
                    uiView.selectedRange = sel
                }
                context.coordinator.recalculateHeight(for: uiView)
            }
        }

        if context.coordinator.lastFocusTrigger != focusTrigger {
            context.coordinator.lastFocusTrigger = focusTrigger
            uiView.becomeFirstResponder()
            context.coordinator.parent.onBecameFocused()
        }

        if let cmd = pendingAction, context.coordinator.lastActionID != cmd.id {
            context.coordinator.lastActionID = cmd.id
            let action = cmd.action
            DispatchQueue.main.async {
                context.coordinator.performAction(action, on: uiView)
                self.pendingAction = nil
            }
        }
    }

    @MainActor
    public final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: MobileAppleNotesEditorView
        var isMutatingFromDelegate: Bool = false
        var lastFocusTrigger: Int = 0
        var lastActionID: UUID?

        init(parent: MobileAppleNotesEditorView) {
            self.parent = parent
        }

        private var baseTypingAttributes: [NSAttributedString.Key: Any] {
            let para = NSMutableParagraphStyle()
            para.lineSpacing = 5
            para.paragraphSpacing = 4
            return [
                .font: UIFont.systemFont(ofSize: 16, weight: .regular),
                .foregroundColor: UIColor.label,
                .paragraphStyle: para
            ]
        }

        public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }

        func hydrateAttributedMarkdown(_ markdown: String, into tv: UITextView) {
            let attr = CurioNoteRichTextAttributedCodec.makeAttributedString(from: markdown)
            tv.textStorage.setAttributedString(attr)
            applyTypography(to: tv)
        }

        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard let tv = recognizer.view as? UITextView else { return }
            let loc = recognizer.location(in: tv)
            let fullNS = (tv.text ?? "") as NSString
            guard fullNS.length > 0 else { return }

            // 1. Full-element single-tap hit test across EVERY fragment rect of the blue link
            let lm = tv.layoutManager
            let tc = tv.textContainer
            let storage = tv.textStorage
            lm.ensureLayout(for: tc)
            let containerPt = CGPoint(
                x: loc.x - tv.textContainerInset.left,
                y: loc.y - tv.textContainerInset.top
            )
            for item in CurioNoteRichTextAttributedCodec.extractLinkRanges(from: storage) where NSMaxRange(item.range) <= fullNS.length {
                let glyphRange = lm.glyphRange(forCharacterRange: item.range, actualCharacterRange: nil)
                var hit = false
                lm.enumerateEnclosingRects(
                    forGlyphRange: glyphRange,
                    withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                    in: tc
                ) { rect, stop in
                    if rect.insetBy(dx: -7, dy: -6).contains(containerPt) {
                        hit = true
                        stop.pointee = true
                    }
                }
                if hit, let decoded = CurioNoteInlineLinkTarget.decode(from: item.url) {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    let visibleTitle = fullNS.substring(with: item.range)
                    parent.onActivateLink(decoded, visibleTitle)
                    return
                }
            }

            // 2. 1-tap toggle on Apple Notes checklist circles (`○ ` / `◉ `)
            guard loc.x <= 36, let pos = tv.closestPosition(to: loc) else { return }
            let charOffset = min(max(0, tv.offset(from: tv.beginningOfDocument, to: pos)), fullNS.length - 1)
            let lineRange = fullNS.lineRange(for: NSRange(location: charOffset, length: 0))
            let lineStr = fullNS.substring(with: lineRange)
            let pairs: [(from: String, to: String)] = [
                ("○ ", "◉ "),
                ("◉ ", "○ "),
                ("- [ ] ", "- [x] "),
                ("- [x] ", "- [ ] ")
            ]
            for pair in pairs where lineStr.hasPrefix(pair.from) {
                let prefixLen = (pair.from as NSString).length
                let replaceRange = NSRange(location: lineRange.location, length: prefixLen)
                tv.textStorage.replaceCharacters(in: replaceRange, with: pair.to)
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                textViewDidChange(tv)
                return
            }
        }

        public func textViewDidBeginEditing(_ textView: UITextView) {
            parent.onBecameFocused()
        }

        public func textViewDidChangeSelection(_ textView: UITextView) {
            if textView.selectedRange.length == 0 {
                textView.typingAttributes = baseTypingAttributes
            }
        }

        public func textViewDidChange(_ textView: UITextView) {
            isMutatingFromDelegate = true
            applyTypography(to: textView)
            parent.text = CurioNoteRichTextAttributedCodec.serializeMarkdown(from: textView.textStorage)
            recalculateHeight(for: textView)
            isMutatingFromDelegate = false
        }

        public func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            guard text == "\n", range.length == 0 else { return true }
            let ns = (textView.text ?? "") as NSString
            guard range.location <= ns.length else { return true }
            let lineRange = ns.lineRange(for: NSRange(location: range.location, length: 0))
            let rawLine = ns.substring(with: lineRange).replacingOccurrences(of: "\n", with: "")
            let continuations: [(match: String, next: String)] = [
                ("○ ", "○ "),
                ("◉ ", "○ "),
                ("- [ ] ", "- [ ] "),
                ("- [x] ", "- [ ] "),
                ("• ", "• "),
                ("- ", "- ")
            ]
            for item in continuations where rawLine.hasPrefix(item.match) {
                let rem = String(rawLine.dropFirst(item.match.count)).trimmingCharacters(in: .whitespaces)
                if rem.isEmpty {
                    let r = NSRange(location: lineRange.location, length: (rawLine as NSString).length)
                    textView.textStorage.replaceCharacters(in: r, with: "")
                    textView.selectedRange = NSRange(location: lineRange.location, length: 0)
                    textViewDidChange(textView)
                    return false
                } else if range.location >= lineRange.location + (item.match as NSString).length {
                    let insert = NSAttributedString(string: "\n" + item.next, attributes: baseTypingAttributes)
                    textView.textStorage.replaceCharacters(in: range, with: insert)
                    textView.selectedRange = NSRange(location: range.location + insert.length, length: 0)
                    textView.typingAttributes = baseTypingAttributes
                    textViewDidChange(textView)
                    return false
                }
            }
            textView.typingAttributes = baseTypingAttributes
            return true
        }

        func performAction(_ action: MobileNoteEditorAction, on tv: UITextView) {
            let ns = (tv.text ?? "") as NSString
            let sel = tv.selectedRange
            let safeLoc = min(sel.location, ns.length)

            switch action {
            case .toggleChecklist:
                if ns.length == 0 {
                    tv.textStorage.replaceCharacters(in: NSRange(location: 0, length: 0), with: NSAttributedString(string: "○ ", attributes: baseTypingAttributes))
                    tv.selectedRange = NSRange(location: 2, length: 0)
                    textViewDidChange(tv)
                    return
                }
                let lineRange = ns.lineRange(for: NSRange(location: safeLoc, length: 0))
                let lineStr = ns.substring(with: lineRange)
                if lineStr.hasPrefix("○ ") || lineStr.hasPrefix("◉ ") {
                    tv.textStorage.replaceCharacters(in: NSRange(location: lineRange.location, length: 2), with: "")
                } else {
                    tv.textStorage.replaceCharacters(in: NSRange(location: lineRange.location, length: 0), with: NSAttributedString(string: "○ ", attributes: baseTypingAttributes))
                    tv.selectedRange = NSRange(location: safeLoc + 2, length: sel.length)
                }
                textViewDidChange(tv)

            case .applyLinePrefix(let prefix):
                if ns.length == 0 {
                    tv.textStorage.replaceCharacters(in: NSRange(location: 0, length: 0), with: NSAttributedString(string: prefix, attributes: baseTypingAttributes))
                    tv.selectedRange = NSRange(location: (prefix as NSString).length, length: 0)
                    textViewDidChange(tv)
                    return
                }
                let lineRange = ns.lineRange(for: NSRange(location: safeLoc, length: 0))
                let lineStr = ns.substring(with: lineRange)
                if lineStr.hasPrefix(prefix) {
                    tv.textStorage.replaceCharacters(in: NSRange(location: lineRange.location, length: (prefix as NSString).length), with: "")
                } else {
                    var oldLen = 0
                    for cand in ["### ", "## ", "# ", "• "] where lineStr.hasPrefix(cand) {
                        oldLen = (cand as NSString).length
                        break
                    }
                    tv.textStorage.replaceCharacters(in: NSRange(location: lineRange.location, length: oldLen), with: NSAttributedString(string: prefix, attributes: baseTypingAttributes))
                }
                textViewDidChange(tv)

            case .wrapSelection(let prefix, let suffix, let placeholder):
                if sel.length > 0 && sel.location + sel.length <= ns.length {
                    let sub = ns.substring(with: sel)
                    let rep = prefix + sub + suffix
                    tv.textStorage.replaceCharacters(in: sel, with: NSAttributedString(string: rep, attributes: baseTypingAttributes))
                    tv.selectedRange = NSRange(location: sel.location + (rep as NSString).length, length: 0)
                } else {
                    let rep = prefix + placeholder + suffix
                    tv.textStorage.replaceCharacters(in: NSRange(location: safeLoc, length: 0), with: NSAttributedString(string: rep, attributes: baseTypingAttributes))
                    tv.selectedRange = NSRange(location: safeLoc + (prefix as NSString).length, length: (placeholder as NSString).length)
                }
                textViewDidChange(tv)

            case .insertInlineText(let snippet):
                let prev = safeLoc > 0 ? ns.substring(with: NSRange(location: safeLoc - 1, length: 1)) : ""
                let needsSpace = safeLoc > 0 && !snippet.hasPrefix("\n") && prev != " " && prev != "\n"
                let payload = (needsSpace ? " " : "") + snippet
                let replaceRange = NSRange(location: safeLoc, length: min(sel.length, ns.length - safeLoc))
                tv.textStorage.replaceCharacters(in: replaceRange, with: NSAttributedString(string: payload, attributes: baseTypingAttributes))
                tv.selectedRange = NSRange(location: safeLoc + (payload as NSString).length, length: 0)
                textViewDidChange(tv)

            case .insertInlineLink(let displayTitle, let target):
                let cleanTitle = displayTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cleanTitle.isEmpty, let encodedURL = target.encodedAttributeURL() else { return }
                let storage = tv.textStorage
                let safeInsertLoc = CurioNoteRichTextAttributedCodec.safeSplitLocation(in: storage, proposedUTF16Location: safeLoc)
                let prevChar = safeInsertLoc > 0 ? (storage.string as NSString).substring(with: NSRange(location: safeInsertLoc - 1, length: 1)) : ""
                let composite = NSMutableAttributedString()
                if safeInsertLoc > 0 && prevChar != " " && prevChar != "\n" {
                    composite.append(NSAttributedString(string: " ", attributes: baseTypingAttributes))
                }
                var linkAttrs = baseTypingAttributes
                linkAttrs[.font] = UIFont.systemFont(ofSize: 16, weight: .medium)
                linkAttrs[.foregroundColor] = UIColor.systemBlue
                linkAttrs[CurioNoteRichTextAttributedCodec.linkTargetAttributeKey] = encodedURL
                linkAttrs[.link] = encodedURL
                composite.append(NSAttributedString(string: cleanTitle, attributes: linkAttrs))
                composite.append(NSAttributedString(string: " ", attributes: baseTypingAttributes))
                let replaceLen = (safeInsertLoc == safeLoc) ? min(sel.length, storage.length - safeInsertLoc) : 0
                storage.replaceCharacters(in: NSRange(location: safeInsertLoc, length: replaceLen), with: composite)
                tv.selectedRange = NSRange(location: safeInsertLoc + composite.length, length: 0)
                tv.typingAttributes = baseTypingAttributes
                textViewDidChange(tv)

            case .insertBlock(let kind):
                let parts = CurioNoteRichTextAttributedCodec.splitMarkdown(from: tv.textStorage, at: safeLoc)
                parent.onInsertVisualBlock(parts.before, parts.after, kind)

            case .promoteSelectionToDocument:
                requestSelectionPromotion(from: tv, overrideRange: nil)
            }
        }

        public func textView(
            _ textView: UITextView,
            editMenuForTextIn range: NSRange,
            suggestedActions: [UIMenuElement]
        ) -> UIMenu? {
            guard !textView.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return UIMenu(children: suggestedActions)
            }
            let promoteAction = UIAction(
                title: "Turn into Item…",
                image: UIImage(systemName: "doc.badge.plus")
            ) { [weak self, weak textView] _ in
                guard let self, let textView else { return }
                self.requestSelectionPromotion(from: textView, overrideRange: range)
            }
            return UIMenu(children: [promoteAction] + suggestedActions)
        }

        func requestSelectionPromotion(from tv: UITextView, overrideRange: NSRange?) {
            guard let slice = CurioNoteRichTextAttributedCodec.sliceSelection(
                from: tv.textStorage,
                selectedRange: overrideRange ?? tv.selectedRange,
                paragraphBlockID: parent.paragraphBlockID
            ),
            let analysis = CurioNoteSelectionPromotionEngine.analyze(slice) else {
                return
            }
            parent.onPromoteSelection(analysis)
        }

        func recalculateHeight(for tv: UITextView) {
            let w = max(240, tv.bounds.width > 10 ? tv.bounds.width : 340)
            let fitted = tv.sizeThatFits(CGSize(width: w, height: .greatestFiniteMagnitude)).height
            let minH = parent.minimumMeasuredHeight
            let target = max(minH, ceil(fitted) + (minH >= 200 ? 36 : 8))
            if abs(parent.dynamicHeight - target) > 2 {
                DispatchQueue.main.async { self.parent.dynamicHeight = target }
            }
        }

        func applyTypography(to tv: UITextView) {
            guard tv.markedTextRange == nil else { return }
            let storage = tv.textStorage
            let fullNS = storage.string as NSString
            let fullRange = NSRange(location: 0, length: fullNS.length)
            let baseAttrs = baseTypingAttributes
            tv.typingAttributes = baseAttrs
            guard fullRange.length > 0 else { return }
            let preservedLinks = CurioNoteRichTextAttributedCodec.extractLinkRanges(from: storage)
            storage.beginEditing()
            storage.setAttributes(baseAttrs, range: fullRange)
            var idx = 0
            while idx < fullNS.length {
                let lineRange = fullNS.lineRange(for: NSRange(location: idx, length: 0))
                let line = fullNS.substring(with: lineRange)
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("# ") {
                    storage.addAttribute(.font, value: UIFont.systemFont(ofSize: 20, weight: .semibold), range: lineRange)
                } else if trimmed.hasPrefix("## ") {
                    storage.addAttribute(.font, value: UIFont.systemFont(ofSize: 17.5, weight: .medium), range: lineRange)
                } else if trimmed.hasPrefix("### ") {
                    storage.addAttribute(.font, value: UIFont.systemFont(ofSize: 16.5, weight: .medium), range: lineRange)
                } else if trimmed.hasPrefix("◉ ") || trimmed.hasPrefix("- [x] ") || trimmed.hasPrefix("- [X] ") {
                    storage.addAttributes([.foregroundColor: UIColor.secondaryLabel, .strikethroughStyle: NSUnderlineStyle.single.rawValue, .strikethroughColor: UIColor.tertiaryLabel], range: lineRange)
                    let marker = trimmed.hasPrefix("◉ ") ? "◉" : "- [x]"
                    let mRange = (line as NSString).range(of: marker, options: .caseInsensitive)
                    if mRange.location != NSNotFound {
                        storage.addAttributes([.foregroundColor: UIColor.systemOrange, .font: UIFont.systemFont(ofSize: 17, weight: .semibold), .strikethroughStyle: 0], range: NSRange(location: lineRange.location + mRange.location, length: mRange.length))
                    }
                } else if trimmed.hasPrefix("○ ") || trimmed.hasPrefix("- [ ] ") {
                    let marker = trimmed.hasPrefix("○ ") ? "○" : "- [ ]"
                    let mRange = (line as NSString).range(of: marker)
                    if mRange.location != NSNotFound {
                        storage.addAttributes([.foregroundColor: UIColor.secondaryLabel, .font: UIFont.systemFont(ofSize: 17, weight: .medium)], range: NSRange(location: lineRange.location + mRange.location, length: mRange.length))
                    }
                }
                idx = NSMaxRange(lineRange)
            }
            for item in preservedLinks where NSMaxRange(item.range) <= fullNS.length {
                let currentFont = (storage.attribute(.font, at: item.range.location, effectiveRange: nil) as? UIFont) ?? UIFont.systemFont(ofSize: 16, weight: .medium)
                storage.addAttributes([CurioNoteRichTextAttributedCodec.linkTargetAttributeKey: item.url, .link: item.url, .foregroundColor: UIColor.systemBlue, .font: UIFont.systemFont(ofSize: currentFont.pointSize, weight: .medium)], range: item.range)
            }
            storage.endEditing()
        }
    }
}
