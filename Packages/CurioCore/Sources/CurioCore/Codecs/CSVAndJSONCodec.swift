import Compression
import CryptoKit
import Foundation

public enum CurioCodecError: LocalizedError, CustomLocalizedStringResourceConvertible, Sendable {
    case payloadTooLarge(Int)
    case invalidUTF8Encoding
    case emptyTable

    public var localizedStringResource: LocalizedStringResource {
        switch self {
        case .payloadTooLarge(let maxBytes):
            return "Import file exceeds \(maxBytes / (1024 * 1024)) MB safety limit."
        case .invalidUTF8Encoding:
            return "File text encoding is not valid UTF-8."
        case .emptyTable:
            return "Spreadsheet input contains no header or rows."
        }
    }

    public var errorDescription: String? {
        switch self {
        case .payloadTooLarge(let maxBytes):
            return "Import file exceeds \(maxBytes / (1024 * 1024)) MB safety limit."
        case .invalidUTF8Encoding:
            return "File text encoding is not valid UTF-8."
        case .emptyTable:
            return "CSV file contains no header or rows."
        }
    }
}

/// Hardened RFC-4180 CSV & Lossless JSON Workspace Codec with CSV Formula-Injection protection.
public enum CSVAndJSONCodec {
    public static let maxImportBytes = 25 * 1024 * 1024
    public static let maxArchiveBytes = 250 * 1024 * 1024
    public static let maxArchiveJSONBytes = 512 * 1024 * 1024
    public static let maxImportRows = 100_000
    public static let minArchivePBKDF2Iterations: UInt32 = 10_000
    public static let maxArchivePBKDF2Iterations: UInt32 = 2_000_000

    public static let formulaTriggerScalars: Set<UnicodeScalar> = [
        "=", "+", "-", "@", "\t", "\r", "\n",
        "\u{FF1D}", "\u{FF0B}", "\u{FF0D}", "\u{FF20}"
    ]

    // MARK: - CSV Formula Injection Neutralization

    /// Neutralizes spreadsheet formula execution (`=`, `+`, `-`, `@`, `\t`, `\r`, `\n`, fullwidth triggers) when opened in Excel / Numbers / Sheets.
    /// Finite plain ASCII decimal/scientific literals like `-42.5` or `+12` are preserved safely, whereas `+inf`, `-nan`, `+0x...`,
    /// leading control characters (`\r\n`, `\t`), and formula triggers are prefixed with `'`.
    public static func neutralizeFormulaInjection(_ cell: String) -> String {
        guard !cell.isEmpty else { return cell }
        if let rawFirst = cell.unicodeScalars.first,
           (rawFirst == "\t" || rawFirst == "\r" || rawFirst == "\n") {
            return "'" + cell
        }
        let strippedScalars = cell.unicodeScalars.drop { scalar in
            CharacterSet.whitespacesAndNewlines.contains(scalar) || scalar == "\u{FEFF}"
        }
        guard let firstTrigger = strippedScalars.first,
              formulaTriggerScalars.contains(firstTrigger) else {
            return cell
        }
        if firstTrigger == "-" || firstTrigger == "+" {
            let candidate = String(strippedScalars).trimmingCharacters(in: .whitespacesAndNewlines)
            if isSafeSignedNumericLiteral(candidate) {
                return cell
            }
        }
        return "'" + cell
    }

    private static func isSafeSignedNumericLiteral(_ s: String) -> Bool {
        guard s.count >= 2 else { return false }
        let chars = Array(s)
        guard chars[0] == "+" || chars[0] == "-" else { return false }
        var i = 1
        var sawDigit = false
        var sawDot = false
        while i < chars.count {
            let ch = chars[i]
            if ch >= "0" && ch <= "9" {
                sawDigit = true
                i += 1
            } else if ch == "." && !sawDot {
                sawDot = true
                i += 1
            } else if (ch == "e" || ch == "E") && sawDigit {
                i += 1
                if i < chars.count && (chars[i] == "+" || chars[i] == "-") {
                    i += 1
                }
                var sawExpDigit = false
                while i < chars.count {
                    let ech = chars[i]
                    guard ech >= "0" && ech <= "9" else { return false }
                    sawExpDigit = true
                    i += 1
                }
                guard sawExpDigit, let val = Double(s), val.isFinite else { return false }
                return true
            } else {
                return false
            }
        }
        guard sawDigit, let val = Double(s), val.isFinite else { return false }
        return true
    }

    public static func escapeCSVField(_ raw: String, neutralizeFormulas: Bool = true) -> String {
        let safe = neutralizeFormulas ? neutralizeFormulaInjection(raw) : raw
        let needsQuotes = safe.contains(",") || safe.contains("\"") || safe.contains("\n") || safe.contains("\r")
        guard needsQuotes else { return safe }
        let doubled = safe.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(doubled)\""
    }

    // MARK: - CSV Export

    public static func exportCSV(
        collection: CollectionSchema,
        fields: [FieldDefinition],
        documents: [DocumentRecord],
        context: FormulaEvaluationContext,
        neutralizeFormulas: Bool = true
    ) -> String {
        let exportableFields = fields
            .sorted { $0.sortOrder < $1.sortOrder }
            .filter { field in
                if field.kind == .secret { return false }
                if field.kind == .group && field.configuration.groupItemKind == .secret { return false }
                return true
            } // Never export encrypted passwords into plaintext CSV!

        var lines: [String] = []
        let header = exportableFields.map { escapeCSVField($0.name, neutralizeFormulas: neutralizeFormulas) }.joined(separator: ",")
        lines.append(header)

        for doc in documents {
            let cells: [String] = exportableFields.map { field in
                let rawString = SpreadsheetBridgeCodec.formattedCellString(field: field, doc: doc, context: context)
                return escapeCSVField(rawString, neutralizeFormulas: neutralizeFormulas)
            }
            lines.append(cells.joined(separator: ","))
        }

        return lines.joined(separator: "\r\n")
    }

    // MARK: - Multi-Encoding Text Decoding & RFC-4180 CSV Import

    /// Decodes UTF-8 (with or without BOM), UTF-16 LE (`FF FE`), UTF-16 BE (`FE FF`), or Windows-1252 (`CP1252`, e.g. `€` `0x80`)
    /// spreadsheet data while rejecting binary archives/images (`PK\x03\x04`, `%PDF`, PNG, or embedded NUL bytes).
    public static func decodeSpreadsheetText(_ data: Data) throws -> String {
        guard data.count <= maxImportBytes else {
            throw CurioCodecError.payloadTooLarge(maxImportBytes)
        }
        guard !data.isEmpty else {
            throw CurioCodecError.emptyTable
        }

        // 1. Check UTF-16 LE (255, 254) and UTF-16 BE (254, 255) BOMs before NUL-byte binary rejection
        if data.count >= 2 {
            let b0 = data[data.startIndex]
            let b1 = data[data.index(after: data.startIndex)]
            if b0 == 255 && b1 == 254 {
                let body = data.dropFirst(2)
                guard body.count % 2 == 0,
                      let decoded = String(data: body, encoding: .utf16LittleEndian),
                      !decoded.unicodeScalars.contains("\0") else {
                    throw CurioCodecError.invalidUTF8Encoding
                }
                return decoded.hasPrefix("\u{FEFF}") ? String(decoded.dropFirst()) : decoded
            }
            if b0 == 254 && b1 == 255 {
                let body = data.dropFirst(2)
                guard body.count % 2 == 0,
                      let decoded = String(data: body, encoding: .utf16BigEndian),
                      !decoded.unicodeScalars.contains("\0") else {
                    throw CurioCodecError.invalidUTF8Encoding
                }
                return decoded.hasPrefix("\u{FEFF}") ? String(decoded.dropFirst()) : decoded
            }
        }

        // 2. Reject known binary magic headers (ZIP/XLSX/Numbers package, PDF, PNG, JPEG, GIF, SQLite) and embedded NUL bytes
        if data.count >= 4 {
            let idx0 = data.startIndex
            let b0 = data[idx0]
            let b1 = data[data.index(idx0, offsetBy: 1)]
            let b2 = data[data.index(idx0, offsetBy: 2)]
            let b3 = data[data.index(idx0, offsetBy: 3)]
            let isZip = (b0 == UInt8(ascii: "P") && b1 == UInt8(ascii: "K") && b2 == 3 && b3 == 4)
            let isPDF = data.starts(with: Data("%PDF".utf8))
            let isPNG = (b0 == 137 && b1 == UInt8(ascii: "P") && b2 == UInt8(ascii: "N") && b3 == UInt8(ascii: "G"))
            let isJPEG = (b0 == 255 && b1 == 216 && b2 == 255)
            let isGIF = data.starts(with: Data("GIF8".utf8))
            let isSQLite = data.starts(with: Data("SQLi".utf8))
            if isZip || isPDF || isPNG || isJPEG || isGIF || isSQLite {
                throw CurioCodecError.invalidUTF8Encoding
            }
        }
        if data.contains(0) {
            throw CurioCodecError.invalidUTF8Encoding
        }

        // 3. UTF-8 (stripping optional 239, 187, 191 BOM) -> Windows-1252 (CP1252) -> ISO-8859-1 fallback
        let payload: Data
        if data.count >= 3,
           data[data.startIndex] == 239,
           data[data.index(data.startIndex, offsetBy: 1)] == 187,
           data[data.index(data.startIndex, offsetBy: 2)] == 191 {
            payload = Data(data.dropFirst(3))
        } else {
            payload = data
        }

        guard var text = String(data: payload, encoding: .utf8)
            ?? String(data: payload, encoding: .windowsCP1252)
            ?? String(data: payload, encoding: .isoLatin1) else {
            throw CurioCodecError.invalidUTF8Encoding
        }
        if text.hasPrefix("\u{FEFF}") {
            text.removeFirst()
        }
        return text
    }

    public struct ParsedCSVImport: Sendable {
        public var collection: CollectionSchema
        public var fields: [FieldDefinition]
        public var documents: [DocumentRecord]
    }

    public static func parseCSVRows(_ data: Data) throws -> [[String]] {
        try SpreadsheetBridgeCodec.parseDelimitedRows(data)
    }

    public static let maxImportColumns = 512

    public static func importCSVAsNewCollection(
        data: Data,
        suggestedName: String
    ) throws -> ParsedCSVImport {
        let parsedRows = try SpreadsheetBridgeCodec.parseDelimitedRows(data)
        let rows = Array(parsedRows.prefix(maxImportRows + 1))
        guard let rawHeaderRow = rows.first, !rawHeaderRow.isEmpty else {
            throw CurioCodecError.emptyTable
        }
        let headerRow = Array(rawHeaderRow.prefix(maxImportColumns))
        let bodyRows = Array(rows.dropFirst())
        let collection = CollectionSchema(
            name: suggestedName.isEmpty ? "Imported CSV" : suggestedName,
            subtitle: "Imported from CSV (\(bodyRows.count) items)",
            iconName: "tablecells.fill",
            accentHex: "#0D9488",
            defaultLayout: .table
        )

        struct ColumnInference {
            var name: String
            var kind: FieldKind
            var inlineOptions: [PicklistOption]
        }

        var inferredColumns: [ColumnInference] = []
        var usedLowerNames = Set<String>()
        for (colIdx, rawHeader) in headerRow.enumerated() {
            let trimmedHeader = rawHeader
                .replacingOccurrences(of: "\u{FEFF}", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanHeader = FieldValue.stripFormulaEscapePrefix(trimmedHeader)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let baseName = cleanHeader.isEmpty ? "Column \(colIdx + 1)" : String(cleanHeader.prefix(80))
            var name = baseName
            var dupIndex = 2
            while !usedLowerNames.insert(name.lowercased()).inserted {
                name = "\(baseName) (\(dupIndex))"
                dupIndex += 1
            }
            let sampleCells = bodyRows.compactMap { row -> String? in
                guard colIdx < row.count else { return nil }
                let trimmed = row[colIdx].trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return nil }
                let unescaped = FieldValue.stripFormulaEscapePrefix(trimmed)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return unescaped.isEmpty ? nil : unescaped
            }
            let inferredKind = inferFieldKind(header: name, samples: sampleCells)
            var inlineOptions: [PicklistOption] = []
            if inferredKind == .select {
                let uniqueVals = Array(Set(sampleCells)).sorted()
                let palette = ["#D97706", "#2563EB", "#059669", "#7C3AED", "#DB2777", "#0891B2"]
                inlineOptions = uniqueVals.enumerated().map { idx, label in
                    PicklistOption(name: label, colorHex: palette[idx % palette.count], sortOrder: idx)
                }
            }
            inferredColumns.append(ColumnInference(name: name, kind: inferredKind, inlineOptions: inlineOptions))
        }

        let idHeaderNames: Set<String> = ["id", "row_id", "row id", "item_id", "item id", "record_id", "record id", "uuid", "short_id", "short id"]
        let primaryTitleIndex: Int = {
            let firstNonImage = inferredColumns.firstIndex(where: { $0.kind != .image }) ?? 0
            let firstLower = inferredColumns[firstNonImage].name.lowercased()
            if idHeaderNames.contains(firstLower),
               let humanTitleIdx = inferredColumns.firstIndex(where: { col in
                   col.kind == .text && (col.name.caseInsensitiveCompare("name") == .orderedSame || col.name.caseInsensitiveCompare("title") == .orderedSame)
               }) {
                return humanTitleIdx
            }
            return firstNonImage
        }()

        let subtitleIndex: Int? = {
            if let afterPrimary = inferredColumns.indices.first(where: { $0 > primaryTitleIndex && inferredColumns[$0].kind != .image }) {
                return afterPrimary
            }
            return inferredColumns.indices.first(where: { $0 != primaryTitleIndex && inferredColumns[$0].kind != .image })
        }()

        let firstCoverImageIndex = inferredColumns.firstIndex(where: { $0.kind == .image })

        // Default only the first 3 non-image fields (Primary Title + up to 2 detail fields) to `Show in list`
        // so imported spreadsheets have clean, compact list rows out of the box.
        var defaultListVisibleIndices = Set<Int>([primaryTitleIndex])
        if let subtitleIndex, defaultListVisibleIndices.count < 3 {
            defaultListVisibleIndices.insert(subtitleIndex)
        }
        for colIdx in inferredColumns.indices where defaultListVisibleIndices.count < 3 {
            if inferredColumns[colIdx].kind != .image && inferredColumns[colIdx].kind != .secret {
                defaultListVisibleIndices.insert(colIdx)
            }
        }

        var fields: [FieldDefinition] = []
        for (colIdx, colSpec) in inferredColumns.enumerated() {
            let inferredKind = colSpec.kind
            let isCover = (colIdx == firstCoverImageIndex)
            let showInListDefault = defaultListVisibleIndices.contains(colIdx)
            fields.append(
                FieldDefinition(
                    collectionID: collection.id,
                    name: colSpec.name,
                    kind: inferredKind,
                    sortOrder: colIdx,
                    isPrimaryTitle: colIdx == primaryTitleIndex,
                    isSubtitle: colIdx == subtitleIndex,
                    isCoverImage: isCover,
                    showInTable: showInListDefault,
                    showInCard: isCover || showInListDefault,
                    footerSummary: (inferredKind == .currency || inferredKind == .decimal || inferredKind == .integer) ? .sum : nil,
                    configuration: FieldConfiguration(
                        currencyCode: inferredKind == .currency ? "USD" : nil,
                        inlineOptions: colSpec.inlineOptions
                    )
                )
            )
        }

        var docs: [DocumentRecord] = []
        for row in bodyRows {
            var values: [UUID: FieldValue] = [:]
            for (colIdx, field) in fields.enumerated() where colIdx < row.count {
                let parsed = FieldValue.parseCSVCell(
                    row[colIdx],
                    as: field.kind,
                    groupItemKind: field.configuration.groupItemKind ?? .text
                )
                if !parsed.isEmpty {
                    values[field.id] = parsed
                }
            }
            docs.append(DocumentRecord(collectionID: collection.id, values: values))
        }

        return ParsedCSVImport(collection: collection, fields: fields, documents: docs)
    }

    internal static func isLeadingZeroNumericIdentifier(_ s: String) -> Bool {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("0") && trimmed.count > 1 && !trimmed.hasPrefix("0.") {
            let second = trimmed[trimmed.index(after: trimmed.startIndex)]
            if second >= "0" && second <= "9" {
                return true
            }
        }
        if trimmed.hasPrefix("-0") && trimmed.count > 2 && !trimmed.hasPrefix("-0.") {
            let third = trimmed[trimmed.index(trimmed.startIndex, offsetBy: 2)]
            if third >= "0" && third <= "9" {
                return true
            }
        }
        return false
    }

    internal static func headerHasBooleanSemantics(_ header: String) -> Bool {
        let tokens = header
            .lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
        guard !tokens.isEmpty else { return false }
        let prefixes: Set<String> = ["is", "has", "can", "should", "was", "did"]
        if prefixes.contains(tokens[0]) && tokens.count >= 2 {
            return true
        }
        // Also detect camelCase like "isActive" or "hasReceipt"
        let trimmed = header.trimmingCharacters(in: .whitespacesAndNewlines)
        for p in ["is", "has", "can"] where trimmed.count > p.count {
            if trimmed.lowercased().hasPrefix(p) {
                let idx = trimmed.index(trimmed.startIndex, offsetBy: p.count)
                if trimmed[idx].isUppercase {
                    return true
                }
            }
        }
        let boolNouns: Set<String> = [
            "active", "enabled", "disabled", "done", "completed", "complete", "checked",
            "archived", "pinned", "favorite", "favourite", "flag", "flagged", "bool",
            "boolean", "verified", "locked", "approved", "paid", "subscribed", "public", "private"
        ]
        return !boolNouns.isDisjoint(with: tokens)
    }

    internal static func headerHasDateSemantics(_ header: String) -> Bool {
        let tokens = Set(
            header
                .lowercased()
                .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
                .map(String.init)
        )
        let dateTokens: Set<String> = [
            "date", "dates", "day", "due", "created", "updated", "modified", "published",
            "released", "release", "start", "started", "end", "ended", "finish", "finished",
            "deadline", "birthday", "birth", "dob", "anniversary", "purchased", "acquired",
            "visited", "logged", "billed", "renew", "renewal", "expires", "expired", "expiry",
            "expiration", "issued", "shipped", "delivered", "scheduled", "timestamp", "when",
            "joined", "hired", "closed", "opened"
        ]
        return !dateTokens.isDisjoint(with: tokens)
    }

    internal static func headerDisqualifiesDateInference(_ header: String) -> Bool {
        let tokens = Set(
            header
                .lowercased()
                .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
                .map(String.init)
        )
        let disqualifiers: Set<String> = [
            "title", "name", "value", "note", "notes", "description", "summary",
            "text", "code", "id", "uuid", "sku", "serial", "version", "phone", "tel"
        ]
        return !disqualifiers.isDisjoint(with: tokens)
    }

    internal static func inferFieldKind(header: String, samples: [String], allowSelectAndMultiline: Bool = true) -> FieldKind {
        let lowerHeader = header.lowercased()
        if lowerHeader.contains("rating") || lowerHeader.contains("stars") {
            if !samples.isEmpty && samples.allSatisfy({ sample in
                if FieldValue.parseStarGlyphRating(sample) != nil { return true }
                if let d = Double(sample), d.isFinite { return (0...5).contains(d) }
                return false
            }) {
                return .rating
            }
        }
        if lowerHeader.contains("price") || lowerHeader.contains("cost") || lowerHeader.contains("amount") || lowerHeader.contains("value") {
            if !samples.isEmpty,
               !samples.contains(where: { isLeadingZeroNumericIdentifier($0) }),
               samples.allSatisfy({ !FieldValue.parseCSVCell($0, as: .currency).isEmpty }) {
                return .currency
            }
        }
        if FieldValue.shouldInferImageField(header: header, samples: samples) {
            return .image
        }
        if lowerHeader.contains("url") || lowerHeader.contains("website") || lowerHeader.contains("link") {
            return .url
        }
        if lowerHeader.contains("email") {
            return .email
        }
        if (lowerHeader.contains("address") || lowerHeader == "location" || lowerHeader == "headquarters")
            && !lowerHeader.contains("ip")
            && !lowerHeader.contains("mac")
            && !lowerHeader.contains("wallet")
            && !lowerHeader.contains("web") {
            return .address
        }
        guard !samples.isEmpty else { return .text }

        let unambiguousBoolTokens: Set<String> = ["true", "false", "yes", "no"]
        if samples.allSatisfy({ unambiguousBoolTokens.contains($0.lowercased()) }) {
            return .checkbox
        }
        let binaryAndBoolTokens: Set<String> = ["true", "false", "yes", "no", "0", "1"]
        if headerHasBooleanSemantics(header) && samples.allSatisfy({ binaryAndBoolTokens.contains($0.lowercased()) }) {
            return .checkbox
        }
        if samples.contains(where: { isLeadingZeroNumericIdentifier($0) })
            || ChartFieldIntelligence.shouldPreserveAsTextIdentifierInCSV(header: header, samples: samples) {
            return .text
        }
        if samples.allSatisfy({ Int64($0) != nil }) {
            return .integer
        }
        if samples.allSatisfy({ if let d = Double($0), d.isFinite { return true }; return false }) {
            return .decimal
        }
        if samples.allSatisfy({ parseFlexibleCalendarDate($0) != nil }),
           (headerHasDateSemantics(header) || (samples.count >= 2 && !headerDisqualifiesDateInference(header))) {
            return .date
        }
        if allowSelectAndMultiline {
            if samples.count >= 4 {
                let distinct = Set(samples)
                if distinct.count <= max(2, samples.count / 3) && distinct.allSatisfy({ $0.count <= 32 }) {
                    return .select
                }
            }
            if samples.contains(where: { $0.count > 120 || $0.contains("\n") }) {
                return .multilineText
            }
        }
        return .text
    }

    // MARK: - Lossless Workspace JSON Archive (.curiojson)

    public static func encodeWorkspaceArchive(_ archive: CurioWorkspaceArchive) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            var container = encoder.singleValueContainer()
            try container.encode(iso.string(from: date))
        }
        return try encoder.encode(archive)
    }

    public static func decodeWorkspaceArchive(
        _ data: Data,
        maxBytes: Int = maxArchiveJSONBytes
    ) throws -> CurioWorkspaceArchive {
        guard data.count <= maxBytes else {
            throw CurioCodecError.payloadTooLarge(maxBytes)
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            if let num = try? container.decode(Double.self) {
                return Date(timeIntervalSinceReferenceDate: num)
            }
            let raw = try container.decode(String.self)
            let isoFrac = ISO8601DateFormatter()
            isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let parsed = isoFrac.date(from: raw) {
                return parsed
            }
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime]
            if let parsed = iso.date(from: raw) {
                return parsed
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid ISO-8601 date: \(raw)")
        }
        return try decoder.decode(CurioWorkspaceArchive.self, from: data)
    }

    /// Off-MainActor background helper for encoding large workspace JSON archives without blocking UI responsiveness.
    public static func encodeWorkspaceArchiveAsync(_ archive: CurioWorkspaceArchive) async throws -> Data {
        try await Task.detached(priority: .userInitiated) {
            try encodeWorkspaceArchive(archive)
        }.value
    }

    /// Off-MainActor background helper for decoding large workspace JSON archives without blocking UI responsiveness.
    public static func decodeWorkspaceArchiveAsync(
        _ data: Data,
        maxBytes: Int = maxArchiveJSONBytes
    ) async throws -> CurioWorkspaceArchive {
        try await Task.detached(priority: .userInitiated) {
            try decodeWorkspaceArchive(data, maxBytes: maxBytes)
        }.value
    }

    // MARK: - Zero-Knowledge End-to-End Encrypted Archive (.curioarchive)

    public struct EncryptedArchiveEnvelope: Codable, Sendable {
        public static let magicHeader = "CURIO-E2EE-ARCHIVE-V1"
        public var magic: String
        public var kdf: String
        public var cipher: String
        public var compression: String
        public var iterations: UInt32
        public var saltBase64: String
        public var combinedCiphertextBase64: String
    }

    public static func isEncryptedWorkspaceArchive(_ data: Data) -> Bool {
        guard data.count <= maxArchiveBytes,
              let probe = try? JSONDecoder().decode(EncryptedArchiveEnvelope.self, from: data) else {
            return false
        }
        return probe.magic == EncryptedArchiveEnvelope.magicHeader
    }

    /// Seals a complete `CurioWorkspaceArchive` with LZFSE compression + `PBKDF2-HMAC-SHA256` (600,000 rounds) + `AES-256-GCM`.
    public static func encodeEncryptedWorkspaceArchive(
        _ archive: CurioWorkspaceArchive,
        secret: String,
        iterations: UInt32 = PBKDF2KeyDerivator.defaultIterations
    ) throws -> Data {
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              iterations >= minArchivePBKDF2Iterations,
              iterations <= maxArchivePBKDF2Iterations else {
            throw CurioSecurityError.invalidKeyData
        }
        let plainJSON = try encodeWorkspaceArchive(archive)
        guard plainJSON.count <= maxArchiveJSONBytes else {
            throw CurioCodecError.payloadTooLarge(maxArchiveJSONBytes)
        }
        let compressed = (try? (plainJSON as NSData).compressed(using: .lzfse) as Data) ?? plainJSON
        let compressionTag = compressed.count < plainJSON.count ? "lzfse" : "none"
        let payloadToSeal = compressionTag == "lzfse" ? compressed : plainJSON

        let salt = try PBKDF2KeyDerivator.randomSalt(byteCount: 32)
        let key = try PBKDF2KeyDerivator.deriveSymmetricKey(secret: trimmed, salt: salt, iterations: iterations)
        let aad = Data("\(EncryptedArchiveEnvelope.magicHeader):\(compressionTag):\(iterations)".utf8)
        let sealed = try AES.GCM.seal(payloadToSeal, using: key, authenticating: aad)
        guard let combined = sealed.combined else {
            throw CurioSecurityError.encryptionFailed
        }

        let envelope = EncryptedArchiveEnvelope(
            magic: EncryptedArchiveEnvelope.magicHeader,
            kdf: "PBKDF2-HMAC-SHA256",
            cipher: "AES-256-GCM",
            compression: compressionTag,
            iterations: iterations,
            saltBase64: salt.base64EncodedString(),
            combinedCiphertextBase64: combined.base64EncodedString()
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(envelope)
    }

    /// Off-MainActor async wrapper for `encodeEncryptedWorkspaceArchive` so 600,000-round PBKDF2 never blocks `@MainActor`.
    public static func encodeEncryptedWorkspaceArchiveAsync(
        _ archive: CurioWorkspaceArchive,
        secret: String,
        iterations: UInt32 = PBKDF2KeyDerivator.defaultIterations
    ) async throws -> Data {
        try await Task.detached(priority: .userInitiated) {
            try encodeEncryptedWorkspaceArchive(archive, secret: secret, iterations: iterations)
        }.value
    }

    /// Decrypts and authenticates a `.curioarchive` backup using the user's passphrase or 28-character Decryption Key.
    public static func decodeEncryptedWorkspaceArchive(
        _ data: Data,
        secret: String,
        maxDecompressedBytes: Int = maxArchiveJSONBytes
    ) throws -> CurioWorkspaceArchive {
        guard data.count <= maxArchiveBytes else {
            throw CurioCodecError.payloadTooLarge(maxArchiveBytes)
        }
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let envelope = try? JSONDecoder().decode(EncryptedArchiveEnvelope.self, from: data),
              envelope.magic == EncryptedArchiveEnvelope.magicHeader,
              envelope.iterations >= minArchivePBKDF2Iterations,
              envelope.iterations <= maxArchivePBKDF2Iterations,
              let salt = Data(base64Encoded: envelope.saltBase64),
              salt.count >= 16 && salt.count <= 128,
              let combined = Data(base64Encoded: envelope.combinedCiphertextBase64) else {
            throw CurioSecurityError.invalidBackupArchive
        }

        let key = try PBKDF2KeyDerivator.deriveSymmetricKey(
            secret: trimmed,
            salt: salt,
            iterations: envelope.iterations
        )
        let aad = Data("\(EncryptedArchiveEnvelope.magicHeader):\(envelope.compression):\(envelope.iterations)".utf8)
        let decryptedPayload: Data
        do {
            let box = try AES.GCM.SealedBox(combined: combined)
            decryptedPayload = try AES.GCM.open(box, using: key, authenticating: aad)
        } catch {
            throw CurioSecurityError.invalidBackupArchive
        }

        let plainJSON: Data
        switch envelope.compression {
        case "lzfse":
            plainJSON = try boundedDecompressLZFSE(decryptedPayload, maxOutputBytes: maxDecompressedBytes)
        case "none":
            guard decryptedPayload.count <= maxDecompressedBytes else {
                throw CurioCodecError.payloadTooLarge(maxDecompressedBytes)
            }
            plainJSON = decryptedPayload
        default:
            throw CurioSecurityError.invalidBackupArchive
        }
        return try decodeWorkspaceArchive(plainJSON, maxBytes: maxDecompressedBytes)
    }

    /// Off-MainActor async wrapper for `decodeEncryptedWorkspaceArchive` so 600,000-round PBKDF2 never blocks `@MainActor`.
    public static func decodeEncryptedWorkspaceArchiveAsync(
        _ data: Data,
        secret: String,
        maxDecompressedBytes: Int = maxArchiveJSONBytes
    ) async throws -> CurioWorkspaceArchive {
        try await Task.detached(priority: .userInitiated) {
            try decodeEncryptedWorkspaceArchive(data, secret: secret, maxDecompressedBytes: maxDecompressedBytes)
        }.value
    }

    /// Streams LZFSE decompression in 64 KB chunks with an enforced `maxOutputBytes` ceiling to defeat compression bombs.
    public static func boundedDecompressLZFSE(_ compressed: Data, maxOutputBytes: Int) throws -> Data {
        guard !compressed.isEmpty else {
            throw CurioSecurityError.invalidBackupArchive
        }
        let streamPtr = UnsafeMutablePointer<compression_stream>.allocate(capacity: 1)
        defer { streamPtr.deallocate() }

        let dummyPtr = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)
        defer { dummyPtr.deallocate() }
        streamPtr.pointee.src_ptr = UnsafePointer(dummyPtr)
        streamPtr.pointee.src_size = 0
        streamPtr.pointee.dst_ptr = dummyPtr
        streamPtr.pointee.dst_size = 0

        let initStatus = compression_stream_init(streamPtr, COMPRESSION_STREAM_DECODE, COMPRESSION_LZFSE)
        guard initStatus != COMPRESSION_STATUS_ERROR else {
            throw CurioSecurityError.invalidBackupArchive
        }
        defer { compression_stream_destroy(streamPtr) }

        let chunkSize = 65_536
        let dstBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: chunkSize)
        defer { dstBuffer.deallocate() }

        var output = Data()
        try compressed.withUnsafeBytes { rawSrc throws in
            guard let srcBase = rawSrc.bindMemory(to: UInt8.self).baseAddress else {
                throw CurioSecurityError.invalidBackupArchive
            }
            streamPtr.pointee.src_ptr = srcBase
            streamPtr.pointee.src_size = compressed.count

            while true {
                streamPtr.pointee.dst_ptr = dstBuffer
                streamPtr.pointee.dst_size = chunkSize
                let status = compression_stream_process(streamPtr, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
                let produced = chunkSize - streamPtr.pointee.dst_size
                if produced > 0 {
                    if output.count + produced > maxOutputBytes {
                        throw CurioCodecError.payloadTooLarge(maxOutputBytes)
                    }
                    output.append(dstBuffer, count: produced)
                }
                switch status {
                case COMPRESSION_STATUS_OK:
                    if produced == 0 && streamPtr.pointee.src_size == 0 {
                        throw CurioSecurityError.invalidBackupArchive
                    }
                case COMPRESSION_STATUS_END:
                    return
                default:
                    throw CurioSecurityError.invalidBackupArchive
                }
            }
        }
        return output
    }

    // MARK: - Shared FieldValue Cell, Number, Group & Calendar Date Helpers

    internal static func quoteGroupExportTokenIfNeeded(_ token: String) -> String {
        guard token.contains(";") || token.contains("•") || token.hasPrefix("\"") || token.hasSuffix("\"") else {
            return token
        }
        return "\"\(token.replacingOccurrences(of: "\"", with: "\"\""))\""
    }

    internal static func splitQuotedGroupTokens(_ raw: String, allowSemicolonSplit: Bool = true) -> [String] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let hasUnquotedBullet = containsUnquotedCharacter("•", in: trimmed)
        let hasUnquotedSemicolon = allowSemicolonSplit && containsUnquotedCharacter(";", in: trimmed)
        let rawTokens: [String]
        if hasUnquotedBullet {
            rawTokens = splitOnUnquotedCharacter("•", in: trimmed)
        } else if hasUnquotedSemicolon {
            rawTokens = splitOnUnquotedCharacter(";", in: trimmed)
        } else {
            rawTokens = [trimmed]
        }
        return rawTokens
            .map { unquoteGroupToken($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    internal static func containsUnquotedCharacter(_ target: Character, in text: String) -> Bool {
        var inQuotes = false
        var idx = text.startIndex
        while idx < text.endIndex {
            let ch = text[idx]
            if ch == "\"" {
                let nextIdx = text.index(after: idx)
                if inQuotes && nextIdx < text.endIndex && text[nextIdx] == "\"" {
                    idx = text.index(after: nextIdx)
                    continue
                }
                inQuotes.toggle()
            } else if ch == target && !inQuotes {
                return true
            }
            idx = text.index(after: idx)
        }
        return false
    }

    internal static func splitOnUnquotedCharacter(_ delimiter: Character, in text: String) -> [String] {
        var parts: [String] = []
        var current = ""
        var inQuotes = false
        var idx = text.startIndex
        while idx < text.endIndex {
            let ch = text[idx]
            if ch == "\"" {
                let nextIdx = text.index(after: idx)
                if inQuotes && nextIdx < text.endIndex && text[nextIdx] == "\"" {
                    current.append("\"\"")
                    idx = text.index(after: nextIdx)
                    continue
                }
                inQuotes.toggle()
                current.append(ch)
            } else if ch == delimiter && !inQuotes {
                parts.append(current)
                current = ""
            } else {
                current.append(ch)
            }
            idx = text.index(after: idx)
        }
        parts.append(current)
        return parts
    }

    internal static func unquoteGroupToken(_ token: String) -> String {
        guard token.count >= 2, token.hasPrefix("\""), token.hasSuffix("\"") else {
            return token
        }
        let inner = String(token.dropFirst().dropLast())
        var unescaped = ""
        var idx = inner.startIndex
        while idx < inner.endIndex {
            let ch = inner[idx]
            if ch == "\"" {
                let nextIdx = inner.index(after: idx)
                guard nextIdx < inner.endIndex && inner[nextIdx] == "\"" else {
                    return token
                }
                unescaped.append("\"")
                idx = inner.index(after: nextIdx)
                continue
            }
            unescaped.append(ch)
            idx = inner.index(after: idx)
        }
        return unescaped
    }

    internal static func stripFormulaEscapePrefixImpl(_ raw: String) -> String {
        guard raw.unicodeScalars.first == "'" else { return raw }
        let rest = raw.unicodeScalars.dropFirst()
        guard let firstAfterQuote = rest.first else { return raw }
        if firstAfterQuote == "\t" || firstAfterQuote == "\r" || firstAfterQuote == "\n" {
            return String(rest)
        }
        let nonWS = rest.drop { scalar in
            CharacterSet.whitespacesAndNewlines.contains(scalar) || scalar == "\u{FEFF}"
        }
        if let trigger = nonWS.first, formulaTriggerScalars.contains(trigger) {
            return String(rest)
        }
        return raw
    }

    private static let iso4217CurrencyCodes: Set<String> = [
        "USD", "EUR", "GBP", "JPY", "CAD", "AUD", "CHF", "CNY", "RMB", "HKD", "NZD",
        "SEK", "KRW", "SGD", "NOK", "MXN", "INR", "RUB", "ZAR", "TRY", "BRL", "TWD",
        "DKK", "PLN", "THB", "IDR", "HUF", "CZK", "ILS", "CLP", "PHP", "AED", "COP",
        "SAR", "MYR", "RON", "VND", "ARS", "NGN", "UAH", "EGP", "PKR", "BDT", "KES",
        "PEN", "QAR", "KWD", "BHD", "OMR", "ISK", "MAD", "JOD", "UYU", "CRC", "DOP"
    ]

    private static let angloCurrencyCodes: Set<String> = [
        "USD", "GBP", "CAD", "AUD", "JPY", "NZD", "HKD", "SGD", "TWD", "CNY", "RMB", "MXN", "INR", "KRW"
    ]

    private static let regionalCurrencySymbols: [String] = [
        "US$", "CA$", "AU$", "NZ$", "HK$", "NT$", "SG$", "MX$", "CN¥", "JP¥",
        "A$", "C$", "S$", "R$"
    ]

    private static let textualCurrencySymbols: [String] = [
        "KČ", "ZŁ", "KR", "FT", "RP", "RM", "RS"
    ]

    internal static func parseFlexibleNumberStringImpl(
        _ raw: String,
        treatThreeDigitCommaAsThousands: Bool
    ) -> String? {
        var working = raw
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\u{202F}", with: " ")
            .replacingOccurrences(of: "\u{2007}", with: " ")
            .replacingOccurrences(of: "\u{2009}", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        working = stripFormulaEscapePrefixImpl(working).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !working.isEmpty else { return nil }
        if working.lowercased().contains("0x") {
            return nil
        }

        working = working
            .replacingOccurrences(of: "\u{2212}", with: "-")
            .replacingOccurrences(of: "\u{FE63}", with: "-")
            .replacingOccurrences(of: "\u{FF0D}", with: "-")

        if let directVal = Double(working), directVal.isFinite {
            if working.hasPrefix("+") {
                return String(working.dropFirst())
            }
            return working
        }

        var isNegative = false
        var sawExplicitSign = false
        var hasAngloCurrency = false

        if let openIdx = working.firstIndex(of: "("),
           let closeIdx = working.lastIndex(of: ")"),
           openIdx < closeIdx {
            let prefix = working[..<openIdx].trimmingCharacters(in: .whitespaces)
            let suffix = working[working.index(after: closeIdx)...].trimmingCharacters(in: .whitespaces)
            let inside = working[working.index(after: openIdx)..<closeIdx]
            let validParens = prefix.allSatisfy { !$0.isNumber }
                && suffix.allSatisfy { !$0.isNumber }
                && !inside.contains("(")
                && !inside.contains(")")
            guard validParens else { return nil }
            isNegative = true
            sawExplicitSign = true
            working.remove(at: closeIdx)
            working.remove(at: openIdx)
            working = working.trimmingCharacters(in: .whitespaces)
        }

        var sawCurrencyAffix = false
        for _ in 0..<4 {
            working = working.trimmingCharacters(in: .whitespaces)
            guard !working.isEmpty else { return nil }
            var peeled = false

            if !sawExplicitSign, let first = working.first, (first == "-" || first == "+") {
                if first == "-" { isNegative = true }
                sawExplicitSign = true
                working.removeFirst()
                working = working.trimmingCharacters(in: .whitespaces)
                peeled = true
            } else if !sawExplicitSign, working.hasSuffix("-") {
                isNegative = true
                sawExplicitSign = true
                working.removeLast()
                working = working.trimmingCharacters(in: .whitespaces)
                peeled = true
            }

            if !sawCurrencyAffix, !working.isEmpty {
                let upper = working.uppercased()
                if let reg = regionalCurrencySymbols.first(where: { upper.hasPrefix($0) }) {
                    if reg.contains("$") || reg.contains("¥") { hasAngloCurrency = true }
                    working = String(working.dropFirst(reg.count)).trimmingCharacters(in: .whitespaces)
                    sawCurrencyAffix = true
                    peeled = true
                } else if let reg = regionalCurrencySymbols.first(where: { upper.hasSuffix($0) }) {
                    if reg.contains("$") || reg.contains("¥") { hasAngloCurrency = true }
                    working = String(working.dropLast(reg.count)).trimmingCharacters(in: .whitespaces)
                    sawCurrencyAffix = true
                    peeled = true
                } else if let firstScalar = working.unicodeScalars.first,
                          firstScalar.properties.generalCategory == .currencySymbol {
                    if firstScalar == "$" || firstScalar == "£" || firstScalar == "¥" {
                        hasAngloCurrency = true
                    }
                    working = String(working.unicodeScalars.dropFirst()).trimmingCharacters(in: .whitespaces)
                    sawCurrencyAffix = true
                    peeled = true
                } else if let lastScalar = working.unicodeScalars.last,
                          lastScalar.properties.generalCategory == .currencySymbol {
                    if lastScalar == "$" || lastScalar == "£" || lastScalar == "¥" {
                        hasAngloCurrency = true
                    }
                    working = String(working.unicodeScalars.dropLast()).trimmingCharacters(in: .whitespaces)
                    sawCurrencyAffix = true
                    peeled = true
                } else if let leadingCode = matchLeadingCurrencyCode(in: working) {
                    if angloCurrencyCodes.contains(leadingCode.code) {
                        hasAngloCurrency = true
                    }
                    working = leadingCode.remainder.trimmingCharacters(in: .whitespaces)
                    sawCurrencyAffix = true
                    peeled = true
                } else if let trailingCode = matchTrailingCurrencyCode(in: working) {
                    if angloCurrencyCodes.contains(trailingCode.code) {
                        hasAngloCurrency = true
                    }
                    working = trailingCode.remainder.trimmingCharacters(in: .whitespaces)
                    sawCurrencyAffix = true
                    peeled = true
                }
            }

            if !peeled { break }
        }

        working = working.trimmingCharacters(in: .whitespaces)
        guard !working.isEmpty else { return nil }

        if (working.contains("e") || working.contains("E")),
           let sciVal = Double(working), sciVal.isFinite {
            if isNegative && sciVal != 0 {
                return "-" + working.trimmingCharacters(in: CharacterSet(charactersIn: "+-"))
            }
            return working
        }

        guard working.allSatisfy({
            ($0 >= "0" && $0 <= "9") || $0 == "." || $0 == "," || $0 == " " || $0 == "'"
        }), working.contains(where: { $0 >= "0" && $0 <= "9" }) else {
            return nil
        }

        if working.contains(" ") || working.contains("'") {
            let sep: Character = working.contains("'") ? "'" : " "
            let otherSep: Character = sep == "'" ? " " : "'"
            guard !working.contains(otherSep) else { return nil }
            let integerPortion: Substring
            if let decIdx = working.lastIndex(where: { $0 == "." || $0 == "," }) {
                let afterDec = working[working.index(after: decIdx)...]
                guard !afterDec.contains(sep) else { return nil }
                integerPortion = working[..<decIdx]
            } else {
                integerPortion = working[...]
            }
            let groups = integerPortion.split(separator: sep, omittingEmptySubsequences: false)
            guard groups.count >= 2,
                  !groups[0].isEmpty, groups[0].count <= 3,
                  groups[0].allSatisfy({ $0 >= "0" && $0 <= "9" }),
                  groups.dropFirst().allSatisfy({ $0.count == 3 && $0.allSatisfy({ ch in ch >= "0" && ch <= "9" }) }) else {
                return nil
            }
            working = working.replacingOccurrences(of: String(sep), with: "")
        }

        let numericChars = working
        let normalized: String
        let hasDot = numericChars.contains(".")
        let hasComma = numericChars.contains(",")

        if hasDot && hasComma {
            let lastDot = numericChars.lastIndex(of: ".")!
            let lastComma = numericChars.lastIndex(of: ",")!
            if lastComma > lastDot {
                let intPart = numericChars[..<lastComma]
                let dotGroups = intPart.split(separator: ".", omittingEmptySubsequences: false)
                guard dotGroups.count >= 2,
                      !dotGroups[0].isEmpty, dotGroups[0].count <= 3,
                      dotGroups.dropFirst().allSatisfy({ $0.count == 3 }) else {
                    return nil
                }
                let fracPart = numericChars[numericChars.index(after: lastComma)...]
                guard !fracPart.contains(","), !fracPart.contains(".") else { return nil }
                normalized = dotGroups.joined() + "." + fracPart
            } else {
                let intPart = numericChars[..<lastDot]
                let commaGroups = intPart.split(separator: ",", omittingEmptySubsequences: false)
                guard commaGroups.count >= 2,
                      !commaGroups[0].isEmpty, commaGroups[0].count <= 3,
                      commaGroups.dropFirst().allSatisfy({ $0.count == 3 }) else {
                    return nil
                }
                let fracPart = numericChars[numericChars.index(after: lastDot)...]
                guard !fracPart.contains(","), !fracPart.contains(".") else { return nil }
                normalized = commaGroups.joined() + "." + fracPart
            }
        } else if hasComma {
            let parts = numericChars.split(separator: ",", omittingEmptySubsequences: false)
            if parts.count > 2 {
                guard !parts[0].isEmpty, parts[0].count <= 3,
                      parts.dropFirst().allSatisfy({ $0.count == 3 }) else {
                    return nil
                }
                normalized = parts.joined()
            } else if parts.count == 2 {
                let intPart = parts[0]
                let fracPart = parts[1]
                guard !intPart.isEmpty || !fracPart.isEmpty else { return nil }
                if fracPart.count == 3 && intPart != "0" && !intPart.isEmpty && intPart.count <= 3 {
                    if hasAngloCurrency || treatThreeDigitCommaAsThousands {
                        normalized = "\(intPart)\(fracPart)"
                    } else {
                        normalized = "\(intPart).\(fracPart)"
                    }
                } else {
                    normalized = "\(intPart.isEmpty ? "0" : String(intPart)).\(fracPart)"
                }
            } else {
                return nil
            }
        } else if hasDot {
            let parts = numericChars.split(separator: ".", omittingEmptySubsequences: false)
            if parts.count > 2 {
                guard !parts[0].isEmpty, parts[0].count <= 3,
                      parts.dropFirst().allSatisfy({ $0.count == 3 }) else {
                    return nil
                }
                normalized = parts.joined()
            } else {
                normalized = numericChars
            }
        } else {
            normalized = numericChars
        }

        guard !normalized.isEmpty, let finalVal = Double(normalized), finalVal.isFinite else {
            return nil
        }
        if isNegative && finalVal != 0 {
            return "-" + normalized
        }
        return normalized
    }

    private static func matchLeadingCurrencyCode(in text: String) -> (code: String, remainder: String)? {
        let letters = text.prefix(while: { $0.isLetter })
        guard !letters.isEmpty else { return nil }
        let upper = letters.uppercased()
        guard iso4217CurrencyCodes.contains(upper) || textualCurrencySymbols.contains(upper) else {
            return nil
        }
        let rest = text.dropFirst(letters.count)
        guard let next = rest.first else { return nil }
        if next.isWhitespace || next.isNumber || next == "." {
            return (upper, String(rest))
        }
        return nil
    }

    private static func matchTrailingCurrencyCode(in text: String) -> (code: String, remainder: String)? {
        var idx = text.endIndex
        while idx > text.startIndex {
            let prev = text.index(before: idx)
            if text[prev].isLetter {
                idx = prev
            } else {
                break
            }
        }
        let letters = text[idx...]
        guard !letters.isEmpty, idx > text.startIndex else { return nil }
        let upper = letters.uppercased()
        guard iso4217CurrencyCodes.contains(upper) || textualCurrencySymbols.contains(upper) else {
            return nil
        }
        let before = text[..<idx]
        guard let prevChar = before.last, (prevChar.isWhitespace || prevChar.isNumber) else {
            return nil
        }
        return (upper, String(before))
    }

    private static let csvDateLock = NSLock()
    nonisolated(unsafe) private static let csvISOFractionalFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    nonisolated(unsafe) private static let csvISOFormatter = ISO8601DateFormatter()
    private static let csvUTCDateOnlyFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone(secondsFromGMT: 0)
        df.dateFormat = "yyyy-MM-dd"
        return df
    }()
    private static let csvDateFormatters: [DateFormatter] = {
        let formats = [
            "yyyy-MM-dd",
            "MMM d, yyyy 'at' h:mm:ss a",
            "MMM d, yyyy 'at' h:mm a",
            "MMMM d, yyyy 'at' h:mm:ss a",
            "MMMM d, yyyy 'at' h:mm a",
            "MMM d, yyyy, h:mm:ss a",
            "MMM d, yyyy, h:mm a",
            "MMMM d, yyyy, h:mm:ss a",
            "MMMM d, yyyy, h:mm a",
            "MMM d, yyyy h:mm a",
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd HH:mm",
            "MMM d, yyyy",
            "MMMM d, yyyy",
            "d MMM yyyy",
            "d MMMM yyyy"
        ]
        let posix = Locale(identifier: "en_US_POSIX")
        return formats.map { fmt in
            let df = DateFormatter()
            df.locale = posix
            df.timeZone = TimeZone.current
            df.dateFormat = fmt
            return df
        }
    }()

    internal static func formatISODateOnlyImpl(_ date: Date) -> String {
        csvDateLock.lock()
        defer { csvDateLock.unlock() }
        if TimeZone.current.secondsFromGMT(for: date) < 0 {
            let epoch = date.timeIntervalSince1970
            let roundedEpoch = epoch.rounded()
            if epoch.isFinite,
               abs(epoch - roundedEpoch) < 0.001,
               abs(roundedEpoch) < 1e13,
               Int64(roundedEpoch) % 86_400 == 0 {
                return csvUTCDateOnlyFormatter.string(from: date)
            }
        }
        return csvDateFormatters[0].string(from: date)
    }

    internal static func parseFlexibleCalendarDate(_ raw: String) -> Date? {
        let normalizedSpaces = raw
            .replacingOccurrences(of: "\u{202F}", with: " ")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedSpaces.isEmpty, normalizedSpaces.count <= 64 else { return nil }

        if isMidnightUTCISODateString(normalizedSpaces) {
            let datePrefix = String(normalizedSpaces.prefix(10))
            if let localDate = parseNumericCalendarDate(datePrefix) {
                return localDate
            }
        }

        if let numericDate = parseNumericCalendarDate(normalizedSpaces) {
            return numericDate
        }

        csvDateLock.lock()
        defer { csvDateLock.unlock() }
        if let d = csvISOFractionalFormatter.date(from: normalizedSpaces) { return d }
        if let d = csvISOFormatter.date(from: normalizedSpaces) { return d }
        for df in csvDateFormatters {
            if let d = df.date(from: normalizedSpaces) { return d }
        }
        return nil
    }

    private static func isMidnightUTCISODateString(_ s: String) -> Bool {
        guard s.count >= 20 else { return false }
        let chars = Array(s)
        guard chars[4] == "-", chars[7] == "-", (chars[10] == "T" || chars[10] == "t" || chars[10] == " ") else {
            return false
        }
        let timeAndZone = String(chars[11...]).uppercased()
        if timeAndZone == "00:00:00Z" || timeAndZone == "00:00:00+00:00" || timeAndZone == "00:00:00-00:00" {
            return true
        }
        if timeAndZone.hasPrefix("00:00:00.") {
            let afterDot = timeAndZone.dropFirst("00:00:00.".count)
            let zeroDigits = afterDot.prefix(while: { $0 == "0" })
            if !zeroDigits.isEmpty {
                let tzRest = afterDot.dropFirst(zeroDigits.count)
                if tzRest == "Z" || tzRest == "+00:00" || tzRest == "-00:00" {
                    return true
                }
            }
        }
        return false
    }

    private static func parseNumericCalendarDate(_ s: String) -> Date? {
        let sep: Character
        if s.contains("-") && !s.contains("/") && !s.contains(".") {
            sep = "-"
        } else if s.contains("/") && !s.contains("-") && !s.contains(".") {
            sep = "/"
        } else if s.contains(".") && !s.contains("-") && !s.contains("/") {
            sep = "."
        } else {
            return nil
        }

        let parts = s.split(separator: sep, omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts.allSatisfy({ !$0.isEmpty && $0.count <= 4 && $0.allSatisfy({ ch in ch >= "0" && ch <= "9" }) }),
              let p0 = Int(parts[0]),
              let p1 = Int(parts[1]),
              let p2 = Int(parts[2]) else {
            return nil
        }

        func expandYear(_ rawYear: Int, digitCount: Int) -> Int? {
            if digitCount == 4 {
                return (1...9999).contains(rawYear) ? rawYear : nil
            }
            if digitCount == 2 {
                return rawYear <= 69 ? (2000 + rawYear) : (1900 + rawYear)
            }
            return nil
        }

        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = TimeZone.current

        func buildValidDate(year: Int, month: Int, day: Int) -> Date? {
            guard (1...12).contains(month), (1...31).contains(day) else { return nil }
            var comps = DateComponents()
            comps.calendar = gregorian
            comps.timeZone = gregorian.timeZone
            comps.year = year
            comps.month = month
            comps.day = day
            guard comps.isValidDate(in: gregorian) else { return nil }
            return gregorian.date(from: comps)
        }

        if parts[0].count == 4, let year = expandYear(p0, digitCount: 4) {
            return buildValidDate(year: year, month: p1, day: p2)
        }

        guard let year = expandYear(p2, digitCount: parts[2].count) else {
            return nil
        }
        if sep == "." {
            if let eu = buildValidDate(year: year, month: p1, day: p0) {
                return eu
            }
            return buildValidDate(year: year, month: p0, day: p1)
        } else {
            if let us = buildValidDate(year: year, month: p0, day: p1) {
                return us
            }
            return buildValidDate(year: year, month: p1, day: p0)
        }
    }
}
