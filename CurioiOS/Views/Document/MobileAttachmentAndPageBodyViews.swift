import SwiftUI
import UIKit
import Charts
import PDFKit
import VisionKit
import UniformTypeIdentifiers
import CurioCore

// MARK: - MobileWorkspaceStore Attachment & Document Scanner Extensions (iOS & iPadOS)

extension MobileWorkspaceStore {
    public func ingestAttachmentFromURL(_ url: URL, for collectionID: UUID) throws -> MediaReference {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        return try coreStore.ingestAttachmentFile(at: url, for: collectionID, performOCR: true)
    }

    public func ingestScannedCameraPages(
        _ pages: [UIImage],
        suggestedTitle: String,
        for collectionID: UUID
    ) throws -> MediaReference {
        let encodedPages: [Data] = pages.compactMap { $0.jpegData(compressionQuality: 0.85) }
        return try coreStore.ingestScannedDocumentPages(
            encodedPages,
            suggestedTitle: suggestedTitle,
            for: collectionID,
            performOCR: true
        )
    }

    public func loadDecryptedAttachmentOriginalData(for ref: MediaReference, in collectionID: UUID) throws -> Data {
        let isLocked = collections.first(where: { $0.id == collectionID })?.isLocked ?? false
        let key = isLocked ? vaultKeyManager.unlockedSymmetricKey : nil
        return try mediaVault.loadOriginalOnlyData(
            for: ref,
            isLockedDomain: isLocked,
            decryptionKey: key
        )
    }
}

// MARK: - FileDocument Wrapper for Zero-Temp-File Export (`fileExporter`)

struct MobileInMemoryAttachmentExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data, .pdf, .plainText, .image] }

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// MARK: - Multi-Page Document & Receipt Camera Scanner (`VNDocumentCameraViewController`)

struct MobileDocumentCameraScannerSheet: UIViewControllerRepresentable {
    let onCompleteScan: ([UIImage]) -> Void
    let onCancel: () -> Void
    let onError: (Error) -> Void

    static var isCameraScannerAvailable: Bool {
        VNDocumentCameraViewController.isSupported && UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let parent: MobileDocumentCameraScannerSheet

        init(parent: MobileDocumentCameraScannerSheet) {
            self.parent = parent
        }

        nonisolated func documentCameraViewController(
            _ controller: VNDocumentCameraViewController,
            didFinishWith scan: VNDocumentCameraScan
        ) {
            var pages: [UIImage] = []
            pages.reserveCapacity(scan.pageCount)
            for idx in 0..<scan.pageCount {
                pages.append(scan.imageOfPage(at: idx))
            }
            let capturedPages = pages
            MainActor.assumeIsolated {
                self.parent.onCompleteScan(capturedPages)
            }
        }

        nonisolated func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            MainActor.assumeIsolated {
                self.parent.onCancel()
            }
        }

        nonisolated func documentCameraViewController(
            _ controller: VNDocumentCameraViewController,
            didFailWithError error: Error
        ) {
            MainActor.assumeIsolated {
                self.parent.onError(error)
            }
        }
    }
}

// MARK: - Native PDFKit Viewer Representable (iOS & iPadOS)

struct MobilePDFKitDocumentView: UIViewRepresentable {
    let data: Data

    func makeUIView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.displaysPageBreaks = true
        pdfView.backgroundColor = .systemGroupedBackground
        pdfView.document = PDFDocument(data: data)
        return pdfView
    }

    func updateUIView(_ pdfView: PDFView, context: Context) {
        if pdfView.document == nil {
            pdfView.document = PDFDocument(data: data)
        }
    }
}

// MARK: - In-App Attachment Preview Sheet (iOS & iPadOS — Leading `'X'` Close Button)

struct MobileAttachmentPreviewSheet: View {
    @Bindable var store: MobileWorkspaceStore
    let title: String
    let mediaRef: MediaReference
    let collectionID: UUID

    @Environment(\.dismiss) private var dismiss
    @State private var showOCRTextSheet: Bool = false
    @State private var exportDoc: MobileInMemoryAttachmentExportDocument?
    @State private var showFileExporter: Bool = false

    private var loadedData: Data? {
        try? store.loadDecryptedAttachmentOriginalData(for: mediaRef, in: collectionID)
    }

    private var resolvedExportContentType: UTType {
        UTType(filenameExtension: mediaRef.fileExtension) ?? .data
    }

    var body: some View {
        NavigationStack {
            Group {
                if let data = loadedData {
                    if mediaRef.isPDF {
                        MobilePDFKitDocumentView(data: data)
                            .ignoresSafeArea(edges: .bottom)
                    } else if mediaRef.isImageAsset, let uiImage = UIImage(data: data) {
                        ScrollView([.horizontal, .vertical]) {
                            Image(uiImage: uiImage)
                                .resizable()
                                .scaledToFit()
                                .padding()
                        }
                    } else if let text = String(data: data.prefix(262_144), encoding: .utf8) {
                        ScrollView {
                            Text(text)
                                .font(.system(.footnote, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding()
                        }
                    } else {
                        binaryFallbackView(data: data)
                    }
                } else {
                    ContentUnavailableView(
                        "Unable to Load File",
                        systemImage: mediaRef.attachmentSymbolName,
                        description: Text("Unlock this collection or sync original files to view \(mediaRef.originalFilename).")
                    )
                }
            }
            .navigationTitle(mediaRef.originalFilename.isEmpty ? title : mediaRef.originalFilename)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        CurioAppleToolbarIcon("xmark")
                    }
                    .accessibilityLabel("Close")
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    if let ocr = mediaRef.extractedOCRText, !ocr.isEmpty {
                        Button {
                            showOCRTextSheet = true
                        } label: {
                            CurioAppleToolbarIcon("doc.text.magnifyingglass")
                        }
                        .accessibilityLabel("Extracted OCR Text")
                    }

                    if let data = loadedData {
                        Button {
                            exportDoc = MobileInMemoryAttachmentExportDocument(data: data)
                            showFileExporter = true
                        } label: {
                            CurioAppleToolbarIcon("square.and.arrow.up")
                        }
                        .accessibilityLabel("Save to Files")
                    }
                }
            }
            .sheet(isPresented: $showOCRTextSheet) {
                NavigationStack {
                    ScrollView {
                        Text(mediaRef.extractedOCRText ?? "")
                            .font(.body)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                    }
                    .navigationTitle("Extracted Text")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button {
                                showOCRTextSheet = false
                            } label: {
                                CurioAppleToolbarIcon("xmark")
                            }
                            .accessibilityLabel("Close")
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            Button {
                                UIPasteboard.general.string = mediaRef.extractedOCRText ?? ""
                                store.showToast("Copied OCR text")
                            } label: {
                                Label("Copy", systemImage: "doc.on.doc")
                            }
                        }
                    }
                }
                .presentationDetents([.medium, .large])
            }
            .fileExporter(
                isPresented: $showFileExporter,
                document: exportDoc,
                contentType: resolvedExportContentType,
                defaultFilename: mediaRef.originalFilename.isEmpty ? "Attachment.\(mediaRef.fileExtension)" : mediaRef.originalFilename
            ) { result in
                if case .failure(let error) = result {
                    store.showToast(error.localizedDescription)
                } else if case .success = result {
                    store.showToast("Saved to Files")
                }
            }
        }
    }

    private func binaryFallbackView(data: Data) -> some View {
        VStack(spacing: 14) {
            Image(systemName: mediaRef.attachmentSymbolName)
                .font(.largeTitle.weight(.medium))
                .foregroundStyle(.secondary)
            Text(mediaRef.originalFilename)
                .font(.headline)
            Text(mediaRef.attachmentMetadataSubtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button {
                exportDoc = MobileInMemoryAttachmentExportDocument(data: data)
                showFileExporter = true
            } label: {
                Label("Save to Files…", systemImage: "folder")
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
        }
        .padding(32)
    }
}

// MARK: - Detail Read-Only Attachment Card (iOS & iPadOS)

struct MobileAttachmentDetailCardView: View {
    @Bindable var store: MobileWorkspaceStore
    let title: String
    let mediaRef: MediaReference
    let collection: CollectionSchema
    var compact: Bool = false

    @State private var showPreviewSheet: Bool = false

    var body: some View {
        let accent = Color(hex: collection.accentHex)

        Button {
            showPreviewSheet = true
        } label: {
            HStack(spacing: compact ? 10 : 12) {
                if mediaRef.isPDF || mediaRef.isImageAsset {
                    MobileVaultThumbnailView(
                        store: store,
                        mediaRef: mediaRef,
                        collectionID: collection.id,
                        preferOriginal: false,
                        maxPixelDimension: 180
                    ) { loadedImage in
                        Image(uiImage: loadedImage)
                            .resizable()
                            .scaledToFit()
                            .frame(width: compact ? 34 : 42, height: compact ? 44 : 52)
                            .background(Color(.tertiarySystemGroupedBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.65)
                            )
                    } placeholder: {
                        attachmentSymbolBadge(accent: accent)
                    }
                } else {
                    attachmentSymbolBadge(accent: accent)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(mediaRef.originalFilename.isEmpty ? title : mediaRef.originalFilename)
                        .font(compact ? .subheadline.weight(.medium) : .subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Text(mediaRef.attachmentMetadataSubtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)

                        if collection.isLocked {
                            Label("Encrypted", systemImage: "lock.fill")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.secondary)
                        } else if let ocr = mediaRef.extractedOCRText, !ocr.isEmpty {
                            Label("Searchable", systemImage: "text.magnifyingglass")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(accent)
                        }
                    }
                }

                Spacer(minLength: 6)

                Image(systemName: "eye")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, compact ? 10 : 12)
            .padding(.vertical, compact ? 8 : 10)
            .background(
                Color(.tertiarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 11, style: .continuous)
            )
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showPreviewSheet) {
            MobileAttachmentPreviewSheet(
                store: store,
                title: title,
                mediaRef: mediaRef,
                collectionID: collection.id
            )
        }
    }

    private func attachmentSymbolBadge(accent: Color) -> some View {
        let side: CGFloat = compact ? 34 : 40
        return ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(accent.opacity(0.14))
            Image(systemName: mediaRef.attachmentSymbolName)
                .font(compact ? .subheadline.weight(.semibold) : .headline)
                .foregroundStyle(accent)
        }
        .frame(width: side, height: side)
    }
}

// MARK: - Document Editor Attachment Control + Document Scanner Trigger (iOS & iPadOS)

struct MobileAttachmentEditorControlView: View {
    @Bindable var store: MobileWorkspaceStore
    let fieldTitle: String
    let collectionID: UUID
    @Binding var value: FieldValue
    var compact: Bool = false

    @State private var showFileImporter: Bool = false
    @State private var showDocumentCamera: Bool = false
    @State private var showPreviewSheet: Bool = false
    @State private var isProcessingScan: Bool = false

    private static var allowedImporterTypes: [UTType] {
        var types: [UTType] = [.pdf, .plainText, .commaSeparatedText, .json, .image, .zip, .epub, .data]
        for ext in MediaVault.allowedAttachmentExtensions {
            if let ut = UTType(filenameExtension: ext), !types.contains(ut) {
                types.append(ut)
            }
        }
        return types
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !compact {
                Text(fieldTitle)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
            }

            if case .media(let mediaRef) = value {
                HStack(spacing: 10) {
                    Image(systemName: mediaRef.attachmentSymbolName)
                        .font(.headline)
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 34, height: 34)
                        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(mediaRef.originalFilename)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Text(mediaRef.attachmentMetadataSubtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Button {
                        showPreviewSheet = true
                    } label: {
                        Image(systemName: "eye")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .controlSize(.small)
                    .accessibilityLabel("Preview \(mediaRef.originalFilename)")

                    Button(role: .destructive) {
                        value = .empty
                    } label: {
                        Image(systemName: "trash")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .controlSize(.small)
                    .accessibilityLabel("Remove \(fieldTitle)")
                }
            }

            if isProcessingScan {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Compiling PDF & indexing OCR…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                HStack(spacing: 8) {
                    Button {
                        showFileImporter = true
                    } label: {
                        Label(value.isEmpty ? "Choose File" : "Replace File", systemImage: "folder")
                            .font(.footnote.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)

                    if MobileDocumentCameraScannerSheet.isCameraScannerAvailable {
                        Button {
                            showDocumentCamera = true
                        } label: {
                            Label("Scan Document", systemImage: "doc.viewfinder")
                                .font(.footnote.weight(.semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                        .controlSize(.small)
                    }
                }
            }
        }
        .padding(.vertical, compact ? 2 : 4)
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: Self.allowedImporterTypes,
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                do {
                    let mediaRef = try store.ingestAttachmentFromURL(url, for: collectionID)
                    value = .media(mediaRef)
                    store.showToast("Attached \(mediaRef.originalFilename)")
                } catch {
                    store.showToast(error.localizedDescription)
                }
            case .failure(let error):
                store.showToast(error.localizedDescription)
            }
        }
        .fullScreenCover(isPresented: $showDocumentCamera) {
            MobileDocumentCameraScannerSheet(
                onCompleteScan: { scannedPages in
                    showDocumentCamera = false
                    guard !scannedPages.isEmpty else { return }
                    isProcessingScan = true
                    let suggested = fieldTitle
                    Task { @MainActor in
                        defer { isProcessingScan = false }
                        do {
                            let mediaRef = try store.ingestScannedCameraPages(
                                scannedPages,
                                suggestedTitle: suggested,
                                for: collectionID
                            )
                            value = .media(mediaRef)
                            store.showToast("Scanned \(scannedPages.count) \(scannedPages.count == 1 ? "page" : "pages")")
                        } catch {
                            store.showToast(error.localizedDescription)
                        }
                    }
                },
                onCancel: {
                    showDocumentCamera = false
                },
                onError: { error in
                    showDocumentCamera = false
                    store.showToast(error.localizedDescription)
                }
            )
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showPreviewSheet) {
            if case .media(let mediaRef) = value {
                MobileAttachmentPreviewSheet(
                    store: store,
                    title: fieldTitle,
                    mediaRef: mediaRef,
                    collectionID: collectionID
                )
            }
        }
    }
}

// MARK: - Unified Structured Fields + Rich Markdown & Checklist Page Body (iOS & iPadOS, `Item 3A`)

struct MobileDocumentPageBodySection: View {
    @Bindable var store: MobileWorkspaceStore
    let document: DocumentRecord
    let collection: CollectionSchema
    var wrapsInPadCard: Bool = false

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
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
                .filter { !$0.containerKind.isNoteContainer && store.isCollectionAccessible($0) && !(isOffline && $0.containerKind == .webClips) }
                .map { ($0.id, $0) }
        )
        var items: [(DocumentRecord, String, String, Bool)] = []
        for id in store.coreStore.orderedDocumentIDs where id != document.id {
            guard let doc = store.documentsByID[id],
                  let col = unlockedCols[doc.collectionID] else { continue }
            let fields = store.fields(for: col.id)
            let title = doc.primaryTitle(fields: fields).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }
            items.append((doc, title, col.name, col.isLocked))
            if items.count >= 30 { break }
        }
        return items
    }

    var body: some View {
        Group {
            if wrapsInPadCard {
                if !document.hasPageBody && !isEditing {
                    HStack {
                        Button {
                            beginEditing()
                        } label: {
                            Label("Add Notes & Checklist", systemImage: "checklist")
                                .font(.footnote.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .controlSize(.small)
                        .accessibilityIdentifier("ios-add-page-body-button")

                        Spacer()
                    }
                } else {
                    sectionContent
                        .padding(16)
                        .background(
                            Color(.secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )
                }
            } else {
                if !document.hasPageBody && !isEditing {
                    Button {
                        beginEditing()
                    } label: {
                        Label("Add Notes & Checklist", systemImage: "checklist")
                            .font(.subheadline.weight(.medium))
                    }
                    .accessibilityIdentifier("ios-add-page-body-button")
                } else {
                    sectionContent
                        .padding(.vertical, 4)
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

    private var sectionContent: some View {
        let stats = checklistStats
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Label("Notes & Checklist", systemImage: "checklist")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                if stats.total > 0 && !isEditing {
                    Text("\(stats.completed)/\(stats.total)")
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(stats.completed == stats.total ? Color.green : .secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(
                            (stats.completed == stats.total ? Color.green.opacity(0.15) : Color.primary.opacity(0.06)),
                            in: Capsule()
                        )
                }

                Spacer()

                if isEditing {
                    Button("Done") {
                        commitDraftAndClose()
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                } else {
                    Button {
                        beginEditing()
                    } label: {
                        Label("Edit", systemImage: "pencil")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                }
            }

            if isEditing {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button {
                            appendSnippet("- [ ] ")
                        } label: {
                            Label("Checklist", systemImage: "checkmark.circle")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .controlSize(.small)

                        Button {
                            appendSnippet("- ")
                        } label: {
                            Label("Bullet", systemImage: "list.bullet")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .controlSize(.small)

                        Button {
                            appendSnippet("## ")
                        } label: {
                            Label("Heading", systemImage: "number")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .controlSize(.small)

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
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .controlSize(.small)
                        }
                    }
                }

                ZStack(alignment: .topLeading) {
                    if draftText.isEmpty {
                        Text("Write Markdown notes, checklists (- [ ] task), headings (#), or [[Item Links]]…")
                            .font(.body)
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 8)
                            .allowsHitTesting(false)
                    }

                    TextEditor(text: $draftText)
                        .font(.body)
                        .scrollContentBackground(.hidden)
                        .focused($isEditorFocused)
                        .frame(minHeight: 140)
                }

                if !draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    HStack {
                        Spacer()
                        Button("Clear Notes", role: .destructive) {
                            draftText = ""
                            commitDraftAndClose()
                        }
                        .font(.caption.weight(.medium))
                    }
                }
            } else if let markdown = document.normalizedPageBodyMarkdown {
                renderedMarkdownSurface(markdown)
            }
        }
    }

    @ViewBuilder
    private func renderedMarkdownSurface(_ markdown: String) -> some View {
        let blocks = Self.buildDisplayBlocks(from: markdown)
        let accent = Color(hex: collection.accentHex)

        VStack(alignment: .leading, spacing: 8) {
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
                font: level == 1 ? .title3.bold() : (level == 2 ? .headline : .subheadline.weight(.semibold)),
                accent: accent
            )
            .padding(.top, level == 1 ? 4 : 2)

        case .checklist(let isChecked, let text):
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Button {
                    CurioSymbolMicroMotion.fireLightImpact()
                    withAnimation(CurioSymbolMicroMotion.quickSpring) {
                        store.toggleDocumentPageBodyChecklist(lineIndex: line.id, for: document.id)
                    }
                } label: {
                    CurioAnimatedCheckboxGlyph(
                        isChecked: isChecked,
                        font: .body.weight(.semibold),
                        checkedColor: accent,
                        uncheckedColor: .secondary
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isChecked ? "Mark unchecked" : "Mark checked")

                inlineRichText(
                    text,
                    font: .body,
                    foreground: isChecked ? .secondary : .primary,
                    strikethrough: isChecked,
                    accent: accent
                )
            }
            .padding(.vertical, 2)

        case .bullet(let text):
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Circle()
                    .fill(accent.opacity(0.75))
                    .frame(width: 6, height: 6)
                    .offset(y: -2)

                inlineRichText(text, font: .body, accent: accent)
            }

        case .quote(let text):
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(accent.opacity(0.65))
                    .frame(width: 3)

                inlineRichText(text, font: .body, foreground: .secondary, accent: accent)
            }
            .padding(.vertical, 2)

        case .codeFence(let text):
            Text(text)
                .font(.system(.footnote, design: .monospaced))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .textSelection(.enabled)

        case .paragraph(let text):
            inlineRichText(text, font: .body, accent: accent)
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

    private func navigateToLinkedDocument(_ targetID: UUID) {
        guard let targetDoc = store.documentsByID[targetID] else { return }
        store.selectedCollectionID = targetDoc.collectionID
        store.selectedDocumentID = targetDoc.id
        if horizontalSizeClass != .regular {
            store.collectionsNavPath.append(.document(targetDoc.id))
        }
    }

    private func handleInlineLinkURL(_ url: URL) -> OpenURLAction.Result {
        if let decoded = CurioNoteInlineLinkTarget.decode(from: url) {
            switch decoded {
            case .document(let qualifier):
                if let targetID = store.coreStore.resolveInlineLinkDocumentID(qualifier: qualifier) {
                    navigateToLinkedDocument(targetID)
                }
                return .handled
            case .externalURL(let rawURL):
                guard !CurioPrivacyPolicy.shared.isOfflineModeEnabled,
                      let safeURL = FieldValue.safeClickableURL(from: rawURL) else {
                    return .handled
                }
                UIApplication.shared.open(safeURL)
                return .handled
            }
        }
        if !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            return .systemAction
        }
        return .handled
    }

    private func beginEditing() {
        draftText = document.pageBodyString
        withAnimation(.snappy(duration: 0.2, extraBounce: 0)) {
            isEditing = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            isEditorFocused = true
        }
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
        isEditorFocused = false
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

// MARK: - Relocated Modular Support Views & Accessibility Descriptors

struct MobileDocumentDetailDestinationSheetsModifier: ViewModifier {
    @Bindable var store: MobileWorkspaceStore
    let documentID: UUID
    let collectionID: UUID
    let isNoteContainer: Bool
    let isSplitView: Bool
    @Binding var showAddToNoteSheet: Bool
    @Binding var showMoveDestinationSheet: Bool

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $showAddToNoteSheet) {
                MobileDocumentAddToNoteSheet(
                    store: store,
                    targetDocumentID: documentID,
                    isSplitView: isSplitView
                )
            }
            .sheet(isPresented: $showMoveDestinationSheet) {
                MobileContainerMoveDestinationSheet(
                    store: store,
                    documentID: documentID,
                    currentCollectionID: collectionID,
                    isNoteContainerMove: isNoteContainer
                )
            }
    }
}

struct MobileChartAudioDescriptor: AXChartDescriptorRepresentable, Sendable {
    let title: String
    let metricLabel: String
    let totalFormatted: String
    let isContinuousLine: Bool
    let points: [(label: String, value: Double, formatted: String)]

    func makeChartDescriptor() -> AXChartDescriptor {
        let xAxis = AXCategoricalDataAxisDescriptor(
            title: "Category",
            categoryOrder: points.map(\.label)
        )
        let values = points.map(\.value)
        let minVal = min(0, values.min() ?? 0)
        let maxVal = max(1, values.max() ?? 1)
        let yAxis = AXNumericDataAxisDescriptor(
            title: metricLabel,
            range: minVal...maxVal,
            gridlinePositions: []
        ) { value in
            String(format: "%.2f", value)
        }
        let series = AXDataSeriesDescriptor(
            name: metricLabel,
            isContinuous: isContinuousLine,
            dataPoints: points.map { pt in
                AXDataPoint(x: pt.label, y: pt.value, label: "\(pt.label): \(pt.formatted)")
            }
        )
        return AXChartDescriptor(
            title: title,
            summary: "\(points.count) categories totaling \(totalFormatted).",
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: [series]
        )
    }
}

public enum CurioMobileKeyboardDismisser {
    @MainActor
    public static func dismiss() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
    }

    @MainActor
    fileprivate static func activeTextInputFirstResponder(in root: UIView?) -> UIView? {
        guard let root else { return nil }
        if root.isFirstResponder, root is UITextInput {
            return root
        }
        for sub in root.subviews {
            if let hit = activeTextInputFirstResponder(in: sub) {
                return hit
            }
        }
        return nil
    }
}

private final class CurioKeepKeyboardActiveMarkerView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private struct CurioKeepKeyboardOpenRegionBridge: UIViewRepresentable {
    func makeUIView(context: Context) -> CurioKeepKeyboardActiveMarkerView {
        CurioKeepKeyboardActiveMarkerView()
    }

    func updateUIView(_ uiView: CurioKeepKeyboardActiveMarkerView, context: Context) {}
}

@MainActor
private final class CurioWindowOutsideTapRecognizer: UITapGestureRecognizer, UIGestureRecognizerDelegate {
    var activeHostCount: Int = 0

    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
        addTarget(self, action: #selector(handleWindowTap(_:)))
    }

    @objc private func handleWindowTap(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended else { return }
        CurioMobileKeyboardDismisser.dismiss()
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let window = touch.window,
              CurioMobileKeyboardDismisser.activeTextInputFirstResponder(in: window) != nil else {
            return false
        }

        if Self.isTouch(touch, insideKeepOpenMarkerIn: window) {
            return false
        }

        var candidate: UIView? = touch.view
        while let view = candidate {
            if view is UITextField {
                return false
            }
            if let tv = view as? UITextView, tv.isEditable {
                return false
            }
            if view is UIControl {
                return false
            }
            candidate = view.superview
        }
        return true
    }

    private static func isTouch(_ touch: UITouch, insideKeepOpenMarkerIn root: UIView) -> Bool {
        if let marker = root as? CurioKeepKeyboardActiveMarkerView, !marker.isHidden, marker.alpha > 0.01 {
            let pt = touch.location(in: marker)
            if marker.bounds.contains(pt) {
                return true
            }
        }
        for sub in root.subviews where !sub.isHidden && sub.alpha > 0.01 {
            if isTouch(touch, insideKeepOpenMarkerIn: sub) {
                return true
            }
        }
        return false
    }
}

private struct CurioTapOutsideKeyboardDismissInjector: UIViewRepresentable {
    func makeUIView(context: Context) -> ProbeView {
        ProbeView()
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        uiView.attachToWindowIfNeeded()
    }

    static func dismantleUIView(_ uiView: ProbeView, coordinator: ()) {
        uiView.detachFromWindowIfNeeded()
    }

    final class ProbeView: UIView {
        private weak var attachedWindow: UIWindow?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            backgroundColor = .clear
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func willMove(toWindow newWindow: UIWindow?) {
            super.willMove(toWindow: newWindow)
            if newWindow == nil {
                detachFromWindowIfNeeded()
            }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            attachToWindowIfNeeded()
        }

        func attachToWindowIfNeeded() {
            guard let win = window else { return }
            if attachedWindow === win { return }
            detachFromWindowIfNeeded()
            if let existing = win.gestureRecognizers?.first(where: { $0 is CurioWindowOutsideTapRecognizer }) as? CurioWindowOutsideTapRecognizer {
                existing.activeHostCount += 1
            } else {
                let recognizer = CurioWindowOutsideTapRecognizer()
                recognizer.activeHostCount = 1
                win.addGestureRecognizer(recognizer)
            }
            attachedWindow = win
        }

        func detachFromWindowIfNeeded() {
            guard let win = attachedWindow else { return }
            if let existing = win.gestureRecognizers?.first(where: { $0 is CurioWindowOutsideTapRecognizer }) as? CurioWindowOutsideTapRecognizer {
                existing.activeHostCount = max(0, existing.activeHostCount - 1)
                if existing.activeHostCount == 0 {
                    win.removeGestureRecognizer(existing)
                }
            }
            attachedWindow = nil
        }
    }
}

extension View {
    public func curioDismissKeyboardOnTapOutside() -> some View {
        background(
            CurioTapOutsideKeyboardDismissInjector()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(false)
        )
    }

    public func curioKeepKeyboardOpenRegion() -> some View {
        background(
            CurioKeepKeyboardOpenRegionBridge()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(false)
        )
    }
}

struct CatalogAPIKeysSettingsPage: View {
    @Bindable var store: MobileWorkspaceStore

    @State private var tmdbKey: String = ""
    @State private var brandfetchKey: String = ""
    @State private var braveSearchKey: String = ""
    @State private var discogsKey: String = ""
    @State private var googleBooksKey: String = ""
    @State private var catalogProxyURL: String = ""

    var body: some View {
        Form {
            Section {
                NavigationLink {
                    MobileCatalogPacksSettingsPage(store: store)
                } label: {
                    LabeledContent("Offline Catalog Packs") {
                        Text("\(store.coreStore.localCatalogIndex.totalIndexedItems().formatted()) items")
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                CurioMobileSectionHeaderWithInfo(
                    title: "Offline Catalog",
                    infoTitle: "Offline Catalog Packs",
                    summary: "Browse installed reference packs, import .json or .gz pack files offline, or download additional catalog packs."
                )
            }
            .textCase(nil)

            Section {
                mobileAPIKeyRow(
                    label: "TMDB",
                    prompt: "API Key or Read Token",
                    infoTitle: "TMDB (Movies & TV)",
                    infoSummary: "Adds high-resolution movie and TV posters, cast lists, and release metadata from The Movie Database when Online Mode is active. Curio uses the TMDB API when configured, but is not endorsed or certified by TMDB.",
                    text: $tmdbKey,
                    isSecret: true
                )

                mobileAPIKeyRow(
                    label: "Brandfetch",
                    prompt: "Client ID or pk_…",
                    infoTitle: "Brandfetch / Logo.dev",
                    infoSummary: "Fetches company icons and wordmarks when cataloging subscriptions, apps, or vendors online.",
                    text: $brandfetchKey,
                    isSecret: true
                )

                mobileAPIKeyRow(
                    label: "Discogs",
                    prompt: "Personal Token",
                    infoTitle: "Discogs (Vinyl & Music)",
                    infoSummary: "Unlocks detailed vinyl, CD, and cassette pressing editions, catalog numbers, and tracklists from Discogs.",
                    text: $discogsKey,
                    isSecret: true
                )

                mobileAPIKeyRow(
                    label: "Google Books",
                    prompt: "API Key",
                    infoTitle: "Google Books",
                    infoSummary: "Supplements Open Library book and ISBN lookups with additional editions, page counts, and book covers.",
                    text: $googleBooksKey,
                    isSecret: true
                )

                mobileAPIKeyRow(
                    label: "Brave Search",
                    prompt: "Web Image Key",
                    infoTitle: "Brave Web Image Search",
                    infoSummary: "Enables direct web image search inside Curio's image picker using your own Brave Search API key.",
                    text: $braveSearchKey,
                    isSecret: true
                )

                mobileAPIKeyRow(
                    label: "Proxy URL",
                    prompt: "https://proxy.example.com",
                    infoTitle: "Custom Catalog Proxy URL",
                    infoSummary: "Optional self-hosted HTTPS proxy server for routing online catalog lookups through your own endpoint.",
                    text: $catalogProxyURL,
                    isSecret: false
                )
            } header: {
                CurioMobileSectionHeaderWithInfo(
                    title: "Optional API Keys",
                    summary: "You do not need any API keys to use Curio. Offline packs, Music, Books, Apps, and Logos work out of the box — add personal keys here only for specialist online sources."
                )
            }
            .textCase(nil)

            Section {
                HStack(spacing: 6) {
                    Button("Save to Keychain") {
                        do {
                            try store.cipher.saveAPIKey(tmdbKey, for: .tmdb)
                            try store.cipher.saveAPIKey(brandfetchKey, for: .brandfetchClientID)
                            try store.cipher.saveAPIKey(braveSearchKey, for: .braveSearch)
                            try store.cipher.saveAPIKey(discogsKey, for: .discogs)
                            try store.cipher.saveAPIKey(googleBooksKey, for: .googleBooks)
                            try store.cipher.saveAPIKey(catalogProxyURL, for: .catalogProxyBaseURL)
                            store.showToast("Saved API keys to Keychain")
                        } catch {
                            store.showToast(error.localizedDescription)
                        }
                    }
                    .buttonStyle(.borderless)

                    MobileInlineInfoButton(
                        title: "Local Keychain Storage",
                        summary: "Your optional API keys are saved exclusively in the Keychain on this device and are never uploaded to servers. Clear any field and tap Save to remove it."
                    )
                    Spacer()
                }
            }
        }
        .curioMobileListEdgeBlur()
        .navigationTitle("Catalog Packs & API Keys")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Catalog Packs & API Keys",
                    summary: "Offline Catalog Packs work right on your device without an internet connection, while Music, Books, Apps, and Logos work automatically when Online Mode is active.",
                    steps: [
                        ("Offline Catalog Packs", "Tap Offline Catalog Packs to view installed packs, import pack files from Files or AirDrop, or download extra packs."),
                        ("Optional API Keys", "Add personal keys only if you want extended TMDB film posters, Discogs vinyl pressings, Google Books editions, or Brave image search."),
                        ("Stored in Keychain Only", "Keys remain strictly on this device. Leave a field blank and tap Save to remove it.")
                    ]
                )
            }
        }
        .onAppear {
            tmdbKey = store.cipher.loadAPIKey(for: .tmdb) ?? ""
            brandfetchKey = store.cipher.loadAPIKey(for: .brandfetchClientID) ?? ""
            braveSearchKey = store.cipher.loadAPIKey(for: .braveSearch) ?? ""
            discogsKey = store.cipher.loadAPIKey(for: .discogs) ?? ""
            googleBooksKey = store.cipher.loadAPIKey(for: .googleBooks) ?? ""
            catalogProxyURL = store.cipher.loadAPIKey(for: .catalogProxyBaseURL) ?? ""
        }
    }

    private func mobileAPIKeyRow(
        label: String,
        prompt: String,
        infoTitle: String,
        infoSummary: String,
        text: Binding<String>,
        isSecret: Bool
    ) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                Text(label)
                    .font(.subheadline)
                    .lineLimit(1)
                MobileInlineInfoButton(title: infoTitle, summary: infoSummary)
            }
            .frame(width: 122, alignment: .leading)

            if isSecret {
                SecureField(prompt, text: text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } else {
                TextField(prompt, text: text)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
        }
    }
}
