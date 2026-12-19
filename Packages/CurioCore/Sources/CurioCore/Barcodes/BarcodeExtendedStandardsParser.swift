import Foundation

// MARK: - Extended Offline Standards Parser (GS1 Digital Link, FDA UDI / HIBC / ISBT 128, EMVCo & EPC Payment QRs, Matter & HomeKit Setup QRs)

public enum BarcodeExtendedStandardsParser {

    // MARK: - 1. Quick Semantic Predicates & Primary GTIN Extractor

    public static func looksLikeGS1DigitalLink(_ trimmedURL: String) -> Bool {
        let lower = trimmedURL.lowercased()
        guard lower.hasPrefix("http://") || lower.hasPrefix("https://"),
              let comps = URLComponents(string: trimmedURL) else {
            return false
        }
        let segments = comps.path.split(separator: "/").map(String.init)
        guard segments.count >= 2 else { return false }
        for i in 0..<(segments.count - 1) {
            let key = segments[i].lowercased()
            let val = segments[i + 1]
            if (key == "01" || key == "gtin"), (8...14).contains(val.count), val.allSatisfy(\.isWholeNumber) {
                return true
            }
            if key == "00", val.count == 18, val.allSatisfy(\.isWholeNumber) {
                return true
            }
            if (key == "8006" || key == "414" || key == "8010"), val.count >= 8 {
                return true
            }
        }
        return false
    }

    public static func looksLikeHIBCOrISBT(_ trimmed: String) -> Bool {
        // HIBC starts with "+" followed by an uppercase letter (4-char Labeler ID Code) and length >= 7
        if trimmed.count >= 7, trimmed.first == "+" {
            let chars = Array(trimmed)
            if chars.count >= 6, chars[1].isASCII && chars[1].isUppercase && !trimmed.contains(" ") {
                return true
            }
        }
        // ISBT 128 Donation Identification Number ("=" + Letter/Digit + 12 chars) or Product Code ("=<...")
        if trimmed.count >= 9, trimmed.hasPrefix("=") {
            let second = trimmed.dropFirst().first ?? " "
            if second.isUppercase || second.isWholeNumber || second == "<" || second == "&" {
                return true
            }
        }
        return false
    }

    public static func looksLikePaymentQR(_ trimmed: String) -> Bool {
        if (trimmed.hasPrefix("000201") || trimmed.hasPrefix("000202")) && trimmed.contains("6304") && trimmed.count >= 24 {
            return true
        }
        let lines = trimmed.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        if lines.count >= 6, lines[0].trimmingCharacters(in: .whitespaces) == "BCD",
           lines.contains(where: { $0.trimmingCharacters(in: .whitespaces) == "SCT" }) {
            return true
        }
        return false
    }

    public static func extractPrimaryGTIN(from raw: String) -> String? {
        if looksLikeGS1DigitalLink(raw), let comps = URLComponents(string: raw) {
            let segments = comps.path.split(separator: "/").map(String.init)
            for i in 0..<(segments.count - 1) {
                let k = segments[i].lowercased()
                let v = segments[i + 1]
                if (k == "01" || k == "gtin"), (8...14).contains(v.count), v.allSatisfy(\.isWholeNumber) {
                    return v
                }
            }
        }
        if raw.hasPrefix("(01)"), raw.count >= 18 {
            let cand = String(raw.dropFirst(4).prefix(14))
            if cand.allSatisfy(\.isWholeNumber) { return cand }
        }
        if raw.hasPrefix("01"), raw.count >= 16 {
            let cand = String(raw.dropFirst(2).prefix(14))
            if cand.allSatisfy(\.isWholeNumber), BarcodeEngine.verifyGS1Mod10(cand) { return cand }
        }
        return nil
    }

    // MARK: - 2. GS1 Digital Link URI Parser (`https://.../01/{gtin}/10/{lot}/21/{serial}?17=YYMMDD...`)

    public static func parseGS1DigitalLink(_ trimmedURL: String) -> ParsedBarcodeDocument? {
        guard looksLikeGS1DigitalLink(trimmedURL),
              let comps = URLComponents(string: trimmedURL),
              let host = comps.host, !host.isEmpty else {
            return nil
        }

        let segments = comps.path
            .split(separator: "/")
            .map { $0.removingPercentEncoding ?? String($0) }

        let primaryKeys: Set<String> = ["01", "gtin", "00", "sscc", "8006", "itip", "8010", "cpid", "414", "gln", "253", "gdti"]
        guard let startIdx = segments.firstIndex(where: { primaryKeys.contains($0.lowercased()) }),
              startIdx + 1 < segments.count else {
            return nil
        }

        let aliasToAI: [String: String] = [
            "gtin": "01", "sscc": "00", "itip": "8006", "cpid": "8010", "gln": "414", "gdti": "253",
            "cpv": "22", "lot": "10", "ser": "21", "serial": "21", "tpx": "235", "exp": "17"
        ]

        var aiPairs: [(ai: String, value: String)] = []
        var cursor = startIdx
        while cursor + 1 < segments.count {
            let rawKey = segments[cursor].lowercased()
            let ai = aliasToAI[rawKey] ?? rawKey
            let val = segments[cursor + 1]
            if ai.allSatisfy(\.isWholeNumber) && (2...4).contains(ai.count) && !val.isEmpty {
                aiPairs.append((ai, val))
                cursor += 2
            } else {
                cursor += 1
            }
        }

        for item in comps.queryItems ?? [] {
            guard let val = item.value, !val.isEmpty else { continue }
            let rawKey = item.name.lowercased()
            let ai = aliasToAI[rawKey] ?? rawKey
            if ai.allSatisfy(\.isWholeNumber), (2...4).contains(ai.count),
               !aiPairs.contains(where: { $0.ai == ai }) {
                aiPairs.append((ai, val))
            }
        }

        guard !aiPairs.isEmpty else { return nil }

        var gs1Fields: [ParsedBarcodeField] = []
        var rawGTIN: String?
        var isbnLookup: String?
        var retailLookup: String?

        for pair in aiPairs {
            if pair.ai == "01" {
                let digits = pair.value.filter(\.isWholeNumber)
                let gtin14 = String(repeating: "0", count: max(0, 14 - digits.count)) + digits
                rawGTIN = gtin14
                let verified = BarcodeEngine.verifyGS1Mod10(digits)
                gs1Fields.append(
                    ParsedBarcodeField(
                        label: "GTIN-14",
                        value: verified ? gtin14 : "\(gtin14) (Unverified Check Digit)",
                        codeTag: "AI (01)",
                        role: .identifier
                    )
                )
                if gtin14.hasPrefix("0") {
                    let ean13 = String(gtin14.dropFirst())
                    if (ean13.hasPrefix("978") || ean13.hasPrefix("979")) && verified {
                        isbnLookup = ean13
                        gs1Fields.append(ParsedBarcodeField(label: "ISBN-13", value: ean13))
                    } else if ean13.hasPrefix("0") {
                        let upca = String(ean13.dropFirst())
                        retailLookup = upca
                        gs1Fields.append(ParsedBarcodeField(label: "UPC-A", value: upca))
                    } else {
                        retailLookup = ean13
                        gs1Fields.append(ParsedBarcodeField(label: "EAN-13", value: ean13))
                    }
                } else {
                    retailLookup = gtin14
                }
            } else if let decoded = BarcodePayloadParser.decodeSharedGS1AIField(ai: pair.ai, rawValue: pair.value) {
                gs1Fields.append(decoded)
            }
        }

        let cleanHost = host.replacingOccurrences(of: "www.", with: "")
        let webFields: [ParsedBarcodeField] = [
            ParsedBarcodeField(label: "Digital Link URL", value: trimmedURL, role: .url),
            ParsedBarcodeField(label: "Resolver Domain", value: cleanHost)
        ]

        let title = rawGTIN.map { "GS1 Digital Link · \($0)" } ?? "GS1 Digital Link · \(cleanHost)"
        let subtitle = gs1Fields.prefix(3).map { "\($0.label): \($0.value)" }.joined(separator: " · ")

        return ParsedBarcodeDocument(
            kind: .gs1DigitalLink,
            title: title,
            subtitle: subtitle.isEmpty ? cleanHost : subtitle,
            sections: [
                ParsedBarcodeSection(title: "GS1 Digital Link Identifiers", fields: gs1Fields),
                ParsedBarcodeSection(title: "Resolver Endpoint", fields: webFields)
            ],
            isbn13ForCatalogLookup: isbnLookup,
            retailCodeForCatalogLookup: retailLookup
        )
    }

    // MARK: - 3. FDA UDI / HIBC (ANSI/HIBC 2.6 Mod-43) / ISBT 128 Medical Device Parser

    private static let hibcMod43Chars: [Character] = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-. $/+%")

    public static func verifyHIBCMod43(_ payloadIncludingCheck: String) -> (isValid: Bool, expected: Character?) {
        let upper = payloadIncludingCheck.uppercased()
        guard upper.count >= 3 else { return (false, nil) }
        let table = Dictionary(uniqueKeysWithValues: hibcMod43Chars.enumerated().map { ($1, $0) })
        let chars = Array(upper)
        let actualCheck = chars.last!
        var sum = 0
        for ch in chars.dropLast() {
            guard let v = table[ch] else { return (false, nil) }
            sum += v
        }
        let expected = hibcMod43Chars[sum % 43]
        return (actualCheck == expected, expected)
    }

    public static func computeHIBCMod43CheckCharacter(for bodyWithoutCheck: String) -> Character? {
        let table = Dictionary(uniqueKeysWithValues: hibcMod43Chars.enumerated().map { ($1, $0) })
        var sum = 0
        for ch in bodyWithoutCheck.uppercased() {
            guard let v = table[ch] else { return nil }
            sum += v
        }
        return hibcMod43Chars[sum % 43]
    }

    public static func parseMedicalDeviceUDI(_ trimmed: String) -> ParsedBarcodeDocument? {
        // 1. ANSI/HIBC 2.6 Supplier Labeling Standard ("+...")
        if trimmed.count >= 7, trimmed.first == "+" {
            let upper = trimmed.uppercased()
            let chars = Array(upper)
            guard chars[1].isASCII && (chars[1].isUppercase || chars[1] == "$") else { return nil }

            let mod43 = verifyHIBCMod43(upper)
            // Body without leading '+' and without trailing Mod-43 check character
            let coreBody = String(chars.dropFirst().dropLast())
            let segments = coreBody.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
            guard !segments.isEmpty else { return nil }

            var diFields: [ParsedBarcodeField] = [
                ParsedBarcodeField(label: "Issuing Agency", value: "HIBCC (Health Industry Business Communications Council)")
            ]
            var piFields: [ParsedBarcodeField] = []
            var productCodeForTitle = ""

            let firstSeg = segments[0]
            let isStandaloneSecondary = firstSeg.hasPrefix("$") || firstSeg.prefix(5).allSatisfy(\.isWholeNumber)

            if !isStandaloneSecondary && firstSeg.count >= 6 {
                let lic = String(firstSeg.prefix(4))
                let uom = String(firstSeg.suffix(1))
                let pcn = String(firstSeg.dropFirst(4).dropLast())
                productCodeForTitle = pcn
                diFields.append(ParsedBarcodeField(label: "Labeler ID Code (LIC)", value: lic, codeTag: "LIC", role: .identifier))
                diFields.append(ParsedBarcodeField(label: "Product / Catalog Number", value: pcn, codeTag: "PCN", role: .title))
                diFields.append(ParsedBarcodeField(label: "Unit of Measure / Package Level", value: uom, codeTag: "UoM"))
            } else {
                parseHIBCSecondarySegment(firstSeg, isConcatenated: false, into: &piFields)
            }

            if segments.count >= 2 {
                for idx in 1..<segments.count {
                    var seg = segments[idx]
                    // In concatenated HIBC (+Primary/Secondary...), the very last segment before the overall check char
                    // does NOT carry a separate link character; only standalone secondary carries a link char before check.
                    if idx == 1 && !isStandaloneSecondary {
                        parseHIBCSecondarySegment(seg, isConcatenated: true, into: &piFields)
                    } else {
                        if idx == segments.count - 1 && isStandaloneSecondary && seg.count > 1 {
                            seg = String(seg.dropLast())
                        }
                        parseHIBCSupplementalFlagSegment(seg, into: &piFields)
                    }
                }
            }

            let checkStatus: String
            if mod43.isValid {
                checkStatus = "\(chars.last!) (Verified Mod-43)"
            } else if let exp = mod43.expected {
                checkStatus = "\(chars.last!) (Expected \(exp))"
            } else {
                checkStatus = String(chars.last!)
            }
            diFields.append(ParsedBarcodeField(label: "HIBC Check Character", value: checkStatus))

            let title = productCodeForTitle.isEmpty ? "HIBC Medical Device UDI" : "UDI · \(productCodeForTitle)"
            return ParsedBarcodeDocument(
                kind: .medicalDeviceUDI,
                title: title,
                subtitle: mod43.isValid ? "FDA / HIBC Verified Medical Device" : "HIBC Medical Device Barcode",
                sections: [
                    ParsedBarcodeSection(title: "Device Identifier (DI)", fields: diFields),
                    ParsedBarcodeSection(title: "Production Identifiers (PI)", fields: piFields)
                ]
            )
        }

        // 2. ICCBBA ISBT 128 Blood / Cellular Therapy Barcode ("=...")
        if trimmed.count >= 9, trimmed.hasPrefix("=") {
            let body = String(trimmed.dropFirst())
            var fields: [ParsedBarcodeField] = [
                ParsedBarcodeField(label: "Issuing Agency", value: "ICCBBA (ISBT 128)")
            ]
            if body.count >= 13, (body.first?.isUppercase == true || body.first?.isWholeNumber == true) {
                let facility = String(body.prefix(5))
                let year = String(body.dropFirst(5).prefix(2))
                let seq = String(body.dropFirst(7).prefix(6))
                fields.append(ParsedBarcodeField(label: "Donation ID Number (DIN)", value: String(body.prefix(13)), role: .identifier))
                fields.append(ParsedBarcodeField(label: "Collection Facility", value: facility))
                fields.append(ParsedBarcodeField(label: "Donation Year", value: "20\(year)"))
                fields.append(ParsedBarcodeField(label: "Sequence Number", value: seq))
                return ParsedBarcodeDocument(
                    kind: .medicalDeviceUDI,
                    title: "ISBT 128 · \(body.prefix(13))",
                    subtitle: "Facility \(facility) · Blood / Tissue Unit",
                    sections: [ParsedBarcodeSection(title: "ISBT 128 Donation Unit", fields: fields)]
                )
            }
            if body.hasPrefix("<") {
                let prodCode = String(body.dropFirst())
                fields.append(ParsedBarcodeField(label: "Product Description Code", value: prodCode, role: .identifier))
                return ParsedBarcodeDocument(
                    kind: .medicalDeviceUDI,
                    title: "ISBT 128 Product · \(prodCode)",
                    subtitle: "ICCBBA Product Code",
                    sections: [ParsedBarcodeSection(title: "ISBT 128 Product", fields: fields)]
                )
            }
        }

        return nil
    }

    private static func parseHIBCSecondarySegment(
        _ rawSeg: String,
        isConcatenated: Bool,
        into fields: inout [ParsedBarcodeField]
    ) {
        guard !rawSeg.isEmpty else { return }
        var s = rawSeg
        if !isConcatenated && s.count > 2 {
            // Standalone secondary carries a 1-char primary link character at the end
            let linkChar = s.removeLast()
            fields.append(ParsedBarcodeField(label: "Primary Link Character", value: String(linkChar)))
        }

        if s.hasPrefix("$$+") {
            // Serial number flag variants
            let rem = String(s.dropFirst(3))
            decodeHIBCDateAndRemainder(rem, isSerial: true, into: &fields)
        } else if s.hasPrefix("$$") {
            let rem = String(s.dropFirst(2))
            decodeHIBCDateAndRemainder(rem, isSerial: false, into: &fields)
        } else if s.hasPrefix("$+") {
            let serial = String(s.dropFirst(2))
            if !serial.isEmpty {
                fields.append(ParsedBarcodeField(label: "Serial Number", value: serial, role: .identifier))
            }
        } else if s.hasPrefix("$") {
            let lot = String(s.dropFirst())
            if !lot.isEmpty {
                fields.append(ParsedBarcodeField(label: "Batch / Lot Number", value: lot))
            }
        } else if s.count >= 5 && s.prefix(5).allSatisfy(\.isWholeNumber) {
            let yyjjj = String(s.prefix(5))
            if let iso = formatJulianYYJJJ(yyjjj) {
                fields.append(ParsedBarcodeField(label: "Expiration Date", value: iso, role: .date))
            }
            let lot = String(s.dropFirst(5))
            if !lot.isEmpty {
                fields.append(ParsedBarcodeField(label: "Batch / Lot Number", value: lot))
            }
        }
    }

    private static func decodeHIBCDateAndRemainder(_ rem: String, isSerial: Bool, into fields: inout [ParsedBarcodeField]) {
        guard !rem.isEmpty else { return }
        var working = rem
        // Optional quantity prefix: "8" (2-digit qty) or "9" (5-digit qty)
        if working.first == "8" && working.count >= 3 {
            let qty = String(working.dropFirst().prefix(2))
            fields.append(ParsedBarcodeField(label: "Quantity", value: qty))
            working = String(working.dropFirst(3))
        } else if working.first == "9" && working.count >= 6 {
            let qty = String(working.dropFirst().prefix(5))
            fields.append(ParsedBarcodeField(label: "Quantity", value: qty))
            working = String(working.dropFirst(6))
        }

        guard let formatFlag = working.first else { return }
        let idLabel = isSerial ? "Serial Number" : "Batch / Lot Number"
        switch formatFlag {
        case "2" where working.count >= 7: // MMDDYY
            let d = String(working.dropFirst().prefix(6))
            fields.append(ParsedBarcodeField(label: "Expiration Date", value: "20\(d.suffix(2))-\(d.prefix(2))-\(d.dropFirst(2).prefix(2))", role: .date))
            let tail = String(working.dropFirst(7))
            if !tail.isEmpty { fields.append(ParsedBarcodeField(label: idLabel, value: tail)) }
        case "3" where working.count >= 7: // YYMMDD
            let d = String(working.dropFirst().prefix(6))
            fields.append(ParsedBarcodeField(label: "Expiration Date", value: "20\(d.prefix(2))-\(d.dropFirst(2).prefix(2))-\(d.suffix(2))", role: .date))
            let tail = String(working.dropFirst(7))
            if !tail.isEmpty { fields.append(ParsedBarcodeField(label: idLabel, value: tail)) }
        case "5" where working.count >= 6: // YYJJJ
            let d = String(working.dropFirst().prefix(5))
            if let iso = formatJulianYYJJJ(d) {
                fields.append(ParsedBarcodeField(label: "Expiration Date", value: iso, role: .date))
            }
            let tail = String(working.dropFirst(6))
            if !tail.isEmpty { fields.append(ParsedBarcodeField(label: idLabel, value: tail)) }
        case "7": // No date, lot/serial follows directly
            let tail = String(working.dropFirst())
            if !tail.isEmpty { fields.append(ParsedBarcodeField(label: idLabel, value: tail)) }
        default: // Default YYMM (4 digits)
            if working.count >= 4, working.prefix(4).allSatisfy(\.isWholeNumber) {
                let yymm = String(working.prefix(4))
                fields.append(ParsedBarcodeField(label: "Expiration Month", value: "20\(yymm.prefix(2))-\(yymm.suffix(2))", role: .date))
                let tail = String(working.dropFirst(4))
                if !tail.isEmpty { fields.append(ParsedBarcodeField(label: idLabel, value: tail)) }
            } else {
                fields.append(ParsedBarcodeField(label: idLabel, value: working))
            }
        }
    }

    private static func parseHIBCSupplementalFlagSegment(_ seg: String, into fields: inout [ParsedBarcodeField]) {
        if seg.hasPrefix("16D") && seg.count == 11 {
            let ymd = String(seg.dropFirst(3))
            fields.append(ParsedBarcodeField(label: "Manufacture Date", value: "\(ymd.prefix(4))-\(ymd.dropFirst(4).prefix(2))-\(ymd.suffix(2))", codeTag: "16D", role: .date))
        } else if seg.hasPrefix("14D") && seg.count == 11 {
            let ymd = String(seg.dropFirst(3))
            fields.append(ParsedBarcodeField(label: "Expiration Date", value: "\(ymd.prefix(4))-\(ymd.dropFirst(4).prefix(2))-\(ymd.suffix(2))", codeTag: "14D", role: .date))
        } else if seg.hasPrefix("S") && seg.count > 1 {
            fields.append(ParsedBarcodeField(label: "Serial Number", value: String(seg.dropFirst()), codeTag: "S", role: .identifier))
        } else if seg.hasPrefix("Q") && seg.count > 1 {
            fields.append(ParsedBarcodeField(label: "Quantity", value: String(seg.dropFirst()), codeTag: "Q"))
        } else if !seg.isEmpty {
            fields.append(ParsedBarcodeField(label: "Supplemental Data", value: seg))
        }
    }

    private static func formatJulianYYJJJ(_ yyjjj: String) -> String? {
        guard yyjjj.count == 5,
              let yy = Int(yyjjj.prefix(2)),
              let jjj = Int(yyjjj.suffix(3)),
              (1...366).contains(jjj) else {
            return nil
        }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let year = 2000 + yy
        guard let jan1 = cal.date(from: DateComponents(year: year, month: 1, day: 1)),
              let date = cal.date(byAdding: .day, value: jjj - 1, to: jan1) else {
            return nil
        }
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? year, comps.month ?? 1, comps.day ?? 1)
    }

    // MARK: - 4. EMVCo Merchant-Presented QR (CRC-16/CCITT-FALSE) & European EPC SEPA Payment QR

    private static let iso4217Currencies: [String: (code: String, symbol: String)] = [
        "840": ("USD", "$"), "978": ("EUR", "€"), "826": ("GBP", "£"), "392": ("JPY", "¥"),
        "124": ("CAD", "CA$"), "036": ("AUD", "A$"), "756": ("CHF", "CHF "), "156": ("CNY", "¥"),
        "344": ("HKD", "HK$"), "702": ("SGD", "S$"), "986": ("BRL", "R$"), "764": ("THB", "฿"),
        "356": ("INR", "₹"), "360": ("IDR", "Rp "), "458": ("MYR", "RM "), "704": ("VND", "₫"),
        "410": ("KRW", "₩"), "484": ("MXN", "MX$"), "752": ("SEK", "kr "), "554": ("NZD", "NZ$")
    ]

    /// ISO/IEC 13239 CRC-16/CCITT-FALSE (polynomial 4129, initial value 65535) computed algebraically.
    public static func computeEMVCoCRC16(_ utf8Bytes: [UInt8]) -> String {
        var crc = 65535
        for byte in utf8Bytes {
            crc ^= (Int(byte) << 8)
            for _ in 0..<8 {
                if (crc & 32768) != 0 {
                    crc = ((crc << 1) ^ 4129) & 65535
                } else {
                    crc = (crc << 1) & 65535
                }
            }
        }
        return String(format: "%04X", crc)
    }

    public static func parsePaymentQR(_ trimmed: String) -> ParsedBarcodeDocument? {
        if (trimmed.hasPrefix("000201") || trimmed.hasPrefix("000202")) && trimmed.count >= 24 {
            return parseEMVCoMerchantQR(trimmed)
        }
        let lines = trimmed.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        if lines.count >= 6, lines[0].trimmingCharacters(in: .whitespaces) == "BCD" {
            return parseEPCSEPAQR(lines)
        }
        return nil
    }

    private static func parseEMVCoTLV(_ text: String) -> [(tag: String, value: String)]? {
        var out: [(String, String)] = []
        var cursor = text.startIndex
        while cursor < text.endIndex {
            guard let tagEnd = text.index(cursor, offsetBy: 2, limitedBy: text.endIndex),
                  let lenEnd = text.index(tagEnd, offsetBy: 2, limitedBy: text.endIndex) else {
                return nil
            }
            let tag = String(text[cursor..<tagEnd])
            let lenStr = String(text[tagEnd..<lenEnd])
            guard tag.allSatisfy(\.isWholeNumber), let charLen = Int(lenStr), charLen >= 0,
                  let valEnd = text.index(lenEnd, offsetBy: charLen, limitedBy: text.endIndex) else {
                return nil
            }
            let val = String(text[lenEnd..<valEnd])
            out.append((tag, val))
            cursor = valEnd
        }
        return out
    }

    private static func parseEMVCoMerchantQR(_ raw: String) -> ParsedBarcodeDocument? {
        guard let rootTLV = parseEMVCoTLV(raw),
              rootTLV.first?.tag == "00" else {
            return nil
        }

        let map = Dictionary(rootTLV.map { ($0.tag, $0.value) }, uniquingKeysWith: { first, _ in first })
        let merchantName = map["59"]?.trimmingCharacters(in: .whitespaces) ?? ""
        let merchantCity = map["60"]?.trimmingCharacters(in: .whitespaces) ?? ""
        let countryCode = map["58"] ?? ""
        let currencyInfo = map["53"].flatMap { iso4217Currencies[$0] }
        let currencyCode = currencyInfo?.code ?? (map["53"] ?? "")
        let rawAmount = map["54"]

        // Detect network rail from templates 26..51
        var detectedNetwork: String?
        var merchantAccountID: String?
        for (tag, val) in rootTLV {
            if let tNum = Int(tag), (26...51).contains(tNum), let sub = parseEMVCoTLV(val) {
                let subMap = Dictionary(sub.map { ($0.tag, $0.value) }, uniquingKeysWith: { a, _ in a })
                if let gui = subMap["00"] {
                    let lowerGUI = gui.lowercased()
                    if lowerGUI.contains("pix") { detectedNetwork = "PIX (Brazil Instant Payment)" }
                    else if lowerGUI.contains("paynow") { detectedNetwork = "PayNow (Singapore)" }
                    else if lowerGUI.contains("sgqr") { detectedNetwork = "SGQR" }
                    else if lowerGUI.contains("a000000677010111") { detectedNetwork = "PromptPay (Thailand)" }
                    else if lowerGUI.contains("duitnow") { detectedNetwork = "DuitNow (Malaysia)" }
                    else if lowerGUI.contains("qris") || lowerGUI.contains("co.id") { detectedNetwork = "QRIS (Indonesia)" }
                    else if detectedNetwork == nil { detectedNetwork = gui }
                }
                if merchantAccountID == nil {
                    merchantAccountID = subMap["01"] ?? subMap["02"]
                }
            }
        }

        var paymentFields: [ParsedBarcodeField] = [
            ParsedBarcodeField(label: "Payment Standard", value: "EMVCo Merchant-Presented QR")
        ]
        if let detectedNetwork {
            paymentFields.append(ParsedBarcodeField(label: "Payment Network", value: detectedNetwork))
        }
        if !merchantName.isEmpty {
            paymentFields.append(ParsedBarcodeField(label: "Merchant", value: merchantName, codeTag: "Tag 59", role: .title))
        }
        if let merchantAccountID, !merchantAccountID.isEmpty {
            paymentFields.append(ParsedBarcodeField(label: "Merchant Account / Key", value: merchantAccountID, role: .identifier))
        }
        if let rawAmount, !rawAmount.isEmpty {
            let formattedAmt = currencyInfo.map { "\($0.symbol)\(rawAmount) \($0.code)" } ?? "\(rawAmount) \(currencyCode)"
            paymentFields.append(ParsedBarcodeField(label: "Amount", value: formattedAmt.trimmingCharacters(in: .whitespaces), codeTag: "Tag 54", role: .price))
        } else if !currencyCode.isEmpty {
            paymentFields.append(ParsedBarcodeField(label: "Currency", value: currencyCode, codeTag: "Tag 53"))
        }
        if let initiation = map["01"] {
            let mode = (initiation == "12") ? "Dynamic (Single-Transaction)" : "Static (Reusable)"
            paymentFields.append(ParsedBarcodeField(label: "QR Mode", value: mode, codeTag: "Tag 01"))
        }
        if !merchantCity.isEmpty || !countryCode.isEmpty {
            let loc = [merchantCity, countryCode].filter { !$0.isEmpty }.joined(separator: ", ")
            paymentFields.append(ParsedBarcodeField(label: "Merchant Location", value: loc, role: .address))
        }
        if let mcc = map["52"] {
            paymentFields.append(ParsedBarcodeField(label: "Merchant Category (MCC)", value: mcc, codeTag: "Tag 52"))
        }

        // Additional Data Field Template (Tag 62)
        if let addRaw = map["62"], let addSub = parseEMVCoTLV(addRaw) {
            for item in addSub {
                switch item.tag {
                case "01": paymentFields.append(ParsedBarcodeField(label: "Bill / Invoice Number", value: item.value, role: .identifier))
                case "05": paymentFields.append(ParsedBarcodeField(label: "Reference Label", value: item.value, role: .identifier))
                case "07": paymentFields.append(ParsedBarcodeField(label: "Terminal Label", value: item.value))
                case "08": paymentFields.append(ParsedBarcodeField(label: "Purpose of Transaction", value: item.value, role: .note))
                default: break
                }
            }
        }

        // Verify Tag 63 CRC-16/CCITT-FALSE
        var crcVerified = false
        if raw.count >= 8, raw.dropLast(4).hasSuffix("6304") {
            let providedCRC = String(raw.suffix(4)).uppercased()
            let signedPrefix = Array(raw.dropLast(4).utf8)
            let expectedCRC = computeEMVCoCRC16(signedPrefix)
            crcVerified = (providedCRC == expectedCRC)
            paymentFields.append(
                ParsedBarcodeField(
                    label: "CRC-16 Checksum",
                    value: crcVerified ? "\(providedCRC) (Verified)" : "\(providedCRC) (Mismatch · Expected \(expectedCRC))",
                    codeTag: "Tag 63"
                )
            )
        }

        let resolvedTitle = !merchantName.isEmpty ? merchantName : (detectedNetwork ?? "EMVCo Payment QR")
        let subParts = [
            rawAmount.map { amt in currencyInfo.map { "\($0.symbol)\(amt)" } ?? "\(amt) \(currencyCode)" },
            detectedNetwork,
            crcVerified ? "CRC Verified" : nil
        ].compactMap { $0 }

        return ParsedBarcodeDocument(
            kind: .paymentQR,
            title: resolvedTitle,
            subtitle: subParts.isEmpty ? "EMVCo Payment Request" : subParts.joined(separator: " · "),
            sections: [ParsedBarcodeSection(title: "Payment Request Details", fields: paymentFields)]
        )
    }

    private static func parseEPCSEPAQR(_ lines: [String]) -> ParsedBarcodeDocument? {
        func line(_ i: Int) -> String {
            i < lines.count ? lines[i].trimmingCharacters(in: .whitespacesAndNewlines) : ""
        }
        guard line(3).uppercased() == "SCT" else { return nil }

        let bic = line(4)
        let beneficiary = line(5)
        let iban = line(6)
        let amountRaw = line(7)
        let purpose = line(8)
        let structuredRef = line(9)
        let remittanceText = line(10)

        guard !beneficiary.isEmpty || !iban.isEmpty else { return nil }

        var fields: [ParsedBarcodeField] = [
            ParsedBarcodeField(label: "Payment Standard", value: "EPC SEPA Credit Transfer (GiroCode)")
        ]
        if !beneficiary.isEmpty {
            fields.append(ParsedBarcodeField(label: "Beneficiary", value: beneficiary, role: .title))
        }
        if !iban.isEmpty {
            fields.append(ParsedBarcodeField(label: "IBAN", value: iban, role: .identifier))
        }
        if !bic.isEmpty {
            fields.append(ParsedBarcodeField(label: "BIC / SWIFT", value: bic))
        }
        if !amountRaw.isEmpty {
            let formattedAmount = amountRaw.uppercased().hasPrefix("EUR")
                ? "€\(amountRaw.dropFirst(3)) EUR"
                : amountRaw
            fields.append(ParsedBarcodeField(label: "Amount", value: formattedAmount, role: .price))
        }
        if !structuredRef.isEmpty {
            fields.append(ParsedBarcodeField(label: "Creditor Reference", value: structuredRef, role: .identifier))
        }
        if !remittanceText.isEmpty {
            fields.append(ParsedBarcodeField(label: "Remittance Note", value: remittanceText, role: .note))
        }
        if !purpose.isEmpty {
            fields.append(ParsedBarcodeField(label: "Purpose Code", value: purpose))
        }

        return ParsedBarcodeDocument(
            kind: .paymentQR,
            title: beneficiary.isEmpty ? "SEPA Payment" : beneficiary,
            subtitle: [amountRaw.isEmpty ? nil : amountRaw, iban.isEmpty ? nil : iban].compactMap { $0 }.joined(separator: " · "),
            sections: [ParsedBarcodeSection(title: "SEPA Credit Transfer", fields: fields)]
        )
    }

    // MARK: - 5. Matter (`MT:`) & Apple HomeKit (`X-HM://`) Smart-Home Setup QR Parser

    private static let matterBase38Chars: [Character] = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-.")

    public static func parseSmartHomeSetup(_ trimmed: String) -> ParsedBarcodeDocument? {
        let upper = trimmed.uppercased()
        if upper.hasPrefix("MT:") {
            return parseMatterSetupQR(upper)
        }
        if upper.hasPrefix("X-HM://") {
            return parseHomeKitSetupQR(upper)
        }
        return nil
    }

    private static func decodeMatterBase38(_ encoded: String) -> [UInt8]? {
        let table = Dictionary(uniqueKeysWithValues: matterBase38Chars.enumerated().map { ($1, $0) })
        let chars = Array(encoded)
        var bytes: [UInt8] = []
        var idx = 0

        while idx < chars.count {
            let rem = min(5, chars.count - idx)
            guard rem == 5 || rem == 4 || rem == 2 else { return nil }
            var val = 0
            var mult = 1
            for k in 0..<rem {
                guard let digit = table[chars[idx + k]] else { return nil }
                val += digit * mult
                mult *= 38
            }
            let outByteCount = (rem == 5) ? 3 : ((rem == 4) ? 2 : 1)
            for b in 0..<outByteCount {
                bytes.append(UInt8((val >> (8 * b)) & 255))
            }
            idx += rem
        }
        return bytes
    }

    private static func parseMatterSetupQR(_ upper: String) -> ParsedBarcodeDocument? {
        let body = String(upper.dropFirst(3))
        let firstChunk = body.split(separator: "*").first.map(String.init) ?? body
        guard firstChunk.count >= 19,
              let bytes = decodeMatterBase38(firstChunk),
              bytes.count >= 11 else {
            return nil
        }

        func readBits(offset: Int, count: Int) -> UInt64 {
            var result: UInt64 = 0
            for b in 0..<count {
                let bitPos = offset + b
                let byteIdx = bitPos / 8
                let bitInByte = bitPos % 8
                if byteIdx < bytes.count && ((bytes[byteIdx] >> bitInByte) & 1) == 1 {
                    result |= (UInt64(1) << UInt64(b))
                }
            }
            return result
        }

        let version = Int(readBits(offset: 0, count: 3))
        let vendorID = Int(readBits(offset: 3, count: 16))
        let productID = Int(readBits(offset: 19, count: 16))
        let commissioningFlow = Int(readBits(offset: 35, count: 2))
        let discoveryMask = Int(readBits(offset: 37, count: 8))
        let discriminator = Int(readBits(offset: 45, count: 12))
        let passcode = Int(readBits(offset: 57, count: 27))

        guard passcode > 0 && passcode <= 99_999_998 else { return nil }

        var transports: [String] = []
        if (discoveryMask & 1) != 0 { transports.append("Wi-Fi Soft-AP") }
        if (discoveryMask & 2) != 0 { transports.append("Bluetooth LE") }
        if (discoveryMask & 4) != 0 { transports.append("On-Network (IP / Thread)") }

        let flowLabel: String = {
            switch commissioningFlow {
            case 0: return "Standard Commissioning"
            case 1: return "User-Intent Required"
            case 2: return "Custom Manufacturer Flow"
            default: return "Flow \(commissioningFlow)"
            }
        }()

        let passcodeStr = String(format: "%08d", passcode)
        let manualCode11 = computeMatter11DigitManualPairingCode(discriminator: discriminator, passcode: passcode)
        let vendorHex = String(format: "0x%04X (%d)", vendorID, vendorID)
        let productHex = String(format: "0x%04X (%d)", productID, productID)

        var fields: [ParsedBarcodeField] = [
            ParsedBarcodeField(label: "Protocol", value: "Matter Smart-Home Accessory (v\(version))"),
            ParsedBarcodeField(label: "Setup Passcode (PIN)", value: passcodeStr, isSensitive: true, role: .secret),
            ParsedBarcodeField(label: "11-Digit Manual Pairing Code", value: manualCode11, isSensitive: true, role: .secret),
            ParsedBarcodeField(label: "Discriminator", value: "\(discriminator) (Short \((discriminator >> 8) & 15))", role: .identifier),
            ParsedBarcodeField(label: "Vendor ID", value: vendorHex),
            ParsedBarcodeField(label: "Product ID", value: productHex),
            ParsedBarcodeField(label: "Commissioning Flow", value: flowLabel)
        ]
        if !transports.isEmpty {
            fields.append(ParsedBarcodeField(label: "Discovery Transports", value: transports.joined(separator: ", ")))
        }

        return ParsedBarcodeDocument(
            kind: .smartHomeSetup,
            title: "Matter Accessory · Discriminator \(discriminator)",
            subtitle: transports.isEmpty ? "Matter Setup Code" : transports.joined(separator: " · "),
            sections: [ParsedBarcodeSection(title: "Matter Commissioning Details", fields: fields)]
        )
    }

    private static func computeMatter11DigitManualPairingCode(discriminator: Int, passcode: Int) -> String {
        let shortDisc = (discriminator >> 8) & 15
        let chunk1 = (shortDisc >> 2) & 3
        let chunk2 = ((shortDisc & 3) << 14) | (passcode & 16383)
        let chunk3 = (passcode >> 14) & 8191
        let tenDigits = String(format: "%01d%05d%04d", chunk1, chunk2, chunk3)
        let check = computeVerhoeffCheckDigit(tenDigits)
        let full = "\(tenDigits)\(check)"
        return "\(full.prefix(4))-\(full.dropFirst(4).prefix(3))-\(full.suffix(4))"
    }

    private static func computeVerhoeffCheckDigit(_ digitsStr: String) -> Int {
        let dTable: [[Int]] = [
            [0,1,2,3,4,5,6,7,8,9], [1,2,3,4,0,6,7,8,9,5], [2,3,4,0,1,7,8,9,5,6], [3,4,0,1,2,8,9,5,6,7], [4,0,1,2,3,9,5,6,7,8],
            [5,9,8,7,6,0,4,3,2,1], [6,5,9,8,7,1,0,4,3,2], [7,6,5,9,8,2,1,0,4,3], [8,7,6,5,9,3,2,1,0,4], [9,8,7,6,5,4,3,2,1,0]
        ]
        let pTable: [[Int]] = [
            [0,1,2,3,4,5,6,7,8,9], [1,5,7,6,2,8,3,0,9,4], [5,8,0,3,7,9,6,1,4,2], [8,9,1,6,0,4,3,5,2,7],
            [9,4,5,3,1,2,6,8,7,0], [4,2,8,6,5,7,3,9,0,1], [2,7,9,3,8,0,6,4,1,5], [7,0,4,6,9,1,3,2,5,8]
        ]
        let inv = [0, 4, 3, 2, 1, 5, 6, 7, 8, 9]
        var c = 0
        for (idx, ch) in digitsStr.reversed().enumerated() {
            let num = ch.wholeNumberValue ?? 0
            c = dTable[c][pTable[(idx + 1) % 8][num]]
        }
        return inv[c]
    }

    private static func parseHomeKitSetupQR(_ upper: String) -> ParsedBarcodeDocument? {
        let body = String(upper.dropFirst(7))
        guard body.count >= 9 else { return nil }
        let base36Part = String(body.prefix(9))
        let setupID = String(body.dropFirst(9).prefix(4))

        let alphabet = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        let map = Dictionary(uniqueKeysWithValues: alphabet.enumerated().map { ($1, UInt64($0)) })
        var val: UInt64 = 0
        for ch in base36Part {
            guard let digit = map[ch] else { return nil }
            val = val * 36 + digit
        }

        let setupCode = Int(val & 134_217_727) // Lower 27 bits
        guard setupCode <= 99_999_999 else { return nil }
        let flags = Int((val >> 27) & 15)
        let categoryID = Int((val >> 31) & 255)

        let raw8 = String(format: "%08d", setupCode)
        let formattedCode = "\(raw8.prefix(3))-\(raw8.dropFirst(3).prefix(2))-\(raw8.suffix(3))"
        let categoryName = decodeHomeKitCategory(categoryID)

        var transports: [String] = []
        if (flags & 1) != 0 { transports.append("NFC") }
        if (flags & 2) != 0 { transports.append("IP / Wi-Fi") }
        if (flags & 4) != 0 { transports.append("Bluetooth LE") }
        if (flags & 8) != 0 { transports.append("Wireless Accessory Config (WAC)") }

        var fields: [ParsedBarcodeField] = [
            ParsedBarcodeField(label: "Protocol", value: "HomeKit Accessory Setup"),
            ParsedBarcodeField(label: "Accessory Category", value: categoryName, role: .title),
            ParsedBarcodeField(label: "8-Digit Setup Code", value: formattedCode, isSensitive: true, role: .secret)
        ]
        if !setupID.isEmpty {
            fields.append(ParsedBarcodeField(label: "Setup ID", value: setupID, role: .identifier))
        }
        if !transports.isEmpty {
            fields.append(ParsedBarcodeField(label: "Pairing Transports", value: transports.joined(separator: ", ")))
        }

        return ParsedBarcodeDocument(
            kind: .smartHomeSetup,
            title: "HomeKit · \(categoryName)",
            subtitle: setupID.isEmpty ? "HomeKit Accessory" : "Category: \(categoryName) · ID \(setupID)",
            sections: [ParsedBarcodeSection(title: "HomeKit Setup Payload", fields: fields)]
        )
    }

    private static func decodeHomeKitCategory(_ id: Int) -> String {
        switch id {
        case 2: return "Bridge"
        case 3: return "Fan"
        case 4: return "Garage Door Opener"
        case 5: return "Lightbulb"
        case 6: return "Door Lock"
        case 7: return "Outlet"
        case 8: return "Switch"
        case 9: return "Thermostat"
        case 10: return "Sensor"
        case 11: return "Security System"
        case 12: return "Door"
        case 13: return "Window"
        case 14: return "Window Covering"
        case 15: return "Programmable Switch"
        case 17: return "IP Camera"
        case 18: return "Video Doorbell"
        case 19: return "Air Purifier"
        case 20: return "Heater"
        case 21: return "Air Conditioner"
        case 22: return "Humidifier"
        case 23: return "Dehumidifier"
        case 28: return "Sprinkler"
        case 29: return "Faucet"
        case 30: return "Shower System"
        case 31: return "Television"
        case 32: return "Target Controller / Remote"
        default: return "Smart Accessory (\(id))"
        }
    }
}
