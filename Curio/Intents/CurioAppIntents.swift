import AppIntents
import CurioCore
import Foundation
import UniformTypeIdentifiers

// MARK: - Cross-Platform Host Store Resolution (macOS + iOS/iPadOS)

@MainActor
internal func resolveShortcutsHostStore() throws -> any CurioShortcutsHostStore {
    #if os(macOS)
    let env = CurioAppEnvironment.shared
    if env.activeStore !== env.store || CurioShortcutsRuntimeRegistry.shared.activeStore == nil {
        CurioShortcutsRuntimeRegistry.shared.activeStore = env.activeStore
    }
    #else
    if CurioShortcutsRuntimeRegistry.shared.activeStore == nil {
        CurioShortcutsRuntimeRegistry.shared.activeStore = MobileWorkspaceStore.shared
    }
    #endif
    return try CurioShortcutsRuntimeRegistry.shared.requireAuthorizedStore()
}

@MainActor
internal func resolveShortcutsCoreVaultStore() throws -> (host: any CurioShortcutsHostStore, core: CurioVaultSessionStore) {
    let host = try resolveShortcutsHostStore()
    guard let core = host.shortcutsCoreVaultStore else {
        throw CurioShortcutsActionError.coreStoreUnavailable
    }
    return (host, core)
}

/// Gates an `AppIntent.perform()` behind Full-App Biometric Lock (`shortcutsIsAppLocked`) when active,
/// holding a turn-scoped Shortcuts access lease across any internal `await` points (such as `requestConfirmation`)
/// and deterministically cleaning up ephemeral unlocks on exit.
@MainActor
internal struct ShortcutsScopedAccessLease {
    private let core: CurioVaultSessionStore?

    init(core: CurioVaultSessionStore?) {
        self.core = core
        core?.beginShortcutsScopedAccess()
    }

    func end() {
        core?.endShortcutsScopedAccess()
    }
}

@MainActor
internal func resolveAuthorizedShortcutsHostStore(
    actionName: String,
    persistForegroundUnlock: Bool = false
) async throws -> (any CurioShortcutsHostStore, ShortcutsScopedAccessLease) {
    let host = try resolveShortcutsHostStore()
    let lease = ShortcutsScopedAccessLease(core: host.shortcutsCoreVaultStore)
    do {
        if host.shortcutsIsAppLocked {
            try await host.shortcutsUnlockAppForAction(
                actionName: actionName,
                persistForegroundUnlock: persistForegroundUnlock
            )
        }
        return (host, lease)
    } catch {
        lease.end()
        throw error
    }
}

@MainActor
internal func resolveAuthorizedShortcutsCoreVaultStore(
    actionName: String,
    persistForegroundUnlock: Bool = false
) async throws -> (any CurioShortcutsHostStore, CurioVaultSessionStore, ShortcutsScopedAccessLease) {
    let (host, core) = try resolveShortcutsCoreVaultStore()
    let lease = ShortcutsScopedAccessLease(core: core)
    do {
        if host.shortcutsIsAppLocked {
            try await host.shortcutsUnlockAppForAction(
                actionName: actionName,
                persistForegroundUnlock: persistForegroundUnlock
            )
        }
        return (host, core, lease)
    } catch {
        lease.end()
        throw error
    }
}

@MainActor
internal func authorizeShortcutsCollection(
    _ col: CollectionSchema,
    in store: any CurioShortcutsHostStore,
    actionName: String
) async throws {
    if let core = store.shortcutsCoreVaultStore {
        try await core.authorizeShortcutsAccess(to: col, actionName: actionName)
    } else {
        try await store.authorizeShortcutsAccess(to: col, actionName: actionName)
    }
}

@MainActor
internal func shouldRedactCollectionPreAuth(
    _ col: CollectionSchema,
    in store: any CurioShortcutsHostStore
) -> Bool {
    CurioPrivacyPolicy.shared.useBlindShortcutAliases || !store.shortcutsIsCollectionUnlocked(col)
}

@MainActor
internal func notifyHostStoreAfterExternalCoreMutation(deletedCollectionID: UUID? = nil) {
    #if os(macOS)
    CurioAppEnvironment.shared.activeStore.reconcileAfterExternalCoreMutation(deletedCollectionID: deletedCollectionID)
    #else
    MobileWorkspaceStore.shared.reconcileAfterExternalCoreMutation(deletedCollectionID: deletedCollectionID)
    #endif
}

/// Strips any incoming `Key = Value` assignment targeting an encrypted `.secret` or secret-group field (by name or UUID).
@MainActor
internal func stripSecretFieldAssignments(
    _ rawAssignments: [String: String],
    fields: [FieldDefinition]
) -> [String: String] {
    guard !rawAssignments.isEmpty else { return [:] }
    var blockedKeys = Set<String>()
    for field in fields where field.kind == .secret || (field.kind == .group && field.configuration.groupItemKind == .secret) {
        blockedKeys.insert(field.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
        blockedKeys.insert(field.id.uuidString.lowercased())
    }
    guard !blockedKeys.isEmpty else { return rawAssignments }
    return rawAssignments.filter { key, _ in
        !blockedKeys.contains(key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }
}

// MARK: - 1. Privacy-Hardened AppEntities (Zero Spotlight/Biome Donation + Per-Collection Access Control)

public struct CurioCollectionEntity: AppEntity, Identifiable, Sendable {
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "Collection",
        numericFormat: "\(placeholder: .int) collections"
    )
    public static let defaultQuery = CurioCollectionEntityQuery()

    /// Never donate collection metadata to CoreSpotlight, Siri Biome, or system search indexes.
    public static var isEligibleForSearch: Bool { false }

    public let id: UUID

    @Property(title: "Name")
    public var name: String

    @Property(title: "Document Count")
    public var documentCount: Int

    @Property(title: "Icon Symbol")
    public var iconName: String

    @Property(title: "Deep Link URL")
    public var deepLinkURL: URL?

    private let requiresBiometricsPrompt: Bool

    public init(
        id: UUID,
        name: String,
        documentCount: Int,
        iconName: String,
        requiresBiometricsPrompt: Bool = false
    ) {
        self.id = id
        self.requiresBiometricsPrompt = requiresBiometricsPrompt
        self.name = name
        self.documentCount = documentCount
        self.iconName = iconName

        var comps = URLComponents()
        comps.scheme = "curio"
        comps.host = "collection"
        comps.queryItems = [URLQueryItem(name: "id", value: id.uuidString)]
        self.deepLinkURL = comps.url
    }

    @MainActor
    public static func from(
        collection col: CollectionSchema,
        in store: any CurioShortcutsHostStore
    ) -> CurioCollectionEntity {
        let unlocked = store.shortcutsIsCollectionUnlocked(col)
        let redact = shouldRedactCollectionPreAuth(col, in: store)
        let displayTitle = redact ? col.shortcutsAliasCode : col.name
        let count = (!redact && unlocked) ? store.shortcutsDocuments(in: col.id).count : 0
        let symbol = unlocked ? col.iconName : "lock.fill"
        return CurioCollectionEntity(
            id: col.id,
            name: displayTitle,
            documentCount: count,
            iconName: symbol,
            requiresBiometricsPrompt: col.effectiveShortcutsPolicy == .requireBiometrics || !unlocked
        )
    }

    fileprivate static func appLockedPlaceholder(id: UUID) -> CurioCollectionEntity {
        let placeholder = CurioCollectionEntity(
            id: id,
            name: "Locked Collection",
            documentCount: 0,
            iconName: "lock.fill",
            requiresBiometricsPrompt: true
        )
        placeholder.deepLinkURL = nil
        return placeholder
    }

    public var displayRepresentation: DisplayRepresentation {
        let countLabel = "\(documentCount) document\(documentCount == 1 ? "" : "s")"
        let subtitleText: String
        if requiresBiometricsPrompt {
            subtitleText = documentCount > 0
                ? "\(countLabel), Requires Biometrics"
                : "Requires Biometrics"
        } else {
            subtitleText = countLabel
        }

        return DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(subtitleText)",
            image: .init(systemName: iconName)
        )
    }
}

public struct CurioCollectionEntityQuery: EntityStringQuery {
    public init() {}

    @MainActor
    public func entities(for identifiers: [UUID]) async throws -> [CurioCollectionEntity] {
        let store = try resolveShortcutsHostStore()
        if store.shortcutsIsAppLocked {
            return identifiers.compactMap { id in
                guard let col = store.shortcutsCollection(id: id),
                      col.effectiveShortcutsPolicy != .disabled,
                      !(col.containerKind == .webClips && CurioPrivacyPolicy.shared.isOfflineModeEnabled) else {
                    return nil
                }
                return CurioCollectionEntity.appLockedPlaceholder(id: col.id)
            }
        }
        let eligibleByID = Dictionary(
            uniqueKeysWithValues: store.shortcutsEligibleCollections().map { ($0.id, $0) }
        )
        return identifiers.compactMap { id in
            guard let col = eligibleByID[id] else { return nil }
            return CurioCollectionEntity.from(collection: col, in: store)
        }
    }

    @MainActor
    public func entities(matching string: String) async throws -> [CurioCollectionEntity] {
        let store = try resolveShortcutsHostStore()
        guard !store.shortcutsIsAppLocked else { return [] }
        let eligible = store.shortcutsEligibleCollections()
        let rawQuery = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawQuery.isEmpty else {
            return eligible.map { CurioCollectionEntity.from(collection: $0, in: store) }
        }

        let strippedToken = rawQuery.replacingOccurrences(
            of: "^collection\\s+",
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )

        var orderedMatches: [CollectionSchema] = []
        var seenIDs = Set<UUID>()

        for candidateToken in [rawQuery, strippedToken] where !candidateToken.isEmpty {
            if let direct = store.shortcutsFindCollection(matching: candidateToken),
               seenIDs.insert(direct.id).inserted {
                orderedMatches.append(direct)
            }
        }

        for col in eligible where !seenIDs.contains(col.id) {
            let matchesUUID = col.id.uuidString.localizedCaseInsensitiveContains(strippedToken)
            let matchesAlias = col.shortcutsAliasCode.localizedCaseInsensitiveContains(strippedToken)
            let allowPlaintextMatch = !shouldRedactCollectionPreAuth(col, in: store)
            let matchesName = allowPlaintextMatch && col.name.localizedCaseInsensitiveContains(strippedToken)
            if matchesUUID || matchesAlias || matchesName {
                seenIDs.insert(col.id)
                orderedMatches.append(col)
            }
        }

        return orderedMatches.map { CurioCollectionEntity.from(collection: $0, in: store) }
    }

    @MainActor
    public func suggestedEntities() async throws -> [CurioCollectionEntity] {
        let store = try resolveShortcutsHostStore()
        guard !store.shortcutsIsAppLocked else { return [] }
        return store.shortcutsEligibleCollections().map {
            CurioCollectionEntity.from(collection: $0, in: store)
        }
    }
}

public struct CurioDocumentEntity: AppEntity, Identifiable, Sendable {
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "Document",
        numericFormat: "\(placeholder: .int) documents"
    )
    public static let defaultQuery = CurioDocumentEntityQuery()

    /// Never donate private document titles or field values to CoreSpotlight or Siri Biome.
    public static var isEligibleForSearch: Bool { false }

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
    public static func from(
        document: DocumentRecord,
        in store: any CurioShortcutsHostStore,
        precomputedContext: FormulaEvaluationContext? = nil
    ) -> CurioDocumentEntity {
        let col = store.shortcutsCollection(id: document.collectionID)
        let safeFields = store.shortcutsFields(for: document.collectionID).filter {
            $0.kind != .secret && !($0.kind == .group && $0.configuration.groupItemKind == .secret)
        }
        let useBlind = CurioPrivacyPolicy.shared.useBlindShortcutAliases
        let collectionLabel = col?.shortcutsDisplayTitle(useBlindAlias: useBlind) ?? "Curio"
        let resolvedSummary = store.shortcutsFormattedDocumentSummary(for: document)
        let scopedCtx = precomputedContext ?? store.shortcutsCoreVaultStore?.shortcutsScopedFormulaContext(
            authorizedCollectionIDs: [document.collectionID]
        ) ?? store.shortcutsFormulaContext()
        let jsonData = col.map {
            SpreadsheetBridgeCodec.encodeJSONRecordsData(
                collection: $0,
                fields: safeFields,
                documents: [document],
                context: scopedCtx
            )
        } ?? Data("[]".utf8)
        let resolvedJSON = String(data: jsonData, encoding: .utf8) ?? "[]"

        return CurioDocumentEntity(
            id: document.id,
            title: document.primaryTitle(fields: safeFields),
            shortID: document.shortID,
            collectionName: collectionLabel,
            isPinned: document.isFavorite,
            summaryText: resolvedSummary,
            fieldsJSON: resolvedJSON
        )
    }

    fileprivate static func lockedPlaceholder(
        for document: DocumentRecord,
        in collection: CollectionSchema
    ) -> CurioDocumentEntity {
        let entity = CurioDocumentEntity(
            id: document.id,
            title: "Locked Document",
            shortID: document.shortID,
            collectionName: collection.shortcutsAliasCode,
            isPinned: false,
            summaryText: "",
            fieldsJSON: "{}"
        )
        entity.deepLinkURL = nil
        return entity
    }

    fileprivate static func appLockedPlaceholder(id: UUID) -> CurioDocumentEntity {
        let entity = CurioDocumentEntity(
            id: id,
            title: "Locked Document",
            shortID: "",
            collectionName: "Locked Collection",
            isPinned: false,
            summaryText: "",
            fieldsJSON: "{}"
        )
        entity.deepLinkURL = nil
        return entity
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(title)",
            subtitle: "\(collectionName)",
            image: .init(systemName: isPinned ? "pin.fill" : "doc.text")
        )
    }
}

public struct CurioDocumentEntityQuery: EntityStringQuery {
    public init() {}

    @MainActor
    public func entities(for identifiers: [UUID]) async throws -> [CurioDocumentEntity] {
        let store = try resolveShortcutsHostStore()
        if store.shortcutsIsAppLocked {
            let core = store.shortcutsCoreVaultStore
            return identifiers.compactMap { id in
                guard let doc = core?.documentsByID[id],
                      let col = store.shortcutsCollection(id: doc.collectionID),
                      col.effectiveShortcutsPolicy != .disabled,
                      !(col.containerKind == .webClips && CurioPrivacyPolicy.shared.isOfflineModeEnabled) else {
                    return nil
                }
                return CurioDocumentEntity.appLockedPlaceholder(id: doc.id)
            }
        }
        let eligibleByID = Dictionary(
            uniqueKeysWithValues: store.shortcutsEligibleCollections().map { ($0.id, $0) }
        )
        var ctxCache: [UUID: FormulaEvaluationContext] = [:]
        return identifiers.compactMap { id -> CurioDocumentEntity? in
            guard let doc = store.shortcutsDocument(id: id),
                  let col = eligibleByID[doc.collectionID] else {
                return nil
            }
            if store.shortcutsIsCollectionUnlocked(col) && col.effectiveShortcutsPolicy == .allowed {
                let ctx = ctxCache[col.id] ?? {
                    let built = store.shortcutsCoreVaultStore?.shortcutsScopedFormulaContext(authorizedCollectionIDs: [col.id]) ?? store.shortcutsFormulaContext()
                    ctxCache[col.id] = built
                    return built
                }()
                return CurioDocumentEntity.from(document: doc, in: store, precomputedContext: ctx)
            }
            // Return zero-knowledge placeholder during parameter resolution so `perform()` can run
            // `authorizeShortcutsAccess(to:actionName:)` and prompt Touch ID / Face ID before reading fields.
            return CurioDocumentEntity.lockedPlaceholder(for: doc, in: col)
        }
    }

    @MainActor
    public func entities(matching string: String) async throws -> [CurioDocumentEntity] {
        let store = try resolveShortcutsHostStore()
        guard !store.shortcutsIsAppLocked else { return [] }
        let eligible = store.shortcutsEligibleCollections()
        let rawQuery = string.trimmingCharacters(in: .whitespacesAndNewlines)

        let strippedToken = rawQuery
            .replacingOccurrences(of: "^document\\s+", with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "^doc-", with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespacesAndNewlines)

        var matches: [CurioDocumentEntity] = []
        var seenIDs = Set<UUID>()

        if !strippedToken.isEmpty,
           let direct = store.shortcutsFindDocument(matching: strippedToken, in: nil),
           let col = eligible.first(where: { $0.id == direct.collectionID }),
           seenIDs.insert(direct.id).inserted {
            if store.shortcutsIsCollectionUnlocked(col) && col.effectiveShortcutsPolicy == .allowed {
                matches.append(CurioDocumentEntity.from(document: direct, in: store))
            } else {
                matches.append(CurioDocumentEntity.lockedPlaceholder(for: direct, in: col))
            }
        }

        for col in eligible {
            let isUnlockedAllowed = store.shortcutsIsCollectionUnlocked(col) && col.effectiveShortcutsPolicy == .allowed
            let colCtx: FormulaEvaluationContext? = isUnlockedAllowed
                ? (store.shortcutsCoreVaultStore?.shortcutsScopedFormulaContext(authorizedCollectionIDs: [col.id]) ?? store.shortcutsFormulaContext())
                : nil
            let safeFields = isUnlockedAllowed
                ? store.shortcutsFields(for: col.id).filter {
                    $0.kind != .secret && !($0.kind == .group && $0.configuration.groupItemKind == .secret)
                }
                : []

            for doc in store.shortcutsDocuments(in: col.id) where !seenIDs.contains(doc.id) {
                if rawQuery.isEmpty {
                    guard isUnlockedAllowed else { continue }
                    seenIDs.insert(doc.id)
                    matches.append(CurioDocumentEntity.from(document: doc, in: store, precomputedContext: colCtx))
                } else {
                    let matchesID = doc.id.uuidString.localizedCaseInsensitiveContains(strippedToken)
                        || doc.shortID.localizedCaseInsensitiveContains(strippedToken)
                    let matchesTitle = isUnlockedAllowed
                        && doc.primaryTitle(fields: safeFields).localizedCaseInsensitiveContains(rawQuery)
                    if matchesID || matchesTitle {
                        seenIDs.insert(doc.id)
                        if isUnlockedAllowed {
                            matches.append(CurioDocumentEntity.from(document: doc, in: store, precomputedContext: colCtx))
                        } else {
                            matches.append(CurioDocumentEntity.lockedPlaceholder(for: doc, in: col))
                        }
                    }
                }
                if matches.count >= 50 {
                    return matches
                }
            }
        }
        return matches
    }

    @MainActor
    public func suggestedEntities() async throws -> [CurioDocumentEntity] {
        let store = try resolveShortcutsHostStore()
        guard !store.shortcutsIsAppLocked else { return [] }
        var suggestions: [CurioDocumentEntity] = []
        for col in store.shortcutsEligibleCollections()
        where col.effectiveShortcutsPolicy == .allowed && store.shortcutsIsCollectionUnlocked(col) {
            let colCtx = store.shortcutsCoreVaultStore?.shortcutsScopedFormulaContext(authorizedCollectionIDs: [col.id]) ?? store.shortcutsFormulaContext()
            for doc in store.shortcutsDocuments(in: col.id) {
                suggestions.append(CurioDocumentEntity.from(document: doc, in: store, precomputedContext: colCtx))
                if suggestions.count >= 25 {
                    return suggestions
                }
            }
        }
        return suggestions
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
        .csvExcel: "CSV (UTF-8 Spreadsheet)",
        .tsv: "TSV (Tab-Separated & Clipboard)",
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
    case places
    case wishlist
    case recipes
    case subscriptions
    case tasting
    case collectibles
    case trips
    case movies
    case music
    case inventory
    case expenses
    case contacts
    case hydration
    case smartHome
    case books
    case notes

    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Collection Template")
    public static let caseDisplayRepresentations: [CurioShortcutTemplateChoice: DisplayRepresentation] = [
        .customBlank: "Blank Custom Collection",
        .places: "Places & Restaurants",
        .wishlist: "Wishlist & Gift Ideas",
        .recipes: "Recipes & Kitchen",
        .subscriptions: "Subscriptions Tracker",
        .tasting: "Coffee, Wine & Tasting",
        .collectibles: "Watches, Sneakers & Grails",
        .trips: "Trips & Bucket List",
        .movies: "Movies & Watchlist",
        .music: "Vinyl & Music Catalog",
        .inventory: "Home & Studio Inventory",
        .expenses: "Expenses & Receipts",
        .contacts: "Contacts & CRM",
        .hydration: "Water & Habit Log",
        .smartHome: "Smart Home & Matter",
        .books: "Books & Reading Library",
        .notes: "Notes & Journal"
    ]

    public var templateID: String? {
        switch self {
        case .customBlank: return nil
        case .places: return "places"
        case .wishlist: return "wishlist"
        case .recipes: return "recipes"
        case .subscriptions: return "subscriptions"
        case .tasting: return "tasting"
        case .collectibles: return "collectibles"
        case .trips: return "trips"
        case .movies: return "movies"
        case .music: return "vinyl"
        case .inventory: return "inventory"
        case .expenses: return "expenses"
        case .contacts: return "contacts"
        case .hydration: return "hydration"
        case .smartHome: return "smarthome"
        case .books: return "books"
        case .notes: return "notes"
        }
    }
}

// MARK: - 3. Cross-Platform, Privacy-Gated Curio Shortcuts Actions (All 12 Intents)

/// 1. Quick Add Document (replaces multi-step Create + Set Field chains with a single clean action).
public struct CurioAddDocumentIntent: AppIntent {
    public static let title: LocalizedStringResource = "Add Document"
    public static let description = IntentDescription(
        "Creates a new document in a Curio collection. Supports setting multiple typed fields at once via Key = Value lines or JSON.",
        categoryName: "Documents"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Collection",
        requestValueDialog: "Which collection?",
        requestDisambiguationDialog: "Which collection?"
    )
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
        let (store, lease) = try await resolveAuthorizedShortcutsHostStore(actionName: "Add Document")
        defer { lease.end() }
        guard let col = store.shortcutsCollection(id: collection.id) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: store, actionName: "Add Document")

        let fields = store.shortcutsFields(for: col.id)
        let rawAssignments = SpreadsheetBridgeCodec.parseKeyValueAssignments(fieldsInput ?? "")
        let safeAssignments = stripSecretFieldAssignments(rawAssignments, fields: fields)

        let doc = try store.shortcutsCreateDocument(
            in: col.id,
            primaryTitle: title,
            namedFields: safeAssignments,
            isPinned: isPinned
        )
        notifyHostStoreAfterExternalCoreMutation()
        let entity = CurioDocumentEntity.from(document: doc, in: store)
        return .result(
            value: entity,
            dialog: "Added \"\(entity.title)\" to \(col.name)."
        )
    }
}

/// 2. Auto-Fill Document from Online Catalog (ISBN / Book / Movie / Album / Topic -> Rich Document + Cover Art).
public struct CurioAutoFillCatalogIntent: AppIntent {
    public static let title: LocalizedStringResource = "Auto-Fill Document from Online Catalog"
    public static let description = IntentDescription(
        "Searches public book, music, film, and encyclopedia catalogs by title or ISBN/UPC and automatically creates a rich document with cover art.",
        categoryName: "Documents"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Collection",
        requestValueDialog: "Which collection?",
        requestDisambiguationDialog: "Which collection?"
    )
    public var collection: CurioCollectionEntity

    @Parameter(title: "Title, ISBN, or Search Query")
    public var searchQuery: String

    public static var parameterSummary: some ParameterSummary {
        Summary("Auto-fill \(\.$searchQuery) into \(\.$collection)")
    }

    public init() {}

    public init(collection: CurioCollectionEntity, searchQuery: String) {
        self.collection = collection
        self.searchQuery = searchQuery
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<CurioDocumentEntity> & ProvidesDialog {
        let (store, lease) = try await resolveAuthorizedShortcutsHostStore(actionName: "Auto-Fill from Catalog")
        defer { lease.end() }
        guard let col = store.shortcutsCollection(id: collection.id) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: store, actionName: "Auto-Fill from Catalog")

        let created = try await store.shortcutsAutoFillDocument(
            in: col.id,
            query: searchQuery
        )
        notifyHostStoreAfterExternalCoreMutation()
        let entity = CurioDocumentEntity.from(document: created, in: store)
        return .result(
            value: entity,
            dialog: "Auto-filled \"\(entity.title)\" into \(col.name)."
        )
    }
}

/// 3. Find & Filter Documents (one fast action replacing multi-step query chains).
public struct CurioFindDocumentsIntent: AppIntent {
    public static let title: LocalizedStringResource = "Find Documents"
    public static let description = IntentDescription(
        "Searches documents using Curio's instant index, optionally scoped to a collection or pinned status.",
        categoryName: "Find & Filter"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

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
        let (store, lease) = try await resolveAuthorizedShortcutsHostStore(actionName: "Find Documents")
        defer { lease.end() }
        let targetCollections: [CollectionSchema]

        if let targetColEntity = collection {
            guard let col = store.shortcutsCollection(id: targetColEntity.id) else {
                throw CurioSecurityError.vaultLocked
            }
            try await authorizeShortcutsCollection(col, in: store, actionName: "Find Documents")
            targetCollections = [col]
        } else {
            targetCollections = store.shortcutsEligibleCollections().filter {
                $0.effectiveShortcutsPolicy == .allowed && store.shortcutsIsCollectionUnlocked($0)
            }
            CurioPrivacyPolicy.shared.recordShortcutsActivity(
                actionName: "Find Documents",
                targetLabel: "Eligible Collections (\(targetCollections.count))",
                status: "Allowed"
            )
        }

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let strippedShortToken = trimmed
            .replacingOccurrences(of: "^document\\s+", with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "^doc-", with: "", options: [.regularExpression, .caseInsensitive])
            .lowercased()
        let lowerQuery = trimmed.lowercased()
        let clampedLimit = max(1, min(500, limit))
        let ftsCandidateIDs: Set<UUID> = {
            guard !trimmed.isEmpty, let core = store.shortcutsCoreVaultStore else { return [] }
            let hits = (try? core.database.searchDocumentIDsFTS(query: trimmed, collectionID: collection?.id)) ?? []
            return Set(hits)
        }()

        var results: [CurioDocumentEntity] = []
        for col in targetCollections {
            let colCtx = store.shortcutsCoreVaultStore?.shortcutsScopedFormulaContext(authorizedCollectionIDs: [col.id]) ?? store.shortcutsFormulaContext()
            let safeFields = store.shortcutsFields(for: col.id).filter {
                $0.kind != .secret && !($0.kind == .group && $0.configuration.groupItemKind == .secret)
            }
            for doc in store.shortcutsDocuments(in: col.id) {
                if pinnedOnly && !doc.isFavorite { continue }

                if !lowerQuery.isEmpty {
                    let matchesFTS = ftsCandidateIDs.contains(doc.id)
                    if !matchesFTS {
                        let matchesID = doc.shortID.lowercased() == strippedShortToken
                            || doc.id.uuidString.lowercased() == strippedShortToken
                        let matchesTitle = doc.primaryTitle(fields: safeFields).lowercased().contains(lowerQuery)
                        let matchesBody = doc.normalizedPageBodyMarkdown?.lowercased().contains(lowerQuery) == true
                        let matchesField = safeFields.contains { field in
                            store.shortcutsDisplayString(for: field, on: doc).lowercased().contains(lowerQuery)
                        }
                        guard matchesID || matchesTitle || matchesBody || matchesField else { continue }
                    }
                }

                results.append(CurioDocumentEntity.from(document: doc, in: store, precomputedContext: colCtx))
                if results.count >= clampedLimit {
                    return .result(value: results)
                }
            }
        }

        return .result(value: results)
    }
}

/// 4. Unified Least-Privilege Get Document Field or JSON (logs exact accessed field in Shortcuts Activity Audit Log).
public struct CurioGetDocumentValueIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Field Text or Document JSON"
    public static let description = IntentDescription(
        "Reads any non-secret field value (including live Formulas and Rollups) as formatted text, or returns all non-secret fields as JSON when Field Name is blank.",
        categoryName: "Get Values"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Document",
        requestValueDialog: "Which document?",
        requestDisambiguationDialog: "Which document?"
    )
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
        let trimmedField = fieldName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let actionLabel = trimmedField.isEmpty ? "Get Document JSON" : "Get Document Field (\(trimmedField))"
        let (store, lease) = try await resolveAuthorizedShortcutsHostStore(actionName: actionLabel)
        defer { lease.end() }
        guard let doc = store.shortcutsDocument(id: document.id),
              let col = store.shortcutsCollection(id: doc.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }

        try await authorizeShortcutsCollection(col, in: store, actionName: actionLabel)
        let hydratedDoc = store.shortcutsCoreVaultStore?.documentsByID[doc.id] ?? store.shortcutsDocument(id: doc.id) ?? doc

        let allFields = store.shortcutsFields(for: col.id)
        let safeFields = allFields.filter {
            $0.kind != .secret && !($0.kind == .group && $0.configuration.groupItemKind == .secret)
        }
        let useBlind = CurioPrivacyPolicy.shared.useBlindShortcutAliases
        let colLabel = col.shortcutsDisplayTitle(useBlindAlias: useBlind)
        let targetAuditPrefix = useBlind
            ? "\(colLabel) — DOC-\(hydratedDoc.shortID)"
            : "\(colLabel) — \(hydratedDoc.primaryTitle(fields: safeFields))"
        let scopedCtx = store.shortcutsCoreVaultStore?.shortcutsScopedFormulaContext(
            authorizedCollectionIDs: [col.id]
        ) ?? store.shortcutsFormulaContext()

        if trimmedField.isEmpty {
            CurioPrivacyPolicy.shared.recordShortcutsActivity(
                actionName: "Get Document JSON",
                targetLabel: "\(targetAuditPrefix) [All Non-Secret Fields]",
                status: "Read JSON"
            )
            let jsonData = SpreadsheetBridgeCodec.encodeJSONRecordsData(
                collection: col,
                fields: safeFields,
                documents: [hydratedDoc],
                context: scopedCtx
            )
            return .result(value: String(data: jsonData, encoding: .utf8) ?? "{}")
        }

        if let rawMatch = allFields.first(where: { $0.name.caseInsensitiveCompare(trimmedField) == .orderedSame }) {
            let isSecret = rawMatch.kind == .secret || (rawMatch.kind == .group && rawMatch.configuration.groupItemKind == .secret)
            guard !isSecret else {
                CurioPrivacyPolicy.shared.recordShortcutsActivity(
                    actionName: "Get Document Field",
                    targetLabel: "\(targetAuditPrefix) [\(rawMatch.name)]",
                    status: "Blocked (Secret Field Redacted)"
                )
                return .result(value: "")
            }
            CurioPrivacyPolicy.shared.recordShortcutsActivity(
                actionName: "Get Document Field",
                targetLabel: "\(targetAuditPrefix) [\(rawMatch.name)]",
                status: "Read Field"
            )
            if let core = store.shortcutsCoreVaultStore {
                return .result(value: core.displayString(for: rawMatch, on: hydratedDoc, context: scopedCtx))
            }
            return .result(value: store.shortcutsDisplayString(for: rawMatch, on: hydratedDoc))
        }

        switch trimmedField.lowercased() {
        case "short id", "shortid":
            return .result(value: hydratedDoc.shortID)
        case "uuid", "id":
            return .result(value: hydratedDoc.id.uuidString)
        case "title":
            return .result(value: hydratedDoc.primaryTitle(fields: safeFields))
        default:
            return .result(value: "")
        }
    }
}

/// 5. Update Document Fields (single field or batch JSON / Key=Value lines + Pin toggle).
public struct CurioUpdateDocumentIntent: AppIntent {
    public static let title: LocalizedStringResource = "Update Document Fields"
    public static let description = IntentDescription(
        "Updates one or multiple non-secret fields on an existing Curio document using 'Field = Value' lines or a JSON object.",
        categoryName: "Update Values"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Document",
        requestValueDialog: "Which document?",
        requestDisambiguationDialog: "Which document?"
    )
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
        let (store, lease) = try await resolveAuthorizedShortcutsHostStore(actionName: "Update Document")
        defer { lease.end() }
        guard let existing = store.shortcutsDocument(id: document.id),
              let col = store.shortcutsCollection(id: existing.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: store, actionName: "Update Document")

        let fields = store.shortcutsFields(for: col.id)
        let rawAssignments = SpreadsheetBridgeCodec.parseKeyValueAssignments(fieldsInput)
        let safeAssignments = stripSecretFieldAssignments(rawAssignments, fields: fields)

        let updated = try store.shortcutsUpdateDocument(
            id: existing.id,
            namedFields: safeAssignments,
            isPinned: isPinned
        )
        notifyHostStoreAfterExternalCoreMutation()
        let entity = CurioDocumentEntity.from(document: updated, in: store)
        return .result(value: entity, dialog: "Updated \"\(entity.title)\".")
    }
}

/// 6. Calculate Collection Summary / Metric (Siri-ready live formula & aggregate calculator).
public struct CurioCalculateSummaryIntent: AppIntent {
    public static let title: LocalizedStringResource = "Calculate Collection Summary"
    public static let description = IntentDescription(
        "Computes live totals, averages, counts, or summary metrics across any Curio collection — including Formula fields.",
        categoryName: "Analytics"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Collection",
        requestValueDialog: "Which collection should Curio summarize?",
        requestDisambiguationDialog: "Which collection?"
    )
    public var collection: CurioCollectionEntity

    @Parameter(
        title: "Metric",
        default: .overview,
        requestDisambiguationDialog: "Which summary metric?"
    )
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
        let actionLabel = "Calculate Summary (\(metric.rawValue))"
        let (store, lease) = try await resolveAuthorizedShortcutsHostStore(actionName: actionLabel)
        defer { lease.end() }
        guard let col = store.shortcutsCollection(id: collection.id) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: store, actionName: actionLabel)

        let docs = store.shortcutsDocuments(in: col.id)
        let allFields = store.shortcutsFields(for: col.id)
        let safeFields = allFields.filter {
            $0.kind != .secret && !($0.kind == .group && $0.configuration.groupItemKind == .secret)
        }
        let context = store.shortcutsCoreVaultStore?.shortcutsScopedFormulaContext(
            authorizedCollectionIDs: [col.id]
        ) ?? store.shortcutsFormulaContext()
        let colLabel = col.shortcutsDisplayTitle(useBlindAlias: CurioPrivacyPolicy.shared.useBlindShortcutAliases)

        if metric == .count {
            let text = "\(docs.count)"
            return .result(
                value: text,
                dialog: "\(colLabel) has \(docs.count) document\(docs.count == 1 ? "" : "s")."
            )
        }

        if metric == .overview {
            var parts: [String] = ["\(docs.count) document\(docs.count == 1 ? "" : "s")"]
            for entry in col.summaryEntries {
                if entry.function == .count && entry.fieldID == nil {
                    parts.append("\(entry.title): \(docs.count)")
                } else if let fid = entry.fieldID, let f = safeFields.first(where: { $0.id == fid }) {
                    let agg = FormulaAndSummaryEngine.computeAggregate(
                        function: entry.function,
                        field: f,
                        documents: docs,
                        context: context
                    )
                    if entry.function == .percentTrue, let pct = agg.numericValue {
                        parts.append("\(entry.title): \(String(format: "%.0f%%", pct))")
                    } else {
                        parts.append("\(entry.title): \(agg.formatted(for: f))")
                    }
                }
            }
            let summaryLine = "\(colLabel) — " + parts.joined(separator: ", ")
            return .result(value: summaryLine, dialog: "\(summaryLine)")
        }

        let trimmedRequestedField = fieldName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let targetField: FieldDefinition?
        if !trimmedRequestedField.isEmpty {
            if let rawMatch = allFields.first(where: {
                $0.name.caseInsensitiveCompare(trimmedRequestedField) == .orderedSame
                    || $0.id.uuidString.caseInsensitiveCompare(trimmedRequestedField) == .orderedSame
            }) {
                if rawMatch.kind == .secret || (rawMatch.kind == .group && rawMatch.configuration.groupItemKind == .secret) {
                    throw CurioShortcutsActionError.fieldIsEncryptedSecret(rawMatch.name)
                }
                targetField = rawMatch
            } else {
                throw CurioShortcutsActionError.fieldNotFound(trimmedRequestedField)
            }
        } else if metric == .percentTrue {
            targetField = safeFields.first(where: { $0.kind == .checkbox })
                ?? safeFields.first(where: { $0.kind == .formula })
        } else {
            targetField = safeFields.first {
                $0.kind == .currency || $0.kind == .decimal || $0.kind == .integer || $0.kind == .rating || $0.kind == .formula
            }
        }

        guard let field = targetField else {
            let msg = "\(docs.count)"
            return .result(
                value: msg,
                dialog: "\(colLabel) has \(docs.count) document\(docs.count == 1 ? "" : "s")."
            )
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
            context: context
        )
        let formatted: String
        if fn == .percentTrue, let pct = agg.numericValue {
            formatted = String(format: "%.0f%%", pct)
        } else {
            formatted = agg.formatted(for: field)
        }
        let fieldLabel = "\(field.name) (\(fn.displayName))"
        return .result(
            value: formatted,
            dialog: "\(fieldLabel) in \(colLabel) is \(formatted)."
        )
    }
}

/// 7. Sync Spreadsheet into Collection (idempotent CSV/TSV upsert for Apple Numbers, Excel & Google Sheets).
public struct CurioSyncSpreadsheetIntent: AppIntent {
    public static let title: LocalizedStringResource = "Sync Spreadsheet into Collection"
    public static let description = IntentDescription(
        "Upserts CSV or TSV spreadsheet rows into a Curio collection — updating matching Short IDs or titles in place and adding new rows.",
        categoryName: "Spreadsheets & Export"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Collection",
        requestValueDialog: "Which collection?",
        requestDisambiguationDialog: "Which collection?"
    )
    public var collection: CurioCollectionEntity

    @Parameter(title: "Spreadsheet File (.csv / .tsv)")
    public var spreadsheetFile: IntentFile?

    @Parameter(
        title: "Or Paste CSV / TSV Text",
        description: "Direct CSV or tab-separated text from a spreadsheet or the clipboard."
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
        let (store, lease) = try await resolveAuthorizedShortcutsHostStore(actionName: "Sync Spreadsheet")
        defer { lease.end() }
        guard let col = store.shortcutsCollection(id: collection.id) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: store, actionName: "Sync Spreadsheet")

        let payload: Data
        if let file = spreadsheetFile {
            payload = file.data
        } else if let text = spreadsheetText, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload = Data(text.utf8)
        } else {
            throw CurioCodecError.emptyTable
        }

        let plan = try store.shortcutsUpsertSpreadsheet(
            data: payload,
            into: col.id,
            addNewColumns: addNewColumns
        )
        notifyHostStoreAfterExternalCoreMutation()
        let colLabel = col.name
        let msg = "Synced \(colLabel): \(plan.insertedDocuments.count) added, \(plan.updatedDocuments.count) updated."
        return .result(value: msg, dialog: "\(msg)")
    }
}

/// 8. Export Collection to Spreadsheet (`IntentFile` ready to open in Numbers, Excel, Sheets, or Obsidian).
public struct CurioExportSpreadsheetIntent: AppIntent {
    public static let title: LocalizedStringResource = "Export Collection to Spreadsheet"
    public static let description = IntentDescription(
        "Exports any Curio collection (including live Formula and Rollup results, excluding secret fields) as CSV, TSV, Markdown Table, or JSON.",
        categoryName: "Spreadsheets & Export"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Collection",
        requestValueDialog: "Which collection?",
        requestDisambiguationDialog: "Which collection?"
    )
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
        let actionLabel = "Export Spreadsheet (\(format.coreFormat.displayName))"
        let (store, lease) = try await resolveAuthorizedShortcutsHostStore(actionName: actionLabel)
        defer { lease.end() }
        guard let col = store.shortcutsCollection(id: collection.id) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(
            col,
            in: store,
            actionName: actionLabel
        )

        let exported = try store.shortcutsExportSpreadsheet(
            collectionID: col.id,
            format: format.coreFormat
        )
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
        categoryName: "Collections & Schema"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "Collection Name")
    public var name: String

    @Parameter(title: "Template", default: .customBlank)
    public var template: CurioShortcutTemplateChoice

    public static var parameterSummary: some ParameterSummary {
        Summary("Create \(\.$name) using \(\.$template)")
    }

    public init() {}

    public init(name: String, template: CurioShortcutTemplateChoice = .customBlank) {
        self.name = name
        self.template = template
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<CurioCollectionEntity> & ProvidesDialog {
        let (store, lease) = try await resolveAuthorizedShortcutsHostStore(actionName: "Create Collection")
        defer { lease.end() }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = trimmed.isEmpty ? "New Collection" : trimmed

        let created = try store.shortcutsCreateCollection(
            name: resolvedName,
            templateID: template.templateID
        )
        notifyHostStoreAfterExternalCoreMutation()
        let colLabel = created.name
        CurioPrivacyPolicy.shared.recordShortcutsActivity(
            actionName: "Create Collection",
            targetLabel: colLabel,
            status: "Created"
        )
        CurioShortcutsProvider.updateAppShortcutParameters()
        let entity = CurioCollectionEntity.from(collection: created, in: store)
        return .result(value: entity, dialog: "Created collection \(colLabel).")
    }
}

/// 10. Open Collection (or Charts Explorer) in Curio on Mac, iPhone, or iPad.
public struct CurioOpenCollectionIntent: AppIntent {
    public static let title: LocalizedStringResource = "Open Collection"
    public static let description = IntentDescription(
        "Opens Curio and navigates directly to the chosen collection (optionally opening its Charts Explorer).",
        categoryName: "Open & Navigate"
    )
    public static let openAppWhenRun: Bool = true
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Collection",
        requestValueDialog: "Which collection?",
        requestDisambiguationDialog: "Which collection?"
    )
    public var collection: CurioCollectionEntity

    @Parameter(title: "Open Charts Explorer", default: false)
    public var openCharts: Bool

    public static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$collection)") {
            \.$openCharts
        }
    }

    public init() {}

    public init(collection: CurioCollectionEntity, openCharts: Bool = false) {
        self.collection = collection
        self.openCharts = openCharts
    }

    @MainActor
    public func perform() async throws -> some IntentResult {
        let actionLabel = openCharts ? "Open Collection Charts" : "Open Collection"
        let (store, lease) = try await resolveAuthorizedShortcutsHostStore(
            actionName: actionLabel,
            persistForegroundUnlock: true
        )
        defer { lease.end() }
        guard let col = store.shortcutsCollection(id: collection.id) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(
            col,
            in: store,
            actionName: actionLabel
        )
        if openCharts {
            store.shortcutsOpenCollection(id: col.id, openCharts: true)
        } else {
            store.shortcutsOpenCollection(id: col.id)
        }
        return .result()
    }
}

/// 11. Open Document in Curio on Mac, iPhone, or iPad.
public struct CurioOpenDocumentIntent: AppIntent {
    public static let title: LocalizedStringResource = "Open Document"
    public static let description = IntentDescription(
        "Opens Curio and navigates directly to a specific document.",
        categoryName: "Open & Navigate"
    )
    public static let openAppWhenRun: Bool = true
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Document",
        requestValueDialog: "Which document?",
        requestDisambiguationDialog: "Which document?"
    )
    public var document: CurioDocumentEntity

    public static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$document)")
    }

    public init() {}

    public init(document: CurioDocumentEntity) {
        self.document = document
    }

    @MainActor
    public func perform() async throws -> some IntentResult {
        let (store, lease) = try await resolveAuthorizedShortcutsHostStore(
            actionName: "Open Document",
            persistForegroundUnlock: true
        )
        defer { lease.end() }
        guard let doc = store.shortcutsDocument(id: document.id),
              let col = store.shortcutsCollection(id: doc.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: store, actionName: "Open Document")
        store.shortcutsOpenDocument(id: doc.id)
        return .result()
    }
}

/// 12. Delete Document (Undo-safe on Mac; instant SQLite delete on iOS/iPadOS).
public struct CurioDeleteDocumentIntent: AppIntent {
    public static let title: LocalizedStringResource = "Delete Document"
    public static let description = IntentDescription(
        "Deletes a document from Curio after verifying collection Shortcuts permissions.",
        categoryName: "Documents"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Document",
        requestValueDialog: "Which document?",
        requestDisambiguationDialog: "Which document?"
    )
    public var document: CurioDocumentEntity

    @Parameter(title: "Confirm Before Deleting", default: true)
    public var confirmBeforeDeleting: Bool

    public static var parameterSummary: some ParameterSummary {
        Summary("Delete \(\.$document)") {
            \.$confirmBeforeDeleting
        }
    }

    public init() {}

    public init(document: CurioDocumentEntity, confirmBeforeDeleting: Bool = true) {
        self.document = document
        self.confirmBeforeDeleting = confirmBeforeDeleting
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let (store, lease) = try await resolveAuthorizedShortcutsHostStore(actionName: "Delete Document")
        defer { lease.end() }
        guard let doc = store.shortcutsDocument(id: document.id),
              let col = store.shortcutsCollection(id: doc.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: store, actionName: "Delete Document")

        let hydratedDoc = store.shortcutsCoreVaultStore?.documentsByID[doc.id] ?? store.shortcutsDocument(id: doc.id) ?? doc
        let safeFields = store.shortcutsFields(for: col.id).filter {
            $0.kind != .secret && !($0.kind == .group && $0.configuration.groupItemKind == .secret)
        }
        let docLabel = "\"\(hydratedDoc.primaryTitle(fields: safeFields))\""
        let colLabel = col.name

        if confirmBeforeDeleting {
            try await requestConfirmation(dialog: "Delete \(docLabel) from \(colLabel)?")
        }

        try store.shortcutsDeleteDocument(id: doc.id)
        notifyHostStoreAfterExternalCoreMutation()
        return .result(dialog: "Deleted \(docLabel) from \(colLabel).")
    }
}

// MARK: - 4. Zero-Setup Siri & Spotlight App Shortcuts (`AppShortcutsProvider`)

public struct CurioShortcutsProvider: AppShortcutsProvider {
    public static var shortcutTileColor: ShortcutTileColor { .blue }

    /// Parameterless `AppShortcut` phrases keep every category in the Shortcuts Action Picker crisp and single-line
    /// (preventing per-collection/per-document circle carousels and preventing private titles from indexing into Siri vocabulary),
    /// while `CurioCollectionEntityQuery` and `CurioDocumentEntityQuery` still populate the interactive parameter picker & Magic Variables.
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CurioAddDocumentIntent(),
            phrases: [
                "Add a document in \(.applicationName)",
                "Quick capture in \(.applicationName)"
            ],
            shortTitle: "Add Document",
            systemImageName: "plus.circle.fill"
        )

        AppShortcut(
            intent: CurioOpenCollectionIntent(),
            phrases: [
                "Open collection in \(.applicationName)",
                "Browse collection in \(.applicationName)"
            ],
            shortTitle: "Open Collection",
            systemImageName: "folder.fill"
        )

        AppShortcut(
            intent: CurioOpenDocumentIntent(),
            phrases: [
                "Open document in \(.applicationName)",
                "View document in \(.applicationName)"
            ],
            shortTitle: "Open Document",
            systemImageName: "doc.text.fill"
        )

        AppShortcut(
            intent: CurioFindDocumentsIntent(),
            phrases: [
                "Find documents in \(.applicationName)",
                "Search documents in \(.applicationName)"
            ],
            shortTitle: "Find Documents",
            systemImageName: "magnifyingglass"
        )

        AppShortcut(
            intent: CurioAutoFillCatalogIntent(),
            phrases: [
                "Auto-fill a document in \(.applicationName)",
                "Catalog lookup in \(.applicationName)"
            ],
            shortTitle: "Catalog Auto-Fill",
            systemImageName: "sparkles"
        )

        AppShortcut(
            intent: CurioCalculateSummaryIntent(),
            phrases: [
                "Calculate collection summary in \(.applicationName)",
                "Summarize collection in \(.applicationName)",
                "Calculate totals in \(.applicationName)"
            ],
            shortTitle: "Calculate Summary",
            systemImageName: "chart.bar.xaxis"
        )

        AppShortcut(
            intent: CurioExportSpreadsheetIntent(),
            phrases: [
                "Export spreadsheet from \(.applicationName)",
                "Export collection from \(.applicationName)"
            ],
            shortTitle: "Export Spreadsheet",
            systemImageName: "tablecells.fill"
        )

        AppShortcut(
            intent: CurioOpenDocumentFormIntent(),
            phrases: [
                "Open new document form in \(.applicationName)",
                "New document form in \(.applicationName)"
            ],
            shortTitle: "New Document Form",
            systemImageName: "square.and.pencil"
        )

        AppShortcut(
            intent: CurioControlOpenPinnedIntent(),
            phrases: [
                "Open pinned items in \(.applicationName)",
                "Show pinned items in \(.applicationName)"
            ],
            shortTitle: "Open Pinned",
            systemImageName: "pin.fill"
        )

        AppShortcut(
            intent: CurioLockVaultsIntent(),
            phrases: [
                "Lock collections in \(.applicationName)",
                "Lock protected collections in \(.applicationName)"
            ],
            shortTitle: "Lock Collections",
            systemImageName: "lock.shield.fill"
        )
    }
}
