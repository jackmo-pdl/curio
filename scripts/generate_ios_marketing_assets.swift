#!/usr/bin/env swift
import AppKit
import Charts
import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import CoreText
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

// Curio — Paste-Inspired Panoramic iOS & iPadOS App Store Asset Generator (v2.6+)
// Uses calibrated official Apple hardware bezels with locked aspect ratios & zero-leak masks.
// Generates:
// - 6 continuous panoramic iPhone 6.9" posters (1320 x 2868 px, 24-bit opaque RGB)
// - 6 continuous panoramic iPad Pro 13" posters (2064 x 2752 px, 24-bit opaque RGB)
// - 3 cross-device website showcase cards (2440 x 1360 px, 24-bit opaque RGB)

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

func loadSeedNSImage(_ filename: String, from dir: URL) -> NSImage {
    let url = dir.appendingPathComponent(filename)
    if let img = NSImage(contentsOf: url), img.isValid {
        return img
    }
    return NSImage(size: NSSize(width: 320, height: 320))
}

func makeQRCodeNSImage(payload: String) -> NSImage {
    let context = CIContext()
    let filter = CIFilter.qrCodeGenerator()
    filter.message = Data(payload.utf8)
    filter.correctionLevel = "M"
    if let out = filter.outputImage {
        let scaled = out.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        if let cg = context.createCGImage(scaled, from: scaled.extent) {
            return NSImage(cgImage: cg, size: NSSize(width: scaled.extent.width, height: scaled.extent.height))
        }
    }
    return NSImage(size: NSSize(width: 160, height: 160))
}

func makeCode128BarcodeNSImage(payload: String) -> NSImage {
    let context = CIContext()
    let filter = CIFilter.code128BarcodeGenerator()
    filter.message = Data(payload.utf8)
    filter.quietSpace = 6
    filter.barcodeHeight = 56
    if let out = filter.outputImage {
        let scaled = out.transformed(by: CGAffineTransform(scaleX: 4, y: 4))
        if let cg = context.createCGImage(scaled, from: scaled.extent) {
            return NSImage(cgImage: cg, size: NSSize(width: scaled.extent.width, height: scaled.extent.height))
        }
    }
    return NSImage(size: NSSize(width: 220, height: 64))
}

func writeOpaquePNG(_ cgImage: CGImage, to url: URL) throws {
    let w = cgImage.width
    let h = cgImage.height
    let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let opaqueCtx = CGContext(
        data: nil,
        width: w,
        height: h,
        bitsPerComponent: 8,
        bytesPerRow: w * 4,
        space: sRGB,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ) else {
        throw NSError(domain: "GenerateIOSAssets", code: 1)
    }
    opaqueCtx.setFillColor(CGColor(srgbRed: 0.965, green: 0.972, blue: 0.988, alpha: 1.0))
    opaqueCtx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    opaqueCtx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
    guard let opaqueImage = opaqueCtx.makeImage(),
          let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "GenerateIOSAssets", code: 2)
    }
    CGImageDestinationAddImage(dest, opaqueImage, [kCGImagePropertyHasAlpha: false] as CFDictionary)
    guard CGImageDestinationFinalize(dest) else {
        throw NSError(domain: "GenerateIOSAssets", code: 3)
    }
}

let samplePairingURI = "curio-pair://v1?sid=8f4d2c10&hid=3a19f8e2&fp=q9LmX4vR8pT2kW7nZ1cB5yH3&sec=m7N2bV9cX4zL8kJ1&name=Studio%20MacBook%20Pro&exp=1893456000&h=192.168.1.24&p=51820"

let sampleSafetyNumber = """
48291 03948 77120 65403
91824 55019 33847 12094
60482 71930 84512 29384
"""

// MARK: - Calibrated Official Apple Bezels (Locked Proportions, Zero Stretching)

struct OfficialBezelAsset {
    let bezelImage: NSImage
    let maskImage: NSImage
    let canvasW: CGFloat
    let canvasH: CGFloat
    let screenX: CGFloat
    let screenY: CGFloat
    let screenW: CGFloat
    let screenH: CGFloat
}

struct OfficialAppleBezelCatalog {
    let mbaMidnight: OfficialBezelAsset
    let mbaCitrus: OfficialBezelAsset
    let mbp14Silver: OfficialBezelAsset
    let mbp14SpaceBlack: OfficialBezelAsset
    let mbp16Silver: OfficialBezelAsset
    let mbp16SpaceBlack: OfficialBezelAsset
    let ipad13Landscape: OfficialBezelAsset
    let ipad13Portrait: OfficialBezelAsset
    let ipad11SpaceBlackPortrait: OfficialBezelAsset
    let iphoneProRosePortrait: OfficialBezelAsset
    let iphoneProBlueLandscape: OfficialBezelAsset
    let iphoneProMaxTitaniumLandscape: OfficialBezelAsset
    let iphoneProMaxSilverPortrait: OfficialBezelAsset

    init(bezelsDir: URL) throws {
        func load(_ name: String, w: CGFloat, h: CGFloat, sx: CGFloat, sy: CGFloat, sw: CGFloat, sh: CGFloat) throws -> OfficialBezelAsset {
            let bezelURL = bezelsDir.appendingPathComponent(name)
            let maskName = name.replacingOccurrences(of: ".png", with: "-mask.png")
            let maskURL = bezelsDir.appendingPathComponent(maskName)
            guard let bezelImg = NSImage(contentsOf: bezelURL), bezelImg.isValid,
                  let maskImg = NSImage(contentsOf: maskURL), maskImg.isValid else {
                throw NSError(domain: "OfficialAppleBezelCatalog", code: 404, userInfo: [NSLocalizedDescriptionKey: "Missing bezel \(name)"])
            }
            return OfficialBezelAsset(
                bezelImage: bezelImg,
                maskImage: maskImg,
                canvasW: w,
                canvasH: h,
                screenX: sx,
                screenY: sy,
                screenW: sw,
                screenH: sh
            )
        }

        self.mbaMidnight = try load("macbook-air-midnight.png", w: 1024, h: 667, sx: 129, sy: 94, sw: 766, sh: 480)
        self.mbaCitrus = try load("macbook-air-citrus.png", w: 1024, h: 667, sx: 129, sy: 94, sw: 766, sh: 480)
        self.mbp14Silver = try load("macbook-pro-14-silver.png", w: 1024, h: 673, sx: 111, sy: 73, sw: 802, sh: 528)
        self.mbp14SpaceBlack = try load("macbook-pro-14-space-black.png", w: 1024, h: 673, sx: 111, sy: 73, sw: 802, sh: 528)
        self.mbp16Silver = try load("macbook-pro-16-silver.png", w: 1024, h: 682, sx: 94, sy: 69, sw: 836, sh: 545)
        self.mbp16SpaceBlack = try load("macbook-pro-16-space-black.png", w: 1024, h: 682, sx: 94, sy: 69, sw: 836, sh: 545)
        self.ipad13Landscape = try load("ipad-pro-13-silver-landscape.png", w: 1024, h: 785, sx: 42, sy: 40, sw: 940, sh: 705)
        self.ipad13Portrait = try load("ipad-pro-13-silver-portrait.png", w: 785, h: 1024, sx: 40, sy: 42, sw: 705, sh: 940)
        self.ipad11SpaceBlackPortrait = try load("ipad-pro-11-space-black-portrait.png", w: 729, h: 1024, sx: 41, sy: 42, sw: 647, sh: 940)
        self.iphoneProRosePortrait = try load("iphone-pro-rose-portrait.png", w: 500, h: 1024, sx: 27, sy: 25, sw: 447, sh: 974)
        self.iphoneProBlueLandscape = try load("iphone-pro-blue-landscape.png", w: 1024, h: 500, sx: 25, sy: 27, sw: 974, sh: 447)
        self.iphoneProMaxTitaniumLandscape = try load("iphone-pro-max-titanium-landscape.png", w: 1024, h: 501, sx: 22, sy: 26, sw: 980, sh: 451)
        self.iphoneProMaxSilverPortrait = try load("iphone-pro-max-silver-portrait.png", w: 501, h: 1024, sx: 25, sy: 22, sw: 452, sh: 980)
    }
}

/// Strictly locked-aspect official Apple bezel component (`bezelHeight` is always `bezelWidth * canvasH / canvasW`).
struct OfficialAppleBezel<Screen: View>: View {
    let asset: OfficialBezelAsset
    let bezelWidth: CGFloat
    var shadowOpacity: Double = 0.20
    var shadowRadius: CGFloat = 28
    var shadowY: CGFloat = 15
    @ViewBuilder var screen: () -> Screen

    var body: some View {
        let scale = bezelWidth / asset.canvasW
        let bezelHeight = asset.canvasH * scale
        let bleed: CGFloat = 2.0 * scale
        let sx = asset.screenX * scale - bleed
        let sy = asset.screenY * scale - bleed
        let sw = asset.screenW * scale + bleed * 2.0
        let sh = asset.screenH * scale + bleed * 2.0

        ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                Color.clear
                    .frame(width: bezelWidth, height: bezelHeight)

                screen()
                    .frame(width: sw, height: sh)
                    .clipped()
                    .offset(x: sx, y: sy)
            }
            .frame(width: bezelWidth, height: bezelHeight, alignment: .topLeading)
            .mask(
                Image(nsImage: asset.maskImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: bezelWidth, height: bezelHeight)
            )

            Image(nsImage: asset.bezelImage)
                .resizable()
                .interpolation(.high)
                .frame(width: bezelWidth, height: bezelHeight)
        }
        .frame(width: bezelWidth, height: bezelHeight)
        .shadow(color: Color(hex: "#0F172A").opacity(shadowOpacity), radius: shadowRadius, y: shadowY)
        .shadow(color: Color(hex: "#0F172A").opacity(shadowOpacity * 0.30), radius: 5, y: 2)
    }
}

struct ScaledNativeScreen<Content: View>: View {
    let nativeWidth: CGFloat
    let nativeHeight: CGFloat
    @ViewBuilder var content: () -> Content

    var body: some View {
        GeometryReader { geo in
            let scaleX = geo.size.width / nativeWidth
            let scaleY = geo.size.height / nativeHeight
            let uniformScale = max(scaleX, scaleY)
            let scaledW = nativeWidth * uniformScale
            let scaledH = nativeHeight * uniformScale
            content()
                .frame(width: nativeWidth, height: nativeHeight)
                .scaleEffect(uniformScale, anchor: .topLeading)
                .frame(width: scaledW, height: scaledH, alignment: .topLeading)
                .offset(x: (geo.size.width - scaledW) * 0.5, y: (geo.size.height - scaledH) * 0.5)
        }
    }
}

struct MacDesktopStage<WindowContent: View>: View {
    let accentColors: [Color]
    var hasNotch: Bool = true
    @ViewBuilder var windowContent: () -> WindowContent

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let menuH = max(16, h * (hasNotch ? 0.044 : 0.038))
            let padX = w * 0.026
            let padTop = menuH + h * 0.018
            let padBot = h * 0.024

            ZStack(alignment: .topLeading) {
                LinearGradient(colors: accentColors, startPoint: .topLeading, endPoint: .bottomTrailing)

                RadialGradient(
                    colors: [Color.white.opacity(0.45), .clear],
                    center: UnitPoint(x: 0.25, y: 0.18),
                    startRadius: 4,
                    endRadius: w * 0.56
                )

                HStack(spacing: max(6, w * 0.013)) {
                    Image(systemName: "apple.logo")
                        .font(.system(size: max(7.5, menuH * 0.45), weight: .semibold))
                    Text("Curio")
                        .font(.system(size: max(7.5, menuH * 0.45), weight: .bold))
                    Text("File")
                    Text("Edit")
                    Text("View")
                    Spacer()
                    Image(systemName: "wifi")
                    Text("Mon 9:41 AM")
                }
                .font(.system(size: max(7.5, menuH * 0.44), weight: .medium))
                .foregroundStyle(Color.white.opacity(0.95))
                .padding(.horizontal, max(10, w * 0.02))
                .frame(width: w, height: menuH)
                .background(Color.black.opacity(0.18))

                ZStack {
                    windowContent()
                        .clipShape(RoundedRectangle(cornerRadius: max(7, w * 0.011), style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: max(7, w * 0.011), style: .continuous)
                                .strokeBorder(Color.white.opacity(0.45), lineWidth: 0.7)
                        )
                        .shadow(color: Color.black.opacity(0.32), radius: max(10, w * 0.02), y: max(5, h * 0.014))
                }
                .frame(width: w - padX * 2, height: h - padTop - padBot)
                .offset(x: padX, y: padTop)
            }
            .frame(width: w, height: h)
        }
    }
}

struct SeedAssets {
    let appIcon: NSImage
    let bezels: OfficialAppleBezelCatalog
    let chair: NSImage
    let walnut: NSImage
    let travertine: NSImage
    let sofa: NSImage
    let credenza: NSImage
    let lamp: NSImage

    let eqx: NSImage
    let qb: NSImage
    let appleOne: NSImage
    let msNow: NSImage
    let hubspot: NSImage

    let bookRams: NSImage
    let bookEveryday: NSImage
    let bookGrid: NSImage
    let macHero: NSImage
    let macSubs: NSImage
}

// MARK: - Paste-Inspired Editorial Cards, Badges & Headers

struct PasteColorBandCard<Content: View>: View {
    let bandHex: String
    let bandTitle: String
    var bandRight: String = ""
    let width: CGFloat
    var cornerRadius: CGFloat = 18
    var compact: Bool = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(bandTitle)
                    .font(.system(size: compact ? 9.5 : 11.5, weight: .bold))
                    .tracking(0.55)
                    .foregroundStyle(.white)
                Spacer(minLength: 4)
                if !bandRight.isEmpty {
                    Text(bandRight)
                        .font(.system(size: compact ? 9 : 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.90))
                }
            }
            .padding(.horizontal, compact ? 11 : 15)
            .padding(.vertical, compact ? 7 : 9)
            .background(
                LinearGradient(
                    colors: [Color(hex: bandHex), Color(hex: bandHex).opacity(0.86)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )

            content()
                .padding(compact ? 11 : 15)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.97))
        }
        .frame(width: width)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.black.opacity(0.06), lineWidth: 0.9)
        )
        .shadow(color: Color(hex: bandHex).opacity(0.14), radius: 16, y: 8)
        .shadow(color: Color(hex: "#0F172A").opacity(0.13), radius: 22, y: 11)
    }
}

struct PasteTrustBadge: View {
    let icon: String
    let title: String
    let subtitle: String
    var compact: Bool = false

    var body: some View {
        HStack(spacing: compact ? 9 : 12) {
            ZStack {
                Circle()
                    .fill(Color(hex: "#0F172A").opacity(0.06))
                    .frame(width: compact ? 28 : 38, height: compact ? 28 : 38)
                Image(systemName: icon)
                    .font(.system(size: compact ? 11.5 : 15.5, weight: .semibold))
                    .foregroundStyle(Color(hex: "#334155"))
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: compact ? 11.5 : 15.5, weight: .bold))
                    .foregroundStyle(Color(hex: "#1E293B"))
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: compact ? 9.5 : 13, weight: .medium))
                    .foregroundStyle(Color(hex: "#64748B"))
                    .lineLimit(1)
            }
        }
    }
}

struct MobileStudioCanvas<Content: View>: View {
    let accentHex: String
    let secondaryHex: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(hex: "#F7F8FC"),
                    Color(hex: "#EFF3FA"),
                    Color(hex: "#E8EEF8")
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [Color(hex: accentHex).opacity(0.10), .clear],
                center: .topLeading,
                startRadius: 10,
                endRadius: 560
            )

            RadialGradient(
                colors: [Color(hex: secondaryHex).opacity(0.09), .clear],
                center: .bottomTrailing,
                startRadius: 10,
                endRadius: 580
            )

            content()
        }
        .clipped()
    }
}

struct IPhoneSlideHeader: View {
    let eyebrow: String
    let eyebrowHex: String
    let headline: String

    var body: some View {
        VStack(spacing: 6) {
            Text(eyebrow)
                .font(.system(size: 12, weight: .bold))
                .tracking(1.6)
                .foregroundStyle(Color(hex: eyebrowHex))

            Text(headline)
                .font(.system(size: 27, weight: .bold))
                .tracking(-0.9)
                .lineSpacing(1.5)
                .foregroundStyle(Color(hex: "#0F141C"))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
    }
}

struct IPadSlideHeader: View {
    let eyebrow: String
    let eyebrowHex: String
    let headline: String

    var body: some View {
        VStack(spacing: 9) {
            Text(eyebrow)
                .font(.system(size: 16, weight: .bold))
                .tracking(1.8)
                .foregroundStyle(Color(hex: eyebrowHex))

            Text(headline)
                .font(.system(size: 46, weight: .bold))
                .tracking(-1.5)
                .lineSpacing(2)
                .foregroundStyle(Color(hex: "#0F141C"))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 28)
    }
}

// MARK: - Native 430 x 932 pt iPhone Screen Views (Zero Duplicate Dynamic Island!)

/// Leaves center clear for the official Apple bezel's real Dynamic Island!
struct IOSNativeStatusBar: View {
    var isIPad: Bool = false
    var body: some View {
        HStack {
            Text(isIPad ? "9:41 AM" : "9:41")
                .font(.system(size: isIPad ? 13 : 15.5, weight: .semibold))
            Spacer()
            HStack(spacing: 5) {
                if !isIPad {
                    Image(systemName: "cellularbars")
                        .font(.system(size: 12.5, weight: .semibold))
                }
                Image(systemName: "wifi")
                    .font(.system(size: 12.5, weight: .semibold))
                Image(systemName: "battery.100percent")
                    .font(.system(size: 13.5, weight: .medium))
            }
        }
        .foregroundStyle(Color(hex: "#0F172A"))
        .padding(.horizontal, isIPad ? 24 : 30)
        .padding(.top, isIPad ? 0 : 12)
        .frame(height: isIPad ? 36 : 54)
    }
}

struct IOSLiquidTabPill: View {
    let selectedIndex: Int
    var body: some View {
        HStack(spacing: 30) {
            tabIcon("square.stack.3d.up.fill", idx: 0)
            tabIcon("pin.fill", idx: 1)
            tabIcon("qrcode.viewfinder", idx: 2)
            tabIcon("gearshape.fill", idx: 3)
        }
        .font(.system(size: 17, weight: .semibold))
        .padding(.horizontal, 30)
        .padding(.vertical, 12)
        .background(Color.white.opacity(0.94), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white, lineWidth: 1))
        .shadow(color: Color(hex: "#0F172A").opacity(0.09), radius: 12, y: 4)
    }

    @ViewBuilder
    private func tabIcon(_ name: String, idx: Int) -> some View {
        Image(systemName: name)
            .foregroundStyle(Color(hex: selectedIndex == idx ? "#007AFF" : "#94A3B8"))
    }
}

struct IOSGroupedCard<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.black.opacity(0.05), lineWidth: 0.8)
        )
    }
}

struct IOSTogglePill: View {
    let isOn: Bool
    var body: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule()
                .fill(isOn ? Color(hex: "#34C759") : Color(hex: "#E2E8F0"))
                .frame(width: 48, height: 28)
            Circle()
                .fill(Color.white)
                .frame(width: 24, height: 24)
                .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                .padding(2)
        }
    }
}

struct ScannerCornerGuidesShape: Shape {
    var cornerRadius: CGFloat = 20
    var armLength: CGFloat = 28

    func path(in rect: CGRect) -> Path {
        let r = min(cornerRadius, min(rect.width, rect.height) * 0.25)
        let arm = min(armLength, min(rect.width, rect.height) * 0.35)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY + arm))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        p.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX + arm, y: rect.minY))

        p.move(to: CGPoint(x: rect.maxX - arm, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r), control: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + arm))

        p.move(to: CGPoint(x: rect.maxX, y: rect.maxY - arm))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - arm, y: rect.maxY))

        p.move(to: CGPoint(x: rect.minX + arm, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r), control: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - arm))
        return p
    }
}

struct IPhone01ShowroomInventoryView: View {
    let assets: SeedAssets

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 12) {
                IOSNativeStatusBar()

                HStack {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 15, weight: .semibold))
                        Text("Curio")
                            .font(.system(size: 16.5))
                    }
                    .foregroundStyle(Color(hex: "#0D9488"))
                    Spacer()
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color(hex: "#0D9488"))
                        .frame(width: 34, height: 34)
                        .background(Color.white, in: Circle())
                }
                .padding(.horizontal, 20)

                Text("Showroom Inventory")
                    .font(.system(size: 28, weight: .bold))
                    .tracking(-0.6)
                    .foregroundStyle(Color(hex: "#0F172A"))
                    .padding(.horizontal, 20)

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14.5))
                    Text("Search SKUs or furniture")
                        .font(.system(size: 15))
                    Spacer()
                }
                .foregroundStyle(Color(hex: "#64748B"))
                .padding(.horizontal, 14)
                .frame(height: 40)
                .background(Color(hex: "#E6EAF2").opacity(0.85), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.horizontal, 20)

                IOSGroupedCard {
                    HStack {
                        Text("Inventory Value")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color(hex: "#475569"))
                        Spacer()
                        Text("$88,580.00")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(Color(hex: "#0D9488"))
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 48)
                }
                .padding(.horizontal, 20)

                VStack(spacing: 10) {
                    furnitureRow(assets.chair, "Oslo Bouclé Chair", "SKU FRN-2041 · 14 in stock", "$1,280")
                    furnitureRow(assets.walnut, "Soren Walnut Table", "SKU FRN-1088 · 6 in stock", "$2,850")
                    furnitureRow(assets.travertine, "Verona Travertine", "SKU FRN-3102 · 8 in stock", "$1,640")
                    furnitureRow(assets.sofa, "Kanso Linen Sofa", "SKU FRN-4015 · 4 in stock", "$3,950")
                    furnitureRow(assets.credenza, "Arden Ash Credenza", "SKU FRN-2190 · 5 in stock", "$2,480")
                }
                .padding(.horizontal, 20)

                Spacer()
            }

            IOSLiquidTabPill(selectedIndex: 0)
                .padding(.bottom, 26)
        }
        .frame(width: 430, height: 932)
        .background(Color(hex: "#F3F5FA"))
    }

    @ViewBuilder
    private func furnitureRow(_ img: NSImage, _ title: String, _ sku: String, _ price: String) -> some View {
        HStack(spacing: 13) {
            Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 15.5, weight: .bold))
                    .foregroundStyle(Color(hex: "#0F172A"))
                    .lineLimit(1)
                Text(sku)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color(hex: "#64748B"))
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(price)
                .font(.system(size: 15.5, weight: .bold))
                .foregroundStyle(Color(hex: "#0F172A"))
                .fixedSize()
        }
        .padding(12)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.black.opacity(0.05), lineWidth: 0.8))
    }
}

struct IPhone02QRSyncView: View {
    private let qrImg = makeQRCodeNSImage(payload: samplePairingURI)

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 14) {
                IOSNativeStatusBar()

                HStack {
                    Text("Sync")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(Color(hex: "#0F172A"))
                    Spacer()
                    Text("Sync Now")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Color(hex: "#007AFF"), in: Capsule())
                }
                .padding(.horizontal, 20)

                IOSGroupedCard {
                    VStack(spacing: 10) {
                        Image(nsImage: qrImg)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 164, height: 164)
                            .padding(10)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Color.black.opacity(0.08), lineWidth: 1))

                        Text("Scan in Curio on Mac or iPad")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Color(hex: "#0F172A"))
                        Text("Zero cloud accounts · Post-quantum keys")
                            .font(.system(size: 13))
                            .foregroundStyle(Color(hex: "#64748B"))
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 20)

                IOSGroupedCard {
                    peerRow("laptopcomputer", "Studio MacBook Pro", "Synced just now", active: true)
                    Divider().padding(.leading, 50)
                    peerRow("ipad", "Showroom iPad Pro", "Synced 2 min ago", active: false)
                }
                .padding(.horizontal, 20)

                IOSGroupedCard {
                    VStack(spacing: 6) {
                        Text("60-Digit Safety Number")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color(hex: "#64748B"))
                        Text(sampleSafetyNumber)
                            .font(.system(size: 14.5, weight: .semibold, design: .monospaced))
                            .lineSpacing(4)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(Color(hex: "#0F172A"))
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 20)

                Spacer()
            }

            IOSLiquidTabPill(selectedIndex: 2)
                .padding(.bottom, 26)
        }
        .frame(width: 430, height: 932)
        .background(Color(hex: "#F3F5FA"))
    }

    @ViewBuilder
    private func peerRow(_ icon: String, _ name: String, _ sub: String, active: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color(hex: active ? "#007AFF" : "#64748B"))
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.system(size: 15.5, weight: active ? .semibold : .medium))
                    .foregroundStyle(Color(hex: "#0F172A"))
                Text(sub)
                    .font(.system(size: 13))
                    .foregroundStyle(Color(hex: "#64748B"))
            }
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 16))
                .foregroundStyle(Color(hex: active ? "#34C759" : "#CBD5E1"))
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
    }
}

struct IPhone03BarcodeScannerView: View {
    let bookCover: NSImage
    private let barcodeImg = makeCode128BarcodeNSImage(payload: "9780465050659")

    var body: some View {
        VStack(spacing: 12) {
            IOSNativeStatusBar()

            HStack {
                Text("Cancel")
                    .font(.system(size: 16))
                    .foregroundStyle(Color(hex: "#007AFF"))
                Spacer()
                Text("Scan Barcode")
                    .font(.system(size: 17.5, weight: .bold))
                    .foregroundStyle(Color(hex: "#0F172A"))
                Spacer()
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 16))
                    .foregroundStyle(Color(hex: "#007AFF"))
            }
            .padding(.horizontal, 20)
            .frame(height: 32)

            ZStack(alignment: .bottom) {
                LinearGradient(
                    colors: [Color(hex: "#182232"), Color(hex: "#0E1522")],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(spacing: 22) {
                    HStack(spacing: 7) {
                        Circle().fill(Color(hex: "#34C759")).frame(width: 8, height: 8)
                        Text("ISBN-13 Detected")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.92))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.14), in: Capsule())
                    .padding(.top, 28)

                    ZStack {
                        VStack(spacing: 10) {
                            Image(nsImage: barcodeImg)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 228, height: 76)
                            Text("9 780465 050659")
                                .font(.system(size: 13.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(Color(hex: "#334155"))
                        }
                        .padding(.horizontal, 26)
                        .padding(.vertical, 20)
                        .background(Color(hex: "#FAF8F5"), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                        ScannerCornerGuidesShape(cornerRadius: 20, armLength: 30)
                            .stroke(Color(hex: "#34C759"), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
                            .frame(width: 308, height: 172)
                    }

                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 46, weight: .semibold))
                        .foregroundStyle(.white, Color(hex: "#34C759"))

                    Spacer()
                }

                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        Image(nsImage: bookCover)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFill()
                            .frame(width: 60, height: 60)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Design of Everyday Things")
                                .font(.system(size: 15.5, weight: .bold))
                                .foregroundStyle(Color(hex: "#0F172A"))
                                .lineLimit(1)
                            Text("Don Norman · 2013")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Color(hex: "#64748B"))
                            Text("Design Library")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(Color(hex: "#D97706"))
                        }
                        Spacer(minLength: 0)
                    }

                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                        Text("Auto-Fill Document")
                    }
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Color(hex: "#007AFF"), in: Capsule())
                }
                .padding(16)
                .background(Color.white.opacity(0.96), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .padding(14)
            }
            .frame(maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .padding(.horizontal, 16)
            .padding(.bottom, 22)
        }
        .frame(width: 430, height: 932)
        .background(Color(hex: "#F3F5FA"))
    }
}

struct IPhone04PrivacyVaultView: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 12) {
                IOSNativeStatusBar()

                HStack {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 15, weight: .semibold))
                        Text("Settings")
                            .font(.system(size: 16.5))
                    }
                    .foregroundStyle(Color(hex: "#007AFF"))
                    Spacer()
                    Text("Privacy & Security")
                        .font(.system(size: 17.5, weight: .bold))
                        .foregroundStyle(Color(hex: "#0F172A"))
                    Spacer()
                    Color.clear.frame(width: 64, height: 1)
                }
                .padding(.horizontal, 20)
                .frame(height: 32)

                sectionTitle("Network Lockdown")
                IOSGroupedCard {
                    HStack {
                        Text("Offline Mode")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color(hex: "#0F172A"))
                        Spacer()
                        IOSTogglePill(isOn: true)
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 52)
                    Divider().padding(.leading, 16)
                    plainRow("Outbound Activity", "0 Packets")
                }
                .padding(.horizontal, 20)

                sectionTitle("Encryption & Keys")
                IOSGroupedCard {
                    plainRow("Vault Encryption", "AES-256-GCM")
                    Divider().padding(.leading, 16)
                    plainRow("Decryption Key", "28-Char Key")
                    Divider().padding(.leading, 16)
                    plainRow("Auto-Lock", "After 5 Min")
                }
                .padding(.horizontal, 20)

                sectionTitle("Face ID Protected Collections")
                IOSGroupedCard {
                    toggleRow("Private Vault", isOn: true)
                    Divider().padding(.leading, 16)
                    toggleRow("Subscriptions", isOn: true)
                    Divider().padding(.leading, 16)
                    toggleRow("Home Archive", isOn: true)
                }
                .padding(.horizontal, 20)

                Spacer()
            }

            IOSLiquidTabPill(selectedIndex: 3)
                .padding(.bottom, 26)
        }
        .frame(width: 430, height: 932)
        .background(Color(hex: "#F3F5FA"))
    }

    @ViewBuilder
    private func sectionTitle(_ t: String) -> some View {
        Text(t)
            .font(.system(size: 13.5, weight: .semibold))
            .foregroundStyle(Color(hex: "#64748B"))
            .padding(.horizontal, 24)
            .padding(.top, 4)
    }

    @ViewBuilder
    private func plainRow(_ title: String, _ val: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color(hex: "#0F172A"))
            Spacer()
            Text(val)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color(hex: "#64748B"))
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color(hex: "#CBD5E1"))
        }
        .padding(.horizontal, 16)
        .frame(height: 50)
    }

    @ViewBuilder
    private func toggleRow(_ title: String, isOn: Bool) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color(hex: "#0F172A"))
            Spacer()
            IOSTogglePill(isOn: isOn)
        }
        .padding(.horizontal, 16)
        .frame(height: 50)
    }
}

struct IPhone05SubscriptionsFormulasView: View {
    let assets: SeedAssets

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 12) {
                IOSNativeStatusBar()

                HStack {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 15, weight: .semibold))
                        Text("Curio")
                            .font(.system(size: 16.5))
                    }
                    .foregroundStyle(Color(hex: "#007AFF"))
                    Spacer()
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color(hex: "#007AFF"))
                        .frame(width: 34, height: 34)
                        .background(Color.white, in: Circle())
                }
                .padding(.horizontal, 20)

                Text("Subscriptions")
                    .font(.system(size: 28, weight: .bold))
                    .tracking(-0.6)
                    .foregroundStyle(Color(hex: "#0F172A"))
                    .padding(.horizontal, 20)

                IOSGroupedCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Monthly Spend")
                                    .font(.system(size: 13.5, weight: .medium))
                                    .foregroundStyle(Color(hex: "#64748B"))
                                Text("$501.94")
                                    .font(.system(size: 24, weight: .bold))
                                    .foregroundStyle(Color(hex: "#0F172A"))
                            }
                            Spacer()
                            Text("Annual · $6,023")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(Color(hex: "#15803D"))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color(hex: "#DCFCE7"), in: Capsule())
                        }
                        HStack(spacing: 6) {
                            Image(systemName: "function")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(Color(hex: "#007AFF"))
                            Text("IF(Cycle == \"Monthly\", Amount, Amount / 12)")
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Color(hex: "#334155"))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(hex: "#F1F5F9"), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .padding(16)
                }
                .padding(.horizontal, 20)

                VStack(spacing: 10) {
                    subCard(assets.eqx, "Equinox", "All-Access Club", "$310.00", "/mo")
                    subCard(assets.qb, "QuickBooks Online", "Plus Accounting", "$99.00", "/mo")
                    subCard(assets.hubspot, "HubSpot", "Starter CRM Suite", "$45.00", "/mo")
                    subCard(assets.appleOne, "Apple One", "Premier Family", "$37.95", "/mo")
                    subCard(assets.msNow, "MS NOW", "Annual ($119.88/yr)", "$9.99", "/mo")
                }
                .padding(.horizontal, 20)

                Spacer()
            }

            IOSLiquidTabPill(selectedIndex: 0)
                .padding(.bottom, 26)
        }
        .frame(width: 430, height: 932)
        .background(Color(hex: "#F3F5FA"))
    }

    @ViewBuilder
    private func subCard(_ logo: NSImage, _ name: String, _ sub: String, _ val: String, _ unit: String) -> some View {
        HStack(spacing: 12) {
            Image(nsImage: logo)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color(hex: "#0F172A"))
                    .lineLimit(1)
                Text(sub)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color(hex: "#64748B"))
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(val)
                    .font(.system(size: 15.5, weight: .bold))
                    .foregroundStyle(Color(hex: "#0F172A"))
                Text(unit)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color(hex: "#64748B"))
            }
            .fixedSize()
        }
        .padding(12)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct IPhone06GalleryChartsView: View {
    let assets: SeedAssets

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            IOSNativeStatusBar()

            HStack {
                Text("Showroom Inventory")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Color(hex: "#0F172A"))
                Spacer()
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 20))
                    .foregroundStyle(Color(hex: "#0D9488"))
            }
            .padding(.horizontal, 20)

            // Spacer reserved where the floating Paste-style foreground chart card pops out!
            Color.clear.frame(height: 272)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                miniGalleryCard(assets.chair, "Oslo Bouclé Chair", "$17,920 Stock")
                miniGalleryCard(assets.walnut, "Soren Walnut Table", "$17,100 Stock")
                miniGalleryCard(assets.travertine, "Verona Travertine", "$13,120 Stock")
                miniGalleryCard(assets.sofa, "Kanso Linen Sofa", "$15,800 Stock")
            }
            .padding(.horizontal, 20)

            Spacer()
        }
        .frame(width: 430, height: 932)
        .background(Color(hex: "#F3F5FA"))
    }

    @ViewBuilder
    private func miniGalleryCard(_ img: NSImage, _ title: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(height: 112)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            Text(title)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color(hex: "#0F172A"))
                .lineLimit(1)
            Text(sub)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Color(hex: "#0D9488"))
                .lineLimit(1)
        }
        .padding(10)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
    }
}

// MARK: - Chart Helper View

struct CleanStockBarChart: View {
    let compact: Bool

    private struct Item: Identifiable {
        let id = UUID()
        let label: String
        let val: Double
        let text: String
        let hex: String
        let active: Bool
    }

    private let data: [Item] = [
        .init(label: "Lamp", val: 12240, text: "$12.2k", hex: "#CA8A04", active: false),
        .init(label: "Credenza", val: 12400, text: "$12.4k", hex: "#4F46E5", active: false),
        .init(label: "Oslo Chair", val: 17920, text: "$17.9k", hex: "#0D9488", active: true),
        .init(label: "Walnut", val: 17100, text: "$17.1k", hex: "#D97706", active: false),
        .init(label: "Sofa", val: 15800, text: "$15.8k", hex: "#0284C7", active: false)
    ]

    var body: some View {
        Chart {
            ForEach(data) { item in
                BarMark(
                    x: .value("SKU", item.label),
                    y: .value("Value", item.val),
                    width: .fixed(compact ? 30 : 54)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: item.active
                            ? [Color(hex: "#0D9488"), Color(hex: "#0284C7")]
                            : [Color(hex: item.hex).opacity(0.82), Color(hex: item.hex).opacity(0.46)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .cornerRadius(compact ? 7 : 11)
                .annotation(position: .top, spacing: 4) {
                    Text(item.text)
                        .font(.system(size: compact ? 9.5 : 13, weight: item.active ? .bold : .semibold))
                        .foregroundStyle(Color(hex: item.active ? "#0F766E" : "#334155"))
                }
            }
            RuleMark(y: .value("Avg", 15092))
                .foregroundStyle(Color(hex: "#0F172A").opacity(0.18))
                .lineStyle(StrokeStyle(lineWidth: 1.0, dash: [4, 4]))
        }
        .chartYScale(domain: 0...22000)
        .chartYAxis(.hidden)
    }
}

// MARK: - Dedicated Authentic iPad Pro Native Workspace Views (Landscape 1080x810 & Portrait 840x1120)

enum IPadScreenVariant {
    case showroomHero
    case qrSync
    case designLibrary
    case privacyFaceID
    case subscriptionsFormulas
    case galleryCharts
}

struct IPadNativeWorkspaceView: View {
    let variant: IPadScreenVariant
    let assets: SeedAssets
    let isLandscape: Bool
    var portraitHeight: CGFloat = 1120
    private let qrImg = makeQRCodeNSImage(payload: samplePairingURI)

    private var canvasW: CGFloat { isLandscape ? 1080 : 840 }
    private var canvasH: CGFloat { isLandscape ? 810 : portraitHeight }

    private var activeColName: String {
        switch variant {
        case .subscriptionsFormulas: return "Subscriptions"
        case .designLibrary: return "Design Library"
        case .privacyFaceID: return "Private Vault"
        default: return "Showroom Inventory"
        }
    }

    var body: some View {
        let sideW: CGFloat = isLandscape ? 236 : 220
        let contentW = canvasW - sideW - 1

        VStack(spacing: 0) {
            IOSNativeStatusBar(isIPad: true)
                .background(Color.white)

            HStack(spacing: 0) {
                sidebar
                    .frame(width: sideW)

                Rectangle().fill(Color(hex: "#E2E8F0")).frame(width: 1)

                switch variant {
                case .qrSync:
                    syncPane.frame(width: contentW)
                case .privacyFaceID:
                    privacyPane.frame(width: contentW)
                case .galleryCharts:
                    chartsPane.frame(width: contentW)
                default:
                    let listW = contentW * 0.52
                    let detailW = contentW - listW - 1
                    middleList.frame(width: listW)
                    Rectangle().fill(Color(hex: "#E2E8F0")).frame(width: 1)
                    detailPane.frame(width: detailW)
                }
            }
            .frame(width: canvasW, height: canvasH - 36)
        }
        .frame(width: canvasW, height: canvasH)
        .background(Color(hex: "#F4F6FA"))
    }

    private var sidebar: some View {
        let cols: [(String, String, String)] = [
            ("Showroom Inventory", "#0D9488", "6"),
            ("Makers & Suppliers", "#4F46E5", "3"),
            ("Subscriptions", "#007AFF", "5"),
            ("Design Library", "#D97706", "3"),
            ("Home Archive", "#16A34A", "2"),
            ("Private Vault", "#64748B", "lock")
        ]

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "sidebar.left").foregroundStyle(Color(hex: "#007AFF"))
                Image(systemName: "gearshape").foregroundStyle(Color(hex: variant == .privacyFaceID ? "#007AFF" : "#64748B")).padding(.leading, 8)
                Spacer()
                Image(systemName: "qrcode.viewfinder").foregroundStyle(Color(hex: variant == .qrSync ? "#007AFF" : "#64748B")).padding(.trailing, 6)
                Image(systemName: "plus").foregroundStyle(Color(hex: "#007AFF"))
            }
            .font(.system(size: 15, weight: .semibold))
            .padding(.horizontal, 16)
            .padding(.top, 14)

            Text("Curio")
                .font(.system(size: 25, weight: .bold))
                .foregroundStyle(Color(hex: "#0F172A"))
                .padding(.horizontal, 16)

            VStack(alignment: .leading, spacing: 4) {
                Text("Pinned")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(hex: "#64748B"))
                    .padding(.horizontal, 16)

                ForEach([
                    ("Oslo Bouclé Chair", "#0D9488"),
                    ("Equinox", "#007AFF"),
                    ("Dieter Rams", "#D97706")
                ], id: \.0) { pin in
                    HStack(spacing: 8) {
                        Circle().fill(Color(hex: pin.1)).frame(width: 7, height: 7)
                        Text(pin.0)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(Color(hex: "#1E293B"))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 30)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Collections")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(hex: "#64748B"))
                    .padding(.horizontal, 16)

                ForEach(cols, id: \.0) { c in
                    let sel = c.0 == activeColName && variant != .qrSync
                    HStack(spacing: 8) {
                        Circle()
                            .fill(sel ? .white : Color(hex: c.1))
                            .frame(width: 8, height: 8)
                        Text(c.0)
                            .font(.system(size: 13.5, weight: sel ? .semibold : .medium))
                            .foregroundStyle(sel ? .white : Color(hex: "#0F172A"))
                            .lineLimit(1)
                        Spacer(minLength: 2)
                        if c.2 == "lock" {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(sel ? .white : Color(hex: "#64748B"))
                        } else {
                            Text(c.2)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(sel ? .white.opacity(0.9) : Color(hex: "#64748B"))
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .background(sel ? Color(hex: c.1) : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .padding(.horizontal, 8)
                }
            }
            Spacer()
        }
        .background(Color.white)
    }

    private var syncPane: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Linked Devices & QR Sync")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Color(hex: "#0F172A"))
                Spacer()
                Text("Post-Quantum Active")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color(hex: "#007AFF"))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Color(hex: "#DBEAFE"), in: Capsule())
            }
            .padding(.horizontal, 24)
            .padding(.top, 22)

            IOSGroupedCard {
                VStack(spacing: 12) {
                    Image(nsImage: qrImg)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 196, height: 196)
                        .padding(12)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.black.opacity(0.08), lineWidth: 1))

                    Text("Scan on Mac or iPhone to Pair Instantly")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Color(hex: "#0F172A"))
                    Text("XWingMLKEM768X25519 Hybrid Keys · Zero Cloud Servers")
                        .font(.system(size: 13.5))
                        .foregroundStyle(Color(hex: "#64748B"))
                }
                .padding(22)
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 24)

            IOSGroupedCard {
                peerItem("laptopcomputer", "Studio MacBook Pro", "Local Wi-Fi P2P · Synced just now")
                Divider().padding(.leading, 52)
                peerItem("iphone", "Jack’s iPhone Pro", "Local Wi-Fi P2P · Synced 1m ago")
            }
            .padding(.horizontal, 24)

            IOSGroupedCard {
                VStack(spacing: 6) {
                    Text("Verified 60-Digit Safety Number")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(hex: "#64748B"))
                    Text(sampleSafetyNumber)
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .lineSpacing(5)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Color(hex: "#0F172A"))
                }
                .padding(20)
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 24)

            Spacer()
        }
    }

    private var privacyPane: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Privacy & Cryptographic Vaults")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(Color(hex: "#0F172A"))
                .padding(.horizontal, 24)
                .padding(.top, 22)

            IOSGroupedCard {
                toggleItem("Offline Lockdown Mode", "Zero outbound network packets on launch", true)
                Divider().padding(.leading, 18)
                toggleItem("Strip Photo GPS & EXIF", "Scrub coordinates and camera serials on import", true)
                Divider().padding(.leading, 18)
                toggleItem("App Switcher Privacy Shield", "Blur sensitive collections when inactive", true)
            }
            .padding(.horizontal, 24)

            IOSGroupedCard {
                kvItem("At-Rest Vault Cipher", "AES-256-GCM + AAD")
                Divider().padding(.leading, 18)
                kvItem("Vault Recovery Key", "CURIO-8K4M-9P2X-••••")
                Divider().padding(.leading, 18)
                kvItem("FTS5 Search Purge", "Purged on Lock")
                Divider().padding(.leading, 18)
                kvItem("SQLite Forensic Hygiene", "PRAGMA secure_delete = ON")
            }
            .padding(.horizontal, 24)

            IOSGroupedCard {
                toggleItem("Face ID · Private Vault", "Biometric Keychain unwrap required", true)
                Divider().padding(.leading, 18)
                toggleItem("Face ID · Subscriptions", "Biometric Keychain unwrap required", true)
                Divider().padding(.leading, 18)
                toggleItem("Keep on This Device Only", "Exclude vault from peer QR sync", true)
            }
            .padding(.horizontal, 24)

            Spacer()
        }
    }

    private var chartsPane: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Showroom Inventory")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Color(hex: "#0F172A"))
                Spacer()
                Text("$88,580.00")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color(hex: "#0D9488"))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Color(hex: "#CCFBF1"), in: Capsule())
            }
            .padding(.horizontal, 22)
            .padding(.top, 20)

            IOSGroupedCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Stock Value by Furniture Piece")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Color(hex: "#0F172A"))
                        Spacer()
                        Text("Avg $14,763")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color(hex: "#64748B"))
                    }
                    CleanStockBarChart(compact: false)
                        .frame(height: 240)
                }
                .padding(18)
            }
            .padding(.horizontal, 22)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                galleryTile(assets.chair, "Oslo Bouclé Chair", "FRN-2041 · $17,920")
                galleryTile(assets.walnut, "Soren Walnut Table", "FRN-1088 · $17,100")
                galleryTile(assets.travertine, "Verona Travertine", "FRN-3102 · $13,120")
                galleryTile(assets.sofa, "Kanso Linen Sofa", "FRN-4015 · $15,800")
            }
            .padding(.horizontal, 22)

            Spacer()
        }
    }

    private var middleList: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(activeColName)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Color(hex: "#0F172A"))
                    Text(variant == .subscriptionsFormulas ? "5 documents" : (variant == .designLibrary ? "3 documents" : "6 documents"))
                        .font(.system(size: 13))
                        .foregroundStyle(Color(hex: "#64748B"))
                }
                Spacer()
                HStack(spacing: 10) {
                    Image(systemName: "barcode.viewfinder")
                    Image(systemName: "plus")
                }
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color(hex: "#007AFF"))
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)

            if variant == .subscriptionsFormulas {
                IOSGroupedCard {
                    HStack {
                        Text("Monthly Spend")
                            .font(.system(size: 14, weight: .semibold))
                        Spacer()
                        Text("$501.94")
                            .font(.system(size: 15.5, weight: .bold))
                            .foregroundStyle(Color(hex: "#15803D"))
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                }
                .padding(.horizontal, 16)

                VStack(spacing: 10) {
                    rowCard(assets.eqx, "Equinox", "All-Access Club", "$310.00 / mo", active: true)
                    rowCard(assets.qb, "QuickBooks Online", "Plus Accounting", "$99.00 / mo", active: false)
                    rowCard(assets.hubspot, "HubSpot", "Starter CRM Suite", "$45.00 / mo", active: false)
                    rowCard(assets.appleOne, "Apple One", "Premier Family", "$37.95 / mo", active: false)
                    rowCard(assets.msNow, "MS NOW", "Annual ($119.88/yr)", "$9.99 / mo", active: false)
                }
                .padding(.horizontal, 16)
            } else if variant == .designLibrary {
                VStack(spacing: 10) {
                    rowCard(assets.bookEveryday, "Design of Everyday Things", "Don Norman", "ISBN 978-0-4650-5065-9", active: true)
                    rowCard(assets.bookRams, "As Little Design as Possible", "Dieter Rams · Phaidon", "ISBN 978-0-7148-4918-8", active: false)
                    rowCard(assets.bookGrid, "Grid Systems in Design", "Josef Müller-Brockmann", "ISBN 978-3-7212-0145-1", active: false)
                }
                .padding(.horizontal, 16)
            } else {
                IOSGroupedCard {
                    HStack {
                        Text("Inventory Value")
                            .font(.system(size: 14, weight: .semibold))
                        Spacer()
                        Text("$88,580.00")
                            .font(.system(size: 15.5, weight: .bold))
                            .foregroundStyle(Color(hex: "#0D9488"))
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                }
                .padding(.horizontal, 16)

                VStack(spacing: 10) {
                    rowCard(assets.chair, "Oslo Bouclé Chair", "FRN-2041 · 14 in stock", "$1,280.00", active: true)
                    rowCard(assets.walnut, "Soren Walnut Table", "FRN-1088 · 6 in stock", "$2,850.00", active: false)
                    rowCard(assets.travertine, "Verona Travertine", "FRN-3102 · 8 in stock", "$1,640.00", active: false)
                    rowCard(assets.sofa, "Kanso Linen Sofa", "FRN-4015 · 4 in stock", "$3,950.00", active: false)
                    rowCard(assets.credenza, "Arden Ash Credenza", "FRN-2190 · 5 in stock", "$2,480.00", active: false)
                }
                .padding(.horizontal, 16)
            }
            Spacer()
        }
    }

    private var detailPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            if variant == .subscriptionsFormulas {
                Text("Equinox")
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(Color(hex: "#0F172A"))
                    .padding(.horizontal, 18)
                    .padding(.top, 16)

                IOSGroupedCard {
                    detailItem("Service", "Equinox", bold: true)
                    Divider().padding(.leading, 16)
                    detailItem("Plan", "All-Access Club")
                    Divider().padding(.leading, 16)
                    detailItem("Billing Cycle", "● Monthly", hex: "#007AFF", bold: true)
                }
                .padding(.horizontal, 18)

                IOSGroupedCard {
                    detailItem("Billed Amount", "$310.00", bold: true)
                    Divider().padding(.leading, 16)
                    detailItem("Monthly Cost", "$310.00", bold: true, note: "IF(Cycle == \"Monthly\", Amount, Amount / 12)")
                    Divider().padding(.leading, 16)
                    detailItem("Annual Spend", "$3,720.00", bold: true, note: "Computed live via AST Engine")
                }
                .padding(.horizontal, 18)
            } else if variant == .designLibrary {
                Text("Design of Everyday Things")
                    .font(.system(size: 18.5, weight: .bold))
                    .foregroundStyle(Color(hex: "#0F172A"))
                    .lineLimit(1)
                    .padding(.horizontal, 18)
                    .padding(.top, 16)

                IOSGroupedCard {
                    Image(nsImage: assets.bookEveryday)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                        .frame(height: 190)
                        .frame(maxWidth: .infinity)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .padding(12)
                }
                .padding(.horizontal, 18)

                IOSGroupedCard {
                    detailItem("Author", "Don Norman", bold: true)
                    Divider().padding(.leading, 14)
                    detailItem("ISBN", "978-0-4650-5065-9", hex: "#D97706", bold: true)
                    Divider().padding(.leading, 14)
                    detailItem("Source", "OpenLibrary Auto-Fill", hex: "#007AFF", bold: true)
                }
                .padding(.horizontal, 18)
            } else {
                Text("Oslo Bouclé Chair")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Color(hex: "#0F172A"))
                    .padding(.horizontal, 18)
                    .padding(.top, 16)

                IOSGroupedCard {
                    Image(nsImage: assets.chair)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                        .frame(height: 186)
                        .frame(maxWidth: .infinity)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .padding(12)
                }
                .padding(.horizontal, 18)

                IOSGroupedCard {
                    detailItem("SKU", "FRN-2041", bold: true)
                    Divider().padding(.leading, 14)
                    detailItem("Category", "● Seating", hex: "#0D9488", bold: true)
                    Divider().padding(.leading, 14)
                    detailItem("Maker", "Nordic Timber →", hex: "#4F46E5", bold: true)
                }
                .padding(.horizontal, 18)

                IOSGroupedCard {
                    detailItem("Stock Value", "$17,920.00", hex: "#0D9488", bold: true, note: "14 units × $1,280.00")
                }
                .padding(.horizontal, 18)
            }
            Spacer()
        }
        .background(Color(hex: "#F8FAFE"))
    }

    @ViewBuilder
    private func peerItem(_ icon: String, _ name: String, _ sub: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color(hex: "#007AFF"))
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.system(size: 15.5, weight: .bold)).foregroundStyle(Color(hex: "#0F172A"))
                Text(sub).font(.system(size: 13)).foregroundStyle(Color(hex: "#64748B"))
            }
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 17))
                .foregroundStyle(Color(hex: "#34C759"))
        }
        .padding(.horizontal, 18)
        .frame(height: 58)
    }

    @ViewBuilder
    private func toggleItem(_ title: String, _ sub: String, _ isOn: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 15.5, weight: .semibold)).foregroundStyle(Color(hex: "#0F172A"))
                Text(sub).font(.system(size: 13)).foregroundStyle(Color(hex: "#64748B"))
            }
            Spacer()
            IOSTogglePill(isOn: isOn)
        }
        .padding(.horizontal, 18)
        .frame(height: 62)
    }

    @ViewBuilder
    private func kvItem(_ key: String, _ val: String) -> some View {
        HStack {
            Text(key).font(.system(size: 15, weight: .medium)).foregroundStyle(Color(hex: "#0F172A"))
            Spacer()
            Text(val).font(.system(size: 14, weight: .bold, design: .monospaced)).foregroundStyle(Color(hex: "#4F46E5"))
        }
        .padding(.horizontal, 18)
        .frame(height: 50)
    }

    @ViewBuilder
    private func rowCard(_ img: NSImage, _ title: String, _ s1: String, _ s2: String, active: Bool) -> some View {
        HStack(spacing: 12) {
            Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            VStack(alignment: .leading, spacing: 2.5) {
                Text(title).font(.system(size: 14.5, weight: .bold)).foregroundStyle(Color(hex: "#0F172A")).lineLimit(1)
                Text(s1).font(.system(size: 12)).foregroundStyle(Color(hex: "#64748B")).lineLimit(1)
                Text(s2).font(.system(size: 12, weight: .bold)).foregroundStyle(Color(hex: "#334155")).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(11)
        .background(active ? Color(hex: "#E6F4F1") : Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(active ? Color(hex: "#0D9488").opacity(0.45) : Color.black.opacity(0.05), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func detailItem(_ key: String, _ val: String, hex: String = "#0F172A", bold: Bool = false, note: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(key).font(.system(size: 12)).foregroundStyle(Color(hex: "#64748B"))
            Text(val).font(.system(size: 15.5, weight: bold ? .bold : .semibold)).foregroundStyle(Color(hex: hex))
            if let note {
                Text(note).font(.system(size: 11.5)).foregroundStyle(Color(hex: "#64748B"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }

    @ViewBuilder
    private func galleryTile(_ img: NSImage, _ title: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(height: 152)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            Text(title).font(.system(size: 14.5, weight: .bold)).foregroundStyle(Color(hex: "#0F172A")).lineLimit(1)
            Text(sub).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Color(hex: "#0D9488")).lineLimit(1)
        }
        .padding(11)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
    }
}

// MARK: - Paste-Inspired 6-Slide iPhone 6.9" Panoramic Strip (2,640 x 956 pt @ 3x = 1320x2868)

struct IPhonePanoramicStripView: View {
    let assets: SeedAssets
    private let slideW: CGFloat = 440
    private let totalW: CGFloat = 2640
    private let canvasH: CGFloat = 956

    var body: some View {
        let bezels = assets.bezels
        let qrImg = makeQRCodeNSImage(payload: samplePairingURI)

        Color.clear
            .frame(width: totalW, height: canvasH)
            .background {
                ZStack(alignment: .topLeading) {
                    LinearGradient(
                        colors: [Color(hex: "#F7F8FC"), Color(hex: "#EFF3FA"), Color(hex: "#E8EEF8")],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    ForEach(Array([
                        (CGFloat(220), CGFloat(320), "#0D9488"),
                        (CGFloat(560), CGFloat(580), "#F59E0B"),
                        (CGFloat(980), CGFloat(520), "#D97706"),
                        (CGFloat(1540), CGFloat(620), "#4F46E5"),
                        (CGFloat(1980), CGFloat(540), "#0D9488"),
                        (CGFloat(2420), CGFloat(580), "#0284C7")
                    ].enumerated()), id: \.offset) { _, orb in
                        RadialGradient(
                            colors: [Color(hex: orb.2).opacity(0.10), Color(hex: orb.2).opacity(0.035), .clear],
                            center: .center,
                            startRadius: 10,
                            endRadius: 420
                        )
                        .frame(width: 840, height: 840)
                        .offset(x: orb.0 - 420, y: orb.1 - 420)
                    }
                }
                .frame(width: totalW, height: canvasH)
                .clipped()
            }
            .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    Color.clear.frame(width: totalW, height: canvasH)

                    // =========================================================
                    // SLIDE HEADERS (Paste-inspired Left Hero on Slide 1 + Centered 2..6)
                    // =========================================================
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 9) {
                            Image(nsImage: assets.appIcon)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFit()
                                .frame(width: 30, height: 30)
                                .clipShape(RoundedRectangle(cornerRadius: 7.5, style: .continuous))
                            Text("Curio")
                                .font(.system(size: 19, weight: .bold))
                                .foregroundStyle(Color(hex: "#0F141C"))
                        }
                        Text("Everything\nYou Track,\nStructured.")
                            .font(.system(size: 40, weight: .bold))
                            .tracking(-1.45)
                            .lineSpacing(1)
                            .foregroundStyle(Color(hex: "#0B1017"))
                    }
                    .offset(x: 26, y: 38)

                    IPhoneSlideHeader(eyebrow: "SYNC", eyebrowHex: "#007AFF", headline: "Pair with Mac and iPad,\nzero cloud accounts")
                        .frame(width: slideW).offset(x: slideW * 1, y: 44)

                    IPhoneSlideHeader(eyebrow: "CAPTURE", eyebrowHex: "#D97706", headline: "Scan ISBNs and barcodes\nto auto-fill in one tap")
                        .frame(width: slideW).offset(x: slideW * 2, y: 44)

                    IPhoneSlideHeader(eyebrow: "PRIVACY", eyebrowHex: "#4F46E5", headline: "Offline by default,\nlocked behind Face ID")
                        .frame(width: slideW).offset(x: slideW * 3, y: 44)

                    IPhoneSlideHeader(eyebrow: "ORGANIZE", eyebrowHex: "#0D9488", headline: "22 field types, backlinks,\nand live AST formulas")
                        .frame(width: slideW).offset(x: slideW * 4, y: 44)

                    IPhoneSlideHeader(eyebrow: "INSIGHTS", eyebrowHex: "#0284C7", headline: "Switch between lists,\ngalleries, boards, and charts")
                        .frame(width: slideW).offset(x: slideW * 5, y: 44)

                    // =========================================================
                    // SLIDE 1 -> SLIDE 2 -> SLIDE 3 CONTINUOUS MULTI-DEVICE BRIDGE (Modeled on Paste iOS!)
                    // True Physical Proportions:
                    // - Slide 1 iPhone Pro Max Portrait: bezelWidth 220 -> 449.6pt tall (x = 24..244)
                    // - Seam 1->2 MacBook Pro 16" Space Black: bezelWidth 720 -> 479.5pt tall! (x = 274..994, y = 294)
                    // - Seam 2->3 iPad Pro 11" Space Black Portrait: bezelWidth 336 -> 472.0pt tall! (x = 768..1104, y = 394)
                    // =========================================================

                    OfficialAppleBezel(asset: bezels.ipad11SpaceBlackPortrait, bezelWidth: 336) {
                        ScaledNativeScreen(nativeWidth: 840, nativeHeight: 1220) {
                            IPadNativeWorkspaceView(variant: .designLibrary, assets: assets, isLandscape: false, portraitHeight: 1220)
                        }
                    }
                    .offset(x: 768, y: 394)

                    OfficialAppleBezel(asset: bezels.mbp16SpaceBlack, bezelWidth: 720) {
                        MacDesktopStage(
                            accentColors: [Color(hex: "#F59E0B"), Color(hex: "#F97316"), Color(hex: "#0D9488"), Color(hex: "#0F172A")],
                            hasNotch: true
                        ) {
                            Image(nsImage: assets.macHero)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFit()
                        }
                    }
                    .offset(x: 274, y: 294)

                    OfficialAppleBezel(asset: bezels.iphoneProMaxSilverPortrait, bezelWidth: 220) {
                        ScaledNativeScreen(nativeWidth: 430, nativeHeight: 932) {
                            IPhone01ShowroomInventoryView(assets: assets)
                        }
                    }
                    .offset(x: 24, y: 236)

                    // Paste-style 3 stacked editorial badges under Slide 1 iPhone
                    VStack(alignment: .leading, spacing: 10) {
                        PasteTrustBadge(icon: "internaldrive.fill", title: "100% Local SQLite", subtitle: "Offline by default", compact: true)
                        PasteTrustBadge(icon: "qrcode.viewfinder", title: "Post-Quantum Sync", subtitle: "Mac, iPhone & iPad", compact: true)
                        PasteTrustBadge(icon: "infinity", title: "Lifetime Pro Option", subtitle: "Zero subscriptions", compact: true)
                    }
                    .offset(x: 28, y: 734)

                    // Floating tilted Chair Card bridging from Slide 1 iPhone onto MacBook Pro (just like Paste's green Link card!)
                    PasteColorBandCard(
                        bandHex: "#0D9488",
                        bandTitle: "ITEM · FRN-2041",
                        bandRight: "$1,280",
                        width: 156,
                        cornerRadius: 15,
                        compact: true
                    ) {
                        VStack(alignment: .leading, spacing: 5) {
                            Image(nsImage: assets.chair)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFill()
                                .frame(height: 68)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            Text("Oslo Bouclé Chair")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color(hex: "#0F172A"))
                                .lineLimit(1)
                            Text("$17,920 Stock Value")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(Color(hex: "#0D9488"))
                        }
                    }
                    .rotationEffect(.degrees(-5))
                    .offset(x: 226, y: 454)

                    // Slide 2 Foreground Post-Quantum QR Pairing Card
                    PasteColorBandCard(
                        bandHex: "#007AFF",
                        bandTitle: "OPTICAL QR SYNC",
                        bandRight: "ML-KEM-768",
                        width: 242,
                        cornerRadius: 16,
                        compact: true
                    ) {
                        HStack(spacing: 10) {
                            Image(nsImage: qrImg)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 58, height: 58)
                                .padding(4)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.black.opacity(0.08), lineWidth: 0.8))

                            VStack(alignment: .leading, spacing: 3) {
                                Text("60-Digit Safety Number")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Color(hex: "#0F172A"))
                                Text("48291 03948 77120")
                                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color(hex: "#007AFF"))
                                Text("0 Cloud Servers · P2P")
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundStyle(Color(hex: "#64748B"))
                            }
                        }
                    }
                    .offset(x: 468, y: 786)

                    // =========================================================
                    // SLIDE 3: FLOATING ISBN SEARCH PILL + BARCODE SCANNER IPHONE (x = 880..1320)
                    // =========================================================

                    HStack(spacing: 8) {
                        Image(systemName: "barcode.viewfinder")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color(hex: "#D97706"))
                        Text("ISBN")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color(hex: "#92400E"))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color(hex: "#FEF3C7"), in: Capsule())
                        Text("978-0-4650-5065-9")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color(hex: "#0F172A"))
                        Spacer()
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Color(hex: "#34C759"))
                    }
                    .padding(.horizontal, 14)
                    .frame(width: 344, height: 40)
                    .background(Color.white.opacity(0.95), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.black.opacity(0.06), lineWidth: 1))
                    .shadow(color: Color(hex: "#0F172A").opacity(0.08), radius: 12, y: 5)
                    .offset(x: slideW * 2 + 48, y: 164)

                    OfficialAppleBezel(asset: bezels.iphoneProRosePortrait, bezelWidth: 238) {
                        ScaledNativeScreen(nativeWidth: 430, nativeHeight: 932) {
                            IPhone03BarcodeScannerView(bookCover: assets.bookEveryday)
                        }
                    }
                    .offset(x: 1058, y: 236)

                    PasteColorBandCard(
                        bandHex: "#D97706",
                        bandTitle: "AUTO-FILLED BOOK",
                        bandRight: "2013",
                        width: 190,
                        cornerRadius: 16,
                        compact: true
                    ) {
                        VStack(alignment: .leading, spacing: 6) {
                            Image(nsImage: assets.bookEveryday)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFill()
                                .frame(height: 98)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            Text("Everyday Things")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Color(hex: "#0F172A"))
                            Text("Don Norman · OpenLibrary")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(Color(hex: "#64748B"))
                        }
                    }
                    .offset(x: 896, y: 484)

                    // =========================================================
                    // SLIDE 4: PRIVACY & FACE ID VAULT (x = 1320..1760)
                    // =========================================================

                    OfficialAppleBezel(asset: bezels.iphoneProRosePortrait, bezelWidth: 294) {
                        ScaledNativeScreen(nativeWidth: 430, nativeHeight: 932) {
                            IPhone04PrivacyVaultView()
                        }
                    }
                    .offset(x: slideW * 3 + 82, y: 184)

                    PasteColorBandCard(
                        bandHex: "#4F46E5",
                        bandTitle: "FACE ID VAULT",
                        bandRight: "AES-256",
                        width: 228,
                        cornerRadius: 16,
                        compact: true
                    ) {
                        HStack(spacing: 10) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color(hex: "#4F46E5").opacity(0.12))
                                    .frame(width: 36, height: 36)
                                Image(systemName: "faceid")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(Color(hex: "#4F46E5"))
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text("CURIO-8K4M-••••")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Color(hex: "#0F172A"))
                                Text("0 Outbound Packets")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(Color(hex: "#4F46E5"))
                            }
                        }
                    }
                    .offset(x: slideW * 3 + 24, y: 792)

                    // =========================================================
                    // SLIDE 5: 22 FIELD TYPES & LIVE AST FORMULAS (x = 1760..2200)
                    // =========================================================

                    OfficialAppleBezel(asset: bezels.iphoneProMaxSilverPortrait, bezelWidth: 294) {
                        ScaledNativeScreen(nativeWidth: 430, nativeHeight: 932) {
                            IPhone05SubscriptionsFormulasView(assets: assets)
                        }
                    }
                    .offset(x: slideW * 4 + 64, y: 184)

                    PasteColorBandCard(
                        bandHex: "#0D9488",
                        bandTitle: "LINKED MAKER ROLLUP",
                        bandRight: "2 SKUs",
                        width: 236,
                        cornerRadius: 16,
                        compact: true
                    ) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Nordic Timber Studio")
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundStyle(Color(hex: "#0F172A"))
                                Text("Inverse Backlink · Auto-Sum")
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundStyle(Color(hex: "#64748B"))
                            }
                            Spacer()
                            Text("$35,020")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(Color(hex: "#0D9488"))
                        }
                    }
                    .offset(x: slideW * 4 + 178, y: 794)

                    // =========================================================
                    // SLIDE 6: GALLERY & SWIFT CHARTS POP-OUT STAGE (Modeled on Paste iOS Slide 6!)
                    // =========================================================

                    OfficialAppleBezel(asset: bezels.iphoneProMaxSilverPortrait, bezelWidth: 298) {
                        ScaledNativeScreen(nativeWidth: 430, nativeHeight: 932) {
                            IPhone06GalleryChartsView(assets: assets)
                        }
                    }
                    .offset(x: slideW * 5 + 71, y: 192)

                    // Wide elevated Interactive Chart Card popping past both rails of the iPhone bezel (Paste Slide 6 signature!)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 4) {
                            ForEach(["Table", "Gallery", "Board", "Charts"], id: \.self) { tab in
                                let sel = (tab == "Charts")
                                Text(tab)
                                    .font(.system(size: 11, weight: sel ? .bold : .semibold))
                                    .foregroundStyle(sel ? .white : Color(hex: "#64748B"))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 26)
                                    .background(sel ? Color(hex: "#0284C7") : Color.clear, in: Capsule())
                            }
                        }
                        .padding(3)
                        .background(Color(hex: "#F1F5F9"), in: Capsule())

                        HStack {
                            Text("Stock Value by Piece")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(Color(hex: "#0F172A"))
                            Spacer()
                            Text("$88,580 Total")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Color(hex: "#0D9488"))
                        }

                        CleanStockBarChart(compact: true)
                            .frame(height: 126)
                    }
                    .padding(14)
                    .frame(width: 384)
                    .background(Color.white.opacity(0.98), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.black.opacity(0.06), lineWidth: 1))
                    .shadow(color: Color(hex: "#0284C7").opacity(0.14), radius: 20, y: 10)
                    .shadow(color: Color(hex: "#0F172A").opacity(0.16), radius: 24, y: 12)
                    .offset(x: slideW * 5 + 28, y: 294)
                }
            }
    }
}

// MARK: - Paste-Inspired 6-Slide iPad Pro 13" Panoramic Strip (6,192 x 1,376 pt @ 2x = 2064x2752)

struct IPadPanoramicStripView: View {
    let assets: SeedAssets
    private let slideW: CGFloat = 1032
    private let totalW: CGFloat = 6192
    private let canvasH: CGFloat = 1376

    var body: some View {
        let bezels = assets.bezels
        let barcodeImg = makeCode128BarcodeNSImage(payload: "9780465050659")

        Color.clear
            .frame(width: totalW, height: canvasH)
            .background {
                ZStack(alignment: .topLeading) {
                    LinearGradient(
                        colors: [Color(hex: "#F7F8FC"), Color(hex: "#EFF3FA"), Color(hex: "#E8EEF8")],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    ForEach(Array([
                        (CGFloat(516), CGFloat(460), "#F59E0B"),
                        (CGFloat(1032), CGFloat(860), "#007AFF"),
                        (CGFloat(2580), CGFloat(780), "#D97706"),
                        (CGFloat(3612), CGFloat(840), "#4F46E5"),
                        (CGFloat(4644), CGFloat(820), "#0D9488"),
                        (CGFloat(5676), CGFloat(840), "#0284C7")
                    ].enumerated()), id: \.offset) { _, orb in
                        RadialGradient(
                            colors: [Color(hex: orb.2).opacity(0.10), Color(hex: orb.2).opacity(0.035), .clear],
                            center: .center,
                            startRadius: 12,
                            endRadius: 680
                        )
                        .frame(width: 1360, height: 1360)
                        .offset(x: orb.0 - 680, y: orb.1 - 680)
                    }
                }
                .frame(width: totalW, height: canvasH)
                .clipped()
            }
            .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    Color.clear.frame(width: totalW, height: canvasH)

                    // =========================================================
                    // SLIDE HEADERS (Paste Left Hero on Slide 1 + Centered 2..6)
                    // =========================================================
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 12) {
                            Image(nsImage: assets.appIcon)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFit()
                                .frame(width: 44, height: 44)
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            Text("Curio")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundStyle(Color(hex: "#0F141C"))
                        }
                        Text("Everything\nYou Track,\nStructured.")
                            .font(.system(size: 62, weight: .bold))
                            .tracking(-2.1)
                            .lineSpacing(1)
                            .foregroundStyle(Color(hex: "#0B1017"))
                    }
                    .offset(x: 64, y: 58)

                    IPadSlideHeader(eyebrow: "SYNC", eyebrowHex: "#007AFF", headline: "Pair with Mac and iPhone,\nzero cloud servers")
                        .frame(width: slideW).offset(x: slideW * 1, y: 56)

                    IPadSlideHeader(eyebrow: "CAPTURE", eyebrowHex: "#D97706", headline: "Scan ISBNs and barcodes\nto auto-fill in one tap")
                        .frame(width: slideW).offset(x: slideW * 2, y: 56)

                    IPadSlideHeader(eyebrow: "PRIVACY", eyebrowHex: "#4F46E5", headline: "Offline by default,\nlocked behind Face ID")
                        .frame(width: slideW).offset(x: slideW * 3, y: 56)

                    IPadSlideHeader(eyebrow: "FORMULAS & LINKS", eyebrowHex: "#0D9488", headline: "22 field types, backlinks,\nand live AST formulas")
                        .frame(width: slideW).offset(x: slideW * 4, y: 56)

                    IPadSlideHeader(eyebrow: "EXPLORER & CHARTS", eyebrowHex: "#0284C7", headline: "Tables, galleries, boards,\nand Swift Charts")
                        .frame(width: slideW).offset(x: slideW * 5, y: 56)

                    // =========================================================
                    // SLIDE 1 -> SLIDE 2 HERO ECOSYSTEM FAMILY STAGE (Modeled directly on Paste iPad!)
                    // True Physical Proportions:
                    // - MacBook Pro 16" Space Black: bezelWidth 960 -> 639.4pt tall (x = 528..1488, y = 264, spans Seam 1 = 1032!)
                    // - iPad Pro 13" Silver Landscape: bezelWidth 760 -> 582.6pt tall = 91% of MBP! (x = 228..988, y = 556)
                    // - iPhone Pro Max Silver Portrait: bezelWidth 230 -> 470.1pt tall = 73.5% of MBP! (x = 1118..1348, y = 468)
                    // - Slide 2 iPad Pro 13" Silver Portrait: bezelWidth 584 -> 761.8pt tall (x = 1396..1980, y = 372)
                    // =========================================================

                    OfficialAppleBezel(asset: bezels.mbp16SpaceBlack, bezelWidth: 960) {
                        MacDesktopStage(
                            accentColors: [Color(hex: "#F59E0B"), Color(hex: "#F97316"), Color(hex: "#0D9488"), Color(hex: "#0F172A")],
                            hasNotch: true
                        ) {
                            Image(nsImage: assets.macHero)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFit()
                        }
                    }
                    .offset(x: 528, y: 264)

                    OfficialAppleBezel(asset: bezels.ipad13Landscape, bezelWidth: 760) {
                        ScaledNativeScreen(nativeWidth: 1080, nativeHeight: 810) {
                            IPadNativeWorkspaceView(variant: .showroomHero, assets: assets, isLandscape: true)
                        }
                    }
                    .offset(x: 228, y: 506)

                    // Paste-style 3 stacked editorial badges bottom-left of Slide 1
                    VStack(alignment: .leading, spacing: 14) {
                        PasteTrustBadge(icon: "internaldrive.fill", title: "100% On-Device SQLite", subtitle: "Offline by default")
                        PasteTrustBadge(icon: "qrcode.viewfinder", title: "Post-Quantum QR Sync", subtitle: "Mac, iPhone & iPad")
                        PasteTrustBadge(icon: "infinity", title: "Universal Lifetime Pro", subtitle: "Zero subscriptions")
                    }
                    .offset(x: 64, y: 1138)

                    OfficialAppleBezel(asset: bezels.ipad13Portrait, bezelWidth: 584) {
                        ScaledNativeScreen(nativeWidth: 840, nativeHeight: 1120) {
                            IPadNativeWorkspaceView(variant: .qrSync, assets: assets, isLandscape: false)
                        }
                    }
                    .offset(x: 1396, y: 372)

                    OfficialAppleBezel(asset: bezels.iphoneProMaxSilverPortrait, bezelWidth: 230) {
                        ScaledNativeScreen(nativeWidth: 430, nativeHeight: 932) {
                            IPhone02QRSyncView()
                        }
                    }
                    .offset(x: 1118, y: 468)

                    // =========================================================
                    // SLIDE 3: 13" LANDSCAPE IPAD + VISIONKIT BARCODE & BOOK COVERS (x = 2064..3096)
                    // =========================================================

                    OfficialAppleBezel(asset: bezels.ipad13Landscape, bezelWidth: 896) {
                        ScaledNativeScreen(nativeWidth: 1080, nativeHeight: 810) {
                            IPadNativeWorkspaceView(variant: .designLibrary, assets: assets, isLandscape: true)
                        }
                    }
                    .offset(x: slideW * 2 + 68, y: 268)

                    // Foreground VisionKit Scanner Card + Fanned Book Cards below the Landscape iPad
                    PasteColorBandCard(
                        bandHex: "#D97706",
                        bandTitle: "VISIONKIT ISBN SCANNER",
                        bandRight: "Auto-Fill",
                        width: 416,
                        cornerRadius: 22
                    ) {
                        HStack(spacing: 16) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color(hex: "#0F172A"))
                                    .frame(width: 196, height: 104)
                                VStack(spacing: 4) {
                                    Image(nsImage: barcodeImg)
                                        .interpolation(.none)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 146, height: 46)
                                    Text("9 780465 050659")
                                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(Color(hex: "#334155"))
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color(hex: "#FAF8F5"), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                                ScannerCornerGuidesShape(cornerRadius: 12, armLength: 18)
                                    .stroke(Color(hex: "#34C759"), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                                    .frame(width: 176, height: 84)
                            }

                            VStack(alignment: .leading, spacing: 5) {
                                Text("1-Tap Catalog Match")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(Color(hex: "#0F172A"))
                                Text("Pulls cover art, authors,\nrelease years, and ISBNs")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Color(hex: "#64748B"))
                                Text("OpenLibrary · Discogs · TMDB")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Color(hex: "#D97706"))
                            }
                        }
                    }
                    .offset(x: slideW * 2 + 96, y: 1018)

                    HStack(spacing: 16) {
                        miniBookCard(assets.bookRams, "Dieter Rams", "#D97706")
                        miniBookCard(assets.bookGrid, "Grid Systems", "#0284C7")
                    }
                    .offset(x: slideW * 2 + 544, y: 1018)

                    // =========================================================
                    // SLIDE 4: SPACE BLACK 11" IPAD PRO + FACE ID VAULT (x = 3096..4128)
                    // =========================================================

                    OfficialAppleBezel(asset: bezels.ipad11SpaceBlackPortrait, bezelWidth: 644) {
                        ScaledNativeScreen(nativeWidth: 840, nativeHeight: 1220) {
                            IPadNativeWorkspaceView(variant: .privacyFaceID, assets: assets, isLandscape: false, portraitHeight: 1220)
                        }
                    }
                    .offset(x: slideW * 3 + 194, y: 274)

                    PasteColorBandCard(
                        bandHex: "#4F46E5",
                        bandTitle: "AT-REST VAULT",
                        bandRight: "AES-256-GCM",
                        width: 284,
                        cornerRadius: 20
                    ) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 10) {
                                Image(systemName: "faceid")
                                    .font(.system(size: 24, weight: .semibold))
                                    .foregroundStyle(Color(hex: "#4F46E5"))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("28-Char Recovery Key")
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(Color(hex: "#0F172A"))
                                    Text("CURIO-8K4M-9P2X-••••")
                                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                                        .foregroundStyle(Color(hex: "#4F46E5"))
                                }
                            }
                        }
                    }
                    .offset(x: slideW * 3 + 56, y: 1120)

                    // =========================================================
                    // SLIDE 5: 13" LANDSCAPE IPAD + PASTE-STYLE FORMULA CARD SHELF (x = 4128..5160)
                    // =========================================================

                    OfficialAppleBezel(asset: bezels.ipad13Landscape, bezelWidth: 896) {
                        ScaledNativeScreen(nativeWidth: 1080, nativeHeight: 810) {
                            IPadNativeWorkspaceView(variant: .subscriptionsFormulas, assets: assets, isLandscape: true)
                        }
                    }
                    .offset(x: slideW * 4 + 68, y: 268)

                    HStack(spacing: 18) {
                        PasteColorBandCard(bandHex: "#007AFF", bandTitle: "AST FORMULA", bandRight: "Live", width: 286, cornerRadius: 18) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("$501.94 / mo Total")
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundStyle(Color(hex: "#0F172A"))
                                Text("IF(Cycle == \"Monthly\", Amount, Amount / 12)")
                                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(Color(hex: "#334155"))
                            }
                        }

                        PasteColorBandCard(bandHex: "#4F46E5", bandTitle: "INVERSE BACKLINK", bandRight: "2 SKUs", width: 286, cornerRadius: 18) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Nordic Timber Studio")
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundStyle(Color(hex: "#0F172A"))
                                Text("Linked Summary Rollup · $35,020.00")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(Color(hex: "#4F46E5"))
                            }
                        }

                        PasteColorBandCard(bandHex: "#0D9488", bandTitle: "22 FIELD TYPES", bandRight: "SQLite", width: 286, cornerRadius: 18) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Rich Schema Toolkit")
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundStyle(Color(hex: "#0F172A"))
                                Text("Currency · Links · Set · AES-256 Secrets")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(Color(hex: "#0D9488"))
                            }
                        }
                    }
                    .offset(x: slideW * 4 + 68, y: 1036)

                    // =========================================================
                    // SLIDE 6: 13" PORTRAIT IPAD + SWIFT CHARTS & GALLERY (x = 5160..6192)
                    // =========================================================

                    HStack(spacing: 8) {
                        ForEach(["Table", "Gallery", "Board", "Swift Charts"], id: \.self) { tab in
                            let sel = (tab == "Swift Charts")
                            Text(tab)
                                .font(.system(size: 14.5, weight: sel ? .bold : .semibold))
                                .foregroundStyle(sel ? .white : Color(hex: "#475569"))
                                .padding(.horizontal, 18)
                                .padding(.vertical, 8)
                                .background(sel ? Color(hex: "#0284C7") : Color.clear, in: Capsule())
                        }
                    }
                    .padding(5)
                    .background(Color.white.opacity(0.95), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.black.opacity(0.06), lineWidth: 1))
                    .shadow(color: Color(hex: "#0F172A").opacity(0.08), radius: 14, y: 6)
                    .frame(width: slideW)
                    .offset(x: slideW * 5, y: 236)

                    OfficialAppleBezel(asset: bezels.ipad13Portrait, bezelWidth: 668) {
                        ScaledNativeScreen(nativeWidth: 840, nativeHeight: 1120) {
                            IPadNativeWorkspaceView(variant: .galleryCharts, assets: assets, isLandscape: false)
                        }
                    }
                    .offset(x: slideW * 5 + 182, y: 312)
                }
            }
    }

    @ViewBuilder
    private func miniBookCard(_ img: NSImage, _ title: String, _ hex: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("AUTO-FILL")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(hex: hex))
            Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: 184, height: 118)
                .clipped()
            Text(title)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color(hex: "#0F172A"))
                .padding(11)
                .frame(width: 184, alignment: .leading)
                .background(Color.white)
        }
        .frame(width: 184)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.black.opacity(0.06), lineWidth: 1))
        .shadow(color: Color(hex: "#0F172A").opacity(0.13), radius: 20, y: 10)
    }
}

// MARK: - Main Rendering Entrypoint

@MainActor
func renderPanoramicSlide<Strip: View>(
    slideIndex: Int,
    slideWidth: CGFloat,
    slideHeight: CGFloat,
    totalSlides: Int,
    scale: CGFloat,
    to url: URL,
    @ViewBuilder strip: () -> Strip
) throws {
    let totalW = slideWidth * CGFloat(totalSlides)
    let framed = ZStack(alignment: .topLeading) {
        strip()
            .frame(width: totalW, height: slideHeight, alignment: .topLeading)
            .offset(x: -CGFloat(slideIndex) * slideWidth, y: 0)
    }
    .frame(width: slideWidth, height: slideHeight, alignment: .topLeading)
    .clipped()
    .environment(\.colorScheme, .light)

    let renderer = ImageRenderer(content: framed)
    renderer.scale = scale
    renderer.isOpaque = true
    guard let cg = renderer.cgImage else {
        throw NSError(domain: "GenerateIOSAssets", code: 9)
    }
    try writeOpaquePNG(cg, to: url)
}

@MainActor
func renderView<V: View>(_ view: V, widthPt: CGFloat, heightPt: CGFloat, scale: CGFloat, to url: URL) throws {
    let framed = view
        .frame(width: widthPt, height: heightPt)
        .environment(\.colorScheme, .light)
    let renderer = ImageRenderer(content: framed)
    renderer.scale = scale
    renderer.isOpaque = true
    guard let cg = renderer.cgImage else {
        throw NSError(domain: "GenerateIOSAssets", code: 10)
    }
    try writeOpaquePNG(cg, to: url)
}

@MainActor
func generateAll() throws {
    NSApplication.shared.setActivationPolicy(.prohibited)

    let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    let seedDir = repoRoot.appendingPathComponent("marketing/assets/seed-media", isDirectory: true)
    let bezelsDir = repoRoot.appendingPathComponent("marketing/assets/bezels", isDirectory: true)
    let iphoneDir = repoRoot.appendingPathComponent("marketing/screenshots/ios-iphone-6.9", isDirectory: true)
    let ipadDir = repoRoot.appendingPathComponent("marketing/screenshots/ios-ipad-13", isDirectory: true)
    let webScreensDir = repoRoot.appendingPathComponent("website/assets/screens", isDirectory: true)

    for dir in [iphoneDir, ipadDir, webScreensDir] {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    let bezels = try OfficialAppleBezelCatalog(bezelsDir: bezelsDir)
    let appIconURL = repoRoot.appendingPathComponent("Curio/Assets.xcassets/AppIcon.appiconset/icon_512x512@2x.png")
    let appIconImg = NSImage(contentsOf: appIconURL) ?? NSImage(size: NSSize(width: 128, height: 128))
    let chairImg = loadSeedNSImage("furniture-lounge-chair.png", from: seedDir)

    let macHeroNS: NSImage = {
        let url = URL(fileURLWithPath: "/tmp/curio_mac_hero_window.png")
        if let img = NSImage(contentsOf: url), img.isValid { return img }
        return chairImg
    }()
    let macSubsNS: NSImage = {
        let url = URL(fileURLWithPath: "/tmp/curio_mac_subs_window.png")
        if let img = NSImage(contentsOf: url), img.isValid { return img }
        return macHeroNS
    }()

    let assets = SeedAssets(
        appIcon: appIconImg,
        bezels: bezels,
        chair: chairImg,
        walnut: loadSeedNSImage("furniture-walnut-table.png", from: seedDir),
        travertine: loadSeedNSImage("furniture-travertine-table.png", from: seedDir),
        sofa: loadSeedNSImage("furniture-linen-sofa.png", from: seedDir),
        credenza: loadSeedNSImage("furniture-ash-credenza.png", from: seedDir),
        lamp: loadSeedNSImage("furniture-brass-lamp.png", from: seedDir),
        eqx: loadSeedNSImage("logo-equinox.png", from: seedDir),
        qb: loadSeedNSImage("logo-quickbooks.png", from: seedDir),
        appleOne: loadSeedNSImage("logo-apple-one.png", from: seedDir),
        msNow: loadSeedNSImage("logo-ms-now.png", from: seedDir),
        hubspot: loadSeedNSImage("logo-hubspot.png", from: seedDir),
        bookRams: loadSeedNSImage("book-industrial-design.png", from: seedDir),
        bookEveryday: loadSeedNSImage("book-everyday-design.png", from: seedDir),
        bookGrid: loadSeedNSImage("book-swiss-grid.png", from: seedDir),
        macHero: macHeroNS,
        macSubs: macSubsNS
    )

    // 1. iPHONE 6.9" CONTINUOUS 6-SLIDE PASTE-INSPIRED PANORAMA (1320 x 2868 px)
    let iphoneFilenames = [
        "01-ios-hero-collections.png",
        "02-ios-qr-sync-safety.png",
        "03-ios-barcode-autofill.png",
        "04-ios-privacy-faceid.png",
        "05-ios-formulas-links.png",
        "06-ios-charts-views.png"
    ]
    for (idx, filename) in iphoneFilenames.enumerated() {
        try renderPanoramicSlide(
            slideIndex: idx,
            slideWidth: 440,
            slideHeight: 956,
            totalSlides: 6,
            scale: 3.0,
            to: iphoneDir.appendingPathComponent(filename)
        ) {
            IPhonePanoramicStripView(assets: assets)
        }
    }

    // 2. iPAD PRO 13" CONTINUOUS 6-SLIDE PASTE-INSPIRED PANORAMA (2064 x 2752 px)
    let ipadFilenames = [
        "01-ipad-hero-collections.png",
        "02-ipad-qr-sync-safety.png",
        "03-ipad-barcode-autofill.png",
        "04-ipad-privacy-faceid.png",
        "05-ipad-formulas-links.png",
        "06-ipad-charts-views.png"
    ]
    for (idx, filename) in ipadFilenames.enumerated() {
        try renderPanoramicSlide(
            slideIndex: idx,
            slideWidth: 1032,
            slideHeight: 1376,
            totalSlides: 6,
            scale: 2.0,
            to: ipadDir.appendingPathComponent(filename)
        ) {
            IPadPanoramicStripView(assets: assets)
        }
    }

    // 3. CROSS-DEVICE WEBSITE SHOWCASE CARDS (2440 x 1360 px) — True Apple Hardware Proportions!
    try renderView(
        MobileStudioCanvas(accentHex: "#0D9488", secondaryHex: "#007AFF") {
            ZStack(alignment: .topLeading) {
                Color.clear
                // MacBook Pro 16" Silver (bezelWidth 790 -> 526pt tall) + iPad 13" Landscape (bezelWidth 520 -> 398pt tall) + iPhone Pro Max (bezelWidth 184 -> 376pt tall)
                OfficialAppleBezel(asset: bezels.mbp16Silver, bezelWidth: 790) {
                    MacDesktopStage(
                        accentColors: [Color(hex: "#F59E0B"), Color(hex: "#F97316"), Color(hex: "#0D9488"), Color(hex: "#0F172A")],
                        hasNotch: true
                    ) {
                        Image(nsImage: macHeroNS)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFit()
                    }
                }
                .offset(x: 42, y: 74)

                OfficialAppleBezel(asset: bezels.ipad13Landscape, bezelWidth: 460) {
                    ScaledNativeScreen(nativeWidth: 1080, nativeHeight: 810) {
                        IPadNativeWorkspaceView(variant: .showroomHero, assets: assets, isLandscape: true)
                    }
                }
                .offset(x: 724, y: 204)

                OfficialAppleBezel(asset: bezels.iphoneProMaxSilverPortrait, bezelWidth: 184) {
                    ScaledNativeScreen(nativeWidth: 430, nativeHeight: 932) {
                        IPhone05SubscriptionsFormulasView(assets: assets)
                    }
                }
                .offset(x: 618, y: 244)
            }
        },
        widthPt: 1220, heightPt: 680, scale: 2.0,
        to: webScreensDir.appendingPathComponent("mac-ios-ecosystem.png")
    )

    try renderView(
        MobileStudioCanvas(accentHex: "#0D9488", secondaryHex: "#16A34A") {
            HStack(spacing: 48) {
                OfficialAppleBezel(asset: bezels.iphoneProMaxSilverPortrait, bezelWidth: 274) {
                    ScaledNativeScreen(nativeWidth: 430, nativeHeight: 932) {
                        IPhone01ShowroomInventoryView(assets: assets)
                    }
                }
                .offset(y: 34)

                OfficialAppleBezel(asset: bezels.iphoneProRosePortrait, bezelWidth: 286) {
                    ScaledNativeScreen(nativeWidth: 430, nativeHeight: 932) {
                        IPhone05SubscriptionsFormulasView(assets: assets)
                    }
                }
                .offset(y: 12)

                OfficialAppleBezel(asset: bezels.iphoneProMaxSilverPortrait, bezelWidth: 274) {
                    ScaledNativeScreen(nativeWidth: 430, nativeHeight: 932) {
                        IPhone04PrivacyVaultView()
                    }
                }
                .offset(y: 34)
            }
        },
        widthPt: 1220, heightPt: 680, scale: 2.0,
        to: webScreensDir.appendingPathComponent("ios-collections-hero.png")
    )

    try renderView(
        MobileStudioCanvas(accentHex: "#D97706", secondaryHex: "#007AFF") {
            HStack(spacing: 68) {
                OfficialAppleBezel(asset: bezels.iphoneProRosePortrait, bezelWidth: 288) {
                    ScaledNativeScreen(nativeWidth: 430, nativeHeight: 932) {
                        IPhone03BarcodeScannerView(bookCover: assets.bookEveryday)
                    }
                }
                .offset(y: 22)

                OfficialAppleBezel(asset: bezels.iphoneProMaxSilverPortrait, bezelWidth: 288) {
                    ScaledNativeScreen(nativeWidth: 430, nativeHeight: 932) {
                        IPhone02QRSyncView()
                    }
                }
                .offset(y: 22)
            }
        },
        widthPt: 1220, heightPt: 680, scale: 2.0,
        to: webScreensDir.appendingPathComponent("ios-barcode-scanner.png")
    )

    print("✅ Generated Paste-inspired panoramic iPhone 6.9\" (1320x2868), iPad Pro 13\" (2064x2752), and cross-device assets with locked official Apple bezels.")
}

try MainActor.assumeIsolated {
    try generateAll()
}
