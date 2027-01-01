import AppKit
import CurioCore
import SwiftUI

// MARK: - Unified Bottom-of-Document Linked Notes Section (macOS — Picker + Inline Rich Composer)

struct CurioMacUnifiedLinkedNotesCard: View {
    @Bindable var store: WorkspaceStore
    let document: DocumentRecord
    let collection: CollectionSchema

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var composerMarkdown: String = ""
    @State private var selectedDestinationContainerID: UUID? = nil
    @State private var didInitializeDestination: Bool = false
    @State private var isShowingLinkExistingPopover: Bool = false
    @State private var expandedNoteIDs: Set<UUID> = []

    // Legacy item `pageBodyMarkdown` inline editing state (only used when `document.hasPageBody` is non-empty)
    @State private var isEditingLegacyPageBody: Bool = false
    @State private var legacyPageBodyDraft: String = ""

    private var linkedNotes: [DocumentRecord] {
        store.coreStore.notesMentioningDocument(document.id)
    }

    private var unlockedNotebooks: [CollectionSchema] {
        store.userNotebooks.filter { store.isCollectionUnlocked($0) }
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

    var body: some View {
        let notes = linkedNotes
        let totalCount = notes.count + (document.hasPageBody ? 1 : 0)

        VStack(alignment: .leading, spacing: 10) {
            headerRow(totalCount: totalCount)

            if document.hasPageBody || isEditingLegacyPageBody {
                legacyItemPageBodyCard
            }

            if !notes.isEmpty {
                linkedNotesListCard(notes: notes)
            }

            inlineRichComposerCard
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

    private func headerRow(totalCount: Int) -> some View {
        HStack(spacing: 8) {
            Label(
                totalCount == 0 ? "Linked Notes" : "Linked Notes (\(totalCount))",
                systemImage: "note.text"
            )
            .font(CurioTypography.sectionHeader)
            .foregroundStyle(.secondary)

            Spacer()

            Button {
                isShowingLinkExistingPopover = true
            } label: {
                Label("Link Existing…", systemImage: "link.badge.plus")
                    .font(CurioTypography.secondaryMetaMedium)
            }
            .curioPillButton(compact: true)
            .accessibilityIdentifier("mac-link-existing-note-button")
            .popover(isPresented: $isShowingLinkExistingPopover, arrowEdge: .bottom) {
                CurioMacLinkExistingNotePopover(
                    store: store,
                    document: document,
                    collection: collection
                )
            }

            if unlockedNotebooks.isEmpty {
                Button {
                    store.createLinkedNote(for: document, embedPreviewCard: true)
                } label: {
                    Label("Open Blank Note", systemImage: "arrow.up.right.square")
                        .font(CurioTypography.secondaryMetaMedium)
                }
                .curioPillButton(compact: true)
                .help("Create and open a full-page linked note in Quick Notes")
            } else {
                Menu {
                    Button {
                        store.createLinkedNote(for: document, in: nil, embedPreviewCard: true)
                    } label: {
                        Label("New Page in Quick Notes", systemImage: "bolt.horizontal")
                    }

                    Divider()

                    Section("Notebooks") {
                        ForEach(unlockedNotebooks) { nb in
                            Button {
                                store.createLinkedNote(for: document, in: nb.id, embedPreviewCard: true)
                            } label: {
                                Label(nb.name, systemImage: nb.iconName)
                            }
                        }
                    }
                } label: {
                    Label("Open Blank Note", systemImage: "arrow.up.right.square")
                        .font(CurioTypography.secondaryMetaMedium)
                } primaryAction: {
                    store.createLinkedNote(
                        for: document,
                        in: effectiveDestinationContainerID,
                        embedPreviewCard: true
                    )
                }
                .menuStyle(.button)
                .controlSize(.small)
            }
        }
    }

    // MARK: - Linked Notes List Card (With Inline Rich Preview, Checklist Toggling & Unlink)

    private func linkedNotesListCard(notes: [DocumentRecord]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(notes.enumerated()), id: \.element.id) { idx, note in
                let payload = store.coreStore.readNotePayload(for: note)
                let inlineDisplay = store.coreStore.linkedNoteInlineDisplay(
                    for: note,
                    excludingSelfLinkTo: document.id
                )
                let containerName = store.collections.first(where: { $0.id == note.collectionID })?.name ?? "Quick Notes"
                let isExpanded = expandedNoteIDs.contains(note.id)

                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        Button {
                            CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                if isExpanded {
                                    expandedNoteIDs.remove(note.id)
                                } else {
                                    expandedNoteIDs.insert(note.id)
                                }
                            }
                        } label: {
                            Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                .font(CurioTypography.badge)
                                .foregroundStyle(.secondary)
                                .frame(width: 22, height: 22)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(isExpanded ? "Collapse inline note preview" : "Preview note & toggle checklists inline")
                        .accessibilityLabel(isExpanded ? "Collapse note preview" : "Expand note preview")

                        Button {
                            store.navigateToDocument(id: note.id)
                        } label: {
                            HStack(spacing: 11) {
                                CurioSettingsBadgeIcon(systemName: "note.text", colorHex: "#FF9500")

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(payload.title)
                                            .font(CurioTypography.rowTitleSelected)
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)

                                        Text(containerName)
                                            .font(CurioTypography.badge)
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1.5)
                                            .background(Color.primary.opacity(0.06), in: Capsule())

                                        if inlineDisplay.checklistStats.hasItems {
                                            let stats = inlineDisplay.checklistStats
                                            Text(stats.summaryBadge)
                                                .font(CurioTypography.badge.monospacedDigit())
                                                .foregroundStyle(stats.allCompleted ? Color.green : .secondary)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 1.5)
                                                .background(
                                                    (stats.allCompleted ? Color.green.opacity(0.14) : Color.primary.opacity(0.06)),
                                                    in: Capsule()
                                                )
                                        }
                                    }

                                    if !isExpanded && !inlineDisplay.snippet.isEmpty {
                                        Text(inlineDisplay.snippet)
                                            .font(CurioTypography.secondaryMeta)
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
                                store.navigateToDocument(id: note.id)
                            } label: {
                                Label("Open Note", systemImage: "arrow.up.right")
                            }

                            Button {
                                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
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
                                .font(CurioTypography.rowTitle)
                                .foregroundStyle(.secondary)
                                .frame(width: 24, height: 24)
                                .contentShape(Rectangle())
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .help("Linked note actions")
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)

                    if isExpanded {
                        Divider()
                            .padding(.leading, 44)

                        VStack(alignment: .leading, spacing: 8) {
                            if inlineDisplay.markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text("No additional text in this linked note yet.")
                                    .font(CurioTypography.secondaryMeta)
                                    .foregroundStyle(.secondary)
                            } else {
                                CurioMacRichTextFieldView(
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
                                        if let targetID = store.coreStore.resolveInlineLinkDocumentID(qualifier: qualifier) {
                                            CurioFocusHelper.resignActiveTextInput()
                                            store.navigateToDocument(id: targetID)
                                        }
                                    }
                                )
                            }

                            HStack {
                                Button {
                                    store.navigateToDocument(id: note.id)
                                } label: {
                                    Label("Edit in Notes", systemImage: "square.and.pencil")
                                        .font(CurioTypography.captionMetaMedium)
                                }
                                .curioPillButton(compact: true)

                                Spacer()
                            }
                        }
                        .padding(.leading, 44)
                        .padding(.trailing, 14)
                        .padding(.vertical, 10)
                    }
                }

                if idx < notes.count - 1 {
                    Divider().padding(.leading, 44)
                }
            }
        }
        .curioGroupedCard(cornerRadius: CurioConcentricMetrics.cardRadius)
    }

    // MARK: - Legacy / OCR / Lending `pageBodyMarkdown` Card (Unified Into Linked Notes With 1-Click Promotion)

    private var legacyItemPageBodyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Label("Item Note", systemImage: "doc.richtext")
                    .font(CurioTypography.rowTitleSelected)
                    .foregroundStyle(.primary)

                Text("On Item")
                    .font(CurioTypography.badge)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Color.primary.opacity(0.06), in: Capsule())

                Spacer()

                if isEditingLegacyPageBody {
                    Button("Done") {
                        store.updateDocumentPageBody(legacyPageBodyDraft, for: document.id)
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            isEditingLegacyPageBody = false
                        }
                    }
                    .curioPillButton(prominent: true, compact: true)
                } else {
                    Button {
                        promoteLegacyPageBody()
                    } label: {
                        Label("Convert to Linked Note", systemImage: "arrow.triangle.branch")
                            .font(CurioTypography.captionMetaMedium)
                    }
                    .curioPillButton(compact: true)
                    .help("Move this item note into a full Linked Note in \(destinationDisplayInfo.name)")

                    Button {
                        legacyPageBodyDraft = document.pageBodyString
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            isEditingLegacyPageBody = true
                        }
                    } label: {
                        Label("Edit", systemImage: "pencil")
                            .font(CurioTypography.captionMetaMedium)
                    }
                    .curioPillButton(compact: true)
                }
            }

            if isEditingLegacyPageBody {
                CurioMacRichTextEditorCard(
                    title: "Item Note",
                    rawText: $legacyPageBodyDraft,
                    placeholder: "Edit item note…",
                    showsHeaderLabel: false,
                    accentHex: collection.accentHex,
                    minimumEditorHeight: 84,
                    maximumEditorHeight: 220
                )
            } else if let markdown = document.normalizedPageBodyMarkdown {
                CurioMacRichTextFieldView(
                    markdown: markdown,
                    accentHex: collection.accentHex,
                    compact: true,
                    onUpdateMarkdown: { updated in
                        store.updateDocumentPageBody(updated, for: document.id)
                    },
                    onNavigateToDocumentQualifier: { qualifier in
                        if let targetID = store.coreStore.resolveInlineLinkDocumentID(qualifier: qualifier) {
                            CurioFocusHelper.resignActiveTextInput()
                            store.navigateToDocument(id: targetID)
                        }
                    }
                )
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .curioGroupedCard(cornerRadius: CurioConcentricMetrics.cardRadius)
    }

    // MARK: - Inline Craft / Notion–Style Rich Text & Markdown Linked Note Composer

    private var inlineRichComposerCard: some View {
        let dest = destinationDisplayInfo
        let canSave = !trimmedComposerMarkdown.isEmpty

        return VStack(alignment: .leading, spacing: 10) {
            CurioMacRichTextEditorCard(
                title: "Write a Linked Note",
                rawText: $composerMarkdown,
                placeholder: "Type a linked note right here — rich text, checklists, headings, or Markdown…",
                showsHeaderLabel: false,
                accentHex: collection.accentHex,
                minimumEditorHeight: 84,
                maximumEditorHeight: 220
            )

            HStack(spacing: 8) {
                destinationSelectorView(dest: dest)

                if collection.isLocked && !dest.isLocked {
                    Label("Redacted item link", systemImage: "lock.shield")
                        .font(CurioTypography.captionMeta)
                        .foregroundStyle(.secondary)
                        .help("Protected item titles are automatically redacted when saving into an unlocked note container.")
                }

                Spacer()

                if canSave {
                    Button("Clear") {
                        composerMarkdown = ""
                    }
                    .curioPillButton(compact: true)

                    Button {
                        saveInlineLinkedNote(openAfterSaving: true)
                    } label: {
                        Label("Save & Open", systemImage: "arrow.up.right")
                            .font(CurioTypography.secondaryMetaMedium)
                    }
                    .curioPillButton(compact: true)
                }

                Button {
                    saveInlineLinkedNote(openAfterSaving: false)
                } label: {
                    Label("Save Linked Note", systemImage: "plus.circle.fill")
                        .font(CurioTypography.secondaryMetaMedium)
                }
                .curioPillButton(prominent: canSave, compact: true)
                .disabled(!canSave)
                .accessibilityIdentifier("mac-save-inline-linked-note-button")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .curioGroupedCard(cornerRadius: CurioConcentricMetrics.cardRadius)
    }

    @ViewBuilder
    private func destinationSelectorView(dest: (name: String, icon: String, isLocked: Bool)) -> some View {
        if unlockedNotebooks.isEmpty {
            HStack(spacing: 5) {
                Image(systemName: dest.icon)
                    .font(CurioTypography.badge)
                    .foregroundStyle(.secondary)
                Text("Saves to \(dest.name)")
                    .font(CurioTypography.captionMetaMedium)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045),
                in: Capsule()
            )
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
                HStack(spacing: 5) {
                    Image(systemName: dest.icon)
                        .font(CurioTypography.badge)
                    Text(dest.name)
                        .font(CurioTypography.captionMetaMedium)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(CurioTypography.badge)
                        .foregroundStyle(.tertiary)
                }
            }
            .menuStyle(.button)
            .controlSize(.small)
            .help("Choose destination notebook for new linked notes")
        }
    }

    // MARK: - Actions

    private func syncDefaultDestinationIfNeeded() {
        guard !didInitializeDestination else { return }
        selectedDestinationContainerID = store.coreStore.defaultLinkedNoteDestinationContainerID(for: collection)
        didInitializeDestination = true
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
            store.invalidateCachedSidebarDocumentSnapshots()
            store.scheduleWidgetSnapshotRefresh()
            store.notifyTutorialLinkedNoteCreated(noteID: created.id, targetDocumentID: document.id)
            if openAfterSaving {
                CurioFocusHelper.resignActiveTextInput()
                store.navigateToDocument(id: created.id)
            } else {
                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                    expandedNoteIDs.insert(created.id)
                }
            }
        } catch {
            store.alertBannerMessage = error.localizedDescription
        }
    }

    private func unlinkNote(_ note: DocumentRecord) {
        do {
            _ = try store.coreStore.unlinkDocumentFromNote(
                noteID: note.id,
                targetDocumentID: document.id
            )
            expandedNoteIDs.remove(note.id)
            store.invalidateCachedSidebarDocumentSnapshots()
            store.scheduleWidgetSnapshotRefresh()
        } catch {
            store.alertBannerMessage = error.localizedDescription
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
                store.invalidateCachedSidebarDocumentSnapshots()
                store.scheduleWidgetSnapshotRefresh()
                store.notifyTutorialLinkedNoteCreated(noteID: created.id, targetDocumentID: document.id)
            }
        } catch {
            store.alertBannerMessage = error.localizedDescription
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
            store.invalidateCachedSidebarDocumentSnapshots()
            store.scheduleWidgetSnapshotRefresh()
        } catch {
            store.alertBannerMessage = error.localizedDescription
        }
    }
}

// MARK: - Searchable "Link Existing Note" Popover (macOS)

private struct CurioMacLinkExistingNotePopover: View {
    @Bindable var store: WorkspaceStore
    let document: DocumentRecord
    let collection: CollectionSchema

    @Environment(\.dismiss) private var dismiss
    @State private var searchQuery: String = ""

    private var candidateNotes: [CurioLinkableNoteSummary] {
        store.coreStore.linkableNotesForDocument(document.id, matching: searchQuery)
    }

    var body: some View {
        let candidates = candidateNotes

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Link Existing Note", systemImage: "link.badge.plus")
                    .font(CurioTypography.rowTitleSelected)
                    .foregroundStyle(.primary)

                Spacer()

                Button("Done") {
                    dismiss()
                }
                .curioPillButton(compact: true)
            }

            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(CurioTypography.secondaryMeta)
                    .foregroundStyle(.secondary)

                TextField("Search Quick Notes & Notebooks…", text: $searchQuery)
                    .textFieldStyle(.plain)
                    .font(CurioTypography.rowTitle)

                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(CurioTypography.secondaryMeta)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            if candidates.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "note.text")
                        .font(CurioTypography.brandDisplay)
                        .foregroundStyle(.tertiary)
                    Text(searchQuery.isEmpty ? "No notes available yet" : "No matching notes")
                        .font(CurioTypography.rowTitleSelected)
                        .foregroundStyle(.secondary)
                    Text("Write a linked note directly in the composer below or create a new blank page.")
                        .font(CurioTypography.captionMeta)
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(candidates) { entry in
                            Button {
                                toggleLink(for: entry)
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: entry.isAlreadyLinked ? "checkmark.circle.fill" : "circle")
                                        .font(CurioTypography.rowTitle)
                                        .foregroundStyle(entry.isAlreadyLinked ? Color.accentColor : .secondary)

                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(entry.title)
                                                .font(CurioTypography.rowTitleSelected)
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)

                                            Text(entry.containerName)
                                                .font(CurioTypography.badge)
                                                .foregroundStyle(.secondary)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 1.5)
                                                .background(Color.primary.opacity(0.06), in: Capsule())
                                        }

                                        if !entry.snippet.isEmpty {
                                            Text(entry.snippet)
                                                .font(CurioTypography.captionMeta)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                    }

                                    Spacer()
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 7)
                                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .curioInteractiveRowStyle()
                        }
                    }
                }
                .frame(maxHeight: 280)
            }
        }
        .padding(14)
        .frame(width: 380)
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
            store.invalidateCachedSidebarDocumentSnapshots()
            store.scheduleWidgetSnapshotRefresh()
        } catch {
            store.alertBannerMessage = error.localizedDescription
        }
    }
}
