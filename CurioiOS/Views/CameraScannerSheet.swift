import AVFoundation
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit
import Vision
import VisionKit

public extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 3:
            (r, g, b) = ((int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (r, g, b) = (int >> 16, int >> 8 & 0xFF, int & 0xFF)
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
}

/// Standard-capitalization section header (never ALL CAPS) matching Mac `CurioSectionHeader`.
public struct CurioMobileSectionHeader: View {
    public let title: String

    public init(_ title: String) {
        self.title = title
    }

    public var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .textCase(nil)
    }
}

/// Crisp Apple System Settings rounded-square badge icon matching Mac `CurioSettingsBadgeIcon`.
public struct CurioMobileBadgeIcon: View {
    public let systemName: String
    public let colorHex: String
    public var size: CGFloat = 29

    public init(systemName: String, colorHex: String, size: CGFloat = 29) {
        self.systemName = systemName
        self.colorHex = colorHex
        self.size = size
    }

    public var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                Color(hex: colorHex).gradient,
                in: RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
            )
            .accessibilityHidden(true)
    }
}

// MARK: - iOS / iPadOS Progressive Scroll Edge Fade & Crisp Boundary Bounce System

private struct CurioMobileScrollGeometrySnapshot: Equatable, Sendable {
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

    var topProgress: CGFloat { min(1, max(0, rawTopScrolled / 22.0)) }
    var bottomProgress: CGFloat { min(1, max(0, rawBottomRemaining / 22.0)) }
    var leadingProgress: CGFloat { min(1, max(0, rawLeadingScrolled / 20.0)) }
    var trailingProgress: CGFloat { min(1, max(0, rawTrailingRemaining / 20.0)) }
}

private struct CurioMobileElasticScrollBridge: UIViewRepresentable {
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

        func configureBackingScrollView() {
            var cursor: UIView? = superview
            var depth = 0
            while let current = cursor, depth <= 5 {
                if let sv = current as? UIScrollView {
                    sv.bounces = true
                    if axes.contains(.vertical) && !sv.alwaysBounceVertical {
                        sv.alwaysBounceVertical = true
                    }
                    if axes.contains(.horizontal) && !sv.alwaysBounceHorizontal {
                        sv.alwaysBounceHorizontal = true
                    }
                    sv.decelerationRate = .normal
                    return
                }
                for sub in current.subviews {
                    if let sv = sub as? UIScrollView {
                        sv.bounces = true
                        if axes.contains(.vertical) && !sv.alwaysBounceVertical {
                            sv.alwaysBounceVertical = true
                        }
                        if axes.contains(.horizontal) && !sv.alwaysBounceHorizontal {
                            sv.alwaysBounceHorizontal = true
                        }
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

private struct CurioMobileScrollEdgeOverlay: View {
    let activeTop: CGFloat
    let activeBottom: CGFloat
    let activeLeading: CGFloat
    let activeTrailing: CGFloat
    let edgeBlurLength: CGFloat

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    private var surfaceTint: Color {
        Color(.systemGroupedBackground)
    }

    private var verticalFeather: CGFloat {
        max(24.0, min(36.0, edgeBlurLength))
    }

    private var horizontalFeather: CGFloat {
        max(16.0, min(30.0, edgeBlurLength))
    }

    var body: some View {
        GeometryReader { geo in
            let w = max(1.0, geo.size.width)
            let h = max(1.0, geo.size.height)
            let safeTop = max(0.0, geo.safeAreaInsets.top)
            let safeBottom = max(0.0, geo.safeAreaInsets.bottom)

            ZStack {
                if activeTop > 0.01, safeTop > 0 {
                    topPocketStrip(width: w, safeTop: safeTop)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .offset(y: -safeTop)
                }

                if activeBottom > 0.01, safeBottom > 0 {
                    bottomPocketStrip(width: w, safeBottom: safeBottom)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .offset(y: safeBottom)
                }

                if activeLeading > 0.01, !reduceTransparency {
                    horizontalStrip(direction: .leading, height: h, progress: activeLeading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if activeTrailing > 0.01, !reduceTransparency {
                    horizontalStrip(direction: .trailing, height: h, progress: activeTrailing)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .frame(width: w, height: h)
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func topPocketStrip(width: CGFloat, safeTop: CGFloat) -> some View {
        let feather = verticalFeather
        let totalHeight = safeTop + feather
        let solidRatio = totalHeight > 0 ? min(0.86, max(0.14, (safeTop - 2.0) / totalHeight)) : 0.16
        let engageOpacity = Double(min(1.0, activeTop * 1.75))
        let peakTint: Double = safeTop > 0 ? (colorScheme == .dark ? 0.80 : 0.78) : 0.66

        if reduceTransparency {
            if safeTop > 0 {
                VStack(spacing: 0) {
                    Rectangle()
                        .fill(surfaceTint)
                        .frame(height: safeTop)
                    Rectangle()
                        .fill(Color.primary.opacity(0.12))
                        .frame(height: 0.5)
                }
                .frame(width: width)
                .opacity(Double(min(1.0, activeTop * 2.4)))
            }
        } else {
            ZStack(alignment: .top) {
                CurioMobileProgressiveBlurView(
                    direction: .top,
                    solidFraction: solidRatio,
                    blurStyle: .systemChromeMaterial
                )

                LinearGradient(
                    stops: [
                        .init(color: surfaceTint.opacity(peakTint), location: 0.0),
                        .init(color: surfaceTint.opacity(peakTint * 0.92), location: solidRatio),
                        .init(color: surfaceTint.opacity(peakTint * 0.62), location: solidRatio + (1.0 - solidRatio) * 0.28),
                        .init(color: surfaceTint.opacity(peakTint * 0.30), location: solidRatio + (1.0 - solidRatio) * 0.58),
                        .init(color: surfaceTint.opacity(peakTint * 0.08), location: solidRatio + (1.0 - solidRatio) * 0.84),
                        .init(color: surfaceTint.opacity(0.0), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .frame(width: width, height: totalHeight)
            .opacity(engageOpacity)
        }
    }

    @ViewBuilder
    private func bottomPocketStrip(width: CGFloat, safeBottom: CGFloat) -> some View {
        let feather = verticalFeather
        let totalHeight = safeBottom + feather
        let solidRatio = totalHeight > 0 ? min(0.86, max(0.14, (safeBottom - 2.0) / totalHeight)) : 0.16
        let featherSpan = 1.0 - solidRatio
        let engageOpacity = Double(min(1.0, activeBottom * 1.75))
        let peakTint: Double = safeBottom > 0 ? (colorScheme == .dark ? 0.78 : 0.76) : 0.64

        if reduceTransparency {
            if safeBottom > 0 {
                VStack(spacing: 0) {
                    Rectangle()
                        .fill(Color.primary.opacity(0.12))
                        .frame(height: 0.5)
                    Rectangle()
                        .fill(surfaceTint)
                        .frame(height: safeBottom)
                }
                .frame(width: width)
                .opacity(Double(min(1.0, activeBottom * 2.4)))
            }
        } else {
            ZStack(alignment: .bottom) {
                CurioMobileProgressiveBlurView(
                    direction: .bottom,
                    solidFraction: solidRatio,
                    blurStyle: .systemChromeMaterial
                )

                LinearGradient(
                    stops: [
                        .init(color: surfaceTint.opacity(0.0), location: 0.0),
                        .init(color: surfaceTint.opacity(peakTint * 0.08), location: featherSpan * 0.16),
                        .init(color: surfaceTint.opacity(peakTint * 0.30), location: featherSpan * 0.42),
                        .init(color: surfaceTint.opacity(peakTint * 0.62), location: featherSpan * 0.72),
                        .init(color: surfaceTint.opacity(peakTint * 0.92), location: featherSpan),
                        .init(color: surfaceTint.opacity(peakTint), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .frame(width: width, height: totalHeight)
            .opacity(engageOpacity)
        }
    }

    private func horizontalStrip(
        direction: CurioMobileProgressiveBlurView.EdgeDirection,
        height: CGFloat,
        progress: CGFloat
    ) -> some View {
        let w = horizontalFeather
        let isLeading = (direction == .leading)
        return ZStack(alignment: isLeading ? .leading : .trailing) {
            CurioMobileProgressiveBlurView(
                direction: direction,
                solidFraction: 0.12,
                blurStyle: .systemThinMaterial
            )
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
        .frame(width: w, height: height)
        .opacity(Double(min(1.0, progress * 1.4)))
    }
}

public struct CurioMobileFluidScrollModifier: ViewModifier {
    public let axes: Axis.Set
    public let edges: Edge.Set
    public let edgeFadeLength: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var snapshot = CurioMobileScrollGeometrySnapshot()
    @State private var boundaryBumpX: CGFloat = 0
    @State private var boundaryBumpY: CGFloat = 0
    @State private var lastHapticTime: TimeInterval = 0

    public init(axes: Axis.Set, edges: Edge.Set, edgeFadeLength: CGFloat) {
        self.axes = axes
        self.edges = edges
        self.edgeFadeLength = edgeFadeLength
    }

    private var activeTop: CGFloat { edges.contains(.top) ? snapshot.topProgress : 0 }
    private var activeBottom: CGFloat { edges.contains(.bottom) ? snapshot.bottomProgress : 0 }
    private var activeLeading: CGFloat { edges.contains(.leading) ? snapshot.leadingProgress : 0 }
    private var activeTrailing: CGFloat { edges.contains(.trailing) ? snapshot.trailingProgress : 0 }

    @ViewBuilder
    public func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .scrollBounceBehavior(.always, axes: axes)
                .curioMobileSoftScrollEdges(edges)
                .background(CurioMobileElasticScrollBridge(axes: axes))
        } else {
            content
                .scrollBounceBehavior(.always, axes: axes)
                .curioMobileSoftScrollEdges(edges)
                .background(CurioMobileElasticScrollBridge(axes: axes))
                .onScrollGeometryChange(for: CurioMobileScrollGeometrySnapshot.self) { geo in
                    CurioMobileScrollGeometrySnapshot(from: geo)
                } action: { oldVal, newVal in
                    snapshot = newVal
                    handleBoundaryArrival(from: oldVal, to: newVal)
                }
                .offset(x: boundaryBumpX, y: boundaryBumpY)
                .overlay {
                    CurioMobileScrollEdgeOverlay(
                        activeTop: activeTop,
                        activeBottom: activeBottom,
                        activeLeading: activeLeading,
                        activeTrailing: activeTrailing,
                        edgeBlurLength: edgeFadeLength
                    )
                }
        }
    }

    private func handleBoundaryArrival(from oldVal: CurioMobileScrollGeometrySnapshot, to newVal: CurioMobileScrollGeometrySnapshot) {
        guard oldVal.contentHeight > 0 || oldVal.contentWidth > 0,
              abs(oldVal.contentHeight - newVal.contentHeight) < 1.0,
              abs(oldVal.contentWidth - newVal.contentWidth) < 1.0 else {
            return
        }

        if newVal.rawBottomRemaining < -1.5 || newVal.rawTopScrolled < -1.5 {
            if boundaryBumpY != 0 { boundaryBumpY = 0 }
        }
        if newVal.rawTrailingRemaining < -1.5 || newVal.rawLeadingScrolled < -1.5 {
            if boundaryBumpX != 0 { boundaryBumpX = 0 }
        }

        let now = ProcessInfo.processInfo.systemUptime

        if axes.contains(.vertical) {
            let dy = newVal.offsetY - oldVal.offsetY
            let hitBottom = oldVal.rawBottomRemaining > 2.0 && newVal.rawBottomRemaining <= 0.5 && dy > 2.0
            let hitTop = oldVal.rawTopScrolled > 2.0 && newVal.rawTopScrolled <= 0.5 && dy < -2.0
            if hitBottom || hitTop {
                fireSoftBoundaryTick(at: now)
                if !reduceMotion && newVal.rawBottomRemaining >= -0.5 && newVal.rawTopScrolled >= -0.5 {
                    let imp = min(4.5, max(2.0, abs(dy) * 0.24)) * (hitBottom ? -1 : 1)
                    withAnimation(.interpolatingSpring(stiffness: 420, damping: 24)) { boundaryBumpY = imp }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.055) {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.74)) { boundaryBumpY = 0 }
                    }
                }
            }
        }

        if axes.contains(.horizontal) {
            let dx = newVal.offsetX - oldVal.offsetX
            let hitTrailing = oldVal.rawTrailingRemaining > 2.0 && newVal.rawTrailingRemaining <= 0.5 && dx > 2.0
            let hitLeading = oldVal.rawLeadingScrolled > 2.0 && newVal.rawLeadingScrolled <= 0.5 && dx < -2.0
            if hitTrailing || hitLeading {
                fireSoftBoundaryTick(at: now)
                if !reduceMotion && newVal.rawTrailingRemaining >= -0.5 && newVal.rawLeadingScrolled >= -0.5 {
                    let imp = min(4.5, max(2.0, abs(dx) * 0.24)) * (hitTrailing ? -1 : 1)
                    withAnimation(.interpolatingSpring(stiffness: 420, damping: 24)) { boundaryBumpX = imp }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.055) {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.74)) { boundaryBumpX = 0 }
                    }
                }
            }
        }
    }

    private func fireSoftBoundaryTick(at uptime: TimeInterval) {
        guard uptime - lastHapticTime > 0.35 else { return }
        lastHapticTime = uptime
        UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.45)
    }
}

public struct CurioMobileListEdgeBlurModifier: ViewModifier {
    public let edges: Edge.Set
    public let edgeBlurLength: CGFloat

    @State private var snapshot = CurioMobileScrollGeometrySnapshot()

    public init(edges: Edge.Set = [.top, .bottom], edgeBlurLength: CGFloat = 30) {
        self.edges = edges
        self.edgeBlurLength = edgeBlurLength
    }

    private var activeTop: CGFloat { edges.contains(.top) ? snapshot.topProgress : 0 }
    private var activeBottom: CGFloat { edges.contains(.bottom) ? snapshot.bottomProgress : 0 }

    @ViewBuilder
    public func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .curioMobileSoftScrollEdges(edges)
        } else {
            content
                .curioMobileSoftScrollEdges(edges)
                .onScrollGeometryChange(for: CurioMobileScrollGeometrySnapshot.self) { geo in
                    CurioMobileScrollGeometrySnapshot(from: geo)
                } action: { _, newVal in
                    snapshot = newVal
                }
                .overlay {
                    CurioMobileScrollEdgeOverlay(
                        activeTop: activeTop,
                        activeBottom: activeBottom,
                        activeLeading: 0,
                        activeTrailing: 0,
                        edgeBlurLength: edgeBlurLength
                    )
                }
        }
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

public extension View {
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
            Image(systemName: "info.circle")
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
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }
}

public enum MobileScannerMode {
    case qrDevicePairing
    case catalogBarcode

    var title: String {
        switch self {
        case .qrDevicePairing: return "Scan QR Code"
        case .catalogBarcode: return "Scan Barcode"
        }
    }

    var placeholder: String {
        switch self {
        case .qrDevicePairing: return "curio-pair://v1?…"
        case .catalogBarcode: return "9780441172719 or title…"
        }
    }

    var symbologies: [VNBarcodeSymbology] {
        switch self {
        case .qrDevicePairing:
            return [.qr]
        case .catalogBarcode:
            return [.ean13, .ean8, .upce, .code128]
        }
    }
}

/// Renders a crisp nearest-neighbor QR code on iPhone & iPad using Apple's built-in `CIQRCodeGenerator`.
public struct MobileQRCodeImageView: View {
    public let payload: String
    public var size: CGFloat = 188

    public init(payload: String, size: CGFloat = 188) {
        self.payload = payload
        self.size = size
    }

    public var body: some View {
        if let uiImg = Self.makeQRImage(from: payload) {
            Image(uiImage: uiImg)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .padding(14)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.black.opacity(0.08), lineWidth: 1)
                )
        } else {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.secondary.opacity(0.15))
                .frame(width: size, height: size)
        }
    }

    private static func makeQRImage(from string: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let outputImage = filter.outputImage else { return nil }
        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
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

    public init(mode: MobileScannerMode, onScannedPayload: @escaping (String) -> Void) {
        self.mode = mode
        self.onScannedPayload = onScannedPayload
    }

    private var canRunLiveDataScanner: Bool {
        DataScannerViewController.isSupported
            && DataScannerViewController.isAvailable
            && cameraAuthStatus == .authorized
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                Color(.systemGroupedBackground)
                    .ignoresSafeArea()

                ZStack {
                    if canRunLiveDataScanner {
                        VisionDataScannerRepresentable(symbologies: mode.symbologies) { scanned in
                            completeWithCheckmark(scanned)
                        }
                    } else {
                        LinearGradient(
                            colors: [
                                Color(red: 0.09, green: 0.12, blue: 0.18),
                                Color(red: 0.05, green: 0.07, blue: 0.11)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )

                        if cameraAuthStatus == .notDetermined && DataScannerViewController.isSupported {
                            Button("Enable Camera") {
                                Task {
                                    let granted = await AVCaptureDevice.requestAccess(for: .video)
                                    cameraAuthStatus = granted ? .authorized : .denied
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.regular)
                        } else if cameraAuthStatus == .denied,
                                  let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                            Button("Camera Settings") {
                                UIApplication.shared.open(settingsURL)
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.regular)
                        } else {
                            VStack(spacing: 14) {
                                Button {
                                    showManualEntryAlert = true
                                } label: {
                                    Image(systemName: mode == .qrDevicePairing ? "qrcode.viewfinder" : "barcode.viewfinder")
                                        .font(.system(size: 34, weight: .regular))
                                        .foregroundStyle(.white.opacity(0.88))
                                        .frame(width: 72, height: 72)
                                        .background(.ultraThinMaterial, in: Circle())
                                        .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Enter Code")
                            }
                        }
                    }

                    // Subtle minimalistic rounded corner viewfinder guides
                    ScannerCornerGuidesShape(cornerRadius: 20, armLength: 28)
                        .stroke(
                            recognizedCheckmarkVisible ? Color(hex: "#34C759") : Color.white.opacity(0.78),
                            style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
                        )
                        .frame(
                            width: mode == .qrDevicePairing ? 228 : 264,
                            height: mode == .qrDevicePairing ? 228 : 156
                        )
                        .allowsHitTesting(false)

                    // Bottom guidance pill + manual entry shortcut
                    VStack(spacing: 10) {
                        Spacer()
                        Text(
                            mode == .qrDevicePairing
                                ? "Align the Curio pairing QR code within the frame"
                                : "Align an ISBN, UPC, or EAN barcode within the frame"
                        )
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.white.opacity(0.86))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(.black.opacity(0.38), in: Capsule())

                        if !DataScannerViewController.isSupported || (!canRunLiveDataScanner && cameraAuthStatus != .denied) {
                            Button {
                                showManualEntryAlert = true
                            } label: {
                                Label(
                                    mode == .qrDevicePairing ? "Enter Pairing Link…" : "Type ISBN or Title…",
                                    systemImage: "keyboard"
                                )
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(.ultraThinMaterial, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.bottom, 22)

                    // Crisp minimalistic green checkmark inside a subtle Liquid Glass circle on recognition
                    if recognizedCheckmarkVisible {
                        ZStack {
                            Circle()
                                .fill(.ultraThinMaterial)
                                .frame(width: 74, height: 74)
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.white.opacity(0.55), lineWidth: 1.2)
                                )
                                .shadow(color: .black.opacity(0.22), radius: 14, y: 6)

                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 46, weight: .semibold))
                                .foregroundStyle(.white, Color(hex: "#34C759"))
                        }
                        .transition(.scale(scale: 0.82).combined(with: .opacity))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .navigationTitle(mode.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        if let clip = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
                           !clip.isEmpty {
                            completeWithCheckmark(clip)
                        } else {
                            showManualEntryAlert = true
                        }
                    } label: {
                        Image(systemName: "doc.on.clipboard")
                    }
                    .accessibilityLabel("Paste or Enter Code")
                }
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
    }

    private func completeWithCheckmark(_ payload: String) {
        guard !recognizedCheckmarkVisible else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.spring(duration: 0.24, bounce: 0.25)) {
            recognizedCheckmarkVisible = true
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 380_000_000)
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

        // Top-left
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + arm))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        path.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + arm, y: rect.minY))

        // Top-right
        path.move(to: CGPoint(x: rect.maxX - arm, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r), control: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + arm))

        // Bottom-right
        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - arm))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - arm, y: rect.maxY))

        // Bottom-left
        path.move(to: CGPoint(x: rect.minX + arm, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r), control: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - arm))

        return path
    }
}

private struct VisionDataScannerRepresentable: UIViewControllerRepresentable {
    let symbologies: [VNBarcodeSymbology]
    var onRecognized: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onRecognized: onRecognized)
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: symbologies)],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: false
        )
        vc.delegate = context.coordinator
        try? vc.startScanning()
        return vc
    }

    func updateUIViewController(_ uiViewController: DataScannerViewController, context: Context) {
        if !uiViewController.isScanning {
            try? uiViewController.startScanning()
        }
    }

    static func dismantleUIViewController(_ uiViewController: DataScannerViewController, coordinator: Coordinator) {
        uiViewController.stopScanning()
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        private var didDeliver = false
        let onRecognized: (String) -> Void

        init(onRecognized: @escaping (String) -> Void) {
            self.onRecognized = onRecognized
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !didDeliver else { return }
            for item in addedItems {
                if case .barcode(let code) = item,
                   let payload = code.payloadStringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !payload.isEmpty {
                    didDeliver = true
                    dataScanner.stopScanning()
                    onRecognized(payload)
                    return
                }
            }
        }
    }
}
