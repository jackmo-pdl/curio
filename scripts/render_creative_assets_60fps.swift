#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Curio Apple Creative Assets & 60fps Seamless Motion Renderer
// Generates App Store Connect static 24-bit opaque PNGs, Poster PNGs, and
// 10.0-second 60fps seamless looping MP4 + MOV videos for:
//   1. iOS Product Page Header (21:9 — 3840 x 1646 px, Safe Area: 1646 x 661 px)
//   2. iOS Search Results      (3:2  — 3840 x 2560 px, Safe Area: 2168 x 1030 px)

enum RendererError: LocalizedError {
    case imageRenderFailed(String)
    case contextCreationFailed(String)
    case pngWriteFailed(String)
    case ffmpegFailed(String, Int32)

    var errorDescription: String? {
        switch self {
        case .imageRenderFailed(let name):
            return "Failed to rasterize SwiftUI view: \(name)"
        case .contextCreationFailed(let detail):
            return "Failed to create CGContext: \(detail)"
        case .pngWriteFailed(let path):
            return "Failed to write opaque PNG: \(path)"
        case .ffmpegFailed(let label, let code):
            return "ffmpeg failed for \(label) with exit code \(code)"
        }
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
    }
}

// MARK: - Math & Easing Helpers

@inline(__always)
func clamp01(_ x: Double) -> Double {
    min(1.0, max(0.0, x))
}

@inline(__always)
func easeInOutCubic(_ t: Double) -> Double {
    let x = clamp01(t)
    return x < 0.5 ? 4.0 * x * x * x : 1.0 - pow(-2.0 * x + 2.0, 3.0) / 2.0
}

@inline(__always)
func cgRectTopLeft(x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, canvasH: CGFloat) -> CGRect {
    CGRect(x: x, y: canvasH - y - h, width: w, height: h)
}

func roundedCGPathTopLeft(
    x: CGFloat,
    y: CGFloat,
    w: CGFloat,
    h: CGFloat,
    radius: CGFloat,
    topCorners: Bool = true,
    bottomCorners: Bool = true,
    canvasH: CGFloat
) -> CGPath {
    // Convert top-left rect to CG bottom-left rect:
    // Note: in CG bottom-left coords, minY is the visual bottom and maxY is the visual top.
    let rect = cgRectTopLeft(x: x, y: y, w: w, h: h, canvasH: canvasH)
    let r = min(radius, min(w, h) * 0.5)
    let rTop = topCorners ? r : 0
    let rBot = bottomCorners ? r : 0

    let path = CGMutablePath()
    // Start at bottom-center, trace counter-clockwise in CG coords
    path.move(to: CGPoint(x: rect.midX, y: rect.minY))
    // Bottom-right corner (visual bottom-right)
    if rBot > 0 {
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY),
                    tangent2End: CGPoint(x: rect.maxX, y: rect.midY),
                    radius: rBot)
    } else {
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
    }
    // Top-right corner (visual top-right)
    if rTop > 0 {
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY),
                    tangent2End: CGPoint(x: rect.midX, y: rect.maxY),
                    radius: rTop)
    } else {
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
    }
    // Top-left corner (visual top-left)
    if rTop > 0 {
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY),
                    tangent2End: CGPoint(x: rect.minX, y: rect.midY),
                    radius: rTop)
    } else {
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
    }
    // Bottom-left corner (visual bottom-left)
    if rBot > 0 {
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY),
                    tangent2End: CGPoint(x: rect.midX, y: rect.minY),
                    radius: rBot)
    } else {
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
    }
    path.closeSubpath()
    return path
}

// MARK: - Exact Curio Twin-Loop Continuous-Line Emblem Geometry (website/assets/brand/mark-dark.svg)
// In SVG space (viewBox="55 55 704 700", artwork bounds X: 57..757, Y: 55..755 => 700 x 700):
//   R = 105.921, strokeWidth = 64.474
//   Loop 1 consists of 8 C1-continuous 90° quarter-circle arcs around:
//     TR (407.000, 193.158) [3x 90° = 270° convex],
//     BR (407.000, 405.000) [1x 90° =  90° concave],
//     BL (195.158, 405.000) [3x 90° = 270° convex],
//     TL (195.158, 193.158) [1x 90° =  90° concave].
//   Loop 2 is the exact twin shifted by (+211.842, +211.842).

struct CurioEmblemMath {
    static let radius: Double = 105.921
    static let strokeWidth: Double = 64.474
    static let twinShift = CGPoint(x: 211.842, y: 211.842)
    static let artMinX: Double = 57.0
    static let artMinY: Double = 55.0
    static let artSpan: Double = 700.0

    /// Evaluates a point along Loop 1 (or Loop 2 with `shift = twinShift`) for normalized arc parameter `u` in `[0, 1]`.
    /// Because all 8 segments are 90° arcs of identical radius `R`, `u` is exact uniform arc-length parameterization.
    static func pointInSVG(u rawU: Double, shift: CGPoint = .zero) -> CGPoint {
        var u = rawU.truncatingRemainder(dividingBy: 1.0)
        if u < 0 { u += 1.0 }
        if rawU >= 1.0 { u = 1.0 }

        let scaled = min(7.9999999, max(0.0, u * 8.0))
        let seg = Int(floor(scaled))
        let s = (u >= 1.0) ? 1.0 : (scaled - Double(seg))
        let actualSeg = (u >= 1.0) ? 7 : seg
        let halfPi = Double.pi * 0.5

        let cx: Double
        let cy: Double
        let theta: Double

        switch actualSeg {
        case 0: // TR: pi -> 1.5*pi
            cx = 407.0; cy = 193.158
            theta = Double.pi + s * halfPi
        case 1: // TR: 1.5*pi -> 2.0*pi
            cx = 407.0; cy = 193.158
            theta = 1.5 * Double.pi + s * halfPi
        case 2: // TR: 0 -> 0.5*pi
            cx = 407.0; cy = 193.158
            theta = s * halfPi
        case 3: // BR concave: -0.5*pi -> -pi
            cx = 407.0; cy = 405.0
            theta = -halfPi - s * halfPi
        case 4: // BL: 0 -> 0.5*pi
            cx = 195.158; cy = 405.0
            theta = s * halfPi
        case 5: // BL: 0.5*pi -> pi
            cx = 195.158; cy = 405.0
            theta = halfPi + s * halfPi
        case 6: // BL: pi -> 1.5*pi
            cx = 195.158; cy = 405.0
            theta = Double.pi + s * halfPi
        default: // 7, TL concave: 0.5*pi -> 0
            cx = 195.158; cy = 193.158
            theta = halfPi - s * halfPi
        }

        let x = cx + radius * cos(theta) + Double(shift.x)
        let y = cy + radius * sin(theta) + Double(shift.y)
        return CGPoint(x: x, y: y)
    }

    static func mapSVGToCG(
        svgPt: CGPoint,
        destTopLeftRect: CGRect,
        canvasH: CGFloat
    ) -> CGPoint {
        let nx = (CGFloat(svgPt.x) - CGFloat(artMinX)) / CGFloat(artSpan)
        let ny = (CGFloat(svgPt.y) - CGFloat(artMinY)) / CGFloat(artSpan)
        let px = destTopLeftRect.minX + nx * destTopLeftRect.width
        let py = destTopLeftRect.minY + ny * destTopLeftRect.height
        return CGPoint(x: px, y: canvasH - py)
    }

    static func makeTrimmedCGPath(
        from uStart: Double,
        to uEnd: Double,
        shift: CGPoint,
        destTopLeftRect: CGRect,
        canvasH: CGFloat
    ) -> CGPath? {
        let span = uEnd - uStart
        guard span > 0.0015 else { return nil }
        let isClosed = (uStart <= 0.0001 && uEnd >= 0.9999)
        let steps = max(24, Int(ceil(240.0 * span)))
        let path = CGMutablePath()

        for i in 0...steps {
            if isClosed && i == steps { break }
            let frac = Double(i) / Double(steps)
            let u = uStart + span * frac
            let svgP = pointInSVG(u: u, shift: shift)
            let cgP = mapSVGToCG(svgPt: svgP, destTopLeftRect: destTopLeftRect, canvasH: canvasH)
            if i == 0 {
                path.move(to: cgP)
            } else {
                path.addLine(to: cgP)
            }
        }
        if isClosed {
            path.closeSubpath()
        }
        return path
    }
}

/// SwiftUI shape for static badge use in the Search Results header lockup.
struct CurioEmblemBadgeView: View {
    let sizePt: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: sizePt * 0.24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: "#0F172A"), Color(hex: "#1E3A8A")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: sizePt * 0.24, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.22), lineWidth: 1.0)
                )
                .shadow(color: Color(hex: "#1E3A8A").opacity(0.22), radius: 6, y: 3)

            Canvas { ctx, size in
                let pad = size.width * 0.17
                let drawSide = size.width - pad * 2.0
                let lineW = drawSide * CGFloat(CurioEmblemMath.strokeWidth / CurioEmblemMath.artSpan)

                for shift in [CGPoint.zero, CurioEmblemMath.twinShift] {
                    var p = Path()
                    let steps = 160
                    for i in 0..<steps {
                        let u = Double(i) / Double(steps)
                        let sp = CurioEmblemMath.pointInSVG(u: u, shift: shift)
                        let x = pad + ((CGFloat(sp.x) - CGFloat(CurioEmblemMath.artMinX)) / CGFloat(CurioEmblemMath.artSpan)) * drawSide
                        let y = pad + ((CGFloat(sp.y) - CGFloat(CurioEmblemMath.artMinY)) / CGFloat(CurioEmblemMath.artSpan)) * drawSide
                        if i == 0 {
                            p.move(to: CGPoint(x: x, y: y))
                        } else {
                            p.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                    p.closeSubpath()
                    ctx.stroke(p, with: .color(.white), style: StrokeStyle(lineWidth: lineW, lineCap: .round, lineJoin: .round))
                }
            }
            .frame(width: sizePt, height: sizePt)
        }
        .frame(width: sizePt, height: sizePt)
    }
}

// MARK: - Seed Media Loader & Rasterizer

struct CreativeSeedMedia {
    let espresso: NSImage
    let loungeChair: NSImage
    let walnutTable: NSImage
    let brassLamp: NSImage
    let linenSofa: NSImage
    let ashCredenza: NSImage
    let travertineTable: NSImage
    let appleOne: NSImage
    let equinox: NSImage
    let msNow: NSImage
    let quickbooks: NSImage

    init(seedDir: URL) {
        func load(_ name: String) -> NSImage {
            let url = seedDir.appendingPathComponent(name)
            if let img = NSImage(contentsOf: url), img.isValid {
                return img
            }
            return NSImage(size: NSSize(width: 256, height: 256))
        }
        self.espresso = load("object-espresso-machine.png")
        self.loungeChair = load("furniture-lounge-chair.png")
        self.walnutTable = load("furniture-walnut-table.png")
        self.brassLamp = load("furniture-brass-lamp.png")
        self.linenSofa = load("furniture-linen-sofa.png")
        self.ashCredenza = load("furniture-ash-credenza.png")
        self.travertineTable = load("furniture-travertine-table.png")
        self.appleOne = load("logo-apple-one.png")
        self.equinox = load("logo-equinox.png")
        self.msNow = load("logo-ms-now.png")
        self.quickbooks = load("logo-quickbooks.png")
    }
}

@MainActor
func rasterizeView<V: View>(
    _ view: V,
    widthPt: CGFloat,
    heightPt: CGFloat,
    scale: CGFloat = 2.0,
    opaque: Bool = false,
    label: String
) throws -> CGImage {
    let framed = view.frame(width: widthPt, height: heightPt)
    let renderer = ImageRenderer(content: framed)
    renderer.scale = scale
    renderer.isOpaque = opaque
    guard let cg = renderer.cgImage else {
        throw RendererError.imageRenderFailed(label)
    }
    return cg
}

func writeOpaque24BitPNG(_ cgImage: CGImage, to url: URL, fallbackFill: CGColor) throws {
    let w = cgImage.width
    let h = cgImage.height
    let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let ctx = CGContext(
        data: nil,
        width: w,
        height: h,
        bitsPerComponent: 8,
        bytesPerRow: w * 4,
        space: sRGB,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
    ) else {
        throw RendererError.contextCreationFailed("PNG opaque wrapper \(url.lastPathComponent)")
    }
    ctx.setFillColor(fallbackFill)
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
    guard let opaqueImg = ctx.makeImage(),
          let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw RendererError.pngWriteFailed(url.path)
    }
    let props: [CFString: Any] = [kCGImagePropertyHasAlpha: false]
    CGImageDestinationAddImage(dest, opaqueImg, props as CFDictionary)
    guard CGImageDestinationFinalize(dest) else {
        throw RendererError.pngWriteFailed(url.path)
    }
}

// MARK: -ffmpeg Raw-Pipe H.264 60fps Video Encoder (Zero Intermediate PNGs)

final class RawVideoFFmpegPipe {
    private let process: Process
    private let stdinPipe: Pipe
    private let stderrPipe: Pipe
    private let label: String
    let mp4URL: URL
    let movURL: URL

    init(width: Int, height: Int, fps: Int = 60, mp4URL: URL, movURL: URL, label: String) throws {
        self.mp4URL = mp4URL
        self.movURL = movURL
        self.label = label
        self.process = Process()
        self.stdinPipe = Pipe()
        self.stderrPipe = Pipe()

        try? FileManager.default.removeItem(at: mp4URL)
        try? FileManager.default.removeItem(at: movURL)

        let ffmpegPath = FileManager.default.isExecutableFile(atPath: "/opt/homebrew/bin/ffmpeg")
            ? "/opt/homebrew/bin/ffmpeg"
            : "/usr/local/bin/ffmpeg"

        process.executableURL = URL(fileURLWithPath: ffmpegPath)
        process.arguments = [
            "-nostdin",
            "-y",
            "-hide_banner",
            "-loglevel", "error",
            // Input 0: Raw RGBA 60fps video frames piped directly from CoreGraphics memory
            "-f", "rawvideo",
            "-pix_fmt", "rgba",
            "-s", "\(width)x\(height)",
            "-r", "\(fps)",
            "-i", "pipe:0",
            // Input 1: Silent 48kHz stereo PCM -> AAC audio track so App Store Connect accepts audio metadata
            "-f", "lavfi",
            "-i", "anullsrc=channel_layout=stereo:sample_rate=48000",
            "-map", "0:v:0",
            "-map", "1:a:0",
            "-frames:v", "600",
            "-t", "10.0",
            "-c:v", "libx264",
            "-preset", "medium",
            "-crf", "15",
            "-profile:v", "high",
            "-level:v", "5.2",
            "-pix_fmt", "yuv420p",
            "-colorspace", "bt709",
            "-color_primaries", "bt709",
            "-color_trc", "bt709",
            "-r", "\(fps)",
            "-c:a", "aac",
            "-b:a", "128k",
            "-ar", "48000",
            "-ac", "2",
            "-movflags", "+faststart",
            mp4URL.path
        ]
        process.standardInput = stdinPipe
        process.standardOutput = FileHandle.nullDevice
        process.standardError = stderrPipe
        try process.run()
    }

    func writeFrame(bytes: UnsafeRawPointer, byteCount: Int) throws {
        let data = Data(bytesNoCopy: UnsafeMutableRawPointer(mutating: bytes), count: byteCount, deallocator: .none)
        try stdinPipe.fileHandleForWriting.write(contentsOf: data)
    }

    func finishAndCreateMOVCompanion() throws {
        try stdinPipe.fileHandleForWriting.close()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            let errText = String(data: errData, encoding: .utf8) ?? ""
            fputs("ffmpeg stderr (\(label)): \(errText)\n", stderr)
            throw RendererError.ffmpegFailed(label, process.terminationStatus)
        }

        // Stream-copy the verified H.264 High + 48kHz stereo AAC tracks into the QuickTime .mov companion
        let ffmpegPath = process.executableURL?.path ?? "/opt/homebrew/bin/ffmpeg"
        let movProc = Process()
        let movErr = Pipe()
        movProc.executableURL = URL(fileURLWithPath: ffmpegPath)
        movProc.arguments = [
            "-nostdin",
            "-y",
            "-hide_banner",
            "-loglevel", "error",
            "-i", mp4URL.path,
            "-c", "copy",
            "-movflags", "+faststart",
            "-f", "mov",
            movURL.path
        ]
        movProc.standardInput = FileHandle.nullDevice
        movProc.standardOutput = FileHandle.nullDevice
        movProc.standardError = movErr
        try movProc.run()
        movProc.waitUntilExit()
        if movProc.terminationStatus != 0 {
            let errData = movErr.fileHandleForReading.readDataToEndOfFile()
            let errText = String(data: errData, encoding: .utf8) ?? ""
            fputs("ffmpeg mov companion stderr (\(label)): \(errText)\n", stderr)
            throw RendererError.ffmpegFailed("\(label) MOV", movProc.terminationStatus)
        }
    }
}

// ============================================================================
// MARK: - PLACEMENT 1: iOS App Store Product Page Header (3840 x 1646 px)
// Canvas: 1920 x 823 pt @ 2.0x (3840 x 1646 px)
// Central Art Safe Area: 823 x 330.5 pt @ (x: 548.5, y: 246.25) -> 1646 x 661 px @ (1097, 492.5)
// ============================================================================

enum HeaderHeroMode: Int, CaseIterable {
    case homeAndGear = 0
    case favoritePlaces = 1
    case subscriptionsChart = 2
}

struct HeaderBackdropBaseView: View {
    var body: some View {
        ZStack {
            Color(hex: "#0B0E14")

            // Broad atmospheric obsidian-to-midnight depth across outer 3840x1646 Auxiliary Art Area
            LinearGradient(
                colors: [
                    Color(hex: "#080B10"),
                    Color(hex: "#0B0E14"),
                    Color(hex: "#0E131F"),
                    Color(hex: "#080A10")
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Left sapphire-indigo studio light pool
            RadialGradient(
                colors: [
                    Color(hex: "#1E3A8A").opacity(0.32),
                    Color(hex: "#1D4ED8").opacity(0.12),
                    Color.clear
                ],
                center: UnitPoint(x: 0.34, y: 0.48),
                startRadius: 12,
                endRadius: 680
            )

            // Right Liquid Glass cyan-sapphire light pool behind devices
            RadialGradient(
                colors: [
                    Color(hex: "#2563EB").opacity(0.28),
                    Color(hex: "#0EA5E9").opacity(0.11),
                    Color.clear
                ],
                center: UnitPoint(x: 0.64, y: 0.50),
                startRadius: 20,
                endRadius: 720
            )

            // Subtle studio horizon floor reflection
            EllipticalGradient(
                colors: [
                    Color(hex: "#38BDF8").opacity(0.08),
                    Color(hex: "#1E1B4B").opacity(0.05),
                    Color.clear
                ],
                center: UnitPoint(x: 0.52, y: 0.78),
                startRadiusFraction: 0.02,
                endRadiusFraction: 0.55
            )
        }
        .frame(width: 1920, height: 823)
    }
}

struct HeaderAmbientBreathingLayerView: View {
    var body: some View {
        ZStack {
            RadialGradient(
                colors: [
                    Color(hex: "#38BDF8").opacity(0.16),
                    Color(hex: "#4F46E5").opacity(0.08),
                    Color.clear
                ],
                center: UnitPoint(x: 0.38, y: 0.44),
                startRadius: 10,
                endRadius: 520
            )
            RadialGradient(
                colors: [
                    Color(hex: "#3B82F6").opacity(0.18),
                    Color(hex: "#0D9488").opacity(0.07),
                    Color.clear
                ],
                center: UnitPoint(x: 0.62, y: 0.52),
                startRadius: 14,
                endRadius: 560
            )
        }
        .frame(width: 1920, height: 823)
    }
}

/// Left-column typography strictly inside the Central Art Safe Area.
/// Rendered into a 330 x 230 pt transparent card positioned at (x: 568, y: 296) pt.
struct HeaderLeftCopyView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Top row reserves 74 pt height for the animated Curio emblem on the left (x: 0..74),
            // plus a clean Liquid Glass brand pill beside it.
            HStack(spacing: 12) {
                Color.clear
                    .frame(width: 74, height: 74)

                HStack(spacing: 6) {
                    Circle()
                        .fill(Color(hex: "#38BDF8"))
                        .frame(width: 5.5, height: 5.5)
                    Text("CURIO")
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .kerning(2.1)
                        .foregroundStyle(Color.white.opacity(0.92))
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 5.5)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.08))
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8)
                        )
                )

                Spacer(minLength: 0)
            }
            .frame(height: 74)

            Spacer().frame(height: 15)

            Text("For everything that's\nimportant to you.")
                .font(.system(size: 29.0, weight: .bold, design: .default))
                .kerning(-0.75)
                .lineSpacing(2.5)
                .foregroundStyle(Color.white)
                .fixedSize(horizontal: false, vertical: true)

            Spacer().frame(height: 11)

            Text("Home & Gear · Places · Projects · Private Vault")
                .font(.system(size: 12.5, weight: .medium, design: .default))
                .kerning(-0.1)
                .foregroundStyle(Color(hex: "#94A3B8"))
                .lineLimit(1)

            Spacer(minLength: 0)
        }
        .frame(width: 330, height: 230, alignment: .topLeading)
    }
}

/// Dark-mode macOS / iPadOS Liquid Glass Workspace Card (368 x 244 pt, opaque inside cornerRadius 14 pt).
struct HeaderMacWorkspaceCardView: View {
    let mode: HeaderHeroMode
    let media: CreativeSeedMedia

    private struct SidebarRow: Identifiable {
        let id: Int
        let title: String
        let icon: String
        let color: Color
        let count: String
        let matches: HeaderHeroMode?
    }

    private var sidebarRows: [SidebarRow] {
        [
            SidebarRow(id: 0, title: "Home & Gear", icon: "cube.fill", color: Color(hex: "#14B8A6"), count: "18", matches: .homeAndGear),
            SidebarRow(id: 1, title: "Favorite Places", icon: "mappin.and.ellipse", color: Color(hex: "#F59E0B"), count: "24", matches: .favoritePlaces),
            SidebarRow(id: 2, title: "Projects", icon: "briefcase.fill", color: Color(hex: "#3B82F6"), count: "7", matches: nil),
            SidebarRow(id: 3, title: "Subscriptions", icon: "chart.bar.xaxis", color: Color(hex: "#6366F1"), count: "12", matches: .subscriptionsChart),
            SidebarRow(id: 4, title: "Private Vault", icon: "lock.shield.fill", color: Color(hex: "#F43F5E"), count: "9", matches: nil)
        ]
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Opaque dark Liquid Glass base
            LinearGradient(
                colors: [Color(hex: "#131926"), Color(hex: "#0F1420")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            HStack(spacing: 0) {
                // Translucent-styled dark sidebar (98 pt wide)
                VStack(alignment: .leading, spacing: 0) {
                    // Window traffic lights
                    HStack(spacing: 5.5) {
                        Circle().fill(Color(hex: "#FF5F57")).frame(width: 7.5, height: 7.5)
                        Circle().fill(Color(hex: "#FEBC2E")).frame(width: 7.5, height: 7.5)
                        Circle().fill(Color(hex: "#28C840")).frame(width: 7.5, height: 7.5)
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 10)
                    .padding(.bottom, 12)

                    Text("COLLECTIONS")
                        .font(.system(size: 7.5, weight: .bold))
                        .kerning(0.8)
                        .foregroundStyle(Color(hex: "#64748B"))
                        .padding(.horizontal, 10)
                        .padding(.bottom, 6)

                    VStack(spacing: 3) {
                        ForEach(sidebarRows) { row in
                            let active = (row.matches == mode)
                            HStack(spacing: 4.5) {
                                Image(systemName: row.icon)
                                    .font(.system(size: 7.8, weight: .semibold))
                                    .foregroundStyle(active ? .white : row.color)
                                    .frame(width: 11)
                                Text(row.title)
                                    .font(.system(size: 7.5, weight: active ? .semibold : .medium))
                                    .foregroundStyle(active ? Color.white : Color(hex: "#CBD5E1"))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.80)
                                Spacer(minLength: 2)
                                Text(row.count)
                                    .font(.system(size: 7.0, weight: .semibold, design: .rounded))
                                    .foregroundStyle(active ? Color.white.opacity(0.9) : Color(hex: "#64748B"))
                            }
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 5.5)
                            .background(
                                RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                    .fill(active ? Color(hex: "#2563EB").opacity(0.88) : Color.clear)
                            )
                        }
                    }
                    .padding(.horizontal, 5.5)

                    Spacer()

                    // Sync status footer pill
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.system(size: 8.5))
                            .foregroundStyle(Color(hex: "#34D399"))
                        Text("Encrypted Sync")
                            .font(.system(size: 7.8, weight: .medium))
                            .foregroundStyle(Color(hex: "#94A3B8"))
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 10)
                }
                .frame(width: 118, height: 244)
                .background(Color(hex: "#182032"))

                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(width: 1, height: 244)

                // Main Content Canvas (249 x 244 pt)
                Group {
                    switch mode {
                    case .homeAndGear:
                        homeAndGearCanvas
                    case .favoritePlaces:
                        favoritePlacesCanvas
                    case .subscriptionsChart:
                        subscriptionsChartCanvas
                    }
                }
                .frame(width: 249, height: 244)
            }
        }
        .frame(width: 368, height: 244)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.28), Color.white.opacity(0.08)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.1
                )
        )
    }

    private var homeAndGearCanvas: some View {
        let cards: [(NSImage, String, String)] = [
            (media.espresso, "Linea Micra", "Kitchen"),
            (media.loungeChair, "Lounge Chair", "Living Room"),
            (media.brassLamp, "Atelier Lamp", "Studio"),
            (media.linenSofa, "Linen Sofa", "Living Room")
        ]
        return VStack(alignment: .leading, spacing: 8) {
            canvasHeader(
                title: "Home & Gear",
                subtitle: "18 items · Gallery",
                badge: "Gallery",
                badgeColor: Color(hex: "#14B8A6")
            )

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 8),
                    GridItem(.flexible(), spacing: 8)
                ],
                spacing: 7
            ) {
                ForEach(0..<cards.count, id: \.self) { idx in
                    let item = cards[idx]
                    VStack(alignment: .leading, spacing: 4) {
                        Image(nsImage: item.0)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFill()
                            .frame(width: 90, height: 53)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                        Text(item.1)
                            .font(.system(size: 8.2, weight: .semibold))
                            .foregroundStyle(Color.white)
                            .lineLimit(1)

                        HStack(spacing: 3) {
                            Circle()
                                .fill(Color(hex: "#14B8A6"))
                                .frame(width: 4, height: 4)
                            Text(item.2)
                                .font(.system(size: 7.2, weight: .medium))
                                .foregroundStyle(Color(hex: "#94A3B8"))
                                .lineLimit(1)
                        }
                    }
                    .padding(5)
                    .background(
                        RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                            .fill(Color(hex: "#1A2336"))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7)
                            )
                    )
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 11)
        .padding(.trailing, 28)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private var favoritePlacesCanvas: some View {
        VStack(alignment: .leading, spacing: 8) {
            canvasHeader(
                title: "Favorite Places",
                subtitle: "24 items · San Francisco",
                badge: "Map",
                badgeColor: Color(hex: "#F59E0B")
            )

            // Sleek dark Apple-style neighborhood vector map
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "#142033"), Color(hex: "#0F1A2B")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                Canvas { ctx, size in
                    // Bay water corner
                    var water = Path()
                    water.move(to: CGPoint(x: size.width * 0.72, y: 0))
                    water.addLine(to: CGPoint(x: size.width, y: 0))
                    water.addLine(to: CGPoint(x: size.width, y: size.height * 0.56))
                    water.addQuadCurve(
                        to: CGPoint(x: size.width * 0.72, y: 0),
                        control: CGPoint(x: size.width * 0.78, y: size.height * 0.32)
                    )
                    ctx.fill(water, with: .color(Color(hex: "#0C2D48").opacity(0.85)))

                    // Green park patch
                    let parkRect = CGRect(x: 14, y: size.height * 0.58, width: 54, height: 38)
                    ctx.fill(Path(roundedRect: parkRect, cornerRadius: 8), with: .color(Color(hex: "#064E3B").opacity(0.55)))

                    // Street grid lines
                    let gridColor = Color.white.opacity(0.07)
                    for i in 1..<6 {
                        let x = size.width * CGFloat(i) / 6.0
                        var v = Path()
                        v.move(to: CGPoint(x: x, y: 0))
                        v.addLine(to: CGPoint(x: x, y: size.height))
                        ctx.stroke(v, with: .color(gridColor), lineWidth: 0.9)
                    }
                    for j in 1..<5 {
                        let y = size.height * CGFloat(j) / 5.0
                        var h = Path()
                        h.move(to: CGPoint(x: 0, y: y))
                        h.addLine(to: CGPoint(x: size.width, y: y))
                        ctx.stroke(h, with: .color(gridColor), lineWidth: 0.9)
                    }

                    // Diagonal Market St arterial + glowing saved route
                    var arterial = Path()
                    arterial.move(to: CGPoint(x: 8, y: size.height - 10))
                    arterial.addLine(to: CGPoint(x: size.width * 0.84, y: 12))
                    ctx.stroke(arterial, with: .color(Color.white.opacity(0.14)), lineWidth: 2.4)

                    var route = Path()
                    route.move(to: CGPoint(x: 48, y: 50))
                    route.addCurve(
                        to: CGPoint(x: 138, y: 112),
                        control1: CGPoint(x: 92, y: 46),
                        control2: CGPoint(x: 108, y: 106)
                    )
                    ctx.stroke(
                        route,
                        with: .color(Color(hex: "#38BDF8").opacity(0.75)),
                        style: StrokeStyle(lineWidth: 2.0, lineCap: .round, dash: [4, 3])
                    )
                }

                // Glowing place callout pins (100% visible & unoccluded by foreground iPhone)
                mapPinCallout(name: "Sightglass Coffee", area: "SoMa · ★ 5.0", color: Color(hex: "#F59E0B"))
                    .offset(x: -28, y: -40)

                mapPinCallout(name: "Tartine Bakery", area: "Mission · ★ 5.0", color: Color(hex: "#FB7185"))
                    .offset(x: 14, y: 12)

                HStack(spacing: 4) {
                    Circle().fill(Color(hex: "#34D399")).frame(width: 6, height: 6)
                    Text("Conservatory")
                        .font(.system(size: 7.5, weight: .semibold))
                        .foregroundStyle(Color.white)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color(hex: "#0F172A").opacity(0.88)))
                .offset(x: -48, y: 56)
            }
            .frame(height: 186)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8)
            )

            Spacer(minLength: 0)
        }
        .padding(.leading, 11)
        .padding(.trailing, 28)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private var subscriptionsChartCanvas: some View {
        let bars: [(String, CGFloat, Color)] = [
            ("J", 0.52, Color(hex: "#3B82F6")),
            ("F", 0.56, Color(hex: "#3B82F6")),
            ("M", 0.64, Color(hex: "#38BDF8")),
            ("A", 0.60, Color(hex: "#3B82F6")),
            ("M", 0.72, Color(hex: "#6366F1")),
            ("J", 0.68, Color(hex: "#6366F1")),
            ("J", 0.78, Color(hex: "#38BDF8")),
            ("A", 0.74, Color(hex: "#6366F1")),
            ("S", 0.86, Color(hex: "#14B8A6")),
            ("O", 0.80, Color(hex: "#38BDF8"))
        ]
        return VStack(alignment: .leading, spacing: 8) {
            canvasHeader(
                title: "Subscriptions",
                subtitle: "12 items · Renewal Pace",
                badge: "Charts",
                badgeColor: Color(hex: "#6366F1")
            )

            // Bar chart card
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Monthly Activity")
                        .font(.system(size: 8.2, weight: .semibold))
                        .foregroundStyle(Color(hex: "#CBD5E1"))
                    Spacer()
                    Text("Auto-Tracked")
                        .font(.system(size: 7.4, weight: .bold))
                        .foregroundStyle(Color(hex: "#38BDF8"))
                }

                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(0..<bars.count, id: \.self) { idx in
                        let b = bars[idx]
                        VStack(spacing: 3) {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [b.2, b.2.opacity(0.45)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .frame(width: 11, height: 64 * b.1)
                            Text(b.0)
                                .font(.system(size: 6.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color(hex: "#64748B"))
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .frame(height: 78, alignment: .bottom)
            }
            .padding(9)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(hex: "#192235"))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7)
                    )
            )

            // Two real-logo service summary pills (Guideline 2.3 clean: zero pricing tags, 100% unclipped)
            HStack(spacing: 7) {
                serviceMiniCard(img: media.appleOne, name: "Apple One", meta: "Monthly")
                serviceMiniCard(img: media.equinox, name: "Equinox", meta: "Fitness")
            }

            Spacer(minLength: 0)
        }
        .padding(.leading, 11)
        .padding(.trailing, 28)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private func canvasHeader(title: String, subtitle: String, badge: String, badgeColor: Color) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(Color.white)
                Text(subtitle)
                    .font(.system(size: 8.0, weight: .medium))
                    .foregroundStyle(Color(hex: "#94A3B8"))
            }
            Spacer()
            Text(badge)
                .font(.system(size: 7.8, weight: .bold, design: .rounded))
                .foregroundStyle(badgeColor)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(
                    Capsule()
                        .fill(badgeColor.opacity(0.16))
                        .overlay(Capsule().strokeBorder(badgeColor.opacity(0.38), lineWidth: 0.7))
                )
        }
    }

    private func mapPinCallout(name: String, area: String, color: Color) -> some View {
        HStack(spacing: 6) {
            ZStack {
                Circle().fill(color).frame(width: 16, height: 16)
                Image(systemName: "mappin")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(.system(size: 8.0, weight: .bold))
                    .foregroundStyle(Color.white)
                Text(area)
                    .font(.system(size: 6.8, weight: .medium))
                    .foregroundStyle(Color(hex: "#FDE68A"))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(hex: "#0F172A").opacity(0.92))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(color.opacity(0.55), lineWidth: 0.8)
                )
        )
    }

    private func serviceMiniCard(img: NSImage, name: String, meta: String) -> some View {
        HStack(spacing: 6) {
            Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: 24, height: 24)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(.system(size: 8.2, weight: .bold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                Text(meta)
                    .font(.system(size: 6.9, weight: .medium))
                    .foregroundStyle(Color(hex: "#94A3B8"))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(7)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color(hex: "#192235"))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7)
                )
        )
    }
}

/// Foreground Natural Titanium iPhone 18 Pro Max (118 x 242 pt, opaque inside cornerRadius 21 pt).
struct HeaderTitaniumPhoneView: View {
    let mode: HeaderHeroMode
    let media: CreativeSeedMedia

    var body: some View {
        ZStack {
            // Outer brushed Natural Titanium chassis
            RoundedRectangle(cornerRadius: 21, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(hex: "#A8A29E"),
                            Color(hex: "#57534E"),
                            Color(hex: "#D6D3D1"),
                            Color(hex: "#44403C")
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            // Inner obsidian micro-bezel
            RoundedRectangle(cornerRadius: 19.2, style: .continuous)
                .fill(Color(hex: "#05070B"))
                .padding(2.0)

            // Active OLED screen
            ZStack(alignment: .top) {
                Color(hex: "#0D1320")

                VStack(spacing: 7) {
                    // Status bar + Dynamic Island clearance
                    HStack {
                        Text("9:41")
                            .font(.system(size: 7.2, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.9))
                        Spacer()
                        Image(systemName: "wifi")
                            .font(.system(size: 6.8, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.9))
                    }
                    .padding(.horizontal, 11)
                    .padding(.top, 6)

                    Group {
                        switch mode {
                        case .homeAndGear:
                            phoneHomeGearScreen
                        case .favoritePlaces:
                            phonePlacesScreen
                        case .subscriptionsChart:
                            phoneSubscriptionsScreen
                        }
                    }
                    .padding(.horizontal, 7)

                    Spacer(minLength: 0)

                    // Home indicator capsule
                    Capsule()
                        .fill(Color.white.opacity(0.45))
                        .frame(width: 38, height: 2.5)
                        .padding(.bottom, 5)
                }

                // Dynamic Island
                Capsule(style: .continuous)
                    .fill(Color.black)
                    .frame(width: 31, height: 8.5)
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.4)
                    )
                    .padding(.top, 5.5)
            }
            .padding(4.5)
            .clipShape(RoundedRectangle(cornerRadius: 16.8, style: .continuous))

            // Subtle diagonal Liquid Glass specular highlight
            RoundedRectangle(cornerRadius: 21, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.42), Color.white.opacity(0.06), Color.white.opacity(0.22)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.9
                )
        }
        .frame(width: 118, height: 242)
    }

    private var phoneHomeGearScreen: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Home & Gear")
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(.white)

            Image(nsImage: media.espresso)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: 95, height: 78)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text("Linea Micra")
                    .font(.system(size: 8.8, weight: .bold))
                    .foregroundStyle(.white)
                Text("Kitchen · Warranty")
                    .font(.system(size: 7.0, weight: .medium))
                    .foregroundStyle(Color(hex: "#5EEAD4"))
            }

            VStack(spacing: 4) {
                phoneMetaRow(label: "Room", value: "Kitchen")
                phoneMetaRow(label: "Status", value: "Insured")
                phoneMetaRow(label: "Manual", value: "PDF Attached")
            }
            .padding(6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(hex: "#182236"))
            )
        }
    }

    private var phonePlacesScreen: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Favorite Places")
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(.white)

            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(hex: "#15263D"))
                VStack(spacing: 4) {
                    Image(systemName: "mappin.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(Color(hex: "#F59E0B"))
                    Text("SoMa · 7th St")
                        .font(.system(size: 7.2, weight: .semibold))
                        .foregroundStyle(Color(hex: "#BAE6FD"))
                }
            }
            .frame(height: 76)

            VStack(alignment: .leading, spacing: 3) {
                Text("Sightglass Coffee")
                    .font(.system(size: 8.6, weight: .bold))
                    .foregroundStyle(.white)
                Text("★★★★★ · Roastery")
                    .font(.system(size: 7.0, weight: .semibold))
                    .foregroundStyle(Color(hex: "#FBBF24"))
            }

            VStack(spacing: 4) {
                phoneMetaRow(label: "List", value: "SF Coffee")
                phoneMetaRow(label: "Status", value: "Pinned")
                phoneMetaRow(label: "Notes", value: "Owl's Howl")
            }
            .padding(6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(hex: "#182236"))
            )
        }
    }

    private var phoneSubscriptionsScreen: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Subscriptions")
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(.white)

            // Circular category ring card
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(hex: "#172034"))
                ZStack {
                    Circle()
                        .stroke(Color(hex: "#334155"), lineWidth: 6.5)
                        .frame(width: 50, height: 50)
                    Circle()
                        .trim(from: 0.0, to: 0.72)
                        .stroke(
                            LinearGradient(
                                colors: [Color(hex: "#38BDF8"), Color(hex: "#6366F1")],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            style: StrokeStyle(lineWidth: 6.5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: 50, height: 50)
                    Text("12")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
            }
            .frame(height: 76)

            VStack(spacing: 5) {
                phoneLogoRow(img: media.appleOne, title: "Apple One", tag: "Active")
                phoneLogoRow(img: media.equinox, title: "Equinox", tag: "Active")
                phoneLogoRow(img: media.quickbooks, title: "Cloud Backup", tag: "Auto")
            }
        }
    }

    private func phoneMetaRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 6.8, weight: .medium))
                .foregroundStyle(Color(hex: "#94A3B8"))
            Spacer()
            Text(value)
                .font(.system(size: 6.8, weight: .semibold))
                .foregroundStyle(Color.white)
        }
    }

    private func phoneLogoRow(img: NSImage, title: String, tag: String) -> some View {
        HStack(spacing: 4) {
            Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: 15, height: 15)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
            Text(title)
                .font(.system(size: 6.7, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 2)
            Text(tag)
                .font(.system(size: 5.8, weight: .bold))
                .foregroundStyle(Color(hex: "#34D399"))
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 5.5)
        .padding(.vertical, 4.5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color(hex: "#182236"))
        )
    }
}

/// Pre-rendered soft elevation shadow helper so opaque cross-fading device cards never double their drop shadows.
struct SoftShadowPlateView: View {
    let bodyWidth: CGFloat
    let bodyHeight: CGFloat
    let cornerRadius: CGFloat
    let pad: CGFloat
    let opacity: Double
    let blur: CGFloat
    let yOffset: CGFloat

    var body: some View {
        ZStack {
            Color.clear
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color.black)
                .frame(width: bodyWidth, height: bodyHeight)
                .shadow(color: Color.black.opacity(opacity), radius: blur, x: 0, y: yOffset)
        }
        .frame(width: bodyWidth + pad * 2, height: bodyHeight + pad * 2)
    }
}

// ============================================================================
// MARK: - PLACEMENT 2: iOS App Store Search Results (3840 x 2560 px)
// Canvas: 1920 x 1280 pt @ 2.0x (3840 x 2560 px)
// Central Art Safe Area: 1084 x 515 pt @ (x: 418, y: 382.5) -> 2168 x 1030 px @ (836, 765)
// ============================================================================

struct SearchSpreadsheetRowModel {
    let title: String
    let collection: String
    let collectionColorHex: String
    let collectionBgHex: String
    let collectionIcon: String
    let details: String
    let hasFiveStars: Bool
    let statusValue: String
    let statusBadgeHex: String?
    let seedThumbnail: NSImage?
    let fallbackSymbol: String
    let fallbackSymbolHex: String
}

func makeSearchSpreadsheetRows(media: CreativeSeedMedia) -> [SearchSpreadsheetRowModel] {
    [
        SearchSpreadsheetRowModel(
            title: "Linea Micra Espresso",
            collection: "Home & Gear",
            collectionColorHex: "#0F766E",
            collectionBgHex: "#CCFBF1",
            collectionIcon: "cube.fill",
            details: "Kitchen · 2-Yr Warranty",
            hasFiveStars: false,
            statusValue: "Insured",
            statusBadgeHex: "#0D9488",
            seedThumbnail: media.espresso,
            fallbackSymbol: "cup.and.saucer.fill",
            fallbackSymbolHex: "#0D9488"
        ),
        SearchSpreadsheetRowModel(
            title: "Sightglass Coffee",
            collection: "Favorite Places",
            collectionColorHex: "#B45309",
            collectionBgHex: "#FEF3C7",
            collectionIcon: "mappin.and.ellipse",
            details: "SoMa · ",
            hasFiveStars: true,
            statusValue: "Pinned",
            statusBadgeHex: "#D97706",
            seedThumbnail: nil,
            fallbackSymbol: "cup.and.heat.waves.fill",
            fallbackSymbolHex: "#D97706"
        ),
        SearchSpreadsheetRowModel(
            title: "Kitchen Refresh",
            collection: "Projects",
            collectionColorHex: "#1D4ED8",
            collectionBgHex: "#DBEAFE",
            collectionIcon: "hammer.fill",
            details: "In Progress · 8 tasks",
            hasFiveStars: false,
            statusValue: "On Track",
            statusBadgeHex: "#2563EB",
            seedThumbnail: nil,
            fallbackSymbol: "ruler.fill",
            fallbackSymbolHex: "#2563EB"
        ),
        SearchSpreadsheetRowModel(
            title: "Apple One",
            collection: "Subscriptions",
            collectionColorHex: "#4338CA",
            collectionBgHex: "#E0E7FF",
            collectionIcon: "repeat.circle.fill",
            details: "Monthly · Family",
            hasFiveStars: false,
            statusValue: "Active",
            statusBadgeHex: "#4F46E5",
            seedThumbnail: media.appleOne,
            fallbackSymbol: "apple.logo",
            fallbackSymbolHex: "#4F46E5"
        ),
        SearchSpreadsheetRowModel(
            title: "Passports & IDs",
            collection: "Private Vault",
            collectionColorHex: "#BE123C",
            collectionBgHex: "#FFE4E6",
            collectionIcon: "lock.shield.fill",
            details: "Face ID Locked",
            hasFiveStars: false,
            statusValue: "Protected",
            statusBadgeHex: "#059669",
            seedThumbnail: nil,
            fallbackSymbol: "lock.fill",
            fallbackSymbolHex: "#E11D48"
        ),
        SearchSpreadsheetRowModel(
            title: "Eames Lounge Chair",
            collection: "Home & Gear",
            collectionColorHex: "#0F766E",
            collectionBgHex: "#CCFBF1",
            collectionIcon: "cube.fill",
            details: "Living Room · White Oak",
            hasFiveStars: false,
            statusValue: "Cataloged",
            statusBadgeHex: "#0F766E",
            seedThumbnail: media.loungeChair,
            fallbackSymbol: "chair.lounge.fill",
            fallbackSymbolHex: "#0D9488"
        ),
        SearchSpreadsheetRowModel(
            title: "Tartine Manufactory",
            collection: "Favorite Places",
            collectionColorHex: "#B45309",
            collectionBgHex: "#FEF3C7",
            collectionIcon: "mappin.and.ellipse",
            details: "Mission · ",
            hasFiveStars: true,
            statusValue: "Pinned",
            statusBadgeHex: "#D97706",
            seedThumbnail: nil,
            fallbackSymbol: "fork.knife",
            fallbackSymbolHex: "#EA580C"
        ),
        SearchSpreadsheetRowModel(
            title: "Equinox Club",
            collection: "Subscriptions",
            collectionColorHex: "#4338CA",
            collectionBgHex: "#E0E7FF",
            collectionIcon: "repeat.circle.fill",
            details: "Monthly · Fitness",
            hasFiveStars: false,
            statusValue: "Auto-Renew",
            statusBadgeHex: "#6366F1",
            seedThumbnail: media.equinox,
            fallbackSymbol: "figure.run",
            fallbackSymbolHex: "#4F46E5"
        ),
        SearchSpreadsheetRowModel(
            title: "Summer Coastal Trip",
            collection: "Projects",
            collectionColorHex: "#1D4ED8",
            collectionBgHex: "#DBEAFE",
            collectionIcon: "airplane",
            details: "Planning · 12 stops",
            hasFiveStars: false,
            statusValue: "Planned",
            statusBadgeHex: "#0284C7",
            seedThumbnail: nil,
            fallbackSymbol: "sun.max.fill",
            fallbackSymbolHex: "#0284C7"
        ),
        SearchSpreadsheetRowModel(
            title: "Walnut Dining Table",
            collection: "Home & Gear",
            collectionColorHex: "#0F766E",
            collectionBgHex: "#CCFBF1",
            collectionIcon: "cube.fill",
            details: "Dining Room · Solid Wood",
            hasFiveStars: false,
            statusValue: "Insured",
            statusBadgeHex: "#0D9488",
            seedThumbnail: media.walnutTable,
            fallbackSymbol: "table.furniture.fill",
            fallbackSymbolHex: "#0D9488"
        )
    ]
}

/// Static background + "Organize Anything." headline + Liquid Glass Spreadsheet Card shell & sticky 48pt column header.
/// Strictly positioned inside the 1084 x 515 pt Central Safe Area (x: 418..1502, y: 382.5..897.5 pt):
///   - Headline lockup at y = 412..476 pt (824..952 px)
///   - Spreadsheet Card (1024 x 372 pt = 2048 x 744 px) at x = 448..1472 pt (896..2944 px), y = 496..868 pt (992..1736 px)
///     - Sticky frosted header bar (48 pt = 96 px tall): y = 496..544 pt (992..1088 px)
///     - Scrolling rows viewport  (324 pt = 648 px tall = exact 6 x 54 pt rows): y = 544..868 pt (1088..1736 px)
struct SearchResultsBaseStageView: View {
    static let cardXPt: CGFloat = 448.0
    static let cardYPt: CGFloat = 496.0
    static let cardWPt: CGFloat = 1024.0
    static let cardHPt: CGFloat = 372.0
    static let headerHPt: CGFloat = 48.0
    static let viewportHPt: CGFloat = 324.0
    static let cardRadiusPt: CGFloat = 22.0

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Full 1920 x 1280 pt Apple-Editorial Light studio canvas
            LinearGradient(
                colors: [Color(hex: "#F5F7FA"), Color(hex: "#EEF2F9"), Color(hex: "#EBF0F8")],
                startPoint: .top,
                endPoint: .bottom
            )

            // Soft auxiliary studio radial blooms
            RadialGradient(
                colors: [Color.white.opacity(0.95), Color.clear],
                center: UnitPoint(x: 0.50, y: 0.28),
                startRadius: 20,
                endRadius: 680
            )
            RadialGradient(
                colors: [Color(hex: "#DBEAFE").opacity(0.42), Color.clear],
                center: UnitPoint(x: 0.24, y: 0.65),
                startRadius: 20,
                endRadius: 620
            )
            RadialGradient(
                colors: [Color(hex: "#CCFBF1").opacity(0.36), Color.clear],
                center: UnitPoint(x: 0.78, y: 0.62),
                startRadius: 20,
                endRadius: 620
            )

            // Headline Lockup centered at top of safe zone (y: 412 pt = 824 px)
            HStack(spacing: 16) {
                CurioEmblemBadgeView(sizePt: 46)

                Text("Organize Anything.")
                    .font(.system(size: 54, weight: .bold, design: .default))
                    .kerning(-1.6)
                    .foregroundStyle(Color(hex: "#0F172A"))
            }
            .frame(width: 1084, height: 64, alignment: .center)
            .offset(x: 418, y: 412)

            // Liquid Glass Spreadsheet Hero Card shell + sticky column header bar
            VStack(spacing: 0) {
                // Sticky frosted Liquid Glass column header bar (48 pt tall)
                HStack(spacing: 0) {
                    headerCell(title: "Item", icon: "square.grid.2x2.fill", width: 376, alignLeading: true, padLeading: 24)
                    headerDivider
                    headerCell(title: "Collection", icon: "folder.fill", width: 224, alignLeading: true, padLeading: 16)
                    headerDivider
                    headerCell(title: "Details", icon: "sparkles", width: 256, alignLeading: true, padLeading: 16)
                    headerDivider
                    headerCell(title: "Status", icon: "checkmark.seal.fill", width: 165, alignLeading: false, padLeading: 12, padTrailing: 24)
                }
                .frame(width: Self.cardWPt, height: Self.headerHPt)
                .background(
                    LinearGradient(
                        colors: [Color(hex: "#F8FAFC"), Color(hex: "#F1F5F9")],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                // Pure white card body behind scrolling rows
                Color.white
                    .frame(width: Self.cardWPt, height: Self.viewportHPt)
            }
            .frame(width: Self.cardWPt, height: Self.cardHPt)
            .clipShape(RoundedRectangle(cornerRadius: Self.cardRadiusPt, style: .continuous))
            .shadow(color: Color(hex: "#0F172A").opacity(0.08), radius: 18, x: 0, y: 8)
            .shadow(color: Color(hex: "#0F172A").opacity(0.04), radius: 4, x: 0, y: 2)
            .offset(x: Self.cardXPt, y: Self.cardYPt)
        }
        .frame(width: 1920, height: 1280)
    }

    private var headerDivider: some View {
        Rectangle()
            .fill(Color(hex: "#CBD5E1").opacity(0.75))
            .frame(width: 1, height: 22)
    }

    private func headerCell(
        title: String,
        icon: String,
        width: CGFloat,
        alignLeading: Bool,
        padLeading: CGFloat,
        padTrailing: CGFloat = 10
    ) -> some View {
        HStack(spacing: 6) {
            if !alignLeading { Spacer(minLength: 0) }
            Image(systemName: icon)
                .font(.system(size: 12.5, weight: .bold))
                .foregroundStyle(Color(hex: "#64748B"))
            Text(title)
                .font(.system(size: 14.5, weight: .bold))
                .kerning(-0.15)
                .foregroundStyle(Color(hex: "#334155"))
            if alignLeading { Spacer(minLength: 0) }
        }
        .padding(.leading, padLeading)
        .padding(.trailing, padTrailing)
        .frame(width: width, height: Self.headerHPt)
    }
}

/// Tall pre-rendered 20-row (2x 10-row cycle = 1080 pt = 2160 px @ 2x) spreadsheet strip.
/// Each row is exact `54.0 pt` (`108.0 px`) tall so `row 0..9` (`0..540 pt`) and `row 10..19` (`540..1080 pt`) are bit-identical!
struct SearchSpreadsheetStripView: View {
    let baseRows: [SearchSpreadsheetRowModel]

    var body: some View {
        let tiledRows = baseRows + baseRows // 20 rows total = 1080.0 pt tall
        VStack(spacing: 0) {
            ForEach(0..<tiledRows.count, id: \.self) { idx in
                let row = tiledRows[idx]
                let isEven = (idx % 2 == 0)
                ZStack(alignment: .bottom) {
                    (isEven ? Color.white : Color(hex: "#F8FAFC"))

                    HStack(spacing: 0) {
                        // Column 1: Thumbnail + Oversized Item Name (377 pt)
                        HStack(spacing: 13) {
                            rowThumbnail(row)
                            Text(row.title)
                                .font(.system(size: 19.0, weight: .bold))
                                .kerning(-0.35)
                                .foregroundStyle(Color(hex: "#0F172A"))
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.leading, 24)
                        .padding(.trailing, 10)
                        .frame(width: 377, height: 54)

                        columnHairline

                        // Column 2: Crisp Colorful Collection Badge (224 pt)
                        HStack(spacing: 0) {
                            HStack(spacing: 6) {
                                Image(systemName: row.collectionIcon)
                                    .font(.system(size: 12.5, weight: .bold))
                                Text(row.collection)
                                    .font(.system(size: 14.5, weight: .bold))
                                    .kerning(-0.2)
                            }
                            .foregroundStyle(Color(hex: row.collectionColorHex))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(Color(hex: row.collectionBgHex))
                                    .overlay(
                                        Capsule(style: .continuous)
                                            .strokeBorder(Color(hex: row.collectionColorHex).opacity(0.24), lineWidth: 1.0)
                                    )
                            )
                            Spacer(minLength: 0)
                        }
                        .padding(.leading, 16)
                        .frame(width: 224, height: 54)

                        columnHairline

                        // Column 3: Details + Golden 5-Star Ratings (256 pt)
                        HStack(spacing: 0) {
                            Text(row.details)
                                .font(.system(size: 16.0, weight: .semibold))
                                .kerning(-0.2)
                                .foregroundStyle(Color(hex: "#334155"))
                            if row.hasFiveStars {
                                Text("★★★★★")
                                    .font(.system(size: 14.5, weight: .bold))
                                    .kerning(0.6)
                                    .foregroundStyle(Color(hex: "#F59E0B"))
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.leading, 16)
                        .padding(.trailing, 8)
                        .frame(width: 256, height: 54)

                        columnHairline

                        // Column 4: High-Contrast Status Pill or Bold Value (164 pt)
                        HStack(spacing: 0) {
                            Spacer(minLength: 0)
                            if let badgeHex = row.statusBadgeHex {
                                Text(row.statusValue)
                                    .font(.system(size: 14.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(Color.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 5.5)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(Color(hex: badgeHex))
                                    )
                            } else {
                                Text(row.statusValue)
                                    .font(.system(size: 18.0, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .kerning(-0.3)
                                    .foregroundStyle(Color(hex: "#0F172A"))
                            }
                        }
                        .padding(.trailing, 24)
                        .frame(width: 164, height: 54)
                    }

                    // Crisp bottom row gridline
                    Rectangle()
                        .fill(Color(hex: "#E2E8F0"))
                        .frame(width: 1024, height: 1)
                }
                .frame(width: 1024, height: 54)
            }
        }
        .frame(width: 1024, height: 1080)
    }

    private var columnHairline: some View {
        Rectangle()
            .fill(Color(hex: "#F1F5F9"))
            .frame(width: 1, height: 54)
    }

    @ViewBuilder
    private func rowThumbnail(_ row: SearchSpreadsheetRowModel) -> some View {
        if let img = row.seedThumbnail {
            Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: 36, height: 36)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color(hex: "#CBD5E1").opacity(0.75), lineWidth: 0.8)
                )
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(hex: row.fallbackSymbolHex).opacity(0.14))
                Image(systemName: row.fallbackSymbol)
                    .font(.system(size: 16.5, weight: .bold))
                    .foregroundStyle(Color(hex: row.fallbackSymbolHex))
            }
            .frame(width: 36, height: 36)
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Color(hex: row.fallbackSymbolHex).opacity(0.25), lineWidth: 0.8)
            )
        }
    }
}

// ============================================================================
// MARK: - CoreGraphics 60fps Frame Compositors
// ============================================================================

struct HeaderPreRenderedAssets {
    let baseBG: CGImage
    let breathingGlow: CGImage
    let leftCopy: CGImage
    let macShadow: CGImage
    let macCards: [CGImage]
    let phoneShadow: CGImage
    let phoneCards: [CGImage]
}

func computeHeaderTransition(at t: Double) -> (primary: Int, secondary: Int, blend: Double) {
    // 0.0..3.6s: Home & Gear (0) [100% at t = 3.0s poster!]
    // 3.6..4.2s: cross-fade 0 -> 1 (Favorite Places Map)
    // 4.2..5.7s: Favorite Places Map (1)
    // 5.7..6.3s: cross-fade 1 -> 2 (Subscriptions Chart)
    // 6.3..7.8s: Subscriptions Chart (2)
    // 7.8..8.4s: cross-fade 2 -> 0 (Home & Gear)
    // 8.4..10.0s: Home & Gear (0) [matches t = 0.0!]
    if t < 3.6 {
        return (0, 0, 0.0)
    } else if t < 4.2 {
        return (0, 1, easeInOutCubic((t - 3.6) / 0.6))
    } else if t < 5.7 {
        return (1, 1, 0.0)
    } else if t < 6.3 {
        return (1, 2, easeInOutCubic((t - 5.7) / 0.6))
    } else if t < 7.8 {
        return (2, 2, 0.0)
    } else if t < 8.4 {
        return (2, 0, easeInOutCubic((t - 7.8) / 0.6))
    } else {
        return (0, 0, 0.0)
    }
}

func drawCurioAnimatedEmblem(
    in ctx: CGContext,
    t: Double,
    emblemTopLeftPx: CGRect,
    canvasHPx: CGFloat,
    sRGB: CGColorSpace
) {
    // Trim interval choreography:
    //   0.0 -> 2.4s: trimmedPath(from: 0, to: easeInOut(t / 2.4))
    //   2.4 -> 8.2s: fully drawn (0.0 .. 1.0) with gentle breathing specular sheen
    //   8.2 -> 10.0s: trimmedPath(from: easeInOut((t - 8.2) / 1.8), to: 1.0)
    let uFrom: Double
    let uTo: Double
    let activeTipU: Double?
    let tipGlowStrength: Double

    if t < 2.4 {
        let p = easeInOutCubic(t / 2.4)
        uFrom = 0.0
        uTo = p
        activeTipU = p
        tipGlowStrength = sin(Double.pi * clamp01(t / 2.4))
    } else if t <= 8.2 {
        uFrom = 0.0
        uTo = 1.0
        activeTipU = nil
        tipGlowStrength = 0.0
    } else {
        let q = easeInOutCubic((t - 8.2) / 1.8)
        uFrom = q
        uTo = 1.0
        activeTipU = q
        tipGlowStrength = sin(Double.pi * clamp01((t - 8.2) / 1.8))
    }

    let visibleSpan = uTo - uFrom
    guard visibleSpan > 0.0015 else { return }

    // Smooth edge fade over the very first/last ~25ms so zero-length round caps never pop
    let endpointAlpha = CGFloat(min(1.0, visibleSpan / 0.028))

    // Ambient sapphire-cyan halo behind the emblem (scales smoothly with drawn fraction)
    let haloAlpha = CGFloat(0.24 * min(1.0, visibleSpan * 1.4)) * endpointAlpha
    if haloAlpha > 0.005 {
        let centerCG = CGPoint(x: emblemTopLeftPx.midX, y: canvasHPx - emblemTopLeftPx.midY)
        let colors = [
            CGColor(srgbRed: 0.22, green: 0.74, blue: 0.97, alpha: haloAlpha),
            CGColor(srgbRed: 0.25, green: 0.38, blue: 0.95, alpha: haloAlpha * 0.40),
            CGColor(srgbRed: 0.05, green: 0.08, blue: 0.14, alpha: 0.0)
        ] as CFArray
        if let grad = CGGradient(colorsSpace: sRGB, colors: colors, locations: [0.0, 0.48, 1.0]) {
            ctx.saveGState()
            ctx.drawRadialGradient(
                grad,
                startCenter: centerCG,
                startRadius: 2.0,
                endCenter: centerCG,
                endRadius: emblemTopLeftPx.width * 0.62,
                options: []
            )
            ctx.restoreGState()
        }
    }

    let strokeWidthPx = emblemTopLeftPx.width * CGFloat(CurioEmblemMath.strokeWidth / CurioEmblemMath.artSpan)
    let sheenPhase = 0.5 + 0.5 * sin(2.0 * Double.pi * (t / 10.0))

    for shift in [CGPoint.zero, CurioEmblemMath.twinShift] {
        guard let loopPath = CurioEmblemMath.makeTrimmedCGPath(
            from: uFrom,
            to: uTo,
            shift: shift,
            destTopLeftRect: emblemTopLeftPx,
            canvasH: canvasHPx
        ) else { continue }

        // Soft outer luminous bloom along the stroked twin loop
        ctx.saveGState()
        ctx.setAlpha(endpointAlpha * 0.28)
        ctx.addPath(loopPath)
        ctx.setLineWidth(strokeWidthPx * 1.55)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(CGColor(srgbRed: 0.35, green: 0.78, blue: 1.0, alpha: 1.0))
        ctx.strokePath()
        ctx.restoreGState()

        // Crisp pure-white + breathing Liquid Glass specular gradient stroke
        let strokedOutline = loopPath.copy(
            strokingWithWidth: strokeWidthPx,
            lineCap: .round,
            lineJoin: .round,
            miterLimit: 4.0
        )
        ctx.saveGState()
        ctx.setAlpha(endpointAlpha)
        ctx.addPath(strokedOutline)
        ctx.clip()

        let cTop = CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
        let cMid = CGColor(
            srgbRed: CGFloat(0.90 + 0.10 * sheenPhase),
            green: CGFloat(0.96 + 0.04 * sheenPhase),
            blue: 1.0,
            alpha: 1.0
        )
        let cBot = CGColor(srgbRed: 0.86, green: 0.93, blue: 1.0, alpha: 1.0)
        if let strokeGrad = CGGradient(
            colorsSpace: sRGB,
            colors: [cTop, cMid, cBot] as CFArray,
            locations: [0.0, CGFloat(0.30 + 0.40 * sheenPhase), 1.0]
        ) {
            let pStart = CGPoint(x: emblemTopLeftPx.minX, y: canvasHPx - emblemTopLeftPx.minY)
            let pEnd = CGPoint(x: emblemTopLeftPx.maxX, y: canvasHPx - emblemTopLeftPx.maxY)
            ctx.drawLinearGradient(strokeGrad, start: pStart, end: pEnd, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        } else {
            ctx.setFillColor(cTop)
            ctx.fill(CGRect(x: 0, y: 0, width: 3840, height: canvasHPx))
        }
        ctx.restoreGState()

        // Luminous drawing-tip / un-drawing-tail glow orb
        if let tipU = activeTipU, tipGlowStrength > 0.01 {
            let svgTip = CurioEmblemMath.pointInSVG(u: tipU, shift: shift)
            let cgTip = CurioEmblemMath.mapSVGToCG(svgPt: svgTip, destTopLeftRect: emblemTopLeftPx, canvasH: canvasHPx)
            let gAlpha = CGFloat(tipGlowStrength) * endpointAlpha
            let tipColors = [
                CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: gAlpha * 0.95),
                CGColor(srgbRed: 0.38, green: 0.85, blue: 1.0, alpha: gAlpha * 0.65),
                CGColor(srgbRed: 0.15, green: 0.45, blue: 0.98, alpha: 0.0)
            ] as CFArray
            if let tipGrad = CGGradient(colorsSpace: sRGB, colors: tipColors, locations: [0.0, 0.35, 1.0]) {
                ctx.saveGState()
                ctx.drawRadialGradient(
                    tipGrad,
                    startCenter: cgTip,
                    startRadius: 0.5,
                    endCenter: cgTip,
                    endRadius: strokeWidthPx * 1.45,
                    options: []
                )
                ctx.restoreGState()
            }
        }
    }
}

func renderHeaderFrame(
    in ctx: CGContext,
    t: Double,
    assets: HeaderPreRenderedAssets,
    sRGB: CGColorSpace
) {
    let W: CGFloat = 3840
    let H: CGFloat = 1646
    let fullRect = CGRect(x: 0, y: 0, width: W, height: H)

    // 1. Opaque Obsidian Dark studio canvas
    ctx.setAlpha(1.0)
    ctx.draw(assets.baseBG, in: fullRect)

    // 2. Seamless 10.0s sinusoidal breathing Liquid Glass atmosphere
    let phase = 2.0 * Double.pi * (t / 10.0)
    let glowAlpha = CGFloat(0.62 + 0.38 * sin(phase))
    let glowDriftX = CGFloat(18.0 * cos(phase))
    ctx.saveGState()
    ctx.setAlpha(glowAlpha)
    ctx.draw(assets.breathingGlow, in: CGRect(x: glowDriftX, y: 0, width: W, height: H))
    ctx.restoreGState()

    // 3. Left-column typography inside Safe Area:
    //    Safe X: 1097..2743 px (548.5..1371.5 pt), Safe Y: 493..1154 px (246.5..577.0 pt).
    //    Left copy box: (568, 296, 330, 230) pt => (1136, 592, 660, 460) px.
    let copyRect = cgRectTopLeft(x: 1136, y: 592, w: 660, h: 460, canvasH: H)
    ctx.draw(assets.leftCopy, in: copyRect)

    // 4. Animated Curio Continuous-Line Twin-Loop Emblem inside (570, 298, 70, 70) pt => (1140, 596, 140, 140) px
    let emblemTopLeftPx = CGRect(x: 1140, y: 596, width: 140, height: 140)
    drawCurioAnimatedEmblem(in: ctx, t: t, emblemTopLeftPx: emblemTopLeftPx, canvasHPx: H, sRGB: sRGB)

    // 5. Right-column Multi-Device Liquid Glass Hero strictly inside Safe Area:
    //    Sinusoidal vertical float (t=0 and t=10 are mathematically identical):
    let dyMacPx = CGFloat(6.5 * sin(phase))
    let dyPhonePx = CGFloat(9.0 * sin(phase - 0.42))
    let trans = computeHeaderTransition(at: t)

    // 5a. Elevated dark-mode macOS / iPadOS workspace card:
    //     (890, 274, 368, 244) pt => (1780, 548, 736, 488) px (right edge 2516 <= 2743, bottom 1036 + 6.5 = 1042.5 <= 1154)
    let macX: CGFloat = 1780
    let macY: CGFloat = 548 + dyMacPx
    let macW: CGFloat = 736
    let macH: CGFloat = 488
    let macShadowPad: CGFloat = 56 // 28 pt @ 2x
    ctx.draw(
        assets.macShadow,
        in: cgRectTopLeft(
            x: macX - macShadowPad,
            y: macY - macShadowPad,
            w: macW + macShadowPad * 2,
            h: macH + macShadowPad * 2,
            canvasH: H
        )
    )
    ctx.saveGState()
    let macClip = roundedCGPathTopLeft(x: macX, y: macY, w: macW, h: macH, radius: 28, canvasH: H)
    ctx.addPath(macClip)
    ctx.clip()
    let macDest = cgRectTopLeft(x: macX, y: macY, w: macW, h: macH, canvasH: H)
    ctx.draw(assets.macCards[trans.primary], in: macDest)
    if trans.blend > 0.0005 {
        ctx.setAlpha(CGFloat(trans.blend))
        ctx.draw(assets.macCards[trans.secondary], in: macDest)
    }
    ctx.restoreGState()

    // 5b. Foreground Natural Titanium iPhone 18 Pro Max:
    //     (1236, 304, 118, 242) pt => (2472, 608, 236, 484) px (right edge 2708 <= 2743, bottom 1092 + 9 = 1101 <= 1154)
    let phoneX: CGFloat = 2472
    let phoneY: CGFloat = 608 + dyPhonePx
    let phoneW: CGFloat = 236
    let phoneH: CGFloat = 484
    let phoneShadowPad: CGFloat = 56
    ctx.draw(
        assets.phoneShadow,
        in: cgRectTopLeft(
            x: phoneX - phoneShadowPad,
            y: phoneY - phoneShadowPad,
            w: phoneW + phoneShadowPad * 2,
            h: phoneH + phoneShadowPad * 2,
            canvasH: H
        )
    )
    ctx.saveGState()
    let phoneClip = roundedCGPathTopLeft(x: phoneX, y: phoneY, w: phoneW, h: phoneH, radius: 42, canvasH: H)
    ctx.addPath(phoneClip)
    ctx.clip()
    let phoneDest = cgRectTopLeft(x: phoneX, y: phoneY, w: phoneW, h: phoneH, canvasH: H)
    ctx.draw(assets.phoneCards[trans.primary], in: phoneDest)
    if trans.blend > 0.0005 {
        ctx.setAlpha(CGFloat(trans.blend))
        ctx.draw(assets.phoneCards[trans.secondary], in: phoneDest)
    }
    ctx.restoreGState()
}

struct SearchPreRenderedAssets {
    let baseStage: CGImage
    let rowsStrip: CGImage
}

func renderSearchFrame(
    in ctx: CGContext,
    frameIndex: Int,
    totalFrames: Int,
    assets: SearchPreRenderedAssets
) {
    let W: CGFloat = 3840
    let H: CGFloat = 2560
    let fullRect = CGRect(x: 0, y: 0, width: W, height: H)

    // 1. Opaque Apple-Editorial Light canvas + "Organize Anything." + sticky 46pt column header bar
    ctx.setAlpha(1.0)
    ctx.draw(assets.baseStage, in: fullRect)

    // 2. Clipped scrolling rows viewport:
    //    Card: (448, 496, 1024, 372) pt => (896, 992, 2048, 744) px
    //    Sticky Header: 48 pt => 96 px (y: 992..1088 px)
    //    Rows Viewport: 324 pt => 648 px = exact 6 x 108 px rows (x: 896..2944 px, y: 1088..1736 px)
    //    Strip total height: 20 rows * 108 px = 2160 px; 1 seamless 10-row cycle = 1080.0 px (1.8 px / frame).
    let vpX: CGFloat = 896
    let vpTopY: CGFloat = 1088
    let vpW: CGFloat = 2048
    let vpH: CGFloat = 648
    let stripH: CGFloat = 2160
    let cyclePx: CGFloat = 1080.0

    let scrollPx = cyclePx * (CGFloat(frameIndex) / CGFloat(totalFrames))
    // In CG bottom-left coords:
    //   Viewport top is at cgVpTop = H - vpTopY = 2560 - 1088 = 1472.
    //   At scrollPx = 0, top of strip (drawY + stripH) aligns with cgVpTop => drawY = cgVpTop - stripH.
    //   Scrolling down through rows translates the strip UPWARD on screen by +scrollPx => drawY += scrollPx.
    let cgVpTop = H - vpTopY
    let drawY = (cgVpTop - stripH) + scrollPx

    ctx.saveGState()
    let vpClip = roundedCGPathTopLeft(
        x: vpX,
        y: vpTopY,
        w: vpW,
        h: vpH,
        radius: 44,
        topCorners: false,
        bottomCorners: true,
        canvasH: H
    )
    ctx.addPath(vpClip)
    ctx.clip()
    ctx.draw(assets.rowsStrip, in: CGRect(x: vpX, y: drawY, width: vpW, height: stripH))

    // Subtle frosted inner drop-shadow right below the sticky header bar for Liquid Glass depth
    let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
    let shadeColors = [
        CGColor(srgbRed: 0.06, green: 0.09, blue: 0.16, alpha: 0.07),
        CGColor(srgbRed: 0.06, green: 0.09, blue: 0.16, alpha: 0.0)
    ] as CFArray
    if let shadeGrad = CGGradient(colorsSpace: sRGB, colors: shadeColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            shadeGrad,
            start: CGPoint(x: vpX, y: cgVpTop),
            end: CGPoint(x: vpX, y: cgVpTop - 14),
            options: []
        )
    }
    ctx.restoreGState()

    // Crisp sticky header bottom divider + outer Liquid Glass card border
    ctx.saveGState()
    ctx.setFillColor(CGColor(srgbRed: 0.78, green: 0.83, blue: 0.89, alpha: 1.0))
    ctx.fill(CGRect(x: vpX, y: cgVpTop - 1.5, width: vpW, height: 1.5))

    let cardBorderPath = roundedCGPathTopLeft(x: 896, y: 992, w: 2048, h: 744, radius: 44, canvasH: H)
    ctx.addPath(cardBorderPath)
    ctx.setLineWidth(2.0)
    ctx.setStrokeColor(CGColor(srgbRed: 0.80, green: 0.85, blue: 0.91, alpha: 0.95))
    ctx.strokePath()
    ctx.restoreGState()
}

// ============================================================================
// MARK: - Main Entrypoint
// ============================================================================

@MainActor
func runCreativeAssetPipeline() throws {
    let startWall = CFAbsoluteTimeGetCurrent()
    NSApplication.shared.setActivationPolicy(.prohibited)

    let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    let seedDir = repoRoot.appendingPathComponent("marketing/assets/seed-media", isDirectory: true)
    let outDir = repoRoot.appendingPathComponent("AppStoreConnectScreenshots/Creative-Assets", isDirectory: true)
    try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

    let media = CreativeSeedMedia(seedDir: seedDir)
    let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

    // ------------------------------------------------------------------------
    // 1. PRODUCT PAGE HEADER (3840 x 1646 px @ 60fps, 10.0s = 600 frames)
    // ------------------------------------------------------------------------
    print("▶ Pre-rendering SwiftUI layers for iOS Product Page Header (3840 × 1646)...")
    let headerAssets = HeaderPreRenderedAssets(
        baseBG: try rasterizeView(HeaderBackdropBaseView(), widthPt: 1920, heightPt: 823, scale: 2.0, opaque: true, label: "HeaderBackdrop"),
        breathingGlow: try rasterizeView(HeaderAmbientBreathingLayerView(), widthPt: 1920, heightPt: 823, scale: 2.0, opaque: false, label: "HeaderGlow"),
        leftCopy: try rasterizeView(HeaderLeftCopyView(), widthPt: 330, heightPt: 230, scale: 2.0, opaque: false, label: "HeaderLeftCopy"),
        macShadow: try rasterizeView(
            SoftShadowPlateView(bodyWidth: 368, bodyHeight: 244, cornerRadius: 14, pad: 28, opacity: 0.50, blur: 18, yOffset: 10),
            widthPt: 424, heightPt: 300, scale: 2.0, opaque: false, label: "MacShadow"
        ),
        macCards: try HeaderHeroMode.allCases.map { mode in
            try rasterizeView(HeaderMacWorkspaceCardView(mode: mode, media: media), widthPt: 368, heightPt: 244, scale: 2.0, opaque: true, label: "MacCard-\(mode)")
        },
        phoneShadow: try rasterizeView(
            SoftShadowPlateView(bodyWidth: 118, bodyHeight: 242, cornerRadius: 21, pad: 28, opacity: 0.62, blur: 16, yOffset: 10),
            widthPt: 174, heightPt: 298, scale: 2.0, opaque: false, label: "PhoneShadow"
        ),
        phoneCards: try HeaderHeroMode.allCases.map { mode in
            try rasterizeView(HeaderTitaniumPhoneView(mode: mode, media: media), widthPt: 118, heightPt: 242, scale: 2.0, opaque: false, label: "PhoneCard-\(mode)")
        }
    )

    let headerW = 3840
    let headerH = 1646
    guard let headerCtx = CGContext(
        data: nil,
        width: headerW,
        height: headerH,
        bitsPerComponent: 8,
        bytesPerRow: headerW * 4,
        space: sRGB,
        bitmapInfo: bitmapInfo
    ), let headerBuf = headerCtx.data else {
        throw RendererError.contextCreationFailed("Header 3840x1646 buffer")
    }
    headerCtx.interpolationQuality = .high

    // Static PNG & Poster Frame at hero peak t = 3.0s (Emblem 100% fully drawn & crisp!)
    let headerPNGURL = outDir.appendingPathComponent("iOS_Product_Page_Header_3840x1646.png")
    let headerPosterURL = outDir.appendingPathComponent("iOS_Product_Page_Header_Poster_3840x1646.png")
    renderHeaderFrame(in: headerCtx, t: 3.0, assets: headerAssets, sRGB: sRGB)
    guard let headerPeakCG = headerCtx.makeImage() else {
        throw RendererError.imageRenderFailed("Header peak CGImage")
    }
    let darkFallback = CGColor(srgbRed: 11.0 / 255.0, green: 14.0 / 255.0, blue: 20.0 / 255.0, alpha: 1.0)
    try writeOpaque24BitPNG(headerPeakCG, to: headerPNGURL, fallbackFill: darkFallback)
    try writeOpaque24BitPNG(headerPeakCG, to: headerPosterURL, fallbackFill: darkFallback)

    // 600-frame 60fps seamless video piped directly to ffmpeg
    let headerMP4URL = outDir.appendingPathComponent("iOS_Product_Page_Header_3840x1646_60fps.mp4")
    let headerMOVURL = outDir.appendingPathComponent("iOS_Product_Page_Header_3840x1646_60fps.mov")
    print("▶ Rendering 600 frames @ 60fps for Product Page Header -> ffmpeg...")
    let headerEncoder = try RawVideoFFmpegPipe(
        width: headerW,
        height: headerH,
        fps: 60,
        mp4URL: headerMP4URL,
        movURL: headerMOVURL,
        label: "ProductPageHeader"
    )
    let headerByteCount = headerW * headerH * 4
    for f in 0..<600 {
        let t = Double(f) / 60.0
        renderHeaderFrame(in: headerCtx, t: t, assets: headerAssets, sRGB: sRGB)
        try headerEncoder.writeFrame(bytes: headerBuf, byteCount: headerByteCount)
    }
    try headerEncoder.finishAndCreateMOVCompanion()

    // ------------------------------------------------------------------------
    // 2. SEARCH RESULTS (3840 x 2560 px @ 60fps, 10.0s = 600 frames)
    // ------------------------------------------------------------------------
    print("▶ Pre-rendering SwiftUI layers for iOS Search Results (3840 × 2560)...")
    let rows = makeSearchSpreadsheetRows(media: media)
    let searchAssets = SearchPreRenderedAssets(
        baseStage: try rasterizeView(SearchResultsBaseStageView(), widthPt: 1920, heightPt: 1280, scale: 2.0, opaque: true, label: "SearchBaseStage"),
        rowsStrip: try rasterizeView(SearchSpreadsheetStripView(baseRows: rows), widthPt: 1024, heightPt: 1080, scale: 2.0, opaque: true, label: "SearchRowsStrip")
    )

    let searchW = 3840
    let searchH = 2560
    guard let searchCtx = CGContext(
        data: nil,
        width: searchW,
        height: searchH,
        bitsPerComponent: 8,
        bytesPerRow: searchW * 4,
        space: sRGB,
        bitmapInfo: bitmapInfo
    ), let searchBuf = searchCtx.data else {
        throw RendererError.contextCreationFailed("Search 3840x2560 buffer")
    }
    searchCtx.interpolationQuality = .high

    // Static PNG & Poster Frame at frame 0 (clean aligned rows!)
    let searchPNGURL = outDir.appendingPathComponent("iOS_Search_Results_3840x2560.png")
    let searchPosterURL = outDir.appendingPathComponent("iOS_Search_Results_Poster_3840x2560.png")
    renderSearchFrame(in: searchCtx, frameIndex: 0, totalFrames: 600, assets: searchAssets)
    guard let searchFrame0CG = searchCtx.makeImage() else {
        throw RendererError.imageRenderFailed("Search frame 0 CGImage")
    }
    let lightFallback = CGColor(srgbRed: 245.0 / 255.0, green: 247.0 / 255.0, blue: 250.0 / 255.0, alpha: 1.0)
    try writeOpaque24BitPNG(searchFrame0CG, to: searchPNGURL, fallbackFill: lightFallback)
    try writeOpaque24BitPNG(searchFrame0CG, to: searchPosterURL, fallbackFill: lightFallback)

    // 600-frame 60fps endless downward-scrolling spreadsheet video piped directly to ffmpeg
    let searchMP4URL = outDir.appendingPathComponent("iOS_Search_Results_3840x2560_60fps.mp4")
    let searchMOVURL = outDir.appendingPathComponent("iOS_Search_Results_3840x2560_60fps.mov")
    print("▶ Rendering 600 frames @ 60fps for Search Results -> ffmpeg...")
    let searchEncoder = try RawVideoFFmpegPipe(
        width: searchW,
        height: searchH,
        fps: 60,
        mp4URL: searchMP4URL,
        movURL: searchMOVURL,
        label: "SearchResults"
    )
    let searchByteCount = searchW * searchH * 4
    for f in 0..<600 {
        renderSearchFrame(in: searchCtx, frameIndex: f, totalFrames: 600, assets: searchAssets)
        try searchEncoder.writeFrame(bytes: searchBuf, byteCount: searchByteCount)
    }
    try searchEncoder.finishAndCreateMOVCompanion()

    let elapsed = String(format: "%.2f", CFAbsoluteTimeGetCurrent() - startWall)
    print("✅ Finished rendering all 8 App Store Creative Assets (PNG + Poster + 60fps MP4 + 60fps MOV) in \(elapsed)s!")
}

try MainActor.assumeIsolated {
    try runCreativeAssetPipeline()
}
