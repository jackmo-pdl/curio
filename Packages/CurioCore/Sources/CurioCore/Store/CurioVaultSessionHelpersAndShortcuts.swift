import CryptoKit
import Foundation

extension CurioVaultSessionStore {
    // MARK: - 12. `CurioShortcutsHostStore` Conformance (Scoped Biometric Auth & Blind-Alias Safe)

    public func shortcutsCollections() -> [CollectionSchema] {
        collections
    }

    public func shortcutsFields(for collectionID: UUID) -> [FieldDefinition] {
        fieldsByCollection[collectionID] ?? []
    }

    public func shortcutsDocuments(in collectionID: UUID) -> [DocumentRecord] {
        documents(in: collectionID)
    }

    public func shortcutsFormulaContext() -> FormulaEvaluationContext {
        shortcutsScopedFormulaContext()
    }

    public var hasEphemeralShortcutsAppUnlock: Bool {
        ephemeralShortcutsAppUnlocked
    }

    public var shortcutsIsAppLocked: Bool {
        isAppLocked && !ephemeralShortcutsAppUnlocked
    }

    public func shortcutsUnlockAppForAction(
        actionName: String,
        persistForegroundUnlock: Bool = false,
        policy: CurioPrivacyPolicy = .shared
    ) async throws {
        guard policy.allowAppleShortcutsAccess else {
            policy.recordShortcutsActivity(
                actionName: actionName,
                targetLabel: "Curio App Lock",
                status: "Blocked (Shortcuts Disabled)"
            )
            throw CurioSecurityError.externalAccessDisabled("Apple Shortcuts & Siri")
        }
        guard shortcutsIsAppLocked else { return }
        let ok = await (hostDelegate?.vaultSessionRequestAuthenticateBiometrics(
            reason: "Allow Apple Shortcuts to access locked Curio (\(actionName))"
        ) ?? false)
        guard ok else {
            policy.recordShortcutsActivity(
                actionName: actionName,
                targetLabel: "Curio App Lock",
                status: "Blocked (App Lock Biometrics Cancelled)"
            )
            throw CurioSecurityError.authenticationCancelled
        }
        if persistForegroundUnlock {
            isAppLocked = false
        }
        ephemeralShortcutsAppUnlocked = true
        scheduleEphemeralShortcutsCleanupIfNeeded()
        policy.recordShortcutsActivity(
            actionName: actionName,
            targetLabel: "Curio App Lock",
            status: "Verified via App Lock Biometrics"
        )
    }

    public func shortcutsUnlockAppForAction(
        actionName: String,
        persistForegroundUnlock: Bool
    ) async throws {
        try await shortcutsUnlockAppForAction(
            actionName: actionName,
            persistForegroundUnlock: persistForegroundUnlock,
            policy: .shared
        )
    }

    public func shortcutsIsCollectionUnlocked(_ collection: CollectionSchema) -> Bool {
        guard !shortcutsIsAppLocked else { return false }
        return isCollectionUnlocked(collection)
    }

    public func shortcutsAuthenticateBiometrics(reason: String) async -> Bool {
        if vaultKeyManager.isRAMOnlyPassphraseMode && !vaultKeyManager.isVaultKeyAvailable {
            return false
        }
        guard let delegate = hostDelegate else { return false }
        return await delegate.vaultSessionRequestAuthenticateBiometrics(reason: reason)
    }

    private func completeVerifiedBiometricShortcutsUnlock(
        for collection: CollectionSchema,
        wasUnlockedBefore: Bool,
        hadVaultKeyBefore: Bool
    ) -> Bool {
        if collection.isLocked {
            guard !vaultKeyManager.isRAMOnlyPassphraseMode || vaultKeyManager.isVaultKeyAvailable else {
                return false
            }
            guard (try? vaultKeyManager.resolveOrCreateActiveKey()) != nil else {
                return false
            }
            unlockedCollectionIDs.insert(collection.id)
            try? reloadFromDatabase()
        }
        registerEphemeralShortcutsAuthorization(
            collectionID: collection.id,
            unlockedEphemerally: collection.isLocked && !wasUnlockedBefore,
            loadedVaultKeyEphemerally: collection.isLocked && !hadVaultKeyBefore
        )
        return true
    }

    /// Scopes biometric Shortcut authentication strictly to the requested `collection.id` (never unlocking sibling locked vaults!).
    public func shortcutsAuthenticateBiometrics(for collection: CollectionSchema, reason: String) async -> Bool {
        if collection.isLocked && vaultKeyManager.isRAMOnlyPassphraseMode && !vaultKeyManager.isVaultKeyAvailable {
            return false
        }
        guard let delegate = hostDelegate else { return false }
        let wasUnlockedBefore = unlockedCollectionIDs.contains(collection.id)
        let hadVaultKeyBefore = vaultKeyManager.isVaultKeyAvailable
        let ok = await delegate.vaultSessionRequestAuthenticateBiometrics(reason: reason)
        guard ok else { return false }
        return completeVerifiedBiometricShortcutsUnlock(
            for: collection,
            wasUnlockedBefore: wasUnlockedBefore,
            hadVaultKeyBefore: hadVaultKeyBefore
        )
    }

    /// Concrete override enforcing full-app lock and blind alias redaction whenever `collection` is currently locked (`CURIO-009`).
    public func authorizeShortcutsAccess(
        to collection: CollectionSchema,
        actionName: String,
        policy: CurioPrivacyPolicy = .shared
    ) async throws {
        let mustRedactTitle = policy.useBlindShortcutAliases
            || shortcutsIsAppLocked
            || (collection.effectiveShortcutsPolicy == .requireBiometrics && !isCollectionUnlocked(collection))
            || !isCollectionUnlocked(collection)
        let label = collection.shortcutsDisplayTitle(useBlindAlias: mustRedactTitle)

        guard policy.allowAppleShortcutsAccess else {
            policy.recordShortcutsActivity(
                actionName: actionName,
                targetLabel: label,
                status: "Blocked (Shortcuts Disabled)"
            )
            throw CurioSecurityError.externalAccessDisabled("Apple Shortcuts & Siri")
        }

        let requiredAppUnlock = shortcutsIsAppLocked
        if requiredAppUnlock {
            try await shortcutsUnlockAppForAction(
                actionName: actionName,
                persistForegroundUnlock: false,
                policy: policy
            )
        }

        let resolvedLabel = collection.shortcutsDisplayTitle(
            useBlindAlias: policy.useBlindShortcutAliases || !isCollectionUnlocked(collection)
        )

        switch collection.effectiveShortcutsPolicy {
        case .disabled:
            policy.recordShortcutsActivity(
                actionName: actionName,
                targetLabel: resolvedLabel,
                status: "Blocked (Hidden from Shortcuts)"
            )
            throw CurioSecurityError.externalAccessDisabled("Hidden Collection (\(collection.shortcutsAliasCode))")

        case .requireBiometrics:
            let ok: Bool
            if ephemeralShortcutsAppUnlocked {
                let wasUnlockedBefore = unlockedCollectionIDs.contains(collection.id)
                let hadVaultKeyBefore = vaultKeyManager.isVaultKeyAvailable
                ok = completeVerifiedBiometricShortcutsUnlock(
                    for: collection,
                    wasUnlockedBefore: wasUnlockedBefore,
                    hadVaultKeyBefore: hadVaultKeyBefore
                )
            } else {
                ok = await shortcutsAuthenticateBiometrics(
                    for: collection,
                    reason: "Allow Apple Shortcuts to access \(resolvedLabel)"
                )
            }
            guard ok else {
                policy.recordShortcutsActivity(
                    actionName: actionName,
                    targetLabel: resolvedLabel,
                    status: "Blocked (Biometrics Cancelled)"
                )
                throw CurioSecurityError.authenticationCancelled
            }
            policy.recordShortcutsActivity(
                actionName: actionName,
                targetLabel: resolvedLabel,
                status: "Verified via Biometrics"
            )

        case .allowed:
            guard shortcutsIsCollectionUnlocked(collection) else {
                policy.recordShortcutsActivity(
                    actionName: actionName,
                    targetLabel: resolvedLabel,
                    status: "Blocked (Collection Locked)"
                )
                throw CurioSecurityError.vaultLocked
            }
            policy.recordShortcutsActivity(
                actionName: actionName,
                targetLabel: resolvedLabel,
                status: "Allowed"
            )
        }
    }

    @discardableResult
    public func shortcutsCreateDocument(
        in collectionID: UUID,
        primaryTitle: String?,
        namedFields: [String: String],
        isPinned: Bool
    ) throws -> DocumentRecord {
        guard !shortcutsIsAppLocked else {
            throw CurioSecurityError.vaultLocked
        }
        return try createDocumentWithNamedFields(
            in: collectionID,
            primaryTitle: primaryTitle,
            namedFields: namedFields,
            isPinned: isPinned,
            allowSecretFields: false
        )
    }

    @discardableResult
    public func shortcutsAutoFillDocument(
        in collectionID: UUID,
        query: String
    ) async throws -> DocumentRecord {
        guard let col = collections.first(where: { $0.id == collectionID }),
              shortcutsIsCollectionUnlocked(col) else {
            throw CurioSecurityError.vaultLocked
        }
        let currentCount = totalDocumentCount(in: collectionID)
        if let delegate = hostDelegate, !delegate.vaultSessionCanInsertDocuments(currentCountInCollection: currentCount, adding: 1) {
            delegate.vaultSessionDidHitFreeTierLimit()
            throw CurioShortcutsActionError.freeTierDocumentLimitReached(100)
        }

        let hits = try await catalogService.search(
            query: query,
            category: col.catalogCategory,
            customConfig: col.customCatalogConfig
        )
        guard let best = hits.first else {
            throw CurioShortcutsActionError.catalogNoMatchFound(query)
        }

        let encKey: SymmetricKey?
        if col.isLocked {
            encKey = try vaultKeyManager.resolveOrCreateActiveKey()
        } else {
            encKey = nil
        }
        let downloadedCover = await catalogService.resolveAndIngestArtwork(
            for: best,
            category: col.catalogCategory,
            into: mediaVault,
            encryptionKey: encKey
        )

        var colFields = fieldsByCollection[col.id] ?? []
        if (best.artworkURL != nil || downloadedCover != nil),
           !colFields.contains(where: { $0.isCoverImage || $0.kind == .image }) {
            let coverField = FieldDefinition(
                collectionID: col.id,
                name: "Cover",
                kind: .image,
                sortOrder: colFields.count,
                isCoverImage: true,
                showInTable: false
            )
            try saveField(coverField, scheduleSync: false)
            colFields = fieldsByCollection[col.id] ?? []
        }

        let mapped = CatalogService.applyCatalogItem(best, coverMedia: downloadedCover, to: colFields)
        let doc = DocumentRecord(collectionID: col.id, values: mapped)
        return try upsertDocument(doc, editedFieldIDs: Set(mapped.keys))
    }

    @discardableResult
    public func shortcutsUpdateDocument(
        id: UUID,
        namedFields: [String: String],
        isPinned: Bool?
    ) throws -> DocumentRecord {
        guard !shortcutsIsAppLocked else {
            throw CurioSecurityError.vaultLocked
        }
        return try updateDocumentWithNamedFields(id: id, namedFields: namedFields, isPinned: isPinned, allowSecretFields: false)
    }

    public func shortcutsDeleteDocument(id: UUID) throws {
        guard let doc = documentsByID[id],
              let col = collections.first(where: { $0.id == doc.collectionID }),
              shortcutsIsCollectionUnlocked(col) else {
            throw CurioSecurityError.vaultLocked
        }
        try deleteDocuments(ids: [id])
    }

    @discardableResult
    public func createCollectionFromTemplate(
        _ blueprint: CollectionTemplateBlueprint,
        customName: String? = nil,
        iconName: String? = nil,
        showsIcon: Bool = true,
        accentHex: String? = nil,
        parentID: UUID? = nil,
        isLocked: Bool = false,
        localOnly: Bool = false,
        groupingMode: CollectionGroupingMode = .dividers,
        shortcutsPolicy: CollectionShortcutsPolicy = .allowed,
        itemSingularName: String? = nil,
        itemPluralName: String? = nil,
        browsingMode: CollectionBrowsingMode? = nil,
        galleryCardStyle: GalleryCardStyle? = nil,
        includeStarterDocuments: Bool = true,
        scheduleSync: Bool = true
    ) throws -> CollectionSchema {
        var (col, tplFields, tplDocs) = blueprint.makeSchema()
        if let customName, !customName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            col.name = customName.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let iconName { col.iconName = iconName }
        col.showsIcon = showsIcon
        if let accentHex { col.accentHex = accentHex }
        col.parentID = parentID
        col.isLocked = isLocked
        col.localOnly = localOnly
        col.groupingMode = groupingMode
        col.shortcutsPolicy = shortcutsPolicy
        let cleanedSingular = itemSingularName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cleanedPlural = itemPluralName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !cleanedSingular.isEmpty { col.itemSingularName = cleanedSingular }
        if !cleanedPlural.isEmpty { col.itemPluralName = cleanedPlural }
        if let browsingMode { col.browsingMode = browsingMode }
        if let galleryCardStyle { col.galleryCardStyle = galleryCardStyle }
        col.sortOrder = (collections.map(\.sortOrder).max() ?? -1) + 1
        if isLocked {
            _ = try vaultKeyManager.resolveOrCreateActiveKey()
            unlockedCollectionIDs.insert(col.id)
        }
        let archive = CurioWorkspaceArchive(
            collections: [col],
            picklists: [],
            fields: tplFields,
            savedViews: [],
            documents: includeStarterDocuments ? tplDocs : []
        )
        try database.bulkUpsertArchive(archive)
        try reloadFromDatabase()
        scheduleBackgroundRemoteImageHydrationIfOnline(in: col.id)
        if scheduleSync {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
        return col
    }

    @discardableResult
    public func createBlankCollection(
        name: String,
        subtitle: String = "",
        iconName: String = "folder",
        showsIcon: Bool = true,
        accentHex: String = "#0088FF",
        parentID: UUID? = nil,
        isLocked: Bool = false,
        localOnly: Bool = false,
        autoFillEnabled: Bool = false,
        catalogCategory: CatalogCategory = .generalWiki,
        groupingMode: CollectionGroupingMode = .dividers,
        shortcutsPolicy: CollectionShortcutsPolicy = .allowed,
        itemSingularName: String? = nil,
        itemPluralName: String? = nil,
        browsingMode: CollectionBrowsingMode = .list,
        galleryCardStyle: GalleryCardStyle = .framed,
        scheduleSync: Bool = true
    ) throws -> CollectionSchema {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedSingular = itemSingularName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedPlural = itemPluralName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let col = CollectionSchema(
            parentID: parentID,
            containerKind: .collection,
            name: cleaned.isEmpty ? "Untitled Collection" : cleaned,
            subtitle: subtitle,
            iconName: iconName,
            showsIcon: showsIcon,
            accentHex: accentHex,
            isLocked: isLocked,
            localOnly: localOnly,
            defaultLayout: browsingMode == .gallery ? .grid : .table,
            catalogCategory: catalogCategory,
            autoFillEnabled: autoFillEnabled,
            groupingMode: groupingMode,
            sortOrder: (collections.map(\.sortOrder).max() ?? -1) + 1,
            shortcutsPolicy: shortcutsPolicy,
            itemSingularName: (cleanedSingular?.isEmpty == false) ? cleanedSingular : nil,
            itemPluralName: (cleanedPlural?.isEmpty == false) ? cleanedPlural : nil,
            browsingMode: browsingMode,
            galleryCardStyle: galleryCardStyle
        )
        if isLocked {
            _ = try vaultKeyManager.resolveOrCreateActiveKey()
            unlockedCollectionIDs.insert(col.id)
        }
        let titleField = FieldDefinition(
            collectionID: col.id,
            name: "Title",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let archive = CurioWorkspaceArchive(
            collections: [col],
            picklists: [],
            fields: [titleField],
            savedViews: [],
            documents: []
        )
        try database.bulkUpsertArchive(archive)
        try reloadFromDatabase()
        scheduleBackgroundRemoteImageHydrationIfOnline(in: col.id)
        if scheduleSync {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
        return col
    }

    @discardableResult
    public func shortcutsCreateCollection(
        name: String,
        templateID: String?
    ) throws -> CollectionSchema {
        guard !shortcutsIsAppLocked else {
            throw CurioSecurityError.vaultLocked
        }
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = cleaned.isEmpty ? "New Collection" : cleaned

        if let templateID,
           !templateID.isEmpty,
           templateID.lowercased() != "blank" {
            let allTemplates = BuiltInTemplates.all.contains(where: { $0.id == BuiltInTemplates.notesTemplate.id })
                ? BuiltInTemplates.all
                : (BuiltInTemplates.all + [BuiltInTemplates.notesTemplate])
            if let tpl = allTemplates.first(where: {
                $0.id.caseInsensitiveCompare(templateID) == .orderedSame
                    || $0.name.caseInsensitiveCompare(templateID) == .orderedSame
            }) {
                return try createCollectionFromTemplate(tpl, customName: resolvedName)
            }
        }

        return try createBlankCollection(name: resolvedName)
    }

    public func shortcutsOpenCollection(id: UUID, openCharts: Bool) {
        hostDelegate?.vaultSessionNavigateToCollection(id, openCharts: openCharts)
    }

    public func shortcutsOpenDocument(id: UUID) {
        hostDelegate?.vaultSessionNavigateToDocument(id)
    }

    public func shortcutsExportSpreadsheet(
        collectionID: UUID,
        format: SpreadsheetExportFormat
    ) throws -> (filename: String, mimeType: String, content: String) {
        guard let col = collections.first(where: { $0.id == collectionID }),
              shortcutsIsCollectionUnlocked(col) else {
            throw CurioSecurityError.vaultLocked
        }
        let colFields = fieldsByCollection[col.id] ?? []
        let docs = documents(in: col.id)
        let scopedCtx = shortcutsScopedFormulaContext(authorizedCollectionIDs: [col.id])
        let exported = SpreadsheetBridgeCodec.exportTable(
            collection: col,
            fields: colFields,
            documents: docs,
            context: scopedCtx,
            format: format,
            includeShortID: true,
            neutralizeFormulas: true
        )
        let safeName = Self.sanitizedExportFilenameBase(col.name, fallback: "Collection-\(col.shortcutsAliasCode)")
        return ("\(safeName).\(format.fileExtension)", format.mimeType, exported)
    }

    @discardableResult
    public func shortcutsUpsertSpreadsheet(
        data: Data,
        into collectionID: UUID,
        addNewColumns: Bool
    ) throws -> SpreadsheetUpsertPlan {
        guard let col = collections.first(where: { $0.id == collectionID }),
              shortcutsIsCollectionUnlocked(col) else {
            throw CurioSecurityError.vaultLocked
        }
        let inferredCap: Int? = {
            guard let delegate = hostDelegate else { return nil }
            return delegate.vaultSessionCanInsertDocuments(currentCountInCollection: 100, adding: 1) ? nil : 100
        }()
        return try upsertSpreadsheetData(
            data,
            into: collectionID,
            addNewColumns: addNewColumns,
            freeTierCapPerCollection: inferredCap
        )
    }

    // MARK: - 13. Shared Cross-Platform Schema, Filter, Sort, Move & Quick Recipe Helpers

    public func groupedFieldCards(
        for collectionID: UUID,
        includeHidden: Bool = false,
        editableOnly: Bool = false,
        evaluatingVisibilityFor document: DocumentRecord? = nil,
        context: FormulaEvaluationContext? = nil
    ) -> [[FieldDefinition]] {
        let collectionFields = fieldsByCollection[collectionID] ?? []
        let isWebClipsCol = (collectionID == WebClipCollectionSpec.collectionID)
            || (collections.first(where: { $0.id == collectionID })?.containerKind == .webClips)
        let allFields = collectionFields.filter { f in
            if editableOnly && f.kind.isComputed { return false }
            if editableOnly && isWebClipsCol && f.id == WebClipCollectionSpec.selectedTextFieldID { return false }
            if !includeHidden && f.configuration.isHiddenInDetail { return false }
            return true
        }
        guard !allFields.isEmpty else { return [] }

        let resolvedCtx = document != nil ? (context ?? formulaContext) : nil
        var groups: [[FieldDefinition]] = []
        var current: [FieldDefinition] = []

        for field in allFields {
            if !editableOnly,
               isWebClipsCol,
               field.id == WebClipCollectionSpec.selectedTextFieldID,
               let document {
                let rawQuote = document.values[field.id]?.stringValue.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if rawQuote.isEmpty {
                    if field.configuration.addDividerAfter && !current.isEmpty {
                        groups.append(current)
                        current = []
                    }
                    continue
                }
            }

            if let document, let resolvedCtx,
               !FormulaAndSummaryEngine.isFieldConditionallyVisible(
                   field,
                   on: document,
                   collectionFields: collectionFields,
                   context: resolvedCtx
               ) {
                if field.configuration.addDividerAfter && !current.isEmpty {
                    groups.append(current)
                    current = []
                }
                continue
            }

            if !editableOnly,
               let document,
               let resolvedCtx,
               !field.isPrimaryTitle,
               field.configuration.hideIfEmpty,
               isFieldValueEmpty(field, on: document, context: resolvedCtx) {
                if field.configuration.addDividerAfter && !current.isEmpty {
                    groups.append(current)
                    current = []
                }
                continue
            }

            if !editableOnly,
               field.kind.isComputed,
               let prev = current.last,
               !prev.kind.isComputed {
                groups.append(current)
                current = []
            }

            current.append(field)
            if field.configuration.addDividerAfter {
                groups.append(current)
                current = []
            }
        }

        if !current.isEmpty {
            groups.append(current)
        }
        return groups
    }

    public func incomingReferenceCandidates(
        for targetCollectionID: UUID
    ) -> [(collection: CollectionSchema, field: FieldDefinition)] {
        var results: [(collection: CollectionSchema, field: FieldDefinition)] = []
        for col in collections where isCollectionUnlocked(col) {
            let colFields = fieldsByCollection[col.id] ?? []
            for f in colFields where (f.kind == .documentReference || f.kind == .documents) {
                if f.configuration.targetCollectionID == targetCollectionID {
                    results.append((col, f))
                }
            }
        }
        return results
    }

    public func targetFieldsForRelationshipField(_ linkField: FieldDefinition) -> [FieldDefinition] {
        guard let targetColID = FormulaAndSummaryEngine.resolvedTargetCollectionID(for: linkField) else {
            return []
        }
        return fieldsByCollection[targetColID] ?? []
    }

    public func matchesFilter(
        _ rule: FilterRule,
        document: DocumentRecord,
        fields: [FieldDefinition],
        context: FormulaEvaluationContext? = nil
    ) -> Bool {
        let ctx = context ?? formulaContext
        guard let field = fields.first(where: { $0.id == rule.fieldID }) else { return true }
        let val = FormulaAndSummaryEngine.evaluateField(field, for: document, in: ctx)
        let str = displayString(for: field, on: document, context: ctx)
        let target = rule.operand.trimmingCharacters(in: .whitespacesAndNewlines)

        switch rule.op {
        case .isEmpty:
            return val.isEmpty && str.isEmpty
        case .isNotEmpty:
            return !val.isEmpty || !str.isEmpty
        case .isTrue:
            if case .boolean(true) = val { return true }
            return false
        case .isFalse:
            if case .boolean(true) = val { return false }
            return true
        case .contains:
            return str.localizedCaseInsensitiveContains(target)
        case .equals:
            if let ln = val.numericValue, let rn = Double(target) {
                return abs(ln - rn) < 1e-6
            }
            return str.caseInsensitiveCompare(target) == .orderedSame
        case .notEquals:
            if let ln = val.numericValue, let rn = Double(target) {
                return abs(ln - rn) >= 1e-6
            }
            return str.caseInsensitiveCompare(target) != .orderedSame
        case .greaterThan:
            if let ln = val.numericValue, let rn = Double(target) {
                return ln > rn
            }
            return str.localizedStandardCompare(target) == .orderedDescending
        case .lessThan:
            if let ln = val.numericValue, let rn = Double(target) {
                return ln < rn
            }
            return str.localizedStandardCompare(target) == .orderedAscending
        }
    }

    public func compareDocuments(
        _ lhs: DocumentRecord,
        _ rhs: DocumentRecord,
        by field: FieldDefinition,
        context: FormulaEvaluationContext? = nil
    ) -> ComparisonResult {
        let ctx = context ?? formulaContext
        let lv = FormulaAndSummaryEngine.evaluateField(field, for: lhs, in: ctx)
        let rv = FormulaAndSummaryEngine.evaluateField(field, for: rhs, in: ctx)
        if let ln = lv.numericValue, let rn = rv.numericValue, ln.isFinite, rn.isFinite {
            if ln < rn { return .orderedAscending }
            if ln > rn { return .orderedDescending }
            return .orderedSame
        }
        if case .date(let ld) = lv, case .date(let rd) = rv {
            if ld < rd { return .orderedAscending }
            if ld > rd { return .orderedDescending }
            return .orderedSame
        }
        let ls = displayString(for: field, on: lhs, context: ctx)
        let rs = displayString(for: field, on: rhs, context: ctx)
        return ls.localizedStandardCompare(rs)
    }

    /// Schwartzian-transform document sort: evaluates `field` once per document (`O(N)`)
    /// instead of `2 * O(N log N)` times during comparison, preserving exact `compareDocuments` order.
    public func sortedDocuments(
        _ documents: [DocumentRecord],
        by field: FieldDefinition,
        ascending: Bool,
        context: FormulaEvaluationContext? = nil
    ) -> [DocumentRecord] {
        guard documents.count > 1 else { return documents }
        let ctx = context ?? formulaContext
        struct SortEntry {
            let doc: DocumentRecord
            let numeric: Double?
            let date: Date?
            var displayText: String
        }
        var entries: [SortEntry] = []
        entries.reserveCapacity(documents.count)
        var allNumeric = true
        var allDates = true
        for doc in documents {
            let val = FormulaAndSummaryEngine.evaluateField(field, for: doc, in: ctx)
            let num: Double?
            if let raw = val.numericValue, raw.isFinite {
                num = raw
            } else {
                num = nil
                allNumeric = false
            }
            let date: Date?
            if case .date(let d) = val {
                date = d
            } else {
                date = nil
                allDates = false
            }
            entries.append(SortEntry(doc: doc, numeric: num, date: date, displayText: ""))
        }
        if !allNumeric && !allDates {
            for idx in entries.indices {
                entries[idx].displayText = displayString(for: field, on: entries[idx].doc, context: ctx)
            }
        }
        entries.sort { lhs, rhs in
            let cmp: ComparisonResult
            if let ln = lhs.numeric, let rn = rhs.numeric {
                if ln < rn { cmp = .orderedAscending }
                else if ln > rn { cmp = .orderedDescending }
                else { cmp = .orderedSame }
            } else if let ld = lhs.date, let rd = rhs.date {
                if ld < rd { cmp = .orderedAscending }
                else if ld > rd { cmp = .orderedDescending }
                else { cmp = .orderedSame }
            } else {
                cmp = lhs.displayText.localizedStandardCompare(rhs.displayText)
            }
            return ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
        }
        return entries.map(\.doc)
    }

    @discardableResult
    public func importCSVDataAsCollection(
        _ data: Data,
        suggestedName: String,
        freeTierCapPerCollection: Int? = nil,
        scheduleSync: Bool = true
    ) throws -> (collection: CollectionSchema, didCapRows: Bool) {
        let parsed = try CSVAndJSONCodec.importCSVAsNewCollection(data: data, suggestedName: suggestedName)
        var col = parsed.collection
        col.sortOrder = (collections.map(\.sortOrder).max() ?? -1) + 1

        let cappedDocs: [DocumentRecord]
        let didCap: Bool
        if let cap = freeTierCapPerCollection, parsed.documents.count > cap {
            cappedDocs = Array(parsed.documents.prefix(cap))
            didCap = true
        } else {
            cappedDocs = parsed.documents
            didCap = false
        }

        let archive = CurioWorkspaceArchive(
            collections: [col],
            picklists: [],
            fields: parsed.fields,
            savedViews: [],
            documents: cappedDocs
        )
        try database.bulkUpsertArchive(archive)
        try reloadFromDatabase()
        scheduleBackgroundRemoteImageHydrationIfOnline(in: col.id)
        if scheduleSync {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
        return (col, didCap)
    }

    @discardableResult
    public func moveDocument(
        _ docID: UUID,
        toCollectionID targetCollectionID: UUID,
        appendUnmappedToMultilineField: Bool = false,
        scheduleSync: Bool = true
    ) throws -> DocumentRecord? {
        guard var doc = documentsByID[docID],
              doc.collectionID != targetCollectionID,
              let sourceCol = collections.first(where: { $0.id == doc.collectionID }),
              let targetCol = collections.first(where: { $0.id == targetCollectionID }),
              isCollectionUnlocked(sourceCol),
              isCollectionUnlocked(targetCol) else {
            return nil
        }

        let currentTargetCount = totalDocumentCount(in: targetCol.id)
        if let delegate = hostDelegate, !delegate.vaultSessionCanInsertDocuments(currentCountInCollection: currentTargetCount, adding: 1) {
            delegate.vaultSessionDidHitFreeTierLimit()
            return nil
        }

        let sourceFields = fieldsByCollection[sourceCol.id] ?? []
        let targetFields = fieldsByCollection[targetCol.id] ?? []
        let ctx = formulaContext
        let docTitle = doc.primaryTitle(fields: sourceFields)
        var mappedValues: [UUID: FieldValue] = [:]

        for tf in targetFields where tf.kind == .select {
            if let firstOpt = resolvedOptions(for: tf).first {
                mappedValues[tf.id] = .select(firstOpt.name)
            }
        }
        if let targetPrimary = targetFields.first(where: \.isPrimaryTitle) ?? targetFields.first(where: { $0.kind == .text }) {
            mappedValues[targetPrimary.id] = .text(docTitle)
        }
        if let targetImgField = targetFields.first(where: \.isCoverImage) ?? targetFields.first(where: { $0.kind == .image }) {
            if let coverRef = doc.coverMedia(fields: sourceFields) {
                mappedValues[targetImgField.id] = .media(coverRef)
            } else if let pendingSourceField = (sourceFields.filter(\.isCoverImage) + sourceFields.filter { $0.kind == .image && !$0.isCoverImage }).first(where: { sf in
                if case .text(let raw) = doc.values[sf.id], FieldValue.hasPendingImageSource(raw) {
                    return true
                }
                return false
            }), let pendingVal = doc.values[pendingSourceField.id] {
                mappedValues[targetImgField.id] = pendingVal
            }
        }

        var unmappedLines: [String] = []
        for sf in sourceFields where !sf.kind.isComputed {
            guard let rawVal = doc.values[sf.id], !rawVal.isEmpty else { continue }
            if sf.isPrimaryTitle { continue }

            let isSecretGroup = (sf.kind == .group && sf.configuration.groupItemKind == .secret)
            if sf.kind == .secret || isSecretGroup {
                if let tf = targetFields.first(where: {
                    $0.name.caseInsensitiveCompare(sf.name) == .orderedSame
                        && ($0.kind == sf.kind)
                        && (!isSecretGroup || $0.configuration.groupItemKind == .secret)
                }) {
                    let rebound = cipher.rebindSecretValue(
                        rawVal,
                        fromCollectionID: sourceCol.id,
                        fromDocID: doc.id,
                        fromFieldID: sf.id,
                        toCollectionID: targetCol.id,
                        toDocID: doc.id,
                        toFieldID: tf.id
                    )
                    if !rebound.isEmpty {
                        mappedValues[tf.id] = rebound
                    }
                }
                continue
            }

            if let tf = targetFields.first(where: {
                !$0.kind.isComputed
                    && $0.kind != .secret
                    && !($0.kind == .group && $0.configuration.groupItemKind == .secret)
                    && $0.name.caseInsensitiveCompare(sf.name) == .orderedSame
            }) {
                if sf.kind == tf.kind && (sf.kind != .group || sf.configuration.groupItemKind == tf.configuration.groupItemKind) {
                    let rebound = cipher.rebindSecretValue(
                        rawVal,
                        fromCollectionID: sourceCol.id,
                        fromDocID: doc.id,
                        fromFieldID: sf.id,
                        toCollectionID: targetCol.id,
                        toDocID: doc.id,
                        toFieldID: tf.id
                    )
                    if !rebound.isEmpty {
                        mappedValues[tf.id] = rebound
                    }
                } else {
                    let textRep = displayString(for: sf, on: doc, context: ctx)
                    let converted = SpreadsheetBridgeCodec.resolveIncomingFieldValue(textRep, for: tf, in: ctx)
                    if !converted.isEmpty {
                        mappedValues[tf.id] = converted
                    }
                }
            } else if appendUnmappedToMultilineField && sf.kind != .image && !(sf.kind == .group && sf.configuration.groupItemKind == .image) {
                let textRep = displayString(for: sf, on: doc, context: ctx)
                if !textRep.isEmpty {
                    unmappedLines.append("\(sf.name): \(textRep)")
                }
            }
        }

        if appendUnmappedToMultilineField,
           !unmappedLines.isEmpty,
           let notesField = targetFields.first(where: { $0.kind == .multilineText && mappedValues[$0.id] == nil }) {
            mappedValues[notesField.id] = .text(unmappedLines.joined(separator: "\n"))
        }

        doc.collectionID = targetCol.id
        doc.values = mappedValues
        doc.updatedAt = Date()

        let persisted = try upsertDocument(doc, editedFieldIDs: Set(mappedValues.keys), scheduleSync: false)
        if targetCol.isLocked {
            purgeSavedBarcodes(forDocumentIDs: [docID])
        }
        if sourceCol.isLocked != targetCol.isLocked {
            syncMediaEncryptionStateForAllCollections()
        }
        scheduleBackgroundRemoteImageHydrationIfOnline(in: targetCol.id)
        if scheduleSync {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
        return persisted
    }

    public func formattedDocumentSummaryText(for doc: DocumentRecord, includeDividerLine: Bool = true) -> String {
        let allFields = fieldsByCollection[doc.collectionID] ?? []
        let ctx = formulaContext
        let visible = FormulaAndSummaryEngine.visibleFields(in: allFields, on: doc, context: ctx).filter {
            !$0.configuration.isHiddenInDetail
                && $0.kind != .secret
                && !($0.kind == .group && $0.configuration.groupItemKind == .secret)
        }
        let title = doc.primaryTitle(fields: allFields)
        var lines: [String] = [title]
        if includeDividerLine {
            lines.append(String(repeating: "—", count: min(32, max(8, title.count))))
        }
        for field in visible where field.kind != .image && !(field.kind == .group && field.configuration.groupItemKind == .image) && (!includeDividerLine ? !field.isPrimaryTitle : true) {
            let val = displayString(for: field, on: doc, context: ctx)
            if !val.isEmpty {
                lines.append("\(field.name): \(val)")
            }
        }
        if let pageBody = doc.normalizedPageBodyMarkdown {
            lines.append("")
            lines.append(pageBody)
        }
        lines.append("Short ID: \(doc.shortID)")
        return lines.joined(separator: "\n")
    }

    public func documentJSONString(for doc: DocumentRecord) -> String {
        let allFields = fieldsByCollection[doc.collectionID] ?? []
        let ctx = formulaContext
        let visible = FormulaAndSummaryEngine.visibleFields(in: allFields, on: doc, context: ctx).filter {
            $0.kind != .secret && !($0.kind == .group && $0.configuration.groupItemKind == .secret)
        }
        let reservedKeys = Set(["id", "shortid", "pagebodymarkdown"])
        var payload: [String: String] = [:]
        for f in visible {
            let val = displayString(for: f, on: doc, context: ctx)
            if !val.isEmpty {
                let key = reservedKeys.contains(f.name.lowercased()) ? "field_\(f.name)" : f.name
                payload[key] = val
            }
        }
        if let pageBody = doc.normalizedPageBodyMarkdown {
            payload["pageBodyMarkdown"] = pageBody
        }
        payload["id"] = doc.id.uuidString
        payload["shortID"] = doc.shortID
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }

    public func generateInspectableDiagnosticReport(
        appVersion: String? = nil,
        buildNumber: String? = nil,
        extraMailboxBookmarkPresent: Bool = false
    ) -> String {
        let resolvedVersion = appVersion ?? (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "2.9.2"
        let resolvedBuild = buildNumber ?? (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "39"
        return ZeroTelemetryDiagnostics.shared.generateInspectableReport(
            appVersion: resolvedVersion,
            buildNumber: resolvedBuild,
            isOfflineMode: CurioPrivacyPolicy.shared.isOfflineModeEnabled,
            isRAMOnlyVault: vaultKeyManager.isRAMOnlyPassphraseMode,
            isSecureDeleteOn: database.isSecureDeleteEnabled,
            linkedDeviceCount: syncKeyring.trustedPeers.count,
            syncEpoch: syncKeyring.currentEpochNumber,
            localP2PEnabled: CurioSyncSettings.shared.isLocalPeerSyncEnabled,
            blindMailboxConfigured: (CurioSyncSettings.shared.blindMailboxDirectoryPath?.isEmpty == false) || extraMailboxBookmarkPresent,
            iCloudRelayEnabled: CurioSyncSettings.shared.isEncryptediCloudRelayEnabled
        )
    }

    @discardableResult
    public func applySubscriptionQuickRecipe(_ rawInput: String, in collectionID: UUID) throws -> (document: DocumentRecord?, serviceName: String) {
        guard let col = collections.first(where: { $0.id == collectionID }),
              isCollectionUnlocked(col) else {
            throw CurioSecurityError.vaultLocked
        }
        let colFields = fieldsByCollection[col.id] ?? []
        let parsed = QuickRecipeEngine.parseSubscriptionQuickAdd(rawInput)
        let values = parsed.buildFieldValues(for: colFields, sharedPicklists: picklists)
        let created = try createDocument(in: col.id, initialValues: values)
        return (created, parsed.serviceName)
    }

    @discardableResult
    public func applyURLBookmarkQuickRecipe(_ rawInput: String, in collectionID: UUID) throws -> (document: DocumentRecord?, suggestedTitle: String)? {
        guard let col = collections.first(where: { $0.id == collectionID }),
              isCollectionUnlocked(col) else {
            throw CurioSecurityError.vaultLocked
        }
        guard let parsed = QuickRecipeEngine.parseURLBookmark(rawInput) else {
            return nil
        }
        let colFields = fieldsByCollection[col.id] ?? []
        let values = parsed.buildFieldValues(for: colFields)
        let created = try createDocument(in: col.id, initialValues: values)
        return (created, parsed.suggestedTitle)
    }

    @discardableResult
    public func applyClipboardBatchQuickRecipe(
        _ rawClipboard: String,
        in collectionID: UUID,
        freeTierCapPerCollection: Int? = nil
    ) throws -> [DocumentRecord] {
        guard let col = collections.first(where: { $0.id == collectionID }),
              isCollectionUnlocked(col) else {
            throw CurioSecurityError.vaultLocked
        }
        let colFields = fieldsByCollection[col.id] ?? []
        let batch = QuickRecipeEngine.parseKeyValueOrDelimitedClipboard(rawClipboard, targetFields: colFields)
        var builtDocs = batch.buildDocuments(in: col.id, fields: colFields, context: formulaContext)
        guard !builtDocs.isEmpty else { return [] }

        if let cap = freeTierCapPerCollection {
            let remaining = max(0, cap - totalDocumentCount(in: col.id))
            if remaining == 0 {
                hostDelegate?.vaultSessionDidHitFreeTierLimit()
                return []
            }
            if builtDocs.count > remaining {
                builtDocs = Array(builtDocs.prefix(remaining))
            }
        }

        try database.bulkUpsertDocuments(
            builtDocs,
            fieldsByCollection: fieldsByCollection,
            lockedCollectionIDs: Set(collections.filter(\.isLocked).map(\.id))
        )
        for d in builtDocs where documentsByID[d.id] == nil {
            var shell = d
            shell.values = [:]
            documentsByID[d.id] = shell
            documentCountByCollection[d.collectionID, default: 0] += 1
            insertIntoOrderedDocumentIDs(d.id, createdAt: d.createdAt)
        }
        var hydrated: [DocumentRecord] = []
        for d in builtDocs {
            let nonEmptyIDs = Set(d.values.filter { !$0.value.isEmpty }.keys)
            if !nonEmptyIDs.isEmpty {
                syncCoordinator.recordLocalFieldEdits(docID: d.id, editedFieldIDs: nonEmptyIDs)
            }
            hydrated.append(applyIncrementalDocumentUpsertInMemory(d, collectionFields: colFields))
        }
        _ = ingestPendingInlineDataImages(in: col.id, scheduleSync: false)
        scheduleBackgroundRemoteImageHydrationIfOnline(in: col.id)
        hostDelegate?.vaultSessionScheduleAutomaticSync()
        return hydrated
    }
}
