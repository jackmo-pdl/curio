import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
#if canImport(CoreImage) && !os(watchOS)
import CoreImage
#endif
#if canImport(Vision) && !os(watchOS)
import Vision
#endif
#if canImport(ImageIO)
import ImageIO
#endif
#if canImport(UniformTypeIdentifiers)
import UniformTypeIdentifiers
#endif

// MARK: - 1. Barcode Symbologies, Display Sizing & Validation Models

/// Supported 1D and 2D barcode formats across Barcode Studio and `FieldKind.barcode`.
public enum BarcodeSymbologyKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case auto
    case qr
    case code128
    case ean13
    case ean8
    case upca
    case pdf417
    case aztec

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: return "Auto-Detect"
        case .qr: return "QR Code"
        case .code128: return "Code 128"
        case .ean13: return "EAN-13 / ISBN"
        case .ean8: return "EAN-8"
        case .upca: return "UPC-A"
        case .pdf417: return "PDF417"
        case .aztec: return "Aztec"
        }
    }

    public var shortBadgeTitle: String {
        switch self {
        case .auto: return "AUTO"
        case .qr: return "QR"
        case .code128: return "CODE 128"
        case .ean13: return "EAN-13"
        case .ean8: return "EAN-8"
        case .upca: return "UPC-A"
        case .pdf417: return "PDF417"
        case .aztec: return "AZTEC"
        }
    }

    public var subtitle: String {
        switch self {
        case .auto: return "Automatically picks ISBN/EAN, UPC, QR, or Code 128 from the value"
        case .qr: return "2D matrix for URLs, deep links, Wi-Fi credentials, and rich text"
        case .code128: return "High-density 1D alphanumeric barcode for SKUs, serials, and asset tags"
        case .ean13: return "13-digit GS1 retail and ISBN-13 book barcode with Mod-10 check digit"
        case .ean8: return "Compact 8-digit GS1 retail package barcode with Mod-10 check digit"
        case .upca: return "12-digit North American retail product barcode with Mod-10 check digit"
        case .pdf417: return "Stacked 2D linear barcode for shipping labels, IDs, and manifests"
        case .aztec: return "Compact center-bullseye 2D code for passes, tickets, and lab vials"
        }
    }

    public var symbolName: String {
        switch self {
        case .auto: return "sparkles"
        case .qr, .aztec: return "qrcode"
        case .code128, .ean13, .ean8, .upca: return "barcode"
        case .pdf417: return "rectangle.grid.1x2"
        }
    }

    public var isTwoDimensional: Bool {
        switch self {
        case .qr, .pdf417, .aztec:
            return true
        case .auto, .code128, .ean13, .ean8, .upca:
            return false
        }
    }

    public static var concreteCases: [BarcodeSymbologyKind] {
        [.qr, .code128, .ean13, .ean8, .upca, .pdf417, .aztec]
    }
}

public enum BarcodeQRCorrectionLevel: String, Codable, CaseIterable, Sendable, Identifiable {
    case low = "L"
    case medium = "M"
    case quartile = "Q"
    case high = "H"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .low: return "Standard (7%)"
        case .medium: return "Balanced (15%)"
        case .quartile: return "High (25%)"
        case .high: return "Maximum (30%)"
        }
    }
}

public enum BarcodeDisplaySize: String, Codable, CaseIterable, Sendable, Identifiable {
    case compact
    case standard
    case large

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .compact: return "Compact"
        case .standard: return "Standard"
        case .large: return "Large"
        }
    }
}

public enum BarcodePayloadSemanticKind: Hashable, Sendable {
    case curioDeepLink(String)
    case webURL(String)
    case isbn13(String)
    case gs1Retail(String)
    case wifiNetwork(ssid: String, security: String)
    case email(String)
    case phone(String)
    case plainText

    public var badgeLabel: String {
        switch self {
        case .curioDeepLink: return "Curio Link"
        case .webURL: return "Web Link"
        case .isbn13: return "ISBN-13"
        case .gs1Retail: return "Retail Code"
        case .wifiNetwork(let ssid, _): return ssid.isEmpty ? "Wi-Fi" : "Wi-Fi · \(ssid)"
        case .email: return "Email"
        case .phone: return "Phone"
        case .plainText: return "Code"
        }
    }

    public var symbolName: String {
        switch self {
        case .curioDeepLink: return "link.badge.plus"
        case .webURL: return "safari"
        case .isbn13: return "book.closed"
        case .gs1Retail: return "tag"
        case .wifiNetwork: return "wifi"
        case .email: return "envelope"
        case .phone: return "phone"
        case .plainText: return "number"
        }
    }
}

public struct BarcodeValidationDiagnosis: Hashable, Sendable {
    public let isValid: Bool
    public let resolvedSymbology: BarcodeSymbologyKind
    public let normalizedPayload: String
    public let statusMessage: String
    public let checksumVerified: Bool
    public let semanticKind: BarcodePayloadSemanticKind

    public init(
        isValid: Bool,
        resolvedSymbology: BarcodeSymbologyKind,
        normalizedPayload: String,
        statusMessage: String,
        checksumVerified: Bool = false,
        semanticKind: BarcodePayloadSemanticKind
    ) {
        self.isValid = isValid
        self.resolvedSymbology = resolvedSymbology
        self.normalizedPayload = normalizedPayload
        self.statusMessage = statusMessage
        self.checksumVerified = checksumVerified
        self.semanticKind = semanticKind
    }
}

public struct DetectedBarcodeResult: Hashable, Sendable, Identifiable {
    public let id: UUID
    public let payload: String
    public let symbology: BarcodeSymbologyKind
    public let rawSymbologyIdentifier: String
    public let confidence: Float
    public let semanticKind: BarcodePayloadSemanticKind

    public init(
        id: UUID = UUID(),
        payload: String,
        symbology: BarcodeSymbologyKind,
        rawSymbologyIdentifier: String,
        confidence: Float = 1.0,
        semanticKind: BarcodePayloadSemanticKind? = nil
    ) {
        self.id = id
        self.payload = payload
        self.symbology = symbology
        self.rawSymbologyIdentifier = rawSymbologyIdentifier
        self.confidence = confidence
        self.semanticKind = semanticKind ?? BarcodeEngine.classifySemanticKind(payload)
    }
}

// MARK: - 2. Deterministic Barcode Validation, GS1 Checksum, Rendering & Vision Decoding Engine

public enum BarcodeEngine {
    private static let eanLCodes: [String] = [
        "0001101", "0011001", "0010011", "0111101", "0100011",
        "0110001", "0101111", "0111011", "0110111", "0001011"
    ]

    private static let eanGCodes: [String] = [
        "0100111", "0110011", "0011011", "0100001", "0011101",
        "0111001", "0000101", "0010001", "0001001", "0010111"
    ]

    private static let eanRCodes: [String] = [
        "1110010", "1100110", "1101100", "1000010", "1011100",
        "1001110", "1010000", "1000100", "1001000", "1110100"
    ]

    private static let ean13FirstDigitParities: [String] = [
        "LLLLLL", "LLGLGG", "LLGGLG", "LLGGGL", "LGLLGG",
        "LGGLLG", "LGGGLL", "LGLGLG", "LGLGGL", "LGGLGL"
    ]

    private static let code128WidthPatterns: [String] = [
        "212222", "222122", "222221", "121223", "121322", "131222", "122213", "122312", "132212", "221213",
        "221312", "231212", "112232", "122132", "122231", "113222", "123122", "123221", "223211", "221132",
        "221231", "213212", "223112", "312131", "311222", "321122", "321221", "312212", "322112", "322211",
        "212123", "212321", "232121", "111323", "131123", "131321", "112313", "132113", "132311", "211313",
        "231113", "231311", "112133", "112331", "132131", "113123", "113321", "133121", "313121", "211331",
        "231131", "213113", "213311", "213131", "311123", "311321", "331121", "312113", "312311", "332111",
        "314111", "221411", "431111", "111224", "111422", "121124", "121421", "141122", "141221", "112214",
        "112412", "122114", "122411", "142112", "142211", "241211", "221114", "413111", "241112", "134111",
        "111242", "121142", "121241", "114212", "124112", "124211", "411212", "421112", "421211", "212141",
        "214121", "412121", "111143", "111341", "131141", "114113", "114311", "411113", "411311", "113141",
        "114131", "311141", "411131", "211412", "211214", "211232", "2331112"
    ]

    public static func classifySemanticKind(_ raw: String) -> BarcodePayloadSemanticKind {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .plainText }
        let lower = trimmed.lowercased()

        if lower.hasPrefix("curio://") || lower.hasPrefix("curio-pair://") {
            return .curioDeepLink(trimmed)
        }
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            return .webURL(trimmed)
        }
        if lower.hasPrefix("wifi:") {
            let ssid = extractWiFiField("S", from: trimmed)
            let sec = extractWiFiField("T", from: trimmed)
            return .wifiNetwork(ssid: ssid, security: sec.isEmpty ? "WPA" : sec)
        }
        if lower.hasPrefix("mailto:") {
            return .email(String(trimmed.dropFirst(7)))
        }
        if lower.hasPrefix("tel:") {
            return .phone(String(trimmed.dropFirst(4)))
        }

        let digitsOnly = trimmed.filter { $0 != "-" && $0 != " " }
        if digitsOnly.allSatisfy(\.isWholeNumber) {
            if digitsOnly.count == 13, (digitsOnly.hasPrefix("978") || digitsOnly.hasPrefix("979")),
               verifyGS1Mod10(digitsOnly) {
                return .isbn13(digitsOnly)
            }
            if [8, 12, 13, 14].contains(digitsOnly.count), verifyGS1Mod10(digitsOnly) {
                return .gs1Retail(digitsOnly)
            }
        }
        return .plainText
    }

    private static func extractWiFiField(_ key: String, from payload: String) -> String {
        let prefix = "\(key):"
        let body = payload.dropFirst(5)
        for segment in body.split(separator: ";") {
            let part = String(segment)
            if part.uppercased().hasPrefix(prefix.uppercased()) {
                return String(part.dropFirst(prefix.count))
            }
        }
        return ""
    }

    public static func makeWiFiPayload(
        ssid: String,
        password: String,
        security: String = "WPA",
        isHidden: Bool = false
    ) -> String {
        func escape(_ text: String) -> String {
            text
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: ";", with: "\\;")
                .replacingOccurrences(of: ",", with: "\\,")
                .replacingOccurrences(of: ":", with: "\\:")
        }
        let cleanSec = security.isEmpty ? "WPA" : security
        let hiddenPart = isHidden ? "H:true;" : ""
        return "WIFI:T:\(cleanSec);S:\(escape(ssid));P:\(escape(password));\(hiddenPart);"
    }

    public static func makeCurioDocumentDeepLink(documentID: UUID, collectionID: UUID? = nil) -> String {
        var comps = URLComponents()
        comps.scheme = "curio"
        comps.host = "open"
        var items = [URLQueryItem(name: "document", value: documentID.uuidString)]
        if let collectionID {
            items.append(URLQueryItem(name: "collection", value: collectionID.uuidString))
        }
        comps.queryItems = items
        return comps.string ?? "curio://open?document=\(documentID.uuidString)"
    }

    public static func generateSequentialSKU(prefix: String = "CURIO", sequenceNumber: Int, digitCount: Int = 5) -> String {
        let cleanedPrefix = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        let padded = String(format: "%0*d", max(1, min(10, digitCount)), max(0, sequenceNumber))
        return cleanedPrefix.isEmpty ? padded : "\(cleanedPrefix)-\(padded)"
    }

    public static func computeGS1CheckDigit(forDataDigits dataDigits: String) -> Int? {
        let digits = dataDigits.compactMap(\.wholeNumberValue)
        guard digits.count == dataDigits.count, !digits.isEmpty else { return nil }
        var sum = 0
        for idx in digits.indices {
            let posFromRight = (digits.count - 1) - idx
            let weight = (posFromRight % 2 == 0) ? 3 : 1
            sum += digits[idx] * weight
        }
        return (10 - (sum % 10)) % 10
    }

    public static func verifyGS1Mod10(_ fullDigits: String) -> Bool {
        guard fullDigits.count >= 2,
              let actualCheck = fullDigits.last?.wholeNumberValue else {
            return false
        }
        let prefix = String(fullDigits.dropLast())
        guard let expected = computeGS1CheckDigit(forDataDigits: prefix) else { return false }
        return actualCheck == expected
    }

    public static func inferSymbology(for rawPayload: String) -> BarcodeSymbologyKind {
        let trimmed = rawPayload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .qr }

        let strippedDigits = trimmed.replacingOccurrences(of: "-", with: "").replacingOccurrences(of: " ", with: "")
        if strippedDigits.allSatisfy(\.isWholeNumber) {
            if strippedDigits.count == 13 && verifyGS1Mod10(strippedDigits) { return .ean13 }
            if strippedDigits.count == 12 && verifyGS1Mod10(strippedDigits) { return .upca }
            if strippedDigits.count == 8 && verifyGS1Mod10(strippedDigits) { return .ean8 }
        }

        let lower = trimmed.lowercased()
        if trimmed.contains("\n")
            || trimmed.count > 44
            || lower.hasPrefix("http://")
            || lower.hasPrefix("https://")
            || lower.hasPrefix("curio://")
            || lower.hasPrefix("curio-pair://")
            || lower.hasPrefix("wifi:")
            || lower.hasPrefix("mailto:") {
            return .qr
        }

        let isPrintableASCII = trimmed.unicodeScalars.allSatisfy { $0.value >= 32 && $0.value <= 126 }
        return isPrintableASCII ? .code128 : .qr
    }

    public static func validate(
        payload rawPayload: String,
        symbology requestedSymbology: BarcodeSymbologyKind = .auto
    ) -> BarcodeValidationDiagnosis {
        let trimmed = rawPayload.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved = (requestedSymbology == .auto) ? inferSymbology(for: trimmed) : requestedSymbology
        let semantic = classifySemanticKind(trimmed)

        guard !trimmed.isEmpty else {
            return BarcodeValidationDiagnosis(
                isValid: false,
                resolvedSymbology: resolved,
                normalizedPayload: "",
                statusMessage: "Enter a link, number, or label to generate a barcode.",
                checksumVerified: false,
                semanticKind: .plainText
            )
        }

        switch resolved {
        case .auto, .qr:
            return BarcodeValidationDiagnosis(
                isValid: true,
                resolvedSymbology: .qr,
                normalizedPayload: trimmed,
                statusMessage: "QR Code",
                checksumVerified: true,
                semanticKind: semantic
            )
        case .pdf417:
            return BarcodeValidationDiagnosis(
                isValid: true,
                resolvedSymbology: .pdf417,
                normalizedPayload: trimmed,
                statusMessage: "PDF417 Label",
                checksumVerified: true,
                semanticKind: semantic
            )
        case .aztec:
            return BarcodeValidationDiagnosis(
                isValid: true,
                resolvedSymbology: .aztec,
                normalizedPayload: trimmed,
                statusMessage: "Aztec Code",
                checksumVerified: true,
                semanticKind: semantic
            )
        case .code128:
            let allASCII = trimmed.unicodeScalars.allSatisfy { $0.value >= 32 && $0.value <= 126 }
            guard allASCII, trimmed.count <= 80 else {
                return BarcodeValidationDiagnosis(
                    isValid: false,
                    resolvedSymbology: .code128,
                    normalizedPayload: trimmed,
                    statusMessage: "Use standard letters and numbers (up to 80 characters).",
                    checksumVerified: false,
                    semanticKind: semantic
                )
            }
            return BarcodeValidationDiagnosis(
                isValid: true,
                resolvedSymbology: .code128,
                normalizedPayload: trimmed,
                statusMessage: "Standard Barcode",
                checksumVerified: true,
                semanticKind: semantic
            )
        case .ean13:
            return validateFixedGS1(raw: trimmed, symbology: .ean13, dataLength: 12, label: "ISBN / EAN-13")
        case .upca:
            return validateFixedGS1(raw: trimmed, symbology: .upca, dataLength: 11, label: "UPC-A")
        case .ean8:
            return validateFixedGS1(raw: trimmed, symbology: .ean8, dataLength: 7, label: "EAN-8")
        }
    }

    private static func validateFixedGS1(
        raw: String,
        symbology: BarcodeSymbologyKind,
        dataLength: Int,
        label: String
    ) -> BarcodeValidationDiagnosis {
        let fullLength = dataLength + 1
        let digitsOnly = raw
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")
        guard digitsOnly.allSatisfy(\.isWholeNumber) else {
            return BarcodeValidationDiagnosis(
                isValid: false,
                resolvedSymbology: symbology,
                normalizedPayload: raw,
                statusMessage: "\(label) accepts numbers only.",
                checksumVerified: false,
                semanticKind: .plainText
            )
        }

        if digitsOnly.count == dataLength, let check = computeGS1CheckDigit(forDataDigits: digitsOnly) {
            let completed = "\(digitsOnly)\(check)"
            return BarcodeValidationDiagnosis(
                isValid: true,
                resolvedSymbology: symbology,
                normalizedPayload: completed,
                statusMessage: "Check digit \(check) added automatically",
                checksumVerified: true,
                semanticKind: classifySemanticKind(completed)
            )
        }

        guard digitsOnly.count == fullLength else {
            return BarcodeValidationDiagnosis(
                isValid: false,
                resolvedSymbology: symbology,
                normalizedPayload: digitsOnly,
                statusMessage: "Enter \(dataLength) or \(fullLength) digits.",
                checksumVerified: false,
                semanticKind: .plainText
            )
        }

        let prefix = String(digitsOnly.dropLast())
        let expected = computeGS1CheckDigit(forDataDigits: prefix) ?? 0
        let actual = digitsOnly.last?.wholeNumberValue ?? -1
        if actual == expected {
            return BarcodeValidationDiagnosis(
                isValid: true,
                resolvedSymbology: symbology,
                normalizedPayload: digitsOnly,
                statusMessage: "Valid \(label)",
                checksumVerified: true,
                semanticKind: classifySemanticKind(digitsOnly)
            )
        } else {
            return BarcodeValidationDiagnosis(
                isValid: false,
                resolvedSymbology: symbology,
                normalizedPayload: digitsOnly,
                statusMessage: "Check digit should end in \(expected).",
                checksumVerified: false,
                semanticKind: .plainText
            )
        }
    }

    public static func encodeLinearModules(
        payload rawPayload: String,
        symbology: BarcodeSymbologyKind
    ) -> [Bool]? {
        let diag = validate(payload: rawPayload, symbology: symbology)
        guard diag.isValid else { return nil }

        switch diag.resolvedSymbology {
        case .ean13:
            return encodeEAN13Modules(diag.normalizedPayload)
        case .upca:
            return encodeEAN13Modules("0" + diag.normalizedPayload)
        case .ean8:
            return encodeEAN8Modules(diag.normalizedPayload)
        case .code128:
            return encodeCode128BModules(diag.normalizedPayload)
        default:
            return nil
        }
    }

    private static func encodeEAN13Modules(_ thirteenDigits: String) -> [Bool]? {
        let digits = thirteenDigits.compactMap(\.wholeNumberValue)
        guard digits.count == 13 else { return nil }
        let parityPattern = Array(ean13FirstDigitParities[digits[0]])
        var bits = String(repeating: "0", count: 11) + "101"
        for i in 0..<6 {
            let d = digits[i + 1]
            bits += (parityPattern[i] == "G") ? eanGCodes[d] : eanLCodes[d]
        }
        bits += "01010"
        for i in 7..<13 {
            bits += eanRCodes[digits[i]]
        }
        bits += "101" + String(repeating: "0", count: 11)
        return bits.map { $0 == "1" }
    }

    private static func encodeEAN8Modules(_ eightDigits: String) -> [Bool]? {
        let digits = eightDigits.compactMap(\.wholeNumberValue)
        guard digits.count == 8 else { return nil }
        var bits = String(repeating: "0", count: 9) + "101"
        for i in 0..<4 { bits += eanLCodes[digits[i]] }
        bits += "01010"
        for i in 4..<8 { bits += eanRCodes[digits[i]] }
        bits += "101" + String(repeating: "0", count: 9)
        return bits.map { $0 == "1" }
    }

    private static func encodeCode128BModules(_ asciiText: String) -> [Bool]? {
        guard !asciiText.isEmpty else { return nil }
        var values: [Int] = [104]
        var checksum = 104
        for (position, scalar) in asciiText.unicodeScalars.enumerated() {
            guard scalar.value >= 32 && scalar.value <= 126 else { return nil }
            let codeVal = Int(scalar.value) - 32
            values.append(codeVal)
            checksum += codeVal * (position + 1)
        }
        values.append(checksum % 103)
        values.append(106)

        var modules: [Bool] = Array(repeating: false, count: 10)
        for val in values {
            let widths = code128WidthPatterns[val]
            var isBar = true
            for ch in widths {
                let count = ch.wholeNumberValue ?? 1
                modules.append(contentsOf: Array(repeating: isBar, count: count))
                isBar.toggle()
            }
        }
        modules.append(contentsOf: Array(repeating: false, count: 10))
        return modules
    }

    #if canImport(CoreGraphics)
    #if canImport(CoreImage) && !os(watchOS)
    private static let sharedCIContext = CIContext(options: [.useSoftwareRenderer: false])
    #endif

    public static func renderCGImage(
        payload rawPayload: String,
        symbology requestedSymbology: BarcodeSymbologyKind = .auto,
        qrCorrectionLevel: BarcodeQRCorrectionLevel = .medium,
        targetPixelWidth: Int = 720,
        targetPixelHeight: Int? = nil
    ) -> CGImage? {
        let diag = validate(payload: rawPayload, symbology: requestedSymbology)
        guard diag.isValid else { return nil }

        let resolved = diag.resolvedSymbology
        if let modules = encodeLinearModules(payload: diag.normalizedPayload, symbology: resolved) {
            let barScale = max(3, targetPixelWidth / max(1, modules.count))
            let width = modules.count * barScale
            let height = targetPixelHeight ?? max(140, Int(Double(width) * 0.34))
            return renderLinearModulesToCGImage(modules: modules, width: width, height: height, barScale: barScale)
        }

        #if canImport(CoreImage) && !os(watchOS)
        return renderCoreImageBarcode(
            normalizedPayload: diag.normalizedPayload,
            symbology: resolved,
            qrCorrectionLevel: qrCorrectionLevel,
            targetPixelWidth: max(240, targetPixelWidth)
        )
        #else
        return nil
        #endif
    }

    private static func renderLinearModulesToCGImage(
        modules: [Bool],
        width: Int,
        height: Int,
        barScale: Int
    ) -> CGImage? {
        let vPad = max(12, height / 10)
        let totalHeight = height + vPad * 2
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: totalHeight,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: totalHeight))
        ctx.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)

        var idx = 0
        while idx < modules.count {
            if modules[idx] {
                var runEnd = idx + 1
                while runEnd < modules.count && modules[runEnd] {
                    runEnd += 1
                }
                ctx.fill(CGRect(x: idx * barScale, y: vPad, width: (runEnd - idx) * barScale, height: height))
                idx = runEnd
            } else {
                idx += 1
            }
        }
        return ctx.makeImage()
    }

    #if canImport(CoreImage) && !os(watchOS)
    private static func renderCoreImageBarcode(
        normalizedPayload: String,
        symbology: BarcodeSymbologyKind,
        qrCorrectionLevel: BarcodeQRCorrectionLevel,
        targetPixelWidth: Int
    ) -> CGImage? {
        let data = Data(normalizedPayload.utf8)
        let filterName: String
        switch symbology {
        case .qr, .auto: filterName = "CIQRCodeGenerator"
        case .pdf417: filterName = "CIPDF417BarcodeGenerator"
        case .aztec: filterName = "CIAztecCodeGenerator"
        case .code128: filterName = "CICode128BarcodeGenerator"
        default: return nil
        }

        guard let filter = CIFilter(name: filterName) else { return nil }
        filter.setValue(data, forKey: "inputMessage")
        if filterName == "CIQRCodeGenerator" {
            filter.setValue(qrCorrectionLevel.rawValue, forKey: "inputCorrectionLevel")
        } else if filterName == "CICode128BarcodeGenerator" {
            filter.setValue(10.0, forKey: "inputQuietSpace")
        }

        guard let output = filter.outputImage else { return nil }
        let extent = output.extent.integral
        guard extent.width > 0, extent.height > 0 else { return nil }

        let scale = CGFloat(max(2, Int((CGFloat(targetPixelWidth) / extent.width).rounded(.up))))
        let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let rawCG = sharedCIContext.createCGImage(scaled, from: scaled.extent.integral) else { return nil }

        let quietPad = Int(max(16, scale * 2))
        let outW = rawCG.width + quietPad * 2
        let outH = rawCG.height + quietPad * 2
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: outW,
            height: outH,
            bitsPerComponent: 8,
            bytesPerRow: outW * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return rawCG
        }
        ctx.interpolationQuality = .none
        ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: outW, height: outH))
        ctx.draw(rawCG, in: CGRect(x: quietPad, y: quietPad, width: rawCG.width, height: rawCG.height))
        return ctx.makeImage()
    }
    #endif

    #if canImport(ImageIO) && canImport(UniformTypeIdentifiers)
    public static func renderPNGData(
        payload rawPayload: String,
        symbology requestedSymbology: BarcodeSymbologyKind = .auto,
        qrCorrectionLevel: BarcodeQRCorrectionLevel = .medium,
        targetPixelWidth: Int = 960
    ) -> Data? {
        guard let cgImage = renderCGImage(
            payload: rawPayload,
            symbology: requestedSymbology,
            qrCorrectionLevel: qrCorrectionLevel,
            targetPixelWidth: targetPixelWidth
        ) else {
            return nil
        }
        return encodePNGData(from: cgImage)
    }

    public static func encodePNGData(from cgImage: CGImage) -> Data? {
        let mutableData = CFDataCreateMutable(nil, 0)!
        guard let destination = CGImageDestinationCreateWithData(
            mutableData,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }
        CGImageDestinationAddImage(destination, cgImage, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return mutableData as Data
    }
    #endif
    #endif

    #if canImport(Vision) && canImport(CoreGraphics) && !os(watchOS)
    public static func detectBarcodes(in cgImage: CGImage) -> [DetectedBarcodeResult] {
        let request = VNDetectBarcodesRequest()
        request.symbologies = [
            .qr, .ean13, .ean8, .upce, .code128, .code39, .code93, .itf14, .pdf417, .aztec, .dataMatrix
        ]
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return []
        }

        let observations = request.results ?? []
        var seen = Set<String>()
        var results: [DetectedBarcodeResult] = []
        for obs in observations {
            guard let rawPayload = obs.payloadStringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !rawPayload.isEmpty else {
                continue
            }
            let mappedSymbology = mapVisionSymbology(obs.symbology, payload: rawPayload)
            let dedupeKey = "\(mappedSymbology.rawValue)|\(rawPayload)"
            guard seen.insert(dedupeKey).inserted else { continue }
            results.append(
                DetectedBarcodeResult(
                    payload: rawPayload,
                    symbology: mappedSymbology,
                    rawSymbologyIdentifier: obs.symbology.rawValue,
                    confidence: obs.confidence
                )
            )
        }
        return results
    }

    #if canImport(ImageIO)
    public static func detectBarcodes(in imageData: Data) -> [DetectedBarcodeResult] {
        guard !imageData.isEmpty,
              let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return []
        }
        return detectBarcodes(in: cgImage)
    }
    #endif

    private static func mapVisionSymbology(_ sym: VNBarcodeSymbology, payload: String) -> BarcodeSymbologyKind {
        switch sym {
        case .qr: return .qr
        case .ean13: return .ean13
        case .ean8: return .ean8
        case .upce: return .upca
        case .pdf417: return .pdf417
        case .aztec: return .aztec
        default: return .code128
        }
    }
    #endif
}

// MARK: - 3. CurioVaultSessionStore Barcode Lookup & Record Matching

extension CurioVaultSessionStore {
    public func findDocumentsMatchingBarcode(_ scannedCode: String) -> [DocumentRecord] {
        let cleaned = scannedCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return [] }
        let normalizedDigits = cleaned
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")
        let upcTrimmed: String? = (normalizedDigits.count == 13 && normalizedDigits.hasPrefix("0") && normalizedDigits.allSatisfy(\.isWholeNumber))
            ? String(normalizedDigits.dropFirst())
            : nil
        let eanPadded: String? = (normalizedDigits.count == 12 && normalizedDigits.allSatisfy(\.isWholeNumber))
            ? ("0" + normalizedDigits)
            : nil

        let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        let unlockedCols = Set(
            collections
                .filter { isCollectionUnlocked($0) && !(isOffline && $0.containerKind == .webClips) }
                .map(\.id)
        )

        var matches: [DocumentRecord] = []
        for docID in orderedDocumentIDs {
            guard let doc = documentsByID[docID], unlockedCols.contains(doc.collectionID) else { continue }
            if doc.shortID.caseInsensitiveCompare(cleaned) == .orderedSame {
                matches.append(doc)
                continue
            }
            let colFields = fieldsByCollection[doc.collectionID] ?? []
            var matchedDoc = false
            for field in colFields {
                guard let val = doc.values[field.id], !val.isEmpty else { continue }
                let candidateStrings: [String]
                switch val {
                case .text(let s): candidateStrings = [s]
                case .integer(let n): candidateStrings = [String(n)]
                case .group(let items):
                    candidateStrings = items.compactMap {
                        if case .text(let s) = $0 { return s }
                        return nil
                    }
                default: candidateStrings = []
                }

                for candidate in candidateStrings {
                    let trimmedCandidate = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmedCandidate.isEmpty else { continue }
                    if trimmedCandidate.caseInsensitiveCompare(cleaned) == .orderedSame {
                        matchedDoc = true
                        break
                    }
                    let candDigits = trimmedCandidate
                        .replacingOccurrences(of: "-", with: "")
                        .replacingOccurrences(of: " ", with: "")
                    if !normalizedDigits.isEmpty,
                       candDigits == normalizedDigits
                        || (upcTrimmed != nil && candDigits == upcTrimmed)
                        || (eanPadded != nil && candDigits == eanPadded) {
                        matchedDoc = true
                        break
                    }
                }
                if matchedDoc { break }
            }
            if matchedDoc {
                matches.append(doc)
            }
        }
        return matches
    }
}
