import CurioCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

public struct CurioiOSRootView: View {
    @Bindable var store: MobileWorkspaceStore
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var passphraseInput: String = ""
    @State private var passphraseError: Bool = false

    public init(store: MobileWorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            if horizontalSizeClass == .regular {
                PadWorkspaceRootView(store: store)
            } else {
                TabView(selection: $store.selectedTab) {
                    Tab("Collections", systemImage: "square.stack.3d.up.fill", value: 0) {
                        MobileCollectionsRootView(store: store)
                    }

                    Tab("Pinned", systemImage: "pin.fill", value: 1) {
                        MobilePinnedTabView(store: store)
                    }

                    Tab("Sync", systemImage: "qrcode.viewfinder", value: 2) {
                        MobileSyncHubView(store: store)
                    }

                    Tab("Settings", systemImage: "gearshape.fill", value: 3) {
                        MobileSettingsView(store: store)
                    }
                }
                .curioMobileSoftScrollEdges()
            }

            if let toast = store.toastMessage {
                Text(toast)
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
                    .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
                    .padding(.bottom, horizontalSizeClass == .regular ? 24 : 64)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if !store.isSceneActive && CurioPrivacyPolicy.shared.blurWhenInactive {
                ZStack {
                    Rectangle()
                        .fill(.ultraThinMaterial)
                        .ignoresSafeArea()
                    VStack(spacing: 10) {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 44))
                            .foregroundStyle(Color.accentColor)
                        Text("Curio Protected")
                            .font(.headline)
                    }
                }
            }
        }
        .animation(.spring(duration: 0.25), value: store.toastMessage)
        .sheet(isPresented: $store.showProPaywallSheet) {
            MobileProPaywallSheet(
                proStore: store.proStore,
                activeCollectionName: store.activeCollection?.name,
                activeCollectionDocCount: store.activeCollection.map { store.documents(in: $0.id).count }
            )
        }
        .alert("Unlock Protected Vault", isPresented: $store.showPassphraseUnlockSheet) {
            SecureField("Vault Passphrase or 28-character Key", text: $passphraseInput)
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
            Text("Enter your Vault Passphrase or 28-character Decryption Key.")
        }
        .alert("Incorrect Passphrase", isPresented: $passphraseError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Could not unlock with that passphrase or key.")
        }
    }
}

// MARK: - Unified iPad Split View Workspace (Sidebar + Content + Detail Across Collections, Pinned, Sync & Settings)

private struct PadWorkspaceRootView: View {
    @Bindable var store: MobileWorkspaceStore

    @State private var splitViewVisibility: NavigationSplitViewVisibility = .all
    @State private var workspaceWidth: CGFloat = 1180
    @State private var globalSearchText: String = ""
    @State private var selectedSyncPane: PadSyncDetailDestination = .overview
    @State private var selectedSettingsCategory: PadSettingsCategory = .spreadsheets

    @State private var showNewCollectionSheet: Bool = false
    @State private var newSubcollectionParentID: UUID?
    @State private var editingCollection: CollectionSchema?
    @State private var newDocTargetCollection: IdentifiedCollectionSheetTarget?
    @State private var fieldsTargetCollection: IdentifiedCollectionSheetTarget?
    @State private var editingDoc: DocumentRecord?
    @State private var quickRecipeDoc: DocumentRecord?
    @State private var sharePayload: MobileSharePayload?

    var body: some View {
        NavigationSplitView(columnVisibility: $splitViewVisibility) {
            padSidebarColumn
                .navigationTitle("Curio")
                .navigationBarTitleDisplayMode(.inline)
                .navigationSplitViewColumnWidth(min: 248, ideal: 284, max: 324)
        } content: {
            Group {
                switch store.selectedTab {
                case 1:
                    PadPinnedContentColumnView(store: store)
                case 2:
                    LinkedDevicesSyncView(
                        store: store,
                        navigationTitle: "Sync",
                        padSelection: $selectedSyncPane
                    )
                case 3:
                    PadSettingsContentColumnView(
                        store: store,
                        selection: $selectedSettingsCategory
                    )
                default:
                    if let colID = store.selectedCollectionID,
                       let col = store.collections.first(where: { $0.id == colID }) {
                        MobileCollectionDetailScreen(
                            store: store,
                            collection: col,
                            isSplitViewContentColumn: true
                        )
                    } else {
                        ContentUnavailableView("Select a Collection", systemImage: "folder")
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 304, ideal: 364, max: 432)
        } detail: {
            NavigationStack {
                switch store.selectedTab {
                case 2:
                    PadSyncDetailColumnView(store: store, selection: $selectedSyncPane)
                case 3:
                    PadSettingsDetailColumnView(store: store, category: selectedSettingsCategory)
                default:
                    if let docID = store.selectedDocumentID,
                       let doc = store.documentsByID[docID],
                       let docCol = store.collections.first(where: { $0.id == doc.collectionID }),
                       store.isCollectionAccessible(docCol) {
                        MobileDocumentDetailView(store: store, documentID: docID)
                    } else {
                        ContentUnavailableView {
                            Label("Select a Document", systemImage: "doc.text")
                        } description: {
                            Text("Choose a document from the list or create a new document.")
                        } actions: {
                            if store.selectedTab == 0,
                               let col = store.activeCollection,
                               store.isCollectionAccessible(col) {
                                Button("New document") {
                                    newDocTargetCollection = IdentifiedCollectionSheetTarget(id: col.id)
                                }
                                .buttonStyle(.borderedProminent)
                            }
                        }
                        .toolbar {
                            if store.selectedTab == 0,
                               let col = store.activeCollection,
                               store.isCollectionAccessible(col) {
                                ToolbarItem(placement: .topBarTrailing) {
                                    Button {
                                        newDocTargetCollection = IdentifiedCollectionSheetTarget(id: col.id)
                                    } label: {
                                        Image(systemName: "square.and.pencil")
                                    }
                                    .accessibilityLabel("New document")
                                }
                            }
                        }
                    }
                }
            }
            .curioMobileSoftScrollEdges()
        }
        .navigationSplitViewStyle(.balanced)
        .curioMobileSoftScrollEdges()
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
        let ftsMatches: [DocumentRecord] = {
            guard !trimmedQuery.isEmpty else { return [] }
            let ftsIDs = Set((try? store.database.searchDocumentIDsFTS(query: trimmedQuery)) ?? [])
            return store.orderedDocumentIDs.compactMap { id in
                guard let doc = store.documentsByID[id],
                      let col = store.collections.first(where: { $0.id == doc.collectionID }),
                      store.isCollectionAccessible(col) else { return nil }
                if ftsIDs.contains(id) { return doc }
                let fields = store.fields(for: col.id)
                if doc.primaryTitle(fields: fields).localizedCaseInsensitiveContains(trimmedQuery) {
                    return doc
                }
                if fields.contains(where: { store.displayString(for: $0, on: doc).localizedCaseInsensitiveContains(trimmedQuery) }) {
                    return doc
                }
                return nil
            }
        }()

        let pinnedDocs = store.pinnedDocuments
        let peers = store.syncKeyring.trustedPeers

        return List {
            if !trimmedQuery.isEmpty {
                Section {
                    if ftsMatches.isEmpty {
                        Text("No unlocked documents match \"\(trimmedQuery)\".")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(ftsMatches) { doc in
                            let col = store.collections.first(where: { $0.id == doc.collectionID })
                            let isSelected = (store.selectedTab == 0 && store.selectedDocumentID == doc.id)
                            Button {
                                store.selectedTab = 0
                                store.selectedCollectionID = doc.collectionID
                                store.selectedDocumentID = doc.id
                            } label: {
                                HStack(spacing: 10) {
                                    if let col {
                                        CurioMobileBadgeIcon(systemName: col.iconName, colorHex: col.accentHex, size: 25)
                                    }
                                    VStack(alignment: .leading, spacing: 1.5) {
                                        Text(doc.primaryTitle(fields: store.fields(for: doc.collectionID)))
                                            .font(.subheadline.weight(isSelected ? .semibold : .medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        if let col {
                                            Text(col.name)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                    }
                                    Spacer(minLength: 0)
                                }
                            }
                            .listRowBackground(padSidebarRowBackground(isSelected: isSelected))
                        }
                    }
                } header: {
                    CurioMobileSectionHeader("Documents (\(ftsMatches.count))")
                }
                .textCase(nil)
            } else {
                // Section 1: Pinned
                Section {
                    let isAllPinnedSelected = (store.selectedTab == 1)
                    Button {
                        store.selectedTab = 1
                        if let currentDocID = store.selectedDocumentID,
                           pinnedDocs.contains(where: { $0.id == currentDocID }) {
                            // Keep current pinned document selected
                        } else {
                            store.selectedDocumentID = pinnedDocs.first?.id
                        }
                    } label: {
                        HStack(spacing: 10) {
                            CurioMobileBadgeIcon(systemName: "pin.fill", colorHex: "#FF9500", size: 25)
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
                        }
                        .padding(.vertical, 1)
                    }
                    .accessibilityIdentifier("Pinned")
                    .accessibilityLabel("Pinned")
                    .listRowBackground(padSidebarRowBackground(isSelected: isAllPinnedSelected))

                    ForEach(Array(pinnedDocs.prefix(3))) { doc in
                        let isSelectedDoc = (store.selectedTab == 0 && store.selectedDocumentID == doc.id)
                        Button {
                            store.selectedTab = 0
                            store.selectedCollectionID = doc.collectionID
                            store.selectedDocumentID = doc.id
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "pin.fill")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Color(hex: "#FF9500"))
                                    .frame(width: 25)
                                Text(doc.primaryTitle(fields: store.fields(for: doc.collectionID)))
                                    .font(.subheadline.weight(isSelectedDoc ? .semibold : .regular))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 1)
                        }
                        .listRowBackground(padSidebarRowBackground(isSelected: isSelectedDoc))
                        .contextMenu {
                            MobileDocumentContextMenuActions(
                                store: store,
                                document: doc,
                                showsShowInCollection: true,
                                onEditDocument: { editingDoc = $0 },
                                onNewDocument: { colID in newDocTargetCollection = IdentifiedCollectionSheetTarget(id: colID) },
                                onQuickRecipes: { quickRecipeDoc = $0 },
                                onShareDocument: { target in
                                    sharePayload = MobileSharePayload(
                                        items: [store.formattedDocumentSummaryText(for: target), store.documentJSONString(for: target)]
                                    )
                                }
                            )
                        } preview: {
                            MobileDocumentContextPreviewCard(store: store, document: doc)
                        }
                    }
                } header: {
                    CurioMobileSectionHeader("Pinned")
                }
                .textCase(nil)

                // Section 2: Collections
                Section {
                    ForEach(store.rootCollections) { col in
                        padSidebarCollectionRow(col, indent: 0)
                        ForEach(store.subcollections(of: col.id)) { sub in
                            padSidebarCollectionRow(sub, indent: 14)
                        }
                    }
                } header: {
                    CurioMobileSectionHeader("Collections")
                }
                .textCase(nil)
            }
        }
        .listStyle(.sidebar)
        .tint(.primary)
        .curioMobileSoftScrollEdges()
        .searchable(text: $globalSearchText, placement: .sidebar, prompt: "Search")
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 8) {
                let isSyncSelected = (store.selectedTab == 2)
                Button {
                    store.selectedTab = 2
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "qrcode.viewfinder")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isSyncSelected ? Color.accentColor : .secondary)
                        Text("Sync")
                            .font(.subheadline.weight(isSyncSelected ? .semibold : .medium))
                            .foregroundStyle(isSyncSelected ? Color.accentColor : .primary)
                        if !peers.isEmpty {
                            Circle()
                                .fill(Color(hex: "#34C759"))
                                .frame(width: 6.5, height: 6.5)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8.5)
                    .background(
                        isSyncSelected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.055),
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("Sync")
                .accessibilityLabel("Sync")

                let isSettingsSelected = (store.selectedTab == 3)
                Button {
                    store.selectedTab = 3
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isSettingsSelected ? "gearshape.fill" : "gearshape")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isSettingsSelected ? Color.accentColor : .secondary)
                        Text("Settings")
                            .font(.subheadline.weight(isSettingsSelected ? .semibold : .medium))
                            .foregroundStyle(isSettingsSelected ? Color.accentColor : .primary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8.5)
                    .background(
                        isSettingsSelected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.055),
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("Settings")
                .accessibilityLabel("Settings")
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 10)
            .background(.bar)
            .overlay(alignment: .top) {
                Divider().opacity(0.5)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    newSubcollectionParentID = nil
                    showNewCollectionSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("New collection")
            }
        }
    }

    @ViewBuilder
    private func padSidebarRowBackground(isSelected: Bool) -> some View {
        if isSelected {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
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
        let isSelected = (store.selectedTab == 0 && store.selectedCollectionID == col.id)

        Button {
            store.selectedTab = 0
            store.selectedCollectionID = col.id
            if let activeDocID = store.selectedDocumentID,
               store.documentsByID[activeDocID]?.collectionID == col.id {
                // Preserve current document selection in this collection
            } else {
                store.selectedDocumentID = store.documents(in: col.id).first?.id
            }
        } label: {
            HStack(spacing: 10) {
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

                if col.isLocked && !accessible {
                    Image(systemName: "lock.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("\(count)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .padding(.vertical, 1.5)
            .padding(.leading, indent)
        }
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
                Label("New Document", systemImage: "square.and.pencil")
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
                        store.unlockedCollectionIDs.remove(col.id)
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
                store.deleteCollection(col.id)
            } label: {
                Label("Delete Collection", systemImage: "trash")
            }
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                store.deleteCollection(col.id)
            } label: {
                Label("Delete", systemImage: "trash")
            }
            Button {
                editingCollection = col
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            .tint(.blue)
        }
    }
}

private struct PadPinnedContentColumnView: View {
    @Bindable var store: MobileWorkspaceStore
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
            } else {
                List(pinned) { doc in
                    let isSelected = (store.selectedDocumentID == doc.id)
                    let col = store.collections.first(where: { $0.id == doc.collectionID })
                    Button {
                        store.selectedDocumentID = doc.id
                    } label: {
                        HStack(spacing: 12) {
                            if let col {
                                CurioMobileBadgeIcon(systemName: col.iconName, colorHex: col.accentHex, size: 30)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(doc.primaryTitle(fields: store.fields(for: doc.collectionID)))
                                    .font(.body.weight(isSelected ? .semibold : .medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                if let col {
                                    Text(col.name)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 2)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(
                        isSelected ? Color.accentColor.opacity(0.13) : Color(.secondarySystemGroupedBackground)
                    )
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            store.toggleFavorite(doc.id)
                        } label: {
                            Label("Unpin", systemImage: "pin.slash.fill")
                        }
                        .tint(Color(hex: "#FF9500"))
                    }
                    .contextMenu {
                        MobileDocumentContextMenuActions(
                            store: store,
                            document: doc,
                            showsShowInCollection: true,
                            onEditDocument: { editingDoc = $0 },
                            onNewDocument: { colID in newDocTargetCollection = IdentifiedCollectionSheetTarget(id: colID) },
                            onQuickRecipes: { quickRecipeDoc = $0 },
                            onShareDocument: { target in
                                sharePayload = MobileSharePayload(
                                    items: [store.formattedDocumentSummaryText(for: target), store.documentJSONString(for: target)]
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

private struct IdentifiedCollectionSheetTarget: Identifiable {
    let id: UUID
}

private struct MobileCollectionsRootView: View {
    @Bindable var store: MobileWorkspaceStore
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var splitViewVisibility: NavigationSplitViewVisibility = .all
    @State private var globalSearchText: String = ""
    @State private var showNewCollectionSheet: Bool = false
    @State private var newSubcollectionParentID: UUID?
    @State private var editingCollection: CollectionSchema?
    @State private var newDocTargetCollection: IdentifiedCollectionSheetTarget?
    @State private var fieldsTargetCollection: IdentifiedCollectionSheetTarget?
    @State private var editingDoc: DocumentRecord?
    @State private var quickRecipeDoc: DocumentRecord?
    @State private var sharePayload: MobileSharePayload?

    var body: some View {
        Group {
            if horizontalSizeClass == .regular {
                NavigationSplitView(columnVisibility: $splitViewVisibility) {
                    collectionsSidebarList
                        .navigationTitle("Curio")
                        .navigationSplitViewColumnWidth(min: 244, ideal: 272, max: 330)
                } content: {
                    if let colID = store.selectedCollectionID,
                       let col = store.collections.first(where: { $0.id == colID }) {
                        MobileCollectionDetailScreen(
                            store: store,
                            collection: col,
                            isSplitViewContentColumn: true
                        )
                        .navigationSplitViewColumnWidth(min: 280, ideal: 336, max: 420)
                    } else {
                        ContentUnavailableView("Select a Collection", systemImage: "folder")
                    }
                } detail: {
                    NavigationStack {
                        if let docID = store.selectedDocumentID,
                           let doc = store.documentsByID[docID],
                           let docCol = store.collections.first(where: { $0.id == doc.collectionID }),
                           store.isCollectionAccessible(docCol) {
                            MobileDocumentDetailView(store: store, documentID: docID)
                        } else {
                            ContentUnavailableView {
                                Label("Select a Document", systemImage: "doc.text")
                            } description: {
                                Text("Choose a document from the list or create a new document.")
                            } actions: {
                                if let col = store.activeCollection, store.isCollectionAccessible(col) {
                                    Button("New document") {
                                        newDocTargetCollection = IdentifiedCollectionSheetTarget(id: col.id)
                                    }
                                    .buttonStyle(.borderedProminent)
                                }
                            }
                            .toolbar {
                                if let col = store.activeCollection, store.isCollectionAccessible(col) {
                                    ToolbarItem(placement: .topBarTrailing) {
                                        Button {
                                            newDocTargetCollection = IdentifiedCollectionSheetTarget(id: col.id)
                                        } label: {
                                            Image(systemName: "square.and.pencil")
                                        }
                                        .accessibilityLabel("New document")
                                    }
                                }
                            }
                        }
                    }
                    .curioMobileSoftScrollEdges()
                }
                .navigationSplitViewStyle(.balanced)
                .curioMobileSoftScrollEdges()
            } else {
                NavigationStack(path: $store.collectionsNavPath) {
                    collectionsSidebarList
                        .navigationTitle("Curio")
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
                            }
                        }
                }
                .curioMobileSoftScrollEdges()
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
        let trimmedQuery = globalSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let ftsMatches: [DocumentRecord] = {
            guard !trimmedQuery.isEmpty else { return [] }
            let ftsIDs = Set((try? store.database.searchDocumentIDsFTS(query: trimmedQuery)) ?? [])
            return store.orderedDocumentIDs.compactMap { id in
                guard let doc = store.documentsByID[id],
                      let col = store.collections.first(where: { $0.id == doc.collectionID }),
                      store.isCollectionAccessible(col) else { return nil }
                if ftsIDs.contains(id) { return doc }
                let fields = store.fields(for: col.id)
                if doc.primaryTitle(fields: fields).localizedCaseInsensitiveContains(trimmedQuery) {
                    return doc
                }
                if fields.contains(where: { store.displayString(for: $0, on: doc).localizedCaseInsensitiveContains(trimmedQuery) }) {
                    return doc
                }
                return nil
            }
        }()

        let pinnedDocs = store.pinnedDocuments

        return List {
            if !trimmedQuery.isEmpty {
                Section {
                    if ftsMatches.isEmpty {
                        Text("No unlocked documents match \"\(trimmedQuery)\".")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(ftsMatches) { doc in
                            let col = store.collections.first(where: { $0.id == doc.collectionID })
                            sidebarDocumentRowButton(doc: doc) {
                                HStack(spacing: 10) {
                                    if let col {
                                        CurioMobileBadgeIcon(systemName: col.iconName, colorHex: col.accentHex, size: 28)
                                    }
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(doc.primaryTitle(fields: store.fields(for: doc.collectionID)))
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        if let col {
                                            Text(col.name)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                    }
                                }
                            }
                        }
                    }
                } header: {
                    CurioMobileSectionHeader("Documents (\(ftsMatches.count))")
                }
                .textCase(nil)
            } else {
                if !pinnedDocs.isEmpty {
                    Section {
                        ForEach(Array(pinnedDocs.prefix(3))) { doc in
                            let col = store.collections.first(where: { $0.id == doc.collectionID })
                            sidebarDocumentRowButton(doc: doc) {
                                pinnedHomeRowLabel(doc: doc, col: col)
                            }
                        }
                        if pinnedDocs.count > 3 {
                            Button {
                                store.selectedTab = 1
                            } label: {
                                HStack {
                                    Text("See All Pinned")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Text("\(pinnedDocs.count)")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }
                            }
                        }
                    } header: {
                        CurioMobileSectionHeader("Pinned")
                    }
                    .textCase(nil)
                }

                Section {
                    ForEach(store.rootCollections) { col in
                        collectionRow(col, indent: 0)
                        ForEach(store.subcollections(of: col.id)) { sub in
                            collectionRow(sub, indent: 18)
                        }
                    }
                } header: {
                    CurioMobileSectionHeader("Collections")
                }
                .textCase(nil)
            }
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .searchable(text: $globalSearchText, prompt: "Search")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    newSubcollectionParentID = nil
                    showNewCollectionSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("New collection")
            }
        }
    }

    @ViewBuilder
    private func sidebarDocumentRowButton<LabelContent: View>(
        doc: DocumentRecord,
        @ViewBuilder label: () -> LabelContent
    ) -> some View {
        Group {
            if horizontalSizeClass == .regular {
                Button {
                    store.selectedCollectionID = doc.collectionID
                    store.selectedDocumentID = doc.id
                } label: {
                    label()
                }
            } else {
                NavigationLink(value: MobileNavigationRoute.document(doc.id)) {
                    label()
                }
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                store.toggleFavorite(doc.id)
            } label: {
                Label(doc.isFavorite ? "Unpin" : "Pin", systemImage: doc.isFavorite ? "pin.slash.fill" : "pin.fill")
            }
            .tint(Color(hex: "#FF9500"))
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                store.deleteDocument(doc.id)
            } label: {
                Label("Delete", systemImage: "trash")
            }

            Button {
                sharePayload = MobileSharePayload(
                    items: [store.formattedDocumentSummaryText(for: doc), store.documentJSONString(for: doc)]
                )
            } label: {
                Label("Share", systemImage: "square.and.arrow.up")
            }
            .tint(.blue)
        }
        .contextMenu {
            MobileDocumentContextMenuActions(
                store: store,
                document: doc,
                showsShowInCollection: true,
                onEditDocument: { editingDoc = $0 },
                onNewDocument: { colID in newDocTargetCollection = IdentifiedCollectionSheetTarget(id: colID) },
                onQuickRecipes: { quickRecipeDoc = $0 },
                onShareDocument: { target in
                    sharePayload = MobileSharePayload(
                        items: [store.formattedDocumentSummaryText(for: target), store.documentJSONString(for: target)]
                    )
                }
            )
        } preview: {
            MobileDocumentContextPreviewCard(store: store, document: doc)
        }
    }

    @ViewBuilder
    private func pinnedHomeRowLabel(doc: DocumentRecord, col: CollectionSchema?) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "pin.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color(hex: "#FF9500"))
                .frame(width: 24)
            Text(doc.primaryTitle(fields: store.fields(for: doc.collectionID)))
                .font(.body)
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer(minLength: 8)
            if let col {
                Text(col.name)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 1)
    }

    @ViewBuilder
    private func collectionRow(_ col: CollectionSchema, indent: CGFloat) -> some View {
        let accessible = store.isCollectionAccessible(col)
        let count = store.documents(in: col.id).count
        let isSelectedOnPad = horizontalSizeClass == .regular && store.selectedCollectionID == col.id

        let rowLabel = HStack(spacing: 12) {
            CurioMobileBadgeIcon(systemName: col.iconName, colorHex: col.accentHex, size: 30)

            HStack(spacing: 6) {
                Text(col.name)
                    .font(isSelectedOnPad ? .body.weight(.semibold) : .body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if col.localOnly {
                    Image(systemName: "iphone.slash")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 8)

            if col.isLocked && !accessible {
                Image(systemName: "lock.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Text("\(count)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(.vertical, 2)
        .padding(.leading, indent)

        Group {
            if horizontalSizeClass == .regular {
                Button {
                    store.selectedCollectionID = col.id
                    if let activeDocID = store.selectedDocumentID,
                       store.documentsByID[activeDocID]?.collectionID == col.id {
                        // Keep current document selected
                    } else {
                        store.selectedDocumentID = store.documents(in: col.id).first?.id
                    }
                } label: {
                    rowLabel
                }
                .listRowBackground(
                    isSelectedOnPad
                        ? Color.accentColor.opacity(0.12)
                        : Color(.secondarySystemGroupedBackground)
                )
            } else {
                NavigationLink(value: MobileNavigationRoute.collection(col.id)) {
                    rowLabel
                }
            }
        }
        .accessibilityIdentifier("collectionRow.\(col.name)")
        .contextMenu {
            Button {
                if accessible {
                    newDocTargetCollection = IdentifiedCollectionSheetTarget(id: col.id)
                } else {
                    store.requestUnlockCollection(col)
                }
            } label: {
                Label("New Document", systemImage: "square.and.pencil")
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

            Menu {
                Button {
                    var copy = col
                    copy.shortcutsPolicy = .allowed
                    store.updateCollection(copy)
                } label: {
                    if col.shortcutsPolicy == .allowed {
                        Label("Allowed", systemImage: "checkmark")
                    } else {
                        Text("Allowed")
                    }
                }

                Button {
                    var copy = col
                    copy.shortcutsPolicy = .requireBiometrics
                    store.updateCollection(copy)
                } label: {
                    if col.shortcutsPolicy == .requireBiometrics {
                        Label("Require Face ID", systemImage: "checkmark")
                    } else {
                        Text("Require Face ID")
                    }
                }

                Button {
                    var copy = col
                    copy.shortcutsPolicy = .disabled
                    store.updateCollection(copy)
                } label: {
                    if col.shortcutsPolicy == .disabled {
                        Label("Hidden", systemImage: "checkmark")
                    } else {
                        Text("Hidden")
                    }
                }
            } label: {
                Label("Shortcuts Access", systemImage: "sparkles.rectangle.stack")
            }

            Button {
                if col.isLocked {
                    if accessible {
                        store.unlockedCollectionIDs.remove(col.id)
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
                store.deleteCollection(col.id)
            } label: {
                Label("Delete Collection", systemImage: "trash")
            }
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                store.deleteCollection(col.id)
            } label: {
                Label("Delete", systemImage: "trash")
            }
            Button {
                editingCollection = col
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            .tint(.blue)
        }
    }
}

// MARK: - Collection Detail Screen (Consistent Top Controls, List ↔ Gallery, Scoped Search, Fluid Swipes & Context Menus)

private enum MobileCollectionSearchScope: String, CaseIterable, Identifiable {
    case currentCollection = "Current Collection"
    case allCollections = "All Collections"

    var id: String { rawValue }
}

private struct MobileCollectionDetailScreen: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    var isSplitViewContentColumn: Bool = false

    @State private var searchText: String = ""
    @State private var searchScope: MobileCollectionSearchScope = .currentCollection
    @State private var viewAsGallery: Bool = false
    @State private var activeSortFieldID: UUID?
    @State private var sortAscending: Bool = true
    @State private var showNewDocSheet: Bool = false
    @State private var editingDoc: DocumentRecord?
    @State private var quickRecipeDoc: DocumentRecord?
    @State private var showCollectionQuickRecipes: Bool = false
    @State private var sharePayload: MobileSharePayload?
    @State private var prefillBarcodeQuery: String?
    @State private var showBarcodeScanner: Bool = false
    @State private var showFieldsSheet: Bool = false
    @State private var showListsSheet: Bool = false
    @State private var showSummarySheet: Bool = false
    @State private var explorerStartLayout: ViewLayoutMode?
    @State private var showEditCollectionSheet: Bool = false
    @State private var showNewSubcollectionSheet: Bool = false

    private var liveCollection: CollectionSchema {
        store.collections.first(where: { $0.id == collection.id }) ?? collection
    }

    var body: some View {
        let col = liveCollection
        let accessible = store.isCollectionAccessible(col)

        Group {
            if !accessible {
                VStack(spacing: 16) {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 48))
                        .foregroundStyle(Color(hex: col.accentHex))

                    Text("\(col.name) Is Protected")
                        .font(.title3.weight(.semibold))

                    Text("Authenticate with Face ID or your passphrase to view documents.")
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
            } else {
                unlockedCollectionBody(col)
                    .searchable(
                        text: $searchText,
                        prompt: searchScope == .currentCollection ? "Search \(col.name)" : "Search All Collections"
                    )
                    .searchScopes($searchScope) {
                        Text("Current Collection").tag(MobileCollectionSearchScope.currentCollection)
                        Text("All Collections").tag(MobileCollectionSearchScope.allCollections)
                    }
            }
        }
        .navigationTitle(col.name)
        .navigationBarTitleDisplayMode(isSplitViewContentColumn ? .inline : .automatic)
        .onAppear {
            store.selectedCollectionID = col.id
            if col.defaultLayout == .grid && !isSplitViewContentColumn {
                viewAsGallery = true
            }
            if let pending = store.pendingExplorerLayout {
                explorerStartLayout = pending
                store.pendingExplorerLayout = nil
            }
        }
        .onChange(of: collection.id) { _, newID in
            if let switched = store.collections.first(where: { $0.id == newID }) {
                viewAsGallery = !isSplitViewContentColumn && (switched.defaultLayout == .grid)
            }
        }
        .onChange(of: store.pendingExplorerLayout) { _, newLayout in
            if let newLayout {
                explorerStartLayout = newLayout
                store.pendingExplorerLayout = nil
            }
        }
        .toolbar {
            if accessible {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if col.autoFillEnabled {
                        Button {
                            showBarcodeScanner = true
                        } label: {
                            Image(systemName: "barcode.viewfinder")
                        }
                        .accessibilityLabel("Scan Barcode")
                    }

                    Button {
                        prefillBarcodeQuery = nil
                        showNewDocSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("New document")

                    if !isSplitViewContentColumn {
                        Button {
                            if let exported = store.exportCollectionTable(collectionID: col.id, format: .markdownTable) {
                                sharePayload = MobileSharePayload(items: [exported.content])
                            }
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .accessibilityLabel("Share")
                    }

                    Menu {
                        Button {
                            withAnimation(.spring(duration: 0.25)) {
                                viewAsGallery.toggle()
                            }
                        } label: {
                            Label(
                                viewAsGallery ? "View as List" : "View as Gallery",
                                systemImage: viewAsGallery ? "list.bullet" : "square.grid.2x2"
                            )
                        }

                        if isSplitViewContentColumn {
                            Button {
                                if let exported = store.exportCollectionTable(collectionID: col.id, format: .markdownTable) {
                                    sharePayload = MobileSharePayload(items: [exported.content])
                                }
                            } label: {
                                Label("Share Collection…", systemImage: "square.and.arrow.up")
                            }
                        }

                        Menu {
                            Button {
                                activeSortFieldID = nil
                            } label: {
                                HStack {
                                    Text("Default Order")
                                    if activeSortFieldID == nil {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                            Divider()
                            ForEach(store.fields(for: col.id).filter { $0.kind != .image && $0.kind != .secret }) { f in
                                Button {
                                    if activeSortFieldID == f.id {
                                        sortAscending.toggle()
                                    } else {
                                        activeSortFieldID = f.id
                                        sortAscending = true
                                    }
                                } label: {
                                    HStack {
                                        Text(f.name)
                                        if activeSortFieldID == f.id {
                                            Image(systemName: sortAscending ? "chevron.up" : "chevron.down")
                                        }
                                    }
                                }
                            }
                        } label: {
                            Label("Sort By", systemImage: "arrow.up.arrow.down")
                        }

                        Divider()

                        Button {
                            explorerStartLayout = col.defaultLayout
                        } label: {
                            Label("Explorer", systemImage: "tablecells")
                        }

                        Button {
                            explorerStartLayout = .charts
                        } label: {
                            Label("Charts", systemImage: "chart.bar.xaxis")
                        }

                        Button {
                            showFieldsSheet = true
                        } label: {
                            Label("Fields", systemImage: "slider.horizontal.3")
                        }

                        Button {
                            showListsSheet = true
                        } label: {
                            Label("Lists", systemImage: "list.bullet.rectangle")
                        }

                        Button {
                            showSummarySheet = true
                        } label: {
                            Label("Summary", systemImage: "sum")
                        }

                        Button {
                            showCollectionQuickRecipes = true
                        } label: {
                            Label("Quick Recipes", systemImage: "wand.and.stars")
                        }

                        Divider()

                        Button {
                            showEditCollectionSheet = true
                        } label: {
                            Label("Edit collection", systemImage: "pencil")
                        }

                        Button {
                            showNewSubcollectionSheet = true
                        } label: {
                            Label("New Sub-collection", systemImage: "folder.badge.plus")
                        }

                        if col.isLocked {
                            Button {
                                store.lockAllProtectedCollections()
                            } label: {
                                Label("Lock", systemImage: "lock.fill")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Collection Options")
                }
            }
        }
        .sheet(isPresented: $showNewDocSheet) {
            MobileDocumentEditorSheet(
                store: store,
                collectionID: col.id,
                prefillCatalogQuery: prefillBarcodeQuery
            )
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
        .sheet(item: $sharePayload) { payload in
            MobileActivityShareSheet(payload: payload)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showBarcodeScanner) {
            CameraScannerSheet(mode: .catalogBarcode) { code in
                prefillBarcodeQuery = code
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    showNewDocSheet = true
                }
            }
        }
        .sheet(isPresented: $showFieldsSheet) {
            MobileFieldsManagerSheet(store: store, collectionID: col.id)
        }
        .sheet(isPresented: $showListsSheet) {
            NavigationStack {
                MobileListsManagerView(store: store, showsDoneButton: true)
            }
        }
        .sheet(isPresented: $showSummarySheet) {
            MobileSummaryConfigSheet(store: store, collectionID: col.id)
        }
        .sheet(
            isPresented: Binding(
                get: { explorerStartLayout != nil },
                set: { if !$0 { explorerStartLayout = nil } }
            )
        ) {
            MobileCollectionExplorerSheet(
                store: store,
                collectionID: col.id,
                initialLayout: explorerStartLayout ?? .table
            )
            .presentationSizing(.page)
        }
        .sheet(isPresented: $showEditCollectionSheet) {
            MobileNewCollectionSheet(store: store, editingCollection: col)
        }
        .sheet(isPresented: $showNewSubcollectionSheet) {
            MobileNewCollectionSheet(store: store, editingCollection: nil, initialParentID: col.id)
        }
    }

    private func documentMatchesQuery(_ doc: DocumentRecord, fields: [FieldDefinition], query: String) -> Bool {
        if doc.primaryTitle(fields: fields).localizedCaseInsensitiveContains(query) { return true }
        if doc.shortID.localizedCaseInsensitiveContains(query) { return true }
        return fields.contains { f in
            store.displayString(for: f, on: doc).localizedCaseInsensitiveContains(query)
        }
    }

    @ViewBuilder
    private func unlockedCollectionBody(_ col: CollectionSchema) -> some View {
        let fields = store.fields(for: col.id)
        let rawDocs = store.documents(in: col.id)
        let trimmedQuery = searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        let filteredDocs: [DocumentRecord] = {
            let subset = trimmedQuery.isEmpty ? rawDocs : rawDocs.filter { doc in
                documentMatchesQuery(doc, fields: fields, query: trimmedQuery)
            }
            guard let sortID = activeSortFieldID,
                  let sf = fields.first(where: { $0.id == sortID }) else {
                return subset
            }
            return subset.sorted { lhs, rhs in
                let cmp = store.compareDocuments(lhs, rhs, by: sf)
                return sortAscending ? (cmp != .orderedDescending) : (cmp == .orderedDescending)
            }
        }()

        let otherCollectionMatches: [DocumentRecord] = {
            guard !trimmedQuery.isEmpty, searchScope == .allCollections else { return [] }
            let ftsHits = Set((try? store.database.searchDocumentIDsFTS(query: trimmedQuery)) ?? [])
            return store.orderedDocumentIDs.compactMap { id in
                guard let doc = store.documentsByID[id],
                      doc.collectionID != col.id,
                      let docCol = store.collections.first(where: { $0.id == doc.collectionID }),
                      store.isCollectionAccessible(docCol) else { return nil }
                if ftsHits.contains(id) { return doc }
                let docFields = store.fields(for: docCol.id)
                return documentMatchesQuery(doc, fields: docFields, query: trimmedQuery) ? doc : nil
            }
        }()

        if filteredDocs.isEmpty && otherCollectionMatches.isEmpty {
            ContentUnavailableView {
                Label(trimmedQuery.isEmpty ? "No documents" : "No Matches", systemImage: col.iconName)
            } description: {
                Text(trimmedQuery.isEmpty ? "Tap + to create a document." : "Try a different search or switch to All Collections.")
            } actions: {
                if trimmedQuery.isEmpty {
                    Button("New document") {
                        prefillBarcodeQuery = nil
                        showNewDocSheet = true
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        } else if viewAsGallery && otherCollectionMatches.isEmpty {
            inlineGalleryBody(col: col, fields: fields, docs: filteredDocs)
        } else {
            let hasSummary = col.showSummaryRibbon && (col.showItemCountInSummary || !col.summaryEntries.isEmpty)

            List {
                if hasSummary && !col.summaryPinnedToBottom && !filteredDocs.isEmpty {
                    summarySection(col: col, docs: filteredDocs)
                }

                if !filteredDocs.isEmpty {
                    Section {
                        ForEach(filteredDocs) { doc in
                            collectionDocumentRow(
                                doc: doc,
                                col: col,
                                fields: fields,
                                showCollectionSubtitle: false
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
                                    showCollectionSubtitle: true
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

    private func firstVisibleCoverImage(
        doc: DocumentRecord,
        col: CollectionSchema,
        fields: [FieldDefinition]
    ) -> UIImage? {
        let activeFields = fields.filter { store.isFieldConditionallyVisible($0, on: doc) }
        if let cf = activeFields.first(where: \.isCoverImage) ?? activeFields.first(where: { $0.kind == .image }),
           case .media(let ref) = doc.values[cf.id],
           let img = store.loadUIImage(for: ref, in: col.id, preferOriginal: false) {
            return img
        }
        if let gf = activeFields.first(where: { $0.kind == .group && $0.configuration.groupItemKind == .image }) {
            for item in gf.normalizedGroupItems(from: doc.values[gf.id]) {
                if case .media(let ref) = item,
                   let img = store.loadUIImage(for: ref, in: col.id, preferOriginal: false) {
                    return img
                }
            }
        }
        return nil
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
        let minCardW: CGFloat = isSplitViewContentColumn ? 136 : 156
        let coverH: CGFloat = isSplitViewContentColumn ? 116 : 146

        ScrollView {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: minCardW, maximum: 220), spacing: 12)],
                spacing: 12
            ) {
                ForEach(docs) { doc in
                    let isSelected = isSplitViewContentColumn && store.selectedDocumentID == doc.id
                    let subField = fields.first(where: {
                        !$0.isPrimaryTitle
                            && $0.showInList
                            && $0.kind != .image
                            && $0.kind != .secret
                            && !($0.kind == .group && $0.configuration.groupItemKind == .secret)
                            && store.isFieldConditionallyVisible($0, on: doc)
                    })
                    let cardContent = VStack(alignment: .leading, spacing: 8) {
                        if let img = firstVisibleCoverImage(doc: doc, col: col, fields: fields) {
                            Color.clear
                                .frame(height: coverH)
                                .frame(maxWidth: .infinity)
                                .overlay {
                                    GeometryReader { proxy in
                                        let w = max(1, proxy.size.width)
                                        let h = max(1, proxy.size.height)
                                        let imgAspect = max(1, img.size.width) / max(1, img.size.height)
                                        let slotAspect = w / h
                                        if abs(imgAspect - slotAspect) / max(slotAspect, 0.01) <= 0.12 {
                                            Image(uiImage: img)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: w, height: h)
                                        } else {
                                            ZStack {
                                                Image(uiImage: img)
                                                    .resizable()
                                                    .scaledToFill()
                                                    .frame(width: w, height: h)
                                                    .blur(radius: 20)
                                                    .opacity(0.28)
                                                    .clipped()
                                                let fitted = Self.fittedMobileThumbSize(
                                                    for: img.size,
                                                    maxWidth: max(24, w - 16),
                                                    maxHeight: max(24, h - 12)
                                                )
                                                Image(uiImage: img)
                                                    .resizable()
                                                    .frame(width: fitted.width, height: fitted.height)
                                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                                    .shadow(color: .black.opacity(0.14), radius: 4, x: 0, y: 2)
                                            }
                                            .frame(width: w, height: h)
                                        }
                                    }
                                }
                                .clipped()
                        } else {
                            ZStack {
                                Color(hex: col.accentHex).opacity(0.14)
                                Image(systemName: col.iconName)
                                    .font(.title2)
                                    .foregroundStyle(Color(hex: col.accentHex))
                            }
                            .frame(height: 104)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 4) {
                                Text(doc.primaryTitle(fields: fields))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                                if doc.isFavorite {
                                    Image(systemName: "pin.fill")
                                        .font(.caption2)
                                        .foregroundStyle(Color(hex: "#FF9500"))
                                }
                            }
                            if let sf = subField {
                                let s = store.displayString(for: sf, on: doc)
                                if !s.isEmpty {
                                    Text(s)
                                        .font(.caption)
                                        .foregroundStyle(Self.isMobileRelatedDocField(sf) ? Color.accentColor : Color.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.bottom, 10)
                    }
                    .background(
                        Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                    Group {
                        if isSplitViewContentColumn {
                            Button {
                                store.selectedDocumentID = doc.id
                            } label: {
                                cardContent
                            }
                            .buttonStyle(.plain)
                        } else {
                            NavigationLink {
                                MobileDocumentDetailView(store: store, documentID: doc.id)
                            } label: {
                                cardContent
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .contextMenu {
                        MobileDocumentContextMenuActions(
                            store: store,
                            document: doc,
                            showsShowInCollection: false,
                            onEditDocument: { editingDoc = $0 },
                            onNewDocument: { _ in
                                prefillBarcodeQuery = nil
                                showNewDocSheet = true
                            },
                            onQuickRecipes: { quickRecipeDoc = $0 },
                            onShareDocument: { target in
                                sharePayload = MobileSharePayload(
                                    items: [store.formattedDocumentSummaryText(for: target), store.documentJSONString(for: target)]
                                )
                            }
                        )
                    } preview: {
                        MobileDocumentContextPreviewCard(store: store, document: doc)
                    }
                }
            }
            .padding(14)
        }
        .curioMobileFluidScroll(axes: .vertical, edgeFadeLength: 24)
        .background(Color(.systemGroupedBackground))
    }

    @ViewBuilder
    private func collectionDocumentRow(
        doc: DocumentRecord,
        col: CollectionSchema,
        fields: [FieldDefinition],
        showCollectionSubtitle: Bool
    ) -> some View {
        let isSelectedOnPad = isSplitViewContentColumn && store.selectedDocumentID == doc.id

        Group {
            if isSplitViewContentColumn {
                Button {
                    if showCollectionSubtitle {
                        store.selectedCollectionID = doc.collectionID
                    }
                    store.selectedDocumentID = doc.id
                } label: {
                    documentListRow(doc: doc, col: col, fields: fields, showCollectionSubtitle: showCollectionSubtitle)
                }
                .buttonStyle(.plain)
                .listRowBackground(
                    isSelectedOnPad
                        ? Color.accentColor.opacity(0.12)
                        : Color(.secondarySystemGroupedBackground)
                )
            } else {
                NavigationLink {
                    MobileDocumentDetailView(store: store, documentID: doc.id)
                } label: {
                    documentListRow(doc: doc, col: col, fields: fields, showCollectionSubtitle: showCollectionSubtitle)
                }
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                store.deleteDocument(doc.id)
            } label: {
                Label("Delete", systemImage: "trash")
            }

            Button {
                sharePayload = MobileSharePayload(
                    items: [store.formattedDocumentSummaryText(for: doc), store.documentJSONString(for: doc)]
                )
            } label: {
                Label("Share", systemImage: "square.and.arrow.up")
            }
            .tint(.blue)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                store.toggleFavorite(doc.id)
            } label: {
                Label(doc.isFavorite ? "Unpin" : "Pin", systemImage: doc.isFavorite ? "pin.slash.fill" : "pin.fill")
            }
            .tint(Color(hex: "#FF9500"))
        }
        .contextMenu {
            MobileDocumentContextMenuActions(
                store: store,
                document: doc,
                showsShowInCollection: showCollectionSubtitle,
                onEditDocument: { editingDoc = $0 },
                onNewDocument: { _ in
                    prefillBarcodeQuery = nil
                    showNewDocSheet = true
                },
                onQuickRecipes: { quickRecipeDoc = $0 },
                onShareDocument: { target in
                    sharePayload = MobileSharePayload(
                        items: [store.formattedDocumentSummaryText(for: target), store.documentJSONString(for: target)]
                    )
                }
            )
        } preview: {
            MobileDocumentContextPreviewCard(store: store, document: doc)
        }
    }

    @ViewBuilder
    private func summarySection(col: CollectionSchema, docs: [DocumentRecord]) -> some View {
        let metrics: [(label: String, value: String)] = {
            var items: [(String, String)] = []
            for entry in col.summaryEntries {
                let label: String = {
                    if !entry.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        return entry.title
                    }
                    if let fid = entry.fieldID,
                       let f = store.fields(for: col.id).first(where: { $0.id == fid }) {
                        return "\(f.name) (\(entry.function.displayName))"
                    }
                    return entry.function.displayName
                }()
                items.append((label, store.evaluateSummaryEntry(entry, in: col, documents: docs)))
            }
            if col.showItemCountInSummary && items.isEmpty {
                items.append(("Documents", "\(docs.count)"))
            }
            return items
        }()

        Section {
            if metrics.count >= 2 {
                VStack(alignment: .leading, spacing: 10) {
                    LazyVGrid(
                        columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                        alignment: .leading,
                        spacing: 8
                    ) {
                        ForEach(Array(metrics.enumerated()), id: \.offset) { _, metric in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(metric.label)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                Text(metric.value)
                                    .font(.subheadline.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(
                                Color(.tertiarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                        }
                    }

                    HStack(spacing: 8) {
                        if col.showItemCountInSummary {
                            Text("\(docs.count) \(docs.count == 1 ? "document" : "documents")")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            explorerStartLayout = .charts
                        } label: {
                            Label("Explore Charts", systemImage: "chart.bar.xaxis")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            } else {
                ForEach(Array(metrics.enumerated()), id: \.offset) { _, metric in
                    LabeledContent(metric.label) {
                        Text(metric.value)
                            .fontWeight(.semibold)
                            .monospacedDigit()
                    }
                }
            }
        } header: {
            CurioMobileSectionHeader("Summary")
        }
        .textCase(nil)
    }

    private func documentListRow(
        doc: DocumentRecord,
        col: CollectionSchema,
        fields: [FieldDefinition],
        showCollectionSubtitle: Bool = false
    ) -> some View {
        let detailFields = fields.filter {
            !$0.isPrimaryTitle
                && $0.showInList
                && $0.kind != .image
                && $0.kind != .secret
                && !($0.kind == .group && $0.configuration.groupItemKind == .secret)
                && store.isFieldConditionallyVisible($0, on: doc)
        }.prefix(3)

        return HStack(spacing: 12) {
            if let img = firstVisibleCoverImage(doc: doc, col: col, fields: fields) {
                let thumbSize = Self.fittedMobileThumbSize(for: img.size, maxWidth: 38, maxHeight: 38)
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color(.tertiarySystemGroupedBackground))
                    Image(uiImage: img)
                        .resizable()
                        .frame(width: thumbSize.width, height: thumbSize.height)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .frame(width: 50, height: 50)
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.65)
                )
                .fixedSize()
            } else if showCollectionSubtitle {
                CurioMobileBadgeIcon(systemName: col.iconName, colorHex: col.accentHex, size: 28)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(doc.primaryTitle(fields: fields))
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if doc.isFavorite {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(Color(hex: "#FF9500"))
                    }
                }

                let detailSegments = detailFields.compactMap { f -> (caption: String?, value: String, isLink: Bool)? in
                    let s = store.displayString(for: f, on: doc)
                    if s.isEmpty && f.configuration.hideIfEmptyInList { return nil }
                    guard !s.isEmpty else { return nil }
                    return (
                        caption: f.configuration.showCaptionInList ? f.name : nil,
                        value: s,
                        isLink: Self.isMobileRelatedDocField(f)
                    )
                }

                if showCollectionSubtitle || !detailSegments.isEmpty {
                    let allowWrap = !showCollectionSubtitle && detailFields.contains {
                        $0.configuration.multipleLinesInList || Self.isMobileRelatedDocField($0)
                    }
                    let combinedText: Text = {
                        var acc: Text?
                        if showCollectionSubtitle {
                            acc = Text(col.name).foregroundStyle(.secondary)
                        }
                        for seg in detailSegments {
                            if let existing = acc {
                                acc = existing + Text(" • ").foregroundStyle(.secondary)
                            }
                            var piece = Text("")
                            if let cap = seg.caption {
                                piece = Text("\(cap): ").foregroundStyle(.secondary)
                            }
                            let valPiece = Text(seg.value)
                                .foregroundStyle(seg.isLink ? Color.accentColor : Color.secondary)
                            let merged = seg.caption != nil ? (piece + valPiece) : valPiece
                            acc = (acc.map { $0 + merged } ?? merged)
                        }
                        return acc ?? Text("")
                    }()
                    combinedText
                        .font(.footnote)
                        .lineLimit(allowWrap ? 2 : 1)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Tab 2: Pinned Documents View

private struct MobilePinnedTabView: View {
    @Bindable var store: MobileWorkspaceStore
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

        return NavigationStack {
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
                } else {
                    List(pinned) { doc in
                        NavigationLink {
                            MobileDocumentDetailView(store: store, documentID: doc.id)
                        } label: {
                            let col = store.collections.first(where: { $0.id == doc.collectionID })
                            HStack(spacing: 12) {
                                if let col {
                                    CurioMobileBadgeIcon(systemName: col.iconName, colorHex: col.accentHex, size: 28)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(doc.primaryTitle(fields: store.fields(for: doc.collectionID)))
                                        .font(.body.weight(.medium))
                                        .lineLimit(1)
                                    if let col {
                                        Text(col.name)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                store.toggleFavorite(doc.id)
                            } label: {
                                Label("Unpin", systemImage: "pin.slash.fill")
                            }
                            .tint(Color(hex: "#FF9500"))
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                store.deleteDocument(doc.id)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }

                            Button {
                                sharePayload = MobileSharePayload(
                                    items: [store.formattedDocumentSummaryText(for: doc), store.documentJSONString(for: doc)]
                                )
                            } label: {
                                Label("Share", systemImage: "square.and.arrow.up")
                            }
                            .tint(.blue)
                        }
                        .contextMenu {
                            MobileDocumentContextMenuActions(
                                store: store,
                                document: doc,
                                showsShowInCollection: true,
                                onEditDocument: { editingDoc = $0 },
                                onNewDocument: { colID in newDocTargetCollection = IdentifiedCollectionSheetTarget(id: colID) },
                                onQuickRecipes: { quickRecipeDoc = $0 },
                                onShareDocument: { target in
                                    sharePayload = MobileSharePayload(
                                        items: [store.formattedDocumentSummaryText(for: target), store.documentJSONString(for: target)]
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
            .searchable(text: $searchText, prompt: "Search Pinned")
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
}

// MARK: - New collection / Edit collection Sheet (1:1 Mac Verbiage & Low-Density)

private struct MobileNewCollectionSheet: View {
    @Bindable var store: MobileWorkspaceStore
    let editingCollection: CollectionSchema?
    @Environment(\.dismiss) private var dismiss

    @State private var selectedBlueprint: CollectionTemplateBlueprint?
    @State private var showFormStep: Bool
    @State private var showCSVImporter: Bool = false
    @State private var name: String
    @State private var iconName: String
    @State private var accentHex: String
    @State private var parentID: UUID?
    @State private var isLocked: Bool
    @State private var localOnly: Bool
    @State private var autoFillEnabled: Bool
    @State private var catalogCategory: CatalogCategory
    @State private var groupingMode: CollectionGroupingMode
    @State private var shortcutsPolicy: CollectionShortcutsPolicy
    @State private var itemSingularName: String
    @State private var itemPluralName: String

    private let iconChoices = [
        "folder.fill", "book.fill", "film.fill", "opticaldisc.fill", "creditcard.fill",
        "shippingbox.fill", "wineglass.fill", "gamecontroller.fill", "lock.shield.fill", "star.fill"
    ]
    private let colorChoices = [
        "#007AFF", "#5856D6", "#AF52DE", "#FF2D55", "#FF3B30",
        "#FF9500", "#FFCC00", "#34C759", "#00C7BE", "#8E8E93"
    ]

    init(
        store: MobileWorkspaceStore,
        editingCollection: CollectionSchema?,
        initialParentID: UUID? = nil
    ) {
        self.store = store
        self.editingCollection = editingCollection
        if let col = editingCollection {
            _showFormStep = State(initialValue: true)
            _name = State(initialValue: col.name)
            _iconName = State(initialValue: col.iconName)
            _accentHex = State(initialValue: col.accentHex)
            _parentID = State(initialValue: col.parentID)
            _isLocked = State(initialValue: col.isLocked)
            _localOnly = State(initialValue: col.localOnly)
            _autoFillEnabled = State(initialValue: col.autoFillEnabled)
            _catalogCategory = State(initialValue: col.catalogCategory)
            _groupingMode = State(initialValue: col.groupingMode)
            _shortcutsPolicy = State(initialValue: col.shortcutsPolicy)
            _itemSingularName = State(initialValue: col.itemSingularName ?? "")
            _itemPluralName = State(initialValue: col.itemPluralName ?? "")
        } else {
            _showFormStep = State(initialValue: false)
            _name = State(initialValue: "")
            _iconName = State(initialValue: "folder.fill")
            _accentHex = State(initialValue: "#007AFF")
            _parentID = State(initialValue: initialParentID)
            _isLocked = State(initialValue: false)
            _localOnly = State(initialValue: false)
            _autoFillEnabled = State(initialValue: false)
            _catalogCategory = State(initialValue: .books)
            _groupingMode = State(initialValue: .dividers)
            _shortcutsPolicy = State(initialValue: .allowed)
            _itemSingularName = State(initialValue: "")
            _itemPluralName = State(initialValue: "")
        }
    }

    var body: some View {
        NavigationStack {
            if !showFormStep {
                List {
                    Section {
                        Button {
                            selectedBlueprint = nil
                            name = ""
                            showFormStep = true
                        } label: {
                            HStack(spacing: 12) {
                                CurioMobileBadgeIcon(systemName: "plus", colorHex: "#007AFF")
                                Text("Custom")
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }

                        Button {
                            showCSVImporter = true
                        } label: {
                            HStack(spacing: 12) {
                                CurioMobileBadgeIcon(systemName: "tablecells.fill", colorHex: "#34C759")
                                Text("Import CSV")
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }

                    Section {
                        ForEach(BuiltInTemplates.all) { bp in
                            Button {
                                selectedBlueprint = bp
                                name = bp.name
                                iconName = bp.iconName
                                accentHex = bp.accentHex
                                autoFillEnabled = true
                                showFormStep = true
                            } label: {
                                HStack(spacing: 12) {
                                    CurioMobileBadgeIcon(systemName: bp.iconName, colorHex: bp.accentHex)
                                    Text(bp.name)
                                        .font(.body)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                }
                            }
                        }
                    } header: {
                        CurioMobileSectionHeader("Templates")
                    }
                    .textCase(nil)
                }
                .listStyle(.insetGrouped)
                .curioMobileListEdgeBlur()
                .navigationTitle("New collection")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                }
                .fileImporter(
                    isPresented: $showCSVImporter,
                    allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .plainText],
                    allowsMultipleSelection: false
                ) { res in
                    if case .success(let urls) = res, let url = urls.first {
                        if store.importCSVFile(from: url) != nil {
                            dismiss()
                        }
                    }
                }
            } else {
                let previewName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? (selectedBlueprint?.name ?? "Untitled Collection")
                    : name
                let inferredUnit = CollectionUnitInflector.inferUnit(
                    collectionName: previewName,
                    catalogCategory: autoFillEnabled ? catalogCategory : nil
                )

                Form {
                    Section {
                        TextField("Name", text: $name)

                        Picker("Location", selection: $parentID) {
                            Text("Root").tag(UUID?.none)
                            ForEach(store.collections.filter { $0.id != editingCollection?.id }) { cand in
                                Text(cand.name).tag(UUID?.some(cand.id))
                            }
                        }
                    }

                    Section {
                        LabeledContent("Singular") {
                            TextField(inferredUnit.singular, text: $itemSingularName)
                                .multilineTextAlignment(.trailing)
                                .textInputAutocapitalization(.never)
                        }
                        LabeledContent("Plural") {
                            TextField(inferredUnit.plural, text: $itemPluralName)
                                .multilineTextAlignment(.trailing)
                                .textInputAutocapitalization(.never)
                        }
                    } header: {
                        CurioMobileSectionHeader("Item Unit")
                    } footer: {
                        Text("Used in Charts and analytics (auto-detected as “\(inferredUnit.singular)” / “\(inferredUnit.plural)” when left blank).")
                    }
                    .textCase(nil)

                    Section {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(iconChoices, id: \.self) { sym in
                                    Button {
                                        iconName = sym
                                    } label: {
                                        Image(systemName: sym)
                                            .font(.headline)
                                            .foregroundStyle(iconName == sym ? .white : .primary)
                                            .frame(width: 38, height: 38)
                                            .background(
                                                iconName == sym ? Color(hex: accentHex) : Color(.tertiarySystemGroupedBackground),
                                                in: Circle()
                                            )
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Icon \(sym.replacingOccurrences(of: ".fill", with: ""))")
                                    .accessibilityAddTraits(iconName == sym ? .isSelected : [])
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 18)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(colorChoices, id: \.self) { hex in
                                    Button {
                                        accentHex = hex
                                    } label: {
                                        ZStack {
                                            Circle()
                                                .fill(Color(hex: hex))
                                                .frame(width: 30, height: 30)
                                            if accentHex.caseInsensitiveCompare(hex) == .orderedSame {
                                                Image(systemName: "checkmark")
                                                    .font(.caption.weight(.bold))
                                                    .foregroundStyle(.white)
                                            }
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Accent color \(hex)")
                                    .accessibilityAddTraits(accentHex.caseInsensitiveCompare(hex) == .orderedSame ? .isSelected : [])
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 18)
                    } header: {
                        CurioMobileSectionHeader("Icon")
                    }
                    .textCase(nil)

                    Section {
                        Toggle("Protect with password / Face ID", isOn: $isLocked)
                        Toggle("Keep on this device only", isOn: $localOnly)

                        Picker("Shortcuts Access", selection: $shortcutsPolicy) {
                            Text("Allowed").tag(CollectionShortcutsPolicy.allowed)
                            Text("Require Face ID").tag(CollectionShortcutsPolicy.requireBiometrics)
                            Text("Hidden").tag(CollectionShortcutsPolicy.disabled)
                        }

                        if let existing = editingCollection {
                            Button {
                                UIPasteboard.general.string = existing.shortcutsAliasCode
                                store.showToast("Copied \(existing.shortcutsAliasCode)")
                            } label: {
                                LabeledContent("Shortcuts Blind Alias") {
                                    HStack(spacing: 6) {
                                        Text(existing.shortcutsAliasCode)
                                            .font(.system(.footnote, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                        Image(systemName: "doc.on.doc")
                                            .font(.caption)
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }
                            }
                            .foregroundStyle(.primary)
                        }
                    }

                    Section {
                        Toggle("Auto fill from online catalog", isOn: $autoFillEnabled)
                        if autoFillEnabled {
                            Picker("Catalog source", selection: $catalogCategory) {
                                ForEach(CatalogCategory.allCases) { cat in
                                    Text(cat.displayName).tag(cat)
                                }
                            }
                        }
                    }

                    Section {
                        Picker("Grouping", selection: $groupingMode) {
                            ForEach(CollectionGroupingMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }
                    }
                }
                .curioMobileListEdgeBlur()
                .navigationTitle(editingCollection != nil ? "Edit collection" : "New collection")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        if editingCollection == nil {
                            Button("Back") {
                                showFormStep = false
                            }
                        } else {
                            Button("Cancel") { dismiss() }
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        MobileInfoGuideButton(
                            title: "Collection Options",
                            summary: "Customize how documents in this collection are organized, protected, and synced.",
                            steps: [
                                ("Protect with password / Face ID", "Encrypts every document and media attachment in this collection on disk with AES-256-GCM and hides it from search until unlocked."),
                                ("Keep on this device only", "Excludes this collection from multi-device QR sync so sensitive local collections never leave this device."),
                                ("Shortcuts Access", "Choose Allowed, Require Face ID, or Hidden — and use the opaque CUR-XXXX Blind Alias so iCloud Shortcuts never see your collection name."),
                                ("Auto fill from online catalog", "Enables title and ISBN/barcode lookups from public catalogs when adding or editing documents."),
                                ("Grouping", "Choose Dividers for clean card breaks or Sections to show named section headers above field groups.")
                            ]
                        )
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(editingCollection != nil ? "Save" : "Create") {
                            saveCollection()
                        }
                        .fontWeight(.semibold)
                    }
                }
            }
        }
    }

    private func saveCollection() {
        let cleanedSingular = itemSingularName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedPlural = itemPluralName.trimmingCharacters(in: .whitespacesAndNewlines)
        if var existing = editingCollection {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            existing.name = trimmed.isEmpty ? existing.name : trimmed
            existing.iconName = iconName
            existing.accentHex = accentHex
            existing.parentID = parentID
            existing.isLocked = isLocked
            existing.localOnly = localOnly
            existing.autoFillEnabled = autoFillEnabled
            existing.catalogCategory = catalogCategory
            existing.groupingMode = groupingMode
            existing.shortcutsPolicy = shortcutsPolicy
            existing.itemSingularName = cleanedSingular.isEmpty ? nil : cleanedSingular
            existing.itemPluralName = cleanedPlural.isEmpty ? nil : cleanedPlural
            store.updateCollection(existing)
            dismiss()
        } else {
            _ = store.createCollection(
                blueprint: selectedBlueprint,
                name: name,
                iconName: iconName,
                accentHex: accentHex,
                parentID: parentID,
                isLocked: isLocked,
                localOnly: localOnly,
                autoFillEnabled: autoFillEnabled,
                catalogCategory: catalogCategory,
                groupingMode: groupingMode,
                shortcutsPolicy: shortcutsPolicy,
                itemSingularName: cleanedSingular.isEmpty ? nil : cleanedSingular,
                itemPluralName: cleanedPlural.isEmpty ? nil : cleanedPlural
            )
            dismiss()
        }
    }
}
