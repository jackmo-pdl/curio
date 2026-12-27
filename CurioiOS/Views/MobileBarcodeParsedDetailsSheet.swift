import CurioCore
import SwiftUI
import UIKit

public struct MobileParsedBarcodeRequest: Identifiable {
    public let id = UUID()
    public let payload: String
    public let symbology: BarcodeSymbologyKind
    public let canInsertIntoActiveEditor: Bool

    public init(
        payload: String,
        symbology: BarcodeSymbologyKind,
        canInsertIntoActiveEditor: Bool = false
    ) {
        self.payload = payload
        self.symbology = symbology
        self.canInsertIntoActiveEditor = canInsertIntoActiveEditor
    }
}

struct MobileParsedBarcodeDisclosureRow: View {
    let parsed: ParsedBarcodeDocument
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: parsed.kind.symbolName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color(hex: colorScheme == .dark ? "#5AC8FA" : "#007AFF"))
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text("Parsed \(parsed.kind.shortBadgeTitle) Details")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("\(parsed.totalFieldCount) structured fields — \(parsed.subtitle)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white.opacity(colorScheme == .dark ? 0.11 : 0.78))
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct MobileBarcodeParsedDetailsSheet: View {
    @Bindable var store: MobileWorkspaceStore
    let request: MobileParsedBarcodeRequest
    var onInsertIntoEditor: ((String) -> Void)?
    var onStatusMessage: ((String) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var revealedFieldIDs: Set<String> = []
    @State private var copiedFieldID: String?
    @State private var catalogMatch: CatalogSearchItem?
    @State private var isLookingUpCatalog: Bool = false
    @State private var catalogLookupAttemptedOnline: Bool = false
    @State private var showCollectionPicker: Bool = false
    @State private var didCopyAllFields: Bool = false

    private var parsed: ParsedBarcodeDocument {
        BarcodePayloadParser.parse(request.payload, symbology: request.symbology)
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

        NavigationStack {
            List {
                Section {
                    HStack(spacing: 13) {
                        CurioMobileBadgeIcon(
                            systemName: doc.kind.symbolName,
                            colorHex: "#007AFF",
                            size: 38
                        )
                        VStack(alignment: .leading, spacing: 3) {
                            Text(doc.title)
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text(doc.kind.displayName)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if let lookup = catalogLookupCode {
                    Section {
                        if let match = catalogMatch {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(match.title)
                                    .font(.subheadline.weight(.semibold))
                                if !match.creator.isEmpty {
                                    Text(match.creator)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                                HStack(spacing: 8) {
                                    if let yr = match.year {
                                        Text(String(yr))
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                    if !match.genre.isEmpty {
                                        Text(match.genre)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                if !match.summary.isEmpty {
                                    Text(match.summary)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(4)
                                        .padding(.top, 2)
                                }
                            }
                            .padding(.vertical, 4)
                        } else if !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
                            Button {
                                runOnlineCatalogLookup(code: lookup.code, category: lookup.category)
                            } label: {
                                HStack(spacing: 10) {
                                    if isLookingUpCatalog {
                                        ProgressView()
                                    } else {
                                        Image(systemName: "sparkle.magnifyingglass")
                                            .foregroundStyle(Color.accentColor)
                                    }
                                    Text(
                                        isLookingUpCatalog
                                            ? "Looking up \(lookup.category == .books ? "book" : "product") details…"
                                            : (catalogLookupAttemptedOnline ? "No online match found — Try Again" : "Look Up \(lookup.category == .books ? "Book" : "Product") Details")
                                    )
                                }
                            }
                            .disabled(isLookingUpCatalog)
                        }
                    } header: {
                        CurioMobileSectionHeader(lookup.category == .books ? "Book Catalog Lookup" : "Product Catalog Lookup")
                    }
                    .textCase(nil)
                }

                ForEach(doc.sections) { section in
                    Section {
                        ForEach(section.fields) { field in
                            parsedFieldRow(field)
                        }
                    } header: {
                        CurioMobileSectionHeader(section.title)
                    }
                    .textCase(nil)
                }

                Section {
                    if request.canInsertIntoActiveEditor, let onInsertIntoEditor {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            onInsertIntoEditor(formattedMarkdownWithCatalog(doc))
                            onStatusMessage?("Inserted parsed fields into barcode note")
                            dismiss()
                        } label: {
                            Label("Insert into Barcode Note", systemImage: "text.badge.plus")
                        }
                    }

                    Button {
                        saveToQuickNote(doc)
                    } label: {
                        Label("Save Parsed Note to Quick Notes", systemImage: "note.text.badge.plus")
                    }

                    if !unlockedCollections.isEmpty {
                        Button {
                            showCollectionPicker = true
                        } label: {
                            Label("Create Document in Collection…", systemImage: "folder.badge.plus")
                        }
                    }

                    Button {
                        CurioBarcodeClipboardHelper.copyText(
                            doc.formattedKeyValueText(),
                            forceSensitive: doc.allFields.contains(where: \.isSensitive)
                        )
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        withAnimation(CurioSymbolMicroMotion.quickSpring) {
                            didCopyAllFields = true
                        }
                        onStatusMessage?("Copied all parsed fields")
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 550_000_000)
                            dismiss()
                        }
                    } label: {
                        Label(
                            didCopyAllFields ? "Copied All Parsed Fields" : "Copy All Parsed Fields",
                            systemImage: didCopyAllFields ? "checkmark" : "doc.on.doc"
                        )
                        .foregroundStyle(didCopyAllFields ? CurioSymbolMicroMotion.confirmGreen : Color.accentColor)
                        .curioCopyCheckmarkTransition()
                    }
                } header: {
                    CurioMobileSectionHeader("Actions")
                }
                .textCase(nil)
            }
            .navigationTitle("Parsed Barcode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        CurioAppleToolbarIcon("checkmark")
                    }
                    .accessibilityLabel("Done")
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
            .sheet(isPresented: $showCollectionPicker) {
                MobileCollectionDestinationSheet(
                    store: store,
                    navigationTitle: "Select Collection"
                ) { col in
                    createCollectionDocument(in: col)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private func parsedFieldRow(_ field: ParsedBarcodeField) -> some View {
        let isRevealed = !field.isSensitive || revealedFieldIDs.contains(field.id)
        let displayValue = isRevealed ? field.value : "••••••••"
        let isCopied = (copiedFieldID == field.id)

        HStack(alignment: .top, spacing: 12) {
            Button {
                CurioBarcodeClipboardHelper.copyText(field.value, forceSensitive: field.isSensitive)
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.snappy(duration: 0.16, extraBounce: 0)) {
                    copiedFieldID = field.id
                }
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 1_400_000_000)
                    if copiedFieldID == field.id {
                        withAnimation(.easeOut(duration: 0.18)) {
                            copiedFieldID = nil
                        }
                    }
                }
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    Text(field.label)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    Spacer(minLength: 8)

                    if isCopied {
                        Label("Copied", systemImage: "checkmark")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color(hex: "#34C759"))
                    } else {
                        Text(displayValue)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.trailing)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if field.isSensitive {
                Button {
                    CurioSymbolMicroMotion.fireLightImpact()
                    withAnimation(CurioSymbolMicroMotion.revealSpring) {
                        if revealedFieldIDs.contains(field.id) {
                            _ = revealedFieldIDs.remove(field.id)
                        } else {
                            _ = revealedFieldIDs.insert(field.id)
                        }
                    }
                } label: {
                    Image(systemName: isRevealed ? "eye.slash" : "eye")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.secondary)
                        .curioEyeRevealTransition()
                        .frame(width: 26, height: 24)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(isRevealed ? "Hide \(field.label)" : "Reveal \(field.label)")
            }
        }
        .padding(.vertical, 2)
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
        let resolvedSym = request.symbology == .auto ? BarcodeEngine.inferSymbology(for: request.payload) : request.symbology
        let embedToken = CurioNoteMarkdownEngine.makeBarcodeEmbedToken(payload: request.payload, symbology: resolvedSym)
        let noteTitle = catalogMatch?.title ?? doc.title
        let body = doc.kind == .aamvaDriverLicense
            ? "\(noteTitle)\n\n\(embedToken)\n\n\(formattedMarkdownWithCatalog(doc))"
            : "# \(noteTitle)\n\n\(embedToken)\n\n\(formattedMarkdownWithCatalog(doc))"
        if let quickID = store.quickNotesCollection?.id ?? (try? store.coreStore.ensureQuickNotesInitialized(seedStarterNoteIfFirstTime: false, scheduleSync: false))?.id,
           (try? store.coreStore.createNote(in: quickID, title: noteTitle, bodyMarkdown: body)) != nil {
            store.privacyRefreshRevision &+= 1
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            onStatusMessage?("Saved parsed note to Quick Notes")
            dismiss()
        }
    }

    private func createCollectionDocument(in col: CollectionSchema) {
        do {
            let created = try store.coreStore.createDocumentFromParsedBarcode(
                in: col.id,
                payload: request.payload,
                symbology: request.symbology,
                catalogItem: catalogMatch
            )
            store.privacyRefreshRevision &+= 1
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            let docTitle = created.primaryTitle(fields: store.fields(for: col.id))
            onStatusMessage?("Added \"\(docTitle)\" to \(col.name)")
            dismiss()
        } catch {
            onStatusMessage?(error.localizedDescription)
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

// MARK: - Two-Step Barcode Destination Picker (`Save to Note` -> New / Existing Note, `Save to Document` -> Collection -> Document)

enum MobileBarcodeDestinationKind: Identifiable {
    case note(title: String, payload: String, notes: String, symbology: BarcodeSymbologyKind)
    case document(title: String, payload: String, notes: String, symbology: BarcodeSymbologyKind)

    var id: String {
        switch self {
        case .note(_, let p, _, _): return "note-\(p)"
        case .document(_, let p, _, _): return "doc-\(p)"
        }
    }
}

struct MobileBarcodeDestinationPickerSheet: View {
    @Bindable var store: MobileWorkspaceStore
    let destination: MobileBarcodeDestinationKind
    var onCompleted: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            switch destination {
            case .note(let title, let payload, let notes, let symbology):
                noteModeRootList(title: title, payload: payload, notes: notes, symbology: symbology)
                    .navigationTitle("Save to Note")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { dismiss() }
                        }
                    }

            case .document(let title, let payload, let notes, let symbology):
                collectionSelectionList(title: title, payload: payload, notes: notes, symbology: symbology)
                    .navigationTitle("Select Collection")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { dismiss() }
                        }
                    }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func noteModeRootList(
        title: String,
        payload: String,
        notes: String,
        symbology: BarcodeSymbologyKind
    ) -> some View {
        let unlockedNotebooks = store.userNotebooks.filter { store.coreStore.isCollectionUnlocked($0) }
        let unlockedNoteCols = store.coreStore.allNoteContainers.filter { store.coreStore.isCollectionUnlocked($0) }
        let totalExistingNotes = unlockedNoteCols.reduce(0) { acc, col in
            acc + store.documents(in: col.id).filter { !store.coreStore.isNoteCompletelyEmpty($0.id) }.count
        }

        return List {
            Section {
                Button {
                    saveBarcodeToNewNote(
                        containerID: nil,
                        containerLabel: "Quick Notes",
                        title: title,
                        payload: payload,
                        notes: notes,
                        symbology: symbology
                    )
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
                        saveBarcodeToNewNote(
                            containerID: nb.id,
                            containerLabel: nb.name,
                            title: title,
                            payload: payload,
                            notes: notes,
                            symbology: symbology
                        )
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
                    MobileBarcodeExistingNoteListScreen(
                        store: store,
                        title: title,
                        payload: payload,
                        notes: notes,
                        symbology: symbology,
                        onCompleted: { msg in
                            onCompleted(msg)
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
    }

    private func saveBarcodeToNewNote(
        containerID: UUID?,
        containerLabel: String,
        title: String,
        payload: String,
        notes: String,
        symbology: BarcodeSymbologyKind
    ) {
        if (try? store.coreStore.createNoteWithBarcode(
            in: containerID,
            title: title,
            payload: payload,
            notesMarkdown: notes,
            symbology: symbology
        )) != nil {
            store.privacyRefreshRevision &+= 1
            store.scheduleWidgetSnapshotRefresh()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            onCompleted("Saved barcode to \(containerLabel)")
            dismiss()
        }
    }

    private func collectionSelectionList(
        title: String,
        payload: String,
        notes: String,
        symbology: BarcodeSymbologyKind
    ) -> some View {
        let unlockedCols = store.collections.filter {
            $0.containerKind == .collection && store.coreStore.isCollectionUnlocked($0)
        }

        return List {
            if unlockedCols.isEmpty {
                ContentUnavailableView(
                    "No Unlocked Collections",
                    systemImage: "folder",
                    description: Text("Create or unlock a collection first to save this barcode to a document.")
                )
            } else {
                Section {
                    ForEach(unlockedCols) { col in
                        let docCount = store.documents(in: col.id).count
                        NavigationLink {
                            MobileBarcodeCollectionDocumentListScreen(
                                store: store,
                                collection: col,
                                title: title,
                                payload: payload,
                                notes: notes,
                                symbology: symbology,
                                onCompleted: { msg in
                                    onCompleted(msg)
                                    dismiss()
                                }
                            )
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: col.iconName)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .frame(width: 24)
                                Text(col.name)
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text("\(docCount)")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }
}

private struct MobileBarcodeExistingNoteListScreen: View {
    @Bindable var store: MobileWorkspaceStore
    let title: String
    let payload: String
    let notes: String
    let symbology: BarcodeSymbologyKind
    var onCompleted: (String) -> Void

    @State private var searchText: String = ""

    var body: some View {
        let unlockedNoteCols = store.coreStore.allNoteContainers.filter { store.coreStore.isCollectionUnlocked($0) }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        List {
            ForEach(unlockedNoteCols) { col in
                let colNotes: [(doc: DocumentRecord, noteTitle: String)] = store.documents(in: col.id)
                    .compactMap { doc in
                        guard !store.coreStore.isNoteCompletelyEmpty(doc.id) else { return nil }
                        let t = store.coreStore.readNotePayload(for: doc).title
                        guard q.isEmpty || t.lowercased().contains(q) || col.name.lowercased().contains(q) else { return nil }
                        return (doc, t)
                    }
                    .sorted { $0.doc.updatedAt > $1.doc.updatedAt }

                if !colNotes.isEmpty {
                    Section {
                        ForEach(colNotes, id: \.doc.id) { item in
                            Button {
                                if (try? store.coreStore.appendBarcodeAndNotesToNote(
                                    noteID: item.doc.id,
                                    title: title,
                                    payload: payload,
                                    notesMarkdown: notes,
                                    symbology: symbology
                                )) != nil {
                                    store.privacyRefreshRevision &+= 1
                                    store.scheduleWidgetSnapshotRefresh()
                                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                                    onCompleted("Added barcode to “\(item.noteTitle)”")
                                }
                            } label: {
                                CurioMobileSlideUpPickerRow(
                                    iconName: "note.text",
                                    title: item.noteTitle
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

private struct MobileBarcodeCollectionDocumentListScreen: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    let title: String
    let payload: String
    let notes: String
    let symbology: BarcodeSymbologyKind
    var onCompleted: (String) -> Void

    @State private var searchText: String = ""

    var body: some View {
        let fields = store.fields(for: collection.id)
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let docs: [(doc: DocumentRecord, docTitle: String)] = store.documents(in: collection.id).compactMap { doc in
            let t = doc.primaryTitle(fields: fields)
            guard q.isEmpty || t.lowercased().contains(q) || doc.shortID.lowercased().contains(q) else { return nil }
            return (doc, t)
        }

        List {
            if !docs.isEmpty {
                Section {
                    ForEach(docs, id: \.doc.id) { item in
                        Button {
                            if (try? store.coreStore.applyBarcodeToDocument(
                                documentID: item.doc.id,
                                payload: payload,
                                symbology: symbology,
                                additionalNoteText: notes
                            )) != nil {
                                store.privacyRefreshRevision &+= 1
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                                onCompleted("Saved barcode to “\(item.docTitle)”")
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "doc.text")
                                    .foregroundStyle(.secondary)
                                Text(item.docTitle)
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }

            Section {
                Button {
                    let parsed = BarcodePayloadParser.parse(payload, symbology: symbology)
                    let instantCatalog: CatalogSearchItem? = {
                        if let isbn = parsed.isbn13ForCatalogLookup {
                            return store.coreStore.searchInstantCatalog(query: isbn, category: .books, limit: 1).first
                        }
                        if let retail = parsed.retailCodeForCatalogLookup {
                            return store.coreStore.searchInstantCatalog(query: retail, category: .generalWiki, limit: 1).first
                        }
                        return nil
                    }()

                    if (parsed.isStructured || instantCatalog != nil),
                       let created = try? store.coreStore.createDocumentFromParsedBarcode(
                           in: collection.id,
                           payload: payload,
                           symbology: symbology,
                           catalogItem: instantCatalog
                       ) {
                        let cleanNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !cleanNotes.isEmpty {
                            _ = try? store.coreStore.applyBarcodeToDocument(
                                documentID: created.id,
                                payload: payload,
                                symbology: symbology,
                                additionalNoteText: cleanNotes
                            )
                        }
                        store.privacyRefreshRevision &+= 1
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        onCompleted("Saved to new document in \(collection.name)")
                        return
                    }

                    var values: [UUID: FieldValue] = [:]
                    let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? SavedBarcodeItem.suggestedTitle(for: payload, symbology: symbology)
                        : title
                    if let titleField = fields.first(where: \.isPrimaryTitle) ?? fields.first(where: { $0.kind == .text }) {
                        values[titleField.id] = .text(cleanTitle)
                    }
                    if let created = try? store.coreStore.upsertDocument(
                        DocumentRecord(collectionID: collection.id, values: values),
                        editedFieldIDs: Set(values.keys)
                    ) {
                        _ = try? store.coreStore.applyBarcodeToDocument(
                            documentID: created.id,
                            payload: payload,
                            symbology: symbology,
                            additionalNoteText: notes
                        )
                        store.privacyRefreshRevision &+= 1
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        onCompleted("Saved to new document in \(collection.name)")
                    }
                } label: {
                    CurioMobileSlideUpPickerRow(
                        iconName: "square.and.pencil",
                        title: "New Document in \(collection.name)",
                        tintBlue: true
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .listStyle(.insetGrouped)
        .searchable(text: $searchText, prompt: "Search \(collection.name)…")
        .navigationTitle(collection.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
