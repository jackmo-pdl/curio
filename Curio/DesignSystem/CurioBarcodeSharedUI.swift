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
        case .dataMatrix: return "DataMatrix (ECC 200)"
        case .pdf417: return "PDF417"
        case .aztec: return "Aztec"
        case .code128: return "Code 128"
        case .gs1_128: return "GS1-128"
        case .ean13: return "EAN-13 / ISBN"
        case .upca: return "UPC-A"
        case .upce: return "UPC-E"
        case .ean8: return "EAN-8"
        case .itf14: return "ITF-14"
        case .code39: return "Code 39"
        case .code93: return "Code 93"
        case .codabar: return "Codabar"
        }
    }

    public static func shortTitle(for kind: BarcodeSymbologyKind) -> String {
        switch kind {
        case .auto: return "Auto"
        case .qr: return "QR Code"
        case .dataMatrix: return "DataMatrix"
        case .pdf417: return "PDF417"
        case .aztec: return "Aztec"
        case .code128: return "Code 128"
        case .gs1_128: return "GS1-128"
        case .ean13: return "EAN-13"
        case .upca: return "UPC-A"
        case .upce: return "UPC-E"
        case .ean8: return "EAN-8"
        case .itf14: return "ITF-14"
        case .code39: return "Code 39"
        case .code93: return "Code 93"
        case .codabar: return "Codabar"
        }
    }

    public static func plainSubtitle(for kind: BarcodeSymbologyKind) -> String {
        switch kind {
        case .auto: return "Automatically picks QR Code, EAN-13/ISBN, UPC, GS1-128, PDF417, or Code 128 from what you enter."
        case .qr: return "Typical use: Website links, Wi-Fi networks, payment QRs, smart-home setup, and multi-line text."
        case .dataMatrix: return "Typical use: Medical device UDI labels, electronics components, lab vials, and surgical instruments."
        case .pdf417: return "Typical use: Shipping manifests, airline boarding passes, and high-density structured transport labels."
        case .aztec: return "Typical use: Transit passes, rail and airline boarding passes, and event tickets."
        case .code128: return "Typical use: Equipment tags, SKUs, serial numbers, and inventory labels (auto A/B/C compression)."
        case .gs1_128: return "Typical use: Supply-chain & healthcare labels encoding GS1 Application Identifiers like (01) GTIN, (17) Expiry, and (10) Lot."
        case .ean13: return "Typical use: Books (ISBN-13, with optional 2/5-digit price add-on) and 13-digit international retail products."
        case .upca: return "Typical use: 12-digit North American retail store products."
        case .upce: return "Typical use: Zero-suppressed 8-digit North American retail barcodes on small cans and packages."
        case .ean8: return "Typical use: Short 8-digit barcodes on compact international retail packaging."
        case .itf14: return "Typical use: 14-digit GTIN outer corrugated shipping cartons with heavy bearer frame bars."
        case .code39: return "Typical use: Industrial, automotive, and defense asset tags (ISO/IEC 16388) with optional Mod-43 check character."
        case .code93: return "Typical use: Compact postal, electronic, and warehouse alphanumeric tags with dual Mod-47 verification."
        case .codabar: return "Typical use: Library books, blood-bank units, photo labs, and airbills framed by A–D start/stop guards."
        }
    }

    public static func friendlyErrorMessage(for diagnosis: BarcodeValidationDiagnosis) -> String {
        switch diagnosis.resolvedSymbology {
        case .ean13:
            return "Enter 12 or 13 digits (plus optional 2- or 5-digit add-on). The check digit is calculated automatically."
        case .upca:
            return "Enter 11 or 12 digits (the final check digit is calculated automatically)."
        case .upce:
            return "Enter 6–8 valid UPC-E digits (starting with 0 or 1) or a zero-suppressible 12-digit UPC-A."
        case .ean8:
            return "Enter 7 or 8 digits (the final check digit is calculated automatically)."
        case .itf14:
            return "Enter 13 or 14 digits (the final Mod-10 check digit is calculated automatically)."
        case .gs1_128:
            return "Enter GS1 Application Identifiers such as (01)09501101530003(17)280229(10)LOT1."
        case .code128:
            return "Use ASCII letters, numbers, or symbols (up to 80 characters), or switch to QR Code."
        case .code39:
            return "Use ASCII letters, numbers, or symbols (excluding '*', up to 64 characters)."
        case .code93:
            return "Use ASCII letters, numbers, or symbols (up to 72 characters)."
        case .codabar:
            return "Use digits 0–9 and - $ : / . + (with optional A–D start/stop characters)."
        case .pdf417, .dataMatrix:
            return diagnosis.statusMessage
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
    public var generationOptions: BarcodeGenerationOptions?
    public var displaySize: BarcodeDisplaySize
    public var showsActionRow: Bool
    public var containerCornerRadius: CGFloat
    public var containerPadding: CGFloat
    public var rendersOuterCardChrome: Bool
    public var onOpenInStudio: (() -> Void)?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var didCopyImageAction: Bool = false
    @State private var didCopyCodeAction: Bool = false

    public static var defaultContainerCornerRadius: CGFloat {
        #if canImport(UIKit)
        return 26
        #else
        return 18
        #endif
    }

    public init(
        payload: String,
        symbology: BarcodeSymbologyKind = .auto,
        qrCorrectionLevel: BarcodeQRCorrectionLevel = .medium,
        generationOptions: BarcodeGenerationOptions? = nil,
        displaySize: BarcodeDisplaySize = .standard,
        showsActionRow: Bool = true,
        containerCornerRadius: CGFloat = Self.defaultContainerCornerRadius,
        containerPadding: CGFloat = 12,
        rendersOuterCardChrome: Bool = true,
        onOpenInStudio: (() -> Void)? = nil
    ) {
        self.payload = payload
        self.symbology = symbology
        self.qrCorrectionLevel = qrCorrectionLevel
        self.generationOptions = generationOptions
        self.displaySize = displaySize
        self.showsActionRow = showsActionRow
        self.containerCornerRadius = containerCornerRadius
        self.containerPadding = containerPadding
        self.rendersOuterCardChrome = rendersOuterCardChrome
        self.onOpenInStudio = onOpenInStudio
    }

    /// Concentric inner radius (`r_inner = max(8, r_outer - inset)`) so barcode image corners track the enclosing section container proportionally.
    private var concentricImageCornerRadius: CGFloat {
        max(8, containerCornerRadius - containerPadding)
    }

    private var effectiveOptions: BarcodeGenerationOptions {
        if var opts = generationOptions {
            opts.qrCorrectionLevel = qrCorrectionLevel
            return opts
        }
        return BarcodeGenerationOptions(qrCorrectionLevel: qrCorrectionLevel)
    }

    private var diagnosis: BarcodeValidationDiagnosis {
        BarcodeEngine.validate(payload: payload, symbology: symbology, options: effectiveOptions)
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
                   options: effectiveOptions,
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
                            RoundedRectangle(cornerRadius: concentricImageCornerRadius, style: .continuous)
                                .fill(Color.white)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: concentricImageCornerRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: concentricImageCornerRadius, style: .continuous)
                                .strokeBorder(Color.black.opacity(0.06), lineWidth: 0.75)
                        )
                        .accessibilityLabel("\(CurioBarcodeFriendlyCopy.friendlyTitle(for: diag.resolvedSymbology)) for \(diag.normalizedPayload)")

                    Text(CurioBarcodeFriendlyCopy.friendlyTitle(for: diag.resolvedSymbology))
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, containerPadding)
                .padding(.vertical, containerPadding)
            } else if trimmed.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: symbology.isTwoDimensional ? "qrcode" : "barcode")
                        .font(CurioTypography.heroIcon.weight(.regular))
                        .foregroundStyle(.tertiary)
                    Text("Enter content below to preview")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 112)
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "info.circle")
                        .font(CurioTypography.featureIcon.weight(.regular))
                        .foregroundStyle(.secondary)
                    Text(CurioBarcodeFriendlyCopy.friendlyErrorMessage(for: diag))
                        .font(.subheadline)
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

                HStack(spacing: 16) {
                    if diag.isValid {
                        compactActionLink(
                            title: didCopyImageAction ? "Copied" : "Copy Image",
                            symbol: didCopyImageAction ? "checkmark" : "photo.on.rectangle",
                            isConfirmed: didCopyImageAction
                        ) {
                            CurioBarcodeClipboardHelper.copyPNG(
                                payload: diag.normalizedPayload,
                                symbology: diag.resolvedSymbology,
                                qrCorrectionLevel: qrCorrectionLevel,
                                options: effectiveOptions
                            )
                            triggerActionConfirmation($didCopyImageAction)
                        }
                    }

                    compactActionLink(
                        title: didCopyCodeAction ? "Copied" : "Copy Code",
                        symbol: didCopyCodeAction ? "checkmark" : "doc.on.doc",
                        isConfirmed: didCopyCodeAction
                    ) {
                        CurioBarcodeClipboardHelper.copyText(diag.normalizedPayload.isEmpty ? trimmed : diag.normalizedPayload)
                        triggerActionConfirmation($didCopyCodeAction)
                    }

                    Spacer(minLength: 4)

                    if let onOpenInStudio {
                        compactActionLink(title: "Studio", symbol: "qrcode.viewfinder") {
                            onOpenInStudio()
                        }
                    }
                }
                .padding(.horizontal, containerPadding)
                .padding(.vertical, 11)
            }
        }
        .background {
            if rendersOuterCardChrome {
                RoundedRectangle(cornerRadius: containerCornerRadius, style: .continuous)
                    .fill(previewCardFill)
            }
        }
        #if canImport(AppKit)
        .overlay {
            if rendersOuterCardChrome {
                RoundedRectangle(cornerRadius: containerCornerRadius, style: .continuous)
                    .strokeBorder(
                        colorScheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.075),
                        lineWidth: 0.75
                    )
            }
        }
        #endif
    }

    private var previewCardFill: Color {
        #if canImport(UIKit)
        return Color(.secondarySystemGroupedBackground)
        #else
        return colorScheme == .dark ? Color.white.opacity(0.06) : Color.white
        #endif
    }

    private func compactActionLink(
        title: String,
        symbol: String,
        isConfirmed: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.subheadline.weight(.medium))
                Text(title)
                    .font(.subheadline.weight(.medium))
            }
            .foregroundStyle(isConfirmed ? CurioSymbolMicroMotion.confirmGreen : Color.blue)
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func triggerActionConfirmation(_ flag: Binding<Bool>) {
        CurioSymbolMicroMotion.fireLightImpact()
        withAnimation(reduceMotion ? .easeOut(duration: 0.14) : CurioSymbolMicroMotion.quickSpring) {
            flag.wrappedValue = true
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            withAnimation(.easeOut(duration: 0.2)) {
                flag.wrappedValue = false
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
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.white)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }

            if displayMode != .imageOnly {
                VStack(alignment: .leading, spacing: 3) {
                    Text(CurioBarcodeFriendlyCopy.friendlyTitle(for: diag.resolvedSymbology))
                        .font(CurioTypography.captionMetaMedium)
                        .foregroundStyle(.secondary)

                    Text(diag.normalizedPayload.isEmpty ? payload : diag.normalizedPayload)
                        .font(CurioTypography.codeValue)
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                }
                .padding(.horizontal, 4)
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(colorScheme == .dark ? Color.white.opacity(0.06) : Color.primary.opacity(0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    colorScheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.075),
                    lineWidth: 0.75
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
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
        let codeString = diag.normalizedPayload.isEmpty ? payload : diag.normalizedPayload

        HStack(spacing: 10) {
            if diag.isValid,
               let cgImg = BarcodeEngine.renderCGImage(
                   payload: diag.normalizedPayload,
                   symbology: diag.resolvedSymbology,
                   targetPixelWidth: 880
               ) {
                if let onOpenInStudio {
                    Button(action: onOpenInStudio) {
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
                            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open in Barcode Studio")
                } else {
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
                }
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
                    .font(CurioTypography.featureIcon)
                    .foregroundStyle(.secondary)
                    .frame(width: 38, height: 38)
                    .background(
                        Circle()
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.06))
                    )
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Show Barcode Data")
            .popover(isPresented: $showDataDetails) {
                VStack(alignment: .leading, spacing: 13) {
                    HStack(spacing: 10) {
                        Text(CurioBarcodeFriendlyCopy.friendlyTitle(for: diag.resolvedSymbology))
                            .font(CurioTypography.sheetTitle)
                            .foregroundStyle(.primary)

                        Spacer()

                        Button {
                            CurioBarcodeClipboardHelper.copyText(codeString)
                            CurioSymbolMicroMotion.fireLightImpact()
                            didCopyData = true
                            Task { @MainActor in
                                try? await Task.sleep(nanoseconds: 1_200_000_000)
                                didCopyData = false
                            }
                        } label: {
                            Image(systemName: didCopyData ? "checkmark" : "doc.on.doc")
                                .font(CurioTypography.inlineActionIcon)
                                .foregroundStyle(didCopyData ? CurioSymbolMicroMotion.confirmGreen : .primary)
                                .frame(width: 36, height: 36)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.07))
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(didCopyData ? "Copied" : "Copy Barcode Data")
                    }

                    Text(codeString)
                        .font(CurioTypography.codeValue)
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                        )

                    if let onOpenInStudio {
                        Button {
                            showDataDetails = false
                            onOpenInStudio()
                        } label: {
                            Text("Open in Barcode Studio")
                                .font(CurioTypography.sheetTitle)
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 42)
                                .background(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .fill(Color(hex: "#007AFF"))
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(15)
                .frame(minWidth: 280, idealWidth: 312, maxWidth: 350)
                #if canImport(UIKit)
                .presentationCompactAdaptation(.popover)
                #endif
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(documentCardFill)
        )
        #if canImport(AppKit)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    colorScheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.075),
                    lineWidth: 0.75
                )
        )
        #endif
    }

    private var documentCardFill: Color {
        #if canImport(UIKit)
        return Color(.secondarySystemGroupedBackground)
        #else
        return colorScheme == .dark ? Color.white.opacity(0.06) : Color.white
        #endif
    }
}

// MARK: - 4. Cross-Platform Clipboard Helper

public enum CurioBarcodeClipboardHelper {
    public static func containsSensitiveBarcodeCredentials(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        let upper = trimmed.uppercased()
        return lower.hasPrefix("otpauth://")
            || lower.hasPrefix("curio-pair://")
            || (upper.hasPrefix("WIFI:") && upper.contains(";P:"))
            || upper.hasPrefix("MT:")
    }

    public static func copyText(_ text: String, forceSensitive: Bool = false) {
        let isSensitive = forceSensitive || containsSensitiveBarcodeCredentials(text)
        #if canImport(AppKit)
        let pb = NSPasteboard.general
        if isSensitive {
            let concealed = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
            let transient = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")
            let autoGen = NSPasteboard.PasteboardType("org.nspasteboard.AutoGeneratedType")
            _ = pb.prepareForNewContents(with: .currentHostOnly)
            pb.declareTypes([.string, concealed, transient, autoGen], owner: nil)
            pb.setString(text, forType: .string)
            pb.setData(Data(), forType: concealed)
            pb.setData(Data(), forType: transient)
            pb.setData(Data(), forType: autoGen)
            let snap = pb.changeCount
            DispatchQueue.main.asyncAfter(deadline: .now() + 45) {
                if NSPasteboard.general.changeCount == snap {
                    NSPasteboard.general.clearContents()
                }
            }
        } else {
            pb.clearContents()
            pb.setString(text, forType: .string)
        }
        #elseif canImport(UIKit)
        if isSensitive {
            UIPasteboard.general.setItems(
                [[UIPasteboard.typeAutomatic: text]],
                options: [
                    .localOnly: true,
                    .expirationDate: Date().addingTimeInterval(45)
                ]
            )
        } else {
            UIPasteboard.general.string = text
        }
        #endif
    }

    public static func copyPNG(
        payload: String,
        symbology: BarcodeSymbologyKind,
        qrCorrectionLevel: BarcodeQRCorrectionLevel = .medium,
        options: BarcodeGenerationOptions? = nil
    ) {
        guard let pngData = BarcodeEngine.renderPNGData(
            payload: payload,
            symbology: symbology,
            qrCorrectionLevel: qrCorrectionLevel,
            options: options,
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

    init(from geo: ScrollGeometry, axes: Axis.Set, rampDistance: CGFloat = 20.0) {
        let ramp = max(6.0, rampDistance)
        if axes.contains(.vertical) {
            let topScrolled = geo.contentOffset.y + geo.contentInsets.top
            let bottomRem = (geo.contentSize.height + geo.contentInsets.bottom) - (geo.contentOffset.y + geo.containerSize.height)
            self.topProgress = Self.quantize(topScrolled / ramp)
            self.bottomProgress = Self.quantize(bottomRem / ramp)
        } else {
            self.topProgress = 0
            self.bottomProgress = 0
        }
        if axes.contains(.horizontal) {
            let leadScrolled = geo.contentOffset.x + geo.contentInsets.leading
            let trailRem = (geo.contentSize.width + geo.contentInsets.trailing) - (geo.contentOffset.x + geo.containerSize.width)
            self.leadingProgress = Self.quantize(leadScrolled / ramp)
            self.trailingProgress = Self.quantize(trailRem / ramp)
        } else {
            self.leadingProgress = 0
            self.trailingProgress = 0
        }
    }
}

private struct CurioSmoothScrollFadeModifier: ViewModifier {
    let axes: Axis.Set
    let fadeLength: CGFloat
    @Environment(\.displayScale) private var displayScale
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
                CurioDynamicScrollFadeState(from: geo, axes: axes, rampDistance: max(14.0, fadeLength * 0.85))
            } action: { _, next in
                if next != state {
                    state = next
                }
            }
            .curioSynchronizeRetinaMaskScale(
                isActive: hasV || hasH,
                token: state,
                displayScale: displayScale
            )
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
        let afterAttr = attributedString.attributedSubstring(from: NSRange(splitAt..<(len)))
        return (
            serializeMarkdown(from: beforeAttr).trimmingCharacters(in: .newlines),
            serializeMarkdown(from: afterAttr).trimmingCharacters(in: .newlines)
        )
    }

    public static func sliceSelection(
        from attributedString: NSAttributedString,
        selectedRange: NSRange,
        paragraphBlockID: UUID
    ) -> CurioNoteSelectionSlice? {
        let len = attributedString.length
        guard len > 0 else { return nil }
        let rawNS = attributedString.string as NSString

        let start: Int
        let end: Int

        if selectedRange.length > 0 {
            let clampedStart = min(max(0, selectedRange.location), len)
            let clampedEnd = min(max(clampedStart, NSMaxRange(selectedRange)), len)
            var startEff = NSRange(location: 0, length: 0)
            let startLink = (clampedStart < len)
                ? (attributedString.attribute(linkTargetAttributeKey, at: clampedStart, effectiveRange: &startEff)
                    ?? attributedString.attribute(.link, at: clampedStart, effectiveRange: &startEff))
                : nil
            start = (startLink != nil && startEff.location < clampedStart && clampedStart < NSMaxRange(startEff))
                ? startEff.location
                : clampedStart
            end = safeSplitLocation(in: attributedString, proposedUTF16Location: clampedEnd)
        } else {
            let probe = min(max(0, selectedRange.location), max(0, len - 1))
            let lineRange = rawNS.lineRange(for: NSRange(location: probe, length: 0))
            var trimmedEnd = NSMaxRange(lineRange)
            while trimmedEnd > lineRange.location {
                let ch = rawNS.character(at: trimmedEnd - 1)
                if ch == 10 || ch == 13 {
                    trimmedEnd -= 1
                } else {
                    break
                }
            }
            start = lineRange.location
            end = trimmedEnd
        }

        guard end > start else { return nil }
        let beforeAttr = attributedString.attributedSubstring(from: NSRange(location: 0, length: start))
        let selAttr = attributedString.attributedSubstring(from: NSRange(location: start, length: end - start))
        let afterAttr = attributedString.attributedSubstring(from: NSRange(location: end, length: len - end))

        return CurioNoteSelectionSlice(
            paragraphBlockID: paragraphBlockID,
            beforeMarkdown: serializeMarkdown(from: beforeAttr),
            selectedPlainText: rawNS.substring(with: NSRange(location: start, length: end - start)),
            selectedMarkdown: serializeMarkdown(from: selAttr),
            afterMarkdown: serializeMarkdown(from: afterAttr)
        )
    }
}

// MARK: - 9. Empty Barcode Field "Generate Barcode…" CTA & Table Barcode Badge + Grouping Helper

public struct CurioEmptyBarcodeGenerateButton: View {
    public let onGenerate: () -> Void

    public init(onGenerate: @escaping () -> Void) {
        self.onGenerate = onGenerate
    }

    public var body: some View {
        Button(action: onGenerate) {
            HStack(spacing: 6) {
                Image(systemName: "barcode")
                    .font(CurioTypography.sectionHeader)
                Text("Generate Barcode…")
                    .font(CurioTypography.sectionHeader)
            }
            .foregroundStyle(Color.blue)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                Color.blue.opacity(0.12),
                in: Capsule(style: .continuous)
            )
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

public struct CurioTableBarcodeCellBadgeView: View {
    public let payload: String
    public let symbology: BarcodeSymbologyKind

    public init(payload: String, symbology: BarcodeSymbologyKind) {
        self.payload = payload
        self.symbology = symbology
    }

    public var body: some View {
        let resolvedSym = symbology == .auto ? BarcodeEngine.inferSymbology(for: payload) : symbology
        HStack(spacing: 7) {
            if let cgImg = BarcodeEngine.renderCGImage(
                payload: payload,
                symbology: resolvedSym,
                qrCorrectionLevel: .medium,
                targetPixelWidth: resolvedSym.isTwoDimensional ? 88 : 168
            ) {
                Image(decorative: cgImg, scale: 1.0)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: resolvedSym.isTwoDimensional ? 28 : 66, height: 24)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(Color.black.opacity(0.10), lineWidth: 0.6)
                    )
            } else {
                Image(systemName: "barcode")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Text(payload)
                .font(CurioTypography.codeSecondary.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
    }
}

public struct CurioTableDocumentSectionGroup: Identifiable {
    public let id: String
    public let title: String
    public let colorHex: String?
    public let documents: [DocumentRecord]
}

public enum CurioTableGroupingResolver {
    public static func defaultGroupField(in fields: [FieldDefinition]) -> FieldDefinition? {
        let selectFields = fields.filter { $0.kind == .select }
        if let conditionField = selectFields.first(where: { $0.name.localizedCaseInsensitiveContains("condition") }) {
            return conditionField
        }
        return nil
    }

    public static func buildSections(
        documents: [DocumentRecord],
        groupField: FieldDefinition,
        options: [PicklistOption]
    ) -> [CurioTableDocumentSectionGroup] {
        var buckets: [String: [DocumentRecord]] = [:]
        var emptyDocs: [DocumentRecord] = []

        for doc in documents {
            let raw = (doc.values[groupField.id]?.stringValue ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if raw.isEmpty {
                emptyDocs.append(doc)
            } else {
                buckets[raw, default: []].append(doc)
            }
        }

        var ordered: [CurioTableDocumentSectionGroup] = []
        var consumedKeys = Set<String>()

        for opt in options {
            if let matchedKey = buckets.keys.first(where: { $0.caseInsensitiveCompare(opt.name) == .orderedSame }),
               let items = buckets[matchedKey],
               !items.isEmpty {
                consumedKeys.insert(matchedKey)
                ordered.append(
                    CurioTableDocumentSectionGroup(
                        id: "opt:\(opt.name)",
                        title: opt.name,
                        colorHex: opt.colorHex,
                        documents: items
                    )
                )
            }
        }

        for extraKey in buckets.keys.sorted() where !consumedKeys.contains(extraKey) {
            if let items = buckets[extraKey], !items.isEmpty {
                ordered.append(
                    CurioTableDocumentSectionGroup(
                        id: "extra:\(extraKey)",
                        title: extraKey,
                        colorHex: "#007AFF",
                        documents: items
                    )
                )
            }
        }

        if !emptyDocs.isEmpty {
            ordered.append(
                CurioTableDocumentSectionGroup(
                    id: "uncategorized",
                    title: "Uncategorized",
                    colorHex: nil,
                    documents: emptyDocs
                )
            )
        }
        return ordered
    }
}
