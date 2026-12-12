import CryptoKit
import Foundation

public enum CurioCodecError: LocalizedError, Sendable {
    case payloadTooLarge(Int)
    case invalidUTF8Encoding
    case emptyTable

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
    public static let maxImportRows = 100_000

    // MARK: - CSV Formula Injection Neutralization

    /// Neutralizes spreadsheet formula execution (`=`, `+`, `-`, `@`, `\t`, `\r`) when opened in Excel / Numbers / Sheets.
    /// Numeric literals like `-42.5` or `+12` are preserved safely because spreadsheets treat numeric literals as numbers,
    /// whereas non-numeric strings starting with formula triggers are prefixed with `'`.
    public static func neutralizeFormulaInjection(_ cell: String) -> String {
        guard let first = cell.first else { return cell }
        let dangerousPrefixes: Set<Character> = ["=", "+", "-", "@", "\t", "\r"]
        guard dangerousPrefixes.contains(first) else {
            return cell
        }
        // Allow genuine negative/positive plain numbers (e.g., "-19.99")
        if (first == "-" || first == "+"), Double(cell) != nil {
            return cell
        }
        return "'" + cell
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
                let rawString: String
                switch field.kind {
                case .documentReference, .documents, .inverseRelationship:
                    let linked = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: context)
                    rawString = linked.map { target in
                        let targetFields = context.fieldsByCollection[target.collectionID] ?? []
                        return target.primaryTitle(fields: targetFields)
                    }.joined(separator: "; ")
                case .group:
                    if field.configuration.groupItemKind == .documentReference {
                        let linked = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: context)
                        rawString = linked.map { target in
                            let targetFields = context.fieldsByCollection[target.collectionID] ?? []
                            return target.primaryTitle(fields: targetFields)
                        }.joined(separator: " • ")
                    } else {
                        rawString = (doc.values[field.id] ?? .empty).scrubbedForPlaintextExport.formatted(for: field)
                    }
                case .formula, .summary:
                    let computed = FormulaAndSummaryEngine.evaluateField(field, for: doc, in: context)
                    rawString = computed.formatted(for: field)
                default:
                    rawString = (doc.values[field.id] ?? .empty).scrubbedForPlaintextExport.stringValue
                }
                return escapeCSVField(rawString, neutralizeFormulas: neutralizeFormulas)
            }
            lines.append(cells.joined(separator: ","))
        }

        return lines.joined(separator: "\r\n")
    }

    // MARK: - RFC-4180 CSV Import & Schema Inference

    public struct ParsedCSVImport: Sendable {
        public var collection: CollectionSchema
        public var fields: [FieldDefinition]
        public var documents: [DocumentRecord]
    }

    public static func parseCSVRows(_ data: Data) throws -> [[String]] {
        guard data.count <= maxImportBytes else {
            throw CurioCodecError.payloadTooLarge(maxImportBytes)
        }
        guard var text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw CurioCodecError.invalidUTF8Encoding
        }
        // Strip UTF-8 BOM if present
        if text.hasPrefix("\u{FEFF}") {
            text.removeFirst()
        }

        var rows: [[String]] = []
        var currentRow: [String] = []
        var currentCell = ""
        var inQuotes = false

        let chars = Array(text)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if inQuotes {
                if c == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" {
                        currentCell.append("\"")
                        i += 2
                        continue
                    } else {
                        inQuotes = false
                    }
                } else {
                    currentCell.append(c)
                }
            } else {
                if c == "\"" {
                    inQuotes = true
                } else if c == "," {
                    currentRow.append(currentCell)
                    currentCell = ""
                } else if c == "\r" || c == "\n" {
                    if c == "\r" && i + 1 < chars.count && chars[i + 1] == "\n" {
                        i += 1
                    }
                    currentRow.append(currentCell)
                    currentCell = ""
                    if currentRow.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                        rows.append(currentRow)
                        if rows.count > maxImportRows { break }
                    }
                    currentRow = []
                } else {
                    currentCell.append(c)
                }
            }
            i += 1
        }

        if !currentCell.isEmpty || !currentRow.isEmpty {
            currentRow.append(currentCell)
            if currentRow.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                rows.append(currentRow)
            }
        }

        guard !rows.isEmpty else {
            throw CurioCodecError.emptyTable
        }
        return rows
    }

    public static func importCSVAsNewCollection(
        data: Data,
        suggestedName: String
    ) throws -> ParsedCSVImport {
        let rows = try parseCSVRows(data)
        guard let headerRow = rows.first, !headerRow.isEmpty else {
            throw CurioCodecError.emptyTable
        }
        let bodyRows = Array(rows.dropFirst())
        let collection = CollectionSchema(
            name: suggestedName.isEmpty ? "Imported CSV" : suggestedName,
            subtitle: "Imported from CSV (\(bodyRows.count) items)",
            iconName: "tablecells.fill",
            accentHex: "#0D9488",
            defaultLayout: .table
        )

        var fields: [FieldDefinition] = []
        for (colIdx, rawHeader) in headerRow.enumerated() {
            let cleanHeader = rawHeader.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = cleanHeader.isEmpty ? "Column \(colIdx + 1)" : String(cleanHeader.prefix(80))
            let sampleCells = bodyRows.prefix(40).compactMap { row -> String? in
                guard colIdx < row.count else { return nil }
                let s = row[colIdx].trimmingCharacters(in: .whitespacesAndNewlines)
                return s.isEmpty ? nil : s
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
            fields.append(
                FieldDefinition(
                    collectionID: collection.id,
                    name: name,
                    kind: inferredKind,
                    sortOrder: colIdx,
                    isPrimaryTitle: colIdx == 0,
                    isSubtitle: colIdx == 1,
                    showInTable: true,
                    showInCard: colIdx < 4,
                    footerSummary: (inferredKind == .currency || inferredKind == .decimal || inferredKind == .integer) ? .sum : nil,
                    configuration: FieldConfiguration(
                        currencyCode: inferredKind == .currency ? "USD" : nil,
                        inlineOptions: inlineOptions
                    )
                )
            )
        }

        var docs: [DocumentRecord] = []
        for row in bodyRows {
            var values: [UUID: FieldValue] = [:]
            for (colIdx, field) in fields.enumerated() where colIdx < row.count {
                let parsed = FieldValue.parseCSVCell(row[colIdx], as: field.kind)
                if !parsed.isEmpty {
                    values[field.id] = parsed
                }
            }
            docs.append(DocumentRecord(collectionID: collection.id, values: values))
        }

        return ParsedCSVImport(collection: collection, fields: fields, documents: docs)
    }

    private static func inferFieldKind(header: String, samples: [String]) -> FieldKind {
        let lowerHeader = header.lowercased()
        if lowerHeader.contains("rating") || lowerHeader.contains("stars") {
            if samples.allSatisfy({ if let d = Double($0) { return (0...5).contains(d) }; return false }) {
                return .rating
            }
        }
        if lowerHeader.contains("price") || lowerHeader.contains("cost") || lowerHeader.contains("amount") || lowerHeader.contains("value") {
            if !samples.isEmpty && samples.allSatisfy({ !FieldValue.parseCSVCell($0, as: .currency).isEmpty }) {
                return .currency
            }
        }
        if lowerHeader.contains("url") || lowerHeader.contains("website") || lowerHeader.contains("link") {
            return .url
        }
        if lowerHeader.contains("email") {
            return .email
        }
        guard !samples.isEmpty else { return .text }

        let boolTokens: Set<String> = ["true", "false", "yes", "no", "0", "1"]
        if samples.allSatisfy({ boolTokens.contains($0.lowercased()) }) {
            return .checkbox
        }
        if samples.allSatisfy({ Int64($0) != nil }) {
            return .integer
        }
        if samples.allSatisfy({ Double($0) != nil }) {
            return .decimal
        }
        if samples.count >= 4 {
            let distinct = Set(samples)
            if distinct.count <= max(2, samples.count / 3) && distinct.allSatisfy({ $0.count <= 32 }) {
                return .select
            }
        }
        if samples.contains(where: { $0.count > 120 || $0.contains("\n") }) {
            return .multilineText
        }
        return .text
    }

    // MARK: - Lossless Workspace JSON Archive (.curiojson)

    public static func encodeWorkspaceArchive(_ archive: CurioWorkspaceArchive) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(archive)
    }

    public static func decodeWorkspaceArchive(_ data: Data) throws -> CurioWorkspaceArchive {
        guard data.count <= maxImportBytes else {
            throw CurioCodecError.payloadTooLarge(maxImportBytes)
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(CurioWorkspaceArchive.self, from: data)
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
        guard data.count <= maxImportBytes * 2,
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
        guard !trimmed.isEmpty else {
            throw CurioSecurityError.invalidKeyData
        }
        let plainJSON = try encodeWorkspaceArchive(archive)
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

    /// Decrypts and authenticates a `.curioarchive` backup using the user's passphrase or 28-character Decryption Key.
    public static func decodeEncryptedWorkspaceArchive(
        _ data: Data,
        secret: String
    ) throws -> CurioWorkspaceArchive {
        guard data.count <= maxImportBytes * 2 else {
            throw CurioCodecError.payloadTooLarge(maxImportBytes)
        }
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let envelope = try? JSONDecoder().decode(EncryptedArchiveEnvelope.self, from: data),
              envelope.magic == EncryptedArchiveEnvelope.magicHeader,
              let salt = Data(base64Encoded: envelope.saltBase64),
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
        if envelope.compression == "lzfse" {
            guard let decompressed = try? (decryptedPayload as NSData).decompressed(using: .lzfse) as Data else {
                throw CurioSecurityError.invalidBackupArchive
            }
            plainJSON = decompressed
        } else {
            plainJSON = decryptedPayload
        }
        return try decodeWorkspaceArchive(plainJSON)
    }
}
