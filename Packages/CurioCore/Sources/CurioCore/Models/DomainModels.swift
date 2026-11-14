import Foundation

/// Summary/aggregation function usable in both Summary Rollup fields and Collection Summary cards.
public enum SummaryFunction: String, Codable, CaseIterable, Sendable, Identifiable {
    case count
    case countNotEmpty
    case sum
    case average
    case minimum
    case maximum
    case percentTrue

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .count: return "Count"
        case .countNotEmpty: return "Filled"
        case .sum: return "Sum"
        case .average: return "Average"
        case .minimum: return "Min"
        case .maximum: return "Max"
        case .percentTrue: return "% Checked"
        }
    }
}

/// Presentation style of a field when shown inside Column 2's Document List (`Title` vs `Detail`).
public enum FieldListStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case title
    case detail

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .title: return "Title"
        case .detail: return "Detail"
        }
    }
}

/// Collection field grouping mode (`Dividers` vs `Sections`).
public enum CollectionGroupingMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case dividers
    case sections

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .dividers: return "Dividers"
        case .sections: return "Sections"
        }
    }

    public var subtitle: String {
        switch self {
        case .dividers: return "Use dividers to group fields into clean cards."
        case .sections: return "Use sections with titles and descriptions."
        }
    }
}

/// Configurable summary row rendered inside Column 2's collapsible `SUMMARY` card.
public struct CollectionSummaryEntry: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var title: String
    public var fieldID: UUID?
    public var function: SummaryFunction

    public init(
        id: UUID = UUID(),
        title: String,
        fieldID: UUID? = nil,
        function: SummaryFunction = .sum
    ) {
        self.id = id
        self.title = title
        self.fieldID = fieldID
        self.function = function
    }
}

/// Reusable option item inside a Picklist (`Lists` in Collections Database).
public struct PicklistOption: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var colorHex: String
    public var sortOrder: Int

    public init(
        id: UUID = UUID(),
        name: String,
        colorHex: String = "#007AFF",
        sortOrder: Int = 0
    ) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.sortOrder = sortOrder
    }
}

/// Shared or collection-scoped list of selectable options.
public struct PicklistDefinition: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var options: [PicklistOption]

    public init(id: UUID = UUID(), name: String, options: [PicklistOption] = []) {
        self.id = id
        self.name = name
        self.options = options
    }
}

/// Type-specific & presentation configuration attached to a `FieldDefinition`.
public struct FieldConfiguration: Codable, Hashable, Sendable {
    /// Currency ISO code (e.g. "USD", "EUR") for `.currency` and numeric formulas.
    public var currencyCode: String?
    /// Inline picklist options for `.select` / `.multiSelect` if not bound to a shared picklist.
    public var inlineOptions: [PicklistOption]
    /// Optional shared `PicklistDefinition.id`.
    public var sharedPicklistID: UUID?
    /// Target collection ID for `.documentReference` or `.documents`.
    public var targetCollectionID: UUID?
    /// Source collection ID and field ID for `.inverseRelationship` backlinks.
    public var inverseSourceCollectionID: UUID?
    public var inverseSourceFieldID: UUID?
    /// Expression string for `.formula`, e.g. `{Quantity} * {Unit Price}` or `REF({Author}, "Country")`.
    public var formulaExpression: String?
    /// Optional numeric display format for `.formula` / `.summary` (`"integer"`, `"percent"`, or `nil` for auto/currency).
    public var formulaFormat: String?
    /// Rollup configuration for `.summary` across a `.documents` or `.inverseRelationship` link field.
    public var rollupLinkFieldID: UUID?
    public var rollupTargetFieldName: String?
    public var rollupFunction: SummaryFunction?

    // MARK: - Collections Database Presentation Attributes
    /// Splits Column 3 Detail & Edit Document form into a new grouped card after this field (`Add divider`).
    public var addDividerAfter: Bool
    /// Optional section header title & description when collection `groupingMode == .sections`.
    public var sectionTitle: String?
    public var sectionDescription: String?
    /// `VISIBILITY`: hides field from Column 3 Detail view when `true` (`Hidden` vs `Visible`).
    public var isHiddenInDetail: Bool
    /// `LIST`: hides field row in Column 2 Document List when its value is empty.
    public var hideIfEmptyInList: Bool
    /// `LIST`: shows field name caption alongside value in Column 2 Document List (e.g. `Amount $10.00`).
    public var showCaptionInList: Bool
    /// `LIST`: allows value to wrap across multiple lines in Column 2 Document List.
    public var multipleLinesInList: Bool

    public init(
        currencyCode: String? = nil,
        inlineOptions: [PicklistOption] = [],
        sharedPicklistID: UUID? = nil,
        targetCollectionID: UUID? = nil,
        inverseSourceCollectionID: UUID? = nil,
        inverseSourceFieldID: UUID? = nil,
        formulaExpression: String? = nil,
        formulaFormat: String? = nil,
        rollupLinkFieldID: UUID? = nil,
        rollupTargetFieldName: String? = nil,
        rollupFunction: SummaryFunction? = nil,
        addDividerAfter: Bool = false,
        sectionTitle: String? = nil,
        sectionDescription: String? = nil,
        isHiddenInDetail: Bool = false,
        hideIfEmptyInList: Bool = false,
        showCaptionInList: Bool = true,
        multipleLinesInList: Bool = false
    ) {
        self.currencyCode = currencyCode
        self.inlineOptions = inlineOptions
        self.sharedPicklistID = sharedPicklistID
        self.targetCollectionID = targetCollectionID
        self.inverseSourceCollectionID = inverseSourceCollectionID
        self.inverseSourceFieldID = inverseSourceFieldID
        self.formulaExpression = formulaExpression
        self.formulaFormat = formulaFormat
        self.rollupLinkFieldID = rollupLinkFieldID
        self.rollupTargetFieldName = rollupTargetFieldName
        self.rollupFunction = rollupFunction
        self.addDividerAfter = addDividerAfter
        self.sectionTitle = sectionTitle
        self.sectionDescription = sectionDescription
        self.isHiddenInDetail = isHiddenInDetail
        self.hideIfEmptyInList = hideIfEmptyInList
        self.showCaptionInList = showCaptionInList
        self.multipleLinesInList = multipleLinesInList
    }

    enum CodingKeys: String, CodingKey {
        case currencyCode, inlineOptions, sharedPicklistID, targetCollectionID
        case inverseSourceCollectionID, inverseSourceFieldID
        case formulaExpression, formulaFormat, rollupLinkFieldID, rollupTargetFieldName, rollupFunction
        case addDividerAfter, sectionTitle, sectionDescription
        case isHiddenInDetail, hideIfEmptyInList, showCaptionInList, multipleLinesInList
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.currencyCode = try c.decodeIfPresent(String.self, forKey: .currencyCode)
        self.inlineOptions = try c.decodeIfPresent([PicklistOption].self, forKey: .inlineOptions) ?? []
        self.sharedPicklistID = try c.decodeIfPresent(UUID.self, forKey: .sharedPicklistID)
        self.targetCollectionID = try c.decodeIfPresent(UUID.self, forKey: .targetCollectionID)
        self.inverseSourceCollectionID = try c.decodeIfPresent(UUID.self, forKey: .inverseSourceCollectionID)
        self.inverseSourceFieldID = try c.decodeIfPresent(UUID.self, forKey: .inverseSourceFieldID)
        self.formulaExpression = try c.decodeIfPresent(String.self, forKey: .formulaExpression)
        self.formulaFormat = try c.decodeIfPresent(String.self, forKey: .formulaFormat)
        self.rollupLinkFieldID = try c.decodeIfPresent(UUID.self, forKey: .rollupLinkFieldID)
        self.rollupTargetFieldName = try c.decodeIfPresent(String.self, forKey: .rollupTargetFieldName)
        self.rollupFunction = try c.decodeIfPresent(SummaryFunction.self, forKey: .rollupFunction)
        self.addDividerAfter = try c.decodeIfPresent(Bool.self, forKey: .addDividerAfter) ?? false
        self.sectionTitle = try c.decodeIfPresent(String.self, forKey: .sectionTitle)
        self.sectionDescription = try c.decodeIfPresent(String.self, forKey: .sectionDescription)
        self.isHiddenInDetail = try c.decodeIfPresent(Bool.self, forKey: .isHiddenInDetail) ?? false
        self.hideIfEmptyInList = try c.decodeIfPresent(Bool.self, forKey: .hideIfEmptyInList) ?? false
        self.showCaptionInList = try c.decodeIfPresent(Bool.self, forKey: .showCaptionInList) ?? true
        self.multipleLinesInList = try c.decodeIfPresent(Bool.self, forKey: .multipleLinesInList) ?? false
    }
}

/// Schema definition of a single field within a collection.
public struct FieldDefinition: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var collectionID: UUID
    public var name: String
    public var kind: FieldKind
    public var sortOrder: Int
    public var isPrimaryTitle: Bool
    public var isSubtitle: Bool
    public var isCoverImage: Bool
    public var isRequired: Bool
    public var showInTable: Bool
    public var showInCard: Bool
    public var footerSummary: SummaryFunction?
    public var configuration: FieldConfiguration

    /// Maps cleanly to `Show in list` in Collections Database's `Edit field` sheet.
    public var showInList: Bool {
        get { showInTable }
        set {
            showInTable = newValue
            showInCard = newValue
        }
    }

    /// Maps cleanly to `STYLE: Title / Detail` in Collections Database's `Edit field` sheet.
    public var listStyle: FieldListStyle {
        get { isPrimaryTitle ? .title : .detail }
        set {
            switch newValue {
            case .title:
                isPrimaryTitle = true
                isSubtitle = false
            case .detail:
                isPrimaryTitle = false
            }
        }
    }

    public init(
        id: UUID = UUID(),
        collectionID: UUID,
        name: String,
        kind: FieldKind,
        sortOrder: Int = 0,
        isPrimaryTitle: Bool = false,
        isSubtitle: Bool = false,
        isCoverImage: Bool = false,
        isRequired: Bool = false,
        showInTable: Bool = true,
        showInCard: Bool = true,
        footerSummary: SummaryFunction? = nil,
        configuration: FieldConfiguration = FieldConfiguration()
    ) {
        self.id = id
        self.collectionID = collectionID
        self.name = name
        self.kind = kind
        self.sortOrder = sortOrder
        self.isPrimaryTitle = isPrimaryTitle
        self.isSubtitle = isSubtitle
        self.isCoverImage = isCoverImage
        self.isRequired = isRequired
        self.showInTable = showInTable
        self.showInCard = showInCard
        self.footerSummary = footerSummary
        self.configuration = configuration
    }
}

/// Default catalog source category bound to a collection for 1-click Auto-Fill.
public enum CatalogCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case books
    case moviesAndTV
    case musicAndVinyl
    case videoGames
    case generalWiki
    case customREST

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .books: return "Books (OpenLibrary / Google Books)"
        case .moviesAndTV: return "Movies & TV (iTunes / TMDB)"
        case .musicAndVinyl: return "Music & Vinyl (MusicBrainz / iTunes / Discogs)"
        case .videoGames: return "Games & Collectibles (Wikidata)"
        case .generalWiki: return "Encyclopedia / General (Wikipedia)"
        case .customREST: return "Custom HTTPS JSON Endpoint"
        }
    }
}

/// Declarative, zero-`eval` custom REST JSON endpoint configuration (App Store 2.5.2 compliant).
public struct CustomRESTCatalogConfig: Codable, Hashable, Sendable {
    public var name: String
    /// HTTPS URL containing `{{query}}`, e.g. `https://openlibrary.org/search.json?q={{query}}&limit=10`
    public var endpointTemplate: String
    /// Dot-path to array of results (empty if root is array), e.g. `docs` or `results`
    public var resultsArrayPath: String
    public var titlePath: String
    public var subtitlePath: String
    public var yearPath: String
    public var descriptionPath: String
    public var imageURLPath: String

    public init(
        name: String = "Custom JSON API",
        endpointTemplate: String = "",
        resultsArrayPath: String = "results",
        titlePath: String = "title",
        subtitlePath: String = "subtitle",
        yearPath: String = "year",
        descriptionPath: String = "description",
        imageURLPath: String = "image"
    ) {
        self.name = name
        self.endpointTemplate = endpointTemplate
        self.resultsArrayPath = resultsArrayPath
        self.titlePath = titlePath
        self.subtitlePath = subtitlePath
        self.yearPath = yearPath
        self.descriptionPath = descriptionPath
        self.imageURLPath = imageURLPath
    }
}

/// Collection schema supporting hierarchical Sub-collections (`parentID`), Touch ID locking (`isLocked`),
/// Grouping mode (`Dividers` / `Sections`), and customizable `SUMMARY` card (`Pin to bottom`).
public struct CollectionSchema: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var parentID: UUID?
    public var name: String
    public var subtitle: String
    public var iconName: String
    public var accentHex: String
    public var isLocked: Bool
    public var defaultLayout: ViewLayoutMode
    public var catalogCategory: CatalogCategory
    public var autoFillEnabled: Bool
    public var customCatalogConfig: CustomRESTCatalogConfig?
    public var showSummaryRibbon: Bool
    public var showItemCountInSummary: Bool
    public var summaryEntries: [CollectionSummaryEntry]
    public var summaryPinnedToBottom: Bool
    public var groupingMode: CollectionGroupingMode
    public var sortOrder: Int
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        parentID: UUID? = nil,
        name: String,
        subtitle: String = "",
        iconName: String = "folder",
        accentHex: String = "#007AFF",
        isLocked: Bool = false,
        defaultLayout: ViewLayoutMode = .table,
        catalogCategory: CatalogCategory = .books,
        autoFillEnabled: Bool = true,
        customCatalogConfig: CustomRESTCatalogConfig? = nil,
        showSummaryRibbon: Bool = false,
        showItemCountInSummary: Bool = false,
        summaryEntries: [CollectionSummaryEntry] = [],
        summaryPinnedToBottom: Bool = false,
        groupingMode: CollectionGroupingMode = .dividers,
        sortOrder: Int = 0,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.parentID = parentID
        self.name = name
        self.subtitle = subtitle
        self.iconName = iconName
        self.accentHex = accentHex
        self.isLocked = isLocked
        self.defaultLayout = defaultLayout
        self.catalogCategory = catalogCategory
        self.autoFillEnabled = autoFillEnabled
        self.customCatalogConfig = customCatalogConfig
        self.showSummaryRibbon = showSummaryRibbon
        self.showItemCountInSummary = showItemCountInSummary
        self.summaryEntries = summaryEntries
        self.summaryPinnedToBottom = summaryPinnedToBottom
        self.groupingMode = groupingMode
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, parentID, name, subtitle, iconName, accentHex, isLocked
        case defaultLayout, catalogCategory, autoFillEnabled, customCatalogConfig
        case showSummaryRibbon, showItemCountInSummary, summaryEntries, summaryPinnedToBottom, groupingMode
        case sortOrder, createdAt, updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(UUID.self, forKey: .id)
        self.parentID = try c.decodeIfPresent(UUID.self, forKey: .parentID)
        self.name = try c.decode(String.self, forKey: .name)
        self.subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle) ?? ""
        self.iconName = try c.decodeIfPresent(String.self, forKey: .iconName) ?? "folder"
        self.accentHex = try c.decodeIfPresent(String.self, forKey: .accentHex) ?? "#007AFF"
        self.isLocked = try c.decodeIfPresent(Bool.self, forKey: .isLocked) ?? false
        self.defaultLayout = try c.decodeIfPresent(ViewLayoutMode.self, forKey: .defaultLayout) ?? .table
        self.catalogCategory = try c.decodeIfPresent(CatalogCategory.self, forKey: .catalogCategory) ?? .books
        self.autoFillEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoFillEnabled) ?? true
        self.customCatalogConfig = try c.decodeIfPresent(CustomRESTCatalogConfig.self, forKey: .customCatalogConfig)
        self.showSummaryRibbon = try c.decodeIfPresent(Bool.self, forKey: .showSummaryRibbon) ?? false
        self.showItemCountInSummary = try c.decodeIfPresent(Bool.self, forKey: .showItemCountInSummary) ?? false
        self.summaryEntries = try c.decodeIfPresent([CollectionSummaryEntry].self, forKey: .summaryEntries) ?? []
        self.summaryPinnedToBottom = try c.decodeIfPresent(Bool.self, forKey: .summaryPinnedToBottom) ?? false
        self.groupingMode = try c.decodeIfPresent(CollectionGroupingMode.self, forKey: .groupingMode) ?? .dividers
        self.sortOrder = try c.decodeIfPresent(Int.self, forKey: .sortOrder) ?? 0
        self.createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        self.updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }
}

/// Layout mode for the Pinned view.
public enum PinnedLayoutMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case masonry
    case list

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .masonry: return "Cards"
        case .list: return "List"
        }
    }

    public var symbolName: String {
        switch self {
        case .masonry: return "rectangle.grid.2x2"
        case .list: return "list.bullet"
        }
    }
}

/// Explorer layout mode (`Table`, `Gallery`, `Board`, `Charts`).
public enum ViewLayoutMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case table
    case grid
    case kanban
    case charts

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .table: return "Table"
        case .grid: return "Gallery"
        case .kanban: return "Board"
        case .charts: return "Charts"
        }
    }

    public var symbolName: String {
        switch self {
        case .table: return "tablecells"
        case .grid: return "square.grid.2x2"
        case .kanban: return "rectangle.split.3x1"
        case .charts: return "chart.bar.xaxis"
        }
    }
}

public enum FilterOperator: String, Codable, CaseIterable, Sendable, Identifiable {
    case contains
    case equals
    case notEquals
    case greaterThan
    case lessThan
    case isTrue
    case isFalse
    case isEmpty
    case isNotEmpty

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .contains: return "contains"
        case .equals: return "equals"
        case .notEquals: return "is not"
        case .greaterThan: return ">"
        case .lessThan: return "<"
        case .isTrue: return "is checked"
        case .isFalse: return "is unchecked"
        case .isEmpty: return "is empty"
        case .isNotEmpty: return "is not empty"
        }
    }

    public var requiresQueryOperand: Bool {
        switch self {
        case .isTrue, .isFalse, .isEmpty, .isNotEmpty:
            return false
        default:
            return true
        }
    }
}

public struct FilterRule: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var fieldID: UUID
    public var op: FilterOperator
    public var operand: String

    public init(id: UUID = UUID(), fieldID: UUID, op: FilterOperator = .contains, operand: String = "") {
        self.id = id
        self.fieldID = fieldID
        self.op = op
        self.operand = operand
    }
}

/// Saved Smart View attached to a collection (`Views` in Collections Database).
public struct SavedViewDefinition: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var collectionID: UUID
    public var name: String
    public var iconName: String
    public var layout: ViewLayoutMode
    public var kanbanFieldID: UUID?
    public var sortFieldID: UUID?
    public var sortAscending: Bool
    public var matchAllFilters: Bool
    public var filters: [FilterRule]

    public init(
        id: UUID = UUID(),
        collectionID: UUID,
        name: String,
        iconName: String = "eye",
        layout: ViewLayoutMode = .table,
        kanbanFieldID: UUID? = nil,
        sortFieldID: UUID? = nil,
        sortAscending: Bool = true,
        matchAllFilters: Bool = true,
        filters: [FilterRule] = []
    ) {
        self.id = id
        self.collectionID = collectionID
        self.name = name
        self.iconName = iconName
        self.layout = layout
        self.kanbanFieldID = kanbanFieldID
        self.sortFieldID = sortFieldID
        self.sortAscending = sortAscending
        self.matchAllFilters = matchAllFilters
        self.filters = filters
    }
}

/// Document record hydrated from normalized SQLite `documents`, `document_values`, and `document_links` tables.
public struct DocumentRecord: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var shortID: String
    public var collectionID: UUID
    public var isFavorite: Bool
    public var createdAt: Date
    public var updatedAt: Date
    public var values: [UUID: FieldValue]

    public init(
        id: UUID = UUID(),
        shortID: String? = nil,
        collectionID: UUID,
        isFavorite: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        values: [UUID: FieldValue] = [:]
    ) {
        self.id = id
        self.shortID = shortID ?? Self.makeShortID(from: id)
        self.collectionID = collectionID
        self.isFavorite = isFavorite
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.values = values
    }

    private static let shortIDAlphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    /// Deterministic 6-character alphanumeric Short ID (e.g. `UQO6FR`) derived from `UUID`.
    public static func makeShortID(from uuid: UUID) -> String {
        let bytes = withUnsafeBytes(of: uuid.uuid) { Array($0) }
        var chars: [Character] = []
        chars.reserveCapacity(6)
        for i in 0..<6 {
            let mixed = Int(bytes[i]) ^ Int(bytes[i + 6]) ^ Int(bytes[(i * 2) % 16])
            chars.append(shortIDAlphabet[abs(mixed) % shortIDAlphabet.count])
        }
        return String(chars)
    }

    /// Generates a fresh random 6-character Short ID (`New Short ID` action).
    public static func generateRandomShortID() -> String {
        String((0..<6).map { _ in shortIDAlphabet.randomElement()! })
    }

    public func primaryTitle(fields: [FieldDefinition]) -> String {
        let titleFields = fields.filter(\.isPrimaryTitle)
        if !titleFields.isEmpty {
            let joined = titleFields
                .map { values[$0.id]?.formatted(for: $0).trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            if !joined.isEmpty { return joined }
        }
        if let firstText = fields.first(where: { $0.kind == .text }) {
            let val = values[firstText.id]?.stringValue.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !val.isEmpty { return val }
        }
        return "Untitled (\(shortID))"
    }

    public func subtitle(fields: [FieldDefinition]) -> String {
        if let subField = fields.first(where: \.isSubtitle) {
            return values[subField.id]?.formatted(for: subField) ?? ""
        }
        return ""
    }

    public func coverMedia(fields: [FieldDefinition]) -> MediaReference? {
        if let coverField = fields.first(where: \.isCoverImage) ?? fields.first(where: { $0.kind == .image }),
           case .media(let ref) = values[coverField.id] {
            return ref
        }
        return nil
    }
}

/// Portable lossless archive format (`.curiojson`) preserving collections, sub-collections, lists, fields, docs, and cross-links.
public struct CurioWorkspaceArchive: Codable, Sendable {
    public var formatVersion: Int
    public var exportedAt: Date
    public var collections: [CollectionSchema]
    public var picklists: [PicklistDefinition]
    public var fields: [FieldDefinition]
    public var savedViews: [SavedViewDefinition]
    public var documents: [DocumentRecord]

    public init(
        formatVersion: Int = 2,
        exportedAt: Date = Date(),
        collections: [CollectionSchema],
        picklists: [PicklistDefinition],
        fields: [FieldDefinition],
        savedViews: [SavedViewDefinition],
        documents: [DocumentRecord]
    ) {
        self.formatVersion = formatVersion
        self.exportedAt = exportedAt
        self.collections = collections
        self.picklists = picklists
        self.fields = fields
        self.savedViews = savedViews
        self.documents = documents
    }
}
