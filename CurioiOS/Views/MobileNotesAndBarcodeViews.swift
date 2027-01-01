@preconcurrency import AVFoundation
import CurioCore
import PhotosUI
import SwiftUI
import TipKit
import UIKit
import Vision

// MARK: - 1. Barcode Studio Request

public struct MobileBarcodeStudioRequest: Identifiable {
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
    public var preferredCollectionID: UUID?
    public var onApplyPayload: ((String, BarcodeSymbologyKind) -> Void)?

    public init(
        initialTab: Tab = .scan,
        initialTitle: String = "",
        initialPayload: String = "",
        initialSymbology: BarcodeSymbologyKind = .auto,
        targetLabel: String? = nil,
        preferredCollectionID: UUID? = nil,
        onApplyPayload: ((String, BarcodeSymbologyKind) -> Void)? = nil
    ) {
        self.initialTab = initialTab
        self.initialTitle = initialTitle
        self.initialPayload = initialPayload
        self.initialSymbology = initialSymbology
        self.targetLabel = targetLabel
        self.preferredCollectionID = preferredCollectionID
        self.onApplyPayload = onApplyPayload
    }
}

// MARK: - 2. MobileWorkspaceStore Notes & Barcode Studio Support

extension MobileWorkspaceStore {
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

    public func openNoteContainerOnPad(_ container: CollectionSchema) {
        selectedTab = 0
        selectedCollectionID = container.id
        selectedDocumentID = documents(in: container.id).first?.id
    }

    public func openNoteContainerOnPhone(_ container: CollectionSchema) {
        selectedTab = CurioMobileTab.notes
        selectedCollectionID = container.id
        notesTabNavPath = [.collection(container.id)]
    }

    @discardableResult
    public func createAndOpenNewNote(
        in containerID: UUID? = nil,
        isSplitView: Bool,
        title: String = "",
        bodyMarkdown: String = "",
        tags: [String] = [],
        linkedDocumentIDs: [UUID] = []
    ) -> DocumentRecord? {
        let resolvedID: UUID? = {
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
            let note = try coreStore.createNote(
                in: resolvedID,
                title: title,
                bodyMarkdown: bodyMarkdown,
                tags: tags,
                explicitLinkedDocumentIDs: linkedDocumentIDs
            )
            coreStore.registerEphemeralNewNote(note.id)
            privacyRefreshRevision &+= 1
            scheduleWidgetSnapshotRefresh()
            selectedCollectionID = note.collectionID
            selectedDocumentID = note.id
            if isSplitView {
                selectedTab = CurioMobileTab.home
            } else if isOnboardingTutorialActive {
                selectedTab = CurioMobileTab.home
                homeNavPath = [.collection(note.collectionID), .document(note.id)]
            } else {
                selectedTab = CurioMobileTab.notes
                notesTabNavPath = [.collection(note.collectionID), .document(note.id)]
            }
            return note
        } catch {
            showToast(error.localizedDescription)
            return nil
        }
    }

    public func cleanupExitedEphemeralNoteIfNeeded(
        _ noteID: UUID,
        collectionID: UUID,
        isRegularWidth: Bool
    ) {
        let stillOpenInNavStack = homeNavPath.contains(.document(noteID))
            || collectionsTabNavPath.contains(.document(noteID))
            || notesTabNavPath.contains(.document(noteID))
        let stillOpenInSplitDetail = isRegularWidth
            && homeNavPath.isEmpty
            && (selectedTab == CurioMobileTab.home || selectedTab == CurioMobileTab.padAllPinned)
            && selectedCollectionID == collectionID
            && selectedDocumentID == noteID
        guard !stillOpenInNavStack && !stillOpenInSplitDetail else { return }

        if coreStore.discardEphemeralNoteIfEmpty(noteID) {
            if selectedDocumentID == noteID {
                selectedDocumentID = isRegularWidth ? documents(in: collectionID).first?.id : nil
            }
            privacyRefreshRevision &+= 1
            scheduleWidgetSnapshotRefresh()
        }
    }

    public func createAndOpenLinkedNote(
        for targetDoc: DocumentRecord,
        isSplitView: Bool,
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
        privacyRefreshRevision &+= 1
        scheduleWidgetSnapshotRefresh()
        selectedCollectionID = created.collectionID
        selectedDocumentID = created.id
        if !isSplitView {
            collectionsNavPath.append(.document(created.id))
        }
        notifyTutorialLinkedNoteCreated(noteID: created.id, targetDocumentID: targetDoc.id)
    }

    public func openBarcodeStudio(
        tab: MobileBarcodeStudioRequest.Tab = .scan,
        title: String = "",
        payload: String = "",
        symbology: BarcodeSymbologyKind = .auto,
        targetLabel: String? = nil,
        preferredCollectionID: UUID? = nil,
        onApply: ((String, BarcodeSymbologyKind) -> Void)? = nil
    ) {
        performAfterAppUnlockIfNeeded { [weak self] in
            CurioTipKitCoordinator.markBarcodeStudioUsed()
            self?.barcodeStudioRequest = MobileBarcodeStudioRequest(
                initialTab: tab,
                initialTitle: title,
                initialPayload: payload,
                initialSymbology: symbology,
                targetLabel: targetLabel,
                preferredCollectionID: preferredCollectionID,
                onApplyPayload: onApply
            )
        }
    }
}

// MARK: - 3. Shared Liquid Glass Top-Bar `+` Create Menu & Notes Sidebar Sections

struct MobileSidebarPlusCreateMenu: View {
    @Bindable var store: MobileWorkspaceStore
    var isSplitView: Bool
    var onNewCollection: () -> Void
    var onNewDocumentInCollection: (UUID) -> Void
    var onNewNotebook: () -> Void

    @State private var showCollectionDestinationSheet: Bool = false

    var body: some View {
        let unlockedCollections = store.collections.filter {
            $0.containerKind == .collection && store.isCollectionAccessible($0)
        }

        Menu {
            Button(action: onNewCollection) {
                Label("New Collection…", systemImage: "folder.badge.plus")
            }

            Button {
                if unlockedCollections.isEmpty {
                    onNewCollection()
                } else if unlockedCollections.count == 1, let single = unlockedCollections.first {
                    onNewDocumentInCollection(single.id)
                } else {
                    showCollectionDestinationSheet = true
                }
            } label: {
                Label("New Document…", systemImage: "doc.badge.plus")
            }

            Divider()

            Button(action: onNewNotebook) {
                Label("New Notebook…", systemImage: "book.pages")
            }

            Button {
                _ = store.createAndOpenNewNote(
                    in: store.quickNotesCollection?.id,
                    isSplitView: isSplitView
                )
            } label: {
                Label("New Quick Note", systemImage: "square.and.pencil")
            }

            Button {
                if let wcID = store.ensureWebClipsCollectionID() {
                    onNewDocumentInCollection(wcID)
                }
            } label: {
                Label("New Web Clip…", systemImage: "globe")
            }

            Divider()

            Button {
                store.openBarcodeStudio(tab: .scan)
            } label: {
                Label("Scan Barcode", systemImage: "barcode.viewfinder")
            }

            Button {
                store.openBarcodeStudio(tab: .generate)
            } label: {
                Label("Create Barcode", systemImage: "qrcode")
            }
        } label: {
            CurioAppleToolbarIcon("plus")
        }
        .accessibilityLabel("Create New")
        .sheet(isPresented: $showCollectionDestinationSheet) {
            MobileCollectionDestinationSheet(
                store: store,
                navigationTitle: "Select Collection",
                onCreateCollection: onNewCollection
            ) { selectedCol in
                onNewDocumentInCollection(selectedCol.id)
            }
        }
    }
}

struct PadSidebarNotesSectionView: View {
    @Bindable var store: MobileWorkspaceStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isExpanded: Bool = true
    @State private var editingNotebook: CollectionSchema?

    var body: some View {
        let qn = store.quickNotesCollection
        let notebooks = store.userNotebooks

        Section {
            if isExpanded {
                if let qn {
                    padNoteContainerRow(qn, isQuickNotes: true)
                }
                ForEach(notebooks) { nb in
                    padNoteContainerRow(nb, isQuickNotes: false)
                }
            }
        } header: {
            CurioMobileCollapsibleSectionHeader("Notes", isExpanded: $isExpanded)
                .padding(.leading, 6)
        }
        .textCase(nil)
        .sheet(item: $editingNotebook) { nb in
            MobileNotebookEditorSheet(store: store, existingNotebook: nb)
        }
    }

    private func padNoteContainerRow(_ container: CollectionSchema, isQuickNotes: Bool) -> some View {
        let isSelected = !store.showingPadWorkspaceHome && store.selectedTab == 0 && store.selectedCollectionID == container.id
        let count = store.documents(in: container.id).count

        return Button {
            CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                store.showingPadWorkspaceHome = false
                store.openNoteContainerOnPad(container)
            }
        } label: {
            HStack(spacing: 11) {
                CurioMobileBadgeIcon(
                    systemName: isQuickNotes ? "bolt.horizontal.fill" : container.iconName,
                    colorHex: container.accentHex,
                    size: 26
                )
                Text(container.name)
                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 6)
                let notebookUnlocked = store.coreStore.isCollectionUnlocked(container)
                if container.isLocked {
                    CurioVaultPadlockIcon(isUnlocked: notebookUnlocked, failedAttemptCount: store.passphraseFailureRevision)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if (!container.isLocked || notebookUnlocked) && count > 0 {
                    Text("\(count)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                CurioAppleDisclosureChevron(isSelected: isSelected)
            }
            .padding(.leading, 6)
            .padding(.trailing, 4)
            .padding(.vertical, 3.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(CurioMobileInteractiveRowButtonStyle(cornerRadius: 11, showsHoverFill: !isSelected))
        .listRowBackground(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.15) : Color.clear)
                .padding(.vertical, 1)
        )
        .contextMenu {
            Button {
                _ = store.createAndOpenNewNote(in: container.id, isSplitView: true)
            } label: {
                Label("New Note", systemImage: "square.and.pencil")
            }
            if !isQuickNotes {
                Button {
                    editingNotebook = container
                } label: {
                    Label("Edit Notebook", systemImage: "pencil")
                }
                Button {
                    store.requestDeleteCollectionConfirmation(container.id)
                } label: {
                    Label("Delete Notebook", systemImage: "trash")
                }
                .tint(.red)
            }
        }
    }
}

// MARK: - 4. iPhone Collections Home Notes Section & Separate Tools Sections

struct PadSidebarToolsSectionView: View {
    @Bindable var store: MobileWorkspaceStore
    @State private var isExpanded: Bool = true

    var body: some View {
        Section {
            if isExpanded {
                Button {
                    store.openBarcodeStudio(tab: .scan)
                } label: {
                    HStack(spacing: 11) {
                        CurioMobileBadgeIcon(systemName: "barcode.viewfinder", colorHex: CurioSemanticAccentHex.barcodeStudio, size: 26)
                        Text("Barcode Studio")
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                        Spacer(minLength: 6)
                        CurioAppleDisclosureChevron()
                    }
                    .padding(.leading, 6)
                    .padding(.trailing, 4)
                    .padding(.vertical, 3.5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(CurioMobileInteractiveRowButtonStyle(cornerRadius: 11))
            }
        } header: {
            CurioMobileCollapsibleSectionHeader("Tools", isExpanded: $isExpanded)
                .padding(.leading, 6)
        }
        .textCase(nil)
    }
}

struct PhoneToolsSectionView: View {
    @Bindable var store: MobileWorkspaceStore
    @State private var isExpanded: Bool = true

    var body: some View {
        Section {
            if isExpanded {
                Button {
                    store.openBarcodeStudio(tab: .scan)
                } label: {
                    HStack(spacing: 11) {
                        CurioMobileBadgeIcon(systemName: "barcode.viewfinder", colorHex: CurioSemanticAccentHex.barcodeStudio, size: 28)
                        Text("Barcode Studio")
                            .font(.body)
                            .foregroundStyle(.primary)
                        Spacer(minLength: 8)
                        CurioAppleDisclosureChevron()
                    }
                    .padding(.leading, 2)
                    .padding(.vertical, 1)
                    .contentShape(Rectangle())
                }
                .buttonStyle(CurioMobileInteractiveRowButtonStyle())
                .listRowInsets(EdgeInsets(top: 7, leading: 14, bottom: 7, trailing: 14))
            }
        } header: {
            CurioMobileCollapsibleSectionHeader("Tools", isExpanded: $isExpanded)
        }
        .textCase(nil)
    }
}

struct PhoneNotesAndToolsSectionView: View {
    @Bindable var store: MobileWorkspaceStore
    @State private var isExpanded: Bool = true
    @State private var editingNotebook: CollectionSchema?

    var body: some View {
        let qn = store.quickNotesCollection
        let notebooks = store.userNotebooks

        Section {
            if isExpanded {
                if let qn {
                    phoneNoteRow(qn, isQuickNotes: true)
                }
                ForEach(notebooks) { nb in
                    phoneNoteRow(nb, isQuickNotes: false)
                }
            }
        } header: {
            CurioMobileCollapsibleSectionHeader("Notes", isExpanded: $isExpanded)
        }
        .textCase(nil)
        .sheet(item: $editingNotebook) { nb in
            MobileNotebookEditorSheet(store: store, existingNotebook: nb)
        }
    }

    private func phoneNoteRow(_ container: CollectionSchema, isQuickNotes: Bool) -> some View {
        let count = store.documents(in: container.id).count
        return Button {
            store.openNoteContainerOnPhone(container)
        } label: {
            HStack(spacing: 11) {
                CurioMobileBadgeIcon(
                    systemName: isQuickNotes ? "bolt.horizontal.fill" : container.iconName,
                    colorHex: container.accentHex,
                    size: 28
                )
                Text(container.name)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text("\(count)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                CurioAppleDisclosureChevron()
            }
            .padding(.leading, 2)
            .padding(.vertical, 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(CurioMobileInteractiveRowButtonStyle())
        .listRowInsets(EdgeInsets(top: 7, leading: 14, bottom: 7, trailing: 14))
        .contextMenu {
            Button {
                _ = store.createAndOpenNewNote(in: container.id, isSplitView: false)
            } label: {
                Label("New Note", systemImage: "square.and.pencil")
            }
            if !isQuickNotes {
                Button {
                    editingNotebook = container
                } label: {
                    Label("Edit Notebook", systemImage: "pencil")
                }
                Button {
                    store.requestDeleteCollectionConfirmation(container.id)
                } label: {
                    Label("Delete Notebook", systemImage: "trash")
                }
                .tint(.red)
            }
        }
    }
}

// MARK: - 5. Mobile Notebook Create / Edit Sheet

public struct MobileNotebookEditorSheet: View {
    @Bindable var store: MobileWorkspaceStore
    public let existingNotebook: CollectionSchema?

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var subtitle: String
    @State private var iconName: String
    @State private var accentHex: String
    @State private var isLocked: Bool

    private let icons = ["book.pages", "note.text", "checklist", "lightbulb", "bookmark", "graduationcap", "terminal", "archivebox"]

    public init(store: MobileWorkspaceStore, existingNotebook: CollectionSchema?) {
        self.store = store
        self.existingNotebook = existingNotebook
        self._name = State(initialValue: existingNotebook?.name ?? "")
        self._subtitle = State(initialValue: existingNotebook?.subtitle ?? "")
        self._iconName = State(initialValue: existingNotebook?.iconName ?? "book.pages")
        self._accentHex = State(initialValue: existingNotebook?.accentHex ?? "#007AFF")
        self._isLocked = State(initialValue: existingNotebook?.isLocked ?? false)
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Notebook Name", text: $name)
                    TextField("Description", text: $subtitle)
                }

                Section {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 12) {
                        ForEach(icons, id: \.self) { icon in
                            Button {
                                iconName = icon
                            } label: {
                                Image(systemName: icon)
                                    .font(.headline)
                                    .foregroundStyle(iconName == icon ? .white : .primary)
                                    .frame(width: 40, height: 40)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(iconName == icon ? Color(hex: accentHex) : Color.primary.opacity(0.08))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(CurioCollectionIcons.swatches, id: \.hex) { swatch in
                                let isSelected = accentHex.caseInsensitiveCompare(swatch.hex) == .orderedSame
                                Button {
                                    accentHex = swatch.hex
                                } label: {
                                    ZStack {
                                        Circle()
                                            .fill(Color(hex: swatch.hex))
                                            .frame(width: 30, height: 30)
                                        if isSelected {
                                            Image(systemName: "checkmark")
                                                .font(.caption.weight(.bold))
                                                .foregroundStyle(swatch.hex.uppercased() == "#FFCC00" ? Color.black.opacity(0.82) : .white)
                                        }
                                    }
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Accent color \(swatch.name)")
                                .accessibilityAddTraits(isSelected ? .isSelected : [])
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 2)
                    }
                    .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 26)
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                } header: {
                    CurioMobileSectionHeader("Appearance")
                }
                .textCase(nil)

                if existingNotebook == nil {
                    Section {
                        Toggle("Protect with Face ID & Encryption", isOn: $isLocked)
                    }
                }
            }
            .curioMobileListEdgeBlur()
            .scrollDismissesKeyboard(.interactively)
            .curioDismissKeyboardOnTapOutside()
            .navigationTitle(existingNotebook == nil ? "New Notebook" : "Edit Notebook")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { CurioAppleToolbarIcon("xmark") }
                        .accessibilityLabel("Cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveNotebook() }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func saveNotebook() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if var existing = existingNotebook {
            existing.name = trimmed
            existing.subtitle = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
            existing.iconName = iconName
            existing.accentHex = accentHex
            existing.updatedAt = Date()
            try? store.coreStore.updateCollection(existing)
        } else if let created = try? store.coreStore.createNotebook(
            name: trimmed,
            subtitle: subtitle,
            iconName: iconName,
            accentHex: accentHex,
            isLocked: isLocked
        ) {
            store.selectedCollectionID = created.id
        }
        store.privacyRefreshRevision &+= 1
        dismiss()
    }
}

// MARK: - 6. Unified iOS / iPadOS Apple Notes Writing Space (`MobileNoteCanvasDetailView`)

enum MobileNoteToolbarCommandAction {
    case toggleTag(String)
    case presentTagEditor
}

struct MobileNoteToolbarCommandPayload {
    let noteID: UUID
    let action: MobileNoteToolbarCommandAction
}

extension Notification.Name {
    static let curioMobileNoteToolbarCommand = Notification.Name("curio.mobile.noteToolbarCommand")
}

public struct MobileNoteCanvasDetailView: View {
    @Bindable var store: MobileWorkspaceStore
    public let note: DocumentRecord
    public let container: CollectionSchema

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @FocusState private var isTitleFocused: Bool
    @State private var titleDraft: String = ""
    @State private var isTitleManuallyCustomized: Bool = false
    @State private var bodyDraft: String = ""
    @State private var lastPersistedBody: String = ""
    @State private var craftBlocks: [CurioCraftNoteBlock] = [CurioCraftNoteBlock(kind: .paragraph(""))]
    @State private var activeBlockID: UUID?
    @State private var focusTriggerSerial: Int = 0
    @State private var pendingAction: (id: UUID, action: MobileNoteEditorAction)?
    @State private var tagsDraft: [String] = []
    @State private var showLinkPickerSheet: Bool = false
    @State private var showEmbedCollectionViewSheet: Bool = false
    @State private var showWebClipPickerSheet: Bool = false
    @State private var showWebURLSheet: Bool = false
    @State private var showTagPickerSheet: Bool = false
    @State private var showNoteImagePicker: Bool = false
    @State private var showNoteCoverPicker: Bool = false
    @State private var pickedNoteImageItem: PhotosPickerItem?
    @State private var pickedNoteCoverItem: PhotosPickerItem?
    @State private var copiedCodeBlockID: UUID?
    @State private var checklistBounceCount: Int = 0
    @State private var isNoteKeyboardVisible: Bool = false
    @State private var isNoteToolsExpanded: Bool = false
    @Namespace private var noteToolsGlassNamespace
    @State private var documentInsertMode: MobileNoteDocumentInsertMode = .inlineLink
    @State private var pendingPromotionAnalysis: CurioNoteSelectionAnalysis?
    @State private var loadedNoteID: UUID?
    @State private var debounceTask: Task<Void, Never>?

    public init(store: MobileWorkspaceStore, note: DocumentRecord, container: CollectionSchema) {
        self.store = store
        self.note = note
        self.container = container
    }

    @MainActor
    public static func toggleNoteTag(_ raw: String, for note: DocumentRecord, in store: MobileWorkspaceStore) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard !trimmed.isEmpty else { return }
        if store.selectedDocumentID == note.id || store.collectionsNavPath.contains(.document(note.id)) {
            NotificationCenter.default.post(
                name: .curioMobileNoteToolbarCommand,
                object: MobileNoteToolbarCommandPayload(noteID: note.id, action: .toggleTag(trimmed))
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
        store.privacyRefreshRevision &+= 1
        store.scheduleWidgetSnapshotRefresh()
    }

    @MainActor
    public static func requestPresentTagEditor(for noteID: UUID) {
        NotificationCenter.default.post(
            name: .curioMobileNoteToolbarCommand,
            object: MobileNoteToolbarCommandPayload(noteID: noteID, action: .presentTagEditor)
        )
    }

    private var formattedTimestampLine: String {
        let latest = store.documentsByID[note.id] ?? note
        let dateStr = latest.updatedAt.formatted(date: .long, time: .shortened)
        let checklist = CurioNoteMarkdownEngine.checklistStats(in: bodyDraft)
        if checklist.hasItems {
            return "\(dateStr) — \(checklist.completed) of \(checklist.total) checked"
        }
        return dateStr
    }

    public var body: some View {
        let mentions = store.coreStore.resolveNoteMentions(in: bodyDraft).filter {
            !$0.displayTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        let sidePadding: CGFloat = horizontalSizeClass == .regular ? 32 : 20

        GeometryReader { viewport in
            let maxColWidth = min(max(120, viewport.size.width), horizontalSizeClass == .regular ? 740 : viewport.size.width)
            let innerContentWidth = max(100, maxColWidth - (sidePadding * 2))

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    CurioNativeGuidedTourNoteCanvasTipView(
                        insets: EdgeInsets(top: 10, leading: 0, bottom: 8, trailing: 0)
                    ) {
                        store.guidedTourOpenBarcodeStudio()
                    }

                    MobileNoteCoverBannerView(
                        store: store,
                        note: note,
                        onPickReplacementCover: { showNoteCoverPicker = true }
                    )
                    .padding(.top, 8)
                    .padding(.bottom, 4)

                    Text(formattedTimestampLine)
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 6)
                        .padding(.bottom, 14)

                    TextField("New Note", text: $titleDraft, axis: .vertical)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.primary)
                        .focused($isTitleFocused)
                        .submitLabel(.next)
                        .onChange(of: titleDraft) { _, newValue in
                            if newValue.contains("\n") {
                                titleDraft = newValue.replacingOccurrences(of: "\n", with: " ")
                                isTitleFocused = false
                                if let firstFlow = craftBlocks.first(where: \.isTextBearing)?.id {
                                    activeBlockID = firstFlow
                                    focusTriggerSerial &+= 1
                                }
                            }
                            let trimmed = titleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                            let derived = CurioNoteTitleEngine.deriveTitle(fromBodyMarkdown: bodyDraft)
                            if trimmed.isEmpty {
                                isTitleManuallyCustomized = false
                            } else if trimmed != derived {
                                isTitleManuallyCustomized = true
                            }
                            scheduleSave()
                        }
                        .onChange(of: isTitleFocused) { _, focused in
                            if !focused && !isTitleManuallyCustomized && titleDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                titleDraft = CurioNoteTitleEngine.deriveTitle(fromBodyMarkdown: bodyDraft)
                            }
                        }
                        .frame(width: innerContentWidth, alignment: .leading)
                        .padding(.bottom, (!tagsDraft.isEmpty || !mentions.isEmpty) ? 10 : 12)

                    if !tagsDraft.isEmpty || !mentions.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(mentions) { mention in
                                    mobileLinkedDocPill(mention)
                                }
                                ForEach(tagsDraft, id: \.self) { tag in
                                    mobileTagPill(tag)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .frame(width: innerContentWidth, alignment: .leading)
                        .curioSmoothScrollFade(axes: .horizontal, fadeLength: 24)
                        .padding(.bottom, 12)
                    }

                    MobileNoteRichAttachmentsView(
                        store: store,
                        note: note,
                        bodyMarkdown: bodyDraft
                    )
                    .frame(width: innerContentWidth, alignment: .leading)
                    .padding(.bottom, 12)

                    MobileCraftBlockCanvasView(
                        store: store,
                        note: note,
                        blocks: $craftBlocks,
                        activeBlockID: $activeBlockID,
                        pendingAction: $pendingAction,
                        externalFocusTrigger: focusTriggerSerial,
                        onBlocksChanged: {
                            syncMarkdownFromBlocks()
                        },
                        onPersistNow: {
                            persistNow()
                        },
                        onOpenDocument: { targetID in
                            navigateToDocument(targetID)
                        },
                        onOpenCollection: { collectionID in
                            store.selectedCollectionID = collectionID
                            if horizontalSizeClass != .regular {
                                store.collectionsNavPath.append(.collection(collectionID))
                            }
                        },
                        onOpenInlineLink: { target, visibleTitle in
                            handleActivatedInlineLink(target: target, visibleTitle: visibleTitle)
                        },
                        onRequestDocPicker: { mode in
                            documentInsertMode = mode
                            showLinkPickerSheet = true
                        },
                        onRequestEmbedCollectionView: {
                            showEmbedCollectionViewSheet = true
                        },
                        onRequestPromoteBlock: { analysis in
                            pendingPromotionAnalysis = analysis
                        }
                    )
                    .frame(width: innerContentWidth, alignment: .leading)

                    Color.clear
                        .frame(width: innerContentWidth)
                        .frame(minHeight: 220)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if isNoteKeyboardVisible || isTitleFocused {
                                isTitleFocused = false
                                CurioMobileKeyboardDismisser.dismiss()
                            } else {
                                let targetID = ensureTrailingParagraph()
                                activeBlockID = targetID
                                focusTriggerSerial &+= 1
                            }
                        }
                }
                .padding(.horizontal, sidePadding)
                .padding(.bottom, 84)
                .frame(width: maxColWidth, alignment: .leading)
                .frame(width: viewport.size.width, alignment: .center)
                .curioDismissKeyboardOnTapOutside()
            }
            .scrollDismissesKeyboard(.interactively)
            .curioMobileFluidScroll(axes: .vertical, edgeFadeLength: 28)
            .background(
                Color(.systemBackground)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        isTitleFocused = false
                        CurioMobileKeyboardDismisser.dismiss()
                    }
            )
            .overlay(alignment: .bottomTrailing) {
                if horizontalSizeClass != .regular {
                    floatingExpandableNoteToolsButton
                        .curioKeepKeyboardOpenRegion()
                        .padding(.trailing, 22)
                        .padding(.bottom, 10)
                }
            }
        }
        .toolbar {
            if horizontalSizeClass == .regular {
                ToolbarItem(placement: .principal) {
                    appleNotesFormattingCapsule
                        .curioKeepKeyboardOpenRegion()
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .curioMobileNoteToolbarCommand)) { output in
            guard let payload = output.object as? MobileNoteToolbarCommandPayload,
                  payload.noteID == note.id else {
                return
            }
            switch payload.action {
            case .toggleTag(let raw):
                let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
                guard !clean.isEmpty else { return }
                if tagsDraft.contains(where: { $0.caseInsensitiveCompare(clean) == .orderedSame }) {
                    tagsDraft.removeAll { $0.caseInsensitiveCompare(clean) == .orderedSame }
                } else {
                    tagsDraft.append(clean)
                }
                persistNow()
            case .presentTagEditor:
                showTagPickerSheet = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            withAnimation(reduceMotion ? .easeOut(duration: 0.14) : .snappy(duration: 0.20, extraBounce: 0)) {
                isNoteKeyboardVisible = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(reduceMotion ? .easeOut(duration: 0.14) : .snappy(duration: 0.20, extraBounce: 0)) {
                isNoteKeyboardVisible = false
            }
        }
        .onAppear {
            loadFromStore(force: true)
        }
        .onChange(of: note.id) { oldID, _ in
            let oldColID = store.documentsByID[oldID]?.collectionID ?? container.id
            let wasRegular = horizontalSizeClass == .regular
            persistNow()
            store.cleanupExitedEphemeralNoteIfNeeded(oldID, collectionID: oldColID, isRegularWidth: wasRegular)
            loadFromStore(force: true)
        }
        .onChange(of: (store.documentsByID[note.id] ?? note).updatedAt) { _, _ in
            let latest = store.documentsByID[note.id] ?? note
            let externalBody = store.coreStore.readNotePayload(for: latest).bodyMarkdown
            if externalBody != bodyDraft && bodyDraft == lastPersistedBody {
                loadFromStore(force: true)
            }
        }
        .onDisappear {
            persistNow()
            let exitedID = note.id
            let exitedColID = note.collectionID
            let wasRegular = horizontalSizeClass == .regular
            Task { @MainActor in
                store.cleanupExitedEphemeralNoteIfNeeded(exitedID, collectionID: exitedColID, isRegularWidth: wasRegular)
            }
        }
        .photosPicker(isPresented: $showNoteImagePicker, selection: $pickedNoteImageItem, matching: .images)
        .photosPicker(isPresented: $showNoteCoverPicker, selection: $pickedNoteCoverItem, matching: .images)
        .onChange(of: pickedNoteImageItem) { _, newItem in
            guard let newItem else { return }
            Task { @MainActor in
                if let data = try? await newItem.loadTransferable(type: Data.self) {
                    _ = try? store.coreStore.attachImageDataToNote(data, filename: "note-photo.jpg", noteID: note.id)
                }
                pickedNoteImageItem = nil
            }
        }
        .onChange(of: pickedNoteCoverItem) { _, newItem in
            guard let newItem else { return }
            Task { @MainActor in
                if let data = try? await newItem.loadTransferable(type: Data.self) {
                    _ = try? store.coreStore.attachNoteCoverImageData(data, filename: "note-cover.jpg", to: note.id)
                }
                pickedNoteCoverItem = nil
            }
        }
        .sheet(isPresented: $showLinkPickerSheet) {
            MobileNoteDocumentLinkPickerSheet(
                store: store,
                note: note,
                insertMode: $documentInsertMode,
                isPresented: $showLinkPickerSheet,
                onSendAction: { sendAction($0) }
            )
        }
        .sheet(isPresented: $showEmbedCollectionViewSheet) {
            MobileNoteEmbeddedCollectionViewPickerSheet(
                store: store,
                isPresented: $showEmbedCollectionViewSheet,
                onEmbedView: { ref in
                    sendAction(.insertBlock(.collectionView(ref)))
                }
            )
        }
        .sheet(isPresented: $showWebClipPickerSheet) {
            MobileNoteWebClipPickerSheet(store: store) { title, target in
                sendAction(.insertInlineLink(displayTitle: title, target: target))
            }
        }
        .sheet(isPresented: $showWebURLSheet) {
            MobileNoteWebURLLinkSheet { title, target in
                sendAction(.insertInlineLink(displayTitle: title, target: target))
            }
        }
        .sheet(isPresented: $showTagPickerSheet) {
            MobileNoteTagEditorSheet(
                tagsDraft: $tagsDraft,
                isPresented: $showTagPickerSheet,
                onPersist: { persistNow() }
            )
        }
        .sheet(item: $pendingPromotionAnalysis) { analysis in
            MobilePromoteNoteSelectionSheet(
                store: store,
                sourceNoteContainerID: note.collectionID,
                analysis: analysis,
                onPromoted: { result, shouldOpen in
                    applyPromotedSelectionBlocks(
                        paragraphID: analysis.slice.paragraphBlockID,
                        replacementKinds: result.replacementBlockKinds
                    )
                    persistNow()
                    if shouldOpen {
                        navigateToDocument(result.createdDocument.id)
                    }
                }
            )
        }
    }

    private func applyPromotedSelectionBlocks(
        paragraphID: UUID,
        replacementKinds: [CurioNoteCanvasBlock.Kind]
    ) {
        guard !replacementKinds.isEmpty else { return }
        let converted = replacementKinds.map {
            CurioCraftNoteBlock(kind: CurioCraftBlockEditorEngine.fromLegacyCanvasBlockKind($0))
        }
        if let idx = craftBlocks.firstIndex(where: { $0.id == paragraphID }) {
            craftBlocks.replaceSubrange(idx...idx, with: converted)
        } else {
            craftBlocks.append(contentsOf: converted)
        }
        CurioCraftBlockEditorEngine.renumberLists(&craftBlocks)
        syncMarkdownFromBlocks()
    }

    private func collapseNoteToolsAfter(_ work: () -> Void) {
        work()
        if isNoteToolsExpanded {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
                isNoteToolsExpanded = false
            }
        }
    }

    @ViewBuilder
    private func noteToolsControlItems(slotW: CGFloat, slotH: CGFloat, collapseOnSelect: Bool) -> some View {
        let latest = store.documentsByID[note.id] ?? note
        let currentCoverSize = latest.coverDisplaySize ?? .large
        let hasClipboardImage = UIPasteboard.general.hasImages
        let run: (() -> Void) -> Void = { action in
            if collapseOnSelect {
                collapseNoteToolsAfter(action)
            } else {
                action()
            }
        }

        Menu {
            Section("Text Style") {
                Button { run { sendAction(.applyLinePrefix("# ")) } } label: {
                    Label("Title", systemImage: "textformat.size.larger")
                }
                Button { run { sendAction(.applyLinePrefix("## ")) } } label: {
                    Label("Heading", systemImage: "textformat.size")
                }
                Button { run { sendAction(.applyLinePrefix("### ")) } } label: {
                    Label("Subheading", systemImage: "textformat.size.smaller")
                }
            }

            Section("Formatting & Lists") {
                Button { run { sendAction(.wrapSelection(prefix: "**", suffix: "**", placeholder: "bold")) } } label: {
                    Label("Bold", systemImage: "bold")
                }
                Button { run { sendAction(.applyLinePrefix("• ")) } } label: {
                    Label("Bulleted List", systemImage: "list.bullet")
                }
                Button { run { sendAction(.applyLinePrefix("1. ")) } } label: {
                    Label("Numbered List", systemImage: "list.number")
                }
                Button { run { sendAction(.wrapSelection(prefix: "`", suffix: "`", placeholder: "code")) } } label: {
                    Label("Monospaced", systemImage: "curlybraces")
                }
            }

            Section("Blocks & Dividers") {
                Button { run { sendAction(.applyLinePrefix(">> ")) } } label: {
                    Label("Toggle List", systemImage: "chevron.right.square")
                }
                Button { run { sendAction(.applyLinePrefix("! ")) } } label: {
                    Label("Callout", systemImage: "info.circle")
                }
                Button { run { sendAction(.insertBlock(.quoteBlock(""))) } } label: {
                    Label("Quote Block", systemImage: "text.quote")
                }
                Button { run { sendAction(.insertBlock(.codeBlock(language: "", code: ""))) } } label: {
                    Label("Code Block", systemImage: "chevron.left.forwardslash.chevron.right")
                }
                Button {
                    run {
                        documentInsertMode = .previewCard
                        showLinkPickerSheet = true
                    }
                } label: {
                    Label("Document Preview Card…", systemImage: "doc.richtext")
                }
                Button {
                    run { showEmbedCollectionViewSheet = true }
                } label: {
                    Label("Embedded Collection View…", systemImage: "tablecells")
                }
                Divider()
                Button { run { sendAction(.insertBlock(.divider(isThick: false))) } } label: {
                    Label("Thin Divider", systemImage: "minus")
                }
                Button { run { sendAction(.insertBlock(.divider(isThick: true))) } } label: {
                    Label("Thick Divider", systemImage: "equal")
                }
            }
        } label: {
            noteBarIcon("textformat", width: slotW, height: slotH)
        }
        .accessibilityLabel("Format Text")

        Button {
            CurioSymbolMicroMotion.fireLightImpact()
            run { sendAction(.toggleChecklist) }
        } label: {
            noteBarIcon("checklist", width: slotW, height: slotH)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Checklist")

        Menu {
            Section("Images & Cover") {
                Button { run { showNoteImagePicker = true } } label: {
                    Label("Image…", systemImage: "photo")
                }

                if hasClipboardImage {
                    Button {
                        run {
                            if let img = UIPasteboard.general.image,
                               let data = img.jpegData(compressionQuality: 0.9) {
                                _ = try? store.coreStore.attachImageDataToNote(data, filename: "pasted-image.jpg", noteID: note.id)
                            }
                        }
                    } label: {
                        Label("Paste Image", systemImage: "doc.on.clipboard")
                    }
                }

                Menu {
                    Button { run { showNoteCoverPicker = true } } label: {
                        Label(latest.coverBanner == nil ? "Choose Cover Photo…" : "Replace Cover…", systemImage: "photo")
                    }

                    if latest.coverBanner != nil {
                        Divider()
                        ForEach(NoteCoverDisplaySize.allCases) { sz in
                            Button {
                                run { try? store.coreStore.setNoteCoverDisplaySize(sz, for: note.id) }
                            } label: {
                                Label(sz.displayName, systemImage: currentCoverSize == sz ? "checkmark" : sz.symbolName)
                            }
                        }
                        Divider()
                        Button(role: .destructive) {
                            run { try? store.coreStore.removeNoteCover(for: note.id) }
                        } label: {
                            Label("Remove Cover", systemImage: "trash")
                        }
                    }
                } label: {
                    Label(latest.coverBanner == nil ? "Add Note Cover" : "Note Cover", systemImage: "photo.artframe")
                }
            }

            Section("Barcodes") {
                Button {
                    run {
                        store.openBarcodeStudio(tab: .scan, targetLabel: "Insert into Note") { code, sym in
                            let resolved = sym == .auto ? BarcodeEngine.inferSymbology(for: code) : sym
                            sendAction(.insertBlock(.barcode(symbology: resolved, payload: code)))
                        }
                    }
                } label: {
                    Label("Barcode or QR Code…", systemImage: "barcode.viewfinder")
                }
            }
        } label: {
            noteBarIcon("paperclip", width: slotW, height: slotH)
        }
        .accessibilityLabel("Attach Media")

        Menu {
            Button {
                run {
                    documentInsertMode = .inlineLink
                    showLinkPickerSheet = true
                }
            } label: {
                Label("Document Link…", systemImage: "doc.text")
            }

            Button {
                run {
                    documentInsertMode = .previewCard
                    showLinkPickerSheet = true
                }
            } label: {
                Label("Document Preview Card…", systemImage: "doc.richtext")
            }

            Button {
                run { showEmbedCollectionViewSheet = true }
            } label: {
                Label("Embedded Collection View…", systemImage: "tablecells")
            }

            Divider()

            Button {
                run { sendAction(.promoteSelectionToDocument) }
            } label: {
                Label("Turn Selection into Item…", systemImage: "doc.badge.plus")
            }

            Divider()

            Button { run { showWebClipPickerSheet = true } } label: {
                Label("Web Clip…", systemImage: "globe")
            }
            .disabled(CurioPrivacyPolicy.shared.isOfflineModeEnabled)

            Button { run { showWebURLSheet = true } } label: {
                Label("Web Link…", systemImage: "arrow.up.right.square")
            }
        } label: {
            noteBarIcon("link", width: slotW, height: slotH)
        }
        .accessibilityLabel("Insert Link")
    }

    private var appleNotesFormattingCapsule: some View {
        let capsuleRow = HStack(spacing: 2) {
            noteToolsControlItems(slotW: 38, slotH: 36, collapseOnSelect: false)
        }
        .padding(.horizontal, 4)

        return Group {
            if #available(iOS 26.0, *) {
                capsuleRow
                    .glassEffect(.regular.interactive(), in: Capsule())
                    .glassEffectID("noteToolsCapsule", in: noteToolsGlassNamespace)
            } else {
                capsuleRow
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75))
                    .shadow(color: .black.opacity(0.10), radius: 8, y: 3)
            }
        }
    }

    private var floatingExpandableNoteToolsButton: some View {
        let unrolledColumn = VStack(spacing: 2) {
            noteToolsControlItems(slotW: 38, slotH: 38, collapseOnSelect: true)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 3)

        let launcherCircle = Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.28, dampingFraction: 0.80)) {
                isNoteToolsExpanded.toggle()
            }
        } label: {
            Image(systemName: isNoteToolsExpanded ? "xmark" : "pencil.and.outline")
                .font(.body.weight(.semibold))
                .foregroundStyle(isNoteToolsExpanded ? Color.primary : Color.accentColor)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isNoteToolsExpanded ? "Close Note Tools" : "Note Editing Tools")

        return VStack(alignment: .center, spacing: 8) {
            if isNoteToolsExpanded {
                Group {
                    if #available(iOS 26.0, *) {
                        unrolledColumn
                            .glassEffect(.regular.interactive(), in: Capsule())
                            .glassEffectID("noteUnrolledToolsTray", in: noteToolsGlassNamespace)
                    } else {
                        unrolledColumn
                            .background(.ultraThinMaterial, in: Capsule())
                            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75))
                            .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
                    }
                }
                .transition(
                    reduceMotion
                        ? .opacity
                        : .scale(scale: 0.4, anchor: .bottom).combined(with: .offset(y: 20)).combined(with: .opacity)
                )
            }

            if #available(iOS 26.0, *) {
                launcherCircle
                    .glassEffect(.regular.interactive(), in: Circle())
                    .glassEffectID("noteToolsLauncherCircle", in: noteToolsGlassNamespace)
            } else {
                launcherCircle
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75))
                    .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
            }
        }
        .frame(width: 44)
    }

    private func noteBarIcon(_ systemName: String, width: CGFloat, height: CGFloat) -> some View {
        CurioAppleToolbarIcon(systemName, weight: .medium)
            .font(.callout.weight(.medium))
            .imageScale(.medium)
            .foregroundStyle(.primary)
            .frame(width: width, height: height)
            .contentShape(Rectangle())
    }

    private func mobileLinkedDocPill(_ mention: CurioNoteDocumentMention) -> some View {
        let docCol: CollectionSchema? = {
            guard let docID = mention.resolvedDocumentID,
                  let d = store.documentsByID[docID] else { return nil }
            return store.collections.first(where: { $0.id == d.collectionID })
        }()

        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if let targetID = mention.resolvedDocumentID {
                persistNow()
                navigateToDocument(targetID)
            } else {
                handleActivatedInlineLink(target: .document(qualifier: mention.rawToken), visibleTitle: mention.displayTitle)
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: docCol?.iconName ?? "doc.text")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(
                        docCol.map { Color.curioAccessibleForeground(hex: $0.accentHex, colorScheme: colorScheme) }
                            ?? Color.accentColor
                    )
                Text(mention.displayTitle)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.accentColor)
                    .lineLimit(1)
                if let colName = mention.collectionName {
                    Text(colName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Image(systemName: "arrow.up.forward")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.accentColor.opacity(0.85))
            }
            .allowsHitTesting(false)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(
                Capsule()
                    .fill(Color.accentColor.opacity(colorScheme == .dark ? 0.16 : 0.095))
            )
            .overlay(
                Capsule()
                    .strokeBorder(Color.accentColor.opacity(0.22), lineWidth: 0.85)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(CurioMobileInteractiveRowButtonStyle(cornerRadius: 16, showsHoverFill: false))
        .contentShape(Capsule())
    }

    private func mobileTagPill(_ tag: String) -> some View {
        HStack(spacing: 5) {
            Text("#\(tag)")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Color.curioAccessibleForeground(hex: "#FF9500", colorScheme: colorScheme))
            Button {
                tagsDraft.removeAll { $0.caseInsensitiveCompare(tag) == .orderedSame }
                persistNow()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove Tag \(tag)")
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(Color(hex: "#FF9500").opacity(0.13), in: Capsule())
    }

    private func sendAction(_ action: MobileNoteEditorAction) {
        pendingAction = (UUID(), action)
    }

    private func ensureTrailingParagraph() -> UUID {
        if let last = craftBlocks.last, last.isTextBearing {
            return last.id
        }
        let created = CurioCraftNoteBlock(kind: .paragraph(""))
        craftBlocks.append(created)
        syncMarkdownFromBlocks()
        return created.id
    }

    private func syncMarkdownFromBlocks() {
        bodyDraft = CurioCraftBlockEditorEngine.serialize(craftBlocks)
        if !isTitleManuallyCustomized && !isTitleFocused {
            titleDraft = CurioNoteTitleEngine.deriveTitle(fromBodyMarkdown: bodyDraft)
        }
        scheduleSave()
    }

    private func handleActivatedInlineLink(target: CurioNoteInlineLinkTarget, visibleTitle: String) {
        switch target {
        case .document(let qualifier):
            let q = (qualifier?.isEmpty == false) ? qualifier! : visibleTitle
            let mentions = store.coreStore.resolveNoteMentions(in: bodyDraft)
            if let hit = mentions.first(where: {
                $0.rawToken.localizedCaseInsensitiveContains(q)
                    || (!visibleTitle.isEmpty && $0.displayTitle.caseInsensitiveCompare(visibleTitle) == .orderedSame)
            }), let targetID = hit.resolvedDocumentID {
                persistNow()
                navigateToDocument(targetID)
                return
            }
            let unlockedIDs = Set(store.collections.filter { store.coreStore.isCollectionUnlocked($0) }.map(\.id))
            if let direct = store.orderedDocumentIDs.compactMap({ store.documentsByID[$0] }).first(where: { d in
                guard unlockedIDs.contains(d.collectionID) else { return false }
                if d.id.uuidString.caseInsensitiveCompare(q) == .orderedSame { return true }
                if d.shortID.caseInsensitiveCompare(q) == .orderedSame { return true }
                let t = d.primaryTitle(fields: store.fields(for: d.collectionID))
                return t.caseInsensitiveCompare(q) == .orderedSame || t.caseInsensitiveCompare(visibleTitle) == .orderedSame
            }) {
                persistNow()
                navigateToDocument(direct.id)
            }
        case .externalURL(let rawURL):
            guard !CurioPrivacyPolicy.shared.isOfflineModeEnabled,
                  let safeURL = FieldValue.safeClickableURL(from: rawURL) else {
                return
            }
            openURL(safeURL)
        }
    }

    private func navigateToDocument(_ targetID: UUID) {
        guard let targetDoc = store.documentsByID[targetID] else { return }
        store.selectedCollectionID = targetDoc.collectionID
        store.selectedDocumentID = targetDoc.id
        if horizontalSizeClass != .regular {
            store.collectionsNavPath.append(.document(targetDoc.id))
        }
        store.notifyTutorialNavigatedToDocument(targetDoc.id)
    }

    private func loadFromStore(force: Bool) {
        guard force || loadedNoteID != note.id else { return }
        debounceTask?.cancel()
        let latest = store.documentsByID[note.id] ?? note
        let payload = store.coreStore.readNotePayload(for: latest)
        let autoDerived = CurioNoteTitleEngine.isTitleAutoDerived(
            storedTitle: payload.title,
            bodyMarkdown: payload.bodyMarkdown
        )
        let derived = CurioNoteTitleEngine.deriveTitle(fromBodyMarkdown: payload.bodyMarkdown)
        loadedNoteID = latest.id
        isTitleManuallyCustomized = !autoDerived
        titleDraft = autoDerived ? derived : payload.title
        bodyDraft = payload.bodyMarkdown
        lastPersistedBody = payload.bodyMarkdown
        craftBlocks = CurioCraftBlockEditorEngine.parse(payload.bodyMarkdown)
        let firstFlowID = craftBlocks.first(where: \.isTextBearing)?.id
        activeBlockID = firstFlowID
        tagsDraft = payload.tags
        if store.coreStore.ephemeralNewNoteIDs.contains(latest.id),
           payload.bodyMarkdown.isEmpty,
           firstFlowID != nil {
            focusTriggerSerial &+= 1
        }
    }

    private func scheduleSave() {
        let targetID = note.id
        guard loadedNoteID == targetID else { return }
        let t = titleDraft, b = bodyDraft, g = tagsDraft, manual = isTitleManuallyCustomized
        debounceTask?.cancel()
        debounceTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 280_000_000)
            guard !Task.isCancelled else { return }
            _ = try? store.coreStore.updateNoteContent(
                noteID: targetID,
                title: t,
                bodyMarkdown: b,
                tags: g,
                isTitleManuallyCustomized: manual
            )
            lastPersistedBody = b
            store.scheduleWidgetSnapshotRefresh()
        }
    }

    private func persistNow() {
        debounceTask?.cancel()
        guard let id = loadedNoteID, store.documentsByID[id] != nil else { return }
        _ = try? store.coreStore.updateNoteContent(
            noteID: id,
            title: titleDraft,
            bodyMarkdown: bodyDraft,
            tags: tagsDraft,
            isTitleManuallyCustomized: isTitleManuallyCustomized
        )
        lastPersistedBody = bodyDraft
        store.scheduleWidgetSnapshotRefresh()
    }
}

// MARK: - 7. Linked Notes Card on Regular Mobile Document Detail Views

// MARK: - 8. Minimalistic Liquid Glass 27 Mobile Barcode Field Editor & Studio Sheet

public struct MobileBarcodeFieldEditorCard: View {
    public let title: String
    public let symbology: BarcodeSymbologyKind
    @Binding public var rawText: String
    public var onOpenStudio: () -> Void

    public init(
        title: String,
        symbology: BarcodeSymbologyKind,
        rawText: Binding<String>,
        onOpenStudio: @escaping () -> Void
    ) {
        self.title = title
        self.symbology = symbology
        self._rawText = rawText
        self.onOpenStudio = onOpenStudio
    }

    public var body: some View {
        let isEmpty = rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(.primary)

                Spacer(minLength: 12)

                TextField("Code or link", text: $rawText)
                    .font(.body)
                    .multilineTextAlignment(.trailing)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                Button(action: onOpenStudio) {
                    Image(systemName: isEmpty ? "barcode.viewfinder" : "qrcode")
                        .font(.body.weight(.medium))
                        .foregroundStyle(Color.blue)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(isEmpty ? "Scan Barcode" : "Open Barcode Studio")
            }

            if !isEmpty {
                CurioBarcodePreviewCard(
                    payload: rawText,
                    symbology: symbology,
                    displaySize: .compact,
                    showsActionRow: false,
                    onOpenInStudio: onOpenStudio
                )
            }
        }
    }
}

/// Full-bleed edge-to-edge `AVCaptureVideoPreviewLayer` (`resizeAspectFill`) + `Vision` barcode scanner
/// that works reliably across all iPhones and iPads without depending on Live Text (`DataScannerViewController`).
struct CurioFullBleedLiveBarcodeCameraView: UIViewRepresentable {
    let symbologies: [VNBarcodeSymbology]
    let isPaused: Bool
    var onRecognized: (String, BarcodeSymbologyKind) -> Void = { _, _ in }
    var onRecognizedWithFrame: ((String, BarcodeSymbologyKind, UIImage?) -> Void)? = nil

    static let allStudioSymbologies: [VNBarcodeSymbology] = BarcodeVisionDetector.allSupportedSymbologies

    func makeCoordinator() -> Coordinator {
        Coordinator(
            symbologies: symbologies,
            onRecognized: onRecognized,
            onRecognizedWithFrame: onRecognizedWithFrame
        )
    }

    func makeUIView(context: Context) -> CameraPreviewHostView {
        let view = CameraPreviewHostView()
        let coordinator = context.coordinator
        view.onRotationAngleChanged = { angle in
            coordinator.updateRotationAngle(angle)
        }
        coordinator.attach(to: view, initiallyPaused: isPaused)
        return view
    }

    func updateUIView(_ uiView: CameraPreviewHostView, context: Context) {
        context.coordinator.onRecognized = onRecognized
        context.coordinator.onRecognizedWithFrame = onRecognizedWithFrame
        context.coordinator.setPaused(isPaused)
    }

    static func dismantleUIView(_ uiView: CameraPreviewHostView, coordinator: Coordinator) {
        coordinator.stop()
    }

    final class CameraPreviewHostView: UIView {
        override class var layerClass: AnyClass {
            AVCaptureVideoPreviewLayer.self
        }

        var previewLayer: AVCaptureVideoPreviewLayer {
            layer as! AVCaptureVideoPreviewLayer
        }

        private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
        private var rotationObservation: NSKeyValueObservation?
        var onRotationAngleChanged: ((CGFloat) -> Void)?

        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .black
            clipsToBounds = true
            previewLayer.videoGravity = .resizeAspectFill
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            applyCoordinatorRotation()
        }

        func installRotationCoordinator(for device: AVCaptureDevice) {
            let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: previewLayer)
            rotationCoordinator = coordinator
            applyCoordinatorRotation()
            rotationObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in
                    self?.applyCoordinatorRotation()
                }
            }
        }

        func applyCoordinatorRotation() {
            guard let connection = previewLayer.connection else { return }
            if let coordinator = rotationCoordinator {
                let angle = coordinator.videoRotationAngleForHorizonLevelPreview
                if connection.isVideoRotationAngleSupported(angle) {
                    connection.videoRotationAngle = angle
                    onRotationAngleChanged?(angle)
                }
                return
            }
            if connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
                onRotationAngleChanged?(90)
            }
        }
    }

    final class Coordinator: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
        private let session = AVCaptureSession()
        private let queue = DispatchQueue(label: "com.curiodb.ios.livebarcodescanner", qos: .userInitiated)
        private let stateLock = NSLock()
        private let symbologies: [VNBarcodeSymbology]
        private let consensusTracker = BarcodeMultiFrameConsensusTracker()
        private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
        private var paused: Bool = false
        private var deliveredForCycle: Bool = false
        private var lastFrameInspectionTime: CFAbsoluteTime = 0
        private var consecutiveMissedFrames: Int = 0
        private var currentRotationAngle: CGFloat = 90
        var onRecognized: (String, BarcodeSymbologyKind) -> Void
        var onRecognizedWithFrame: ((String, BarcodeSymbologyKind, UIImage?) -> Void)?

        init(
            symbologies: [VNBarcodeSymbology],
            onRecognized: @escaping (String, BarcodeSymbologyKind) -> Void,
            onRecognizedWithFrame: ((String, BarcodeSymbologyKind, UIImage?) -> Void)? = nil
        ) {
            self.symbologies = symbologies
            self.onRecognized = onRecognized
            self.onRecognizedWithFrame = onRecognizedWithFrame
        }

        func updateRotationAngle(_ angle: CGFloat) {
            stateLock.lock()
            currentRotationAngle = angle
            stateLock.unlock()
        }

        private func captureBackdropImage(from pixelBuffer: CVPixelBuffer, rotationAngle: CGFloat) -> UIImage? {
            var ciImage = CIImage(cvPixelBuffer: pixelBuffer)
            let normalizedDeg = ((Int(rotationAngle.rounded()) % 360) + 360) % 360
            switch normalizedDeg {
            case 90:
                ciImage = ciImage.oriented(.right)
            case 180:
                ciImage = ciImage.oriented(.down)
            case 270:
                ciImage = ciImage.oriented(.left)
            default:
                break
            }
            let extent = ciImage.extent
            guard extent.width > 1, extent.height > 1 else { return nil }
            let maxSide = max(extent.width, extent.height)
            if maxSide > 840 {
                let scale = 840.0 / maxSide
                ciImage = ciImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            }
            guard let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) else {
                return nil
            }
            return UIImage(cgImage: cgImage)
        }

        @MainActor
        func attach(to view: CameraPreviewHostView, initiallyPaused: Bool) {
            view.previewLayer.session = session
            stateLock.lock()
            paused = initiallyPaused
            deliveredForCycle = false
            consecutiveMissedFrames = 0
            stateLock.unlock()
            consensusTracker.reset()

            queue.async { [weak self, weak view] in
                guard let self else { return }
                let configuredDevice = self.configureSessionIfNeeded()
                if !initiallyPaused && !self.session.isRunning {
                    self.session.startRunning()
                }
                Task { @MainActor in
                    if let configuredDevice {
                        view?.installRotationCoordinator(for: configuredDevice)
                    } else {
                        view?.applyCoordinatorRotation()
                    }
                }
            }
        }

        func setPaused(_ nextPaused: Bool) {
            stateLock.lock()
            let wasPaused = paused
            paused = nextPaused
            if wasPaused && !nextPaused {
                deliveredForCycle = false
                consecutiveMissedFrames = 0
            }
            stateLock.unlock()
            if wasPaused && !nextPaused {
                consensusTracker.reset()
            }

            guard wasPaused != nextPaused else { return }
            queue.async { [session] in
                if nextPaused {
                    if session.isRunning { session.stopRunning() }
                } else {
                    if !session.isRunning { session.startRunning() }
                }
            }
        }

        func stop() {
            queue.async { [session] in
                if session.isRunning {
                    session.stopRunning()
                }
            }
        }

        /// Pro Macro Multi-Camera Discovery: prioritizes `.builtInTripleCamera` / `.builtInDualWideCamera` so iPhone Pro
        /// devices automatically switch to the Ultra-Wide macro lens inside `< 15 cm` instead of blurring on `.builtInWideAngleCamera`.
        private static func discoverBestMacroCapableBackCamera() -> AVCaptureDevice? {
            let preferredTypes: [AVCaptureDevice.DeviceType] = [
                .builtInTripleCamera,
                .builtInDualWideCamera,
                .builtInDualCamera,
                .builtInWideAngleCamera
            ]
            let discovery = AVCaptureDevice.DiscoverySession(
                deviceTypes: preferredTypes,
                mediaType: .video,
                position: .back
            )
            for devType in preferredTypes {
                if let match = discovery.devices.first(where: { $0.deviceType == devType }) {
                    return match
                }
            }
            return AVCaptureDevice.default(for: .video)
        }

        private func configureSessionIfNeeded() -> AVCaptureDevice? {
            if let existing = (session.inputs.first as? AVCaptureDeviceInput)?.device {
                return existing
            }
            guard let device = Self.discoverBestMacroCapableBackCamera(),
                  let input = try? AVCaptureDeviceInput(device: device) else {
                return nil
            }

            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: queue)

            session.beginConfiguration()
            if session.canSetSessionPreset(.hd1920x1080) {
                session.sessionPreset = .hd1920x1080
            } else if session.canSetSessionPreset(.high) {
                session.sessionPreset = .high
            }
            if session.canAddInput(input) {
                session.addInput(input)
            }
            if session.canAddOutput(output) {
                session.addOutput(output)
            }
            session.commitConfiguration()

            do {
                try device.lockForConfiguration()
                if device.isVirtualDevice {
                    device.setPrimaryConstituentDeviceSwitchingBehavior(.auto, restrictedSwitchingBehaviorConditions: [])
                } else if device.minimumFocusDistance > 140 {
                    // Single non-virtual wide lens with long minimum focus distance: subtle 1.4x optical framing keeps small barcodes sharp at focal plane
                    let targetZoom = min(1.4, device.activeFormat.videoMaxZoomFactor)
                    if targetZoom > 1.0 {
                        device.videoZoomFactor = targetZoom
                    }
                }
                if device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusMode = .continuousAutoFocus
                }
                if device.isAutoFocusRangeRestrictionSupported && !device.isVirtualDevice {
                    device.autoFocusRangeRestriction = .near
                }
                if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                device.isSubjectAreaChangeMonitoringEnabled = true
                device.unlockForConfiguration()
            } catch {
                // Non-fatal camera configuration lock error; continue with default focus configuration
            }
            return device
        }

        func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
            let now = CFAbsoluteTimeGetCurrent()
            stateLock.lock()
            let skip = paused || deliveredForCycle || (now - lastFrameInspectionTime < 0.095)
            let missedSoFar = consecutiveMissedFrames
            if !skip {
                lastFrameInspectionTime = now
            }
            stateLock.unlock()
            guard !skip, let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

            let runStage2 = (missedSoFar >= 4 && missedSoFar % 4 == 0)
            let hits = BarcodeVisionDetector.detectBarcodes(
                in: pixelBuffer,
                symbologies: symbologies,
                runStage2PreDetectorOnMiss: runStage2
            )
            guard !hits.isEmpty else {
                stateLock.lock()
                consecutiveMissedFrames &+= 1
                stateLock.unlock()
                return
            }

            guard let confirmed = consensusTracker.ingestFrameObservations(hits, timestamp: now) else {
                return
            }

            stateLock.lock()
            if deliveredForCycle || paused {
                stateLock.unlock()
                return
            }
            deliveredForCycle = true
            paused = true
            consecutiveMissedFrames = 0
            let rotAngle = currentRotationAngle
            stateLock.unlock()

            let capturedFrame = captureBackdropImage(from: pixelBuffer, rotationAngle: rotAngle)
            if session.isRunning {
                session.stopRunning()
            }

            let recognizedPayload = confirmed.payload
            let recognizedSymbology = confirmed.symbology
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let onRecognizedWithFrame = self.onRecognizedWithFrame {
                    onRecognizedWithFrame(recognizedPayload, recognizedSymbology, capturedFrame)
                } else {
                    self.onRecognized(recognizedPayload, recognizedSymbology)
                }
            }
        }
    }
}
