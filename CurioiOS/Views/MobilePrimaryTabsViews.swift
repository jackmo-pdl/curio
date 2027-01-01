import CurioCore
import SwiftUI
import UIKit

// MARK: - Shared Navigation Route Destination Registration (Home, Collections & Notes Tabs)

extension View {
    func curioMobileRouteDestinations(store: MobileWorkspaceStore) -> some View {
        navigationDestination(for: MobileNavigationRoute.self) { route in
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

// MARK: - Slot 2 Primary Tab: Decluttered `Collections` Database Directory

struct MobileCollectionsDatabaseTabView: View {
    @Bindable var store: MobileWorkspaceStore

    @AppStorage("curio.mobile.collectionsTabLayout") private var rawLayoutMode: String = MobileHomeCollectionsLayoutMode.bento.rawValue
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var bentoIconSize: CGFloat = 24

    @State private var filterText: String = ""
    @State private var showNewCollectionSheet: Bool = false
    @State private var newSubcollectionParentID: UUID?
    @State private var editingCollection: CollectionSchema?
    @State private var newDocTargetCollection: IdentifiedCollectionSheetTarget?
    @State private var fieldsTargetCollection: IdentifiedCollectionSheetTarget?
    @State private var showCollectionDestinationSheet: Bool = false

    private var layoutMode: MobileHomeCollectionsLayoutMode {
        MobileHomeCollectionsLayoutMode(rawValue: rawLayoutMode) ?? .bento
    }

    private var bentoColumns: [GridItem] {
        if dynamicTypeSize.isAccessibilitySize {
            return [GridItem(.flexible(minimum: 200), spacing: 10)]
        }
        return [
            GridItem(.flexible(minimum: 130), spacing: 10),
            GridItem(.flexible(minimum: 130), spacing: 10)
        ]
    }

    private var filteredRootCollections: [CollectionSchema] {
        let roots = store.rootCollections
        let query = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return roots }
        return roots.filter { root in
            if root.name.localizedCaseInsensitiveContains(query) || root.subtitle.localizedCaseInsensitiveContains(query) {
                return true
            }
            return store.subcollections(of: root.id).contains { sub in
                sub.name.localizedCaseInsensitiveContains(query) || sub.subtitle.localizedCaseInsensitiveContains(query)
            }
        }
    }

    var body: some View {
        let _ = store.privacyRefreshRevision
        let allRoots = store.rootCollections
        let visibleRoots = filteredRootCollections
        let unlockedCollections = store.collections.filter {
            $0.containerKind == .collection && store.isCollectionAccessible($0)
        }

        NavigationStack(path: $store.collectionsTabNavPath) {
            List {
                if allRoots.isEmpty {
                    Section {
                        emptyCollectionsCard
                            .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                } else if visibleRoots.isEmpty {
                    Section {
                        ContentUnavailableView.search(text: filterText)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                } else if layoutMode == .bento {
                    Section {
                        LazyVGrid(columns: bentoColumns, spacing: 10) {
                            ForEach(visibleRoots) { col in
                                collectionBentoCard(col)
                            }
                        }
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                } else {
                    Section {
                        ForEach(visibleRoots) { col in
                            collectionListRow(col, indent: 0)
                            ForEach(store.subcollections(of: col.id)) { sub in
                                collectionListRow(sub, indent: 18)
                            }
                        }
                    }
                }

                PhonePinnedWebClipsSectionView(store: store)
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(14)
            .contentMargins(.top, 4, for: .scrollContent)
            .curioMobileListEdgeBlur()
            .navigationTitle("Collections")
            .navigationBarTitleDisplayMode(.large)
            .modifier(
                OptionalCollectionsTabSearchModifier(
                    isEnabled: allRoots.count >= 4 || !filterText.isEmpty,
                    searchText: $filterText
                )
            )
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if !allRoots.isEmpty {
                        Button {
                            withAnimation(.snappy(duration: 0.22, extraBounce: 0)) {
                                rawLayoutMode = (layoutMode == .bento ? MobileHomeCollectionsLayoutMode.list : .bento).rawValue
                            }
                        } label: {
                            CurioAppleToolbarIcon(layoutMode == .bento ? "list.bullet" : "square.grid.2x2")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(layoutMode == .bento ? "Switch Collections to List" : "Switch Collections to Grid")
                        .accessibilityIdentifier("collectionsTab.layoutToggle")
                    }

                    Menu {
                        Button {
                            newSubcollectionParentID = nil
                            showNewCollectionSheet = true
                        } label: {
                            Label("New Collection…", systemImage: "folder.badge.plus")
                        }

                        Button {
                            if unlockedCollections.isEmpty {
                                newSubcollectionParentID = nil
                                showNewCollectionSheet = true
                            } else if unlockedCollections.count == 1, let only = unlockedCollections.first {
                                newDocTargetCollection = IdentifiedCollectionSheetTarget(id: only.id)
                            } else {
                                showCollectionDestinationSheet = true
                            }
                        } label: {
                            Label("New Document…", systemImage: "doc.badge.plus")
                        }

                        Divider()

                        Button {
                            if let wcID = store.ensureWebClipsCollectionID() {
                                newDocTargetCollection = IdentifiedCollectionSheetTarget(id: wcID)
                            }
                        } label: {
                            Label("New Web Clip…", systemImage: "globe")
                        }
                    } label: {
                        CurioAppleToolbarIcon("plus")
                    }
                    .accessibilityLabel("Create in Collections")
                    .accessibilityIdentifier("collectionsTab.addMenu")
                }
            }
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
        .sheet(item: $newDocTargetCollection) { target in
            MobileDocumentEditorSheet(store: store, collectionID: target.id)
        }
        .sheet(item: $fieldsTargetCollection) { target in
            MobileFieldsManagerSheet(store: store, collectionID: target.id)
        }
        .sheet(isPresented: $showCollectionDestinationSheet) {
            MobileCollectionDestinationSheet(
                store: store,
                navigationTitle: "New Document In",
                onCreateCollection: {
                    newSubcollectionParentID = nil
                    showNewCollectionSheet = true
                },
                onSelectCollection: { col in
                    newDocTargetCollection = IdentifiedCollectionSheetTarget(id: col.id)
                }
            )
        }
    }

    private var emptyCollectionsCard: some View {
        Button {
            newSubcollectionParentID = nil
            showNewCollectionSheet = true
        } label: {
            HStack(spacing: 12) {
                CurioMobileBadgeIcon(
                    systemName: "folder.badge.plus",
                    colorHex: CurioSemanticAccentHex.catalog,
                    size: 32
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text("Create a Collection")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text("Start from a template or define custom fields")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)
                CurioAppleDisclosureChevron()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(
                Color(uiColor: .secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05),
                        lineWidth: 0.75
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("collectionsTab.createEmptyButton")
    }

    private func collectionBentoCard(_ col: CollectionSchema) -> some View {
        let accessible = store.isCollectionAccessible(col)
        let docs = store.documents(in: col.id)
        let count = docs.count
        let subs = store.subcollections(of: col.id)
        let subtitle: String? = {
            if !accessible { return "Protected" }
            if !subs.isEmpty {
                return subs.count == 1 ? "1 sub-collection" : "\(subs.count) sub-collections"
            }
            let trimmed = col.subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }()

        return Button {
            store.selectedCollectionID = col.id
            store.collectionsTabNavPath.append(.collection(col.id))
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 6) {
                    if col.showsIcon && !col.iconName.isEmpty {
                        CurioMobileBadgeIcon(
                            systemName: CurioCollectionIcons.outlineName(for: col.iconName),
                            colorHex: col.accentHex,
                            size: min(max(bentoIconSize, 22), 34)
                        )
                        .symbolVariant(.none)
                    }

                    Spacer(minLength: 4)

                    HStack(spacing: 5) {
                        if col.isLocked {
                            CurioVaultPadlockIcon(
                                isUnlocked: accessible,
                                failedAttemptCount: store.passphraseFailureRevision
                            )
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        }
                        if accessible {
                            Text("\(count)")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                                .lineLimit(1)
                        }
                    }
                }

                Spacer(minLength: 10)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(col.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if let subtitle {
                        Text(subtitle)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
            .background(
                Color(uiColor: .secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045),
                        lineWidth: 0.75
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .contextMenu {
            collectionContextMenu(col, isRoot: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessible ? "\(col.name), \(count) entries" : "\(col.name), Locked")
    }

    private func collectionListRow(_ col: CollectionSchema, indent: CGFloat) -> some View {
        let accessible = store.isCollectionAccessible(col)
        let count = store.documents(in: col.id).count

        return Button {
            store.selectedCollectionID = col.id
            store.collectionsTabNavPath.append(.collection(col.id))
        } label: {
            HStack(spacing: 11) {
                if indent > 0 {
                    Image(systemName: "arrow.turn.down.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }

                if col.showsIcon && !col.iconName.isEmpty {
                    CurioMobileBadgeIcon(
                        systemName: CurioCollectionIcons.outlineName(for: col.iconName),
                        colorHex: col.accentHex,
                        size: 28
                    )
                    .symbolVariant(.none)
                }

                Text(col.name)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                if col.isLocked {
                    CurioVaultPadlockIcon(
                        isUnlocked: accessible,
                        failedAttemptCount: store.passphraseFailureRevision
                    )
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                }

                if accessible {
                    Text("\(count)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                CurioAppleDisclosureChevron()
            }
            .padding(.leading, indent + 2)
            .padding(.vertical, 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(CurioMobileInteractiveRowButtonStyle())
        .listRowInsets(EdgeInsets(top: 7, leading: 14, bottom: 7, trailing: 14))
        .contextMenu {
            collectionContextMenu(col, isRoot: indent == 0)
        }
    }

    @ViewBuilder
    private func collectionContextMenu(_ col: CollectionSchema, isRoot: Bool) -> some View {
        let accessible = store.isCollectionAccessible(col)

        if accessible {
            Button {
                newDocTargetCollection = IdentifiedCollectionSheetTarget(id: col.id)
            } label: {
                Label("New Document", systemImage: "plus")
            }

            Button {
                fieldsTargetCollection = IdentifiedCollectionSheetTarget(id: col.id)
            } label: {
                Label("Manage Fields", systemImage: "slider.horizontal.3")
            }

            if isRoot {
                Button {
                    newSubcollectionParentID = col.id
                    showNewCollectionSheet = true
                } label: {
                    Label("New Sub-Collection", systemImage: "folder.badge.plus")
                }
            }
        }

        Button {
            editingCollection = col
        } label: {
            Label("Edit Collection", systemImage: "pencil")
        }

        if col.isLocked && accessible {
            Button {
                store.lockCollectionSession(col.id)
            } label: {
                Label("Lock Collection", systemImage: "lock")
            }
        }

        Divider()

        Button(role: .destructive) {
            store.requestDeleteCollectionConfirmation(col.id)
        } label: {
            Label("Delete Collection", systemImage: "trash")
        }
    }
}

private struct OptionalCollectionsTabSearchModifier: ViewModifier {
    let isEnabled: Bool
    @Binding var searchText: String

    func body(content: Content) -> some View {
        if isEnabled {
            content.searchable(text: $searchText, prompt: "Filter collections")
        } else {
            content
        }
    }
}

// MARK: - Slot 3 Primary Tab: Dedicated `Notes` & Lockable Notebooks Workspace

struct MobileNotesTabView: View {
    @Bindable var store: MobileWorkspaceStore

    @State private var searchText: String = ""
    @State private var showNewNotebookSheet: Bool = false
    @State private var editingNotebook: CollectionSchema?

    private struct ResolvedNotePreviewItem: Identifiable {
        let note: DocumentRecord
        let container: CollectionSchema
        let title: String
        let snippet: String
        let tags: [String]

        var id: UUID { note.id }
    }

    private func buildUnlockedNotePreviews(searchQuery: String) -> [ResolvedNotePreviewItem] {
        var containers: [CollectionSchema] = []
        if let qn = store.quickNotesCollection, store.isCollectionAccessible(qn) {
            containers.append(qn)
        }
        for nb in store.userNotebooks where store.isCollectionAccessible(nb) {
            containers.append(nb)
        }

        let cleanQuery = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        var items: [ResolvedNotePreviewItem] = []

        for container in containers {
            for doc in store.documents(in: container.id) {
                let payload = store.coreStore.readNotePayload(for: doc)
                let resolvedTitle = payload.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "Untitled Note"
                    : payload.title
                let plainSnippet = Self.singleLineSnippet(from: payload.bodyMarkdown, excludingTitle: resolvedTitle)

                if !cleanQuery.isEmpty {
                    let matchesTitle = resolvedTitle.localizedCaseInsensitiveContains(cleanQuery)
                    let matchesBody = payload.bodyMarkdown.localizedCaseInsensitiveContains(cleanQuery)
                    let matchesContainer = container.name.localizedCaseInsensitiveContains(cleanQuery)
                    let matchesTags = payload.tags.contains { $0.localizedCaseInsensitiveContains(cleanQuery) }
                    guard matchesTitle || matchesBody || matchesContainer || matchesTags else {
                        continue
                    }
                }

                items.append(
                    ResolvedNotePreviewItem(
                        note: doc,
                        container: container,
                        title: resolvedTitle,
                        snippet: plainSnippet,
                        tags: payload.tags
                    )
                )
            }
        }

        items.sort { lhs, rhs in
            if lhs.note.updatedAt != rhs.note.updatedAt {
                return lhs.note.updatedAt > rhs.note.updatedAt
            }
            return lhs.note.id.uuidString < rhs.note.id.uuidString
        }

        return cleanQuery.isEmpty ? Array(items.prefix(25)) : items
    }

    private static func singleLineSnippet(from markdown: String, excludingTitle title: String) -> String {
        let lines = markdown
            .components(separatedBy: .newlines)
            .map { line in
                line
                    .replacingOccurrences(of: "# ", with: "")
                    .replacingOccurrences(of: "## ", with: "")
                    .replacingOccurrences(of: "### ", with: "")
                    .replacingOccurrences(of: "- [ ] ", with: "○ ")
                    .replacingOccurrences(of: "- [x] ", with: "● ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty && $0.caseInsensitiveCompare(title) != .orderedSame }

        return lines.first ?? "No additional text"
    }

    var body: some View {
        let _ = store.privacyRefreshRevision
        let qn = store.quickNotesCollection
        let notebooks = store.userNotebooks
        let recentNotes = buildUnlockedNotePreviews(searchQuery: searchText)
        let isFiltering = !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        NavigationStack(path: $store.notesTabNavPath) {
            List {
                if !isFiltering {
                    Section {
                        if let qn {
                            let qnCount = store.documents(in: qn.id).count
                            Button {
                                store.openNoteContainerOnPhone(qn)
                            } label: {
                                HStack(spacing: 11) {
                                    CurioMobileBadgeIcon(
                                        systemName: "bolt.horizontal.fill",
                                        colorHex: "#FF9F0A",
                                        size: 28
                                    )
                                    Text("Quick Notes")
                                        .font(.body)
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Spacer(minLength: 8)
                                    Text("\(qnCount)")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                    CurioAppleDisclosureChevron()
                                }
                                .padding(.leading, 2)
                                .padding(.vertical, 1)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(CurioMobileInteractiveRowButtonStyle())
                            .listRowInsets(EdgeInsets(top: 7, leading: 14, bottom: 7, trailing: 14))
                            .contextMenu {
                                Button {
                                    _ = store.createAndOpenNewNote(in: qn.id, isSplitView: false)
                                } label: {
                                    Label("New Quick Note", systemImage: "square.and.pencil")
                                }
                            }
                        }

                        ForEach(notebooks) { nb in
                            notebookRow(nb)
                        }
                    } header: {
                        CurioMobileSectionHeader("Notebooks")
                    }
                    .textCase(nil)
                }

                Section {
                    if recentNotes.isEmpty {
                        if isFiltering {
                            ContentUnavailableView.search(text: searchText)
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                        } else {
                            Button {
                                _ = store.createAndOpenNewNote(
                                    in: store.quickNotesCollection?.id,
                                    isSplitView: false
                                )
                            } label: {
                                HStack(spacing: 12) {
                                    CurioMobileBadgeIcon(
                                        systemName: "square.and.pencil",
                                        colorHex: CurioSemanticAccentHex.pinned,
                                        size: 30
                                    )
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Write Your First Note")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                        Text("Capture markdown notes, checklists, and [[Document]] links")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: 6)
                                    CurioAppleDisclosureChevron()
                                }
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("notesTab.emptyCreateNoteButton")
                        }
                    } else {
                        ForEach(recentNotes) { item in
                            notePreviewRow(item)
                        }
                    }
                } header: {
                    CurioMobileSectionHeader(isFiltering ? "Matching Notes" : "Recent Notes")
                }
                .textCase(nil)
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(14)
            .contentMargins(.top, 4, for: .scrollContent)
            .curioMobileListEdgeBlur()
            .navigationTitle("Notes")
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $searchText, prompt: "Search notes")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    let unlockedNotebooks = notebooks.filter { store.isCollectionAccessible($0) }
                    Menu {
                        Button {
                            _ = store.createAndOpenNewNote(
                                in: store.quickNotesCollection?.id,
                                isSplitView: false
                            )
                        } label: {
                            Label("New Quick Note", systemImage: "square.and.pencil")
                        }

                        if !unlockedNotebooks.isEmpty {
                            Menu {
                                ForEach(unlockedNotebooks) { nb in
                                    Button {
                                        _ = store.createAndOpenNewNote(
                                            in: nb.id,
                                            isSplitView: false
                                        )
                                    } label: {
                                        Label(
                                            nb.name,
                                            systemImage: CurioCollectionIcons.outlineName(for: nb.iconName)
                                        )
                                    }
                                }
                            } label: {
                                Label("New Note in Notebook…", systemImage: "book.pages")
                            }
                        }

                        Divider()

                        Button {
                            showNewNotebookSheet = true
                        } label: {
                            Label("New Notebook…", systemImage: "book.pages")
                        }
                    } label: {
                        CurioAppleToolbarIcon("plus")
                    }
                    .accessibilityLabel("Create in Notes")
                    .accessibilityIdentifier("notesTab.addMenu")
                }
            }
            .curioMobileRouteDestinations(store: store)
        }
        .sheet(isPresented: $showNewNotebookSheet) {
            MobileNotebookEditorSheet(store: store, existingNotebook: nil)
        }
        .sheet(item: $editingNotebook) { target in
            MobileNotebookEditorSheet(store: store, existingNotebook: target)
        }
    }

    private func notebookRow(_ nb: CollectionSchema) -> some View {
        let accessible = store.isCollectionAccessible(nb)
        let nbCount = store.documents(in: nb.id).count

        return Button {
            if !accessible {
                store.requestUnlockCollection(nb)
            } else {
                store.openNoteContainerOnPhone(nb)
            }
        } label: {
            HStack(spacing: 11) {
                CurioMobileBadgeIcon(
                    systemName: CurioCollectionIcons.outlineName(for: nb.iconName),
                    colorHex: nb.accentHex,
                    size: 28
                )
                .symbolVariant(.none)

                Text(nb.name)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                if nb.isLocked {
                    CurioVaultPadlockIcon(
                        isUnlocked: accessible,
                        failedAttemptCount: store.passphraseFailureRevision
                    )
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                }

                if accessible {
                    Text("\(nbCount)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                CurioAppleDisclosureChevron()
            }
            .padding(.leading, 2)
            .padding(.vertical, 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(CurioMobileInteractiveRowButtonStyle())
        .listRowInsets(EdgeInsets(top: 7, leading: 14, bottom: 7, trailing: 14))
        .contextMenu {
            if accessible {
                Button {
                    _ = store.createAndOpenNewNote(in: nb.id, isSplitView: false)
                } label: {
                    Label("New Note", systemImage: "square.and.pencil")
                }
            } else {
                Button {
                    store.requestUnlockCollection(nb)
                } label: {
                    Label("Unlock Notebook", systemImage: "lock.open")
                }
            }

            Button {
                editingNotebook = nb
            } label: {
                Label("Edit Notebook", systemImage: "pencil")
            }

            if nb.isLocked && accessible {
                Button {
                    store.lockCollectionSession(nb.id)
                } label: {
                    Label("Lock Notebook", systemImage: "lock")
                }
            }

            Divider()

            Button(role: .destructive) {
                store.requestDeleteCollectionConfirmation(nb.id)
            } label: {
                Label("Delete Notebook", systemImage: "trash")
            }
        }
    }

    private func notePreviewRow(_ item: ResolvedNotePreviewItem) -> some View {
        Button {
            store.selectedCollectionID = item.container.id
            store.selectedDocumentID = item.note.id
            store.notesTabNavPath = [.collection(item.container.id), .document(item.note.id)]
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(item.title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Spacer(minLength: 6)

                    Text(item.note.updatedAt, style: .relative)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }

                Text(item.snippet)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(item.container.containerKind == .quickNotesInbox ? "Quick Notes" : item.container.name)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)

                    if let firstTag = item.tags.first {
                        Text("· #\(firstTag)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                store.deleteDocument(item.note.id)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .contextMenu {
            Button {
                store.selectedCollectionID = item.container.id
                store.selectedDocumentID = item.note.id
                store.notesTabNavPath = [.collection(item.container.id), .document(item.note.id)]
            } label: {
                Label("Open Note", systemImage: "note.text")
            }

            Divider()

            Button(role: .destructive) {
                store.deleteDocument(item.note.id)
            } label: {
                Label("Delete Note", systemImage: "trash")
            }
        }
    }
}

// MARK: - Slot 4 Primary Tab: Dedicated `Barcodes` Library, Scanner & Generator

struct MobileBarcodesTabView: View {
    @Bindable var store: MobileWorkspaceStore

    @State private var searchText: String = ""
    @State private var inspectedPassItem: SavedBarcodeItem?
    @State private var sharePayload: MobileSharePayload?

    var body: some View {
        let _ = store.privacyRefreshRevision
        let allItems = store.coreStore.loadSavedBarcodes()
        let filteredItems: [SavedBarcodeItem] = {
            let clean = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { return allItems }
            return allItems.filter { item in
                let sym = item.symbology == .auto ? BarcodeEngine.inferSymbology(for: item.payload) : item.symbology
                return item.title.localizedCaseInsensitiveContains(clean)
                    || item.payload.localizedCaseInsensitiveContains(clean)
                    || item.notesMarkdown.localizedCaseInsensitiveContains(clean)
                    || CurioBarcodeFriendlyCopy.friendlyTitle(for: sym).localizedCaseInsensitiveContains(clean)
            }
        }()

        NavigationStack {
            List {
                Section {
                    HStack(spacing: 10) {
                        CurioMobileActionPill(
                            title: "Scan Barcode",
                            systemImage: "barcode.viewfinder",
                            style: .canvasTintedIcon(accentHex: CurioSemanticAccentHex.barcodeStudio),
                            compact: false,
                            accessibilityLabel: "Scan Barcode with Camera",
                            accessibilityIdentifier: "barcodesTab.scanPill"
                        ) {
                            store.openBarcodeStudio(tab: .scan)
                        }

                        CurioMobileActionPill(
                            title: "Create Code",
                            systemImage: "qrcode",
                            style: .canvasTintedIcon(accentHex: CurioSemanticAccentHex.catalog),
                            compact: false,
                            accessibilityLabel: "Create QR or Barcode",
                            accessibilityIdentifier: "barcodesTab.createPill"
                        ) {
                            store.openBarcodeStudio(tab: .generate)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .listRowInsets(EdgeInsets(top: 2, leading: 2, bottom: 4, trailing: 2))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }

                if allItems.isEmpty {
                    Section {
                        ContentUnavailableView {
                            Label("No Saved Barcodes", systemImage: "barcode")
                        } description: {
                            Text("Scan loyalty cards, ISBNs, UPCs, or generate custom QR codes for instant offline access.")
                        } actions: {
                            Button("Open Barcode Studio") {
                                store.openBarcodeStudio(tab: .generate)
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                } else if filteredItems.isEmpty {
                    Section {
                        ContentUnavailableView.search(text: searchText)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                } else {
                    Section {
                        ForEach(filteredItems) { item in
                            savedBarcodeRow(item)
                        }
                    } header: {
                        CurioMobileSectionHeader("Saved Barcodes")
                    }
                    .textCase(nil)
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(14)
            .contentMargins(.top, 4, for: .scrollContent)
            .curioMobileListEdgeBlur()
            .navigationTitle("Barcodes")
            .navigationBarTitleDisplayMode(.large)
            .modifier(
                OptionalBarcodesTabSearchModifier(
                    isEnabled: !allItems.isEmpty || !searchText.isEmpty,
                    searchText: $searchText
                )
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            store.openBarcodeStudio(tab: .scan)
                        } label: {
                            Label("Scan Barcode", systemImage: "barcode.viewfinder")
                        }

                        Button {
                            store.openBarcodeStudio(tab: .generate)
                        } label: {
                            Label("Create Barcode", systemImage: "qrcode")
                        }
                    } label: {
                        CurioAppleToolbarIcon("plus")
                    }
                    .accessibilityLabel("Create in Barcodes")
                    .accessibilityIdentifier("barcodesTab.addMenu")
                }
            }
        }
        .sheet(item: $inspectedPassItem) { passItem in
            MobileSavedBarcodePassSheet(
                store: store,
                item: passItem,
                onEditInStudio: { item in
                    inspectedPassItem = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                        store.openBarcodeStudio(
                            tab: .generate,
                            title: item.title,
                            payload: item.payload,
                            symbology: item.symbology
                        )
                    }
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(item: $sharePayload) { payload in
            MobileActivityShareSheet(payload: payload)
                .presentationDetents([.medium, .large])
        }
    }

    private func savedBarcodeRow(_ item: SavedBarcodeItem) -> some View {
        let resolvedSym = item.symbology == .auto ? BarcodeEngine.inferSymbology(for: item.payload) : item.symbology

        return Button {
            inspectedPassItem = item
        } label: {
            HStack(spacing: 12) {
                if let cg = BarcodeEngine.renderCGImage(
                    payload: item.payload,
                    symbology: item.symbology,
                    qrCorrectionLevel: item.qrCorrectionLevel,
                    options: item.generationOptions,
                    targetPixelWidth: 280
                ) {
                    Image(decorative: cg, scale: 1.0)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .padding(5)
                        .frame(width: 46, height: 46)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                } else {
                    CurioMobileBadgeIcon(
                        systemName: resolvedSym == .qr ? "qrcode" : "barcode",
                        colorHex: CurioSemanticAccentHex.barcodeStudio,
                        size: 36
                    )
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Text(CurioBarcodeFriendlyCopy.friendlyTitle(for: resolvedSym))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)

                        Text("·")
                            .font(.caption)
                            .foregroundStyle(.tertiary)

                        Text(item.payload)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)
                CurioAppleDisclosureChevron()
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                deleteSavedItem(item)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .contextMenu {
            Button {
                inspectedPassItem = item
            } label: {
                Label("Show Barcode Pass", systemImage: "viewfinder")
            }

            Button {
                store.openBarcodeStudio(
                    tab: .generate,
                    title: item.title,
                    payload: item.payload,
                    symbology: item.symbology
                )
            } label: {
                Label("Edit in Barcode Studio", systemImage: "slider.horizontal.3")
            }

            Button {
                UIPasteboard.general.string = item.payload
                store.showToast("Copied barcode value")
            } label: {
                Label("Copy Code", systemImage: "doc.on.doc")
            }

            Button {
                copyRenderedBarcodeImage(for: item)
            } label: {
                Label("Copy Barcode Image", systemImage: "photo.on.rectangle")
            }

            Button {
                shareSavedItem(item)
            } label: {
                Label("Share…", systemImage: "square.and.arrow.up")
            }

            Divider()

            Button(role: .destructive) {
                deleteSavedItem(item)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    private func deleteSavedItem(_ item: SavedBarcodeItem) {
        try? store.coreStore.deleteSavedBarcode(id: item.id)
        store.privacyRefreshRevision &+= 1
        store.showToast("Removed saved barcode")
    }

    private func copyRenderedBarcodeImage(for item: SavedBarcodeItem) {
        CurioBarcodeClipboardHelper.copyPNG(
            payload: item.payload,
            symbology: item.symbology,
            qrCorrectionLevel: item.qrCorrectionLevel,
            options: item.generationOptions
        )
        store.showToast("Copied barcode image")
    }

    private func shareSavedItem(_ item: SavedBarcodeItem) {
        var itemsToShare: [Any] = []
        if let cgImage = BarcodeEngine.renderCGImage(
            payload: item.payload,
            symbology: item.symbology,
            qrCorrectionLevel: item.qrCorrectionLevel,
            options: item.generationOptions,
            targetPixelWidth: 1000
        ) {
            itemsToShare.append(UIImage(cgImage: cgImage))
        }
        itemsToShare.append(item.payload)
        sharePayload = MobileSharePayload(items: itemsToShare)
    }
}

private struct OptionalBarcodesTabSearchModifier: ViewModifier {
    let isEnabled: Bool
    @Binding var searchText: String

    func body(content: Content) -> some View {
        if isEnabled {
            content.searchable(text: $searchText, prompt: "Search saved barcodes")
        } else {
            content
        }
    }
}

// MARK: - Scannable High-Contrast Saved Barcode Pass Sheet

private struct MobileSavedBarcodePassSheet: View {
    @Bindable var store: MobileWorkspaceStore
    let item: SavedBarcodeItem
    let onEditInStudio: (SavedBarcodeItem) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let resolvedSym = item.symbology == .auto ? BarcodeEngine.inferSymbology(for: item.payload) : item.symbology

        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    VStack(spacing: 14) {
                        if let cg = BarcodeEngine.renderCGImage(
                            payload: item.payload,
                            symbology: item.symbology,
                            qrCorrectionLevel: item.qrCorrectionLevel,
                            options: item.generationOptions,
                            targetPixelWidth: 1100
                        ) {
                            Image(decorative: cg, scale: 1.0)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(maxHeight: resolvedSym == .qr || resolvedSym == .aztec || resolvedSym == .dataMatrix ? 210 : 120)
                                .padding(18)
                                .frame(maxWidth: .infinity)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }

                        VStack(spacing: 4) {
                            Text(CurioBarcodeFriendlyCopy.friendlyTitle(for: resolvedSym))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)

                            Text(item.payload)
                                .font(.callout.monospaced())
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.center)
                                .textSelection(.enabled)
                        }
                    }
                    .padding(16)
                    .background(
                        Color(uiColor: .secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                    )

                    if !item.notesMarkdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Notes")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(item.notesMarkdown)
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(14)
                        .background(
                            Color(uiColor: .secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                        )
                    }

                    HStack(spacing: 10) {
                        Button {
                            UIPasteboard.general.string = item.payload
                            store.showToast("Copied barcode value")
                        } label: {
                            Label("Copy Code", systemImage: "doc.on.doc")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            onEditInStudio(item)
                        } label: {
                            Label("Edit in Studio", systemImage: "slider.horizontal.3")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(item.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}
