@preconcurrency import AVFoundation
import CurioCore
import PhotosUI
import SwiftUI
import UIKit
import Vision

// MARK: - 1. Mobile Keyboard Dismissal Bridge & Barcode Studio Request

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

        // Strict outside-the-box check: tapping ANYWHERE inside a UITextField or editable UITextView
        // (including empty space inside a multi-line TextEditor box) keeps focus inside that box.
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
    /// Dismisses any active iOS keyboard whenever the user taps strictly outside any text box (TextField / TextEditor).
    public func curioDismissKeyboardOnTapOutside() -> some View {
        background(
            CurioTapOutsideKeyboardDismissInjector()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(false)
        )
    }

    /// Marks a floating formatting toolbar so tapping its buttons keeps the active keyboard open.
    public func curioKeepKeyboardOpenRegion() -> some View {
        background(
            CurioKeepKeyboardOpenRegionBridge()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(false)
        )
    }
}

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
        selectedTab = 0
        selectedCollectionID = container.id
        collectionsNavPath = [.collection(container.id)]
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
            selectedTab = 0
            selectedCollectionID = note.collectionID
            selectedDocumentID = note.id
            if !isSplitView {
                collectionsNavPath = [.collection(note.collectionID), .document(note.id)]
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
        let stillOpenInNavStack = collectionsNavPath.contains(.document(noteID))
        let stillOpenInSplitDetail = isRegularWidth
            && collectionsNavPath.isEmpty
            && (selectedTab == 0 || selectedTab == 1)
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

    public func createAndOpenLinkedNote(for targetDoc: DocumentRecord, isSplitView: Bool) {
        let colFields = fields(for: targetDoc.collectionID)
        let docTitle = targetDoc.primaryTitle(fields: colFields)
        let token = CurioNoteMarkdownEngine.makeWikiLinkToken(title: docTitle, shortID: targetDoc.shortID)
        let body = """
        Linked to \(token)

        ○ Add notes or action items…
        """
        let created = createAndOpenNewNote(
            in: quickNotesCollection?.id,
            isSplitView: isSplitView,
            title: "Notes: \(docTitle)",
            bodyMarkdown: body,
            tags: ["Reference"],
            linkedDocumentIDs: [targetDoc.id]
        )
        if let created {
            notifyTutorialLinkedNoteCreated(noteID: created.id, targetDocumentID: targetDoc.id)
        }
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
        barcodeStudioRequest = MobileBarcodeStudioRequest(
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
        } label: {
            let highlightCreate = store.isTutorialStepActive(.makeCollection) && !store.hasActiveTutorialGuidedModalSheet
            CurioAppleToolbarIcon("plus")
                .curioTutorialTarget(
                    highlightCreate,
                    step: .makeCollection,
                    id: "mobileTopBarPlusCreateBtn",
                    shape: .circle,
                    priority: 40,
                    insetPadding: 5.5
                )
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
        let isSelected = store.selectedTab == 0 && store.selectedCollectionID == container.id
        let count = store.documents(in: container.id).count

        return Button {
            CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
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
                        CurioMobileBadgeIcon(systemName: "qrcode.viewfinder", colorHex: "#007AFF", size: 26)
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
                    HStack(spacing: 12) {
                        CurioMobileBadgeIcon(systemName: "qrcode.viewfinder", colorHex: "#007AFF", size: 30)
                        Text("Barcode Studio")
                            .font(.body)
                            .foregroundStyle(.primary)
                        Spacer(minLength: 8)
                        CurioAppleDisclosureChevron()
                    }
                    .padding(.leading, 4)
                    .padding(.vertical, 3.5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(CurioMobileInteractiveRowButtonStyle())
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
            HStack(spacing: 12) {
                CurioMobileBadgeIcon(
                    systemName: isQuickNotes ? "bolt.horizontal.fill" : container.iconName,
                    colorHex: container.accentHex,
                    size: 30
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
            .padding(.leading, 4)
            .padding(.vertical, 3.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(CurioMobileInteractiveRowButtonStyle())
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
    private let colors = ["#007AFF", "#FF9500", "#34C759", "#5856D6", "#FF2D55", "#AF52DE", "#00C7BE", "#64748B"]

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
                    TextField("Optional Description", text: $subtitle)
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

                    HStack(spacing: 12) {
                        ForEach(colors, id: \.self) { hex in
                            Button {
                                accentHex = hex
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 26, height: 26)
                                    .overlay(
                                        Circle().strokeBorder(Color.white, lineWidth: accentHex == hex ? 2.5 : 0)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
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
    @State private var canvasBlocks: [CurioNoteCanvasBlock] = [CurioNoteCanvasBlock(kind: .paragraph(""))]
    @State private var paragraphHeights: [UUID: CGFloat] = [:]
    @State private var focusedParagraphBlockID: UUID?
    @State private var focusRequestByBlockID: [UUID: Int] = [:]
    @State private var pendingAction: (id: UUID, targetBlockID: UUID, action: MobileNoteEditorAction)?
    @State private var tagsDraft: [String] = []
    @State private var showLinkPickerSheet: Bool = false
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
    @Namespace private var noteToolsGlassNamespace
    @State private var linkSearchQuery: String = ""
    @State private var selectedFilterCollectionID: UUID?
    @State private var newTagText: String = ""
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
            return "\(dateStr)  ·  \(checklist.completed) of \(checklist.total) checked"
        }
        return dateStr
    }

    public var body: some View {
        let mentions = store.coreStore.resolveNoteMentions(in: bodyDraft).filter {
            !$0.displayTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let lastParagraphID = canvasBlocks.last(where: \.isParagraph)?.id

        let sidePadding: CGFloat = horizontalSizeClass == .regular ? 32 : 20

        GeometryReader { viewport in
            let maxColWidth = min(max(120, viewport.size.width), horizontalSizeClass == .regular ? 740 : viewport.size.width)
            let innerContentWidth = max(100, maxColWidth - (sidePadding * 2))

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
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
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.primary)
                        .focused($isTitleFocused)
                        .submitLabel(.next)
                        .onChange(of: titleDraft) { _, newValue in
                            if newValue.contains("\n") {
                                titleDraft = newValue.replacingOccurrences(of: "\n", with: " ")
                                isTitleFocused = false
                                if let firstPara = canvasBlocks.first(where: \.isParagraph)?.id {
                                    focusedParagraphBlockID = firstPara
                                    focusRequestByBlockID[firstPara, default: 0] &+= 1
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

                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(canvasBlocks) { block in
                            mobileNoteBlockView(block, isLastParagraph: block.id == lastParagraphID)
                                .frame(width: innerContentWidth, alignment: .leading)
                        }
                    }
                    .frame(width: innerContentWidth, alignment: .leading)

                    // Interactive trailing Note space: taps out of the keyboard when active, or starts typing at the bottom when closed
                    Color.clear
                        .frame(width: innerContentWidth)
                        .frame(minHeight: 240)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if isNoteKeyboardVisible || isTitleFocused {
                                isTitleFocused = false
                                CurioMobileKeyboardDismisser.dismiss()
                            } else {
                                let targetID = ensureTrailingParagraph()
                                focusedParagraphBlockID = targetID
                                focusRequestByBlockID[targetID, default: 0] &+= 1
                            }
                        }
                }
                .padding(.horizontal, sidePadding)
                .padding(.bottom, 96)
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
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if horizontalSizeClass != .regular {
                    compactBottomAppleNotesBar
                        .curioKeepKeyboardOpenRegion()
                        .padding(.horizontal, 16)
                        .padding(.top, 6)
                        .padding(.bottom, 8)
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
        .onAppear { loadFromStore(force: true) }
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
        .sheet(isPresented: $showLinkPickerSheet) { linkRecordPickerSheet }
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
        .sheet(isPresented: $showTagPickerSheet) { tagEditorSheet }
    }

    private var appleNotesFormattingCapsule: some View {
        let latest = store.documentsByID[note.id] ?? note
        let currentCoverSize = latest.coverDisplaySize ?? .large
        let hasClipboardImage = UIPasteboard.general.hasImages
        let isPadTopBar = (horizontalSizeClass == .regular)
        let slotW: CGFloat = isPadTopBar ? 38 : 42
        let capsuleH: CGFloat = isPadTopBar ? 36 : 42

        let capsuleRow = HStack(spacing: 2) {
            // 1. Apple Notes `Aa` Format & Blocks Menu
            Menu {
                Section("Text Style") {
                    Button { sendAction(.applyLinePrefix("# ")) } label: {
                        Label("Title", systemImage: "textformat.size.larger")
                    }
                    Button { sendAction(.applyLinePrefix("## ")) } label: {
                        Label("Heading", systemImage: "number")
                    }
                    Button { sendAction(.applyLinePrefix("### ")) } label: {
                        Label("Subheading", systemImage: "textformat.size.smaller")
                    }
                }

                Section("Formatting & Lists") {
                    Button { sendAction(.wrapSelection(prefix: "**", suffix: "**", placeholder: "bold")) } label: {
                        Label("Bold", systemImage: "bold")
                    }
                    Button { sendAction(.applyLinePrefix("• ")) } label: {
                        Label("Bulleted List", systemImage: "list.bullet")
                    }
                    Button { sendAction(.wrapSelection(prefix: "`", suffix: "`", placeholder: "code")) } label: {
                        Label("Monospaced", systemImage: "curlybraces")
                    }
                }

                Section("Blocks & Dividers") {
                    Button { sendAction(.insertBlock(.textBlock(""))) } label: {
                        Label("Text Block", systemImage: "rectangle.and.text.magnifyingglass")
                    }
                    Button { sendAction(.insertBlock(.quoteBlock(""))) } label: {
                        Label("Quote Block", systemImage: "text.quote")
                    }
                    Button { sendAction(.insertBlock(.codeBlock(language: "", code: ""))) } label: {
                        Label("Code Block", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    Divider()
                    Button { sendAction(.insertBlock(.divider(isThick: false))) } label: {
                        Label("Thin Divider", systemImage: "minus")
                    }
                    Button { sendAction(.insertBlock(.divider(isThick: true))) } label: {
                        Label("Thick Divider", systemImage: "equal")
                    }
                }
            } label: {
                noteBarIcon("textformat", width: slotW, height: capsuleH)
            }
            .accessibilityLabel("Format Text")

            // 2. Apple Notes `Checklist` 1-Tap Toggle (with discrete symbol bounce & light haptic)
            Button {
                CurioSymbolMicroMotion.fireLightImpact()
                if !reduceMotion {
                    checklistBounceCount &+= 1
                }
                sendAction(.toggleChecklist)
            } label: {
                CurioAppleToolbarIcon("checklist", weight: .medium)
                    .font(.system(size: 16, weight: .medium))
                    .imageScale(.medium)
                    .foregroundStyle(.primary)
                    .symbolEffect(.bounce, options: .nonRepeating, value: checklistBounceCount)
                    .frame(width: slotW, height: capsuleH)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Checklist")

            // 3. Apple Notes `Paperclip` Attachments Menu (Images, Cover & Barcode/QR)
            Menu {
                Section("Images & Cover") {
                    Button { showNoteImagePicker = true } label: {
                        Label("Image…", systemImage: "photo")
                    }

                    if hasClipboardImage {
                        Button {
                            if let img = UIPasteboard.general.image,
                               let data = img.jpegData(compressionQuality: 0.9) {
                                _ = try? store.coreStore.attachImageDataToNote(data, filename: "pasted-image.jpg", noteID: note.id)
                            }
                        } label: {
                            Label("Paste Image", systemImage: "doc.on.clipboard")
                        }
                    }

                    Menu {
                        Button { showNoteCoverPicker = true } label: {
                            Label(latest.coverBanner == nil ? "Choose Cover Photo…" : "Replace Cover…", systemImage: "photo")
                        }

                        if latest.coverBanner != nil {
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
                        Label(latest.coverBanner == nil ? "Add Note Cover" : "Note Cover", systemImage: "photo.artframe")
                    }
                }

                Section("Barcodes") {
                    Button {
                        store.openBarcodeStudio(tab: .scan, targetLabel: "Insert into Note") { code, sym in
                            let resolved = sym == .auto ? BarcodeEngine.inferSymbology(for: code) : sym
                            sendAction(.insertBlock(.barcode(symbology: resolved, payload: code)))
                        }
                    } label: {
                        Label("Barcode or QR Code…", systemImage: "qrcode.viewfinder")
                    }
                }
            } label: {
                noteBarIcon("paperclip", width: slotW, height: capsuleH)
            }
            .accessibilityLabel("Attach Media")

            // 4. Dedicated `Link` Menu (`[[Document]]`, Web Clip & Web URL)
            Menu {
                Button {
                    linkSearchQuery = ""
                    showLinkPickerSheet = true
                } label: {
                    Label("Document Link…", systemImage: "doc.text")
                }

                Button { showWebClipPickerSheet = true } label: {
                    Label("Web Clip…", systemImage: "globe")
                }
                .disabled(CurioPrivacyPolicy.shared.isOfflineModeEnabled)

                Button { showWebURLSheet = true } label: {
                    Label("Web Link…", systemImage: "arrow.up.right.square")
                }
            } label: {
                noteBarIcon("link", width: slotW, height: capsuleH)
            }
            .accessibilityLabel("Insert Link")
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
        .curioTutorialGradientOutline(
            store.activeTutorialDestination == .linkNote,
            shape: .capsule,
            insetPadding: 1
        )
    }

    private var compactBottomAppleNotesBar: some View {
        let composeCircle = Button {
            CurioSymbolMicroMotion.fireLightImpact()
            persistNow()
            _ = store.createAndOpenNewNote(in: container.id, isSplitView: false)
        } label: {
            CurioAppleToolbarIcon("square.and.pencil", weight: .medium)
                .font(.system(size: 16, weight: .medium))
                .imageScale(.medium)
                .foregroundStyle(.primary)
                .frame(width: 42, height: 42)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("New Note")

        return Group {
            if #available(iOS 26.0, *) {
                GlassEffectContainer(spacing: 10) {
                    HStack(spacing: 12) {
                        Spacer(minLength: 0)
                        appleNotesFormattingCapsule
                        if !isNoteKeyboardVisible {
                            composeCircle
                                .glassEffect(.regular.interactive(), in: Circle())
                                .glassEffectID("noteComposeCircle", in: noteToolsGlassNamespace)
                                .transition(.scale(scale: 0.85).combined(with: .opacity))
                        }
                        Spacer(minLength: 0)
                    }
                }
            } else {
                HStack(spacing: 12) {
                    Spacer(minLength: 0)
                    appleNotesFormattingCapsule
                    if !isNoteKeyboardVisible {
                        composeCircle
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay(Circle().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75))
                            .shadow(color: .black.opacity(0.10), radius: 8, y: 3)
                            .transition(.scale(scale: 0.85).combined(with: .opacity))
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func noteBarIcon(_ systemName: String, width: CGFloat, height: CGFloat) -> some View {
        CurioAppleToolbarIcon(systemName, weight: .medium)
            .font(.system(size: 16, weight: .medium))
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
                    .foregroundStyle(Color.accentColor)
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
                    .font(.system(size: 10, weight: .semibold))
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
                .foregroundStyle(Color(hex: "#FF9500"))
            Button {
                tagsDraft.removeAll { $0.caseInsensitiveCompare(tag) == .orderedSame }
                persistNow()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(Color(hex: "#FF9500").opacity(0.13), in: Capsule())
    }

    private func sendAction(_ action: MobileNoteEditorAction) {
        let targetID = focusedParagraphBlockID
            ?? canvasBlocks.last(where: \.isParagraph)?.id
            ?? ensureTrailingParagraph()
        pendingAction = (UUID(), targetID, action)
    }

    private func ensureTrailingParagraph() -> UUID {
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
        scheduleSave()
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
            canvasBlocks.append(contentsOf: [CurioNoteCanvasBlock(kind: insertedKind), CurioNoteCanvasBlock(kind: .paragraph(""))])
            syncMarkdownFromBlocks()
            return
        }
        var updated = canvasBlocks
        let newBlock = CurioNoteCanvasBlock(kind: insertedKind)
        let afterPara = CurioNoteCanvasBlock(kind: .paragraph(afterMarkdown))
        if beforeMarkdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && idx < updated.count {
            updated[idx] = newBlock
            updated.insert(afterPara, at: idx + 1)
        } else {
            updated[idx] = CurioNoteCanvasBlock(id: paragraphID, kind: .paragraph(beforeMarkdown))
            updated.insert(newBlock, at: idx + 1)
            updated.insert(afterPara, at: idx + 2)
        }
        canvasBlocks = updated
        syncMarkdownFromBlocks()
    }

    @ViewBuilder
    private func mobileNoteBlockView(_ block: CurioNoteCanvasBlock, isLastParagraph: Bool) -> some View {
        switch block.kind {
        case .paragraph:
            let minH: CGFloat = max(34, paragraphHeights[block.id] ?? 34)
            MobileAppleNotesEditorView(
                text: Binding(
                    get: {
                        guard let b = canvasBlocks.first(where: { $0.id == block.id }),
                              case .paragraph(let s) = b.kind else { return "" }
                        return s
                    },
                    set: { next in
                        if let idx = canvasBlocks.firstIndex(where: { $0.id == block.id }) {
                            canvasBlocks[idx].kind = .paragraph(next)
                            syncMarkdownFromBlocks()
                        }
                    }
                ),
                dynamicHeight: Binding(
                    get: { paragraphHeights[block.id] ?? 34 },
                    set: { paragraphHeights[block.id] = $0 }
                ),
                showsPlaceholder: canvasBlocks.count == 1 && isLastParagraph,
                minimumMeasuredHeight: 34,
                focusTrigger: focusRequestByBlockID[block.id] ?? 0,
                pendingAction: Binding(
                    get: {
                        guard let p = pendingAction, p.targetBlockID == block.id else { return nil }
                        return (p.id, p.action)
                    },
                    set: { next in
                        if next == nil, pendingAction?.targetBlockID == block.id { pendingAction = nil }
                    }
                ),
                onBecameFocused: { focusedParagraphBlockID = block.id },
                onInsertVisualBlock: { beforeMD, afterMD, kind in
                    splitParagraphAndInsertBlock(paragraphID: block.id, beforeMarkdown: beforeMD, afterMarkdown: afterMD, insertedKind: kind)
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
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.15 : 0.12))
                        .frame(height: 1)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 22, alignment: .center)
            .contentShape(Rectangle())
            .contextMenu {
                Button(role: .destructive) { removeCanvasBlock(block.id) } label: {
                    Label("Remove Divider", systemImage: "trash")
                }
            }

        case .textBlock(let cur):
            TextField(
                "Write in text block…",
                text: Binding(
                    get: {
                        if let b = canvasBlocks.first(where: { $0.id == block.id }), case .textBlock(let t) = b.kind { return t }
                        return cur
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
            .font(.system(size: 15.5))
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.085), lineWidth: 1))
            .contextMenu {
                Button(role: .destructive) { removeCanvasBlock(block.id) } label: {
                    Label("Remove Text Block", systemImage: "trash")
                }
            }

        case .quoteBlock(let cur):
            HStack(alignment: .top, spacing: 12) {
                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.28 : 0.20))
                    .frame(width: 3)
                    .padding(.vertical, 2)
                TextField(
                    "Quote…",
                    text: Binding(
                        get: {
                            if let b = canvasBlocks.first(where: { $0.id == block.id }), case .quoteBlock(let q) = b.kind { return q }
                            return cur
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
                .font(.system(size: 16))
                .foregroundStyle(.primary.opacity(0.85))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 4)
            .contextMenu {
                Button(role: .destructive) { removeCanvasBlock(block.id) } label: {
                    Label("Remove Quote Block", systemImage: "trash")
                }
            }

        case .codeBlock(let lang, let cur):
            let isCopied = (copiedCodeBlockID == block.id)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(lang.isEmpty ? "Code" : lang.uppercased())
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        UIPasteboard.general.string = cur
                        CurioSymbolMicroMotion.fireLightImpact()
                        withAnimation(CurioSymbolMicroMotion.quickSpring) {
                            copiedCodeBlockID = block.id
                        }
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 1_200_000_000)
                            if copiedCodeBlockID == block.id {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    copiedCodeBlockID = nil
                                }
                            }
                        }
                    } label: {
                        Label(isCopied ? "Copied" : "Copy", systemImage: isCopied ? "checkmark" : "doc.on.doc")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(isCopied ? CurioSymbolMicroMotion.confirmGreen : .secondary)
                            .curioCopyCheckmarkTransition()
                    }
                    .buttonStyle(.plain)
                    Button { removeCanvasBlock(block.id) } label: {
                        Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, 8)
                }
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(Color.primary.opacity(colorScheme == .dark ? 0.04 : 0.022))

                Rectangle().fill(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.07)).frame(height: 1)

                TextField(
                    "// Enter code…",
                    text: Binding(
                        get: {
                            if let b = canvasBlocks.first(where: { $0.id == block.id }), case .codeBlock(_, let c) = b.kind { return c }
                            return cur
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
                .font(.system(size: 13.5, weight: .regular, design: .monospaced))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, 13)
                .padding(.vertical, 11)
            }
            .background(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.048), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.095), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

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
                    store.openBarcodeStudio(
                        tab: .generate,
                        payload: payload,
                        symbology: sym,
                        targetLabel: "Note"
                    ) { nextCode, nextSym in
                        let resolved = nextSym == .auto ? BarcodeEngine.inferSymbology(for: nextCode) : nextSym
                        if let idx = canvasBlocks.firstIndex(where: { $0.id == block.id }) {
                            canvasBlocks[idx].kind = .barcode(symbology: resolved, payload: nextCode, displayMode: displayMode)
                            syncMarkdownFromBlocks()
                        }
                    }
                },
                onRemove: { removeCanvasBlock(block.id) }
            )
        }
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
            if let url = URL(string: rawURL) {
                openURL(url)
            }
        }
    }

    private var linkRecordPickerSheet: some View {
        let unlockedCollections = store.collections.filter {
            $0.containerKind == .collection && store.coreStore.isCollectionUnlocked($0)
        }
        let q = linkSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let items: [(doc: DocumentRecord, col: CollectionSchema, title: String)] = store.orderedDocumentIDs.compactMap { id in
            guard let d = store.documentsByID[id],
                  d.id != note.id,
                  let c = unlockedCollections.first(where: { $0.id == d.collectionID }) else { return nil }
            if let filterID = selectedFilterCollectionID, c.id != filterID {
                return nil
            }
            let t = d.primaryTitle(fields: store.fields(for: c.id))
            return (q.isEmpty || t.lowercased().contains(q) || c.name.lowercased().contains(q)) ? (d, c, t) : nil
        }

        let activeFilterCol = selectedFilterCollectionID.flatMap { fid in
            unlockedCollections.first(where: { $0.id == fid })
        }

        return NavigationStack {
            List {
                ForEach(unlockedCollections) { col in
                    let colItems = items.filter { $0.col.id == col.id }
                    if !colItems.isEmpty {
                        Section {
                            ForEach(colItems, id: \.doc.id) { item in
                                Button {
                                    sendAction(
                                        .insertInlineLink(
                                            displayTitle: item.title,
                                            target: .document(qualifier: item.doc.shortID)
                                        )
                                    )
                                    showLinkPickerSheet = false
                                } label: {
                                    CurioMobileSlideUpPickerRow(
                                        iconName: col.iconName,
                                        title: item.title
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
            .curioMobileListEdgeBlur()
            .scrollDismissesKeyboard(.interactively)
            .curioDismissKeyboardOnTapOutside()
            .searchable(text: $linkSearchQuery, prompt: activeFilterCol.map { "Search in \($0.name)…" } ?? "Search documents…")
            .navigationTitle("Link Document")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showLinkPickerSheet = false }
                }
                if !unlockedCollections.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button {
                                selectedFilterCollectionID = nil
                            } label: {
                                Label("All Collections", systemImage: selectedFilterCollectionID == nil ? "checkmark" : "square.stack.3d.up")
                            }
                            Divider()
                            ForEach(unlockedCollections) { col in
                                Button {
                                    selectedFilterCollectionID = col.id
                                } label: {
                                    Label(col.name, systemImage: selectedFilterCollectionID == col.id ? "checkmark" : col.iconName)
                                }
                            }
                        } label: {
                            CurioAppleToolbarIcon("line.3.horizontal.decrease.circle")
                        }
                        .accessibilityLabel("Filter Collection")
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var tagEditorSheet: some View {
        let customTags = tagsDraft.filter { tag in
            !NotesCollectionSpec.defaultTagPresets.contains(where: { $0.name.caseInsensitiveCompare(tag) == .orderedSame })
        }

        return NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("Custom tag…", text: $newTagText)
                        Button("Add") {
                            let clean = newTagText.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
                            if !clean.isEmpty, !tagsDraft.contains(where: { $0.caseInsensitiveCompare(clean) == .orderedSame }) {
                                tagsDraft.append(clean)
                                persistNow()
                            }
                            newTagText = ""
                        }
                        .disabled(newTagText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                Section {
                    ForEach(NotesCollectionSpec.defaultTagPresets) { opt in
                        let selected = tagsDraft.contains(where: { $0.caseInsensitiveCompare(opt.name) == .orderedSame })
                        Button {
                            if selected {
                                tagsDraft.removeAll { $0.caseInsensitiveCompare(opt.name) == .orderedSame }
                            } else {
                                tagsDraft.append(opt.name)
                            }
                            persistNow()
                        } label: {
                            HStack {
                                Circle().fill(Color(hex: opt.colorHex)).frame(width: 10, height: 10)
                                Text(opt.name).foregroundStyle(.primary)
                                Spacer()
                                if selected { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
                            }
                        }
                    }

                    ForEach(customTags, id: \.self) { custom in
                        Button {
                            tagsDraft.removeAll { $0.caseInsensitiveCompare(custom) == .orderedSame }
                            persistNow()
                        } label: {
                            HStack {
                                Circle().fill(Color(hex: "#FF9500")).frame(width: 10, height: 10)
                                Text("#\(custom)").foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                } header: {
                    CurioMobileSectionHeader("Tags")
                }
                .textCase(nil)
            }
            .scrollDismissesKeyboard(.interactively)
            .curioDismissKeyboardOnTapOutside()
            .navigationTitle("Tags")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { showTagPickerSheet = false } label: { CurioAppleToolbarIcon("xmark") }
                }
            }
        }
        .presentationDetents([.medium])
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
        canvasBlocks = CurioNoteBlockEngine.parse(payload.bodyMarkdown)
        paragraphHeights.removeAll()
        let firstParaID = canvasBlocks.first(where: \.isParagraph)?.id
        focusedParagraphBlockID = firstParaID
        tagsDraft = payload.tags
        if store.coreStore.ephemeralNewNoteIDs.contains(latest.id),
           payload.bodyMarkdown.isEmpty,
           let firstParaID {
            focusRequestByBlockID[firstParaID, default: 0] &+= 1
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

public struct MobileDocumentLinkedNotesSection: View {
    @Bindable var store: MobileWorkspaceStore
    public let document: DocumentRecord
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    public init(store: MobileWorkspaceStore, document: DocumentRecord) {
        self.store = store
        self.document = document
    }

    public var body: some View {
        let linkedNotes = store.coreStore.notesMentioningDocument(document.id)

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(
                    linkedNotes.isEmpty ? "Notes" : "Mentioned in Notes (\(linkedNotes.count))",
                    systemImage: "note.text"
                )
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)

                Spacer()

                Button {
                    store.createAndOpenLinkedNote(for: document, isSplitView: horizontalSizeClass == .regular)
                } label: {
                    Label("New Linked Note", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .curioTutorialTarget(
                    store.isTutorialStepActive(.addLinkedNote),
                    step: .addLinkedNote,
                    id: "mobileNewLinkedNoteButton",
                    shape: .capsule,
                    priority: 45,
                    insetPadding: 3
                )
            }

            ForEach(linkedNotes) { note in
                let payload = store.coreStore.readNotePayload(for: note)
                let snippet = CurioNoteMarkdownEngine.cleanPreviewSnippet(from: payload.bodyMarkdown, maxLength: 80)
                Button {
                    store.selectedCollectionID = note.collectionID
                    store.selectedDocumentID = note.id
                    if horizontalSizeClass != .regular {
                        store.collectionsNavPath.append(.document(note.id))
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "note.text").foregroundStyle(Color(hex: "#FF9500"))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(payload.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                            if !snippet.isEmpty {
                                Text(snippet).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer()
                        CurioAppleDisclosureChevron()
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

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
