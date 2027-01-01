import Foundation

// MARK: - Unified Collection Item Linked Notes Engine (Existing-Note Picker, Inline Rich Composer & Page Body Promotion)

public struct CurioLinkableNoteSummary: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let note: DocumentRecord
    public let containerID: UUID
    public let containerName: String
    public let containerIconName: String
    public let containerIsLocked: Bool
    public let title: String
    public let snippet: String
    public let checklistStats: CurioNoteChecklistStats
    public let isAlreadyLinked: Bool

    public init(
        note: DocumentRecord,
        containerID: UUID,
        containerName: String,
        containerIconName: String,
        containerIsLocked: Bool,
        title: String,
        snippet: String,
        checklistStats: CurioNoteChecklistStats,
        isAlreadyLinked: Bool
    ) {
        self.id = note.id
        self.note = note
        self.containerID = containerID
        self.containerName = containerName
        self.containerIconName = containerIconName
        self.containerIsLocked = containerIsLocked
        self.title = title
        self.snippet = snippet
        self.checklistStats = checklistStats
        self.isAlreadyLinked = isAlreadyLinked
    }
}

public struct CurioLinkedNoteInlineDisplay: Hashable, Sendable {
    public let markdown: String
    /// Number of leading lines stripped from the note's stored `bodyMarkdown` so inline checklist toggles map 1:1 back to the note line index.
    public let lineIndexOffset: Int
    public let snippet: String
    public let checklistStats: CurioNoteChecklistStats

    public init(
        markdown: String,
        lineIndexOffset: Int,
        snippet: String,
        checklistStats: CurioNoteChecklistStats
    ) {
        self.markdown = markdown
        self.lineIndexOffset = lineIndexOffset
        self.snippet = snippet
        self.checklistStats = checklistStats
    }
}

extension CurioVaultSessionStore {
    /// Returns unlocked Quick Notes and Notebook pages available to link to `targetDocumentID`, optionally filtered by `query`.
    public func linkableNotesForDocument(
        _ targetDocumentID: UUID,
        matching query: String = ""
    ) -> [CurioLinkableNoteSummary] {
        let unlockedNoteContainers = Dictionary(
            uniqueKeysWithValues: collections
                .filter { $0.containerKind.isNoteContainer && isCollectionUnlocked($0) }
                .map { ($0.id, $0) }
        )
        guard !unlockedNoteContainers.isEmpty else { return [] }

        let currentlyLinkedIDs = Set(notesMentioningDocument(targetDocumentID).map(\.id))
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        var candidateNotes: [(note: DocumentRecord, container: CollectionSchema)] = []
        for docID in orderedDocumentIDs where docID != targetDocumentID {
            guard let note = documentsByID[docID],
                  let container = unlockedNoteContainers[note.collectionID] else {
                continue
            }
            candidateNotes.append((note, container))
        }

        // Most recently updated notes first so active notes surface immediately in the picker.
        candidateNotes.sort { lhs, rhs in
            if lhs.note.updatedAt != rhs.note.updatedAt {
                return lhs.note.updatedAt > rhs.note.updatedAt
            }
            return lhs.note.createdAt > rhs.note.createdAt
        }

        var summaries: [CurioLinkableNoteSummary] = []
        for entry in candidateNotes {
            let payload = readNotePayload(for: entry.note)
            let display = linkedNoteInlineDisplay(for: entry.note, excludingSelfLinkTo: targetDocumentID)
            let isLinked = currentlyLinkedIDs.contains(entry.note.id)

            if !trimmedQuery.isEmpty {
                let matchesTitle = payload.title.lowercased().contains(trimmedQuery)
                let matchesBody = display.markdown.lowercased().contains(trimmedQuery)
                let matchesContainer = entry.container.name.lowercased().contains(trimmedQuery)
                let matchesTags = payload.tags.contains { $0.lowercased().contains(trimmedQuery) }
                guard matchesTitle || matchesBody || matchesContainer || matchesTags else {
                    continue
                }
            }

            summaries.append(
                CurioLinkableNoteSummary(
                    note: entry.note,
                    containerID: entry.container.id,
                    containerName: entry.container.name,
                    containerIconName: entry.container.iconName,
                    containerIsLocked: entry.container.isLocked,
                    title: payload.title,
                    snippet: display.snippet,
                    checklistStats: display.checklistStats,
                    isAlreadyLinked: isLinked
                )
            )
        }
        return summaries
    }

    /// Computes a clean inline preview and checklist stats for `note` when displayed on `targetDocumentID`'s detail page,
    /// stripping redundant leading/trailing self-reference lines (`[[card:...]]` or `Linked to [[...]]` pointing to `targetDocumentID`)
    /// while tracking `lineIndexOffset` so inline checklist toggling mutates the exact underlying line in `note`.
    public func linkedNoteInlineDisplay(
        for note: DocumentRecord,
        excludingSelfLinkTo targetDocumentID: UUID
    ) -> CurioLinkedNoteInlineDisplay {
        let latestNote = documentsByID[note.id] ?? note
        let payload = readNotePayload(for: latestNote)
        let rawLines = payload.bodyMarkdown.components(separatedBy: "\n")

        var startIdx = 0
        while startIdx < rawLines.count {
            let trimmed = rawLines[startIdx].trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                if startIdx > 0 {
                    startIdx += 1
                    continue
                }
                break
            }
            if isStandaloneSelfBacklinkLine(trimmed, targetDocumentID: targetDocumentID) {
                startIdx += 1
                continue
            }
            break
        }

        var endIdx = rawLines.count
        while endIdx > startIdx {
            let trimmed = rawLines[endIdx - 1].trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                endIdx -= 1
                continue
            }
            if isStandaloneSelfBacklinkLine(trimmed, targetDocumentID: targetDocumentID) {
                endIdx -= 1
                continue
            }
            break
        }

        let slicedMarkdown: String
        if startIdx < endIdx {
            slicedMarkdown = Array(rawLines[startIdx..<endIdx]).joined(separator: "\n")
        } else {
            slicedMarkdown = ""
        }

        let stats = CurioNoteMarkdownEngine.checklistStats(in: slicedMarkdown)
        let snippet = CurioNoteMarkdownEngine.cleanPreviewSnippet(from: slicedMarkdown, maxLength: 96)
        return CurioLinkedNoteInlineDisplay(
            markdown: slicedMarkdown,
            lineIndexOffset: startIdx,
            snippet: snippet,
            checklistStats: stats
        )
    }

    /// Creates a new Linked Note directly from the inline Craft/Notion-style Rich Text / Markdown composer on a collection item,
    /// enforcing `SEC-06` lock-boundary redaction when a protected item links into an unlocked note container.
    @discardableResult
    public func createLinkedNoteFromInlineComposer(
        for targetDocumentID: UUID,
        markdown: String,
        explicitTitle: String? = nil,
        in containerID: UUID? = nil,
        embedPreviewCard: Bool = true,
        scheduleSync: Bool = true
    ) throws -> DocumentRecord {
        guard let targetDoc = documentsByID[targetDocumentID],
              let targetCol = collections.first(where: { $0.id == targetDoc.collectionID }) else {
            throw NSError(domain: "CurioNotes", code: 404, userInfo: [NSLocalizedDescriptionKey: "Source document not found."])
        }
        guard isCollectionUnlocked(targetCol) else {
            throw CurioSecurityError.vaultLocked
        }

        let trimmedMarkdown = markdown.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedMarkdown.isEmpty {
            return try createLinkedNote(
                for: targetDocumentID,
                in: containerID,
                embedPreviewCard: embedPreviewCard,
                scheduleSync: scheduleSync
            )
        }

        // SEC-06: Prefer an unlocked Protected Notebook automatically when `containerID == nil` and `targetCol.isLocked`.
        let resolvedDestinationID: UUID? = {
            if let containerID {
                return containerID
            }
            if targetCol.isLocked,
               let protectedNotebook = collections.first(where: {
                   $0.containerKind.isNoteContainer && $0.isLocked && isCollectionUnlocked($0)
               }) {
                return protectedNotebook.id
            }
            return nil
        }()
        let destinationIsProtected: Bool = {
            if let resolvedDestinationID,
               let destCol = collections.first(where: { $0.id == resolvedDestinationID }) {
                return destCol.isLocked
            }
            return false
        }()

        let colFields = fieldsByCollection[targetDoc.collectionID] ?? []
        let docTitle = targetDoc.primaryTitle(fields: colFields)
        let shouldRedactPlaintextTitle = targetCol.isLocked && !destinationIsProtected

        let token: String = {
            if embedPreviewCard {
                return shouldRedactPlaintextTitle
                    ? CurioNoteMarkdownEngine.makeRedactedProtectedDocumentCardBlockToken(shortID: targetDoc.shortID)
                    : CurioNoteMarkdownEngine.makeDocumentCardBlockToken(title: docTitle, shortID: targetDoc.shortID)
            }
            return shouldRedactPlaintextTitle
                ? CurioNoteMarkdownEngine.makeRedactedProtectedDocumentToken(shortID: targetDoc.shortID)
                : CurioNoteMarkdownEngine.makeWikiLinkToken(title: docTitle, shortID: targetDoc.shortID)
        }()

        let cleanExplicit = explicitTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let derivedFromComposer = CurioNoteTitleEngine.deriveTitle(fromBodyMarkdown: trimmedMarkdown)
        let resolvedTitle: String
        if !cleanExplicit.isEmpty {
            resolvedTitle = cleanExplicit
        } else if !derivedFromComposer.isEmpty {
            resolvedTitle = derivedFromComposer
        } else {
            resolvedTitle = shouldRedactPlaintextTitle
                ? "Notes: Protected Item (\(targetDoc.shortID))"
                : "Notes: \(docTitle)"
        }

        let alreadyReferencesTarget = markdownContainsReference(to: targetDoc, in: trimmedMarkdown)
        let fullBody: String
        if alreadyReferencesTarget {
            fullBody = trimmedMarkdown
        } else if embedPreviewCard {
            fullBody = "\(token)\n\n\(trimmedMarkdown)"
        } else {
            fullBody = "\(trimmedMarkdown)\n\nLinked to \(token)"
        }

        let createdNote = try createNote(
            in: resolvedDestinationID,
            title: resolvedTitle,
            bodyMarkdown: fullBody,
            tags: ["Reference"],
            explicitLinkedDocumentIDs: [targetDoc.id],
            scheduleSync: scheduleSync
        )
        syncDocumentBarcodesToSavedStudio(documentID: targetDoc.id)
        return createdNote
    }

    /// Unlinks `targetDocumentID` from `noteID` without deleting the note, cleanly removing backlink tokens and `.documentRefs` entries
    /// so subsequent edits to the note do not re-attach the unlinked document.
    @discardableResult
    public func unlinkDocumentFromNote(
        noteID: UUID,
        targetDocumentID: UUID,
        scheduleSync: Bool = true
    ) throws -> DocumentRecord {
        guard var existingNote = documentsByID[noteID],
              let noteCol = collections.first(where: { $0.id == existingNote.collectionID }) else {
            throw NSError(domain: "CurioNotes", code: 404, userInfo: [NSLocalizedDescriptionKey: "Note not found."])
        }
        guard isCollectionUnlocked(noteCol) else {
            throw CurioSecurityError.vaultLocked
        }
        guard let nf = resolvedNoteFields(for: noteCol.id) else {
            return existingNote
        }

        let payload = readNotePayload(for: existingNote)
        let strippedBody = strippingReferences(toDocumentID: targetDocumentID, from: payload.bodyMarkdown)

        var editedFields = Set<UUID>()
        if strippedBody != payload.bodyMarkdown {
            existingNote.values[nf.bodyFieldID] = .text(strippedBody)
            editedFields.insert(nf.bodyFieldID)
        }

        if let linksID = nf.linkedDocumentsFieldID {
            let remaining = payload.linkedDocumentIDs.filter { $0 != targetDocumentID }
            existingNote.values[linksID] = remaining.isEmpty ? .empty : .documentRefs(remaining)
            editedFields.insert(linksID)
        }

        guard !editedFields.isEmpty else {
            return existingNote
        }
        existingNote.updatedAt = Date()
        return try upsertDocument(existingNote, editedFieldIDs: editedFields, scheduleSync: scheduleSync)
    }

    /// Converts an item's legacy/OCR/lending `pageBodyMarkdown` into a Linked Note and clears `pageBodyMarkdown` so notes live in one unified place.
    @discardableResult
    public func promoteDocumentPageBodyToLinkedNote(
        for targetDocumentID: UUID,
        in containerID: UUID? = nil,
        embedPreviewCard: Bool = true,
        scheduleSync: Bool = true
    ) throws -> DocumentRecord? {
        guard let targetDoc = documentsByID[targetDocumentID],
              let pageBody = targetDoc.normalizedPageBodyMarkdown,
              !pageBody.isEmpty else {
            return nil
        }
        let created = try createLinkedNoteFromInlineComposer(
            for: targetDocumentID,
            markdown: pageBody,
            in: containerID,
            embedPreviewCard: embedPreviewCard,
            scheduleSync: false
        )
        _ = try updateDocumentPageBody(nil, for: targetDocumentID, scheduleSync: scheduleSync)
        return created
    }

    /// Toggles a checklist item inside `noteID` at `previewLineIndex` (offset by `lineIndexOffset` from `linkedNoteInlineDisplay`).
    @discardableResult
    public func toggleLinkedNoteChecklistLine(
        noteID: UUID,
        previewLineIndex: Int,
        lineIndexOffset: Int = 0,
        scheduleSync: Bool = true
    ) throws -> DocumentRecord? {
        guard let note = documentsByID[noteID],
              let noteCol = collections.first(where: { $0.id == note.collectionID }),
              isCollectionUnlocked(noteCol) else {
            return nil
        }
        let payload = readNotePayload(for: note)
        let targetLine = previewLineIndex + max(0, lineIndexOffset)
        let nextBody = CurioRichTextEngine.toggleChecklist(in: payload.bodyMarkdown, atLineIndex: targetLine)
        guard nextBody != payload.bodyMarkdown else {
            return note
        }
        return try updateNoteContent(
            noteID: noteID,
            bodyMarkdown: nextBody,
            additionalLinkedDocumentIDs: payload.linkedDocumentIDs,
            scheduleSync: scheduleSync
        )
    }

    /// Resolves the default destination container (`nil` for Quick Notes, or an unlocked Protected Notebook ID when `collection.isLocked` per `SEC-06`).
    public func defaultLinkedNoteDestinationContainerID(for collection: CollectionSchema) -> UUID? {
        guard collection.isLocked else { return nil }
        return collections.first(where: {
            $0.containerKind.isNoteContainer && $0.isLocked && isCollectionUnlocked($0)
        })?.id
    }

    // MARK: - Private Token Matching & Unlink Helpers

    private func tokenMatchesDocument(_ rawTokenEntry: (rawToken: String, title: String, qualifier: String?), targetDocumentID: UUID) -> Bool {
        if let targetDoc = documentsByID[targetDocumentID] {
            if let qual = rawTokenEntry.qualifier?.trimmingCharacters(in: .whitespacesAndNewlines), !qual.isEmpty {
                if let uuid = UUID(uuidString: qual), uuid == targetDocumentID {
                    return true
                }
                if qual.caseInsensitiveCompare(targetDoc.shortID) == .orderedSame {
                    return true
                }
            }
        }
        let mentions = resolveNoteMentions(in: rawTokenEntry.rawToken)
        return mentions.contains { $0.resolvedDocumentID == targetDocumentID }
    }

    private func markdownContainsReference(to targetDoc: DocumentRecord, in markdown: String) -> Bool {
        let tokens = CurioNoteMarkdownEngine.extractWikiLinkTokens(from: markdown)
        return tokens.contains { tokenMatchesDocument($0, targetDocumentID: targetDoc.id) }
    }

    private func isStandaloneSelfBacklinkLine(_ trimmedLine: String, targetDocumentID: UUID) -> Bool {
        let tokens = CurioNoteMarkdownEngine.extractWikiLinkTokens(from: trimmedLine)
        guard tokens.count == 1, tokenMatchesDocument(tokens[0], targetDocumentID: targetDocumentID) else {
            return false
        }
        let rawToken = tokens[0].rawToken
        if trimmedLine == rawToken {
            return true
        }
        let lower = trimmedLine.lowercased()
        if lower == "linked to \(rawToken.lowercased())" || lower == "linked to: \(rawToken.lowercased())" {
            return true
        }
        return false
    }

    private func strippingReferences(toDocumentID targetDocumentID: UUID, from bodyMarkdown: String) -> String {
        let lines = bodyMarkdown.components(separatedBy: "\n")
        var outputLines: [String] = []

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && isStandaloneSelfBacklinkLine(trimmed, targetDocumentID: targetDocumentID) {
                continue
            }

            let tokens = CurioNoteMarkdownEngine.extractWikiLinkTokens(from: line)
            let matchingTokens = tokens.filter { tokenMatchesDocument($0, targetDocumentID: targetDocumentID) }
            if matchingTokens.isEmpty {
                outputLines.append(line)
            } else {
                var updatedLine = line
                for token in matchingTokens {
                    let replacement = token.title.trimmingCharacters(in: .whitespacesAndNewlines)
                    updatedLine = updatedLine.replacingOccurrences(of: token.rawToken, with: replacement)
                }
                outputLines.append(updatedLine)
            }
        }

        // Collapse 3+ consecutive blank lines left behind when a standalone card/link line was removed.
        var collapsed: [String] = []
        var consecutiveBlanks = 0
        for line in outputLines {
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                consecutiveBlanks += 1
                if consecutiveBlanks <= 1 {
                    collapsed.append("")
                }
            } else {
                consecutiveBlanks = 0
                collapsed.append(line)
            }
        }
        return collapsed
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
