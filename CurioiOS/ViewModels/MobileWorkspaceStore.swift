import CryptoKit
import CurioCore
import Foundation
import LocalAuthentication
import Observation
import SwiftUI
import UIKit

public enum MobileNavigationRoute: Hashable {
    case collection(UUID)
    case document(UUID)
}

@MainActor
@Observable
public final class MobileWorkspaceStore: CurioShortcutsHostStore {
    public static let shared: MobileWorkspaceStore = {
        do {
            if ProcessInfo.processInfo.arguments.contains("-FASTLANE_SNAPSHOT") {
                return try makeSnapshotShowcaseStore()
            }
            return try MobileWorkspaceStore()
        } catch {
            fatalError("Failed to initialize Curio iOS database: \(error.localizedDescription)")
        }
    }()

    private static func makeSnapshotShowcaseStore() throws -> MobileWorkspaceStore {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-fastlane-snapshot-\(UUID().uuidString)", isDirectory: true)
        let memSecrets = InMemorySecretStore()
        let proUnlocked = CurioProStore(
            channel: .appStore,
            secretStore: memSecrets,
            testingOverrideUnlocked: true
        )

        CurioPrivacyPolicy.shared.isOfflineModeEnabled = true
        CurioPrivacyPolicy.shared.stripImageMetadataOnImport = true
        CurioPrivacyPolicy.shared.blurWhenInactive = true
        CurioPrivacyPolicy.shared.autoLockTimeoutSeconds = 300

        let store = try MobileWorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: memSecrets,
            proStore: proUnlocked
        )

        // Pair a simulated Studio MacBook Pro peer so Sync & Safety Number screens show realistic linked state
        let macSecrets = InMemorySecretStore()
        let macVault = CurioVaultKeyManager(store: macSecrets)
        let macKeyring = try CurioSyncKeyring(
            secretStore: macSecrets,
            defaultDeviceName: "Studio MacBook Pro",
            platform: "macOS"
        )
        let (sessionDesc, _) = try macKeyring.createPairingSession(localHost: "192.168.1.24", localPort: 51820)
        let joinReq = try store.syncKeyring.buildJoinRequest(from: sessionDesc)
        let grant = try macKeyring.approveJoinRequest(joinReq, vaultKeyManager: macVault)
        try store.syncKeyring.acceptEpochGrant(grant, from: sessionDesc, vaultKeyManager: store.vaultKeyManager)
        store.lastSyncSummary = "Synced just now"

        _ = try store.installExampleCollections(overwriteExisting: true)

        // Lock Home & Recipes and Logins & API Keys so Collections and Privacy & Security display active Face ID vaults above the fold
        for lockedName in ["Home & Recipes", "Logins & API Keys"] {
            if var vaultCol = store.collections.first(where: { $0.name == lockedName }) {
                vaultCol.isLocked = true
                store.updateCollection(vaultCol)
                store.unlockedCollectionIDs.remove(vaultCol.id)
            }
        }

        // Select Vinyl & Design Objects by default so iPad 3-column SplitView opens with rich artwork & fields
        if let showcaseCol = store.collections.first(where: { $0.name == "Vinyl & Design Objects" })
            ?? store.rootCollections.first {
            store.selectedCollectionID = showcaseCol.id
            store.selectedDocumentID = store.documents(in: showcaseCol.id).first?.id
        }

        return store
    }

    // MARK: - Core Services
    public let storageRootURL: URL
    public let database: CurioDatabase
    public let mediaVault: MediaVault
    public let cipher: SecretFieldCipher
    public let vaultKeyManager: CurioVaultKeyManager
    public let catalogService: CatalogService
    public let proStore: CurioProStore
    public let syncKeyring: CurioSyncKeyring
    public let syncCoordinator: CurioSyncCoordinator
    public let localPeerSync: LocalPeerSyncService
    public let blindMailboxRelay = BlindMailboxSyncRelay()
    public let iCloudRelay = ZeroKnowledgeiCloudRelay.shared

    // MARK: - Hydrated Domain State
    public private(set) var collections: [CollectionSchema] = []
    public private(set) var picklists: [PicklistDefinition] = []
    public private(set) var fieldsByCollection: [UUID: [FieldDefinition]] = [:]
    public private(set) var savedViews: [SavedViewDefinition] = []
    public private(set) var documentsByID: [UUID: DocumentRecord] = [:]
    public private(set) var orderedDocumentIDs: [UUID] = []
    public private(set) var inverseLinksIndex: [FormulaEvaluationContext.InverseLinkKey: [UUID]] = [:]

    // MARK: - Navigation & Session State
    public var selectedTab: Int = 0
    public var selectedCollectionID: UUID?
    public var selectedDocumentID: UUID?
    public var collectionsNavPath: [MobileNavigationRoute] = []
    public var pendingExplorerLayout: ViewLayoutMode?
    public var unlockedCollectionIDs: Set<UUID> = []
    public var isSceneActive: Bool = true
    public var toastMessage: String?
    public var privacyRefreshRevision: Int = 0
    public var syncStatusRevision: Int = 0
    public var lastSyncSummary: String?

    // MARK: - Prompts & Modals
    public var showPassphraseUnlockSheet: Bool = false
    public var pendingUnlockCollectionID: UUID?
    public var showOfflineAutoFillConsentSheet: Bool = false
    @ObservationIgnored public var pendingAutoFillContinuation: (() -> Void)?
    public var showProPaywallSheet: Bool = false
    @ObservationIgnored private var backgroundAutoLockTask: Task<Void, Never>?
    @ObservationIgnored private var debouncedSyncTask: Task<Void, Never>?
    @ObservationIgnored private var isSynchronizingInFlight: Bool = false

    public init(
        storageRootURL: URL? = nil,
        secretStore: SecretStoreProtocol = KeychainSecretStore(),
        proStore: CurioProStore? = nil
    ) throws {
        let isSnapshotRun = ProcessInfo.processInfo.arguments.contains("-FASTLANE_SNAPSHOT")
        let baseDir: URL
        if let storageRootURL {
            baseDir = storageRootURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            baseDir = appSupport.appendingPathComponent("Curio", isDirectory: true)
        }
        try FileManager.default.createDirectory(at: baseDir, withIntermediateDirectories: true)
        self.storageRootURL = baseDir

        let dbURL = baseDir.appendingPathComponent("CurioLibrary.sqlite")
        let mediaURL = baseDir.appendingPathComponent("MediaVault", isDirectory: true)

        let resolvedVaultMgr = CurioVaultKeyManager(store: secretStore)
        self.vaultKeyManager = resolvedVaultMgr
        self.database = try CurioDatabase(databaseURL: dbURL, vaultCipher: resolvedVaultMgr)
        self.mediaVault = try MediaVault(rootDirectory: mediaURL)
        self.cipher = SecretFieldCipher(store: secretStore)
        self.catalogService = CatalogService(cipher: self.cipher)
        self.proStore = proStore ?? CurioProStore(channel: .appStore, secretStore: secretStore)

        let deviceLabel = UIDevice.current.name
        let platformLabel = UIDevice.current.userInterfaceIdiom == .pad ? "iPadOS" : "iOS"
        let resolvedKeyring = try CurioSyncKeyring(
            secretStore: secretStore,
            defaultDeviceName: deviceLabel,
            platform: platformLabel
        )
        self.syncKeyring = resolvedKeyring

        let resolvedCoordinator = CurioSyncCoordinator(
            database: self.database,
            mediaVault: self.mediaVault,
            vaultKeyManager: resolvedVaultMgr,
            keyring: resolvedKeyring
        )
        self.syncCoordinator = resolvedCoordinator

        let resolvedLocalPeer = LocalPeerSyncService(coordinator: resolvedCoordinator)
        self.localPeerSync = resolvedLocalPeer

        try reloadFromDatabase()
        if collections.isEmpty {
            try seedInitialStarterWorkspace()
        }
        if storageRootURL == nil,
           ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil,
           !UserDefaults.standard.bool(forKey: CurioExampleShowcase.seedDefaultsKey) {
            if (try? installExampleCollections(overwriteExisting: false)) != nil {
                UserDefaults.standard.set(true, forKey: CurioExampleShowcase.seedDefaultsKey)
            }
        }
        applyBackupExclusionPolicy()

        resolvedLocalPeer.onSyncApplied = { [weak self] in
            Task { @MainActor in
                try? self?.reloadFromDatabase()
                self?.syncStatusRevision &+= 1
                self?.lastSyncSummary = "Synced over local encrypted channel"
                self?.showToast("Synced with linked device")
            }
        }
        if CurioSyncSettings.shared.isLocalPeerSyncEnabled && !isSnapshotRun {
            resolvedLocalPeer.startListening()
        }
        if selectedCollectionID == nil {
            selectedCollectionID = rootCollections.first?.id ?? collections.first?.id
        }
        if let colID = selectedCollectionID, selectedDocumentID == nil {
            selectedDocumentID = documents(in: colID).first?.id
        }
        CurioShortcutsRuntimeRegistry.shared.activeStore = self
        if !isSnapshotRun {
            IOSWatchSessionBridge.shared.bind(to: self)
        }
    }

    // MARK: - Reload & Seed

    public func reloadFromDatabase() throws {
        let loadedCollections = try database.fetchAllCollections().sorted { $0.sortOrder < $1.sortOrder }
        let loadedPicklists = try database.fetchAllPicklists()
        let loadedFields = try database.fetchAllFields()
        let loadedViews = try database.fetchAllSavedViews()
        let (loadedDocs, rawInverse) = try database.fetchAllDocuments()

        self.collections = loadedCollections
        self.picklists = loadedPicklists
        var groupedFields: [UUID: [FieldDefinition]] = [:]
        for f in loadedFields {
            groupedFields[f.collectionID, default: []].append(f)
        }
        for k in groupedFields.keys {
            groupedFields[k]?.sort { $0.sortOrder < $1.sortOrder }
        }
        self.fieldsByCollection = groupedFields
        self.savedViews = loadedViews

        var byID: [UUID: DocumentRecord] = [:]
        var ordered: [UUID] = []
        for doc in loadedDocs {
            byID[doc.id] = doc
            ordered.append(doc.id)
        }
        self.documentsByID = byID
        self.orderedDocumentIDs = ordered
        self.inverseLinksIndex = rawInverse
    }

    private func seedInitialStarterWorkspace() throws {
        let archive = BuiltInTemplates.makeStarterShowcaseWorkspace()
        for list in archive.picklists { try database.upsertPicklist(list) }
        for col in archive.collections { try database.upsertCollection(col) }
        for f in archive.fields { try database.upsertField(f) }
        let grouped = Dictionary(grouping: archive.fields, by: \.collectionID)
        for doc in archive.documents {
            try database.upsertDocument(doc, collectionFields: grouped[doc.collectionID] ?? [], collectionIsLocked: false)
        }
        try reloadFromDatabase()
    }

    @discardableResult
    public func installExampleCollections(overwriteExisting: Bool = false) throws -> Int {
        let count = try CurioExampleShowcase.install(
            into: database,
            mediaVault: mediaVault,
            secretCipher: cipher,
            overwriteExisting: overwriteExisting
        )
        try reloadFromDatabase()
        scheduleAutomaticSyncIfEnabled()
        return count
    }

    // MARK: - Computed Helpers & Formula Evaluation

    public var rootCollections: [CollectionSchema] {
        collections.filter { $0.parentID == nil }
    }

    public func subcollections(of parentID: UUID) -> [CollectionSchema] {
        collections.filter { $0.parentID == parentID }
    }

    public var activeCollection: CollectionSchema? {
        if let id = selectedCollectionID, let match = collections.first(where: { $0.id == id }) {
            return match
        }
        return rootCollections.first ?? collections.first
    }

    public var unlockedCollections: [CollectionSchema] {
        collections.filter { isCollectionAccessible($0) }
    }

    public func isCollectionAccessible(_ collection: CollectionSchema) -> Bool {
        !collection.isLocked || unlockedCollectionIDs.contains(collection.id)
    }

    public func fields(for collectionID: UUID) -> [FieldDefinition] {
        fieldsByCollection[collectionID] ?? []
    }

    public func documents(in collectionID: UUID) -> [DocumentRecord] {
        guard let col = collections.first(where: { $0.id == collectionID }),
              isCollectionAccessible(col) else { return [] }
        return orderedDocumentIDs.compactMap { id in
            guard let d = documentsByID[id], d.collectionID == collectionID else { return nil }
            return d
        }
    }

    public var pinnedDocuments: [DocumentRecord] {
        orderedDocumentIDs.compactMap { id in
            guard let doc = documentsByID[id], doc.isFavorite,
                  let col = collections.first(where: { $0.id == doc.collectionID }),
                  isCollectionAccessible(col) else { return nil }
            return doc
        }
    }

    public var formulaContext: FormulaEvaluationContext {
        FormulaEvaluationContext(
            fieldsByCollection: fieldsByCollection,
            documentsByID: documentsByID,
            inverseLinksIndex: inverseLinksIndex
        )
    }

    public var databaseSizeBytes: Int64 {
        (try? FileManager.default.attributesOfItem(atPath: database.databaseURL.path)[.size] as? Int64) ?? 0
    }

    public var mediaVaultSizeBytes: Int64 {
        let mediaDir = storageRootURL.appendingPathComponent("MediaVault", isDirectory: true)
        guard let enumerator = FileManager.default.enumerator(
            at: mediaDir,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return 0
        }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += Int64(size)
            }
        }
        return total
    }

    public func resolvedOptions(for field: FieldDefinition) -> [PicklistOption] {
        if let sharedID = field.configuration.sharedPicklistID,
           let list = picklists.first(where: { $0.id == sharedID }) {
            return list.options.sorted { $0.sortOrder < $1.sortOrder }
        }
        return field.configuration.inlineOptions.sorted { $0.sortOrder < $1.sortOrder }
    }

    public func incomingReferenceCandidates(
        for targetCollectionID: UUID
    ) -> [(collection: CollectionSchema, field: FieldDefinition)] {
        var results: [(collection: CollectionSchema, field: FieldDefinition)] = []
        for col in collections where isCollectionAccessible(col) {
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
        return agg.formatted(for: field)
    }

    public func isFieldConditionallyVisible(_ field: FieldDefinition, on document: DocumentRecord) -> Bool {
        FormulaAndSummaryEngine.isFieldConditionallyVisible(
            field,
            on: document,
            collectionFields: fields(for: document.collectionID),
            context: formulaContext
        )
    }

    public func displayString(for field: FieldDefinition, on document: DocumentRecord) -> String {
        let ctx = formulaContext
        switch field.kind {
        case .documentReference, .documents, .inverseRelationship:
            let targets = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: document, in: ctx)
            return targets.map { target in
                let targetFields = ctx.fieldsByCollection[target.collectionID] ?? []
                return target.primaryTitle(fields: targetFields)
            }.joined(separator: ", ")

        case .formula, .summary:
            let val = FormulaAndSummaryEngine.evaluateField(field, for: document, in: ctx)
            return val.formatted(for: field)

        case .secret:
            let val = document.values[field.id] ?? .empty
            return val.isEmpty ? "" : "••••••••"

        case .group:
            let itemField = field.syntheticGroupItemField()
            let items = field.normalizedGroupItems(from: document.values[field.id]).filter { !$0.isEmpty }
            guard !items.isEmpty else { return "" }
            switch itemField.kind {
            case .secret:
                return "••••••••"
            case .image:
                return "\(items.count) \(items.count == 1 ? "photo" : "photos")"
            case .documentReference:
                let titles: [String] = items.compactMap { v in
                    guard case .documentRef(let id) = v, let target = ctx.documentsByID[id] else { return nil }
                    return target.primaryTitle(fields: ctx.fieldsByCollection[target.collectionID] ?? [])
                }
                return titles.joined(separator: " • ")
            default:
                return items.map { $0.formatted(for: itemField) }.filter { !$0.isEmpty }.joined(separator: " • ")
            }

        default:
            return (document.values[field.id] ?? .empty).formatted(for: field)
        }
    }

    public func compareDocuments(_ lhs: DocumentRecord, _ rhs: DocumentRecord, by field: FieldDefinition) -> ComparisonResult {
        let ctx = formulaContext
        let lv = FormulaAndSummaryEngine.evaluateField(field, for: lhs, in: ctx)
        let rv = FormulaAndSummaryEngine.evaluateField(field, for: rhs, in: ctx)
        if let ln = lv.numericValue, let rn = rv.numericValue {
            if ln == rn { return .orderedSame }
            return ln < rn ? .orderedAscending : .orderedDescending
        }
        if case .date(let ld) = lv, case .date(let rd) = rv {
            if ld == rd { return .orderedSame }
            return ld < rd ? .orderedAscending : .orderedDescending
        }
        return displayString(for: field, on: lhs).localizedStandardCompare(displayString(for: field, on: rhs))
    }

    public func loadUIImage(for ref: MediaReference, in collectionID: UUID, preferOriginal: Bool) -> UIImage? {
        let isLocked = collections.first(where: { $0.id == collectionID })?.isLocked ?? false
        let key = isLocked ? vaultKeyManager.unlockedSymmetricKey : nil
        guard let bytes = try? mediaVault.loadImageData(for: ref, preferOriginal: preferOriginal, decryptionKey: key) else {
            return nil
        }
        return UIImage(data: bytes)
    }

    // MARK: - Scene Lifecycle, Biometric Unlock & Expiring Clipboard

    public func handleScenePhaseChange(_ phase: ScenePhase) {
        switch phase {
        case .active:
            isSceneActive = true
            backgroundAutoLockTask?.cancel()
            backgroundAutoLockTask = nil
            if CurioSyncSettings.shared.isLocalPeerSyncEnabled {
                localPeerSync.startListening()
            }
            scheduleAutomaticSyncIfEnabled()
        case .inactive:
            isSceneActive = false
        case .background:
            isSceneActive = false
            let timeout = CurioPrivacyPolicy.shared.autoLockTimeoutSeconds
            guard timeout > 0 else { return }
            if timeout <= 1 {
                lockAllProtectedCollections()
            } else {
                backgroundAutoLockTask?.cancel()
                backgroundAutoLockTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: UInt64(timeout) * 1_000_000_000)
                    guard !Task.isCancelled else { return }
                    self?.lockAllProtectedCollections()
                }
            }
        @unknown default:
            break
        }
    }

    public func authenticateBiometricsOrPasscode(reason: String) async -> Bool {
        let context = LAContext()
        var error: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
            return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
        }
        #if targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }

    public func requestUnlockCollection(_ collection: CollectionSchema) {
        if vaultKeyManager.isRAMOnlyPassphraseMode && !vaultKeyManager.isVaultKeyAvailable {
            pendingUnlockCollectionID = collection.id
            showPassphraseUnlockSheet = true
            return
        }
        Task {
            let ok = await authenticateBiometricsOrPasscode(reason: "Unlock \"\(collection.name)\"")
            guard ok else { return }
            do {
                _ = try vaultKeyManager.resolveOrCreateActiveKey()
                unlockedCollectionIDs.insert(collection.id)
                try reloadFromDatabase()
            } catch {
                pendingUnlockCollectionID = collection.id
                showPassphraseUnlockSheet = true
            }
        }
    }

    public func completePassphraseUnlock(_ secret: String) -> Bool {
        do {
            try vaultKeyManager.unlockWithPassphraseOrRecoveryKey(secret)
            if let pending = pendingUnlockCollectionID {
                unlockedCollectionIDs.insert(pending)
                pendingUnlockCollectionID = nil
            } else {
                for col in collections where col.isLocked {
                    unlockedCollectionIDs.insert(col.id)
                }
            }
            try reloadFromDatabase()
            showPassphraseUnlockSheet = false
            return true
        } catch {
            return false
        }
    }

    public func lockAllProtectedCollections() {
        unlockedCollectionIDs.removeAll()
        vaultKeyManager.lockVolatileSession()
        try? reloadFromDatabase()
    }

    /// Copies sensitive text using iOS's native local-only + 30-second auto-expiring pasteboard item.
    public func copySensitiveSecret(_ secret: String) {
        UIPasteboard.general.setItems(
            [[UIPasteboard.typeAutomatic: secret]],
            options: [
                .localOnly: true,
                .expirationDate: Date().addingTimeInterval(30)
            ]
        )
        showToast("Copied (clears in 30s)")
    }

    public func applyBackupExclusionPolicy() {
        let exclude = CurioPrivacyPolicy.shared.excludeFromSystemBackups
        var target = storageRootURL
        var vals = URLResourceValues()
        vals.isExcludedFromBackup = exclude
        try? target.setResourceValues(vals)
        privacyRefreshRevision &+= 1
    }

    // MARK: - Collection, Lists, Schema & Document Mutations

    @discardableResult
    public func createCollection(
        blueprint: CollectionTemplateBlueprint?,
        name: String,
        iconName: String,
        accentHex: String,
        parentID: UUID?,
        isLocked: Bool,
        localOnly: Bool,
        autoFillEnabled: Bool,
        catalogCategory: CatalogCategory,
        customCatalogConfig: CustomRESTCatalogConfig? = nil,
        groupingMode: CollectionGroupingMode,
        shortcutsPolicy: CollectionShortcutsPolicy = .allowed,
        itemSingularName: String? = nil,
        itemPluralName: String? = nil
    ) -> CollectionSchema? {
        do {
            if isLocked {
                _ = try vaultKeyManager.resolveOrCreateActiveKey()
            }
            if let blueprint {
                var (col, fields, docs) = blueprint.makeSchema()
                if !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    col.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                col.iconName = iconName
                col.accentHex = accentHex
                col.parentID = parentID
                col.isLocked = isLocked
                col.localOnly = localOnly
                col.autoFillEnabled = autoFillEnabled
                col.catalogCategory = catalogCategory
                col.customCatalogConfig = customCatalogConfig
                col.groupingMode = groupingMode
                col.shortcutsPolicy = shortcutsPolicy
                let cleanedSingular = itemSingularName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let cleanedPlural = itemPluralName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !cleanedSingular.isEmpty { col.itemSingularName = cleanedSingular }
                if !cleanedPlural.isEmpty { col.itemPluralName = cleanedPlural }
                col.sortOrder = collections.count
                try database.upsertCollection(col)
                for f in fields { try database.upsertField(f) }
                for d in docs { try database.upsertDocument(d, collectionFields: fields, collectionIsLocked: isLocked) }
                if isLocked { unlockedCollectionIDs.insert(col.id) }
                try reloadFromDatabase()
                selectedCollectionID = col.id
                scheduleAutomaticSyncIfEnabled()
                return col
            } else {
                let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                let col = CollectionSchema(
                    parentID: parentID,
                    name: trimmed.isEmpty ? "Untitled Collection" : trimmed,
                    iconName: iconName,
                    accentHex: accentHex,
                    isLocked: isLocked,
                    localOnly: localOnly,
                    catalogCategory: catalogCategory,
                    autoFillEnabled: autoFillEnabled,
                    customCatalogConfig: customCatalogConfig,
                    groupingMode: groupingMode,
                    sortOrder: collections.count,
                    shortcutsPolicy: shortcutsPolicy,
                    itemSingularName: itemSingularName,
                    itemPluralName: itemPluralName
                )
                let titleField = FieldDefinition(
                    collectionID: col.id,
                    name: "Title",
                    kind: .text,
                    sortOrder: 0,
                    isPrimaryTitle: true
                )
                try database.upsertCollection(col)
                try database.upsertField(titleField)
                if isLocked { unlockedCollectionIDs.insert(col.id) }
                try reloadFromDatabase()
                selectedCollectionID = col.id
                scheduleAutomaticSyncIfEnabled()
                return col
            }
        } catch {
            ZeroTelemetryDiagnostics.shared.record(subsystem: "iOSDatabase", code: "CREATE_COL", summary: error.localizedDescription)
            showToast(error.localizedDescription)
            return nil
        }
    }

    public func updateCollection(_ updated: CollectionSchema) {
        let wasLocked = collections.first(where: { $0.id == updated.id })?.isLocked ?? false
        var copy = updated
        copy.updatedAt = Date()
        do {
            if copy.isLocked {
                _ = try vaultKeyManager.resolveOrCreateActiveKey()
            }
            try database.upsertCollection(copy)
            if copy.isLocked != wasLocked {
                let cFields = fieldsByCollection[copy.id] ?? []
                for id in orderedDocumentIDs {
                    if let doc = documentsByID[id], doc.collectionID == copy.id {
                        try database.upsertDocument(doc, collectionFields: cFields, collectionIsLocked: copy.isLocked)
                    }
                }
                if copy.isLocked {
                    unlockedCollectionIDs.insert(copy.id)
                    try? database.compactAndWipeFreeSpace()
                }
            }
            try reloadFromDatabase()
            scheduleAutomaticSyncIfEnabled()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func deleteCollection(_ id: UUID) {
        do {
            try database.deleteCollection(id: id)
            try reloadFromDatabase()
            if selectedCollectionID == id {
                selectedCollectionID = collections.first?.id
            }
            scheduleAutomaticSyncIfEnabled()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func savePicklist(_ list: PicklistDefinition) {
        do {
            try database.upsertPicklist(list)
            try reloadFromDatabase()
            scheduleAutomaticSyncIfEnabled()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func deletePicklist(_ id: UUID) {
        do {
            try database.deletePicklist(id: id)
            try reloadFromDatabase()
            scheduleAutomaticSyncIfEnabled()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func saveField(_ field: FieldDefinition) {
        do {
            try database.upsertField(field)
            try reloadFromDatabase()
            scheduleAutomaticSyncIfEnabled()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func reorderFields(in collectionID: UUID, orderedFields: [FieldDefinition]) {
        do {
            for (idx, var f) in orderedFields.enumerated() where f.collectionID == collectionID {
                f.sortOrder = idx
                try database.upsertField(f)
            }
            try reloadFromDatabase()
            scheduleAutomaticSyncIfEnabled()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func createReciprocalInverseFieldIfNeeded(
        sourceCollectionID: UUID,
        sourceField: FieldDefinition,
        customInverseName: String? = nil
    ) {
        guard (sourceField.kind == .documentReference || sourceField.kind == .documents),
              let targetColID = sourceField.configuration.targetCollectionID,
              let sourceCol = collections.first(where: { $0.id == sourceCollectionID }) else {
            return
        }
        let targetFields = fieldsByCollection[targetColID] ?? []
        let alreadyExists = targetFields.contains { f in
            f.kind == .inverseRelationship
                && f.configuration.inverseSourceCollectionID == sourceCollectionID
                && f.configuration.inverseSourceFieldID == sourceField.id
        }
        guard !alreadyExists else { return }

        let baseName: String = {
            if let customInverseName, !customInverseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return customInverseName.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return targetColID == sourceCollectionID ? "Referenced By (\(sourceField.name))" : sourceCol.name
        }()

        let invField = FieldDefinition(
            collectionID: targetColID,
            name: baseName,
            kind: .inverseRelationship,
            sortOrder: targetFields.count,
            showInTable: true,
            configuration: FieldConfiguration(
                inverseSourceCollectionID: sourceCollectionID,
                inverseSourceFieldID: sourceField.id
            )
        )
        saveField(invField)
    }

    public func deleteField(_ id: UUID) {
        do {
            try database.deleteField(id: id)
            try reloadFromDatabase()
            scheduleAutomaticSyncIfEnabled()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    @discardableResult
    public func quickCreateLinkedDocument(in targetCollectionID: UUID, title: String) -> DocumentRecord? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let col = collections.first(where: { $0.id == targetCollectionID }),
              isCollectionAccessible(col) else { return nil }
        let count = documents(in: targetCollectionID).count
        guard proStore.canInsertDocuments(currentCountInCollection: count, adding: 1) else {
            showProPaywallSheet = true
            return nil
        }
        let colFields = fields(for: targetCollectionID)
        var vals: [UUID: FieldValue] = [:]
        if let titleField = colFields.first(where: \.isPrimaryTitle) ?? colFields.first(where: { $0.kind == .text }) {
            vals[titleField.id] = .text(trimmed)
        }
        let doc = DocumentRecord(collectionID: targetCollectionID, values: vals)
        do {
            try database.upsertDocument(doc, collectionFields: colFields, collectionIsLocked: col.isLocked)
            syncCoordinator.recordLocalFieldEdits(docID: doc.id, editedFieldIDs: Set(vals.keys))
            try reloadFromDatabase()
            scheduleAutomaticSyncIfEnabled()
            return doc
        } catch {
            showToast(error.localizedDescription)
            return nil
        }
    }

    public func saveDocument(_ draft: DocumentRecord, isNew: Bool) -> Bool {
        guard let col = collections.first(where: { $0.id == draft.collectionID }) else { return false }
        if isNew {
            let count = documents(in: col.id).count
            guard proStore.canInsertDocuments(currentCountInCollection: count, adding: 1) else {
                showProPaywallSheet = true
                return false
            }
        }
        var doc = draft
        doc.updatedAt = Date()
        let prevValues = documentsByID[doc.id]?.values ?? [:]
        var changed = Set<UUID>()
        for fid in Set(prevValues.keys).union(doc.values.keys) where prevValues[fid] != doc.values[fid] {
            changed.insert(fid)
        }
        do {
            try database.upsertDocument(doc, collectionFields: fields(for: col.id), collectionIsLocked: col.isLocked)
            if !changed.isEmpty {
                syncCoordinator.recordLocalFieldEdits(docID: doc.id, editedFieldIDs: changed)
            }
            try reloadFromDatabase()
            scheduleAutomaticSyncIfEnabled()
            return true
        } catch {
            ZeroTelemetryDiagnostics.shared.record(subsystem: "iOSDatabase", code: "SAVE_DOC", summary: error.localizedDescription)
            showToast(error.localizedDescription)
            return false
        }
    }

    @discardableResult
    public func duplicateDocument(_ docID: UUID) -> DocumentRecord? {
        guard let original = documentsByID[docID],
              let col = collections.first(where: { $0.id == original.collectionID }) else { return nil }
        let count = documents(in: col.id).count
        guard proStore.canInsertDocuments(currentCountInCollection: count, adding: 1) else {
            showProPaywallSheet = true
            return nil
        }
        let cFields = fields(for: col.id)
        var values = original.values
        if let tf = cFields.first(where: \.isPrimaryTitle) ?? cFields.first(where: { $0.kind == .text }) {
            let base = original.primaryTitle(fields: cFields)
            values[tf.id] = .text("\(base) Copy")
        }
        let copy = DocumentRecord(
            collectionID: col.id,
            isFavorite: original.isFavorite,
            values: values
        )
        if saveDocument(copy, isNew: true) {
            showToast("Duplicated document")
            return copy
        }
        return nil
    }

    @discardableResult
    public func moveDocument(_ docID: UUID, toCollectionID targetColID: UUID) -> DocumentRecord? {
        guard let original = documentsByID[docID],
              original.collectionID != targetColID,
              let sourceCol = collections.first(where: { $0.id == original.collectionID }),
              let targetCol = collections.first(where: { $0.id == targetColID }),
              isCollectionAccessible(sourceCol),
              isCollectionAccessible(targetCol) else {
            return nil
        }

        let targetCount = documents(in: targetCol.id).count
        guard proStore.canInsertDocuments(currentCountInCollection: targetCount, adding: 1) else {
            showProPaywallSheet = true
            return nil
        }

        let sourceFields = fields(for: sourceCol.id)
        let targetFields = fields(for: targetCol.id)
        var mappedValues: [UUID: FieldValue] = [:]

        // 1. Preserve Primary Title
        let titleText = original.primaryTitle(fields: sourceFields)
        let targetPrimary = targetFields.first(where: \.isPrimaryTitle) ?? targetFields.first(where: { $0.kind == .text })
        if let targetPrimary, !titleText.isEmpty {
            mappedValues[targetPrimary.id] = .text(titleText)
        }

        // 2. Map matching-name and media/secret fields cleanly
        let sourceKey = sourceCol.isLocked ? vaultKeyManager.unlockedSymmetricKey : nil
        let targetKey = targetCol.isLocked ? (try? vaultKeyManager.resolveOrCreateActiveKey()) : nil
        var unmappedLines: [String] = []

        for srcField in sourceFields where !srcField.kind.isComputed {
            guard let rawVal = original.values[srcField.id], !rawVal.isEmpty else { continue }
            if srcField.isPrimaryTitle { continue }

            if srcField.kind == .image, case .media(let ref) = rawVal {
                let dstImageField = targetFields.first(where: {
                    $0.kind == .image && $0.name.caseInsensitiveCompare(srcField.name) == .orderedSame
                }) ?? targetFields.first(where: \.isCoverImage) ?? targetFields.first(where: { $0.kind == .image })

                if let dstImageField, mappedValues[dstImageField.id] == nil {
                    if sourceCol.isLocked == targetCol.isLocked {
                        mappedValues[dstImageField.id] = .media(ref)
                    } else if let imgBytes = try? mediaVault.loadImageData(for: ref, preferOriginal: true, decryptionKey: sourceKey),
                              let reingested = try? mediaVault.ingestImageData(
                                  imgBytes,
                                  originalFilename: ref.originalFilename,
                                  encryptionKeyForLockedCollection: targetKey
                              ) {
                        mappedValues[dstImageField.id] = .media(reingested)
                    }
                }
                continue
            }

            if srcField.kind == .secret, case .secret(let env) = rawVal {
                if let dstSecretField = targetFields.first(where: {
                    $0.kind == .secret && $0.name.caseInsensitiveCompare(srcField.name) == .orderedSame
                }),
                   let plain = try? cipher.decrypt(envelope: env, collectionID: sourceCol.id, fieldID: srcField.id),
                   let reEncrypted = try? cipher.encrypt(plaintext: plain, collectionID: targetCol.id, fieldID: dstSecretField.id) {
                    mappedValues[dstSecretField.id] = .secret(reEncrypted)
                }
                continue
            }

            if let dstField = targetFields.first(where: {
                !$0.kind.isComputed
                    && $0.kind != .image
                    && $0.kind != .secret
                    && $0.name.caseInsensitiveCompare(srcField.name) == .orderedSame
            }) {
                if dstField.kind == srcField.kind {
                    mappedValues[dstField.id] = rawVal
                } else {
                    let display = displayString(for: srcField, on: original)
                    let converted = SpreadsheetBridgeCodec.resolveIncomingFieldValue(display, for: dstField, in: formulaContext)
                    if !converted.isEmpty {
                        mappedValues[dstField.id] = converted
                    }
                }
            } else {
                let display = displayString(for: srcField, on: original)
                if !display.isEmpty {
                    unmappedLines.append("\(srcField.name): \(display)")
                }
            }
        }

        if !unmappedLines.isEmpty,
           let notesField = targetFields.first(where: { $0.kind == .multilineText && mappedValues[$0.id] == nil }) {
            mappedValues[notesField.id] = .text(unmappedLines.joined(separator: "\n"))
        }

        var moved = original
        moved.collectionID = targetCol.id
        moved.values = mappedValues
        moved.updatedAt = Date()

        do {
            try database.upsertDocument(moved, collectionFields: targetFields, collectionIsLocked: targetCol.isLocked)
            syncCoordinator.recordLocalFieldEdits(docID: moved.id, editedFieldIDs: Set(mappedValues.keys))
            try reloadFromDatabase()
            if selectedDocumentID == moved.id {
                selectedCollectionID = targetCol.id
            }
            scheduleAutomaticSyncIfEnabled()
            showToast("Moved to \"\(targetCol.name)\"")
            return documentsByID[moved.id] ?? moved
        } catch {
            showToast(error.localizedDescription)
            return nil
        }
    }

    public func regenerateShortID(for docID: UUID) {
        guard var doc = documentsByID[docID],
              let col = collections.first(where: { $0.id == doc.collectionID }) else { return }
        doc.shortID = DocumentRecord.generateRandomShortID()
        doc.updatedAt = Date()
        do {
            try database.upsertDocument(doc, collectionFields: fields(for: col.id), collectionIsLocked: col.isLocked)
            try reloadFromDatabase()
            scheduleAutomaticSyncIfEnabled()
            showToast("Generated new Short ID")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func formattedDocumentSummaryText(for doc: DocumentRecord) -> String {
        let allFields = fields(for: doc.collectionID)
        let visible = allFields.filter { f in
            !f.configuration.isHiddenInDetail
                && f.kind != .secret
                && !(f.kind == .group && f.configuration.groupItemKind == .secret)
                && isFieldConditionallyVisible(f, on: doc)
        }
        let title = doc.primaryTitle(fields: allFields)
        var lines = [title]
        for f in visible where f.kind != .image && !f.isPrimaryTitle {
            let val = displayString(for: f, on: doc)
            if !val.isEmpty {
                lines.append("\(f.name): \(val)")
            }
        }
        lines.append("Short ID: \(doc.shortID)")
        return lines.joined(separator: "\n")
    }

    public func documentJSONString(for doc: DocumentRecord) -> String {
        let cFields = fields(for: doc.collectionID).filter { f in
            f.kind != .secret
                && !(f.kind == .group && f.configuration.groupItemKind == .secret)
                && isFieldConditionallyVisible(f, on: doc)
        }
        var payload: [String: String] = [
            "id": doc.id.uuidString,
            "shortID": doc.shortID
        ]
        for f in cFields {
            let val = displayString(for: f, on: doc)
            if !val.isEmpty {
                payload[f.name] = val
            }
        }
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }

    public func toggleFavorite(_ docID: UUID) {
        guard var doc = documentsByID[docID],
              let col = collections.first(where: { $0.id == doc.collectionID }) else { return }
        doc.isFavorite.toggle()
        doc.updatedAt = Date()
        try? database.upsertDocument(doc, collectionFields: fields(for: col.id), collectionIsLocked: col.isLocked)
        try? reloadFromDatabase()
        scheduleAutomaticSyncIfEnabled()
    }

    public func deleteDocument(_ docID: UUID) {
        do {
            try database.deleteDocuments(ids: [docID])
            try reloadFromDatabase()
            if selectedDocumentID == docID {
                selectedDocumentID = nil
            }
            scheduleAutomaticSyncIfEnabled()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    // MARK: - Spreadsheets, CSV / TSV Import & Export

    public func exportCollectionTable(
        collectionID: UUID,
        format: SpreadsheetExportFormat
    ) -> (filename: String, mimeType: String, content: String)? {
        guard let col = collections.first(where: { $0.id == collectionID }),
              isCollectionAccessible(col) else {
            return nil
        }
        let colFields = fields(for: col.id)
        let docs = documents(in: col.id)
        let exported = SpreadsheetBridgeCodec.exportTable(
            collection: col,
            fields: colFields,
            documents: docs,
            context: formulaContext,
            format: format,
            includeShortID: true,
            neutralizeFormulas: true
        )
        let safeName = col.name.replacingOccurrences(of: "[^A-Za-z0-9_-]", with: "_", options: .regularExpression)
        return ("\(safeName).\(format.fileExtension)", format.mimeType, exported)
    }

    public func copyCollectionAsTSVToClipboard(_ collectionID: UUID) {
        guard let col = collections.first(where: { $0.id == collectionID }),
              let payload = exportCollectionTable(collectionID: collectionID, format: .tsv) else {
            showToast("Select an unlocked collection first")
            return
        }
        UIPasteboard.general.string = payload.content
        showToast("Copied \"\(col.name)\" table")
    }

    public func pasteSpreadsheetRowsFromClipboard(into collectionID: UUID) {
        guard let col = collections.first(where: { $0.id == collectionID }),
              isCollectionAccessible(col) else {
            showToast("Unlock collection before pasting")
            return
        }
        guard let text = UIPasteboard.general.string,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            showToast("Clipboard has no spreadsheet rows")
            return
        }
        do {
            let plan = try upsertSpreadsheetData(Data(text.utf8), into: col.id, addNewColumns: true)
            showToast("Synced \(plan.insertedDocuments.count) new, \(plan.updatedDocuments.count) updated")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func syncSpreadsheetFile(from url: URL, into collectionID: UUID) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let plan = try upsertSpreadsheetData(data, into: collectionID, addNewColumns: true)
            showToast("Synced \(plan.insertedDocuments.count) added, \(plan.updatedDocuments.count) updated")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    @discardableResult
    public func importCSVFile(from url: URL) -> CollectionSchema? {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let name = url.deletingPathExtension().lastPathComponent
            let parsed = try CSVAndJSONCodec.importCSVAsNewCollection(data: data, suggestedName: name)
            let cappedDocs: [DocumentRecord]
            if proStore.isProUnlocked {
                cappedDocs = parsed.documents
            } else {
                cappedDocs = Array(parsed.documents.prefix(CurioProStore.freeDocumentCapPerCollection))
            }
            var col = parsed.collection
            col.sortOrder = collections.count
            try database.upsertCollection(col)
            for f in parsed.fields { try database.upsertField(f) }
            for d in cappedDocs {
                try database.upsertDocument(d, collectionFields: parsed.fields, collectionIsLocked: false)
            }
            try reloadFromDatabase()
            selectedCollectionID = col.id
            scheduleAutomaticSyncIfEnabled()
            if !proStore.isProUnlocked && parsed.documents.count > CurioProStore.freeDocumentCapPerCollection {
                showToast("Imported first \(CurioProStore.freeDocumentCapPerCollection) documents on Free Tier")
            } else {
                showToast("Imported \"\(col.name)\"")
            }
            return col
        } catch {
            showToast(error.localizedDescription)
            return nil
        }
    }

    @discardableResult
    public func upsertSpreadsheetData(
        _ data: Data,
        into collectionID: UUID,
        addNewColumns: Bool = true
    ) throws -> SpreadsheetUpsertPlan {
        guard let col = collections.first(where: { $0.id == collectionID }),
              isCollectionAccessible(col) else {
            throw CurioSecurityError.authenticationCancelled
        }
        let existingFields = fields(for: col.id)
        let existingDocs = documents(in: col.id)

        var plan = try SpreadsheetBridgeCodec.planSpreadsheetUpsert(
            data: data,
            into: col,
            existingFields: existingFields,
            existingDocuments: existingDocs,
            context: formulaContext,
            addNewColumns: addNewColumns
        )

        if !proStore.isProUnlocked {
            let remaining = max(0, CurioProStore.freeDocumentCapPerCollection - existingDocs.count)
            if plan.insertedDocuments.count > remaining {
                plan.insertedDocuments = Array(plan.insertedDocuments.prefix(remaining))
            }
        }

        for newField in plan.createdFields {
            try database.upsertField(newField)
        }
        let allFields = (existingFields + plan.createdFields).sorted { $0.sortOrder < $1.sortOrder }
        for updatedDoc in plan.updatedDocuments {
            try database.upsertDocument(updatedDoc, collectionFields: allFields, collectionIsLocked: col.isLocked)
        }
        for newDoc in plan.insertedDocuments {
            try database.upsertDocument(newDoc, collectionFields: allFields, collectionIsLocked: col.isLocked)
        }
        try reloadFromDatabase()
        scheduleAutomaticSyncIfEnabled()
        return plan
    }

    // MARK: - Signal-Inspired Multi-Device Sync, Encrypted iCloud Relay & Blind Mailbox Bookmarks

    public func saveBlindMailboxFolderURL(_ url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        if let bookmark = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            CurioSyncSettings.shared.blindMailboxBookmarkData = bookmark
        }
        CurioSyncSettings.shared.blindMailboxDirectoryPath = url.path
        syncStatusRevision &+= 1
        showToast("Selected sync folder: \(url.lastPathComponent)")
        scheduleAutomaticSyncIfEnabled()
    }

    public func configureiCloudRelayFolderURL(_ url: URL) {
        do {
            let target = try ZeroKnowledgeiCloudRelay.configureRelayDirectoryBookmark(
                from: url,
                settings: .shared
            )
            CurioSyncSettings.shared.isEncryptediCloudRelayEnabled = true
            syncStatusRevision &+= 1
            showToast("Configured \(target.lastPathComponent)")
            scheduleAutomaticSyncIfEnabled()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    /// Coalesces local saves, Shortcut mutations, and foregrounding into a single ~1.2s debounced encrypted sync pass.
    public func scheduleAutomaticSyncIfEnabled() {
        guard !syncKeyring.trustedPeers.isEmpty else { return }
        let settings = CurioSyncSettings.shared
        let policy = CurioPrivacyPolicy.shared
        let iCloudActive = settings.isEncryptediCloudRelayEnabled
            && !policy.isOfflineModeEnabled
            && iCloudRelay.isReadyWithoutFolderPrompt
        let localP2PActive = settings.isLocalPeerSyncEnabled
        let mailboxActive = (settings.blindMailboxDirectoryPath?.isEmpty == false)
            || (settings.blindMailboxBookmarkData != nil)
        let watchPeerLinked = syncKeyring.trustedPeers.contains { $0.platform.lowercased().contains("watch") }
        if watchPeerLinked {
            IOSWatchSessionBridge.shared.pushPendingChanges()
        }
        guard iCloudActive || localP2PActive || mailboxActive else { return }

        debouncedSyncTask?.cancel()
        debouncedSyncTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled, let self else { return }
            await self.synchronizeLinkedDevicesNow(silentToast: true)
        }
    }

    public func synchronizeLinkedDevicesNow(
        pendingRotations: [EpochRotationEnvelope] = [],
        silentToast: Bool = false
    ) async {
        guard !syncKeyring.trustedPeers.isEmpty || !pendingRotations.isEmpty else {
            if !silentToast {
                lastSyncSummary = "Link a device first via QR code."
                syncStatusRevision &+= 1
            }
            return
        }
        guard !isSynchronizingInFlight || !pendingRotations.isEmpty else { return }
        isSynchronizingInFlight = true
        defer { isSynchronizingInFlight = false }

        var parts: [String] = []
        var totalPulled = 0
        do {
            if CurioSyncSettings.shared.isEncryptediCloudRelayEnabled
                && !CurioPrivacyPolicy.shared.isOfflineModeEnabled
                && iCloudRelay.isReadyWithoutFolderPrompt {
                let icloudRes = try await iCloudRelay.synchronize(
                    using: syncCoordinator,
                    pendingRotations: pendingRotations
                )
                totalPulled += icloudRes.pulled
                parts.append("iCloud: ↑\(icloudRes.pushed) ↓\(icloudRes.pulled)")
            }

            var resolvedFolderURL: URL?
            var scopedActive = false
            if let bData = CurioSyncSettings.shared.blindMailboxBookmarkData {
                var stale = false
                if let bookmarked = try? URL(resolvingBookmarkData: bData, bookmarkDataIsStale: &stale) {
                    scopedActive = bookmarked.startAccessingSecurityScopedResource()
                    resolvedFolderURL = bookmarked
                }
            } else if let path = CurioSyncSettings.shared.blindMailboxDirectoryPath, !path.isEmpty {
                resolvedFolderURL = URL(fileURLWithPath: path, isDirectory: true)
            }
            defer {
                if scopedActive, let u = resolvedFolderURL {
                    u.stopAccessingSecurityScopedResource()
                }
            }

            if let folder = resolvedFolderURL {
                let res = try blindMailboxRelay.synchronize(
                    using: syncCoordinator,
                    directoryURL: folder,
                    pendingRotations: pendingRotations
                )
                totalPulled += res.pulled
                parts.append("Mailbox: ↑\(res.pushed) ↓\(res.pulled)")
            }

            if CurioSyncSettings.shared.isLocalPeerSyncEnabled {
                let peers = try await localPeerSync.syncWithDiscoveredBonjourPeers()
                if peers > 0 {
                    parts.append("Local P2P: \(peers) peer(s)")
                }
            }

            if syncKeyring.trustedPeers.contains(where: { $0.platform.lowercased().contains("watch") }) {
                IOSWatchSessionBridge.shared.pushPendingChanges()
                parts.append("Apple Watch queued")
            }

            try reloadFromDatabase()
            lastSyncSummary = parts.isEmpty ? "Up to date" : parts.joined(separator: " • ")
            syncStatusRevision &+= 1
            if !silentToast {
                showToast(lastSyncSummary ?? "Synced")
            } else if totalPulled > 0 {
                showToast("Synced with linked device")
            }
        } catch {
            ZeroTelemetryDiagnostics.shared.record(subsystem: "iOSSync", code: "SYNC_ERR", summary: error.localizedDescription)
            lastSyncSummary = error.localizedDescription
            syncStatusRevision &+= 1
            if !silentToast {
                showToast(error.localizedDescription)
            }
        }
    }

    public func pairWithScannedQRURI(_ uri: String) async throws {
        do {
            try await localPeerSync.pairOverLocalNetwork(qrURI: uri)
        } catch {
            // Remote fallback over Zero-Knowledge Encrypted iCloud Relay when devices are on separate networks (e.g. cellular vs. home Wi-Fi)
            guard CurioSyncSettings.shared.isEncryptediCloudRelayEnabled,
                  !CurioPrivacyPolicy.shared.isOfflineModeEnabled,
                  iCloudRelay.isReadyWithoutFolderPrompt else {
                throw error
            }
            let descriptor = try QRPairingSessionDescriptor.parse(qrURI: uri)
            try await iCloudRelay.depositPairingRequest(descriptor: descriptor, using: syncCoordinator)
            var granted = false
            for _ in 0..<14 {
                try await Task.sleep(nanoseconds: 1_200_000_000)
                if try await iCloudRelay.pollPairingGrant(descriptor: descriptor, using: syncCoordinator) {
                    granted = true
                    break
                }
            }
            if !granted {
                throw error
            }
        }
        try reloadFromDatabase()
        syncStatusRevision &+= 1
        lastSyncSummary = "Paired & synced over post-quantum encrypted channel"
        showToast("Paired & synced")
    }

    public func unlinkPeerDevice(_ deviceID: UUID) {
        do {
            let rotations = try syncKeyring.unlinkPeerDevice(deviceID)
            syncStatusRevision &+= 1
            Task {
                await synchronizeLinkedDevicesNow(pendingRotations: rotations)
            }
        } catch {
            showToast(error.localizedDescription)
        }
    }

    // MARK: - Encrypted Backups, URL Deep Links & Diagnostics

    public func makeWorkspaceArchiveSnapshot() throws -> CurioWorkspaceArchive {
        let allCols = try database.fetchAllCollections()
        let allLists = try database.fetchAllPicklists()
        let allFields = try database.fetchAllFields()
        let allViews = try database.fetchAllSavedViews()
        let (allDocs, _) = try database.fetchAllDocuments()
        return CurioWorkspaceArchive(
            collections: allCols,
            picklists: allLists,
            fields: allFields,
            savedViews: allViews,
            documents: allDocs
        )
    }

    public func restoreWorkspaceArchive(_ archive: CurioWorkspaceArchive) throws {
        for list in archive.picklists { try database.upsertPicklist(list) }
        for col in archive.collections { try database.upsertCollection(col) }
        for field in archive.fields { try database.upsertField(field) }
        for view in archive.savedViews { try database.upsertSavedView(view) }
        let groupedFields = Dictionary(grouping: archive.fields, by: \.collectionID)
        let lockedSet = Set(archive.collections.filter(\.isLocked).map(\.id))
        for doc in archive.documents {
            try database.upsertDocument(
                doc,
                collectionFields: groupedFields[doc.collectionID] ?? [],
                collectionIsLocked: lockedSet.contains(doc.collectionID)
            )
        }
        try reloadFromDatabase()
        scheduleAutomaticSyncIfEnabled()
    }

    public func handleIncomingURL(_ url: URL) {
        if url.scheme?.lowercased() == "curio-pair" {
            selectedTab = 2
            Task {
                try? await pairWithScannedQRURI(url.absoluteString)
            }
            return
        }
        guard CurioPrivacyPolicy.shared.allowExternalURLScheme,
              url.scheme?.lowercased() == "curio" else { return }

        let host = url.host?.lowercased() ?? "document"
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let items = comps?.queryItems ?? []

        switch host {
        case "collections":
            selectedTab = 0
            collectionsNavPath = []
        case "pinned":
            selectedTab = 1
        case "sync":
            selectedTab = 2
        case "settings":
            selectedTab = 3
        case "pro":
            showProPaywallSheet = true
        case "collection":
            if let q = items.first(where: { $0.name == "id" || $0.name == "name" })?.value,
               let col = collections.first(where: { $0.id.uuidString == q || $0.name.caseInsensitiveCompare(q) == .orderedSame }) {
                selectedTab = 0
                selectedCollectionID = col.id
                collectionsNavPath = [.collection(col.id)]
            } else {
                selectedTab = 0
                collectionsNavPath = []
            }
        case "add":
            let colName = items.first(where: { $0.name == "collection" })?.value ?? ""
            let targetCol = collections.first(where: { $0.name.caseInsensitiveCompare(colName) == .orderedSame }) ?? activeCollection
            guard let col = targetCol, isCollectionAccessible(col) else { return }
            let cFields = fields(for: col.id)
            var vals: [UUID: FieldValue] = [:]
            if let titleVal = items.first(where: { $0.name == "title" })?.value,
               let tf = cFields.first(where: \.isPrimaryTitle) ?? cFields.first(where: { $0.kind == .text }) {
                vals[tf.id] = .text(titleVal)
            }
            let reserved: Set<String> = ["collection", "title", "pinned"]
            for item in items where !reserved.contains(item.name.lowercased()) {
                if let valStr = item.value,
                   let matchField = cFields.first(where: { $0.name.caseInsensitiveCompare(item.name) == .orderedSame }) {
                    switch matchField.kind {
                    case .integer:
                        if let i = Int64(valStr) { vals[matchField.id] = .integer(i) }
                    case .decimal, .currency:
                        if let d = Double(valStr) { vals[matchField.id] = .decimal(d) }
                    case .checkbox:
                        vals[matchField.id] = .boolean(["true", "1", "yes"].contains(valStr.lowercased()))
                    case .select:
                        vals[matchField.id] = .select(valStr)
                    default:
                        vals[matchField.id] = .text(valStr)
                    }
                }
            }
            let isPinned = items.first(where: { $0.name == "pinned" })?.value?.lowercased() == "true"
            let doc = DocumentRecord(collectionID: col.id, isFavorite: isPinned, values: vals)
            if saveDocument(doc, isNew: true) {
                selectedTab = 0
                selectedCollectionID = col.id
                selectedDocumentID = doc.id
                collectionsNavPath = [.collection(col.id), .document(doc.id)]
                showToast("Added document via curio:// link")
            }
        default:
            if let uuidStr = items.first(where: { $0.name == "uuid" })?.value,
               let uuid = UUID(uuidString: uuidStr),
               let doc = documentsByID[uuid] {
                selectedTab = 0
                selectedCollectionID = doc.collectionID
                selectedDocumentID = doc.id
                collectionsNavPath = [.collection(doc.collectionID), .document(doc.id)]
            } else if let shortID = items.first(where: { $0.name == "id" })?.value?.uppercased(),
                      let doc = documentsByID.values.first(where: { $0.shortID.uppercased() == shortID }) {
                selectedTab = 0
                selectedCollectionID = doc.collectionID
                selectedDocumentID = doc.id
                collectionsNavPath = [.collection(doc.collectionID), .document(doc.id)]
            }
        }
    }

    public func generateInspectableDiagnosticReport() -> String {
        let version = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "2.9.0"
        let build = (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "19"
        return ZeroTelemetryDiagnostics.shared.generateInspectableReport(
            appVersion: version,
            buildNumber: build,
            isOfflineMode: CurioPrivacyPolicy.shared.isOfflineModeEnabled,
            isRAMOnlyVault: vaultKeyManager.isRAMOnlyPassphraseMode,
            isSecureDeleteOn: database.isSecureDeleteEnabled,
            linkedDeviceCount: syncKeyring.trustedPeers.count,
            syncEpoch: syncKeyring.currentEpochNumber,
            localP2PEnabled: CurioSyncSettings.shared.isLocalPeerSyncEnabled,
            blindMailboxConfigured: (CurioSyncSettings.shared.blindMailboxDirectoryPath?.isEmpty == false)
                || (CurioSyncSettings.shared.blindMailboxBookmarkData != nil),
            iCloudRelayEnabled: CurioSyncSettings.shared.isEncryptediCloudRelayEnabled
        )
    }

    // MARK: - Deep-Link Navigation, On-Device Quick Recipes & `CurioShortcutsHostStore`

    public func openCollectionInUI(_ collectionID: UUID, openCharts: Bool = false) {
        guard collections.contains(where: { $0.id == collectionID }) else { return }
        selectedTab = 0
        selectedCollectionID = collectionID
        let firstDocID = documents(in: collectionID).first?.id
        selectedDocumentID = firstDocID
        collectionsNavPath = [.collection(collectionID)]
        if openCharts {
            pendingExplorerLayout = .charts
        }
    }

    public func openDocumentInUI(_ documentID: UUID) {
        guard let doc = documentsByID[documentID] else { return }
        selectedTab = 0
        selectedCollectionID = doc.collectionID
        selectedDocumentID = doc.id
        collectionsNavPath = [.collection(doc.collectionID), .document(doc.id)]
    }

    @discardableResult
    public func runSubscriptionQuickAddRecipe(_ rawInput: String, in collectionID: UUID) -> DocumentRecord? {
        guard let col = collections.first(where: { $0.id == collectionID }),
              isCollectionAccessible(col) else { return nil }
        let parsed = QuickRecipeEngine.parseSubscriptionQuickAdd(rawInput)
        let cFields = fields(for: col.id)
        let values = parsed.buildFieldValues(for: cFields, sharedPicklists: picklists)
        let doc = DocumentRecord(collectionID: col.id, values: values)
        guard saveDocument(doc, isNew: true) else { return nil }
        showToast("Added \"\(parsed.serviceName)\"")
        return documentsByID[doc.id] ?? doc
    }

    @discardableResult
    public func runURLBookmarkRecipe(_ rawInput: String, in collectionID: UUID) -> DocumentRecord? {
        guard let col = collections.first(where: { $0.id == collectionID }),
              isCollectionAccessible(col),
              let parsed = QuickRecipeEngine.parseURLBookmark(rawInput) else {
            showToast("Enter a valid URL or Markdown link")
            return nil
        }
        let cFields = fields(for: col.id)
        let values = parsed.buildFieldValues(for: cFields)
        let doc = DocumentRecord(collectionID: col.id, values: values)
        guard saveDocument(doc, isNew: true) else { return nil }
        showToast("Saved \"\(parsed.suggestedTitle)\"")
        return documentsByID[doc.id] ?? doc
    }

    @discardableResult
    public func runStructuredClipboardRecipe(_ rawInput: String, into collectionID: UUID) -> [DocumentRecord] {
        guard let col = collections.first(where: { $0.id == collectionID }),
              isCollectionAccessible(col) else { return [] }
        let cFields = fields(for: col.id)
        let batch = QuickRecipeEngine.parseKeyValueOrDelimitedClipboard(rawInput, targetFields: cFields)
        let drafts = batch.buildDocuments(in: col.id, fields: cFields, context: formulaContext)
        guard !drafts.isEmpty else {
            showToast("No structured fields or rows found")
            return []
        }
        var created: [DocumentRecord] = []
        for draft in drafts {
            if saveDocument(draft, isNew: true) {
                created.append(documentsByID[draft.id] ?? draft)
            } else {
                break
            }
        }
        if !created.isEmpty {
            showToast("Added \(created.count) \(created.count == 1 ? "document" : "documents")")
        }
        return created
    }

    @discardableResult
    public func runCloneCleanTemplateRecipe(
        sourceDocumentID: UUID,
        clearPrimaryTitle: Bool = false,
        resetDatesToToday: Bool = true
    ) -> DocumentRecord? {
        guard let source = documentsByID[sourceDocumentID],
              let col = collections.first(where: { $0.id == source.collectionID }),
              isCollectionAccessible(col) else { return nil }
        let cFields = fields(for: col.id)
        let cloned = QuickRecipeEngine.cloneDocumentAsCleanTemplate(
            source,
            fields: cFields,
            clearPrimaryTitle: clearPrimaryTitle,
            resetDatesToToday: resetDatesToToday
        )
        guard saveDocument(cloned, isNew: true) else { return nil }
        showToast("Created clean template copy")
        return documentsByID[cloned.id] ?? cloned
    }

    // MARK: - `CurioShortcutsHostStore` Conformance

    public func shortcutsCollections() -> [CollectionSchema] {
        collections
    }

    public func shortcutsFields(for collectionID: UUID) -> [FieldDefinition] {
        fields(for: collectionID)
    }

    public func shortcutsDocuments(in collectionID: UUID) -> [DocumentRecord] {
        documents(in: collectionID)
    }

    public func shortcutsFormulaContext() -> FormulaEvaluationContext {
        formulaContext
    }

    public func shortcutsIsCollectionUnlocked(_ collection: CollectionSchema) -> Bool {
        isCollectionAccessible(collection)
    }

    public func shortcutsAuthenticateBiometrics(reason: String) async -> Bool {
        let ok = await authenticateBiometricsOrPasscode(reason: reason)
        if ok && !vaultKeyManager.isRAMOnlyPassphraseMode {
            if (try? vaultKeyManager.resolveOrCreateActiveKey()) != nil {
                for col in collections where col.isLocked && col.effectiveShortcutsPolicy == .requireBiometrics {
                    unlockedCollectionIDs.insert(col.id)
                }
                try? reloadFromDatabase()
            }
        }
        return ok
    }

    @discardableResult
    public func shortcutsCreateDocument(
        in collectionID: UUID,
        primaryTitle: String?,
        namedFields: [String: String],
        isPinned: Bool
    ) throws -> DocumentRecord {
        guard let col = collections.first(where: { $0.id == collectionID }),
              isCollectionAccessible(col) else {
            throw CurioSecurityError.vaultLocked
        }
        let count = documents(in: col.id).count
        guard proStore.canInsertDocuments(currentCountInCollection: count, adding: 1) else {
            showProPaywallSheet = true
            throw NSError(
                domain: "CurioPro",
                code: 402,
                userInfo: [NSLocalizedDescriptionKey: "Free tier includes up to \(CurioProStore.freeDocumentCapPerCollection) documents per collection. Unlock Curio Pro for unlimited documents."]
            )
        }

        let cFields = fields(for: col.id)
        var values: [UUID: FieldValue] = [:]
        if let primaryTitle = primaryTitle?.trimmingCharacters(in: .whitespacesAndNewlines),
           !primaryTitle.isEmpty,
           let tf = cFields.first(where: \.isPrimaryTitle) ?? cFields.first(where: { $0.kind == .text }) {
            values[tf.id] = .text(primaryTitle)
        }

        for (rawKey, rawVal) in namedFields {
            let cleanKey = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanVal = rawVal.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanKey.isEmpty, !cleanVal.isEmpty else { continue }
            if let field = cFields.first(where: { $0.name.caseInsensitiveCompare(cleanKey) == .orderedSame }),
               !field.kind.isComputed,
               field.kind != .secret,
               field.kind != .image {
                let parsed = SpreadsheetBridgeCodec.resolveIncomingFieldValue(cleanVal, for: field, in: formulaContext)
                if !parsed.isEmpty {
                    values[field.id] = parsed
                }
            }
        }

        let doc = DocumentRecord(collectionID: col.id, isFavorite: isPinned, values: values)
        try database.upsertDocument(doc, collectionFields: cFields, collectionIsLocked: col.isLocked)
        syncCoordinator.recordLocalFieldEdits(docID: doc.id, editedFieldIDs: Set(values.keys))
        try reloadFromDatabase()
        scheduleAutomaticSyncIfEnabled()
        return documentsByID[doc.id] ?? doc
    }

    @discardableResult
    public func shortcutsAutoFillDocument(
        in collectionID: UUID,
        query: String
    ) async throws -> DocumentRecord {
        guard let col = collections.first(where: { $0.id == collectionID }),
              isCollectionAccessible(col) else {
            throw CurioSecurityError.vaultLocked
        }
        let count = documents(in: col.id).count
        guard proStore.canInsertDocuments(currentCountInCollection: count, adding: 1) else {
            showProPaywallSheet = true
            throw NSError(
                domain: "CurioPro",
                code: 402,
                userInfo: [NSLocalizedDescriptionKey: "Free tier includes up to \(CurioProStore.freeDocumentCapPerCollection) documents per collection. Unlock Curio Pro for unlimited documents."]
            )
        }

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = try await catalogService.search(
            query: trimmed,
            category: col.catalogCategory,
            customConfig: col.customCatalogConfig
        )
        guard let item = matches.first else {
            throw NSError(
                domain: "CurioCatalog",
                code: 404,
                userInfo: [NSLocalizedDescriptionKey: "No catalog match found for \"\(trimmed)\"."]
            )
        }

        let encKey = col.isLocked ? (try? vaultKeyManager.resolveOrCreateActiveKey()) : nil
        let coverRef = await catalogService.resolveAndIngestArtwork(
            for: item,
            category: col.catalogCategory,
            into: mediaVault,
            encryptionKey: encKey
        )

        var cFields = fields(for: col.id)
        if (item.artworkURL != nil || coverRef != nil),
           !cFields.contains(where: { $0.isCoverImage || $0.kind == .image }) {
            let coverField = FieldDefinition(
                collectionID: col.id,
                name: "Cover",
                kind: .image,
                sortOrder: cFields.count,
                isCoverImage: true,
                showInTable: false
            )
            saveField(coverField)
            cFields = fields(for: col.id)
        }
        let populated = CatalogService.applyCatalogItem(
            item,
            coverMedia: coverRef,
            to: cFields,
            existingValues: [:]
        )
        let doc = DocumentRecord(collectionID: col.id, values: populated)
        try database.upsertDocument(doc, collectionFields: cFields, collectionIsLocked: col.isLocked)
        syncCoordinator.recordLocalFieldEdits(docID: doc.id, editedFieldIDs: Set(populated.keys))
        try reloadFromDatabase()
        scheduleAutomaticSyncIfEnabled()
        return documentsByID[doc.id] ?? doc
    }

    @discardableResult
    public func shortcutsUpdateDocument(
        id: UUID,
        namedFields: [String: String],
        isPinned: Bool?
    ) throws -> DocumentRecord {
        guard var doc = documentsByID[id],
              let col = collections.first(where: { $0.id == doc.collectionID }),
              isCollectionAccessible(col) else {
            throw CurioSecurityError.vaultLocked
        }
        if let isPinned {
            doc.isFavorite = isPinned
        }
        let cFields = fields(for: col.id)
        var changed = Set<UUID>()
        for (rawKey, rawVal) in namedFields {
            let cleanKey = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanVal = rawVal.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanKey.isEmpty,
                  let field = cFields.first(where: { $0.name.caseInsensitiveCompare(cleanKey) == .orderedSame }),
                  !field.kind.isComputed,
                  field.kind != .secret,
                  field.kind != .image else { continue }
            if cleanVal.isEmpty {
                doc.values.removeValue(forKey: field.id)
                changed.insert(field.id)
            } else {
                let parsed = SpreadsheetBridgeCodec.resolveIncomingFieldValue(cleanVal, for: field, in: formulaContext)
                doc.values[field.id] = parsed
                changed.insert(field.id)
            }
        }
        doc.updatedAt = Date()
        try database.upsertDocument(doc, collectionFields: cFields, collectionIsLocked: col.isLocked)
        if !changed.isEmpty {
            syncCoordinator.recordLocalFieldEdits(docID: doc.id, editedFieldIDs: changed)
        }
        try reloadFromDatabase()
        scheduleAutomaticSyncIfEnabled()
        return documentsByID[doc.id] ?? doc
    }

    public func shortcutsDeleteDocument(id: UUID) throws {
        guard let doc = documentsByID[id],
              let col = collections.first(where: { $0.id == doc.collectionID }),
              isCollectionAccessible(col) else {
            throw CurioSecurityError.vaultLocked
        }
        try database.deleteDocuments(ids: [id])
        try reloadFromDatabase()
        if selectedDocumentID == id {
            selectedDocumentID = nil
        }
        scheduleAutomaticSyncIfEnabled()
    }

    @discardableResult
    public func shortcutsCreateCollection(
        name: String,
        templateID: String?
    ) throws -> CollectionSchema {
        let cleanedTemplate = templateID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let blueprint = BuiltInTemplates.all.first {
            !cleanedTemplate.isEmpty
                && ($0.id.caseInsensitiveCompare(cleanedTemplate) == .orderedSame
                    || $0.name.caseInsensitiveCompare(cleanedTemplate) == .orderedSame)
        }
        if let created = createCollection(
            blueprint: blueprint,
            name: name,
            iconName: blueprint?.iconName ?? "folder.fill",
            accentHex: blueprint?.accentHex ?? "#007AFF",
            parentID: nil,
            isLocked: false,
            localOnly: false,
            autoFillEnabled: blueprint != nil,
            catalogCategory: .books,
            groupingMode: .dividers
        ) {
            return created
        }
        throw NSError(
            domain: "CurioDatabase",
            code: 500,
            userInfo: [NSLocalizedDescriptionKey: "Unable to create collection."]
        )
    }

    public func shortcutsOpenCollection(id: UUID, openCharts: Bool) {
        openCollectionInUI(id, openCharts: openCharts)
    }

    public func shortcutsOpenDocument(id: UUID) {
        openDocumentInUI(id)
    }

    public func shortcutsExportSpreadsheet(
        collectionID: UUID,
        format: SpreadsheetExportFormat
    ) throws -> (filename: String, mimeType: String, content: String) {
        guard let payload = exportCollectionTable(collectionID: collectionID, format: format) else {
            throw CurioSecurityError.vaultLocked
        }
        return payload
    }

    @discardableResult
    public func shortcutsUpsertSpreadsheet(
        data: Data,
        into collectionID: UUID,
        addNewColumns: Bool
    ) throws -> SpreadsheetUpsertPlan {
        try upsertSpreadsheetData(data, into: collectionID, addNewColumns: addNewColumns)
    }

    public func showToast(_ text: String) {
        toastMessage = text
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            if self?.toastMessage == text {
                self?.toastMessage = nil
            }
        }
    }
}
