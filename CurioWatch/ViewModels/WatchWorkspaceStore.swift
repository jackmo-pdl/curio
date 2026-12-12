import CurioCore
import Foundation
import Observation
import SwiftUI
#if canImport(WidgetKit)
import WidgetKit
#endif
#if canImport(WatchKit)
import WatchKit
#endif

public enum WatchRootDestination: Hashable {
    case workflows
    case activeStopwatch
    case collection(UUID)
    case healthSync
    case syncAndVault
}

@MainActor
@Observable
public final class WatchWorkspaceStore: CurioShortcutsHostStore {
    public static let shared: WatchWorkspaceStore = {
        do {
            return try WatchWorkspaceStore()
        } catch {
            fatalError("Unable to initialize CurioWatch SQLite store: \(error.localizedDescription)")
        }
    }()

    // MARK: - Core Services
    public let storageRootURL: URL
    public let database: CurioDatabase
    public let mediaVault: MediaVault
    public let cipher: SecretFieldCipher
    public let vaultKeyManager: CurioVaultKeyManager
    public let syncKeyring: CurioSyncKeyring
    public let syncCoordinator: CurioSyncCoordinator
    public let watchSyncProcessor: WatchSyncEndpointProcessor
    public let iCloudRelay = ZeroKnowledgeiCloudRelay.shared

    // MARK: - Hydrated Domain State
    public private(set) var collections: [CollectionSchema] = []
    public private(set) var picklists: [PicklistDefinition] = []
    public private(set) var fieldsByCollection: [UUID: [FieldDefinition]] = [:]
    public private(set) var documentsByID: [UUID: DocumentRecord] = [:]
    public private(set) var orderedDocumentIDs: [UUID] = []
    public private(set) var inverseLinksIndex: [FormulaEvaluationContext.InverseLinkKey: [UUID]] = [:]

    // MARK: - Watch Companion State
    public var workflows: [WatchWorkflowPreset] = []
    public var healthMappings: [UUID: WatchHealthCollectionMapping] = [:]
    public var pinnedCollectionIDs: Set<UUID> = []
    public var activeStopwatch: WatchStopwatchSession?

    // MARK: - Navigation, Privacy & Sync Status
    public var selectedDestination: WatchRootDestination? = .workflows
    public var selectedDocumentID: UUID?
    public var unlockedCollectionIDs: Set<UUID> = []
    public var toastMessage: String?
    public var syncStatusSummary: String = "Not Linked"
    public var syncRevision: Int = 0
    public var isSyncing: Bool = false
    public var pendingPairingOffer: OfflinePairingOfferToken?
    public var pendingSafetyCode: String?

    private let workflowsFileURL: URL
    private let healthMappingsFileURL: URL
    private let pinnedCollectionsFileURL: URL
    private let activeStopwatchFileURL: URL

    public init(
        storageRootURL: URL? = nil,
        secretStore: SecretStoreProtocol = KeychainSecretStore()
    ) throws {
        let baseDir: URL
        if let storageRootURL {
            baseDir = storageRootURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            baseDir = appSupport.appendingPathComponent("CurioWatch", isDirectory: true)
        }
        try FileManager.default.createDirectory(at: baseDir, withIntermediateDirectories: true)
        self.storageRootURL = baseDir

        self.workflowsFileURL = baseDir.appendingPathComponent("watch_workflows_v1.json")
        self.healthMappingsFileURL = baseDir.appendingPathComponent("watch_health_mappings_v1.json")
        self.pinnedCollectionsFileURL = baseDir.appendingPathComponent("watch_pinned_collections_v1.json")
        self.activeStopwatchFileURL = baseDir.appendingPathComponent("watch_active_stopwatch_v1.json")

        let dbURL = baseDir.appendingPathComponent("CurioWatchLibrary.sqlite")
        let mediaURL = baseDir.appendingPathComponent("MediaVault", isDirectory: true)

        let vaultMgr = CurioVaultKeyManager(store: secretStore)
        self.vaultKeyManager = vaultMgr
        self.database = try CurioDatabase(databaseURL: dbURL, vaultCipher: vaultMgr)
        self.mediaVault = try MediaVault(rootDirectory: mediaURL)
        self.cipher = SecretFieldCipher(store: secretStore)

        let resolvedDeviceName: String = {
            #if canImport(WatchKit) && os(watchOS)
            return WKInterfaceDevice.current().name
            #else
            return "Apple Watch"
            #endif
        }()
        let keyring = try CurioSyncKeyring(
            secretStore: secretStore,
            defaultDeviceName: resolvedDeviceName,
            platform: "watchOS"
        )
        self.syncKeyring = keyring

        let coordinator = CurioSyncCoordinator(
            database: self.database,
            mediaVault: self.mediaVault,
            vaultKeyManager: vaultMgr,
            keyring: keyring
        )
        self.syncCoordinator = coordinator

        let processor = WatchSyncEndpointProcessor(coordinator: coordinator, isWatchEndpoint: true)
        self.watchSyncProcessor = processor

        loadPersistedCompanionState()
        try reloadFromDatabase()

        if collections.isEmpty {
            try seedInitialWristCollections()
        }
        if workflows.isEmpty {
            seedStarterWorkflowsIfNeeded()
        }
        updateSyncSummaryLabel()

        processor.onCompanionConfigReceived = { [weak self] cfg in
            Task { @MainActor in
                self?.applyCompanionConfig(cfg)
            }
        }
        processor.onSyncApplied = { [weak self] in
            Task { @MainActor in
                try? self?.reloadFromDatabase()
                self?.syncRevision &+= 1
                self?.syncStatusSummary = "Synced just now"
                self?.refreshComplicationSnapshot()
            }
        }

        CurioShortcutsRuntimeRegistry.shared.activeStore = self
        refreshComplicationSnapshot()
    }

    // MARK: - Hydrate & Starter Seed

    public func reloadFromDatabase() throws {
        let loadedCollections = try database.fetchAllCollections().sorted { $0.sortOrder < $1.sortOrder }
        let loadedPicklists = try database.fetchAllPicklists()
        let loadedFields = try database.fetchAllFields()
        let (loadedDocs, rawInverse) = try database.fetchAllDocuments()

        self.collections = loadedCollections
        self.picklists = loadedPicklists
        self.fieldsByCollection = Dictionary(grouping: loadedFields, by: \.collectionID)
            .mapValues { $0.sorted { $0.sortOrder < $1.sortOrder } }

        var byID: [UUID: DocumentRecord] = [:]
        var ordered: [UUID] = []
        for doc in loadedDocs.sorted(by: { $0.updatedAt > $1.updatedAt }) {
            byID[doc.id] = doc
            ordered.append(doc.id)
        }
        self.documentsByID = byID
        self.orderedDocumentIDs = ordered
        self.inverseLinksIndex = rawInverse
    }

    private func seedInitialWristCollections() throws {
        // Lightweight default Habits & Quick Notes collections so Watch works standalone out of the box before pairing
        let habitsCol = CollectionSchema(
            name: "Daily Habits",
            subtitle: "Wrist check-ins & streaks",
            iconName: "checkmark.circle.fill",
            accentHex: "#34C759",
            showSummaryRibbon: true
        )
        let habitNameF = FieldDefinition(collectionID: habitsCol.id, name: "Habit", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let doneF = FieldDefinition(collectionID: habitsCol.id, name: "Completed", kind: .checkbox, sortOrder: 1, showInTable: true)
        let streakF = FieldDefinition(collectionID: habitsCol.id, name: "Count", kind: .integer, sortOrder: 2, showInTable: true)
        var habitsWithSummary = habitsCol
        habitsWithSummary.summaryEntries = [
            CollectionSummaryEntry(title: "Done", fieldID: doneF.id, function: .percentTrue)
        ]

        try database.upsertCollection(habitsWithSummary)
        for f in [habitNameF, doneF, streakF] { try database.upsertField(f) }

        let starterDocs = [
            DocumentRecord(collectionID: habitsCol.id, isFavorite: true, values: [habitNameF.id: .text("Hydrate (8 cups)"), doneF.id: .boolean(false), streakF.id: .integer(3)]),
            DocumentRecord(collectionID: habitsCol.id, isFavorite: true, values: [habitNameF.id: .text("30m Movement"), doneF.id: .boolean(true), streakF.id: .integer(7)])
        ]
        for doc in starterDocs {
            try database.upsertDocument(doc, collectionFields: [habitNameF, doneF, streakF], collectionIsLocked: false)
        }

        let sessionsCol = CollectionSchema(
            name: "Focus & Timers",
            subtitle: "Wrist stopwatch sessions",
            iconName: "stopwatch.fill",
            accentHex: "#FF9500"
        )
        let sessionTitleF = FieldDefinition(collectionID: sessionsCol.id, name: "Session", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let durationF = FieldDefinition(collectionID: sessionsCol.id, name: "Duration", kind: .timeInterval, sortOrder: 1, showInTable: true)
        let dateF = FieldDefinition(collectionID: sessionsCol.id, name: "Date", kind: .date, sortOrder: 2, showInTable: true)
        let hrF = FieldDefinition(collectionID: sessionsCol.id, name: "Heart Rate", kind: .integer, sortOrder: 3, showInTable: true)
        try database.upsertCollection(sessionsCol)
        for f in [sessionTitleF, durationF, dateF, hrF] { try database.upsertField(f) }

        pinnedCollectionIDs = [habitsCol.id, sessionsCol.id]
        persistCompanionState()
        try reloadFromDatabase()
    }

    private func seedStarterWorkflowsIfNeeded() {
        guard let firstCol = collections.first else { return }
        var seeded: [WatchWorkflowPreset] = []
        if let habits = collections.first(where: { $0.name.localizedCaseInsensitiveContains("Habit") }) ?? collections.first {
            seeded.append(
                WatchWorkflowPreset(
                    title: "+1 Cup Water",
                    subtitle: habits.name,
                    iconName: "drop.fill",
                    accentHex: "#32ADE6",
                    actionKind: .incrementNumericField,
                    collectionID: habits.id,
                    targetFieldName: "Count",
                    numericDelta: 1,
                    sortOrder: 0
                )
            )
            seeded.append(
                WatchWorkflowPreset(
                    title: "Toggle Habit",
                    subtitle: habits.name,
                    iconName: "checkmark.circle.fill",
                    accentHex: "#34C759",
                    actionKind: .toggleCheckboxField,
                    collectionID: habits.id,
                    targetFieldName: "Completed",
                    sortOrder: 1
                )
            )
        }
        let timerCol = collections.first(where: { $0.name.localizedCaseInsensitiveContains("Timer") || $0.name.localizedCaseInsensitiveContains("Session") }) ?? firstCol
        seeded.append(
            WatchWorkflowPreset(
                title: "Focus Timer",
                subtitle: timerCol.name,
                iconName: "stopwatch.fill",
                accentHex: "#FF9500",
                actionKind: .startStopwatch,
                collectionID: timerCol.id,
                defaultTitleTemplate: "Deep Work ({TIME})",
                sortOrder: 2
            )
        )
        seeded.append(
            WatchWorkflowPreset(
                title: "Quick Note",
                subtitle: firstCol.name,
                iconName: "mic.fill",
                accentHex: "#5856D6",
                actionKind: .createDocument,
                collectionID: firstCol.id,
                defaultTitleTemplate: "Wrist Note ({TIME})",
                pinCreatedDocument: true,
                stampSensorsOnExecute: true,
                sortOrder: 3
            )
        )
        self.workflows = seeded
        persistCompanionState()
    }

    // MARK: - Query & Formula Helpers

    public var watchVisibleCollections: [CollectionSchema] {
        if pinnedCollectionIDs.isEmpty {
            return collections
        }
        let pinned = collections.filter { pinnedCollectionIDs.contains($0.id) }
        let rest = collections.filter { !pinnedCollectionIDs.contains($0.id) }
        return pinned + rest
    }

    public func fields(for collectionID: UUID) -> [FieldDefinition] {
        fieldsByCollection[collectionID] ?? []
    }

    public func documents(in collectionID: UUID) -> [DocumentRecord] {
        orderedDocumentIDs.compactMap { id in
            guard let doc = documentsByID[id], doc.collectionID == collectionID else { return nil }
            return doc
        }
    }

    public func makeFormulaContext() -> FormulaEvaluationContext {
        FormulaEvaluationContext(
            fieldsByCollection: fieldsByCollection,
            documentsByID: documentsByID,
            inverseLinksIndex: inverseLinksIndex
        )
    }

    public func isCollectionUnlocked(_ collection: CollectionSchema) -> Bool {
        if !collection.isLocked { return true }
        return unlockedCollectionIDs.contains(collection.id) && vaultKeyManager.isVaultKeyAvailable
    }

    // MARK: - Security & Always-On Lock

    public func lockAllProtectedCollections() {
        unlockedCollectionIDs.removeAll()
    }

    public func unlockCollection(_ collection: CollectionSchema) async -> Bool {
        guard collection.isLocked else { return true }
        do {
            let ok = try await BiometricGate.authenticate(reason: "Unlock \(collection.name)")
            guard ok else { return false }
            _ = try vaultKeyManager.resolveOrCreateActiveKey()
            try reloadFromDatabase()
            unlockedCollectionIDs.insert(collection.id)
            return true
        } catch {
            showToast(error.localizedDescription)
            return false
        }
    }

    public func revealSecretValue(_ envelope: EncryptedSecretEnvelope, in collection: CollectionSchema, fieldID: UUID) async -> String? {
        do {
            let ok = try await BiometricGate.authenticate(reason: "Reveal secret in \(collection.name)")
            guard ok else { return nil }
            return try cipher.decrypt(envelope: envelope, collectionID: collection.id, fieldID: fieldID)
        } catch {
            showToast(error.localizedDescription)
            return nil
        }
    }

    // MARK: - Wrist Field Updates, Workflows & Stopwatch

    public func updateDocumentField(
        docID: UUID,
        field: FieldDefinition,
        newValue: FieldValue
    ) {
        guard var doc = documentsByID[docID],
              let col = collections.first(where: { $0.id == doc.collectionID }) else { return }
        if col.isLocked && !isCollectionUnlocked(col) {
            showToast("Unlock collection first")
            return
        }
        doc.values[field.id] = newValue
        doc.updatedAt = Date()
        do {
            try database.upsertDocument(doc, collectionFields: fields(for: col.id), collectionIsLocked: col.isLocked)
            syncCoordinator.recordLocalFieldEdits(docID: doc.id, editedFieldIDs: [field.id])
            try reloadFromDatabase()
            refreshComplicationSnapshot()
            WatchSessionClient.shared.pushPendingChanges()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    @discardableResult
    public func quickCreateDocument(
        in collection: CollectionSchema,
        title: String,
        sensorSample: WatchSensorStampSample? = nil
    ) -> DocumentRecord? {
        if colRequiresUnlock(collection) {
            showToast("Unlock collection first")
            return nil
        }
        let preset = WatchWorkflowPreset(
            title: title,
            actionKind: .createDocument,
            collectionID: collection.id,
            defaultTitleTemplate: title,
            stampSensorsOnExecute: sensorSample != nil
        )
        do {
            let outcome = try WatchCompanionEngine.executeWorkflow(
                preset,
                in: database,
                coordinator: syncCoordinator,
                isCollectionUnlocked: isCollectionUnlocked(collection),
                sensorSample: sensorSample
            )
            try reloadFromDatabase()
            refreshComplicationSnapshot()
            WatchSessionClient.shared.pushPendingChanges()
            showToast(outcome.confirmationMessage)
            return outcome.updatedOrCreatedDocumentID.flatMap { documentsByID[$0] }
        } catch {
            showToast(error.localizedDescription)
            return nil
        }
    }

    public func triggerWorkflow(_ preset: WatchWorkflowPreset, sensorSample: WatchSensorStampSample? = nil) {
        let unlocked = collections.first(where: { $0.id == preset.collectionID }).map { isCollectionUnlocked($0) } ?? true
        do {
            let outcome = try WatchCompanionEngine.executeWorkflow(
                preset,
                in: database,
                coordinator: syncCoordinator,
                isCollectionUnlocked: unlocked,
                sensorSample: sensorSample
            )
            if let started = outcome.startedStopwatch {
                activeStopwatch = started
                persistCompanionState()
                selectedDestination = .activeStopwatch
            }
            try reloadFromDatabase()
            refreshComplicationSnapshot()
            WatchSessionClient.shared.pushPendingChanges()
            showToast(outcome.confirmationMessage)
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func startStopwatch(
        in collection: CollectionSchema,
        targetDocument: DocumentRecord? = nil,
        sessionTitle: String? = nil,
        mode: WatchStopwatchCommitMode = .createSessionDocument
    ) {
        let colFields = fields(for: collection.id)
        let durationField = colFields.first { $0.kind == .timeInterval }
        let resolvedTitle = sessionTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackTitle = targetDocument?.primaryTitle(fields: colFields) ?? "\(collection.resolvedItemSingularCapitalized) Session"
        activeStopwatch = WatchStopwatchSession(
            collectionID: collection.id,
            targetDocumentID: targetDocument?.id,
            durationFieldID: durationField?.id,
            sessionTitle: (resolvedTitle?.isEmpty == false) ? resolvedTitle! : fallbackTitle,
            mode: mode
        )
        persistCompanionState()
        refreshComplicationSnapshot()
        selectedDestination = .activeStopwatch
    }

    public func togglePauseActiveStopwatch() {
        guard var session = activeStopwatch else { return }
        if session.isRunning {
            session.pause()
        } else {
            session.resume()
        }
        activeStopwatch = session
        persistCompanionState()
        refreshComplicationSnapshot()
    }

    public func recordStopwatchLap() {
        guard var session = activeStopwatch else { return }
        session.recordLap()
        activeStopwatch = session
        persistCompanionState()
    }

    public func finishAndSaveStopwatch(sensorSample: WatchSensorStampSample? = nil) {
        guard var session = activeStopwatch else { return }
        session.pause()
        let unlocked = collections.first(where: { $0.id == session.collectionID }).map { isCollectionUnlocked($0) } ?? true
        do {
            _ = try WatchCompanionEngine.commitStopwatchSession(
                session,
                in: database,
                coordinator: syncCoordinator,
                isCollectionUnlocked: unlocked,
                sensorSample: sensorSample
            )
            activeStopwatch = nil
            persistCompanionState()
            try reloadFromDatabase()
            refreshComplicationSnapshot()
            WatchSessionClient.shared.pushPendingChanges()
            showToast("Saved session")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func discardActiveStopwatch() {
        activeStopwatch = nil
        persistCompanionState()
        refreshComplicationSnapshot()
    }

    // MARK: - Opt-In HealthKit Snapshot Ingestion

    public func saveHealthMapping(_ mapping: WatchHealthCollectionMapping) {
        healthMappings[mapping.collectionID] = mapping
        persistCompanionState()
    }

    public func ingestDailyHealthSample(_ sample: WatchSensorStampSample, into collectionID: UUID) {
        let mapping = healthMappings[collectionID] ?? WatchHealthCollectionMapping(collectionID: collectionID, isEnabled: true)
        let unlocked = collections.first(where: { $0.id == collectionID }).map { isCollectionUnlocked($0) } ?? true
        do {
            _ = try WatchCompanionEngine.upsertDailyHealthSnapshot(
                sample: sample,
                mapping: mapping,
                in: database,
                coordinator: syncCoordinator,
                isCollectionUnlocked: unlocked
            )
            try reloadFromDatabase()
            refreshComplicationSnapshot()
            WatchSessionClient.shared.pushPendingChanges()
            showToast("Logged Health snapshot")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    // MARK: - Standalone CloudKit + Paired WCSession Sync

    public func syncNow() async {
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }

        WatchSessionClient.shared.pushPendingChanges()

        if !CurioPrivacyPolicy.shared.isOfflineModeEnabled,
           CurioSyncSettings.shared.isEncryptediCloudRelayEnabled,
           !syncKeyring.trustedPeers.isEmpty {
            do {
                let res = try await iCloudRelay.synchronize(using: syncCoordinator)
                if res.pulled > 0 || res.pushed > 0 {
                    try? reloadFromDatabase()
                    refreshComplicationSnapshot()
                }
                syncStatusSummary = "Synced (\(res.pulled)↓ \(res.pushed)↑)"
            } catch {
                syncStatusSummary = error.localizedDescription
            }
        } else {
            updateSyncSummaryLabel()
        }
        syncRevision &+= 1
    }

    public func refreshComplicationSnapshot() {
        let docsByCol = Dictionary(grouping: documentsByID.values, by: \.collectionID)
        let snapshot = WatchComplicationSnapshot.build(
            collections: watchVisibleCollections,
            fieldsByCollection: fieldsByCollection,
            documentsByCollection: docsByCol,
            formulaContext: makeFormulaContext(),
            unlockedCollectionIDs: unlockedCollectionIDs,
            activeStopwatch: activeStopwatch,
            workflows: workflows
        )
        try? snapshot.save(fallbackDirectoryURL: storageRootURL)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    public func showToast(_ message: String) {
        toastMessage = message
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.2))
            if self.toastMessage == message {
                self.toastMessage = nil
            }
        }
    }

    // MARK: - Persistence Helpers

    public func applyCompanionConfig(_ cfg: WatchCompanionConfigPayload) {
        if !cfg.workflows.isEmpty {
            self.workflows = cfg.workflows.sorted { $0.sortOrder < $1.sortOrder }
        }
        for m in cfg.healthMappings {
            self.healthMappings[m.collectionID] = m
        }
        if !cfg.pinnedCollectionIDs.isEmpty {
            self.pinnedCollectionIDs = Set(cfg.pinnedCollectionIDs)
        }
        persistCompanionState()
        refreshComplicationSnapshot()
    }

    private func loadPersistedCompanionState() {
        if let data = try? Data(contentsOf: workflowsFileURL),
           let decoded = try? JSONDecoder().decode([WatchWorkflowPreset].self, from: data) {
            self.workflows = decoded
        }
        if let data = try? Data(contentsOf: healthMappingsFileURL),
           let decoded = try? JSONDecoder().decode([UUID: WatchHealthCollectionMapping].self, from: data) {
            self.healthMappings = decoded
        }
        if let data = try? Data(contentsOf: pinnedCollectionsFileURL),
           let decoded = try? JSONDecoder().decode([UUID].self, from: data) {
            self.pinnedCollectionIDs = Set(decoded)
        }
        if let data = try? Data(contentsOf: activeStopwatchFileURL),
           let decoded = try? JSONDecoder().decode(WatchStopwatchSession.self, from: data) {
            self.activeStopwatch = decoded
        }
    }

    public func persistCompanionState() {
        if let data = try? JSONEncoder().encode(workflows) {
            try? data.write(to: workflowsFileURL, options: .atomic)
        }
        if let data = try? JSONEncoder().encode(healthMappings) {
            try? data.write(to: healthMappingsFileURL, options: .atomic)
        }
        if let data = try? JSONEncoder().encode(Array(pinnedCollectionIDs)) {
            try? data.write(to: pinnedCollectionsFileURL, options: .atomic)
        }
        if let activeStopwatch, let data = try? JSONEncoder().encode(activeStopwatch) {
            try? data.write(to: activeStopwatchFileURL, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: activeStopwatchFileURL)
        }
    }

    public func updateSyncSummaryLabel() {
        if syncKeyring.trustedPeers.isEmpty {
            syncStatusSummary = "Not Linked"
        } else if let latest = syncKeyring.trustedPeers.compactMap(\.lastSyncedAt).max() {
            syncStatusSummary = "Synced \(latest.formatted(.relative(presentation: .named)))"
        } else {
            syncStatusSummary = "\(syncKeyring.trustedPeers.count) Linked"
        }
    }

    private func colRequiresUnlock(_ col: CollectionSchema) -> Bool {
        col.isLocked && !isCollectionUnlocked(col)
    }

    // MARK: - CurioShortcutsHostStore Conformance

    public func shortcutsCollections() -> [CollectionSchema] { collections }
    public func shortcutsFields(for collectionID: UUID) -> [FieldDefinition] { fields(for: collectionID) }
    public func shortcutsDocuments(in collectionID: UUID) -> [DocumentRecord] { documents(in: collectionID) }
    public func shortcutsFormulaContext() -> FormulaEvaluationContext { makeFormulaContext() }
    public func shortcutsIsCollectionUnlocked(_ collection: CollectionSchema) -> Bool { isCollectionUnlocked(collection) }

    public func shortcutsAuthenticateBiometrics(reason: String) async -> Bool {
        (try? await BiometricGate.authenticate(reason: reason)) ?? false
    }

    @discardableResult
    public func shortcutsCreateDocument(
        in collectionID: UUID,
        primaryTitle: String?,
        namedFields: [String: String],
        isPinned: Bool
    ) throws -> DocumentRecord {
        guard let col = collections.first(where: { $0.id == collectionID }) else {
            throw WatchCompanionError.collectionNotFound
        }
        let preset = WatchWorkflowPreset(
            title: primaryTitle ?? "New Item",
            actionKind: .createDocument,
            collectionID: col.id,
            defaultTitleTemplate: primaryTitle ?? "New Item",
            fieldAssignments: namedFields,
            pinCreatedDocument: isPinned
        )
        let res = try WatchCompanionEngine.executeWorkflow(
            preset,
            in: database,
            coordinator: syncCoordinator,
            isCollectionUnlocked: isCollectionUnlocked(col)
        )
        try reloadFromDatabase()
        refreshComplicationSnapshot()
        WatchSessionClient.shared.pushPendingChanges()
        guard let docID = res.updatedOrCreatedDocumentID, let doc = documentsByID[docID] else {
            throw WatchCompanionError.noTargetDocumentAvailable
        }
        return doc
    }

    @discardableResult
    public func shortcutsAutoFillDocument(in collectionID: UUID, query: String) async throws -> DocumentRecord {
        try shortcutsCreateDocument(in: collectionID, primaryTitle: query, namedFields: [:], isPinned: false)
    }

    @discardableResult
    public func shortcutsUpdateDocument(
        id: UUID,
        namedFields: [String: String],
        isPinned: Bool?
    ) throws -> DocumentRecord {
        guard var doc = documentsByID[id],
              let col = collections.first(where: { $0.id == doc.collectionID }) else {
            throw WatchCompanionError.noTargetDocumentAvailable
        }
        let colFields = fields(for: col.id)
        var edited: Set<UUID> = []
        for (rawName, rawVal) in namedFields {
            if let f = colFields.first(where: { $0.name.caseInsensitiveCompare(rawName) == .orderedSame }),
               f.kind != .secret, !f.kind.isComputed {
                doc.values[f.id] = FieldValue.parseCSVCell(rawVal, as: f.kind)
                edited.insert(f.id)
            }
        }
        if let isPinned {
            doc.isFavorite = isPinned
        }
        doc.updatedAt = Date()
        try database.upsertDocument(doc, collectionFields: colFields, collectionIsLocked: col.isLocked)
        syncCoordinator.recordLocalFieldEdits(docID: doc.id, editedFieldIDs: edited)
        try reloadFromDatabase()
        refreshComplicationSnapshot()
        WatchSessionClient.shared.pushPendingChanges()
        return doc
    }

    public func shortcutsDeleteDocument(id: UUID) throws {
        try database.deleteDocuments(ids: [id])
        try reloadFromDatabase()
        refreshComplicationSnapshot()
        WatchSessionClient.shared.pushPendingChanges()
    }

    @discardableResult
    public func shortcutsCreateCollection(name: String, templateID: String?) throws -> CollectionSchema {
        let col = CollectionSchema(name: name, sortOrder: collections.count)
        let titleF = FieldDefinition(collectionID: col.id, name: "Title", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        try database.upsertCollection(col)
        try database.upsertField(titleF)
        try reloadFromDatabase()
        refreshComplicationSnapshot()
        return col
    }

    public func shortcutsOpenCollection(id: UUID, openCharts: Bool) {
        selectedDestination = .collection(id)
    }

    public func shortcutsOpenDocument(id: UUID) {
        if let doc = documentsByID[id] {
            selectedDestination = .collection(doc.collectionID)
            selectedDocumentID = doc.id
        }
    }

    public func shortcutsExportSpreadsheet(
        collectionID: UUID,
        format: SpreadsheetExportFormat
    ) throws -> (filename: String, mimeType: String, content: String) {
        guard let col = collections.first(where: { $0.id == collectionID }) else {
            throw WatchCompanionError.collectionNotFound
        }
        let csv = CSVAndJSONCodec.exportCSV(
            collection: col,
            fields: fields(for: col.id),
            documents: documents(in: col.id),
            context: makeFormulaContext()
        )
        return ("\(col.name).csv", "text/csv", csv)
    }

    @discardableResult
    public func shortcutsUpsertSpreadsheet(
        data: Data,
        into collectionID: UUID,
        addNewColumns: Bool
    ) throws -> SpreadsheetUpsertPlan {
        guard let col = collections.first(where: { $0.id == collectionID }) else {
            throw WatchCompanionError.collectionNotFound
        }
        let plan = try SpreadsheetBridgeCodec.planSpreadsheetUpsert(
            data: data,
            into: col,
            existingFields: fields(for: col.id),
            existingDocuments: documents(in: col.id),
            context: makeFormulaContext(),
            addNewColumns: addNewColumns
        )
        for newF in plan.createdFields {
            try database.upsertField(newF)
        }
        let updatedFields = try database.fetchAllFields().filter { $0.collectionID == col.id }
        for doc in (plan.insertedDocuments + plan.updatedDocuments) {
            try database.upsertDocument(doc, collectionFields: updatedFields, collectionIsLocked: col.isLocked)
        }
        try reloadFromDatabase()
        refreshComplicationSnapshot()
        return plan
    }
}
