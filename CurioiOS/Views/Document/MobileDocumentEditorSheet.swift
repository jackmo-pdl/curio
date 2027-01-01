import Accessibility
import Charts
import CryptoKit
import CurioCore
import PhotosUI
import SwiftUI
import UIKit

// MARK: - 2. Native iOS Document Editor Sheet (`New document` / `Edit document`)

public struct MobileDocumentEditorSheet: View {
    private struct EditorImageSlotTarget: Identifiable, Equatable {
        let field: FieldDefinition
        let groupIndex: Int?
        var scope: WebImageSearchScope? = nil
        var id: String { "\(field.id.uuidString):\(groupIndex.map(String.init) ?? "scalar"):\(scope?.rawValue ?? "auto")" }
    }

    private struct GroupSlotRow: Identifiable {
        let id: UUID
        let index: Int
        let value: FieldValue
    }

    @Bindable var store: MobileWorkspaceStore
    public let collectionID: UUID
    public let isNewDocument: Bool
    public var embeddedInDetailPane: Bool
    public var externalSaveTrigger: Int
    public var onFinishInlineEdit: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focusedFieldID: UUID?
    @FocusState private var isAutoFillSearchFocused: Bool
    @State private var draft: DocumentRecord
    @State private var groupSlotIDs: [UUID: [UUID]]
    @State private var secretInputs: [UUID: String] = [:]
    @State private var groupSecretInputs: [String: String] = [:]
    @State private var revealedSecretFieldIDs: Set<UUID> = []
    @State private var isAutoFillEnabled: Bool
    @State private var isDocumentCoverEnabled: Bool
    @State private var numericInputs: [UUID: String] = [:]
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var activeImageSlotTarget: EditorImageSlotTarget?
    @State private var autoFillQuery: String
    @State private var autoFillCategoryOverride: CatalogCategory?
    @State private var autoFillResults: [CatalogSearchItem] = []
    @State private var isSearchingCatalog: Bool = false
    @State private var isDownloadingCover: Bool = false
    @State private var showBarcodeScanner: Bool = false
    @State private var showOfflineConsentAlert: Bool = false
    @State private var quickLinkTargetField: FieldDefinition?
    @State private var quickLinkTargetGroupIndex: Int?
    @State private var quickLinkTitleInput: String = ""
    @State private var webImageSlotTarget: EditorImageSlotTarget?
    @State private var pendingOfflineWebImageSlot: EditorImageSlotTarget?
    @State private var sharePayload: MobileSharePayload?
    @State private var catalogSearchTask: Task<Void, Never>?
    @State private var coverDownloadTask: Task<Void, Never>?
    @State private var catalogSearchGeneration: Int = 0
    @State private var pendingUnsavedCoverField: FieldDefinition?
    @State private var draftIngestedMediaRefs: [MediaReference] = []
    @State private var didCommitSave: Bool = false
    @State private var isEditorKeyboardVisible: Bool = false

    private let swatchChoices = [
        "#007AFF", "#5856D6", "#AF52DE", "#FF2D55", "#FF3B30",
        "#FF9500", "#FFCC00", "#34C759", "#00C7BE", "#8E8E93"
    ]

    public init(
        store: MobileWorkspaceStore,
        collectionID: UUID,
        existingDocument: DocumentRecord? = nil,
        initialNewDraft: DocumentRecord? = nil,
        prefillCatalogQuery: String? = nil,
        embeddedInDetailPane: Bool = false,
        externalSaveTrigger: Int = 0,
        onFinishInlineEdit: (() -> Void)? = nil
    ) {
        self.store = store
        self.collectionID = collectionID
        self.embeddedInDetailPane = embeddedInDetailPane
        self.externalSaveTrigger = externalSaveTrigger
        self.onFinishInlineEdit = onFinishInlineEdit
        let seedDoc: DocumentRecord
        if let existingDocument {
            self.isNewDocument = false
            seedDoc = existingDocument
        } else if let initialNewDraft {
            self.isNewDocument = true
            seedDoc = initialNewDraft
        } else if let tutorialDraft = store.makeTutorialNewDocumentDraftIfApplicable(in: collectionID) {
            self.isNewDocument = true
            seedDoc = tutorialDraft
        } else {
            self.isNewDocument = true
            seedDoc = DocumentRecord(collectionID: collectionID)
        }
        self._draft = State(initialValue: seedDoc)
        var initialSlotIDs: [UUID: [UUID]] = [:]
        for f in store.fields(for: collectionID) where f.kind == .group {
            let count = f.normalizedGroupItems(from: seedDoc.values[f.id]).count
            if count > 0 {
                initialSlotIDs[f.id] = (0..<count).map { _ in UUID() }
            }
        }
        self._groupSlotIDs = State(initialValue: initialSlotIDs)
        self._isDocumentCoverEnabled = State(initialValue: seedDoc.coverBanner != nil)
        let initialQuery = prefillCatalogQuery ?? ""
        self._isAutoFillEnabled = State(initialValue: !initialQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        self._autoFillQuery = State(initialValue: initialQuery)
    }

    private var liveDraftForVisibility: DocumentRecord {
        var copy = draft
        for (fid, plain) in secretInputs where !plain.isEmpty {
            copy.values[fid] = .text("secret")
        }
        return copy
    }

    private var liveFormulaContextForDraft: FormulaEvaluationContext {
        var docs = store.documentsByID
        docs[draft.id] = liveDraftForVisibility
        return FormulaEvaluationContext(
            fieldsByCollection: store.fieldsByCollection,
            documentsByID: docs,
            inverseLinksIndex: store.inverseLinksIndex
        )
    }

    public var body: some View {
        let col = store.collections.first(where: { $0.id == collectionID })
        let persistedFields = store.fields(for: collectionID)
        let allCollectionFields: [FieldDefinition] = {
            if let pendingCover = pendingUnsavedCoverField,
               !persistedFields.contains(where: { $0.id == pendingCover.id }) {
                return persistedFields + [pendingCover]
            }
            return persistedFields
        }()
        let liveDoc = liveDraftForVisibility
        let liveCtx = liveFormulaContextForDraft
        let editableFields = allCollectionFields.filter { f in
            if (col?.containerKind == .webClips || collectionID == WebClipCollectionSpec.collectionID),
               f.id == WebClipCollectionSpec.selectedTextFieldID {
                return false
            }
            return !f.kind.isComputed && FormulaAndSummaryEngine.isFieldConditionallyVisible(
                f,
                on: liveDoc,
                collectionFields: allCollectionFields,
                context: liveCtx
            )
        }
        let groups = editorFieldGroups(editableFields, groupingMode: col?.groupingMode ?? .dividers)

        let formStack = editorFormWithModifiers(
            col: col,
            allCollectionFields: allCollectionFields,
            editableFields: editableFields,
            groups: groups
        )

        if embeddedInDetailPane {
            formStack
                .onChange(of: externalSaveTrigger) { _, _ in
                    commitSave()
                }
        } else {
            NavigationStack {
                formStack
                    .navigationTitle(isNewDocument ? "New document" : "Edit document")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button {
                                cancelInFlightEditorTasks()
                                dismiss()
                            } label: {
                                CurioAppleToolbarIcon("xmark")
                            }
                            .accessibilityLabel("Cancel")
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button {
                                commitSave()
                            } label: {
                                if isDownloadingCover {
                                    ProgressView()
                                } else {
                                    CurioAppleToolbarIcon("checkmark")
                                }
                            }
                            .disabled(isDownloadingCover)
                            .accessibilityLabel("Save")
                        }
                    }
            }
        }
    }

    @ViewBuilder
    private func editorFormWithModifiers(
        col: CollectionSchema?,
        allCollectionFields: [FieldDefinition],
        editableFields: [FieldDefinition],
        groups: [EditorGroup]
    ) -> some View {
        Form {
            if let col, !col.containerKind.isNoteContainer, col.containerKind != .webClips {
                MobileAIReceiptShelfScanSection(fields: allCollectionFields) { cands, ocrNotes in
                    for c in cands { draft.values[c.fieldID] = c.value }
                    if !ocrNotes.isEmpty {
                        let cur = (draft.pageBodyMarkdown ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        draft.pageBodyMarkdown = cur.isEmpty ? ocrNotes : cur + "\n\n---\n" + ocrNotes
                    }
                }
            }
            if let col, !col.containerKind.isNoteContainer, col.containerKind != .webClips {
                let availableCategories = CatalogCategory.allCases.filter { $0 != .customREST || col.customCatalogConfig != nil }
                let activeCategory = resolvedAutoFillCategory(for: col)
                Section {
                    Toggle("Auto-Fill", isOn: Binding(
                        get: { isAutoFillEnabled },
                        set: { enabled in
                            withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .snappy(duration: 0.2, extraBounce: 0)) {
                                isAutoFillEnabled = enabled
                                if !enabled {
                                    catalogSearchTask?.cancel()
                                    catalogSearchTask = nil
                                    catalogSearchGeneration &+= 1
                                    isSearchingCatalog = false
                                    isAutoFillSearchFocused = false
                                    autoFillResults = []
                                }
                            }
                            if enabled {
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                                    isAutoFillSearchFocused = true
                                }
                            }
                        }
                    ))

                    if isAutoFillEnabled {
                        HStack(spacing: 8) {
                            Menu {
                                Picker(
                                    "Catalog",
                                    selection: Binding<CatalogCategory>(
                                        get: { activeCategory },
                                        set: { cat in
                                            autoFillCategoryOverride = cat
                                            let trimmed = autoFillQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                                            if !trimmed.isEmpty {
                                                updateInstantCatalogPreview(query: trimmed, in: col, categoryOverride: cat)
                                                if !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
                                                    executeCatalogLookup(in: col)
                                                }
                                            }
                                        }
                                    )
                                ) {
                                    ForEach(availableCategories) { cat in
                                        Label(cat.displayName, systemImage: cat.symbolName).tag(cat)
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: activeCategory.symbolName)
                                    Text(activeCategory.shortName)
                                        .lineLimit(1)
                                }
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Color.accentColor.opacity(0.12), in: Capsule())
                            }
                            .buttonStyle(.plain)

                            TextField("Search \(activeCategory.shortName) or ISBN/IMDb…", text: $autoFillQuery)
                                .focused($isAutoFillSearchFocused)
                                .textInputAutocapitalization(.words)
                                .submitLabel(.search)
                                .onChange(of: autoFillQuery) { _, newValue in
                                    catalogSearchTask?.cancel()
                                    catalogSearchTask = nil
                                    catalogSearchGeneration &+= 1
                                    isSearchingCatalog = false
                                    updateInstantCatalogPreview(query: newValue, in: col)
                                }
                                .onSubmit { triggerCatalogLookup(in: col) }

                            Button {
                                triggerCatalogLookup(in: col)
                            } label: {
                                if isSearchingCatalog || isDownloadingCover {
                                    ProgressView()
                                } else {
                                    Image(systemName: "magnifyingglass")
                                }
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Search online catalog")
                            .disabled(autoFillQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }

                        ForEach(autoFillResults) { item in
                            Button {
                                applyCatalogResult(item, in: col)
                            } label: {
                                HStack(spacing: 10) {
                                    if let artURL = item.artworkURL {
                                        MobileSecureRemoteThumbnailView(
                                            url: artURL,
                                            fillFrame: false,
                                            insetPadding: 6
                                        )
                                            .frame(width: 44, height: 50)
                                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    }
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        let sub = [
                                            item.creator.isEmpty ? nil : item.creator,
                                            item.year.map(String.init),
                                            item.providerName
                                        ].compactMap { $0 }.joined(separator: ", ")
                                        if !sub.isEmpty {
                                            Text(sub)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Section {
                let coverImg = draft.coverBanner.flatMap { store.loadUIImage(for: $0, in: collectionID, preferOriginal: false) }
                let coverSyntheticField = FieldDefinition(
                    id: DocumentRecord.coverBannerEncryptionContextID,
                    collectionID: collectionID,
                    name: "Document Cover",
                    kind: .image,
                    sortOrder: -1
                )
                let populatedFieldImages: [(label: String, ref: MediaReference)] = allCollectionFields.compactMap { f in
                    guard f.kind == .image, case .media(let ref) = draft.values[f.id] else { return nil }
                    return (f.name, ref)
                }

                Toggle("Document Cover", isOn: Binding(
                    get: { isDocumentCoverEnabled },
                    set: { enabled in
                        isDocumentCoverEnabled = enabled
                        if !enabled {
                            draft.coverBanner = nil
                        }
                    }
                ))

                if isDocumentCoverEnabled {
                    HStack(alignment: .center, spacing: 8) {
                        if let coverImg {
                            Image(uiImage: coverImg)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 58, height: 36)
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            EditorImageActionPillLabel(title: "Upload", systemImage: "arrow.up.to.line")
                        }
                        .buttonStyle(.borderless)
                        .help("Upload")
                        .simultaneousGesture(TapGesture().onEnded {
                            activeImageSlotTarget = EditorImageSlotTarget(field: coverSyntheticField, groupIndex: nil)
                        })

                        Button {
                            triggerWebImageSearch(for: coverSyntheticField, groupIndex: nil, scope: .photosAndCovers)
                        } label: {
                            EditorImageActionPillLabel(title: "Search", systemImage: "magnifyingglass")
                        }
                        .buttonStyle(.borderless)
                        .help("Search")

                        if let firstFieldImg = populatedFieldImages.first {
                            Button {
                                draft.coverBanner = firstFieldImg.ref
                            } label: {
                                EditorImageActionPillLabel(title: "Use \(firstFieldImg.label)", systemImage: "photo")
                            }
                            .buttonStyle(.borderless)
                            .help("Use \(firstFieldImg.label)")
                        }

                        Spacer(minLength: 0)

                        if draft.coverBanner != nil {
                            Button(role: .destructive) {
                                draft.coverBanner = nil
                            } label: {
                                Image(systemName: "trash")
                                    .font(.footnote.weight(.medium))
                                    .frame(width: 28, height: 28)
                            }
                            .buttonStyle(.borderless)
                            .help("Remove")
                            .accessibilityLabel("Remove Cover")
                        }
                    }
                }
            }
            .onChange(of: draft.coverBanner) { _, newCover in
                if newCover != nil && !isDocumentCoverEnabled {
                    isDocumentCoverEnabled = true
                }
            }

            ForEach(Array(groups.enumerated()), id: \.offset) { idx, group in
                Section {
                    ForEach(group.fields) { field in
                        editorControl(for: field, editableFields: editableFields, in: col)
                    }
                } header: {
                    if let title = group.header, !title.isEmpty {
                        CurioMobileSectionHeader(title)
                    } else if idx == 0 {
                        CurioMobileSectionHeader("Fields")
                    }
                }
                .textCase(nil)
            }

            if let col, col.containerKind == .collection {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Button {
                                    let prefix = "- [ ] "
                                    let cur = draft.pageBodyString
                                    draft.pageBodyString = cur.isEmpty ? prefix : (cur.hasSuffix("\n") ? cur + prefix : cur + "\n" + prefix)
                                } label: {
                                    Label("Checklist", systemImage: "checkmark.circle")
                                        .font(.caption.weight(.semibold))
                                }
                                .buttonStyle(.bordered)
                                .buttonBorderShape(.capsule)
                                .controlSize(.small)

                                Button {
                                    let prefix = "- "
                                    let cur = draft.pageBodyString
                                    draft.pageBodyString = cur.isEmpty ? prefix : (cur.hasSuffix("\n") ? cur + prefix : cur + "\n" + prefix)
                                } label: {
                                    Label("Bullet", systemImage: "list.bullet")
                                        .font(.caption.weight(.semibold))
                                }
                                .buttonStyle(.bordered)
                                .buttonBorderShape(.capsule)
                                .controlSize(.small)

                                Button {
                                    let prefix = "## "
                                    let cur = draft.pageBodyString
                                    draft.pageBodyString = cur.isEmpty ? prefix : (cur.hasSuffix("\n") ? cur + prefix : cur + "\n" + prefix)
                                } label: {
                                    Label("Heading", systemImage: "number")
                                        .font(.caption.weight(.semibold))
                                }
                                .buttonStyle(.bordered)
                                .buttonBorderShape(.capsule)
                                .controlSize(.small)
                            }
                        }

                        ZStack(alignment: .topLeading) {
                            if draft.pageBodyString.isEmpty {
                                Text("Optional Markdown notes, checklists (- [ ] task), headings (#), or [[Item Links]]…")
                                    .font(.body)
                                    .foregroundStyle(.tertiary)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 8)
                                    .allowsHitTesting(false)
                            }

                            TextEditor(
                                text: Binding(
                                    get: { draft.pageBodyString },
                                    set: { draft.pageBodyString = $0 }
                                )
                            )
                            .font(.body)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 112)
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    CurioMobileSectionHeader("Notes & Checklist")
                }
                .textCase(nil)
            }

            Section {
                Toggle("Pin", isOn: $draft.isFavorite)
            }

            if !isNewDocument {
                Section {
                    Button(role: .destructive) {
                        store.deleteDocument(draft.id)
                        if embeddedInDetailPane {
                            onFinishInlineEdit?()
                        } else {
                            dismiss()
                        }
                    } label: {
                        Label("Delete document", systemImage: "trash")
                    }
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            isEditorKeyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isEditorKeyboardVisible = false
        }
        .toolbar {
            if isEditorKeyboardVisible || focusedFieldID != nil || isAutoFillSearchFocused {
                ToolbarItem(placement: .principal) {
                    let focusOrder = focusableScalarFieldIDs(in: editableFields)
                    HStack(spacing: 4) {
                        if focusOrder.count > 1 && focusedFieldID != nil {
                            Button {
                                moveFieldFocus(by: -1, in: focusOrder)
                            } label: {
                                CurioAppleToolbarIcon("chevron.up")
                                    .frame(width: 32, height: 32)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Previous field")
                            .disabled(!canMoveFieldFocus(by: -1, in: focusOrder))
                            .curioKeepKeyboardOpenRegion()

                            Button {
                                moveFieldFocus(by: 1, in: focusOrder)
                            } label: {
                                CurioAppleToolbarIcon("chevron.down")
                                    .frame(width: 32, height: 32)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Next field")
                            .disabled(!canMoveFieldFocus(by: 1, in: focusOrder))
                            .curioKeepKeyboardOpenRegion()
                        }

                        Button {
                            focusedFieldID = nil
                            isAutoFillSearchFocused = false
                            CurioMobileKeyboardDismisser.dismiss()
                        } label: {
                            CurioAppleToolbarIcon("keyboard.chevron.compact.down")
                                .frame(width: 34, height: 32)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Hide Keyboard")
                    }
                    .padding(.horizontal, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75))
                }
            }
        }
        .curioMobileListEdgeBlur()
        .animation(reduceMotion ? nil : .snappy(duration: 0.22, extraBounce: 0), value: editableFields.map(\.id))
        .fullScreenCover(isPresented: $showBarcodeScanner) {
                MobileBarcodeStudioSheet(
                    store: store,
                    request: MobileBarcodeStudioRequest(
                        initialTab: .scan,
                        targetLabel: "Catalog Lookup",
                        preferredCollectionID: collectionID
                    ) { scannedCode, _ in
                        autoFillQuery = scannedCode
                        if let col {
                            triggerCatalogLookup(in: col)
                        }
                    }
                )
            }
            .alert("Offline Mode Is On", isPresented: $showOfflineConsentAlert) {
                Button("Keep Offline", role: .cancel) {}
                Button("Disable Offline Mode") {
                    CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
                    store.privacyRefreshRevision &+= 1
                    if let col { executeCatalogLookup(in: col) }
                }
            } message: {
                Text("Turn off Offline Mode to look up public catalog metadata?")
            }
            .alert(
                "Offline Mode Is On",
                isPresented: Binding(
                    get: { pendingOfflineWebImageSlot != nil },
                    set: { if !$0 { pendingOfflineWebImageSlot = nil } }
                )
            ) {
                Button("Keep Offline", role: .cancel) {
                    pendingOfflineWebImageSlot = nil
                }
                Button("Disable Offline Mode") {
                    let target = pendingOfflineWebImageSlot
                    pendingOfflineWebImageSlot = nil
                    CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
                    store.privacyRefreshRevision &+= 1
                    webImageSlotTarget = target
                }
            } message: {
                Text("Web Image & Logo Search connects to public HTTPS catalogs and brand domains. Turn off Offline Mode to search?")
            }
            .sheet(item: $webImageSlotTarget) { slotTarget in
                MobileWebImageSearchSheet(
                    store: store,
                    collectionID: collectionID,
                    initialQuery: "",
                    initialScope: slotTarget.scope
                ) { mediaRef in
                    assignImageMedia(mediaRef, to: slotTarget)
                }
                .presentationSizing(.page)
            }
            .sheet(item: $sharePayload) { payload in
                MobileActivityShareSheet(payload: payload)
                    .presentationDetents([.medium, .large])
            }
            .alert(
                "New Linked Document",
                isPresented: Binding(
                    get: { quickLinkTargetField != nil },
                    set: {
                        if !$0 {
                            quickLinkTargetField = nil
                            quickLinkTargetGroupIndex = nil
                        }
                    }
                )
            ) {
                TextField("Title", text: $quickLinkTitleInput)
                Button("Cancel", role: .cancel) {
                    quickLinkTitleInput = ""
                    quickLinkTargetField = nil
                    quickLinkTargetGroupIndex = nil
                }
                Button("Create") {
                    if let field = quickLinkTargetField {
                        let targetColID = field.configuration.targetCollectionID ?? collectionID
                        if let created = store.quickCreateLinkedDocument(in: targetColID, title: quickLinkTitleInput) {
                            if let slotIdx = quickLinkTargetGroupIndex {
                                updateGroupSlot(for: field, at: slotIdx, to: .documentRef(created.id))
                            } else if field.kind == .documentReference {
                                draft.values[field.id] = .documentRef(created.id)
                            } else if field.kind == .documents {
                                var existing: [UUID] = []
                                if case .documentRefs(let ids) = draft.values[field.id] {
                                    existing = ids
                                }
                                existing.append(created.id)
                                draft.values[field.id] = .documentRefs(existing)
                            }
                        }
                    }
                    quickLinkTitleInput = ""
                    quickLinkTargetField = nil
                    quickLinkTargetGroupIndex = nil
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem, let slotTarget = activeImageSlotTarget else { return }
                Task {
                    do {
                        guard let data = try await newItem.loadTransferable(type: Data.self) else { return }
                        let isLocked = col?.isLocked ?? false
                        let key = isLocked ? try store.vaultKeyManager.resolveOrCreateActiveKey() : nil
                        let ref = try store.mediaVault.ingestImageData(
                            data,
                            originalFilename: "photo.jpg",
                            encryptionKeyForLockedCollection: key
                        )
                        draftIngestedMediaRefs.append(ref)
                        assignImageMedia(ref, to: slotTarget)
                    } catch {
                        store.showToast(error.localizedDescription)
                    }
                }
            }
            .onAppear {
                if !autoFillQuery.isEmpty, let col {
                    triggerCatalogLookup(in: col)
                }
            }
            .onDisappear {
                cancelInFlightEditorTasks()
                if !didCommitSave && !draftIngestedMediaRefs.isEmpty {
                    cleanupUnreferencedDraftMedia()
                }
            }
    }

    private struct EditorGroup {
        var header: String?
        var fields: [FieldDefinition]
    }

    private func editorFieldGroups(_ fields: [FieldDefinition], groupingMode: CollectionGroupingMode) -> [EditorGroup] {
        var result: [EditorGroup] = []
        var currentHeader: String?
        var currentItems: [FieldDefinition] = []
        for f in fields {
            let sec = groupingMode == .sections ? f.configuration.sectionTitle : nil
            if let sec, !sec.isEmpty, !currentItems.isEmpty {
                result.append(EditorGroup(header: currentHeader, fields: currentItems))
                currentItems = []
                currentHeader = sec
            } else if let sec, !sec.isEmpty {
                currentHeader = sec
            }
            currentItems.append(f)
            if f.configuration.addDividerAfter {
                result.append(EditorGroup(header: currentHeader, fields: currentItems))
                currentItems = []
                currentHeader = nil
            }
        }
        if !currentItems.isEmpty {
            result.append(EditorGroup(header: currentHeader, fields: currentItems))
        }
        return result
    }

    private func focusableScalarFieldIDs(in editableFields: [FieldDefinition]) -> [UUID] {
        editableFields.compactMap { f in
            switch f.kind {
            case .text, .email, .url, .phone, .integer, .decimal, .currency, .timeInterval, .secret:
                return f.id
            default:
                return nil
            }
        }
    }

    private func canMoveFieldFocus(by delta: Int, in order: [UUID]) -> Bool {
        guard let current = focusedFieldID, let idx = order.firstIndex(of: current) else { return false }
        return order.indices.contains(idx + delta)
    }

    private func moveFieldFocus(by delta: Int, in order: [UUID]) {
        guard let current = focusedFieldID, let idx = order.firstIndex(of: current) else { return }
        let nextIdx = idx + delta
        if order.indices.contains(nextIdx) {
            focusedFieldID = order[nextIdx]
        } else {
            focusedFieldID = nil
        }
    }

    private func mobilePrompt(for field: FieldDefinition) -> String {
        switch field.kind {
        case .url:
            return "https://example.com"
        case .email:
            return "name@example.com"
        case .phone:
            return "Phone number"
        case .integer:
            return "0"
        case .decimal:
            return "0.0"
        case .currency:
            return "0.00"
        case .timeInterval:
            return "1h 30m or 90m"
        default:
            return (field.isPrimaryTitle || field.isRequired) ? "Required" : ""
        }
    }

    @ViewBuilder
    private func mobileFieldTitleLabel(_ field: FieldDefinition) -> some View {
        HStack(spacing: 3) {
            Text(field.name)
                .font(dynamicTypeSize.isAccessibilitySize ? .subheadline.weight(.medium) : .body)
                .foregroundStyle(dynamicTypeSize.isAccessibilitySize ? .secondary : .primary)
            if field.isPrimaryTitle || field.isRequired {
                Text("*")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder
    private func mobileLabeledTextInputRow(
        for field: FieldDefinition,
        editableFields: [FieldDefinition],
        text: Binding<String>,
        prompt: String,
        keyboardType: UIKeyboardType = .default,
        textContentType: UITextContentType? = nil,
        autocapitalization: TextInputAutocapitalization = .sentences,
        disableAutocorrection: Bool = false,
        trailingAligned: Bool = false,
        suffixCaption: String? = nil,
        validationWarning: String? = nil
    ) -> some View {
        let focusOrder = focusableScalarFieldIDs(in: editableFields)
        let hasNextField: Bool = {
            guard let idx = focusOrder.firstIndex(of: field.id) else { return false }
            return idx + 1 < focusOrder.count
        }()
        let requiredFlag = field.isPrimaryTitle || field.isRequired

        let inputControl = HStack(spacing: 6) {
            TextField("", text: text, prompt: Text(prompt))
                .keyboardType(keyboardType)
                .textContentType(textContentType)
                .textInputAutocapitalization(autocapitalization)
                .autocorrectionDisabled(disableAutocorrection)
                .multilineTextAlignment(
                    dynamicTypeSize.isAccessibilitySize
                        ? .leading
                        : (trailingAligned ? .trailing : .leading)
                )
                .focused($focusedFieldID, equals: field.id)
                .submitLabel(hasNextField ? .next : .done)
                .onSubmit {
                    if hasNextField {
                        moveFieldFocus(by: 1, in: focusOrder)
                    } else {
                        focusedFieldID = nil
                    }
                }
                .accessibilityLabel(requiredFlag ? "\(field.name), required" : field.name)

            if let validationWarning, !validationWarning.isEmpty {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .accessibilityLabel(validationWarning)
            }

            if let suffixCaption, !suffixCaption.isEmpty {
                Text(suffixCaption)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }

        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                mobileFieldTitleLabel(field)
                inputControl
            }
            .padding(.vertical, 2)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                mobileFieldTitleLabel(field)
                    .frame(minWidth: 88, idealWidth: 108, maxWidth: 138, alignment: .leading)
                inputControl
            }
        }
    }

    @ViewBuilder
    private func editorControl(
        for field: FieldDefinition,
        editableFields: [FieldDefinition],
        in col: CollectionSchema?
    ) -> some View {
        let current = draft.values[field.id] ?? .empty

        switch field.kind {
        case .text:
            mobileLabeledTextInputRow(
                for: field,
                editableFields: editableFields,
                text: Binding(
                    get: { current.stringValue },
                    set: { draft.values[field.id] = $0.isEmpty ? .empty : .text($0) }
                ),
                prompt: mobilePrompt(for: field)
            )

        case .email:
            mobileLabeledTextInputRow(
                for: field,
                editableFields: editableFields,
                text: Binding(
                    get: { current.stringValue },
                    set: { draft.values[field.id] = $0.isEmpty ? .empty : .text($0) }
                ),
                prompt: mobilePrompt(for: field),
                keyboardType: .emailAddress,
                textContentType: .emailAddress,
                autocapitalization: .never,
                disableAutocorrection: true
            )

        case .url:
            mobileLabeledTextInputRow(
                for: field,
                editableFields: editableFields,
                text: Binding(
                    get: { current.stringValue },
                    set: { draft.values[field.id] = $0.isEmpty ? .empty : .text($0) }
                ),
                prompt: mobilePrompt(for: field),
                keyboardType: .URL,
                textContentType: .URL,
                autocapitalization: .never,
                disableAutocorrection: true
            )

        case .phone:
            mobileLabeledTextInputRow(
                for: field,
                editableFields: editableFields,
                text: Binding(
                    get: { current.stringValue },
                    set: { draft.values[field.id] = $0.isEmpty ? .empty : .text($0) }
                ),
                prompt: mobilePrompt(for: field),
                keyboardType: .phonePad,
                textContentType: .telephoneNumber
            )

        case .multilineText:
            MobileRichTextEditorCard(
                title: field.name,
                rawText: Binding(
                    get: { current.stringValue },
                    set: { draft.values[field.id] = $0.isEmpty ? .empty : .text($0) }
                ),
                placeholder: "Write \(field.name.lowercased()) with rich formatting, lists, or checklists…",
                isRequired: field.isPrimaryTitle || field.isRequired,
                accentHex: store.collections.first(where: { $0.id == collectionID })?.accentHex ?? "#007AFF"
            )

        case .codeBlock:
            MobileCodeBlockEditorCard(
                title: field.name,
                configuredLanguage: field.configuration.codeLanguage,
                showLineNumbers: field.configuration.showCodeLineNumbers,
                rawText: Binding(
                    get: { current.stringValue },
                    set: { draft.values[field.id] = $0.isEmpty ? .empty : .text($0) }
                )
            )
            .padding(.vertical, 4)

        case .barcode:
            MobileBarcodeFieldEditorCard(
                title: field.name,
                symbology: field.configuration.barcodeSymbology,
                rawText: Binding(
                    get: { current.stringValue },
                    set: { draft.values[field.id] = $0.isEmpty ? .empty : .text($0) }
                ),
                onOpenStudio: {
                    let docTitle = draft.primaryTitle(fields: store.fields(for: collectionID))
                    store.openBarcodeStudio(
                        tab: current.stringValue.isEmpty ? .scan : .generate,
                        title: docTitle == "Untitled" ? "" : docTitle,
                        payload: current.stringValue,
                        symbology: field.configuration.barcodeSymbology,
                        targetLabel: field.name
                    ) { nextCode, _ in
                        draft.values[field.id] = nextCode.isEmpty ? .empty : .text(nextCode)
                    }
                }
            )
            .padding(.vertical, 4)

        case .address:
            CurioAddressEditorCardView(
                title: field.name,
                fieldDefaultMapDisplay: field.configuration.documentMapDisplay,
                value: Binding(
                    get: { draft.values[field.id] ?? .empty },
                    set: { draft.values[field.id] = $0.isEmpty ? .empty : $0 }
                )
            )
            .padding(.vertical, 4)

        case .integer:
            let rawInt: String = {
                if let raw = numericInputs[field.id] { return raw }
                if case .integer(let v) = current { return String(v) }
                return ""
            }()
            let trimmedInt = rawInt.trimmingCharacters(in: .whitespacesAndNewlines)
            let intWarning = (!trimmedInt.isEmpty && Int64(trimmedInt) == nil) ? "Enter a whole number" : nil

            mobileLabeledTextInputRow(
                for: field,
                editableFields: editableFields,
                text: Binding(
                    get: { rawInt },
                    set: { str in
                        numericInputs[field.id] = str
                        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                        if let parsed = Int64(trimmed) {
                            draft.values[field.id] = .integer(parsed)
                        } else if trimmed.isEmpty {
                            draft.values.removeValue(forKey: field.id)
                        }
                    }
                ),
                prompt: "0",
                keyboardType: .numberPad,
                trailingAligned: true,
                validationWarning: intWarning
            )

        case .decimal, .currency:
            let rawDec: String = {
                if let raw = numericInputs[field.id] { return raw }
                if let n = current.numericValue, n.isFinite {
                    return (n.truncatingRemainder(dividingBy: 1) == 0 && abs(n) < 1e15)
                        ? String(FieldValue.clampedInt64(n))
                        : String(n)
                }
                return ""
            }()
            let trimmedDec = rawDec.trimmingCharacters(in: .whitespacesAndNewlines)
            let decWarning: String? = {
                guard !trimmedDec.isEmpty else { return nil }
                guard let norm = FieldValue.parseFlexibleNumberString(trimmedDec), Double(norm) != nil else {
                    return "Enter a valid number"
                }
                return nil
            }()

            mobileLabeledTextInputRow(
                for: field,
                editableFields: editableFields,
                text: Binding(
                    get: { rawDec },
                    set: { str in
                        numericInputs[field.id] = str
                        if let normalized = FieldValue.parseFlexibleNumberString(str) {
                            if field.kind == .currency,
                               let dec = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")) {
                                draft.values[field.id] = .currency(dec)
                            } else if let parsed = Double(normalized) {
                                draft.values[field.id] = .decimal(parsed)
                            }
                        } else if str.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            draft.values.removeValue(forKey: field.id)
                        }
                    }
                ),
                prompt: mobilePrompt(for: field),
                keyboardType: .decimalPad,
                trailingAligned: true,
                suffixCaption: field.kind == .currency ? (field.configuration.currencyCode ?? "USD") : nil,
                validationWarning: decWarning
            )

        case .timeInterval:
            let rawDur: String = {
                if let raw = numericInputs[field.id] { return raw }
                if case .timeInterval(let sec) = current {
                    return FieldValue.timeInterval(sec).stringValue
                }
                return current.stringValue
            }()
            let trimmedDur = rawDur.trimmingCharacters(in: .whitespacesAndNewlines)
            let durWarning = (!trimmedDur.isEmpty && FieldValue.parseDurationSeconds(trimmedDur) == nil)
                ? "Use formats like 1h 30m, 45m, or 90"
                : nil

            mobileLabeledTextInputRow(
                for: field,
                editableFields: editableFields,
                text: Binding(
                    get: { rawDur },
                    set: { str in
                        numericInputs[field.id] = str
                        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                        if trimmed.isEmpty {
                            draft.values.removeValue(forKey: field.id)
                        } else if let sec = FieldValue.parseDurationSeconds(trimmed) {
                            draft.values[field.id] = .timeInterval(sec)
                        }
                    }
                ),
                prompt: mobilePrompt(for: field),
                autocapitalization: .never,
                disableAutocorrection: true,
                trailingAligned: true,
                validationWarning: durWarning
            )

        case .checkbox:
            Toggle(field.name, isOn: Binding(
                get: {
                    if case .boolean(let b) = current { return b }
                    return false
                },
                set: { draft.values[field.id] = .boolean($0) }
            ))

        case .rating:
            let stars = FieldValue.clampedInt((current.numericValue ?? 0).rounded())
            LabeledContent(field.name) {
                HStack(spacing: 0) {
                    ForEach(1...5, id: \.self) { idx in
                        Button {
                            draft.values[field.id] = .integer(Int64(idx == stars ? 0 : idx))
                        } label: {
                            Image(systemName: idx <= stars ? "star.fill" : "star")
                                .foregroundStyle(idx <= stars ? Color.yellow : Color.secondary)
                                .frame(width: 34, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(field.name)
            .accessibilityValue("\(stars) of 5 stars")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    draft.values[field.id] = .integer(Int64(min(5, stars + 1)))
                case .decrement:
                    draft.values[field.id] = .integer(Int64(max(0, stars - 1)))
                @unknown default:
                    break
                }
            }

        case .date:
            let hasDate: Bool = {
                if case .date = current { return true }
                return false
            }()
            LabeledContent {
                if hasDate {
                    HStack(spacing: 4) {
                        DatePicker(
                            field.name,
                            selection: Binding(
                                get: {
                                    if case .date(let d) = current { return d }
                                    return Date()
                                },
                                set: { draft.values[field.id] = .date($0) }
                            ),
                            displayedComponents: .date
                        )
                        .labelsHidden()
                        .accessibilityLabel(field.name)

                        Button {
                            draft.values.removeValue(forKey: field.id)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Clear \(field.name)")
                    }
                } else {
                    Button("Set Date") {
                        draft.values[field.id] = .date(Date())
                    }
                    .buttonStyle(.borderless)
                }
            } label: {
                mobileFieldTitleLabel(field)
            }

        case .color:
            LabeledContent(field.name) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        ForEach(swatchChoices, id: \.self) { hex in
                            Button {
                                draft.values[field.id] = .color(hex)
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 24, height: 24)
                                    .overlay(
                                        Circle().strokeBorder(
                                            current.stringValue.caseInsensitiveCompare(hex) == .orderedSame ? Color.primary : .clear,
                                            lineWidth: 2
                                        )
                                    )
                                    .frame(width: 34, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(field.name) color: \(CurioColorAccessibility.colorName(forHex: hex))")
                            .accessibilityAddTraits(current.stringValue.caseInsensitiveCompare(hex) == .orderedSame ? .isSelected : [])
                        }
                    }
                }
                .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 16)
            }

        case .select:
            let opts = store.resolvedOptions(for: field)
            Picker(field.name, selection: Binding(
                get: { current.stringValue },
                set: { draft.values[field.id] = $0.isEmpty ? .empty : .select($0) }
            )) {
                Text("None").tag("")
                ForEach(opts) { opt in
                    Text(opt.name).tag(opt.name)
                }
            }

        case .multiSelect:
            let opts = store.resolvedOptions(for: field)
            let selected: [String] = {
                if case .multiSelect(let arr) = current { return arr }
                return []
            }()
            NavigationLink {
                List(opts) { opt in
                    let has = selected.contains(opt.name)
                    Button {
                        var next = selected
                        if has { next.removeAll { $0 == opt.name } }
                        else { next.append(opt.name) }
                        draft.values[field.id] = next.isEmpty ? .empty : .multiSelect(next)
                    } label: {
                        HStack {
                            Circle()
                                .fill(Color(hex: opt.colorHex))
                                .frame(width: 10, height: 10)
                            Text(opt.name)
                                .foregroundStyle(.primary)
                            Spacer()
                            if has {
                                Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                    .accessibilityAddTraits(has ? .isSelected : [])
                }
                .curioMobileListEdgeBlur()
                .navigationTitle(field.name)
            } label: {
                LabeledContent(field.name) {
                    Text(selected.isEmpty ? "None" : selected.joined(separator: ", "))
                        .lineLimit(1)
                }
            }

        case .image:
            let loadedImage: UIImage? = {
                guard case .media(let ref) = current else { return nil }
                return store.loadUIImage(for: ref, in: collectionID, preferOriginal: false)
            }()
            LabeledContent(field.name) {
                HStack(alignment: .center, spacing: 8) {
                    if let img = loadedImage {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 38, height: 38)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        EditorImageActionPillLabel(title: "Upload", systemImage: "arrow.up.to.line")
                    }
                    .buttonStyle(.borderless)
                    .help("Upload")
                    .simultaneousGesture(TapGesture().onEnded {
                        activeImageSlotTarget = EditorImageSlotTarget(field: field, groupIndex: nil)
                    })

                    if field.configuration.allowWebImageSearch {
                        Button {
                            triggerWebImageSearch(for: field, groupIndex: nil)
                        } label: {
                            EditorImageActionPillLabel(title: "Search", systemImage: "magnifyingglass")
                        }
                        .buttonStyle(.borderless)
                        .help("Search")
                    }
                }
            }
            .contextMenu {
                if let img = loadedImage {
                    Button {
                        UIPasteboard.general.image = img
                        store.showToast("Copied image")
                    } label: {
                        Label("Copy Image", systemImage: "doc.on.doc")
                    }
                }

                Button {
                    guard let pasted = UIPasteboard.general.image,
                          let data = pasted.pngData() ?? pasted.jpegData(compressionQuality: 0.92) else {
                        store.showToast("No image on clipboard")
                        return
                    }
                    do {
                        let isLocked = col?.isLocked ?? false
                        let key = isLocked ? try store.vaultKeyManager.resolveOrCreateActiveKey() : nil
                        let ref = try store.mediaVault.ingestImageData(
                            data,
                            originalFilename: "pasted.png",
                            encryptionKeyForLockedCollection: key
                        )
                        draft.values[field.id] = .media(ref)
                        store.showToast("Pasted image")
                    } catch {
                        store.showToast(error.localizedDescription)
                    }
                } label: {
                    Label("Paste Image", systemImage: "doc.on.clipboard")
                }

                if field.configuration.allowWebImageSearch {
                    Button {
                        triggerWebImageSearch(for: field, groupIndex: nil)
                    } label: {
                        Label("Search…", systemImage: "magnifyingglass")
                    }
                }

                if let img = loadedImage {
                    Button {
                        sharePayload = MobileSharePayload(items: [img])
                    } label: {
                        Label("Share Image…", systemImage: "square.and.arrow.up")
                    }

                    Divider()

                    Button(role: .destructive) {
                        draft.values.removeValue(forKey: field.id)
                    } label: {
                        Label("Remove Image", systemImage: "trash")
                    }
                }
            }

        case .attachment:
            MobileAttachmentEditorControlView(
                store: store,
                fieldTitle: field.name,
                collectionID: collectionID,
                value: Binding(
                    get: { draft.values[field.id] ?? .empty },
                    set: { next in
                        if next.isEmpty {
                            draft.values.removeValue(forKey: field.id)
                        } else {
                            draft.values[field.id] = next
                        }
                    }
                )
            )

        case .secret:
            let isRevealed = revealedSecretFieldIDs.contains(field.id)
            let secretBinding = Binding<String>(
                get: { secretInputs[field.id] ?? "" },
                set: { secretInputs[field.id] = $0 }
            )
            let promptStr = current.isEmpty ? "Enter secret…" : "•••••••• (enter to replace)"
            let secretRowControls = HStack(spacing: 8) {
                if isRevealed {
                    TextField("", text: secretBinding, prompt: Text(promptStr))
                        .font(.system(.body, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focusedFieldID, equals: field.id)
                        .accessibilityLabel(field.name)
                } else {
                    SecureField("", text: secretBinding, prompt: Text(promptStr))
                        .textContentType(.password)
                        .focused($focusedFieldID, equals: field.id)
                        .accessibilityLabel(field.name)
                }
                Button {
                    CurioSymbolMicroMotion.fireLightImpact()
                    withAnimation(CurioSymbolMicroMotion.revealSpring) {
                        if isRevealed {
                            _ = revealedSecretFieldIDs.remove(field.id)
                        } else {
                            _ = revealedSecretFieldIDs.insert(field.id)
                        }
                    }
                } label: {
                    Image(systemName: isRevealed ? "eye.slash" : "eye")
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .help(isRevealed ? "Hide" : "Reveal")
                .accessibilityLabel(isRevealed ? "Hide \(field.name)" : "Reveal \(field.name)")
            }

            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    mobileFieldTitleLabel(field)
                    secretRowControls
                }
                .padding(.vertical, 2)
            } else {
                HStack(alignment: .center, spacing: 12) {
                    mobileFieldTitleLabel(field)
                        .frame(minWidth: 88, idealWidth: 108, maxWidth: 138, alignment: .leading)
                    secretRowControls
                }
            }

        case .documentReference:
            let targetColID = field.configuration.targetCollectionID ?? collectionID
            let candidates = store.documents(in: targetColID).filter { $0.id != draft.id }
            let targetFields = store.fields(for: targetColID)
            HStack {
                Picker(field.name, selection: Binding<UUID?>(
                    get: {
                        if case .documentRef(let id) = current { return id }
                        return nil
                    },
                    set: { id in
                        if let id { draft.values[field.id] = .documentRef(id) }
                        else { draft.values.removeValue(forKey: field.id) }
                    }
                )) {
                    Text("None").tag(UUID?.none)
                    ForEach(candidates) { cand in
                        Text(cand.primaryTitle(fields: targetFields)).tag(UUID?.some(cand.id))
                    }
                }
                Button {
                    quickLinkTitleInput = ""
                    quickLinkTargetGroupIndex = nil
                    quickLinkTargetField = field
                } label: {
                    Image(systemName: "plus.circle")
                        .foregroundStyle(Color.accentColor)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("New Linked Document")
            }

        case .documents:
            let targetColID = field.configuration.targetCollectionID ?? collectionID
            let candidates = store.documents(in: targetColID).filter { $0.id != draft.id }
            let targetFields = store.fields(for: targetColID)
            let currentIDs: [UUID] = {
                if case .documentRefs(let ids) = current { return ids }
                return []
            }()
            NavigationLink {
                List {
                    Section {
                        ForEach(candidates) { cand in
                            let has = currentIDs.contains(cand.id)
                            Button {
                                var next = currentIDs
                                if has { next.removeAll { $0 == cand.id } }
                                else { next.append(cand.id) }
                                draft.values[field.id] = next.isEmpty ? .empty : .documentRefs(next)
                            } label: {
                                HStack {
                                    Text(cand.primaryTitle(fields: targetFields))
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    if has {
                                        Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                                    }
                                }
                            }
                            .accessibilityAddTraits(has ? .isSelected : [])
                        }
                    }
                    Section {
                        Button {
                            quickLinkTitleInput = ""
                            quickLinkTargetGroupIndex = nil
                            quickLinkTargetField = field
                        } label: {
                            Label("New Document", systemImage: "plus")
                        }
                    }
                }
                .curioMobileListEdgeBlur()
                .navigationTitle(field.name)
            } label: {
                LabeledContent(field.name) {
                    Text(currentIDs.isEmpty ? "None" : "\(currentIDs.count) linked")
                }
            }

        case .group:
            editorGroupControl(for: field, in: col)

        default:
            TextField(field.name, text: Binding(
                get: { current.stringValue },
                set: { draft.values[field.id] = $0.isEmpty ? .empty : .text($0) }
            ))
        }
    }

    @ViewBuilder
    private func editorGroupControl(for field: FieldDefinition, in col: CollectionSchema?) -> some View {
        let items = field.normalizedGroupItems(from: draft.values[field.id])
        let singular = field.groupSingularItemLabel
        let isDynamic = field.configuration.groupRepeatMode == .dynamic

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(field.name)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if !isDynamic {
                    Text("\(items.count) \(items.count == 1 ? "field" : "fields")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            ForEach(groupSlotRows(for: field, items: items)) { row in
                let idx = row.index
                let slotVal = row.value
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text("\(singular) #\(idx + 1)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if isDynamic {
                            Button(role: .destructive) {
                                removeGroupSlot(for: field, at: idx)
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundStyle(.red)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(singular) #\(idx + 1)")
                        }
                    }

                    groupSlotInput(for: field, slotIndex: idx, value: slotVal, in: col)
                }
                .padding(10)
                .background(
                    Color(.tertiarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
            }

            if isDynamic {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    appendGroupSlot(for: field)
                } label: {
                    Label("Add \(singular)", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.medium))
                }
                .buttonStyle(.borderless)
                .padding(.top, 2)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func groupSlotInput(
        for field: FieldDefinition,
        slotIndex: Int,
        value: FieldValue,
        in col: CollectionSchema?
    ) -> some View {
        let itemKind = field.configuration.groupItemKind ?? .text
        let placeholder = "\(field.groupSingularItemLabel) #\(slotIndex + 1)"

        switch itemKind {
        case .text:
            TextField(placeholder, text: Binding(
                get: { value.stringValue },
                set: { updateGroupSlot(for: field, at: slotIndex, to: $0.isEmpty ? .empty : .text($0)) }
            ))

        case .timeInterval:
            let durKey = "\(field.id.uuidString):dur:\(slotIndex)"
            TextField("\(placeholder) (e.g. 45m)", text: Binding(
                get: {
                    if let raw = groupSecretInputs[durKey] { return raw }
                    return value.stringValue
                },
                set: { str in
                    groupSecretInputs[durKey] = str
                    let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.isEmpty {
                        updateGroupSlot(for: field, at: slotIndex, to: .empty)
                    } else if let sec = FieldValue.parseDurationSeconds(trimmed) {
                        updateGroupSlot(for: field, at: slotIndex, to: .timeInterval(sec))
                    }
                }
            ))

        case .email:
            TextField(placeholder, text: Binding(
                get: { value.stringValue },
                set: { updateGroupSlot(for: field, at: slotIndex, to: $0.isEmpty ? .empty : .text($0)) }
            ))
            .keyboardType(.emailAddress)
            .textInputAutocapitalization(.never)

        case .url:
            TextField(placeholder, text: Binding(
                get: { value.stringValue },
                set: { updateGroupSlot(for: field, at: slotIndex, to: $0.isEmpty ? .empty : .text($0)) }
            ))
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)

        case .phone:
            TextField(placeholder, text: Binding(
                get: { value.stringValue },
                set: { updateGroupSlot(for: field, at: slotIndex, to: $0.isEmpty ? .empty : .text($0)) }
            ))
            .keyboardType(.phonePad)

        case .multilineText:
            MobileRichTextEditorCard(
                title: placeholder,
                rawText: Binding(
                    get: { value.stringValue },
                    set: { updateGroupSlot(for: field, at: slotIndex, to: $0.isEmpty ? .empty : .text($0)) }
                ),
                placeholder: placeholder,
                isCompactGroupItem: true,
                accentHex: store.collections.first(where: { $0.id == collectionID })?.accentHex ?? "#007AFF"
            )

        case .codeBlock:
            TextEditor(text: Binding(
                get: { value.stringValue },
                set: { updateGroupSlot(for: field, at: slotIndex, to: $0.isEmpty ? .empty : .text($0)) }
            ))
            .font(.system(.footnote, design: .monospaced))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)
            .frame(minHeight: 64)

        case .address:
            CurioAddressEditorCardView(
                title: placeholder,
                fieldDefaultMapDisplay: field.configuration.documentMapDisplay,
                value: Binding(
                    get: { value },
                    set: { updateGroupSlot(for: field, at: slotIndex, to: $0.isEmpty ? .empty : $0) }
                ),
                isCompactGroupItem: true
            )

        case .integer:
            let intKey = "\(field.id.uuidString):int:\(slotIndex)"
            TextField(placeholder, text: Binding(
                get: {
                    if let raw = groupSecretInputs[intKey] { return raw }
                    if case .integer(let v) = value { return String(v) }
                    return ""
                },
                set: { str in
                    groupSecretInputs[intKey] = str
                    let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let parsed = Int64(trimmed) {
                        updateGroupSlot(for: field, at: slotIndex, to: .integer(parsed))
                    } else if trimmed.isEmpty {
                        updateGroupSlot(for: field, at: slotIndex, to: .empty)
                    }
                }
            ))
            .keyboardType(.numberPad)

        case .decimal, .currency:
            let decKey = "\(field.id.uuidString):dec:\(slotIndex)"
            TextField(placeholder, text: Binding(
                get: {
                    if let raw = groupSecretInputs[decKey] { return raw }
                    if let n = value.numericValue, n.isFinite {
                        return (n.truncatingRemainder(dividingBy: 1) == 0 && abs(n) < 1e15)
                            ? String(FieldValue.clampedInt64(n))
                            : String(n)
                    }
                    return ""
                },
                set: { str in
                    groupSecretInputs[decKey] = str
                    let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.isEmpty {
                        updateGroupSlot(for: field, at: slotIndex, to: .empty)
                    } else if let normalized = FieldValue.parseFlexibleNumberString(trimmed) {
                        if itemKind == .currency,
                           let dec = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")) {
                            updateGroupSlot(for: field, at: slotIndex, to: .currency(dec))
                        } else if let parsed = Double(normalized) {
                            updateGroupSlot(for: field, at: slotIndex, to: .decimal(parsed))
                        }
                    }
                }
            ))
            .keyboardType(.decimalPad)

        case .checkbox:
            Toggle(placeholder, isOn: Binding(
                get: {
                    if case .boolean(let b) = value { return b }
                    return false
                },
                set: { updateGroupSlot(for: field, at: slotIndex, to: .boolean($0)) }
            ))

        case .rating:
            HStack {
                let stars = FieldValue.clampedInt((value.numericValue ?? 0).rounded())
                ForEach(1...5, id: \.self) { idx in
                    Button {
                        updateGroupSlot(for: field, at: slotIndex, to: .integer(Int64(idx == stars ? 0 : idx)))
                    } label: {
                        Image(systemName: idx <= stars ? "star.fill" : "star")
                            .foregroundStyle(idx <= stars ? Color.yellow : Color.secondary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }

        case .date:
            DatePicker(
                placeholder,
                selection: Binding(
                    get: {
                        if case .date(let d) = value { return d }
                        return Date()
                    },
                    set: { updateGroupSlot(for: field, at: slotIndex, to: .date($0)) }
                ),
                displayedComponents: .date
            )
            .labelsHidden()

        case .color:
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(swatchChoices, id: \.self) { hex in
                        Button {
                            updateGroupSlot(for: field, at: slotIndex, to: .color(hex))
                        } label: {
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 22, height: 22)
                                .overlay(
                                    Circle().strokeBorder(
                                        value.stringValue.caseInsensitiveCompare(hex) == .orderedSame ? Color.primary : .clear,
                                        lineWidth: 2
                                    )
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 16)

        case .select:
            let opts = store.resolvedOptions(for: field)
            Picker(placeholder, selection: Binding(
                get: { value.stringValue },
                set: { updateGroupSlot(for: field, at: slotIndex, to: $0.isEmpty ? .empty : .select($0)) }
            )) {
                Text("None").tag("")
                ForEach(opts) { opt in
                    Text(opt.name).tag(opt.name)
                }
            }

        case .multiSelect:
            let opts = store.resolvedOptions(for: field)
            let selected: [String] = {
                if case .multiSelect(let arr) = value { return arr }
                return []
            }()
            NavigationLink {
                List(opts) { opt in
                    let has = selected.contains(opt.name)
                    Button {
                        var next = selected
                        if has { next.removeAll { $0 == opt.name } }
                        else { next.append(opt.name) }
                        updateGroupSlot(for: field, at: slotIndex, to: next.isEmpty ? .empty : .multiSelect(next))
                    } label: {
                        HStack {
                            Circle()
                                .fill(Color(hex: opt.colorHex))
                                .frame(width: 10, height: 10)
                            Text(opt.name)
                                .foregroundStyle(.primary)
                            Spacer()
                            if has {
                                Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                }
                .curioMobileListEdgeBlur()
                .navigationTitle(placeholder)
            } label: {
                LabeledContent("Selected") {
                    Text(selected.isEmpty ? "None" : selected.joined(separator: ", "))
                        .lineLimit(1)
                }
            }

        case .image:
            let loadedImage: UIImage? = {
                guard case .media(let ref) = value else { return nil }
                return store.loadUIImage(for: ref, in: collectionID, preferOriginal: false)
            }()
            HStack(alignment: .center, spacing: 8) {
                if let img = loadedImage {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 38, height: 38)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    EditorImageActionPillLabel(title: "Upload", systemImage: "arrow.up.to.line")
                }
                .buttonStyle(.borderless)
                .help("Upload")
                .simultaneousGesture(TapGesture().onEnded {
                    activeImageSlotTarget = EditorImageSlotTarget(field: field, groupIndex: slotIndex)
                })

                if field.configuration.allowWebImageSearch {
                    Button {
                        triggerWebImageSearch(for: field, groupIndex: slotIndex)
                    } label: {
                        EditorImageActionPillLabel(title: "Search", systemImage: "magnifyingglass")
                    }
                    .buttonStyle(.borderless)
                    .help("Search")
                }

                Spacer(minLength: 0)
            }

        case .attachment:
            MobileAttachmentEditorControlView(
                store: store,
                fieldTitle: placeholder,
                collectionID: collectionID,
                value: Binding(
                    get: { value },
                    set: { updateGroupSlot(for: field, at: slotIndex, to: $0.isEmpty ? .empty : $0) }
                ),
                compact: true
            )

        case .secret:
            let secKey = "\(field.id.uuidString):\(slotIndex)"
            SecureField(
                value.isEmpty ? placeholder : "\(placeholder) (••••••)",
                text: Binding(
                    get: { groupSecretInputs[secKey] ?? "" },
                    set: { groupSecretInputs[secKey] = $0 }
                )
            )
            .textContentType(.password)

        case .documentReference:
            let targetColID = field.configuration.targetCollectionID ?? collectionID
            let candidates = store.documents(in: targetColID).filter { $0.id != draft.id }
            let targetFields = store.fields(for: targetColID)
            HStack {
                Picker(placeholder, selection: Binding<UUID?>(
                    get: {
                        if case .documentRef(let id) = value { return id }
                        return nil
                    },
                    set: { id in
                        if let id { updateGroupSlot(for: field, at: slotIndex, to: .documentRef(id)) }
                        else { updateGroupSlot(for: field, at: slotIndex, to: .empty) }
                    }
                )) {
                    Text("None").tag(UUID?.none)
                    ForEach(candidates) { cand in
                        Text(cand.primaryTitle(fields: targetFields)).tag(UUID?.some(cand.id))
                    }
                }
                Button {
                    quickLinkTitleInput = ""
                    quickLinkTargetField = field
                    quickLinkTargetGroupIndex = slotIndex
                } label: {
                    Image(systemName: "plus.circle")
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("New Linked Document")
            }

        default:
            TextField(placeholder, text: Binding(
                get: { value.stringValue },
                set: { updateGroupSlot(for: field, at: slotIndex, to: $0.isEmpty ? .empty : .text($0)) }
            ))
        }
    }

    private struct EditorImageActionPillLabel: View {
        let title: String
        let systemImage: String

        nonisolated init(title: String, systemImage: String) {
            self.title = title
            self.systemImage = systemImage
        }

        var body: some View {
            HStack(alignment: .center, spacing: 4.5) {
                Image(systemName: systemImage)
                    .font(.caption.weight(.semibold))
                    .frame(width: 13, height: 13, alignment: .center)
                Text(title)
                    .font(.footnote.weight(.medium))
            }
            .foregroundStyle(Color.accentColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background(Color.accentColor.opacity(0.12), in: Capsule())
            .fixedSize()
        }
    }

    private func assignImageMedia(_ mediaRef: MediaReference, to target: EditorImageSlotTarget) {
        if target.field.id == DocumentRecord.coverBannerEncryptionContextID {
            draft.coverBanner = mediaRef
        } else if let idx = target.groupIndex {
            updateGroupSlot(for: target.field, at: idx, to: .media(mediaRef))
        } else {
            draft.values[target.field.id] = .media(mediaRef)
        }
    }

    private func updateGroupSlot(for field: FieldDefinition, at index: Int, to newValue: FieldValue) {
        var items = field.normalizedGroupItems(from: draft.values[field.id])
        while items.count <= index {
            items.append(.empty)
        }
        items[index] = newValue
        draft.values[field.id] = .group(items)
    }

    private static func fallbackSlotUUID(fieldID: UUID, index: Int) -> UUID {
        var bytes = fieldID.uuid
        let idx = UInt32(clamping: index &+ 1)
        bytes.12 ^= UInt8((idx >> 24) & 0xFF)
        bytes.13 ^= UInt8((idx >> 16) & 0xFF)
        bytes.14 ^= UInt8((idx >> 8) & 0xFF)
        bytes.15 ^= UInt8(idx & 0xFF)
        return UUID(uuid: bytes)
    }

    private func groupSlotRows(for field: FieldDefinition, items: [FieldValue]) -> [GroupSlotRow] {
        let existing = groupSlotIDs[field.id] ?? []
        return items.enumerated().map { idx, val in
            let rowID = idx < existing.count ? existing[idx] : Self.fallbackSlotUUID(fieldID: field.id, index: idx)
            return GroupSlotRow(id: rowID, index: idx, value: val)
        }
    }

    private func materializedSlotIDs(for field: FieldDefinition, count: Int) -> [UUID] {
        let existing = groupSlotIDs[field.id] ?? []
        return (0..<count).map { idx in
            idx < existing.count ? existing[idx] : Self.fallbackSlotUUID(fieldID: field.id, index: idx)
        }
    }

    private func appendGroupSlot(for field: FieldDefinition) {
        var items = field.normalizedGroupItems(from: draft.values[field.id])
        var ids = materializedSlotIDs(for: field, count: items.count)
        items.append(.empty)
        ids.append(UUID())
        groupSlotIDs[field.id] = ids
        draft.values[field.id] = .group(items)
    }

    private func removeGroupSlot(for field: FieldDefinition, at index: Int) {
        var items = field.normalizedGroupItems(from: draft.values[field.id])
        guard items.indices.contains(index) else { return }
        var ids = materializedSlotIDs(for: field, count: items.count)
        items.remove(at: index)
        ids.remove(at: index)
        groupSlotIDs[field.id] = ids.isEmpty ? nil : ids
        let prefix = "\(field.id.uuidString):"
        var shiftedSecrets: [String: String] = [:]
        for (k, v) in groupSecretInputs {
            if k.hasPrefix(prefix), let oldIdx = Int(k.dropFirst(prefix.count)) {
                if oldIdx < index {
                    shiftedSecrets[k] = v
                } else if oldIdx > index {
                    shiftedSecrets["\(prefix)\(oldIdx - 1)"] = v
                }
            } else {
                shiftedSecrets[k] = v
            }
        }
        groupSecretInputs = shiftedSecrets
        draft.values[field.id] = items.isEmpty ? .empty : .group(items)
    }

    private func triggerWebImageSearch(
        for field: FieldDefinition,
        groupIndex: Int?,
        scope: WebImageSearchScope? = nil
    ) {
        let slot = EditorImageSlotTarget(field: field, groupIndex: groupIndex, scope: scope)
        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            pendingOfflineWebImageSlot = slot
        } else {
            webImageSlotTarget = slot
        }
    }

    private func updateInstantCatalogPreview(
        query rawText: String,
        in col: CollectionSchema,
        categoryOverride: CatalogCategory? = nil
    ) {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            if trimmed.isEmpty {
                autoFillResults = []
            }
            return
        }
        let activeCategory = categoryOverride ?? resolvedAutoFillCategory(for: col)
        autoFillResults = store.coreStore.searchInstantCatalog(
            query: trimmed,
            category: activeCategory,
            limit: 12
        )
    }

    private func triggerCatalogLookup(in col: CollectionSchema) {
        let q = autoFillQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !q.isEmpty {
            let instantHits = store.coreStore.searchInstantCatalog(
                query: q,
                category: resolvedAutoFillCategory(for: col),
                limit: 12
            )
            if !instantHits.isEmpty {
                autoFillResults = instantHits
            }
        }
        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            showOfflineConsentAlert = true
            return
        }
        executeCatalogLookup(in: col)
    }

    private func resolvedAutoFillCategory(for col: CollectionSchema) -> CatalogCategory {
        if let override = autoFillCategoryOverride {
            return override
        }
        if col.catalogCategory == .customREST && col.customCatalogConfig == nil {
            return .books
        }
        return col.catalogCategory
    }

    private func cancelInFlightEditorTasks() {
        catalogSearchTask?.cancel()
        catalogSearchTask = nil
        catalogSearchGeneration &+= 1
        isSearchingCatalog = false
        coverDownloadTask?.cancel()
        coverDownloadTask = nil
        isDownloadingCover = false
    }

    private func cleanupUnreferencedDraftMedia() {
        guard !draftIngestedMediaRefs.isEmpty else { return }
        var referencedSHAs = Set<String>()
        for doc in store.documentsByID.values {
            if let cover = doc.coverBanner {
                referencedSHAs.insert(cover.sha256)
            }
            for val in doc.values.values {
                switch val {
                case .media(let ref):
                    referencedSHAs.insert(ref.sha256)
                case .group(let items):
                    for item in items {
                        if case .media(let ref) = item {
                            referencedSHAs.insert(ref.sha256)
                        }
                    }
                default:
                    break
                }
            }
        }
        for ref in draftIngestedMediaRefs where !referencedSHAs.contains(ref.sha256) {
            try? store.mediaVault.deleteUnreferencedMedia(ref)
        }
        draftIngestedMediaRefs.removeAll()
    }

    private func executeCatalogLookup(in col: CollectionSchema) {
        let q = autoFillQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        let activeCategory = resolvedAutoFillCategory(for: col)
        let instantHits = store.coreStore.searchInstantCatalog(query: q, category: activeCategory, limit: 12)
        if !instantHits.isEmpty && autoFillResults.isEmpty {
            autoFillResults = instantHits
        }
        catalogSearchTask?.cancel()
        catalogSearchGeneration &+= 1
        let generation = catalogSearchGeneration
        isSearchingCatalog = true
        catalogSearchTask = Task { @MainActor in
            defer {
                if generation == catalogSearchGeneration {
                    isSearchingCatalog = false
                }
            }
            do {
                let hits = try await store.coreStore.searchHybridCatalog(
                    query: q,
                    category: activeCategory,
                    customConfig: col.customCatalogConfig
                )
                guard !Task.isCancelled, generation == catalogSearchGeneration else { return }
                autoFillResults = hits
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, generation == catalogSearchGeneration else { return }
                store.showToast(error.localizedDescription)
                if instantHits.isEmpty {
                    autoFillResults = []
                }
            }
        }
    }

    private func applyCatalogResult(_ item: CatalogSearchItem, in col: CollectionSchema) {
        var cFields = store.fields(for: col.id)
        if let pendingCover = pendingUnsavedCoverField,
           !cFields.contains(where: { $0.id == pendingCover.id }) {
            cFields.append(pendingCover)
        }
        let activeCategory = autoFillCategoryOverride ?? col.catalogCategory

        if item.artworkURL != nil, !cFields.contains(where: { $0.isCoverImage || $0.kind == .image }) {
            let newCover = FieldDefinition(
                collectionID: col.id,
                name: "Cover",
                kind: .image,
                sortOrder: cFields.count,
                isCoverImage: true,
                showInTable: false
            )
            pendingUnsavedCoverField = newCover
            cFields.append(newCover)
        }

        numericInputs.removeAll()
        draft.values = CatalogService.applyCatalogItem(
            item,
            coverMedia: nil,
            to: cFields,
            existingValues: draft.values
        )
        autoFillResults = []

        coverDownloadTask?.cancel()
        guard item.artworkURL != nil else {
            isDownloadingCover = false
            return
        }
        isDownloadingCover = true
        coverDownloadTask = Task { @MainActor in
            defer { isDownloadingCover = false }
            do {
                let encKey = col.isLocked ? try store.vaultKeyManager.resolveOrCreateActiveKey() : nil
                guard !Task.isCancelled else { return }
                if let coverRef = await store.catalogService.resolveAndIngestArtwork(
                    for: item,
                    category: activeCategory,
                    into: store.mediaVault,
                    encryptionKey: encKey
                ), !Task.isCancelled {
                    draftIngestedMediaRefs.append(coverRef)
                    var latestFields = store.fields(for: col.id)
                    if let pendingCover = pendingUnsavedCoverField,
                       !latestFields.contains(where: { $0.id == pendingCover.id }) {
                        latestFields.append(pendingCover)
                    }
                    if let targetCover = latestFields.first(where: \.isCoverImage) ?? latestFields.first(where: { $0.kind == .image }) {
                        draft.values[targetCover.id] = .media(coverRef)
                    }
                }
            } catch {
                if !Task.isCancelled {
                    store.showToast(error.localizedDescription)
                }
            }
        }
    }

    private func commitSave() {
        if isDownloadingCover {
            return
        }
        do {
            for (fid, plain) in secretInputs where !plain.isEmpty {
                let env = try store.cipher.encrypt(
                    plaintext: plain,
                    collectionID: collectionID,
                    fieldID: fid,
                    docID: draft.id
                )
                draft.values[fid] = .secret(env)
            }
            if let pendingCover = pendingUnsavedCoverField,
               !store.fields(for: collectionID).contains(where: { $0.id == pendingCover.id }) {
                store.saveField(pendingCover)
                pendingUnsavedCoverField = nil
            }
            let allFields = store.fields(for: collectionID)
            for groupField in allFields where groupField.kind == .group && groupField.configuration.groupItemKind == .secret {
                let prefix = "\(groupField.id.uuidString):"
                var items = groupField.normalizedGroupItems(from: draft.values[groupField.id])
                var didEncryptAny = false
                for (secKey, plain) in groupSecretInputs where secKey.hasPrefix(prefix) && !plain.isEmpty {
                    if let idx = Int(secKey.dropFirst(prefix.count)) {
                        let env = try store.cipher.encrypt(
                            plaintext: plain,
                            collectionID: collectionID,
                            fieldID: groupField.id,
                            docID: draft.id
                        )
                        while items.count <= idx { items.append(.empty) }
                        items[idx] = .secret(env)
                        didEncryptAny = true
                    }
                }
                if didEncryptAny {
                    draft.values[groupField.id] = .group(items)
                }
            }
        } catch {
            store.showToast(error.localizedDescription)
            return
        }
        if store.saveDocument(draft, isNew: isNewDocument) {
            didCommitSave = true
            if embeddedInDetailPane {
                onFinishInlineEdit?()
            } else {
                dismiss()
            }
        }
    }
}

