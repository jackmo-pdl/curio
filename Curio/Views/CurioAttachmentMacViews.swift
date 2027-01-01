import SwiftUI
import AppKit
import PDFKit
import UniformTypeIdentifiers
import CurioCore

// MARK: - WorkspaceStore Attachment & Document Convenience Extensions (macOS)

extension WorkspaceStore {
    public func ingestAttachmentFromURL(_ url: URL, for collectionID: UUID) throws -> MediaReference {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        return try coreStore.ingestAttachmentFile(at: url, for: collectionID, performOCR: true)
    }

    public func loadDecryptedAttachmentOriginalData(_ mediaRef: MediaReference, isLockedCollection: Bool) throws -> Data {
        let decKey = vaultKeyManager.unlockedSymmetricKey
        return try mediaVault.loadOriginalOnlyData(
            for: mediaRef,
            isLockedDomain: isLockedCollection ? true : nil,
            decryptionKey: decKey
        )
    }

    public func saveAttachmentToDisk(_ mediaRef: MediaReference, isLockedCollection: Bool) {
        do {
            let bytes = try loadDecryptedAttachmentOriginalData(mediaRef, isLockedCollection: isLockedCollection)
            let panel = NSSavePanel()
            panel.canCreateDirectories = true
            panel.nameFieldStringValue = mediaRef.originalFilename.isEmpty
                ? "Attachment.\(mediaRef.fileExtension)"
                : mediaRef.originalFilename
            if panel.runModal() == .OK, let destinationURL = panel.url {
                try bytes.write(to: destinationURL, options: .atomic)
            }
        } catch {
            showUndoDeleteBanner = false
            alertBannerMessage = error.localizedDescription
        }
    }

    public func chooseAttachmentFileWithOpenPanel(for collectionID: UUID) -> MediaReference? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Attach"
        panel.message = "Choose a PDF, scanned receipt, document, or file (up to 50 MB)"
        let allowedTypes: [UTType] = MediaVault.allowedAttachmentExtensions.compactMap { UTType(filenameExtension: $0) }
        if !allowedTypes.isEmpty {
            panel.allowedContentTypes = allowedTypes
        }
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        do {
            return try ingestAttachmentFromURL(url, for: collectionID)
        } catch {
            showUndoDeleteBanner = false
            alertBannerMessage = error.localizedDescription
            return nil
        }
    }

    public func regenerateShortID(docID: UUID) {
        do {
            try coreStore.regenerateShortID(docID: docID)
        } catch {
            ZeroTelemetryDiagnostics.shared.record(subsystem: "Database", code: "SHORT_ID", summary: error.localizedDescription)
            alertBannerMessage = error.localizedDescription
        }
    }

    public func formattedDocumentSummaryText(for doc: DocumentRecord) -> String {
        coreStore.formattedDocumentSummaryText(for: doc, includeDividerLine: true)
    }

    public func deleteSelectedDocuments() {
        deleteDocuments(ids: Array(selectedDocumentIDs))
    }

    public func undoLastDelete() {
        do {
            let restored = try coreStore.undoLastDelete()
            guard !restored.isEmpty else { return }
            selectedDocumentIDs = Set(restored.map(\.id))
            isInspectorVisible = !selectedDocumentIDs.isEmpty
            showUndoDeleteBanner = false
            alertBannerMessage = restored.count == 1 ? "Restored deleted document." : "Restored \(restored.count) deleted documents."
        } catch {
            showUndoDeleteBanner = false
            alertBannerMessage = error.localizedDescription
        }
    }
}

// MARK: - Native PDFKit Viewer Representable (macOS)

struct MacPDFKitDocumentView: NSViewRepresentable {
    let data: Data

    func makeNSView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displaysPageBreaks = true
        pdfView.backgroundColor = .clear
        pdfView.document = PDFDocument(data: data)
        return pdfView
    }

    func updateNSView(_ pdfView: PDFView, context: Context) {
        if pdfView.document == nil {
            pdfView.document = PDFDocument(data: data)
        }
    }
}

// MARK: - Attachment Preview Modal Sheet (macOS — Leading `'X'` Close Button)

struct MacAttachmentPreviewItem: Identifiable {
    let id = UUID()
    let title: String
    let mediaRef: MediaReference
    let isLockedCollection: Bool
}

struct MacAttachmentPreviewSheet: View {
    @Bindable var store: WorkspaceStore
    let item: MacAttachmentPreviewItem
    @Environment(\.dismiss) private var dismiss
    @State private var showExtractedOCRDrawer: Bool = false

    private var loadedBytes: Data? {
        try? store.loadDecryptedAttachmentOriginalData(item.mediaRef, isLockedCollection: item.isLockedCollection)
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                HStack(spacing: 10) {
                    Button {
                        dismiss()
                    } label: {
                        CurioMacToolbarIcon("xmark")
                            .frame(width: 24, height: 24)
                    }
                    .curioGlassButton(shape: .circle)
                    .help("Close")
                    .accessibilityLabel("Close")
                    .keyboardShortcut(.cancelAction)

                    Spacer()

                    if let ocr = item.mediaRef.extractedOCRText, !ocr.isEmpty {
                        Button {
                            withAnimation(.snappy(duration: 0.2, extraBounce: 0)) {
                                showExtractedOCRDrawer.toggle()
                            }
                        } label: {
                            Label(showExtractedOCRDrawer ? "Hide OCR Text" : "OCR Text", systemImage: "doc.text.magnifyingglass")
                        }
                        .curioPillButton(prominent: showExtractedOCRDrawer, compact: true)
                    }

                    Button {
                        store.saveAttachmentToDisk(item.mediaRef, isLockedCollection: item.isLockedCollection)
                    } label: {
                        Label("Save As…", systemImage: "square.and.arrow.down")
                    }
                    .curioPillButton(prominent: true, compact: true)
                }

                VStack(spacing: 1) {
                    Text(item.mediaRef.originalFilename.isEmpty ? item.title : item.mediaRef.originalFilename)
                        .font(CurioTypography.sheetTitle)
                        .lineLimit(1)
                    Text(item.mediaRef.attachmentMetadataSubtitle)
                        .font(CurioTypography.captionMeta)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 150)
            }
            .padding(.horizontal, CurioSpacing.lg)
            .frame(height: CurioSpacing.sheetHeaderHeight)

            Divider()

            HStack(spacing: 0) {
                previewContentBody
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if showExtractedOCRDrawer, let ocr = item.mediaRef.extractedOCRText, !ocr.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label("Extracted Text", systemImage: "text.viewfinder")
                                .font(CurioTypography.sectionHeader)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(ocr, forType: .string)
                            } label: {
                                Label("Copy", systemImage: "doc.on.doc")
                            }
                            .curioPillButton(compact: true)
                        }
                        ScrollView {
                            Text(ocr)
                                .font(CurioTypography.rowTitle)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(14)
                    .frame(width: 280)
                    .background(Color.primary.opacity(0.025))
                }
            }
        }
        .frame(minWidth: 720, idealWidth: 860, minHeight: 560, idealHeight: 680)
        .background(CurioColumnBackground())
    }

    @ViewBuilder
    private var previewContentBody: some View {
        if let data = loadedBytes {
            if item.mediaRef.isPDF {
                MacPDFKitDocumentView(data: data)
            } else if item.mediaRef.isImageAsset, let nsImage = NSImage(data: data) {
                ScrollView([.horizontal, .vertical]) {
                    Image(nsImage: nsImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 780, maxHeight: 600)
                        .padding(20)
                }
            } else if let utf8Text = String(data: data.prefix(262_144), encoding: .utf8) {
                ScrollView {
                    Text(utf8Text)
                        .font(CurioTypography.codeSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(18)
                }
            } else {
                fallbackBinarySummary
            }
        } else {
            fallbackBinarySummary
        }
    }

    private var fallbackBinarySummary: some View {
        VStack(spacing: 12) {
            Image(systemName: item.mediaRef.attachmentSymbolName)
                .font(CurioTypography.icon(size: 42, weight: .medium))
                .foregroundStyle(.secondary)
            Text(item.mediaRef.originalFilename)
                .font(CurioTypography.rowTitleSemibold)
            Text(item.mediaRef.attachmentMetadataSubtitle)
                .font(CurioTypography.secondaryMeta)
                .foregroundStyle(.secondary)
            Button {
                store.saveAttachmentToDisk(item.mediaRef, isLockedCollection: item.isLockedCollection)
            } label: {
                Label("Save File to Disk…", systemImage: "square.and.arrow.down")
            }
            .curioPillButton(prominent: true, compact: false)
        }
        .padding(32)
    }
}

// MARK: - Inspector Read-Only Attachment Card (macOS)

struct MacAttachmentInspectorCardView: View {
    @Bindable var store: WorkspaceStore
    let title: String
    let mediaRef: MediaReference
    let accentHex: String
    let isLockedCollection: Bool
    var compact: Bool = false

    @State private var previewItem: MacAttachmentPreviewItem?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let accent = Color.curioSystemIconColor(hex: accentHex, colorScheme: colorScheme)

        HStack(spacing: compact ? 9 : 12) {
            attachmentThumbnailOrBadge(accent: accent)

            VStack(alignment: .leading, spacing: 2.5) {
                Text(mediaRef.originalFilename.isEmpty ? title : mediaRef.originalFilename)
                    .font(compact ? CurioTypography.rowTitleSelected : CurioTypography.rowTitleSemibold)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(mediaRef.attachmentMetadataSubtitle)
                        .font(CurioTypography.captionMeta)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    if isLockedCollection {
                        Label("Encrypted", systemImage: "lock.fill")
                            .font(CurioTypography.badge)
                            .foregroundStyle(.secondary)
                    } else if let ocr = mediaRef.extractedOCRText, !ocr.isEmpty {
                        Label("Searchable", systemImage: "text.magnifyingglass")
                            .font(CurioTypography.badge)
                            .foregroundStyle(accent)
                    }
                }
            }

            Spacer(minLength: 6)

            HStack(spacing: 6) {
                Button {
                    previewItem = MacAttachmentPreviewItem(
                        title: title,
                        mediaRef: mediaRef,
                        isLockedCollection: isLockedCollection
                    )
                } label: {
                    Label("Preview", systemImage: "eye")
                }
                .curioPillButton(compact: true)
                .help("Preview \(mediaRef.originalFilename)")

                Button {
                    store.saveAttachmentToDisk(mediaRef, isLockedCollection: isLockedCollection)
                } label: {
                    Image(systemName: "square.and.arrow.down")
                        .font(CurioTypography.secondaryMetaMedium)
                }
                .curioPillButton(compact: true)
                .help("Save As…")
                .accessibilityLabel("Save As")
            }
        }
        .padding(.horizontal, compact ? 9 : 11)
        .padding(.vertical, compact ? 7 : 9)
        .background(
            RoundedRectangle(cornerRadius: compact ? 8 : 10, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.065 : 0.038))
        )
        .overlay(
            RoundedRectangle(cornerRadius: compact ? 8 : 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
        )
        .contentShape(RoundedRectangle(cornerRadius: compact ? 8 : 10, style: .continuous))
        .onTapGesture(count: 2) {
            previewItem = MacAttachmentPreviewItem(
                title: title,
                mediaRef: mediaRef,
                isLockedCollection: isLockedCollection
            )
        }
        .sheet(item: $previewItem) { active in
            MacAttachmentPreviewSheet(store: store, item: active)
        }
    }

    @ViewBuilder
    private func attachmentThumbnailOrBadge(accent: Color) -> some View {
        let thumbW: CGFloat = compact ? 34 : 42
        let thumbH: CGFloat = compact ? 42 : 52
        if mediaRef.isPDF || mediaRef.isImageAsset {
            VaultFittedImagePreview(
                mediaRef: mediaRef,
                vault: store.mediaVault,
                preferOriginal: false,
                maxWidth: thumbW,
                maxHeight: thumbH,
                cornerRadius: 6,
                uniformContainer: true,
                contentPadding: 2,
                placeholderSymbol: mediaRef.attachmentSymbolName,
                placeholderAccent: accent
            )
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(accent.opacity(0.14))
                Image(systemName: mediaRef.attachmentSymbolName)
                    .font(CurioTypography.icon(size: compact ? 15 : 18, weight: .semibold))
                    .foregroundStyle(accent)
            }
            .frame(width: thumbW, height: thumbW)
        }
    }
}

// MARK: - Document Editor Attachment Card & Group Slot Control (macOS)

struct MacAttachmentEditorCardView: View {
    @Bindable var store: WorkspaceStore
    let field: FieldDefinition
    let collectionID: UUID
    let isLockedCollection: Bool
    let accentHex: String
    @Binding var value: FieldValue

    @State private var isDropTargeted: Bool = false
    @State private var previewItem: MacAttachmentPreviewItem?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CurioSectionHeader(field.name, horizontalInset: 14)

            CurioFormCard {
                VStack(alignment: .leading, spacing: 10) {
                    if case .media(let mediaRef) = value {
                        HStack(spacing: 12) {
                            if mediaRef.isPDF || mediaRef.isImageAsset {
                                VaultFittedImagePreview(
                                    mediaRef: mediaRef,
                                    vault: store.mediaVault,
                                    preferOriginal: false,
                                    maxWidth: 44,
                                    maxHeight: 54,
                                    cornerRadius: 6,
                                    uniformContainer: true,
                                    contentPadding: 2,
                                    placeholderSymbol: mediaRef.attachmentSymbolName,
                                    placeholderAccent: Color.curioSystemIconColor(hex: accentHex, colorScheme: colorScheme)
                                )
                            } else {
                                Image(systemName: mediaRef.attachmentSymbolName)
                                    .font(CurioTypography.icon(size: 20, weight: .semibold))
                                    .foregroundStyle(Color.curioSystemIconColor(hex: accentHex, colorScheme: colorScheme))
                                    .frame(width: 38, height: 38)
                                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(mediaRef.originalFilename)
                                    .font(CurioTypography.rowTitleSemibold)
                                    .lineLimit(1)
                                Text(mediaRef.attachmentMetadataSubtitle)
                                    .font(CurioTypography.captionMeta)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer(minLength: 8)

                            Button {
                                previewItem = MacAttachmentPreviewItem(
                                    title: field.name,
                                    mediaRef: mediaRef,
                                    isLockedCollection: isLockedCollection
                                )
                            } label: {
                                Label("Preview", systemImage: "eye")
                            }
                            .curioPillButton(compact: true)

                            Button {
                                if let next = store.chooseAttachmentFileWithOpenPanel(for: collectionID) {
                                    value = .media(next)
                                }
                            } label: {
                                Label("Replace…", systemImage: "arrow.triangle.2.circlepath")
                            }
                            .curioPillButton(compact: true)

                            Button(role: .destructive) {
                                value = .empty
                            } label: {
                                Image(systemName: "trash")
                                    .font(CurioTypography.secondaryMetaMedium)
                            }
                            .curioPillButton(compact: true)
                            .help("Remove Attachment")
                            .accessibilityLabel("Remove Attachment")
                        }
                    } else {
                        HStack(spacing: 12) {
                            Image(systemName: "paperclip")
                                .font(CurioTypography.sectionTitle)
                                .foregroundStyle(.secondary)
                                .frame(width: 32, height: 32)
                                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                            VStack(alignment: .leading, spacing: 2) {
                                Text("Drop a PDF, receipt, or file here")
                                    .font(CurioTypography.rowTitle)
                                    .foregroundStyle(.primary)
                                Text("Up to 50 MB, searchable PDF & Vision OCR indexing")
                                    .font(CurioTypography.captionMeta)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer(minLength: 8)

                            Button {
                                if let next = store.chooseAttachmentFileWithOpenPanel(for: collectionID) {
                                    value = .media(next)
                                }
                            } label: {
                                Label("Choose File…", systemImage: "folder")
                            }
                            .curioPillButton(prominent: true, compact: true)
                        }
                    }
                }
                .padding(.horizontal, CurioFormMetrics.rowLeadingPadding)
                .padding(.vertical, 10)
                .overlay {
                    if isDropTargeted {
                        RoundedRectangle(cornerRadius: CurioConcentricMetrics.cardRadius, style: .continuous)
                            .strokeBorder(Color.accentColor, lineWidth: 2)
                    }
                }
                .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                    handleDroppedFileProviders(providers)
                }
            }
        }
        .sheet(item: $previewItem) { active in
            MacAttachmentPreviewSheet(store: store, item: active)
        }
    }

    private func handleDroppedFileProviders(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let resolvedURL: URL? = {
                if let url = item as? URL { return url }
                if let data = item as? Data { return URL(dataRepresentation: data, relativeTo: nil) }
                return nil
            }()
            guard let fileURL = resolvedURL else { return }
            Task { @MainActor in
                do {
                    let ingested = try store.ingestAttachmentFromURL(fileURL, for: collectionID)
                    value = .media(ingested)
                } catch {
                    store.showUndoDeleteBanner = false
                    store.alertBannerMessage = error.localizedDescription
                }
            }
        }
        return true
    }
}

struct MacAttachmentGroupSlotControl: View {
    @Bindable var store: WorkspaceStore
    let itemLabel: String
    let collectionID: UUID
    let isLockedCollection: Bool
    @Binding var slotValue: FieldValue

    @State private var previewItem: MacAttachmentPreviewItem?

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            if case .media(let mediaRef) = slotValue {
                Image(systemName: mediaRef.attachmentSymbolName)
                    .font(CurioTypography.cardTitle)
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(mediaRef.originalFilename)
                        .font(CurioTypography.rowTitleSelected)
                        .lineLimit(1)
                    Text(mediaRef.attachmentMetadataSubtitle)
                        .font(CurioTypography.captionMeta)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Button {
                    previewItem = MacAttachmentPreviewItem(
                        title: itemLabel,
                        mediaRef: mediaRef,
                        isLockedCollection: isLockedCollection
                    )
                } label: {
                    Image(systemName: "eye")
                        .font(CurioTypography.secondaryMetaMedium)
                }
                .curioPillButton(compact: true)
                .help("Preview \(itemLabel)")
            }

            Button {
                if let next = store.chooseAttachmentFileWithOpenPanel(for: collectionID) {
                    slotValue = .media(next)
                }
            } label: {
                Label(slotValue.isEmpty ? "Attach…" : "Replace…", systemImage: "paperclip")
            }
            .curioPillButton(compact: true)

            if case .media = slotValue {
                Button(role: .destructive) {
                    slotValue = .empty
                } label: {
                    Image(systemName: "trash")
                        .font(CurioTypography.secondaryMetaMedium)
                }
                .curioPillButton(compact: true)
                .help("Remove \(itemLabel)")
            }

            Spacer()
        }
        .sheet(item: $previewItem) { active in
            MacAttachmentPreviewSheet(store: store, item: active)
        }
    }
}

// MARK: - Unified Structured Fields + Rich Markdown & Checklist Page Body (macOS, `Item 3A`)

struct MacDocumentPageBodyEditorCard: View {
    @Binding var pageBodyString: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                CurioSectionHeader("Notes & Checklist", horizontalInset: 14)
                Spacer()
                Button {
                    appendPrefix("- [ ] ")
                } label: {
                    Label("Checklist", systemImage: "checkmark.circle")
                }
                .curioPillButton(compact: true)

                Button {
                    appendPrefix("- ")
                } label: {
                    Label("Bullet", systemImage: "list.bullet")
                }
                .curioPillButton(compact: true)

                Button {
                    appendPrefix("## ")
                } label: {
                    Label("Heading", systemImage: "number")
                }
                .curioPillButton(compact: true)
            }

            CurioFormCard {
                ZStack(alignment: .topLeading) {
                    if pageBodyString.isEmpty {
                        Text("Optional Markdown notes, checklists (- [ ] task), headings (#), or [[Item Links]]…")
                            .font(CurioTypography.rowTitle)
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .allowsHitTesting(false)
                    }

                    TextEditor(text: $pageBodyString)
                        .font(CurioTypography.rowTitle)
                        .scrollContentBackground(.hidden)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .frame(minHeight: 96, maxHeight: 240)
                }
            }
        }
    }

    private func appendPrefix(_ prefix: String) {
        let cur = pageBodyString
        pageBodyString = cur.isEmpty ? prefix : (cur.hasSuffix("\n") ? cur + prefix : cur + "\n" + prefix)
    }
}

struct MacDocumentPageBodyCard: View {
    @Bindable var store: WorkspaceStore
    let document: DocumentRecord
    let collection: CollectionSchema

    @State private var isEditing: Bool = false
    @State private var draftText: String = ""
    @FocusState private var isEditorFocused: Bool

    fileprivate struct DisplayBlock: Identifiable {
        enum Payload {
            case line(CurioNoteParsedLine)
            case codeFence(language: String, code: String)
        }
        let id: String
        let payload: Payload
    }

    private var checklistStats: (completed: Int, total: Int) {
        guard let raw = document.normalizedPageBodyMarkdown else { return (0, 0) }
        var done = 0
        var total = 0
        for parsed in CurioNoteMarkdownEngine.parseLines(raw) {
            if case .checklist(let checked, _) = parsed.kind {
                total += 1
                if checked { done += 1 }
            }
        }
        return (done, total)
    }

    private var linkableDocuments: [(doc: DocumentRecord, title: String, collectionName: String, targetIsLocked: Bool)] {
        let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        let unlockedCols = Dictionary(
            uniqueKeysWithValues: store.collections
                .filter { !$0.containerKind.isNoteContainer && store.isCollectionUnlocked($0) && !(isOffline && $0.containerKind == .webClips) }
                .map { ($0.id, $0) }
        )
        var items: [(DocumentRecord, String, String, Bool)] = []
        for id in store.coreStore.orderedDocumentIDs where id != document.id {
            guard let doc = store.documentsByID[id],
                  let col = unlockedCols[doc.collectionID] else { continue }
            let fields = store.fieldsByCollection[col.id] ?? []
            let title = doc.primaryTitle(fields: fields).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }
            items.append((doc, title, col.name, col.isLocked))
            if items.count >= 35 { break }
        }
        return items
    }

    var body: some View {
        Group {
            if !document.hasPageBody && !isEditing {
                HStack {
                    Button {
                        draftText = document.pageBodyString
                        withAnimation(.snappy(duration: 0.2, extraBounce: 0)) {
                            isEditing = true
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                            isEditorFocused = true
                        }
                    } label: {
                        Label("Add Notes & Checklist", systemImage: "checklist")
                            .font(CurioTypography.secondaryMetaMedium)
                            .foregroundStyle(.secondary)
                    }
                    .curioPillButton(compact: true)
                    .accessibilityIdentifier("mac-add-page-body-button")

                    Spacer()
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    headerBar

                    VStack(alignment: .leading, spacing: 10) {
                        if isEditing {
                            editorSurface
                        } else if let markdown = document.normalizedPageBodyMarkdown {
                            renderedMarkdownSurface(markdown)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .curioGroupedCard(cornerRadius: CurioConcentricMetrics.cardRadius)
                }
            }
        }
        .onChange(of: document.id) { oldID, _ in
            if isEditing {
                store.updateDocumentPageBody(draftText, for: oldID)
                isEditing = false
            }
            draftText = document.pageBodyString
        }
        .onChange(of: document.pageBodyMarkdown) { _, newValue in
            if !isEditing {
                draftText = newValue ?? ""
            }
        }
    }

    private var headerBar: some View {
        let stats = checklistStats
        return HStack(spacing: 8) {
            Label("Notes & Checklist", systemImage: "checklist")
                .font(CurioTypography.sectionHeader)
                .foregroundStyle(.secondary)

            if stats.total > 0 && !isEditing {
                Text("\(stats.completed)/\(stats.total)")
                    .font(CurioTypography.captionMetaMedium.monospacedDigit())
                    .foregroundStyle(stats.completed == stats.total ? Color.green : .secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(
                        (stats.completed == stats.total ? Color.green.opacity(0.14) : Color.primary.opacity(0.06)),
                        in: Capsule()
                    )
            }

            Spacer()

            if isEditing {
                Button {
                    appendSnippet("- [ ] ")
                } label: {
                    Label("Checklist", systemImage: "checkmark.circle")
                }
                .curioPillButton(compact: true)
                .help("Insert Checklist Item")

                Button {
                    appendSnippet("- ")
                } label: {
                    Label("Bullet", systemImage: "list.bullet")
                }
                .curioPillButton(compact: true)
                .help("Insert Bullet Item")

                Button {
                    appendSnippet("## ")
                } label: {
                    Label("Heading", systemImage: "number")
                }
                .curioPillButton(compact: true)
                .help("Insert Section Heading")

                if !linkableDocuments.isEmpty {
                    Menu {
                        ForEach(linkableDocuments, id: \.doc.id) { entry in
                            Button {
                                let token = (!collection.isLocked && entry.targetIsLocked)
                                    ? CurioNoteMarkdownEngine.makeRedactedProtectedDocumentToken(shortID: entry.doc.shortID)
                                    : CurioNoteMarkdownEngine.makeWikiLinkToken(title: entry.title, shortID: entry.doc.shortID)
                                insertInlineToken(token)
                            } label: {
                                Text("\(entry.title) (\(entry.collectionName))")
                            }
                        }
                    } label: {
                        Label("Link Item", systemImage: "link.badge.plus")
                            .font(CurioTypography.secondaryMetaMedium)
                    }
                    .menuStyle(.button)
                    .controlSize(.small)
                }

                Button("Done") {
                    commitDraftAndClose()
                }
                .curioPillButton(prominent: true, compact: true)
                .keyboardShortcut(.return, modifiers: [.command])
            } else {
                Button {
                    draftText = document.pageBodyString
                    withAnimation(.snappy(duration: 0.2, extraBounce: 0)) {
                        isEditing = true
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        isEditorFocused = true
                    }
                } label: {
                    Label("Edit", systemImage: "pencil")
                }
                .curioPillButton(compact: true)
            }
        }
    }

    private var editorSurface: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                if draftText.isEmpty {
                    Text("Write Markdown notes, headings (#), checklists (- [ ] task), or [[Wiki Links]]…")
                        .font(CurioTypography.rowTitle)
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 8)
                        .allowsHitTesting(false)
                }

                TextEditor(text: $draftText)
                    .font(CurioTypography.rowTitle)
                    .scrollContentBackground(.hidden)
                    .focused($isEditorFocused)
                    .frame(minHeight: 132, maxHeight: 340)
            }

            HStack {
                Text("Supports Markdown, interactive checklists (- [ ] / - [x]), code blocks (```), and [[Item Links]].")
                    .font(CurioTypography.captionMeta)
                    .foregroundStyle(.tertiary)
                Spacer()
                if !draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button("Clear", role: .destructive) {
                        draftText = ""
                        commitDraftAndClose()
                    }
                    .buttonStyle(.plain)
                    .font(CurioTypography.captionMetaMedium)
                    .foregroundStyle(.red.opacity(0.85))
                }
            }
        }
    }

    @ViewBuilder
    private func renderedMarkdownSurface(_ markdown: String) -> some View {
        let blocks = Self.buildDisplayBlocks(from: markdown)
        let accent = Color(hex: collection.accentHex)

        VStack(alignment: .leading, spacing: 7) {
            ForEach(blocks) { block in
                switch block.payload {
                case .codeFence(let language, let code):
                    CurioCodeBlockCardView(
                        rawValue: code,
                        configuredLanguage: language.isEmpty ? "plain" : language,
                        showLineNumbers: false
                    )

                case .line(let line):
                    renderedLineView(line, accent: accent)
                }
            }
        }
        .environment(\.openURL, OpenURLAction { url in
            handleInlineLinkURL(url)
        })
    }

    @ViewBuilder
    private func renderedLineView(_ line: CurioNoteParsedLine, accent: Color) -> some View {
        switch line.kind {
        case .blank:
            Spacer().frame(height: 3)

        case .divider:
            Divider().padding(.vertical, 4)

        case .heading(let level, let text):
            inlineRichText(
                text,
                font: level == 1 ? CurioTypography.text(size: 17, weight: .bold) : (level == 2 ? CurioTypography.sheetTitle : CurioTypography.rowTitleSemibold),
                accent: accent
            )
            .padding(.top, level == 1 ? 4 : 2)

        case .checklist(let isChecked, let text):
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Button {
                    withAnimation(CurioSymbolMicroMotion.quickSpring) {
                        store.toggleDocumentPageBodyChecklist(lineIndex: line.id, for: document.id)
                    }
                } label: {
                    CurioAnimatedCheckboxGlyph(
                        isChecked: isChecked,
                        font: CurioTypography.cardTitle,
                        checkedColor: accent,
                        uncheckedColor: .secondary
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isChecked ? "Mark unchecked" : "Mark checked")

                inlineRichText(
                    text,
                    font: CurioTypography.rowTitle,
                    foreground: isChecked ? .secondary : .primary,
                    strikethrough: isChecked,
                    accent: accent
                )
            }
            .padding(.vertical, 1.5)

        case .bullet(let text):
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Circle()
                    .fill(accent.opacity(0.75))
                    .frame(width: 5.5, height: 5.5)
                    .offset(y: -2)

                inlineRichText(text, font: CurioTypography.rowTitle, accent: accent)
            }

        case .quote(let text):
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(accent.opacity(0.65))
                    .frame(width: 3)

                inlineRichText(text, font: CurioTypography.rowTitle, foreground: .secondary, accent: accent)
            }
            .padding(.vertical, 2)

        case .codeFence(let text):
            Text(text)
                .font(CurioTypography.codeSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .textSelection(.enabled)

        case .paragraph(let text):
            inlineRichText(text, font: CurioTypography.rowTitle, accent: accent)
        }
    }

    private func inlineRichText(
        _ raw: String,
        font: Font,
        foreground: Color = .primary,
        strikethrough: Bool = false,
        accent: Color
    ) -> some View {
        Text(Self.makeInlineAttributedString(from: raw, accent: accent))
            .font(font)
            .foregroundStyle(foreground)
            .strikethrough(strikethrough, color: .secondary)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func handleInlineLinkURL(_ url: URL) -> OpenURLAction.Result {
        if let decoded = CurioNoteInlineLinkTarget.decode(from: url) {
            switch decoded {
            case .document(let qualifier):
                if let targetID = store.coreStore.resolveInlineLinkDocumentID(qualifier: qualifier) {
                    store.navigateToDocument(id: targetID)
                }
                return .handled
            case .externalURL(let rawURL):
                guard !CurioPrivacyPolicy.shared.isOfflineModeEnabled,
                      let safeURL = FieldValue.safeClickableURL(from: rawURL) else {
                    return .handled
                }
                NSWorkspace.shared.open(safeURL)
                return .handled
            }
        }
        if !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            return .systemAction
        }
        return .handled
    }

    private func appendSnippet(_ prefix: String) {
        if draftText.isEmpty {
            draftText = prefix
        } else if draftText.hasSuffix("\n") {
            draftText += prefix
        } else {
            draftText += "\n" + prefix
        }
        isEditorFocused = true
    }

    private func insertInlineToken(_ token: String) {
        if draftText.isEmpty || draftText.hasSuffix(" ") || draftText.hasSuffix("\n") {
            draftText += token
        } else {
            draftText += " " + token
        }
        isEditorFocused = true
    }

    private func commitDraftAndClose() {
        store.updateDocumentPageBody(draftText, for: document.id)
        withAnimation(.snappy(duration: 0.18, extraBounce: 0)) {
            isEditing = false
        }
    }

    fileprivate static func buildDisplayBlocks(from markdown: String) -> [DisplayBlock] {
        let rawLines = markdown.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var blocks: [DisplayBlock] = []
        var idx = 0
        let parsedAll = CurioNoteMarkdownEngine.parseLines(markdown)

        while idx < rawLines.count {
            let trimmed = rawLines[idx].trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                let startIdx = idx
                idx += 1
                while idx < rawLines.count {
                    if rawLines[idx].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                        idx += 1
                        break
                    }
                    codeLines.append(rawLines[idx])
                    idx += 1
                }
                blocks.append(
                    DisplayBlock(
                        id: "fence-\(startIdx)",
                        payload: .codeFence(language: lang, code: codeLines.joined(separator: "\n"))
                    )
                )
            } else {
                if idx < parsedAll.count {
                    blocks.append(DisplayBlock(id: "line-\(idx)", payload: .line(parsedAll[idx])))
                }
                idx += 1
            }
        }
        return blocks
    }

    static func makeInlineAttributedString(from raw: String, accent: Color) -> AttributedString {
        var combined = AttributedString()
        for segment in CurioNoteInlineLinkCodec.parse(raw) {
            guard !segment.text.isEmpty else { continue }
            if let target = segment.linkTarget, let encodedURL = target.encodedAttributeURL() {
                var part = AttributedString(segment.text)
                part.link = encodedURL
                part.foregroundColor = accent
                part.underlineStyle = .single
                combined.append(part)
            } else if let md = try? AttributedString(
                markdown: segment.text,
                options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
            ) {
                combined.append(md)
            } else {
                combined.append(AttributedString(segment.text))
            }
        }
        return combined
    }
}
