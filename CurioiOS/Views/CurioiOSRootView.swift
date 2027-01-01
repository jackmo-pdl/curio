import CurioCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

public struct CurioiOSRootView: View {
    @Bindable var store: MobileWorkspaceStore
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var passphraseInput: String = ""
    @State private var passphraseError: Bool = false

    public init(store: MobileWorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        ZStack {
            ZStack(alignment: .bottom) {
                if horizontalSizeClass == .regular {
                    PadWorkspaceRootView(store: store)
                } else {
                    compactPhoneTabView
                }

                MobileRootToastOverlay(
                    store: store,
                    bottomPadding: horizontalSizeClass == .regular ? CurioSpacing.xl : 72
                )
            }
            .allowsHitTesting(!store.isAppLocked)

            MobileRootGlassNoticeOverlay(store: store)
                .zIndex(10)

            if store.isAppLocked {
                MobileAppLockOverlayView(store: store)
                    .transition(.opacity)
                    .zIndex(100)
            } else if !store.isSceneActive && CurioPrivacyPolicy.shared.blurWhenInactive {
                MobileInactivePrivacyBlurShieldView()
                    .zIndex(20)
            }
        }
        .background(
            MobileTopLevelPrivacyShieldWindowHost(
                store: store,
                isShieldActive: store.isAppLocked || (!store.isSceneActive && CurioPrivacyPolicy.shared.blurWhenInactive)
            )
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
        )

        .onAppear {
            store.updateHorizontalSizeClass(isCompact: horizontalSizeClass != .regular)
        }
        .onChange(of: horizontalSizeClass) { _, newClass in
            store.updateHorizontalSizeClass(isCompact: newClass != .regular)
        }
        .curioMobileOnboardingHost(store: store)
        .sheet(isPresented: $store.showProPaywallSheet) {
            MobileProPaywallSheet(
                proStore: store.proStore,
                activeCollectionName: store.activeCollection?.name,
                activeCollectionDocCount: store.activeCollection.map { store.documents(in: $0.id).count }
            )
        }
        .sheet(isPresented: $store.showSyncHubSheet) {
            MobileSyncHubView(store: store) {
                store.showSyncHubSheet = false
            }
        }
        .sheet(isPresented: $store.showSettingsSheet) {
            MobileSettingsView(store: store) {
                store.showSettingsSheet = false
            }
        }
        .sheet(item: $store.pendingURLDraftDocument) { draftDoc in
            MobileDocumentEditorSheet(
                store: store,
                collectionID: draftDoc.collectionID,
                initialNewDraft: draftDoc
            )
        }
        .sheet(item: $store.pendingQuickNewDocRequest) { req in
            MobileDocumentEditorSheet(
                store: store,
                collectionID: req.collectionID,
                prefillCatalogQuery: req.prefillCatalogQuery
            )
        }
        .fullScreenCover(isPresented: $store.showGlobalBarcodeScannerSheet) {
            MobileBarcodeStudioSheet(
                store: store,
                request: MobileBarcodeStudioRequest(
                    initialTab: .scan,
                    preferredCollectionID: store.pendingBarcodeTargetCollectionID
                )
            )
        }
        .fullScreenCover(item: $store.barcodeStudioRequest) { req in
            MobileBarcodeStudioSheet(store: store, request: req)
        }
        .alert("Unlock Protected Collection", isPresented: $store.showPassphraseUnlockSheet) {
            SecureField("Passphrase or 28-character Key", text: $passphraseInput)
            Button("Cancel", role: .cancel) {
                passphraseInput = ""
                store.pendingUnlockCollectionID = nil
            }
            Button("Unlock") {
                let ok = store.completePassphraseUnlock(passphraseInput)
                passphraseInput = ""
                if !ok { passphraseError = true }
            }
        } message: {
            Text("Enter your Passphrase or 28-character Decryption Key.")
        }
        .alert("Incorrect Passphrase", isPresented: $passphraseError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Could not unlock with that passphrase or key.")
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

    @ViewBuilder
    private var compactPhoneTabView: some View {
        let searchTabRole: TabRole = {
            if #available(iOS 27.0, *) { return .prominent }
            return .search
        }()
        let baseTabs = TabView(selection: $store.selectedTab) {
            Tab(value: CurioMobileTab.home) {
                MobileCollectionsRootView(store: store)
                    .curioSmoothTabCrossfade(tabValue: CurioMobileTab.home, selectedTab: store.selectedTab)
            } label: {
                Label("Home", systemImage: "house")
                    .environment(\.symbolVariants, .none)
            }

            Tab(value: CurioMobileTab.collections) {
                MobileCollectionsDatabaseTabView(store: store)
                    .curioSmoothTabCrossfade(tabValue: CurioMobileTab.collections, selectedTab: store.selectedTab)
            } label: {
                Label("Collections", systemImage: "folder")
                    .environment(\.symbolVariants, .none)
            }

            Tab(value: CurioMobileTab.notes) {
                MobileNotesTabView(store: store)
                    .curioSmoothTabCrossfade(tabValue: CurioMobileTab.notes, selectedTab: store.selectedTab)
            } label: {
                Label("Notes", systemImage: "note.text")
                    .environment(\.symbolVariants, .none)
            }

            Tab(value: CurioMobileTab.barcodes) {
                MobileBarcodesTabView(store: store)
                    .curioSmoothTabCrossfade(tabValue: CurioMobileTab.barcodes, selectedTab: store.selectedTab)
            } label: {
                Label("Barcodes", systemImage: "barcode")
                    .environment(\.symbolVariants, .none)
            }

            Tab(value: CurioMobileTab.search, role: searchTabRole) {
                MobileSearchTabView(store: store)
                    .curioSmoothTabCrossfade(tabValue: CurioMobileTab.search, selectedTab: store.selectedTab)
            } label: {
                Label("Search", systemImage: "magnifyingglass")
                    .environment(\.symbolVariants, .none)
            }
        }

        if #available(iOS 26.0, *), !dynamicTypeSize.isAccessibilitySize {
            baseTabs.tabBarMinimizeBehavior(.onScrollDown)
        } else {
            baseTabs
        }
    }
}

// MARK: - Unified iPad Split View Workspace (Sidebar + Content + Detail Across Collections, Pinned, Sync & Settings)

struct PadWorkspaceRootView: View {
    @Bindable var store: MobileWorkspaceStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var splitViewVisibility: NavigationSplitViewVisibility = .all
    @State private var workspaceWidth: CGFloat = 1180
    @State private var globalSearchText: String = ""
    @State private var selectedSyncPane: PadSyncDetailDestination = .overview
    @State private var selectedSettingsCategory: PadSettingsCategory = .spreadsheets
    @State private var isPinnedSectionExpanded: Bool = true
    @State private var isCollectionsSectionExpanded: Bool = true

    @State private var showNewCollectionSheet: Bool = false
    @State private var showNewNotebookSheet: Bool = false
    @State private var newSubcollectionParentID: UUID?
    @State private var editingCollection: CollectionSchema?
    @State private var newDocTargetCollection: IdentifiedCollectionSheetTarget?
    @State private var fieldsTargetCollection: IdentifiedCollectionSheetTarget?
    @State private var editingDoc: DocumentRecord?
    @State private var quickRecipeDoc: DocumentRecord?
    @State private var sharePayload: MobileSharePayload?

    var body: some View {
        let isPadWideCanvasMode = (store.selectedTab == 0)
            && (store.showingPadWorkspaceHome || store.inlineMode(for: store.selectedCollectionID) != .list)

        Group {
            if isPadWideCanvasMode {
                NavigationSplitView(columnVisibility: $splitViewVisibility) {
                    padSidebarColumn
                        .navigationTitle("Curio")
                        .navigationBarTitleDisplayMode(.large)
                        .curioMobileBrandNavigationTitle("Curio")
                        .navigationSplitViewColumnWidth(min: 248, ideal: 284, max: 324)
                } detail: {
                    NavigationStack(path: $store.homeNavPath) {
                        Group {
                            if store.showingPadWorkspaceHome {
                                PadWorkspaceHomeView(
                                    store: store,
                                    onNewCollection: {
                                        newSubcollectionParentID = nil
                                        showNewCollectionSheet = true
                                    },
                                    onNewDocumentInCollection: { colID in
                                        newDocTargetCollection = IdentifiedCollectionSheetTarget(id: colID)
                                    }
                                )
                            } else if let colID = store.selectedCollectionID,
                               let col = store.collections.first(where: { $0.id == colID }) {
                                MobileCollectionDetailScreen(
                                    store: store,
                                    collection: col,
                                    isSplitViewContentColumn: false
                                )
                            } else {
                                ContentUnavailableView("Select a Collection", systemImage: "folder")
                            }
                        }
                        .navigationDestination(for: MobileNavigationRoute.self) { route in
                            switch route {
                            case .collection(let colID):
                                if let col = store.collections.first(where: { $0.id == colID }) {
                                    MobileCollectionDetailScreen(
                                        store: store,
                                        collection: col,
                                        isSplitViewContentColumn: false
                                    )
                                }
                            case .document(let docID):
                                MobileDocumentDetailView(store: store, documentID: docID)
                            case .allPinned:
                                MobilePinnedTabView(store: store, wrapsInNavigationStack: false)
                            }
                        }
                    }
                }
            } else {
                NavigationSplitView(columnVisibility: $splitViewVisibility) {
                    padSidebarColumn
                        .navigationTitle("Curio")
                        .navigationBarTitleDisplayMode(.large)
                        .curioMobileBrandNavigationTitle("Curio")
                        .navigationSplitViewColumnWidth(min: 248, ideal: 284, max: 324)
                } content: {
                    Group {
                        switch store.selectedTab {
                        case 1:
                            PadPinnedContentColumnView(store: store)
                                .transition(.opacity)
                        case 2:
                            LinkedDevicesSyncView(
                                store: store,
                                navigationTitle: "Sync",
                                padSelection: $selectedSyncPane
                            )
                            .transition(.opacity)
                        case 3:
                            PadSettingsContentColumnView(
                                store: store,
                                selection: $selectedSettingsCategory
                            )
                            .transition(.opacity)
                        default:
                            if let colID = store.selectedCollectionID,
                               let col = store.collections.first(where: { $0.id == colID }) {
                                MobileCollectionDetailScreen(
                                    store: store,
                                    collection: col,
                                    isSplitViewContentColumn: true
                                )
                                .transition(.opacity)
                            } else {
                                ContentUnavailableView("Select a Collection", systemImage: "folder")
                                    .transition(.opacity)
                            }
                        }
                    }
                    .animation(
                        store.isOnboardingTutorialActive
                            ? nil
                            : (reduceMotion ? .easeOut(duration: 0.12) : CurioMobileAppleMotion.tabFadeAnimation),
                        value: store.selectedTab
                    )
                    .navigationSplitViewColumnWidth(min: 304, ideal: 364, max: 432)
                } detail: {
                    NavigationStack {
                        switch store.selectedTab {
                        case 2:
                            PadSyncDetailColumnView(store: store, selection: $selectedSyncPane)
                                .transition(.opacity)
                        case 3:
                            PadSettingsDetailColumnView(
                                store: store,
                                category: selectedSettingsCategory,
                                onSelectCategory: { selectedSettingsCategory = $0 }
                            )
                            .transition(.opacity)
                        default:
                            if let docID = store.selectedDocumentID,
                               let doc = store.documentsByID[docID],
                               let docCol = store.collections.first(where: { $0.id == doc.collectionID }),
                               store.isCollectionAccessible(docCol) {
                                MobileDocumentDetailView(
                                    store: store,
                                    documentID: docID,
                                    showsNewDocumentInToolbar: store.selectedTab != 0
                                )
                                .id(docID)
                                .transition(.opacity)
                            } else {
                                MobileCollectionOverviewInspectorView(
                                    store: store,
                                    onNewDocument: { col in
                                        if col.containerKind.isNoteContainer {
                                            _ = store.createAndOpenNewNote(in: col.id, isSplitView: true)
                                        } else {
                                            newDocTargetCollection = IdentifiedCollectionSheetTarget(id: col.id)
                                        }
                                    },
                                    onOpenFields: { col in fieldsTargetCollection = IdentifiedCollectionSheetTarget(id: col.id) },
                                    onEditCollection: { col in editingCollection = col }
                                )
                                .transition(.opacity)
                            }
                        }
                    }
                    .animation(
                        store.isOnboardingTutorialActive
                            ? nil
                            : (reduceMotion ? .easeOut(duration: 0.10) : CurioMobileAppleMotion.selectionSpring),
                        value: store.selectedDocumentID
                    )
                    .animation(
                        store.isOnboardingTutorialActive
                            ? nil
                            : (reduceMotion ? .easeOut(duration: 0.12) : CurioMobileAppleMotion.tabFadeAnimation),
                        value: store.selectedTab
                    )
                }
            }
        }
        .animation(
            reduceMotion ? .easeOut(duration: 0.12) : CurioMobileAppleMotion.tabFadeAnimation,
            value: isPadWideCanvasMode
        )
        .navigationSplitViewStyle(.balanced)
        .onChange(of: store.selectedCollectionID) { _, _ in
            store.collectionsNavPath.removeAll()
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            guard newWidth > 100, abs(newWidth - workspaceWidth) > 1 else { return }
        let wasWide = workspaceWidth >= 1080
            let isNowWide = newWidth >= 1080
            workspaceWidth = newWidth
            if isNowWide && (!wasWide || splitViewVisibility != .all) {
                splitViewVisibility = .all
            } else if !isNowWide && splitViewVisibility == .all {
                splitViewVisibility = .doubleColumn
            }
        }
        .onAppear {
            if workspaceWidth < 1080 {
                splitViewVisibility = .doubleColumn
            } else {
                splitViewVisibility = .all
            }
            if let q = store.pendingGlobalSearchQuery, store.selectedCollectionID == nil {
                globalSearchText = q
                store.isGlobalSearchPresented = true
                store.pendingGlobalSearchQuery = nil
            }
        }
        .onChange(of: store.pendingGlobalSearchQuery) { _, nextQuery in
            if let nextQuery, !nextQuery.isEmpty, store.selectedTab != 4 {
                globalSearchText = nextQuery
                store.isGlobalSearchPresented = true
                store.pendingGlobalSearchQuery = nil
            }
        }
        .sheet(isPresented: $showNewCollectionSheet) {
            MobileNewCollectionSheet(
                store: store,
                editingCollection: nil,
                initialParentID: newSubcollectionParentID
            )
        }
        .sheet(item: $editingCollection) { col in
            MobileNewCollectionSheet(store: store, editingCollection: col)
        }
        .sheet(isPresented: $showNewNotebookSheet) {
            MobileNotebookEditorSheet(store: store, existingNotebook: nil)
        }
        .sheet(item: $newDocTargetCollection) { target in
            MobileDocumentEditorSheet(store: store, collectionID: target.id)
        }
        .sheet(item: $fieldsTargetCollection) { target in
            MobileFieldsManagerSheet(store: store, collectionID: target.id)
        }
        .sheet(item: $editingDoc) { doc in
            MobileDocumentEditorSheet(store: store, collectionID: doc.collectionID, existingDocument: doc)
        }
        .sheet(item: $quickRecipeDoc) { doc in
            MobileQuickRecipesSheet(
                store: store,
                initialCollectionID: doc.collectionID,
                initialSourceDocumentID: doc.id
            )
        }
        .sheet(item: $sharePayload) { payload in
            MobileActivityShareSheet(payload: payload)
                .presentationDetents([.medium, .large])
        }
    }

    private var padSidebarColumn: some View {
        let _ = store.syncStatusRevision
        let trimmedQuery = globalSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let pinnedDocs = store.pinnedDocuments

        return List {
            if !trimmedQuery.isEmpty {
                PadSidebarGlobalSearchSectionsView(store: store, trimmedQuery: trimmedQuery)
            } else {
                // Section 0: Home
                Section {
                    let isHomeSelected = (store.selectedTab == 0 && store.showingPadWorkspaceHome)
                    Button {
                        CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                            store.openPadWorkspaceHome()
                        }
                    } label: {
                        HStack(spacing: 11) {
                            CurioMobileBadgeIcon(systemName: "house", colorHex: CurioSemanticAccentHex.catalog, size: 26)
                            Text("Home")
                                .font(.subheadline.weight(isHomeSelected ? .semibold : .regular))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Spacer(minLength: 6)
                            CurioAppleDisclosureChevron(isSelected: isHomeSelected)
                        }
                        .padding(.leading, 6)
                        .padding(.trailing, 4)
                        .padding(.vertical, 3.5)
                    }
                    .buttonStyle(CurioMobileInteractiveRowButtonStyle(cornerRadius: 11, showsHoverFill: !isHomeSelected))
                    .accessibilityIdentifier("Home")
                    .accessibilityLabel("Workspace Home")
                    .listRowBackground(padSidebarRowBackground(isSelected: isHomeSelected))
                }

                // Section 1: Pinned
                Section {
                    if isPinnedSectionExpanded {
                        let isAllPinnedSelected = (store.selectedTab == 1)
                        Button {
                            CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                                store.selectedTab = 1
                                if let currentDocID = store.selectedDocumentID,
                                   pinnedDocs.contains(where: { $0.id == currentDocID }) {
                                    // Keep current pinned document selected
                                } else {
                                    store.selectedDocumentID = pinnedDocs.first?.id
                                }
                            }
                        } label: {
                            HStack(spacing: 11) {
                                CurioMobileBadgeIcon(systemName: "pin.fill", colorHex: CurioSemanticAccentHex.pinned, size: 26)
                                Text("All Pinned")
                                    .font(.subheadline.weight(isAllPinnedSelected ? .semibold : .regular))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Spacer(minLength: 6)
                                if !pinnedDocs.isEmpty {
                                    Text("\(pinnedDocs.count)")
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }
                                CurioAppleDisclosureChevron(isSelected: isAllPinnedSelected)
                            }
                            .padding(.leading, 6)
                            .padding(.trailing, 4)
                            .padding(.vertical, 3.5)
                        }
                        .buttonStyle(CurioMobileInteractiveRowButtonStyle(cornerRadius: 11, showsHoverFill: !isAllPinnedSelected))
                        .accessibilityIdentifier("Pinned")
                        .accessibilityLabel("Pinned")
                        .listRowBackground(padSidebarRowBackground(isSelected: isAllPinnedSelected))

                        ForEach(pinnedDocs) { doc in
                            let isSelectedDoc = (!store.showingPadWorkspaceHome && store.selectedTab == 0 && store.selectedDocumentID == doc.id)
                            Button {
                                CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                                    store.showingPadWorkspaceHome = false
                                    store.selectedTab = 0
                                    store.selectedCollectionID = doc.collectionID
                                    store.selectedDocumentID = doc.id
                                }
                            } label: {
                                HStack(spacing: 11) {
                                    PadSidebarPinnedGlyph()
                                    Text(doc.primaryTitle(fields: store.fields(for: doc.collectionID)))
                                        .font(.subheadline.weight(isSelectedDoc ? .semibold : .regular))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Spacer(minLength: 4)
                                    CurioAppleDisclosureChevron(isSelected: isSelectedDoc)
                                }
                                .padding(.leading, 6)
                                .padding(.trailing, 4)
                                .padding(.vertical, 3.5)
                            }
                            .buttonStyle(CurioMobileInteractiveRowButtonStyle(cornerRadius: 11, showsHoverFill: !isSelectedDoc))
                            .listRowBackground(padSidebarRowBackground(isSelected: isSelectedDoc))
                            .contextMenu {
                                MobileDocumentContextMenuActions(
                                    store: store,
                                    document: doc,
                                    showsShowInCollection: true,
                                    onEditDocument: { target in
                                        store.selectedDocumentID = target.id
                                        store.inlineEditingDocumentID = target.id
                                    },
                                    onNewDocument: { colID in newDocTargetCollection = IdentifiedCollectionSheetTarget(id: colID) },
                                    onQuickRecipes: { quickRecipeDoc = $0 },
                                    onShareDocument: { target in
                                        sharePayload = MobileSharePayload(
                                            items: [store.formattedDocumentSummaryText(for: target)]
                                        )
                                    }
                                )
                            } preview: {
                                MobileDocumentContextPreviewCard(store: store, document: doc)
                            }
                        }
                    }
                } header: {
                    CurioMobileCollapsibleSectionHeader("Pinned", isExpanded: $isPinnedSectionExpanded)
                        .padding(.leading, 6)
                }
                .textCase(nil)

                // Section 2: Web Clips
                PadSidebarWebClipsSectionView(store: store)

                // Section 2B: Notes
                PadSidebarNotesSectionView(store: store)

                // Section 3: Collections
                Section {
                    if isCollectionsSectionExpanded {
                        ForEach(store.rootCollections) { col in
                            padSidebarCollectionRow(col, indent: 0)
                            ForEach(store.subcollections(of: col.id)) { sub in
                                padSidebarCollectionRow(sub, indent: 16)
                            }
                        }
                    }
                } header: {
                    HStack {
                        CurioMobileCollapsibleSectionHeader("Collections", isExpanded: $isCollectionsSectionExpanded)
                        Spacer()
                        if store.isTutorialStepActive(.makeCollection) {
                            Button {
                                newSubcollectionParentID = nil
                                showNewCollectionSheet = true
                            } label: {
                                Label("New", systemImage: "plus")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 3.5)
                                    .background(Color.blue, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.leading, 6)
                }
                .textCase(nil)

                // Section 4: Tools (Separate from Notes)
                PadSidebarToolsSectionView(store: store)
            }
        }
        .listStyle(.sidebar)
        .animation(
            reduceMotion ? .easeOut(duration: 0.12) : CurioMobileAppleMotion.tabFadeAnimation,
            value: !trimmedQuery.isEmpty
        )
        .contentMargins(.top, 14, for: .scrollContent)
        .contentMargins(.bottom, 76, for: .scrollContent)
        .contentMargins(.horizontal, 14, for: .scrollContent)
        .tint(.primary)
        .curioMobileSoftScrollEdges()
        .searchable(
            text: $globalSearchText,
            isPresented: $store.isGlobalSearchPresented,
            placement: .sidebar,
            prompt: "Search"
        )
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PadFloatingSidebarModeSwitcher(
                selectedTab: $store.selectedTab,
                hasLinkedPeers: store.hasLinkedSyncPeers,
                isSyncing: store.isSynchronizingInFlight,
                onSelectCollections: {
                    store.selectedTab = 0
                    if store.selectedCollectionID == nil {
                        store.selectedCollectionID = store.rootCollections.first?.id
                    }
                    if store.selectedDocumentID == nil,
                       let colID = store.selectedCollectionID {
                        store.selectedDocumentID = store.documents(in: colID).first?.id
                    }
                }
            )
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileSidebarPlusCreateMenu(
                    store: store,
                    isSplitView: true,
                    onNewCollection: {
                        newSubcollectionParentID = nil
                        showNewCollectionSheet = true
                    },
                    onNewDocumentInCollection: { colID in
                        store.selectedTab = 0
                        store.selectedCollectionID = colID
                        newDocTargetCollection = IdentifiedCollectionSheetTarget(id: colID)
                    },
                    onNewNotebook: {
                        showNewNotebookSheet = true
                    }
                )
            }
        }
    }

    @ViewBuilder
    private func padSidebarRowBackground(isSelected: Bool) -> some View {
        if isSelected {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.accentColor.opacity(0.15))
                .padding(.vertical, 1)
        } else {
            Color.clear
        }
    }

    @ViewBuilder
    private func padSidebarCollectionRow(_ col: CollectionSchema, indent: CGFloat) -> some View {
        let accessible = store.isCollectionAccessible(col)
        let count = store.documents(in: col.id).count
        let isSelected = (!store.showingPadWorkspaceHome && store.selectedTab == 0 && store.selectedCollectionID == col.id)

        Button {
            CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                store.showingPadWorkspaceHome = false
                store.selectedTab = 0
                store.selectedCollectionID = col.id
                if let activeDocID = store.selectedDocumentID,
                   store.documentsByID[activeDocID]?.collectionID == col.id {
                    // Preserve current document selection in this collection
                } else {
                    store.selectedDocumentID = store.documents(in: col.id).first?.id
                }
            }
        } label: {
            HStack(spacing: 11) {
                CurioMobileBadgeIcon(systemName: col.iconName, colorHex: col.accentHex, size: 26)

                HStack(spacing: 5) {
                    Text(col.name)
                        .font(.subheadline.weight(isSelected ? .semibold : .regular))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if col.localOnly {
                        Image(systemName: "iphone.slash")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 6)

                if col.isLocked {
                    CurioVaultPadlockIcon(isUnlocked: accessible, failedAttemptCount: store.passphraseFailureRevision)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if !col.isLocked || accessible {
                    Text("\(count)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                CurioAppleDisclosureChevron(isSelected: isSelected)
            }
            .padding(.leading, 6 + indent)
            .padding(.trailing, 4)
            .padding(.vertical, 3.5)
        }
        .buttonStyle(CurioMobileInteractiveRowButtonStyle(cornerRadius: 11, showsHoverFill: !isSelected))
        .listRowBackground(padSidebarRowBackground(isSelected: isSelected))
        .accessibilityIdentifier("collectionRow.\(col.name)")
        .contextMenu {
            Button {
                if accessible {
                    newDocTargetCollection = IdentifiedCollectionSheetTarget(id: col.id)
                } else {
                    store.requestUnlockCollection(col)
                }
            } label: {
                Label("New Document", systemImage: "doc.badge.plus")
            }

            Button {
                newSubcollectionParentID = col.id
                showNewCollectionSheet = true
            } label: {
                Label("New Sub-collection", systemImage: "folder.badge.plus")
            }

            Divider()

            Button {
                editingCollection = col
            } label: {
                Label("Edit Collection", systemImage: "pencil")
            }

            Button {
                if accessible {
                    fieldsTargetCollection = IdentifiedCollectionSheetTarget(id: col.id)
                } else {
                    store.requestUnlockCollection(col)
                }
            } label: {
                Label("Fields", systemImage: "slider.horizontal.3")
            }

            Button {
                if col.isLocked {
                    if accessible {
                        store.lockCollectionSession(col.id)
                        store.showToast("Locked \"\(col.name)\"")
                    } else {
                        store.requestUnlockCollection(col)
                    }
                } else {
                    var copy = col
                    copy.isLocked = true
                    store.updateCollection(copy)
                }
            } label: {
                if col.isLocked && !accessible {
                    Label("Unlock", systemImage: "lock.open.fill")
                } else {
                    Label("Lock", systemImage: "lock.fill")
                }
            }

            Divider()

            Button(role: .destructive) {
                store.requestDeleteCollectionConfirmation(col.id)
            } label: {
                Label("Delete Collection…", systemImage: "trash")
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button { store.requestDeleteCollectionConfirmation(col.id) } label: {
                Label("Delete", systemImage: "trash")
            }
            .tint(.red)
            Button {
                editingCollection = col
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            .tint(.blue)
        }
    }
}

struct PadPinnedContentColumnView: View {
    @Bindable var store: MobileWorkspaceStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var searchText: String = ""
    @State private var editingDoc: DocumentRecord?
    @State private var newDocTargetCollection: IdentifiedCollectionSheetTarget?
    @State private var quickRecipeDoc: DocumentRecord?
    @State private var sharePayload: MobileSharePayload?

    var body: some View {
        let allPinned = store.pinnedDocuments
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let pinned: [DocumentRecord] = trimmed.isEmpty ? allPinned : allPinned.filter { doc in
            let fields = store.fields(for: doc.collectionID)
            if doc.primaryTitle(fields: fields).localizedCaseInsensitiveContains(trimmed) { return true }
            return fields.contains { store.displayString(for: $0, on: doc).localizedCaseInsensitiveContains(trimmed) }
        }
        let isGallery = (store.pinnedLayoutMode == .masonry)

        Group {
            if pinned.isEmpty {
                ContentUnavailableView(
                    trimmed.isEmpty ? "No Pinned Documents" : "No Matches",
                    systemImage: "pin",
                    description: Text(
                        trimmed.isEmpty
                            ? "Swipe right on any document to pin it for instant access here."
                            : "Try a different search."
                    )
                )
            } else if isGallery {
                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 140, maximum: 220), spacing: 12)],
                        spacing: 12
                    ) {
                        ForEach(pinned) { doc in
                            if let col = store.collections.first(where: { $0.id == doc.collectionID }) {
                                Button {
                                    CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                                        store.selectedDocumentID = doc.id
                                    }
                                } label: {
                                    MobileUniformGalleryCardView(
                                        store: store,
                                        document: doc,
                                        collection: col,
                                        fields: store.fields(for: col.id),
                                        cardStyle: doc.cardStyle ?? store.pinnedCardStyle,
                                        isSelected: store.selectedDocumentID == doc.id,
                                        showCollectionSubtitle: true
                                    )
                                }
                                .buttonStyle(CurioMobileInteractiveCardButtonStyle())
                                .contextMenu {
                                    MobileDocumentContextMenuActions(
                                        store: store,
                                        document: doc,
                                        showsShowInCollection: true,
                                        onEditDocument: { target in
                                            store.selectedDocumentID = target.id
                                            store.inlineEditingDocumentID = target.id
                                        },
                                        onNewDocument: { colID in newDocTargetCollection = IdentifiedCollectionSheetTarget(id: colID) },
                                        onQuickRecipes: { quickRecipeDoc = $0 },
                                        onShareDocument: { target in
                                            sharePayload = MobileSharePayload(
                                                items: [store.formattedDocumentSummaryText(for: target)]
                                            )
                                        }
                                    )
                                } preview: {
                                    MobileDocumentContextPreviewCard(store: store, document: doc)
                                }
                            }
                        }
                    }
                    .padding(14)
                }
                .curioMobileFluidScroll(axes: .vertical, edgeFadeLength: 24)
                .background(Color(.systemGroupedBackground))
            } else {
                List(pinned) { doc in
                    let isSelected = (store.selectedDocumentID == doc.id)
                    let col = store.collections.first(where: { $0.id == doc.collectionID })
                    let docFields = store.fields(for: doc.collectionID)
                    Button {
                        CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                            store.selectedDocumentID = doc.id
                        }
                    } label: {
                        HStack(spacing: 12) {
                            if let col {
                                CurioMobileBadgeIcon(systemName: col.iconName, colorHex: col.accentHex, size: 30)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(doc.primaryTitle(fields: docFields))
                                    .font(.body.weight(isSelected ? .semibold : .regular))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                if let col {
                                    CurioMobileDocumentListDetailLinesView(
                                        store: store,
                                        document: doc,
                                        collection: col,
                                        fields: docFields,
                                        showCollectionSubtitle: true
                                    )
                                }
                            }
                            Spacer(minLength: 4)
                            CurioAppleDisclosureChevron(isSelected: isSelected)
                        }
                        .padding(.vertical, 3.5)
                    }
                    .buttonStyle(CurioMobileInteractiveRowButtonStyle(showsHoverFill: !isSelected))
                    .listRowBackground(
                        isSelected ? Color.accentColor.opacity(0.13) : Color(.secondarySystemGroupedBackground)
                    )
                    .swipeActions(edge: .leading, allowsFullSwipe: false) {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            store.toggleFavorite(doc.id)
                        } label: {
                            Label("Unpin", systemImage: "pin.slash.fill")
                        }
                        .tint(Color(hex: CurioSemanticAccentHex.pinned))
                    }
                    .contextMenu {
                        MobileDocumentContextMenuActions(
                            store: store,
                            document: doc,
                            showsShowInCollection: true,
                            onEditDocument: { target in
                                store.selectedDocumentID = target.id
                                store.inlineEditingDocumentID = target.id
                            },
                            onNewDocument: { colID in newDocTargetCollection = IdentifiedCollectionSheetTarget(id: colID) },
                            onQuickRecipes: { quickRecipeDoc = $0 },
                            onShareDocument: { target in
                                sharePayload = MobileSharePayload(
                                    items: [store.formattedDocumentSummaryText(for: target)]
                                )
                            }
                        )
                    } preview: {
                        MobileDocumentContextPreviewCard(store: store, document: doc)
                    }
                }
                .listStyle(.insetGrouped)
                .curioMobileListEdgeBlur()
            }
        }
        .navigationTitle("Pinned")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: "Search Pinned")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                        store.pinnedLayoutMode = (isGallery ? .list : .masonry)
                    }
                } label: {
                    CurioAppleToolbarIcon(isGallery ? "list.bullet" : "square.grid.2x2")
                }
                .accessibilityLabel(isGallery ? "View as List" : "View as Gallery")

                Menu {
                    Button {
                        CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                            store.pinnedLayoutMode = (isGallery ? .list : .masonry)
                        }
                    } label: {
                        Label(
                            isGallery ? "View as List" : "View as Gallery",
                            systemImage: isGallery ? "list.bullet" : "square.grid.2x2"
                        )
                    }

                    if isGallery {
                        Menu {
                            ForEach(GalleryCardStyle.allCases) { style in
                                Button {
                                    CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                                        store.pinnedCardStyle = style
                                    }
                                } label: {
                                    if store.pinnedCardStyle == style {
                                        Label(style.displayName, systemImage: "checkmark")
                                    } else {
                                        Label(style.displayName, systemImage: style.symbolName)
                                    }
                                }
                            }
                        } label: {
                            Label("Card Style (\(store.pinnedCardStyle.displayName))", systemImage: store.pinnedCardStyle.symbolName)
                        }
                    }
                } label: {
                    CurioAppleToolbarIcon("ellipsis")
                }
                .accessibilityLabel("Pinned Options")
            }
        }
        .sheet(item: $editingDoc) { doc in
            MobileDocumentEditorSheet(store: store, collectionID: doc.collectionID, existingDocument: doc)
        }
        .sheet(item: $newDocTargetCollection) { target in
            MobileDocumentEditorSheet(store: store, collectionID: target.id)
        }
        .sheet(item: $quickRecipeDoc) { doc in
            MobileQuickRecipesSheet(
                store: store,
                initialCollectionID: doc.collectionID,
                initialSourceDocumentID: doc.id
            )
        }
        .sheet(item: $sharePayload) { payload in
            MobileActivityShareSheet(payload: payload)
                .presentationDetents([.medium, .large])
        }
    }
}

// MARK: - Compact Tab 1: Collections Home (iPhone Push NavigationStack)

struct IdentifiedCollectionSheetTarget: Identifiable {
    let id: UUID
}

struct MobileCollectionsRootView: View {
    @Bindable var store: MobileWorkspaceStore

    @State private var showNewCollectionSheet: Bool = false
    @State private var showNewNotebookSheet: Bool = false
    @State private var newSubcollectionParentID: UUID?
    @State private var editingCollection: CollectionSchema?
    @State private var newDocTargetCollection: IdentifiedCollectionSheetTarget?
    @State private var fieldsTargetCollection: IdentifiedCollectionSheetTarget?
    @State private var editingDoc: DocumentRecord?
    @State private var quickRecipeDoc: DocumentRecord?
    @State private var sharePayload: MobileSharePayload?
    @State private var isPinnedSectionExpanded: Bool = true
    @State private var isRecentSectionExpanded: Bool = true
    @State private var isCollectionsSectionExpanded: Bool = true

    var body: some View {
        NavigationStack(path: $store.homeNavPath) {
            collectionsSidebarList
                .navigationTitle("Curio")
                .navigationBarTitleDisplayMode(.large)
                .curioMobileBrandNavigationTitle("Curio")
                .curioMobileRouteDestinations(store: store)
        }
        .sheet(isPresented: $showNewCollectionSheet) {
            MobileNewCollectionSheet(
                store: store,
                editingCollection: nil,
                initialParentID: newSubcollectionParentID
            )
        }
        .sheet(item: $editingCollection) { col in
            MobileNewCollectionSheet(store: store, editingCollection: col)
        }
        .sheet(isPresented: $showNewNotebookSheet) {
            MobileNotebookEditorSheet(store: store, existingNotebook: nil)
        }
        .sheet(item: $newDocTargetCollection) { target in
            MobileDocumentEditorSheet(store: store, collectionID: target.id)
        }
        .sheet(item: $fieldsTargetCollection) { target in
            MobileFieldsManagerSheet(store: store, collectionID: target.id)
        }
        .sheet(item: $editingDoc) { doc in
            MobileDocumentEditorSheet(store: store, collectionID: doc.collectionID, existingDocument: doc)
        }
        .sheet(item: $quickRecipeDoc) { doc in
            MobileQuickRecipesSheet(
                store: store,
                initialCollectionID: doc.collectionID,
                initialSourceDocumentID: doc.id
            )
        }
        .sheet(item: $sharePayload) { payload in
            MobileActivityShareSheet(payload: payload)
                .presentationDetents([.medium, .large])
        }
    }

    private var collectionsSidebarList: some View {
        List {
            MobileHomeTipSection(store: store)

            MobileHomeQuickCaptureSection(
                store: store,
                onNewCollection: {
                    newSubcollectionParentID = nil
                    showNewCollectionSheet = true
                },
                onNewDocumentInCollection: { colID in
                    newDocTargetCollection = IdentifiedCollectionSheetTarget(id: colID)
                }
            )

            MobileHomeCollectionsBentoSection(
                store: store,
                isExpanded: $isCollectionsSectionExpanded,
                onNewCollection: {
                    newSubcollectionParentID = nil
                    showNewCollectionSheet = true
                },
                onNewSubcollection: { parentID in
                    newSubcollectionParentID = parentID
                    showNewCollectionSheet = true
                },
                onEditCollection: { col in
                    editingCollection = col
                },
                onNewDocumentInCollection: { colID in
                    newDocTargetCollection = IdentifiedCollectionSheetTarget(id: colID)
                },
                onManageFields: { colID in
                    fieldsTargetCollection = IdentifiedCollectionSheetTarget(id: colID)
                }
            )

            MobileHomeRediscoverSection(store: store)

            MobileHomePinnedShowcaseSection(
                store: store,
                isExpanded: $isPinnedSectionExpanded,
                onEditDocument: { target in
                    store.inlineEditingDocumentID = target.id
                    store.collectionsNavPath.append(.document(target.id))
                },
                onNewDocument: { colID in
                    newDocTargetCollection = IdentifiedCollectionSheetTarget(id: colID)
                },
                onQuickRecipes: { quickRecipeDoc = $0 },
                onShareDocument: { target in
                    sharePayload = MobileSharePayload(
                        items: [store.formattedDocumentSummaryText(for: target)]
                    )
                }
            )

            MobileHomeRecentGallerySection(
                store: store,
                isExpanded: $isRecentSectionExpanded,
                onEditDocument: { target in
                    store.inlineEditingDocumentID = target.id
                    store.collectionsNavPath.append(.document(target.id))
                },
                onNewDocument: { colID in
                    newDocTargetCollection = IdentifiedCollectionSheetTarget(id: colID)
                },
                onQuickRecipes: { quickRecipeDoc = $0 },
                onShareDocument: { target in
                    sharePayload = MobileSharePayload(
                        items: [store.formattedDocumentSummaryText(for: target)]
                    )
                }
            )
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(14)
        .contentMargins(.top, 4, for: .scrollContent)
        .curioMobileListEdgeBlur()
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                MobileHomeSyncStatusPillButton(store: store)
                MobileHomeSettingsButton(store: store)
                MobileSidebarPlusCreateMenu(
                    store: store,
                    isSplitView: false,
                    onNewCollection: {
                        newSubcollectionParentID = nil
                        showNewCollectionSheet = true
                    },
                    onNewDocumentInCollection: { colID in
                        newDocTargetCollection = IdentifiedCollectionSheetTarget(id: colID)
                    },
                    onNewNotebook: {
                        showNewNotebookSheet = true
                    }
                )
            }
        }
    }
}

// MARK: - Collection Detail Screen (Consistent Top Controls, List ↔ Gallery, Scoped Search, Fluid Swipes & Context Menus)

enum MobileCollectionSearchScope: String, CaseIterable, Identifiable {
    case currentCollection = "Current Collection"
    case allCollections = "All Collections"

    var id: String { rawValue }
}

@MainActor
private final class MobileCollectionResultsMemoBox {
    struct VisibleKey: Equatable {
        let dataRev: Int; let unlockedIDs: Set<UUID>; let colID: UUID; let savedViewID: UUID?
        let pinnedOnly: Bool; let idxFieldID: UUID?; let idxBucket: String?; let query: String
        let sortFieldID: UUID?; let sortAscending: Bool
    }
    struct OtherKey: Equatable {
        let dataRev: Int; let unlockedIDs: Set<UUID>; let colID: UUID; let query: String; let scope: MobileCollectionSearchScope
    }
    var visibleKey: VisibleKey?; var visibleDocs: [DocumentRecord] = []
    var otherKey: OtherKey?; var otherDocs: [DocumentRecord] = []
}

struct MobileCollectionDetailScreen: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    var isSplitViewContentColumn: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var resultsMemo = MobileCollectionResultsMemoBox()
    @State private var searchText: String = ""
    @State private var searchScope: MobileCollectionSearchScope = .currentCollection
    @State private var showChartsSheet: Bool = false
    @State private var activeSortFieldID: UUID?
    @State private var sortAscending: Bool = true
    @State private var showNewDocSheet: Bool = false
    @State private var editingDoc: DocumentRecord?
    @State private var quickRecipeDoc: DocumentRecord?
    @State private var showCollectionQuickRecipes: Bool = false
    @State private var showSpatialStorageSheet: Bool = false
    @State private var sharePayload: MobileSharePayload?
    @State private var prefillBarcodeQuery: String?
    @State private var showBarcodeScanner: Bool = false
    @State private var showFieldsSheet: Bool = false
    @State private var showListsSheet: Bool = false
    @State private var showSummarySheet: Bool = false
    @State private var showCollectionMapSheet: Bool = false
    @State private var showEditCollectionSheet: Bool = false
    @State private var showNewSubcollectionSheet: Bool = false
    @State private var showNewSavedViewSheet: Bool = false
    @State private var showOverviewSheet: Bool = false

    private var liveCollection: CollectionSchema {
        store.collections.first(where: { $0.id == collection.id }) ?? collection
    }

    var body: some View {
        let col = liveCollection
        let accessible = store.isCollectionAccessible(col)
        let activeMode = store.inlineMode(for: col.id)

        Group {
            if !accessible {
                VStack(spacing: 16) {
                    Image(systemName: "lock.shield.fill")
                        .font(.largeTitle)
                        .imageScale(.large)
                        .foregroundStyle(Color.blue)

                    Text("\(col.name) Is Protected")
                        .font(.title3.weight(.semibold))

                    Text("Authenticate with Face ID or your passphrase to view \(col.containerKind.isNoteContainer ? "notes" : "documents").")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 36)

                    Button("Unlock") {
                        store.requestUnlockCollection(col)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(.systemGroupedBackground))
            } else if isSplitViewContentColumn && (activeMode == .list || activeMode == .gallery) {
                unlockedCollectionBody(col, activeMode: activeMode)
                    .searchable(
                        text: $searchText,
                        prompt: searchScope == .currentCollection ? "Search \(col.name)" : "Search All Collections"
                    )
                    .searchScopes($searchScope) {
                        Text(col.containerKind == .notebook ? "Current Notebook" : (col.containerKind == .quickNotesInbox ? "Quick Notes" : "Current Collection")).tag(MobileCollectionSearchScope.currentCollection)
                        Text("All Collections & Notes").tag(MobileCollectionSearchScope.allCollections)
                    }
            } else {
                unlockedCollectionBody(col, activeMode: activeMode)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
        .navigationTitle(col.name)
        .navigationBarTitleDisplayMode(
            (isSplitViewContentColumn || activeMode == .table || activeMode == .kanban) ? .inline : .large
        )
        .curioMobileCompactNavigationTitle(col.name)
        .modifier(
            MobileCollectionToolbarModifier(
                accessible: accessible,
                isSplitViewContentColumn: isSplitViewContentColumn,
                activeMode: activeMode,
                collection: col,
                onNewDocument: {
                    if col.containerKind.isNoteContainer {
                        _ = store.createAndOpenNewNote(in: col.id, isSplitView: isSplitViewContentColumn)
                    } else {
                        prefillBarcodeQuery = nil
                        showNewDocSheet = true
                    }
                },
                onShareCollection: {
                    let visibleDocs = resolvedVisibleDocuments(for: col)
                    if let exported = store.exportCollectionTable(
                        collectionID: col.id,
                        format: .markdownTable,
                        documentsOverride: visibleDocs
                    ) {
                        sharePayload = MobileSharePayload(items: [exported.content])
                    }
                },
                onReturnFromExplore: {
                    CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                        let baseMode: MobileWorkspaceInlineMode = (col.browsingMode == .gallery) ? .gallery : .list
                        store.setInlineMode(baseMode, for: col.id)
                    }
                },
                onToggleBrowsingMode: {
                    CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                        if activeMode == .table || activeMode == .kanban {
                            let baseMode: MobileWorkspaceInlineMode = (col.browsingMode == .gallery) ? .gallery : .list
                            store.setInlineMode(baseMode, for: col.id)
                        } else {
                            store.toggleCollectionBrowsingMode(col)
                        }
                    }
                },
                onSelectInlineMode: { chosenMode in
                    CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                        store.setInlineMode(chosenMode, for: col.id)
                    }
                },
                onOpenCharts: (store.isTutorialStepActive(.viewCharts) && activeMode != .dashboard)
                    ? { showChartsSheet = true }
                    : nil,
                onOpenFields: {
                    if store.isTutorialStepActive(.configureFieldsAndSummary) && store.tourCoordinator.needsSummarySetupInStep2 {
                        showSummarySheet = true
                    } else {
                        showFieldsSheet = true
                    }
                },
                optionsMenuContent: {
                    collectionOptionsMenuContent(col, activeMode: activeMode)
                }
            )
        )
        .onAppear {
            store.selectedCollectionID = col.id
            if let q = store.pendingGlobalSearchQuery {
                searchText = q
                store.pendingGlobalSearchQuery = nil
            }
            applySavedViewSortIfPresent(for: col)
            if let pending = store.pendingExplorerLayout {
                applyPendingLayout(pending, for: col)
                store.pendingExplorerLayout = nil
            }
            if store.pendingOpenChartsCollectionID == col.id {
                showChartsSheet = true
                store.pendingOpenChartsCollectionID = nil
            }
            if store.pendingOpenMapCollectionID == col.id {
                showCollectionMapSheet = true
                store.pendingOpenMapCollectionID = nil
            }
        }
        .onChange(of: store.pendingGlobalSearchQuery) { _, nextQuery in
            if let nextQuery, store.selectedCollectionID == col.id {
                searchText = nextQuery
                store.pendingGlobalSearchQuery = nil
            }
        }
        .onChange(of: store.activeSavedViewByCollectionID[col.id]) { _, _ in
            applySavedViewSortIfPresent(for: col)
        }
        .onChange(of: store.pendingExplorerLayout) { _, newLayout in
            if let newLayout {
                applyPendingLayout(newLayout, for: col)
                store.pendingExplorerLayout = nil
            }
        }
        .onChange(of: store.pendingOpenChartsCollectionID) { _, pendingID in
            if pendingID == col.id {
                showChartsSheet = true
                store.pendingOpenChartsCollectionID = nil
            }
        }
        .onChange(of: store.pendingOpenMapCollectionID) { _, pendingID in
            if pendingID == col.id {
                showCollectionMapSheet = true
                store.pendingOpenMapCollectionID = nil
            }
        }
        .sheet(isPresented: $showNewDocSheet) {
            MobileDocumentEditorSheet(
                store: store,
                collectionID: col.id,
                prefillCatalogQuery: prefillBarcodeQuery
            )
        }
        .sheet(isPresented: $showOverviewSheet) {
            MobileCollectionOverviewSheet(store: store, collectionID: col.id) { doc in
                store.collectionsNavPath.append(.document(doc.id))
            }
        }
        .sheet(item: $editingDoc) { doc in
            MobileDocumentEditorSheet(
                store: store,
                collectionID: doc.collectionID,
                existingDocument: doc
            )
        }
        .sheet(item: $quickRecipeDoc) { doc in
            MobileQuickRecipesSheet(
                store: store,
                initialCollectionID: doc.collectionID,
                initialSourceDocumentID: doc.id
            )
        }
        .sheet(isPresented: $showCollectionQuickRecipes) {
            MobileQuickRecipesSheet(
                store: store,
                initialCollectionID: col.id,
                initialSourceDocumentID: store.selectedDocumentID
            )
        }
        .sheet(isPresented: $showSpatialStorageSheet) {
            MobileSpatialStorageAndLabelsSheet(
                store: store,
                initialCollectionID: col.id,
                initialDocumentID: store.selectedDocumentID
            )
        }
        .sheet(item: $sharePayload) { payload in
            MobileActivityShareSheet(payload: payload)
                .presentationDetents([.medium, .large])
        }
        .fullScreenCover(isPresented: $showBarcodeScanner) {
            MobileBarcodeStudioSheet(
                store: store,
                request: MobileBarcodeStudioRequest(
                    initialTab: .scan,
                    preferredCollectionID: col.id
                )
            )
        }
        .sheet(isPresented: $showFieldsSheet) {
            MobileFieldsManagerSheet(store: store, collectionID: col.id)
        }
        .sheet(isPresented: $showNewSavedViewSheet) {
            MobileNewSavedViewSheet(
                store: store,
                collection: col,
                activeSortFieldID: activeSortFieldID,
                sortAscending: sortAscending
            )
        }
        .sheet(isPresented: $showListsSheet) {
            NavigationStack {
                MobileListsManagerView(store: store, showsDoneButton: true)
            }
        }
        .sheet(isPresented: $showSummarySheet) {
            MobileSummaryConfigSheet(store: store, collectionID: col.id)
        }
        .sheet(isPresented: $showChartsSheet) {
            MobileCollectionChartsSheet(
                store: store,
                collection: col,
                docs: store.documents(in: col.id),
                fields: store.fields(for: col.id)
            )
        }
        .sheet(isPresented: $showCollectionMapSheet) {
            MobileCollectionFullMapSheetHost(
                store: store,
                collection: col,
                isSplitViewContentColumn: isSplitViewContentColumn
            )
        }
        .sheet(isPresented: $showEditCollectionSheet) {
            if col.containerKind == .notebook {
                MobileNotebookEditorSheet(store: store, existingNotebook: col)
            } else {
                MobileNewCollectionSheet(store: store, editingCollection: col)
            }
        }
        .sheet(isPresented: $showNewSubcollectionSheet) {
            MobileNewCollectionSheet(store: store, editingCollection: nil, initialParentID: col.id)
        }
    }

    @ViewBuilder
    private func collectionOptionsMenuContent(_ col: CollectionSchema, activeMode: MobileWorkspaceInlineMode) -> some View {
        let isWebClips = (col.containerKind == .webClips)
        let isNoteContainer = col.containerKind.isNoteContainer
        let colFields = store.fields(for: col.id)
        let allowedModes: [MobileWorkspaceInlineMode] = (isWebClips || isNoteContainer)
            ? [.list, .gallery]
            : [.list, .gallery, .table, .kanban, .dashboard]

        Menu {
            Picker(
                "View as",
                selection: Binding<MobileWorkspaceInlineMode>(
                    get: { activeMode },
                    set: { mode in
                        withAnimation(.snappy(duration: 0.22, extraBounce: 0)) {
                            store.setInlineMode(mode, for: col.id)
                        }
                    }
                )
            ) {
                ForEach(allowedModes, id: \.self) { mode in
                    let labelTitle = (isWebClips && mode == .gallery) ? "Cards" : mode.displayName
                    Label(labelTitle, systemImage: mode.symbolName).tag(mode)
                }
            }
        } label: {
            Label("View as", systemImage: activeMode.symbolName)
        }

        if col.containerKind == .collection {
            MobileCollectionMapMenuContent(
                store: store,
                collection: col,
                showFullMapSheet: $showCollectionMapSheet
            )
        }

        Divider()

        if isSplitViewContentColumn {
            if store.selectedDocumentID != nil {
                Button { store.selectedDocumentID = nil } label: { Label("Show Overview", systemImage: "sidebar.right") }
            }
            Button {
                let visibleDocs = resolvedVisibleDocuments(for: col)
                if let exported = store.exportCollectionTable(
                    collectionID: col.id,
                    format: .markdownTable,
                    documentsOverride: visibleDocs
                ) {
                    sharePayload = MobileSharePayload(items: [exported.content])
                }
            } label: {
                Label(isNoteContainer ? (col.containerKind == .notebook ? "Share Notebook…" : "Share Notes…") : "Share Collection…", systemImage: "square.and.arrow.up")
            }
        } else {
            Button { showOverviewSheet = true } label: { Label("Overview", systemImage: "info.circle") }
        }

        if let activeViewID = store.activeSavedViewByCollectionID[col.id],
           let activeView = store.savedViews.first(where: { $0.id == activeViewID }) {
            Button {
                store.activeSavedViewByCollectionID.removeValue(forKey: col.id)
                activeSortFieldID = nil
                sortAscending = true
            } label: {
                Label("Clear View (\(activeView.name))", systemImage: "xmark.circle")
            }
        }

        let sortableFields = colFields.filter { f in
            guard f.kind != .image && f.kind != .secret else { return false }
            return isNoteContainer ? (f.isPrimaryTitle || f.kind == .multiSelect) : true
        }
        Menu {
            Section(isNoteContainer ? "Sort Notes" : "Sort Field") {
                Picker(
                    "Sort",
                    selection: Binding<UUID?>(
                        get: { activeSortFieldID },
                        set: { newID in
                            activeSortFieldID = newID
                            if newID != nil { sortAscending = true }
                        }
                    )
                ) {
                    Text(isNoteContainer ? "Recent First" : "Default Order").tag(UUID?.none)
                    ForEach(sortableFields) { f in
                        Text(f.name).tag(UUID?.some(f.id))
                    }
                }
            }
            if activeSortFieldID != nil {
                Section("Order") {
                    Picker("Order", selection: $sortAscending) {
                        Label("Ascending", systemImage: "arrow.up").tag(true)
                        Label("Descending", systemImage: "arrow.down").tag(false)
                    }
                }
            }
        } label: {
            Label("Sort By", systemImage: "arrow.up.arrow.down")
        }

        if col.containerKind == .collection {
            Divider()

            Button {
                showFieldsSheet = true
            } label: {
                Label("Fields", systemImage: "slider.horizontal.3")
            }

            Button {
                showSummarySheet = true
            } label: {
                Label("Summary", systemImage: "sum")
            }

            let usesPicklist = colFields.contains {
                $0.kind == .select || $0.kind == .multiSelect
                    || ($0.kind == .group && ($0.configuration.groupItemKind == .select || $0.configuration.groupItemKind == .multiSelect))
            }
            if usesPicklist || !store.picklists.isEmpty {
                Button {
                    showListsSheet = true
                } label: {
                    Label("Shared Lists", systemImage: "list.bullet.clipboard")
                }
            }

            Button {
                showCollectionQuickRecipes = true
            } label: {
                Label("Quick Recipes", systemImage: "wand.and.stars")
            }

            if col.containerKind == .collection {
                Button {
                    showSpatialStorageSheet = true
                } label: {
                    Label("Storage, Lending & QR Labels", systemImage: "shippingbox")
                }
            }

            Button {
                store.openBarcodeStudio(tab: .scan, preferredCollectionID: col.id)
            } label: {
                Label("Scan Barcode", systemImage: "barcode.viewfinder")
            }
        }

        if col.containerKind != .quickNotesInbox || col.isLocked {
            Divider()
        }

        if col.containerKind == .notebook || col.containerKind == .collection {
            Button {
                showEditCollectionSheet = true
            } label: {
                Label(col.containerKind == .notebook ? "Edit Notebook" : "Edit Collection", systemImage: "pencil")
            }
        }

        if col.containerKind == .collection {
            Button {
                showNewSubcollectionSheet = true
            } label: {
                Label("New Sub-collection", systemImage: "folder.badge.plus")
            }
        }

        if col.isLocked {
            Button {
                store.lockAllProtectedCollections()
            } label: {
                Label("Lock", systemImage: "lock.fill")
            }
        }
    }

    private func applyPendingLayout(_ layout: ViewLayoutMode, for col: CollectionSchema) {
        switch layout {
        case .grid:
            store.setInlineMode(.gallery, for: col.id)
        case .table:
            store.setInlineMode(.table, for: col.id)
        case .kanban:
            store.setInlineMode(.kanban, for: col.id)
        case .calendar:
            store.setInlineMode(.calendar, for: col.id)
        case .charts:
            showChartsSheet = true
        }
    }

    private func documentMatchesQuery(_ doc: DocumentRecord, fields: [FieldDefinition], query: String) -> Bool {
        if doc.primaryTitle(fields: fields).localizedCaseInsensitiveContains(query) { return true }
        if doc.shortID.localizedCaseInsensitiveContains(query) { return true }
        if doc.normalizedPageBodyMarkdown?.localizedCaseInsensitiveContains(query) == true { return true }
        return fields.contains { f in
            store.displayString(for: f, on: doc).localizedCaseInsensitiveContains(query)
        }
    }

    private func applySavedViewSortIfPresent(for col: CollectionSchema) {
        guard let activeViewID = store.activeSavedViewByCollectionID[col.id],
              let activeView = store.savedViews.first(where: { $0.id == activeViewID }) else {
            return
        }
        if let sortID = activeView.sortFieldID {
            activeSortFieldID = sortID
            sortAscending = activeView.sortAscending
        }
    }

    private func resolvedVisibleDocuments(for col: CollectionSchema) -> [DocumentRecord] {
        let trimmedQuery = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let activeViewID = store.activeSavedViewByCollectionID[col.id]
        let pinnedOnly = store.activePinnedOnlyCollectionIDs.contains(col.id)
        let idxFilter = store.activeIndexFilterByCollectionID[col.id]
        let memoKey = MobileCollectionResultsMemoBox.VisibleKey(
            dataRev: store.coreStore.dataRevision &+ store.privacyRefreshRevision,
            unlockedIDs: store.unlockedCollectionIDs,
            colID: col.id,
            savedViewID: activeViewID,
            pinnedOnly: pinnedOnly,
            idxFieldID: idxFilter?.fieldID,
            idxBucket: idxFilter?.bucket,
            query: trimmedQuery,
            sortFieldID: activeSortFieldID,
            sortAscending: sortAscending
        )
        if resultsMemo.visibleKey == memoKey {
            return resultsMemo.visibleDocs
        }

        let fields = store.fields(for: col.id)
        var baseDocs: [DocumentRecord] = {
            if let activeViewID,
               store.savedViews.contains(where: { $0.id == activeViewID }),
               let viewDocs = try? store.coreStore.shortcutsDocumentsInSavedView(activeViewID) {
                return viewDocs
            }
            return store.documents(in: col.id)
        }()
        if pinnedOnly {
            baseDocs = baseDocs.filter(\.isFavorite)
        }
        if let idxFilter,
           let idxField = fields.first(where: { $0.id == idxFilter.fieldID }) {
            baseDocs = baseDocs.filter { store.indexBucket(for: $0, field: idxField) == idxFilter.bucket }
        }
        let subset: [DocumentRecord]
        if trimmedQuery.isEmpty {
            subset = baseDocs
        } else if !col.isLocked,
                  let ftsIDs = try? store.database.searchDocumentIDsFTS(query: trimmedQuery, collectionID: col.id),
                  !ftsIDs.isEmpty {
            let ftsSet = Set(ftsIDs)
            subset = baseDocs.filter { doc in
                ftsSet.contains(doc.id) || documentMatchesQuery(doc, fields: fields, query: trimmedQuery)
            }
        } else {
            subset = baseDocs.filter { doc in
                documentMatchesQuery(doc, fields: fields, query: trimmedQuery)
            }
        }
        let finalDocs: [DocumentRecord]
        if let sortID = activeSortFieldID,
           let sf = fields.first(where: { $0.id == sortID }) {
            finalDocs = store.sortedDocuments(subset, by: sf, ascending: sortAscending)
        } else {
            finalDocs = subset
        }
        resultsMemo.visibleKey = memoKey
        resultsMemo.visibleDocs = finalDocs
        return finalDocs
    }

    private func resolvedOtherCollectionMatches(for col: CollectionSchema, trimmedQuery: String) -> [DocumentRecord] {
        guard !trimmedQuery.isEmpty, searchScope == .allCollections else { return [] }
        let otherKey = MobileCollectionResultsMemoBox.OtherKey(
            dataRev: store.coreStore.dataRevision &+ store.privacyRefreshRevision,
            unlockedIDs: store.unlockedCollectionIDs,
            colID: col.id,
            query: trimmedQuery,
            scope: searchScope
        )
        if resultsMemo.otherKey == otherKey {
            return resultsMemo.otherDocs
        }
        let ftsHits = Set((try? store.database.searchDocumentIDsFTS(query: trimmedQuery)) ?? [])
        let collectionsByID = Dictionary(uniqueKeysWithValues: store.collections.map { ($0.id, $0) })
        let matches = store.orderedDocumentIDs.compactMap { id -> DocumentRecord? in
            guard let doc = store.documentsByID[id],
                  doc.collectionID != col.id,
                  let docCol = collectionsByID[doc.collectionID],
                  store.isCollectionAccessible(docCol) else { return nil }
            if ftsHits.contains(id) { return doc }
            let docFields = store.fields(for: docCol.id)
            return documentMatchesQuery(doc, fields: docFields, query: trimmedQuery) ? doc : nil
        }
        resultsMemo.otherKey = otherKey
        resultsMemo.otherDocs = matches
        return matches
    }

    @ViewBuilder
    private func unlockedCollectionBody(_ col: CollectionSchema, activeMode: MobileWorkspaceInlineMode) -> some View {
        let fields = store.fields(for: col.id)
        let trimmedQuery = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filteredDocs = resolvedVisibleDocuments(for: col)
        let otherCollectionMatches = resolvedOtherCollectionMatches(for: col, trimmedQuery: trimmedQuery)

        let hasSubcollections = trimmedQuery.isEmpty && !store.subcollections(of: col.id).isEmpty
        let hasQuickFilter = trimmedQuery.isEmpty && store.hasActiveQuickFilter(in: col.id)

        if filteredDocs.isEmpty && otherCollectionMatches.isEmpty && !hasSubcollections {
            VStack(spacing: 0) {
                MobileOptionalInlineTourHeader(store: store, collectionID: col.id, verticalPadding: 8)
                if trimmedQuery.isEmpty {
                    MobileCollectionQuickFilterChipBar(
                        store: store,
                        collection: col,
                        onRequestNewSavedView: { showNewSavedViewSheet = true }
                    )
                    .padding(.top, 4)
                }

                ContentUnavailableView {
                    Label(
                        (trimmedQuery.isEmpty && !hasQuickFilter)
                            ? (col.containerKind == .webClips ? "No Web Clips Yet" : (col.containerKind.isNoteContainer ? "No Notes" : "No documents"))
                            : "No Matches",
                        systemImage: col.iconName
                    )
                } description: {
                    if hasQuickFilter {
                        Text("No items match the selected filter.")
                    } else if trimmedQuery.isEmpty {
                        if col.containerKind == .webClips {
                            Text("Share any webpage or selected text from Safari using the Share Sheet to save clips here.")
                        } else if col.containerKind.isNoteContainer {
                            Text("Tap \(Image(systemName: "square.and.pencil")) to create a new note.")
                        } else {
                            Text("Tap \(Image(systemName: "doc.badge.plus")) to create a new document.")
                        }
                    } else {
                        Text("Try a different search or switch to All Collections & Notes.")
                    }
                } actions: {
                    if hasQuickFilter {
                        Button("Show All") {
                            store.clearQuickFilters(in: col.id)
                        }
                        .buttonStyle(.borderedProminent)
                    } else if trimmedQuery.isEmpty {
                        Button(col.containerKind == .webClips ? "New Clip" : (col.containerKind.isNoteContainer ? "New Note" : "New document")) {
                            if col.containerKind.isNoteContainer {
                                _ = store.createAndOpenNewNote(in: col.id, isSplitView: isSplitViewContentColumn)
                            } else {
                                prefillBarcodeQuery = nil
                                showNewDocSheet = true
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
        } else if activeMode != .list && otherCollectionMatches.isEmpty && (!filteredDocs.isEmpty || activeMode == .gallery || activeMode == .dashboard || activeMode == .calendar) {
            switch activeMode {
            case .dashboard:
                MobileInlineCollectionDashboardPane(
                    store: store,
                    collection: col,
                    docs: filteredDocs,
                    fields: fields,
                    showQuickFilterBar: trimmedQuery.isEmpty,
                    onRequestNewSavedView: { showNewSavedViewSheet = true }
                )
            case .table:
                VStack(spacing: 0) {
                    MobileOptionalInlineTourHeader(store: store, collectionID: col.id)
                    if trimmedQuery.isEmpty {
                        MobileCollectionQuickFilterChipBar(
                            store: store,
                            collection: col,
                            onRequestNewSavedView: { showNewSavedViewSheet = true }
                        )
                        .padding(.vertical, 2)
                    }
                    MobileInlineTableView(
                        store: store,
                        collection: col,
                        docs: filteredDocs,
                        fields: fields,
                        activeSortFieldID: $activeSortFieldID,
                        sortAscending: $sortAscending,
                        isSplitViewContentColumn: isSplitViewContentColumn,
                        onNewDocument: {
                            prefillBarcodeQuery = nil
                            showNewDocSheet = true
                        },
                        onQuickRecipes: { quickRecipeDoc = $0 },
                        onShareDocument: { target in
                            sharePayload = MobileSharePayload(
                                items: [store.formattedDocumentSummaryText(for: target)]
                            )
                        }
                    )
                }
            case .kanban:
                VStack(spacing: 0) {
                    MobileOptionalInlineTourHeader(store: store, collectionID: col.id)
                    if trimmedQuery.isEmpty {
                        MobileCollectionQuickFilterChipBar(
                            store: store,
                            collection: col,
                            onRequestNewSavedView: { showNewSavedViewSheet = true }
                        )
                        .padding(.vertical, 2)
                    }
                    MobileInlineBoardView(
                        store: store,
                        collection: col,
                        docs: filteredDocs,
                        fields: fields,
                        isSplitViewContentColumn: isSplitViewContentColumn,
                        onNewDocument: {
                            prefillBarcodeQuery = nil
                            showNewDocSheet = true
                        },
                        onQuickRecipes: { quickRecipeDoc = $0 },
                        onShareDocument: { target in
                            sharePayload = MobileSharePayload(
                                items: [store.formattedDocumentSummaryText(for: target)]
                            )
                        }
                    )
                }
            case .calendar:
                VStack(spacing: 0) {
                    MobileOptionalInlineTourHeader(store: store, collectionID: col.id)
                    if trimmedQuery.isEmpty {
                        MobileCollectionQuickFilterChipBar(
                            store: store,
                            collection: col,
                            onRequestNewSavedView: { showNewSavedViewSheet = true }
                        )
                        .padding(.vertical, 2)
                    }
                    MobileInlineCalendarView(
                        store: store,
                        collection: col,
                        docs: filteredDocs,
                        fields: fields,
                        isSplitViewContentColumn: isSplitViewContentColumn,
                        onOpenFieldsSheet: { showFieldsSheet = true },
                        onShareICSFile: { url in
                            sharePayload = MobileSharePayload(items: [url])
                        }
                    )
                }
            case .gallery, .list:
                inlineGalleryBody(col: col, fields: fields, docs: filteredDocs)
            }
        } else {
            let hasSummary = col.showSummaryRibbon && (col.showItemCountInSummary || !col.summaryEntries.isEmpty)

            List {
                MobileSampleReadyInlineTipSection(store: store, collectionID: col.id)
                if hasSubcollections {
                    MobileCollectionSubcollectionsListSection(
                        store: store,
                        collection: col,
                        isSplitViewContentColumn: isSplitViewContentColumn
                    )
                }
                if hasSummary && !col.summaryPinnedToBottom && !filteredDocs.isEmpty {
                    summarySection(col: col, docs: filteredDocs)
                }
                if trimmedQuery.isEmpty {
                    MobileCollectionQuickFilterListSection(
                        store: store,
                        collection: col,
                        onRequestNewSavedView: { showNewSavedViewSheet = true }
                    )
                }
                if filteredDocs.isEmpty && hasSubcollections && otherCollectionMatches.isEmpty {
                    Section {
                        Button {
                            prefillBarcodeQuery = nil
                            showNewDocSheet = true
                        } label: {
                            Label("New \(col.resolvedItemSingularCapitalized)", systemImage: "plus.circle.fill")
                        }
                    } header: {
                        CurioMobileSectionHeader(col.resolvedItemPluralCapitalized)
                    }
                    .textCase(nil)
                }

                if CurioCollectionMapResolver.primaryCollectionMapField(in: fields) != nil && !filteredDocs.isEmpty {
                    Section {
                        MobileCollectionMapCardHostView(
                            store: store,
                            collection: col,
                            documents: filteredDocs,
                            isSplitViewContentColumn: isSplitViewContentColumn,
                            showFullMapSheet: $showCollectionMapSheet
                        )
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                }

                if !filteredDocs.isEmpty {
                    Section {
                        ForEach(filteredDocs) { doc in
                        collectionDocumentRow(
                                doc: doc,
                                col: col,
                                fields: fields,
                                showCollectionSubtitle: false,
                                allowsListSwipeActions: activeMode == .list
                            )
                        }
                    } header: {
                        if !otherCollectionMatches.isEmpty {
                            CurioMobileSectionHeader(col.name)
                        }
                    }
                    .textCase(nil)
                }

                if !otherCollectionMatches.isEmpty {
                    Section {
                        ForEach(otherCollectionMatches) { doc in
                            if let otherCol = store.collections.first(where: { $0.id == doc.collectionID }) {
                                collectionDocumentRow(
                                    doc: doc,
                                    col: otherCol,
                                    fields: store.fields(for: otherCol.id),
                                    showCollectionSubtitle: true,
                                    allowsListSwipeActions: activeMode == .list
                                )
                            }
                        }
                    } header: {
                        CurioMobileSectionHeader("All Collections (\(otherCollectionMatches.count))")
                    }
                    .textCase(nil)
                }

                if hasSummary && col.summaryPinnedToBottom && !filteredDocs.isEmpty {
                    summarySection(col: col, docs: filteredDocs)
                }
            }
            .listStyle(.insetGrouped)
            .curioMobileListEdgeBlur()
        }
    }

    private func firstVisibleCoverMediaRef(
        doc: DocumentRecord,
        col: CollectionSchema,
        fields: [FieldDefinition]
    ) -> MediaReference? {
        let activeFields = fields.filter { store.isFieldConditionallyVisible($0, on: doc) }
        return doc.resolvedCardPreviewMedia(in: col, fields: activeFields)
    }

    private static func isMobileRelatedDocField(_ field: FieldDefinition) -> Bool {
        switch field.kind {
        case .documentReference, .documents, .inverseRelationship:
            return true
        case .group:
            return (field.configuration.groupItemKind ?? .text) == .documentReference
        default:
            return false
        }
    }

    private static func fittedMobileThumbSize(for imageSize: CGSize, maxWidth: CGFloat, maxHeight: CGFloat) -> CGSize {
        let rawW = max(1, imageSize.width)
        let rawH = max(1, imageSize.height)
        let scale = min(maxWidth / rawW, maxHeight / rawH)
        return CGSize(
            width: max(20, min(maxWidth, (rawW * scale * 2).rounded() / 2)),
            height: max(20, min(maxHeight, (rawH * scale * 2).rounded() / 2))
        )
    }

    @ViewBuilder
    private func inlineGalleryBody(col: CollectionSchema, fields: [FieldDefinition], docs: [DocumentRecord]) -> some View {
        let minCardW: CGFloat = isSplitViewContentColumn ? 138 : 158
        let trimmedQuery = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasSummary = col.showSummaryRibbon && (col.showItemCountInSummary || !col.summaryEntries.isEmpty) && !docs.isEmpty

        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MobileInlineWalkthroughTipBanner(store: store, collectionID: col.id)
                MobileCollectionGalleryBentoHeader(
                    store: store,
                    collection: col,
                    documents: docs,
                    showsSubcollections: trimmedQuery.isEmpty,
                    showsSummary: hasSummary && !col.summaryPinnedToBottom,
                    isSplitViewContentColumn: isSplitViewContentColumn,
                    onConfigureSummary: { showSummarySheet = true },
                    onOpenCharts: { store.setInlineMode(.dashboard, for: col.id) }
                )
                if trimmedQuery.isEmpty {
                    MobileCollectionQuickFilterChipBar(
                        store: store,
                        collection: col,
                        horizontalInset: 0,
                        onRequestNewSavedView: { showNewSavedViewSheet = true }
                    )
                }
                MobileCollectionMapCardHostView(
                    store: store,
                    collection: col,
                    documents: docs,
                    isSplitViewContentColumn: isSplitViewContentColumn,
                    showFullMapSheet: $showCollectionMapSheet
                )

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: minCardW, maximum: 224), spacing: 12)],
                    spacing: 12
                ) {
                ForEach(docs) { doc in
                    let isSelected = isSplitViewContentColumn && store.selectedDocumentID == doc.id
                    let cardContent = MobileUniformGalleryCardView(
                        store: store,
                        document: doc,
                        collection: col,
                        fields: fields,
                        cardStyle: doc.resolvedGalleryCardStyle(in: col),
                        isSelected: isSelected
                    )

                    Group {
                        if isSplitViewContentColumn {
                            Button {
                                CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                                    store.selectedDocumentID = doc.id
                                }
                            } label: {
                                cardContent
                            }
                            .buttonStyle(CurioMobileInteractiveCardButtonStyle())
                        } else {
                            NavigationLink {
                                MobileDocumentDetailView(store: store, documentID: doc.id)
                            } label: {
                                cardContent
                            }
                            .buttonStyle(CurioMobileInteractiveCardButtonStyle())
                        }
                    }
                    .contextMenu {
                        MobileDocumentContextMenuActions(
                            store: store,
                            document: doc,
                            showsShowInCollection: false,
                            onEditDocument: { target in
                                store.inlineEditingDocumentID = target.id
                                if isSplitViewContentColumn {
                                    store.selectedDocumentID = target.id
                                } else {
                                    store.collectionsNavPath.append(.document(target.id))
                                }
                            },
                            onNewDocument: { _ in
                                prefillBarcodeQuery = nil
                                showNewDocSheet = true
                            },
                            onQuickRecipes: { quickRecipeDoc = $0 },
                            onShareDocument: { target in
                                sharePayload = MobileSharePayload(
                                    items: [store.formattedDocumentSummaryText(for: target)]
                                )
                            }
                        )
                    } preview: {
                        MobileDocumentContextPreviewCard(store: store, document: doc)
                    }
                }
                }
                if hasSummary && col.summaryPinnedToBottom {
                    MobileCollectionGalleryBentoHeader(
                        store: store,
                        collection: col,
                        documents: docs,
                        showsSubcollections: false,
                        showsSummary: true,
                        isSplitViewContentColumn: isSplitViewContentColumn,
                        onConfigureSummary: { showSummarySheet = true },
                        onOpenCharts: { store.setInlineMode(.dashboard, for: col.id) }
                    )
                }
            }
            .padding(14)
        }
        .curioMobileFluidScroll(axes: .vertical, edgeFadeLength: 24)
    }

    @ViewBuilder
    private func collectionDocumentRow(
        doc: DocumentRecord,
        col: CollectionSchema,
        fields: [FieldDefinition],
        showCollectionSubtitle: Bool,
        allowsListSwipeActions: Bool
    ) -> some View {
        let isSelectedOnPad = isSplitViewContentColumn && store.selectedDocumentID == doc.id

        Group {
            if isSplitViewContentColumn {
                Button {
                    CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                        if showCollectionSubtitle {
                            store.selectedCollectionID = doc.collectionID
                            store.selectedDocumentID = doc.id
                        } else {
                            store.selectedDocumentID = (store.selectedDocumentID == doc.id) ? nil : doc.id
                        }
                    }
                } label: {
                    HStack(spacing: 10) {
                        documentListRow(doc: doc, col: col, fields: fields, showCollectionSubtitle: showCollectionSubtitle)
                        Spacer(minLength: 4)
                        CurioAppleDisclosureChevron(isSelected: isSelectedOnPad)
                    }
                }
                .buttonStyle(CurioMobileInteractiveRowButtonStyle(showsHoverFill: !isSelectedOnPad))
                .listRowBackground(
                    isSelectedOnPad
                        ? Color.accentColor.opacity(0.13)
                        : Color(.secondarySystemGroupedBackground)
                )
            } else {
                NavigationLink {
                    MobileDocumentDetailView(store: store, documentID: doc.id)
                } label: {
                    documentListRow(doc: doc, col: col, fields: fields, showCollectionSubtitle: showCollectionSubtitle)
                }
                .hoverEffect(.highlight)
            }
        }
        .modifier(
            MobileDocumentListSwipeActionsModifier(
                isEnabled: allowsListSwipeActions,
                isPinned: doc.isFavorite,
                onTogglePin: {
                    guard allowsListSwipeActions else { return }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    store.toggleFavorite(doc.id)
                },
                onShare: {
                    guard allowsListSwipeActions else { return }
                    sharePayload = MobileSharePayload(
                        items: [store.formattedDocumentSummaryText(for: doc)]
                    )
                },
                onDelete: {
                    guard allowsListSwipeActions else { return }
                    store.deleteDocument(doc.id)
                }
            )
        )
        .contextMenu {
            MobileDocumentContextMenuActions(
                store: store,
                document: doc,
                showsShowInCollection: showCollectionSubtitle,
                onEditDocument: { target in
                    store.inlineEditingDocumentID = target.id
                    if isSplitViewContentColumn {
                        store.selectedDocumentID = target.id
                    } else {
                        store.collectionsNavPath.append(.document(target.id))
                    }
                },
                onNewDocument: { _ in
                    prefillBarcodeQuery = nil
                    showNewDocSheet = true
                },
                onQuickRecipes: { quickRecipeDoc = $0 },
                onShareDocument: { target in
                    sharePayload = MobileSharePayload(
                        items: [store.formattedDocumentSummaryText(for: target)]
                    )
                }
            )
        } preview: {
            MobileDocumentContextPreviewCard(store: store, document: doc)
        }
    }

    @ViewBuilder
    private func summarySection(col: CollectionSchema, docs: [DocumentRecord]) -> some View {
        MobileCollectionSummaryListSection(
            store: store,
            collection: col,
            documents: docs,
            onConfigureSummary: { showSummarySheet = true },
            onOpenCharts: { store.setInlineMode(.dashboard, for: col.id) }
        )
    }

    private func documentListRow(
        doc: DocumentRecord,
        col: CollectionSchema,
        fields: [FieldDefinition],
        showCollectionSubtitle: Bool = false
    ) -> some View {
        HStack(spacing: 12) {
            if let coverRef = firstVisibleCoverMediaRef(doc: doc, col: col, fields: fields) {
                MobileVaultThumbnailView(
                    store: store,
                    mediaRef: coverRef,
                    collectionID: col.id,
                    preferOriginal: false,
                    maxPixelDimension: 140
                ) { img in
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.65)
                        )
                        .fixedSize()
                } placeholder: {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color(.tertiarySystemGroupedBackground))
                        .frame(width: 48, height: 48)
                        .overlay {
                            CurioMobileBadgeIcon(systemName: col.iconName, colorHex: col.accentHex, size: 20)
                        }
                        .fixedSize()
                }
            } else if showCollectionSubtitle {
                CurioMobileBadgeIcon(systemName: col.iconName, colorHex: col.accentHex, size: 28)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(doc.primaryTitle(fields: fields))
                        .font(.body)
                        .foregroundStyle(.primary)
                        .curioSmoothFadeTruncation(fadeLength: 24)
                    if doc.isFavorite {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(Color.curioSystemIconColor(hex: CurioSemanticAccentHex.pinned, colorScheme: colorScheme))
                            .accessibilityLabel("Pinned")
                    }
                }

                CurioMobileDocumentListDetailLinesView(
                    store: store,
                    document: doc,
                    collection: col,
                    fields: fields,
                    showCollectionSubtitle: showCollectionSubtitle
                )
            }
        }
        .padding(.vertical, 3.5)
    }
}

struct MobileDocumentListSwipeActionsModifier: ViewModifier {
    let isEnabled: Bool
    let isPinned: Bool
    let onTogglePin: () -> Void
    let onShare: () -> Void
    let onDelete: () -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive, action: onDelete) {
                        Label("Delete", systemImage: "trash")
                    }

                    Button(action: onShare) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .tint(.blue)
                }
                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                    Button(action: onTogglePin) {
                        Label(isPinned ? "Unpin" : "Pin", systemImage: isPinned ? "pin.slash.fill" : "pin.fill")
                    }
                    .tint(Color(hex: "#FF9500"))
                }
        } else {
            content
        }
    }
}

private struct PadSidebarPinnedGlyph: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Image(systemName: "pin.fill")
            .font(.caption.weight(.medium))
            .foregroundStyle(Color.curioSystemIconColor(hex: CurioSemanticAccentHex.pinned, colorScheme: colorScheme))
            .frame(width: 26)
    }
}

