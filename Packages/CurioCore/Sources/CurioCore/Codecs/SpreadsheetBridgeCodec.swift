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
        var inQuotes = false
        var atCellStart = true
        var tabs = 0
        var commas = 0
        var semis = 0

        let scalars = Array(sample.unicodeScalars)
        var i = 0
        while i < scalars.count {
            let s = scalars[i]
            if inQuotes {
                if s == "\"" {
                    if i + 1 < scalars.count && scalars[i + 1] == "\"" {
                        i += 2
                        continue
                    } else {
                        inQuotes = false
                        atCellStart = false
                    }
                }
            } else {
                if s == "\"" && atCellStart {
                    inQuotes = true
                    atCellStart = false
                } else if s == "\t" {
                    tabs += 1
                    atCellStart = true
                } else if s == "," {
                    commas += 1
                    atCellStart = true
                } else if s == ";" {
                    semis += 1
                    atCellStart = true
                } else if s == "\n" || s == "\r" {
                    break
                } else {
                    atCellStart = false
                }
            }
            i += 1
        }

        if tabs > 0 && tabs >= commas && tabs >= semis {
            return "\t"
        }
        if semis > commas {
            return ";"
        }
        return ","
    }

    public static func parseDelimitedRows(_ data: Data, explicitDelimiter: Character? = nil) throws -> [[String]] {
        let text = try CSVAndJSONCodec.decodeSpreadsheetText(data)

        let delimiter = explicitDelimiter ?? detectDelimiter(in: String(text.prefix(4096)))
        let delimiterScalar = delimiter.unicodeScalars.first ?? ","
        var rows: [[String]] = []
        var currentRow: [String] = []
        var currentCell = String.UnicodeScalarView()
        var inQuotes = false
        var atCellStart = true

        let scalars = Array(text.unicodeScalars)
        var i = 0
        while i < scalars.count {
            let s = scalars[i]
            if inQuotes {
                if s == "\"" {
                    if i + 1 < scalars.count && scalars[i + 1] == "\"" {
                        currentCell.append("\"")
                        i += 2
                        continue
                    } else {
                        inQuotes = false
                        atCellStart = false
                    }
                } else {
                    currentCell.append(s)
                }
            } else {
                if s == "\"" && atCellStart {
                    inQuotes = true
                    atCellStart = false
                } else if s == delimiterScalar {
                    currentRow.append(String(currentCell))
                    currentCell.removeAll(keepingCapacity: true)
                    atCellStart = true
                } else if s == "\r" || s == "\n" {
                    if s == "\r" && i + 1 < scalars.count && scalars[i + 1] == "\n" {
                        i += 1
                    }
                    currentRow.append(String(currentCell))
                    currentCell.removeAll(keepingCapacity: true)
                    atCellStart = true
                    if currentRow.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                        rows.append(currentRow)
                        if rows.count > CSVAndJSONCodec.maxImportRows {
                            currentRow.removeAll()
                            break
                        }
                    }
                    currentRow.removeAll(keepingCapacity: true)
                } else {
                    currentCell.append(s)
                    atCellStart = false
                }
            }
            i += 1
        }

        if !currentCell.isEmpty || !currentRow.isEmpty {
            currentRow.append(String(currentCell))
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
                    && !($0.kind == .group && $0.configuration.groupItemKind == .secret)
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
                    && !($0.kind == .group && $0.configuration.groupItemKind == .secret)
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
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "|", with: "\\|")
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\u{0085}", with: " ")
            .replacingOccurrences(of: "\u{2028}", with: " ")
            .replacingOccurrences(of: "\u{2029}", with: " ")
    }

    public static func formattedCellString(
        field: FieldDefinition,
        doc: DocumentRecord,
        context: FormulaEvaluationContext
    ) -> String {
        switch field.kind {
        case .secret:
            return ""
        case .documentReference, .documents, .inverseRelationship:
            let linked = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: context)
            if linked.count <= 1 {
                guard let target = linked.first else { return "" }
                let targetFields = context.fieldsByCollection[target.collectionID] ?? []
                return target.primaryTitle(fields: targetFields)
            }
            return linked.map { target in
                let targetFields = context.fieldsByCollection[target.collectionID] ?? []
                let title = target.primaryTitle(fields: targetFields)
                if title.contains(";") || title.hasPrefix("\"") || title.hasSuffix("\"") {
                    return "\"\(title.replacingOccurrences(of: "\"", with: "\"\""))\""
                }
                return title
            }.joined(separator: "; ")
        case .group:
            let itemKind = field.configuration.groupItemKind ?? .text
            if itemKind == .secret {
                return ""
            }
            if itemKind == .documentReference {
                let linked = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: context)
                return linked.map { target in
                    let targetFields = context.fieldsByCollection[target.collectionID] ?? []
                    return FieldValue.quoteGroupExportTokenIfNeeded(target.primaryTitle(fields: targetFields))
                }
                .filter { !$0.isEmpty }
                .joined(separator: " • ")
            }
            guard case .group(let items) = (doc.values[field.id] ?? .empty).scrubbedForPlaintextExport else {
                return ""
            }
            let itemField = field.syntheticGroupItemField()
            return items.compactMap { item -> String? in
                guard !item.isEmpty else { return nil }
                let rendered = exportScalarCellString(item, for: itemField, inGroup: true)
                return rendered.isEmpty ? nil : FieldValue.quoteGroupExportTokenIfNeeded(rendered)
            }.joined(separator: " • ")
        case .formula, .summary:
            let computed = FormulaAndSummaryEngine.evaluateField(field, for: doc, in: context)
            if case .date(let d) = computed {
                return FieldValue.formatISODateOnly(d)
            }
            if field.configuration.formulaFormat == nil && (field.configuration.currencyCode ?? "").isEmpty {
                if case .decimal(let d) = computed {
                    return FieldValue.canonicalDecimalExportString(d)
                }
                if case .currency(let dec) = computed {
                    return FieldValue.canonicalCurrencyExportString(dec)
                }
            }
            return computed.formatted(for: field)
        default:
            let val = (doc.values[field.id] ?? .empty).scrubbedForPlaintextExport
            return exportScalarCellString(val, for: field, inGroup: false)
        }
    }

    private static func exportScalarCellString(
        _ value: FieldValue,
        for field: FieldDefinition,
        inGroup: Bool
    ) -> String {
        guard !value.isEmpty else { return "" }
        switch field.kind {
        case .secret:
            return ""
        case .date:
            if case .date(let d) = value {
                return FieldValue.formatISODateOnly(d)
            }
            return value.stringValue
        case .decimal:
            switch value {
            case .decimal(let d):
                return FieldValue.canonicalDecimalExportString(d)
            case .currency(let dec):
                return dec.isNaN ? "" : FieldValue.canonicalDecimalString(dec)
            case .integer(let i):
                return String(i)
            default:
                return value.stringValue
            }
        case .currency:
            switch value {
            case .currency(let dec):
                return FieldValue.canonicalCurrencyExportString(dec)
            case .decimal(let d):
                if let dec = FieldValue.exactDecimal(from: d) {
                    return FieldValue.canonicalCurrencyExportString(dec)
                }
                return FieldValue.canonicalDecimalExportString(d)
            case .integer(let i):
                return FieldValue.canonicalCurrencyExportString(Decimal(i))
            default:
                return value.stringValue
            }
        case .image, .attachment:
            switch value {
            case .media(let ref):
                return ref.originalFilename
            case .text(let pending):
                if field.kind == .image {
                    if let url = FieldValue.normalizedRemoteImageURL(from: pending) {
                        return url.absoluteString
                    }
                    if FieldValue.decodeInlineDataImageURI(pending) != nil {
                        return pending
                    }
                }
                return ""
            default:
                return ""
            }
        default:
            return inGroup ? value.formatted(for: field) : value.stringValue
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

        var usedFieldKeys = Set<String>()
        let keyedFields: [(field: FieldDefinition, key: String)] = sortedFields.map { field in
            let base = field.name.isEmpty ? field.id.uuidString : field.name
            var candidate = base
            var dupIdx = 2
            while !usedFieldKeys.insert(candidate).inserted {
                candidate = "\(base) (\(dupIdx))"
                dupIdx += 1
            }
            return (field, candidate)
        }

        let iso = ISO8601DateFormatter()
        let rows: [[String: Any]] = documents.map { doc in
            var fieldDict: [String: Any] = [:]
            for (field, key) in keyedFields {
                switch field.kind {
                case .formula, .summary:
                    let evaluated = FormulaAndSummaryEngine.evaluateField(field, for: doc, in: context)
                    if let fmt = field.configuration.formulaFormat, (fmt == "percent" || fmt == "currency") {
                        fieldDict[key] = evaluated.isEmpty ? NSNull() : evaluated.formatted(for: field)
                    } else if field.configuration.formulaFormat == "integer",
                              case .decimal(let d) = evaluated {
                        fieldDict[key] = d.isFinite ? FieldValue.clampedInt64(d.rounded()) : NSNull()
                    } else if field.configuration.formulaFormat == "integer",
                              case .currency(let dec) = evaluated, !dec.isNaN {
                        let dbl = NSDecimalNumber(decimal: dec).doubleValue
                        fieldDict[key] = dbl.isFinite ? FieldValue.clampedInt64(dbl.rounded()) : NSNull()
                    } else {
                        fieldDict[key] = jsonPrimitive(for: evaluated, iso: iso)
                    }
                case .documentReference, .documents, .inverseRelationship:
                    let linked = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: context)
                    fieldDict[key] = linked.map { target in
                        let tf = context.fieldsByCollection[target.collectionID] ?? []
                        return [
                            "shortID": target.shortID,
                            "title": target.primaryTitle(fields: tf)
                        ]
                    }
                case .group:
                    if field.configuration.groupItemKind == .documentReference {
                        let linked = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: context)
                        fieldDict[key] = linked.map { target in
                            let tf = context.fieldsByCollection[target.collectionID] ?? []
                            return [
                                "shortID": target.shortID,
                                "title": target.primaryTitle(fields: tf)
                            ]
                        }
                    } else if field.configuration.groupItemKind == .image || field.configuration.groupItemKind == .attachment,
                              case .group(let items) = doc.values[field.id]?.scrubbedForPlaintextExport {
                        fieldDict[key] = items.compactMap { item -> Any? in
                            if case .media(let ref) = item {
                                return ref.originalFilename
                            }
                            if field.configuration.groupItemKind == .image, case .text(let pending) = item {
                                if let url = FieldValue.normalizedRemoteImageURL(from: pending) {
                                    return url.absoluteString
                                }
                                if FieldValue.decodeInlineDataImageURI(pending) != nil {
                                    return pending
                                }
                            }
                            return nil
                        }
                    } else if case .group(let items) = doc.values[field.id]?.scrubbedForPlaintextExport {
                        fieldDict[key] = items.filter { !$0.isEmpty }.map { item -> Any in
                            if case .media(let ref) = item {
                                return ref.originalFilename
                            }
                            return jsonPrimitive(for: item, iso: iso)
                        }
                    } else {
                        fieldDict[key] = [Any]()
                    }
                case .image, .attachment:
                    if case .media(let ref) = doc.values[field.id] {
                        fieldDict[key] = ref.originalFilename
                    } else if field.kind == .image, case .text(let pending) = doc.values[field.id] {
                        if let url = FieldValue.normalizedRemoteImageURL(from: pending) {
                            fieldDict[key] = url.absoluteString
                        } else if FieldValue.decodeInlineDataImageURI(pending) != nil {
                            fieldDict[key] = pending
                        } else {
                            fieldDict[key] = NSNull()
                        }
                    } else {
                        fieldDict[key] = NSNull()
                    }
                default:
                    fieldDict[key] = jsonPrimitive(for: doc.values[field.id] ?? .empty, iso: iso)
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

        let safeRows = FieldValue.sanitizeJSONValue(rows)
        return (try? JSONSerialization.data(withJSONObject: safeRows, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])) ?? Data("[]".utf8)
    }

    private static func jsonPrimitive(for value: FieldValue, iso: ISO8601DateFormatter) -> Any {
        switch value {
        case .empty, .secret:
            return NSNull()
        case .media(let ref):
            return ref.originalFilename
        case .text(let s), .select(let s), .color(let s):
            return s
        case .address(let addr):
            if addr.isEmpty { return NSNull() }
            if addr.hasValidCoordinates || addr.label != nil {
                var obj: [String: Any] = ["address": addr.displayAddressBody]
                if let label = addr.label { obj["label"] = label }
                if addr.hasValidCoordinates, let lat = addr.latitude, let lon = addr.longitude {
                    obj["latitude"] = lat
                    obj["longitude"] = lon
                }
                return obj
            }
            return addr.singleLineSummary
        case .integer(let i):
            return i
        case .decimal(let d):
            return d.isFinite ? d : NSNull()
        case .currency(let dec):
            return dec.isNaN ? NSNull() : NSDecimalNumber(decimal: dec)
        case .boolean(let b):
            return b
        case .date(let dt):
            return iso.string(from: dt)
        case .timeInterval(let sec):
            return sec.isFinite ? sec : NSNull()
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
        var claimedFieldIDs = Set<UUID>()
        var claimedMetadataKeys = Set<String>()

        for (colIdx, rawH) in rawHeaders.enumerated() {
            let trimmedH = rawH
                .replacingOccurrences(of: "\u{FEFF}", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let unescapedH = FieldValue.stripFormulaEscapePrefix(trimmedH)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let clean = String(unescapedH.prefix(80)).trimmingCharacters(in: .whitespacesAndNewlines)
            let normalized = clean.lowercased().replacingOccurrences(of: "_", with: " ")

            if normalized == "short id" || normalized == "shortid" {
                bindings.append(claimedMetadataKeys.insert("shortID").inserted ? .shortID : .ignored)
                continue
            }
            if normalized == "uuid" || normalized == "document uuid" {
                bindings.append(claimedMetadataKeys.insert("uuid").inserted ? .uuid : .ignored)
                continue
            }
            if normalized == "pinned" || normalized == "favorite" {
                bindings.append(claimedMetadataKeys.insert("pinned").inserted ? .pinned : .ignored)
                continue
            }
            if clean.isEmpty {
                bindings.append(.ignored)
                continue
            }

            // Compute disambiguated column name if an earlier column in this spreadsheet already claimed the base name
            var candidateName = clean
            var dupIdx = 2
            while let alreadyClaimed = workingFields.first(where: {
                ($0.name.caseInsensitiveCompare(candidateName) == .orderedSame
                    || (candidateName == clean && $0.name.caseInsensitiveCompare(unescapedH) == .orderedSame))
                    && claimedFieldIDs.contains($0.id)
            }) {
                _ = alreadyClaimed
                let suffix = " (\(dupIdx))"
                candidateName = String(clean.prefix(max(1, 80 - suffix.count))) + suffix
                dupIdx += 1
            }

            if let match = workingFields.first(where: {
                !claimedFieldIDs.contains($0.id)
                    && ($0.name.caseInsensitiveCompare(candidateName) == .orderedSame
                        || (candidateName == clean && $0.name.caseInsensitiveCompare(unescapedH) == .orderedSame))
            }) {
                claimedFieldIDs.insert(match.id)
                if match.kind.isComputed || match.kind == .secret || (match.kind == .group && match.configuration.groupItemKind == .secret) {
                    bindings.append(.ignored)
                } else {
                    bindings.append(.field(match))
                }
            } else if addNewColumns {
                let samples = bodyRows.compactMap { r -> String? in
                    guard colIdx < r.count else { return nil }
                    let s = FieldValue.stripFormulaEscapePrefix(
                        r[colIdx].trimmingCharacters(in: .whitespacesAndNewlines)
                    ).trimmingCharacters(in: .whitespacesAndNewlines)
                    return s.isEmpty ? nil : s
                }
                let inferred = inferSimpleKind(header: candidateName, samples: samples)
                let shouldBeCover = inferred == .image && !workingFields.contains(where: { $0.isCoverImage || $0.kind == .image })
                let existingListFieldCount = workingFields.filter {
                    $0.kind != .image && $0.kind != .secret && ($0.isPrimaryTitle || $0.showInTable)
                }.count
                let showInListDefault = (inferred != .image && inferred != .secret && existingListFieldCount < 3)
                let newField = FieldDefinition(
                    collectionID: collection.id,
                    name: candidateName,
                    kind: inferred,
                    sortOrder: workingFields.count,
                    isPrimaryTitle: workingFields.isEmpty && inferred != .image,
                    isCoverImage: shouldBeCover,
                    showInTable: showInListDefault,
                    showInCard: shouldBeCover || showInListDefault,
                    configuration: FieldConfiguration(
                        currencyCode: inferred == .currency ? "USD" : nil
                    )
                )
                workingFields.append(newField)
                createdFields.append(newField)
                claimedFieldIDs.insert(newField.id)
                bindings.append(.field(newField))
            } else {
                bindings.append(.ignored)
            }
        }

        let primaryTitleField = workingFields.first(where: \.isPrimaryTitle) ?? workingFields.first
        let preExistingIDs = Set(existingDocuments.map(\.id))
        var docsByShortID: [String: DocumentRecord] = Dictionary(
            existingDocuments.map { ($0.shortID.uppercased(), $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let docsByUUID: [UUID: DocumentRecord] = Dictionary(
            existingDocuments.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var reservedShortIDs = Set(existingDocuments.map { $0.shortID.uppercased() })
        for doc in context.documentsByID.values {
            reservedShortIDs.insert(doc.shortID.uppercased())
        }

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

        var insertedOrder: [UUID] = []
        var insertedByID: [UUID: DocumentRecord] = [:]
        var updatedByID: [UUID: DocumentRecord] = [:]
        var pendingRelationshipCells: [(docID: UUID, field: FieldDefinition, rawText: String)] = []
        var skipped = 0

        func latestSnapshot(for id: UUID) -> DocumentRecord? {
            insertedByID[id] ?? updatedByID[id] ?? docsByUUID[id]
        }

        func isRelationshipField(_ field: FieldDefinition) -> Bool {
            field.kind == .documentReference
                || field.kind == .documents
                || (field.kind == .group && field.configuration.groupItemKind == .documentReference)
        }

        for row in bodyRows {
            var rowShortID: String?
            var rowUUID: UUID?
            var rowPinned: Bool?
            var incomingCells: [(FieldDefinition, String)] = []

            for (colIdx, binding) in bindings.enumerated() where colIdx < row.count {
                let cell = row[colIdx].trimmingCharacters(in: .whitespacesAndNewlines)
                switch binding {
                case .shortID:
                    let cleanSID = FieldValue.stripFormulaEscapePrefix(cell).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !cleanSID.isEmpty { rowShortID = cleanSID.uppercased() }
                case .uuid:
                    let cleanUUID = FieldValue.stripFormulaEscapePrefix(cell).trimmingCharacters(in: .whitespacesAndNewlines)
                    if let u = UUID(uuidString: cleanUUID) { rowUUID = u }
                case .pinned:
                    let cleanPin = FieldValue.stripFormulaEscapePrefix(cell).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !cleanPin.isEmpty {
                        rowPinned = ["true", "yes", "1", "pinned"].contains(cleanPin.lowercased())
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

            // Locate existing or earlier intra-batch document by UUID, Short ID, or Primary Title
            var matchedDoc: DocumentRecord?
            if let u = rowUUID, let hit = latestSnapshot(for: u) {
                matchedDoc = hit
            } else if let sid = rowShortID, let hit = docsByShortID[sid] {
                matchedDoc = latestSnapshot(for: hit.id) ?? hit
            } else if let primaryTitleField,
                      let titlePair = incomingCells.first(where: { $0.0.id == primaryTitleField.id }),
                      !titlePair.1.isEmpty {
                let titleKey = FieldValue.stripFormulaEscapePrefix(titlePair.1)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                if !titleKey.isEmpty, let hit = docsByTitle[titleKey] {
                    matchedDoc = latestSnapshot(for: hit.id) ?? hit
                }
            }

            if var existing = matchedDoc {
                let previousTitleKey: String? = primaryTitleField.flatMap { pf in
                    let k = existing.values[pf.id]?.stringValue
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .lowercased() ?? ""
                    return k.isEmpty ? nil : k
                }

                for (field, rawText) in incomingCells {
                    if isRelationshipField(field) && !rawText.isEmpty {
                        pendingRelationshipCells.append((existing.id, field, rawText))
                    }
                    let isMediaField = field.kind == .image
                        || field.kind == .attachment
                        || (field.kind == .group && (field.configuration.groupItemKind == .image || field.configuration.groupItemKind == .attachment))
                    if isMediaField {
                        if rawText.isEmpty {
                            continue
                        }
                        if (field.kind == .image || field.kind == .attachment),
                           case .media(let existingRef) = existing.values[field.id],
                           rawText == existingRef.originalFilename {
                            continue
                        }
                        if rawText == formattedCellString(field: field, doc: existing, context: context) {
                            continue
                        }
                        let parsed = resolveIncomingFieldValue(rawText, for: field, in: context)
                        if !parsed.isEmpty {
                            existing.values[field.id] = parsed
                        }
                    } else if field.kind == .address,
                              !rawText.isEmpty,
                              case .address(let existingAddr) = existing.values[field.id] {
                        let unescapedAddr = FieldValue.stripFormulaEscapePrefix(rawText)
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        if unescapedAddr == existingAddr.singleLineSummary
                            || unescapedAddr == existingAddr.displayAddressBody {
                            continue
                        }
                        existing.values[field.id] = resolveIncomingFieldValue(rawText, for: field, in: context)
                    } else if field.kind == .group,
                              field.configuration.groupItemKind == .address,
                              !rawText.isEmpty,
                              FieldValue.stripFormulaEscapePrefix(rawText) == formattedCellString(field: field, doc: existing, context: context) {
                        continue
                    } else {
                        existing.values[field.id] = resolveIncomingFieldValue(rawText, for: field, in: context)
                    }
                }
                if let rowPinned {
                    existing.isFavorite = rowPinned
                }
                existing.updatedAt = Date()

                if preExistingIDs.contains(existing.id) {
                    updatedByID[existing.id] = existing
                } else {
                    insertedByID[existing.id] = existing
                }
                docsByShortID[existing.shortID.uppercased()] = existing
                if let primaryTitleField {
                    let newTitleKey = existing.values[primaryTitleField.id]?.stringValue
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .lowercased() ?? ""
                    if let previousTitleKey, previousTitleKey != newTitleKey, docsByTitle[previousTitleKey]?.id == existing.id {
                        docsByTitle.removeValue(forKey: previousTitleKey)
                    }
                    if !newTitleKey.isEmpty {
                        docsByTitle[newTitleKey] = existing
                    }
                }
            } else {
                var newValues: [UUID: FieldValue] = [:]
                let candidateShortID: String? = {
                    guard let sid = rowShortID, sid.count == 6, !reservedShortIDs.contains(sid) else {
                        return nil
                    }
                    return sid
                }()
                var fresh = DocumentRecord(
                    shortID: candidateShortID,
                    collectionID: collection.id,
                    isFavorite: rowPinned ?? false,
                    values: [:]
                )
                while reservedShortIDs.contains(fresh.shortID.uppercased()) {
                    fresh.shortID = DocumentRecord.generateRandomShortID()
                }
                reservedShortIDs.insert(fresh.shortID.uppercased())

                for (field, rawText) in incomingCells where !rawText.isEmpty {
                    if isRelationshipField(field) {
                        pendingRelationshipCells.append((fresh.id, field, rawText))
                    }
                    let parsed = resolveIncomingFieldValue(rawText, for: field, in: context)
                    if !parsed.isEmpty {
                        newValues[field.id] = parsed
                    }
                }
                fresh.values = newValues

                insertedOrder.append(fresh.id)
                insertedByID[fresh.id] = fresh
                docsByShortID[fresh.shortID.uppercased()] = fresh
                if let primaryTitleField,
                   let t = newValues[primaryTitleField.id]?.stringValue
                       .trimmingCharacters(in: .whitespacesAndNewlines)
                       .lowercased(),
                   !t.isEmpty {
                    docsByTitle[t] = fresh
                }
            }
        }

        // Second pass: resolve intra-batch forward & backward document links across newly inserted and updated rows
        if !pendingRelationshipCells.isEmpty {
            var enrichedDocsByID = context.documentsByID
            for doc in existingDocuments {
                enrichedDocsByID[doc.id] = doc
            }
            for (id, doc) in updatedByID {
                enrichedDocsByID[id] = doc
            }
            for (id, doc) in insertedByID {
                enrichedDocsByID[id] = doc
            }
            var enrichedFieldsByCol = context.fieldsByCollection
            enrichedFieldsByCol[collection.id] = workingFields
            let enrichedContext = FormulaEvaluationContext(
                fieldsByCollection: enrichedFieldsByCol,
                documentsByID: enrichedDocsByID
            )

            for (docID, field, rawText) in pendingRelationshipCells {
                let resolved = resolveIncomingFieldValue(rawText, for: field, in: enrichedContext)
                guard !resolved.isEmpty else { continue }
                if var ins = insertedByID[docID] {
                    ins.values[field.id] = resolved
                    insertedByID[docID] = ins
                } else if var upd = updatedByID[docID] {
                    upd.values[field.id] = resolved
                    updatedByID[docID] = upd
                }
            }
        }

        let orderedInserted = insertedOrder.compactMap { insertedByID[$0] }
        return SpreadsheetUpsertPlan(
            insertedDocuments: orderedInserted,
            updatedDocuments: Array(updatedByID.values),
            createdFields: createdFields,
            skippedRowCount: skipped
        )
    }

    // MARK: - Flexible Key=Value / JSON Assignment Parser (Shortcuts & Data Bridge API)

    /// Unwraps a raw JSON field dictionary OR an `encodeJSONRecordsData` object/array envelope (`[{"fields": {...}}]`) into `[String: Any]`.
    public static func extractJSONFieldDictionary(from jsonData: Data) -> [String: Any]? {
        guard let raw = try? JSONSerialization.jsonObject(with: jsonData) else {
            return nil
        }
        if let dict = raw as? [String: Any] {
            return unwrapRecordJSONEnvelope(dict)
        }
        if let arr = raw as? [[String: Any]], let first = arr.first {
            return unwrapRecordJSONEnvelope(first)
        }
        return nil
    }

    internal static func unwrapRecordJSONEnvelope(_ dict: [String: Any]) -> [String: Any] {
        if let innerFields = dict["fields"] as? [String: Any],
           (dict["uuid"] != nil || dict["shortID"] != nil || dict["collection"] != nil) {
            var merged = innerFields
            if let pinned = dict["pinned"] as? Bool,
               merged.keys.allSatisfy({ $0.caseInsensitiveCompare("pinned") != .orderedSame }) {
                merged["pinned"] = pinned
            }
            return merged
        }
        return dict
    }

    /// Splits a single `Key = Value` or `Key: Value` assignment at whichever delimiter occurs first,
    /// ignoring `http://` / `https://` scheme colons and query-string `=` signs after an earlier `:` delimiter.
    public static func splitFirstKeyValueDelimiter(in segment: String) -> (key: String, value: String)? {
        let trimmed = segment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        var firstEq: String.Index?
        if let eqIdx = trimmed.firstIndex(of: "=") {
            let prefix = trimmed[..<eqIdx]
            if !prefix.contains("://") {
                firstEq = eqIdx
            }
        }

        var firstColon: String.Index?
        if let cIdx = trimmed.firstIndex(of: ":") {
            let after = trimmed[trimmed.index(after: cIdx)...]
            if !after.hasPrefix("//") {
                firstColon = cIdx
            }
        }

        let chosenIdx: String.Index?
        switch (firstEq, firstColon) {
        case let (e?, c?):
            chosenIdx = e < c ? e : c
        case let (e?, nil):
            chosenIdx = e
        case let (nil, c?):
            chosenIdx = c
        case (nil, nil):
            chosenIdx = nil
        }

        guard let delim = chosenIdx else { return nil }
        let key = String(trimmed[..<delim]).trimmingCharacters(in: .whitespaces)
        let value = String(trimmed[trimmed.index(after: delim)...]).trimmingCharacters(in: .whitespaces)
        guard !key.isEmpty, !key.contains("://") else { return nil }
        return (key, value)
    }

    /// Parses either a JSON object/array envelope (`{"Amount": 12.99}` or `[{"fields": {...}}]`) OR newline/semicolon-separated
    /// `Key = Value` / `Key: Value` pairs into clean string assignments.
    public static func parseKeyValueAssignments(_ rawInput: String) -> [String: String] {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [:] }

        if (trimmed.hasPrefix("{") || trimmed.hasPrefix("[")),
           let data = trimmed.data(using: .utf8),
           let jsonObj = extractJSONFieldDictionary(from: data) {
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
            if line.contains(";") {
                let semiSegments = CSVAndJSONCodec.splitOnUnquotedCharacter(";", in: line)
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                if semiSegments.count >= 2 {
                    let parsedPairs = semiSegments.compactMap { splitFirstKeyValueDelimiter(in: $0) }
                    if parsedPairs.count == semiSegments.count {
                        for pair in parsedPairs {
                            result[pair.key] = pair.value
                        }
                        continue
                    }
                }
            }
            if let pair = splitFirstKeyValueDelimiter(in: line) {
                result[pair.key] = pair.value
            }
        }
        return result
    }

    public static func stringifyJSONValue(_ value: Any) -> String {
        if value is NSNull { return "" }
        if let s = value as? String { return s }
        if let b = value as? Bool { return b ? "true" : "false" }
        if let dec = value as? Decimal {
            return dec.isNaN ? "" : FieldValue.canonicalDecimalString(dec)
        }
        if let n = value as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() {
                return n.boolValue ? "true" : "false"
            }
            if n is NSDecimalNumber {
                let dec = n.decimalValue
                return dec.isNaN ? "" : FieldValue.canonicalDecimalString(dec)
            }
            let dbl = n.doubleValue
            return dbl.isFinite ? n.stringValue : ""
        }
        if let arr = value as? [Any] {
            return arr
                .map { stringifyJSONValue($0) }
                .filter { !$0.isEmpty }
                .map { FieldValue.quoteGroupExportTokenIfNeeded($0) }
                .joined(separator: "; ")
        }
        if let dict = value as? [String: Any] {
            // 1. Linked document object `{"shortID": "ABC123", "title": "..."}`
            if let sid = (dict["shortID"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !sid.isEmpty,
               dict["address"] == nil,
               dict["fields"] == nil {
                return sid
            }
            // 2. Structured `.address` JSON object `{"address": "...", "label": "...", "latitude": ..., "longitude": ...}`
            if dict["address"] != nil || (dict["latitude"] != nil && dict["longitude"] != nil) {
                let addrBody = (dict["address"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let label = (dict["label"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let lat = (dict["latitude"] as? Double) ?? (dict["latitude"] as? NSNumber)?.doubleValue
                let lon = (dict["longitude"] as? Double) ?? (dict["longitude"] as? NSNumber)?.doubleValue
                var combined = addrBody
                if let lat, let lon,
                   lat.isFinite, lon.isFinite,
                   (-90.0...90.0).contains(lat),
                   (-180.0...180.0).contains(lon) {
                    if combined.isEmpty {
                        combined = "\(lat), \(lon)"
                    } else {
                        combined = "\(combined) (\(lat), \(lon))"
                    }
                }
                if !label.isEmpty && !combined.isEmpty {
                    return "\(label) — \(combined)"
                }
                if !combined.isEmpty { return combined }
                if !label.isEmpty { return label }
                return ""
            }
            // 3. General JSON dictionary -> valid compact JSON string (never NextSTEP plist!)
            let sanitized = FieldValue.sanitizeJSONValue(dict)
            if JSONSerialization.isValidJSONObject(sanitized),
               let jsonData = try? JSONSerialization.data(withJSONObject: sanitized, options: [.sortedKeys, .withoutEscapingSlashes]),
               let jsonStr = String(data: jsonData, encoding: .utf8) {
                return jsonStr
            }
            return ""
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
        let unescaped = FieldValue.stripFormulaEscapePrefix(trimmed).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !unescaped.isEmpty else { return .empty }

        switch field.kind {
        case .documentReference:
            if let targetID = resolveTargetDocumentID(unescaped, targetCollectionID: field.configuration.targetCollectionID, in: context) {
                return .documentRef(targetID)
            }
            return .empty

        case .documents:
            let ids = resolveMultiDocumentIDs(
                from: unescaped,
                targetCollectionID: field.configuration.targetCollectionID,
                in: context
            )
            return ids.isEmpty ? .empty : .documentRefs(ids)

        case .group:
            let itemField = field.syntheticGroupItemField()
            if itemField.kind == .secret {
                return .empty
            }
            if itemField.kind == .image {
                let rawGroup = FieldValue.parseGroupCSVCell(trimmed, itemKind: .image)
                guard !rawGroup.isEmpty else { return .empty }
                return .group(field.normalizedGroupItems(from: rawGroup))
            }
            let rawParts = FieldValue.splitQuotedGroupTokens(trimmed, allowSemicolonSplit: itemField.kind != .codeBlock)
            let parsedItems = rawParts
                .map { resolveIncomingFieldValue($0, for: itemField, in: context) }
                .filter { !$0.isEmpty }
            guard !parsedItems.isEmpty else { return .empty }
            return .group(field.normalizedGroupItems(from: .group(parsedItems)))

        default:
            return FieldValue.parseCSVCell(trimmed, as: field.kind)
        }
    }

    private static func resolveMultiDocumentIDs(
        from unescaped: String,
        targetCollectionID: UUID?,
        in context: FormulaEvaluationContext
    ) -> [UUID] {
        // 1. Exact single-target match first (preserves titles containing commas like "Paris, France" or "Smith, John")
        if let singleID = resolveTargetDocumentID(unescaped, targetCollectionID: targetCollectionID, in: context) {
            return [singleID]
        }

        var resolved: [UUID] = []
        var seen = Set<UUID>()
        func appendUnique(_ id: UUID) {
            if seen.insert(id).inserted {
                resolved.append(id)
            }
        }

        // 2. Unquoted `•` or `;` delimiter (standard multi-link export format: "Paris, France; Tokyo, Japan")
        if CSVAndJSONCodec.containsUnquotedCharacter("•", in: unescaped)
            || CSVAndJSONCodec.containsUnquotedCharacter(";", in: unescaped) {
            let semiParts = FieldValue.splitQuotedGroupTokens(unescaped)
            for part in semiParts {
                if let direct = resolveTargetDocumentID(part, targetCollectionID: targetCollectionID, in: context) {
                    appendUnique(direct)
                } else {
                    for id in resolveGreedyCommaSeparatedTargets(part, targetCollectionID: targetCollectionID, in: context) {
                        appendUnique(id)
                    }
                }
            }
            return resolved
        }

        // 3. Greedy multi-segment comma resolution (handles both "CITY01, CITY02" and "Paris, France, Tokyo, Japan")
        for id in resolveGreedyCommaSeparatedTargets(unescaped, targetCollectionID: targetCollectionID, in: context) {
            appendUnique(id)
        }
        return resolved
    }

    private static func resolveGreedyCommaSeparatedTargets(
        _ text: String,
        targetCollectionID: UUID?,
        in context: FormulaEvaluationContext
    ) -> [UUID] {
        let segments = CSVAndJSONCodec.splitOnUnquotedCharacter(",", in: text)
            .map { CSVAndJSONCodec.unquoteGroupToken($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            .map { FieldValue.stripFormulaEscapePrefix($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            .filter { !$0.isEmpty }
        guard !segments.isEmpty else { return [] }

        var ids: [UUID] = []
        var i = 0
        while i < segments.count {
            var matchedEnd: Int?
            var matchedID: UUID?
            var j = segments.count - 1
            while j >= i {
                let candidate = segments[i...j].joined(separator: ", ")
                if let hit = resolveTargetDocumentID(candidate, targetCollectionID: targetCollectionID, in: context) {
                    matchedEnd = j
                    matchedID = hit
                    break
                }
                j -= 1
            }
            if let matchedID, let matchedEnd {
                ids.append(matchedID)
                i = matchedEnd + 1
            } else {
                i += 1
            }
        }
        return ids
    }

    private static func resolveTargetDocumentID(
        _ token: String,
        targetCollectionID: UUID?,
        in context: FormulaEvaluationContext
    ) -> UUID? {
        let cleanToken = FieldValue.stripFormulaEscapePrefix(
            CSVAndJSONCodec.unquoteGroupToken(token.trimmingCharacters(in: .whitespacesAndNewlines))
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanToken.isEmpty else { return nil }

        if let uuid = UUID(uuidString: cleanToken), context.documentsByID[uuid] != nil {
            return uuid
        }
        let upper = cleanToken.uppercased()
        if let byShortID = context.documentsByID.values.first(where: {
            (targetCollectionID == nil || $0.collectionID == targetCollectionID) && $0.shortID.uppercased() == upper
        }) {
            return byShortID.id
        }
        if let byTitle = context.documentsByID.values.first(where: { doc in
            guard targetCollectionID == nil || doc.collectionID == targetCollectionID else { return false }
            let tf = context.fieldsByCollection[doc.collectionID] ?? []
            return doc.primaryTitle(fields: tf).caseInsensitiveCompare(cleanToken) == .orderedSame
        }) {
            return byTitle.id
        }
        return nil
    }

    private static func inferSimpleKind(header: String, samples: [String]) -> FieldKind {
        CSVAndJSONCodec.inferFieldKind(header: header, samples: samples, allowSelectAndMultiline: false)
    }
}
