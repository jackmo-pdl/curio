import AppIntents
import CurioCore
import Foundation
import UniformTypeIdentifiers

@MainActor
private func unlockedShortcutsStore() throws -> WorkspaceStore {
    guard CurioPrivacyPolicy.shared.allowAppleShortcutsAccess else {
        throw CurioSecurityError.externalAccessDisabled("Apple Shortcuts & Siri")
    }
    return CurioAppEnvironment.shared.activeStore
}

// MARK: - 1. AppEntities (Collections & Documents with Native Shortcuts Pickers)

public struct CurioCollectionEntity: AppEntity, Identifiable, Sendable {
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "Collection",
        numericFormat: "\(placeholder: .int) collections"
    )
    public static let defaultQuery = CurioCollectionEntityQuery()

    public let id: UUID

    @Property(title: "Name")
    public var name: String

    @Property(title: "Document Count")
    public var documentCount: Int

    @Property(title: "Icon Symbol")
    public var iconName: String

    @Property(title: "Deep Link URL")
    public var deepLinkURL: URL?

    public init(id: UUID, name: String, documentCount: Int, iconName: String) {
        self.id = id
        self.name = name
        self.documentCount = documentCount
        self.iconName = iconName
        var comps = URLComponents()
        comps.scheme = "curio"
        comps.host = "collection"
        comps.queryItems = [URLQueryItem(name: "id", value: id.uuidString)]
        self.deepLinkURL = comps.url
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(documentCount) document\(documentCount == 1 ? "" : "s")",
            image: .init(systemName: iconName)
        )
    }
}

public struct CurioCollectionEntityQuery: EntityStringQuery {
    public init() {}

    @MainActor
    public func entities(for identifiers: [UUID]) async throws -> [CurioCollectionEntity] {
        let store = try unlockedShortcutsStore()
        let idSet = Set(identifiers)
        return store.collections
            .filter { idSet.contains($0.id) && store.isCollectionUnlocked($0) }
            .map { col in
                CurioCollectionEntity(
                    id: col.id,
                    name: col.name,
                    documentCount: store.totalDocumentCount(in: col.id),
                    iconName: col.iconName
                )
            }
    }

    @MainActor
    public func entities(matching string: String) async throws -> [CurioCollectionEntity] {
        let store = try unlockedShortcutsStore()
        let q = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.collections
            .filter { store.isCollectionUnlocked($0) && (q.isEmpty || $0.name.localizedCaseInsensitiveContains(q)) }
            .map { col in
                CurioCollectionEntity(
                    id: col.id,
                    name: col.name,
                    documentCount: store.totalDocumentCount(in: col.id),
                    iconName: col.iconName
                )
            }
    }

    @MainActor
    public func suggestedEntities() async throws -> [CurioCollectionEntity] {
        let store = try unlockedShortcutsStore()
        return store.collections
            .filter { store.isCollectionUnlocked($0) }
            .map { col in
                CurioCollectionEntity(
                    id: col.id,
                    name: col.name,
                    documentCount: store.totalDocumentCount(in: col.id),
                    iconName: col.iconName
                )
            }
    }
}

public struct CurioDocumentEntity: AppEntity, Identifiable, Sendable {
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "Document",
        numericFormat: "\(placeholder: .int) documents"
    )
    public static let defaultQuery = CurioDocumentEntityQuery()

    public let id: UUID

    @Property(title: "Title")
    public var title: String

    @Property(title: "Short ID")
    public var shortID: String

    @Property(title: "Collection")
    public var collectionName: String

    @Property(title: "Pinned")
    public var isPinned: Bool

    @Property(title: "Summary Text")
    public var summaryText: String

    @Property(title: "Fields JSON")
    public var fieldsJSON: String

    @Property(title: "Deep Link URL")
    public var deepLinkURL: URL?

    public init(
        id: UUID,
        title: String,
        shortID: String,
        collectionName: String,
        isPinned: Bool,
        summaryText: String,
        fieldsJSON: String
    ) {
        self.id = id
        self.title = title
        self.shortID = shortID
        self.collectionName = collectionName
        self.isPinned = isPinned
        self.summaryText = summaryText
        self.fieldsJSON = fieldsJSON
        self.deepLinkURL = URL(string: "curio://document?id=\(shortID)")
    }

    @MainActor
    public static func from(document: DocumentRecord, in store: WorkspaceStore) -> CurioDocumentEntity {
        let col = store.collections.first(where: { $0.id == document.collectionID })
        let fields = store.fieldsByCollection[document.collectionID] ?? []
        let jsonData = col.map {
            SpreadsheetBridgeCodec.encodeJSONRecordsData(
                collection: $0,
                fields: fields,
                documents: [document],
                context: store.formulaContext
            )
        } ?? Data("[]".utf8)
        return CurioDocumentEntity(
            id: document.id,
            title: document.primaryTitle(fields: fields),
            shortID: document.shortID,
            collectionName: col?.name ?? "Curio",
            isPinned: document.isFavorite,
            summaryText: store.formattedDocumentSummaryText(for: document),
            fieldsJSON: String(data: jsonData, encoding: .utf8) ?? "[]"
        )
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(title)",
            subtitle: "\(collectionName) • \(shortID)",
            image: .init(systemName: isPinned ? "pin.fill" : "doc.text")
        )
    }
}

public struct CurioDocumentEntityQuery: EntityStringQuery {
    public init() {}

    @MainActor
    public func entities(for identifiers: [UUID]) async throws -> [CurioDocumentEntity] {
        let store = try unlockedShortcutsStore()
        return identifiers.compactMap { id -> CurioDocumentEntity? in
            guard let doc = store.documentsByID[id],
                  let col = store.collections.first(where: { $0.id == doc.collectionID }),
                  store.isCollectionUnlocked(col) else {
                return nil
            }
            return CurioDocumentEntity.from(document: doc, in: store)
        }
    }

    @MainActor
    public func entities(matching string: String) async throws -> [CurioDocumentEntity] {
        let store = try unlockedShortcutsStore()
        let q = string.trimmingCharacters(in: .whitespacesAndNewlines)
        let unlockedColIDs = Set(store.collections.filter { store.isCollectionUnlocked($0) }.map(\.id))

        let matches = store.orderedDocumentIDs.compactMap { id -> DocumentRecord? in
            guard let doc = store.documentsByID[id], unlockedColIDs.contains(doc.collectionID) else { return nil }
            guard !q.isEmpty else { return doc }
            if doc.shortID.localizedCaseInsensitiveContains(q) { return doc }
            let fields = store.fieldsByCollection[doc.collectionID] ?? []
            if doc.primaryTitle(fields: fields).localizedCaseInsensitiveContains(q) { return doc }
            return nil
        }
        return matches.prefix(50).map { CurioDocumentEntity.from(document: $0, in: store) }
    }

    @MainActor
    public func suggestedEntities() async throws -> [CurioDocumentEntity] {
        let store = try unlockedShortcutsStore()
        let unlockedColIDs = Set(store.collections.filter { store.isCollectionUnlocked($0) }.map(\.id))
        return store.orderedDocumentIDs
            .compactMap { store.documentsByID[$0] }
            .filter { unlockedColIDs.contains($0.collectionID) }
            .prefix(25)
            .map { CurioDocumentEntity.from(document: $0, in: store) }
    }
}

// MARK: - 2. Clean Shortcuts Enums (Metrics, Formats, Templates)

public enum CurioShortcutSummaryMetric: String, AppEnum, Sendable {
    case overview
    case count
    case sum
    case average
    case minimum
    case maximum
    case percentTrue

    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Summary Metric")
    public static let caseDisplayRepresentations: [CurioShortcutSummaryMetric: DisplayRepresentation] = [
        .overview: "Collection Summary Overview",
        .count: "Document Count",
        .sum: "Sum",
        .average: "Average",
        .minimum: "Minimum",
        .maximum: "Maximum",
        .percentTrue: "Percent Checked"
    ]
}

public enum CurioShortcutSpreadsheetFormat: String, AppEnum, Sendable {
    case csvExcel
    case tsv
    case markdown
    case json

    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Spreadsheet Format")
    public static let caseDisplayRepresentations: [CurioShortcutSpreadsheetFormat: DisplayRepresentation] = [
        .csvExcel: "CSV (Excel & Numbers)",
        .tsv: "TSV (Google Sheets & Clipboard)",
        .markdown: "Markdown Table",
        .json: "JSON Records"
    ]

    public var coreFormat: SpreadsheetExportFormat {
        switch self {
        case .csvExcel: return .csvExcelBOM
        case .tsv: return .tsv
        case .markdown: return .markdownTable
        case .json: return .jsonRecords
        }
    }

    public var utType: UTType {
        switch self {
        case .csvExcel: return .commaSeparatedText
        case .tsv: return .tabSeparatedText
        case .markdown: return .plainText
        case .json: return .json
        }
    }
}

public enum CurioShortcutTemplateChoice: String, AppEnum, Sendable {
    case customBlank
    case subscriptions
    case books
    case movies
    case music
    case inventory
    case expenses
    case contacts

    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Collection Template")
    public static let caseDisplayRepresentations: [CurioShortcutTemplateChoice: DisplayRepresentation] = [
        .customBlank: "Blank Custom Collection",
        .subscriptions: "Subscriptions Tracker",
        .books: "Books & Reading Library",
        .movies: "Movies & Watchlist",
        .music: "Vinyl & Music Catalog",
        .inventory: "Home & Studio Inventory",
        .expenses: "Expenses & Receipts",
        .contacts: "Contacts & CRM"
    ]
}

// MARK: - 3. Cohesive, High-Power Curio Shortcuts Actions

/// 1. Quick Add Document (replaces multi-step Create + Set Field chains with a single clean action).
public struct CurioAddDocumentIntent: AppIntent {
    public static let title: LocalizedStringResource = "Add Document"
    public static let description = IntentDescription(
        "Creates a new document in a Curio collection. Supports setting multiple typed fields at once via Key = Value lines or JSON.",
        categoryName: "Documents"
    )

    @Parameter(title: "Collection")
    public var collection: CurioCollectionEntity

    @Parameter(title: "Title")
    public var title: String

    @Parameter(
        title: "Additional Fields (Optional)",
        description: "Enter 'Field Name = Value' per line (e.g. Amount = 12.99) or a JSON object."
    )
    public var fieldsInput: String?

    @Parameter(title: "Pin Document", default: false)
    public var isPinned: Bool

    public static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$title) to \(\.$collection)") {
            \.$fieldsInput
            \.$isPinned
        }
    }

    public init() {}

    public init(
        collection: CurioCollectionEntity,
        title: String,
        fieldsInput: String? = nil,
        isPinned: Bool = false
    ) {
        self.collection = collection
        self.title = title
        self.fieldsInput = fieldsInput
        self.isPinned = isPinned
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<CurioDocumentEntity> & ProvidesDialog {
        let store = try unlockedShortcutsStore()
        let assignments = SpreadsheetBridgeCodec.parseKeyValueAssignments(fieldsInput ?? "")
        let doc = try store.createDocumentWithNamedFields(
            in: collection.id,
            primaryTitle: title,
            namedFields: assignments,
            isPinned: isPinned
        )
        let entity = CurioDocumentEntity.from(document: doc, in: store)
        return .result(
            value: entity,
            dialog: "Added \"\(entity.title)\" to \(collection.name)."
        )
    }
}

/// 2. Auto-Fill Document from Online Catalog (exclusive Curio superpower: ISBN / Book / Movie / Album / Topic -> Rich Document + Cover Art).
public struct CurioAutoFillCatalogIntent: AppIntent {
    public static let title: LocalizedStringResource = "Auto-Fill Document from Online Catalog"
    public static let description = IntentDescription(
        "Searches OpenLibrary, iTunes, MusicBrainz, TMDB, Discogs, Google Books, or Wikipedia and automatically creates a rich document with cover art.",
        categoryName: "Documents"
    )

    @Parameter(title: "Collection")
    public var collection: CurioCollectionEntity

    @Parameter(title: "Title, ISBN, or Search Query")
    public var searchQuery: String

    public static var parameterSummary: some ParameterSummary {
        Summary("Auto-fill \(\.$searchQuery) into \(\.$collection)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<CurioDocumentEntity> & ProvidesDialog {
        let store = try unlockedShortcutsStore()
        guard let col = store.collections.first(where: { $0.id == collection.id }),
              store.isCollectionUnlocked(col) else {
            throw CurioSecurityError.authenticationCancelled
        }
        let results = try await store.catalogService.search(
            query: searchQuery,
            category: col.catalogCategory,
            customConfig: col.customCatalogConfig
        )
        guard let best = results.first else {
            let fallback = try store.createDocumentWithNamedFields(
                in: col.id,
                primaryTitle: searchQuery,
                namedFields: [:],
                isPinned: false
            )
            let entity = CurioDocumentEntity.from(document: fallback, in: store)
            return .result(value: entity, dialog: "No online match found; added \"\(entity.title)\" to \(col.name).")
        }

        store.selectCollection(col.id, recordHistory: false)
        await store.importCatalogItem(best)
        let created = store.primarySelectedDocument ?? store.visibleDocuments.last!
        let entity = CurioDocumentEntity.from(document: created, in: store)
        return .result(
            value: entity,
            dialog: "Auto-filled \"\(entity.title)\" from \(best.providerName) into \(col.name)."
        )
    }
}

/// 3. Find & Filter Documents (one fast FTS5 action replacing 4-step query chains).
public struct CurioFindDocumentsIntent: AppIntent {
    public static let title: LocalizedStringResource = "Find Documents"
    public static let description = IntentDescription(
        "Searches documents using Curio's instant full-text index, optionally scoped to a collection or pinned status.",
        categoryName: "Search & Read"
    )

    @Parameter(title: "Search Query", default: "")
    public var query: String

    @Parameter(title: "Collection (Optional)")
    public var collection: CurioCollectionEntity?

    @Parameter(title: "Pinned Only", default: false)
    public var pinnedOnly: Bool

    @Parameter(title: "Maximum Results", default: 25)
    public var limit: Int

    public static var parameterSummary: some ParameterSummary {
        Summary("Find documents matching \(\.$query)") {
            \.$collection
            \.$pinnedOnly
            \.$limit
        }
    }

    public init() {}

    public init(
        query: String = "",
        collection: CurioCollectionEntity? = nil,
        pinnedOnly: Bool = false,
        limit: Int = 25
    ) {
        self.query = query
        self.collection = collection
        self.pinnedOnly = pinnedOnly
        self.limit = limit
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<[CurioDocumentEntity]> {
        let store = try unlockedShortcutsStore()
        let unlockedColIDs = Set(store.collections.filter { store.isCollectionUnlocked($0) }.map(\.id))
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let clampedLimit = max(1, min(500, limit))

        var candidates = store.orderedDocumentIDs.compactMap { id -> DocumentRecord? in
            guard let doc = store.documentsByID[id], unlockedColIDs.contains(doc.collectionID) else { return nil }
            if let targetCol = collection, doc.collectionID != targetCol.id { return nil }
            if pinnedOnly && !doc.isFavorite { return nil }
            return doc
        }

        if !trimmed.isEmpty {
            let lower = trimmed.lowercased()
            candidates = candidates.filter { doc in
                if doc.shortID.lowercased() == lower { return true }
                let fields = store.fieldsByCollection[doc.collectionID] ?? []
                if doc.primaryTitle(fields: fields).lowercased().contains(lower) { return true }
                return fields.contains { f in
                    store.displayString(for: f, on: doc).lowercased().contains(lower)
                }
            }
        }

        let entities = candidates.prefix(clampedLimit).map { CurioDocumentEntity.from(document: $0, in: store) }
        return .result(value: entities)
    }
}

/// 4. Unified Get Document Field or JSON (replaces 15+ separate GetValue* actions in Collections Database!).
public struct CurioGetDocumentValueIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Document Field or JSON"
    public static let description = IntentDescription(
        "Reads any field value (including live Formulas and Rollups) from a document, or returns all fields as clean JSON when Field Name is blank.",
        categoryName: "Search & Read"
    )

    @Parameter(title: "Document")
    public var document: CurioDocumentEntity

    @Parameter(
        title: "Field Name (Leave blank for full JSON)",
        description: "Name of any field, Formula, or Summary rollup on the document."
    )
    public var fieldName: String?

    public static var parameterSummary: some ParameterSummary {
        Summary("Get \(\.$fieldName) from \(\.$document)")
    }

    public init() {}

    public init(document: CurioDocumentEntity, fieldName: String? = nil) {
        self.document = document
        self.fieldName = fieldName
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let store = try unlockedShortcutsStore()
        guard let doc = store.documentsByID[document.id],
              let col = store.collections.first(where: { $0.id == doc.collectionID }),
              store.isCollectionUnlocked(col) else {
            throw CurioSecurityError.authenticationCancelled
        }
        let fields = store.fieldsByCollection[col.id] ?? []
        let trimmedField = fieldName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if trimmedField.isEmpty {
            let jsonData = SpreadsheetBridgeCodec.encodeJSONRecordsData(
                collection: col,
                fields: fields,
                documents: [doc],
                context: store.formulaContext
            )
            return .result(value: String(data: jsonData, encoding: .utf8) ?? "{}")
        }

        guard let field = fields.first(where: { $0.name.caseInsensitiveCompare(trimmedField) == .orderedSame }),
              field.kind != .secret else {
            return .result(value: "")
        }
        return .result(value: store.displayString(for: field, on: doc))
    }
}

/// 5. Update Document Fields (single field or batch JSON / Key=Value lines + Pin toggle).
public struct CurioUpdateDocumentIntent: AppIntent {
    public static let title: LocalizedStringResource = "Update Document"
    public static let description = IntentDescription(
        "Updates one or multiple fields on an existing Curio document using 'Field = Value' lines or a JSON object.",
        categoryName: "Documents"
    )

    @Parameter(title: "Document")
    public var document: CurioDocumentEntity

    @Parameter(
        title: "Updated Fields",
        description: "Enter 'Field Name = New Value' per line or a JSON object."
    )
    public var fieldsInput: String

    @Parameter(title: "Set Pinned (Optional)")
    public var isPinned: Bool?

    public static var parameterSummary: some ParameterSummary {
        Summary("Update \(\.$document) with \(\.$fieldsInput)") {
            \.$isPinned
        }
    }

    public init() {}

    public init(document: CurioDocumentEntity, fieldsInput: String, isPinned: Bool? = nil) {
        self.document = document
        self.fieldsInput = fieldsInput
        self.isPinned = isPinned
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<CurioDocumentEntity> & ProvidesDialog {
        let store = try unlockedShortcutsStore()
        let assignments = SpreadsheetBridgeCodec.parseKeyValueAssignments(fieldsInput)
        let updated = try store.updateDocumentWithNamedFields(
            docID: document.id,
            namedFields: assignments,
            isPinned: isPinned
        )
        let entity = CurioDocumentEntity.from(document: updated, in: store)
        return .result(value: entity, dialog: "Updated \"\(entity.title)\".")
    }
}

/// 6. Calculate Collection Summary / Metric (Siri-ready live formula & aggregate calculator).
public struct CurioCalculateSummaryIntent: AppIntent {
    public static let title: LocalizedStringResource = "Calculate Collection Summary"
    public static let description = IntentDescription(
        "Computes live totals, averages, counts, or summary metrics across any Curio collection — including Formula fields.",
        categoryName: "Analytics & Summaries"
    )

    @Parameter(title: "Collection")
    public var collection: CurioCollectionEntity

    @Parameter(title: "Metric", default: .overview)
    public var metric: CurioShortcutSummaryMetric

    @Parameter(title: "Field Name (For Sum / Average / Min / Max)")
    public var fieldName: String?

    public static var parameterSummary: some ParameterSummary {
        Summary("Calculate \(\.$metric) for \(\.$collection)") {
            \.$fieldName
        }
    }

    public init() {}

    public init(
        collection: CurioCollectionEntity,
        metric: CurioShortcutSummaryMetric = .overview,
        fieldName: String? = nil
    ) {
        self.collection = collection
        self.metric = metric
        self.fieldName = fieldName
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let store = try unlockedShortcutsStore()
        guard let col = store.collections.first(where: { $0.id == collection.id }),
              store.isCollectionUnlocked(col) else {
            throw CurioSecurityError.authenticationCancelled
        }
        let docs = store.orderedDocumentIDs.compactMap { id -> DocumentRecord? in
            guard let d = store.documentsByID[id], d.collectionID == col.id else { return nil }
            return d
        }
        let fields = store.fieldsByCollection[col.id] ?? []

        if metric == .count {
            let text = "\(docs.count)"
            return .result(value: text, dialog: "\(col.name) has \(docs.count) document\(docs.count == 1 ? "" : "s").")
        }

        if metric == .overview {
            var parts: [String] = ["\(docs.count) document\(docs.count == 1 ? "" : "s")"]
            for entry in col.summaryEntries {
                if let fid = entry.fieldID, let f = fields.first(where: { $0.id == fid }) {
                    let agg = FormulaAndSummaryEngine.computeAggregate(
                        function: entry.function,
                        field: f,
                        documents: docs,
                        context: store.formulaContext
                    )
                    parts.append("\(entry.title): \(agg.formatted(for: f))")
                }
            }
            let summaryLine = "\(col.name) — " + parts.joined(separator: " • ")
            return .result(value: summaryLine, dialog: "\(summaryLine)")
        }

        let targetField: FieldDefinition? = {
            if let fn = fieldName?.trimmingCharacters(in: .whitespacesAndNewlines), !fn.isEmpty {
                return fields.first { $0.name.caseInsensitiveCompare(fn) == .orderedSame }
            }
            return fields.first { $0.kind == .currency || $0.kind == .decimal || $0.kind == .integer || $0.kind == .formula }
        }()

        guard let field = targetField else {
            let msg = "\(docs.count)"
            return .result(value: msg, dialog: "\(col.name) has \(docs.count) documents.")
        }

        let fn: SummaryFunction = {
            switch metric {
            case .sum: return .sum
            case .average: return .average
            case .minimum: return .minimum
            case .maximum: return .maximum
            case .percentTrue: return .percentTrue
            case .overview, .count: return .count
            }
        }()

        let agg = FormulaAndSummaryEngine.computeAggregate(
            function: fn,
            field: field,
            documents: docs,
            context: store.formulaContext
        )
        let formatted = agg.formatted(for: field)
        return .result(
            value: formatted,
            dialog: "\(field.name) (\(fn.displayName)) in \(col.name) is \(formatted)."
        )
    }
}

/// 7. Sync Spreadsheet into Collection (idempotent CSV/TSV upsert for Apple Numbers, Excel & Google Sheets!).
public struct CurioSyncSpreadsheetIntent: AppIntent {
    public static let title: LocalizedStringResource = "Sync Spreadsheet into Collection"
    public static let description = IntentDescription(
        "Upserts CSV or TSV rows from Apple Numbers, Excel, or Google Sheets into a Curio collection — updating matching Short IDs/Titles in place and adding new rows.",
        categoryName: "Spreadsheets & Data Bridge"
    )

    @Parameter(title: "Collection")
    public var collection: CurioCollectionEntity

    @Parameter(title: "Spreadsheet File (.csv / .tsv)")
    public var spreadsheetFile: IntentFile?

    @Parameter(
        title: "Or Paste CSV / TSV Text",
        description: "Direct CSV or Tab-Separated text from Numbers, Google Sheets, or Clipboard."
    )
    public var spreadsheetText: String?

    @Parameter(title: "Automatically Add New Columns", default: true)
    public var addNewColumns: Bool

    public static var parameterSummary: some ParameterSummary {
        Summary("Sync spreadsheet into \(\.$collection)") {
            \.$spreadsheetFile
            \.$spreadsheetText
            \.$addNewColumns
        }
    }

    public init() {}

    public init(
        collection: CurioCollectionEntity,
        spreadsheetFile: IntentFile? = nil,
        spreadsheetText: String? = nil,
        addNewColumns: Bool = true
    ) {
        self.collection = collection
        self.spreadsheetFile = spreadsheetFile
        self.spreadsheetText = spreadsheetText
        self.addNewColumns = addNewColumns
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let store = try unlockedShortcutsStore()
        let payload: Data
        if let file = spreadsheetFile {
            payload = file.data
        } else if let text = spreadsheetText, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload = Data(text.utf8)
        } else {
            throw CurioCodecError.emptyTable
        }

        let plan = try store.upsertSpreadsheetData(payload, into: collection.id, addNewColumns: addNewColumns)
        let msg = "Synced \(collection.name): \(plan.insertedDocuments.count) added, \(plan.updatedDocuments.count) updated."
        return .result(value: msg, dialog: "\(msg)")
    }
}

/// 8. Export Collection to Spreadsheet (`IntentFile` ready to open in Numbers, Excel, Sheets, or Obsidian).
public struct CurioExportSpreadsheetIntent: AppIntent {
    public static let title: LocalizedStringResource = "Export Collection to Spreadsheet"
    public static let description = IntentDescription(
        "Exports any Curio collection (including live Formula and Rollup results) as CSV, TSV, Markdown Table, or JSON.",
        categoryName: "Spreadsheets & Data Bridge"
    )

    @Parameter(title: "Collection")
    public var collection: CurioCollectionEntity

    @Parameter(title: "Format", default: .csvExcel)
    public var format: CurioShortcutSpreadsheetFormat

    public static var parameterSummary: some ParameterSummary {
        Summary("Export \(\.$collection) as \(\.$format)")
    }

    public init() {}

    public init(collection: CurioCollectionEntity, format: CurioShortcutSpreadsheetFormat = .csvExcel) {
        self.collection = collection
        self.format = format
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        let store = try unlockedShortcutsStore()
        guard let exported = store.exportCollectionTable(
            collectionID: collection.id,
            format: format.coreFormat,
            useVisibleFilter: false
        ) else {
            throw CurioSecurityError.authenticationCancelled
        }
        let file = IntentFile(
            data: Data(exported.content.utf8),
            filename: exported.filename,
            type: format.utType
        )
        return .result(value: file)
    }
}

/// 9. Create Collection (from Built-in Template or Custom Schema).
public struct CurioCreateCollectionIntent: AppIntent {
    public static let title: LocalizedStringResource = "Create Collection"
    public static let description = IntentDescription(
        "Creates a new collection in Curio from a built-in template or a clean custom schema.",
        categoryName: "Collections"
    )

    @Parameter(title: "Collection Name")
    public var name: String

    @Parameter(title: "Template", default: .customBlank)
    public var template: CurioShortcutTemplateChoice

    public static var parameterSummary: some ParameterSummary {
        Summary("Create \(\.$name) using \(\.$template)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<CurioCollectionEntity> & ProvidesDialog {
        let store = try unlockedShortcutsStore()
        let resolvedName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "New Collection" : name
        let createdOpt: CollectionSchema?
        if template == .customBlank {
            createdOpt = store.createBlankCollection(
                name: resolvedName,
                iconName: "folder",
                accentHex: "#007AFF"
            )
        } else {
            let matchBlueprint: CollectionTemplateBlueprint = {
                switch template {
                case .subscriptions: return BuiltInTemplates.subscriptionsTemplate
                case .books: return BuiltInTemplates.all.first { $0.id == "books" } ?? BuiltInTemplates.subscriptionsTemplate
                case .movies: return BuiltInTemplates.all.first { $0.id == "movies" } ?? BuiltInTemplates.subscriptionsTemplate
                case .music: return BuiltInTemplates.all.first { $0.id == "music" } ?? BuiltInTemplates.subscriptionsTemplate
                case .inventory: return BuiltInTemplates.all.first { $0.id == "inventory" } ?? BuiltInTemplates.subscriptionsTemplate
                case .expenses: return BuiltInTemplates.all.first { $0.id == "expenses" } ?? BuiltInTemplates.subscriptionsTemplate
                case .contacts: return BuiltInTemplates.all.first { $0.id == "contacts" } ?? BuiltInTemplates.subscriptionsTemplate
                case .customBlank: return BuiltInTemplates.subscriptionsTemplate
                }
            }()
            createdOpt = store.createCollectionFromTemplate(matchBlueprint, customName: resolvedName)
                ?? store.createBlankCollection(name: resolvedName, iconName: "folder", accentHex: "#007AFF")
        }
        guard let created = createdOpt else {
            throw CurioCodecError.emptyTable
        }
        let entity = CurioCollectionEntity(
            id: created.id,
            name: created.name,
            documentCount: store.totalDocumentCount(in: created.id),
            iconName: created.iconName
        )
        return .result(value: entity, dialog: "Created collection \"\(entity.name)\".")
    }
}

/// 10. Open Collection (or Charts Explorer) in Curio.
public struct CurioOpenCollectionIntent: AppIntent {
    public static let title: LocalizedStringResource = "Open Collection"
    public static let description = IntentDescription(
        "Brings Curio to the front and opens the chosen collection (optionally opening its Swift Charts Explorer).",
        categoryName: "Navigation"
    )
    public static let openAppWhenRun: Bool = true

    @Parameter(title: "Collection")
    public var collection: CurioCollectionEntity

    @Parameter(title: "Open Charts Explorer", default: false)
    public var openCharts: Bool

    public static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$collection)") {
            \.$openCharts
        }
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        let store = try unlockedShortcutsStore()
        store.selectCollection(collection.id)
        if openCharts {
            store.activeLayout = .charts
            store.showExplorerSheet = true
        }
        return .result()
    }
}

/// 11. Open Document in Curio.
public struct CurioOpenDocumentIntent: AppIntent {
    public static let title: LocalizedStringResource = "Open Document"
    public static let description = IntentDescription(
        "Opens a specific document directly inside Curio's 3-column inspector.",
        categoryName: "Navigation"
    )
    public static let openAppWhenRun: Bool = true

    @Parameter(title: "Document")
    public var document: CurioDocumentEntity

    public static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$document)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        let store = try unlockedShortcutsStore()
        store.navigateToDocument(id: document.id)
        return .result()
    }
}

/// 12. Delete Document (Undo-safe).
public struct CurioDeleteDocumentIntent: AppIntent {
    public static let title: LocalizedStringResource = "Delete Document"
    public static let description = IntentDescription(
        "Deletes a document from Curio (preserving an in-app Undo snapshot).",
        categoryName: "Documents"
    )

    @Parameter(title: "Document")
    public var document: CurioDocumentEntity

    public static var parameterSummary: some ParameterSummary {
        Summary("Delete \(\.$document)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = try unlockedShortcutsStore()
        store.deleteDocuments(ids: [document.id])
        return .result(dialog: "Deleted \"\(document.title)\" from \(document.collectionName).")
    }
}

// MARK: - 4. Zero-Setup Siri & Spotlight App Shortcuts (`AppShortcutsProvider`)

public struct CurioShortcutsProvider: AppShortcutsProvider {
    public static var shortcutTileColor: ShortcutTileColor { .blue }

    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CurioAddDocumentIntent(),
            phrases: [
                "Add a document in \(.applicationName)",
                "Add to \(\.$collection) in \(.applicationName)",
                "Quick capture in \(.applicationName)"
            ],
            shortTitle: "Add Document",
            systemImageName: "plus.circle.fill"
        )

        AppShortcut(
            intent: CurioAutoFillCatalogIntent(),
            phrases: [
                "Auto-fill a document in \(.applicationName)",
                "Catalog lookup into \(\.$collection) in \(.applicationName)"
            ],
            shortTitle: "Catalog Auto-Fill",
            systemImageName: "sparkles"
        )

        AppShortcut(
            intent: CurioCalculateSummaryIntent(),
            phrases: [
                "Summarize \(\.$collection) in \(.applicationName)",
                "Calculate totals in \(.applicationName)"
            ],
            shortTitle: "Summarize Collection",
            systemImageName: "chart.bar.xaxis"
        )

        AppShortcut(
            intent: CurioOpenCollectionIntent(),
            phrases: [
                "Open \(\.$collection) in \(.applicationName)",
                "Browse collection in \(.applicationName)"
            ],
            shortTitle: "Open Collection",
            systemImageName: "folder.fill"
        )

        AppShortcut(
            intent: CurioExportSpreadsheetIntent(),
            phrases: [
                "Export \(\.$collection) spreadsheet from \(.applicationName)",
                "Export spreadsheet from \(.applicationName)"
            ],
            shortTitle: "Export Spreadsheet",
            systemImageName: "tablecells.fill"
        )
    }
}
