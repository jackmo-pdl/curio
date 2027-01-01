import Foundation

// MARK: - 1. Inline Document Preview Card Reference & Live Snapshot Models

public struct CurioNoteDocumentCardRef: Hashable, Sendable, Codable {
    public var fallbackTitle: String
    public var qualifier: String?
    public var isRedactedProtected: Bool

    public init(
        fallbackTitle: String,
        qualifier: String? = nil,
        isRedactedProtected: Bool = false
    ) {
        self.fallbackTitle = fallbackTitle
        self.qualifier = qualifier
        self.isRedactedProtected = isRedactedProtected
    }

    public var serializedBlockToken: String {
        if isRedactedProtected, let qualifier, !qualifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return CurioNoteMarkdownEngine.makeRedactedProtectedDocumentCardBlockToken(shortID: qualifier)
        }
        return CurioNoteMarkdownEngine.makeDocumentCardBlockToken(title: fallbackTitle, shortID: qualifier)
    }

    public var serializedInlineWikiLinkToken: String {
        if isRedactedProtected, let qualifier, !qualifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return CurioNoteMarkdownEngine.makeRedactedProtectedDocumentToken(shortID: qualifier)
        }
        return CurioNoteMarkdownEngine.makeWikiLinkToken(title: fallbackTitle, shortID: qualifier)
    }
}

public struct CurioNoteDocumentCardFieldPreview: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var label: String
    public var valueText: String
    public var kind: FieldKind

    public init(id: UUID, label: String, valueText: String, kind: FieldKind) {
        self.id = id
        self.label = label
        self.valueText = valueText
        self.kind = kind
    }
}

public enum CurioNoteDocumentCardResolutionState: Hashable, Sendable {
    case resolved(
        documentID: UUID,
        collectionID: UUID,
        shortID: String,
        title: String,
        collectionName: String,
        collectionIconName: String,
        accentHex: String,
        isFavorite: Bool,
        thumbnailMedia: MediaReference?,
        fieldPreviews: [CurioNoteDocumentCardFieldPreview],
        updatedAt: Date
    )
    case lockedVault(
        collectionID: UUID?,
        collectionName: String?,
        shortID: String?
    )
    case offlineHiddenWebClip(
        title: String
    )
    case missing(
        fallbackTitle: String,
        qualifier: String?
    )
}

// MARK: - 1B. Embedded Filtered Collection / Saved View Models (`Step 4B`)

public enum CurioNoteEmbeddedViewDisplayStyle: String, CaseIterable, Hashable, Sendable, Codable, Identifiable {
    case table
    case cards

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .table: return "Table"
        case .cards: return "Cards"
        }
    }

    public var systemImage: String {
        switch self {
        case .table: return "tablecells"
        case .cards: return "rectangle.grid.1x2"
        }
    }
}

public struct CurioNoteEmbeddedViewRef: Hashable, Sendable, Codable {
    public var collectionID: UUID
    public var savedViewID: UUID?
    public var displayStyle: CurioNoteEmbeddedViewDisplayStyle
    public var rowLimit: Int
    public var filterQuery: String

    public init(
        collectionID: UUID,
        savedViewID: UUID? = nil,
        displayStyle: CurioNoteEmbeddedViewDisplayStyle = .table,
        rowLimit: Int = 5,
        filterQuery: String = ""
    ) {
        self.collectionID = collectionID
        self.savedViewID = savedViewID
        self.displayStyle = displayStyle
        self.rowLimit = min(50, max(3, rowLimit))
        self.filterQuery = Self.sanitizeFilterQuery(filterQuery)
    }

    public static func sanitizeFilterQuery(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "[[", with: "")
            .replacingOccurrences(of: "]]", with: "")
            .replacingOccurrences(of: "|", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var serializedBlockToken: String {
        CurioNoteMarkdownEngine.makeEmbeddedViewBlockToken(self)
    }
}

public struct CurioNoteEmbeddedViewSavedViewOption: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var iconName: String

    public init(id: UUID, name: String, iconName: String) {
        self.id = id
        self.name = name
        self.iconName = iconName
    }
}

public struct CurioNoteEmbeddedViewColumn: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var kind: FieldKind

    public init(id: UUID, name: String, kind: FieldKind) {
        self.id = id
        self.name = name
        self.kind = kind
    }
}

public struct CurioNoteEmbeddedViewRow: Identifiable, Hashable, Sendable {
    public var id: UUID { documentID }
    public var documentID: UUID
    public var shortID: String
    public var title: String
    public var isFavorite: Bool
    public var thumbnailMedia: MediaReference?
    public var cellValues: [UUID: String]
    public var fieldPreviews: [CurioNoteDocumentCardFieldPreview]

    public init(
        documentID: UUID,
        shortID: String,
        title: String,
        isFavorite: Bool,
        thumbnailMedia: MediaReference?,
        cellValues: [UUID: String],
        fieldPreviews: [CurioNoteDocumentCardFieldPreview]
    ) {
        self.documentID = documentID
        self.shortID = shortID
        self.title = title
        self.isFavorite = isFavorite
        self.thumbnailMedia = thumbnailMedia
        self.cellValues = cellValues
        self.fieldPreviews = fieldPreviews
    }
}

public enum CurioNoteEmbeddedViewResolutionState: Hashable, Sendable {
    case resolved(
        collectionID: UUID,
        collectionName: String,
        collectionIconName: String,
        accentHex: String,
        activeSavedViewID: UUID?,
        activeSavedViewName: String?,
        availableSavedViews: [CurioNoteEmbeddedViewSavedViewOption],
        totalMatchingCount: Int,
        columns: [CurioNoteEmbeddedViewColumn],
        rows: [CurioNoteEmbeddedViewRow]
    )
    case lockedVault(
        collectionID: UUID,
        collectionName: String
    )
    case offlineHiddenWebClip(
        collectionName: String
    )
    case missingCollection
}

// MARK: - 2. Markdown Token Helpers for Document Preview Cards

extension CurioNoteMarkdownEngine {
    public static func makeDocumentCardBlockToken(title: String, shortID: String? = nil) -> String {
        let cleaned = title
            .replacingOccurrences(of: "[[", with: "")
            .replacingOccurrences(of: "]]", with: "")
            .replacingOccurrences(of: "|", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let safeTitle = cleaned.isEmpty ? "Untitled" : cleaned
        if let shortID {
            let cleanID = shortID
                .replacingOccurrences(of: "[[", with: "")
                .replacingOccurrences(of: "]]", with: "")
                .replacingOccurrences(of: "|", with: "")
                .replacingOccurrences(of: "\n", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanID.isEmpty {
                return "[[card:\(safeTitle)|\(cleanID)]]"
            }
        }
        return "[[card:\(safeTitle)]]"
    }

    /// SEC-06: Redacted Document Preview Card block token referencing a protected document strictly by opaque shortID without persisting its plaintext title in unlocked notebooks.
    public static func makeRedactedProtectedDocumentCardBlockToken(shortID: String) -> String {
        let cleaned = shortID
            .replacingOccurrences(of: "[[", with: "")
            .replacingOccurrences(of: "]]", with: "")
            .replacingOccurrences(of: "|", with: "")
            .replacingOccurrences(of: "\n", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return "[[card:doc:\(cleaned)]]"
    }

    /// Parses a standalone `[[card:...]]` block line into a `CurioNoteDocumentCardRef`.
    /// Returns `nil` if the line is not a single standalone `[[card:...]]` token.
    public static func parseDocumentCardBlockToken(_ rawLine: String) -> CurioNoteDocumentCardRef? {
        let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
        guard !trimmed.contains("\n"),
              trimmed.count > 9,
              trimmed.lowercased().hasPrefix("[[card:"),
              trimmed.hasSuffix("]]") else {
            return nil
        }
        let innerStart = trimmed.index(trimmed.startIndex, offsetBy: 7)
        let innerEnd = trimmed.index(trimmed.endIndex, offsetBy: -2)
        let inner = String(trimmed[innerStart..<innerEnd]).trimmingCharacters(in: .whitespaces)
        guard !inner.isEmpty,
              !inner.contains("[["),
              !inner.contains("]]") else {
            return nil
        }

        if inner.lowercased().hasPrefix("doc:") {
            let shortID = String(inner.dropFirst(4)).trimmingCharacters(in: .whitespaces)
            guard !shortID.isEmpty else { return nil }
            return CurioNoteDocumentCardRef(
                fallbackTitle: "Protected Item (\(shortID))",
                qualifier: shortID,
                isRedactedProtected: true
            )
        }

        let parts = inner.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map {
            String($0).trimmingCharacters(in: .whitespaces)
        }
        let rawTitle = parts.first ?? ""
        let qualifier: String? = (parts.count > 1 && !parts[1].isEmpty) ? parts[1] : nil
        guard !rawTitle.isEmpty || qualifier != nil else { return nil }
        let fallback = rawTitle.isEmpty ? (qualifier ?? "Untitled") : rawTitle
        return CurioNoteDocumentCardRef(
            fallbackTitle: fallback,
            qualifier: qualifier,
            isRedactedProtected: false
        )
    }

    // MARK: - 2B. Markdown Token Helpers for Embedded Collection / Saved View Blocks (`Step 4B`)

    /// Serializes an embedded filtered Collection / Saved View reference (`[[view:<collectionUUID>|<savedViewUUID_or_all>|<style>|<limit>|<optionalFilter>]]`).
    /// Never persists plaintext collection names or document titles on disk (`SEC-06`).
    public static func makeEmbeddedViewBlockToken(_ ref: CurioNoteEmbeddedViewRef) -> String {
        let colString = ref.collectionID.uuidString.uppercased()
        let viewString = ref.savedViewID?.uuidString.uppercased() ?? "all"
        let styleString = ref.displayStyle.rawValue
        let limitValue = min(50, max(3, ref.rowLimit))
        let sanitizedQuery = CurioNoteEmbeddedViewRef.sanitizeFilterQuery(ref.filterQuery)
        if sanitizedQuery.isEmpty {
            return "[[view:\(colString)|\(viewString)|\(styleString)|\(limitValue)]]"
        }
        return "[[view:\(colString)|\(viewString)|\(styleString)|\(limitValue)|\(sanitizedQuery)]]"
    }

    /// Parses a standalone `[[view:...]]` block line into a `CurioNoteEmbeddedViewRef`.
    /// Returns `nil` if the line is not a valid standalone `[[view:...]]` token.
    public static func parseEmbeddedViewBlockToken(_ rawLine: String) -> CurioNoteEmbeddedViewRef? {
        let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
        guard !trimmed.contains("\n"),
              trimmed.count > 9,
              trimmed.lowercased().hasPrefix("[[view:"),
              trimmed.hasSuffix("]]") else {
            return nil
        }
        let innerStart = trimmed.index(trimmed.startIndex, offsetBy: 7)
        let innerEnd = trimmed.index(trimmed.endIndex, offsetBy: -2)
        let inner = String(trimmed[innerStart..<innerEnd]).trimmingCharacters(in: .whitespaces)
        guard !inner.isEmpty,
              !inner.contains("[["),
              !inner.contains("]]") else {
            return nil
        }

        let parts = inner.split(separator: "|", maxSplits: 4, omittingEmptySubsequences: false).map {
            String($0).trimmingCharacters(in: .whitespaces)
        }
        guard let firstPart = parts.first,
              let collectionID = UUID(uuidString: firstPart) else {
            return nil
        }

        var savedViewID: UUID?
        if parts.count > 1 {
            let rawView = parts[1]
            if !rawView.isEmpty && rawView.lowercased() != "all" {
                savedViewID = UUID(uuidString: rawView)
            }
        }

        var displayStyle: CurioNoteEmbeddedViewDisplayStyle = .table
        if parts.count > 2,
           let parsedStyle = CurioNoteEmbeddedViewDisplayStyle(rawValue: parts[2].lowercased()) {
            displayStyle = parsedStyle
        }

        var rowLimit = 5
        if parts.count > 3, let parsedLimit = Int(parts[3]) {
            rowLimit = min(50, max(3, parsedLimit))
        }

        let filterQuery = parts.count > 4 ? CurioNoteEmbeddedViewRef.sanitizeFilterQuery(parts[4]) : ""

        return CurioNoteEmbeddedViewRef(
            collectionID: collectionID,
            savedViewID: savedViewID,
            displayStyle: displayStyle,
            rowLimit: rowLimit,
            filterQuery: filterQuery
        )
    }
}

// MARK: - 3. Note Canvas Blocks & Block Parser / Serializer

public struct CurioNoteCanvasBlock: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case paragraph(String)
        case divider(isThick: Bool)
        case textBlock(String)
        case quoteBlock(String)
        case codeBlock(language: String, code: String)
        case barcode(
            symbology: BarcodeSymbologyKind,
            payload: String,
            displayMode: CurioNoteBarcodeDisplayMode = .imageOnly
        )
        case documentCard(CurioNoteDocumentCardRef)
        case collectionView(CurioNoteEmbeddedViewRef)
    }

    public var id: UUID
    public var kind: Kind

    public init(id: UUID = UUID(), kind: Kind) {
        self.id = id
        self.kind = kind
    }

    public var isParagraph: Bool {
        if case .paragraph = kind { return true }
        return false
    }
}

public enum CurioNoteBlockEngine {
    /// Parses a Note's `bodyMarkdown` into structured visual blocks, ensuring there is always an editable `.paragraph` block at the end.
    public static func parse(_ markdown: String) -> [CurioNoteCanvasBlock] {
        guard !markdown.isEmpty else {
            return [CurioNoteCanvasBlock(kind: .paragraph(""))]
        }

        let lines = markdown.components(separatedBy: "\n")
        var blocks: [CurioNoteCanvasBlock] = []
        var paraLines: [String] = []
        var i = 0

        func flushParagraph() {
            guard !paraLines.isEmpty else { return }
            let joined = paraLines.joined(separator: "\n")
            blocks.append(CurioNoteCanvasBlock(kind: .paragraph(joined)))
            paraLines.removeAll(keepingCapacity: true)
        }

        while i < lines.count {
            let raw = lines[i]
            let trimmed = raw.trimmingCharacters(in: .whitespaces)

            // 1. Visual Divider (`---` = Thin line, `===` = Thicker line)
            if trimmed == "---" || trimmed == "===" {
                if paraLines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true {
                    paraLines.removeLast()
                }
                flushParagraph()
                blocks.append(CurioNoteCanvasBlock(kind: .divider(isThick: trimmed == "===")))
                i += 1
                if i < lines.count && lines[i].trimmingCharacters(in: .whitespaces).isEmpty {
                    i += 1
                }
                continue
            }

            // 2. Visual Code Block (```` ```lang ... ``` ````)
            if trimmed.hasPrefix("```") {
                if paraLines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true {
                    paraLines.removeLast()
                }
                flushParagraph()
                let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                i += 1
                while i < lines.count {
                    if lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                        i += 1
                        break
                    }
                    codeLines.append(lines[i])
                    i += 1
                }
                if i < lines.count && lines[i].trimmingCharacters(in: .whitespaces).isEmpty {
                    i += 1
                }
                blocks.append(CurioNoteCanvasBlock(kind: .codeBlock(language: lang, code: codeLines.joined(separator: "\n"))))
                continue
            }

            // 3. Visual Text / Callout Block (`:::text ... :::`)
            if trimmed == ":::text" {
                if paraLines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true {
                    paraLines.removeLast()
                }
                flushParagraph()
                var boxLines: [String] = []
                i += 1
                while i < lines.count {
                    if lines[i].trimmingCharacters(in: .whitespaces) == ":::" {
                        i += 1
                        break
                    }
                    boxLines.append(lines[i])
                    i += 1
                }
                if i < lines.count && lines[i].trimmingCharacters(in: .whitespaces).isEmpty {
                    i += 1
                }
                blocks.append(CurioNoteCanvasBlock(kind: .textBlock(boxLines.joined(separator: "\n"))))
                continue
            }

            // 4. Visual Quote Block (consecutive `> ` lines)
            if trimmed.hasPrefix("> ") || trimmed == ">" {
                if paraLines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true {
                    paraLines.removeLast()
                }
                flushParagraph()
                var quoteLines: [String] = []
                while i < lines.count {
                    let qt = lines[i].trimmingCharacters(in: .whitespaces)
                    if qt.hasPrefix("> ") {
                        quoteLines.append(String(qt.dropFirst(2)))
                        i += 1
                    } else if qt == ">" {
                        quoteLines.append("")
                        i += 1
                    } else {
                        break
                    }
                }
                if i < lines.count && lines[i].trimmingCharacters(in: .whitespaces).isEmpty {
                    i += 1
                }
                blocks.append(CurioNoteCanvasBlock(kind: .quoteBlock(quoteLines.joined(separator: "\n"))))
                continue
            }

            // 5. Standalone Barcode Embed Line (`[[barcode:sym|payload]]` or `[[barcode:sym:mode|payload]]`)
            if trimmed.lowercased().hasPrefix("[[barcode:") && trimmed.hasSuffix("]]"),
               let bc = CurioNoteMarkdownEngine.extractEmbeddedBarcodes(from: trimmed).first {
                if paraLines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true {
                    paraLines.removeLast()
                }
                flushParagraph()
                blocks.append(
                    CurioNoteCanvasBlock(
                        kind: .barcode(
                            symbology: bc.symbology,
                            payload: bc.payload,
                            displayMode: bc.displayMode
                        )
                    )
                )
                i += 1
                if i < lines.count && lines[i].trimmingCharacters(in: .whitespaces).isEmpty {
                    i += 1
                }
                continue
            }

            // 6. Standalone Live Document Preview Card (`[[card:Title|SHORTID]]` or `[[card:doc:SHORTID]]`)
            if let cardRef = CurioNoteMarkdownEngine.parseDocumentCardBlockToken(trimmed) {
                if paraLines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true {
                    paraLines.removeLast()
                }
                flushParagraph()
                blocks.append(CurioNoteCanvasBlock(kind: .documentCard(cardRef)))
                i += 1
                if i < lines.count && lines[i].trimmingCharacters(in: .whitespaces).isEmpty {
                    i += 1
                }
                continue
            }

            // 7. Standalone Embedded Filtered Collection / Saved View Block (`[[view:<colUUID>|<viewUUID_or_all>|<style>|<limit>|<filter>]]`)
            if let viewRef = CurioNoteMarkdownEngine.parseEmbeddedViewBlockToken(trimmed) {
                if paraLines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true {
                    paraLines.removeLast()
                }
                flushParagraph()
                blocks.append(CurioNoteCanvasBlock(kind: .collectionView(viewRef)))
                i += 1
                if i < lines.count && lines[i].trimmingCharacters(in: .whitespaces).isEmpty {
                    i += 1
                }
                continue
            }

            paraLines.append(raw)
            i += 1
        }

        flushParagraph()
        if blocks.isEmpty || !blocks[blocks.count - 1].isParagraph {
            blocks.append(CurioNoteCanvasBlock(kind: .paragraph("")))
        }
        return blocks
    }

    public static func serialize(_ blocks: [CurioNoteCanvasBlock]) -> String {
        var chunks: [String] = []
        for (idx, block) in blocks.enumerated() {
            switch block.kind {
            case .paragraph(let text):
                let isTrailingEmpty = (idx == blocks.count - 1 && text.isEmpty && blocks.count > 1)
                if !isTrailingEmpty {
                    chunks.append(text)
                }
            case .divider(let isThick):
                chunks.append(isThick ? "===" : "---")
            case .textBlock(let body):
                chunks.append(":::text\n\(body)\n:::")
            case .quoteBlock(let quote):
                let prefixed = quote
                    .components(separatedBy: "\n")
                    .map { $0.isEmpty ? ">" : "> \($0)" }
                    .joined(separator: "\n")
                chunks.append(prefixed)
            case .codeBlock(let lang, let code):
                chunks.append("```\(lang)\n\(code)\n```")
            case .barcode(let sym, let payload, let displayMode):
                chunks.append(
                    CurioNoteMarkdownEngine.makeBarcodeEmbedToken(
                        payload: payload,
                        symbology: sym,
                        displayMode: displayMode
                    )
                )
            case .documentCard(let ref):
                chunks.append(ref.serializedBlockToken)
            case .collectionView(let ref):
                chunks.append(ref.serializedBlockToken)
            }
        }
        return chunks.joined(separator: "\n\n")
    }
}

// MARK: - 4. CurioVaultSessionStore Live Document Preview Card Resolution (`SEC-02` & `SEC-06`)

extension CurioVaultSessionStore {
    /// Builds a `SEC-06`-compliant `CurioNoteDocumentCardRef` for embedding `targetDocument` inside a note belonging to `noteContainerID`.
    /// When `targetDocument` belongs to a locked/protected collection (`targetCol.isLocked`) and the destination note container is unlocked (`!noteCol.isLocked`),
    /// the card reference automatically omits the plaintext title and serializes strictly as `[[card:doc:<SHORTID>]]`.
    public func makeDocumentCardRef(
        for targetDocument: DocumentRecord,
        inNoteContainerID noteContainerID: UUID?
    ) -> CurioNoteDocumentCardRef {
        let targetCol = collections.first(where: { $0.id == targetDocument.collectionID })
        let noteCol = noteContainerID.flatMap { cid in collections.first(where: { $0.id == cid }) }
        let shouldRedactPlaintextTitle = (targetCol?.isLocked == true) && (noteCol?.isLocked != true)

        if shouldRedactPlaintextTitle {
            return CurioNoteDocumentCardRef(
                fallbackTitle: "Protected Item (\(targetDocument.shortID))",
                qualifier: targetDocument.shortID,
                isRedactedProtected: true
            )
        }

        let colFields = fieldsByCollection[targetDocument.collectionID] ?? []
        let liveTitle = targetDocument.primaryTitle(fields: colFields).trimmingCharacters(in: .whitespacesAndNewlines)
        return CurioNoteDocumentCardRef(
            fallbackTitle: liveTitle.isEmpty ? "Untitled" : liveTitle,
            qualifier: targetDocument.shortID,
            isRedactedProtected: false
        )
    }

    /// Builds a `SEC-06`-compliant inline display title and link target for linking `targetDocument` inside a note belonging to `noteContainerID`.
    public func makeInlineDocumentLinkSpec(
        for targetDocument: DocumentRecord,
        inNoteContainerID noteContainerID: UUID?
    ) -> (displayTitle: String, target: CurioNoteInlineLinkTarget, isRedactedProtected: Bool) {
        let ref = makeDocumentCardRef(for: targetDocument, inNoteContainerID: noteContainerID)
        return (
            displayTitle: ref.fallbackTitle,
            target: .document(qualifier: targetDocument.shortID),
            isRedactedProtected: ref.isRedactedProtected
        )
    }

    /// Resolves a `CurioNoteDocumentCardRef` against the live vault session while enforcing:
    /// - `SEC-02` / `SEC-06`: Locked collections fail closed to `.lockedVault` with zero plaintext title, field values, or thumbnails leaked.
    /// - Offline Mode: Web Clips fail closed to `.offlineHiddenWebClip` when `CurioPrivacyPolicy.shared.isOfflineModeEnabled`.
    /// - Secret Redaction: `.secret` and `.group(.secret)` fields are never included in `fieldPreviews`.
    public func resolveNoteDocumentCardPreview(
        _ ref: CurioNoteDocumentCardRef,
        maxFieldCount: Int = 3
    ) -> CurioNoteDocumentCardResolutionState {
        let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        let collectionsByID = Dictionary(uniqueKeysWithValues: collections.map { ($0.id, $0) })

        // 1. Locate candidate DocumentRecord (first by UUID / shortID qualifier across all collections so locked collections are detected accurately, then by title across unlocked collections only)
        var matchedDoc: DocumentRecord?
        if let qual = ref.qualifier?.trimmingCharacters(in: .whitespacesAndNewlines), !qual.isEmpty {
            if let uuid = UUID(uuidString: qual), let direct = documentsByID[uuid] {
                matchedDoc = direct
            } else {
                matchedDoc = orderedDocumentIDs.compactMap { documentsByID[$0] }.first {
                    $0.shortID.caseInsensitiveCompare(qual) == .orderedSame
                }
            }
        }

        if matchedDoc == nil && !ref.isRedactedProtected {
            let trimmedTitle = ref.fallbackTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedTitle.isEmpty {
                matchedDoc = orderedDocumentIDs.compactMap { documentsByID[$0] }.first { doc in
                    guard let col = collectionsByID[doc.collectionID],
                          isCollectionUnlocked(col),
                          !(isOffline && col.containerKind == .webClips) else {
                        return false
                    }
                    let f = fieldsByCollection[col.id] ?? []
                    return doc.primaryTitle(fields: f).caseInsensitiveCompare(trimmedTitle) == .orderedSame
                }
            }
        }

        // 2. If redacted protected token doesn't match a loaded document (e.g. locked collection scrubbed from memory), fail closed to `.lockedVault`
        guard let doc = matchedDoc, let col = collectionsByID[doc.collectionID] else {
            if ref.isRedactedProtected {
                return .lockedVault(collectionID: nil, collectionName: nil, shortID: ref.qualifier)
            }
            return .missing(fallbackTitle: ref.fallbackTitle, qualifier: ref.qualifier)
        }

        // 3. SEC-02 / SEC-06: Locked collection check
        guard isCollectionUnlocked(col) else {
            return .lockedVault(
                collectionID: col.id,
                collectionName: col.name,
                shortID: doc.shortID
            )
        }

        // 4. Offline Mode Web Clips boundary check
        if isOffline && col.containerKind == .webClips {
            return .offlineHiddenWebClip(title: ref.isRedactedProtected ? "Web Clip" : ref.fallbackTitle)
        }

        // 5. Build live title, thumbnail, and up to `maxFieldCount` non-secret key field previews
        let colFields = (fieldsByCollection[col.id] ?? []).sorted { $0.sortOrder < $1.sortOrder }
        let liveTitleRaw = doc.primaryTitle(fields: colFields).trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = liveTitleRaw.isEmpty ? "Untitled" : liveTitleRaw
        let primaryTitleFieldID = colFields.first(where: \.isPrimaryTitle)?.id ?? colFields.first?.id
        let thumbnail = doc.resolvedCardPreviewMedia(in: col, fields: colFields)

        let ctx = formulaContext
        let eligibleFields = colFields.filter { field in
            guard field.id != primaryTitleFieldID else { return false }
            guard !field.configuration.isHiddenInDetail else { return false }
            switch field.kind {
            case .secret, .image:
                return false
            case .group:
                let sub = field.configuration.groupItemKind
                if sub == .secret || sub == .image {
                    return false
                }
                return true
            default:
                return true
            }
        }

        // Prioritize fields marked `showInCard` or `showInTable`, then remaining fields in schema order
        let prioritizedFields = eligibleFields.filter { $0.showInCard || $0.showInTable }
            + eligibleFields.filter { !$0.showInCard && !$0.showInTable }

        var previews: [CurioNoteDocumentCardFieldPreview] = []
        let limit = max(0, maxFieldCount)
        if limit > 0 {
            for field in prioritizedFields {
                if field.kind == .checkbox && doc.values[field.id] == nil {
                    continue
                }
                let formatted = displayString(for: field, on: doc, context: ctx)
                    .replacingOccurrences(of: "\n", with: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !formatted.isEmpty else { continue }
                let clamped = formatted.count > 64 ? String(formatted.prefix(62)) + "…" : formatted
                previews.append(
                    CurioNoteDocumentCardFieldPreview(
                        id: field.id,
                        label: field.name,
                        valueText: clamped,
                        kind: field.kind
                    )
                )
                if previews.count >= limit {
                    break
                }
            }
        }

        return .resolved(
            documentID: doc.id,
            collectionID: col.id,
            shortID: doc.shortID,
            title: resolvedTitle,
            collectionName: col.name,
            collectionIconName: col.iconName,
            accentHex: col.accentHex,
            isFavorite: doc.isFavorite,
            thumbnailMedia: thumbnail,
            fieldPreviews: previews,
            updatedAt: doc.updatedAt
        )
    }

    // MARK: - 5. CurioVaultSessionStore Live Embedded Filtered Collection / Saved View Resolution (`Step 4B` — `SEC-02`)

    /// Resolves a `CurioNoteEmbeddedViewRef` against the live vault session while enforcing:
    /// - `SEC-02`: Locked collections fail closed to `.lockedVault` with zero saved view names, column schemas, counts, or rows leaked.
    /// - Offline Mode: Web Clips fail closed to `.offlineHiddenWebClip` when `CurioPrivacyPolicy.shared.isOfflineModeEnabled`.
    /// - Secret Redaction: `.secret` and `.group(.secret)` fields are never exposed as columns, sort keys, search targets, or field chips.
    public func resolveNoteEmbeddedView(
        _ ref: CurioNoteEmbeddedViewRef,
        maxColumnCount: Int = 3
    ) -> CurioNoteEmbeddedViewResolutionState {
        guard let col = collections.first(where: { $0.id == ref.collectionID && !$0.containerKind.isNoteContainer }) else {
            return .missingCollection
        }

        if CurioPrivacyPolicy.shared.isOfflineModeEnabled && col.containerKind == .webClips {
            return .offlineHiddenWebClip(collectionName: col.name)
        }

        guard isCollectionUnlocked(col) else {
            return .lockedVault(collectionID: col.id, collectionName: col.name)
        }

        let colFields = (fieldsByCollection[col.id] ?? []).sorted { $0.sortOrder < $1.sortOrder }
        let primaryTitleFieldID = colFields.first(where: \.isPrimaryTitle)?.id ?? colFields.first?.id
        let ctx = formulaContext

        let colSavedViews = savedViews.filter { $0.collectionID == col.id }
        let savedViewOptions = colSavedViews.map {
            CurioNoteEmbeddedViewSavedViewOption(id: $0.id, name: $0.name, iconName: $0.iconName)
        }
        let activeSavedView = ref.savedViewID.flatMap { vid in colSavedViews.first(where: { $0.id == vid }) }

        let eligibleFields = colFields.filter { field in
            guard field.id != primaryTitleFieldID else { return false }
            guard !field.configuration.isHiddenInDetail else { return false }
            switch field.kind {
            case .secret, .image:
                return false
            case .group:
                let sub = field.configuration.groupItemKind
                if sub == .secret || sub == .image {
                    return false
                }
                return true
            default:
                return true
            }
        }

        let prioritizedFields = eligibleFields.filter { $0.showInTable || $0.showInCard }
            + eligibleFields.filter { !$0.showInTable && !$0.showInCard }

        let chosenColumnFields = Array(prioritizedFields.prefix(max(0, maxColumnCount)))
        let columns = chosenColumnFields.map {
            CurioNoteEmbeddedViewColumn(id: $0.id, name: $0.name, kind: $0.kind)
        }

        var docs = documents(in: col.id)

        // 1. Apply SavedViewDefinition filters & sort if an active Saved View is selected
        if let activeSavedView {
            if !activeSavedView.filters.isEmpty {
                docs = docs.filter { doc in
                    if activeSavedView.matchAllFilters {
                        return activeSavedView.filters.allSatisfy { matchesFilter($0, document: doc, fields: colFields, context: ctx) }
                    } else {
                        return activeSavedView.filters.contains { matchesFilter($0, document: doc, fields: colFields, context: ctx) }
                    }
                }
            }

            if let sortFID = activeSavedView.sortFieldID,
               let sortField = colFields.first(where: { $0.id == sortFID }),
               sortField.kind != .secret,
               !(sortField.kind == .group && sortField.configuration.groupItemKind == .secret) {
                let asc = activeSavedView.sortAscending
                docs.sort { lhs, rhs in
                    let lv = sortField.kind.isComputed
                        ? FormulaAndSummaryEngine.evaluateField(sortField, for: lhs, in: ctx)
                        : (lhs.values[sortField.id] ?? .empty)
                    let rv = sortField.kind.isComputed
                        ? FormulaAndSummaryEngine.evaluateField(sortField, for: rhs, in: ctx)
                        : (rhs.values[sortField.id] ?? .empty)

                    let isLinkKind = (sortField.kind == .documentReference
                        || sortField.kind == .documents
                        || sortField.kind == .inverseRelationship
                        || (sortField.kind == .group && sortField.configuration.groupItemKind == .documentReference))
                    if isLinkKind {
                        let ls = displayString(for: sortField, on: lhs, context: ctx)
                        let rs = displayString(for: sortField, on: rhs, context: ctx)
                        if ls == rs { return lhs.createdAt > rhs.createdAt }
                        if ls.isEmpty { return false }
                        if rs.isEmpty { return true }
                        let cmp = ls.localizedStandardCompare(rs)
                        return asc ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
                    }
                    if lv == rv { return lhs.createdAt > rhs.createdAt }
                    if lv.isEmpty { return false }
                    if rv.isEmpty { return true }
                    if let ln = lv.numericValue, let rn = rv.numericValue, ln != rn {
                        return asc ? (ln < rn) : (ln > rn)
                    }
                    if case .date(let ld) = lv, case .date(let rd) = rv, ld != rd {
                        return asc ? (ld < rd) : (ld > rd)
                    }
                    let cmp = displayString(for: sortField, on: lhs, context: ctx)
                        .localizedStandardCompare(displayString(for: sortField, on: rhs, context: ctx))
                    return asc ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
                }
            }
        }

        // 2. Apply live inline filterQuery across primary title + non-secret eligible fields
        let trimmedFilter = ref.filterQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedFilter.isEmpty {
            docs = docs.filter { doc in
                let title = doc.primaryTitle(fields: colFields)
                if title.localizedStandardContains(trimmedFilter) {
                    return true
                }
                return eligibleFields.contains { field in
                    displayString(for: field, on: doc, context: ctx).localizedStandardContains(trimmedFilter)
                }
            }
        }

        let totalMatching = docs.count
        let clampedLimit = min(50, max(3, ref.rowLimit))
        let slicedDocs = Array(docs.prefix(clampedLimit))

        let rows: [CurioNoteEmbeddedViewRow] = slicedDocs.map { doc in
            let rawTitle = doc.primaryTitle(fields: colFields).trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedTitle = rawTitle.isEmpty ? "Untitled" : rawTitle
            let thumbnail = doc.resolvedCardPreviewMedia(in: col, fields: colFields)

            var cells: [UUID: String] = [:]
            for colField in chosenColumnFields {
                if colField.kind == .checkbox && doc.values[colField.id] == nil {
                    continue
                }
                let formatted = displayString(for: colField, on: doc, context: ctx)
                    .replacingOccurrences(of: "\n", with: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !formatted.isEmpty {
                    let clamped = formatted.count > 48 ? String(formatted.prefix(46)) + "…" : formatted
                    cells[colField.id] = clamped
                }
            }

            var chips: [CurioNoteDocumentCardFieldPreview] = []
            for field in prioritizedFields {
                if field.kind == .checkbox && doc.values[field.id] == nil {
                    continue
                }
                let formatted = displayString(for: field, on: doc, context: ctx)
                    .replacingOccurrences(of: "\n", with: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !formatted.isEmpty else { continue }
                let clamped = formatted.count > 56 ? String(formatted.prefix(54)) + "…" : formatted
                chips.append(
                    CurioNoteDocumentCardFieldPreview(
                        id: field.id,
                        label: field.name,
                        valueText: clamped,
                        kind: field.kind
                    )
                )
                if chips.count >= 3 {
                    break
                }
            }

            return CurioNoteEmbeddedViewRow(
                documentID: doc.id,
                shortID: doc.shortID,
                title: resolvedTitle,
                isFavorite: doc.isFavorite,
                thumbnailMedia: thumbnail,
                cellValues: cells,
                fieldPreviews: chips
            )
        }

        return .resolved(
            collectionID: col.id,
            collectionName: col.name,
            collectionIconName: col.iconName,
            accentHex: col.accentHex,
            activeSavedViewID: activeSavedView?.id,
            activeSavedViewName: activeSavedView?.name,
            availableSavedViews: savedViewOptions,
            totalMatchingCount: totalMatching,
            columns: columns,
            rows: rows
        )
    }
}

// MARK: - 7. Step 4C: 1-Tap "Turn Note Selection into Document" & Rich Linked Note Pages

public enum CurioNoteSelectionReplacementMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case inlineLink
    case previewCard
    case keepTextAndAppendLink

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .inlineLink:
            return "Inline Link"
        case .previewCard:
            return "Preview Card"
        case .keepTextAndAppendLink:
            return "Keep + Link"
        }
    }

    public var systemImage: String {
        switch self {
        case .inlineLink:
            return "link"
        case .previewCard:
            return "doc.richtext"
        case .keepTextAndAppendLink:
            return "text.append"
        }
    }
}

/// Serialized slice of a Note paragraph around the user's cursor line or text selection.
public struct CurioNoteSelectionSlice: Hashable, Sendable {
    public var paragraphBlockID: UUID
    public var beforeMarkdown: String
    public var selectedPlainText: String
    public var selectedMarkdown: String
    public var afterMarkdown: String

    public init(
        paragraphBlockID: UUID,
        beforeMarkdown: String,
        selectedPlainText: String,
        selectedMarkdown: String,
        afterMarkdown: String
    ) {
        self.paragraphBlockID = paragraphBlockID
        self.beforeMarkdown = beforeMarkdown
        self.selectedPlainText = selectedPlainText
        self.selectedMarkdown = selectedMarkdown
        self.afterMarkdown = afterMarkdown
    }
}

/// Structured analysis of a selected Note line or multi-line passage ready to become a Collection Document.
public struct CurioNoteSelectionAnalysis: Hashable, Sendable, Identifiable {
    public var id: UUID { slice.paragraphBlockID }
    public var slice: CurioNoteSelectionSlice
    public var preservedLinePrefix: String
    public var suggestedTitle: String
    public var bodyNotes: String
    public var detectedKeyValues: [String: String]

    public init(
        slice: CurioNoteSelectionSlice,
        preservedLinePrefix: String,
        suggestedTitle: String,
        bodyNotes: String,
        detectedKeyValues: [String: String]
    ) {
        self.slice = slice
        self.preservedLinePrefix = preservedLinePrefix
        self.suggestedTitle = suggestedTitle
        self.bodyNotes = bodyNotes
        self.detectedKeyValues = detectedKeyValues
    }
}

public struct CurioPromotedNoteDocumentResult: Sendable {
    public var createdDocument: DocumentRecord
    public var inlineToken: String
    public var cardRef: CurioNoteDocumentCardRef
    public var replacementBlockKinds: [CurioNoteCanvasBlock.Kind]

    public init(
        createdDocument: DocumentRecord,
        inlineToken: String,
        cardRef: CurioNoteDocumentCardRef,
        replacementBlockKinds: [CurioNoteCanvasBlock.Kind]
    ) {
        self.createdDocument = createdDocument
        self.inlineToken = inlineToken
        self.cardRef = cardRef
        self.replacementBlockKinds = replacementBlockKinds
    }
}

public enum CurioNoteSelectionPromotionEngine {
    /// Extracts a clean suggested title, preserved checklist/bullet prefix, optional `Field: Value` pairs,
    /// and remaining body notes from a Note selection or cursor line.
    public static func analyze(_ slice: CurioNoteSelectionSlice) -> CurioNoteSelectionAnalysis? {
        let sourceText = slice.selectedPlainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? slice.selectedMarkdown
            : slice.selectedPlainText

        let rawLines = sourceText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")

        guard let firstMeaningfulIdx = rawLines.firstIndex(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) else {
            return nil
        }

        let firstLine = rawLines[firstMeaningfulIdx]
        let (prefix, strippedTitle) = stripLinePrefix(from: firstLine)
        let cleanTitle = CurioNoteMarkdownEngine.cleanListDisplayPreview(from: strippedTitle)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return nil }

        let subsequentLines = Array(rawLines.dropFirst(firstMeaningfulIdx + 1))
        var detectedKV: [String: String] = [:]
        var bodyLines: [String] = []

        for line in subsequentLines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                if !bodyLines.isEmpty {
                    bodyLines.append("")
                }
                continue
            }
            let (_, contentAfterBullet) = stripLinePrefix(from: trimmed)
            if let kv = parseCandidateKeyValue(from: contentAfterBullet) {
                detectedKV[kv.key] = kv.value
            } else {
                bodyLines.append(line)
            }
        }

        let cleanedBody = bodyLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        // Preserve leading checklist/bullet prefix ONLY when promoting a single line inline
        let nonEmptyLineCount = rawLines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
        let preservedPrefix = (nonEmptyLineCount == 1 && !prefix.hasPrefix("#")) ? prefix : ""

        return CurioNoteSelectionAnalysis(
            slice: slice,
            preservedLinePrefix: preservedPrefix,
            suggestedTitle: String(cleanTitle.prefix(160)),
            bodyNotes: cleanedBody,
            detectedKeyValues: detectedKV
        )
    }

    /// Computes the updated `CurioNoteCanvasBlock.Kind` sequence replacing the source paragraph block.
    public static func replacementBlockKinds(
        for analysis: CurioNoteSelectionAnalysis,
        mode: CurioNoteSelectionReplacementMode,
        inlineToken: String,
        cardRef: CurioNoteDocumentCardRef
    ) -> [CurioNoteCanvasBlock.Kind] {
        let before = analysis.slice.beforeMarkdown
        let after = analysis.slice.afterMarkdown

        switch mode {
        case .inlineLink:
            let merged = before + analysis.preservedLinePrefix + inlineToken + after
            return [.paragraph(merged)]

        case .keepTextAndAppendLink:
            let trimmedSel = analysis.slice.selectedMarkdown.trimmingCharacters(in: .newlines)
            let trailingNewlines = String(analysis.slice.selectedMarkdown.reversed().prefix(while: { $0 == "\n" }).reversed())
            let merged = before + trimmedSel + " " + inlineToken + trailingNewlines + after
            return [.paragraph(merged)]

        case .previewCard:
            var kinds: [CurioNoteCanvasBlock.Kind] = []
            let cleanBefore = before.trimmingCharacters(in: .newlines)
            let cleanAfter = after.trimmingCharacters(in: .newlines)
            if !cleanBefore.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                kinds.append(.paragraph(cleanBefore))
            }
            kinds.append(.documentCard(cardRef))
            if !cleanAfter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                kinds.append(.paragraph(cleanAfter))
            }
            if !kinds.contains(where: { if case .paragraph = $0 { return true }; return false }) {
                kinds.append(.paragraph(""))
            }
            return kinds
        }
    }

    private static func stripLinePrefix(from line: String) -> (prefix: String, content: String) {
        let leadingSpacesCount = line.prefix(while: { $0 == " " || $0 == "\t" }).count
        let indent = String(line.prefix(leadingSpacesCount))
        let rest = String(line.dropFirst(leadingSpacesCount))

        let fixedPrefixes = [
            "### ", "## ", "# ",
            "- [ ] ", "- [x] ", "- [X] ",
            "* [ ] ", "* [x] ", "* [X] ",
            "○ ", "◉ ",
            "- ", "* ", "• ", "> "
        ]
        for marker in fixedPrefixes where rest.hasPrefix(marker) {
            return (indent + marker, String(rest.dropFirst(marker.count)))
        }

        // Numbered list prefix e.g. "1. " or "12) "
        let digits = rest.prefix(while: \.isNumber)
        if !digits.isEmpty && digits.count <= 4 {
            let afterDigits = rest.dropFirst(digits.count)
            if afterDigits.hasPrefix(". ") || afterDigits.hasPrefix(") ") {
                let marker = String(digits) + String(afterDigits.prefix(2))
                return (indent + marker, String(afterDigits.dropFirst(2)))
            }
        }

        return (indent, rest)
    }

    private static func parseCandidateKeyValue(from line: String) -> (key: String, value: String)? {
        guard !line.hasPrefix("http://"), !line.hasPrefix("https://"),
              let colonIdx = line.firstIndex(of: ":") else {
            return nil
        }
        let rawKey = line[..<colonIdx].trimmingCharacters(in: .whitespacesAndNewlines)
        let rawVal = line[line.index(after: colonIdx)...].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawKey.isEmpty, rawKey.count <= 36, !rawVal.isEmpty else {
            return nil
        }
        // Reject prose sentences before a colon (more than 4 words)
        if rawKey.split(whereSeparator: \.isWhitespace).count > 4 {
            return nil
        }
        return (rawKey, rawVal)
    }
}

extension CurioVaultSessionStore {
    /// Step 4C: Promotes a Note selection / checklist line into a structured Document in `targetCollectionID`,
    /// mapping `Key: Value` pairs + optional `bodyNotes` to non-secret schema fields and enforcing `SEC-02` & `SEC-06`.
    @discardableResult
    public func promoteNoteSelectionToDocument(
        analysis: CurioNoteSelectionAnalysis,
        inNoteContainerID sourceNoteContainerID: UUID?,
        targetCollectionID: UUID,
        overrideTitle: String? = nil,
        overrideBodyNotes: String? = nil,
        replacementMode: CurioNoteSelectionReplacementMode = .inlineLink,
        isPinned: Bool = false
    ) throws -> CurioPromotedNoteDocumentResult {
        guard let targetCol = collections.first(where: { $0.id == targetCollectionID }),
              !targetCol.containerKind.isNoteContainer else {
            throw NSError(
                domain: "CurioNotes",
                code: 400,
                userInfo: [NSLocalizedDescriptionKey: "Select a valid target collection."]
            )
        }
        guard isCollectionUnlocked(targetCol) else {
            throw CurioSecurityError.vaultLocked
        }
        if let sourceNoteContainerID,
           let sourceCol = collections.first(where: { $0.id == sourceNoteContainerID }),
           !isCollectionUnlocked(sourceCol) {
            throw CurioSecurityError.vaultLocked
        }

        let cleanTitle = (overrideTitle ?? analysis.suggestedTitle)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = cleanTitle.isEmpty ? "Untitled Item" : cleanTitle
        let resolvedBody = (overrideBodyNotes ?? analysis.bodyNotes)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let colFields = fields(for: targetCol.id)
        var namedFields: [String: String] = [:]

        // 1. Map detected `Field: Value` pairs to non-secret, non-computed, non-primary schema fields
        //    (and NEVER spill a secret-matching key-value pair into plaintext body notes!)
        var unmatchedKVLines: [String] = []
        for (k, v) in analysis.detectedKeyValues.sorted(by: { $0.key < $1.key }) {
            let matchesSecretSchemaField = colFields.contains {
                ($0.kind == .secret || ($0.kind == .group && $0.configuration.groupItemKind == .secret))
                    && $0.name.caseInsensitiveCompare(k) == .orderedSame
            }
            if matchesSecretSchemaField {
                continue
            }
            if let matchedField = colFields.first(where: {
                !$0.isPrimaryTitle
                    && !$0.kind.isComputed
                    && $0.kind != .secret
                    && !($0.kind == .group && $0.configuration.groupItemKind == .secret)
                    && $0.name.caseInsensitiveCompare(k) == .orderedSame
            }) {
                namedFields[matchedField.name] = v
            } else {
                unmatchedKVLines.append("\(k): \(v)")
            }
        }

        // 2. Map remaining body notes (plus any unmatched Key: Value lines) into the best long-text / notes field
        let combinedBody = (unmatchedKVLines + (resolvedBody.isEmpty ? [] : [resolvedBody]))
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        var fallbackPageBodyMarkdown: String? = nil
        if !combinedBody.isEmpty {
            let preferredNotesNames = ["notes", "description", "details", "summary", "body", "content", "comment", "comments"]
            let candidateNotesField = colFields.first(where: { field in
                !field.isPrimaryTitle
                    && !field.kind.isComputed
                    && namedFields[field.name] == nil
                    && (field.kind == .multilineText || field.kind == .text)
                    && preferredNotesNames.contains(field.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
            }) ?? colFields.first(where: { field in
                !field.isPrimaryTitle
                    && !field.kind.isComputed
                    && namedFields[field.name] == nil
                    && field.kind == .multilineText
            })

            if let candidateNotesField {
                namedFields[candidateNotesField.name] = combinedBody
            } else {
                fallbackPageBodyMarkdown = combinedBody
            }
        }

        var createdDoc = try createDocumentWithNamedFields(
            in: targetCol.id,
            primaryTitle: resolvedTitle,
            namedFields: namedFields,
            isPinned: isPinned,
            allowSecretFields: false
        )
        if let fallbackPageBodyMarkdown,
           let updatedWithBody = try updateDocumentPageBody(fallbackPageBodyMarkdown, for: createdDoc.id) {
            createdDoc = updatedWithBody
        }

        // 3. Enforce SEC-06: redact plaintext title if targetCol is locked while source note container is unlocked
        let sourceIsLocked: Bool = {
            if let sourceNoteContainerID,
               let sourceCol = collections.first(where: { $0.id == sourceNoteContainerID }) {
                return sourceCol.isLocked
            }
            return false
        }()
        let shouldRedact = targetCol.isLocked && !sourceIsLocked
        let inlineToken = shouldRedact
            ? CurioNoteMarkdownEngine.makeRedactedProtectedDocumentToken(shortID: createdDoc.shortID)
            : CurioNoteMarkdownEngine.makeWikiLinkToken(title: resolvedTitle, shortID: createdDoc.shortID)
        let cardRef = makeDocumentCardRef(for: createdDoc, inNoteContainerID: sourceNoteContainerID)

        let replacementKinds = CurioNoteSelectionPromotionEngine.replacementBlockKinds(
            for: analysis,
            mode: replacementMode,
            inlineToken: inlineToken,
            cardRef: cardRef
        )

        return CurioPromotedNoteDocumentResult(
            createdDocument: createdDoc,
            inlineToken: inlineToken,
            cardRef: cardRef,
            replacementBlockKinds: replacementKinds
        )
    }
}
