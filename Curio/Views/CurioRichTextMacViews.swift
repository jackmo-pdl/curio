import AppKit
import CurioCore
import SwiftUI

// MARK: - Rich Text Field Display Surface (macOS — Long Text & Inline Note Renderer)

struct CurioMacDocumentLongTextValueView: View {
    @Bindable var store: WorkspaceStore
    let doc: DocumentRecord
    let field: FieldDefinition
    let collection: CollectionSchema
    let rawVal: FieldValue

    var body: some View {
        let rawMarkdown = rawVal.stringValue
        if CurioNoteMarkdownEngine.cleanListDisplayPreview(from: rawMarkdown).isEmpty
            && rawMarkdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            Text("—")
                .font(CurioTypography.fieldValueMedium)
                .foregroundStyle(.tertiary)
        } else {
            CurioMacRichTextFieldView(
                markdown: rawMarkdown,
                accentHex: collection.accentHex,
                onUpdateMarkdown: { updated in
                    store.updateDocumentValue(
                        docID: doc.id,
                        fieldID: field.id,
                        value: updated.isEmpty ? .empty : .text(updated)
                    )
                },
                onNavigateToDocumentQualifier: { qualifier in
                    if let targetID = store.coreStore.resolveInlineLinkDocumentID(qualifier: qualifier) {
                        CurioFocusHelper.resignActiveTextInput()
                        store.navigateToDocument(id: targetID)
                    }
                }
            )
        }
    }
}

struct CurioMacDocumentGroupLongTextSlotView: View {
    @Bindable var store: WorkspaceStore
    let doc: DocumentRecord
    let field: FieldDefinition
    let collection: CollectionSchema
    let slotIndex: Int
    let value: FieldValue

    var body: some View {
        let rawSlotMarkdown = value.stringValue
        if rawSlotMarkdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            Text("—")
                .font(CurioTypography.rowTitleSelected)
                .foregroundStyle(.tertiary)
        } else {
            CurioMacRichTextFieldView(
                markdown: rawSlotMarkdown,
                accentHex: collection.accentHex,
                compact: true,
                onUpdateMarkdown: { updated in
                    var items: [FieldValue] = {
                        if case .group(let arr) = doc.values[field.id] { return arr }
                        return []
                    }()
                    while items.count <= slotIndex {
                        items.append(.empty)
                    }
                    items[slotIndex] = updated.isEmpty ? .empty : .text(updated)
                    store.updateDocumentValue(
                        docID: doc.id,
                        fieldID: field.id,
                        value: items.allSatisfy(\.isEmpty) ? .empty : .group(items)
                    )
                },
                onNavigateToDocumentQualifier: { qualifier in
                    if let targetID = store.coreStore.resolveInlineLinkDocumentID(qualifier: qualifier) {
                        CurioFocusHelper.resignActiveTextInput()
                        store.navigateToDocument(id: targetID)
                    }
                }
            )
        }
    }
}

struct CurioMacRichTextFieldView: View {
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
                HStack(spacing: 6) {
                    Image(systemName: stats.completed == stats.total ? "checkmark.circle.fill" : "checklist")
                        .font(CurioTypography.badge)
                        .foregroundStyle(stats.completed == stats.total ? Color.green : .secondary)
                    Text("\(stats.completed)/\(stats.total) completed")
                        .font(CurioTypography.captionMetaMedium.monospacedDigit())
                        .foregroundStyle(stats.completed == stats.total ? Color.green : .secondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 2.5)
                .background(
                    (stats.completed == stats.total ? Color.green.opacity(0.13) : Color.primary.opacity(0.055)),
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
        let bodyFont = compact ? CurioTypography.rowTitle : CurioTypography.fieldValue

        switch block.kind {
        case .blank:
            Spacer().frame(height: compact ? 2 : 3)

        case .divider:
            Divider().padding(.vertical, 3)

        case .heading(let level, let text):
            let headingFont: Font = {
                switch level {
                case 1: return CurioTypography.text(size: compact ? 15.5 : 17, weight: .bold)
                case 2: return compact ? CurioTypography.cardTitle : CurioTypography.sheetTitle
                default: return CurioTypography.rowTitleSemibold
                }
            }()
            inlineRichText(text, font: headingFont, accent: accent)
                .padding(.top, level == 1 ? 3 : 1.5)

        case .checklist(let isChecked, let indentLevel, let text, let lineIndex):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let onUpdateMarkdown {
                    Button {
                        withAnimation(CurioSymbolMicroMotion.quickSpring) {
                            let updated = CurioRichTextEngine.toggleChecklist(in: markdown, atLineIndex: lineIndex)
                            onUpdateMarkdown(updated)
                        }
                    } label: {
                        CurioAnimatedCheckboxGlyph(
                            isChecked: isChecked,
                            font: CurioTypography.cardTitle,
                            checkedColor: accent,
                            uncheckedColor: .secondary
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isChecked ? "Mark unchecked" : "Mark checked")
                } else {
                    CurioAnimatedCheckboxGlyph(
                        isChecked: isChecked,
                        font: CurioTypography.cardTitle,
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
                    .fill(accent.opacity(0.78))
                    .frame(width: 5.5, height: 5.5)
                    .offset(y: -2)

                inlineRichText(text, font: bodyFont, accent: accent)
            }
            .padding(.leading, CGFloat(indentLevel) * 14)

        case .numbered(let number, let indentLevel, let text):
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text("\(number).")
                    .font(CurioTypography.rowTitleSemibold.monospacedDigit())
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
                NSWorkspace.shared.open(safeURL)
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

// MARK: - Automatic Rich Text Editor Card (macOS — Long Text & Inline Composer)

struct CurioMacRichTextEditorCard: View {
    let title: String
    @Binding var rawText: String
    var placeholder: String? = nil
    var isRequired: Bool = false
    var isCompactGroupItem: Bool = false
    var showsHeaderLabel: Bool = true
    var accentHex: String = "#007AFF"
    var minimumEditorHeight: CGFloat? = nil
    var maximumEditorHeight: CGFloat? = nil

    @Environment(\.colorScheme) private var colorScheme
    @State private var pendingCommand: (id: UUID, command: CurioRichTextFormatCommand)?
    @State private var isPreviewingRendered: Bool = false
    @State private var measuredHeight: CGFloat = 88

    private var resolvedPlaceholder: String {
        if let placeholder, !placeholder.isEmpty {
            return placeholder
        }
        return "Write rich text, headings, lists, or checklists…"
    }

    private var minHeight: CGFloat {
        if let minimumEditorHeight { return minimumEditorHeight }
        return isCompactGroupItem ? 72 : 96
    }

    private var maxHeight: CGFloat {
        if let maximumEditorHeight { return maximumEditorHeight }
        return isCompactGroupItem ? 180 : 260
    }

    var body: some View {
        let surfaceFill = colorScheme == .dark
            ? Color.white.opacity(0.035)
            : Color.black.opacity(0.024)
        let toolbarFill = colorScheme == .dark
            ? Color.white.opacity(0.04)
            : Color.black.opacity(0.028)

        VStack(alignment: .leading, spacing: 6) {
            if showsHeaderLabel && !isCompactGroupItem {
                HStack(spacing: 4) {
                    Text(title)
                        .font(CurioTypography.rowTitleSelected)
                        .foregroundStyle(.primary)
                    if isRequired {
                        Text("*")
                            .font(CurioTypography.sectionHeader)
                            .foregroundStyle(Color.accentColor)
                            .accessibilityHidden(true)
                    }
                    Spacer()
                }
            }

            VStack(alignment: .leading, spacing: 0) {
                formattingToolbar
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5.5)
                    .background(toolbarFill)

                Divider().opacity(0.45)

                if isPreviewingRendered && !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ScrollView(.vertical, showsIndicators: true) {
                        CurioMacRichTextFieldView(
                            markdown: rawText,
                            accentHex: accentHex,
                            compact: isCompactGroupItem,
                            onUpdateMarkdown: { updated in
                                rawText = updated
                            }
                        )
                        .padding(.horizontal, 11)
                        .padding(.vertical, 9)
                    }
                    .frame(minHeight: minHeight, maxHeight: maxHeight)
                } else {
                    ZStack(alignment: .topLeading) {
                        if rawText.isEmpty {
                            Text(resolvedPlaceholder)
                                .font(CurioTypography.rowTitle)
                                .foregroundStyle(.secondary.opacity(0.52))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 9)
                                .allowsHitTesting(false)
                        }

                        CurioMacLiveRichMarkdownTextView(
                            text: $rawText,
                            measuredHeight: $measuredHeight,
                            pendingCommand: $pendingCommand,
                            minHeight: minHeight
                        )
                        .frame(height: min(maxHeight, max(minHeight, measuredHeight)))
                    }
                }
            }
            .background(surfaceFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.085), lineWidth: 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, isCompactGroupItem || !showsHeaderLabel ? 0 : CurioFormMetrics.rowLeadingPadding)
        .padding(.trailing, isCompactGroupItem || !showsHeaderLabel ? 0 : CurioFormMetrics.rowTrailingPadding)
        .padding(.vertical, isCompactGroupItem || !showsHeaderLabel ? 2 : 10)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private var formattingToolbar: some View {
        HStack(spacing: 3) {
            toolbarIconButton(symbol: "bold", help: "Bold (⌘B)") {
                trigger(.bold)
            }
            toolbarIconButton(symbol: "italic", help: "Italic (⌘I)") {
                trigger(.italic)
            }
            toolbarIconButton(symbol: "strikethrough", help: "Strikethrough (⌘⇧X)") {
                trigger(.strikethrough)
            }
            toolbarIconButton(symbol: "chevron.left.forwardslash.chevron.right", help: "Inline Code (⌘E)") {
                trigger(.inlineCode)
            }

            Divider()
                .frame(height: 14)
                .padding(.horizontal, 3)

            ZStack {
                HStack(spacing: 2) {
                    Text("H")
                        .font(CurioTypography.badge)
                    Image(systemName: "chevron.down")
                        .font(CurioTypography.codeCaption)
                        .imageScale(.small)
                }
                .foregroundStyle(.secondary)
                .frame(width: 32, height: 22)
                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .allowsHitTesting(false)

                Menu {
                    Button("Heading 1") { trigger(.heading(1)) }
                    Button("Heading 2") { trigger(.heading(2)) }
                    Button("Heading 3") { trigger(.heading(3)) }
                } label: {
                    Image(nsImage: CurioHitTargetImage.transparent(width: 26, height: 24))
                        .frame(width: 26, height: 24)
                        .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 32, height: 24)
                .accessibilityLabel("Heading")
            }
            .frame(width: 32, height: 24)
            .fixedSize()
            .help("Heading")

            toolbarIconButton(symbol: "checkmark.circle", help: "Checklist (⌘⇧9)") {
                trigger(.checklist)
            }
            toolbarIconButton(symbol: "list.bullet", help: "Bulleted List (⌘⇧8)") {
                trigger(.bulletList)
            }
            toolbarIconButton(symbol: "list.number", help: "Numbered List (⌘⇧7)") {
                trigger(.numberedList)
            }

            if !isCompactGroupItem {
                toolbarIconButton(symbol: "text.quote", help: "Blockquote") {
                    trigger(.quote)
                }
                toolbarIconButton(symbol: "link", help: "Insert Link") {
                    trigger(.link)
                }
            }

            Spacer(minLength: 4)

            if !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button {
                    isPreviewingRendered.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isPreviewingRendered ? "pencil" : "eye")
                            .font(CurioTypography.badge)
                        if !isCompactGroupItem {
                            Text(isPreviewingRendered ? "Edit" : "Preview")
                                .font(CurioTypography.badge)
                        }
                    }
                    .foregroundStyle(isPreviewingRendered ? Color.accentColor : .secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        isPreviewingRendered ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.05),
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
                .help(isPreviewingRendered ? "Back to Live Rich Editor" : "Interactive Rich Preview")
            }
        }
    }

    private func toolbarIconButton(symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(CurioTypography.badge)
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 22)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func trigger(_ command: CurioRichTextFormatCommand) {
        if isPreviewingRendered {
            isPreviewingRendered = false
        }
        pendingCommand = (UUID(), command)
    }
}

// MARK: - Live Rich-Styled AppKit Editor (`NSTextView`)

private struct CurioMacLiveRichMarkdownTextView: NSViewRepresentable {
    @Binding var text: String
    @Binding var measuredHeight: CGFloat
    @Binding var pendingCommand: (id: UUID, command: CurioRichTextFormatCommand)?
    let minHeight: CGFloat

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder

        let tv = RichMarkdownNSTextView()
        tv.delegate = context.coordinator
        tv.coordinatorRef = context.coordinator
        tv.isRichText = true
        tv.importsGraphics = false
        tv.allowsUndo = true
        tv.drawsBackground = false
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticLinkDetectionEnabled = false
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.autoresizingMask = [.width]
        tv.textContainerInset = NSSize(width: 7, height: 8)
        tv.textContainer?.lineFragmentPadding = 4
        tv.textContainer?.widthTracksTextView = true
        tv.font = NSFont.systemFont(ofSize: 13.5, weight: .regular)
        tv.textColor = .labelColor
        tv.insertionPointColor = .controlAccentColor

        scroll.documentView = tv

        tv.string = text
        context.coordinator.applyLiveRichTypography(to: tv)
        context.coordinator.recalculateHeight(for: tv)
        return scroll
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let tv = scrollView.documentView as? RichMarkdownNSTextView else { return }

        if !context.coordinator.isMutatingFromDelegate && tv.string != text {
            let sel = tv.selectedRange()
            tv.string = text
            context.coordinator.applyLiveRichTypography(to: tv)
            let maxLen = (tv.string as NSString).length
            let clampedLoc = min(sel.location, maxLen)
            let clampedLen = min(sel.length, maxLen - clampedLoc)
            tv.setSelectedRange(NSRange(location: clampedLoc, length: clampedLen))
            context.coordinator.recalculateHeight(for: tv)
        }

        if let cmd = pendingCommand, context.coordinator.lastCommandID != cmd.id {
            context.coordinator.lastCommandID = cmd.id
            let command = cmd.command
            DispatchQueue.main.async {
                context.coordinator.executeFormatCommand(command, on: tv)
                self.pendingCommand = nil
            }
        }
    }

    final class RichMarkdownNSTextView: NSTextView {
        weak var coordinatorRef: Coordinator?

        override func paste(_ sender: Any?) {
            pasteAsPlainText(sender)
        }

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""

            if flags == .command {
                switch chars {
                case "b":
                    coordinatorRef?.executeFormatCommand(.bold, on: self)
                    return true
                case "i":
                    coordinatorRef?.executeFormatCommand(.italic, on: self)
                    return true
                case "e":
                    coordinatorRef?.executeFormatCommand(.inlineCode, on: self)
                    return true
                default:
                    break
                }
            } else if flags == [.command, .shift] {
                switch chars {
                case "x":
                    coordinatorRef?.executeFormatCommand(.strikethrough, on: self)
                    return true
                case "7", "&":
                    coordinatorRef?.executeFormatCommand(.numberedList, on: self)
                    return true
                case "8", "*":
                    coordinatorRef?.executeFormatCommand(.bulletList, on: self)
                    return true
                case "9", "(":
                    coordinatorRef?.executeFormatCommand(.checklist, on: self)
                    return true
                default:
                    break
                }
            }
            return super.performKeyEquivalent(with: event)
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: CurioMacLiveRichMarkdownTextView
        var isMutatingFromDelegate = false
        var lastCommandID: UUID?

        private static let inlineBoldRegex = try? NSRegularExpression(pattern: #"\*\*(?=\S)(.+?)(?<=\S)\*\*"#)
        private static let inlineItalicRegex = try? NSRegularExpression(pattern: #"(?<!\*)\*(?!\*)(?=\S)(.+?)(?<=\S)\*(?!\*)"#)
        private static let inlineStrikeRegex = try? NSRegularExpression(pattern: #"~~(?=\S)(.+?)(?<=\S)~~"#)
        private static let inlineCodeRegex = try? NSRegularExpression(pattern: #"`([^`\n]+)`"#)
        private static let inlineLinkRegex = try? NSRegularExpression(pattern: #"\[([^\]]+)\]\(([^)]+)\)|\[\[([^\]]+)\]\]"#)

        init(parent: CurioMacLiveRichMarkdownTextView) {
            self.parent = parent
        }

        var baseTypingAttributes: [NSAttributedString.Key: Any] {
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = 2.5
            return [
                .font: NSFont.systemFont(ofSize: 13.5, weight: .regular),
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: paragraph
            ]
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                let sel = textView.selectedRange()
                if let cont = CurioRichTextEngine.handleReturnKey(
                    in: textView.string,
                    utf16Location: sel.location,
                    utf16Length: sel.length
                ) {
                    applyEditResult(cont, to: textView)
                    return true
                }
            }
            return false
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            isMutatingFromDelegate = true
            parent.text = tv.string
            applyLiveRichTypography(to: tv)
            recalculateHeight(for: tv)
            isMutatingFromDelegate = false
        }

        func executeFormatCommand(_ command: CurioRichTextFormatCommand, on tv: NSTextView) {
            tv.window?.makeFirstResponder(tv)
            let sel = tv.selectedRange()
            let edit = CurioRichTextEngine.apply(
                command,
                to: tv.string,
                utf16Location: sel.location,
                utf16Length: sel.length
            )
            applyEditResult(edit, to: tv)
        }

        private func applyEditResult(_ edit: CurioRichTextEditResult, to tv: NSTextView) {
            let fullRange = NSRange(location: 0, length: (tv.string as NSString).length)
            if tv.shouldChangeText(in: fullRange, replacementString: edit.text) {
                isMutatingFromDelegate = true
                tv.replaceCharacters(in: fullRange, with: edit.text)
                parent.text = tv.string
                applyLiveRichTypography(to: tv)
                let maxLen = (tv.string as NSString).length
                let loc = min(max(0, edit.utf16Location), maxLen)
                let len = min(max(0, edit.utf16Length), maxLen - loc)
                tv.setSelectedRange(NSRange(location: loc, length: len))
                recalculateHeight(for: tv)
                isMutatingFromDelegate = false
            }
        }

        func recalculateHeight(for tv: NSTextView) {
            guard let lm = tv.layoutManager, let tc = tv.textContainer else { return }
            lm.ensureLayout(for: tc)
            let used = lm.usedRect(for: tc).height
            let target = max(parent.minHeight, ceil(used) + 22)
            if abs(parent.measuredHeight - target) > 2 {
                DispatchQueue.main.async {
                    self.parent.measuredHeight = target
                }
            }
        }

        func applyLiveRichTypography(to tv: NSTextView) {
            guard !tv.hasMarkedText(), let storage = tv.textStorage else { return }
            let fullNS = storage.string as NSString
            let fullRange = NSRange(location: 0, length: fullNS.length)
            let baseAttrs = baseTypingAttributes
            tv.typingAttributes = baseAttrs
            guard fullRange.length > 0 else { return }

            let baseFont = NSFont.systemFont(ofSize: 13.5, weight: .regular)
            let boldFont = NSFont.systemFont(ofSize: 13.5, weight: .semibold)
            let italicFont = NSFontManager.shared.convert(baseFont, toHaveTrait: .italicFontMask)
            let codeFont = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)
            let syntaxColor = NSColor.tertiaryLabelColor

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
                    storage.addAttributes([.font: codeFont, .foregroundColor: NSColor.secondaryLabelColor], range: lineRange)
                    index = NSMaxRange(lineRange)
                    continue
                }

                var lineBaseFont = baseFont
                if trimmed.hasPrefix("# ") {
                    lineBaseFont = NSFont.systemFont(ofSize: 17, weight: .bold)
                    storage.addAttribute(.font, value: lineBaseFont, range: lineRange)
                    mutePrefix("# ", in: line, lineRange: lineRange, storage: storage)
                } else if trimmed.hasPrefix("## ") {
                    lineBaseFont = NSFont.systemFont(ofSize: 15, weight: .semibold)
                    storage.addAttribute(.font, value: lineBaseFont, range: lineRange)
                    mutePrefix("## ", in: line, lineRange: lineRange, storage: storage)
                } else if trimmed.hasPrefix("### ") {
                    lineBaseFont = NSFont.systemFont(ofSize: 14, weight: .semibold)
                    storage.addAttribute(.font, value: lineBaseFont, range: lineRange)
                    mutePrefix("### ", in: line, lineRange: lineRange, storage: storage)
                } else if trimmed.hasPrefix("- [x] ") || trimmed.hasPrefix("- [X] ") || trimmed.hasPrefix("* [x] ") || trimmed.hasPrefix("* [X] ") {
                    storage.addAttributes(
                        [
                            .foregroundColor: NSColor.secondaryLabelColor,
                            .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                            .strikethroughColor: NSColor.tertiaryLabelColor
                        ],
                        range: lineRange
                    )
                    highlightPrefix(length: 5, in: line, lineRange: lineRange, color: .controlAccentColor, storage: storage, clearStrikethrough: true)
                } else if trimmed.hasPrefix("- [ ] ") || trimmed.hasPrefix("* [ ] ") {
                    highlightPrefix(length: 5, in: line, lineRange: lineRange, color: .secondaryLabelColor, storage: storage)
                } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                    highlightPrefix(length: 1, in: line, lineRange: lineRange, color: .controlAccentColor, storage: storage)
                } else if trimmed.hasPrefix("> ") {
                    storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: lineRange)
                    highlightPrefix(length: 1, in: line, lineRange: lineRange, color: .controlAccentColor, storage: storage)
                } else if let num = CurioRichTextEngine.matchNumberedPrefix(in: trimmed) {
                    highlightPrefix(length: num.prefix.count - 1, in: line, lineRange: lineRange, color: .controlAccentColor, storage: storage)
                }

                // Inline spans
                if let boldRegex = Self.inlineBoldRegex {
                    for match in boldRegex.matches(in: line, range: NSRange(location: 0, length: (line as NSString).length)) {
                        let abs = NSRange(location: lineRange.location + match.range.location, length: match.range.length)
                        let f = NSFont.systemFont(ofSize: lineBaseFont.pointSize, weight: .bold)
                        storage.addAttribute(.font, value: f, range: abs)
                        storage.addAttribute(.foregroundColor, value: syntaxColor, range: NSRange(location: abs.location, length: 2))
                        storage.addAttribute(.foregroundColor, value: syntaxColor, range: NSRange(location: NSMaxRange(abs) - 2, length: 2))
                    }
                }

                if let italicRegex = Self.inlineItalicRegex {
                    for match in italicRegex.matches(in: line, range: NSRange(location: 0, length: (line as NSString).length)) {
                        let abs = NSRange(location: lineRange.location + match.range.location, length: match.range.length)
                        let f = lineBaseFont.pointSize == baseFont.pointSize
                            ? italicFont
                            : NSFontManager.shared.convert(lineBaseFont, toHaveTrait: .italicFontMask)
                        storage.addAttribute(.font, value: f, range: abs)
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
                                .foregroundColor: NSColor.secondaryLabelColor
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
                                .backgroundColor: NSColor.labelColor.withAlphaComponent(0.06)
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
                                .foregroundColor: NSColor.controlAccentColor,
                                .font: boldFont
                            ],
                            range: abs
                        )
                    }
                }

                index = NSMaxRange(lineRange)
            }

            storage.endEditing()
        }

        private func mutePrefix(_ prefix: String, in line: String, lineRange: NSRange, storage: NSTextStorage) {
            let r = (line as NSString).range(of: prefix)
            if r.location != NSNotFound {
                storage.addAttribute(
                    .foregroundColor,
                    value: NSColor.tertiaryLabelColor,
                    range: NSRange(location: lineRange.location + r.location, length: r.length)
                )
            }
        }

        private func highlightPrefix(
            length: Int,
            in line: String,
            lineRange: NSRange,
            color: NSColor,
            storage: NSTextStorage,
            clearStrikethrough: Bool = false
        ) {
            let leading = line.prefix { $0 == " " || $0 == "\t" }.count
            guard leading + length <= (line as NSString).length else { return }
            let r = NSRange(location: lineRange.location + leading, length: length)
            var attrs: [NSAttributedString.Key: Any] = [
                .foregroundColor: color,
                .font: NSFont.monospacedSystemFont(ofSize: 12.5, weight: .semibold)
            ]
            if clearStrikethrough {
                attrs[.strikethroughStyle] = 0
            }
            storage.addAttributes(attrs, range: r)
        }
    }
}
