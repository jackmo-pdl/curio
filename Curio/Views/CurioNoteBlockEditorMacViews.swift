import AppKit
import CurioCore
import SwiftUI

// MARK: - 1. macOS Craft / Notion Block-Based Note Canvas (`CurioMacCraftBlockCanvasView`)

struct CurioMacCraftBlockCanvasView: View {
    static let leadingGutterWidth: CGFloat = 36
    static let leadingGutterSpacing: CGFloat = 6
    static let contentLeadingOffset: CGFloat = leadingGutterWidth + leadingGutterSpacing

    @Bindable var store: WorkspaceStore
    let note: DocumentRecord
    @Binding var blocks: [CurioCraftNoteBlock]
    @Binding var activeBlockID: UUID?
    @Binding var pendingToolbarAction: (id: UUID, action: MacNoteEditorToolbarAction)?
    let externalFocusTrigger: Int
    let onBlocksChanged: () -> Void
    let onPersistImmediately: () -> Void
    let onOpenInlineLink: (CurioNoteInlineLinkTarget, String) -> Void
    let onRequestPromoteBlock: (CurioNoteSelectionAnalysis) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focusedFieldID: UUID?

    @State private var hoveredBlockID: UUID?
    @State private var hoveredPlusBlockID: UUID?
    @State private var hoveredHandleBlockID: UUID?
    @State private var draggingBlockID: UUID?
    @State private var optionsPopoverBlockID: UUID?
    @State private var showTurnIntoInOptionsPopover: Bool = false
    @State private var blockFramesByID: [UUID: CGRect] = [:]
    @State private var copiedCodeBlockID: UUID?
    @State private var slashMenuBlockID: UUID?
    @State private var slashSelectedIndex: Int = 0
    @State private var manualSlashMenuBlockID: UUID?

    // Database & Media Pickers launched from Slash `/` commands
    @State private var pickerTargetBlockID: UUID?
    @State private var showDocPickerPopover: Bool = false
    @State private var docPickerInsertMode: MacNoteDocumentInsertMode = .previewCard
    @State private var showEmbedViewPopover: Bool = false
    @State private var showQuickBarcodePopover: Bool = false
    @State private var quickBarcodePayload: String = ""
    @State private var quickBarcodeSymbology: BarcodeSymbologyKind = .qr

    private var isSingleEmptyNote: Bool {
        blocks.count == 1
            && blocks[0].primaryEditableText.isEmpty
            && ({ if case .paragraph = blocks[0].kind { return true } else { return false } })()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(blocks) { block in
                blockRowWithGutter(block)
            }

            // Click-below trailing writing zone + subtle `+ Add Block` bar
            HStack(spacing: 10) {
                Button {
                    appendOrFocusTrailingBlock(openSlashMenu: true)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus")
                            .font(CurioTypography.badge)
                        Text("Add Block")
                            .font(CurioTypography.secondaryMetaMedium)
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.07 : 0.04))
                    )
                }
                .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
                .help("Insert a block or press '/' inside any line")

                Text("Type '/' for commands or '#' / '-' / '[]' for Markdown blocks")
                    .font(CurioTypography.captionMeta)
                    .foregroundStyle(.tertiary)

                Spacer()
            }
            .padding(.leading, Self.contentLeadingOffset)
            .padding(.top, 10)
            .frame(minHeight: 88, alignment: .topLeading)
            .contentShape(Rectangle())
            .onTapGesture {
                appendOrFocusTrailingBlock(openSlashMenu: false)
            }
        }
        .coordinateSpace(name: "curioNoteBlocksCanvas")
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
        .onChange(of: pendingToolbarAction?.id) { _, nextID in
            guard nextID != nil, let req = pendingToolbarAction else { return }
            applyToolbarAction(req.action)
            pendingToolbarAction = nil
        }
        .popover(isPresented: $showDocPickerPopover, arrowEdge: .bottom) {
            CurioFluidPopoverContainer(anchor: .top) {
                MacNoteDocumentLinkPickerPopover(
                    store: store,
                    note: store.documentsByID[note.id] ?? note,
                    insertMode: $docPickerInsertMode,
                    isPresented: $showDocPickerPopover,
                    onSendAction: { action in
                        applyToolbarActionToTargetBlock(action, targetID: pickerTargetBlockID ?? activeBlockID)
                    }
                )
            }
        }
        .popover(isPresented: $showEmbedViewPopover, arrowEdge: .bottom) {
            CurioFluidPopoverContainer(anchor: .top) {
                MacNoteEmbeddedCollectionViewPickerPopover(
                    store: store,
                    isPresented: $showEmbedViewPopover,
                    onEmbedView: { viewRef in
                        applyMutation(
                            CurioCraftBlockEditorEngine.insertBlock(
                                .collectionView(viewRef),
                                after: pickerTargetBlockID ?? activeBlockID,
                                in: blocks
                            )
                        )
                    }
                )
            }
        }
        .popover(isPresented: $showQuickBarcodePopover, arrowEdge: .bottom) {
            CurioFluidPopoverContainer(anchor: .top) {
                quickBarcodeGeneratorPopover
            }
        }
    }

    // MARK: - Block Row + Subtle Leading `+` & 4-Circle Selection/Drag Handle Gutter

    @ViewBuilder
    private func blockRowWithGutter(_ block: CurioCraftNoteBlock) -> some View {
        let isDark = colorScheme == .dark
        let isRowHovered = hoveredBlockID == block.id
        let isBlockSelected = activeBlockID == block.id || focusedFieldID == block.id
        let isHandleHovered = hoveredHandleBlockID == block.id
        let isPlusHovered = hoveredPlusBlockID == block.id
        let isDraggingThisBlock = draggingBlockID == block.id
        let isOptionsOpen = optionsPopoverBlockID == block.id
        let activeSlashMatch = activeSlashMatch(for: block)

        let plusOpacity: Double = {
            guard draggingBlockID == nil else { return 0 }
            if isPlusHovered { return 0.86 }
            if isRowHovered { return 0.34 }
            return 0
        }()

        let handleOpacity: Double = {
            if isDraggingThisBlock || isOptionsOpen { return 1.0 }
            if draggingBlockID != nil { return 0 }
            if isHandleHovered { return 0.86 }
            if isRowHovered { return isDark ? 0.42 : 0.38 }
            if isBlockSelected { return isDark ? 0.30 : 0.26 }
            return 0
        }()

        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: Self.leadingGutterSpacing) {
                HStack(spacing: 2) {
                    Button {
                        insertBlockBelowAndOpenSlash(after: block.id)
                    } label: {
                        Image(systemName: "plus")
                            .font(CurioTypography.icon(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 16, height: 20)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Color.primary.opacity(isPlusHovered ? (isDark ? 0.10 : 0.06) : 0))
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .opacity(plusOpacity)
                    .allowsHitTesting(isRowHovered && draggingBlockID == nil)
                    .onHover { hovering in
                        if hovering {
                            hoveredPlusBlockID = block.id
                        } else if hoveredPlusBlockID == block.id {
                            hoveredPlusBlockID = nil
                        }
                    }
                    .help("Insert block below")
                    .accessibilityLabel("Insert block below")

                    blockDragAndOptionsHandle(
                        for: block,
                        isDark: isDark,
                        isHandleHovered: isHandleHovered,
                        isDraggingThisBlock: isDraggingThisBlock,
                        isOptionsOpen: isOptionsOpen,
                        opacity: handleOpacity,
                        isInteractive: isRowHovered || isBlockSelected || isDraggingThisBlock || isOptionsOpen
                    )
                }
                .frame(width: Self.leadingGutterWidth, alignment: .trailing)
                .padding(.top, gutterTopAlignmentOffset(for: block))
                .animation(CurioMotion.hoverAnimation, value: plusOpacity)
                .animation(CurioMotion.hoverAnimation, value: handleOpacity)

                blockContentBody(for: block, slashMatch: activeSlashMatch)
                    .padding(.leading, CGFloat(block.supportsIndentation ? block.indentLevel : 0) * 20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, isDraggingThisBlock ? 4 : 0)
                    .padding(.horizontal, isDraggingThisBlock ? 6 : 0)
                    .background {
                        if isDraggingThisBlock {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.accentColor.opacity(isDark ? 0.10 : 0.055))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(Color.accentColor.opacity(isDark ? 0.34 : 0.22), lineWidth: 1)
                                )
                                .shadow(
                                    color: Color.black.opacity(isDark ? 0.22 : 0.08),
                                    radius: 8,
                                    y: 3
                                )
                        }
                    }
                    .simultaneousGesture(
                        TapGesture().onEnded {
                            if activeBlockID != block.id {
                                activeBlockID = block.id
                            }
                        }
                    )
            }

            if let match = activeSlashMatch {
                CurioFluidPopoverContainer(anchor: .topLeading) {
                    CurioMacCraftSlashMenuCard(
                        query: match.query,
                        commands: match.commands,
                        selectedIndex: min(max(0, slashSelectedIndex), max(0, match.commands.count - 1)),
                        onSelect: { cmd in
                            executeSlashCommand(cmd, onBlockID: block.id)
                        },
                        onDismiss: {
                            manualSlashMenuBlockID = nil
                            slashMenuBlockID = nil
                        }
                    )
                }
                .padding(.leading, Self.contentLeadingOffset + CGFloat(block.supportsIndentation ? block.indentLevel : 0) * 20)
                .padding(.top, 2)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .opacity.combined(with: .scale(scale: 0.975, anchor: .topLeading))
                )
                .zIndex(15)
            }
        }
        .padding(.vertical, verticalSpacing(for: block))
        .scaleEffect(!reduceMotion && isDraggingThisBlock ? 1.006 : 1.0)
        .zIndex(isDraggingThisBlock ? 25 : (activeSlashMatch != nil ? 15 : 0))
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .named("curioNoteBlocksCanvas"))
        } action: { newFrame in
            blockFramesByID[block.id] = newFrame
        }
        .onHover { hovering in
            if hovering {
                hoveredBlockID = block.id
            } else if hoveredBlockID == block.id {
                hoveredBlockID = nil
            }
        }
    }

    @ViewBuilder
    private func blockDragAndOptionsHandle(
        for block: CurioCraftNoteBlock,
        isDark: Bool,
        isHandleHovered: Bool,
        isDraggingThisBlock: Bool,
        isOptionsOpen: Bool,
        opacity: Double,
        isInteractive: Bool
    ) -> some View {
        let isHighlighted = isDraggingThisBlock || isOptionsOpen
        let pillFill: Color = {
            if isHighlighted {
                return Color.accentColor.opacity(isDark ? 0.20 : 0.13)
            }
            if isHandleHovered {
                return Color.primary.opacity(isDark ? 0.10 : 0.06)
            }
            return Color.clear
        }()

        let popoverBinding = Binding<Bool>(
            get: { optionsPopoverBlockID == block.id },
            set: { presented in
                if !presented && optionsPopoverBlockID == block.id {
                    optionsPopoverBlockID = nil
                    showTurnIntoInOptionsPopover = false
                }
            }
        )

        Image(systemName: "circle.grid.2x2.fill")
            .font(CurioTypography.icon(size: 9.5, weight: .regular))
            .foregroundStyle(isHighlighted ? Color.accentColor : Color.secondary)
            .frame(width: 18, height: 20)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(pillFill)
            )
            .contentShape(Rectangle())
            .opacity(opacity)
            .allowsHitTesting(isInteractive)
            .onHover { hovering in
                if hovering {
                    hoveredHandleBlockID = block.id
                    if draggingBlockID == nil {
                        NSCursor.openHand.set()
                    }
                } else {
                    if hoveredHandleBlockID == block.id {
                        hoveredHandleBlockID = nil
                    }
                    if draggingBlockID == nil {
                        NSCursor.arrow.set()
                    }
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named("curioNoteBlocksCanvas"))
                    .onChanged { value in
                        let distance = hypot(value.translation.width, value.translation.height)
                        if draggingBlockID != block.id {
                            guard distance >= 3.5 else { return }
                            activeBlockID = block.id
                            manualSlashMenuBlockID = nil
                            slashMenuBlockID = nil
                            optionsPopoverBlockID = nil
                            withAnimation(reduceMotion ? .linear(duration: 0.08) : CurioMotion.stateSpring) {
                                draggingBlockID = block.id
                            }
                            NSCursor.closedHand.set()
                        }
                        if draggingBlockID == block.id {
                            NSCursor.closedHand.set()
                            reorderDraggedBlockIfNeeded(draggedID: block.id, locationY: value.location.y)
                        }
                    }
                    .onEnded { _ in
                        if draggingBlockID == block.id {
                            withAnimation(reduceMotion ? .linear(duration: 0.08) : CurioMotion.stateSpring) {
                                draggingBlockID = nil
                            }
                            if hoveredHandleBlockID != nil {
                                NSCursor.openHand.set()
                            } else {
                                NSCursor.arrow.set()
                            }
                            CurioCraftBlockEditorEngine.renumberLists(&blocks)
                            onBlocksChanged()
                        } else {
                            // Simple click without dragging: select the block & open Liquid Glass block actions popover
                            activeBlockID = block.id
                            showTurnIntoInOptionsPopover = false
                            if optionsPopoverBlockID == block.id {
                                optionsPopoverBlockID = nil
                            } else {
                                optionsPopoverBlockID = block.id
                            }
                        }
                    }
            )
            .contextMenu {
                blockActionsMenuContent(for: block)
            }
            .popover(isPresented: popoverBinding, arrowEdge: .leading) {
                CurioFluidPopoverContainer(anchor: .trailing) {
                    blockOptionsGlassPopover(for: block)
                }
            }
            .help("\(block.blockTypeLabel) — Drag up or down to reorder • Click for options")
            .accessibilityLabel("\(block.blockTypeLabel) drag handle and options")
    }

    private func reorderDraggedBlockIfNeeded(draggedID: UUID, locationY: CGFloat) {
        guard blocks.count > 1,
              let currentIndex = blocks.firstIndex(where: { $0.id == draggedID }) else {
            return
        }

        if currentIndex > 0 {
            var targetIndex = currentIndex
            while targetIndex > 0 {
                let prevID = blocks[targetIndex - 1].id
                guard let prevFrame = blockFramesByID[prevID] else { break }
                if locationY < prevFrame.midY - 2 {
                    targetIndex -= 1
                } else {
                    break
                }
            }
            if targetIndex != currentIndex {
                withAnimation(reduceMotion ? .linear(duration: 0.08) : CurioMotion.stateSpring) {
                    let moved = blocks.remove(at: currentIndex)
                    blocks.insert(moved, at: targetIndex)
                    CurioCraftBlockEditorEngine.renumberLists(&blocks)
                }
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                return
            }
        }

        if currentIndex < blocks.count - 1 {
            var targetIndex = currentIndex
            while targetIndex < blocks.count - 1 {
                let nextID = blocks[targetIndex + 1].id
                guard let nextFrame = blockFramesByID[nextID] else { break }
                if locationY > nextFrame.midY + 2 {
                    targetIndex += 1
                } else {
                    break
                }
            }
            if targetIndex != currentIndex {
                withAnimation(reduceMotion ? .linear(duration: 0.08) : CurioMotion.stateSpring) {
                    let moved = blocks.remove(at: currentIndex)
                    blocks.insert(moved, at: targetIndex)
                    CurioCraftBlockEditorEngine.renumberLists(&blocks)
                }
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
            }
        }
    }

    @ViewBuilder
    private func blockOptionsGlassPopover(for block: CurioCraftNoteBlock) -> some View {
        let canMoveUp = blocks.first?.id != block.id
        let canMoveDown = blocks.last?.id != block.id
        let turnIntoCommands: [CurioCraftSlashCommandID] = [
            .paragraph,
            .heading1, .heading2, .heading3,
            .checklist, .bulletList, .numberedList,
            .toggle, .calloutInfo, .calloutTip, .calloutWarning,
            .quote, .codeBlock
        ]

        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: "circle.grid.2x2.fill")
                    .font(CurioTypography.icon(size: 9.5, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                Text(block.blockTypeLabel)
                    .font(CurioTypography.captionMetaMedium)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.top, 4)
            .padding(.bottom, 4)

            Divider()
                .opacity(0.6)
                .padding(.bottom, 2)

            if block.isTextBearing {
                Button {
                    withAnimation(CurioMotion.stateSpring) {
                        showTurnIntoInOptionsPopover.toggle()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(CurioTypography.secondaryMetaMedium)
                            .foregroundStyle(.secondary)
                            .frame(width: 16)
                        Text("Turn Into")
                            .font(CurioTypography.rowTitle)
                        Spacer()
                        Image(systemName: showTurnIntoInOptionsPopover ? "chevron.down" : "chevron.right")
                            .font(CurioTypography.badge)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .curioInteractiveRowStyle(cornerRadius: 7)

                if showTurnIntoInOptionsPopover {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 1) {
                            ForEach(turnIntoCommands) { cmd in
                                Button {
                                    optionsPopoverBlockID = nil
                                    showTurnIntoInOptionsPopover = false
                                    applyMutation(CurioCraftBlockEditorEngine.turnBlock(id: block.id, into: cmd, in: blocks))
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: cmd.symbolName)
                                            .font(CurioTypography.captionMetaMedium)
                                            .foregroundStyle(.secondary)
                                            .frame(width: 16)
                                        Text(cmd.title)
                                            .font(CurioTypography.secondaryMeta)
                                            .foregroundStyle(.primary)
                                        Spacer()
                                    }
                                    .padding(.leading, 20)
                                    .padding(.trailing, 10)
                                    .padding(.vertical, 5)
                                    .contentShape(Rectangle())
                                }
                                .curioInteractiveRowStyle(cornerRadius: 6)
                            }
                        }
                    }
                    .frame(maxHeight: 184)
                    .curioSmoothScrollFade(axes: .vertical, fadeLength: 14)
                }
            }

            if case .divider(let isThick) = block.kind {
                blockPopoverActionRow(
                    title: isThick ? "Use Thin Divider" : "Use Bold Divider",
                    symbol: "minus"
                ) {
                    optionsPopoverBlockID = nil
                    updateBlock(block.id) { b in b.kind = .divider(isThick: !isThick) }
                }
            }

            if block.supportsIndentation {
                blockPopoverActionRow(
                    title: "Indent",
                    symbol: "increase.indent",
                    isDisabled: block.indentLevel >= 4
                ) {
                    optionsPopoverBlockID = nil
                    applyMutation(CurioCraftBlockEditorEngine.indentBlock(id: block.id, delta: 1, in: blocks))
                }

                blockPopoverActionRow(
                    title: "Outdent",
                    symbol: "decrease.indent",
                    isDisabled: block.indentLevel == 0
                ) {
                    optionsPopoverBlockID = nil
                    applyMutation(CurioCraftBlockEditorEngine.indentBlock(id: block.id, delta: -1, in: blocks))
                }
            }

            blockPopoverActionRow(
                title: "Move Up",
                symbol: "arrow.up",
                isDisabled: !canMoveUp
            ) {
                optionsPopoverBlockID = nil
                applyMutation(CurioCraftBlockEditorEngine.moveBlock(id: block.id, offset: -1, in: blocks))
            }

            blockPopoverActionRow(
                title: "Move Down",
                symbol: "arrow.down",
                isDisabled: !canMoveDown
            ) {
                optionsPopoverBlockID = nil
                applyMutation(CurioCraftBlockEditorEngine.moveBlock(id: block.id, offset: 1, in: blocks))
            }

            blockPopoverActionRow(
                title: "Duplicate Block",
                symbol: "plus.square.on.square"
            ) {
                optionsPopoverBlockID = nil
                applyMutation(CurioCraftBlockEditorEngine.duplicateBlock(id: block.id, in: blocks))
            }

            if block.isTextBearing && !block.primaryEditableText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                blockPopoverActionRow(
                    title: "Turn into Collection Item…",
                    symbol: "sparkles.rectangle.stack"
                ) {
                    optionsPopoverBlockID = nil
                    promoteSingleBlockToDocument(block)
                }
            }

            blockPopoverActionRow(
                title: "Copy Block Markdown",
                symbol: "doc.on.doc"
            ) {
                optionsPopoverBlockID = nil
                let md = CurioCraftBlockEditorEngine.serialize([block])
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(md, forType: .string)
            }

            Divider()
                .opacity(0.6)
                .padding(.vertical, 2)

            blockPopoverActionRow(
                title: "Delete Block",
                symbol: "trash",
                isDestructive: true
            ) {
                optionsPopoverBlockID = nil
                applyMutation(CurioCraftBlockEditorEngine.deleteBlock(id: block.id, in: blocks))
            }
        }
        .padding(8)
        .frame(width: 228)
    }

    private func blockPopoverActionRow(
        title: String,
        symbol: String,
        isDisabled: Bool = false,
        isDestructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(CurioTypography.secondaryMetaMedium)
                    .foregroundStyle(isDestructive ? Color.red : .secondary)
                    .frame(width: 16)
                Text(title)
                    .font(CurioTypography.rowTitle)
                    .foregroundStyle(isDestructive ? Color.red : .primary)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .opacity(isDisabled ? 0.42 : 1.0)
            .contentShape(Rectangle())
        }
        .disabled(isDisabled)
        .curioInteractiveRowStyle(cornerRadius: 7)
    }

    private func gutterTopAlignmentOffset(for block: CurioCraftNoteBlock) -> CGFloat {
        switch block.kind {
        case .heading(let lvl, _):
            return lvl == 1 ? 3 : (lvl == 2 ? 1.5 : 0.5)
        case .calloutBlock:
            return 11
        case .quoteBlock, .toggleBlock, .documentCard, .collectionView, .barcode:
            return 8
        case .codeBlock:
            return 4
        case .divider:
            return 0
        default:
            return 0
        }
    }

    private func verticalSpacing(for block: CurioCraftNoteBlock) -> CGFloat {
        switch block.kind {
        case .heading(let lvl, _):
            return lvl == 1 ? 6 : 4
        case .calloutBlock, .codeBlock, .quoteBlock, .toggleBlock, .documentCard, .collectionView, .barcode:
            return 4
        default:
            return 1.5
        }
    }

    // MARK: - Typed Block Content Renderers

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
                    font: CurioTypography.text(size: 14.5, weight: .regular),
                    slashMatch: slashMatch
                )
                inlineLinkChipsRow(for: text)
            }

        case .heading(let level, let text):
            let headingFont: Font = {
                switch level {
                case 1: return CurioTypography.text(size: 21, weight: .bold)
                case 2: return CurioTypography.titleHeading
                default: return CurioTypography.sheetTitle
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

        case .bulletItem(let text):
            HStack(alignment: .top, spacing: 9) {
                Circle()
                    .fill(Color.secondary.opacity(0.8))
                    .frame(width: 5.5, height: 5.5)
                    .padding(.top, 8)

                VStack(alignment: .leading, spacing: 4) {
                    flowTextInput(
                        block: block,
                        text: text,
                        placeholder: "List item",
                        font: CurioTypography.text(size: 14.5, weight: .regular),
                        slashMatch: slashMatch
                    )
                    inlineLinkChipsRow(for: text)
                }
            }

        case .numberedItem(let number, let text):
            HStack(alignment: .top, spacing: 7) {
                Text("\(number).")
                    .font(CurioTypography.text(size: 13.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 20, alignment: .trailing)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 4) {
                    flowTextInput(
                        block: block,
                        text: text,
                        placeholder: "List item",
                        font: CurioTypography.text(size: 14.5, weight: .regular),
                        slashMatch: slashMatch
                    )
                    inlineLinkChipsRow(for: text)
                }
            }

        case .checklistItem(let isChecked, let text):
            HStack(alignment: .top, spacing: 8) {
                Button {
                    toggleChecklistBlock(block.id)
                } label: {
                    Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                        .font(CurioTypography.text(size: 15, weight: .medium))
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
                        font: CurioTypography.text(size: 14.5, weight: .regular),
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
                        withAnimation(.snappy(duration: 0.18)) {
                            updateBlock(block.id) { b in
                                b.kind = .toggleBlock(title: title, body: detailBody, isExpanded: !isExpanded)
                            }
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(CurioTypography.badge)
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                            .frame(width: 20, height: 22)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isExpanded ? "Collapse toggle" : "Expand toggle")

                    flowTextInput(
                        block: block,
                        text: title,
                        placeholder: "Toggle heading…",
                        font: CurioTypography.cardTitle,
                        slashMatch: slashMatch
                    )
                }

                if isExpanded {
                    HStack(alignment: .top, spacing: 10) {
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.18 : 0.11))
                            .frame(width: 2)
                            .padding(.leading, 9)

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
                        .textFieldStyle(.plain)
                        .font(CurioTypography.fieldValue)
                        .foregroundStyle(.secondary)
                        .lineSpacing(3)
                        .padding(.vertical, 4)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025))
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
                        .font(CurioTypography.cardTitle)
                        .foregroundStyle(tint)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(tint.opacity(0.14)))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Change callout style")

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
                    .textFieldStyle(.plain)
                    .font(CurioTypography.fieldValue)
                    .focused($focusedFieldID, equals: block.id)
                    .lineSpacing(3.5)
                    .onKeyPress(.delete) {
                        if calloutBody.isEmpty {
                            applyMutation(CurioCraftBlockEditorEngine.handleBackspaceOnEmptyOrStart(onBlockID: block.id, in: blocks))
                            return .handled
                        }
                        return .ignored
                    }

                    inlineLinkChipsRow(for: calloutBody)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(tint.opacity(colorScheme == .dark ? 0.12 : 0.075))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(tint.opacity(colorScheme == .dark ? 0.28 : 0.18), lineWidth: 1)
            )

        case .quoteBlock(let quoteText):
            HStack(alignment: .top, spacing: 12) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Color.accentColor.opacity(0.65))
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
                    .textFieldStyle(.plain)
                    .font(CurioTypography.text(size: 14.5, weight: .regular))
                    .italic()
                    .foregroundStyle(.primary.opacity(0.88))
                    .focused($focusedFieldID, equals: block.id)
                    .lineSpacing(4)
                    .onKeyPress(.delete) {
                        if quoteText.isEmpty {
                            applyMutation(CurioCraftBlockEditorEngine.handleBackspaceOnEmptyOrStart(onBlockID: block.id, in: blocks))
                            return .handled
                        }
                        return .ignored
                    }

                    inlineLinkChipsRow(for: quoteText)
                }
                .padding(.vertical, 3)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.05 : 0.026))
            )

        case .codeBlock(let lang, let codeText):
            codeBlockCard(block: block, language: lang, code: codeText)

        case .divider(let isThick):
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: isThick ? 1.5 : 0.5, style: .continuous)
                    .fill(Color.primary.opacity(isThick ? 0.24 : 0.13))
                    .frame(height: isThick ? 2.5 : 1)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())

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
                    store.openBarcodeStudio(tab: .generate, payload: payload, symbology: sym)
                },
                onRemove: {
                    applyMutation(CurioCraftBlockEditorEngine.deleteBlock(id: block.id, in: blocks))
                }
            )

        case .documentCard(let cardRef):
            MacNoteDocumentPreviewCardView(
                store: store,
                cardRef: cardRef,
                onOpenDocument: { targetID in
                    CurioFocusHelper.resignActiveTextInput()
                    onPersistImmediately()
                    store.navigateToDocument(id: targetID)
                },
                onOpenCollection: { collectionID in
                    CurioFocusHelper.resignActiveTextInput()
                    onPersistImmediately()
                    store.selectCollection(collectionID)
                },
                onConvertToInlineLink: {
                    convertCardBlockToInlineParagraph(blockID: block.id, cardRef: cardRef)
                },
                onRemoveCard: {
                    applyMutation(CurioCraftBlockEditorEngine.deleteBlock(id: block.id, in: blocks))
                }
            )

        case .collectionView(let viewRef):
            MacNoteEmbeddedCollectionViewBlock(
                store: store,
                viewRef: viewRef,
                onUpdateRef: { updatedRef in
                    updateBlock(block.id) { b in
                        b.kind = .collectionView(updatedRef)
                    }
                },
                onOpenDocument: { targetID in
                    CurioFocusHelper.resignActiveTextInput()
                    onPersistImmediately()
                    store.navigateToDocument(id: targetID)
                },
                onOpenCollection: { collectionID in
                    CurioFocusHelper.resignActiveTextInput()
                    onPersistImmediately()
                    store.selectCollection(collectionID)
                },
                onRemoveBlock: {
                    applyMutation(CurioCraftBlockEditorEngine.deleteBlock(id: block.id, in: blocks))
                }
            )
        }
    }

    // MARK: - Single-Line Flow Input with Keyboard Ergonomics & Live Markdown Triggers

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
                        handleFlowTextEdited(blockID: block.id, updatedText: updated)
                    }
                ),
                axis: .vertical
            )
            .textFieldStyle(.plain)
            .font(font)
            .foregroundStyle(foregroundColor)
            .strikethrough(strikethrough, color: .secondary)
            .focused($focusedFieldID, equals: block.id)
            .lineSpacing(3.5)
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
                    .lineSpacing(3.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        activeBlockID = block.id
                        focusedFieldID = block.id
                    }
            }
        }
    }

    private func codeBlockCard(block: CurioCraftNoteBlock, language: String, code: String) -> some View {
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
                            .font(CurioTypography.codeCaption.weight(.semibold))
                        Image(systemName: "chevron.up.chevron.down")
                            .font(CurioTypography.captionMeta)
                    }
                    .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()

                Spacer()

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(code, forType: .string)
                    withAnimation(CurioSymbolMicroMotion.quickSpring) {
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
                            .font(CurioTypography.badge)
                        Text(isCopied ? "Copied" : "Copy")
                            .font(CurioTypography.captionMetaMedium)
                    }
                    .foregroundStyle(isCopied ? CurioSymbolMicroMotion.confirmGreen : .secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025))

            Rectangle()
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.07))
                .frame(height: 1)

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
            .textFieldStyle(.plain)
            .font(CurioTypography.codeValue)
            .autocorrectionDisabled(true)
            .focused($focusedFieldID, equals: block.id)
            .lineSpacing(3.5)
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
        }
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.095 : 0.046))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.095), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    // MARK: - Inline `[[Document]]` & `[Label](https://...)` Interactive Chips (`SEC-06` & `SEC-25`)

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
                            if let docID = mention.resolvedDocumentID {
                                onPersistImmediately()
                                store.navigateToDocument(id: docID)
                            } else {
                                onOpenInlineLink(.document(qualifier: mention.rawToken), mention.displayTitle)
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "doc.text.fill")
                                    .font(CurioTypography.captionMeta)
                                Text(mention.displayTitle)
                                    .font(CurioTypography.captionMetaMedium)
                                    .lineLimit(1)
                                Image(systemName: "arrow.up.forward")
                                    .font(CurioTypography.captionMeta)
                            }
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 8)
                            .frame(height: 22)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(Color.accentColor.opacity(0.11))
                            )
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
                                    .font(CurioTypography.captionMeta)
                                Text(link.label)
                                    .font(CurioTypography.captionMetaMedium)
                                    .lineLimit(1)
                                Image(systemName: "arrow.up.right")
                                    .font(CurioTypography.captionMeta)
                            }
                            .foregroundStyle(CurioPrivacyPolicy.shared.isOfflineModeEnabled ? Color.secondary : Color.accentColor)
                            .padding(.horizontal, 8)
                            .frame(height: 22)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(Color.primary.opacity(0.06))
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(CurioPrivacyPolicy.shared.isOfflineModeEnabled)
                    }
                }
            }
        }
    }

    // MARK: - Block `⋮⋮` Menu & Quick Barcode Popover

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

        if case .divider(let isThick) = block.kind {
            Button {
                updateBlock(block.id) { b in b.kind = .divider(isThick: !isThick) }
            } label: {
                Label(isThick ? "Use Thin Divider" : "Use Bold Divider", systemImage: "minus")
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
            let md = CurioCraftBlockEditorEngine.serialize([block])
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(md, forType: .string)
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

    private var quickBarcodeGeneratorPopover: some View {
        let clean = quickBarcodePayload.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 11) {
            Text("Embed Barcode or QR Code")
                .font(CurioTypography.cardTitle)

            CurioFormCard {
                CurioFormLabeledTextFieldRow("Content", text: $quickBarcodePayload, prompt: "https://curio.local or SKU-0042", isRequired: true)
                CurioFormDivider()
                HStack {
                    Text("Format")
                        .font(CurioTypography.rowTitle)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Picker("Format", selection: $quickBarcodeSymbology) {
                        ForEach([BarcodeSymbologyKind.qr, .code128, .ean13, .upca, .pdf417, .aztec], id: \.self) { sym in
                            Text(sym.displayName).tag(sym)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 150)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }

            HStack {
                Button("Barcode Studio…") {
                    showQuickBarcodePopover = false
                    store.openBarcodeStudio(tab: .generate, payload: clean, symbology: quickBarcodeSymbology)
                }
                .curioPillButton(compact: true)

                Spacer()

                Button("Embed") {
                    guard !clean.isEmpty else { return }
                    applyMutation(
                        CurioCraftBlockEditorEngine.insertBlock(
                            .barcode(symbology: quickBarcodeSymbology, payload: clean, displayMode: .imageOnly),
                            after: pickerTargetBlockID ?? activeBlockID,
                            in: blocks
                        )
                    )
                    quickBarcodePayload = ""
                    showQuickBarcodePopover = false
                }
                .curioPillButton(prominent: true, compact: true)
                .disabled(clean.isEmpty)
            }
        }
        .padding(14)
        .frame(width: 340)
    }

    // MARK: - Block State & Toolbar Dispatch Helpers

    func applyToolbarAction(_ action: MacNoteEditorToolbarAction) {
        applyToolbarActionToTargetBlock(action, targetID: focusedFieldID ?? activeBlockID ?? blocks.last?.id)
    }

    private func applyToolbarActionToTargetBlock(_ action: MacNoteEditorToolbarAction, targetID: UUID?) {
        let resolvedID: UUID = {
            if let targetID, blocks.contains(where: { $0.id == targetID }) { return targetID }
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

        case .insertCraftBlock(let craftKind):
            applyMutation(CurioCraftBlockEditorEngine.insertBlock(craftKind, after: resolvedID, in: blocks))

        case .promoteSelectionToDocument:
            if let blk = blocks.first(where: { $0.id == resolvedID }) {
                promoteSingleBlockToDocument(blk)
            }

        case .toggleTag:
            break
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

    private func handleFlowTextEdited(blockID: UUID, updatedText: String) {
        if manualSlashMenuBlockID == blockID {
            manualSlashMenuBlockID = nil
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
            pickerTargetBlockID = mutated.focusBlockID ?? blockID
            switch command {
            case .documentCard:
                docPickerInsertMode = .previewCard
                showDocPickerPopover = true
            case .inlineDocumentLink:
                docPickerInsertMode = .inlineLink
                showDocPickerPopover = true
            case .collectionView:
                showEmbedViewPopover = true
            case .barcode:
                showQuickBarcodePopover = true
            default:
                break
            }
        }
    }

    private func insertBlockBelowAndOpenSlash(after blockID: UUID) {
        let inserted = CurioCraftBlockEditorEngine.insertBlock(.paragraph(""), after: blockID, in: blocks)
        applyMutation(inserted)
        if let focusID = inserted.focusBlockID {
            manualSlashMenuBlockID = focusID
            slashSelectedIndex = 0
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

    private func toggleChecklistBlock(_ blockID: UUID) {
        updateBlock(blockID) { b in
            if case .checklistItem(let checked, let text) = b.kind {
                b.kind = .checklistItem(isChecked: !checked, text: text)
            }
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

    // MARK: - Inline Rich Formatting & Link Extraction Helpers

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

// MARK: - 2. macOS Slash `/` Command Palette Card (`CurioMacCraftSlashMenuCard`)

private struct CurioMacCraftSlashMenuCard: View {
    let query: String
    let commands: [CurioCraftSlashCommandID]
    let selectedIndex: Int
    let onSelect: (CurioCraftSlashCommandID) -> Void
    let onDismiss: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hoveredCommandID: CurioCraftSlashCommandID?

    var body: some View {
        let isDark = colorScheme == .dark
        let cornerRadius: CGFloat = 16

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "slash.circle.fill")
                    .font(CurioTypography.secondaryMetaMedium)
                    .foregroundStyle(Color.accentColor)
                Text(query.isEmpty ? "Insert or Turn Into Block" : "Matching \"/\(query)\"")
                    .font(CurioTypography.captionMetaMedium)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Text("↑↓ · ⏎")
                    .font(CurioTypography.captionMeta)
                    .foregroundStyle(.tertiary)

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(CurioTypography.icon(size: 9.5, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .frame(width: 18, height: 18)
                        .background(
                            Circle()
                                .fill(Color.primary.opacity(isDark ? 0.08 : 0.05))
                        )
                }
                .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
                .help("Dismiss command menu (Esc)")
                .accessibilityLabel("Dismiss command menu")
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(Color.primary.opacity(isDark ? 0.035 : 0.018))

            Rectangle()
                .fill(Color.primary.opacity(isDark ? 0.10 : 0.065))
                .frame(height: 0.75)

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(CurioCraftSlashSection.allCases) { section in
                        let sectionItems = commands.filter { $0.section == section }
                        if !sectionItems.isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(section.rawValue.uppercased())
                                    .font(CurioTypography.badge)
                                    .foregroundStyle(.tertiary)
                                    .padding(.horizontal, 10)
                                    .padding(.top, 4)
                                    .padding(.bottom, 1)

                                ForEach(sectionItems) { cmd in
                                    slashCommandRow(cmd: cmd, isDark: isDark)
                                }
                            }
                        }
                    }
                }
                .padding(7)
            }
            .scrollBounceBehavior(.basedOnSize)
            .curioSmoothScrollFade(axes: .vertical, fadeLength: 18)
            .frame(maxHeight: 280)
        }
        .frame(width: 360)
        .curioLiquidGlass(cornerRadius: cornerRadius, interactive: true)
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(isDark ? 0.24 : 0.55),
                            Color.white.opacity(isDark ? 0.05 : 0.12)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.75
                )
                .allowsHitTesting(false)
        )
        .shadow(
            color: Color.black.opacity(isDark ? 0.28 : 0.10),
            radius: 18,
            y: 8
        )
    }

    @ViewBuilder
    private func slashCommandRow(cmd: CurioCraftSlashCommandID, isDark: Bool) -> some View {
        let flatIndex = commands.firstIndex(of: cmd) ?? 0
        let isSelected = flatIndex == selectedIndex
        let isHovered = hoveredCommandID == cmd
        let isHighlighted = isSelected || isHovered

        let rowFill: Color = {
            if isSelected {
                return Color.accentColor.opacity(isDark ? 0.18 : 0.115)
            }
            if isHovered {
                return Color.primary.opacity(isDark ? 0.085 : 0.05)
            }
            return Color.clear
        }()

        let badgeFill: Color = {
            if isSelected {
                return Color.accentColor.opacity(isDark ? 0.24 : 0.16)
            }
            if isHovered {
                return Color.primary.opacity(isDark ? 0.11 : 0.07)
            }
            return Color.primary.opacity(isDark ? 0.065 : 0.04)
        }()

        Button {
            onSelect(cmd)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: cmd.symbolName)
                    .font(CurioTypography.rowTitleSelected)
                    .foregroundStyle(isSelected ? Color.accentColor : (isHovered ? .primary : .secondary))
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(badgeFill)
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(
                                        Color.white.opacity(isHighlighted ? (isDark ? 0.14 : 0.35) : 0),
                                        lineWidth: 0.65
                                    )
                            )
                    )

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(cmd.title)
                        .font(CurioTypography.rowTitleSelected)
                        .foregroundStyle(.primary)
                    Text(cmd.subtitle)
                        .font(CurioTypography.captionMeta)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                if !cmd.shortcutHint.isEmpty {
                    Text(cmd.shortcutHint)
                        .font(CurioTypography.codeCaption)
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.75))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(
                                    isSelected
                                        ? Color.accentColor.opacity(isDark ? 0.16 : 0.10)
                                        : Color.primary.opacity(isDark ? 0.06 : 0.04)
                                )
                        )
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5.5)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(rowFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                isSelected
                                    ? Color.accentColor.opacity(isDark ? 0.28 : 0.18)
                                    : (isHovered ? Color.white.opacity(isDark ? 0.10 : 0.28) : Color.clear),
                                lineWidth: 0.7
                            )
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
        .animation(CurioMotion.hoverAnimation, value: isHovered)
        .animation(CurioMotion.hoverAnimation, value: isSelected)
        .onHover { hovering in
            if hovering {
                hoveredCommandID = cmd
            } else if hoveredCommandID == cmd {
                hoveredCommandID = nil
            }
        }
    }
}
