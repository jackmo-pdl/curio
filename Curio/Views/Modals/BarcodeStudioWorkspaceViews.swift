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
                        showsActionRow: true
                    )
                }

                // Apple Notes Large Seamless Editable Title
                TextField(
                    "",
                    text: $title,
                    prompt: Text("Barcode Title").foregroundStyle(.secondary.opacity(0.5))
                )
                .textFieldStyle(.plain)
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(.primary)
                .padding(.top, 2)

                // Whole-Button Clickable Destination & Save Pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        MacBarcodeWholeActionPillButton(
                            icon: isSavedInStudio ? "checkmark.circle.fill" : "bookmark.fill",
                            title: isSavedInStudio ? "Saved in Studio" : "Save to Studio",
                            tint: isSavedInStudio ? Color(hex: "#34C759") : Color(hex: "#007AFF")
                        ) {
                            onSaveToStudio()
                        }

                        if parsedDoc.isStructured {
                            MacBarcodeWholeActionPillButton(
                                icon: parsedDoc.kind.symbolName,
                                title: "Parsed (\(parsedDoc.totalFieldCount))",
                                tint: Color(hex: "#0A84FF")
                            ) {
                                showParsedDetailsSheet = true
                            }
                        }

                        MacBarcodeWholeActionPillButton(
                            icon: "note.text.badge.plus",
                            title: "Add to Note…",
                            tint: Color(hex: "#FF9500")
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

                        MacBarcodeWholeActionPillButton(
                            icon: "folder.badge.plus",
                            title: "Add to Document…",
                            tint: Color(hex: "#5856D6")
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
                    }
                    .padding(.vertical, 2)
                }
                .curioSmoothScrollFade(axes: .horizontal, fadeLength: 18)

                // Clean Editable Multi-Line Barcode Content Box
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text("BARCODE CONTENT")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)

                        Spacer(minLength: 6)

                        if !payload.isEmpty {
                            let lineCount = max(1, payload.components(separatedBy: .newlines).count)
                            Text(lineCount > 1 ? "\(lineCount) lines · \(payload.count) chars" : "\(payload.count) chars")
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }

                        Button {
                            CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                isPayloadExpanded.toggle()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: isPayloadExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                                    .font(.system(size: 9.5, weight: .semibold))
                                Text(isPayloadExpanded ? "Compact" : "Larger")
                                    .font(.system(size: 10.5, weight: .semibold))
                            }
                            .foregroundStyle(Color(hex: "#007AFF"))
                            .padding(.horizontal, 8)
                            .frame(height: 21)
                            .background(Color(hex: "#007AFF").opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    ZStack(alignment: .topLeading) {
                        if payload.isEmpty {
                            Text("Type or paste barcode data, links, or multi-line text (Return adds a new line)…")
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
                            .frame(minHeight: isPayloadExpanded ? 196 : 96)
                            .onChange(of: payload) { _, next in
                                if next.contains("\n"), symbology != .auto, !symbology.isTwoDimensional {
                                    symbology = .qr
                                }
                            }
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(
                                isPayloadFocused
                                    ? Color(hex: "#007AFF").opacity(0.45)
                                    : Color.primary.opacity(0.08),
                                lineWidth: isPayloadFocused ? 1.15 : 0.75
                            )
                    )
                }

                Rectangle()
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.09))
                    .frame(height: 1)
                    .padding(.vertical, 2)

                // Seamless Apple Notes Writing Canvas
                ZStack(alignment: .topLeading) {
                    if notes.isEmpty {
                        Text("Write notes, serial details, links, or checklists for this barcode…")
                            .font(.system(size: 14.5))
                            .foregroundStyle(.tertiary)
                            .padding(.top, 6)
                            .padding(.leading, 5)
                            .allowsHitTesting(false)
                    }

                    TextEditor(text: $notes)
                        .font(.system(size: 14.5))
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 196)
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

// MARK: - 5. Destination Picker Sheet (`Add to Note…` / `Add to Document…`)

struct MacBarcodeDestinationPickerSheet: View {
    @Bindable var store: WorkspaceStore
    let destination: MacBarcodeDestinationKind
    let onCompleted: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText: String = ""

    private var isChoosingNote: Bool {
        if case .note = destination { return true }
        return false
    }

    private var extractedValues: (title: String, payload: String, notes: String, symbology: BarcodeSymbologyKind) {
        switch destination {
        case .note(let t, let p, let n, let s),
             .document(let t, let p, let n, let s):
            let cleanPayload = p.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanTitle = t.trimmingCharacters(in: .whitespacesAndNewlines)
            return (
                cleanTitle.isEmpty ? SavedBarcodeItem.suggestedTitle(for: cleanPayload, symbology: s) : cleanTitle,
                cleanPayload,
                n,
                s
            )
        }
    }

    private var candidateNotes: [(doc: DocumentRecord, title: String, notebookName: String)] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return store.orderedDocumentIDs.compactMap { id -> (DocumentRecord, String, String)? in
            guard let doc = store.documentsByID[id],
                  let col = store.collections.first(where: { $0.id == doc.collectionID }),
                  col.containerKind.isNoteContainer,
                  store.isCollectionUnlocked(col) else { return nil }
            let payload = store.coreStore.readNotePayload(for: doc)
            if !q.isEmpty
                && !payload.title.lowercased().contains(q)
                && !col.name.lowercased().contains(q) {
                return nil
            }
            return (doc, payload.title, col.name)
        }
    }

    private var candidateDocuments: [(doc: DocumentRecord, title: String, col: CollectionSchema)] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return store.orderedDocumentIDs.compactMap { id -> (DocumentRecord, String, CollectionSchema)? in
            guard let doc = store.documentsByID[id],
                  let col = store.collections.first(where: { $0.id == doc.collectionID }),
                  col.containerKind == .collection,
                  store.isCollectionUnlocked(col) else { return nil }
            let title = doc.primaryTitle(fields: store.fieldsByCollection[col.id] ?? [])
            if !q.isEmpty
                && !title.lowercased().contains(q)
                && !col.name.lowercased().contains(q) {
                return nil
            }
            return (doc, title, col)
        }
    }

    var body: some View {
        let vals = extractedValues

        ScrollView {
            VStack(alignment: .leading, spacing: CurioFormMetrics.cardSpacing) {
                CurioFormCard {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                        TextField(
                            "",
                            text: $searchText,
                            prompt: Text(isChoosingNote ? "Search notes…" : "Search documents…")
                                .foregroundStyle(.secondary.opacity(0.55))
                        )
                        .textFieldStyle(.plain)
                        .font(.system(size: 13.5))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }

                if isChoosingNote {
                    CurioFormCard {
                        Button {
                            let qn = try? store.coreStore.ensureQuickNotesInitialized(scheduleSync: false)
                            var bodyLines: [String] = [
                                "# \(vals.title)",
                                "",
                                "[[barcode:\(vals.symbology.rawValue)|\(vals.payload)]]"
                            ]
                            let trimmedNotes = vals.notes.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !trimmedNotes.isEmpty {
                                bodyLines.append("")
                                bodyLines.append(trimmedNotes)
                            }
                            if let created = try? store.coreStore.createNote(
                                in: qn?.id,
                                title: vals.title,
                                bodyMarkdown: bodyLines.joined(separator: "\n")
                            ) {
                                _ = created
                                try? store.reloadFromDatabase()
                                store.invalidateCachedSidebarDocumentSnapshots()
                                onCompleted("Saved as new Note in Quick Notes.")
                            }
                            dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                CurioSettingsBadgeIcon(systemName: "plus.circle.fill", colorHex: "#FF9500")
                                VStack(alignment: .leading, spacing: 1.5) {
                                    Text("New Note in Quick Notes")
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(.primary)
                                    Text("Creates \"\(vals.title)\" with embedded barcode")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .curioInteractiveRowStyle()
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        CurioSectionHeader("Existing Notes")
                        CurioFormCard {
                            if candidateNotes.isEmpty {
                                Text("No matching notes found.")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                                    .padding(14)
                            } else {
                                ForEach(Array(candidateNotes.prefix(40).enumerated()), id: \.element.doc.id) { idx, item in
                                    Button {
                                        _ = try? store.coreStore.appendBarcodeAndNotesToNote(
                                            noteID: item.doc.id,
                                            title: vals.title,
                                            payload: vals.payload,
                                            notesMarkdown: vals.notes,
                                            symbology: vals.symbology
                                        )
                                        try? store.reloadFromDatabase()
                                        store.invalidateCachedSidebarDocumentSnapshots()
                                        onCompleted("Added to \"\(item.title)\".")
                                        dismiss()
                                    } label: {
                                        HStack(spacing: 12) {
                                            CurioSettingsBadgeIcon(systemName: "note.text", colorHex: "#FF9500")
                                            VStack(alignment: .leading, spacing: 1.5) {
                                                Text(item.title)
                                                    .font(.system(size: 13.5, weight: .medium))
                                                    .foregroundStyle(.primary)
                                                    .lineLimit(1)
                                                Text(item.notebookName)
                                                    .font(.system(size: 11.5))
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }
                                            Spacer()
                                            Image(systemName: "plus.circle")
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(Color.accentColor)
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 9.5)
                                        .contentShape(Rectangle())
                                    }
                                    .curioInteractiveRowStyle()

                                    if idx < min(40, candidateNotes.count) - 1 {
                                        Divider().padding(.leading, 54)
                                    }
                                }
                            }
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        CurioSectionHeader("Collection Documents")
                        CurioFormCard {
                            if candidateDocuments.isEmpty {
                                Text("No matching documents found.")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                                    .padding(14)
                            } else {
                                ForEach(Array(candidateDocuments.prefix(50).enumerated()), id: \.element.doc.id) { idx, item in
                                    Button {
                                        _ = try? store.coreStore.applyBarcodeToDocument(
                                            documentID: item.doc.id,
                                            payload: vals.payload,
                                            symbology: vals.symbology,
                                            additionalNoteText: vals.notes
                                        )
                                        try? store.reloadFromDatabase()
                                        store.invalidateCachedSidebarDocumentSnapshots()
                                        onCompleted("Saved barcode to \"\(item.title)\".")
                                        dismiss()
                                    } label: {
                                        HStack(spacing: 12) {
                                            CurioSettingsBadgeIcon(systemName: item.col.iconName, colorHex: item.col.accentHex)
                                            VStack(alignment: .leading, spacing: 1.5) {
                                                Text(item.title)
                                                    .font(.system(size: 13.5, weight: .medium))
                                                    .foregroundStyle(.primary)
                                                    .lineLimit(1)
                                                Text(item.col.name)
                                                    .font(.system(size: 11.5))
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }
                                            Spacer()
                                            Image(systemName: "plus.circle")
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(Color.accentColor)
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 9.5)
                                        .contentShape(Rectangle())
                                    }
                                    .curioInteractiveRowStyle()

                                    if idx < min(50, candidateDocuments.count) - 1 {
                                        Divider().padding(.leading, 54)
                                    }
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
                    dismiss()
                } label: {
                    CurioMacToolbarIcon("xmark")
                        .frame(width: 24, height: 24)
                }
                .curioGlassButton(shape: .circle)
                .keyboardShortcut(.cancelAction)

                Text(isChoosingNote ? "Add Barcode to Note" : "Add Barcode to Document")
                    .font(.system(size: 14, weight: .semibold))

                Spacer()
            }
            .padding(.horizontal, 20)
            .frame(height: 52)
        }
        .frame(width: 456, height: 488)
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
                        onStatusMessage?("Copied all parsed fields.")
                        onCompletedDismiss?()
                    } label: {
                        actionRowLabel(title: "Copy All Parsed Fields", icon: "doc.on.doc")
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

    private func actionRowLabel(title: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 20)
            Text(title)
                .font(.system(size: 13.5))
                .foregroundStyle(.primary)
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
                    if revealedFieldIDs.contains(field.id) {
                        revealedFieldIDs.remove(field.id)
                    } else {
                        revealedFieldIDs.insert(field.id)
                    }
                } label: {
                    Image(systemName: isRevealed ? "eye.slash" : "eye")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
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
        let body = "# \(noteTitle)\n\n\(embedToken)\n\n\(formattedMarkdownWithCatalog(doc))"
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
