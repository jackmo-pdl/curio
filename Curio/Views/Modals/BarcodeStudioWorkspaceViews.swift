import AppKit
import CurioCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 1. Barcode Destination Kind (`Add to Note…` / `Add to Document…`)

enum MacBarcodeDestinationKind: Identifiable {
    case note(title: String, payload: String, notes: String, symbology: BarcodeSymbologyKind)
    case document(title: String, payload: String, notes: String, symbology: BarcodeSymbologyKind)

    var id: String {
        switch self {
        case .note(_, let payload, _, _):
            return "note-\(payload)"
        case .document(_, let payload, _, _):
            return "doc-\(payload)"
        }
    }
}

// MARK: - 2. Slide-Up Notes-Style Barcode Editor (`MacBarcodeNotesEditorView`)

struct MacBarcodeNotesEditorView: View {
    @Bindable var store: WorkspaceStore

    @Binding var title: String
    @Binding var payload: String
    @Binding var notes: String
    @Binding var symbology: BarcodeSymbologyKind
    @Binding var qrCorrection: BarcodeQRCorrectionLevel
    let timestamp: Date
    let isSavedInStudio: Bool
    let backLabel: String

    let onClose: () -> Void
    let onSaveToStudio: () -> Void
    let onChooseDestination: (MacBarcodeDestinationKind) -> Void
    let onExportPNG: (BarcodeValidationDiagnosis) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var copiedImageFlash: Bool = false
    @State private var isPayloadExpanded: Bool = false
    @State private var showParsedDetailsSheet: Bool = false
    @FocusState private var isPayloadFocused: Bool

    var body: some View {
        let diag = BarcodeEngine.validate(payload: payload, symbology: symbology)
        let parsedDoc = BarcodePayloadParser.parse(payload, symbology: diag.resolvedSymbology)
        let dateStr = timestamp.formatted(date: .long, time: .shortened)
        let headerLine = "\(dateStr)  ·  \(CurioBarcodeFriendlyCopy.friendlyTitle(for: diag.resolvedSymbology))"

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                // Apple Notes Centered Timestamp & Format Line
                Text(headerLine)
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 2)

                // Live Scannable Barcode Stage Card
                if !payload.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    CurioBarcodePreviewCard(
                        payload: payload,
                        symbology: symbology,
                        qrCorrectionLevel: qrCorrection,
                        displaySize: .compact,
                        showsActionRow: true,
                        containerCornerRadius: 16,
                        containerPadding: 8
                    )
                }

                // Apple Notes Large Seamless Editable Title
                TextField(
                    "",
                    text: $title,
                    prompt: Text("Barcode Title").foregroundStyle(.secondary.opacity(0.5))
                )
                .textFieldStyle(.plain)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.primary)
                .padding(.top, 2)

                // Uniform Minimal 3-Action Save List (`Save to Barcode` · `Save to Note` · `Save to Document`)
                CurioFormCard {
                    VStack(spacing: 0) {
                        macEditorActionRow(
                            icon: isSavedInStudio ? "checkmark" : "barcode",
                            title: isSavedInStudio ? "Saved in Studio" : "Save to Barcode",
                            showsChevron: false
                        ) {
                            onSaveToStudio()
                        }

                        Divider().padding(.leading, 40)

                        macEditorActionRow(
                            icon: "note.text",
                            title: "Save to Note",
                            showsChevron: true
                        ) {
                            onChooseDestination(
                                .note(
                                    title: title,
                                    payload: payload,
                                    notes: notes,
                                    symbology: diag.resolvedSymbology
                                )
                            )
                        }

                        Divider().padding(.leading, 40)

                        macEditorActionRow(
                            icon: "doc.text",
                            title: "Save to Document",
                            showsChevron: true
                        ) {
                            onChooseDestination(
                                .document(
                                    title: title,
                                    payload: payload,
                                    notes: notes,
                                    symbology: diag.resolvedSymbology
                                )
                            )
                        }

                        if parsedDoc.isStructured {
                            Divider().padding(.leading, 40)
                            macEditorActionRow(
                                icon: parsedDoc.kind.symbolName,
                                title: "Decoded Details (\(parsedDoc.totalFieldCount))",
                                showsChevron: true
                            ) {
                                showParsedDetailsSheet = true
                            }
                        }
                    }
                }

                // Clean Editable Multi-Line Barcode Content Box
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text("Content")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)

                        Spacer(minLength: 6)

                        Button(isPayloadExpanded ? "Compact" : "Expand") {
                            CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                isPayloadExpanded.toggle()
                            }
                        }
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .buttonStyle(.plain)
                    }

                    ZStack(alignment: .topLeading) {
                        if payload.isEmpty {
                            Text("Barcode data, link, or text…")
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundStyle(.secondary.opacity(0.5))
                                .padding(.horizontal, 13)
                                .padding(.vertical, 10)
                                .allowsHitTesting(false)
                        }

                        TextEditor(text: $payload)
                            .focused($isPayloadFocused)
                            .font(.system(size: 13, design: .monospaced))
                            .scrollContentBackground(.hidden)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .frame(minHeight: isPayloadExpanded ? 196 : 92)
                            .onChange(of: payload) { _, next in
                                if next.contains("\n"), symbology != .auto, !symbology.isTwoDimensional {
                                    symbology = .qr
                                }
                            }
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.07 : 0.04))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                    )
                }

                // Clean Notes Area
                VStack(alignment: .leading, spacing: 6) {
                    Text("Notes")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)

                    ZStack(alignment: .topLeading) {
                        if notes.isEmpty {
                            Text("Add notes…")
                                .font(.system(size: 14))
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 10)
                                .allowsHitTesting(false)
                        }

                        TextEditor(text: $notes)
                            .font(.system(size: 14))
                            .scrollContentBackground(.hidden)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .frame(minHeight: 164)
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.07 : 0.04))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                    )
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 6)
            .padding(.bottom, 26)
            .background(
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        NSApp.keyWindow?.makeFirstResponder(nil)
                    }
            )
            .sheet(isPresented: $showParsedDetailsSheet) {
                MacBarcodeParsedDetailsModalSheet(
                    store: store,
                    payload: payload,
                    symbology: diag.resolvedSymbology,
                    onInsertIntoEditor: { markdown in
                        let trimmedExisting = notes.trimmingCharacters(in: .whitespacesAndNewlines)
                        notes = trimmedExisting.isEmpty ? markdown : (trimmedExisting + "\n\n" + markdown)
                    }
                )
            }
        }
        .curioFluidScroll {
            HStack(spacing: 10) {
                Button {
                    onClose()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11.5, weight: .bold))
                        Text(backLabel)
                            .font(.system(size: 12.5, weight: .medium))
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                }
                .curioGlassButton(shape: .capsule)
                .help("Return to \(backLabel)")

                Spacer()

                Text("Barcode Note")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.primary)

                Spacer()

                Menu {
                    Button {
                        guard diag.isValid else { return }
                        CurioBarcodeClipboardHelper.copyPNG(
                            payload: diag.normalizedPayload,
                            symbology: diag.resolvedSymbology,
                            qrCorrectionLevel: qrCorrection
                        )
                        withAnimation { copiedImageFlash = true }
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 1_200_000_000)
                            withAnimation { copiedImageFlash = false }
                        }
                    } label: {
                        Label("Copy Barcode Image", systemImage: "doc.on.doc")
                    }
                    .disabled(!diag.isValid)

                    Button {
                        let clean = payload.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !clean.isEmpty else { return }
                        CurioBarcodeClipboardHelper.copyText(clean)
                        store.alertBannerMessage = "Copied \(clean)."
                    } label: {
                        Label("Copy Code Text", systemImage: "text.quote")
                    }

                    Divider()

                    Button {
                        onExportPNG(diag)
                    } label: {
                        Label("Save PNG Image…", systemImage: "square.and.arrow.down")
                    }
                    .disabled(!diag.isValid)
                } label: {
                    Image(systemName: copiedImageFlash ? "checkmark" : "square.and.arrow.up")
                        .font(.system(size: 12.5, weight: .semibold))
                        .frame(width: 28, height: 28)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .curioLiquidGlassCircle(interactive: true)
                .help("Export or Copy Barcode")

                Button("Save") {
                    onSaveToStudio()
                    onClose()
                }
                .curioPillButton(prominent: true)
                .disabled(payload.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 20)
            .frame(height: 52)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func macEditorActionRow(
        icon: String,
        title: String,
        showsChevron: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                Spacer()
                if showsChevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 38)
            .contentShape(Rectangle())
        }
        .curioInteractiveRowStyle()
    }
}

// MARK: - 3. Whole-Pill Clickable Action Pill (`MacBarcodeWholeActionPillButton`)

struct MacBarcodeWholeActionPillButton: View {
    let icon: String
    let title: String
    let tint: Color
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
            }
            .allowsHitTesting(false)
            .foregroundStyle(tint)
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(
                Capsule(style: .continuous)
                    .fill(
                        tint.opacity(
                            isHovered
                                ? (colorScheme == .dark ? 0.24 : 0.16)
                                : (colorScheme == .dark ? 0.16 : 0.10)
                        )
                    )
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(tint.opacity(isHovered ? 0.36 : 0.22), lineWidth: 0.85)
            )
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
        .contentShape(Capsule(style: .continuous))
        .onHover { hovering in
            isHovered = hovering
            if hovering {
                NSCursor.pointingHand.set()
            } else {
                NSCursor.arrow.set()
            }
        }
    }
}

// MARK: - 4. Saved Barcodes Library View (`Saved` Tab in Barcode Studio)

struct MacBarcodeSavedLibraryView: View {
    @Bindable var store: WorkspaceStore
    let savedItems: [SavedBarcodeItem]
    let onSelectItem: (SavedBarcodeItem) -> Void
    let onDeleteItem: (UUID) -> Void
    let onStartScan: () -> Void
    let onStartCreate: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if savedItems.isEmpty {
            VStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(Color.accentColor.opacity(colorScheme == .dark ? 0.18 : 0.10))
                        .frame(width: 60, height: 60)
                    Image(systemName: "barcode.viewfinder")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                }

                Text("No Saved Barcodes Yet")
                    .font(.system(size: 16, weight: .semibold))

                Text("Scan a barcode or create one in Barcode Studio, then save it here with notes, links, or checklists.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 320)

                HStack(spacing: 10) {
                    Button("Scan Barcode") {
                        onStartScan()
                    }
                    .curioPillButton()

                    Button("Create Barcode") {
                        onStartCreate()
                    }
                    .curioPillButton(prominent: true)
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 64)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(savedItems) { item in
                    savedBarcodeCard(item)
                }
            }
        }
    }

    private func savedBarcodeCard(_ item: SavedBarcodeItem) -> some View {
        let resolvedSym = item.symbology == .auto ? BarcodeEngine.inferSymbology(for: item.payload) : item.symbology
        let notePreview = CurioNoteMarkdownEngine.cleanPreviewSnippet(from: item.notesMarkdown, maxLength: 88)

        return Button {
            onSelectItem(item)
        } label: {
            HStack(spacing: 13) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.accentColor.opacity(colorScheme == .dark ? 0.18 : 0.10))
                        .frame(width: 44, height: 44)
                    Image(systemName: resolvedSym.symbolName)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }

                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(spacing: 6) {
                        Text(item.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Text(CurioBarcodeFriendlyCopy.shortTitle(for: resolvedSym))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                    }

                    Text(item.payload)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    if !notePreview.isEmpty {
                        Text(notePreview)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.forward")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(colorScheme == .dark ? Color.white.opacity(0.06) : Color.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Open in Barcode Note Editor") {
                onSelectItem(item)
            }
            Button("Copy Code Text") {
                CurioBarcodeClipboardHelper.copyText(item.payload)
                store.alertBannerMessage = "Copied \(item.payload)."
            }
            Divider()
            Button("Delete Saved Barcode", role: .destructive) {
                onDeleteItem(item.id)
            }
        }
    }
}

// MARK: - 5. Two-Step Destination Picker Sheet (`Save to Note` -> New / Existing Note, `Save to Document` -> Collection -> Document)

struct MacBarcodeDestinationPickerSheet: View {
    @Bindable var store: WorkspaceStore
    let destination: MacBarcodeDestinationKind
    let onCompleted: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText: String = ""
    @State private var isSelectingExistingNote: Bool = false
    @State private var selectedCollectionID: UUID?

    private var isChoosingNote: Bool {
        if case .note = destination { return true }
        return false
    }

    private var extractedValues: (title: String, payload: String, notes: String, symbology: BarcodeSymbologyKind) {
        switch destination {
        case .note(let t, let p, let n, let s),
             .document(let t, let p, let n, let s):
            return (t, p.trimmingCharacters(in: .whitespacesAndNewlines), n, s)
        }
    }

    private var unlockedCollections: [CollectionSchema] {
        store.collections.filter { $0.containerKind == .collection && store.isCollectionUnlocked($0) }
    }

    private var selectedCollection: CollectionSchema? {
        guard let selectedCollectionID else { return nil }
        return unlockedCollections.first(where: { $0.id == selectedCollectionID })
    }

    private var candidateNotes: [(doc: DocumentRecord, title: String, notebookName: String)] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return store.orderedDocumentIDs.compactMap { id -> (DocumentRecord, String, String)? in
            guard let doc = store.documentsByID[id],
                  !store.coreStore.isNoteCompletelyEmpty(doc.id),
                  let col = store.collections.first(where: { $0.id == doc.collectionID }),
                  col.containerKind.isNoteContainer,
                  store.isCollectionUnlocked(col) else { return nil }
            let payload = store.coreStore.readNotePayload(for: doc)
            if !q.isEmpty && !payload.title.lowercased().contains(q) && !col.name.lowercased().contains(q) {
                return nil
            }
            return (doc, payload.title, col.name)
        }
    }

    private func documents(in col: CollectionSchema) -> [(doc: DocumentRecord, title: String)] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let fields = store.fieldsByCollection[col.id] ?? []
        return store.documents(in: col.id).compactMap { doc in
            let t = doc.primaryTitle(fields: fields)
            if !q.isEmpty && !t.lowercased().contains(q) && !doc.shortID.lowercased().contains(q) {
                return nil
            }
            return (doc, t)
        }
    }

    private var sheetHeaderTitle: String {
        if isChoosingNote {
            return isSelectingExistingNote ? "Select Note" : "Save to Note"
        }
        if let col = selectedCollection {
            return col.name
        }
        return "Select Collection"
    }

    private var canStepBack: Bool {
        (isChoosingNote && isSelectingExistingNote) || (!isChoosingNote && selectedCollection != nil)
    }

    var body: some View {
        let vals = extractedValues

        ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                if isChoosingNote {
                    if !isSelectingExistingNote {
                        let unlockedNotebooks = store.userNotebooks.filter { store.isCollectionUnlocked($0) }
                        CurioFormCard {
                            VStack(spacing: 0) {
                                Button {
                                    saveToNewNote(containerID: nil, containerLabel: "Quick Notes", vals: vals)
                                } label: {
                                    macPickerRow(
                                        icon: "square.and.pencil",
                                        title: "New Note",
                                        subtitle: nil,
                                        showsChevron: false
                                    )
                                }
                                .curioInteractiveRowStyle()

                                ForEach(unlockedNotebooks) { nb in
                                    Divider().padding(.leading, 42)
                                    Button {
                                        saveToNewNote(containerID: nb.id, containerLabel: nb.name, vals: vals)
                                    } label: {
                                        macPickerRow(
                                            icon: nb.iconName,
                                            title: "New Note in \(nb.name)",
                                            subtitle: nil,
                                            showsChevron: false
                                        )
                                    }
                                    .curioInteractiveRowStyle()
                                }
                            }
                        }

                        CurioFormCard {
                            Button {
                                searchText = ""
                                isSelectingExistingNote = true
                            } label: {
                                macPickerRow(
                                    icon: "note.text",
                                    title: "Existing Note",
                                    subtitle: nil,
                                    showsChevron: true
                                )
                            }
                            .curioInteractiveRowStyle()
                            .disabled(candidateNotes.isEmpty)
                        }
                    } else {
                        searchBar(prompt: "Search notes…")

                        CurioFormCard {
                            if candidateNotes.isEmpty {
                                Text("No matching notes.")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                                    .padding(14)
                            } else {
                                ForEach(Array(candidateNotes.prefix(50).enumerated()), id: \.element.doc.id) { idx, item in
                                    Button {
                                        _ = try? store.coreStore.appendBarcodeAndNotesToNote(
                                            noteID: item.doc.id,
                                            title: vals.title,
                                            payload: vals.payload,
                                            notesMarkdown: vals.notes,
                                            symbology: vals.symbology
                                        )
                                        store.invalidateCachedSidebarDocumentSnapshots()
                                        store.scheduleWidgetSnapshotRefresh()
                                        onCompleted("Added barcode to “\(item.title)”.")
                                        dismiss()
                                    } label: {
                                        macPickerRow(
                                            icon: "note.text",
                                            title: item.title,
                                            subtitle: nil,
                                            showsChevron: false
                                        )
                                    }
                                    .curioInteractiveRowStyle()

                                    if idx < min(50, candidateNotes.count) - 1 {
                                        Divider().padding(.leading, 42)
                                    }
                                }
                            }
                        }
                    }
                } else if let col = selectedCollection {
                    searchBar(prompt: "Search \(col.name)…")

                    let colDocs = documents(in: col)
                    CurioFormCard {
                        if colDocs.isEmpty {
                            Text("No documents in \(col.name) yet.")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                                .padding(14)
                        } else {
                            ForEach(Array(colDocs.enumerated()), id: \.element.doc.id) { idx, item in
                                Button {
                                    _ = try? store.coreStore.applyBarcodeToDocument(
                                        documentID: item.doc.id,
                                        payload: vals.payload,
                                        symbology: vals.symbology,
                                        additionalNoteText: vals.notes
                                    )
                                    store.invalidateCachedSidebarDocumentSnapshots()
                                    onCompleted("Saved barcode to “\(item.title)”.")
                                    dismiss()
                                } label: {
                                    macPickerRow(
                                        icon: "doc.text",
                                        title: item.title,
                                        subtitle: nil,
                                        showsChevron: false
                                    )
                                }
                                .curioInteractiveRowStyle()

                                if idx < colDocs.count - 1 {
                                    Divider().padding(.leading, 42)
                                }
                            }
                        }
                    }

                    CurioFormCard {
                        Button {
                            let fields = store.fieldsByCollection[col.id] ?? []
                            var values: [UUID: FieldValue] = [:]
                            let cleanTitle = vals.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? SavedBarcodeItem.suggestedTitle(for: vals.payload, symbology: vals.symbology)
                                : vals.title
                            if let titleField = fields.first(where: \.isPrimaryTitle) ?? fields.first(where: { $0.kind == .text }) {
                                values[titleField.id] = .text(cleanTitle)
                            }
                            if let created = try? store.coreStore.upsertDocument(
                                DocumentRecord(collectionID: col.id, values: values),
                                editedFieldIDs: Set(values.keys)
                            ) {
                                _ = try? store.coreStore.applyBarcodeToDocument(
                                    documentID: created.id,
                                    payload: vals.payload,
                                    symbology: vals.symbology,
                                    additionalNoteText: vals.notes
                                )
                                store.invalidateCachedSidebarDocumentSnapshots()
                                onCompleted("Saved barcode to new document in \(col.name).")
                                dismiss()
                            }
                        } label: {
                            macPickerRow(
                                icon: "plus",
                                title: "New Document in \(col.name)",
                                subtitle: nil,
                                showsChevron: false
                            )
                        }
                        .curioInteractiveRowStyle()
                    }
                } else {
                    CurioFormCard {
                        if unlockedCollections.isEmpty {
                            Text("Create or unlock a collection first to save this barcode to a document.")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                                .padding(14)
                        } else {
                            ForEach(Array(unlockedCollections.enumerated()), id: \.element.id) { idx, col in
                                Button {
                                    searchText = ""
                                    selectedCollectionID = col.id
                                } label: {
                                    macPickerRow(
                                        icon: col.iconName,
                                        title: col.name,
                                        subtitle: col.formattedItemCount(store.totalDocumentCount(in: col.id)),
                                        showsChevron: true
                                    )
                                }
                                .curioInteractiveRowStyle()

                                if idx < unlockedCollections.count - 1 {
                                    Divider().padding(.leading, 42)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll {
            HStack(spacing: 10) {
                Button {
                    if canStepBack {
                        searchText = ""
                        isSelectingExistingNote = false
                        selectedCollectionID = nil
                    } else {
                        dismiss()
                    }
                } label: {
                    CurioMacToolbarIcon(canStepBack ? "chevron.backward" : "xmark")
                        .frame(width: 24, height: 24)
                }
                .curioGlassButton(shape: .circle)
                .keyboardShortcut(.cancelAction)

                Text(sheetHeaderTitle)
                    .font(.system(size: 14, weight: .semibold))

                Spacer()
            }
            .padding(.horizontal, 20)
            .frame(height: 52)
        }
        .frame(width: 440, height: 460)
    }

    private func saveToNewNote(
        containerID: UUID?,
        containerLabel: String,
        vals: (title: String, payload: String, notes: String, symbology: BarcodeSymbologyKind)
    ) {
        if (try? store.coreStore.createNoteWithBarcode(
            in: containerID,
            title: vals.title,
            payload: vals.payload,
            notesMarkdown: vals.notes,
            symbology: vals.symbology
        )) != nil {
            store.invalidateCachedSidebarDocumentSnapshots()
            store.scheduleWidgetSnapshotRefresh()
            onCompleted("Saved barcode to \(containerLabel).")
        }
        dismiss()
    }

    private func searchBar(prompt: String) -> some View {
        CurioFormCard {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField(
                    "",
                    text: $searchText,
                    prompt: Text(prompt).foregroundStyle(.secondary.opacity(0.55))
                )
                .textFieldStyle(.plain)
                .font(.system(size: 13.5))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
    }

    private func macPickerRow(
        icon: String,
        title: String,
        subtitle: String?,
        showsChevron: Bool
    ) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.primary)
                .frame(width: 19)
            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9.5)
        .contentShape(Rectangle())
    }
}

// MARK: - 5. Structured Barcode Parser Disclosure Row & Progressive-Disclosure Details View (`MacBarcodeParsedDetailsView`)

struct MacParsedBarcodeDisclosureRow: View {
    let parsed: ParsedBarcodeDocument
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: parsed.kind.symbolName)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Color(hex: colorScheme == .dark ? "#5AC8FA" : "#007AFF"))
                    .frame(width: 22)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text("Parsed \(parsed.kind.shortBadgeTitle) Details")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text("\(parsed.totalFieldCount) structured fields · \(parsed.subtitle)")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                Image(systemName: "chevron.forward")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(colorScheme == .dark ? 0.11 : 0.78))
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct MacBarcodeParsedDetailsContentView: View {
    @Bindable var store: WorkspaceStore
    let payload: String
    let symbology: BarcodeSymbologyKind
    var onInsertIntoEditor: ((String) -> Void)?
    var onStatusMessage: ((String) -> Void)?
    var onCompletedDismiss: (() -> Void)?

    @State private var revealedFieldIDs: Set<String> = []
    @State private var copiedFieldID: String?
    @State private var catalogMatch: CatalogSearchItem?
    @State private var isLookingUpCatalog: Bool = false
    @State private var catalogLookupAttemptedOnline: Bool = false
    @State private var didCopyAllFields: Bool = false

    private var parsed: ParsedBarcodeDocument {
        BarcodePayloadParser.parse(payload, symbology: symbology)
    }

    private var catalogLookupCode: (code: String, category: CatalogCategory)? {
        if let isbn = parsed.isbn13ForCatalogLookup {
            return (isbn, .books)
        }
        if let retail = parsed.retailCodeForCatalogLookup {
            return (retail, .generalWiki)
        }
        return nil
    }

    private var unlockedCollections: [CollectionSchema] {
        store.collections.filter {
            $0.containerKind == .collection && store.coreStore.isCollectionUnlocked($0)
        }
    }

    var body: some View {
        let doc = parsed

        VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
            CurioFormCard {
                HStack(spacing: 12) {
                    CurioSettingsBadgeIcon(systemName: doc.kind.symbolName, colorHex: "#007AFF")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(doc.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.primary)
                        Text(doc.kind.displayName)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                .padding(.vertical, 10)
            }

            if let lookup = catalogLookupCode {
                VStack(alignment: .leading, spacing: 6) {
                    CurioSectionHeader(lookup.category == .books ? "Book Catalog Lookup" : "Product Catalog Lookup")
                    CurioFormCard {
                        if let match = catalogMatch {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(match.title)
                                    .font(.system(size: 13.5, weight: .semibold))
                                if !match.creator.isEmpty {
                                    Text(match.creator)
                                        .font(.system(size: 12))
                                        .foregroundStyle(.secondary)
                                }
                                HStack(spacing: 8) {
                                    if let yr = match.year {
                                        Text(String(yr))
                                            .font(.system(size: 11.5, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    }
                                    if !match.genre.isEmpty {
                                        Text(match.genre)
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                if !match.summary.isEmpty {
                                    Text(match.summary)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(4)
                                }
                            }
                            .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                            .padding(.vertical, 10)
                        } else if !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
                            Button {
                                runOnlineCatalogLookup(code: lookup.code, category: lookup.category)
                            } label: {
                                HStack(spacing: 10) {
                                    if isLookingUpCatalog {
                                        ProgressView().controlSize(.small)
                                    } else {
                                        Image(systemName: "sparkle.magnifyingglass")
                                            .foregroundStyle(Color.accentColor)
                                    }
                                    Text(
                                        isLookingUpCatalog
                                            ? "Looking up \(lookup.category == .books ? "book" : "product") details…"
                                            : (catalogLookupAttemptedOnline ? "No online match found — Try Again" : "Look Up \(lookup.category == .books ? "Book" : "Product") Details")
                                    )
                                    .font(.system(size: 13))
                                    Spacer()
                                }
                                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(isLookingUpCatalog)
                        }
                    }
                }
            }

            ForEach(doc.sections) { section in
                VStack(alignment: .leading, spacing: 6) {
                    CurioSectionHeader(section.title)
                    CurioFormCard {
                        ForEach(Array(section.fields.enumerated()), id: \.element.id) { idx, field in
                            macParsedFieldRow(field)
                            if idx < section.fields.count - 1 {
                                CurioFormDivider()
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                CurioSectionHeader("Actions")
                CurioFormCard {
                    if let onInsertIntoEditor {
                        Button {
                            onInsertIntoEditor(formattedMarkdownWithCatalog(doc))
                            onStatusMessage?("Inserted parsed fields into barcode note.")
                            onCompletedDismiss?()
                        } label: {
                            actionRowLabel(title: "Insert into Barcode Note", icon: "text.badge.plus")
                        }
                        .curioInteractiveRowStyle()
                        CurioFormDivider()
                    }

                    Button {
                        saveToQuickNote(doc)
                    } label: {
                        actionRowLabel(title: "Save Parsed Note to Quick Notes", icon: "note.text.badge.plus")
                    }
                    .curioInteractiveRowStyle()

                    if !unlockedCollections.isEmpty {
                        CurioFormDivider()
                        Menu {
                            ForEach(unlockedCollections) { col in
                                Button(col.name) {
                                    createCollectionDocument(in: col)
                                }
                            }
                        } label: {
                            actionRowLabel(title: "Create Document in Collection…", icon: "folder.badge.plus")
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                    }

                    CurioFormDivider()
                    Button {
                        CurioBarcodeClipboardHelper.copyText(doc.formattedKeyValueText())
                        withAnimation(CurioSymbolMicroMotion.quickSpring) {
                            didCopyAllFields = true
                        }
                        onStatusMessage?("Copied all parsed fields.")
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 550_000_000)
                            onCompletedDismiss?()
                        }
                    } label: {
                        actionRowLabel(
                            title: didCopyAllFields ? "Copied All Parsed Fields" : "Copy All Parsed Fields",
                            icon: didCopyAllFields ? "checkmark" : "doc.on.doc",
                            isConfirmed: didCopyAllFields
                        )
                    }
                    .curioInteractiveRowStyle()
                }
            }
        }
        .onAppear {
            if let lookup = catalogLookupCode, catalogMatch == nil {
                catalogMatch = store.coreStore.searchInstantCatalog(
                    query: lookup.code,
                    category: lookup.category,
                    limit: 1
                ).first
            }
        }
    }

    private func actionRowLabel(title: String, icon: String, isConfirmed: Bool = false) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(isConfirmed ? CurioSymbolMicroMotion.confirmGreen : Color.accentColor)
                .curioCopyCheckmarkTransition()
                .frame(width: 20)
            Text(title)
                .font(.system(size: 13.5))
                .foregroundStyle(isConfirmed ? CurioSymbolMicroMotion.confirmGreen : .primary)
            Spacer()
        }
        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func macParsedFieldRow(_ field: ParsedBarcodeField) -> some View {
        let isRevealed = !field.isSensitive || revealedFieldIDs.contains(field.id)
        let displayValue = isRevealed ? field.value : "••••••••"
        let isCopied = (copiedFieldID == field.id)

        HStack(alignment: .center, spacing: 10) {
            Button {
                CurioBarcodeClipboardHelper.copyText(field.value)
                withAnimation(.snappy(duration: 0.16, extraBounce: 0)) {
                    copiedFieldID = field.id
                }
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 1_300_000_000)
                    if copiedFieldID == field.id {
                        withAnimation(.easeOut(duration: 0.18)) {
                            copiedFieldID = nil
                        }
                    }
                }
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    Text(field.label)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)

                    Spacer(minLength: 8)

                    if isCopied {
                        Label("Copied", systemImage: "checkmark")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Color(hex: "#34C759"))
                    } else {
                        Text(displayValue)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.trailing)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Click to copy \(field.label)")

            if field.isSensitive {
                Button {
                    withAnimation(CurioSymbolMicroMotion.revealSpring) {
                        if revealedFieldIDs.contains(field.id) {
                            _ = revealedFieldIDs.remove(field.id)
                        } else {
                            _ = revealedFieldIDs.insert(field.id)
                        }
                    }
                } label: {
                    Image(systemName: isRevealed ? "eye.slash" : "eye")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .curioEyeRevealTransition()
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help(isRevealed ? "Hide \(field.label)" : "Reveal \(field.label)")
            }
        }
        .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
        .padding(.vertical, 8.5)
    }

    private func formattedMarkdownWithCatalog(_ doc: ParsedBarcodeDocument) -> String {
        var chunks: [String] = []
        if let match = catalogMatch {
            var lines = ["### \(match.title)"]
            if !match.creator.isEmpty { lines.append("- **Author / Creator:** \(match.creator)") }
            if let yr = match.year { lines.append("- **Year:** \(yr)") }
            if !match.genre.isEmpty { lines.append("- **Genre:** \(match.genre)") }
            if !match.summary.isEmpty { lines.append("\n\(match.summary)") }
            chunks.append(lines.joined(separator: "\n"))
        }
        let parsedMD = doc.formattedMarkdown(includeHeading: true)
        if !parsedMD.isEmpty {
            chunks.append(parsedMD)
        }
        return chunks.joined(separator: "\n\n")
    }

    private func saveToQuickNote(_ doc: ParsedBarcodeDocument) {
        let resolvedSym = symbology == .auto ? BarcodeEngine.inferSymbology(for: payload) : symbology
        let embedToken = CurioNoteMarkdownEngine.makeBarcodeEmbedToken(payload: payload, symbology: resolvedSym)
        let noteTitle = catalogMatch?.title ?? doc.title
        let body = doc.kind == .aamvaDriverLicense
            ? "\(noteTitle)\n\n\(embedToken)\n\n\(formattedMarkdownWithCatalog(doc))"
            : "# \(noteTitle)\n\n\(embedToken)\n\n\(formattedMarkdownWithCatalog(doc))"
        if let quick = try? store.coreStore.ensureQuickNotesInitialized(seedStarterNoteIfFirstTime: false, scheduleSync: false),
           (try? store.coreStore.createNote(in: quick.id, title: noteTitle, bodyMarkdown: body)) != nil {
            onStatusMessage?("Saved parsed note to Quick Notes.")
            onCompletedDismiss?()
        }
    }

    private func createCollectionDocument(in col: CollectionSchema) {
        if let created = try? store.coreStore.createDocumentFromParsedBarcode(
            in: col.id,
            payload: payload,
            symbology: symbology,
            catalogItem: catalogMatch
        ) {
            let fields = store.fieldsByCollection[col.id] ?? []
            let docTitle = created.primaryTitle(fields: fields)
            onStatusMessage?("Added \"\(docTitle)\" to \(col.name).")
            onCompletedDismiss?()
        }
    }

    private func runOnlineCatalogLookup(code: String, category: CatalogCategory) {
        isLookingUpCatalog = true
        Task { @MainActor in
            let hits = (try? await store.coreStore.searchHybridCatalog(query: code, category: category)) ?? []
            catalogMatch = hits.first
            catalogLookupAttemptedOnline = true
            isLookingUpCatalog = false
        }
    }
}

struct MacBarcodeParsedDetailsModalSheet: View {
    @Bindable var store: WorkspaceStore
    let payload: String
    let symbology: BarcodeSymbologyKind
    var onInsertIntoEditor: ((String) -> Void)?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            MacBarcodeParsedDetailsContentView(
                store: store,
                payload: payload,
                symbology: symbology,
                onInsertIntoEditor: onInsertIntoEditor,
                onCompletedDismiss: { dismiss() }
            )
            .padding(.horizontal, CurioFormMetrics.sheetHorizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 22)
        }
        .curioFluidScroll {
            HStack(spacing: 10) {
                Button {
                    dismiss()
                } label: {
                    CurioMacToolbarIcon("xmark")
                        .frame(width: 24, height: 24)
                }
                .curioGlassButton(shape: .circle)
                .keyboardShortcut(.cancelAction)

                Text("Parsed Barcode")
                    .font(.system(size: 14, weight: .semibold))

                Spacer()
            }
            .padding(.horizontal, 20)
            .frame(height: 52)
        }
        .frame(width: 468, height: 520)
    }
}
