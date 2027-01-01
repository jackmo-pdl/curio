import CryptoKit
import Foundation
import Observation

// MARK: - 1. Platform Host Delegate (`CurioPlatformHostDelegate`)

/// Platform-agnostic UI/system hooks implemented by macOS `WorkspaceStore` and iOS `MobileWorkspaceStore`
/// while `CurioVaultSessionStore` retains 0 UI framework imports.
@MainActor
public protocol CurioPlatformHostDelegate: AnyObject {
    func vaultSessionDidEncounterError(_ message: String)
    func vaultSessionDidEvictDecryptedImageCaches()
    func vaultSessionRequestAuthenticateBiometrics(reason: String) async -> Bool
    func vaultSessionCanInsertDocuments(currentCountInCollection: Int, adding: Int) -> Bool
    func vaultSessionDidHitFreeTierLimit()
    func vaultSessionScheduleAutomaticSync()
    func vaultSessionNavigateToCollection(_ collectionID: UUID, openCharts: Bool)
    func vaultSessionNavigateToSavedView(_ savedViewID: UUID, in collectionID: UUID)
    func vaultSessionNavigateToDocument(_ documentID: UUID)
    func vaultSessionPresentURLDraft(collectionID: UUID, draftDocument: DocumentRecord)
    func vaultSessionPresentNewDocumentSheet(collectionID: UUID)
    func vaultSessionPresentBarcodeScanner(collectionID: UUID?)
    func vaultSessionFocusGlobalSearch(collectionID: UUID?)
    func vaultSessionFocusGlobalSearch(collectionID: UUID?, query: String?)
    func vaultSessionOpenPinned()
    func vaultSessionOpenWebClips()
    func vaultSessionOpenWorkspaceHome()
}

@MainActor
extension CurioPlatformHostDelegate {
    public func vaultSessionDidEncounterError(_ message: String) {}
    public func vaultSessionDidEvictDecryptedImageCaches() {}
    public func vaultSessionRequestAuthenticateBiometrics(reason: String) async -> Bool { false }
    public func vaultSessionCanInsertDocuments(currentCountInCollection: Int, adding: Int) -> Bool { true }
    public func vaultSessionDidHitFreeTierLimit() {}
    public func vaultSessionScheduleAutomaticSync() {}
    public func vaultSessionNavigateToCollection(_ collectionID: UUID, openCharts: Bool) {}
    public func vaultSessionNavigateToSavedView(_ savedViewID: UUID, in collectionID: UUID) {
        vaultSessionNavigateToCollection(collectionID, openCharts: false)
    }
    public func vaultSessionNavigateToDocument(_ documentID: UUID) {}
    public func vaultSessionPresentURLDraft(collectionID: UUID, draftDocument: DocumentRecord) {}
    public func vaultSessionPresentNewDocumentSheet(collectionID: UUID) {}
    public func vaultSessionPresentBarcodeScanner(collectionID: UUID?) {}
    public func vaultSessionFocusGlobalSearch(collectionID: UUID?) {}
    public func vaultSessionFocusGlobalSearch(collectionID: UUID?, query: String?) {
        _ = query
        vaultSessionFocusGlobalSearch(collectionID: collectionID)
    }
    public func vaultSessionOpenPinned() {}
    public func vaultSessionOpenWebClips() {}
    public func vaultSessionOpenWorkspaceHome() {}
}

// MARK: - 2. Incoming URL Route Outcome (`CurioURLRouteResult`)

public enum CurioURLRouteResult: Equatable, Sendable {
    case ignored
    case blocked(String)
    case openedDocument(UUID)
    case openedCollection(UUID, savedViewID: UUID?)
    case openedPinned
    case openedWebClips
    case openedWorkspaceHome
    case presentedDraft(collectionID: UUID, draft: DocumentRecord)
    case presentedNewDocumentSheet(collectionID: UUID)
    case presentedBarcodeScanner(collectionID: UUID?)
    case focusedSearch(collectionID: UUID?)
    case addedHeadlessDocument(DocumentRecord)
}

// MARK: - 3. Unified Zero-UI Core Session Store (`CurioVaultSessionStore`)

/// Unified `@MainActor @Observable` domain, vault, incremental-cache, URL-automation, and `AppIntents` store
/// shared across macOS and iOS/iPadOS with 0 `AppKit`/`UIKit` imports.
///
/// Guarantees single-document and single-field edits execute in `<2ms` without calling `fetchAllDocuments()`,
/// while keeping `documentsByID`, `orderedDocumentIDs`, and `inverseLinksIndex` bit-for-bit identical to SQLite.
extension Notification.Name {
    public static let curioExternalWidgetLockSnapshotSaved = Notification.Name("curio.widgetSnapshot.externalLockSaved")
}

@MainActor
@Observable
public final class CurioVaultSessionStore: CurioShortcutsHostStore {
    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    // MARK: Core Services
    public let storageRootURL: URL
    public let database: CurioDatabase
    public let mediaVault: MediaVault
    public let cipher: SecretFieldCipher
    public let vaultKeyManager: CurioVaultKeyManager
    public let syncKeyring: CurioSyncKeyring
    public let syncCoordinator: CurioSyncCoordinator
    public let catalogService: CatalogService
    public let privacyPolicy: CurioPrivacyPolicy
    @ObservationIgnored private weak var _weakHostDelegate: (any CurioPlatformHostDelegate)?
    @ObservationIgnored private var _strongCustomHostDelegate: (any CurioPlatformHostDelegate)?
    public var hostDelegate: (any CurioPlatformHostDelegate)? {
        get { _weakHostDelegate ?? _strongCustomHostDelegate }
        set {
            _weakHostDelegate = newValue
            if let newValue, !(newValue is any CurioShortcutsHostStore) {
                _strongCustomHostDelegate = newValue
            } else {
                _strongCustomHostDelegate = nil
            }
        }
    }

    // MARK: Hydrated Observable Domain State
    public private(set) var collections: [CollectionSchema] = [] {
        didSet {
            _collectionsByID = Dictionary(uniqueKeysWithValues: collections.map { ($0.id, $0) })
        }
    }
    @ObservationIgnored private var _collectionsByID: [UUID: CollectionSchema] = [:]
    public var collectionsByID: [UUID: CollectionSchema] {
        _ = collections.count
        return _collectionsByID
    }
    public private(set) var picklists: [PicklistDefinition] = []
    public private(set) var fieldsByCollection: [UUID: [FieldDefinition]] = [:]
    public private(set) var savedViews: [SavedViewDefinition] = []
    public private(set) var orderedDocumentIDs: [UUID] = []
    public internal(set) var documentsByID: [UUID: DocumentRecord] = [:]
    public private(set) var inverseLinksIndex: [FormulaEvaluationContext.InverseLinkKey: [UUID]] = [:]

    public var unlockedCollectionIDs: Set<UUID> = []
    /// Indicates whether full-app biometric lock currently shields the workspace (`CurioPrivacyPolicy.shared.isAppLockEnabled`).
    public var isAppLocked: Bool = false
    /// Tracks newly created blank notes that should be auto-discarded if the user exits without adding text or attachments.
    @ObservationIgnored public var ephemeralNewNoteIDs: Set<UUID> = []
    /// Tracks collections unlocked ephemerally via headless Apple Shortcuts biometric auth (`CURIO-010`).
    @ObservationIgnored public var ephemeralShortcutsUnlockedCollectionIDs: Set<UUID> = []
    @ObservationIgnored internal var ephemeralShortcutsAuthorizedCollectionIDs: Set<UUID> = []
    @ObservationIgnored internal var ephemeralShortcutsLoadedVaultKey: Bool = false
    /// Grants ephemeral headless Apple Shortcuts authorization across full-app lock for the active Shortcut turn only.
    @ObservationIgnored internal var ephemeralShortcutsAppUnlocked: Bool = false
    @ObservationIgnored private var shortcutsScopedAccessDepth: Int = 0
    @ObservationIgnored private var ephemeralShortcutsCleanupScheduled: Bool = false
    public var undoDeletedStack: [[DocumentRecord]] = []
    @ObservationIgnored private var undoInboundLinksStack: [[(docID: UUID, fieldID: UUID, oldValue: FieldValue)]] = []
    public var dataRevision: Int = 0
    public private(set) var isClosed: Bool = false
    public internal(set) var activeRemoteImageHydrationCollectionIDs: Set<UUID> = []
    public internal(set) var failedRemoteImageErrorsByURL: [String: String] = [:]
    @ObservationIgnored internal var activeRemoteImageHydrationTasks: [UUID: Task<Int, Never>] = [:]
    /// Tracks Free-tier-capped (`code == 402`) spool entry IDs that have already triggered a Pro Paywall prompt (`SEC-22`).
    @ObservationIgnored public internal(set) var notifiedFreeTierBlockedSpoolEntryIDs: Set<UUID> = []
    @ObservationIgnored private var externalLockNotificationToken: NSObjectProtocol?
    @ObservationIgnored internal var _localCatalogIndex: LocalCatalogIndex?
    @ObservationIgnored public var customRemoteImageFetcher: (@Sendable (URL) async throws -> Data)?

    // MARK: Incremental Graph & Memoized Caches
    @ObservationIgnored private var _cachedFormulaContext: FormulaEvaluationContext?
    @ObservationIgnored internal var documentCountByCollection: [UUID: Int] = [:]
    @ObservationIgnored private var orderedDocumentIDsByCollection: [UUID: [UUID]] = [:]
    @ObservationIgnored private var documentsCacheByCollection: [UUID: [DocumentRecord]] = [:]
    @ObservationIgnored private var orderedPinnedDocumentIDsCache: [UUID] = []
    /// `sourceDocID -> [fieldID: [deduplicatedExistingTargetDocIDs]]`
    @ObservationIgnored private var rawOutboundLinksByDoc: [UUID: [UUID: [UUID]]] = [:]
    /// `targetDocID -> Set<sourceDocID>`
    @ObservationIgnored private var rawInboundSourcesByTargetDoc: [UUID: Set<UUID>] = [:]
    /// Instrumentation counter verifying incremental edits never call `fetchAllDocuments()`.
    @ObservationIgnored public private(set) var fullDatabaseReloadCount: Int = 0

    /// Incrementally maintained pinned document IDs in `orderedDocumentIDs` (`created_at DESC`) order.
    public var orderedPinnedDocumentIDs: [UUID] {
        orderedPinnedDocumentIDsCache
    }

    /// Count of spooled Share Extension items currently paused behind the Free-tier 100-item cap (`SEC-22`).
    public var blockedFreeTierShareSpoolCount: Int {
        notifiedFreeTierBlockedSpoolEntryIDs.count
    }

    /// Resets deduplicated Free-tier paywall tracking so spooled shares can be retried after Pro unlock (`SEC-22`).
    public func resetFreeTierBlockedShareSpoolNotifications() {
        notifiedFreeTierBlockedSpoolEntryIDs.removeAll()
    }

    /// Securely zero-wipes and discards any Share Extension spool items currently paused by the Free-tier cap (`SEC-22`).
    public func discardBlockedFreeTierShareSpoolEntries(spoolQueue: WebClipSpoolQueue = .shared) {
        let blockedIDs = notifiedFreeTierBlockedSpoolEntryIDs
        guard !blockedIDs.isEmpty else { return }

        if let clips = try? spoolQueue.peekWebClipDrafts(enforceOfflineCheck: false) {
            for entry in clips where blockedIDs.contains(entry.payload.id) {
                spoolQueue.acknowledgeProcessedSpoolFile(at: entry.fileURL)
            }
        }
        if let docs = try? spoolQueue.peekDocumentDrafts() {
            for entry in docs where blockedIDs.contains(entry.payload.id) {
                spoolQueue.acknowledgeProcessedSpoolFile(at: entry.fileURL)
            }
        }
        if let notes = try? spoolQueue.peekNoteDrafts() {
            for entry in notes where blockedIDs.contains(entry.payload.id) {
                spoolQueue.acknowledgeProcessedSpoolFile(at: entry.fileURL)
            }
        }
        if let csvs = try? spoolQueue.peekCSVImportDrafts() {
            for entry in csvs where blockedIDs.contains(entry.payload.id) {
                spoolQueue.acknowledgeProcessedSpoolFile(at: entry.fileURL)
            }
        }
        notifiedFreeTierBlockedSpoolEntryIDs.removeAll()
    }

    public var formulaContext: FormulaEvaluationContext {
        if let cached = _cachedFormulaContext {
            return cached
        }
        let hydratedDocs = documentsByID.filter { isCollectionHydrationAllowed($0.value.collectionID) }
        var hydratedInverse: [FormulaEvaluationContext.InverseLinkKey: [UUID]] = [:]
        for (key, sourceIDs) in inverseLinksIndex where hydratedDocs[key.targetDocID] != nil {
            let validSources = sourceIDs.filter { hydratedDocs[$0] != nil }
            if !validSources.isEmpty {
                hydratedInverse[key] = validSources
            }
        }
        let ctx = FormulaEvaluationContext(
            fieldsByCollection: fieldsByCollection,
            documentsByID: hydratedDocs,
            inverseLinksIndex: hydratedInverse
        )
        _cachedFormulaContext = ctx
        return ctx
    }

    public func isCollectionAccessibleInShortcuts(
        _ collection: CollectionSchema,
        authorizedCollectionIDs: Set<UUID> = []
    ) -> Bool {
        guard !shortcutsIsAppLocked else { return false }
        guard isCollectionUnlocked(collection) else { return false }
        switch collection.effectiveShortcutsPolicy {
        case .disabled:
            return false
        case .allowed:
            return true
        case .requireBiometrics:
            return authorizedCollectionIDs.contains(collection.id)
                || ephemeralShortcutsAuthorizedCollectionIDs.contains(collection.id)
        }
    }

    public func shortcutsScopedFormulaContext(
        authorizedCollectionIDs: Set<UUID> = []
    ) -> FormulaEvaluationContext {
        let allowedColIDs = Set(
            collections
                .filter { isCollectionAccessibleInShortcuts($0, authorizedCollectionIDs: authorizedCollectionIDs) }
                .map(\.id)
        )
        let scopedFields = fieldsByCollection.filter { allowedColIDs.contains($0.key) }
        let scopedDocs = documentsByID.filter {
            allowedColIDs.contains($0.value.collectionID) && isCollectionHydrationAllowed($0.value.collectionID)
        }
        var scopedInverse: [FormulaEvaluationContext.InverseLinkKey: [UUID]] = [:]
        for (key, sourceIDs) in inverseLinksIndex where scopedDocs[key.targetDocID] != nil {
            let validSources = sourceIDs.filter { scopedDocs[$0] != nil }
            if !validSources.isEmpty {
                scopedInverse[key] = validSources
            }
        }
        return FormulaEvaluationContext(
            fieldsByCollection: scopedFields,
            documentsByID: scopedDocs,
            inverseLinksIndex: scopedInverse
        )
    }

    public func beginShortcutsScopedAccess() {
        shortcutsScopedAccessDepth += 1
    }

    public func endShortcutsScopedAccess() {
        shortcutsScopedAccessDepth = max(0, shortcutsScopedAccessDepth - 1)
        if shortcutsScopedAccessDepth == 0 {
            performEphemeralShortcutsCleanupNow()
        }
    }

    internal func registerEphemeralShortcutsAuthorization(
        collectionID: UUID,
        unlockedEphemerally: Bool,
        loadedVaultKeyEphemerally: Bool
    ) {
        ephemeralShortcutsAuthorizedCollectionIDs.insert(collectionID)
        if unlockedEphemerally {
            ephemeralShortcutsUnlockedCollectionIDs.insert(collectionID)
        }
        if loadedVaultKeyEphemerally {
            ephemeralShortcutsLoadedVaultKey = true
        }
        scheduleEphemeralShortcutsCleanupIfNeeded()
    }

    internal func scheduleEphemeralShortcutsCleanupIfNeeded() {
        guard !ephemeralShortcutsCleanupScheduled else { return }
        guard !ephemeralShortcutsUnlockedCollectionIDs.isEmpty
            || !ephemeralShortcutsAuthorizedCollectionIDs.isEmpty
            || ephemeralShortcutsLoadedVaultKey
            || ephemeralShortcutsAppUnlocked else {
            return
        }
        ephemeralShortcutsCleanupScheduled = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.ephemeralShortcutsCleanupScheduled = false
            if self.shortcutsScopedAccessDepth > 0 {
                return
            }
            self.performEphemeralShortcutsCleanupNow()
        }
    }

    public func performEphemeralShortcutsCleanupNow() {
        ephemeralShortcutsAppUnlocked = false
        ephemeralShortcutsAuthorizedCollectionIDs.removeAll()
        let toRelock = ephemeralShortcutsUnlockedCollectionIDs
        let shouldLockKey = ephemeralShortcutsLoadedVaultKey
        ephemeralShortcutsUnlockedCollectionIDs.removeAll()
        ephemeralShortcutsLoadedVaultKey = false
        guard !toRelock.isEmpty || shouldLockKey else { return }
        unlockedCollectionIDs.subtract(toRelock)
        if !toRelock.isEmpty {
            undoDeletedStack = undoDeletedStack.compactMap { batch in
                let remaining = batch.filter { !toRelock.contains($0.collectionID) }
                return remaining.isEmpty ? nil : remaining
            }
        }
        #if canImport(CoreGraphics)
        BarcodeEngine.clearRenderCache()
        #endif
        hostDelegate?.vaultSessionDidEvictDecryptedImageCaches()
        if unlockedCollectionIDs.isEmpty {
            vaultKeyManager.lockVolatileSession()
        }
        if !isClosed {
            try? reloadFromDatabase()
        }
    }

    public init(
        storageRootURL: URL,
        databaseFilename: String = "CurioLibrary.sqlite",
        secretStore: SecretStoreProtocol = KeychainSecretStore(),
        vaultKeyManager: CurioVaultKeyManager? = nil,
        cipher: SecretFieldCipher? = nil,
        syncKeyring: CurioSyncKeyring? = nil,
        syncCoordinator: CurioSyncCoordinator? = nil,
        catalogService: CatalogService = CatalogService(),
        privacyPolicy: CurioPrivacyPolicy = .shared,
        sortCollectionsByOrder: Bool = false,
        enforcePersistedAppLockOnInit: Bool = false,
        hostDelegate: (any CurioPlatformHostDelegate)? = nil
    ) throws {
        try FileManager.default.createDirectory(at: storageRootURL, withIntermediateDirectories: true)
        self.storageRootURL = storageRootURL
        self.sortCollectionsByOrder = sortCollectionsByOrder

        let resolvedVault = vaultKeyManager ?? CurioVaultKeyManager(store: secretStore)
        self.vaultKeyManager = resolvedVault
        self.cipher = cipher ?? SecretFieldCipher(store: secretStore, vaultKeyManager: resolvedVault)

        let dbURL = storageRootURL.appendingPathComponent(databaseFilename)
        let mediaURL = storageRootURL.appendingPathComponent("MediaVault", isDirectory: true)
        self.database = try CurioDatabase(databaseURL: dbURL, vaultCipher: resolvedVault)
        self.mediaVault = try MediaVault(rootDirectory: mediaURL)

        let resolvedKeyring = try syncKeyring ?? CurioSyncKeyring(secretStore: secretStore)
        self.syncKeyring = resolvedKeyring
        self.syncCoordinator = syncCoordinator ?? CurioSyncCoordinator(
            database: self.database,
            mediaVault: self.mediaVault,
            vaultKeyManager: resolvedVault,
            keyring: resolvedKeyring
        )
        self.catalogService = catalogService
        self.privacyPolicy = privacyPolicy
        self.hostDelegate = hostDelegate
        let env = ProcessInfo.processInfo.environment
        let procName = ProcessInfo.processInfo.processName
        let isUnderTestRunner = env["XCTestConfigurationFilePath"] != nil
            || env["XCTestBundlePath"] != nil
            || procName.contains("testing-helper")
            || procName == "xctest"
        if (!isUnderTestRunner || enforcePersistedAppLockOnInit) && privacyPolicy.effectiveIsAppLockEnabled {
            self.isAppLocked = true
        }

        try reloadFromDatabase()
        self.externalLockNotificationToken = NotificationCenter.default.addObserver(
            forName: .curioExternalWidgetLockSnapshotSaved,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    guard let self, !self.isClosed, !self.unlockedCollectionIDs.isEmpty else { return }
                    self.lockAllProtectedCollections()
                }
            } else {
                Task { @MainActor [weak self] in
                    guard let self, !self.isClosed, !self.unlockedCollectionIDs.isEmpty else { return }
                    self.lockAllProtectedCollections()
                }
            }
        }
    }

    @ObservationIgnored public var sortCollectionsByOrder: Bool = false

    /// Deterministically closes the underlying SQLite connection + WAL sidecars so directories can be unlinked cleanly.
    public func close() {
        guard !isClosed else { return }
        if let token = externalLockNotificationToken {
            NotificationCenter.default.removeObserver(token)
            externalLockNotificationToken = nil
        }
        for task in activeRemoteImageHydrationTasks.values {
            task.cancel()
        }
        activeRemoteImageHydrationTasks.removeAll()
        _localCatalogIndex?.close()
        _localCatalogIndex = nil
        _strongCustomHostDelegate = nil
        _weakHostDelegate = nil
        database.close()
        isClosed = true
    }

    // MARK: - 4. Full Database Reload & Graph Index Hydration

    public func reloadFromDatabase() throws {
        var loadedCollections = try database.fetchAllCollections()
        if sortCollectionsByOrder {
            loadedCollections.sort { $0.sortOrder < $1.sortOrder }
        }
        let loadedPicklists = try database.fetchAllPicklists()
        let loadedFields = try database.fetchAllFields()
        let loadedViews = try database.fetchAllSavedViews()
        let (loadedDocs, invIdx) = try database.fetchAllDocuments(unlockedCollectionIDs: unlockedCollectionIDs)

        self.collections = loadedCollections
        self.picklists = loadedPicklists
        self.fieldsByCollection = Dictionary(grouping: loadedFields, by: \.collectionID)
            .mapValues { $0.sorted { $0.sortOrder < $1.sortOrder } }
        self.savedViews = loadedViews
        self.orderedDocumentIDs = loadedDocs.map(\.id)
        self.documentsByID = Dictionary(uniqueKeysWithValues: loadedDocs.map { ($0.id, $0) })
        self.inverseLinksIndex = invIdx

        rebuildInMemoryMetadataCaches()
        scrubSavedBarcodesOnDiskIfNeeded()
        invalidateFormulaContextAndBumpRevision()
        fullDatabaseReloadCount &+= 1
    }

    private func rebuildInMemoryMetadataCaches() {
        var counts: [UUID: Int] = [:]
        var idsByCol: [UUID: [UUID]] = [:]
        var pinnedIDs: [UUID] = []
        var outbound: [UUID: [UUID: [UUID]]] = [:]
        var inbound: [UUID: Set<UUID>] = [:]

        for id in orderedDocumentIDs {
            guard let doc = documentsByID[id] else { continue }
            counts[doc.collectionID, default: 0] += 1
            idsByCol[doc.collectionID, default: []].append(id)
            if doc.isFavorite {
                pinnedIDs.append(id)
            }
            var docOut: [UUID: [UUID]] = [:]
            for (fid, val) in doc.values {
                let targets = extractDedupedExistingTargets(from: val, additionalExistingID: nil)
                if !targets.isEmpty {
                    docOut[fid] = targets
                    for t in targets {
                        inbound[t, default: []].insert(doc.id)
                    }
                }
            }
            if !docOut.isEmpty {
                outbound[doc.id] = docOut
            }
        }

        self.documentCountByCollection = counts
        self.orderedDocumentIDsByCollection = idsByCol
        self.orderedPinnedDocumentIDsCache = pinnedIDs
        self.documentsCacheByCollection.removeAll(keepingCapacity: true)
        self.rawOutboundLinksByDoc = outbound
        self.rawInboundSourcesByTargetDoc = inbound
    }

    private func invalidateFormulaContextAndBumpRevision() {
        _cachedFormulaContext = nil
        dataRevision &+= 1
    }

    // MARK: - 5. Fast O(1) / O(edges) Incremental Document & Schema Operations

    public func isCollectionUnlocked(_ collection: CollectionSchema) -> Bool {
        !collection.isLocked || (unlockedCollectionIDs.contains(collection.id) && vaultKeyManager.isVaultKeyAvailable)
    }

    private func isCollectionHydrationAllowed(_ colID: UUID) -> Bool {
        guard let col = collections.first(where: { $0.id == colID }), col.isLocked else {
            return true
        }
        return unlockedCollectionIDs.contains(colID) && vaultKeyManager.isVaultKeyAvailable
    }

    public func totalDocumentCount(in collectionID: UUID) -> Int {
        documentCountByCollection[collectionID] ?? 0
    }

    public func fields(for collectionID: UUID) -> [FieldDefinition] {
        fieldsByCollection[collectionID] ?? []
    }

    public func documents(in collectionID: UUID) -> [DocumentRecord] {
        if let cached = documentsCacheByCollection[collectionID] {
            return cached
        }
        guard let ids = orderedDocumentIDsByCollection[collectionID], !ids.isEmpty else {
            return []
        }
        var result: [DocumentRecord] = []
        result.reserveCapacity(ids.count)
        for id in ids {
            if let doc = documentsByID[id] {
                result.append(doc)
            }
        }
        documentsCacheByCollection[collectionID] = result
        return result
    }

    public func resolvedOptions(for field: FieldDefinition) -> [PicklistOption] {
        if let listID = field.configuration.sharedPicklistID,
           let shared = picklists.first(where: { $0.id == listID }) {
            return shared.options.sorted { $0.sortOrder < $1.sortOrder }
        }
        return field.configuration.inlineOptions.sorted { $0.sortOrder < $1.sortOrder }
    }

    /// Persists a single document (`insert` or `update`) to SQLite and updates `documentsByID`, `orderedDocumentIDs`,
    /// `documentCountByCollection`, and `inverseLinksIndex` incrementally in `<2ms` without calling `fetchAllDocuments()`.
    @discardableResult
    public func upsertDocument(
        _ rawDocument: DocumentRecord,
        editedFieldIDs: Set<UUID>? = nil,
        scheduleSync: Bool = true
    ) throws -> DocumentRecord {
        guard let col = collections.first(where: { $0.id == rawDocument.collectionID }) else {
            throw CurioDatabaseError.executionFailed("Target collection does not exist.")
        }
        let colFields = fieldsByCollection[col.id] ?? []
        let existing = documentsByID[rawDocument.id]

        var docToPersist = rawDocument
        if let existing {
            docToPersist.createdAt = existing.createdAt
        } else {
            docToPersist.createdAt = Date(timeIntervalSince1970: rawDocument.createdAt.timeIntervalSince1970)
        }
        docToPersist.updatedAt = Date(timeIntervalSince1970: rawDocument.updatedAt.timeIntervalSince1970)

        var changedFields: Set<UUID> = editedFieldIDs ?? {
            let prev = existing?.values ?? [:]
            var diff = Set<UUID>()
            for fid in Set(prev.keys).union(docToPersist.values.keys) where prev[fid] != docToPersist.values[fid] {
                diff.insert(fid)
            }
            return diff
        }()
        if existing?.normalizedPageBodyMarkdown != docToPersist.normalizedPageBodyMarkdown {
            changedFields.insert(DocumentRecord.pageBodyFieldID)
        }

        try database.upsertDocument(docToPersist, collectionFields: colFields, collectionIsLocked: col.isLocked)
        if !changedFields.isEmpty {
            syncCoordinator.recordLocalFieldEdits(docID: docToPersist.id, editedFieldIDs: changedFields)
        }

        let hydrated = applyIncrementalDocumentUpsertInMemory(docToPersist, collectionFields: colFields)
        if col.containerKind == .collection,
           !col.isLocked,
           colFields.contains(where: { $0.kind == .barcode || ($0.kind == .group && $0.configuration.groupItemKind == .barcode) }) {
            syncDocumentBarcodesToSavedStudio(documentID: hydrated.id)
        }
        if scheduleSync {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
        return hydrated
    }

    public func updateDocumentValue(
        docID: UUID,
        fieldID: UUID,
        value: FieldValue,
        scheduleSync: Bool = true
    ) throws {
        guard var doc = documentsByID[docID] else { return }
        if value.isEmpty {
            doc.values.removeValue(forKey: fieldID)
        } else {
            doc.values[fieldID] = value
        }
        doc.updatedAt = Date()
        _ = try upsertDocument(doc, editedFieldIDs: [fieldID], scheduleSync: scheduleSync)
    }

    @discardableResult
    public func createDocument(
        in collectionID: UUID,
        initialValues: [UUID: FieldValue] = [:],
        defaultTitle: String? = "New Document",
        autoSelectFirstOption: Bool = true,
        isFavorite: Bool = false,
        scheduleSync: Bool = true
    ) throws -> DocumentRecord? {
        guard collections.contains(where: { $0.id == collectionID }) else { return nil }
        let currentCount = totalDocumentCount(in: collectionID)
        if let delegate = hostDelegate, !delegate.vaultSessionCanInsertDocuments(currentCountInCollection: currentCount, adding: 1) {
            delegate.vaultSessionDidHitFreeTierLimit()
            return nil
        }

        let colFields = fieldsByCollection[collectionID] ?? []
        var vals = initialValues
        if let defaultTitle,
           let titleField = colFields.first(where: \.isPrimaryTitle),
           vals[titleField.id] == nil {
            vals[titleField.id] = .text(defaultTitle)
        }
        if autoSelectFirstOption,
           let statusField = colFields.first(where: { $0.kind == .select }),
           vals[statusField.id] == nil,
           let firstOpt = resolvedOptions(for: statusField).first {
            vals[statusField.id] = .select(firstOpt.name)
        }

        let doc = DocumentRecord(
            collectionID: collectionID,
            isFavorite: isFavorite,
            values: vals
        )
        return try upsertDocument(doc, editedFieldIDs: Set(vals.keys), scheduleSync: scheduleSync)
    }

    public func toggleFavorite(docID: UUID, scheduleSync: Bool = true) throws {
        guard var doc = documentsByID[docID] else { return }
        doc.isFavorite.toggle()
        doc.updatedAt = Date()
        _ = try upsertDocument(doc, editedFieldIDs: [], scheduleSync: scheduleSync)
    }

    @discardableResult
    public func duplicateDocument(docID: UUID, scheduleSync: Bool = true) throws -> DocumentRecord? {
        guard let original = documentsByID[docID],
              let col = collections.first(where: { $0.id == original.collectionID }) else {
            return nil
        }
        let currentCount = totalDocumentCount(in: col.id)
        if let delegate = hostDelegate, !delegate.vaultSessionCanInsertDocuments(currentCountInCollection: currentCount, adding: 1) {
            delegate.vaultSessionDidHitFreeTierLimit()
            return nil
        }

        let colFields = fieldsByCollection[col.id] ?? []
        let newDocID = UUID()
        var clonedValues: [UUID: FieldValue] = [:]
        for (fid, val) in original.values {
            let rebound = cipher.rebindSecretValue(
                val,
                fromCollectionID: col.id,
                fromDocID: original.id,
                fromFieldID: fid,
                toCollectionID: col.id,
                toDocID: newDocID,
                toFieldID: fid
            )
            if !rebound.isEmpty {
                clonedValues[fid] = rebound
            }
        }
        if let titleField = colFields.first(where: \.isPrimaryTitle),
           case .text(let t) = clonedValues[titleField.id],
           !t.isEmpty {
            clonedValues[titleField.id] = .text("\(t) Copy")
        }
        let copy = DocumentRecord(
            id: newDocID,
            collectionID: col.id,
            isFavorite: original.isFavorite,
            coverBanner: original.coverBanner,
            coverDisplaySize: original.coverDisplaySize,
            cardStyle: original.cardStyle,
            cardPreviewMode: original.cardPreviewMode,
            cardPreviewFieldID: original.cardPreviewFieldID,
            pageBodyMarkdown: original.pageBodyMarkdown,
            values: clonedValues
        )
        var duplicateEditedIDs = Set(clonedValues.keys)
        if copy.hasPageBody {
            duplicateEditedIDs.insert(DocumentRecord.pageBodyFieldID)
        }
        return try upsertDocument(copy, editedFieldIDs: duplicateEditedIDs, scheduleSync: scheduleSync)
    }

    /// Updates the unified rich Markdown & Checklist Page Body on any collection item (`Item 3A`).
    @discardableResult
    public func updateDocumentPageBody(
        _ markdown: String?,
        for docID: UUID,
        scheduleSync: Bool = true
    ) throws -> DocumentRecord? {
        guard var doc = documentsByID[docID] else { return nil }
        let cleaned = DocumentRecord.cleanPageBody(markdown)
        guard doc.normalizedPageBodyMarkdown != cleaned else { return doc }
        doc.pageBodyMarkdown = cleaned
        doc.updatedAt = Date()
        return try upsertDocument(doc, editedFieldIDs: [DocumentRecord.pageBodyFieldID], scheduleSync: scheduleSync)
    }

    /// Toggles a checklist line (`- [ ]` / `- [x]` / `○` / `◉`) inside a collection item's Page Body (`Item 3A`).
    @discardableResult
    public func toggleDocumentPageBodyChecklist(
        lineIndex: Int,
        for docID: UUID,
        scheduleSync: Bool = true
    ) throws -> DocumentRecord? {
        guard let doc = documentsByID[docID],
              let current = doc.normalizedPageBodyMarkdown else { return nil }
        let next = CurioNoteMarkdownEngine.toggleChecklistLine(in: current, lineIndex: lineIndex)
        guard next != current else { return doc }
        return try updateDocumentPageBody(next, for: docID, scheduleSync: scheduleSync)
    }

    public func regenerateShortID(docID: UUID, scheduleSync: Bool = true) throws {
        guard var doc = documentsByID[docID] else { return }
        let existingShortIDs = Set(documentsByID.values.map(\.shortID))
        var candidate = DocumentRecord.generateRandomShortID()
        while existingShortIDs.contains(candidate) {
            candidate = DocumentRecord.generateRandomShortID()
        }
        doc.shortID = candidate
        doc.updatedAt = Date()
        _ = try upsertDocument(doc, editedFieldIDs: [], scheduleSync: scheduleSync)
    }

    /// Deletes documents in SQLite and updates `documentsByID`, `orderedDocumentIDs`, `documentCountByCollection`,
    /// cascading inbound `document_links`, and `inverseLinksIndex` incrementally in `<2ms`.
    public func deleteDocuments(
        ids: [UUID],
        recordUndo: Bool = true,
        scheduleSync: Bool = true
    ) throws {
        let snapshots = ids.compactMap { documentsByID[$0] }
        guard !snapshots.isEmpty else { return }
        let validIDs = snapshots.map(\.id)
        let deletedSet = Set(validIDs)

        var inboundMutations: [(docID: UUID, fieldID: UUID, oldValue: FieldValue)] = []
        if recordUndo {
            for doc in documentsByID.values where !deletedSet.contains(doc.id) {
                for (fid, val) in doc.values {
                    let referencesDeleted: Bool
                    switch val {
                    case .documentRef(let t):
                        referencesDeleted = deletedSet.contains(t)
                    case .documentRefs(let arr):
                        referencesDeleted = arr.contains(where: { deletedSet.contains($0) })
                    case .group(let slots):
                        referencesDeleted = slots.contains { slot in
                            if case .documentRef(let t) = slot { return deletedSet.contains(t) }
                            if case .documentRefs(let arr) = slot { return arr.contains(where: { deletedSet.contains($0) }) }
                            return false
                        }
                    default:
                        referencesDeleted = false
                    }
                    if referencesDeleted {
                        inboundMutations.append((doc.id, fid, val))
                    }
                }
            }
        }

        try database.deleteDocuments(ids: validIDs)
        if recordUndo {
            undoDeletedStack.append(snapshots)
            undoInboundLinksStack.append(inboundMutations)
        }

        applyIncrementalDocumentDeletesInMemory(deletedIDs: deletedSet)
        purgeSavedBarcodes(forDocumentIDs: deletedSet)
        if scheduleSync {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
    }

    @discardableResult
    public func undoLastDelete(scheduleSync: Bool = true) throws -> [DocumentRecord] {
        guard let batch = undoDeletedStack.popLast(), !batch.isEmpty else { return [] }
        let savedInbound = undoInboundLinksStack.popLast() ?? []
        let lockedIDs = Set(collections.filter(\.isLocked).map(\.id))
        try database.bulkUpsertDocuments(
            batch,
            fieldsByCollection: fieldsByCollection,
            lockedCollectionIDs: lockedIDs
        )
        // First insert scalar records so cross-batch links resolve, then finalize link hydration
        for doc in batch {
            let colFields = fieldsByCollection[doc.collectionID] ?? []
            var withoutLinks = doc
            withoutLinks.values = doc.values.filter { _, v in
                if case .documentRef = v { return false }
                if case .documentRefs = v { return false }
                return true
            }
            _ = applyIncrementalDocumentUpsertInMemory(withoutLinks, collectionFields: colFields)
        }
        var restored: [DocumentRecord] = []
        for doc in batch {
            let colFields = fieldsByCollection[doc.collectionID] ?? []
            restored.append(applyIncrementalDocumentUpsertInMemory(doc, collectionFields: colFields))
        }
        if !savedInbound.isEmpty {
            var touchedReferrers: [UUID: DocumentRecord] = [:]
            for entry in savedInbound {
                if var refDoc = touchedReferrers[entry.docID] ?? documentsByID[entry.docID] {
                    refDoc.values[entry.fieldID] = entry.oldValue
                    touchedReferrers[entry.docID] = refDoc
                }
            }
            for (_, refDoc) in touchedReferrers {
                let refFields = fieldsByCollection[refDoc.collectionID] ?? []
                let isLockedCol = lockedIDs.contains(refDoc.collectionID)
                _ = try? database.upsertDocument(refDoc, collectionFields: refFields, collectionIsLocked: isLockedCol)
                _ = applyIncrementalDocumentUpsertInMemory(refDoc, collectionFields: refFields)
            }
        }
        if scheduleSync {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
        return restored
    }

    // MARK: - 6. Incremental Graph Maintenance Internals (Bit-for-Bit SQLite Parity)

    internal func applyIncrementalDocumentUpsertInMemory(
        _ persistedDoc: DocumentRecord,
        collectionFields: [FieldDefinition]
    ) -> DocumentRecord {
        let docID = persistedDoc.id
        let previousDoc = documentsByID[docID]
        var touchedInverseKeys = Set<FormulaEvaluationContext.InverseLinkKey>()

        // 1. Remove previous outbound links of `docID`
        if let oldOut = rawOutboundLinksByDoc.removeValue(forKey: docID) {
            for (fid, oldTargets) in oldOut {
                for t in oldTargets {
                    rawInboundSourcesByTargetDoc[t]?.remove(docID)
                    if rawInboundSourcesByTargetDoc[t]?.isEmpty == true {
                        rawInboundSourcesByTargetDoc.removeValue(forKey: t)
                    }
                    touchedInverseKeys.insert(
                        FormulaEvaluationContext.InverseLinkKey(targetDocID: t, sourceFieldID: fid)
                    )
                }
            }
        }

        // 2. Normalize values & outbound links identically to `SQLiteDatabase.fetchAllDocumentsLocked`
        let fieldsByID = Dictionary(uniqueKeysWithValues: collectionFields.map { ($0.id, $0) })
        let hydrationAllowed = isCollectionHydrationAllowed(persistedDoc.collectionID)
        var normalizedValues: [UUID: FieldValue] = [:]
        var newOutbound: [UUID: [UUID]] = [:]

        if hydrationAllowed {
            for (fid, rawVal) in persistedDoc.values {
                guard let field = fieldsByID[fid], !rawVal.isEmpty else { continue }
                switch rawVal {
                case .documentRef(let targetID):
                    if targetID == docID || documentsByID[targetID] != nil {
                        normalizedValues[fid] = .documentRef(targetID)
                        newOutbound[fid] = [targetID]
                    }
                case .documentRefs(let targetIDs):
                    var seen = Set<UUID>()
                    var deduped: [UUID] = []
                    for t in targetIDs where (t == docID || documentsByID[t] != nil) && seen.insert(t).inserted {
                        deduped.append(t)
                    }
                    if !deduped.isEmpty {
                        normalizedValues[fid] = .documentRefs(deduped)
                        newOutbound[fid] = deduped
                    }
                case .group(let items):
                    let normItems = items.map { item in
                        normalizeScalarFieldValue(item, expectedKind: field.configuration.groupItemKind ?? .text)
                    }
                    normalizedValues[fid] = .group(normItems)
                    var seen = Set<UUID>()
                    var groupTargets: [UUID] = []
                    for item in normItems {
                        if case .documentRef(let t) = item,
                           (t == docID || documentsByID[t] != nil),
                           seen.insert(t).inserted {
                            groupTargets.append(t)
                        }
                    }
                    if !groupTargets.isEmpty {
                        newOutbound[fid] = groupTargets
                    }
                default:
                    normalizedValues[fid] = normalizeScalarFieldValue(rawVal, expectedKind: field.kind)
                }
            }
        }

        var finalDoc = persistedDoc
        finalDoc.values = normalizedValues
        documentsByID[docID] = finalDoc

        // 3. Maintain `documentCountByCollection`, `orderedDocumentIDs`, per-collection & pinned caches (`ORDER BY created_at DESC`)
        if let prev = previousDoc {
            if prev.collectionID != finalDoc.collectionID {
                documentCountByCollection[prev.collectionID] = max(0, (documentCountByCollection[prev.collectionID] ?? 1) - 1)
                documentCountByCollection[finalDoc.collectionID, default: 0] += 1
                orderedDocumentIDsByCollection[prev.collectionID]?.removeAll { $0 == docID }
                documentsCacheByCollection.removeValue(forKey: prev.collectionID)
                insertDocID(docID, createdAt: finalDoc.createdAt, into: &orderedDocumentIDsByCollection[finalDoc.collectionID, default: []])
            }
            documentsCacheByCollection.removeValue(forKey: finalDoc.collectionID)
            if prev.isFavorite != finalDoc.isFavorite {
                if finalDoc.isFavorite {
                    insertDocID(docID, createdAt: finalDoc.createdAt, into: &orderedPinnedDocumentIDsCache)
                } else {
                    orderedPinnedDocumentIDsCache.removeAll { $0 == docID }
                }
            }
        } else {
            documentCountByCollection[finalDoc.collectionID, default: 0] += 1
            insertIntoOrderedDocumentIDs(docID, createdAt: finalDoc.createdAt)
        }

        // 4. Register new outbound links & recompute only touched `InverseLinkKey` entries
        if !newOutbound.isEmpty {
            rawOutboundLinksByDoc[docID] = newOutbound
            for (fid, targets) in newOutbound {
                for t in targets {
                    rawInboundSourcesByTargetDoc[t, default: []].insert(docID)
                    touchedInverseKeys.insert(
                        FormulaEvaluationContext.InverseLinkKey(targetDocID: t, sourceFieldID: fid)
                    )
                }
            }
        }

        for key in touchedInverseKeys {
            refreshInverseIndexEntry(for: key)
        }

        invalidateFormulaContextAndBumpRevision()
        return finalDoc
    }

    private func applyIncrementalDocumentDeletesInMemory(deletedIDs: Set<UUID>) {
        guard !deletedIDs.isEmpty else { return }
        var touchedInverseKeys = Set<FormulaEvaluationContext.InverseLinkKey>()

        // 1. Cascade delete inbound `document_links` on surviving source documents pointing to any deleted target!
        var affectedSurvivingSources = Set<UUID>()
        for delTarget in deletedIDs {
            if let sources = rawInboundSourcesByTargetDoc.removeValue(forKey: delTarget) {
                for s in sources where !deletedIDs.contains(s) {
                    affectedSurvivingSources.insert(s)
                }
            }
        }

        for sourceID in affectedSurvivingSources {
            guard var sourceDoc = documentsByID[sourceID] else { continue }
            var outMap = rawOutboundLinksByDoc[sourceID] ?? [:]
            var docChanged = false

            for (fid, targets) in outMap {
                if targets.contains(where: { deletedIDs.contains($0) }) {
                    let filtered = targets.filter { !deletedIDs.contains($0) }
                    if filtered.isEmpty {
                        outMap.removeValue(forKey: fid)
                    } else {
                        outMap[fid] = filtered
                    }
                    for t in deletedIDs {
                        touchedInverseKeys.insert(
                            FormulaEvaluationContext.InverseLinkKey(targetDocID: t, sourceFieldID: fid)
                        )
                    }
                    switch sourceDoc.values[fid] {
                    case .documentRef(let t) where deletedIDs.contains(t):
                        sourceDoc.values.removeValue(forKey: fid)
                        docChanged = true
                    case .documentRefs(let arr):
                        let rem = arr.filter { !deletedIDs.contains($0) }
                        if rem.isEmpty {
                            sourceDoc.values.removeValue(forKey: fid)
                        } else {
                            sourceDoc.values[fid] = .documentRefs(rem)
                        }
                        docChanged = true
                    case .group(let items):
                        let remItems = items.filter { item in
                            if case .documentRef(let t) = item {
                                return !deletedIDs.contains(t)
                            }
                            return true
                        }
                        if remItems.count != items.count {
                            if remItems.isEmpty {
                                sourceDoc.values.removeValue(forKey: fid)
                            } else {
                                sourceDoc.values[fid] = .group(remItems)
                            }
                            docChanged = true
                        }
                    default:
                        break
                    }
                }
            }

            if outMap.isEmpty {
                rawOutboundLinksByDoc.removeValue(forKey: sourceID)
            } else {
                rawOutboundLinksByDoc[sourceID] = outMap
            }
            if docChanged {
                documentsByID[sourceID] = sourceDoc
                documentsCacheByCollection.removeValue(forKey: sourceDoc.collectionID)
            }
        }

        // 2. Remove outbound links owned by the deleted documents themselves
        var touchedCollectionIDs = Set<UUID>()
        var removedAnyPinned = false
        for delID in deletedIDs {
            if let outMap = rawOutboundLinksByDoc.removeValue(forKey: delID) {
                for (fid, targets) in outMap {
                    for t in targets {
                        rawInboundSourcesByTargetDoc[t]?.remove(delID)
                        if rawInboundSourcesByTargetDoc[t]?.isEmpty == true {
                            rawInboundSourcesByTargetDoc.removeValue(forKey: t)
                        }
                        touchedInverseKeys.insert(
                            FormulaEvaluationContext.InverseLinkKey(targetDocID: t, sourceFieldID: fid)
                        )
                    }
                }
            }
            if let removed = documentsByID.removeValue(forKey: delID) {
                touchedCollectionIDs.insert(removed.collectionID)
                if removed.isFavorite {
                    removedAnyPinned = true
                }
                documentCountByCollection[removed.collectionID] = max(
                    0,
                    (documentCountByCollection[removed.collectionID] ?? 1) - 1
                )
            }
        }

        orderedDocumentIDs.removeAll { deletedIDs.contains($0) }
        for colID in touchedCollectionIDs {
            orderedDocumentIDsByCollection[colID]?.removeAll { deletedIDs.contains($0) }
            documentsCacheByCollection.removeValue(forKey: colID)
        }
        if removedAnyPinned {
            orderedPinnedDocumentIDsCache.removeAll { deletedIDs.contains($0) }
        }

        // 3. Remove deleted target keys and refresh surviving touched keys in `inverseLinksIndex`
        for key in Array(inverseLinksIndex.keys) where deletedIDs.contains(key.targetDocID) {
            inverseLinksIndex.removeValue(forKey: key)
            touchedInverseKeys.remove(key)
        }
        for key in touchedInverseKeys where !deletedIDs.contains(key.targetDocID) {
            refreshInverseIndexEntry(for: key)
        }

        invalidateFormulaContextAndBumpRevision()
    }

    private func refreshInverseIndexEntry(for key: FormulaEvaluationContext.InverseLinkKey) {
        guard let targetDoc = documentsByID[key.targetDocID],
              isCollectionHydrationAllowed(targetDoc.collectionID),
              let candidateSources = rawInboundSourcesByTargetDoc[key.targetDocID],
              !candidateSources.isEmpty else {
            inverseLinksIndex.removeValue(forKey: key)
            return
        }

        var ranked: [(pos: Int, uuidUpper: String, id: UUID)] = []
        for sourceID in candidateSources {
            guard let sourceDoc = documentsByID[sourceID],
                  isCollectionHydrationAllowed(sourceDoc.collectionID),
                  let targets = rawOutboundLinksByDoc[sourceID]?[key.sourceFieldID],
                  let pos = targets.firstIndex(of: key.targetDocID) else {
                continue
            }
            ranked.append((pos, sourceID.uuidString, sourceID))
        }

        if ranked.isEmpty {
            inverseLinksIndex.removeValue(forKey: key)
        } else {
            ranked.sort {
                if $0.pos != $1.pos { return $0.pos < $1.pos }
                return $0.uuidUpper < $1.uuidUpper
            }
            inverseLinksIndex[key] = ranked.map(\.id)
        }
    }

    internal func insertIntoOrderedDocumentIDs(_ docID: UUID, createdAt: Date) {
        insertDocID(docID, createdAt: createdAt, into: &orderedDocumentIDs)
        if let doc = documentsByID[docID] {
            insertDocID(docID, createdAt: createdAt, into: &orderedDocumentIDsByCollection[doc.collectionID, default: []])
            documentsCacheByCollection.removeValue(forKey: doc.collectionID)
            if doc.isFavorite {
                insertDocID(docID, createdAt: createdAt, into: &orderedPinnedDocumentIDsCache)
            }
        }
    }

    private func insertDocID(_ docID: UUID, createdAt: Date, into list: inout [UUID]) {
        if let firstID = list.first,
           let firstDoc = documentsByID[firstID],
           firstDoc.createdAt < createdAt {
            list.insert(docID, at: 0)
            return
        }
        if let firstOlderIdx = list.firstIndex(where: { existingID in
            guard let existing = documentsByID[existingID] else { return false }
            return existing.createdAt < createdAt
        }) {
            list.insert(docID, at: firstOlderIdx)
        } else {
            list.append(docID)
        }
    }

    private func normalizeScalarFieldValue(_ value: FieldValue, expectedKind: FieldKind) -> FieldValue {
        switch value {
        case .date(let d):
            return .date(Date(timeIntervalSince1970: d.timeIntervalSince1970))
        case .currency(let dec):
            let str = FieldValue.canonicalDecimalString(dec)
            if let canonical = Decimal(string: str, locale: Self.posixLocale), !canonical.isNaN {
                return .currency(canonical)
            }
            return .currency(dec)
        case .decimal(let d) where expectedKind == .currency:
            if let dec = FieldValue.exactDecimal(from: d) {
                return .currency(dec)
            }
            return value
        case .text(let s) where expectedKind == .address:
            let parsed = AddressFieldValue.parse(from: s)
            return parsed.isEmpty ? .empty : .address(parsed)
        case .address(let addr):
            return addr.isEmpty ? .empty : .address(addr)
        default:
            return value
        }
    }

    private func extractDedupedExistingTargets(from val: FieldValue, additionalExistingID: UUID?) -> [UUID] {
        var seen = Set<UUID>()
        var out: [UUID] = []
        switch val {
        case .documentRef(let t):
            if t == additionalExistingID || documentsByID[t] != nil {
                out.append(t)
            }
        case .documentRefs(let arr):
            for t in arr where (t == additionalExistingID || documentsByID[t] != nil) && seen.insert(t).inserted {
                out.append(t)
            }
        case .group(let items):
            for item in items {
                if case .documentRef(let t) = item,
                   (t == additionalExistingID || documentsByID[t] != nil),
                   seen.insert(t).inserted {
                    out.append(t)
                }
            }
        default:
            break
        }
        return out
    }

    // MARK: - 7. Schema, Picklist & SavedView Operations

    public func isDescendantCollection(_ candidateID: UUID, of ancestorID: UUID) -> Bool {
        if candidateID == ancestorID { return true }
        let byID = Dictionary(uniqueKeysWithValues: collections.map { ($0.id, $0) })
        var visited: Set<UUID> = [ancestorID]
        var cursor = byID[candidateID]?.parentID
        while let current = cursor {
            if current == ancestorID { return true }
            guard visited.insert(current).inserted else { break }
            cursor = byID[current]?.parentID
        }
        return false
    }

    public func updateCollection(_ updated: CollectionSchema, scheduleSync: Bool = true) throws {
        if let pid = updated.parentID, (pid == updated.id || isDescendantCollection(pid, of: updated.id)) {
            throw NSError(
                domain: "CurioDatabase",
                code: 409,
                userInfo: [NSLocalizedDescriptionKey: "Cannot move \"\(updated.name)\" inside itself or one of its own sub-collections."]
            )
        }
        let wasLocked = collections.first(where: { $0.id == updated.id })?.isLocked ?? false
        let sessionUnlocked = unlockedCollectionIDs.contains(updated.id)
        var copy = updated
        copy.updatedAt = Date(timeIntervalSince1970: Date().timeIntervalSince1970)

        if wasLocked != copy.isLocked {
            if copy.isLocked {
                _ = try vaultKeyManager.resolveOrCreateActiveKey()
            }
            let colFields = fieldsByCollection[copy.id] ?? []
            try database.transitionCollectionLockState(
                copy,
                fields: colFields,
                isCollectionSessionUnlocked: sessionUnlocked
            )
            syncMediaEncryptionStateForAllCollections(overridingCollection: copy)
            if copy.isLocked {
                let lockedDocIDs = Set(documentsByID.values.filter { $0.collectionID == copy.id }.map(\.id))
                purgeSavedBarcodes(forDocumentIDs: lockedDocIDs)
                unlockedCollectionIDs.insert(copy.id)
                try? database.compactAndWipeFreeSpace()
            }
            try reloadFromDatabase()
        } else {
            // Fast path: renaming/updating an unlocked (or unchanged lock-state) collection NEVER rewrites all documents!
            try database.upsertCollection(copy)
            if let idx = collections.firstIndex(where: { $0.id == copy.id }) {
                collections[idx] = copy
            } else {
                collections.append(copy)
            }
            if sortCollectionsByOrder {
                collections.sort { $0.sortOrder < $1.sortOrder }
            }
            invalidateFormulaContextAndBumpRevision()
        }

        if scheduleSync {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
    }

    public func deleteCollection(_ id: UUID, scheduleSync: Bool = true) throws {
        activeRemoteImageHydrationTasks.removeValue(forKey: id)?.cancel()
        activeRemoteImageHydrationCollectionIDs.remove(id)
        try database.deleteCollection(id: id)
        unlockedCollectionIDs.remove(id)
        ephemeralShortcutsUnlockedCollectionIDs.remove(id)
        ephemeralShortcutsAuthorizedCollectionIDs.remove(id)
        undoDeletedStack = undoDeletedStack.compactMap { batch in
            let rem = batch.filter { $0.collectionID != id }
            return rem.isEmpty ? nil : rem
        }
        let docIDsInCol = Set(documentsByID.values.filter { $0.collectionID == id }.map(\.id))
        if !docIDsInCol.isEmpty {
            ephemeralNewNoteIDs.subtract(docIDsInCol)
            applyIncrementalDocumentDeletesInMemory(deletedIDs: docIDsInCol)
            purgeSavedBarcodes(forDocumentIDs: docIDsInCol)
        }
        collections.removeAll { $0.id == id }
        for idx in collections.indices where collections[idx].parentID == id {
            collections[idx].parentID = nil
        }
        fieldsByCollection.removeValue(forKey: id)
        savedViews.removeAll { $0.collectionID == id }
        documentCountByCollection.removeValue(forKey: id)
        invalidateFormulaContextAndBumpRevision()
        syncShareTargetCatalogToSpool()
        if scheduleSync {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
    }

    public func savePicklist(_ list: PicklistDefinition, scheduleSync: Bool = true) throws {
        try database.upsertPicklist(list)
        if let idx = picklists.firstIndex(where: { $0.id == list.id }) {
            picklists[idx] = list
        } else {
            picklists.append(list)
        }
        picklists.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        invalidateFormulaContextAndBumpRevision()
        if scheduleSync {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
    }

    public func deletePicklist(_ id: UUID, scheduleSync: Bool = true) throws {
        try database.deletePicklist(id: id)
        picklists.removeAll { $0.id == id }
        invalidateFormulaContextAndBumpRevision()
        if scheduleSync {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
    }

    public func saveField(_ field: FieldDefinition, scheduleSync: Bool = true) throws {
        var normalized = field
        if normalized.isPrimaryTitle {
            normalized.isSubtitle = false
            normalized.showInTable = true
            normalized.showInCard = true
        }
        var arr = fieldsByCollection[normalized.collectionID] ?? []
        if normalized.isPrimaryTitle {
            for idx in arr.indices where arr[idx].id != normalized.id && arr[idx].isPrimaryTitle {
                arr[idx].isPrimaryTitle = false
                try database.upsertField(arr[idx])
            }
        }
        try database.upsertField(normalized)
        if let idx = arr.firstIndex(where: { $0.id == normalized.id }) {
            arr[idx] = normalized
        } else {
            arr.append(normalized)
        }
        arr.sort { $0.sortOrder < $1.sortOrder }
        fieldsByCollection[normalized.collectionID] = arr
        invalidateFormulaContextAndBumpRevision()
        if normalized.kind == .image || (normalized.kind == .group && normalized.configuration.groupItemKind == .image) {
            scheduleBackgroundRemoteImageHydrationIfOnline(in: normalized.collectionID)
        }
        if scheduleSync {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
    }

    public func reorderFields(in collectionID: UUID, orderedFields: [FieldDefinition], scheduleSync: Bool = true) throws {
        var updatedList: [FieldDefinition] = []
        for (idx, var f) in orderedFields.enumerated() where f.collectionID == collectionID {
            f.sortOrder = idx
            try database.upsertField(f)
            updatedList.append(f)
        }
        fieldsByCollection[collectionID] = updatedList
        invalidateFormulaContextAndBumpRevision()
        if scheduleSync {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
    }

    public func deleteField(_ fieldID: UUID, scheduleSync: Bool = true) throws {
        try database.deleteField(id: fieldID)
        for colID in Array(fieldsByCollection.keys) {
            fieldsByCollection[colID]?.removeAll { $0.id == fieldID }
        }
        for (docID, var doc) in documentsByID where doc.values[fieldID] != nil {
            doc.values.removeValue(forKey: fieldID)
            documentsByID[docID] = doc
        }
        for sourceID in Array(rawOutboundLinksByDoc.keys) {
            if let targets = rawOutboundLinksByDoc[sourceID]?.removeValue(forKey: fieldID) {
                for t in targets {
                    inverseLinksIndex.removeValue(
                        forKey: FormulaEvaluationContext.InverseLinkKey(targetDocID: t, sourceFieldID: fieldID)
                    )
                }
            }
        }
        invalidateFormulaContextAndBumpRevision()
        if scheduleSync {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
    }

    public func saveSavedView(_ view: SavedViewDefinition, scheduleSync: Bool = true) throws {
        try database.upsertSavedView(view)
        if let idx = savedViews.firstIndex(where: { $0.id == view.id }) {
            savedViews[idx] = view
        } else {
            savedViews.append(view)
        }
        invalidateFormulaContextAndBumpRevision()
        if scheduleSync {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
    }

    public func deleteSavedView(_ id: UUID, scheduleSync: Bool = true) throws {
        try database.deleteSavedView(id: id)
        savedViews.removeAll { $0.id == id }
        invalidateFormulaContextAndBumpRevision()
        if scheduleSync {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
    }

    public func createReciprocalInverseFieldIfNeeded(
        sourceCollectionID: UUID,
        sourceField: FieldDefinition,
        customInverseName: String? = nil
    ) throws {
        guard (sourceField.kind == .documentReference || sourceField.kind == .documents),
              let targetColID = sourceField.configuration.targetCollectionID,
              let sourceCol = collections.first(where: { $0.id == sourceCollectionID }) else { return }

        let targetFields = fieldsByCollection[targetColID] ?? []
        if targetFields.contains(where: {
            $0.kind == .inverseRelationship && $0.configuration.inverseSourceFieldID == sourceField.id
        }) {
            return
        }

        let cleanName = customInverseName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let backlinkName = (cleanName?.isEmpty == false) ? cleanName! : sourceCol.name
        let invField = FieldDefinition(
            collectionID: targetColID,
            name: backlinkName,
            kind: .inverseRelationship,
            sortOrder: targetFields.count,
            showInTable: true,
            showInCard: false,
            configuration: FieldConfiguration(
                inverseSourceCollectionID: sourceCollectionID,
                inverseSourceFieldID: sourceField.id
            )
        )
        try saveField(invField)
    }

    // MARK: - 8. Spreadsheet & Media Operations

    public static func sanitizedExportFilenameBase(_ raw: String, fallback: String = "Curio-Export") -> String {
        let precomposed = raw.precomposedStringWithCanonicalMapping
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let stripped = precomposed.replacingOccurrences(
            of: #"[^\p{L}\p{N}\p{M}._ -]+"#,
            with: "_",
            options: .regularExpression
        )
        let collapsed = stripped
            .replacingOccurrences(of: #"_+"#, with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " ._-"))
        guard !collapsed.isEmpty else { return fallback }
        return String(collapsed.prefix(80))
    }

    public static func purgeTemporaryExportsDirectory() {
        let exportsDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CurioExports", isDirectory: true)
        if FileManager.default.fileExists(atPath: exportsDir.path) {
            try? FileManager.default.removeItem(at: exportsDir)
        }
    }

    public func exportCollectionTable(
        collectionID: UUID,
        format: SpreadsheetExportFormat,
        documentsOverride: [DocumentRecord]? = nil
    ) -> (filename: String, mimeType: String, content: String)? {
        guard let col = collections.first(where: { $0.id == collectionID }),
              isCollectionUnlocked(col) else {
            return nil
        }
        let colFields = fieldsByCollection[col.id] ?? []
        let docs = documentsOverride ?? documents(in: col.id)
        let exported = SpreadsheetBridgeCodec.exportTable(
            collection: col,
            fields: colFields,
            documents: docs,
            context: formulaContext,
            format: format,
            includeShortID: true,
            neutralizeFormulas: true
        )
        let safeName = Self.sanitizedExportFilenameBase(col.name, fallback: "Collection-\(col.shortcutsAliasCode)")
        return ("\(safeName).\(format.fileExtension)", format.mimeType, exported)
    }

    @discardableResult
    public func upsertSpreadsheetData(
        _ data: Data,
        into collectionID: UUID,
        addNewColumns: Bool = true,
        freeTierCapPerCollection: Int? = nil,
        scheduleSync: Bool = true
    ) throws -> SpreadsheetUpsertPlan {
        guard let col = collections.first(where: { $0.id == collectionID }),
              isCollectionUnlocked(col) else {
            throw CurioSecurityError.authenticationCancelled
        }

        let existingFields = fieldsByCollection[col.id] ?? []
        let existingDocs = documents(in: col.id)

        var plan = try SpreadsheetBridgeCodec.planSpreadsheetUpsert(
            data: data,
            into: col,
            existingFields: existingFields,
            existingDocuments: existingDocs,
            context: formulaContext,
            addNewColumns: addNewColumns
        )

        if let cap = freeTierCapPerCollection {
            let remaining = max(0, cap - existingDocs.count)
            if plan.insertedDocuments.count > remaining {
                let droppedCount = plan.insertedDocuments.count - remaining
                plan.skippedRowCount += droppedCount
                plan.insertedDocuments = Array(plan.insertedDocuments.prefix(remaining))
                if remaining == 0 {
                    hostDelegate?.vaultSessionDidHitFreeTierLimit()
                }
            }
        }

        // Normalize new fields identically to `saveField` without mutating SQLite or memory prematurely (`CURIO-043`)
        var normalizedCreatedFields: [FieldDefinition] = []
        var workingFields = existingFields
        for var newField in plan.createdFields {
            if newField.isPrimaryTitle {
                newField.isSubtitle = false
                newField.showInTable = true
                newField.showInCard = true
            }
            normalizedCreatedFields.append(newField)
            if let idx = workingFields.firstIndex(where: { $0.id == newField.id }) {
                workingFields[idx] = newField
            } else {
                workingFields.append(newField)
            }
        }
        workingFields.sort { $0.sortOrder < $1.sortOrder }
        plan.createdFields = normalizedCreatedFields

        // Prevent cross-collection `shortID` collisions between memory and SQLite (`CURIO-044`)
        let rawCombined = plan.updatedDocuments + plan.insertedDocuments
        let batchDocIDs = Set(rawCombined.map(\.id))
        var claimedShortIDs = Set(
            documentsByID.values
                .filter { !batchDocIDs.contains($0.id) }
                .map { $0.shortID.uppercased() }
        )
        func deduplicateShortIDs(_ list: [DocumentRecord]) -> [DocumentRecord] {
            list.map { rawDoc in
                var copy = rawDoc
                var candidate = copy.shortID.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                if candidate.isEmpty || claimedShortIDs.contains(candidate) {
                    repeat {
                        candidate = DocumentRecord.generateRandomShortID()
                    } while claimedShortIDs.contains(candidate)
                }
                claimedShortIDs.insert(candidate)
                copy.shortID = candidate
                return copy
            }
        }
        plan.updatedDocuments = deduplicateShortIDs(plan.updatedDocuments)
        plan.insertedDocuments = deduplicateShortIDs(plan.insertedDocuments)
        let combinedDocs = plan.updatedDocuments + plan.insertedDocuments

        // Compute actual per-document field diffs BEFORE persisting so untouched HLCs are preserved (`CURIO-043`)
        var changedFieldsByDocID: [UUID: Set<UUID>] = [:]
        for d in combinedDocs {
            if let prev = documentsByID[d.id] {
                var diff = Set<UUID>()
                for fid in Set(prev.values.keys).union(d.values.keys) where prev.values[fid] != d.values[fid] {
                    diff.insert(fid)
                }
                changedFieldsByDocID[d.id] = diff
            } else {
                changedFieldsByDocID[d.id] = Set(d.values.filter { !$0.value.isEmpty }.keys)
            }
        }

        // Single atomic SQLite transaction across schema fields + document rows (`CURIO-043`)
        if !normalizedCreatedFields.isEmpty || !combinedDocs.isEmpty {
            let atomicArchive = CurioWorkspaceArchive(
                collections: [],
                picklists: [],
                fields: normalizedCreatedFields,
                savedViews: [],
                documents: combinedDocs
            )
            try database.bulkUpsertArchive(atomicArchive)
        }

        // Commit schema + pre-seed `documentsByID` so forward intra-batch `.documentRef` / `.documentRefs` links resolve in memory!
        fieldsByCollection[col.id] = workingFields
        var newlyInsertedDocIDs = Set<UUID>()
        for d in combinedDocs where documentsByID[d.id] == nil {
            newlyInsertedDocIDs.insert(d.id)
            var shell = d
            shell.values = [:]
            documentsByID[d.id] = shell
            documentCountByCollection[d.collectionID, default: 0] += 1
            insertIntoOrderedDocumentIDs(d.id, createdAt: d.createdAt)
        }

        for d in combinedDocs {
            let diff = changedFieldsByDocID[d.id] ?? []
            if !diff.isEmpty {
                syncCoordinator.recordLocalFieldEdits(docID: d.id, editedFieldIDs: diff)
            }
            _ = applyIncrementalDocumentUpsertInMemory(d, collectionFields: workingFields)
        }
        invalidateFormulaContextAndBumpRevision()
        _ = ingestPendingInlineDataImages(in: col.id, scheduleSync: false)
        scheduleBackgroundRemoteImageHydrationIfOnline(in: col.id)
        if scheduleSync {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
        return plan
    }

    public func attachImageData(
        _ data: Data,
        filename: String,
        to docID: UUID,
        fieldID: UUID? = nil,
        scheduleSync: Bool = true
    ) throws {
        guard let doc = documentsByID[docID] else { return }
        let colFields = fieldsByCollection[doc.collectionID] ?? []
        let resolvedFieldID: UUID
        if let fieldID {
            resolvedFieldID = fieldID
        } else if let existingCover = colFields.first(where: \.isCoverImage) ?? colFields.first(where: { $0.kind == .image }) {
            resolvedFieldID = existingCover.id
        } else {
            let newCover = FieldDefinition(
                collectionID: doc.collectionID,
                name: "Picture",
                kind: .image,
                sortOrder: colFields.count,
                isCoverImage: true,
                showInTable: false
            )
            try saveField(newCover, scheduleSync: false)
            resolvedFieldID = newCover.id
        }

        let colIsLocked = collections.first(where: { $0.id == doc.collectionID })?.isLocked ?? false
        let encKey: SymmetricKey?
        if colIsLocked {
            guard unlockedCollectionIDs.contains(doc.collectionID) else {
                throw CurioSecurityError.vaultLocked
            }
            encKey = try vaultKeyManager.resolveOrCreateActiveKey()
        } else {
            encKey = nil
        }
        let mediaRef = try mediaVault.ingestImageData(
            data,
            originalFilename: filename,
            encryptionKeyForLockedCollection: encKey
        )
        try updateDocumentValue(docID: docID, fieldID: resolvedFieldID, value: .media(mediaRef), scheduleSync: scheduleSync)
    }

    public func setDocumentCoverBanner(
        _ mediaRef: MediaReference?,
        for docID: UUID,
        scheduleSync: Bool = true
    ) throws {
        guard var doc = documentsByID[docID] else { return }
        doc.coverBanner = mediaRef
        doc.updatedAt = Date()
        _ = try upsertDocument(doc, editedFieldIDs: [], scheduleSync: scheduleSync)
    }

    public func attachDocumentCoverImageData(
        _ data: Data,
        filename: String,
        to docID: UUID,
        scheduleSync: Bool = true
    ) throws {
        guard let doc = documentsByID[docID] else { return }
        let colIsLocked = collections.first(where: { $0.id == doc.collectionID })?.isLocked ?? false
        let encKey: SymmetricKey?
        if colIsLocked {
            guard unlockedCollectionIDs.contains(doc.collectionID) else {
                throw CurioSecurityError.vaultLocked
            }
            encKey = try vaultKeyManager.resolveOrCreateActiveKey()
        } else {
            encKey = nil
        }
        let mediaRef = try mediaVault.ingestImageData(
            data,
            originalFilename: filename,
            encryptionKeyForLockedCollection: encKey
        )
        try setDocumentCoverBanner(mediaRef, for: docID, scheduleSync: scheduleSync)
    }

    // MARK: - Attachment Ingestion & Multi-Page Scanned Document PDF Compilation

    public func encryptionKeyForIngest(in collectionID: UUID) throws -> SymmetricKey? {
        let colIsLocked = collections.first(where: { $0.id == collectionID })?.isLocked ?? false
        guard colIsLocked else { return nil }
        guard unlockedCollectionIDs.contains(collectionID) else {
            throw CurioSecurityError.vaultLocked
        }
        return try vaultKeyManager.resolveOrCreateActiveKey()
    }

    public func ingestAttachmentFile(
        at sourceURL: URL,
        for collectionID: UUID,
        performOCR: Bool = true
    ) throws -> MediaReference {
        let encKey = try encryptionKeyForIngest(in: collectionID)
        return try mediaVault.ingestAttachmentFile(
            at: sourceURL,
            performOCR: performOCR,
            encryptionKeyForLockedCollection: encKey
        )
    }

    public func ingestAttachmentData(
        _ data: Data,
        filename: String,
        for collectionID: UUID,
        performOCR: Bool = true
    ) throws -> MediaReference {
        let encKey = try encryptionKeyForIngest(in: collectionID)
        return try mediaVault.ingestAttachmentData(
            data,
            originalFilename: filename,
            performOCR: performOCR,
            encryptionKeyForLockedCollection: encKey
        )
    }

    public func ingestScannedDocumentPages(
        _ pageImageDatas: [Data],
        suggestedTitle: String? = nil,
        for collectionID: UUID,
        performOCR: Bool = true
    ) throws -> MediaReference {
        let pdfData = try AttachmentDocumentOCREngine.compileScannedPagesToPDF(pageImageDatas: pageImageDatas)
        let cleanTitle = (suggestedTitle ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "[^A-Za-z0-9._ -]", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-. "))
        let dateStamp = FieldValue.formatISODateOnly(Date())
        let baseName = cleanTitle.isEmpty ? "Scanned-Document-\(dateStamp)" : "\(cleanTitle)-\(dateStamp)"
        let filename = baseName.lowercased().hasSuffix(".pdf") ? baseName : "\(baseName).pdf"
        return try ingestAttachmentData(
            pdfData,
            filename: filename,
            for: collectionID,
            performOCR: performOCR
        )
    }

    public func setDocumentCardPreviewMode(
        _ mode: CollectionCardPreviewMode?,
        fieldID: UUID? = nil,
        for docID: UUID,
        scheduleSync: Bool = true
    ) throws {
        guard var doc = documentsByID[docID] else { return }
        doc.cardPreviewMode = mode
        if mode == .specificImageField || mode == .mapPreview {
            doc.cardPreviewFieldID = fieldID ?? doc.cardPreviewFieldID
        } else {
            doc.cardPreviewFieldID = nil
        }
        doc.updatedAt = Date()
        _ = try upsertDocument(doc, editedFieldIDs: [], scheduleSync: scheduleSync)
    }

    public func setDocumentCardStyle(
        _ style: GalleryCardStyle?,
        for docID: UUID,
        scheduleSync: Bool = true
    ) throws {
        guard var doc = documentsByID[docID] else { return }
        doc.cardStyle = style
        doc.updatedAt = Date()
        _ = try upsertDocument(doc, editedFieldIDs: [], scheduleSync: scheduleSync)
    }

    public func setCollectionCardPreviewMode(
        _ mode: CollectionCardPreviewMode,
        fieldID: UUID? = nil,
        for collectionID: UUID,
        scheduleSync: Bool = true
    ) throws {
        guard var col = collections.first(where: { $0.id == collectionID }) else { return }
        col.cardPreviewMode = mode
        if mode == .specificImageField || mode == .mapPreview {
            col.cardPreviewFieldID = fieldID ?? col.cardPreviewFieldID
        } else {
            col.cardPreviewFieldID = nil
        }
        try updateCollection(col, scheduleSync: scheduleSync)
    }

    public func removeCoverImage(from docID: UUID, scheduleSync: Bool = true) throws {
        guard let doc = documentsByID[docID] else { return }
        let colFields = fieldsByCollection[doc.collectionID] ?? []
        if let coverField = colFields.first(where: \.isCoverImage) ?? colFields.first(where: { $0.kind == .image }) {
            try updateDocumentValue(docID: docID, fieldID: coverField.id, value: .empty, scheduleSync: scheduleSync)
        }
    }

    public func syncMediaEncryptionStateForAllCollections(overridingCollection: CollectionSchema? = nil) {
        var effectiveCollections = collections
        if let ov = overridingCollection {
            if let idx = effectiveCollections.firstIndex(where: { $0.id == ov.id }) {
                effectiveCollections[idx] = ov
            } else {
                effectiveCollections.append(ov)
            }
        }
        vaultKeyManager.withEphemeralSyncUnlockIfAvailable {
            guard let (diskDocs, _) = try? database.fetchAllDocuments() else { return }
            let undoDocs = undoDeletedStack.flatMap { $0 }
            mediaVault.reconcileEncryptionDomains(
                collections: effectiveCollections,
                documents: diskDocs + undoDocs,
                key: vaultKeyManager.unlockedSymmetricKey
            )
        }
    }

    nonisolated public static func applyBackupExclusionPolicy(
        exclude: Bool,
        storageRootURL: URL,
        databaseURL: URL,
        mediaRootURL: URL
    ) {
        var urlsToUpdate: [URL] = [
            storageRootURL,
            databaseURL,
            mediaRootURL
        ]
        for suffix in ["-wal", "-shm"] {
            let sidecar = URL(fileURLWithPath: databaseURL.path + suffix)
            if FileManager.default.fileExists(atPath: sidecar.path) {
                urlsToUpdate.append(sidecar)
            }
        }
        for var targetURL in urlsToUpdate where FileManager.default.fileExists(atPath: targetURL.path) {
            var values = URLResourceValues()
            values.isExcludedFromBackup = exclude
            try? targetURL.setResourceValues(values)
        }
    }

    public func applyBackupExclusionPolicy(policy: CurioPrivacyPolicy = .shared) {
        Self.applyBackupExclusionPolicy(
            exclude: policy.excludeFromSystemBackups,
            storageRootURL: storageRootURL,
            databaseURL: database.databaseURL,
            mediaRootURL: mediaVault.rootDirectory
        )
    }

    // MARK: - 9. Vault Session Lock / Unlock Lifecycle

    public func lockCollectionSession(_ collectionID: UUID) {
        if let hydrationTask = activeRemoteImageHydrationTasks.removeValue(forKey: collectionID) {
            hydrationTask.cancel()
        }
        activeRemoteImageHydrationCollectionIDs.remove(collectionID)
        unlockedCollectionIDs.remove(collectionID)
        ephemeralShortcutsUnlockedCollectionIDs.remove(collectionID)
        ephemeralShortcutsAuthorizedCollectionIDs.remove(collectionID)
        undoDeletedStack = undoDeletedStack.compactMap { batch in
            let remaining = batch.filter { $0.collectionID != collectionID }
            return remaining.isEmpty ? nil : remaining
        }
        if undoInboundLinksStack.count > undoDeletedStack.count {
            undoInboundLinksStack = Array(undoInboundLinksStack.prefix(undoDeletedStack.count))
        }
        for (docID, var doc) in documentsByID where doc.collectionID == collectionID {
            doc.values.removeAll()
            doc.coverBanner = nil
            documentsByID[docID] = doc
        }
        _cachedFormulaContext = nil
        Task { await CurioSmartChartAIAdvisor.shared.clearCachedProfiles() }
        Self.purgeTemporaryExportsDirectory()
        #if canImport(CoreGraphics)
        BarcodeEngine.clearRenderCache()
        #endif
        hostDelegate?.vaultSessionDidEvictDecryptedImageCaches()
        if unlockedCollectionIDs.isEmpty {
            ephemeralShortcutsLoadedVaultKey = false
            vaultKeyManager.lockVolatileSession()
        }
        try? reloadFromDatabase()
    }

    @discardableResult
    public func lockAllProtectedCollections() -> Bool {
        for (colID, task) in activeRemoteImageHydrationTasks {
            if collections.first(where: { $0.id == colID })?.isLocked == true {
                task.cancel()
                activeRemoteImageHydrationTasks.removeValue(forKey: colID)
                activeRemoteImageHydrationCollectionIDs.remove(colID)
            }
        }
        let hadUnlocked = !unlockedCollectionIDs.isEmpty || vaultKeyManager.isVaultKeyAvailable
        let lockedColIDs = Set(collections.filter(\.isLocked).map(\.id))
        unlockedCollectionIDs.removeAll()
        ephemeralShortcutsUnlockedCollectionIDs.removeAll()
        ephemeralShortcutsAuthorizedCollectionIDs.removeAll()
        ephemeralShortcutsLoadedVaultKey = false
        if !lockedColIDs.isEmpty {
            undoDeletedStack = undoDeletedStack.compactMap { batch in
                let remaining = batch.filter { !lockedColIDs.contains($0.collectionID) }
                return remaining.isEmpty ? nil : remaining
            }
            if undoInboundLinksStack.count > undoDeletedStack.count {
                undoInboundLinksStack = Array(undoInboundLinksStack.prefix(undoDeletedStack.count))
            }
            for (docID, var doc) in documentsByID where lockedColIDs.contains(doc.collectionID) {
                doc.values.removeAll()
                doc.coverBanner = nil
                documentsByID[docID] = doc
            }
        }
        _cachedFormulaContext = nil
        Task { await CurioSmartChartAIAdvisor.shared.clearCachedProfiles() }
        Self.purgeTemporaryExportsDirectory()
        #if canImport(CoreGraphics)
        BarcodeEngine.clearRenderCache()
        #endif
        hostDelegate?.vaultSessionDidEvictDecryptedImageCaches()
        vaultKeyManager.lockVolatileSession()
        if hadUnlocked {
            try? reloadFromDatabase()
        }
        return hadUnlocked
    }

    public func unlockVaultWithPassphraseOrKey(_ secretInput: String, targetCollectionID: UUID? = nil) throws {
        try vaultKeyManager.unlockWithPassphraseOrRecoveryKey(secretInput)
        ephemeralShortcutsLoadedVaultKey = false
        if let targetCollectionID {
            unlockedCollectionIDs.insert(targetCollectionID)
            ephemeralShortcutsUnlockedCollectionIDs.remove(targetCollectionID)
        } else {
            for col in collections where col.isLocked {
                unlockedCollectionIDs.insert(col.id)
                ephemeralShortcutsUnlockedCollectionIDs.remove(col.id)
            }
        }
        try reloadFromDatabase()
    }

    public func buildPrefilledDraftDocument(
        in collectionID: UUID,
        primaryTitle: String?,
        namedFields: [String: String],
        isPinned: Bool
    ) -> DocumentRecord {
        let colFields = fieldsByCollection[collectionID] ?? []
        var vals: [UUID: FieldValue] = [:]
        if let statusField = colFields.first(where: { $0.kind == .select }),
           let firstOpt = resolvedOptions(for: statusField).first {
            vals[statusField.id] = .select(firstOpt.name)
        }
        if let primaryTitle = primaryTitle?.trimmingCharacters(in: .whitespacesAndNewlines),
           !primaryTitle.isEmpty,
           let titleField = colFields.first(where: \.isPrimaryTitle) ?? colFields.first(where: { $0.kind == .text }) {
            vals[titleField.id] = .text(primaryTitle)
        }
        for (rawKey, rawVal) in namedFields {
            let trimmedKey = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let field = colFields.first(where: {
                $0.name.caseInsensitiveCompare(trimmedKey) == .orderedSame
                    || $0.id.uuidString.caseInsensitiveCompare(trimmedKey) == .orderedSame
            }), !field.kind.isComputed, field.kind != .secret else { continue }
            if field.kind == .group, field.configuration.groupItemKind == .secret { continue }
            let parsed = parseExternalFieldInput(rawVal, for: field)
            if !parsed.isEmpty {
                vals[field.id] = parsed
            }
        }
        return DocumentRecord(collectionID: collectionID, isFavorite: isPinned, values: vals)
    }

    @discardableResult
    public func createDocumentWithNamedFields(
        in collectionID: UUID,
        primaryTitle: String?,
        namedFields: [String: String],
        isPinned: Bool = false,
        allowSecretFields: Bool = false
    ) throws -> DocumentRecord {
        guard let col = collections.first(where: { $0.id == collectionID }),
              isCollectionUnlocked(col) else {
            throw CurioSecurityError.vaultLocked
        }
        let currentCount = totalDocumentCount(in: collectionID)
        if let delegate = hostDelegate, !delegate.vaultSessionCanInsertDocuments(currentCountInCollection: currentCount, adding: 1) {
            delegate.vaultSessionDidHitFreeTierLimit()
            throw CurioShortcutsActionError.freeTierDocumentLimitReached(100)
        }

        let colFields = fieldsByCollection[collectionID] ?? []
        let docID = UUID()
        var vals: [UUID: FieldValue] = [:]

        if let title = primaryTitle?.trimmingCharacters(in: .whitespacesAndNewlines),
           !title.isEmpty,
           let titleField = colFields.first(where: \.isPrimaryTitle) ?? colFields.first(where: { $0.kind == .text }) {
            vals[titleField.id] = .text(title)
        }

        for (rawKey, rawVal) in namedFields {
            let trimmedKey = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let field = colFields.first(where: {
                $0.name.caseInsensitiveCompare(trimmedKey) == .orderedSame
                    || $0.id.uuidString.caseInsensitiveCompare(trimmedKey) == .orderedSame
            }), !field.kind.isComputed else { continue }

            if field.kind == .secret || (field.kind == .group && field.configuration.groupItemKind == .secret) {
                guard allowSecretFields else { continue }
                if field.kind == .secret, let env = try? cipher.encrypt(plaintext: rawVal, collectionID: collectionID, fieldID: field.id, docID: docID) {
                    vals[field.id] = .secret(env)
                }
                continue
            }

            let parsed = parseExternalFieldInput(rawVal, for: field)
            if !parsed.isEmpty {
                vals[field.id] = parsed
            }
        }

        if vals.isEmpty, let titleField = colFields.first(where: \.isPrimaryTitle) {
            vals[titleField.id] = .text("New Document")
        }

        let doc = DocumentRecord(id: docID, collectionID: collectionID, isFavorite: isPinned, values: vals)
        var created = try upsertDocument(doc, editedFieldIDs: Set(vals.keys))
        if ingestPendingInlineDataImages(in: collectionID, scheduleSync: false) > 0,
           let refreshed = documentsByID[created.id] {
            created = refreshed
        }
        scheduleBackgroundRemoteImageHydrationIfOnline(in: collectionID)
        return created
    }

    @discardableResult
    public func updateDocumentWithNamedFields(
        id docID: UUID,
        namedFields: [String: String],
        isPinned: Bool? = nil,
        allowSecretFields: Bool = false
    ) throws -> DocumentRecord {
        guard var doc = documentsByID[docID],
              let col = collections.first(where: { $0.id == doc.collectionID }),
              isCollectionUnlocked(col) else {
            throw CurioSecurityError.vaultLocked
        }
        let colFields = fieldsByCollection[col.id] ?? []
        var editedFieldIDs: Set<UUID> = []

        for (rawKey, rawVal) in namedFields {
            let trimmedKey = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let field = colFields.first(where: {
                $0.name.caseInsensitiveCompare(trimmedKey) == .orderedSame
                    || $0.id.uuidString.caseInsensitiveCompare(trimmedKey) == .orderedSame
            }), !field.kind.isComputed else { continue }

            if field.kind == .secret || (field.kind == .group && field.configuration.groupItemKind == .secret) {
                guard allowSecretFields else { continue }
                if rawVal.isEmpty {
                    doc.values.removeValue(forKey: field.id)
                } else if field.kind == .secret {
                    let env = try cipher.encrypt(plaintext: rawVal, collectionID: col.id, fieldID: field.id, docID: doc.id)
                    doc.values[field.id] = .secret(env)
                }
                editedFieldIDs.insert(field.id)
                continue
            }

            if rawVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                doc.values.removeValue(forKey: field.id)
            } else {
                doc.values[field.id] = parseExternalFieldInput(rawVal, for: field)
            }
            editedFieldIDs.insert(field.id)
        }

        if let isPinned {
            doc.isFavorite = isPinned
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

    public func parseExternalFieldInput(_ raw: String, for field: FieldDefinition) -> FieldValue {
        SpreadsheetBridgeCodec.resolveIncomingFieldValue(raw, for: field, in: formulaContext)
    }

    // MARK: - 11. Shared Display & Summary Helpers

    public func isFieldValueEmpty(
        _ field: FieldDefinition,
        on doc: DocumentRecord,
        context: FormulaEvaluationContext? = nil
    ) -> Bool {
        let ctx = context ?? formulaContext
        switch field.kind {
        case .image:
            if case .media = doc.values[field.id] { return false }
            if case .text(let raw) = doc.values[field.id], FieldValue.hasPendingImageSource(raw) {
                return false
            }
            return true
        case .attachment:
            if case .media = doc.values[field.id] { return false }
            return true
        case .secret:
            if case .secret = doc.values[field.id] { return false }
            return true
        case .documentReference, .documents, .inverseRelationship:
            return FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: ctx).isEmpty
        case .formula, .summary:
            let evaluated = FormulaAndSummaryEngine.evaluateField(field, for: doc, in: ctx)
            return evaluated.isEmpty || evaluated.formatted(for: field).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .group:
            if (field.configuration.groupItemKind ?? .text) == .documentReference {
                return FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: ctx).isEmpty
            }
            return field.normalizedGroupItems(from: doc.values[field.id]).allSatisfy(\.isEmpty)
        case .rating:
            let raw = doc.values[field.id] ?? .empty
            return raw.isEmpty || (raw.numericValue ?? 0) <= 0
        default:
            let raw = doc.values[field.id] ?? .empty
            if raw.isEmpty { return true }
            if field.kind == .multilineText {
                return CurioNoteMarkdownEngine.cleanListDisplayPreview(from: raw.stringValue).isEmpty
            }
            return raw.formatted(for: field).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    /// Evaluates whether a field should appear as an individual line item under the document title in Collection lists.
    public func shouldDisplayFieldInList(
        _ field: FieldDefinition,
        on doc: DocumentRecord,
        collectionFields: [FieldDefinition]? = nil,
        context: FormulaEvaluationContext? = nil
    ) -> Bool {
        if collections.first(where: { $0.id == doc.collectionID })?.containerKind.isNoteContainer == true {
            if field.kind == .documents || field.kind == .group {
                return false
            }
            if field.kind == .multilineText {
                let raw = doc.values[field.id] ?? .empty
                return !CurioNoteMarkdownEngine.cleanListDisplayPreview(from: raw.stringValue).isEmpty
            }
        }
        guard !field.isPrimaryTitle,
              field.showInList,
              field.kind != .image,
              field.kind != .secret,
              !(field.kind == .group && field.configuration.groupItemKind == .secret) else {
            return false
        }
        let ctx = context ?? formulaContext
        let cols = collectionFields ?? (fieldsByCollection[doc.collectionID] ?? [])
        guard FormulaAndSummaryEngine.isFieldConditionallyVisible(
            field,
            on: doc,
            collectionFields: cols,
            context: ctx
        ) else {
            return false
        }
        if field.configuration.hideIfEmpty && isFieldValueEmpty(field, on: doc, context: ctx) {
            return false
        }
        return true
    }

    /// Evaluates whether a field should appear on the Document Detail page (respecting `Show in document`, Conditional Visibility, and `Hide if empty`).
    public func shouldDisplayFieldInDocument(
        _ field: FieldDefinition,
        on doc: DocumentRecord,
        collectionFields: [FieldDefinition]? = nil,
        context: FormulaEvaluationContext? = nil
    ) -> Bool {
        guard field.showInDocument else { return false }
        guard isCollectionHydrationAllowed(doc.collectionID) else { return false }
        if field.kind == .secret || (field.kind == .group && field.configuration.groupItemKind == .secret) {
            if let col = collections.first(where: { $0.id == doc.collectionID }),
               col.isLocked && !isCollectionUnlocked(col) {
                return false
            }
        }
        let ctx = context ?? formulaContext
        let cols = collectionFields ?? (fieldsByCollection[doc.collectionID] ?? [])
        guard FormulaAndSummaryEngine.isFieldConditionallyVisible(
            field,
            on: doc,
            collectionFields: cols,
            context: ctx
        ) else {
            return false
        }
        if !field.isPrimaryTitle && field.configuration.hideIfEmpty && isFieldValueEmpty(field, on: doc, context: ctx) {
            return false
        }
        return true
    }

    public func displayString(
        for field: FieldDefinition,
        on doc: DocumentRecord,
        context: FormulaEvaluationContext? = nil
    ) -> String {
        let ctx = context ?? formulaContext
        switch field.kind {
        case .documentReference, .documents, .inverseRelationship:
            let targets = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: ctx)
            return targets.map { target in
                let targetFields = fieldsByCollection[target.collectionID] ?? []
                return target.primaryTitle(fields: targetFields)
            }.joined(separator: ", ")
        case .formula, .summary:
            let evaluated = FormulaAndSummaryEngine.evaluateField(field, for: doc, in: ctx)
            return evaluated.formatted(for: field)
        case .group:
            if field.configuration.groupItemKind == .documentReference {
                let targets = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: ctx)
                return targets.map { target in
                    let targetFields = fieldsByCollection[target.collectionID] ?? []
                    return target.primaryTitle(fields: targetFields)
                }.joined(separator: ", ")
            }
            let raw = doc.values[field.id] ?? .empty
            return raw.formatted(for: field)
        default:
            let raw = doc.values[field.id] ?? .empty
            if field.kind == .multilineText {
                return CurioNoteMarkdownEngine.cleanListDisplayPreview(from: raw.stringValue)
            }
            return raw.formatted(for: field)
        }
    }

    public func resolvedSubtitle(
        for doc: DocumentRecord,
        fields: [FieldDefinition],
        context: FormulaEvaluationContext? = nil
    ) -> String {
        let ctx = context ?? formulaContext
        if collections.first(where: { $0.id == doc.collectionID })?.containerKind.isNoteContainer == true {
            if let bodyField = fields.first(where: { $0.kind == .multilineText }) {
                return displayString(for: bodyField, on: doc, context: ctx)
            }
            return ""
        }
        if let explicitSub = fields.first(where: { $0.isSubtitle && !$0.isPrimaryTitle }) {
            let s = displayString(for: explicitSub, on: doc, context: ctx)
            if !s.isEmpty { return s }
        }
        for field in fields where !field.isPrimaryTitle && field.kind != .image && field.kind != .attachment && field.kind != .secret && !(field.kind == .group && field.configuration.groupItemKind == .secret) {
            let s = displayString(for: field, on: doc, context: ctx)
            if !s.isEmpty { return s }
        }
        return ""
    }

    public func evaluateSummaryEntry(
        _ entry: CollectionSummaryEntry,
        in collection: CollectionSchema,
        documents docs: [DocumentRecord]
    ) -> String {
        if entry.function == .count && entry.fieldID == nil {
            return "\(docs.count)"
        }
        let colFields = fieldsByCollection[collection.id] ?? []
        guard let fid = entry.fieldID, let field = colFields.first(where: { $0.id == fid }) else {
            return "\(docs.count)"
        }

        let agg = FormulaAndSummaryEngine.computeAggregate(
            function: entry.function,
            field: field,
            documents: docs,
            context: formulaContext
        )

        if entry.function == .percentTrue, let pct = agg.numericValue {
            return String(format: "%.0f%%", pct)
        }
        if field.kind == .currency || (field.kind == .formula && !(field.configuration.currencyCode ?? "").isEmpty) {
            var currencyField = field
            currencyField.kind = .currency
            if (currencyField.configuration.currencyCode ?? "").isEmpty {
                currencyField.configuration.currencyCode = "USD"
            }
            return agg.formatted(for: currencyField)
        }
        if field.kind == .rating {
            return String(format: "%.1f ★", agg.numericValue ?? 0)
        }
        return agg.formatted(for: field)
    }

}
