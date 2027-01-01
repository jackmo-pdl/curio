import AppIntents
import AppKit
import CurioCore
import SwiftUI
import TipKit
import UniformTypeIdentifiers

extension MainWorkspaceView {
    // MARK: - Interactive Sidebar & Column Resize Dividers (Rubber-Band Bounce + Zero-Blink Cursor Lock)

    func fireSeparatorLimitHapticIfNeeded(wasAtLimit: Bool, isAtLimit: Bool) {
        guard !wasAtLimit && isAtLimit else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastSeparatorBoundaryHapticTime > 0.24 {
            lastSeparatorBoundaryHapticTime = now
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
    }

    func sidebarResizeHandle(windowWidth: CGFloat, currentSidebarWidth: CGFloat) -> some View {
        let isActive = isHoveringSidebarResizeHandle || sidebarDragStartWidth != nil
        let tensionMag = min(1.0, abs(sidebarBoundaryTension))
        let resolveMaxSidebarWidth: () -> CGFloat = {
            let splitFitsAtMin = (windowWidth - CurioTopBarMetrics.sidebarMinWidth)
                >= (CurioTopBarMetrics.listColumnMinWidth + 8 + CurioTopBarMetrics.detailColumnMinWidth)
            let preserveSplit = splitFitsAtMin
                && store.isInspectorVisible
                && store.primarySelectedDocument != nil
                && !isDocumentListCollapsedByUser
                && (!store.isActiveCollectionWideInlineMode || (store.activeInlineMode == .gallery && store.isViewingDocumentFromGallery))
            return maxAllowedSidebarWidth(for: windowWidth, preservingSplit: preserveSplit)
        }

        return ZStack {
            CurioSeparatorBoundaryFadeOverlay(tension: sidebarBoundaryTension)

            Rectangle()
                .fill(Color.accentColor.opacity((isActive || tensionMag > 0.01) ? (0.42 - 0.14 * Double(tensionMag)) : 0))
                .frame(width: 2)
                .animation(CurioMotion.hoverAnimation, value: isActive)
            Color.clear
                .frame(width: 10)
                .contentShape(Rectangle())
        }
        .padding(.top, CurioTopBarMetrics.height)
        .ignoresSafeArea(.container, edges: .bottom)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Resize sidebar column")
        .accessibilityValue("\(Int(currentSidebarWidth.rounded())) points")
        .accessibilityAdjustableAction { direction in
            let maxAllowed = resolveMaxSidebarWidth()
            let step: CGFloat = (direction == .increment) ? 16 : -16
            let current = min(maxAllowed, max(CurioTopBarMetrics.sidebarMinWidth, activeSidebarWidthState))
            let next = min(maxAllowed, max(CurioTopBarMetrics.sidebarMinWidth, current + step))
            setSidebarWidthState(next)
        }
        .onHover { hovering in
            isHoveringSidebarResizeHandle = hovering
            sidebarResizeCursor.setHovering(hovering)
        }
        .onDisappear {
            isHoveringSidebarResizeHandle = false
            sidebarResizeCursor.tearDown()
        }
        .gesture(
            DragGesture(minimumDistance: 0.5, coordinateSpace: .named("curioWorkspaceSplit"))
                .onChanged { value in
                    sidebarResizeCursor.updateDrag()
                    let start = sidebarDragStartWidth ?? activeSidebarWidthState
                    let maxAllowed = resolveMaxSidebarWidth()
                    let rawProposed = start + value.translation.width
                    let rubber = CurioSplitRubberBand.resolve(
                        proposed: rawProposed,
                        minBound: CurioTopBarMetrics.sidebarMinWidth,
                        maxBound: maxAllowed,
                        maxOvershoot: 12.0,
                        resistanceScale: 52.0
                    )
                    let wasAtLimit = abs(sidebarBoundaryTension) > 0.02
                    let isAtLimit = abs(rubber.normalizedTension) > 0.02
                    fireSeparatorLimitHapticIfNeeded(wasAtLimit: wasAtLimit, isAtLimit: isAtLimit)

                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        if sidebarDragStartWidth == nil {
                            sidebarDragStartWidth = start
                        }
                        if abs(activeSidebarWidthState - rubber.clampedBase) >= 0.04 {
                            setSidebarWidthState(rubber.clampedBase)
                        }
                        sidebarElasticOffset = rubber.elasticOffset
                        sidebarBoundaryTension = rubber.normalizedTension
                    }
                }
                .onEnded { _ in
                    sidebarResizeCursor.endDrag()
                    let settled = (activeSidebarWidthState * 2.0).rounded() / 2.0
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        sidebarDragStartWidth = nil
                        setSidebarWidthState(settled)
                    }
                    if abs(sidebarElasticOffset) > 0.05 || abs(sidebarBoundaryTension) > 0.01 {
                        CurioMotion.performSeparatorBounce(reduceMotion: reduceMotion) {
                            sidebarElasticOffset = 0
                            sidebarBoundaryTension = 0
                        }
                    } else {
                        sidebarElasticOffset = 0
                        sidebarBoundaryTension = 0
                    }
                }
        )
    }

    var documentListReopenEdgeHandle: some View {
        ZStack(alignment: .leading) {
            Rectangle()
                .fill(Color.accentColor.opacity(reopenEdgeDragActive ? 0.5 : 0))
                .frame(width: 2)
                .animation(CurioMotion.hoverAnimation, value: reopenEdgeDragActive)
            Color.clear
                .frame(width: 10)
                .padding(.top, CurioTopBarMetrics.height)
                .contentShape(Rectangle())
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Reopen document list column")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            CurioMotion.perform(reduceMotion: reduceMotion) {
                isDocumentListCollapsedByUser = false
                if activeListWidthState < CurioTopBarMetrics.listColumnMinWidth {
                    setListWidthState(CurioTopBarMetrics.listColumnDefaultWidth)
                }
            }
        }
        .onHover { hovering in
            reopenEdgeDragActive = hovering
            reopenEdgeCursor.setHovering(hovering)
        }
        .onDisappear {
            reopenEdgeDragActive = false
            reopenEdgeCursor.tearDown()
        }
        .gesture(
            DragGesture(minimumDistance: 8, coordinateSpace: .named("curioWorkspaceSplit"))
                .onChanged { value in
                    reopenEdgeCursor.updateDrag()
                    if value.translation.width > 36 && isDocumentListCollapsedByUser {
                        reopenEdgeCursor.endDrag()
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        CurioMotion.perform(reduceMotion: reduceMotion) {
                            isDocumentListCollapsedByUser = false
                            setListWidthState(max(CurioTopBarMetrics.listColumnMinWidth, value.translation.width))
                        }
                    }
                }
                .onEnded { _ in
                    reopenEdgeCursor.endDrag()
                }
        )
    }

    func columnResizeHandle(rightWidth: CGFloat, currentListWidth: CGFloat) -> some View {
        let isActive = isHoveringResizeHandle || dragStartWidth != nil
        let tensionMag = min(1.0, abs(columnBoundaryTension))

        return ZStack {
            CurioSeparatorBoundaryFadeOverlay(tension: columnBoundaryTension)
                .padding(.top, CurioTopBarMetrics.height)

            Rectangle()
                .fill(
                    isActive || tensionMag > 0.01
                        ? Color.accentColor.opacity(0.44 - 0.14 * Double(tensionMag))
                        : Color.primary.opacity(colorScheme == .dark ? 0.22 : 0.14)
                )
                .frame(width: isActive || tensionMag > 0.01 ? 2 : 1)
                .animation(CurioMotion.hoverAnimation, value: isActive)
                .background(CurioToolbarIdentifierProbe(id: "curio.workspace.splitDivider"))
            Color.clear
                .frame(width: 10)
                .padding(.top, CurioTopBarMetrics.height)
                .contentShape(Rectangle())
        }
        .frame(width: 8)
        .ignoresSafeArea(.container, edges: [.top, .bottom])
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("curio.workspace.splitDivider")
        .accessibilityLabel("Resize document list column")
        .accessibilityValue("\(Int(currentListWidth.rounded())) points")
        .accessibilityAdjustableAction { direction in
            let colBounds = effectiveListColumnBounds(in: rightWidth)
            let step: CGFloat = (direction == .increment) ? 16 : -16
            let currentBase = isGallerySplitContext ? activeGalleryWidthState : activeListWidthState
            let clampedCurrent = min(colBounds.maxWidth, max(colBounds.minWidth, currentBase))
            let next = min(colBounds.maxWidth, max(colBounds.minWidth, clampedCurrent + step))
            if isGallerySplitContext {
                setGalleryWidthState(next)
            } else {
                setListWidthState(next)
            }
        }
        .onHover { hovering in
            isHoveringResizeHandle = hovering
            columnResizeCursor.setHovering(hovering)
        }
        .onDisappear {
            isHoveringResizeHandle = false
            columnResizeCursor.tearDown()
        }
        .gesture(
            DragGesture(minimumDistance: 0.5, coordinateSpace: .named("curioWorkspaceSplit"))
                .onChanged { value in
                    columnResizeCursor.updateDrag()
                    let currentBase = isGallerySplitContext ? activeGalleryWidthState : activeListWidthState
                    let colBounds = effectiveListColumnBounds(in: rightWidth)
                    let minListW = colBounds.minWidth
                    let dynamicUpper = colBounds.maxWidth
                    let clampedCurrentBase = min(dynamicUpper, max(minListW, currentBase))
                    let start = dragStartWidth ?? clampedCurrentBase
                    let rawProposed = start + value.translation.width

                    let rubber = CurioSplitRubberBand.resolve(
                        proposed: rawProposed,
                        minBound: minListW,
                        maxBound: dynamicUpper,
                        maxOvershoot: 14.0,
                        resistanceScale: 55.0
                    )
                    let wasAtLimit = abs(columnBoundaryTension) > 0.02
                    let isAtLimit = abs(rubber.normalizedTension) > 0.02
                    fireSeparatorLimitHapticIfNeeded(wasAtLimit: wasAtLimit, isAtLimit: isAtLimit)

                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        if dragStartWidth == nil {
                            dragStartWidth = start
                        }
                        if abs(currentBase - rubber.clampedBase) >= 0.04 {
                            if isGallerySplitContext {
                                setGalleryWidthState(rubber.clampedBase)
                            } else {
                                setListWidthState(rubber.clampedBase)
                            }
                        }
                        columnElasticOffset = rubber.elasticOffset
                        columnBoundaryTension = rubber.normalizedTension
                    }
                }
                .onEnded { _ in
                    columnResizeCursor.endDrag()
                    let currentTarget = isGallerySplitContext ? activeGalleryWidthState : activeListWidthState
                    let settled = (currentTarget * 2.0).rounded() / 2.0
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        dragStartWidth = nil
                        if isGallerySplitContext {
                            setGalleryWidthState(settled)
                        } else {
                            setListWidthState(settled)
                        }
                    }
                    if abs(columnElasticOffset) > 0.05 || abs(columnBoundaryTension) > 0.01 {
                        CurioMotion.performSeparatorBounce(reduceMotion: reduceMotion) {
                            columnElasticOffset = 0
                            columnBoundaryTension = 0
                        }
                    } else {
                        columnElasticOffset = 0
                        columnBoundaryTension = 0
                    }
                }
        )
    }

    // MARK: - Rich Document Context Menu (`v5_04.png`)

    @ViewBuilder
    func documentRichContextMenuItems(for doc: DocumentRecord, showCollectionJump: Bool) -> some View {
        let docCol = store.collections.first(where: { $0.id == doc.collectionID })
        let isNote = docCol?.containerKind.isNoteContainer == true
        let otherUnlockedCols = store.collections.filter { target in
            guard target.id != doc.collectionID, store.isCollectionUnlocked(target) else { return false }
            return isNote ? target.containerKind.isNoteContainer : target.containerKind == .collection
        }

        if showCollectionJump, let docCol {
            Button {
                store.selectCollection(docCol.id, selectingDocumentID: doc.id)
            } label: {
                Label("Show in \(docCol.name)", systemImage: docCol.iconName)
            }
            Divider()
        }

        Button {
            store.toggleFavorite(docID: doc.id)
        } label: {
            Label(
                doc.isFavorite ? (isNote ? "Unpin Note" : "Unpin Document") : (isNote ? "Pin Note" : "Pin Document"),
                systemImage: doc.isFavorite ? "pin.slash" : "pin"
            )
        }

        if isNote {
            let latestDoc = store.documentsByID[doc.id] ?? doc
            let currentTags = store.coreStore.readNotePayload(for: latestDoc).tags
            let customTags = currentTags.filter { tag in
                !NotesCollectionSpec.defaultTagPresets.contains(where: { $0.name.caseInsensitiveCompare(tag) == .orderedSame })
            }

            Menu {
                ForEach(NotesCollectionSpec.defaultTagPresets) { opt in
                    let isApplied = currentTags.contains(where: { $0.caseInsensitiveCompare(opt.name) == .orderedSame })
                    Button {
                        MacNoteToolbarControlsCluster.toggleNoteTag(opt.name, for: latestDoc, in: store)
                    } label: {
                        if isApplied {
                            Label(opt.name, systemImage: "checkmark")
                        } else {
                            Text(opt.name)
                        }
                    }
                }

                if !customTags.isEmpty {
                    Divider()
                    ForEach(customTags, id: \.self) { custom in
                        Button {
                            MacNoteToolbarControlsCluster.toggleNoteTag(custom, for: latestDoc, in: store)
                        } label: {
                            Label("#\(custom)", systemImage: "checkmark")
                        }
                    }
                }
            } label: {
                Label(
                    currentTags.isEmpty ? "Tags" : "Tags (\(currentTags.count))",
                    systemImage: "tag"
                )
            }
        }

        Divider()

        if !isNote {
            Button {
                store.beginInlineDocumentEditing(for: doc.id)
            } label: {
                Label("Edit Document", systemImage: "pencil")
            }
        }

        Button {
            if isNote {
                _ = store.createAndSelectNewNote(in: doc.collectionID)
            } else {
                store.beginNewDocumentSheet(in: doc.collectionID)
            }
        } label: {
            Label(isNote ? "New Note" : "New Document…", systemImage: isNote ? "square.and.pencil" : "doc.badge.plus")
        }

        Button {
            _ = store.duplicateDocument(docID: doc.id)
        } label: {
            Label(isNote ? "Duplicate Note" : "Duplicate Document", systemImage: "plus.square.on.square")
        }

        if let docCol {
            Divider()
            CurioDocumentCardOptionsMenu(store: store, document: doc, collection: docCol)
        }

        Divider()

        Button {
            CurioDocumentShareHelper.presentShare(for: doc, in: store)
        } label: {
            Label(isNote ? "Share Note…" : "Share Document…", systemImage: "square.and.arrow.up")
        }

        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(doc.shortID, forType: .string)
            store.alertBannerMessage = "Copied Short ID \(doc.shortID)."
        } label: {
            Label("Copy Short ID", systemImage: "number")
        }

        Button {
            let urlStr = "curio://document?id=\(doc.shortID)"
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(urlStr, forType: .string)
            store.alertBannerMessage = "Copied curio:// deep link."
        } label: {
            Label("Copy Deep Link", systemImage: "link")
        }

        if !otherUnlockedCols.isEmpty {
            Menu {
                ForEach(otherUnlockedCols) { targetCol in
                    Button {
                        _ = store.moveDocument(doc.id, toCollectionID: targetCol.id)
                    } label: {
                        Label(targetCol.name, systemImage: targetCol.iconName)
                    }
                }
            } label: {
                Label(isNote ? "Move to Notebook" : "Move to Collection", systemImage: isNote ? "book.pages" : "folder")
            }
        }

        Divider()

        Button(role: .destructive) {
            store.deleteDocuments(ids: [doc.id])
        } label: {
            Label(isNote ? "Delete Note" : "Delete", systemImage: "trash")
        }
    }

    // MARK: - Locked Collection Gate & Top Bar

    func lockedCollectionTopBar(_ col: CollectionSchema, rightWidth: CGFloat) -> some View {
        ZStack {
            CurioToolbarWindowDragArea()
            HStack(spacing: CurioTopBarMetrics.interGroupSpacing) {
                if !isSidebarVisible {
                    windowLeadingControlCluster
                        .padding(.trailing, 10)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(col.name)
                        .font(CurioTypography.cardTitle)
                        .foregroundStyle(.primary)
                        .curioSmoothFadeTruncation(fadeLength: 26)
                    Text("Encrypted")
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(.secondary)
                        .curioSmoothFadeTruncation(fadeLength: 20)
                }
                .frame(minWidth: 0)

                Spacer(minLength: 8)

                CurioLiquidGlassToolbarCluster(spacing: CurioTopBarMetrics.interGroupSpacing) {
                    CurioGlobalSearchPill(
                        store: store,
                        isSearchFieldFocused: $isUnifiedSearchFocused,
                        availableContainerWidth: rightWidth,
                        glassNamespace: workspaceToolbarGlassNS,
                        glassMorphID: "curio.toolbar.search"
                    )
                }
                .layoutPriority(1.5)
            }
            .padding(.leading, isSidebarVisible ? 20 : CurioTopBarMetrics.trafficLightsClearanceWidth)
            .padding(.trailing, 14)
        }
        .frame(maxWidth: .infinity)
        .frame(height: CurioTopBarMetrics.height)
    }

    func lockedCollectionView(_ col: CollectionSchema) -> some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "lock.fill")
                .font(CurioTypography.icon(size: 32, weight: .regular))
                .foregroundStyle(.secondary)
            Text("\(col.name) is Encrypted")
                .font(CurioTypography.sheetTitle)
            Text(
                store.vaultKeyManager.isRAMOnlyPassphraseMode
                    ? "Enter your Passphrase or 28-character Decryption Key to decrypt \(col.containerKind.isNoteContainer ? "notes" : "documents")."
                    : "Authenticate with Touch ID or your Mac password to decrypt \(col.containerKind.isNoteContainer ? "notes" : "documents")."
            )
            .font(CurioTypography.rowTitle)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 28)
            Button("Unlock") {
                Task { await store.unlockCollectionWithBiometrics(col) }
            }
            .curioGlassButton(prominent: true)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Multi-Format Export Helpers

    func exportFormattedTable(for collectionID: UUID, format: SpreadsheetExportFormat) {
        guard let payload = store.exportCollectionTable(
            collectionID: collectionID,
            format: format,
            useVisibleFilter: true
        ) else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = payload.filename
        switch format {
        case .csvUTF8, .csvExcelBOM:
            panel.allowedContentTypes = [.commaSeparatedText]
        case .tsv:
            panel.allowedContentTypes = [.tabSeparatedText, .plainText]
        case .markdownTable:
            panel.allowedContentTypes = [.plainText]
        case .jsonRecords:
            panel.allowedContentTypes = [.json]
        }
        if panel.runModal() == .OK, let dest = panel.url {
            do {
                try Data(payload.content.utf8).write(to: dest, options: .atomic)
                store.showUndoDeleteBanner = false
                store.alertBannerMessage = "Exported \(payload.filename)."
            } catch {
                store.showUndoDeleteBanner = false
                store.alertBannerMessage = error.localizedDescription
            }
        }
    }

    func exportJSONBackup() {
        store.requestBackupPromptFromMenu = true
        store.openSettingsModal(subpage: "spreadsheetsAndExport")
    }
}

struct SidebarContainerDropDelegate: DropDelegate {
    let target: CollectionSchema
    let store: WorkspaceStore
    @Binding var draggedID: UUID?
    @Binding var hoveredID: UUID?

    private func isValidSiblingDrag(_ movingID: UUID) -> Bool {
        guard movingID != target.id,
              let moving = store.collections.first(where: { $0.id == movingID }) else { return false }
        let pool = store.userCollections
        let poolIDs = Set(pool.map(\.id))
        let movingParent = moving.parentID.flatMap { poolIDs.contains($0) ? $0 : nil }
        let targetParent = target.parentID.flatMap { poolIDs.contains($0) ? $0 : nil }
        return movingParent == targetParent
    }

    func dropEntered(info: DropInfo) {
        guard let movingID = draggedID, isValidSiblingDrag(movingID) else { return }
        hoveredID = target.id
        let pool = store.userCollections
        let poolIDs = Set(pool.map(\.id))
        let resolvedParent = target.parentID.flatMap { poolIDs.contains($0) ? $0 : nil }
        let siblings = pool.filter { item in
            if let resolvedParent { return item.parentID == resolvedParent }
            guard let pid = item.parentID else { return true }
            return !poolIDs.contains(pid)
        }
        guard let toIndex = siblings.firstIndex(where: { $0.id == target.id }) else { return }
        withAnimation(CurioMotion.fluidSpring) {
            store.reorderSiblingContainers(
                parentID: resolvedParent,
                movingID: movingID,
                toIndex: toIndex
            )
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        if hoveredID == target.id {
            hoveredID = nil
        }
    }

    func performDrop(info: DropInfo) -> Bool {
        hoveredID = nil
        draggedID = nil
        return true
    }
}

struct SidebarContainerTreeBranchView: View {
    @Bindable var store: WorkspaceStore
    let col: CollectionSchema
    let depth: Int
    let isWindowActive: Bool
    @Binding var expandedParentIDs: Set<UUID>
    @Binding var draggedContainerID: UUID?
    @Binding var hoveredDropTargetID: UUID?
    var onExportCollection: (UUID, SpreadsheetExportFormat) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var isRowHovered: Bool = false
    @State private var isChevronHovered: Bool = false

    private var children: [CollectionSchema] {
        store.childCollections(of: col.id)
    }

    private var siblings: [CollectionSchema] {
        let pool = store.userCollections
        let poolIDs = Set(pool.map(\.id))
        let resolvedParent = col.parentID.flatMap { poolIDs.contains($0) ? $0 : nil }
        return pool.filter { item in
            if let resolvedParent { return item.parentID == resolvedParent }
            guard let pid = item.parentID else { return true }
            return !poolIDs.contains(pid)
        }
    }

    private func hasSelectedDescendant(in nodes: [CollectionSchema]) -> Bool {
        for node in nodes {
            if node.id == store.selectedCollectionID { return true }
            let grand = store.childCollections(of: node.id)
            if hasSelectedDescendant(in: grand) { return true }
        }
        return false
    }

    var body: some View {
        let childItems = children
        let siblingItems = siblings
        let siblingIndex = siblingItems.firstIndex(where: { $0.id == col.id }) ?? 0
        let isSelected = !store.showingWorkspaceHome && !store.showingFavoritesOnly && store.selectedCollectionID == col.id
        let isExpanded = expandedParentIDs.contains(col.id) || hasSelectedDescendant(in: childItems)
        let isKeyWindow = isWindowActive
        let isSelectedAndKey = isSelected && isKeyWindow
        let isDropHovered = hoveredDropTargetID == col.id

        let rowFill: Color = {
            if isSelected {
                return isKeyWindow ? Color.accentColor : Color.primary.opacity(0.12)
            }
            if isRowHovered || isChevronHovered {
                return Color.primary.opacity(colorScheme == .dark ? 0.068 : 0.044)
            }
            return .clear
        }()
        let activeTextFg: Color = isSelectedAndKey ? .white : .primary
        let accent = Color.curioSystemIconColor(hex: col.accentHex, colorScheme: colorScheme)
        let iconMode = store.sidebarSettings.iconMode

        VStack(alignment: .leading, spacing: 2) {
            // Craft-aligned row: fixed leading indent (`10 + depth * 16`), aligned icon regardless of disclosure chevron,
            // and disclosure chevron cleanly positioned on the trailing side!
            HStack(spacing: 6) {
                Button {
                    CurioFocusHelper.resignActiveTextInput()
                    CurioMotion.performPageTransition(reduceMotion: reduceMotion) {
                        if !childItems.isEmpty {
                            expandedParentIDs.insert(col.id)
                        }
                        store.selectCollection(col.id)
                    }
                } label: {
                    HStack(spacing: 8) {
                        switch iconMode {
                        case .none:
                            EmptyView()
                        case .minimalDots:
                            if col.showsIcon {
                                Circle()
                                    .fill(isSelectedAndKey ? Color.white : accent)
                                    .frame(width: 7, height: 7)
                                    .frame(width: 16, height: 18)
                            }
                        case .containersOnly, .allIcons:
                            if col.showsIcon && !col.iconName.isEmpty {
                                Image(systemName: CurioCollectionIcons.outlineName(for: col.iconName))
                                    .symbolVariant(.none)
                                    .font(CurioTypography.toolbarIcon)
                                    .foregroundStyle(isSelectedAndKey ? Color.white : accent)
                                    .frame(width: 18, height: 18)
                            }
                        }

                        Text(col.name)
                            .font(isSelected ? CurioTypography.rowTitleSelected : CurioTypography.rowTitle)
                            .foregroundStyle(activeTextFg)
                            .curioSmoothFadeTruncation(fadeLength: 22)

                        Spacer(minLength: 4)

                        let colUnlocked = store.isCollectionUnlocked(col)
                        if col.isLocked {
                            CurioVaultPadlockIcon(isUnlocked: colUnlocked)
                                .font(CurioTypography.captionMeta)
                                .foregroundStyle(isSelectedAndKey ? .white.opacity(0.9) : .secondary)
                        }
                        if (!col.isLocked || colUnlocked) && store.sidebarSettings.showItemCounts {
                            Text("\(store.totalDocumentCount(in: col.id))")
                                .font(CurioTypography.secondaryMeta)
                                .monospacedDigit()
                                .foregroundStyle(isSelectedAndKey ? .white.opacity(0.9) : .secondary)
                        }
                    }
                    .padding(.vertical, CurioSpacing.xs)
                    .padding(.leading, 12 + CGFloat(depth) * 16)
                    .padding(.trailing, childItems.isEmpty ? 12 : 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(FluidInteractiveCardStyle())
                .onHover { hovering in
                    isRowHovered = hovering
                }

                if !childItems.isEmpty {
                    Button {
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            if expandedParentIDs.contains(col.id) {
                                expandedParentIDs.remove(col.id)
                            } else {
                                expandedParentIDs.insert(col.id)
                            }
                        }
                    } label: {
                        Image(systemName: "chevron.forward")
                            .font(CurioTypography.captionMetaMedium)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                            .animation(reduceMotion ? .none : CurioMotion.pressSpring, value: isExpanded)
                            .foregroundStyle(
                                isSelectedAndKey
                                    ? .white.opacity(isChevronHovered ? 1.0 : 0.88)
                                    : (isChevronHovered ? .primary : .secondary)
                            )
                            .frame(width: 24, height: 24)
                            .background(
                                Circle()
                                    .fill(
                                        isChevronHovered
                                            ? (isSelectedAndKey ? Color.white.opacity(0.18) : Color.primary.opacity(0.08))
                                            : Color.clear
                                    )
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
                    .animation(CurioMotion.hoverAnimation, value: isChevronHovered)
                    .animation(CurioMotion.stateSpring, value: isExpanded)
                    .onHover { hovering in
                        isChevronHovered = hovering
                    }
                    .padding(.trailing, 6)
                    .accessibilityLabel(isExpanded ? "Collapse \(col.name)" : "Expand \(col.name)")
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(rowFill)
                    .animation(CurioMotion.hoverAnimation, value: isRowHovered)
                    .animation(CurioMotion.hoverAnimation, value: isChevronHovered)
                    .animation(CurioMotion.hoverAnimation, value: isSelected)
            )
            .overlay {
                if isDropHovered {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color.accentColor.opacity(0.65), lineWidth: 1.5)
                }
            }
            .onDrag {
                draggedContainerID = col.id
                return NSItemProvider(object: col.id.uuidString as NSString)
            }
            .onDrop(
                of: [UTType.text],
                delegate: SidebarContainerDropDelegate(
                    target: col,
                    store: store,
                    draggedID: $draggedContainerID,
                    hoveredID: $hoveredDropTargetID
                )
            )
            .contextMenu {
                containerContextMenu(siblingCount: siblingItems.count, siblingIndex: siblingIndex)
            }

            if !childItems.isEmpty && isExpanded {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(childItems) { child in
                        SidebarContainerTreeBranchView(
                            store: store,
                            col: child,
                            depth: depth + 1,
                            isWindowActive: isWindowActive,
                            expandedParentIDs: $expandedParentIDs,
                            draggedContainerID: $draggedContainerID,
                            hoveredDropTargetID: $hoveredDropTargetID,
                            onExportCollection: onExportCollection
                        )
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    @ViewBuilder
    private func containerContextMenu(siblingCount: Int, siblingIndex: Int) -> some View {
        let pool = store.userCollections
        let validParents = pool.filter { $0.id != col.id && !store.isDescendantContainer($0.id, of: col.id) }

        if store.isCollectionUnlocked(col) {
            Button {
                store.selectCollection(col.id)
                store.beginNewDocumentSheet(in: col.id)
            } label: {
                Label("New Document…", systemImage: "doc.badge.plus")
            }
        }

        Button {
            store.newCollectionDefaultParentID = col.id
            store.showNewCollectionSheet = true
        } label: {
            Label("New Sub-collection…", systemImage: "folder.badge.plus")
        }

        Divider()

        Button {
            store.editingCollection = col
        } label: {
            Label("Edit Collection…", systemImage: "pencil")
        }

        if store.isCollectionUnlocked(col) {
            Button {
                store.selectCollection(col.id)
                store.openFieldsInEditMode = false
                store.showSchemaDesignerSheet = true
            } label: {
                Label("Fields…", systemImage: "slider.horizontal.3")
            }

            if col.containerKind == .collection {
                Button {
                    store.selectCollection(col.id)
                    store.setInlineWorkspaceMode(.dashboard, for: col.id)
                } label: {
                    Label("Dashboard", systemImage: "chart.bar.xaxis")
                }
            }

            Button {
                store.selectCollection(col.id)
                store.openQuickRecipesSheet()
            } label: {
                Label("Quick Recipes…", systemImage: "wand.and.stars")
            }

            if col.containerKind == .collection {
                Button {
                    store.selectCollection(col.id)
                    store.openSpatialStorageModal(tab: .storage, collectionID: col.id)
                } label: {
                    Label("Storage, Lending & QR Labels…", systemImage: "shippingbox")
                }
            }
        }

        Button {
            var copy = col
            copy.showsIcon.toggle()
            store.updateCollection(copy)
        } label: {
            Label(col.showsIcon ? "Hide Icon" : "Show Icon", systemImage: col.showsIcon ? "eye.slash" : "eye")
        }

        Divider()

        Button {
            store.moveSiblingContainerByStep(col.id, delta: -1)
        } label: {
            Label("Move Up", systemImage: "arrow.up")
        }
        .disabled(siblingIndex <= 0)

        Button {
            store.moveSiblingContainerByStep(col.id, delta: 1)
        } label: {
            Label("Move Down", systemImage: "arrow.down")
        }
        .disabled(siblingIndex >= siblingCount - 1)

        if col.parentID != nil || !validParents.isEmpty {
            Menu {
                if col.parentID != nil {
                    Button("Top Level (Root)") {
                        store.reparentContainer(col.id, newParentID: nil)
                    }
                    if !validParents.isEmpty {
                        Divider()
                    }
                }
                ForEach(validParents) { candidate in
                    Button(candidate.name) {
                        expandedParentIDs.insert(candidate.id)
                        store.reparentContainer(col.id, newParentID: candidate.id)
                    }
                }
            } label: {
                Label("Move Into", systemImage: "arrow.turn.down.right")
            }
        }

        Menu {
            Picker(
                "Shortcuts Access",
                selection: Binding<CollectionShortcutsPolicy>(
                    get: { col.shortcutsPolicy },
                    set: { policyOption in
                        var copy = col
                        copy.shortcutsPolicy = policyOption
                        store.updateCollection(copy)
                        CurioShortcutsProvider.updateAppShortcutParameters()
                    }
                )
            ) {
                ForEach(CollectionShortcutsPolicy.allCases) { policyOption in
                    Text(policyOption == .requireBiometrics ? "Require Touch ID" : policyOption.displayName)
                        .tag(policyOption)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Label("Shortcuts Access", systemImage: "sparkles.rectangle.stack")
        }

        Divider()

        if col.isLocked {
            if store.isCollectionUnlocked(col) {
                Button {
                    store.lockCollectionSession(col.id)
                } label: {
                    Label("Lock Collection", systemImage: "lock")
                }
            } else {
                Button {
                    Task { await store.unlockCollectionWithBiometrics(col) }
                } label: {
                    Label("Unlock Collection…", systemImage: "lock.open")
                }
            }
        } else {
            Button {
                var copy = col
                copy.isLocked = true
                store.updateCollection(copy)
            } label: {
                Label("Lock with Touch ID", systemImage: "lock.shield")
            }
        }

        if store.isCollectionUnlocked(col) {
            Menu {
                Button("CSV…") {
                    onExportCollection(col.id, .csvExcelBOM)
                }
                Button("TSV…") {
                    onExportCollection(col.id, .tsv)
                }
                Button("Markdown…") {
                    onExportCollection(col.id, .markdownTable)
                }
                Button("JSON…") {
                    onExportCollection(col.id, .jsonRecords)
                }
            } label: {
                Label("Export Collection…", systemImage: "square.and.arrow.up")
            }
        }

        Divider()

        Button(role: .destructive) {
            store.requestDeleteCollectionConfirmation(col.id)
        } label: {
            Label("Delete Collection…", systemImage: "trash")
        }
    }
}

// MARK: - Inline Clickable Related-Document Links for Collection Lists, Gallery Cards & Explorer Tables

public struct CurioRelatedDocumentLinksInlineView: View {
    public let items: [WorkspaceStore.LinkedDocumentLinkItem]
    public var fontSize: CGFloat = 12.5
    public var fontWeight: Font.Weight = .regular
    public var allowMultipleLines: Bool = true
    public var maxVisibleItems: Int = 4
    public var isInteractive: Bool = true
    public var onSelectDocument: (UUID) -> Void

    public init(
        items: [WorkspaceStore.LinkedDocumentLinkItem],
        fontSize: CGFloat = 12.5,
        fontWeight: Font.Weight = .regular,
        allowMultipleLines: Bool = true,
        maxVisibleItems: Int = 4,
        isInteractive: Bool = true,
        onSelectDocument: @escaping (UUID) -> Void
    ) {
        self.items = items
        self.fontSize = fontSize
        self.fontWeight = fontWeight
        self.allowMultipleLines = allowMultipleLines
        self.maxVisibleItems = maxVisibleItems
        self.isInteractive = isInteractive
        self.onSelectDocument = onSelectDocument
    }

    public var body: some View {
        let shown = Array(items.prefix(maxVisibleItems))
        let overflowCount = max(0, items.count - shown.count)

        if shown.count == 1, let single = shown.first {
            CurioSingleDocumentLinkToken(
                item: single,
                suffix: "",
                fontSize: fontSize,
                fontWeight: fontWeight,
                isInteractive: isInteractive,
                onSelect: onSelectDocument
            )
        } else if allowMultipleLines {
            CurioWrappingFlowLayout(horizontalSpacing: 4, verticalSpacing: 2) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { idx, item in
                    let hasFollowing = (idx < shown.count - 1) || (overflowCount > 0)
                    CurioSingleDocumentLinkToken(
                        item: item,
                        suffix: hasFollowing ? "," : "",
                        fontSize: fontSize,
                        fontWeight: fontWeight,
                        isInteractive: isInteractive,
                        onSelect: onSelectDocument
                    )
                }
                if overflowCount > 0 {
                    Text("+\(overflowCount) more")
                        .font(CurioTypography.text(size: fontSize - 1, weight: .regular))
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            HStack(spacing: 4) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { idx, item in
                    let hasFollowing = (idx < shown.count - 1) || (overflowCount > 0)
                    CurioSingleDocumentLinkToken(
                        item: item,
                        suffix: hasFollowing ? "," : "",
                        fontSize: fontSize,
                        fontWeight: fontWeight,
                        isInteractive: isInteractive,
                        onSelect: onSelectDocument
                    )
                }
                if overflowCount > 0 {
                    Text("+\(overflowCount)")
                        .font(CurioTypography.text(size: fontSize - 1, weight: .regular))
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
            }
            .lineLimit(1)
        }
    }
}

struct CurioSingleDocumentLinkToken: View {
    let item: WorkspaceStore.LinkedDocumentLinkItem
    let suffix: String
    let fontSize: CGFloat
    let fontWeight: Font.Weight
    let isInteractive: Bool
    let onSelect: (UUID) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering: Bool = false

    var body: some View {
        if isInteractive {
            Button {
                CurioFocusHelper.resignActiveTextInput()
                CurioMotion.performPageTransition(reduceMotion: reduceMotion) {
                    onSelect(item.id)
                }
            } label: {
                HStack(spacing: 0) {
                    Text(item.title)
                        .font(CurioTypography.text(size: fontSize, weight: fontWeight))
                        .foregroundStyle(Color.accentColor.opacity(isHovering ? 1.0 : 0.90))
                        .underline(isHovering, color: Color.accentColor.opacity(0.75))
                        .lineLimit(1)
                    if !suffix.isEmpty {
                        Text(suffix)
                            .font(CurioTypography.text(size: fontSize, weight: .regular))
                            .foregroundStyle(Color.accentColor.opacity(0.85))
                    }
                }
                .padding(.horizontal, 2)
                .padding(.vertical, 0.5)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.accentColor.opacity(isHovering ? 0.10 : 0.001))
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
            .animation(CurioMotion.hoverAnimation, value: isHovering)
            .onHover { hovering in
                isHovering = hovering
            }
            .help("Open \(item.title)")
            .accessibilityLabel("Open \(item.title)")
        } else {
            Text(item.title + suffix)
                .font(CurioTypography.text(size: fontSize, weight: fontWeight))
                .foregroundStyle(Color.accentColor)
                .lineLimit(1)
        }
    }
}

// MARK: - Pixel-Uniform 4:3 Gallery Card (`Framed` Footer Default + WCAG `Pill Overlay` Mode)

/// Isolates gallery card data & formula evaluation from live window/pane width geometry changes
/// so continuous window resizing skips 100% of per-card SwiftUI `body` & formula re-evaluations.
struct EquatableInlineGalleryCard: View, Equatable {
    let store: WorkspaceStore
    let doc: DocumentRecord
    let col: CollectionSchema
    let showCollectionBadge: Bool
    let isSelected: Bool
    let isMultiSelectMode: Bool
    let pinnedCardStyle: GalleryCardStyle
    let dataRevision: Int
    let onTap: () -> Void
    let menuBuilder: () -> AnyView

    nonisolated static func == (lhs: EquatableInlineGalleryCard, rhs: EquatableInlineGalleryCard) -> Bool {
        lhs.dataRevision == rhs.dataRevision
            && lhs.isSelected == rhs.isSelected
            && lhs.isMultiSelectMode == rhs.isMultiSelectMode
            && lhs.showCollectionBadge == rhs.showCollectionBadge
            && lhs.pinnedCardStyle == rhs.pinnedCardStyle
            && lhs.doc == rhs.doc
            && lhs.col == rhs.col
    }

    var body: some View {
        let fields = store.fieldsByCollection[col.id] ?? []
        let ctx = store.formulaContext
        let visibleFields = FormulaAndSummaryEngine.visibleFields(in: fields, on: doc, context: ctx)
        let title = doc.primaryTitle(fields: fields)
        let cover = showCollectionBadge
            ? doc.coverMedia(fields: visibleFields)
            : doc.resolvedCardPreviewMedia(in: col, fields: visibleFields)
        let previewAddress: AddressFieldValue? = {
            if cover != nil { return nil }
            return doc.resolvedCardPreviewAddress(in: col, fields: visibleFields)
        }()
        let rawSubtitle: String? = {
            let listFields = fields.filter {
                store.coreStore.shouldDisplayFieldInList($0, on: doc, collectionFields: fields, context: ctx)
            }
            let chosen = listFields.first(where: { !store.coreStore.isFieldValueEmpty($0, on: doc, context: ctx) })
                ?? listFields.first
            guard let chosen else { return nil }
            if store.coreStore.isFieldValueEmpty(chosen, on: doc, context: ctx) {
                return chosen.configuration.showCaptionInList ? "\(chosen.name): —" : "—"
            }
            let raw = store.displayString(for: chosen, on: doc, context: ctx)
            if raw.isEmpty {
                return chosen.configuration.showCaptionInList ? "\(chosen.name): —" : "—"
            }
            return chosen.configuration.showCaptionInList ? "\(chosen.name): \(raw)" : raw
        }()
        let subtitleText: String? = showCollectionBadge ? col.name : rawSubtitle
        let compactSnippets: [CurioGallerySnippetLine] = {
            guard cover == nil && previewAddress == nil else { return [] }
            let candidates = fields.filter {
                !$0.isPrimaryTitle
                    && !$0.isSubtitle
                    && $0.kind != .image
                    && $0.kind != .secret
                    && !($0.kind == .group && $0.configuration.groupItemKind == .secret)
                    && (store.coreStore.shouldDisplayFieldInList($0, on: doc, collectionFields: fields, context: ctx)
                        || store.coreStore.shouldDisplayFieldInDocument($0, on: doc, collectionFields: fields, context: ctx))
            }
            var lines: [CurioGallerySnippetLine] = []
            for pf in candidates {
                let val = store.displayString(for: pf, on: doc, context: ctx)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !val.isEmpty else { continue }
                if pf.kind == .multilineText || pf.kind == .codeBlock {
                    let proseLines = val
                        .components(separatedBy: .newlines)
                        .map { $0.trimmingCharacters(in: .whitespaces) }
                        .filter { !$0.isEmpty }
                    for pl in proseLines.prefix(2) {
                        lines.append(CurioGallerySnippetLine(label: nil, value: pl))
                        if lines.count >= 4 { break }
                    }
                } else {
                    lines.append(
                        CurioGallerySnippetLine(
                            label: pf.configuration.showCaptionInList ? pf.name : nil,
                            value: val
                        )
                    )
                }
                if lines.count >= 4 { break }
            }
            return lines
        }()
        let resolvedCardStyle = showCollectionBadge
            ? (doc.cardStyle ?? pinnedCardStyle)
            : doc.resolvedGalleryCardStyle(in: col)

        CompactUniformGalleryCardView(
            title: title,
            subtitle: subtitleText,
            snippets: compactSnippets,
            fallbackSymbol: col.iconName,
            accentHex: col.accentHex,
            cardStyle: resolvedCardStyle,
            cover: cover,
            mapPreviewAddress: previewAddress,
            vault: store.mediaVault,
            isSelected: isSelected,
            isPinned: doc.isFavorite && !showCollectionBadge,
            isMultiSelectMode: isMultiSelectMode,
            onTap: onTap,
            menuContent: {
                menuBuilder()
            }
        )
    }
}

struct CompactUniformGalleryCardView<MenuContent: View>: View {
    let title: String
    let subtitle: String?
    let snippets: [CurioGallerySnippetLine]
    let fallbackSymbol: String
    let accentHex: String
    let cardStyle: GalleryCardStyle
    let cover: MediaReference?
    var mapPreviewAddress: AddressFieldValue? = nil
    let vault: MediaVault
    let isSelected: Bool
    let isPinned: Bool
    let isMultiSelectMode: Bool
    let onTap: () -> Void
    @ViewBuilder let menuContent: () -> MenuContent

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    @State private var asyncCoverImage: CGImage?
    @State private var asyncCoverKey: String = ""
    @FocusState private var isCardFocused: Bool
    @FocusState private var isMenuFocused: Bool

    private let cardRadius: CGFloat = 14
    private let framedPadding: CGFloat = 8
    private let pillOverlayPadding: CGFloat = 7
    private let textAreaHeight: CGFloat = 40

    var body: some View {
        let cleanSubtitle = subtitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let hasSubtitle = !cleanSubtitle.isEmpty
        let isOverlayStyle = (cardStyle == .pillOverlay)
        let outerPad = isOverlayStyle ? pillOverlayPadding : framedPadding
        let padDiff = framedPadding - pillOverlayPadding
        let extraOverlayHeight: CGFloat = isOverlayStyle ? (8 + textAreaHeight + 2 * padDiff) : 0
        let aspectWidthDelta: CGFloat = isOverlayStyle ? (-2 * padDiff) : 0
        let stageRadius = CurioConcentricMetrics.innerRadius(outer: cardRadius, padding: outerPad, minimum: 8)

        let coverCacheKey: String? = cover.map { "\($0.sha256)-thumb" }
        let cgImage: CGImage? = coverCacheKey.flatMap { key in
            CurioImageMemoryCache.cgImages.object(forKey: key as NSString)?.image
                ?? (asyncCoverKey == key ? asyncCoverImage : nil)
        }

        VStack(alignment: .leading, spacing: isOverlayStyle ? 0 : 8) {
            CurioUniformFourThreeStage(
                cornerRadius: stageRadius,
                additionalHeight: extraOverlayHeight,
                widthOffsetForAspect: aspectWidthDelta
            ) { stageSize in
                ZStack(alignment: .topLeading) {
                    if let cgImage {
                        CurioUniformCGImageStageContent(
                            cgImage: cgImage,
                            stageSize: stageSize,
                            reservesBottomOverlaySpace: isOverlayStyle
                        )
                    } else if let mapPreviewAddress {
                        CurioCardMapPreviewStage(
                            addressValue: mapPreviewAddress,
                            accentHex: accentHex,
                            stageSize: stageSize,
                            reservesBottomOverlaySpace: isOverlayStyle
                        )
                    } else {
                        CurioCraftDocumentPreviewStage(
                            snippets: snippets,
                            fallbackSymbol: fallbackSymbol,
                            accentHex: accentHex,
                            stageSize: stageSize,
                            reservesBottomOverlaySpace: isOverlayStyle
                        )
                    }

                    if isOverlayStyle {
                        let contrastSpec = CurioGalleryContrastCache.spec(
                            mediaKey: cover?.sha256,
                            cgImage: cgImage,
                            colorScheme: colorScheme,
                            increasedContrast: colorSchemeContrast == .increased
                        )
                        CurioPillOverlayBottomBar(
                            title: title,
                            subtitle: cleanSubtitle,
                            cgImage: cgImage,
                            contrastSpec: contrastSpec,
                            stageSize: stageSize
                        )
                    }

                    topBadgeAndEllipsisOverlay
                }
            }

            if !isOverlayStyle {
                // Fixed-height segregated footer so 1-line, 2-line, and subtitle cards match to the exact pixel
                VStack(alignment: .leading, spacing: 2.5) {
                    if hasSubtitle {
                        Text(title)
                            .font(CurioTypography.sectionHeader)
                            .foregroundStyle(.primary)
                            .curioSmoothFadeTruncation(fadeLength: 22)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Text(cleanSubtitle)
                            .font(CurioTypography.captionMeta)
                            .foregroundStyle(.secondary)
                            .curioSmoothFadeTruncation(fadeLength: 20)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Text(title)
                            .font(CurioTypography.sectionHeader)
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .truncationMode(.tail)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Spacer(minLength: 0)
                }
                .frame(height: textAreaHeight, alignment: .topLeading)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(.horizontal, 2)
            }
        }
        .padding(outerPad)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .curioGroupedCard(cornerRadius: cardRadius, isSelected: isSelected, isHovered: isHovered)
        .overlay(
            RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                .strokeBorder(
                    (isCardFocused || (isSelected && isOverlayStyle)) ? Color.accentColor : Color.clear,
                    lineWidth: 2
                )
        )
        .geometryGroup()
        .contentShape(RoundedRectangle(cornerRadius: cardRadius, style: .continuous))
        .focusable()
        .focused($isCardFocused)
        .onKeyPress(.return) {
            onTap()
            return .handled
        }
        .onKeyPress(.space) {
            onTap()
            return .handled
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isButton)
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture {
            onTap()
        }
        .contextMenu {
            menuContent()
        }
        .task(id: coverCacheKey) {
            guard let cover, let key = coverCacheKey else {
                asyncCoverImage = nil
                asyncCoverKey = ""
                return
            }
            if let cached = CurioImageMemoryCache.cgImages.object(forKey: key as NSString)?.image {
                asyncCoverImage = cached
                asyncCoverKey = key
                return
            }
            if let decoded = await VaultThumbnailImage.decodeAndCacheOffMain(
                mediaRef: cover,
                vault: vault,
                preferOriginal: false,
                computeOverlayContrast: true
            ) {
                asyncCoverImage = decoded.cgImage
                asyncCoverKey = key
            }
        }
    }

    private var topBadgeAndEllipsisOverlay: some View {
        HStack(alignment: .center, spacing: 5) {
            if isMultiSelectMode {
                CurioAnimatedCheckboxGlyph(
                    isChecked: isSelected,
                    font: CurioTypography.cardTitle,
                    checkedColor: .accentColor,
                    uncheckedColor: .white
                )
                .frame(width: 22, height: 22)
                .background(.ultraThinMaterial, in: Circle())
            }

            Spacer(minLength: 0)

            if isPinned && !isMultiSelectMode {
                Image(systemName: "pin.fill")
                    .font(CurioTypography.badge)
                    .imageScale(.small)
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Color(hex: "#FF9500").opacity(0.92), in: Circle())
            }

            let showEllipsis = isHovered || isSelected || isCardFocused || isMenuFocused
            CurioCardEllipsisMenu(
                size: 28,
                iconSize: 12,
                accessibilityTitle: "Actions for \(title)"
            ) {
                menuContent()
            }
            .focused($isMenuFocused)
            .background(.ultraThinMaterial, in: Circle())
            .opacity(showEllipsis ? 1.0 : 0.001)
            .scaleEffect(showEllipsis || reduceMotion ? 1.0 : 0.90)
            .animation(CurioMotion.hoverAnimation, value: showEllipsis)
        }
        .frame(maxWidth: .infinity, minHeight: 28, maxHeight: 28)
        .padding(6)
    }
}

// MARK: - Isolated Modal Sheet Presenter Host

struct WorkspaceModalSheetsHost: View {
    @Bindable var store: WorkspaceStore

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .sheet(isPresented: $store.showNewCollectionSheet) {
                NewCollectionSheet(store: store, editingCollection: nil)
            }
            .sheet(item: $store.editingCollection) { colToEdit in
                NewCollectionSheet(store: store, editingCollection: colToEdit)
            }
            .sheet(isPresented: $store.showSidebarCustomizeSheet) {
                SidebarCustomizeSheet(store: store)
            }
            .sheet(isPresented: $store.showSchemaDesignerSheet, onDismiss: {
                store.openFieldsInEditMode = false
            }) {
                FieldsManagerSheet(store: store, initialEditMode: store.openFieldsInEditMode)
            }
            .sheet(isPresented: $store.showListsManagerSheet) {
                ListsManagerSheet(store: store)
            }
            .sheet(isPresented: $store.showSummaryConfigSheet) {
                SummaryConfigSheet(store: store)
            }
            .sheet(isPresented: $store.showChartsSheet) {
                CollectionChartsSheet(store: store)
            }
            .sheet(isPresented: $store.showCollectionMapSheet) {
                if let col = store.activeCollection {
                    let colFields = store.fieldsByCollection[col.id] ?? []
                    let pinEntries = CurioCollectionMapResolver.collectPinEntries(
                        documents: store.visibleDocuments,
                        fields: colFields
                    )
                    CurioCollectionFullMapSheet(
                        collectionName: col.name,
                        accentHex: col.accentHex,
                        entries: pinEntries,
                        onSelectDocument: { docID in
                            store.selectedDocumentIDs = [docID]
                            store.isInspectorVisible = true
                        },
                        onPersistResolvedCoordinates: { docID, fieldID, lat, lon in
                            guard let doc = store.documentsByID[docID] else { return }
                            var addr = AddressFieldValue.from(doc.values[fieldID])
                            guard !addr.hasValidCoordinates, !addr.isEmpty else { return }
                            addr.latitude = lat
                            addr.longitude = lon
                            store.updateDocumentValue(docID: docID, fieldID: fieldID, value: .address(addr))
                        }
                    )
                }
            }
            .sheet(isPresented: $store.showNewViewSheet) {
                NewViewBuilderSheet(store: store)
            }
            .sheet(item: $store.documentEditorSession) { session in
                EditDocumentSheet(store: store, initialSession: session)
            }
            .sheet(isPresented: $store.showCommandPaletteSheet) {
                CommandAndCatalogSheet(store: store, initialTab: store.commandPaletteInitialTab)
            }
            .sheet(isPresented: $store.showAppSettingsSheet) {
                SettingsModalSheet(store: store)
            }
            .sheet(isPresented: $store.showQuickRecipesSheet) {
                QuickRecipesSheet(store: store)
            }
            .sheet(item: $store.webImageSearchRequest) { req in
                WebImageFieldRequestHostSheet(store: store, request: req)
            }
            .sheet(isPresented: $store.showNotebookEditorSheet) {
                MacNotebookEditorSheet(store: store, existingNotebook: store.editingNotebookSheetTarget)
            }
            .sheet(item: $store.barcodeStudioRequest) { req in
                MacBarcodeStudioSheet(store: store, request: req)
            }
            .sheet(item: $store.spatialStorageSheetRequest) { req in
                MacSpatialStorageAndLabelsSheet(store: store, request: req)
            }
            .sheet(isPresented: $store.showProPaywallSheet) {
                CurioProPaywallSheet(
                    proStore: store.proStore,
                    activeCollectionName: store.activeCollection?.name,
                    activeCollectionDocCount: store.activeCollection.map { store.totalDocumentCount(in: $0.id) }
                )
            }
            .sheet(isPresented: $store.showOfflineAutoFillConsentSheet) {
                OfflineAutoFillConsentSheet(
                    onKeepOffline: {
                        store.pendingAutoFillAction = nil
                        store.showOfflineAutoFillConsentSheet = false
                    },
                    onAllowAutoFill: {
                        store.allowOnlineCatalogAutoFillFromPrompt()
                    }
                )
            }
            .sheet(isPresented: $store.showVaultPassphraseUnlockSheet) {
                VaultPassphraseUnlockSheet(store: store)
            }
            .sheet(isPresented: $store.showEncryptedRestorePromptSheet) {
                EncryptedBackupRestoreSheet(store: store)
            }
    }
}

// MARK: - MainWorkspaceView View Mode Switcher (List / Gallery / Table / Board / Dashboard), Modal Charts & Menus

extension MainWorkspaceView {
    @ViewBuilder
    func pinnedMenuItems() -> some View {
        let isGallery = (store.pinnedLayoutMode == .masonry)
        Button {
            CurioMotion.perform(reduceMotion: reduceMotion) {
                store.toggleInlineGalleryMode()
            }
        } label: {
            Label(
                isGallery ? "View as List" : "View as Gallery",
                systemImage: isGallery ? "list.bullet" : "square.grid.2x2"
            )
        }

        Divider()

        Button {
            store.isMultiSelectMode.toggle()
        } label: {
            Label(
                store.isMultiSelectMode ? "Done Selecting" : "Select",
                systemImage: "checkmark.circle"
            )
        }

        if let col = store.activeCollection {
            Divider()
            Button {
                store.selectCollection(col.id)
            } label: {
                Label("Back to \(col.name)", systemImage: col.iconName)
            }
        }
    }

    var pinnedHeaderShareAndMenuCapsule: some View {
        CurioToolbarShareAndEllipsisCapsule(
            shareHelpText: "Share Pinned Documents",
            menuHelpText: "Pinned Actions",
            onShare: { anchor in
                CurioFocusHelper.resignActiveTextInput()
                CurioCollectionShareHelper.presentPinnedShare(in: store, relativeTo: anchor)
            }
        ) {
            pinnedMenuItems()
        }
    }

    @ViewBuilder
    func inlineViewModeSwitcherButton(for col: CollectionSchema) -> some View {
        let rawMode = store.inlineModeByCollectionID[col.id]
            ?? (store.inlineGalleryCollectionIDs.contains(col.id) ? .gallery : .list)
        if col.containerKind == .webClips || col.containerKind.isNoteContainer {
            let isCards = (rawMode == .gallery)
            let galleryNoun = col.containerKind == .webClips ? "Cards" : "Gallery"
            let toggleTitle = isCards ? "View as List" : "View as \(galleryNoun)"
            CurioToolbarCircleButton(
                systemImage: isCards ? "list.bullet" : "square.grid.2x2",
                helpText: toggleTitle,
                accessibilityTitle: toggleTitle
            ) {
                CurioFocusHelper.resignActiveTextInput()
                CurioMotion.perform(reduceMotion: reduceMotion) {
                    store.setInlineWorkspaceMode(isCards ? .list : .gallery, for: col.id)
                }
            }
            .background(CurioToolbarIdentifierProbe(id: "curio.toolbar.browsingToggle"))
        } else {
            let helpTitle = "View as (\(rawMode.displayName))"
            CurioToolbarCircleMenu(
                systemImage: rawMode.symbolName,
                helpText: helpTitle,
                accessibilityTitle: helpTitle
            ) {
                Picker(
                    "View as",
                    selection: Binding<WorkspaceInlineMode>(
                        get: { rawMode },
                        set: { mode in
                            CurioFocusHelper.resignActiveTextInput()
                            CurioTipKitCoordinator.markViewSwitcherUsed()
                            CurioMotion.perform(reduceMotion: reduceMotion) {
                                store.setInlineWorkspaceMode(mode, for: col.id)
                            }
                        }
                    )
                ) {
                    ForEach(WorkspaceInlineMode.allCases) { mode in
                        Label(mode.displayName, systemImage: mode.symbolName).tag(mode)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
            .background(CurioToolbarIdentifierProbe(id: "curio.toolbar.browsingToggle"))
        }
    }

    @ViewBuilder
    func collectionToolbarActionControls(
        for col: CollectionSchema,
        includeComposeButton: Bool = true,
        allowChartsShortcut: Bool = true,
        allowFieldsShortcut: Bool = true
    ) -> some View {
        let isStandardCollection = (col.containerKind == .collection)
        let _ = allowChartsShortcut
        let isChartsStep = store.isTutorialStepActive(.viewCharts)
            && !store.showChartsSheet
            && store.activeInlineMode != .dashboard
        let isFieldsStep = (store.isTutorialStepActive(.configureFieldsAndSummary) && !store.tourCoordinator.needsSummarySetupInStep2 && !store.showSchemaDesignerSheet)
            || (store.isTutorialStepActive(.addBarcodeField) && !store.showSchemaDesignerSheet)
        let isSummaryStep = store.isTutorialStepActive(.configureFieldsAndSummary)
            && store.tourCoordinator.needsSummarySetupInStep2
            && !store.showSummaryConfigSheet
            && !store.showSchemaDesignerSheet

        if !store.isSearchingWorkspace {
            inlineViewModeSwitcherButton(for: col)
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(2)

            if isStandardCollection {
                if isChartsStep {
                    CurioToolbarCircleButton(
                        systemImage: "chart.bar.xaxis",
                        helpText: "Charts",
                        accessibilityTitle: "Charts"
                    ) {
                        CurioFocusHelper.resignActiveTextInput()
                        store.showChartsSheet = true
                    }
                    .background(CurioToolbarIdentifierProbe(id: "curio.toolbar.chartsButton"))
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(2)
                }

                if allowFieldsShortcut || isFieldsStep {
                    CurioToolbarCircleButton(
                        systemImage: "slider.horizontal.3",
                        helpText: "Fields (⇧⌘F)",
                        accessibilityTitle: "Fields"
                    ) {
                        CurioFocusHelper.resignActiveTextInput()
                        store.openFieldsInEditMode = false
                        store.showSchemaDesignerSheet = true
                    }
                    .background(CurioToolbarIdentifierProbe(id: "curio.toolbar.fieldsButton"))
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(2)
                }

                if isSummaryStep {
                    CurioToolbarCircleButton(
                        systemImage: "equal.circle",
                        helpText: "Summary",
                        accessibilityTitle: "Summary"
                    ) {
                        CurioFocusHelper.resignActiveTextInput()
                        store.showSummaryConfigSheet = true
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(2)
                }
            }
        }

        if includeComposeButton {
            let isNoteContainer = col.containerKind.isNoteContainer
            CurioToolbarCircleButton(
                systemImage: isNoteContainer ? "square.and.pencil" : "doc.badge.plus",
                helpText: isNoteContainer ? "New Note (⌘N)" : "New Item (⌘N)",
                accessibilityTitle: isNoteContainer ? "New Note" : "New Item"
            ) {
                CurioFocusHelper.resignActiveTextInput()
                if isNoteContainer {
                    CurioTipKitCoordinator.markNoteLinkUsed()
                    _ = store.createAndSelectNewNote(in: col.id)
                } else {
                    CurioTipKitCoordinator.markAddItemUsed()
                    store.beginNewDocumentSheet(in: col.id)
                }
            }
            .background(CurioToolbarIdentifierProbe(id: "curio.toolbar.composeButton"))
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(2)
        }

        CurioToolbarShareAndEllipsisCapsule(
            shareHelpText: col.containerKind.isNoteContainer
                ? (col.containerKind == .notebook ? "Share Notebook" : "Share Notes")
                : "Share Collection",
            menuHelpText: col.containerKind.isNoteContainer
                ? (col.containerKind == .notebook ? "Notebook Actions" : "Notes Actions")
                : "Collection Actions",
            onShare: { anchor in
                CurioFocusHelper.resignActiveTextInput()
                CurioCollectionShareHelper.presentShare(for: col, in: store, relativeTo: anchor)
            }
        ) {
            collectionMenuItems(for: col)
        }
        .background(CurioToolbarIdentifierProbe(id: "curio.toolbar.collectionActionsButton"))
        .fixedSize(horizontal: true, vertical: false)
        .layoutPriority(2)
    }

    var pinnedBrowsingToggleButton: some View {
        let isGallery = (store.pinnedLayoutMode == .masonry)
        let title = isGallery ? "View as List" : "View as Gallery"
        return CurioToolbarCircleButton(
            systemImage: isGallery ? "list.bullet" : "square.grid.2x2",
            helpText: title,
            accessibilityTitle: title
        ) {
            CurioFocusHelper.resignActiveTextInput()
            CurioMotion.perform(reduceMotion: reduceMotion) {
                store.toggleInlineGalleryMode()
            }
        }
        .background(CurioToolbarIdentifierProbe(id: "curio.toolbar.browsingToggle"))
    }

    @ViewBuilder
    func collectionMenuItems(for col: CollectionSchema) -> some View {
        collectionMenuViewAndMapGroup(for: col)
        collectionMenuSortAndSchemaGroup(for: col)
        collectionMenuExportAndManageGroup(for: col)
    }

    @ViewBuilder
    private func collectionMenuViewAndMapGroup(for col: CollectionSchema) -> some View {
        let fields = store.fieldsByCollection[col.id] ?? []
        let rawMode = store.inlineModeByCollectionID[col.id]
            ?? (store.inlineGalleryCollectionIDs.contains(col.id) ? .gallery : .list)
        let isNoteContainer = col.containerKind.isNoteContainer
        let isNonStructured = (col.containerKind == .webClips || isNoteContainer)
        let activeMode: WorkspaceInlineMode = (isNonStructured && rawMode != .list && rawMode != .gallery)
            ? .list
            : rawMode
        let allowedModes: [WorkspaceInlineMode] = isNonStructured
            ? [.list, .gallery]
            : WorkspaceInlineMode.allCases

        // 1. View as & Map
        Menu {
            Picker(
                "View as",
                selection: Binding<WorkspaceInlineMode>(
                    get: { activeMode },
                    set: { mode in
                        CurioMotion.perform(reduceMotion: reduceMotion) {
                            store.setInlineWorkspaceMode(mode, for: col.id)
                        }
                    }
                )
            ) {
                ForEach(allowedModes) { mode in
                    let labelTitle = (col.containerKind == .webClips && mode == .gallery) ? "Cards" : mode.displayName
                    Label(labelTitle, systemImage: mode.symbolName).tag(mode)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Label("View as", systemImage: activeMode.symbolName)
        }

        if col.containerKind == .collection {
            let addrFields = fields.filter { $0.kind == .address }
            if !addrFields.isEmpty {
                let currentMapSize = CurioCollectionMapResolver.primaryCollectionMapField(in: fields)?.configuration.collectionMapDisplay ?? .none
                Menu {
                    Picker(
                        "Map Size",
                        selection: Binding<AddressMapDisplaySize>(
                            get: { currentMapSize },
                            set: { sz in setCollectionMapDisplay(sz, for: col) }
                        )
                    ) {
                        ForEach(AddressMapDisplaySize.allCases) { sz in
                            Label(sz.displayName, systemImage: sz.symbolName).tag(sz)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()

                    Divider()
                    Button {
                        store.showCollectionMapSheet = true
                    } label: {
                        Label("Show Full Map…", systemImage: "arrow.up.left.and.arrow.down.right")
                    }
                } label: {
                    Label("Collection Map", systemImage: "map")
                }
            }
        }

        Divider()
    }

    @ViewBuilder
    private func collectionMenuSortAndSchemaGroup(for col: CollectionSchema) -> some View {
        let fields = store.fieldsByCollection[col.id] ?? []
        let isNoteContainer = col.containerKind.isNoteContainer

        // 2. Select / Sort By / Contextual Indexes
        Button {
            store.isMultiSelectMode.toggle()
        } label: {
            Label(
                store.isMultiSelectMode ? "Done Selecting" : "Select",
                systemImage: "checkmark.circle"
            )
        }

        let sortableFields = fields.filter { f in
            guard f.kind != .image && f.kind != .secret else { return false }
            if isNoteContainer {
                return f.isPrimaryTitle || f.kind == .multiSelect
            }
            return true
        }
        Menu {
            Section(isNoteContainer ? "Sort Notes" : "Sort Field") {
                Picker(
                    "Sort",
                    selection: Binding<UUID?>(
                        get: { store.activeSortFieldID },
                        set: { newID in
                            store.activeSortFieldID = newID
                            if newID != nil {
                                store.sortAscending = true
                            }
                        }
                    )
                ) {
                    Text(isNoteContainer ? "Recent First" : "Default Order").tag(UUID?.none)
                    Divider()
                    ForEach(sortableFields) { f in
                        Text(f.name).tag(UUID?.some(f.id))
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }

            if store.activeSortFieldID != nil {
                Section("Order") {
                    Picker("Order", selection: $store.sortAscending) {
                        Label("Ascending", systemImage: "arrow.up").tag(true)
                        Label("Descending", systemImage: "arrow.down").tag(false)
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
            }
        } label: {
            Label("Sort By", systemImage: "arrow.up.arrow.down")
        }

        if !isNoteContainer {
            let indexedFieldBuckets = sortableFields.compactMap { f -> (field: FieldDefinition, buckets: [String])? in
                let b = store.availableIndexBuckets(for: f)
                return b.isEmpty ? nil : (f, b)
            }
            if !indexedFieldBuckets.isEmpty || store.activeIndexFilter != nil {
                Menu {
                    if store.activeIndexFilter != nil {
                        Button("Clear Filter") {
                            store.activeIndexFilter = nil
                        }
                        Divider()
                    }
                    ForEach(indexedFieldBuckets, id: \.field.id) { pair in
                        Menu(pair.field.name) {
                            ForEach(pair.buckets, id: \.self) { bucket in
                                Button(bucket) {
                                    store.activeIndexFilter = ActiveIndexFilter(fieldID: pair.field.id, bucket: bucket)
                                }
                            }
                        }
                    }
                } label: {
                    Label("Filter by Index", systemImage: "line.3.horizontal.decrease.circle")
                }
            }

            Divider()

            // 3. Fields / Summary / Contextual Shared Lists / Quick Recipes (Collections only — Notes never have database Fields)
            if col.containerKind == .collection {
                Button {
                    store.openFieldsInEditMode = false
                    store.showSchemaDesignerSheet = true
                } label: {
                    Label("Fields…", systemImage: "slider.horizontal.3")
                }

                Button {
                    store.showSummaryConfigSheet = true
                } label: {
                    Label("Summary…", systemImage: "equal.circle")
                }

                let usesPicklistFields = fields.contains {
                    $0.kind == .select || $0.kind == .multiSelect
                        || ($0.kind == .group && ($0.configuration.groupItemKind == .select || $0.configuration.groupItemKind == .multiSelect))
                }
                if usesPicklistFields || !store.picklists.isEmpty {
                    Button {
                        store.showListsManagerSheet = true
                    } label: {
                        Label("Shared Lists…", systemImage: "list.bullet.clipboard")
                    }
                }

                Button {
                    store.openQuickRecipesSheet()
                } label: {
                    Label("Quick Recipes…", systemImage: "wand.and.stars")
                }

                Button {
                    store.openSpatialStorageModal(tab: .storage, collectionID: col.id)
                } label: {
                    Label("Storage, Lending & QR Labels…", systemImage: "shippingbox")
                }
            }
        }

        Divider()
    }

    @ViewBuilder
    private func collectionMenuExportAndManageGroup(for col: CollectionSchema) -> some View {
        let colViews = store.savedViews.filter { $0.collectionID == col.id }
        let isNoteContainer = col.containerKind.isNoteContainer

        // 4. Saved Views, Spreadsheets & Export
        if !isNoteContainer {
            if colViews.isEmpty {
                Button {
                    store.showNewViewSheet = true
                } label: {
                    Label("Save Current View…", systemImage: "plus.circle")
                }
            } else {
                Menu {
                    Picker(
                        "Saved View",
                        selection: Binding<UUID?>(
                            get: { store.selectedSavedViewID },
                            set: { chosenID in
                                if let chosenID, let matched = colViews.first(where: { $0.id == chosenID }) {
                                    store.applySavedView(matched)
                                } else {
                                    store.selectCollection(col.id)
                                }
                            }
                        )
                    ) {
                        Text("All Documents").tag(UUID?.none)
                        Divider()
                        ForEach(colViews) { v in
                            Text(v.name).tag(UUID?.some(v.id))
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()

                    Divider()
                    Button {
                        store.showNewViewSheet = true
                    } label: {
                        Label("Save Current View…", systemImage: "plus.circle")
                    }
                    Menu("Delete Saved View") {
                        ForEach(colViews) { v in
                            Button(v.name, role: .destructive) {
                                store.deleteSavedView(v.id)
                            }
                        }
                    }
                } label: {
                    Label("Saved Views", systemImage: "eye")
                }
            }

            Menu {
                Button("Copy Table") {
                    store.copyActiveCollectionAsTSVToClipboard()
                }
                Button("Paste Rows") {
                    store.pasteSpreadsheetRowsFromClipboard()
                }
                Button("Sync CSV…") {
                    store.requestSpreadsheetSyncDialog = true
                }
                Divider()
                Button("Spreadsheet Settings…") {
                    store.openSettingsModal(subpage: "spreadsheetsAndExport")
                }
            } label: {
                Label("Spreadsheets", systemImage: "tablecells")
            }
        }

        Menu {
            if !isNoteContainer {
                Button("CSV…") {
                    exportFormattedTable(for: col.id, format: .csvExcelBOM)
                }
                Button("TSV…") {
                    exportFormattedTable(for: col.id, format: .tsv)
                }
            }
            Button("Markdown…") {
                exportFormattedTable(for: col.id, format: .markdownTable)
            }
            Button("JSON…") {
                exportFormattedTable(for: col.id, format: .jsonRecords)
            }
            Divider()
            Button("Back Up Workspace…") {
                exportJSONBackup()
            }
        } label: {
            Label(
                isNoteContainer
                    ? (col.containerKind == .notebook ? "Export Notebook…" : "Export Notes…")
                    : "Export Collection…",
                systemImage: "square.and.arrow.up"
            )
        }

        // 5. Edit Notebook / Edit Collection, Sub-collection, Lock & Delete
        if col.containerKind == .notebook {
            Divider()

            Button {
                store.editingNotebookSheetTarget = col
                store.showNotebookEditorSheet = true
            } label: {
                Label("Edit Notebook…", systemImage: "pencil")
            }

            if col.isLocked && store.isCollectionUnlocked(col) {
                Button {
                    store.lockCollectionSession(col.id)
                } label: {
                    Label("Lock Notebook", systemImage: "lock.fill")
                }
            }

            Divider()

            Button(role: .destructive) {
                store.pendingConfirmationPrompt = CurioConfirmationAlertPrompt(
                    title: "Delete Notebook “\(col.name)”?",
                    message: "All notes in this notebook will be permanently deleted.",
                    confirmButtonTitle: "Delete Notebook",
                    isDestructive: true
                ) {
                    store.deleteCollection(col.id)
                }
            } label: {
                Label("Delete Notebook…", systemImage: "trash")
            }
        } else if col.containerKind == .collection {
            Divider()

            Button {
                store.editingCollection = col
            } label: {
                Label("Edit Collection…", systemImage: "pencil")
            }

            Button {
                store.newCollectionDefaultParentID = col.id
                store.showNewCollectionSheet = true
            } label: {
                Label("New Sub-collection…", systemImage: "folder.badge.plus")
            }

            if col.isLocked && store.isCollectionUnlocked(col) {
                Button {
                    store.lockCollectionSession(col.id)
                } label: {
                    Label("Lock Collection", systemImage: "lock.fill")
                }
            }

            Divider()
            Button(role: .destructive) {
                store.requestDeleteCollectionConfirmation(col.id)
            } label: {
                Label("Delete Collection…", systemImage: "trash")
            }
        }
    }
}

/// Reusable per-document `Card Preview` & `Card Style` menu items shared across document context menus and the Document `⋯` toolbar menu.
public struct CurioDocumentCardOptionsMenu: View {
    @Bindable var store: WorkspaceStore
    public let document: DocumentRecord
    public let collection: CollectionSchema

    public init(store: WorkspaceStore, document: DocumentRecord, collection: CollectionSchema) {
        self.store = store
        self.document = document
        self.collection = collection
    }

    public var body: some View {
        let isNote = collection.containerKind.isNoteContainer
        let fields = store.fieldsByCollection[collection.id] ?? []
        let imageFields = isNote ? [] : fields.filter { $0.kind == .image }
        let addressFields = isNote ? [] : CurioCollectionMapResolver.anyAddressFields(in: fields)
        let effectivePreview = document.cardPreviewMode ?? collection.cardPreviewMode
        let effectivePreviewFieldID = document.cardPreviewFieldID ?? collection.cardPreviewFieldID
        let effectiveStyle = document.resolvedGalleryCardStyle(in: collection)
        let activeMode = store.inlineModeByCollectionID[collection.id]
            ?? (store.inlineGalleryCollectionIDs.contains(collection.id) ? .gallery : .list)

        if activeMode != .table {
            let previewTagBinding = Binding<String>(
                get: {
                    if effectivePreview == .specificImageField, let fid = effectivePreviewFieldID {
                        return "field:\(fid.uuidString)"
                    }
                    if effectivePreview == .mapPreview {
                        let resolvedMapID = effectivePreviewFieldID ?? addressFields.first?.id
                        if let mid = resolvedMapID {
                            return "map:\(mid.uuidString)"
                        }
                    }
                    return effectivePreview.rawValue
                },
                set: { tag in
                    if tag.hasPrefix("field:"),
                       let fid = UUID(uuidString: String(tag.dropFirst("field:".count))) {
                        store.setDocumentCardPreviewMode(.specificImageField, fieldID: fid, for: document.id)
                    } else if tag.hasPrefix("map:"),
                              let mid = UUID(uuidString: String(tag.dropFirst("map:".count))) {
                        store.setDocumentCardPreviewMode(.mapPreview, fieldID: mid, for: document.id)
                    } else if let mode = CollectionCardPreviewMode(rawValue: tag) {
                        store.setDocumentCardPreviewMode(mode, fieldID: nil, for: document.id)
                    }
                }
            )

            Menu {
                Section("Card Preview") {
                    Picker("Card Preview", selection: previewTagBinding) {
                        Label("Automatic", systemImage: "sparkles")
                            .tag(CollectionCardPreviewMode.automatic.rawValue)
                        Label(isNote ? "Note Cover" : "Document Cover", systemImage: "photo.artframe")
                            .tag(CollectionCardPreviewMode.documentCover.rawValue)
                        if !imageFields.isEmpty || !addressFields.isEmpty {
                            Divider()
                            ForEach(imageFields) { imgField in
                                Label(imgField.name, systemImage: "photo")
                                    .tag("field:\(imgField.id.uuidString)")
                            }
                            ForEach(addressFields) { addrField in
                                Label(addressFields.count == 1 ? "Map (\(addrField.name))" : "Map — \(addrField.name)", systemImage: "map")
                                    .tag("map:\(addrField.id.uuidString)")
                            }
                            Divider()
                        }
                        Label("Content / Text Preview", systemImage: "text.alignleft")
                            .tag(CollectionCardPreviewMode.contentPreview.rawValue)
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                if activeMode == .gallery {
                    Section("Gallery Style") {
                        Picker(
                            "Card Style",
                            selection: Binding<GalleryCardStyle>(
                                get: { effectiveStyle },
                                set: { store.setDocumentCardStyle($0, for: document.id) }
                            )
                        ) {
                            ForEach(GalleryCardStyle.allCases) { style in
                                Label(style.displayName, systemImage: style.symbolName).tag(style)
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }
                }
            } label: {
                Label("Card Appearance", systemImage: effectivePreview.symbolName)
            }
        }
    }
}

extension MainWorkspaceView {
    @ViewBuilder
    func collectionMapSectionView(for col: CollectionSchema) -> some View {
        let colFields = store.fieldsByCollection[col.id] ?? []
        if let mapField = CurioCollectionMapResolver.primaryCollectionMapField(in: colFields) {
            let entries = CurioCollectionMapResolver.collectPinEntries(
                documents: store.visibleDocuments,
                fields: colFields
            )
            CurioCollectionMultiPinMapCardView(
                collectionName: col.name,
                accentHex: col.accentHex,
                entries: entries,
                mapDisplaySize: mapField.configuration.collectionMapDisplay,
                selectedDocumentID: store.primarySelectedDocument?.id,
                onSelectDocument: { docID in
                    CurioFocusHelper.resignActiveTextInput()
                    if store.activeInlineMode == .gallery {
                        isDocumentListCollapsedByUser = false
                        compactPreferDocumentList = false
                        store.openDocumentFromInlineGallery(docID)
                    } else {
                        store.selectedDocumentIDs = [docID]
                        store.isInspectorVisible = true
                        compactPreferDocumentList = false
                    }
                },
                onChangeMapDisplaySize: { nextSize in
                    setCollectionMapDisplay(nextSize, for: col)
                },
                onOpenFullMap: {
                    store.showCollectionMapSheet = true
                },
                onPersistResolvedCoordinates: { docID, fieldID, lat, lon in
                    guard let doc = store.documentsByID[docID] else { return }
                    var addr = AddressFieldValue.from(doc.values[fieldID])
                    guard !addr.hasValidCoordinates, !addr.isEmpty else { return }
                    addr.latitude = lat
                    addr.longitude = lon
                    store.updateDocumentValue(docID: docID, fieldID: fieldID, value: .address(addr))
                }
            )
        }
    }

    func setCollectionMapDisplay(_ size: AddressMapDisplaySize, for col: CollectionSchema) {
        let colFields = store.fieldsByCollection[col.id] ?? []
        let addrFields = colFields.filter { $0.kind == .address }
        guard !addrFields.isEmpty else { return }
        if size == .none {
            for var f in addrFields where f.configuration.collectionMapDisplay != .none {
                f.configuration.collectionMapDisplay = .none
                store.saveField(f)
            }
        } else {
            var target = CurioCollectionMapResolver.primaryCollectionMapField(in: colFields) ?? addrFields[0]
            target.configuration.collectionMapDisplay = size
            store.saveField(target)
        }
    }
}

// MARK: - Isolated Transient Feedback Views (Avoid Invalidating MainWorkspaceView.body)

struct MainWorkspaceBannerOverlay: View {
    let store: WorkspaceStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let feedback = store.transientFeedback
        ZStack(alignment: .bottom) {
            if let message = feedback.alertBannerMessage {
                HStack(spacing: 10) {
                    Image(systemName: feedback.showUndoDeleteBanner ? "trash" : "info.circle.fill")
                        .foregroundStyle(Color.accentColor)
                    Text(message)
                        .font(CurioTypography.rowTitleSelected)
                    if feedback.showUndoDeleteBanner && !store.undoDeletedStack.isEmpty {
                        Button("Undo") {
                            store.undoLastDelete()
                        }
                        .curioPillButton(prominent: true, compact: true)
                    }
                    Button {
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            feedback.showUndoDeleteBanner = false
                            feedback.alertBannerMessage = nil
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(CurioTypography.badge)
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 24)
                            .contentShape(Circle())
                    }
                    .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
                    .accessibilityLabel("Dismiss notification")
                }
                .padding(.horizontal, CurioSpacing.md)
                .padding(.vertical, 10)
                .curioLiquidGlass(cornerRadius: 22)
                .padding(.bottom, CurioSpacing.lg)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .scale(scale: 0.96, anchor: .bottom)
                            .combined(with: .move(edge: .bottom))
                            .combined(with: .opacity)
                )
                .task(id: message) {
                    NSAccessibility.post(
                        element: NSApp as Any,
                        notification: .announcementRequested,
                        userInfo: [
                            .announcement: message,
                            .priority: NSAccessibilityPriorityLevel.high.rawValue
                        ]
                    )
                    let baseDuration = feedback.showUndoDeleteBanner ? 4.8 : 3.2
                    let effectiveDuration = NSWorkspace.shared.isVoiceOverEnabled
                        ? (feedback.showUndoDeleteBanner ? 8.5 : 6.0)
                        : baseDuration
                    try? await Task.sleep(for: .seconds(effectiveDuration))
                    if feedback.alertBannerMessage == message {
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            feedback.showUndoDeleteBanner = false
                            feedback.alertBannerMessage = nil
                        }
                    }
                }
            }
        }
        .animation(
            reduceMotion ? .easeOut(duration: 0.14) : CurioMotion.stateSpring,
            value: feedback.alertBannerMessage
        )
    }
}

struct MainWorkspaceSyncToolbarButton: View {
    let store: WorkspaceStore
    let slotWidth: CGFloat

    var body: some View {
        let isRunningSync = store.transientFeedback.isRunningSyncNow
        CurioToolbarCapsuleActionSlot(
            systemImage: "arrow.triangle.2.circlepath",
            slotWidth: slotWidth,
            isActive: store.showLinkedDevicesSheet || isRunningSync,
            showsStatusDot: store.hasLinkedSyncPeers,
            rotatesWhileActive: isRunningSync,
            helpText: store.syncToolbarHelpText,
            accessibilityTitle: "Linked Devices & Sync"
        ) {
            CurioFocusHelper.resignActiveTextInput()
            store.openLinkedDevicesSheet()
        }
        .background(CurioToolbarIdentifierProbe(id: "curio.sidebar.syncButton"))
    }
}
