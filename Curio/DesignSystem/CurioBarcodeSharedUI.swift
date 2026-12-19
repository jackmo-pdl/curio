import CurioCore
import SwiftUI
#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

// MARK: - 1. Plain-Language Copy & Progressive-Disclosure Guide Content

public enum CurioBarcodeFriendlyCopy {
    public static func friendlyTitle(for kind: BarcodeSymbologyKind) -> String {
        switch kind {
        case .auto: return "Automatic"
        case .qr: return "QR Code"
        case .code128: return "Code 128"
        case .ean13: return "EAN-13 / ISBN"
        case .upca: return "UPC-A"
        case .ean8: return "EAN-8"
        case .pdf417: return "PDF417"
        case .aztec: return "Aztec"
        }
    }

    public static func shortTitle(for kind: BarcodeSymbologyKind) -> String {
        switch kind {
        case .auto: return "Auto"
        case .qr: return "QR Code"
        case .code128: return "Code 128"
        case .ean13: return "EAN-13"
        case .upca: return "UPC-A"
        case .ean8: return "EAN-8"
        case .pdf417: return "PDF417"
        case .aztec: return "Aztec"
        }
    }

    public static func plainSubtitle(for kind: BarcodeSymbologyKind) -> String {
        switch kind {
        case .auto: return "Automatically picks QR Code, EAN-13/ISBN, UPC-A, or Code 128 from what you enter."
        case .qr: return "Typical use: Website links, Wi-Fi networks, deep links, and multi-line text."
        case .code128: return "Typical use: Equipment tags, SKUs, serial numbers, and inventory labels."
        case .ean13: return "Typical use: Books (ISBN-13) and 13-digit international retail products."
        case .upca: return "Typical use: 12-digit North American retail store products."
        case .ean8: return "Typical use: Short 8-digit barcodes on compact retail packaging."
        case .pdf417: return "Typical use: Shipping labels, warehouse manifests, boarding passes, and IDs."
        case .aztec: return "Typical use: Transit passes, airline boarding passes, and event tickets."
        }
    }

    public static func friendlyErrorMessage(for diagnosis: BarcodeValidationDiagnosis) -> String {
        switch diagnosis.resolvedSymbology {
        case .ean13:
            return "Enter 12 or 13 digits (the final check digit is calculated automatically)."
        case .upca:
            return "Enter 11 or 12 digits (the final check digit is calculated automatically)."
        case .ean8:
            return "Enter 7 or 8 digits (the final check digit is calculated automatically)."
        case .code128:
            return "Use standard letters, numbers, or symbols (up to 80 characters), or switch to QR Code."
        default:
            return "Enter a link, number, or label below to preview."
        }
    }

    public static let infoGuideSummary = "Scan barcodes to find or add items in your collections, or create crisp, scannable codes to copy and save — 100% offline on your device."

    public static let infoGuideSteps: [(heading: String, detail: String)] = [
        ("Scan from Camera or Image", "Use your camera, pick a photo or screenshot, paste from your clipboard, or drag an image into the window."),
        ("Automatic Format Detection", "Leave Format on Automatic and Curio selects QR Code for links, ISBN/UPC for product numbers, or a Standard Barcode for labels."),
        ("Private & Offline", "All scanning and image creation runs locally on your device using Apple Vision and Core Image with zero network requests.")
    ]
}

// MARK: - 2. Minimalistic Viewfinder Corner Guides Shape

public struct CurioBarcodeCornerBracketsShape: Shape {
    public var cornerRadius: CGFloat
    public var armLength: CGFloat

    public init(cornerRadius: CGFloat = 14, armLength: CGFloat = 18) {
        self.cornerRadius = cornerRadius
        self.armLength = armLength
    }

    public func path(in rect: CGRect) -> Path {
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

// MARK: - 3. Single-Surface Minimalistic Scannable Barcode Card

/// Renders a crisp, nearest-neighbor 1D or 2D barcode inside a single clean grouped card
/// matching Curio's 12pt Settings & Inspector cards (no double-nested card borders).
public struct CurioBarcodePreviewCard: View {
    public let payload: String
    public var symbology: BarcodeSymbologyKind
    public var qrCorrectionLevel: BarcodeQRCorrectionLevel
    public var displaySize: BarcodeDisplaySize
    public var showsActionRow: Bool
    public var onOpenInStudio: (() -> Void)?

    @Environment(\.colorScheme) private var colorScheme
    @State private var copiedNotice: String?

    public init(
        payload: String,
        symbology: BarcodeSymbologyKind = .auto,
        qrCorrectionLevel: BarcodeQRCorrectionLevel = .medium,
        displaySize: BarcodeDisplaySize = .standard,
        showsActionRow: Bool = true,
        onOpenInStudio: (() -> Void)? = nil
    ) {
        self.payload = payload
        self.symbology = symbology
        self.qrCorrectionLevel = qrCorrectionLevel
        self.displaySize = displaySize
        self.showsActionRow = showsActionRow
        self.onOpenInStudio = onOpenInStudio
    }

    private var diagnosis: BarcodeValidationDiagnosis {
        BarcodeEngine.validate(payload: payload, symbology: symbology)
    }

    private var imageMaxHeight: CGFloat {
        let is2D = diagnosis.resolvedSymbology.isTwoDimensional
        switch displaySize {
        case .compact: return is2D ? 96 : 58
        case .standard: return is2D ? 132 : 78
        case .large: return is2D ? 156 : 94
        }
    }

    public var body: some View {
        let diag = diagnosis
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(spacing: 0) {
            if diag.isValid,
               let cgImg = BarcodeEngine.renderCGImage(
                   payload: diag.normalizedPayload,
                   symbology: diag.resolvedSymbology,
                   qrCorrectionLevel: qrCorrectionLevel,
                   targetPixelWidth: 880
               ) {
                VStack(spacing: 10) {
                    Image(decorative: cgImg, scale: 1.0)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: imageMaxHeight)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.white)
                        )
                        .accessibilityLabel("\(CurioBarcodeFriendlyCopy.friendlyTitle(for: diag.resolvedSymbology)) for \(diag.normalizedPayload)")

                    HStack(spacing: 6) {
                        Text(CurioBarcodeFriendlyCopy.shortTitle(for: diag.resolvedSymbology))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)

                        Text("·")
                            .font(.system(size: 12))
                            .foregroundStyle(.tertiary)

                        Text(diag.normalizedPayload)
                            .font(.system(size: 12, weight: .regular, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)

                        if let copiedNotice {
                            Text("· \(copiedNotice)")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color(hex: "#34C759"))
                                .transition(.opacity)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
            } else if trimmed.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: symbology.isTwoDimensional ? "qrcode" : "barcode")
                        .font(.system(size: 24, weight: .regular))
                        .foregroundStyle(.tertiary)
                    Text("Enter content below to preview")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 112)
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 20, weight: .regular))
                        .foregroundStyle(.secondary)
                    Text(CurioBarcodeFriendlyCopy.friendlyErrorMessage(for: diag))
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: 108)
                .padding(.vertical, 12)
            }

            if showsActionRow && !trimmed.isEmpty {
                Divider()
                    .opacity(0.6)

                HStack(spacing: 8) {
                    if diag.isValid {
                        compactActionLink(title: "Copy Image", symbol: "photo.on.rectangle") {
                            CurioBarcodeClipboardHelper.copyPNG(
                                payload: diag.normalizedPayload,
                                symbology: diag.resolvedSymbology,
                                qrCorrectionLevel: qrCorrectionLevel
                            )
                            showCopied("Copied")
                        }
                    }

                    compactActionLink(title: "Copy Code", symbol: "doc.on.doc") {
                        CurioBarcodeClipboardHelper.copyText(diag.normalizedPayload.isEmpty ? trimmed : diag.normalizedPayload)
                        showCopied("Copied")
                    }

                    Spacer(minLength: 4)

                    if let onOpenInStudio {
                        compactActionLink(title: "Studio", symbol: "qrcode.viewfinder", accent: true) {
                            onOpenInStudio()
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(colorScheme == .dark ? Color.white.opacity(0.06) : Color.white)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    colorScheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.075),
                    lineWidth: 0.75
                )
        )
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.16 : 0.03),
            radius: 4,
            x: 0,
            y: 1.5
        )
    }

    private func compactActionLink(
        title: String,
        symbol: String,
        accent: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 11.5, weight: .medium))
                Text(title)
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(accent ? Color.accentColor : .secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func showCopied(_ label: String) {
        withAnimation(.easeInOut(duration: 0.16)) {
            copiedNotice = label
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            withAnimation(.easeOut(duration: 0.2)) {
                if copiedNotice == label {
                    copiedNotice = nil
                }
            }
        }
    }
}

// MARK: - 3B. Note Embedded Barcode Card (Hold/Right-Click Menu for Image / Data / Both) & Document Barcode Field Card (`i` Button Disclosure)

public struct CurioNoteEmbeddedBarcodeCard: View {
    public let payload: String
    public let symbology: BarcodeSymbologyKind
    public let displayMode: CurioNoteBarcodeDisplayMode
    public var onSelectDisplayMode: (CurioNoteBarcodeDisplayMode) -> Void
    public var onOpenInStudio: () -> Void
    public var onRemove: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    public init(
        payload: String,
        symbology: BarcodeSymbologyKind,
        displayMode: CurioNoteBarcodeDisplayMode = .imageOnly,
        onSelectDisplayMode: @escaping (CurioNoteBarcodeDisplayMode) -> Void,
        onOpenInStudio: @escaping () -> Void,
        onRemove: @escaping () -> Void
    ) {
        self.payload = payload
        self.symbology = symbology
        self.displayMode = displayMode
        self.onSelectDisplayMode = onSelectDisplayMode
        self.onOpenInStudio = onOpenInStudio
        self.onRemove = onRemove
    }

    private var diagnosis: BarcodeValidationDiagnosis {
        BarcodeEngine.validate(payload: payload, symbology: symbology)
    }

    public var body: some View {
        let diag = diagnosis
        let is2D = diag.resolvedSymbology.isTwoDimensional
        let maxImgH: CGFloat = is2D ? 118 : 68

        VStack(alignment: .leading, spacing: 10) {
            if displayMode != .dataOnly {
                if diag.isValid,
                   let cgImg = BarcodeEngine.renderCGImage(
                       payload: diag.normalizedPayload,
                       symbology: diag.resolvedSymbology,
                       targetPixelWidth: 880
                   ) {
                    Image(decorative: cgImg, scale: 1.0)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: maxImgH)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.white)
                        )
                }
            }

            if displayMode != .imageOnly {
                VStack(alignment: .leading, spacing: 3) {
                    Text(CurioBarcodeFriendlyCopy.friendlyTitle(for: diag.resolvedSymbology))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)

                    Text(diag.normalizedPayload.isEmpty ? payload : diag.normalizedPayload)
                        .font(.system(size: 13, weight: .regular, design: .monospaced))
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                }
                .padding(.horizontal, 4)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(colorScheme == .dark ? Color.white.opacity(0.06) : Color.primary.opacity(0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    colorScheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.075),
                    lineWidth: 0.75
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contextMenu {
            Menu("Display in Note") {
                ForEach(CurioNoteBarcodeDisplayMode.allCases) { mode in
                    Button {
                        onSelectDisplayMode(mode)
                    } label: {
                        if displayMode == mode {
                            Label(mode.displayName, systemImage: "checkmark")
                        } else {
                            Label(mode.displayName, systemImage: mode.symbolName)
                        }
                    }
                }
            }

            Divider()

            if diag.isValid {
                Button {
                    CurioBarcodeClipboardHelper.copyPNG(
                        payload: diag.normalizedPayload,
                        symbology: diag.resolvedSymbology
                    )
                } label: {
                    Label("Copy Barcode Image", systemImage: "photo.on.rectangle")
                }
            }

            Button {
                CurioBarcodeClipboardHelper.copyText(diag.normalizedPayload.isEmpty ? payload : diag.normalizedPayload)
            } label: {
                Label("Copy Barcode Data", systemImage: "doc.on.doc")
            }

            Button {
                onOpenInStudio()
            } label: {
                Label("Open in Barcode Studio", systemImage: "qrcode.viewfinder")
            }

            Divider()

            Button(role: .destructive) {
                onRemove()
            } label: {
                Label("Remove Barcode", systemImage: "trash")
            }
        }
    }
}

public struct CurioDocumentBarcodeFieldCard: View {
    public let payload: String
    public var symbology: BarcodeSymbologyKind
    public var displaySize: BarcodeDisplaySize
    public var onOpenInStudio: (() -> Void)?

    @Environment(\.colorScheme) private var colorScheme
    @State private var showDataDetails: Bool = false
    @State private var didCopyData: Bool = false

    public init(
        payload: String,
        symbology: BarcodeSymbologyKind = .auto,
        displaySize: BarcodeDisplaySize = .standard,
        onOpenInStudio: (() -> Void)? = nil
    ) {
        self.payload = payload
        self.symbology = symbology
        self.displaySize = displaySize
        self.onOpenInStudio = onOpenInStudio
    }

    private var diagnosis: BarcodeValidationDiagnosis {
        BarcodeEngine.validate(payload: payload, symbology: symbology)
    }

    private var imageMaxHeight: CGFloat {
        let is2D = diagnosis.resolvedSymbology.isTwoDimensional
        switch displaySize {
        case .compact: return is2D ? 92 : 56
        case .standard: return is2D ? 124 : 74
        case .large: return is2D ? 148 : 88
        }
    }

    public var body: some View {
        let diag = diagnosis
        let parsed = BarcodePayloadParser.parse(payload, symbology: diag.resolvedSymbology)
        let codeString = diag.normalizedPayload.isEmpty ? payload : diag.normalizedPayload

        HStack(spacing: 10) {
            if diag.isValid,
               let cgImg = BarcodeEngine.renderCGImage(
                   payload: diag.normalizedPayload,
                   symbology: diag.resolvedSymbology,
                   targetPixelWidth: 880
               ) {
                Image(decorative: cgImg, scale: 1.0)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: imageMaxHeight)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color.white)
                    )
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "barcode")
                        .foregroundStyle(.secondary)
                    Text("Barcode")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 52)
            }

            Button {
                showDataDetails = true
            } label: {
                Image(systemName: "info.circle")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 32)
                    .background(
                        Circle()
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.05))
                    )
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Show Barcode Data")
            .popover(isPresented: $showDataDetails) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(CurioBarcodeFriendlyCopy.friendlyTitle(for: diag.resolvedSymbology))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.primary)
                        Spacer()
                        Button {
                            CurioBarcodeClipboardHelper.copyText(codeString)
                            didCopyData = true
                            Task { @MainActor in
                                try? await Task.sleep(nanoseconds: 1_300_000_000)
                                didCopyData = false
                            }
                        } label: {
                            Label(didCopyData ? "Copied" : "Copy", systemImage: didCopyData ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    Text(codeString)
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(Color.primary.opacity(0.05))
                        )

                    if parsed.isStructured && !parsed.allFields.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(parsed.allFields.prefix(6)) { item in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(item.label)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                    Spacer(minLength: 8)
                                    Text(item.isSensitive ? "••••••••" : item.value)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }

                    if let onOpenInStudio {
                        Button {
                            showDataDetails = false
                            onOpenInStudio()
                        } label: {
                            Label("Open in Barcode Studio", systemImage: "qrcode.viewfinder")
                                .font(.system(size: 12.5, weight: .medium))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                .padding(14)
                .frame(minWidth: 270, idealWidth: 300, maxWidth: 340)
                #if canImport(UIKit)
                .presentationCompactAdaptation(.popover)
                #endif
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(colorScheme == .dark ? Color.white.opacity(0.06) : Color.white)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    colorScheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.075),
                    lineWidth: 0.75
                )
        )
    }
}

// MARK: - 4. Cross-Platform Clipboard Helper

public enum CurioBarcodeClipboardHelper {
    public static func copyText(_ text: String) {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #elseif canImport(UIKit)
        UIPasteboard.general.string = text
        #endif
    }

    public static func copyPNG(
        payload: String,
        symbology: BarcodeSymbologyKind,
        qrCorrectionLevel: BarcodeQRCorrectionLevel = .medium
    ) {
        guard let pngData = BarcodeEngine.renderPNGData(
            payload: payload,
            symbology: symbology,
            qrCorrectionLevel: qrCorrectionLevel,
            targetPixelWidth: 1024
        ) else { return }

        #if canImport(AppKit)
        if let image = NSImage(data: pngData) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.writeObjects([image])
        }
        #elseif canImport(UIKit)
        if let image = UIImage(data: pngData) {
            UIPasteboard.general.image = image
        }
        #endif
    }
}

// MARK: - 5. Cross-Platform Dynamic S-Curve Scroll-Edge Fade (`curioSmoothScrollFade`)

private struct CurioDynamicScrollFadeState: Equatable, Sendable {
    var topProgress: CGFloat = 0
    var bottomProgress: CGFloat = 0
    var leadingProgress: CGFloat = 0
    var trailingProgress: CGFloat = 0

    private static func quantize(_ raw: CGFloat) -> CGFloat {
        let clamped = min(1.0, max(0.0, raw))
        return (clamped * 60.0).rounded() / 60.0
    }

    init() {}

    init(from geo: ScrollGeometry, rampDistance: CGFloat = 20.0) {
        let ramp = max(6.0, rampDistance)
        let topScrolled = geo.contentOffset.y + geo.contentInsets.top
        let bottomRem = (geo.contentSize.height + geo.contentInsets.bottom) - (geo.contentOffset.y + geo.containerSize.height)
        let leadScrolled = geo.contentOffset.x + geo.contentInsets.leading
        let trailRem = (geo.contentSize.width + geo.contentInsets.trailing) - (geo.contentOffset.x + geo.containerSize.width)

        self.topProgress = Self.quantize(topScrolled / ramp)
        self.bottomProgress = Self.quantize(bottomRem / ramp)
        self.leadingProgress = Self.quantize(leadScrolled / ramp)
        self.trailingProgress = Self.quantize(trailRem / ramp)
    }
}

private struct CurioSmoothScrollFadeModifier: ViewModifier {
    let axes: Axis.Set
    let fadeLength: CGFloat
    @State private var state = CurioDynamicScrollFadeState()

    private static func appendHermiteStops(
        into stops: inout [Gradient.Stop],
        fromAlpha: Double,
        toAlpha: Double,
        startLoc: CGFloat,
        endLoc: CGFloat
    ) {
        let span = max(0.0001, endLoc - startLoc)
        let samples: [CGFloat] = [0.0, 0.22, 0.45, 0.68, 0.86, 1.0]
        for t in samples {
            let s = Double(t * t * (3.0 - 2.0 * t))
            let a = fromAlpha + (toAlpha - fromAlpha) * s
            stops.append(.init(color: Color.black.opacity(min(1.0, max(0.0, a))), location: startLoc + span * t))
        }
    }

    private func axisGradientStops(
        startProgress: CGFloat,
        endProgress: CGFloat,
        containerSpan: CGFloat
    ) -> [Gradient.Stop] {
        guard containerSpan > 4 else {
            return [.init(color: .black, location: 0), .init(color: .black, location: 1)]
        }
        let ratio = min(0.36, max(0.02, fadeLength / containerSpan))
        var stops: [Gradient.Stop] = []

        if startProgress > 0.01 {
            let edgeAlpha = Double(max(0.0, 1.0 - startProgress))
            Self.appendHermiteStops(into: &stops, fromAlpha: edgeAlpha, toAlpha: 1.0, startLoc: 0.0, endLoc: ratio)
        } else {
            stops.append(.init(color: .black, location: 0.0))
        }

        if endProgress > 0.01 {
            let edgeAlpha = Double(max(0.0, 1.0 - endProgress))
            Self.appendHermiteStops(into: &stops, fromAlpha: 1.0, toAlpha: edgeAlpha, startLoc: 1.0 - ratio, endLoc: 1.0)
        } else {
            stops.append(.init(color: .black, location: 1.0))
        }
        return stops
    }

    func body(content: Content) -> some View {
        let topP = axes.contains(.vertical) ? state.topProgress : 0
        let botP = axes.contains(.vertical) ? state.bottomProgress : 0
        let leadP = axes.contains(.horizontal) ? state.leadingProgress : 0
        let trailP = axes.contains(.horizontal) ? state.trailingProgress : 0
        let hasV = topP > 0.01 || botP > 0.01
        let hasH = leadP > 0.01 || trailP > 0.01

        content
            .onScrollGeometryChange(for: CurioDynamicScrollFadeState.self) { geo in
                CurioDynamicScrollFadeState(from: geo, rampDistance: max(14.0, fadeLength * 0.85))
            } action: { _, next in
                state = next
            }
            .mask {
                GeometryReader { proxy in
                    if hasV && hasH {
                        LinearGradient(
                            stops: axisGradientStops(startProgress: topP, endProgress: botP, containerSpan: proxy.size.height),
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .mask(
                            LinearGradient(
                                stops: axisGradientStops(startProgress: leadP, endProgress: trailP, containerSpan: proxy.size.width),
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                    } else if hasV {
                        LinearGradient(
                            stops: axisGradientStops(startProgress: topP, endProgress: botP, containerSpan: proxy.size.height),
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    } else if hasH {
                        LinearGradient(
                            stops: axisGradientStops(startProgress: leadP, endProgress: trailP, containerSpan: proxy.size.width),
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    } else {
                        Color.black
                    }
                }
            }
    }
}

public extension View {
    /// Dynamically feathers any scrolled-out edges (`top`, `bottom`, `leading`, `trailing`) of a `ScrollView`
    /// using a smooth cubic Hermite S-curve alpha gradient (`100% -> 0%` opacity), eliminating hard clipped edges on any surface.
    func curioSmoothScrollFade(
        axes: Axis.Set = .vertical,
        fadeLength: CGFloat = 24
    ) -> some View {
        modifier(CurioSmoothScrollFadeModifier(axes: axes, fadeLength: fadeLength))
    }
}

// MARK: - 5. Cross-Platform Note Inline Rich Link Attributed-String Codec & Visual Note Block Views

public enum CurioNoteRichTextAttributedCodec {
    public static let linkTargetAttributeKey = NSAttributedString.Key("CurioNoteInlineLinkTargetURL")

    public static func makeAttributedString(from markdown: String) -> NSMutableAttributedString {
        let result = NSMutableAttributedString()
        for segment in CurioNoteInlineLinkCodec.parse(markdown) {
            guard !segment.text.isEmpty else { continue }
            var attrs: [NSAttributedString.Key: Any] = [:]
            if let target = segment.linkTarget, let encodedURL = target.encodedAttributeURL() {
                attrs[linkTargetAttributeKey] = encodedURL
                attrs[.link] = encodedURL
            }
            result.append(NSAttributedString(string: segment.text, attributes: attrs))
        }
        return result
    }

    public static func extractLinkRanges(from attributedString: NSAttributedString) -> [(range: NSRange, url: URL)] {
        let len = attributedString.length
        guard len > 0 else { return [] }
        var found: [(NSRange, URL)] = []
        attributedString.enumerateAttributes(in: NSRange(location: 0, length: len), options: []) { attrs, range, _ in
            guard range.length > 0 else { return }
            if let url = (attrs[linkTargetAttributeKey] as? URL)
                ?? (attrs[.link] as? URL)
                ?? ((attrs[.link] as? String).flatMap(URL.init(string:))) {
                found.append((range, url))
            }
        }
        return found
    }

    public static func serializeMarkdown(from attributedString: NSAttributedString) -> String {
        let len = attributedString.length
        guard len > 0 else { return "" }
        let rawNS = attributedString.string as NSString
        var segments: [CurioNoteInlineTextSegment] = []

        attributedString.enumerateAttributes(in: NSRange(location: 0, length: len), options: []) { attrs, range, _ in
            guard range.length > 0 else { return }
            let sub = rawNS.substring(with: range)
            if let url = (attrs[linkTargetAttributeKey] as? URL)
                ?? (attrs[.link] as? URL)
                ?? ((attrs[.link] as? String).flatMap(URL.init(string:))),
               let decoded = CurioNoteInlineLinkTarget.decode(from: url) {
                segments.append(CurioNoteInlineTextSegment(text: sub, linkTarget: decoded))
            } else {
                segments.append(CurioNoteInlineTextSegment(text: sub, linkTarget: nil))
            }
        }
        return CurioNoteInlineLinkCodec.serialize(segments)
    }

    public static func safeSplitLocation(in attributedString: NSAttributedString, proposedUTF16Location: Int) -> Int {
        let len = attributedString.length
        let clamped = min(max(0, proposedUTF16Location), len)
        guard clamped > 0 && clamped < len else { return clamped }

        var eff = NSRange(location: 0, length: 0)
        let linkVal = attributedString.attribute(linkTargetAttributeKey, at: clamped, effectiveRange: &eff)
            ?? attributedString.attribute(.link, at: clamped, effectiveRange: &eff)
        if linkVal != nil && eff.location < clamped && clamped < NSMaxRange(eff) {
            return NSMaxRange(eff)
        }
        return clamped
    }

    public static func splitMarkdown(
        from attributedString: NSAttributedString,
        at proposedUTF16Location: Int
    ) -> (before: String, after: String) {
        let len = attributedString.length
        let splitAt = safeSplitLocation(in: attributedString, proposedUTF16Location: proposedUTF16Location)
        let beforeAttr = attributedString.attributedSubstring(from: NSRange(location: 0, length: splitAt))
        let afterAttr = attributedString.attributedSubstring(from: NSRange(location: splitAt, length: len - splitAt))
        return (
            serializeMarkdown(from: beforeAttr).trimmingCharacters(in: .newlines),
            serializeMarkdown(from: afterAttr).trimmingCharacters(in: .newlines)
        )
    }
}
