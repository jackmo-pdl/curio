import LocalAuthentication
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

    public var linkedSyncPeerCount: Int {
        let _ = syncStatusRevision
        guard syncKeyring.hasPersistedIdentityOrPeers else { return 0 }
        return syncKeyring.trustedPeers.count
    }

    public var hasLinkedSyncPeers: Bool {
        linkedSyncPeerCount > 0
    }

    public var canRunSameAppleIDCloudAutoSync: Bool {
        let settings = CurioSyncSettings.shared
        return settings.isEncryptediCloudRelayEnabled
            && settings.isSameAppleIDAutoSyncEnabled
            && !CurioPrivacyPolicy.shared.isOfflineModeEnabled
            && iCloudRelay.isReadyWithoutFolderPrompt
    }

    public var isThisDeviceRevokedFromSameAppleIDSync: Bool {
        let _ = syncStatusRevision
        return iCloudRelay.isLocalDeviceRevokedFromSameAppleIDCluster
    }

    public func reconnectThisDeviceToSameAppleIDSync() {
        do {
            try syncKeyring.rotateLocalDeviceIdentityForSameAppleIDReconnect()
            lastSyncErrorMessage = nil
            lastSyncSummary = "Reconnecting this Mac to Encrypted iCloud Sync…"
            syncStatusRevision &+= 1
            Task { await synchronizeLinkedDevicesNow() }
        } catch {
            alertBannerMessage = error.localizedDescription
        }
    }

    public var hasEnabledSyncMode: Bool {
        let _ = syncStatusRevision
        let syncSettings = CurioSyncSettings.shared
        return syncSettings.isLocalPeerSyncEnabled || syncSettings.isEncryptediCloudRelayEnabled
    }

    public var activeSyncModesSummary: String {
        let _ = syncStatusRevision
        let syncSettings = CurioSyncSettings.shared
        switch (syncSettings.isLocalPeerSyncEnabled, syncSettings.isEncryptediCloudRelayEnabled) {
        case (true, true):
            return "Local Wi-Fi + iCloud Relay"
        case (true, false):
            return "Local Wi-Fi"
        case (false, true):
            return "iCloud Relay"
        case (false, false):
            return "Off"
        }
    }

    public var compactSyncStatusPillLabel: String {
        let _ = syncStatusRevision
        if isRunningSyncNow {
            return "Syncing…"
        }
        let count = linkedSyncPeerCount
        guard count > 0 else {
            return "Sync"
        }
        guard hasEnabledSyncMode else {
            return "Paused"
        }
        return count == 1 ? "1 Linked" : "\(count) Linked"
    }

    public var hasSyncIssueOrFailure: Bool {
        let _ = syncStatusRevision
        if let err = lastSyncErrorMessage, !err.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return true
        }
        let count = linkedSyncPeerCount
        let syncSettings = CurioSyncSettings.shared
        let iCloudBlockedByOffline =
            count > 0
            && !syncSettings.isLocalPeerSyncEnabled
            && syncSettings.isEncryptediCloudRelayEnabled
            && CurioPrivacyPolicy.shared.isOfflineModeEnabled
            && (syncSettings.blindMailboxDirectoryPath?.isEmpty != false)
            && syncSettings.blindMailboxBookmarkData == nil
        return iCloudBlockedByOffline
    }

    public var homeSyncVisualState: CurioHomeSyncVisualState {
        let _ = syncStatusRevision
        if hasSyncIssueOrFailure {
            return .error
        }
        if isRunningSyncNow {
            return .active
        }
        let count = linkedSyncPeerCount
        guard count > 0, hasEnabledSyncMode else {
            return .inactive
        }
        return .active
    }

    public var homeSyncStatusSummaryTitle: String {
        let _ = syncStatusRevision
        switch homeSyncVisualState {
        case .error:
            return "Sync Issue"
        case .active:
            if isRunningSyncNow {
                return "Syncing…"
            }
            let count = linkedSyncPeerCount
            return count == 1 ? "Sync Active · 1 Linked" : "Sync Active · \(count) Linked"
        case .inactive:
            let count = linkedSyncPeerCount
            return count > 0 ? "Sync Paused" : "Not Syncing"
        }
    }

    public var homeSyncStatusDetailText: String {
        let _ = syncStatusRevision
        if let err = lastSyncErrorMessage, !err.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return err
        }
        if hasSyncIssueOrFailure {
            return "Offline Mode is blocking Encrypted iCloud Relay while Local Wi-Fi sync is off."
        }
        if isRunningSyncNow {
            return "Synchronizing encrypted changes with linked devices…"
        }
        let count = linkedSyncPeerCount
        guard count > 0 else {
            let syncSettings = CurioSyncSettings.shared
            if syncSettings.isEncryptediCloudRelayEnabled
                && syncSettings.isSameAppleIDAutoSyncEnabled
                && !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
                if iCloudRelay.isLocalDeviceRevokedFromSameAppleIDCluster {
                    return "This Mac was unlinked from your iCloud sync group. Open Sync Settings to reconnect."
                }
                return "Encrypted iCloud Sync is ready — turn on Encrypted iCloud Relay on your iPhone or iPad to connect automatically."
            }
            return "No linked devices yet. Turn on Encrypted iCloud Relay for automatic Same-Apple-ID sync, or link via QR."
        }
        guard hasEnabledSyncMode else {
            return "\(count == 1 ? "1 linked device" : "\(count) linked devices") — all sync modes are currently off."
        }
        if let summary = lastSyncSummary, !summary.isEmpty {
            return "\(activeSyncModesSummary) · \(summary)"
        }
        return "Syncing via \(activeSyncModesSummary)."
    }

    public var homeSyncStatusTooltip: String {
        "\(homeSyncStatusSummaryTitle) — \(homeSyncStatusDetailText) (⌥⌘S)"
    }

    public var syncToolbarHelpText: String {
        if isRunningSyncNow {
            return "Syncing Linked Devices… (⌥⌘S)"
        }
        let count = linkedSyncPeerCount
        if count == 1 {
            return "Linked Devices & Sync — 1 linked device (⌥⌘S)"
        } else if count > 1 {
            return "Linked Devices & Sync — \(count) linked devices (⌥⌘S)"
        }
        return "Linked Devices & Sync (⌥⌘S)"
    }

    public func openLinkedDevicesSheet() {
        guard !isAppLocked && !isOnboardingTutorialActive else { return }
        if showLinkedDevicesSheet { return }
        if hasActiveModalSheet {
            showNewCollectionSheet = false
            editingCollection = nil
            showSidebarCustomizeSheet = false
            showSchemaDesignerSheet = false
            showListsManagerSheet = false
            showSummaryConfigSheet = false
            showChartsSheet = false
            showNewViewSheet = false
            documentEditorSession = nil
            showCommandPaletteSheet = false
            showAppSettingsSheet = false
            showProPaywallSheet = false
            showOfflineAutoFillConsentSheet = false
            showVaultPassphraseUnlockSheet = false
            showEncryptedRestorePromptSheet = false
            showQuickRecipesSheet = false
            webImageSearchRequest = nil
            showNotebookEditorSheet = false
            barcodeStudioRequest = nil
            spatialStorageSheetRequest = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
                self?.showLinkedDevicesSheet = true
            }
        } else {
            showLinkedDevicesSheet = true
        }
    }

    public func scheduleAutomaticSyncIfEnabled(delayNanoseconds: UInt64 = 1_200_000_000) {
        guard !syncKeyring.trustedPeers.isEmpty
            || !pendingOfflineRotations.isEmpty
            || canRunSameAppleIDCloudAutoSync else { return }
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


// MARK: - Opt-In Local macOS MCP Server Lifecycle & Biometric Grants (#3.6)

extension WorkspaceStore {
    private static let mcpEnabledDefaultsKey = "curio.localMCP.enabled"
    private static let mcpAllowWritesDefaultsKey = "curio.localMCP.allowWrites"
    private static let mcpPortDefaultsKey = "curio.localMCP.port"

    public var isLocalMCPServerEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: Self.mcpEnabledDefaultsKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: Self.mcpEnabledDefaultsKey)
            privacyRefreshRevision &+= 1
            applyLocalMCPServerState()
        }
    }

    public var isLocalMCPWriteAllowed: Bool {
        get { UserDefaults.standard.bool(forKey: Self.mcpAllowWritesDefaultsKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: Self.mcpAllowWritesDefaultsKey)
            privacyRefreshRevision &+= 1
        }
    }

    public var localMCPPort: UInt16 {
        let saved = UserDefaults.standard.integer(forKey: Self.mcpPortDefaultsKey)
        if saved >= 1024 && saved <= 65535 {
            return UInt16(saved)
        }
        return CurioLocalMCPConfigGenerator.defaultPort
    }

    public var localMCPBearerToken: String {
        CurioLocalMCPConfigGenerator.loadOrCreateKeychainBearerToken()
    }

    public func syncLocalMCPServerOnLaunch() {
        let isUnderXCTest = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        guard !isUnderXCTest, isLocalMCPServerEnabled else { return }
        applyLocalMCPServerState()
    }

    public func applyLocalMCPServerState() {
        if isLocalMCPServerEnabled {
            localMCPServer.start(
                port: localMCPPort,
                store: coreStore,
                securityProvider: { [weak self] in
                    guard let self else { return CurioLocalMCPSecurityContext() }
                    return CurioLocalMCPSecurityContext(
                        isServerEnabled: self.isLocalMCPServerEnabled,
                        allowWriteOperations: self.isLocalMCPWriteAllowed,
                        isAppLocked: self.isAppLocked,
                        biometricAuthorizedCollectionIDs: self.localMCPBiometricCollectionIDs
                    )
                },
                bearerTokenProvider: {
                    CurioLocalMCPConfigGenerator.loadOrCreateKeychainBearerToken()
                }
            )
        } else {
            localMCPBiometricCollectionIDs.removeAll()
            localMCPServer.stop()
        }
        privacyRefreshRevision &+= 1
    }

    public func rotateLocalMCPBearerToken() {
        _ = CurioLocalMCPConfigGenerator.rotateKeychainBearerToken()
        privacyRefreshRevision &+= 1
        alertBannerMessage = "Rotated Local MCP Bearer token. Re-copy your Claude Desktop or Cursor config."
    }

    public func authorizeCollectionForLocalMCP(_ collection: CollectionSchema) {
        let context = LAContext()
        var authError: NSError?
        let reason = "Allow local MCP agents on this Mac to access “\(collection.name)” while Curio remains unlocked."
        let policy: LAPolicy = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &authError)
            ? .deviceOwnerAuthenticationWithBiometrics
            : .deviceOwnerAuthentication

        context.evaluatePolicy(policy, localizedReason: reason) { [weak self] success, _ in
            Task { @MainActor in
                guard let self, success, !self.isAppLocked else { return }
                self.localMCPBiometricCollectionIDs.insert(collection.id)
                self.privacyRefreshRevision &+= 1
            }
        }
    }
}

// MARK: - Isolated Transient Feedback & Sync Observation State

/// Holds high-frequency / ephemeral UI feedback and sync indicators separately from `WorkspaceStore`
/// so showing/dismissing banners or toggling sync spinners only re-renders tiny leaf overlay/button views.
@MainActor
@Observable
public final class WorkspaceTransientFeedbackState {
    public var alertBannerMessage: String?
    public var showUndoDeleteBanner: Bool = false
    public var isRunningSyncNow: Bool = false
    public var syncStatusRevision: Int = 0
    public var lastSyncSummary: String?
    public var lastSyncErrorMessage: String?

    public init() {}
}

public extension WorkspaceStore {
    var alertBannerMessage: String? {
        get { transientFeedback.alertBannerMessage }
        set { transientFeedback.alertBannerMessage = newValue }
    }

    var showUndoDeleteBanner: Bool {
        get { transientFeedback.showUndoDeleteBanner }
        set { transientFeedback.showUndoDeleteBanner = newValue }
    }

    internal(set) var isRunningSyncNow: Bool {
        get { transientFeedback.isRunningSyncNow }
        set { transientFeedback.isRunningSyncNow = newValue }
    }

    var syncStatusRevision: Int {
        get { transientFeedback.syncStatusRevision }
        set { transientFeedback.syncStatusRevision = newValue }
    }

    var lastSyncSummary: String? {
        get { transientFeedback.lastSyncSummary }
        set { transientFeedback.lastSyncSummary = newValue }
    }

    var lastSyncErrorMessage: String? {
        get { transientFeedback.lastSyncErrorMessage }
        set { transientFeedback.lastSyncErrorMessage = newValue }
    }

    /// Defers non-security cold-launch disk I/O (backup-exclusion `URL.setResourceValues` and one-time legacy showcase photo scan)
    /// off the synchronous `init()` critical path on interactive launches while keeping XCTest runs deterministic and synchronous.
    internal func scheduleColdLaunchHousekeeping(
        shouldCheckLegacyShowcasePhotos: Bool,
        isUnderXCTest: Bool
    ) {
        if isUnderXCTest {
            if shouldCheckLegacyShowcasePhotos {
                _ = coreStore.upgradeLegacySyntheticShowcasePhotosIfNeeded()
            }
            applyBackupExclusionPolicy()
            return
        }

        let excludeFromBackup = CurioPrivacyPolicy.shared.excludeFromSystemBackups
        let rootURL = storageRootURL
        let dbURL = database.databaseURL
        let mediaURL = mediaVault.rootDirectory
        Task.detached(priority: .utility) {
            CurioVaultSessionStore.applyBackupExclusionPolicy(
                exclude: excludeFromBackup,
                storageRootURL: rootURL,
                databaseURL: dbURL,
                mediaRootURL: mediaURL
            )
        }

        if shouldCheckLegacyShowcasePhotos {
            let markerKey = "curio.perf.legacyShowcaseUpgradeChecked.v1." + rootURL.standardizedFileURL.path
            guard !UserDefaults.standard.bool(forKey: markerKey) else { return }
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard let self, !Task.isCancelled else { return }
                let upgraded = self.coreStore.upgradeLegacySyntheticShowcasePhotosIfNeeded()
                if upgraded == 0 && !self.collections.isEmpty {
                    UserDefaults.standard.set(true, forKey: markerKey)
                }
            }
        }
    }

}
