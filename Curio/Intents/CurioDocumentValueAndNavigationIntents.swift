import AppIntents
import CurioCore
import Foundation
import UniformTypeIdentifiers

// MARK: - 1. Extended `Documents` Intents (`Clone`, `Get by ID / IDs / Collection / View`, `Pin`, `Unpin`)

public struct CurioCloneDocumentIntent: AppIntent {
    public static let title: LocalizedStringResource = "Clone Document as Clean Template"
    public static let description = IntentDescription(
        "Duplicates an existing document's structure and category while scrubbing encrypted passwords, unique serials/ISBNs, and resetting dates to today.",
        categoryName: "Documents"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Document",
        requestValueDialog: "Which document should Curio clone?",
        requestDisambiguationDialog: "Which document?"
    )
    public var document: CurioDocumentEntity

    @Parameter(title: "Clear Title", default: false)
    public var clearPrimaryTitle: Bool

    @Parameter(title: "Reset Dates to Today", default: true)
    public var resetDatesToToday: Bool

    public static var parameterSummary: some ParameterSummary {
        Summary("Clone \(\.$document) as clean template") {
            \.$clearPrimaryTitle
            \.$resetDatesToToday
        }
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<CurioDocumentEntity> & ProvidesDialog {
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: "Clone Document")
        defer { lease.end() }
        guard let existing = host.shortcutsDocument(id: document.id),
              let col = host.shortcutsCollection(id: existing.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: "Clone Document")
        let cloned = try core.shortcutsCloneDocumentAsCleanTemplate(
            id: existing.id,
            clearPrimaryTitle: clearPrimaryTitle,
            resetDatesToToday: resetDatesToToday
        )
        notifyHostStoreAfterExternalCoreMutation()
        let entity = CurioDocumentEntity.from(document: cloned, in: host)
        return .result(value: entity, dialog: "Created template copy \"\(entity.title)\".")
    }
}

public struct CurioGetDocumentByIDIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Document by ID"
    public static let description = IntentDescription(
        "Fetches a single Curio document by its 6-character Short ID (e.g. UQO6FR), DOC-XXXXXX alias, UUID, or exact title.",
        categoryName: "Documents"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "Short ID or UUID")
    public var documentID: String

    @Parameter(title: "Collection (Optional)")
    public var collection: CurioCollectionEntity?

    public static var parameterSummary: some ParameterSummary {
        Summary("Get document with ID \(\.$documentID)") {
            \.$collection
        }
    }

    public init() {}

    public init(documentID: String, collection: CurioCollectionEntity? = nil) {
        self.documentID = documentID
        self.collection = collection
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<CurioDocumentEntity?> {
        let (host, lease) = try await resolveAuthorizedShortcutsHostStore(actionName: "Get Document by ID")
        defer { lease.end() }
        guard let doc = host.shortcutsFindDocument(matching: documentID, in: collection?.id),
              let col = host.shortcutsCollection(id: doc.collectionID) else {
            return .result(value: nil)
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: "Get Document by ID")
        let hydratedDoc = host.shortcutsCoreVaultStore?.documentsByID[doc.id] ?? host.shortcutsDocument(id: doc.id) ?? doc
        return .result(value: CurioDocumentEntity.from(document: hydratedDoc, in: host))
    }
}

public struct CurioGetDocumentsByIDsIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Documents by IDs"
    public static let description = IntentDescription(
        "Resolves multiple Curio documents in one batch from a list of Short IDs or UUIDs.",
        categoryName: "Documents"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "Short IDs or UUIDs")
    public var documentIDs: [String]

    @Parameter(title: "Collection (Optional)")
    public var collection: CurioCollectionEntity?

    public static var parameterSummary: some ParameterSummary {
        Summary("Get documents with IDs \(\.$documentIDs)") {
            \.$collection
        }
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<[CurioDocumentEntity]> {
        let (host, lease) = try await resolveAuthorizedShortcutsHostStore(actionName: "Get Documents by IDs")
        defer { lease.end() }
        var authorizedColIDs = Set<UUID>()
        var seenDocIDs = Set<UUID>()
        var results: [CurioDocumentEntity] = []

        let expandedTokens = documentIDs.flatMap(CurioVaultSessionStore.splitDelimitedTokens)
        for token in expandedTokens {
            guard let doc = host.shortcutsFindDocument(matching: token, in: collection?.id),
                  seenDocIDs.insert(doc.id).inserted,
                  let col = host.shortcutsCollection(id: doc.collectionID) else {
                continue
            }
            if !authorizedColIDs.contains(col.id) {
                try await authorizeShortcutsCollection(col, in: host, actionName: "Get Documents by IDs")
                authorizedColIDs.insert(col.id)
            }
            let hydratedDoc = host.shortcutsCoreVaultStore?.documentsByID[doc.id] ?? host.shortcutsDocument(id: doc.id) ?? doc
            results.append(CurioDocumentEntity.from(document: hydratedDoc, in: host))
        }
        return .result(value: results)
    }
}

public struct CurioGetDocumentsInCollectionIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Documents in Collection"
    public static let description = IntentDescription(
        "Returns all documents in a chosen Curio collection (with optional Pinned filter and result cap).",
        categoryName: "Documents"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Collection",
        requestValueDialog: "Which collection?",
        requestDisambiguationDialog: "Which collection?"
    )
    public var collection: CurioCollectionEntity

    @Parameter(title: "Pinned Only", default: false)
    public var pinnedOnly: Bool

    @Parameter(title: "Maximum Results", default: 100)
    public var limit: Int

    public static var parameterSummary: some ParameterSummary {
        Summary("Get documents in \(\.$collection)") {
            \.$pinnedOnly
            \.$limit
        }
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<[CurioDocumentEntity]> {
        let (host, lease) = try await resolveAuthorizedShortcutsHostStore(actionName: "Get Documents in Collection")
        defer { lease.end() }
        guard let col = host.shortcutsCollection(id: collection.id) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: "Get Documents in Collection")

        let clamped = max(1, min(1_000, limit))
        let colCtx = host.shortcutsCoreVaultStore?.shortcutsScopedFormulaContext(authorizedCollectionIDs: [col.id]) ?? host.shortcutsFormulaContext()
        var out: [CurioDocumentEntity] = []
        for doc in host.shortcutsDocuments(in: col.id) {
            if pinnedOnly && !doc.isFavorite { continue }
            out.append(CurioDocumentEntity.from(document: doc, in: host, precomputedContext: colCtx))
            if out.count >= clamped { break }
        }
        return .result(value: out)
    }
}

public struct CurioGetDocumentsByViewIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Documents by View"
    public static let description = IntentDescription(
        "Evaluates a Saved Smart View's live filter rules and sort order and returns the matching documents.",
        categoryName: "Documents"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Saved View",
        requestValueDialog: "Which Saved View?",
        requestDisambiguationDialog: "Which Saved View?"
    )
    public var savedView: CurioSavedViewEntity

    @Parameter(title: "Maximum Results", default: 100)
    public var limit: Int

    public static var parameterSummary: some ParameterSummary {
        Summary("Get documents in view \(\.$savedView)") {
            \.$limit
        }
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<[CurioDocumentEntity]> {
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: "Get Documents by View")
        defer { lease.end() }
        guard let col = host.shortcutsCollection(id: savedView.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        let realViewName = core.savedViews.first(where: { $0.id == savedView.id })?.name ?? savedView.name
        try await authorizeShortcutsCollection(col, in: host, actionName: "Get Documents by View (\(realViewName))")

        let docs = try core.shortcutsDocumentsInSavedView(savedView.id, limit: max(1, min(1_000, limit)))
        let colCtx = core.shortcutsScopedFormulaContext(authorizedCollectionIDs: [col.id])
        return .result(value: docs.map { CurioDocumentEntity.from(document: $0, in: host, precomputedContext: colCtx) })
    }
}

public struct CurioPinDocumentIntent: AppIntent {
    public static let title: LocalizedStringResource = "Pin Document"
    public static let description = IntentDescription(
        "Pins a document so it appears in Pinned Items, widgets, and morning digests.",
        categoryName: "Documents"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Document",
        requestValueDialog: "Which document should be pinned?",
        requestDisambiguationDialog: "Which document?"
    )
    public var document: CurioDocumentEntity

    public static var parameterSummary: some ParameterSummary {
        Summary("Pin \(\.$document)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<CurioDocumentEntity> & ProvidesDialog {
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: "Pin Document")
        defer { lease.end() }
        guard let doc = host.shortcutsDocument(id: document.id),
              let col = host.shortcutsCollection(id: doc.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: "Pin Document")
        let updated = try core.shortcutsSetDocumentPinned(id: doc.id, isPinned: true)
        notifyHostStoreAfterExternalCoreMutation()
        let entity = CurioDocumentEntity.from(document: updated, in: host)
        return .result(value: entity, dialog: "Pinned \"\(entity.title)\".")
    }
}

public struct CurioUnpinDocumentIntent: AppIntent {
    public static let title: LocalizedStringResource = "Unpin Document"
    public static let description = IntentDescription(
        "Removes a document from Pinned Items without modifying any of its fields.",
        categoryName: "Documents"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Document",
        requestValueDialog: "Which document should be unpinned?",
        requestDisambiguationDialog: "Which document?"
    )
    public var document: CurioDocumentEntity

    public static var parameterSummary: some ParameterSummary {
        Summary("Unpin \(\.$document)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<CurioDocumentEntity> & ProvidesDialog {
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: "Unpin Document")
        defer { lease.end() }
        guard let doc = host.shortcutsDocument(id: document.id),
              let col = host.shortcutsCollection(id: doc.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: "Unpin Document")
        let updated = try core.shortcutsSetDocumentPinned(id: doc.id, isPinned: false)
        notifyHostStoreAfterExternalCoreMutation()
        let entity = CurioDocumentEntity.from(document: updated, in: host)
        return .result(value: entity, dialog: "Unpinned \"\(entity.title)\".")
    }
}

// MARK: - 2. Strongly-Typed `Get Values` Intents (Direct Composition with Calendar, Maps, Health, Numbers, Photos & Files)

public struct CurioGetDateValueIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Date Value"
    public static let description = IntentDescription(
        "Reads a Date field (or date Formula such as NEXT_RENEWAL) as a native Date value ready for calendar events, reminders, or date math.",
        categoryName: "Get Values"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Document",
        requestValueDialog: "Which document?",
        requestDisambiguationDialog: "Which document?"
    )
    public var document: CurioDocumentEntity

    @Parameter(title: "Field Name", description: "Name of a Date field, date Formula, or 'Created At' / 'Updated At'.")
    public var fieldName: String

    public static var parameterSummary: some ParameterSummary {
        Summary("Get date for \(\.$fieldName) from \(\.$document)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<Date?> {
        let actionLabel = "Get Date (\(fieldName))"
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: actionLabel)
        defer { lease.end() }
        guard let doc = host.shortcutsDocument(id: document.id),
              let col = host.shortcutsCollection(id: doc.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: actionLabel)
        let hydratedDoc = core.documentsByID[doc.id] ?? host.shortcutsDocument(id: doc.id) ?? doc
        return .result(value: try core.shortcutsExtractDate(fieldNamed: fieldName, on: hydratedDoc))
    }
}

public struct CurioGetDecimalValueIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Decimal Value"
    public static let description = IntentDescription(
        "Reads a Decimal, Currency, Rating, or numeric Formula/Summary field as a native floating-point number ready for calculations or spreadsheets.",
        categoryName: "Get Values"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Document",
        requestValueDialog: "Which document?",
        requestDisambiguationDialog: "Which document?"
    )
    public var document: CurioDocumentEntity

    @Parameter(title: "Field Name")
    public var fieldName: String

    public static var parameterSummary: some ParameterSummary {
        Summary("Get decimal for \(\.$fieldName) from \(\.$document)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<Double?> {
        let actionLabel = "Get Decimal (\(fieldName))"
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: actionLabel)
        defer { lease.end() }
        guard let doc = host.shortcutsDocument(id: document.id),
              let col = host.shortcutsCollection(id: doc.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: actionLabel)
        let hydratedDoc = core.documentsByID[doc.id] ?? host.shortcutsDocument(id: doc.id) ?? doc
        return .result(value: try core.shortcutsExtractDouble(fieldNamed: fieldName, on: hydratedDoc))
    }
}

public struct CurioGetIntegerValueIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Integer Value"
    public static let description = IntentDescription(
        "Reads an Integer, Rating, or rounded numeric Formula/Summary field as a whole number.",
        categoryName: "Get Values"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Document",
        requestValueDialog: "Which document?",
        requestDisambiguationDialog: "Which document?"
    )
    public var document: CurioDocumentEntity

    @Parameter(title: "Field Name")
    public var fieldName: String

    public static var parameterSummary: some ParameterSummary {
        Summary("Get integer for \(\.$fieldName) from \(\.$document)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<Int?> {
        let actionLabel = "Get Integer (\(fieldName))"
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: actionLabel)
        defer { lease.end() }
        guard let doc = host.shortcutsDocument(id: document.id),
              let col = host.shortcutsCollection(id: doc.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: actionLabel)
        let hydratedDoc = core.documentsByID[doc.id] ?? host.shortcutsDocument(id: doc.id) ?? doc
        return .result(value: try core.shortcutsExtractInt(fieldNamed: fieldName, on: hydratedDoc))
    }
}

public struct CurioGetBooleanValueIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Checkbox Value"
    public static let description = IntentDescription(
        "Reads a Checkbox field (or boolean Formula) as a native True / False boolean for Shortcuts 'If' conditions.",
        categoryName: "Get Values"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Document",
        requestValueDialog: "Which document?",
        requestDisambiguationDialog: "Which document?"
    )
    public var document: CurioDocumentEntity

    @Parameter(title: "Field Name")
    public var fieldName: String

    public static var parameterSummary: some ParameterSummary {
        Summary("Get checkbox for \(\.$fieldName) from \(\.$document)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<Bool> {
        let actionLabel = "Get Checkbox (\(fieldName))"
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: actionLabel)
        defer { lease.end() }
        guard let doc = host.shortcutsDocument(id: document.id),
              let col = host.shortcutsCollection(id: doc.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: actionLabel)
        let hydratedDoc = core.documentsByID[doc.id] ?? host.shortcutsDocument(id: doc.id) ?? doc
        return .result(value: try core.shortcutsExtractBool(fieldNamed: fieldName, on: hydratedDoc))
    }
}

public enum CurioShortcutDurationUnit: String, AppEnum, Sendable {
    case seconds
    case minutes
    case hours

    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Duration Unit")
    public static let caseDisplayRepresentations: [CurioShortcutDurationUnit: DisplayRepresentation] = [
        .seconds: "Seconds",
        .minutes: "Minutes",
        .hours: "Hours"
    ]
}

public struct CurioGetTimeValueIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Time or Duration Value"
    public static let description = IntentDescription(
        "Reads a Duration / Time field converted into Seconds, Minutes, or Hours.",
        categoryName: "Get Values"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Document",
        requestValueDialog: "Which document?",
        requestDisambiguationDialog: "Which document?"
    )
    public var document: CurioDocumentEntity

    @Parameter(title: "Field Name")
    public var fieldName: String

    @Parameter(
        title: "Unit",
        default: .minutes,
        requestDisambiguationDialog: "Which duration unit?"
    )
    public var unit: CurioShortcutDurationUnit

    public static var parameterSummary: some ParameterSummary {
        Summary("Get duration for \(\.$fieldName) from \(\.$document) in \(\.$unit)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<Double?> {
        let actionLabel = "Get Duration (\(fieldName))"
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: actionLabel)
        defer { lease.end() }
        guard let doc = host.shortcutsDocument(id: document.id),
              let col = host.shortcutsCollection(id: doc.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: actionLabel)
        let hydratedDoc = core.documentsByID[doc.id] ?? host.shortcutsDocument(id: doc.id) ?? doc
        guard let seconds = try core.shortcutsExtractDurationSeconds(fieldNamed: fieldName, on: hydratedDoc) else {
            return .result(value: nil)
        }
        switch unit {
        case .seconds:
            return .result(value: seconds)
        case .minutes:
            return .result(value: seconds / 60.0)
        case .hours:
            return .result(value: seconds / 3600.0)
        }
    }
}

public struct CurioGetLinkedDocumentValueIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Linked Document"
    public static let description = IntentDescription(
        "Follows a Document relationship field on a record and returns the linked Curio Document entity.",
        categoryName: "Get Values"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Document",
        requestValueDialog: "Which document?",
        requestDisambiguationDialog: "Which document?"
    )
    public var document: CurioDocumentEntity

    @Parameter(title: "Relationship Field Name")
    public var fieldName: String

    public static var parameterSummary: some ParameterSummary {
        Summary("Get linked document in \(\.$fieldName) from \(\.$document)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<CurioDocumentEntity?> {
        let actionLabel = "Get Linked Document (\(fieldName))"
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: actionLabel)
        defer { lease.end() }
        guard let doc = host.shortcutsDocument(id: document.id),
              let col = host.shortcutsCollection(id: doc.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: actionLabel)
        let hydratedDoc = core.documentsByID[doc.id] ?? host.shortcutsDocument(id: doc.id) ?? doc
        let linked = try core.shortcutsExtractLinkedDocuments(fieldNamed: fieldName, on: hydratedDoc, authorizedCollectionIDs: [col.id])
        return .result(value: linked.first.map { CurioDocumentEntity.from(document: $0, in: host) })
    }
}

public struct CurioGetLinkedDocumentsValueIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Linked Documents"
    public static let description = IntentDescription(
        "Follows a Documents multi-link or Inverse Relationship backlink field and returns all linked Curio Documents.",
        categoryName: "Get Values"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Document",
        requestValueDialog: "Which document?",
        requestDisambiguationDialog: "Which document?"
    )
    public var document: CurioDocumentEntity

    @Parameter(title: "Relationship Field Name")
    public var fieldName: String

    public static var parameterSummary: some ParameterSummary {
        Summary("Get linked documents in \(\.$fieldName) from \(\.$document)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<[CurioDocumentEntity]> {
        let actionLabel = "Get Linked Documents (\(fieldName))"
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: actionLabel)
        defer { lease.end() }
        guard let doc = host.shortcutsDocument(id: document.id),
              let col = host.shortcutsCollection(id: doc.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: actionLabel)
        let hydratedDoc = core.documentsByID[doc.id] ?? host.shortcutsDocument(id: doc.id) ?? doc
        let linked = try core.shortcutsExtractLinkedDocuments(fieldNamed: fieldName, on: hydratedDoc, authorizedCollectionIDs: [col.id])
        return .result(value: linked.map { CurioDocumentEntity.from(document: $0, in: host) })
    }
}

public struct CurioGetGroupValuesIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Group or Tag Items"
    public static let description = IntentDescription(
        "Reads all items from a repeating Group or Multi-Select tag field as a native list of strings.",
        categoryName: "Get Values"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Document",
        requestValueDialog: "Which document?",
        requestDisambiguationDialog: "Which document?"
    )
    public var document: CurioDocumentEntity

    @Parameter(title: "Group or Multi-Select Field Name")
    public var fieldName: String

    public static var parameterSummary: some ParameterSummary {
        Summary("Get items in \(\.$fieldName) from \(\.$document)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<[String]> {
        let actionLabel = "Get Group Items (\(fieldName))"
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: actionLabel)
        defer { lease.end() }
        guard let doc = host.shortcutsDocument(id: document.id),
              let col = host.shortcutsCollection(id: doc.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: actionLabel)
        let hydratedDoc = core.documentsByID[doc.id] ?? host.shortcutsDocument(id: doc.id) ?? doc
        return .result(value: try core.shortcutsExtractGroupOrTagItems(fieldNamed: fieldName, on: hydratedDoc))
    }
}

public struct CurioGetImageOrFileValueIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Image or File Value"
    public static let description = IntentDescription(
        "Exports an Image field (or the document's Cover / Matter QR Sticker photo when Field Name is blank) as a native File ready for Photos, Quick Look, OCR, or Share.",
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
        title: "Image Field Name (Leave blank for Cover)",
        description: "Name of an Image field, or leave empty to retrieve the primary Cover / QR Sticker photo."
    )
    public var fieldName: String?

    public static var parameterSummary: some ParameterSummary {
        Summary("Get image \(\.$fieldName) from \(\.$document)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<IntentFile?> {
        let actionLabel = "Get Image (\(fieldName ?? "Cover"))"
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: actionLabel)
        defer { lease.end() }
        guard let doc = host.shortcutsDocument(id: document.id),
              let col = host.shortcutsCollection(id: doc.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: actionLabel)
        let hydratedDoc = core.documentsByID[doc.id] ?? host.shortcutsDocument(id: doc.id) ?? doc

        guard let payload = try core.shortcutsExtractImageData(fieldNamed: fieldName, on: hydratedDoc, preferOriginal: true) else {
            return .result(value: nil)
        }
        let utType = UTType(filenameExtension: payload.fileExtension) ?? .image
        return .result(
            value: IntentFile(data: payload.data, filename: payload.filename, type: utType)
        )
    }
}

public struct CurioGetLocationValueIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Location or Maps Link"
    public static let description = IntentDescription(
        "Reads an Address / Map field and returns its street address, GPS coordinates, and direct map or directions URLs.",
        categoryName: "Get Values"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Document",
        requestValueDialog: "Which document?",
        requestDisambiguationDialog: "Which document?"
    )
    public var document: CurioDocumentEntity

    @Parameter(title: "Address Field Name (Optional)")
    public var fieldName: String?

    public static var parameterSummary: some ParameterSummary {
        Summary("Get location \(\.$fieldName) from \(\.$document)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<CurioLocationEntity?> {
        let actionLabel = "Get Location (\(fieldName ?? "Address"))"
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: actionLabel)
        defer { lease.end() }
        guard let doc = host.shortcutsDocument(id: document.id),
              let col = host.shortcutsCollection(id: doc.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: actionLabel)
        let hydratedDoc = core.documentsByID[doc.id] ?? host.shortcutsDocument(id: doc.id) ?? doc

        guard let resolved = try core.shortcutsExtractAddressFieldAndValue(fieldNamed: fieldName, on: hydratedDoc) else {
            return .result(value: nil)
        }
        return .result(
            value: CurioLocationEntity(
                documentID: hydratedDoc.id,
                fieldID: resolved.field.id,
                fieldName: resolved.field.name,
                value: resolved.address
            )
        )
    }
}

// MARK: - 3. Rich `Update Values` Intents (`Single Field`, `Shortcuts Dictionary`, `Image`, `Append Group/Tag`)

public struct CurioSetSingleFieldValueIntent: AppIntent {
    public static let title: LocalizedStringResource = "Update Field Value"
    public static let description = IntentDescription(
        "Sets a single non-secret field on a Curio document to a new value (text, number, ISO date, true/false, option, address, or linked Short ID).",
        categoryName: "Update Values"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Document",
        requestValueDialog: "Which document?",
        requestDisambiguationDialog: "Which document?"
    )
    public var document: CurioDocumentEntity

    @Parameter(title: "Field Name")
    public var fieldName: String

    @Parameter(title: "New Value (Leave empty to clear)", default: "")
    public var value: String

    public static var parameterSummary: some ParameterSummary {
        Summary("Set \(\.$fieldName) on \(\.$document) to \(\.$value)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<CurioDocumentEntity> & ProvidesDialog {
        let actionLabel = "Update Field (\(fieldName))"
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: actionLabel)
        defer { lease.end() }
        guard let doc = host.shortcutsDocument(id: document.id),
              let col = host.shortcutsCollection(id: doc.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: actionLabel)
        let updated = try core.shortcutsSetSingleFieldValue(
            docID: doc.id,
            fieldName: fieldName,
            rawValue: value
        )
        notifyHostStoreAfterExternalCoreMutation()
        let entity = CurioDocumentEntity.from(document: updated, in: host)
        return .result(value: entity, dialog: "Updated \(fieldName) on \"\(entity.title)\".")
    }
}

public struct CurioUpdateValuesWithDictionaryIntent: AppIntent {
    public static let title: LocalizedStringResource = "Update Values with Dictionary"
    public static let description = IntentDescription(
        "Updates multiple fields on a Curio document directly from a Shortcuts Dictionary or web API JSON payload (including lists for Multi-Select, Group, and Documents links).",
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
        title: "Dictionary or JSON",
        description: "Pass a Shortcuts Dictionary action output or JSON file mapping Field Names to values.",
        supportedContentTypes: [.json, .plainText, .data]
    )
    public var dictionaryFile: IntentFile

    public static var parameterSummary: some ParameterSummary {
        Summary("Update \(\.$document) with dictionary \(\.$dictionaryFile)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<CurioDocumentEntity> & ProvidesDialog {
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: "Update Values with Dictionary")
        defer { lease.end() }
        guard let doc = host.shortcutsDocument(id: document.id),
              let col = host.shortcutsCollection(id: doc.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: "Update Values with Dictionary")

        let updated = try core.shortcutsUpdateDocumentWithDictionaryJSON(
            docID: doc.id,
            jsonData: dictionaryFile.data
        )
        notifyHostStoreAfterExternalCoreMutation()
        let entity = CurioDocumentEntity.from(document: updated, in: host)
        return .result(value: entity, dialog: "Updated \"\(entity.title)\" from dictionary.")
    }
}

public struct CurioAttachImageValueIntent: AppIntent {
    public static let title: LocalizedStringResource = "Set Image Field or Cover"
    public static let description = IntentDescription(
        "Saves an image from Photos, Camera, Screenshots, or Files onto an Image field or Cover photo (stripping GPS/EXIF metadata according to Curio Privacy settings).",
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
        title: "Image",
        supportedContentTypes: [.image]
    )
    public var imageFile: IntentFile

    @Parameter(
        title: "Image Field Name (Leave blank for Cover)",
        description: "Target Image field name (e.g. 'Setup Sticker / QR Photo' or 'Receipt'), or blank for primary Cover."
    )
    public var fieldName: String?

    public static var parameterSummary: some ParameterSummary {
        Summary("Set image \(\.$imageFile) on \(\.$document)") {
            \.$fieldName
        }
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<CurioDocumentEntity> & ProvidesDialog {
        let actionLabel = "Set Image (\(fieldName ?? "Cover"))"
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: actionLabel)
        defer { lease.end() }
        guard let doc = host.shortcutsDocument(id: document.id),
              let col = host.shortcutsCollection(id: doc.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: actionLabel)

        let updated = try core.shortcutsAttachImageToDocument(
            docID: doc.id,
            fieldName: fieldName,
            imageData: imageFile.data,
            filename: imageFile.filename
        )
        notifyHostStoreAfterExternalCoreMutation()
        let entity = CurioDocumentEntity.from(document: updated, in: host)
        return .result(value: entity, dialog: "Saved image to \"\(entity.title)\".")
    }
}

public struct CurioAppendGroupOrTagValueIntent: AppIntent {
    public static let title: LocalizedStringResource = "Append to Group or Multi-Select"
    public static let description = IntentDescription(
        "Appends a new item, tag, linked document Short ID, or note line to an existing Group, Multi-Select, Documents, or Text field without overwriting existing entries.",
        categoryName: "Update Values"
    )
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Document",
        requestValueDialog: "Which document?",
        requestDisambiguationDialog: "Which document?"
    )
    public var document: CurioDocumentEntity

    @Parameter(title: "Field Name")
    public var fieldName: String

    @Parameter(title: "Item to Append")
    public var itemValue: String

    public static var parameterSummary: some ParameterSummary {
        Summary("Append \(\.$itemValue) to \(\.$fieldName) on \(\.$document)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<CurioDocumentEntity> & ProvidesDialog {
        let actionLabel = "Append Item (\(fieldName))"
        let (host, core, lease) = try await resolveAuthorizedShortcutsCoreVaultStore(actionName: actionLabel)
        defer { lease.end() }
        guard let doc = host.shortcutsDocument(id: document.id),
              let col = host.shortcutsCollection(id: doc.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: actionLabel)
        let updated = try core.shortcutsAppendItemToField(
            docID: doc.id,
            fieldName: fieldName,
            itemText: itemValue
        )
        notifyHostStoreAfterExternalCoreMutation()
        let entity = CurioDocumentEntity.from(document: updated, in: host)
        return .result(value: entity, dialog: "Appended \"\(itemValue)\" to \(fieldName).")
    }
}

// MARK: - 4. Extended `Open & Navigate` Intents (`View`, `Charts`, `Collection Map`, `New Document Form`)

public struct CurioOpenSavedViewIntent: AppIntent {
    public static let title: LocalizedStringResource = "Open Collection View"
    public static let description = IntentDescription(
        "Opens Curio directly to a Saved Smart View (Table, Gallery, Kanban Board, or Charts).",
        categoryName: "Open & Navigate"
    )
    public static let openAppWhenRun: Bool = true
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Saved View",
        requestValueDialog: "Which Saved View?",
        requestDisambiguationDialog: "Which Saved View?"
    )
    public var savedView: CurioSavedViewEntity

    public static var parameterSummary: some ParameterSummary {
        Summary("Open view \(\.$savedView)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        let (host, lease) = try await resolveAuthorizedShortcutsHostStore(
            actionName: "Open Collection View",
            persistForegroundUnlock: true
        )
        defer { lease.end() }
        guard let col = host.shortcutsCollection(id: savedView.collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        let realViewName = host.shortcutsCoreVaultStore?.savedViews
            .first(where: { $0.id == savedView.id })?.name ?? savedView.name
        try await authorizeShortcutsCollection(col, in: host, actionName: "Open View (\(realViewName))")
        host.shortcutsOpenSavedView(id: savedView.id)
        return .result()
    }
}

public struct CurioOpenCollectionChartsIntent: AppIntent {
    public static let title: LocalizedStringResource = "Open Collection Charts"
    public static let description = IntentDescription(
        "Opens Curio directly to the interactive Charts Explorer for a chosen collection.",
        categoryName: "Open & Navigate"
    )
    public static let openAppWhenRun: Bool = true
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Collection",
        requestValueDialog: "Which collection's charts should Curio open?",
        requestDisambiguationDialog: "Which collection?"
    )
    public var collection: CurioCollectionEntity

    public static var parameterSummary: some ParameterSummary {
        Summary("Open charts for \(\.$collection)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        let (host, lease) = try await resolveAuthorizedShortcutsHostStore(
            actionName: "Open Collection Charts",
            persistForegroundUnlock: true
        )
        defer { lease.end() }
        guard let col = host.shortcutsCollection(id: collection.id) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: "Open Collection Charts")
        host.shortcutsOpenCollection(id: col.id, openCharts: true)
        return .result()
    }
}

public struct CurioOpenCollectionMapIntent: AppIntent {
    public static let title: LocalizedStringResource = "Open Collection Map"
    public static let description = IntentDescription(
        "Opens Curio directly to the multi-pin map view for a collection containing Address / Map fields.",
        categoryName: "Open & Navigate"
    )
    public static let openAppWhenRun: Bool = true
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(
        title: "Collection",
        requestValueDialog: "Which collection's map should Curio open?",
        requestDisambiguationDialog: "Which collection?"
    )
    public var collection: CurioCollectionEntity

    public static var parameterSummary: some ParameterSummary {
        Summary("Open map for \(\.$collection)")
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        let (host, lease) = try await resolveAuthorizedShortcutsHostStore(
            actionName: "Open Collection Map",
            persistForegroundUnlock: true
        )
        defer { lease.end() }
        guard let col = host.shortcutsCollection(id: collection.id) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: "Open Collection Map")
        host.shortcutsOpenCollectionMap(id: col.id)
        return .result()
    }
}

public struct CurioOpenDocumentFormIntent: AppIntent {
    public static let title: LocalizedStringResource = "Open New Document Form"
    public static let description = IntentDescription(
        "Opens Curio's interactive New Document composer sheet for a chosen collection, optionally pre-filled with a Title and initial field values.",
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

    @Parameter(title: "Pre-Filled Title (Optional)")
    public var prefilledTitle: String?

    @Parameter(
        title: "Pre-Filled Fields (Optional)",
        description: "Optional 'Field Name = Value' lines or JSON to pre-populate the form before saving."
    )
    public var prefilledFields: String?

    public static var parameterSummary: some ParameterSummary {
        Summary("Open new document form in \(\.$collection)") {
            \.$prefilledTitle
            \.$prefilledFields
        }
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        let (host, lease) = try await resolveAuthorizedShortcutsHostStore(
            actionName: "Open New Document Form",
            persistForegroundUnlock: true
        )
        defer { lease.end() }
        guard let col = host.shortcutsCollection(id: collection.id) else {
            throw CurioSecurityError.vaultLocked
        }
        try await authorizeShortcutsCollection(col, in: host, actionName: "Open New Document Form")

        let fields = host.shortcutsFields(for: col.id)
        let rawAssignments = SpreadsheetBridgeCodec.parseKeyValueAssignments(prefilledFields ?? "")
        let safeAssignments = stripSecretFieldAssignments(rawAssignments, fields: fields)

        host.shortcutsOpenNewDocumentForm(
            collectionID: col.id,
            prefilledTitle: prefilledTitle,
            namedFields: safeAssignments
        )
        return .result()
    }
}

public enum CurioBarcodeStudioShortcutMode: String, AppEnum, Sendable {
    case scan = "scan"
    case create = "create"
    case saved = "saved"

    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Barcode Studio Mode")
    public static let caseDisplayRepresentations: [CurioBarcodeStudioShortcutMode: DisplayRepresentation] = [
        .scan: "Scan",
        .create: "Create",
        .saved: "Saved"
    ]
}

@available(iOS 26.0, macOS 26.0, *)
public struct CurioOpenBarcodeStudioIntent: AppIntent {
    public static let title: LocalizedStringResource = "Open Barcode Studio"
    public static let description = IntentDescription(
        "Opens Curio's Barcode Studio directly to Scan, Create, or Saved barcodes.",
        categoryName: "Open & Navigate"
    )
    public static var supportedModes: IntentModes { .foreground(.immediate) }
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "Mode", default: .scan)
    public var mode: CurioBarcodeStudioShortcutMode

    @Parameter(title: "Initial Code or Link (Optional)")
    public var initialPayload: String?

    public static var parameterSummary: some ParameterSummary {
        Summary("Open Barcode Studio in \(\.$mode) mode") {
            \.$initialPayload
        }
    }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        let (_, lease) = try await resolveAuthorizedShortcutsHostStore(
            actionName: "Open Barcode Studio",
            persistForegroundUnlock: true
        )
        defer { lease.end() }
        let cleaned = initialPayload?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        #if os(macOS)
        let tab: MacBarcodeStudioRequest.Tab = {
            switch mode {
            case .scan: return .scan
            case .create: return .generate
            case .saved: return .saved
            }
        }()
        CurioAppEnvironment.shared.activeStore.openBarcodeStudio(tab: tab, payload: cleaned)
        #else
        let tab: MobileBarcodeStudioRequest.Tab = {
            switch mode {
            case .scan: return .scan
            case .create: return .generate
            case .saved: return .saved
            }
        }()
        MobileWorkspaceStore.shared.openBarcodeStudio(tab: tab, payload: cleaned)
        #endif
        return .result()
    }
}
