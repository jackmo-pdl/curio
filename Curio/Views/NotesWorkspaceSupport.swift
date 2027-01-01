import AppKit
import CurioCore
import SwiftUI
import TipKit
import UniformTypeIdentifiers

// MARK: - 1. Barcode Studio Request Model (Shared with WorkspaceStore)

public struct MacBarcodeStudioRequest: Identifiable {
    public enum Tab: Int, CaseIterable, Identifiable {
        case scan = 0
        case generate = 1
        case saved = 2

        public var id: Int { rawValue }
    }

    public let id = UUID()
    public var initialTab: Tab
    public var initialTitle: String
    public var initialPayload: String
    public var initialSymbology: BarcodeSymbologyKind
    public var targetLabel: String?
    public var onApplyPayload: ((String, BarcodeSymbologyKind) -> Void)?

    public init(
        initialTab: Tab = .scan,
        initialTitle: String = "",
        initialPayload: String = "",
        initialSymbology: BarcodeSymbologyKind = .auto,
        targetLabel: String? = nil,
        onApplyPayload: ((String, BarcodeSymbologyKind) -> Void)? = nil
    ) {
        self.initialTab = initialTab
        self.initialTitle = initialTitle
        self.initialPayload = initialPayload
        self.initialSymbology = initialSymbology
        self.targetLabel = targetLabel
        self.onApplyPayload = onApplyPayload
    }
}

// MARK: - 2. Note Toolbar Command Bus (Connects `52pt` Top Bar Controls to Active Apple Notes Canvas)

enum MacNoteEditorToolbarAction {
    case toggleChecklist
    case applyLinePrefix(String)
    case wrapSelection(prefix: String, suffix: String, placeholder: String)
    case insertInlineText(String)
    case insertInlineLink(displayTitle: String, target: CurioNoteInlineLinkTarget)
    case insertBlock(CurioNoteCanvasBlock.Kind)
    case insertCraftBlock(CurioCraftNoteBlock.Kind)
    case toggleTag(String)
    case promoteSelectionToDocument
}

private struct MacNoteEditorCommandPayload {
    let noteID: UUID
    let action: MacNoteEditorToolbarAction
}

private extension Notification.Name {
    static let curioMacNoteEditorCommand = Notification.Name("curio.mac.noteEditorToolbarCommand")
}

// MARK: - 3. WorkspaceStore Notes & Barcode Studio Extensions

extension WorkspaceStore {
    public func documents(in collectionID: UUID) -> [DocumentRecord] {
        orderedDocumentIDs.compactMap { documentsByID[$0] }.filter { $0.collectionID == collectionID }
    }

    public var quickNotesCollection: CollectionSchema? {
        coreStore.quickNotesCollection
    }

    public var userNotebooks: [CollectionSchema] {
        coreStore.userNotebooks
    }

    public func configureNotesOnLaunch() {
        let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        _ = try? coreStore.ensureQuickNotesInitialized(
            seedStarterNoteIfFirstTime: !isRunningTests,
            scheduleSync: false
        )
    }

    public func openQuickNotesSection() {
        guard let qn = (try? coreStore.ensureQuickNotesInitialized(scheduleSync: false)) ?? quickNotesCollection else {
            return
        }
        let firstNoteID = documents(in: qn.id).first?.id
        selectCollection(qn.id, selectingDocumentID: firstNoteID)
    }

    @discardableResult
    public func createAndSelectNewNote(
        in containerID: UUID? = nil,
        title: String = "",
        bodyMarkdown: String = "",
        tags: [String] = [],
        linkedDocumentIDs: [UUID] = []
    ) -> DocumentRecord? {
        let targetID: UUID? = {
            if let containerID,
               collections.first(where: { $0.id == containerID })?.containerKind.isNoteContainer == true {
                return containerID
            }
            if let active = activeCollection, active.containerKind.isNoteContainer {
                return active.id
            }
            return quickNotesCollection?.id
        }()

        do {
            let created = try coreStore.createNote(
                in: targetID,
                title: title,
                bodyMarkdown: bodyMarkdown,
                tags: tags,
                explicitLinkedDocumentIDs: linkedDocumentIDs
            )
            coreStore.registerEphemeralNewNote(created.id)
            invalidateCachedSidebarDocumentSnapshots()
            scheduleWidgetSnapshotRefresh()
            selectCollection(created.collectionID, selectingDocumentID: created.id)
            return created
        } catch {
            alertBannerMessage = error.localizedDescription
            return nil
        }
    }

    public func cleanupExitedEphemeralNoteIfNeeded(_ noteID: UUID) {
        guard !selectedDocumentIDs.contains(noteID) else { return }
        if coreStore.discardEphemeralNoteIfEmpty(noteID) {
            invalidateCachedSidebarDocumentSnapshots()
            scheduleWidgetSnapshotRefresh()
        }
    }

    public func createLinkedNote(
        for targetDoc: DocumentRecord,
        in containerID: UUID? = nil,
        embedPreviewCard: Bool = false
    ) {
        guard let created = try? coreStore.createLinkedNote(
            for: targetDoc.id,
            in: containerID,
            embedPreviewCard: embedPreviewCard
        ) else {
            return
        }
        invalidateCachedSidebarDocumentSnapshots()
        scheduleWidgetSnapshotRefresh()
        navigateToDocument(id: created.id)
        notifyTutorialLinkedNoteCreated(noteID: created.id, targetDocumentID: targetDoc.id)
    }

    public func openBarcodeStudio(
        tab: MacBarcodeStudioRequest.Tab = .scan,
        title: String = "",
        payload: String = "",
        symbology: BarcodeSymbologyKind = .auto,
        targetLabel: String? = nil,
        onApply: ((String, BarcodeSymbologyKind) -> Void)? = nil
    ) {
        performAfterAppUnlockIfNeeded { [weak self] in
            CurioTipKitCoordinator.markBarcodeStudioUsed()
            self?.barcodeStudioRequest = MacBarcodeStudioRequest(
                initialTab: tab,
                initialTitle: title,
                initialPayload: payload,
                initialSymbology: symbology,
                targetLabel: targetLabel,
                onApplyPayload: onApply
            )
        }
    }
}

// MARK: - 4. MainWorkspaceView Sidebar Notes Section & Separate Tools Section

extension MainWorkspaceView {
    var sidebarNotesSection: some View {
        let qn = store.quickNotesCollection
        let notebooks = store.userNotebooks
        let qnCount = qn.map { store.totalDocumentCount(in: $0.id) } ?? 0

        return VStack(alignment: .leading, spacing: 2) {
            sidebarSectionTitleRow("Notes")

            if let qn {
                sidebarNoteContainerRow(qn, count: qnCount, isQuickNotesInbox: true)
            }

            ForEach(notebooks) { nb in
                sidebarNoteContainerRow(
                    nb,
                    count: store.totalDocumentCount(in: nb.id),
                    isQuickNotesInbox: false
                )
            }
        }
    }

    var sidebarToolsSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            sidebarSectionTitleRow("Tools")
            sidebarLinkedDevicesShortcutRow
            sidebarBarcodeStudioShortcutRow
        }
    }

    private func sidebarNoteContainerRow(
        _ container: CollectionSchema,
        count: Int,
        isQuickNotesInbox: Bool
    ) -> some View {
        let isSelected = !store.showingWorkspaceHome && !store.showingFavoritesOnly && store.selectedCollectionID == container.id
        let isUnlocked = store.isCollectionUnlocked(container)
        let isKeyWindow = showsActiveSidebarSelection
        let isSelectedAndKey = isSelected && isKeyWindow
        let activeFg: Color = isSelectedAndKey ? .white : .primary

        return Button {
            CurioFocusHelper.resignActiveTextInput()
            CurioMotion.performPageTransition(reduceMotion: reduceMotion) {
                let firstDoc = isUnlocked ? store.documents(in: container.id).first?.id : nil
                store.selectCollection(container.id, selectingDocumentID: firstDoc)
            }
        } label: {
            HStack(spacing: 8) {
                sidebarLeadingGlyph(
                    symbol: isQuickNotesInbox ? "bolt.horizontal.fill" : container.iconName,
                    accent: Color.curioSystemIconColor(hex: container.accentHex, colorScheme: colorScheme),
                    isSelectedAndKey: isSelectedAndKey,
                    isContainerRow: true
                )

                Text(container.name)
                    .font(isSelected ? CurioTypography.rowTitleSelected : CurioTypography.rowTitle)
                    .foregroundStyle(activeFg)
                    .curioSmoothFadeTruncation(fadeLength: 22)

                Spacer(minLength: 4)

                if container.isLocked {
                    CurioVaultPadlockIcon(isUnlocked: isUnlocked)
                        .font(CurioTypography.badge)
                        .foregroundStyle(isSelectedAndKey ? .white.opacity(0.85) : .secondary)
                }

                if store.sidebarSettings.showItemCounts && isUnlocked && count > 0 {
                    Text("\(count)")
                        .font(CurioTypography.secondaryMeta)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(isSelectedAndKey ? .white.opacity(0.9) : .secondary)
                }
            }
            .padding(.leading, 13)
            .padding(.trailing, 12)
            .padding(.vertical, 7.5)
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .curioSidebarRowStyle(isSelected: isSelected, isWindowActive: isKeyWindow, cornerRadius: 9)
        .contextMenu {
            if isUnlocked {
                Button {
                    _ = store.createAndSelectNewNote(in: container.id)
                } label: {
                    Label("New Note", systemImage: "square.and.pencil")
                }
            }

            if !isQuickNotesInbox {
                Button {
                    store.editingNotebookSheetTarget = container
                    store.showNotebookEditorSheet = true
                } label: {
                    Label("Edit Notebook…", systemImage: "pencil")
                }

                Divider()

                Button(role: .destructive) {
                    store.pendingConfirmationPrompt = CurioConfirmationAlertPrompt(
                        title: "Delete Notebook “\(container.name)”?",
                        message: "All \(count) \(count == 1 ? "note" : "notes") in this notebook will be permanently deleted.",
                        confirmButtonTitle: "Delete Notebook",
                        isDestructive: true
                    ) {
                        store.deleteCollection(container.id)
                    }
                } label: {
                    Label("Delete Notebook…", systemImage: "trash")
                }
            }
        }
    }

    private var sidebarBarcodeStudioShortcutRow: some View {
        Button {
            CurioFocusHelper.resignActiveTextInput()
            store.openBarcodeStudio(tab: .scan)
        } label: {
            HStack(spacing: 8) {
                sidebarLeadingGlyph(
                    symbol: "barcode.viewfinder",
                    accent: Color.curioSystemIconColor(hex: CurioSemanticAccentHex.barcodeStudio, colorScheme: colorScheme),
                    isSelectedAndKey: false,
                    isContainerRow: true
                )

                Text("Barcode Studio")
                    .font(CurioTypography.rowTitle)
                    .foregroundStyle(.primary)
                    .curioSmoothFadeTruncation(fadeLength: 22)

                Spacer(minLength: 4)
            }
            .padding(.leading, 13)
            .padding(.trailing, 12)
            .padding(.vertical, 7.5)
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .curioSidebarRowStyle(isSelected: false, isWindowActive: showsActiveSidebarSelection, cornerRadius: 9)
        .help("Open Barcode Studio (⇧⌘B)")
    }
}

// MARK: - 5. Unified Apple Notes Center Toolbar Capsule (`[ Aa · Checklist · Paperclip · Link ]`, `36pt` Liquid Glass Capsule)

public struct MacNoteToolbarControlsCluster: View {
    @Bindable var store: WorkspaceStore
    public let note: DocumentRecord

    @State private var showFormatCardPopover: Bool = false
    @State private var showFormatEmbedViewPopover: Bool = false
    @State private var showLinkPopover: Bool = false
    @State private var documentInsertMode: MacNoteDocumentInsertMode = .inlineLink
    @State private var showEmbedCollectionViewPopover: Bool = false
    @State private var showWebClipPopover: Bool = false
    @State private var showWebURLPopover: Bool = false
    @Environment(\.colorScheme) private var colorScheme
    @State private var webClipSearchText: String = ""
    @State private var webLinkTitleInput: String = ""
    @State private var webLinkURLInput: String = ""

    public init(store: WorkspaceStore, note: DocumentRecord) {
        self.store = store
        self.note = note
    }

    private func send(_ action: MacNoteEditorToolbarAction) {
        NotificationCenter.default.post(
            name: .curioMacNoteEditorCommand,
            object: MacNoteEditorCommandPayload(noteID: note.id, action: action)
        )
    }

    @MainActor
    public static func toggleNoteTag(_ raw: String, for note: DocumentRecord, in store: WorkspaceStore) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard !trimmed.isEmpty else { return }
        if store.isInspectorVisible, store.primarySelectedDocument?.id == note.id {
            NotificationCenter.default.post(
                name: .curioMacNoteEditorCommand,
                object: MacNoteEditorCommandPayload(noteID: note.id, action: .toggleTag(trimmed))
            )
            return
        }
        let latest = store.documentsByID[note.id] ?? note
        let payload = store.coreStore.readNotePayload(for: latest)
        var tags = payload.tags
        if tags.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            tags.removeAll { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        } else {
            tags.append(trimmed)
        }
        let manual = !CurioNoteTitleEngine.isTitleAutoDerived(
            storedTitle: payload.title,
            bodyMarkdown: payload.bodyMarkdown
        )
        _ = try? store.coreStore.updateNoteContent(
            noteID: latest.id,
            title: payload.title,
            bodyMarkdown: payload.bodyMarkdown,
            tags: tags,
            isTitleManuallyCustomized: manual
        )
        store.invalidateCachedSidebarDocumentSnapshots()
        store.scheduleWidgetSnapshotRefresh()
    }

    @MainActor
    static func promptAttachNoteImage(for noteID: UUID, asCover: Bool, coverSize: NoteCoverDisplaySize? = nil, in store: WorkspaceStore) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = !asCover
        panel.canChooseDirectories = false
        panel.prompt = asCover ? "Set Cover" : "Attach"
        guard panel.runModal() == .OK else { return }

        for url in panel.urls {
            guard let data = try? Data(contentsOf: url) else { continue }
            do {
                if asCover {
                    _ = try store.coreStore.attachNoteCoverImageData(
                        data,
                        filename: url.lastPathComponent,
                        displaySize: coverSize,
                        to: noteID
                    )
                } else {
                    _ = try store.coreStore.attachImageDataToNote(
                        data,
                        filename: url.lastPathComponent,
                        noteID: noteID
                    )
                }
            } catch {
                store.alertBannerMessage = error.localizedDescription
            }
        }
    }

    public var body: some View {
        let latestDoc = store.documentsByID[note.id] ?? note
        let currentCoverSize = latestDoc.coverDisplaySize ?? .large
        let hasClipboardImage = NSPasteboard.general.data(forType: .png) != nil || NSPasteboard.general.data(forType: .tiff) != nil
        let slotWidth: CGFloat = 38
        let innerSpacing: CGFloat = 2
        let outerInset: CGFloat = 2

        return HStack(spacing: innerSpacing) {
            // 1. Apple Notes `Aa` Format & Structure Menu (Headings, Styles, Lists, Blocks & Dividers)
            CurioToolbarCapsuleMenuSlot(
                systemImage: "textformat",
                slotWidth: slotWidth,
                isPopoverActive: showFormatCardPopover || showFormatEmbedViewPopover,
                helpText: "Format & Blocks",
                accessibilityTitle: "Format Text"
            ) {
                Section("Text Style") {
                    Button {
                        send(.applyLinePrefix("# "))
                    } label: {
                        Label("Title", systemImage: "textformat.size.larger")
                    }

                    Button {
                        send(.applyLinePrefix("## "))
                    } label: {
                        Label("Heading", systemImage: "textformat.size")
                    }

                    Button {
                        send(.applyLinePrefix("### "))
                    } label: {
                        Label("Subheading", systemImage: "textformat.size.smaller")
                    }
                }

                Section("Formatting & Lists") {
                    Button {
                        send(.wrapSelection(prefix: "**", suffix: "**", placeholder: "bold"))
                    } label: {
                        Label("Bold", systemImage: "bold")
                    }

                    Button {
                        send(.applyLinePrefix("• "))
                    } label: {
                        Label("Bulleted List", systemImage: "list.bullet")
                    }

                    Button {
                        send(.applyLinePrefix("1. "))
                    } label: {
                        Label("Numbered List", systemImage: "list.number")
                    }

                    Button {
                        send(.wrapSelection(prefix: "`", suffix: "`", placeholder: "code"))
                    } label: {
                        Label("Monospaced", systemImage: "curlybraces")
                    }
                }

                Section("Blocks & Dividers") {
                    Button {
                        send(.insertCraftBlock(.toggleBlock(title: "", body: "", isExpanded: true)))
                    } label: {
                        Label("Toggle List", systemImage: "chevron.right.square")
                    }

                    Button {
                        send(.insertCraftBlock(.calloutBlock(tone: .info, body: "")))
                    } label: {
                        Label("Info Callout", systemImage: "info.circle")
                    }

                    Button {
                        send(.insertCraftBlock(.calloutBlock(tone: .tip, body: "")))
                    } label: {
                        Label("Tip Callout", systemImage: "lightbulb")
                    }

                    Button {
                        send(.insertCraftBlock(.calloutBlock(tone: .warning, body: "")))
                    } label: {
                        Label("Warning Callout", systemImage: "exclamationmark.triangle")
                    }

                    Button {
                        send(.insertBlock(.quoteBlock("")))
                    } label: {
                        Label("Quote Block", systemImage: "text.quote")
                    }

                    Button {
                        send(.insertBlock(.codeBlock(language: "", code: "")))
                    } label: {
                        Label("Code Block", systemImage: "chevron.left.forwardslash.chevron.right")
                    }

                    Button {
                        documentInsertMode = .previewCard
                        showFormatCardPopover = true
                    } label: {
                        Label("Document Preview Card…", systemImage: "doc.richtext")
                    }

                    Button {
                        showFormatEmbedViewPopover = true
                    } label: {
                        Label("Embedded Collection View…", systemImage: "tablecells")
                    }

                    Divider()

                    Button {
                        send(.insertBlock(.divider(isThick: false)))
                    } label: {
                        Label("Thin Divider", systemImage: "minus")
                    }

                    Button {
                        send(.insertBlock(.divider(isThick: true)))
                    } label: {
                        Label("Thick Divider", systemImage: "equal")
                    }
                }
            }
            .popover(isPresented: $showFormatCardPopover, arrowEdge: .bottom) {
                CurioFluidPopoverContainer(anchor: .top) {
                    MacNoteDocumentLinkPickerPopover(
                        store: store,
                        note: note,
                        insertMode: $documentInsertMode,
                        isPresented: $showFormatCardPopover,
                        onSendAction: { send($0) }
                    )
                }
            }
            .popover(isPresented: $showFormatEmbedViewPopover, arrowEdge: .bottom) {
                CurioFluidPopoverContainer(anchor: .top) {
                    MacNoteEmbeddedCollectionViewPickerPopover(
                        store: store,
                        isPresented: $showFormatEmbedViewPopover,
                        onEmbedView: { ref in
                            send(.insertBlock(.collectionView(ref)))
                        }
                    )
                }
            }

            // 2. Apple Notes `Checklist` 1-Click Toggle
            CurioToolbarCapsuleActionSlot(
                systemImage: "checklist",
                slotWidth: slotWidth,
                playsSymbolBounceOnTap: true,
                helpText: "Checklist",
                accessibilityTitle: "Checklist"
            ) {
                send(.toggleChecklist)
            }

            // 3. Apple Notes `Paperclip` Attachments Menu (Images, Cover & Barcode/QR)
            CurioToolbarCapsuleMenuSlot(
                systemImage: "paperclip",
                slotWidth: slotWidth,
                helpText: "Attach Media or Barcode",
                accessibilityTitle: "Attach Media"
            ) {
                Section("Images & Cover") {
                    Button {
                        Self.promptAttachNoteImage(for: note.id, asCover: false, in: store)
                    } label: {
                        Label("Image…", systemImage: "photo")
                    }

                    if hasClipboardImage {
                        Button {
                            if let data = NSPasteboard.general.data(forType: .png) ?? NSPasteboard.general.data(forType: .tiff) {
                                _ = try? store.coreStore.attachImageDataToNote(data, filename: "pasted-image.png", noteID: note.id)
                            }
                        } label: {
                            Label("Paste Image", systemImage: "doc.on.clipboard")
                        }
                    }

                    Menu {
                        Button {
                            Self.promptAttachNoteImage(for: note.id, asCover: true, coverSize: currentCoverSize, in: store)
                        } label: {
                            Label(latestDoc.coverBanner == nil ? "Upload Cover…" : "Replace Cover…", systemImage: "arrow.up.to.line")
                        }

                        Button {
                            store.webImageSearchRequest = WebImageFieldSearchRequest(
                                docID: note.id,
                                fieldID: DocumentRecord.coverBannerEncryptionContextID
                            )
                        } label: {
                            Label("Search Web Cover…", systemImage: "magnifyingglass")
                        }

                        if latestDoc.coverBanner != nil {
                            Divider()

                            ForEach(NoteCoverDisplaySize.allCases) { sz in
                                Button {
                                    try? store.coreStore.setNoteCoverDisplaySize(sz, for: note.id)
                                } label: {
                                    Label(sz.displayName, systemImage: currentCoverSize == sz ? "checkmark" : sz.symbolName)
                                }
                            }

                            Divider()

                            Button(role: .destructive) {
                                try? store.coreStore.removeNoteCover(for: note.id)
                            } label: {
                                Label("Remove Cover", systemImage: "trash")
                            }
                        }
                    } label: {
                        Label(latestDoc.coverBanner == nil ? "Add Note Cover" : "Note Cover", systemImage: "photo.artframe")
                    }
                }

                Section("Barcodes") {
                    Button {
                        let noteTitle = store.coreStore.readNotePayload(for: latestDoc).title
                        store.openBarcodeStudio(
                            tab: .scan,
                            targetLabel: "Insert into “\(noteTitle)”"
                        ) { scannedPayload, sym in
                            let resolved = sym == .auto ? BarcodeEngine.inferSymbology(for: scannedPayload) : sym
                            send(.insertBlock(.barcode(symbology: resolved, payload: scannedPayload)))
                        }
                    } label: {
                        Label("Barcode or QR Code…", systemImage: "qrcode.viewfinder")
                    }
                }
            }

            // 4. Dedicated `Link` Menu (`[[Document]]`, Live Preview Card, Web Clip & Web URL)
            CurioToolbarCapsuleMenuSlot(
                systemImage: "link",
                slotWidth: slotWidth,
                isPopoverActive: showLinkPopover || showEmbedCollectionViewPopover || showWebClipPopover || showWebURLPopover,
                helpText: "Insert Link or Preview Card",
                accessibilityTitle: "Insert Link"
            ) {
                Button {
                    documentInsertMode = .inlineLink
                    showLinkPopover = true
                } label: {
                    Label("Document Link…", systemImage: "doc.text")
                }

                Button {
                    documentInsertMode = .previewCard
                    showLinkPopover = true
                } label: {
                    Label("Document Preview Card…", systemImage: "doc.richtext")
                }

                Button {
                    showEmbedCollectionViewPopover = true
                } label: {
                    Label("Embedded Collection View…", systemImage: "tablecells")
                }

                Divider()

                Button {
                    send(.promoteSelectionToDocument)
                } label: {
                    Label("Turn Selection into Item…", systemImage: "doc.badge.plus")
                }

                Divider()

                Button {
                    webClipSearchText = ""
                    showWebClipPopover = true
                } label: {
                    Label("Web Clip…", systemImage: "globe")
                }
                .disabled(CurioPrivacyPolicy.shared.isOfflineModeEnabled)

                Button {
                    webLinkTitleInput = ""
                    webLinkURLInput = ""
                    showWebURLPopover = true
                } label: {
                    Label("Web Link…", systemImage: "arrow.up.right.square")
                }
            }
            .popover(isPresented: $showLinkPopover, arrowEdge: .bottom) {
                CurioFluidPopoverContainer(anchor: .top) {
                    MacNoteDocumentLinkPickerPopover(
                        store: store,
                        note: note,
                        insertMode: $documentInsertMode,
                        isPresented: $showLinkPopover,
                        onSendAction: { send($0) }
                    )
                }
            }
            .popover(isPresented: $showEmbedCollectionViewPopover, arrowEdge: .bottom) {
                CurioFluidPopoverContainer(anchor: .top) {
                    MacNoteEmbeddedCollectionViewPickerPopover(
                        store: store,
                        isPresented: $showEmbedCollectionViewPopover,
                        onEmbedView: { ref in
                            send(.insertBlock(.collectionView(ref)))
                        }
                    )
                }
            }
            .popover(isPresented: $showWebClipPopover, arrowEdge: .bottom) {
                CurioFluidPopoverContainer(anchor: .top) {
                    webClipLinkPopover
                }
            }
            .popover(isPresented: $showWebURLPopover, arrowEdge: .bottom) {
                CurioFluidPopoverContainer(anchor: .top) {
                    webURLLinkPopover
                }
            }
        }
        .padding(.horizontal, outerInset)
        .frame(width: slotWidth * 4 + innerSpacing * 3 + outerInset * 2, height: CurioTopBarMetrics.controlHeight)
        .fixedSize()
        .curioLiquidGlassCapsule(interactive: true)
        .background(CurioToolbarIdentifierProbe(id: "curio.toolbar.noteFormattingCapsule"))
    }

    private var webClipLinkPopover: some View {
        let clips = store.coreStore.unlockedWebClipDocuments(matching: webClipSearchText, limit: 40)

        return VStack(alignment: .leading, spacing: 11) {
            Text("Link Web Clip")
                .font(CurioTypography.cardTitle)
                .foregroundStyle(.primary)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(CurioTypography.secondaryMetaMedium)
                    .foregroundStyle(.secondary)

                TextField(
                    "",
                    text: $webClipSearchText,
                    prompt: Text("Search saved web clips…").foregroundStyle(.secondary.opacity(0.6))
                )
                .textFieldStyle(.plain)
                .font(CurioTypography.rowTitle)

                if !webClipSearchText.isEmpty {
                    Button {
                        webClipSearchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(CurioTypography.secondaryMeta)
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 11)
            .frame(height: 34)
            .curioGroupedCard(cornerRadius: 10)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if clips.isEmpty {
                        Text("No saved web clips found")
                            .font(CurioTypography.secondaryMeta)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 24)
                            .frame(maxWidth: .infinity, alignment: .center)
                    } else {
                        ForEach(clips, id: \.doc.id) { item in
                            Button {
                                send(
                                    .insertInlineLink(
                                        displayTitle: item.title,
                                        target: .document(qualifier: item.doc.shortID)
                                    )
                                )
                                showWebClipPopover = false
                            } label: {
                                HStack(spacing: 11) {
                                    CurioSettingsBadgeIcon(systemName: "globe", colorHex: item.col.accentHex)
                                    VStack(alignment: .leading, spacing: 1.5) {
                                        Text(item.title)
                                            .font(CurioTypography.rowTitleSelected)
                                            .foregroundStyle(.primary)
                                            .curioSmoothFadeTruncation(fadeLength: 22)
                                        Text(item.subtitle)
                                            .font(CurioTypography.secondaryMeta)
                                            .foregroundStyle(.secondary)
                                            .curioSmoothFadeTruncation(fadeLength: 20)
                                    }
                                    Spacer(minLength: 4)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            }
                            .curioInteractiveRowStyle()
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            .scrollBounceBehavior(.basedOnSize)
            .curioSmoothScrollFade(axes: .vertical, fadeLength: 26)
            .frame(height: 256)
        }
        .padding(16)
        .frame(width: 416)
    }

    private var webURLLinkPopover: some View {
        let cleanLabel = webLinkTitleInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanURL = webLinkURLInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedURL: String = {
            guard !cleanURL.isEmpty else { return "" }
            if cleanURL.contains("://") { return cleanURL }
            return "https://\(cleanURL)"
        }()
        let canInsert = !cleanLabel.isEmpty && !normalizedURL.isEmpty

        return VStack(alignment: .leading, spacing: 11) {
            Text("Insert Web Link")
                .font(CurioTypography.cardTitle)

            CurioFormCard {
                CurioFormLabeledTextFieldRow("Display Text", text: $webLinkTitleInput, prompt: "Apple Human Interface Guidelines", isRequired: true)
                CurioFormDivider()
                CurioFormLabeledTextFieldRow("URL", text: $webLinkURLInput, prompt: "https://developer.apple.com", isRequired: true)
            }

            HStack {
                Spacer()
                Button("Cancel") {
                    showWebURLPopover = false
                }
                .curioPillButton(compact: true)

                Button("Insert Link") {
                    guard canInsert else { return }
                    send(.insertInlineLink(displayTitle: cleanLabel, target: .externalURL(normalizedURL)))
                    showWebURLPopover = false
                }
                .curioPillButton(prominent: true, compact: true)
                .disabled(!canInsert)
            }
        }
        .padding(14)
        .frame(width: 340)
    }
}

// MARK: - 7. Craft / Notion Block-Based Note Canvas (`MacNoteCanvasDetailView`)

public struct MacNoteCanvasDetailView: View {
    @Bindable var store: WorkspaceStore
    public let note: DocumentRecord
    public let container: CollectionSchema
    private let topHeaderOverlay: () -> AnyView

    @FocusState private var isTitleFocused: Bool
    @State private var titleDraft: String = ""
    @State private var isTitleManuallyCustomized: Bool = false
    @State private var bodyDraft: String = ""
    @State private var lastPersistedBody: String = ""
    @State private var craftBlocks: [CurioCraftNoteBlock] = [CurioCraftNoteBlock(kind: .paragraph(""))]
    @State private var activeBlockID: UUID?
    @State private var focusTriggerSerial: Int = 0
    @State private var pendingToolbarAction: (id: UUID, action: MacNoteEditorToolbarAction)?
    @State private var tagsDraft: [String] = []
    @State private var loadedNoteID: UUID?
    @State private var saveDebounceTask: Task<Void, Never>?
    @State private var isHoveringCover: Bool = false
    @State private var isDropTargeted: Bool = false
    @State private var pendingPromotionAnalysis: CurioNoteSelectionAnalysis?

    public init(
        store: WorkspaceStore,
        note: DocumentRecord,
        container: CollectionSchema,
        topHeaderOverlay: @escaping () -> AnyView = { AnyView(EmptyView()) }
    ) {
        self.store = store
        self.note = note
        self.container = container
        self.topHeaderOverlay = topHeaderOverlay
    }

    private var formattedTimestampLine: String {
        let latestDoc = store.documentsByID[note.id] ?? note
        let dateStr = latestDoc.updatedAt.formatted(date: .long, time: .shortened)
        let checklist = CurioNoteMarkdownEngine.checklistStats(in: bodyDraft)
        if checklist.hasItems {
            return "\(dateStr) — \(checklist.completed) of \(checklist.total) checked"
        }
        return dateStr
    }

    public var body: some View {
        let latestDoc = store.documentsByID[note.id] ?? note
        let mentions = store.coreStore.resolveNoteMentions(in: bodyDraft).filter {
            !$0.displayTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let attachedImages = store.coreStore.noteAttachedImages(for: latestDoc)
        let coverMedia = latestDoc.coverBanner
        let coverSize = latestDoc.coverDisplaySize ?? .large
        let contentColumnOffset = CurioMacCraftBlockCanvasView.contentLeadingOffset

        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                CurioNativeGuidedTourNoteCanvasTipView(
                    insets: EdgeInsets(top: 10, leading: 0, bottom: 8, trailing: 0)
                ) {
                    store.guidedTourOpenBarcodeStudio()
                }
                .padding(.leading, contentColumnOffset)

                if let coverMedia {
                    noteCoverHeaderStage(coverMedia: coverMedia, coverSize: coverSize)
                        .padding(.leading, contentColumnOffset)
                        .padding(.top, 8)
                        .padding(.bottom, 6)
                }

                Text(formattedTimestampLine)
                    .font(CurioTypography.secondaryMeta)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.leading, contentColumnOffset)
                    .padding(.top, 10)
                    .padding(.bottom, 16)

                TextField("New Note", text: $titleDraft)
                    .textFieldStyle(.plain)
                    .font(CurioTypography.text(size: 22, weight: .semibold))
                    .foregroundStyle(.primary)
                    .focused($isTitleFocused)
                    .onSubmit {
                        isTitleFocused = false
                        if let firstFlow = craftBlocks.first(where: \.isTextBearing)?.id {
                            activeBlockID = firstFlow
                            focusTriggerSerial &+= 1
                        }
                    }
                    .onChange(of: titleDraft) { _, newValue in
                        let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                        let derived = CurioNoteTitleEngine.deriveTitle(fromBodyMarkdown: bodyDraft)
                        if trimmed.isEmpty {
                            isTitleManuallyCustomized = false
                        } else if trimmed != derived {
                            isTitleManuallyCustomized = true
                        }
                        scheduleDebouncedSave()
                    }
                    .onChange(of: isTitleFocused) { _, focused in
                        if !focused && !isTitleManuallyCustomized && titleDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            titleDraft = CurioNoteTitleEngine.deriveTitle(fromBodyMarkdown: bodyDraft)
                        }
                    }
                    .padding(.bottom, (!tagsDraft.isEmpty || !mentions.isEmpty) ? 10 : 14)
                    .padding(.leading, contentColumnOffset)

                if !tagsDraft.isEmpty || !mentions.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(mentions) { mention in
                                linkedDocumentAttachmentPill(mention)
                            }

                            ForEach(tagsDraft, id: \.self) { tag in
                                tagAttachmentPill(tag)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .curioSmoothScrollFade(axes: .horizontal, fadeLength: 24)
                    .padding(.leading, contentColumnOffset)
                    .padding(.bottom, 14)
                }

                if !attachedImages.isEmpty {
                    noteAttachedImagesGrid(attachedImages)
                        .padding(.leading, contentColumnOffset)
                        .padding(.bottom, 16)
                }

                CurioMacCraftBlockCanvasView(
                    store: store,
                    note: latestDoc,
                    blocks: $craftBlocks,
                    activeBlockID: $activeBlockID,
                    pendingToolbarAction: $pendingToolbarAction,
                    externalFocusTrigger: focusTriggerSerial,
                    onBlocksChanged: {
                        syncMarkdownFromBlocks()
                    },
                    onPersistImmediately: {
                        persistImmediately()
                    },
                    onOpenInlineLink: { target, visibleTitle in
                        handleActivatedInlineLink(target: target, visibleTitle: visibleTitle)
                    },
                    onRequestPromoteBlock: { analysis in
                        pendingPromotionAnalysis = analysis
                    }
                )
            }
            .padding(.leading, 16)
            .padding(.trailing, 16 + contentColumnOffset)
            .padding(.bottom, 52)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .curioFluidScroll {
            topHeaderOverlay()
        }
        .ignoresSafeArea(.container, edges: .top)
        .onAppear {
            hydrateDraftIfNeeded(force: true)
        }
        .onChange(of: note.id) { oldID, _ in
            persistImmediately()
            store.cleanupExitedEphemeralNoteIfNeeded(oldID)
            hydrateDraftIfNeeded(force: true)
        }
        .onChange(of: latestDoc.updatedAt) { _, _ in
            let externalBody = store.coreStore.readNotePayload(for: latestDoc).bodyMarkdown
            if externalBody != bodyDraft && bodyDraft == lastPersistedBody {
                hydrateDraftIfNeeded(force: true)
            }
        }
        .onDisappear {
            persistImmediately()
            let exitedID = note.id
            Task { @MainActor in
                store.cleanupExitedEphemeralNoteIfNeeded(exitedID)
            }
        }
        .onDrop(of: [.image, .fileURL], isTargeted: $isDropTargeted) { providers in
            handleDroppedNoteImageProviders(providers)
        }
        .onReceive(NotificationCenter.default.publisher(for: .curioMacNoteEditorCommand)) { output in
            guard let payload = output.object as? MacNoteEditorCommandPayload,
                  payload.noteID == note.id else {
                return
            }
            if case .toggleTag(let tagName) = payload.action {
                toggleTag(tagName)
            } else {
                pendingToolbarAction = (UUID(), payload.action)
            }
        }
        .sheet(item: $pendingPromotionAnalysis) { analysis in
            MacPromoteNoteSelectionSheet(
                store: store,
                sourceNoteContainerID: note.collectionID,
                analysis: analysis,
                onPromoted: { result, shouldOpen in
                    applyPromotedSelectionBlocks(
                        blockID: analysis.slice.paragraphBlockID,
                        replacementKinds: result.replacementBlockKinds
                    )
                    persistImmediately()
                    if shouldOpen {
                        store.navigateToDocument(id: result.createdDocument.id)
                    }
                }
            )
        }
    }

    private func applyPromotedSelectionBlocks(
        blockID: UUID,
        replacementKinds: [CurioNoteCanvasBlock.Kind]
    ) {
        guard !replacementKinds.isEmpty else { return }
        let converted = replacementKinds.map {
            CurioCraftNoteBlock(kind: CurioCraftBlockEditorEngine.fromLegacyCanvasBlockKind($0))
        }
        if let idx = craftBlocks.firstIndex(where: { $0.id == blockID }) {
            craftBlocks.replaceSubrange(idx...idx, with: converted)
        } else {
            craftBlocks.append(contentsOf: converted)
        }
        CurioCraftBlockEditorEngine.renumberLists(&craftBlocks)
        syncMarkdownFromBlocks()
    }

    private func syncMarkdownFromBlocks() {
        bodyDraft = CurioCraftBlockEditorEngine.serialize(craftBlocks)
        if !isTitleManuallyCustomized && !isTitleFocused {
            titleDraft = CurioNoteTitleEngine.deriveTitle(fromBodyMarkdown: bodyDraft)
        }
        scheduleDebouncedSave()
    }

    private func linkedDocumentAttachmentPill(_ mention: CurioNoteDocumentMention) -> some View {
        let docCol: CollectionSchema? = {
            guard let docID = mention.resolvedDocumentID,
                  let doc = store.documentsByID[docID] else { return nil }
            return store.collections.first(where: { $0.id == doc.collectionID })
        }()

        return MacNoteLinkedDocumentPillButton(
            iconName: docCol?.iconName ?? "doc.text",
            displayTitle: mention.displayTitle,
            collectionName: mention.collectionName,
            helpText: mention.collectionName.map { "Open \(mention.displayTitle) in \($0)" } ?? "Open \(mention.displayTitle)"
        ) {
            CurioFocusHelper.resignActiveTextInput()
            if let targetID = mention.resolvedDocumentID {
                persistImmediately()
                store.navigateToDocument(id: targetID)
            } else {
                openLinkedDocument(matchingQualifier: mention.rawToken, fallbackTitle: mention.displayTitle)
            }
        }
    }

    private func noteCoverHeaderStage(coverMedia: MediaReference, coverSize: NoteCoverDisplaySize) -> some View {
        let bannerHeight: CGFloat = (coverSize == .large) ? 196 : 88
        let cornerRadius: CGFloat = (coverSize == .large) ? 16 : 13

        return ZStack(alignment: .bottomTrailing) {
            GeometryReader { geo in
                VaultThumbnailImage(
                    mediaRef: coverMedia,
                    vault: store.mediaVault,
                    preferOriginal: true,
                    contentMode: .fill
                )
                .frame(width: geo.size.width, height: bannerHeight)
                .clipped()
            }
            .frame(height: bannerHeight)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.85)
            )

            if isHoveringCover {
                HStack(spacing: 6) {
                    Button {
                        let nextSize: NoteCoverDisplaySize = (coverSize == .large) ? .small : .large
                        withAnimation(.snappy(duration: 0.20, extraBounce: 0)) {
                            try? store.coreStore.setNoteCoverDisplaySize(nextSize, for: note.id)
                        }
                    } label: {
                        Label(
                            coverSize == .large ? "Small" : "Large",
                            systemImage: coverSize == .large ? "rectangle.compress.vertical" : "rectangle.expand.vertical"
                        )
                        .font(CurioTypography.badge)
                    }
                    .curioPillButton(compact: true)
                    .help(coverSize == .large ? "Switch to Small Cover" : "Switch to Large Cover")

                    Button {
                        MacNoteToolbarControlsCluster.promptAttachNoteImage(
                            for: note.id,
                            asCover: true,
                            coverSize: coverSize,
                            in: store
                        )
                    } label: {
                        Image(systemName: "photo")
                            .font(CurioTypography.badge)
                    }
                    .curioPillButton(compact: true)
                    .help("Replace Cover")

                    Button {
                        try? store.coreStore.removeNoteCover(for: note.id)
                    } label: {
                        Image(systemName: "trash")
                            .font(CurioTypography.badge)
                    }
                    .curioPillButton(compact: true)
                    .help("Remove Cover")
                }
                .padding(10)
                .transition(.opacity)
            }
        }
        .animation(.snappy(duration: 0.20, extraBounce: 0), value: coverSize)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHoveringCover = hovering
            }
        }
        .contextMenu {
            ForEach(NoteCoverDisplaySize.allCases) { sz in
                Button {
                    withAnimation(.snappy(duration: 0.20, extraBounce: 0)) {
                        try? store.coreStore.setNoteCoverDisplaySize(sz, for: note.id)
                    }
                } label: {
                    Label(sz.displayName, systemImage: coverSize == sz ? "checkmark" : sz.symbolName)
                }
            }
            Divider()
            Button {
                MacNoteToolbarControlsCluster.promptAttachNoteImage(
                    for: note.id,
                    asCover: true,
                    coverSize: coverSize,
                    in: store
                )
            } label: {
                Label("Replace Cover…", systemImage: "photo")
            }
            Button {
                store.webImageSearchRequest = WebImageFieldSearchRequest(
                    docID: note.id,
                    fieldID: DocumentRecord.coverBannerEncryptionContextID
                )
            } label: {
                Label("Search Web Cover…", systemImage: "magnifyingglass")
            }
            Divider()
            Button(role: .destructive) {
                try? store.coreStore.removeNoteCover(for: note.id)
            } label: {
                Label("Remove Cover", systemImage: "trash")
            }
        }
    }

    private func noteAttachedImagesGrid(_ images: [MediaReference]) -> some View {
        let cols: [GridItem] = images.count == 1
            ? [GridItem(.flexible())]
            : [GridItem(.adaptive(minimum: 180, maximum: 320), spacing: 10)]
        let itemHeight: CGFloat = images.count == 1 ? 220 : 148

        return LazyVGrid(columns: cols, spacing: 10) {
            ForEach(images, id: \.sha256) { ref in
                ZStack(alignment: .topTrailing) {
                    GeometryReader { geo in
                        VaultThumbnailImage(
                            mediaRef: ref,
                            vault: store.mediaVault,
                            preferOriginal: images.count == 1,
                            contentMode: .fill
                        )
                        .frame(width: geo.size.width, height: itemHeight)
                        .clipped()
                    }
                    .frame(height: itemHeight)
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
                    )

                    Button {
                        try? store.coreStore.removeAttachedImageFromNote(sha256: ref.sha256, noteID: note.id)
                    } label: {
                        Image(systemName: "xmark")
                            .font(CurioTypography.badge)
                            .imageScale(.small)
                            .foregroundStyle(.primary)
                            .frame(width: 22, height: 22)
                            .curioLiquidGlassCapsule(interactive: true)
                    }
                    .buttonStyle(.plain)
                    .padding(8)
                    .help("Remove image from note")
                }
                .contextMenu {
                    Button {
                        store.setDocumentCoverBanner(ref, for: note.id)
                        if (store.documentsByID[note.id]?.coverDisplaySize) == nil {
                            try? store.coreStore.setNoteCoverDisplaySize(.large, for: note.id)
                        }
                    } label: {
                        Label("Use as Note Cover", systemImage: "photo.artframe")
                    }
                    Divider()
                    Button(role: .destructive) {
                        try? store.coreStore.removeAttachedImageFromNote(sha256: ref.sha256, noteID: note.id)
                    } label: {
                        Label("Remove Image", systemImage: "trash")
                    }
                }
            }
        }
    }

    private func handleDroppedNoteImageProviders(_ providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                accepted = true
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    guard let data else { return }
                    Task { @MainActor in
                        _ = try? store.coreStore.attachImageDataToNote(data, filename: "dropped-image.png", noteID: note.id)
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let url: URL? = (item as? URL) ?? ((item as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) })
                    guard let url, let data = try? Data(contentsOf: url) else { return }
                    Task { @MainActor in
                        _ = try? store.coreStore.attachImageDataToNote(data, filename: url.lastPathComponent, noteID: note.id)
                    }
                }
            }
        }
        return accepted
    }

    private func tagAttachmentPill(_ tag: String) -> some View {
        HStack(spacing: 5) {
            Text("#\(tag)")
                .font(CurioTypography.secondaryMetaMedium)
                .foregroundStyle(Color(hex: "#FF9500"))
            Button {
                tagsDraft.removeAll { $0.caseInsensitiveCompare(tag) == .orderedSame }
                persistImmediately()
            } label: {
                Image(systemName: "xmark")
                    .font(CurioTypography.badge)
                    .imageScale(.small)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove tag \(tag)")
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(
            Capsule(style: .continuous)
                .fill(Color(hex: "#FF9500").opacity(0.12))
        )
    }

    private func toggleTag(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard !trimmed.isEmpty else { return }
        if tagsDraft.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            tagsDraft.removeAll { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        } else {
            tagsDraft.append(trimmed)
        }
        persistImmediately()
    }

    private func handleActivatedInlineLink(target: CurioNoteInlineLinkTarget, visibleTitle: String) {
        switch target {
        case .document(let qualifier):
            let lookupKey = (qualifier?.isEmpty == false) ? qualifier! : visibleTitle
            openLinkedDocument(matchingQualifier: lookupKey, fallbackTitle: visibleTitle)
        case .externalURL(let rawURL):
            guard !CurioPrivacyPolicy.shared.isOfflineModeEnabled,
                  let safeURL = FieldValue.safeClickableURL(from: rawURL) else {
                return
            }
            NSWorkspace.shared.open(safeURL)
        }
    }

    private func openLinkedDocument(matchingQualifier qualifier: String, fallbackTitle: String = "") {
        let mentions = store.coreStore.resolveNoteMentions(in: bodyDraft)
        if let hit = mentions.first(where: {
            $0.rawToken.localizedCaseInsensitiveContains(qualifier)
                || (!fallbackTitle.isEmpty && $0.displayTitle.caseInsensitiveCompare(fallbackTitle) == .orderedSame)
        }),
           let targetID = hit.resolvedDocumentID {
            persistImmediately()
            store.navigateToDocument(id: targetID)
            return
        }
        let unlockedColIDs = Set(store.collections.filter { store.isCollectionUnlocked($0) }.map(\.id))
        if let direct = store.orderedDocumentIDs.compactMap({ store.documentsByID[$0] }).first(where: { d in
            guard unlockedColIDs.contains(d.collectionID) else { return false }
            if d.id.uuidString.caseInsensitiveCompare(qualifier) == .orderedSame { return true }
            if d.shortID.caseInsensitiveCompare(qualifier) == .orderedSame { return true }
            let f = store.fieldsByCollection[d.collectionID] ?? []
            let t = d.primaryTitle(fields: f)
            return t.caseInsensitiveCompare(qualifier) == .orderedSame
                || (!fallbackTitle.isEmpty && t.caseInsensitiveCompare(fallbackTitle) == .orderedSame)
        }) {
            persistImmediately()
            store.navigateToDocument(id: direct.id)
        }
    }

    private func hydrateDraftIfNeeded(force: Bool) {
        guard force || loadedNoteID != note.id else { return }
        saveDebounceTask?.cancel()
        let currentDoc = store.documentsByID[note.id] ?? note
        let payload = store.coreStore.readNotePayload(for: currentDoc)
        let autoDerived = CurioNoteTitleEngine.isTitleAutoDerived(
            storedTitle: payload.title,
            bodyMarkdown: payload.bodyMarkdown
        )
        let derived = CurioNoteTitleEngine.deriveTitle(fromBodyMarkdown: payload.bodyMarkdown)
        loadedNoteID = currentDoc.id
        isTitleManuallyCustomized = !autoDerived
        titleDraft = autoDerived ? derived : payload.title
        bodyDraft = payload.bodyMarkdown
        lastPersistedBody = payload.bodyMarkdown
        craftBlocks = CurioCraftBlockEditorEngine.parse(payload.bodyMarkdown)
        let firstFlowID = craftBlocks.first(where: \.isTextBearing)?.id
        activeBlockID = firstFlowID
        tagsDraft = payload.tags
        if store.coreStore.ephemeralNewNoteIDs.contains(currentDoc.id),
           payload.bodyMarkdown.isEmpty,
           firstFlowID != nil {
            focusTriggerSerial &+= 1
        }
    }

    private func scheduleDebouncedSave() {
        let targetID = note.id
        guard loadedNoteID == targetID else { return }
        let titleSnap = titleDraft
        let manualSnap = isTitleManuallyCustomized
        let bodySnap = bodyDraft
        let tagsSnap = tagsDraft
        saveDebounceTask?.cancel()
        saveDebounceTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            _ = try? store.coreStore.updateNoteContent(
                noteID: targetID,
                title: titleSnap,
                bodyMarkdown: bodySnap,
                tags: tagsSnap,
                isTitleManuallyCustomized: manualSnap
            )
            lastPersistedBody = bodySnap
            store.invalidateCachedSidebarDocumentSnapshots()
            store.scheduleWidgetSnapshotRefresh()
        }
    }

    private func persistImmediately() {
        saveDebounceTask?.cancel()
        guard let activeID = loadedNoteID, store.documentsByID[activeID] != nil else { return }
        _ = try? store.coreStore.updateNoteContent(
            noteID: activeID,
            title: titleDraft,
            bodyMarkdown: bodyDraft,
            tags: tagsDraft,
            isTitleManuallyCustomized: isTitleManuallyCustomized
        )
        lastPersistedBody = bodyDraft
        store.invalidateCachedSidebarDocumentSnapshots()
        store.scheduleWidgetSnapshotRefresh()
    }
}
