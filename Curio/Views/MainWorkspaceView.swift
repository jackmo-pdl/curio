import AppKit
import CurioCore
import SwiftUI
import UniformTypeIdentifiers

public struct MainWorkspaceView: View {
    @Bindable var store: WorkspaceStore
    @State private var isSidebarVisible: Bool = true
    @State private var listColumnWidth: CGFloat = 356
    @State private var workspaceTotalWidth: CGFloat = 1180
    @State private var dragStartWidth: CGFloat?
    @State private var isHoveringResizeHandle: Bool = false
    @State private var isPinnedSectionExpanded: Bool = true
    @State private var expandedParentIDs: Set<UUID> = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.controlActiveState) private var controlActiveState

    public init(store: WorkspaceStore, initialExpandedParentIDs: Set<UUID> = []) {
        self.store = store
        self._expandedParentIDs = State(initialValue: initialExpandedParentIDs)
    }

    private var effectiveListColumnWidth: CGFloat {
        let sidebarOccupied = isSidebarVisible ? CurioTopBarMetrics.sidebarWidth : 0
        let availableForList = workspaceTotalWidth - sidebarOccupied - 372
        let dynamicUpperBound = max(268, min(520, availableForList))
        return min(dynamicUpperBound, max(268, listColumnWidth))
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            // Unified content-layer workspace canvas across all columns
            CurioColumnBackground()

            HStack(spacing: 0) {
                // COLUMN 1: Full-Height Translucent Sidebar (Flush with window edges — clean traffic-light space!)
                if isSidebarVisible {
                    sidebarColumn
                        .frame(width: CurioTopBarMetrics.sidebarWidth)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }

                // COLUMN 2: Collection Document List (scrolls beneath unified 46pt top bar)
                documentListColumn
                    .frame(width: store.isInspectorVisible ? effectiveListColumnWidth : nil)
                    .frame(maxWidth: store.isInspectorVisible ? nil : .infinity, maxHeight: .infinity)

                // Interactive Resize Divider + COLUMN 3: Document Detail
                if store.isInspectorVisible {
                    columnResizeHandle

                    DocumentDetailColumnView(store: store)
                        .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .coordinateSpace(.named("curioWorkspaceSplit"))
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { newWidth in
                if abs(workspaceTotalWidth - newWidth) > 0.5 {
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        workspaceTotalWidth = newWidth
                    }
                }
            }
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
        .onAppear {
            store.applyWindowScreenCaptureProtection()
        }
        // Native Liquid Glass Modal Sheets
        .sheet(isPresented: $store.showNewCollectionSheet) {
            NewCollectionSheet(store: store, editingCollection: nil)
        }
        .sheet(item: $store.editingCollection) { colToEdit in
            NewCollectionSheet(store: store, editingCollection: colToEdit)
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

    // MARK: - Shared Fixed-Coordinate Window Controls (`[Sidebar]` + `[Settings]` at `x = 78pt, height = 46pt`)

    /// Pinned at `(x = 78pt, centerY = 23pt)` whether the sidebar is open or closed, and regardless of what page is open!
    private var windowLeadingControlCluster: some View {
        CurioGlassCluster(spacing: 4) {
            Button {
                CurioFocusHelper.resignActiveTextInput()
                CurioMotion.perform(reduceMotion: reduceMotion) {
                    isSidebarVisible.toggle()
                }
            } label: {
                Image(systemName: "sidebar.left")
                    .font(.system(size: 13.5, weight: .medium))
                    .frame(width: 24, height: 22)
            }
            .curioGlassButton(shape: .circle)
            .help(isSidebarVisible ? "Hide Sidebar" : "Show Sidebar")
            .accessibilityLabel(isSidebarVisible ? "Hide Sidebar" : "Show Sidebar")

            Button {
                CurioFocusHelper.resignActiveTextInput()
                store.settingsInitialSubpage = nil
                store.showAppSettingsSheet = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13.5, weight: .medium))
                    .frame(width: 24, height: 22)
            }
            .curioGlassButton(shape: .circle)
            .help("Settings (⌘,)")
            .accessibilityLabel("Settings")
        }
    }

    private var newCollectionHeaderButton: some View {
        CurioGlassCluster(spacing: 4) {
            Button {
                CurioFocusHelper.resignActiveTextInput()
                store.newCollectionDefaultParentID = nil
                store.showNewCollectionSheet = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 13.5, weight: .medium))
                    .frame(width: 24, height: 22)
            }
            .curioGlassButton(shape: .circle)
            .help("New Collection (⇧⌘N)")
            .accessibilityLabel("New Collection")
        }
    }

    // MARK: - Interactive Column Resize Divider

    private var columnResizeHandle: some View {
        ZStack {
            Rectangle()
                .fill(
                    isHoveringResizeHandle || dragStartWidth != nil
                        ? Color.accentColor.opacity(0.45)
                        : Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.07)
                )
                .frame(width: isHoveringResizeHandle || dragStartWidth != nil ? 2 : 1)
            Color.clear
                .frame(width: 8)
                .contentShape(Rectangle())
        }
        .ignoresSafeArea()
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
                    let start = dragStartWidth ?? effectiveListColumnWidth
                    if dragStartWidth == nil {
                        dragStartWidth = start
                    }
                    let sidebarOccupied = isSidebarVisible ? CurioTopBarMetrics.sidebarWidth : 0
                    let dynamicUpper = max(268, min(520, workspaceTotalWidth - sidebarOccupied - 372))
                    let clamped = min(dynamicUpper, max(268, (start + value.translation.width).rounded(.toNearestOrEven)))
                    if abs(listColumnWidth - clamped) >= 0.5 {
                        var tx = Transaction()
                        tx.disablesAnimations = true
                        withTransaction(tx) {
                            listColumnWidth = clamped
                        }
                    }
                }
                .onEnded { _ in
                    dragStartWidth = nil
                }
        )
    }

    // MARK: - COLUMN 1: Edge-to-Edge Full-Height Sidebar (Apple Notes Unified Top Bar Pattern)

    private var sidebarColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                let pinnedDocs = store.allPinnedDocuments
                if !pinnedDocs.isEmpty || store.showingFavoritesOnly {
                    sidebarPinnedSection(pinnedDocs: pinnedDocs)
                }

                VStack(alignment: .leading, spacing: 4) {
                    CurioSectionHeader("Collections", horizontalInset: 10)

                    ForEach(store.rootCollections) { rootCol in
                        SidebarCollectionBranchView(
                            store: store,
                            col: rootCol,
                            depth: 0,
                            expandedParentIDs: $expandedParentIDs
                        )
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
        .curioFluidScroll {
            // Unified 46pt Top Bar: 78pt traffic-light clearance -> `[Sidebar, Settings]` -> `[+]`
            HStack(spacing: 6) {
                windowLeadingControlCluster
                Spacer(minLength: 4)
                newCollectionHeaderButton
            }
            .padding(.leading, CurioTopBarMetrics.trafficLightsClearanceWidth)
            .padding(.trailing, 12)
            .frame(height: CurioTopBarMetrics.height)
        }
        .frame(maxHeight: .infinity)
        .curioFloatingSidebar()
    }

    private func sidebarPinnedSection(pinnedDocs: [DocumentRecord]) -> some View {
        let previewLimit = 6
        let inlinePins = Array(pinnedDocs.prefix(previewLimit))

        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                CurioSectionHeader("Pinned", horizontalInset: 10)
                Spacer()
                if !pinnedDocs.isEmpty {
                    Button {
                        CurioMotion.perform(reduceMotion: reduceMotion) {
                            isPinnedSectionExpanded.toggle()
                        }
                    } label: {
                        Image(systemName: isPinnedSectionExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .frame(width: 18, height: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .help(isPinnedSectionExpanded ? "Hide Pinned Preview" : "Show Pinned Preview")
                    .accessibilityLabel(isPinnedSectionExpanded ? "Collapse Pinned Preview" : "Expand Pinned Preview")
                }
            }
            .padding(.horizontal, 6)

            sidebarPinnedRow(count: pinnedDocs.count)

            if isPinnedSectionExpanded && !inlinePins.isEmpty {
                VStack(alignment: .leading, spacing: 1.5) {
                    ForEach(inlinePins) { doc in
                        sidebarInlinePinnedItemRow(doc)
                    }

                    if pinnedDocs.count > previewLimit {
                        Button {
                            CurioFocusHelper.resignActiveTextInput()
                            store.openPinnedPage()
                        } label: {
                            HStack(spacing: 6) {
                                Text("See All Pinned (\(pinnedDocs.count))")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Spacer()
                            }
                            .padding(.leading, 31)
                            .padding(.trailing, 10)
                            .padding(.vertical, 5)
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

    private func sidebarPinnedRow(count: Int) -> some View {
        let isSelected = store.showingFavoritesOnly
        let isKeyWindow = (controlActiveState != .inactive)

        let rowFill: Color = {
            guard isSelected else { return .clear }
            return isKeyWindow ? Color.accentColor : Color.primary.opacity(0.12)
        }()
        let activeFg: Color = (isSelected && isKeyWindow) ? .white : .primary

        return Button {
            CurioFocusHelper.resignActiveTextInput()
            store.openPinnedPage()
        } label: {
            HStack(spacing: 9) {
                Image(systemName: "pin.fill")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle((isSelected && isKeyWindow) ? .white : Color.accentColor)
                    .frame(width: 18)

                Text("All Pinned")
                    .font(.system(size: 13.5, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(activeFg)
                    .lineLimit(1)

                Spacer()

                Text("\(count)")
                    .font(.system(size: 12.5, weight: .regular))
                    .foregroundStyle((isSelected && isKeyWindow) ? .white.opacity(0.9) : .secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(rowFill)
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityLabel("Pinned Documents, \(count) items")
    }

    private func sidebarInlinePinnedItemRow(_ doc: DocumentRecord) -> some View {
        let docCol = store.collections.first(where: { $0.id == doc.collectionID })
        let fields = store.fieldsByCollection[doc.collectionID] ?? []
        let title = doc.primaryTitle(fields: fields)
        let accent = Color(hex: docCol?.accentHex ?? "#007AFF")
        let isActiveDoc = store.selectedDocumentIDs.contains(doc.id) && store.selectedDocumentIDs.count == 1

        return Button {
            CurioFocusHelper.resignActiveTextInput()
            if store.showingFavoritesOnly {
                store.openPinnedPage(selectingDocumentID: doc.id)
            } else {
                store.navigateToDocument(id: doc.id)
            }
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(accent)
                    .frame(width: 6.5, height: 6.5)
                    .padding(.leading, 5)

                Text(title)
                    .font(.system(size: 12.5, weight: isActiveDoc ? .semibold : .regular))
                    .foregroundStyle(isActiveDoc ? Color.primary : Color.primary.opacity(0.86))
                    .lineLimit(1)

                Spacer(minLength: 4)
            }
            .padding(.leading, 12)
            .padding(.trailing, 10)
            .padding(.vertical, 5.5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isActiveDoc ? Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.065) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .help(docCol != nil ? "\(title) — \(docCol!.name)" : title)
        .contextMenu {
            if let docCol {
                Button {
                    store.selectCollection(docCol.id, selectingDocumentID: doc.id)
                } label: {
                    Label("Open in \(docCol.name)", systemImage: docCol.iconName)
                }
            }
            Button {
                store.openPinnedPage(selectingDocumentID: doc.id)
            } label: {
                Label("Show in Pinned", systemImage: "pin")
            }
            Button {
                store.beginEditDocumentSheet(for: doc.id)
            } label: {
                Label("Edit…", systemImage: "square.and.pencil")
            }
            Divider()
            Button {
                store.toggleFavorite(docID: doc.id)
            } label: {
                Label("Unpin", systemImage: "pin.slash")
            }
        }
    }

    // MARK: - COLUMN 2: Document List Column (Unified 46pt Top Bar + Soft Scroll Edge)

    private var documentListColumn: some View {
        let activeCol = store.activeCollection

        return Group {
            if !store.showingFavoritesOnly,
               let col = activeCol,
               !store.isCollectionUnlocked(col) {
                VStack(spacing: 0) {
                    columnTwoFloatingTopInset
                    lockedCollectionView(col)
                }
            } else {
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            if let col = activeCol,
                               !store.showingFavoritesOnly,
                               shouldShowSummary(for: col),
                               !col.summaryPinnedToBottom {
                                summarySectionView(for: col)
                            }

                            documentCardsListBody
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 6)
                        .padding(.bottom, 22)
                    }
                    .background {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture {
                                CurioFocusHelper.resignActiveTextInput()
                                if !store.isMultiSelectMode && !store.selectedDocumentIDs.isEmpty {
                                    store.closeActiveDocument()
                                }
                            }
                    }
                    .curioFluidScroll {
                        columnTwoFloatingTopInset
                    }

                    if let col = activeCol,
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
        }
    }

    // MARK: - Column 2 Floating Top Inset (Unified 46pt Top Bar + Click-to-Focus Scoped Search)

    private var columnTwoFloatingTopInset: some View {
        let searchPrompt: String = {
            if store.showingFavoritesOnly { return "Search Pinned" }
            if let col = store.activeCollection { return "Search \(col.name)" }
            return "Filter"
        }()

        return VStack(spacing: 0) {
            columnTwoHeaderBar

            // Scoped Filter Search Field (Click-to-Focus ONLY — never auto-blinks cursor on page switch!)
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.tertiary)

                ClickToFocusSearchField(
                    placeholder: searchPrompt,
                    text: $store.searchQuery,
                    focusTrigger: store.focusCollectionSearchTrigger
                )
                .frame(height: 19)
                .accessibilityLabel(searchPrompt)

                if !store.searchQuery.isEmpty {
                    Button {
                        store.searchQuery = ""
                        CurioFocusHelper.resignActiveTextInput()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6.5)
            .curioLiquidGlass(cornerRadius: 10, interactive: true)
            .padding(.horizontal, 14)
            .padding(.top, 2)
            .padding(.bottom, 8)

            activeContextSubbar
        }
    }

    // MARK: - Column 2 Unified 46pt Header Bar (Pure Single-Row HStack — Zero Overlap Possible!)

    private var columnTwoHeaderBar: some View {
        let title: String = {
            if store.showingFavoritesOnly { return "Pinned" }
            if let vid = store.selectedSavedViewID,
               let view = store.savedViews.first(where: { $0.id == vid }) {
                return view.name
            }
            return store.activeCollection?.name ?? "Curio"
        }()

        let itemCount = store.visibleDocuments.count
        let subtitleCount = "\(itemCount) \(itemCount == 1 ? "document" : "documents")"

        return HStack(spacing: 8) {
            if !isSidebarVisible {
                // Exact same `(x = 78pt, centerY = 23pt)` coordinate as when the sidebar is open!
                windowLeadingControlCluster
                newCollectionHeaderButton
            }

            if store.canNavigateBack {
                CurioGlassCluster(spacing: 4) {
                    Button {
                        CurioFocusHelper.resignActiveTextInput()
                        store.navigateBack()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 12.5, weight: .semibold))
                            .frame(width: 24, height: 22)
                    }
                    .curioGlassButton(shape: .circle)
                    .help("Back (⌘[)")
                    .accessibilityLabel("Navigate Back")
                }
            }

            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(subtitleCount)
                    .font(.system(size: 10.5, weight: .regular))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            if !store.showingFavoritesOnly, let col = store.activeCollection {
                CurioGlassCluster(spacing: 5) {
                    collectionMenuButton(for: col)

                    Button {
                        CurioFocusHelper.resignActiveTextInput()
                        store.beginNewDocumentSheet(in: col.id)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 13.5, weight: .medium))
                            .frame(width: 24, height: 22)
                    }
                    .curioGlassButton(shape: .circle)
                    .help("New Document (⌘N)")
                    .accessibilityLabel("New Document")
                }
            }

            // Keep Global Search pinned in the top-right corner even when Column 3 is hidden (`⌥⌘I`)!
            if !store.isInspectorVisible {
                CurioGlobalSearchPill(store: store)
            }
        }
        .padding(.leading, isSidebarVisible ? 14 : CurioTopBarMetrics.trafficLightsClearanceWidth)
        .padding(.trailing, store.isInspectorVisible ? 14 : 16)
        .frame(height: CurioTopBarMetrics.height)
    }

    // MARK: - Column 2 `⋯` Collection Menu (Collections Database Menu + Spreadsheets + Charts + Shortcuts)

    private func collectionMenuButton(for col: CollectionSchema) -> some View {
        let fields = store.fieldsByCollection[col.id] ?? []
        let colViews = store.savedViews.filter { $0.collectionID == col.id }

        return Menu {
            // 1. Select / Sort by / Indexes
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

            // 2. Fields / Lists / Summary
            Button {
                store.openFieldsInEditMode = false
                store.showSchemaDesignerSheet = true
            } label: {
                Label("Fields…", systemImage: "list.bullet")
            }

            Button {
                store.showListsManagerSheet = true
            } label: {
                Label("Lists…", systemImage: "list.bullet.rectangle")
            }

            Button {
                store.showSummaryConfigSheet = true
            } label: {
                Label("Summary…", systemImage: "equal.circle")
            }

            Divider()

            // 3. New view / Views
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

            Divider()

            // 4. Explorer / Charts / Spreadsheets / Export
            Button {
                if store.activeLayout == .charts {
                    store.activeLayout = .table
                }
                store.showExplorerSheet = true
            } label: {
                Label("Explorer", systemImage: "binoculars")
            }

            Button {
                store.activeLayout = .charts
                store.showExplorerSheet = true
            } label: {
                Label("Charts", systemImage: "chart.bar.xaxis")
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
                Label("Export", systemImage: "square.and.arrow.up")
            }

            Divider()

            // 5. Edit >
            Menu {
                Button("Edit Collection…") {
                    store.editingCollection = col
                }
                Button("New Sub-collection…") {
                    store.newCollectionDefaultParentID = col.id
                    store.showNewCollectionSheet = true
                }
                Button("Auto-Fill…") {
                    store.commandPaletteInitialTab = 1
                    store.showCommandPaletteSheet = true
                }
                Button("Shortcuts…") {
                    store.openSettingsModal(subpage: "shortcuts")
                }
                Divider()
                if col.isLocked && store.isCollectionUnlocked(col) {
                    Button("Lock") {
                        store.lockCollectionSession(col.id)
                    }
                }
                Button("Delete Collection", role: .destructive) {
                    store.deleteCollection(col.id)
                }
            } label: {
                Label("Edit", systemImage: "square.and.pencil")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13.5, weight: .medium))
                .frame(width: 24, height: 22)
        }
        .curioGlassButton(shape: .circle)
        .menuIndicator(.hidden)
        .help("Collection Actions")
        .accessibilityLabel("Collection Actions")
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
                        HStack {
                            Text(entry.title)
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(.primary)
                            Spacer()
                            Text(store.evaluateSummaryEntry(entry, in: col))
                                .font(.system(size: 13.5, weight: .regular))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)

                        if idx < col.summaryEntries.count - 1 {
                            Divider().padding(.leading, 14)
                        }
                    }
                }
                .curioGroupedCard(cornerRadius: CurioConcentricMetrics.listCardRadius)

                HStack(spacing: 14) {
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
                            }
                            .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                        .accessibilityLabel("Explore Charts for \(col.name)")
                    }

                    Spacer()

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

    // MARK: - Column 2 Document Cards Body

    @ViewBuilder
    private var documentCardsListBody: some View {
        let docs = store.visibleDocuments

        if docs.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "doc.text")
                    .font(.system(size: 28, weight: .regular))
                    .foregroundStyle(.tertiary)
                Text(store.searchQuery.isEmpty ? "No documents" : "No matching documents")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
                if store.searchQuery.isEmpty, !store.showingFavoritesOnly, let col = store.activeCollection {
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
                    documentCardRow(doc)
                }
            }
        }
    }

    // MARK: - Individual Document Card Row

    private func documentCardRow(_ doc: DocumentRecord) -> some View {
        let fields = store.fieldsByCollection[doc.collectionID] ?? []
        let isSelected = store.selectedDocumentIDs.contains(doc.id)
        let title = doc.primaryTitle(fields: fields)
        let coverMedia = doc.coverMedia(fields: fields)
        let detailFields = fields.filter {
            !$0.isPrimaryTitle && $0.showInTable && $0.kind != .image && $0.kind != .secret
        }
        let thumbRadius = CurioConcentricMetrics.innerRadius(
            outer: CurioConcentricMetrics.listCardRadius,
            padding: 11,
            minimum: 8
        )

        return HStack(alignment: .center, spacing: 12) {
            if store.isMultiSelectMode {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16))
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
            }

            if let coverMedia {
                VaultThumbnailImage(mediaRef: coverMedia, vault: store.mediaVault)
                    .frame(width: 42, height: 42)
                    .clipShape(RoundedRectangle(cornerRadius: thumbRadius, style: .continuous))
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
                            .foregroundStyle(.secondary)
                    }
                }

                ForEach(detailFields.prefix(3)) { df in
                    let formatted = store.displayString(for: df, on: doc)
                    if !(df.configuration.hideIfEmptyInList && formatted.isEmpty) && !formatted.isEmpty {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            if df.configuration.showCaptionInList {
                                Text(df.name)
                                    .font(.system(size: 12.5, weight: .regular))
                                    .foregroundStyle(.primary.opacity(0.84))
                            }
                            Text(formatted)
                                .font(.system(size: 12.5, weight: .regular))
                                .foregroundStyle(.secondary)
                                .lineLimit(df.configuration.multipleLinesInList ? 3 : 1)
                        }
                    }
                }

                if store.showingFavoritesOnly,
                   let docCol = store.collections.first(where: { $0.id == doc.collectionID }) {
                    Text(docCol.name)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Color(hex: docCol.accentHex))
                }
            }

            Spacer(minLength: 4)

            Menu {
                Button {
                    store.beginEditDocumentSheet(for: doc.id)
                } label: {
                    Label("Edit…", systemImage: "square.and.pencil")
                }

                Button {
                    store.toggleFavorite(docID: doc.id)
                } label: {
                    Label(doc.isFavorite ? "Unpin" : "Pin", systemImage: doc.isFavorite ? "pin.slash" : "pin")
                }

                Button {
                    _ = store.duplicateDocument(docID: doc.id)
                } label: {
                    Label("Duplicate", systemImage: "plus.square.on.square")
                }

                Button {
                    let urlStr = "curio://document?id=\(doc.shortID)"
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(urlStr, forType: .string)
                } label: {
                    Label("Copy Link", systemImage: "link")
                }

                Divider()

                Button(role: .destructive) {
                    store.deleteDocuments(ids: [doc.id])
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Actions for \(title)")
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .curioGroupedCard(
            cornerRadius: CurioConcentricMetrics.listCardRadius,
            isSelected: isSelected,
            accentColor: .accentColor
        )
        .contentShape(RoundedRectangle(cornerRadius: CurioConcentricMetrics.listCardRadius, style: .continuous))
        .onTapGesture(count: 2) {
            CurioFocusHelper.resignActiveTextInput()
            store.selectedDocumentIDs = [doc.id]
            store.isInspectorVisible = true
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
            } else if store.selectedDocumentIDs == [doc.id] && store.isInspectorVisible {
                store.closeActiveDocument()
            } else {
                store.selectedDocumentIDs = [doc.id]
                store.isInspectorVisible = true
            }
        }
    }

    // MARK: - Locked Collection Gate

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

private struct SidebarCollectionBranchView: View {
    @Bindable var store: WorkspaceStore
    let col: CollectionSchema
    let depth: Int
    @Binding var expandedParentIDs: Set<UUID>
    @Environment(\.controlActiveState) private var controlActiveState

    var body: some View {
        let children = store.childCollections(of: col.id)
        let isSelected = !store.showingFavoritesOnly && store.selectedCollectionID == col.id
        let isExpanded = expandedParentIDs.contains(col.id) || children.contains(where: { $0.id == store.selectedCollectionID })
        let isKeyWindow = (controlActiveState != .inactive)

        let rowFill: Color = {
            guard isSelected else { return .clear }
            return isKeyWindow ? Color.accentColor : Color.primary.opacity(0.12)
        }()
        let activeTextFg: Color = (isSelected && isKeyWindow) ? .white : .primary

        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                if depth > 0 {
                    Spacer().frame(width: CGFloat(depth) * 14)
                }

                if !children.isEmpty {
                    Button {
                        if expandedParentIDs.contains(col.id) {
                            expandedParentIDs.remove(col.id)
                        } else {
                            expandedParentIDs.insert(col.id)
                        }
                    } label: {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle((isSelected && isKeyWindow) ? .white.opacity(0.85) : .secondary)
                            .frame(width: 14, height: 20)
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .accessibilityLabel(isExpanded ? "Collapse \(col.name)" : "Expand \(col.name)")
                }

                Button {
                    CurioFocusHelper.resignActiveTextInput()
                    if !children.isEmpty {
                        expandedParentIDs.insert(col.id)
                    }
                    store.selectCollection(col.id)
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: col.iconName)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle((isSelected && isKeyWindow) ? .white : Color(hex: col.accentHex))
                            .frame(width: 18)

                        Text(col.name)
                            .font(.system(size: 13.5, weight: isSelected ? .medium : .regular))
                            .foregroundStyle(activeTextFg)
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        if col.isLocked && !store.isCollectionUnlocked(col) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 11))
                                .foregroundStyle((isSelected && isKeyWindow) ? .white.opacity(0.9) : .secondary)
                        } else {
                            Text("\(store.totalDocumentCount(in: col.id))")
                                .font(.system(size: 12.5, weight: .regular))
                                .foregroundStyle((isSelected && isKeyWindow) ? .white.opacity(0.9) : .secondary)
                        }
                    }
                    .padding(.vertical, 7)
                    .padding(.trailing, 10)
                    .padding(.leading, children.isEmpty ? 10 : 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(rowFill)
            )
            .contextMenu {
                Button("Edit Collection…") {
                    store.editingCollection = col
                }
                Button("Fields…") {
                    store.selectCollection(col.id)
                    store.openFieldsInEditMode = false
                    store.showSchemaDesignerSheet = true
                }
                Button("Charts…") {
                    store.selectCollection(col.id)
                    store.activeLayout = .charts
                    store.showExplorerSheet = true
                }
                Button("Copy Table") {
                    store.selectCollection(col.id)
                    store.copyActiveCollectionAsTSVToClipboard()
                }
                Button("New Sub-collection…") {
                    store.newCollectionDefaultParentID = col.id
                    store.showNewCollectionSheet = true
                }
                Divider()
                if col.isLocked {
                    if store.isCollectionUnlocked(col) {
                        Button("Lock") {
                            store.lockCollectionSession(col.id)
                        }
                    } else {
                        Button("Unlock…") {
                            Task { await store.unlockCollectionWithBiometrics(col) }
                        }
                    }
                }
                Button("Delete Collection", role: .destructive) {
                    store.deleteCollection(col.id)
                }
            }

            if !children.isEmpty && isExpanded {
                ForEach(children) { child in
                    SidebarCollectionBranchView(
                        store: store,
                        col: child,
                        depth: depth + 1,
                        expandedParentIDs: $expandedParentIDs
                    )
                }
            }
        }
    }
}
