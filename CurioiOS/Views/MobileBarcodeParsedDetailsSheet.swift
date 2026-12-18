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
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color(hex: colorScheme == .dark ? "#5AC8FA" : "#007AFF"))
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text("Parsed \(parsed.kind.shortBadgeTitle) Details")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("\(parsed.totalFieldCount) structured fields · \(parsed.subtitle)")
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
                        UIPasteboard.general.string = doc.formattedKeyValueText()
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        onStatusMessage?("Copied all parsed fields")
                        dismiss()
                    } label: {
                        Label("Copy All Parsed Fields", systemImage: "doc.on.doc")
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
                    Button("Done") { dismiss() }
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
            .confirmationDialog(
                "Choose Collection",
                isPresented: $showCollectionPicker,
                titleVisibility: .visible
            ) {
                ForEach(unlockedCollections) { col in
                    Button(col.name) {
                        createCollectionDocument(in: col)
                    }
                }
                Button("Cancel", role: .cancel) {}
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
                UIPasteboard.general.string = field.value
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
                    if revealedFieldIDs.contains(field.id) {
                        revealedFieldIDs.remove(field.id)
                    } else {
                        revealedFieldIDs.insert(field.id)
                    }
                } label: {
                    Image(systemName: isRevealed ? "eye.slash" : "eye")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.secondary)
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
        let body = "# \(noteTitle)\n\n\(embedToken)\n\n\(formattedMarkdownWithCatalog(doc))"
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
