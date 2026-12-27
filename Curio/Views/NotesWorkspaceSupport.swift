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
    case toggleTag(String)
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

    public func createLinkedNote(for targetDoc: DocumentRecord) {
        let fields = fieldsByCollection[targetDoc.collectionID] ?? []
        let docTitle = targetDoc.primaryTitle(fields: fields)
        let token = CurioNoteMarkdownEngine.makeWikiLinkToken(title: docTitle, shortID: targetDoc.shortID)
        let initialBody = """
        Linked to \(token)

        ○ Add notes or action items…
        """
        let created = createAndSelectNewNote(
            in: quickNotesCollection?.id,
            title: "Notes: \(docTitle)",
            bodyMarkdown: initialBody,
            tags: ["Reference"],
            linkedDocumentIDs: [targetDoc.id]
        )
        if let created {
            notifyTutorialLinkedNoteCreated(noteID: created.id, targetDocumentID: targetDoc.id)
        }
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
            sidebarBarcodeStudioShortcutRow
        }
    }

    private func sidebarNoteContainerRow(
        _ container: CollectionSchema,
        count: Int,
        isQuickNotesInbox: Bool
    ) -> some View {
        let isSelected = !store.showingFavoritesOnly && store.selectedCollectionID == container.id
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
                    symbol: isQuickNotesInbox ? "bolt.horizontal.circle.fill" : container.iconName,
                    accent: Color(hex: container.accentHex),
                    isSelectedAndKey: isSelectedAndKey,
                    isContainerRow: true
                )

                Text(container.name)
                    .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(activeFg)
                    .curioSmoothFadeTruncation(fadeLength: 22)

                Spacer(minLength: 4)

                if container.isLocked {
                    CurioVaultPadlockIcon(isUnlocked: isUnlocked)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(isSelectedAndKey ? .white.opacity(0.85) : .secondary)
                }

                if store.sidebarSettings.showItemCounts && isUnlocked && count > 0 {
                    Text("\(count)")
                        .font(.system(size: 12, weight: .regular))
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
                    symbol: "qrcode.viewfinder",
                    accent: Color(hex: "#5856D6"),
                    isSelectedAndKey: false,
                    isContainerRow: true
                )

                Text("Barcode Studio")
                    .font(.system(size: 13, weight: .regular))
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

    @State private var showLinkPopover: Bool = false
    @State private var showWebClipPopover: Bool = false
    @State private var showWebURLPopover: Bool = false
    @Environment(\.colorScheme) private var colorScheme
    @State private var linkSearchText: String = ""
    @State private var webClipSearchText: String = ""
    @State private var webLinkTitleInput: String = ""
    @State private var webLinkURLInput: String = ""
    @State private var selectedFilterCollectionID: UUID?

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
                        send(.insertBlock(.textBlock("")))
                    } label: {
                        Label("Text Block", systemImage: "rectangle.and.text.magnifyingglass")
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

            // 4. Dedicated `Link` Menu (`[[Document]]`, Web Clip & Web URL)
            CurioToolbarCapsuleMenuSlot(
                systemImage: "link",
                slotWidth: slotWidth,
                isPopoverActive: showLinkPopover || showWebClipPopover || showWebURLPopover,
                helpText: "Insert Link",
                accessibilityTitle: "Insert Link"
            ) {
                Button {
                    linkSearchText = ""
                    showLinkPopover = true
                } label: {
                    Label("Document Link…", systemImage: "doc.text")
                }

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
                    documentAndCollectionLinkPopover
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

    private var documentAndCollectionLinkPopover: some View {
        let unlockedCollections = store.collections.filter {
            $0.containerKind == .collection && store.isCollectionUnlocked($0)
        }
        let candidates: [(doc: DocumentRecord, col: CollectionSchema, title: String)] = {
            let q = linkSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            var items: [(DocumentRecord, CollectionSchema, String)] = []
            for docID in store.orderedDocumentIDs {
                guard let d = store.documentsByID[docID],
                      d.id != note.id,
                      let c = unlockedCollections.first(where: { $0.id == d.collectionID }) else {
                    continue
                }
                if let filterID = selectedFilterCollectionID, c.id != filterID {
                    continue
                }
                let f = store.fieldsByCollection[c.id] ?? []
                let t = d.primaryTitle(fields: f)
                if q.isEmpty || t.lowercased().contains(q) || c.name.lowercased().contains(q) || d.shortID.lowercased().contains(q) {
                    items.append((d, c, t))
                }
                if items.count >= 40 { break }
            }
            return items
        }()

        let activeFilterCol = selectedFilterCollectionID.flatMap { fid in
            unlockedCollections.first(where: { $0.id == fid })
        }

        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                Text("Link Document")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                if !unlockedCollections.isEmpty {
                    Menu {
                        Button {
                            selectedFilterCollectionID = nil
                        } label: {
                            if selectedFilterCollectionID == nil {
                                Label("All Collections", systemImage: "checkmark")
                            } else {
                                Label("All Collections", systemImage: "square.stack.3d.up")
                            }
                        }

                        Divider()

                        ForEach(unlockedCollections) { col in
                            let count = store.totalDocumentCount(in: col.id)
                            Button {
                                selectedFilterCollectionID = col.id
                            } label: {
                                if selectedFilterCollectionID == col.id {
                                    Label("\(col.name) (\(count))", systemImage: "checkmark")
                                } else {
                                    Label("\(col.name) (\(count))", systemImage: col.iconName)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: activeFilterCol?.iconName ?? "square.stack.3d.up")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.curioAccessibleForeground(hex: activeFilterCol?.accentHex ?? "#007AFF", colorScheme: colorScheme))
                            Text(activeFilterCol?.name ?? "All Collections")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .frame(maxWidth: 184, alignment: .leading)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .curioLiquidGlassCapsule(interactive: true)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize(horizontal: true, vertical: false)
                }
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)

                TextField(
                    "",
                    text: $linkSearchText,
                    prompt: Text(activeFilterCol.map { "Search in \($0.name)…" } ?? "Search documents…")
                        .foregroundStyle(.secondary.opacity(0.6))
                )
                .textFieldStyle(.plain)
                .font(.system(size: 13))

                if !linkSearchText.isEmpty {
                    Button {
                        linkSearchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 11)
            .frame(height: 34)
            .curioGroupedCard(cornerRadius: 10)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if candidates.isEmpty {
                        Text("No matching documents")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 24)
                            .frame(maxWidth: .infinity, alignment: .center)
                    } else {
                        ForEach(candidates, id: \.doc.id) { item in
                            Button {
                                send(
                                    .insertInlineLink(
                                        displayTitle: item.title,
                                        target: .document(qualifier: item.doc.shortID)
                                    )
                                )
                                showLinkPopover = false
                            } label: {
                                HStack(spacing: 11) {
                                    CurioSettingsBadgeIcon(systemName: item.col.iconName, colorHex: item.col.accentHex)
                                    VStack(alignment: .leading, spacing: 1.5) {
                                        Text(item.title)
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundStyle(.primary)
                                            .curioSmoothFadeTruncation(fadeLength: 22)
                                        Text(item.col.name)
                                            .font(.system(size: 11.5))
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
            .frame(height: 276)
        }
        .padding(16)
        .frame(width: 416)
    }

    private var webClipLinkPopover: some View {
        let clips = store.coreStore.unlockedWebClipDocuments(matching: webClipSearchText, limit: 40)

        return VStack(alignment: .leading, spacing: 11) {
            Text("Link Web Clip")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(.primary)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)

                TextField(
                    "",
                    text: $webClipSearchText,
                    prompt: Text("Search saved web clips…").foregroundStyle(.secondary.opacity(0.6))
                )
                .textFieldStyle(.plain)
                .font(.system(size: 13))

                if !webClipSearchText.isEmpty {
                    Button {
                        webClipSearchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12.5))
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
                            .font(.system(size: 12.5))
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
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundStyle(.primary)
                                            .curioSmoothFadeTruncation(fadeLength: 22)
                                        Text(item.subtitle)
                                            .font(.system(size: 11.5))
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
                .font(.system(size: 13.5, weight: .semibold))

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

// MARK: - 7. Unified Apple Notes Writing Space (`MacNoteCanvasDetailView`)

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
    @State private var canvasBlocks: [CurioNoteCanvasBlock] = [CurioNoteCanvasBlock(kind: .paragraph(""))]
    @State private var paragraphHeights: [UUID: CGFloat] = [:]
    @State private var focusedParagraphBlockID: UUID?
    @State private var focusRequestByBlockID: [UUID: Int] = [:]
    @State private var pendingEditorAction: (id: UUID, targetBlockID: UUID, action: MacNoteEditorToolbarAction)?
    @State private var tagsDraft: [String] = []
    @State private var loadedNoteID: UUID?
    @State private var saveDebounceTask: Task<Void, Never>?
    @State private var isHoveringCover: Bool = false
    @State private var hoveredBlockID: UUID?
    @State private var copiedCodeBlockID: UUID?
    @State private var isDropTargeted: Bool = false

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
        let lastParagraphID = canvasBlocks.last(where: \.isParagraph)?.id

        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Optional Large / Small Note Cover (Also serves as the cover in Gallery view)
                if let coverMedia {
                    noteCoverHeaderStage(coverMedia: coverMedia, coverSize: coverSize)
                        .padding(.top, 8)
                        .padding(.bottom, 6)
                }

                // Apple Notes Centered Timestamp Header
                Text(formattedTimestampLine)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 10)
                    .padding(.bottom, 16)

                // Apple Notes Seamless Large Title ("New Note" until written; auto-derived from first line unless manually changed)
                TextField("New Note", text: $titleDraft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.primary)
                    .focused($isTitleFocused)
                    .onSubmit {
                        isTitleFocused = false
                        if let firstPara = canvasBlocks.first(where: \.isParagraph)?.id {
                            focusedParagraphBlockID = firstPara
                            focusRequestByBlockID[firstPara, default: 0] &+= 1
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
                    .padding(.bottom, (!tagsDraft.isEmpty || !mentions.isEmpty) ? 10 : 12)

                // Linked Documents / Web Clips & Tags Strip (Whole-Element Clickable Pills)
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
                    .padding(.bottom, 14)
                }

                // Attached Note Photos Strip / Grid (Added via `Insert [+] -> Image…` or Drag & Drop)
                if !attachedImages.isEmpty {
                    noteAttachedImagesGrid(attachedImages)
                        .padding(.bottom, 16)
                }

                // Visual Apple Notes Block Canvas (Rich Paragraphs with Clickable Blue Links + Visual Dividers, Text/Quote/Code Blocks & Barcodes)
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(canvasBlocks) { block in
                        noteCanvasBlockView(block, isLastParagraph: block.id == lastParagraphID)
                    }
                }
            }
            .padding(.horizontal, 34)
            .padding(.bottom, 48)
            .frame(maxWidth: 760, alignment: .leading)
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
                let targetID = focusedParagraphBlockID
                    ?? canvasBlocks.last(where: \.isParagraph)?.id
                    ?? ensureTrailingParagraphBlock()
                pendingEditorAction = (UUID(), targetID, payload.action)
            }
        }
    }

    @Environment(\.colorScheme) private var colorScheme

    private func ensureTrailingParagraphBlock() -> UUID {
        if let last = canvasBlocks.last, last.isParagraph {
            return last.id
        }
        let created = CurioNoteCanvasBlock(kind: .paragraph(""))
        canvasBlocks.append(created)
        syncMarkdownFromBlocks()
        return created.id
    }

    private func syncMarkdownFromBlocks() {
        bodyDraft = CurioNoteBlockEngine.serialize(canvasBlocks)
        if !isTitleManuallyCustomized && !isTitleFocused {
            titleDraft = CurioNoteTitleEngine.deriveTitle(fromBodyMarkdown: bodyDraft)
        }
        scheduleDebouncedSave()
    }

    private func removeCanvasBlock(_ blockID: UUID) {
        canvasBlocks.removeAll { $0.id == blockID }
        if canvasBlocks.isEmpty || !canvasBlocks[canvasBlocks.count - 1].isParagraph {
            canvasBlocks.append(CurioNoteCanvasBlock(kind: .paragraph("")))
        }
        syncMarkdownFromBlocks()
    }

    private func splitParagraphAndInsertBlock(
        paragraphID: UUID,
        beforeMarkdown: String,
        afterMarkdown: String,
        insertedKind: CurioNoteCanvasBlock.Kind
    ) {
        guard let idx = canvasBlocks.firstIndex(where: { $0.id == paragraphID }) else {
            let newBlock = CurioNoteCanvasBlock(kind: insertedKind)
            let trailing = CurioNoteCanvasBlock(kind: .paragraph(""))
            canvasBlocks.append(contentsOf: [newBlock, trailing])
            syncMarkdownFromBlocks()
            return
        }

        var updated = canvasBlocks
        let newVisualBlock = CurioNoteCanvasBlock(kind: insertedKind)
        let afterPara = CurioNoteCanvasBlock(kind: .paragraph(afterMarkdown))

        if beforeMarkdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && idx < updated.count {
            updated[idx] = newVisualBlock
            updated.insert(afterPara, at: idx + 1)
        } else {
            updated[idx] = CurioNoteCanvasBlock(id: paragraphID, kind: .paragraph(beforeMarkdown))
            updated.insert(newVisualBlock, at: idx + 1)
            updated.insert(afterPara, at: idx + 2)
        }

        canvasBlocks = updated
        syncMarkdownFromBlocks()

        switch insertedKind {
        case .divider, .barcode:
            focusedParagraphBlockID = afterPara.id
            focusRequestByBlockID[afterPara.id, default: 0] &+= 1
        case .textBlock, .quoteBlock, .codeBlock, .paragraph:
            break
        }
    }

    @ViewBuilder
    private func noteCanvasBlockView(_ block: CurioNoteCanvasBlock, isLastParagraph: Bool) -> some View {
        switch block.kind {
        case .paragraph:
            let textBinding = Binding<String>(
                get: {
                    guard let current = canvasBlocks.first(where: { $0.id == block.id }),
                          case .paragraph(let s) = current.kind else { return "" }
                    return s
                },
                set: { newVal in
                    guard let idx = canvasBlocks.firstIndex(where: { $0.id == block.id }) else { return }
                    canvasBlocks[idx].kind = .paragraph(newVal)
                    syncMarkdownFromBlocks()
                }
            )
            let heightBinding = Binding<CGFloat>(
                get: { paragraphHeights[block.id] ?? (isLastParagraph ? 320 : 28) },
                set: { paragraphHeights[block.id] = $0 }
            )
            let blockActionBinding = Binding<(id: UUID, action: MacNoteEditorToolbarAction)?>(
                get: {
                    guard let p = pendingEditorAction, p.targetBlockID == block.id else { return nil }
                    return (p.id, p.action)
                },
                set: { next in
                    if next == nil, pendingEditorAction?.targetBlockID == block.id {
                        pendingEditorAction = nil
                    }
                }
            )
            let minH: CGFloat = isLastParagraph
                ? max(280, paragraphHeights[block.id] ?? 280)
                : max(26, paragraphHeights[block.id] ?? 26)

            MacAppleNotesEditorView(
                text: textBinding,
                dynamicHeight: heightBinding,
                showsPlaceholder: canvasBlocks.count == 1 && isLastParagraph,
                minimumMeasuredHeight: isLastParagraph ? 280 : 26,
                focusTrigger: focusRequestByBlockID[block.id] ?? 0,
                pendingAction: blockActionBinding,
                onBecameFocused: {
                    focusedParagraphBlockID = block.id
                },
                onInsertVisualBlock: { beforeMD, afterMD, kind in
                    splitParagraphAndInsertBlock(
                        paragraphID: block.id,
                        beforeMarkdown: beforeMD,
                        afterMarkdown: afterMD,
                        insertedKind: kind
                    )
                },
                onActivateLink: { target, visibleTitle in
                    handleActivatedInlineLink(target: target, visibleTitle: visibleTitle)
                }
            )
            .frame(maxWidth: .infinity, minHeight: minH, alignment: .topLeading)

        case .divider(let isThick):
            Group {
                if isThick {
                    Capsule(style: .continuous)
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.25 : 0.19))
                        .frame(height: 2.5)
                } else {
                    Rectangle()
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.15 : 0.115))
                        .frame(height: 1)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 22, alignment: .center)
            .contentShape(Rectangle())
            .contextMenu {
                Button(role: .destructive) {
                    removeCanvasBlock(block.id)
                } label: {
                    Label("Remove Divider", systemImage: "trash")
                }
            }

        case .textBlock(let currentText):
            let isHovered = (hoveredBlockID == block.id)
            TextField(
                "Write in text block…",
                text: Binding(
                    get: {
                        if let b = canvasBlocks.first(where: { $0.id == block.id }),
                           case .textBlock(let t) = b.kind { return t }
                        return currentText
                    },
                    set: { next in
                        if let idx = canvasBlocks.firstIndex(where: { $0.id == block.id }) {
                            canvasBlocks[idx].kind = .textBlock(next)
                            syncMarkdownFromBlocks()
                        }
                    }
                ),
                axis: .vertical
            )
            .textFieldStyle(.plain)
            .font(.system(size: 14.5, weight: .regular))
            .foregroundStyle(.primary)
            .lineSpacing(4)
            .padding(.leading, 14)
            .padding(.trailing, 30)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.075 : 0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.085), lineWidth: 1)
            )
            .overlay(alignment: .topTrailing) {
                Button {
                    removeCanvasBlock(block.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .background(
                            Circle()
                                .fill(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.07))
                        )
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .padding(7)
                .opacity(isHovered ? 1 : 0)
                .allowsHitTesting(isHovered)
            }
            .onHover { hovering in
                hoveredBlockID = hovering ? block.id : (hoveredBlockID == block.id ? nil : hoveredBlockID)
            }
            .contextMenu {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(currentText, forType: .string)
                } label: {
                    Label("Copy Text", systemImage: "doc.on.doc")
                }
                Divider()
                Button(role: .destructive) {
                    removeCanvasBlock(block.id)
                } label: {
                    Label("Remove Text Block", systemImage: "trash")
                }
            }

        case .quoteBlock(let currentQuote):
            let isHovered = (hoveredBlockID == block.id)
            HStack(alignment: .top, spacing: 12) {
                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.28 : 0.20))
                    .frame(width: 3)
                    .padding(.vertical, 2)

                TextField(
                    "Quote…",
                    text: Binding(
                        get: {
                            if let b = canvasBlocks.first(where: { $0.id == block.id }),
                               case .quoteBlock(let q) = b.kind { return q }
                            return currentQuote
                        },
                        set: { next in
                            if let idx = canvasBlocks.firstIndex(where: { $0.id == block.id }) {
                                canvasBlocks[idx].kind = .quoteBlock(next)
                                syncMarkdownFromBlocks()
                            }
                        }
                    ),
                    axis: .vertical
                )
                .textFieldStyle(.plain)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(.primary.opacity(0.84))
                .lineSpacing(4)
                .padding(.trailing, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 4)
            .padding(.leading, 2)
            .overlay(alignment: .topTrailing) {
                Button {
                    removeCanvasBlock(block.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .background(
                            Circle()
                                .fill(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.07))
                        )
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
                .opacity(isHovered ? 1 : 0)
                .allowsHitTesting(isHovered)
            }
            .onHover { hovering in
                hoveredBlockID = hovering ? block.id : (hoveredBlockID == block.id ? nil : hoveredBlockID)
            }
            .contextMenu {
                Button(role: .destructive) {
                    removeCanvasBlock(block.id)
                } label: {
                    Label("Remove Quote Block", systemImage: "trash")
                }
            }

        case .codeBlock(let lang, let currentCode):
            let isCopied = (copiedCodeBlockID == block.id)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text(lang.isEmpty ? "Code" : lang.uppercased())
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(currentCode, forType: .string)
                        withAnimation(CurioSymbolMicroMotion.quickSpring) {
                            copiedCodeBlockID = block.id
                        }
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 1_200_000_000)
                            if copiedCodeBlockID == block.id {
                                withAnimation(.easeOut(duration: 0.2)) { copiedCodeBlockID = nil }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 10, weight: .semibold))
                                .curioCopyCheckmarkTransition()
                            Text(isCopied ? "Copied" : "Copy")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundStyle(isCopied ? CurioSymbolMicroMotion.confirmGreen : .secondary)
                    }
                    .buttonStyle(.plain)

                    Button {
                        removeCanvasBlock(block.id)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.tertiary)
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(.plain)
                    .help("Remove code block")
                }
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(Color.primary.opacity(colorScheme == .dark ? 0.04 : 0.022))

                Rectangle()
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.07))
                    .frame(height: 1)

                TextField(
                    "// Enter code…",
                    text: Binding(
                        get: {
                            if let b = canvasBlocks.first(where: { $0.id == block.id }),
                               case .codeBlock(_, let c) = b.kind { return c }
                            return currentCode
                        },
                        set: { next in
                            if let idx = canvasBlocks.firstIndex(where: { $0.id == block.id }) {
                                canvasBlocks[idx].kind = .codeBlock(language: lang, code: next)
                                syncMarkdownFromBlocks()
                            }
                        }
                    ),
                    axis: .vertical
                )
                .textFieldStyle(.plain)
                .font(.system(size: 13, weight: .regular, design: .monospaced))
                .autocorrectionDisabled(true)
                .lineSpacing(3.5)
                .padding(.horizontal, 13)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.095 : 0.046))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.095), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

        case .barcode(let sym, let payload, let displayMode):
            CurioNoteEmbeddedBarcodeCard(
                payload: payload,
                symbology: sym,
                displayMode: displayMode,
                onSelectDisplayMode: { nextMode in
                    if let idx = canvasBlocks.firstIndex(where: { $0.id == block.id }) {
                        canvasBlocks[idx].kind = .barcode(symbology: sym, payload: payload, displayMode: nextMode)
                        syncMarkdownFromBlocks()
                    }
                },
                onOpenInStudio: {
                    store.openBarcodeStudio(tab: .generate, payload: payload, symbology: sym)
                },
                onRemove: {
                    removeCanvasBlock(block.id)
                }
            )
        }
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
                        .font(.system(size: 11.5, weight: .semibold))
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
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .curioPillButton(compact: true)
                    .help("Replace Cover")

                    Button {
                        try? store.coreStore.removeNoteCover(for: note.id)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 11.5, weight: .semibold))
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
                            .font(.system(size: 10, weight: .bold))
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
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color(hex: "#FF9500"))
            Button {
                tagsDraft.removeAll { $0.caseInsensitiveCompare(tag) == .orderedSame }
                persistImmediately()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .bold))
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
            if let url = URL(string: rawURL) {
                NSWorkspace.shared.open(url)
            }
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
        // Direct fallback lookup by UUID, Short ID, or primary title across unlocked collections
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
        canvasBlocks = CurioNoteBlockEngine.parse(payload.bodyMarkdown)
        paragraphHeights.removeAll()
        let firstParaID = canvasBlocks.first(where: \.isParagraph)?.id
        focusedParagraphBlockID = firstParaID
        tagsDraft = payload.tags
        if store.coreStore.ephemeralNewNoteIDs.contains(currentDoc.id),
           payload.bodyMarkdown.isEmpty,
           let firstParaID {
            focusRequestByBlockID[firstParaID, default: 0] &+= 1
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

// MARK: - 8. Native AppKit Apple Notes Live Writing View (`MacAppleNotesEditorView` — Display-Only Full-Element Clickable Blue Links)

private struct MacAppleNotesEditorView: NSViewRepresentable {
    @Binding var text: String
    @Binding var dynamicHeight: CGFloat
    var showsPlaceholder: Bool = true
    var minimumMeasuredHeight: CGFloat = 280
    var focusTrigger: Int
    @Binding var pendingAction: (id: UUID, action: MacNoteEditorToolbarAction)?
    var onBecameFocused: () -> Void = {}
    var onInsertVisualBlock: (String, String, CurioNoteCanvasBlock.Kind) -> Void
    var onActivateLink: (CurioNoteInlineLinkTarget, String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> AppleNotesNSTextView {
        let tv = AppleNotesNSTextView()
        tv.delegate = context.coordinator
        tv.coordinatorRef = context.coordinator
        tv.showsPlaceholderHint = showsPlaceholder
        tv.isRichText = true
        tv.importsGraphics = false
        tv.allowsUndo = true
        tv.drawsBackground = false
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticLinkDetectionEnabled = false
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.textContainerInset = NSSize(width: 0, height: 3)
        tv.textContainer?.lineFragmentPadding = 0
        tv.textContainer?.widthTracksTextView = true
        tv.font = NSFont.systemFont(ofSize: 15, weight: .regular)
        tv.textColor = NSColor.labelColor
        tv.insertionPointColor = NSColor.controlAccentColor
        tv.linkTextAttributes = [
            .foregroundColor: NSColor.systemBlue,
            .cursor: NSCursor.pointingHand
        ]
        context.coordinator.hydrateAttributedMarkdown(text, into: tv)
        context.coordinator.recalculateHeight(for: tv)
        return tv
    }

    func updateNSView(_ nsView: AppleNotesNSTextView, context: Context) {
        context.coordinator.parent = self
        nsView.showsPlaceholderHint = showsPlaceholder

        if !context.coordinator.isMutatingFromDelegate {
            let currentSerialized = context.coordinator.serializedMarkdown(from: nsView)
            if currentSerialized != text {
                let selected = nsView.selectedRanges
                context.coordinator.hydrateAttributedMarkdown(text, into: nsView)
                let maxLen = (nsView.string as NSString).length
                if let firstRange = selected.first?.rangeValue, firstRange.location + firstRange.length <= maxLen {
                    nsView.selectedRanges = selected
                }
                context.coordinator.recalculateHeight(for: nsView)
            }
        }

        if context.coordinator.lastFocusTrigger != focusTrigger {
            context.coordinator.lastFocusTrigger = focusTrigger
            nsView.window?.makeFirstResponder(nsView)
            context.coordinator.parent.onBecameFocused()
        }

        if let cmd = pendingAction, context.coordinator.lastHandledActionID != cmd.id {
            context.coordinator.lastHandledActionID = cmd.id
            let action = cmd.action
            DispatchQueue.main.async {
                context.coordinator.performToolbarAction(action, on: nsView)
                self.pendingAction = nil
            }
        }
    }

    final class AppleNotesNSTextView: NSTextView {
        weak var coordinatorRef: Coordinator?
        var showsPlaceholderHint: Bool = true

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
            true
        }

        override func becomeFirstResponder() -> Bool {
            let ok = super.becomeFirstResponder()
            if ok {
                coordinatorRef?.parent.onBecameFocused()
            }
            return ok
        }

        override func paste(_ sender: Any?) {
            pasteAsPlainText(sender)
        }

        override func draw(_ dirtyRect: NSRect) {
            super.draw(dirtyRect)
            if showsPlaceholderHint && string.isEmpty {
                let placeholder: NSString = "Start writing, add a checklist, or insert links and blocks…"
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 15, weight: .regular),
                    .foregroundColor: NSColor.placeholderTextColor
                ]
                placeholder.draw(at: NSPoint(x: 0, y: 3), withAttributes: attrs)
            }
        }

        override func layout() {
            super.layout()
            window?.invalidateCursorRects(for: self)
            coordinatorRef?.recalculateHeight(for: self)
        }

        override func resetCursorRects() {
            super.resetCursorRects()
            guard let lm = layoutManager, let tc = textContainer, let storage = textStorage, storage.length > 0 else {
                return
            }
            lm.ensureLayout(for: tc)
            let origin = textContainerOrigin
            for item in CurioNoteRichTextAttributedCodec.extractLinkRanges(from: storage) where NSMaxRange(item.range) <= storage.length {
                let glyphRange = lm.glyphRange(forCharacterRange: item.range, actualCharacterRange: nil)
                lm.enumerateEnclosingRects(
                    forGlyphRange: glyphRange,
                    withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                    in: tc
                ) { rect, _ in
                    let viewRect = rect.offsetBy(dx: origin.x, dy: origin.y).insetBy(dx: -5, dy: -4)
                    self.addCursorRect(viewRect, cursor: .pointingHand)
                }
            }
        }

        private func hitTestInlineLink(at localPoint: NSPoint) -> (url: URL, visibleTitle: String)? {
            guard let lm = layoutManager, let tc = textContainer, let storage = textStorage, storage.length > 0 else {
                return nil
            }
            lm.ensureLayout(for: tc)
            let origin = textContainerOrigin
            let containerPt = NSPoint(x: localPoint.x - origin.x, y: localPoint.y - origin.y)
            let fullNS = storage.string as NSString
            for item in CurioNoteRichTextAttributedCodec.extractLinkRanges(from: storage) where NSMaxRange(item.range) <= fullNS.length {
                let glyphRange = lm.glyphRange(forCharacterRange: item.range, actualCharacterRange: nil)
                var matched = false
                lm.enumerateEnclosingRects(
                    forGlyphRange: glyphRange,
                    withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                    in: tc
                ) { rect, stop in
                    if rect.insetBy(dx: -5, dy: -4).contains(containerPt) {
                        matched = true
                        stop.pointee = true
                    }
                }
                if matched {
                    return (item.url, fullNS.substring(with: item.range))
                }
            }
            return nil
        }

        override func mouseDown(with event: NSEvent) {
            let localPoint = convert(event.locationInWindow, from: nil)
            let fullNS = string as NSString
            if fullNS.length > 0 {
                // 1. Full-element single-click link hit test across EVERY fragment rect of the blue link
                if let hit = hitTestInlineLink(at: localPoint) {
                    coordinatorRef?.activateLinkURL(hit.url, visibleTitle: hit.visibleTitle)
                    return
                }

                // 2. 1-click toggle on Apple Notes checklist markers (`○ ` / `◉ ` or `- [ ] ` / `- [x] `)
                let charIdx = min(characterIndexForInsertion(at: localPoint), max(0, fullNS.length - 1))
                let lineRange = fullNS.lineRange(for: NSRange(location: charIdx, length: 0))
                let lineStr = fullNS.substring(with: lineRange)
                let toggles: [(from: String, to: String, hitWidth: CGFloat)] = [
                    ("○ ", "◉ ", 24),
                    ("◉ ", "○ ", 24),
                    ("- [ ] ", "- [x] ", 42),
                    ("- [x] ", "- [ ] ", 42),
                    ("- [X] ", "- [ ] ", 42)
                ]
                let leadingSpaces = lineStr.prefix { $0 == " " || $0 == "\t" }.count
                let afterIndent = String(lineStr.dropFirst(leadingSpaces))
                for toggle in toggles where afterIndent.hasPrefix(toggle.from) {
                    let prefixLen = (toggle.from as NSString).length
                    let prefixRange = NSRange(location: lineRange.location + leadingSpaces, length: prefixLen)
                    if localPoint.x <= toggle.hitWidth + CGFloat(leadingSpaces * 8)
                        || NSLocationInRange(charIdx, prefixRange) {
                        if shouldChangeText(in: prefixRange, replacementString: toggle.to) {
                            replaceCharacters(in: prefixRange, with: toggle.to)
                            didChangeText()
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        }
                        return
                    }
                }
            }
            super.mouseDown(with: event)
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MacAppleNotesEditorView
        var isMutatingFromDelegate: Bool = false
        var lastFocusTrigger: Int = 0
        var lastHandledActionID: UUID?

        init(parent: MacAppleNotesEditorView) {
            self.parent = parent
        }

        private var baseTypingAttributes: [NSAttributedString.Key: Any] {
            let para = NSMutableParagraphStyle()
            para.lineSpacing = 5.5
            para.paragraphSpacing = 4
            return [
                .font: NSFont.systemFont(ofSize: 15, weight: .regular),
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: para
            ]
        }

        func hydrateAttributedMarkdown(_ markdown: String, into tv: NSTextView) {
            let attr = CurioNoteRichTextAttributedCodec.makeAttributedString(from: markdown)
            tv.textStorage?.setAttributedString(attr)
            applyTypography(to: tv)
        }

        func serializedMarkdown(from tv: NSTextView) -> String {
            guard let storage = tv.textStorage else { return tv.string }
            return CurioNoteRichTextAttributedCodec.serializeMarkdown(from: storage)
        }

        func activateLinkURL(_ url: URL, visibleTitle: String) {
            guard let decoded = CurioNoteInlineLinkTarget.decode(from: url) else { return }
            parent.onActivateLink(decoded, visibleTitle)
        }

        func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            let url = (link as? URL) ?? ((link as? String).flatMap(URL.init(string:)))
            guard let url else { return false }
            let visible: String = {
                guard let storage = textView.textStorage, charIndex < storage.length else { return "" }
                var eff = NSRange(location: 0, length: 0)
                _ = storage.attribute(CurioNoteRichTextAttributedCodec.linkTargetAttributeKey, at: charIndex, effectiveRange: &eff)
                    ?? storage.attribute(.link, at: charIndex, effectiveRange: &eff)
                guard eff.length > 0, NSMaxRange(eff) <= (storage.string as NSString).length else { return "" }
                return (storage.string as NSString).substring(with: eff)
            }()
            activateLinkURL(url, visibleTitle: visible)
            return true
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let tv = notification.object as? AppleNotesNSTextView else { return }
            if tv.selectedRange().length == 0 {
                tv.typingAttributes = baseTypingAttributes
            }
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? AppleNotesNSTextView else { return }
            isMutatingFromDelegate = true
            applyTypography(to: tv)
            parent.text = serializedMarkdown(from: tv)
            recalculateHeight(for: tv)
            tv.needsDisplay = true
            isMutatingFromDelegate = false
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            guard commandSelector == #selector(NSResponder.insertNewline(_:)) else {
                return false
            }
            let ns = textView.string as NSString
            let sel = textView.selectedRange()
            guard sel.length == 0, sel.location <= ns.length else { return false }

            let lineRange = ns.lineRange(for: NSRange(location: sel.location, length: 0))
            let rawLine = ns.substring(with: lineRange).replacingOccurrences(of: "\n", with: "")

            let continuations: [(match: String, next: String)] = [
                ("○ ", "○ "),
                ("◉ ", "○ "),
                ("- [ ] ", "- [ ] "),
                ("- [x] ", "- [ ] "),
                ("• ", "• "),
                ("- ", "- ")
            ]

            for item in continuations where rawLine.hasPrefix(item.match) {
                let remainder = String(rawLine.dropFirst(item.match.count)).trimmingCharacters(in: .whitespaces)
                if remainder.isEmpty {
                    let removeLen = (rawLine as NSString).length
                    let removeRange = NSRange(location: lineRange.location, length: removeLen)
                    if textView.shouldChangeText(in: removeRange, replacementString: "") {
                        textView.replaceCharacters(in: removeRange, with: "")
                        textView.didChangeText()
                    }
                    return true
                } else if sel.location >= lineRange.location + (item.match as NSString).length {
                    textView.typingAttributes = baseTypingAttributes
                    textView.insertText("\n" + item.next, replacementRange: sel)
                    return true
                }
            }
            textView.typingAttributes = baseTypingAttributes
            return false
        }

        func performToolbarAction(_ action: MacNoteEditorToolbarAction, on tv: AppleNotesNSTextView) {
            tv.window?.makeFirstResponder(tv)
            let ns = tv.string as NSString
            let sel = tv.selectedRange()
            let safeLoc = min(sel.location, ns.length)

            switch action {
            case .toggleChecklist:
                if ns.length == 0 {
                    tv.insertText("○ ", replacementRange: NSRange(location: 0, length: 0))
                    return
                }
                let lineRange = ns.lineRange(for: NSRange(location: safeLoc, length: 0))
                let lineStr = ns.substring(with: lineRange)
                if lineStr.hasPrefix("○ ") {
                    let r = NSRange(location: lineRange.location, length: ("○ " as NSString).length)
                    if tv.shouldChangeText(in: r, replacementString: "") {
                        tv.replaceCharacters(in: r, with: "")
                        tv.didChangeText()
                    }
                } else if lineStr.hasPrefix("◉ ") {
                    let r = NSRange(location: lineRange.location, length: ("◉ " as NSString).length)
                    if tv.shouldChangeText(in: r, replacementString: "") {
                        tv.replaceCharacters(in: r, with: "")
                        tv.didChangeText()
                    }
                } else {
                    tv.insertText("○ ", replacementRange: NSRange(location: lineRange.location, length: 0))
                }

            case .applyLinePrefix(let prefix):
                if ns.length == 0 {
                    tv.insertText(prefix, replacementRange: NSRange(location: 0, length: 0))
                    return
                }
                let lineRange = ns.lineRange(for: NSRange(location: safeLoc, length: 0))
                let lineStr = ns.substring(with: lineRange)
                if lineStr.hasPrefix(prefix) {
                    let r = NSRange(location: lineRange.location, length: (prefix as NSString).length)
                    if tv.shouldChangeText(in: r, replacementString: "") {
                        tv.replaceCharacters(in: r, with: "")
                        tv.didChangeText()
                    }
                } else {
                    var existingPrefixLen = 0
                    for candidate in ["### ", "## ", "# ", "• "] where lineStr.hasPrefix(candidate) {
                        existingPrefixLen = (candidate as NSString).length
                        break
                    }
                    let replaceRange = NSRange(location: lineRange.location, length: existingPrefixLen)
                    if tv.shouldChangeText(in: replaceRange, replacementString: prefix) {
                        tv.replaceCharacters(in: replaceRange, with: prefix)
                        tv.didChangeText()
                    }
                }

            case .wrapSelection(let prefix, let suffix, let placeholder):
                if sel.length > 0 && sel.location + sel.length <= ns.length {
                    let current = ns.substring(with: sel)
                    tv.insertText(prefix + current + suffix, replacementRange: sel)
                } else {
                    let inserted = prefix + placeholder + suffix
                    tv.insertText(inserted, replacementRange: NSRange(location: safeLoc, length: 0))
                    let selectStart = safeLoc + (prefix as NSString).length
                    let selectLen = (placeholder as NSString).length
                    tv.setSelectedRange(NSRange(location: selectStart, length: selectLen))
                }

            case .insertInlineText(let snippet):
                let needsSpace = safeLoc > 0
                    && !snippet.hasPrefix("\n")
                    && !snippet.hasPrefix(" ")
                    && ns.substring(with: NSRange(location: safeLoc - 1, length: 1)) != " "
                    && ns.substring(with: NSRange(location: safeLoc - 1, length: 1)) != "\n"
                let payload = (needsSpace ? " " : "") + snippet
                tv.typingAttributes = baseTypingAttributes
                tv.insertText(payload, replacementRange: NSRange(location: safeLoc, length: min(sel.length, ns.length - safeLoc)))

            case .insertInlineLink(let displayTitle, let target):
                let cleanTitle = displayTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cleanTitle.isEmpty, let encodedURL = target.encodedAttributeURL(), let storage = tv.textStorage else { return }
                let safeInsertLoc = CurioNoteRichTextAttributedCodec.safeSplitLocation(in: storage, proposedUTF16Location: safeLoc)
                let needsLeadingSpace = safeInsertLoc > 0
                    && (storage.string as NSString).substring(with: NSRange(location: safeInsertLoc - 1, length: 1)) != " "
                    && (storage.string as NSString).substring(with: NSRange(location: safeInsertLoc - 1, length: 1)) != "\n"

                let composite = NSMutableAttributedString()
                if needsLeadingSpace {
                    composite.append(NSAttributedString(string: " ", attributes: baseTypingAttributes))
                }
                var linkAttrs = baseTypingAttributes
                linkAttrs[.font] = NSFont.systemFont(ofSize: 15, weight: .medium)
                linkAttrs[.foregroundColor] = NSColor.systemBlue
                linkAttrs[CurioNoteRichTextAttributedCodec.linkTargetAttributeKey] = encodedURL
                linkAttrs[.link] = encodedURL
                composite.append(NSAttributedString(string: cleanTitle, attributes: linkAttrs))
                composite.append(NSAttributedString(string: " ", attributes: baseTypingAttributes))

                let replaceLen = (safeInsertLoc == safeLoc) ? min(sel.length, storage.length - safeInsertLoc) : 0
                let replaceRange = NSRange(location: safeInsertLoc, length: replaceLen)
                storage.replaceCharacters(in: replaceRange, with: composite)
                let newCursor = safeInsertLoc + composite.length
                tv.setSelectedRange(NSRange(location: newCursor, length: 0))
                tv.typingAttributes = baseTypingAttributes
                tv.didChangeText()

            case .insertBlock(let kind):
                guard let storage = tv.textStorage else { return }
                let parts = CurioNoteRichTextAttributedCodec.splitMarkdown(from: storage, at: safeLoc)
                parent.onInsertVisualBlock(parts.before, parts.after, kind)

            case .toggleTag:
                break
            }
        }

        func recalculateHeight(for tv: NSTextView) {
            guard let lm = tv.layoutManager, let tc = tv.textContainer else { return }
            lm.ensureLayout(for: tc)
            let used = lm.usedRect(for: tc).height
            let minH = parent.minimumMeasuredHeight
            let pad: CGFloat = minH >= 200 ? 48 : 10
            let target = max(minH, ceil(used) + pad)
            if abs(parent.dynamicHeight - target) > 2 {
                DispatchQueue.main.async {
                    self.parent.dynamicHeight = target
                }
            }
        }

        func applyTypography(to tv: NSTextView) {
            guard !tv.hasMarkedText(), let storage = tv.textStorage else { return }
            let fullNS = storage.string as NSString
            let fullRange = NSRange(location: 0, length: fullNS.length)
            let baseAttrs = baseTypingAttributes
            tv.typingAttributes = baseAttrs

            guard fullRange.length > 0 else { return }

            // Preserve all display-only inline link ranges across typography passes
            let preservedLinks = CurioNoteRichTextAttributedCodec.extractLinkRanges(from: storage)

            storage.beginEditing()
            storage.setAttributes(baseAttrs, range: fullRange)

            var index = 0
            while index < fullNS.length {
                let lineRange = fullNS.lineRange(for: NSRange(location: index, length: 0))
                let line = fullNS.substring(with: lineRange)
                let trimmed = line.trimmingCharacters(in: .whitespaces)

                if trimmed.hasPrefix("# ") {
                    storage.addAttribute(.font, value: NSFont.systemFont(ofSize: 19, weight: .semibold), range: lineRange)
                    let hashRange = (line as NSString).range(of: "# ")
                    if hashRange.location != NSNotFound {
                        storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: NSRange(location: lineRange.location + hashRange.location, length: hashRange.length))
                    }
                } else if trimmed.hasPrefix("## ") {
                    storage.addAttribute(.font, value: NSFont.systemFont(ofSize: 16.5, weight: .medium), range: lineRange)
                    let hashRange = (line as NSString).range(of: "## ")
                    if hashRange.location != NSNotFound {
                        storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: NSRange(location: lineRange.location + hashRange.location, length: hashRange.length))
                    }
                } else if trimmed.hasPrefix("### ") {
                    storage.addAttribute(.font, value: NSFont.systemFont(ofSize: 15.5, weight: .medium), range: lineRange)
                    let hashRange = (line as NSString).range(of: "### ")
                    if hashRange.location != NSNotFound {
                        storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: NSRange(location: lineRange.location + hashRange.location, length: hashRange.length))
                    }
                } else if trimmed.hasPrefix("◉ ") || trimmed.hasPrefix("- [x] ") || trimmed.hasPrefix("- [X] ") {
                    storage.addAttributes(
                        [
                            .foregroundColor: NSColor.secondaryLabelColor,
                            .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                            .strikethroughColor: NSColor.tertiaryLabelColor
                        ],
                        range: lineRange
                    )
                    let marker = trimmed.hasPrefix("◉ ") ? "◉" : "- [x]"
                    let mRange = (line as NSString).range(of: marker, options: .caseInsensitive)
                    if mRange.location != NSNotFound {
                        let absMarker = NSRange(location: lineRange.location + mRange.location, length: mRange.length)
                        storage.addAttributes(
                            [
                                .foregroundColor: NSColor.systemOrange,
                                .font: NSFont.systemFont(ofSize: 16, weight: .semibold),
                                .strikethroughStyle: 0
                            ],
                            range: absMarker
                        )
                    }
                } else if trimmed.hasPrefix("○ ") || trimmed.hasPrefix("- [ ] ") {
                    let marker = trimmed.hasPrefix("○ ") ? "○" : "- [ ]"
                    let mRange = (line as NSString).range(of: marker)
                    if mRange.location != NSNotFound {
                        let absMarker = NSRange(location: lineRange.location + mRange.location, length: mRange.length)
                        storage.addAttributes(
                            [
                                .foregroundColor: NSColor.secondaryLabelColor,
                                .font: NSFont.systemFont(ofSize: 16, weight: .medium)
                            ],
                            range: absMarker
                        )
                    }
                }

                index = NSMaxRange(lineRange)
            }

            // Re-apply full-element blue link styling across every preserved link range
            for item in preservedLinks where NSMaxRange(item.range) <= fullNS.length {
                let currentFont = (storage.attribute(.font, at: item.range.location, effectiveRange: nil) as? NSFont)
                    ?? NSFont.systemFont(ofSize: 15, weight: .medium)
                let linkFont = NSFont.systemFont(ofSize: currentFont.pointSize, weight: .medium)
                storage.addAttributes(
                    [
                        CurioNoteRichTextAttributedCodec.linkTargetAttributeKey: item.url,
                        .link: item.url,
                        .foregroundColor: NSColor.systemBlue,
                        .font: linkFont
                    ],
                    range: item.range
                )
            }

            storage.endEditing()
        }
    }
}
