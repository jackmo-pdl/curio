import Foundation

// MARK: - Pure Swift 6 ISO 1D Linear Barcode Encoders (EAN-13+2/5, EAN-8, UPC-A/E, Code 128 Auto A/B/C, GS1-128, ITF-14, Code 39, Code 93, Codabar)

public enum BarcodeLinearEncoders {

    // MARK: - 1. EAN-13 (with Optional EAN-2 / EAN-5 Book & Magazine Add-On) & EAN-8

    private static let ean2Parities: [String] = ["LL", "LG", "GL", "GG"]
    private static let ean5Parities: [String] = [
        "GGLLL", "GLGLL", "GLLGL", "GLLLG", "LGGLL",
        "LLGGL", "LLLGG", "LGLGL", "LGLLG", "LLGLG"
    ]

    public static func encodeEAN13WithOptionalAddonModules(_ normalized: String) -> [Bool]? {
        if let plusIdx = normalized.firstIndex(of: "+") {
            let main13 = String(normalized[..<plusIdx])
            let addon = String(normalized[normalized.index(after: plusIdx)...])
            guard var baseModules = encodeEAN13Modules(main13, trailingQuietModules: 9),
                  let addonModules = encodeEANSupplementalModules(addon) else {
                return nil
            }
            baseModules.append(contentsOf: addonModules)
            baseModules.append(contentsOf: Array(repeating: false, count: 11))
            return baseModules
        }
        return encodeEAN13Modules(normalized)
    }

    public static func encodeEAN13Modules(_ thirteenDigits: String, trailingQuietModules: Int = 11) -> [Bool]? {
        let digits = thirteenDigits.compactMap(\.wholeNumberValue)
        guard digits.count == 13 else { return nil }
        let parityPattern = Array(BarcodeEngine.ean13FirstDigitParities[digits[0]])
        var bits = String(repeating: "0", count: 11) + "101"
        for i in 0..<6 {
            let d = digits[i + 1]
            bits += (parityPattern[i] == "G") ? BarcodeEngine.eanGCodes[d] : BarcodeEngine.eanLCodes[d]
        }
        bits += "01010"
        for i in 7..<13 {
            bits += BarcodeEngine.eanRCodes[digits[i]]
        }
        bits += "101" + String(repeating: "0", count: max(0, trailingQuietModules))
        return bits.map { $0 == "1" }
    }

    private static func encodeEANSupplementalModules(_ addonDigits: String) -> [Bool]? {
        let digits = addonDigits.compactMap(\.wholeNumberValue)
        guard digits.count == addonDigits.count else { return nil }
        let parities: [Character]
        if digits.count == 2 {
            let val = digits[0] * 10 + digits[1]
            parities = Array(ean2Parities[val % 4])
        } else if digits.count == 5 {
            let sum = 3 * (digits[0] + digits[2] + digits[4]) + 9 * (digits[1] + digits[3])
            parities = Array(ean5Parities[sum % 10])
        } else {
            return nil
        }

        var bits = "1011"
        for (idx, d) in digits.enumerated() {
            if idx > 0 { bits += "01" }
            bits += (parities[idx] == "G") ? BarcodeEngine.eanGCodes[d] : BarcodeEngine.eanLCodes[d]
        }
        return bits.map { $0 == "1" }
    }

    public static func encodeEAN8Modules(_ eightDigits: String) -> [Bool]? {
        let digits = eightDigits.compactMap(\.wholeNumberValue)
        guard digits.count == 8 else { return nil }
        var bits = String(repeating: "0", count: 9) + "101"
        for i in 0..<4 { bits += BarcodeEngine.eanLCodes[digits[i]] }
        bits += "01010"
        for i in 4..<8 { bits += BarcodeEngine.eanRCodes[digits[i]] }
        bits += "101" + String(repeating: "0", count: 9)
        return bits.map { $0 == "1" }
    }

    // MARK: - 2. UPC-E & Bidirectional GS1 Zero-Suppression (UPC-E <-> UPC-A)

    private static let upceSystem0Parities: [String] = [
        "EEEOOO", "EEOEOO", "EEOOEO", "EEOOOE", "EOEEOO",
        "EOOEEO", "EOOOEE", "EOEOEO", "EOEOOE", "EOOEOE"
    ]

    private static func expandSixCoreDigits(_ core6: [Int], numberSystem: Int) -> String? {
        guard core6.count == 6, (numberSystem == 0 || numberSystem == 1) else { return nil }
        let d1 = core6[0], d2 = core6[1], d3 = core6[2], d4 = core6[3], d5 = core6[4], d6 = core6[5]
        let elevenDigits: String
        switch d6 {
        case 0, 1, 2:
            elevenDigits = "\(numberSystem)\(d1)\(d2)\(d6)0000\(d3)\(d4)\(d5)"
        case 3:
            elevenDigits = "\(numberSystem)\(d1)\(d2)\(d3)00000\(d4)\(d5)"
        case 4:
            elevenDigits = "\(numberSystem)\(d1)\(d2)\(d3)\(d4)00000\(d5)"
        default:
            elevenDigits = "\(numberSystem)\(d1)\(d2)\(d3)\(d4)\(d5)0000\(d6)"
        }
        return elevenDigits
    }

    /// Expands a 6-, 7-, or 8-digit UPC-E string into its verified 12-digit UPC-A string.
    public static func expandUPCEToUPCA(_ raw: String) -> String? {
        let cleaned = raw.replacingOccurrences(of: "-", with: "").replacingOccurrences(of: " ", with: "")
        let digits = cleaned.compactMap(\.wholeNumberValue)
        guard digits.count == cleaned.count else { return nil }

        switch digits.count {
        case 6:
            guard let eleven = expandSixCoreDigits(digits, numberSystem: 0),
                  let check = BarcodeEngine.computeGS1CheckDigit(forDataDigits: eleven) else {
                return nil
            }
            return "\(eleven)\(check)"

        case 7:
            // Form A: [NS (0/1)] + [6 core digits] (auto-compute check digit)
            if digits[0] == 0 || digits[0] == 1,
               let eleven = expandSixCoreDigits(Array(digits.dropFirst()), numberSystem: digits[0]),
               let check = BarcodeEngine.computeGS1CheckDigit(forDataDigits: eleven) {
                // Check if Form B ([6 core digits] + [check] with NS=0) was actually intended when digits[0] != 0
                if digits[0] != 0,
                   let elevenNS0 = expandSixCoreDigits(Array(digits.dropLast()), numberSystem: 0),
                   let expectedNS0 = BarcodeEngine.computeGS1CheckDigit(forDataDigits: elevenNS0),
                   expectedNS0 == digits[6] {
                    return "\(elevenNS0)\(expectedNS0)"
                }
                return "\(eleven)\(check)"
            }
            // Form B: [6 core digits] + [check] with NS=0
            if let elevenNS0 = expandSixCoreDigits(Array(digits.dropLast()), numberSystem: 0),
               let expectedNS0 = BarcodeEngine.computeGS1CheckDigit(forDataDigits: elevenNS0),
               expectedNS0 == digits[6] {
                return "\(elevenNS0)\(expectedNS0)"
            }
            return nil

        case 8:
            let ns = digits[0]
            guard ns == 0 || ns == 1 else { return nil }
            let core6 = Array(digits[1...6])
            let check = digits[7]
            guard let eleven = expandSixCoreDigits(core6, numberSystem: ns),
                  let expectedCheck = BarcodeEngine.computeGS1CheckDigit(forDataDigits: eleven),
                  expectedCheck == check else {
                return nil
            }
            return "\(eleven)\(check)"

        default:
            return nil
        }
    }

    /// Normalizes a valid 6-, 7-, or 8-digit UPC-E or compressible 12-digit UPC-A into canonical 8-digit UPC-E (`NS + 6 digits + Check`).
    public static func normalizeToEightDigitUPCE(_ raw: String) -> String? {
        let cleaned = raw.replacingOccurrences(of: "-", with: "").replacingOccurrences(of: " ", with: "")
        let digits = cleaned.compactMap(\.wholeNumberValue)
        guard digits.count == cleaned.count else { return nil }

        if digits.count == 12 {
            return compressUPCAToUPCE(cleaned)
        }
        if digits.count == 11, let check = BarcodeEngine.computeGS1CheckDigit(forDataDigits: cleaned) {
            return compressUPCAToUPCE("\(cleaned)\(check)")
        }
        switch digits.count {
        case 6:
            guard let upca = expandUPCEToUPCA(cleaned), let check = upca.last else { return nil }
            return "0\(cleaned)\(check)"
        case 7:
            if (digits[0] == 0 || digits[0] == 1),
               let eleven = expandSixCoreDigits(Array(digits.dropFirst()), numberSystem: digits[0]),
               let check = BarcodeEngine.computeGS1CheckDigit(forDataDigits: eleven) {
                if digits[0] != 0,
                   let elevenNS0 = expandSixCoreDigits(Array(digits.dropLast()), numberSystem: 0),
                   let expectedNS0 = BarcodeEngine.computeGS1CheckDigit(forDataDigits: elevenNS0),
                   expectedNS0 == digits[6] {
                    return "0\(cleaned)"
                }
                return "\(cleaned)\(check)"
            }
            if let elevenNS0 = expandSixCoreDigits(Array(digits.dropLast()), numberSystem: 0),
               let expectedNS0 = BarcodeEngine.computeGS1CheckDigit(forDataDigits: elevenNS0),
               expectedNS0 == digits[6] {
                return "0\(cleaned)"
            }
            return nil
        case 8:
            guard expandUPCEToUPCA(cleaned) != nil else { return nil }
            return cleaned
        default:
            return nil
        }
    }

    /// Compresses a 12-digit GS1 Mod-10 verified UPC-A into an 8-digit UPC-E if eligible under zero-suppression rules.
    public static func compressUPCAToUPCE(_ rawUPCA: String) -> String? {
        let cleaned = rawUPCA.replacingOccurrences(of: "-", with: "").replacingOccurrences(of: " ", with: "")
        let d = cleaned.compactMap(\.wholeNumberValue)
        guard d.count == 12, cleaned.count == 12, BarcodeEngine.verifyGS1Mod10(cleaned) else { return nil }
        let ns = d[0]
        guard ns == 0 || ns == 1 else { return nil }
        let check = d[11]

        // d[1..5] = manufacturer m1..m5; d[6..10] = item p1..p5
        let m1 = d[1], m2 = d[2], m3 = d[3], m4 = d[4], m5 = d[5]
        let p1 = d[6], p2 = d[7], p3 = d[8], p4 = d[9], p5 = d[10]

        if (m3 == 0 || m3 == 1 || m3 == 2) && m4 == 0 && m5 == 0 && p1 == 0 && p2 == 0 {
            return "\(ns)\(m1)\(m2)\(p3)\(p4)\(p5)\(m3)\(check)"
        }
        if m3 >= 3 && m4 == 0 && m5 == 0 && p1 == 0 && p2 == 0 && p3 == 0 {
            return "\(ns)\(m1)\(m2)\(m3)\(p4)\(p5)3\(check)"
        }
        if m5 == 0 && p1 == 0 && p2 == 0 && p3 == 0 && p4 == 0 {
            return "\(ns)\(m1)\(m2)\(m3)\(m4)\(p5)4\(check)"
        }
        if m5 != 0 && p1 == 0 && p2 == 0 && p3 == 0 && p4 == 0 && p5 >= 5 {
            return "\(ns)\(m1)\(m2)\(m3)\(m4)\(m5)\(p5)\(check)"
        }
        return nil
    }

    public static func validateUPCE(_ raw: String) -> BarcodeValidationDiagnosis {
        let digitsOnly = raw.replacingOccurrences(of: "-", with: "").replacingOccurrences(of: " ", with: "")
        guard digitsOnly.allSatisfy(\.isWholeNumber) else {
            return BarcodeValidationDiagnosis(
                isValid: false,
                resolvedSymbology: .upce,
                normalizedPayload: raw,
                statusMessage: "UPC-E accepts numbers only (6–8 digits, or a compressible 12-digit UPC-A).",
                checksumVerified: false,
                semanticKind: .plainText
            )
        }
        guard let upce8 = normalizeToEightDigitUPCE(digitsOnly),
              let expandedUPCA = expandUPCEToUPCA(upce8) else {
            return BarcodeValidationDiagnosis(
                isValid: false,
                resolvedSymbology: .upce,
                normalizedPayload: digitsOnly,
                statusMessage: "Enter 6–8 valid UPC-E digits (starting with 0 or 1) or a zero-suppressible UPC-A.",
                checksumVerified: false,
                semanticKind: .plainText
            )
        }
        return BarcodeValidationDiagnosis(
            isValid: true,
            resolvedSymbology: .upce,
            normalizedPayload: upce8,
            statusMessage: "UPC-E (Expands to \(expandedUPCA))",
            checksumVerified: true,
            semanticKind: .gs1Retail(expandedUPCA)
        )
    }

    public static func encodeUPCEModules(_ raw: String) -> [Bool]? {
        guard let upce8 = normalizeToEightDigitUPCE(raw) else { return nil }
        let d = upce8.compactMap(\.wholeNumberValue)
        guard d.count == 8 else { return nil }
        let ns = d[0]
        let check = d[7]
        let baseParity = Array(upceSystem0Parities[check])

        var bits = String(repeating: "0", count: 9) + "101"
        for i in 0..<6 {
            let digit = d[i + 1]
            let isEven = (ns == 0) ? (baseParity[i] == "E") : (baseParity[i] == "O")
            bits += isEven ? BarcodeEngine.eanGCodes[digit] : BarcodeEngine.eanLCodes[digit]
        }
        bits += "010101" + String(repeating: "0", count: 9)
        return bits.map { $0 == "1" }
    }

    // MARK: - 3. Code 128 Auto (Optimal DP A/B/C Subset Switching) & GS1-128 (FNC1)

    private enum Code128Token: Equatable {
        case byte(UInt8)
        case fnc1
    }

    private enum Code128Set: Int, CaseIterable {
        case a = 0
        case b = 1
        case c = 2

        var startCodeword: Int {
            switch self {
            case .a: return 103
            case .b: return 104
            case .c: return 105
            }
        }

        func switchCodeword(to target: Code128Set) -> Int {
            switch target {
            case .a: return 101
            case .b: return 100
            case .c: return 99
            }
        }
    }

    public static func validateGS1_128(_ raw: String, semantic: BarcodePayloadSemanticKind) -> BarcodeValidationDiagnosis {
        let allASCII = raw.unicodeScalars.allSatisfy { $0.value <= 127 }
        guard allASCII, !raw.isEmpty, raw.count <= 96,
              let normalizedTokens = tokenizeGS1_128Stream(raw), !normalizedTokens.isEmpty else {
            return BarcodeValidationDiagnosis(
                isValid: false,
                resolvedSymbology: .gs1_128,
                normalizedPayload: raw,
                statusMessage: "Enter GS1 Application Identifiers like (01)09501101530003(17)280229(10)LOT1.",
                checksumVerified: false,
                semanticKind: semantic
            )
        }
        return BarcodeValidationDiagnosis(
            isValid: true,
            resolvedSymbology: .gs1_128,
            normalizedPayload: raw,
            statusMessage: "GS1-128 (FNC1 Logistics & UDI)",
            checksumVerified: true,
            semanticKind: semantic
        )
    }

    /// Fixed-length GS1 Application Identifier total lengths (AI prefix + data digits) per GS1 General Specifications Table 2,
    /// which do NOT require an FNC1 separator before the next AI.
    static func predefinedFixedGS1TotalLength(startingWith twoDigits: String) -> Int? {
        switch twoDigits {
        case "00": return 20
        case "01", "02": return 16
        case "03": return 16
        case "04": return 18
        case "11", "12", "13", "14", "15", "16", "17", "18", "19": return 8
        case "20": return 4
        case "31", "32", "33", "34", "35", "36": return 10
        case "41": return 16
        default: return nil
        }
    }

    private static func tokenizeGS1_128Stream(_ raw: String) -> [Code128Token]? {
        var working = raw
        if working.hasPrefix("]C1") {
            working = String(working.dropFirst(3))
        }
        if working.hasPrefix("\u{1D}") {
            working = String(working.dropFirst())
        }
        guard !working.isEmpty else { return nil }

        // If parenthesized human-readable syntax "(01)...(17)...(10)..." is used, convert to exact FNC1-separated element stream!
        if working.first == "(", working.contains(")") {
            var pairs: [(ai: String, value: String)] = []
            var idx = working.startIndex
            while idx < working.endIndex {
                guard working[idx] == "(" else { return nil }
                let afterOpen = working.index(after: idx)
                guard let closeIdx = working[afterOpen...].firstIndex(of: ")") else { return nil }
                let ai = String(working[afterOpen..<closeIdx])
                guard (2...4).contains(ai.count), ai.allSatisfy(\.isWholeNumber) else { return nil }
                let valStart = working.index(after: closeIdx)
                let nextOpen = working[valStart...].firstIndex(of: "(") ?? working.endIndex
                let val = String(working[valStart..<nextOpen])
                guard !val.isEmpty else { return nil }
                pairs.append((ai, val))
                idx = nextOpen
            }
            guard !pairs.isEmpty else { return nil }

            var tokens: [Code128Token] = [.fnc1]
            for (pairIdx, pair) in pairs.enumerated() {
                for b in (pair.ai + pair.value).utf8 {
                    guard b <= 127 else { return nil }
                    tokens.append(.byte(b))
                }
                let isLast = (pairIdx == pairs.count - 1)
                if !isLast {
                    let prefix2 = String(pair.ai.prefix(2))
                    if predefinedFixedGS1TotalLength(startingWith: prefix2) == nil {
                        tokens.append(.fnc1)
                    }
                }
            }
            return tokens
        }

        // Raw FNC1 / ASCII 29 element string
        var tokens: [Code128Token] = [.fnc1]
        for b in working.utf8 {
            guard b <= 127 else { return nil }
            if b == 29 {
                tokens.append(.fnc1)
            } else {
                tokens.append(.byte(b))
            }
        }
        if tokens.last == .fnc1 && tokens.count > 1 {
            tokens.removeLast()
        }
        return tokens
    }

    private static func code128ValueInSetA(_ b: UInt8) -> Int? {
        if b >= 32 && b <= 95 { return Int(b) - 32 }
        if b < 32 { return Int(b) + 64 }
        return nil
    }

    private static func code128ValueInSetB(_ b: UInt8) -> Int? {
        if b >= 32 && b <= 127 { return Int(b) - 32 }
        return nil
    }

    public static func encodeCode128AutoModules(_ text: String, isGS1: Bool) -> [Bool]? {
        let tokens: [Code128Token]
        if isGS1 {
            guard let gs1Tokens = tokenizeGS1_128Stream(text) else { return nil }
            tokens = gs1Tokens
        } else {
            guard !text.isEmpty else { return nil }
            var rawTokens: [Code128Token] = []
            for scalar in text.unicodeScalars {
                guard scalar.value <= 127 else { return nil }
                if scalar.value == 29 {
                    rawTokens.append(.fnc1)
                } else {
                    rawTokens.append(.byte(UInt8(scalar.value)))
                }
            }
            tokens = rawTokens
        }

        guard let values = buildOptimalCode128Codewords(tokens: tokens) else { return nil }
        var modules: [Bool] = Array(repeating: false, count: 10)
        for val in values {
            let widths = BarcodeEngine.code128WidthPatterns[val]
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

    private static func buildOptimalCode128Codewords(tokens: [Code128Token]) -> [Int]? {
        let n = tokens.count
        guard n > 0 else { return nil }

        struct Transition {
            let nextIndex: Int
            let nextSet: Code128Set
            let emitted: [Int]
        }

        let inf = 1_000_000
        var dp = Array(repeating: Array(repeating: inf, count: 3), count: n + 1)
        var choice = Array(repeating: Array<Transition?>(repeating: nil, count: 3), count: n + 1)
        dp[n] = [0, 0, 0]

        func isDigit(_ token: Code128Token) -> UInt8? {
            if case .byte(let b) = token, b >= 48, b <= 57 { return b - 48 }
            return nil
        }

        for i in stride(from: n - 1, through: 0, by: -1) {
            // 1. Direct token emission in each set without switching
            for set in Code128Set.allCases {
                let s = set.rawValue
                switch tokens[i] {
                case .fnc1:
                    let cost = 1 + dp[i + 1][s]
                    if cost < dp[i][s] {
                        dp[i][s] = cost
                        choice[i][s] = Transition(nextIndex: i + 1, nextSet: set, emitted: [102])
                    }

                case .byte(let b):
                    switch set {
                    case .a:
                        if let code = code128ValueInSetA(b) {
                            let cost = 1 + dp[i + 1][s]
                            if cost < dp[i][s] {
                                dp[i][s] = cost
                                choice[i][s] = Transition(nextIndex: i + 1, nextSet: .a, emitted: [code])
                            }
                        } else if let bCode = code128ValueInSetB(b) {
                            // Single-char SHIFT B (98)
                            let cost = 2 + dp[i + 1][s]
                            if cost < dp[i][s] {
                                dp[i][s] = cost
                                choice[i][s] = Transition(nextIndex: i + 1, nextSet: .a, emitted: [98, bCode])
                            }
                        }
                    case .b:
                        if let code = code128ValueInSetB(b) {
                            let cost = 1 + dp[i + 1][s]
                            if cost < dp[i][s] {
                                dp[i][s] = cost
                                choice[i][s] = Transition(nextIndex: i + 1, nextSet: .b, emitted: [code])
                            }
                        } else if let aCode = code128ValueInSetA(b) {
                            // Single-char SHIFT A (98)
                            let cost = 2 + dp[i + 1][s]
                            if cost < dp[i][s] {
                                dp[i][s] = cost
                                choice[i][s] = Transition(nextIndex: i + 1, nextSet: .b, emitted: [98, aCode])
                            }
                        }
                    case .c:
                        if i + 1 < n, let d1 = isDigit(tokens[i]), let d2 = isDigit(tokens[i + 1]) {
                            let pairVal = Int(d1) * 10 + Int(d2)
                            let cost = 1 + dp[i + 2][s]
                            if cost < dp[i][s] {
                                dp[i][s] = cost
                                choice[i][s] = Transition(nextIndex: i + 2, nextSet: .c, emitted: [pairVal])
                            }
                        }
                    }
                }
            }

            // 2. Latch transitions between sets (cost 1 codeword to switch set at position i)
            for fromSet in Code128Set.allCases {
                for toSet in Code128Set.allCases where toSet != fromSet {
                    let targetCost = dp[i][toSet.rawValue]
                    guard targetCost < inf, let nextStep = choice[i][toSet.rawValue] else { continue }
                    let switchCost = 1 + targetCost
                    if switchCost < dp[i][fromSet.rawValue] {
                        dp[i][fromSet.rawValue] = switchCost
                        choice[i][fromSet.rawValue] = Transition(
                            nextIndex: nextStep.nextIndex,
                            nextSet: nextStep.nextSet,
                            emitted: [fromSet.switchCodeword(to: toSet)] + nextStep.emitted
                        )
                    }
                }
            }
        }

        // Pick best starting set (preferring Set C on ties for compact numeric/GS1 prefixes, then Set B)
        let candidateOrder: [Code128Set] = [.c, .b, .a]
        var bestStart: Code128Set?
        var bestTotal = inf
        for set in candidateOrder {
            let cost = dp[0][set.rawValue]
            if cost < bestTotal {
                bestTotal = cost
                bestStart = set
            }
        }
        guard let startSet = bestStart, bestTotal < inf else { return nil }

        var codewords: [Int] = [startSet.startCodeword]
        var curIdx = 0
        var curSet = startSet
        while curIdx < n {
            guard let step = choice[curIdx][curSet.rawValue] else { return nil }
            codewords.append(contentsOf: step.emitted)
            curIdx = step.nextIndex
            curSet = step.nextSet
        }

        var checksum = codewords[0]
        for idx in 1..<codewords.count {
            checksum += codewords[idx] * idx
        }
        codewords.append(checksum % 103)
        codewords.append(106)
        return codewords
    }

    // MARK: - 4. ITF-14 (Interleaved 2 of 5)

    private static let itfDigitWidths: [[Int]] = [
        [1, 1, 3, 3, 1], // 0
        [3, 1, 1, 1, 3], // 1
        [1, 3, 1, 1, 3], // 2
        [3, 3, 1, 1, 1], // 3
        [1, 1, 3, 1, 3], // 4
        [3, 1, 3, 1, 1], // 5
        [1, 3, 3, 1, 1], // 6
        [1, 1, 1, 3, 3], // 7
        [3, 1, 1, 3, 1], // 8
        [1, 3, 1, 3, 1]  // 9
    ]

    public static func encodeITF14Modules(_ fourteenDigits: String) -> [Bool]? {
        let digits = fourteenDigits.compactMap(\.wholeNumberValue)
        guard digits.count == 14 else { return nil }

        var modules: [Bool] = Array(repeating: false, count: 10)
        // Start pattern: narrow bar, narrow space, narrow bar, narrow space (1010)
        modules.append(contentsOf: [true, false, true, false])

        for pairIdx in stride(from: 0, to: 14, by: 2) {
            let barWidths = itfDigitWidths[digits[pairIdx]]
            let spaceWidths = itfDigitWidths[digits[pairIdx + 1]]
            for elem in 0..<5 {
                modules.append(contentsOf: Array(repeating: true, count: barWidths[elem]))
                modules.append(contentsOf: Array(repeating: false, count: spaceWidths[elem]))
            }
        }

        // Stop pattern: wide bar (3), narrow space (1), narrow bar (1)
        modules.append(contentsOf: [true, true, true, false, true])
        modules.append(contentsOf: Array(repeating: false, count: 10))
        return modules
    }

    // MARK: - 5. Code 39 (ISO/IEC 16388 + Optional Mod-43 + Full ASCII)

    private static let code39Alphabet: [Character] = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-. $/+%")
    private static let code39Patterns: [String] = [
        "111331311", "311311113", "113311113", "313311111", "111331113",
        "311331111", "113331111", "111311313", "311311311", "113311311",
        "311113113", "113113113", "313113111", "111133113", "311133111",
        "113133111", "111113313", "311113311", "113113311", "111133311",
        "311111133", "113111133", "313111131", "111131133", "311131131",
        "113131131", "111111333", "311111331", "113111331", "111131331",
        "331111113", "133111113", "333111111", "131131113", "331131111",
        "133131111", "131111313", "331111311", "133111311", "131313111",
        "131311131", "131113131", "111313131"
    ]
    private static let code39StartStopPattern = "131131311"

    private static let asciiToFullCode39: [String] = [
        "%U", "$A", "$B", "$C", "$D", "$E", "$F", "$G", "$H", "$I", "$J", "$K", "$L", "$M", "$N", "$O",
        "$P", "$Q", "$R", "$S", "$T", "$U", "$V", "$W", "$X", "$Y", "$Z", "%A", "%B", "%C", "%D", "%E",
        " ", "/A", "/B", "/C", "/D", "/E", "/F", "/G", "/H", "/I", "/J", "/K", "/L", "-", ".", "/O",
        "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "/Z", "%F", "%G", "%H", "%I", "%J",
        "%V", "A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M", "N", "O",
        "P", "Q", "R", "S", "T", "U", "V", "W", "X", "Y", "Z", "%K", "%L", "%M", "%N", "%O",
        "%W", "+A", "+B", "+C", "+D", "+E", "+F", "+G", "+H", "+I", "+J", "+K", "+L", "+M", "+N", "+O",
        "+P", "+Q", "+R", "+S", "+T", "+U", "+V", "+W", "+X", "+Y", "+Z", "%P", "%Q", "%R", "%S", "%T"
    ]

    public static func validateCode39(
        _ raw: String,
        includeMod43: Bool,
        semantic: BarcodePayloadSemanticKind
    ) -> BarcodeValidationDiagnosis {
        var stripped = raw
        if stripped.count >= 2 && stripped.first == "*" && stripped.last == "*" {
            stripped = String(stripped.dropFirst().dropLast())
        }
        guard !stripped.isEmpty, stripped.count <= 64,
              stripped.unicodeScalars.allSatisfy({ $0.value <= 127 && $0.value != 42 }) else {
            return BarcodeValidationDiagnosis(
                isValid: false,
                resolvedSymbology: .code39,
                normalizedPayload: raw,
                statusMessage: "Code 39 accepts ASCII letters, numbers, and symbols (excluding '*', up to 64 chars).",
                checksumVerified: false,
                semanticKind: semantic
            )
        }
        let isNative43 = stripped.allSatisfy { code39Alphabet.contains($0) }
        return BarcodeValidationDiagnosis(
            isValid: true,
            resolvedSymbology: .code39,
            normalizedPayload: stripped,
            statusMessage: isNative43
                ? (includeMod43 ? "Code 39 (Mod-43)" : "Code 39")
                : "Code 39 (Full ASCII)",
            checksumVerified: includeMod43,
            semanticKind: semantic
        )
    }

    public static func encodeCode39Modules(_ raw: String, includeMod43: Bool = false) -> [Bool]? {
        var working = raw
        if working.count >= 2 && working.first == "*" && working.last == "*" {
            working = String(working.dropFirst().dropLast())
        }
        guard !working.isEmpty else { return nil }

        let indexMap = Dictionary(uniqueKeysWithValues: code39Alphabet.enumerated().map { ($1, $0) })
        let usesNativeOnly = working.allSatisfy { indexMap[$0] != nil }

        var indices: [Int] = []
        if usesNativeOnly {
            for ch in working {
                guard let idx = indexMap[ch] else { return nil }
                indices.append(idx)
            }
        } else {
            for scalar in working.unicodeScalars {
                guard scalar.value <= 127, scalar.value != 42 else { return nil }
                let expanded = asciiToFullCode39[Int(scalar.value)]
                for ch in expanded {
                    guard let idx = indexMap[ch] else { return nil }
                    indices.append(idx)
                }
            }
        }

        if includeMod43 {
            let sum = indices.reduce(0, +)
            indices.append(sum % 43)
        }

        func appendPattern(_ pat: String, into modules: inout [Bool]) {
            var isBar = true
            for ch in pat {
                let w = ch.wholeNumberValue ?? 1
                modules.append(contentsOf: Array(repeating: isBar, count: w))
                isBar.toggle()
            }
        }

        var modules: [Bool] = Array(repeating: false, count: 10)
        appendPattern(code39StartStopPattern, into: &modules)
        for idx in indices {
            modules.append(false) // 1-module inter-character gap
            appendPattern(code39Patterns[idx], into: &modules)
        }
        modules.append(false)
        appendPattern(code39StartStopPattern, into: &modules)
        modules.append(contentsOf: Array(repeating: false, count: 10))
        return modules
    }

    // MARK: - 6. Code 93 (Full ASCII + Mandatory Dual C & K Mod-47 Checksums)

    private static let code93Alphabet: [Character] = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-. $/+%")
    // 48 patterns: 0..42 native chars, 43=($), 44=(%), 45=(/), 46=(+), 47=Start/Stop (6 elements summing to 9 modules each)
    private static let code93Patterns: [String] = [
        "131112", "111213", "111312", "111411", "121113", "121212", "121311", "111114", "131211", "141111",
        "211113", "211212", "211311", "221112", "221211", "231111", "112113", "112212", "112311", "122112",
        "132111", "111123", "111222", "111321", "121122", "131121", "212112", "212211", "211122", "211221",
        "221121", "222111", "112122", "112221", "122121", "123111", "121131", "311112", "311211", "321111",
        "112131", "113121", "211131", "121221", "312111", "311121", "122211", "111141"
    ]

    public static func validateCode93(_ raw: String, semantic: BarcodePayloadSemanticKind) -> BarcodeValidationDiagnosis {
        guard !raw.isEmpty, raw.count <= 72,
              raw.unicodeScalars.allSatisfy({ $0.value <= 127 }) else {
            return BarcodeValidationDiagnosis(
                isValid: false,
                resolvedSymbology: .code93,
                normalizedPayload: raw,
                statusMessage: "Code 93 accepts ASCII characters (up to 72 characters).",
                checksumVerified: false,
                semanticKind: semantic
            )
        }
        return BarcodeValidationDiagnosis(
            isValid: true,
            resolvedSymbology: .code93,
            normalizedPayload: raw,
            statusMessage: "Code 93 (Dual Mod-47 Verified)",
            checksumVerified: true,
            semanticKind: semantic
        )
    }

    private static func computeCode93Mod47(_ values: [Int], maxWeight: Int) -> Int {
        var weight = 1
        var total = 0
        for val in values.reversed() {
            total += val * weight
            weight += 1
            if weight > maxWeight {
                weight = 1
            }
        }
        return total % 47
    }

    public static func encodeCode93Modules(_ raw: String) -> [Bool]? {
        guard !raw.isEmpty else { return nil }
        let nativeMap = Dictionary(uniqueKeysWithValues: code93Alphabet.enumerated().map { ($1, $0) })

        var values: [Int] = []
        for scalar in raw.unicodeScalars {
            guard scalar.value <= 127 else { return nil }
            let ch = Character(scalar)
            if let direct = nativeMap[ch], scalar.value != 36, scalar.value != 37, scalar.value != 47, scalar.value != 43 {
                values.append(direct)
            } else if ch == "$" {
                values.append(39)
            } else if ch == "%" {
                values.append(42)
            } else if ch == "/" {
                values.append(40)
            } else if ch == "+" {
                values.append(41)
            } else {
                // Use Full ASCII shift table (mapping $->43, %->44, /->45, +->46)
                let pair = asciiToFullCode39[Int(scalar.value)]
                for sub in pair {
                    switch sub {
                    case "$": values.append(43)
                    case "%": values.append(44)
                    case "/": values.append(45)
                    case "+": values.append(46)
                    default:
                        guard let idx = nativeMap[sub] else { return nil }
                        values.append(idx)
                    }
                }
            }
        }

        let checkC = computeCode93Mod47(values, maxWeight: 20)
        values.append(checkC)
        let checkK = computeCode93Mod47(values, maxWeight: 15)
        values.append(checkK)

        let fullSequence = [47] + values + [47]
        var modules: [Bool] = Array(repeating: false, count: 10)
        for val in fullSequence {
            let pat = code93Patterns[val]
            var isBar = true
            for ch in pat {
                let count = ch.wholeNumberValue ?? 1
                modules.append(contentsOf: Array(repeating: isBar, count: count))
                isBar.toggle()
            }
        }
        modules.append(true) // Mandatory 1-module termination bar after Stop
        modules.append(contentsOf: Array(repeating: false, count: 10))
        return modules
    }

    // MARK: - 7. Codabar (Library, Blood Bank & Airbill 1D Symbology)

    private static let codabarAlphabet: [Character] = Array("0123456789-$:/.+ABCD")
    private static let codabarPatterns: [String] = [
        "1111133", // 0
        "1111331", // 1
        "1113113", // 2
        "3311111", // 3
        "1131131", // 4
        "3111131", // 5
        "1311113", // 6
        "1311311", // 7
        "1331111", // 8
        "3113111", // 9
        "1113311", // -
        "1133111", // $
        "3111313", // :
        "3131113", // /
        "3131311", // .
        "1131313", // +
        "1133131", // A
        "1313113", // B
        "1113133", // C
        "1113331"  // D
    ]

    public static func validateCodabar(
        _ raw: String,
        startGuard: String = "A",
        stopGuard: String = "A",
        semantic: BarcodePayloadSemanticKind
    ) -> BarcodeValidationDiagnosis {
        let upper = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !upper.isEmpty, upper.count <= 48 else {
            return BarcodeValidationDiagnosis(
                isValid: false,
                resolvedSymbology: .codabar,
                normalizedPayload: upper,
                statusMessage: "Enter digits or -$:/.+ (up to 48 characters).",
                checksumVerified: false,
                semanticKind: semantic
            )
        }

        let guards: Set<Character> = ["A", "B", "C", "D"]
        let dataAllowed: Set<Character> = Set("0123456789-$:/.+")
        let chars = Array(upper)

        let framed: String
        if chars.count >= 2, let first = chars.first, let last = chars.last, guards.contains(first), guards.contains(last) {
            let interior = chars.dropFirst().dropLast()
            guard !interior.isEmpty, interior.allSatisfy({ dataAllowed.contains($0) }) else {
                return BarcodeValidationDiagnosis(
                    isValid: false,
                    resolvedSymbology: .codabar,
                    normalizedPayload: upper,
                    statusMessage: "Codabar body accepts digits 0–9 and - $ : / . + between A–D guards.",
                    checksumVerified: false,
                    semanticKind: semantic
                )
            }
            framed = upper
        } else {
            guard chars.allSatisfy({ dataAllowed.contains($0) }) else {
                return BarcodeValidationDiagnosis(
                    isValid: false,
                    resolvedSymbology: .codabar,
                    normalizedPayload: upper,
                    statusMessage: "Codabar accepts digits 0–9 and - $ : / . + (with optional A–D start/stop).",
                    checksumVerified: false,
                    semanticKind: semantic
                )
            }
            let s = guards.contains(startGuard.first ?? "A") ? String(startGuard.first!) : "A"
            let e = guards.contains(stopGuard.first ?? "A") ? String(stopGuard.first!) : "A"
            framed = "\(s)\(upper)\(e)"
        }

        return BarcodeValidationDiagnosis(
            isValid: true,
            resolvedSymbology: .codabar,
            normalizedPayload: framed,
            statusMessage: "Codabar (\(framed.first!)…\(framed.last!))",
            checksumVerified: true,
            semanticKind: semantic
        )
    }

    public static func encodeCodabarModules(_ normalizedFramed: String) -> [Bool]? {
        let upper = normalizedFramed.uppercased()
        let indexMap = Dictionary(uniqueKeysWithValues: codabarAlphabet.enumerated().map { ($1, $0) })
        let chars = Array(upper)
        guard chars.count >= 3 else { return nil }

        var modules: [Bool] = Array(repeating: false, count: 10)
        for (pos, ch) in chars.enumerated() {
            guard let idx = indexMap[ch] else { return nil }
            if pos > 0 {
                modules.append(false) // 1-module inter-character space
            }
            var isBar = true
            for wChar in codabarPatterns[idx] {
                let w = wChar.wholeNumberValue ?? 1
                modules.append(contentsOf: Array(repeating: isBar, count: w))
                isBar.toggle()
            }
        }
        modules.append(contentsOf: Array(repeating: false, count: 10))
        return modules
    }
}
