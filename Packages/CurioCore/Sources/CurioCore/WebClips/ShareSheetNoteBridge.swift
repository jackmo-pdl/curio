import CryptoKit
import Foundation

// MARK: - 1. Share Extension Note Destination & Encrypted Spool Payload

public enum ShareNoteTargetDestination: Codable, Equatable, Sendable {
    case newNote(containerID: UUID?)
    case existingNote(noteID: UUID)
}

public struct ShareNoteDraftPayload: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var destination: ShareNoteTargetDestination
    public var bodyMarkdown: String
    public var sourceURLString: String
    public var sourceTitle: String
    public var imageDatas: [Data]
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        destination: ShareNoteTargetDestination,
        bodyMarkdown: String,
        sourceURLString: String = "",
        sourceTitle: String = "",
        imageDatas: [Data] = [],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.destination = destination
        self.bodyMarkdown = bodyMarkdown
        self.sourceURLString = sourceURLString
        self.sourceTitle = sourceTitle
        self.imageDatas = imageDatas
        self.createdAt = createdAt
    }

    public static func composeNoteMarkdownSegment(
        bodyMarkdown: String,
        sourceURLString: String = "",
        sourceTitle: String = ""
    ) -> String {
        let trimmedBody = bodyMarkdown.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedURL = sourceURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSourceTitle = sourceTitle
            .replacingOccurrences(of: "[", with: "")
            .replacingOccurrences(of: "]", with: "")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        var linkLine = ""
        if !trimmedURL.isEmpty,
           let parsed = URL(string: trimmedURL),
           let scheme = parsed.scheme?.lowercased(),
           (scheme == "https" || scheme == "http"),
           !trimmedBody.contains(trimmedURL) {
            let label: String = {
                if !trimmedSourceTitle.isEmpty && trimmedSourceTitle != trimmedURL {
                    return trimmedSourceTitle
                }
                let domain = WebClipDraftPayload.cleanDomain(from: trimmedURL)
                return domain.isEmpty ? trimmedURL : domain
            }()
            linkLine = "[\(label)](\(trimmedURL))"
        }

        if !linkLine.isEmpty && !trimmedBody.isEmpty {
            return linkLine + "\n\n" + trimmedBody
        }
        if !linkLine.isEmpty {
            return linkLine
        }
        return trimmedBody
    }
}

public struct ShareNoteIngestionOutcome: Sendable {
    public let note: DocumentRecord
    public let container: CollectionSchema
    public let appendedToExistingNote: Bool

    public init(note: DocumentRecord, container: CollectionSchema, appendedToExistingNote: Bool) {
        self.note = note
        self.container = container
        self.appendedToExistingNote = appendedToExistingNote
    }
}

// MARK: - 2. Binary v2 AES-256-GCM App Group Note Spool (`WebClipSpoolQueue`)

private struct BinaryNoteSpoolHeaderMetadata: Codable, Sendable {
    var id: UUID
    var destination: ShareNoteTargetDestination
    var bodyMarkdown: String
    var sourceURLString: String
    var sourceTitle: String
    var createdAt: Date
}

extension WebClipSpoolQueue {
    private static let shareNoteSubdirectory = "PendingShareNotes"
    private static let binaryNoteMagic = Data("CNOT2\0".utf8)

    private static func noteAADBytes(for draftID: UUID) -> Data {
        Data("curio.sharenote.v1.\(draftID.uuidString)".utf8)
    }

    /// Encrypts and writes a `ShareNoteDraftPayload` into the App Group spool (`AES-256-GCM` + authenticated AAD)
    /// using compact binary v2 framing (zero Base64 amplification for shared image attachments).
    public func enqueueNoteDraft(_ draft: ShareNoteDraftPayload) throws {
        lock.lock()
        defer { lock.unlock() }

        guard let baseDir = resolvedContainerDirectory() else {
            throw CurioSecurityError.encryptionFailed
        }
        let spoolDir = baseDir.appendingPathComponent(Self.shareNoteSubdirectory, isDirectory: true)
        try FileManager.default.createDirectory(at: spoolDir, withIntermediateDirectories: true)

        let key = try resolveOrCreateSpoolKey(in: baseDir)
        let meta = BinaryNoteSpoolHeaderMetadata(
            id: draft.id,
            destination: draft.destination,
            bodyMarkdown: draft.bodyMarkdown,
            sourceURLString: draft.sourceURLString,
            sourceTitle: draft.sourceTitle,
            createdAt: draft.createdAt
        )
        let metaJSON = try JSONEncoder().encode(meta)
        let imagesTotalBytes = draft.imageDatas.reduce(0) { $0 + 4 + $1.count }
        var framedPlaintext = Data(capacity: 8 + metaJSON.count + imagesTotalBytes)
        Self.appendNoteBigEndianUInt32(UInt32(metaJSON.count), to: &framedPlaintext)
        framedPlaintext.append(metaJSON)
        Self.appendNoteBigEndianUInt32(UInt32(draft.imageDatas.count), to: &framedPlaintext)
        for img in draft.imageDatas {
            Self.appendNoteBigEndianUInt32(UInt32(img.count), to: &framedPlaintext)
            framedPlaintext.append(img)
        }

        let aad = Self.noteAADBytes(for: draft.id)
        let sealedBox = try AES.GCM.seal(framedPlaintext, using: key, authenticating: aad)
        guard let combined = sealedBox.combined else {
            throw CurioSecurityError.encryptionFailed
        }

        var binaryEnvelope = Data(capacity: Self.binaryNoteMagic.count + 16 + combined.count)
        binaryEnvelope.append(Self.binaryNoteMagic)
        withUnsafeBytes(of: draft.id.uuid) { binaryEnvelope.append(contentsOf: $0) }
        binaryEnvelope.append(combined)

        let fileURL = spoolDir.appendingPathComponent("note-\(draft.id.uuidString).curionotetask")
        try writeProtectedFile(binaryEnvelope, to: fileURL)
        WebClipDarwinNotifier.postClipQueued()
    }

    /// Non-destructively decrypts and inspects all spooled Share Sheet note drafts.
    public func peekNoteDrafts() throws -> [SpooledDraftEntry<ShareNoteDraftPayload>] {
        lock.lock()
        defer { lock.unlock() }

        guard let baseDir = resolvedContainerDirectory() else { return [] }
        let spoolDir = baseDir.appendingPathComponent(Self.shareNoteSubdirectory, isDirectory: true)
        guard FileManager.default.fileExists(atPath: spoolDir.path) else { return [] }

        let files = (try? FileManager.default.contentsOfDirectory(
            at: spoolDir,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]
        ))?.filter { $0.pathExtension == "curionotetask" } ?? []

        guard !files.isEmpty else { return [] }
        let key = try resolveOrCreateSpoolKey(in: baseDir)
        let candidateKeys = candidateDecryptionKeys(primaryKey: key, in: baseDir)

        var entries: [SpooledDraftEntry<ShareNoteDraftPayload>] = []
        for fileURL in files {
            guard let rawData = try? Data(contentsOf: fileURL) else {
                continue
            }
            var matchedPayload: ShareNoteDraftPayload?
            for candidateKey in candidateKeys {
                if let decoded = Self.decodeBinaryNoteEnvelope(rawData, using: candidateKey) {
                    matchedPayload = decoded
                    break
                }
            }
            if let decoded = matchedPayload {
                entries.append(SpooledDraftEntry(fileURL: fileURL, payload: decoded))
            } else {
                quarantineCorruptedSpoolFile(at: fileURL, in: baseDir, reason: "ShareNoteDraftPayload authentication or framing mismatch")
            }
        }

        entries.sort { $0.payload.createdAt < $1.payload.createdAt }
        return entries
    }

    /// Decrypts, returns, and zero-wipes all spooled Share Sheet note drafts in chronological order.
    public func dequeueAllNoteDrafts() throws -> [ShareNoteDraftPayload] {
        let entries = try peekNoteDrafts()
        for entry in entries {
            acknowledgeProcessedSpoolFile(at: entry.fileURL)
        }
        return entries.map(\.payload)
    }

    private static func appendNoteBigEndianUInt32(_ value: UInt32, to data: inout Data) {
        let be = value.bigEndian
        withUnsafeBytes(of: be) { data.append(contentsOf: $0) }
    }

    private static func readNoteBigEndianUInt32(from data: Data, at offset: Int) -> Int? {
        guard offset >= 0, offset + 4 <= data.count else { return nil }
        var raw: UInt32 = 0
        _ = withUnsafeMutableBytes(of: &raw) { dst in
            data.copyBytes(to: dst, from: (data.startIndex + offset)..<(data.startIndex + offset + 4))
        }
        return Int(UInt32(bigEndian: raw))
    }

    private static func readNoteUUID(from data: Data, at offset: Int) -> UUID? {
        guard offset >= 0, offset + 16 <= data.count else { return nil }
        var uuidBytes: uuid_t = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
        _ = withUnsafeMutableBytes(of: &uuidBytes) { dst in
            data.copyBytes(to: dst, from: (data.startIndex + offset)..<(data.startIndex + offset + 16))
        }
        return UUID(uuid: uuidBytes)
    }

    private static func decodeBinaryNoteEnvelope(_ rawData: Data, using key: SymmetricKey) -> ShareNoteDraftPayload? {
        let headerLen = binaryNoteMagic.count + 16
        guard rawData.count > headerLen + 28,
              rawData.prefix(binaryNoteMagic.count) == binaryNoteMagic,
              let draftID = readNoteUUID(from: rawData, at: binaryNoteMagic.count) else {
            return nil
        }
        let combined = rawData.subdata(in: (rawData.startIndex + headerLen)..<rawData.endIndex)
        let aad = noteAADBytes(for: draftID)
        guard let box = try? AES.GCM.SealedBox(combined: combined),
              let clear = try? AES.GCM.open(box, using: key, authenticating: aad),
              let metaLen = readNoteBigEndianUInt32(from: clear, at: 0),
              metaLen > 0,
              8 + metaLen <= clear.count else {
            return nil
        }
        let metaData = clear.subdata(in: 4..<(4 + metaLen))
        guard let meta = try? JSONDecoder().decode(BinaryNoteSpoolHeaderMetadata.self, from: metaData),
              meta.id == draftID else {
            return nil
        }
        var cursor = 4 + metaLen
        guard let imgCount = readNoteBigEndianUInt32(from: clear, at: cursor), imgCount >= 0, imgCount <= 64 else {
            return nil
        }
        cursor += 4
        var images: [Data] = []
        images.reserveCapacity(imgCount)
        for _ in 0..<imgCount {
            guard let imgLen = readNoteBigEndianUInt32(from: clear, at: cursor),
                  imgLen >= 0,
                  cursor + 4 + imgLen <= clear.count else {
                return nil
            }
            cursor += 4
            images.append(clear.subdata(in: cursor..<(cursor + imgLen)))
            cursor += imgLen
        }
        guard cursor == clear.count else { return nil }
        return ShareNoteDraftPayload(
            id: meta.id,
            destination: meta.destination,
            bodyMarkdown: meta.bodyMarkdown,
            sourceURLString: meta.sourceURLString,
            sourceTitle: meta.sourceTitle,
            imageDatas: images,
            createdAt: meta.createdAt
        )
    }
}

// MARK: - 3. `CurioVaultSessionStore` Note Catalog Export & Note Draft Ingestion

extension CurioVaultSessionStore {
    internal static let maxMirroredShareNotes = 150

    internal func buildShareTargetNoteCatalogEntries() -> (
        containers: [ShareTargetNoteContainerDescriptor],
        existingNotes: [ShareTargetExistingNoteDescriptor]
    ) {
        var containers: [ShareTargetNoteContainerDescriptor] = []

        func containerIsAtCap(_ containerID: UUID) -> Bool {
            guard let delegate = hostDelegate else { return false }
            return !delegate.vaultSessionCanInsertDocuments(
                currentCountInCollection: totalDocumentCount(in: containerID),
                adding: 1
            )
        }

        if let existingQuick = collections.first(where: { $0.containerKind == .quickNotesInbox }) {
            if !existingQuick.isLocked && existingQuick.effectiveShortcutsPolicy != .disabled {
                containers.append(
                    ShareTargetNoteContainerDescriptor(
                        id: existingQuick.id,
                        name: existingQuick.name,
                        iconName: existingQuick.iconName,
                        accentHex: existingQuick.accentHex,
                        isQuickNotesInbox: true,
                        sortOrder: -1000,
                        isAtFreeTierCap: containerIsAtCap(existingQuick.id)
                    )
                )
            }
        } else {
            // Always advertise Quick Notes even before first launch initialization so sharing works immediately.
            containers.append(
                ShareTargetNoteContainerDescriptor(
                    id: NotesCollectionSpec.quickNotesCollectionID,
                    name: "Quick Notes",
                    iconName: "note.text",
                    accentHex: CurioSemanticAccentHex.quickNotes,
                    isQuickNotesInbox: true,
                    sortOrder: -1000
                )
            )
        }

        let unlockedNotebooks = collections
            .filter { col in
                col.containerKind == .notebook
                    && !col.isLocked
                    && col.effectiveShortcutsPolicy != .disabled
            }
            .sorted { $0.sortOrder < $1.sortOrder }

        for nb in unlockedNotebooks {
            containers.append(
                ShareTargetNoteContainerDescriptor(
                    id: nb.id,
                    name: nb.name,
                    iconName: nb.iconName,
                    accentHex: nb.accentHex,
                    isQuickNotesInbox: false,
                    sortOrder: nb.sortOrder,
                    isAtFreeTierCap: containerIsAtCap(nb.id)
                )
            )
        }

        let eligibleContainerMap = Dictionary(uniqueKeysWithValues: containers.map { ($0.id, $0) })
        var candidateNotes: [(doc: DocumentRecord, container: ShareTargetNoteContainerDescriptor)] = []
        for docID in orderedDocumentIDs {
            guard !ephemeralNewNoteIDs.contains(docID),
                  let doc = documentsByID[docID],
                  let containerDesc = eligibleContainerMap[doc.collectionID] else {
                continue
            }
            if isNoteCompletelyEmpty(docID) {
                continue
            }
            candidateNotes.append((doc, containerDesc))
        }

        candidateNotes.sort { $0.doc.updatedAt > $1.doc.updatedAt }

        var noteDescriptors: [ShareTargetExistingNoteDescriptor] = []
        noteDescriptors.reserveCapacity(min(candidateNotes.count, Self.maxMirroredShareNotes))

        for item in candidateNotes.prefix(Self.maxMirroredShareNotes) {
            let payload = readNotePayload(for: item.doc)
            let previewLines = CurioNoteMarkdownEngine
                .cleanListDisplayPreview(from: payload.bodyMarkdown, maxLines: 2)
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let snippetLine: String = {
                guard let first = previewLines.first else { return "" }
                if first == payload.title || first.hasPrefix(payload.title) {
                    return previewLines.count > 1 ? previewLines[1] : ""
                }
                return first
            }()
            let clampedSnippet = snippetLine.count > 90
                ? String(snippetLine.prefix(90)) + "…"
                : snippetLine

            noteDescriptors.append(
                ShareTargetExistingNoteDescriptor(
                    id: item.doc.id,
                    containerID: item.container.id,
                    containerName: item.container.name,
                    containerIconName: item.container.iconName,
                    title: payload.title,
                    previewSnippet: clampedSnippet,
                    updatedAt: item.doc.updatedAt
                )
            )
        }

        return (containers, noteDescriptors)
    }

    /// Ingests a single `ShareNoteDraftPayload` into either a new unlocked note or an existing unlocked note.
    @discardableResult
    public func ingestShareNoteDraft(
        _ draft: ShareNoteDraftPayload,
        scheduleSync: Bool = true,
        notifyFreeTierDelegate: Bool = true
    ) throws -> ShareNoteIngestionOutcome {
        let addition = ShareNoteDraftPayload.composeNoteMarkdownSegment(
            bodyMarkdown: draft.bodyMarkdown,
            sourceURLString: draft.sourceURLString,
            sourceTitle: draft.sourceTitle
        )

        if case .existingNote(let targetNoteID) = draft.destination,
           let existingDoc = documentsByID[targetNoteID],
           let targetCol = collections.first(where: { $0.id == existingDoc.collectionID }),
           targetCol.containerKind.isNoteContainer,
           !targetCol.isLocked,
           targetCol.effectiveShortcutsPolicy != .disabled {
            let current = readNotePayload(for: existingDoc)
            let nextBody: String
            if addition.isEmpty {
                nextBody = current.bodyMarkdown
            } else if current.bodyMarkdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                nextBody = addition
            } else {
                nextBody = current.bodyMarkdown.trimmingCharacters(in: .newlines) + "\n\n" + addition
            }

            let hasImages = !draft.imageDatas.isEmpty
            _ = try updateNoteContent(
                noteID: existingDoc.id,
                bodyMarkdown: nextBody,
                scheduleSync: !hasImages && scheduleSync
            )

            for (idx, imgData) in draft.imageDatas.enumerated() {
                let isLastImage = (idx == draft.imageDatas.count - 1)
                _ = try? attachImageDataToNote(
                    imgData,
                    filename: "shared-note-image-\(idx + 1).jpg",
                    noteID: existingDoc.id,
                    scheduleSync: isLastImage && scheduleSync
                )
            }

            let refreshed = documentsByID[existingDoc.id] ?? existingDoc
            return ShareNoteIngestionOutcome(
                note: refreshed,
                container: targetCol,
                appendedToExistingNote: true
            )
        }

        // Create a new note (in the requested unlocked container, or Quick Notes fallback if locked/deleted/unspecified)
        let targetContainer: CollectionSchema = try {
            if case .newNote(let requestedID) = draft.destination,
               let requestedID,
               requestedID != NotesCollectionSpec.quickNotesCollectionID,
               let existing = collections.first(where: { $0.id == requestedID }),
               existing.containerKind.isNoteContainer,
               !existing.isLocked,
               existing.effectiveShortcutsPolicy != .disabled {
                return existing
            }
            return try ensureQuickNotesInitialized(seedStarterNoteIfFirstTime: false, scheduleSync: false)
        }()

        if let alreadyCreated = documentsByID[draft.id] {
            return ShareNoteIngestionOutcome(
                note: alreadyCreated,
                container: targetContainer,
                appendedToExistingNote: false
            )
        }

        let currentCount = totalDocumentCount(in: targetContainer.id)
        if let delegate = hostDelegate,
           !delegate.vaultSessionCanInsertDocuments(currentCountInCollection: currentCount, adding: 1) {
            if notifyFreeTierDelegate {
                delegate.vaultSessionDidHitFreeTierLimit()
            }
            throw NSError(
                domain: "CurioNotes",
                code: 402,
                userInfo: [NSLocalizedDescriptionKey: "Free tier limit reached in \(targetContainer.name)."]
            )
        }

        guard let nf = resolvedNoteFields(for: targetContainer.id) else {
            throw NSError(
                domain: "CurioNotes",
                code: 500,
                userInfo: [NSLocalizedDescriptionKey: "Missing canonical fields on note container."]
            )
        }

        let resolvedTitle = CurioNoteTitleEngine.resolvedStoredTitle(
            explicitTitle: nil,
            bodyMarkdown: addition
        )
        let mentions = resolveNoteMentions(in: addition)
        var linkedIDs: [UUID] = []
        var seen = Set<UUID>()
        for id in mentions.compactMap(\.resolvedDocumentID) where documentsByID[id] != nil && seen.insert(id).inserted {
            linkedIDs.append(id)
        }

        var values: [UUID: FieldValue] = [
            nf.titleFieldID: .text(resolvedTitle),
            nf.bodyFieldID: .text(addition)
        ]
        if let linksID = nf.linkedDocumentsFieldID, !linkedIDs.isEmpty {
            values[linksID] = .documentRefs(linkedIDs)
        }

        let hasImages = !draft.imageDatas.isEmpty
        let record = DocumentRecord(
            id: draft.id,
            collectionID: targetContainer.id,
            isFavorite: false,
            createdAt: draft.createdAt,
            updatedAt: draft.createdAt,
            values: values
        )
        var savedNote = try upsertDocument(
            record,
            editedFieldIDs: Set(values.keys),
            scheduleSync: !hasImages && scheduleSync
        )

        for (idx, imgData) in draft.imageDatas.enumerated() {
            let isLastImage = (idx == draft.imageDatas.count - 1)
            _ = try? attachImageDataToNote(
                imgData,
                filename: "shared-note-image-\(idx + 1).jpg",
                noteID: savedNote.id,
                scheduleSync: isLastImage && scheduleSync
            )
        }
        savedNote = documentsByID[savedNote.id] ?? savedNote

        return ShareNoteIngestionOutcome(
            note: savedNote,
            container: targetContainer,
            appendedToExistingNote: false
        )
    }

    /// Drains all encrypted `ShareNoteDraftPayload` items queued by the Share Extension.
    /// Isolates per-entry errors (`SEC-22`) and zero-wipes each spooled `.curionotetask` file strictly AFTER SQLite persistence commits.
    @discardableResult
    public func drainPendingShareNoteSpool(
        queue: WebClipSpoolQueue = .shared
    ) throws -> [ShareNoteIngestionOutcome] {
        queue.drainShareExtensionAuditEntries()
        let entries = try queue.peekNoteDrafts()
        guard !entries.isEmpty else { return [] }

        var outcomes: [ShareNoteIngestionOutcome] = []
        outcomes.reserveCapacity(entries.count)
        var firstError: Error?
        var shouldNotifyFreeTierOnce = false

        for entry in entries {
            do {
                let outcome = try ingestShareNoteDraft(
                    entry.payload,
                    scheduleSync: false,
                    notifyFreeTierDelegate: false
                )
                queue.acknowledgeProcessedSpoolFile(at: entry.fileURL)
                notifiedFreeTierBlockedSpoolEntryIDs.remove(entry.payload.id)
                outcomes.append(outcome)
            } catch {
                if firstError == nil {
                    firstError = error
                }
                let nsErr = error as NSError
                if nsErr.code == 402 {
                    if notifiedFreeTierBlockedSpoolEntryIDs.insert(entry.payload.id).inserted {
                        shouldNotifyFreeTierOnce = true
                    }
                }
            }
        }

        if shouldNotifyFreeTierOnce {
            hostDelegate?.vaultSessionDidHitFreeTierLimit()
        }
        if !outcomes.isEmpty {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
            syncShareTargetCatalogToSpool(queue: queue)
            return outcomes
        }
        if let firstError {
            throw firstError
        }
        return []
    }
}
