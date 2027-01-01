import Foundation

// MARK: - Widget Snapshot Generation & Secure `curio://` URL Router (`CurioVaultSessionStore`)

/// Immutable `Sendable` value snapshot of the inputs needed to build and persist a `CurioWidgetSnapshot` off `@MainActor`.
public struct CurioWidgetSnapshotBuildInput: Sendable {
    public let collections: [CollectionSchema]
    public let fieldsByCollection: [UUID: [FieldDefinition]]
    public let documentsByID: [UUID: DocumentRecord]
    public let formulaContext: FormulaEvaluationContext
    public let unlockedCollectionIDs: Set<UUID>
    public let mediaVault: MediaVault
    public let isAppLocked: Bool
    public let isAppLockEnabled: Bool
    public let useBlindAliases: Bool
    public let isOfflineModeEnabled: Bool
    public let urlScheme: String
    public let now: Date

    public func build() -> CurioWidgetSnapshot {
        let docsByCol = Dictionary(grouping: documentsByID.values, by: \.collectionID)
        return CurioWidgetSnapshot.build(
            collections: collections,
            fieldsByCollection: fieldsByCollection,
            documentsByCollection: docsByCol,
            formulaContext: formulaContext,
            unlockedCollectionIDs: unlockedCollectionIDs,
            mediaVault: mediaVault,
            isAppLocked: isAppLocked,
            isAppLockEnabled: isAppLockEnabled,
            useBlindAliases: useBlindAliases,
            isOfflineModeEnabled: isOfflineModeEnabled,
            urlScheme: urlScheme,
            now: now
        )
    }
}

@MainActor
extension CurioVaultSessionStore {
    public func makeWidgetSnapshotBuildInput(
        useBlindAliases: Bool? = nil,
        isOfflineModeEnabled: Bool? = nil,
        isAppLockEnabled: Bool? = nil,
        urlScheme: String = CurioRuntimeProfile.primaryURLScheme,
        now: Date = Date()
    ) -> CurioWidgetSnapshotBuildInput {
        CurioWidgetSnapshotBuildInput(
            collections: collections,
            fieldsByCollection: fieldsByCollection,
            documentsByID: documentsByID,
            formulaContext: formulaContext,
            unlockedCollectionIDs: unlockedCollectionIDs,
            mediaVault: mediaVault,
            isAppLocked: isAppLocked,
            isAppLockEnabled: isAppLockEnabled ?? privacyPolicy.effectiveIsAppLockEnabled,
            useBlindAliases: useBlindAliases ?? privacyPolicy.useBlindShortcutAliases,
            isOfflineModeEnabled: isOfflineModeEnabled ?? privacyPolicy.isOfflineModeEnabled,
            urlScheme: urlScheme,
            now: now
        )
    }

    public func buildWidgetSnapshot(
        useBlindAliases: Bool? = nil,
        isOfflineModeEnabled: Bool? = nil,
        isAppLockEnabled: Bool? = nil,
        urlScheme: String = CurioRuntimeProfile.primaryURLScheme,
        now: Date = Date()
    ) -> CurioWidgetSnapshot {
        makeWidgetSnapshotBuildInput(
            useBlindAliases: useBlindAliases,
            isOfflineModeEnabled: isOfflineModeEnabled,
            isAppLockEnabled: isAppLockEnabled,
            urlScheme: urlScheme,
            now: now
        ).build()
    }

    public func ensureURLAutomationToken() -> String {
        cipher.ensureURLAutomationToken()
    }

    @discardableResult
    public func rotateURLAutomationToken() -> String {
        cipher.rotateURLAutomationToken()
    }

    @discardableResult
    public func routeIncomingCurioURL(
        _ url: URL,
        fallbackCollectionID: UUID? = nil,
        policy: CurioPrivacyPolicy = .shared
    ) -> CurioURLRouteResult {
        guard let scheme = url.scheme?.lowercased(),
              scheme == CurioRuntimeProfile.primaryURLScheme || scheme == "curio" else {
            return .ignored
        }
        guard policy.allowExternalURLScheme else {
            let msg = CurioSecurityError.externalAccessDisabled("curio:// URL Scheme").localizedDescription
            hostDelegate?.vaultSessionDidEncounterError(msg)
            return .blocked(msg)
        }
        guard !shortcutsIsAppLocked else {
            let msg = "Curio is locked. Unlock Curio with biometrics before opening curio:// links."
            policy.recordShortcutsActivity(
                actionName: "curio://\((url.host ?? "link").lowercased())",
                targetLabel: "Curio App Lock",
                status: "Blocked (App Locked)"
            )
            hostDelegate?.vaultSessionDidEncounterError(msg)
            return .blocked(msg)
        }

        let host = (url.host ?? "").lowercased()
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let queryItems = components?.queryItems ?? []

        func param(_ names: String...) -> String? {
            for n in names {
                if let val = queryItems.first(where: { $0.name.caseInsensitiveCompare(n) == .orderedSame })?.value,
                   !val.isEmpty {
                    return val
                }
            }
            return nil
        }

        func blockDisabledIfNeeded(_ col: CollectionSchema) -> CurioURLRouteResult? {
            guard col.effectiveShortcutsPolicy == .disabled else { return nil }
            let msg = CurioSecurityError.externalAccessDisabled("Hidden Collection (\(col.shortcutsAliasCode))").localizedDescription
            policy.recordShortcutsActivity(
                actionName: "curio://\(host)",
                targetLabel: col.shortcutsAliasCode,
                status: "Blocked (Hidden from Shortcuts)"
            )
            hostDelegate?.vaultSessionDidEncounterError(msg)
            return .blocked(msg)
        }

        switch host {
        case "open", "document":
            let token = param("id", "shortid", "doc") ?? url.pathComponents.dropFirst().first ?? ""
            if let doc = findDocument(matching: token, unlockedOnly: true),
               let col = collections.first(where: { $0.id == doc.collectionID }) {
                if let blocked = blockDisabledIfNeeded(col) { return blocked }
                hostDelegate?.vaultSessionNavigateToDocument(doc.id)
                return .openedDocument(doc.id)
            }
            return .ignored

        case "collections":
            if let target = fallbackCollectionID.flatMap({ id in collections.first(where: { $0.id == id && isCollectionUnlocked($0) }) })
                ?? collections.first(where: { $0.parentID == nil && isCollectionUnlocked($0) && $0.containerKind == .collection }) {
                if let blocked = blockDisabledIfNeeded(target) { return blocked }
                hostDelegate?.vaultSessionNavigateToCollection(target.id, openCharts: false)
                return .openedCollection(target.id, savedViewID: nil)
            }
            return .ignored

        case "collection", "view":
            let colToken = param("name", "id", "collection") ?? url.pathComponents.dropFirst().first ?? ""
            if let col = findCollection(matching: colToken, unlockedOnly: true) {
                if let blocked = blockDisabledIfNeeded(col) { return blocked }
                var matchedViewID: UUID?
                let viewToken = param("view", "savedView", "viewID")
                    ?? (host == "view" ? url.pathComponents.dropFirst().first : nil)
                if let viewToken, viewToken.lowercased() != "charts" {
                    if let viewUUID = UUID(uuidString: viewToken) {
                        matchedViewID = savedViews.first {
                            $0.collectionID == col.id && $0.id == viewUUID
                        }?.id
                    }
                    if matchedViewID == nil {
                        matchedViewID = savedViews.first {
                            $0.collectionID == col.id && $0.name.caseInsensitiveCompare(viewToken) == .orderedSame
                        }?.id
                    }
                }
                let shouldOpenCharts = (param("charts", "openCharts")?.lowercased() == "true"
                    || param("charts") == "1"
                    || param("view")?.lowercased() == "charts")
                if let matchedViewID, !shouldOpenCharts {
                    hostDelegate?.vaultSessionNavigateToSavedView(matchedViewID, in: col.id)
                } else {
                    hostDelegate?.vaultSessionNavigateToCollection(col.id, openCharts: shouldOpenCharts)
                }
                return .openedCollection(col.id, savedViewID: matchedViewID)
            }
            return .ignored

        case "home", "workspace-home":
            hostDelegate?.vaultSessionOpenWorkspaceHome()
            return .openedWorkspaceHome

        case "pinned":
            hostDelegate?.vaultSessionOpenPinned()
            return .openedPinned

        case "webclips", "web-clips":
            hostDelegate?.vaultSessionOpenWebClips()
            return .openedWebClips

        case "new-sheet":
            let targetCol: CollectionSchema? = {
                if let colToken = param("collection", "id", "in") {
                    return findCollection(matching: colToken, unlockedOnly: true)
                }
                if let fallbackCollectionID,
                   let fallback = collections.first(where: { $0.id == fallbackCollectionID }),
                   isCollectionUnlocked(fallback),
                   fallback.effectiveShortcutsPolicy != .disabled {
                    return fallback
                }
                return collections.first { isCollectionUnlocked($0) && $0.effectiveShortcutsPolicy != .disabled }
            }()
            guard let col = targetCol else {
                let msg = "Target collection not found or currently locked."
                hostDelegate?.vaultSessionDidEncounterError(msg)
                return .blocked(msg)
            }
            if let blocked = blockDisabledIfNeeded(col) { return blocked }
            hostDelegate?.vaultSessionPresentNewDocumentSheet(collectionID: col.id)
            return .presentedNewDocumentSheet(collectionID: col.id)

        case "scan":
            if let colToken = param("collection", "id", "in"),
               let found = findCollection(matching: colToken, unlockedOnly: true),
               let blocked = blockDisabledIfNeeded(found) {
                return blocked
            }
            let resolvedColID: UUID? = {
                if let colToken = param("collection", "id", "in"),
                   let found = findCollection(matching: colToken, unlockedOnly: true) {
                    return found.id
                }
                if let fallbackCollectionID,
                   let fallback = collections.first(where: { $0.id == fallbackCollectionID }),
                   isCollectionUnlocked(fallback),
                   fallback.effectiveShortcutsPolicy != .disabled {
                    return fallback.id
                }
                return collections.first(where: {
                    isCollectionUnlocked($0) && $0.autoFillEnabled && $0.effectiveShortcutsPolicy != .disabled
                })?.id ?? collections.first(where: {
                    isCollectionUnlocked($0) && $0.effectiveShortcutsPolicy != .disabled
                })?.id
            }()
            hostDelegate?.vaultSessionPresentBarcodeScanner(collectionID: resolvedColID)
            return .presentedBarcodeScanner(collectionID: resolvedColID)

        case "search":
            if let colToken = param("collection", "id", "in"),
               let found = findCollection(matching: colToken, unlockedOnly: true),
               let blocked = blockDisabledIfNeeded(found) {
                return blocked
            }
            let resolvedColID: UUID? = {
                if let colToken = param("collection", "id", "in") {
                    return findCollection(matching: colToken, unlockedOnly: true)?.id
                }
                return nil
            }()
            let searchQuery = param("q", "query", "search")
            hostDelegate?.vaultSessionFocusGlobalSearch(collectionID: resolvedColID, query: searchQuery)
            return .focusedSearch(collectionID: resolvedColID)

        case "add", "new":
            let targetCol: CollectionSchema? = {
                if let colToken = param("collection", "in") {
                    return findCollection(matching: colToken, unlockedOnly: true)
                }
                if let fallbackCollectionID,
                   let fallback = collections.first(where: { $0.id == fallbackCollectionID }),
                   isCollectionUnlocked(fallback),
                   fallback.effectiveShortcutsPolicy != .disabled {
                    return fallback
                }
                return collections.first { isCollectionUnlocked($0) && $0.effectiveShortcutsPolicy != .disabled }
            }()
            guard let col = targetCol else {
                let msg = "Target collection not found or currently locked."
                hostDelegate?.vaultSessionDidEncounterError(msg)
                return .blocked(msg)
            }
            if let blocked = blockDisabledIfNeeded(col) { return blocked }

            var fieldMap: [String: String] = [:]
            let reserved = Set(["collection", "in", "title", "pinned", "favorite", "token"])
            for item in queryItems {
                if !reserved.contains(item.name.lowercased()), let v = item.value {
                    fieldMap[item.name] = v
                }
            }
            let titleText = param("title", "name")
            let pinned = (param("pinned", "favorite")?.lowercased() == "true" || param("pinned") == "1")
            let providedToken = param("token")

            if let providedToken, cipher.verifyURLAutomationToken(providedToken) {
                if col.effectiveShortcutsPolicy == .requireBiometrics {
                    policy.recordShortcutsActivity(
                        actionName: "curio://\(host)",
                        targetLabel: col.shortcutsAliasCode,
                        status: "Routed to Interactive Draft (Requires Biometrics)"
                    )
                    let draft = buildPrefilledDraftDocument(
                        in: col.id,
                        primaryTitle: titleText,
                        namedFields: fieldMap,
                        isPinned: pinned
                    )
                    hostDelegate?.vaultSessionPresentURLDraft(collectionID: col.id, draftDocument: draft)
                    return .presentedDraft(collectionID: col.id, draft: draft)
                }
                do {
                    let created = try createDocumentWithNamedFields(
                        in: col.id,
                        primaryTitle: titleText,
                        namedFields: fieldMap,
                        isPinned: pinned,
                        allowSecretFields: false
                    )
                    let shouldOpenCharts = (param("charts", "openCharts")?.lowercased() == "true"
                        || param("charts") == "1"
                        || param("view")?.lowercased() == "charts")
                    hostDelegate?.vaultSessionNavigateToCollection(col.id, openCharts: shouldOpenCharts)
                    hostDelegate?.vaultSessionNavigateToDocument(created.id)
                    return .addedHeadlessDocument(created)
                } catch {
                    hostDelegate?.vaultSessionDidEncounterError(error.localizedDescription)
                    return .blocked(error.localizedDescription)
                }
            } else if let providedToken, !providedToken.isEmpty {
                let msg = "Blocked headless curio://add write: invalid URL Automation Token."
                hostDelegate?.vaultSessionDidEncounterError(msg)
                return .blocked(msg)
            } else {
                let draft = buildPrefilledDraftDocument(
                    in: col.id,
                    primaryTitle: titleText,
                    namedFields: fieldMap,
                    isPinned: pinned
                )
                hostDelegate?.vaultSessionPresentURLDraft(collectionID: col.id, draftDocument: draft)
                return .presentedDraft(collectionID: col.id, draft: draft)
            }

        default:
            return .ignored
        }
    }

    public func findCollection(matching token: String, unlockedOnly: Bool = true) -> CollectionSchema? {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let pool = unlockedOnly ? collections.filter { isCollectionUnlocked($0) } : collections

        if let uuid = UUID(uuidString: trimmed),
           let hit = pool.first(where: { $0.id == uuid }) {
            return hit
        }
        if let byAlias = pool.first(where: { $0.shortcutsAliasCode.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return byAlias
        }
        if let exact = pool.first(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return exact
        }
        let slug = trimmed.lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
        if let slugMatch = pool.first(where: {
            $0.name.lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression) == slug
        }) {
            return slugMatch
        }
        return pool.first { $0.name.localizedCaseInsensitiveContains(trimmed) }
    }

    public func findDocument(
        matching token: String,
        in collectionID: UUID? = nil,
        unlockedOnly: Bool = true
    ) -> DocumentRecord? {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let unlockedColIDs: Set<UUID> = unlockedOnly
            ? Set(collections.filter { isCollectionUnlocked($0) }.map(\.id))
            : Set(collections.map(\.id))

        let candidateDocs = orderedDocumentIDs.compactMap { id -> DocumentRecord? in
            guard let doc = documentsByID[id], unlockedColIDs.contains(doc.collectionID) else { return nil }
            if let collectionID, doc.collectionID != collectionID { return nil }
            return doc
        }

        if let uuid = UUID(uuidString: trimmed),
           let hit = candidateDocs.first(where: { $0.id == uuid }) {
            return hit
        }
        let strippedUpper = trimmed.uppercased().replacingOccurrences(of: "^DOC-", with: "", options: .regularExpression)
        if let shortHit = candidateDocs.first(where: { $0.shortID.uppercased() == strippedUpper }) {
            return shortHit
        }
        if let exactTitle = candidateDocs.first(where: { doc in
            doc.primaryTitle(fields: fieldsByCollection[doc.collectionID] ?? [])
                .caseInsensitiveCompare(trimmed) == .orderedSame
        }) {
            return exactTitle
        }
        return candidateDocs.first { doc in
            doc.primaryTitle(fields: fieldsByCollection[doc.collectionID] ?? [])
                .localizedCaseInsensitiveContains(trimmed)
        }
    }
}
