import AppKit
import CurioCore
import SwiftUI
import UniformTypeIdentifiers

public struct MainWorkspaceView: View {
    @Bindable var store: WorkspaceStore
    @State var isSidebarVisible: Bool = true
    @State var sidebarColumnWidth: CGFloat = CurioTopBarMetrics.sidebarWidth
    @State var sidebarDragStartWidth: CGFloat?
    @State var isHoveringSidebarResizeHandle: Bool = false
    @State var sidebarElasticOffset: CGFloat = 0
    @State var sidebarBoundaryTension: CGFloat = 0
    @State var sidebarResizeCursor = CurioResizeCursorController(cursor: { .resizeLeftRight })
    @State var listColumnWidth: CGFloat = CurioTopBarMetrics.listColumnDefaultWidth
    @State var galleryColumnWidth: CGFloat = 396
    @State var isDocumentListCollapsedByUser: Bool = false
    @State var reopenEdgeDragActive: Bool = false
    @State var reopenEdgeCursor = CurioResizeCursorController(cursor: { .resizeRight })
    @State var compactPreferDocumentList: Bool = false
    @State var dragStartWidth: CGFloat?
    @State var isHoveringResizeHandle: Bool = false
    @State var columnElasticOffset: CGFloat = 0
    @State var columnBoundaryTension: CGFloat = 0
    @State var columnResizeCursor = CurioResizeCursorController(cursor: { .resizeLeftRight })
    @State var lastSeparatorBoundaryHapticTime: TimeInterval = 0
    @State var isPinnedSectionExpanded: Bool = true
    @State var expandedParentIDs: Set<UUID>
    @State var isUnifiedSearchFocused: Bool = false
    @State var draggedSidebarContainerID: UUID?
    @State var hoveredSidebarDropTargetID: UUID?
    @State var hoveredDocumentCardID: UUID?
    @State var isWorkspaceWindowActive: Bool = true
    @Namespace var workspaceToolbarGlassNS
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.curioStaticSnapshotMode) var staticSnapshotMode

    var externalSidebarWidthBinding: Binding<CGFloat>?
    var externalListWidthBinding: Binding<CGFloat>?
    var externalGalleryWidthBinding: Binding<CGFloat>?

    var showsActiveSidebarSelection: Bool {
        staticSnapshotMode || isWorkspaceWindowActive
    }

    var activeSidebarWidthState: CGFloat {
        externalSidebarWidthBinding?.wrappedValue ?? sidebarColumnWidth
    }

    func setSidebarWidthState(_ newValue: CGFloat) {
        sidebarColumnWidth = newValue
        externalSidebarWidthBinding?.wrappedValue = newValue
    }

    var activeListWidthState: CGFloat {
        externalListWidthBinding?.wrappedValue ?? listColumnWidth
    }

    func setListWidthState(_ newValue: CGFloat) {
        listColumnWidth = newValue
        externalListWidthBinding?.wrappedValue = newValue
    }

    var activeGalleryWidthState: CGFloat {
        externalGalleryWidthBinding?.wrappedValue ?? galleryColumnWidth
    }

    func setGalleryWidthState(_ newValue: CGFloat) {
        galleryColumnWidth = newValue
        externalGalleryWidthBinding?.wrappedValue = newValue
    }

    public init(
        store: WorkspaceStore,
        initialExpandedParentIDs: Set<UUID> = [],
        sidebarWidthBinding: Binding<CGFloat>? = nil,
        listWidthBinding: Binding<CGFloat>? = nil,
        galleryWidthBinding: Binding<CGFloat>? = nil
    ) {
        self.store = store
        self.externalSidebarWidthBinding = sidebarWidthBinding
        self.externalListWidthBinding = listWidthBinding
        self.externalGalleryWidthBinding = galleryWidthBinding
        self._isSidebarVisible = State(initialValue: store.isSidebarVisible)
        self._expandedParentIDs = State(initialValue: initialExpandedParentIDs)
    }

    func maxAllowedSidebarWidth(for windowWidth: CGFloat, preservingSplit: Bool) -> CGFloat {
        let standardSplitReserve = CurioTopBarMetrics.listColumnMinWidth + 8 + CurioTopBarMetrics.detailColumnMinWidth
        let minRightReserve: CGFloat = {
            guard preservingSplit else { return 432 }
            if isGallerySplitContext && (windowWidth - CurioTopBarMetrics.sidebarMinWidth) < standardSplitReserve {
                return 568
            }
            return standardSplitReserve
        }()
        return max(
            CurioTopBarMetrics.sidebarMinWidth,
            min(CurioTopBarMetrics.sidebarMaxWidth, (windowWidth - minRightReserve).rounded(.down))
        )
    }

    func resolvedSidebarWidth(for windowWidth: CGFloat) -> CGFloat {
        guard isSidebarVisible else { return 0 }
        let minSplitRightWidth: CGFloat = isGallerySplitContext
            ? 568
            : (CurioTopBarMetrics.listColumnMinWidth + 8 + CurioTopBarMetrics.detailColumnMinWidth)
        let splitFitsAtMinSidebar = (windowWidth - CurioTopBarMetrics.sidebarMinWidth) >= minSplitRightWidth
        let hasSplitOpen = splitFitsAtMinSidebar
            && store.isInspectorVisible
            && store.primarySelectedDocument != nil
            && !isDocumentListCollapsedByUser
            && (!store.isActiveCollectionWideInlineMode || (store.activeInlineMode == .gallery && store.isViewingDocumentFromGallery))
        let upper = maxAllowedSidebarWidth(for: windowWidth, preservingSplit: hasSplitOpen)
        let base = min(upper, max(CurioTopBarMetrics.sidebarMinWidth, activeSidebarWidthState))
        let elastic = reduceMotion ? 0 : sidebarElasticOffset
        return max(232, min(windowWidth - 360, base + elastic))
    }

    var isGallerySplitContext: Bool {
        let isCollectionGallery = store.activeInlineMode == .gallery && !store.showingFavoritesOnly
        let isPinnedGallery = store.showingFavoritesOnly && store.pinnedLayoutMode == .masonry
        return (isCollectionGallery || isPinnedGallery) && !store.isSearchingWorkspace
    }

    var activeListColumnMinWidth: CGFloat {
        CurioTopBarMetrics.listColumnMinWidth
    }

    var activeListColumnMaxWidth: CGFloat {
        isGallerySplitContext ? 620 : CurioTopBarMetrics.listColumnMaxWidth
    }

    func effectiveListColumnBounds(in rightWidth: CGFloat) -> (minWidth: CGFloat, maxWidth: CGFloat, minDetailWidth: CGFloat) {
        let standardTotal = CurioTopBarMetrics.listColumnMinWidth + 8 + CurioTopBarMetrics.detailColumnMinWidth
        let collapsedFloor: CGFloat = isSidebarVisible ? activeListColumnMinWidth : 344
        let baseMinListW: CGFloat = (isGallerySplitContext && rightWidth < standardTotal)
            ? (isSidebarVisible ? 248 : 320)
            : collapsedFloor
        let minDetailW: CGFloat = (isGallerySplitContext && rightWidth < standardTotal) ? 324 : CurioTopBarMetrics.detailColumnMinWidth
        let minListW = min(baseMinListW, max(activeListColumnMinWidth, rightWidth - minDetailW - 8))
        let maxListW = max(minListW, min(activeListColumnMaxWidth, rightWidth - minDetailW - 8))
        return (minListW, maxListW, minDetailW)
    }

    /// True when `rightWidth` can comfortably fit BOTH Document List/Gallery (`>= 284pt`) and Document Detail (`>= 380pt`) side-by-side without squishing.
    func canFitListAndDetail(in rightWidth: CGFloat) -> Bool {
        rightWidth >= (CurioTopBarMetrics.listColumnMinWidth + 8 + CurioTopBarMetrics.detailColumnMinWidth)
    }

    /// True strictly when the List pane is visible and active (never in Table, Gallery, Board, Locked, Multi-Select, Modal Sheet, or Full-Width Detail).
    func isListViewSwipeActive(for rightWidth: CGFloat) -> Bool {
        guard store.isTrackpadListSwipeAllowed else { return false }
        let canFitSplit = canFitListAndDetail(in: rightWidth)
        let hasOpenDocument = store.isInspectorVisible && store.primarySelectedDocument != nil
        let showOnlyDetail = hasOpenDocument && (
            isDocumentListCollapsedByUser
                || (!canFitSplit && !compactPreferDocumentList)
        )
        return !showOnlyDetail
    }

    /// Gallery cards scale cleanly down to compact 1–2 column masonry (`>= 236pt`), keeping both collection items and document detail in view on narrower windows.
    func canFitGalleryAndDetail(in rightWidth: CGFloat) -> Bool {
        rightWidth >= 568
    }

    func resolvedListColumnWidth(in rightWidth: CGFloat) -> CGFloat {
        let bounds = effectiveListColumnBounds(in: rightWidth)
        let desiredWidth = isGallerySplitContext ? activeGalleryWidthState : activeListWidthState
        let base = min(bounds.maxWidth, max(bounds.minWidth, desiredWidth))
        let elastic = reduceMotion ? 0 : columnElasticOffset
        let hardMin = max(224, bounds.minWidth - 20)
        let hardMax = max(hardMin, rightWidth - max(312, bounds.minDetailWidth - 24))
        return max(hardMin, min(hardMax, base + elastic))
    }

    /// Exact width for Column 2's unified toolbar segment locked 1:1 to the split divider center (`listWidth + 4pt`),
    /// so `[⋯]`, the page divider, `[New Document]`, and the Document Title always move in exact lockstep with constant spacing.
    public static func continuousColumnTwoToolbarWidth(
        in rightWidth: CGFloat,
        listWidth: CGFloat,
        isSidebarVisible: Bool,
        hasBackButton: Bool
    ) -> CGFloat {
        min(max(0, rightWidth), listWidth + 4.0)
    }

    func resolvedColumnTwoToolbarWidth(in rightWidth: CGFloat, listWidth: CGFloat) -> CGFloat {
        Self.continuousColumnTwoToolbarWidth(
            in: rightWidth,
            listWidth: listWidth,
            isSidebarVisible: isSidebarVisible,
            hasBackButton: store.canNavigateBack && !store.isSearchingWorkspace
        )
    }

    public var body: some View {
        GeometryReader { windowGeo in
            let liveWindowW = max(CurioTopBarMetrics.windowMinWidth, windowGeo.size.width)
            let liveWindowH = max(320, windowGeo.size.height)
            let sidebarW = resolvedSidebarWidth(for: liveWindowW)
            let rightW = max(360, liveWindowW - sidebarW)

            ZStack(alignment: .bottom) {
                // Unified content-layer workspace canvas across all columns + AppKit 52pt traffic-light alignment
                CurioColumnBackground()
                    .background(CurioWindowTrafficLightAligner())
                    .background(
                        CurioWindowActiveAppearanceObserver { active in
                            if isWorkspaceWindowActive != active {
                                var tx = Transaction()
                                tx.disablesAnimations = true
                                withTransaction(tx) {
                                    isWorkspaceWindowActive = active
                                }
                            }
                        }
                    )

                HStack(spacing: 0) {
                    // COLUMN 1: Full-Height Translucent Resizable Sidebar (Only toggled by button; slider grows/shrinks 248..360pt)
                    if isSidebarVisible {
                        sidebarColumn
                            .frame(width: sidebarW, height: liveWindowH)
                            .overlay(alignment: .trailing) {
                                sidebarResizeHandle(windowWidth: liveWindowW, currentSidebarWidth: sidebarW)
                            }
                            .transition(.move(edge: .leading).combined(with: .opacity))
                    }

                    // RIGHT WORKSPACE AREA: Strictly bounded to `rightW` so child content can NEVER overflow the window!
                    workspaceMainColumns(rightWidth: rightW)
                        .frame(width: rightW, height: liveWindowH)
                        .clipped()
                        .background(CurioSwipeWindowModeGate(isListSwipeAllowed: isListViewSwipeActive(for: rightW)))
                }
                .frame(width: liveWindowW, height: liveWindowH, alignment: .leading)
                .coordinateSpace(.named("curioWorkspaceSplit"))
                .ignoresSafeArea(.container, edges: .top)
                .allowsHitTesting(!store.isOnboardingTutorialActive)

                // Floating Liquid Glass Toast / Alert Banner (Supports 1-Click Undo on Document Deletion)
                if let message = store.alertBannerMessage {
                    HStack(spacing: 10) {
                        Image(systemName: store.showUndoDeleteBanner ? "trash" : "info.circle.fill")
                            .foregroundStyle(Color.accentColor)
                        Text(message)
                            .font(CurioTypography.rowTitleSelected)
                        if store.showUndoDeleteBanner && !store.undoDeletedStack.isEmpty {
                            Button("Undo") {
                                store.undoLastDelete()
                            }
                            .curioPillButton(prominent: true, compact: true)
                        }
                        Button {
                            CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                store.showUndoDeleteBanner = false
                                store.alertBannerMessage = nil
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
                        let baseDuration = store.showUndoDeleteBanner ? 4.8 : 3.2
                        let effectiveDuration = NSWorkspace.shared.isVoiceOverEnabled
                            ? (store.showUndoDeleteBanner ? 8.5 : 6.0)
                            : baseDuration
                        try? await Task.sleep(for: .seconds(effectiveDuration))
                        if store.alertBannerMessage == message {
                            CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                store.showUndoDeleteBanner = false
                                store.alertBannerMessage = nil
                            }
                        }
                    }
                }

                // Full-Window App Lock Shield (Touch ID / Login Password) or Inactive-Window Privacy Shield (`SEC-07`)
                if store.isAppLocked {
                    MacAppLockOverlayView(store: store)
                        .ignoresSafeArea()
                        .transition(.opacity)
                        .zIndex(90)
                } else if !store.isApplicationActive && CurioPrivacyPolicy.shared.blurWhenInactive {
                    let shieldTitle: String = {
                        if !store.showingFavoritesOnly,
                           !store.isSearchingWorkspace,
                           let activeCol = store.activeCollection,
                           activeCol.isLocked,
                           store.isCollectionUnlocked(activeCol) {
                            return "\(activeCol.name) Hidden in Background"
                        }
                        return "Curio Hidden in Background"
                    }()
                    ZStack {
                        Rectangle()
                            .fill(.ultraThinMaterial)
                        VStack(spacing: 10) {
                            Image(systemName: "lock.shield.fill")
                                .font(.system(size: 30, weight: .medium))
                                .foregroundStyle(.secondary)
                            Text(shieldTitle)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .transition(.opacity)
                    .zIndex(85)
                }
            }
            .frame(width: liveWindowW, height: liveWindowH)
            .overlayPreferenceValue(CurioOnboardingAnchorPreferenceKey.self) { anchors in
                if (store.tourCoordinator.isWelcomePresented || store.isOnboardingTutorialActive)
                    && !store.isAppLocked
                    && !staticSnapshotMode {
                    MacOnboardingTutorialCalloutOverlay(
                        store: store,
                        sidebarWidth: isSidebarVisible ? sidebarW : 0,
                        anchors: anchors
                    )
                    .transition(.opacity)
                }
            }
            .animation(
                reduceMotion ? .easeOut(duration: 0.14) : CurioMotion.stateSpring,
                value: store.alertBannerMessage
            )
        }
        .ignoresSafeArea(.container, edges: .top)
        .onAppear {
            store.applyWindowScreenCaptureProtection()
            enforceMinimumWorkspaceWindowSize()
            if !staticSnapshotMode && !store.isAppLocked {
                store.presentInitialOnboardingTutorialIfNeeded()
            }
        }
        .onChange(of: store.isAppLocked) { _, locked in
            if !locked && !staticSnapshotMode {
                store.presentInitialOnboardingTutorialIfNeeded()
            }
        }
        .onChange(of: store.selectedCollectionID) { _, _ in
            isDocumentListCollapsedByUser = false
            compactPreferDocumentList = true
        }
        .onChange(of: store.showingFavoritesOnly) { _, _ in
            isDocumentListCollapsedByUser = false
            compactPreferDocumentList = true
        }
        .onChange(of: store.isSidebarVisible) { _, newVisible in
            if isSidebarVisible != newVisible {
                CurioFocusHelper.resignActiveTextInput()
                CurioMotion.perform(reduceMotion: reduceMotion) {
                    isSidebarVisible = newVisible
                }
            }
        }
        // Isolated modal sheet host so opening/closing any sheet never invalidates `MainWorkspaceView.body`
        .background {
            WorkspaceModalSheetsHost(store: store)
        }
        .alert(
            store.pendingConfirmationPrompt?.title ?? "Confirm Action",
            isPresented: Binding(
                get: { store.pendingConfirmationPrompt != nil },
                set: { if !$0 { store.pendingConfirmationPrompt = nil } }
            )
        ) {
            Button("Cancel", role: .cancel) {
                store.pendingConfirmationPrompt = nil
            }
            if let prompt = store.pendingConfirmationPrompt {
                Button(prompt.confirmButtonTitle, role: prompt.isDestructive ? .destructive : nil) {
                    let action = prompt.onConfirm
                    store.pendingConfirmationPrompt = nil
                    DispatchQueue.main.async { action() }
                }
            }
        } message: {
            if let prompt = store.pendingConfirmationPrompt {
                Text(prompt.message)
            }
        }
    }

    // MARK: - Workspace Columns Router (Unified 52pt Apple Notes Toolbar Across List, Gallery & Single-Document Views)

    @ViewBuilder
    func workspaceMainColumns(rightWidth: CGFloat) -> some View {
        if !store.showingFavoritesOnly,
           !store.isSearchingWorkspace,
           let lockedCol = store.activeCollection,
           !store.isCollectionUnlocked(lockedCol) {
            VStack(spacing: 0) {
                lockedCollectionTopBar(lockedCol, rightWidth: rightWidth)
                lockedCollectionView(lockedCol)
            }
            .frame(width: rightWidth)
            .frame(maxHeight: .infinity)
        } else if store.isActiveCollectionWideInlineMode,
                  !store.isSearchingWorkspace,
                  let col = store.activeCollection {
            let inlineMode = store.activeInlineMode
            let canFitSplit = inlineMode == .gallery
                ? canFitGalleryAndDetail(in: rightWidth)
                : false
            let hasGalleryDetailOpen = store.isViewingDocumentFromGallery
                && store.isInspectorVisible
                && store.primarySelectedDocument != nil
            let showOnlyDetail = hasGalleryDetailOpen && (
                inlineMode == .table
                    || inlineMode == .kanban
                    || isDocumentListCollapsedByUser
                    || (!canFitSplit && !compactPreferDocumentList)
            )

            if showOnlyDetail {
                // Full-width detail with `< Collection` back button (always used for Table/Board; compact fallback for Gallery)
                let count = store.visibleDocuments.count
                DocumentDetailColumnView(
                    store: store,
                    embedsHeaderBar: true,
                    containerWidth: rightWidth,
                    showLeadingWindowControls: !isSidebarVisible,
                    leadingWindowControls: AnyView(windowLeadingControlCluster),
                    galleryBackInfo: (
                        title: col.name,
                        countText: col.formattedItemCount(count),
                        onBack: {
                            CurioMotion.perform(reduceMotion: reduceMotion) {
                                if isDocumentListCollapsedByUser && canFitSplit {
                                    isDocumentListCollapsedByUser = false
                                } else {
                                    store.returnToInlineGalleryGrid()
                                }
                            }
                        }
                    ),
                    isSearchFieldFocused: $isUnifiedSearchFocused,
                    externalGlassNamespace: workspaceToolbarGlassNS
                )
                .frame(width: rightWidth)
                .frame(maxHeight: .infinity)
                .overlay(alignment: .leading) {
                    if canFitSplit && isDocumentListCollapsedByUser {
                        documentListReopenEdgeHandle
                    }
                }
            } else {
                let showSplitDetail = hasGalleryDetailOpen && canFitSplit && !isDocumentListCollapsedByUser
                let galleryPaneW = showSplitDetail ? resolvedListColumnWidth(in: rightWidth) : rightWidth
                let detailW = max(324, rightWidth - galleryPaneW - 8)
                let selectInlineDoc: (UUID) -> Void = { docID in
                    CurioFocusHelper.resignActiveTextInput()
                    CurioMotion.perform(reduceMotion: reduceMotion) {
                        isDocumentListCollapsedByUser = false
                        compactPreferDocumentList = false
                        store.openDocumentFromInlineGallery(docID)
                    }
                }
                let editInlineDoc: (UUID) -> Void = { docID in
                    CurioFocusHelper.resignActiveTextInput()
                    CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                        isDocumentListCollapsedByUser = false
                        compactPreferDocumentList = false
                        store.beginInlineDocumentEditing(for: docID)
                    }
                }

                ZStack(alignment: .topLeading) {
                    HStack(spacing: 0) {
                        ZStack {
                            switch inlineMode {
                            case .table:
                                InlineWorkspaceTablePane(
                                    store: store,
                                    collection: col,
                                    isSplitMode: showSplitDetail,
                                    onSelectDocument: selectInlineDoc,
                                    onEditDocument: editInlineDoc,
                                    documentContextMenu: { doc in
                                        documentRichContextMenuItems(for: doc, showCollectionJump: false)
                                    }
                                )
                                .id("table-\(col.id.uuidString)")
                                .transition(.curioPageDissolve(reduceMotion: reduceMotion))
                            case .kanban:
                                InlineWorkspaceKanbanPane(
                                    store: store,
                                    collection: col,
                                    isSplitMode: showSplitDetail,
                                    onSelectDocument: selectInlineDoc,
                                    onEditDocument: editInlineDoc,
                                    documentContextMenu: { doc in
                                        documentRichContextMenuItems(for: doc, showCollectionJump: false)
                                    }
                                )
                                .id("kanban-\(col.id.uuidString)")
                                .transition(.curioPageDissolve(reduceMotion: reduceMotion))
                            case .list, .gallery:
                                unifiedGalleryPane(
                                    for: col,
                                    isSplitMode: showSplitDetail,
                                    paneWidth: galleryPaneW
                                )
                                .id("gallery-\(col.id.uuidString)")
                                .transition(.curioPageDissolve(reduceMotion: reduceMotion))
                            }
                        }
                        .frame(width: galleryPaneW)
                        .frame(maxHeight: .infinity)
                        .background(CurioToolbarIdentifierProbe(id: "curio.workspace.documentList"))

                        if showSplitDetail {
                            columnResizeHandle(rightWidth: rightWidth, currentListWidth: galleryPaneW)

                            DocumentDetailColumnView(
                                store: store,
                                embedsHeaderBar: false,
                                containerWidth: detailW,
                                isSearchFieldFocused: $isUnifiedSearchFocused,
                                externalGlassNamespace: workspaceToolbarGlassNS
                            )
                            .frame(width: detailW)
                            .frame(maxHeight: .infinity)
                            .clipped()
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                        }
                    }
                    .frame(width: rightWidth)

                    if showSplitDetail {
                        unifiedThreeColumnTopBar(rightWidth: rightWidth, listWidth: galleryPaneW)
                            .frame(width: rightWidth)
                    } else {
                        fullWidthGalleryTopBar(for: col, rightWidth: rightWidth)
                            .frame(width: rightWidth)
                    }
                }
                .frame(width: rightWidth)
                .frame(maxHeight: .infinity)
            }
        } else {
            let canFitSplit = canFitListAndDetail(in: rightWidth)
            let hasOpenDocument = store.isInspectorVisible && store.primarySelectedDocument != nil
            let showOnlyDetail = hasOpenDocument && (
                isDocumentListCollapsedByUser
                    || (!canFitSplit && !compactPreferDocumentList)
            )

            if showOnlyDetail {
                let listTitle: String = {
                    if store.isSearchingWorkspace { return "Search" }
                    if store.showingFavoritesOnly { return "Pinned" }
                    return store.activeCollection?.name ?? "Documents"
                }()
                let count = store.visibleDocuments.count
                DocumentDetailColumnView(
                    store: store,
                    embedsHeaderBar: true,
                    containerWidth: rightWidth,
                    showLeadingWindowControls: !isSidebarVisible,
                    leadingWindowControls: AnyView(windowLeadingControlCluster),
                    galleryBackInfo: (
                        title: listTitle,
                        countText: store.activeCollection?.formattedItemCount(count) ?? "\(count) \(count == 1 ? "document" : "documents")",
                        onBack: {
                            CurioMotion.perform(reduceMotion: reduceMotion) {
                                isDocumentListCollapsedByUser = false
                                compactPreferDocumentList = true
                                if activeListWidthState < CurioTopBarMetrics.listColumnMinWidth {
                                    setListWidthState(CurioTopBarMetrics.listColumnDefaultWidth)
                                }
                            }
                        }
                    ),
                    isSearchFieldFocused: $isUnifiedSearchFocused,
                    externalGlassNamespace: workspaceToolbarGlassNS
                )
                .frame(width: rightWidth)
                .frame(maxHeight: .infinity)
                .overlay(alignment: .leading) {
                    if canFitSplit && isDocumentListCollapsedByUser {
                        documentListReopenEdgeHandle
                    }
                }
            } else {
                // Unified structural identity for Full-Width List AND 3-Column Split List + Detail
                let showSplitDetail = hasOpenDocument && canFitSplit && !isDocumentListCollapsedByUser
                let listPaneW = showSplitDetail ? resolvedListColumnWidth(in: rightWidth) : rightWidth
                let detailW = max(348, rightWidth - listPaneW - 8)

                ZStack(alignment: .topLeading) {
                    HStack(spacing: 0) {
                        documentListColumn(
                            showTrailingSplitBorder: showSplitDetail
                        )
                        .frame(width: listPaneW)
                        .frame(maxHeight: .infinity)
                        .background(CurioToolbarIdentifierProbe(id: "curio.workspace.documentList"))

                        if showSplitDetail {
                            columnResizeHandle(rightWidth: rightWidth, currentListWidth: listPaneW)

                            DocumentDetailColumnView(
                                store: store,
                                embedsHeaderBar: false,
                                containerWidth: detailW,
                                isSearchFieldFocused: $isUnifiedSearchFocused,
                                externalGlassNamespace: workspaceToolbarGlassNS
                            )
                            .frame(width: detailW)
                            .frame(maxHeight: .infinity)
                            .clipped()
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                        }
                    }
                    .frame(width: rightWidth)

                    if showSplitDetail {
                        unifiedThreeColumnTopBar(rightWidth: rightWidth, listWidth: listPaneW)
                            .frame(width: rightWidth)
                    } else {
                        fullWidthDocumentListTopBar(rightWidth: rightWidth)
                            .frame(width: rightWidth)
                    }
                }
                .frame(width: rightWidth)
                .frame(maxHeight: .infinity)
            }
        }
    }

    /// Unified `52pt` top toolbar spanning Column 2 + Column 3, locked 1:1 to the split divider center (`listWidth + 4pt`)
    /// so `[⋯]`, the page divider, `[New Document]`, and the Document Title always move at the exact same speed with constant spacing.
    func unifiedThreeColumnTopBar(rightWidth: CGFloat, listWidth: CGFloat) -> some View {
        let col2ToolbarW = resolvedColumnTwoToolbarWidth(in: rightWidth, listWidth: listWidth)
        let detailToolbarW = max(240, rightWidth - col2ToolbarW)

        return ZStack(alignment: .bottomLeading) {
            CurioToolbarWindowDragArea()

            HStack(spacing: 0) {
                columnTwoHeaderBar(availableWidth: col2ToolbarW)
                    .frame(width: col2ToolbarW, height: CurioTopBarMetrics.height)

                DocumentDetailToolbarSegment(
                    store: store,
                    availableWidth: detailToolbarW,
                    showLeadingWindowControls: false,
                    leadingPadding: 12,
                    trailingPadding: 14,
                    isSearchFieldFocused: $isUnifiedSearchFocused,
                    externalGlassNamespace: workspaceToolbarGlassNS
                )
                .frame(width: detailToolbarW, height: CurioTopBarMetrics.height)
            }
            .frame(width: rightWidth, height: CurioTopBarMetrics.height)
        }
        .frame(width: rightWidth, height: CurioTopBarMetrics.height)
    }

    // MARK: - Immutable Fixed-Coordinate Window Control (`[Sidebar]` `36x36pt` at `x = 96pt, centerY = 26pt`)

    /// Pinned at `(x = 96..132pt, centerY = 26pt)` whether the sidebar is open or closed — ONLY this button toggles the sidebar!
    var windowLeadingControlCluster: some View {
        CurioToolbarCircleButton(
            systemImage: "sidebar.left",
            helpText: isSidebarVisible ? "Hide Sidebar" : "Show Sidebar",
            accessibilityTitle: isSidebarVisible ? "Hide Sidebar" : "Show Sidebar"
        ) {
            CurioFocusHelper.resignActiveTextInput()
            CurioMotion.perform(reduceMotion: reduceMotion) {
                isSidebarVisible.toggle()
                store.isSidebarVisible = isSidebarVisible
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .layoutPriority(2)
    }

    func enforceMinimumWorkspaceWindowSize() {
        DispatchQueue.main.async {
            for win in NSApp.windows where win.styleMask.contains(.resizable) && win.sheetParent == nil {
                let minW = CurioTopBarMetrics.windowMinWidth
                let minH = CurioTopBarMetrics.windowMinHeight
                win.contentMinSize = NSSize(width: minW, height: minH)
                let contentRect = win.contentLayoutRect
                if contentRect.width > 100 && (contentRect.width < minW || contentRect.height < minH) {
                    var frame = win.frame
                    let neededW = max(0, minW - contentRect.width)
                    let neededH = max(0, minH - contentRect.height)
                    frame.size.width += neededW
                    frame.origin.y -= neededH
                    frame.size.height += neededH
                    win.setFrame(frame, display: true, animate: false)
                }
            }
        }
    }

    /// Always displays standalone `36x36pt` circular `[Settings]` and `[+]` buttons alongside `[Sidebar]` (`sidebarMinWidth = 248pt` ensures all 3 circles always fit).
    var sidebarTrailingHeaderControls: some View {
        HStack(spacing: 8) {
            CurioToolbarCircleButton(
                systemImage: "gearshape",
                helpText: "Settings (⌘,)",
                accessibilityTitle: "Settings"
            ) {
                CurioFocusHelper.resignActiveTextInput()
                store.settingsInitialSubpage = nil
                store.showAppSettingsSheet = true
            }
            .background(CurioToolbarIdentifierProbe(id: "curio.sidebar.settingsButton"))

            CurioToolbarCircleMenu(
                systemImage: "plus",
                helpText: "Create New…",
                accessibilityTitle: "Create New"
            ) {
                Button {
                    CurioFocusHelper.resignActiveTextInput()
                    store.newCollectionDefaultParentID = nil
                    store.showNewCollectionSheet = true
                } label: {
                    Label("New Collection…", systemImage: "folder.badge.plus")
                }

                let unlockedCollections = store.collections.filter {
                    $0.containerKind == .collection && store.isCollectionUnlocked($0)
                }
                Menu {
                    if unlockedCollections.isEmpty {
                        Button {
                            CurioFocusHelper.resignActiveTextInput()
                            store.newCollectionDefaultParentID = nil
                            store.showNewCollectionSheet = true
                        } label: {
                            Label("Create a Collection First…", systemImage: "folder.badge.plus")
                        }
                    } else {
                        ForEach(unlockedCollections) { col in
                            Button {
                                CurioFocusHelper.resignActiveTextInput()
                                store.selectCollection(col.id)
                                store.beginNewDocumentSheet(in: col.id)
                            } label: {
                                Label(col.name, systemImage: col.iconName)
                            }
                        }
                    }
                } label: {
                    Label("New Document", systemImage: "doc.badge.plus")
                }

                Divider()

                Button {
                    CurioFocusHelper.resignActiveTextInput()
                    store.editingNotebookSheetTarget = nil
                    store.showNotebookEditorSheet = true
                } label: {
                    Label("New Notebook…", systemImage: "book.pages")
                }

                Button {
                    CurioFocusHelper.resignActiveTextInput()
                    _ = store.createAndSelectNewNote(in: store.quickNotesCollection?.id)
                } label: {
                    Label("New Quick Note", systemImage: "square.and.pencil")
                }
            }
            .curioTutorialTarget(
                store.isTutorialStepActive(.makeCollection) && !store.showNewCollectionSheet,
                step: .makeCollection,
                id: "macSidebarTopPlusMenu",
                shape: .circle,
                priority: 22,
                insetPadding: 1
            )
        }
        .fixedSize(horizontal: true, vertical: false)
        .layoutPriority(2)
    }

    // Interactive Sidebar & Column Resize Dividers live in MainWorkspaceSubviews.swift


    // MARK: - COLUMN 1: Craft-Inspired Customizable Sidebar (Cards / Classic + Pinned & Collections)

    var sidebarColumn: some View {
        let _ = store.privacyRefreshRevision
        let isCardStyle = store.sidebarSettings.visualStyle == .cards
        let visibleSections = store.sidebarSettings.sections.filter(\.isVisible)
        let hasPinnedSection = visibleSections.contains(where: { $0.kind == .pinned })

        return ScrollView {
            VStack(alignment: .leading, spacing: isCardStyle ? 10 : 14) {
                if !hasPinnedSection {
                    sidebarWebClipsSection
                        .curioSidebarSectionCard(enabled: isCardStyle)
                }

                ForEach(visibleSections) { pref in
                    switch pref.kind {
                    case .pinned:
                        let pinnedDocs = store.allPinnedDocuments
                        if isCardStyle || !pinnedDocs.isEmpty || store.showingFavoritesOnly {
                            sidebarPinnedSection(pinnedDocs: pinnedDocs)
                                .curioSidebarSectionCard(enabled: isCardStyle)
                        }

                        sidebarWebClipsSection
                            .curioSidebarSectionCard(enabled: isCardStyle)

                    case .notes:
                        sidebarNotesSection
                            .curioSidebarSectionCard(enabled: isCardStyle)

                    case .collections:
                        sidebarCollectionsSection
                            .curioSidebarSectionCard(enabled: isCardStyle)
                    }
                }

                sidebarToolsSection
                    .curioSidebarSectionCard(enabled: isCardStyle)
            }
            .padding(.horizontal, 12)
            .padding(.top, 18)
            .padding(.bottom, 28)
        }
        .contextMenu {
            Button {
                store.showSidebarCustomizeSheet = true
            } label: {
                Label("Customize Sidebar…", systemImage: "slider.horizontal.3")
            }
        }
        .curioFluidScroll(pocketStyle: .sidebar) {
            // Unified 52pt Top Bar: 96pt traffic-light clearance -> `[Sidebar]` (36x36pt) -> `[Settings, +]` shared capsule
            ZStack {
                CurioToolbarWindowDragArea()
                HStack(spacing: 6) {
                    windowLeadingControlCluster
                    Spacer(minLength: 4)
                    sidebarTrailingHeaderControls
                }
                .padding(.leading, CurioTopBarMetrics.trafficLightsClearanceWidth)
                .padding(.trailing, 10)
            }
            .frame(maxWidth: .infinity)
            .frame(height: CurioTopBarMetrics.height)
        }
        .ignoresSafeArea(.container, edges: .top)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .curioFloatingSidebar()
        .background(CurioToolbarIdentifierProbe(id: "curio.workspace.sidebar"))
    }

    func sidebarSectionTitleRow(
        _ title: String,
        trailingContent: AnyView? = nil
    ) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer(minLength: 4)
            if let trailingContent {
                trailingContent
            }
        }
        .padding(.horizontal, 13)
        .padding(.top, 3)
        .padding(.bottom, 3)
    }

    func sidebarPinnedSection(pinnedDocs: [DocumentRecord]) -> some View {
        let previewLimit = store.sidebarSettings.pinnedPreviewLimit
        let inlinePins = previewLimit > 0 ? Array(pinnedDocs.prefix(previewLimit)) : []

        return VStack(alignment: .leading, spacing: 2) {
            sidebarSectionTitleRow(
                "Pinned",
                trailingContent: (!pinnedDocs.isEmpty && previewLimit > 0) ? AnyView(
                    Button {
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            isPinnedSectionExpanded.toggle()
                        }
                    } label: {
                        Image(systemName: "chevron.forward")
                            .font(.system(size: 9.5, weight: .medium))
                            .rotationEffect(.degrees(isPinnedSectionExpanded ? 90 : 0))
                            .foregroundStyle(.tertiary)
                            .frame(width: 18, height: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
                    .animation(CurioMotion.stateSpring, value: isPinnedSectionExpanded)
                    .help(isPinnedSectionExpanded ? "Hide Pinned Preview" : "Show Pinned Preview")
                    .accessibilityLabel(isPinnedSectionExpanded ? "Collapse Pinned preview" : "Expand Pinned preview")
                ) : nil
            )

            sidebarPinnedRow(count: pinnedDocs.count)

            if isPinnedSectionExpanded && !inlinePins.isEmpty {
                VStack(alignment: .leading, spacing: 1.5) {
                    ForEach(inlinePins) { doc in
                        sidebarQuickDocumentRow(doc, contextKind: .pinned)
                    }

                    if pinnedDocs.count > previewLimit {
                        Button {
                            CurioFocusHelper.resignActiveTextInput()
                            CurioMotion.performPageTransition(reduceMotion: reduceMotion) {
                                store.openPinnedPage()
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text("See All Pinned (\(pinnedDocs.count))")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Spacer()
                            }
                            .padding(.horizontal, 13)
                            .padding(.vertical, 5)
                            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .curioSidebarRowStyle(isSelected: false, cornerRadius: 8)
                    }
                }
                .padding(.top, 1)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    var sidebarCollectionsSection: some View {
        let isMakeColStep = store.isTutorialStepActive(.makeCollection) && !store.showNewCollectionSheet
        return VStack(alignment: .leading, spacing: 2) {
            sidebarSectionTitleRow(
                "Collections",
                trailingContent: AnyView(
                    Button {
                        CurioFocusHelper.resignActiveTextInput()
                        store.newCollectionDefaultParentID = nil
                        store.showNewCollectionSheet = true
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "plus")
                                .font(.system(size: 10.5, weight: .bold))
                            if isMakeColStep {
                                Text("New")
                                    .font(.system(size: 10.5, weight: .semibold))
                            }
                        }
                        .foregroundStyle(isMakeColStep ? Color.white : Color.secondary)
                        .padding(.horizontal, isMakeColStep ? 8 : 5)
                        .frame(height: 20)
                        .background(
                            isMakeColStep ? Color.blue : Color.clear,
                            in: Capsule(style: .continuous)
                        )
                        .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("New Collection…")
                    .accessibilityLabel("New Collection")
                    .curioTutorialTarget(
                        isMakeColStep,
                        step: .makeCollection,
                        id: "macSidebarCollectionsNewButton",
                        shape: .capsule,
                        priority: 40,
                        insetPadding: 2
                    )
                )
            )

            ForEach(store.rootCollections) { rootCol in
                SidebarContainerTreeBranchView(
                    store: store,
                    col: rootCol,
                    depth: 0,
                    isWindowActive: showsActiveSidebarSelection,
                    expandedParentIDs: $expandedParentIDs,
                    draggedContainerID: $draggedSidebarContainerID,
                    hoveredDropTargetID: $hoveredSidebarDropTargetID,
                    onExportCollection: { colID, fmt in
                        exportFormattedTable(for: colID, format: fmt)
                    }
                )
            }
        }
    }

    @ViewBuilder
    func sidebarLeadingGlyph(
        symbol: String,
        accent: Color,
        isSelectedAndKey: Bool,
        isContainerRow: Bool,
        itemAllowsIcon: Bool = true
    ) -> some View {
        let mode = store.sidebarSettings.iconMode
        switch mode {
        case .none:
            EmptyView()
        case .minimalDots:
            if itemAllowsIcon {
                Circle()
                    .fill(isSelectedAndKey ? Color.white : accent)
                    .frame(width: 7, height: 7)
                    .frame(width: 16, height: 18)
            }
        case .containersOnly:
            if isContainerRow {
                if itemAllowsIcon && !symbol.isEmpty {
                    Image(systemName: symbol)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(isSelectedAndKey ? Color.white : accent)
                        .frame(width: 18, height: 18)
                }
            } else {
                Circle()
                    .fill(isSelectedAndKey ? Color.white : accent)
                    .frame(width: 6.5, height: 6.5)
                    .frame(width: 16, height: 18)
            }
        case .allIcons:
            if itemAllowsIcon && !symbol.isEmpty {
                Image(systemName: symbol)
                    .font(.system(size: isContainerRow ? 13.5 : 12, weight: .medium))
                    .foregroundStyle(isSelectedAndKey ? Color.white : accent)
                    .frame(width: 18, height: 18)
            }
        }
    }

    func sidebarPinnedRow(count: Int) -> some View {
        let isSelected = store.showingFavoritesOnly
        let isKeyWindow = showsActiveSidebarSelection
        let isSelectedAndKey = isSelected && isKeyWindow
        let activeFg: Color = isSelectedAndKey ? .white : .primary

        return Button {
            CurioFocusHelper.resignActiveTextInput()
            CurioMotion.performPageTransition(reduceMotion: reduceMotion) {
                store.openPinnedPage()
            }
        } label: {
            HStack(spacing: 8) {
                sidebarLeadingGlyph(
                    symbol: "pin.fill",
                    accent: Color(hex: "#FF9500"),
                    isSelectedAndKey: isSelectedAndKey,
                    isContainerRow: true
                )

                Text("All Pinned")
                    .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(activeFg)
                    .curioSmoothFadeTruncation(fadeLength: 22)

                Spacer(minLength: 4)

                if store.sidebarSettings.showItemCounts {
                    Text("\(count)")
                        .font(.system(size: 12, weight: .regular))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(isSelectedAndKey ? .white.opacity(0.9) : .secondary)
                }
            }
            .padding(.leading, 13)
            .padding(.trailing, 12)
            .padding(.vertical, 7.5)
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .curioSidebarRowStyle(isSelected: isSelected, isWindowActive: isKeyWindow, cornerRadius: 9)
        .accessibilityLabel(String(localized: "Pinned Documents, ^[\(count) item](inflect: true)"))
    }

    func sidebarQuickDocumentRow(_ doc: DocumentRecord, contextKind: SidebarSectionKind) -> some View {
        let docCol = store.collections.first(where: { $0.id == doc.collectionID })
        let fields = store.fieldsByCollection[doc.collectionID] ?? []
        let title = doc.primaryTitle(fields: fields)
        let accent = Color(hex: docCol?.accentHex ?? "#007AFF")
        let isActiveDoc = store.selectedDocumentIDs.contains(doc.id) && store.selectedDocumentIDs.count == 1
        let symbol = docCol?.iconName ?? "doc"

        return Button {
            CurioFocusHelper.resignActiveTextInput()
            CurioMotion.performPageTransition(reduceMotion: reduceMotion) {
                if contextKind == .pinned && store.showingFavoritesOnly {
                    store.openPinnedPage(selectingDocumentID: doc.id)
                } else {
                    store.navigateToDocument(id: doc.id)
                }
                compactPreferDocumentList = false
            }
        } label: {
            HStack(spacing: 8) {
                sidebarLeadingGlyph(
                    symbol: symbol,
                    accent: accent,
                    isSelectedAndKey: false,
                    isContainerRow: false
                )

                Text(title)
                    .font(.system(size: 12.5, weight: isActiveDoc ? .semibold : .regular))
                    .foregroundStyle(isActiveDoc ? Color.primary : Color.primary.opacity(0.86))
                    .curioSmoothFadeTruncation(fadeLength: 22)

                Spacer(minLength: 4)
            }
            .padding(.leading, 13)
            .padding(.trailing, 12)
            .padding(.vertical, 5.5)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .curioSidebarRowStyle(
            isSelected: isActiveDoc,
            isWindowActive: showsActiveSidebarSelection,
            cornerRadius: 8,
            usesSubtleActiveSelection: true
        )
        .help(docCol != nil ? "\(title) — \(docCol!.name)" : title)
        .accessibilityLabel(docCol != nil ? "\(title), in \(docCol!.name)" : title)
        .contextMenu {
            documentRichContextMenuItems(for: doc, showCollectionJump: true)
        }
    }

    // MARK: - INLINE GALLERY VIEW (Uniform Proportional Cards w/ Swift Seamless Reflow + Side-by-Side Split)

    @ViewBuilder
    func masonryGalleryBody(
        docs: [DocumentRecord],
        in col: CollectionSchema,
        availableWidth: CGFloat,
        isSplitMode: Bool
    ) -> some View {
        if docs.isEmpty {
            if col.containerKind == .webClips {
                webClipsEmptyGalleryState(for: col)
            } else {
                let isNote = col.containerKind.isNoteContainer
                VStack(spacing: 12) {
                    Image(systemName: isNote ? "note.text" : "square.grid.2x2")
                        .font(.system(size: 30, weight: .regular))
                        .foregroundStyle(.tertiary)
                    Text("No \(isNote ? "notes" : "documents") in \(col.name)")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.secondary)
                    Button(isNote ? "New Note" : "New Document") {
                        if isNote {
                            _ = store.createAndSelectNewNote(in: col.id)
                        } else {
                            store.beginNewDocumentSheet(in: col.id)
                        }
                    }
                    .curioGlassButton(prominent: true)
                    .controlSize(.small)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 80)
            }
        } else {
            let dataRev = store.coreStore.dataRevision &+ store.privacyRefreshRevision
            CurioAdaptiveCardsGridHost(
                minCardWidth: isSplitMode ? 150 : 204,
                minColumns: isSplitMode ? 1 : 2,
                maxColumns: 6,
                spacing: isSplitMode ? 10 : 14,
                availableWidth: availableWidth,
                usesMasonryPlacement: false
            ) {
                ForEach(docs) { doc in
                    inlineGalleryCard(doc, in: col, dataRevision: dataRev)
                        .id(doc.id)
                }
            }
        }
    }

    /// Unified Gallery pane preserving structural identity (and scroll offset!) across Full-Width and Split modes,
    /// synchronously reorganizing cards/masonry to `paneWidth` and keeping the selected item smoothly in view.
    func unifiedGalleryPane(
        for col: CollectionSchema,
        isSplitMode: Bool,
        paneWidth: CGFloat
    ) -> some View {
        let docs = store.visibleDocuments
        let horizontalPad: CGFloat = isSplitMode ? 12 : 16
        let innerGridWidth = max(120, paneWidth - horizontalPad * 2)

        return VStack(spacing: 0) {
            ScrollViewReader { scrollProxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: isSplitMode ? 12 : 14) {
                        if isSplitMode && isUnifiedSearchFocused && !store.isSearchingWorkspace {
                            suggestedQuickFiltersCard
                        }

                        MacSampleReadyInlineTipBanner(store: store, collectionID: col.id)

                        if shouldShowSummary(for: col) && !col.summaryPinnedToBottom {
                            summarySectionView(for: col)
                        }

                        collectionMapSectionView(for: col)

                        masonryGalleryBody(
                            docs: docs,
                            in: col,
                            availableWidth: innerGridWidth,
                            isSplitMode: isSplitMode
                        )
                    }
                    .padding(.horizontal, horizontalPad)
                    .padding(.top, isSplitMode ? 6 : 8)
                    .padding(.bottom, isSplitMode ? 22 : 26)
                }
                .onChange(of: isSplitMode) { _, nowSplit in
                    guard nowSplit, let selectedID = store.primarySelectedDocument?.id else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
                        CurioMotion.perform(reduceMotion: reduceMotion) {
                            scrollProxy.scrollTo(selectedID, anchor: nil)
                        }
                    }
                }
                .onChange(of: store.primarySelectedDocument?.id) { _, selectedID in
                    guard isSplitMode, let selectedID else { return }
                    CurioMotion.perform(reduceMotion: reduceMotion) {
                        scrollProxy.scrollTo(selectedID, anchor: nil)
                    }
                }
                .background {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture {
                            CurioFocusHelper.resignActiveTextInput()
                            if isSplitMode && !store.isMultiSelectMode {
                                CurioMotion.perform(reduceMotion: reduceMotion) {
                                    store.returnToInlineGalleryGrid()
                                }
                            }
                        }
                }
                .curioFluidScroll {
                    VStack(spacing: 0) {
                        Color.clear
                            .frame(height: CurioTopBarMetrics.height)
                            .allowsHitTesting(false)
                        activeContextSubbar
                    }
                }
                .ignoresSafeArea(.container, edges: .top)
            }

            if shouldShowSummary(for: col) && col.summaryPinnedToBottom {
                Divider().opacity(0.45)
                summarySectionView(for: col)
                    .padding(.horizontal, isSplitMode ? 14 : 18)
                    .padding(.vertical, 10)
            }
        }
        .clipped()
    }

    func fullWidthGalleryTopBar(for col: CollectionSchema, rightWidth: CGFloat) -> some View {
        let docs = store.visibleDocuments
        let itemCount = docs.count
        let subtitleCount = col.formattedItemCount(itemCount)

        return ZStack {
            CurioToolbarWindowDragArea()
            HStack(spacing: CurioTopBarMetrics.interGroupSpacing) {
                if !isSidebarVisible {
                    windowLeadingControlCluster
                        .padding(.trailing, 10)
                }

                if store.canNavigateBack {
                    CurioToolbarCircleButton(
                        systemImage: "chevron.backward",
                        helpText: "Back (⌘[)",
                        accessibilityTitle: "Navigate Back"
                    ) {
                        CurioFocusHelper.resignActiveTextInput()
                        CurioMotion.performPageTransition(reduceMotion: reduceMotion) {
                            store.navigateBack()
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(2)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(col.name)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .curioSmoothFadeTruncation(fadeLength: 26)
                    Text(subtitleCount)
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundStyle(.secondary)
                        .curioSmoothFadeTruncation(fadeLength: 22)
                }
                .frame(minWidth: 0)
                .layoutPriority(0)

                Spacer(minLength: 10)

                // `[View as]` + `[Add Document]` + `[Share | ⋯]` + `[Search]` inside one `GlassEffectContainer`
                CurioLiquidGlassToolbarCluster(spacing: CurioTopBarMetrics.interGroupSpacing) {
                    collectionToolbarActionControls(for: col)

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

    func inlineGalleryCard(
        _ doc: DocumentRecord,
        in col: CollectionSchema,
        showCollectionBadge: Bool = false,
        dataRevision: Int? = nil
    ) -> some View {
        let resolvedRev = dataRevision ?? (store.coreStore.dataRevision &+ store.privacyRefreshRevision)
        let isSelected = store.selectedDocumentIDs.contains(doc.id)

        return EquatableInlineGalleryCard(
            store: store,
            doc: doc,
            col: col,
            showCollectionBadge: showCollectionBadge,
            isSelected: isSelected,
            isMultiSelectMode: store.isMultiSelectMode,
            pinnedCardStyle: store.pinnedCardStyle,
            dataRevision: resolvedRev,
            onTap: {
                CurioFocusHelper.resignActiveTextInput()
                if store.isMultiSelectMode {
                    if store.selectedDocumentIDs.contains(doc.id) {
                        store.selectedDocumentIDs.remove(doc.id)
                    } else {
                        store.selectedDocumentIDs.insert(doc.id)
                    }
                } else {
                    let currentlySelected = store.selectedDocumentIDs.contains(doc.id)
                    CurioMotion.perform(reduceMotion: reduceMotion) {
                        if showCollectionBadge {
                            if currentlySelected && store.isInspectorVisible {
                                store.closeActiveDocument()
                            } else {
                                isDocumentListCollapsedByUser = false
                                compactPreferDocumentList = false
                                store.selectedDocumentIDs = [doc.id]
                                store.isInspectorVisible = true
                            }
                        } else if currentlySelected && store.isViewingDocumentFromGallery && store.isInspectorVisible {
                            store.returnToInlineGalleryGrid()
                        } else {
                            isDocumentListCollapsedByUser = false
                            compactPreferDocumentList = false
                            store.openDocumentFromInlineGallery(doc.id)
                        }
                    }
                }
            },
            menuBuilder: {
                AnyView(documentRichContextMenuItems(for: doc, showCollectionJump: showCollectionBadge))
            }
        )
        .equatable()
    }

    // MARK: - COLUMN 2: Document List Column (Unified 52pt Top Bar — Zero Redundant Inline Search!)

    func documentListColumn(
        showTrailingSplitBorder: Bool
    ) -> some View {
        let activeCol = store.activeCollection

        let activePageKey = "\(store.showingFavoritesOnly)-\(store.selectedCollectionID?.uuidString ?? "none")-\(store.selectedSavedViewID?.uuidString ?? "all")"

        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if isUnifiedSearchFocused && !store.isSearchingWorkspace {
                        suggestedQuickFiltersCard
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    if !store.isSearchingWorkspace {
                        if store.showingFavoritesOnly {
                            MacPinnedHomeGettingStartedTipBanner(store: store)
                        } else if let col = activeCol {
                            MacSampleReadyInlineTipBanner(store: store, collectionID: col.id)
                            if shouldShowSummary(for: col), !col.summaryPinnedToBottom {
                                summarySectionView(for: col)
                            }
                            collectionMapSectionView(for: col)
                        }
                    }

                    documentCardsListBody
                        .id(activePageKey)
                        .transition(.curioPageDissolve(reduceMotion: reduceMotion))
                }
                .padding(.horizontal, 12)
                .padding(.top, 6)
                .padding(.bottom, 22)
            }
            .background {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        CurioFocusHelper.resignActiveTextInput()
                        if showTrailingSplitBorder && !store.isMultiSelectMode && !store.selectedDocumentIDs.isEmpty {
                            CurioMotion.perform(reduceMotion: reduceMotion) {
                                store.closeActiveDocument()
                            }
                        }
                    }
            }
            .curioFluidScroll {
                VStack(spacing: 0) {
                    Color.clear
                        .frame(height: CurioTopBarMetrics.height)
                        .allowsHitTesting(false)
                    activeContextSubbar
                }
            }
            .ignoresSafeArea(.container, edges: .top)

            if !store.isSearchingWorkspace,
               let col = activeCol,
               !store.showingFavoritesOnly,
               shouldShowSummary(for: col),
               col.summaryPinnedToBottom {
                Divider().opacity(0.45)
                summarySectionView(for: col)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
            }
        }
    }

    // MARK: - Column 2 Unified 52pt Header Segment (`All iCloud / 257 notes` + `36x36pt` `[⋯]`)

    func columnTwoHeaderBar(availableWidth: CGFloat = 340) -> some View {
        let currentDocs = store.visibleDocuments
        let crossDocs = store.crossCollectionSearchMatches
        let totalSearchHits = currentDocs.count + crossDocs.count

        let title: String = {
            if store.isSearchingWorkspace { return "Search" }
            if store.showingFavoritesOnly { return "Pinned" }
            if let vid = store.selectedSavedViewID,
               let view = store.savedViews.first(where: { $0.id == vid }) {
                return view.name
            }
            return store.activeCollection?.name ?? "Curio"
        }()

        let subtitleCount: String = {
            if store.isSearchingWorkspace {
                if totalSearchHits == 0 { return "No Results" }
                return "Found \(totalSearchHits) \(totalSearchHits == 1 ? "item" : "items")"
            }
            let itemCount = currentDocs.count
            if !store.showingFavoritesOnly, let col = store.activeCollection {
                return col.formattedItemCount(itemCount)
            }
            return "\(itemCount) \(itemCount == 1 ? "item" : "items")"
        }()

        return HStack(spacing: 8) {
            if !isSidebarVisible {
                windowLeadingControlCluster
                    .padding(.trailing, 8)
            }

            if store.canNavigateBack && !store.isSearchingWorkspace {
                CurioToolbarCircleButton(
                    systemImage: "chevron.backward",
                    helpText: "Back (⌘[)",
                    accessibilityTitle: "Navigate Back"
                ) {
                    CurioFocusHelper.resignActiveTextInput()
                    CurioMotion.performPageTransition(reduceMotion: reduceMotion) {
                        store.navigateBack()
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(2)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .curioSmoothFadeTruncation(fadeLength: 26)
                Text(subtitleCount)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(.secondary)
                    .curioSmoothFadeTruncation(fadeLength: 22)
            }
            .frame(minWidth: 0)
            .layoutPriority(0)

            Spacer(minLength: 6)

            if !store.showingFavoritesOnly, let col = store.activeCollection, store.isCollectionUnlocked(col) {
                let leadingInset: CGFloat = isSidebarVisible ? 20 : (CurioTopBarMetrics.trafficLightsClearanceWidth + 44)
                let backReserve: CGFloat = (store.canNavigateBack && !store.isSearchingWorkspace) ? 44 : 0
                let baseChromeReserve: CGFloat = leadingInset + backReserve + 124 + 68 + 12
                let extraBudget = availableWidth - baseChromeReserve
                CurioLiquidGlassToolbarCluster(spacing: 8) {
                    collectionToolbarActionControls(
                        for: col,
                        includeComposeButton: false,
                        allowChartsShortcut: extraBudget >= 44,
                        allowFieldsShortcut: extraBudget >= 88
                    )
                }
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(2)
            } else if store.showingFavoritesOnly {
                CurioLiquidGlassToolbarCluster(spacing: 8) {
                    if !store.isSearchingWorkspace {
                        pinnedBrowsingToggleButton
                    }
                    pinnedHeaderShareAndMenuCapsule
                        .background(CurioToolbarIdentifierProbe(id: "curio.toolbar.collectionActionsButton"))
                }
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(2)
            }
        }
        .padding(.leading, isSidebarVisible ? 20 : CurioTopBarMetrics.trafficLightsClearanceWidth)
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity)
        .frame(height: CurioTopBarMetrics.height)
    }

    /// Unified `52pt` top bar used when the Document List occupies the full right workspace (when no document is open or in compact single-pane mode).
    func fullWidthDocumentListTopBar(rightWidth: CGFloat) -> some View {
        let currentDocs = store.visibleDocuments
        let crossDocs = store.crossCollectionSearchMatches
        let totalSearchHits = currentDocs.count + crossDocs.count

        let title: String = {
            if store.isSearchingWorkspace { return "Search" }
            if store.showingFavoritesOnly { return "Pinned" }
            if let vid = store.selectedSavedViewID,
               let view = store.savedViews.first(where: { $0.id == vid }) {
                return view.name
            }
            return store.activeCollection?.name ?? "Curio"
        }()

        let subtitleCount: String = {
            if store.isSearchingWorkspace {
                if totalSearchHits == 0 { return "No Results" }
                return "Found \(totalSearchHits) \(totalSearchHits == 1 ? "item" : "items")"
            }
            let itemCount = currentDocs.count
            if !store.showingFavoritesOnly, let col = store.activeCollection {
                return col.formattedItemCount(itemCount)
            }
            return "\(itemCount) \(itemCount == 1 ? "item" : "items")"
        }()

        return ZStack {
            CurioToolbarWindowDragArea()
            HStack(spacing: CurioTopBarMetrics.interGroupSpacing) {
                if !isSidebarVisible {
                    windowLeadingControlCluster
                        .padding(.trailing, 10)
                }

                if store.canNavigateBack && !store.isSearchingWorkspace {
                    CurioToolbarCircleButton(
                        systemImage: "chevron.backward",
                        helpText: "Back (⌘[)",
                        accessibilityTitle: "Navigate Back"
                    ) {
                        CurioFocusHelper.resignActiveTextInput()
                        CurioMotion.performPageTransition(reduceMotion: reduceMotion) {
                            store.navigateBack()
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(2)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .curioSmoothFadeTruncation(fadeLength: 26)
                    Text(subtitleCount)
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundStyle(.secondary)
                        .curioSmoothFadeTruncation(fadeLength: 22)
                }
                .frame(minWidth: 0)
                .layoutPriority(0)

                Spacer(minLength: 10)

                CurioLiquidGlassToolbarCluster(spacing: CurioTopBarMetrics.interGroupSpacing) {
                    if !store.showingFavoritesOnly, let col = store.activeCollection, store.isCollectionUnlocked(col) {
                        collectionToolbarActionControls(for: col)
                    } else if store.showingFavoritesOnly {
                        if !store.isSearchingWorkspace {
                            pinnedBrowsingToggleButton
                                .fixedSize(horizontal: true, vertical: false)
                                .layoutPriority(2)
                        }

                        pinnedHeaderShareAndMenuCapsule
                            .background(CurioToolbarIdentifierProbe(id: "curio.toolbar.collectionActionsButton"))
                            .fixedSize(horizontal: true, vertical: false)
                            .layoutPriority(2)
                    }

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

    // MARK: - Suggested Quick Filters Card (Shown in Column 2 When Unified Search is Focused with Empty Query)

    var suggestedQuickFiltersCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Suggested")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)

            VStack(spacing: 0) {
                ForEach(Array(WorkspaceQuickSearchToken.allCases.enumerated()), id: \.element.id) { idx, token in
                    Button {
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            store.activeQuickSearchToken = token
                        }
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: token.symbolName)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 18)
                            Text(token.rawValue)
                                .font(.system(size: 12.5, weight: .regular))
                                .foregroundStyle(.primary)
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .curioInteractiveRowStyle()

                    if idx < WorkspaceQuickSearchToken.allCases.count - 1 {
                        Divider().padding(.leading, 38)
                    }
                }
            }
            .curioGroupedCard(cornerRadius: CurioConcentricMetrics.listCardRadius)
        }
    }

    // MARK: - Active Filter / Multi-Select Subbar

    @ViewBuilder
    var activeContextSubbar: some View {
        if store.isMultiSelectMode {
            HStack(spacing: 8) {
                Text("\(store.selectedDocumentIDs.count) selected")
                    .font(.system(size: 12.5, weight: .medium))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(.secondary)
                Spacer()
                Button(role: .destructive) {
                    CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                        store.deleteSelectedDocuments()
                        store.isMultiSelectMode = false
                    }
                } label: {
                    CurioMacToolbarIcon("trash")
                        .frame(width: 24, height: 24)
                }
                .curioGlassButton(shape: .circle)
                .disabled(store.selectedDocumentIDs.isEmpty)
                .help("Delete Selected")
                .accessibilityLabel("Delete Selected")

                Button {
                    CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                        store.isMultiSelectMode = false
                    }
                } label: {
                    CurioMacToolbarIcon("checkmark")
                        .frame(width: 24, height: 24)
                }
                .curioGlassButton(prominent: true, shape: .circle)
                .help("Done Selecting")
                .accessibilityLabel("Done Selecting")
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
            .transition(.opacity.combined(with: .move(edge: .top)))
        } else if let idxFilter = store.activeIndexFilter,
                  let field = store.activeFields.first(where: { $0.id == idxFilter.fieldID }) {
            HStack(spacing: 6) {
                Text("Index: \(field.name) = \(idxFilter.bucket)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                Spacer()
                Button("Clear") {
                    CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                        store.activeIndexFilter = nil
                    }
                }
                .font(.system(size: 12, weight: .medium))
                .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
                .foregroundStyle(Color.accentColor)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .transition(.opacity.combined(with: .move(edge: .top)))
        } else if store.selectedSavedViewID != nil, let col = store.activeCollection {
            HStack(spacing: 6) {
                Text("Filtered View")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                Spacer()
                Button("Show All") {
                    CurioMotion.performPageTransition(reduceMotion: reduceMotion) {
                        store.selectCollection(col.id)
                    }
                }
                .font(.system(size: 12, weight: .medium))
                .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
                .foregroundStyle(Color.accentColor)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    // MARK: - Collapsible & Pinnable `Summary` Section

    func shouldShowSummary(for col: CollectionSchema) -> Bool {
        col.showSummaryRibbon && (!col.summaryEntries.isEmpty || col.showItemCountInSummary)
    }

    func summarySectionView(for col: CollectionSchema) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                    store.isSummaryCollapsed.toggle()
                }
            } label: {
                HStack {
                    Text("Summary")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 10.5, weight: .semibold))
                        .rotationEffect(.degrees(store.isSummaryCollapsed ? 0 : 90))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .contentShape(Rectangle())
            }
            .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
            .animation(CurioMotion.stateSpring, value: store.isSummaryCollapsed)
            .accessibilityLabel(store.isSummaryCollapsed ? "Expand Summary" : "Collapse Summary")
            .accessibilityLabel(store.isSummaryCollapsed ? "Expand Summary" : "Collapse Summary")

            if !store.isSummaryCollapsed {
                VStack(spacing: 0) {
                    if col.showItemCountInSummary {
                        HStack {
                            Text("Documents")
                                .font(.system(size: 13.5, weight: .medium))
                            Spacer()
                            Text("\(store.visibleDocuments.count)")
                                .font(.system(size: 13.5, weight: .regular))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)

                        if !col.summaryEntries.isEmpty {
                            Divider().padding(.leading, 14)
                        }
                    }

                    ForEach(Array(col.summaryEntries.enumerated()), id: \.element.id) { idx, entry in
                        HStack(spacing: 8) {
                            Text(entry.title)
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(.primary)
                                .curioSmoothFadeTruncation(fadeLength: 22)
                            Spacer(minLength: 6)
                            Text(store.evaluateSummaryEntry(entry, in: col))
                                .font(.system(size: 13.5, weight: .regular))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)

                        if idx < col.summaryEntries.count - 1 {
                            Divider().padding(.leading, 14)
                        }
                    }
                }
                .curioGroupedCard(cornerRadius: CurioConcentricMetrics.listCardRadius)
                .curioOnboardingSummaryPulse(revision: store.tourCoordinator.summaryPulseRevision)
                .curioTutorialGradientOutline(
                    store.isTutorialStepActive(.cycleViews),
                    shape: .roundedRect(CurioConcentricMetrics.listCardRadius),
                    lineWidth: 1.8,
                    insetPadding: 1
                )
                .transition(.opacity.combined(with: .scale(scale: 0.985, anchor: .top)))

                HStack(spacing: 10) {
                    Spacer(minLength: 6)

                    Button {
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            var updated = col
                            updated.summaryPinnedToBottom.toggle()
                            store.updateCollection(updated)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: col.summaryPinnedToBottom ? "pin.slash.fill" : "pin.fill")
                                .font(.system(size: 10.5))
                            Text(col.summaryPinnedToBottom ? "Unpin from bottom" : "Pin to bottom")
                                .font(.system(size: 12, weight: .medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(Color.accentColor)
                    }
                    .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
                }
                .padding(.top, 2)
                .padding(.horizontal, 4)
                .transition(.opacity)
            }
        }
    }

    // MARK: - Column 2 Document Cards Body (Supports Scoped Current Collection + All Collections Search! `v1_27.png`)

    @ViewBuilder
    var documentCardsListBody: some View {
        let docs = store.visibleDocuments
        let crossDocs = store.crossCollectionSearchMatches

        if store.isSearchingWorkspace {
            if docs.isEmpty && crossDocs.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 26, weight: .regular))
                        .foregroundStyle(.tertiary)
                    Text(
                        store.searchScope == .currentCollection && store.activeCollection?.containerKind.isNoteContainer == true
                            ? "No matching notes"
                            : "No matching items"
                    )
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.secondary)
                    if store.searchScope == .currentCollection {
                        Button("Search All Collections") {
                            store.searchScope = .allCollections
                        }
                        .curioPillButton(compact: true)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 60)
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    if !docs.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            if !store.showingFavoritesOnly, let col = store.activeCollection {
                                Text(col.name)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 4)
                            }
                            LazyVStack(spacing: 9) {
                                ForEach(docs) { doc in
                                    documentCardRow(doc, showCollectionBadge: store.showingFavoritesOnly)
                                }
                            }
                        }
                    }

                    if !crossDocs.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("All Collections")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4)

                            LazyVStack(spacing: 9) {
                                ForEach(crossDocs) { doc in
                                    documentCardRow(doc, showCollectionBadge: true)
                                }
                            }
                        }
                    }
                }
            }
        } else if docs.isEmpty {
            let isNote = !store.showingFavoritesOnly && store.activeCollection?.containerKind.isNoteContainer == true
            VStack(spacing: 12) {
                Image(systemName: isNote ? "note.text" : "doc.text")
                    .font(.system(size: 28, weight: .regular))
                    .foregroundStyle(.tertiary)
                Text(isNote ? "No notes" : "No documents")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
                if !store.showingFavoritesOnly, let col = store.activeCollection {
                    Button(isNote ? "New Note" : "New Document") {
                        if isNote {
                            _ = store.createAndSelectNewNote(in: col.id)
                        } else {
                            store.beginNewDocumentSheet(in: col.id)
                        }
                    }
                    .curioGlassButton(prominent: true)
                    .controlSize(.small)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 64)
        } else if store.showingFavoritesOnly && store.pinnedLayoutMode == .masonry {
            let dataRev = store.coreStore.dataRevision &+ store.privacyRefreshRevision
            CurioAdaptiveCardsGridHost(
                minCardWidth: 196,
                minColumns: 1,
                maxColumns: 6,
                spacing: 14,
                usesMasonryPlacement: false
            ) {
                ForEach(docs) { doc in
                    if let docCol = store.collections.first(where: { $0.id == doc.collectionID }) {
                        inlineGalleryCard(doc, in: docCol, showCollectionBadge: true, dataRevision: dataRev)
                            .id(doc.id)
                    }
                }
            }
        } else {
            LazyVStack(spacing: 9) {
                ForEach(docs) { doc in
                    documentCardRow(doc, showCollectionBadge: store.showingFavoritesOnly)
                }
            }
        }
    }

    // MARK: - Individual Document Card Row (Two-Finger Trackpad Swipe + Rich Context Menu! `v4_03.png`, `v4_06.png`, `v5_04.png`)

    func documentCardRow(_ doc: DocumentRecord, showCollectionBadge: Bool) -> some View {
        let fields = store.fieldsByCollection[doc.collectionID] ?? []
        let ctx = store.formulaContext
        let visibleFields = FormulaAndSummaryEngine.visibleFields(in: fields, on: doc, context: ctx)
        let isSelected = store.selectedDocumentIDs.contains(doc.id)
        let title = doc.primaryTitle(fields: fields)
        let docCol = store.collections.first(where: { $0.id == doc.collectionID })
        let coverMedia = docCol.map { doc.resolvedCardPreviewMedia(in: $0, fields: visibleFields) }
            ?? doc.coverMedia(fields: visibleFields)
        let detailFields = fields.filter {
            store.coreStore.shouldDisplayFieldInList($0, on: doc, collectionFields: fields, context: ctx)
        }
        let thumbRadius = CurioConcentricMetrics.innerRadius(
            outer: CurioConcentricMetrics.listCardRadius,
            padding: 11,
            minimum: 8
        )

        let swipeAllowed = store.isTrackpadListSwipeAllowed

        return CurioTrackpadSwipeRow(
            rowID: doc.id,
            isPinned: doc.isFavorite,
            isEnabled: swipeAllowed,
            onTogglePin: {
                guard store.isTrackpadListSwipeAllowed else { return }
                store.toggleFavorite(docID: doc.id)
            },
            onShare: { anchorView in
                guard store.isTrackpadListSwipeAllowed else { return }
                CurioDocumentShareHelper.presentShare(for: doc, in: store, relativeTo: anchorView)
            },
            onDelete: {
                guard store.isTrackpadListSwipeAllowed else { return }
                store.deleteDocuments(ids: [doc.id])
            }
        ) {
            HStack(alignment: .center, spacing: 10) {
                if store.isMultiSelectMode {
                    CurioAnimatedCheckboxGlyph(
                        isChecked: isSelected,
                        font: .system(size: 16),
                        checkedColor: .accentColor,
                        uncheckedColor: .secondary
                    )
                }

                if let coverMedia {
                    let radius = min(thumbRadius, 9)
                    Color.clear
                        .frame(width: 46, height: 46)
                        .overlay {
                            VaultThumbnailImage(
                                mediaRef: coverMedia,
                                vault: store.mediaVault,
                                preferOriginal: false,
                                contentMode: .fill
                            )
                        }
                        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.65)
                        )
                    .onTapGesture {
                        CurioFocusHelper.resignActiveTextInput()
                        if store.isMultiSelectMode {
                            if store.selectedDocumentIDs.contains(doc.id) {
                                store.selectedDocumentIDs.remove(doc.id)
                            } else {
                                store.selectedDocumentIDs.insert(doc.id)
                            }
                        } else {
                            CurioMotion.perform(reduceMotion: reduceMotion) {
                                store.selectedDocumentIDs = [doc.id]
                                store.isInspectorVisible = true
                                compactPreferDocumentList = false
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(title)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.primary)
                            .curioSmoothFadeTruncation(fadeLength: 24)

                        if doc.isFavorite && !store.showingFavoritesOnly {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 9.5))
                                .foregroundStyle(Color(hex: "#FF9500"))
                        }
                    }

                    ForEach(detailFields) { df in
                        let isEmpty = store.coreStore.isFieldValueEmpty(df, on: doc, context: ctx)
                        let formatted = isEmpty ? "—" : store.displayString(for: df, on: doc, context: ctx)
                        if !isEmpty,
                           let linkedItems = store.resolvedLinkedDocumentItems(for: df, on: doc, context: ctx),
                           !linkedItems.isEmpty {
                            HStack(alignment: .top, spacing: 5) {
                                if df.configuration.showCaptionInList {
                                    Text("\(df.name):")
                                        .font(.system(size: 12.5, weight: .regular))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .fixedSize()
                                }
                                CurioRelatedDocumentLinksInlineView(
                                    items: linkedItems,
                                    fontSize: 12.5,
                                    fontWeight: .regular,
                                    allowMultipleLines: df.configuration.multipleLinesInList || linkedItems.count > 1,
                                    maxVisibleItems: df.configuration.multipleLinesInList ? 6 : 4,
                                    isInteractive: !store.isMultiSelectMode
                                ) { targetID in
                                    store.navigateToDocument(id: targetID)
                                }
                            }
                        } else if !isEmpty && df.configuration.multipleLinesInList {
                            HStack(alignment: .firstTextBaseline, spacing: 5) {
                                if df.configuration.showCaptionInList {
                                    Text("\(df.name):")
                                        .font(.system(size: 12.5, weight: .regular))
                                        .foregroundStyle(.secondary)
                                        .curioSmoothFadeTruncation(fadeLength: 18)
                                        .layoutPriority(0.5)
                                }
                                Text(formatted)
                                    .font(.system(size: 12.5, weight: .regular))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(3)
                                    .layoutPriority(1)
                            }
                        } else {
                            HStack(alignment: .center, spacing: 5) {
                                if df.configuration.showCaptionInList {
                                    Text("\(df.name):")
                                        .font(.system(size: 12.5, weight: .regular))
                                        .foregroundStyle(.secondary)
                                        .curioSmoothFadeTruncation(fadeLength: 18)
                                        .layoutPriority(0.5)
                                }
                                Text(formatted)
                                    .font(.system(size: 12.5, weight: .regular))
                                    .foregroundStyle(isEmpty ? .tertiary : .secondary)
                                    .curioSmoothFadeTruncation(fadeLength: 22)
                                    .layoutPriority(1)
                            }
                        }
                    }

                    if showCollectionBadge,
                       let docCol = store.collections.first(where: { $0.id == doc.collectionID }) {
                        HStack(spacing: 4) {
                            Image(systemName: docCol.iconName)
                                .font(.system(size: 10, weight: .medium))
                            Text(docCol.name)
                                .font(.system(size: 11.5, weight: .medium))
                                .curioSmoothFadeTruncation(fadeLength: 18)
                        }
                        .foregroundStyle(Color.curioAccessibleForeground(hex: docCol.accentHex, colorScheme: colorScheme))
                        .padding(.top, 1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture {
                    CurioFocusHelper.resignActiveTextInput()
                    let isDoubleClick = (NSApp.currentEvent?.clickCount ?? 1) >= 2 && !store.isMultiSelectMode
                    if isDoubleClick {
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            store.selectedDocumentIDs = [doc.id]
                            store.isInspectorVisible = true
                            compactPreferDocumentList = false
                            store.beginInlineDocumentEditing(for: doc.id)
                        }
                    } else if store.isMultiSelectMode {
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            if store.selectedDocumentIDs.contains(doc.id) {
                                store.selectedDocumentIDs.remove(doc.id)
                            } else {
                                store.selectedDocumentIDs.insert(doc.id)
                            }
                        }
                    } else {
                        CurioMotion.performPageTransition(reduceMotion: reduceMotion) {
                            store.selectedDocumentIDs = [doc.id]
                            store.isInspectorVisible = true
                            compactPreferDocumentList = false
                        }
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction {
                    CurioFocusHelper.resignActiveTextInput()
                    store.selectedDocumentIDs = [doc.id]
                    store.isInspectorVisible = true
                    compactPreferDocumentList = false
                }

                CurioCardEllipsisMenu(
                    size: 30,
                    iconSize: 13,
                    accessibilityTitle: "Actions for \(title)"
                ) {
                    documentRichContextMenuItems(for: doc, showCollectionJump: showCollectionBadge)
                }
            }
            .padding(.leading, 12)
            .padding(.trailing, 8)
            .padding(.vertical, 11)
            .curioGroupedCard(
                cornerRadius: CurioConcentricMetrics.listCardRadius,
                isSelected: isSelected,
                isHovered: hoveredDocumentCardID == doc.id,
                accentColor: .accentColor
            )
            .onHover { hovering in
                if hovering {
                    hoveredDocumentCardID = doc.id
                } else if hoveredDocumentCardID == doc.id {
                    hoveredDocumentCardID = nil
                }
            }
            .contextMenu {
                documentRichContextMenuItems(for: doc, showCollectionJump: showCollectionBadge)
            }
        }
    }

}

// MARK: - Full-Window Touch ID / Biometric App Lock Shield (`MacAppLockOverlayView`)

struct MacAppLockOverlayView: View {
    @Bindable var store: WorkspaceStore

    @Environment(\.colorScheme) private var colorScheme
    @State private var showFallbackPrompt: Bool = false
    @State private var fallbackSecretInput: String = ""
    @State private var fallbackErrorText: String?
    @State private var failedAttemptCount: Int = 0

    var body: some View {
        let bioName = BiometricGate.biometricDisplayName
        let bioSymbol = BiometricGate.biometricSymbolName

        ZStack {
            Rectangle()
                .fill(.ultraThickMaterial)

            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(Color.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.12))
                        .frame(width: 78, height: 78)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.accentColor.opacity(0.28), lineWidth: 1)
                        )

                    Image(systemName: bioSymbol)
                        .font(.system(size: 34, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                        .curioLockSymbolEffects(failedAttemptCount: failedAttemptCount)
                }

                VStack(spacing: 6) {
                    Text("Curio Locked")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(.primary)

                    Text("Unlock with \(bioName) to access your collections, notes, and barcodes.")
                        .font(.system(size: 13.5))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 340)
                }

                if let statusMsg = store.appLockStatusMessage, !statusMsg.isEmpty {
                    Text(statusMsg)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .frame(maxWidth: 360)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.055))
                        )
                }

                VStack(spacing: 10) {
                    Button {
                        Task { @MainActor in
                            _ = await store.unlockAppWithBiometrics()
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if store.isAppUnlockInProgress {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: bioSymbol)
                                    .font(.system(size: 14, weight: .semibold))
                            }
                            Text(store.isAppUnlockInProgress ? "Authenticating…" : "Unlock with \(bioName)")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 24)
                        .frame(height: 42)
                        .background(Capsule().fill(Color(hex: "#007AFF")))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isAppUnlockInProgress)
                    .keyboardShortcut(.defaultAction)

                    if store.vaultKeyManager.isRAMOnlyPassphraseMode || store.vaultKeyManager.hasKeychainProvisionedKey {
                        if showFallbackPrompt {
                            VStack(spacing: 8) {
                                HStack(spacing: 8) {
                                    SecureField("Passphrase or 28-character Key", text: $fallbackSecretInput)
                                        .textFieldStyle(.roundedBorder)
                                        .frame(width: 240)
                                        .onSubmit {
                                            submitFallbackSecret()
                                        }

                                    Button("Unlock") {
                                        submitFallbackSecret()
                                    }
                                    .curioPillButton(prominent: true)
                                }

                                if let fallbackErrorText {
                                    Text(fallbackErrorText)
                                        .font(.system(size: 12))
                                        .foregroundStyle(.red)
                                }
                            }
                            .padding(.top, 4)
                        } else {
                            Button {
                                fallbackSecretInput = ""
                                fallbackErrorText = nil
                                showFallbackPrompt = true
                            } label: {
                                Text(store.vaultKeyManager.isRAMOnlyPassphraseMode ? "Unlock with Passphrase…" : "Use 28-Character Decryption Key…")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.top, 4)
            }
            .padding(32)
        }
        .onAppear {
            store.triggerAutoAppUnlockOnOverlayAppearIfEligible()
        }
    }

    private func submitFallbackSecret() {
        let secret = fallbackSecretInput
        fallbackSecretInput = ""
        if store.unlockAppWithFallbackSecret(secret) {
            fallbackErrorText = nil
            showFallbackPrompt = false
        } else {
            failedAttemptCount &+= 1
            fallbackErrorText = "That passphrase or decryption key did not match."
        }
    }
}
