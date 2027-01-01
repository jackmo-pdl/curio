import AppIntents
import CurioCore
import Foundation

// MARK: - 1. Extended Privacy-Hardened AppEntities (`Lists`, `List Items`, `Views`, `Summaries`, `Fields`, `Locations`)

public struct CurioListEntity: AppEntity, Identifiable, Sendable {
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "List",
        numericFormat: "\(placeholder: .int) lists"
    )
    public static let defaultQuery = CurioListEntityQuery()
    public static var isEligibleForSearch: Bool { false }

    public let id: UUID

    @Property(title: "Name")
    public var name: String

    @Property(title: "Item Count")
    public var itemCount: Int

    @Property(title: "Items")
    public var itemNames: [String]

    public init(id: UUID, name: String, itemNames: [String]) {
        self.id = id
        self.name = name
        self.itemCount = itemNames.count
        self.itemNames = itemNames
    }

    public init(picklist: PicklistDefinition) {
        self.init(
            id: picklist.id,
            name: picklist.name,
            itemNames: picklist.options.sorted(by: { $0.sortOrder < $1.sortOrder }).map(\.name)
        )
    }

    static func appLockedPlaceholder(id: UUID) -> CurioListEntity {
        CurioListEntity(id: id, name: "Locked List", itemNames: [])
    }

    public var displayRepresentation: DisplayRepresentation {
        let label = "\(itemCount) item\(itemCount == 1 ? "" : "s")"
        return DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(label)",
            image: .init(systemName: "list.bullet.rectangle")
        )
    }
}

@MainActor
private func isPicklistEligibleIgnoringLock(_ listID: UUID, in core: CurioVaultSessionStore) -> Bool {
    guard core.picklists.contains(where: { $0.id == listID }) else { return false }
    let colsByID = Dictionary(uniqueKeysWithValues: core.collections.map { ($0.id, $0) })
    let refCols = core.fieldsByCollection.values.joined()
        .filter { $0.configuration.sharedPicklistID == listID }
        .compactMap { colsByID[$0.collectionID] }
    if !refCols.isEmpty && refCols.allSatisfy({ $0.effectiveShortcutsPolicy == .disabled }) {
        return false
    }
    return true
}

public struct CurioListEntityQuery: EntityStringQuery {
    public init() {}

    @MainActor
    public func entities(for identifiers: [UUID]) async throws -> [CurioListEntity] {
        let (host, core) = try resolveShortcutsCoreVaultStore()
        if host.shortcutsIsAppLocked {
            return identifiers.compactMap { id in
                isPicklistEligibleIgnoringLock(id, in: core)
                    ? CurioListEntity.appLockedPlaceholder(id: id)
                    : nil
            }
        }
        let byID = Dictionary(uniqueKeysWithValues: core.shortcutsAccessiblePicklists().map { ($0.id, $0) })
        return identifiers.compactMap { byID[$0].map(CurioListEntity.init(picklist:)) }
    }

    @MainActor
    public func entities(matching string: String) async throws -> [CurioListEntity] {
        let (host, core) = try resolveShortcutsCoreVaultStore()
        guard !host.shortcutsIsAppLocked else { return [] }
        return core.shortcutsAllLists(matching: string).map(CurioListEntity.init(picklist:))
    }

    @MainActor
    public func suggestedEntities() async throws -> [CurioListEntity] {
        let (host, core) = try resolveShortcutsCoreVaultStore()
        guard !host.shortcutsIsAppLocked else { return [] }
        return core.shortcutsAccessiblePicklists().map(CurioListEntity.init(picklist:))
    }
}

public struct CurioListItemEntity: AppEntity, Identifiable, Sendable {
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "List Item",
        numericFormat: "\(placeholder: .int) list items"
    )
    public static let defaultQuery = CurioListItemEntityQuery()
    public static var isEligibleForSearch: Bool { false }

    /// Composite `"<listUUID>::<optionUUID>"` identifier so lookups resolve in O(1) across sessions.
    public let id: String

    @Property(title: "Name")
    public var name: String

    @Property(title: "List Name")
    public var listName: String

    @Property(title: "Color Hex")
    public var colorHex: String

    @Property(title: "Sort Order")
    public var sortOrder: Int

    public let listID: UUID
    public let optionID: UUID

    fileprivate init(
        listID: UUID,
        optionID: UUID,
        name: String,
        listName: String,
        colorHex: String,
        sortOrder: Int
    ) {
        self.id = "\(listID.uuidString)::\(optionID.uuidString)"
        self.listID = listID
        self.optionID = optionID
        self.name = name
        self.listName = listName
        self.colorHex = colorHex
        self.sortOrder = sortOrder
    }

    public init(list: PicklistDefinition, option: PicklistOption) {
        self.init(
            listID: list.id,
            optionID: option.id,
            name: option.name,
            listName: list.name,
            colorHex: option.colorHex,
            sortOrder: option.sortOrder
        )
    }

    static func appLockedPlaceholder(listID: UUID, optionID: UUID) -> CurioListItemEntity {
        CurioListItemEntity(
            listID: listID,
            optionID: optionID,
            name: "Locked Item",
            listName: "Locked List",
            colorHex: "#8E8E93",
            sortOrder: 0
        )
    }

    fileprivate static func parseCompositeID(_ raw: String) -> (listID: UUID, optionID: UUID)? {
        let parts = raw.components(separatedBy: "::")
        guard parts.count == 2,
              let lid = UUID(uuidString: parts[0]),
              let oid = UUID(uuidString: parts[1]) else {
            return nil
        }
        return (lid, oid)
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(listName)",
            image: .init(systemName: "tag.fill")
        )
    }
}

public struct CurioListItemEntityQuery: EntityStringQuery {
    public init() {}

    @MainActor
    public func entities(for identifiers: [String]) async throws -> [CurioListItemEntity] {
        let (host, core) = try resolveShortcutsCoreVaultStore()
        if host.shortcutsIsAppLocked {
            let allListsByID = Dictionary(uniqueKeysWithValues: core.picklists.map { ($0.id, $0) })
            return identifiers.compactMap { raw in
                guard let (lid, oid) = CurioListItemEntity.parseCompositeID(raw),
                      isPicklistEligibleIgnoringLock(lid, in: core),
                      let list = allListsByID[lid],
                      list.options.contains(where: { $0.id == oid }) else {
                    return nil
                }
                return CurioListItemEntity.appLockedPlaceholder(listID: lid, optionID: oid)
            }
        }
        let listsByID = Dictionary(uniqueKeysWithValues: core.shortcutsAccessiblePicklists().map { ($0.id, $0) })
        return identifiers.compactMap { raw in
            guard let (lid, oid) = CurioListItemEntity.parseCompositeID(raw),
                  let list = listsByID[lid],
                  let opt = list.options.first(where: { $0.id == oid }) else {
                return nil
            }
            return CurioListItemEntity(list: list, option: opt)
        }
    }

    @MainActor
    public func entities(matching string: String) async throws -> [CurioListItemEntity] {
        let (host, core) = try resolveShortcutsCoreVaultStore()
        guard !host.shortcutsIsAppLocked else { return [] }
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var out: [CurioListItemEntity] = []
        for list in core.shortcutsAccessiblePicklists() {
            for opt in list.options.sorted(by: { $0.sortOrder < $1.sortOrder }) {
                if trimmed.isEmpty
                    || opt.name.lowercased().contains(trimmed)
                    || list.name.lowercased().contains(trimmed) {
                    out.append(CurioListItemEntity(list: list, option: opt))
                }
            }
        }
        return out
    }

    @MainActor
    public func suggestedEntities() async throws -> [CurioListItemEntity] {
        let (host, core) = try resolveShortcutsCoreVaultStore()
        guard !host.shortcutsIsAppLocked else { return [] }
        var out: [CurioListItemEntity] = []
        for list in core.shortcutsAccessiblePicklists() {
            for opt in list.options.sorted(by: { $0.sortOrder < $1.sortOrder }) {
                out.append(CurioListItemEntity(list: list, option: opt))
                if out.count >= 40 { return out }
            }
        }
        return out
    }
}

public struct CurioSavedViewEntity: AppEntity, Identifiable, Sendable {
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "View",
        numericFormat: "\(placeholder: .int) views"
    )
    public static let defaultQuery = CurioSavedViewEntityQuery()
    public static var isEligibleForSearch: Bool { false }

    public let id: UUID
    public let collectionID: UUID
    private let symbolName: String

    @Property(title: "Name")
    public var name: String

    @Property(title: "Collection")
    public var collectionName: String

    @Property(title: "Layout")
    public var layoutName: String

    @Property(title: "Filter Count")
    public var filterCount: Int

    fileprivate init(
        id: UUID,
        collectionID: UUID,
        symbolName: String,
        name: String,
        collectionName: String,
        layoutName: String,
        filterCount: Int
    ) {
        self.id = id
        self.collectionID = collectionID
        self.symbolName = symbolName
        self.name = name
        self.collectionName = collectionName
        self.layoutName = layoutName
        self.filterCount = filterCount
    }

    public init(view: SavedViewDefinition, collectionName: String) {
        self.init(
            id: view.id,
            collectionID: view.collectionID,
            symbolName: view.layout.symbolName,
            name: view.name,
            collectionName: collectionName,
            layoutName: view.layout.rawValue.localizedCapitalized,
            filterCount: view.filters.count
        )
    }

    static func appLockedPlaceholder(id: UUID, collectionID: UUID) -> CurioSavedViewEntity {
        CurioSavedViewEntity(
            id: id,
            collectionID: collectionID,
            symbolName: "lock.fill",
            name: "Locked View",
            collectionName: "Locked Collection",
            layoutName: "Locked",
            filterCount: 0
        )
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(collectionName) — \(layoutName)",
            image: .init(systemName: symbolName)
        )
    }
}

public struct CurioSavedViewEntityQuery: EntityStringQuery {
    public init() {}

    @MainActor
    public func entities(for identifiers: [UUID]) async throws -> [CurioSavedViewEntity] {
        let (host, core) = try resolveShortcutsCoreVaultStore()
        let colsByID = Dictionary(uniqueKeysWithValues: core.collections.map { ($0.id, $0) })
        if host.shortcutsIsAppLocked {
            let allViewsByID = Dictionary(
                uniqueKeysWithValues: core.savedViews.map { ($0.id, $0) }
            )
            return identifiers.compactMap { id in
                guard let view = allViewsByID[id],
                      let col = colsByID[view.collectionID],
                      col.effectiveShortcutsPolicy != .disabled else { return nil }
                return CurioSavedViewEntity.appLockedPlaceholder(id: view.id, collectionID: view.collectionID)
            }
        }
        let useBlind = CurioPrivacyPolicy.shared.useBlindShortcutAliases
        let eligibleViews = Dictionary(uniqueKeysWithValues: core.shortcutsEligibleSavedViews().map { ($0.id, $0) })
        return identifiers.compactMap { id in
            guard let view = eligibleViews[id],
                  let col = colsByID[view.collectionID] else { return nil }
            let colLabel = col.shortcutsDisplayTitle(useBlindAlias: useBlind)
            return CurioSavedViewEntity(view: view, collectionName: colLabel)
        }
    }

    @MainActor
    public func entities(matching string: String) async throws -> [CurioSavedViewEntity] {
        let (host, core) = try resolveShortcutsCoreVaultStore()
        guard !host.shortcutsIsAppLocked else { return [] }
        let colsByID = Dictionary(uniqueKeysWithValues: core.collections.map { ($0.id, $0) })
        let useBlind = CurioPrivacyPolicy.shared.useBlindShortcutAliases
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return core.shortcutsEligibleSavedViews().compactMap { view in
            guard let col = colsByID[view.collectionID] else { return nil }
            let colLabel = col.shortcutsDisplayTitle(useBlindAlias: useBlind)
            if !trimmed.isEmpty {
                let matchesView = view.name.lowercased().contains(trimmed)
                let matchesCol = useBlind
                    ? col.shortcutsAliasCode.lowercased().contains(trimmed)
                    : col.name.lowercased().contains(trimmed)
                guard matchesView || matchesCol else { return nil }
            }
            return CurioSavedViewEntity(view: view, collectionName: colLabel)
        }
    }

    @MainActor
    public func suggestedEntities() async throws -> [CurioSavedViewEntity] {
        try await entities(matching: "")
    }
}

public struct CurioSummaryEntity: AppEntity, Identifiable, Sendable {
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "Summary",
        numericFormat: "\(placeholder: .int) summaries"
    )
    public static let defaultQuery = CurioSummaryEntityQuery()
    public static var isEligibleForSearch: Bool { false }

    public let id: UUID

    @Property(title: "Title")
    public var title: String

    @Property(title: "Collection")
    public var collectionName: String

    @Property(title: "Function")
    public var functionName: String

    @Property(title: "Formatted Value")
    public var formattedValue: String

    @Property(title: "Numeric Value")
    public var numericValue: Double?

    public init(snapshot: CurioEvaluatedSummarySnapshot) {
        self.id = snapshot.id
        self.title = snapshot.title
        self.collectionName = snapshot.collectionName
        self.functionName = snapshot.functionName
        self.formattedValue = snapshot.formattedValue
        self.numericValue = snapshot.numericValue
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(title): \(formattedValue)",
            subtitle: "\(collectionName) — \(functionName)",
            image: .init(systemName: "chart.bar.xaxis")
        )
    }
}

public struct CurioSummaryEntityQuery: EntityStringQuery {
    public init() {}

    @MainActor
    public func entities(for identifiers: [UUID]) async throws -> [CurioSummaryEntity] {
        let (host, core) = try resolveShortcutsCoreVaultStore()
        guard !host.shortcutsIsAppLocked else { return [] }
        let byID = Dictionary(uniqueKeysWithValues: core.shortcutsEvaluatedSummaries().map { ($0.id, $0) })
        return identifiers.compactMap { byID[$0].map(CurioSummaryEntity.init(snapshot:)) }
    }

    @MainActor
    public func entities(matching string: String) async throws -> [CurioSummaryEntity] {
        let (host, core) = try resolveShortcutsCoreVaultStore()
        guard !host.shortcutsIsAppLocked else { return [] }
        return core.shortcutsEvaluatedSummaries(matching: string).map(CurioSummaryEntity.init(snapshot:))
    }

    @MainActor
    public func suggestedEntities() async throws -> [CurioSummaryEntity] {
        let (host, core) = try resolveShortcutsCoreVaultStore()
        guard !host.shortcutsIsAppLocked else { return [] }
        return core.shortcutsEvaluatedSummaries().map(CurioSummaryEntity.init(snapshot:))
    }
}

public struct CurioFieldEntity: AppEntity, Identifiable, Sendable {
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "Field",
        numericFormat: "\(placeholder: .int) fields"
    )
    public static let defaultQuery = CurioFieldEntityQuery()
    public static var isEligibleForSearch: Bool { false }

    public let id: UUID
    public let collectionID: UUID
    private let symbolName: String

    @Property(title: "Name")
    public var name: String

    @Property(title: "Field Type")
    public var typeName: String

    @Property(title: "Collection")
    public var collectionName: String

    @Property(title: "Primary Title")
    public var isPrimaryTitle: Bool

    @Property(title: "Formula Expression")
    public var formulaExpression: String?

    fileprivate init(
        id: UUID,
        collectionID: UUID,
        symbolName: String,
        name: String,
        typeName: String,
        collectionName: String,
        isPrimaryTitle: Bool,
        formulaExpression: String?
    ) {
        self.id = id
        self.collectionID = collectionID
        self.symbolName = symbolName
        self.name = name
        self.typeName = typeName
        self.collectionName = collectionName
        self.isPrimaryTitle = isPrimaryTitle
        self.formulaExpression = formulaExpression
    }

    public init(field: FieldDefinition, collectionName: String) {
        self.init(
            id: field.id,
            collectionID: field.collectionID,
            symbolName: field.kind.symbolName,
            name: field.name,
            typeName: field.kind.displayName,
            collectionName: collectionName,
            isPrimaryTitle: field.isPrimaryTitle,
            formulaExpression: field.configuration.formulaExpression
        )
    }

    static func appLockedPlaceholder(id: UUID, collectionID: UUID) -> CurioFieldEntity {
        CurioFieldEntity(
            id: id,
            collectionID: collectionID,
            symbolName: "lock.fill",
            name: "Locked Field",
            typeName: "Locked",
            collectionName: "Locked Collection",
            isPrimaryTitle: false,
            formulaExpression: nil
        )
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(collectionName) — \(typeName)",
            image: .init(systemName: symbolName)
        )
    }
}

public struct CurioFieldEntityQuery: EntityStringQuery {
    public init() {}

    @MainActor
    public func entities(for identifiers: [UUID]) async throws -> [CurioFieldEntity] {
        let (host, core) = try resolveShortcutsCoreVaultStore()
        if host.shortcutsIsAppLocked {
            var eligibleFieldCollectionIDs: [UUID: UUID] = [:]
            for col in core.collections
            where col.effectiveShortcutsPolicy != .disabled
                && !(col.containerKind == .webClips && CurioPrivacyPolicy.shared.isOfflineModeEnabled) {
                for field in core.fields(for: col.id)
                where field.kind != .secret && !(field.kind == .group && field.configuration.groupItemKind == .secret) {
                    eligibleFieldCollectionIDs[field.id] = col.id
                }
            }
            return identifiers.compactMap { id in
                guard let colID = eligibleFieldCollectionIDs[id] else { return nil }
                return CurioFieldEntity.appLockedPlaceholder(id: id, collectionID: colID)
            }
        }
        let useBlind = CurioPrivacyPolicy.shared.useBlindShortcutAliases
        var byID: [UUID: (FieldDefinition, String)] = [:]
        for col in core.shortcutsEligibleCollections() where core.isCollectionAccessibleInShortcuts(col) {
            let colLabel = col.shortcutsDisplayTitle(useBlindAlias: useBlind)
            for field in core.fields(for: col.id)
            where field.kind != .secret && !(field.kind == .group && field.configuration.groupItemKind == .secret) {
                byID[field.id] = (field, colLabel)
            }
        }
        return identifiers.compactMap { id in
            guard let (field, colName) = byID[id] else { return nil }
            return CurioFieldEntity(field: field, collectionName: colName)
        }
    }

    @MainActor
    public func entities(matching string: String) async throws -> [CurioFieldEntity] {
        let (host, core) = try resolveShortcutsCoreVaultStore()
        guard !host.shortcutsIsAppLocked else { return [] }
        let useBlind = CurioPrivacyPolicy.shared.useBlindShortcutAliases
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var out: [CurioFieldEntity] = []
        for col in core.shortcutsEligibleCollections() where core.isCollectionAccessibleInShortcuts(col) {
            let colLabel = col.shortcutsDisplayTitle(useBlindAlias: useBlind)
            for field in core.fields(for: col.id)
            where field.kind != .secret && !(field.kind == .group && field.configuration.groupItemKind == .secret) {
                let matchesCol = useBlind
                    ? col.shortcutsAliasCode.lowercased().contains(trimmed)
                    : col.name.lowercased().contains(trimmed)
                if trimmed.isEmpty
                    || field.name.lowercased().contains(trimmed)
                    || matchesCol {
                    out.append(CurioFieldEntity(field: field, collectionName: colLabel))
                }
            }
        }
        return out
    }

    @MainActor
    public func suggestedEntities() async throws -> [CurioFieldEntity] {
        Array((try await entities(matching: "")).prefix(40))
    }
}

public struct CurioLocationEntity: AppEntity, Identifiable, Sendable {
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "Location",
        numericFormat: "\(placeholder: .int) locations"
    )
    public static let defaultQuery = CurioLocationEntityQuery()
    public static var isEligibleForSearch: Bool { false }

    public let id: String

    @Property(title: "Address")
    public var address: String

    @Property(title: "Label")
    public var label: String?

    @Property(title: "Latitude")
    public var latitude: Double?

    @Property(title: "Longitude")
    public var longitude: Double?

    @Property(title: "Map URL")
    public var mapURL: URL?

    @Property(title: "Directions URL")
    public var directionsURL: URL?

    public init(documentID: UUID, fieldID: UUID? = nil, fieldName: String, value: AddressFieldValue) {
        let fieldToken = fieldID?.uuidString ?? fieldName
        self.id = "\(documentID.uuidString)::\(fieldToken)"
        self.address = value.singleLineSummary
        self.label = value.label
        self.latitude = value.latitude
        self.longitude = value.longitude
        self.mapURL = value.appleMapsURL
        self.directionsURL = value.appleMapsDirectionsURL
    }

    public var displayRepresentation: DisplayRepresentation {
        let coordsText: String
        if let lat = latitude, let lon = longitude {
            coordsText = String(format: "%.4f, %.4f", lat, lon)
        } else {
            coordsText = "Street Address"
        }
        return DisplayRepresentation(
            title: "\(address)",
            subtitle: "\(coordsText)",
            image: .init(systemName: "mappin.and.ellipse")
        )
    }
}

public struct CurioLocationEntityQuery: EntityQuery {
    public init() {}

    @MainActor
    public func entities(for identifiers: [String]) async throws -> [CurioLocationEntity] {
        let (host, core) = try resolveShortcutsCoreVaultStore()
        guard !host.shortcutsIsAppLocked else { return [] }
        return identifiers.compactMap { raw in
            let parts = raw.components(separatedBy: "::")
            guard let docID = parts.first.flatMap(UUID.init(uuidString:)),
                  let doc = core.documentsByID[docID],
                  let col = core.collections.first(where: { $0.id == doc.collectionID }),
                  col.effectiveShortcutsPolicy == .allowed,
                  core.shortcutsIsCollectionUnlocked(col) else { return nil }
            let fieldToken = parts.count >= 2 ? parts[1] : ""
            let parsedFieldID = UUID(uuidString: fieldToken)
            guard let resolved = try? core.shortcutsExtractAddressFieldAndValue(
                fieldID: parsedFieldID,
                fieldNamed: parsedFieldID == nil ? fieldToken : nil,
                on: doc
            ) else {
                return nil
            }
            return CurioLocationEntity(
                documentID: doc.id,
                fieldID: resolved.field.id,
                fieldName: resolved.field.name,
                value: resolved.address
            )
        }
    }

    @MainActor
    public func suggestedEntities() async throws -> [CurioLocationEntity] {
        []
    }
}

// MARK: - 2. Schema Field Type AppEnum (Stable Persisted Raw Values)

public enum CurioShortcutFieldKind: String, AppEnum, Sendable {
    case text
    case multilineText
    case codeBlock
    case barcode
    case integer
    case decimal
    case currency
    case checkbox
    case rating
    case date
    case timeInterval
    case select
    case multiSelect
    case url
    case email
    case phone
    case address
    case color
    case image
    case attachment
    case documentReference
    case documents
    case group
    case formula
    case secret

    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Field Type")
    public static let caseDisplayRepresentations: [CurioShortcutFieldKind: DisplayRepresentation] = [
        .text: "Short Text",
        .multilineText: "Long Text",
        .codeBlock: "Code Block",
        .barcode: "Barcode / QR Code",
        .integer: "Integer Number",
        .decimal: "Decimal Number",
        .currency: "Currency",
        .checkbox: "Checkbox",
        .rating: "Star Rating (0–5)",
        .date: "Date",
        .timeInterval: "Duration / Time",
        .select: "Single-Select (List)",
        .multiSelect: "Multi-Select (Tags)",
        .url: "URL / Link",
        .email: "Email",
        .phone: "Phone",
        .address: "Address / Map",
        .color: "Color Swatch",
        .image: "Image / Photo",
        .attachment: "File / PDF",
        .documentReference: "Linked Document",
        .documents: "Linked Documents (Multi)",
        .group: "Repeating Group",
        .formula: "Formula",
        .secret: "Encrypted Password"
    ]

    public var coreKind: FieldKind {
        switch self {
        case .text: return .text
        case .multilineText: return .multilineText
        case .codeBlock: return .codeBlock
        case .barcode: return .barcode
        case .integer: return .integer
        case .decimal: return .decimal
        case .currency: return .currency
        case .checkbox: return .checkbox
        case .rating: return .rating
        case .date: return .date
        case .timeInterval: return .timeInterval
        case .select: return .select
        case .multiSelect: return .multiSelect
        case .url: return .url
        case .email: return .email
        case .phone: return .phone
        case .address: return .address
        case .color: return .color
        case .image: return .image
        case .attachment: return .attachment
        case .documentReference: return .documentReference
        case .documents: return .documents
        case .group: return .group
        case .formula: return .formula
        case .secret: return .secret
        }
    }
}

// MARK: - 3. `Find & Filter` Intents

public struct CurioFindCollectionsIntent: AppIntent {
    public static let title: LocalizedStringResource = "Find Collections"
    public static let description = IntentDescription(
        "Finds unlocked or accessible Curio collections matching an optional search query.",
        categoryName: "Find & Filter"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "Search Query", default: "")
    public var query: String

    @Parameter(title: "Include Sub-Collections", default: true)
    public var includeSubcollections: Bool

    public static var parameterSummary: some ParameterSummary {
        Summary("Find collections matching \(\.$query)") {
            \.$includeSubcollections
        }
    }

    public init() {}

    public init(query: String = "", includeSubcollections: Bool = true) {
        self.query = query
        self.includeSubcollections = includeSubcollections
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<[CurioCollectionEntity]> {
        let (store, lease) = try await resolveAuthorizedShortcutsHostStore(actionName: "Find Collections")
        defer { lease.end() }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let results = store.shortcutsEligibleCollections().filter { col in
            if !includeSubcollections && col.parentID != nil { return false }
            guard !trimmed.isEmpty else { return true }
            if col.shortcutsAliasCode.lowercased().contains(trimmed) || col.id.uuidString.lowercased().contains(trimmed) {
                return true
            }
            guard !shouldRedactCollectionPreAuth(col, in: store) else {
                return false
            }
            return col.name.lowercased().contains(trimmed)
                || col.subtitle.lowercased().contains(trimmed)
        }.map { CurioCollectionEntity.from(collection: $0, in: store) }

        CurioPrivacyPolicy.shared.recordShortcutsActivity(
            actionName: "Find Collections",
            targetLabel: "Matched \(results.count)",
            status: "Allowed"
        )
        return .result(value: results)
    }
}

public struct CurioFindListsIntent: AppIntent {
    public static let title: LocalizedStringResource = "Find Lists"
    public static let description = IntentDescription(
        "Finds reusable Shared Lists in Curio matching an optional search query.",
        categoryName: "Find & Filter"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "Search Query", default: "")
    public var query: String

    public static var parameterSummary: some ParameterSummary {
        Summary("Find lists matching \(\.$query)")
    }

    public init() {}

    public init(query: String = "") {
        self.query = query
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<[CurioListEntity]> {
        let (_, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: "Find Lists")
        defer { lease.end() }
        let matches = core.shortcutsAllLists(matching: query).map(CurioListEntity.init(picklist:))
        CurioPrivacyPolicy.shared.recordShortcutsActivity(
            actionName: "Find Lists",
            targetLabel: "Matched \(matches.count)",
            status: "Allowed"
        )
        return .result(value: matches)
    }
}

public struct CurioFindListItemsIntent: AppIntent {
    public static let title: LocalizedStringResource = "Find List Items"
    public static let description = IntentDescription(
        "Finds selectable List Items across all Shared Lists or inside a specific List.",
        categoryName: "Find & Filter"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "Search Query", default: "")
    public var query: String

    @Parameter(title: "List (Optional)")
    public var list: CurioListEntity?

    public static var parameterSummary: some ParameterSummary {
        Summary("Find list items matching \(\.$query)") {
            \.$list
        }
    }

    public init() {}

    public init(query: String = "", list: CurioListEntity? = nil) {
        self.query = query
        self.list = list
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<[CurioListItemEntity]> {
        let (_, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: "Find List Items")
        defer { lease.end() }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let targetLists = core.shortcutsAccessiblePicklists().filter { candidate in
            if let list { return candidate.id == list.id }
            return true
        }
        var results: [CurioListItemEntity] = []
        for targetList in targetLists {
            for opt in targetList.options.sorted(by: { $0.sortOrder < $1.sortOrder }) {
                if trimmed.isEmpty || opt.name.lowercased().contains(trimmed) {
                    results.append(CurioListItemEntity(list: targetList, option: opt))
                }
            }
        }
        let resolvedListLabel: String = {
            guard let list else { return "All Shared Lists" }
            return core.picklists.first(where: { $0.id == list.id })?.name ?? list.name
        }()
        CurioPrivacyPolicy.shared.recordShortcutsActivity(
            actionName: "Find List Items",
            targetLabel: resolvedListLabel,
            status: "Allowed (\(results.count))"
        )
        return .result(value: results)
    }
}

public struct CurioFindSummariesIntent: AppIntent {
    public static let title: LocalizedStringResource = "Find Summaries"
    public static let description = IntentDescription(
        "Finds and evaluates live Summary Bar and footer aggregates across all unlocked collections or a chosen collection.",
        categoryName: "Find & Filter"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "Search Query", default: "")
    public var query: String

    @Parameter(title: "Collection (Optional)")
    public var collection: CurioCollectionEntity?

    public static var parameterSummary: some ParameterSummary {
        Summary("Find summaries matching \(\.$query)") {
            \.$collection
        }
    }

    public init() {}

    public init(query: String = "", collection: CurioCollectionEntity? = nil) {
        self.query = query
        self.collection = collection
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<[CurioSummaryEntity]> {
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: "Find Summaries")
        defer { lease.end() }
        if let colEntity = collection {
            guard let col = host.shortcutsCollection(id: colEntity.id) else {
                throw CurioSecurityError.vaultLocked
            }
            try await authorizeShortcutsCollection(col, in: host, actionName: "Find Summaries")
        }
        let evaluated = core.shortcutsEvaluatedSummaries(in: collection?.id, matching: query)
            .map(CurioSummaryEntity.init(snapshot:))
        return .result(value: evaluated)
    }
}

public struct CurioFindViewsIntent: AppIntent {
    public static let title: LocalizedStringResource = "Find Views"
    public static let description = IntentDescription(
        "Finds Saved Smart Views (Table, Gallery, Kanban Board, or Charts) across unlocked collections.",
        categoryName: "Find & Filter"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "Search Query", default: "")
    public var query: String

    @Parameter(title: "Collection (Optional)")
    public var collection: CurioCollectionEntity?

    public static var parameterSummary: some ParameterSummary {
        Summary("Find views matching \(\.$query)") {
            \.$collection
        }
    }

    public init() {}

    public init(query: String = "", collection: CurioCollectionEntity? = nil) {
        self.query = query
        self.collection = collection
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<[CurioSavedViewEntity]> {
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: "Find Views")
        defer { lease.end() }
        if let colEntity = collection {
            guard let col = host.shortcutsCollection(id: colEntity.id) else {
                throw CurioSecurityError.vaultLocked
            }
            try await authorizeShortcutsCollection(col, in: host, actionName: "Find Views")
        }
        let colsByID = Dictionary(uniqueKeysWithValues: core.collections.map { ($0.id, $0) })
        let useBlind = CurioPrivacyPolicy.shared.useBlindShortcutAliases
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let views = core.shortcutsEligibleSavedViews(
            in: collection?.id,
            includeBiometricGatedWhenAuthorized: collection != nil
        ).compactMap { view -> CurioSavedViewEntity? in
            guard let col = colsByID[view.collectionID] else { return nil }
            let colLabel = col.shortcutsDisplayTitle(useBlindAlias: useBlind)
            if !trimmed.isEmpty {
                let matchesCol = useBlind
                    ? col.shortcutsAliasCode.lowercased().contains(trimmed)
                    : col.name.lowercased().contains(trimmed)
                guard view.name.lowercased().contains(trimmed) || matchesCol else {
                    return nil
                }
            }
            return CurioSavedViewEntity(view: view, collectionName: colLabel)
        }
        return .result(value: views)
    }
}

// MARK: - 4. `Collections & Schema` Intents

public struct CurioGetCollectionFieldsIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Collection Fields"
    public static let description = IntentDescription(
        "Returns all fields and types configured in a Curio collection's schema.",
        categoryName: "Collections & Schema"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Collection",
        requestValueDialog: "Which collection?",
        requestDisambiguationDialog: "Which collection?"
    )
    public var collection: CurioCollectionEntity

    public static var parameterSummary: some ParameterSummary {
        Summary("Get fields in \(\.$collection)")
    }

    public init() {}

    public init(collection: CurioCollectionEntity) {
        self.collection = collection
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<[CurioFieldEntity]> {
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: "Get Collection Fields")
        defer { lease.end() }
        guard let col = host.shortcutsCollection(id: collection.id) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: "Get Collection Fields")
        let colLabel = col.shortcutsDisplayTitle(useBlindAlias: CurioPrivacyPolicy.shared.useBlindShortcutAliases)
        let entities = core.fields(for: col.id)
            .filter { $0.kind != .secret && !($0.kind == .group && $0.configuration.groupItemKind == .secret) }
            .map { CurioFieldEntity(field: $0, collectionName: colLabel) }
        return .result(value: entities)
    }
}

public struct CurioUpsertCollectionFieldIntent: AppIntent {
    public static let title: LocalizedStringResource = "Add or Configure Field"
    public static let description = IntentDescription(
        "Adds a new typed field to a Curio collection (or updates an existing field's options, formula, currency, or linked target collection).",
        categoryName: "Collections & Schema"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Collection",
        requestValueDialog: "Which collection?",
        requestDisambiguationDialog: "Which collection?"
    )
    public var collection: CurioCollectionEntity

    @Parameter(title: "Field Name")
    public var fieldName: String

    @Parameter(
        title: "Field Type",
        default: .text,
        requestDisambiguationDialog: "Which field type?"
    )
    public var fieldType: CurioShortcutFieldKind

    @Parameter(
        title: "Choices or Shared List Name",
        description: "Comma-separated choices (e.g. 'Low, Medium, High') or the name of an existing Shared List."
    )
    public var optionsOrSharedList: String?

    @Parameter(
        title: "Formula Expression",
        description: "Curio formula, e.g. ROUND({Quantity} * {Unit Price}, 2) or DAYS_SINCE({Date})."
    )
    public var formulaExpression: String?

    @Parameter(title: "Currency Code (e.g. USD, EUR)")
    public var currencyCode: String?

    @Parameter(title: "Target Linked Collection")
    public var targetCollection: CurioCollectionEntity?

    @Parameter(title: "Create Reciprocal Backlink", default: true)
    public var createReciprocalInverse: Bool

    @Parameter(title: "Show in Table / List", default: true)
    public var showInTable: Bool

    @Parameter(title: "Use as Card Subtitle", default: false)
    public var isSubtitle: Bool

    public static var parameterSummary: some ParameterSummary {
        Switch(\.$fieldType) {
            Case([.select, .multiSelect]) {
                Summary("Add \(\.$fieldType) field \(\.$fieldName) to \(\.$collection)") {
                    \.$optionsOrSharedList
                    \.$showInTable
                    \.$isSubtitle
                }
            }
            Case(.formula) {
                Summary("Add \(\.$fieldType) field \(\.$fieldName) to \(\.$collection)") {
                    \.$formulaExpression
                    \.$currencyCode
                    \.$showInTable
                }
            }
            Case(.currency) {
                Summary("Add \(\.$fieldType) field \(\.$fieldName) to \(\.$collection)") {
                    \.$currencyCode
                    \.$showInTable
                    \.$isSubtitle
                }
            }
            Case([.documentReference, .documents]) {
                Summary("Add \(\.$fieldType) field \(\.$fieldName) to \(\.$collection) linking \(\.$targetCollection)") {
                    \.$createReciprocalInverse
                    \.$showInTable
                }
            }
            DefaultCase {
                Summary("Add \(\.$fieldType) field \(\.$fieldName) to \(\.$collection)") {
                    \.$showInTable
                    \.$isSubtitle
                }
            }
        }
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<CurioFieldEntity> & ProvidesDialog {
        let actionLabel = "Configure Field (\(fieldName))"
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: actionLabel)
        defer { lease.end() }
        guard let col = host.shortcutsCollection(id: collection.id) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: actionLabel)

        let saved = try core.shortcutsUpsertField(
            in: col.id,
            name: fieldName,
            kind: fieldType.coreKind,
            optionsOrSharedList: optionsOrSharedList,
            formulaExpression: formulaExpression,
            currencyCode: currencyCode,
            targetCollectionID: targetCollection?.id,
            createReciprocalInverse: createReciprocalInverse,
            showInTable: showInTable,
            isSubtitle: isSubtitle
        )
        notifyHostStoreAfterExternalCoreMutation()
        let entity = CurioFieldEntity(field: saved, collectionName: col.name)
        return .result(
            value: entity,
            dialog: "Configured field \"\(saved.name)\" (\(saved.kind.displayName)) in \(col.name)."
        )
    }
}

public struct CurioDeleteCollectionFieldIntent: AppIntent {
    public static let title: LocalizedStringResource = "Delete Field from Collection"
    public static let description = IntentDescription(
        "Removes a field from a Curio collection after confirmation (primary Title fields are protected).",
        categoryName: "Collections & Schema"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Field",
        requestValueDialog: "Which field should be deleted?",
        requestDisambiguationDialog: "Which field?"
    )
    public var field: CurioFieldEntity

    public static var parameterSummary: some ParameterSummary {
        Summary("Delete field \(\.$field)")
    }

    public init() {}

    public init(field: CurioFieldEntity) {
        self.field = field
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: "Delete Field from Collection")
        defer { lease.end() }
        guard let col = host.shortcutsCollection(id: field.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        let realFieldName = core.fields(for: col.id).first(where: { $0.id == field.id })?.name ?? field.name
        try await authorizeShortcutsCollection(col, in: host, actionName: "Delete Field (\(realFieldName))")
        try await requestConfirmation(
            dialog: "Delete field \"\(realFieldName)\" and its values from \(col.name)? This cannot be undone."
        )
        try core.shortcutsDeleteField(id: field.id, in: col.id)
        notifyHostStoreAfterExternalCoreMutation()
        return .result(dialog: "Deleted field \"\(realFieldName)\" from \(col.name).")
    }
}

public struct CurioDeleteCollectionIntent: AppIntent {
    public static let title: LocalizedStringResource = "Delete Collection"
    public static let description = IntentDescription(
        "Deletes a Curio collection and its documents after interactive confirmation.",
        categoryName: "Collections & Schema"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Collection",
        requestValueDialog: "Which collection should be deleted?",
        requestDisambiguationDialog: "Which collection?"
    )
    public var collection: CurioCollectionEntity

    public static var parameterSummary: some ParameterSummary {
        Summary("Delete collection \(\.$collection)")
    }

    public init() {}

    public init(collection: CurioCollectionEntity) {
        self.collection = collection
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: "Delete Collection")
        defer { lease.end() }
        guard let col = host.shortcutsCollection(id: collection.id) else {
            throw CurioSecurityError.vaultLocked
        }
        if col.id == WebClipCollectionSpec.collectionID || col.containerKind == .webClips {
            throw CurioShortcutsActionError.cannotDeleteSystemCollection
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: "Delete Collection")
        let count = core.totalDocumentCount(in: col.id)
        try await requestConfirmation(
            dialog: "Delete collection \"\(col.name)\" and all \(count) document\(count == 1 ? "" : "s")? This cannot be undone."
        )
        let colLabel = col.name
        let deletedID = col.id
        try core.shortcutsDeleteCollection(id: deletedID)
        notifyHostStoreAfterExternalCoreMutation(deletedCollectionID: deletedID)
        CurioShortcutsProvider.updateAppShortcutParameters()
        return .result(dialog: "Deleted collection \(colLabel).")
    }
}

// MARK: - 5. `Lists` Intents (`PicklistDefinition` & `PicklistOption`)

public struct CurioAddListIntent: AppIntent {
    public static let title: LocalizedStringResource = "Add List"
    public static let description = IntentDescription(
        "Creates a reusable Shared List in Curio (with optional starter items) that Single-Select and Multi-Select fields can share.",
        categoryName: "Lists"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "List Name")
    public var name: String

    @Parameter(
        title: "Starter Items (Optional)",
        description: "Comma-separated or newline-separated option names."
    )
    public var starterItems: String?

    public static var parameterSummary: some ParameterSummary {
        Summary("Add list \(\.$name)") {
            \.$starterItems
        }
    }

    public init() {}

    public init(name: String, starterItems: String? = nil) {
        self.name = name
        self.starterItems = starterItems
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<CurioListEntity> & ProvidesDialog {
        let (_, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: "Add List")
        defer { lease.end() }
        let items = starterItems.map(CurioVaultSessionStore.splitDelimitedTokens) ?? []
        let created = try core.shortcutsCreateList(name: name, initialItems: items)
        CurioPrivacyPolicy.shared.recordShortcutsActivity(
            actionName: "Add List",
            targetLabel: created.name,
            status: "Saved (\(created.options.count) items)"
        )
        return .result(
            value: CurioListEntity(picklist: created),
            dialog: "Saved list \"\(created.name)\"."
        )
    }
}

public struct CurioGetListItemsIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get List Items"
    public static let description = IntentDescription(
        "Returns all selectable items inside a Curio Shared List.",
        categoryName: "Lists"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "List",
        requestValueDialog: "Which list?",
        requestDisambiguationDialog: "Which list?"
    )
    public var list: CurioListEntity

    public static var parameterSummary: some ParameterSummary {
        Summary("Get items in \(\.$list)")
    }

    public init() {}

    public init(list: CurioListEntity) {
        self.list = list
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<[CurioListItemEntity]> {
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: "Get List Items")
        defer { lease.end() }
        var authorizedColIDs = Set<UUID>()
        if !core.isPicklistReadableInShortcuts(list.id) {
            let refColIDs = Set(
                core.fieldsByCollection.values
                    .joined()
                    .filter { $0.configuration.sharedPicklistID == list.id }
                    .map(\.collectionID)
            )
            for cid in refColIDs {
                if let col = core.collections.first(where: { $0.id == cid }),
                   col.effectiveShortcutsPolicy == .requireBiometrics,
                   (try? await authorizeShortcutsCollection(col, in: host, actionName: "Get List Items")) != nil {
                    authorizedColIDs.insert(cid)
                    break
                }
            }
        }
        guard core.isPicklistReadableInShortcuts(list.id, authorizedCollectionIDs: authorizedColIDs) else {
            CurioPrivacyPolicy.shared.recordShortcutsActivity(
                actionName: "Get List Items",
                targetLabel: "Restricted Shared List",
                status: "Blocked (Collection Policy)"
            )
            return .result(value: [])
        }
        guard let matched = core.picklists.first(where: { $0.id == list.id }) else {
            throw CurioShortcutsActionError.listNotFound
        }
        let items = matched.options
            .sorted(by: { $0.sortOrder < $1.sortOrder })
            .map { CurioListItemEntity(list: matched, option: $0) }
        CurioPrivacyPolicy.shared.recordShortcutsActivity(
            actionName: "Get List Items",
            targetLabel: matched.name,
            status: "Allowed (\(items.count))"
        )
        return .result(value: items)
    }
}

public struct CurioAddListItemIntent: AppIntent {
    public static let title: LocalizedStringResource = "Add List Item"
    public static let description = IntentDescription(
        "Adds a new option (with an optional hex color) to a Curio Shared List.",
        categoryName: "Lists"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "List",
        requestValueDialog: "Which list?",
        requestDisambiguationDialog: "Which list?"
    )
    public var list: CurioListEntity

    @Parameter(title: "Item Name")
    public var itemName: String

    @Parameter(title: "Color Hex (Optional, e.g. #007AFF)")
    public var colorHex: String?

    public static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$itemName) to \(\.$list)") {
            \.$colorHex
        }
    }

    public init() {}

    public init(list: CurioListEntity, itemName: String, colorHex: String? = nil) {
        self.list = list
        self.itemName = itemName
        self.colorHex = colorHex
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<CurioListItemEntity> & ProvidesDialog {
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: "Add List Item")
        defer { lease.end() }
        let refColIDs = Set(
            core.fieldsByCollection.values.joined()
                .filter { $0.configuration.sharedPicklistID == list.id }
                .map(\.collectionID)
        )
        for cid in refColIDs {
            if let col = core.collections.first(where: { $0.id == cid }) {
                try await authorizeShortcutsCollection(col, in: host, actionName: "Add List Item")
            }
        }
        let (updatedList, item, _) = try core.shortcutsAddOrFindListItem(
            in: list.id,
            itemName: itemName,
            colorHex: colorHex
        )
        notifyHostStoreAfterExternalCoreMutation()
        CurioPrivacyPolicy.shared.recordShortcutsActivity(
            actionName: "Add List Item",
            targetLabel: "\(updatedList.name) — \(item.name)",
            status: "Saved"
        )
        return .result(
            value: CurioListItemEntity(list: updatedList, option: item),
            dialog: "Added \"\(item.name)\" to \(updatedList.name)."
        )
    }
}

public struct CurioFindOrAddListItemIntent: AppIntent {
    public static let title: LocalizedStringResource = "Find or Add List Item"
    public static let description = IntentDescription(
        "Returns an existing item in a Shared List if present, or creates and returns it automatically.",
        categoryName: "Lists"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "List",
        requestValueDialog: "Which list?",
        requestDisambiguationDialog: "Which list?"
    )
    public var list: CurioListEntity

    @Parameter(title: "Item Name")
    public var itemName: String

    @Parameter(title: "Color Hex If Created (Optional)")
    public var colorHex: String?

    public static var parameterSummary: some ParameterSummary {
        Summary("Find or add \(\.$itemName) in \(\.$list)") {
            \.$colorHex
        }
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<CurioListItemEntity> {
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: "Find or Add List Item")
        defer { lease.end() }
        let refColIDs = Set(
            core.fieldsByCollection.values.joined()
                .filter { $0.configuration.sharedPicklistID == list.id }
                .map(\.collectionID)
        )
        for cid in refColIDs {
            if let col = core.collections.first(where: { $0.id == cid }) {
                try await authorizeShortcutsCollection(col, in: host, actionName: "Find or Add List Item")
            }
        }
        let (updatedList, item, wasCreated) = try core.shortcutsAddOrFindListItem(
            in: list.id,
            itemName: itemName,
            colorHex: colorHex
        )
        if wasCreated {
            notifyHostStoreAfterExternalCoreMutation()
        }
        CurioPrivacyPolicy.shared.recordShortcutsActivity(
            actionName: "Find or Add List Item",
            targetLabel: "\(updatedList.name) — \(item.name)",
            status: wasCreated ? "Created" : "Found Existing"
        )
        return .result(value: CurioListItemEntity(list: updatedList, option: item))
    }
}

public struct CurioDeleteListItemIntent: AppIntent {
    public static let title: LocalizedStringResource = "Delete List Item"
    public static let description = IntentDescription(
        "Removes an option from a Curio Shared List.",
        categoryName: "Lists"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "List Item",
        requestValueDialog: "Which list item should be deleted?",
        requestDisambiguationDialog: "Which list item?"
    )
    public var listItem: CurioListItemEntity

    public static var parameterSummary: some ParameterSummary {
        Summary("Delete list item \(\.$listItem)")
    }

    public init() {}

    public init(listItem: CurioListItemEntity) {
        self.listItem = listItem
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: "Delete List Item")
        defer { lease.end() }
        let refColIDs = Set(
            core.fieldsByCollection.values.joined()
                .filter { $0.configuration.sharedPicklistID == listItem.listID }
                .map(\.collectionID)
        )
        for cid in refColIDs {
            if let col = core.collections.first(where: { $0.id == cid }) {
                try await authorizeShortcutsCollection(col, in: host, actionName: "Delete List Item")
            }
        }
        let matchedList = core.picklists.first(where: { $0.id == listItem.listID })
        let realListName = matchedList?.name ?? listItem.listName
        let realItemName = matchedList?.options.first(where: { $0.id == listItem.optionID })?.name ?? listItem.name
        try await requestConfirmation(
            dialog: "Remove \"\(realItemName)\" from Shared List \"\(realListName)\"?"
        )
        let updated = try core.shortcutsDeleteListItem(
            in: listItem.listID,
            itemID: listItem.optionID,
            itemName: realItemName
        )
        notifyHostStoreAfterExternalCoreMutation()
        CurioPrivacyPolicy.shared.recordShortcutsActivity(
            actionName: "Delete List Item",
            targetLabel: "\(updated.name) — \(realItemName)",
            status: "Deleted"
        )
        return .result(dialog: "Removed \"\(realItemName)\" from \(updated.name).")
    }
}

public struct CurioDeleteListIntent: AppIntent {
    public static let title: LocalizedStringResource = "Delete List"
    public static let description = IntentDescription(
        "Deletes a Shared List from Curio after confirmation.",
        categoryName: "Lists"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "List",
        requestValueDialog: "Which list should be deleted?",
        requestDisambiguationDialog: "Which list?"
    )
    public var list: CurioListEntity

    public static var parameterSummary: some ParameterSummary {
        Summary("Delete list \(\.$list)")
    }

    public init() {}

    public init(list: CurioListEntity) {
        self.list = list
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: "Delete List")
        defer { lease.end() }
        let refColIDs = Set(
            core.fieldsByCollection.values
                .joined()
                .filter { $0.configuration.sharedPicklistID == list.id }
                .map(\.collectionID)
        )
        for cid in refColIDs {
            if let col = core.collections.first(where: { $0.id == cid }) {
                try await authorizeShortcutsCollection(col, in: host, actionName: "Delete List")
            }
        }
        let realListName = core.picklists.first(where: { $0.id == list.id })?.name ?? list.name
        try await requestConfirmation(
            dialog: "Delete Shared List \"\(realListName)\"? Fields using it will keep their existing text values."
        )
        try core.shortcutsDeleteList(id: list.id)
        notifyHostStoreAfterExternalCoreMutation()
        CurioPrivacyPolicy.shared.recordShortcutsActivity(
            actionName: "Delete List",
            targetLabel: realListName,
            status: "Deleted"
        )
        return .result(dialog: "Deleted list \"\(realListName)\".")
    }
}
