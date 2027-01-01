import CurioCore
import SwiftUI
import UIKit

// MARK: - 1. iOS / iPadOS Craft / Notion Block-Based Note Canvas (`MobileCraftBlockCanvasView`)

struct MobileCraftBlockCanvasView: View {
    @Bindable var store: MobileWorkspaceStore
    let note: DocumentRecord
    @Binding var blocks: [CurioCraftNoteBlock]
    @Binding var activeBlockID: UUID?
    @Binding var pendingAction: (id: UUID, action: MobileNoteEditorAction)?
    let externalFocusTrigger: Int
    let onBlocksChanged: () -> Void
    let onPersistNow: () -> Void
    let onOpenDocument: (UUID) -> Void
    let onOpenCollection: (UUID) -> Void
    let onOpenInlineLink: (CurioNoteInlineLinkTarget, String) -> Void
    let onRequestDocPicker: (MobileNoteDocumentInsertMode) -> Void
    let onRequestEmbedCollectionView: () -> Void
    let onRequestPromoteBlock: (CurioNoteSelectionAnalysis) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var focusedFieldID: UUID?

    @State private var copiedCodeBlockID: UUID?
    @State private var slashMenuBlockID: UUID?
    @State private var slashSelectedIndex: Int = 0
    @State private var manualSlashMenuBlockID: UUID?

    private var isSingleEmptyNote: Bool {
        blocks.count == 1
            && blocks[0].primaryEditableText.isEmpty
            && ({ if case .paragraph = blocks[0].kind { return true } else { return false } })()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(blocks) { block in
                mobileBlockRow(block)
            }

            HStack(spacing: 10) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    appendOrFocusTrailingBlock(openSlashMenu: true)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus")
                            .font(.caption.weight(.semibold))
                        Text("Add Block")
                            .font(.footnote.weight(.medium))
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                    )
                }
                .buttonStyle(.plain)

                Text("Type '/' for commands")
                    .font(.caption)
                    .foregroundStyle(.tertiary)

                Spacer()
            }
            .padding(.top, 8)
        }
        .onChange(of: focusedFieldID) { _, nextID in
            if let nextID {
                activeBlockID = nextID
            }
            if manualSlashMenuBlockID != nil && manualSlashMenuBlockID != nextID {
                manualSlashMenuBlockID = nil
            }
        }
        .onChange(of: externalFocusTrigger) { _, _ in
            let target = activeBlockID ?? blocks.first(where: \.isTextBearing)?.id
            if let target {
                focusedFieldID = target
            }
        }
        .onChange(of: pendingAction?.id) { _, nextID in
            guard nextID != nil, let req = pendingAction else { return }
            applyMobileToolbarAction(req.action)
            pendingAction = nil
        }
    }

    // MARK: - Block Row + Touch-Friendly Handle Menu + Slash Palette

    @ViewBuilder
    private func mobileBlockRow(_ block: CurioCraftNoteBlock) -> some View {
        let isFocused = focusedFieldID == block.id
        let slashMatch = activeSlashMatch(for: block)

        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 6) {
                blockContentBody(for: block, slashMatch: slashMatch)
                    .padding(.leading, CGFloat(block.supportsIndentation ? block.indentLevel : 0) * 18)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if isFocused || !block.isTextBearing {
                    Menu {
                        blockActionsMenuContent(for: block)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.subheadline)
                            .foregroundStyle(.tertiary)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("\(block.blockTypeLabel) block options")
                }
            }
            .contextMenu {
                blockActionsMenuContent(for: block)
            }

            if let match = slashMatch {
                MobileCraftSlashMenuCard(
                    query: match.query,
                    commands: match.commands,
                    selectedIndex: min(max(0, slashSelectedIndex), max(0, match.commands.count - 1)),
                    onSelect: { cmd in
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        executeSlashCommand(cmd, onBlockID: block.id)
                    },
                    onDismiss: {
                        manualSlashMenuBlockID = nil
                        slashMenuBlockID = nil
                    }
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    // MARK: - Typed Block Content Renderers (Dynamic Type Semantic Fonts Only)

    @ViewBuilder
    private func blockContentBody(
        for block: CurioCraftNoteBlock,
        slashMatch: CurioCraftSlashQueryMatch?
    ) -> some View {
        switch block.kind {
        case .paragraph(let text):
            VStack(alignment: .leading, spacing: 5) {
                flowTextInput(
                    block: block,
                    text: text,
                    placeholder: isSingleEmptyNote ? "Write anything, or type '/' for blocks…" : (focusedFieldID == block.id ? "Type '/' for commands…" : ""),
                    font: .body,
                    slashMatch: slashMatch
                )
                inlineLinkChipsRow(for: text)
            }

        case .heading(let level, let text):
            let headingFont: Font = {
                switch level {
                case 1: return .title2.weight(.bold)
                case 2: return .title3.weight(.semibold)
                default: return .headline
                }
            }()
            VStack(alignment: .leading, spacing: 4) {
                flowTextInput(
                    block: block,
                    text: text,
                    placeholder: "Heading \(level)",
                    font: headingFont,
                    slashMatch: slashMatch
                )
                inlineLinkChipsRow(for: text)
            }
            .padding(.top, level == 1 ? 6 : 3)

        case .bulletItem(let text):
            HStack(alignment: .top, spacing: 9) {
                Circle()
                    .fill(Color.secondary.opacity(0.82))
                    .frame(width: 6, height: 6)
                    .padding(.top, 9)

                VStack(alignment: .leading, spacing: 4) {
                    flowTextInput(
                        block: block,
                        text: text,
                        placeholder: "List item",
                        font: .body,
                        slashMatch: slashMatch
                    )
                    inlineLinkChipsRow(for: text)
                }
            }

        case .numberedItem(let number, let text):
            HStack(alignment: .top, spacing: 7) {
                Text("\(number).")
                    .font(.callout.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 22, alignment: .trailing)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 4) {
                    flowTextInput(
                        block: block,
                        text: text,
                        placeholder: "List item",
                        font: .body,
                        slashMatch: slashMatch
                    )
                    inlineLinkChipsRow(for: text)
                }
            }

        case .checklistItem(let isChecked, let text):
            HStack(alignment: .top, spacing: 9) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    updateBlock(block.id) { b in
                        b.kind = .checklistItem(isChecked: !isChecked, text: text)
                    }
                } label: {
                    Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                        .font(.body.weight(.medium))
                        .foregroundStyle(isChecked ? Color.accentColor : .secondary)
                        .padding(.top, 2)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isChecked ? "Completed to-do" : "Incomplete to-do")

                VStack(alignment: .leading, spacing: 4) {
                    flowTextInput(
                        block: block,
                        text: text,
                        placeholder: "To-do",
                        font: .body,
                        foregroundColor: isChecked ? .secondary : .primary,
                        strikethrough: isChecked,
                        slashMatch: slashMatch
                    )
                    inlineLinkChipsRow(for: text)
                }
            }

        case .toggleBlock(let title, let detailBody, let isExpanded):
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: 6) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.snappy(duration: 0.18)) {
                            updateBlock(block.id) { b in
                                b.kind = .toggleBlock(title: title, body: detailBody, isExpanded: !isExpanded)
                            }
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)

                    flowTextInput(
                        block: block,
                        text: title,
                        placeholder: "Toggle heading…",
                        font: .body.weight(.semibold),
                        slashMatch: slashMatch
                    )
                }

                if isExpanded {
                    HStack(alignment: .top, spacing: 10) {
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.18 : 0.11))
                            .frame(width: 2)
                            .padding(.leading, 11)

                        TextField(
                            "Add collapsible details…",
                            text: Binding(
                                get: {
                                    if let cur = blocks.first(where: { $0.id == block.id }),
                                       case .toggleBlock(_, let b, _) = cur.kind { return b }
                                    return detailBody
                                },
                                set: { next in
                                    updateBlock(block.id) { b in
                                        if case .toggleBlock(let t, _, let exp) = b.kind {
                                            b.kind = .toggleBlock(title: t, body: next, isExpanded: exp)
                                        }
                                    }
                                }
                            ),
                            axis: .vertical
                        )
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.055 : 0.03))
            )

        case .calloutBlock(let tone, let calloutBody):
            let tint = Color(hex: tone.accentHex)
            HStack(alignment: .top, spacing: 10) {
                Menu {
                    ForEach(CurioCraftCalloutTone.allCases) { option in
                        Button {
                            updateBlock(block.id) { b in
                                if case .calloutBlock(_, let currentBody) = b.kind {
                                    b.kind = .calloutBlock(tone: option, body: currentBody)
                                }
                            }
                        } label: {
                            Label(option.displayName, systemImage: option.symbolName)
                        }
                    }
                } label: {
                    Image(systemName: tone.symbolName)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(tint)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(tint.opacity(0.15)))
                }

                VStack(alignment: .leading, spacing: 5) {
                    TextField(
                        "\(tone.displayName) callout…",
                        text: Binding(
                            get: {
                                if let cur = blocks.first(where: { $0.id == block.id }),
                                   case .calloutBlock(_, let b) = cur.kind { return b }
                                return calloutBody
                            },
                            set: { next in
                                updateBlock(block.id) { b in
                                    if case .calloutBlock(let curTone, _) = b.kind {
                                        b.kind = .calloutBlock(tone: curTone, body: next)
                                    }
                                }
                            }
                        ),
                        axis: .vertical
                    )
                    .font(.callout)
                    .focused($focusedFieldID, equals: block.id)

                    inlineLinkChipsRow(for: calloutBody)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(tint.opacity(colorScheme == .dark ? 0.13 : 0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(tint.opacity(colorScheme == .dark ? 0.28 : 0.18), lineWidth: 1)
            )

        case .quoteBlock(let quoteText):
            HStack(alignment: .top, spacing: 12) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Color.accentColor.opacity(0.68))
                    .frame(width: 3.5)

                VStack(alignment: .leading, spacing: 5) {
                    TextField(
                        "Quote…",
                        text: Binding(
                            get: {
                                if let cur = blocks.first(where: { $0.id == block.id }),
                                   case .quoteBlock(let q) = cur.kind { return q }
                                return quoteText
                            },
                            set: { next in
                                updateBlock(block.id) { b in
                                    b.kind = .quoteBlock(next)
                                }
                            }
                        ),
                        axis: .vertical
                    )
                    .font(.body)
                    .italic()
                    .foregroundStyle(.primary.opacity(0.88))
                    .focused($focusedFieldID, equals: block.id)

                    inlineLinkChipsRow(for: quoteText)
                }
                .padding(.vertical, 3)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.055 : 0.03))
            )

        case .codeBlock(let lang, let codeText):
            mobileCodeBlockCard(block: block, language: lang, code: codeText)

        case .divider(let isThick):
            RoundedRectangle(cornerRadius: isThick ? 1.5 : 0.5, style: .continuous)
                .fill(Color.primary.opacity(isThick ? 0.24 : 0.14))
                .frame(height: isThick ? 2.5 : 1)
                .padding(.vertical, 10)

        case .barcode(let sym, let payload, let displayMode):
            CurioNoteEmbeddedBarcodeCard(
                payload: payload,
                symbology: sym,
                displayMode: displayMode,
                onSelectDisplayMode: { nextMode in
                    updateBlock(block.id) { b in
                        b.kind = .barcode(symbology: sym, payload: payload, displayMode: nextMode)
                    }
                },
                onOpenInStudio: {
                    store.openBarcodeStudio(
                        tab: .generate,
                        payload: payload,
                        symbology: sym,
                        targetLabel: "Note"
                    ) { nextCode, nextSym in
                        let resolved = nextSym == .auto ? BarcodeEngine.inferSymbology(for: nextCode) : nextSym
                        updateBlock(block.id) { b in
                            b.kind = .barcode(symbology: resolved, payload: nextCode, displayMode: displayMode)
                        }
                    }
                },
                onRemove: {
                    applyMutation(CurioCraftBlockEditorEngine.deleteBlock(id: block.id, in: blocks))
                }
            )

        case .documentCard(let cardRef):
            MobileNoteDocumentPreviewCardView(
                store: store,
                cardRef: cardRef,
                onOpenDocument: { targetID in
                    onPersistNow()
                    onOpenDocument(targetID)
                },
                onOpenCollection: { collectionID in
                    onPersistNow()
                    onOpenCollection(collectionID)
                },
                onConvertToInlineLink: {
                    convertCardBlockToInlineParagraph(blockID: block.id, cardRef: cardRef)
                },
                onRemoveCard: {
                    applyMutation(CurioCraftBlockEditorEngine.deleteBlock(id: block.id, in: blocks))
                }
            )

        case .collectionView(let viewRef):
            MobileNoteEmbeddedCollectionViewBlock(
                store: store,
                viewRef: viewRef,
                onUpdateRef: { updatedRef in
                    updateBlock(block.id) { b in
                        b.kind = .collectionView(updatedRef)
                    }
                },
                onOpenDocument: { targetID in
                    onPersistNow()
                    onOpenDocument(targetID)
                },
                onOpenCollection: { collectionID in
                    onPersistNow()
                    onOpenCollection(collectionID)
                },
                onRemoveBlock: {
                    applyMutation(CurioCraftBlockEditorEngine.deleteBlock(id: block.id, in: blocks))
                }
            )
        }
    }

    // MARK: - Flow Input (Supports Both Touch Return & iPad Hardware Keyboard Shortcuts)

    private func flowTextInput(
        block: CurioCraftNoteBlock,
        text: String,
        placeholder: String,
        font: Font,
        foregroundColor: Color = .primary,
        strikethrough: Bool = false,
        slashMatch: CurioCraftSlashQueryMatch?
    ) -> some View {
        let showFormattedPreview = focusedFieldID != block.id
            && !text.isEmpty
            && hasInlineRichSyntax(text)

        return ZStack(alignment: .topLeading) {
            TextField(
                placeholder,
                text: Binding(
                    get: {
                        blocks.first(where: { $0.id == block.id })?.primaryEditableText ?? text
                    },
                    set: { updated in
                        handleFlowTextEdited(blockID: block.id, previousText: text, updatedText: updated)
                    }
                ),
                axis: .vertical
            )
            .font(font)
            .foregroundStyle(foregroundColor)
            .strikethrough(strikethrough, color: .secondary)
            .focused($focusedFieldID, equals: block.id)
            .opacity(showFormattedPreview ? 0.001 : 1.0)
            .allowsHitTesting(!showFormattedPreview)
            .onKeyPress(.upArrow) {
                if let match = slashMatch, !match.commands.isEmpty {
                    slashSelectedIndex = max(0, slashSelectedIndex - 1)
                    return .handled
                }
                return .ignored
            }
            .onKeyPress(.downArrow) {
                if let match = slashMatch, !match.commands.isEmpty {
                    slashSelectedIndex = min(match.commands.count - 1, slashSelectedIndex + 1)
                    return .handled
                }
                return .ignored
            }
            .onKeyPress(.escape) {
                if slashMatch != nil {
                    manualSlashMenuBlockID = nil
                    slashMenuBlockID = nil
                    return .handled
                }
                return .ignored
            }
            .onKeyPress(keys: [.return], phases: .down) { press in
                if press.modifiers.contains(.shift) {
                    return .ignored
                }
                if let match = slashMatch, !match.commands.isEmpty {
                    let safeIdx = min(max(0, slashSelectedIndex), match.commands.count - 1)
                    executeSlashCommand(match.commands[safeIdx], onBlockID: block.id)
                    return .handled
                }
                applyMutation(CurioCraftBlockEditorEngine.handleReturn(onBlockID: block.id, in: blocks))
                return .handled
            }
            .onKeyPress(keys: [.tab], phases: .down) { press in
                guard block.supportsIndentation else { return .ignored }
                let delta = press.modifiers.contains(.shift) ? -1 : 1
                applyMutation(CurioCraftBlockEditorEngine.indentBlock(id: block.id, delta: delta, in: blocks))
                return .handled
            }
            .onKeyPress(.delete) {
                let latestText = blocks.first(where: { $0.id == block.id })?.primaryEditableText ?? text
                if latestText.isEmpty {
                    applyMutation(CurioCraftBlockEditorEngine.handleBackspaceOnEmptyOrStart(onBlockID: block.id, in: blocks))
                    return .handled
                }
                return .ignored
            }

            if showFormattedPreview {
                Text(CurioRichTextEngine.inlineAttributedString(from: displayCleanWikiLinks(in: text)))
                    .font(font)
                    .foregroundStyle(foregroundColor)
                    .strikethrough(strikethrough, color: .secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        activeBlockID = block.id
                        focusedFieldID = block.id
                    }
            }
        }
    }

    private func mobileCodeBlockCard(block: CurioCraftNoteBlock, language: String, code: String) -> some View {
        let isCopied = copiedCodeBlockID == block.id
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Menu {
                    ForEach(CurioCraftBlockEditorEngine.commonCodeLanguages, id: \.self) { langOpt in
                        Button(langOpt.isEmpty ? "Plain Text" : langOpt.uppercased()) {
                            updateBlock(block.id) { b in
                                if case .codeBlock(_, let curCode) = b.kind {
                                    b.kind = .codeBlock(language: langOpt, code: curCode)
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(language.isEmpty ? "CODE" : language.uppercased())
                            .font(.caption.monospaced().weight(.semibold))
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption2)
                    }
                    .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    UIPasteboard.general.string = code
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                        copiedCodeBlockID = block.id
                    }
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 1_200_000_000)
                        if copiedCodeBlockID == block.id {
                            withAnimation(.easeOut(duration: 0.2)) { copiedCodeBlockID = nil }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                            .font(.caption2.weight(.semibold))
                        Text(isCopied ? "Copied" : "Copy")
                            .font(.caption.weight(.medium))
                    }
                    .foregroundStyle(isCopied ? Color.green : .secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(Color.primary.opacity(colorScheme == .dark ? 0.05 : 0.03))

            Divider()

            TextField(
                "// Enter code…",
                text: Binding(
                    get: {
                        if let cur = blocks.first(where: { $0.id == block.id }),
                           case .codeBlock(_, let c) = cur.kind { return c }
                        return code
                    },
                    set: { next in
                        updateBlock(block.id) { b in
                            if case .codeBlock(let curLang, _) = b.kind {
                                b.kind = .codeBlock(language: curLang, code: next)
                            }
                        }
                    }
                ),
                axis: .vertical
            )
            .font(.system(.footnote, design: .monospaced))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($focusedFieldID, equals: block.id)
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
        }
        .background(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.048), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.095), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Inline Link Chips (`SEC-06` & `SEC-25`)

    @ViewBuilder
    private func inlineLinkChipsRow(for text: String) -> some View {
        let mentions = store.coreStore.resolveNoteMentions(in: text).filter {
            !$0.displayTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let externalLinks = extractSafeMarkdownWebLinks(in: text)

        if !mentions.isEmpty || !externalLinks.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(mentions) { mention in
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            if let docID = mention.resolvedDocumentID {
                                onPersistNow()
                                onOpenDocument(docID)
                            } else {
                                onOpenInlineLink(.document(qualifier: mention.rawToken), mention.displayTitle)
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "doc.text.fill")
                                    .font(.caption2)
                                Text(mention.displayTitle)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                                Image(systemName: "arrow.up.forward")
                                    .font(.caption2)
                            }
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 9)
                            .frame(height: 24)
                            .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                        }
                        .buttonStyle(.plain)
                    }

                    ForEach(externalLinks, id: \.url.absoluteString) { link in
                        Button {
                            guard !CurioPrivacyPolicy.shared.isOfflineModeEnabled else { return }
                            onOpenInlineLink(.externalURL(link.url.absoluteString), link.label)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "globe")
                                    .font(.caption2)
                                Text(link.label)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                                Image(systemName: "arrow.up.right")
                                    .font(.caption2)
                            }
                            .foregroundStyle(CurioPrivacyPolicy.shared.isOfflineModeEnabled ? Color.secondary : Color.accentColor)
                            .padding(.horizontal, 9)
                            .frame(height: 24)
                            .background(Capsule().fill(Color.primary.opacity(0.06)))
                        }
                        .buttonStyle(.plain)
                        .disabled(CurioPrivacyPolicy.shared.isOfflineModeEnabled)
                    }
                }
            }
        }
    }

    // MARK: - Block Context Menu & Toolbar Action Bridge

    @ViewBuilder
    private func blockActionsMenuContent(for block: CurioCraftNoteBlock) -> some View {
        if block.isTextBearing {
            Menu("Turn Into") {
                ForEach([
                    CurioCraftSlashCommandID.paragraph,
                    .heading1, .heading2, .heading3,
                    .checklist, .bulletList, .numberedList,
                    .toggle, .calloutInfo, .calloutTip, .calloutWarning,
                    .quote, .codeBlock
                ]) { cmd in
                    Button {
                        applyMutation(CurioCraftBlockEditorEngine.turnBlock(id: block.id, into: cmd, in: blocks))
                    } label: {
                        Label(cmd.title, systemImage: cmd.symbolName)
                    }
                }
            }
        }

        if block.supportsIndentation {
            Divider()
            Button {
                applyMutation(CurioCraftBlockEditorEngine.indentBlock(id: block.id, delta: 1, in: blocks))
            } label: {
                Label("Indent", systemImage: "increase.indent")
            }
            .disabled(block.indentLevel >= 4)

            Button {
                applyMutation(CurioCraftBlockEditorEngine.indentBlock(id: block.id, delta: -1, in: blocks))
            } label: {
                Label("Outdent", systemImage: "decrease.indent")
            }
            .disabled(block.indentLevel == 0)
        }

        Divider()

        Button {
            applyMutation(CurioCraftBlockEditorEngine.moveBlock(id: block.id, offset: -1, in: blocks))
        } label: {
            Label("Move Up", systemImage: "arrow.up")
        }
        .disabled(blocks.first?.id == block.id)

        Button {
            applyMutation(CurioCraftBlockEditorEngine.moveBlock(id: block.id, offset: 1, in: blocks))
        } label: {
            Label("Move Down", systemImage: "arrow.down")
        }
        .disabled(blocks.last?.id == block.id)

        Button {
            applyMutation(CurioCraftBlockEditorEngine.duplicateBlock(id: block.id, in: blocks))
        } label: {
            Label("Duplicate Block", systemImage: "plus.square.on.square")
        }

        if block.isTextBearing && !block.primaryEditableText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            Button {
                promoteSingleBlockToDocument(block)
            } label: {
                Label("Turn into Collection Item…", systemImage: "sparkles.rectangle.stack")
            }
        }

        Button {
            UIPasteboard.general.string = CurioCraftBlockEditorEngine.serialize([block])
        } label: {
            Label("Copy Block Markdown", systemImage: "doc.on.doc")
        }

        Divider()

        Button(role: .destructive) {
            applyMutation(CurioCraftBlockEditorEngine.deleteBlock(id: block.id, in: blocks))
        } label: {
            Label("Delete Block", systemImage: "trash")
        }
    }

    private func applyMobileToolbarAction(_ action: MobileNoteEditorAction) {
        let resolvedID: UUID = {
            if let cur = focusedFieldID ?? activeBlockID, blocks.contains(where: { $0.id == cur }) { return cur }
            if let lastFlow = blocks.last(where: \.isTextBearing) { return lastFlow.id }
            let fresh = CurioCraftNoteBlock(kind: .paragraph(""))
            blocks.append(fresh)
            return fresh.id
        }()

        switch action {
        case .toggleChecklist:
            if let idx = blocks.firstIndex(where: { $0.id == resolvedID }) {
                if case .checklistItem(let checked, let t) = blocks[idx].kind {
                    blocks[idx].kind = .checklistItem(isChecked: !checked, text: t)
                    onBlocksChanged()
                } else {
                    applyMutation(CurioCraftBlockEditorEngine.turnBlock(id: resolvedID, into: .checklist, in: blocks))
                }
            }

        case .applyLinePrefix(let prefix):
            let cmd: CurioCraftSlashCommandID = {
                switch prefix {
                case "# ": return .heading1
                case "## ": return .heading2
                case "### ": return .heading3
                case ">> ": return .toggle
                case "! ": return .calloutInfo
                case "1. ": return .numberedList
                case "• ", "- ", "* ": return .bulletList
                default: return .paragraph
                }
            }()
            applyMutation(CurioCraftBlockEditorEngine.turnBlock(id: resolvedID, into: cmd, in: blocks))

        case .wrapSelection(let prefix, let suffix, let placeholder):
            updateBlock(resolvedID) { b in
                let cur = b.primaryEditableText
                let next = cur.isEmpty ? "\(prefix)\(placeholder)\(suffix)" : "\(cur) \(prefix)\(placeholder)\(suffix)"
                b = CurioCraftBlockEditorEngine.replacingPrimaryText(of: b, with: next)
            }
            focusedFieldID = resolvedID

        case .insertInlineText(let snippet):
            updateBlock(resolvedID) { b in
                let cur = b.primaryEditableText
                let next = cur.isEmpty ? snippet : "\(cur) \(snippet)"
                b = CurioCraftBlockEditorEngine.replacingPrimaryText(of: b, with: next)
            }
            focusedFieldID = resolvedID

        case .insertInlineLink(let displayTitle, let target):
            let token: String = {
                switch target {
                case .document(let qual):
                    if let qual, !qual.isEmpty {
                        return displayTitle.isEmpty ? "[[doc:\(qual)]]" : "[[\(displayTitle)|\(qual)]]"
                    }
                    return "[[\(displayTitle)]]"
                case .externalURL(let rawURL):
                    return "[\(displayTitle)](\(rawURL))"
                }
            }()
            updateBlock(resolvedID) { b in
                let cur = b.primaryEditableText
                let next = cur.isEmpty ? token : "\(cur) \(token)"
                b = CurioCraftBlockEditorEngine.replacingPrimaryText(of: b, with: next)
            }
            focusedFieldID = resolvedID

        case .insertBlock(let legacyKind):
            let craftKind = CurioCraftBlockEditorEngine.fromLegacyCanvasBlockKind(legacyKind)
            applyMutation(CurioCraftBlockEditorEngine.insertBlock(craftKind, after: resolvedID, in: blocks))

        case .promoteSelectionToDocument:
            if let blk = blocks.first(where: { $0.id == resolvedID }) {
                promoteSingleBlockToDocument(blk)
            }
        }
    }

    private func activeSlashMatch(for block: CurioCraftNoteBlock) -> CurioCraftSlashQueryMatch? {
        guard block.isSingleLineFlowBlock else { return nil }
        if manualSlashMenuBlockID == block.id {
            return CurioCraftSlashQueryMatch(
                query: "",
                commands: CurioCraftSlashCommandID.allCases,
                textRemovingSlashToken: block.primaryEditableText
            )
        }
        guard focusedFieldID == block.id else { return nil }
        return CurioCraftBlockEditorEngine.detectSlashQuery(in: block.primaryEditableText)
    }

    private func handleFlowTextEdited(blockID: UUID, previousText: String, updatedText: String) {
        if manualSlashMenuBlockID == blockID {
            manualSlashMenuBlockID = nil
        }

        // Software touch keyboard `Return` at end of single-line flow block
        if updatedText.hasSuffix("\n") && String(updatedText.dropLast()) == previousText {
            if let match = CurioCraftBlockEditorEngine.detectSlashQuery(in: previousText),
               !match.commands.isEmpty {
                let safeIdx = min(max(0, slashSelectedIndex), match.commands.count - 1)
                executeSlashCommand(match.commands[safeIdx], onBlockID: blockID)
                return
            }
            applyMutation(CurioCraftBlockEditorEngine.handleReturn(onBlockID: blockID, in: blocks))
            return
        }

        if let triggered = CurioCraftBlockEditorEngine.applyLiveMarkdownTriggerIfNeeded(
            blockID: blockID,
            updatedText: updatedText,
            in: blocks
        ) {
            applyMutation(triggered)
            return
        }

        if let idx = blocks.firstIndex(where: { $0.id == blockID }) {
            blocks[idx] = CurioCraftBlockEditorEngine.replacingPrimaryText(of: blocks[idx], with: updatedText)
            if CurioCraftBlockEditorEngine.detectSlashQuery(in: updatedText) != nil {
                if slashMenuBlockID != blockID {
                    slashMenuBlockID = blockID
                    slashSelectedIndex = 0
                }
            } else if slashMenuBlockID == blockID {
                slashMenuBlockID = nil
            }
            onBlocksChanged()
        }
    }

    private func executeSlashCommand(_ command: CurioCraftSlashCommandID, onBlockID blockID: UUID) {
        manualSlashMenuBlockID = nil
        slashMenuBlockID = nil
        slashSelectedIndex = 0

        let mutated = CurioCraftBlockEditorEngine.applySlashCommand(command, toBlockID: blockID, in: blocks)
        applyMutation(mutated)

        if command.requiresExternalPicker {
            activeBlockID = mutated.focusBlockID ?? blockID
            switch command {
            case .documentCard:
                onRequestDocPicker(.previewCard)
            case .inlineDocumentLink:
                onRequestDocPicker(.inlineLink)
            case .collectionView:
                onRequestEmbedCollectionView()
            case .barcode:
                store.openBarcodeStudio(tab: .generate, targetLabel: "Note") { nextCode, nextSym in
                    let resolved = nextSym == .auto ? BarcodeEngine.inferSymbology(for: nextCode) : nextSym
                    applyMutation(
                        CurioCraftBlockEditorEngine.insertBlock(
                            .barcode(symbology: resolved, payload: nextCode, displayMode: .imageOnly),
                            after: activeBlockID,
                            in: blocks
                        )
                    )
                }
            default:
                break
            }
        }
    }

    private func appendOrFocusTrailingBlock(openSlashMenu: Bool) {
        if let last = blocks.last, case .paragraph(let t) = last.kind, t.isEmpty {
            activeBlockID = last.id
            focusedFieldID = last.id
            if openSlashMenu {
                manualSlashMenuBlockID = last.id
                slashSelectedIndex = 0
            }
            return
        }
        let fresh = CurioCraftNoteBlock(kind: .paragraph(""))
        blocks.append(fresh)
        onBlocksChanged()
        activeBlockID = fresh.id
        focusedFieldID = fresh.id
        if openSlashMenu {
            manualSlashMenuBlockID = fresh.id
            slashSelectedIndex = 0
        }
    }

    private func convertCardBlockToInlineParagraph(blockID: UUID, cardRef: CurioNoteDocumentCardRef) {
        let latestNote = store.documentsByID[note.id] ?? note
        let inlineToken: String = {
            if case .resolved(let docID, _, _, _, _, _, _, _, _, _, _) = store.coreStore.resolveNoteDocumentCardPreview(cardRef),
               let doc = store.documentsByID[docID] {
                return store.coreStore.makeDocumentCardRef(
                    for: doc,
                    inNoteContainerID: latestNote.collectionID
                ).serializedInlineWikiLinkToken
            }
            return cardRef.serializedInlineWikiLinkToken
        }()
        updateBlock(blockID) { b in
            b.kind = .paragraph(inlineToken)
        }
    }

    private func promoteSingleBlockToDocument(_ block: CurioCraftNoteBlock) {
        let md = CurioCraftBlockEditorEngine.serialize([block])
        let slice = CurioNoteSelectionSlice(
            paragraphBlockID: block.id,
            beforeMarkdown: "",
            selectedPlainText: block.primaryEditableText,
            selectedMarkdown: md,
            afterMarkdown: ""
        )
        if let analysis = CurioNoteSelectionPromotionEngine.analyze(slice) {
            onRequestPromoteBlock(analysis)
        }
    }

    private func updateBlock(_ id: UUID, mutate: (inout CurioCraftNoteBlock) -> Void) {
        guard let idx = blocks.firstIndex(where: { $0.id == id }) else { return }
        mutate(&blocks[idx])
        CurioCraftBlockEditorEngine.renumberLists(&blocks)
        onBlocksChanged()
    }

    private func applyMutation(_ result: CurioCraftBlockMutationResult) {
        blocks = result.blocks
        onBlocksChanged()
        if let focusID = result.focusBlockID {
            activeBlockID = focusID
            Task { @MainActor in
                focusedFieldID = focusID
            }
        }
    }

    private func hasInlineRichSyntax(_ text: String) -> Bool {
        text.contains("**")
            || text.contains("`")
            || text.contains("~~")
            || text.contains("[[")
            || (text.contains("[") && text.contains("]("))
    }

    private func displayCleanWikiLinks(in raw: String) -> String {
        guard raw.contains("[[") else { return raw }
        var out = raw
        let mentions = store.coreStore.resolveNoteMentions(in: raw)
        for m in mentions {
            let label = m.displayTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            let replacement = label.isEmpty ? "**Linked Item**" : "**\(label)**"
            out = out.replacingOccurrences(of: m.rawToken, with: replacement)
        }
        return out
    }

    private func extractSafeMarkdownWebLinks(in text: String) -> [(label: String, url: URL)] {
        guard text.contains("](") else { return [] }
        guard let regex = try? NSRegularExpression(pattern: #"\[([^\]]+)\]\(([^)]+)\)"#) else { return [] }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        var results: [(String, URL)] = []
        for match in matches where match.numberOfRanges == 3 {
            let label = ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            let rawURL = ns.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !label.isEmpty, let safeURL = FieldValue.safeClickableURL(from: rawURL) {
                results.append((label, safeURL))
            }
        }
        return results
    }
}

// MARK: - 2. iOS / iPadOS Slash `/` Command Palette Card (`MobileCraftSlashMenuCard`)

private struct MobileCraftSlashMenuCard: View {
    let query: String
    let commands: [CurioCraftSlashCommandID]
    let selectedIndex: Int
    let onSelect: (CurioCraftSlashCommandID) -> Void
    let onDismiss: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "slash.circle.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                Text(query.isEmpty ? "Insert or Turn Into Block" : "Matching \"/\(query)\"")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.03))

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(CurioCraftSlashSection.allCases) { section in
                        let sectionItems = commands.filter { $0.section == section }
                        if !sectionItems.isEmpty {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(section.rawValue.uppercased())
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                                    .padding(.horizontal, 10)
                                    .padding(.top, 4)

                                ForEach(sectionItems) { cmd in
                                    let flatIndex = commands.firstIndex(of: cmd) ?? 0
                                    let isSelected = flatIndex == selectedIndex

                                    Button {
                                        onSelect(cmd)
                                    } label: {
                                        HStack(spacing: 10) {
                                            Image(systemName: cmd.symbolName)
                                                .font(.subheadline.weight(.medium))
                                                .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                                                .frame(width: 30, height: 30)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                        .fill(isSelected ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.05))
                                                )

                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(cmd.title)
                                                    .font(.subheadline.weight(.medium))
                                                    .foregroundStyle(.primary)
                                                Text(cmd.subtitle)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }

                                            Spacer()

                                            Text(cmd.shortcutHint)
                                                .font(.caption2.monospaced())
                                                .foregroundStyle(.tertiary)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 3)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                        .fill(Color.primary.opacity(0.05))
                                                )
                                        }
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 6)
                                        .background(
                                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                .fill(isSelected ? Color.accentColor.opacity(0.12) : Color.clear)
                                        )
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .padding(6)
            }
            .frame(maxHeight: 250)
        }
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.18 : 0.1), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.30 : 0.10), radius: 12, y: 4)
    }
}
