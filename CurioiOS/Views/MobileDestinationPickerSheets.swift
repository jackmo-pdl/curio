import CurioCore
import SwiftUI
import UIKit

// MARK: - Reusable Native Half-Sheet Slide-Up Destination Pickers (Single-Line Rows, Zero Subheadings)

/// Clean single-line row matching `Select Collection` / `Save to Note` slide-up sheets across Curio.
struct CurioMobileSlideUpPickerRow: View {
    let iconName: String
    let title: String
    var tintBlue: Bool = false
    var trailingCount: Int? = nil
    var isSelected: Bool = false
    var showsChevron: Bool = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: iconName)
                .font(.body.weight(.medium))
                .foregroundStyle(tintBlue ? Color.blue : Color.primary)
                .frame(width: 24)

            Text(title)
                .font(.body)
                .foregroundStyle(tintBlue ? Color.blue : Color.primary)
                .lineLimit(1)

            Spacer(minLength: 8)

            if let trailingCount {
                Text("\(trailingCount)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            if isSelected {
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.blue)
            } else if showsChevron {
                CurioAppleDisclosureChevron()
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

/// Half-height `.presentationDetents([.medium, .large])` collection picker (`Select Collection`)
/// used by `+ -> New Document`, Parsed Barcode `Create Document in Collection…`, and collection moves.
struct MobileCollectionDestinationSheet: View {
    @Bindable var store: MobileWorkspaceStore
    var navigationTitle: String = "Select Collection"
    var excludedCollectionID: UUID? = nil
    var showsChevron: Bool = false
    var onCreateCollection: (() -> Void)? = nil
    var onSelectCollection: (CollectionSchema) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let unlockedCols = store.collections.filter { col in
            col.containerKind == .collection
                && col.id != excludedCollectionID
                && store.isCollectionAccessible(col)
        }

        NavigationStack {
            List {
                if unlockedCols.isEmpty {
                    ContentUnavailableView {
                        Label("No Collections", systemImage: "folder")
                    } description: {
                        Text("Create or unlock a collection first.")
                    } actions: {
                        if let onCreateCollection {
                            Button("New Collection") {
                                dismiss()
                                onCreateCollection()
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                } else {
                    Section {
                        ForEach(unlockedCols) { col in
                            let count = store.documents(in: col.id).count
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                dismiss()
                                onSelectCollection(col)
                            } label: {
                                CurioMobileSlideUpPickerRow(
                                    iconName: col.iconName,
                                    title: col.name,
                                    trailingCount: count,
                                    showsChevron: showsChevron
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Half-height `.presentationDetents([.medium, .large])` container move sheet (`Move to Notebook` / `Move to Collection`).
struct MobileContainerMoveDestinationSheet: View {
    @Bindable var store: MobileWorkspaceStore
    let documentID: UUID
    let currentCollectionID: UUID
    let isNoteContainerMove: Bool

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let targets: [CollectionSchema] = {
            if isNoteContainerMove {
                var result: [CollectionSchema] = []
                if let qn = store.quickNotesCollection, store.isCollectionAccessible(qn) {
                    result.append(qn)
                }
                result.append(contentsOf: store.userNotebooks.filter { store.isCollectionAccessible($0) })
                return result
            } else {
                return store.collections.filter {
                    $0.containerKind == .collection && store.isCollectionAccessible($0)
                }
            }
        }()

        NavigationStack {
            List {
                Section {
                    ForEach(targets) { target in
                        let isCurrent = (target.id == currentCollectionID)
                        let icon = (target.containerKind == .quickNotesInbox) ? "bolt.horizontal.fill" : target.iconName
                        let count = store.documents(in: target.id).count

                        Button {
                            guard !isCurrent else {
                                dismiss()
                                return
                            }
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            if isNoteContainerMove {
                                if let moved = try? store.coreStore.moveNote(documentID, toContainerID: target.id) {
                                    if store.selectedDocumentID == moved.id {
                                        store.selectedCollectionID = target.id
                                    }
                                    store.privacyRefreshRevision &+= 1
                                    store.scheduleWidgetSnapshotRefresh()
                                    store.showToast("Moved to “\(target.name)”")
                                }
                            } else {
                                _ = store.moveDocument(documentID, toCollectionID: target.id)
                            }
                            dismiss()
                        } label: {
                            CurioMobileSlideUpPickerRow(
                                iconName: icon,
                                title: target.name,
                                trailingCount: isCurrent ? nil : count,
                                isSelected: isCurrent
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(isNoteContainerMove ? "Move to Notebook" : "Move to Collection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Half-height `.presentationDetents([.medium, .large])` `Add to Note` sheet for Documents and Web Clips
/// (`New Note`, `New Note in <Notebook>`, `Existing Note >`).
struct MobileDocumentAddToNoteSheet: View {
    @Bindable var store: MobileWorkspaceStore
    let targetDocumentID: UUID
    var isSplitView: Bool

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let unlockedNotebooks = store.userNotebooks.filter { store.isCollectionAccessible($0) }
        let unlockedNoteCols = store.coreStore.allNoteContainers.filter { store.coreStore.isCollectionUnlocked($0) }
        let totalExistingNotes = unlockedNoteCols.reduce(0) { acc, col in
            acc + store.documents(in: col.id).filter { !store.coreStore.isNoteCompletelyEmpty($0.id) }.count
        }

        NavigationStack {
            List {
                Section {
                    Button {
                        createAndOpenLinkedNote(in: nil)
                    } label: {
                        CurioMobileSlideUpPickerRow(
                            iconName: "square.and.pencil",
                            title: "New Note",
                            tintBlue: true
                        )
                    }
                    .buttonStyle(.plain)

                    ForEach(unlockedNotebooks) { nb in
                        Button {
                            createAndOpenLinkedNote(in: nb.id)
                        } label: {
                            CurioMobileSlideUpPickerRow(
                                iconName: nb.iconName,
                                title: "New Note in \(nb.name)",
                                tintBlue: true
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Section {
                    NavigationLink {
                        MobileDocumentExistingNotePickerList(
                            store: store,
                            targetDocumentID: targetDocumentID,
                            onCompleted: { noteTitle in
                                store.showToast("Linked in “\(noteTitle)”")
                                dismiss()
                            }
                        )
                    } label: {
                        CurioMobileSlideUpPickerRow(
                            iconName: "note.text",
                            title: "Existing Note",
                            trailingCount: totalExistingNotes
                        )
                    }
                    .disabled(totalExistingNotes == 0)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Add to Note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func createAndOpenLinkedNote(in containerID: UUID?) {
        if let created = try? store.coreStore.createLinkedNote(for: targetDocumentID, in: containerID) {
            store.privacyRefreshRevision &+= 1
            store.scheduleWidgetSnapshotRefresh()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
            store.selectedTab = 0
            store.selectedCollectionID = created.collectionID
            store.selectedDocumentID = created.id
            if !isSplitView {
                store.collectionsNavPath = [.collection(created.collectionID), .document(created.id)]
            }
        }
    }
}

private struct MobileDocumentExistingNotePickerList: View {
    @Bindable var store: MobileWorkspaceStore
    let targetDocumentID: UUID
    var onCompleted: (String) -> Void

    @State private var searchText: String = ""

    var body: some View {
        let unlockedNoteCols = store.coreStore.allNoteContainers.filter { store.coreStore.isCollectionUnlocked($0) }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        List {
            ForEach(unlockedNoteCols) { col in
                let colNotes: [(doc: DocumentRecord, title: String)] = store.documents(in: col.id)
                    .compactMap { doc in
                        guard !store.coreStore.isNoteCompletelyEmpty(doc.id) else { return nil }
                        let t = store.coreStore.readNotePayload(for: doc).title
                        guard q.isEmpty || t.lowercased().contains(q) || col.name.lowercased().contains(q) else {
                            return nil
                        }
                        return (doc, t)
                    }
                    .sorted { $0.doc.updatedAt > $1.doc.updatedAt }

                if !colNotes.isEmpty {
                    Section {
                        ForEach(colNotes, id: \.doc.id) { item in
                            Button {
                                if (try? store.coreStore.appendDocumentLinkToNote(
                                    noteID: item.doc.id,
                                    targetDocumentID: targetDocumentID
                                )) != nil {
                                    store.privacyRefreshRevision &+= 1
                                    store.scheduleWidgetSnapshotRefresh()
                                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                                    onCompleted(item.title)
                                }
                            } label: {
                                CurioMobileSlideUpPickerRow(
                                    iconName: "note.text",
                                    title: item.title
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        CurioMobileSectionHeader(col.name)
                    }
                    .textCase(nil)
                }
            }
        }
        .listStyle(.insetGrouped)
        .searchable(text: $searchText, prompt: "Search notes…")
        .navigationTitle("Select Note")
        .navigationBarTitleDisplayMode(.inline)
    }
}
