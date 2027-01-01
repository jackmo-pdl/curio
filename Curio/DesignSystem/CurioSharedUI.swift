import CoreImage
import CoreImage.CIFilterBuiltins
import CurioCore
import SwiftUI
#if os(macOS)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

// MARK: - Unified Cross-Platform Hex Color Utility

public extension Color {
    init(hex: String) {
        if let spec = CurioCollectionIcons.resolvedSystemColor(forHex: hex) {
            #if os(macOS)
            let dynamicNSColor = NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                if isDark {
                    return NSColor(
                        srgbRed: CGFloat(spec.darkR) / 255.0,
                        green: CGFloat(spec.darkG) / 255.0,
                        blue: CGFloat(spec.darkB) / 255.0,
                        alpha: 1.0
                    )
                } else {
                    return NSColor(
                        srgbRed: CGFloat(spec.lightR) / 255.0,
                        green: CGFloat(spec.lightG) / 255.0,
                        blue: CGFloat(spec.lightB) / 255.0,
                        alpha: 1.0
                    )
                }
            }
            self.init(nsColor: dynamicNSColor)
            return
            #elseif canImport(UIKit)
            let dynamicUIColor = UIColor { traits in
                if traits.userInterfaceStyle == .dark {
                    return UIColor(
                        red: CGFloat(spec.darkR) / 255.0,
                        green: CGFloat(spec.darkG) / 255.0,
                        blue: CGFloat(spec.darkB) / 255.0,
                        alpha: 1.0
                    )
                } else {
                    return UIColor(
                        red: CGFloat(spec.lightR) / 255.0,
                        green: CGFloat(spec.lightG) / 255.0,
                        blue: CGFloat(spec.lightB) / 255.0,
                        alpha: 1.0
                    )
                }
            }
            self.init(uiColor: dynamicUIColor)
            return
            #endif
        }

        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        case 3:
            (r, g, b) = (((int >> 8) & 0xF) * 17, ((int >> 4) & 0xF) * 17, (int & 0xF) * 17)
        default:
            (r, g, b) = (0, 136, 255)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: 1.0
        )
    }

    /// Resolves any Apple HIG System Color (or legacy Curio accent hex) to its exact Light or Dark sRGB value.
    static func curioSystemIconColor(hex: String, colorScheme: ColorScheme) -> Color {
        if let spec = CurioCollectionIcons.resolvedSystemColor(forHex: hex) {
            if colorScheme == .dark {
                return Color(
                    .sRGB,
                    red: Double(spec.darkR) / 255.0,
                    green: Double(spec.darkG) / 255.0,
                    blue: Double(spec.darkB) / 255.0,
                    opacity: 1.0
                )
            } else {
                return Color(
                    .sRGB,
                    red: Double(spec.lightR) / 255.0,
                    green: Double(spec.lightG) / 255.0,
                    blue: Double(spec.lightB) / 255.0,
                    opacity: 1.0
                )
            }
        }
        return Color(hex: hex)
    }

    func toHexString() -> String {
        #if os(macOS)
        guard let nsColor = NSColor(self).usingColorSpace(.sRGB) else {
            return "#007AFF"
        }
        let r = Int((nsColor.redComponent * 255).rounded())
        let g = Int((nsColor.greenComponent * 255).rounded())
        let b = Int((nsColor.blueComponent * 255).rounded())
        return String(format: "#%02X%02X%02X", max(0, min(255, r)), max(0, min(255, g)), max(0, min(255, b)))
        #elseif canImport(UIKit)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard UIColor(self).getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return "#007AFF"
        }
        let r = Int((red * 255).rounded())
        let g = Int((green * 255).rounded())
        let b = Int((blue * 255).rounded())
        return String(format: "#%02X%02X%02X", max(0, min(255, r)), max(0, min(255, g)), max(0, min(255, b)))
        #else
        return "#007AFF"
        #endif
    }

    /// Returns a WCAG-compliant glyph foreground (`.white` on dark/medium fills, near-black on bright yellows like `#FFCC00`).
    static func curioBadgeIconForeground(forHex rawHex: String) -> Color {
        let cleaned = rawHex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: Double
        if cleaned.count == 6 {
            r = Double((int >> 16) & 0xFF) / 255.0
            g = Double((int >> 8) & 0xFF) / 255.0
            b = Double(int & 0xFF) / 255.0
        } else {
            return .white
        }
        func linearize(_ c: Double) -> Double {
            c <= 0.03928 ? (c / 12.92) : pow((c + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b)
        return luminance > 0.52 ? Color(.sRGB, red: 0.11, green: 0.10, blue: 0.09, opacity: 1.0) : .white
    }

    /// Returns a human-readable color name (e.g. `"Blue"`, `"Coral"`, `"Dark Teal"`) for VoiceOver announcements.
    static func curioAccessibleColorName(forHex rawHex: String) -> String {
        let cleaned = rawHex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted).uppercased()
        let normalized: String
        if cleaned.count == 3 {
            normalized = cleaned.map { "\($0)\($0)" }.joined()
        } else {
            normalized = cleaned
        }
        guard normalized.count == 6 else { return "Custom color" }

        if let spec = CurioCollectionIcons.resolvedSystemColor(forHex: "#\(normalized)") {
            return spec.name
        }

        let namedSwatches: [String: String] = [
            "8E8E93": "Gray"
        ]
        if let exact = namedSwatches[normalized] {
            return exact
        }

        var int: UInt64 = 0
        Scanner(string: normalized).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0

        let maxC = max(r, g, b)
        let minC = min(r, g, b)
        let delta = maxC - minC
        let lightness = (maxC + minC) / 2.0

        if delta < 0.08 {
            if lightness <= 0.10 { return "Black" }
            if lightness <= 0.32 { return "Dark Gray" }
            if lightness <= 0.68 { return "Gray" }
            if lightness <= 0.90 { return "Light Gray" }
            return "White"
        }

        let saturation = lightness > 0.5
            ? delta / max(0.0001, 2.0 - maxC - minC)
            : delta / max(0.0001, maxC + minC)

        if saturation < 0.10 {
            if lightness <= 0.32 { return "Dark Gray" }
            if lightness <= 0.72 { return "Gray" }
            return "Light Gray"
        }

        var hue: Double = 0
        if maxC == r {
            hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6.0)
        } else if maxC == g {
            hue = ((b - r) / delta) + 2.0
        } else {
            hue = ((r - g) / delta) + 4.0
        }
        hue *= 60.0
        if hue < 0 { hue += 360.0 }

        let baseHueName: String
        if hue >= 15 && hue < 52 && saturation < 0.50 && lightness < 0.56 {
            baseHueName = "Brown"
        } else if hue < 15 || hue >= 345 {
            baseHueName = "Red"
        } else if hue < 42 {
            baseHueName = "Orange"
        } else if hue < 68 {
            baseHueName = "Yellow"
        } else if hue < 155 {
            baseHueName = "Green"
        } else if hue < 192 {
            baseHueName = "Teal"
        } else if hue < 215 {
            baseHueName = "Cyan"
        } else if hue < 252 {
            baseHueName = "Blue"
        } else if hue < 275 {
            baseHueName = "Indigo"
        } else if hue < 312 {
            baseHueName = "Purple"
        } else {
            baseHueName = "Pink"
        }

        if lightness < 0.28 {
            return "Dark \(baseHueName)"
        } else if lightness > 0.76 {
            return "Light \(baseHueName)"
        }
        return baseHueName
    }

    /// Returns a human-readable color name paired with the normalized hex code (e.g. `"Blue, #007AFF"`).
    static func curioAccessibleColorDescription(hex rawHex: String) -> String {
        let cleaned = rawHex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted).uppercased()
        guard !cleaned.isEmpty else { return "Empty" }
        let name = curioAccessibleColorName(forHex: cleaned)
        return "\(name), #\(cleaned)"
    }
}

// MARK: - Unified Cross-Platform Nearest-Neighbor QR Code Renderer (Shared CIContext)

/// Renders a crisp nearest-neighbor QR code from a pairing URI using Apple's built-in `CIQRCodeGenerator` and a shared `CIContext`.
public struct CurioQRCodeImageView: View {
    private static let sharedCIContext = CIContext(options: [.useSoftwareRenderer: false])

    public let payload: String
    public var size: CGFloat

    public init(payload: String, size: CGFloat = 176) {
        self.payload = payload
        self.size = size
    }

    public var body: some View {
        if let cgImg = Self.makeQRCGImage(from: payload) {
            Image(decorative: cgImg, scale: 1.0, orientation: .up)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .padding(12)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.black.opacity(0.08), lineWidth: 1)
                )
                .accessibilityLabel("Device pairing QR code")
        } else {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(0.06))
                .frame(width: size, height: size)
        }
    }

    private static func makeQRCGImage(from string: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let outputImage = filter.outputImage else { return nil }
        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        return sharedCIContext.createCGImage(scaled, from: scaled.extent)
    }
}

// MARK: - Unified Clamped Wrapping Flow Layout (macOS & iOS / iPadOS)

/// Width-clamped wrapping flow layout so `Set` tags and long hyphenated chips wrap or clamp cleanly inside narrow columns (`280pt+`).
public struct CurioWrappingFlowLayout: Layout {
    public var horizontalSpacing: CGFloat
    public var verticalSpacing: CGFloat

    public init(horizontalSpacing: CGFloat = 6, verticalSpacing: CGFloat = 6) {
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let clampedProposalWidth: CGFloat? = maxWidth.isFinite ? max(1, maxWidth) : nil
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0

        for subview in subviews {
            let natural = subview.sizeThatFits(.unspecified)
            let size: CGSize = {
                if let maxW = clampedProposalWidth, natural.width > maxW {
                    let constrained = subview.sizeThatFits(ProposedViewSize(width: maxW, height: nil))
                    return CGSize(width: min(maxW, constrained.width), height: constrained.height)
                }
                return natural
            }()
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            usedWidth = max(usedWidth, currentX + size.width)
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + horizontalSpacing
        }

        return CGSize(width: proposal.width ?? usedWidth, height: currentY + rowHeight)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxW = max(1, bounds.width)
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let natural = subview.sizeThatFits(.unspecified)
            let size: CGSize = {
                if natural.width > maxW {
                    let constrained = subview.sizeThatFits(ProposedViewSize(width: maxW, height: nil))
                    return CGSize(width: min(maxW, constrained.width), height: constrained.height)
                }
                return natural
            }()
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: size.width, height: size.height)
            )
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + horizontalSpacing
        }
    }
}

// MARK: - Unified Syntax-Highlighted Code Block Card (macOS & iOS / iPadOS)

public struct CurioCodeBlockCardView: View {
    public let rawValue: String
    public let configuredLanguage: String?
    public let showLineNumbers: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if !os(macOS)
    @ScaledMetric(relativeTo: .footnote) private var iosLineRowHeight: CGFloat = 18
    #endif
    @State private var didCopy: Bool = false
    @State private var isCopyHovered: Bool = false

    public init(rawValue: String, configuredLanguage: String? = nil, showLineNumbers: Bool = true) {
        self.rawValue = rawValue
        self.configuredLanguage = configuredLanguage
        self.showLineNumbers = showLineNumbers
    }

    public var body: some View {
        let parsed = CodeBlockParsedContent.parse(raw: rawValue, configuredLanguage: configuredLanguage)
        let lines = parsed.lines
        let lang = parsed.resolvedLanguage
        let langColor = Color(hex: lang.accentHex)
        let cardSurface = colorScheme == .dark
            ? Color(red: 0.11, green: 0.12, blue: 0.145)
            : Color(red: 0.962, green: 0.967, blue: 0.978)
        let headerSurface = colorScheme == .dark
            ? Color.white.opacity(0.035)
            : Color.black.opacity(0.028)
        let lineRowHeight: CGFloat = {
            #if os(macOS)
            return 17
            #else
            return ceil(iosLineRowHeight)
            #endif
        }()
        let braceFont: Font = {
            #if os(macOS)
            return CurioTypography.codeCaption.weight(.bold)
            #else
            return .system(.caption2, design: .monospaced).weight(.bold)
            #endif
        }()
        let badgeFont: Font = {
            #if os(macOS)
            return CurioTypography.sectionHeader
            #else
            return .caption.weight(.semibold)
            #endif
        }()
        let metaFont: Font = CurioTypography.captionMetaMedium
        let copyFont: Font = CurioTypography.badge
        let lineNumberFont: Font = CurioTypography.codeSecondary
        let codeFont: Font = CurioTypography.codeValue

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "curlybraces")
                        .font(braceFont)
                        .foregroundStyle(langColor)
                    Text(lang.badgeLabel)
                        .font(badgeFont)
                        .foregroundStyle(.primary.opacity(0.88))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(langColor.opacity(colorScheme == .dark ? 0.18 : 0.11), in: Capsule())

                Text("\(lines.count) \(lines.count == 1 ? "line" : "lines")")
                    .font(metaFont)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                Spacer(minLength: 8)

                Button {
                    copyCodeToPasteboard(parsed.code)
                    withAnimation(.spring(duration: 0.2, bounce: 0)) {
                        didCopy = true
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                        withAnimation(.easeOut(duration: 0.18)) {
                            didCopy = false
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: didCopy ? "checkmark" : "doc.on.doc")
                            .font(copyFont)
                        Text(didCopy ? "Copied" : "Copy")
                            .font(copyFont)
                    }
                    .foregroundStyle(didCopy ? Color(hex: "#10B981") : (isCopyHovered ? .primary : .secondary))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(
                        Color.primary.opacity(didCopy ? 0.085 : (isCopyHovered ? 0.09 : 0.055)),
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
                #if os(macOS)
                .animation(.easeOut(duration: 0.16), value: isCopyHovered)
                .onHover { hovering in
                    isCopyHovered = hovering
                }
                #endif
                .help(didCopy ? "Copied" : "Copy Code")
                .accessibilityLabel("Copy code block")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(headerSurface)

            Divider().opacity(0.55)

            HStack(alignment: .top, spacing: 0) {
                if showLineNumbers {
                    VStack(alignment: .trailing, spacing: 3) {
                        ForEach(Array(lines.indices), id: \.self) { idx in
                            Text("\(idx + 1)")
                                .font(lineNumberFont)
                                .foregroundStyle(.tertiary)
                                .frame(height: lineRowHeight, alignment: .trailing)
                        }
                    }
                    .padding(.leading, 9)
                    .padding(.trailing, 8)
                    .padding(.vertical, 10)
                    .fixedSize(horizontal: true, vertical: false)
                    .background(Color.primary.opacity(colorScheme == .dark ? 0.025 : 0.018))

                    Rectangle()
                        .fill(Color.primary.opacity(0.06))
                        .frame(width: 1)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                            Text(highlightedAttributedLine(line, language: lang))
                                .font(codeFont)
                                .textSelection(.enabled)
                                .frame(height: lineRowHeight, alignment: .leading)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .curioSmoothScrollFade(axes: .horizontal, fadeLength: 18)
            }
        }
        .background(cardSurface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.085), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    private func copyCodeToPasteboard(_ code: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(code, forType: .string)
        #elseif canImport(UIKit)
        UIPasteboard.general.string = code
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    private func highlightedAttributedLine(_ line: String, language: CodeBlockLanguage) -> AttributedString {
        guard !line.isEmpty else { return AttributedString(" ") }
        let spans = CodeBlockSyntaxTokenizer.tokenizeLine(line, language: language)
        var result = AttributedString()
        for span in spans {
            var part = AttributedString(span.text)
            switch span.kind {
            case .plain:
                part.foregroundColor = colorScheme == .dark
                    ? Color(red: 0.90, green: 0.92, blue: 0.96)
                    : Color(red: 0.13, green: 0.16, blue: 0.22)
            case .keyword:
                part.foregroundColor = colorScheme == .dark
                    ? Color(red: 0.96, green: 0.45, blue: 0.71)
                    : Color(red: 0.69, green: 0.14, blue: 0.52)
            case .string:
                part.foregroundColor = colorScheme == .dark
                    ? Color(red: 0.43, green: 0.88, blue: 0.62)
                    : Color(red: 0.07, green: 0.48, blue: 0.31)
            case .comment:
                part.foregroundColor = colorScheme == .dark
                    ? Color(red: 0.52, green: 0.57, blue: 0.65)
                    : Color(red: 0.42, green: 0.47, blue: 0.55)
            case .number:
                part.foregroundColor = colorScheme == .dark
                    ? Color(red: 0.45, green: 0.75, blue: 0.99)
                    : Color(red: 0.02, green: 0.39, blue: 0.78)
            case .typeOrDecorator:
                part.foregroundColor = colorScheme == .dark
                    ? Color(red: 0.55, green: 0.85, blue: 0.95)
                    : Color(red: 0.27, green: 0.22, blue: 0.76)
            }
            result.append(part)
        }
        return result
    }
}

// MARK: - Shared Destructive Action Confirmation & Impact Counters

public struct ActiveIndexFilter: Equatable, Hashable, Sendable {
    public var fieldID: UUID
    public var bucket: String

    public init(fieldID: UUID, bucket: String) {
        self.fieldID = fieldID
        self.bucket = bucket
    }
}

public struct CurioConfirmationAlertPrompt: Identifiable, Equatable {
    public let id = UUID()
    public let title: String
    public let message: String
    public let confirmButtonTitle: String
    public let isDestructive: Bool
    public let onConfirm: () -> Void

    public static func == (lhs: CurioConfirmationAlertPrompt, rhs: CurioConfirmationAlertPrompt) -> Bool {
        lhs.id == rhs.id
    }

    public init(
        title: String,
        message: String,
        confirmButtonTitle: String,
        isDestructive: Bool = true,
        onConfirm: @escaping () -> Void
    ) {
        self.title = title
        self.message = message
        self.confirmButtonTitle = confirmButtonTitle
        self.isDestructive = isDestructive
        self.onConfirm = onConfirm
    }
}

@MainActor
public enum CurioDestructiveImpact {
    public static func collectionDeletionCounts(
        collectionID: UUID,
        in coreStore: CurioVaultSessionStore
    ) -> (documents: Int, subcollections: Int) {
        var subtreeIDs: Set<UUID> = [collectionID]
        var added = true
        while added {
            added = false
            for col in coreStore.collections where !subtreeIDs.contains(col.id) {
                if let pid = col.parentID, subtreeIDs.contains(pid) {
                    subtreeIDs.insert(col.id)
                    added = true
                }
            }
        }
        let subCount = max(0, subtreeIDs.count - 1)
        let docCount = subtreeIDs.reduce(0) { $0 + coreStore.totalDocumentCount(in: $1) }
        return (documents: docCount, subcollections: subCount)
    }

    public static func collectionDeletionPrompt(
        collectionID: UUID,
        in coreStore: CurioVaultSessionStore,
        onConfirm: @escaping () -> Void
    ) -> CurioConfirmationAlertPrompt? {
        guard let col = coreStore.collections.first(where: { $0.id == collectionID }) else { return nil }
        let counts = collectionDeletionCounts(collectionID: collectionID, in: coreStore)
        var detailParts: [String] = []
        detailParts.append("\(counts.documents) \(counts.documents == 1 ? "document" : "documents")")
        if counts.subcollections > 0 {
            detailParts.append("\(counts.subcollections) \(counts.subcollections == 1 ? "sub-collection" : "sub-collections")")
        }
        let summary = detailParts.joined(separator: " and ")
        return CurioConfirmationAlertPrompt(
            title: "Delete “\(col.name)”?",
            message: "This will permanently delete “\(col.name)” along with \(summary). This action cannot be undone.",
            confirmButtonTitle: "Delete Collection",
            isDestructive: true,
            onConfirm: onConfirm
        )
    }

    public static func fieldPopulatedValueCount(
        fieldID: UUID,
        collectionID: UUID,
        in coreStore: CurioVaultSessionStore
    ) -> Int {
        coreStore.documentsByID.values.reduce(0) { acc, doc in
            guard doc.collectionID == collectionID,
                  let val = doc.values[fieldID],
                  !val.isEmpty else { return acc }
            return acc + 1
        }
    }

    public static func fieldDeletionPrompt(
        field: FieldDefinition,
        collectionID: UUID,
        in coreStore: CurioVaultSessionStore,
        onConfirm: @escaping () -> Void
    ) -> CurioConfirmationAlertPrompt {
        let count = fieldPopulatedValueCount(fieldID: field.id, collectionID: collectionID, in: coreStore)
        let valText = "\(count) populated \(count == 1 ? "value" : "values")"
        return CurioConfirmationAlertPrompt(
            title: "Delete Field “\(field.name)”?",
            message: "This will permanently delete “\(field.name)” and remove \(valText) across documents in this collection.",
            confirmButtonTitle: "Delete Field",
            isDestructive: true,
            onConfirm: onConfirm
        )
    }

    public static func picklistReferencingFieldCount(
        picklistID: UUID,
        in coreStore: CurioVaultSessionStore
    ) -> Int {
        coreStore.fieldsByCollection.values.reduce(0) { acc, fields in
            acc + fields.filter { $0.configuration.sharedPicklistID == picklistID }.count
        }
    }

    public static func picklistDeletionPrompt(
        picklist: PicklistDefinition,
        in coreStore: CurioVaultSessionStore,
        onConfirm: @escaping () -> Void
    ) -> CurioConfirmationAlertPrompt {
        let refCount = picklistReferencingFieldCount(picklistID: picklist.id, in: coreStore)
        let optCount = picklist.options.count
        let optText = "\(optCount) \(optCount == 1 ? "option" : "options")"
        let refText = "\(refCount) \(refCount == 1 ? "field" : "fields")"
        return CurioConfirmationAlertPrompt(
            title: "Delete Shared List “\(picklist.name)”?",
            message: "This will permanently delete “\(picklist.name)” (\(optText), currently referenced by \(refText)).",
            confirmButtonTitle: "Delete List",
            isDestructive: true,
            onConfirm: onConfirm
        )
    }

    public static func existingExampleCollectionCount(in coreStore: CurioVaultSessionStore) -> Int {
        let showcaseNames: Set<String> = [
            "Reading List", "Subscriptions & Bills", "Vinyl & Design Objects",
            "Authors & Makers", "Secure Vault", "Project Roadmap", "Daily Health & Focus"
        ]
        return coreStore.collections.filter {
            $0.id == CurioExampleShowcase.inlineGalleryExampleCollectionID || showcaseNames.contains($0.name)
        }.count
    }

    public static func exampleOverwritePrompt(
        existingCount: Int,
        onConfirm: @escaping () -> Void
    ) -> CurioConfirmationAlertPrompt {
        CurioConfirmationAlertPrompt(
            title: "Replace Existing Example Collections?",
            message: "\(existingCount) example \(existingCount == 1 ? "collection" : "collections") already exist in your workspace and will be reset to their starter sample documents.",
            confirmButtonTitle: "Replace Examples",
            isDestructive: true,
            onConfirm: onConfirm
        )
    }

    public static func unlinkPeerPrompt(
        peerName: String,
        onConfirm: @escaping () -> Void
    ) -> CurioConfirmationAlertPrompt {
        CurioConfirmationAlertPrompt(
            title: "Unlink “\(peerName)”?",
            message: "Sync keys will rotate and future changes will stop syncing with “\(peerName)” until you pair again via QR code.",
            confirmButtonTitle: "Unlink Device",
            isDestructive: true,
            onConfirm: onConfirm
        )
    }

    public static func importedRemoteImagesOfflinePrompt(
        pendingCount: Int,
        collectionName: String,
        onConfirm: @escaping () -> Void
    ) -> CurioConfirmationAlertPrompt {
        let noun = pendingCount == 1 ? "image link was" : "image links were"
        let target = pendingCount == 1 ? "this image" : "these images"
        return CurioConfirmationAlertPrompt(
            title: "Download Imported Images?",
            message: "\(pendingCount) \(noun) imported into “\(collectionName)”. Offline Mode is currently on, so zero network requests have been sent. Turn off Offline Mode to download and save \(target) locally?",
            confirmButtonTitle: "Disable Offline Mode",
            isDestructive: false,
            onConfirm: onConfirm
        )
    }
}

// MARK: - Shared Pending / Offline / Retry Remote Image Field Card (macOS & iOS)

public struct CurioPendingRemoteImageStatusCard: View {
    public let remoteURL: URL
    public let isHydrating: Bool
    public let isOfflineMode: Bool
    public let failureMessage: String?
    public var accentHex: String = "#007AFF"
    public var compact: Bool = false
    public var onLoadOrRetry: () -> Void
    public var onSearchReplacement: (() -> Void)?

    @Environment(\.colorScheme) private var colorScheme

    public init(
        remoteURL: URL,
        isHydrating: Bool,
        isOfflineMode: Bool,
        failureMessage: String?,
        accentHex: String = "#007AFF",
        compact: Bool = false,
        onLoadOrRetry: @escaping () -> Void,
        onSearchReplacement: (() -> Void)? = nil
    ) {
        self.remoteURL = remoteURL
        self.isHydrating = isHydrating
        self.isOfflineMode = isOfflineMode
        self.failureMessage = failureMessage
        self.accentHex = accentHex
        self.compact = compact
        self.onLoadOrRetry = onLoadOrRetry
        self.onSearchReplacement = onSearchReplacement
    }

    private var hostOrFilenameSummary: String {
        let host = remoteURL.host?.replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression) ?? ""
        let leaf = remoteURL.lastPathComponent
        if !host.isEmpty && !leaf.isEmpty && leaf != "/" {
            return "\(host)/\(leaf)"
        }
        return host.isEmpty ? remoteURL.absoluteString : host
    }

    private var statusTitle: String {
        if isHydrating {
            return "Downloading image…"
        }
        if isOfflineMode {
            return compact ? "Paused in Offline Mode" : "Image Paused in Offline Mode"
        }
        if let failureMessage, !failureMessage.isEmpty {
            return "Could not load image (\(failureMessage))"
        }
        return "Linked image ready to load"
    }

    private var actionButtonTitle: String {
        if isOfflineMode {
            return "Load Image"
        }
        if failureMessage != nil {
            return "Retry"
        }
        return "Load Image"
    }

    private var statusTextFont: Font {
        #if os(macOS)
        compact ? CurioTypography.secondaryMeta : CurioTypography.fieldValue
        #else
        compact ? .subheadline : .body
        #endif
    }

    private var surfaceFill: Color {
        #if os(macOS)
        Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.048)
        #else
        Color(.tertiarySystemFill)
        #endif
    }

    public var body: some View {
        let cornerRadius: CGFloat = compact ? 10 : 12

        HStack(spacing: 12) {
            if isHydrating {
                ProgressView()
                    .controlSize(.small)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(statusTitle)
                    .font(statusTextFont)
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                if !isOfflineMode {
                    Text(hostOrFilenameSummary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer(minLength: 10)

            if !isHydrating {
                HStack(spacing: 12) {
                    Button(actionButtonTitle) {
                        onLoadOrRetry()
                    }
                    .buttonStyle(.plain)
                    .font(statusTextFont)
                    .foregroundStyle(Color.blue)

                    if !compact, failureMessage != nil, let onSearchReplacement {
                        Button {
                            onSearchReplacement()
                        } label: {
                            Image(systemName: "magnifyingglass")
                                .font(statusTextFont)
                                .foregroundStyle(Color.blue)
                        }
                        .buttonStyle(.plain)
                        .help("Search Replacement Image")
                        .accessibilityLabel("Search Replacement Image")
                    }
                }
            }
        }
        .padding(.horizontal, compact ? 12 : 16)
        .padding(.vertical, compact ? 10 : 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            surfaceFill,
            in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        )
    }
}

// MARK: - Shared WCAG 2.1 AA Foreground Contrast & Color Swatch Accessibility

public enum CurioColorAccessibility {
    public static func colorName(forHex rawHex: String) -> String {
        let normalized = rawHex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let fullHex = normalized.hasPrefix("#") ? normalized : "#\(normalized)"
        if let spec = CurioCollectionIcons.resolvedSystemColor(forHex: fullHex) {
            return spec.name
        }
        if fullHex == "#8E8E93" {
            return "Gray"
        }
        return "Color \(fullHex)"
    }

    public static func parseRGB(_ rawHex: String) -> (r: Double, g: Double, b: Double) {
        let cleaned = rawHex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        case 3:
            (r, g, b) = (((int >> 8) & 0xF) * 17, ((int >> 4) & 0xF) * 17, (int & 0xF) * 17)
        default:
            (r, g, b) = (0, 122, 255)
        }
        return (Double(r) / 255.0, Double(g) / 255.0, Double(b) / 255.0)
    }

    public static func relativeLuminance(r: Double, g: Double, b: Double) -> Double {
        func linearize(_ c: Double) -> Double {
            c <= 0.04045 ? (c / 12.92) : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b)
    }

    public static func contrastRatio(luminanceA: Double, luminanceB: Double) -> Double {
        let lighter = max(luminanceA, luminanceB)
        let darker = min(luminanceA, luminanceB)
        return (lighter + 0.05) / (darker + 0.05)
    }

    /// Returns an accessible foreground RGB tuple guaranteed to meet WCAG 2.1 AA (`>= 4.5:1`) against
    /// Light Mode (`#FFFFFF`) or Dark Mode (`#1C1C1E`) surfaces while preserving hue identity.
    public static func accessibleForegroundRGB(
        forHex rawHex: String,
        colorScheme: ColorScheme
    ) -> (r: Double, g: Double, b: Double) {
        var (r, g, b) = parseRGB(rawHex)
        if colorScheme == .light {
            let bgLum = 1.0
            var lum = relativeLuminance(r: r, g: g, b: b)
            if contrastRatio(luminanceA: bgLum, luminanceB: lum) < 4.55 {
                var low = 0.0
                var high = 1.0
                for _ in 0..<18 {
                    let mid = (low + high) * 0.5
                    let testLum = relativeLuminance(r: r * mid, g: g * mid, b: b * mid)
                    if contrastRatio(luminanceA: bgLum, luminanceB: testLum) >= 4.6 {
                        low = mid
                    } else {
                        high = mid
                    }
                }
                r *= low
                g *= low
                b *= low
                lum = relativeLuminance(r: r, g: g, b: b)
                if contrastRatio(luminanceA: bgLum, luminanceB: lum) < 4.5 {
                    r = 0.2; g = 0.2; b = 0.2
                }
            }
        } else {
            let bgLum = relativeLuminance(r: 28.0 / 255.0, g: 28.0 / 255.0, b: 30.0 / 255.0)
            let lum = relativeLuminance(r: r, g: g, b: b)
            if contrastRatio(luminanceA: lum, luminanceB: bgLum) < 4.55 {
                var low = 0.0
                var high = 1.0
                for _ in 0..<18 {
                    let mid = (low + high) * 0.5
                    let tr = r + (1.0 - r) * mid
                    let tg = g + (1.0 - g) * mid
                    let tb = b + (1.0 - b) * mid
                    let testLum = relativeLuminance(r: tr, g: tg, b: tb)
                    if contrastRatio(luminanceA: testLum, luminanceB: bgLum) >= 4.6 {
                        high = mid
                    } else {
                        low = mid
                    }
                }
                r = r + (1.0 - r) * high
                g = g + (1.0 - g) * high
                b = b + (1.0 - b) * high
            }
        }
        return (r, g, b)
    }
}

public extension Color {
    static func curioAccessibleForeground(hex: String, colorScheme: ColorScheme) -> Color {
        let rgb = CurioColorAccessibility.accessibleForegroundRGB(forHex: hex, colorScheme: colorScheme)
        return Color(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: 1.0)
    }
}

/// Canonical 3-state visual status for the Home Sync indicator across macOS, iOS, and iPadOS:
/// - `.active`: Green when sync is active (linked devices with an enabled sync mode, or sync in progress)
/// - `.inactive`: Light grey when not currently syncing (no linked devices or all sync modes disabled)
/// - `.error`: Red when a sync error or blocked sync configuration occurs
public enum CurioHomeSyncVisualState: String, Sendable, Equatable {
    case active
    case inactive
    case error

    public func iconColor(for colorScheme: ColorScheme) -> Color {
        switch self {
        case .active:
            return Color.curioSystemIconColor(hex: "#34C759", colorScheme: colorScheme)
        case .inactive:
            return colorScheme == .dark
                ? Color(.sRGB, red: 152.0 / 255.0, green: 152.0 / 255.0, blue: 157.0 / 255.0, opacity: 1.0)
                : Color(.sRGB, red: 174.0 / 255.0, green: 174.0 / 255.0, blue: 178.0 / 255.0, opacity: 1.0)
        case .error:
            return Color.curioSystemIconColor(hex: "#FF383C", colorScheme: colorScheme)
        }
    }

    public var symbolName: String {
        switch self {
        case .active, .inactive:
            return "arrow.triangle.2.circlepath"
        case .error:
            return "exclamationmark.arrow.triangle.2.circlepath"
        }
    }
}

// MARK: - Fluid Split Rubber-Band Math & Smooth S-Curve Fade Text Truncation

/// Apple-style hyperbolic rubber-band resistance for split-column, sidebar & table separators:
/// tracks 1:1 with zero lag inside `[minBound, maxBound]`, progressively resists past hard limits up to `±maxOvershoot`,
/// and exposes a normalized `-1...1` boundary tension to drive subtle edge-fade feedback before bouncing back on release.
public enum CurioSplitRubberBand {
    public static func resolve(
        proposed: CGFloat,
        minBound: CGFloat,
        maxBound: CGFloat,
        maxOvershoot: CGFloat = 14.0,
        resistanceScale: CGFloat = 55.0
    ) -> (clampedBase: CGFloat, elasticOffset: CGFloat, normalizedTension: CGFloat) {
        let safeMax = max(minBound, maxBound)
        if proposed < minBound {
            let rawOver = minBound - proposed
            let elastic = (rawOver * maxOvershoot) / (resistanceScale + rawOver)
            let tension = min(1.0, rawOver / 52.0)
            return (minBound, -elastic, -tension)
        } else if proposed > safeMax {
            let rawOver = proposed - safeMax
            let elastic = (rawOver * maxOvershoot) / (resistanceScale + rawOver)
            let tension = min(1.0, rawOver / 52.0)
            return (safeMax, elastic, tension)
        } else {
            return (proposed, 0.0, 0.0)
        }
    }
}

/// Zero-churn single-line layout that reports `min(naturalWidth, proposedWidth)` to parent stacks
/// while placing the child at its full `naturalWidth` so CoreText never pops characters or inserts `…` during live resizing.
private struct CurioLeadingOverflowSlotLayout: Layout {
    var isRTL: Bool = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let first = subviews.first else { return .zero }
        let natural = first.sizeThatFits(.unspecified)
        guard let proposedW = proposal.width, proposedW.isFinite else {
            return natural
        }
        return CGSize(width: max(0, min(natural.width, proposedW)), height: natural.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let first = subviews.first else { return }
        let natural = first.sizeThatFits(.unspecified)
        first.place(
            at: CGPoint(x: isRTL ? bounds.maxX : bounds.minX, y: bounds.midY),
            anchor: .leading,
            proposal: ProposedViewSize(width: natural.width, height: natural.height)
        )
    }
}

@MainActor
private enum CurioCALayerMaskScaleHelper {
    static func applyScale(_ scale: CGFloat, to layer: CALayer) {
        if abs(layer.contentsScale - scale) > 0.01 {
            layer.contentsScale = scale
        }
        if abs(layer.rasterizationScale - scale) > 0.01 {
            layer.rasterizationScale = scale
        }
    }

    static func applyScaleRecursively(_ scale: CGFloat, to layer: CALayer) {
        applyScale(scale, to: layer)
        if let mask = layer.mask {
            applyScaleRecursively(scale, to: mask)
        }
        for sub in layer.sublayers ?? [] {
            applyScaleRecursively(scale, to: sub)
        }
    }

    static func fixMaskedLayers(in root: CALayer, scale: CGFloat, maxDepth: Int) {
        if let mask = root.mask {
            applyScale(scale, to: root)
            applyScaleRecursively(scale, to: mask)
        }
        guard maxDepth > 0 else { return }
        for sub in root.sublayers ?? [] {
            fixMaskedLayers(in: sub, scale: scale, maxDepth: maxDepth - 1)
        }
    }
}

#if os(macOS)
private struct CurioRetinaMaskScaleBridge<Token: Equatable>: NSViewRepresentable {
    var token: Token
    var envDisplayScale: CGFloat

    final class ProbeView: NSView {
        var preferredScale: CGFloat = 2.0
        private var pendingAsyncSync = false

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            syncNowAndDeferred()
        }

        override func viewDidChangeBackingProperties() {
            super.viewDidChangeBackingProperties()
            syncNowAndDeferred()
        }

        override func layout() {
            super.layout()
            syncMaskScales()
        }

        func syncNowAndDeferred() {
            syncMaskScales()
            guard !pendingAsyncSync else { return }
            pendingAsyncSync = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.pendingAsyncSync = false
                self.syncMaskScales()
            }
        }

        func syncMaskScales() {
            let winScale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
            let scale = max(2.0, max(preferredScale, winScale))
            guard let ownLayer = self.layer else { return }

            var foundDirectAncestorMask = false
            var cursor: CALayer? = ownLayer
            var hops = 0
            while let current = cursor, hops < 12 {
                if let mask = current.mask {
                    CurioCALayerMaskScaleHelper.applyScale(scale, to: current)
                    CurioCALayerMaskScaleHelper.applyScaleRecursively(scale, to: mask)
                    foundDirectAncestorMask = true
                }
                cursor = current.superlayer
                hops += 1
            }

            if !foundDirectAncestorMask {
                var hostCursor: NSView? = superview
                var hostLayer: CALayer? = superview?.layer
                while let v = hostCursor {
                    if NSStringFromClass(type(of: v)).contains("Hosting") {
                        hostLayer = v.layer
                        break
                    }
                    hostCursor = v.superview
                }
                if let root = hostLayer {
                    CurioCALayerMaskScaleHelper.fixMaskedLayers(in: root, scale: scale, maxDepth: 6)
                }
            }
        }
    }

    func makeNSView(context: Context) -> ProbeView {
        let view = ProbeView(frame: .zero)
        view.wantsLayer = true
        view.preferredScale = envDisplayScale
        view.setAccessibilityHidden(true)
        return view
    }

    func updateNSView(_ nsView: ProbeView, context: Context) {
        nsView.preferredScale = envDisplayScale
        nsView.syncNowAndDeferred()
    }
}
#elseif canImport(UIKit)
private struct CurioRetinaMaskScaleBridge<Token: Equatable>: UIViewRepresentable {
    var token: Token
    var envDisplayScale: CGFloat

    final class ProbeView: UIView {
        var preferredScale: CGFloat = 3.0
        private var pendingAsyncSync = false

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            backgroundColor = .clear
            isAccessibilityElement = false
            accessibilityElementsHidden = true
            registerForTraitChanges([UITraitDisplayScale.self]) { (self: Self, _) in
                self.syncNowAndDeferred()
            }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            syncNowAndDeferred()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            syncMaskScales()
        }

        func syncNowAndDeferred() {
            syncMaskScales()
            guard !pendingAsyncSync else { return }
            pendingAsyncSync = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.pendingAsyncSync = false
                self.syncMaskScales()
            }
        }

        func syncMaskScales() {
            let screenScale = window?.windowScene?.screen.scale ?? traitCollection.displayScale
            let scale = max(2.0, max(preferredScale, screenScale))

            var foundDirectAncestorMask = false
            var cursor: CALayer? = self.layer
            var hops = 0
            while let current = cursor, hops < 12 {
                if let mask = current.mask {
                    CurioCALayerMaskScaleHelper.applyScale(scale, to: current)
                    CurioCALayerMaskScaleHelper.applyScaleRecursively(scale, to: mask)
                    foundDirectAncestorMask = true
                }
                cursor = current.superlayer
                hops += 1
            }

            if !foundDirectAncestorMask {
                var hostCursor: UIView? = superview
                var hostLayer: CALayer? = superview?.layer
                while let v = hostCursor {
                    if NSStringFromClass(type(of: v)).contains("Hosting") {
                        hostLayer = v.layer
                        break
                    }
                    hostCursor = v.superview
                }
                if let root = hostLayer {
                    CurioCALayerMaskScaleHelper.fixMaskedLayers(in: root, scale: scale, maxDepth: 6)
                }
            }
        }
    }

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView(frame: .zero)
        view.preferredScale = envDisplayScale
        return view
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        uiView.preferredScale = envDisplayScale
        uiView.syncNowAndDeferred()
    }
}
#endif

public extension View {
    /// Ensures any SwiftUI `.mask` container `CALayer` created around this view uses native `2x`/`3x` Retina `contentsScale`
    /// and `rasterizationScale` instead of Core Animation's `1.0` default (preventing blurry 1x offscreen text rasterization).
    func curioSynchronizeRetinaMaskScale<Token: Equatable>(
        isActive: Bool = true,
        token: Token,
        displayScale: CGFloat
    ) -> some View {
        background {
            if isActive {
                CurioRetinaMaskScaleBridge(token: token, envDisplayScale: displayScale)
                    .frame(width: 0, height: 0)
                    .allowsHitTesting(false)
            }
        }
    }
}

private struct CurioFadeTruncationSyncToken: Equatable {
    var naturalHalfPt: Int
    var slotHalfPt: Int
    var scalePermille: Int
}

private struct CurioSmoothFadeTruncationModifier: ViewModifier {
    let fadeLength: CGFloat
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.displayScale) private var displayScale
    @State private var naturalWidth: CGFloat = 0
    @State private var slotWidth: CGFloat = 0

    func body(content: Content) -> some View {
        let overflow = (naturalWidth > 0 && slotWidth > 0) ? max(0, naturalWidth - slotWidth) : 0
        let isOverflowing = overflow > 0.5
        let token = CurioFadeTruncationSyncToken(
            naturalHalfPt: Int((naturalWidth * 2).rounded()),
            slotHalfPt: Int((slotWidth * 2).rounded()),
            scalePermille: Int((displayScale * 1000).rounded())
        )

        CurioLeadingOverflowSlotLayout(isRTL: layoutDirection == .rightToLeft) {
            content
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.width
                } action: { newWidth in
                    if abs(naturalWidth - newWidth) > 0.25 {
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            naturalWidth = newWidth
                        }
                    }
                }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newSlotW in
            if abs(slotWidth - newSlotW) > 0.25 {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    slotWidth = newSlotW
                }
            }
        }
        .curioSynchronizeRetinaMaskScale(isActive: isOverflowing, token: token, displayScale: displayScale)
        .modifier(
            CurioConditionalFadeMaskModifier(
                isActive: slotWidth > 0.5 && isOverflowing,
                fadeLength: fadeLength,
                slotWidth: slotWidth,
                overflow: overflow
            )
        )
    }
}

private struct CurioConditionalFadeMaskModifier: ViewModifier {
    let isActive: Bool
    let fadeLength: CGFloat
    let slotWidth: CGFloat
    let overflow: CGFloat

    @ViewBuilder
    func body(content: Content) -> some View {
        if isActive {
            let ramp = min(1.0, overflow / 12.0)
            let overallAlpha = Double(max(0.0, min(1.0, slotWidth / 18.0)))
            let effectiveFade = min(slotWidth, max(6.0, fadeLength * ramp))
            let fadeStart = max(0.0, min(1.0, (slotWidth - effectiveFade) / max(1.0, slotWidth)))
            let midStopA = fadeStart + (1.0 - fadeStart) * 0.38
            let midStopB = fadeStart + (1.0 - fadeStart) * 0.74
            let endAlpha = overallAlpha * Double(1.0 - ramp)

            content.mask(alignment: .leading) {
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(overallAlpha), location: 0.0),
                        .init(color: .black.opacity(overallAlpha), location: fadeStart),
                        .init(color: .black.opacity(overallAlpha * (1.0 - 0.35 * Double(ramp))), location: midStopA),
                        .init(color: .black.opacity(overallAlpha * (1.0 - 0.78 * Double(ramp))), location: midStopB),
                        .init(color: .black.opacity(endAlpha), location: 1.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }
        } else {
            content
        }
    }
}

public extension View {
    /// Smoothly feathers single-line text via an S-curve horizontal alpha gradient whenever its container narrows
    /// below the text's natural width, eliminating hard character popping (`…`) and abrupt disappearance during column resizing.
    func curioSmoothFadeTruncation(fadeLength: CGFloat = 26) -> some View {
        modifier(CurioSmoothFadeTruncationModifier(fadeLength: fadeLength))
    }
}

// MARK: - Shared Uniform 4:3 Gallery Card Stages & WCAG Pill Overlay (macOS + iOS/iPadOS)

/// Structured preview line rendered inside `CurioCraftDocumentPreviewStage` when a Gallery item has no cover image.
public struct CurioGallerySnippetLine: Hashable, Sendable {
    public let label: String?
    public let value: String

    public init(label: String? = nil, value: String) {
        self.label = label
        self.value = value
    }
}

/// Thread-safe bounded cache of WCAG 2.1 bottom-strip contrast specs so 120Hz scrolling never re-samples `CGImage` pixels.
public enum CurioGalleryContrastCache {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var storage: [String: GalleryOverlayContrastSpec] = [:]
    private static let maxEntries = 256

    public static func storePrecomputed(
        mediaKey: String,
        increasedContrast: Bool,
        spec: GalleryOverlayContrastSpec
    ) {
        guard !mediaKey.isEmpty else { return }
        let key = "\(mediaKey):\(increasedContrast ? 1 : 0)"
        lock.lock()
        if storage.count >= maxEntries {
            storage.removeAll(keepingCapacity: true)
        }
        storage[key] = spec
        lock.unlock()
    }

    public static func spec(
        mediaKey: String?,
        cgImage: CGImage?,
        colorScheme: ColorScheme,
        increasedContrast: Bool
    ) -> GalleryOverlayContrastSpec {
        if let mediaKey, !mediaKey.isEmpty, let cgImage {
            let key = "\(mediaKey):\(increasedContrast ? 1 : 0)"
            lock.lock()
            if let cached = storage[key] {
                lock.unlock()
                return cached
            }
            lock.unlock()

            let computed = GalleryCardContrastAnalyzer.analyze(
                cgImage: cgImage,
                bottomFraction: 0.44,
                increasedContrast: increasedContrast
            )

            lock.lock()
            if storage.count >= maxEntries {
                storage.removeAll(keepingCapacity: true)
            }
            storage[key] = computed
            lock.unlock()
            return computed
        }

        // Non-image fallback stage: match the Craft preview / tinted backdrop surface luminance deterministically
        if colorScheme == .dark {
            return GalleryOverlayContrastSpec(
                usesDarkPill: false,
                vignetteIsDark: true,
                vignettePeakOpacity: increasedContrast ? 0.56 : 0.38,
                averageBottomLuminance: 0.08,
                minimumAdjacentTextContrastRatio: 11.4,
                pillTextContrastRatio: 17.9
            )
        } else {
            return GalleryOverlayContrastSpec(
                usesDarkPill: true,
                vignetteIsDark: false,
                vignettePeakOpacity: increasedContrast ? 0.72 : 0.58,
                averageBottomLuminance: 0.88,
                minimumAdjacentTextContrastRatio: 12.1,
                pillTextContrastRatio: 17.4
            )
        }
    }
}

private struct CurioMatchedCardStageLayout: Layout {
    let additionalHeight: CGFloat
    let widthOffsetForAspect: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = max(1, proposal.width ?? 160)
        let aspectBaseW = max(1, w + widthOffsetForAspect)
        let h = max(1, (aspectBaseW * 0.75) + additionalHeight)
        return CGSize(width: w, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let childProposal = ProposedViewSize(width: bounds.width, height: bounds.height)
        for subview in subviews {
            subview.place(at: bounds.origin, proposal: childProposal)
        }
    }
}

/// Renders an exact `4:3` concentric rounded container (or expanded height when `additionalHeight > 0` so Pill Overlay cards match Framed cards 1:1).
public struct CurioUniformFourThreeStage<Content: View>: View {
    public let cornerRadius: CGFloat
    public let additionalHeight: CGFloat
    public let widthOffsetForAspect: CGFloat
    @ViewBuilder public let content: (CGSize) -> Content

    public init(
        cornerRadius: CGFloat = 9,
        additionalHeight: CGFloat = 0,
        widthOffsetForAspect: CGFloat = 0,
        @ViewBuilder content: @escaping (CGSize) -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.additionalHeight = additionalHeight
        self.widthOffsetForAspect = widthOffsetForAspect
        self.content = content
    }

    public var body: some View {
        CurioMatchedCardStageLayout(
            additionalHeight: additionalHeight,
            widthOffsetForAspect: widthOffsetForAspect
        ) {
            GeometryReader { proxy in
                content(proxy.size)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// Fills a uniform `4:3` card stage edge-to-edge (`scaledToFill` + `clipped`) with zero blurred background halo.
public struct CurioUniformCGImageStageContent: View {
    public let cgImage: CGImage
    public let stageSize: CGSize
    public let reservesBottomOverlaySpace: Bool

    public init(
        cgImage: CGImage,
        stageSize: CGSize,
        reservesBottomOverlaySpace: Bool = false
    ) {
        self.cgImage = cgImage
        self.stageSize = stageSize
        self.reservesBottomOverlaySpace = reservesBottomOverlaySpace
    }

    public var body: some View {
        Color.clear
            .overlay {
                Image(decorative: cgImage, scale: 1.0, orientation: .up)
                    .resizable()
                    .interpolation(.medium)
                    .scaledToFill()
            }
            .clipped()
    }
}

/// Craft-inspired mini document sheet rendered inside the `4:3` stage when an item has no cover image,
/// falling back to a soft collection-accented emblem when the document has no detail fields yet.
public struct CurioCraftDocumentPreviewStage: View {
    public let snippets: [CurioGallerySnippetLine]
    public let fallbackSymbol: String
    public let accentHex: String
    public let stageSize: CGSize
    public let reservesBottomOverlaySpace: Bool

    @Environment(\.colorScheme) private var colorScheme

    public init(
        snippets: [CurioGallerySnippetLine],
        fallbackSymbol: String,
        accentHex: String,
        stageSize: CGSize,
        reservesBottomOverlaySpace: Bool = false
    ) {
        self.snippets = snippets
        self.fallbackSymbol = fallbackSymbol
        self.accentHex = accentHex
        self.stageSize = stageSize
        self.reservesBottomOverlaySpace = reservesBottomOverlaySpace
    }

    public var body: some View {
        let h = max(1, stageSize.height)
        let accent = Color(hex: accentHex)
        let accessibleAccent = Color.curioAccessibleForeground(hex: accentHex, colorScheme: colorScheme)

        if snippets.isEmpty {
            ZStack {
                LinearGradient(
                    colors: [
                        accent.opacity(colorScheme == .dark ? 0.19 : 0.12),
                        accent.opacity(colorScheme == .dark ? 0.08 : 0.05)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                Image(systemName: fallbackSymbol.isEmpty ? "doc.text" : fallbackSymbol)
                    .font(CurioTypography.heroIcon)
                    .foregroundStyle(accessibleAccent.opacity(colorScheme == .dark ? 0.90 : 0.85))
                    .offset(y: reservesBottomOverlaySpace ? -8 : 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let sheetBg = colorScheme == .dark
                ? Color(white: 1.0, opacity: 0.048)
                : Color(red: 0.976, green: 0.979, blue: 0.988)

            ZStack(alignment: .topLeading) {
                sheetBg

                VStack(alignment: .leading, spacing: 0) {
                    Rectangle()
                        .fill(accent.opacity(colorScheme == .dark ? 0.62 : 0.52))
                        .frame(height: 2.5)

                    VStack(alignment: .leading, spacing: 4.5) {
                        let maxSnippetLines = reservesBottomOverlaySpace ? (h < 136 ? 2 : 3) : 4
                        ForEach(Array(snippets.prefix(maxSnippetLines).enumerated()), id: \.offset) { _, item in
                            if let label = item.label, !label.isEmpty {
                                HStack(alignment: .firstTextBaseline, spacing: 4) {
                                    Text(label)
                                        .font(CurioTypography.badge)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .fixedSize()
                                    Text(item.value)
                                        .font(CurioTypography.captionMeta)
                                        .foregroundStyle(.primary.opacity(0.86))
                                        .curioSmoothFadeTruncation(fadeLength: 18)
                                }
                            } else {
                                Text(item.value)
                                    .font(CurioTypography.captionMeta)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 8)
                    .padding(.bottom, reservesBottomOverlaySpace ? 46 : 8)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05), lineWidth: 0.6)
            )
        }
    }
}

/// WCAG-verified bottom overlay for `GalleryCardStyle.pillOverlay`:
/// renders a soft feathered bottom blur + adaptive contrast vignette + solid White/Dark Title pill + accessible secondary info,
/// placing `[Title Pill] + Info` side-by-side when space allows and stacking cleanly on narrower cards.
public struct CurioPillOverlayBottomBar: View {
    public let title: String
    public let subtitle: String?
    public let cgImage: CGImage?
    public let contrastSpec: GalleryOverlayContrastSpec
    public let stageSize: CGSize

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    public init(
        title: String,
        subtitle: String?,
        cgImage: CGImage? = nil,
        contrastSpec: GalleryOverlayContrastSpec,
        stageSize: CGSize
    ) {
        self.title = title
        self.subtitle = subtitle
        self.cgImage = cgImage
        self.contrastSpec = contrastSpec
        self.stageSize = stageSize
    }

    public var body: some View {
        let w = max(1, stageSize.width)
        let h = max(1, stageSize.height)
        let cleanSub = subtitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let hasSubtitle = !cleanSub.isEmpty
        let estimatedPillWidth = CGFloat(min(title.count, 26)) * 7.0 + 22.0
        let remainingSideWidth = w - 16.0 - 7.0 - estimatedPillWidth
        let sideBySideFits = hasSubtitle && w >= 172 && title.count <= 18 && remainingSideWidth >= 62
        let stackedSubtitle = hasSubtitle && !sideBySideFits

        let overlayHeight: CGFloat = {
            if stackedSubtitle {
                return min(h, max(56, h * 0.45))
            } else if sideBySideFits {
                return min(h, max(42, h * 0.35))
            } else {
                return min(h, max(34, h * 0.28))
            }
        }()

        let vignetteBase: Color = contrastSpec.vignetteIsDark ? .black : .white
        let rawPeak = contrastSpec.vignettePeakOpacity
        let effectivePeak: Double = {
            guard hasSubtitle else { return rawPeak }
            if reduceTransparency {
                return max(rawPeak, contrastSpec.vignetteIsDark ? 0.78 : 0.84)
            }
            return max(rawPeak, contrastSpec.vignetteIsDark ? 0.58 : 0.68)
        }()

        let pillFill: Color = contrastSpec.usesDarkPill
            ? Color(red: 20.0 / 255.0, green: 22.0 / 255.0, blue: 29.0 / 255.0).opacity(0.94)
            : Color.white.opacity(0.95)
        let pillInk: Color = contrastSpec.usesDarkPill
            ? Color.white
            : Color(red: 17.0 / 255.0, green: 19.0 / 255.0, blue: 24.0 / 255.0)
        let pillBorder: Color = contrastSpec.usesDarkPill
            ? Color.white.opacity(0.16)
            : Color.black.opacity(0.08)
        let adjacentInk: Color = contrastSpec.usesDarkPill
            ? Color(red: 17.0 / 255.0, green: 19.0 / 255.0, blue: 24.0 / 255.0)
            : Color.white
        let subtitleShadowColor: Color = contrastSpec.usesDarkPill
            ? Color.white.opacity(0.55)
            : Color.black.opacity(0.42)

        ZStack(alignment: .bottomLeading) {
            if hasSubtitle && !reduceTransparency {
                featheredBottomBlurLayer(
                    width: w,
                    height: h,
                    overlayHeight: overlayHeight,
                    stackedSubtitle: stackedSubtitle
                )
            }

            LinearGradient(
                stops: stackedSubtitle
                    ? [
                        .init(color: vignetteBase.opacity(0.0), location: 0.0),
                        .init(color: vignetteBase.opacity(effectivePeak * 0.40), location: 0.20),
                        .init(color: vignetteBase.opacity(effectivePeak * 0.78), location: 0.40),
                        .init(color: vignetteBase.opacity(effectivePeak * 0.94), location: 0.70),
                        .init(color: vignetteBase.opacity(effectivePeak), location: 1.0)
                    ]
                    : (sideBySideFits
                        ? [
                            .init(color: vignetteBase.opacity(0.0), location: 0.0),
                            .init(color: vignetteBase.opacity(effectivePeak * 0.34), location: 0.28),
                            .init(color: vignetteBase.opacity(effectivePeak * 0.80), location: 0.58),
                            .init(color: vignetteBase.opacity(effectivePeak), location: 1.0)
                        ]
                        : [
                            .init(color: vignetteBase.opacity(0.0), location: 0.0),
                            .init(color: vignetteBase.opacity(effectivePeak * 0.44), location: 0.52),
                            .init(color: vignetteBase.opacity(effectivePeak), location: 1.0)
                        ]),
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(width: w, height: overlayHeight)
            .allowsHitTesting(false)

            Group {
                if sideBySideFits {
                    HStack(alignment: .center, spacing: 7) {
                        titleCapsule(fill: pillFill, ink: pillInk, border: pillBorder)
                            .layoutPriority(1)

                        Text(cleanSub)
                            .font(CurioTypography.badge)
                            .foregroundStyle(adjacentInk)
                            .curioSmoothFadeTruncation(fadeLength: 18)
                            .shadow(color: subtitleShadowColor, radius: 2, x: 0, y: 0.75)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else if hasSubtitle {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(cleanSub)
                            .font(CurioTypography.badge)
                            .foregroundStyle(adjacentInk)
                            .curioSmoothFadeTruncation(fadeLength: 18)
                            .shadow(color: subtitleShadowColor, radius: 2, x: 0, y: 0.75)
                            .padding(.leading, 3)

                        titleCapsule(fill: pillFill, ink: pillInk, border: pillBorder)
                    }
                } else {
                    titleCapsule(fill: pillFill, ink: pillInk, border: pillBorder)
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 8)
            .frame(width: w, alignment: .bottomLeading)
        }
        .frame(width: w, height: h, alignment: .bottomLeading)
    }

    @ViewBuilder
    private func featheredBottomBlurLayer(
        width: CGFloat,
        height: CGFloat,
        overlayHeight: CGFloat,
        stackedSubtitle: Bool
    ) -> some View {
        let featherMask = LinearGradient(
            stops: stackedSubtitle
                ? [
                    .init(color: .clear, location: 0.0),
                    .init(color: .black.opacity(0.45), location: 0.18),
                    .init(color: .black.opacity(0.88), location: 0.38),
                    .init(color: .black.opacity(0.98), location: 0.64),
                    .init(color: .black, location: 1.0)
                ]
                : [
                    .init(color: .clear, location: 0.0),
                    .init(color: .black.opacity(0.30), location: 0.24),
                    .init(color: .black.opacity(0.82), location: 0.54),
                    .init(color: .black, location: 1.0)
                ],
            startPoint: .top,
            endPoint: .bottom
        )

        Rectangle()
            .fill(.ultraThinMaterial)
            .frame(maxWidth: .infinity)
            .frame(height: overlayHeight)
            .mask {
                featherMask
            }
            .allowsHitTesting(false)
    }

    private func titleCapsule(fill: Color, ink: Color, border: Color) -> some View {
        Text(title)
            .font(CurioTypography.badge)
            .foregroundStyle(ink)
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, 9.5)
            .padding(.vertical, 4.5)
            .background(fill, in: Capsule())
            .overlay(Capsule().strokeBorder(border, lineWidth: 0.75))
            .shadow(color: Color.black.opacity(0.14), radius: 3, x: 0, y: 1)
    }
}

// MARK: - Shared Inscribed Donut Center Annotation (Guaranteed Fit or Clean Hide)

/// Renders the center metric inside a Donut chart strictly within the inscribed safe chord of the inner circle.
/// Automatically steps down typography when needed, and hides completely if the value cannot fit legibly inside the hole.
public struct CurioDonutCenterAnnotationView: View {
    public let plotRect: CGRect
    public var innerRadiusRatio: Double = 0.62
    public let caption: String
    public let valueText: String
    public let valueColor: Color

    public init(
        plotRect: CGRect,
        innerRadiusRatio: Double = 0.62,
        caption: String,
        valueText: String,
        valueColor: Color
    ) {
        self.plotRect = plotRect
        self.innerRadiusRatio = innerRadiusRatio
        self.caption = caption
        self.valueText = valueText
        self.valueColor = valueColor
    }

    public var body: some View {
        let fit = DonutCenterFitGeometry(
            plotWidth: Double(plotRect.width),
            plotHeight: Double(plotRect.height),
            innerRadiusRatio: innerRadiusRatio,
            radialClearance: 9.0
        )

        if fit.canDisplayText && !valueText.isEmpty {
            let maxW = CGFloat(fit.maxChordWidth)
            let maxH = CGFloat(fit.maxBoxHeight)
            let captionCapW = max(32, floor(maxW * 0.92))

            ViewThatFits {
                // 1. Full size when both caption and value fit naturally inside the inscribed chord
                VStack(spacing: 2) {
                    Text(caption)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: true)
                    Text(valueText)
                        .font(.headline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(valueColor)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: true)
                }

                // 2. Full-size value with truncated single-line slice caption (e.g. long category names)
                VStack(spacing: 2) {
                    Text(caption)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: captionCapW)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(valueText)
                        .font(.headline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(valueColor)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: true)
                }

                // 3. Medium value size (`subheadline.bold`)
                VStack(spacing: 1.5) {
                    Text(caption)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: captionCapW)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(valueText)
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(valueColor)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: true)
                }

                // 4. Compact legible value size (`11pt bold` floor on macOS / `.caption2.bold()` on iOS)
                VStack(spacing: 1) {
                    Text(caption)
                        .font(CurioTypography.captionMetaMedium)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: captionCapW)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(valueText)
                        .font(CurioTypography.badge.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(valueColor)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: true)
                }

                // 5. Value-only at compact legible size when vertical space is tight (e.g. large Dynamic Type)
                Text(valueText)
                    .font(CurioTypography.badge.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(valueColor)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: true)

                // 6. If even 11.5pt single-line value cannot fit cleanly inside the donut hole, render no text at all
                Color.clear
                    .frame(width: 1, height: 1)
            }
            .multilineTextAlignment(.center)
            .frame(width: maxW, height: maxH)
            .clipped()
            .position(x: plotRect.midX, y: plotRect.midY)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

public extension View {
    /// Flexible modal sheet frame with sensible `min / ideal / max` bounds so macOS sheets adapt gracefully to narrower screens, zoomed displays, and taller content without clipping.
    func curioFlexibleSheetFrame(
        idealWidth: CGFloat,
        idealHeight: CGFloat,
        minWidth: CGFloat? = nil,
        maxWidth: CGFloat? = nil,
        minHeight: CGFloat? = nil,
        maxHeight: CGFloat? = nil
    ) -> some View {
        let resolvedMinW = minWidth ?? max(360, (idealWidth - 56).rounded())
        let resolvedMaxW = maxWidth ?? (idealWidth + 140).rounded()
        let resolvedMinH = minHeight ?? max(320, (idealHeight - 80).rounded())
        let resolvedMaxH = maxHeight ?? (idealHeight + 180).rounded()
        return self.frame(
            minWidth: min(resolvedMinW, idealWidth),
            idealWidth: idealWidth,
            maxWidth: max(resolvedMaxW, idealWidth),
            minHeight: min(resolvedMinH, idealHeight),
            idealHeight: idealHeight,
            maxHeight: max(resolvedMaxH, idealHeight)
        )
    }
}

// MARK: - Unified Cross-Platform Semantic Typography & 4pt Spacing Scale

/// Cross-platform semantic type scale: maps to Dynamic Type styles on iOS/iPadOS/Widgets and crisp integer point sizes (`11–22pt`) on macOS.
public enum CurioTypography {
    /// Brand / Collection Display (`22pt bold` on macOS, `.title2.bold()` on iOS).
    public static var brandDisplay: Font {
        #if os(macOS)
        .system(size: 22, weight: .bold)
        #else
        .title2.weight(.bold)
        #endif
    }

    /// Unified Modal / Sheet Title (`15pt semibold` on `52pt` macOS sheet headers, `.headline` on iOS).
    public static var sheetTitle: Font {
        #if os(macOS)
        .system(size: 15, weight: .semibold)
        #else
        .headline
        #endif
    }

    /// Grouped Section Header (`12pt semibold` on macOS, `.subheadline.semibold()` on iOS).
    public static var sectionHeader: Font {
        #if os(macOS)
        .system(size: 12, weight: .semibold)
        #else
        .subheadline.weight(.semibold)
        #endif
    }

    /// Primary Row / Sidebar Title (`13pt regular` on macOS, `.body` on iOS).
    public static var rowTitle: Font {
        #if os(macOS)
        .system(size: 13, weight: .regular)
        #else
        .body
        #endif
    }

    /// Selected or Emphasized Row Title (`13pt medium` on macOS, `.body.semibold()` on iOS).
    public static var rowTitleSelected: Font {
        #if os(macOS)
        .system(size: 13, weight: .medium)
        #else
        .body.weight(.semibold)
        #endif
    }

    /// Form Input & Inspector Field Value (`14pt regular` on macOS, `.body` on iOS).
    public static var fieldValue: Font {
        #if os(macOS)
        .system(size: 14, weight: .regular)
        #else
        .body
        #endif
    }

    /// Emphasized Form Label or Inspector Field Value (`14pt medium` on macOS, `.body.medium()` on iOS).
    public static var fieldValueMedium: Font {
        #if os(macOS)
        .system(size: 14, weight: .medium)
        #else
        .body.weight(.medium)
        #endif
    }

    /// Secondary Metadata / Subtitle (`12pt regular` on macOS, `.footnote` on iOS).
    public static var secondaryMeta: Font {
        #if os(macOS)
        .system(size: 12, weight: .regular)
        #else
        .footnote
        #endif
    }

    /// Medium-Weight Secondary Metadata (`12pt medium` on macOS, `.footnote.medium()` on iOS).
    public static var secondaryMetaMedium: Font {
        #if os(macOS)
        .system(size: 12, weight: .medium)
        #else
        .footnote.weight(.medium)
        #endif
    }

    /// Tag / Status Badge (`11pt semibold` minimum floor on macOS, `.caption2.semibold()` on iOS).
    public static var badge: Font {
        #if os(macOS)
        .system(size: 11, weight: .semibold)
        #else
        .caption2.weight(.semibold)
        #endif
    }

    /// Monospaced Code / Secret / Formula Value (`13pt monospaced` on macOS, `.callout.monospaced()` on iOS).
    public static var codeValue: Font {
        #if os(macOS)
        .system(size: 13, weight: .regular, design: .monospaced)
        #else
        .callout.monospaced()
        #endif
    }

    /// Compact Monospaced Example / Hex / Badge (`11pt monospaced` on macOS, `.caption.monospaced()` on iOS).
    public static var codeCaption: Font {
        #if os(macOS)
        .system(size: 11, weight: .regular, design: .monospaced)
        #else
        .caption.monospaced()
        #endif
    }

    /// Section / Header Emblem & Major Group Title (`16pt semibold` on macOS, `.headline` on iOS).
    public static var sectionTitle: Font {
        #if os(macOS)
        .system(size: 16, weight: .semibold)
        #else
        .headline
        #endif
    }

    /// Rounded Metric & Summary Tile Figure (`16pt semibold rounded` on macOS, `.headline` rounded semibold on iOS).
    public static var sectionTitleRounded: Font {
        #if os(macOS)
        .system(size: 16, weight: .semibold, design: .rounded)
        #else
        .system(.headline, design: .rounded).weight(.semibold)
        #endif
    }

    /// Prominent Overview & Dashboard Section Heading (`18pt semibold` on macOS, `.title3.semibold()` on iOS).
    public static var titleHeading: Font {
        #if os(macOS)
        .system(size: 18, weight: .semibold)
        #else
        .title3.weight(.semibold)
        #endif
    }

    /// Primary Card, Popover & Prominent Pill Title (`14pt semibold` on macOS, `.body.semibold()` on iOS).
    public static var cardTitle: Font {
        #if os(macOS)
        .system(size: 14, weight: .semibold)
        #else
        .body.weight(.semibold)
        #endif
    }

    /// Emphasized Row, Popover Subhead & Swipe Glyph (`13pt semibold` on macOS, `.body.semibold()` on iOS).
    public static var rowTitleSemibold: Font {
        #if os(macOS)
        .system(size: 13, weight: .semibold)
        #else
        .body.weight(.semibold)
        #endif
    }

    /// Unified Top-Toolbar & Modal-Header SF Symbol (`13pt medium` on macOS, `.subheadline.medium()` on iOS).
    public static var toolbarIcon: Font {
        #if os(macOS)
        .system(size: 13, weight: .medium)
        #else
        .subheadline.weight(.medium)
        #endif
    }

    /// Compact Caption Metadata (`11pt regular` minimum floor on macOS, `.caption2` on iOS).
    public static var captionMeta: Font {
        #if os(macOS)
        .system(size: 11, weight: .regular)
        #else
        .caption2
        #endif
    }

    /// Emphasized Compact Caption Metadata (`11pt medium` minimum floor on macOS, `.caption2.medium()` on iOS).
    public static var captionMetaMedium: Font {
        #if os(macOS)
        .system(size: 11, weight: .medium)
        #else
        .caption2.weight(.medium)
        #endif
    }

    /// Rounded Step & Counter Badge (`11pt bold rounded` on macOS, `.caption2` rounded bold on iOS).
    public static var badgeRounded: Font {
        #if os(macOS)
        .system(size: 11, weight: .bold, design: .rounded)
        #else
        .system(.caption2, design: .rounded).weight(.bold)
        #endif
    }

    /// Monospaced Inspector Secret, Short ID & Field Value (`14pt semibold monospaced` on macOS, `.body.monospaced().semibold()` on iOS).
    public static var codeFieldValue: Font {
        #if os(macOS)
        .system(size: 14, weight: .semibold, design: .monospaced)
        #else
        .body.monospaced().weight(.semibold)
        #endif
    }

    /// Secondary Monospaced Line Number & Table Code Cell (`12pt monospaced` on macOS, `.caption.monospaced()` on iOS).
    public static var codeSecondary: Font {
        #if os(macOS)
        .system(size: 12, weight: .regular, design: .monospaced)
        #else
        .caption.monospaced()
        #endif
    }

    /// Inline Popover / Utility Action SF Symbol (`18pt semibold` on macOS, `.headline.semibold()` on iOS).
    public static var inlineActionIcon: Font {
        #if os(macOS)
        .system(size: 18, weight: .semibold)
        #else
        .headline.weight(.semibold)
        #endif
    }

    /// Feature Card / Thumbnail / Empty-Notice SF Symbol (`20pt medium` on macOS, `.title3.medium()` on iOS).
    public static var featureIcon: Font {
        #if os(macOS)
        .system(size: 20, weight: .medium)
        #else
        .title3.weight(.medium)
        #endif
    }

    /// Hero Placeholder / Fallback Card / Map Pin SF Symbol (`24pt medium` on macOS, `.title2.medium()` on iOS).
    public static var heroIcon: Font {
        #if os(macOS)
        .system(size: 24, weight: .medium)
        #else
        .title2.weight(.medium)
        #endif
    }

    /// Calm Empty-State & Placeholder SF Symbol (`28pt regular` on macOS, `.title` on iOS).
    public static var emptyStateIcon: Font {
        #if os(macOS)
        .system(size: 28, weight: .regular)
        #else
        .title
        #endif
    }

    /// Focused / Selected Map Annotation Pin SF Symbol (`28pt bold` on macOS, `.title.bold()` on iOS).
    public static var focusedMapPinIcon: Font {
        #if os(macOS)
        .system(size: 28, weight: .bold)
        #else
        .title.weight(.bold)
        #endif
    }

    /// Onboarding Spotlight Emblem SF Symbol (`30pt semibold` on macOS, `.largeTitle.semibold()` on iOS).
    public static var spotlightHeroIcon: Font {
        #if os(macOS)
        .system(size: 30, weight: .semibold)
        #else
        .largeTitle.weight(.semibold)
        #endif
    }

    /// Quantized text helper for user-configurable field presentation font sizes (`>= 11pt` integer scale on macOS, Dynamic Type on iOS).
    public static func text(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        icon(size: size, weight: weight)
    }

    /// Quantized SF Symbol helper for parameterized control APIs (`>= 11pt` integer scale on macOS, Dynamic Type on iOS).
    public static func icon(size: CGFloat, weight: Font.Weight = .medium) -> Font {
        let clamped = max(11, size.rounded())
        #if os(macOS)
        return .system(size: clamped, weight: weight)
        #else
        switch clamped {
        case ..<12:
            return .caption2.weight(weight)
        case ..<13:
            return .footnote.weight(weight)
        case ..<14:
            return .subheadline.weight(weight)
        case ..<17:
            return .body.weight(weight)
        case ..<21:
            return .title3.weight(weight)
        case ..<25:
            return .title2.weight(weight)
        case ..<29:
            return .title.weight(weight)
        default:
            return .largeTitle.weight(weight)
        }
        #endif
    }
}

/// Standardized 4pt base spacing scale across macOS, iOS, iPadOS, and Widget targets.
public enum CurioSpacing {
    public static let xxs: CGFloat = 4
    public static let xs: CGFloat = 8
    public static let sm: CGFloat = 12
    public static let md: CGFloat = 16
    public static let lg: CGFloat = 20
    public static let xl: CGFloat = 24
    public static let xxl: CGFloat = 32
    /// Unified macOS modal sheet header bar height (`52pt`).
    public static let sheetHeaderHeight: CGFloat = 52
}
