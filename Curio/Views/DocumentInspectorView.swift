import AppKit
import CurioCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Column 3 / Right Panel: Apple Notes Unified Document Detail View & Toolbar Segment

/// Reusable `52pt` Document Detail toolbar segment (`Title` | `[Edit]` · `[Share | ⋯]` | `🔍▾ Search`).
/// Shared between `MainWorkspaceView`'s split-tracking unified toolbar and standalone / Gallery-opened detail views.
public struct DocumentDetailToolbarSegment: View {
    @Bindable var store: WorkspaceStore
    public var availableWidth: CGFloat
    public var showLeadingWindowControls: Bool
    public var leadingWindowControls: AnyView?
    public var galleryBackInfo: (title: String, countText: String, onBack: () -> Void)?
    public var leadingPadding: CGFloat
    public var trailingPadding: CGFloat
    public var isSearchFieldFocused: Binding<Bool>?
    public var externalGlassNamespace: Namespace.ID?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var internalGlassNamespace
    @State private var showNoteTagsPopover: Bool = false

    public init(
        store: WorkspaceStore,
        availableWidth: CGFloat = 680,
        showLeadingWindowControls: Bool = false,
        leadingWindowControls: AnyView? = nil,
        galleryBackInfo: (title: String, countText: String, onBack: () -> Void)? = nil,
        leadingPadding: CGFloat = 12,
        trailingPadding: CGFloat = 14,
        isSearchFieldFocused: Binding<Bool>? = nil,
        externalGlassNamespace: Namespace.ID? = nil
    ) {
        self.store = store
        self.availableWidth = availableWidth
        self.showLeadingWindowControls = showLeadingWindowControls
        self.leadingWindowControls = leadingWindowControls
        self.galleryBackInfo = galleryBackInfo
        self.leadingPadding = leadingPadding
        self.trailingPadding = trailingPadding
        self.isSearchFieldFocused = isSearchFieldFocused
        self.externalGlassNamespace = externalGlassNamespace
    }

    private var activeGlassNamespace: Namespace.ID {
        externalGlassNamespace ?? internalGlassNamespace
    }

    private var activeUnlockedDocAndCol: (doc: DocumentRecord, col: CollectionSchema)? {
        guard let doc = store.primarySelectedDocument,
              let col = store.collections.first(where: { $0.id == doc.collectionID }),
              store.isCollectionUnlocked(col) else {
            return nil
        }
        return (doc, col)
    }

    public var body: some View {
        let itemSpacing = CurioTopBarMetrics.interGroupSpacing

        HStack(spacing: itemSpacing) {
            if showLeadingWindowControls, let leadingWindowControls {
                leadingWindowControls
            }

            if let galleryBackInfo {
                galleryBackHeaderButton(galleryBackInfo)
            }

            if let pair = activeUnlockedDocAndCol {
                let isNote = pair.col.containerKind.isNoteContainer
                let fields = store.fieldsByCollection[pair.col.id] ?? []
                let title = pair.doc.primaryTitle(fields: fields)

                CurioToolbarCircleButton(
                    systemImage: isNote ? "square.and.pencil" : "doc.badge.plus",
                    helpText: isNote ? "New Note (⌘N)" : "New Document (⌘N)",
                    accessibilityTitle: isNote ? "New Note" : "New Document"
                ) {
                    CurioFocusHelper.resignActiveTextInput()
                    if isNote {
                        _ = store.createAndSelectNewNote(in: pair.col.id)
                    } else {
                        store.beginNewDocumentSheet(in: pair.doc.collectionID)
                    }
                }
                .background(CurioToolbarIdentifierProbe(id: "curio.toolbar.composeButton"))
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(2)

                if isNote {
                    Spacer(minLength: 6)
                    MacNoteToolbarControlsCluster(store: store, note: pair.doc)
                        .fixedSize(horizontal: true, vertical: false)
                        .layoutPriority(1.8)
                    Spacer(minLength: 6)
                } else {
                    Text(title)
                        .font(CurioTypography.cardTitle)
                        .foregroundStyle(.primary)
                        .curioSmoothFadeTruncation(fadeLength: 28)
                        .layoutPriority(0)
                        .background(CurioToolbarIdentifierProbe(id: "curio.toolbar.documentTitle"))

                    Spacer(minLength: 8)
                }
            } else if store.isInspectorVisible {
                Text("Overview")
                    .font(CurioTypography.rowTitleSemibold)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .layoutPriority(0)

                Spacer(minLength: 8)
            } else {
                Spacer(minLength: 8)
            }

            // Trailing cluster: `[Edit Icon]` (`pencil`) + `[Share | ⋯]` (grouped) + `[Search]` at far right
            CurioLiquidGlassToolbarCluster(spacing: itemSpacing) {
                if let pair = activeUnlockedDocAndCol {
                    let isNote = pair.col.containerKind.isNoteContainer
                    let isEditingInline = store.inlineDocumentEditSession?.existingDocumentID == pair.doc.id
                    if isNote {
                        CurioToolbarShareAndEllipsisCapsule(
                            shareHelpText: "Share Note",
                            menuHelpText: "Note Actions",
                            onShare: { anchor in
                                CurioFocusHelper.resignActiveTextInput()
                                CurioDocumentShareHelper.presentShare(
                                    for: pair.doc,
                                    in: store,
                                    relativeTo: anchor
                                )
                            }
                        ) {
                            documentActionsMenuItems(doc: pair.doc, collection: pair.col)
                        }
                        .popover(isPresented: $showNoteTagsPopover, arrowEdge: .bottom) {
                            CurioFluidPopoverContainer(anchor: .top) {
                                MacNoteTagPickerPopover(store: store, note: pair.doc)
                            }
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .layoutPriority(2)
                    } else if isEditingInline {
                        HStack(spacing: itemSpacing) {
                            CurioToolbarCircleButton(
                                systemImage: "xmark",
                                helpText: "Cancel Editing (Esc)",
                                accessibilityTitle: "Cancel Editing"
                            ) {
                                CurioFocusHelper.resignActiveTextInput()
                                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                    store.cancelInlineDocumentEdit()
                                }
                            }
                            .keyboardShortcut(.cancelAction)
                            .fixedSize(horizontal: true, vertical: false)
                            .layoutPriority(2)

                            CurioToolbarCircleButton(
                                systemImage: "checkmark",
                                isProminent: true,
                                helpText: "Save Changes (⌘E)",
                                accessibilityTitle: "Save Changes"
                            ) {
                                CurioFocusHelper.resignActiveTextInput()
                                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                    store.requestCommitInlineDocumentEdit()
                                }
                            }
                            .background(CurioToolbarIdentifierProbe(id: "curio.toolbar.editButton"))
                            .keyboardShortcut("e", modifiers: [.command])
                            .fixedSize(horizontal: true, vertical: false)
                            .layoutPriority(2)
                        }
                        .transition(.scale(scale: 0.92).combined(with: .opacity))
                    } else {
                        HStack(spacing: itemSpacing) {
                            CurioToolbarCircleButton(
                                systemImage: "pencil",
                                helpText: "Edit Document (⌘E)",
                                accessibilityTitle: "Edit Document"
                            ) {
                                CurioFocusHelper.resignActiveTextInput()
                                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                    store.beginInlineDocumentEditing(for: pair.doc.id)
                                }
                            }
                            .background(CurioToolbarIdentifierProbe(id: "curio.toolbar.editButton"))
                            .keyboardShortcut("e", modifiers: [.command])
                            .fixedSize(horizontal: true, vertical: false)
                            .layoutPriority(2)

                            CurioToolbarShareAndEllipsisCapsule(
                                shareHelpText: "Share Document",
                                menuHelpText: "Document Actions",
                                onShare: { anchor in
                                    CurioFocusHelper.resignActiveTextInput()
                                    CurioDocumentShareHelper.presentShare(
                                        for: pair.doc,
                                        in: store,
                                        relativeTo: anchor
                                    )
                                }
                            ) {
                                documentActionsMenuItems(doc: pair.doc, collection: pair.col)
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            .layoutPriority(2)
                        }
                        .transition(.scale(scale: 0.94).combined(with: .opacity))
                    }
                } else if store.isInspectorVisible {
                    CurioToolbarCircleButton(
                        systemImage: "sidebar.right",
                        helpText: "Hide Inspector (⌥⌘I)",
                        accessibilityTitle: "Hide Inspector"
                    ) {
                        CurioFocusHelper.resignActiveTextInput()
                        CurioMotion.perform(reduceMotion: reduceMotion) {
                            store.isInspectorVisible = false
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(2)
                }

                CurioGlobalSearchPill(
                    store: store,
                    isSearchFieldFocused: isSearchFieldFocused,
                    availableContainerWidth: availableWidth,
                    glassNamespace: activeGlassNamespace,
                    glassMorphID: "curio.toolbar.search"
                )
            }
            .layoutPriority(1.5)
        }
        .padding(.leading, showLeadingWindowControls ? CurioTopBarMetrics.trafficLightsClearanceWidth : leadingPadding)
        .padding(.trailing, trailingPadding)
        .frame(maxWidth: .infinity)
        .frame(height: CurioTopBarMetrics.height)
    }

    private func galleryBackHeaderButton(
        _ back: (title: String, countText: String, onBack: () -> Void)
    ) -> some View {
        CurioToolbarCircleButton(
            systemImage: "chevron.backward",
            helpText: "Back to \(back.title) (⌘[)",
            accessibilityTitle: "Back to \(back.title)"
        ) {
            CurioFocusHelper.resignActiveTextInput()
            back.onBack()
        }
        .fixedSize(horizontal: true, vertical: false)
        .layoutPriority(2)
    }

    @ViewBuilder
    private func documentActionsMenuItems(doc: DocumentRecord, collection: CollectionSchema) -> some View {
        let isNote = collection.containerKind.isNoteContainer
        let otherUnlockedCols = store.collections.filter { target in
            guard target.id != doc.collectionID, store.isCollectionUnlocked(target) else { return false }
            return isNote ? target.containerKind.isNoteContainer : target.containerKind == .collection
        }

        Button {
            CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                store.toggleFavorite(docID: doc.id)
            }
        } label: {
            Label(
                doc.isFavorite ? (isNote ? "Unpin Note" : "Unpin Document") : (isNote ? "Pin Note" : "Pin Document"),
                systemImage: doc.isFavorite ? "pin.slash" : "pin"
            )
        }

        if isNote {
            let latestDoc = store.documentsByID[doc.id] ?? doc
            let currentTags = store.coreStore.readNotePayload(for: latestDoc).tags
            let customTags = currentTags.filter { tag in
                !NotesCollectionSpec.defaultTagPresets.contains(where: { $0.name.caseInsensitiveCompare(tag) == .orderedSame })
            }

            Menu {
                ForEach(NotesCollectionSpec.defaultTagPresets) { opt in
                    let isApplied = currentTags.contains(where: { $0.caseInsensitiveCompare(opt.name) == .orderedSame })
                    Button {
                        MacNoteToolbarControlsCluster.toggleNoteTag(opt.name, for: latestDoc, in: store)
                    } label: {
                        if isApplied {
                            Label(opt.name, systemImage: "checkmark")
                        } else {
                            Text(opt.name)
                        }
                    }
                }

                if !customTags.isEmpty {
                    Divider()
                    ForEach(customTags, id: \.self) { custom in
                        Button {
                            MacNoteToolbarControlsCluster.toggleNoteTag(custom, for: latestDoc, in: store)
                        } label: {
                            Label("#\(custom)", systemImage: "checkmark")
                        }
                    }
                }

                Divider()

                Button {
                    showNoteTagsPopover = true
                } label: {
                    Label("Manage Tags…", systemImage: "plus")
                }
            } label: {
                Label(
                    currentTags.isEmpty ? "Tags" : "Tags (\(currentTags.count))",
                    systemImage: "tag"
                )
            }
        }

        if !isNote {
            Button {
                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                    store.beginInlineDocumentEditing(for: doc.id)
                }
            } label: {
                Label("Edit Document", systemImage: "pencil")
            }
        }

        Button {
            if isNote {
                _ = store.createAndSelectNewNote(in: doc.collectionID)
            } else {
                store.beginNewDocumentSheet(in: doc.collectionID)
            }
        } label: {
            Label(isNote ? "New Note" : "New Document…", systemImage: isNote ? "square.and.pencil" : "doc.badge.plus")
        }

        if !isNote {
            Button {
                store.selectCollection(doc.collectionID)
                store.openFieldsInEditMode = false
                store.showSchemaDesignerSheet = true
            } label: {
                Label("Fields…", systemImage: "slider.horizontal.3")
            }
        }

        Button {
            _ = store.duplicateDocument(docID: doc.id)
        } label: {
            Label(isNote ? "Duplicate Note" : "Duplicate Document", systemImage: "plus.square.on.square")
        }

        Divider()

        CurioDocumentCardOptionsMenu(store: store, document: doc, collection: collection)

        Divider()

        Button {
            Self.promptChooseCoverImage(for: doc, in: store)
        } label: {
            Label(doc.coverBanner == nil ? "Upload Cover…" : "Replace Cover…", systemImage: "arrow.up.to.line")
        }

        Button {
            store.webImageSearchRequest = WebImageFieldSearchRequest(
                docID: doc.id,
                fieldID: DocumentRecord.coverBannerEncryptionContextID
            )
        } label: {
            Label("Search Cover…", systemImage: "magnifyingglass")
        }

        if doc.coverBanner != nil {
            if isNote {
                let currentSize = doc.coverDisplaySize ?? .large
                Menu {
                    ForEach(NoteCoverDisplaySize.allCases) { sz in
                        Button {
                            try? store.coreStore.setNoteCoverDisplaySize(sz, for: doc.id)
                        } label: {
                            Label(sz.displayName, systemImage: currentSize == sz ? "checkmark" : sz.symbolName)
                        }
                    }
                } label: {
                    Label("Cover Size (\(currentSize.shortTitle))", systemImage: currentSize.symbolName)
                }
            }

            Button(role: .destructive) {
                store.setDocumentCoverBanner(nil, for: doc.id)
            } label: {
                Label("Remove Cover", systemImage: "trash")
            }
        }

        Divider()

        if !otherUnlockedCols.isEmpty {
            Menu {
                ForEach(otherUnlockedCols) { targetCol in
                    Button {
                        _ = store.moveDocument(doc.id, toCollectionID: targetCol.id)
                    } label: {
                        Label(targetCol.name, systemImage: targetCol.iconName)
                    }
                }
            } label: {
                Label(isNote ? "Move to Notebook" : "Move to Collection", systemImage: isNote ? "book.pages" : "folder")
            }

            Divider()
        }

        Menu {
            Button {
                CurioDocumentShareHelper.exportSingleDocument(doc, in: store, asJSON: true)
            } label: {
                Label("Export as JSON…", systemImage: "curlybraces")
            }

            Button {
                CurioDocumentShareHelper.exportSingleDocument(doc, in: store, asJSON: false)
            } label: {
                Label("Export as Markdown…", systemImage: "doc.plaintext")
            }

            Divider()

            Button {
                let text = store.formattedDocumentSummaryText(for: doc)
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                store.alertBannerMessage = "Copied document summary to clipboard."
            } label: {
                Label("Copy Summary", systemImage: "doc.on.doc")
            }

            Button {
                let urlStr = "curio://document?id=\(doc.shortID)"
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(urlStr, forType: .string)
                store.alertBannerMessage = "Copied curio:// deep link."
            } label: {
                Label("Copy Deep Link", systemImage: "link")
            }

            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(doc.shortID, forType: .string)
                store.alertBannerMessage = "Copied Short ID \(doc.shortID)."
            } label: {
                Label("Copy Short ID (\(doc.shortID))", systemImage: "number")
            }

            Button {
                store.regenerateShortID(docID: doc.id)
            } label: {
                Label("New Short ID", systemImage: "arrow.triangle.2.circlepath.circle")
            }

            Divider()

            Button {
                Self.printDocumentSummary(doc, in: store)
            } label: {
                Label("Print…", systemImage: "printer")
            }
        } label: {
            Label("Export & Copy", systemImage: "square.and.arrow.down")
        }

        if galleryBackInfo != nil {
            Button {
                store.setInlineGalleryMode(false, for: collection.id)
            } label: {
                Label("View as List", systemImage: "list.bullet")
            }
        }

        Button {
            CurioMotion.performPageTransition(reduceMotion: reduceMotion) {
                store.closeActiveDocument()
            }
        } label: {
            Label(isNote ? "Close Note" : "Close Document", systemImage: "xmark.circle")
        }

        Divider()

        Button(role: .destructive) {
            store.deleteDocuments(ids: [doc.id])
        } label: {
            Label(isNote ? "Delete Note" : "Delete Document", systemImage: "trash")
        }
    }

    @MainActor
    static func promptChooseCoverImage(for doc: DocumentRecord, in store: WorkspaceStore) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = "Upload"
        if panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) {
            store.attachImageData(
                data,
                filename: url.lastPathComponent,
                to: doc.id,
                fieldID: DocumentRecord.coverBannerEncryptionContextID
            )
        }
    }

    @MainActor
    static func printDocumentSummary(_ doc: DocumentRecord, in store: WorkspaceStore) {
        let summary = store.formattedDocumentSummaryText(for: doc)
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 468, height: 648))
        textView.isEditable = false
        textView.font = .systemFont(ofSize: 12)
        textView.string = summary
        let printInfo = NSPrintInfo.shared
        printInfo.topMargin = 48
        printInfo.bottomMargin = 48
        printInfo.leftMargin = 48
        printInfo.rightMargin = 48
        let op = NSPrintOperation(view: textView, printInfo: printInfo)
        op.showsPrintPanel = true
        op.showsProgressPanel = true
        op.run()
    }
}

public struct MacNoteTagPickerPopover: View {
    @Bindable var store: WorkspaceStore
    public let note: DocumentRecord
    @State private var customTagInput: String = ""

    public init(store: WorkspaceStore, note: DocumentRecord) {
        self.store = store
        self.note = note
    }

    public var body: some View {
        let latestDoc = store.documentsByID[note.id] ?? note
        let currentTags = store.coreStore.readNotePayload(for: latestDoc).tags
        let customTags = currentTags.filter { tag in
            !NotesCollectionSpec.defaultTagPresets.contains(where: { $0.name.caseInsensitiveCompare(tag) == .orderedSame })
        }

        return VStack(alignment: .leading, spacing: 10) {
            Text("Tags")
                .font(CurioTypography.rowTitleSemibold)

            CurioFormCard {
                CurioFormTextInputRow("Add custom tag…", text: $customTagInput) {
                    let trimmed = customTagInput.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
                    if !trimmed.isEmpty {
                        MacNoteToolbarControlsCluster.toggleNoteTag(trimmed, for: latestDoc, in: store)
                    }
                    customTagInput = ""
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                ForEach(NotesCollectionSpec.defaultTagPresets) { opt in
                    let isApplied = currentTags.contains(where: { $0.caseInsensitiveCompare(opt.name) == .orderedSame })
                    Button {
                        MacNoteToolbarControlsCluster.toggleNoteTag(opt.name, for: latestDoc, in: store)
                    } label: {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(Color(hex: opt.colorHex))
                                .frame(width: 8, height: 8)
                            Text(opt.name)
                                .font(CurioTypography.rowTitle)
                                .foregroundStyle(.primary)
                            Spacer()
                            if isApplied {
                                Image(systemName: "checkmark")
                                    .font(CurioTypography.sectionHeader)
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .curioInteractiveRowStyle()
                }

                ForEach(customTags, id: \.self) { custom in
                    Button {
                        MacNoteToolbarControlsCluster.toggleNoteTag(custom, for: latestDoc, in: store)
                    } label: {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(Color(hex: "#FF9500"))
                                .frame(width: 8, height: 8)
                            Text("#\(custom)")
                                .font(CurioTypography.rowTitle)
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "checkmark")
                                .font(CurioTypography.sectionHeader)
                                .foregroundStyle(Color.accentColor)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .curioInteractiveRowStyle()
                }
            }
        }
        .padding(14)
        .frame(width: 248)
    }
}

/// Applies a smooth continuous `14...20pt` horizontal inset directly inside SwiftUI's `Layout` pass
/// so resizing the right pane never triggers `@State` invalidations or formula/field-row re-evaluations.
struct CurioResponsiveDetailInsetLayout: Layout {
    private static func resolvedInset(for width: CGFloat) -> CGFloat {
        let t = max(0.0, min(1.0, (width - 380.0) / (500.0 - 380.0)))
        return 14.0 + 6.0 * t
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let totalW = max(1, proposal.width ?? 640)
        guard let first = subviews.first else {
            return CGSize(width: totalW, height: 0)
        }
        let inset = Self.resolvedInset(for: totalW)
        let innerW = max(1, totalW - inset * 2)
        let childSize = first.sizeThatFits(ProposedViewSize(width: innerW, height: nil))
        return CGSize(width: totalW, height: childSize.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let first = subviews.first else { return }
        let inset = Self.resolvedInset(for: bounds.width)
        let innerW = max(1, bounds.width - inset * 2)
        let childSize = first.sizeThatFits(ProposedViewSize(width: innerW, height: nil))
        first.place(
            at: CGPoint(x: bounds.minX + inset, y: bounds.minY),
            anchor: .topLeading,
            proposal: ProposedViewSize(width: innerW, height: childSize.height)
        )
    }
}

public struct DocumentDetailColumnView: View {
    @Bindable var store: WorkspaceStore
    public var embedsHeaderBar: Bool
    public var containerWidth: CGFloat?
    public var showLeadingWindowControls: Bool
    public var leadingWindowControls: AnyView?
    public var galleryBackInfo: (title: String, countText: String, onBack: () -> Void)?
    public var isSearchFieldFocused: Binding<Bool>?
    public var externalGlassNamespace: Namespace.ID?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fallbackMeasuredWidth: CGFloat = 640
    @State private var revealedSecrets: [UUID: String] = [:]
    @State private var revealedGroupItemSecrets: [String: String] = [:]
    @State private var copiedShortIDFeedback: Bool = false
    @State private var isShortIDHovered: Bool = false
    @State private var quickLookItem: QuickLookMediaItem?
    @State private var activeImageDropOrPasteFieldID: UUID?
    @State private var showDetailImageImporter: Bool = false
    @State private var isHoveringCoverBanner: Bool = false
    @State private var isHoveringAddCoverStrip: Bool = false

    public init(
        store: WorkspaceStore,
        embedsHeaderBar: Bool = true,
        containerWidth: CGFloat? = nil,
        showLeadingWindowControls: Bool = false,
        leadingWindowControls: AnyView? = nil,
        galleryBackInfo: (title: String, countText: String, onBack: () -> Void)? = nil,
        isSearchFieldFocused: Binding<Bool>? = nil,
        externalGlassNamespace: Namespace.ID? = nil
    ) {
        self.store = store
        self.embedsHeaderBar = embedsHeaderBar
        self.containerWidth = containerWidth
        self.showLeadingWindowControls = showLeadingWindowControls
        self.leadingWindowControls = leadingWindowControls
        self.galleryBackInfo = galleryBackInfo
        self.isSearchFieldFocused = isSearchFieldFocused
        self.externalGlassNamespace = externalGlassNamespace
    }

    private var effectiveHeaderWidth: CGFloat {
        containerWidth ?? fallbackMeasuredWidth
    }

    public var body: some View {
        ZStack {
            if let doc = store.primarySelectedDocument,
               let docCol = store.collections.first(where: { $0.id == doc.collectionID }),
               store.isCollectionUnlocked(docCol) {
                if let inlineSession = store.inlineDocumentEditSession,
                   inlineSession.existingDocumentID == doc.id {
                    EditDocumentSheet(
                        store: store,
                        initialSession: inlineSession,
                        embeddedInDetailPane: true
                    ) {
                        if embedsHeaderBar {
                            AnyView(
                                ZStack {
                                    CurioToolbarWindowDragArea()
                                    DocumentDetailToolbarSegment(
                                        store: store,
                                        availableWidth: effectiveHeaderWidth,
                                        showLeadingWindowControls: showLeadingWindowControls,
                                        leadingWindowControls: leadingWindowControls,
                                        galleryBackInfo: galleryBackInfo,
                                        leadingPadding: 14,
                                        trailingPadding: 14,
                                        isSearchFieldFocused: isSearchFieldFocused,
                                        externalGlassNamespace: externalGlassNamespace
                                    )
                                }
                                .frame(height: CurioTopBarMetrics.height)
                            )
                        } else {
                            AnyView(
                                Color.clear
                                    .frame(height: CurioTopBarMetrics.height)
                                    .allowsHitTesting(false)
                            )
                        }
                    }
                    .id("edit-\(doc.id.uuidString)")
                    .transition(.curioPageDissolve(reduceMotion: reduceMotion))
                } else if docCol.containerKind.isNoteContainer {
                    MacNoteCanvasDetailView(
                        store: store,
                        note: doc,
                        container: docCol,
                        topHeaderOverlay: {
                            if embedsHeaderBar {
                                AnyView(
                                    ZStack {
                                        CurioToolbarWindowDragArea()
                                        DocumentDetailToolbarSegment(
                                            store: store,
                                            availableWidth: effectiveHeaderWidth,
                                            showLeadingWindowControls: showLeadingWindowControls,
                                            leadingWindowControls: leadingWindowControls,
                                            galleryBackInfo: galleryBackInfo,
                                            leadingPadding: 14,
                                            trailingPadding: 14,
                                            isSearchFieldFocused: isSearchFieldFocused,
                                            externalGlassNamespace: externalGlassNamespace
                                        )
                                    }
                                    .frame(height: CurioTopBarMetrics.height)
                                )
                            } else {
                                AnyView(
                                    Color.clear
                                        .frame(height: CurioTopBarMetrics.height)
                                        .allowsHitTesting(false)
                                )
                            }
                        }
                    )
                    .id("note-\(doc.id.uuidString)")
                    .transition(.curioPageDissolve(reduceMotion: reduceMotion))
                } else {
                    populatedDetailView(doc: doc, collection: docCol)
                        .id("read-\(doc.id.uuidString)")
                        .transition(.curioPageDissolve(reduceMotion: reduceMotion))
                }
            } else {
                emptyPlaceholderDetailView
                    .transition(.opacity)
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            (embedsHeaderBar && containerWidth == nil) ? proxy.size.width : 0
        } action: { newW in
            if embedsHeaderBar, containerWidth == nil, newW > 1, abs(fallbackMeasuredWidth - newW) > 0.5 {
                fallbackMeasuredWidth = newW
            }
        }
        .onChange(of: store.primarySelectedDocument?.id) { _, nextDocID in
            revealedSecrets.removeAll()
            revealedGroupItemSecrets.removeAll()
            if let editingID = store.inlineDocumentEditSession?.existingDocumentID, editingID != nextDocID {
                store.cancelInlineDocumentEdit()
            }
        }
        .onDisappear {
            revealedSecrets.removeAll()
            revealedGroupItemSecrets.removeAll()
            quickLookItem = nil
        }
        .onChange(of: store.isAppLocked) { _, locked in
            if locked {
                revealedSecrets.removeAll()
                revealedGroupItemSecrets.removeAll()
                quickLookItem = nil
            }
        }
        .onChange(of: store.isApplicationActive) { _, active in
            if !active && (CurioPrivacyPolicy.shared.blurWhenInactive || CurioPrivacyPolicy.shared.autoLockTimeoutSeconds == 1) {
                revealedSecrets.removeAll()
                revealedGroupItemSecrets.removeAll()
            }
        }
        .onChange(of: store.unlockedCollectionIDs) { _, _ in
            if let doc = store.primarySelectedDocument,
               let col = store.collections.first(where: { $0.id == doc.collectionID }),
               !store.isCollectionUnlocked(col) {
                revealedSecrets.removeAll()
                revealedGroupItemSecrets.removeAll()
                quickLookItem = nil
            } else if !store.vaultKeyManager.isVaultKeyAvailable {
                revealedSecrets.removeAll()
                revealedGroupItemSecrets.removeAll()
                quickLookItem = nil
            }
        }
        .onChange(of: store.privacyRefreshRevision) { _, _ in
            if store.isAppLocked {
                revealedSecrets.removeAll()
                revealedGroupItemSecrets.removeAll()
                quickLookItem = nil
            } else if let doc = store.primarySelectedDocument,
               let col = store.collections.first(where: { $0.id == doc.collectionID }),
               !store.isCollectionUnlocked(col) {
                revealedSecrets.removeAll()
                revealedGroupItemSecrets.removeAll()
                quickLookItem = nil
            }
        }
        .sheet(item: $quickLookItem) { item in
            CurioImageQuickLookSheet(item: item, vault: store.mediaVault)
        }
        .fileImporter(
            isPresented: $showDetailImageImporter,
            allowedContentTypes: [.image],
            allowsMultipleSelection: false
        ) { result in
            guard let doc = store.primarySelectedDocument,
                  let fieldID = activeImageDropOrPasteFieldID,
                  case .success(let urls) = result,
                  let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url) {
                store.attachImageData(data, filename: url.lastPathComponent, to: doc.id, fieldID: fieldID)
            }
        }
    }

    // MARK: - Calm Collection Overview / Empty Detail State

    private var emptyPlaceholderDetailView: some View {
        VStack(spacing: 0) {
            if embedsHeaderBar {
                ZStack {
                    CurioToolbarWindowDragArea()
                    DocumentDetailToolbarSegment(
                        store: store,
                        availableWidth: effectiveHeaderWidth,
                        showLeadingWindowControls: showLeadingWindowControls,
                        leadingWindowControls: leadingWindowControls,
                        galleryBackInfo: galleryBackInfo,
                        leadingPadding: 14,
                        trailingPadding: 14,
                        isSearchFieldFocused: isSearchFieldFocused,
                        externalGlassNamespace: externalGlassNamespace
                    )
                }
                .frame(height: CurioTopBarMetrics.height)
            } else {
                Color.clear
                    .frame(height: CurioTopBarMetrics.height)
                    .allowsHitTesting(false)
            }

            CollectionOverviewInspectorView(store: store)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Populated Read-Mode Grouped Cards View (Full-Height Scroll Beneath Unified 52pt Top Bar)

    private func populatedDetailView(doc: DocumentRecord, collection: CollectionSchema) -> some View {
        let allFields = store.fieldsByCollection[collection.id] ?? []
        let docVisibleFields = allFields.filter {
            store.coreStore.shouldDisplayFieldInDocument($0, on: doc, collectionFields: allFields)
        }
        let bannerMedia = doc.resolvedDocumentBannerMedia(fields: docVisibleFields)?.media
        let cardGroups = store.groupedFieldCards(
            for: collection.id,
            includeHidden: false,
            editableOnly: false,
            evaluatingVisibilityFor: doc
        )

        return ScrollView {
            CurioResponsiveDetailInsetLayout {
                VStack(alignment: .leading, spacing: 14) {
                    documentCoverBannerSection(doc: doc, collection: collection, bannerMedia: bannerMedia)

                    ForEach(Array(cardGroups.enumerated()), id: \.offset) { _, group in
                        VStack(alignment: .leading, spacing: 6) {
                            if collection.groupingMode == .sections,
                               let first = group.first,
                               let secTitle = first.configuration.sectionTitle,
                               !secTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                CurioSectionHeader(secTitle, subtitle: first.configuration.sectionDescription, horizontalInset: 16)
                            }

                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(group.enumerated()), id: \.element.id) { idx, field in
                                    detailFieldRow(field: field, doc: doc, collection: collection)
                                    if idx < group.count - 1 {
                                        Divider()
                                            .padding(.leading, 16)
                                    }
                                }
                            }
                            .curioGroupedCard(cornerRadius: CurioConcentricMetrics.cardRadius)
                        }
                    }

                    if collection.containerKind == .collection {
                        CurioMacUnifiedLinkedNotesCard(store: store, document: doc, collection: collection)
                    }

                    // Bottom Short ID Card
                    HStack(spacing: 8) {
                        HStack(spacing: 5) {
                            Text("Short ID")
                                .font(CurioTypography.rowTitleSelected)
                                .foregroundStyle(.primary)
                            CurioInfoTooltipButton(
                                title: "Short ID",
                                message: "Permanent 6-character record identifier used for curio:// deep links, Siri Shortcuts actions, and duplicate-free Spreadsheet Sync.",
                                example: "curio://document?id=\(doc.shortID)"
                            )
                        }

                        Spacer()

                        Button {
                            CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                store.toggleFavorite(docID: doc.id)
                            }
                        } label: {
                            Image(systemName: doc.isFavorite ? "pin.fill" : "pin")
                                .font(CurioTypography.sectionHeader)
                                .foregroundStyle(doc.isFavorite ? Color(hex: "#FF9500") : Color.secondary.opacity(0.75))
                                .curioPinSymbolEffects(isPinned: doc.isFavorite)
                                .frame(width: 24, height: 24)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help(doc.isFavorite ? "Unpin" : "Pin")
                        .accessibilityLabel(doc.isFavorite ? "Unpin" : "Pin")

                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(doc.shortID, forType: .string)
                            CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                copiedShortIDFeedback = true
                            }
                            Task {
                                try? await Task.sleep(for: .seconds(1.5))
                                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                    copiedShortIDFeedback = false
                                }
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Text(copiedShortIDFeedback ? "Copied" : doc.shortID)
                                    .font(CurioTypography.codeSecondary)
                                    .foregroundStyle(copiedShortIDFeedback ? Color(hex: "#10B981") : (isShortIDHovered ? .primary : .secondary))
                                Image(systemName: copiedShortIDFeedback ? "checkmark" : "doc.on.doc")
                                    .font(CurioTypography.captionMetaMedium)
                                    .foregroundStyle(copiedShortIDFeedback ? Color(hex: "#10B981") : (isShortIDHovered ? Color.secondary : Color.secondary.opacity(0.65)))
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(Color.primary.opacity(isShortIDHovered ? 0.06 : 0))
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
                        .animation(CurioMotion.hoverAnimation, value: isShortIDHovered)
                        .onHover { hovering in
                            isShortIDHovered = hovering
                        }
                        .help("Click to copy Short ID")
                        .accessibilityLabel("Short ID \(doc.shortID). Click to copy.")
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                    .curioGroupedCard(cornerRadius: CurioConcentricMetrics.cardRadius)
                    .contextMenu {
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(doc.shortID, forType: .string)
                            store.alertBannerMessage = "Copied Short ID \(doc.shortID)."
                        } label: {
                            Label("Copy Short ID", systemImage: "number")
                        }
                        Button {
                            let urlStr = "curio://document?id=\(doc.shortID)"
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(urlStr, forType: .string)
                            store.alertBannerMessage = "Copied curio:// deep link."
                        } label: {
                            Label("Copy Deep Link", systemImage: "link")
                        }
                        Divider()
                        Button {
                            store.regenerateShortID(docID: doc.id)
                        } label: {
                            Label("Generate New Short ID", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .curioFluidScroll {
            if embedsHeaderBar {
                ZStack {
                    CurioToolbarWindowDragArea()
                    DocumentDetailToolbarSegment(
                        store: store,
                        availableWidth: effectiveHeaderWidth,
                        showLeadingWindowControls: showLeadingWindowControls,
                        leadingWindowControls: leadingWindowControls,
                        galleryBackInfo: galleryBackInfo,
                        leadingPadding: 14,
                        trailingPadding: 14,
                        isSearchFieldFocused: isSearchFieldFocused,
                        externalGlassNamespace: externalGlassNamespace
                    )
                }
                .frame(height: CurioTopBarMetrics.height)
            } else {
                Color.clear
                    .frame(height: CurioTopBarMetrics.height)
                    .allowsHitTesting(false)
            }
        }
        .ignoresSafeArea(.container, edges: .top)
        .onChange(of: doc.id) { _, _ in
            revealedSecrets.removeAll()
            revealedGroupItemSecrets.removeAll()
            isHoveringCoverBanner = false
            isHoveringAddCoverStrip = false
        }
    }

    // MARK: - Notion-Style Optional Document Cover Banner (Opt-In Only; Regular Image Fields Stay Compact)

    @ViewBuilder
    private func documentCoverBannerSection(
        doc: DocumentRecord,
        collection: CollectionSchema,
        bannerMedia: MediaReference?
    ) -> some View {
        let colFields = store.fieldsByCollection[doc.collectionID] ?? []
        let docTitle = doc.primaryTitle(fields: colFields)

        if let bannerMedia {
            ZStack(alignment: .bottomTrailing) {
                GeometryReader { bannerGeo in
                    VaultThumbnailImage(
                        mediaRef: bannerMedia,
                        vault: store.mediaVault,
                        preferOriginal: true,
                        contentMode: .fill
                    )
                    .frame(width: bannerGeo.size.width, height: 168)
                    .clipped()
                }
                .frame(height: 168)
                .clipShape(RoundedRectangle(cornerRadius: CurioConcentricMetrics.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: CurioConcentricMetrics.cardRadius, style: .continuous)
                        .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.08), lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: CurioConcentricMetrics.cardRadius, style: .continuous))
                .onTapGesture(count: 2) {
                    quickLookItem = QuickLookMediaItem(title: "\(docTitle) — Cover", mediaRef: bannerMedia)
                }

                if isHoveringCoverBanner {
                    HStack(spacing: 6) {
                        Button {
                            activeImageDropOrPasteFieldID = DocumentRecord.coverBannerEncryptionContextID
                            showDetailImageImporter = true
                        } label: {
                            Image(systemName: "arrow.up.to.line")
                                .font(CurioTypography.sectionHeader)
                        }
                        .curioPillButton(compact: true)
                        .help("Upload")
                        .accessibilityLabel("Upload Cover")

                        Button {
                            store.webImageSearchRequest = WebImageFieldSearchRequest(
                                docID: doc.id,
                                fieldID: DocumentRecord.coverBannerEncryptionContextID
                            )
                        } label: {
                            Image(systemName: "magnifyingglass")
                                .font(CurioTypography.sectionHeader)
                        }
                        .curioPillButton(compact: true)
                        .help("Search")
                        .accessibilityLabel("Search Cover")

                        if doc.coverBanner != nil {
                            Button {
                                store.setDocumentCoverBanner(nil, for: doc.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(CurioTypography.sectionHeader)
                            }
                            .curioPillButton(compact: true)
                            .help("Remove")
                            .accessibilityLabel("Remove Cover")
                        }
                    }
                    .padding(10)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .bottomTrailing)))
                }
            }
            .animation(CurioMotion.hoverAnimation, value: isHoveringCoverBanner)
            .onHover { hovering in
                isHoveringCoverBanner = hovering
            }
            .contextMenu {
                Button {
                    activeImageDropOrPasteFieldID = DocumentRecord.coverBannerEncryptionContextID
                    showDetailImageImporter = true
                } label: {
                    Label("Upload…", systemImage: "arrow.up.to.line")
                }

                Button {
                    pasteImageFromClipboard(into: doc.id, fieldID: DocumentRecord.coverBannerEncryptionContextID)
                } label: {
                    Label("Paste Cover Image", systemImage: "doc.on.clipboard")
                }

                Button {
                    store.webImageSearchRequest = WebImageFieldSearchRequest(
                        docID: doc.id,
                        fieldID: DocumentRecord.coverBannerEncryptionContextID
                    )
                } label: {
                    Label("Search…", systemImage: "magnifyingglass")
                }

                Divider()

                Button {
                    quickLookItem = QuickLookMediaItem(title: "\(docTitle) — Cover", mediaRef: bannerMedia)
                } label: {
                    Label("Quick Look Cover", systemImage: "eye")
                }

                if doc.coverBanner != nil {
                    Divider()
                    Button(role: .destructive) {
                        store.setDocumentCoverBanner(nil, for: doc.id)
                    } label: {
                        Label("Remove Cover", systemImage: "trash")
                    }
                }
            }
        }
    }

    // MARK: - Individual Read-Mode Field Presentation Inside Grouped Card + Rich Context Menus

    @ViewBuilder
    private func detailFieldRow(field: FieldDefinition, doc: DocumentRecord, collection: CollectionSchema) -> some View {
        let formattedValue = store.displayString(for: field, on: doc)

        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text(field.name)
                    .font(CurioTypography.secondaryMeta)
                    .foregroundStyle(.secondary)

                if let tooltip = detailFieldTooltipInfo(for: field) {
                    CurioInfoTooltipButton(
                        title: tooltip.title,
                        message: tooltip.message,
                        example: tooltip.example
                    )
                }
            }

            fieldValueBody(field: field, doc: doc, collection: collection)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .contextMenu {
            if field.kind == .image {
                imageFieldContextMenuItems(field: field, doc: doc, collection: collection)
            } else {
                detailFieldContextMenuItems(field: field, doc: doc, formattedValue: formattedValue)
            }
        }
    }

    @ViewBuilder
    private func detailFieldContextMenuItems(
        field: FieldDefinition,
        doc: DocumentRecord,
        formattedValue: String
    ) -> some View {
        if field.kind == .secret {
            if let revealed = revealedSecrets[field.id] {
                Button {
                    ConcealedClipboard.copySecret(revealed)
                    store.alertBannerMessage = "Copied secret (concealed & clears in 30s)."
                } label: {
                    Label("Copy Value", systemImage: "doc.on.doc")
                }
            }
        } else if field.kind == .group && field.configuration.groupItemKind == .secret {
            EmptyView()
        } else if !formattedValue.isEmpty {
            let rawBarcodePayload = doc.values[field.id]?.stringValue ?? formattedValue
            let isSensitiveBarcode = field.kind == .barcode
                && CurioBarcodeClipboardHelper.containsSensitiveBarcodeCredentials(rawBarcodePayload)

            Button {
                if field.kind == .barcode {
                    CurioBarcodeClipboardHelper.copyText(rawBarcodePayload, forceSensitive: isSensitiveBarcode)
                    store.alertBannerMessage = isSensitiveBarcode
                        ? "Copied \(field.name) (concealed & clears in 45s)."
                        : "Copied \(field.name)."
                } else {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(formattedValue, forType: .string)
                    store.alertBannerMessage = "Copied \(field.name)."
                }
            } label: {
                Label("Copy Value", systemImage: "doc.on.doc")
            }

            Button {
                let valueToCopy = field.kind == .barcode ? rawBarcodePayload : formattedValue
                let pair = "\(field.name): \(valueToCopy)"
                if field.kind == .barcode {
                    CurioBarcodeClipboardHelper.copyText(pair, forceSensitive: isSensitiveBarcode)
                    store.alertBannerMessage = isSensitiveBarcode
                        ? "Copied \(field.name) & value (concealed & clears in 45s)."
                        : "Copied \(field.name) & value."
                } else {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(pair, forType: .string)
                    store.alertBannerMessage = "Copied \(field.name) & value."
                }
            } label: {
                Label("Copy Field Name & Value", systemImage: "list.clipboard")
            }
        }

        if field.kind == .url {
            let raw = (doc.values[field.id]?.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if let url = FieldValue.safeClickableURL(from: raw) {
                Button {
                    NSWorkspace.shared.open(url)
                } label: {
                    Label("Open URL", systemImage: "safari")
                }
            }
        }

        if field.kind == .address {
            let addr = AddressFieldValue.from(doc.values[field.id])
            if let mapsURL = addr.appleMapsURL {
                Button {
                    NSWorkspace.shared.open(mapsURL)
                } label: {
                    Label("Open in Apple Maps", systemImage: "map")
                }
            }
            if let dirURL = addr.appleMapsDirectionsURL {
                Button {
                    NSWorkspace.shared.open(dirURL)
                } label: {
                    Label("Get Directions", systemImage: "arrow.triangle.turn.up.right.diamond")
                }
            }
        }

        if field.kind == .documentReference || field.kind == .documents || field.kind == .inverseRelationship {
            let linked = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: store.formulaContext)
            if linked.count == 1, let target = linked.first {
                let tFields = store.fieldsByCollection[target.collectionID] ?? []
                Button {
                    store.navigateToDocument(id: target.id)
                } label: {
                    Label("Jump to \(target.primaryTitle(fields: tFields))", systemImage: "arrow.right.circle")
                }
            } else if linked.count > 1 {
                Menu("Jump to Linked Document") {
                    ForEach(linked) { target in
                        let tFields = store.fieldsByCollection[target.collectionID] ?? []
                        Button(target.primaryTitle(fields: tFields)) {
                            store.navigateToDocument(id: target.id)
                        }
                    }
                }
            }
        }

        Divider()

        Button {
            store.beginInlineDocumentEditing(for: doc.id)
        } label: {
            Label("Edit Document", systemImage: "pencil")
        }
    }

    @ViewBuilder
    private func imageFieldContextMenuItems(
        field: FieldDefinition,
        doc: DocumentRecord,
        collection: CollectionSchema
    ) -> some View {
        let rawVal = doc.values[field.id] ?? .empty
        let mediaRef: MediaReference? = {
            if case .media(let ref) = rawVal { return ref }
            return nil
        }()
        let pendingRemoteURL: URL? = {
            if case .text(let s) = rawVal { return FieldValue.normalizedRemoteImageURL(from: s) }
            return nil
        }()

        if let mediaRef {
            Button {
                if let img = CurioDocumentShareHelper.loadNSImage(for: mediaRef, vault: store.mediaVault) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.writeObjects([img])
                    store.alertBannerMessage = "Copied image to clipboard."
                }
            } label: {
                Label("Copy Image", systemImage: "doc.on.doc")
            }
        } else if let pendingRemoteURL {
            Button {
                store.requestLoadSingleRemoteImage(docID: doc.id, fieldID: field.id)
            } label: {
                Label("Load Image", systemImage: "arrow.down.circle")
            }

            Button {
                NSWorkspace.shared.open(pendingRemoteURL)
            } label: {
                Label("Open Image Link", systemImage: "safari")
            }

            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(pendingRemoteURL.absoluteString, forType: .string)
                store.alertBannerMessage = "Copied image link."
            } label: {
                Label("Copy Image Link", systemImage: "link")
            }
        }

        if store.isCollectionUnlocked(collection) {
            Button {
                pasteImageFromClipboard(into: doc.id, fieldID: field.id)
            } label: {
                Label("Paste Image", systemImage: "doc.on.clipboard")
            }

            Button {
                activeImageDropOrPasteFieldID = field.id
                showDetailImageImporter = true
            } label: {
                Label("Upload…", systemImage: "arrow.up.to.line")
            }
        }

        if let mediaRef {
            Button {
                if let img = CurioDocumentShareHelper.loadNSImage(for: mediaRef, vault: store.mediaVault) {
                    CurioSharingPresenter.present(items: [img])
                }
            } label: {
                Label("Share…", systemImage: "square.and.arrow.up")
            }
        }

        if field.configuration.allowWebImageSearch && store.isCollectionUnlocked(collection) {
            Menu {
                ForEach(WebImageSearchScope.allCases) { scope in
                    Button {
                        triggerWebImageDiscovery(for: field, on: doc, scope: scope)
                    } label: {
                        Label(scope.pickerLabel, systemImage: scope.symbolName)
                    }
                }
            } label: {
                Label("Search…", systemImage: "magnifyingglass")
            }
        }

        if let mediaRef {
            Divider()

            Button {
                quickLookItem = QuickLookMediaItem(title: field.name, mediaRef: mediaRef)
            } label: {
                Label("Quick Look / View Full Image", systemImage: "eye")
            }

            Button {
                saveMediaReferenceToDisk(mediaRef)
            } label: {
                Label("Save Image…", systemImage: "square.and.arrow.down")
            }

            Divider()

            Button(role: .destructive) {
                store.updateDocumentValue(docID: doc.id, fieldID: field.id, value: .empty)
            } label: {
                Label("Remove Image", systemImage: "trash")
            }
        } else if pendingRemoteURL != nil {
            Divider()

            Button(role: .destructive) {
                store.updateDocumentValue(docID: doc.id, fieldID: field.id, value: .empty)
            } label: {
                Label("Remove Image Link", systemImage: "trash")
            }
        }
    }

    private func triggerWebImageDiscovery(
        for field: FieldDefinition,
        on doc: DocumentRecord,
        scope: WebImageSearchScope? = nil
    ) {
        store.webImageSearchRequest = WebImageFieldSearchRequest(
            docID: doc.id,
            fieldID: field.id,
            initialQuery: "",
            initialScope: scope
        )
    }

    private func pasteImageFromClipboard(into docID: UUID, fieldID: UUID) {
        let pb = NSPasteboard.general
        if let pngData = pb.data(forType: .png) {
            store.attachImageData(pngData, filename: "pasted-image.png", to: docID, fieldID: fieldID)
            store.alertBannerMessage = "Pasted image from clipboard."
            return
        }
        if let tiffData = pb.data(forType: .tiff),
           let rep = NSBitmapImageRep(data: tiffData),
           let pngData = rep.representation(using: .png, properties: [:]) {
            store.attachImageData(pngData, filename: "pasted-image.png", to: docID, fieldID: fieldID)
            store.alertBannerMessage = "Pasted image from clipboard."
            return
        }
        if let imgs = pb.readObjects(forClasses: [NSImage.self], options: nil) as? [NSImage],
           let first = imgs.first,
           let tiff = first.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff),
           let pngData = rep.representation(using: .png, properties: [:]) {
            store.attachImageData(pngData, filename: "pasted-image.png", to: docID, fieldID: fieldID)
            store.alertBannerMessage = "Pasted image from clipboard."
            return
        }
        if let pastedString = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           FieldValue.hasPendingImageSource(pastedString) {
            if FieldValue.decodeInlineDataImageURI(pastedString) == nil,
               CurioPrivacyPolicy.shared.isOfflineModeEnabled,
               let remoteURL = FieldValue.normalizedRemoteImageURL(from: pastedString),
               fieldID != DocumentRecord.coverBannerEncryptionContextID {
                store.updateDocumentValue(docID: docID, fieldID: fieldID, value: .text(remoteURL.absoluteString))
                if let colID = store.documentsByID[docID]?.collectionID {
                    store.promptOrHydrateImportedImagesIfNeeded(in: colID)
                }
                return
            }
            Task { @MainActor in
                do {
                    _ = try await store.coreStore.attachImageFromURLOrDataURI(pastedString, to: docID, fieldID: fieldID)
                    store.alertBannerMessage = "Downloaded and attached image from link."
                } catch {
                    store.alertBannerMessage = error.localizedDescription
                }
            }
            return
        }
        store.alertBannerMessage = "Clipboard does not contain an image or HTTPS image URL."
    }

    private func saveMediaReferenceToDisk(_ mediaRef: MediaReference) {
        let isLockedDomain: Bool = {
            guard let doc = store.primarySelectedDocument,
                  let col = store.collections.first(where: { $0.id == doc.collectionID }) else {
                return false
            }
            return col.isLocked
        }()
        let decKey = isLockedDomain ? store.vaultKeyManager.unlockedSymmetricKey : nil
        guard let rawBytes = try? store.mediaVault.loadImageData(
            for: mediaRef,
            preferOriginal: true,
            isLockedDomain: isLockedDomain,
            decryptionKey: decKey
        ), !rawBytes.isEmpty else {
            return
        }

        let ext = mediaRef.fileExtension.trimmingCharacters(in: CharacterSet(charactersIn: ". ")).lowercased()
        let resolvedExt = ext.isEmpty ? "png" : ext
        let defaultName: String = {
            let base = mediaRef.originalFilename.trimmingCharacters(in: .whitespacesAndNewlines)
            if base.isEmpty { return "Image.\(resolvedExt)" }
            if (base as NSString).pathExtension.isEmpty { return "\(base).\(resolvedExt)" }
            return base
        }()
        let matchedType = UTType(filenameExtension: resolvedExt) ?? .image

        let panel = NSSavePanel()
        panel.nameFieldStringValue = defaultName
        panel.allowedContentTypes = [matchedType]
        if panel.runModal() == .OK, let dest = panel.url {
            do {
                try rawBytes.write(to: dest, options: .atomic)
                store.showUndoDeleteBanner = false
                store.alertBannerMessage = "Saved image to \(dest.lastPathComponent)."
            } catch {
                store.showUndoDeleteBanner = false
                store.alertBannerMessage = error.localizedDescription
            }
        }
    }

    private func detailFieldTooltipInfo(for field: FieldDefinition) -> (title: String, message: String, example: String?)? {
        switch field.kind {
        case .formula:
            let expr = field.configuration.formulaExpression?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return (
                title: "\(field.name) — Formula",
                message: "Computed automatically from this document and any linked relationships.",
                example: expr.isEmpty ? field.kind.tooltipExample : expr
            )
        case .summary:
            let fn = field.configuration.rollupFunction ?? .count
            let colFields = store.fieldsByCollection[field.collectionID] ?? []
            let linkName = colFields.first(where: { $0.id == field.configuration.rollupLinkFieldID })?.name ?? "Linked Documents"
            let targetProp = field.configuration.rollupTargetFieldName ?? ""
            let detail = fn == .count
                ? "Counts linked documents in \"\(linkName)\"."
                : "Computes \(fn.displayName) of \"\(targetProp.isEmpty ? "field" : targetProp)\" across linked documents in \"\(linkName)\"."
            return (
                title: "\(field.name) — Summary Rollup",
                message: detail,
                example: fn == .count ? "COUNT(\(linkName))" : "\(fn.displayName.uppercased())(\(linkName) → \(targetProp))"
            )
        case .inverseRelationship:
            let srcCol = store.collections.first(where: { $0.id == field.configuration.inverseSourceCollectionID })
            let srcFields = srcCol.flatMap { store.fieldsByCollection[$0.id] } ?? []
            let srcField = srcFields.first(where: { $0.id == field.configuration.inverseSourceFieldID })
            let msg: String = {
                if let srcCol, let srcField {
                    return "Automatically lists every document in \"\(srcCol.name)\" whose \"\(srcField.name)\" field links here."
                }
                return field.kind.tooltipExplanation
            }()
            return (
                title: "\(field.name) — Inverse Relationship",
                message: msg,
                example: srcCol != nil && srcField != nil ? "\(srcCol!.name).\(srcField!.name) → This Document" : nil
            )
        case .group:
            let itemKind = field.configuration.groupItemKind ?? .text
            let modeDesc = field.configuration.groupRepeatMode == .fixedCount
                ? "Fixed \(field.configuration.groupFixedCount)-item group of \(itemKind.displayName) values."
                : "Dynamic repeating group of \(itemKind.displayName) values."
            return (
                title: "\(field.name) — Group",
                message: modeDesc,
                example: "COUNT_ITEMS({\(field.name)})\nITEM_AT({\(field.name)}, 1)"
            )
        default:
            return nil
        }
    }

    @ViewBuilder
    private func fieldValueBody(field: FieldDefinition, doc: DocumentRecord, collection: CollectionSchema) -> some View {
        let rawVal = doc.values[field.id] ?? .empty

        switch field.kind {
        case .image:
            let _ = store.privacyRefreshRevision
            VStack(alignment: .leading, spacing: 8) {
                if case .media(let mediaRef) = rawVal {
                    VaultFittedImagePreview(
                        mediaRef: mediaRef,
                        vault: store.mediaVault,
                        preferOriginal: true,
                        maxWidth: 96,
                        maxHeight: 88,
                        cornerRadius: 9
                    )
                        .padding(.top, 2)
                        .help("Double-click to view full size")
                        .onTapGesture(count: 2) {
                            quickLookItem = QuickLookMediaItem(title: field.name, mediaRef: mediaRef)
                        }
                } else if case .text(let rawSource) = rawVal,
                          let remoteURL = FieldValue.normalizedRemoteImageURL(from: rawSource) {
                    CurioPendingRemoteImageStatusCard(
                        remoteURL: remoteURL,
                        isHydrating: store.coreStore.isHydratingRemoteImages(in: doc.collectionID),
                        isOfflineMode: CurioPrivacyPolicy.shared.isOfflineModeEnabled,
                        failureMessage: store.coreStore.remoteImageFailureMessage(for: rawSource),
                        accentHex: collection.accentHex,
                        onLoadOrRetry: {
                            store.requestLoadSingleRemoteImage(docID: doc.id, fieldID: field.id)
                        },
                        onSearchReplacement: field.configuration.allowWebImageSearch ? {
                            triggerWebImageDiscovery(for: field, on: doc)
                        } : nil
                    )
                    .padding(.top, 2)
                } else {
                    HStack(spacing: 10) {
                        Text("—")
                            .font(CurioTypography.fieldValueMedium)
                            .foregroundStyle(.tertiary)

                        if field.configuration.allowWebImageSearch {
                            Button {
                                triggerWebImageDiscovery(for: field, on: doc)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "magnifyingglass")
                                        .font(CurioTypography.badge)
                                    Text("Search")
                                        .font(CurioTypography.secondaryMetaMedium)
                                }
                            }
                            .curioPillButton(compact: true)
                            .help("Search")
                        }
                    }
                }
            }

        case .attachment:
            let _ = store.privacyRefreshRevision
            if case .media(let mediaRef) = rawVal {
                MacAttachmentInspectorCardView(
                    store: store,
                    title: field.name,
                    mediaRef: mediaRef,
                    accentHex: collection.accentHex,
                    isLockedCollection: collection.isLocked
                )
                .padding(.top, 2)
            } else {
                Text("—")
                    .font(CurioTypography.fieldValueMedium)
                    .foregroundStyle(.tertiary)
            }

        case .checkbox:
            let checked: Bool = {
                if case .boolean(let b) = rawVal { return b }
                return false
            }()
            Button {
                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                    store.updateDocumentValue(docID: doc.id, fieldID: field.id, value: .boolean(!checked))
                }
            } label: {
                HStack(spacing: 6) {
                    CurioAnimatedCheckboxGlyph(
                        isChecked: checked,
                        font: CurioTypography.fieldValueMedium,
                        checkedColor: .accentColor,
                        uncheckedColor: .secondary,
                        playsSensoryFeedback: true
                    )
                    Text(checked ? "Yes" : "No")
                        .font(CurioTypography.cardTitle)
                        .foregroundStyle(.primary)
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(field.name)
            .accessibilityValue(checked ? "Checked" : "Unchecked")
            .accessibilityAddTraits(.isButton)

        case .rating:
            let stars: Int = {
                if case .integer(let i) = rawVal { return max(0, min(5, Int(i))) }
                if case .decimal(let d) = rawVal { return max(0, min(5, Int(d.rounded()))) }
                return 0
            }()
            HStack(spacing: 4) {
                ForEach(1...5, id: \.self) { index in
                    Button {
                        let next = (stars == index) ? 0 : index
                        store.updateDocumentValue(docID: doc.id, fieldID: field.id, value: next == 0 ? .empty : .integer(Int64(next)))
                    } label: {
                        Image(systemName: index <= stars ? "star.fill" : "star")
                            .font(CurioTypography.fieldValue)
                            .foregroundStyle(index <= stars ? Color.orange : Color.secondary.opacity(0.35))
                    }
                    .buttonStyle(.plain)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(field.name)
            .accessibilityValue("\(stars) of 5 stars")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    let next = min(5, stars + 1)
                    store.updateDocumentValue(docID: doc.id, fieldID: field.id, value: .integer(Int64(next)))
                case .decrement:
                    let next = max(0, stars - 1)
                    store.updateDocumentValue(docID: doc.id, fieldID: field.id, value: next == 0 ? .empty : .integer(Int64(next)))
                @unknown default:
                    break
                }
            }

        case .select:
            let selected = rawVal.stringValue
            if selected.isEmpty {
                Text("—")
                    .font(CurioTypography.fieldValueMedium)
                    .foregroundStyle(.tertiary)
            } else {
                let optColor = store.resolvedOptions(for: field).first(where: { $0.name == selected })?.colorHex
                HStack(spacing: 7) {
                    if let optColor {
                        Circle()
                            .fill(Color(hex: optColor))
                            .frame(width: 8, height: 8)
                    }
                    Text(selected)
                        .font(CurioTypography.cardTitle)
                        .foregroundStyle(.primary)
                }
            }

        case .multiSelect:
            let tags: [String] = {
                if case .multiSelect(let arr) = rawVal { return arr }
                return []
            }()
            if tags.isEmpty {
                Text("—")
                    .font(CurioTypography.fieldValueMedium)
                    .foregroundStyle(.tertiary)
            } else {
                let opts = store.resolvedOptions(for: field)
                CurioWrappingFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(tags, id: \.self) { tag in
                        let hex = opts.first(where: { $0.name == tag })?.colorHex ?? "#007AFF"
                        HStack(spacing: 5) {
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 6, height: 6)
                            Text(tag)
                                .font(CurioTypography.sectionHeader)
                                .foregroundStyle(Color.curioAccessibleForeground(hex: hex, colorScheme: colorScheme))
                                .lineLimit(2)
                                .truncationMode(.tail)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3.5)
                        .background(Color(hex: hex).opacity(0.12), in: Capsule())
                    }
                }
            }

        case .color:
            let hex = rawVal.stringValue
            if hex.isEmpty {
                Text("—")
                    .font(CurioTypography.fieldValueMedium)
                    .foregroundStyle(.tertiary)
            } else {
                HStack(spacing: 8) {
                    Circle()
                        .fill(Color(hex: hex))
                        .frame(width: 16, height: 16)
                        .overlay(Circle().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75))
                    Text(hex.uppercased())
                        .font(CurioTypography.codeFieldValue)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(field.name)
                .accessibilityValue(Color.curioAccessibleColorDescription(hex: hex))
            }

        case .url:
            let s = rawVal.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if let url = FieldValue.safeClickableURL(from: s) {
                Link(destination: url) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(s)
                            .font(CurioTypography.cardTitle)
                            .lineLimit(2)
                            .truncationMode(.middle)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Image(systemName: "arrow.up.right")
                            .font(CurioTypography.badge)
                    }
                    .foregroundStyle(Color.accentColor)
                }
            } else if !s.isEmpty {
                Text(s)
                    .font(CurioTypography.cardTitle)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("—").font(CurioTypography.fieldValueMedium).foregroundStyle(.tertiary)
            }

        case .email:
            let s = rawVal.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if let url = URL(string: "mailto:\(s)"), !s.isEmpty {
                Link(destination: url) {
                    Text(s)
                        .font(CurioTypography.cardTitle)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(Color.accentColor)
                }
            } else {
                Text("—").font(CurioTypography.fieldValueMedium).foregroundStyle(.tertiary)
            }

        case .secret:
            if case .secret(let env) = rawVal {
                CurioAnimatedSecretValueRow(
                    revealedText: revealedSecrets[field.id],
                    fieldName: field.name,
                    plainFont: CurioTypography.codeFieldValue,
                    redactedFont: CurioTypography.cardTitle,
                    iconFont: CurioTypography.sectionHeader,
                    usesCompactPillControls: true,
                    expandsSpacerBetweenValueAndControls: true,
                    onToggleReveal: {
                        withAnimation(CurioSymbolMicroMotion.revealSpring) {
                            toggleRevealSecret(field: field, doc: doc, envelope: env)
                        }
                    },
                    onCopyPlaintext: { clear in
                        ConcealedClipboard.copySecret(clear)
                        store.alertBannerMessage = "Copied password (concealed & clears in 30s)."
                    }
                )
            } else {
                Text("—")
                    .font(CurioTypography.fieldValueMedium)
                    .foregroundStyle(.tertiary)
            }

        case .documentReference, .documents, .inverseRelationship:
            let linkedDocs = FormulaAndSummaryEngine.resolveLinkedDocuments(
                for: field,
                on: doc,
                in: store.formulaContext
            )
            if linkedDocs.isEmpty {
                Text("—")
                    .font(CurioTypography.fieldValueMedium)
                    .foregroundStyle(.tertiary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(linkedDocs) { targetDoc in
                        let targetFields = store.fieldsByCollection[targetDoc.collectionID] ?? []
                        let targetCol = store.collections.first(where: { $0.id == targetDoc.collectionID })
                        Button {
                            CurioFocusHelper.resignActiveTextInput()
                            store.navigateToDocument(id: targetDoc.id)
                        } label: {
                            HStack(spacing: 7) {
                                if let targetCol {
                                    Image(systemName: targetCol.iconName)
                                        .font(CurioTypography.sectionHeader)
                                        .foregroundStyle(Color.accentColor)
                                }
                                Text(targetDoc.primaryTitle(fields: targetFields))
                                    .font(CurioTypography.rowTitleSemibold)
                                    .foregroundStyle(Color.accentColor)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .layoutPriority(1)
                                if let targetCol, targetCol.id != collection.id {
                                    Text(targetCol.name)
                                        .font(CurioTypography.captionMetaMedium)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background(Color.primary.opacity(0.06), in: Capsule())
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.forward")
                                    .font(CurioTypography.badge)
                                    .imageScale(.small)
                                    .foregroundStyle(Color.accentColor.opacity(0.8))
                                    .fixedSize()
                            }
                            .allowsHitTesting(false)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6.5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(Color.accentColor.opacity(0.075))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(Color.accentColor.opacity(0.16), lineWidth: 0.75)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }
                        .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
                        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .help("Open \(targetDoc.primaryTitle(fields: targetFields))")
                    }
                }
            }

        case .group:
            groupFieldValueBody(field: field, doc: doc, collection: collection)

        case .codeBlock:
            let rawCode = doc.values[field.id]?.stringValue ?? ""
            if rawCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("—")
                    .font(CurioTypography.fieldValueMedium)
                    .foregroundStyle(.tertiary)
            } else {
                CurioCodeBlockCardView(
                    rawValue: rawCode,
                    configuredLanguage: field.configuration.codeLanguage,
                    showLineNumbers: field.configuration.showCodeLineNumbers
                )
                .padding(.top, 2)
            }

        case .barcode:
            let rawBarcode = doc.values[field.id]?.stringValue ?? ""
            if rawBarcode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                CurioEmptyBarcodeGenerateButton {
                    store.openBarcodeGeneratorForDocumentField(doc: doc, field: field)
                }
                .padding(.top, 2)
            } else {
                CurioDocumentBarcodeFieldCard(
                    payload: rawBarcode,
                    symbology: field.configuration.barcodeSymbology,
                    displaySize: field.configuration.barcodeDisplaySize,
                    onOpenInStudio: {
                        store.openBarcodeStudioFromDocumentField(doc: doc, field: field, payload: rawBarcode)
                    }
                )
                .padding(.top, 2)
            }

        case .address:
            let addr = AddressFieldValue.from(rawVal)
            if addr.isEmpty {
                Text("—")
                    .font(CurioTypography.fieldValueMedium)
                    .foregroundStyle(.tertiary)
            } else {
                CurioDocumentAddressMapCardView(
                    addressValue: addr,
                    fieldDefaultMapDisplay: field.configuration.documentMapDisplay,
                    accentHex: collection.accentHex,
                    onUpdateAddressValue: { updatedAddr in
                        store.updateDocumentValue(
                            docID: doc.id,
                            fieldID: field.id,
                            value: updatedAddr.isEmpty ? .empty : .address(updatedAddr)
                        )
                    }
                )
                .padding(.top, 2)
            }

        case .multilineText:
            CurioMacDocumentLongTextValueView(store: store, doc: doc, field: field, collection: collection, rawVal: rawVal)

        default:
            let formatted = store.displayString(for: field, on: doc)
            if formatted.isEmpty {
                Text("—")
                    .font(CurioTypography.fieldValueMedium)
                    .foregroundStyle(.tertiary)
            } else {
                Text(formatted)
                    .font(CurioTypography.cardTitle)
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func toggleRevealSecret(field: FieldDefinition, doc: DocumentRecord, envelope: EncryptedSecretEnvelope) {
        if revealedSecrets[field.id] != nil {
            revealedSecrets.removeValue(forKey: field.id)
            return
        }
        Task {
            let authed = (try? await BiometricGate.authenticate(reason: "Reveal \"\(field.name)\"")) ?? false
            guard authed else { return }
            if let plaintext = try? store.cipher.decrypt(
                envelope: envelope,
                collectionID: doc.collectionID,
                fieldID: field.id,
                docID: doc.id
            ) {
                revealedSecrets[field.id] = plaintext
            }
        }
    }

    @ViewBuilder
    private func groupFieldValueBody(
        field: FieldDefinition,
        doc: DocumentRecord,
        collection: CollectionSchema
    ) -> some View {
        let rawItems = field.normalizedGroupItems(from: doc.values[field.id])
        let itemField = field.syntheticGroupItemField()
        let indexedVisible: [(slotIndex: Int, displayNumber: Int, value: FieldValue)] = {
            if field.configuration.groupRepeatMode == .fixedCount {
                guard rawItems.contains(where: { !$0.isEmpty }) else { return [] }
                return rawItems.enumerated().map { ($0.offset, $0.offset + 1, $0.element) }
            } else {
                var out: [(Int, Int, FieldValue)] = []
                var num = 1
                for (offset, val) in rawItems.enumerated() where !val.isEmpty {
                    out.append((offset, num, val))
                    num += 1
                }
                return out
            }
        }()

        if indexedVisible.isEmpty {
            Text("—")
                .font(CurioTypography.fieldValueMedium)
                .foregroundStyle(.tertiary)
        } else {
            VStack(alignment: .leading, spacing: 7) {
                ForEach(indexedVisible, id: \.slotIndex) { entry in
                    HStack(alignment: .center, spacing: 8) {
                        Text("#\(entry.displayNumber)")
                            .font(CurioTypography.codeCaption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.primary.opacity(0.055), in: Capsule())

                        groupSingleItemReadView(
                            field: field,
                            itemField: itemField,
                            slotIndex: entry.slotIndex,
                            value: entry.value,
                            doc: doc,
                            collection: collection
                        )
                    }
                }
            }
            .padding(.top, 2)
        }
    }

    @ViewBuilder
    private func groupSingleItemReadView(
        field: FieldDefinition,
        itemField: FieldDefinition,
        slotIndex: Int,
        value: FieldValue,
        doc: DocumentRecord,
        collection: CollectionSchema
    ) -> some View {
        if value.isEmpty {
            Text("—")
                .font(CurioTypography.rowTitleSelected)
                .foregroundStyle(.tertiary)
        } else {
            switch itemField.kind {
            case .image:
                let _ = store.privacyRefreshRevision
                if case .media(let mediaRef) = value {
                    VaultFittedImagePreview(
                        mediaRef: mediaRef,
                        vault: store.mediaVault,
                        preferOriginal: true,
                        maxWidth: 60,
                        maxHeight: 48,
                        cornerRadius: 7
                    )
                        .onTapGesture(count: 2) {
                            quickLookItem = QuickLookMediaItem(title: "\(field.name) #\(slotIndex + 1)", mediaRef: mediaRef)
                        }
                } else if case .text(let rawSource) = value,
                          let remoteURL = FieldValue.normalizedRemoteImageURL(from: rawSource) {
                    CurioPendingRemoteImageStatusCard(
                        remoteURL: remoteURL,
                        isHydrating: store.coreStore.isHydratingRemoteImages(in: doc.collectionID),
                        isOfflineMode: CurioPrivacyPolicy.shared.isOfflineModeEnabled,
                        failureMessage: store.coreStore.remoteImageFailureMessage(for: rawSource),
                        accentHex: collection.accentHex,
                        compact: true,
                        onLoadOrRetry: {
                            store.requestLoadSingleRemoteImage(docID: doc.id, fieldID: field.id, groupSlotIndex: slotIndex)
                        }
                    )
                } else {
                    Text("—").font(CurioTypography.rowTitleSelected).foregroundStyle(.tertiary)
                }

            case .attachment:
                let _ = store.privacyRefreshRevision
                if case .media(let mediaRef) = value {
                    MacAttachmentInspectorCardView(
                        store: store,
                        title: "\(field.name) #\(slotIndex + 1)",
                        mediaRef: mediaRef,
                        accentHex: collection.accentHex,
                        isLockedCollection: collection.isLocked,
                        compact: true
                    )
                } else {
                    Text("—").font(CurioTypography.rowTitleSelected).foregroundStyle(.tertiary)
                }

            case .url:
                let s = value.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                if let url = FieldValue.safeClickableURL(from: s) {
                    Link(destination: url) {
                        HStack(spacing: 4) {
                            Text(s)
                                .font(CurioTypography.rowTitleSemibold)
                                .lineLimit(1)
                            Image(systemName: "arrow.up.right")
                                .font(CurioTypography.badge)
                                .imageScale(.small)
                        }
                        .foregroundStyle(Color.accentColor)
                    }
                } else {
                    Text(s).font(CurioTypography.rowTitleSemibold)
                }

            case .email:
                let s = value.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                if let url = URL(string: "mailto:\(s)"), !s.isEmpty {
                    Link(s, destination: url)
                        .font(CurioTypography.rowTitleSemibold)
                        .foregroundStyle(Color.accentColor)
                } else {
                    Text(s).font(CurioTypography.rowTitleSemibold)
                }

            case .phone:
                let s = value.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                let digits = s.replacingOccurrences(of: "[^0-9+]", with: "", options: .regularExpression)
                if let url = URL(string: "tel:\(digits)"), !digits.isEmpty {
                    Link(s, destination: url)
                        .font(CurioTypography.rowTitleSemibold)
                        .foregroundStyle(Color.accentColor)
                } else {
                    Text(s).font(CurioTypography.rowTitleSemibold)
                }

            case .documentReference:
                if case .documentRef(let targetID) = value,
                   let targetDoc = store.documentsByID[targetID] {
                    let targetFields = store.fieldsByCollection[targetDoc.collectionID] ?? []
                    let targetCol = store.collections.first(where: { $0.id == targetDoc.collectionID })
                    Button {
                        CurioFocusHelper.resignActiveTextInput()
                        store.navigateToDocument(id: targetDoc.id)
                    } label: {
                        HStack(spacing: 6) {
                            Text(targetDoc.primaryTitle(fields: targetFields))
                                .font(CurioTypography.rowTitleSemibold)
                                .foregroundStyle(Color.accentColor)
                                .lineLimit(1)
                            if let targetCol, targetCol.id != collection.id {
                                Text(targetCol.name)
                                    .font(CurioTypography.captionMetaMedium)
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(Color.primary.opacity(0.06), in: Capsule())
                            }
                            Image(systemName: "chevron.forward")
                                .font(CurioTypography.badge)
                                .imageScale(.small)
                                .foregroundStyle(Color.accentColor.opacity(0.8))
                        }
                        .allowsHitTesting(false)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.accentColor.opacity(0.075))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(Color.accentColor.opacity(0.16), lineWidth: 0.75)
                        )
                        .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
                    .contentShape(Capsule(style: .continuous))
                } else {
                    Text("—").font(CurioTypography.rowTitleSelected).foregroundStyle(.tertiary)
                }

            case .secret:
                if case .secret(let env) = value {
                    let secretKey = "\(field.id.uuidString):\(slotIndex)"
                    CurioAnimatedSecretValueRow(
                        revealedText: revealedGroupItemSecrets[secretKey],
                        fieldName: field.name,
                        plainFont: CurioTypography.codeValue.weight(.semibold),
                        redactedFont: CurioTypography.rowTitleSemibold,
                        iconFont: CurioTypography.sectionHeader,
                        usesCompactPillControls: true,
                        expandsSpacerBetweenValueAndControls: true,
                        onToggleReveal: {
                            withAnimation(CurioSymbolMicroMotion.revealSpring) {
                                toggleRevealGroupSecret(key: secretKey, field: field, doc: doc, envelope: env)
                            }
                        },
                        onCopyPlaintext: { clear in
                            ConcealedClipboard.copySecret(clear)
                            store.alertBannerMessage = "Copied password (concealed & clears in 30s)."
                        }
                    )
                } else {
                    Text("—").font(CurioTypography.rowTitleSelected).foregroundStyle(.tertiary)
                }

            case .select:
                let selected = value.stringValue
                let optColor = store.resolvedOptions(for: field).first(where: { $0.name == selected })?.colorHex
                HStack(spacing: 6) {
                    if let optColor {
                        Circle()
                            .fill(Color(hex: optColor))
                            .frame(width: 7.5, height: 7.5)
                    }
                    Text(selected)
                        .font(CurioTypography.rowTitleSemibold)
                }

            case .multiSelect:
                let tags: [String] = {
                    if case .multiSelect(let arr) = value { return arr }
                    return []
                }()
                let opts = store.resolvedOptions(for: field)
                CurioWrappingFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    ForEach(tags, id: \.self) { tag in
                        let hex = opts.first(where: { $0.name == tag })?.colorHex ?? "#007AFF"
                        Text(tag)
                            .font(CurioTypography.sectionHeader)
                            .foregroundStyle(Color.curioAccessibleForeground(hex: hex, colorScheme: colorScheme))
                            .lineLimit(2)
                            .truncationMode(.tail)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(Color(hex: hex).opacity(0.12), in: Capsule())
                    }
                }

            case .rating:
                let stars = max(0, min(5, Int((value.numericValue ?? 0).rounded())))
                HStack(spacing: 3) {
                    ForEach(1...5, id: \.self) { i in
                        Image(systemName: i <= stars ? "star.fill" : "star")
                            .font(CurioTypography.secondaryMeta)
                            .foregroundStyle(i <= stars ? Color.orange : Color.secondary.opacity(0.35))
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(field.name)
                .accessibilityValue("\(stars) of 5 stars")

            case .checkbox:
                let checked: Bool = {
                    if case .boolean(let b) = value { return b }
                    return false
                }()
                HStack(spacing: 5) {
                    CurioAnimatedCheckboxGlyph(
                        isChecked: checked,
                        font: CurioTypography.rowTitleSelected,
                        checkedColor: .accentColor,
                        uncheckedColor: .secondary
                    )
                    Text(checked ? "Yes" : "No")
                        .font(CurioTypography.rowTitleSemibold)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(field.name)
                .accessibilityValue(checked ? "Checked" : "Unchecked")

            case .color:
                let hex = value.stringValue
                HStack(spacing: 7) {
                    Circle()
                        .fill(Color(hex: hex))
                        .frame(width: 14, height: 14)
                        .overlay(Circle().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75))
                    Text(hex.uppercased())
                        .font(CurioTypography.codeSecondary.weight(.semibold))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(field.name)
                .accessibilityValue(Color.curioAccessibleColorDescription(hex: hex))

            case .codeBlock:
                let rawCode = value.stringValue
                if rawCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("—")
                        .font(CurioTypography.rowTitleSelected)
                        .foregroundStyle(.tertiary)
                } else {
                    CurioCodeBlockCardView(
                        rawValue: rawCode,
                        configuredLanguage: field.configuration.codeLanguage,
                        showLineNumbers: field.configuration.showCodeLineNumbers
                    )
                }

            case .barcode:
                let rawBarcode = value.stringValue
                if rawBarcode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("—")
                        .font(CurioTypography.rowTitleSelected)
                        .foregroundStyle(.tertiary)
                } else {
                    CurioDocumentBarcodeFieldCard(
                        payload: rawBarcode,
                        symbology: field.configuration.barcodeSymbology,
                        displaySize: .compact
                    )
                }

            case .address:
                let addr = AddressFieldValue.from(value)
                if addr.isEmpty {
                    Text("—")
                        .font(CurioTypography.rowTitleSelected)
                        .foregroundStyle(.tertiary)
                } else {
                    CurioDocumentAddressMapCardView(
                        addressValue: addr,
                        fieldDefaultMapDisplay: field.configuration.documentMapDisplay,
                        accentHex: collection.accentHex
                    )
                }

            case .multilineText:
                CurioMacDocumentGroupLongTextSlotView(store: store, doc: doc, field: field, collection: collection, slotIndex: slotIndex, value: value)

            default:
                let formatted = value.formatted(for: itemField)
                Text(formatted.isEmpty ? "—" : formatted)
                    .font(CurioTypography.rowTitleSemibold)
                    .foregroundStyle(formatted.isEmpty ? .tertiary : .primary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func toggleRevealGroupSecret(
        key: String,
        field: FieldDefinition,
        doc: DocumentRecord,
        envelope: EncryptedSecretEnvelope
    ) {
        if revealedGroupItemSecrets[key] != nil {
            revealedGroupItemSecrets.removeValue(forKey: key)
            return
        }
        Task {
            let authed = (try? await BiometricGate.authenticate(reason: "Reveal \"\(field.name)\"")) ?? false
            guard authed else { return }
            if let plaintext = try? store.cipher.decrypt(
                envelope: envelope,
                collectionID: doc.collectionID,
                fieldID: field.id,
                docID: doc.id
            ) {
                revealedGroupItemSecrets[key] = plaintext
            }
        }
    }

    private func printDocumentSummary(_ doc: DocumentRecord) {
        let text = store.formattedDocumentSummaryText(for: doc)
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 468, height: 648))
        textView.string = text
        textView.font = NSFont.systemFont(ofSize: 12)
        let printOp = NSPrintOperation(view: textView)
        printOp.run()
    }
}


