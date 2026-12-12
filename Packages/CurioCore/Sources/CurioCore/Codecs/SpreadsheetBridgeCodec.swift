import Foundation

/// Multi-format spreadsheet & structured data export targets for Apple Numbers, Excel, Google Sheets, Markdown, and REST APIs.
public enum SpreadsheetExportFormat: String, Codable, CaseIterable, Sendable, Identifiable {
    case csvUTF8 = "csv"
    case csvExcelBOM = "csv_excel"
    case tsv = "tsv"
    case markdownTable = "markdown"
    case jsonRecords = "json"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .csvUTF8: return "CSV"
        case .csvExcelBOM: return "CSV"
        case .tsv: return "TSV"
        case .markdownTable: return "Markdown"
        case .jsonRecords: return "JSON"
        }
    }

    public var fileExtension: String {
        switch self {
        case .csvUTF8, .csvExcelBOM: return "csv"
        case .tsv: return "tsv"
        case .markdownTable: return "md"
        case .jsonRecords: return "json"
        }
    }

    public var mimeType: String {
        switch self {
        case .csvUTF8, .csvExcelBOM: return "text/csv; charset=utf-8"
        case .tsv: return "text/tab-separated-values; charset=utf-8"
        case .markdownTable: return "text/markdown; charset=utf-8"
        case .jsonRecords: return "application/json; charset=utf-8"
        }
    }
}

/// Deterministic plan produced when syncing a CSV/TSV spreadsheet into an existing Collection.
public struct SpreadsheetUpsertPlan: Sendable {
    public var insertedDocuments: [DocumentRecord]
    public var updatedDocuments: [DocumentRecord]
    public var createdFields: [FieldDefinition]
    public var skippedRowCount: Int

    public var totalTouchedCount: Int {
        insertedDocuments.count + updatedDocuments.count
    }
}

/// Bi-directional Spreadsheet (CSV / TSV / Numbers / Excel / Sheets) & JSON Data Bridge Codec.
public enum SpreadsheetBridgeCodec {

    // MARK: - Auto-Delimited Spreadsheet Parser (CSV, TSV, Semicolon)

    public static func detectDelimiter(in sample: String) -> Character {
        let firstLine: String = {
            var inQuotes = false
            var out = ""
            for ch in sample {
                if ch == "\"" { inQuotes.toggle() }
                if (ch == "\n" || ch == "\r") && !inQuotes { break }
                out.append(ch)
            }
            return out
        }()

        let tabs = firstLine.filter { $0 == "\t" }.count
        let commas = firstLine.filter { $0 == "," }.count
        let semis = firstLine.filter { $0 == ";" }.count

        if tabs > 0 && tabs >= commas && tabs >= semis {
            return "\t"
        }
        if semis > commas && commas == 0 {
            return ";"
        }
        return ","
    }

    public static func parseDelimitedRows(_ data: Data, explicitDelimiter: Character? = nil) throws -> [[String]] {
        guard data.count <= CSVAndJSONCodec.maxImportBytes else {
            throw CurioCodecError.payloadTooLarge(CSVAndJSONCodec.maxImportBytes)
        }
        guard var text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw CurioCodecError.invalidUTF8Encoding
        }
        if text.hasPrefix("\u{FEFF}") {
            text.removeFirst()
        }

        let delimiter = explicitDelimiter ?? detectDelimiter(in: String(text.prefix(4096)))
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
                } else if c == delimiter {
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
                        if rows.count > CSVAndJSONCodec.maxImportRows { break }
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

    // MARK: - Multi-Format Export (CSV, Excel BOM CSV, TSV, Markdown Table, JSON Records)

    public static func exportTable(
        collection: CollectionSchema,
        fields: [FieldDefinition],
        documents: [DocumentRecord],
        context: FormulaEvaluationContext,
        format: SpreadsheetExportFormat,
        includeShortID: Bool = true,
        neutralizeFormulas: Bool = true
    ) -> String {
        switch format {
        case .jsonRecords:
            let data = encodeJSONRecordsData(
                collection: collection,
                fields: fields,
                documents: documents,
                context: context
            )
            return String(data: data, encoding: .utf8) ?? "[]"

        case .markdownTable:
            return exportMarkdownTable(
                fields: fields,
                documents: documents,
                context: context,
                includeShortID: includeShortID
            )

        case .csvUTF8, .csvExcelBOM, .tsv:
            let delimiter: Character = (format == .tsv) ? "\t" : ","
            let body = exportDelimited(
                fields: fields,
                documents: documents,
                context: context,
                delimiter: delimiter,
                includeShortID: includeShortID,
                neutralizeFormulas: neutralizeFormulas
            )
            return format == .csvExcelBOM ? ("\u{FEFF}" + body) : body
        }
    }

    private static func exportDelimited(
        fields: [FieldDefinition],
        documents: [DocumentRecord],
        context: FormulaEvaluationContext,
        delimiter: Character,
        includeShortID: Bool,
        neutralizeFormulas: Bool
    ) -> String {
        let exportableFields = fields
            .sorted { $0.sortOrder < $1.sortOrder }
            .filter {
                $0.kind != .secret
                    && $0.kind != .image
                    && !($0.kind == .group && ($0.configuration.groupItemKind == .secret || $0.configuration.groupItemKind == .image))
            }

        let sep = String(delimiter)
        var headers: [String] = []
        if includeShortID {
            headers.append(escapeDelimitedCell("Short ID", delimiter: delimiter, neutralizeFormulas: false))
        }
        headers.append(contentsOf: exportableFields.map {
            escapeDelimitedCell($0.name, delimiter: delimiter, neutralizeFormulas: neutralizeFormulas)
        })

        var lines: [String] = [headers.joined(separator: sep)]

        for doc in documents {
            var rowCells: [String] = []
            if includeShortID {
                rowCells.append(escapeDelimitedCell(doc.shortID, delimiter: delimiter, neutralizeFormulas: false))
            }
            for field in exportableFields {
                let raw = formattedCellString(field: field, doc: doc, context: context)
                rowCells.append(escapeDelimitedCell(raw, delimiter: delimiter, neutralizeFormulas: neutralizeFormulas))
            }
            lines.append(rowCells.joined(separator: sep))
        }

        return lines.joined(separator: delimiter == "\t" ? "\n" : "\r\n")
    }

    private static func escapeDelimitedCell(
        _ raw: String,
        delimiter: Character,
        neutralizeFormulas: Bool
    ) -> String {
        let safe = neutralizeFormulas ? CSVAndJSONCodec.neutralizeFormulaInjection(raw) : raw
        if delimiter == "\t" {
            // For TSV clipboard paste into Numbers/Sheets/Excel, quote only if cell contains tabs, quotes, or newlines
            let needsQuotes = safe.contains("\t") || safe.contains("\"") || safe.contains("\n") || safe.contains("\r")
            guard needsQuotes else { return safe }
            return "\"\(safe.replacingOccurrences(of: "\"", with: "\"\""))\""
        } else {
            return CSVAndJSONCodec.escapeCSVField(raw, neutralizeFormulas: neutralizeFormulas)
        }
    }

    private static func exportMarkdownTable(
        fields: [FieldDefinition],
        documents: [DocumentRecord],
        context: FormulaEvaluationContext,
        includeShortID: Bool
    ) -> String {
        let exportableFields = fields
            .sorted { $0.sortOrder < $1.sortOrder }
            .filter {
                $0.kind != .secret
                    && $0.kind != .image
                    && !($0.kind == .group && ($0.configuration.groupItemKind == .secret || $0.configuration.groupItemKind == .image))
            }

        var headers = includeShortID ? ["Short ID"] : []
        headers.append(contentsOf: exportableFields.map { escapeMarkdownCell($0.name) })
        guard !headers.isEmpty else { return "" }

        var lines: [String] = []
        lines.append("| " + headers.joined(separator: " | ") + " |")
        lines.append("| " + headers.map { _ in "---" }.joined(separator: " | ") + " |")

        for doc in documents {
            var cells = includeShortID ? [escapeMarkdownCell(doc.shortID)] : []
            for field in exportableFields {
                cells.append(escapeMarkdownCell(formattedCellString(field: field, doc: doc, context: context)))
            }
            lines.append("| " + cells.joined(separator: " | ") + " |")
        }
        return lines.joined(separator: "\n")
    }

    private static func escapeMarkdownCell(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "|", with: "\\|")
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
    }

    public static func formattedCellString(
        field: FieldDefinition,
        doc: DocumentRecord,
        context: FormulaEvaluationContext
    ) -> String {
        switch field.kind {
        case .documentReference, .documents, .inverseRelationship:
            let linked = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: context)
            return linked.map { target in
                let targetFields = context.fieldsByCollection[target.collectionID] ?? []
                return target.primaryTitle(fields: targetFields)
            }.joined(separator: "; ")
        case .group:
            if field.configuration.groupItemKind == .secret || field.configuration.groupItemKind == .image {
                return ""
            }
            if field.configuration.groupItemKind == .documentReference {
                let linked = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: context)
                return linked.map { target in
                    let targetFields = context.fieldsByCollection[target.collectionID] ?? []
                    return target.primaryTitle(fields: targetFields)
                }.joined(separator: " • ")
            }
            return (doc.values[field.id] ?? .empty).scrubbedForPlaintextExport.formatted(for: field)
        case .formula, .summary:
            let computed = FormulaAndSummaryEngine.evaluateField(field, for: doc, in: context)
            return computed.formatted(for: field)
        case .secret, .image:
            return ""
        default:
            return (doc.values[field.id] ?? .empty).scrubbedForPlaintextExport.stringValue
        }
    }

    // MARK: - Human-Readable JSON Records Export (Data Bridge API & Shortcuts)

    public static func encodeJSONRecordsData(
        collection: CollectionSchema,
        fields: [FieldDefinition],
        documents: [DocumentRecord],
        context: FormulaEvaluationContext
    ) -> Data {
        let sortedFields = fields
            .sorted { $0.sortOrder < $1.sortOrder }
            .filter { $0.kind != .secret && !($0.kind == .group && $0.configuration.groupItemKind == .secret) }

        let iso = ISO8601DateFormatter()
        let rows: [[String: Any]] = documents.map { doc in
            var fieldDict: [String: Any] = [:]
            for field in sortedFields {
                switch field.kind {
                case .formula, .summary:
                    let evaluated = FormulaAndSummaryEngine.evaluateField(field, for: doc, in: context)
                    if let num = evaluated.numericValue {
                        fieldDict[field.name] = num
                    } else {
                        fieldDict[field.name] = evaluated.formatted(for: field)
                    }
                case .documentReference, .documents, .inverseRelationship:
                    let linked = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: context)
                    fieldDict[field.name] = linked.map { target in
                        let tf = context.fieldsByCollection[target.collectionID] ?? []
                        return [
                            "shortID": target.shortID,
                            "title": target.primaryTitle(fields: tf)
                        ]
                    }
                case .group:
                    if field.configuration.groupItemKind == .documentReference {
                        let linked = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: context)
                        fieldDict[field.name] = linked.map { target in
                            let tf = context.fieldsByCollection[target.collectionID] ?? []
                            return [
                                "shortID": target.shortID,
                                "title": target.primaryTitle(fields: tf)
                            ]
                        }
                    } else if case .group(let items) = doc.values[field.id]?.scrubbedForPlaintextExport {
                        fieldDict[field.name] = items.filter { !$0.isEmpty }.map { item -> Any in
                            if case .media(let ref) = item {
                                return ref.originalFilename
                            }
                            return jsonPrimitive(for: item, iso: iso)
                        }
                    } else {
                        fieldDict[field.name] = [Any]()
                    }
                case .image:
                    if case .media(let ref) = doc.values[field.id] {
                        fieldDict[field.name] = ref.originalFilename
                    } else {
                        fieldDict[field.name] = NSNull()
                    }
                default:
                    fieldDict[field.name] = jsonPrimitive(for: doc.values[field.id] ?? .empty, iso: iso)
                }
            }

            return [
                "uuid": doc.id.uuidString,
                "shortID": doc.shortID,
                "collection": collection.name,
                "title": doc.primaryTitle(fields: sortedFields),
                "pinned": doc.isFavorite,
                "updatedAt": iso.string(from: doc.updatedAt),
                "url": "curio://document?id=\(doc.shortID)",
                "fields": fieldDict
            ]
        }

        return (try? JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys])) ?? Data("[]".utf8)
    }

    private static func jsonPrimitive(for value: FieldValue, iso: ISO8601DateFormatter) -> Any {
        switch value {
        case .empty, .secret, .media:
            return NSNull()
        case .text(let s), .select(let s), .color(let s):
            return s
        case .integer(let i):
            return i
        case .decimal(let d):
            return d
        case .boolean(let b):
            return b
        case .date(let dt):
            return iso.string(from: dt)
        case .timeInterval(let sec):
            return sec
        case .multiSelect(let arr):
            return arr
        case .documentRef(let id):
            return id.uuidString
        case .documentRefs(let ids):
            return ids.map(\.uuidString)
        case .group(let items):
            return items.compactMap { item -> Any? in
                if case .secret = item { return nil }
                if item.isEmpty { return nil }
                return jsonPrimitive(for: item, iso: iso)
            }
        }
    }

    // MARK: - Smart Spreadsheet Sync / Upsert into Existing Collection

    /// Plans an idempotent spreadsheet sync into `collection`:
    /// - Matches existing rows by `Short ID` / `UUID` column first, falling back to case-insensitive Primary Title match.
    /// - Updates matched documents in-place (preserving `UUID`, `shortID`, `createdAt`, `isFavorite`, and untouched fields).
    /// - Inserts unmatched rows as new documents.
    /// - Optionally creates new `FieldDefinition`s for unrecognized non-computed spreadsheet headers.
    public static func planSpreadsheetUpsert(
        data: Data,
        into collection: CollectionSchema,
        existingFields: [FieldDefinition],
        existingDocuments: [DocumentRecord],
        context: FormulaEvaluationContext,
        addNewColumns: Bool = true
    ) throws -> SpreadsheetUpsertPlan {
        let rows = try parseDelimitedRows(data)
        guard let rawHeaders = rows.first, !rawHeaders.isEmpty else {
            throw CurioCodecError.emptyTable
        }
        let bodyRows = Array(rows.dropFirst())

        var workingFields = existingFields.sorted { $0.sortOrder < $1.sortOrder }
        var createdFields: [FieldDefinition] = []

        enum ColumnBinding {
            case shortID
            case uuid
            case pinned
            case field(FieldDefinition)
            case ignored
        }

        var bindings: [ColumnBinding] = []
        for (colIdx, rawH) in rawHeaders.enumerated() {
            let clean = rawH.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalized = clean.lowercased().replacingOccurrences(of: "_", with: " ")

            if normalized == "short id" || normalized == "shortid" {
                bindings.append(.shortID)
                continue
            }
            if normalized == "uuid" || normalized == "document uuid" {
                bindings.append(.uuid)
                continue
            }
            if normalized == "pinned" || normalized == "favorite" {
                bindings.append(.pinned)
                continue
            }
            if clean.isEmpty {
                bindings.append(.ignored)
                continue
            }

            if let match = workingFields.first(where: { $0.name.caseInsensitiveCompare(clean) == .orderedSame }) {
                if match.kind.isComputed || match.kind == .secret || match.kind == .image {
                    bindings.append(.ignored)
                } else {
                    bindings.append(.field(match))
                }
            } else if addNewColumns {
                let samples = bodyRows.prefix(30).compactMap { r -> String? in
                    guard colIdx < r.count else { return nil }
                    let s = r[colIdx].trimmingCharacters(in: .whitespacesAndNewlines)
                    return s.isEmpty ? nil : s
                }
                let inferred = inferSimpleKind(header: clean, samples: samples)
                let newField = FieldDefinition(
                    collectionID: collection.id,
                    name: String(clean.prefix(80)),
                    kind: inferred,
                    sortOrder: workingFields.count,
                    isPrimaryTitle: workingFields.isEmpty,
                    showInTable: true,
                    showInCard: workingFields.count < 4
                )
                workingFields.append(newField)
                createdFields.append(newField)
                bindings.append(.field(newField))
            } else {
                bindings.append(.ignored)
            }
        }

        let primaryTitleField = workingFields.first(where: \.isPrimaryTitle) ?? workingFields.first
        var docsByShortID: [String: DocumentRecord] = Dictionary(
            uniqueKeysWithValues: existingDocuments.map { ($0.shortID.uppercased(), $0) }
        )
        let docsByUUID: [UUID: DocumentRecord] = Dictionary(
            uniqueKeysWithValues: existingDocuments.map { ($0.id, $0) }
        )
        var docsByTitle: [String: DocumentRecord] = [:]
        if let primaryTitleField {
            for doc in existingDocuments {
                let titleKey = doc.values[primaryTitleField.id]?.stringValue
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased() ?? ""
                if !titleKey.isEmpty && docsByTitle[titleKey] == nil {
                    docsByTitle[titleKey] = doc
                }
            }
        }

        var inserted: [DocumentRecord] = []
        var updatedByID: [UUID: DocumentRecord] = [:]
        var skipped = 0

        for row in bodyRows {
            var rowShortID: String?
            var rowUUID: UUID?
            var rowPinned: Bool?
            var incomingCells: [(FieldDefinition, String)] = []

            for (colIdx, binding) in bindings.enumerated() where colIdx < row.count {
                let cell = row[colIdx].trimmingCharacters(in: .whitespacesAndNewlines)
                switch binding {
                case .shortID:
                    if !cell.isEmpty { rowShortID = cell.uppercased() }
                case .uuid:
                    if let u = UUID(uuidString: cell) { rowUUID = u }
                case .pinned:
                    if !cell.isEmpty {
                        rowPinned = ["true", "yes", "1", "pinned"].contains(cell.lowercased())
                    }
                case .field(let f):
                    incomingCells.append((f, cell))
                case .ignored:
                    break
                }
            }

            let hasAnyContent = incomingCells.contains { !$0.1.isEmpty }
            guard hasAnyContent else {
                skipped += 1
                continue
            }

            // Locate existing document if matching by UUID, Short ID, or Primary Title
            var matchedDoc: DocumentRecord?
            if let u = rowUUID, let hit = updatedByID[u] ?? docsByUUID[u] {
                matchedDoc = hit
            } else if let sid = rowShortID, let hit = docsByShortID[sid] {
                matchedDoc = updatedByID[hit.id] ?? hit
            } else if let primaryTitleField,
                      let titlePair = incomingCells.first(where: { $0.0.id == primaryTitleField.id }),
                      !titlePair.1.isEmpty,
                      let hit = docsByTitle[titlePair.1.lowercased()] {
                matchedDoc = updatedByID[hit.id] ?? hit
            }

            if var existing = matchedDoc {
                for (field, rawText) in incomingCells {
                    existing.values[field.id] = resolveIncomingFieldValue(rawText, for: field, in: context)
                }
                if let rowPinned {
                    existing.isFavorite = rowPinned
                }
                existing.updatedAt = Date()
                updatedByID[existing.id] = existing
                docsByShortID[existing.shortID.uppercased()] = existing
            } else {
                var newValues: [UUID: FieldValue] = [:]
                for (field, rawText) in incomingCells where !rawText.isEmpty {
                    let parsed = resolveIncomingFieldValue(rawText, for: field, in: context)
                    if !parsed.isEmpty {
                        newValues[field.id] = parsed
                    }
                }
                var fresh = DocumentRecord(
                    shortID: rowShortID?.count == 6 ? rowShortID! : nil,
                    collectionID: collection.id,
                    isFavorite: rowPinned ?? false,
                    values: newValues
                )
                if docsByShortID[fresh.shortID.uppercased()] != nil {
                    fresh.shortID = DocumentRecord.generateRandomShortID()
                }
                inserted.append(fresh)
                docsByShortID[fresh.shortID.uppercased()] = fresh
                if let primaryTitleField,
                   let t = newValues[primaryTitleField.id]?.stringValue.lowercased(),
                   !t.isEmpty {
                    docsByTitle[t] = fresh
                }
            }
        }

        return SpreadsheetUpsertPlan(
            insertedDocuments: inserted,
            updatedDocuments: Array(updatedByID.values),
            createdFields: createdFields,
            skippedRowCount: skipped
        )
    }

    // MARK: - Flexible Key=Value / JSON Assignment Parser (Shortcuts & Data Bridge API)

    /// Parses either a JSON object (`{"Amount": 12.99, "Duration": "Month"}`) OR newline/semicolon-separated
    /// `Key = Value` / `Key: Value` pairs into clean string assignments.
    public static func parseKeyValueAssignments(_ rawInput: String) -> [String: String] {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [:] }

        if trimmed.hasPrefix("{"),
           let data = trimmed.data(using: .utf8),
           let jsonObj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            var out: [String: String] = [:]
            for (k, v) in jsonObj {
                out[k] = stringifyJSONValue(v)
            }
            return out
        }

        var result: [String: String] = [:]
        let lines = trimmed.components(separatedBy: CharacterSet.newlines)
        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            if let eqRange = line.range(of: "=") {
                let k = String(line[..<eqRange.lowerBound]).trimmingCharacters(in: .whitespaces)
                let v = String(line[eqRange.upperBound...]).trimmingCharacters(in: .whitespaces)
                if !k.isEmpty { result[k] = v }
            } else if let colonRange = line.range(of: ":") {
                let k = String(line[..<colonRange.lowerBound]).trimmingCharacters(in: .whitespaces)
                let v = String(line[colonRange.upperBound...]).trimmingCharacters(in: .whitespaces)
                if !k.isEmpty { result[k] = v }
            }
        }
        return result
    }

    public static func stringifyJSONValue(_ value: Any) -> String {
        if value is NSNull { return "" }
        if let s = value as? String { return s }
        if let b = value as? Bool { return b ? "true" : "false" }
        if let n = value as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() {
                return n.boolValue ? "true" : "false"
            }
            return n.stringValue
        }
        if let arr = value as? [Any] {
            return arr.map { stringifyJSONValue($0) }.filter { !$0.isEmpty }.joined(separator: ", ")
        }
        return "\(value)"
    }

    /// Converts a user/spreadsheet string into a typed `FieldValue`, resolving cross-collection links by Short ID or Title.
    public static func resolveIncomingFieldValue(
        _ rawText: String,
        for field: FieldDefinition,
        in context: FormulaEvaluationContext
    ) -> FieldValue {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }

        switch field.kind {
        case .documentReference:
            if let targetID = resolveTargetDocumentID(trimmed, targetCollectionID: field.configuration.targetCollectionID, in: context) {
                return .documentRef(targetID)
            }
            return .empty

        case .documents:
            let parts = trimmed
                .split(whereSeparator: { $0 == ";" || $0 == "," })
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let ids = parts.compactMap {
                resolveTargetDocumentID($0, targetCollectionID: field.configuration.targetCollectionID, in: context)
            }
            return ids.isEmpty ? .empty : .documentRefs(ids)

        case .group:
            let itemField = field.syntheticGroupItemField()
            if itemField.kind == .secret || itemField.kind == .image {
                return .empty
            }
            let rawParts: [String]
            if trimmed.contains("•") {
                rawParts = trimmed.components(separatedBy: "•")
            } else if trimmed.contains(";") {
                rawParts = trimmed.components(separatedBy: ";")
            } else {
                rawParts = [trimmed]
            }
            let parsedItems = rawParts
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .map { resolveIncomingFieldValue($0, for: itemField, in: context) }
                .filter { !$0.isEmpty }
            guard !parsedItems.isEmpty else { return .empty }
            return .group(field.normalizedGroupItems(from: .group(parsedItems)))

        default:
            return FieldValue.parseCSVCell(trimmed, as: field.kind)
        }
    }

    private static func resolveTargetDocumentID(
        _ token: String,
        targetCollectionID: UUID?,
        in context: FormulaEvaluationContext
    ) -> UUID? {
        if let uuid = UUID(uuidString: token), context.documentsByID[uuid] != nil {
            return uuid
        }
        let upper = token.uppercased()
        if let byShortID = context.documentsByID.values.first(where: {
            (targetCollectionID == nil || $0.collectionID == targetCollectionID) && $0.shortID.uppercased() == upper
        }) {
            return byShortID.id
        }
        if let byTitle = context.documentsByID.values.first(where: { doc in
            guard targetCollectionID == nil || doc.collectionID == targetCollectionID else { return false }
            let tf = context.fieldsByCollection[doc.collectionID] ?? []
            return doc.primaryTitle(fields: tf).caseInsensitiveCompare(token) == .orderedSame
        }) {
            return byTitle.id
        }
        return nil
    }

    private static func inferSimpleKind(header: String, samples: [String]) -> FieldKind {
        let lower = header.lowercased()
        if lower.contains("url") || lower.contains("link") || lower.contains("website") { return .url }
        if lower.contains("email") { return .email }
        if lower.contains("price") || lower.contains("cost") || lower.contains("amount") { return .currency }
        guard !samples.isEmpty else { return .text }
        if samples.allSatisfy({ ["true", "false", "yes", "no"].contains($0.lowercased()) }) { return .checkbox }
        if samples.allSatisfy({ Int64($0) != nil }) { return .integer }
        if samples.allSatisfy({ Double($0) != nil }) { return .decimal }
        return .text
    }
}
