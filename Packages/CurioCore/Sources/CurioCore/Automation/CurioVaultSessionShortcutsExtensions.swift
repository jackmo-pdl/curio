import Foundation

// MARK: - 1. Localized Domain Errors for Apple Shortcuts & Siri (`CustomLocalizedStringResourceConvertible`)

public enum CurioShortcutsActionError: LocalizedError, CustomLocalizedStringResourceConvertible, Sendable, Equatable {
    case coreStoreUnavailable
    case emptyCollectionName
    case cannotDeleteSystemCollection
    case emptyFieldName
    case cannotDeletePrimaryTitleField
    case fieldNotFound(String)
    case fieldIsReadOnlyComputed(String)
    case fieldIsEncryptedSecret(String)
    case missingTargetCollectionForLinkField
    case emptyListName
    case emptyListItemName
    case listNotFound
    case listItemNotFound(String)
    case invalidDictionaryPayload
    case documentNotFound(String)
    case savedViewNotFound
    case noImageFoundOnDocument
    case freeTierDocumentLimitReached(Int)
    case catalogNoMatchFound(String)

    public var localizedStringResource: LocalizedStringResource {
        switch self {
        case .coreStoreUnavailable:
            return "Curio workspace is not currently open or unlocked."
        case .emptyCollectionName:
            return "Enter a name for the collection."
        case .cannotDeleteSystemCollection:
            return "The built-in Web Clips collection cannot be deleted."
        case .emptyFieldName:
            return "Enter a field name."
        case .cannotDeletePrimaryTitleField:
            return "A collection's primary Title field cannot be deleted."
        case .fieldNotFound(let name):
            return "No field named \"\(name)\" exists in this collection."
        case .fieldIsReadOnlyComputed(let name):
            return "\"\(name)\" is a computed Formula or Summary field and cannot be edited directly."
        case .fieldIsEncryptedSecret(let name):
            return "\"\(name)\" is an encrypted password field and is protected from external Shortcuts access."
        case .missingTargetCollectionForLinkField:
            return "Choose a target Collection when creating a Document relationship field."
        case .emptyListName:
            return "Enter a name for the list."
        case .emptyListItemName:
            return "Enter a name for the list item."
        case .listNotFound:
            return "The selected Shared List could not be found."
        case .listItemNotFound(let name):
            return "No list item named \"\(name)\" exists in this list."
        case .invalidDictionaryPayload:
            return "Provide a valid Shortcuts Dictionary or JSON object of field names and values."
        case .documentNotFound(let token):
            return "No accessible document matching \"\(token)\" was found."
        case .savedViewNotFound:
            return "The selected Saved View could not be found."
        case .noImageFoundOnDocument:
            return "No image was found on the requested document or field."
        case .freeTierDocumentLimitReached(let cap):
            return "Free Tier limit of \(cap) items per collection reached. Unlock Curio Pro for unlimited items."
        case .catalogNoMatchFound(let query):
            return "No catalog matches found for \"\(query)\"."
        }
    }

    public var errorDescription: String? {
        String(localized: localizedStringResource)
    }
}

// MARK: - 2. Evaluated Collection Summary Snapshot

public struct CurioEvaluatedSummarySnapshot: Sendable, Identifiable, Equatable {
    public let id: UUID
    public let collectionID: UUID
    public let collectionName: String
    public let title: String
    public let functionName: String
    public let fieldName: String?
    public let formattedValue: String
    public let numericValue: Double?

    public init(
        id: UUID,
        collectionID: UUID,
        collectionName: String,
        title: String,
        functionName: String,
        fieldName: String?,
        formattedValue: String,
        numericValue: Double?
    ) {
        self.id = id
        self.collectionID = collectionID
        self.collectionName = collectionName
        self.title = title
        self.functionName = functionName
        self.fieldName = fieldName
        self.formattedValue = formattedValue
        self.numericValue = numericValue
    }
}

// MARK: - 3. `CurioVaultSessionStore` Extended Shortcuts Operations

@MainActor
extension CurioVaultSessionStore {
    public var shortcutsCoreVaultStore: CurioVaultSessionStore? { self }

    private static let shortcutsDefaultOptionPalette: [String] = [
        "#007AFF", "#34C759", "#FF9500", "#AF52DE", "#00C7BE", "#FF2D55", "#5856D6", "#30B0C7"
    ]

    // MARK: A. Collections & Schema Fields

    public func shortcutsDeleteCollection(id: UUID) throws {
        guard let col = collections.first(where: { $0.id == id }) else {
            return
        }
        if col.id == WebClipCollectionSpec.collectionID || col.containerKind == .webClips {
            throw CurioShortcutsActionError.cannotDeleteSystemCollection
        }
        guard shortcutsIsCollectionUnlocked(col) else {
            throw CurioSecurityError.vaultLocked
        }
        try deleteCollection(id)
    }

    @discardableResult
    public func shortcutsUpsertField(
        in collectionID: UUID,
        name: String,
        kind: FieldKind,
        optionsOrSharedList: String? = nil,
        formulaExpression: String? = nil,
        currencyCode: String? = nil,
        targetCollectionID: UUID? = nil,
        createReciprocalInverse: Bool = true,
        showInTable: Bool = true,
        isSubtitle: Bool = false
    ) throws -> FieldDefinition {
        guard let col = collections.first(where: { $0.id == collectionID }),
              shortcutsIsCollectionUnlocked(col) else {
            throw CurioSecurityError.vaultLocked
        }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else {
            throw CurioShortcutsActionError.emptyFieldName
        }

        let existingFields = fieldsByCollection[collectionID] ?? []
        let existingMatch = existingFields.first {
            $0.name.caseInsensitiveCompare(cleanName) == .orderedSame
        }

        if let existingMatch {
            let existingIsSecretGroup = (existingMatch.kind == .group && existingMatch.configuration.groupItemKind == .secret)
            if existingMatch.kind == .secret || existingIsSecretGroup {
                if kind != existingMatch.kind || (existingIsSecretGroup && kind != .group) {
                    throw CurioShortcutsActionError.fieldIsEncryptedSecret(existingMatch.name)
                }
            }
        }

        var config = existingMatch?.configuration ?? FieldConfiguration()

        switch kind {
        case .select, .multiSelect:
            if let rawOpts = optionsOrSharedList?.trimmingCharacters(in: .whitespacesAndNewlines), !rawOpts.isEmpty {
                if let matchedList = picklists.first(where: { $0.name.caseInsensitiveCompare(rawOpts) == .orderedSame }) {
                    config.sharedPicklistID = matchedList.id
                    config.inlineOptions = []
                } else {
                    let tokens = Self.splitDelimitedTokens(rawOpts)
                    if !tokens.isEmpty {
                        config.sharedPicklistID = nil
                        config.inlineOptions = tokens.enumerated().map { idx, label in
                            PicklistOption(
                                name: label,
                                colorHex: Self.shortcutsDefaultOptionPalette[idx % Self.shortcutsDefaultOptionPalette.count],
                                sortOrder: idx
                            )
                        }
                    }
                }
            }

        case .formula:
            if let expr = formulaExpression?.trimmingCharacters(in: .whitespacesAndNewlines), !expr.isEmpty {
                config.formulaExpression = expr
            } else if (config.formulaExpression ?? "").isEmpty {
                config.formulaExpression = "\"\""
            }
            if let cc = currencyCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !cc.isEmpty {
                config.currencyCode = cc
            }

        case .currency:
            let cc = currencyCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() ?? ""
            config.currencyCode = cc.isEmpty ? (config.currencyCode ?? "USD") : cc

        case .documentReference, .documents:
            let resolvedTarget = targetCollectionID ?? config.targetCollectionID
            guard let resolvedTarget else {
                throw CurioShortcutsActionError.missingTargetCollectionForLinkField
            }
            config.targetCollectionID = resolvedTarget

        case .address:
            if existingMatch == nil {
                config.documentMapDisplay = .small
                config.collectionMapDisplay = .small
            }

        default:
            break
        }

        var field: FieldDefinition
        if var existing = existingMatch {
            existing.name = cleanName
            if !existing.isPrimaryTitle {
                existing.kind = kind
                existing.isSubtitle = isSubtitle
            }
            existing.showInTable = showInTable
            existing.configuration = config
            field = existing
        } else {
            field = FieldDefinition(
                collectionID: collectionID,
                name: cleanName,
                kind: kind,
                sortOrder: existingFields.count,
                isPrimaryTitle: false,
                isSubtitle: isSubtitle,
                isCoverImage: kind == .image && !existingFields.contains(where: \.isCoverImage),
                showInTable: showInTable,
                configuration: config
            )
        }

        try saveField(field)

        if createReciprocalInverse && (kind == .documentReference || kind == .documents),
           let targetColID = field.configuration.targetCollectionID,
           let targetCol = collections.first(where: { $0.id == targetColID }),
           isCollectionAccessibleInShortcuts(targetCol, authorizedCollectionIDs: [collectionID]) {
            try createReciprocalInverseFieldIfNeeded(sourceCollectionID: collectionID, sourceField: field)
        }

        return field
    }

    public func shortcutsDeleteField(id fieldID: UUID, in collectionID: UUID) throws {
        guard let col = collections.first(where: { $0.id == collectionID }),
              shortcutsIsCollectionUnlocked(col) else {
            throw CurioSecurityError.vaultLocked
        }
        let colFields = fieldsByCollection[collectionID] ?? []
        guard let target = colFields.first(where: { $0.id == fieldID }) else {
            return
        }
        if target.kind == .secret || (target.kind == .group && target.configuration.groupItemKind == .secret) {
            throw CurioShortcutsActionError.fieldIsEncryptedSecret(target.name)
        }
        let primaryFields = colFields.filter(\.isPrimaryTitle)
        if target.isPrimaryTitle && primaryFields.count <= 1 {
            throw CurioShortcutsActionError.cannotDeletePrimaryTitleField
        }
        try deleteField(fieldID)
    }

    // MARK: B. Saved Views, Summaries & Document Queries

    public func shortcutsEligibleSavedViews(
        in collectionID: UUID? = nil,
        includeBiometricGatedWhenAuthorized: Bool = false
    ) -> [SavedViewDefinition] {
        let allowedColIDs: Set<UUID>
        if let collectionID, includeBiometricGatedWhenAuthorized {
            allowedColIDs = Set(
                shortcutsEligibleCollections()
                    .filter { $0.id == collectionID && shortcutsIsCollectionUnlocked($0) }
                    .map(\.id)
            )
        } else {
            allowedColIDs = Set(
                shortcutsEligibleCollections()
                    .filter { isCollectionAccessibleInShortcuts($0) }
                    .map(\.id)
            )
        }
        return savedViews.filter { view in
            guard allowedColIDs.contains(view.collectionID) else { return false }
            if let collectionID, view.collectionID != collectionID { return false }
            return true
        }
    }

    public func shortcutsDocumentsInSavedView(_ viewID: UUID, limit: Int? = nil) throws -> [DocumentRecord] {
        guard let view = savedViews.first(where: { $0.id == viewID }) else {
            throw CurioShortcutsActionError.savedViewNotFound
        }
        guard let col = collections.first(where: { $0.id == view.collectionID }),
              shortcutsIsCollectionUnlocked(col) else {
            throw CurioSecurityError.vaultLocked
        }

        let colFields = fieldsByCollection[col.id] ?? []
        let ctx = shortcutsScopedFormulaContext(authorizedCollectionIDs: [col.id])
        var docs = documents(in: col.id)

        if !view.filters.isEmpty {
            docs = docs.filter { doc in
                if view.matchAllFilters {
                    return view.filters.allSatisfy { matchesFilter($0, document: doc, fields: colFields, context: ctx) }
                } else {
                    return view.filters.contains { matchesFilter($0, document: doc, fields: colFields, context: ctx) }
                }
            }
        }

        if let sortFID = view.sortFieldID,
           let sortField = colFields.first(where: { $0.id == sortFID }),
           sortField.kind != .secret,
           !(sortField.kind == .group && sortField.configuration.groupItemKind == .secret) {
            let asc = view.sortAscending
            docs.sort { lhs, rhs in
                let lv = Self.comparableFieldValue(for: sortField, on: lhs, context: ctx)
                let rv = Self.comparableFieldValue(for: sortField, on: rhs, context: ctx)
                let isLinkKind = (sortField.kind == .documentReference
                    || sortField.kind == .documents
                    || sortField.kind == .inverseRelationship
                    || (sortField.kind == .group && sortField.configuration.groupItemKind == .documentReference))
                if isLinkKind {
                    let ls = displayString(for: sortField, on: lhs, context: ctx)
                    let rs = displayString(for: sortField, on: rhs, context: ctx)
                    if ls == rs {
                        return lhs.createdAt > rhs.createdAt
                    }
                    if ls.isEmpty { return false }
                    if rs.isEmpty { return true }
                    let cmp = ls.localizedStandardCompare(rs)
                    return asc ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
                }
                if lv == rv {
                    return lhs.createdAt > rhs.createdAt
                }
                if lv.isEmpty { return false }
                if rv.isEmpty { return true }
                if let ln = lv.numericValue, let rn = rv.numericValue, ln != rn {
                    return asc ? (ln < rn) : (ln > rn)
                }
                if case .date(let ld) = lv, case .date(let rd) = rv, ld != rd {
                    return asc ? (ld < rd) : (ld > rd)
                }
                let cmp = displayString(for: sortField, on: lhs, context: ctx)
                    .localizedStandardCompare(displayString(for: sortField, on: rhs, context: ctx))
                return asc ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
            }
        }

        if let limit, limit > 0, docs.count > limit {
            return Array(docs.prefix(limit))
        }
        return docs
    }

    private static func comparableFieldValue(
        for field: FieldDefinition,
        on doc: DocumentRecord,
        context: FormulaEvaluationContext
    ) -> FieldValue {
        if field.kind.isComputed {
            return FormulaAndSummaryEngine.evaluateField(field, for: doc, in: context)
        }
        return doc.values[field.id] ?? .empty
    }

    @discardableResult
    public func shortcutsCloneDocumentAsCleanTemplate(
        id docID: UUID,
        clearPrimaryTitle: Bool = false,
        resetDatesToToday: Bool = true
    ) throws -> DocumentRecord {
        guard let source = documentsByID[docID],
              let col = collections.first(where: { $0.id == source.collectionID }),
              shortcutsIsCollectionUnlocked(col) else {
            throw CurioSecurityError.vaultLocked
        }
        let currentCount = totalDocumentCount(in: col.id)
        if let delegate = hostDelegate, !delegate.vaultSessionCanInsertDocuments(currentCountInCollection: currentCount, adding: 1) {
            delegate.vaultSessionDidHitFreeTierLimit()
            throw CurioShortcutsActionError.freeTierDocumentLimitReached(100)
        }
        let colFields = fieldsByCollection[col.id] ?? []
        let cloned = QuickRecipeEngine.cloneDocumentAsCleanTemplate(
            source,
            fields: colFields,
            clearPrimaryTitle: clearPrimaryTitle,
            resetDatesToToday: resetDatesToToday
        )
        return try upsertDocument(cloned, editedFieldIDs: Set(cloned.values.keys))
    }

    @discardableResult
    public func shortcutsSetDocumentPinned(id docID: UUID, isPinned: Bool) throws -> DocumentRecord {
        try updateDocumentWithNamedFields(
            id: docID,
            namedFields: [:],
            isPinned: isPinned,
            allowSecretFields: false
        )
    }

    public func shortcutsEvaluatedSummaries(
        in collectionID: UUID? = nil,
        matching query: String = ""
    ) -> [CurioEvaluatedSummarySnapshot] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cols: [CollectionSchema]
        if let collectionID {
            cols = shortcutsEligibleCollections().filter { $0.id == collectionID && shortcutsIsCollectionUnlocked($0) }
        } else {
            cols = shortcutsEligibleCollections().filter { $0.effectiveShortcutsPolicy == .allowed && shortcutsIsCollectionUnlocked($0) }
        }

        var results: [CurioEvaluatedSummarySnapshot] = []

        for col in cols {
            let ctx = shortcutsScopedFormulaContext(authorizedCollectionIDs: [col.id])
            let docs = documents(in: col.id)
            let safeFields = (fieldsByCollection[col.id] ?? []).filter {
                $0.kind != .secret && !($0.kind == .group && $0.configuration.groupItemKind == .secret)
            }

            if col.summaryEntries.isEmpty {
                let countSnap = CurioEvaluatedSummarySnapshot(
                    id: Self.deterministicSummaryUUID(collectionID: col.id, suffix: "count"),
                    collectionID: col.id,
                    collectionName: col.name,
                    title: "\(col.name) Count",
                    functionName: SummaryFunction.count.displayName,
                    fieldName: nil,
                    formattedValue: "\(docs.count)",
                    numericValue: Double(docs.count)
                )
                if trimmed.isEmpty
                    || countSnap.title.lowercased().contains(trimmed)
                    || col.name.lowercased().contains(trimmed) {
                    results.append(countSnap)
                }
            } else {
                for entry in col.summaryEntries {
                    let targetField = entry.fieldID.flatMap { fid in safeFields.first(where: { $0.id == fid }) }
                    if entry.fieldID != nil && targetField == nil {
                        continue // Redact if bound to a secret field
                    }
                    let formatted: String = {
                        if entry.function == .count && entry.fieldID == nil {
                            return "\(docs.count)"
                        }
                        guard let targetField else { return "\(docs.count)" }
                        let agg = FormulaAndSummaryEngine.computeAggregate(
                            function: entry.function,
                            field: targetField,
                            documents: docs,
                            context: ctx
                        )
                        if entry.function == .percentTrue, let pct = agg.numericValue {
                            return String(format: "%.0f%%", pct)
                        }
                        return agg.formatted(for: targetField)
                    }()
                    let numVal: Double? = {
                        if let targetField {
                            return FormulaAndSummaryEngine.computeAggregate(
                                function: entry.function,
                                field: targetField,
                                documents: docs,
                                context: ctx
                            ).numericValue
                        }
                        return Double(docs.count)
                    }()
                    let snap = CurioEvaluatedSummarySnapshot(
                        id: entry.id,
                        collectionID: col.id,
                        collectionName: col.name,
                        title: entry.title,
                        functionName: entry.function.displayName,
                        fieldName: targetField?.name,
                        formattedValue: formatted,
                        numericValue: numVal
                    )
                    if trimmed.isEmpty
                        || snap.title.lowercased().contains(trimmed)
                        || col.name.lowercased().contains(trimmed)
                        || (targetField?.name.lowercased().contains(trimmed) ?? false) {
                        results.append(snap)
                    }
                }
            }

            // Also include any field with `footerSummary != nil` not already represented in `summaryEntries`
            let coveredFieldIDs = Set(col.summaryEntries.compactMap(\.fieldID))
            for field in safeFields where !coveredFieldIDs.contains(field.id) {
                guard let fn = field.footerSummary else { continue }
                let agg = FormulaAndSummaryEngine.computeAggregate(
                    function: fn,
                    field: field,
                    documents: docs,
                    context: ctx
                )
                let snap = CurioEvaluatedSummarySnapshot(
                    id: Self.deterministicSummaryUUID(collectionID: col.id, suffix: field.id.uuidString),
                    collectionID: col.id,
                    collectionName: col.name,
                    title: "\(field.name) (\(fn.displayName))",
                    functionName: fn.displayName,
                    fieldName: field.name,
                    formattedValue: agg.formatted(for: field),
                    numericValue: agg.numericValue
                )
                if trimmed.isEmpty
                    || snap.title.lowercased().contains(trimmed)
                    || col.name.lowercased().contains(trimmed) {
                    results.append(snap)
                }
            }
        }
        return results
    }

    private static func deterministicSummaryUUID(collectionID: UUID, suffix: String) -> UUID {
        let seed = Data("\(collectionID.uuidString)::\(suffix)".utf8)
        var bytes = Array(seed.prefix(16))
        if bytes.count < 16 {
            bytes.append(contentsOf: [UInt8](repeating: 0x42, count: 16 - bytes.count))
        }
        bytes[6] = (bytes[6] & 0x0F) | 0x40
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }

    // MARK: C. Shared Lists & List Items (`PicklistDefinition` / `PicklistOption`)

    public func isPicklistReadableInShortcuts(
        _ listID: UUID,
        authorizedCollectionIDs: Set<UUID> = []
    ) -> Bool {
        guard !shortcutsIsAppLocked else { return false }
        let refColIDs = Set(
            fieldsByCollection.values
                .joined()
                .filter { $0.configuration.sharedPicklistID == listID }
                .map(\.collectionID)
        )
        if refColIDs.isEmpty {
            if vaultKeyManager.isRAMOnlyPassphraseMode && !vaultKeyManager.isVaultKeyAvailable {
                return false
            }
            return true
        }
        let colsByID = Dictionary(uniqueKeysWithValues: collections.map { ($0.id, $0) })
        return refColIDs.contains { cid in
            guard let col = colsByID[cid] else { return false }
            return isCollectionAccessibleInShortcuts(col, authorizedCollectionIDs: authorizedCollectionIDs)
        }
    }

    public func isPicklistMutableInShortcuts(
        _ listID: UUID,
        authorizedCollectionIDs: Set<UUID> = []
    ) -> Bool {
        guard !shortcutsIsAppLocked else { return false }
        let refColIDs = Set(
            fieldsByCollection.values
                .joined()
                .filter { $0.configuration.sharedPicklistID == listID }
                .map(\.collectionID)
        )
        if refColIDs.isEmpty {
            if vaultKeyManager.isRAMOnlyPassphraseMode && !vaultKeyManager.isVaultKeyAvailable {
                return false
            }
            return true
        }
        let colsByID = Dictionary(uniqueKeysWithValues: collections.map { ($0.id, $0) })
        return refColIDs.allSatisfy { cid in
            guard let col = colsByID[cid] else { return false }
            return isCollectionAccessibleInShortcuts(col, authorizedCollectionIDs: authorizedCollectionIDs)
        }
    }

    public func shortcutsAccessiblePicklists(
        authorizedCollectionIDs: Set<UUID> = []
    ) -> [PicklistDefinition] {
        picklists.filter { isPicklistReadableInShortcuts($0.id, authorizedCollectionIDs: authorizedCollectionIDs) }
    }

    public func shortcutsAllLists(
        matching query: String = "",
        authorizedCollectionIDs: Set<UUID> = []
    ) -> [PicklistDefinition] {
        let accessible = shortcutsAccessiblePicklists(authorizedCollectionIDs: authorizedCollectionIDs)
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return accessible }
        return accessible.filter { list in
            list.name.lowercased().contains(trimmed)
                || list.options.contains(where: { $0.name.lowercased().contains(trimmed) })
        }
    }

    @discardableResult
    public func shortcutsCreateList(name: String, initialItems: [String] = []) throws -> PicklistDefinition {
        guard !shortcutsIsAppLocked else {
            throw CurioSecurityError.vaultLocked
        }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else {
            throw CurioShortcutsActionError.emptyListName
        }
        if let existing = picklists.first(where: { $0.name.caseInsensitiveCompare(cleanName) == .orderedSame }) {
            var updated = existing
            var seen = Set(updated.options.map { $0.name.lowercased() })
            for raw in initialItems {
                let item = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if !item.isEmpty && seen.insert(item.lowercased()).inserted {
                    let idx = updated.options.count
                    updated.options.append(
                        PicklistOption(
                            name: item,
                            colorHex: Self.shortcutsDefaultOptionPalette[idx % Self.shortcutsDefaultOptionPalette.count],
                            sortOrder: idx
                        )
                    )
                }
            }
            if updated != existing {
                try savePicklist(updated)
            }
            return updated
        }

        var seen = Set<String>()
        var options: [PicklistOption] = []
        for raw in initialItems {
            let item = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !item.isEmpty && seen.insert(item.lowercased()).inserted {
                let idx = options.count
                options.append(
                    PicklistOption(
                        name: item,
                        colorHex: Self.shortcutsDefaultOptionPalette[idx % Self.shortcutsDefaultOptionPalette.count],
                        sortOrder: idx
                    )
                )
            }
        }
        let created = PicklistDefinition(name: cleanName, options: options)
        try savePicklist(created)
        return created
    }

    public func shortcutsDeleteList(id: UUID) throws {
        guard isPicklistMutableInShortcuts(id) else {
            CurioPrivacyPolicy.shared.recordShortcutsActivity(
                actionName: "Delete List",
                targetLabel: "Restricted Shared List",
                status: "Blocked (Collection Policy)"
            )
            return
        }
        try deletePicklist(id)
    }

    @discardableResult
    public func shortcutsAddOrFindListItem(
        in listID: UUID,
        itemName: String,
        colorHex: String? = nil
    ) throws -> (list: PicklistDefinition, item: PicklistOption, wasCreated: Bool) {
        guard isPicklistMutableInShortcuts(listID) else {
            throw CurioSecurityError.vaultLocked
        }
        guard var list = picklists.first(where: { $0.id == listID }) else {
            throw CurioShortcutsActionError.listNotFound
        }
        let cleanItem = itemName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanItem.isEmpty else {
            throw CurioShortcutsActionError.emptyListItemName
        }

        if let existing = list.options.first(where: { $0.name.caseInsensitiveCompare(cleanItem) == .orderedSame }) {
            return (list, existing, false)
        }

        let idx = list.options.count
        let resolvedHex: String = {
            if let raw = colorHex?.trimmingCharacters(in: .whitespacesAndNewlines),
               raw.range(of: "^#?[0-9A-Fa-f]{6}$", options: .regularExpression) != nil {
                return raw.hasPrefix("#") ? raw.uppercased() : "#\(raw.uppercased())"
            }
            return Self.shortcutsDefaultOptionPalette[idx % Self.shortcutsDefaultOptionPalette.count]
        }()

        let newOpt = PicklistOption(name: cleanItem, colorHex: resolvedHex, sortOrder: idx)
        list.options.append(newOpt)
        try savePicklist(list)
        return (list, newOpt, true)
    }

    @discardableResult
    public func shortcutsDeleteListItem(in listID: UUID, itemID: UUID? = nil, itemName: String? = nil) throws -> PicklistDefinition {
        guard isPicklistMutableInShortcuts(listID) else {
            throw CurioSecurityError.vaultLocked
        }
        guard var list = picklists.first(where: { $0.id == listID }) else {
            throw CurioShortcutsActionError.listNotFound
        }
        let beforeCount = list.options.count
        if let itemID {
            list.options.removeAll { $0.id == itemID }
        }
        if list.options.count == beforeCount,
           let cleanName = itemName?.trimmingCharacters(in: .whitespacesAndNewlines),
           !cleanName.isEmpty {
            list.options.removeAll { $0.name.caseInsensitiveCompare(cleanName) == .orderedSame }
        }
        guard list.options.count < beforeCount else {
            throw CurioShortcutsActionError.listItemNotFound(itemName ?? "")
        }
        for idx in list.options.indices {
            list.options[idx].sortOrder = idx
        }
        try savePicklist(list)
        return list
    }

    // MARK: D. Strongly-Typed Field Value Extractors (`Get Values`)

    private func resolveNonSecretField(
        named rawName: String,
        in collectionID: UUID
    ) throws -> FieldDefinition {
        let clean = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else {
            throw CurioShortcutsActionError.emptyFieldName
        }
        let colFields = fieldsByCollection[collectionID] ?? []
        guard let matched = colFields.first(where: {
            $0.name.caseInsensitiveCompare(clean) == .orderedSame
                || $0.id.uuidString.caseInsensitiveCompare(clean) == .orderedSame
        }) else {
            throw CurioShortcutsActionError.fieldNotFound(clean)
        }
        if matched.kind == .secret || (matched.kind == .group && matched.configuration.groupItemKind == .secret) {
            throw CurioShortcutsActionError.fieldIsEncryptedSecret(matched.name)
        }
        return matched
    }

    private func hydratedShortcutsDocument(_ doc: DocumentRecord) -> DocumentRecord {
        if doc.values.isEmpty, let live = documentsByID[doc.id] {
            return live
        }
        return doc
    }

    private func evaluatedRawFieldValue(for field: FieldDefinition, on rawDoc: DocumentRecord) -> FieldValue {
        let doc = hydratedShortcutsDocument(rawDoc)
        if field.kind.isComputed {
            let ctx = shortcutsScopedFormulaContext(authorizedCollectionIDs: [doc.collectionID])
            return FormulaAndSummaryEngine.evaluateField(field, for: doc, in: ctx)
        }
        return doc.values[field.id] ?? .empty
    }

    public func shortcutsExtractDate(fieldNamed rawName: String, on doc: DocumentRecord) throws -> Date? {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed == "created" || trimmed == "created at" { return doc.createdAt }
        if trimmed == "updated" || trimmed == "updated at" { return doc.updatedAt }

        let field = try resolveNonSecretField(named: rawName, in: doc.collectionID)
        let val = evaluatedRawFieldValue(for: field, on: doc)
        if case .date(let dt) = val {
            return dt
        }
        let str = val.formatted(for: field).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !str.isEmpty else { return nil }
        return Self.parseFlexibleDate(str)
    }

    public func shortcutsExtractDouble(fieldNamed rawName: String, on doc: DocumentRecord) throws -> Double? {
        let field = try resolveNonSecretField(named: rawName, in: doc.collectionID)
        let val = evaluatedRawFieldValue(for: field, on: doc)
        if let num = val.numericValue, num.isFinite {
            return num
        }
        let cleaned = val.formatted(for: field)
            .replacingOccurrences(of: "[^0-9.\\-+]", with: "", options: .regularExpression)
        if let parsed = Double(cleaned), parsed.isFinite {
            return parsed
        }
        return nil
    }

    public func shortcutsExtractInt(fieldNamed rawName: String, on doc: DocumentRecord) throws -> Int? {
        guard let dbl = try shortcutsExtractDouble(fieldNamed: rawName, on: doc) else { return nil }
        return FieldValue.clampedInt(dbl.rounded())
    }

    public func shortcutsExtractBool(fieldNamed rawName: String, on doc: DocumentRecord) throws -> Bool {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed == "pinned" || trimmed == "favorite" || trimmed == "is pinned" {
            return doc.isFavorite
        }
        let field = try resolveNonSecretField(named: rawName, in: doc.collectionID)
        let val = evaluatedRawFieldValue(for: field, on: doc)
        switch val {
        case .boolean(let b):
            return b
        case .integer(let i):
            return i != 0
        case .decimal(let d):
            return d != 0 && !d.isNaN
        default:
            let s = val.formatted(for: field).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return s == "true" || s == "yes" || s == "1" || s == "checked"
        }
    }

    public func shortcutsExtractDurationSeconds(fieldNamed rawName: String, on doc: DocumentRecord) throws -> Double? {
        let field = try resolveNonSecretField(named: rawName, in: doc.collectionID)
        let val = evaluatedRawFieldValue(for: field, on: doc)
        if case .timeInterval(let sec) = val, sec.isFinite {
            return sec
        }
        if let num = val.numericValue, num.isFinite {
            return num
        }
        let text = val.formatted(for: field).trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = text.split(separator: ":").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        if parts.count == 3 {
            return parts[0] * 3600 + parts[1] * 60 + parts[2]
        } else if parts.count == 2 {
            return parts[0] * 60 + parts[1]
        }
        return nil
    }

    public func shortcutsExtractLinkedDocuments(
        fieldNamed rawName: String,
        on rawDoc: DocumentRecord,
        authorizedCollectionIDs: Set<UUID> = []
    ) throws -> [DocumentRecord] {
        let doc = hydratedShortcutsDocument(rawDoc)
        let field = try resolveNonSecretField(named: rawName, in: doc.collectionID)
        let effectiveAuth = authorizedCollectionIDs.union([doc.collectionID])
        let scopedCtx = shortcutsScopedFormulaContext(authorizedCollectionIDs: effectiveAuth)
        let targets = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: scopedCtx)
        return targets.filter { target in
            guard let targetCol = collections.first(where: { $0.id == target.collectionID }) else { return false }
            return isCollectionAccessibleInShortcuts(targetCol, authorizedCollectionIDs: effectiveAuth)
        }
    }

    public func shortcutsExtractGroupOrTagItems(fieldNamed rawName: String, on doc: DocumentRecord) throws -> [String] {
        let field = try resolveNonSecretField(named: rawName, in: doc.collectionID)
        if field.kind == .documentReference || field.kind == .documents || field.kind == .inverseRelationship
            || (field.kind == .group && field.configuration.groupItemKind == .documentReference) {
            let linked = try shortcutsExtractLinkedDocuments(fieldNamed: rawName, on: doc)
            return linked.map { target in
                let targetFields = fieldsByCollection[target.collectionID] ?? []
                return target.primaryTitle(fields: targetFields)
            }
        }

        let val = evaluatedRawFieldValue(for: field, on: doc)
        switch val {
        case .multiSelect(let tags):
            return tags
        case .select(let single):
            return single.isEmpty ? [] : [single]
        case .group(let items):
            var itemField = field
            itemField.kind = field.configuration.groupItemKind ?? .text
            return items
                .filter { !$0.isEmpty }
                .map { $0.scrubbedForPlaintextExport.formatted(for: itemField) }
                .filter { !$0.isEmpty }
        default:
            let formatted = val.scrubbedForPlaintextExport.formatted(for: field)
            return formatted.isEmpty ? [] : Self.splitDelimitedTokens(formatted)
        }
    }

    public func shortcutsExtractImageData(
        fieldNamed rawName: String?,
        on rawDoc: DocumentRecord,
        preferOriginal: Bool = true
    ) throws -> (data: Data, filename: String, fileExtension: String)? {
        let doc = hydratedShortcutsDocument(rawDoc)
        guard let col = collections.first(where: { $0.id == doc.collectionID }),
              shortcutsIsCollectionUnlocked(col) else {
            throw CurioSecurityError.vaultLocked
        }
        let colFields = fieldsByCollection[col.id] ?? []
        let cleanName = rawName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        let resolvedRef: MediaReference?
        if cleanName.isEmpty {
            resolvedRef = doc.coverMedia(fields: colFields)
        } else {
            let field = try resolveNonSecretField(named: cleanName, in: col.id)
            switch doc.values[field.id] {
            case .media(let ref):
                resolvedRef = ref
            case .group(let items):
                resolvedRef = items.compactMap { item -> MediaReference? in
                    if case .media(let ref) = item { return ref }
                    return nil
                }.first
            default:
                resolvedRef = nil
            }
        }

        guard let ref = resolvedRef else { return nil }
        let decKey = col.isLocked ? vaultKeyManager.unlockedSymmetricKey : nil
        let bytes = try mediaVault.loadImageData(
            for: ref,
            preferOriginal: preferOriginal,
            isLockedDomain: col.isLocked,
            decryptionKey: decKey
        )
        let ext = ref.fileExtension.isEmpty ? "jpg" : ref.fileExtension
        let fname = ref.originalFilename.isEmpty ? "\(doc.shortID).\(ext)" : ref.originalFilename
        return (bytes, fname, ext)
    }

    public func shortcutsExtractAddressFieldAndValue(
        fieldID: UUID? = nil,
        fieldNamed rawName: String? = nil,
        on rawDoc: DocumentRecord
    ) throws -> (field: FieldDefinition, address: AddressFieldValue)? {
        let doc = hydratedShortcutsDocument(rawDoc)
        let colFields = fieldsByCollection[doc.collectionID] ?? []
        let targetField: FieldDefinition
        if let fieldID,
           let byID = colFields.first(where: { $0.id == fieldID && $0.kind != .secret }) {
            targetField = byID
        } else {
            let cleanName = rawName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if cleanName.isEmpty {
                guard let firstAddr = colFields.first(where: { $0.kind == .address }) else {
                    return nil
                }
                targetField = firstAddr
            } else {
                targetField = try resolveNonSecretField(named: cleanName, in: doc.collectionID)
            }
        }
        let addr = AddressFieldValue.from(doc.values[targetField.id])
        return addr.isEmpty ? nil : (targetField, addr)
    }

    public func shortcutsExtractAddress(
        fieldNamed rawName: String?,
        on rawDoc: DocumentRecord
    ) throws -> AddressFieldValue? {
        try shortcutsExtractAddressFieldAndValue(fieldNamed: rawName, on: rawDoc)?.address
    }

    // MARK: E. Rich Field & Dictionary Value Updaters (`Update Values`)

    @discardableResult
    public func shortcutsSetSingleFieldValue(
        docID: UUID,
        fieldName: String,
        rawValue: String
    ) throws -> DocumentRecord {
        guard let doc = documentsByID[docID] else {
            throw CurioShortcutsActionError.documentNotFound(docID.uuidString)
        }
        let field = try resolveNonSecretField(named: fieldName, in: doc.collectionID)
        if field.kind.isComputed {
            throw CurioShortcutsActionError.fieldIsReadOnlyComputed(field.name)
        }
        return try updateDocumentWithNamedFields(
            id: docID,
            namedFields: [field.name: rawValue],
            isPinned: nil,
            allowSecretFields: false
        )
    }

    @discardableResult
    public func shortcutsUpdateDocumentWithDictionaryJSON(
        docID: UUID,
        jsonData: Data
    ) throws -> DocumentRecord {
        guard var doc = documentsByID[docID],
              let col = collections.first(where: { $0.id == doc.collectionID }),
              shortcutsIsCollectionUnlocked(col) else {
            throw CurioSecurityError.vaultLocked
        }
        let rawTop = try? JSONSerialization.jsonObject(with: jsonData)
        let envelopeDict: [String: Any]
        if let dict = rawTop as? [String: Any] {
            envelopeDict = dict
        } else if let arr = rawTop as? [[String: Any]], let first = arr.first {
            envelopeDict = first
        } else {
            throw CurioShortcutsActionError.invalidDictionaryPayload
        }

        // Unwrap `encodeJSONRecordsData` record envelopes (`{"id":..., "isPinned":..., "fields": {...}}`) cleanly (`CURIO-052`)
        var jsonObj: [String: Any] = [:]
        if let nestedFields = envelopeDict["fields"] as? [String: Any] {
            if let pinned = (envelopeDict["isPinned"] as? Bool) ?? (envelopeDict["pinned"] as? Bool) {
                doc.isFavorite = pinned
            }
            let envelopeReserved = Set(["id", "shortid", "collectionid", "collection", "createdat", "updatedat", "fields", "ispinned", "pinned"])
            for (k, v) in envelopeDict where !envelopeReserved.contains(k.lowercased()) {
                jsonObj[k] = v
            }
            for (k, v) in nestedFields {
                jsonObj[k] = v
            }
        } else {
            jsonObj = envelopeDict
        }

        let colFields = fieldsByCollection[col.id] ?? []
        var editedFieldIDs: Set<UUID> = []

        for (rawKey, anyVal) in jsonObj {
            let trimmedKey = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedKey.caseInsensitiveCompare("pinned") == .orderedSame
                || trimmedKey.caseInsensitiveCompare("isPinned") == .orderedSame {
                if let boolVal = anyVal as? Bool {
                    doc.isFavorite = boolVal
                }
                continue
            }

            guard let field = colFields.first(where: {
                $0.name.caseInsensitiveCompare(trimmedKey) == .orderedSame
                    || $0.id.uuidString.caseInsensitiveCompare(trimmedKey) == .orderedSame
            }), !field.kind.isComputed else { continue }

            // Strictly ignore `.secret` fields from external dictionary automation
            if field.kind == .secret || (field.kind == .group && field.configuration.groupItemKind == .secret) {
                continue
            }

            if anyVal is NSNull {
                doc.values.removeValue(forKey: field.id)
                editedFieldIDs.insert(field.id)
                continue
            }

            // Preserve structured nested `.address` JSON dictionaries without NextSTEP plist description corruption (`CURIO-052`)
            if field.kind == .address,
               let addrDict = anyVal as? [String: Any],
               let addrJSONData = try? JSONSerialization.data(withJSONObject: addrDict) {
                if let decodedAddr = try? JSONDecoder().decode(AddressFieldValue.self, from: addrJSONData) {
                    doc.values[field.id] = decodedAddr.isEmpty ? .empty : .address(decodedAddr)
                } else if let jsonStr = String(data: addrJSONData, encoding: .utf8) {
                    doc.values[field.id] = parseExternalFieldInput(jsonStr, for: field)
                }
                editedFieldIDs.insert(field.id)
                continue
            }

            // Native JSON array handling for `.multiSelect`, `.group`, and `.documents`
            if let arr = anyVal as? [Any] {
                let stringItems: [String] = arr.compactMap { item in
                    if let itemDict = item as? [String: Any],
                       let itemData = try? JSONSerialization.data(withJSONObject: itemDict),
                       let itemJSON = String(data: itemData, encoding: .utf8) {
                        return itemJSON.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                    let s = SpreadsheetBridgeCodec.stringifyJSONValue(item).trimmingCharacters(in: .whitespacesAndNewlines)
                    return s.isEmpty ? nil : s
                }

                switch field.kind {
                case .multiSelect:
                    doc.values[field.id] = stringItems.isEmpty ? .empty : .multiSelect(stringItems)
                    editedFieldIDs.insert(field.id)
                    continue
                case .group:
                    var slotField = field
                    slotField.kind = field.configuration.groupItemKind ?? .text
                    let parsedItems = stringItems.map { parseExternalFieldInput($0, for: slotField) }.filter { !$0.isEmpty }
                    doc.values[field.id] = parsedItems.isEmpty ? .empty : .group(parsedItems)
                    editedFieldIDs.insert(field.id)
                    continue
                case .documents:
                    let joined = stringItems.joined(separator: "; ")
                    doc.values[field.id] = parseExternalFieldInput(joined, for: field)
                    editedFieldIDs.insert(field.id)
                    continue
                default:
                    break
                }
            }

            let stringified: String
            if let nestedObj = anyVal as? [String: Any],
               let objData = try? JSONSerialization.data(withJSONObject: nestedObj),
               let objJSON = String(data: objData, encoding: .utf8) {
                stringified = objJSON
            } else {
                stringified = SpreadsheetBridgeCodec.stringifyJSONValue(anyVal)
            }
            if stringified.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                doc.values.removeValue(forKey: field.id)
            } else {
                doc.values[field.id] = parseExternalFieldInput(stringified, for: field)
            }
            editedFieldIDs.insert(field.id)
        }

        doc.updatedAt = Date()
        var updated = try upsertDocument(doc, editedFieldIDs: editedFieldIDs)
        if ingestPendingInlineDataImages(in: col.id, scheduleSync: false) > 0,
           let refreshed = documentsByID[updated.id] {
            updated = refreshed
        }
        scheduleBackgroundRemoteImageHydrationIfOnline(in: col.id)
        return updated
    }

    @discardableResult
    public func shortcutsAttachImageToDocument(
        docID: UUID,
        fieldName: String?,
        imageData: Data,
        filename: String
    ) throws -> DocumentRecord {
        guard let doc = documentsByID[docID],
              let col = collections.first(where: { $0.id == doc.collectionID }),
              shortcutsIsCollectionUnlocked(col) else {
            throw CurioSecurityError.vaultLocked
        }
        let cleanField = fieldName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let targetFieldID: UUID?
        if cleanField.isEmpty {
            targetFieldID = nil
        } else {
            let matched = try resolveNonSecretField(named: cleanField, in: col.id)
            targetFieldID = matched.id
        }
        try attachImageData(imageData, filename: filename, to: docID, fieldID: targetFieldID)
        return documentsByID[docID] ?? doc
    }

    @discardableResult
    public func shortcutsAppendItemToField(
        docID: UUID,
        fieldName: String,
        itemText: String
    ) throws -> DocumentRecord {
        guard var doc = documentsByID[docID],
              let col = collections.first(where: { $0.id == doc.collectionID }),
              shortcutsIsCollectionUnlocked(col) else {
            throw CurioSecurityError.vaultLocked
        }
        let field = try resolveNonSecretField(named: fieldName, in: col.id)
        let cleanItem = itemText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanItem.isEmpty else { return doc }

        switch field.kind {
        case .multiSelect:
            var existing: [String] = []
            if case .multiSelect(let arr) = doc.values[field.id] {
                existing = arr
            }
            if !existing.contains(where: { $0.caseInsensitiveCompare(cleanItem) == .orderedSame }) {
                existing.append(cleanItem)
            }
            doc.values[field.id] = .multiSelect(existing)

        case .group:
            var slotField = field
            slotField.kind = field.configuration.groupItemKind ?? .text
            let parsed = parseExternalFieldInput(cleanItem, for: slotField)
            guard !parsed.isEmpty else { return doc }
            var items: [FieldValue] = []
            if case .group(let existing) = doc.values[field.id] {
                items = existing
            }
            items.append(parsed)
            doc.values[field.id] = .group(items)

        case .documents:
            var ids: [UUID] = []
            if case .documentRefs(let existing) = doc.values[field.id] {
                ids = existing
            }
            if case .documentRefs(let parsedIDs) = parseExternalFieldInput(cleanItem, for: field) {
                for id in parsedIDs where !ids.contains(id) {
                    ids.append(id)
                }
            } else if case .documentRef(let singleID) = parseExternalFieldInput(cleanItem, for: field), !ids.contains(singleID) {
                ids.append(singleID)
            }
            doc.values[field.id] = ids.isEmpty ? .empty : .documentRefs(ids)

        case .multilineText, .text:
            let prev = doc.values[field.id]?.stringValue ?? ""
            doc.values[field.id] = .text(prev.isEmpty ? cleanItem : "\(prev)\n\(cleanItem)")

        default:
            return try shortcutsSetSingleFieldValue(docID: docID, fieldName: fieldName, rawValue: cleanItem)
        }

        doc.updatedAt = Date()
        var updated = try upsertDocument(doc, editedFieldIDs: [field.id])
        if ingestPendingInlineDataImages(in: col.id, scheduleSync: false) > 0,
           let refreshed = documentsByID[updated.id] {
            updated = refreshed
        }
        scheduleBackgroundRemoteImageHydrationIfOnline(in: col.id)
        return updated
    }

    // MARK: F. Flexible Parsing Utilities

    public nonisolated static func splitDelimitedTokens(_ raw: String) -> [String] {
        let separatorSet = CharacterSet(charactersIn: ",;\n")
        var seen = Set<String>()
        var out: [String] = []
        for token in raw.components(separatedBy: separatorSet) {
            let clean = token.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty && seen.insert(clean.lowercased()).inserted {
                out.append(clean)
            }
        }
        return out
    }

    private static func parseFlexibleDate(_ raw: String) -> Date? {
        let isoFull = ISO8601DateFormatter()
        isoFull.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let dt = isoFull.date(from: raw) { return dt }

        let isoBasic = ISO8601DateFormatter()
        if let dt = isoBasic.date(from: raw) { return dt }

        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        for fmt in ["yyyy-MM-dd", "yyyy-MM-dd HH:mm:ss", "MMM d, yyyy", "MMMM d, yyyy", "MM/dd/yyyy"] {
            df.dateFormat = fmt
            if let dt = df.date(from: raw) { return dt }
        }
        return nil
    }
}
