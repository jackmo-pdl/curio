#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

// Curio for Apple Watch — Crisp Pure watchOS Interface Screenshot Generator
//
// Generates unframed, full-bleed 24-bit opaque sRGB PNGs (`hasAlpha: no`):
// 1. AppStoreConnectScreenshots/watchOS-Watch-Ultra-49mm/        (422 x 514 px @2x, 144 DPI — App Store Connect Ultra 49mm spec)
// 2. AppStoreConnectScreenshots/watchOS-Watch-Series-46mm/       (416 x 496 px @2x, 144 DPI — App Store Connect Series 46mm spec)
// 3. AppStoreConnectScreenshots/watchOS-Watch-Ultra-HiRes-6x/    (1266 x 1542 px @6x vector render — crystal-clear desktop/Figma preview)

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

func writeOpaquePNG(_ cgImage: CGImage, dpi: CGFloat = 144.0, to url: URL) throws {
    let w = cgImage.width
    let h = cgImage.height
    guard let sRGB = CGColorSpace(name: CGColorSpace.sRGB),
          let opaqueCtx = CGContext(
              data: nil,
              width: w,
              height: h,
              bitsPerComponent: 8,
              bytesPerRow: w * 4,
              space: sRGB,
              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
          ) else {
        throw NSError(domain: "GenerateWatchScreenshots", code: 1)
    }
    opaqueCtx.interpolationQuality = .none
    opaqueCtx.setShouldAntialias(false)
    opaqueCtx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1.0))
    opaqueCtx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    opaqueCtx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))

    guard let opaqueImage = opaqueCtx.makeImage(),
          let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "GenerateWatchScreenshots", code: 2)
    }

    let pixelsPerMeter = Int((dpi / 0.0254).rounded())
    let properties: [CFString: Any] = [
        kCGImagePropertyHasAlpha: false,
        kCGImagePropertyDPIWidth: dpi,
        kCGImagePropertyDPIHeight: dpi,
        kCGImagePropertyPNGDictionary: [
            kCGImagePropertyPNGXPixelsPerMeter: pixelsPerMeter,
            kCGImagePropertyPNGYPixelsPerMeter: pixelsPerMeter
        ]
    ]
    CGImageDestinationAddImage(dest, opaqueImage, properties as CFDictionary)
    guard CGImageDestinationFinalize(dest) else {
        throw NSError(domain: "GenerateWatchScreenshots", code: 3)
    }
}

// MARK: - Pixel-Grid-Aligned watchOS Native Chrome Primitives

enum WatchHeaderLeading {
    case rootTitle(String, accentHex: String?)
    case back(String, accentHex: String?)
    case close(String)
}

struct WatchScreenShell<Content: View>: View {
    let header: WatchHeaderLeading
    var showInfoButton: Bool = false
    var clockText: String = "10:09"
    var pageIndicator: (current: Int, total: Int)? = nil
    var crownFocusHex: String? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack(alignment: .top) {
            Color.black

            VStack(alignment: .leading, spacing: 5) {
                topBar
                    .padding(.horizontal, 14)
                    .padding(.top, 8)

                content()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
            }

            if let page = pageIndicator {
                VStack(spacing: 4) {
                    ForEach(0..<page.total, id: \.self) { idx in
                        Circle()
                            .fill(idx == page.current ? Color.white : Color.white.opacity(0.30))
                            .frame(width: idx == page.current ? 5 : 4, height: idx == page.current ? 5 : 4)
                    }
                }
                .padding(.vertical, 5)
                .padding(.horizontal, 2)
                .background(Color.white.opacity(0.08), in: Capsule())
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                .padding(.trailing, 2)
                .padding(.top, 18)
            }

            if let focusHex = crownFocusHex {
                Capsule()
                    .fill(Color(hex: focusHex))
                    .frame(width: 3, height: 34)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(.trailing, 2)
                    .padding(.top, 44)
            }
        }
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder
    private var topBar: some View {
        HStack(spacing: 6) {
            switch header {
            case .rootTitle(let title, let hex):
                Text(title)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(hex.map { Color(hex: $0) } ?? .white)
                    .lineLimit(1)

            case .back(let title, let hex):
                ZStack {
                    Circle()
                        .fill(Color(hex: "#242429"))
                        .frame(width: 22, height: 22)
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.95))
                }
                Text(title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(hex.map { Color(hex: $0) } ?? .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

            case .close(let title):
                ZStack {
                    Circle()
                        .fill(Color(hex: "#242429"))
                        .frame(width: 22, height: 22)
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.95))
                }
                Text(title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if showInfoButton {
                ZStack {
                    Circle()
                        .fill(Color(hex: "#242429"))
                        .frame(width: 20, height: 20)
                    Image(systemName: "info")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.88))
                }
            }

            Text(clockText)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Color.white.opacity(0.90))
        }
        .frame(height: 22)
    }
}

struct WatchChevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(Color.white.opacity(0.42))
    }
}

struct WatchPlatterRow<Content: View>: View {
    var tintHex: String? = nil
    var verticalPadding: CGFloat = 6
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(.horizontal, 10)
            .padding(.vertical, verticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(tintHex.map { Color(hex: $0).opacity(0.22) } ?? Color(hex: "#1C1C21"))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        tintHex.map { Color(hex: $0).opacity(0.40) } ?? Color.white.opacity(0.08),
                        lineWidth: 0.5
                    )
            )
    }
}

struct WatchInfoDisclosureRow: View {
    let label: String

    var body: some View {
        WatchPlatterRow(verticalPadding: 6) {
            HStack(spacing: 6) {
                Image(systemName: "info.circle")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.68))
                Text(label)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.90))
                    .lineLimit(1)
                Spacer(minLength: 4)
                WatchChevron()
            }
        }
    }
}

struct WatchProminentButton: View {
    let title: String
    let icon: String
    let hex: String
    var textColor: Color = .white
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: compact ? 11 : 12, weight: .bold))
            Text(title)
                .font(.system(size: compact ? 12 : 13, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .foregroundStyle(textColor)
        .frame(maxWidth: .infinity)
        .padding(.vertical, compact ? 7 : 8)
        .padding(.horizontal, 8)
        .background(
            Capsule()
                .fill(Color(hex: hex))
        )
    }
}

struct WatchSecondaryPillButton: View {
    let title: String
    let icon: String
    var iconHex: String? = nil
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: compact ? 11 : 12, weight: .semibold))
                .foregroundStyle(iconHex.map { Color(hex: $0) } ?? .white)
            Text(title)
                .font(.system(size: compact ? 12 : 12, weight: .medium, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, compact ? 7 : 8)
        .padding(.horizontal, 8)
        .background(Color(hex: "#242429"), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5))
    }
}

struct WatchCircularGauge: View {
    let progress: Double
    let accentHex: String
    let icon: String
    var size: CGFloat = 44
    var centerText: String? = nil

    var body: some View {
        ZStack {
            Circle()
                .trim(from: 0.14, to: 0.86)
                .stroke(Color(hex: accentHex).opacity(0.24), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                .rotationEffect(.degrees(90))

            Circle()
                .trim(from: 0.14, to: 0.14 + 0.72 * min(max(progress, 0), 1))
                .stroke(Color(hex: accentHex), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                .rotationEffect(.degrees(90))

            if let centerText {
                VStack(spacing: 0) {
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color(hex: accentHex))
                    Text(centerText)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
            } else {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color(hex: accentHex))
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - 10 Pure CurioWatch & CurioWatchWidgets Interface Screens

enum WatchShotID: Int, CaseIterable {
    case workspaceHome = 1
    case wristWorkflows = 2
    case collectionRollup = 3
    case checklistTracker = 4
    case digitalCrownDial = 5
    case liveStopwatch = 6
    case encryptedVault = 7
    case localHealth = 8
    case safetySync = 9
    case complicationsStack = 10

    var filename: String {
        switch self {
        case .workspaceHome: return "01_Watch_Workspace_Home.png"
        case .wristWorkflows: return "02_One_Tap_Wrist_Workflows.png"
        case .collectionRollup: return "03_Collection_Rollup_Gauge.png"
        case .checklistTracker: return "04_Wrist_Checklist_Tracker.png"
        case .digitalCrownDial: return "05_Digital_Crown_Dial_Editor.png"
        case .liveStopwatch: return "06_Live_Duration_Stopwatch.png"
        case .encryptedVault: return "07_Encrypted_Vault_And_Secrets.png"
        case .localHealth: return "08_Local_Health_And_Sensors.png"
        case .safetySync: return "09_PostQuantum_Safety_Sync.png"
        case .complicationsStack: return "10_Watch_Complications_Smart_Stack.png"
        }
    }
}

struct WatchAppShotView: View {
    let shot: WatchShotID

    var body: some View {
        switch shot {
        case .workspaceHome:
            screen01WorkspaceHome
        case .wristWorkflows:
            screen02WristWorkflows
        case .collectionRollup:
            screen03CollectionRollup
        case .checklistTracker:
            screen04ChecklistTracker
        case .digitalCrownDial:
            screen05DigitalCrownDial
        case .liveStopwatch:
            screen06LiveStopwatch
        case .encryptedVault:
            screen07EncryptedVault
        case .localHealth:
            screen08LocalHealth
        case .safetySync:
            screen09SafetySync
        case .complicationsStack:
            screen10ComplicationsStack
        }
    }

    // 01: WatchRootView — Root NavigationSplitView Source List
    private var screen01WorkspaceHome: some View {
        WatchScreenShell(header: .rootTitle("Curio", accentHex: "#38BDF8")) {
            VStack(alignment: .leading, spacing: 5) {
                WatchPlatterRow(tintHex: "#FF9500", verticalPadding: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: "stopwatch.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color(hex: "#FF9500"))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Deep Work")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text("24:18")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(Color(hex: "#FF9500"))
                        }
                        Spacer()
                        WatchChevron()
                    }
                }

                WatchPlatterRow(verticalPadding: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: "bolt.circle.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(Color(hex: "#32ADE6"))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Workflows")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                            Text("4 buttons")
                                .font(.system(size: 10))
                                .foregroundStyle(Color.white.opacity(0.65))
                        }
                        Spacer()
                        WatchChevron()
                    }
                }

                Text("COLLECTIONS")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.52))
                    .padding(.leading, 4)
                    .padding(.top, 1)

                collectionRow(icon: "checkmark.circle.fill", hex: "#34C759", name: "Daily Habits", sub: "5 habits")
                collectionRow(icon: "clock.arrow.circlepath", hex: "#007AFF", name: "Subscriptions", sub: "12 documents")
                collectionRow(icon: "lock.fill", hex: "#FF2D55", name: "Logins & API Keys", sub: "Locked")
            }
        }
    }

    private func collectionRow(icon: String, hex: String, name: String, sub: String) -> some View {
        WatchPlatterRow(verticalPadding: 5) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(hex: hex))
                    .frame(width: 16)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(sub)
                        .font(.system(size: 10))
                        .foregroundStyle(Color.white.opacity(0.62))
                        .lineLimit(1)
                }
                Spacer()
                WatchChevron()
            }
        }
    }

    // 02: WatchWorkflowGridView — 2x2 1-Tap Wrist Workflow Grid
    private var screen02WristWorkflows: some View {
        WatchScreenShell(header: .back("Workflows", accentHex: "#32ADE6")) {
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "stopwatch.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color(hex: "#FF9500"))
                    Text("24:18")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                    Text("Deep Work")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.75))
                        .lineLimit(1)
                    Spacer()
                    WatchChevron()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color(hex: "#FF9500").opacity(0.22), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                HStack(spacing: 6) {
                    workflowTile(icon: "drop.fill", hex: "#32ADE6", title: "+1 Cup Water", sub: "Daily Habits")
                    workflowTile(icon: "checkmark.circle.fill", hex: "#34C759", title: "Toggle Habit", sub: "Daily Habits")
                }

                HStack(spacing: 6) {
                    workflowTile(icon: "stopwatch.fill", hex: "#FF9500", title: "Focus Timer", sub: "Focus & Timers")
                    workflowTile(icon: "mic.fill", hex: "#8B5CF6", title: "Quick Note", sub: "Studio & Gear")
                }

                HStack(spacing: 4) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Color(hex: "#32ADE6"))
                    Text("Add Wrist Button")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.90))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(Color(hex: "#1C1C21"), in: Capsule())
            }
        }
    }

    private func workflowTile(icon: String, hex: String, title: String, sub: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color(hex: hex))
            Spacer(minLength: 2)
            Text(title)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
            Text(sub)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.68))
                .lineLimit(1)
        }
        .padding(9)
        .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color(hex: hex).opacity(0.22))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Color(hex: hex).opacity(0.38), lineWidth: 0.5)
        )
    }

    // 03: WatchCollectionDetailView (Page 0) — Rollup Gauge & Quick Capture
    private var screen03CollectionRollup: some View {
        WatchScreenShell(
            header: .back("Daily Habits", accentHex: "#34C759"),
            pageIndicator: (current: 0, total: 2)
        ) {
            VStack(spacing: 7) {
                HStack(spacing: 10) {
                    WatchCircularGauge(
                        progress: 0.80,
                        accentHex: "#34C759",
                        icon: "checkmark.circle.fill",
                        size: 46
                    )

                    VStack(alignment: .leading, spacing: 2) {
                        Text("80%")
                            .font(.system(size: 23, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text("Done")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.72))
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(hex: "#34C759").opacity(0.20))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color(hex: "#34C759").opacity(0.42), lineWidth: 0.5)
                )

                WatchProminentButton(
                    title: "Quick Log Habit",
                    icon: "plus.circle.fill",
                    hex: "#34C759",
                    textColor: Color(hex: "#04240E"),
                    compact: true
                )

                WatchSecondaryPillButton(
                    title: "Start Stopwatch",
                    icon: "stopwatch.fill",
                    iconHex: "#FF9500",
                    compact: true
                )

                WatchPlatterRow(verticalPadding: 6) {
                    HStack {
                        Text("5 habits")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white)
                        Spacer()
                        WatchChevron()
                    }
                }
            }
            .padding(.trailing, 4)
        }
    }

    // 04: WatchCollectionDetailView (Page 1) — Interactive Checklist & Items
    private var screen04ChecklistTracker: some View {
        WatchScreenShell(
            header: .back("Daily Habits", accentHex: "#34C759"),
            pageIndicator: (current: 1, total: 2)
        ) {
            VStack(spacing: 5) {
                habitChecklistRow(checked: true, title: "30m Movement", subtitle: "Count: 7")
                habitChecklistRow(checked: true, title: "Hydrate (8 cups)", subtitle: "Count: 8")
                habitChecklistRow(checked: true, title: "Read 20 Pages", subtitle: "Count: 12")
                habitChecklistRow(checked: true, title: "Espresso", subtitle: "Count: 2")
                habitChecklistRow(checked: false, title: "Evening Journal", subtitle: "Count: 5")
            }
            .padding(.trailing, 4)
        }
    }

    private func habitChecklistRow(checked: Bool, title: String, subtitle: String) -> some View {
        WatchPlatterRow(verticalPadding: 5) {
            HStack(spacing: 8) {
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(checked ? Color(hex: "#34C759") : Color.white.opacity(0.38))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(Color.white.opacity(0.62))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                WatchChevron()
            }
        }
    }

    // 05: WatchFieldTrackerSheet — Digital Crown Numeric / Rating Dial
    private var screen05DigitalCrownDial: some View {
        WatchScreenShell(
            header: .close("Count"),
            crownFocusHex: "#34C759"
        ) {
            VStack(spacing: 8) {
                VStack(spacing: 3) {
                    Text("Hydrate (8 cups)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.70))
                        .lineLimit(1)
                    Text("8")
                        .font(.system(size: 38, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(hex: "#34C759").opacity(0.16))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color(hex: "#34C759").opacity(0.55), lineWidth: 1.0)
                )

                HStack(spacing: 8) {
                    ZStack {
                        Capsule()
                            .fill(Color(hex: "#25252B"))
                            .frame(height: 32)
                        Image(systemName: "minus")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    ZStack {
                        Capsule()
                            .fill(Color(hex: "#25252B"))
                            .frame(height: 32)
                        Image(systemName: "plus")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }

                WatchProminentButton(
                    title: "Save",
                    icon: "checkmark",
                    hex: "#34C759",
                    textColor: Color(hex: "#04240E")
                )
            }
            .padding(.top, 4)
            .padding(.trailing, 4)
        }
    }

    // 06: WatchStopwatchView — Live .timeInterval Session Logger
    private var screen06LiveStopwatch: some View {
        WatchScreenShell(
            header: .back("Stopwatch", accentHex: "#FF9500"),
            showInfoButton: true
        ) {
            VStack(spacing: 6) {
                VStack(spacing: 1) {
                    Text("Focus & Timers")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(hex: "#FF9500"))
                    Text("Deep Work")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.75))
                        .lineLimit(1)
                }

                Text("42:18")
                    .font(.system(size: 30, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(.vertical, 2)

                WatchProminentButton(
                    title: "Pause",
                    icon: "pause.fill",
                    hex: "#FF9500",
                    textColor: Color(hex: "#291200"),
                    compact: true
                )

                HStack(spacing: 6) {
                    HStack(spacing: 4) {
                        Image(systemName: "flag.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Color(hex: "#FBBF24"))
                        Text("Lap")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(Color(hex: "#25252B"), in: Capsule())

                    WatchProminentButton(
                        title: "Save",
                        icon: "checkmark",
                        hex: "#007AFF",
                        compact: true
                    )
                }

                WatchPlatterRow(verticalPadding: 6) {
                    HStack {
                        Text("Laps")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white)
                        Spacer()
                        Text("1")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.white.opacity(0.65))
                        WatchChevron()
                    }
                }
            }
        }
    }

    // 07: WatchDocumentDetailView — Calm Document Fields + Secret Mask + `ⓘ Security Details >`
    private var screen07EncryptedVault: some View {
        WatchScreenShell(
            header: .back("Prod DB Cluster", accentHex: nil)
        ) {
            VStack(spacing: 6) {
                WatchPlatterRow(verticalPadding: 6) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Host")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.60))
                            Text("pg-core-01.internal")
                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        WatchChevron()
                    }
                }

                WatchPlatterRow(verticalPadding: 6) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Username")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.60))
                            Text("db_admin")
                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        WatchChevron()
                    }
                }

                WatchPlatterRow(verticalPadding: 6) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Passphrase")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.60))
                            Text("••••••••••••")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.white)
                        }
                        Spacer()
                        ZStack {
                            Circle()
                                .fill(Color(hex: "#2C2C34"))
                                .frame(width: 26, height: 26)
                            Image(systemName: "key.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color(hex: "#FF2D55"))
                        }
                    }
                }

                WatchInfoDisclosureRow(label: "Security Details")
            }
        }
    }

    // 08: WatchHealthMappingView — Local Health Snapshot + `ⓘ Health Privacy >`
    private var screen08LocalHealth: some View {
        WatchScreenShell(header: .back("Health", accentHex: "#FF2D55")) {
            VStack(spacing: 6) {
                WatchPlatterRow(verticalPadding: 6) {
                    HStack(spacing: 7) {
                        Image(systemName: "heart.text.square.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(Color(hex: "#FF2D55"))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Log Into")
                                .font(.system(size: 10))
                                .foregroundStyle(Color.white.opacity(0.60))
                            Text("Health & Recovery")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                        Spacer()
                        WatchChevron()
                    }
                }

                WatchProminentButton(
                    title: "Log Today's Health",
                    icon: "waveform.path.ecg",
                    hex: "#FF2D55",
                    compact: true
                )

                VStack(spacing: 5) {
                    HStack(spacing: 5) {
                        healthMetricMini(label: "HR", value: "58 BPM", hex: "#FF2D55")
                        healthMetricMini(label: "HRV", value: "64 ms", hex: "#38BDF8")
                    }
                    HStack(spacing: 5) {
                        healthMetricMini(label: "Sleep", value: "7h 42m", hex: "#8B5CF6")
                        healthMetricMini(label: "Steps", value: "9,420", hex: "#34C759")
                    }
                }

                WatchInfoDisclosureRow(label: "Health Privacy")
            }
        }
    }

    private func healthMetricMini(label: String, value: String, hex: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(Color(hex: hex))
            Text(value)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: "#1C1C21"), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // 09: WatchPairingAndSyncView — Clean Sync & Linked Devices (`>` to Safety Code page)
    private var screen09SafetySync: some View {
        WatchScreenShell(
            header: .back("Sync & Vault", accentHex: "#007AFF"),
            showInfoButton: true
        ) {
            VStack(spacing: 6) {
                WatchPlatterRow(verticalPadding: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: "iphone")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color(hex: "#34C759"))
                            .frame(width: 16)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("iPhone 17 Pro Max")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text("482 910")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Color.white.opacity(0.66))
                        }
                        Spacer()
                        WatchChevron()
                    }
                }

                WatchSecondaryPillButton(
                    title: "Sync Now",
                    icon: "arrow.triangle.2.circlepath",
                    iconHex: "#38BDF8",
                    compact: true
                )

                WatchPlatterRow(verticalPadding: 6) {
                    HStack {
                        Text("Offline Mode")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white)
                        Spacer()
                        ZStack(alignment: .trailing) {
                            Capsule()
                                .fill(Color(hex: "#34C759"))
                                .frame(width: 30, height: 18)
                            Circle()
                                .fill(Color.white)
                                .frame(width: 14, height: 14)
                                .padding(.trailing, 2)
                        }
                    }
                }

                WatchPlatterRow(verticalPadding: 6) {
                    HStack {
                        Text("Sync Options")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white)
                        Spacer()
                        WatchChevron()
                    }
                }
            }
        }
    }

    // 10: CurioWatchWidgets — Modular Watch Face & Smart Stack Complications
    private var screen10ComplicationsStack: some View {
        ZStack {
            Color.black

            VStack(spacing: 7) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Color(hex: "#34C759"))
                            Text("HABITS · 80%")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(Color(hex: "#34C759"))
                        }
                        Text("TUE 1")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.70))
                    }
                    Spacer()
                    Text("10:09")
                        .font(.system(size: 29, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color(hex: "#34C759"))
                        Text("Daily Habits")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Spacer()
                        Text("80%")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(hex: "#34C759"))
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.14))
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [Color(hex: "#34C759"), Color(hex: "#32ADE6")],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: (geo.size.width * 0.80).rounded())
                        }
                    }
                    .frame(height: 6)

                    Text("Evening Journal")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.68))
                        .lineLimit(1)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(hex: "#1C1C22"))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5)
                )

                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(Color(hex: "#19191F"))
                        WatchCircularGauge(
                            progress: 0.80,
                            accentHex: "#34C759",
                            icon: "checkmark",
                            size: 48,
                            centerText: "80%"
                        )
                    }
                    .frame(width: 52, height: 52)

                    ZStack {
                        Circle()
                            .fill(Color(hex: "#26190B"))
                        Circle()
                            .strokeBorder(Color(hex: "#FF9500").opacity(0.50), lineWidth: 1.5)
                        VStack(spacing: 1) {
                            Image(systemName: "stopwatch.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color(hex: "#FF9500"))
                            Text("24:18")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white)
                        }
                    }
                    .frame(width: 52, height: 52)

                    ZStack {
                        Circle()
                            .fill(Color(hex: "#102330"))
                        Circle()
                            .strokeBorder(Color(hex: "#32ADE6").opacity(0.50), lineWidth: 1.5)
                        VStack(spacing: 1) {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(Color(hex: "#32ADE6"))
                            Text("+1 Cup")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                        }
                    }
                    .frame(width: 52, height: 52)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 10)
        }
        .environment(\.colorScheme, .dark)
    }
}

// MARK: - Renderer Entrypoint

@MainActor
func renderWatchScreen(
    shot: WatchShotID,
    widthPt: CGFloat,
    heightPt: CGFloat,
    scale: CGFloat,
    dpi: CGFloat,
    to url: URL
) throws {
    let view = WatchAppShotView(shot: shot)
        .frame(width: widthPt, height: heightPt)
        .clipped()
    let renderer = ImageRenderer(content: view)
    renderer.scale = scale
    renderer.isOpaque = true
    guard let cg = renderer.cgImage else {
        throw NSError(domain: "GenerateWatchScreenshots", code: 10)
    }
    try writeOpaquePNG(cg, dpi: dpi, to: url)
}

@MainActor
func generateAllWatchScreenshots() throws {
    NSApplication.shared.setActivationPolicy(.prohibited)

    let repoRoot = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
    let ascRoot = repoRoot.appendingPathComponent("AppStoreConnectScreenshots", isDirectory: true)
    let ultra49Dir = ascRoot.appendingPathComponent("watchOS-Watch-Ultra-49mm", isDirectory: true)
    let series46Dir = ascRoot.appendingPathComponent("watchOS-Watch-Series-46mm", isDirectory: true)
    let hiRes6xDir = ascRoot.appendingPathComponent("watchOS-Watch-Ultra-HiRes-6x", isDirectory: true)

    for dir in [ultra49Dir, series46Dir, hiRes6xDir] {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    for shot in WatchShotID.allCases {
        // App Store Connect official Watch Ultra 49mm (422 x 514 px @2x, 144 DPI Retina)
        try renderWatchScreen(
            shot: shot,
            widthPt: 211,
            heightPt: 257,
            scale: 2.0,
            dpi: 144.0,
            to: ultra49Dir.appendingPathComponent(shot.filename)
        )
        // App Store Connect official Watch Series 46mm (416 x 496 px @2x, 144 DPI Retina)
        try renderWatchScreen(
            shot: shot,
            widthPt: 208,
            heightPt: 248,
            scale: 2.0,
            dpi: 144.0,
            to: series46Dir.appendingPathComponent(shot.filename)
        )
        // High-Resolution @6x Vector Render (1266 x 1542 px) for zoomed Retina inspection, Figma, & web
        try renderWatchScreen(
            shot: shot,
            widthPt: 211,
            heightPt: 257,
            scale: 6.0,
            dpi: 144.0,
            to: hiRes6xDir.appendingPathComponent(shot.filename)
        )
    }

    print("✅ Generated 144-DPI Retina Watch screenshots: Ultra 49mm (422x514), Series 46mm (416x496), and HiRes @6x (1266x1542).")
}

try MainActor.assumeIsolated {
    try generateAllWatchScreenshots()
}
