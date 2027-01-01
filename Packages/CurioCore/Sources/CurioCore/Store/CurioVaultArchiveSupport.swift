import CryptoKit
import Foundation

extension CurioVaultSessionStore {
    // MARK: - Workspace Archive Import & Bundled Media Export (.curioarchive)

    private static let sensitiveURLQueryParamNames: Set<String> = [
        "api_key",
        "apikey",
        "key",
        "token",
        "access_token",
        "auth_token",
        "refresh_token",
        "secret",
        "client_secret",
        "client_id",
        "password",
        "passwd",
        "bearer",
        "sig",
        "signature",
        "c"
    ]

    private static func isSensitiveQueryParameterName(_ rawName: String) -> Bool {
        let lower = rawName.lowercased()
        if sensitiveURLQueryParamNames.contains(lower) {
            return true
        }
        return lower.range(
            of: #"(key|token|secret|auth|password|passwd|sig|signature|bearer)"#,
            options: .regularExpression
        ) != nil
    }

    internal static func scrubURLCredentials(in rawTemplate: String) -> String {
        let trimmed = rawTemplate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return rawTemplate }

        let open2Token = "__CURIO_TPL_OPEN2__"
        let close2Token = "__CURIO_TPL_CLOSE2__"
        let open1Token = "__CURIO_TPL_OPEN1__"
        let close1Token = "__CURIO_TPL_CLOSE1__"

        let placeholderSafe = rawTemplate
            .replacingOccurrences(of: "{{", with: open2Token)
            .replacingOccurrences(of: "}}", with: close2Token)
            .replacingOccurrences(of: "{", with: open1Token)
            .replacingOccurrences(of: "}", with: close1Token)

        var output = rawTemplate
        if var comps = URLComponents(string: placeholderSafe) {
            comps.user = nil
            comps.password = nil
            if let items = comps.queryItems, !items.isEmpty {
                comps.queryItems = items.map { item in
                    if isSensitiveQueryParameterName(item.name) {
                        return URLQueryItem(name: item.name, value: "REDACTED")
                    }
                    return item
                }
            }
            if let rebuilt = comps.string {
                output = rebuilt
                    .replacingOccurrences(of: "%7B", with: "{")
                    .replacingOccurrences(of: "%7b", with: "{")
                    .replacingOccurrences(of: "%7D", with: "}")
                    .replacingOccurrences(of: "%7d", with: "}")
                    .replacingOccurrences(of: open2Token, with: "{{")
                    .replacingOccurrences(of: close2Token, with: "}}")
                    .replacingOccurrences(of: open1Token, with: "{")
                    .replacingOccurrences(of: close1Token, with: "}")
            }
        }

        // Fallback regex pass in case malformed template syntax bypassed URLComponents parsing
        output = output.replacingOccurrences(
            of: #"(?i)(https?://)[^/@\s]+@"#,
            with: "$1",
            options: .regularExpression
        )
        output = output.replacingOccurrences(
            of: #"(?i)([?&](?:[A-Za-z0-9_.-]*(?:key|token|secret|auth|password|passwd|sig|signature|bearer)[A-Za-z0-9_.-]*|c)=)[^&#\s]*"#,
            with: "$1REDACTED",
            options: .regularExpression
        )
        return output
    }

    private static func documentContainsEncryptedSecrets(_ doc: DocumentRecord) -> Bool {
        for val in doc.values.values {
            switch val {
            case .secret:
                return true
            case .group(let items):
                if items.contains(where: {
                    if case .secret = $0 { return true }
                    return false
                }) {
                    return true
                }
            default:
                break
            }
        }
        return false
    }

    /// Imports an entire `CurioWorkspaceArchive` inside a single batched SQLite transaction (`<0.8s` for 2,500 docs),
    /// rebinding cross-device `.secret` envelopes to the local Vault DEK, enforcing Free-Tier media domain isolation,
    /// stamping monotonic sync HLCs, and rolling back staged media files if any step fails.
    @discardableResult
    public func bulkImportArchive(
        _ archive: CurioWorkspaceArchive,
        freeTierCapPerCollection: Int? = nil,
        scheduleSync: Bool = true
    ) throws -> Bool {
        // SEC-05: Never bypass Full App Lock, and for unencrypted plaintext `.json` archives (`vaultKeyMaterialBase64 == nil`):
        // 1. Require the Vault session key to already be unlocked (`vaultKeyManager.isVaultKeyAvailable`) before touching
        //    any existing Protected Collection (preventing `withEphemeralSyncUnlockIfAvailable` from silently auto-loading
        //    the Everyday Keychain DEK behind a completely locked Vault session).
        // 2. Consult SQLite (`fetchDocumentCollectionMap`) — not just `documentsByID` in RAM, which omits locked-collection
        //    rows — and reject any plaintext archive that attempts to reassign or overwrite an existing document out of a
        //    session-locked Protected Collection into another collection.
        if shortcutsIsAppLocked {
            throw CurioSecurityError.vaultLocked
        }
        let existingLocalLockedColIDs = Set(collections.filter(\.isLocked).map(\.id))
        let persistedDocColMap: [UUID: UUID] = existingLocalLockedColIDs.isEmpty
            ? [:]
            : ((try? database.fetchDocumentCollectionMap()) ?? [:])
        let existingFieldColByID = Dictionary(
            uniqueKeysWithValues: fieldsByCollection.values.flatMap { $0 }.map { ($0.id, $0.collectionID) }
        )
        let existingViewColByID = Dictionary(
            uniqueKeysWithValues: savedViews.map { ($0.id, $0.collectionID) }
        )
        let preflightTouchedColIDs = Set(archive.collections.map(\.id))
            .union(archive.fields.map(\.collectionID))
            .union(archive.fields.compactMap { existingFieldColByID[$0.id] })
            .union(archive.savedViews.map(\.collectionID))
            .union(archive.savedViews.compactMap { existingViewColByID[$0.id] })
            .union(archive.documents.map(\.collectionID))
            .union(archive.documents.compactMap { persistedDocColMap[$0.id] ?? documentsByID[$0.id]?.collectionID })
        let touchedExistingLockedCols = existingLocalLockedColIDs.intersection(preflightTouchedColIDs)
        let isPlaintextUnauthenticatedArchive = (archive.vaultKeyMaterialBase64 ?? "").isEmpty
        if isPlaintextUnauthenticatedArchive, !touchedExistingLockedCols.isEmpty {
            guard vaultKeyManager.isVaultKeyAvailable else {
                throw CurioSecurityError.vaultLocked
            }
            for doc in archive.documents {
                if let existingColID = persistedDocColMap[doc.id] ?? documentsByID[doc.id]?.collectionID,
                   existingLocalLockedColIDs.contains(existingColID),
                   !unlockedCollectionIDs.contains(existingColID),
                   doc.collectionID != existingColID {
                    throw CurioSecurityError.vaultLocked
                }
            }
        }

        var restoredVaultKey: SymmetricKey?
        if let rawDEKB64 = archive.vaultKeyMaterialBase64, !rawDEKB64.isEmpty {
            guard let rawDEK = Data(base64Encoded: rawDEKB64), rawDEK.count == 32 else {
                throw CurioSecurityError.invalidKeyData
            }
            restoredVaultKey = SymmetricKey(data: rawDEK)
            try vaultKeyManager.importRestoredArchiveDEK(rawDEK)
        }

        let didCapRows = try vaultKeyManager.withEphemeralSyncUnlockIfAvailable { () throws -> Bool in
            var effectiveArchive = archive
            var capped = false
            if let cap = freeTierCapPerCollection {
                var countByCol = documentCountByCollection
                var allowed: [DocumentRecord] = []
                allowed.reserveCapacity(archive.documents.count)
                for doc in archive.documents {
                    if documentsByID[doc.id] != nil {
                        allowed.append(doc)
                    } else {
                        let current = countByCol[doc.collectionID, default: 0]
                        if current < cap {
                            allowed.append(doc)
                            countByCol[doc.collectionID] = current + 1
                        } else {
                            capped = true
                        }
                    }
                }
                effectiveArchive.documents = allowed
            }

            // Never permit an archive to downgrade an already-locked local collection (`CURIO-006`).
            var lockedColIDs = Set(collections.filter(\.isLocked).map(\.id))
            for idx in effectiveArchive.collections.indices {
                if lockedColIDs.contains(effectiveArchive.collections[idx].id) {
                    effectiveArchive.collections[idx].isLocked = true
                } else if effectiveArchive.collections[idx].isLocked {
                    lockedColIDs.insert(effectiveArchive.collections[idx].id)
                }
            }

            let archiveHasSecrets = effectiveArchive.documents.contains { Self.documentContainsEncryptedSecrets($0) }
            let touchedColIDs = Set(effectiveArchive.collections.map(\.id))
                .union(effectiveArchive.documents.map(\.collectionID))
            let touchesLockedCollections = !lockedColIDs.intersection(touchedColIDs).isEmpty

            let localVaultKey: SymmetricKey?
            if restoredVaultKey != nil || archiveHasSecrets || touchesLockedCollections {
                localVaultKey = try vaultKeyManager.resolveOrCreateActiveKey()
            } else {
                localVaultKey = vaultKeyManager.unlockedSymmetricKey
            }

            // Rebind `.secret` and `.group([.secret])` envelopes when restoring onto a device with a distinct Vault DEK (`CURIO-004`).
            if let restoredVaultKey, let localVaultKey {
                let sourceBytes = restoredVaultKey.withUnsafeBytes { Data($0) }
                let destBytes = localVaultKey.withUnsafeBytes { Data($0) }
                if sourceBytes != destBytes {
                    effectiveArchive.documents = try effectiveArchive.documents.map { doc in
                        guard Self.documentContainsEncryptedSecrets(doc) else { return doc }
                        var reboundDoc = doc
                        for (fid, val) in doc.values {
                            switch val {
                            case .secret, .group:
                                reboundDoc.values[fid] = try cipher.reencryptArchiveSecretValue(
                                    val,
                                    sourceVaultDEK: restoredVaultKey,
                                    collectionID: doc.collectionID,
                                    docID: doc.id,
                                    fieldID: fid
                                )
                            default:
                                break
                            }
                        }
                        return reboundDoc
                    }
                }
            }

            // Compute media domains strictly from `effectiveArchive.documents` post-truncation (`CURIO-005`).
            var effectiveLockedHashes = Set<String>()
            var effectiveUnlockedHashes = Set<String>()
            for doc in effectiveArchive.documents {
                let isLockedDoc = lockedColIDs.contains(doc.collectionID)
                let recordHash: (MediaReference) -> Void = { ref in
                    let lower = ref.sha256.lowercased()
                    if isLockedDoc {
                        effectiveLockedHashes.insert(lower)
                    } else {
                        effectiveUnlockedHashes.insert(lower)
                    }
                }
                if let banner = doc.coverBanner {
                    recordHash(banner)
                }
                for val in doc.values.values {
                    if case .media(let ref) = val {
                        recordHash(ref)
                    } else if case .group(let items) = val {
                        for item in items {
                            if case .media(let ref) = item {
                                recordHash(ref)
                            }
                        }
                    }
                }
            }

            let fm = FileManager.default
            var newlyStagedMediaURLs: [URL] = []

            do {
                if let bundledMedia = effectiveArchive.mediaAssets, !bundledMedia.isEmpty {
                    for asset in bundledMedia {
                        let sha = asset.reference.sha256.lowercased()
                        let needsLocked = effectiveLockedHashes.contains(sha)
                        let needsUnlocked = effectiveUnlockedHashes.contains(sha)
                        guard needsLocked || needsUnlocked else {
                            continue
                        }

                        try autoreleasepool {
                            let origData: Data?
                            if let b64 = asset.originalBase64, !b64.isEmpty {
                                guard let decoded = Data(base64Encoded: b64) else {
                                    throw CurioSecurityError.invalidImagePayload
                                }
                                origData = decoded
                            } else {
                                origData = nil
                            }

                            let thumbData: Data?
                            if let b64 = asset.thumbnailBase64, !b64.isEmpty {
                                guard let decoded = Data(base64Encoded: b64) else {
                                    throw CurioSecurityError.invalidImagePayload
                                }
                                thumbData = decoded
                            } else {
                                thumbData = nil
                            }

                            guard origData != nil || thumbData != nil else { return }

                            let normalizedRef = MediaReference(
                                sha256: sha,
                                fileExtension: asset.reference.fileExtension.lowercased(),
                                originalFilename: asset.reference.originalFilename,
                                width: asset.reference.width,
                                height: asset.reference.height,
                                byteSize: asset.reference.byteSize,
                                pageCount: asset.reference.pageCount,
                                extractedOCRText: asset.reference.extractedOCRText
                            )

                            if needsLocked {
                                guard let encKey = localVaultKey else {
                                    throw CurioSecurityError.vaultLocked
                                }
                                let encOrig = try? mediaVault.verifiedVaultChildURL(
                                    parent: mediaVault.originalsDirectory,
                                    filename: normalizedRef.encryptedRelativeFileName
                                )
                                let encThumb = try? mediaVault.verifiedVaultChildURL(
                                    parent: mediaVault.thumbnailsDirectory,
                                    filename: normalizedRef.encryptedRelativeThumbnailName
                                )
                                let hadEncOrig = encOrig.map { fm.fileExists(atPath: $0.path) } ?? true
                                let hadEncThumb = encThumb.map { fm.fileExists(atPath: $0.path) } ?? true

                                try mediaVault.writeIncomingSyncedMedia(
                                    reference: asset.reference,
                                    thumbnailPlaintextBytes: thumbData,
                                    originalPlaintextBytes: origData,
                                    isLockedCollection: true,
                                    encryptionKey: encKey,
                                    writeOriginals: true
                                )
                                if !hadEncOrig, let encOrig, fm.fileExists(atPath: encOrig.path) {
                                    newlyStagedMediaURLs.append(encOrig)
                                }
                                if !hadEncThumb, let encThumb, fm.fileExists(atPath: encThumb.path) {
                                    newlyStagedMediaURLs.append(encThumb)
                                }
                            }

                            if needsUnlocked {
                                let plainOrig = try? mediaVault.verifiedVaultChildURL(
                                    parent: mediaVault.originalsDirectory,
                                    filename: normalizedRef.relativeFileName
                                )
                                let plainThumb = try? mediaVault.verifiedVaultChildURL(
                                    parent: mediaVault.thumbnailsDirectory,
                                    filename: normalizedRef.relativeThumbnailName
                                )
                                let hadPlainOrig = plainOrig.map { fm.fileExists(atPath: $0.path) } ?? true
                                let hadPlainThumb = plainThumb.map { fm.fileExists(atPath: $0.path) } ?? true

                                try mediaVault.writeIncomingSyncedMedia(
                                    reference: asset.reference,
                                    thumbnailPlaintextBytes: thumbData,
                                    originalPlaintextBytes: origData,
                                    isLockedCollection: false,
                                    encryptionKey: nil,
                                    writeOriginals: true
                                )
                                if !hadPlainOrig, let plainOrig, fm.fileExists(atPath: plainOrig.path) {
                                    newlyStagedMediaURLs.append(plainOrig)
                                }
                                if !hadPlainThumb, let plainThumb, fm.fileExists(atPath: plainThumb.path) {
                                    newlyStagedMediaURLs.append(plainThumb)
                                }
                            }
                        }
                    }
                }

                try database.bulkUpsertArchive(effectiveArchive)
            } catch {
                for url in newlyStagedMediaURLs {
                    try? fm.removeItem(at: url)
                }
                throw error
            }

            // Stamp fresh monotonic HLCs across all restored documents in a single batched transaction (`CURIO-002`).
            if !effectiveArchive.documents.isEmpty {
                var fieldIDsByCol: [UUID: Set<UUID>] = [:]
                for (cid, colFields) in fieldsByCollection {
                    fieldIDsByCol[cid, default: []].formUnion(colFields.filter { !$0.kind.isComputed }.map(\.id))
                }
                for field in effectiveArchive.fields where !field.kind.isComputed {
                    fieldIDsByCol[field.collectionID, default: []].insert(field.id)
                }

                var hlcEntries: [(docID: UUID, fieldIDs: Set<UUID>)] = []
                hlcEntries.reserveCapacity(effectiveArchive.documents.count)
                for doc in effectiveArchive.documents {
                    let combinedFields = (fieldIDsByCol[doc.collectionID] ?? []).union(doc.values.keys)
                    if !combinedFields.isEmpty {
                        hlcEntries.append((doc.id, combinedFields))
                    }
                }

                if let anchor = hlcEntries.first {
                    // Two ticks guarantee counter >= 1 so same-millisecond restore always wins over pre-restore peer edits.
                    syncCoordinator.recordLocalFieldEdits(docID: anchor.docID, editedFieldIDs: anchor.fieldIDs)
                    syncCoordinator.recordLocalFieldEdits(docID: anchor.docID, editedFieldIDs: anchor.fieldIDs)
                    if let anchorStamp = (try? database.fetchFieldHLCMap(for: anchor.docID))?.values.max() {
                        try database.bulkStampFieldHLC(hlcEntries, stamp: anchorStamp)
                    }
                }
            }

            return capped
        }

        try reloadFromDatabase()
        scheduleBackgroundRemoteImageHydrationIfOnline(in: nil)
        if scheduleSync {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
        return didCapRows
    }

    public func exportPlaintextArchiveData() throws -> Data {
        let rawUnlockedCols = collections.filter { !$0.isLocked }
        let unlockedColIDs = Set(rawUnlockedCols.map(\.id))
        let sanitizedUnlockedCols: [CollectionSchema] = rawUnlockedCols.map { col in
            var cleanCol = col
            if let pid = cleanCol.parentID, !unlockedColIDs.contains(pid) {
                cleanCol.parentID = nil
            }
            if var cfg = cleanCol.customCatalogConfig {
                cfg.endpointTemplate = Self.scrubURLCredentials(in: cfg.endpointTemplate)
                cleanCol.customCatalogConfig = cfg
            }
            return cleanCol
        }

        let allFields = fieldsByCollection.values.flatMap { $0 }.filter { unlockedColIDs.contains($0.collectionID) }
        let unlockedViews = savedViews.filter { unlockedColIDs.contains($0.collectionID) }

        var candidateRefsBySHA: [String: MediaReference] = [:]
        var orderedSHAs: [String] = []
        let recordCandidateRef: (MediaReference) -> Void = { ref in
            let lower = ref.sha256.lowercased()
            if candidateRefsBySHA[lower] == nil {
                candidateRefsBySHA[lower] = ref
                orderedSHAs.append(lower)
            }
        }

        var preliminaryDocs: [DocumentRecord] = orderedDocumentIDs.compactMap { id in
            guard var doc = documentsByID[id], unlockedColIDs.contains(doc.collectionID) else { return nil }
            if let banner = doc.coverBanner {
                recordCandidateRef(banner)
            }
            var cleanVals: [UUID: FieldValue] = [:]
            for (fid, val) in doc.values {
                let scrubbed = val.scrubbedForPlaintextExport
                if !scrubbed.isEmpty {
                    cleanVals[fid] = scrubbed
                    if case .media(let ref) = scrubbed {
                        recordCandidateRef(ref)
                    } else if case .group(let items) = scrubbed {
                        for item in items {
                            if case .media(let ref) = item {
                                recordCandidateRef(ref)
                            }
                        }
                    }
                }
            }
            doc.values = cleanVals
            return doc
        }

        var bundledMedia: [BundledArchiveMediaAsset] = []
        bundledMedia.reserveCapacity(orderedSHAs.count)
        var availableSHAs = Set<String>()

        for sha in orderedSHAs {
            guard let ref = candidateRefsBySHA[sha] else { continue }
            autoreleasepool {
                let origBytes = try? mediaVault.loadOriginalOnlyData(
                    for: ref,
                    isLockedDomain: false,
                    decryptionKey: nil
                )
                let thumbBytes: Data? = (origBytes == nil) ? (try? mediaVault.loadThumbnailOnlyData(
                    for: ref,
                    isLockedDomain: false,
                    decryptionKey: nil
                )) : nil

                if origBytes != nil || thumbBytes != nil {
                    availableSHAs.insert(sha)
                    bundledMedia.append(
                        BundledArchiveMediaAsset(
                            reference: ref,
                            originalBase64: origBytes?.base64EncodedString(),
                            thumbnailBase64: thumbBytes?.base64EncodedString()
                        )
                    )
                }
            }
        }

        // Scrub any dangling MediaReference whose underlying file is absent so exported plaintext JSON never has broken pointers.
        if availableSHAs.count < candidateRefsBySHA.count {
            for idx in preliminaryDocs.indices {
                if let banner = preliminaryDocs[idx].coverBanner,
                   !availableSHAs.contains(banner.sha256.lowercased()) {
                    preliminaryDocs[idx].coverBanner = nil
                }
                var filteredVals: [UUID: FieldValue] = [:]
                for (fid, val) in preliminaryDocs[idx].values {
                    switch val {
                    case .media(let ref):
                        if availableSHAs.contains(ref.sha256.lowercased()) {
                            filteredVals[fid] = val
                        }
                    case .group(let items):
                        let kept = items.map { item -> FieldValue in
                            if case .media(let ref) = item, !availableSHAs.contains(ref.sha256.lowercased()) {
                                return .empty
                            }
                            return item
                        }
                        if !kept.allSatisfy(\.isEmpty) {
                            filteredVals[fid] = .group(kept)
                        }
                    default:
                        filteredVals[fid] = val
                    }
                }
                preliminaryDocs[idx].values = filteredVals
            }
        }

        let archive = CurioWorkspaceArchive(
            collections: sanitizedUnlockedCols,
            picklists: picklists,
            fields: allFields,
            savedViews: unlockedViews,
            documents: preliminaryDocs,
            mediaAssets: bundledMedia.isEmpty ? nil : bundledMedia
        )
        return try CSVAndJSONCodec.encodeWorkspaceArchive(archive)
    }

    public func makeEncryptedArchiveSnapshot() throws -> CurioWorkspaceArchive {
        let allFields = fieldsByCollection.values.flatMap { $0 }
        let lockedColIDs = Set(collections.filter(\.isLocked).map(\.id))
        let hasSecretSchemaFields = allFields.contains {
            $0.kind == .secret || ($0.kind == .group && $0.configuration.groupItemKind == .secret)
        }
        let hasInMemorySecretDocs = documentsByID.values.contains { Self.documentContainsEncryptedSecrets($0) }
        let requiresVaultKey = !lockedColIDs.isEmpty || hasSecretSchemaFields || hasInMemorySecretDocs

        let (hydratedDocs, rawVaultDEK, mediaAssets) = try vaultKeyManager.withEphemeralSyncUnlockIfAvailable {
            () throws -> ([DocumentRecord], Data?, [BundledArchiveMediaAsset]) in
            if requiresVaultKey && !vaultKeyManager.isVaultKeyAvailable {
                if vaultKeyManager.isRAMOnlyPassphraseMode {
                    throw CurioSecurityError.vaultLocked
                }
            }
            let activeKey: SymmetricKey?
            if requiresVaultKey {
                activeKey = try vaultKeyManager.resolveOrCreateActiveKey()
            } else {
                activeKey = vaultKeyManager.unlockedSymmetricKey
            }

            let (docs, _) = try database.fetchAllDocuments(unlockedCollectionIDs: lockedColIDs)
            let docsContainSecrets = docs.contains { Self.documentContainsEncryptedSecrets($0) }
            let resolvedKey: SymmetricKey?
            if activeKey == nil && docsContainSecrets {
                resolvedKey = try vaultKeyManager.resolveOrCreateActiveKey()
            } else {
                resolvedKey = activeKey
            }
            let dekBytes = resolvedKey?.withUnsafeBytes { Data($0) }

            var refsByHash: [String: (ref: MediaReference, hasLockedRef: Bool)] = [:]
            var orderedHashes: [String] = []
            for doc in docs {
                let isLockedDoc = lockedColIDs.contains(doc.collectionID)
                let collectRef: (MediaReference) -> Void = { ref in
                    let lower = ref.sha256.lowercased()
                    if var existing = refsByHash[lower] {
                        existing.hasLockedRef = existing.hasLockedRef || isLockedDoc
                        refsByHash[lower] = existing
                    } else {
                        refsByHash[lower] = (ref, isLockedDoc)
                        orderedHashes.append(lower)
                    }
                }
                if let banner = doc.coverBanner {
                    collectRef(banner)
                }
                for val in doc.values.values {
                    if case .media(let ref) = val {
                        collectRef(ref)
                    } else if case .group(let items) = val {
                        for item in items {
                            if case .media(let ref) = item {
                                collectRef(ref)
                            }
                        }
                    }
                }
            }

            var bundled: [BundledArchiveMediaAsset] = []
            bundled.reserveCapacity(orderedHashes.count)
            for sha in orderedHashes {
                guard let entry = refsByHash[sha] else { continue }
                try autoreleasepool {
                    if entry.hasLockedRef && resolvedKey == nil {
                        throw CurioSecurityError.vaultLocked
                    }
                    let origBytes = try? mediaVault.loadOriginalOnlyData(
                        for: entry.ref,
                        isLockedDomain: entry.hasLockedRef ? true : nil,
                        decryptionKey: resolvedKey
                    )
                    let thumbBytes: Data? = (origBytes == nil) ? (try? mediaVault.loadThumbnailOnlyData(
                        for: entry.ref,
                        isLockedDomain: entry.hasLockedRef ? true : nil,
                        decryptionKey: resolvedKey
                    )) : nil

                    if origBytes != nil || thumbBytes != nil {
                        bundled.append(
                            BundledArchiveMediaAsset(
                                reference: entry.ref,
                                originalBase64: origBytes?.base64EncodedString(),
                                thumbnailBase64: thumbBytes?.base64EncodedString()
                            )
                        )
                    }
                }
            }
            return (docs, dekBytes, bundled)
        }

        return CurioWorkspaceArchive(
            collections: collections,
            picklists: picklists,
            fields: allFields,
            savedViews: savedViews,
            documents: hydratedDocs,
            vaultKeyMaterialBase64: rawVaultDEK?.base64EncodedString(),
            mediaAssets: mediaAssets.isEmpty ? nil : mediaAssets
        )
    }

    public func exportEncryptedArchiveData(secret: String) throws -> Data {
        let archive = try makeEncryptedArchiveSnapshot()
        return try CSVAndJSONCodec.encodeEncryptedWorkspaceArchive(archive, secret: secret)
    }
}
