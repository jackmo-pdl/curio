#!/usr/bin/env swift
import AppKit
import Charts
import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO
import MapKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Curio Minimalist Apple HIG App Store Screenshot Kit Renderer
// Generates 21 opaque 24-bit sRGB App Store Connect screenshots:
// 1. macOS-Mac-2880x1800      (1440 x 900 pt @ 2.0x = 2880 x 1800 px)
// 2. iOS-iPhone-6.9           ( 440 x 956 pt @ 3.0x = 1320 x 2868 px)
// 3. iPadOS-iPad-13           (1376 x 1032 pt @ 2.0x = 2752 x 2064 px)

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

// MARK: - Theme Palette

struct SlideTheme {
    let isDark: Bool

    var canvasTop: Color { isDark ? Color(hex: "#0B0E14") : Color(hex: "#F5F7FA") }
    var canvasBottom: Color { isDark ? Color(hex: "#111724") : Color(hex: "#EDF1F7") }
    var eyebrow: Color { isDark ? Color(hex: "#38BDF8") : Color(hex: "#0071E3") }
    var headline: Color { isDark ? Color(hex: "#F8FAFC") : Color(hex: "#111827") }

    var windowBg: Color { isDark ? Color(hex: "#121722") : Color(hex: "#FFFFFF") }
    var sidebarBg: Color { isDark ? Color(hex: "#0F141E") : Color(hex: "#F3F5F9") }
    var inspectorBg: Color { isDark ? Color(hex: "#151B28") : Color(hex: "#FAFBFD") }
    var cardBg: Color { isDark ? Color(hex: "#182030") : Color(hex: "#FFFFFF") }
    var subtleFill: Color { isDark ? Color.white.opacity(0.06) : Color(hex: "#F1F5F9") }
    var hairline: Color { isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.07) }
    var specularBorder: Color { isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.09) }

    var primaryText: Color { isDark ? Color(hex: "#F8FAFC") : Color(hex: "#0F172A") }
    var secondaryText: Color { isDark ? Color(hex: "#94A3B8") : Color(hex: "#475569") }
    var mutedText: Color { isDark ? Color(hex: "#64748B") : Color(hex: "#64748B") }
    var accent: Color { isDark ? Color(hex: "#38BDF8") : Color(hex: "#0071E3") }
}

// MARK: - Media & CoreImage Generators

struct KitAssets {
    let appIcon: NSImage
    let brandMarkDark: NSImage
    let espresso: NSImage
    let chair: NSImage
    let walnutTable: NSImage
    let travertineTable: NSImage
    let linenSofa: NSImage
    let ashCredenza: NSImage
    let brassLamp: NSImage
    let logoAppleOne: NSImage
    let logoEquinox: NSImage
    let logoQuickBooks: NSImage
    let logoMsNow: NSImage
    let logoHubSpot: NSImage
    let qrPairing: NSImage
    let code128Barcode: NSImage
}

func loadRequiredImage(at url: URL) throws -> NSImage {
    guard let img = NSImage(contentsOf: url), img.isValid else {
        throw NSError(
            domain: "MinimalistAppStoreKit",
            code: 404,
            userInfo: [NSLocalizedDescriptionKey: "Failed to load image asset at \(url.path)"]
        )
    }
    return img
}

func makeQRCodeImage(payload: String) -> NSImage {
    let context = CIContext()
    let filter = CIFilter.qrCodeGenerator()
    filter.message = Data(payload.utf8)
    filter.correctionLevel = "M"
    if let output = filter.outputImage {
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
        if let cg = context.createCGImage(scaled, from: scaled.extent) {
            return NSImage(cgImage: cg, size: NSSize(width: scaled.extent.width, height: scaled.extent.height))
        }
    }
    return NSImage(size: NSSize(width: 240, height: 240))
}

func makeBarcode128Image(payload: String) -> NSImage {
    let context = CIContext()
    let filter = CIFilter.code128BarcodeGenerator()
    filter.message = Data(payload.utf8)
    filter.quietSpace = 6
    filter.barcodeHeight = 52
    if let output = filter.outputImage {
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 4, y: 4))
        if let cg = context.createCGImage(scaled, from: scaled.extent) {
            return NSImage(cgImage: cg, size: NSSize(width: scaled.extent.width, height: scaled.extent.height))
        }
    }
    return NSImage(size: NSSize(width: 240, height: 64))
}

func writeOpaqueSRGBPNG(_ cgImage: CGImage, isDark: Bool, to url: URL) throws {
    let width = cgImage.width
    let height = cgImage.height
    guard let sRGB = CGColorSpace(name: CGColorSpace.sRGB) else {
        throw NSError(domain: "MinimalistAppStoreKit", code: 10)
    }
    guard let ctx = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: sRGB,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ) else {
        throw NSError(domain: "MinimalistAppStoreKit", code: 11)
    }
    if isDark {
        ctx.setFillColor(CGColor(srgbRed: 11.0 / 255.0, green: 14.0 / 255.0, blue: 20.0 / 255.0, alpha: 1.0))
    } else {
        ctx.setFillColor(CGColor(srgbRed: 245.0 / 255.0, green: 247.0 / 255.0, blue: 250.0 / 255.0, alpha: 1.0))
    }
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

    guard let opaqueImage = ctx.makeImage(),
          let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "MinimalistAppStoreKit", code: 12)
    }
    let props: [CFString: Any] = [kCGImagePropertyHasAlpha: false]
    CGImageDestinationAddImage(dest, opaqueImage, props as CFDictionary)
    guard CGImageDestinationFinalize(dest) else {
        throw NSError(domain: "MinimalistAppStoreKit", code: 13)
    }
}

// MARK: - Canonical Everyday Collections & Sample Data

enum CollectionKey: String, CaseIterable, Identifiable {
    case homeGear = "Home & Gear"
    case favoritePlaces = "Favorite Places"
    case subscriptions = "Subscriptions"
    case projects = "Projects"
    case privateVault = "Private Vault"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .homeGear: return "house.fill"
        case .favoritePlaces: return "mappin.and.ellipse"
        case .subscriptions: return "arrow.clockwise.circle.fill"
        case .projects: return "folder.fill"
        case .privateVault: return "lock.fill"
        }
    }

    var color: Color {
        switch self {
        case .homeGear: return Color(hex: "#0D9488")
        case .favoritePlaces: return Color(hex: "#F97316")
        case .subscriptions: return Color(hex: "#4F46E5")
        case .projects: return Color(hex: "#16A34A")
        case .privateVault: return Color(hex: "#E11D48")
        }
    }

    var itemCountText: String {
        switch self {
        case .homeGear: return "14 items"
        case .favoritePlaces: return "18 items"
        case .subscriptions: return "5 items"
        case .projects: return "6 items"
        case .privateVault: return "9 items"
        }
    }

    var shortCount: String {
        switch self {
        case .homeGear: return "14"
        case .favoritePlaces: return "18"
        case .subscriptions: return "5"
        case .projects: return "6"
        case .privateVault: return "9"
        }
    }
}

enum InlineViewTab: String, CaseIterable, Identifiable {
    case list = "List"
    case gallery = "Gallery"
    case map = "Map"
    case table = "Table"
    case board = "Board"
    case charts = "Charts"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .list: return "list.bullet"
        case .gallery: return "square.grid.2x2"
        case .map: return "map"
        case .table: return "tablecells"
        case .board: return "rectangle.split.3x1"
        case .charts: return "chart.bar.xaxis"
        }
    }
}

struct GearItemData: Identifiable {
    let id = UUID()
    let title: String
    let room: String
    let value: String
    let warranty: String
    let serial: String
    let image: NSImage
    let isSelected: Bool
}

struct PlacePinData: Identifiable {
    let id = UUID()
    let name: String
    let neighborhood: String
    let category: String
    let note: String
    let coordinate: CLLocationCoordinate2D
    let relX: CGFloat
    let relY: CGFloat
    let isSelected: Bool
}

struct SubscriptionRowData: Identifiable {
    let id = UUID()
    let name: String
    let category: String
    let linkedLabel: String
    let renewalText: String
    let monthlyAmount: Double
    let annualAmount: Double
    let logo: NSImage?
    let urgent: Bool
}

struct MonthlySpendPoint: Identifiable {
    let id = UUID()
    let month: String
    let spend: Double
    let isCurrent: Bool
}

struct CategorySpendSlice: Identifiable {
    let id = UUID()
    let category: String
    let amount: Double
    let colorHex: String
}

let sfPlacesSample: [PlacePinData] = [
    PlacePinData(
        name: "Sightglass Coffee",
        neighborhood: "SoMa",
        category: "Roastery",
        note: "Owl's Howl espresso & sunny loft.",
        coordinate: CLLocationCoordinate2D(latitude: 37.7771, longitude: -122.4086),
        relX: 0.72, relY: 0.22, isSelected: false
    ),
    PlacePinData(
        name: "Tartine Manufactory",
        neighborhood: "Mission",
        category: "Bakery & Cafe",
        note: "Country loaf & warm morning bun.",
        coordinate: CLLocationCoordinate2D(latitude: 37.7614, longitude: -122.4118),
        relX: 0.62, relY: 0.56, isSelected: true
    ),
    PlacePinData(
        name: "Nopa",
        neighborhood: "Divisadero",
        category: "California Bistro",
        note: "Wood-fired dinner on Divisadero.",
        coordinate: CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4375),
        relX: 0.24, relY: 0.30, isSelected: false
    ),
    PlacePinData(
        name: "Arsicault Bakery",
        neighborhood: "Civic Center",
        category: "Patisserie",
        note: "Flaky butter & almond croissants.",
        coordinate: CLLocationCoordinate2D(latitude: 37.7785, longitude: -122.4145),
        relX: 0.52, relY: 0.24, isSelected: false
    ),
    PlacePinData(
        name: "Foreign Cinema",
        neighborhood: "Mission",
        category: "Courtyard Dining",
        note: "Courtyard film screening & dinner.",
        coordinate: CLLocationCoordinate2D(latitude: 37.7564, longitude: -122.4193),
        relX: 0.48, relY: 0.76, isSelected: false
    ),
    PlacePinData(
        name: "Bi-Rite Creamery",
        neighborhood: "Dolores Park",
        category: "Ice Cream",
        note: "Salted caramel scoops by the park.",
        coordinate: CLLocationCoordinate2D(latitude: 37.7616, longitude: -122.4256),
        relX: 0.31, relY: 0.60, isSelected: false
    )
]

let monthlySpendTrendSample: [MonthlySpendPoint] = [
    MonthlySpendPoint(month: "Jul", spend: 256, isCurrent: false),
    MonthlySpendPoint(month: "Aug", spend: 256, isCurrent: false),
    MonthlySpendPoint(month: "Sep", spend: 276, isCurrent: false),
    MonthlySpendPoint(month: "Oct", spend: 292, isCurrent: false),
    MonthlySpendPoint(month: "Nov", spend: 284, isCurrent: false),
    MonthlySpendPoint(month: "Dec", spend: 284, isCurrent: true)
]

let categorySpendSample: [CategorySpendSlice] = [
    CategorySpendSlice(category: "Fitness", amount: 165, colorHex: "#4F46E5"),
    CategorySpendSlice(category: "Work & Finance", amount: 73, colorHex: "#0EA5E9"),
    CategorySpendSlice(category: "Apple & Media", amount: 38, colorHex: "#0D9488"),
    CategorySpendSlice(category: "Security", amount: 8, colorHex: "#F59E0B")
]

func makeSubscriptionsSample(_ assets: KitAssets) -> [SubscriptionRowData] {
    [
        SubscriptionRowData(
            name: "Equinox",
            category: "Fitness",
            linkedLabel: "All-Club",
            renewalText: "In 4 days",
            monthlyAmount: 165.00,
            annualAmount: 1980.00,
            logo: assets.logoEquinox,
            urgent: true
        ),
        SubscriptionRowData(
            name: "HubSpot",
            category: "Work CRM",
            linkedLabel: "Client Brand Launch",
            renewalText: "In 9 days",
            monthlyAmount: 45.00,
            annualAmount: 540.00,
            logo: assets.logoHubSpot,
            urgent: false
        ),
        SubscriptionRowData(
            name: "Apple One",
            category: "Family & iCloud",
            linkedLabel: "Home & Gear",
            renewalText: "In 12 days",
            monthlyAmount: 38.00,
            annualAmount: 456.00,
            logo: assets.logoAppleOne,
            urgent: false
        ),
        SubscriptionRowData(
            name: "QuickBooks",
            category: "Accounting",
            linkedLabel: "Home Office Setup",
            renewalText: "In 18 days",
            monthlyAmount: 28.00,
            annualAmount: 336.00,
            logo: assets.logoQuickBooks,
            urgent: false
        ),
        SubscriptionRowData(
            name: "1Password",
            category: "Security",
            linkedLabel: "Private Vault",
            renewalText: "In 24 days",
            monthlyAmount: 8.00,
            annualAmount: 96.00,
            logo: nil,
            urgent: false
        )
    ]
}

func makeGearSample(_ assets: KitAssets, selectedTitle: String = "Linea Micra Espresso") -> [GearItemData] {
    [
        GearItemData(
            title: "Linea Micra Espresso",
            room: "Kitchen",
            value: "$3,900",
            warranty: "Active · 24 mo",
            serial: "LM-90482-US",
            image: assets.espresso,
            isSelected: selectedTitle == "Linea Micra Espresso"
        ),
        GearItemData(
            title: "Eames Lounge Chair",
            room: "Living Room",
            value: "$5,495",
            warranty: "Active · 5 yrs",
            serial: "HM-44109-OA",
            image: assets.chair,
            isSelected: selectedTitle == "Eames Lounge Chair"
        ),
        GearItemData(
            title: "Walnut Dining Table",
            room: "Dining Room",
            value: "$2,850",
            warranty: "Active · 3 yrs",
            serial: "WD-78120-CA",
            image: assets.walnutTable,
            isSelected: false
        ),
        GearItemData(
            title: "Belgian Linen Sofa",
            room: "Living Room",
            value: "$3,200",
            warranty: "Active · 5 yrs",
            serial: "BL-30914-SF",
            image: assets.linenSofa,
            isSelected: false
        ),
        GearItemData(
            title: "Travertine Coffee Table",
            room: "Living Room",
            value: "$1,395",
            warranty: "Active · 2 yrs",
            serial: "TR-19204-IT",
            image: assets.travertineTable,
            isSelected: false
        ),
        GearItemData(
            title: "Brass Desk Lamp",
            room: "Home Office",
            value: "$480",
            warranty: "Active · 2 yrs",
            serial: "BD-60511-NY",
            image: assets.brassLamp,
            isSelected: false
        )
    ]
}

// MARK: - Minimalist Editorial Slide Stage

struct EditorialSlideStage<DeviceContent: View>: View {
    let theme: SlideTheme
    let eyebrow: String
    let headline: String
    let eyebrowSize: CGFloat
    let headlineSize: CGFloat
    let topMargin: CGFloat
    let headlineToDeviceSpacing: CGFloat
    @ViewBuilder var device: () -> DeviceContent

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(
                colors: [theme.canvasTop, theme.canvasBottom],
                startPoint: .top,
                endPoint: .bottom
            )

            if theme.isDark {
                RadialGradient(
                    colors: [Color(hex: "#0EA5E9").opacity(0.11), Color.clear],
                    center: UnitPoint(x: 0.5, y: 0.42),
                    startRadius: 20,
                    endRadius: 620
                )
            } else {
                RadialGradient(
                    colors: [Color.white.opacity(0.75), Color.clear],
                    center: UnitPoint(x: 0.5, y: 0.16),
                    startRadius: 10,
                    endRadius: 560
                )
            }

            VStack(spacing: 0) {
                VStack(spacing: 7) {
                    Text(eyebrow)
                        .font(.system(size: eyebrowSize, weight: .bold, design: .default))
                        .tracking(1.7)
                        .foregroundStyle(theme.eyebrow)

                    Text(headline)
                        .font(.system(size: headlineSize, weight: .bold, design: .default))
                        .tracking(-0.7)
                        .multilineTextAlignment(.center)
                        .lineSpacing(2)
                        .foregroundStyle(theme.headline)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, topMargin)
                .padding(.horizontal, 22)

                Spacer(minLength: headlineToDeviceSpacing)
                    .frame(height: headlineToDeviceSpacing)

                device()

                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - Precision Hardware & Liquid Glass Window Frames

/// Elevated macOS Liquid Glass Window: Exact 1168 x 676 pt, 16pt continuous corners, specular border, studio shadow.
struct MacLiquidGlassWindow<Content: View>: View {
    let theme: SlideTheme
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .frame(width: 1168, height: 676)
            .background(theme.windowBg)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(theme.specularBorder, lineWidth: 0.75)
            )
            .shadow(
                color: Color.black.opacity(theme.isDark ? 0.55 : 0.12),
                radius: 34,
                x: 0,
                y: 20
            )
            .shadow(
                color: Color.black.opacity(theme.isDark ? 0.35 : 0.05),
                radius: 8,
                x: 0,
                y: 4
            )
    }
}

/// iPhone 18 Pro Max Precision Titanium Frame: Exact 348 x 742 pt outer, 48pt screen corners, 98 x 28 pt Dynamic Island, bottom 4-tab glass capsule.
struct IPhone18ProMaxBezel<ScreenContent: View>: View {
    let theme: SlideTheme
    let activeTab: String
    @ViewBuilder var screenContent: () -> ScreenContent

    private let outerW: CGFloat = 348
    private let outerH: CGFloat = 742
    private let screenInset: CGFloat = 10
    private var screenW: CGFloat { outerW - screenInset * 2 } // 328
    private var screenH: CGFloat { outerH - screenInset * 2 } // 722

    var body: some View {
        ZStack {
            // Subtle side titanium buttons
            HStack {
                VStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color(hex: "#94A3B8"))
                        .frame(width: 2.5, height: 22)
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color(hex: "#94A3B8"))
                        .frame(width: 2.5, height: 42)
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color(hex: "#94A3B8"))
                        .frame(width: 2.5, height: 42)
                }
                .offset(x: -1.5, y: -115)

                Spacer()

                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color(hex: "#94A3B8"))
                    .frame(width: 2.5, height: 64)
                    .offset(x: 1.5, y: -95)
            }
            .frame(width: outerW + 3, height: outerH)

            // Outer brushed titanium rim
            RoundedRectangle(cornerRadius: 56, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: theme.isDark
                            ? [Color(hex: "#475569"), Color(hex: "#1E293B"), Color(hex: "#334155")]
                            : [Color(hex: "#CBD5E1"), Color(hex: "#64748B"), Color(hex: "#94A3B8")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: outerW, height: outerH)
                .shadow(
                    color: Color.black.opacity(theme.isDark ? 0.58 : 0.16),
                    radius: 30,
                    x: 0,
                    y: 18
                )
                .shadow(
                    color: Color.black.opacity(theme.isDark ? 0.35 : 0.06),
                    radius: 7,
                    x: 0,
                    y: 3
                )

            // Inner black OLED display border
            RoundedRectangle(cornerRadius: 53.5, style: .continuous)
                .fill(Color(hex: "#050608"))
                .frame(width: outerW - 5, height: outerH - 5)

            // Active Display (328 x 722 pt, continuous 48pt corners)
            ZStack(alignment: .top) {
                (theme.isDark ? Color(hex: "#0D111A") : Color(hex: "#F6F8FC"))

                VStack(spacing: 0) {
                    // Status Bar flanking Dynamic Island (98 x 28 pt) with zero overlap
                    ZStack {
                        HStack(spacing: 0) {
                            Text("9:41")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(theme.primaryText)
                                .padding(.leading, 32)
                                .frame(width: (screenW - 98) / 2, alignment: .leading)

                            Spacer(minLength: 98)
                                .frame(width: 98)

                            HStack(spacing: 4.5) {
                                Image(systemName: "cellularbars")
                                    .font(.system(size: 10.5, weight: .semibold))
                                Image(systemName: theme.isDark ? "shield.lefthalf.filled" : "wifi")
                                    .font(.system(size: 10.5, weight: .semibold))
                                Image(systemName: "battery.100")
                                    .font(.system(size: 12, weight: .regular))
                            }
                            .foregroundStyle(theme.primaryText)
                            .padding(.trailing, 28)
                            .frame(width: (screenW - 98) / 2, alignment: .trailing)
                        }
                        .frame(width: screenW)

                        // Dynamic Island pill: exact 98 x 28 pt
                        ZStack(alignment: .trailing) {
                            Capsule(style: .continuous)
                                .fill(Color.black)
                                .frame(width: 98, height: 28)
                            Circle()
                                .fill(Color(hex: "#111827"))
                                .frame(width: 9, height: 9)
                                .overlay(
                                    Circle()
                                        .fill(Color(hex: "#38BDF8").opacity(0.35))
                                        .frame(width: 3.5, height: 3.5)
                                        .offset(x: -1, y: -1)
                                )
                                .padding(.trailing, 10)
                        }
                    }
                    .frame(width: screenW, height: 46)

                    // Main Screen UI
                    screenContent()
                        .frame(width: screenW, height: screenH - 46 - 68, alignment: .top)
                        .clipped()

                    // Bottom 4-Tab Liquid Glass Capsule + Home Indicator
                    VStack(spacing: 6) {
                        HStack(spacing: 4) {
                            IPhoneTabPillItem(icon: "square.grid.2x2.fill", label: "Collections", isActive: activeTab == "Collections", theme: theme)
                            IPhoneTabPillItem(icon: "pin.fill", label: "Pinned", isActive: activeTab == "Pinned", theme: theme)
                            IPhoneTabPillItem(icon: "qrcode", label: "Sync", isActive: activeTab == "Sync", theme: theme)
                            IPhoneTabPillItem(icon: "gearshape.fill", label: "Settings", isActive: activeTab == "Settings", theme: theme)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(theme.isDark ? Color(hex: "#1A2233").opacity(0.96) : Color.white.opacity(0.95))
                                .shadow(color: Color.black.opacity(theme.isDark ? 0.35 : 0.08), radius: 10, y: 3)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(theme.specularBorder, lineWidth: 0.6)
                        )
                        .padding(.horizontal, 14)

                        Capsule(style: .continuous)
                            .fill(theme.primaryText.opacity(0.28))
                            .frame(width: 108, height: 4)
                    }
                    .frame(width: screenW, height: 68)
                }
            }
            .frame(width: screenW, height: screenH)
            .clipShape(RoundedRectangle(cornerRadius: 48, style: .continuous))
        }
        .frame(width: outerW, height: outerH)
    }
}

struct IPhoneTabPillItem: View {
    let icon: String
    let label: String
    let isActive: Bool
    let theme: SlideTheme

    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: icon)
                .font(.system(size: 12.5, weight: .semibold))
            Text(label)
                .font(.system(size: 9.5, weight: isActive ? .semibold : .medium))
                .lineLimit(1)
        }
        .foregroundStyle(isActive ? theme.accent : theme.secondaryText)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .background(
            Capsule(style: .continuous)
                .fill(isActive ? theme.accent.opacity(theme.isDark ? 0.18 : 0.11) : Color.clear)
        )
    }
}

/// iPad Pro 13" Landscape Hardware Frame: Exact 1124 x 812 pt outer, uniform display bezel, 22pt continuous screen corners, 9:41 AM status bar.
struct IPadPro13LandscapeBezel<ScreenContent: View>: View {
    let theme: SlideTheme
    @ViewBuilder var screenContent: () -> ScreenContent

    private let outerW: CGFloat = 1124
    private let outerH: CGFloat = 812
    private let bezelInset: CGFloat = 16
    private var screenW: CGFloat { outerW - bezelInset * 2 } // 1092
    private var screenH: CGFloat { outerH - bezelInset * 2 } // 780

    var body: some View {
        ZStack {
            // Sleek thin metallic rim
            RoundedRectangle(cornerRadius: 36, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: theme.isDark
                            ? [Color(hex: "#475569"), Color(hex: "#1E293B"), Color(hex: "#334155")]
                            : [Color(hex: "#CBD5E1"), Color(hex: "#64748B"), Color(hex: "#94A3B8")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: outerW, height: outerH)
                .shadow(
                    color: Color.black.opacity(theme.isDark ? 0.58 : 0.15),
                    radius: 34,
                    x: 0,
                    y: 20
                )
                .shadow(
                    color: Color.black.opacity(theme.isDark ? 0.35 : 0.05),
                    radius: 8,
                    x: 0,
                    y: 4
                )

            // Uniform thin black display border
            RoundedRectangle(cornerRadius: 33.5, style: .continuous)
                .fill(Color(hex: "#06080C"))
                .frame(width: outerW - 5, height: outerH - 5)

            // Active Display (1092 x 780 pt, continuous 22pt corners)
            VStack(spacing: 0) {
                // iPadOS 9:41 AM Status Bar
                HStack {
                    HStack(spacing: 8) {
                        Text("9:41 AM")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text("Fri Dec 18")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(theme.secondaryText)
                    }
                    Spacer()
                    HStack(spacing: 6) {
                        if theme.isDark {
                            Label("Offline Mode", systemImage: "shield.lefthalf.filled")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(Color(hex: "#34D399"))
                        } else {
                            Image(systemName: "wifi")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        Text("100%")
                            .font(.system(size: 11, weight: .medium))
                        Image(systemName: "battery.100")
                            .font(.system(size: 12.5, weight: .regular))
                    }
                }
                .foregroundStyle(theme.primaryText)
                .padding(.horizontal, 18)
                .frame(width: screenW, height: 26)
                .background(theme.windowBg)

                Divider().overlay(theme.hairline)

                screenContent()
                    .frame(width: screenW, height: screenH - 27)
                    .clipped()
            }
            .frame(width: screenW, height: screenH)
            .background(theme.windowBg)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .frame(width: outerW, height: outerH)
    }
}

// MARK: - Shared UI Building Blocks (Sidebar, View Switcher, Badges, Vector Apple Maps, Swift Charts)

struct CollectionIconBadge: View {
    let collection: CollectionKey
    var size: CGFloat = 24

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(collection.color.gradient)
                .frame(width: size, height: size)
            Image(systemName: collection.icon)
                .font(.system(size: size * 0.50, weight: .semibold))
                .foregroundStyle(.white)
        }
    }
}

struct SubscriptionLogoAvatar: View {
    let row: SubscriptionRowData
    var size: CGFloat = 30
    let theme: SlideTheme

    var body: some View {
        Group {
            if let img = row.logo {
                Image(nsImage: img)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .background(Color.white)
            } else {
                ZStack {
                    Color(hex: "#0572EC")
                    Image(systemName: "key.radiowaves.forward.fill")
                        .font(.system(size: size * 0.48, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(width: size, height: size)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .strokeBorder(theme.hairline, lineWidth: 0.6)
        )
    }
}

struct ThreeColumnSidebar: View {
    let isMac: Bool
    let selected: CollectionKey?
    let syncSelected: Bool
    let theme: SlideTheme
    let appIcon: NSImage
    var width: CGFloat = 212

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header / Traffic lights on Mac or Split toggle on iPad
            if isMac {
                HStack(spacing: 8) {
                    Circle().fill(Color(hex: "#FF5F57")).frame(width: 11, height: 11)
                    Circle().fill(Color(hex: "#FEBC2E")).frame(width: 11, height: 11)
                    Circle().fill(Color(hex: "#28C840")).frame(width: 11, height: 11)
                    Spacer()
                    HStack(spacing: 4) {
                        Circle().fill(Color(hex: "#10B981")).frame(width: 6, height: 6)
                        Text("Offline")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(theme.secondaryText)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(theme.subtleFill))
                }
                .padding(.horizontal, 14)
                .padding(.top, 14)
                .padding(.bottom, 12)
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.accent)
                    Text("Curio")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(theme.primaryText)
                    Spacer()
                    HStack(spacing: 4) {
                        Circle().fill(Color(hex: "#10B981")).frame(width: 6, height: 6)
                        Text("Offline")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(theme.secondaryText)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(theme.subtleFill))
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 10)
            }

            // Search bar
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.mutedText)
                Text("Search 52 items")
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(theme.mutedText)
                Spacer()
                if isMac {
                    Text("⌘F")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(theme.mutedText)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6.5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(theme.isDark ? Color.white.opacity(0.06) : Color.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(theme.hairline, lineWidth: 0.6)
            )
            .padding(.horizontal, 12)
            .padding(.bottom, 14)

            // Collections Section
            Text("COLLECTIONS")
                .font(.system(size: 10, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(theme.mutedText)
                .padding(.horizontal, 16)
                .padding(.bottom, 6)

            VStack(spacing: 3) {
                ForEach(CollectionKey.allCases) { col in
                    let isActive = (!syncSelected && selected == col)
                    HStack(spacing: 9) {
                        CollectionIconBadge(collection: col, size: 22)
                        Text(col.rawValue)
                            .font(.system(size: 12.5, weight: isActive ? .semibold : .medium))
                            .foregroundStyle(isActive ? theme.primaryText : theme.secondaryText)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        if col == .privateVault {
                            Image(systemName: theme.isDark ? "lock.open.fill" : "lock.fill")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(theme.isDark ? Color(hex: "#38BDF8") : theme.mutedText)
                        }
                        Text(col.shortCount)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(isActive ? theme.accent : theme.mutedText)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6.5)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(isActive ? (theme.isDark ? Color.white.opacity(0.10) : Color.white) : Color.clear)
                            .shadow(color: isActive ? Color.black.opacity(0.04) : .clear, radius: 3, y: 1)
                    )
                }
            }
            .padding(.horizontal, 8)

            // Pinned Section
            Text("PINNED")
                .font(.system(size: 10, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(theme.mutedText)
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 6)

            VStack(spacing: 2) {
                SidebarPinnedRow(icon: "pin.fill", color: Color(hex: "#0D9488"), title: "Linea Micra Espresso", theme: theme)
                SidebarPinnedRow(icon: "pin.fill", color: Color(hex: "#16A34A"), title: "Kitchen Refresh", theme: theme)
                SidebarPinnedRow(icon: "pin.fill", color: Color(hex: "#F97316"), title: "Tartine Manufactory", theme: theme)
            }
            .padding(.horizontal, 8)

            Spacer()

            // Device Sync & Local SQLite Footer
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "qrcode")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(syncSelected ? .white : theme.accent)
                        .frame(width: 22, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(syncSelected ? theme.accent : theme.accent.opacity(0.14))
                        )
                    VStack(alignment: .leading, spacing: 1) {
                        Text("QR Device Sync")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(theme.primaryText)
                        Text("3 devices paired")
                            .font(.system(size: 10, weight: .regular))
                            .foregroundStyle(theme.mutedText)
                    }
                    Spacer()
                }
                .padding(8)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(syncSelected ? theme.accent.opacity(0.14) : theme.subtleFill)
                )

                HStack(spacing: 7) {
                    Image(nsImage: appIcon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 18, height: 18)
                        .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                    Text("Local SQLite · 52 items")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(theme.mutedText)
                    Spacer()
                }
                .padding(.horizontal, 4)
            }
            .padding(12)
        }
        .frame(width: width)
        .background(theme.sidebarBg)
    }
}

struct SidebarPinnedRow: View {
    let icon: String
    let color: Color
    let title: String
    let theme: SlideTheme

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 16)
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(theme.secondaryText)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
    }
}

struct SixViewSegmentedBar: View {
    let active: InlineViewTab
    let theme: SlideTheme
    var compact: Bool = false

    var body: some View {
        HStack(spacing: compact ? 2 : 3) {
            ForEach(InlineViewTab.allCases) { tab in
                let isSelected = (tab == active)
                HStack(spacing: compact ? 3 : 4.5) {
                    if !compact {
                        Image(systemName: tab.icon)
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    Text(tab.rawValue)
                        .font(.system(size: compact ? 10.5 : 11, weight: isSelected ? .semibold : .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(isSelected ? (theme.isDark ? Color(hex: "#0B0E14") : .white) : theme.secondaryText)
                .padding(.horizontal, compact ? 8 : 9)
                .padding(.vertical, compact ? 4.5 : 5)
                .background(
                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                        .fill(isSelected ? theme.accent : Color.clear)
                )
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(theme.subtleFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(theme.hairline, lineWidth: 0.6)
        )
        .fixedSize(horizontal: true, vertical: false)
    }
}

// MARK: - Crisp Vector-Styled Interactive Apple Maps Canvas

struct AppleMapsPlacesCanvas: View {
    let places: [PlacePinData]
    let theme: SlideTheme
    var compact: Bool = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack(alignment: .topLeading) {
                // Vector cartography background (Apple Maps warm San Francisco palette)
                Canvas { ctx, size in
                    let rect = CGRect(origin: .zero, size: size)
                    ctx.fill(Path(rect), with: .color(Color(hex: "#F3F1EA")))

                    // Subtle neighborhood blocks
                    let park1 = Path(roundedRect: CGRect(x: size.width * 0.14, y: size.height * 0.50, width: size.width * 0.22, height: size.height * 0.28), cornerRadius: 12)
                    ctx.fill(park1, with: .color(Color(hex: "#D7EED2")))

                    let park2 = Path(roundedRect: CGRect(x: size.width * 0.10, y: size.height * 0.12, width: size.width * 0.15, height: size.height * 0.16), cornerRadius: 10)
                    ctx.fill(park2, with: .color(Color(hex: "#DDEFD8")))

                    // SF Bay / Mission Channel corner water
                    var water = Path()
                    water.move(to: CGPoint(x: size.width * 0.84, y: 0))
                    water.addLine(to: CGPoint(x: size.width, y: 0))
                    water.addLine(to: CGPoint(x: size.width, y: size.height * 0.34))
                    water.addQuadCurve(
                        to: CGPoint(x: size.width * 0.84, y: 0),
                        control: CGPoint(x: size.width * 0.88, y: size.height * 0.20)
                    )
                    ctx.fill(water, with: .color(Color(hex: "#CBE3F8")))

                    // Subtle 3D building footprints
                    let footprints: [CGRect] = [
                        CGRect(x: 0.39, y: 0.33, width: 0.08, height: 0.07),
                        CGRect(x: 0.50, y: 0.33, width: 0.09, height: 0.07),
                        CGRect(x: 0.64, y: 0.33, width: 0.11, height: 0.08),
                        CGRect(x: 0.40, y: 0.46, width: 0.09, height: 0.09),
                        CGRect(x: 0.53, y: 0.46, width: 0.07, height: 0.09),
                        CGRect(x: 0.66, y: 0.48, width: 0.12, height: 0.10),
                        CGRect(x: 0.54, y: 0.64, width: 0.09, height: 0.08),
                        CGRect(x: 0.66, y: 0.64, width: 0.11, height: 0.09)
                    ]
                    for fp in footprints {
                        let r = CGRect(
                            x: fp.origin.x * size.width,
                            y: fp.origin.y * size.height,
                            width: fp.size.width * size.width,
                            height: fp.size.height * size.height
                        )
                        ctx.fill(Path(roundedRect: r, cornerRadius: 4), with: .color(Color(hex: "#E8E4DA")))
                    }

                    // Street grid lines
                    let hRows: [CGFloat] = [0.18, 0.30, 0.43, 0.58, 0.73, 0.87]
                    let vCols: [CGFloat] = [0.18, 0.36, 0.51, 0.63, 0.78]

                    for ry in hRows {
                        var p = Path()
                        p.move(to: CGPoint(x: 0, y: size.height * ry))
                        p.addLine(to: CGPoint(x: size.width, y: size.height * ry))
                        ctx.stroke(p, with: .color(Color.white), lineWidth: ry == 0.43 ? 7 : 4.5)
                    }
                    for cx in vCols {
                        var p = Path()
                        p.move(to: CGPoint(x: size.width * cx, y: 0))
                        p.addLine(to: CGPoint(x: size.width * cx, y: size.height))
                        ctx.stroke(p, with: .color(Color.white), lineWidth: cx == 0.51 ? 7.5 : 4.5)
                    }

                    // Market St / Arterial warm highway ribbon
                    var arterial = Path()
                    arterial.move(to: CGPoint(x: 0, y: size.height * 0.46))
                    arterial.addLine(to: CGPoint(x: size.width * 0.86, y: size.height * 0.04))
                    ctx.stroke(arterial, with: .color(Color(hex: "#FDE68A")), lineWidth: 6.5)
                    ctx.stroke(arterial, with: .color(Color(hex: "#F59E0B").opacity(0.30)), lineWidth: 1.0)
                }

                // Subtle street & park labels
                Text("DOLORES PARK")
                    .font(.system(size: compact ? 8 : 9, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(Color(hex: "#3F7A4D").opacity(0.85))
                    .position(x: w * 0.25, y: h * 0.66)

                Text("VALENCIA ST")
                    .font(.system(size: compact ? 7.5 : 8.5, weight: .semibold))
                    .tracking(0.7)
                    .foregroundStyle(Color(hex: "#78716C"))
                    .position(x: w * 0.51, y: h * 0.84)

                // Top floating neighborhood filter pills
                HStack(spacing: 6) {
                    MapFilterChip(title: "All 18 Places", active: true)
                    MapFilterChip(title: "Mission", active: false)
                    MapFilterChip(title: "SoMa", active: false)
                    if !compact {
                        MapFilterChip(title: "Divisadero", active: false)
                        MapFilterChip(title: "★★★★★ Only", active: false)
                    }
                }
                .padding(10)

                // Map Pins
                ForEach(places) { place in
                    if !(compact && place.name == "Arsicault Bakery") {
                        VStack(spacing: 3) {
                            HStack(spacing: 4) {
                                Image(systemName: place.isSelected ? "cup.and.saucer.fill" : "mappin")
                                    .font(.system(size: place.isSelected ? 10 : 9, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: place.isSelected ? 20 : 17, height: place.isSelected ? 20 : 17)
                                    .background(
                                        Circle().fill(place.isSelected ? Color(hex: "#EA580C") : Color(hex: "#F97316"))
                                    )

                                Text(place.name)
                                    .font(.system(size: compact ? 9.5 : 10.5, weight: .semibold))
                                    .foregroundStyle(Color(hex: "#0F172A"))
                                    .lineLimit(1)
                            }
                            .padding(.leading, 4)
                            .padding(.trailing, 8)
                            .padding(.vertical, 3.5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(Color.white.opacity(0.96))
                                    .shadow(color: Color.black.opacity(0.14), radius: 6, y: 2)
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(place.isSelected ? Color(hex: "#EA580C") : Color.black.opacity(0.08), lineWidth: place.isSelected ? 1.4 : 0.6)
                            )

                            Circle()
                                .fill(Color(hex: "#EA580C"))
                                .frame(width: 5, height: 5)
                        }
                        .position(x: w * place.relX, y: h * place.relY)
                    }
                }

                // Bottom-left Apple Maps watermark & Bottom-right map controls
                VStack {
                    Spacer()
                    HStack(alignment: .bottom) {
                        Text(" Maps")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color(hex: "#334155").opacity(0.85))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.white.opacity(0.82)))

                        Spacer()

                        if !compact, let featured = places.first(where: { $0.isSelected }) {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(featured.name)
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(Color(hex: "#0F172A"))
                                        Text(featured.neighborhood)
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .foregroundStyle(Color(hex: "#C2410C"))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Capsule().fill(Color(hex: "#FFEDD5")))
                                    }
                                    Text("★★★★★ · \(featured.note)")
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundStyle(Color(hex: "#475569"))
                                        .lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(Color.white.opacity(0.96))
                                    .shadow(color: Color.black.opacity(0.12), radius: 10, y: 4)
                            )
                        }
                    }
                    .padding(10)
                }
            }
        }
    }
}

struct MapFilterChip: View {
    let title: String
    let active: Bool

    var body: some View {
        Text(title)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(active ? .white : Color(hex: "#1E293B"))
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(
                Capsule(style: .continuous)
                    .fill(active ? Color(hex: "#EA580C") : Color.white.opacity(0.92))
                    .shadow(color: Color.black.opacity(0.08), radius: 4, y: 1)
            )
    }
}

// MARK: - Native Swift Charts Components (Slide 05)

struct MonthlySpendBarChartCard: View {
    let theme: SlideTheme
    var chartHeight: CGFloat = 132

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Monthly Burn Trend")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(theme.primaryText)
                    Text("Last 6 months · Live Summary Rollup")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(theme.mutedText)
                }
                Spacer()
                Text("$284.00/mo")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: "#4F46E5"))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(Color(hex: "#EEF2FF")))
            }

            Chart(monthlySpendTrendSample) { pt in
                BarMark(
                    x: .value("Month", pt.month),
                    y: .value("Spend", pt.spend),
                    width: .fixed(22)
                )
                .cornerRadius(5)
                .foregroundStyle(
                    pt.isCurrent
                        ? Color(hex: "#4F46E5").gradient
                        : Color(hex: "#93C5FD").gradient
                )

                RuleMark(y: .value("Target", 300))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(Color(hex: "#10B981"))
            }
            .chartYScale(domain: 0...340)
            .chartYAxis {
                AxisMarks(values: [0, 150, 300]) { val in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(Color.black.opacity(0.07))
                    AxisValueLabel {
                        if let v = val.as(Int.self) {
                            Text("$\(v)")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(Color(hex: "#64748B"))
                        }
                    }
                }
            }
            .chartXAxis {
                AxisMarks { val in
                    AxisValueLabel {
                        if let s = val.as(String.self) {
                            Text(s)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color(hex: "#475569"))
                        }
                    }
                }
            }
            .frame(height: chartHeight)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(theme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(theme.hairline, lineWidth: 0.7)
        )
    }
}

struct CategorySpendDonutChartCard: View {
    let theme: SlideTheme
    var chartSize: CGFloat = 124

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Spend by Category")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(theme.primaryText)
                    Text("Annualized: $3,408/yr")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(theme.mutedText)
                }
                Spacer()
                Text("5 items")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(theme.secondaryText)
            }

            HStack(spacing: 16) {
                ZStack {
                    Chart(categorySpendSample) { slice in
                        SectorMark(
                            angle: .value("Spend", slice.amount),
                            innerRadius: .ratio(0.62),
                            angularInset: 2
                        )
                        .cornerRadius(4)
                        .foregroundStyle(Color(hex: slice.colorHex))
                    }
                    .chartLegend(.hidden)
                    .frame(width: chartSize, height: chartSize)

                    VStack(spacing: 1) {
                        Text("$284")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(theme.primaryText)
                        Text("per mo")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(theme.mutedText)
                    }
                }

                VStack(alignment: .leading, spacing: 7) {
                    ForEach(categorySpendSample) { slice in
                        HStack(spacing: 7) {
                            Circle()
                                .fill(Color(hex: slice.colorHex))
                                .frame(width: 8, height: 8)
                            Text(slice.category)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(theme.secondaryText)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text("$\(Int(slice.amount))")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(theme.primaryText)
                        }
                    }
                }
            }
            .padding(.top, 4)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(theme.cardBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(theme.hairline, lineWidth: 0.7)
        )
    }
}

// MARK: - MAC WORKSPACE SLIDES (1168 x 676 pt Window)

/// Mac Slide 01: Home & Gear 3-column workspace with Gallery & Inspector
struct MacWorkspace01HomeGear: View {
    let assets: KitAssets
    let theme = SlideTheme(isDark: false)

    var body: some View {
        let gear = makeGearSample(assets)
        HStack(spacing: 0) {
            ThreeColumnSidebar(isMac: true, selected: .homeGear, syncSelected: false, theme: theme, appIcon: assets.appIcon, width: 212)

            Rectangle().fill(theme.hairline).frame(width: 1)

            // Center Gallery (585 pt)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    HStack(spacing: 9) {
                        CollectionIconBadge(collection: .homeGear, size: 26)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Home & Gear")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(theme.primaryText)
                            Text("14 items · Total Insured Value $24,680")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(theme.mutedText)
                        }
                    }
                    Spacer()
                    SixViewSegmentedBar(active: .gallery, theme: theme, compact: true)
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(gear) { item in
                        VStack(alignment: .leading, spacing: 8) {
                            Image(nsImage: item.image)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFill()
                                .frame(width: 166, height: 184)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title)
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(theme.primaryText)
                                    .lineLimit(1)
                                HStack {
                                    Text(item.room)
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(Color(hex: "#0F766E"))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(Color(hex: "#CCFBF1")))
                                    Spacer()
                                    Text(item.value)
                                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                                        .foregroundStyle(theme.primaryText)
                                }
                            }
                        }
                        .padding(9)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.white)
                                .shadow(color: Color.black.opacity(0.04), radius: 5, y: 2)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(item.isSelected ? theme.accent : theme.hairline, lineWidth: item.isSelected ? 1.8 : 0.7)
                        )
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(width: 585)
            .background(Color(hex: "#F8FAFC"))

            Rectangle().fill(theme.hairline).frame(width: 1)

            // Right Detail Inspector (369 pt)
            GearDetailInspectorPane(assets: assets, theme: theme, width: 369)
        }
    }
}

struct GearDetailInspectorPane: View {
    let assets: KitAssets
    let theme: SlideTheme
    let width: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("ITEM INSPECTOR")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(theme.mutedText)
                Spacer()
                Label("Pinned", systemImage: "pin.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color(hex: "#0D9488"))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color(hex: "#CCFBF1")))
            }

            Image(nsImage: assets.espresso)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: width - 32, height: 196)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(theme.hairline, lineWidth: 0.7)
                )

            VStack(alignment: .leading, spacing: 4) {
                Text("Linea Micra Espresso Machine")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(theme.primaryText)
                Text("La Marzocco · Stainless Steel & Walnut")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.secondaryText)
            }

            VStack(spacing: 8) {
                InspectorFieldRow(label: "Room", value: "Kitchen", pillHex: "#CCFBF1", pillTextHex: "#0F766E", theme: theme)
                InspectorFieldRow(label: "Value", value: "$3,900.00", theme: theme)
                InspectorFieldRow(label: "Purchase Date", value: "Oct 14, 2025", theme: theme)
                InspectorFieldRow(label: "Warranty Status", value: "Active · 24 Months", pillHex: "#DCFCE7", pillTextHex: "#15803D", theme: theme)
                InspectorFieldRow(label: "Serial / Barcode", value: "LM-90482-US", mono: true, theme: theme)
                InspectorFieldRow(label: "Linked Project", value: "↗ Kitchen Refresh", pillHex: "#E0F2FE", pillTextHex: "#0369A1", theme: theme)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(theme.hairline, lineWidth: 0.7))

            VStack(alignment: .leading, spacing: 4) {
                Text("RECEIPT & NOTES")
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(0.7)
                    .foregroundStyle(theme.mutedText)
                Text("Includes plumb-in kit, walnut paddle upgrade, and PDF invoice stored locally.")
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.subtleFill))

            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(width: width)
        .background(theme.inspectorBg)
    }
}

struct InspectorFieldRow: View {
    let label: String
    let value: String
    var pillHex: String? = nil
    var pillTextHex: String? = nil
    var mono: Bool = false
    let theme: SlideTheme

    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(theme.mutedText)
            Spacer()
            if let bg = pillHex, let fg = pillTextHex {
                Text(value)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color(hex: fg))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(Color(hex: bg)))
            } else {
                Text(value)
                    .font(.system(size: 11.5, weight: .semibold, design: mono ? .monospaced : .default))
                    .foregroundStyle(theme.primaryText)
            }
        }
    }
}

/// Mac Slide 02: Six Inline Views — Favorite Places with Apple Maps + Place Cards
struct MacWorkspace02SixViewsMaps: View {
    let assets: KitAssets
    let theme = SlideTheme(isDark: false)

    var body: some View {
        HStack(spacing: 0) {
            ThreeColumnSidebar(isMac: true, selected: .favoritePlaces, syncSelected: false, theme: theme, appIcon: assets.appIcon, width: 212)
            Rectangle().fill(theme.hairline).frame(width: 1)

            VStack(spacing: 0) {
                // Prominent 6-view toolbar
                HStack {
                    HStack(spacing: 9) {
                        CollectionIconBadge(collection: .favoritePlaces, size: 26)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Favorite Places")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(theme.primaryText)
                            Text("18 items · San Francisco Neighborhood Guide")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(theme.mutedText)
                        }
                    }
                    Spacer()
                    SixViewSegmentedBar(active: .map, theme: theme, compact: false)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 13)
                .background(Color.white)

                Rectangle().fill(theme.hairline).frame(height: 1)

                HStack(spacing: 0) {
                    // Interactive Apple Maps Canvas (615 pt)
                    AppleMapsPlacesCanvas(places: sfPlacesSample, theme: theme, compact: false)
                        .frame(width: 615)

                    Rectangle().fill(theme.hairline).frame(width: 1)

                    // Right Place Cards & Notes Column (339 pt)
                    VStack(alignment: .leading, spacing: 9) {
                        Text("SAVED PLACES · 18 ITEMS")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(theme.mutedText)
                            .padding(.top, 4)

                        ForEach(sfPlacesSample) { place in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(place.name)
                                        .font(.system(size: 12.5, weight: .bold))
                                        .foregroundStyle(theme.primaryText)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(place.neighborhood)
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(Color(hex: "#C2410C"))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(Color(hex: "#FFEDD5")))
                                }
                                HStack(spacing: 6) {
                                    Text("★★★★★")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(Color(hex: "#F59E0B"))
                                    Text("·")
                                        .foregroundStyle(theme.mutedText)
                                    Text(place.category)
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(theme.secondaryText)
                                }
                                Text(place.note)
                                    .font(.system(size: 10.5, weight: .regular))
                                    .foregroundStyle(theme.mutedText)
                                    .lineLimit(1)
                            }
                            .padding(10)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color.white)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(place.isSelected ? Color(hex: "#EA580C") : theme.hairline, lineWidth: place.isSelected ? 1.6 : 0.7)
                            )
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .frame(width: 339)
                    .background(theme.inspectorBg)
                }
            }
        }
    }
}

/// Mac Slide 03: 25 Custom Field Types & Conditional Visibility
struct MacWorkspace03CustomFields: View {
    let assets: KitAssets
    let theme = SlideTheme(isDark: false)

    private let fieldCategories: [(String, [(String, String, String)])] = [
        ("TEXT & MEDIA", [
            ("textformat", "Text", "#0284C7"),
            ("doc.richtext", "Rich / Long Text", "#0284C7"),
            ("photo.fill", "Image", "#0D9488"),
            ("chevron.left.forwardslash.chevron.right", "Code Block", "#475569")
        ]),
        ("NUMBERS & DATES", [
            ("dollarsign.circle.fill", "Currency", "#16A34A"),
            ("number", "Decimal Number", "#16A34A"),
            ("calendar", "Date", "#EA580C"),
            ("timer", "Duration / Time Unit", "#EA580C")
        ]),
        ("CHOICES & RATINGS", [
            ("tag.fill", "Single-Select", "#7C3AED"),
            ("checklist", "Multi-Select", "#7C3AED"),
            ("checkmark.square.fill", "Checkbox", "#0071E3"),
            ("star.fill", "Rating", "#F59E0B"),
            ("paintpalette.fill", "Color Swatch", "#EC4899")
        ]),
        ("PLACES, LINKS & FORMULAS", [
            ("mappin.and.ellipse", "Address / Map", "#F97316"),
            ("link", "URL / Link", "#0284C7"),
            ("arrow.triangle.branch", "Linked Item", "#16A34A"),
            ("function", "Formula (62 fn)", "#4F46E5"),
            ("sum", "Summary Rollup", "#4F46E5"),
            ("square.stack.3d.up.fill", "Repeating Group", "#0D9488"),
            ("key.fill", "Encrypted Password", "#E11D48")
        ])
    ]

    var body: some View {
        HStack(spacing: 0) {
            ThreeColumnSidebar(isMac: true, selected: .homeGear, syncSelected: false, theme: theme, appIcon: assets.appIcon, width: 212)
            Rectangle().fill(theme.hairline).frame(width: 1)

            // Center: Structured Item Editor (515 pt)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    CollectionIconBadge(collection: .homeGear, size: 24)
                    Text("Home & Gear · Field Structure")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(theme.primaryText)
                    Spacer()
                    Text("14 items")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(theme.mutedText)
                }

                HStack(spacing: 14) {
                    Image(nsImage: assets.chair)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                        .frame(width: 132, height: 132)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Eames Lounge Chair")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(theme.primaryText)
                        Text("White Oak & Bouclé · Living Room")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(theme.secondaryText)
                        HStack(spacing: 6) {
                            Text("★★★★★")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color(hex: "#F59E0B"))
                            Text("Insured ✓")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(Color(hex: "#15803D"))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2.5)
                                .background(Capsule().fill(Color(hex: "#DCFCE7")))
                        }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(theme.hairline, lineWidth: 0.7))

                VStack(spacing: 8) {
                    TypedSchemaFieldRow(typeBadge: "Currency", icon: "dollarsign.circle.fill", color: "#16A34A", name: "Purchase Price", sample: "$5,495.00")
                    TypedSchemaFieldRow(typeBadge: "Single-Select", icon: "tag.fill", color: "#7C3AED", name: "Room", sample: "Living Room")
                    TypedSchemaFieldRow(typeBadge: "Address / Map", icon: "mappin.and.ellipse", color: "#F97316", name: "Showroom", sample: "Design Within Reach, SF")
                    TypedSchemaFieldRow(typeBadge: "Date", icon: "calendar", color: "#EA580C", name: "Purchase Date", sample: "Mar 22, 2025")
                    TypedSchemaFieldRow(typeBadge: "Formula", icon: "function", color: "#4F46E5", name: "Warranty Left", sample: "4 yrs 3 mo remaining")
                    TypedSchemaFieldRow(typeBadge: "Group", icon: "square.stack.3d.up.fill", color: "#0D9488", name: "Care Log", sample: "2 maintenance entries")
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(theme.hairline, lineWidth: 0.7))

                // Conditional visibility rule pill
                HStack(spacing: 8) {
                    Image(systemName: "eye.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(hex: "#0071E3"))
                    Text("Conditional Rule: Show Policy # and Coverage when Insured is checked")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(hex: "#1E3A8A"))
                        .lineLimit(1)
                    Spacer()
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(hex: "#EFF6FF")))

                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(width: 515)
            .background(Color(hex: "#F8FAFC"))

            Rectangle().fill(theme.hairline).frame(width: 1)

            // Right: 25 Field Types Palette (439 pt)
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    Text("25 NATIVE FIELD TYPES")
                        .font(.system(size: 10.5, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(theme.eyebrow)
                    Spacer()
                    Text("+ Add Field")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(theme.accent))
                }

                ForEach(fieldCategories, id: \.0) { section in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(section.0)
                            .font(.system(size: 9.5, weight: .bold))
                            .tracking(0.7)
                            .foregroundStyle(theme.mutedText)

                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7)], spacing: 7) {
                            ForEach(section.1, id: \.1) { item in
                                HStack(spacing: 7) {
                                    Image(systemName: item.0)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(Color(hex: item.2))
                                        .frame(width: 20, height: 20)
                                        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: item.2).opacity(0.12)))
                                    Text(item.1)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(theme.primaryText)
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(theme.hairline, lineWidth: 0.6))
                            }
                        }
                    }
                }

                Spacer(minLength: 0)

                Text("Plus Integer, Email, Phone, Inverse Relationship & Summary — 25 field types total.")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(theme.mutedText)
            }
            .padding(16)
            .frame(width: 439)
            .background(theme.inspectorBg)
        }
    }
}

struct TypedSchemaFieldRow: View {
    let typeBadge: String
    let icon: String
    let color: String
    let name: String
    let sample: String

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                Text(typeBadge)
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(Color(hex: color))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .frame(width: 112, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(hex: color).opacity(0.10)))

            Text(name)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Color(hex: "#334155"))

            Spacer()

            Text(sample)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(Color(hex: "#0F172A"))
                .lineLimit(1)
        }
        .padding(.vertical, 3)
    }
}

/// Mac Slide 04: Linked Items & Live Totals (Projects Kanban Board + Two-Way Linked Gear & Renewals)
struct MacWorkspace04LinksAndTotals: View {
    let assets: KitAssets
    let theme = SlideTheme(isDark: false)

    var body: some View {
        HStack(spacing: 0) {
            ThreeColumnSidebar(isMac: true, selected: .projects, syncSelected: false, theme: theme, appIcon: assets.appIcon, width: 212)
            Rectangle().fill(theme.hairline).frame(width: 1)

            // Center: Projects Kanban Board (560 pt)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    HStack(spacing: 9) {
                        CollectionIconBadge(collection: .projects, size: 26)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Projects")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(theme.primaryText)
                            Text("6 items · Linked Gear & Budgets")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(theme.mutedText)
                        }
                    }
                    Spacer()
                    SixViewSegmentedBar(active: .board, theme: theme, compact: true)
                }

                HStack(alignment: .top, spacing: 10) {
                    KanbanStageColumn(
                        title: "PLANNING",
                        badgeColor: "#0284C7",
                        cards: [
                            ("Summer Coastal Trip", "Big Sur · 5 saved places", "$2,400 budget", false),
                            ("Guest Patio Refresh", "2 linked items", "$1,850 budget", false)
                        ]
                    )
                    KanbanStageColumn(
                        title: "IN PROGRESS",
                        badgeColor: "#16A34A",
                        cards: [
                            ("Kitchen Refresh", "3 linked gear items", "$7,230 / $8,500", true),
                            ("Home Office Setup", "2 gear · 2 renewals", "$5,975 / $6,500", false),
                            ("Client Brand Launch", "Linked: HubSpot", "Due Jan 15", false)
                        ]
                    )
                    KanbanStageColumn(
                        title: "COMPLETED",
                        badgeColor: "#64748B",
                        cards: [
                            ("Entryway Lighting", "Brass Sconces · Paid", "$920 total", false)
                        ]
                    )
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(width: 560)
            .background(Color(hex: "#F8FAFC"))

            Rectangle().fill(theme.hairline).frame(width: 1)

            // Right: Kitchen Refresh Live Rollups & Linked Gear (394 pt)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("LINKED ITEMS & LIVE TOTALS")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(Color(hex: "#16A34A"))
                    Spacer()
                    Text("In Progress")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color(hex: "#15803D"))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color(hex: "#DCFCE7")))
                }

                Text("Kitchen Refresh")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(theme.primaryText)

                // Live Formula & Rollup Summary Cards
                HStack(spacing: 8) {
                    LiveTotalMetricTile(title: "LINKED GEAR SUM", amount: "$7,230", sub: "3 linked items", accentHex: "#0D9488")
                    LiveTotalMetricTile(title: "PROJECT BUDGET", amount: "$8,500", sub: "Target ceiling", accentHex: "#0F172A")
                    LiveTotalMetricTile(title: "REMAINING", amount: "+$1,270", sub: "Under budget ✓", accentHex: "#16A34A")
                }

                Text("TWO-WAY LINKED FROM HOME & GEAR")
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(0.7)
                    .foregroundStyle(theme.mutedText)
                    .padding(.top, 2)

                VStack(spacing: 8) {
                    LinkedPhotoItemRow(image: assets.espresso, title: "Linea Micra Espresso", subtitle: "Home & Gear · Kitchen", price: "$3,900")
                    LinkedPhotoItemRow(image: assets.walnutTable, title: "Walnut Dining Table", subtitle: "Home & Gear · Dining", price: "$2,850")
                    LinkedPhotoItemRow(image: assets.brassLamp, title: "Brass Counter Lamp", subtitle: "Home & Gear · Kitchen", price: "$480")
                }

                // Live Formula bar
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Label("LIVE FORMULA (62 BUILT-IN FUNCTIONS)", systemImage: "function")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Color(hex: "#4F46E5"))
                        Spacer()
                    }
                    Text("BudgetRemaining = {ProjectBudget} - SUM({LinkedGear.Value})")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color(hex: "#1E1B4B"))
                }
                .padding(11)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(hex: "#EEF2FF")))

                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(width: 394)
            .background(theme.inspectorBg)
        }
    }
}

struct KanbanStageColumn: View {
    let title: String
    let badgeColor: String
    let cards: [(String, String, String, Bool)]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(Color(hex: badgeColor)).frame(width: 7, height: 7)
                Text(title)
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.7)
                    .foregroundStyle(Color(hex: "#475569"))
                Spacer()
                Text("\(cards.count)")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color(hex: "#64748B"))
            }
            .padding(.horizontal, 4)

            ForEach(cards, id: \.0) { card in
                VStack(alignment: .leading, spacing: 6) {
                    Text(card.0)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color(hex: "#0F172A"))
                        .lineLimit(1)
                    Text(card.1)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color(hex: "#64748B"))
                        .lineLimit(1)
                    Text(card.2)
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: badgeColor))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(Color(hex: badgeColor).opacity(0.11)))
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(card.3 ? Color(hex: "#16A34A") : Color.black.opacity(0.07), lineWidth: card.3 ? 1.7 : 0.7)
                )
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: "#F1F5F9")))
    }
}

struct LiveTotalMetricTile: View {
    let title: String
    let amount: String
    let sub: String
    let accentHex: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 8.5, weight: .bold))
                .tracking(0.5)
                .foregroundStyle(Color(hex: "#64748B"))
                .lineLimit(1)
            Text(amount)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(Color(hex: accentHex))
                .lineLimit(1)
            Text(sub)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(Color(hex: "#64748B"))
                .lineLimit(1)
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.black.opacity(0.07), lineWidth: 0.7))
    }
}

struct LinkedPhotoItemRow: View {
    let image: NSImage
    let title: String
    let subtitle: String
    let price: String

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: 42, height: 42)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color(hex: "#0F172A"))
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Color(hex: "#64748B"))
                    .lineLimit(1)
            }
            Spacer()
            Text(price)
                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                .foregroundStyle(Color(hex: "#0F172A"))
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.black.opacity(0.07), lineWidth: 0.7))
    }
}

/// Mac Slide 05: Native Swift Charts & Spreadsheet Table Sync
struct MacWorkspace05ChartsAndSpreadsheets: View {
    let assets: KitAssets
    let theme = SlideTheme(isDark: false)

    var body: some View {
        let subs = makeSubscriptionsSample(assets)
        HStack(spacing: 0) {
            ThreeColumnSidebar(isMac: true, selected: .subscriptions, syncSelected: false, theme: theme, appIcon: assets.appIcon, width: 212)
            Rectangle().fill(theme.hairline).frame(width: 1)

            VStack(alignment: .leading, spacing: 14) {
                // Header with Numbers & Excel Sync pill
                HStack {
                    HStack(spacing: 9) {
                        CollectionIconBadge(collection: .subscriptions, size: 26)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Subscriptions")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(theme.primaryText)
                            Text("5 items · $284.00/mo · $3,408/yr")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(theme.mutedText)
                        }
                    }
                    Spacer()
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.left.arrow.right.square.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Numbers & Excel Sync")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(Color(hex: "#15803D"))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color(hex: "#DCFCE7")))
                    .fixedSize(horizontal: true, vertical: false)

                    SixViewSegmentedBar(active: .charts, theme: theme, compact: true)
                }

                // Dual Native Swift Charts Row
                HStack(spacing: 14) {
                    MonthlySpendBarChartCard(theme: theme, chartHeight: 138)
                        .frame(maxWidth: .infinity)
                    CategorySpendDonutChartCard(theme: theme, chartSize: 130)
                        .frame(maxWidth: .infinity)
                }

                // Multi-column Spreadsheet Table below
                SubscriptionsSpreadsheetTable(rows: subs, theme: theme)

                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(width: 955)
            .background(Color(hex: "#F8FAFC"))
        }
    }
}

struct SubscriptionsSpreadsheetTable: View {
    let rows: [SubscriptionRowData]
    let theme: SlideTheme

    private func formatAnnual(_ val: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        let num = formatter.string(from: NSNumber(value: val)) ?? "\(Int(val))"
        return "$\(num)/yr"
    }

    var body: some View {
        VStack(spacing: 0) {
            // Table Header
            HStack(spacing: 0) {
                Text("#").frame(width: 28, alignment: .center)
                Text("SERVICE").frame(width: 170, alignment: .leading)
                Text("CATEGORY").frame(width: 132, alignment: .leading)
                Text("LINKED ITEM").frame(width: 176, alignment: .leading)
                Text("NEXT RENEWAL").frame(width: 116, alignment: .leading)
                Spacer(minLength: 0)
                Text("MONTHLY").frame(width: 98, alignment: .trailing)
                Text("ANNUAL").frame(width: 98, alignment: .trailing)
            }
            .font(.system(size: 9.5, weight: .bold))
            .tracking(0.6)
            .foregroundStyle(theme.mutedText)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color(hex: "#F1F5F9"))

            Divider().overlay(theme.hairline)

            ForEach(Array(rows.enumerated()), id: \.element.id) { idx, row in
                HStack(spacing: 0) {
                    Text("\(idx + 1)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(theme.mutedText)
                        .frame(width: 28, alignment: .center)

                    HStack(spacing: 8) {
                        SubscriptionLogoAvatar(row: row, size: 22, theme: theme)
                        Text(row.name)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(theme.primaryText)
                            .lineLimit(1)
                    }
                    .frame(width: 170, alignment: .leading)

                    Text(row.category)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(theme.secondaryText)
                        .frame(width: 132, alignment: .leading)

                    Text("↗ \(row.linkedLabel)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(hex: "#0369A1"))
                        .frame(width: 176, alignment: .leading)

                    HStack {
                        Text(row.renewalText)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(row.urgent ? Color(hex: "#B45309") : Color(hex: "#334155"))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(row.urgent ? Color(hex: "#FEF3C7") : Color(hex: "#F1F5F9")))
                        Spacer(minLength: 0)
                    }
                    .frame(width: 116, alignment: .leading)

                    Spacer(minLength: 0)

                    Text(String(format: "$%.2f", row.monthlyAmount))
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(theme.primaryText)
                        .frame(width: 98, alignment: .trailing)

                    Text(formatAnnual(row.annualAmount))
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(theme.secondaryText)
                        .frame(width: 98, alignment: .trailing)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8.5)
                .background(idx.isMultiple(of: 2) ? Color.white : Color(hex: "#FAFBFD"))

                Divider().overlay(theme.hairline)
            }

            // Live Summary Footer Row
            HStack(spacing: 0) {
                Text("Σ")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color(hex: "#4F46E5"))
                    .frame(width: 28, alignment: .center)
                Text("Live Summary · Two-Way Numbers, Excel, CSV & TSV Ready")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.secondaryText)
                Spacer()
                Text("$284.00/mo")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(hex: "#4F46E5"))
                    .frame(width: 98, alignment: .trailing)
                Text("$3,408/yr")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(theme.primaryText)
                    .frame(width: 98, alignment: .trailing)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9.5)
            .background(Color(hex: "#EEF2FF").opacity(0.65))
        }
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(theme.hairline, lineWidth: 0.8)
        )
    }
}

/// Mac Slide 06: No-Account QR Device Sync
struct MacWorkspace06QRSync: View {
    let assets: KitAssets
    let theme = SlideTheme(isDark: false)

    var body: some View {
        HStack(spacing: 0) {
            ThreeColumnSidebar(isMac: true, selected: nil, syncSelected: true, theme: theme, appIcon: assets.appIcon, width: 212)
            Rectangle().fill(theme.hairline).frame(width: 1)

            QRSyncTwoColumnPane(assets: assets, theme: theme, paneWidth: 955)
        }
    }
}

struct QRSyncTwoColumnPane: View {
    let assets: KitAssets
    let theme: SlideTheme
    let paneWidth: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Encrypted QR Device Sync")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(theme.primaryText)
                    Text("Pair Mac, iPhone, and iPad directly — zero user accounts or cloud servers.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(theme.secondaryText)
                }
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.shield.fill")
                        .foregroundStyle(Color(hex: "#16A34A"))
                    Text("ML-KEM-768 + AES-256-GCM")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(hex: "#15803D"))
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color(hex: "#DCFCE7")))
            }

            HStack(alignment: .top, spacing: 18) {
                // Left Card: Crisp QR Code & 60-digit Safety Number
                VStack(spacing: 14) {
                    Text("SCAN FROM CURIO ON IPHONE OR IPAD")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(theme.eyebrow)

                    Image(nsImage: assets.qrPairing)
                        .resizable()
                        .interpolation(.none)
                        .frame(width: 196, height: 196)
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(theme.hairline, lineWidth: 1))

                    VStack(spacing: 6) {
                        HStack(spacing: 5) {
                            Image(systemName: "lock.shield.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color(hex: "#0071E3"))
                            Text("60-Digit Safety Number")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(theme.primaryText)
                        }
                        Text("48291  03948  77120  65403\n91824  55019  33847  12094\n60482  71930  84512  29384")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .multilineTextAlignment(.center)
                            .lineSpacing(3)
                            .foregroundStyle(Color(hex: "#334155"))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(hex: "#F1F5F9")))
                    }
                }
                .padding(20)
                .frame(width: (paneWidth - 54) * 0.46)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.hairline, lineWidth: 0.8))

                // Right Card: Paired Devices & Sync Transports
                VStack(alignment: .leading, spacing: 14) {
                    Text("PAIRED DEVICES · 3 ACTIVE")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(theme.mutedText)

                    VStack(spacing: 9) {
                        PairedDeviceRow(icon: "laptopcomputer", name: "Claire’s MacBook Pro", detail: "This Mac · Safety Number Verified", status: "Online", color: "#16A34A")
                        PairedDeviceRow(icon: "iphone", name: "Claire’s iPhone 18 Pro", detail: "Local Wi-Fi Peer · Synced just now", status: "Synced", color: "#0071E3")
                        PairedDeviceRow(icon: "ipad.landscape", name: "Studio iPad Pro 13\"", detail: "Encrypted iCloud Relay · 3m ago", status: "Synced", color: "#0071E3")
                    }

                    Divider().overlay(theme.hairline)

                    Text("SYNC TRANSPORTS")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(theme.mutedText)

                    VStack(spacing: 8) {
                        SyncTransportToggleRow(icon: "wifi", title: "Local Wi-Fi & Hotspot Peer Sync", subtitle: "Direct peer-to-peer over Bonjour without internet", enabled: true)
                        SyncTransportToggleRow(icon: "icloud.fill", title: "Encrypted iCloud Relay", subtitle: "Sealed AES-256-GCM envelopes in your private container", enabled: true)
                        SyncTransportToggleRow(icon: "folder.fill", title: "Blind Mailbox Folder", subtitle: "Sync via any shared local or USB drive folder", enabled: false)
                    }

                    HStack(spacing: 7) {
                        Image(systemName: "hand.raised.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color(hex: "#E11D48"))
                        Text("Private Vault can stay marked “Keep on this device only”.")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(theme.secondaryText)
                    }
                    .padding(.top, 2)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.hairline, lineWidth: 0.8))
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(width: paneWidth)
        .background(Color(hex: "#F8FAFC"))
    }
}

struct PairedDeviceRow: View {
    let icon: String
    let name: String
    let detail: String
    let status: String
    let color: String

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color(hex: color))
                .frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: color).opacity(0.11)))

            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(Color(hex: "#0F172A"))
                Text(detail)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Color(hex: "#64748B"))
            }
            Spacer()
            Text(status)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Color(hex: color))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color(hex: color).opacity(0.12)))
        }
        .padding(9)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(hex: "#F8FAFC")))
    }
}

struct SyncTransportToggleRow: View {
    let icon: String
    let title: String
    let subtitle: String
    let enabled: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(enabled ? Color(hex: "#0071E3") : Color(hex: "#64748B"))
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color(hex: "#0F172A"))
                Text(subtitle)
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(Color(hex: "#64748B"))
                    .lineLimit(1)
            }
            Spacer()
            Image(systemName: enabled ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(enabled ? Color(hex: "#0071E3") : Color(hex: "#CBD5E1"))
        }
        .padding(.vertical, 3)
    }
}

/// Mac Slide 07: Obsidian Dark Mode — Offline First & Touch ID Vault
struct MacWorkspace07DarkVault: View {
    let assets: KitAssets
    let theme = SlideTheme(isDark: true)

    var body: some View {
        HStack(spacing: 0) {
            ThreeColumnSidebar(isMac: true, selected: .privateVault, syncSelected: false, theme: theme, appIcon: assets.appIcon, width: 212)
            Rectangle().fill(theme.hairline).frame(width: 1)

            DarkVaultMainPane(biometricName: "Touch ID", biometricIcon: "touchid", theme: theme, paneWidth: 955)
        }
    }
}

struct DarkVaultMainPane: View {
    let biometricName: String
    let biometricIcon: String
    let theme: SlideTheme
    let paneWidth: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Top Privacy Guarantee Strip
            HStack(spacing: 10) {
                DarkPrivacyGuaranteeBadge(icon: "wifi.slash", title: "Offline Mode: On", sub: "0 outbound connections", colorHex: "#34D399")
                DarkPrivacyGuaranteeBadge(icon: "checkmark.shield.fill", title: "Zero Data Collected", sub: "No accounts or analytics", colorHex: "#38BDF8")
                DarkPrivacyGuaranteeBadge(icon: "lock.doc.fill", title: "AES-256-GCM Vault", sub: "Encrypted SQLite on disk", colorHex: "#F43F5E")
            }

            HStack(alignment: .top, spacing: 16) {
                // Left: Private Vault Items List (9 items)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        CollectionIconBadge(collection: .privateVault, size: 24)
                        Text("Private Vault")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(theme.primaryText)
                        Text("9 items")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(theme.secondaryText)
                        Spacer()
                        Text("Unlocked")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(Color(hex: "#38BDF8"))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color(hex: "#38BDF8").opacity(0.15)))
                    }

                    VStack(spacing: 8) {
                        DarkVaultItemCard(icon: "person.text.rectangle.fill", color: "#38BDF8", title: "Passports & Global Entry", detail: "2 passports · Renewal May 2031 · Encrypted scans", selected: true)
                        DarkVaultItemCard(icon: "house.lodge.fill", color: "#34D399", title: "Home Insurance Policy", detail: "Policy #HO-884120 · Linked to Home & Gear", selected: false)
                        DarkVaultItemCard(icon: "wifi.router.fill", color: "#F59E0B", title: "Wi-Fi & Router Keys", detail: "Encrypted Password · •••••••••••••••• · 30s copy", selected: false)
                        DarkVaultItemCard(icon: "cross.case.fill", color: "#F43F5E", title: "Emergency Contacts", detail: "Family, Pediatrician & Home Vet · Offline ready", selected: false)
                        DarkVaultItemCard(icon: "key.horizontal.fill", color: "#A78BFA", title: "Software & Recovery Keys", detail: "28-character vault key backup · Hardware safe", selected: false)
                    }
                }
                .padding(16)
                .frame(width: (paneWidth - 48) * 0.56)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.cardBg))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.specularBorder, lineWidth: 0.7))

                // Right: Biometric Shield Card (Touch ID / Face ID)
                VStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(Color(hex: "#38BDF8").opacity(0.14))
                            .frame(width: 82, height: 82)
                        Circle()
                            .strokeBorder(Color(hex: "#38BDF8").opacity(0.40), lineWidth: 1)
                            .frame(width: 82, height: 82)
                        Image(systemName: biometricIcon)
                            .font(.system(size: 38, weight: .regular))
                            .foregroundStyle(Color(hex: "#38BDF8"))
                    }
                    .padding(.top, 8)

                    VStack(spacing: 5) {
                        Text("Protected by \(biometricName)")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(theme.primaryText)
                        Text("Locked collections seal items and photos on disk and disappear from search until you unlock.")
                            .font(.system(size: 11.5, weight: .regular))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(theme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        DarkVaultFeatureBullet(icon: "lock.fill", text: "Auto-locks immediately on sleep")
                        DarkVaultFeatureBullet(icon: "timer", text: "Passwords expire from clipboard in 30s")
                        DarkVaultFeatureBullet(icon: "iphone.slash", text: "Keep on this device only option")
                        DarkVaultFeatureBullet(icon: "externaldrive.badge.checkmark", text: "Encrypted .curioarchive local backups")
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.black.opacity(0.24)))

                    HStack {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text("Lock Private Vault Now")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .foregroundStyle(Color(hex: "#0B0E14"))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(hex: "#38BDF8")))
                }
                .padding(18)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.cardBg))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.specularBorder, lineWidth: 0.7))
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(width: paneWidth)
        .background(theme.windowBg)
    }
}

struct DarkPrivacyGuaranteeBadge: View {
    let icon: String
    let title: String
    let sub: String
    let colorHex: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color(hex: colorHex))
                .frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(hex: colorHex).opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(Color(hex: "#F8FAFC"))
                Text(sub)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Color(hex: "#94A3B8"))
            }
            Spacer(minLength: 0)
        }
        .padding(11)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: "#182030")))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.7))
    }
}

struct DarkVaultItemCard: View {
    let icon: String
    let color: String
    let title: String
    let detail: String
    let selected: Bool

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color(hex: color))
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: color).opacity(0.15)))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(Color(hex: "#F8FAFC"))
                    .lineLimit(1)
                Text(detail)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Color(hex: "#94A3B8"))
                    .lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color(hex: "#64748B"))
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(hex: "#111724")))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(selected ? Color(hex: "#38BDF8") : Color.white.opacity(0.08), lineWidth: selected ? 1.4 : 0.6)
        )
    }
}

struct DarkVaultFeatureBullet: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Color(hex: "#38BDF8"))
                .frame(width: 16)
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color(hex: "#CBD5E1"))
                .lineLimit(1)
        }
    }
}

// MARK: - IPHONE 18 PRO MAX SLIDES (Active Screen Content: 328 x 608 pt)

/// iPhone Slide 01: Organize Everything Locally (5 Everyday Collections + Home & Gear Photo Preview)
struct IPhoneScreen01Collections: View {
    let assets: KitAssets
    let theme = SlideTheme(isDark: false)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Large Title + Offline Badge
            HStack(alignment: .center) {
                Text("Collections")
                    .font(.system(size: 23, weight: .bold))
                    .foregroundStyle(theme.primaryText)
                Spacer()
                HStack(spacing: 4) {
                    Circle().fill(Color(hex: "#10B981")).frame(width: 6, height: 6)
                    Text("Offline")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(theme.secondaryText)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(Color.white))
                .overlay(Capsule().strokeBorder(theme.hairline, lineWidth: 0.6))
            }

            // Search Pill
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.mutedText)
                Text("Search 52 items locally")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(theme.mutedText)
                Spacer()
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(theme.hairline, lineWidth: 0.6))

            // 5 Everyday Collections Group
            VStack(spacing: 0) {
                ForEach(Array(CollectionKey.allCases.enumerated()), id: \.element.id) { idx, col in
                    HStack(spacing: 11) {
                        CollectionIconBadge(collection: col, size: 28)
                        Text(col.rawValue)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(theme.primaryText)
                        Spacer()
                        if col == .privateVault {
                            Image(systemName: "faceid")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(theme.mutedText)
                        }
                        Text(col.itemCountText)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(theme.mutedText)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color(hex: "#CBD5E1"))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9.5)

                    if idx < CollectionKey.allCases.count - 1 {
                        Divider().padding(.leading, 50)
                    }
                }
            }
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.hairline, lineWidth: 0.7))

            // Pinned Home & Gear Visual Cards
            HStack {
                Text("PINNED IN HOME & GEAR")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.7)
                    .foregroundStyle(theme.mutedText)
                Spacer()
                Text("14 items")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(theme.accent)
            }
            .padding(.top, 2)

            HStack(spacing: 10) {
                IPhoneMiniGearCard(image: assets.espresso, title: "Linea Micra", room: "Kitchen", price: "$3,900")
                IPhoneMiniGearCard(image: assets.chair, title: "Lounge Chair", room: "Living Room", price: "$5,495")
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
    }
}

struct IPhoneMiniGearCard: View {
    let image: NSImage
    let title: String
    let room: String
    let price: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: 132, height: 118)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color(hex: "#0F172A"))
                .lineLimit(1)

            HStack {
                Text(room)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color(hex: "#0F766E"))
                Spacer()
                Text(price)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: "#0F172A"))
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.black.opacity(0.07), lineWidth: 0.7))
    }
}

/// iPhone Slide 02: Six Views — Favorite Places with Apple Maps & Cards
struct IPhoneScreen02MapsAndViews: View {
    let assets: KitAssets
    let theme = SlideTheme(isDark: false)

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                CollectionIconBadge(collection: .favoritePlaces, size: 24)
                Text("Favorite Places")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(theme.primaryText)
                Spacer()
                Text("18 items")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(theme.mutedText)
            }

            // Compact 6-view inline bar
            HStack(spacing: 3) {
                ForEach(InlineViewTab.allCases) { tab in
                    let active = (tab == .map)
                    Text(tab.rawValue)
                        .font(.system(size: 10, weight: active ? .bold : .medium))
                        .foregroundStyle(active ? .white : theme.secondaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                .fill(active ? Color(hex: "#EA580C") : Color.clear)
                        )
                }
            }
            .padding(3)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(theme.hairline, lineWidth: 0.6))

            // Apple Maps Canvas
            AppleMapsPlacesCanvas(places: Array(sfPlacesSample.prefix(4)), theme: theme, compact: true)
                .frame(height: 252)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.hairline, lineWidth: 0.8))

            // Place Cards List
            VStack(spacing: 7) {
                ForEach(Array(sfPlacesSample.prefix(3))) { place in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(place.name)
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundStyle(theme.primaryText)
                                    .lineLimit(1)
                                Spacer()
                                Text(place.neighborhood)
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(Color(hex: "#C2410C"))
                                    .padding(.horizontal, 6.5)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color(hex: "#FFEDD5")))
                            }
                            Text("★★★★★ · \(place.note)")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(theme.secondaryText)
                                .lineLimit(1)
                        }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white))
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(place.isSelected ? Color(hex: "#EA580C") : theme.hairline, lineWidth: place.isSelected ? 1.5 : 0.7)
                    )
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
    }
}

/// iPhone Slide 03: Camera Barcode Scanner + Offline Auto-Fill
struct IPhoneScreen03BarcodeScanner: View {
    let assets: KitAssets
    let theme = SlideTheme(isDark: false)

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Scan Barcode")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(theme.primaryText)
                Spacer()
                Text("Home & Gear")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(hex: "#0F766E"))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(Color(hex: "#CCFBF1")))
            }

            // Camera Viewfinder Card
            ZStack {
                Image(nsImage: assets.espresso)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: 300, height: 224)
                    .clipped()
                    .overlay(Color.black.opacity(0.28))

                VStack(spacing: 10) {
                    // Crisp Barcode Label inside viewfinder reticle
                    ZStack {
                        VStack(spacing: 3) {
                            Image(nsImage: assets.code128Barcode)
                                .resizable()
                                .interpolation(.none)
                                .frame(width: 174, height: 42)
                            Text("840192304912")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(Color(hex: "#0F172A"))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.96)))

                        // Active laser scan line
                        Rectangle()
                            .fill(Color(hex: "#38BDF8"))
                            .frame(width: 204, height: 2)
                            .shadow(color: Color(hex: "#38BDF8"), radius: 4)
                    }
                    .padding(14)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.85), style: StrokeStyle(lineWidth: 2, dash: [18, 10]))
                    )

                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Color(hex: "#34D399"))
                        Text("Offline Catalog Match · 1.4 ms")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4.5)
                    .background(Capsule().fill(Color.black.opacity(0.70)))
                }
            }
            .frame(width: 300, height: 224)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            // Auto-Filled Details Card
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 10) {
                    Image(nsImage: assets.espresso)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                        .frame(width: 44, height: 44)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Linea Micra Espresso")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(theme.primaryText)
                        Text("La Marzocco · Auto-filled offline")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(theme.secondaryText)
                    }
                    Spacer()
                }

                Divider().overlay(theme.hairline)

                InspectorFieldRow(label: "UPC / EAN", value: "840192304912", mono: true, theme: theme)
                InspectorFieldRow(label: "Room", value: "Kitchen", pillHex: "#CCFBF1", pillTextHex: "#0F766E", theme: theme)
                InspectorFieldRow(label: "Retail Value", value: "$3,900.00", theme: theme)
                InspectorFieldRow(label: "Warranty", value: "24 Months Active", pillHex: "#DCFCE7", pillTextHex: "#15803D", theme: theme)

                Text("Save Item to Home & Gear")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.accent))
                    .padding(.top, 3)
            }
            .padding(13)
            .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(theme.hairline, lineWidth: 0.7))

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
    }
}

/// iPhone Slide 04: Linked Items & Live Totals (Subscriptions $284.00/mo & Linked Projects)
struct IPhoneScreen04LiveTotals: View {
    let assets: KitAssets
    let theme = SlideTheme(isDark: false)

    var body: some View {
        let subs = makeSubscriptionsSample(assets)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                CollectionIconBadge(collection: .subscriptions, size: 24)
                Text("Subscriptions")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(theme.primaryText)
                Spacer()
                Text("5 items")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(theme.mutedText)
            }

            // Live Burn Hero Card
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("MONTHLY BURN")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(Color(hex: "#4F46E5"))
                    Text("$284.00/mo")
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(theme.primaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle().fill(theme.hairline).frame(width: 1, height: 34)

                VStack(alignment: .leading, spacing: 3) {
                    Text("ANNUAL ROLLUP")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(theme.mutedText)
                    Text("$3,408/yr")
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(theme.primaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color(hex: "#4F46E5").opacity(0.25), lineWidth: 1))

            // 5 Subscription Cards with real logos, countdown pills & linked items
            VStack(spacing: 7.5) {
                ForEach(subs) { row in
                    HStack(spacing: 10) {
                        SubscriptionLogoAvatar(row: row, size: 34, theme: theme)

                        VStack(alignment: .leading, spacing: 2.5) {
                            Text(row.name)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(theme.primaryText)
                                .lineLimit(1)
                            Text("↗ \(row.linkedLabel)")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(Color(hex: "#0369A1"))
                                .lineLimit(1)
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 3) {
                            Text(String(format: "$%.2f", row.monthlyAmount))
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(theme.primaryText)
                            Text(row.renewalText)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(row.urgent ? Color(hex: "#B45309") : theme.secondaryText)
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(row.urgent ? Color(hex: "#FEF3C7") : Color(hex: "#F1F5F9")))
                        }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(theme.hairline, lineWidth: 0.7))
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
    }
}

/// iPhone Slide 05: Interactive Swift Charts & Tables
struct IPhoneScreen05ChartsAndTables: View {
    let assets: KitAssets
    let theme = SlideTheme(isDark: false)

    var body: some View {
        let subs = makeSubscriptionsSample(assets)
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                CollectionIconBadge(collection: .subscriptions, size: 24)
                Text("Subscriptions")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(theme.primaryText)
                Spacer()
                Text("Charts & Table")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(Color(hex: "#4F46E5"))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(Color(hex: "#EEF2FF")))
            }

            // Native Swift Charts Donut Card
            CategorySpendDonutChartCard(theme: theme, chartSize: 108)

            // Native Swift Charts Bar Card (compact)
            MonthlySpendBarChartCard(theme: theme, chartHeight: 96)

            // Compact Table Summary
            VStack(spacing: 0) {
                HStack {
                    Text("SERVICE")
                    Spacer()
                    Text("RENEWAL")
                        .frame(width: 72, alignment: .leading)
                    Text("MONTHLY")
                        .frame(width: 64, alignment: .trailing)
                }
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(theme.mutedText)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color(hex: "#F1F5F9"))

                ForEach(Array(subs.prefix(4))) { row in
                    Divider().overlay(theme.hairline)
                    HStack {
                        HStack(spacing: 6) {
                            SubscriptionLogoAvatar(row: row, size: 18, theme: theme)
                            Text(row.name)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(theme.primaryText)
                        }
                        Spacer()
                        Text(row.renewalText)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(row.urgent ? Color(hex: "#B45309") : theme.secondaryText)
                            .frame(width: 72, alignment: .leading)
                        Text(String(format: "$%.0f/mo", row.monthlyAmount))
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(theme.primaryText)
                            .frame(width: 64, alignment: .trailing)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6.5)
                }
            }
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(theme.hairline, lineWidth: 0.7))

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
    }
}

/// iPhone Slide 06: Private QR Device Sync
struct IPhoneScreen06QRSync: View {
    let assets: KitAssets
    let theme = SlideTheme(isDark: false)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Device Sync")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(theme.primaryText)
                Spacer()
                Text("No Account")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(Color(hex: "#15803D"))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(Color(hex: "#DCFCE7")))
            }

            // QR Card
            VStack(spacing: 10) {
                Text("SCAN TO PAIR MAC OR IPAD")
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(theme.eyebrow)

                Image(nsImage: assets.qrPairing)
                    .resizable()
                    .interpolation(.none)
                    .frame(width: 152, height: 152)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.hairline, lineWidth: 0.8))

                VStack(spacing: 3) {
                    Text("60-Digit Safety Number Verified ✓")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color(hex: "#0F172A"))
                    Text("48291 03948 77120 · 91824 55019 33847")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(theme.secondaryText)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(theme.hairline, lineWidth: 0.7))

            Text("PAIRED DEVICES")
                .font(.system(size: 10, weight: .bold))
                .tracking(0.7)
                .foregroundStyle(theme.mutedText)

            VStack(spacing: 7) {
                PairedDeviceRow(icon: "laptopcomputer", name: "Claire’s MacBook Pro", detail: "Local Wi-Fi Peer · Synced now", status: "Synced", color: "#16A34A")
                PairedDeviceRow(icon: "ipad.landscape", name: "Studio iPad Pro 13\"", detail: "Encrypted iCloud Relay · 3m ago", status: "Synced", color: "#0071E3")
            }

            HStack(spacing: 6) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.accent)
                Text("End-to-end sealed with ML-KEM-768 + AES-256-GCM")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(theme.secondaryText)
                    .lineLimit(1)
            }
            .padding(.top, 2)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
    }
}

/// iPhone Slide 07: Obsidian Dark — Offline First & Face ID Vault
struct IPhoneScreen07DarkVault: View {
    let assets: KitAssets
    let theme = SlideTheme(isDark: true)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                CollectionIconBadge(collection: .privateVault, size: 24)
                Text("Private Vault")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(theme.primaryText)
                Spacer()
                Text("9 items")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(theme.secondaryText)
            }

            // Two crisp dark posture pills
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Circle().fill(Color(hex: "#34D399")).frame(width: 6, height: 6)
                    Text("Offline Mode: On")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(Color(hex: "#34D399"))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(hex: "#34D399").opacity(0.12)))

                HStack(spacing: 5) {
                    Image(systemName: "hand.raised.fill")
                        .font(.system(size: 10, weight: .bold))
                    Text("Zero Data Collected")
                        .font(.system(size: 10.5, weight: .bold))
                }
                .foregroundStyle(Color(hex: "#38BDF8"))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(hex: "#38BDF8").opacity(0.12)))
            }

            // Face ID Biometric Hero Card
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(hex: "#38BDF8").opacity(0.15))
                        .frame(width: 52, height: 52)
                    Image(systemName: "faceid")
                        .font(.system(size: 26, weight: .regular))
                        .foregroundStyle(Color(hex: "#38BDF8"))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("Unlocked with Face ID")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(theme.primaryText)
                    Text("AES-256-GCM encrypted on disk. Hidden from search when locked.")
                        .font(.system(size: 10.5, weight: .regular))
                        .foregroundStyle(theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.cardBg))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.specularBorder, lineWidth: 0.7))

            // Private Vault Items
            VStack(spacing: 7.5) {
                DarkVaultItemCard(icon: "person.text.rectangle.fill", color: "#38BDF8", title: "Passports & Global Entry", detail: "Renewal May 2031 · Encrypted photos", selected: true)
                DarkVaultItemCard(icon: "house.lodge.fill", color: "#34D399", title: "Home Insurance Policy", detail: "Policy #HO-884120 · Linked gear", selected: false)
                DarkVaultItemCard(icon: "wifi.router.fill", color: "#F59E0B", title: "Wi-Fi & Router Keys", detail: "•••••••••••••••• · 30s clipboard", selected: false)
                DarkVaultItemCard(icon: "cross.case.fill", color: "#F43F5E", title: "Emergency Contacts", detail: "Family, Doctor & Home Vet", selected: false)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
    }
}

// MARK: - IPAD PRO 13" LANDSCAPE SLIDES (Active Screen Content: 1092 x 753 pt)

/// iPad Slide 01: Three-Column Workspace (`Home & Gear`)
struct IPadWorkspace01ThreeColumn: View {
    let assets: KitAssets
    let theme = SlideTheme(isDark: false)

    var body: some View {
        let gear = makeGearSample(assets)
        HStack(spacing: 0) {
            ThreeColumnSidebar(isMac: false, selected: .homeGear, syncSelected: false, theme: theme, appIcon: assets.appIcon, width: 206)
            Rectangle().fill(theme.hairline).frame(width: 1)

            // Center Column (525 pt)
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    HStack(spacing: 9) {
                        CollectionIconBadge(collection: .homeGear, size: 26)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Home & Gear")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(theme.primaryText)
                            Text("14 items · $24,680 total")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(theme.mutedText)
                        }
                    }
                    Spacer()
                    SixViewSegmentedBar(active: .gallery, theme: theme, compact: true)
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 11), GridItem(.flexible(), spacing: 11), GridItem(.flexible(), spacing: 11)], spacing: 11) {
                    ForEach(gear) { item in
                        VStack(alignment: .leading, spacing: 7) {
                            Image(nsImage: item.image)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFill()
                                .frame(width: 140, height: 150)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                            Text(item.title)
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(theme.primaryText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.9)

                            HStack {
                                Text(item.room)
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(Color(hex: "#0F766E"))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color(hex: "#CCFBF1")))
                                Spacer(minLength: 2)
                                Text(item.value)
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundStyle(theme.primaryText)
                            }
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(item.isSelected ? theme.accent : theme.hairline, lineWidth: item.isSelected ? 1.8 : 0.7)
                        )
                    }
                }

                // Summary Strip at bottom of center column
                HStack(spacing: 12) {
                    LiveTotalMetricTile(title: "TOTAL ITEMS", amount: "14 items", sub: "Across 4 rooms", accentHex: "#0D9488")
                    LiveTotalMetricTile(title: "INSURED VALUE", amount: "$24,680", sub: "Live Currency sum", accentHex: "#0F172A")
                    LiveTotalMetricTile(title: "ACTIVE WARRANTIES", amount: "12 items", sub: "2 expiring this year", accentHex: "#16A34A")
                }

                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(width: 525)
            .background(Color(hex: "#F8FAFC"))

            Rectangle().fill(theme.hairline).frame(width: 1)

            // Right Detail Inspector (359 pt)
            GearDetailInspectorPane(assets: assets, theme: theme, width: 359)
        }
    }
}

/// iPad Slide 02: Gallery, Maps, and Boards (`Favorite Places` in 3-column iPadOS Split View)
struct IPadWorkspace02MapsAndViews: View {
    let assets: KitAssets
    let theme = SlideTheme(isDark: false)

    var body: some View {
        HStack(spacing: 0) {
            ThreeColumnSidebar(isMac: false, selected: .favoritePlaces, syncSelected: false, theme: theme, appIcon: assets.appIcon, width: 206)
            Rectangle().fill(theme.hairline).frame(width: 1)

            // Column 2: Favorite Places List (315 pt)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    CollectionIconBadge(collection: .favoritePlaces, size: 24)
                    Text("Favorite Places")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(theme.primaryText)
                    Spacer()
                    Text("18 items")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(theme.mutedText)
                }

                ForEach(sfPlacesSample) { place in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(place.name)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(theme.primaryText)
                                .lineLimit(1)
                            Spacer()
                            Text(place.neighborhood)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color(hex: "#C2410C"))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color(hex: "#FFEDD5")))
                        }
                        HStack(spacing: 6) {
                            Text("★★★★★")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(Color(hex: "#F59E0B"))
                            Text("· \(place.category)")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(theme.secondaryText)
                        }
                        Text(place.note)
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(theme.mutedText)
                            .lineLimit(2)
                    }
                    .padding(11)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white))
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(place.isSelected ? Color(hex: "#EA580C") : theme.hairline, lineWidth: place.isSelected ? 1.7 : 0.7)
                    )
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(width: 315)
            .background(Color(hex: "#F8FAFC"))

            Rectangle().fill(theme.hairline).frame(width: 1)

            // Column 3: Inline Six-View Switcher + Expansive Apple Maps Canvas (569 pt)
            VStack(spacing: 0) {
                HStack {
                    Text("San Francisco Guide")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(theme.primaryText)
                    Spacer()
                    SixViewSegmentedBar(active: .map, theme: theme, compact: true)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(Color.white)

                Rectangle().fill(theme.hairline).frame(height: 1)

                AppleMapsPlacesCanvas(places: sfPlacesSample, theme: theme, compact: false)
            }
            .frame(width: 569)
        }
    }
}

/// iPad Slide 03: Barcode Scanner & 25 Custom Field Types
struct IPadWorkspace03BarcodeAndFields: View {
    let assets: KitAssets
    let theme = SlideTheme(isDark: false)

    private let ipadFieldBadges: [(String, String, String)] = [
        ("textformat", "Text", "#0284C7"),
        ("doc.richtext", "Rich / Long Text", "#0284C7"),
        ("dollarsign.circle.fill", "Currency", "#16A34A"),
        ("number", "Decimal Number", "#16A34A"),
        ("calendar", "Date", "#EA580C"),
        ("timer", "Duration / Time Unit", "#EA580C"),
        ("tag.fill", "Single-Select", "#7C3AED"),
        ("checklist", "Multi-Select", "#7C3AED"),
        ("checkmark.square.fill", "Checkbox", "#0071E3"),
        ("star.fill", "Rating", "#F59E0B"),
        ("mappin.and.ellipse", "Address / Map", "#F97316"),
        ("photo.fill", "Image", "#0D9488"),
        ("link", "URL / Link", "#0284C7"),
        ("paintpalette.fill", "Color Swatch", "#EC4899"),
        ("function", "Formula (62 fn)", "#4F46E5"),
        ("sum", "Summary Rollup", "#4F46E5"),
        ("square.stack.3d.up.fill", "Repeating Group", "#0D9488"),
        ("key.fill", "Encrypted Password", "#E11D48")
    ]

    var body: some View {
        HStack(spacing: 0) {
            ThreeColumnSidebar(isMac: false, selected: .homeGear, syncSelected: false, theme: theme, appIcon: assets.appIcon, width: 206)
            Rectangle().fill(theme.hairline).frame(width: 1)

            // Column 2: iPad Camera Barcode Scanner + Auto-Filled Item (468 pt)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Camera Barcode Scanner", systemImage: "barcode.viewfinder")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(theme.primaryText)
                    Spacer()
                    Text("Offline Catalog · 1.4 ms")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(Color(hex: "#15803D"))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(Color(hex: "#DCFCE7")))
                }

                ZStack {
                    Image(nsImage: assets.espresso)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                        .frame(width: 436, height: 248)
                        .clipped()
                        .overlay(Color.black.opacity(0.24))

                    VStack(spacing: 10) {
                        ZStack {
                            VStack(spacing: 4) {
                                Image(nsImage: assets.code128Barcode)
                                    .resizable()
                                    .interpolation(.none)
                                    .frame(width: 210, height: 48)
                                Text("UPC 840192304912")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Color(hex: "#0F172A"))
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.96)))

                            Rectangle()
                                .fill(Color(hex: "#38BDF8"))
                                .frame(width: 256, height: 2.2)
                                .shadow(color: Color(hex: "#38BDF8"), radius: 4)
                        }
                        .padding(16)
                        .overlay(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.88), style: StrokeStyle(lineWidth: 2, dash: [20, 12]))
                        )
                    }
                }
                .frame(width: 436, height: 248)
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))

                // Auto-filled fields card
                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Text("AUTO-FILLED ITEM · LINEA MICRA ESPRESSO")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.7)
                            .foregroundStyle(theme.eyebrow)
                        Spacer()
                        Text("Saved Locally ✓")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(Color(hex: "#15803D"))
                    }
                    TypedSchemaFieldRow(typeBadge: "Text", icon: "barcode", color: "#0284C7", name: "Barcode", sample: "840192304912")
                    TypedSchemaFieldRow(typeBadge: "Currency", icon: "dollarsign.circle.fill", color: "#16A34A", name: "Retail Value", sample: "$3,900.00")
                    TypedSchemaFieldRow(typeBadge: "Single-Select", icon: "tag.fill", color: "#7C3AED", name: "Room", sample: "Kitchen")
                    TypedSchemaFieldRow(typeBadge: "Address / Map", icon: "mappin.and.ellipse", color: "#F97316", name: "Origin", sample: "La Marzocco Seattle")
                    TypedSchemaFieldRow(typeBadge: "Date", icon: "calendar", color: "#EA580C", name: "Purchased", sample: "Oct 14, 2025")
                    TypedSchemaFieldRow(typeBadge: "Formula", icon: "function", color: "#4F46E5", name: "Warranty", sample: "24 Months Active")
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.hairline, lineWidth: 0.7))

                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(width: 468)
            .background(Color(hex: "#F8FAFC"))

            Rectangle().fill(theme.hairline).frame(width: 1)

            // Column 3: 25 Field Types Tailor Inspector (416 pt)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("TAILOR EVERY FIELD · 25 TYPES")
                        .font(.system(size: 10.5, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(theme.eyebrow)
                    Spacer()
                    Text("+ Add Field")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(theme.accent))
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(ipadFieldBadges, id: \.1) { item in
                        HStack(spacing: 8) {
                            Image(systemName: item.0)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(Color(hex: item.2))
                                .frame(width: 22, height: 22)
                                .background(RoundedRectangle(cornerRadius: 5.5, style: .continuous).fill(Color(hex: item.2).opacity(0.12)))
                            Text(item.1)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(theme.primaryText)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7.5)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(theme.hairline, lineWidth: 0.6))
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Label("Conditional Field Visibility", systemImage: "eye.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color(hex: "#1E3A8A"))
                    Text("Automatically show Warranty Expiry and Policy # only when Insured is checked.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color(hex: "#334155"))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color(hex: "#EFF6FF")))

                Text("Includes Code Block, Integer, Email, Phone, Linked Item & Inverse Relationship — all 25 field types unlocked.")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(theme.mutedText)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(width: 416)
            .background(theme.inspectorBg)
        }
    }
}

/// iPad Slide 04: Connect Projects, Gear, and Renewals Automatically
struct IPadWorkspace04ConnectedProjects: View {
    let assets: KitAssets
    let theme = SlideTheme(isDark: false)

    var body: some View {
        let subs = makeSubscriptionsSample(assets)
        HStack(spacing: 0) {
            ThreeColumnSidebar(isMac: false, selected: .projects, syncSelected: false, theme: theme, appIcon: assets.appIcon, width: 206)
            Rectangle().fill(theme.hairline).frame(width: 1)

            // Column 2: Projects Kanban Board (495 pt)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    CollectionIconBadge(collection: .projects, size: 25)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Projects")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(theme.primaryText)
                        Text("6 items · Connected to Gear & Subscriptions")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(theme.mutedText)
                    }
                    Spacer()
                }

                HStack(alignment: .top, spacing: 10) {
                    KanbanStageColumn(
                        title: "PLANNING",
                        badgeColor: "#0284C7",
                        cards: [
                            ("Summer Coastal Trip", "5 saved places", "$2,400 budget", false),
                            ("Living Room Refresh", "Sofa & Coffee Table", "$4,595 linked", false)
                        ]
                    )
                    KanbanStageColumn(
                        title: "IN PROGRESS",
                        badgeColor: "#16A34A",
                        cards: [
                            ("Home Office Setup", "3 gear · 2 renewals", "$7,825 + $66/mo", true),
                            ("Kitchen Refresh", "Espresso & Table", "$7,230 / $8,500", false),
                            ("Client Brand Launch", "Linked: HubSpot", "On Track", false)
                        ]
                    )
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(width: 495)
            .background(Color(hex: "#F8FAFC"))

            Rectangle().fill(theme.hairline).frame(width: 1)

            // Column 3: Home Office Setup showing BOTH Linked Gear AND Linked Renewals + Live Formulas (389 pt)
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    Text("CONNECTED PROJECT INSPECTOR")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(Color(hex: "#16A34A"))
                    Spacer()
                    Text("On Track ✓")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(Color(hex: "#15803D"))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color(hex: "#DCFCE7")))
                }

                Text("Home Office Setup")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(theme.primaryText)

                HStack(spacing: 8) {
                    LiveTotalMetricTile(title: "LINKED GEAR", amount: "$7,825", sub: "3 items", accentHex: "#0D9488")
                    LiveTotalMetricTile(title: "RENEWALS", amount: "$66/mo", sub: "2 tools", accentHex: "#4F46E5")
                    LiveTotalMetricTile(title: "BUDGET LEFT", amount: "+$675", sub: "Of $8,500", accentHex: "#16A34A")
                }

                Text("LINKED FROM HOME & GEAR")
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(0.7)
                    .foregroundStyle(theme.mutedText)

                VStack(spacing: 7) {
                    LinkedPhotoItemRow(image: assets.chair, title: "Eames Lounge Chair", subtitle: "Home & Gear · Insured", price: "$5,495")
                    LinkedPhotoItemRow(image: assets.ashCredenza, title: "Ash Media Credenza", subtitle: "Home & Gear · Storage", price: "$1,850")
                    LinkedPhotoItemRow(image: assets.brassLamp, title: "Brass Desk Lamp", subtitle: "Home & Gear · Lighting", price: "$480")
                }

                Text("LINKED FROM SUBSCRIPTIONS")
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(0.7)
                    .foregroundStyle(theme.mutedText)

                VStack(spacing: 7) {
                    ForEach([subs[2], subs[3]]) { row in
                        HStack(spacing: 9) {
                            SubscriptionLogoAvatar(row: row, size: 26, theme: theme)
                            Text(row.name)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(theme.primaryText)
                            Spacer()
                            Text(row.renewalText)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(theme.secondaryText)
                            Text(String(format: "$%.0f/mo", row.monthlyAmount))
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(Color(hex: "#4F46E5"))
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(theme.hairline, lineWidth: 0.7))
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(width: 389)
            .background(theme.inspectorBg)
        }
    }
}

/// iPad Slide 05: Swift Charts & Spreadsheets
struct IPadWorkspace05ChartsAndSpreadsheets: View {
    let assets: KitAssets
    let theme = SlideTheme(isDark: false)

    var body: some View {
        let subs = makeSubscriptionsSample(assets)
        HStack(spacing: 0) {
            ThreeColumnSidebar(isMac: false, selected: .subscriptions, syncSelected: false, theme: theme, appIcon: assets.appIcon, width: 206)
            Rectangle().fill(theme.hairline).frame(width: 1)

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    HStack(spacing: 9) {
                        CollectionIconBadge(collection: .subscriptions, size: 26)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Subscriptions")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(theme.primaryText)
                            Text("5 items · $284.00/mo · $3,408/yr")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(theme.mutedText)
                        }
                    }
                    Spacer()
                    HStack(spacing: 5) {
                        Image(systemName: "tablecells.badge.ellipsis")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Numbers & Excel Sync")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(Color(hex: "#15803D"))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color(hex: "#DCFCE7")))
                    .fixedSize(horizontal: true, vertical: false)

                    SixViewSegmentedBar(active: .charts, theme: theme, compact: true)
                }

                HStack(spacing: 14) {
                    MonthlySpendBarChartCard(theme: theme, chartHeight: 162)
                        .frame(maxWidth: .infinity)
                    CategorySpendDonutChartCard(theme: theme, chartSize: 150)
                        .frame(maxWidth: .infinity)
                }

                SubscriptionsSpreadsheetTable(rows: subs, theme: theme)

                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(width: 885)
            .background(Color(hex: "#F8FAFC"))
        }
    }
}

/// iPad Slide 06: Private QR Device Sync
struct IPadWorkspace06QRSync: View {
    let assets: KitAssets
    let theme = SlideTheme(isDark: false)

    var body: some View {
        HStack(spacing: 0) {
            ThreeColumnSidebar(isMac: false, selected: nil, syncSelected: true, theme: theme, appIcon: assets.appIcon, width: 206)
            Rectangle().fill(theme.hairline).frame(width: 1)

            QRSyncTwoColumnPane(assets: assets, theme: theme, paneWidth: 885)
        }
    }
}

/// iPad Slide 07: Obsidian Dark — Offline First & Face ID Vault
struct IPadWorkspace07DarkVault: View {
    let assets: KitAssets
    let theme = SlideTheme(isDark: true)

    var body: some View {
        HStack(spacing: 0) {
            ThreeColumnSidebar(isMac: false, selected: .privateVault, syncSelected: false, theme: theme, appIcon: assets.appIcon, width: 206)
            Rectangle().fill(theme.hairline).frame(width: 1)

            DarkVaultMainPane(biometricName: "Face ID", biometricIcon: "faceid", theme: theme, paneWidth: 885)
        }
    }
}

// MARK: - Slide Render Orchestrator

@MainActor
func renderSlide<V: View>(
    _ view: V,
    widthPt: CGFloat,
    heightPt: CGFloat,
    scale: CGFloat,
    isDark: Bool,
    to outputURL: URL
) throws {
    let root = view
        .frame(width: widthPt, height: heightPt)
        .environment(\.colorScheme, isDark ? .dark : .light)

    let renderer = ImageRenderer(content: root)
    renderer.scale = scale
    renderer.isOpaque = true

    guard let cgImage = renderer.cgImage else {
        throw NSError(
            domain: "MinimalistAppStoreKit",
            code: 20,
            userInfo: [NSLocalizedDescriptionKey: "ImageRenderer returned nil CGImage for \(outputURL.lastPathComponent)"]
        )
    }

    let expectedW = Int((widthPt * scale).rounded())
    let expectedH = Int((heightPt * scale).rounded())
    guard cgImage.width == expectedW && cgImage.height == expectedH else {
        throw NSError(
            domain: "MinimalistAppStoreKit",
            code: 21,
            userInfo: [NSLocalizedDescriptionKey: "Dimension mismatch on \(outputURL.lastPathComponent): got \(cgImage.width)x\(cgImage.height), expected \(expectedW)x\(expectedH)"]
        )
    }

    try writeOpaqueSRGBPNG(cgImage, isDark: isDark, to: outputURL)
}

func deleteLegacyNumberedPNGs(in directory: URL) throws {
    let prefixes = Set((1...10).map { String(format: "%02d_", $0) })
    let items = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
    for fileURL in items {
        let name = fileURL.lastPathComponent
        let prefix3 = String(name.prefix(3))
        if name.lowercased().hasSuffix(".png") && prefixes.contains(prefix3) {
            try FileManager.default.removeItem(at: fileURL)
        }
    }
}

@MainActor
func generateMinimalistAppStoreKit() throws {
    NSApplication.shared.setActivationPolicy(.prohibited)

    let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    let seedDir = repoRoot.appendingPathComponent("marketing/assets/seed-media", isDirectory: true)
    let macOutDir = repoRoot.appendingPathComponent("AppStoreConnectScreenshots/macOS-Mac-2880x1800", isDirectory: true)
    let iosOutDir = repoRoot.appendingPathComponent("AppStoreConnectScreenshots/iOS-iPhone-6.9", isDirectory: true)
    let ipadOutDir = repoRoot.appendingPathComponent("AppStoreConnectScreenshots/iPadOS-iPad-13", isDirectory: true)

    for dir in [macOutDir, iosOutDir, ipadOutDir] {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try deleteLegacyNumberedPNGs(in: dir)
    }

    let assets = KitAssets(
        appIcon: try loadRequiredImage(at: repoRoot.appendingPathComponent("Curio/Assets.xcassets/AppIcon.appiconset/icon_512x512@2x.png")),
        brandMarkDark: try loadRequiredImage(at: repoRoot.appendingPathComponent("website/assets/brand/mark-dark.svg")),
        espresso: try loadRequiredImage(at: seedDir.appendingPathComponent("object-espresso-machine.png")),
        chair: try loadRequiredImage(at: seedDir.appendingPathComponent("furniture-lounge-chair.png")),
        walnutTable: try loadRequiredImage(at: seedDir.appendingPathComponent("furniture-walnut-table.png")),
        travertineTable: try loadRequiredImage(at: seedDir.appendingPathComponent("furniture-travertine-table.png")),
        linenSofa: try loadRequiredImage(at: seedDir.appendingPathComponent("furniture-linen-sofa.png")),
        ashCredenza: try loadRequiredImage(at: seedDir.appendingPathComponent("furniture-ash-credenza.png")),
        brassLamp: try loadRequiredImage(at: seedDir.appendingPathComponent("furniture-brass-lamp.png")),
        logoAppleOne: try loadRequiredImage(at: seedDir.appendingPathComponent("logo-apple-one.png")),
        logoEquinox: try loadRequiredImage(at: seedDir.appendingPathComponent("logo-equinox.png")),
        logoQuickBooks: try loadRequiredImage(at: seedDir.appendingPathComponent("logo-quickbooks.png")),
        logoMsNow: try loadRequiredImage(at: seedDir.appendingPathComponent("logo-ms-now.png")),
        logoHubSpot: try loadRequiredImage(at: seedDir.appendingPathComponent("logo-hubspot.png")),
        qrPairing: makeQRCodeImage(payload: "curio-pair://v1?sid=8f4d2c10&hid=3a19f8e2&fp=q9LmX4vR8pT2kW7nZ1cB5yH3&name=Claires%20MacBook%20Pro"),
        code128Barcode: makeBarcode128Image(payload: "840192304912")
    )

    // 1. macOS-Mac-2880x1800 (1440 x 900 pt @ 2.0x = 2880 x 1800 px)
    let macSlides: [(String, Bool, String, String, AnyView)] = [
        (
            "01_Organize_Everything_Locally.png", false,
            "PERSONAL DATABASE",
            "Everything that matters, organized on your Mac.",
            AnyView(MacWorkspace01HomeGear(assets: assets))
        ),
        (
            "02_Six_Views_One_Click.png", false,
            "SIX INLINE VIEWS",
            "List, Gallery, Map, Table, Board, and Charts.",
            AnyView(MacWorkspace02SixViewsMaps(assets: assets))
        ),
        (
            "03_Custom_Fields_And_Structure.png", false,
            "25 FIELD TYPES",
            "Shape every collection around what you track.",
            AnyView(MacWorkspace03CustomFields(assets: assets))
        ),
        (
            "04_Linked_Items_And_Live_Totals.png", false,
            "LINKS & LIVE TOTALS",
            "Connect items. Totals update automatically.",
            AnyView(MacWorkspace04LinksAndTotals(assets: assets))
        ),
        (
            "05_Charts_And_Spreadsheets.png", false,
            "CHARTS & SPREADSHEETS",
            "Spot trends fast. Sync with Numbers & Excel.",
            AnyView(MacWorkspace05ChartsAndSpreadsheets(assets: assets))
        ),
        (
            "06_Private_QR_Device_Sync.png", false,
            "NO-ACCOUNT SYNC",
            "Pair Mac, iPhone, and iPad with a QR scan.",
            AnyView(MacWorkspace06QRSync(assets: assets))
        ),
        (
            "07_Offline_And_TouchID_Vault.png", true,
            "PRIVATE BY DEFAULT",
            "Offline first. Locked with Touch ID.",
            AnyView(MacWorkspace07DarkVault(assets: assets))
        )
    ]

    for (filename, isDark, eyebrow, headline, content) in macSlides {
        let theme = SlideTheme(isDark: isDark)
        let stage = EditorialSlideStage(
            theme: theme,
            eyebrow: eyebrow,
            headline: headline,
            eyebrowSize: 12.5,
            headlineSize: 38,
            topMargin: 44,
            headlineToDeviceSpacing: 32
        ) {
            MacLiquidGlassWindow(theme: theme) {
                content
            }
        }
        let outURL = macOutDir.appendingPathComponent(filename)
        try renderSlide(stage, widthPt: 1440, heightPt: 900, scale: 2.0, isDark: isDark, to: outURL)
        print("Rendered Mac: \(outURL.path)")
    }

    // 2. iOS-iPhone-6.9 (440 x 956 pt @ 3.0x = 1320 x 2868 px)
    let iosSlides: [(String, Bool, String, String, String, AnyView)] = [
        (
            "01_Organize_Everything_Locally.png", false,
            "PERSONAL DATABASE",
            "Everything you care about,\nright on iPhone.",
            "Collections",
            AnyView(IPhoneScreen01Collections(assets: assets))
        ),
        (
            "02_Gallery_And_Apple_Maps.png", false,
            "SIX VIEWS",
            "Galleries, Maps, Boards,\nand Charts in one tap.",
            "Collections",
            AnyView(IPhoneScreen02MapsAndViews(assets: assets))
        ),
        (
            "03_Barcode_Scanner_AutoFill.png", false,
            "BARCODE SCANNER",
            "Point your camera.\nAuto-fill details offline.",
            "Collections",
            AnyView(IPhoneScreen03BarcodeScanner(assets: assets))
        ),
        (
            "04_Linked_Items_And_Live_Totals.png", false,
            "LIVE TOTALS",
            "Track renewals, budgets,\nand linked items live.",
            "Collections",
            AnyView(IPhoneScreen04LiveTotals(assets: assets))
        ),
        (
            "05_Interactive_Charts_And_Tables.png", false,
            "CHARTS & TABLES",
            "See patterns and totals\nat a glance.",
            "Collections",
            AnyView(IPhoneScreen05ChartsAndTables(assets: assets))
        ),
        (
            "06_Private_QR_Device_Sync.png", false,
            "NO-ACCOUNT SYNC",
            "Sync iPhone, iPad, and Mac\nwith a QR scan.",
            "Sync",
            AnyView(IPhoneScreen06QRSync(assets: assets))
        ),
        (
            "07_Offline_And_FaceID_Vault.png", true,
            "PRIVATE BY DEFAULT",
            "Offline first.\nLocked with Face ID.",
            "Collections",
            AnyView(IPhoneScreen07DarkVault(assets: assets))
        )
    ]

    for (filename, isDark, eyebrow, headline, tab, content) in iosSlides {
        let theme = SlideTheme(isDark: isDark)
        let stage = EditorialSlideStage(
            theme: theme,
            eyebrow: eyebrow,
            headline: headline,
            eyebrowSize: 11.5,
            headlineSize: 27,
            topMargin: 42,
            headlineToDeviceSpacing: 26
        ) {
            IPhone18ProMaxBezel(theme: theme, activeTab: tab) {
                content
            }
        }
        let outURL = iosOutDir.appendingPathComponent(filename)
        try renderSlide(stage, widthPt: 440, heightPt: 956, scale: 3.0, isDark: isDark, to: outURL)
        print("Rendered iPhone 6.9\": \(outURL.path)")
    }

    // 3. iPadOS-iPad-13 (1376 x 1032 pt @ 2.0x = 2752 x 2064 px)
    let ipadSlides: [(String, Bool, String, String, AnyView)] = [
        (
            "01_Three_Column_Workspace.png", false,
            "BUILT FOR IPAD",
            "A spacious three-column home for everything you track.",
            AnyView(IPadWorkspace01ThreeColumn(assets: assets))
        ),
        (
            "02_Gallery_Maps_And_Boards.png", false,
            "SIX VIEWS",
            "Switch effortlessly between Gallery, Map, Board, and List.",
            AnyView(IPadWorkspace02MapsAndViews(assets: assets))
        ),
        (
            "03_Barcode_And_Custom_Fields.png", false,
            "SCANNER & 25 FIELD TYPES",
            "Scan barcodes, pin maps, and tailor every field.",
            AnyView(IPadWorkspace03BarcodeAndFields(assets: assets))
        ),
        (
            "04_Linked_Items_And_Live_Totals.png", false,
            "LINKS & FORMULAS",
            "Connect projects, gear, and renewals automatically.",
            AnyView(IPadWorkspace04ConnectedProjects(assets: assets))
        ),
        (
            "05_Swift_Charts_And_Spreadsheets.png", false,
            "CHARTS & SPREADSHEETS",
            "Visualize trends and sync cleanly with Numbers & Excel.",
            AnyView(IPadWorkspace05ChartsAndSpreadsheets(assets: assets))
        ),
        (
            "06_Private_QR_Device_Sync.png", false,
            "NO-ACCOUNT SYNC",
            "Keep iPad, iPhone, and Mac in sync via QR.",
            AnyView(IPadWorkspace06QRSync(assets: assets))
        ),
        (
            "07_Offline_And_FaceID_Vault.png", true,
            "PRIVATE BY DEFAULT",
            "Offline first. Locked with Face ID.",
            AnyView(IPadWorkspace07DarkVault(assets: assets))
        )
    ]

    for (filename, isDark, eyebrow, headline, content) in ipadSlides {
        let theme = SlideTheme(isDark: isDark)
        let stage = EditorialSlideStage(
            theme: theme,
            eyebrow: eyebrow,
            headline: headline,
            eyebrowSize: 12.5,
            headlineSize: 36,
            topMargin: 44,
            headlineToDeviceSpacing: 30
        ) {
            IPadPro13LandscapeBezel(theme: theme) {
                content
            }
        }
        let outURL = ipadOutDir.appendingPathComponent(filename)
        try renderSlide(stage, widthPt: 1376, heightPt: 1032, scale: 2.0, isDark: isDark, to: outURL)
        print("Rendered iPad Pro 13\": \(outURL.path)")
    }

    print("✅ Successfully rendered all 21 minimalist App Store screenshots.")
}

try MainActor.assumeIsolated {
    try generateMinimalistAppStoreKit()
}
