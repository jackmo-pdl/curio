import Foundation

// MARK: - Precision AAMVA North American Driver's License & ID Codec (CDS v01–v10+ Parser & Byte-Exact Builder)

public struct AAMVACredentialDraft: Codable, Hashable, Sendable {
    public var stateCode: String
    public var credentialSubfileType: String // "DL" or "ID"
    public var licenseNumber: String
    public var firstName: String
    public var middleName: String
    public var lastName: String
    public var dateOfBirthISO: String        // YYYY-MM-DD
    public var issueDateISO: String          // YYYY-MM-DD
    public var expirationDateISO: String     // YYYY-MM-DD
    public var streetAddress: String
    public var city: String
    public var postalCode: String
    public var country: String
    public var vehicleClass: String
    public var sexCode: String               // "1" Male, "2" Female, "9" Unspecified
    public var eyeColorCode: String          // "BRO", "BLU", "GRN", "HAZ", "BLK", "GRY"
    public var heightInches: String          // e.g. "070"
    public var isRealIDCompliant: Bool
    public var isOrganDonor: Bool

    public init(
        stateCode: String = "CA",
        credentialSubfileType: String = "DL",
        licenseNumber: String = "D1234567",
        firstName: String = "JANE",
        middleName: String = "",
        lastName: String = "APPLESEED",
        dateOfBirthISO: String = "1992-06-15",
        issueDateISO: String = "2024-06-15",
        expirationDateISO: String = "2030-06-15",
        streetAddress: String = "1 INFINITE LOOP",
        city: String = "CUPERTINO",
        postalCode: String = "950140000",
        country: String = "USA",
        vehicleClass: String = "C",
        sexCode: String = "2",
        eyeColorCode: String = "BRO",
        heightInches: String = "066",
        isRealIDCompliant: Bool = true,
        isOrganDonor: Bool = false
    ) {
        self.stateCode = stateCode
        self.credentialSubfileType = credentialSubfileType
        self.licenseNumber = licenseNumber
        self.firstName = firstName
        self.middleName = middleName
        self.lastName = lastName
        self.dateOfBirthISO = dateOfBirthISO
        self.issueDateISO = issueDateISO
        self.expirationDateISO = expirationDateISO
        self.streetAddress = streetAddress
        self.city = city
        self.postalCode = postalCode
        self.country = country
        self.vehicleClass = vehicleClass
        self.sexCode = sexCode
        self.eyeColorCode = eyeColorCode
        self.heightInches = heightInches
        self.isRealIDCompliant = isRealIDCompliant
        self.isOrganDonor = isOrganDonor
    }
}

public enum BarcodeAAMVACodec {

    public static let iinJurisdictions: [String: String] = [
        "604426": "Prince Edward Island", "604427": "American Samoa", "604428": "Yukon",
        "604429": "Yukon", "604430": "Northern Mariana Islands", "604431": "Puerto Rico",
        "604432": "Alberta", "604433": "Nunavut", "604434": "Northwest Territories",
        "636000": "Virginia", "636001": "New York", "636002": "Massachusetts",
        "636003": "Maryland", "636004": "North Carolina", "636005": "South Carolina",
        "636006": "Connecticut", "636007": "Louisiana", "636008": "Montana",
        "636009": "New Mexico", "636010": "Florida", "636011": "Delaware",
        "636012": "Ontario", "636013": "Nova Scotia", "636014": "California",
        "636015": "Texas", "636016": "Newfoundland and Labrador", "636017": "New Brunswick",
        "636018": "Iowa", "636019": "Guam", "636020": "Colorado",
        "636021": "Arkansas", "636022": "Kansas", "636023": "Ohio",
        "636024": "Vermont", "636025": "Pennsylvania", "636026": "Arizona",
        "636027": "State Dept. (USA)", "636028": "British Columbia", "636029": "Oregon",
        "636030": "Missouri", "636031": "Wisconsin", "636032": "Michigan",
        "636033": "Alabama", "636034": "North Dakota", "636035": "Illinois",
        "636036": "New Jersey", "636037": "Indiana", "636038": "Minnesota",
        "636039": "New Hampshire", "636040": "Utah", "636041": "Maine",
        "636042": "South Dakota", "636043": "District of Columbia", "636044": "Saskatchewan",
        "636045": "Washington", "636046": "Kentucky", "636047": "Hawaii",
        "636048": "Manitoba", "636049": "Nevada", "636050": "Idaho",
        "636051": "Mississippi", "636052": "Rhode Island", "636053": "Tennessee",
        "636054": "Nebraska", "636055": "Georgia", "636056": "Alaska",
        "636057": "West Virginia", "636058": "Oklahoma", "636059": "Alaska",
        "636060": "Wyoming", "636061": "Quebec", "636062": "U.S. Virgin Islands"
    ]

    public static let stateToIIN: [String: String] = [
        "AL": "636033", "AK": "636059", "AZ": "636026", "AR": "636021", "CA": "636014",
        "CO": "636020", "CT": "636006", "DC": "636043", "DE": "636011", "FL": "636010",
        "GA": "636055", "HI": "636047", "IA": "636018", "ID": "636050", "IL": "636035",
        "IN": "636037", "KS": "636022", "KY": "636046", "LA": "636007", "MA": "636002",
        "MD": "636003", "ME": "636041", "MI": "636032", "MN": "636038", "MO": "636030",
        "MS": "636051", "MT": "636008", "NC": "636004", "ND": "636034", "NE": "636054",
        "NH": "636039", "NJ": "636036", "NM": "636009", "NV": "636049", "NY": "636001",
        "OH": "636023", "OK": "636058", "OR": "636029", "PA": "636025", "PR": "604431",
        "RI": "636052", "SC": "636005", "SD": "636042", "TN": "636053", "TX": "636015",
        "UT": "636040", "VA": "636000", "VT": "636024", "WA": "636045", "WI": "636031",
        "WV": "636057", "WY": "636060", "AB": "604432", "BC": "636028", "MB": "636048",
        "NB": "636017", "NL": "636016", "NS": "636013", "ON": "636012", "PE": "604426",
        "QC": "636061", "SK": "636044"
    ]

    private static let knownCoreAAMVATags: Set<String> = [
        "DAA", "DAB", "DAC", "DAD", "DAE", "DAF", "DAG", "DAH", "DAI", "DAJ", "DAK", "DAL", "DAM", "DAN", "DAO", "DAP", "DAQ", "DAR", "DAS", "DAT", "DAU", "DAV", "DAW", "DAX", "DAY", "DAZ",
        "DBA", "DBB", "DBC", "DBD", "DBE", "DBF", "DBG", "DBH", "DBI", "DBJ", "DBK", "DBL", "DBM", "DBN", "DBO", "DBP", "DBQ", "DBR", "DBS",
        "DCA", "DCB", "DCC", "DCD", "DCE", "DCF", "DCG", "DCH", "DCI", "DCJ", "DCK", "DCL", "DCM", "DCN", "DCO", "DCP", "DCQ", "DCR", "DCS", "DCT", "DCU",
        "DDA", "DDB", "DDC", "DDD", "DDE", "DDF", "DDG", "DDH", "DDI", "DDJ", "DDK", "DDL"
    ]

    public static func looksLikeAAMVA(_ raw: String) -> Bool {
        if raw.contains("ANSI ") && (raw.contains("DL") || raw.contains("ID") || raw.contains("EN")) {
            return true
        }
        if raw.hasPrefix("@\n") || raw.hasPrefix("@\r") {
            return true
        }
        return false
    }

    // MARK: - 1. Byte-Exact AAMVA CDS v10 Payload Builder

    public static func buildPayload(from draft: AAMVACredentialDraft) -> String {
        let cleanState = draft.stateCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let state2 = cleanState.isEmpty ? "CA" : String(cleanState.prefix(2))
        let iin = stateToIIN[state2] ?? "636014"
        let subType = ["DL", "ID", "EN"].contains(draft.credentialSubfileType.uppercased())
            ? draft.credentialSubfileType.uppercased()
            : "DL"

        func mmddyyyy(from iso: String, fallback: String) -> String {
            let digits = iso.filter(\.isWholeNumber)
            if digits.count == 8 {
                let p4 = Int(digits.prefix(4)) ?? 0
                if (1900...2100).contains(p4) {
                    let yyyy = digits.prefix(4)
                    let mm = digits.dropFirst(4).prefix(2)
                    let dd = digits.suffix(2)
                    return "\(mm)\(dd)\(yyyy)"
                }
                return digits
            }
            return fallback
        }

        func cleanUpper(_ s: String, fallback: String = "") -> String {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            return t.isEmpty ? fallback : t
        }

        let daq = cleanUpper(draft.licenseNumber, fallback: "D1234567")
        let dcs = cleanUpper(draft.lastName, fallback: "DOE")
        let dac = cleanUpper(draft.firstName, fallback: "JANE")
        let dad = cleanUpper(draft.middleName, fallback: "NONE")
        let dbb = mmddyyyy(from: draft.dateOfBirthISO, fallback: "06151992")
        let dbd = mmddyyyy(from: draft.issueDateISO, fallback: "06152024")
        let dba = mmddyyyy(from: draft.expirationDateISO, fallback: "06152030")
        let dag = cleanUpper(draft.streetAddress, fallback: "123 MAIN ST")
        let dai = cleanUpper(draft.city, fallback: "LOS ANGELES")

        let rawZip = draft.postalCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased().replacingOccurrences(of: "-", with: "")
        let dak: String = {
            if rawZip.allSatisfy(\.isWholeNumber) {
                let padded9 = rawZip.count >= 9 ? String(rawZip.prefix(9)) : (rawZip + String(repeating: "0", count: max(0, 9 - rawZip.count)))
                return padded9 + "  " // Fixed 11-char AAMVA DAK field
            }
            return rawZip.padding(toLength: 11, withPad: " ", startingAt: 0)
        }()

        let country = cleanUpper(draft.country, fallback: "USA")
        let heightDigits = draft.heightInches.filter(\.isWholeNumber)
        let dau = "\(heightDigits.isEmpty ? "068" : String(format: "%03d", Int(heightDigits) ?? 68)) in"

        var elements: [(String, String)] = [
            ("DAQ", daq),
            ("DCS", dcs),
            ("DDE", "N"),
            ("DAC", dac),
            ("DDF", "N"),
            ("DAD", dad),
            ("DDG", "N"),
            ("DCA", subType == "ID" ? "NONE" : cleanUpper(draft.vehicleClass, fallback: "C")),
            ("DCB", "NONE"),
            ("DCD", "NONE"),
            ("DBD", dbd),
            ("DBB", dbb),
            ("DBA", dba),
            ("DBC", cleanUpper(draft.sexCode, fallback: "9")),
            ("DAU", dau),
            ("DAY", cleanUpper(draft.eyeColorCode, fallback: "BRO")),
            ("DAG", dag),
            ("DAI", dai),
            ("DAJ", state2),
            ("DAK", dak),
            ("DCF", "\(dbd)\(daq)"),
            ("DCG", country),
            ("DDA", draft.isRealIDCompliant ? "F" : "N"),
            ("DDK", draft.isOrganDonor ? "1" : "0")
        ]
        if subType == "ID" {
            elements.removeAll { $0.0 == "DCA" || $0.0 == "DCB" || $0.0 == "DCD" }
        }

        let joinedElements = elements.map { "\($0.0)\($0.1)" }.joined(separator: "\n")
        let subfileBody = "\(subType)\(joinedElements)\r"
        let subfileLength = subfileBody.utf8.count
        // Fixed 1-subfile AAMVA header length: "@\n\u{1E}\r" (4) + "ANSI " (5) + IIN (6) + Ver (2) + JurVer (2) + Count (2) + Designator (10) = 31 bytes
        let offset = 31
        let header = String(format: "@\n\u{1E}\rANSI %@100001%@%04d%04d", iin, subType, offset, subfileLength)
        return header + subfileBody
    }

    // MARK: - 2. Sequential Encoded-Order AAMVA CDS v01–v10+ Parser

    private enum EncodedAAMVAEntry {
        case header
        case element(tag: String, rawValue: String)
    }

    public static func parse(_ raw: String) -> ParsedBarcodeDocument? {
        let normalizedSeparators = raw
            .replacingOccurrences(of: "\u{1E}", with: "\n")
            .replacingOccurrences(of: "\u{1C}", with: "\n")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        let rawLines = normalizedSeparators
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .controlCharacters) }
            .filter { !$0.isEmpty }

        var hasANSIHeader = false
        var hasSubfileHeader = false
        var didAppendHeaderEntry = false
        var iin: String?
        var aamvaVersion: Int?
        var jurisdictionVersion: Int?
        var subfileType: String = "DL"
        var elements: [String: String] = [:]
        var orderedEntries: [EncodedAAMVAEntry] = []

        func recordElement(tag: String, rawValue: String) {
            let trimmedVal = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedVal.isEmpty else { return }
            let isJurisdictionTag = (tag.count == 3 && tag.first == "Z" && tag.allSatisfy { $0.isASCII && $0.isUppercase })
            guard knownCoreAAMVATags.contains(tag) || isJurisdictionTag else { return }

            orderedEntries.append(.element(tag: tag, rawValue: trimmedVal))

            let upper = trimmedVal.uppercased()
            if upper != "NONE" && upper != "UNAVL" && elements[tag] == nil {
                elements[tag] = trimmedVal
            }
        }

        for line in rawLines {
            let trimmedLine = line.trimmingCharacters(in: .whitespaces)
            if trimmedLine == "@" { continue }

            if let ansiRange = trimmedLine.range(of: "ANSI ") ?? trimmedLine.range(of: "AAMVA") {
                hasANSIHeader = true
                let afterPrefix = String(trimmedLine[ansiRange.upperBound...])
                if afterPrefix.count >= 8 {
                    let candidateIIN = String(afterPrefix.prefix(6))
                    if candidateIIN.allSatisfy(\.isWholeNumber) {
                        iin = candidateIIN
                    }
                    let verStr = String(afterPrefix.dropFirst(6).prefix(2))
                    aamvaVersion = Int(verStr)
                    if afterPrefix.count >= 10, (aamvaVersion ?? 0) >= 2 {
                        let jurStr = String(afterPrefix.dropFirst(8).prefix(2))
                        jurisdictionVersion = Int(jurStr)
                    }
                }
                if !didAppendHeaderEntry {
                    didAppendHeaderEntry = true
                    orderedEntries.append(.header)
                }
                extractGluedSubfileFirstElement(from: trimmedLine, subfileTypeOut: &subfileType, record: recordElement)
                continue
            }

            if !hasSubfileHeader,
               trimmedLine.range(of: #"(?:DL|ID|EN)\d{8}"#, options: .regularExpression) != nil {
                hasSubfileHeader = true
                if !didAppendHeaderEntry {
                    didAppendHeaderEntry = true
                    orderedEntries.append(.header)
                }
                extractGluedSubfileFirstElement(from: trimmedLine, subfileTypeOut: &subfileType, record: recordElement)
                continue
            }

            var working = trimmedLine
            if working.count > 5,
               (working.hasPrefix("DL") || working.hasPrefix("ID") || working.hasPrefix("EN")) {
                let nextThree = String(working.dropFirst(2).prefix(3))
                if knownCoreAAMVATags.contains(nextThree) {
                    subfileType = String(working.prefix(2))
                    working = String(working.dropFirst(2))
                }
            } else if working.count > 5, working.first == "Z" {
                let secondChar = working.dropFirst().first ?? " "
                let nextThree = String(working.dropFirst(2).prefix(3))
                if secondChar.isUppercase, nextThree.first == "Z", nextThree.allSatisfy({ $0.isUppercase }) {
                    working = String(working.dropFirst(2))
                }
            }

            if working.count >= 3 {
                let tag = String(working.prefix(3))
                if knownCoreAAMVATags.contains(tag) || (tag.first == "Z" && tag.allSatisfy({ $0.isASCII && $0.isUppercase })) {
                    let val = String(working.dropFirst(3))
                    recordElement(tag: tag, rawValue: val)
                }
            }
        }

        let coreMatchCount = orderedEntries.reduce(0) { acc, entry in
            if case .element(let tag, _) = entry, knownCoreAAMVATags.contains(tag) {
                return acc + 1
            }
            return acc
        }
        guard (hasANSIHeader && coreMatchCount >= 1) || (hasSubfileHeader && coreMatchCount >= 1) || coreMatchCount >= 4 else {
            return nil
        }

        var lastName = elements["DCS"] ?? elements["DAB"] ?? ""
        var firstName = elements["DAC"] ?? elements["DCT"] ?? ""
        var middleName = elements["DAD"] ?? ""
        let suffix = elements["DCU"] ?? elements["DAE"] ?? ""

        if lastName.isEmpty && firstName.isEmpty, let daa = elements["DAA"] {
            let parsedDAA = parseCombinedFullName(daa)
            firstName = parsedDAA.first
            middleName = parsedDAA.middle
            lastName = parsedDAA.last
        }

        let cleanFirst = formatNameComponent(firstName)
        let cleanMiddle = formatNameComponent(middleName)
        let cleanLast = formatNameComponent(lastName)
        let fullName = [cleanFirst, cleanMiddle, cleanLast, suffix.uppercased()]
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        let licenseNumber = elements["DAQ"] ?? ""
        let stateCode = (elements["DAJ"] ?? elements["DAO"] ?? "").uppercased()
        let countryCode = elements["DCG"]
        let jurisdictionName = iin.flatMap { iinJurisdictions[$0] } ?? (stateCode.isEmpty ? nil : stateCode)
        let docTypeLabel: String = {
            switch subfileType {
            case "ID": return "Identification Card"
            case "EN": return "Enhanced Driver's License"
            default: return "Driver's License"
            }
        }()

        let street1 = formatStreet(elements["DAG"] ?? elements["DAL"] ?? "")
        let street2 = formatStreet(elements["DAH"] ?? elements["DAM"] ?? "")
        let city = formatNameComponent(elements["DAI"] ?? elements["DAN"] ?? "")
        let postal = formatPostalCode(elements["DAK"] ?? elements["DAP"] ?? "")
        let country = (elements["DCG"] ?? "").uppercased()
        let combinedCityLine = [
            city,
            [stateCode, postal].filter { !$0.isEmpty }.joined(separator: " ")
        ].filter { !$0.isEmpty }.joined(separator: ", ")
        let fullAddress = [street1, street2, combinedCityLine, country == "USA" ? "" : country]
            .filter { !$0.isEmpty }
            .joined(separator: ", ")

        // Emit every encoded line strictly in the exact order encoded in the PDF417 barcode.
        var orderedFields: [ParsedBarcodeField] = []
        var usedLabels = Set<String>()

        func appendOrderedField(
            label: String,
            value: String,
            codeTag: String? = nil,
            role: ParsedBarcodeFieldRole = .attribute
        ) {
            let cleanValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanValue.isEmpty else { return }
            var finalLabel = label
            if usedLabels.contains(finalLabel), let codeTag, !codeTag.isEmpty {
                finalLabel = "\(label) (\(codeTag))"
            }
            var counter = 2
            while usedLabels.contains(finalLabel) {
                finalLabel = "\(label) \(counter)"
                counter += 1
            }
            usedLabels.insert(finalLabel)
            orderedFields.append(
                ParsedBarcodeField(
                    label: finalLabel,
                    value: cleanValue,
                    codeTag: codeTag,
                    role: role
                )
            )
        }

        for entry in orderedEntries {
            switch entry {
            case .header:
                if hasANSIHeader {
                    if let jurisdictionName {
                        let jurisValue = (iin != nil && !stateCode.isEmpty && jurisdictionName != stateCode)
                            ? "\(jurisdictionName) (\(stateCode))"
                            : jurisdictionName
                        appendOrderedField(label: "Issuing Jurisdiction", value: jurisValue)
                    }
                    var headerParts: [String] = [docTypeLabel]
                    if let iin {
                        headerParts.append("IIN \(iin)")
                    }
                    if let aamvaVersion {
                        let jurSuffix = jurisdictionVersion.map { String(format: " (Jurisdiction v%02d)", $0) } ?? ""
                        headerParts.append(String(format: "CDS v%02d", aamvaVersion) + jurSuffix)
                    }
                    appendOrderedField(label: "Credential Header", value: headerParts.joined(separator: " · "))
                } else if hasSubfileHeader {
                    appendOrderedField(label: "Credential Type", value: docTypeLabel)
                }

            case .element(let tag, let rawValue):
                let decoded = decodeOrderedElement(tag: tag, rawValue: rawValue, country: countryCode)
                appendOrderedField(
                    label: decoded.label,
                    value: decoded.value,
                    codeTag: tag,
                    role: decoded.role
                )
            }
        }

        let resolvedTitle: String = {
            if !fullName.isEmpty {
                return stateCode.isEmpty ? fullName : "\(fullName) · \(stateCode) ID"
            }
            if !licenseNumber.isEmpty {
                return "\(jurisdictionName ?? "AAMVA") ID · \(licenseNumber)"
            }
            return "\(jurisdictionName ?? "AAMVA") \(docTypeLabel)"
        }()

        let subtitleParts = [
            jurisdictionName.map { "\($0) \(docTypeLabel)" } ?? docTypeLabel,
            licenseNumber.isEmpty ? nil : "ID \(licenseNumber)"
        ].compactMap { $0 }

        return ParsedBarcodeDocument(
            kind: .aamvaDriverLicense,
            title: resolvedTitle,
            subtitle: subtitleParts.joined(separator: " · "),
            sections: [ParsedBarcodeSection(title: "Encoded Fields", fields: orderedFields)],
            inferredPersonName: fullName.isEmpty ? nil : fullName,
            inferredAddress: fullAddress.isEmpty ? nil : fullAddress
        )
    }

    // MARK: - Formatting & Line-by-Line Element Decoding Helpers

    private static func parseCombinedFullName(_ daa: String) -> (first: String, middle: String, last: String, formatted: String) {
        let separator: Character = daa.contains(",") ? "," : (daa.contains("$") ? "$" : " ")
        let parts = daa
            .split(separator: separator)
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        var first = ""
        var middle = ""
        var last = ""
        if separator == "," || separator == "$" {
            if parts.count >= 1 { last = parts[0] }
            if parts.count >= 2 { first = parts[1] }
            if parts.count >= 3 { middle = parts.dropFirst(2).joined(separator: " ") }
        } else {
            first = parts.first ?? daa
            if parts.count > 2 {
                middle = parts.dropFirst().dropLast().joined(separator: " ")
            }
            if parts.count >= 2 { last = parts.last ?? "" }
        }
        let cleanParts = [formatNameComponent(first), formatNameComponent(middle), formatNameComponent(last)]
            .filter { !$0.isEmpty }
        return (first, middle, last, cleanParts.joined(separator: " "))
    }

    private static func formatNoneOrUnavl(_ raw: String) -> String {
        let upper = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if upper == "NONE" { return "None" }
        if upper == "UNAVL" { return "Unavailable" }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func decodeTruncation(_ raw: String) -> String {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "N": return "Not Truncated"
        case "T": return "Truncated"
        case "U": return "Unknown"
        default: return formatNoneOrUnavl(raw)
        }
    }

    private static func decodeYesNoFlag(_ raw: String) -> String {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "1", "Y", "YES", "TRUE": return "Yes"
        case "0", "N", "NO", "FALSE": return "No"
        default: return formatNoneOrUnavl(raw)
        }
    }

    private static func decodeOrderedElement(
        tag: String,
        rawValue: String,
        country: String?
    ) -> (label: String, value: String, role: ParsedBarcodeFieldRole) {
        let upperVal = rawValue.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()

        switch tag {
        case "DAA":
            let combined = parseCombinedFullName(rawValue)
            return ("Full Name", combined.formatted.isEmpty ? formatNameComponent(rawValue) : combined.formatted, .personName)
        case "DCS", "DAB":
            return ("Last Name", (upperVal == "NONE" || upperVal == "UNAVL") ? formatNoneOrUnavl(rawValue) : formatNameComponent(rawValue), .attribute)
        case "DAC", "DCT":
            return ("First Name", (upperVal == "NONE" || upperVal == "UNAVL") ? formatNoneOrUnavl(rawValue) : formatNameComponent(rawValue), .attribute)
        case "DAD":
            return ("Middle Name", (upperVal == "NONE" || upperVal == "UNAVL") ? formatNoneOrUnavl(rawValue) : formatNameComponent(rawValue), .attribute)
        case "DCU", "DAE":
            return ("Name Suffix", (upperVal == "NONE" || upperVal == "UNAVL") ? formatNoneOrUnavl(rawValue) : upperVal, .attribute)
        case "DAF":
            return ("Name Prefix", formatNameComponent(rawValue), .attribute)
        case "DBG":
            return ("Alias Given Name", formatNameComponent(rawValue), .attribute)
        case "DBN":
            return ("Alias Last Name", formatNameComponent(rawValue), .attribute)
        case "DBS":
            return ("Alias Suffix", upperVal, .attribute)
        case "DDE":
            return ("Family Name Truncation", decodeTruncation(rawValue), .attribute)
        case "DDF":
            return ("First Name Truncation", decodeTruncation(rawValue), .attribute)
        case "DDG":
            return ("Middle Name Truncation", decodeTruncation(rawValue), .attribute)
        case "DAQ":
            return ("License / ID Number", rawValue, .identifier)
        case "DCA", "DAR":
            return ("Vehicle Class", formatNoneOrUnavl(rawValue), .attribute)
        case "DCB", "DAS":
            return ("Restrictions", formatNoneOrUnavl(rawValue), .attribute)
        case "DCD", "DAT":
            return ("Endorsements", formatNoneOrUnavl(rawValue), .attribute)
        case "DBD":
            let v = parseDate(rawValue, country: country)?.isoString ?? rawValue
            return ("Issue Date", v, .date)
        case "DBB":
            let v = parseDate(rawValue, country: country)?.isoString ?? rawValue
            return ("Date of Birth", v, .date)
        case "DBA":
            if let exp = parseDate(rawValue, country: country) {
                let statusSuffix = isDateExpired(exp.components) ? " (Expired)" : ""
                return ("Expiration Date", exp.isoString + statusSuffix, .date)
            }
            return ("Expiration Date", rawValue, .date)
        case "DDB":
            return ("Card Revision Date", parseDate(rawValue, country: country)?.isoString ?? rawValue, .date)
        case "DDC":
            return ("Hazmat Endorsement Expiry", parseDate(rawValue, country: country)?.isoString ?? rawValue, .date)
        case "DDH":
            return ("Under 18 Until", parseDate(rawValue, country: country)?.isoString ?? rawValue, .date)
        case "DDI":
            return ("Under 19 Until", parseDate(rawValue, country: country)?.isoString ?? rawValue, .date)
        case "DDJ":
            return ("Under 21 Until", parseDate(rawValue, country: country)?.isoString ?? rawValue, .date)
        case "DBC":
            let sexLabel: String
            switch upperVal {
            case "1", "M": sexLabel = "Male"
            case "2", "F": sexLabel = "Female"
            case "9", "X": sexLabel = "Unspecified"
            default: sexLabel = rawValue
            }
            return ("Sex", sexLabel, .attribute)
        case "DAU", "DAV":
            return ("Height", formatHeight(rawValue), .attribute)
        case "DAY":
            return ("Eye Color", decodeColor(rawValue), .attribute)
        case "DAZ":
            return ("Hair Color", decodeColor(rawValue), .attribute)
        case "DAW":
            let trimmedW = rawValue.trimmingCharacters(in: CharacterSet(charactersIn: "0 "))
            return ("Weight", trimmedW.isEmpty ? rawValue : "\(trimmedW) lb", .attribute)
        case "DAX":
            let trimmedW = rawValue.trimmingCharacters(in: CharacterSet(charactersIn: "0 "))
            return ("Weight (Metric)", trimmedW.isEmpty ? rawValue : "\(trimmedW) kg", .attribute)
        case "DCE":
            return ("Weight Range", decodeWeightRange(rawValue) ?? rawValue, .attribute)
        case "DCL":
            return ("Race / Ethnicity", decodeRaceEthnicity(rawValue) ?? formatNoneOrUnavl(rawValue), .attribute)
        case "DAG":
            return ("Street Address", formatStreet(rawValue), .attribute)
        case "DAH":
            return ("Street Address Line 2", formatStreet(rawValue), .attribute)
        case "DAI":
            return ("City", formatNameComponent(rawValue), .attribute)
        case "DAJ":
            return ("State / Province", upperVal, .attribute)
        case "DAK":
            return ("Postal Code", formatPostalCode(rawValue), .attribute)
        case "DAL":
            return ("Mailing Street Address", formatStreet(rawValue), .attribute)
        case "DAM":
            return ("Mailing Street Address Line 2", formatStreet(rawValue), .attribute)
        case "DAN":
            return ("Mailing City", formatNameComponent(rawValue), .attribute)
        case "DAO":
            return ("Mailing State / Province", upperVal, .attribute)
        case "DAP":
            return ("Mailing Postal Code", formatPostalCode(rawValue), .attribute)
        case "DCG":
            return ("Country", upperVal, .attribute)
        case "DCF":
            return ("Document Discriminator", rawValue, .attribute)
        case "DCH":
            return ("Commercial Vehicle Codes", formatNoneOrUnavl(rawValue), .attribute)
        case "DCI":
            return ("Place of Birth", formatNameComponent(rawValue), .attribute)
        case "DCJ":
            return ("Audit Information", rawValue, .attribute)
        case "DCK":
            return ("Inventory Control Number", rawValue, .attribute)
        case "DCM":
            return ("Standard Vehicle Classification", formatNoneOrUnavl(rawValue), .attribute)
        case "DCN":
            return ("Standard Endorsement Code", formatNoneOrUnavl(rawValue), .attribute)
        case "DCO":
            return ("Standard Restriction Code", formatNoneOrUnavl(rawValue), .attribute)
        case "DCP":
            return ("Vehicle Classification Description", rawValue, .attribute)
        case "DCQ":
            return ("Endorsement Code Description", rawValue, .attribute)
        case "DCR":
            return ("Restriction Code Description", rawValue, .attribute)
        case "DDA":
            let complianceLabel: String
            switch upperVal {
            case "F": complianceLabel = "REAL ID Compliant"
            case "N": complianceLabel = "Non-Compliant"
            default: complianceLabel = rawValue
            }
            return ("Compliance", complianceLabel, .attribute)
        case "DDD":
            let dur = (upperVal == "1" || upperVal == "Y") ? "Limited-Duration / Temporary" : decodeYesNoFlag(rawValue)
            return ("Document Duration", dur, .attribute)
        case "DDK", "DBH":
            return ("Organ Donor", decodeYesNoFlag(rawValue), .attribute)
        case "DDL":
            return ("Veteran", decodeYesNoFlag(rawValue), .attribute)
        default:
            if tag.first == "Z" {
                return ("Jurisdiction Field (\(tag))", rawValue, .attribute)
            }
            return ("Field \(tag)", rawValue, .attribute)
        }
    }

    private static func extractGluedSubfileFirstElement(
        from headerLine: String,
        subfileTypeOut: inout String,
        record: (String, String) -> Void
    ) {
        let pattern = #"(?:DL|ID|EN)\d{8}(?:[A-Z0-9]{2}\d{8})*(DL|ID|EN)([A-Z]{3})(.*)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: headerLine, range: NSRange(headerLine.startIndex..., in: headerLine)),
              match.numberOfRanges == 4,
              let subRange = Range(match.range(at: 1), in: headerLine),
              let tagRange = Range(match.range(at: 2), in: headerLine),
              let valRange = Range(match.range(at: 3), in: headerLine) else {
            return
        }
        subfileTypeOut = String(headerLine[subRange])
        let tag = String(headerLine[tagRange])
        let val = String(headerLine[valRange])
        if knownCoreAAMVATags.contains(tag) {
            record(tag, val)
        }
    }

    private static func parseDate(_ raw: String, country: String?) -> (isoString: String, components: DateComponents)? {
        let digits = raw.filter(\.isWholeNumber)
        guard digits.count == 8 else { return nil }

        let p4 = Int(digits.prefix(4)) ?? 0
        let mFromYYYY = Int(digits.dropFirst(4).prefix(2)) ?? 0
        let dFromYYYY = Int(digits.suffix(2)) ?? 0

        let mFromMMDD = Int(digits.prefix(2)) ?? 0
        let dFromMMDD = Int(digits.dropFirst(2).prefix(2)) ?? 0
        let yFromMMDD = Int(digits.suffix(4)) ?? 0

        let isCanada = (country?.uppercased() == "CAN")
        let year: Int
        let month: Int
        let day: Int

        if isCanada, (1900...2100).contains(p4), (1...12).contains(mFromYYYY), (1...31).contains(dFromYYYY) {
            year = p4; month = mFromYYYY; day = dFromYYYY
        } else if (1900...2100).contains(yFromMMDD), (1...12).contains(mFromMMDD), (1...31).contains(dFromMMDD) {
            year = yFromMMDD; month = mFromMMDD; day = dFromMMDD
        } else if (1900...2100).contains(p4), (1...12).contains(mFromYYYY), (1...31).contains(dFromYYYY) {
            year = p4; month = mFromYYYY; day = dFromYYYY
        } else {
            return nil
        }

        let iso = String(format: "%04d-%02d-%02d", year, month, day)
        return (iso, DateComponents(year: year, month: month, day: day))
    }

    private static func computeAgeYears(from dob: DateComponents, now: Date = Date()) -> Int? {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        guard let birthDate = cal.date(from: dob) else { return nil }
        let years = cal.dateComponents([.year], from: birthDate, to: now).year ?? 0
        return (0...130).contains(years) ? years : nil
    }

    private static func isDateExpired(_ exp: DateComponents, now: Date = Date()) -> Bool {
        let cal = Calendar(identifier: .gregorian)
        let today = cal.dateComponents([.year, .month, .day], from: now)
        guard let ey = exp.year, let em = exp.month, let ed = exp.day,
              let ty = today.year, let tm = today.month, let td = today.day else {
            return false
        }
        return (ey, em, ed) < (ty, tm, td)
    }

    private static func formatNameComponent(_ raw: String) -> String {
        let cleaned = raw
            .replacingOccurrences(of: ",", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return "" }
        return cleaned == cleaned.uppercased() ? cleaned.capitalized : cleaned
    }

    private static func formatStreet(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        return trimmed == trimmed.uppercased() ? trimmed.capitalized : trimmed
    }

    private static func formatPostalCode(_ raw: String) -> String {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "-", with: "")
        guard !cleaned.isEmpty else { return "" }
        if cleaned.count == 9, cleaned.allSatisfy(\.isWholeNumber) {
            let zip5 = String(cleaned.prefix(5))
            let plus4 = String(cleaned.suffix(4))
            return plus4 == "0000" ? zip5 : "\(zip5)-\(plus4)"
        }
        if cleaned.count == 6, !cleaned.allSatisfy(\.isWholeNumber) {
            return "\(cleaned.prefix(3)) \(cleaned.suffix(3))".uppercased()
        }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func formatHeight(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        let digits = trimmed.filter(\.isWholeNumber)
        if lower.contains("cm"), let cm = Int(digits), cm > 0 {
            return "\(cm) cm"
        }
        if lower.contains("in"), let totalInches = Int(digits), totalInches > 0 {
            let feet = totalInches / 12
            let rem = totalInches % 12
            return "\(feet)'\(rem)\" (\(totalInches) in)"
        }
        if digits.count == 3, let val = Int(digits) {
            if digits.hasPrefix("0"), val > 0 {
                return "\(val / 12)'\(val % 12)\" (\(val) in)"
            }
            let feet = val / 100
            let inches = val % 100
            if (3...8).contains(feet), (0...11).contains(inches) {
                return "\(feet)'\(inches)\""
            }
        }
        return trimmed
    }

    private static func decodeColor(_ code: String) -> String {
        switch code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "BLK": return "Black"
        case "BLU": return "Blue"
        case "BRO", "BRN": return "Brown"
        case "GRY": return "Gray"
        case "GRN": return "Green"
        case "HAZ": return "Hazel"
        case "MAR": return "Maroon"
        case "PNK": return "Pink"
        case "DIC": return "Dichromatic"
        case "BLD": return "Bald"
        case "BLN": return "Blond"
        case "RED": return "Red / Auburn"
        case "SDY": return "Sandy"
        case "WHI": return "White"
        case "UNK": return "Unknown"
        default: return code
        }
    }

    private static func decodeWeightRange(_ code: String) -> String? {
        switch code.trimmingCharacters(in: .whitespacesAndNewlines) {
        case "0": return "Up to 70 lb (31 kg)"
        case "1": return "71–100 lb (32–45 kg)"
        case "2": return "101–130 lb (46–59 kg)"
        case "3": return "131–160 lb (60–70 kg)"
        case "4": return "161–190 lb (71–86 kg)"
        case "5": return "191–220 lb (87–100 kg)"
        case "6": return "221–250 lb (101–113 kg)"
        case "7": return "251–280 lb (114–127 kg)"
        case "8": return "281–320 lb (128–145 kg)"
        case "9": return "321+ lb (146+ kg)"
        default: return nil
        }
    }

    private static func decodeRaceEthnicity(_ code: String) -> String? {
        switch code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "AI": return "Alaskan or American Indian"
        case "AP": return "Asian or Pacific Islander"
        case "BK": return "Black"
        case "H": return "Hispanic Origin"
        case "O": return "Non-Hispanic"
        case "U": return "Unknown"
        case "W": return "White"
        default: return nil
        }
    }
}
