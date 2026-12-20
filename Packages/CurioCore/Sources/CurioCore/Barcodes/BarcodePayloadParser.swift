import Foundation

// MARK: - 1. Structured Barcode Parser Models (100% Offline, Pure Foundation, Swift 6 Sendable)

public enum ParsedBarcodeStandardKind: String, Codable, Sendable, CaseIterable {
    case aamvaDriverLicense
    case isbnBook
    case issnPeriodical
    case gs1DigitalLink
    case gs1ApplicationIdentifiers
    case gs1RetailProduct
    case medicalDeviceUDI
    case paymentQR
    case smartHomeSetup
    case iataBoardingPass
    case contactCard
    case calendarEvent
    case wifiNetwork
    case otpAuthenticator
    case geoLocation
    case webURL
    case curioDeepLink
    case communication
    case structuredText
    case plainText

    public var displayName: String {
        switch self {
        case .aamvaDriverLicense: return "AAMVA Driver's License / ID"
        case .isbnBook: return "ISBN Book"
        case .issnPeriodical: return "ISSN Periodical"
        case .gs1DigitalLink: return "GS1 Digital Link"
        case .gs1ApplicationIdentifiers: return "GS1-128 / Logistics & Medical"
        case .gs1RetailProduct: return "Retail Product (UPC / EAN)"
        case .medicalDeviceUDI: return "FDA UDI / HIBC Medical Device"
        case .paymentQR: return "Payment QR (EMVCo / SEPA)"
        case .smartHomeSetup: return "Smart-Home Setup (Matter / HomeKit)"
        case .iataBoardingPass: return "Airline Boarding Pass (IATA)"
        case .contactCard: return "Contact Card"
        case .calendarEvent: return "Calendar Event"
        case .wifiNetwork: return "Wi-Fi Network"
        case .otpAuthenticator: return "2FA Authenticator"
        case .geoLocation: return "Geographic Coordinates"
        case .webURL: return "Web Link"
        case .curioDeepLink: return "Curio Workspace Link"
        case .communication: return "Contact Action"
        case .structuredText: return "Structured Data"
        case .plainText: return "Barcode"
        }
    }

    public var shortBadgeTitle: String {
        switch self {
        case .aamvaDriverLicense: return "ID / DL"
        case .isbnBook: return "ISBN"
        case .issnPeriodical: return "ISSN"
        case .gs1DigitalLink: return "GS1 Link"
        case .gs1ApplicationIdentifiers: return "GS1-128"
        case .gs1RetailProduct: return "Retail"
        case .medicalDeviceUDI: return "UDI / HIBC"
        case .paymentQR: return "Payment"
        case .smartHomeSetup: return "Smart Home"
        case .iataBoardingPass: return "Flight"
        case .contactCard: return "Contact"
        case .calendarEvent: return "Event"
        case .wifiNetwork: return "Wi-Fi"
        case .otpAuthenticator: return "2FA OTP"
        case .geoLocation: return "Location"
        case .webURL: return "Web Link"
        case .curioDeepLink: return "Curio"
        case .communication: return "Message"
        case .structuredText: return "Data"
        case .plainText: return "Code"
        }
    }

    public var symbolName: String {
        switch self {
        case .aamvaDriverLicense: return "person.text.rectangle"
        case .isbnBook: return "book.closed"
        case .issnPeriodical: return "newspaper"
        case .gs1DigitalLink: return "qrcode.viewfinder"
        case .gs1ApplicationIdentifiers: return "shippingbox"
        case .gs1RetailProduct: return "tag"
        case .medicalDeviceUDI: return "cross.case"
        case .paymentQR: return "creditcard"
        case .smartHomeSetup: return "homekit"
        case .iataBoardingPass: return "airplane"
        case .contactCard: return "person.crop.circle"
        case .calendarEvent: return "calendar"
        case .wifiNetwork: return "wifi"
        case .otpAuthenticator: return "key.fill"
        case .geoLocation: return "mappin.and.ellipse"
        case .webURL: return "safari"
        case .curioDeepLink: return "link.badge.plus"
        case .communication: return "envelope"
        case .structuredText: return "list.bullet.rectangle"
        case .plainText: return "barcode"
        }
    }
}

public enum ParsedBarcodeFieldRole: String, Codable, Sendable {
    case title
    case identifier
    case personName
    case date
    case address
    case url
    case email
    case phone
    case secret
    case price
    case note
    case attribute
}

public struct ParsedBarcodeField: Identifiable, Hashable, Sendable {
    public let id: String
    public let label: String
    public let value: String
    public let codeTag: String?
    public let isSensitive: Bool
    public let role: ParsedBarcodeFieldRole

    public init(
        id: String? = nil,
        label: String,
        value: String,
        codeTag: String? = nil,
        isSensitive: Bool = false,
        role: ParsedBarcodeFieldRole = .attribute
    ) {
        self.id = id ?? "\(label)-\(codeTag ?? "")-\(value)"
        self.label = label
        self.value = value
        self.codeTag = codeTag
        self.isSensitive = isSensitive
        self.role = role
    }
}

public struct ParsedBarcodeSection: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let fields: [ParsedBarcodeField]

    public init(id: String? = nil, title: String, fields: [ParsedBarcodeField]) {
        self.id = id ?? title
        self.title = title
        self.fields = fields
    }
}

public struct ParsedBarcodeDocument: Hashable, Sendable {
    public let kind: ParsedBarcodeStandardKind
    public let title: String
    public let subtitle: String
    public let sections: [ParsedBarcodeSection]
    public let isbn13ForCatalogLookup: String?
    public let retailCodeForCatalogLookup: String?
    public let inferredPersonName: String?
    public let inferredAddress: String?

    public init(
        kind: ParsedBarcodeStandardKind,
        title: String,
        subtitle: String,
        sections: [ParsedBarcodeSection],
        isbn13ForCatalogLookup: String? = nil,
        retailCodeForCatalogLookup: String? = nil,
        inferredPersonName: String? = nil,
        inferredAddress: String? = nil
    ) {
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.sections = sections.filter { !$0.fields.isEmpty }
        self.isbn13ForCatalogLookup = isbn13ForCatalogLookup
        self.retailCodeForCatalogLookup = retailCodeForCatalogLookup
        self.inferredPersonName = inferredPersonName
        self.inferredAddress = inferredAddress
    }

    public var allFields: [ParsedBarcodeField] {
        sections.flatMap(\.fields)
    }

    public var totalFieldCount: Int {
        sections.reduce(0) { $0 + $1.fields.count }
    }

    public var isStructured: Bool {
        kind != .plainText && totalFieldCount > 0
    }

    public func formattedMarkdown(includeHeading: Bool = true, redactSecrets: Bool = false) -> String {
        guard !sections.isEmpty else { return "" }
        if kind == .aamvaDriverLicense {
            return allFields.map { field in
                let shown = (redactSecrets && field.isSensitive) ? "••••••••" : field.value
                return "\(field.label): \(shown)"
            }
            .joined(separator: "\n")
        }
        var lines: [String] = []
        if includeHeading {
            lines.append("### \(kind.displayName)")
        }
        for section in sections {
            if sections.count > 1 {
                lines.append("**\(section.title)**")
            }
            for field in section.fields {
                let shown = (redactSecrets && field.isSensitive) ? "••••••••" : field.value
                lines.append("- **\(field.label):** \(shown)")
            }
        }
        return lines.joined(separator: "\n")
    }

    public func formattedKeyValueText(redactSecrets: Bool = false) -> String {
        if kind == .aamvaDriverLicense {
            return allFields.map { field in
                let shown = (redactSecrets && field.isSensitive) ? "••••••••" : field.value
                return "\(field.label): \(shown)"
            }
            .joined(separator: "\n")
        }
        var lines: [String] = ["\(kind.displayName) — \(title)"]
        for section in sections {
            if sections.count > 1 {
                lines.append("")
                lines.append("[\(section.title)]")
            }
            for field in section.fields {
                let shown = (redactSecrets && field.isSensitive) ? "••••••••" : field.value
                lines.append("\(field.label): \(shown)")
            }
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - 2. Deterministic Offline Barcode Payload Parser

public enum BarcodePayloadParser {
    public static func parse(
        _ rawPayload: String,
        symbology: BarcodeSymbologyKind = .auto
    ) -> ParsedBarcodeDocument {
        let trimmed = rawPayload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ParsedBarcodeDocument(kind: .plainText, title: "Empty Barcode", subtitle: "No data", sections: [])
        }

        // 1. AAMVA North American Driver's License & Government ID (PDF417, v01–v10+)
        if let aamva = BarcodeAAMVACodec.parse(rawPayload) {
            return aamva
        }

        // 2. IATA Resolution 792 Airline Barcoded Boarding Pass (PDF417 / Aztec / QR)
        if let boardingPass = parseIATABoardingPass(trimmed) {
            return boardingPass
        }

        // 3. EMVCo Merchant-Presented QR (CRC-16) & European EPC SEPA Credit Transfer QR
        if let payment = BarcodeExtendedStandardsParser.parsePaymentQR(trimmed) {
            return payment
        }

        // 4. Matter (MT: Base-38) & Apple HomeKit (X-HM:// Base-36) Smart-Home Setup QRs
        if let smartHome = BarcodeExtendedStandardsParser.parseSmartHomeSetup(trimmed) {
            return smartHome
        }

        // 5. FDA UDI / HIBC (ANSI/HIBC 2.6 Mod-43) / ISBT 128 Medical Device Barcodes
        if let medicalUDI = BarcodeExtendedStandardsParser.parseMedicalDeviceUDI(trimmed) {
            return medicalUDI
        }

        // 6. vCard & MECARD Contact Cards
        if let contact = parseContactCard(trimmed) {
            return contact
        }

        // 7. iCalendar Event (VEVENT / VCALENDAR)
        if let event = parseCalendarEvent(trimmed) {
            return event
        }

        // 8. Wi-Fi Network Credentials (WIFI:...)
        if let wifi = parseWiFi(trimmed) {
            return wifi
        }

        // 9. 2FA Authenticator URI (otpauth://...)
        if let otp = parseOTPAuth(trimmed) {
            return otp
        }

        // 10. Geographic Coordinates (geo:lat,lon)
        if let geo = parseGeoURI(trimmed) {
            return geo
        }

        // 11. Curio Workspace Deep Link (curio:// or curio-pair://)
        if let curio = parseCurioDeepLink(trimmed) {
            return curio
        }

        // 12. GS1 Digital Link URI (https://.../01/{gtin}/10/{lot}/21/{serial}?17=YYMMDD...)
        if let digitalLink = BarcodeExtendedStandardsParser.parseGS1DigitalLink(trimmed) {
            return digitalLink
        }

        // 13. Web URL (http:// or https://)
        if let web = parseWebURL(trimmed) {
            return web
        }

        // 14. Email / Phone / SMS Communication URIs
        if let comm = parseCommunicationURI(trimmed) {
            return comm
        }

        // 15. ISBN-13 (with optional 2/5-digit add-on) & ISBN-10 Books / ISMN Music
        if let isbn = parseISBN(trimmed) {
            return isbn
        }

        // 16. ISSN Periodicals (977 EAN-13 or 8-char ISSN)
        if let issn = parseISSN(trimmed) {
            return issn
        }

        // 17. GS1-128 / GS1 Element Strings ((01)...(17)...(10)... or FNC1-delimited)
        if let gs1AI = parseGS1ApplicationIdentifiers(rawPayload) {
            return gs1AI
        }

        // 18. UPC-E / UPC-A / EAN-13 / EAN-8 / GTIN-14 Retail Product Codes
        if let retail = parseGS1Retail(trimmed, symbology: symbology) {
            return retail
        }

        // 19. Multi-line Key: Value or JSON Object Structured Payloads
        if let structured = parseStructuredKeyValueOrJSON(trimmed) {
            return structured
        }

        let cleanSingle = trimmed.replacingOccurrences(of: "\n", with: " ")
        let fallbackTitle = cleanSingle.count <= 34 ? cleanSingle : String(cleanSingle.prefix(32)) + "…"
        return ParsedBarcodeDocument(
            kind: .plainText,
            title: fallbackTitle,
            subtitle: "\(trimmed.count) characters",
            sections: []
        )
    }

    // MARK: - ISBN-13, ISBN-10 & ISMN Book / Publication Parser

    public static func convertISBN13ToISBN10(_ isbn13: String) -> String? {
        let digits = isbn13.filter(\.isWholeNumber)
        guard digits.count == 13, digits.hasPrefix("978"), BarcodeEngine.verifyGS1Mod10(digits) else {
            return nil
        }
        let core9 = Array(digits.dropFirst(3).dropLast()).compactMap(\.wholeNumberValue)
        guard core9.count == 9 else { return nil }
        var weightedSum = 0
        for (idx, digit) in core9.enumerated() {
            weightedSum += digit * (10 - idx)
        }
        let rem = (11 - (weightedSum % 11)) % 11
        let checkChar = (rem == 10) ? "X" : String(rem)
        return core9.map(String.init).joined() + checkChar
    }

    public static func convertISBN10ToISBN13(_ rawISBN10: String) -> String? {
        let cleaned = rawISBN10
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")
            .uppercased()
        guard cleaned.count == 10 else { return nil }
        let chars = Array(cleaned)
        let first9 = chars.prefix(9).compactMap(\.wholeNumberValue)
        guard first9.count == 9 else { return nil }
        let checkVal: Int
        if chars[9] == "X" {
            checkVal = 10
        } else if let d = chars[9].wholeNumberValue {
            checkVal = d
        } else {
            return nil
        }

        var sum = checkVal
        for (idx, d) in first9.enumerated() {
            sum += d * (10 - idx)
        }
        guard sum % 11 == 0 else { return nil }

        let prefix12 = "978" + String(cleaned.prefix(9))
        guard let check13 = BarcodeEngine.computeGS1CheckDigit(forDataDigits: prefix12) else { return nil }
        return prefix12 + String(check13)
    }

    private static func parseISBN(_ trimmed: String) -> ParsedBarcodeDocument? {
        let stripped = trimmed
            .replacingOccurrences(of: "ISBN-13:", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "ISBN-10:", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "ISBN:", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "ISBN", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "+", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")
            .uppercased()

        var isbn13: String?
        var isbn10: String?
        var addonDigits: String?

        if (stripped.count == 13 || stripped.count == 15 || stripped.count == 18),
           stripped.allSatisfy(\.isWholeNumber) {
            let main13 = String(stripped.prefix(13))
            if (main13.hasPrefix("978") || main13.hasPrefix("979")),
               BarcodeEngine.verifyGS1Mod10(main13) {
                isbn13 = main13
                isbn10 = convertISBN13ToISBN10(main13)
                if stripped.count > 13 {
                    addonDigits = String(stripped.dropFirst(13))
                }
            }
        } else if stripped.count == 10, let converted13 = convertISBN10ToISBN13(stripped) {
            isbn10 = stripped
            isbn13 = converted13
        }

        guard let resolved13 = isbn13 else { return nil }
        let isMusicISMN = resolved13.hasPrefix("9790")
        let pubType = isMusicISMN ? "Printed Music (ISMN)" : "Book (ISBN)"
        let regGroup = resolveISBNRegistrationGroup(resolved13)

        var fields: [ParsedBarcodeField] = [
            ParsedBarcodeField(label: "ISBN-13", value: resolved13, role: .identifier)
        ]
        if let isbn10 {
            fields.append(ParsedBarcodeField(label: "ISBN-10", value: isbn10))
        }
        fields.append(ParsedBarcodeField(label: "Publication Type", value: pubType))
        fields.append(ParsedBarcodeField(label: "GS1 Bookland Prefix", value: String(resolved13.prefix(3))))
        if let regGroup {
            fields.append(ParsedBarcodeField(label: "Registration Group", value: regGroup))
        }
        if let checkChar = resolved13.last {
            fields.append(ParsedBarcodeField(label: "Check Digit", value: "\(checkChar) (Verified Mod-10)"))
        }
        if let addonDigits {
            if let decodedPrice = decodeEAN5BookPriceSupplement(addonDigits) {
                fields.append(ParsedBarcodeField(label: "Publisher Price Add-On", value: decodedPrice, codeTag: "EAN-5", role: .price))
            } else {
                fields.append(ParsedBarcodeField(label: "Supplement Code", value: addonDigits))
            }
        }

        var subParts: [String] = []
        if let isbn10 { subParts.append("ISBN-10 \(isbn10)") }
        if let regGroup { subParts.append(regGroup) }

        return ParsedBarcodeDocument(
            kind: .isbnBook,
            title: "Book · \(resolved13)",
            subtitle: subParts.isEmpty ? pubType : subParts.joined(separator: " · "),
            sections: [ParsedBarcodeSection(title: "Book & ISBN Identifiers", fields: fields)],
            isbn13ForCatalogLookup: resolved13
        )
    }

    private static func resolveISBNRegistrationGroup(_ isbn13: String) -> String? {
        let rest = String(isbn13.dropFirst(3))
        if isbn13.hasPrefix("979") {
            if rest.hasPrefix("0") { return "International Music (ISMN)" }
            if rest.hasPrefix("8") { return "United States (979-8)" }
            if rest.hasPrefix("10") { return "France / French (979-10)" }
            if rest.hasPrefix("11") { return "South Korea (979-11)" }
            if rest.hasPrefix("12") { return "Italy (979-12)" }
            return nil
        }
        if rest.hasPrefix("0") || rest.hasPrefix("1") { return "English Language (0 / 1)" }
        if rest.hasPrefix("2") { return "French Language (2)" }
        if rest.hasPrefix("3") { return "German Language (3)" }
        if rest.hasPrefix("4") { return "Japan (4)" }
        if rest.hasPrefix("5") { return "Russian / CIS (5)" }
        if rest.hasPrefix("7") { return "China (7)" }
        if rest.hasPrefix("65") || rest.hasPrefix("85") { return "Brazil" }
        if rest.hasPrefix("81") || rest.hasPrefix("93") { return "India" }
        if rest.hasPrefix("84") { return "Spain" }
        if rest.hasPrefix("88") { return "Italy" }
        if rest.hasPrefix("89") { return "South Korea" }
        if rest.hasPrefix("90") || rest.hasPrefix("94") { return "Netherlands" }
        return nil
    }

    private static func decodeEAN5BookPriceSupplement(_ addon: String) -> String? {
        guard addon.count == 5, addon.allSatisfy(\.isWholeNumber) else { return nil }
        if addon == "90000" { return "No Suggested Retail Price (90000)" }
        if addon == "99991" { return "Complimentary Copy (99991)" }
        let currencyLead = addon.first!
        let centsVal = Int(addon.dropFirst()) ?? 0
        guard centsVal > 0 else { return nil }
        let amount = Double(centsVal) / 100.0
        switch currencyLead {
        case "5": return String(format: "$%.2f USD", amount)
        case "6": return String(format: "$%.2f CAD", amount)
        case "0", "1": return String(format: "£%.2f GBP", amount)
        case "3": return String(format: "$%.2f AUD", amount)
        case "4": return String(format: "$%.2f NZD", amount)
        default: return nil
        }
    }

    // MARK: - ISSN Periodicals (977 Prefix)

    private static func parseISSN(_ trimmed: String) -> ParsedBarcodeDocument? {
        let stripped = trimmed
            .replacingOccurrences(of: "ISSN", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: ":", with: "")
            .replacingOccurrences(of: "+", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")
            .uppercased()

        if stripped.count == 8 {
            let first7 = Array(stripped.prefix(7)).compactMap(\.wholeNumberValue)
            let lastChar = stripped.last!
            let checkVal: Int? = (lastChar == "X") ? 10 : lastChar.wholeNumberValue
            if first7.count == 7, let checkVal {
                var sum = checkVal
                for (idx, d) in first7.enumerated() {
                    sum += d * (8 - idx)
                }
                if sum % 11 == 0 {
                    let formatted = "\(stripped.prefix(4))-\(stripped.suffix(4))"
                    return ParsedBarcodeDocument(
                        kind: .issnPeriodical,
                        title: "Periodical · ISSN \(formatted)",
                        subtitle: "ISSN \(formatted)",
                        sections: [ParsedBarcodeSection(title: "Periodical Identifiers", fields: [
                            ParsedBarcodeField(label: "ISSN", value: formatted, role: .identifier)
                        ])]
                    )
                }
            }
        }

        let digits = stripped
        guard (digits.count == 13 || digits.count == 15),
              digits.allSatisfy(\.isWholeNumber),
              digits.hasPrefix("977") else {
            return nil
        }
        let main13 = String(digits.prefix(13))
        guard BarcodeEngine.verifyGS1Mod10(main13) else { return nil }

        let issn7 = Array(main13.dropFirst(3).prefix(7))
        let nums = issn7.compactMap(\.wholeNumberValue)
        guard nums.count == 7 else { return nil }
        var sum = 0
        for (idx, d) in nums.enumerated() {
            sum += d * (8 - idx)
        }
        let rem = (11 - (sum % 11)) % 11
        let checkChar = (rem == 10) ? "X" : String(rem)
        let issnFormatted = "\(String(issn7.prefix(4)))-\(String(issn7.suffix(3)))\(checkChar)"
        let variant = String(main13.dropFirst(10).prefix(2))

        var fields: [ParsedBarcodeField] = [
            ParsedBarcodeField(label: "ISSN", value: issnFormatted, role: .identifier),
            ParsedBarcodeField(label: "EAN-13 Barcode", value: main13),
            ParsedBarcodeField(label: "Price / Variant Code", value: variant)
        ]
        if digits.count == 15 {
            fields.append(ParsedBarcodeField(label: "Issue Number", value: String(digits.suffix(2))))
        }

        return ParsedBarcodeDocument(
            kind: .issnPeriodical,
            title: "Periodical · ISSN \(issnFormatted)",
            subtitle: "ISSN \(issnFormatted) · EAN \(main13)",
            sections: [ParsedBarcodeSection(title: "Periodical Identifiers", fields: fields)]
        )
    }

    // MARK: - GS1-128 / GS1 Element Strings Parser

    private static func parseGS1ApplicationIdentifiers(_ raw: String) -> ParsedBarcodeDocument? {
        var working = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["]C1", "]d2", "]Q3", "]e0"] where working.hasPrefix(prefix) {
            working = String(working.dropFirst(prefix.count))
        }

        var parsedFields: [ParsedBarcodeField] = []

        if working.range(of: #"^\(\d{2,4}\)"#, options: .regularExpression) != nil {
            let pattern = "\\((\\d{2,4})\\)\\s*([^(\u{001D}]+)"
            guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
            let matches = regex.matches(in: working, range: NSRange(working.startIndex..., in: working))
            for m in matches where m.numberOfRanges == 3 {
                guard let aiR = Range(m.range(at: 1), in: working),
                      let valR = Range(m.range(at: 2), in: working) else { continue }
                let ai = String(working[aiR])
                let val = String(working[valR]).trimmingCharacters(in: .whitespacesAndNewlines)
                if let field = decodeGS1AIField(ai: ai, rawValue: val) {
                    parsedFields.append(field)
                }
            }
        } else if working.contains("\u{1D}") || (working.hasPrefix("01") && working.count >= 20 && working.prefix(16).allSatisfy(\.isWholeNumber)) {
            var cursor = working.startIndex
            while cursor < working.endIndex {
                if working[cursor] == "\u{1D}" {
                    cursor = working.index(after: cursor)
                    continue
                }
                let remaining = String(working[cursor...])
                guard let step = consumeRawGS1Element(from: remaining) else { break }
                if let field = decodeGS1AIField(ai: step.ai, rawValue: step.value) {
                    parsedFields.append(field)
                }
                cursor = working.index(cursor, offsetBy: step.consumedCount, limitedBy: working.endIndex) ?? working.endIndex
            }
        }

        guard parsedFields.count >= 2 || (parsedFields.count == 1 && working.hasPrefix("(")) else {
            return nil
        }

        let gtin = parsedFields.first(where: { $0.codeTag == "AI (01)" })?.value
        let title = gtin.map { "GS1 Item · \($0)" } ?? "GS1 Logistics Barcode"
        let summary = parsedFields.prefix(3).map { "\($0.label): \($0.value)" }.joined(separator: " · ")

        return ParsedBarcodeDocument(
            kind: .gs1ApplicationIdentifiers,
            title: title,
            subtitle: summary,
            sections: [ParsedBarcodeSection(title: "GS1 Application Identifiers", fields: parsedFields)],
            retailCodeForCatalogLookup: gtin
        )
    }

    private static func consumeRawGS1Element(from rem: String) -> (ai: String, value: String, consumedCount: Int)? {
        let fixedLengths: [(ai: String, len: Int)] = [
            ("00", 18), ("01", 14), ("02", 14),
            ("11", 6), ("12", 6), ("13", 6), ("15", 6), ("16", 6), ("17", 6), ("20", 2)
        ]
        for item in fixedLengths where rem.hasPrefix(item.ai) && rem.count >= item.ai.count + item.len {
            let val = String(rem.dropFirst(item.ai.count).prefix(item.len))
            return (item.ai, val, item.ai.count + item.len)
        }
        if rem.count >= 10 {
            let ai4 = String(rem.prefix(4))
            if (ai4.hasPrefix("310") || ai4.hasPrefix("320")), ai4.allSatisfy(\.isWholeNumber) {
                let val = String(rem.dropFirst(4).prefix(6))
                return (ai4, val, 10)
            }
        }
        let variableAIs: [(ai: String, maxLen: Int)] = [
            ("10", 20), ("21", 20), ("30", 8), ("37", 8), ("240", 30), ("400", 30), ("422", 3)
        ]
        for item in variableAIs where rem.hasPrefix(item.ai) {
            let afterAI = rem.dropFirst(item.ai.count)
            if let fncIdx = afterAI.firstIndex(of: "\u{1D}") {
                let val = String(afterAI[..<fncIdx])
                return (item.ai, val, item.ai.count + val.count + 1)
            }
            let val = String(afterAI.prefix(item.maxLen))
            return (item.ai, val, item.ai.count + val.count)
        }
        return nil
    }

    static func decodeSharedGS1AIField(ai: String, rawValue: String) -> ParsedBarcodeField? {
        decodeGS1AIField(ai: ai, rawValue: rawValue)
    }

    private static func decodeGS1AIField(ai: String, rawValue: String) -> ParsedBarcodeField? {
        guard !rawValue.isEmpty else { return nil }
        let tag = "AI (\(ai))"
        switch ai {
        case "00":
            return ParsedBarcodeField(label: "SSCC Logistics ID", value: rawValue, codeTag: tag, role: .identifier)
        case "01":
            return ParsedBarcodeField(label: "GTIN", value: rawValue, codeTag: tag, role: .identifier)
        case "02":
            return ParsedBarcodeField(label: "Contained GTIN", value: rawValue, codeTag: tag)
        case "10":
            return ParsedBarcodeField(label: "Batch / Lot Number", value: rawValue, codeTag: tag)
        case "11":
            return ParsedBarcodeField(label: "Production Date", value: formatGS1DateYYMMDD(rawValue), codeTag: tag, role: .date)
        case "13":
            return ParsedBarcodeField(label: "Packaging Date", value: formatGS1DateYYMMDD(rawValue), codeTag: tag, role: .date)
        case "15":
            return ParsedBarcodeField(label: "Best Before Date", value: formatGS1DateYYMMDD(rawValue), codeTag: tag, role: .date)
        case "16":
            return ParsedBarcodeField(label: "Sell By Date", value: formatGS1DateYYMMDD(rawValue), codeTag: tag, role: .date)
        case "17":
            return ParsedBarcodeField(label: "Expiration Date", value: formatGS1DateYYMMDD(rawValue), codeTag: tag, role: .date)
        case "21":
            return ParsedBarcodeField(label: "Serial Number", value: rawValue, codeTag: tag, role: .identifier)
        case "22":
            return ParsedBarcodeField(label: "Consumer Product Variant (CPV)", value: rawValue, codeTag: tag)
        case "235":
            return ParsedBarcodeField(label: "Third-Party Extension (TPX)", value: rawValue, codeTag: tag)
        case "30", "37":
            return ParsedBarcodeField(label: "Quantity / Count", value: rawValue, codeTag: tag)
        case "240":
            return ParsedBarcodeField(label: "Additional Product ID", value: rawValue, codeTag: tag)
        case "400":
            return ParsedBarcodeField(label: "Purchase Order", value: rawValue, codeTag: tag)
        case "414":
            return ParsedBarcodeField(label: "Physical Location (GLN)", value: rawValue, codeTag: tag, role: .identifier)
        case "422":
            return ParsedBarcodeField(label: "Country of Origin (ISO)", value: rawValue, codeTag: tag)
        case "710", "711", "712", "713", "714", "715":
            return ParsedBarcodeField(label: "National Healthcare / Medical ID", value: rawValue, codeTag: tag, role: .identifier)
        case "8008":
            return ParsedBarcodeField(label: "Production Date & Time", value: rawValue, codeTag: tag, role: .date)
        case "8200":
            return ParsedBarcodeField(label: "Extended Packaging URL", value: rawValue, codeTag: tag, role: .url)
        default:
            if (ai.hasPrefix("310") || ai.hasPrefix("320")),
               let decPlaces = ai.last?.wholeNumberValue,
               let rawNum = Double(rawValue) {
                let unit = ai.hasPrefix("310") ? "kg" : "lb"
                let scaled = rawNum / pow(10.0, Double(decPlaces))
                return ParsedBarcodeField(
                    label: "Net Weight",
                    value: String(format: "%.*f %@", decPlaces, scaled, unit),
                    codeTag: tag
                )
            }
            if (ai.hasPrefix("390") || ai.hasPrefix("392")),
               let decPlaces = ai.last?.wholeNumberValue,
               let rawNum = Double(rawValue) {
                let scaled = rawNum / pow(10.0, Double(decPlaces))
                return ParsedBarcodeField(
                    label: "Price / Payable Amount",
                    value: String(format: "%.*f", decPlaces, scaled),
                    codeTag: tag,
                    role: .price
                )
            }
            if ai.hasPrefix("393"), rawValue.count > 3,
               let decPlaces = ai.last?.wholeNumberValue,
               let rawNum = Double(rawValue.dropFirst(3)) {
                let isoNum = String(rawValue.prefix(3))
                let scaled = rawNum / pow(10.0, Double(decPlaces))
                return ParsedBarcodeField(
                    label: "Price (ISO \(isoNum))",
                    value: String(format: "%.*f", decPlaces, scaled),
                    codeTag: tag,
                    role: .price
                )
            }
            return ParsedBarcodeField(label: "GS1 Element (\(ai))", value: rawValue, codeTag: tag)
        }
    }

    private static func formatGS1DateYYMMDD(_ raw: String) -> String {
        let digits = raw.filter(\.isWholeNumber)
        guard digits.count == 6,
              let yy = Int(digits.prefix(2)),
              let mm = Int(digits.dropFirst(2).prefix(2)),
              let dd = Int(digits.suffix(2)),
              (1...12).contains(mm) else {
            return raw
        }
        let year = (yy >= 70) ? (1900 + yy) : (2000 + yy)
        if dd == 0 {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
            if let firstOfMonth = cal.date(from: DateComponents(year: year, month: mm, day: 1)),
               let range = cal.range(of: .day, in: .month, for: firstOfMonth) {
                return String(format: "%04d-%02d-%02d", year, mm, range.upperBound - 1)
            }
        }
        return String(format: "%04d-%02d-%02d", year, mm, max(1, dd))
    }

    // MARK: - UPC-E / UPC-A / EAN-13 / EAN-8 / GTIN-14 Retail Product Parser

    private static func parseGS1Retail(_ trimmed: String, symbology: BarcodeSymbologyKind) -> ParsedBarcodeDocument? {
        let digits = trimmed.replacingOccurrences(of: "-", with: "").replacingOccurrences(of: " ", with: "")
        guard digits.allSatisfy(\.isWholeNumber), !digits.isEmpty else {
            return nil
        }

        // 1. Explicit UPC-E symbology OR zero-suppressed 6/7/8-digit UPC-E expansion to 12-digit UPC-A
        let isExplicitUPCE = (symbology == .upce)
        let isStandardGS1 = [8, 12, 13, 14].contains(digits.count) && BarcodeEngine.verifyGS1Mod10(digits)
        if isExplicitUPCE || !isStandardGS1 {
            if let expandedUPCA = BarcodeLinearEncoders.expandUPCEToUPCA(digits),
               let canonicalUPCE8 = BarcodeLinearEncoders.normalizeToEightDigitUPCE(digits) {
                let ean13 = "0" + expandedUPCA
                let gtin14 = "00" + expandedUPCA
                let region = resolveGS1PrefixRegion(ean13)
                var fields: [ParsedBarcodeField] = [
                    ParsedBarcodeField(label: "UPC-E (Zero-Suppressed)", value: canonicalUPCE8, role: .identifier),
                    ParsedBarcodeField(label: "Expanded UPC-A (12-Digit)", value: expandedUPCA, role: .identifier),
                    ParsedBarcodeField(label: "EAN-13 (13-Digit)", value: ean13),
                    ParsedBarcodeField(label: "GTIN-14", value: gtin14)
                ]
                if let region {
                    fields.append(ParsedBarcodeField(label: "GS1 Number System / Origin", value: region))
                }
                if let lastDigit = expandedUPCA.last {
                    fields.append(ParsedBarcodeField(label: "Check Digit", value: "\(lastDigit) (Verified Mod-10)"))
                }
                return ParsedBarcodeDocument(
                    kind: .gs1RetailProduct,
                    title: "Product · \(expandedUPCA) (UPC-E \(canonicalUPCE8))",
                    subtitle: region ?? "UPC-E Expanded to UPC-A",
                    sections: [ParsedBarcodeSection(title: "Retail Product Identifiers", fields: fields)],
                    retailCodeForCatalogLookup: expandedUPCA
                )
            }
        }

        guard isStandardGS1 else {
            return nil
        }

        let ean13: String? = {
            if digits.count == 13 { return digits }
            if digits.count == 12 { return "0" + digits }
            if digits.count == 14 && digits.hasPrefix("0") { return String(digits.dropFirst()) }
            return nil
        }()
        let upcA: String? = {
            if digits.count == 12 { return digits }
            if digits.count == 13 && digits.hasPrefix("0") { return String(digits.dropFirst()) }
            if digits.count == 14 && digits.hasPrefix("00") { return String(digits.dropFirst(2)) }
            return nil
        }()
        let compressedUPCE: String? = upcA.flatMap { BarcodeLinearEncoders.compressUPCAToUPCE($0) }
        let gtin14: String = String(repeating: "0", count: max(0, 14 - digits.count)) + digits

        var fields: [ParsedBarcodeField] = []
        if let upcA {
            fields.append(ParsedBarcodeField(label: "UPC-A (12-Digit)", value: upcA, role: .identifier))
        }
        if let compressedUPCE {
            fields.append(ParsedBarcodeField(label: "UPC-E (Zero-Suppressed)", value: compressedUPCE))
        }
        if let ean13 {
            fields.append(ParsedBarcodeField(label: "EAN-13 (13-Digit)", value: ean13, role: upcA == nil ? .identifier : .attribute))
        }
        if digits.count == 8 {
            fields.append(ParsedBarcodeField(label: "EAN-8 (8-Digit)", value: digits, role: .identifier))
        }
        fields.append(ParsedBarcodeField(label: "GTIN-14", value: gtin14))

        if let ean13, let region = resolveGS1PrefixRegion(ean13) {
            fields.append(ParsedBarcodeField(label: "GS1 Number System / Origin", value: region))
        }
        if let lastDigit = digits.last {
            fields.append(ParsedBarcodeField(label: "Check Digit", value: "\(lastDigit) (Verified Mod-10)"))
        }

        let regionLabel = ean13.flatMap(resolveGS1PrefixRegion) ?? "GS1 Verified Retail Code"
        return ParsedBarcodeDocument(
            kind: .gs1RetailProduct,
            title: "Product · \(digits)",
            subtitle: regionLabel,
            sections: [ParsedBarcodeSection(title: "Retail Product Identifiers", fields: fields)],
            retailCodeForCatalogLookup: upcA ?? digits
        )
    }

    private static func resolveGS1PrefixRegion(_ ean13: String) -> String? {
        guard ean13.count == 13, let prefix3 = Int(ean13.prefix(3)) else { return nil }
        switch prefix3 {
        case 0...19, 60...139: return "United States & Canada"
        case 20...29: return "In-Store Variable Weight / Restricted"
        case 30...39: return "United States Drugs / Pharmaceuticals (NDC)"
        case 40...49: return "Internal Store / Loyalty Card"
        case 50...59, 981...984, 990...999: return "Coupon Barcode"
        case 300...379: return "France & Monaco"
        case 400...440: return "Germany"
        case 450...459, 490...499: return "Japan"
        case 460...469: return "Russia"
        case 471: return "Taiwan"
        case 489: return "Hong Kong"
        case 500...509: return "United Kingdom"
        case 520...521: return "Greece"
        case 539: return "Ireland"
        case 540...549: return "Belgium & Luxembourg"
        case 560: return "Portugal"
        case 570...579: return "Denmark"
        case 590: return "Poland"
        case 600...601: return "South Africa"
        case 640...649: return "Finland"
        case 690...699: return "China"
        case 700...709: return "Norway"
        case 729: return "Israel"
        case 730...739: return "Sweden"
        case 750: return "Mexico"
        case 754...755: return "Canada"
        case 760...769: return "Switzerland"
        case 789...790: return "Brazil"
        case 800...839: return "Italy"
        case 840...849: return "Spain"
        case 870...879: return "Netherlands"
        case 880: return "South Korea"
        case 885: return "Thailand"
        case 888: return "Singapore"
        case 890: return "India"
        case 900...919: return "Austria"
        case 930...939: return "Australia"
        case 940...949: return "New Zealand"
        default: return nil
        }
    }

    // MARK: - IATA Resolution 792 Airline Boarding Pass (BCBP)

    private static func parseIATABoardingPass(_ trimmed: String) -> ParsedBarcodeDocument? {
        guard trimmed.count >= 58,
              trimmed.first == "M",
              let legCount = trimmed.dropFirst().first?.wholeNumberValue,
              (1...9).contains(legCount) else {
            return nil
        }
        let chars = Array(trimmed)
        let rawNameField = String(chars[2..<22]).trimmingCharacters(in: .whitespaces)
        guard rawNameField.contains("/") else { return nil }

        let pnr = String(chars[23..<30]).trimmingCharacters(in: .whitespaces)
        let origin = String(chars[30..<33]).trimmingCharacters(in: .whitespaces)
        let destination = String(chars[33..<36]).trimmingCharacters(in: .whitespaces)
        let carrier = String(chars[36..<39]).trimmingCharacters(in: .whitespaces)
        let flightNumRaw = String(chars[39..<44]).trimmingCharacters(in: .whitespaces)
        let julianDayRaw = String(chars[44..<47]).trimmingCharacters(in: .whitespaces)
        let compartmentCode = String(chars[47..<48])
        let seatRaw = String(chars[48..<52]).trimmingCharacters(in: .whitespaces)
        let seqRaw = String(chars[52..<57]).trimmingCharacters(in: .whitespaces)

        guard origin.count == 3,
              destination.count == 3,
              origin.allSatisfy(\.isUppercase),
              destination.allSatisfy(\.isUppercase),
              julianDayRaw.allSatisfy(\.isWholeNumber) else {
            return nil
        }

        let nameParts = rawNameField.split(separator: "/", maxSplits: 1).map(String.init)
        let formattedPassenger = nameParts.count == 2
            ? "\(nameParts[1].capitalized) \(nameParts[0].capitalized)"
            : rawNameField.capitalized
        let trimmedFlightNum = flightNumRaw.trimmingCharacters(in: CharacterSet(charactersIn: "0"))
        let flightCode = "\(carrier) \(trimmedFlightNum.isEmpty ? flightNumRaw : trimmedFlightNum)".trimmingCharacters(in: .whitespaces)
        let cleanSeat = seatRaw.trimmingCharacters(in: CharacterSet(charactersIn: "0"))
        let cleanSeq = seqRaw.trimmingCharacters(in: CharacterSet(charactersIn: "0"))

        let cabinName: String = {
            switch compartmentCode.uppercased() {
            case "F", "A": return "First Class (\(compartmentCode))"
            case "J", "C", "D", "I", "Z": return "Business Class (\(compartmentCode))"
            case "W", "E": return "Premium Economy (\(compartmentCode))"
            case "Y", "B", "H", "K", "L", "M", "N", "Q", "S", "T", "V", "X": return "Economy (\(compartmentCode))"
            default: return compartmentCode
            }
        }()

        var fields: [ParsedBarcodeField] = [
            ParsedBarcodeField(label: "Passenger", value: formattedPassenger, role: .personName),
            ParsedBarcodeField(label: "Flight", value: flightCode, role: .title),
            ParsedBarcodeField(label: "Route", value: "\(origin) → \(destination)")
        ]
        if !pnr.isEmpty {
            fields.append(ParsedBarcodeField(label: "Booking Reference (PNR)", value: pnr, role: .identifier))
        }
        if !cleanSeat.isEmpty {
            fields.append(ParsedBarcodeField(label: "Seat", value: cleanSeat))
        }
        fields.append(ParsedBarcodeField(label: "Cabin", value: cabinName))
        if let dayOfYear = Int(julianDayRaw), (1...366).contains(dayOfYear) {
            fields.append(ParsedBarcodeField(label: "Flight Day (Julian)", value: "Day \(dayOfYear)"))
        }
        if !cleanSeq.isEmpty {
            fields.append(ParsedBarcodeField(label: "Check-In Sequence", value: "#\(cleanSeq)"))
        }

        return ParsedBarcodeDocument(
            kind: .iataBoardingPass,
            title: "\(flightCode) · \(origin) → \(destination)",
            subtitle: [formattedPassenger, cleanSeat.isEmpty ? nil : "Seat \(cleanSeat)", pnr.isEmpty ? nil : "PNR \(pnr)"].compactMap { $0 }.joined(separator: " · "),
            sections: [ParsedBarcodeSection(title: "Flight & Boarding Details", fields: fields)]
        )
    }

    // MARK: - vCard & MECARD Contact Card Parser

    private static func parseContactCard(_ trimmed: String) -> ParsedBarcodeDocument? {
        let upper = trimmed.uppercased()
        if upper.hasPrefix("BEGIN:VCARD") {
            var fields: [ParsedBarcodeField] = []
            var fullName = ""
            var org = ""

            let unfolded = trimmed
                .replacingOccurrences(of: "\r\n ", with: "")
                .replacingOccurrences(of: "\n ", with: "")
                .replacingOccurrences(of: "\r\n", with: "\n")

            for rawLine in unfolded.components(separatedBy: "\n") {
                let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let colon = line.firstIndex(of: ":") else { continue }
                let keyPart = String(line[..<colon]).uppercased()
                let baseKey = keyPart.split(separator: ";").first.map(String.init) ?? keyPart
                let val = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !val.isEmpty else { continue }

                switch baseKey {
                case "FN":
                    fullName = val
                    fields.append(ParsedBarcodeField(label: "Full Name", value: val, role: .personName))
                case "N":
                    if fullName.isEmpty {
                        let parts = val.split(separator: ";", omittingEmptySubsequences: false).map(String.init)
                        let last = parts.indices.contains(0) ? parts[0] : ""
                        let first = parts.indices.contains(1) ? parts[1] : ""
                        let combined = [first, last].filter { !$0.isEmpty }.joined(separator: " ")
                        if !combined.isEmpty {
                            fullName = combined
                            fields.append(ParsedBarcodeField(label: "Full Name", value: combined, role: .personName))
                        }
                    }
                case "ORG":
                    let cleanOrg = val.replacingOccurrences(of: ";", with: " · ").trimmingCharacters(in: .whitespaces)
                    org = cleanOrg
                    fields.append(ParsedBarcodeField(label: "Organization", value: cleanOrg))
                case "TITLE":
                    fields.append(ParsedBarcodeField(label: "Title", value: val))
                case "TEL":
                    fields.append(ParsedBarcodeField(label: "Phone", value: val, role: .phone))
                case "EMAIL":
                    fields.append(ParsedBarcodeField(label: "Email", value: val, role: .email))
                case "URL":
                    fields.append(ParsedBarcodeField(label: "Website", value: val, role: .url))
                case "ADR":
                    let cleanAdr = val.split(separator: ";").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: ", ")
                    if !cleanAdr.isEmpty {
                        fields.append(ParsedBarcodeField(label: "Address", value: cleanAdr, role: .address))
                    }
                case "NOTE":
                    fields.append(ParsedBarcodeField(label: "Note", value: val, role: .note))
                default:
                    break
                }
            }

            guard !fields.isEmpty else { return nil }
            let resolvedTitle = !fullName.isEmpty ? fullName : (!org.isEmpty ? org : "Contact Card")
            return ParsedBarcodeDocument(
                kind: .contactCard,
                title: resolvedTitle,
                subtitle: !org.isEmpty && org != resolvedTitle ? org : "\(fields.count) contact fields",
                sections: [ParsedBarcodeSection(title: "Contact Information", fields: fields)]
            )
        }

        if upper.hasPrefix("MECARD:") {
            let body = String(trimmed.dropFirst(7))
            var fields: [ParsedBarcodeField] = []
            var fullName = ""
            for segment in splitSemicolonEscaped(body) {
                guard let colon = segment.firstIndex(of: ":") else { continue }
                let key = String(segment[..<colon]).uppercased()
                let val = unescapeBarcodeToken(String(segment[segment.index(after: colon)...]))
                guard !val.isEmpty else { continue }
                switch key {
                case "N":
                    let parts = val.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
                    fullName = parts.count == 2 ? "\(parts[1]) \(parts[0])" : val
                    fields.append(ParsedBarcodeField(label: "Full Name", value: fullName, role: .personName))
                case "ORG":
                    fields.append(ParsedBarcodeField(label: "Organization", value: val))
                case "TEL":
                    fields.append(ParsedBarcodeField(label: "Phone", value: val, role: .phone))
                case "EMAIL":
                    fields.append(ParsedBarcodeField(label: "Email", value: val, role: .email))
                case "URL":
                    fields.append(ParsedBarcodeField(label: "Website", value: val, role: .url))
                case "ADR":
                    fields.append(ParsedBarcodeField(label: "Address", value: val, role: .address))
                case "NOTE":
                    fields.append(ParsedBarcodeField(label: "Note", value: val, role: .note))
                default:
                    break
                }
            }
            guard !fields.isEmpty else { return nil }
            return ParsedBarcodeDocument(
                kind: .contactCard,
                title: fullName.isEmpty ? "Contact Card" : fullName,
                subtitle: "\(fields.count) contact fields",
                sections: [ParsedBarcodeSection(title: "Contact Information", fields: fields)]
            )
        }

        return nil
    }

    // MARK: - iCalendar Event Parser

    private static func parseCalendarEvent(_ trimmed: String) -> ParsedBarcodeDocument? {
        let upper = trimmed.uppercased()
        guard upper.contains("BEGIN:VEVENT") else { return nil }
        var fields: [ParsedBarcodeField] = []
        var summary = ""
        var location = ""

        for rawLine in trimmed.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let colon = line.firstIndex(of: ":") else { continue }
            let baseKey = (String(line[..<colon]).split(separator: ";").first.map(String.init) ?? "").uppercased()
            let val = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !val.isEmpty else { continue }

            switch baseKey {
            case "SUMMARY":
                summary = val
                fields.append(ParsedBarcodeField(label: "Event", value: val, role: .title))
            case "DTSTART":
                fields.append(ParsedBarcodeField(label: "Starts", value: formatICalTimestamp(val), role: .date))
            case "DTEND":
                fields.append(ParsedBarcodeField(label: "Ends", value: formatICalTimestamp(val), role: .date))
            case "LOCATION":
                location = val
                fields.append(ParsedBarcodeField(label: "Location", value: val, role: .address))
            case "DESCRIPTION":
                fields.append(ParsedBarcodeField(label: "Description", value: val.replacingOccurrences(of: "\\n", with: " "), role: .note))
            default:
                break
            }
        }
        guard !fields.isEmpty else { return nil }
        return ParsedBarcodeDocument(
            kind: .calendarEvent,
            title: summary.isEmpty ? "Calendar Event" : summary,
            subtitle: location.isEmpty ? "iCalendar Event" : location,
            sections: [ParsedBarcodeSection(title: "Event Details", fields: fields)]
        )
    }

    private static func formatICalTimestamp(_ raw: String) -> String {
        let digits = raw.filter(\.isWholeNumber)
        if digits.count >= 8 {
            let y = digits.prefix(4)
            let m = digits.dropFirst(4).prefix(2)
            let d = digits.dropFirst(6).prefix(2)
            if digits.count >= 12 {
                let hh = digits.dropFirst(8).prefix(2)
                let mm = digits.dropFirst(10).prefix(2)
                return "\(y)-\(m)-\(d) \(hh):\(mm)"
            }
            return "\(y)-\(m)-\(d)"
        }
        return raw
    }

    // MARK: - Wi-Fi, 2FA OTP, Geo, URLs & Communication URIs

    private static func parseWiFi(_ trimmed: String) -> ParsedBarcodeDocument? {
        guard trimmed.lowercased().hasPrefix("wifi:") else { return nil }
        let body = String(trimmed.dropFirst(5))
        var ssid = ""
        var password = ""
        var security = "WPA/WPA2"
        var hidden = false

        for seg in splitSemicolonEscaped(body) {
            guard let colon = seg.firstIndex(of: ":") else { continue }
            let key = String(seg[..<colon]).uppercased()
            let val = unescapeBarcodeToken(String(seg[seg.index(after: colon)...]))
            switch key {
            case "S": ssid = val
            case "P": password = val
            case "T": security = val.isEmpty || val.lowercased() == "nopass" ? "Open (No Password)" : val.uppercased()
            case "H": hidden = (val.lowercased() == "true" || val == "1")
            default: break
            }
        }

        var fields: [ParsedBarcodeField] = []
        if !ssid.isEmpty {
            fields.append(ParsedBarcodeField(label: "Network Name (SSID)", value: ssid, role: .title))
        }
        fields.append(ParsedBarcodeField(label: "Security", value: security))
        if !password.isEmpty {
            fields.append(ParsedBarcodeField(label: "Password", value: password, isSensitive: true, role: .secret))
        }
        if hidden {
            fields.append(ParsedBarcodeField(label: "Hidden Network", value: "Yes"))
        }

        return ParsedBarcodeDocument(
            kind: .wifiNetwork,
            title: ssid.isEmpty ? "Wi-Fi Network" : ssid,
            subtitle: "\(security) Wi-Fi Network",
            sections: [ParsedBarcodeSection(title: "Wi-Fi Credentials", fields: fields)]
        )
    }

    private static func parseOTPAuth(_ trimmed: String) -> ParsedBarcodeDocument? {
        guard trimmed.lowercased().hasPrefix("otpauth://"),
              let comps = URLComponents(string: trimmed) else {
            return nil
        }
        let otpKind = (comps.host ?? "totp").uppercased()
        let rawLabel = comps.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).removingPercentEncoding ?? ""
        let queryMap = Dictionary(uniqueKeysWithValues: (comps.queryItems ?? []).compactMap { item in
            item.value.map { (item.name.lowercased(), $0) }
        })
        let issuer = queryMap["issuer"] ?? (rawLabel.contains(":") ? String(rawLabel.split(separator: ":").first ?? "") : "")
        let account = rawLabel.contains(":") ? String(rawLabel.split(separator: ":").dropFirst().joined(separator: ":")).trimmingCharacters(in: .whitespaces) : rawLabel

        var fields: [ParsedBarcodeField] = [
            ParsedBarcodeField(label: "Type", value: otpKind)
        ]
        if !issuer.isEmpty {
            fields.append(ParsedBarcodeField(label: "Service / Issuer", value: issuer, role: .title))
        }
        if !account.isEmpty {
            fields.append(ParsedBarcodeField(label: "Account", value: account))
        }
        if let secret = queryMap["secret"], !secret.isEmpty {
            fields.append(ParsedBarcodeField(label: "Secret Key", value: secret, isSensitive: true, role: .secret))
        }
        if let digits = queryMap["digits"] {
            fields.append(ParsedBarcodeField(label: "Code Length", value: "\(digits) digits"))
        }
        if let period = queryMap["period"] {
            fields.append(ParsedBarcodeField(label: "Refresh Interval", value: "\(period)s"))
        }

        let title = !issuer.isEmpty ? issuer : (!account.isEmpty ? account : "2FA Authenticator")
        return ParsedBarcodeDocument(
            kind: .otpAuthenticator,
            title: title,
            subtitle: !account.isEmpty && account != title ? "\(otpKind) · \(account)" : "\(otpKind) Verification Key",
            sections: [ParsedBarcodeSection(title: "Authenticator Details", fields: fields)]
        )
    }

    private static func parseGeoURI(_ trimmed: String) -> ParsedBarcodeDocument? {
        guard trimmed.lowercased().hasPrefix("geo:") else { return nil }
        let body = String(trimmed.dropFirst(4))
        let coordPart = body.split(separator: "?").first.map(String.init) ?? body
        let parts = coordPart.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
        guard parts.count >= 2, Double(parts[0]) != nil, Double(parts[1]) != nil else { return nil }
        let latLon = "\(parts[0]), \(parts[1])"
        var fields: [ParsedBarcodeField] = [
            ParsedBarcodeField(label: "Coordinates", value: latLon, role: .address),
            ParsedBarcodeField(label: "Latitude", value: parts[0]),
            ParsedBarcodeField(label: "Longitude", value: parts[1])
        ]
        if parts.count >= 3, !parts[2].isEmpty {
            fields.append(ParsedBarcodeField(label: "Altitude", value: "\(parts[2]) m"))
        }
        return ParsedBarcodeDocument(
            kind: .geoLocation,
            title: latLon,
            subtitle: "Geographic Coordinates",
            sections: [ParsedBarcodeSection(title: "Location Coordinates", fields: fields)]
        )
    }

    private static func parseCurioDeepLink(_ trimmed: String) -> ParsedBarcodeDocument? {
        let lower = trimmed.lowercased()
        guard lower.hasPrefix("curio://") || lower.hasPrefix("curio-pair://"),
              let comps = URLComponents(string: trimmed) else {
            return nil
        }
        var fields: [ParsedBarcodeField] = [
            ParsedBarcodeField(label: "Action", value: comps.host ?? "open")
        ]
        for item in comps.queryItems ?? [] {
            if let val = item.value, !val.isEmpty {
                fields.append(ParsedBarcodeField(label: item.name.capitalized, value: val, role: .identifier))
            }
        }
        return ParsedBarcodeDocument(
            kind: .curioDeepLink,
            title: "Curio Document Link",
            subtitle: comps.host ?? "Workspace Link",
            sections: [ParsedBarcodeSection(title: "Workspace Link", fields: fields)]
        )
    }

    private static func parseWebURL(_ trimmed: String) -> ParsedBarcodeDocument? {
        let lower = trimmed.lowercased()
        guard (lower.hasPrefix("http://") || lower.hasPrefix("https://")),
              !trimmed.contains("\n"),
              let comps = URLComponents(string: trimmed),
              let host = comps.host, !host.isEmpty else {
            return nil
        }
        let cleanHost = host.replacingOccurrences(of: "www.", with: "")
        var mainFields: [ParsedBarcodeField] = [
            ParsedBarcodeField(label: "URL", value: trimmed, role: .url),
            ParsedBarcodeField(label: "Domain", value: cleanHost, role: .title),
            ParsedBarcodeField(label: "Protocol", value: (comps.scheme ?? "https").uppercased())
        ]
        if !comps.path.isEmpty && comps.path != "/" {
            mainFields.append(ParsedBarcodeField(label: "Path", value: comps.path))
        }

        var sections = [ParsedBarcodeSection(title: "Web Address", fields: mainFields)]
        if let items = comps.queryItems, !items.isEmpty {
            let paramFields = items.compactMap { item -> ParsedBarcodeField? in
                guard let val = item.value, !val.isEmpty else { return nil }
                return ParsedBarcodeField(label: item.name, value: val)
            }
            if !paramFields.isEmpty {
                sections.append(ParsedBarcodeSection(title: "URL Parameters", fields: paramFields))
            }
        }

        return ParsedBarcodeDocument(
            kind: .webURL,
            title: cleanHost,
            subtitle: comps.path.isEmpty || comps.path == "/" ? trimmed : "\(cleanHost)\(comps.path)",
            sections: sections
        )
    }

    private static func parseCommunicationURI(_ trimmed: String) -> ParsedBarcodeDocument? {
        let lower = trimmed.lowercased()
        if lower.hasPrefix("mailto:") {
            let comps = URLComponents(string: trimmed)
            let address = comps?.path ?? String(trimmed.dropFirst(7))
            var fields: [ParsedBarcodeField] = [
                ParsedBarcodeField(label: "Email Address", value: address, role: .email)
            ]
            for item in comps?.queryItems ?? [] {
                if let val = item.value, !val.isEmpty {
                    fields.append(ParsedBarcodeField(label: item.name.capitalized, value: val))
                }
            }
            return ParsedBarcodeDocument(
                kind: .communication,
                title: address,
                subtitle: "Email Address",
                sections: [ParsedBarcodeSection(title: "Email Details", fields: fields)]
            )
        }
        if lower.hasPrefix("tel:") {
            let number = String(trimmed.dropFirst(4)).trimmingCharacters(in: .whitespaces)
            return ParsedBarcodeDocument(
                kind: .communication,
                title: number,
                subtitle: "Phone Number",
                sections: [ParsedBarcodeSection(title: "Phone Details", fields: [
                    ParsedBarcodeField(label: "Phone Number", value: number, role: .phone)
                ])]
            )
        }
        if lower.hasPrefix("smsto:") || lower.hasPrefix("sms:") {
            let dropCount = lower.hasPrefix("smsto:") ? 6 : 4
            let rest = String(trimmed.dropFirst(dropCount))
            let parts = rest.split(separator: ":", maxSplits: 1).map(String.init)
            let recipient = parts.first ?? rest
            var fields: [ParsedBarcodeField] = [
                ParsedBarcodeField(label: "Recipient", value: recipient, role: .phone)
            ]
            if parts.count == 2 && !parts[1].isEmpty {
                fields.append(ParsedBarcodeField(label: "Message", value: parts[1], role: .note))
            }
            return ParsedBarcodeDocument(
                kind: .communication,
                title: recipient,
                subtitle: "SMS Text Message",
                sections: [ParsedBarcodeSection(title: "Message Details", fields: fields)]
            )
        }
        return nil
    }

    // MARK: - Structured Key-Value / JSON Object Fallback Parser

    private static func parseStructuredKeyValueOrJSON(_ trimmed: String) -> ParsedBarcodeDocument? {
        if trimmed.first == "{", trimmed.last == "}",
           let data = trimmed.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           !obj.isEmpty {
            let fields: [ParsedBarcodeField] = obj.keys.sorted().compactMap { key in
                guard let val = obj[key] else { return nil }
                let str: String
                if let s = val as? String {
                    str = s
                } else if let n = val as? NSNumber {
                    str = n.stringValue
                } else {
                    str = String(describing: val)
                }
                let trimmedVal = str.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmedVal.isEmpty else { return nil }
                return ParsedBarcodeField(label: key, value: trimmedVal)
            }
            guard !fields.isEmpty else { return nil }
            let titleField = fields.first(where: { ["name", "title", "id", "sku", "asset"].contains($0.label.lowercased()) })
            return ParsedBarcodeDocument(
                kind: .structuredText,
                title: titleField?.value ?? "JSON Barcode Data",
                subtitle: "\(fields.count) JSON fields",
                sections: [ParsedBarcodeSection(title: "Parsed JSON Fields", fields: fields)]
            )
        }

        let lines = trimmed.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard lines.count >= 2 else { return nil }

        var kvFields: [ParsedBarcodeField] = []
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
            let val = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            if !key.isEmpty && key.count <= 28 && !val.isEmpty && !key.lowercased().hasPrefix("http") {
                kvFields.append(ParsedBarcodeField(label: key, value: val))
            }
        }
        guard kvFields.count >= 2 && kvFields.count * 2 >= lines.count else { return nil }
        return ParsedBarcodeDocument(
            kind: .structuredText,
            title: kvFields.first?.value ?? "Structured Barcode",
            subtitle: "\(kvFields.count) parsed fields",
            sections: [ParsedBarcodeSection(title: "Parsed Fields", fields: kvFields)]
        )
    }

    private static func splitSemicolonEscaped(_ input: String) -> [String] {
        var results: [String] = []
        var current = ""
        var escaped = false
        for ch in input {
            if escaped {
                current.append("\\")
                current.append(ch)
                escaped = false
            } else if ch == "\\" {
                escaped = true
            } else if ch == ";" {
                if !current.isEmpty { results.append(current) }
                current = ""
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty { results.append(current) }
        return results
    }

    private static func unescapeBarcodeToken(_ input: String) -> String {
        var out = ""
        var escaped = false
        for ch in input {
            if escaped {
                out.append(ch)
                escaped = false
            } else if ch == "\\" {
                escaped = true
            } else {
                out.append(ch)
            }
        }
        return out
    }
}

// MARK: - 3. CurioVaultSessionStore Structured Barcode Document Creation

extension CurioVaultSessionStore {
    @discardableResult
    public func createDocumentFromParsedBarcode(
        in collectionID: UUID,
        payload: String,
        symbology: BarcodeSymbologyKind = .auto,
        catalogItem: CatalogSearchItem? = nil,
        scheduleSync: Bool = true
    ) throws -> DocumentRecord {
        let parsed = BarcodePayloadParser.parse(payload, symbology: symbology)
        let colFields = fieldsByCollection[collectionID] ?? []
        var initialValues: [UUID: FieldValue] = [:]

        let bestTitle: String = {
            if let catTitle = catalogItem?.title.trimmingCharacters(in: .whitespacesAndNewlines), !catTitle.isEmpty {
                return catTitle
            }
            if let inferredPerson = parsed.inferredPersonName?.trimmingCharacters(in: .whitespacesAndNewlines), !inferredPerson.isEmpty {
                return inferredPerson
            }
            if let person = parsed.allFields.first(where: { $0.role == .personName })?.value, !person.isEmpty {
                return person
            }
            if let explicitTitle = parsed.allFields.first(where: { $0.role == .title })?.value, !explicitTitle.isEmpty {
                return explicitTitle
            }
            return parsed.title
        }()

        if let titleField = colFields.first(where: \.isPrimaryTitle) {
            initialValues[titleField.id] = .text(bestTitle)
        }

        let addressVal = parsed.inferredAddress ?? parsed.allFields.first(where: { $0.role == .address })?.value
        let urlVal = parsed.allFields.first(where: { $0.role == .url })?.value ?? catalogItem?.externalURL
        let emailVal = parsed.allFields.first(where: { $0.role == .email })?.value
        let phoneVal = parsed.allFields.first(where: { $0.role == .phone })?.value
        let dateVal = parsed.allFields.first(where: { $0.role == .date })?.value
        let idVal = parsed.allFields.first(where: { $0.role == .identifier })?.value
        let priceVal = parsed.allFields.first(where: { $0.role == .price })?.value
        let secretVal = parsed.allFields.first(where: { $0.role == .secret })?.value

        for field in colFields where !field.isPrimaryTitle {
            let lowerName = field.name.lowercased()
            switch field.kind {
            case .address:
                if let addressVal, !addressVal.isEmpty, initialValues[field.id] == nil {
                    initialValues[field.id] = .address(AddressFieldValue.parse(from: addressVal))
                }
            case .url:
                if let urlVal, !urlVal.isEmpty, initialValues[field.id] == nil {
                    initialValues[field.id] = .text(urlVal)
                }
            case .email:
                if let emailVal, !emailVal.isEmpty, initialValues[field.id] == nil {
                    initialValues[field.id] = .text(emailVal)
                }
            case .phone:
                if let phoneVal, !phoneVal.isEmpty, initialValues[field.id] == nil {
                    initialValues[field.id] = .text(phoneVal)
                }
            case .date:
                if let dateVal, initialValues[field.id] == nil {
                    let parsedDate = FieldValue.parseCSVCell(dateVal, as: .date)
                    if !parsedDate.isEmpty {
                        initialValues[field.id] = parsedDate
                    }
                }
            case .currency:
                if let priceVal, initialValues[field.id] == nil {
                    let parsedPrice = FieldValue.parseCSVCell(priceVal, as: .currency)
                    if !parsedPrice.isEmpty {
                        initialValues[field.id] = parsedPrice
                    }
                }
            case .decimal:
                if let priceVal, initialValues[field.id] == nil,
                   (lowerName.contains("price") || lowerName.contains("amount") || lowerName.contains("cost")) {
                    let parsedPrice = FieldValue.parseCSVCell(priceVal, as: .decimal)
                    if !parsedPrice.isEmpty {
                        initialValues[field.id] = parsedPrice
                    }
                }
            case .secret:
                if let secretVal, !secretVal.isEmpty, initialValues[field.id] == nil {
                    initialValues[field.id] = .text(secretVal)
                }
            case .integer:
                if let year = catalogItem?.year, (lowerName.contains("year") || lowerName.contains("published")) {
                    initialValues[field.id] = .integer(Int64(year))
                }
            case .text:
                if let creator = catalogItem?.creator, !creator.isEmpty,
                   (lowerName.contains("author") || lowerName.contains("creator") || lowerName.contains("artist") || lowerName.contains("brand")) {
                    initialValues[field.id] = .text(creator)
                } else if let idVal, !idVal.isEmpty,
                          (lowerName.contains("isbn") || lowerName.contains("license") || lowerName.contains("id") || lowerName.contains("pnr") || lowerName.contains("gtin") || lowerName.contains("upc")) {
                    initialValues[field.id] = .text(idVal)
                }
            default:
                break
            }
        }

        guard let created = try createDocument(
            in: collectionID,
            initialValues: initialValues,
            scheduleSync: scheduleSync
        ) else {
            throw NSError(domain: "CurioBarcodes", code: 500, userInfo: [NSLocalizedDescriptionKey: "Could not create document in collection."])
        }

        var noteChunks: [String] = []
        if let cat = catalogItem {
            var catLines = ["### Catalog Match: \(cat.title)"]
            if !cat.creator.isEmpty { catLines.append("- **Creator / Author:** \(cat.creator)") }
            if let yr = cat.year { catLines.append("- **Year:** \(yr)") }
            if !cat.genre.isEmpty { catLines.append("- **Category:** \(cat.genre)") }
            if !cat.summary.isEmpty { catLines.append("\n\(cat.summary)") }
            noteChunks.append(catLines.joined(separator: "\n"))
        }
        if parsed.isStructured {
            noteChunks.append(parsed.formattedMarkdown(includeHeading: true, redactSecrets: false))
        }

        return try applyBarcodeToDocument(
            documentID: created.id,
            payload: payload,
            symbology: symbology,
            additionalNoteText: noteChunks.joined(separator: "\n\n"),
            scheduleSync: scheduleSync
        )
    }
}
