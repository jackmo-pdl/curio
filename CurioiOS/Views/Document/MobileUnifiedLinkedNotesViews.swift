import CurioCore
import SwiftUI
import UIKit

// MARK: - Unified Bottom-of-Document Linked Notes Section (iOS & iPadOS — Picker + Inline Rich Composer)

struct MobileUnifiedLinkedNotesSection: View {
    @Bindable var store: MobileWorkspaceStore
    let document: DocumentRecord
    let collection: CollectionSchema
    var wrapsInPadCard: Bool = false

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.colorScheme) private var colorScheme

    @State private var composerMarkdown: String = ""
    @State private var selectedDestinationContainerID: UUID? = nil
    @State private var didInitializeDestination: Bool = false
    @State private var isShowingLinkExistingSheet: Bool = false
    @State private var expandedNoteIDs: Set<UUID> = []

    // Legacy item `pageBodyMarkdown` inline editing state (only shown when `document.hasPageBody`)
    @State private var isEditingLegacyPageBody: Bool = false
    @State private var legacyPageBodyDraft: String = ""

    private var linkedNotes: [DocumentRecord] {
        store.coreStore.notesMentioningDocument(document.id)
    }

    private var unlockedNotebooks: [CollectionSchema] {
        store.userNotebooks.filter { store.coreStore.isCollectionUnlocked($0) }
    }

    private var effectiveDestinationContainerID: UUID? {
        if let selectedDestinationContainerID,
           unlockedNotebooks.contains(where: { $0.id == selectedDestinationContainerID }) {
            return selectedDestinationContainerID
        }
        return store.coreStore.defaultLinkedNoteDestinationContainerID(for: collection)
    }

    private var destinationDisplayInfo: (name: String, icon: String, isLocked: Bool) {
        if let destID = effectiveDestinationContainerID,
           let notebook = unlockedNotebooks.first(where: { $0.id == destID }) {
            return (notebook.name, notebook.iconName, notebook.isLocked)
        }
        return ("Quick Notes", "bolt.horizontal", false)
    }

    private var trimmedComposerMarkdown: String {
        composerMarkdown.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isSplitView: Bool {
        horizontalSizeClass == .regular
    }

    var body: some View {
        let notes = linkedNotes
        let totalCount = notes.count + (document.hasPageBody ? 1 : 0)

        Group {
            if wrapsInPadCard {
                VStack(alignment: .leading, spacing: 12) {
                    headerBar(totalCount: totalCount)

                    if document.hasPageBody || isEditingLegacyPageBody {
                        legacyItemPageBodySurface
                        Divider()
                    }

                    if !notes.isEmpty {
                        linkedNotesRows(notes: notes)
                        Divider()
                    }

                    inlineRichComposerSurface
                }
                .padding(16)
                .background(
                    Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(
                            colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.045),
                            lineWidth: 0.75
                        )
                )
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    headerBar(totalCount: totalCount)

                    if document.hasPageBody || isEditingLegacyPageBody {
                        legacyItemPageBodySurface
                        Divider()
                    }

                    if !notes.isEmpty {
                        linkedNotesRows(notes: notes)
                        Divider()
                    }

                    inlineRichComposerSurface
                }
                .padding(.vertical, 4)
            }
        }
        .sheet(isPresented: $isShowingLinkExistingSheet) {
            MobileLinkExistingNoteSheet(
                store: store,
                document: document,
                collection: collection
            )
        }
        .onAppear {
            syncDefaultDestinationIfNeeded()
        }
        .onChange(of: document.id) { oldID, _ in
            if isEditingLegacyPageBody {
                store.updateDocumentPageBody(legacyPageBodyDraft, for: oldID)
                isEditingLegacyPageBody = false
            }
            composerMarkdown = ""
            expandedNoteIDs.removeAll()
            didInitializeDestination = false
            syncDefaultDestinationIfNeeded()
        }
    }

    // MARK: - Header Bar

    private func headerBar(totalCount: Int) -> some View {
        HStack(spacing: 8) {
            Label(
                totalCount == 0 ? "Linked Notes" : "Linked Notes (\(totalCount))",
                systemImage: "note.text"
            )
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)

            Spacer()

            Button {
                isShowingLinkExistingSheet = true
            } label: {
                Label("Link Existing…", systemImage: "link.badge.plus")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .accessibilityIdentifier("ios-link-existing-note-button")

            if unlockedNotebooks.isEmpty {
                Button {
                    store.createAndOpenLinkedNote(
                        for: document,
                        isSplitView: isSplitView,
                        embedPreviewCard: true
                    )
                } label: {
                    Image(systemName: "arrow.up.right.square")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .accessibilityLabel("Open New Blank Linked Note")
            } else {
                Menu {
                    Button {
                        store.createAndOpenLinkedNote(
                            for: document,
                            isSplitView: isSplitView,
                            in: nil,
                            embedPreviewCard: true
                        )
                    } label: {
                        Label("New Page in Quick Notes", systemImage: "bolt.horizontal")
                    }

                    Divider()

                    Section("Notebooks") {
                        ForEach(unlockedNotebooks) { nb in
                            Button {
                                store.createAndOpenLinkedNote(
                                    for: document,
                                    isSplitView: isSplitView,
                                    in: nb.id,
                                    embedPreviewCard: true
                                )
                            } label: {
                                Label(nb.name, systemImage: nb.iconName)
                            }
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.right.square")
                        .font(.caption.weight(.semibold))
                } primaryAction: {
                    store.createAndOpenLinkedNote(
                        for: document,
                        isSplitView: isSplitView,
                        in: effectiveDestinationContainerID,
                        embedPreviewCard: true
                    )
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .accessibilityLabel("Open New Blank Linked Note")
            }
        }
    }

    // MARK: - Linked Notes Rows (With Inline Rich Preview, Haptic Checklists & Unlink)

    private func linkedNotesRows(notes: [DocumentRecord]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(notes.enumerated()), id: \.element.id) { idx, note in
                let payload = store.coreStore.readNotePayload(for: note)
                let inlineDisplay = store.coreStore.linkedNoteInlineDisplay(
                    for: note,
                    excludingSelfLinkTo: document.id
                )
                let containerName = store.collections.first(where: { $0.id == note.collectionID })?.name ?? "Quick Notes"
                let isExpanded = expandedNoteIDs.contains(note.id)

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Button {
                            withAnimation(.snappy(duration: 0.2, extraBounce: 0)) {
                                if isExpanded {
                                    _ = expandedNoteIDs.remove(note.id)
                                } else {
                                    _ = expandedNoteIDs.insert(note.id)
                                }
                            }
                        } label: {
                            Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 28, height: 28)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isExpanded ? "Collapse note preview" : "Expand note preview")

                        Button {
                            navigateToNote(note)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "note.text")
                                    .font(.subheadline)
                                    .foregroundStyle(Color(hex: "#FF9500"))

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(payload.title)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)

                                        Text(containerName)
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.primary.opacity(0.06), in: Capsule())

                                        if inlineDisplay.checklistStats.hasItems {
                                            let stats = inlineDisplay.checklistStats
                                            Text(stats.summaryBadge)
                                                .font(.caption2.weight(.semibold).monospacedDigit())
                                                .foregroundStyle(stats.allCompleted ? Color.green : .secondary)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(
                                                    (stats.allCompleted ? Color.green.opacity(0.14) : Color.primary.opacity(0.06)),
                                                    in: Capsule()
                                                )
                                        }
                                    }

                                    if !isExpanded && !inlineDisplay.snippet.isEmpty {
                                        Text(inlineDisplay.snippet)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }

                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Menu {
                            Button {
                                navigateToNote(note)
                            } label: {
                                Label("Open Note", systemImage: "arrow.up.right")
                            }

                            Button {
                                withAnimation(.snappy(duration: 0.2, extraBounce: 0)) {
                                    if isExpanded {
                                        expandedNoteIDs.remove(note.id)
                                    } else {
                                        expandedNoteIDs.insert(note.id)
                                    }
                                }
                            } label: {
                                Label(
                                    isExpanded ? "Hide Inline Preview" : "Show Inline Preview",
                                    systemImage: isExpanded ? "chevron.up" : "chevron.down"
                                )
                            }

                            Divider()

                            Button(role: .destructive) {
                                unlinkNote(note)
                            } label: {
                                Label("Unlink from Item", systemImage: "link.badge.minus")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                                .font(.body)
                                .foregroundStyle(.secondary)
                                .frame(width: 32, height: 32)
                                .contentShape(Rectangle())
                        }
                    }

                    if isExpanded {
                        VStack(alignment: .leading, spacing: 8) {
                            if inlineDisplay.markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text("No additional text in this linked note yet.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                MobileRichTextFieldView(
                                    markdown: inlineDisplay.markdown,
                                    accentHex: collection.accentHex,
                                    compact: true,
                                    onUpdateMarkdown: { updatedSlice in
                                        updateInlinePreviewSlice(
                                            for: note,
                                            inlineDisplay: inlineDisplay,
                                            updatedSlice: updatedSlice
                                        )
                                    },
                                    onNavigateToDocumentQualifier: { qualifier in
                                        if let targetID = store.coreStore.resolveInlineLinkDocumentID(qualifier: qualifier),
                                           let targetDoc = store.documentsByID[targetID] {
                                            navigateToNote(targetDoc)
                                        }
                                    }
                                )
                            }

                            Button {
                                navigateToNote(note)
                            } label: {
                                Label("Edit in Notes", systemImage: "square.and.pencil")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .controlSize(.mini)
                        }
                        .padding(.leading, 34)
                        .padding(.bottom, 4)
                    }
                }

                if idx < notes.count - 1 {
                    Divider().padding(.leading, 34)
                }
            }
        }
    }

    // MARK: - Legacy / OCR / Lending `pageBodyMarkdown` Surface (Unified Into Linked Notes)

    private var legacyItemPageBodySurface: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Label("Item Note", systemImage: "doc.richtext")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Text("On Item")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.primary.opacity(0.06), in: Capsule())

                Spacer()

                if isEditingLegacyPageBody {
                    Button("Done") {
                        store.updateDocumentPageBody(legacyPageBodyDraft, for: document.id)
                        withAnimation(.snappy(duration: 0.2, extraBounce: 0)) {
                            isEditingLegacyPageBody = false
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.mini)
                } else {
                    Button {
                        promoteLegacyPageBody()
                    } label: {
                        Label("Convert to Linked Note", systemImage: "arrow.triangle.branch")
                            .font(.caption2.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.mini)

                    Button {
                        legacyPageBodyDraft = document.pageBodyString
                        withAnimation(.snappy(duration: 0.2, extraBounce: 0)) {
                            isEditingLegacyPageBody = true
                        }
                    } label: {
                        Text("Edit")
                            .font(.caption2.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.mini)
                }
            }

            if isEditingLegacyPageBody {
                MobileRichTextEditorCard(
                    title: "Item Note",
                    rawText: $legacyPageBodyDraft,
                    placeholder: "Edit item note…",
                    showsHeaderLabel: false,
                    accentHex: collection.accentHex,
                    minimumEditorHeight: 88
                )
            } else if let markdown = document.normalizedPageBodyMarkdown {
                MobileRichTextFieldView(
                    markdown: markdown,
                    accentHex: collection.accentHex,
                    compact: true,
                    onUpdateMarkdown: { updated in
                        store.updateDocumentPageBody(updated, for: document.id)
                    },
                    onNavigateToDocumentQualifier: { qualifier in
                        if let targetID = store.coreStore.resolveInlineLinkDocumentID(qualifier: qualifier),
                           let targetDoc = store.documentsByID[targetID] {
                            navigateToNote(targetDoc)
                        }
                    }
                )
            }
        }
    }

    // MARK: - Inline Craft / Notion–Style Rich Text & Markdown Linked Note Composer

    private var inlineRichComposerSurface: some View {
        let dest = destinationDisplayInfo
        let canSave = !trimmedComposerMarkdown.isEmpty

        return VStack(alignment: .leading, spacing: 10) {
            MobileRichTextEditorCard(
                title: "Write a Linked Note",
                rawText: $composerMarkdown,
                placeholder: "Type a linked note right here — rich text, checklists, headings, or Markdown…",
                showsHeaderLabel: false,
                accentHex: collection.accentHex,
                minimumEditorHeight: 88
            )

            HStack(spacing: 8) {
                destinationMenuView(dest: dest)

                if collection.isLocked && !dest.isLocked {
                    Image(systemName: "lock.shield")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Protected item link redacted in unlocked Quick Notes")
                }

                Spacer()

                if canSave {
                    Button("Clear") {
                        composerMarkdown = ""
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)

                    Button {
                        saveInlineLinkedNote(openAfterSaving: true)
                    } label: {
                        Image(systemName: "arrow.up.right")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                    .accessibilityLabel("Save and Open Linked Note")
                }

                Button {
                    saveInlineLinkedNote(openAfterSaving: false)
                } label: {
                    Label("Save Note", systemImage: "plus.circle.fill")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .disabled(!canSave)
                .accessibilityIdentifier("ios-save-inline-linked-note-button")
            }
        }
    }

    @ViewBuilder
    private func destinationMenuView(dest: (name: String, icon: String, isLocked: Bool)) -> some View {
        if unlockedNotebooks.isEmpty {
            HStack(spacing: 4) {
                Image(systemName: dest.icon)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(dest.name)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.06), in: Capsule())
        } else {
            Menu {
                Button {
                    selectedDestinationContainerID = nil
                } label: {
                    Label("Quick Notes", systemImage: "bolt.horizontal")
                }

                Divider()

                Section("Notebooks") {
                    ForEach(unlockedNotebooks) { nb in
                        Button {
                            selectedDestinationContainerID = nb.id
                        } label: {
                            Label(nb.name, systemImage: nb.iconName)
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: dest.icon)
                        .font(.caption2)
                    Text(dest.name)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                }
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
        }
    }

    // MARK: - Actions

    private func syncDefaultDestinationIfNeeded() {
        guard !didInitializeDestination else { return }
        selectedDestinationContainerID = store.coreStore.defaultLinkedNoteDestinationContainerID(for: collection)
        didInitializeDestination = true
    }

    private func navigateToNote(_ targetDoc: DocumentRecord) {
        store.selectedCollectionID = targetDoc.collectionID
        store.selectedDocumentID = targetDoc.id
        if horizontalSizeClass != .regular {
            store.collectionsNavPath.append(.document(targetDoc.id))
        }
    }

    private func saveInlineLinkedNote(openAfterSaving: Bool) {
        let markdown = trimmedComposerMarkdown
        guard !markdown.isEmpty else { return }

        do {
            let created = try store.coreStore.createLinkedNoteFromInlineComposer(
                for: document.id,
                markdown: markdown,
                in: effectiveDestinationContainerID,
                embedPreviewCard: true
            )
            composerMarkdown = ""
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            store.privacyRefreshRevision &+= 1
            store.scheduleWidgetSnapshotRefresh()
            store.notifyTutorialLinkedNoteCreated(noteID: created.id, targetDocumentID: document.id)

            if openAfterSaving {
                navigateToNote(created)
            } else {
                withAnimation(.snappy(duration: 0.2, extraBounce: 0)) {
                    _ = expandedNoteIDs.insert(created.id)
                }
                store.showToast("Saved Linked Note")
            }
        } catch {
            store.showToast(error.localizedDescription)
        }
    }

    private func unlinkNote(_ note: DocumentRecord) {
        do {
            _ = try store.coreStore.unlinkDocumentFromNote(
                noteID: note.id,
                targetDocumentID: document.id
            )
            expandedNoteIDs.remove(note.id)
            store.privacyRefreshRevision &+= 1
            store.scheduleWidgetSnapshotRefresh()
            store.showToast("Unlinked Note")
        } catch {
            store.showToast(error.localizedDescription)
        }
    }

    private func promoteLegacyPageBody() {
        do {
            if let created = try store.coreStore.promoteDocumentPageBodyToLinkedNote(
                for: document.id,
                in: effectiveDestinationContainerID,
                embedPreviewCard: true
            ) {
                isEditingLegacyPageBody = false
                legacyPageBodyDraft = ""
                expandedNoteIDs.insert(created.id)
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                store.privacyRefreshRevision &+= 1
                store.scheduleWidgetSnapshotRefresh()
                store.notifyTutorialLinkedNoteCreated(noteID: created.id, targetDocumentID: document.id)
                store.showToast("Converted to Linked Note")
            }
        } catch {
            store.showToast(error.localizedDescription)
        }
    }

    private func updateInlinePreviewSlice(
        for note: DocumentRecord,
        inlineDisplay: CurioLinkedNoteInlineDisplay,
        updatedSlice: String
    ) {
        let latest = store.coreStore.documentsByID[note.id] ?? note
        let payload = store.coreStore.readNotePayload(for: latest)
        let rawLines = payload.bodyMarkdown.components(separatedBy: "\n")
        let prefixCount = min(max(0, inlineDisplay.lineIndexOffset), rawLines.count)
        let sliceLineCount = inlineDisplay.markdown.isEmpty ? 0 : inlineDisplay.markdown.components(separatedBy: "\n").count
        let suffixStart = min(prefixCount + sliceLineCount, rawLines.count)

        let prefixLines = Array(rawLines[0..<prefixCount])
        let suffixLines = Array(rawLines[suffixStart..<rawLines.count])
        let updatedLines = updatedSlice.components(separatedBy: "\n")
        let rebuilt = (prefixLines + updatedLines + suffixLines).joined(separator: "\n")

        do {
            _ = try store.coreStore.updateNoteContent(
                noteID: note.id,
                bodyMarkdown: rebuilt,
                additionalLinkedDocumentIDs: payload.linkedDocumentIDs
            )
            store.privacyRefreshRevision &+= 1
            store.scheduleWidgetSnapshotRefresh()
        } catch {
            store.showToast(error.localizedDescription)
        }
    }
}

// MARK: - Searchable "Link Existing Note" Sheet (iOS & iPadOS)

private struct MobileLinkExistingNoteSheet: View {
    @Bindable var store: MobileWorkspaceStore
    let document: DocumentRecord
    let collection: CollectionSchema

    @Environment(\.dismiss) private var dismiss
    @State private var searchQuery: String = ""

    private var candidateNotes: [CurioLinkableNoteSummary] {
        store.coreStore.linkableNotesForDocument(document.id, matching: searchQuery)
    }

    var body: some View {
        let candidates = candidateNotes

        NavigationStack {
            Group {
                if candidates.isEmpty {
                    ContentUnavailableView(
                        searchQuery.isEmpty ? "No Notes Yet" : "No Matching Notes",
                        systemImage: "note.text",
                        description: Text("Write a linked note directly on the item or create a page in Quick Notes.")
                    )
                } else {
                    List {
                        ForEach(candidates) { entry in
                            Button {
                                toggleLink(for: entry)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: entry.isAlreadyLinked ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(entry.isAlreadyLinked ? Color.accentColor : .secondary)

                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(entry.title)
                                                .font(.body.weight(.medium))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)

                                            Text(entry.containerName)
                                                .font(.caption2.weight(.medium))
                                                .foregroundStyle(.secondary)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color.primary.opacity(0.06), in: Capsule())
                                        }

                                        if !entry.snippet.isEmpty {
                                            Text(entry.snippet)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                    }

                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Link Existing Note")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchQuery, prompt: "Search Quick Notes & Notebooks")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func toggleLink(for entry: CurioLinkableNoteSummary) {
        do {
            if entry.isAlreadyLinked {
                _ = try store.coreStore.unlinkDocumentFromNote(
                    noteID: entry.id,
                    targetDocumentID: document.id
                )
            } else {
                _ = try store.coreStore.appendDocumentLinkToNote(
                    noteID: entry.id,
                    targetDocumentID: document.id
                )
                store.notifyTutorialLinkedNoteCreated(noteID: entry.id, targetDocumentID: document.id)
            }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            store.privacyRefreshRevision &+= 1
            store.scheduleWidgetSnapshotRefresh()
        } catch {
            store.showToast(error.localizedDescription)
        }
    }
}
