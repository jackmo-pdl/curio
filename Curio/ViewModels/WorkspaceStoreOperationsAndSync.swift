import AppKit
import CurioCore
import Foundation

extension WorkspaceStore {
    // MARK: - Media, Catalog, CSV & Archive Operations

    public func attachImageData(_ data: Data, filename: String, to docID: UUID, fieldID: UUID? = nil) {
        do {
            if fieldID == DocumentRecord.coverBannerEncryptionContextID {
                try coreStore.attachDocumentCoverImageData(data, filename: filename, to: docID)
            } else {
                try coreStore.attachImageData(data, filename: filename, to: docID, fieldID: fieldID)
            }
        } catch {
            alertBannerMessage = error.localizedDescription
        }
    }

    public func setDocumentCoverBanner(_ media: MediaReference?, for docID: UUID) {
        do {
            try coreStore.setDocumentCoverBanner(media, for: docID)
        } catch {
            alertBannerMessage = error.localizedDescription
        }
    }

    public func setDocumentCardPreviewMode(_ mode: CollectionCardPreviewMode?, fieldID: UUID? = nil, for docID: UUID) {
        do {
            try coreStore.setDocumentCardPreviewMode(mode, fieldID: fieldID, for: docID)
        } catch {
            alertBannerMessage = error.localizedDescription
        }
    }

    public func setDocumentCardStyle(_ style: GalleryCardStyle?, for docID: UUID) {
        do {
            try coreStore.setDocumentCardStyle(style, for: docID)
        } catch {
            alertBannerMessage = error.localizedDescription
        }
    }

    public func setCollectionCardPreviewMode(_ mode: CollectionCardPreviewMode, fieldID: UUID? = nil, for collectionID: UUID? = nil) {
        guard let targetID = collectionID ?? selectedCollectionID else { return }
        do {
            try coreStore.setCollectionCardPreviewMode(mode, fieldID: fieldID, for: targetID)
        } catch {
            alertBannerMessage = error.localizedDescription
        }
    }

    public func removeCoverImage(from docID: UUID) {
        do {
            try coreStore.removeCoverImage(from: docID)
        } catch {
            alertBannerMessage = error.localizedDescription
        }
    }

    public func importCatalogItem(
        _ item: CatalogSearchItem,
        categoryOverride: CatalogCategory? = nil,
        intoExistingDocID: UUID? = nil
    ) async {
        guard let col = activeCollection else { return }
        var fields = fieldsByCollection[col.id] ?? []
        let effectiveCategory = categoryOverride ?? col.catalogCategory
        let encKey = col.isLocked ? (try? vaultKeyManager.resolveOrCreateActiveKey()) : nil
        let downloadedCover = await catalogService.resolveAndIngestArtwork(
            for: item,
            category: effectiveCategory,
            into: mediaVault,
            encryptionKey: encKey
        )

        if (item.artworkURL != nil || downloadedCover != nil),
           !fields.contains(where: { $0.isCoverImage || $0.kind == .image }) {
            let coverField = FieldDefinition(
                collectionID: col.id,
                name: "Cover",
                kind: .image,
                sortOrder: fields.count,
                isCoverImage: true,
                showInTable: false
            )
            saveField(coverField)
            fields = fieldsByCollection[col.id] ?? []
        }

        if let docID = intoExistingDocID, var existing = documentsByID[docID] {
            existing.values = CatalogService.applyCatalogItem(item, coverMedia: downloadedCover, to: fields, existingValues: existing.values)
            existing.updatedAt = Date()
            _ = try? coreStore.upsertDocument(existing)
        } else {
            let mapped = CatalogService.applyCatalogItem(item, coverMedia: downloadedCover, to: fields)
            _ = createDocument(in: col.id, initialValues: mapped)
        }
    }

    public func importCSVFile(from url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let name = url.deletingPathExtension().lastPathComponent
            let cap = proStore.isProUnlocked ? nil : CurioProStore.freeDocumentCapPerCollection
            let result = try coreStore.importCSVDataAsCollection(data, suggestedName: name, freeTierCapPerCollection: cap)
            if result.didCapRows {
                alertBannerMessage = "Imported first \(CurioProStore.freeDocumentCapPerCollection) rows on Free Tier. Unlock Curio Pro for unlimited rows."
            }
            selectCollection(result.collection.id)
            promptOrHydrateImportedImagesIfNeeded(in: result.collection.id)
        } catch {
            alertBannerMessage = error.localizedDescription
        }
    }

    public func exportActiveCollectionCSV(for collectionID: UUID? = nil) -> (filename: String, data: Data)? {
        guard !isAppLocked else { return nil }
        let resolvedCol: CollectionSchema? = {
            if let collectionID {
                guard let c = collections.first(where: { $0.id == collectionID }), isCollectionUnlocked(c) else { return nil }
                return c
            }
            return activeSpreadsheetCollection
        }()
        guard let col = resolvedCol else { return nil }
        return exportCollectionTable(collectionID: col.id, format: .csvExcelBOM, useVisibleFilter: true)
            .map { ($0.filename, Data($0.content.utf8)) }
    }

    public func exportCollectionTable(
        collectionID: UUID,
        format: SpreadsheetExportFormat,
        useVisibleFilter: Bool = false
    ) -> (filename: String, mimeType: String, content: String)? {
        guard !isAppLocked else { return nil }
        let overrideDocs: [DocumentRecord]? = (useVisibleFilter && selectedCollectionID == collectionID && !showingFavoritesOnly)
            ? visibleDocuments
            : nil
        return coreStore.exportCollectionTable(collectionID: collectionID, format: format, documentsOverride: overrideDocs)
    }

    public func copyActiveCollectionAsTSVToClipboard(for collectionID: UUID? = nil) {
        guard !isAppLocked else { return }
        let resolvedCol: CollectionSchema? = {
            if let collectionID {
                guard let c = collections.first(where: { $0.id == collectionID }), isCollectionUnlocked(c) else { return nil }
                return c
            }
            return activeSpreadsheetCollection
        }()
        guard let col = resolvedCol,
              let payload = exportCollectionTable(collectionID: col.id, format: .tsv, useVisibleFilter: true) else {
            alertBannerMessage = "Select an unlocked collection to copy as a spreadsheet table."
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(payload.content, forType: .tabularText)
        NSPasteboard.general.setString(payload.content, forType: .string)
        alertBannerMessage = "Copied \"\(col.name)\" table for Apple Numbers, Excel, or Google Sheets."
    }

    public func pasteSpreadsheetRowsFromClipboard(into collectionID: UUID? = nil) {
        guard !isAppLocked else { return }
        let resolvedCol: CollectionSchema? = {
            if let collectionID {
                guard let c = collections.first(where: { $0.id == collectionID }), isCollectionUnlocked(c) else { return nil }
                return c
            }
            return activeSpreadsheetCollection
        }()
        guard let col = resolvedCol else {
            alertBannerMessage = "Select an unlocked collection first."
            return
        }
        guard let text = NSPasteboard.general.string(forType: .tabularText)
                ?? NSPasteboard.general.string(forType: .string),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            alertBannerMessage = "Clipboard does not contain spreadsheet rows."
            return
        }
        do {
            let plan = try upsertSpreadsheetData(Data(text.utf8), into: col.id, addNewColumns: true)
            alertBannerMessage = "Synced \(plan.insertedDocuments.count) new and \(plan.updatedDocuments.count) updated row(s) into \(col.name)."
            promptOrHydrateImportedImagesIfNeeded(in: col.id)
        } catch {
            alertBannerMessage = error.localizedDescription
        }
    }

    public func syncSpreadsheetFileIntoActiveCollection(from url: URL, into collectionID: UUID? = nil) {
        let resolvedCol: CollectionSchema? = {
            if let collectionID {
                guard let c = collections.first(where: { $0.id == collectionID }), isCollectionUnlocked(c) else { return nil }
                return c
            }
            return activeSpreadsheetCollection
        }()
        guard let col = resolvedCol else {
            alertBannerMessage = "Unlock or select a collection before syncing a spreadsheet."
            return
        }
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let plan = try upsertSpreadsheetData(data, into: col.id, addNewColumns: true)
            alertBannerMessage = "Spreadsheet synced: \(plan.insertedDocuments.count) added, \(plan.updatedDocuments.count) updated."
            promptOrHydrateImportedImagesIfNeeded(in: col.id)
        } catch {
            alertBannerMessage = error.localizedDescription
        }
    }

    @discardableResult
    public func upsertSpreadsheetData(
        _ data: Data,
        into collectionID: UUID,
        addNewColumns: Bool = true
    ) throws -> SpreadsheetUpsertPlan {
        let cap = proStore.isProUnlocked ? nil : CurioProStore.freeDocumentCapPerCollection
        return try coreStore.upsertSpreadsheetData(data, into: collectionID, addNewColumns: addNewColumns, freeTierCapPerCollection: cap)
    }

    public func findCollection(matching token: String, unlockedOnly: Bool = true) -> CollectionSchema? {
        coreStore.findCollection(matching: token, unlockedOnly: unlockedOnly)
    }

    public func findDocument(matching token: String, in collectionID: UUID? = nil, unlockedOnly: Bool = true) -> DocumentRecord? {
        coreStore.findDocument(matching: token, in: collectionID, unlockedOnly: unlockedOnly)
    }

    @discardableResult
    public func createDocumentWithNamedFields(
        in collectionID: UUID,
        primaryTitle: String?,
        namedFields: [String: String],
        isPinned: Bool = false
    ) throws -> DocumentRecord {
        let created = try coreStore.createDocumentWithNamedFields(
            in: collectionID,
            primaryTitle: primaryTitle,
            namedFields: namedFields,
            isPinned: isPinned,
            allowSecretFields: false
        )
        if selectedCollectionID == collectionID && !showingFavoritesOnly {
            selectedDocumentIDs = [created.id]
        }
        return created
    }

    @discardableResult
    public func updateDocumentWithNamedFields(
        docID: UUID,
        namedFields: [String: String],
        isPinned: Bool? = nil
    ) throws -> DocumentRecord {
        try coreStore.updateDocumentWithNamedFields(
            id: docID,
            namedFields: namedFields,
            isPinned: isPinned,
            allowSecretFields: false
        )
    }

    public func exportFullWorkspaceArchiveData() throws -> Data {
        guard !isAppLocked else { throw CurioSecurityError.vaultLocked }
        return try coreStore.exportPlaintextArchiveData()
    }

    public func exportEncryptedWorkspaceArchiveData(secret: String) throws -> Data {
        guard !isAppLocked else { throw CurioSecurityError.vaultLocked }
        return try coreStore.exportEncryptedArchiveData(secret: secret)
    }

    public func importWorkspaceFileData(_ data: Data) {
        guard !isAppLocked else { return }
        if CSVAndJSONCodec.isEncryptedWorkspaceArchive(data) {
            pendingEncryptedRestoreData = data
            showEncryptedRestorePromptSheet = true
            return
        }
        do {
            let archive = try CSVAndJSONCodec.decodeWorkspaceArchive(data)
            try importWorkspaceArchive(archive)
            alertBannerMessage = "Restored workspace backup."
        } catch {
            alertBannerMessage = error.localizedDescription
        }
    }

    public func importWorkspaceArchive(_ archive: CurioWorkspaceArchive) throws {
        let cap = proStore.isProUnlocked ? nil : CurioProStore.freeDocumentCapPerCollection
        let cappedAny = try coreStore.bulkImportArchive(archive, freeTierCapPerCollection: cap)
        if cappedAny {
            alertBannerMessage = "Imported up to \(CurioProStore.freeDocumentCapPerCollection) documents per collection on Free Tier. Unlock Curio Pro for unlimited documents."
        }
    }

    // MARK: - Sync, Move & Quick Recipes

    public func scheduleAutomaticSyncIfEnabled(delayNanoseconds: UInt64 = 1_200_000_000) {
        guard !syncKeyring.trustedPeers.isEmpty || !pendingOfflineRotations.isEmpty else { return }
        let settings = CurioSyncSettings.shared
        let hasActiveTransport =
            (settings.isEncryptediCloudRelayEnabled && !CurioPrivacyPolicy.shared.isOfflineModeEnabled)
            || (settings.blindMailboxDirectoryPath?.isEmpty == false)
            || (settings.blindMailboxBookmarkData != nil)
            || settings.isLocalPeerSyncEnabled
        guard hasActiveTransport else { return }

        autoSyncDebounceTask?.cancel()
        autoSyncDebounceTask = Task { @MainActor [weak self] in
            if delayNanoseconds > 0 {
                try? await Task.sleep(nanoseconds: delayNanoseconds)
            }
            guard !Task.isCancelled, let self else { return }
            await self.synchronizeLinkedDevicesNow(silent: true)
        }
    }

    public func generateInspectableDiagnosticReport() -> String {
        coreStore.generateInspectableDiagnosticReport(
            extraMailboxBookmarkPresent: CurioSyncSettings.shared.blindMailboxBookmarkData != nil
        )
    }

    @discardableResult
    public func moveDocument(_ docID: UUID, toCollectionID targetCollectionID: UUID) -> DocumentRecord? {
        guard let original = documentsByID[docID],
              let sourceCol = collections.first(where: { $0.id == original.collectionID }),
              let targetCol = collections.first(where: { $0.id == targetCollectionID }) else { return nil }
        let docTitle = original.primaryTitle(fields: fieldsByCollection[sourceCol.id] ?? [])
        do {
            guard let moved = try coreStore.moveDocument(docID, toCollectionID: targetCollectionID) else { return nil }
            if selectedCollectionID == sourceCol.id && !showingFavoritesOnly && !isSearchingWorkspace {
                selectedDocumentIDs.remove(docID)
                if selectedDocumentIDs.isEmpty {
                    isInspectorVisible = false
                    isViewingDocumentFromGallery = false
                }
            }
            alertBannerMessage = "Moved \"\(docTitle)\" to \(targetCol.name)."
            return moved
        } catch {
            alertBannerMessage = error.localizedDescription
            return nil
        }
    }

    @discardableResult
    public func applySubscriptionQuickRecipe(_ rawInput: String, in collectionID: UUID? = nil) -> DocumentRecord? {
        guard let targetColID = collectionID ?? selectedCollectionID,
              let col = collections.first(where: { $0.id == targetColID }) else {
            alertBannerMessage = "Select an unlocked collection first."
            return nil
        }
        do {
            let (created, serviceName) = try coreStore.applySubscriptionQuickRecipe(rawInput, in: col.id)
            if let created {
                if selectedCollectionID == col.id {
                    selectedDocumentIDs = [created.id]
                    isInspectorVisible = true
                }
                alertBannerMessage = "Added \"\(serviceName)\" to \(col.name)."
            }
            return created
        } catch {
            alertBannerMessage = "Select an unlocked collection first."
            return nil
        }
    }

    @discardableResult
    public func applyURLBookmarkQuickRecipe(_ rawInput: String, in collectionID: UUID? = nil) -> DocumentRecord? {
        guard let targetColID = collectionID ?? selectedCollectionID,
              let col = collections.first(where: { $0.id == targetColID }),
              isCollectionUnlocked(col) else {
            alertBannerMessage = "Select an unlocked collection first."
            return nil
        }
        guard let result = try? coreStore.applyURLBookmarkQuickRecipe(rawInput, in: col.id) else {
            alertBannerMessage = "Enter a valid URL or Markdown bookmark."
            return nil
        }
        if let created = result.document {
            if selectedCollectionID == col.id {
                selectedDocumentIDs = [created.id]
                isInspectorVisible = true
            }
            alertBannerMessage = "Saved bookmark \"\(result.suggestedTitle)\" in \(col.name)."
        }
        return result.document
    }

    @discardableResult
    public func applyClipboardBatchQuickRecipe(_ rawClipboard: String, in collectionID: UUID? = nil) -> Int {
        guard let targetColID = collectionID ?? selectedCollectionID,
              let col = collections.first(where: { $0.id == targetColID }),
              isCollectionUnlocked(col) else {
            alertBannerMessage = "Select an unlocked collection first."
            return 0
        }
        let cap = proStore.isProUnlocked ? nil : CurioProStore.freeDocumentCapPerCollection
        do {
            let builtDocs = try coreStore.applyClipboardBatchQuickRecipe(rawClipboard, in: col.id, freeTierCapPerCollection: cap)
            guard !builtDocs.isEmpty else {
                if !showProPaywallSheet {
                    alertBannerMessage = "No structured fields or rows detected."
                }
                return 0
            }
            if let last = builtDocs.last, selectedCollectionID == col.id {
                selectedDocumentIDs = [last.id]
                isInspectorVisible = true
            }
            alertBannerMessage = "Imported \(builtDocs.count) document\(builtDocs.count == 1 ? "" : "s") into \(col.name)."
            promptOrHydrateImportedImagesIfNeeded(in: col.id)
            return builtDocs.count
        } catch {
            alertBannerMessage = error.localizedDescription
            return 0
        }
    }

    @discardableResult
    public func applyCleanTemplateCloneRecipe(
        from sourceDocID: UUID,
        clearPrimaryTitle: Bool = false,
        resetDatesToToday: Bool = true
    ) -> DocumentRecord? {
        do {
            guard let cloned = try coreStore.applyCleanTemplateCloneRecipe(
                from: sourceDocID,
                clearPrimaryTitle: clearPrimaryTitle,
                resetDatesToToday: resetDatesToToday
            ) else { return nil }
            if selectedCollectionID == cloned.collectionID {
                selectedDocumentIDs = [cloned.id]
                isInspectorVisible = true
            }
            alertBannerMessage = "Created clean template copy."
            return cloned
        } catch {
            alertBannerMessage = error.localizedDescription
            return nil
        }
    }

    // MARK: - CurioShortcutsHostStore Forwarding

    public func shortcutsCollections() -> [CollectionSchema] { coreStore.shortcutsCollections() }
    public func shortcutsFields(for collectionID: UUID) -> [FieldDefinition] { coreStore.shortcutsFields(for: collectionID) }
    public func shortcutsDocuments(in collectionID: UUID) -> [DocumentRecord] { coreStore.shortcutsDocuments(in: collectionID) }
    public func shortcutsFormulaContext() -> FormulaEvaluationContext { coreStore.shortcutsFormulaContext() }
    public func shortcutsIsCollectionUnlocked(_ collection: CollectionSchema) -> Bool { coreStore.shortcutsIsCollectionUnlocked(collection) }
    public func shortcutsAuthenticateBiometrics(reason: String) async -> Bool { await coreStore.shortcutsAuthenticateBiometrics(reason: reason) }
    public func shortcutsAuthenticateBiometrics(for collection: CollectionSchema, reason: String) async -> Bool {
        await coreStore.shortcutsAuthenticateBiometrics(for: collection, reason: reason)
    }

    @discardableResult
    public func shortcutsCreateDocument(in collectionID: UUID, primaryTitle: String?, namedFields: [String: String], isPinned: Bool) throws -> DocumentRecord {
        try createDocumentWithNamedFields(in: collectionID, primaryTitle: primaryTitle, namedFields: namedFields, isPinned: isPinned)
    }

    @discardableResult
    public func shortcutsAutoFillDocument(in collectionID: UUID, query: String) async throws -> DocumentRecord {
        try await coreStore.shortcutsAutoFillDocument(in: collectionID, query: query)
    }

    @discardableResult
    public func shortcutsUpdateDocument(id: UUID, namedFields: [String: String], isPinned: Bool?) throws -> DocumentRecord {
        try updateDocumentWithNamedFields(docID: id, namedFields: namedFields, isPinned: isPinned)
    }

    public func shortcutsDeleteDocument(id: UUID) throws {
        guard let doc = documentsByID[id],
              let col = collections.first(where: { $0.id == doc.collectionID }),
              isCollectionUnlocked(col) else {
            throw CurioSecurityError.vaultLocked
        }
        deleteDocuments(ids: [id])
    }

    @discardableResult
    public func shortcutsCreateCollection(name: String, templateID: String?) throws -> CollectionSchema {
        let created = try coreStore.shortcutsCreateCollection(name: name, templateID: templateID)
        selectCollection(created.id)
        return created
    }

    public func shortcutsOpenCollection(id: UUID, openCharts: Bool) {
        vaultSessionNavigateToCollection(id, openCharts: openCharts)
    }

    public func shortcutsOpenDocument(id: UUID) {
        vaultSessionNavigateToDocument(id)
    }

    public func shortcutsExportSpreadsheet(collectionID: UUID, format: SpreadsheetExportFormat) throws -> (filename: String, mimeType: String, content: String) {
        try coreStore.shortcutsExportSpreadsheet(collectionID: collectionID, format: format)
    }

    @discardableResult
    public func shortcutsUpsertSpreadsheet(data: Data, into collectionID: UUID, addNewColumns: Bool) throws -> SpreadsheetUpsertPlan {
        try upsertSpreadsheetData(data, into: collectionID, addNewColumns: addNewColumns)
    }
}
