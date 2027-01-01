import CurioCore
import SwiftUI
import UIKit

// MARK: - Rich Text Field Display Surface (iOS / iPadOS — Long Text & Inline Note Renderer)

struct MobileDocumentLongTextValueView: View {
    @Bindable var store: MobileWorkspaceStore
    let doc: DocumentRecord
    let field: FieldDefinition
    let col: CollectionSchema
    var emptyColor: Color = Color.secondary.opacity(0.45)

    var body: some View {
        let rawMarkdown = doc.values[field.id]?.stringValue ?? ""
        if rawMarkdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            Text("—")
                .font(.body)
                .foregroundStyle(emptyColor)
        } else {
            MobileRichTextFieldView(
                markdown: rawMarkdown,
                accentHex: col.accentHex,
                onUpdateMarkdown: store.isCollectionAccessible(col) ? { updated in
                    store.updateDocumentField(doc.id, fieldID: field.id, value: updated.isEmpty ? .empty : .text(updated))
                } : nil
            )
        }
    }
}

struct MobileDocumentGroupLongTextSlotView: View {
    @Bindable var store: MobileWorkspaceStore
    let doc: DocumentRecord
    let field: FieldDefinition
    let col: CollectionSchema
    let slotIdx: Int
    let item: FieldValue

    var body: some View {
        MobileRichTextFieldView(
            markdown: item.stringValue,
            accentHex: col.accentHex,
            compact: true,
            onUpdateMarkdown: store.isCollectionAccessible(col) ? { updated in
                var updatedItems: [FieldValue] = {
                    if case .group(let arr) = doc.values[field.id] { return arr }
                    return []
                }()
                while updatedItems.count <= slotIdx {
                    updatedItems.append(.empty)
                }
                updatedItems[slotIdx] = updated.isEmpty ? .empty : .text(updated)
                store.updateDocumentField(
                    doc.id,
                    fieldID: field.id,
                    value: updatedItems.allSatisfy(\.isEmpty) ? .empty : .group(updatedItems)
                )
            } : nil
        )
    }
}

struct MobileRichTextFieldView: View {
    let markdown: String
    var accentHex: String = "#007AFF"
    var compact: Bool = false
    var onUpdateMarkdown: ((String) -> Void)? = nil
    var onNavigateToDocumentQualifier: ((String?) -> Void)? = nil

    var body: some View {
        let blocks = CurioRichTextEngine.parseBlocks(markdown)
        let stats = CurioRichTextEngine.checklistStats(in: markdown)
        let accent = Color(hex: accentHex)

        VStack(alignment: .leading, spacing: compact ? 5 : 7) {
            if stats.total >= 2 {
                HStack(spacing: 5) {
                    Image(systemName: stats.completed == stats.total ? "checkmark.circle.fill" : "checklist")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(stats.completed == stats.total ? Color.green : .secondary)
                    Text("\(stats.completed)/\(stats.total) completed")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(stats.completed == stats.total ? Color.green : .secondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    (stats.completed == stats.total ? Color.green.opacity(0.14) : Color(.tertiarySystemGroupedBackground)),
                    in: Capsule()
                )
                .padding(.bottom, 2)
            }

            ForEach(blocks) { block in
                blockView(block, accent: accent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.openURL, OpenURLAction { url in
            handleInlineLinkURL(url)
        })
    }

    @ViewBuilder
    private func blockView(_ block: CurioRichTextBlock, accent: Color) -> some View {
        let bodyFont: Font = compact ? .subheadline : .body

        switch block.kind {
        case .blank:
            Spacer().frame(height: compact ? 2 : 3)

        case .divider:
            Divider().padding(.vertical, 3)

        case .heading(let level, let text):
            let headingFont: Font = {
                switch level {
                case 1: return compact ? .headline : .title3.weight(.bold)
                case 2: return compact ? .subheadline.weight(.bold) : .headline
                default: return .subheadline.weight(.semibold)
                }
            }()
            inlineRichText(text, font: headingFont, accent: accent)
                .padding(.top, level == 1 ? 3 : 1)

        case .checklist(let isChecked, let indentLevel, let text, let lineIndex):
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                if let onUpdateMarkdown {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(CurioSymbolMicroMotion.quickSpring) {
                            let updated = CurioRichTextEngine.toggleChecklist(in: markdown, atLineIndex: lineIndex)
                            onUpdateMarkdown(updated)
                        }
                    } label: {
                        CurioAnimatedCheckboxGlyph(
                            isChecked: isChecked,
                            font: .body.weight(.medium),
                            checkedColor: accent,
                            uncheckedColor: .secondary
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isChecked ? "Mark unchecked" : "Mark checked")
                } else {
                    CurioAnimatedCheckboxGlyph(
                        isChecked: isChecked,
                        font: .body.weight(.medium),
                        checkedColor: accent,
                        uncheckedColor: .secondary
                    )
                }

                inlineRichText(
                    text,
                    font: bodyFont,
                    foreground: isChecked ? .secondary : .primary,
                    strikethrough: isChecked,
                    accent: accent
                )
            }
            .padding(.leading, CGFloat(indentLevel) * 14)
            .padding(.vertical, 1)

        case .bullet(let indentLevel, let text):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Circle()
                    .fill(accent.opacity(0.8))
                    .frame(width: 6, height: 6)
                    .offset(y: -2)

                inlineRichText(text, font: bodyFont, accent: accent)
            }
            .padding(.leading, CGFloat(indentLevel) * 14)

        case .numbered(let number, let indentLevel, let text):
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text("\(number).")
                    .font((compact ? Font.subheadline : Font.body).weight(.semibold).monospacedDigit())
                    .foregroundStyle(accent.opacity(0.9))

                inlineRichText(text, font: bodyFont, accent: accent)
            }
            .padding(.leading, CGFloat(indentLevel) * 14)

        case .quote(let text):
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(accent.opacity(0.68))
                    .frame(width: 3)

                inlineRichText(text, font: bodyFont, foreground: .secondary, accent: accent)
            }
            .padding(.vertical, 2)

        case .codeFence(let language, let code):
            CurioCodeBlockCardView(
                rawValue: code,
                configuredLanguage: language.isEmpty ? "plain" : language,
                showLineNumbers: false
            )

        case .paragraph(let text):
            inlineRichText(text, font: bodyFont, accent: accent)
        }
    }

    private func inlineRichText(
        _ raw: String,
        font: Font,
        foreground: Color = .primary,
        strikethrough: Bool = false,
        accent: Color
    ) -> some View {
        Text(Self.makeInlineAttributedString(from: raw, accent: accent))
            .font(font)
            .foregroundStyle(foreground)
            .strikethrough(strikethrough, color: .secondary)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func handleInlineLinkURL(_ url: URL) -> OpenURLAction.Result {
        if let decoded = CurioNoteInlineLinkTarget.decode(from: url) {
            switch decoded {
            case .document(let qualifier):
                onNavigateToDocumentQualifier?(qualifier)
                return .handled
            case .externalURL(let rawURL):
                guard !CurioPrivacyPolicy.shared.isOfflineModeEnabled,
                      let safeURL = FieldValue.safeClickableURL(from: rawURL) else {
                    return .handled
                }
                UIApplication.shared.open(safeURL)
                return .handled
            }
        }
        if !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            return .systemAction
        }
        return .handled
    }

    static func makeInlineAttributedString(from raw: String, accent: Color) -> AttributedString {
        var combined = AttributedString()
        for segment in CurioNoteInlineLinkCodec.parse(raw) {
            guard !segment.text.isEmpty else { continue }
            if let target = segment.linkTarget, let encodedURL = target.encodedAttributeURL() {
                var part = AttributedString(segment.text)
                part.link = encodedURL
                part.foregroundColor = accent
                part.underlineStyle = .single
                combined.append(part)
            } else if let md = try? AttributedString(
                markdown: segment.text,
                options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
            ) {
                combined.append(md)
            } else {
                combined.append(AttributedString(segment.text))
            }
        }
        return combined
    }
}

// MARK: - Automatic Rich Text Editor Card (iOS / iPadOS — Long Text & Inline Composer)

struct MobileRichTextEditorCard: View {
    let title: String
    @Binding var rawText: String
    var placeholder: String? = nil
    var isRequired: Bool = false
    var isCompactGroupItem: Bool = false
    var showsHeaderLabel: Bool = true
    var accentHex: String = "#007AFF"
    var minimumEditorHeight: CGFloat? = nil

    @State private var pendingCommand: (id: UUID, command: CurioRichTextFormatCommand)?
    @State private var isPreviewingRendered: Bool = false
    @State private var measuredHeight: CGFloat = 96

    private var resolvedPlaceholder: String {
        if let placeholder, !placeholder.isEmpty {
            return placeholder
        }
        return "Write rich text, headings, lists, or checklists…"
    }

    private var minHeight: CGFloat {
        if let minimumEditorHeight { return minimumEditorHeight }
        return isCompactGroupItem ? 78 : 104
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if showsHeaderLabel && !isCompactGroupItem {
                HStack(spacing: 3) {
                    Text(title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    if isRequired {
                        Text("*")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                            .accessibilityHidden(true)
                    }
                    Spacer()
                }
            }

            VStack(alignment: .leading, spacing: 0) {
                formattingToolbar
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Color(.tertiarySystemGroupedBackground).opacity(0.75))

                Divider()

                if isPreviewingRendered && !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    MobileRichTextFieldView(
                        markdown: rawText,
                        accentHex: accentHex,
                        compact: isCompactGroupItem,
                        onUpdateMarkdown: { updated in
                            rawText = updated
                        }
                    )
                    .padding(.horizontal, 10)
                    .padding(.vertical, 10)
                    .frame(minHeight: minHeight, alignment: .topLeading)
                } else {
                    ZStack(alignment: .topLeading) {
                        if rawText.isEmpty {
                            Text(resolvedPlaceholder)
                                .font(.body)
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 10)
                                .allowsHitTesting(false)
                        }

                        MobileLiveRichMarkdownTextView(
                            text: $rawText,
                            measuredHeight: $measuredHeight,
                            pendingCommand: $pendingCommand,
                            minHeight: minHeight
                        )
                        .frame(minHeight: max(minHeight, measuredHeight))
                    }
                }
            }
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(.vertical, isCompactGroupItem ? 0 : 2)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private var formattingToolbar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                toolbarPill(symbol: "bold", label: "Bold") { trigger(.bold) }
                toolbarPill(symbol: "italic", label: "Italic") { trigger(.italic) }
                toolbarPill(symbol: "strikethrough", label: "Strikethrough") { trigger(.strikethrough) }
                toolbarPill(symbol: "chevron.left.forwardslash.chevron.right", label: "Inline Code") { trigger(.inlineCode) }

                Divider().frame(height: 16)

                Menu {
                    Button("Heading 1") { trigger(.heading(1)) }
                    Button("Heading 2") { trigger(.heading(2)) }
                    Button("Heading 3") { trigger(.heading(3)) }
                } label: {
                    HStack(spacing: 2) {
                        Text("H")
                            .font(.caption.weight(.bold))
                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }

                toolbarPill(symbol: "checkmark.circle", label: "Checklist") { trigger(.checklist) }
                toolbarPill(symbol: "list.bullet", label: "Bullet List") { trigger(.bulletList) }
                toolbarPill(symbol: "list.number", label: "Numbered List") { trigger(.numberedList) }
                toolbarPill(symbol: "text.quote", label: "Quote") { trigger(.quote) }
                toolbarPill(symbol: "link", label: "Link") { trigger(.link) }

                if !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Divider().frame(height: 16)

                    Button {
                        isPreviewingRendered.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isPreviewingRendered ? "pencil" : "eye")
                                .font(.caption.weight(.semibold))
                            Text(isPreviewingRendered ? "Edit" : "Preview")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(isPreviewingRendered ? Color.accentColor : .secondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            isPreviewingRendered ? Color.accentColor.opacity(0.14) : Color(.secondarySystemGroupedBackground),
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func toolbarPill(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(width: 28, height: 26)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func trigger(_ command: CurioRichTextFormatCommand) {
        if isPreviewingRendered {
            isPreviewingRendered = false
        }
        pendingCommand = (UUID(), command)
    }
}

// MARK: - Live Rich-Styled UIKit Editor (`UITextView`)

private struct MobileLiveRichMarkdownTextView: UIViewRepresentable {
    @Binding var text: String
    @Binding var measuredHeight: CGFloat
    @Binding var pendingCommand: (id: UUID, command: CurioRichTextFormatCommand)?
    let minHeight: CGFloat

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> RichMarkdownUITextView {
        let tv = RichMarkdownUITextView()
        tv.delegate = context.coordinator
        tv.coordinatorRef = context.coordinator
        tv.isScrollEnabled = false
        tv.backgroundColor = .clear
        tv.textContainerInset = UIEdgeInsets(top: 10, left: 6, bottom: 10, right: 6)
        tv.textContainer.lineFragmentPadding = 4
        tv.textContainer.widthTracksTextView = true
        tv.textContainer.lineBreakMode = .byWordWrapping
        tv.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        tv.setContentHuggingPriority(.defaultLow, for: .horizontal)
        tv.smartQuotesType = .no
        tv.smartDashesType = .no
        tv.font = UIFont.preferredFont(forTextStyle: .body)
        tv.textColor = .label

        tv.text = text
        context.coordinator.applyLiveRichTypography(to: tv)
        context.coordinator.recalculateHeight(for: tv)
        return tv
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: RichMarkdownUITextView, context: Context) -> CGSize? {
        guard let proposedWidth = proposal.width, proposedWidth.isFinite, proposedWidth > 40 else {
            return nil
        }
        let fitted = uiView.sizeThatFits(CGSize(width: proposedWidth, height: .greatestFiniteMagnitude))
        return CGSize(width: proposedWidth, height: max(minHeight, ceil(fitted.height) + 4))
    }

    func updateUIView(_ uiView: RichMarkdownUITextView, context: Context) {
        context.coordinator.parent = self

        if !context.coordinator.isMutatingFromDelegate && uiView.text != text {
            let sel = uiView.selectedRange
            uiView.text = text
            context.coordinator.applyLiveRichTypography(to: uiView)
            let maxLen = (uiView.text as NSString).length
            let clampedLoc = min(sel.location, maxLen)
            let clampedLen = min(sel.length, maxLen - clampedLoc)
            uiView.selectedRange = NSRange(location: clampedLoc, length: clampedLen)
            context.coordinator.recalculateHeight(for: uiView)
        }

        if let cmd = pendingCommand, context.coordinator.lastCommandID != cmd.id {
            context.coordinator.lastCommandID = cmd.id
            let command = cmd.command
            DispatchQueue.main.async {
                context.coordinator.executeFormatCommand(command, on: uiView)
                self.pendingCommand = nil
            }
        }
    }

    final class RichMarkdownUITextView: UITextView {
        weak var coordinatorRef: Coordinator?

        override var keyCommands: [UIKeyCommand]? {
            [
                UIKeyCommand(title: "Bold", action: #selector(handleCmdBold), input: "b", modifierFlags: .command),
                UIKeyCommand(title: "Italic", action: #selector(handleCmdItalic), input: "i", modifierFlags: .command),
                UIKeyCommand(title: "Inline Code", action: #selector(handleCmdCode), input: "e", modifierFlags: .command),
                UIKeyCommand(title: "Strikethrough", action: #selector(handleCmdStrike), input: "x", modifierFlags: [.command, .shift])
            ]
        }

        @objc private func handleCmdBold() { coordinatorRef?.executeFormatCommand(.bold, on: self) }
        @objc private func handleCmdItalic() { coordinatorRef?.executeFormatCommand(.italic, on: self) }
        @objc private func handleCmdCode() { coordinatorRef?.executeFormatCommand(.inlineCode, on: self) }
        @objc private func handleCmdStrike() { coordinatorRef?.executeFormatCommand(.strikethrough, on: self) }
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: MobileLiveRichMarkdownTextView
        var isMutatingFromDelegate = false
        var lastCommandID: UUID?

        private static let inlineBoldRegex = try? NSRegularExpression(pattern: #"\*\*(?=\S)(.+?)(?<=\S)\*\*"#)
        private static let inlineItalicRegex = try? NSRegularExpression(pattern: #"(?<!\*)\*(?!\*)(?=\S)(.+?)(?<=\S)\*(?!\*)"#)
        private static let inlineStrikeRegex = try? NSRegularExpression(pattern: #"~~(?=\S)(.+?)(?<=\S)~~"#)
        private static let inlineCodeRegex = try? NSRegularExpression(pattern: #"`([^`\n]+)`"#)
        private static let inlineLinkRegex = try? NSRegularExpression(pattern: #"\[([^\]]+)\]\(([^)]+)\)|\[\[([^\]]+)\]\]"#)

        init(parent: MobileLiveRichMarkdownTextView) {
            self.parent = parent
        }

        var baseTypingAttributes: [NSAttributedString.Key: Any] {
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = 3
            return [
                .font: UIFont.preferredFont(forTextStyle: .body),
                .foregroundColor: UIColor.label,
                .paragraphStyle: paragraph
            ]
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            if text == "\n", range.length == 0 {
                if let cont = CurioRichTextEngine.handleReturnKey(
                    in: textView.text ?? "",
                    utf16Location: range.location,
                    utf16Length: 0
                ) {
                    applyEditResult(cont, to: textView)
                    return false
                }
            }
            return true
        }

        func textViewDidChange(_ textView: UITextView) {
            isMutatingFromDelegate = true
            parent.text = textView.text ?? ""
            applyLiveRichTypography(to: textView)
            recalculateHeight(for: textView)
            isMutatingFromDelegate = false
        }

        func executeFormatCommand(_ command: CurioRichTextFormatCommand, on tv: UITextView) {
            if !tv.isFirstResponder {
                tv.becomeFirstResponder()
            }
            let sel = tv.selectedRange
            let edit = CurioRichTextEngine.apply(
                command,
                to: tv.text ?? "",
                utf16Location: sel.location,
                utf16Length: sel.length
            )
            applyEditResult(edit, to: tv)
        }

        private func applyEditResult(_ edit: CurioRichTextEditResult, to tv: UITextView) {
            isMutatingFromDelegate = true
            tv.text = edit.text
            parent.text = edit.text
            applyLiveRichTypography(to: tv)
            let maxLen = (edit.text as NSString).length
            let loc = min(max(0, edit.utf16Location), maxLen)
            let len = min(max(0, edit.utf16Length), maxLen - loc)
            tv.selectedRange = NSRange(location: loc, length: len)
            recalculateHeight(for: tv)
            isMutatingFromDelegate = false
        }

        func recalculateHeight(for tv: UITextView) {
            let width = tv.bounds.width > 40 ? tv.bounds.width : 320
            let fitted = tv.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
            let target = max(parent.minHeight, ceil(fitted.height) + 4)
            if abs(parent.measuredHeight - target) > 2 {
                DispatchQueue.main.async {
                    self.parent.measuredHeight = target
                }
            }
        }

        func applyLiveRichTypography(to tv: UITextView) {
            guard tv.markedTextRange == nil else { return }
            let storage = tv.textStorage
            let fullNS = storage.string as NSString
            let fullRange = NSRange(location: 0, length: fullNS.length)
            let baseAttrs = baseTypingAttributes
            tv.typingAttributes = baseAttrs
            guard fullRange.length > 0 else { return }

            let baseFont = UIFont.preferredFont(forTextStyle: .body)
            let baseSize = baseFont.pointSize
            let boldFont = UIFont.systemFont(ofSize: baseSize, weight: .semibold)
            let italicFont = UIFont.italicSystemFont(ofSize: baseSize)
            let codeFont = UIFont.monospacedSystemFont(ofSize: max(13, baseSize - 1), weight: .regular)
            let syntaxColor = UIColor.tertiaryLabel

            let selectedRange = tv.selectedRange
            storage.beginEditing()
            storage.setAttributes(baseAttrs, range: fullRange)

            var insideFence = false
            var index = 0
            while index < fullNS.length {
                let lineRange = fullNS.lineRange(for: NSRange(location: index, length: 0))
                let line = fullNS.substring(with: lineRange)
                let trimmed = line.trimmingCharacters(in: .whitespaces)

                if trimmed.hasPrefix("```") {
                    insideFence.toggle()
                    storage.addAttributes([.font: codeFont, .foregroundColor: syntaxColor], range: lineRange)
                    index = NSMaxRange(lineRange)
                    continue
                }

                if insideFence {
                    storage.addAttributes([.font: codeFont, .foregroundColor: UIColor.secondaryLabel], range: lineRange)
                    index = NSMaxRange(lineRange)
                    continue
                }

                var lineSize = baseSize
                if trimmed.hasPrefix("# ") {
                    lineSize = baseSize + 4
                    storage.addAttribute(.font, value: UIFont.systemFont(ofSize: lineSize, weight: .bold), range: lineRange)
                    mutePrefix("# ", in: line, lineRange: lineRange, storage: storage)
                } else if trimmed.hasPrefix("## ") {
                    lineSize = baseSize + 2
                    storage.addAttribute(.font, value: UIFont.systemFont(ofSize: lineSize, weight: .semibold), range: lineRange)
                    mutePrefix("## ", in: line, lineRange: lineRange, storage: storage)
                } else if trimmed.hasPrefix("### ") {
                    lineSize = baseSize + 0.5
                    storage.addAttribute(.font, value: UIFont.systemFont(ofSize: lineSize, weight: .semibold), range: lineRange)
                    mutePrefix("### ", in: line, lineRange: lineRange, storage: storage)
                } else if trimmed.hasPrefix("- [x] ") || trimmed.hasPrefix("- [X] ") || trimmed.hasPrefix("* [x] ") || trimmed.hasPrefix("* [X] ") {
                    storage.addAttributes(
                        [
                            .foregroundColor: UIColor.secondaryLabel,
                            .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                            .strikethroughColor: UIColor.tertiaryLabel
                        ],
                        range: lineRange
                    )
                    highlightPrefix(length: 5, in: line, lineRange: lineRange, color: .tintColor, storage: storage, clearStrikethrough: true)
                } else if trimmed.hasPrefix("- [ ] ") || trimmed.hasPrefix("* [ ] ") {
                    highlightPrefix(length: 5, in: line, lineRange: lineRange, color: .secondaryLabel, storage: storage)
                } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                    highlightPrefix(length: 1, in: line, lineRange: lineRange, color: .tintColor, storage: storage)
                } else if trimmed.hasPrefix("> ") {
                    storage.addAttribute(.foregroundColor, value: UIColor.secondaryLabel, range: lineRange)
                    highlightPrefix(length: 1, in: line, lineRange: lineRange, color: .tintColor, storage: storage)
                } else if let num = CurioRichTextEngine.matchNumberedPrefix(in: trimmed) {
                    highlightPrefix(length: num.prefix.count - 1, in: line, lineRange: lineRange, color: .tintColor, storage: storage)
                }

                if let boldRegex = Self.inlineBoldRegex {
                    for match in boldRegex.matches(in: line, range: NSRange(location: 0, length: (line as NSString).length)) {
                        let abs = NSRange(location: lineRange.location + match.range.location, length: match.range.length)
                        storage.addAttribute(.font, value: UIFont.systemFont(ofSize: lineSize, weight: .bold), range: abs)
                        storage.addAttribute(.foregroundColor, value: syntaxColor, range: NSRange(location: abs.location, length: 2))
                        storage.addAttribute(.foregroundColor, value: syntaxColor, range: NSRange(location: NSMaxRange(abs) - 2, length: 2))
                    }
                }

                if let italicRegex = Self.inlineItalicRegex {
                    for match in italicRegex.matches(in: line, range: NSRange(location: 0, length: (line as NSString).length)) {
                        let abs = NSRange(location: lineRange.location + match.range.location, length: match.range.length)
                        storage.addAttribute(.font, value: lineSize == baseSize ? italicFont : UIFont.italicSystemFont(ofSize: lineSize), range: abs)
                        storage.addAttribute(.foregroundColor, value: syntaxColor, range: NSRange(location: abs.location, length: 1))
                        storage.addAttribute(.foregroundColor, value: syntaxColor, range: NSRange(location: NSMaxRange(abs) - 1, length: 1))
                    }
                }

                if let strikeRegex = Self.inlineStrikeRegex {
                    for match in strikeRegex.matches(in: line, range: NSRange(location: 0, length: (line as NSString).length)) {
                        let abs = NSRange(location: lineRange.location + match.range.location, length: match.range.length)
                        storage.addAttributes(
                            [
                                .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                                .foregroundColor: UIColor.secondaryLabel
                            ],
                            range: abs
                        )
                    }
                }

                if let codeRegex = Self.inlineCodeRegex {
                    for match in codeRegex.matches(in: line, range: NSRange(location: 0, length: (line as NSString).length)) {
                        let abs = NSRange(location: lineRange.location + match.range.location, length: match.range.length)
                        storage.addAttributes(
                            [
                                .font: codeFont,
                                .backgroundColor: UIColor.label.withAlphaComponent(0.06)
                            ],
                            range: abs
                        )
                    }
                }

                if let linkRegex = Self.inlineLinkRegex {
                    for match in linkRegex.matches(in: line, range: NSRange(location: 0, length: (line as NSString).length)) {
                        let abs = NSRange(location: lineRange.location + match.range.location, length: match.range.length)
                        storage.addAttributes(
                            [
                                .foregroundColor: UIColor.tintColor,
                                .font: boldFont
                            ],
                            range: abs
                        )
                    }
                }

                index = NSMaxRange(lineRange)
            }

            storage.endEditing()
            if NSMaxRange(selectedRange) <= fullNS.length && tv.selectedRange != selectedRange {
                tv.selectedRange = selectedRange
            }
        }

        private func mutePrefix(_ prefix: String, in line: String, lineRange: NSRange, storage: NSTextStorage) {
            let r = (line as NSString).range(of: prefix)
            if r.location != NSNotFound {
                storage.addAttribute(
                    .foregroundColor,
                    value: UIColor.tertiaryLabel,
                    range: NSRange(location: lineRange.location + r.location, length: r.length)
                )
            }
        }

        private func highlightPrefix(
            length: Int,
            in line: String,
            lineRange: NSRange,
            color: UIColor,
            storage: NSTextStorage,
            clearStrikethrough: Bool = false
        ) {
            let leading = line.prefix { $0 == " " || $0 == "\t" }.count
            guard leading + length <= (line as NSString).length else { return }
            let r = NSRange(location: lineRange.location + leading, length: length)
            var attrs: [NSAttributedString.Key: Any] = [
                .foregroundColor: color,
                .font: UIFont.monospacedSystemFont(ofSize: 13.5, weight: .semibold)
            ]
            if clearStrikethrough {
                attrs[.strikethroughStyle] = 0
            }
            storage.addAttributes(attrs, range: r)
        }
    }
}
