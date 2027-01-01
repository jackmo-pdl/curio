import AppKit
import CurioCore
import SwiftUI
import TipKit

public enum WorkspaceInlineMode: String, CaseIterable, Sendable, Identifiable {
    case list
    case gallery
    case table
    case kanban
    case calendar
    case dashboard

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .list: return "List"
        case .gallery: return "Gallery"
        case .table: return "Table"
        case .kanban: return "Board"
        case .calendar: return "Calendar"
        case .dashboard: return "Dashboard"
        }
    }

    public var symbolName: String {
        switch self {
        case .list: return "list.bullet"
        case .gallery: return "square.grid.2x2"
        case .table: return "tablecells"
        case .kanban: return "rectangle.split.3x1"
        case .calendar: return "calendar"
        case .dashboard: return "chart.bar.xaxis"
        }
    }
}

// MARK: - WorkspaceStore View Mode Coordination (List, Gallery, Table, Board, Dashboard)

extension WorkspaceStore {
    public var activeGalleryCardStyle: GalleryCardStyle {
        if showingFavoritesOnly {
            return pinnedCardStyle
        }
        if let colID = selectedCollectionID, let col = collections.first(where: { $0.id == colID }) {
            return col.galleryCardStyle
        }
        return .framed
    }

    public var activeInlineMode: WorkspaceInlineMode {
        if showingFavoritesOnly {
            return pinnedLayoutMode == .masonry ? .gallery : .list
        }
        guard let colID = selectedCollectionID else { return .list }
        let isWebClips = collections.first(where: { $0.id == colID })?.containerKind == .webClips
        if let explicit = inlineModeByCollectionID[colID] {
            if isWebClips && explicit != .list && explicit != .gallery {
                return .list
            }
            return explicit
        }
        return inlineGalleryCollectionIDs.contains(colID) ? .gallery : .list
    }

    public var isActiveCollectionWideInlineMode: Bool {
        !showingFavoritesOnly && activeInlineMode != .list
    }

    public var isActiveCollectionInlineGallery: Bool {
        !showingFavoritesOnly && activeInlineMode == .gallery
    }

    public var hasActiveModalSheetOrAlert: Bool {
        pendingConfirmationPrompt != nil
            || showNewCollectionSheet
            || editingCollection != nil
            || showSidebarCustomizeSheet
            || showSchemaDesignerSheet
            || showListsManagerSheet
            || showSummaryConfigSheet
            || showChartsSheet
            || showCollectionMapSheet
            || showNewViewSheet
            || documentEditorSession != nil
            || showCommandPaletteSheet
            || showAppSettingsSheet
            || showLinkedDevicesSheet
            || showQuickRecipesSheet
            || webImageSearchRequest != nil
            || showProPaywallSheet
            || showOfflineAutoFillConsentSheet
            || showVaultPassphraseUnlockSheet
            || showEncryptedRestorePromptSheet
    }

    /// True strictly when the active workspace pane is in List view (never Table, Gallery, Board, Locked, Multi-Select, or Modal Sheet).
    public var isTrackpadListSwipeAllowed: Bool {
        if isMultiSelectMode || hasActiveModalSheetOrAlert {
            return false
        }
        if showingFavoritesOnly {
            return pinnedLayoutMode == .list
        }
        guard let col = activeCollection, isCollectionUnlocked(col) else {
            return false
        }
        return activeInlineMode == .list
    }

    public func setGalleryCardStyle(_ style: GalleryCardStyle, for collectionID: UUID? = nil) {
        if showingFavoritesOnly && collectionID == nil {
            pinnedCardStyle = style
            return
        }
        guard let targetID = collectionID ?? selectedCollectionID,
              var col = collections.first(where: { $0.id == targetID }) else { return }
        guard col.galleryCardStyle != style else { return }
        col.galleryCardStyle = style
        updateCollection(col)
    }

    public func setInlineWorkspaceMode(_ mode: WorkspaceInlineMode, for collectionID: UUID? = nil) {
        if showingFavoritesOnly && collectionID == nil {
            pinnedLayoutMode = (mode == .gallery ? .masonry : .list)
            isViewingDocumentFromGallery = (pinnedLayoutMode == .masonry && !selectedDocumentIDs.isEmpty && isInspectorVisible)
            if !isTrackpadListSwipeAllowed {
                CurioTrackpadSwipeManager.shared.cancelAndCloseAllRows()
            }
            return
        }
        guard let targetID = collectionID ?? selectedCollectionID else { return }
        let isWebClips = collections.first(where: { $0.id == targetID })?.containerKind == .webClips
        let resolvedMode: WorkspaceInlineMode = (isWebClips && mode != .list && mode != .gallery) ? .list : mode
        isSyncingInlineModes = true
        inlineModeByCollectionID[targetID] = resolvedMode
        if resolvedMode == .gallery {
            inlineGalleryCollectionIDs.insert(targetID)
        } else {
            inlineGalleryCollectionIDs.remove(targetID)
        }
        isSyncingInlineModes = false

        switch resolvedMode {
        case .list, .table:
            _activeLayout = .table
        case .gallery:
            _activeLayout = .grid
        case .kanban:
            _activeLayout = .kanban
        case .calendar:
            _activeLayout = .calendar
        case .dashboard:
            _activeLayout = .charts
        }

        if resolvedMode == .gallery {
            isViewingDocumentFromGallery = (!selectedDocumentIDs.isEmpty && isInspectorVisible)
        } else {
            isViewingDocumentFromGallery = false
        }

        if resolvedMode != .list || !isTrackpadListSwipeAllowed {
            CurioTrackpadSwipeManager.shared.cancelAndCloseAllRows()
        }
        if !isApplyingTutorialStepTransition {
            handleOnboardingWorkspaceEvent(.inlineViewSwitched(viewName: resolvedMode.displayName))
            if resolvedMode == .dashboard {
                notifyTutorialChartsSheetVisibilityChanged(isOpen: true)
            }
        }
    }

    public func setInlineGalleryMode(_ enabled: Bool, for collectionID: UUID) {
        setInlineWorkspaceMode(enabled ? .gallery : .list, for: collectionID)
    }

    public func toggleInlineGalleryMode(for collectionID: UUID? = nil) {
        if showingFavoritesOnly && collectionID == nil {
            pinnedLayoutMode = (pinnedLayoutMode == .masonry ? .list : .masonry)
            isViewingDocumentFromGallery = (pinnedLayoutMode == .masonry && !selectedDocumentIDs.isEmpty && isInspectorVisible)
            if !isTrackpadListSwipeAllowed {
                CurioTrackpadSwipeManager.shared.cancelAndCloseAllRows()
            }
            return
        }
        guard let targetID = collectionID ?? selectedCollectionID else { return }
        let current = inlineModeByCollectionID[targetID] ?? (inlineGalleryCollectionIDs.contains(targetID) ? .gallery : .list)
        setInlineWorkspaceMode(current == .gallery ? .list : .gallery, for: targetID)
    }

    public func openDocumentFromInlineGallery(_ docID: UUID) {
        selectedDocumentIDs = [docID]
        isInspectorVisible = true
        isViewingDocumentFromGallery = true
    }

    public func returnToInlineGalleryGrid() {
        isViewingDocumentFromGallery = false
        selectedDocumentIDs = []
        isInspectorVisible = false
    }
}

// MARK: - Native Apple-Style Multi-Column Table View (Pinned Header + Clamped Orthogonal Scroll)

private final class InlineTableWidthMemoBox {
    var key: String = ""
    var defaultWidths: [UUID: CGFloat] = [:]
}

private struct InlineTableHoverRowContainer<Content: View>: View {
    let selected: Bool
    let isEvenRow: Bool
    let canvasWidth: CGFloat
    @ViewBuilder let content: () -> Content

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    var body: some View {
        let rowFill: Color = {
            if selected {
                return Color.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.14)
            }
            if isHovered {
                return Color.primary.opacity(colorScheme == .dark ? 0.055 : 0.035)
            }
            return isEvenRow
                ? Color.clear
                : Color.primary.opacity(colorScheme == .dark ? 0.026 : 0.018)
        }()

        content()
            .frame(minHeight: 48)
            .frame(width: canvasWidth, alignment: .leading)
            .background(rowFill)
            .animation(CurioMotion.hoverAnimation, value: isHovered)
            .animation(CurioMotion.hoverAnimation, value: selected)
            .contentShape(Rectangle())
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

private struct InlineKanbanHoverCardContainer<Content: View>: View {
    let selected: Bool
    @ViewBuilder let content: () -> Content

    @State private var isHovered = false

    var body: some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(11)
            .curioGroupedCard(cornerRadius: 10, isSelected: selected, isHovered: isHovered)
            .contentShape(Rectangle())
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

struct InlineWorkspaceTablePane<ContextMenuContent: View>: View {
    @Bindable var store: WorkspaceStore
    let collection: CollectionSchema
    let isSplitMode: Bool
    var onSelectDocument: (UUID) -> Void
    var onEditDocument: (UUID) -> Void
    @ViewBuilder var documentContextMenu: (DocumentRecord) -> ContextMenuContent

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var customColumnWidths: [UUID: CGFloat] = [:]
    @State private var columnElasticOffsets: [UUID: CGFloat] = [:]
    @State private var columnBoundaryTensions: [UUID: CGFloat] = [:]
    @State private var resizeDragStartWidth: CGFloat?
    @State private var activeDraggingFieldID: UUID?
    @State private var hoveringDividerFieldID: UUID?
    @State private var groupByFieldOverride: UUID?? = nil
    @State private var tableResizeCursor = CurioResizeCursorController(cursor: { .resizeLeftRight })
    @State private var widthMemo = InlineTableWidthMemoBox()

    private func defaultColumnWidth(
        for field: FieldDefinition,
        docs: [DocumentRecord],
        allFields: [FieldDefinition],
        tableFields: [FieldDefinition]
    ) -> CGFloat {
        if field.kind == .image { return 84 }
        if field.kind == .checkbox || field.kind == .rating { return 112 }

        let sampleDocs = Array(docs.prefix(40))
        let hasInlineTitleThumb = !tableFields.contains(where: { $0.kind == .image })
            && sampleDocs.contains(where: { $0.resolvedCardPreviewMedia(in: collection, fields: allFields) != nil })
        let headerFont = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
        let cellFont = NSFont.systemFont(ofSize: 13, weight: field.isPrimaryTitle ? .semibold : .regular)
        let ctx = store.formulaContext

        var maxW = ceil((field.name as NSString).size(withAttributes: [.font: headerFont]).width) + 44
        for doc in sampleDocs {
            let raw = store.displayString(for: field, on: doc, context: ctx)
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !raw.isEmpty else { continue }
            var w = ceil((raw as NSString).size(withAttributes: [.font: cellFont]).width) + 34
            if field.isPrimaryTitle {
                if hasInlineTitleThumb { w += 48 }
                if doc.isFavorite { w += 18 }
                w += 8
            } else if field.kind == .select {
                w += 20
            }
            if w > maxW {
                maxW = w
            }
        }

        if field.isPrimaryTitle {
            return min(460, max(296, maxW))
        }
        switch field.kind {
        case .integer, .decimal, .currency, .date:
            return min(240, max(136, maxW))
        case .select:
            return min(260, max(152, maxW))
        case .barcode:
            return min(320, max(228, maxW + 76))
        case .url, .email, .multilineText, .codeBlock, .address, .multiSelect:
            return min(420, max(224, maxW))
        default:
            return min(360, max(172, maxW))
        }
    }

    private func memoizedDefaultColumnWidths(
        tableFields: [FieldDefinition],
        docs: [DocumentRecord],
        allFields: [FieldDefinition]
    ) -> [UUID: CGFloat] {
        let key = "\(collection.id.uuidString):\(store.coreStore.dataRevision):\(docs.count):\(docs.first?.id.uuidString ?? ""):\(docs.last?.id.uuidString ?? ""):\(tableFields.map(\.id.uuidString).joined(separator: ","))"
        if widthMemo.key == key {
            return widthMemo.defaultWidths
        }
        var out: [UUID: CGFloat] = [:]
        out.reserveCapacity(tableFields.count)
        for field in tableFields {
            out[field.id] = defaultColumnWidth(for: field, docs: docs, allFields: allFields, tableFields: tableFields)
        }
        widthMemo.key = key
        widthMemo.defaultWidths = out
        return out
    }

    private func resolvedColumnWidths(
        tableFields: [FieldDefinition],
        docs: [DocumentRecord],
        allFields: [FieldDefinition]
    ) -> [UUID: CGFloat] {
        let defaults = memoizedDefaultColumnWidths(tableFields: tableFields, docs: docs, allFields: allFields)
        var out: [UUID: CGFloat] = [:]
        out.reserveCapacity(tableFields.count)
        for field in tableFields {
            let base = customColumnWidths[field.id] ?? defaults[field.id] ?? 172
            let elastic = reduceMotion ? 0 : (columnElasticOffsets[field.id] ?? 0)
            out[field.id] = max(84, base + elastic)
        }
        return out
    }

    private func baseColumnWidth(
        for field: FieldDefinition,
        docs: [DocumentRecord],
        allFields: [FieldDefinition],
        tableFields: [FieldDefinition]
    ) -> CGFloat {
        customColumnWidths[field.id]
            ?? memoizedDefaultColumnWidths(tableFields: tableFields, docs: docs, allFields: allFields)[field.id]
            ?? defaultColumnWidth(for: field, docs: docs, allFields: allFields, tableFields: tableFields)
    }

    private func resolvedColumnWidth(
        for field: FieldDefinition,
        docs: [DocumentRecord],
        allFields: [FieldDefinition],
        tableFields: [FieldDefinition]
    ) -> CGFloat {
        let base = baseColumnWidth(for: field, docs: docs, allFields: allFields, tableFields: tableFields)
        let elastic = reduceMotion ? 0 : (columnElasticOffsets[field.id] ?? 0)
        return max(84, base + elastic)
    }

    var body: some View {
        let allFields = store.activeFields
        let tableFields = allFields.filter {
            guard $0.kind != .secret else { return false }
            if $0.kind == .image {
                return $0.showInTable
            }
            return $0.isPrimaryTitle || $0.showInList || $0.showInDocument
        }
        let docs = store.visibleDocuments
        let selectCandidates = allFields.filter { $0.kind == .select }
        let activeGroupField: FieldDefinition? = {
            if let explicit = groupByFieldOverride {
                guard let chosenID = explicit else { return nil }
                return selectCandidates.first(where: { $0.id == chosenID })
            }
            return CurioTableGroupingResolver.defaultGroupField(in: allFields)
        }()

        VStack(spacing: 0) {
            Color.clear
                .frame(height: CurioTopBarMetrics.height)
                .allowsHitTesting(false)

            MacSampleReadyInlineTipBanner(
                store: store,
                collectionID: collection.id,
                insets: EdgeInsets(top: 6, leading: isSplitMode ? 12 : 16, bottom: 0, trailing: isSplitMode ? 12 : 16)
            )

            if !selectCandidates.isEmpty && !docs.isEmpty {
                HStack(spacing: 8) {
                    Text("Group By")
                        .font(CurioTypography.secondaryMetaMedium)
                        .foregroundStyle(.secondary)

                    Menu {
                        Button {
                            groupByFieldOverride = .some(nil)
                        } label: {
                            HStack {
                                Text("None")
                                if activeGroupField == nil {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                        Divider()
                        ForEach(selectCandidates) { candidate in
                            Button {
                                groupByFieldOverride = .some(candidate.id)
                            } label: {
                                HStack {
                                    Text(candidate.name)
                                    if activeGroupField?.id == candidate.id {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(activeGroupField?.name ?? "None")
                                .font(CurioTypography.sectionHeader)
                            Image(systemName: "chevron.down")
                                .font(CurioTypography.badge)
                                .imageScale(.small)
                        }
                        .foregroundStyle(activeGroupField != nil ? Color.accentColor : Color.secondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            (activeGroupField != nil ? Color.accentColor : Color.primary).opacity(0.10),
                            in: Capsule()
                        )
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()

                    Spacer()
                }
                .padding(.horizontal, isSplitMode ? 14 : 18)
                .padding(.vertical, 7)

                Divider().opacity(0.35)
            }

            if docs.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "tablecells")
                        .font(CurioTypography.emptyStateIcon)
                        .foregroundStyle(.tertiary)
                    Text("No documents in \(collection.name)")
                        .font(CurioTypography.fieldValueMedium)
                        .foregroundStyle(.secondary)
                    Button("New Document") {
                        store.beginNewDocumentSheet(in: collection.id)
                    }
                    .curioGlassButton(prominent: true)
                    .controlSize(.small)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                GeometryReader { geo in
                    let viewportW = max(240, geo.size.width)
                    let viewportH = max(120, geo.size.height)
                    let colWidths = resolvedColumnWidths(tableFields: tableFields, docs: docs, allFields: allFields)
                    let naturalTotalW = tableFields.reduce(CGFloat(0)) { $0 + (colWidths[$1.id] ?? 172) }
                    let canvasWidth = max(viewportW, naturalTotalW)
                    let trailingFillWidth = max(0, viewportW - naturalTotalW)
                    let ctx = store.formulaContext

                    ScrollView(.horizontal) {
                        ScrollView(.vertical) {
                            LazyVStack(alignment: .leading, spacing: 0) {
                                if let groupField = activeGroupField {
                                    let sections = CurioTableGroupingResolver.buildSections(
                                        documents: docs,
                                        groupField: groupField,
                                        options: store.resolvedOptions(for: groupField)
                                    )
                                    ForEach(sections) { section in
                                        HStack(spacing: 7) {
                                            Circle()
                                                .fill(section.colorHex.map { Color(hex: $0) } ?? Color.secondary.opacity(0.5))
                                                .frame(width: 8, height: 8)
                                            Text("\(groupField.name): \(section.title)")
                                                .font(CurioTypography.sectionHeader)
                                                .foregroundStyle(.primary)
                                            Text("\(section.documents.count)")
                                                .font(CurioTypography.badge.monospacedDigit())
                                                .foregroundStyle(.secondary)
                                                .padding(.horizontal, 6.5)
                                                .padding(.vertical, 1.5)
                                                .background(Color.primary.opacity(0.07), in: Capsule())
                                            Spacer()
                                        }
                                        .padding(.horizontal, 14)
                                        .frame(width: canvasWidth, height: 32, alignment: .leading)
                                        .background(Color.primary.opacity(colorScheme == .dark ? 0.075 : 0.042))

                                        ForEach(Array(section.documents.enumerated()), id: \.element.id) { rowIndex, doc in
                                            tableDataRow(
                                                rowIndex: rowIndex,
                                                doc: doc,
                                                tableFields: tableFields,
                                                allFields: allFields,
                                                colWidths: colWidths,
                                                context: ctx,
                                                canvasWidth: canvasWidth,
                                                trailingFillWidth: trailingFillWidth
                                            )
                                        }
                                    }
                                } else {
                                    ForEach(Array(docs.enumerated()), id: \.element.id) { rowIndex, doc in
                                        tableDataRow(
                                            rowIndex: rowIndex,
                                            doc: doc,
                                            tableFields: tableFields,
                                            allFields: allFields,
                                            colWidths: colWidths,
                                            context: ctx,
                                            canvasWidth: canvasWidth,
                                            trailingFillWidth: trailingFillWidth
                                        )
                                    }
                                }
                            }
                            .frame(width: canvasWidth, alignment: .topLeading)
                        }
                        .frame(width: canvasWidth, height: viewportH)
                        .curioFluidScroll(
                            axes: .vertical,
                            edges: [.top, .bottom],
                            edgeBlurLength: 34,
                            initialHeaderHeight: 36
                        ) {
                            VStack(spacing: 0) {
                                HStack(spacing: 0) {
                                    ForEach(Array(tableFields.enumerated()), id: \.element.id) { idx, f in
                                        let isLast = (idx == tableFields.count - 1)
                                        let width = (colWidths[f.id] ?? 172) + (isLast ? trailingFillWidth : 0)
                                        tableColumnHeaderCell(field: f, displayWidth: width, docs: docs, allFields: allFields, tableFields: tableFields)
                                    }
                                }
                                .frame(width: canvasWidth, height: 35, alignment: .leading)

                                Rectangle()
                                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.06))
                                    .frame(width: canvasWidth, height: 1)
                            }
                            .frame(width: canvasWidth, height: 36, alignment: .leading)
                        }
                    }
                    .curioFluidScroll(
                        axes: .horizontal,
                        edges: [.leading, .trailing],
                        edgeBlurLength: 34
                    )
                }
            }
        }
        .ignoresSafeArea(.container, edges: .top)
    }

    @ViewBuilder
    private func tableDataRow(
        rowIndex: Int,
        doc: DocumentRecord,
        tableFields: [FieldDefinition],
        allFields: [FieldDefinition],
        colWidths: [UUID: CGFloat],
        context ctx: FormulaEvaluationContext,
        canvasWidth: CGFloat,
        trailingFillWidth: CGFloat
    ) -> some View {
        let selected = store.selectedDocumentIDs.contains(doc.id)

        InlineTableHoverRowContainer(
            selected: selected,
            isEvenRow: rowIndex.isMultiple(of: 2),
            canvasWidth: canvasWidth
        ) {
            HStack(spacing: 0) {
                ForEach(Array(tableFields.enumerated()), id: \.element.id) { idx, f in
                    let isLast = (idx == tableFields.count - 1)
                    let colW = (colWidths[f.id] ?? 172) + (isLast ? trailingFillWidth : 0)
                    tableBodyCell(
                        field: f,
                        document: doc,
                        allFields: allFields,
                        context: ctx,
                        width: colW
                    )
                }
            }
        }
        .onTapGesture {
            if (NSApp.currentEvent?.clickCount ?? 1) >= 2 {
                onEditDocument(doc.id)
            } else {
                onSelectDocument(doc.id)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction {
            onSelectDocument(doc.id)
        }
        .contextMenu {
            documentContextMenu(doc)
        }

        Divider()
            .opacity(0.32)
            .frame(width: canvasWidth)
    }

    @ViewBuilder
    private func tableColumnHeaderCell(
        field f: FieldDefinition,
        displayWidth: CGFloat,
        docs: [DocumentRecord],
        allFields: [FieldDefinition],
        tableFields: [FieldDefinition]
    ) -> some View {
        let isSorted = (store.activeSortFieldID == f.id)
        let isNumericAligned = (f.kind == .integer || f.kind == .decimal || f.kind == .currency)

        HStack(spacing: 0) {
            Button {
                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                    if store.activeSortFieldID == f.id {
                        store.sortAscending.toggle()
                    } else {
                        store.activeSortFieldID = f.id
                        store.sortAscending = true
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    if isNumericAligned {
                        Spacer(minLength: 4)
                    }
                    Text(f.name)
                        .font(CurioTypography.sectionHeader)
                        .foregroundStyle(isSorted ? .primary : .secondary)
                        .lineLimit(1)
                    if isSorted {
                        Image(systemName: "chevron.up")
                            .font(CurioTypography.badge)
                            .imageScale(.small)
                            .rotationEffect(.degrees(store.sortAscending ? 0 : 180))
                            .foregroundStyle(Color.accentColor)
                            .transition(.scale(scale: 0.75).combined(with: .opacity))
                    }
                    if !isNumericAligned {
                        Spacer(minLength: 4)
                    }
                }
                .padding(.horizontal, 12)
                .frame(width: max(44, displayWidth - 8), height: 34)
                .contentShape(Rectangle())
            }
            .curioInteractiveRowStyle(cornerRadius: 6, horizontalInset: 2, verticalInset: 2)
            .accessibilityLabel("Sort by \(f.name)")

            let isDividerActive = hoveringDividerFieldID == f.id || activeDraggingFieldID == f.id
            let colTension = columnBoundaryTensions[f.id] ?? 0
            ZStack {
                CurioSeparatorBoundaryFadeOverlay(tension: colTension)
                    .frame(height: 34)
                Rectangle()
                    .fill(isDividerActive ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.08))
                    .frame(width: isDividerActive ? 2 : 1, height: 18)
                    .animation(CurioMotion.hoverAnimation, value: isDividerActive)
                Color.clear
                    .frame(width: 8, height: 34)
                    .contentShape(Rectangle())
            }
            .frame(width: 8, height: 34)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Resize \(f.name) column")
            .accessibilityValue("\(Int(displayWidth.rounded())) points")
            .accessibilityAdjustableAction { direction in
                let curBase = baseColumnWidth(for: f, docs: docs, allFields: allFields, tableFields: tableFields)
                let step: CGFloat = (direction == .increment) ? 16 : -16
                let next = min(560, max(84, curBase + step))
                customColumnWidths[f.id] = next
            }
            .onHover { hovering in
                if hovering {
                    hoveringDividerFieldID = f.id
                    tableResizeCursor.setHovering(true)
                } else if hoveringDividerFieldID == f.id {
                    hoveringDividerFieldID = nil
                    tableResizeCursor.setHovering(false)
                }
            }
            .onDisappear {
                if hoveringDividerFieldID == f.id || activeDraggingFieldID == f.id {
                    hoveringDividerFieldID = nil
                    activeDraggingFieldID = nil
                    tableResizeCursor.tearDown()
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0.5, coordinateSpace: .global)
                    .onChanged { val in
                        tableResizeCursor.updateDrag()
                        let curBase = baseColumnWidth(for: f, docs: docs, allFields: allFields, tableFields: tableFields)
                        let start = resizeDragStartWidth ?? curBase
                        let rubber = CurioSplitRubberBand.resolve(
                            proposed: start + val.translation.width,
                            minBound: 84,
                            maxBound: 560,
                            maxOvershoot: 8.0,
                            resistanceScale: 50.0
                        )
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            if resizeDragStartWidth == nil {
                                resizeDragStartWidth = start
                                activeDraggingFieldID = f.id
                            }
                            customColumnWidths[f.id] = rubber.clampedBase
                            columnElasticOffsets[f.id] = rubber.elasticOffset
                            columnBoundaryTensions[f.id] = rubber.normalizedTension
                        }
                    }
                    .onEnded { _ in
                        tableResizeCursor.endDrag()
                        let settled = (baseColumnWidth(for: f, docs: docs, allFields: allFields, tableFields: tableFields) * 2.0).rounded() / 2.0
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            resizeDragStartWidth = nil
                            activeDraggingFieldID = nil
                            customColumnWidths[f.id] = settled
                        }
                        if abs(columnElasticOffsets[f.id] ?? 0) > 0.05 || abs(columnBoundaryTensions[f.id] ?? 0) > 0.01 {
                            CurioMotion.performSeparatorBounce(reduceMotion: reduceMotion) {
                                columnElasticOffsets[f.id] = 0
                                columnBoundaryTensions[f.id] = 0
                            }
                        } else {
                            columnElasticOffsets[f.id] = 0
                            columnBoundaryTensions[f.id] = 0
                        }
                    }
            )
        }
        .frame(width: displayWidth, height: 34)
    }

    @ViewBuilder
    private func tableBodyCell(
        field f: FieldDefinition,
        document doc: DocumentRecord,
        allFields: [FieldDefinition],
        context ctx: FormulaEvaluationContext,
        width: CGFloat
    ) -> some View {
        let isVis = FormulaAndSummaryEngine.isFieldConditionallyVisible(
            f,
            on: doc,
            collectionFields: allFields,
            context: ctx
        )
        let isEmpty = !isVis || store.coreStore.isFieldValueEmpty(f, on: doc, context: ctx)
        let hideEmptyCell = !f.isPrimaryTitle && f.configuration.hideIfEmpty && isEmpty
        let isNumericAligned = (f.kind == .integer || f.kind == .decimal || f.kind == .currency)

        HStack(spacing: 9) {
            if !isVis || hideEmptyCell {
                EmptyView()
            } else if !isEmpty,
                      let linkedItems = store.resolvedLinkedDocumentItems(for: f, on: doc, context: ctx),
                      !linkedItems.isEmpty {
                CurioRelatedDocumentLinksInlineView(
                    items: linkedItems,
                    fontSize: 12.5,
                    fontWeight: .regular,
                    allowMultipleLines: false,
                    maxVisibleItems: 3
                ) { targetID in
                    store.navigateToDocument(id: targetID)
                }
            } else if f.kind == .checkbox {
                let checked: Bool = {
                    if case .boolean(let b) = doc.values[f.id] { return b }
                    return false
                }()
                CurioAnimatedCheckboxGlyph(
                    isChecked: checked,
                    font: CurioTypography.fieldValueMedium,
                    checkedColor: .blue,
                    uncheckedColor: Color.secondary.opacity(0.45)
                )
            } else if f.kind == .select {
                let text = store.displayString(for: f, on: doc, context: ctx)
                if !text.isEmpty {
                    let matchedHex = store.resolvedOptions(for: f)
                        .first(where: { $0.name == text })?.colorHex ?? "#007AFF"
                    Text(text)
                        .font(CurioTypography.secondaryMetaMedium)
                        .foregroundStyle(Color.curioAccessibleForeground(hex: matchedHex, colorScheme: colorScheme))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(
                            Color(hex: matchedHex).opacity(colorScheme == .dark ? 0.22 : 0.13),
                            in: Capsule()
                        )
                        .lineLimit(1)
                }
            } else if f.kind == .image {
                if case .media(let mediaRef) = doc.values[f.id] {
                    VaultThumbnailImage(
                        mediaRef: mediaRef,
                        vault: store.mediaVault,
                        preferOriginal: false,
                        contentMode: .fill
                    )
                    .frame(width: 38, height: 38)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.65)
                    )
                } else if case .text(let rawSource) = doc.values[f.id],
                          FieldValue.normalizedRemoteImageURL(from: rawSource) != nil {
                    if store.coreStore.isHydratingRemoteImages(in: doc.collectionID) {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: CurioPrivacyPolicy.shared.isOfflineModeEnabled ? "wifi.slash" : "photo.badge.arrow.down")
                            .font(CurioTypography.secondaryMetaMedium)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("—")
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(Color.secondary.opacity(0.45))
                }
            } else if f.kind == .attachment {
                if case .media(let mediaRef) = doc.values[f.id] {
                    HStack(spacing: 5) {
                        Image(systemName: mediaRef.attachmentSymbolName)
                            .font(CurioTypography.captionMetaMedium)
                            .foregroundStyle(.secondary)
                        Text(mediaRef.originalFilename)
                            .font(CurioTypography.fieldValue)
                            .foregroundStyle(Color.primary.opacity(0.9))
                            .lineLimit(1)
                    }
                } else {
                    Text("—")
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(Color.secondary.opacity(0.45))
                }
            } else if f.kind == .barcode {
                let rawCode = (doc.values[f.id]?.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if rawCode.isEmpty {
                    Text("—")
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(Color.secondary.opacity(0.45))
                } else {
                    CurioTableBarcodeCellBadgeView(
                        payload: rawCode,
                        symbology: f.configuration.barcodeSymbology
                    )
                }
            } else if f.kind == .rating {
                let stars: Int = {
                    if case .integer(let r) = doc.values[f.id] { return max(0, min(5, Int(r))) }
                    return 0
                }()
                if stars > 0 {
                    HStack(spacing: 2) {
                        ForEach(0..<stars, id: \.self) { _ in
                            Image(systemName: "star.fill")
                                .font(CurioTypography.captionMeta)
                                .foregroundStyle(Color(hex: "#FF9F0A"))
                        }
                    }
                }
            } else {
                let rawDisplay = isEmpty ? "" : store.displayString(for: f, on: doc, context: ctx)
                let display = rawDisplay.isEmpty ? "—" : rawDisplay
                let isPlaceholder = rawDisplay.isEmpty
                if isNumericAligned {
                    Spacer(minLength: 4)
                    Text(display)
                        .font(CurioTypography.fieldValue.monospacedDigit())
                        .foregroundStyle(isPlaceholder ? Color.secondary.opacity(0.45) : Color.primary.opacity(0.9))
                        .lineLimit(1)
                } else {
                    if f.isPrimaryTitle,
                       !allFields.contains(where: { $0.kind == .image && $0.showInTable }),
                       let previewMedia = doc.resolvedCardPreviewMedia(in: collection, fields: allFields) {
                        VaultThumbnailImage(
                            mediaRef: previewMedia,
                            vault: store.mediaVault,
                            preferOriginal: false,
                            contentMode: .fill
                        )
                        .frame(width: 38, height: 38)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                        )
                    }
                    Text(display)
                        .font(f.isPrimaryTitle ? CurioTypography.rowTitleSelected : CurioTypography.rowTitle)
                        .foregroundStyle(isPlaceholder ? Color.secondary.opacity(0.45) : (f.isPrimaryTitle ? Color.primary : Color.primary.opacity(0.86)))
                        .lineLimit(1)
                    if f.isPrimaryTitle && doc.isFavorite {
                        Image(systemName: "pin.fill")
                            .font(CurioTypography.captionMeta)
                            .foregroundStyle(Color.blue)
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .frame(minHeight: 48)
        .frame(width: width, alignment: isNumericAligned ? .trailing : .leading)
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.05 : 0.035))
                .frame(width: 1)
        }
    }
}

// MARK: - Native Apple Reminders-Style Column Board View (Pinned Lane Headers + Clamped Scroll)

struct InlineWorkspaceKanbanPane<ContextMenuContent: View>: View {
    @Bindable var store: WorkspaceStore
    let collection: CollectionSchema
    let isSplitMode: Bool
    var onSelectDocument: (UUID) -> Void
    var onEditDocument: (UUID) -> Void
    @ViewBuilder var documentContextMenu: (DocumentRecord) -> ContextMenuContent

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let allFields = store.activeFields
        let visibleFields = allFields.filter { $0.kind != .secret }
        let docs = store.visibleDocuments
        let boardCandidates = allFields.filter { $0.kind == .select || $0.kind == .checkbox }
        let boardField = boardCandidates.first(where: { $0.id == store.activeKanbanFieldID }) ?? boardCandidates.first

        VStack(spacing: 0) {
            Color.clear
                .frame(height: CurioTopBarMetrics.height)
                .allowsHitTesting(false)

            MacSampleReadyInlineTipBanner(
                store: store,
                collectionID: collection.id,
                insets: EdgeInsets(top: 6, leading: isSplitMode ? 14 : 18, bottom: 6, trailing: isSplitMode ? 14 : 18)
            )

            Divider().opacity(0.5)

            if let boardField {
                if boardCandidates.count > 1 {
                    HStack(spacing: 8) {
                        Text("Group By")
                            .font(CurioTypography.secondaryMetaMedium)
                            .foregroundStyle(.secondary)

                        Menu {
                            ForEach(boardCandidates) { candidate in
                                Button {
                                    store.activeKanbanFieldID = candidate.id
                                } label: {
                                    HStack {
                                        Text(candidate.name)
                                        if candidate.id == boardField.id {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(boardField.name)
                                    .font(CurioTypography.sectionHeader)
                                Image(systemName: "chevron.down")
                                    .font(CurioTypography.badge)
                                    .imageScale(.small)
                            }
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color.accentColor.opacity(0.11), in: Capsule())
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()

                        Spacer()
                    }
                    .padding(.horizontal, isSplitMode ? 14 : 18)
                    .padding(.vertical, 8)

                    Divider().opacity(0.35)
                }

                let lanes: [(title: String, colorHex: String?)] = {
                    if boardField.kind == .checkbox {
                        return [("Checked", "#34C759"), ("Unchecked", "#8E8E93")]
                    }
                    let opts = store.resolvedOptions(for: boardField).map { ($0.name, Optional($0.colorHex)) }
                    return opts + [("Uncategorized", nil)]
                }()

                let docsByLane: [String: [DocumentRecord]] = {
                    var grouped: [String: [DocumentRecord]] = [:]
                    for doc in docs {
                        let key: String
                        if boardField.kind == .checkbox {
                            let checked: Bool = {
                                if case .boolean(let b) = doc.values[boardField.id] { return b }
                                return false
                            }()
                            key = checked ? "Checked" : "Unchecked"
                        } else {
                            let raw = doc.values[boardField.id]?.stringValue ?? ""
                            key = raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Uncategorized" : raw
                        }
                        grouped[key, default: []].append(doc)
                    }
                    return grouped
                }()

                GeometryReader { geo in
                    let laneMaxHeight = max(160, geo.size.height - 24)

                    ScrollView(.horizontal) {
                        HStack(alignment: .top, spacing: 14) {
                            ForEach(lanes, id: \.title) { lane in
                                let colDocs = docsByLane[lane.title] ?? []

                                if lane.title != "Uncategorized" || !colDocs.isEmpty {
                                    kanbanColumnView(
                                        lane: lane,
                                        documents: colDocs,
                                        visibleFields: visibleFields,
                                        boardField: boardField,
                                        maxColumnHeight: laneMaxHeight
                                    )
                                }
                            }
                        }
                        .padding(.horizontal, isSplitMode ? 14 : 18)
                        .padding(.vertical, 12)
                    }
                    .curioClampedScroll(axes: .horizontal)
                }
            } else {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "rectangle.split.3x1")
                        .font(CurioTypography.emptyStateIcon)
                        .foregroundStyle(.tertiary)
                    Text("Add a Single-Select or Checkbox field in Fields to group documents into Board columns.")
                        .font(CurioTypography.rowTitle)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                    Button("Manage Fields…") {
                        store.openFieldsInEditMode = true
                        store.showSchemaDesignerSheet = true
                    }
                    .curioGlassButton(prominent: true)
                    .controlSize(.small)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .ignoresSafeArea(.container, edges: .top)
    }

    @ViewBuilder
    private func kanbanColumnView(
        lane: (title: String, colorHex: String?),
        documents colDocs: [DocumentRecord],
        visibleFields: [FieldDefinition],
        boardField: FieldDefinition,
        maxColumnHeight: CGFloat
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Pinned Lane Header (stays fixed at top of lane)
            HStack(spacing: 7) {
                Circle()
                    .fill(lane.colorHex.map { Color(hex: $0) } ?? Color.secondary.opacity(0.5))
                    .frame(width: 8.5, height: 8.5)

                Text(lane.title)
                    .font(CurioTypography.rowTitleSemibold)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text("\(colDocs.count)")
                    .font(CurioTypography.badge.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06), in: Capsule())
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Divider().opacity(0.4)

            if colDocs.isEmpty {
                Text("No items")
                    .font(CurioTypography.secondaryMeta)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 22)
            } else {
                ScrollView(.vertical) {
                    LazyVStack(spacing: 8) {
                        ForEach(colDocs) { doc in
                            kanbanCardView(
                                doc: doc,
                                visibleFields: visibleFields,
                                excludingBoardFieldID: boardField.id
                            )
                        }
                    }
                    .padding(10)
                }
                .curioClampedScroll(axes: .vertical)
            }
        }
        .frame(width: 264)
        .frame(maxHeight: maxColumnHeight, alignment: .top)
        .fixedSize(horizontal: false, vertical: colDocs.count <= 3)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.028))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.06), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func kanbanCardView(
        doc: DocumentRecord,
        visibleFields: [FieldDefinition],
        excludingBoardFieldID: UUID
    ) -> some View {
        let selected = store.selectedDocumentIDs.contains(doc.id)
        let previewMedia = doc.resolvedCardPreviewMedia(in: collection, fields: visibleFields)
        let previewAddress = (previewMedia == nil) ? doc.resolvedCardPreviewAddress(in: collection, fields: visibleFields) : nil
        let ctx = store.formulaContext
        let extraSummaryFields = visibleFields.filter {
            $0.id != excludingBoardFieldID
                && store.coreStore.shouldDisplayFieldInList($0, on: doc, collectionFields: visibleFields, context: ctx)
        }

        InlineKanbanHoverCardContainer(selected: selected) {
            VStack(alignment: .leading, spacing: 7) {
                if let previewMedia {
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: 118)
                        .overlay {
                            VaultThumbnailImage(
                                mediaRef: previewMedia,
                                vault: store.mediaVault,
                                preferOriginal: false,
                                contentMode: .fill
                            )
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.65)
                        )
                } else if let previewAddress {
                    GeometryReader { proxy in
                        CurioCardMapPreviewStage(
                            addressValue: previewAddress,
                            accentHex: collection.accentHex,
                            stageSize: CGSize(width: max(1, proxy.size.width), height: 118)
                        )
                    }
                    .frame(height: 118)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.65)
                    )
                }

                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(doc.primaryTitle(fields: visibleFields))
                        .font(CurioTypography.rowTitleSemibold)
                        .foregroundStyle(.primary)
                        .lineLimit(2)

                    Spacer(minLength: 0)

                    if doc.isFavorite {
                        Image(systemName: "pin.fill")
                            .font(CurioTypography.captionMeta)
                            .imageScale(.small)
                            .foregroundStyle(Color(hex: "#FF9500"))
                    }
                }

                if !extraSummaryFields.isEmpty {
                    VStack(alignment: .leading, spacing: 2.5) {
                        ForEach(extraSummaryFields) { mf in
                            let isEmpty = store.coreStore.isFieldValueEmpty(mf, on: doc, context: ctx)
                            let formatted = isEmpty ? "—" : store.displayString(for: mf, on: doc, context: ctx)
                            let lineText = mf.configuration.showCaptionInList ? "\(mf.name): \(formatted)" : formatted
                            Text(lineText)
                                .font(CurioTypography.secondaryMeta)
                                .foregroundStyle(isEmpty ? .tertiary : .secondary)
                                .lineLimit(mf.configuration.multipleLinesInList ? 2 : 1)
                        }
                    }
                }
            }
        }
        .onTapGesture {
            if (NSApp.currentEvent?.clickCount ?? 1) >= 2 {
                onEditDocument(doc.id)
            } else {
                onSelectDocument(doc.id)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction {
            onSelectDocument(doc.id)
        }
        .contextMenu {
            documentContextMenu(doc)
        }
    }
}

// MARK: - Dedicated Popup Modal Sheet for Collection Charts (`⇧⌘4` / Toolbar / `⋯ → Charts…`)

public struct CollectionChartsSheet: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        let col = store.activeCollection
        let docCount = store.visibleDocuments.count

        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    store.showChartsSheet = false
                    dismiss()
                } label: {
                    CurioMacToolbarIcon("xmark")
                        .frame(width: 24, height: 24)
                }
                .curioGlassButton(shape: .circle)
                .help("Close")
                .accessibilityLabel("Close")
                .keyboardShortcut(.cancelAction)

                if let col {
                    Image(systemName: col.iconName)
                        .font(CurioTypography.sheetTitle)
                        .foregroundStyle(Color.curioAccessibleForeground(hex: col.accentHex, colorScheme: colorScheme))
                        .frame(width: 28, height: 28)
                        .background(Color(hex: col.accentHex).opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(col.map { "\($0.name) — Charts" } ?? "Collection Charts")
                        .font(CurioTypography.sheetTitle)
                        .foregroundStyle(.primary)
                    Text("\(docCount) \(docCount == 1 ? "document" : "documents")")
                        .font(CurioTypography.secondaryMeta.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            Divider()

            CollectionChartsView(store: store)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 720, idealWidth: 940, minHeight: 480, idealHeight: 620)
        .onAppear {
            store.notifyTutorialChartsSheetVisibilityChanged(isOpen: true)
        }
        .onDisappear {
            store.notifyTutorialChartsSheetVisibilityChanged(isOpen: false)
        }
    }
}
