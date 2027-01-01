import Foundation

// MARK: - Rich Text Block Model (Long Text & Inline Rich Composer)

public struct CurioRichTextBlock: Identifiable, Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case blank
        case divider
        case heading(level: Int, text: String)
        case checklist(isChecked: Bool, indentLevel: Int, text: String, lineIndex: Int)
        case bullet(indentLevel: Int, text: String)
        case numbered(number: Int, indentLevel: Int, text: String)
        case quote(text: String)
        case codeFence(language: String, code: String)
        case paragraph(text: String)
    }

    public let id: String
    public let kind: Kind

    public init(id: String, kind: Kind) {
        self.id = id
        self.kind = kind
    }
}

public enum CurioRichTextFormatCommand: Sendable, Equatable {
    case bold
    case italic
    case strikethrough
    case inlineCode
    case heading(Int)
    case checklist
    case bulletList
    case numberedList
    case quote
    case codeBlock
    case divider
    case link
}

public struct CurioRichTextEditResult: Sendable, Equatable {
    public let text: String
    public let utf16Location: Int
    public let utf16Length: Int

    public init(text: String, utf16Location: Int, utf16Length: Int) {
        self.text = text
        self.utf16Location = utf16Location
        self.utf16Length = utf16Length
    }
}

// MARK: - Rich Text Parsing, Formatting & Smart Continuation Engine

public enum CurioRichTextEngine {

    // MARK: 1. Structured Block Parsing

    public static func parseBlocks(_ markdown: String) -> [CurioRichTextBlock] {
        let normalized = markdown.replacingOccurrences(of: "\r\n", with: "\n")
        guard !normalized.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }

        let lines = normalized.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var blocks: [CurioRichTextBlock] = []
        var idx = 0

        while idx < lines.count {
            let rawLine = lines[idx]
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                let startIdx = idx
                var codeLines: [String] = []
                idx += 1
                while idx < lines.count {
                    if lines[idx].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                        idx += 1
                        break
                    }
                    codeLines.append(lines[idx])
                    idx += 1
                }
                blocks.append(
                    CurioRichTextBlock(
                        id: "fence-\(startIdx)",
                        kind: .codeFence(language: lang, code: codeLines.joined(separator: "\n"))
                    )
                )
                continue
            }

            blocks.append(parseSingleLineBlock(rawLine, lineIndex: idx))
            idx += 1
        }

        return blocks
    }

    private static func parseSingleLineBlock(_ rawLine: String, lineIndex: Int) -> CurioRichTextBlock {
        let id = "line-\(lineIndex)"
        let leadingSpaces = rawLine.prefix { $0 == " " || $0 == "\t" }
        let indentWidth = leadingSpaces.reduce(0) { $0 + ($1 == "\t" ? 2 : 1) }
        let indentLevel = min(4, indentWidth / 2)
        let trimmedLeading = String(rawLine.dropFirst(leadingSpaces.count))
        let trimmedAll = trimmedLeading.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmedAll.isEmpty {
            return CurioRichTextBlock(id: id, kind: .blank)
        }

        if trimmedAll == "---" || trimmedAll == "===" || trimmedAll == "***" || trimmedAll == "___" {
            return CurioRichTextBlock(id: id, kind: .divider)
        }

        if trimmedAll == ":::text" || trimmedAll == ":::" || trimmedAll.hasPrefix(":::callout") {
            return CurioRichTextBlock(id: id, kind: .blank)
        }

        if trimmedAll.hasPrefix(":::toggle[collapsed]") {
            let title = String(trimmedAll.dropFirst(":::toggle[collapsed]".count)).trimmingCharacters(in: .whitespaces)
            return CurioRichTextBlock(id: id, kind: .heading(level: 3, text: title.isEmpty ? "Toggle" : title))
        }
        if trimmedAll.hasPrefix(":::toggle") {
            let title = String(trimmedAll.dropFirst(":::toggle".count)).trimmingCharacters(in: .whitespaces)
            return CurioRichTextBlock(id: id, kind: .heading(level: 3, text: title.isEmpty ? "Toggle" : title))
        }

        if trimmedLeading.hasPrefix("### ") {
            return CurioRichTextBlock(id: id, kind: .heading(level: 3, text: String(trimmedLeading.dropFirst(4))))
        }
        if trimmedLeading.hasPrefix("## ") {
            return CurioRichTextBlock(id: id, kind: .heading(level: 2, text: String(trimmedLeading.dropFirst(3))))
        }
        if trimmedLeading.hasPrefix("# ") {
            return CurioRichTextBlock(id: id, kind: .heading(level: 1, text: String(trimmedLeading.dropFirst(2))))
        }

        if let checklist = matchChecklistPrefix(in: trimmedLeading) {
            return CurioRichTextBlock(
                id: id,
                kind: .checklist(
                    isChecked: checklist.isChecked,
                    indentLevel: indentLevel,
                    text: checklist.body,
                    lineIndex: lineIndex
                )
            )
        }

        for bulletPrefix in ["- ", "* ", "\u{2022} "] {
            if trimmedLeading.hasPrefix(bulletPrefix) {
                return CurioRichTextBlock(
                    id: id,
                    kind: .bullet(
                        indentLevel: indentLevel,
                        text: String(trimmedLeading.dropFirst(bulletPrefix.count))
                    )
                )
            }
        }

        if let numbered = matchNumberedPrefix(in: trimmedLeading) {
            return CurioRichTextBlock(
                id: id,
                kind: .numbered(
                    number: numbered.number,
                    indentLevel: indentLevel,
                    text: numbered.body
                )
            )
        }

        if trimmedLeading.hasPrefix("> ") {
            return CurioRichTextBlock(id: id, kind: .quote(text: String(trimmedLeading.dropFirst(2))))
        }
        if trimmedAll == ">" {
            return CurioRichTextBlock(id: id, kind: .quote(text: ""))
        }

        return CurioRichTextBlock(id: id, kind: .paragraph(text: trimmedLeading))
    }

    public static func matchChecklistPrefix(in trimmedLeading: String) -> (markerLength: Int, isChecked: Bool, body: String)? {
        let candidates: [(prefix: String, checked: Bool)] = [
            ("- [ ] ", false),
            ("- [x] ", true),
            ("- [X] ", true),
            ("* [ ] ", false),
            ("* [x] ", true),
            ("* [X] ", true),
            ("\u{25CB} ", false),
            ("\u{25C9} ", true)
        ]
        for item in candidates where trimmedLeading.hasPrefix(item.prefix) {
            return (
                markerLength: item.prefix.count,
                isChecked: item.checked,
                body: String(trimmedLeading.dropFirst(item.prefix.count))
            )
        }
        return nil
    }

    public static func matchNumberedPrefix(in trimmedLeading: String) -> (prefix: String, number: Int, body: String)? {
        var digits = ""
        var index = trimmedLeading.startIndex
        while index < trimmedLeading.endIndex, trimmedLeading[index].isWholeNumber, digits.count < 5 {
            digits.append(trimmedLeading[index])
            index = trimmedLeading.index(after: index)
        }
        guard !digits.isEmpty,
              let num = Int(digits),
              index < trimmedLeading.endIndex,
              trimmedLeading[index] == "." else {
            return nil
        }
        let afterDot = trimmedLeading.index(after: index)
        guard afterDot < trimmedLeading.endIndex, trimmedLeading[afterDot] == " " else {
            return nil
        }
        let bodyStart = trimmedLeading.index(after: afterDot)
        return (
            prefix: "\(digits). ",
            number: num,
            body: String(trimmedLeading[bodyStart...])
        )
    }

    // MARK: 2. Interactive Checklist Helpers

    public static func checklistStats(in markdown: String) -> (completed: Int, total: Int) {
        var completed = 0
        var total = 0
        for block in parseBlocks(markdown) {
            if case .checklist(let isChecked, _, _, _) = block.kind {
                total += 1
                if isChecked {
                    completed += 1
                }
            }
        }
        return (completed, total)
    }

    public static func toggleChecklist(in markdown: String, atLineIndex lineIndex: Int) -> String {
        let normalized = markdown.replacingOccurrences(of: "\r\n", with: "\n")
        var lines = normalized.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard lines.indices.contains(lineIndex) else { return markdown }

        let line = lines[lineIndex]
        let leadingWhitespace = String(line.prefix { $0 == " " || $0 == "\t" })
        let rest = String(line.dropFirst(leadingWhitespace.count))

        if rest.hasPrefix("- [ ] ") {
            lines[lineIndex] = leadingWhitespace + "- [x] " + String(rest.dropFirst(6))
        } else if rest.hasPrefix("- [x] ") || rest.hasPrefix("- [X] ") {
            lines[lineIndex] = leadingWhitespace + "- [ ] " + String(rest.dropFirst(6))
        } else if rest.hasPrefix("* [ ] ") {
            lines[lineIndex] = leadingWhitespace + "* [x] " + String(rest.dropFirst(6))
        } else if rest.hasPrefix("* [x] ") || rest.hasPrefix("* [X] ") {
            lines[lineIndex] = leadingWhitespace + "* [ ] " + String(rest.dropFirst(6))
        } else if rest.hasPrefix("\u{25CB} ") {
            lines[lineIndex] = leadingWhitespace + "\u{25C9} " + String(rest.dropFirst(2))
        } else if rest.hasPrefix("\u{25C9} ") {
            lines[lineIndex] = leadingWhitespace + "\u{25CB} " + String(rest.dropFirst(2))
        }

        return lines.joined(separator: "\n")
    }

    // MARK: 3. Selection-Aware Rich Formatting Commands

    public static func apply(
        _ command: CurioRichTextFormatCommand,
        to rawText: String,
        utf16Location: Int,
        utf16Length: Int
    ) -> CurioRichTextEditResult {
        let ns = rawText as NSString
        let safeLoc = min(max(0, utf16Location), ns.length)
        let safeLen = min(max(0, utf16Length), ns.length - safeLoc)
        let sel = NSRange(location: safeLoc, length: safeLen)

        switch command {
        case .bold:
            return toggleInlineWrapper(in: ns, selection: sel, delimiter: "**", placeholder: "bold")
        case .italic:
            return toggleItalicWrapper(in: ns, selection: sel)
        case .strikethrough:
            return toggleInlineWrapper(in: ns, selection: sel, delimiter: "~~", placeholder: "text")
        case .inlineCode:
            return toggleInlineWrapper(in: ns, selection: sel, delimiter: "`", placeholder: "code")
        case .heading(let level):
            let clamped = min(max(1, level), 3)
            let prefix = String(repeating: "#", count: clamped) + " "
            return toggleLinePrefix(in: ns, selection: sel, targetKind: .heading(prefix))
        case .checklist:
            return toggleLinePrefix(in: ns, selection: sel, targetKind: .fixed("- [ ] "))
        case .bulletList:
            return toggleLinePrefix(in: ns, selection: sel, targetKind: .fixed("- "))
        case .numberedList:
            return toggleLinePrefix(in: ns, selection: sel, targetKind: .numbered)
        case .quote:
            return toggleLinePrefix(in: ns, selection: sel, targetKind: .fixed("> "))
        case .codeBlock:
            return applyCodeFence(in: ns, selection: sel)
        case .divider:
            return insertDivider(in: ns, selection: sel)
        case .link:
            return applyInlineLink(in: ns, selection: sel)
        }
    }

    private static func toggleInlineWrapper(
        in ns: NSString,
        selection: NSRange,
        delimiter: String,
        placeholder: String
    ) -> CurioRichTextEditResult {
        let dLen = (delimiter as NSString).length

        if selection.length >= dLen * 2 {
            let selected = ns.substring(with: selection)
            if selected.hasPrefix(delimiter) && selected.hasSuffix(delimiter) {
                let inner = String(selected.dropFirst(delimiter.count).dropLast(delimiter.count))
                let updated = ns.replacingCharacters(in: selection, with: inner)
                return CurioRichTextEditResult(
                    text: updated,
                    utf16Location: selection.location,
                    utf16Length: (inner as NSString).length
                )
            }
        }

        if selection.location >= dLen && NSMaxRange(selection) + dLen <= ns.length {
            let before = ns.substring(with: NSRange(location: selection.location - dLen, length: dLen))
            let after = ns.substring(with: NSRange(location: NSMaxRange(selection), length: dLen))
            if before == delimiter && after == delimiter {
                let outerRange = NSRange(location: selection.location - dLen, length: selection.length + dLen * 2)
                let inner = ns.substring(with: selection)
                let updated = ns.replacingCharacters(in: outerRange, with: inner)
                return CurioRichTextEditResult(
                    text: updated,
                    utf16Location: selection.location - dLen,
                    utf16Length: selection.length
                )
            }
        }

        if selection.length > 0 {
            let inner = ns.substring(with: selection)
            let wrapped = delimiter + inner + delimiter
            let updated = ns.replacingCharacters(in: selection, with: wrapped)
            return CurioRichTextEditResult(
                text: updated,
                utf16Location: selection.location + dLen,
                utf16Length: selection.length
            )
        } else {
            let wrapped = delimiter + placeholder + delimiter
            let updated = ns.replacingCharacters(in: selection, with: wrapped)
            return CurioRichTextEditResult(
                text: updated,
                utf16Location: selection.location + dLen,
                utf16Length: (placeholder as NSString).length
            )
        }
    }

    private static func toggleItalicWrapper(in ns: NSString, selection: NSRange) -> CurioRichTextEditResult {
        if selection.length >= 2 {
            let selected = ns.substring(with: selection)
            let isBoldOnly = selected.hasPrefix("**") && selected.hasSuffix("**") && !selected.hasPrefix("***")
            if !isBoldOnly && selected.hasPrefix("*") && selected.hasSuffix("*") {
                let inner = String(selected.dropFirst().dropLast())
                let updated = ns.replacingCharacters(in: selection, with: inner)
                return CurioRichTextEditResult(
                    text: updated,
                    utf16Location: selection.location,
                    utf16Length: (inner as NSString).length
                )
            }
        }

        if selection.location >= 1 && NSMaxRange(selection) + 1 <= ns.length {
            let before = ns.substring(with: NSRange(location: selection.location - 1, length: 1))
            let after = ns.substring(with: NSRange(location: NSMaxRange(selection), length: 1))
            if before == "*" && after == "*" {
                let twoBefore = selection.location >= 2
                    ? ns.substring(with: NSRange(location: selection.location - 2, length: 2))
                    : ""
                let twoAfter = NSMaxRange(selection) + 2 <= ns.length
                    ? ns.substring(with: NSRange(location: NSMaxRange(selection), length: 2))
                    : ""
                let threeBefore = selection.location >= 3
                    ? ns.substring(with: NSRange(location: selection.location - 3, length: 3))
                    : ""
                let isSurroundedByBoldOnly = (twoBefore == "**" && twoAfter == "**" && threeBefore != "***")
                if !isSurroundedByBoldOnly {
                    let outer = NSRange(location: selection.location - 1, length: selection.length + 2)
                    let inner = ns.substring(with: selection)
                    let updated = ns.replacingCharacters(in: outer, with: inner)
                    return CurioRichTextEditResult(
                        text: updated,
                        utf16Location: selection.location - 1,
                        utf16Length: selection.length
                    )
                }
            }
        }

        if selection.length > 0 {
            let inner = ns.substring(with: selection)
            let wrapped = "*" + inner + "*"
            let updated = ns.replacingCharacters(in: selection, with: wrapped)
            return CurioRichTextEditResult(
                text: updated,
                utf16Location: selection.location + 1,
                utf16Length: selection.length
            )
        } else {
            let placeholder = "italic"
            let wrapped = "*" + placeholder + "*"
            let updated = ns.replacingCharacters(in: selection, with: wrapped)
            return CurioRichTextEditResult(
                text: updated,
                utf16Location: selection.location + 1,
                utf16Length: (placeholder as NSString).length
            )
        }
    }

    private enum LinePrefixTarget {
        case heading(String)
        case fixed(String)
        case numbered
    }

    private static func toggleLinePrefix(
        in ns: NSString,
        selection: NSRange,
        targetKind: LinePrefixTarget
    ) -> CurioRichTextEditResult {
        if ns.length == 0 {
            let prefix: String
            switch targetKind {
            case .heading(let h): prefix = h
            case .fixed(let f): prefix = f
            case .numbered: prefix = "1. "
            }
            return CurioRichTextEditResult(text: prefix, utf16Location: (prefix as NSString).length, utf16Length: 0)
        }

        let lineBlockRange = ns.lineRange(for: selection)
        let blockString = ns.substring(with: lineBlockRange)
        let hasTrailingNewline = blockString.hasSuffix("\n")
        let trimmedBlock = hasTrailingNewline ? String(blockString.dropLast()) : blockString
        let rawLines = trimmedBlock.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        let allAlreadyMatch: Bool = rawLines.allSatisfy { line in
            let stripped = stripLeadingWhitespace(from: line).body
            switch targetKind {
            case .heading(let h):
                return stripped.hasPrefix(h)
            case .fixed(let f):
                if f == "- [ ] " {
                    return matchChecklistPrefix(in: stripped) != nil
                }
                if f == "- " {
                    return (stripped.hasPrefix("- ") || stripped.hasPrefix("* ") || stripped.hasPrefix("\u{2022} "))
                        && matchChecklistPrefix(in: stripped) == nil
                }
                return stripped.hasPrefix(f)
            case .numbered:
                return matchNumberedPrefix(in: stripped) != nil
            }
        }

        var transformedLines: [String] = []
        for (idx, line) in rawLines.enumerated() {
            let split = stripLeadingWhitespace(from: line)
            let cleanBody = stripExistingBlockPrefix(from: split.body)
            if allAlreadyMatch {
                transformedLines.append(split.indent + cleanBody)
            } else {
                let prefix: String
                switch targetKind {
                case .heading(let h):
                    prefix = h
                case .fixed(let f):
                    prefix = f
                case .numbered:
                    prefix = "\(idx + 1). "
                }
                transformedLines.append(split.indent + prefix + cleanBody)
            }
        }

        let rebuilt = transformedLines.joined(separator: "\n") + (hasTrailingNewline ? "\n" : "")
        let updated = ns.replacingCharacters(in: lineBlockRange, with: rebuilt)
        let rebuiltUTF16Len = (rebuilt as NSString).length - (hasTrailingNewline ? 1 : 0)

        if rawLines.count == 1 && selection.length == 0 {
            let delta = (rebuilt as NSString).length - lineBlockRange.length
            let newCursor = max(lineBlockRange.location, min(lineBlockRange.location + rebuiltUTF16Len, selection.location + delta))
            return CurioRichTextEditResult(text: updated, utf16Location: newCursor, utf16Length: 0)
        } else {
            return CurioRichTextEditResult(
                text: updated,
                utf16Location: lineBlockRange.location,
                utf16Length: max(0, rebuiltUTF16Len)
            )
        }
    }

    private static func stripLeadingWhitespace(from line: String) -> (indent: String, body: String) {
        let indent = String(line.prefix { $0 == " " || $0 == "\t" })
        return (indent, String(line.dropFirst(indent.count)))
    }

    private static func stripExistingBlockPrefix(from trimmedLeading: String) -> String {
        for h in ["### ", "## ", "# "] where trimmedLeading.hasPrefix(h) {
            return String(trimmedLeading.dropFirst(h.count))
        }
        if let check = matchChecklistPrefix(in: trimmedLeading) {
            return check.body
        }
        for b in ["- ", "* ", "\u{2022} ", "> "] where trimmedLeading.hasPrefix(b) {
            return String(trimmedLeading.dropFirst(b.count))
        }
        if let num = matchNumberedPrefix(in: trimmedLeading) {
            return num.body
        }
        return trimmedLeading
    }

    private static func applyCodeFence(in ns: NSString, selection: NSRange) -> CurioRichTextEditResult {
        let selected = selection.length > 0 ? ns.substring(with: selection) : "code"
        let needsLeadingNewline = selection.location > 0
            && ns.substring(with: NSRange(location: selection.location - 1, length: 1)) != "\n"
        let needsTrailingNewline = NSMaxRange(selection) < ns.length
            && ns.substring(with: NSRange(location: NSMaxRange(selection), length: 1)) != "\n"

        let prefix = (needsLeadingNewline ? "\n" : "") + "```\n"
        let suffix = "\n```" + (needsTrailingNewline ? "\n" : "")
        let replacement = prefix + selected + suffix
        let updated = ns.replacingCharacters(in: selection, with: replacement)
        return CurioRichTextEditResult(
            text: updated,
            utf16Location: selection.location + (prefix as NSString).length,
            utf16Length: (selected as NSString).length
        )
    }

    private static func insertDivider(in ns: NSString, selection: NSRange) -> CurioRichTextEditResult {
        let needsLeadingNewline = selection.location > 0
            && ns.substring(with: NSRange(location: selection.location - 1, length: 1)) != "\n"
        let replacement = (needsLeadingNewline ? "\n" : "") + "---\n"
        let updated = ns.replacingCharacters(in: selection, with: replacement)
        return CurioRichTextEditResult(
            text: updated,
            utf16Location: selection.location + (replacement as NSString).length,
            utf16Length: 0
        )
    }

    private static func applyInlineLink(in ns: NSString, selection: NSRange) -> CurioRichTextEditResult {
        if selection.length > 0 {
            let selected = ns.substring(with: selection).trimmingCharacters(in: .whitespacesAndNewlines)
            if selected.lowercased().hasPrefix("http://") || selected.lowercased().hasPrefix("https://") {
                let label = "Link"
                let replacement = "[\(label)](\(selected))"
                let updated = ns.replacingCharacters(in: selection, with: replacement)
                return CurioRichTextEditResult(
                    text: updated,
                    utf16Location: selection.location + 1,
                    utf16Length: (label as NSString).length
                )
            } else {
                let rawSel = ns.substring(with: selection)
                let urlPlaceholder = "https://"
                let replacement = "[\(rawSel)](\(urlPlaceholder))"
                let updated = ns.replacingCharacters(in: selection, with: replacement)
                let urlStart = selection.location + (rawSel as NSString).length + 3
                return CurioRichTextEditResult(
                    text: updated,
                    utf16Location: urlStart,
                    utf16Length: (urlPlaceholder as NSString).length
                )
            }
        } else {
            let label = "Link"
            let urlPlaceholder = "https://"
            let replacement = "[\(label)](\(urlPlaceholder))"
            let updated = ns.replacingCharacters(in: selection, with: replacement)
            return CurioRichTextEditResult(
                text: updated,
                utf16Location: selection.location + 1,
                utf16Length: (label as NSString).length
            )
        }
    }

    // MARK: 4. Smart Return / Enter List & Checklist Continuation

    /// Handles `Return` inside checklists, bulleted lists, numbered lists, and blockquotes:
    /// - Continues the list prefix on the next line when the current item has text.
    /// - Cleanly exits the list (removing the empty prefix) when pressing `Return` on an empty item.
    /// Returns `nil` when standard newline insertion should proceed.
    public static func handleReturnKey(
        in rawText: String,
        utf16Location: Int,
        utf16Length: Int
    ) -> CurioRichTextEditResult? {
        guard utf16Length == 0 else { return nil }
        let ns = rawText as NSString
        guard utf16Location >= 0 && utf16Location <= ns.length else { return nil }

        let lineRange = ns.lineRange(for: NSRange(location: utf16Location, length: 0))
        var contentEnd = NSMaxRange(lineRange)
        while contentEnd > lineRange.location {
            let ch = ns.character(at: contentEnd - 1)
            if ch == 10 || ch == 13 {
                contentEnd -= 1
            } else {
                break
            }
        }

        let currentLineRange = NSRange(location: lineRange.location, length: contentEnd - lineRange.location)
        let currentLine = ns.substring(with: currentLineRange)
        let split = stripLeadingWhitespace(from: currentLine)
        let trimmedLeading = split.body

        let continuationPrefix: String
        let prefixCharCount: Int
        let itemBody: String

        if let check = matchChecklistPrefix(in: trimmedLeading) {
            let nextMarker = trimmedLeading.hasPrefix("* ") ? "* [ ] " : (trimmedLeading.hasPrefix("\u{25CB}") || trimmedLeading.hasPrefix("\u{25C9}") ? "\u{25CB} " : "- [ ] ")
            continuationPrefix = split.indent + nextMarker
            prefixCharCount = (split.indent as NSString).length + (String(trimmedLeading.prefix(check.markerLength)) as NSString).length
            itemBody = check.body
        } else if trimmedLeading.hasPrefix("- ") {
            continuationPrefix = split.indent + "- "
            prefixCharCount = (split.indent as NSString).length + 2
            itemBody = String(trimmedLeading.dropFirst(2))
        } else if trimmedLeading.hasPrefix("* ") {
            continuationPrefix = split.indent + "* "
            prefixCharCount = (split.indent as NSString).length + 2
            itemBody = String(trimmedLeading.dropFirst(2))
        } else if trimmedLeading.hasPrefix("\u{2022} ") {
            continuationPrefix = split.indent + "\u{2022} "
            prefixCharCount = (split.indent as NSString).length + ("\u{2022} " as NSString).length
            itemBody = String(trimmedLeading.dropFirst(2))
        } else if let num = matchNumberedPrefix(in: trimmedLeading) {
            continuationPrefix = split.indent + "\(num.number + 1). "
            prefixCharCount = (split.indent as NSString).length + (num.prefix as NSString).length
            itemBody = num.body
        } else if trimmedLeading.hasPrefix("> ") {
            continuationPrefix = split.indent + "> "
            prefixCharCount = (split.indent as NSString).length + 2
            itemBody = String(trimmedLeading.dropFirst(2))
        } else {
            return nil
        }

        // If cursor is before the prefix ends, perform normal newline
        guard utf16Location >= lineRange.location + prefixCharCount else {
            return nil
        }

        // Pressing Return on an empty list/checklist/quote item exits the list cleanly
        if itemBody.trimmingCharacters(in: .whitespaces).isEmpty {
            let updated = ns.replacingCharacters(in: currentLineRange, with: "")
            return CurioRichTextEditResult(
                text: updated,
                utf16Location: currentLineRange.location,
                utf16Length: 0
            )
        }

        let insertion = "\n" + continuationPrefix
        let updated = ns.replacingCharacters(in: NSRange(location: utf16Location, length: 0), with: insertion)
        return CurioRichTextEditResult(
            text: updated,
            utf16Location: utf16Location + (insertion as NSString).length,
            utf16Length: 0
        )
    }

    public static func inlineAttributedString(from raw: String) -> AttributedString {
        guard !raw.isEmpty else { return AttributedString() }
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace,
            failurePolicy: .returnPartiallyParsedIfPossible
        )
        if let parsed = try? AttributedString(markdown: raw, options: options) {
            return parsed
        }
        return AttributedString(raw)
    }
}
