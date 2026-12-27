import CryptoKit
import Foundation

// MARK: - 1. Canonical Notes & Notebooks Schema Specification

public enum NotesCollectionSpec {
    public static let quickNotesCollectionID = UUID(uuidString: "C010A000-0000-4000-8000-000000000A01")!
    public static let quickNotesTitleFieldID = UUID(uuidString: "C010A000-0000-4000-8000-000000000A02")!
    public static let quickNotesBodyFieldID = UUID(uuidString: "C010A000-0000-4000-8000-000000000A03")!
    public static let quickNotesTagsFieldID = UUID(uuidString: "C010A000-0000-4000-8000-000000000A04")!
    public static let quickNotesLinksFieldID = UUID(uuidString: "C010A000-0000-4000-8000-000000000A05")!
    public static let quickNotesAttachmentsFieldID = UUID(uuidString: "C010A000-0000-4000-8000-000000000A06")!

    public static let starterWelcomeSeededKey = "curio.notes.welcomeSeeded.v1"

    public static let defaultTagPresets: [PicklistOption] = [
        PicklistOption(name: "Idea", colorHex: "#FF9500", sortOrder: 0),
        PicklistOption(name: "Checklist", colorHex: "#34C759", sortOrder: 1),
        PicklistOption(name: "Reference", colorHex: "#007AFF", sortOrder: 2),
        PicklistOption(name: "Inventory", colorHex: "#5856D6", sortOrder: 3),
        PicklistOption(name: "Follow-Up", colorHex: "#FF2D55", sortOrder: 4)
    ]

    public static func makeQuickNotesSchema(now: Date = Date()) -> CollectionSchema {
        CollectionSchema(
            id: quickNotesCollectionID,
            parentID: nil,
            containerKind: .quickNotesInbox,
            name: "Quick Notes",
            subtitle: "Fast Markdown scratchpad, checklists, and [[Document]] links",
            iconName: "note.text",
            showsIcon: true,
            accentHex: "#007AFF",
            isLocked: false,
            localOnly: false,
            defaultLayout: .table,
            catalogCategory: .generalWiki,
            autoFillEnabled: false,
            showSummaryRibbon: false,
            showItemCountInSummary: false,
            groupingMode: .dividers,
            sortOrder: -20,
            createdAt: now,
            updatedAt: now,
            shortcutsPolicy: .allowed,
            itemSingularName: "note",
            itemPluralName: "notes",
            browsingMode: .list
        )
    }

    public static func makeNotebookFields(
        for collectionID: UUID,
        useQuickNotesDeterministicIDs: Bool = false
    ) -> [FieldDefinition] {
        let titleID = useQuickNotesDeterministicIDs ? quickNotesTitleFieldID : UUID()
        let bodyID = useQuickNotesDeterministicIDs ? quickNotesBodyFieldID : UUID()
        let tagsID = useQuickNotesDeterministicIDs ? quickNotesTagsFieldID : UUID()
        let linksID = useQuickNotesDeterministicIDs ? quickNotesLinksFieldID : UUID()
        let attachmentsID = useQuickNotesDeterministicIDs ? quickNotesAttachmentsFieldID : UUID()

        return [
            FieldDefinition(
                id: titleID,
                collectionID: collectionID,
                name: "Title",
                kind: .text,
                sortOrder: 0,
                isPrimaryTitle: true,
                showInTable: true,
                showInCard: true
            ),
            FieldDefinition(
                id: bodyID,
                collectionID: collectionID,
                name: "Body",
                kind: .multilineText,
                sortOrder: 1,
                isSubtitle: true,
                showInTable: true,
                showInCard: true,
                configuration: FieldConfiguration(
                    hideIfEmptyInList: true,
                    showCaptionInList: false,
                    multipleLinesInList: true
                )
            ),
            FieldDefinition(
                id: tagsID,
                collectionID: collectionID,
                name: "Tags",
                kind: .multiSelect,
                sortOrder: 2,
                showInTable: true,
                showInCard: true,
                configuration: FieldConfiguration(
                    inlineOptions: defaultTagPresets,
                    hideIfEmptyInList: true,
                    showCaptionInList: false
                )
            ),
            FieldDefinition(
                id: linksID,
                collectionID: collectionID,
                name: "Linked Documents",
                kind: .documents,
                sortOrder: 3,
                showInTable: false,
                showInCard: false,
                configuration: FieldConfiguration(
                    isHiddenInDetail: true,
                    hideIfEmptyInList: true,
                    showCaptionInList: false
                )
            ),
            FieldDefinition(
                id: attachmentsID,
                collectionID: collectionID,
                name: "Attachments",
                kind: .group,
                sortOrder: 4,
                showInTable: false,
                showInCard: false,
                configuration: FieldConfiguration(
                    isHiddenInDetail: true,
                    hideIfEmptyInList: true,
                    showCaptionInList: false,
                    groupItemKind: .image,
                    groupRepeatMode: .dynamic
                )
            )
        ]
    }
}

// MARK: - 2. Markdown, Checklist & Bidirectional [[Document]] Link Parser

public struct CurioNoteDocumentMention: Hashable, Sendable, Identifiable {
    public let id: String
    public let rawToken: String
    public let displayTitle: String
    public let resolvedDocumentID: UUID?
    public let collectionName: String?
    public let accentHex: String?

    public init(
        rawToken: String,
        displayTitle: String,
        resolvedDocumentID: UUID?,
        collectionName: String? = nil,
        accentHex: String? = nil
    ) {
        self.id = "\(resolvedDocumentID?.uuidString ?? displayTitle)|\(rawToken)"
        self.rawToken = rawToken
        self.displayTitle = displayTitle
        self.resolvedDocumentID = resolvedDocumentID
        self.collectionName = collectionName
        self.accentHex = accentHex
    }
}

public enum CurioNoteBarcodeDisplayMode: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case imageOnly = "image"
    case dataOnly = "data"
    case imageAndData = "both"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .imageOnly: return "Image Only"
        case .dataOnly: return "Data Only"
        case .imageAndData: return "Image & Data"
        }
    }

    public var symbolName: String {
        switch self {
        case .imageOnly: return "barcode"
        case .dataOnly: return "text.alignleft"
        case .imageAndData: return "rectangle.and.text.magnifyingglass"
        }
    }
}

public struct CurioNoteEmbeddedBarcode: Hashable, Sendable, Identifiable {
    public let id: String
    public let rawToken: String
    public let payload: String
    public let symbology: BarcodeSymbologyKind
    public let displayMode: CurioNoteBarcodeDisplayMode

    public init(
        rawToken: String,
        payload: String,
        symbology: BarcodeSymbologyKind,
        displayMode: CurioNoteBarcodeDisplayMode = .imageOnly
    ) {
        self.id = "\(symbology.rawValue)|\(displayMode.rawValue)|\(payload)"
        self.rawToken = rawToken
        self.payload = payload
        self.symbology = symbology
        self.displayMode = displayMode
    }
}

public struct CurioNoteChecklistStats: Hashable, Sendable {
    public let completed: Int
    public let total: Int

    public var hasItems: Bool { total > 0 }
    public var allCompleted: Bool { total > 0 && completed == total }
    public var summaryBadge: String { "\(completed)/\(total)" }
}

public struct CurioNoteParsedLine: Hashable, Sendable, Identifiable {
    public enum Kind: Hashable, Sendable {
        case heading(level: Int, text: String)
        case checklist(isChecked: Bool, text: String)
        case bullet(text: String)
        case quote(text: String)
        case codeFence(text: String)
        case divider
        case paragraph(text: String)
        case blank
    }

    public let lineIndex: Int
    public let kind: Kind
    public var id: Int { lineIndex }
}

public enum CurioNoteMarkdownEngine {
    public static func checklistStats(in markdown: String) -> CurioNoteChecklistStats {
        guard !markdown.isEmpty else { return CurioNoteChecklistStats(completed: 0, total: 0) }
        var completed = 0
        var total = 0
        for rawLine in markdown.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("- [ ] ") || trimmed == "- [ ]" || trimmed.hasPrefix("* [ ] ")
                || trimmed.hasPrefix("○ ") || trimmed == "○" {
                total += 1
            } else if trimmed.hasPrefix("- [x] ") || trimmed.hasPrefix("- [X] ")
                        || trimmed == "- [x]" || trimmed == "- [X]"
                        || trimmed.hasPrefix("* [x] ") || trimmed.hasPrefix("* [X] ")
                        || trimmed.hasPrefix("◉ ") || trimmed == "◉" {
                total += 1
                completed += 1
            }
        }
        return CurioNoteChecklistStats(completed: completed, total: total)
    }

    public static func toggleChecklistLine(in markdown: String, lineIndex: Int) -> String {
        var lines = markdown.components(separatedBy: "\n")
        guard lines.indices.contains(lineIndex) else { return markdown }
        let line = lines[lineIndex]
        if let range = line.range(of: "○") {
            lines[lineIndex].replaceSubrange(range, with: "◉")
        } else if let range = line.range(of: "◉") {
            lines[lineIndex].replaceSubrange(range, with: "○")
        } else if let range = line.range(of: "- [ ]") {
            lines[lineIndex].replaceSubrange(range, with: "- [x]")
        } else if let range = line.range(of: "- [x]") {
            lines[lineIndex].replaceSubrange(range, with: "- [ ]")
        } else if let range = line.range(of: "- [X]") {
            lines[lineIndex].replaceSubrange(range, with: "- [ ]")
        } else if let range = line.range(of: "* [ ]") {
            lines[lineIndex].replaceSubrange(range, with: "* [x]")
        } else if let range = line.range(of: "* [x]") {
            lines[lineIndex].replaceSubrange(range, with: "* [ ]")
        } else if let range = line.range(of: "* [X]") {
            lines[lineIndex].replaceSubrange(range, with: "* [ ]")
        }
        return lines.joined(separator: "\n")
    }

    public static func parseLines(_ markdown: String) -> [CurioNoteParsedLine] {
        let rawLines = markdown.components(separatedBy: "\n")
        var output: [CurioNoteParsedLine] = []
        var inCodeFence = false

        for (idx, raw) in rawLines.enumerated() {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                inCodeFence.toggle()
                continue
            }
            if inCodeFence {
                output.append(CurioNoteParsedLine(lineIndex: idx, kind: .codeFence(text: raw)))
                continue
            }
            if trimmed.isEmpty {
                output.append(CurioNoteParsedLine(lineIndex: idx, kind: .blank))
            } else if trimmed == "---" || trimmed == "***" {
                output.append(CurioNoteParsedLine(lineIndex: idx, kind: .divider))
            } else if trimmed.hasPrefix("### ") {
                output.append(CurioNoteParsedLine(lineIndex: idx, kind: .heading(level: 3, text: String(trimmed.dropFirst(4)))))
            } else if trimmed.hasPrefix("## ") {
                output.append(CurioNoteParsedLine(lineIndex: idx, kind: .heading(level: 2, text: String(trimmed.dropFirst(3)))))
            } else if trimmed.hasPrefix("# ") {
                output.append(CurioNoteParsedLine(lineIndex: idx, kind: .heading(level: 1, text: String(trimmed.dropFirst(2)))))
            } else if trimmed.hasPrefix("○ ") || trimmed == "○" {
                let text = String(trimmed.dropFirst(1)).trimmingCharacters(in: .whitespaces)
                output.append(CurioNoteParsedLine(lineIndex: idx, kind: .checklist(isChecked: false, text: text)))
            } else if trimmed.hasPrefix("◉ ") || trimmed == "◉" {
                let text = String(trimmed.dropFirst(1)).trimmingCharacters(in: .whitespaces)
                output.append(CurioNoteParsedLine(lineIndex: idx, kind: .checklist(isChecked: true, text: text)))
            } else if trimmed.hasPrefix("- [ ]") || trimmed.hasPrefix("* [ ]") {
                let text = String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                output.append(CurioNoteParsedLine(lineIndex: idx, kind: .checklist(isChecked: false, text: text)))
            } else if trimmed.hasPrefix("- [x]") || trimmed.hasPrefix("- [X]")
                        || trimmed.hasPrefix("* [x]") || trimmed.hasPrefix("* [X]") {
                let text = String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                output.append(CurioNoteParsedLine(lineIndex: idx, kind: .checklist(isChecked: true, text: text)))
            } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                output.append(CurioNoteParsedLine(lineIndex: idx, kind: .bullet(text: String(trimmed.dropFirst(2)))))
            } else if trimmed.hasPrefix("> ") {
                output.append(CurioNoteParsedLine(lineIndex: idx, kind: .quote(text: String(trimmed.dropFirst(2)))))
            } else {
                output.append(CurioNoteParsedLine(lineIndex: idx, kind: .paragraph(text: raw)))
            }
        }
        return output
    }

    public static func makeWikiLinkToken(title: String, shortID: String? = nil) -> String {
        let cleaned = title
            .replacingOccurrences(of: "[[", with: "")
            .replacingOccurrences(of: "]]", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let safeTitle = cleaned.isEmpty ? "Untitled" : cleaned
        if let shortID, !shortID.isEmpty {
            return "[[\(safeTitle)|\(shortID)]]"
        }
        return "[[\(safeTitle)]]"
    }

    /// SEC-06: Redacted wiki-link token referencing a protected document strictly by opaque shortID without persisting its plaintext title in unlocked notebooks.
    public static func makeRedactedProtectedDocumentToken(shortID: String) -> String {
        let cleaned = shortID
            .replacingOccurrences(of: "[[", with: "")
            .replacingOccurrences(of: "]]", with: "")
            .replacingOccurrences(of: "|", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return "[[doc:\(cleaned)]]"
    }

    public static func makeBarcodeEmbedToken(
        payload: String,
        symbology: BarcodeSymbologyKind,
        displayMode: CurioNoteBarcodeDisplayMode = .imageOnly
    ) -> String {
        let cleaned = payload
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "]]", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved = symbology == .auto ? BarcodeEngine.inferSymbology(for: cleaned) : symbology
        if displayMode == .imageOnly {
            return "[[barcode:\(resolved.rawValue)|\(cleaned)]]"
        }
        return "[[barcode:\(resolved.rawValue):\(displayMode.rawValue)|\(cleaned)]]"
    }

    public static func extractEmbeddedBarcodes(from markdown: String) -> [CurioNoteEmbeddedBarcode] {
        var found: [CurioNoteEmbeddedBarcode] = []
        var seen = Set<String>()

        // 1. Structured `[[barcode:<symbology>|<payload>]]` or `[[barcode:<symbology>:<mode>|<payload>]]` embed tokens
        var cursor = markdown.startIndex
        while let openRange = markdown.range(of: "[[barcode:", range: cursor..<markdown.endIndex),
              let closeRange = markdown.range(of: "]]", range: openRange.upperBound..<markdown.endIndex) {
            let inner = String(markdown[openRange.upperBound..<closeRange.lowerBound])
            let fullToken = String(markdown[openRange.lowerBound..<closeRange.upperBound])
            let parts = inner.split(separator: "|", maxSplits: 1).map(String.init)
            if parts.count == 2 {
                let specParts = parts[0].split(separator: ":", maxSplits: 1).map {
                    String($0).trimmingCharacters(in: .whitespacesAndNewlines)
                }
                let symRaw = specParts.first ?? ""
                let modeRaw = specParts.count > 1 ? specParts[1].lowercased() : ""
                let mode = CurioNoteBarcodeDisplayMode(rawValue: modeRaw) ?? .imageOnly
                let code = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                if !code.isEmpty {
                    let sym = BarcodeSymbologyKind(rawValue: symRaw) ?? BarcodeEngine.inferSymbology(for: code)
                    let item = CurioNoteEmbeddedBarcode(rawToken: fullToken, payload: code, symbology: sym, displayMode: mode)
                    if seen.insert(item.id).inserted {
                        found.append(item)
                    }
                }
            }
            cursor = closeRange.upperBound
        }

        // 2. Inline bullet barcode lines (`• EAN-13: `9780441172719``)
        for rawLine in markdown.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("• ") || trimmed.hasPrefix("- **") else { continue }
            if let firstTick = trimmed.firstIndex(of: "`"),
               let lastTick = trimmed.lastIndex(of: "`"),
               firstTick < lastTick {
                let code = String(trimmed[trimmed.index(after: firstTick)..<lastTick]).trimmingCharacters(in: .whitespacesAndNewlines)
                let lowerPrefix = String(trimmed[..<firstTick]).lowercased()
                let looksLikeBarcodeLine = lowerPrefix.contains("ean")
                    || lowerPrefix.contains("upc")
                    || lowerPrefix.contains("isbn")
                    || lowerPrefix.contains("qr")
                    || lowerPrefix.contains("code 128")
                    || lowerPrefix.contains("pdf417")
                    || lowerPrefix.contains("aztec")
                    || lowerPrefix.contains("barcode")
                if looksLikeBarcodeLine && !code.isEmpty {
                    let sym = BarcodeEngine.inferSymbology(for: code)
                    let item = CurioNoteEmbeddedBarcode(rawToken: trimmed, payload: code, symbology: sym)
                    if seen.insert(item.id).inserted {
                        found.append(item)
                    }
                }
            }
        }

        return found
    }

    public static func extractWikiLinkTokens(from markdown: String) -> [(rawToken: String, title: String, qualifier: String?)] {
        guard markdown.contains("[[") else { return [] }
        var results: [(String, String, String?)] = []
        var cursor = markdown.startIndex
        while let openRange = markdown.range(of: "[[", range: cursor..<markdown.endIndex),
              let closeRange = markdown.range(of: "]]", range: openRange.upperBound..<markdown.endIndex) {
            let inner = String(markdown[openRange.upperBound..<closeRange.lowerBound])
            if !inner.contains("\n")
                && !inner.trimmingCharacters(in: .whitespaces).isEmpty
                && !inner.lowercased().hasPrefix("barcode:") {
                let fullToken = String(markdown[openRange.lowerBound..<closeRange.upperBound])
                let trimmedInner = inner.trimmingCharacters(in: .whitespaces)
                if trimmedInner.lowercased().hasPrefix("doc:") {
                    let rawShortID = String(trimmedInner.dropFirst(4)).trimmingCharacters(in: .whitespaces)
                    if !rawShortID.isEmpty {
                        results.append((fullToken, "Protected Item (\(rawShortID))", rawShortID))
                    }
                } else {
                    let parts = inner.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map {
                        String($0).trimmingCharacters(in: .whitespaces)
                    }
                    let title = parts.first ?? ""
                    let qualifier: String? = (parts.count > 1 && !parts[1].isEmpty) ? parts[1] : nil
                    if !title.isEmpty || qualifier != nil {
                        results.append((fullToken, title, qualifier))
                    }
                }
            }
            cursor = closeRange.upperBound
        }
        return results
    }

    public static func cleanPreviewSnippet(from markdown: String, maxLength: Int = 120) -> String {
        let multiLine = cleanListDisplayPreview(from: markdown, maxLines: 1)
        guard !multiLine.isEmpty else { return "" }
        return multiLine.count > maxLength ? String(multiLine.prefix(maxLength)) + "…" : multiLine
    }

    /// Produces a clean, human-readable multi-line preview for Notes list & sidebar rows:
    /// - Shows ONLY the display text of `[[Display|Qualifier]]` and `[Display](url)` links (never the qualifier, brackets, or URL)
    /// - Completely omits links that have no display text (e.g. `[[|SUBAP2]]` or `[](https://...)`)
    /// - Completely omits visual block markers (`---`, `===`, ```` ``` ````, `:::text`, `:::`, `[[barcode:...]]`)
    public static func cleanListDisplayPreview(from markdown: String, maxLines: Int = 3) -> String {
        guard !markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "" }
        var cleanedLines: [String] = []
        var insideCodeFence = false

        for rawLine in markdown.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("```") {
                insideCodeFence.toggle()
                continue
            }
            if trimmed == "---" || trimmed == "===" || trimmed == ":::text" || trimmed == ":::" || trimmed.isEmpty {
                continue
            }

            var line = trimmed
            if !insideCodeFence {
                for prefix in ["### ", "## ", "# ", "○ ", "◉ ", "- [ ] ", "- [x] ", "- [X] ", "• ", "- ", "* ", "> "] where line.hasPrefix(prefix) {
                    line.removeFirst(prefix.count)
                    break
                }
            }

            // Strip inline barcode tokens completely from sidebar text preview
            line = replacingNoteInlineTokensForDisplayOnly(in: line)
            line = line
                .replacingOccurrences(of: "**", with: "")
                .replacingOccurrences(of: "`", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)

            if !line.isEmpty {
                cleanedLines.append(line)
                if cleanedLines.count >= maxLines {
                    break
                }
            }
        }

        return cleanedLines.joined(separator: "\n")
    }

    /// Converts all inline `[[...]]` and `[...](...)` tokens in `line` to their visible display text ONLY,
    /// omitting any link or barcode embed whose display text is empty.
    public static func replacingNoteInlineTokensForDisplayOnly(in line: String) -> String {
        let segments = CurioNoteInlineLinkCodec.parse(line)
        return segments.map(\.text).joined()
    }

    public static func wordCount(in markdown: String) -> Int {
        cleanListDisplayPreview(from: markdown, maxLines: 10_000)
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .count
    }
}

// MARK: - 2A. Apple Notes Automatic Title Derivation Engine

public enum CurioNoteTitleEngine {
    public static let defaultBlankTitle = "New Note"

    public static func isPlaceholderTitle(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty
            || trimmed == defaultBlankTitle
            || trimmed == "Untitled Note"
    }

    /// Derives an Apple Notes–style title from the first non-empty display line (or first few words when a single paragraph is long).
    /// Returns `""` when the note body contains no visible text yet.
    public static func deriveTitle(
        fromBodyMarkdown markdown: String,
        maxCharacters: Int = 64,
        maxWords: Int = 10
    ) -> String {
        let firstDisplayLine = CurioNoteMarkdownEngine
            .cleanListDisplayPreview(from: markdown, maxLines: 1)
            .components(separatedBy: .newlines)
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !firstDisplayLine.isEmpty else { return "" }

        let words = firstDisplayLine
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)
        guard !words.isEmpty else { return "" }

        let normalizedFull = words.joined(separator: " ")
        if words.count <= maxWords && normalizedFull.count <= maxCharacters {
            return normalizedFull
        }

        var chosen: [String] = []
        var totalLength = 0
        for word in words.prefix(maxWords) {
            if chosen.isEmpty {
                if word.count > maxCharacters {
                    return String(word.prefix(maxCharacters))
                }
                chosen.append(word)
                totalLength = word.count
            } else {
                let candidateLength = totalLength + 1 + word.count
                if candidateLength > maxCharacters {
                    break
                }
                chosen.append(word)
                totalLength = candidateLength
            }
        }

        var clamped = chosen.joined(separator: " ")
        while let last = clamped.last, [",", ";", ":", "—", "-"].contains(String(last)) {
            clamped.removeLast()
            clamped = clamped.trimmingCharacters(in: .whitespaces)
        }
        return clamped
    }

    /// Returns `true` when `storedTitle` has not been manually customized away from the note's default or auto-derived title.
    public static func isTitleAutoDerived(storedTitle: String, bodyMarkdown: String) -> Bool {
        let cleanStored = storedTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let derived = deriveTitle(fromBodyMarkdown: bodyMarkdown)
        if derived.isEmpty {
            return isPlaceholderTitle(cleanStored)
        }
        return cleanStored.isEmpty || cleanStored == derived
    }

    /// Resolves the persisted title string for storage (`"New Note"` until text is written, derived first line/words unless manually changed).
    public static func resolvedStoredTitle(
        explicitTitle: String?,
        bodyMarkdown: String,
        isManuallyCustomized: Bool? = nil
    ) -> String {
        let derived = deriveTitle(fromBodyMarkdown: bodyMarkdown)
        let cleanExplicit = explicitTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if let isManuallyCustomized {
            if isManuallyCustomized && !cleanExplicit.isEmpty {
                return cleanExplicit
            }
            return derived.isEmpty ? defaultBlankTitle : derived
        }

        if !cleanExplicit.isEmpty && !isPlaceholderTitle(cleanExplicit) {
            return cleanExplicit
        }
        return derived.isEmpty ? defaultBlankTitle : derived
    }
}

// MARK: - 2B. Rich Inline Link Codec & Visual Note Block Engine (Display-Only Links + Native Visual Blocks)

public enum CurioNoteInlineLinkTarget: Hashable, Sendable {
    case document(qualifier: String?)
    case externalURL(String)

    public static let urlScheme = "curio-notelink"

    public func encodedAttributeURL() -> URL? {
        var comps = URLComponents()
        comps.scheme = Self.urlScheme
        switch self {
        case .document(let qualifier):
            comps.host = "doc"
            if let qualifier, !qualifier.isEmpty {
                comps.queryItems = [URLQueryItem(name: "q", value: qualifier)]
            }
        case .externalURL(let rawURL):
            comps.host = "web"
            comps.queryItems = [URLQueryItem(name: "u", value: rawURL)]
        }
        return comps.url
    }

    public static func decode(from url: URL) -> CurioNoteInlineLinkTarget? {
        if url.scheme?.lowercased() == urlScheme,
           let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            if comps.host == "doc" {
                let q = comps.queryItems?.first(where: { $0.name == "q" })?.value
                return .document(qualifier: (q?.isEmpty == false) ? q : nil)
            } else if comps.host == "web",
                      let u = comps.queryItems?.first(where: { $0.name == "u" })?.value,
                      !u.isEmpty {
                return .externalURL(u)
            }
        }
        let abs = url.absoluteString
        if !abs.isEmpty {
            return .externalURL(abs)
        }
        return nil
    }
}

public struct CurioNoteInlineTextSegment: Hashable, Sendable {
    public let text: String
    public let linkTarget: CurioNoteInlineLinkTarget?

    public init(text: String, linkTarget: CurioNoteInlineLinkTarget? = nil) {
        self.text = text
        self.linkTarget = linkTarget
    }
}

public enum CurioNoteInlineLinkCodec {
    /// Parses markdown text into display-only text segments and optional link targets.
    /// - `[[Apple One Premier|SUBAP2]]` -> `text: "Apple One Premier", linkTarget: .document(qualifier: "SUBAP2")`
    /// - `[[|SUBAP2]]` (empty display text) -> omitted completely!
    /// - `[Apple Guide](https://apple.com)` -> `text: "Apple Guide", linkTarget: .externalURL("https://apple.com")`
    /// - `[](https://apple.com)` (empty display text) -> omitted completely!
    public static func parse(_ markdown: String) -> [CurioNoteInlineTextSegment] {
        guard markdown.contains("[") else {
            return markdown.isEmpty ? [] : [CurioNoteInlineTextSegment(text: markdown)]
        }

        var segments: [CurioNoteInlineTextSegment] = []
        var plainBuffer = ""
        var idx = markdown.startIndex

        func flushPlain() {
            if !plainBuffer.isEmpty {
                segments.append(CurioNoteInlineTextSegment(text: plainBuffer))
                plainBuffer = ""
            }
        }

        while idx < markdown.endIndex {
            // 1. Check `[[...]]` Wiki / Barcode token
            if markdown[idx...].hasPrefix("[[") {
                let innerStart = markdown.index(idx, offsetBy: 2)
                if let closeRange = markdown.range(of: "]]", range: innerStart..<markdown.endIndex) {
                    let inner = String(markdown[innerStart..<closeRange.lowerBound])
                    if !inner.contains("\n") {
                        flushPlain()
                        if inner.lowercased().hasPrefix("barcode:") {
                            // Inline barcode token is rendered as a visual barcode block, never raw text
                        } else if inner.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("doc:") {
                            let shortID = String(inner.trimmingCharacters(in: .whitespaces).dropFirst(4))
                                .trimmingCharacters(in: .whitespaces)
                            if !shortID.isEmpty {
                                segments.append(
                                    CurioNoteInlineTextSegment(
                                        text: "Protected Item (\(shortID))",
                                        linkTarget: .document(qualifier: shortID)
                                    )
                                )
                            }
                        } else {
                            let rawParts = inner.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
                            let displayTitle = (rawParts.first ?? "").trimmingCharacters(in: .whitespaces)
                            let qualifier: String? = (rawParts.count > 1)
                                ? {
                                    let q = rawParts[1].trimmingCharacters(in: .whitespaces)
                                    return q.isEmpty ? nil : q
                                }()
                                : nil
                            if !displayTitle.isEmpty {
                                segments.append(
                                    CurioNoteInlineTextSegment(
                                        text: displayTitle,
                                        linkTarget: .document(qualifier: qualifier)
                                    )
                                )
                            }
                        }
                        idx = closeRange.upperBound
                        continue
                    }
                }
            }

            // 2. Check `[Display](URL)` standard Markdown link (excluding `![...]` image syntax)
            if markdown[idx] == "[" {
                let isImageBang = (idx > markdown.startIndex && markdown[markdown.index(before: idx)] == "!")
                if !isImageBang {
                    let labelStart = markdown.index(after: idx)
                    if let closeBracket = markdown[labelStart...].firstIndex(of: "]"),
                       !markdown[labelStart..<closeBracket].contains("\n") {
                        let afterBracket = markdown.index(after: closeBracket)
                        if afterBracket < markdown.endIndex && markdown[afterBracket] == "(" {
                            let urlStart = markdown.index(after: afterBracket)
                            if let closeParen = markdown[urlStart...].firstIndex(of: ")"),
                               !markdown[urlStart..<closeParen].contains("\n") {
                                flushPlain()
                                let displayLabel = String(markdown[labelStart..<closeBracket]).trimmingCharacters(in: .whitespaces)
                                let rawURL = String(markdown[urlStart..<closeParen]).trimmingCharacters(in: .whitespaces)
                                if !displayLabel.isEmpty && !rawURL.isEmpty {
                                    segments.append(
                                        CurioNoteInlineTextSegment(
                                            text: displayLabel,
                                            linkTarget: .externalURL(rawURL)
                                        )
                                    )
                                }
                                idx = markdown.index(after: closeParen)
                                continue
                            }
                        }
                    }
                }
            }

            plainBuffer.append(markdown[idx])
            idx = markdown.index(after: idx)
        }

        flushPlain()
        return segments
    }

    public static func serialize(_ segments: [CurioNoteInlineTextSegment]) -> String {
        var out = ""
        for seg in segments {
            guard let target = seg.linkTarget else {
                out.append(seg.text)
                continue
            }
            // Preserve any leading/trailing spaces the user typed at the boundary of a link outside the link token
            let leadingWS = String(seg.text.prefix { $0 == " " || $0 == "\t" || $0 == "\n" })
            let trailingWS = String(seg.text.reversed().prefix { $0 == " " || $0 == "\t" || $0 == "\n" }.reversed())
            let coreTitle = seg.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !coreTitle.isEmpty else {
                out.append(leadingWS)
                continue
            }
            out.append(leadingWS)
            switch target {
            case .document(let qualifier):
                out.append(CurioNoteMarkdownEngine.makeWikiLinkToken(title: coreTitle, shortID: qualifier))
            case .externalURL(let urlStr):
                let safeLabel = coreTitle.replacingOccurrences(of: "]", with: "")
                out.append("[\(safeLabel)](\(urlStr))")
            }
            out.append(trailingWS)
        }
        return out
    }
}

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
            // Trim single synthetic boundary empty line adjacent to visual blocks while preserving user spacing
            let joined = paraLines.joined(separator: "\n")
            blocks.append(CurioNoteCanvasBlock(kind: .paragraph(joined)))
            paraLines.removeAll(keepingCapacity: true)
        }

        while i < lines.count {
            let raw = lines[i]
            let trimmed = raw.trimmingCharacters(in: .whitespaces)

            // 1. Visual Divider (`---` = Thin light grey line, `===` = Slightly thicker light grey line)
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
            if trimmed.hasPrefix("[[barcode:") && trimmed.hasSuffix("]]"),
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
            }
        }
        return chunks.joined(separator: "\n\n")
    }
}

// MARK: - 3. CurioVaultSessionStore Notes & Notebooks Operations

public struct ResolvedNoteFields: Sendable {
    public let titleFieldID: UUID
    public let bodyFieldID: UUID
    public let tagsFieldID: UUID?
    public let linkedDocumentsFieldID: UUID?
    public let attachmentsFieldID: UUID?
}

extension CurioVaultSessionStore {
    public var quickNotesCollection: CollectionSchema? {
        collections.first(where: { $0.containerKind == .quickNotesInbox })
    }

    public var userNotebooks: [CollectionSchema] {
        collections
            .filter { $0.containerKind == .notebook }
            .sorted {
                if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
                return $0.createdAt < $1.createdAt
            }
    }

    public var allNoteContainers: [CollectionSchema] {
        var result: [CollectionSchema] = []
        if let qn = quickNotesCollection { result.append(qn) }
        result.append(contentsOf: userNotebooks)
        return result
    }

    public func resolvedNoteFields(for collectionID: UUID) -> ResolvedNoteFields? {
        let colFields = fieldsByCollection[collectionID] ?? []
        guard let titleF = colFields.first(where: \.isPrimaryTitle) ?? colFields.first(where: { $0.kind == .text }),
              let bodyF = colFields.first(where: { $0.kind == .multilineText }) ?? colFields.dropFirst().first(where: { $0.kind == .text }) else {
            return nil
        }
        return ResolvedNoteFields(
            titleFieldID: titleF.id,
            bodyFieldID: bodyF.id,
            tagsFieldID: colFields.first(where: { $0.kind == .multiSelect })?.id,
            linkedDocumentsFieldID: colFields.first(where: { $0.kind == .documents })?.id,
            attachmentsFieldID: colFields.first(where: { $0.kind == .group && $0.configuration.groupItemKind == .image })?.id
        )
    }

    public func ensureNoteAttachmentsField(for collectionID: UUID) throws -> UUID {
        if let existing = resolvedNoteFields(for: collectionID)?.attachmentsFieldID {
            return existing
        }
        let fieldID = (collectionID == NotesCollectionSpec.quickNotesCollectionID)
            ? NotesCollectionSpec.quickNotesAttachmentsFieldID
            : UUID()
        let nextSort = ((fieldsByCollection[collectionID] ?? []).map(\.sortOrder).max() ?? 3) + 1
        let field = FieldDefinition(
            id: fieldID,
            collectionID: collectionID,
            name: "Attachments",
            kind: .group,
            sortOrder: nextSort,
            showInTable: false,
            showInCard: false,
            configuration: FieldConfiguration(
                isHiddenInDetail: true,
                hideIfEmptyInList: true,
                showCaptionInList: false,
                groupItemKind: .image,
                groupRepeatMode: .dynamic
            )
        )
        try saveField(field, scheduleSync: false)
        return fieldID
    }

    @discardableResult
    public func ensureQuickNotesInitialized(
        seedStarterNoteIfFirstTime: Bool = false,
        scheduleSync: Bool = false
    ) throws -> CollectionSchema {
        let col: CollectionSchema
        if let existing = quickNotesCollection {
            col = existing
        } else {
            let created = NotesCollectionSpec.makeQuickNotesSchema()
            try updateCollection(created, scheduleSync: false)
            col = created
        }

        let existingFields = fieldsByCollection[col.id] ?? []
        let existingIDs = Set(existingFields.map(\.id))
        var addedFields = false
        if existingFields.isEmpty || !existingFields.contains(where: { $0.kind == .group && $0.configuration.groupItemKind == .image }) {
            for field in NotesCollectionSpec.makeNotebookFields(for: col.id, useQuickNotesDeterministicIDs: col.id == NotesCollectionSpec.quickNotesCollectionID)
            where !existingIDs.contains(field.id) {
                if existingFields.contains(where: { $0.name == field.name && $0.kind == field.kind }) {
                    continue
                }
                try saveField(field, scheduleSync: false)
                addedFields = true
            }
        }

        if seedStarterNoteIfFirstTime,
           totalDocumentCount(in: col.id) == 0,
           !UserDefaults.standard.bool(forKey: NotesCollectionSpec.starterWelcomeSeededKey) {
            UserDefaults.standard.set(true, forKey: NotesCollectionSpec.starterWelcomeSeededKey)
            let sampleLinkDoc = orderedDocumentIDs.compactMap { documentsByID[$0] }.first { doc in
                guard let c = collections.first(where: { $0.id == doc.collectionID }) else { return false }
                return c.containerKind == .collection && !c.isLocked
            }
            let linkLine: String
            let linkedIDs: [UUID]
            if let sample = sampleLinkDoc {
                let sampleFields = fieldsByCollection[sample.collectionID] ?? []
                let token = CurioNoteMarkdownEngine.makeWikiLinkToken(
                    title: sample.primaryTitle(fields: sampleFields),
                    shortID: sample.shortID
                )
                linkLine = "- Linked record example: \(token)"
                linkedIDs = [sample.id]
            } else {
                linkLine = "- Use **Link Document** in the note bar to connect any collection record"
                linkedIDs = []
            }

            let starterBody = """
            # Welcome to Curio Notes

            Capture freeform thoughts, Markdown checklists, scanned barcodes, and direct links to your structured collections.

            ## Quick Tryout Checklist
            - [x] Open **Quick Notes** or create a custom **Notebook** in the sidebar
            - [ ] Toggle checklist items with a single click or tap
            - [ ] Open **Barcode Studio** to scan or create QR and product barcodes
            \(linkLine)
            """
            _ = try createNote(
                in: col.id,
                title: "Field Notes & Workspace Scratchpad",
                bodyMarkdown: starterBody,
                tags: ["Checklist", "Reference"],
                explicitLinkedDocumentIDs: linkedIDs,
                scheduleSync: false
            )
        }

        if scheduleSync && addedFields {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
        return col
    }

    @discardableResult
    public func createNotebook(
        name: String,
        subtitle: String = "",
        iconName: String = "book.pages",
        accentHex: String = "#007AFF",
        isLocked: Bool = false,
        scheduleSync: Bool = true
    ) throws -> CollectionSchema {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? "Untitled Notebook" : trimmed
        let nextSort = (userNotebooks.map(\.sortOrder).max() ?? -1) + 1
        if isLocked {
            _ = try vaultKeyManager.resolveOrCreateActiveKey()
        }
        let notebook = CollectionSchema(
            containerKind: .notebook,
            name: finalName,
            subtitle: subtitle.trimmingCharacters(in: .whitespacesAndNewlines),
            iconName: iconName,
            showsIcon: true,
            accentHex: accentHex,
            isLocked: isLocked,
            defaultLayout: .table,
            autoFillEnabled: false,
            showSummaryRibbon: false,
            showItemCountInSummary: false,
            sortOrder: nextSort,
            itemSingularName: "note",
            itemPluralName: "notes",
            browsingMode: .list
        )
        try updateCollection(notebook, scheduleSync: false)
        if isLocked {
            unlockedCollectionIDs.insert(notebook.id)
        }
        for field in NotesCollectionSpec.makeNotebookFields(for: notebook.id, useQuickNotesDeterministicIDs: false) {
            try saveField(field, scheduleSync: false)
        }
        if scheduleSync {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
        }
        return notebook
    }

    @discardableResult
    public func createNote(
        in notebookOrInboxID: UUID? = nil,
        title: String = "",
        bodyMarkdown: String = "",
        tags: [String] = [],
        explicitLinkedDocumentIDs: [UUID] = [],
        isFavorite: Bool = false,
        scheduleSync: Bool = true
    ) throws -> DocumentRecord {
        let targetCol: CollectionSchema
        if let requestedID = notebookOrInboxID,
           let existing = collections.first(where: { $0.id == requestedID && $0.containerKind.isNoteContainer }) {
            targetCol = existing
        } else {
            targetCol = try ensureQuickNotesInitialized(scheduleSync: false)
        }

        let currentCount = totalDocumentCount(in: targetCol.id)
        if let delegate = hostDelegate, !delegate.vaultSessionCanInsertDocuments(currentCountInCollection: currentCount, adding: 1) {
            delegate.vaultSessionDidHitFreeTierLimit()
            throw NSError(domain: "CurioNotes", code: 402, userInfo: [NSLocalizedDescriptionKey: "Free tier limit reached in \(targetCol.name)."])
        }

        guard let nf = resolvedNoteFields(for: targetCol.id) else {
            throw NSError(domain: "CurioNotes", code: 500, userInfo: [NSLocalizedDescriptionKey: "Missing canonical fields on note container."])
        }

        let mentions = resolveNoteMentions(in: bodyMarkdown)
        var mergedLinkIDs: [UUID] = []
        var seen = Set<UUID>()
        for id in explicitLinkedDocumentIDs + mentions.compactMap(\.resolvedDocumentID) where documentsByID[id] != nil && seen.insert(id).inserted {
            mergedLinkIDs.append(id)
        }

        let finalTitle = CurioNoteTitleEngine.resolvedStoredTitle(
            explicitTitle: title,
            bodyMarkdown: bodyMarkdown
        )
        var values: [UUID: FieldValue] = [
            nf.titleFieldID: .text(finalTitle),
            nf.bodyFieldID: .text(bodyMarkdown)
        ]
        if let tagsID = nf.tagsFieldID, !tags.isEmpty {
            values[tagsID] = .multiSelect(tags)
        }
        if let linksID = nf.linkedDocumentsFieldID, !mergedLinkIDs.isEmpty {
            values[linksID] = .documentRefs(mergedLinkIDs)
        }

        let note = DocumentRecord(
            collectionID: targetCol.id,
            isFavorite: isFavorite,
            values: values
        )
        return try upsertDocument(note, editedFieldIDs: Set(values.keys), scheduleSync: scheduleSync)
    }

    @discardableResult
    public func updateNoteContent(
        noteID: UUID,
        title: String? = nil,
        bodyMarkdown: String? = nil,
        tags: [String]? = nil,
        additionalLinkedDocumentIDs: [UUID] = [],
        isTitleManuallyCustomized: Bool? = nil,
        scheduleSync: Bool = true
    ) throws -> DocumentRecord? {
        guard var doc = documentsByID[noteID],
              let nf = resolvedNoteFields(for: doc.collectionID) else {
            return nil
        }

        let previousTitle: String = {
            if case .text(let s) = doc.values[nf.titleFieldID] { return s }
            return ""
        }()
        let previousBody: String = {
            if case .text(let s) = doc.values[nf.bodyFieldID] { return s }
            return ""
        }()
        let wasAutoDerived = CurioNoteTitleEngine.isTitleAutoDerived(
            storedTitle: previousTitle,
            bodyMarkdown: previousBody
        )

        var edited = Set<UUID>()
        let effectiveBody: String
        if let bodyMarkdown {
            doc.values[nf.bodyFieldID] = .text(bodyMarkdown)
            edited.insert(nf.bodyFieldID)
            effectiveBody = bodyMarkdown
        } else {
            effectiveBody = previousBody
        }

        if let title {
            let cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedTitle: String
            if let isTitleManuallyCustomized {
                resolvedTitle = CurioNoteTitleEngine.resolvedStoredTitle(
                    explicitTitle: cleaned,
                    bodyMarkdown: effectiveBody,
                    isManuallyCustomized: isTitleManuallyCustomized
                )
            } else if cleaned.isEmpty || (CurioNoteTitleEngine.isPlaceholderTitle(cleaned) && wasAutoDerived) {
                resolvedTitle = CurioNoteTitleEngine.resolvedStoredTitle(
                    explicitTitle: nil,
                    bodyMarkdown: effectiveBody,
                    isManuallyCustomized: false
                )
            } else {
                resolvedTitle = cleaned
            }
            doc.values[nf.titleFieldID] = .text(resolvedTitle)
            edited.insert(nf.titleFieldID)
        } else if bodyMarkdown != nil && wasAutoDerived {
            let resolvedTitle = CurioNoteTitleEngine.resolvedStoredTitle(
                explicitTitle: nil,
                bodyMarkdown: effectiveBody,
                isManuallyCustomized: false
            )
            if resolvedTitle != previousTitle {
                doc.values[nf.titleFieldID] = .text(resolvedTitle)
                edited.insert(nf.titleFieldID)
            }
        }

        if let tags, let tagsID = nf.tagsFieldID {
            var cleanTags: [String] = []
            var seenTags = Set<String>()
            for rawTag in tags {
                let t = rawTag.trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty && seenTags.insert(t.lowercased()).inserted {
                    cleanTags.append(t)
                }
            }
            doc.values[tagsID] = cleanTags.isEmpty ? .empty : .multiSelect(cleanTags)
            edited.insert(tagsID)
        }

        if let linksID = nf.linkedDocumentsFieldID {
            let mentions = resolveNoteMentions(in: effectiveBody)
            var existingExplicit: [UUID] = []
            if bodyMarkdown == nil, case .documentRefs(let current) = doc.values[linksID] {
                existingExplicit = current
            }
            var merged: [UUID] = []
            var seen = Set<UUID>()
            for id in existingExplicit + additionalLinkedDocumentIDs + mentions.compactMap(\.resolvedDocumentID)
            where id != noteID && documentsByID[id] != nil && seen.insert(id).inserted {
                merged.append(id)
            }
            doc.values[linksID] = merged.isEmpty ? .empty : .documentRefs(merged)
            edited.insert(linksID)
        }

        doc.updatedAt = Date()
        return try upsertDocument(doc, editedFieldIDs: edited, scheduleSync: scheduleSync)
    }

    public func readNotePayload(for doc: DocumentRecord) -> (title: String, bodyMarkdown: String, tags: [String], linkedDocumentIDs: [UUID]) {
        let fields = fieldsByCollection[doc.collectionID] ?? []
        let title = doc.primaryTitle(fields: fields)
        guard let nf = resolvedNoteFields(for: doc.collectionID) else {
            return (title, "", [], [])
        }
        let body: String = {
            if case .text(let s) = doc.values[nf.bodyFieldID] { return s }
            return ""
        }()
        let tags: [String] = {
            if let tid = nf.tagsFieldID, case .multiSelect(let arr) = doc.values[tid] { return arr }
            return []
        }()
        let links: [UUID] = {
            if let lid = nf.linkedDocumentsFieldID, case .documentRefs(let ids) = doc.values[lid] { return ids }
            return []
        }()
        return (title, body, tags, links)
    }

    /// Returns `true` when a note has no custom title, no body text, no attached images, no cover banner, and no tags.
    public func isNoteCompletelyEmpty(_ noteID: UUID) -> Bool {
        guard let doc = documentsByID[noteID],
              let col = collections.first(where: { $0.id == doc.collectionID }),
              col.containerKind.isNoteContainer else {
            return false
        }
        guard doc.coverBanner == nil, noteAttachedImages(for: doc).isEmpty else {
            return false
        }
        let payload = readNotePayload(for: doc)
        guard payload.tags.isEmpty else {
            return false
        }
        let hasBodyText = !payload.bodyMarkdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if hasBodyText {
            return false
        }
        return CurioNoteTitleEngine.isPlaceholderTitle(payload.title)
    }

    public func registerEphemeralNewNote(_ noteID: UUID) {
        if isNoteCompletelyEmpty(noteID) {
            ephemeralNewNoteIDs.insert(noteID)
        }
    }

    /// Auto-deletes a newly created blank note when the user exits it without writing text, setting a custom title, or adding tags/images.
    @discardableResult
    public func discardEphemeralNoteIfEmpty(
        _ noteID: UUID,
        scheduleSync: Bool = true
    ) -> Bool {
        guard ephemeralNewNoteIDs.contains(noteID) else { return false }
        ephemeralNewNoteIDs.remove(noteID)
        guard isNoteCompletelyEmpty(noteID) else { return false }
        try? deleteDocuments(ids: [noteID], recordUndo: false, scheduleSync: scheduleSync)
        syncShareTargetCatalogToSpool()
        return true
    }

    public func resolveNoteMentions(in markdown: String) -> [CurioNoteDocumentMention] {
        let rawTokens = CurioNoteMarkdownEngine.extractWikiLinkTokens(from: markdown)
        guard !rawTokens.isEmpty else { return [] }

        let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        let unlockedCols = Dictionary(
            uniqueKeysWithValues: collections
                .filter { isCollectionUnlocked($0) && !(isOffline && $0.containerKind == .webClips) }
                .map { ($0.id, $0) }
        )

        var mentions: [CurioNoteDocumentMention] = []
        var seenTokens = Set<String>()
        for token in rawTokens where seenTokens.insert(token.rawToken).inserted {
            var matchedDoc: DocumentRecord?
            if let qual = token.qualifier {
                if let uuid = UUID(uuidString: qual), let doc = documentsByID[uuid], unlockedCols[doc.collectionID] != nil {
                    matchedDoc = doc
                } else {
                    matchedDoc = orderedDocumentIDs.compactMap { documentsByID[$0] }.first {
                        unlockedCols[$0.collectionID] != nil && $0.shortID.caseInsensitiveCompare(qual) == .orderedSame
                    }
                }
            }
            if matchedDoc == nil && !token.title.isEmpty {
                matchedDoc = orderedDocumentIDs.compactMap { documentsByID[$0] }.first { doc in
                    guard unlockedCols[doc.collectionID] != nil else { return false }
                    let f = fieldsByCollection[doc.collectionID] ?? []
                    return doc.primaryTitle(fields: f).caseInsensitiveCompare(token.title) == .orderedSame
                }
            }
            let col = matchedDoc.flatMap { unlockedCols[$0.collectionID] }
            let effectiveDisplayTitle: String
            if let matchedDoc,
               token.rawToken.lowercased().hasPrefix("[[doc:") {
                let targetFields = fieldsByCollection[matchedDoc.collectionID] ?? []
                let liveTitle = matchedDoc.primaryTitle(fields: targetFields).trimmingCharacters(in: .whitespacesAndNewlines)
                effectiveDisplayTitle = liveTitle.isEmpty ? token.title : liveTitle
            } else {
                effectiveDisplayTitle = token.title
            }
            mentions.append(
                CurioNoteDocumentMention(
                    rawToken: token.rawToken,
                    displayTitle: effectiveDisplayTitle,
                    resolvedDocumentID: matchedDoc?.id,
                    collectionName: col?.name,
                    accentHex: col?.accentHex
                )
            )
        }
        return mentions
    }

    public func notesMentioningDocument(_ targetDocumentID: UUID) -> [DocumentRecord] {
        let unlockedNoteCols = Set(
            collections
                .filter { $0.containerKind.isNoteContainer && isCollectionUnlocked($0) }
                .map(\.id)
        )
        guard !unlockedNoteCols.isEmpty else { return [] }

        var results: [DocumentRecord] = []
        for docID in orderedDocumentIDs {
            guard let note = documentsByID[docID],
                  unlockedNoteCols.contains(note.collectionID),
                  let nf = resolvedNoteFields(for: note.collectionID),
                  let linksID = nf.linkedDocumentsFieldID,
                  case .documentRefs(let ids) = note.values[linksID],
                  ids.contains(targetDocumentID) else {
                continue
            }
            results.append(note)
        }
        return results
    }

    public func noteAttachedImages(for doc: DocumentRecord) -> [MediaReference] {
        let latest = documentsByID[doc.id] ?? doc
        guard let attID = resolvedNoteFields(for: latest.collectionID)?.attachmentsFieldID,
              case .group(let items) = latest.values[attID] else {
            return []
        }
        return items.compactMap { item in
            if case .media(let ref) = item { return ref }
            return nil
        }
    }

    @discardableResult
    public func attachImageDataToNote(
        _ data: Data,
        filename: String = "note-photo.png",
        noteID: UUID,
        scheduleSync: Bool = true
    ) throws -> MediaReference {
        guard var doc = documentsByID[noteID] else {
            throw NSError(domain: "CurioNotes", code: 404, userInfo: [NSLocalizedDescriptionKey: "Note not found."])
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

        let attFieldID = try ensureNoteAttachmentsField(for: doc.collectionID)
        let mediaRef = try mediaVault.ingestImageData(
            data,
            originalFilename: filename,
            encryptionKeyForLockedCollection: encKey
        )

        var existingItems: [FieldValue] = []
        if case .group(let cur) = doc.values[attFieldID] {
            existingItems = cur
        }
        if !existingItems.contains(where: {
            if case .media(let r) = $0 { return r.sha256.caseInsensitiveCompare(mediaRef.sha256) == .orderedSame }
            return false
        }) {
            existingItems.append(.media(mediaRef))
        }

        doc.values[attFieldID] = .group(existingItems)
        doc.updatedAt = Date()
        _ = try upsertDocument(doc, editedFieldIDs: [attFieldID], scheduleSync: scheduleSync)
        return mediaRef
    }

    public func removeAttachedImageFromNote(
        sha256: String,
        noteID: UUID,
        scheduleSync: Bool = true
    ) throws {
        guard var doc = documentsByID[noteID],
              let attFieldID = resolvedNoteFields(for: doc.collectionID)?.attachmentsFieldID,
              case .group(let currentItems) = doc.values[attFieldID] else {
            return
        }
        let filtered = currentItems.filter { item in
            if case .media(let ref) = item {
                return ref.sha256.caseInsensitiveCompare(sha256) != .orderedSame
            }
            return true
        }
        doc.values[attFieldID] = filtered.isEmpty ? .empty : .group(filtered)
        doc.updatedAt = Date()
        _ = try upsertDocument(doc, editedFieldIDs: [attFieldID], scheduleSync: scheduleSync)
    }

    @discardableResult
    public func attachNoteCoverImageData(
        _ data: Data,
        filename: String = "note-cover.png",
        displaySize: NoteCoverDisplaySize? = nil,
        to noteID: UUID,
        scheduleSync: Bool = true
    ) throws -> MediaReference {
        guard var doc = documentsByID[noteID] else {
            throw NSError(domain: "CurioNotes", code: 404, userInfo: [NSLocalizedDescriptionKey: "Note not found."])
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
        doc.coverBanner = mediaRef
        doc.coverDisplaySize = displaySize ?? doc.coverDisplaySize ?? .large
        doc.updatedAt = Date()
        _ = try upsertDocument(doc, editedFieldIDs: [], scheduleSync: scheduleSync)
        return mediaRef
    }

    public func setNoteCoverDisplaySize(
        _ displaySize: NoteCoverDisplaySize,
        for noteID: UUID,
        scheduleSync: Bool = true
    ) throws {
        guard var doc = documentsByID[noteID] else { return }
        doc.coverDisplaySize = displaySize
        doc.updatedAt = Date()
        _ = try upsertDocument(doc, editedFieldIDs: [], scheduleSync: scheduleSync)
    }

    public func removeNoteCover(
        for noteID: UUID,
        scheduleSync: Bool = true
    ) throws {
        guard var doc = documentsByID[noteID] else { return }
        doc.coverBanner = nil
        doc.updatedAt = Date()
        _ = try upsertDocument(doc, editedFieldIDs: [], scheduleSync: scheduleSync)
    }

    public func unlockedWebClipDocuments(
        matching query: String = "",
        limit: Int = 40
    ) -> [(doc: DocumentRecord, col: CollectionSchema, title: String, subtitle: String)] {
        guard !CurioPrivacyPolicy.shared.isOfflineModeEnabled else { return [] }
        let webClipCols = Dictionary(
            uniqueKeysWithValues: collections
                .filter { $0.containerKind == .webClips && isCollectionUnlocked($0) }
                .map { ($0.id, $0) }
        )
        guard !webClipCols.isEmpty else { return [] }

        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var results: [(DocumentRecord, CollectionSchema, String, String)] = []
        for docID in orderedDocumentIDs {
            guard let doc = documentsByID[docID],
                  let col = webClipCols[doc.collectionID] else {
                continue
            }
            let fields = fieldsByCollection[col.id] ?? []
            let title = doc.primaryTitle(fields: fields)
            let urlSubtitle: String = {
                if let urlField = fields.first(where: { $0.kind == .url }),
                   case .text(let urlStr) = doc.values[urlField.id],
                   !urlStr.isEmpty {
                    return URL(string: urlStr)?.host ?? urlStr
                }
                return col.name
            }()
            if q.isEmpty
                || title.lowercased().contains(q)
                || urlSubtitle.lowercased().contains(q)
                || doc.shortID.lowercased().contains(q) {
                results.append((doc, col, title, urlSubtitle))
            }
            if results.count >= limit { break }
        }
        return results
    }
}

// MARK: - 4. Saved Barcodes Library & Note / Document Barcode Integration

public struct SavedBarcodeItem: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var payload: String
    public var notesMarkdown: String
    public var symbology: BarcodeSymbologyKind
    public var qrCorrectionLevel: BarcodeQRCorrectionLevel
    public var generationOptions: BarcodeGenerationOptions
    public var linkedDocumentID: UUID?
    public var createdAt: Date
    public var updatedAt: Date

    private enum CodingKeys: String, CodingKey {
        case id, title, payload, notesMarkdown, symbology, qrCorrectionLevel, generationOptions, linkedDocumentID, createdAt, updatedAt
    }

    public init(
        id: UUID = UUID(),
        title: String,
        payload: String,
        notesMarkdown: String = "",
        symbology: BarcodeSymbologyKind = .auto,
        qrCorrectionLevel: BarcodeQRCorrectionLevel = .medium,
        generationOptions: BarcodeGenerationOptions? = nil,
        linkedDocumentID: UUID? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        let resolvedOpts = generationOptions ?? BarcodeGenerationOptions(qrCorrectionLevel: qrCorrectionLevel)
        let resolvedSym = symbology == .auto ? BarcodeEngine.inferSymbology(for: payload) : symbology
        let normalizedPayload = BarcodeEngine.normalizePreservingControlStructureIfNeeded(
            payload,
            symbology: resolvedSym,
            options: resolvedOpts
        )
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = id
        self.title = cleanTitle.isEmpty ? Self.suggestedTitle(for: normalizedPayload, symbology: resolvedSym) : cleanTitle
        self.payload = normalizedPayload
        self.notesMarkdown = notesMarkdown
        self.symbology = resolvedSym
        self.qrCorrectionLevel = resolvedOpts.qrCorrectionLevel
        self.generationOptions = resolvedOpts
        self.linkedDocumentID = linkedDocumentID
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(UUID.self, forKey: .id)
        self.title = try c.decode(String.self, forKey: .title)
        self.payload = try c.decode(String.self, forKey: .payload)
        self.notesMarkdown = try c.decodeIfPresent(String.self, forKey: .notesMarkdown) ?? ""
        self.symbology = try c.decodeIfPresent(BarcodeSymbologyKind.self, forKey: .symbology) ?? .auto
        let qrLevel = try c.decodeIfPresent(BarcodeQRCorrectionLevel.self, forKey: .qrCorrectionLevel) ?? .medium
        self.qrCorrectionLevel = qrLevel
        self.generationOptions = try c.decodeIfPresent(BarcodeGenerationOptions.self, forKey: .generationOptions)
            ?? BarcodeGenerationOptions(qrCorrectionLevel: qrLevel)
        self.linkedDocumentID = try c.decodeIfPresent(UUID.self, forKey: .linkedDocumentID)
        self.createdAt = try c.decode(Date.self, forKey: .createdAt)
        self.updatedAt = try c.decode(Date.self, forKey: .updatedAt)
    }

    public static func suggestedTitle(for payload: String, symbology: BarcodeSymbologyKind = .auto) -> String {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Untitled Barcode" }
        let diag = BarcodeEngine.validate(payload: payload, symbology: symbology)
        switch diag.semanticKind {
        case .wifiNetwork(let ssid, _):
            return ssid.isEmpty ? "Wi-Fi Network" : ssid
        case .gs1DigitalLink:
            let parsed = BarcodePayloadParser.parse(payload, symbology: symbology)
            return parsed.isStructured ? parsed.title : "GS1 Digital Link"
        case .webURL(let rawURL):
            if let host = URL(string: rawURL)?.host?.replacingOccurrences(of: "www.", with: ""), !host.isEmpty {
                return host
            }
            return "Web Link"
        case .isbn13(let isbn):
            return "Book — \(isbn)"
        case .gs1Retail(let code):
            return "Product — \(code)"
        case .medicalUDI, .paymentQR, .smartHomeSetup, .aamvaID:
            let parsed = BarcodePayloadParser.parse(payload, symbology: symbology)
            return parsed.isStructured ? parsed.title : diag.semanticKind.badgeLabel
        case .curioDeepLink:
            return "Curio Document Link"
        case .email(let email):
            return email
        case .phone(let phone):
            return phone
        case .plainText:
            let parsed = BarcodePayloadParser.parse(payload, symbology: symbology)
            if parsed.isStructured {
                return parsed.title
            }
            let singleLine = trimmed.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
            if singleLine.count <= 32 {
                return singleLine
            }
            return String(singleLine.prefix(30)) + "…"
        }
    }
}

extension CurioVaultSessionStore {
    private var savedBarcodesFileURL: URL {
        storageRootURL.appendingPathComponent("saved_barcodes_v1.json", isDirectory: false)
    }

    public func loadSavedBarcodes() -> [SavedBarcodeItem] {
        _ = dataRevision
        guard let raw = try? Data(contentsOf: savedBarcodesFileURL), !raw.isEmpty else {
            return []
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let decoded = try? decoder.decode([SavedBarcodeItem].self, from: raw) else {
            return []
        }
        // SEC-02: Scrub any SavedBarcodeItem linked to a deleted document or a document inside a protected (`isLocked`) collection
        // so locked or deleted document barcodes never linger in plaintext `saved_barcodes_v1.json`.
        if !collections.isEmpty {
            let lockedCollectionIDs = Set(collections.filter(\.isLocked).map(\.id))
            let scrubbed = decoded.filter { item in
                guard let linkedID = item.linkedDocumentID else {
                    return true
                }
                guard let linkedDoc = documentsByID[linkedID] else {
                    return false
                }
                return !lockedCollectionIDs.contains(linkedDoc.collectionID)
            }
            if scrubbed.count != decoded.count {
                try? writeSavedBarcodes(scrubbed)
                return scrubbed.sorted { $0.updatedAt > $1.updatedAt }
            }
        }
        return decoded.sorted { $0.updatedAt > $1.updatedAt }
    }

    /// SEC-02: Immediately scrubs plaintext `saved_barcodes_v1.json` on disk if any linked document became locked or deleted (e.g. via sync or move).
    internal func scrubSavedBarcodesOnDiskIfNeeded() {
        guard !collections.isEmpty,
              FileManager.default.fileExists(atPath: savedBarcodesFileURL.path) else {
            return
        }
        _ = loadSavedBarcodes()
    }

    /// SEC-02: Purges any plaintext `saved_barcodes_v1.json` entries linked to `documentIDs` (e.g. when locking or deleting a collection/document).
    public func purgeSavedBarcodes(forDocumentIDs documentIDs: Set<UUID>) {
        guard !documentIDs.isEmpty,
              let raw = try? Data(contentsOf: savedBarcodesFileURL),
              !raw.isEmpty else {
            return
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let decoded = try? decoder.decode([SavedBarcodeItem].self, from: raw) else {
            return
        }
        let filtered = decoded.filter { item in
            guard let linkedID = item.linkedDocumentID else { return true }
            return !documentIDs.contains(linkedID)
        }
        if filtered.count != decoded.count {
            try? writeSavedBarcodes(filtered)
        }
    }

    private func writeSavedBarcodes(_ items: [SavedBarcodeItem]) throws {
        try FileManager.default.createDirectory(at: storageRootURL, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let encoded = try encoder.encode(items)
        #if os(iOS)
        try encoded.write(to: savedBarcodesFileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try encoded.write(to: savedBarcodesFileURL, options: [.atomic])
        #endif
        dataRevision &+= 1
    }

    @discardableResult
    public func upsertSavedBarcode(
        id: UUID? = nil,
        title: String,
        payload: String,
        notesMarkdown: String = "",
        symbology: BarcodeSymbologyKind = .auto,
        qrCorrectionLevel: BarcodeQRCorrectionLevel = .medium,
        generationOptions: BarcodeGenerationOptions? = nil,
        linkedDocumentID: UUID? = nil
    ) throws -> SavedBarcodeItem {
        guard !payload.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw NSError(domain: "CurioBarcodes", code: 400, userInfo: [NSLocalizedDescriptionKey: "Barcode content cannot be empty."])
        }
        // SEC-02: Never persist barcodes linked to a document in a protected (`isLocked`) collection into plaintext `saved_barcodes_v1.json`.
        if let linkedDocumentID,
           let linkedDoc = documentsByID[linkedDocumentID],
           let linkedCol = collections.first(where: { $0.id == linkedDoc.collectionID }),
           linkedCol.isLocked {
            throw CurioSecurityError.vaultLocked
        }
        var current = loadSavedBarcodes()
        let now = Date()
        let resolvedOpts = generationOptions ?? BarcodeGenerationOptions(qrCorrectionLevel: qrCorrectionLevel)
        let resolvedSym = symbology == .auto ? BarcodeEngine.inferSymbology(for: payload) : symbology
        let storedPayload = BarcodeEngine.normalizePreservingControlStructureIfNeeded(
            payload,
            symbology: resolvedSym,
            options: resolvedOpts
        )

        if let existingID = id, let idx = current.firstIndex(where: { $0.id == existingID }) {
            let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
            current[idx].title = cleanTitle.isEmpty ? SavedBarcodeItem.suggestedTitle(for: storedPayload, symbology: resolvedSym) : cleanTitle
            current[idx].payload = storedPayload
            current[idx].notesMarkdown = notesMarkdown
            current[idx].symbology = resolvedSym
            current[idx].qrCorrectionLevel = resolvedOpts.qrCorrectionLevel
            current[idx].generationOptions = resolvedOpts
            if let linkedDocumentID {
                current[idx].linkedDocumentID = linkedDocumentID
            }
            current[idx].updatedAt = now
            let updated = current[idx]
            try writeSavedBarcodes(current)
            return updated
        } else {
            let created = SavedBarcodeItem(
                id: id ?? UUID(),
                title: title,
                payload: storedPayload,
                notesMarkdown: notesMarkdown,
                symbology: resolvedSym,
                qrCorrectionLevel: resolvedOpts.qrCorrectionLevel,
                generationOptions: resolvedOpts,
                linkedDocumentID: linkedDocumentID,
                createdAt: now,
                updatedAt: now
            )
            current.insert(created, at: 0)
            try writeSavedBarcodes(current)
            return created
        }
    }

    /// Saves all non-empty barcodes on an unlocked collection document into Barcode Studio using the document's primary title.
    public func syncDocumentBarcodesToSavedStudio(
        documentID: UUID,
        additionalNoteText: String = ""
    ) {
        guard let doc = documentsByID[documentID],
              let col = collections.first(where: { $0.id == doc.collectionID }) else {
            purgeSavedBarcodes(forDocumentIDs: [documentID])
            return
        }
        if col.isLocked {
            purgeSavedBarcodes(forDocumentIDs: [documentID])
            return
        }
        guard col.containerKind == .collection else {
            return
        }
        let colFields = fieldsByCollection[col.id] ?? []
        var entries: [(payload: String, symbology: BarcodeSymbologyKind)] = []

        for field in colFields {
            if field.kind == .barcode {
                let raw = doc.values[field.id]?.stringValue.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !raw.isEmpty {
                    entries.append((raw, field.configuration.barcodeSymbology))
                }
            } else if field.kind == .group,
                      field.configuration.groupItemKind == .barcode,
                      case .group(let items) = doc.values[field.id] {
                for item in items {
                    let raw = item.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !raw.isEmpty {
                        entries.append((raw, field.configuration.barcodeSymbology))
                    }
                }
            }
        }

        guard !entries.isEmpty else { return }

        let docTitle = doc.primaryTitle(fields: colFields).trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveTitle = docTitle.isEmpty ? "Untitled" : docTitle
        let cleanNotes = additionalNoteText.trimmingCharacters(in: .whitespacesAndNewlines)
        var current = loadSavedBarcodes()
        let now = Date()
        var didMutate = false

        for idx in current.indices where current[idx].linkedDocumentID == doc.id {
            if current[idx].title != effectiveTitle {
                current[idx].title = effectiveTitle
                current[idx].updatedAt = now
                didMutate = true
            }
        }

        for entry in entries {
            let resolvedSym = entry.symbology == .auto
                ? BarcodeEngine.inferSymbology(for: entry.payload)
                : entry.symbology
            let storedPayload = BarcodeEngine.normalizePreservingControlStructureIfNeeded(
                entry.payload,
                symbology: resolvedSym
            )
            guard !storedPayload.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }

            let existingIndex = current.firstIndex(where: {
                $0.linkedDocumentID == doc.id && $0.payload == storedPayload
            }) ?? current.firstIndex(where: {
                $0.linkedDocumentID == nil && $0.payload == storedPayload
            })

            if let idx = existingIndex {
                var item = current[idx]
                var itemChanged = false
                if item.title != effectiveTitle {
                    item.title = effectiveTitle
                    itemChanged = true
                }
                if item.linkedDocumentID != doc.id {
                    item.linkedDocumentID = doc.id
                    itemChanged = true
                }
                if item.symbology != resolvedSym {
                    item.symbology = resolvedSym
                    itemChanged = true
                }
                if !cleanNotes.isEmpty && cleanNotes != storedPayload
                    && item.notesMarkdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    item.notesMarkdown = cleanNotes
                    itemChanged = true
                }
                if itemChanged {
                    item.updatedAt = now
                    current[idx] = item
                    didMutate = true
                }
            } else {
                let created = SavedBarcodeItem(
                    title: effectiveTitle,
                    payload: storedPayload,
                    notesMarkdown: (cleanNotes != storedPayload) ? cleanNotes : "",
                    symbology: resolvedSym,
                    linkedDocumentID: doc.id,
                    createdAt: now,
                    updatedAt: now
                )
                current.insert(created, at: 0)
                didMutate = true
            }
        }

        if didMutate {
            try? writeSavedBarcodes(current)
        }
    }

    public func deleteSavedBarcode(id: UUID) throws {
        var current = loadSavedBarcodes()
        current.removeAll { $0.id == id }
        try writeSavedBarcodes(current)
    }

    @discardableResult
    public func createNoteWithBarcode(
        in containerID: UUID? = nil,
        title: String = "",
        payload: String,
        notesMarkdown: String = "",
        symbology: BarcodeSymbologyKind = .auto,
        displayMode: CurioNoteBarcodeDisplayMode = .imageOnly,
        scheduleSync: Bool = true
    ) throws -> DocumentRecord {
        let resolvedSym = symbology == .auto ? BarcodeEngine.inferSymbology(for: payload) : symbology
        let embedToken = CurioNoteMarkdownEngine.makeBarcodeEmbedToken(
            payload: payload,
            symbology: resolvedSym,
            displayMode: displayMode
        )
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = notesMarkdown.trimmingCharacters(in: .whitespacesAndNewlines)

        var sections: [String] = [embedToken]
        if !trimmedNotes.isEmpty {
            sections.append(trimmedNotes)
        }
        let body = sections.joined(separator: "\n\n")
        let effectiveTitle: String = {
            if !trimmedTitle.isEmpty { return trimmedTitle }
            let derived = CurioNoteTitleEngine.deriveTitle(fromBodyMarkdown: trimmedNotes)
            return derived.isEmpty ? SavedBarcodeItem.suggestedTitle(for: payload, symbology: resolvedSym) : derived
        }()

        return try createNote(
            in: containerID,
            title: effectiveTitle,
            bodyMarkdown: body,
            scheduleSync: scheduleSync
        )
    }

    @discardableResult
    public func appendBarcodeAndNotesToNote(
        noteID: UUID,
        title: String,
        payload: String,
        notesMarkdown: String = "",
        symbology: BarcodeSymbologyKind = .auto,
        displayMode: CurioNoteBarcodeDisplayMode = .imageOnly,
        scheduleSync: Bool = true
    ) throws -> DocumentRecord {
        guard let existingDoc = documentsByID[noteID] else {
            throw NSError(domain: "CurioNotes", code: 404, userInfo: [NSLocalizedDescriptionKey: "Target note not found."])
        }
        let current = readNotePayload(for: existingDoc)
        let resolvedSym = symbology == .auto ? BarcodeEngine.inferSymbology(for: payload) : symbology
        let embedToken = CurioNoteMarkdownEngine.makeBarcodeEmbedToken(
            payload: payload,
            symbology: resolvedSym,
            displayMode: displayMode
        )
        let trimmedNotes = notesMarkdown.trimmingCharacters(in: .whitespacesAndNewlines)

        var sectionLines: [String] = [embedToken]
        if !trimmedNotes.isEmpty && trimmedNotes != payload.trimmingCharacters(in: .whitespacesAndNewlines) {
            sectionLines.append(trimmedNotes)
        }

        let addition = sectionLines.joined(separator: "\n\n")
        let nextBody = current.bodyMarkdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? addition
            : (current.bodyMarkdown + "\n\n" + addition)

        return try updateNoteContent(
            noteID: noteID,
            bodyMarkdown: nextBody,
            scheduleSync: scheduleSync
        ) ?? existingDoc
    }

    @discardableResult
    public func applyBarcodeToDocument(
        documentID: UUID,
        payload: String,
        symbology: BarcodeSymbologyKind = .auto,
        additionalNoteText: String = "",
        scheduleSync: Bool = true
    ) throws -> DocumentRecord {
        guard var doc = documentsByID[documentID] else {
            throw NSError(domain: "CurioBarcodes", code: 404, userInfo: [NSLocalizedDescriptionKey: "Target document not found."])
        }
        let resolvedSym = symbology == .auto ? BarcodeEngine.inferSymbology(for: payload) : symbology
        let trimmedPayload = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        var colFields = fieldsByCollection[doc.collectionID] ?? []
        var editedFieldIDs = Set<UUID>()

        // Always store in a `.barcode` field so the document displays the scannable barcode image card.
        let targetField: FieldDefinition
        if let existingBarcodeField = colFields.first(where: { $0.kind == .barcode }) {
            targetField = existingBarcodeField
        } else {
            let nextSort = (colFields.map(\.sortOrder).max() ?? 0) + 1
            let createdField = FieldDefinition(
                collectionID: doc.collectionID,
                name: "Barcode",
                kind: .barcode,
                sortOrder: nextSort,
                configuration: FieldConfiguration(barcodeSymbology: resolvedSym)
            )
            try saveField(createdField, scheduleSync: scheduleSync)
            colFields = fieldsByCollection[doc.collectionID] ?? []
            targetField = createdField
        }

        doc.values[targetField.id] = .text(trimmedPayload)
        editedFieldIDs.insert(targetField.id)

        // If the collection also has an empty text identifier field (ISBN / UPC / EAN / SKU), populate it too.
        if let identifierField = colFields.first(where: { f in
            guard !f.isPrimaryTitle && f.kind == .text else { return false }
            let n = f.name.lowercased()
            return n.contains("barcode") || n.contains("isbn") || n.contains("upc") || n.contains("ean") || n.contains("sku") || n.contains("serial")
        }), (doc.values[identifierField.id]?.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) {
            doc.values[identifierField.id] = .text(trimmedPayload)
            editedFieldIDs.insert(identifierField.id)
        }

        let cleanNotes = additionalNoteText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanNotes.isEmpty && cleanNotes != trimmedPayload {
            let notesField: FieldDefinition
            if let existingNotesField = colFields.first(where: { !$0.isPrimaryTitle && $0.kind == .multilineText }) {
                notesField = existingNotesField
            } else {
                let nextSort = (colFields.map(\.sortOrder).max() ?? 0) + 1
                let createdNotesField = FieldDefinition(
                    collectionID: doc.collectionID,
                    name: "Notes",
                    kind: .multilineText,
                    sortOrder: nextSort
                )
                try saveField(createdNotesField, scheduleSync: scheduleSync)
                notesField = createdNotesField
            }
            let existingNotes = doc.values[notesField.id]?.stringValue.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            doc.values[notesField.id] = .text(existingNotes.isEmpty ? cleanNotes : (existingNotes + "\n\n" + cleanNotes))
            editedFieldIDs.insert(notesField.id)
        }

        doc.updatedAt = Date()
        let savedDoc = try upsertDocument(doc, editedFieldIDs: editedFieldIDs, scheduleSync: scheduleSync)
        syncDocumentBarcodesToSavedStudio(documentID: savedDoc.id, additionalNoteText: cleanNotes)
        return savedDoc
    }

    // MARK: - Note Container Relocation & Unified Document/Web-Clip Note Linking

    @discardableResult
    public func moveNote(
        _ noteID: UUID,
        toContainerID targetContainerID: UUID,
        scheduleSync: Bool = true
    ) throws -> DocumentRecord {
        guard var doc = documentsByID[noteID],
              let sourceCol = collections.first(where: { $0.id == doc.collectionID }),
              let targetCol = collections.first(where: { $0.id == targetContainerID }) else {
            throw NSError(domain: "CurioNotes", code: 404, userInfo: [NSLocalizedDescriptionKey: "Note or target notebook not found."])
        }
        guard sourceCol.containerKind.isNoteContainer && targetCol.containerKind.isNoteContainer else {
            throw NSError(domain: "CurioNotes", code: 400, userInfo: [NSLocalizedDescriptionKey: "Destination must be Quick Notes or a Notebook."])
        }
        guard isCollectionUnlocked(sourceCol) && isCollectionUnlocked(targetCol) else {
            throw CurioSecurityError.vaultLocked
        }
        if doc.collectionID == targetContainerID {
            return doc
        }

        let payload = readNotePayload(for: doc)
        let attachments = noteAttachedImages(for: doc)
        guard let targetFields = resolvedNoteFields(for: targetContainerID) else {
            throw NSError(domain: "CurioNotes", code: 500, userInfo: [NSLocalizedDescriptionKey: "Target notebook schema is incomplete."])
        }

        var remapped: [UUID: FieldValue] = [
            targetFields.titleFieldID: .text(payload.title),
            targetFields.bodyFieldID: .text(payload.bodyMarkdown)
        ]
        if let tagsID = targetFields.tagsFieldID, !payload.tags.isEmpty {
            remapped[tagsID] = .multiSelect(payload.tags)
        }
        if let linksID = targetFields.linkedDocumentsFieldID, !payload.linkedDocumentIDs.isEmpty {
            remapped[linksID] = .documentRefs(payload.linkedDocumentIDs)
        }
        if !attachments.isEmpty {
            let targetAttachmentsID = try ensureNoteAttachmentsField(for: targetContainerID)
            remapped[targetAttachmentsID] = .group(attachments.map(FieldValue.media))
        }

        doc.collectionID = targetContainerID
        doc.values = remapped
        doc.updatedAt = Date()
        let moved = try upsertDocument(doc, editedFieldIDs: Set(remapped.keys), scheduleSync: scheduleSync)

        if targetCol.isLocked {
            purgeSavedBarcodes(forDocumentIDs: [moved.id])
        }
        if sourceCol.isLocked != targetCol.isLocked, (moved.coverBanner != nil || !attachments.isEmpty) {
            let key = try vaultKeyManager.resolveOrCreateActiveKey()
            mediaVault.reconcileEncryptionDomains(
                collections: collections,
                documents: Array(documentsByID.values),
                key: key,
                removeOrphanedFiles: false
            )
        }

        return moved
    }

    @discardableResult
    public func createLinkedNote(
        for targetDocumentID: UUID,
        in containerID: UUID? = nil,
        scheduleSync: Bool = true
    ) throws -> DocumentRecord {
        guard let targetDoc = documentsByID[targetDocumentID],
              let targetCol = collections.first(where: { $0.id == targetDoc.collectionID }) else {
            throw NSError(domain: "CurioNotes", code: 404, userInfo: [NSLocalizedDescriptionKey: "Source document not found."])
        }
        guard isCollectionUnlocked(targetCol) else {
            throw CurioSecurityError.vaultLocked
        }
        // SEC-06: When linking a protected document with no explicit destination container, prefer an unlocked-in-session
        // Protected Notebook if one exists; whenever the destination notebook is NOT protected (`!destCol.isLocked`),
        // store an opaque `[[doc:<shortID>]]` token and redacted title so the secret document title is never persisted in plaintext.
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
        let token = shouldRedactPlaintextTitle
            ? CurioNoteMarkdownEngine.makeRedactedProtectedDocumentToken(shortID: targetDoc.shortID)
            : CurioNoteMarkdownEngine.makeWikiLinkToken(title: docTitle, shortID: targetDoc.shortID)
        let noteTitle = shouldRedactPlaintextTitle
            ? "Notes: Protected Item (\(targetDoc.shortID))"
            : "Notes: \(docTitle)"
        let body = """
        Linked to \(token)

        ○ Add notes or action items…
        """
        let createdNote = try createNote(
            in: resolvedDestinationID,
            title: noteTitle,
            bodyMarkdown: body,
            tags: ["Reference"],
            explicitLinkedDocumentIDs: [targetDoc.id],
            scheduleSync: scheduleSync
        )
        syncDocumentBarcodesToSavedStudio(documentID: targetDoc.id)
        return createdNote
    }

    @discardableResult
    public func appendDocumentLinkToNote(
        noteID: UUID,
        targetDocumentID: UUID,
        scheduleSync: Bool = true
    ) throws -> DocumentRecord {
        guard let existingNote = documentsByID[noteID],
              let noteCol = collections.first(where: { $0.id == existingNote.collectionID }),
              let targetDoc = documentsByID[targetDocumentID],
              let targetCol = collections.first(where: { $0.id == targetDoc.collectionID }) else {
            throw NSError(domain: "CurioNotes", code: 404, userInfo: [NSLocalizedDescriptionKey: "Note or target document not found."])
        }
        guard isCollectionUnlocked(noteCol) && isCollectionUnlocked(targetCol) else {
            throw CurioSecurityError.vaultLocked
        }
        let current = readNotePayload(for: existingNote)
        let docTitle = targetDoc.primaryTitle(fields: fieldsByCollection[targetDoc.collectionID] ?? [])
        let shouldRedactPlaintextTitle = targetCol.isLocked && !noteCol.isLocked
        let token = shouldRedactPlaintextTitle
            ? CurioNoteMarkdownEngine.makeRedactedProtectedDocumentToken(shortID: targetDoc.shortID)
            : CurioNoteMarkdownEngine.makeWikiLinkToken(title: docTitle, shortID: targetDoc.shortID)
        let linkLine = "Linked to \(token)"
        let nextBody: String
        if current.bodyMarkdown.contains(targetDoc.shortID) {
            nextBody = current.bodyMarkdown
        } else if current.bodyMarkdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            nextBody = linkLine
        } else {
            nextBody = current.bodyMarkdown + "\n\n" + linkLine
        }
        let updatedNote = try updateNoteContent(
            noteID: noteID,
            bodyMarkdown: nextBody,
            additionalLinkedDocumentIDs: [targetDoc.id],
            scheduleSync: scheduleSync
        ) ?? existingNote
        syncDocumentBarcodesToSavedStudio(documentID: targetDoc.id)
        return updatedNote
    }

    /// Resolves either a `curio://open?...` document deep link (`?document=<UUID>` or `?id=<UUID-or-shortID>`)
    /// or any matching barcode/identifier field across unlocked collections.
    public func resolveBarcodeOrDeepLinkMatchingDocuments(_ scannedCode: String) -> [DocumentRecord] {
        let cleaned = scannedCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return [] }

        let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        let unlockedCols = Set(
            collections
                .filter { isCollectionUnlocked($0) && !(isOffline && $0.containerKind == .webClips) }
                .map(\.id)
        )

        var results: [DocumentRecord] = []
        var seen = Set<UUID>()

        if cleaned.lowercased().hasPrefix("curio://"),
           let comps = URLComponents(string: cleaned),
           let host = comps.host?.lowercased(),
           (host == "open" || host == "document") {
            for item in comps.queryItems ?? [] {
                let name = item.name.lowercased()
                guard (name == "document" || name == "id" || name == "doc"),
                      let token = item.value?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !token.isEmpty else { continue }
                if let uuid = UUID(uuidString: token),
                   let doc = documentsByID[uuid],
                   unlockedCols.contains(doc.collectionID),
                   seen.insert(doc.id).inserted {
                    results.append(doc)
                } else {
                    for docID in orderedDocumentIDs {
                        guard let doc = documentsByID[docID],
                              unlockedCols.contains(doc.collectionID),
                              doc.shortID.caseInsensitiveCompare(token) == .orderedSame else { continue }
                        if seen.insert(doc.id).inserted {
                            results.append(doc)
                        }
                        break
                    }
                }
            }
        }

        for doc in findDocumentsMatchingBarcode(cleaned) where seen.insert(doc.id).inserted {
            results.append(doc)
        }
        return results
    }
}
