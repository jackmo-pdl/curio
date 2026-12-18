import CryptoKit
import Foundation
import ImageIO

extension CurioVaultSessionStore {
    // MARK: - Imported Image URL & Data-URI Hydration into `MediaVault`

    private struct PendingRemoteImageSlot: Sendable {
        let docID: UUID
        let fieldID: UUID
        let groupSlotIndex: Int?
        let normalizedURL: URL
    }

    private struct RemoteImageFetchOutcome: Sendable {
        let url: URL
        let mediaReference: MediaReference?
        let errorSummary: String?
        let securityError: CurioSecurityError?
        let wasBlockedByOfflineMode: Bool
    }

    /// Resolves the active encryption key for `col` strictly fail-closed:
    /// throws `CurioSecurityError.vaultLocked` whenever `col.isLocked == true` and either the collection session or Vault DEK is locked.
    private func resolveStrictEncryptionKey(for col: CollectionSchema) throws -> SymmetricKey? {
        guard isCollectionUnlocked(col) else {
            throw CurioSecurityError.vaultLocked
        }
        if col.isLocked {
            guard vaultKeyManager.isVaultKeyAvailable else {
                throw CurioSecurityError.vaultLocked
            }
            return try vaultKeyManager.resolveOrCreateActiveKey()
        }
        return nil
    }

    public func isHydratingRemoteImages(in collectionID: UUID) -> Bool {
        activeRemoteImageHydrationCollectionIDs.contains(collectionID)
    }

    public func remoteImageFailureMessage(for rawSource: String) -> String? {
        guard let url = FieldValue.normalizedRemoteImageURL(from: rawSource) else { return nil }
        return failedRemoteImageErrorsByURL[url.absoluteString]
    }

    /// Counts `.image` (and `.group` of `.image`) slots holding pending remote HTTPS image URLs across `collectionID` (or all unlocked collections when `nil`).
    public func pendingRemoteImageCount(
        in collectionID: UUID? = nil,
        includePreviouslyFailed: Bool = true
    ) -> Int {
        let targetCollections: [CollectionSchema]
        if let collectionID {
            targetCollections = collections.filter { $0.id == collectionID && isCollectionUnlocked($0) }
        } else {
            targetCollections = collections.filter { isCollectionUnlocked($0) }
        }
        guard !targetCollections.isEmpty else { return 0 }

        var total = 0
        for col in targetCollections {
            let imageFields = (fieldsByCollection[col.id] ?? []).filter {
                $0.kind == .image || ($0.kind == .group && $0.configuration.groupItemKind == .image)
            }
            guard !imageFields.isEmpty else { continue }
            for doc in documents(in: col.id) {
                for field in imageFields {
                    if field.kind == .image {
                        if case .text(let raw) = doc.values[field.id],
                           let url = FieldValue.normalizedRemoteImageURL(from: raw),
                           (includePreviouslyFailed || failedRemoteImageErrorsByURL[url.absoluteString] == nil) {
                            total += 1
                        }
                    } else if case .group(let items) = doc.values[field.id] {
                        for item in items {
                            if case .text(let raw) = item,
                               let url = FieldValue.normalizedRemoteImageURL(from: raw),
                               (includePreviouslyFailed || failedRemoteImageErrorsByURL[url.absoluteString] == nil) {
                                total += 1
                            }
                        }
                    }
                }
            }
        }
        return total
    }

    /// Synchronously decodes and ingests any inline `data:image/...;base64,...` URIs into `MediaVault` completely offline (0 network requests).
    @discardableResult
    public func ingestPendingInlineDataImages(
        in collectionID: UUID? = nil,
        scheduleSync: Bool = false
    ) -> Int {
        let targetCollections: [CollectionSchema]
        if let collectionID {
            targetCollections = collections.filter { $0.id == collectionID && isCollectionUnlocked($0) }
        } else {
            targetCollections = collections.filter { isCollectionUnlocked($0) }
        }
        guard !targetCollections.isEmpty else { return 0 }

        var ingestedCount = 0
        for col in targetCollections {
            let imageFields = (fieldsByCollection[col.id] ?? []).filter {
                $0.kind == .image || ($0.kind == .group && $0.configuration.groupItemKind == .image)
            }
            guard !imageFields.isEmpty else { continue }

            let encKey: SymmetricKey?
            do {
                encKey = try resolveStrictEncryptionKey(for: col)
            } catch {
                continue
            }
            guard !col.isLocked || encKey != nil else { continue }

            for var doc in documents(in: col.id) {
                var editedFieldIDs = Set<UUID>()
                for field in imageFields {
                    if field.kind == .image {
                        if case .text(let raw) = doc.values[field.id],
                           let inline = FieldValue.decodeInlineDataImageURI(raw),
                           (!col.isLocked || vaultKeyManager.isVaultKeyAvailable),
                           let ref = try? mediaVault.ingestImageData(
                               inline.data,
                               originalFilename: inline.filename,
                               encryptionKeyForLockedCollection: encKey
                           ) {
                            doc.values[field.id] = .media(ref)
                            editedFieldIDs.insert(field.id)
                            ingestedCount += 1
                        }
                    } else if case .group(var items) = doc.values[field.id] {
                        var groupChanged = false
                        for idx in items.indices {
                            if case .text(let raw) = items[idx],
                               let inline = FieldValue.decodeInlineDataImageURI(raw),
                               (!col.isLocked || vaultKeyManager.isVaultKeyAvailable),
                               let ref = try? mediaVault.ingestImageData(
                                   inline.data,
                                   originalFilename: inline.filename,
                                   encryptionKeyForLockedCollection: encKey
                               ) {
                                items[idx] = .media(ref)
                                groupChanged = true
                                ingestedCount += 1
                            }
                        }
                        if groupChanged {
                            doc.values[field.id] = .group(items)
                            editedFieldIDs.insert(field.id)
                        }
                    }
                }
                if !editedFieldIDs.isEmpty {
                    doc.updatedAt = Date()
                    _ = try? upsertDocument(doc, editedFieldIDs: editedFieldIDs, scheduleSync: false)
                }
            }
        }

        if ingestedCount > 0 && scheduleSync {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
        return ingestedCount
    }

    /// Launches non-blocking background hydration for pending remote HTTPS image URLs when Offline Mode is disabled.
    public func scheduleBackgroundRemoteImageHydrationIfOnline(
        in collectionID: UUID? = nil,
        policy: CurioPrivacyPolicy = .shared
    ) {
        _ = ingestPendingInlineDataImages(in: collectionID, scheduleSync: false)
        guard !policy.isOfflineModeEnabled else { return }
        if let collectionID {
            guard pendingRemoteImageCount(in: collectionID, includePreviouslyFailed: false) > 0 else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                _ = await self.hydratePendingRemoteImages(in: collectionID, forceRetryFailed: false, policy: policy)
            }
        } else {
            guard pendingRemoteImageCount(in: nil, includePreviouslyFailed: false) > 0 else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                _ = await self.hydrateAllPendingRemoteImages(forceRetryFailed: false, policy: policy)
            }
        }
    }

    @discardableResult
    public func hydrateAllPendingRemoteImages(
        forceRetryFailed: Bool = false,
        policy: CurioPrivacyPolicy = .shared
    ) async -> Int {
        var total = ingestPendingInlineDataImages(in: nil, scheduleSync: false)
        guard !policy.isOfflineModeEnabled else { return total }
        let unlockedCols = collections.filter { isCollectionUnlocked($0) }.map(\.id)
        for cid in unlockedCols {
            total += await hydratePendingRemoteImages(
                in: cid,
                forceRetryFailed: forceRetryFailed,
                policy: policy
            )
        }
        return total
    }

    /// Downloads and ingests pending remote HTTPS image URLs in `collectionID` via `NetworkBoundaryGuard.secureFetch`
    /// with bounded concurrency (max 4 simultaneous requests) and URL deduplication, updating documents live as images finish.
    @discardableResult
    public func hydratePendingRemoteImages(
        in collectionID: UUID,
        forceRetryFailed: Bool = false,
        policy: CurioPrivacyPolicy = .shared
    ) async -> Int {
        var hydratedSlots = ingestPendingInlineDataImages(in: collectionID, scheduleSync: false)
        guard !isClosed, !policy.isOfflineModeEnabled else {
            return hydratedSlots
        }

        if let existingTask = activeRemoteImageHydrationTasks[collectionID] {
            _ = await existingTask.value
            guard !isClosed, !policy.isOfflineModeEnabled else { return hydratedSlots }
        }

        let task = Task<Int, Never> { @MainActor [weak self] in
            guard let self, !self.isClosed, !policy.isOfflineModeEnabled else { return 0 }
            guard let col = self.collections.first(where: { $0.id == collectionID }),
                  self.isCollectionUnlocked(col) else {
                return 0
            }

            let encKey: SymmetricKey?
            do {
                encKey = try self.resolveStrictEncryptionKey(for: col)
            } catch {
                return 0
            }
            let collectionIsLocked = col.isLocked
            guard !collectionIsLocked || encKey != nil else {
                return 0
            }

            let pendingSlots = self.collectPendingRemoteImageSlots(
                in: collectionID,
                includeFailed: forceRetryFailed
            )
            guard !pendingSlots.isEmpty else { return 0 }

            if forceRetryFailed {
                for slot in pendingSlots {
                    self.failedRemoteImageErrorsByURL.removeValue(forKey: slot.normalizedURL.absoluteString)
                }
            }

            self.activeRemoteImageHydrationCollectionIDs.insert(collectionID)
            defer {
                self.activeRemoteImageHydrationCollectionIDs.remove(collectionID)
            }

            var slotsByURLKey: [String: [PendingRemoteImageSlot]] = [:]
            var uniqueURLs: [URL] = []
            for slot in pendingSlots {
                let key = slot.normalizedURL.absoluteString
                if slotsByURLKey[key] == nil {
                    uniqueURLs.append(slot.normalizedURL)
                    slotsByURLKey[key] = [slot]
                } else {
                    slotsByURLKey[key]?.append(slot)
                }
            }

            let vault = self.mediaVault
            let keyMgr = self.vaultKeyManager
            let customFetcher = self.customRemoteImageFetcher
            let maxConcurrency = 4
            var nextIndex = 0
            var updatedCount = 0

            await withTaskGroup(of: RemoteImageFetchOutcome.self) { group in
                let initialBatch = min(maxConcurrency, uniqueURLs.count)
                while nextIndex < initialBatch {
                    let targetURL = uniqueURLs[nextIndex]
                    nextIndex += 1
                    group.addTask {
                        await Self.downloadAndIngestSingleRemoteImage(
                            url: targetURL,
                            vault: vault,
                            isLockedCollection: collectionIsLocked,
                            encryptionKey: encKey,
                            vaultKeyManager: keyMgr,
                            policy: policy,
                            customFetcher: customFetcher
                        )
                    }
                }

                while let outcome = await group.next() {
                    let liveCol = self.collections.first(where: { $0.id == collectionID })
                    let sessionStillValid = !Task.isCancelled
                        && !self.isClosed
                        && !policy.isOfflineModeEnabled
                        && (liveCol.map { self.isCollectionUnlocked($0) && (!$0.isLocked || self.vaultKeyManager.isVaultKeyAvailable) } ?? false)

                    if sessionStillValid {
                        let key = outcome.url.absoluteString
                        if let mediaRef = outcome.mediaReference {
                            self.failedRemoteImageErrorsByURL.removeValue(forKey: key)
                            if let targetSlots = slotsByURLKey[key] {
                                let applied = self.applyHydratedMediaReference(mediaRef, for: outcome.url, to: targetSlots)
                                if applied > 0 {
                                    updatedCount += applied
                                } else {
                                    try? vault.deleteUnreferencedMedia(mediaRef)
                                }
                            } else {
                                try? vault.deleteUnreferencedMedia(mediaRef)
                            }
                        } else if !outcome.wasBlockedByOfflineMode, let errSummary = outcome.errorSummary {
                            self.failedRemoteImageErrorsByURL[key] = errSummary
                        }
                    } else {
                        group.cancelAll()
                        if let mediaRef = outcome.mediaReference {
                            try? vault.deleteUnreferencedMedia(mediaRef)
                        }
                    }

                    if sessionStillValid && nextIndex < uniqueURLs.count {
                        let nextURL = uniqueURLs[nextIndex]
                        nextIndex += 1
                        group.addTask {
                            await Self.downloadAndIngestSingleRemoteImage(
                                url: nextURL,
                                vault: vault,
                                isLockedCollection: collectionIsLocked,
                                encryptionKey: encKey,
                                vaultKeyManager: keyMgr,
                                policy: policy,
                                customFetcher: customFetcher
                            )
                        }
                    }
                }
            }

            if updatedCount > 0 {
                self.hostDelegate?.vaultSessionScheduleAutomaticSync()
            }
            return updatedCount
        }

        activeRemoteImageHydrationTasks[collectionID] = task
        let offlineObserver = NotificationCenter.default.addObserver(
            forName: .curioOfflineModeDidChange,
            object: policy,
            queue: nil
        ) { _ in
            if policy.isOfflineModeEnabled {
                task.cancel()
            }
        }
        defer {
            NotificationCenter.default.removeObserver(offlineObserver)
        }

        let fetchedCount = await task.value
        if activeRemoteImageHydrationTasks[collectionID] == task {
            activeRemoteImageHydrationTasks.removeValue(forKey: collectionID)
        }
        hydratedSlots += fetchedCount
        return hydratedSlots
    }

    /// Retries or downloads a single field's (or group slot's) pending remote image URL on demand.
    @discardableResult
    public func retryRemoteImageDownload(
        docID: UUID,
        fieldID: UUID,
        groupSlotIndex: Int? = nil,
        policy: CurioPrivacyPolicy = .shared
    ) async -> Bool {
        guard !isClosed,
              !policy.isOfflineModeEnabled,
              let doc = documentsByID[docID],
              let col = collections.first(where: { $0.id == doc.collectionID }),
              isCollectionUnlocked(col) else {
            return false
        }

        let encKey: SymmetricKey?
        do {
            encKey = try resolveStrictEncryptionKey(for: col)
        } catch {
            return false
        }
        guard !col.isLocked || encKey != nil else { return false }

        let rawString: String? = {
            if let slotIdx = groupSlotIndex {
                guard case .group(let items) = doc.values[fieldID], slotIdx >= 0, slotIdx < items.count else {
                    return nil
                }
                if case .text(let s) = items[slotIdx] { return s }
                return nil
            } else {
                if case .text(let s) = doc.values[fieldID] { return s }
                return nil
            }
        }()

        guard let rawString else { return false }
        if let inline = FieldValue.decodeInlineDataImageURI(rawString) {
            guard !col.isLocked || vaultKeyManager.isVaultKeyAvailable,
                  let ref = try? mediaVault.ingestImageData(
                      inline.data,
                      originalFilename: inline.filename,
                      encryptionKeyForLockedCollection: encKey
                  ) else { return false }
            let applied = applySingleSlotMedia(ref, docID: docID, fieldID: fieldID, groupSlotIndex: groupSlotIndex)
            if !applied {
                try? mediaVault.deleteUnreferencedMedia(ref)
            }
            return applied
        }

        guard let url = FieldValue.normalizedRemoteImageURL(from: rawString) else { return false }
        failedRemoteImageErrorsByURL.removeValue(forKey: url.absoluteString)
        activeRemoteImageHydrationCollectionIDs.insert(col.id)
        defer {
            if activeRemoteImageHydrationTasks[col.id] == nil {
                activeRemoteImageHydrationCollectionIDs.remove(col.id)
            }
        }

        let outcome = await Self.downloadAndIngestSingleRemoteImage(
            url: url,
            vault: mediaVault,
            isLockedCollection: col.isLocked,
            encryptionKey: encKey,
            vaultKeyManager: vaultKeyManager,
            policy: policy,
            customFetcher: customRemoteImageFetcher
        )

        let liveCol = collections.first(where: { $0.id == col.id })
        let stillValid = !Task.isCancelled
            && !isClosed
            && !policy.isOfflineModeEnabled
            && (liveCol.map { isCollectionUnlocked($0) && (!$0.isLocked || vaultKeyManager.isVaultKeyAvailable) } ?? false)

        guard stillValid else {
            if let mediaRef = outcome.mediaReference {
                try? mediaVault.deleteUnreferencedMedia(mediaRef)
            }
            return false
        }

        if let mediaRef = outcome.mediaReference {
            failedRemoteImageErrorsByURL.removeValue(forKey: url.absoluteString)
            let ok = applySingleSlotMedia(mediaRef, docID: docID, fieldID: fieldID, groupSlotIndex: groupSlotIndex)
            if ok {
                hostDelegate?.vaultSessionScheduleAutomaticSync()
            } else {
                try? mediaVault.deleteUnreferencedMedia(mediaRef)
            }
            return ok
        } else if !outcome.wasBlockedByOfflineMode, let err = outcome.errorSummary {
            failedRemoteImageErrorsByURL[url.absoluteString] = err
        }
        return false
    }

    /// Downloads and attaches a pasted image URL or `data:image/` URI directly onto a document's `.image` field or cover banner.
    @discardableResult
    public func attachImageFromURLOrDataURI(
        _ rawInput: String,
        to docID: UUID,
        fieldID: UUID? = nil,
        policy: CurioPrivacyPolicy = .shared
    ) async throws -> MediaReference {
        guard !isClosed,
              let doc = documentsByID[docID],
              let col = collections.first(where: { $0.id == doc.collectionID }) else {
            throw CurioSecurityError.vaultLocked
        }
        let encKey = try resolveStrictEncryptionKey(for: col)

        let mediaRef: MediaReference
        if let inline = FieldValue.decodeInlineDataImageURI(rawInput) {
            guard !col.isLocked || (encKey != nil && vaultKeyManager.isVaultKeyAvailable) else {
                throw CurioSecurityError.vaultLocked
            }
            mediaRef = try mediaVault.ingestImageData(
                inline.data,
                originalFilename: inline.filename,
                encryptionKeyForLockedCollection: encKey
            )
        } else if let url = FieldValue.normalizedRemoteImageURL(from: rawInput) {
            let outcome = await Self.downloadAndIngestSingleRemoteImage(
                url: url,
                vault: mediaVault,
                isLockedCollection: col.isLocked,
                encryptionKey: encKey,
                vaultKeyManager: vaultKeyManager,
                policy: policy,
                customFetcher: customRemoteImageFetcher
            )
            if policy.isOfflineModeEnabled || outcome.wasBlockedByOfflineMode {
                if let r = outcome.mediaReference {
                    try? mediaVault.deleteUnreferencedMedia(r)
                }
                throw CurioSecurityError.offlineModeActive
            }
            guard !isClosed,
                  let liveDoc = documentsByID[docID],
                  let liveCol = collections.first(where: { $0.id == liveDoc.collectionID }),
                  isCollectionUnlocked(liveCol),
                  (!liveCol.isLocked || vaultKeyManager.isVaultKeyAvailable) else {
                if let r = outcome.mediaReference {
                    try? mediaVault.deleteUnreferencedMedia(r)
                }
                throw CurioSecurityError.vaultLocked
            }
            if let secErr = outcome.securityError {
                throw secErr
            }
            guard let fetchedRef = outcome.mediaReference else {
                throw CurioSecurityError.invalidImagePayload
            }
            mediaRef = fetchedRef
        } else {
            throw CurioSecurityError.unsafeURL("Clipboard text is not a valid HTTPS image URL.")
        }

        do {
            if fieldID == DocumentRecord.coverBannerEncryptionContextID {
                try setDocumentCoverBanner(mediaRef, for: docID)
            } else if let fieldID {
                try updateDocumentValue(docID: docID, fieldID: fieldID, value: .media(mediaRef))
            } else if let coverField = (fieldsByCollection[col.id] ?? []).first(where: \.isCoverImage)
                        ?? (fieldsByCollection[col.id] ?? []).first(where: { $0.kind == .image }) {
                try updateDocumentValue(docID: docID, fieldID: coverField.id, value: .media(mediaRef))
            } else {
                try setDocumentCoverBanner(mediaRef, for: docID)
            }
            return mediaRef
        } catch {
            try? mediaVault.deleteUnreferencedMedia(mediaRef)
            throw error
        }
    }

    // MARK: - Internal Helpers

    private func collectPendingRemoteImageSlots(
        in collectionID: UUID,
        includeFailed: Bool
    ) -> [PendingRemoteImageSlot] {
        let imageFields = (fieldsByCollection[collectionID] ?? []).filter {
            $0.kind == .image || ($0.kind == .group && $0.configuration.groupItemKind == .image)
        }
        guard !imageFields.isEmpty else { return [] }

        var slots: [PendingRemoteImageSlot] = []
        for doc in documents(in: collectionID) {
            for field in imageFields {
                if field.kind == .image {
                    if case .text(let raw) = doc.values[field.id],
                       let url = FieldValue.normalizedRemoteImageURL(from: raw),
                       (includeFailed || failedRemoteImageErrorsByURL[url.absoluteString] == nil) {
                        slots.append(
                            PendingRemoteImageSlot(
                                docID: doc.id,
                                fieldID: field.id,
                                groupSlotIndex: nil,
                                normalizedURL: url
                            )
                        )
                    }
                } else if case .group(let items) = doc.values[field.id] {
                    for (idx, item) in items.enumerated() {
                        if case .text(let raw) = item,
                           let url = FieldValue.normalizedRemoteImageURL(from: raw),
                           (includeFailed || failedRemoteImageErrorsByURL[url.absoluteString] == nil) {
                            slots.append(
                                PendingRemoteImageSlot(
                                    docID: doc.id,
                                    fieldID: field.id,
                                    groupSlotIndex: idx,
                                    normalizedURL: url
                                )
                            )
                        }
                    }
                }
            }
        }
        return slots
    }

    private func applyHydratedMediaReference(
        _ mediaRef: MediaReference,
        for sourceURL: URL,
        to slots: [PendingRemoteImageSlot]
    ) -> Int {
        let groupedByDoc = Dictionary(grouping: slots, by: \.docID)
        var appliedSlots = 0

        for (docID, docSlots) in groupedByDoc {
            guard var doc = documentsByID[docID],
                  let col = collections.first(where: { $0.id == doc.collectionID }),
                  isCollectionUnlocked(col),
                  (!col.isLocked || vaultKeyManager.isVaultKeyAvailable) else {
                continue
            }
            var editedFields = Set<UUID>()
            var docApplied = 0

            for slot in docSlots {
                if let slotIdx = slot.groupSlotIndex {
                    guard case .group(var items) = doc.values[slot.fieldID],
                          slotIdx >= 0, slotIdx < items.count,
                          case .text(let currentRaw) = items[slotIdx],
                          FieldValue.normalizedRemoteImageURL(from: currentRaw) == sourceURL else {
                        continue
                    }
                    items[slotIdx] = .media(mediaRef)
                    doc.values[slot.fieldID] = .group(items)
                    editedFields.insert(slot.fieldID)
                    docApplied += 1
                } else {
                    guard case .text(let currentRaw) = doc.values[slot.fieldID],
                          FieldValue.normalizedRemoteImageURL(from: currentRaw) == sourceURL else {
                        continue
                    }
                    doc.values[slot.fieldID] = .media(mediaRef)
                    editedFields.insert(slot.fieldID)
                    docApplied += 1
                }
            }

            if !editedFields.isEmpty {
                doc.updatedAt = Date()
                if (try? upsertDocument(doc, editedFieldIDs: editedFields, scheduleSync: false)) != nil {
                    appliedSlots += docApplied
                }
            }
        }
        return appliedSlots
    }

    private func applySingleSlotMedia(
        _ mediaRef: MediaReference,
        docID: UUID,
        fieldID: UUID,
        groupSlotIndex: Int?
    ) -> Bool {
        guard var doc = documentsByID[docID],
              let col = collections.first(where: { $0.id == doc.collectionID }),
              isCollectionUnlocked(col),
              (!col.isLocked || vaultKeyManager.isVaultKeyAvailable) else {
            return false
        }
        if let slotIdx = groupSlotIndex {
            guard case .group(var items) = doc.values[fieldID],
                  slotIdx >= 0, slotIdx < items.count else { return false }
            items[slotIdx] = .media(mediaRef)
            doc.values[fieldID] = .group(items)
        } else {
            doc.values[fieldID] = .media(mediaRef)
        }
        doc.updatedAt = Date()
        return (try? upsertDocument(doc, editedFieldIDs: [fieldID], scheduleSync: false)) != nil
    }

    nonisolated private static func downloadAndIngestSingleRemoteImage(
        url: URL,
        vault: MediaVault,
        isLockedCollection: Bool,
        encryptionKey: SymmetricKey?,
        vaultKeyManager: CurioVaultKeyManager,
        policy: CurioPrivacyPolicy,
        customFetcher: (@Sendable (URL) async throws -> Data)?
    ) async -> RemoteImageFetchOutcome {
        if Task.isCancelled {
            return RemoteImageFetchOutcome(
                url: url,
                mediaReference: nil,
                errorSummary: nil,
                securityError: nil,
                wasBlockedByOfflineMode: false
            )
        }

        if isLockedCollection && (encryptionKey == nil || !vaultKeyManager.isVaultKeyAvailable) {
            return RemoteImageFetchOutcome(
                url: url,
                mediaReference: nil,
                errorSummary: CurioSecurityError.vaultLocked.localizedDescription,
                securityError: .vaultLocked,
                wasBlockedByOfflineMode: false
            )
        }

        if policy.isOfflineModeEnabled {
            policy.recordOutboundAttempt(
                host: url.host?.lowercased() ?? "imported-image",
                method: "GET",
                outcome: "Blocked (Offline Mode)",
                wasBlocked: true
            )
            return RemoteImageFetchOutcome(
                url: url,
                mediaReference: nil,
                errorSummary: nil,
                securityError: .offlineModeActive,
                wasBlockedByOfflineMode: true
            )
        }

        do {
            try NetworkBoundaryGuard.validateOutgoingHTTPSURL(url, resolveDNS: false)
            let data: Data
            if let customFetcher {
                data = try await customFetcher(url)
            } else {
                var req = URLRequest(url: url)
                req.timeoutInterval = 12
                req.setValue(
                    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Curio/2.9 Safari/605.1.15",
                    forHTTPHeaderField: "User-Agent"
                )
                req.setValue(
                    "image/avif,image/webp,image/apng,image/png,image/jpeg,image/*;q=0.9,*/*;q=0.5",
                    forHTTPHeaderField: "Accept"
                )
                let (fetchedData, http) = try await NetworkBoundaryGuard.secureFetch(
                    request: req,
                    policy: policy,
                    timeoutInterval: 12
                )
                guard (200..<300).contains(http.statusCode) else {
                    return RemoteImageFetchOutcome(
                        url: url,
                        mediaReference: nil,
                        errorSummary: "HTTP \(http.statusCode)",
                        securityError: nil,
                        wasBlockedByOfflineMode: false
                    )
                }
                data = fetchedData
            }

            if Task.isCancelled {
                return RemoteImageFetchOutcome(
                    url: url,
                    mediaReference: nil,
                    errorSummary: nil,
                    securityError: nil,
                    wasBlockedByOfflineMode: false
                )
            }
            if policy.isOfflineModeEnabled {
                return RemoteImageFetchOutcome(
                    url: url,
                    mediaReference: nil,
                    errorSummary: nil,
                    securityError: .offlineModeActive,
                    wasBlockedByOfflineMode: true
                )
            }
            if isLockedCollection && (encryptionKey == nil || !vaultKeyManager.isVaultKeyAvailable) {
                return RemoteImageFetchOutcome(
                    url: url,
                    mediaReference: nil,
                    errorSummary: CurioSecurityError.vaultLocked.localizedDescription,
                    securityError: .vaultLocked,
                    wasBlockedByOfflineMode: false
                )
            }

            // Pre-flight 2x2 pixel check BEFORE touching MediaVault so rejecting a 1x1 tracking pixel
            // never unlinks a shared 1x1 swatch already stored under the same SHA-256 (`CURIO-020`).
            let probeOpts: [CFString: Any] = [kCGImageSourceShouldCache: false]
            if let probeSrc = CGImageSourceCreateWithData(data as CFData, probeOpts as CFDictionary),
               CGImageSourceGetCount(probeSrc) > 0,
               let probeProps = CGImageSourceCopyPropertiesAtIndex(probeSrc, 0, nil) as? [CFString: Any] {
                let pw = (probeProps[kCGImagePropertyPixelWidth] as? Int) ?? 0
                let ph = (probeProps[kCGImagePropertyPixelHeight] as? Int) ?? 0
                if pw > 0 && ph > 0 && (pw < 2 || ph < 2) {
                    return RemoteImageFetchOutcome(
                        url: url,
                        mediaReference: nil,
                        errorSummary: "Image too small",
                        securityError: .invalidImagePayload,
                        wasBlockedByOfflineMode: false
                    )
                }
            }

            let rawLeaf = url.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
            let filenameHint = (rawLeaf.isEmpty || rawLeaf == "/") ? "imported-image.jpg" : rawLeaf
            let ref = try vault.ingestImageData(
                data,
                originalFilename: filenameHint,
                encryptionKeyForLockedCollection: encryptionKey
            )
            if ref.width < 2 || ref.height < 2 {
                try? vault.deleteUnreferencedMedia(ref)
                return RemoteImageFetchOutcome(
                    url: url,
                    mediaReference: nil,
                    errorSummary: "Image too small",
                    securityError: .invalidImagePayload,
                    wasBlockedByOfflineMode: false
                )
            }
            return RemoteImageFetchOutcome(
                url: url,
                mediaReference: ref,
                errorSummary: nil,
                securityError: nil,
                wasBlockedByOfflineMode: false
            )
        } catch let secErr as CurioSecurityError where secErr == .offlineModeActive {
            return RemoteImageFetchOutcome(
                url: url,
                mediaReference: nil,
                errorSummary: nil,
                securityError: .offlineModeActive,
                wasBlockedByOfflineMode: true
            )
        } catch let secErr as CurioSecurityError {
            return RemoteImageFetchOutcome(
                url: url,
                mediaReference: nil,
                errorSummary: conciseImageDownloadError(secErr),
                securityError: secErr,
                wasBlockedByOfflineMode: false
            )
        } catch {
            return RemoteImageFetchOutcome(
                url: url,
                mediaReference: nil,
                errorSummary: conciseImageDownloadError(error),
                securityError: nil,
                wasBlockedByOfflineMode: false
            )
        }
    }

    nonisolated private static func conciseImageDownloadError(_ error: Error) -> String {
        if let secErr = error as? CurioSecurityError {
            switch secErr {
            case .invalidImagePayload:
                return "Not a valid image"
            case .responseTooLarge:
                return "Image exceeds size limit"
            case .blockedPrivateAddress:
                return "Blocked non-public host"
            default:
                return secErr.localizedDescription
            }
        }
        let nsErr = error as NSError
        if nsErr.domain == NSURLErrorDomain {
            switch nsErr.code {
            case NSURLErrorTimedOut:
                return "Connection timed out"
            case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost:
                return "Server unreachable"
            case NSURLErrorNotConnectedToInternet:
                return "No internet connection"
            default:
                return "Network error"
            }
        }
        return "Unable to load image"
    }
}
