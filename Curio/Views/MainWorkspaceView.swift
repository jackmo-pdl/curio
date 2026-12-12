import AppKit
import CurioCore
import SwiftUI
import UniformTypeIdentifiers

public struct MainWorkspaceView: View {
    @Bindable var store: WorkspaceStore
    @State private var isSidebarVisible: Bool = true
    @State private var sidebarColumnWidth: CGFloat = CurioTopBarMetrics.sidebarWidth
    @State private var sidebarDragStartWidth: CGFloat?
    @State private var isHoveringSidebarResizeHandle: Bool = false
    @State private var listColumnWidth: CGFloat = CurioTopBarMetrics.listColumnDefaultWidth
    @State private var galleryColumnWidth: CGFloat = 396
    @State private var isDocumentListCollapsedByUser: Bool = false
    @State private var reopenEdgeDragActive: Bool = false
    @State private var compactPreferDocumentList: Bool = false
    @State private var dragStartWidth: CGFloat?
    @State private var isHoveringResizeHandle: Bool = false
    @State private var isPinnedSectionExpanded: Bool = true
    @State private var expandedParentIDs: Set<UUID> = []
    @State private var isUnifiedSearchFocused: Bool = false
    @State private var draggedSidebarContainerID: UUID?
    @State private var hoveredSidebarDropTargetID: UUID?
    @State private var isWorkspaceWindowActive: Bool = true
    @Namespace private var workspaceToolbarGlassNS
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.curioStaticSnapshotMode) private var staticSnapshotMode

    private var externalSidebarWidthBinding: Binding<CGFloat>?
    private var externalListWidthBinding: Binding<CGFloat>?
    private var externalGalleryWidthBinding: Binding<CGFloat>?

    private var showsActiveSidebarSelection: Bool {
        staticSnapshotMode || isWorkspaceWindowActive
    }

    private var activeSidebarWidthState: CGFloat {
        externalSidebarWidthBinding?.wrappedValue ?? sidebarColumnWidth
    }

    private func setSidebarWidthState(_ newValue: CGFloat) {
        sidebarColumnWidth = newValue
        externalSidebarWidthBinding?.wrappedValue = newValue
    }

    private var activeListWidthState: CGFloat {
        externalListWidthBinding?.wrappedValue ?? listColumnWidth
    }

    private func setListWidthState(_ newValue: CGFloat) {
        listColumnWidth = newValue
        externalListWidthBinding?.wrappedValue = newValue
    }

    private var activeGalleryWidthState: CGFloat {
        externalGalleryWidthBinding?.wrappedValue ?? galleryColumnWidth
    }

    private func setGalleryWidthState(_ newValue: CGFloat) {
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
        self._expandedParentIDs = State(initialValue: initialExpandedParentIDs)
        self.externalSidebarWidthBinding = sidebarWidthBinding
        self.externalListWidthBinding = listWidthBinding
        self.externalGalleryWidthBinding = galleryWidthBinding
    }

    private func maxAllowedSidebarWidth(for windowWidth: CGFloat, preservingSplit: Bool) -> CGFloat {
        let minRightReserve: CGFloat = preservingSplit
            ? (CurioTopBarMetrics.listColumnMinWidth + 8 + CurioTopBarMetrics.detailColumnMinWidth)
            : 432
        return max(
            CurioTopBarMetrics.sidebarMinWidth,
            min(CurioTopBarMetrics.sidebarMaxWidth, (windowWidth - minRightReserve).rounded(.down))
        )
    }

    private func resolvedSidebarWidth(for windowWidth: CGFloat) -> CGFloat {
        guard isSidebarVisible else { return 0 }
        let splitFitsAtMinSidebar = (windowWidth - CurioTopBarMetrics.sidebarMinWidth)
            >= (CurioTopBarMetrics.listColumnMinWidth + 8 + CurioTopBarMetrics.detailColumnMinWidth)
        let hasSplitOpen = splitFitsAtMinSidebar
            && store.isInspectorVisible
            && store.primarySelectedDocument != nil
            && !isDocumentListCollapsedByUser
            && (!store.isActiveCollectionInlineGallery || store.isViewingDocumentFromGallery)
        let upper = maxAllowedSidebarWidth(for: windowWidth, preservingSplit: hasSplitOpen)
        return min(upper, max(CurioTopBarMetrics.sidebarMinWidth, activeSidebarWidthState))
    }

    private var isGallerySplitContext: Bool {
        store.isActiveCollectionInlineGallery && !store.isSearchingWorkspace
    }

    private var activeListColumnMinWidth: CGFloat {
        CurioTopBarMetrics.listColumnMinWidth
    }

    private var activeListColumnMaxWidth: CGFloat {
        isGallerySplitContext ? 620 : CurioTopBarMetrics.listColumnMaxWidth
    }

    /// True when `rightWidth` can comfortably fit BOTH Document List/Gallery (`>= 284pt`) and Document Detail (`>= 380pt`) side-by-side without squishing.
    private func canFitListAndDetail(in rightWidth: CGFloat) -> Bool {
        rightWidth >= (CurioTopBarMetrics.listColumnMinWidth + 8 + CurioTopBarMetrics.detailColumnMinWidth)
    }

    private func resolvedListColumnWidth(in rightWidth: CGFloat) -> CGFloat {
        let minListW = activeListColumnMinWidth
        let availableForList = rightWidth - CurioTopBarMetrics.detailColumnMinWidth - 8
        let dynamicUpperBound = max(
            minListW,
            min(activeListColumnMaxWidth, availableForList)
        )
        let desiredWidth = isGallerySplitContext ? activeGalleryWidthState : activeListWidthState
        return min(dynamicUpperBound, max(minListW, desiredWidth))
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

    private func resolvedColumnTwoToolbarWidth(in rightWidth: CGFloat, listWidth: CGFloat) -> CGFloat {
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
                }
                .frame(width: liveWindowW, height: liveWindowH, alignment: .leading)
                .coordinateSpace(.named("curioWorkspaceSplit"))
                .ignoresSafeArea(.container, edges: .top)

                // Floating Liquid Glass Toast / Alert Banner
                if let message = store.alertBannerMessage {
                    HStack(spacing: 10) {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(Color.accentColor)
                        Text(message)
                            .font(.system(size: 13, weight: .medium))
                        Button {
                            store.alertBannerMessage = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                        .accessibilityLabel("Dismiss notification")
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .curioLiquidGlass(cornerRadius: 22)
                    .padding(.bottom, 18)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: message) {
                        try? await Task.sleep(for: .seconds(3.2))
                        if store.alertBannerMessage == message {
                            store.alertBannerMessage = nil
                        }
                    }
                }

                // Inactive-Window Privacy Shield when viewing a Protected Collection in the background
                if !store.isApplicationActive,
                   CurioPrivacyPolicy.shared.blurWhenInactive,
                   let activeCol = store.activeCollection,
                   activeCol.isLocked,
                   store.isCollectionUnlocked(activeCol) {
                    ZStack {
                        Rectangle()
                            .fill(.ultraThinMaterial)
                        VStack(spacing: 10) {
                            Image(systemName: "lock.shield.fill")
                                .font(.system(size: 30, weight: .medium))
                                .foregroundStyle(.secondary)
                            Text("\(activeCol.name) Hidden in Background")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }
            }
            .frame(width: liveWindowW, height: liveWindowH)
        }
        .ignoresSafeArea(.container, edges: .top)
        .onAppear {
            store.applyWindowScreenCaptureProtection()
            enforceMinimumWorkspaceWindowSize()
        }
        .onChange(of: store.selectedCollectionID) { _, _ in
            isDocumentListCollapsedByUser = false
            compactPreferDocumentList = true
        }
        .onChange(of: store.showingFavoritesOnly) { _, _ in
            isDocumentListCollapsedByUser = false
            compactPreferDocumentList = true
        }
        // Isolated modal sheet host so opening/closing any sheet never invalidates `MainWorkspaceView.body`
        .background {
            WorkspaceModalSheetsHost(store: store)
        }
    }

    // MARK: - Workspace Columns Router (Unified 52pt Apple Notes Toolbar Across List, Gallery & Single-Document Views)

    @ViewBuilder
    private func workspaceMainColumns(rightWidth: CGFloat) -> some View {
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
        } else if store.isActiveCollectionInlineGallery,
                  !store.isSearchingWorkspace,
                  let col = store.activeCollection {
            let canFitSplit = canFitListAndDetail(in: rightWidth)
            let hasGalleryDetailOpen = store.isViewingDocumentFromGallery
                && store.isInspectorVisible
                && store.primarySelectedDocument != nil
            let showOnlyDetail = hasGalleryDetailOpen && (
                isDocumentListCollapsedByUser
                    || (!canFitSplit && !compactPreferDocumentList)
            )

            if showOnlyDetail {
                // Compact window fallback or user-collapsed gallery barrier: full-width detail with `< Collection` back button
                let count = store.visibleDocuments.count
                DocumentDetailColumnView(
                    store: store,
                    embedsHeaderBar: true,
                    containerWidth: rightWidth,
                    showLeadingWindowControls: !isSidebarVisible,
                    leadingWindowControls: AnyView(windowLeadingControlCluster),
                    galleryBackInfo: (
                        title: col.name,
                        countText: "\(count) \(count == 1 ? "document" : "documents")",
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
                // Unified structural identity for Full-Width Gallery AND Side-by-Side Split Gallery:
                // Opening/closing a document or resizing never tears down the ScrollView — cards fly swiftly across columns!
                let showSplitDetail = hasGalleryDetailOpen && canFitSplit && !isDocumentListCollapsedByUser
                let galleryPaneW = showSplitDetail ? resolvedListColumnWidth(in: rightWidth) : rightWidth
                let detailW = max(CurioTopBarMetrics.detailColumnMinWidth, rightWidth - galleryPaneW - 8)

                ZStack(alignment: .topLeading) {
                    HStack(spacing: 0) {
                        unifiedGalleryPane(
                            for: col,
                            isSplitMode: showSplitDetail
                        )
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
                        countText: "\(count) \(count == 1 ? "document" : "documents")",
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
                let detailW = max(CurioTopBarMetrics.detailColumnMinWidth, rightWidth - listPaneW - 8)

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
    private func unifiedThreeColumnTopBar(rightWidth: CGFloat, listWidth: CGFloat) -> some View {
        let col2ToolbarW = resolvedColumnTwoToolbarWidth(in: rightWidth, listWidth: listWidth)
        let detailToolbarW = max(240, rightWidth - col2ToolbarW)

        return ZStack(alignment: .bottomLeading) {
            CurioToolbarWindowDragArea()

            HStack(spacing: 0) {
                columnTwoHeaderBar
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
    private var windowLeadingControlCluster: some View {
        CurioToolbarCircleButton(
            systemImage: "sidebar.left",
            helpText: isSidebarVisible ? "Hide Sidebar" : "Show Sidebar",
            accessibilityTitle: isSidebarVisible ? "Hide Sidebar" : "Show Sidebar"
        ) {
            CurioFocusHelper.resignActiveTextInput()
            CurioMotion.perform(reduceMotion: reduceMotion) {
                isSidebarVisible.toggle()
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .layoutPriority(2)
    }

    private func enforceMinimumWorkspaceWindowSize() {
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
    private var sidebarTrailingHeaderControls: some View {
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

            CurioToolbarCircleButton(
                systemImage: "plus",
                iconWeight: .medium,
                helpText: "New Collection (⇧⌘N)",
                accessibilityTitle: "New Collection"
            ) {
                CurioFocusHelper.resignActiveTextInput()
                store.newCollectionDefaultParentID = nil
                store.showNewCollectionSheet = true
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .layoutPriority(2)
    }

    // MARK: - Interactive Sidebar & Column Resize Dividers

    private func sidebarResizeHandle(windowWidth: CGFloat, currentSidebarWidth: CGFloat) -> some View {
        ZStack {
            if isHoveringSidebarResizeHandle || sidebarDragStartWidth != nil {
                Rectangle()
                    .fill(Color.accentColor.opacity(0.45))
                    .frame(width: 2)
            }
            Color.clear
                .frame(width: 8)
                .contentShape(Rectangle())
        }
        .padding(.top, CurioTopBarMetrics.height)
        .ignoresSafeArea(.container, edges: .bottom)
        .accessibilityLabel("Resize sidebar column")
        .onHover { hovering in
            if hovering && !isHoveringSidebarResizeHandle {
                isHoveringSidebarResizeHandle = true
                NSCursor.resizeLeftRight.push()
            } else if !hovering && isHoveringSidebarResizeHandle {
                isHoveringSidebarResizeHandle = false
                NSCursor.pop()
            }
        }
        .onDisappear {
            if isHoveringSidebarResizeHandle {
                isHoveringSidebarResizeHandle = false
                NSCursor.pop()
            }
        }
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .named("curioWorkspaceSplit"))
                .onChanged { value in
                    let start = sidebarDragStartWidth ?? currentSidebarWidth
                    // Sidebar slider ONLY grows & shrinks within `248pt ... maxAllowed` — never removes the sidebar!
                    let splitFitsAtMin = (windowWidth - CurioTopBarMetrics.sidebarMinWidth)
                        >= (CurioTopBarMetrics.listColumnMinWidth + 8 + CurioTopBarMetrics.detailColumnMinWidth)
                    let preserveSplit = splitFitsAtMin
                        && store.isInspectorVisible
                        && store.primarySelectedDocument != nil
                        && !isDocumentListCollapsedByUser
                        && (!store.isActiveCollectionInlineGallery || store.isViewingDocumentFromGallery)
                    let maxAllowed = maxAllowedSidebarWidth(for: windowWidth, preservingSplit: preserveSplit)
                    let proposedHalfPt = ((start + value.translation.width) * 2.0).rounded() / 2.0
                    let clamped = min(
                        maxAllowed,
                        max(CurioTopBarMetrics.sidebarMinWidth, proposedHalfPt)
                    )
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        if sidebarDragStartWidth == nil {
                            sidebarDragStartWidth = start
                        }
                        if abs(activeSidebarWidthState - clamped) >= 0.25 {
                            setSidebarWidthState(clamped)
                        }
                    }
                }
                .onEnded { _ in
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        sidebarDragStartWidth = nil
                    }
                }
        )
    }

    private var documentListReopenEdgeHandle: some View {
        ZStack(alignment: .leading) {
            if reopenEdgeDragActive {
                Rectangle()
                    .fill(Color.accentColor.opacity(0.5))
                    .frame(width: 2)
            }
            Color.clear
                .frame(width: 8)
                .padding(.top, CurioTopBarMetrics.height)
                .contentShape(Rectangle())
        }
        .ignoresSafeArea()
        .onHover { hovering in
            if hovering && !reopenEdgeDragActive {
                reopenEdgeDragActive = true
                NSCursor.resizeRight.push()
            } else if !hovering && reopenEdgeDragActive {
                reopenEdgeDragActive = false
                NSCursor.pop()
            }
        }
        .onDisappear {
            if reopenEdgeDragActive {
                reopenEdgeDragActive = false
                NSCursor.pop()
            }
        }
        .gesture(
            DragGesture(minimumDistance: 12, coordinateSpace: .named("curioWorkspaceSplit"))
                .onChanged { value in
                    if value.translation.width > 36 && isDocumentListCollapsedByUser {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        CurioMotion.perform(reduceMotion: reduceMotion) {
                            isDocumentListCollapsedByUser = false
                            setListWidthState(max(CurioTopBarMetrics.listColumnMinWidth, value.translation.width))
                        }
                    }
                }
        )
    }

    private func columnResizeHandle(rightWidth: CGFloat, currentListWidth: CGFloat) -> some View {
        ZStack {
            Rectangle()
                .fill(
                    isHoveringResizeHandle || dragStartWidth != nil
                        ? Color.accentColor.opacity(0.45)
                        : Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08)
                )
                .frame(width: isHoveringResizeHandle || dragStartWidth != nil ? 2 : 1)
                .background(CurioToolbarIdentifierProbe(id: "curio.workspace.splitDivider"))
            Color.clear
                .frame(width: 8)
                .padding(.top, CurioTopBarMetrics.height)
                .contentShape(Rectangle())
        }
        .frame(width: 8)
        .ignoresSafeArea(.container, edges: [.top, .bottom])
        .accessibilityLabel("Resize document list column")
        .onHover { hovering in
            if hovering && !isHoveringResizeHandle {
                isHoveringResizeHandle = true
                NSCursor.resizeLeftRight.push()
            } else if !hovering && isHoveringResizeHandle {
                isHoveringResizeHandle = false
                NSCursor.pop()
            }
        }
        .onDisappear {
            if isHoveringResizeHandle {
                isHoveringResizeHandle = false
                NSCursor.pop()
            }
        }
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .named("curioWorkspaceSplit"))
                .onChanged { value in
                    let start = dragStartWidth ?? currentListWidth
                    let rawProposed = start + value.translation.width

                    // Dragging the barrier past the minimum stop snaps the Middle Tab (Document List) closed cleanly
                    if rawProposed < CurioTopBarMetrics.listColumnSnapCloseThreshold,
                       store.primarySelectedDocument != nil {
                        dragStartWidth = nil
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        CurioMotion.perform(reduceMotion: reduceMotion) {
                            isDocumentListCollapsedByUser = true
                        }
                        return
                    }

                    // Dragging the barrier far right snaps the open Document Detail closed into full-width List / Gallery view
                    let detailRemaining = rightWidth - rawProposed - 8
                    if detailRemaining < 236 {
                        dragStartWidth = nil
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        CurioMotion.perform(reduceMotion: reduceMotion) {
                            if isGallerySplitContext {
                                store.returnToInlineGalleryGrid()
                            } else {
                                store.closeActiveDocument()
                            }
                            compactPreferDocumentList = true
                        }
                        return
                    }

                    let minListW = activeListColumnMinWidth
                    let dynamicUpper = max(
                        minListW,
                        min(
                            activeListColumnMaxWidth,
                            rightWidth - CurioTopBarMetrics.detailColumnMinWidth - 8
                        )
                    )
                    let proposedHalfPt = (rawProposed * 2.0).rounded() / 2.0
                    let clamped = min(
                        dynamicUpper,
                        max(minListW, proposedHalfPt)
                    )
                    let currentTarget = isGallerySplitContext ? activeGalleryWidthState : activeListWidthState
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        if dragStartWidth == nil {
                            dragStartWidth = start
                        }
                        if abs(currentTarget - clamped) >= 0.25 {
                            if isGallerySplitContext {
                                setGalleryWidthState(clamped)
                            } else {
                                setListWidthState(clamped)
                            }
                        }
                    }
                }
                .onEnded { _ in
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        dragStartWidth = nil
                    }
                }
        )
    }

    // MARK: - COLUMN 1: Craft-Inspired Customizable Sidebar (Cards / Classic + Pinned & Collections)

    private var sidebarColumn: some View {
        let isCardStyle = store.sidebarSettings.visualStyle == .cards
        let visibleSections = store.sidebarSettings.sections.filter(\.isVisible)

        return ScrollView {
            VStack(alignment: .leading, spacing: isCardStyle ? 10 : 14) {
                ForEach(visibleSections) { pref in
                    switch pref.kind {
                    case .pinned:
                        let pinnedDocs = store.allPinnedDocuments
                        if isCardStyle || !pinnedDocs.isEmpty || store.showingFavoritesOnly {
                            sidebarPinnedSection(pinnedDocs: pinnedDocs)
                                .curioSidebarSectionCard(enabled: isCardStyle)
                        }

                    case .collections:
                        sidebarCollectionsSection
                            .curioSidebarSectionCard(enabled: isCardStyle)
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 8)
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

    private func sidebarSectionTitleRow(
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
        .padding(.horizontal, 10)
        .padding(.top, 2)
        .padding(.bottom, 2)
    }

    private func sidebarPinnedSection(pinnedDocs: [DocumentRecord]) -> some View {
        let previewLimit = store.sidebarSettings.pinnedPreviewLimit
        let inlinePins = previewLimit > 0 ? Array(pinnedDocs.prefix(previewLimit)) : []

        return VStack(alignment: .leading, spacing: 2) {
            sidebarSectionTitleRow(
                "Pinned",
                trailingContent: (!pinnedDocs.isEmpty && previewLimit > 0) ? AnyView(
                    Button {
                        CurioMotion.perform(reduceMotion: reduceMotion) {
                            isPinnedSectionExpanded.toggle()
                        }
                    } label: {
                        Image(systemName: isPinnedSectionExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .frame(width: 18, height: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .help(isPinnedSectionExpanded ? "Hide Pinned Preview" : "Show Pinned Preview")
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
                            store.openPinnedPage()
                        } label: {
                            HStack(spacing: 6) {
                                Text("See All Pinned (\(pinnedDocs.count))")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4.5)
                            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                    }
                }
                .padding(.top, 1)
            }
        }
    }

    private var sidebarCollectionsSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            sidebarSectionTitleRow(
                "Collections",
                trailingContent: AnyView(
                    Button {
                        CurioFocusHelper.resignActiveTextInput()
                        store.newCollectionDefaultParentID = nil
                        store.showNewCollectionSheet = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 18, height: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .help("New Collection")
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
    private func sidebarLeadingGlyph(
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

    private func sidebarPinnedRow(count: Int) -> some View {
        let isSelected = store.showingFavoritesOnly
        let isKeyWindow = showsActiveSidebarSelection
        let isSelectedAndKey = isSelected && isKeyWindow

        let rowFill: Color = {
            guard isSelected else { return .clear }
            return isKeyWindow ? Color.accentColor : Color.primary.opacity(0.12)
        }()
        let activeFg: Color = isSelectedAndKey ? .white : .primary

        return Button {
            CurioFocusHelper.resignActiveTextInput()
            store.openPinnedPage()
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
                    .lineLimit(1)

                Spacer(minLength: 4)

                if store.sidebarSettings.showItemCounts {
                    Text("\(count)")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(isSelectedAndKey ? .white.opacity(0.9) : .secondary)
                }
            }
            .padding(.leading, 10)
            .padding(.trailing, 10)
            .padding(.vertical, 6.5)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(rowFill)
                    .transaction { $0.animation = nil }
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityLabel("Pinned Documents, \(count) items")
    }

    private func sidebarQuickDocumentRow(_ doc: DocumentRecord, contextKind: SidebarSectionKind) -> some View {
        let docCol = store.collections.first(where: { $0.id == doc.collectionID })
        let fields = store.fieldsByCollection[doc.collectionID] ?? []
        let title = doc.primaryTitle(fields: fields)
        let accent = Color(hex: docCol?.accentHex ?? "#007AFF")
        let isActiveDoc = store.selectedDocumentIDs.contains(doc.id) && store.selectedDocumentIDs.count == 1
        let symbol = docCol?.iconName ?? "doc"

        return Button {
            CurioFocusHelper.resignActiveTextInput()
            if contextKind == .pinned && store.showingFavoritesOnly {
                store.openPinnedPage(selectingDocumentID: doc.id)
            } else {
                store.navigateToDocument(id: doc.id)
            }
            compactPreferDocumentList = false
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
                    .lineLimit(1)

                Spacer(minLength: 4)
            }
            .padding(.leading, 10)
            .padding(.trailing, 10)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isActiveDoc ? Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.065) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .help(docCol != nil ? "\(title) — \(docCol!.name)" : title)
        .accessibilityLabel(docCol != nil ? "\(title), in \(docCol!.name)" : title)
        .contextMenu {
            documentRichContextMenuItems(for: doc, showCollectionJump: true)
        }
    }

    // MARK: - INLINE GALLERY VIEW (Uniform Proportional Cards w/ Swift Seamless Reflow + Side-by-Side Split)

    @ViewBuilder
    private func masonryGalleryBody(
        docs: [DocumentRecord],
        in col: CollectionSchema
    ) -> some View {
        if docs.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 30, weight: .regular))
                    .foregroundStyle(.tertiary)
                Text("No documents in \(col.name)")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
                Button("New Document") {
                    store.beginNewDocumentSheet(in: col.id)
                }
                .curioGlassButton(prominent: true)
                .controlSize(.small)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 80)
        } else {
            CurioAdaptiveCardsGridHost(
                minCardWidth: 154,
                minColumns: 2,
                maxColumns: 6,
                spacing: 12
            ) {
                ForEach(docs) { doc in
                    inlineGalleryCard(doc, in: col)
                }
            }
        }
    }

    /// Unified Gallery pane preserving structural identity (and scroll offset!) across Full-Width and Split modes,
    /// while isolating card evaluations from per-pixel container width updates during 120Hz resizing.
    private func unifiedGalleryPane(
        for col: CollectionSchema,
        isSplitMode: Bool
    ) -> some View {
        let docs = store.visibleDocuments
        let horizontalPad: CGFloat = isSplitMode ? 12 : 16

        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: isSplitMode ? 12 : 14) {
                    if isSplitMode && isUnifiedSearchFocused && !store.isSearchingWorkspace {
                        suggestedQuickFiltersCard
                    }

                    if shouldShowSummary(for: col) && !col.summaryPinnedToBottom {
                        summarySectionView(for: col)
                    }

                    masonryGalleryBody(docs: docs, in: col)
                }
                .padding(.horizontal, horizontalPad)
                .padding(.top, isSplitMode ? 6 : 8)
                .padding(.bottom, isSplitMode ? 22 : 26)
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

            if shouldShowSummary(for: col) && col.summaryPinnedToBottom {
                Divider().opacity(0.45)
                summarySectionView(for: col)
                    .padding(.horizontal, isSplitMode ? 14 : 18)
                    .padding(.vertical, 10)
            }
        }
    }

    private func fullWidthGalleryTopBar(for col: CollectionSchema, rightWidth: CGFloat) -> some View {
        let docs = store.visibleDocuments
        let itemCount = docs.count
        let subtitleCount = "\(itemCount) \(itemCount == 1 ? "document" : "documents")"

        return ZStack {
            CurioToolbarWindowDragArea()
            HStack(spacing: CurioTopBarMetrics.interGroupSpacing) {
                if !isSidebarVisible {
                    windowLeadingControlCluster
                        .padding(.trailing, 10)
                }

                if store.canNavigateBack {
                    CurioToolbarCircleButton(
                        systemImage: "chevron.left",
                        iconSize: 14,
                        iconWeight: .semibold,
                        helpText: "Back (⌘[)",
                        accessibilityTitle: "Navigate Back"
                    ) {
                        CurioFocusHelper.resignActiveTextInput()
                        store.navigateBack()
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(2)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(col.name)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(subtitleCount)
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(minWidth: 0)
                .layoutPriority(0)

                Spacer(minLength: 10)

                // Standalone `36x36pt` circular `[⋯]` + `[Compose]` + `[🔍▾ Search]` inside one `GlassEffectContainer`
                CurioLiquidGlassToolbarCluster(spacing: CurioTopBarMetrics.interGroupSpacing) {
                    CurioToolbarCircleMenu(
                        systemImage: "ellipsis",
                        helpText: "Collection Actions",
                        accessibilityTitle: "Collection Actions"
                    ) {
                        collectionMenuItems(for: col)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(2)

                    CurioToolbarCircleButton(
                        systemImage: "square.and.pencil",
                        helpText: "New Document (⌘N)",
                        accessibilityTitle: "New Document"
                    ) {
                        CurioFocusHelper.resignActiveTextInput()
                        store.beginNewDocumentSheet(in: col.id)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(2)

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

    private func inlineGalleryCard(
        _ doc: DocumentRecord,
        in col: CollectionSchema
    ) -> some View {
        let fields = store.fieldsByCollection[col.id] ?? []
        let ctx = store.formulaContext
        let visibleFields = FormulaAndSummaryEngine.visibleFields(in: fields, on: doc, context: ctx)
        let title = doc.primaryTitle(fields: fields)
        let cover = doc.coverMedia(fields: visibleFields)
        let subtitleText: String? = {
            guard let subField = fields.first(where: \.isSubtitle),
                  FormulaAndSummaryEngine.isFieldConditionallyVisible(
                      subField,
                      on: doc,
                      collectionFields: fields,
                      context: ctx
                  ) else {
                return nil
            }
            let raw = store.displayString(for: subField, on: doc, context: ctx)
            return raw.isEmpty ? nil : raw
        }()
        let compactSnippets: [String] = {
            guard cover == nil else { return [] }
            let candidates = visibleFields.filter {
                !$0.isPrimaryTitle && !$0.isSubtitle && $0.showInTable && $0.kind != .image && $0.kind != .secret
            }
            var lines: [String] = []
            for pf in candidates {
                let val = store.displayString(for: pf, on: doc, context: ctx)
                if !val.isEmpty {
                    lines.append("\(pf.name): \(val)")
                }
                if lines.count >= 2 { break }
            }
            return lines
        }()
        let isSelected = store.selectedDocumentIDs.contains(doc.id)

        return CompactUniformGalleryCardView(
            title: title,
            subtitle: subtitleText,
            snippets: compactSnippets,
            fallbackSymbol: col.iconName,
            cover: cover,
            vault: store.mediaVault,
            isSelected: isSelected,
            isPinned: doc.isFavorite,
            onTap: {
                CurioFocusHelper.resignActiveTextInput()
                if store.isMultiSelectMode {
                    if store.selectedDocumentIDs.contains(doc.id) {
                        store.selectedDocumentIDs.remove(doc.id)
                    } else {
                        store.selectedDocumentIDs.insert(doc.id)
                    }
                } else {
                    CurioMotion.perform(reduceMotion: reduceMotion) {
                        if isSelected && store.isViewingDocumentFromGallery && store.isInspectorVisible {
                            store.returnToInlineGalleryGrid()
                        } else {
                            isDocumentListCollapsedByUser = false
                            compactPreferDocumentList = false
                            store.openDocumentFromInlineGallery(doc.id)
                        }
                    }
                }
            },
            menuContent: {
                documentRichContextMenuItems(for: doc, showCollectionJump: false)
            }
        )
    }

    // MARK: - COLUMN 2: Document List Column (Unified 52pt Top Bar — Zero Redundant Inline Search!)

    private func documentListColumn(
        showTrailingSplitBorder: Bool
    ) -> some View {
        let activeCol = store.activeCollection

        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if isUnifiedSearchFocused && !store.isSearchingWorkspace {
                        suggestedQuickFiltersCard
                    }

                    if !store.isSearchingWorkspace,
                       let col = activeCol,
                       !store.showingFavoritesOnly,
                       shouldShowSummary(for: col),
                       !col.summaryPinnedToBottom {
                        summarySectionView(for: col)
                    }

                    documentCardsListBody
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

    private var columnTwoHeaderBar: some View {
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
            return "\(itemCount) \(itemCount == 1 ? "document" : "documents")"
        }()

        return HStack(spacing: CurioTopBarMetrics.interGroupSpacing) {
            if !isSidebarVisible {
                // Exact same `(x = 96..132pt, centerY = 26pt)` coordinate as when the sidebar is open (`topbar_38.png`)!
                windowLeadingControlCluster
                    .padding(.trailing, 10)
            }

            if store.canNavigateBack && !store.isSearchingWorkspace {
                CurioToolbarCircleButton(
                    systemImage: "chevron.left",
                    iconSize: 14,
                    iconWeight: .semibold,
                    helpText: "Back (⌘[)",
                    accessibilityTitle: "Navigate Back"
                ) {
                    CurioFocusHelper.resignActiveTextInput()
                    store.navigateBack()
                }
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(2)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(subtitleCount)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(minWidth: 0)
            .layoutPriority(0)

            Spacer(minLength: 8)

            if !store.showingFavoritesOnly, let col = store.activeCollection, store.isCollectionUnlocked(col) {
                collectionMenuButton(for: col)
                    .background(CurioToolbarIdentifierProbe(id: "curio.toolbar.collectionActionsButton"))
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(2)
            } else if store.showingFavoritesOnly {
                pinnedHeaderMenuButton
                    .background(CurioToolbarIdentifierProbe(id: "curio.toolbar.collectionActionsButton"))
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(2)
            }
        }
        .padding(.leading, isSidebarVisible ? 20 : CurioTopBarMetrics.trafficLightsClearanceWidth)
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity)
        .frame(height: CurioTopBarMetrics.height)
    }

    private var pinnedHeaderMenuButton: some View {
        CurioToolbarCircleMenu(
            systemImage: "ellipsis",
            helpText: "Pinned Actions",
            accessibilityTitle: "Pinned Actions"
        ) {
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
    }

    /// Unified `52pt` top bar used when the Document List occupies the full right workspace (when no document is open or in compact single-pane mode).
    private func fullWidthDocumentListTopBar(rightWidth: CGFloat) -> some View {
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
            return "\(itemCount) \(itemCount == 1 ? "document" : "documents")"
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
                        systemImage: "chevron.left",
                        iconSize: 14,
                        iconWeight: .semibold,
                        helpText: "Back (⌘[)",
                        accessibilityTitle: "Navigate Back"
                    ) {
                        CurioFocusHelper.resignActiveTextInput()
                        store.navigateBack()
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(2)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(subtitleCount)
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(minWidth: 0)
                .layoutPriority(0)

                Spacer(minLength: 10)

                CurioLiquidGlassToolbarCluster(spacing: CurioTopBarMetrics.interGroupSpacing) {
                    if !store.showingFavoritesOnly, let col = store.activeCollection, store.isCollectionUnlocked(col) {
                        CurioToolbarCircleMenu(
                            systemImage: "ellipsis",
                            helpText: "Collection Actions",
                            accessibilityTitle: "Collection Actions"
                        ) {
                            collectionMenuItems(for: col)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .layoutPriority(2)

                        CurioToolbarCircleButton(
                            systemImage: "square.and.pencil",
                            helpText: "New Document (⌘N)",
                            accessibilityTitle: "New Document"
                        ) {
                            CurioFocusHelper.resignActiveTextInput()
                            store.beginNewDocumentSheet(in: col.id)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .layoutPriority(2)
                    } else if store.showingFavoritesOnly {
                        pinnedHeaderMenuButton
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

    private var suggestedQuickFiltersCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Suggested")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)

            VStack(spacing: 0) {
                ForEach(Array(WorkspaceQuickSearchToken.allCases.enumerated()), id: \.element.id) { idx, token in
                    Button {
                        store.activeQuickSearchToken = token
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
                    .buttonStyle(.plain)
                    .focusEffectDisabled()

                    if idx < WorkspaceQuickSearchToken.allCases.count - 1 {
                        Divider().padding(.leading, 38)
                    }
                }
            }
            .curioGroupedCard(cornerRadius: CurioConcentricMetrics.listCardRadius)
        }
    }

    // MARK: - Column 2 `⋯` Collection Menu (`36x36pt` Liquid Glass Circle & Gallery Shared Capsule Menu)

    private func collectionMenuButton(for col: CollectionSchema) -> some View {
        CurioToolbarCircleMenu(
            systemImage: "ellipsis",
            helpText: "Collection Actions",
            accessibilityTitle: "Collection Actions"
        ) {
            collectionMenuItems(for: col)
        }
    }

    @ViewBuilder
    private func collectionMenuItems(for col: CollectionSchema) -> some View {
        let fields = store.fieldsByCollection[col.id] ?? []
        let colViews = store.savedViews.filter { $0.collectionID == col.id }
        let isGallery = store.inlineGalleryCollectionIDs.contains(col.id)

        // 1. View as Gallery / View as List & Explorer
        Button {
            CurioMotion.perform(reduceMotion: reduceMotion) {
                store.toggleInlineGalleryMode(for: col.id)
            }
        } label: {
            Label(
                isGallery ? "View as List" : "View as Gallery",
                systemImage: isGallery ? "list.bullet" : "square.grid.2x2"
            )
        }

        Button {
            if store.activeLayout == .charts {
                store.activeLayout = .table
            }
            store.showExplorerSheet = true
        } label: {
            Label("Open Explorer…", systemImage: "binoculars")
        }

        Button {
            store.activeLayout = .charts
            store.showExplorerSheet = true
        } label: {
            Label("Charts…", systemImage: "chart.bar.xaxis")
        }

        Divider()

        // 2. Select / Sort by / Indexes
        Button {
            store.isMultiSelectMode.toggle()
        } label: {
            Label(
                store.isMultiSelectMode ? "Done Selecting" : "Select",
                systemImage: "checkmark.circle"
            )
        }

        Menu {
            Button {
                store.activeSortFieldID = nil
            } label: {
                HStack {
                    Text("Default Order")
                    if store.activeSortFieldID == nil { Image(systemName: "checkmark") }
                }
            }
            Divider()
            ForEach(fields.filter { $0.kind != .image && $0.kind != .secret }) { f in
                Button {
                    if store.activeSortFieldID == f.id {
                        store.sortAscending.toggle()
                    } else {
                        store.activeSortFieldID = f.id
                        store.sortAscending = true
                    }
                } label: {
                    HStack {
                        Text(f.name)
                        if store.activeSortFieldID == f.id {
                            Image(systemName: store.sortAscending ? "arrow.up" : "arrow.down")
                        }
                    }
                }
            }
        } label: {
            Label("Sort By", systemImage: "arrow.up.arrow.down")
        }

        Menu {
            if store.activeIndexFilter != nil {
                Button("Clear Filter") {
                    store.activeIndexFilter = nil
                }
                Divider()
            }
            ForEach(fields.filter { $0.kind != .image && $0.kind != .secret }) { f in
                let buckets = store.availableIndexBuckets(for: f)
                if !buckets.isEmpty {
                    Menu(f.name) {
                        ForEach(buckets, id: \.self) { bucket in
                            Button(bucket) {
                                store.activeIndexFilter = (fieldID: f.id, bucket: bucket)
                            }
                        }
                    }
                }
            }
        } label: {
            Label("Indexes", systemImage: "character.book.closed")
        }

        Divider()

        // 3. Fields / Summary / Lists / Quick Recipes
        Button {
            store.openFieldsInEditMode = false
            store.showSchemaDesignerSheet = true
        } label: {
            Label("Fields…", systemImage: "list.bullet")
        }

        Button {
            store.showSummaryConfigSheet = true
        } label: {
            Label("Summary…", systemImage: "equal.circle")
        }

        Button {
            store.showListsManagerSheet = true
        } label: {
            Label("Lists…", systemImage: "list.bullet.rectangle")
        }

        Button {
            store.openQuickRecipesSheet()
        } label: {
            Label("Quick Recipes…", systemImage: "wand.and.stars")
        }

        Divider()

        // 4. Views / Spreadsheets / Export
        Button {
            store.showNewViewSheet = true
        } label: {
            Label("New View…", systemImage: "plus.circle")
        }

        Menu {
            Button {
                store.selectCollection(col.id)
            } label: {
                HStack {
                    Text("All Documents")
                    if store.selectedSavedViewID == nil { Image(systemName: "checkmark") }
                }
            }
            if !colViews.isEmpty {
                Divider()
                ForEach(colViews) { v in
                    Button {
                        store.applySavedView(v)
                    } label: {
                        HStack {
                            Text(v.name)
                            if store.selectedSavedViewID == v.id { Image(systemName: "checkmark") }
                        }
                    }
                }
                Divider()
                Menu("Delete View") {
                    ForEach(colViews) { v in
                        Button(v.name, role: .destructive) {
                            store.deleteSavedView(v.id)
                        }
                    }
                }
            }
        } label: {
            Label("Views", systemImage: "eye")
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

        Menu {
            Button("CSV…") {
                exportFormattedTable(for: col.id, format: .csvExcelBOM)
            }
            Button("TSV…") {
                exportFormattedTable(for: col.id, format: .tsv)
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
            Label("Export Collection…", systemImage: "square.and.arrow.up")
        }

        Divider()

        // 5. Edit Collection, Sub-collection & Workspace Settings
        Button {
            store.editingCollection = col
        } label: {
            Label("Edit Collection…", systemImage: "square.and.pencil")
        }

        Menu {
            Button("New Sub-collection…") {
                store.newCollectionDefaultParentID = col.id
                store.showNewCollectionSheet = true
            }
            Button("Auto-Fill…") {
                store.commandPaletteInitialTab = 1
                store.showCommandPaletteSheet = true
            }
            Button("Customize Sidebar…") {
                store.showSidebarCustomizeSheet = true
            }
            Button("Settings…") {
                store.openSettingsModal(subpage: nil)
            }
            Button("Shortcuts…") {
                store.openSettingsModal(subpage: "shortcuts")
            }
            Divider()
            if col.isLocked && store.isCollectionUnlocked(col) {
                Button("Lock Collection") {
                    store.lockCollectionSession(col.id)
                }
            }
            Button("Delete Collection", role: .destructive) {
                store.deleteCollection(col.id)
            }
        } label: {
            Label("More", systemImage: "ellipsis.circle")
        }
    }

    // MARK: - Active Filter / Multi-Select Subbar

    @ViewBuilder
    private var activeContextSubbar: some View {
        if store.isMultiSelectMode {
            HStack(spacing: 10) {
                Text("\(store.selectedDocumentIDs.count) selected")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Delete", role: .destructive) {
                    store.deleteSelectedDocuments()
                    store.isMultiSelectMode = false
                }
                .disabled(store.selectedDocumentIDs.isEmpty)
                .controlSize(.small)

                Button("Done") {
                    store.isMultiSelectMode = false
                }
                .curioGlassButton(prominent: true)
                .controlSize(.small)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
        } else if let idxFilter = store.activeIndexFilter,
                  let field = store.activeFields.first(where: { $0.id == idxFilter.fieldID }) {
            HStack(spacing: 6) {
                Text("Index: \(field.name) = \(idxFilter.bucket)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                Spacer()
                Button("Clear") {
                    store.activeIndexFilter = nil
                }
                .font(.system(size: 12, weight: .medium))
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .foregroundStyle(Color.accentColor)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        } else if store.selectedSavedViewID != nil, let col = store.activeCollection {
            HStack(spacing: 6) {
                Text("Filtered View")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                Spacer()
                Button("Show All") {
                    store.selectCollection(col.id)
                }
                .font(.system(size: 12, weight: .medium))
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .foregroundStyle(Color.accentColor)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
    }

    // MARK: - Collapsible & Pinnable `Summary` Section

    private func shouldShowSummary(for col: CollectionSchema) -> Bool {
        col.showSummaryRibbon && (!col.summaryEntries.isEmpty || col.showItemCountInSummary)
    }

    private func summarySectionView(for col: CollectionSchema) -> some View {
        let fields = store.fieldsByCollection[col.id] ?? []
        let canChart = CollectionChartBuilder.hasChartableData(fields: fields, documents: store.visibleDocuments)

        return VStack(alignment: .leading, spacing: 6) {
            Button {
                CurioMotion.perform(reduceMotion: reduceMotion) {
                    store.isSummaryCollapsed.toggle()
                }
            } label: {
                HStack {
                    Text("Summary")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: store.isSummaryCollapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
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
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer(minLength: 6)
                            Text(store.evaluateSummaryEntry(entry, in: col))
                                .font(.system(size: 13.5, weight: .regular))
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

                HStack(spacing: 10) {
                    if canChart {
                        Button {
                            store.activeLayout = .charts
                            store.showExplorerSheet = true
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "chart.bar.xaxis")
                                    .font(.system(size: 11))
                                Text("Explore Charts")
                                    .font(.system(size: 12, weight: .medium))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                        .accessibilityLabel("Explore Charts for \(col.name)")
                    }

                    Spacer(minLength: 6)

                    Button {
                        var updated = col
                        updated.summaryPinnedToBottom.toggle()
                        store.updateCollection(updated)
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
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                }
                .padding(.top, 2)
                .padding(.horizontal, 4)
            }
        }
    }

    // MARK: - Column 2 Document Cards Body (Supports Scoped Current Collection + All Collections Search! `v1_27.png`)

    @ViewBuilder
    private var documentCardsListBody: some View {
        let docs = store.visibleDocuments
        let crossDocs = store.crossCollectionSearchMatches

        if store.isSearchingWorkspace {
            if docs.isEmpty && crossDocs.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 26, weight: .regular))
                        .foregroundStyle(.tertiary)
                    Text("No matching documents")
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
            VStack(spacing: 12) {
                Image(systemName: "doc.text")
                    .font(.system(size: 28, weight: .regular))
                    .foregroundStyle(.tertiary)
                Text("No documents")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
                if !store.showingFavoritesOnly, let col = store.activeCollection {
                    Button("New Document") {
                        store.beginNewDocumentSheet(in: col.id)
                    }
                    .curioGlassButton(prominent: true)
                    .controlSize(.small)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 64)
        } else {
            LazyVStack(spacing: 9) {
                ForEach(docs) { doc in
                    documentCardRow(doc, showCollectionBadge: store.showingFavoritesOnly)
                }
            }
        }
    }

    // MARK: - Individual Document Card Row (Two-Finger Trackpad Swipe + Rich Context Menu! `v4_03.png`, `v4_06.png`, `v5_04.png`)

    private func documentCardRow(_ doc: DocumentRecord, showCollectionBadge: Bool) -> some View {
        let fields = store.fieldsByCollection[doc.collectionID] ?? []
        let ctx = store.formulaContext
        let visibleFields = FormulaAndSummaryEngine.visibleFields(in: fields, on: doc, context: ctx)
        let isSelected = store.selectedDocumentIDs.contains(doc.id)
        let title = doc.primaryTitle(fields: fields)
        let coverMedia = doc.coverMedia(fields: visibleFields)
        let detailFields = visibleFields.filter {
            !$0.isPrimaryTitle && $0.showInTable && $0.kind != .image && $0.kind != .secret
        }
        let thumbRadius = CurioConcentricMetrics.innerRadius(
            outer: CurioConcentricMetrics.listCardRadius,
            padding: 11,
            minimum: 8
        )

        return CurioTrackpadSwipeRow(
            rowID: doc.id,
            isPinned: doc.isFavorite,
            isEnabled: !store.isMultiSelectMode,
            onTogglePin: {
                store.toggleFavorite(docID: doc.id)
            },
            onShare: { anchorView in
                CurioDocumentShareHelper.presentShare(for: doc, in: store, relativeTo: anchorView)
            },
            onDelete: {
                store.deleteDocuments(ids: [doc.id])
            }
        ) {
            HStack(alignment: .center, spacing: 10) {
                if store.isMultiSelectMode {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 16))
                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                }

                if let coverMedia {
                    VaultFittedImagePreview(
                        mediaRef: coverMedia,
                        vault: store.mediaVault,
                        preferOriginal: false,
                        maxWidth: 46,
                        maxHeight: 46,
                        cornerRadius: min(thumbRadius, 9),
                        uniformContainer: true,
                        contentPadding: 5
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
                            .lineLimit(1)

                        if doc.isFavorite && !store.showingFavoritesOnly {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 9.5))
                                .foregroundStyle(Color(hex: "#FF9500"))
                        }
                    }

                    ForEach(detailFields.prefix(3)) { df in
                        let formatted = store.displayString(for: df, on: doc, context: ctx)
                        if !(df.configuration.hideIfEmptyInList && formatted.isEmpty) && !formatted.isEmpty {
                            if let linkedItems = store.resolvedLinkedDocumentItems(for: df, on: doc, context: ctx),
                               !linkedItems.isEmpty {
                                HStack(alignment: .top, spacing: 5) {
                                    if df.configuration.showCaptionInList {
                                        Text(df.name)
                                            .font(.system(size: 12.5, weight: .regular))
                                            .foregroundStyle(.primary.opacity(0.84))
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
                            } else {
                                HStack(alignment: .firstTextBaseline, spacing: 5) {
                                    if df.configuration.showCaptionInList {
                                        Text(df.name)
                                            .font(.system(size: 12.5, weight: .regular))
                                            .foregroundStyle(.primary.opacity(0.84))
                                            .lineLimit(1)
                                            .truncationMode(.tail)
                                            .layoutPriority(0.5)
                                    }
                                    Text(formatted)
                                        .font(.system(size: 12.5, weight: .regular))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(df.configuration.multipleLinesInList ? 3 : 1)
                                        .layoutPriority(1)
                                }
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
                                .lineLimit(1)
                        }
                        .foregroundStyle(Color(hex: docCol.accentHex))
                        .padding(.top, 1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    CurioFocusHelper.resignActiveTextInput()
                    store.selectedDocumentIDs = [doc.id]
                    store.isInspectorVisible = true
                    compactPreferDocumentList = false
                    store.beginEditDocumentSheet(for: doc.id)
                }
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
                accentColor: .accentColor
            )
            .contextMenu {
                documentRichContextMenuItems(for: doc, showCollectionJump: showCollectionBadge)
            }
        }
    }

    // MARK: - Rich Document Context Menu (`v5_04.png`)

    @ViewBuilder
    private func documentRichContextMenuItems(for doc: DocumentRecord, showCollectionJump: Bool) -> some View {
        let docCol = store.collections.first(where: { $0.id == doc.collectionID })
        let otherUnlockedCols = store.userCollections.filter {
            $0.id != doc.collectionID && store.isCollectionUnlocked($0)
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
                doc.isFavorite ? "Unpin Document" : "Pin Document",
                systemImage: doc.isFavorite ? "pin.slash" : "pin"
            )
        }

        Divider()

        Button {
            store.beginEditDocumentSheet(for: doc.id)
        } label: {
            Label("Edit Document…", systemImage: "square.and.pencil")
        }

        Button {
            store.beginNewDocumentSheet(in: doc.collectionID)
        } label: {
            Label("New Document…", systemImage: "plus")
        }

        Button {
            _ = store.duplicateDocument(docID: doc.id)
        } label: {
            Label("Duplicate Document", systemImage: "plus.square.on.square")
        }

        Menu {
            Button {
                _ = store.applyCleanTemplateCloneRecipe(from: doc.id)
            } label: {
                Label("Duplicate as Clean Template", systemImage: "doc.on.doc")
            }

            Divider()

            Button {
                store.openQuickRecipesSheet(kind: .subscriptionQuickAdd, sourceDocumentID: doc.id)
            } label: {
                Label("Quick-Add Subscription…", systemImage: "creditcard.and.123")
            }

            Button {
                store.openQuickRecipesSheet(kind: .urlBookmark, sourceDocumentID: doc.id)
            } label: {
                Label("Save URL Bookmark…", systemImage: "safari")
            }

            Button {
                store.openQuickRecipesSheet(kind: .structuredClipboard, sourceDocumentID: doc.id)
            } label: {
                Label("Paste Key-Value / Spreadsheet Rows…", systemImage: "doc.on.clipboard")
            }
        } label: {
            Label("Quick Recipes", systemImage: "wand.and.stars")
        }

        Divider()

        Button {
            CurioDocumentShareHelper.presentShare(for: doc, in: store)
        } label: {
            Label("Share Document…", systemImage: "square.and.arrow.up")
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
                Label("Move to", systemImage: "folder")
            }
        }

        Divider()

        Button(role: .destructive) {
            store.deleteDocuments(ids: [doc.id])
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }

    // MARK: - Locked Collection Gate & Top Bar

    private func lockedCollectionTopBar(_ col: CollectionSchema, rightWidth: CGFloat) -> some View {
        ZStack {
            CurioToolbarWindowDragArea()
            HStack(spacing: CurioTopBarMetrics.interGroupSpacing) {
                if !isSidebarVisible {
                    windowLeadingControlCluster
                        .padding(.trailing, 10)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(col.name)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text("Encrypted")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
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

    private func lockedCollectionView(_ col: CollectionSchema) -> some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "lock.fill")
                .font(.system(size: 32, weight: .regular))
                .foregroundStyle(.secondary)
            Text("\(col.name) is Encrypted")
                .font(.system(size: 15, weight: .semibold))
            Text(
                store.vaultKeyManager.isRAMOnlyPassphraseMode
                    ? "Enter your Vault Passphrase or 28-character Decryption Key to decrypt documents."
                    : "Authenticate with Touch ID or your Mac password to decrypt documents."
            )
            .font(.system(size: 13))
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

    private func exportFormattedTable(for collectionID: UUID, format: SpreadsheetExportFormat) {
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
            try? Data(payload.content.utf8).write(to: dest, options: .atomic)
        }
    }

    private func exportJSONBackup() {
        guard let data = try? store.exportFullWorkspaceArchiveData() else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Curio-Workspace-Backup.json"
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let dest = panel.url {
            try? data.write(to: dest, options: .atomic)
        }
    }
}

private struct SidebarContainerDropDelegate: DropDelegate {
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

private struct SidebarContainerTreeBranchView: View {
    @Bindable var store: WorkspaceStore
    let col: CollectionSchema
    let depth: Int
    let isWindowActive: Bool
    @Binding var expandedParentIDs: Set<UUID>
    @Binding var draggedContainerID: UUID?
    @Binding var hoveredDropTargetID: UUID?
    var onExportCollection: (UUID, SpreadsheetExportFormat) -> Void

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
        let isSelected = !store.showingFavoritesOnly && store.selectedCollectionID == col.id
        let isExpanded = expandedParentIDs.contains(col.id) || hasSelectedDescendant(in: childItems)
        let isKeyWindow = isWindowActive
        let isSelectedAndKey = isSelected && isKeyWindow
        let isDropHovered = hoveredDropTargetID == col.id

        let rowFill: Color = {
            guard isSelected else { return .clear }
            return isKeyWindow ? Color.accentColor : Color.primary.opacity(0.12)
        }()
        let activeTextFg: Color = isSelectedAndKey ? .white : .primary
        let accent = Color(hex: col.accentHex)
        let iconMode = store.sidebarSettings.iconMode

        VStack(alignment: .leading, spacing: 2) {
            // Craft-aligned row: fixed leading indent (`10 + depth * 16`), aligned icon regardless of disclosure chevron,
            // and disclosure chevron cleanly positioned on the trailing side!
            HStack(spacing: 6) {
                Button {
                    CurioFocusHelper.resignActiveTextInput()
                    if !childItems.isEmpty {
                        expandedParentIDs.insert(col.id)
                    }
                    store.selectCollection(col.id)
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
                                Image(systemName: col.iconName)
                                    .font(.system(size: 13.5, weight: .medium))
                                    .foregroundStyle(isSelectedAndKey ? Color.white : accent)
                                    .frame(width: 18, height: 18)
                            }
                        }

                        Text(col.name)
                            .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                            .foregroundStyle(activeTextFg)
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        if col.isLocked && !store.isCollectionUnlocked(col) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 10.5))
                                .foregroundStyle(isSelectedAndKey ? .white.opacity(0.9) : .secondary)
                        } else if store.sidebarSettings.showItemCounts {
                            Text("\(store.totalDocumentCount(in: col.id))")
                                .font(.system(size: 12, weight: .regular))
                                .foregroundStyle(isSelectedAndKey ? .white.opacity(0.9) : .secondary)
                        }
                    }
                    .padding(.vertical, 6.5)
                    .padding(.leading, 10 + CGFloat(depth) * 16)
                    .padding(.trailing, childItems.isEmpty ? 10 : 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()

                if !childItems.isEmpty {
                    Button {
                        if expandedParentIDs.contains(col.id) {
                            expandedParentIDs.remove(col.id)
                        } else {
                            expandedParentIDs.insert(col.id)
                        }
                    } label: {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(isSelectedAndKey ? .white.opacity(0.88) : .secondary)
                            .frame(width: 18, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .padding(.trailing, 6)
                    .accessibilityLabel(isExpanded ? "Collapse \(col.name)" : "Expand \(col.name)")
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(rowFill)
                    .transaction { $0.animation = nil }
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
                Label("New Document…", systemImage: "square.and.pencil")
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
            Label("Edit Collection…", systemImage: "slider.horizontal.3")
        }

        if store.isCollectionUnlocked(col) {
            Button {
                store.selectCollection(col.id)
                store.openFieldsInEditMode = false
                store.showSchemaDesignerSheet = true
            } label: {
                Label("Fields…", systemImage: "list.bullet")
            }

            Button {
                store.selectCollection(col.id)
                store.openQuickRecipesSheet()
            } label: {
                Label("Quick Recipes…", systemImage: "wand.and.stars")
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
            ForEach(CollectionShortcutsPolicy.allCases) { policyOption in
                Button {
                    var copy = col
                    copy.shortcutsPolicy = policyOption
                    store.updateCollection(copy)
                } label: {
                    HStack {
                        Text(policyOption == .requireBiometrics ? "Require Touch ID" : policyOption.displayName)
                        if col.shortcutsPolicy == policyOption {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
            Divider()
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(col.shortcutsAliasCode, forType: .string)
                store.alertBannerMessage = "Copied Shortcuts Blind Alias \(col.shortcutsAliasCode)."
            } label: {
                Label("Copy Blind Alias (\(col.shortcutsAliasCode))", systemImage: "doc.on.doc")
            }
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
            store.deleteCollection(col.id)
        } label: {
            Label("Delete Collection", systemImage: "trash")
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
                        .font(.system(size: max(11, fontSize - 1), weight: .regular))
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
                        .font(.system(size: max(11, fontSize - 1), weight: .regular))
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
            }
            .lineLimit(1)
        }
    }
}

private struct CurioSingleDocumentLinkToken: View {
    let item: WorkspaceStore.LinkedDocumentLinkItem
    let suffix: String
    let fontSize: CGFloat
    let fontWeight: Font.Weight
    let isInteractive: Bool
    let onSelect: (UUID) -> Void

    @State private var isHovering: Bool = false

    var body: some View {
        if isInteractive {
            Button {
                CurioFocusHelper.resignActiveTextInput()
                onSelect(item.id)
            } label: {
                HStack(spacing: 0) {
                    Text(item.title)
                        .font(.system(size: fontSize, weight: fontWeight))
                        .foregroundStyle(Color.accentColor)
                        .underline(isHovering, color: Color.accentColor.opacity(0.75))
                        .lineLimit(1)
                    if !suffix.isEmpty {
                        Text(suffix)
                            .font(.system(size: fontSize, weight: .regular))
                            .foregroundStyle(Color.accentColor.opacity(0.85))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .onHover { hovering in
                isHovering = hovering
            }
            .help("Open \(item.title)")
            .accessibilityLabel("Open \(item.title)")
        } else {
            Text(item.title + suffix)
                .font(.system(size: fontSize, weight: fontWeight))
                .foregroundStyle(Color.accentColor)
                .lineLimit(1)
        }
    }
}

// MARK: - Uniform Proportional Gallery Card w/ Padded Image Stage (Full-Width & Side-by-Side Split)

private struct CompactUniformGalleryCardView<MenuContent: View>: View {
    let title: String
    let subtitle: String?
    let snippets: [String]
    let fallbackSymbol: String
    let cover: MediaReference?
    let vault: MediaVault
    let isSelected: Bool
    let isPinned: Bool
    let onTap: () -> Void
    @ViewBuilder let menuContent: () -> MenuContent

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered: Bool = false

    private let cardRadius: CGFloat = 13
    private let stageRadius: CGFloat = 9
    private let stageHeight: CGFloat = 96
    private let textAreaHeight: CGFloat = 38

    var body: some View {
        let hasSubtitle = !(subtitle?.isEmpty ?? true)

        VStack(alignment: .leading, spacing: 8) {
            // Fixed-height padded media stage so every card has identical proportions and images never look oversized
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: stageRadius, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.055 : 0.034))
                    .frame(height: stageHeight)

                if let cover {
                    paddedCoverPreview(cover)
                        .frame(maxWidth: .infinity)
                        .frame(height: stageHeight)
                } else if !snippets.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(snippets.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .frame(height: stageHeight, alignment: .topLeading)
                } else {
                    Image(systemName: fallbackSymbol.isEmpty ? "doc.text" : fallbackSymbol)
                        .font(.system(size: 22, weight: .regular))
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity)
                        .frame(height: stageHeight)
                }

                HStack(alignment: .center, spacing: 4) {
                    if isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 20, height: 20)
                            .background(Color(hex: "#FF9500").opacity(0.92), in: Circle())
                    }

                    Spacer(minLength: 0)

                    CurioCardEllipsisMenu(
                        size: 22,
                        iconSize: 10.5,
                        accessibilityTitle: "Actions for \(title)"
                    ) {
                        menuContent()
                    }
                    .background(.ultraThinMaterial, in: Circle())
                    .opacity(isHovered ? 1 : 0)
                    .allowsHitTesting(isHovered)
                    .accessibilityHidden(!isHovered)
                }
                .frame(maxWidth: .infinity, minHeight: 22, maxHeight: 22)
                .padding(6)
            }
            .frame(height: stageHeight)
            .frame(maxWidth: .infinity)

            // Fixed-height text slot so 1-line, 2-line, and subtitle cards all match to the exact pixel
            VStack(alignment: .leading, spacing: 2.5) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(hasSubtitle ? 1 : 2)
                    .multilineTextAlignment(.leading)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Spacer(minLength: 0)
            }
            .frame(height: textAreaHeight, alignment: .topLeading)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(.horizontal, 2)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .curioGroupedCard(cornerRadius: cardRadius, isSelected: isSelected)
        .geometryGroup()
        .contentShape(RoundedRectangle(cornerRadius: cardRadius, style: .continuous))
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture {
            onTap()
        }
        .contextMenu {
            menuContent()
        }
    }

    @ViewBuilder
    private func paddedCoverPreview(_ cover: MediaReference) -> some View {
        if let nsImage = VaultThumbnailImage.cachedOrLoadedNSImage(
            mediaRef: cover,
            vault: vault,
            preferOriginal: false
        ) {
            Image(nsImage: nsImage)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .padding(.vertical, 12)
                .padding(.horizontal, 14)
        } else {
            Image(systemName: "photo")
                .font(.system(size: 18))
                .foregroundStyle(.tertiary)
        }
    }
}

// MARK: - Isolated Modal Sheet Presenter Host

private struct WorkspaceModalSheetsHost: View {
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
            .sheet(isPresented: $store.showNewViewSheet) {
                NewViewBuilderSheet(store: store)
            }
            .sheet(isPresented: $store.showExplorerSheet) {
                CollectionExplorerSheet(store: store)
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
            .sheet(isPresented: $store.showProPaywallSheet) {
                CurioProPaywallSheet(
                    proStore: store.proStore,
                    activeCollectionName: store.activeCollection?.name,
                    activeCollectionDocCount: store.activeCollection.map { store.totalDocumentCount(in: $0.id) },
                    onOpenActivationKeySettings: {
                        store.openSettingsModal(subpage: "activationKey")
                    }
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
