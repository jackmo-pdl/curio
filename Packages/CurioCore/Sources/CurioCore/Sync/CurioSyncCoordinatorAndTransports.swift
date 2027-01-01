import Compression
import CryptoKit
import Foundation
import Network

// MARK: - 5. Delta Sync Batch, HLC Smart Merge & Tiered Encrypted MediaVault

public struct SyncedMediaAssetPayload: Codable, Sendable {
    public var reference: MediaReference
    public var collectionIsLocked: Bool
    public var thumbnailPlaintextBytes: Data?
    public var originalPlaintextBytes: Data?
}

public struct SyncedDocumentPayload: Codable, Sendable {
    public var record: DocumentRecord
    public var fieldHLCs: [UUID: FieldHLCStamp]
}

public struct SyncDeltaBatch: Codable, Sendable {
    public var senderDeviceName: String
    public var generatedAt: Date
    public var upsertedCollections: [CollectionSchema]
    public var deletedCollectionIDs: [UUID]
    public var deletedCollectionStamps: [UUID: FieldHLCStamp]?
    public var upsertedPicklists: [PicklistDefinition]
    public var deletedPicklistIDs: [UUID]
    public var deletedPicklistStamps: [UUID: FieldHLCStamp]?
    public var upsertedFields: [FieldDefinition]
    public var deletedFieldIDs: [UUID]
    public var deletedFieldStamps: [UUID: FieldHLCStamp]?
    public var upsertedSavedViews: [SavedViewDefinition]
    public var deletedSavedViewIDs: [UUID]
    public var deletedSavedViewStamps: [UUID: FieldHLCStamp]?
    public var upsertedDocuments: [SyncedDocumentPayload]
    public var deletedDocumentIDs: [UUID]
    public var deletedDocumentStamps: [UUID: FieldHLCStamp]?
    public var mediaAssets: [SyncedMediaAssetPayload]
    public var clusterRoster: SignedClusterRoster?

    public init(
        senderDeviceName: String,
        generatedAt: Date,
        upsertedCollections: [CollectionSchema],
        deletedCollectionIDs: [UUID],
        deletedCollectionStamps: [UUID: FieldHLCStamp]? = nil,
        upsertedPicklists: [PicklistDefinition],
        deletedPicklistIDs: [UUID],
        deletedPicklistStamps: [UUID: FieldHLCStamp]? = nil,
        upsertedFields: [FieldDefinition],
        deletedFieldIDs: [UUID],
        deletedFieldStamps: [UUID: FieldHLCStamp]? = nil,
        upsertedSavedViews: [SavedViewDefinition],
        deletedSavedViewIDs: [UUID],
        deletedSavedViewStamps: [UUID: FieldHLCStamp]? = nil,
        upsertedDocuments: [SyncedDocumentPayload],
        deletedDocumentIDs: [UUID],
        deletedDocumentStamps: [UUID: FieldHLCStamp]? = nil,
        mediaAssets: [SyncedMediaAssetPayload],
        clusterRoster: SignedClusterRoster? = nil
    ) {
        self.senderDeviceName = senderDeviceName
        self.generatedAt = generatedAt
        self.upsertedCollections = upsertedCollections
        self.deletedCollectionIDs = deletedCollectionIDs
        self.deletedCollectionStamps = deletedCollectionStamps
        self.upsertedPicklists = upsertedPicklists
        self.deletedPicklistIDs = deletedPicklistIDs
        self.deletedPicklistStamps = deletedPicklistStamps
        self.upsertedFields = upsertedFields
        self.deletedFieldIDs = deletedFieldIDs
        self.deletedFieldStamps = deletedFieldStamps
        self.upsertedSavedViews = upsertedSavedViews
        self.deletedSavedViewIDs = deletedSavedViewIDs
        self.deletedSavedViewStamps = deletedSavedViewStamps
        self.upsertedDocuments = upsertedDocuments
        self.deletedDocumentIDs = deletedDocumentIDs
        self.deletedDocumentStamps = deletedDocumentStamps
        self.mediaAssets = mediaAssets
        self.clusterRoster = clusterRoster
    }

    public var isEmpty: Bool {
        upsertedCollections.isEmpty &&
        deletedCollectionIDs.isEmpty &&
        upsertedPicklists.isEmpty &&
        deletedPicklistIDs.isEmpty &&
        upsertedFields.isEmpty &&
        deletedFieldIDs.isEmpty &&
        upsertedSavedViews.isEmpty &&
        deletedSavedViewIDs.isEmpty &&
        upsertedDocuments.isEmpty &&
        deletedDocumentIDs.isEmpty &&
        mediaAssets.isEmpty
    }
}

/// Monotonic Hybrid Logical Clock generator (`physicalMillis`, `counter`, `deviceID`).
public final class HybridLogicalClock: @unchecked Sendable {
    private let lock = NSLock()
    private var lastPhysicalMs: Int64 = 0
    private var counter: Int32 = 0
    public let deviceID: String

    public init(deviceID: UUID = UUID()) {
        self.deviceID = deviceID.uuidString.uppercased()
    }

    public init(deviceIDString: String) {
        self.deviceID = deviceIDString
    }

    public func tick(now: Date = Date()) -> FieldHLCStamp {
        next(deviceID: deviceID, now: now)
    }

    public func next(deviceID overrideDeviceID: String? = nil, now: Date = Date()) -> FieldHLCStamp {
        lock.lock()
        defer { lock.unlock() }
        let wallMs = FieldValue.clampedInt64(now.timeIntervalSince1970 * 1000.0)
        if wallMs > lastPhysicalMs {
            lastPhysicalMs = wallMs
            counter = 0
        } else {
            counter &+= 1
        }
        return FieldHLCStamp(
            physicalMillis: lastPhysicalMs,
            counter: counter,
            deviceID: overrideDeviceID ?? deviceID
        )
    }

    public func observe(_ remote: FieldHLCStamp, now: Date = Date()) {
        lock.lock()
        defer { lock.unlock() }
        let wallMs = FieldValue.clampedInt64(now.timeIntervalSince1970 * 1000.0)
        let maxPhys = max(wallMs, max(lastPhysicalMs, remote.physicalMillis))
        if maxPhys == lastPhysicalMs && maxPhys == remote.physicalMillis {
            counter = max(counter, remote.counter) &+ 1
        } else if maxPhys == lastPhysicalMs {
            counter &+= 1
        } else if maxPhys == remote.physicalMillis {
            lastPhysicalMs = maxPhys
            counter = remote.counter &+ 1
        } else {
            lastPhysicalMs = maxPhys
            counter = 0
        }
    }
}

/// Coordinates building padded sealed sync envelopes from SQLite `sync_change_log`
/// and applying incoming envelopes with per-field HLC Smart Merge + `"Keep on This Device Only"` isolation.
public final class CurioSyncCoordinator: @unchecked Sendable {
    /// Target maximum uncompressed payload budget per outbound `SyncDeltaBatch` page (`4 MB`) so multi-megabyte
    /// workspaces stream smoothly in bounded `PaddedSealedEnvelope` frames across LAN, BlindMailbox, and CloudKit (`SEC-17`).
    public static let maxBatchPayloadBudgetBytes: Int = 4 * 1024 * 1024
    /// Retains aged `deleted_entities` tombstones for 180 days before automatic background compaction (`SEC-20`).
    private static let tombstoneRetentionMillis: Int64 = 180 * 24 * 60 * 60 * 1000

    public let database: CurioDatabase
    public let mediaVault: MediaVault
    public let vaultKeyManager: CurioVaultKeyManager
    public let keyring: CurioSyncKeyring
    public let hlc: HybridLogicalClock
    private let coordinatorLock = NSLock()
    private var stagedOutboundByTransport: [String: (envelope: PaddedSealedEnvelope, targetSeq: Int64)] = [:]
    private struct PendingMediaAssetDescriptor: Sendable {
        let reference: MediaReference
        let collectionIsLocked: Bool
        let includeOriginals: Bool
        let estimatedSerializedBytes: Int
    }

    private struct PendingOutboundPage: Sendable {
        var batch: SyncDeltaBatch
        let pendingMedia: [PendingMediaAssetDescriptor]
    }

    private var pendingOutboundPagesByTransport: [String: (remainingPages: [PendingOutboundPage], targetSeq: Int64)] = [:]

    public init(
        database: CurioDatabase,
        mediaVault: MediaVault,
        vaultKeyManager: CurioVaultKeyManager,
        keyring: CurioSyncKeyring
    ) {
        self.database = database
        self.mediaVault = mediaVault
        self.vaultKeyManager = vaultKeyManager
        self.keyring = keyring
        let localDevID = keyring.localDeviceDescriptor.deviceID
        self.hlc = HybridLogicalClock(deviceID: localDevID)
        database.setLocalSyncDeviceID(localDevID.uuidString.uppercased())
    }

    /// Stamps HLC metadata for locally modified fields on a document.
    public func recordLocalFieldEdits(docID: UUID, editedFieldIDs: Set<UUID>) {
        guard !editedFieldIDs.isEmpty else { return }
        coordinatorLock.lock()
        defer { coordinatorLock.unlock() }
        var map = (try? database.fetchFieldHLCMap(for: docID)) ?? [:]
        let stamp = hlc.tick()
        for fid in editedFieldIDs {
            map[fid] = stamp
        }
        try? database.upsertFieldHLCMap(map, for: docID)
    }

    /// Collects all unsynced mutations since the transport's cursor (excluding `localOnly` collections)
    /// and seals them into a padded, ratcheted `PaddedSealedEnvelope`. Returns `nil` if no syncable changes exist.
    public func produceOutboundEnvelopeIfNeeded(
        includeFullOriginals: Bool = true,
        transportID: String? = nil,
        channel: SyncRatchetChannel = .mesh,
        deferCursorCommit: Bool = false,
        allowSolitaryClusterSeed: Bool = false
    ) throws -> PaddedSealedEnvelope? {
        coordinatorLock.lock()
        defer { coordinatorLock.unlock() }

        let canPublishSolitarySeed = allowSolitaryClusterSeed && (try? keyring.currentClusterSnapshot().sameAppleIDClusterID) != nil
        guard !keyring.trustedPeers.isEmpty || canPublishSolitarySeed else { return nil }

        let pageQueueKey = (transportID?.isEmpty == false) ? transportID! : "__default__"

        // If a previous send on this transport was staged and not yet confirmed, retransmit that exact sealed envelope without advancing the ratchet!
        if let transportID, !transportID.isEmpty,
           let pending = stagedOutboundByTransport[transportID],
           pending.envelope.epochNumber == keyring.currentEpochNumber {
            if !deferCursorCommit {
                stagedOutboundByTransport.removeValue(forKey: transportID)
                if pendingOutboundPagesByTransport[pageQueueKey]?.remainingPages.isEmpty != false {
                    pendingOutboundPagesByTransport.removeValue(forKey: pageQueueKey)
                    try keyring.commitExportedChangeSeq(pending.targetSeq, forTransport: transportID)
                    pruneChangeLogAndTombstonesIfEligible()
                }
            }
            return pending.envelope
        }

        // Drain the next paged `SyncDeltaBatch` if an oversized sync batch is currently streaming on this transport (`SEC-17`)!
        // Media bytes for each queued page are hydrated on demand right before sealing so peak RAM stays O(1 page <= 4 MB).
        if var queued = pendingOutboundPagesByTransport[pageQueueKey], !queued.remainingPages.isEmpty {
            let nextPage = queued.remainingPages[0]
            let materializedBatch = try materializeOutboundPage(nextPage)
            if let transportID, !transportID.isEmpty {
                stagedOutboundByTransport.removeValue(forKey: transportID)
            }
            queued.remainingPages.removeFirst()
            if queued.remainingPages.isEmpty {
                pendingOutboundPagesByTransport.removeValue(forKey: pageQueueKey)
            } else {
                pendingOutboundPagesByTransport[pageQueueKey] = queued
            }
            let pageJSON = try JSONEncoder().encode(materializedBatch)
            let sealedPage = try PaddedSealedEnvelope.seal(plaintextJSON: pageJSON, using: keyring, channel: channel)
            if deferCursorCommit, let transportID, !transportID.isEmpty {
                stagedOutboundByTransport[transportID] = (sealedPage, queued.targetSeq)
            } else if pendingOutboundPagesByTransport[pageQueueKey] == nil {
                try keyring.commitExportedChangeSeq(queued.targetSeq, forTransport: transportID)
                pruneChangeLogAndTombstonesIfEligible()
            }
            return sealedPage
        }

        let allCols = try database.fetchAllCollections()
        let hasLockedSyncable = allCols.contains { $0.isLocked && !$0.localOnly }
        let canEphemerallyUnlockEverydayKey = !vaultKeyManager.isRAMOnlyPassphraseMode && vaultKeyManager.hasKeychainProvisionedKey
        if hasLockedSyncable && !vaultKeyManager.isVaultKeyAvailable && !canEphemerallyUnlockEverydayKey {
            throw CurioSyncError.vaultLockedCannotExportSecrets
        }

        let syncableCols = allCols.filter { !$0.localOnly }
        let startSeq = keyring.exportedChangeSeq(forTransport: transportID)
        var maxSeq = try database.maxChangeLogSequence()
        if startSeq == 0,
           maxSeq == 0,
           (!syncableCols.isEmpty || !((try? database.fetchAllPicklists()) ?? []).isEmpty) {
            maxSeq = try database.ensureNonZeroChangeLogWatermark()
        }
        let changes = try database.fetchChangeLogEntries(afterSeq: startSeq)
        guard maxSeq > 0, (startSeq == 0 || !changes.isEmpty) else { return nil }
        let syncableColIDs = Set(syncableCols.map(\.id))
        let lockedColIDs = Set(syncableCols.filter(\.isLocked).map(\.id))
        let signedRoster = try? keyring.makeSignedClusterRoster()

        let (batch, mediaDescriptors): (SyncDeltaBatch, [PendingMediaAssetDescriptor]) = try vaultKeyManager.withEphemeralSyncUnlockIfAvailable {
            let builtBatch: SyncDeltaBatch
            var collectedMedia: [PendingMediaAssetDescriptor] = []

            if startSeq == 0 {
                // Initial full snapshot for newly linked peer (excluding `localOnly` collections, including persistent delete tombstones!)
                let allPicklists = try database.fetchAllPicklists()
                let allFields = try database.fetchAllFields().filter { syncableColIDs.contains($0.collectionID) }
                let allViews = try database.fetchAllSavedViews().filter { syncableColIDs.contains($0.collectionID) }
                let (fetchedDocs, _) = try database.fetchAllDocuments()
                let allDocs = fetchedDocs.filter { syncableColIDs.contains($0.collectionID) }
                let allHLCMaps = try database.fetchAllFieldHLCMaps()
                let docTombstones = (try? database.fetchDeletedEntityTombstones(entityType: "document")) ?? [:]
                let colTombstones = (try? database.fetchDeletedEntityTombstones(entityType: "collection")) ?? [:]
                let picklistTombstones = (try? database.fetchDeletedEntityTombstones(entityType: "picklist")) ?? [:]
                let fieldTombstones = (try? database.fetchDeletedEntityTombstones(entityType: "field")) ?? [:]
                let viewTombstones = (try? database.fetchDeletedEntityTombstones(entityType: "saved_view")) ?? [:]

                var docPayloads: [SyncedDocumentPayload] = []
                docPayloads.reserveCapacity(allDocs.count)
                var seenHashes: Set<String> = []

                for doc in allDocs {
                    var hlcs = allHLCMaps[doc.id] ?? [:]
                    let fallbackStamp = FieldHLCStamp(
                        physicalMillis: FieldValue.clampedInt64(doc.updatedAt.timeIntervalSince1970 * 1000.0),
                        counter: 0,
                        deviceID: hlc.deviceID
                    )
                    for fid in doc.values.keys where hlcs[fid] == nil {
                        hlcs[fid] = fallbackStamp
                    }
                    docPayloads.append(SyncedDocumentPayload(record: doc, fieldHLCs: hlcs))
                    collectMediaDescriptors(
                        from: doc,
                        isLocked: lockedColIDs.contains(doc.collectionID),
                        includeOriginals: includeFullOriginals,
                        seenHashes: &seenHashes,
                        into: &collectedMedia
                    )
                }

                builtBatch = SyncDeltaBatch(
                    senderDeviceName: keyring.localDeviceDescriptor.deviceName,
                    generatedAt: Date(),
                    upsertedCollections: syncableCols,
                    deletedCollectionIDs: Array(colTombstones.keys),
                    deletedCollectionStamps: colTombstones.isEmpty ? nil : colTombstones,
                    upsertedPicklists: allPicklists,
                    deletedPicklistIDs: Array(picklistTombstones.keys),
                    deletedPicklistStamps: picklistTombstones.isEmpty ? nil : picklistTombstones,
                    upsertedFields: allFields,
                    deletedFieldIDs: Array(fieldTombstones.keys),
                    deletedFieldStamps: fieldTombstones.isEmpty ? nil : fieldTombstones,
                    upsertedSavedViews: allViews,
                    deletedSavedViewIDs: Array(viewTombstones.keys),
                    deletedSavedViewStamps: viewTombstones.isEmpty ? nil : viewTombstones,
                    upsertedDocuments: docPayloads,
                    deletedDocumentIDs: Array(docTombstones.keys),
                    deletedDocumentStamps: docTombstones.isEmpty ? nil : docTombstones,
                    mediaAssets: [],
                    clusterRoster: signedRoster
                )
            } else {
                // Incremental O(changed) delta from `sync_change_log`: only query the exact entity tables & document IDs touched!
                var needsPicklistUpsert = false
                var needsFieldUpsert = false
                var needsViewUpsert = false
                var needsColDelete = false
                var needsPicklistDelete = false
                var needsFieldDelete = false
                var needsViewDelete = false
                var needsDocDelete = false
                var activeUpsertedDocIDs: Set<UUID> = []

                for c in changes {
                    switch c.entityType {
                    case "collection":
                        if c.operation == "delete" { needsColDelete = true }
                    case "picklist":
                        if c.operation == "delete" { needsPicklistDelete = true } else { needsPicklistUpsert = true }
                    case "field":
                        if c.operation == "delete" { needsFieldDelete = true } else { needsFieldUpsert = true }
                    case "saved_view":
                        if c.operation == "delete" { needsViewDelete = true } else { needsViewUpsert = true }
                    case "document":
                        if c.operation == "delete" {
                            needsDocDelete = true
                            activeUpsertedDocIDs.remove(c.entityID)
                        } else {
                            activeUpsertedDocIDs.insert(c.entityID)
                        }
                    default:
                        break
                    }
                }

                let colsByID = Dictionary(uniqueKeysWithValues: syncableCols.map { ($0.id, $0) })
                let localOnlyColIDs = Set(allCols.filter(\.localOnly).map(\.id))
                let listsByID: [UUID: PicklistDefinition] = needsPicklistUpsert
                    ? Dictionary(uniqueKeysWithValues: (try database.fetchAllPicklists()).map { ($0.id, $0) })
                    : [:]
                let fieldsByID: [UUID: FieldDefinition] = needsFieldUpsert
                    ? Dictionary(uniqueKeysWithValues: (try database.fetchAllFields()).filter { syncableColIDs.contains($0.collectionID) }.map { ($0.id, $0) })
                    : [:]
                let viewsByID: [UUID: SavedViewDefinition] = needsViewUpsert
                    ? Dictionary(uniqueKeysWithValues: (try database.fetchAllSavedViews()).filter { syncableColIDs.contains($0.collectionID) }.map { ($0.id, $0) })
                    : [:]
                let fetchedDeltaDocs: [DocumentRecord] = activeUpsertedDocIDs.isEmpty
                    ? []
                    : try database.fetchDocuments(ids: Array(activeUpsertedDocIDs)).filter { syncableColIDs.contains($0.collectionID) }
                let docsByID = Dictionary(uniqueKeysWithValues: fetchedDeltaDocs.map { ($0.id, $0) })

                let colTombstones = needsColDelete ? ((try? database.fetchDeletedEntityTombstones(entityType: "collection")) ?? [:]) : [:]
                let picklistTombstones = needsPicklistDelete ? ((try? database.fetchDeletedEntityTombstones(entityType: "picklist")) ?? [:]) : [:]
                let fieldTombstones = needsFieldDelete ? ((try? database.fetchDeletedEntityTombstones(entityType: "field")) ?? [:]) : [:]
                let viewTombstones = needsViewDelete ? ((try? database.fetchDeletedEntityTombstones(entityType: "saved_view")) ?? [:]) : [:]
                let docTombstones = needsDocDelete ? ((try? database.fetchDeletedEntityTombstones(entityType: "document")) ?? [:]) : [:]

                var upCols: [UUID: CollectionSchema] = [:]
                var delCols: Set<UUID> = []
                var delColStamps: [UUID: FieldHLCStamp] = [:]
                var upLists: [UUID: PicklistDefinition] = [:]
                var delLists: Set<UUID> = []
                var delListStamps: [UUID: FieldHLCStamp] = [:]
                var upFields: [UUID: FieldDefinition] = [:]
                var delFields: Set<UUID> = []
                var delFieldStamps: [UUID: FieldHLCStamp] = [:]
                var upViews: [UUID: SavedViewDefinition] = [:]
                var delViews: Set<UUID> = []
                var delViewStamps: [UUID: FieldHLCStamp] = [:]
                var upDocs: [UUID: DocumentRecord] = [:]
                var delDocs: Set<UUID> = []
                var delDocStamps: [UUID: FieldHLCStamp] = [:]

                for c in changes {
                    let fallbackDeleteStamp = FieldHLCStamp(
                        physicalMillis: FieldValue.clampedInt64(c.changedAt.timeIntervalSince1970 * 1000.0),
                        counter: 0,
                        deviceID: hlc.deviceID
                    )
                    switch c.entityType {
                    case "collection":
                        if localOnlyColIDs.contains(c.entityID) { continue }
                        if c.operation == "delete" {
                            upCols.removeValue(forKey: c.entityID)
                            delCols.insert(c.entityID)
                            delColStamps[c.entityID] = colTombstones[c.entityID] ?? fallbackDeleteStamp
                        } else if let col = colsByID[c.entityID] {
                            delCols.remove(c.entityID)
                            delColStamps.removeValue(forKey: c.entityID)
                            upCols[c.entityID] = col
                        }
                    case "picklist":
                        if c.operation == "delete" {
                            upLists.removeValue(forKey: c.entityID)
                            delLists.insert(c.entityID)
                            delListStamps[c.entityID] = picklistTombstones[c.entityID] ?? fallbackDeleteStamp
                        } else if let list = listsByID[c.entityID] {
                            delLists.remove(c.entityID)
                            delListStamps.removeValue(forKey: c.entityID)
                            upLists[c.entityID] = list
                        }
                    case "field":
                        if c.operation == "delete" {
                            upFields.removeValue(forKey: c.entityID)
                            delFields.insert(c.entityID)
                            delFieldStamps[c.entityID] = fieldTombstones[c.entityID] ?? fallbackDeleteStamp
                        } else if let f = fieldsByID[c.entityID] {
                            delFields.remove(c.entityID)
                            delFieldStamps.removeValue(forKey: c.entityID)
                            upFields[c.entityID] = f
                        }
                    case "saved_view":
                        if c.operation == "delete" {
                            upViews.removeValue(forKey: c.entityID)
                            delViews.insert(c.entityID)
                            delViewStamps[c.entityID] = viewTombstones[c.entityID] ?? fallbackDeleteStamp
                        } else if let v = viewsByID[c.entityID] {
                            delViews.remove(c.entityID)
                            delViewStamps.removeValue(forKey: c.entityID)
                            upViews[c.entityID] = v
                        }
                    case "document":
                        if c.operation == "delete" {
                            upDocs.removeValue(forKey: c.entityID)
                            delDocs.insert(c.entityID)
                            delDocStamps[c.entityID] = docTombstones[c.entityID] ?? fallbackDeleteStamp
                        } else if let d = docsByID[c.entityID] {
                            delDocs.remove(c.entityID)
                            delDocStamps.removeValue(forKey: c.entityID)
                            upDocs[c.entityID] = d
                        }
                    default:
                        break
                    }
                }

                let deltaHLCMaps = try database.fetchFieldHLCMaps(for: Array(upDocs.keys))
                var docPayloads: [SyncedDocumentPayload] = []
                docPayloads.reserveCapacity(upDocs.count)
                var seenHashes: Set<String> = []

                for doc in upDocs.values {
                    var hlcs = deltaHLCMaps[doc.id] ?? [:]
                    let fallback = FieldHLCStamp(
                        physicalMillis: FieldValue.clampedInt64(doc.updatedAt.timeIntervalSince1970 * 1000.0),
                        counter: 0,
                        deviceID: hlc.deviceID
                    )
                    for fid in doc.values.keys where hlcs[fid] == nil {
                        hlcs[fid] = fallback
                    }
                    docPayloads.append(SyncedDocumentPayload(record: doc, fieldHLCs: hlcs))
                    collectMediaDescriptors(
                        from: doc,
                        isLocked: lockedColIDs.contains(doc.collectionID),
                        includeOriginals: includeFullOriginals,
                        seenHashes: &seenHashes,
                        into: &collectedMedia
                    )
                }

                builtBatch = SyncDeltaBatch(
                    senderDeviceName: keyring.localDeviceDescriptor.deviceName,
                    generatedAt: Date(),
                    upsertedCollections: Array(upCols.values),
                    deletedCollectionIDs: Array(delCols),
                    deletedCollectionStamps: delColStamps.isEmpty ? nil : delColStamps,
                    upsertedPicklists: Array(upLists.values),
                    deletedPicklistIDs: Array(delLists),
                    deletedPicklistStamps: delListStamps.isEmpty ? nil : delListStamps,
                    upsertedFields: Array(upFields.values),
                    deletedFieldIDs: Array(delFields),
                    deletedFieldStamps: delFieldStamps.isEmpty ? nil : delFieldStamps,
                    upsertedSavedViews: Array(upViews.values),
                    deletedSavedViewIDs: Array(delViews),
                    deletedSavedViewStamps: delViewStamps.isEmpty ? nil : delViewStamps,
                    upsertedDocuments: docPayloads,
                    deletedDocumentIDs: Array(delDocs),
                    deletedDocumentStamps: delDocStamps.isEmpty ? nil : delDocStamps,
                    mediaAssets: [],
                    clusterRoster: signedRoster
                )
            }
            return (builtBatch, collectedMedia)
        }

        if batch.isEmpty && mediaDescriptors.isEmpty {
            try? keyring.commitExportedChangeSeq(maxSeq, forTransport: transportID)
            pruneChangeLogAndTombstonesIfEligible()
            return nil
        }

        var pages = Self.splitBatchIntoPages(
            batch,
            mediaDescriptors: mediaDescriptors,
            maxPageBytes: Self.maxBatchPayloadBudgetBytes
        )
        let firstPage = pages.removeFirst()
        let materializedFirstPage = try materializeOutboundPage(firstPage)
        if !pages.isEmpty {
            pendingOutboundPagesByTransport[pageQueueKey] = (pages, maxSeq)
        } else {
            pendingOutboundPagesByTransport.removeValue(forKey: pageQueueKey)
        }

        let plaintextJSON = try JSONEncoder().encode(materializedFirstPage)
        let sealedEnvelope = try PaddedSealedEnvelope.seal(plaintextJSON: plaintextJSON, using: keyring, channel: channel)
        if deferCursorCommit, let transportID, !transportID.isEmpty {
            stagedOutboundByTransport[transportID] = (sealedEnvelope, maxSeq)
        } else if pages.isEmpty {
            try keyring.commitExportedChangeSeq(maxSeq, forTransport: transportID)
            pruneChangeLogAndTombstonesIfEligible()
        }
        return sealedEnvelope
    }

    public func hasMorePendingOutboundPages(forTransport transportID: String? = nil) -> Bool {
        coordinatorLock.lock()
        defer { coordinatorLock.unlock() }
        let key = (transportID?.isEmpty == false) ? transportID! : "__default__"
        if let queued = pendingOutboundPagesByTransport[key], !queued.remainingPages.isEmpty {
            return true
        }
        return false
    }

    public func confirmOutboundDelivery(forTransport transportID: String) throws {
        coordinatorLock.lock()
        defer { coordinatorLock.unlock() }
        guard let staged = stagedOutboundByTransport.removeValue(forKey: transportID) else { return }
        if pendingOutboundPagesByTransport[transportID]?.remainingPages.isEmpty != false {
            pendingOutboundPagesByTransport.removeValue(forKey: transportID)
            try keyring.commitExportedChangeSeq(staged.targetSeq, forTransport: transportID)
            pruneChangeLogAndTombstonesIfEligible()
        }
    }

    /// Commits a staged outbound sync cursor strictly when a peer-signed `SyncDeliveryReceipt` proves
    /// the exact `(epochNumber, ratchetStep, SHA256(sealedCiphertext))` was decrypted and committed (`SEC-14`).
    @discardableResult
    public func confirmVerifiedOutboundDelivery(
        forTransport transportID: String,
        acknowledgedEpochNumber: UInt64,
        acknowledgedRatchetStep: UInt64,
        acknowledgedCiphertextSHA256: Data
    ) throws -> Bool {
        coordinatorLock.lock()
        defer { coordinatorLock.unlock() }
        guard let staged = stagedOutboundByTransport[transportID] else {
            return false
        }
        let expectedCipherHash = Data(SHA256.hash(data: staged.envelope.sealedCiphertext))
        guard staged.envelope.epochNumber == acknowledgedEpochNumber,
              staged.envelope.ratchetStep == acknowledgedRatchetStep,
              expectedCipherHash == acknowledgedCiphertextSHA256 else {
            return false
        }
        stagedOutboundByTransport.removeValue(forKey: transportID)
        if pendingOutboundPagesByTransport[transportID]?.remainingPages.isEmpty != false {
            pendingOutboundPagesByTransport.removeValue(forKey: transportID)
            try keyring.commitExportedChangeSeq(staged.targetSeq, forTransport: transportID)
            pruneChangeLogAndTombstonesIfEligible()
        }
        return true
    }

    private func pruneChangeLogAndTombstonesIfEligible() {
        let minConfirmed = keyring.minimumConfirmedExportedChangeSeq()
        if minConfirmed > 0 {
            try? database.pruneChangeLog(throughSeq: minConfirmed)
        }
        let cutoffMs = FieldValue.clampedInt64(Date().timeIntervalSince1970 * 1000.0) - Self.tombstoneRetentionMillis
        if cutoffMs > 0 {
            try? database.pruneTombstones(olderThanPhysicalMillis: cutoffMs)
        }
    }

    private static func estimatedSerializedBytes(for doc: SyncedDocumentPayload) -> Int {
        var bytes = 256 + doc.record.shortID.utf8.count
        for (_, val) in doc.record.values {
            switch val {
            case .text(let s), .select(let s), .color(let s):
                bytes += s.utf8.count + 48
            case .multiSelect(let arr):
                bytes += arr.reduce(48) { $0 + $1.utf8.count + 8 }
            case .secret(let env):
                bytes += env.combinedCiphertextBase64.utf8.count + 96
            case .documentRefs(let refs):
                bytes += (refs.count * 40) + 48
            case .group(let items):
                bytes += (items.count * 128) + 64
            default:
                bytes += 64
            }
        }
        return bytes
    }

    private static func splitBatchIntoPages(
        _ batch: SyncDeltaBatch,
        mediaDescriptors: [PendingMediaAssetDescriptor],
        maxPageBytes: Int
    ) -> [PendingOutboundPage] {
        let schemaOverheadBytes = (batch.upsertedCollections.count * 384)
            + (batch.upsertedFields.count * 384)
            + (batch.upsertedPicklists.count * 256)
            + (batch.upsertedSavedViews.count * 512)
            + ((batch.deletedCollectionIDs.count + batch.deletedFieldIDs.count + batch.deletedPicklistIDs.count + batch.deletedSavedViewIDs.count + batch.deletedDocumentIDs.count) * 44)
        let totalDocBytes = batch.upsertedDocuments.reduce(0) { $0 + estimatedSerializedBytes(for: $1) }
        let totalMediaBytes = mediaDescriptors.reduce(0) { $0 + $1.estimatedSerializedBytes }

        guard schemaOverheadBytes + totalDocBytes + totalMediaBytes > maxPageBytes,
              (!batch.upsertedDocuments.isEmpty || !mediaDescriptors.isEmpty) else {
            return [PendingOutboundPage(batch: batch, pendingMedia: mediaDescriptors)]
        }

        // SEC-17: Paginate BOTH `upsertedDocuments` and `pendingMedia` descriptors into bounded `<= maxPageBytes` pages
        // so large text/markdown workspaces and photo libraries never exceed `LocalPeerSyncService.maxWireFrameBytes`
        // AND media bytes are streamed page-by-page instead of resident all-at-once in RAM.
        var pages: [PendingOutboundPage] = []
        var currentDocs: [SyncedDocumentPayload] = []
        var currentMedia: [PendingMediaAssetDescriptor] = []
        var currentBytes = min(schemaOverheadBytes, maxPageBytes / 2)
        var isFirstPage = true

        func flushPage() {
            if isFirstPage {
                var p0 = batch
                p0.upsertedDocuments = currentDocs
                p0.mediaAssets = []
                pages.append(PendingOutboundPage(batch: p0, pendingMedia: currentMedia))
                isFirstPage = false
            } else if !currentDocs.isEmpty || !currentMedia.isEmpty {
                let nextBatch = SyncDeltaBatch(
                    senderDeviceName: batch.senderDeviceName,
                    generatedAt: batch.generatedAt,
                    upsertedCollections: [],
                    deletedCollectionIDs: [],
                    upsertedPicklists: [],
                    deletedPicklistIDs: [],
                    upsertedFields: [],
                    deletedFieldIDs: [],
                    upsertedSavedViews: [],
                    deletedSavedViewIDs: [],
                    upsertedDocuments: currentDocs,
                    deletedDocumentIDs: [],
                    mediaAssets: [],
                    clusterRoster: nil
                )
                pages.append(PendingOutboundPage(batch: nextBatch, pendingMedia: currentMedia))
            }
            currentDocs = []
            currentMedia = []
            currentBytes = 0
        }

        for doc in batch.upsertedDocuments {
            let docBytes = estimatedSerializedBytes(for: doc)
            if (!currentDocs.isEmpty || !currentMedia.isEmpty) && currentBytes + docBytes > maxPageBytes {
                flushPage()
            }
            currentDocs.append(doc)
            currentBytes += docBytes
            if currentBytes >= maxPageBytes {
                flushPage()
            }
        }

        for descriptor in mediaDescriptors {
            let assetBytes = descriptor.estimatedSerializedBytes
            if (!currentDocs.isEmpty || !currentMedia.isEmpty) && currentBytes + assetBytes > maxPageBytes {
                flushPage()
            }
            currentMedia.append(descriptor)
            currentBytes += assetBytes
            if currentBytes >= maxPageBytes {
                flushPage()
            }
        }

        if isFirstPage || !currentDocs.isEmpty || !currentMedia.isEmpty {
            flushPage()
        }
        return pages
    }

    public func hasStagedOutboundEnvelope(forTransport transportID: String) -> Bool {
        coordinatorLock.lock()
        defer { coordinatorLock.unlock() }
        return stagedOutboundByTransport[transportID] != nil
    }

    /// Opens, verifies, and merges a `PaddedSealedEnvelope` into `CurioDatabase` + `MediaVault`,
    /// committing the inbound ratchet step ONLY after signature verification, GCM decryption, and SQLite transaction apply succeed.
    public func applyInboundEnvelope(
        _ envelope: PaddedSealedEnvelope,
        allowOriginalMediaWrite: Bool? = nil,
        channel expectedChannel: SyncRatchetChannel? = nil
    ) throws {
        coordinatorLock.lock()
        defer { coordinatorLock.unlock() }

        let (clearJSON, commitToken) = try envelope.openAndStageCommit(using: keyring, channel: expectedChannel)
        let batch = try JSONDecoder().decode(SyncDeltaBatch.self, from: clearJSON)

        if let roster = batch.clusterRoster {
            try keyring.ingestSignedClusterRoster(roster)
        }

        var newlyWrittenMediaURLs: [URL] = []
        var modifiedMediaRefs: [MediaReference] = []

        do {
            try vaultKeyManager.withEphemeralSyncUnlockIfAvailable {
                // Stage & validate incoming MediaVault assets BEFORE or alongside the single atomic SQLite transaction;
                // if the SQLite transaction rolls back, any newly created files and ref-count increments are rolled back (`SEC-18`).
                let activeVaultKey = vaultKeyManager.unlockedSymmetricKey
                let allowAutoOriginals = allowOriginalMediaWrite ?? CurioSyncSettings.shared.downloadOriginalsAutomatically
                for asset in batch.mediaAssets {
                    let written = try writeIncomingMediaAsset(
                        asset,
                        encryptionKey: asset.collectionIsLocked ? activeVaultKey : nil,
                        writeOriginals: allowAutoOriginals
                    )
                    newlyWrittenMediaURLs.append(contentsOf: written)
                    modifiedMediaRefs.append(asset.reference)
                }

                try database.performRemoteSyncApply {
                    try database.performInTransaction {
                        let existingCols = try database.fetchAllCollections()
                        var colsByID = Dictionary(uniqueKeysWithValues: existingCols.map { ($0.id, $0) })

                        var localColTombstones = (try? database.fetchDeletedEntityTombstones(entityType: "collection")) ?? [:]
                        var localPicklistTombstones = (try? database.fetchDeletedEntityTombstones(entityType: "picklist")) ?? [:]
                        var localFieldTombstones = (try? database.fetchDeletedEntityTombstones(entityType: "field")) ?? [:]
                        var localViewTombstones = (try? database.fetchDeletedEntityTombstones(entityType: "saved_view")) ?? [:]
                        let batchDeleteTimestamp = FieldHLCStamp(
                            physicalMillis: FieldValue.clampedInt64(batch.generatedAt.timeIntervalSince1970 * 1000.0),
                            counter: 0,
                            deviceID: ""
                        )

                        // 1. Apply schema deletions & upserts with tombstone anti-resurrection (never overwriting a local `localOnly` collection)
                        for delColID in batch.deletedCollectionIDs where colsByID[delColID]?.localOnly != true {
                            let delStamp = batch.deletedCollectionStamps?[delColID] ?? batchDeleteTimestamp
                            if !delStamp.deviceID.isEmpty {
                                hlc.observe(delStamp)
                            }
                            if let localCol = colsByID[delColID] {
                                let localColStamp = FieldHLCStamp(
                                    physicalMillis: FieldValue.clampedInt64(localCol.updatedAt.timeIntervalSince1970 * 1000.0),
                                    counter: 0,
                                    deviceID: ""
                                )
                                if localColStamp > delStamp {
                                    continue
                                }
                                try database.deleteCollection(id: delColID)
                                colsByID.removeValue(forKey: delColID)
                            }
                            try database.upsertDeletedEntityTombstone(entityType: "collection", entityID: delColID, stamp: delStamp)
                            localColTombstones[delColID] = delStamp
                        }
                        for col in batch.upsertedCollections where !col.localOnly {
                            if let localCol = colsByID[col.id], localCol.localOnly {
                                continue
                            }
                            let incomingColStamp = FieldHLCStamp(
                                physicalMillis: FieldValue.clampedInt64(col.updatedAt.timeIntervalSince1970 * 1000.0),
                                counter: 0,
                                deviceID: ""
                            )
                            if let localTomb = localColTombstones[col.id], localTomb >= incomingColStamp {
                                continue
                            }
                            if let localCol = colsByID[col.id], localCol.updatedAt > col.updatedAt {
                                continue
                            }
                            var effectiveCol = col
                            // Never allow a remote metadata upsert to silently downgrade a locally locked collection to unlocked without decrypting `vault_enc` rows!
                            if let localCol = colsByID[col.id], localCol.isLocked && !col.isLocked {
                                effectiveCol.isLocked = true
                            }
                            try database.upsertCollection(effectiveCol)
                            colsByID[col.id] = effectiveCol
                        }

                        for delListID in batch.deletedPicklistIDs {
                            let delStamp = batch.deletedPicklistStamps?[delListID] ?? batchDeleteTimestamp
                            if !delStamp.deviceID.isEmpty {
                                hlc.observe(delStamp)
                            }
                            try database.deletePicklist(id: delListID)
                            try database.upsertDeletedEntityTombstone(entityType: "picklist", entityID: delListID, stamp: delStamp)
                            localPicklistTombstones[delListID] = delStamp
                        }
                        for list in batch.upsertedPicklists where localPicklistTombstones[list.id] == nil {
                            try database.upsertPicklist(list)
                        }

                        let existingFieldsByID = Dictionary(uniqueKeysWithValues: (try database.fetchAllFields()).map { ($0.id, $0) })
                        for delFieldID in batch.deletedFieldIDs {
                            if let existingField = existingFieldsByID[delFieldID],
                               colsByID[existingField.collectionID]?.localOnly == true {
                                continue
                            }
                            let delStamp = batch.deletedFieldStamps?[delFieldID] ?? batchDeleteTimestamp
                            if !delStamp.deviceID.isEmpty {
                                hlc.observe(delStamp)
                            }
                            try database.deleteField(id: delFieldID)
                            try database.upsertDeletedEntityTombstone(entityType: "field", entityID: delFieldID, stamp: delStamp)
                            localFieldTombstones[delFieldID] = delStamp
                        }
                        for field in batch.upsertedFields where colsByID[field.collectionID]?.localOnly != true
                            && localFieldTombstones[field.id] == nil
                            && localColTombstones[field.collectionID] == nil {
                            try database.upsertField(field)
                        }

                        let existingViewsByID = Dictionary(uniqueKeysWithValues: (try database.fetchAllSavedViews()).map { ($0.id, $0) })
                        for delViewID in batch.deletedSavedViewIDs {
                            if let existingView = existingViewsByID[delViewID],
                               colsByID[existingView.collectionID]?.localOnly == true {
                                continue
                            }
                            let delStamp = batch.deletedSavedViewStamps?[delViewID] ?? batchDeleteTimestamp
                            if !delStamp.deviceID.isEmpty {
                                hlc.observe(delStamp)
                            }
                            try database.deleteSavedView(id: delViewID)
                            try database.upsertDeletedEntityTombstone(entityType: "saved_view", entityID: delViewID, stamp: delStamp)
                            localViewTombstones[delViewID] = delStamp
                        }
                        for view in batch.upsertedSavedViews where colsByID[view.collectionID]?.localOnly != true
                            && localViewTombstones[view.id] == nil
                            && localColTombstones[view.collectionID] == nil {
                            try database.upsertSavedView(view)
                        }

                // 3. Per-Field HLC Smart Merge & Persistent Delete Tombstone Enforcement on Documents
                let allFields = try database.fetchAllFields()
                let fieldsByCol = Dictionary(grouping: allFields, by: \.collectionID)
                let fieldsByID = Dictionary(uniqueKeysWithValues: allFields.map { ($0.id, $0) })

                let (currentDocs, _) = try database.fetchAllDocuments()
                var docsByID = Dictionary(uniqueKeysWithValues: currentDocs.map { ($0.id, $0) })
                var localDocTombstones = (try? database.fetchDeletedEntityTombstones(entityType: "document")) ?? [:]

                for delDocID in batch.deletedDocumentIDs {
                    let deleteStamp = batch.deletedDocumentStamps?[delDocID] ?? batchDeleteTimestamp
                    if !deleteStamp.deviceID.isEmpty {
                        hlc.observe(deleteStamp)
                    }
                    if let existing = docsByID[delDocID] {
                        if colsByID[existing.collectionID]?.localOnly == true {
                            continue
                        }
                        let existingFieldHLCs = (try? database.fetchFieldHLCMap(for: delDocID)) ?? [:]
                        let maxLocalEditStamp = existingFieldHLCs.values.max() ?? FieldHLCStamp(
                            physicalMillis: FieldValue.clampedInt64(existing.updatedAt.timeIntervalSince1970 * 1000.0),
                            counter: 0,
                            deviceID: ""
                        )
                        if maxLocalEditStamp > deleteStamp {
                            continue
                        }
                        try database.deleteDocuments(ids: [delDocID])
                        docsByID.removeValue(forKey: delDocID)
                    }
                    try database.upsertDeletedEntityTombstone(entityType: "document", entityID: delDocID, stamp: deleteStamp)
                    localDocTombstones[delDocID] = deleteStamp
                }

                var mergedToPersist: [(DocumentRecord, [UUID: FieldHLCStamp])] = []

                for incomingPayload in batch.upsertedDocuments {
                    let incoming = incomingPayload.record
                    guard let targetCol = colsByID[incoming.collectionID], !targetCol.localOnly else { continue }

                    for stamp in incomingPayload.fieldHLCs.values {
                        hlc.observe(stamp)
                    }

                    let incomingFallback = FieldHLCStamp(
                        physicalMillis: FieldValue.clampedInt64(incoming.updatedAt.timeIntervalSince1970 * 1000.0),
                        counter: 0,
                        deviceID: ""
                    )
                    let incomingMaxStamp = incomingPayload.fieldHLCs.values.max() ?? incomingFallback

                    // Prevent `startSeq == 0` snapshots from resurrecting documents deleted at a newer or equal HLC!
                    if let localTombstone = localDocTombstones[incoming.id], localTombstone >= incomingMaxStamp {
                        continue
                    }

                    if var localDoc = docsByID[incoming.id] {
                        var localHLCs = try database.fetchFieldHLCMap(for: localDoc.id)
                        let localFallback = FieldHLCStamp(
                            physicalMillis: FieldValue.clampedInt64(localDoc.updatedAt.timeIntervalSince1970 * 1000.0),
                            counter: 0,
                            deviceID: ""
                        )

                        let unionFieldIDs = Set(localDoc.values.keys)
                            .union(incoming.values.keys)
                            .union(incomingPayload.fieldHLCs.keys)
                            .union(localHLCs.keys)
                            .subtracting([DocumentRecord.pageBodyFieldID])

                        for fid in unionFieldIDs {
                            let rawRemote = incoming.values[fid]
                            let remoteVal: FieldValue? = (rawRemote?.isEmpty == true) ? nil : rawRemote
                            let remoteHasExplicitHLC = incomingPayload.fieldHLCs[fid] != nil
                            let remoteStamp = incomingPayload.fieldHLCs[fid] ?? incomingFallback

                            let rawLocal = localDoc.values[fid]
                            let localVal: FieldValue? = (rawLocal?.isEmpty == true) ? nil : rawLocal
                            let localHasExplicitHLC = localHLCs[fid] != nil
                            let localStamp = localHLCs[fid] ?? localFallback

                            switch (localVal, remoteVal) {
                            case (nil, nil):
                                if localHasExplicitHLC || remoteHasExplicitHLC {
                                    localHLCs[fid] = max(localStamp, remoteStamp)
                                }

                            case (nil, .some(let rv)):
                                // If this field was explicitly cleared locally at a newer stamp, preserve the local clear!
                                if localHasExplicitHLC && localStamp > remoteStamp {
                                    continue
                                }
                                localDoc.values[fid] = rv
                                localHLCs[fid] = remoteStamp

                            case (.some, nil):
                                // Remote peer explicitly cleared this field with a newer or equal HLC stamp -> clear locally!
                                if remoteHasExplicitHLC && remoteStamp >= localStamp {
                                    localDoc.values.removeValue(forKey: fid)
                                    localHLCs[fid] = remoteStamp
                                }

                            case (.some(let lv), .some(let rv)):
                                if lv == rv {
                                    localHLCs[fid] = max(localStamp, remoteStamp)
                                    continue
                                }
                                if (fieldsByID[fid]?.kind == .multilineText || fieldsByID[fid]?.kind == .codeBlock),
                                   !localStamp.deviceID.isEmpty,
                                   !remoteStamp.deviceID.isEmpty,
                                   localStamp.deviceID != remoteStamp.deviceID,
                                   case .text(let lText) = lv,
                                   case .text(let rText) = rv,
                                   !lText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                                   !rText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                                   !lText.contains(rText) && !rText.contains(lText) {
                                    let primary = remoteStamp >= localStamp ? rText : lText
                                    let secondary = remoteStamp >= localStamp ? lText : rText
                                    let combinedNote = "\(primary)\n\n---\n[Synced Conflict Copy — \(batch.senderDeviceName)]\n\(secondary)"
                                    localDoc.values[fid] = .text(combinedNote)
                                    localHLCs[fid] = max(localStamp, remoteStamp)
                                } else if remoteStamp >= localStamp {
                                    localDoc.values[fid] = rv
                                    localHLCs[fid] = remoteStamp
                                }
                            }
                        }

                        // HLC-aware merge for unified item Page Body (`DocumentRecord.pageBodyFieldID`, `Item 3A`):
                        let pageBodyFID = DocumentRecord.pageBodyFieldID
                        let localHasBodyStamp = localHLCs[pageBodyFID] != nil
                        let localBodyStamp = localHLCs[pageBodyFID] ?? localFallback
                        let remoteBodyStamp = incomingPayload.fieldHLCs[pageBodyFID]
                        if let remoteBodyStamp {
                            let lBody = localDoc.normalizedPageBodyMarkdown ?? ""
                            let rBody = incoming.normalizedPageBodyMarkdown ?? ""
                            if lBody != rBody,
                               localHasBodyStamp,
                               !localBodyStamp.deviceID.isEmpty,
                               !remoteBodyStamp.deviceID.isEmpty,
                               localBodyStamp.deviceID != remoteBodyStamp.deviceID,
                               !lBody.isEmpty,
                               !rBody.isEmpty,
                               !lBody.contains(rBody) && !rBody.contains(lBody) {
                                let primary = remoteBodyStamp >= localBodyStamp ? rBody : lBody
                                let secondary = remoteBodyStamp >= localBodyStamp ? lBody : rBody
                                localDoc.pageBodyMarkdown = "\(primary)\n\n---\n[Synced Conflict Copy — \(batch.senderDeviceName)]\n\(secondary)"
                                localHLCs[pageBodyFID] = max(localBodyStamp, remoteBodyStamp)
                            } else if !localHasBodyStamp || remoteBodyStamp >= localBodyStamp {
                                localDoc.pageBodyMarkdown = incoming.normalizedPageBodyMarkdown
                                localHLCs[pageBodyFID] = remoteBodyStamp
                            }
                        } else if !localHasBodyStamp && incoming.updatedAt > localDoc.updatedAt {
                            localDoc.pageBodyMarkdown = incoming.normalizedPageBodyMarkdown
                        }

                        if incoming.updatedAt > localDoc.updatedAt {
                            localDoc.isFavorite = incoming.isFavorite
                            localDoc.shortID = incoming.shortID
                            localDoc.coverBanner = incoming.coverBanner
                            localDoc.coverDisplaySize = incoming.coverDisplaySize
                            localDoc.cardStyle = incoming.cardStyle
                            localDoc.cardPreviewMode = incoming.cardPreviewMode
                            localDoc.cardPreviewFieldID = incoming.cardPreviewFieldID
                            localDoc.updatedAt = incoming.updatedAt
                        }
                        mergedToPersist.append((localDoc, localHLCs))
                    } else {
                        mergedToPersist.append((incoming, incomingPayload.fieldHLCs))
                    }
                }

                // Persist pass 1 (scalars) + pass 2 (cross-doc links)
                for (doc, hlcs) in mergedToPersist {
                    var scalarOnly = doc
                    scalarOnly.values = doc.values.filter { _, v in
                        if case .documentRef = v { return false }
                        if case .documentRefs = v { return false }
                        return true
                    }
                    let isLocked = colsByID[doc.collectionID]?.isLocked ?? false
                    try database.upsertDocument(
                        scalarOnly,
                        collectionFields: fieldsByCol[doc.collectionID] ?? [],
                        collectionIsLocked: isLocked
                    )
                    try database.upsertFieldHLCMap(hlcs, for: doc.id)
                }
                for (doc, _) in mergedToPersist {
                    let hasLinks = doc.values.values.contains {
                        if case .documentRef = $0 { return true }
                        if case .documentRefs = $0 { return true }
                        if case .group(let items) = $0 {
                            return items.contains {
                                if case .documentRef = $0 { return true }
                                return false
                            }
                        }
                        return false
                    }
                    if hasLinks {
                        let isLocked = colsByID[doc.collectionID]?.isLocked ?? false
                        try database.upsertDocument(
                            doc,
                            collectionFields: fieldsByCol[doc.collectionID] ?? [],
                            collectionIsLocked: isLocked
                        )
                    }
                }
                    }
                }
            }
        } catch {
            // SEC-18: If any media write or the outer SQLite transaction threw, clean up newly written files
            // and decrement modified ref-counts without committing the inbound ratchet step!
            let fm = FileManager.default
            for url in newlyWrittenMediaURLs {
                try? fm.removeItem(at: url)
            }
            for ref in modifiedMediaRefs {
                mediaVault.rollbackReferenceCount(for: ref)
            }
            throw error
        }

        try keyring.commitInboundMessageKey(commitToken)
    }

    private func collectMediaDescriptors(
        from doc: DocumentRecord,
        isLocked: Bool,
        includeOriginals: Bool,
        seenHashes: inout Set<String>,
        into list: inout [PendingMediaAssetDescriptor]
    ) {
        func appendMediaRef(_ ref: MediaReference) {
            let domainKey = "\(ref.sha256):\(isLocked ? "locked" : "open")"
            guard !seenHashes.contains(domainKey) else { return }
            seenHashes.insert(domainKey)
            let estimated = mediaVault.estimatedSyncMediaBytes(
                for: ref,
                isLockedDomain: isLocked,
                includeOriginals: includeOriginals
            )
            list.append(
                PendingMediaAssetDescriptor(
                    reference: ref,
                    collectionIsLocked: isLocked,
                    includeOriginals: includeOriginals,
                    estimatedSerializedBytes: estimated
                )
            )
        }

        if let banner = doc.coverBanner {
            appendMediaRef(banner)
        }

        for val in doc.values.values {
            switch val {
            case .media(let ref):
                appendMediaRef(ref)
            case .group(let items):
                for item in items {
                    if case .media(let ref) = item {
                        appendMediaRef(ref)
                    }
                }
            default:
                break
            }
        }
    }

    private func materializeOutboundPage(_ page: PendingOutboundPage) throws -> SyncDeltaBatch {
        guard !page.pendingMedia.isEmpty else { return page.batch }
        let needsVaultKey = page.pendingMedia.contains { $0.collectionIsLocked }
        let canEphemerallyUnlockEverydayKey = !vaultKeyManager.isRAMOnlyPassphraseMode && vaultKeyManager.hasKeychainProvisionedKey
        if needsVaultKey && !vaultKeyManager.isVaultKeyAvailable && !canEphemerallyUnlockEverydayKey {
            throw CurioSyncError.vaultLockedCannotExportSecrets
        }

        var materialized = page.batch
        materialized.mediaAssets = vaultKeyManager.withEphemeralSyncUnlockIfAvailable {
            var payloads: [SyncedMediaAssetPayload] = []
            payloads.reserveCapacity(page.pendingMedia.count)
            for desc in page.pendingMedia {
                let decKey = desc.collectionIsLocked ? vaultKeyManager.unlockedSymmetricKey : nil
                let thumbBytes = try? mediaVault.loadImageData(
                    for: desc.reference,
                    preferOriginal: false,
                    isLockedDomain: desc.collectionIsLocked,
                    decryptionKey: decKey
                )
                let origBytes = desc.includeOriginals
                    ? (try? mediaVault.loadImageData(
                        for: desc.reference,
                        preferOriginal: true,
                        isLockedDomain: desc.collectionIsLocked,
                        decryptionKey: decKey
                    ))
                    : nil
                payloads.append(
                    SyncedMediaAssetPayload(
                        reference: desc.reference,
                        collectionIsLocked: desc.collectionIsLocked,
                        thumbnailPlaintextBytes: thumbBytes,
                        originalPlaintextBytes: origBytes
                    )
                )
            }
            return payloads
        }
        return materialized
    }

    private func writeIncomingMediaAsset(
        _ asset: SyncedMediaAssetPayload,
        encryptionKey: SymmetricKey?,
        writeOriginals: Bool
    ) throws -> [URL] {
        try mediaVault.writeIncomingSyncedMedia(
            reference: asset.reference,
            thumbnailPlaintextBytes: asset.thumbnailPlaintextBytes,
            originalPlaintextBytes: asset.originalPlaintextBytes,
            isLockedCollection: asset.collectionIsLocked,
            encryptionKey: encryptionKey,
            writeOriginals: writeOriginals || !asset.reference.isImageAsset
        )
    }
}

// MARK: - 6. Transport A: Blind Mailbox Folder Relay (iCloud Drive / Proton Drive / Syncthing / NAS)

public final class BlindMailboxSyncRelay: @unchecked Sendable {
    public init() {}

    /// Writes any pending outbound sealed envelope + rotation notices and ingests any unseen envelopes from linked peers.
    @discardableResult
    public func synchronize(
        using coordinator: CurioSyncCoordinator,
        directoryURL: URL,
        pendingRotations: [EpochRotationEnvelope] = [],
        activeSameAppleIDSeed: SameAppleIDCloudSyncSeed? = nil
    ) throws -> (pushed: Int, pulled: Int) {
        let fm = FileManager.default
        try fm.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        var pushed = 0
        var pulled = 0

        let dirDigest = SHA256.hash(data: Data(directoryURL.standardizedFileURL.path.utf8))
            .prefix(8).map { String(format: "%02x", $0) }.joined()
        let transportID = "mailbox:\(dirDigest)"

        // 1. Write any pending epoch rotation notices (including durably persisted offline rotations from CurioSyncKeyring)
        let effectiveRotations = coordinator.keyring.pendingEpochRotations(
            forTransport: transportID,
            merging: pendingRotations
        )
        for rot in effectiveRotations {
            let data = try JSONEncoder().encode(rot)
            let fileURL = directoryURL.appendingPathComponent("rot_\(rot.newEpochNumber)_\(rot.recipientDeviceID.uuidString.prefix(8)).curiorot")
            try data.write(to: fileURL, options: .atomic)
        }
        if !effectiveRotations.isEmpty {
            coordinator.keyring.confirmEpochRotationsDelivered(effectiveRotations, forTransport: transportID)
        }

        let localID = coordinator.keyring.localDeviceDescriptor.deviceID

        // 1b. Same-Apple-ID zero-QR peer card publish & discovery (if enabled)
        if let activeSeed = activeSameAppleIDSeed {
            for revokedID in activeSeed.revokedDeviceIDs {
                let revokedURL = directoryURL.appendingPathComponent("peer_card_\(revokedID.uuidString.uppercased()).curiopeer")
                try? fm.removeItem(at: revokedURL)
            }
            if let localCard = try? coordinator.keyring.makeSignedSameAppleIDPeerCard(for: activeSeed),
               let encodedCard = try? JSONEncoder().encode(localCard) {
                let cardURL = directoryURL.appendingPathComponent("peer_card_\(localID.uuidString.uppercased()).curiopeer")
                let existingCard: SignedSameAppleIDPeerCard? = (try? Data(contentsOf: cardURL)).flatMap {
                    try? JSONDecoder().decode(SignedSameAppleIDPeerCard.self, from: $0)
                }
                let alreadyCurrent = existingCard.map {
                    $0.clusterID == localCard.clusterID
                        && $0.epochNumber == localCard.epochNumber
                        && $0.peer.deviceName == localCard.peer.deviceName
                        && $0.peer.publicKeyFingerprint == localCard.peer.publicKeyFingerprint
                } ?? false
                if !alreadyCurrent {
                    try? encodedCard.write(to: cardURL, options: .atomic)
                }
            }
        }

        // 2. First apply any incoming epoch rotation notices & verified Same-Apple-ID peer cards
        let files = (try? fm.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: [.creationDateKey])) ?? []

        if let activeSeed = activeSameAppleIDSeed {
            for url in files where url.pathExtension == "curiopeer" {
                if let data = try? Data(contentsOf: url),
                   let card = try? JSONDecoder().decode(SignedSameAppleIDPeerCard.self, from: data) {
                    _ = try? coordinator.keyring.ingestVerifiedSameAppleIDPeer(card, activeSeed: activeSeed)
                }
            }
        }

        for url in files where url.pathExtension == "curiorot" {
            if let data = try? Data(contentsOf: url),
               let rot = try? JSONDecoder().decode(EpochRotationEnvelope.self, from: data),
               rot.recipientDeviceID == localID {
                try? coordinator.keyring.applyEpochRotationNotice(rot)
                try? fm.removeItem(at: url)
            }
        }

        // 3. Read & apply unseen `.curioenv` sealed envelopes sorted by `(epochNumber, ratchetStep)`
        //    Run up to 2 passes so if a hub envelope introduces a new sibling spoke via `SignedClusterRoster`,
        //    any sibling spoke envelopes already sitting in the relay are verified and applied in the same sync cycle!
        var allRelayEnvelopes: [(url: URL, env: PaddedSealedEnvelope)] = []
        for url in files where url.pathExtension == "curioenv" {
            guard let data = try? Data(contentsOf: url),
                  let env = try? JSONDecoder().decode(PaddedSealedEnvelope.self, from: data) else { continue }
            allRelayEnvelopes.append((url, env))
        }
        allRelayEnvelopes.sort {
            if $0.env.epochNumber != $1.env.epochNumber {
                return $0.env.epochNumber < $1.env.epochNumber
            }
            return $0.env.ratchetStep < $1.env.ratchetStep
        }

        let activeEpoch = coordinator.keyring.currentEpochNumber
        var appliedURLs = Set<URL>()
        for pass in 0..<2 {
            var learnedOrAppliedInPass = false
            for item in allRelayEnvelopes where item.env.senderDeviceID != localID && !appliedURLs.contains(item.url) {
                if item.env.epochNumber < activeEpoch {
                    try? fm.removeItem(at: item.url)
                    appliedURLs.insert(item.url)
                    continue
                }
                do {
                    try coordinator.applyInboundEnvelope(item.env, channel: .mesh)
                    pulled += 1
                    appliedURLs.insert(item.url)
                    learnedOrAppliedInPass = true
                } catch CurioSyncError.replayOrDuplicateStep {
                    appliedURLs.insert(item.url)
                } catch CurioSyncError.untrustedOrRevokedSender where pass == 0 {
                    // Defer to pass 1 in case a later hub envelope in this batch carries the SignedClusterRoster!
                    continue
                } catch {
                    ZeroTelemetryDiagnostics.shared.record(
                        severity: .warning,
                        subsystem: "BlindMailboxSync",
                        code: "ENV_OPEN_SKIP",
                        summary: error.localizedDescription
                    )
                }
            }
            if !learnedOrAppliedInPass {
                break
            }
        }

        // Safe multi-peer retention: NEVER delete active-epoch envelopes based on `trustedPeers.count <= 1`,
        // because spoke peers in a hub-and-spoke cluster (or future 3rd devices) still need hub envelopes!
        // Only prune obsolete epochs or cap excess historical envelopes (>512 per sender).
        let bySender = Dictionary(grouping: allRelayEnvelopes.filter { $0.env.epochNumber == activeEpoch }, by: { $0.env.senderDeviceID })
        for (_, senderItems) in bySender where senderItems.count > 512 {
            let sorted = senderItems.sorted { $0.env.ratchetStep < $1.env.ratchetStep }
            for stale in sorted.prefix(senderItems.count - 512) {
                try? fm.removeItem(at: stale.url)
            }
        }

        // 4. Push our own outbound sealed envelope(s) if we have unsynced changes (draining multi-page batches and committing cursor ONLY after atomic disk write!)
        for _ in 0..<64 {
            guard let outbound = try coordinator.produceOutboundEnvelopeIfNeeded(
                includeFullOriginals: CurioSyncSettings.shared.downloadOriginalsAutomatically,
                transportID: transportID,
                channel: .mesh,
                deferCursorCommit: true,
                allowSolitaryClusterSeed: activeSameAppleIDSeed != nil
            ) else {
                break
            }
            let encoded = try JSONEncoder().encode(outbound)
            let outURL = directoryURL.appendingPathComponent("\(outbound.blindedEnvelopeID).curioenv")
            try encoded.write(to: outURL, options: .atomic)
            try coordinator.confirmOutboundDelivery(forTransport: transportID)
            pushed += 1
            if !coordinator.hasMorePendingOutboundPages(forTransport: transportID) {
                break
            }
        }

        return (pushed, pulled)
    }
}

// MARK: - 7. Transport B: Direct Local Wi-Fi / Hotspot Peer-to-Peer (`_curiosync._tcp` via `Network.framework`)

public struct LocalPeerWireFrame: Codable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case joinRequest
        case joinGrant
        case syncEnvelope
        case syncAck
        case deliveryReceipt
        case errorText
    }
    public var kind: Kind
    public var senderDeviceID: UUID?
    public var joinRequest: DevicePairingJoinRequest?
    public var joinGrant: SyncEpochGrantEnvelope?
    public var syncEnvelope: PaddedSealedEnvelope?
    public var epochRotations: [EpochRotationEnvelope]?
    public var pullAuth: SignedLANPullAuth?
    public var deliveryReceipt: SyncDeliveryReceipt?
    public var message: String?

    public init(
        kind: Kind,
        senderDeviceID: UUID? = nil,
        joinRequest: DevicePairingJoinRequest? = nil,
        joinGrant: SyncEpochGrantEnvelope? = nil,
        syncEnvelope: PaddedSealedEnvelope? = nil,
        epochRotations: [EpochRotationEnvelope]? = nil,
        pullAuth: SignedLANPullAuth? = nil,
        deliveryReceipt: SyncDeliveryReceipt? = nil,
        message: String? = nil
    ) {
        self.kind = kind
        self.senderDeviceID = senderDeviceID
        self.joinRequest = joinRequest
        self.joinGrant = joinGrant
        self.syncEnvelope = syncEnvelope
        self.epochRotations = epochRotations
        self.pullAuth = pullAuth
        self.deliveryReceipt = deliveryReceipt
        self.message = message
    }
}

/// Zero-cloud local network listener & client (`_curiosync._tcp`).
/// Operates strictly over LAN / Personal Hotspot / USB without DNS or public internet traffic,
/// so it remains permitted even while Internet Offline Mode is enabled.
public final class LocalPeerSyncService: @unchecked Sendable {
    public static let bonjourServiceType = "_curiosync._tcp"

    private static let maxInboundConcurrentConnections = 8
    /// Raised from 16 MB to 64 MB so even a single 25 MB maximum-size photo asset Base64-wrapped in a wire frame
    /// never triggers a framing cutoff while `CurioSyncCoordinator` chunks batches into `<= 4 MB` pages (`SEC-17`).
    private static let maxWireFrameBytes = 64 * 1024 * 1024
    private static let maxReplayCacheEntries = 2_048
    private let queue = DispatchQueue(label: "com.curiodb.sync.localp2p", qos: .userInitiated)
    private let stateLock = NSLock()
    private var listener: NWListener?
    private var _listeningPort: UInt16?
    private var portWaiters: [UUID: @Sendable (UInt16?) -> Void] = [:]
    private var activeInboundConnectionCount: Int = 0
    private var seenWireNonceTimestamps: [String: Int64] = [:]
    public var listeningPort: UInt16? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return _listeningPort
    }
    public var onSyncApplied: (@Sendable () -> Void)?

    private let coordinator: CurioSyncCoordinator
    private let settings: CurioSyncSettings

    public init(coordinator: CurioSyncCoordinator, settings: CurioSyncSettings = .shared) {
        self.coordinator = coordinator
        self.settings = settings
    }

    public func startListening() {
        guard settings.isLocalPeerSyncEnabled else { return }
        stateLock.lock()
        if listener != nil {
            stateLock.unlock()
            return
        }

        do {
            let params = NWParameters.tcp
            params.includePeerToPeer = true
            let nwListener = try NWListener(using: params)
            nwListener.service = NWListener.Service(
                name: coordinator.keyring.localDeviceDescriptor.deviceID.uuidString.prefix(12).description,
                type: Self.bonjourServiceType
            )
            nwListener.stateUpdateHandler = { [weak self] state in
                self?.handleListenerStateUpdate(state, for: nwListener)
            }
            nwListener.newConnectionHandler = { [weak self] conn in
                self?.handleInboundConnection(conn)
            }
            self.listener = nwListener
            stateLock.unlock()
            nwListener.start(queue: queue)
        } catch {
            stateLock.unlock()
            ZeroTelemetryDiagnostics.shared.record(
                severity: .warning,
                subsystem: "LocalPeerSync",
                code: "LISTEN_FAIL",
                summary: error.localizedDescription
            )
        }
    }

    /// Starts the local TCP/Bonjour listener (if enabled) and awaits its bound ephemeral port.
    public func startListeningAndAwaitPort(timeoutSeconds: TimeInterval = 1.5) async -> UInt16? {
        guard settings.isLocalPeerSyncEnabled else { return nil }
        startListening()

        return await withCheckedContinuation { continuation in
            let resumed = LockedFlag()
            let waiterID = UUID()

            stateLock.lock()
            if let port = _listeningPort, port > 0 {
                stateLock.unlock()
                if resumed.trySet() {
                    continuation.resume(returning: port)
                }
                return
            }
            guard listener != nil else {
                stateLock.unlock()
                if resumed.trySet() {
                    continuation.resume(returning: nil)
                }
                return
            }
            portWaiters[waiterID] = { resolvedPort in
                if resumed.trySet() {
                    continuation.resume(returning: resolvedPort)
                }
            }
            stateLock.unlock()

            queue.asyncAfter(deadline: .now() + timeoutSeconds) { [weak self] in
                var currentPort: UInt16?
                if let self {
                    self.stateLock.lock()
                    self.portWaiters.removeValue(forKey: waiterID)
                    currentPort = self._listeningPort
                    self.stateLock.unlock()
                }
                if resumed.trySet() {
                    continuation.resume(returning: currentPort)
                }
            }
        }
    }

    /// Prepares the local peer listener when the user initiates a QR pairing session.
    /// Cold launches keep `isLocalPeerSyncEnabled` off for zero-socket startup; generating a QR code
    /// enables and awaits the local listener unless Encrypted iCloud Relay is active and the user
    /// explicitly turned Local Wi-Fi Peer Sync off.
    public func prepareListenerForPairingSession(
        isCloudRelayActive: Bool = false,
        timeoutSeconds: TimeInterval = 1.5
    ) async -> UInt16? {
        if !settings.isLocalPeerSyncEnabled {
            if isCloudRelayActive && settings.hasExplicitLocalPeerSyncPreference {
                return nil
            }
            settings.isLocalPeerSyncEnabled = true
        }
        return await startListeningAndAwaitPort(timeoutSeconds: timeoutSeconds)
    }

    public func stopListening() {
        stateLock.lock()
        let activeListener = listener
        listener = nil
        _listeningPort = nil
        let waiters = Array(portWaiters.values)
        portWaiters.removeAll()
        stateLock.unlock()

        activeListener?.cancel()
        for waiter in waiters {
            waiter(nil)
        }
    }

    private func handleListenerStateUpdate(_ state: NWListener.State, for nwListener: NWListener) {
        switch state {
        case .ready:
            let boundPort = nwListener.port?.rawValue
            let validPort = (boundPort ?? 0) > 0 ? boundPort : nil
            stateLock.lock()
            guard listener === nwListener else {
                stateLock.unlock()
                return
            }
            _listeningPort = validPort
            let waiters = Array(portWaiters.values)
            portWaiters.removeAll()
            stateLock.unlock()
            for waiter in waiters {
                waiter(validPort)
            }

        case .failed(let error):
            stateLock.lock()
            guard listener === nwListener else {
                stateLock.unlock()
                return
            }
            listener = nil
            _listeningPort = nil
            let waiters = Array(portWaiters.values)
            portWaiters.removeAll()
            stateLock.unlock()
            nwListener.cancel()
            for waiter in waiters {
                waiter(nil)
            }
            ZeroTelemetryDiagnostics.shared.record(
                severity: .warning,
                subsystem: "LocalPeerSync",
                code: "LISTEN_STATE_FAIL",
                summary: error.localizedDescription
            )

        case .cancelled:
            stateLock.lock()
            guard listener === nwListener else {
                stateLock.unlock()
                return
            }
            listener = nil
            _listeningPort = nil
            let waiters = Array(portWaiters.values)
            portWaiters.removeAll()
            stateLock.unlock()
            for waiter in waiters {
                waiter(nil)
            }

        default:
            break
        }
    }

    /// Completes QR device pairing directly over Local Wi-Fi / Hotspot (`host:port` from QR URI).
    public func pairOverLocalNetwork(qrURI: String) async throws {
        let descriptor = try QRPairingSessionDescriptor.parse(qrURI: qrURI)
        guard let host = descriptor.localHost, !host.isEmpty,
              let port = descriptor.localPort, port > 0,
              let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw CurioSyncError.transportError(
                "This pairing code does not include a local Wi-Fi address. Enable Local Wi-Fi & Hotspot Peer Sync on the host device, or enable Encrypted iCloud Relay on both devices."
            )
        }
        let joinReq = try coordinator.keyring.buildJoinRequest(from: descriptor)
        let reqFrame = LocalPeerWireFrame(kind: .joinRequest, joinRequest: joinReq)

        let reply = try await sendSingleRequest(reqFrame, host: host, port: nwPort)
        guard reply.kind == .joinGrant, let grant = reply.joinGrant else {
            throw CurioSyncError.transportError(reply.message ?? "Peer rejected pairing request.")
        }
        try coordinator.keyring.acceptEpochGrant(
            grant,
            from: descriptor,
            vaultKeyManager: coordinator.vaultKeyManager
        )
        if !settings.isLocalPeerSyncEnabled {
            settings.isLocalPeerSyncEnabled = true
        }
        startListening()
        // If initial sync envelope came right behind, apply and return a peer-signed delivery receipt (`SEC-14`):
        if let initialEnv = reply.syncEnvelope {
            do {
                try coordinator.applyInboundEnvelope(initialEnv, channel: .mesh)
                let localID = coordinator.keyring.localDeviceDescriptor.deviceID
                if let receipt = try? coordinator.keyring.makeSignedLANDeliveryReceipt(
                    forPeerID: initialEnv.senderDeviceID,
                    acknowledgedEnvelope: initialEnv
                ) {
                    let receiptFrame = LocalPeerWireFrame(
                        kind: .deliveryReceipt,
                        senderDeviceID: localID,
                        deliveryReceipt: receipt
                    )
                    _ = try? await sendSingleRequest(receiptFrame, host: host, port: nwPort)
                }
                // Drain any remaining paginated initial-snapshot envelopes (> 4 MB workspaces) immediately (`SEC-17`):
                _ = try? await syncWithPeerEndpoint(
                    host: host,
                    port: port,
                    expectedPeerID: grant.hostDevice.deviceID
                )
                onSyncApplied?()
            } catch {
                ZeroTelemetryDiagnostics.shared.record(
                    severity: .warning,
                    subsystem: "LocalPeerSync",
                    code: "PAIR_INITIAL_SYNC_ERR",
                    summary: error.localizedDescription
                )
            }
        }
    }

    /// Performs an authenticated bidirectional LAN sync exchange with a specific `host:port` peer endpoint (`SEC-14`).
    @discardableResult
    public func syncWithPeerEndpoint(
        host: String,
        port: UInt16,
        expectedPeerID: UUID? = nil
    ) async throws -> Bool {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw CurioSyncError.transportError("Invalid local peer port \(port).")
        }
        return try await exchangeAuthenticatedPeerSync(
            endpoint: .hostPort(host: NWEndpoint.Host(host), port: nwPort),
            targetPeerID: expectedPeerID
        )
    }

    private func exchangeAuthenticatedPeerSync(
        endpoint: NWEndpoint,
        targetPeerID: UUID?
    ) async throws -> Bool {
        let localID = coordinator.keyring.localDeviceDescriptor.deviceID
        var resolvedPeerID = targetPeerID
        var completedAtLeastOneRound = false

        // Drain up to 512 paginated `<= 4 MB` sync pages in a single LAN sync session (`SEC-17`).
        for _ in 0..<512 {
            let peerTransportID = resolvedPeerID.map { "lan:\($0.uuidString)" }
            let outRotations = peerTransportID.map { coordinator.keyring.pendingEpochRotations(forTransport: $0) } ?? []
            let outEnv: PaddedSealedEnvelope?
            if let peerTransportID {
                outEnv = try coordinator.produceOutboundEnvelopeIfNeeded(
                    includeFullOriginals: settings.downloadOriginalsAutomatically,
                    transportID: peerTransportID,
                    channel: .mesh,
                    deferCursorCommit: true
                )
            } else {
                outEnv = nil
            }

            let pullAuth = try coordinator.keyring.makeSignedLANPullAuth(targetDeviceID: resolvedPeerID)
            let req = LocalPeerWireFrame(
                kind: outEnv != nil ? .syncEnvelope : .syncAck,
                senderDeviceID: localID,
                syncEnvelope: outEnv,
                epochRotations: outRotations.isEmpty ? nil : outRotations,
                pullAuth: pullAuth
            )
            let reply = try await sendSingleEndpointRequest(req, endpoint: endpoint)
            guard reply.kind != .errorText else {
                return completedAtLeastOneRound
            }
            completedAtLeastOneRound = true

            // 1. Confirm our outbound delivery ONLY upon verifying a peer-signed `SyncDeliveryReceipt`!
            // Verify target peer binding and Ed25519 signature BEFORE mutating the replay-nonce cache (`SEC-14`).
            if let receipt = reply.deliveryReceipt,
               (targetPeerID == nil || receipt.ackSenderDeviceID == targetPeerID),
               coordinator.keyring.verifyLANDeliveryReceipt(receipt),
               recordAndAcceptFreshWireNonce(
                   domain: "receipt",
                   senderDeviceID: receipt.ackSenderDeviceID,
                   nonce: receipt.nonce,
                   issuedAtUnixMillis: receipt.issuedAtUnixMillis
               ) {
                resolvedPeerID = resolvedPeerID ?? receipt.ackSenderDeviceID
                let confirmedTransport = "lan:\(receipt.ackSenderDeviceID.uuidString)"
                if let ackEpoch = receipt.acknowledgedEpochNumber,
                   let ackStep = receipt.acknowledgedRatchetStep,
                   let ackHash = receipt.acknowledgedCiphertextSHA256 {
                    _ = try? coordinator.confirmVerifiedOutboundDelivery(
                        forTransport: confirmedTransport,
                        acknowledgedEpochNumber: ackEpoch,
                        acknowledgedRatchetStep: ackStep,
                        acknowledgedCiphertextSHA256: ackHash
                    )
                }
                if !receipt.acknowledgedRotationDigests.isEmpty {
                    coordinator.keyring.confirmVerifiedEpochRotationsDelivered(
                        digests: receipt.acknowledgedRotationDigests,
                        recipientDeviceID: receipt.ackSenderDeviceID,
                        forTransport: confirmedTransport
                    )
                }
            }

            // 2. Apply any inbound epoch rotations and inbound sync envelope from the peer, then return a signed delivery receipt!
            var appliedInboundRotations: [EpochRotationEnvelope] = []
            if let inRotations = reply.epochRotations {
                for rot in inRotations.prefix(64)
                where rot.recipientDeviceID == localID && (targetPeerID == nil || rot.senderDeviceID == targetPeerID) {
                    if (try? coordinator.keyring.applyEpochRotationNotice(rot)) != nil {
                        appliedInboundRotations.append(rot)
                    }
                }
            }

            var appliedInboundEnvelope: PaddedSealedEnvelope?
            if let inEnv = reply.syncEnvelope {
                if let expectedPeerID = targetPeerID, inEnv.senderDeviceID != expectedPeerID {
                    throw CurioSyncError.untrustedOrRevokedSender(inEnv.senderDeviceID)
                }
                try coordinator.applyInboundEnvelope(inEnv, channel: .mesh)
                appliedInboundEnvelope = inEnv
                resolvedPeerID = resolvedPeerID ?? inEnv.senderDeviceID
            }

            if let peerSenderID = appliedInboundEnvelope?.senderDeviceID
                ?? appliedInboundRotations.first?.senderDeviceID
                ?? reply.senderDeviceID,
               (appliedInboundEnvelope != nil || !appliedInboundRotations.isEmpty),
               let followUpReceipt = try? coordinator.keyring.makeSignedLANDeliveryReceipt(
                   forPeerID: peerSenderID,
                   acknowledgedEnvelope: appliedInboundEnvelope,
                   acknowledgedRotations: appliedInboundRotations
               ) {
                resolvedPeerID = resolvedPeerID ?? peerSenderID
                let receiptFrame = LocalPeerWireFrame(
                    kind: .deliveryReceipt,
                    senderDeviceID: localID,
                    deliveryReceipt: followUpReceipt
                )
                _ = try? await sendSingleEndpointRequest(receiptFrame, endpoint: endpoint)
            }

            let activeTransport = resolvedPeerID.map { "lan:\($0.uuidString)" }
            let localHasMorePages = activeTransport.map { coordinator.hasMorePendingOutboundPages(forTransport: $0) } ?? false
            // Continue another round if we still have queued outbound pages OR if the peer just delivered an envelope (and may have more pages queued).
            if !localHasMorePages && appliedInboundEnvelope == nil {
                break
            }
        }
        return completedAtLeastOneRound
    }

    /// Discovers linked Curio peers via Bonjour (`_curiosync._tcp`) over Local Wi-Fi / Hotspot
    /// and exchanges forward-secret ratcheted sync envelopes directly peer-to-peer.
    @discardableResult
    public func syncWithDiscoveredBonjourPeers() async throws -> Int {
        guard settings.isLocalPeerSyncEnabled,
              !coordinator.keyring.trustedPeers.isEmpty else { return 0 }

        let peersByPrefix: [String: UUID] = Dictionary(
            uniqueKeysWithValues: coordinator.keyring.trustedPeers.map {
                (String($0.deviceID.uuidString.prefix(12)), $0.deviceID)
            }
        )
        let localID = coordinator.keyring.localDeviceDescriptor.deviceID
        let localPrefix = String(localID.uuidString.prefix(12))

        let discoveredPeers: [(peerID: UUID, endpoint: NWEndpoint)] = await withCheckedContinuation { continuation in
            let params = NWParameters.tcp
            params.includePeerToPeer = true
            let browser = NWBrowser(for: .bonjour(type: Self.bonjourServiceType, domain: nil), using: params)
            let finished = LockedFlag()
            let foundBox = LockedBox<[(peerID: UUID, endpoint: NWEndpoint)]>([])

            browser.browseResultsChangedHandler = { results, _ in
                var seenPeerIDs = Set<UUID>()
                var matched: [(peerID: UUID, endpoint: NWEndpoint)] = []
                for res in results {
                    if case let .service(name, _, _, _) = res.endpoint,
                       name != localPrefix,
                       let peerID = peersByPrefix[name],
                       seenPeerIDs.insert(peerID).inserted {
                        matched.append((peerID, res.endpoint))
                    }
                }
                foundBox.set(matched)
            }
            browser.start(queue: queue)
            queue.asyncAfter(deadline: .now() + 0.9) {
                browser.cancel()
                if finished.trySet() {
                    continuation.resume(returning: foundBox.get())
                }
            }
        }

        guard !discoveredPeers.isEmpty else { return 0 }
        var syncedPeers = 0
        for target in discoveredPeers {
            if (try? await exchangeAuthenticatedPeerSync(endpoint: target.endpoint, targetPeerID: target.peerID)) == true {
                syncedPeers += 1
            }
        }
        if syncedPeers > 0 {
            onSyncApplied?()
        }
        return syncedPeers
    }

    /// Discovers local LAN IPv4 address for embedding in the QR pairing URI (`192.168.x.x` / `172.20.10.x`).
    public static func primaryLocalIPv4Address() -> String? {
        var address: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = ptr {
            let interface = current.pointee
            if let sa = interface.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                if name.hasPrefix("en") || name.hasPrefix("bridge") {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(
                        sa,
                        socklen_t(sa.pointee.sa_len),
                        &hostname,
                        socklen_t(hostname.count),
                        nil,
                        0,
                        NI_NUMERICHOST
                    ) == 0 {
                        let bytes = hostname.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
                        let ip = String(decoding: bytes, as: UTF8.self)
                        if !ip.hasPrefix("127.") && !ip.hasPrefix("169.254.") {
                            address = ip
                            if name == "en0" { break }
                        }
                    }
                }
            }
            ptr = interface.ifa_next
        }
        return address
    }

    private func handleInboundConnection(_ conn: NWConnection) {
        if activeInboundConnectionCount >= Self.maxInboundConcurrentConnections {
            conn.cancel()
            return
        }
        activeInboundConnectionCount += 1
        let released = LockedFlag()
        let releaseAndCancel: @Sendable () -> Void = { [weak self] in
            conn.cancel()
            guard released.trySet(), let self else { return }
            self.queue.async {
                self.activeInboundConnectionCount = max(0, self.activeInboundConnectionCount - 1)
            }
        }
        queue.asyncAfter(deadline: .now() + 10.0) {
            releaseAndCancel()
        }
        conn.start(queue: queue)
        receiveFramedMessage(on: conn) { [weak self] result in
            guard let self else {
                releaseAndCancel()
                return
            }
            switch result {
            case .failure:
                releaseAndCancel()
            case .success(let frame):
                let response = self.processInboundFrame(frame)
                self.sendFramedMessage(response, on: conn) { _ in
                    // SEC-14: Never confirm outbound sync cursors or epoch rotations on raw TCP write!
                    // Delivery confirmation occurs strictly on verifying a peer-signed `SyncDeliveryReceipt`.
                    releaseAndCancel()
                }
            }
        }
    }

    private func recordAndAcceptFreshWireNonce(
        domain: String,
        senderDeviceID: UUID,
        nonce: UUID,
        issuedAtUnixMillis: Int64
    ) -> Bool {
        let nowMillis = FieldValue.clampedInt64(Date().timeIntervalSince1970 * 1000.0)
        guard abs(nowMillis - issuedAtUnixMillis) <= SignedLANPullAuth.maxClockSkewMillis else {
            return false
        }
        let cacheKey = "\(domain):\(senderDeviceID.uuidString.uppercased()):\(nonce.uuidString.uppercased())"
        stateLock.lock()
        defer { stateLock.unlock() }

        let cutoff = nowMillis - (SignedLANPullAuth.maxClockSkewMillis * 2)
        if seenWireNonceTimestamps.count >= Self.maxReplayCacheEntries {
            seenWireNonceTimestamps = seenWireNonceTimestamps.filter { $0.value >= cutoff }
            if seenWireNonceTimestamps.count >= Self.maxReplayCacheEntries,
               let oldestKey = seenWireNonceTimestamps.min(by: { $0.value < $1.value })?.key {
                seenWireNonceTimestamps.removeValue(forKey: oldestKey)
            }
        }
        if let existing = seenWireNonceTimestamps[cacheKey], existing >= cutoff {
            return false
        }
        seenWireNonceTimestamps[cacheKey] = issuedAtUnixMillis
        return true
    }

    private func authenticatedLANTransportID(forVerifiedPeerID verifiedPeerID: UUID) -> String? {
        let peers = coordinator.keyring.trustedPeers
        guard peers.contains(where: { $0.deviceID == verifiedPeerID }) else {
            return nil
        }
        return "lan:\(verifiedPeerID.uuidString)"
    }

    private func applyBoundedEpochRotations(
        from rotations: [EpochRotationEnvelope]?,
        expectedSenderID: UUID,
        localID: UUID
    ) -> [EpochRotationEnvelope] {
        guard let rotations, !rotations.isEmpty else { return [] }
        var applied: [EpochRotationEnvelope] = []
        for rot in rotations.prefix(64)
        where rot.recipientDeviceID == localID && rot.senderDeviceID == expectedSenderID {
            if (try? coordinator.keyring.applyEpochRotationNotice(rot)) != nil {
                applied.append(rot)
            }
        }
        return applied
    }

    private func processInboundFrame(_ frame: LocalPeerWireFrame) -> LocalPeerWireFrame {
        let localID = coordinator.keyring.localDeviceDescriptor.deviceID

        do {
            switch frame.kind {
            case .joinRequest:
                guard let req = frame.joinRequest else {
                    return LocalPeerWireFrame(kind: .errorText, message: "Missing join request.")
                }
                let grant = try coordinator.keyring.approveJoinRequest(
                    req,
                    vaultKeyManager: coordinator.vaultKeyManager
                )
                let peerTransportID = "lan:\(req.joinerDevice.deviceID.uuidString)"
                let initialEnv = try? coordinator.produceOutboundEnvelopeIfNeeded(
                    includeFullOriginals: true,
                    transportID: peerTransportID,
                    channel: .mesh,
                    deferCursorCommit: true
                )
                onSyncApplied?()
                return LocalPeerWireFrame(
                    kind: .joinGrant,
                    senderDeviceID: localID,
                    joinGrant: grant,
                    syncEnvelope: initialEnv
                )

            case .syncEnvelope:
                guard let env = frame.syncEnvelope else {
                    return LocalPeerWireFrame(kind: .errorText, message: "Missing sync envelope.")
                }
                if let claimedSender = frame.senderDeviceID, claimedSender != env.senderDeviceID {
                    return LocalPeerWireFrame(kind: .errorText, message: "Envelope sender mismatch.")
                }
                guard let peerTransportID = authenticatedLANTransportID(forVerifiedPeerID: env.senderDeviceID) else {
                    return LocalPeerWireFrame(kind: .errorText, message: "Untrusted sync peer.")
                }
                let appliedRots = applyBoundedEpochRotations(
                    from: frame.epochRotations,
                    expectedSenderID: env.senderDeviceID,
                    localID: localID
                )
                try coordinator.applyInboundEnvelope(env, channel: .mesh)
                let signedReceipt = try? coordinator.keyring.makeSignedLANDeliveryReceipt(
                    forPeerID: env.senderDeviceID,
                    acknowledgedEnvelope: env,
                    acknowledgedRotations: appliedRots
                )
                let outRotations = coordinator.keyring.pendingEpochRotations(forTransport: peerTransportID)
                let replyEnv = try? coordinator.produceOutboundEnvelopeIfNeeded(
                    includeFullOriginals: true,
                    transportID: peerTransportID,
                    channel: .mesh,
                    deferCursorCommit: true
                )
                onSyncApplied?()
                return LocalPeerWireFrame(
                    kind: .syncAck,
                    senderDeviceID: localID,
                    syncEnvelope: replyEnv,
                    epochRotations: outRotations.isEmpty ? nil : outRotations,
                    deliveryReceipt: signedReceipt
                )

            case .syncAck:
                // SEC-14: Require an Ed25519-authenticated, non-replayed `SignedLANPullAuth` from a trusted peer
                // before applying inbound epoch rotations, producing any outbound envelope, or advancing any ratchet chain.
                guard let pullAuth = frame.pullAuth else {
                    ZeroTelemetryDiagnostics.shared.record(
                        severity: .warning,
                        subsystem: "LocalPeerSync",
                        code: "UNAUTH_PULL_REJECTED",
                        summary: "Rejected unauthenticated LAN syncAck pull frame."
                    )
                    return LocalPeerWireFrame(kind: .syncAck, senderDeviceID: localID)
                }
                if let claimedSender = frame.senderDeviceID, claimedSender != pullAuth.senderDeviceID {
                    return LocalPeerWireFrame(kind: .syncAck, senderDeviceID: localID)
                }
                guard coordinator.keyring.verifyLANPullAuth(pullAuth),
                      recordAndAcceptFreshWireNonce(
                          domain: "pull",
                          senderDeviceID: pullAuth.senderDeviceID,
                          nonce: pullAuth.nonce,
                          issuedAtUnixMillis: pullAuth.issuedAtUnixMillis
                      ),
                      let peerTransportID = authenticatedLANTransportID(forVerifiedPeerID: pullAuth.senderDeviceID) else {
                    ZeroTelemetryDiagnostics.shared.record(
                        severity: .warning,
                        subsystem: "LocalPeerSync",
                        code: "INVALID_PULL_AUTH",
                        summary: "Rejected invalid or replayed LAN pull authentication token."
                    )
                    return LocalPeerWireFrame(kind: .syncAck, senderDeviceID: localID)
                }

                let appliedRots = applyBoundedEpochRotations(
                    from: frame.epochRotations,
                    expectedSenderID: pullAuth.senderDeviceID,
                    localID: localID
                )
                let rotationReceipt: SyncDeliveryReceipt? = appliedRots.isEmpty
                    ? nil
                    : (try? coordinator.keyring.makeSignedLANDeliveryReceipt(
                        forPeerID: pullAuth.senderDeviceID,
                        acknowledgedEnvelope: nil,
                        acknowledgedRotations: appliedRots
                    ))

                let outRotations = coordinator.keyring.pendingEpochRotations(forTransport: peerTransportID)
                let replyEnv = try? coordinator.produceOutboundEnvelopeIfNeeded(
                    includeFullOriginals: settings.downloadOriginalsAutomatically,
                    transportID: peerTransportID,
                    channel: .mesh,
                    deferCursorCommit: true
                )
                return LocalPeerWireFrame(
                    kind: .syncAck,
                    senderDeviceID: localID,
                    syncEnvelope: replyEnv,
                    epochRotations: outRotations.isEmpty ? nil : outRotations,
                    deliveryReceipt: rotationReceipt
                )

            case .deliveryReceipt:
                guard let receipt = frame.deliveryReceipt,
                      coordinator.keyring.verifyLANDeliveryReceipt(receipt),
                      recordAndAcceptFreshWireNonce(
                          domain: "receipt",
                          senderDeviceID: receipt.ackSenderDeviceID,
                          nonce: receipt.nonce,
                          issuedAtUnixMillis: receipt.issuedAtUnixMillis
                      ),
                      let peerTransportID = authenticatedLANTransportID(forVerifiedPeerID: receipt.ackSenderDeviceID) else {
                    ZeroTelemetryDiagnostics.shared.record(
                        severity: .warning,
                        subsystem: "LocalPeerSync",
                        code: "INVALID_DELIVERY_RECEIPT",
                        summary: "Rejected unverified or replayed LAN SyncDeliveryReceipt."
                    )
                    return LocalPeerWireFrame(kind: .syncAck, senderDeviceID: localID)
                }
                if let ackEpoch = receipt.acknowledgedEpochNumber,
                   let ackStep = receipt.acknowledgedRatchetStep,
                   let ackHash = receipt.acknowledgedCiphertextSHA256 {
                    _ = try? coordinator.confirmVerifiedOutboundDelivery(
                        forTransport: peerTransportID,
                        acknowledgedEpochNumber: ackEpoch,
                        acknowledgedRatchetStep: ackStep,
                        acknowledgedCiphertextSHA256: ackHash
                    )
                }
                if !receipt.acknowledgedRotationDigests.isEmpty {
                    coordinator.keyring.confirmVerifiedEpochRotationsDelivered(
                        digests: receipt.acknowledgedRotationDigests,
                        recipientDeviceID: receipt.ackSenderDeviceID,
                        forTransport: peerTransportID
                    )
                }
                return LocalPeerWireFrame(kind: .syncAck, senderDeviceID: localID)

            default:
                return LocalPeerWireFrame(kind: .syncAck, senderDeviceID: localID)
            }
        } catch {
            ZeroTelemetryDiagnostics.shared.record(
                severity: .warning,
                subsystem: "LocalPeerSync",
                code: "FRAME_ERR",
                summary: error.localizedDescription
            )
            return LocalPeerWireFrame(kind: .errorText, message: error.localizedDescription)
        }
    }

    private func sendSingleRequest(
        _ frame: LocalPeerWireFrame,
        host: String,
        port: NWEndpoint.Port,
        timeoutSeconds: TimeInterval = 4.0
    ) async throws -> LocalPeerWireFrame {
        try await sendSingleEndpointRequest(
            frame,
            endpoint: .hostPort(host: NWEndpoint.Host(host), port: port),
            timeoutSeconds: timeoutSeconds
        )
    }

    private func sendSingleEndpointRequest(
        _ frame: LocalPeerWireFrame,
        endpoint: NWEndpoint,
        timeoutSeconds: TimeInterval = 4.0
    ) async throws -> LocalPeerWireFrame {
        try await withCheckedThrowingContinuation { continuation in
            let params = NWParameters.tcp
            params.includePeerToPeer = true
            let conn = NWConnection(to: endpoint, using: params)
            let resumed = LockedFlag()

            let failOnce: @Sendable (Error) -> Void = { err in
                conn.cancel()
                if resumed.trySet() {
                    continuation.resume(throwing: err)
                }
            }

            queue.asyncAfter(deadline: .now() + timeoutSeconds) {
                failOnce(CurioSyncError.transportError("Local network connection timed out."))
            }

            conn.stateUpdateHandler = { [weak self] state in
                switch state {
                case .ready:
                    guard let strongSelf = self else {
                        failOnce(CurioSyncError.transportError("Local peer service stopped."))
                        return
                    }
                    strongSelf.sendFramedMessage(frame, on: conn) { didSend in
                        guard didSend else {
                            failOnce(CurioSyncError.transportError("Failed to transmit local peer frame."))
                            return
                        }
                        strongSelf.receiveFramedMessage(on: conn) { res in
                            conn.cancel()
                            guard resumed.trySet() else { return }
                            continuation.resume(with: res)
                        }
                    }
                case .waiting(let err), .failed(let err):
                    failOnce(CurioSyncError.transportError(err.localizedDescription))
                case .cancelled:
                    failOnce(CancellationError())
                default:
                    break
                }
            }
            conn.start(queue: queue)
        }
    }

    private func sendFramedMessage(
        _ frame: LocalPeerWireFrame,
        on conn: NWConnection,
        completion: @escaping @Sendable (Bool) -> Void
    ) {
        guard let body = try? JSONEncoder().encode(frame),
              !body.isEmpty,
              body.count <= Self.maxWireFrameBytes else {
            completion(false)
            return
        }
        var header = Data(capacity: 4 + body.count)
        let lenBE = UInt32(body.count).bigEndian
        withUnsafeBytes(of: lenBE) { header.append(contentsOf: $0) }
        header.append(body)
        conn.send(content: header, completion: .contentProcessed { sendError in
            completion(sendError == nil)
        })
    }

    private func receiveFramedMessage(on conn: NWConnection, completion: @escaping @Sendable (Result<LocalPeerWireFrame, Error>) -> Void) {
        conn.receive(minimumIncompleteLength: 4, maximumLength: 4) { data, _, _, err in
            if let err {
                completion(.failure(err))
                return
            }
            guard let data, data.count == 4 else {
                completion(.failure(CurioSyncError.envelopeTamperedOrCorrupted))
                return
            }
            // SEC-17: Alignment-safe big-endian UInt32 assembly (never calling unaligned `UnsafeRawBufferPointer.load(as: UInt32.self)` on sliced `dispatch_data_t` buffers).
            let i0 = data.startIndex
            let b0 = UInt32(data[i0])
            let b1 = UInt32(data[data.index(after: i0)])
            let b2 = UInt32(data[data.index(i0, offsetBy: 2)])
            let b3 = UInt32(data[data.index(i0, offsetBy: 3)])
            let rawLength = (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
            let length = Int(rawLength)
            guard length > 0, length <= Self.maxWireFrameBytes else {
                completion(.failure(CurioSyncError.envelopeTamperedOrCorrupted))
                return
            }
            conn.receive(minimumIncompleteLength: length, maximumLength: length) { body, _, _, bodyErr in
                if let bodyErr {
                    completion(.failure(bodyErr))
                    return
                }
                guard let body, body.count == length,
                      let decoded = try? JSONDecoder().decode(LocalPeerWireFrame.self, from: body) else {
                    completion(.failure(CurioSyncError.envelopeTamperedOrCorrupted))
                    return
                }
                completion(.success(decoded))
            }
        }
    }
}

final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false
    func trySet() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if flag { return false }
        flag = true
        return true
    }
}

final class LockedBox<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: T
    init(_ initial: T) { self.value = initial }
    func set(_ newValue: T) {
        lock.lock()
        value = newValue
        lock.unlock()
    }
    func get() -> T {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

// MARK: - URL-Safe Base64 Helper

public enum SyncBase64URL {
    public static func encode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    public static func decode(_ raw: String) -> Data? {
        var b64 = raw
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = b64.count % 4
        if rem > 0 {
            b64 += String(repeating: "=", count: 4 - rem)
        }
        return Data(base64Encoded: b64)
    }
}
