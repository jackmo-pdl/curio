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

// MARK: - 1. Barcode Symbologies, Precision Generation Options & Detection Models

/// Supported 1D and 2D barcode formats across Barcode Studio and `FieldKind.barcode`.
public enum BarcodeSymbologyKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case auto
    case qr
    case dataMatrix
    case pdf417
    case aztec
    case code128
    case gs1_128
    case ean13
    case ean8
    case upca
    case upce
    case itf14
    case code39
    case code93
    case codabar

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: return "Auto-Detect"
        case .qr: return "QR Code"
        case .dataMatrix: return "DataMatrix (ECC 200)"
        case .pdf417: return "PDF417"
        case .aztec: return "Aztec"
        case .code128: return "Code 128"
        case .gs1_128: return "GS1-128"
        case .ean13: return "EAN-13 / ISBN"
        case .ean8: return "EAN-8"
        case .upca: return "UPC-A"
        case .upce: return "UPC-E"
        case .itf14: return "ITF-14"
        case .code39: return "Code 39"
        case .code93: return "Code 93"
        case .codabar: return "Codabar"
        }
    }

    public var shortBadgeTitle: String {
        switch self {
        case .auto: return "AUTO"
        case .qr: return "QR"
        case .dataMatrix: return "DATAMATRIX"
        case .pdf417: return "PDF417"
        case .aztec: return "AZTEC"
        case .code128: return "CODE 128"
        case .gs1_128: return "GS1-128"
        case .ean13: return "EAN-13"
        case .ean8: return "EAN-8"
        case .upca: return "UPC-A"
        case .upce: return "UPC-E"
        case .itf14: return "ITF-14"
        case .code39: return "CODE 39"
        case .code93: return "CODE 93"
        case .codabar: return "CODABAR"
        }
    }

    public var subtitle: String {
        switch self {
        case .auto: return "Automatically picks ISBN/EAN, UPC, GS1-128, QR, PDF417, or Code 128 from the value"
        case .qr: return "2D matrix for URLs, deep links, Wi-Fi credentials, payments, and smart-home setup"
        case .dataMatrix: return "ISO/IEC 16022 ECC 200 2D matrix for medical UDI, electronics, and small components"
        case .pdf417: return "ISO/IEC 15438 stacked 2D barcode for shipping manifests, boarding passes, and structured records"
        case .aztec: return "Compact center-bullseye 2D code for transit passes, airline tickets, and lab vials"
        case .code128: return "Auto A/B/C subset-optimized 1D barcode for SKUs, serial numbers, and asset tags"
        case .gs1_128: return "FNC1 logistics & medical 1D barcode encoding GS1 Application Identifiers (GTIN, Lot, Expiry)"
        case .ean13: return "13-digit GS1 retail and ISBN-13 book barcode with Mod-10 check digit and optional 2/5-digit add-on"
        case .ean8: return "Compact 8-digit GS1 retail package barcode with Mod-10 check digit"
        case .upca: return "12-digit North American retail product barcode with Mod-10 check digit"
        case .upce: return "Zero-suppressed 8-digit compact North American retail barcode expandable to UPC-A"
        case .itf14: return "14-digit Interleaved 2 of 5 outer shipping carton GTIN barcode with bearer frame bars"
        case .code39: return "Industrial & defense alphanumeric 1D barcode (ISO/IEC 16388) with optional Mod-43 checksum"
        case .code93: return "High-density alphanumeric 1D barcode with dual Mod-47 (C & K) check characters"
        case .codabar: return "Library, blood-bank, and airbill 1D barcode with A–D start and stop guards"
        }
    }

    public var symbolName: String {
        switch self {
        case .auto: return "sparkles"
        case .qr, .aztec: return "qrcode"
        case .dataMatrix: return "square.grid.3x3.topleft.filled"
        case .pdf417: return "rectangle.grid.1x2"
        case .code128, .gs1_128, .ean13, .ean8, .upca, .upce, .itf14, .code39, .code93, .codabar:
            return "barcode"
        }
    }

    public var isTwoDimensional: Bool {
        switch self {
        case .qr, .dataMatrix, .pdf417, .aztec:
            return true
        case .auto, .code128, .gs1_128, .ean13, .ean8, .upca, .upce, .itf14, .code39, .code93, .codabar:
            return false
        }
    }

    public static var twoDimensionalCases: [BarcodeSymbologyKind] {
        [.qr, .dataMatrix, .pdf417, .aztec]
    }

    public static var linearCases: [BarcodeSymbologyKind] {
        [.code128, .gs1_128, .ean13, .upca, .upce, .ean8, .itf14, .code39, .code93, .codabar]
    }

    public static var concreteCases: [BarcodeSymbologyKind] {
        twoDimensionalCases + linearCases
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

public enum BarcodePDF417CompactionMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case auto
    case text
    case byte
    case numeric

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: return "Automatic"
        case .text: return "Text"
        case .byte: return "Byte / Binary"
        case .numeric: return "Numeric"
        }
    }
}

public struct BarcodePDF417Options: Codable, Hashable, Sendable {
    public var dataColumns: Int?
    public var rows: Int?
    public var errorCorrectionLevel: Int?
    public var compactionMode: BarcodePDF417CompactionMode
    public var isCompact: Bool
    public var preserveRawControlCharacters: Bool
    public var moduleHeightRatio: Double

    public init(
        dataColumns: Int? = nil,
        rows: Int? = nil,
        errorCorrectionLevel: Int? = nil,
        compactionMode: BarcodePDF417CompactionMode = .auto,
        isCompact: Bool = false,
        preserveRawControlCharacters: Bool = true,
        moduleHeightRatio: Double = 3.2
    ) {
        self.dataColumns = dataColumns.map { max(1, min(30, $0)) }
        self.rows = rows.map { max(3, min(90, $0)) }
        self.errorCorrectionLevel = errorCorrectionLevel.map { max(0, min(8, $0)) }
        self.compactionMode = compactionMode
        self.isCompact = isCompact
        self.preserveRawControlCharacters = preserveRawControlCharacters
        self.moduleHeightRatio = max(2.0, min(6.0, moduleHeightRatio))
    }

    public static let standard = BarcodePDF417Options()

    public static let aamvaDefault = BarcodePDF417Options(
        dataColumns: 13,
        rows: nil,
        errorCorrectionLevel: 5,
        compactionMode: .auto,
        isCompact: false,
        preserveRawControlCharacters: true,
        moduleHeightRatio: 3.0
    )
}

public struct BarcodeGenerationOptions: Codable, Hashable, Sendable {
    public var qrCorrectionLevel: BarcodeQRCorrectionLevel
    public var pdf417: BarcodePDF417Options
    public var dataMatrixPreferRectangular: Bool
    public var code39IncludeMod43Checksum: Bool
    public var itf14IncludeBearerBars: Bool
    public var codabarStartGuard: String
    public var codabarStopGuard: String

    public init(
        qrCorrectionLevel: BarcodeQRCorrectionLevel = .medium,
        pdf417: BarcodePDF417Options = .standard,
        dataMatrixPreferRectangular: Bool = false,
        code39IncludeMod43Checksum: Bool = false,
        itf14IncludeBearerBars: Bool = true,
        codabarStartGuard: String = "A",
        codabarStopGuard: String = "A"
    ) {
        self.qrCorrectionLevel = qrCorrectionLevel
        self.pdf417 = pdf417
        self.dataMatrixPreferRectangular = dataMatrixPreferRectangular
        self.code39IncludeMod43Checksum = code39IncludeMod43Checksum
        self.itf14IncludeBearerBars = itf14IncludeBearerBars
        self.codabarStartGuard = Self.cleanCodabarGuard(codabarStartGuard)
        self.codabarStopGuard = Self.cleanCodabarGuard(codabarStopGuard)
    }

    private static func cleanCodabarGuard(_ raw: String) -> String {
        let ch = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased().first ?? "A"
        return ["A", "B", "C", "D"].contains(String(ch)) ? String(ch) : "A"
    }

    public static let standard = BarcodeGenerationOptions()
}

public struct Barcode2DMatrix: Hashable, Sendable {
    public let width: Int
    public let height: Int
    public let modules: [Bool]
    public let moduleAspectHeight: Double
    public let quietZoneModules: Int

    public init(
        width: Int,
        height: Int,
        modules: [Bool],
        moduleAspectHeight: Double = 1.0,
        quietZoneModules: Int = 2
    ) {
        self.width = width
        self.height = height
        self.modules = modules
        self.moduleAspectHeight = moduleAspectHeight
        self.quietZoneModules = quietZoneModules
    }

    @inline(__always)
    public func module(x: Int, y: Int) -> Bool {
        guard x >= 0, x < width, y >= 0, y < height else { return false }
        return modules[y * width + x]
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
    case gs1DigitalLink(String)
    case webURL(String)
    case isbn13(String)
    case gs1Retail(String)
    case medicalUDI(String)
    case paymentQR(String)
    case smartHomeSetup(String)
    case aamvaID(String)
    case wifiNetwork(ssid: String, security: String)
    case email(String)
    case phone(String)
    case plainText

    public var badgeLabel: String {
        switch self {
        case .curioDeepLink: return "Curio Link"
        case .gs1DigitalLink: return "GS1 Digital Link"
        case .webURL: return "Web Link"
        case .isbn13: return "ISBN-13"
        case .gs1Retail: return "Retail Code"
        case .medicalUDI: return "Medical UDI"
        case .paymentQR: return "Payment QR"
        case .smartHomeSetup: return "Smart Home Setup"
        case .aamvaID: return "ID / Record"
        case .wifiNetwork(let ssid, _): return ssid.isEmpty ? "Wi-Fi" : "Wi-Fi — \(ssid)"
        case .email: return "Email"
        case .phone: return "Phone"
        case .plainText: return "Code"
        }
    }

    public var symbolName: String {
        switch self {
        case .curioDeepLink: return "link.badge.plus"
        case .gs1DigitalLink: return "qrcode.viewfinder"
        case .webURL: return "safari"
        case .isbn13: return "book.closed"
        case .gs1Retail: return "tag"
        case .medicalUDI: return "cross.case"
        case .paymentQR: return "creditcard"
        case .smartHomeSetup: return "homekit"
        case .aamvaID: return "person.text.rectangle"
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

public struct DetectedPDF417Layout: Codable, Hashable, Sendable {
    public let columnCount: Int
    public let rowCount: Int
    public let errorCorrectionLevel: Int
    public let isCompact: Bool

    public init(columnCount: Int, rowCount: Int, errorCorrectionLevel: Int, isCompact: Bool) {
        self.columnCount = columnCount
        self.rowCount = rowCount
        self.errorCorrectionLevel = errorCorrectionLevel
        self.isCompact = isCompact
    }

    public var asPDF417Options: BarcodePDF417Options {
        BarcodePDF417Options(
            dataColumns: columnCount > 0 ? columnCount : nil,
            rows: rowCount > 0 ? rowCount : nil,
            errorCorrectionLevel: (0...8).contains(errorCorrectionLevel) ? errorCorrectionLevel : nil,
            compactionMode: .auto,
            isCompact: isCompact,
            preserveRawControlCharacters: true
        )
    }
}

public struct BarcodeNormalizedRect: Codable, Hashable, Sendable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(x: Double = 0, y: Double = 0, width: Double = 1, height: Double = 1) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public static let full = BarcodeNormalizedRect(x: 0, y: 0, width: 1, height: 1)

    #if canImport(CoreGraphics)
    public init(_ rect: CGRect) {
        self.x = Double(rect.origin.x)
        self.y = Double(rect.origin.y)
        self.width = Double(rect.size.width)
        self.height = Double(rect.size.height)
    }

    public var cgRect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }
    #endif
}

public struct DetectedBarcodeResult: Hashable, Sendable, Identifiable {
    public let id: UUID
    public let payload: String
    public let rawPayloadData: Data?
    public let supplementalPayload: String?
    public let symbology: BarcodeSymbologyKind
    public let rawSymbologyIdentifier: String
    public let confidence: Float
    public let isGS1DataCarrier: Bool
    public let isColorInverted: Bool
    public let boundingBox: BarcodeNormalizedRect
    public let pdf417Layout: DetectedPDF417Layout?
    public let detectedViaPreDetector: Bool
    public let semanticKind: BarcodePayloadSemanticKind

    public init(
        id: UUID = UUID(),
        payload: String,
        rawPayloadData: Data? = nil,
        supplementalPayload: String? = nil,
        symbology: BarcodeSymbologyKind,
        rawSymbologyIdentifier: String,
        confidence: Float = 1.0,
        isGS1DataCarrier: Bool = false,
        isColorInverted: Bool = false,
        boundingBox: BarcodeNormalizedRect = .full,
        pdf417Layout: DetectedPDF417Layout? = nil,
        detectedViaPreDetector: Bool = false,
        semanticKind: BarcodePayloadSemanticKind? = nil
    ) {
        self.id = id
        self.payload = payload
        self.rawPayloadData = rawPayloadData
        self.supplementalPayload = supplementalPayload
        self.symbology = symbology
        self.rawSymbologyIdentifier = rawSymbologyIdentifier
        self.confidence = confidence
        self.isGS1DataCarrier = isGS1DataCarrier
        self.isColorInverted = isColorInverted
        self.boundingBox = boundingBox
        self.pdf417Layout = pdf417Layout
        self.detectedViaPreDetector = detectedViaPreDetector
        self.semanticKind = semanticKind ?? BarcodeEngine.classifySemanticKind(payload)
    }
}

// MARK: - 2. Deterministic Barcode Validation, GS1 Checksum, Rendering & Vision Decoding Engine

public enum BarcodeEngine {
    static let eanLCodes: [String] = [
        "0001101", "0011001", "0010011", "0111101", "0100011",
        "0110001", "0101111", "0111011", "0110111", "0001011"
    ]

    static let eanGCodes: [String] = [
        "0100111", "0110011", "0011011", "0100001", "0011101",
        "0111001", "0000101", "0010001", "0001001", "0010111"
    ]

    static let eanRCodes: [String] = [
        "1110010", "1100110", "1101100", "1000010", "1011100",
        "1001110", "1010000", "1000100", "1001000", "1110100"
    ]

    static let ean13FirstDigitParities: [String] = [
        "LLLLLL", "LLGLGG", "LLGGLG", "LLGGGL", "LGLLGG",
        "LGGLLG", "LGGGLL", "LGLGLG", "LGLGGL", "LGGLGL"
    ]

    static let code128WidthPatterns: [String] = [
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

    /// Detects whether a payload contains AAMVA headers or raw ASCII control delimiters (`RS`, `FS`, `GS`, `CR`, etc.)
    /// that must never be stripped by `.trimmingCharacters(in: .whitespacesAndNewlines)`.
    public static func hasSignificantControlOrAAMVAStructure(_ raw: String) -> Bool {
        if raw.hasPrefix("@\n") || raw.hasPrefix("@\r") || raw.contains("ANSI ") || raw.contains("AAMVA") {
            return true
        }
        for scalar in raw.unicodeScalars {
            let v = scalar.value
            if v == 13 || v == 28 || v == 29 || v == 30 {
                return true
            }
        }
        return false
    }

    public static func normalizePreservingControlStructureIfNeeded(
        _ raw: String,
        symbology: BarcodeSymbologyKind,
        options: BarcodeGenerationOptions = .standard
    ) -> String {
        if hasSignificantControlOrAAMVAStructure(raw) {
            return raw
        }
        if symbology == .pdf417 && options.pdf417.preserveRawControlCharacters {
            // Strip only accidental empty input check; preserve intentional multiline/trailing structure if non-empty
            if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return ""
            }
            return raw
        }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func classifySemanticKind(_ raw: String) -> BarcodePayloadSemanticKind {
        if BarcodeAAMVACodec.looksLikeAAMVA(raw) {
            return .aamvaID("AAMVA")
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .plainText }
        let lower = trimmed.lowercased()
        let upper = trimmed.uppercased()

        if lower.hasPrefix("curio://") || lower.hasPrefix("curio-pair://") {
            return .curioDeepLink(trimmed)
        }
        if upper.hasPrefix("MT:") || upper.hasPrefix("X-HM://") {
            return .smartHomeSetup(trimmed)
        }
        if BarcodeExtendedStandardsParser.looksLikePaymentQR(trimmed) {
            return .paymentQR(trimmed)
        }
        if BarcodeExtendedStandardsParser.looksLikeHIBCOrISBT(trimmed) {
            return .medicalUDI(trimmed)
        }
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            if BarcodeExtendedStandardsParser.looksLikeGS1DigitalLink(trimmed) {
                return .gs1DigitalLink(trimmed)
            }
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

        let digitsOnly = trimmed.filter { $0 != "-" && $0 != " " && $0 != "+" }
        if digitsOnly.allSatisfy(\.isWholeNumber) {
            let primary13 = String(digitsOnly.prefix(13))
            if (digitsOnly.count == 13 || digitsOnly.count == 15 || digitsOnly.count == 18),
               (primary13.hasPrefix("978") || primary13.hasPrefix("979")),
               verifyGS1Mod10(primary13) {
                return .isbn13(primary13)
            }
            if [8, 12, 13, 14].contains(digitsOnly.count), verifyGS1Mod10(digitsOnly) {
                return .gs1Retail(digitsOnly)
            }
            if let expandedUPCA = BarcodeLinearEncoders.expandUPCEToUPCA(digitsOnly) {
                return .gs1Retail(expandedUPCA)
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

    public static func makeGS1PresetPayload(
        gtin: String,
        expirationYYMMDD: String,
        lotNumber: String,
        serialNumber: String,
        useDigitalLinkURL: Bool
    ) -> String {
        let rawDigits = gtin.filter(\.isWholeNumber)
        let gtin14: String = {
            if rawDigits.isEmpty { return "09501101530003" }
            if rawDigits.count == 14 { return rawDigits }
            if [8, 12, 13].contains(rawDigits.count), verifyGS1Mod10(rawDigits) {
                return String(repeating: "0", count: 14 - rawDigits.count) + rawDigits
            }
            let base13 = String((String(repeating: "0", count: max(0, 13 - rawDigits.count)) + rawDigits).prefix(13))
            let check = computeGS1CheckDigit(forDataDigits: base13) ?? 0
            return "\(base13)\(check)"
        }()
        let expDigits = String(expirationYYMMDD.filter(\.isWholeNumber).prefix(6))
        let cleanLot = String(lotNumber.trimmingCharacters(in: .whitespacesAndNewlines).prefix(20))
        let cleanSerial = String(serialNumber.trimmingCharacters(in: .whitespacesAndNewlines).prefix(20))

        if useDigitalLinkURL {
            var path = "https://id.gs1.org/01/\(gtin14)"
            let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#"))
            if !cleanLot.isEmpty {
                let enc = cleanLot.addingPercentEncoding(withAllowedCharacters: allowed) ?? cleanLot
                path += "/10/\(enc)"
            }
            if !cleanSerial.isEmpty {
                let enc = cleanSerial.addingPercentEncoding(withAllowedCharacters: allowed) ?? cleanSerial
                path += "/21/\(enc)"
            }
            if expDigits.count == 6 {
                path += "?17=\(expDigits)"
            }
            return path
        } else {
            var out = "(01)\(gtin14)"
            if expDigits.count == 6 { out += "(17)\(expDigits)" }
            if !cleanLot.isEmpty { out += "(10)\(cleanLot)" }
            if !cleanSerial.isEmpty { out += "(21)\(cleanSerial)" }
            return out
        }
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

    /// Expands a 6-, 7-, or 8-digit UPC-E barcode into its canonical 12-digit UPC-A string.
    public static func expandUPCEToUPCA(_ rawUPCE: String) -> String? {
        BarcodeLinearEncoders.expandUPCEToUPCA(rawUPCE)
    }

    /// Compresses a eligible 12-digit UPC-A string into its 8-digit zero-suppressed UPC-E representation.
    public static func compressUPCAToUPCE(_ rawUPCA: String) -> String? {
        BarcodeLinearEncoders.compressUPCAToUPCE(rawUPCA)
    }

    public static func inferSymbology(for rawPayload: String) -> BarcodeSymbologyKind {
        if BarcodeAAMVACodec.looksLikeAAMVA(rawPayload) {
            return .pdf417
        }
        let trimmed = rawPayload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .qr }

        if trimmed.hasPrefix("\u{1D}") || (trimmed.hasPrefix("(01)") && trimmed.count <= 48 && !trimmed.contains("\n")) {
            return .gs1_128
        }

        let strippedDigits = trimmed
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "+", with: "")
        if strippedDigits.allSatisfy(\.isWholeNumber) {
            if strippedDigits.count == 14 && verifyGS1Mod10(strippedDigits) { return .itf14 }
            if strippedDigits.count == 13 && verifyGS1Mod10(strippedDigits) { return .ean13 }
            if (strippedDigits.count == 15 || strippedDigits.count == 18),
               verifyGS1Mod10(String(strippedDigits.prefix(13))) {
                return .ean13
            }
            if strippedDigits.count == 12 && verifyGS1Mod10(strippedDigits) { return .upca }
            if strippedDigits.count == 8 {
                if verifyGS1Mod10(strippedDigits) {
                    return .ean8
                }
                if BarcodeLinearEncoders.expandUPCEToUPCA(strippedDigits) != nil {
                    return .upce
                }
            }
        }

        let lower = trimmed.lowercased()
        let upper = trimmed.uppercased()
        if trimmed.contains("\n")
            || trimmed.contains("\r")
            || trimmed.count > 44
            || lower.hasPrefix("http://")
            || lower.hasPrefix("https://")
            || lower.hasPrefix("curio://")
            || lower.hasPrefix("curio-pair://")
            || lower.hasPrefix("wifi:")
            || lower.hasPrefix("mailto:")
            || lower.hasPrefix("otpauth://")
            || upper.hasPrefix("MT:")
            || upper.hasPrefix("X-HM://") {
            return .qr
        }

        let isPrintableASCII = trimmed.unicodeScalars.allSatisfy { $0.value >= 32 && $0.value <= 126 }
        return isPrintableASCII ? .code128 : .qr
    }

    public static func validate(
        payload rawPayload: String,
        symbology requestedSymbology: BarcodeSymbologyKind = .auto,
        options: BarcodeGenerationOptions = .standard
    ) -> BarcodeValidationDiagnosis {
        let resolved = (requestedSymbology == .auto) ? inferSymbology(for: rawPayload) : requestedSymbology
        let workingPayload = normalizePreservingControlStructureIfNeeded(rawPayload, symbology: resolved, options: options)
        let trimmedCheck = rawPayload.trimmingCharacters(in: .whitespacesAndNewlines)
        let semantic = classifySemanticKind(workingPayload)

        guard !trimmedCheck.isEmpty else {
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
                normalizedPayload: workingPayload,
                statusMessage: "QR Code",
                checksumVerified: true,
                semanticKind: semantic
            )

        case .dataMatrix:
            let utf8Count = workingPayload.utf8.count
            guard utf8Count <= 1556 else {
                return BarcodeValidationDiagnosis(
                    isValid: false,
                    resolvedSymbology: .dataMatrix,
                    normalizedPayload: workingPayload,
                    statusMessage: "DataMatrix supports up to 1,556 bytes.",
                    checksumVerified: false,
                    semanticKind: semantic
                )
            }
            return BarcodeValidationDiagnosis(
                isValid: true,
                resolvedSymbology: .dataMatrix,
                normalizedPayload: workingPayload,
                statusMessage: "DataMatrix (ECC 200)",
                checksumVerified: true,
                semanticKind: semantic
            )

        case .pdf417:
            let utf8Count = workingPayload.utf8.count
            guard utf8Count <= 1850,
                  BarcodePDF417Encoder.canEncode(Data(workingPayload.utf8), options: effectivePDF417Options(for: workingPayload, base: options.pdf417)) else {
                return BarcodeValidationDiagnosis(
                    isValid: false,
                    resolvedSymbology: .pdf417,
                    normalizedPayload: workingPayload,
                    statusMessage: "Adjust PDF417 columns/rows or shorten content (up to 1,850 chars).",
                    checksumVerified: false,
                    semanticKind: semantic
                )
            }
            return BarcodeValidationDiagnosis(
                isValid: true,
                resolvedSymbology: .pdf417,
                normalizedPayload: workingPayload,
                statusMessage: "PDF417 Label",
                checksumVerified: true,
                semanticKind: semantic
            )

        case .aztec:
            return BarcodeValidationDiagnosis(
                isValid: true,
                resolvedSymbology: .aztec,
                normalizedPayload: workingPayload,
                statusMessage: "Aztec Code",
                checksumVerified: true,
                semanticKind: semantic
            )

        case .code128:
            let allASCII = trimmedCheck.unicodeScalars.allSatisfy { $0.value <= 127 }
            guard allASCII, trimmedCheck.count <= 80 else {
                return BarcodeValidationDiagnosis(
                    isValid: false,
                    resolvedSymbology: .code128,
                    normalizedPayload: trimmedCheck,
                    statusMessage: "Use ASCII letters, numbers, or control characters (up to 80 characters).",
                    checksumVerified: false,
                    semanticKind: semantic
                )
            }
            return BarcodeValidationDiagnosis(
                isValid: true,
                resolvedSymbology: .code128,
                normalizedPayload: trimmedCheck,
                statusMessage: "Code 128 (Auto A/B/C)",
                checksumVerified: true,
                semanticKind: semantic
            )

        case .gs1_128:
            return BarcodeLinearEncoders.validateGS1_128(trimmedCheck, semantic: semantic)

        case .ean13:
            return validateEAN13WithOptionalAddon(raw: trimmedCheck)

        case .upca:
            return validateFixedGS1(raw: trimmedCheck, symbology: .upca, dataLength: 11, label: "UPC-A")

        case .upce:
            return BarcodeLinearEncoders.validateUPCE(trimmedCheck)

        case .ean8:
            return validateFixedGS1(raw: trimmedCheck, symbology: .ean8, dataLength: 7, label: "EAN-8")

        case .itf14:
            return validateFixedGS1(raw: trimmedCheck, symbology: .itf14, dataLength: 13, label: "ITF-14")

        case .code39:
            return BarcodeLinearEncoders.validateCode39(trimmedCheck, includeMod43: options.code39IncludeMod43Checksum, semantic: semantic)

        case .code93:
            return BarcodeLinearEncoders.validateCode93(trimmedCheck, semantic: semantic)

        case .codabar:
            return BarcodeLinearEncoders.validateCodabar(
                trimmedCheck,
                startGuard: options.codabarStartGuard,
                stopGuard: options.codabarStopGuard,
                semantic: semantic
            )
        }
    }

    public static func effectivePDF417Options(
        for payload: String,
        base: BarcodePDF417Options
    ) -> BarcodePDF417Options {
        guard BarcodeAAMVACodec.looksLikeAAMVA(payload) else {
            return base
        }
        var tuned = base
        if tuned.dataColumns == nil {
            tuned.dataColumns = 13
        }
        if tuned.errorCorrectionLevel == nil {
            tuned.errorCorrectionLevel = 5
        }
        return tuned
    }

    private static func validateEAN13WithOptionalAddon(raw: String) -> BarcodeValidationDiagnosis {
        // Support 13-digit EAN/ISBN plus optional 2-digit or 5-digit price/issue supplemental add-on (e.g. "9780441172719 50999" or "9780441172719+05")
        let parts = raw
            .replacingOccurrences(of: "+", with: " ")
            .split(whereSeparator: { $0 == " " })
            .map { $0.replacingOccurrences(of: "-", with: "") }
        if parts.count == 2,
           parts[0].count == 13,
           (parts[1].count == 2 || parts[1].count == 5),
           parts[0].allSatisfy(\.isWholeNumber),
           parts[1].allSatisfy(\.isWholeNumber),
           verifyGS1Mod10(parts[0]) {
            let combined = "\(parts[0])+\(parts[1])"
            return BarcodeValidationDiagnosis(
                isValid: true,
                resolvedSymbology: .ean13,
                normalizedPayload: combined,
                statusMessage: "Valid ISBN / EAN-13 + \(parts[1].count)-digit Add-On",
                checksumVerified: true,
                semanticKind: classifySemanticKind(parts[0])
            )
        }
        return validateFixedGS1(raw: raw, symbology: .ean13, dataLength: 12, label: "ISBN / EAN-13")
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
        symbology: BarcodeSymbologyKind,
        options: BarcodeGenerationOptions = .standard
    ) -> [Bool]? {
        let diag = validate(payload: rawPayload, symbology: symbology, options: options)
        guard diag.isValid else { return nil }

        switch diag.resolvedSymbology {
        case .ean13:
            return BarcodeLinearEncoders.encodeEAN13WithOptionalAddonModules(diag.normalizedPayload)
        case .upca:
            return BarcodeLinearEncoders.encodeEAN13Modules("0" + diag.normalizedPayload)
        case .upce:
            return BarcodeLinearEncoders.encodeUPCEModules(diag.normalizedPayload)
        case .ean8:
            return BarcodeLinearEncoders.encodeEAN8Modules(diag.normalizedPayload)
        case .code128:
            return BarcodeLinearEncoders.encodeCode128AutoModules(diag.normalizedPayload, isGS1: false)
        case .gs1_128:
            return BarcodeLinearEncoders.encodeCode128AutoModules(diag.normalizedPayload, isGS1: true)
        case .itf14:
            return BarcodeLinearEncoders.encodeITF14Modules(diag.normalizedPayload)
        case .code39:
            return BarcodeLinearEncoders.encodeCode39Modules(diag.normalizedPayload, includeMod43: options.code39IncludeMod43Checksum)
        case .code93:
            return BarcodeLinearEncoders.encodeCode93Modules(diag.normalizedPayload)
        case .codabar:
            return BarcodeLinearEncoders.encodeCodabarModules(diag.normalizedPayload)
        default:
            return nil
        }
    }

    public static func encode2DMatrix(
        payload rawPayload: String,
        symbology: BarcodeSymbologyKind,
        options: BarcodeGenerationOptions = .standard
    ) -> Barcode2DMatrix? {
        let diag = validate(payload: rawPayload, symbology: symbology, options: options)
        guard diag.isValid else { return nil }

        let data = Data(diag.normalizedPayload.utf8)
        switch diag.resolvedSymbology {
        case .dataMatrix:
            return BarcodeDataMatrixEncoder.encodeMatrix(
                data,
                preferRectangular: options.dataMatrixPreferRectangular
            )
        case .pdf417:
            let tunedPDF417 = effectivePDF417Options(for: diag.normalizedPayload, base: options.pdf417)
            return BarcodePDF417Encoder.encodeMatrix(data, options: tunedPDF417)
        default:
            return nil
        }
    }

    #if canImport(CoreGraphics)
    private final class CachedBarcodeCGImage: NSObject, @unchecked Sendable {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }

    private final class BarcodeRenderCacheStore: @unchecked Sendable {
        let cache: NSCache<NSString, CachedBarcodeCGImage> = {
            let c = NSCache<NSString, CachedBarcodeCGImage>()
            c.countLimit = 128
            c.totalCostLimit = 24 * 1024 * 1024 // 24 MB decoded RGBA bitmap cap
            return c
        }()
    }

    private static let renderCacheStore = BarcodeRenderCacheStore()

    /// Evicts all cached rendered barcode bitmaps (invoked on vault lock, wipe, and memory warnings).
    public static func clearRenderCache() {
        renderCacheStore.cache.removeAllObjects()
    }

    private static func renderCacheKey(
        normalizedPayload: String,
        resolvedSymbology: BarcodeSymbologyKind,
        options: BarcodeGenerationOptions,
        targetPixelWidth: Int,
        targetPixelHeight: Int?
    ) -> NSString {
        let pdf = options.pdf417
        let key = "\(resolvedSymbology.rawValue)|\(targetPixelWidth)|\(targetPixelHeight ?? -1)|\(options.qrCorrectionLevel.rawValue)|\(options.dataMatrixPreferRectangular ? 1 : 0)|\(options.code39IncludeMod43Checksum ? 1 : 0)|\(options.itf14IncludeBearerBars ? 1 : 0)|\(options.codabarStartGuard)\(options.codabarStopGuard)|\(pdf.dataColumns ?? -1):\(pdf.rows ?? -1):\(pdf.errorCorrectionLevel ?? -1):\(pdf.compactionMode.rawValue):\(pdf.isCompact ? 1 : 0):\(pdf.preserveRawControlCharacters ? 1 : 0):\(pdf.moduleHeightRatio.bitPattern)|\(normalizedPayload)"
        return key as NSString
    }

    #if canImport(CoreImage) && !os(watchOS)
    private static let sharedCIContext = CIContext(options: [.useSoftwareRenderer: false])
    #endif

    public static func renderCGImage(
        payload rawPayload: String,
        symbology requestedSymbology: BarcodeSymbologyKind = .auto,
        qrCorrectionLevel: BarcodeQRCorrectionLevel = .medium,
        options: BarcodeGenerationOptions? = nil,
        targetPixelWidth: Int = 720,
        targetPixelHeight: Int? = nil
    ) -> CGImage? {
        let resolvedOptions: BarcodeGenerationOptions = {
            if let options { return options }
            return BarcodeGenerationOptions(qrCorrectionLevel: qrCorrectionLevel)
        }()
        let diag = validate(payload: rawPayload, symbology: requestedSymbology, options: resolvedOptions)
        guard diag.isValid else { return nil }

        let resolved = diag.resolvedSymbology
        let cacheKey = renderCacheKey(
            normalizedPayload: diag.normalizedPayload,
            resolvedSymbology: resolved,
            options: resolvedOptions,
            targetPixelWidth: targetPixelWidth,
            targetPixelHeight: targetPixelHeight
        )
        if let cached = renderCacheStore.cache.object(forKey: cacheKey) {
            return cached.image
        }

        let rendered: CGImage?
        if let matrix = encode2DMatrix(payload: diag.normalizedPayload, symbology: resolved, options: resolvedOptions) {
            rendered = render2DMatrixToCGImage(matrix: matrix, targetPixelWidth: max(280, targetPixelWidth))
        } else if let modules = encodeLinearModules(payload: diag.normalizedPayload, symbology: resolved, options: resolvedOptions) {
            let barScale = max(3, targetPixelWidth / max(1, modules.count))
            let width = modules.count * barScale
            let height = targetPixelHeight ?? max(140, Int(Double(width) * 0.34))
            let drawBearer = (resolved == .itf14 && resolvedOptions.itf14IncludeBearerBars)
            rendered = renderLinearModulesToCGImage(
                modules: modules,
                width: width,
                height: height,
                barScale: barScale,
                drawBearerBars: drawBearer
            )
        } else {
            #if canImport(CoreImage) && !os(watchOS)
            rendered = renderCoreImageBarcode(
                normalizedPayload: diag.normalizedPayload,
                symbology: resolved,
                options: resolvedOptions,
                targetPixelWidth: max(240, targetPixelWidth)
            )
            #else
            rendered = nil
            #endif
        }

        if let rendered {
            let cost = max(1, rendered.bytesPerRow * rendered.height)
            renderCacheStore.cache.setObject(CachedBarcodeCGImage(rendered), forKey: cacheKey, cost: cost)
        }
        return rendered
    }

    private static func render2DMatrixToCGImage(
        matrix: Barcode2DMatrix,
        targetPixelWidth: Int
    ) -> CGImage? {
        let q = max(2, matrix.quietZoneModules)
        let totalCols = matrix.width + q * 2
        let totalRows = matrix.height + q * 2
        guard totalCols > 0, totalRows > 0 else { return nil }

        let scaleX = max(2, Int((Double(targetPixelWidth) / Double(totalCols)).rounded(.up)))
        let scaleY = max(2, Int((Double(scaleX) * matrix.moduleAspectHeight).rounded()))
        let outW = totalCols * scaleX
        let outH = totalRows * scaleY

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
            return nil
        }

        ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: outW, height: outH))
        ctx.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)

        // Note: In CGContext bitmap coordinates, y=0 is bottom, while matrix row 0 is top.
        for row in 0..<matrix.height {
            let cgY = (totalRows - 1 - (row + q)) * scaleY
            var col = 0
            while col < matrix.width {
                if matrix.module(x: col, y: row) {
                    var runEnd = col + 1
                    while runEnd < matrix.width && matrix.module(x: runEnd, y: row) {
                        runEnd += 1
                    }
                    let cgX = (col + q) * scaleX
                    ctx.fill(CGRect(x: cgX, y: cgY, width: (runEnd - col) * scaleX, height: scaleY))
                    col = runEnd
                } else {
                    col += 1
                }
            }
        }
        return ctx.makeImage()
    }

    private static func renderLinearModulesToCGImage(
        modules: [Bool],
        width: Int,
        height: Int,
        barScale: Int,
        drawBearerBars: Bool = false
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

        var firstBarX: Int?
        var lastBarMaxX: Int?
        var idx = 0
        while idx < modules.count {
            if modules[idx] {
                var runEnd = idx + 1
                while runEnd < modules.count && modules[runEnd] {
                    runEnd += 1
                }
                let x = idx * barScale
                let w = (runEnd - idx) * barScale
                if firstBarX == nil { firstBarX = x }
                lastBarMaxX = x + w
                ctx.fill(CGRect(x: x, y: vPad, width: w, height: height))
                idx = runEnd
            } else {
                idx += 1
            }
        }

        if drawBearerBars, let minX = firstBarX, let maxX = lastBarMaxX, maxX > minX {
            let bearerThickness = max(barScale * 2, 4)
            let framePad = min(minX / 2, barScale * 4)
            let bx = max(2, minX - framePad)
            let bw = min(width - 4, (maxX - minX) + framePad * 2)
            let topY = min(totalHeight - bearerThickness, vPad + height)
            let botY = max(0, vPad - bearerThickness)
            ctx.fill(CGRect(x: bx, y: topY, width: bw, height: bearerThickness))
            ctx.fill(CGRect(x: bx, y: botY, width: bw, height: bearerThickness))
        }
        return ctx.makeImage()
    }

    #if canImport(CoreImage) && !os(watchOS)
    private static func renderCoreImageBarcode(
        normalizedPayload: String,
        symbology: BarcodeSymbologyKind,
        options: BarcodeGenerationOptions,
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
            filter.setValue(options.qrCorrectionLevel.rawValue, forKey: "inputCorrectionLevel")
        } else if filterName == "CICode128BarcodeGenerator" {
            filter.setValue(10.0, forKey: "inputQuietSpace")
        } else if filterName == "CIPDF417BarcodeGenerator" {
            let tuned = effectivePDF417Options(for: normalizedPayload, base: options.pdf417)
            if let cols = tuned.dataColumns {
                filter.setValue(cols, forKey: "inputDataColumns")
            }
            if let rows = tuned.rows {
                filter.setValue(rows, forKey: "inputRows")
            }
            if let ecc = tuned.errorCorrectionLevel {
                filter.setValue(ecc, forKey: "inputCorrectionLevel")
            }
            if tuned.isCompact {
                filter.setValue(true, forKey: "inputCompactStyle")
            }
            switch tuned.compactionMode {
            case .auto: break
            case .numeric:
                filter.setValue(1, forKey: "inputCompactionMode")
                filter.setValue(true, forKey: "inputAlwaysSpecifyCompaction")
            case .text:
                filter.setValue(2, forKey: "inputCompactionMode")
                filter.setValue(true, forKey: "inputAlwaysSpecifyCompaction")
            case .byte:
                filter.setValue(3, forKey: "inputCompactionMode")
                filter.setValue(true, forKey: "inputAlwaysSpecifyCompaction")
            }
            filter.setValue(tuned.moduleHeightRatio, forKey: "inputPreferredAspectRatio")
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
        options: BarcodeGenerationOptions? = nil,
        targetPixelWidth: Int = 960
    ) -> Data? {
        guard let cgImage = renderCGImage(
            payload: rawPayload,
            symbology: requestedSymbology,
            qrCorrectionLevel: qrCorrectionLevel,
            options: options,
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
    public static func detectBarcodes(
        in cgImage: CGImage,
        usePreDetectorFallback: Bool = true
    ) -> [DetectedBarcodeResult] {
        BarcodeVisionDetector.detectBarcodes(in: cgImage, usePreDetectorFallback: usePreDetectorFallback)
    }

    #if canImport(ImageIO)
    public static func detectBarcodes(
        in imageData: Data,
        usePreDetectorFallback: Bool = true
    ) -> [DetectedBarcodeResult] {
        BarcodeVisionDetector.detectBarcodes(in: imageData, usePreDetectorFallback: usePreDetectorFallback)
    }
    #endif
    #endif
}

// MARK: - 3. CurioVaultSessionStore Barcode Lookup & Record Matching (UPC-E <-> UPC-A <-> EAN-13 <-> GTIN-14 & GS1 Digital Link)

extension CurioVaultSessionStore {
    public static func normalizedRetailLookupVariants(for rawCode: String) -> Set<String> {
        let trimmed = rawCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var equivalents = Set<String>()

        func insertGTINFamily(_ digits: String) {
            guard digits.allSatisfy(\.isWholeNumber), !digits.isEmpty else { return }
            equivalents.insert(digits)
            if let expanded12 = BarcodeLinearEncoders.expandUPCEToUPCA(digits) {
                equivalents.insert(expanded12)
                equivalents.insert("0" + expanded12)
                equivalents.insert("00" + expanded12)
            }
            if digits.count == 12 {
                equivalents.insert("0" + digits)
                equivalents.insert("00" + digits)
                if let compressed8 = BarcodeLinearEncoders.compressUPCAToUPCE(digits) {
                    equivalents.insert(compressed8)
                }
            } else if digits.count == 13 {
                equivalents.insert("0" + digits)
                if digits.hasPrefix("0") {
                    let upca12 = String(digits.dropFirst())
                    equivalents.insert(upca12)
                    if let compressed8 = BarcodeLinearEncoders.compressUPCAToUPCE(upca12) {
                        equivalents.insert(compressed8)
                    }
                }
            } else if digits.count == 14 {
                if digits.hasPrefix("0") {
                    let ean13 = String(digits.dropFirst())
                    equivalents.insert(ean13)
                    if ean13.hasPrefix("0") {
                        let upca12 = String(ean13.dropFirst())
                        equivalents.insert(upca12)
                        if let compressed8 = BarcodeLinearEncoders.compressUPCAToUPCE(upca12) {
                            equivalents.insert(compressed8)
                        }
                    }
                }
            }
        }

        let strippedDigits = trimmed
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")
        if strippedDigits.allSatisfy(\.isWholeNumber) {
            // Strip optional 2/5-digit ISBN/EAN supplemental add-on if present
            if (strippedDigits.count == 15 || strippedDigits.count == 18),
               BarcodeEngine.verifyGS1Mod10(String(strippedDigits.prefix(13))) {
                insertGTINFamily(String(strippedDigits.prefix(13)))
            }
            insertGTINFamily(strippedDigits)
        } else if let plusIdx = trimmed.firstIndex(of: "+") {
            let mainDigits = String(trimmed[..<plusIdx]).filter(\.isWholeNumber)
            insertGTINFamily(mainDigits)
        }

        if let extractedGTIN = BarcodeExtendedStandardsParser.extractPrimaryGTIN(from: trimmed) {
            insertGTINFamily(extractedGTIN)
        }
        return equivalents
    }

    public func findDocumentsMatchingBarcode(_ scannedCode: String) -> [DocumentRecord] {
        let cleaned = scannedCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return [] }
        let retailEquivalents = Self.normalizedRetailLookupVariants(for: cleaned)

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
                    if !retailEquivalents.isEmpty {
                        let candVariants = Self.normalizedRetailLookupVariants(for: trimmedCandidate)
                        if !retailEquivalents.isDisjoint(with: candVariants) {
                            matchedDoc = true
                            break
                        }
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
