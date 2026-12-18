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
    public var upsertedPicklists: [PicklistDefinition]
    public var deletedPicklistIDs: [UUID]
    public var upsertedFields: [FieldDefinition]
    public var deletedFieldIDs: [UUID]
    public var upsertedSavedViews: [SavedViewDefinition]
    public var deletedSavedViewIDs: [UUID]
    public var upsertedDocuments: [SyncedDocumentPayload]
    public var deletedDocumentIDs: [UUID]
    public var deletedDocumentStamps: [UUID: FieldHLCStamp]?
    public var mediaAssets: [SyncedMediaAssetPayload]
    public var clusterRoster: SignedClusterRoster?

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

    public init(deviceID: UUID) {
        self.deviceID = deviceID.uuidString.uppercased()
    }

    public func tick(now: Date = Date()) -> FieldHLCStamp {
        lock.lock()
        defer { lock.unlock() }
        let wallMs = FieldValue.clampedInt64(now.timeIntervalSince1970 * 1000.0)
        if wallMs > lastPhysicalMs {
            lastPhysicalMs = wallMs
            counter = 0
        } else {
            counter &+= 1
        }
        return FieldHLCStamp(physicalMillis: lastPhysicalMs, counter: counter, deviceID: deviceID)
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
    public let database: CurioDatabase
    public let mediaVault: MediaVault
    public let vaultKeyManager: CurioVaultKeyManager
    public let keyring: CurioSyncKeyring
    public let hlc: HybridLogicalClock
    private let coordinatorLock = NSLock()
    private var stagedOutboundByTransport: [String: (envelope: PaddedSealedEnvelope, targetSeq: Int64)] = [:]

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
        self.hlc = HybridLogicalClock(deviceID: keyring.localDeviceDescriptor.deviceID)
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
        deferCursorCommit: Bool = false
    ) throws -> PaddedSealedEnvelope? {
        coordinatorLock.lock()
        defer { coordinatorLock.unlock() }

        guard !keyring.trustedPeers.isEmpty else { return nil }

        // If a previous send on this transport was staged and not yet confirmed, retransmit that exact sealed envelope without advancing the ratchet!
        if let transportID, !transportID.isEmpty,
           let pending = stagedOutboundByTransport[transportID],
           pending.envelope.epochNumber == keyring.currentEpochNumber {
            if !deferCursorCommit {
                stagedOutboundByTransport.removeValue(forKey: transportID)
                try keyring.commitExportedChangeSeq(pending.targetSeq, forTransport: transportID)
            }
            return pending.envelope
        }

        let allCols = try database.fetchAllCollections()
        let hasLockedSyncable = allCols.contains { $0.isLocked && !$0.localOnly }
        if hasLockedSyncable && !vaultKeyManager.isVaultKeyAvailable {
            throw CurioSyncError.vaultLockedCannotExportSecrets
        }

        let startSeq = keyring.exportedChangeSeq(forTransport: transportID)
        let maxSeq = try database.maxChangeLogSequence()
        let changes = try database.fetchChangeLogEntries(afterSeq: startSeq)
        guard maxSeq > 0, (startSeq == 0 || !changes.isEmpty) else { return nil }

        let syncableCols = allCols.filter { !$0.localOnly }
        let syncableColIDs = Set(syncableCols.map(\.id))
        let lockedColIDs = Set(syncableCols.filter(\.isLocked).map(\.id))
        let signedRoster = try? keyring.makeSignedClusterRoster()

        let batch: SyncDeltaBatch = try vaultKeyManager.withEphemeralSyncUnlockIfAvailable {
            let allPicklists = try database.fetchAllPicklists()
            let allFields = try database.fetchAllFields().filter { syncableColIDs.contains($0.collectionID) }
            let allViews = try database.fetchAllSavedViews().filter { syncableColIDs.contains($0.collectionID) }
            let (fetchedDocs, _) = try database.fetchAllDocuments()
            let allDocs = fetchedDocs.filter { syncableColIDs.contains($0.collectionID) }
            let docTombstones = (try? database.fetchDeletedEntityTombstones(entityType: "document")) ?? [:]
            let colTombstones = (try? database.fetchDeletedEntityTombstones(entityType: "collection")) ?? [:]
            let picklistTombstones = (try? database.fetchDeletedEntityTombstones(entityType: "picklist")) ?? [:]
            let fieldTombstones = (try? database.fetchDeletedEntityTombstones(entityType: "field")) ?? [:]
            let viewTombstones = (try? database.fetchDeletedEntityTombstones(entityType: "saved_view")) ?? [:]

            let builtBatch: SyncDeltaBatch
            if startSeq == 0 {
                // Initial full snapshot for newly linked peer (excluding `localOnly` collections, including persistent delete tombstones!)
                var docPayloads: [SyncedDocumentPayload] = []
                var mediaPayloads: [SyncedMediaAssetPayload] = []
                var seenHashes: Set<String> = []

                for doc in allDocs {
                    var hlcs = try database.fetchFieldHLCMap(for: doc.id)
                    let fallbackStamp = FieldHLCStamp(
                        physicalMillis: FieldValue.clampedInt64(doc.updatedAt.timeIntervalSince1970 * 1000.0),
                        counter: 0,
                        deviceID: hlc.deviceID
                    )
                    for fid in doc.values.keys where hlcs[fid] == nil {
                        hlcs[fid] = fallbackStamp
                    }
                    docPayloads.append(SyncedDocumentPayload(record: doc, fieldHLCs: hlcs))
                    collectMediaPayloads(
                        from: doc,
                        isLocked: lockedColIDs.contains(doc.collectionID),
                        includeOriginals: includeFullOriginals,
                        seenHashes: &seenHashes,
                        into: &mediaPayloads
                    )
                }

                builtBatch = SyncDeltaBatch(
                    senderDeviceName: keyring.localDeviceDescriptor.deviceName,
                    generatedAt: Date(),
                    upsertedCollections: syncableCols,
                    deletedCollectionIDs: Array(colTombstones.keys),
                    upsertedPicklists: allPicklists,
                    deletedPicklistIDs: Array(picklistTombstones.keys),
                    upsertedFields: allFields,
                    deletedFieldIDs: Array(fieldTombstones.keys),
                    upsertedSavedViews: allViews,
                    deletedSavedViewIDs: Array(viewTombstones.keys),
                    upsertedDocuments: docPayloads,
                    deletedDocumentIDs: Array(docTombstones.keys),
                    deletedDocumentStamps: docTombstones.isEmpty ? nil : docTombstones,
                    mediaAssets: mediaPayloads,
                    clusterRoster: signedRoster
                )
            } else {
                // Incremental delta from `sync_change_log`
                let colsByID = Dictionary(uniqueKeysWithValues: syncableCols.map { ($0.id, $0) })
                let localOnlyColIDs = Set(allCols.filter(\.localOnly).map(\.id))
                let listsByID = Dictionary(uniqueKeysWithValues: allPicklists.map { ($0.id, $0) })
                let fieldsByID = Dictionary(uniqueKeysWithValues: allFields.map { ($0.id, $0) })
                let viewsByID = Dictionary(uniqueKeysWithValues: allViews.map { ($0.id, $0) })
                let docsByID = Dictionary(uniqueKeysWithValues: allDocs.map { ($0.id, $0) })

                var upCols: [UUID: CollectionSchema] = [:]
                var delCols: Set<UUID> = []
                var upLists: [UUID: PicklistDefinition] = [:]
                var delLists: Set<UUID> = []
                var upFields: [UUID: FieldDefinition] = [:]
                var delFields: Set<UUID> = []
                var upViews: [UUID: SavedViewDefinition] = [:]
                var delViews: Set<UUID> = []
                var upDocs: [UUID: DocumentRecord] = [:]
                var delDocs: Set<UUID> = []
                var delDocStamps: [UUID: FieldHLCStamp] = [:]

                for c in changes {
                    switch c.entityType {
                    case "collection":
                        if localOnlyColIDs.contains(c.entityID) { continue }
                        if c.operation == "delete" {
                            upCols.removeValue(forKey: c.entityID)
                            delCols.insert(c.entityID)
                        } else if let col = colsByID[c.entityID] {
                            delCols.remove(c.entityID)
                            upCols[c.entityID] = col
                        }
                    case "picklist":
                        if c.operation == "delete" {
                            upLists.removeValue(forKey: c.entityID)
                            delLists.insert(c.entityID)
                        } else if let list = listsByID[c.entityID] {
                            delLists.remove(c.entityID)
                            upLists[c.entityID] = list
                        }
                    case "field":
                        if c.operation == "delete" {
                            upFields.removeValue(forKey: c.entityID)
                            delFields.insert(c.entityID)
                        } else if let f = fieldsByID[c.entityID] {
                            delFields.remove(c.entityID)
                            upFields[c.entityID] = f
                        }
                    case "saved_view":
                        if c.operation == "delete" {
                            upViews.removeValue(forKey: c.entityID)
                            delViews.insert(c.entityID)
                        } else if let v = viewsByID[c.entityID] {
                            delViews.remove(c.entityID)
                            upViews[c.entityID] = v
                        }
                    case "document":
                        if c.operation == "delete" {
                            upDocs.removeValue(forKey: c.entityID)
                            delDocs.insert(c.entityID)
                            delDocStamps[c.entityID] = docTombstones[c.entityID] ?? FieldHLCStamp(
                                physicalMillis: FieldValue.clampedInt64(c.changedAt.timeIntervalSince1970 * 1000.0),
                                counter: 0,
                                deviceID: hlc.deviceID
                            )
                        } else if let d = docsByID[c.entityID] {
                            delDocs.remove(c.entityID)
                            delDocStamps.removeValue(forKey: c.entityID)
                            upDocs[c.entityID] = d
                        }
                    default:
                        break
                    }
                }

                var docPayloads: [SyncedDocumentPayload] = []
                var mediaPayloads: [SyncedMediaAssetPayload] = []
                var seenHashes: Set<String> = []

                for doc in upDocs.values {
                    var hlcs = try database.fetchFieldHLCMap(for: doc.id)
                    let fallback = FieldHLCStamp(
                        physicalMillis: FieldValue.clampedInt64(doc.updatedAt.timeIntervalSince1970 * 1000.0),
                        counter: 0,
                        deviceID: hlc.deviceID
                    )
                    for fid in doc.values.keys where hlcs[fid] == nil {
                        hlcs[fid] = fallback
                    }
                    docPayloads.append(SyncedDocumentPayload(record: doc, fieldHLCs: hlcs))
                    collectMediaPayloads(
                        from: doc,
                        isLocked: lockedColIDs.contains(doc.collectionID),
                        includeOriginals: includeFullOriginals,
                        seenHashes: &seenHashes,
                        into: &mediaPayloads
                    )
                }

                builtBatch = SyncDeltaBatch(
                    senderDeviceName: keyring.localDeviceDescriptor.deviceName,
                    generatedAt: Date(),
                    upsertedCollections: Array(upCols.values),
                    deletedCollectionIDs: Array(delCols),
                    upsertedPicklists: Array(upLists.values),
                    deletedPicklistIDs: Array(delLists),
                    upsertedFields: Array(upFields.values),
                    deletedFieldIDs: Array(delFields),
                    upsertedSavedViews: Array(upViews.values),
                    deletedSavedViewIDs: Array(delViews),
                    upsertedDocuments: docPayloads,
                    deletedDocumentIDs: Array(delDocs),
                    deletedDocumentStamps: delDocStamps.isEmpty ? nil : delDocStamps,
                    mediaAssets: mediaPayloads,
                    clusterRoster: signedRoster
                )
            }
            return builtBatch
        }

        if batch.isEmpty {
            try? keyring.commitExportedChangeSeq(maxSeq, forTransport: transportID)
            return nil
        }
        let plaintextJSON = try JSONEncoder().encode(batch)
        let sealedEnvelope = try PaddedSealedEnvelope.seal(plaintextJSON: plaintextJSON, using: keyring, channel: channel)
        if deferCursorCommit, let transportID, !transportID.isEmpty {
            stagedOutboundByTransport[transportID] = (sealedEnvelope, maxSeq)
        } else {
            try keyring.commitExportedChangeSeq(maxSeq, forTransport: transportID)
        }
        return sealedEnvelope
    }

    public func confirmOutboundDelivery(forTransport transportID: String) throws {
        coordinatorLock.lock()
        defer { coordinatorLock.unlock() }
        guard let staged = stagedOutboundByTransport.removeValue(forKey: transportID) else { return }
        try keyring.commitExportedChangeSeq(staged.targetSeq, forTransport: transportID)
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

        let existingCols = try database.fetchAllCollections()
        var colsByID = Dictionary(uniqueKeysWithValues: existingCols.map { ($0.id, $0) })

        try database.performRemoteSyncApply {
            try vaultKeyManager.withEphemeralSyncUnlockIfAvailable {
                // 1. Apply schema deletions & upserts (never overwriting a local `localOnly` collection)
                for delColID in batch.deletedCollectionIDs where colsByID[delColID]?.localOnly != true {
                    try database.deleteCollection(id: delColID)
                    colsByID.removeValue(forKey: delColID)
                }
                for col in batch.upsertedCollections where !col.localOnly {
                    if let localCol = colsByID[col.id], localCol.localOnly {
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
                    try database.deletePicklist(id: delListID)
                }
                for list in batch.upsertedPicklists {
                    try database.upsertPicklist(list)
                }

                let existingFieldsByID = Dictionary(uniqueKeysWithValues: (try database.fetchAllFields()).map { ($0.id, $0) })
                for delFieldID in batch.deletedFieldIDs {
                    if let existingField = existingFieldsByID[delFieldID],
                       colsByID[existingField.collectionID]?.localOnly == true {
                        continue
                    }
                    try database.deleteField(id: delFieldID)
                }
                for field in batch.upsertedFields where colsByID[field.collectionID]?.localOnly != true {
                    try database.upsertField(field)
                }

                let existingViewsByID = Dictionary(uniqueKeysWithValues: (try database.fetchAllSavedViews()).map { ($0.id, $0) })
                for delViewID in batch.deletedSavedViewIDs {
                    if let existingView = existingViewsByID[delViewID],
                       colsByID[existingView.collectionID]?.localOnly == true {
                        continue
                    }
                    try database.deleteSavedView(id: delViewID)
                }
                for view in batch.upsertedSavedViews where colsByID[view.collectionID]?.localOnly != true {
                    try database.upsertSavedView(view)
                }

                // 2. Write tiered MediaVault assets (encrypting locked-collection media in memory prior to disk write!)
                let activeVaultKey = vaultKeyManager.unlockedSymmetricKey
                let allowAutoOriginals = allowOriginalMediaWrite ?? CurioSyncSettings.shared.downloadOriginalsAutomatically
                for asset in batch.mediaAssets {
                    try writeIncomingMediaAsset(
                        asset,
                        encryptionKey: asset.collectionIsLocked ? activeVaultKey : nil,
                        writeOriginals: allowAutoOriginals
                    )
                }

                // 3. Per-Field HLC Smart Merge & Persistent Delete Tombstone Enforcement on Documents
                let allFields = try database.fetchAllFields()
                let fieldsByCol = Dictionary(grouping: allFields, by: \.collectionID)
                let fieldsByID = Dictionary(uniqueKeysWithValues: allFields.map { ($0.id, $0) })

                let (currentDocs, _) = try database.fetchAllDocuments()
                var docsByID = Dictionary(uniqueKeysWithValues: currentDocs.map { ($0.id, $0) })
                var localDocTombstones = (try? database.fetchDeletedEntityTombstones(entityType: "document")) ?? [:]
                let batchDeleteTimestamp = FieldHLCStamp(
                    physicalMillis: FieldValue.clampedInt64(batch.generatedAt.timeIntervalSince1970 * 1000.0),
                    counter: 0,
                    deviceID: ""
                )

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
                                    let combinedNote = "\(primary)\n\n---\n[Synced Conflict Copy • \(batch.senderDeviceName)]\n\(secondary)"
                                    localDoc.values[fid] = .text(combinedNote)
                                    localHLCs[fid] = max(localStamp, remoteStamp)
                                } else if remoteStamp >= localStamp {
                                    localDoc.values[fid] = rv
                                    localHLCs[fid] = remoteStamp
                                }
                            }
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

        try keyring.commitInboundMessageKey(commitToken)
    }

    private func collectMediaPayloads(
        from doc: DocumentRecord,
        isLocked: Bool,
        includeOriginals: Bool,
        seenHashes: inout Set<String>,
        into list: inout [SyncedMediaAssetPayload]
    ) {
        let decKey = isLocked ? vaultKeyManager.unlockedSymmetricKey : nil

        func appendMediaRef(_ ref: MediaReference) {
            let domainKey = "\(ref.sha256):\(isLocked ? "locked" : "open")"
            guard !seenHashes.contains(domainKey) else { return }
            seenHashes.insert(domainKey)
            let thumbBytes = try? mediaVault.loadImageData(
                for: ref,
                preferOriginal: false,
                isLockedDomain: isLocked,
                decryptionKey: decKey
            )
            let origBytes = includeOriginals
                ? (try? mediaVault.loadImageData(
                    for: ref,
                    preferOriginal: true,
                    isLockedDomain: isLocked,
                    decryptionKey: decKey
                ))
                : nil
            list.append(
                SyncedMediaAssetPayload(
                    reference: ref,
                    collectionIsLocked: isLocked,
                    thumbnailPlaintextBytes: thumbBytes,
                    originalPlaintextBytes: origBytes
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

    private func writeIncomingMediaAsset(
        _ asset: SyncedMediaAssetPayload,
        encryptionKey: SymmetricKey?,
        writeOriginals: Bool
    ) throws {
        try mediaVault.writeIncomingSyncedMedia(
            reference: asset.reference,
            thumbnailPlaintextBytes: asset.thumbnailPlaintextBytes,
            originalPlaintextBytes: asset.originalPlaintextBytes,
            isLockedCollection: asset.collectionIsLocked,
            encryptionKey: encryptionKey,
            writeOriginals: writeOriginals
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
        pendingRotations: [EpochRotationEnvelope] = []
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

        // 2. First apply any incoming epoch rotation notices addressed to us
        let files = (try? fm.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: [.creationDateKey])) ?? []
        let localID = coordinator.keyring.localDeviceDescriptor.deviceID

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

        // 4. Push our own outbound sealed envelope if we have unsynced changes (committing cursor ONLY after atomic disk write!)
        if let outbound = try coordinator.produceOutboundEnvelopeIfNeeded(
            includeFullOriginals: CurioSyncSettings.shared.downloadOriginalsAutomatically,
            transportID: transportID,
            channel: .mesh,
            deferCursorCommit: true
        ) {
            let encoded = try JSONEncoder().encode(outbound)
            let outURL = directoryURL.appendingPathComponent("\(outbound.blindedEnvelopeID).curioenv")
            try encoded.write(to: outURL, options: .atomic)
            try coordinator.confirmOutboundDelivery(forTransport: transportID)
            pushed += 1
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
        case errorText
    }
    public var kind: Kind
    public var senderDeviceID: UUID?
    public var joinRequest: DevicePairingJoinRequest?
    public var joinGrant: SyncEpochGrantEnvelope?
    public var syncEnvelope: PaddedSealedEnvelope?
    public var epochRotations: [EpochRotationEnvelope]?
    public var message: String?

    public init(
        kind: Kind,
        senderDeviceID: UUID? = nil,
        joinRequest: DevicePairingJoinRequest? = nil,
        joinGrant: SyncEpochGrantEnvelope? = nil,
        syncEnvelope: PaddedSealedEnvelope? = nil,
        epochRotations: [EpochRotationEnvelope]? = nil,
        message: String? = nil
    ) {
        self.kind = kind
        self.senderDeviceID = senderDeviceID
        self.joinRequest = joinRequest
        self.joinGrant = joinGrant
        self.syncEnvelope = syncEnvelope
        self.epochRotations = epochRotations
        self.message = message
    }
}

/// Zero-cloud local network listener & client (`_curiosync._tcp`).
/// Operates strictly over LAN / Personal Hotspot / USB without DNS or public internet traffic,
/// so it remains permitted even while Internet Offline Mode is enabled.
public final class LocalPeerSyncService: @unchecked Sendable {
    public static let bonjourServiceType = "_curiosync._tcp"

    private static let maxInboundConcurrentConnections = 8
    private static let maxWireFrameBytes = 16 * 1024 * 1024
    private let queue = DispatchQueue(label: "com.curiodb.sync.localp2p", qos: .userInitiated)
    private let stateLock = NSLock()
    private var listener: NWListener?
    private var _listeningPort: UInt16?
    private var portWaiters: [UUID: @Sendable (UInt16?) -> Void] = [:]
    private var activeInboundConnectionCount: Int = 0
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
        // If initial sync envelope came right behind or pull immediately:
        if let initialEnv = reply.syncEnvelope {
            try? coordinator.applyInboundEnvelope(initialEnv, channel: .mesh)
            onSyncApplied?()
        }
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
            let peerTransportID = "lan:\(target.peerID.uuidString)"
            let outRotations = coordinator.keyring.pendingEpochRotations(forTransport: peerTransportID)
            let outEnv = try coordinator.produceOutboundEnvelopeIfNeeded(
                includeFullOriginals: settings.downloadOriginalsAutomatically,
                transportID: peerTransportID,
                channel: .mesh,
                deferCursorCommit: true
            )
            let req = LocalPeerWireFrame(
                kind: outEnv != nil ? .syncEnvelope : .syncAck,
                senderDeviceID: localID,
                syncEnvelope: outEnv,
                epochRotations: outRotations.isEmpty ? nil : outRotations
            )
            if let reply = try? await sendSingleEndpointRequest(req, endpoint: target.endpoint),
               reply.kind != .errorText {
                try? coordinator.confirmOutboundDelivery(forTransport: peerTransportID)
                if !outRotations.isEmpty {
                    coordinator.keyring.confirmEpochRotationsDelivered(outRotations, forTransport: peerTransportID)
                }
                if let inRotations = reply.epochRotations {
                    for rot in inRotations where rot.recipientDeviceID == localID {
                        try? coordinator.keyring.applyEpochRotationNotice(rot)
                    }
                }
                if let inEnv = reply.syncEnvelope {
                    try? coordinator.applyInboundEnvelope(inEnv, channel: .mesh)
                }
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
                let outcome = self.processInboundFrame(frame)
                self.sendFramedMessage(outcome.response, on: conn) { [weak self] didSend in
                    if didSend, let self, let transportID = outcome.confirmTransportID {
                        try? self.coordinator.confirmOutboundDelivery(forTransport: transportID)
                        if !outcome.confirmRotations.isEmpty {
                            self.coordinator.keyring.confirmEpochRotationsDelivered(
                                outcome.confirmRotations,
                                forTransport: transportID
                            )
                        }
                    }
                    releaseAndCancel()
                }
            }
        }
    }

    private func resolveLANTransportID(forPeerID explicitPeerID: UUID?) -> String {
        let peers = coordinator.keyring.trustedPeers
        if let explicitPeerID, peers.contains(where: { $0.deviceID == explicitPeerID }) {
            return "lan:\(explicitPeerID.uuidString)"
        }
        if let laggingPeer = peers.min(by: { lhs, rhs in
            let lSeq = coordinator.keyring.exportedChangeSeq(forTransport: "lan:\(lhs.deviceID.uuidString)")
            let rSeq = coordinator.keyring.exportedChangeSeq(forTransport: "lan:\(rhs.deviceID.uuidString)")
            if lSeq != rSeq { return lSeq < rSeq }
            return lhs.linkedAt < rhs.linkedAt
        }) {
            return "lan:\(laggingPeer.deviceID.uuidString)"
        }
        return "lan"
    }

    private func processInboundFrame(_ frame: LocalPeerWireFrame) -> (
        response: LocalPeerWireFrame,
        confirmTransportID: String?,
        confirmRotations: [EpochRotationEnvelope]
    ) {
        let localID = coordinator.keyring.localDeviceDescriptor.deviceID
        if let inRotations = frame.epochRotations {
            for rot in inRotations where rot.recipientDeviceID == localID {
                try? coordinator.keyring.applyEpochRotationNotice(rot)
            }
        }

        do {
            switch frame.kind {
            case .joinRequest:
                guard let req = frame.joinRequest else {
                    return (LocalPeerWireFrame(kind: .errorText, message: "Missing join request."), nil, [])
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
                return (
                    LocalPeerWireFrame(
                        kind: .joinGrant,
                        senderDeviceID: localID,
                        joinGrant: grant,
                        syncEnvelope: initialEnv
                    ),
                    peerTransportID,
                    []
                )

            case .syncEnvelope:
                guard let env = frame.syncEnvelope else {
                    return (LocalPeerWireFrame(kind: .errorText, message: "Missing sync envelope."), nil, [])
                }
                try coordinator.applyInboundEnvelope(env, channel: .mesh)
                let peerTransportID = resolveLANTransportID(forPeerID: frame.senderDeviceID ?? env.senderDeviceID)
                let outRotations = coordinator.keyring.pendingEpochRotations(forTransport: peerTransportID)
                let replyEnv = try? coordinator.produceOutboundEnvelopeIfNeeded(
                    includeFullOriginals: true,
                    transportID: peerTransportID,
                    channel: .mesh,
                    deferCursorCommit: true
                )
                onSyncApplied?()
                return (
                    LocalPeerWireFrame(
                        kind: .syncAck,
                        senderDeviceID: localID,
                        syncEnvelope: replyEnv,
                        epochRotations: outRotations.isEmpty ? nil : outRotations
                    ),
                    peerTransportID,
                    outRotations
                )

            case .syncAck:
                let peerTransportID = resolveLANTransportID(forPeerID: frame.senderDeviceID)
                let outRotations = coordinator.keyring.pendingEpochRotations(forTransport: peerTransportID)
                let replyEnv = try? coordinator.produceOutboundEnvelopeIfNeeded(
                    includeFullOriginals: settings.downloadOriginalsAutomatically,
                    transportID: peerTransportID,
                    channel: .mesh,
                    deferCursorCommit: true
                )
                return (
                    LocalPeerWireFrame(
                        kind: .syncAck,
                        senderDeviceID: localID,
                        syncEnvelope: replyEnv,
                        epochRotations: outRotations.isEmpty ? nil : outRotations
                    ),
                    peerTransportID,
                    outRotations
                )

            default:
                return (LocalPeerWireFrame(kind: .syncAck, senderDeviceID: localID), nil, [])
            }
        } catch {
            ZeroTelemetryDiagnostics.shared.record(
                severity: .warning,
                subsystem: "LocalPeerSync",
                code: "FRAME_ERR",
                summary: error.localizedDescription
            )
            return (LocalPeerWireFrame(kind: .errorText, message: error.localizedDescription), nil, [])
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
        guard let body = try? JSONEncoder().encode(frame) else {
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
            let length = Int(data.withUnsafeBytes { $0.load(as: UInt32.self).bigEndian })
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
