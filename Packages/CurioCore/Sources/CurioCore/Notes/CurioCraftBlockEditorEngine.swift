import Foundation

// MARK: - 1. Callout Tones & Slash Command Catalog

public enum CurioCraftCalloutTone: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case neutral
    case info
    case tip
    case warning
    case important

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .neutral: return "Note"
        case .info: return "Info"
        case .tip: return "Tip"
        case .warning: return "Warning"
        case .important: return "Important"
        }
    }

    public var symbolName: String {
        switch self {
        case .neutral: return "text.bubble.fill"
        case .info: return "info.circle.fill"
        case .tip: return "lightbulb.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .important: return "sparkles"
        }
    }

    public var accentHex: String {
        switch self {
        case .neutral: return "#6E737D"
        case .info: return "#007AFF"
        case .tip: return "#34C759"
        case .warning: return "#FF9500"
        case .important: return "#AF52DE"
        }
    }
}

public enum CurioCraftSlashSection: String, CaseIterable, Sendable, Identifiable {
    case basic = "Basic Blocks"
    case lists = "Lists & Tasks"
    case rich = "Callouts & Code"
    case database = "Database & Media"

    public var id: String { rawValue }
}

public enum CurioCraftSlashCommandID: String, CaseIterable, Sendable, Identifiable {
    case paragraph
    case heading1
    case heading2
    case heading3
    case checklist
    case bulletList
    case numberedList
    case toggle
    case calloutInfo
    case calloutTip
    case calloutWarning
    case quote
    case codeBlock
    case divider
    case documentCard
    case collectionView
    case inlineDocumentLink
    case barcode

    public var id: String { rawValue }

    public var section: CurioCraftSlashSection {
        switch self {
        case .paragraph, .heading1, .heading2, .heading3:
            return .basic
        case .checklist, .bulletList, .numberedList, .toggle:
            return .lists
        case .calloutInfo, .calloutTip, .calloutWarning, .quote, .codeBlock, .divider:
            return .rich
        case .documentCard, .collectionView, .inlineDocumentLink, .barcode:
            return .database
        }
    }

    public var title: String {
        switch self {
        case .paragraph: return "Text"
        case .heading1: return "Heading 1"
        case .heading2: return "Heading 2"
        case .heading3: return "Heading 3"
        case .checklist: return "To-Do Checklist"
        case .bulletList: return "Bulleted List"
        case .numberedList: return "Numbered List"
        case .toggle: return "Toggle List"
        case .calloutInfo: return "Callout"
        case .calloutTip: return "Tip Callout"
        case .calloutWarning: return "Warning Callout"
        case .quote: return "Quote"
        case .codeBlock: return "Code Block"
        case .divider: return "Divider"
        case .documentCard: return "Item Preview Card"
        case .collectionView: return "Embedded Collection View"
        case .inlineDocumentLink: return "Link to Item"
        case .barcode: return "Barcode or QR Code"
        }
    }

    public var subtitle: String {
        switch self {
        case .paragraph: return "Plain body paragraph"
        case .heading1: return "Large section title"
        case .heading2: return "Medium section heading"
        case .heading3: return "Compact subheading"
        case .checklist: return "Track tasks with interactive checkboxes"
        case .bulletList: return "Simple bulleted points"
        case .numberedList: return "Auto-numbered sequential items"
        case .toggle: return "Collapsible heading with details"
        case .calloutInfo: return "Highlighted box with icon and tint"
        case .calloutTip: return "Green tip callout block"
        case .calloutWarning: return "Amber warning callout block"
        case .quote: return "Editorial quote with vertical bar"
        case .codeBlock: return "Monospaced snippet with copy button"
        case .divider: return "Visual horizontal rule"
        case .documentCard: return "Embed a live Collection item card"
        case .collectionView: return "Embed a live filtered table, list, or grid"
        case .inlineDocumentLink: return "Insert an inline [[Item]] backlink"
        case .barcode: return "Generate or scan an embedded barcode"
        }
    }

    public var symbolName: String {
        switch self {
        case .paragraph: return "text.alignleft"
        case .heading1: return "textformat.size.larger"
        case .heading2: return "textformat.size"
        case .heading3: return "textformat.size.smaller"
        case .checklist: return "checklist"
        case .bulletList: return "list.bullet"
        case .numberedList: return "list.number"
        case .toggle: return "chevron.right.circle"
        case .calloutInfo: return "info.circle"
        case .calloutTip: return "lightbulb"
        case .calloutWarning: return "exclamationmark.triangle"
        case .quote: return "text.quote"
        case .codeBlock: return "chevron.left.forwardslash.chevron.right"
        case .divider: return "minus"
        case .documentCard: return "doc.richtext"
        case .collectionView: return "tablecells"
        case .inlineDocumentLink: return "link"
        case .barcode: return "qrcode"
        }
    }

    public var shortcutHint: String {
        switch self {
        case .paragraph: return "/text"
        case .heading1: return "#"
        case .heading2: return "##"
        case .heading3: return "###"
        case .checklist: return "[]"
        case .bulletList: return "-"
        case .numberedList: return "1."
        case .toggle: return ">>"
        case .calloutInfo: return "!"
        case .calloutTip: return "/tip"
        case .calloutWarning: return "/warn"
        case .quote: return ">"
        case .codeBlock: return "```"
        case .divider: return "---"
        case .documentCard: return "/card"
        case .collectionView: return "/view"
        case .inlineDocumentLink: return "[["
        case .barcode: return "/qr"
        }
    }

    public var searchKeywords: [String] {
        switch self {
        case .paragraph: return ["text", "body", "paragraph", "plain", "p"]
        case .heading1: return ["h1", "heading 1", "title", "large"]
        case .heading2: return ["h2", "heading 2", "subtitle", "section"]
        case .heading3: return ["h3", "heading 3", "subheading", "small"]
        case .checklist: return ["todo", "to-do", "task", "check", "checklist", "checkbox"]
        case .bulletList: return ["bullet", "list", "ul", "points"]
        case .numberedList: return ["number", "numbered", "ordered", "ol", "steps"]
        case .toggle: return ["toggle", "collapse", "collapsible", "accordion", "details"]
        case .calloutInfo: return ["callout", "box", "note", "info", "aside", "card"]
        case .calloutTip: return ["tip", "idea", "hint", "green"]
        case .calloutWarning: return ["warn", "warning", "caution", "alert"]
        case .quote: return ["quote", "blockquote", "citation"]
        case .codeBlock: return ["code", "snippet", "pre", "monospace", "swift", "json"]
        case .divider: return ["divider", "hr", "line", "rule", "separator"]
        case .documentCard: return ["card", "item", "document", "preview", "record"]
        case .collectionView: return ["view", "database", "collection", "table", "embed", "grid"]
        case .inlineDocumentLink: return ["link", "mention", "backlink", "wiki"]
        case .barcode: return ["barcode", "qr", "qrcode", "ean", "upc", "scan"]
        }
    }

    public var requiresExternalPicker: Bool {
        switch self {
        case .documentCard, .collectionView, .inlineDocumentLink, .barcode:
            return true
        default:
            return false
        }
    }
}

public struct CurioCraftSlashQueryMatch: Equatable, Sendable {
    public var query: String
    public var commands: [CurioCraftSlashCommandID]
    public var textRemovingSlashToken: String

    public init(query: String, commands: [CurioCraftSlashCommandID], textRemovingSlashToken: String) {
        self.query = query
        self.commands = commands
        self.textRemovingSlashToken = textRemovingSlashToken
    }
}

// MARK: - 2. Craft / Notion Note Block Model

public struct CurioCraftNoteBlock: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case paragraph(String)
        case heading(level: Int, text: String)
        case bulletItem(String)
        case numberedItem(number: Int, text: String)
        case checklistItem(isChecked: Bool, text: String)
        case toggleBlock(title: String, body: String, isExpanded: Bool)
        case calloutBlock(tone: CurioCraftCalloutTone, body: String)
        case quoteBlock(String)
        case codeBlock(language: String, code: String)
        case divider(isThick: Bool)
        case barcode(
            symbology: BarcodeSymbologyKind,
            payload: String,
            displayMode: CurioNoteBarcodeDisplayMode = .imageOnly
        )
        case documentCard(CurioNoteDocumentCardRef)
        case collectionView(CurioNoteEmbeddedViewRef)
    }

    public var id: UUID
    public var indentLevel: Int
    public var kind: Kind

    public init(id: UUID = UUID(), indentLevel: Int = 0, kind: Kind) {
        self.id = id
        self.indentLevel = max(0, min(4, indentLevel))
        self.kind = kind
    }

    public var isTextBearing: Bool {
        switch kind {
        case .paragraph, .heading, .bulletItem, .numberedItem, .checklistItem, .toggleBlock, .calloutBlock, .quoteBlock, .codeBlock:
            return true
        case .divider, .barcode, .documentCard, .collectionView:
            return false
        }
    }

    public var isSingleLineFlowBlock: Bool {
        switch kind {
        case .paragraph, .heading, .bulletItem, .numberedItem, .checklistItem:
            return true
        default:
            return false
        }
    }

    public var isListLike: Bool {
        switch kind {
        case .bulletItem, .numberedItem, .checklistItem:
            return true
        default:
            return false
        }
    }

    public var supportsIndentation: Bool {
        switch kind {
        case .paragraph, .bulletItem, .numberedItem, .checklistItem, .toggleBlock:
            return true
        default:
            return false
        }
    }

    public var primaryEditableText: String {
        switch kind {
        case .paragraph(let t), .bulletItem(let t), .quoteBlock(let t):
            return t
        case .heading(_, let t), .numberedItem(_, let t), .checklistItem(_, let t):
            return t
        case .toggleBlock(let title, _, _):
            return title
        case .calloutBlock(_, let body):
            return body
        case .codeBlock(_, let code):
            return code
        case .divider, .barcode, .documentCard, .collectionView:
            return ""
        }
    }

    public var blockTypeLabel: String {
        switch kind {
        case .paragraph: return "Text"
        case .heading(let lvl, _): return "Heading \(max(1, min(3, lvl)))"
        case .bulletItem: return "Bulleted List"
        case .numberedItem: return "Numbered List"
        case .checklistItem: return "To-Do"
        case .toggleBlock: return "Toggle"
        case .calloutBlock(let tone, _): return "\(tone.displayName) Callout"
        case .quoteBlock: return "Quote"
        case .codeBlock(let lang, _): return lang.isEmpty ? "Code" : "\(lang.uppercased()) Code"
        case .divider(let thick): return thick ? "Bold Divider" : "Divider"
        case .barcode: return "Barcode"
        case .documentCard: return "Item Card"
        case .collectionView: return "Collection View"
        }
    }

    public var blockTypeSymbol: String {
        switch kind {
        case .paragraph: return "text.alignleft"
        case .heading(let lvl, _):
            return lvl == 1 ? "textformat.size.larger" : (lvl == 2 ? "textformat.size" : "textformat.size.smaller")
        case .bulletItem: return "list.bullet"
        case .numberedItem: return "list.number"
        case .checklistItem: return "checklist"
        case .toggleBlock: return "chevron.right.circle"
        case .calloutBlock(let tone, _): return tone.symbolName
        case .quoteBlock: return "text.quote"
        case .codeBlock: return "chevron.left.forwardslash.chevron.right"
        case .divider: return "minus"
        case .barcode: return "qrcode"
        case .documentCard: return "doc.richtext"
        case .collectionView: return "tablecells"
        }
    }
}

public struct CurioCraftBlockMutationResult: Equatable, Sendable {
    public var blocks: [CurioCraftNoteBlock]
    public var focusBlockID: UUID?

    public init(blocks: [CurioCraftNoteBlock], focusBlockID: UUID?) {
        self.blocks = blocks
        self.focusBlockID = focusBlockID
    }
}

// MARK: - 3. Craft / Notion Block Editor Engine (Lossless Markdown Round-Trip + Interactive Block Ops)

public enum CurioCraftBlockEditorEngine {
    public static let commonCodeLanguages: [String] = [
        "", "swift", "json", "sql", "bash", "python", "javascript", "typescript", "html", "css", "markdown", "yaml"
    ]

    // MARK: 3A. Markdown -> Typed Blocks

    public static func parse(_ markdown: String) -> [CurioCraftNoteBlock] {
        let normalized = markdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        guard !normalized.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return [CurioCraftNoteBlock(kind: .paragraph(""))]
        }

        let lines = normalized.components(separatedBy: "\n")
        var blocks: [CurioCraftNoteBlock] = []
        var i = 0

        while i < lines.count {
            let rawLine = lines[i]
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                i += 1
                continue
            }

            // 1. Divider
            if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                blocks.append(CurioCraftNoteBlock(kind: .divider(isThick: false)))
                i += 1
                continue
            }
            if trimmed == "===" {
                blocks.append(CurioCraftNoteBlock(kind: .divider(isThick: true)))
                i += 1
                continue
            }

            // 2. Code fence
            if trimmed.hasPrefix("```") {
                let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                i += 1
                var codeLines: [String] = []
                while i < lines.count {
                    if lines[i].trimmingCharacters(in: .whitespaces) == "```" {
                        i += 1
                        break
                    }
                    codeLines.append(lines[i])
                    i += 1
                }
                blocks.append(CurioCraftNoteBlock(kind: .codeBlock(language: lang, code: codeLines.joined(separator: "\n"))))
                continue
            }

            // 3. Callout / Text box (`:::text` or `:::callout <tone>`)
            if trimmed == ":::text" || trimmed.hasPrefix(":::callout") {
                let tone: CurioCraftCalloutTone = {
                    if trimmed == ":::text" { return .neutral }
                    let arg = String(trimmed.dropFirst(":::callout".count)).trimmingCharacters(in: .whitespaces).lowercased()
                    return CurioCraftCalloutTone(rawValue: arg) ?? .info
                }()
                i += 1
                var inner: [String] = []
                while i < lines.count {
                    if lines[i].trimmingCharacters(in: .whitespaces) == ":::" {
                        i += 1
                        break
                    }
                    inner.append(lines[i])
                    i += 1
                }
                blocks.append(CurioCraftNoteBlock(kind: .calloutBlock(tone: tone, body: inner.joined(separator: "\n"))))
                continue
            }

            // 4. Collapsible Toggle (`:::toggle Title` or `:::toggle[collapsed] Title`)
            if trimmed.hasPrefix(":::toggle") {
                let isCollapsed = trimmed.hasPrefix(":::toggle[collapsed]")
                let prefixLen = isCollapsed ? ":::toggle[collapsed]".count : ":::toggle".count
                let title = String(trimmed.dropFirst(prefixLen)).trimmingCharacters(in: .whitespaces)
                let indent = leadingIndentLevel(of: rawLine)
                i += 1
                var inner: [String] = []
                while i < lines.count {
                    if lines[i].trimmingCharacters(in: .whitespaces) == ":::" {
                        i += 1
                        break
                    }
                    inner.append(lines[i])
                    i += 1
                }
                blocks.append(
                    CurioCraftNoteBlock(
                        indentLevel: indent,
                        kind: .toggleBlock(
                            title: title,
                            body: inner.joined(separator: "\n"),
                            isExpanded: !isCollapsed
                        )
                    )
                )
                continue
            }

            // 5. Quote block (`> ...` contiguous lines)
            if trimmed == ">" || trimmed.hasPrefix("> ") {
                var quoteLines: [String] = []
                while i < lines.count {
                    let qt = lines[i].trimmingCharacters(in: .whitespaces)
                    if qt == ">" {
                        quoteLines.append("")
                        i += 1
                    } else if qt.hasPrefix("> ") {
                        quoteLines.append(String(qt.dropFirst(2)))
                        i += 1
                    } else {
                        break
                    }
                }
                blocks.append(CurioCraftNoteBlock(kind: .quoteBlock(quoteLines.joined(separator: "\n"))))
                continue
            }

            // 6. Standalone Database / Barcode Embeds
            if let cardRef = CurioNoteMarkdownEngine.parseDocumentCardBlockToken(trimmed) {
                blocks.append(CurioCraftNoteBlock(kind: .documentCard(cardRef)))
                i += 1
                continue
            }
            if let viewRef = CurioNoteMarkdownEngine.parseEmbeddedViewBlockToken(trimmed) {
                blocks.append(CurioCraftNoteBlock(kind: .collectionView(viewRef)))
                i += 1
                continue
            }
            if trimmed.lowercased().hasPrefix("[[barcode:"),
               trimmed.hasSuffix("]]"),
               !trimmed.dropFirst(2).contains("[["),
               let bc = CurioNoteMarkdownEngine.extractEmbeddedBarcodes(from: trimmed).first {
                blocks.append(
                    CurioCraftNoteBlock(
                        kind: .barcode(symbology: bc.symbology, payload: bc.payload, displayMode: bc.displayMode)
                    )
                )
                i += 1
                continue
            }

            // 7. Headings, Lists, Checklists, or Paragraph
            blocks.append(parseFlowLine(rawLine))
            i += 1
        }

        if blocks.isEmpty {
            return [CurioCraftNoteBlock(kind: .paragraph(""))]
        }

        // Ensure trailing paragraph after non-text visual block so user can always click below it to keep typing
        if let last = blocks.last, !last.isSingleLineFlowBlock {
            blocks.append(CurioCraftNoteBlock(kind: .paragraph("")))
        }

        renumberLists(&blocks)
        return blocks
    }

    private static func parseFlowLine(_ rawLine: String) -> CurioCraftNoteBlock {
        let indent = leadingIndentLevel(of: rawLine)
        let leadingCount = rawLine.prefix { $0 == " " || $0 == "\t" }.count
        let content = String(rawLine.dropFirst(leadingCount))

        if content.hasPrefix("### ") {
            return CurioCraftNoteBlock(kind: .heading(level: 3, text: String(content.dropFirst(4))))
        }
        if content.hasPrefix("## ") {
            return CurioCraftNoteBlock(kind: .heading(level: 2, text: String(content.dropFirst(3))))
        }
        if content.hasPrefix("# ") {
            return CurioCraftNoteBlock(kind: .heading(level: 1, text: String(content.dropFirst(2))))
        }

        for unchecked in ["- [ ] ", "* [ ] ", "○ "] where content.hasPrefix(unchecked) {
            return CurioCraftNoteBlock(
                indentLevel: indent,
                kind: .checklistItem(isChecked: false, text: String(content.dropFirst(unchecked.count)))
            )
        }
        for checked in ["- [x] ", "- [X] ", "* [x] ", "* [X] ", "◉ "] where content.hasPrefix(checked) {
            return CurioCraftNoteBlock(
                indentLevel: indent,
                kind: .checklistItem(isChecked: true, text: String(content.dropFirst(checked.count)))
            )
        }

        for bullet in ["- ", "* ", "• "] where content.hasPrefix(bullet) {
            return CurioCraftNoteBlock(
                indentLevel: indent,
                kind: .bulletItem(String(content.dropFirst(bullet.count)))
            )
        }

        if let numbered = parseNumberedPrefix(content) {
            return CurioCraftNoteBlock(
                indentLevel: indent,
                kind: .numberedItem(number: numbered.number, text: numbered.rest)
            )
        }

        return CurioCraftNoteBlock(indentLevel: indent, kind: .paragraph(content))
    }

    // MARK: 3B. Typed Blocks -> Lossless Markdown

    public static func serialize(_ inputBlocks: [CurioCraftNoteBlock]) -> String {
        var blocks = inputBlocks
        renumberLists(&blocks)

        enum ListFamily: Equatable {
            case none, bullet, numbered, checklist
        }
        struct Chunk {
            var text: String
            var listFamily: ListFamily
        }

        var chunks: [Chunk] = []

        for (index, block) in blocks.enumerated() {
            let indentPrefix = String(repeating: "  ", count: block.supportsIndentation ? block.indentLevel : 0)

            switch block.kind {
            case .paragraph(let text):
                let isTrailingSpacer = (index == blocks.count - 1)
                    && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    && index > 0
                if isTrailingSpacer {
                    continue
                }
                if text.isEmpty {
                    continue
                }
                chunks.append(Chunk(text: indentPrefix + text, listFamily: .none))

            case .heading(let level, let text):
                let hashes = String(repeating: "#", count: max(1, min(3, level)))
                chunks.append(Chunk(text: "\(hashes) \(text)", listFamily: .none))

            case .bulletItem(let text):
                chunks.append(Chunk(text: "\(indentPrefix)- \(text)", listFamily: .bullet))

            case .numberedItem(let number, let text):
                chunks.append(Chunk(text: "\(indentPrefix)\(max(1, number)). \(text)", listFamily: .numbered))

            case .checklistItem(let isChecked, let text):
                let box = isChecked ? "[x]" : "[ ]"
                chunks.append(Chunk(text: "\(indentPrefix)- \(box) \(text)", listFamily: .checklist))

            case .toggleBlock(let title, let body, let isExpanded):
                let tag = isExpanded ? ":::toggle" : ":::toggle[collapsed]"
                let header = title.isEmpty ? tag : "\(tag) \(title)"
                let serialized = body.isEmpty ? "\(indentPrefix)\(header)\n:::" : "\(indentPrefix)\(header)\n\(body)\n:::"
                chunks.append(Chunk(text: serialized, listFamily: .none))

            case .calloutBlock(let tone, let body):
                let header = (tone == .neutral) ? ":::text" : ":::callout \(tone.rawValue)"
                chunks.append(Chunk(text: "\(header)\n\(body)\n:::", listFamily: .none))

            case .quoteBlock(let text):
                let quoted = text
                    .components(separatedBy: "\n")
                    .map { $0.isEmpty ? ">" : "> \($0)" }
                    .joined(separator: "\n")
                chunks.append(Chunk(text: quoted, listFamily: .none))

            case .codeBlock(let language, let code):
                chunks.append(Chunk(text: "```\(language)\n\(code)\n```", listFamily: .none))

            case .divider(let isThick):
                chunks.append(Chunk(text: isThick ? "===" : "---", listFamily: .none))

            case .barcode(let symbology, let payload, let displayMode):
                let clean = payload.trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty {
                    chunks.append(
                        Chunk(
                            text: CurioNoteMarkdownEngine.makeBarcodeEmbedToken(
                                payload: clean,
                                symbology: symbology,
                                displayMode: displayMode
                            ),
                            listFamily: .none
                        )
                    )
                }

            case .documentCard(let ref):
                chunks.append(Chunk(text: ref.serializedBlockToken, listFamily: .none))

            case .collectionView(let ref):
                chunks.append(Chunk(text: ref.serializedBlockToken, listFamily: .none))
            }
        }

        guard !chunks.isEmpty else { return "" }
        var output = chunks[0].text
        for idx in 1..<chunks.count {
            let sameList = chunks[idx - 1].listFamily != .none && chunks[idx - 1].listFamily == chunks[idx].listFamily
            let separator = sameList ? "\n" : "\n\n"
            output += separator + chunks[idx].text
        }
        return output
    }

    // MARK: 3C. Slash `/` Command Detection & Execution

    public static func detectSlashQuery(in text: String) -> CurioCraftSlashQueryMatch? {
        if text.hasPrefix("/") {
            let afterSlash = String(text.dropFirst())
            guard !afterSlash.contains(" "), !afterSlash.contains("\n"), afterSlash.count <= 24 else {
                return nil
            }
            let matches = filterSlashCommands(query: afterSlash)
            guard !matches.isEmpty else { return nil }
            return CurioCraftSlashQueryMatch(query: afterSlash, commands: matches, textRemovingSlashToken: "")
        }

        if let range = text.range(of: " /", options: .backwards) {
            let afterSlash = String(text[range.upperBound...])
            guard !afterSlash.contains(" "), !afterSlash.contains("\n"), afterSlash.count <= 24 else {
                return nil
            }
            let matches = filterSlashCommands(query: afterSlash)
            guard !matches.isEmpty else { return nil }
            let prefix = String(text[..<range.lowerBound])
            return CurioCraftSlashQueryMatch(query: afterSlash, commands: matches, textRemovingSlashToken: prefix)
        }

        return nil
    }

    public static func filterSlashCommands(query: String) -> [CurioCraftSlashCommandID] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return CurioCraftSlashCommandID.allCases }

        return CurioCraftSlashCommandID.allCases.filter { cmd in
            cmd.title.lowercased().contains(q)
                || cmd.subtitle.lowercased().contains(q)
                || cmd.shortcutHint.lowercased().replacingOccurrences(of: "/", with: "").contains(q)
                || cmd.searchKeywords.contains(where: { $0.contains(q) })
        }
    }

    public static func applySlashCommand(
        _ command: CurioCraftSlashCommandID,
        toBlockID blockID: UUID,
        in inputBlocks: [CurioCraftNoteBlock]
    ) -> CurioCraftBlockMutationResult {
        var blocks = inputBlocks
        guard let idx = blocks.firstIndex(where: { $0.id == blockID }) else {
            return CurioCraftBlockMutationResult(blocks: blocks, focusBlockID: nil)
        }

        let currentText = blocks[idx].primaryEditableText
        let preserved = detectSlashQuery(in: currentText)?.textRemovingSlashToken ?? currentText

        switch command {
        case .paragraph:
            blocks[idx].kind = .paragraph(preserved)
            return finalize(blocks, focus: blockID)
        case .heading1:
            blocks[idx].kind = .heading(level: 1, text: preserved)
            return finalize(blocks, focus: blockID)
        case .heading2:
            blocks[idx].kind = .heading(level: 2, text: preserved)
            return finalize(blocks, focus: blockID)
        case .heading3:
            blocks[idx].kind = .heading(level: 3, text: preserved)
            return finalize(blocks, focus: blockID)
        case .checklist:
            blocks[idx].kind = .checklistItem(isChecked: false, text: preserved)
            return finalize(blocks, focus: blockID)
        case .bulletList:
            blocks[idx].kind = .bulletItem(preserved)
            return finalize(blocks, focus: blockID)
        case .numberedList:
            blocks[idx].kind = .numberedItem(number: 1, text: preserved)
            return finalize(blocks, focus: blockID)
        case .toggle:
            blocks[idx].kind = .toggleBlock(title: preserved, body: "", isExpanded: true)
            return finalize(blocks, focus: blockID)
        case .calloutInfo:
            blocks[idx].kind = .calloutBlock(tone: .info, body: preserved)
            return finalize(blocks, focus: blockID)
        case .calloutTip:
            blocks[idx].kind = .calloutBlock(tone: .tip, body: preserved)
            return finalize(blocks, focus: blockID)
        case .calloutWarning:
            blocks[idx].kind = .calloutBlock(tone: .warning, body: preserved)
            return finalize(blocks, focus: blockID)
        case .quote:
            blocks[idx].kind = .quoteBlock(preserved)
            return finalize(blocks, focus: blockID)
        case .codeBlock:
            blocks[idx].kind = .codeBlock(language: "swift", code: preserved)
            return finalize(blocks, focus: blockID)
        case .divider:
            let nextPara = CurioCraftNoteBlock(kind: .paragraph(""))
            if preserved.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                blocks[idx].kind = .divider(isThick: false)
                blocks.insert(nextPara, at: idx + 1)
            } else {
                blocks[idx].kind = .paragraph(preserved)
                blocks.insert(CurioCraftNoteBlock(kind: .divider(isThick: false)), at: idx + 1)
                blocks.insert(nextPara, at: idx + 2)
            }
            return finalize(blocks, focus: nextPara.id)
        case .documentCard, .collectionView, .inlineDocumentLink, .barcode:
            blocks[idx].kind = .paragraph(preserved)
            return finalize(blocks, focus: blockID)
        }
    }

    // MARK: 3D. Live Markdown Prefix Shortcuts (`# `, `- `, `[] `, `1. `, `> `, `>> `, `! `, `---`, ```` ``` ````)

    public static func applyLiveMarkdownTriggerIfNeeded(
        blockID: UUID,
        updatedText: String,
        in inputBlocks: [CurioCraftNoteBlock]
    ) -> CurioCraftBlockMutationResult? {
        guard let idx = inputBlocks.firstIndex(where: { $0.id == blockID }) else { return nil }
        guard case .paragraph = inputBlocks[idx].kind else { return nil }

        // Multi-line paste inside a single paragraph -> auto-expand into typed Craft blocks!
        if updatedText.contains("\n") {
            let expanded = parse(updatedText)
            if expanded.count > 1 || (expanded.first.map { !isPlainParagraph($0) } ?? false) {
                var blocks = inputBlocks
                blocks.replaceSubrange(idx...idx, with: expanded)
                return finalize(blocks, focus: expanded.last?.id)
            }
        }

        var blocks = inputBlocks
        if updatedText == "---" {
            let next = CurioCraftNoteBlock(kind: .paragraph(""))
            blocks[idx].kind = .divider(isThick: false)
            blocks.insert(next, at: idx + 1)
            return finalize(blocks, focus: next.id)
        }
        if updatedText == "===" {
            let next = CurioCraftNoteBlock(kind: .paragraph(""))
            blocks[idx].kind = .divider(isThick: true)
            blocks.insert(next, at: idx + 1)
            return finalize(blocks, focus: next.id)
        }
        if updatedText == "```" || (updatedText.hasPrefix("```") && updatedText.hasSuffix(" ")) {
            let lang = String(updatedText.dropFirst(3)).trimmingCharacters(in: .whitespaces)
            blocks[idx].kind = .codeBlock(language: lang, code: "")
            return finalize(blocks, focus: blockID)
        }

        let prefixTransforms: [(String, (String) -> CurioCraftNoteBlock.Kind)] = [
            ("### ", { .heading(level: 3, text: $0) }),
            ("## ", { .heading(level: 2, text: $0) }),
            ("# ", { .heading(level: 1, text: $0) }),
            ("- [ ] ", { .checklistItem(isChecked: false, text: $0) }),
            ("[ ] ", { .checklistItem(isChecked: false, text: $0) }),
            ("[] ", { .checklistItem(isChecked: false, text: $0) }),
            ("- [x] ", { .checklistItem(isChecked: true, text: $0) }),
            ("[x] ", { .checklistItem(isChecked: true, text: $0) }),
            ("- ", { .bulletItem($0) }),
            ("* ", { .bulletItem($0) }),
            ("• ", { .bulletItem($0) }),
            ("1. ", { .numberedItem(number: 1, text: $0) }),
            (">> ", { .toggleBlock(title: $0, body: "", isExpanded: true) }),
            ("> ", { .quoteBlock($0) }),
            ("! ", { .calloutBlock(tone: .info, body: $0) }),
        ]

        for (prefix, builder) in prefixTransforms where updatedText.hasPrefix(prefix) {
            let rest = String(updatedText.dropFirst(prefix.count))
            blocks[idx].kind = builder(rest)
            return finalize(blocks, focus: blockID)
        }

        return nil
    }

    // MARK: 3E. Keyboard & Gutter Block Operations (Return, Backspace, Indent, Turn Into, Move, Duplicate, Delete)

    public static func handleReturn(
        onBlockID blockID: UUID,
        in inputBlocks: [CurioCraftNoteBlock]
    ) -> CurioCraftBlockMutationResult {
        var blocks = inputBlocks
        guard let idx = blocks.firstIndex(where: { $0.id == blockID }) else {
            return CurioCraftBlockMutationResult(blocks: blocks, focusBlockID: nil)
        }

        let block = blocks[idx]
        let text = block.primaryEditableText

        // Empty list / checklist item: outdent first, or exit back to plain paragraph
        if block.isListLike && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if block.indentLevel > 0 {
                blocks[idx].indentLevel -= 1
                return finalize(blocks, focus: blockID)
            } else {
                blocks[idx].kind = .paragraph("")
                return finalize(blocks, focus: blockID)
            }
        }

        let nextKind: CurioCraftNoteBlock.Kind = {
            switch block.kind {
            case .bulletItem:
                return .bulletItem("")
            case .numberedItem(let n, _):
                return .numberedItem(number: n + 1, text: "")
            case .checklistItem:
                return .checklistItem(isChecked: false, text: "")
            default:
                return .paragraph("")
            }
        }()

        let nextIndent = block.isListLike ? block.indentLevel : 0
        let newBlock = CurioCraftNoteBlock(indentLevel: nextIndent, kind: nextKind)
        blocks.insert(newBlock, at: idx + 1)
        return finalize(blocks, focus: newBlock.id)
    }

    public static func handleBackspaceOnEmptyOrStart(
        onBlockID blockID: UUID,
        in inputBlocks: [CurioCraftNoteBlock]
    ) -> CurioCraftBlockMutationResult {
        var blocks = inputBlocks
        guard let idx = blocks.firstIndex(where: { $0.id == blockID }) else {
            return CurioCraftBlockMutationResult(blocks: blocks, focusBlockID: nil)
        }

        let block = blocks[idx]
        if block.indentLevel > 0 {
            blocks[idx].indentLevel -= 1
            return finalize(blocks, focus: blockID)
        }

        let currentText = block.primaryEditableText
        switch block.kind {
        case .heading, .bulletItem, .numberedItem, .checklistItem, .quoteBlock, .calloutBlock, .toggleBlock:
            blocks[idx].kind = .paragraph(currentText)
            return finalize(blocks, focus: blockID)

        case .paragraph(let paraText):
            guard idx > 0 else {
                return finalize(blocks, focus: blockID)
            }
            let prevID = blocks[idx - 1].id
            if paraText.isEmpty {
                blocks.remove(at: idx)
                return finalize(blocks, focus: prevID)
            }
            if blocks[idx - 1].isSingleLineFlowBlock {
                let merged = blocks[idx - 1].primaryEditableText + paraText
                blocks[idx - 1] = replacingPrimaryText(of: blocks[idx - 1], with: merged)
                blocks.remove(at: idx)
                return finalize(blocks, focus: prevID)
            }
            return finalize(blocks, focus: prevID)

        default:
            return deleteBlock(id: blockID, in: blocks)
        }
    }

    public static func indentBlock(id: UUID, delta: Int, in inputBlocks: [CurioCraftNoteBlock]) -> CurioCraftBlockMutationResult {
        var blocks = inputBlocks
        if let idx = blocks.firstIndex(where: { $0.id == id }), blocks[idx].supportsIndentation {
            blocks[idx].indentLevel = max(0, min(4, blocks[idx].indentLevel + delta))
        }
        return finalize(blocks, focus: id)
    }

    public static func turnBlock(
        id: UUID,
        into targetCommand: CurioCraftSlashCommandID,
        in inputBlocks: [CurioCraftNoteBlock]
    ) -> CurioCraftBlockMutationResult {
        var blocks = inputBlocks
        guard let idx = blocks.firstIndex(where: { $0.id == id }) else {
            return CurioCraftBlockMutationResult(blocks: blocks, focusBlockID: nil)
        }
        let text = blocks[idx].primaryEditableText
        switch targetCommand {
        case .paragraph: blocks[idx].kind = .paragraph(text)
        case .heading1: blocks[idx].kind = .heading(level: 1, text: text)
        case .heading2: blocks[idx].kind = .heading(level: 2, text: text)
        case .heading3: blocks[idx].kind = .heading(level: 3, text: text)
        case .checklist: blocks[idx].kind = .checklistItem(isChecked: false, text: text)
        case .bulletList: blocks[idx].kind = .bulletItem(text)
        case .numberedList: blocks[idx].kind = .numberedItem(number: 1, text: text)
        case .toggle: blocks[idx].kind = .toggleBlock(title: text, body: "", isExpanded: true)
        case .calloutInfo: blocks[idx].kind = .calloutBlock(tone: .info, body: text)
        case .calloutTip: blocks[idx].kind = .calloutBlock(tone: .tip, body: text)
        case .calloutWarning: blocks[idx].kind = .calloutBlock(tone: .warning, body: text)
        case .quote: blocks[idx].kind = .quoteBlock(text)
        case .codeBlock: blocks[idx].kind = .codeBlock(language: "swift", code: text)
        default: break
        }
        return finalize(blocks, focus: id)
    }

    public static func moveBlock(id: UUID, offset: Int, in inputBlocks: [CurioCraftNoteBlock]) -> CurioCraftBlockMutationResult {
        var blocks = inputBlocks
        guard let idx = blocks.firstIndex(where: { $0.id == id }) else {
            return CurioCraftBlockMutationResult(blocks: blocks, focusBlockID: nil)
        }
        let target = max(0, min(blocks.count - 1, idx + offset))
        guard target != idx else {
            return finalize(blocks, focus: id)
        }
        let item = blocks.remove(at: idx)
        blocks.insert(item, at: target)
        return finalize(blocks, focus: id)
    }

    public static func duplicateBlock(id: UUID, in inputBlocks: [CurioCraftNoteBlock]) -> CurioCraftBlockMutationResult {
        var blocks = inputBlocks
        guard let idx = blocks.firstIndex(where: { $0.id == id }) else {
            return CurioCraftBlockMutationResult(blocks: blocks, focusBlockID: nil)
        }
        let copy = CurioCraftNoteBlock(indentLevel: blocks[idx].indentLevel, kind: blocks[idx].kind)
        blocks.insert(copy, at: idx + 1)
        return finalize(blocks, focus: copy.id)
    }

    public static func deleteBlock(id: UUID, in inputBlocks: [CurioCraftNoteBlock]) -> CurioCraftBlockMutationResult {
        var blocks = inputBlocks
        guard let idx = blocks.firstIndex(where: { $0.id == id }) else {
            return CurioCraftBlockMutationResult(blocks: blocks, focusBlockID: nil)
        }
        blocks.remove(at: idx)
        if blocks.isEmpty {
            let fresh = CurioCraftNoteBlock(kind: .paragraph(""))
            return CurioCraftBlockMutationResult(blocks: [fresh], focusBlockID: fresh.id)
        }
        let nextFocusIdx = min(max(0, idx - 1), blocks.count - 1)
        return finalize(blocks, focus: blocks[nextFocusIdx].id)
    }

    public static func insertBlock(
        _ kind: CurioCraftNoteBlock.Kind,
        after blockID: UUID?,
        in inputBlocks: [CurioCraftNoteBlock]
    ) -> CurioCraftBlockMutationResult {
        var blocks = inputBlocks
        let newBlock = CurioCraftNoteBlock(kind: kind)

        if let blockID, let idx = blocks.firstIndex(where: { $0.id == blockID }) {
            // If current block is an empty plain paragraph, replace it directly!
            if case .paragraph(let t) = blocks[idx].kind, t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                blocks[idx] = newBlock
                if !newBlock.isSingleLineFlowBlock && idx == blocks.count - 1 {
                    let trailing = CurioCraftNoteBlock(kind: .paragraph(""))
                    blocks.append(trailing)
                    return finalize(blocks, focus: newBlock.isTextBearing ? newBlock.id : trailing.id)
                }
                return finalize(blocks, focus: newBlock.id)
            }
            blocks.insert(newBlock, at: idx + 1)
        } else {
            blocks.append(newBlock)
        }

        if let last = blocks.last, !last.isSingleLineFlowBlock {
            let trailing = CurioCraftNoteBlock(kind: .paragraph(""))
            blocks.append(trailing)
            if !newBlock.isTextBearing {
                return finalize(blocks, focus: trailing.id)
            }
        }
        return finalize(blocks, focus: newBlock.id)
    }

    public static func fromLegacyCanvasBlockKind(_ legacy: CurioNoteCanvasBlock.Kind) -> CurioCraftNoteBlock.Kind {
        switch legacy {
        case .paragraph(let t): return .paragraph(t)
        case .divider(let thick): return .divider(isThick: thick)
        case .textBlock(let body): return .calloutBlock(tone: .neutral, body: body)
        case .quoteBlock(let q): return .quoteBlock(q)
        case .codeBlock(let lang, let code): return .codeBlock(language: lang, code: code)
        case .barcode(let sym, let payload, let mode): return .barcode(symbology: sym, payload: payload, displayMode: mode)
        case .documentCard(let ref): return .documentCard(ref)
        case .collectionView(let ref): return .collectionView(ref)
        }
    }

    public static func replacingPrimaryText(of block: CurioCraftNoteBlock, with next: String) -> CurioCraftNoteBlock {
        var copy = block
        switch block.kind {
        case .paragraph: copy.kind = .paragraph(next)
        case .heading(let lvl, _): copy.kind = .heading(level: lvl, text: next)
        case .bulletItem: copy.kind = .bulletItem(next)
        case .numberedItem(let n, _): copy.kind = .numberedItem(number: n, text: next)
        case .checklistItem(let checked, _): copy.kind = .checklistItem(isChecked: checked, text: next)
        case .toggleBlock(_, let body, let exp): copy.kind = .toggleBlock(title: next, body: body, isExpanded: exp)
        case .calloutBlock(let tone, _): copy.kind = .calloutBlock(tone: tone, body: next)
        case .quoteBlock: copy.kind = .quoteBlock(next)
        case .codeBlock(let lang, _): copy.kind = .codeBlock(language: lang, code: next)
        default: break
        }
        return copy
    }

    // MARK: 3F. Private Helpers

    private static func finalize(_ input: [CurioCraftNoteBlock], focus: UUID?) -> CurioCraftBlockMutationResult {
        var blocks = input
        if blocks.isEmpty {
            let fresh = CurioCraftNoteBlock(kind: .paragraph(""))
            return CurioCraftBlockMutationResult(blocks: [fresh], focusBlockID: fresh.id)
        }
        renumberLists(&blocks)
        return CurioCraftBlockMutationResult(blocks: blocks, focusBlockID: focus)
    }

    public static func renumberLists(_ blocks: inout [CurioCraftNoteBlock]) {
        var countersByIndent: [Int: Int] = [:]
        for idx in blocks.indices {
            let lvl = blocks[idx].indentLevel
            if case .numberedItem(_, let text) = blocks[idx].kind {
                for deeper in countersByIndent.keys where deeper > lvl {
                    countersByIndent.removeValue(forKey: deeper)
                }
                let nextNum = (countersByIndent[lvl] ?? 0) + 1
                countersByIndent[lvl] = nextNum
                blocks[idx].kind = .numberedItem(number: nextNum, text: text)
            } else if blocks[idx].isListLike {
                for deeper in countersByIndent.keys where deeper >= lvl {
                    countersByIndent.removeValue(forKey: deeper)
                }
            } else {
                countersByIndent.removeAll()
            }
        }
    }

    private static func isPlainParagraph(_ block: CurioCraftNoteBlock) -> Bool {
        if case .paragraph = block.kind { return true }
        return false
    }

    private static func leadingIndentLevel(of rawLine: String) -> Int {
        let prefix = rawLine.prefix { $0 == " " || $0 == "\t" }
        let spaces = prefix.reduce(0) { $0 + ($1 == "\t" ? 2 : 1) }
        return min(4, spaces / 2)
    }

    private static func parseNumberedPrefix(_ content: String) -> (number: Int, rest: String)? {
        var digits = ""
        var idx = content.startIndex
        while idx < content.endIndex, content[idx].isNumber, digits.count < 4 {
            digits.append(content[idx])
            idx = content.index(after: idx)
        }
        guard !digits.isEmpty,
              let num = Int(digits),
              idx < content.endIndex,
              content[idx] == "." else {
            return nil
        }
        let afterDot = content.index(after: idx)
        guard afterDot < content.endIndex, content[afterDot] == " " else {
            return nil
        }
        return (num, String(content[content.index(after: afterDot)...]))
    }

}
