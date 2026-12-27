import Accessibility
import Charts
import CryptoKit
import CurioCore
import PhotosUI
import SwiftUI
import UIKit


// MARK: - 1. Native iOS Document Detail View (Calm, Low-Density, 1:1 Mac Verbiage)

public struct MobileDocumentDetailView: View {
    @Bindable var store: MobileWorkspaceStore
    public let documentID: UUID
    public var showsNewDocumentInToolbar: Bool = true

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.colorScheme) private var colorScheme
    @State private var isEditingInline: Bool = false
    @State private var inlineSaveTrigger: Int = 0
    @State private var showNewDocSheet: Bool = false
    @State private var showFieldsSheet: Bool = false
    @State private var showQuickRecipesSheet: Bool = false
    @State private var sharePayload: MobileSharePayload?
    @State private var revealedSecrets: [UUID: String] = [:]
    @State private var revealedGroupSecrets: [String: String] = [:]
    @State private var duplicatedDocumentID: UUID?
    @State private var webImageTargetField: FieldDefinition?
    @State private var pendingOfflineWebImageField: FieldDefinition?
    @State private var showCoverPhotoPicker: Bool = false
    @State private var selectedCoverPhotoItem: PhotosPickerItem?
    @State private var showCoverWebSearch: Bool = false
    @State private var isNoteKeyboardActive: Bool = false
    @State private var showAddToNoteSheet: Bool = false
    @State private var showMoveDestinationSheet: Bool = false
    @State private var didCopyShortID: Bool = false

    public init(store: MobileWorkspaceStore, documentID: UUID, showsNewDocumentInToolbar: Bool = true) {
        self.store = store
        self.documentID = documentID
        self.showsNewDocumentInToolbar = showsNewDocumentInToolbar
    }

    public var body: some View {
        if let doc = store.documentsByID[documentID],
           let col = store.collections.first(where: { $0.id == doc.collectionID }) {
            let accessible = store.isCollectionAccessible(col)
            let fields = store.fields(for: col.id)
            let visibleFields = accessible ? fields.filter {
                store.coreStore.shouldDisplayFieldInDocument($0, on: doc, collectionFields: fields)
            } : []
            let bannerResolution = accessible ? doc.resolvedDocumentBannerMedia(fields: visibleFields) : nil
            let bannerMedia = bannerResolution?.media
            let optedInBannerFieldID = bannerResolution?.sourceField?.id

            let groups = accessible ? groupedFields(
                allFields: fields,
                doc: doc,
                groupingMode: col.groupingMode,
                excludedFieldID: optedInBannerFieldID
            ) : []

            Group {
                if !accessible {
                    VStack(spacing: 16) {
                        Image(systemName: "lock.shield.fill")
                            .font(.largeTitle)
                            .imageScale(.large)
                            .foregroundStyle(Color.blue)
                            .curioLockSymbolEffects(failedAttemptCount: store.passphraseFailureRevision)
                        Text("\(col.name) Is Protected")
                            .font(.title3.weight(.semibold))
                        Text("Authenticate with Face ID or your passphrase to view this \(col.containerKind.isNoteContainer ? "note" : "document").")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 36)
                        Button("Unlock") {
                            store.requestUnlockCollection(col)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.systemGroupedBackground))
                } else if isEditingInline {
                    MobileDocumentEditorSheet(
                        store: store,
                        collectionID: col.id,
                        existingDocument: doc,
                        embeddedInDetailPane: true,
                        externalSaveTrigger: inlineSaveTrigger,
                        onFinishInlineEdit: {
                            isEditingInline = false
                            if store.inlineEditingDocumentID == doc.id {
                                store.inlineEditingDocumentID = nil
                            }
                        }
                    )
                    .id(doc.id)
                } else if col.containerKind.isNoteContainer {
                    MobileNoteCanvasDetailView(store: store, note: doc, container: col)
                        .id(doc.id)
                        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                            withAnimation(.snappy(duration: 0.18, extraBounce: 0)) {
                                isNoteKeyboardActive = true
                            }
                        }
                        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                            withAnimation(.snappy(duration: 0.18, extraBounce: 0)) {
                                isNoteKeyboardActive = false
                            }
                        }
                } else if horizontalSizeClass == .regular {
                    padInspectorDetailBody(
                        doc: doc,
                        col: col,
                        fields: fields,
                        bannerMedia: bannerMedia,
                        groups: groups
                    )
                } else {
                    List {
                        if let bannerMedia {
                            Section {
                                MobileVaultThumbnailView(
                                    store: store,
                                    mediaRef: bannerMedia,
                                    collectionID: col.id,
                                    preferOriginal: true,
                                    maxPixelDimension: 1400
                                ) { img in
                                    Image(uiImage: img)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 156)
                                        .clipped()
                                        .contextMenu {
                                            coverBannerContextMenu(doc: doc, image: img)
                                        } preview: {
                                            Image(uiImage: img)
                                                .resizable()
                                                .scaledToFit()
                                                .frame(maxWidth: 300, maxHeight: 300)
                                                .padding(8)
                                        }
                                } placeholder: {
                                    Rectangle()
                                        .fill(Color(.tertiarySystemGroupedBackground))
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 156)
                                }
                                .listRowInsets(EdgeInsets())
                            }
                        }

                        ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                            Section {
                                ForEach(group.fields) { field in
                                    detailFieldRow(field: field, doc: doc, col: col)
                                }
                            } header: {
                                if let title = group.header, !title.isEmpty {
                                    CurioMobileSectionHeader(title)
                                }
                            }
                            .textCase(nil)
                        }

                        if col.containerKind == .collection {
                            Section {
                                MobileDocumentLinkedNotesSection(store: store, document: doc)
                            }
                        }

                        Section {
                            Button {
                                UIPasteboard.general.string = doc.shortID
                                store.showToast("Copied Short ID")
                            } label: {
                                LabeledContent("Short ID") {
                                    Text(doc.shortID)
                                        .font(.system(.footnote, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .foregroundStyle(.primary)

                            LabeledContent("Updated") {
                                Text(doc.updatedAt.formatted(date: .abbreviated, time: .shortened))
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .curioMobileListEdgeBlur()
                }
            }
            .navigationTitle(
                !accessible
                    ? col.name
                    : (col.containerKind.isNoteContainer && !isEditingInline
                        ? (horizontalSizeClass == .regular ? "" : col.name)
                        : doc.primaryTitle(fields: fields))
            )
            .navigationBarTitleDisplayMode((horizontalSizeClass == .regular || col.containerKind.isNoteContainer || isEditingInline || !accessible) ? .inline : .large)
            .curioMobileCompactNavigationTitle(
                !accessible
                    ? col.name
                    : (col.containerKind.isNoteContainer && !isEditingInline
                        ? (horizontalSizeClass == .regular ? "" : col.name)
                        : doc.primaryTitle(fields: fields))
            )
            .navigationBarBackButtonHidden(isEditingInline)
            .navigationDestination(item: $duplicatedDocumentID) { newID in
                MobileDocumentDetailView(store: store, documentID: newID)
            }
            .onAppear {
                if !accessible {
                    revealedSecrets = [:]
                    revealedGroupSecrets = [:]
                }
                if store.inlineEditingDocumentID == documentID && accessible {
                    isEditingInline = true
                }
            }
            .onDisappear {
                revealedSecrets = [:]
                revealedGroupSecrets = [:]
            }
            .onChange(of: documentID) { _, nextID in
                isEditingInline = (store.inlineEditingDocumentID == nextID)
                revealedSecrets = [:]
                revealedGroupSecrets = [:]
            }
            .onChange(of: store.isAppLocked) { _, locked in
                if locked {
                    revealedSecrets = [:]
                    revealedGroupSecrets = [:]
                    isEditingInline = false
                }
            }
            .onChange(of: store.unlockedCollectionIDs) { _, _ in
                if !store.isCollectionAccessible(col) {
                    revealedSecrets = [:]
                    revealedGroupSecrets = [:]
                    isEditingInline = false
                }
            }
            .onChange(of: store.privacyRefreshRevision) { _, _ in
                if !store.isCollectionAccessible(col) {
                    revealedSecrets = [:]
                    revealedGroupSecrets = [:]
                    isEditingInline = false
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase != .active {
                    revealedSecrets = [:]
                    revealedGroupSecrets = [:]
                }
            }
            .onChange(of: store.inlineEditingDocumentID) { _, nextInlineID in
                if nextInlineID == documentID {
                    isEditingInline = true
                } else if isEditingInline && nextInlineID == nil {
                    isEditingInline = false
                }
            }
            .modifier(
                MobileDocumentDetailToolbarModifier(
                    isEditingInline: isEditingInline,
                    isRegularWidth: horizontalSizeClass == .regular,
                    isNoteContainer: col.containerKind.isNoteContainer,
                    isNoteKeyboardActive: isNoteKeyboardActive,
                    showsNewDocumentButton: showsNewDocumentInToolbar,
                    showsInlineEditButton: !col.containerKind.isNoteContainer,
                    isAccessible: store.isCollectionAccessible(col),
                    isFavorite: doc.isFavorite,
                    shareSummaryText: store.formattedDocumentSummaryText(for: doc),
                    onCancelInlineEdit: {
                        isEditingInline = false
                        if store.inlineEditingDocumentID == doc.id {
                            store.inlineEditingDocumentID = nil
                        }
                    },
                    onSaveInlineEdit: {
                        inlineSaveTrigger &+= 1
                    },
                    onDismissNoteKeyboard: {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    },
                    onStartInlineEdit: {
                        isEditingInline = true
                        store.inlineEditingDocumentID = doc.id
                    },
                    onNewDocument: {
                        if col.containerKind.isNoteContainer {
                            _ = store.createAndOpenNewNote(
                                in: col.id,
                                isSplitView: horizontalSizeClass == .regular
                            )
                        } else {
                            showNewDocSheet = true
                        }
                    },
                    onOpenFields: {
                        showFieldsSheet = true
                    },
                    onTogglePin: {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        store.toggleFavorite(doc.id)
                    },
                    onShareSheet: {
                        sharePayload = MobileSharePayload(items: [store.formattedDocumentSummaryText(for: doc)])
                    },
                    menuContent: {
                        if horizontalSizeClass != .regular || col.containerKind.isNoteContainer {
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                store.toggleFavorite(doc.id)
                            } label: {
                                Label(
                                    doc.isFavorite ? (col.containerKind.isNoteContainer ? "Unpin Note" : "Unpin") : (col.containerKind.isNoteContainer ? "Pin Note" : "Pin"),
                                    systemImage: doc.isFavorite ? "pin.slash" : "pin"
                                )
                            }
                        }

                        if col.containerKind.isNoteContainer && store.isCollectionAccessible(col) {
                            MobileNoteTagsEllipsisSubmenu(store: store, note: doc, showsManageTagsAction: true)
                        }

                        let isNote = col.containerKind.isNoteContainer
                        if store.isCollectionAccessible(col) {
                            if !isNote {
                                Button {
                                    isEditingInline = true
                                    store.inlineEditingDocumentID = doc.id
                                } label: {
                                    Label("Edit Document", systemImage: "pencil")
                                }
                            }

                            Button {
                                if isNote {
                                    _ = store.createAndOpenNewNote(in: col.id, isSplitView: horizontalSizeClass == .regular)
                                } else {
                                    showNewDocSheet = true
                                }
                            } label: {
                                Label(isNote ? "New Note" : "New Document", systemImage: isNote ? "square.and.pencil" : "doc.badge.plus")
                            }

                            if !isNote {
                                Button {
                                    showFieldsSheet = true
                                } label: {
                                    Label("Fields", systemImage: "slider.horizontal.3")
                                }
                            }

                            Divider()
                        }

                        if !isNote {
                            Button {
                                showAddToNoteSheet = true
                            } label: {
                                Label("Add to Note…", systemImage: "note.text.badge.plus")
                            }
                        }

                        Button {
                            sharePayload = MobileSharePayload(items: [store.formattedDocumentSummaryText(for: doc)])
                        } label: {
                            Label(isNote ? "Share Note…" : "Share Document…", systemImage: "square.and.arrow.up")
                        }

                        Divider()

                        Button {
                            showCoverPhotoPicker = true
                        } label: {
                            Label(doc.coverBanner == nil ? "Upload Cover…" : "Replace Cover…", systemImage: "arrow.up.to.line")
                        }

                        if !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
                            Button {
                                showCoverWebSearch = true
                            } label: {
                                Label("Search Cover…", systemImage: "magnifyingglass")
                            }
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

                        Button {
                            UIPasteboard.general.string = store.formattedDocumentSummaryText(for: doc)
                            store.showToast(isNote ? "Copied note" : "Copied summary")
                        } label: {
                            Label(isNote ? "Copy Note" : "Copy Summary", systemImage: "doc.on.doc")
                        }

                        Button {
                            UIPasteboard.general.string = "curio://open?id=\(doc.shortID)"
                            store.showToast("Copied curio:// link")
                        } label: {
                            Label("Copy Link", systemImage: "link")
                        }

                        if !isNote {
                            Button {
                                UIPasteboard.general.string = store.documentJSONString(for: doc)
                                store.showToast("Copied JSON")
                            } label: {
                                Label("Copy JSON", systemImage: "curlybraces")
                            }
                        }

                        Divider()

                        Button {
                            if let copy = store.duplicateDocument(doc.id) {
                                duplicatedDocumentID = copy.id
                            }
                        } label: {
                            Label(isNote ? "Duplicate Note" : "Duplicate Document", systemImage: "plus.square.on.square")
                        }

                        let moveTargets = store.unlockedCollections.filter { target in
                            guard target.id != col.id else { return false }
                            return isNote ? target.containerKind.isNoteContainer : target.containerKind == .collection
                        }
                        if !moveTargets.isEmpty {
                            Button {
                                showMoveDestinationSheet = true
                            } label: {
                                Label(isNote ? "Move to Notebook…" : "Move to Collection…", systemImage: isNote ? "book.pages" : "folder.badge.gearshape")
                            }
                        }

                        Button {
                            store.regenerateShortID(for: doc.id)
                        } label: {
                            Label("New Short ID", systemImage: "arrow.clockwise")
                        }

                        Divider()

                        Button(role: .destructive) {
                            store.deleteDocument(doc.id)
                            dismiss()
                        } label: {
                            Label(isNote ? "Delete Note" : "Delete Document", systemImage: "trash")
                        }
                    }
                )
            )
            .sheet(isPresented: $showNewDocSheet) {
                MobileDocumentEditorSheet(
                    store: store,
                    collectionID: col.id
                )
            }
            .sheet(isPresented: $showFieldsSheet) {
                MobileFieldsManagerSheet(store: store, collectionID: col.id)
            }
            .sheet(isPresented: $showQuickRecipesSheet) {
                MobileQuickRecipesSheet(
                    store: store,
                    initialCollectionID: col.id,
                    initialSourceDocumentID: doc.id
                )
            }
            .sheet(item: $sharePayload) { payload in
                MobileActivityShareSheet(payload: payload)
                    .presentationDetents([.medium, .large])
            }
            .modifier(
                MobileDocumentDetailDestinationSheetsModifier(
                    store: store,
                    documentID: doc.id,
                    collectionID: col.id,
                    isNoteContainer: col.containerKind.isNoteContainer,
                    isSplitView: horizontalSizeClass == .regular,
                    showAddToNoteSheet: $showAddToNoteSheet,
                    showMoveDestinationSheet: $showMoveDestinationSheet
                )
            )
            .photosPicker(
                isPresented: $showCoverPhotoPicker,
                selection: $selectedCoverPhotoItem,
                matching: .images
            )
            .onChange(of: selectedCoverPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self) {
                        store.attachDocumentCoverImageData(data, filename: "cover.jpg", to: doc.id)
                    }
                    selectedCoverPhotoItem = nil
                }
            }
            .sheet(isPresented: $showCoverWebSearch) {
                MobileWebImageSearchSheet(
                    store: store,
                    collectionID: col.id,
                    initialQuery: "",
                    initialScope: .photosAndCovers
                ) { mediaRef in
                    store.setDocumentCoverBanner(mediaRef, for: doc.id)
                }
                .presentationSizing(.page)
            }
            .sheet(item: $webImageTargetField) { targetField in
                MobileWebImageSearchSheet(
                    store: store,
                    collectionID: col.id,
                    initialQuery: "",
                    initialScope: nil
                ) { mediaRef in
                    var updated = doc
                    updated.values[targetField.id] = .media(mediaRef)
                    _ = store.saveDocument(updated, isNew: false)
                }
                .presentationSizing(.page)
            }
            .alert(
                "Offline Mode Is On",
                isPresented: Binding(
                    get: { pendingOfflineWebImageField != nil },
                    set: { if !$0 { pendingOfflineWebImageField = nil } }
                )
            ) {
                Button("Keep Offline", role: .cancel) {
                    pendingOfflineWebImageField = nil
                }
                Button("Disable Offline Mode") {
                    let target = pendingOfflineWebImageField
                    pendingOfflineWebImageField = nil
                    CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
                    store.privacyRefreshRevision &+= 1
                    webImageTargetField = target
                }
            } message: {
                Text("Web Image & Logo Search connects to public HTTPS catalogs and brand domains. Turn off Offline Mode to search?")
            }
        } else {
            ContentUnavailableView("Document Unavailable", systemImage: "doc.questionmark")
        }
    }

    @ViewBuilder
    private func detailImageContextMenu(
        field: FieldDefinition,
        image: UIImage?,
        doc: DocumentRecord,
        col: CollectionSchema
    ) -> some View {
        if let image {
            Button {
                UIPasteboard.general.image = image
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
                let key = col.isLocked ? try store.vaultKeyManager.resolveOrCreateActiveKey() : nil
                let ref = try store.mediaVault.ingestImageData(
                    data,
                    originalFilename: "pasted.png",
                    encryptionKeyForLockedCollection: key
                )
                var updated = doc
                updated.values[field.id] = .media(ref)
                _ = store.saveDocument(updated, isNew: false)
                store.showToast("Pasted image")
            } catch {
                store.showToast(error.localizedDescription)
            }
        } label: {
            Label("Paste Image", systemImage: "doc.on.clipboard")
        }

        if field.configuration.allowWebImageSearch {
            Button {
                if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
                    pendingOfflineWebImageField = field
                } else {
                    webImageTargetField = field
                }
            } label: {
                Label("Search…", systemImage: "magnifyingglass")
            }
        }

        if let image {
            Button {
                sharePayload = MobileSharePayload(items: [image])
            } label: {
                Label("Share Image…", systemImage: "square.and.arrow.up")
            }

            Divider()

            Button(role: .destructive) {
                var updated = doc
                updated.values.removeValue(forKey: field.id)
                _ = store.saveDocument(updated, isNew: false)
                store.showToast("Removed image")
            } label: {
                Label("Remove Image", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func fieldRowContextMenu(field: FieldDefinition, doc: DocumentRecord) -> some View {
        let plainValue: String = {
            if field.kind == .secret {
                return revealedSecrets[field.id] ?? ""
            }
            if field.kind == .group && field.configuration.groupItemKind == .secret {
                return ""
            }
            return store.displayString(for: field, on: doc)
        }()

        if !plainValue.isEmpty {
            let rawBarcodePayload = doc.values[field.id]?.stringValue ?? plainValue
            let isSensitiveBarcode = field.kind == .barcode
                && CurioBarcodeClipboardHelper.containsSensitiveBarcodeCredentials(rawBarcodePayload)

            Button {
                if field.kind == .secret {
                    store.copySensitiveSecret(plainValue)
                } else if field.kind == .barcode {
                    CurioBarcodeClipboardHelper.copyText(rawBarcodePayload, forceSensitive: isSensitiveBarcode)
                    store.showToast(isSensitiveBarcode ? "Copied (local only — clears in 45s)" : "Copied \(field.name)")
                } else {
                    UIPasteboard.general.string = plainValue
                    store.showToast("Copied \(field.name)")
                }
            } label: {
                Label("Copy Value", systemImage: "doc.on.doc")
            }

            Button {
                let valueToCopy = field.kind == .barcode ? rawBarcodePayload : plainValue
                let pair = "\(field.name): \(valueToCopy)"
                if field.kind == .secret {
                    store.copySensitiveSecret(pair)
                } else if field.kind == .barcode {
                    CurioBarcodeClipboardHelper.copyText(pair, forceSensitive: isSensitiveBarcode)
                    store.showToast(isSensitiveBarcode ? "Copied (local only — clears in 45s)" : "Copied field & value")
                } else {
                    UIPasteboard.general.string = pair
                    store.showToast("Copied field & value")
                }
            } label: {
                Label("Copy Field & Value", systemImage: "list.clipboard")
            }

            Divider()
        }

        if field.kind == .address {
            let addr = AddressFieldValue.from(doc.values[field.id])
            if let mapsURL = addr.appleMapsURL {
                Button {
                    CurioAddressPlatformBridge.openExternalURL(mapsURL)
                } label: {
                    Label("Open in Apple Maps", systemImage: "map")
                }
            }
            if let dirURL = addr.appleMapsDirectionsURL {
                Button {
                    CurioAddressPlatformBridge.openExternalURL(dirURL)
                } label: {
                    Label("Get Directions", systemImage: "arrow.triangle.turn.up.right.diamond")
                }
            }
        }

        if let col = store.collections.first(where: { $0.id == doc.collectionID }),
           store.isCollectionAccessible(col) {
            Button {
                isEditingInline = true
                store.inlineEditingDocumentID = doc.id
            } label: {
                Label("Edit Document", systemImage: "pencil")
            }
        }
    }

    private struct FieldGroup {
        var header: String?
        var fields: [FieldDefinition]
    }

    @ViewBuilder
    private func coverBannerContextMenu(doc: DocumentRecord, image: UIImage) -> some View {
        Button {
            showCoverPhotoPicker = true
        } label: {
            Label("Upload…", systemImage: "arrow.up.to.line")
        }

        if !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            Button {
                showCoverWebSearch = true
            } label: {
                Label("Search…", systemImage: "magnifyingglass")
            }
        }

        Button {
            UIPasteboard.general.image = image
            store.showToast("Copied cover image")
        } label: {
            Label("Copy Cover Image", systemImage: "doc.on.doc")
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

    @ViewBuilder
    private func padInspectorDetailBody(
        doc: DocumentRecord,
        col: CollectionSchema,
        fields: [FieldDefinition],
        bannerMedia: MediaReference?,
        groups: [FieldGroup]
    ) -> some View {
        let docTitle = doc.primaryTitle(fields: fields)
        let cardBorderColor = colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.055)

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Notion-Style Optional Document Cover Banner & Title Stage
                if let bannerMedia {
                    VStack(alignment: .leading, spacing: 0) {
                        MobileVaultThumbnailView(
                            store: store,
                            mediaRef: bannerMedia,
                            collectionID: col.id,
                            preferOriginal: true,
                            maxPixelDimension: 1600
                        ) { img in
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(maxWidth: .infinity)
                                .frame(height: 184)
                                .clipped()
                                .contextMenu {
                                    coverBannerContextMenu(doc: doc, image: img)
                                } preview: {
                                    Image(uiImage: img)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(maxWidth: 320, maxHeight: 320)
                                        .padding(8)
                                }
                        } placeholder: {
                            Rectangle()
                                .fill(Color(.tertiarySystemGroupedBackground))
                                .frame(maxWidth: .infinity)
                                .frame(height: 184)
                        }

                        Divider()

                        HStack(alignment: .center, spacing: 12) {
                            CurioMobileBadgeIcon(systemName: col.iconName, colorHex: col.accentHex, size: 28)

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(docTitle)
                                        .font(.title3.weight(.bold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(2)
                                        .minimumScaleFactor(0.8)
                                    if doc.isFavorite {
                                        Image(systemName: "pin.fill")
                                            .font(.caption)
                                            .foregroundStyle(Color(hex: "#FF9500"))
                                            .transition(.scale(scale: 0.7).combined(with: .opacity))
                                    }
                                }
                                .animation(CurioSymbolMicroMotion.quickSpring, value: doc.isFavorite)
                                Text(col.name)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                    }
                    .background(
                        Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(cardBorderColor, lineWidth: 0.75)
                    )
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.18 : 0.03), radius: 6, y: 2)
                } else {
                    // Clean Document Title Header when there is no cover artwork
                    HStack(alignment: .center, spacing: 12) {
                        CurioMobileBadgeIcon(systemName: col.iconName, colorHex: col.accentHex, size: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(docTitle)
                                    .font(.title3.weight(.bold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                                    .minimumScaleFactor(0.8)
                                if doc.isFavorite {
                                    Image(systemName: "pin.fill")
                                        .font(.footnote)
                                        .foregroundStyle(Color(hex: "#FF9500"))
                                        .transition(.scale(scale: 0.7).combined(with: .opacity))
                                }
                            }
                            .animation(CurioSymbolMicroMotion.quickSpring, value: doc.isFavorite)
                            Text(col.name)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
                }

                if col.containerKind == .collection {
                    MobileDocumentLinkedNotesSection(store: store, document: doc)
                        .padding(16)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                // Mac-Inspired Stacked Field Inspector Cards
                ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                    let nonPrimaryFields = group.fields.filter { !$0.isPrimaryTitle }
                    let displayedFields = nonPrimaryFields.isEmpty ? group.fields : nonPrimaryFields

                    if !displayedFields.isEmpty {
                        VStack(alignment: .leading, spacing: 7) {
                            if let title = group.header, !title.isEmpty {
                                CurioMobileSectionHeader(title)
                                    .padding(.horizontal, 6)
                            }

                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(displayedFields.enumerated()), id: \.element.id) { idx, field in
                                    padStackedFieldRow(field: field, doc: doc, col: col)
                                    if idx < displayedFields.count - 1 {
                                        Divider()
                                            .padding(.leading, 18)
                                    }
                                }
                            }
                            .background(
                                Color(.secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(cardBorderColor, lineWidth: 0.75)
                            )
                            .shadow(color: .black.opacity(colorScheme == .dark ? 0.16 : 0.025), radius: 4, y: 1.5)
                        }
                    }
                }

                // Compact Metadata Footer Card (Short ID & Updated)
                HStack(spacing: 16) {
                    Button {
                        UIPasteboard.general.string = doc.shortID
                        CurioSymbolMicroMotion.fireLightImpact()
                        withAnimation(CurioSymbolMicroMotion.quickSpring) {
                            didCopyShortID = true
                        }
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 1_200_000_000)
                            withAnimation(.easeOut(duration: 0.2)) {
                                didCopyShortID = false
                            }
                        }
                        store.showToast("Copied Short ID")
                    } label: {
                        HStack(spacing: 6) {
                            Text("Short ID")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                            Text(doc.shortID)
                                .font(.system(.footnote, design: .monospaced).weight(.semibold))
                                .foregroundStyle(didCopyShortID ? CurioSymbolMicroMotion.confirmGreen : .primary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color(.tertiarySystemGroupedBackground), in: Capsule())
                            Image(systemName: didCopyShortID ? "checkmark" : "doc.on.doc")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(didCopyShortID ? AnyShapeStyle(CurioSymbolMicroMotion.confirmGreen) : AnyShapeStyle(.tertiary))
                                .curioCopyCheckmarkTransition()
                        }
                        .padding(.vertical, 2)
                        .padding(.horizontal, 4)
                        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)

                    Spacer(minLength: 12)

                    Text("Updated \(doc.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 13)
                .background(
                    Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(cardBorderColor, lineWidth: 0.75)
                )
            }
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.horizontal, 24)
            .padding(.top, 14)
            .padding(.bottom, 32)
        }
        .curioMobileFluidScroll(axes: .vertical)
        .background(Color(.systemGroupedBackground))
    }

    @ViewBuilder
    private func padStackedFieldRow(field: FieldDefinition, doc: DocumentRecord, col: CollectionSchema) -> some View {
        let evalVal = FormulaAndSummaryEngine.evaluateField(field, for: doc, in: store.formulaContext)

        VStack(alignment: .leading, spacing: 5) {
            Text(field.name)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)

            switch field.kind {
            case .image:
                if case .media(let ref) = doc.values[field.id] {
                    MobileVaultThumbnailView(
                        store: store,
                        mediaRef: ref,
                        collectionID: col.id,
                        preferOriginal: false,
                        maxPixelDimension: 320
                    ) { loadedImage in
                        let rawW = max(1, loadedImage.size.width)
                        let rawH = max(1, loadedImage.size.height)
                        let scale = min(96.0 / rawW, 96.0 / rawH)
                        Image(uiImage: loadedImage)
                            .resizable()
                            .frame(width: max(32, rawW * scale), height: max(32, rawH * scale))
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.65)
                            )
                    } placeholder: {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color(.tertiarySystemGroupedBackground))
                            .frame(width: 64, height: 64)
                    }
                } else if case .text(let rawSrc) = doc.values[field.id],
                          let remoteURL = FieldValue.normalizedRemoteImageURL(from: rawSrc) {
                    MobilePendingRemoteImageCardView(
                        store: store, docID: doc.id, collectionID: col.id, fieldID: field.id,
                        rawSource: rawSrc, remoteURL: remoteURL, accentHex: col.accentHex,
                        onSearchReplacement: field.configuration.allowWebImageSearch ? {
                            if CurioPrivacyPolicy.shared.isOfflineModeEnabled { pendingOfflineWebImageField = field }
                            else { webImageTargetField = field }
                        } : nil
                    )
                } else if field.configuration.allowWebImageSearch {
                    Button {
                        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
                            pendingOfflineWebImageField = field
                        } else {
                            webImageTargetField = field
                        }
                    } label: {
                        Label("Search", systemImage: "magnifyingglass")
                            .font(.footnote.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                } else {
                    Text("—").font(.body).foregroundStyle(.tertiary)
                }

            case .secret:
                if case .secret(let env) = evalVal {
                    CurioAnimatedSecretValueRow(
                        revealedText: revealedSecrets[field.id],
                        fieldName: field.name,
                        plainFont: .system(.body, design: .monospaced),
                        redactedFont: .body,
                        iconFont: .body,
                        onToggleReveal: {
                            if revealedSecrets[field.id] != nil {
                                withAnimation(CurioSymbolMicroMotion.revealSpring) {
                                    _ = revealedSecrets.removeValue(forKey: field.id)
                                }
                            } else {
                                Task {
                                    let ok = await store.authenticateBiometricsOrPasscode(reason: "Reveal \"\(field.name)\"")
                                    guard ok else { return }
                                    if let plain = try? store.cipher.decrypt(envelope: env, collectionID: col.id, fieldID: field.id, docID: doc.id) {
                                        withAnimation(CurioSymbolMicroMotion.revealSpring) {
                                            revealedSecrets[field.id] = plain
                                        }
                                    }
                                }
                            }
                        },
                        onCopyPlaintext: { plain in store.copySensitiveSecret(plain) }
                    )
                } else {
                    Text("—").font(.body).foregroundStyle(.tertiary)
                }

            case .documentReference, .documents, .inverseRelationship:
                let linkedDocs = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: store.formulaContext)
                if linkedDocs.isEmpty {
                    Text("—").font(.body).foregroundStyle(.tertiary)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(linkedDocs) { linked in
                                let linkedCol = store.collections.first(where: { $0.id == linked.collectionID })
                                let isOfflineClip = (linkedCol?.containerKind == .webClips && CurioPrivacyPolicy.shared.isOfflineModeEnabled)
                                if isOfflineClip {
                                    Button {
                                        store.notifyWebClipsOfflineBlocked()
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: "wifi.slash")
                                                .font(.caption2.weight(.semibold))
                                            Text("Web Clip (Offline)")
                                                .font(.subheadline.weight(.medium))
                                        }
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Color.secondary.opacity(0.12), in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                    .opacity(0.6)
                                } else {
                                    NavigationLink {
                                        MobileDocumentDetailView(store: store, documentID: linked.id)
                                    } label: {
                                        HStack(spacing: 5) {
                                            Text(linked.primaryTitle(fields: store.fields(for: linked.collectionID)))
                                                .font(.subheadline.weight(.semibold))
                                            Image(systemName: "arrow.up.right")
                                                .font(.caption2.weight(.bold))
                                        }
                                        .allowsHitTesting(false)
                                        .foregroundStyle(Color.accentColor)
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 6)
                                        .background(Color.accentColor.opacity(0.11), in: Capsule())
                                        .contentShape(Capsule())
                                    }
                                    .buttonStyle(CurioMobileInteractiveRowButtonStyle(cornerRadius: 16, showsHoverFill: false))
                                    .contentShape(Capsule())
                                    .hoverEffect(.highlight)
                                }
                            }
                        }
                    }
                    .curioSmoothScrollFade(axes: .horizontal, fadeLength: 20)
                }

            case .select:
                let str = store.displayString(for: field, on: doc)
                if str.isEmpty {
                    Text("—").font(.body).foregroundStyle(.tertiary)
                } else {
                    let optColor = store.resolvedOptions(for: field)
                        .first(where: { $0.name.caseInsensitiveCompare(str) == .orderedSame })?.colorHex
                    HStack(spacing: 6) {
                        if let optColor {
                            Circle()
                                .fill(Color(hex: optColor))
                                .frame(width: 8.5, height: 8.5)
                        }
                        Text(str)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4.5)
                    .background(
                        (optColor.map { Color(hex: $0) } ?? Color.primary).opacity(0.12),
                        in: Capsule()
                    )
                }

            case .checkbox:
                let checked: Bool = {
                    if case .boolean(let b) = evalVal { return b }
                    return false
                }()
                Button {
                    guard store.isCollectionAccessible(col) else { return }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(CurioSymbolMicroMotion.quickSpring) {
                        store.updateDocumentField(doc.id, fieldID: field.id, value: .boolean(!checked))
                    }
                } label: {
                    HStack(spacing: 6) {
                        CurioAnimatedCheckboxGlyph(
                            isChecked: checked,
                            font: .body,
                            checkedColor: .accentColor,
                            uncheckedColor: Color.secondary.opacity(0.6)
                        )
                        Text(checked ? "Yes" : "No")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                    }
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .disabled(!store.isCollectionAccessible(col))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(field.name)
                .accessibilityValue(checked ? "Checked" : "Unchecked")
                .accessibilityAddTraits(.isButton)

            case .multiSelect:
                let selected: [String] = {
                    if case .multiSelect(let arr) = evalVal { return arr }
                    return []
                }()
                if selected.isEmpty {
                    Text("—").font(.body).foregroundStyle(.tertiary)
                } else {
                    let options = store.resolvedOptions(for: field)
                    CurioWrappingFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(selected, id: \.self) { tag in
                            let hex = options.first(where: { $0.name.caseInsensitiveCompare(tag) == .orderedSame })?.colorHex
                            HStack(spacing: 5) {
                                if let hex {
                                    Circle()
                                        .fill(Color(hex: hex))
                                        .frame(width: 7.5, height: 7.5)
                                }
                                Text(tag)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4.5)
                            .background(
                                (hex.map { Color(hex: $0) } ?? Color.primary).opacity(0.11),
                                in: Capsule()
                            )
                        }
                    }
                }

            case .rating:
                let stars = FieldValue.clampedInt((evalVal.numericValue ?? 0).rounded())
                HStack(spacing: 4) {
                    ForEach(1...5, id: \.self) { idx in
                        Button {
                            guard store.isCollectionAccessible(col) else { return }
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            let nextValue: FieldValue = (stars == idx) ? .integer(0) : .integer(Int64(idx))
                            store.updateDocumentField(doc.id, fieldID: field.id, value: nextValue)
                        } label: {
                            Image(systemName: idx <= stars ? "star.fill" : "star")
                                .font(.subheadline)
                                .foregroundStyle(idx <= stars ? Color.yellow : Color.secondary.opacity(0.45))
                        }
                        .buttonStyle(.plain)
                        .disabled(!store.isCollectionAccessible(col))
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(field.name)
                .accessibilityValue("\(stars) of 5 stars")
                .accessibilityAdjustableAction { direction in
                    guard store.isCollectionAccessible(col) else { return }
                    switch direction {
                    case .increment:
                        store.updateDocumentField(doc.id, fieldID: field.id, value: .integer(Int64(min(5, stars + 1))))
                    case .decrement:
                        store.updateDocumentField(doc.id, fieldID: field.id, value: .integer(Int64(max(0, stars - 1))))
                    @unknown default:
                        break
                    }
                }

            case .color:
                let str = store.displayString(for: field, on: doc)
                if str.isEmpty {
                    Text("—").font(.body).foregroundStyle(.tertiary)
                } else {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Color(hex: str))
                            .frame(width: 16, height: 16)
                            .overlay(Circle().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75))
                        Text(str)
                            .font(.system(.subheadline, design: .monospaced).weight(.medium))
                            .foregroundStyle(.primary)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(field.name)
                    .accessibilityValue(Color.curioAccessibleColorDescription(hex: str))
                }

            case .url:
                let str = store.displayString(for: field, on: doc)
                if let url = FieldValue.safeClickableURL(from: str) {
                    Link(destination: url) {
                        HStack(spacing: 5) {
                            Text(str)
                                .font(.subheadline.weight(.medium))
                                .lineLimit(2)
                                .truncationMode(.middle)
                            Image(systemName: "arrow.up.right.square")
                                .font(.caption)
                        }
                    }
                } else if !str.isEmpty {
                    Text(str)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(2)
                        .truncationMode(.middle)
                } else {
                    Text("—").font(.body).foregroundStyle(.tertiary)
                }

            case .email:
                let str = store.displayString(for: field, on: doc)
                if let url = URL(string: "mailto:\(str)"), !str.isEmpty {
                    Link(str, destination: url)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(2)
                        .truncationMode(.middle)
                } else {
                    Text("—").font(.body).foregroundStyle(.tertiary)
                }

            case .phone:
                let str = store.displayString(for: field, on: doc)
                let digits = str.filter { $0.isNumber || $0 == "+" }
                if let url = URL(string: "tel:\(digits)"), !digits.isEmpty {
                    Link(str, destination: url)
                        .font(.subheadline.weight(.medium))
                } else {
                    Text("—").font(.body).foregroundStyle(.tertiary)
                }

            case .group:
                padStackedGroupValue(field: field, doc: doc, col: col)

            case .codeBlock:
                let rawCode = doc.values[field.id]?.stringValue ?? ""
                if rawCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("—").font(.body).foregroundStyle(.tertiary)
                } else {
                    CurioCodeBlockCardView(
                        rawValue: rawCode,
                        configuredLanguage: field.configuration.codeLanguage,
                        showLineNumbers: field.configuration.showCodeLineNumbers
                    )
                    .padding(.top, 2)
                }

            case .barcode:
                let rawCode = doc.values[field.id]?.stringValue ?? ""
                if rawCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    CurioEmptyBarcodeGenerateButton(
                        isTutorialHighlighted: store.isOnboardingTutorialActive
                            && store.tourCoordinator.activeStep == .generateBarcode
                            && store.barcodeStudioRequest == nil
                    ) {
                        store.openBarcodeGeneratorForDocumentField(doc: doc, field: field)
                    }
                    .padding(.top, 2)
                } else {
                    CurioDocumentBarcodeFieldCard(
                        payload: rawCode,
                        symbology: field.configuration.barcodeSymbology,
                        displaySize: field.configuration.barcodeDisplaySize,
                        onOpenInStudio: {
                            store.openBarcodeStudioFromDocumentField(doc: doc, field: field, payload: rawCode)
                        }
                    )
                    .padding(.top, 2)
                }

            case .address:
                let addr = AddressFieldValue.from(doc.values[field.id])
                if addr.isEmpty {
                    Text("—").font(.body).foregroundStyle(.tertiary)
                } else {
                    CurioDocumentAddressMapCardView(
                        addressValue: addr,
                        fieldDefaultMapDisplay: field.configuration.documentMapDisplay,
                        accentHex: col.accentHex,
                        onUpdateAddressValue: { updatedAddr in
                            store.updateDocumentField(doc.id, fieldID: field.id, value: updatedAddr.isEmpty ? .empty : .address(updatedAddr))
                        }
                    )
                    .padding(.top, 2)
                }

            case .currency, .formula, .summary:
                let str = store.displayString(for: field, on: doc)
                Text(str.isEmpty ? "—" : str)
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(str.isEmpty ? Color.secondary.opacity(0.45) : (field.kind.isComputed ? Color.accentColor : Color.primary))

            default:
                let str = store.displayString(for: field, on: doc)
                Text(str.isEmpty ? "—" : str)
                    .font(.body)
                    .foregroundStyle(str.isEmpty ? .tertiary : .primary)
                    .textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .contextMenu {
            if field.kind == .image {
                let img: UIImage? = {
                    guard case .media(let ref) = doc.values[field.id] else { return nil }
                    return store.loadUIImage(for: ref, in: col.id, preferOriginal: true)
                }()
                detailImageContextMenu(field: field, image: img, doc: doc, col: col)
            } else {
                fieldRowContextMenu(field: field, doc: doc)
            }
        }
    }

    @ViewBuilder
    private func padStackedGroupValue(field: FieldDefinition, doc: DocumentRecord, col: CollectionSchema) -> some View {
        let itemField = field.syntheticGroupItemField()
        let rawItems = field.normalizedGroupItems(from: doc.values[field.id])
        let indexedNonEmpty = Array(rawItems.enumerated()).filter { !$0.element.isEmpty }

        if indexedNonEmpty.isEmpty {
            Text("—").font(.body).foregroundStyle(.tertiary)
        } else if itemField.kind == .image || itemField.kind == .secret || itemField.kind == .documentReference || itemField.kind == .color || itemField.kind == .codeBlock || itemField.kind == .address || itemField.kind == .url || itemField.kind == .email || itemField.kind == .phone {
            detailGroupFieldRow(field: field, doc: doc, col: col, showsHeader: false)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(indexedNonEmpty, id: \.offset) { slotIdx, item in
                        HStack(spacing: 5) {
                            Text("#\(slotIdx + 1)")
                                .font(.caption2.monospacedDigit().weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(item.formatted(for: itemField))
                                .font(.subheadline.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(.primary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color(.tertiarySystemGroupedBackground), in: Capsule())
                    }
                }
            }
            .curioSmoothScrollFade(axes: .horizontal, fadeLength: 20)
        }
    }

    private func groupedFields(
        allFields: [FieldDefinition],
        doc: DocumentRecord,
        groupingMode: CollectionGroupingMode,
        excludedFieldID: UUID?
    ) -> [FieldGroup] {
        var result: [FieldGroup] = []
        var currentHeader: String?
        var currentItems: [FieldDefinition] = []

        for f in allFields {
            let sec = groupingMode == .sections ? f.configuration.sectionTitle : nil
            if let sec, !sec.isEmpty, !currentItems.isEmpty {
                result.append(FieldGroup(header: currentHeader, fields: currentItems))
                currentItems = []
                currentHeader = sec
            } else if let sec, !sec.isEmpty {
                currentHeader = sec
            }

            let isVisible = f.id != excludedFieldID
                && store.coreStore.shouldDisplayFieldInDocument(f, on: doc, collectionFields: allFields)
            if isVisible {
                currentItems.append(f)
            }

            if f.configuration.addDividerAfter, !currentItems.isEmpty {
                result.append(FieldGroup(header: currentHeader, fields: currentItems))
                currentItems = []
                currentHeader = nil
            }
        }
        if !currentItems.isEmpty {
            result.append(FieldGroup(header: currentHeader, fields: currentItems))
        }
        return result
    }

    @ViewBuilder
    private func detailFieldRow(field: FieldDefinition, doc: DocumentRecord, col: CollectionSchema) -> some View {
        let evalVal = FormulaAndSummaryEngine.evaluateField(field, for: doc, in: store.formulaContext)

        switch field.kind {
        case .image:
            HStack(spacing: 12) {
                Text(field.name)
                    .foregroundStyle(.secondary)
                Spacer()
                if case .media(let ref) = doc.values[field.id] {
                    MobileVaultThumbnailView(
                        store: store,
                        mediaRef: ref,
                        collectionID: col.id,
                        preferOriginal: false,
                        maxPixelDimension: 220
                    ) { loadedImage in
                        let rawW = max(1, loadedImage.size.width)
                        let rawH = max(1, loadedImage.size.height)
                        let scale = min(56.0 / rawW, 64.0 / rawH)
                        Image(uiImage: loadedImage)
                            .resizable()
                            .frame(width: max(24, rawW * scale), height: max(24, rawH * scale))
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.65)
                            )
                    } placeholder: {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(.tertiarySystemGroupedBackground))
                            .frame(width: 44, height: 44)
                    }
                } else if case .text(let rawSrc) = doc.values[field.id],
                          let remoteURL = FieldValue.normalizedRemoteImageURL(from: rawSrc) {
                    MobilePendingRemoteImageCardView(
                        store: store, docID: doc.id, collectionID: col.id, fieldID: field.id,
                        rawSource: rawSrc, remoteURL: remoteURL, accentHex: col.accentHex, compact: true
                    )
                } else if field.configuration.allowWebImageSearch {
                    Button {
                        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
                            pendingOfflineWebImageField = field
                        } else {
                            webImageTargetField = field
                        }
                    } label: {
                        Label("Search", systemImage: "magnifyingglass")
                            .font(.footnote.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                } else {
                    Text("—").foregroundStyle(.tertiary)
                }
            }
            .contextMenu {
                let loadedImage: UIImage? = {
                    guard case .media(let ref) = doc.values[field.id] else { return nil }
                    return store.loadUIImage(for: ref, in: col.id, preferOriginal: true)
                }()
                detailImageContextMenu(field: field, image: loadedImage, doc: doc, col: col)
            }

        case .secret:
            HStack {
                Text(field.name)
                    .foregroundStyle(.secondary)
                Spacer()
                if case .secret(let env) = evalVal {
                    CurioAnimatedSecretValueRow(
                        revealedText: revealedSecrets[field.id],
                        fieldName: field.name,
                        redactedDots: "••••••••",
                        plainFont: .system(.subheadline, design: .monospaced),
                        redactedFont: .subheadline,
                        iconFont: .subheadline,
                        onToggleReveal: {
                            if revealedSecrets[field.id] != nil {
                                withAnimation(CurioSymbolMicroMotion.revealSpring) {
                                    _ = revealedSecrets.removeValue(forKey: field.id)
                                }
                            } else {
                                Task {
                                    let ok = await store.authenticateBiometricsOrPasscode(reason: "Reveal \"\(field.name)\"")
                                    guard ok else { return }
                                    if let plain = try? store.cipher.decrypt(envelope: env, collectionID: col.id, fieldID: field.id, docID: doc.id) {
                                        withAnimation(CurioSymbolMicroMotion.revealSpring) {
                                            revealedSecrets[field.id] = plain
                                        }
                                    }
                                }
                            }
                        },
                        onCopyPlaintext: { plain in store.copySensitiveSecret(plain) }
                    )
                } else {
                    Text("—").foregroundStyle(.tertiary)
                }
            }
            .contextMenu {
                fieldRowContextMenu(field: field, doc: doc)
            }

        case .documentReference:
            let linked = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: store.formulaContext).first
            Group {
                if let targetDoc = linked {
                    NavigationLink {
                        MobileDocumentDetailView(store: store, documentID: targetDoc.id)
                    } label: {
                        LabeledContent(field.name) {
                            Text(targetDoc.primaryTitle(fields: store.fields(for: targetDoc.collectionID)))
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                } else {
                    LabeledContent(field.name) {
                        Text("—").foregroundStyle(.tertiary)
                    }
                }
            }
            .contextMenu {
                fieldRowContextMenu(field: field, doc: doc)
            }

        case .documents, .inverseRelationship:
            let linkedDocs = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: store.formulaContext)
            Group {
                if !linkedDocs.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(field.name)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        ForEach(linkedDocs) { linked in
                            NavigationLink {
                                MobileDocumentDetailView(store: store, documentID: linked.id)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "arrow.turn.up.right")
                                        .font(.caption)
                                        .foregroundStyle(Color.accentColor)
                                    Text(linked.primaryTitle(fields: store.fields(for: linked.collectionID)))
                                        .font(.subheadline.weight(.medium))
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                } else {
                    LabeledContent(field.name) {
                        Text("—").foregroundStyle(.tertiary)
                    }
                }
            }
            .contextMenu {
                fieldRowContextMenu(field: field, doc: doc)
            }

        case .checkbox:
            let checked: Bool = {
                if case .boolean(let b) = evalVal { return b }
                return false
            }()
            LabeledContent(field.name) {
                Button {
                    guard store.isCollectionAccessible(col) else { return }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(CurioSymbolMicroMotion.quickSpring) {
                        store.updateDocumentField(doc.id, fieldID: field.id, value: .boolean(!checked))
                    }
                } label: {
                    HStack(spacing: 6) {
                        CurioAnimatedCheckboxGlyph(
                            isChecked: checked,
                            font: .body,
                            checkedColor: .accentColor,
                            uncheckedColor: Color.secondary.opacity(0.6)
                        )
                        Text(checked ? "Yes" : "No")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                    }
                }
                .buttonStyle(.borderless)
                .disabled(!store.isCollectionAccessible(col))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(field.name)
            .accessibilityValue(checked ? "Checked" : "Unchecked")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                guard store.isCollectionAccessible(col) else { return }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(CurioSymbolMicroMotion.quickSpring) {
                    store.updateDocumentField(doc.id, fieldID: field.id, value: .boolean(!checked))
                }
            }
            .contextMenu {
                fieldRowContextMenu(field: field, doc: doc)
            }

        case .rating:
            let stars = FieldValue.clampedInt((evalVal.numericValue ?? 0).rounded())
            LabeledContent(field.name) {
                HStack(spacing: 4) {
                    ForEach(1...5, id: \.self) { idx in
                        Button {
                            guard store.isCollectionAccessible(col) else { return }
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            let nextValue: FieldValue = (stars == idx) ? .integer(0) : .integer(Int64(idx))
                            store.updateDocumentField(doc.id, fieldID: field.id, value: nextValue)
                        } label: {
                            Image(systemName: idx <= stars ? "star.fill" : "star")
                                .font(.subheadline)
                                .foregroundStyle(idx <= stars ? Color.yellow : Color.secondary.opacity(0.45))
                        }
                        .buttonStyle(.borderless)
                        .disabled(!store.isCollectionAccessible(col))
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(field.name)
            .accessibilityValue("\(stars) of 5 stars")
            .accessibilityAdjustableAction { direction in
                guard store.isCollectionAccessible(col) else { return }
                switch direction {
                case .increment:
                    store.updateDocumentField(doc.id, fieldID: field.id, value: .integer(Int64(min(5, stars + 1))))
                case .decrement:
                    store.updateDocumentField(doc.id, fieldID: field.id, value: .integer(Int64(max(0, stars - 1))))
                @unknown default:
                    break
                }
            }
            .contextMenu {
                fieldRowContextMenu(field: field, doc: doc)
            }

        case .multiSelect:
            let selected: [String] = {
                if case .multiSelect(let arr) = evalVal { return arr }
                return []
            }()
            VStack(alignment: .leading, spacing: 6) {
                Text(field.name)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if selected.isEmpty {
                    Text("—").foregroundStyle(.tertiary)
                } else {
                    let options = store.resolvedOptions(for: field)
                    CurioWrappingFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(selected, id: \.self) { tag in
                            let hex = options.first(where: { $0.name.caseInsensitiveCompare(tag) == .orderedSame })?.colorHex
                            HStack(spacing: 5) {
                                if let hex {
                                    Circle()
                                        .fill(Color(hex: hex))
                                        .frame(width: 7.5, height: 7.5)
                                }
                                Text(tag)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4.5)
                            .background(
                                (hex.map { Color(hex: $0) } ?? Color.primary).opacity(0.11),
                                in: Capsule()
                            )
                        }
                    }
                }
            }
            .padding(.vertical, 2)
            .contextMenu {
                fieldRowContextMenu(field: field, doc: doc)
            }

        case .url:
            let str = store.displayString(for: field, on: doc)
            Group {
                if let url = FieldValue.safeClickableURL(from: str) {
                    LabeledContent(field.name) {
                        Link(str, destination: url)
                            .lineLimit(2)
                            .truncationMode(.middle)
                            .multilineTextAlignment(.trailing)
                    }
                } else if !str.isEmpty {
                    LabeledContent(field.name) {
                        Text(str)
                            .lineLimit(2)
                            .truncationMode(.middle)
                            .multilineTextAlignment(.trailing)
                    }
                } else {
                    LabeledContent(field.name) { Text("—").foregroundStyle(.tertiary) }
                }
            }
            .contextMenu {
                fieldRowContextMenu(field: field, doc: doc)
            }

        case .email:
            let str = store.displayString(for: field, on: doc)
            Group {
                if let url = URL(string: "mailto:\(str)"), !str.isEmpty {
                    LabeledContent(field.name) {
                        Link(str, destination: url)
                            .lineLimit(2)
                            .truncationMode(.middle)
                            .multilineTextAlignment(.trailing)
                    }
                } else {
                    LabeledContent(field.name) { Text("—").foregroundStyle(.tertiary) }
                }
            }
            .contextMenu {
                fieldRowContextMenu(field: field, doc: doc)
            }

        case .phone:
            let str = store.displayString(for: field, on: doc)
            let digits = str.filter { $0.isNumber || $0 == "+" }
            Group {
                if let url = URL(string: "tel:\(digits)"), !digits.isEmpty {
                    LabeledContent(field.name) {
                        Link(str, destination: url)
                            .lineLimit(1)
                    }
                } else {
                    LabeledContent(field.name) { Text("—").foregroundStyle(.tertiary) }
                }
            }
            .contextMenu {
                fieldRowContextMenu(field: field, doc: doc)
            }

        case .color:
            let str = store.displayString(for: field, on: doc)
            LabeledContent(field.name) {
                if !str.isEmpty {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color(hex: str))
                            .frame(width: 14, height: 14)
                        Text(str)
                            .font(.system(.footnote, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("—").foregroundStyle(.tertiary)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(field.name)
            .accessibilityValue(str.isEmpty ? "Empty" : Color.curioAccessibleColorDescription(hex: str))
            .contextMenu {
                fieldRowContextMenu(field: field, doc: doc)
            }

        case .multilineText:
            let str = store.displayString(for: field, on: doc)
            VStack(alignment: .leading, spacing: 6) {
                Text(field.name)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text(str.isEmpty ? "—" : str)
                    .font(.body)
                    .foregroundStyle(str.isEmpty ? .tertiary : .primary)
            }
            .padding(.vertical, 2)
            .contextMenu {
                fieldRowContextMenu(field: field, doc: doc)
            }

        case .codeBlock:
            let rawCode = doc.values[field.id]?.stringValue ?? ""
            VStack(alignment: .leading, spacing: 7) {
                Text(field.name)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if rawCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("—")
                        .font(.body)
                        .foregroundStyle(.tertiary)
                } else {
                    CurioCodeBlockCardView(
                        rawValue: rawCode,
                        configuredLanguage: field.configuration.codeLanguage,
                        showLineNumbers: field.configuration.showCodeLineNumbers
                    )
                }
            }
            .padding(.vertical, 3)
            .contextMenu {
                fieldRowContextMenu(field: field, doc: doc)
            }

        case .barcode:
            let rawCode = doc.values[field.id]?.stringValue ?? ""
            VStack(alignment: .leading, spacing: 7) {
                Text(field.name).font(.footnote).foregroundStyle(.secondary)
                if rawCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    CurioEmptyBarcodeGenerateButton(
                        isTutorialHighlighted: store.isOnboardingTutorialActive
                            && store.tourCoordinator.activeStep == .generateBarcode
                            && store.barcodeStudioRequest == nil
                    ) {
                        store.openBarcodeGeneratorForDocumentField(doc: doc, field: field)
                    }
                } else {
                    CurioDocumentBarcodeFieldCard(
                        payload: rawCode,
                        symbology: field.configuration.barcodeSymbology,
                        displaySize: field.configuration.barcodeDisplaySize,
                        onOpenInStudio: {
                            store.openBarcodeStudioFromDocumentField(doc: doc, field: field, payload: rawCode)
                        }
                    )
                }
            }
            .padding(.vertical, 3)

        case .address:
            let addr = AddressFieldValue.from(doc.values[field.id])
            VStack(alignment: .leading, spacing: 7) {
                Text(field.name)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if addr.isEmpty {
                    Text("—")
                        .font(.body)
                        .foregroundStyle(.tertiary)
                } else {
                    CurioDocumentAddressMapCardView(
                        addressValue: addr,
                        fieldDefaultMapDisplay: field.configuration.documentMapDisplay,
                        accentHex: col.accentHex,
                        onUpdateAddressValue: { updatedAddr in
                            store.updateDocumentField(doc.id, fieldID: field.id, value: updatedAddr.isEmpty ? .empty : .address(updatedAddr))
                        }
                    )
                }
            }
            .padding(.vertical, 3)
            .contextMenu {
                fieldRowContextMenu(field: field, doc: doc)
            }

        case .group:
            detailGroupFieldRow(field: field, doc: doc, col: col)

        default:
            let str = store.displayString(for: field, on: doc)
            LabeledContent(field.name) {
                Text(str.isEmpty ? "—" : str)
                    .foregroundStyle(str.isEmpty ? .tertiary : .primary)
                    .multilineTextAlignment(.trailing)
            }
            .contextMenu {
                fieldRowContextMenu(field: field, doc: doc)
            }
        }
    }

    @ViewBuilder
    private func detailGroupFieldRow(field: FieldDefinition, doc: DocumentRecord, col: CollectionSchema, showsHeader: Bool = true) -> some View {
        let itemField = field.syntheticGroupItemField()
        let rawItems = field.normalizedGroupItems(from: doc.values[field.id])
        let indexedNonEmpty = Array(rawItems.enumerated()).filter { !$0.element.isEmpty }

        if indexedNonEmpty.isEmpty {
            LabeledContent(field.name) {
                Text("—").foregroundStyle(.tertiary)
            }
            .contextMenu {
                fieldRowContextMenu(field: field, doc: doc)
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if showsHeader {
                    Text(field.name)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if itemField.kind == .image {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(indexedNonEmpty, id: \.offset) { _, item in
                                if case .media(let ref) = item {
                                    MobileVaultThumbnailView(
                                        store: store,
                                        mediaRef: ref,
                                        collectionID: col.id,
                                        preferOriginal: false,
                                        maxPixelDimension: 220
                                    ) { img in
                                        Image(uiImage: img)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 72, height: 72)
                                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                            .contextMenu {
                                                Button {
                                                    let full = store.loadUIImage(for: ref, in: col.id, preferOriginal: true) ?? img
                                                    UIPasteboard.general.image = full
                                                    store.showToast("Copied image")
                                                } label: {
                                                    Label("Copy Image", systemImage: "doc.on.doc")
                                                }
                                                Button {
                                                    let full = store.loadUIImage(for: ref, in: col.id, preferOriginal: true) ?? img
                                                    sharePayload = MobileSharePayload(items: [full])
                                                } label: {
                                                    Label("Share Image…", systemImage: "square.and.arrow.up")
                                                }
                                            }
                                    } placeholder: {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(Color(.tertiarySystemGroupedBackground))
                                            .frame(width: 72, height: 72)
                                    }
                                }
                            }
                        }
                    }
                    .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 16)
                } else {
                    ForEach(indexedNonEmpty, id: \.offset) { slotIdx, item in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("#\(slotIdx + 1)")
                                .font(.caption2.monospacedDigit().weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color(.tertiarySystemGroupedBackground), in: Capsule())

                            switch itemField.kind {
                            case .secret:
                                let key = "\(field.id.uuidString):\(slotIdx)"
                                if case .secret(let env) = item {
                                    CurioAnimatedSecretValueRow(
                                        revealedText: revealedGroupSecrets[key],
                                        fieldName: "\(field.name) item \(slotIdx + 1)",
                                        redactedDots: "••••••••",
                                        plainFont: .system(.subheadline, design: .monospaced),
                                        redactedFont: .subheadline,
                                        iconFont: .subheadline,
                                        expandsSpacerBetweenValueAndControls: true,
                                        onToggleReveal: {
                                            if revealedGroupSecrets[key] != nil {
                                                withAnimation(CurioSymbolMicroMotion.revealSpring) {
                                                    _ = revealedGroupSecrets.removeValue(forKey: key)
                                                }
                                            } else {
                                                Task {
                                                    let ok = await store.authenticateBiometricsOrPasscode(reason: "Reveal \"\(field.name) #\(slotIdx + 1)\"")
                                                    guard ok else { return }
                                                    if let plain = try? store.cipher.decrypt(envelope: env, collectionID: col.id, fieldID: field.id, docID: doc.id) {
                                                        withAnimation(CurioSymbolMicroMotion.revealSpring) {
                                                            revealedGroupSecrets[key] = plain
                                                        }
                                                    }
                                                }
                                            }
                                        },
                                        onCopyPlaintext: { plain in store.copySensitiveSecret(plain) }
                                    )
                                }

                            case .documentReference:
                                if case .documentRef(let targetID) = item,
                                   let targetDoc = store.documentsByID[targetID] {
                                    NavigationLink {
                                        MobileDocumentDetailView(store: store, documentID: targetDoc.id)
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: "arrow.turn.up.right")
                                                .font(.caption)
                                                .foregroundStyle(Color.accentColor)
                                            Text(targetDoc.primaryTitle(fields: store.fields(for: targetDoc.collectionID)))
                                                .font(.subheadline.weight(.medium))
                                        }
                                    }
                                }

                            case .url:
                                let s = item.formatted(for: itemField)
                                if let u = FieldValue.safeClickableURL(from: s) {
                                    Link(s, destination: u)
                                        .font(.subheadline)
                                        .lineLimit(2)
                                        .truncationMode(.middle)
                                } else {
                                    Text(s).font(.subheadline)
                                }

                            case .email:
                                let s = item.formatted(for: itemField)
                                if let u = URL(string: "mailto:\(s)"), !s.isEmpty {
                                    Link(s, destination: u)
                                        .font(.subheadline)
                                        .lineLimit(2)
                                        .truncationMode(.middle)
                                } else {
                                    Text(s).font(.subheadline)
                                }

                            case .phone:
                                let s = item.formatted(for: itemField)
                                let digits = s.filter { $0.isNumber || $0 == "+" }
                                if let u = URL(string: "tel:\(digits)"), !digits.isEmpty {
                                    Link(s, destination: u)
                                        .font(.subheadline)
                                        .lineLimit(1)
                                } else {
                                    Text(s).font(.subheadline)
                                }

                            case .rating:
                                let stars = FieldValue.clampedInt((item.numericValue ?? 0).rounded())
                                HStack(spacing: 3) {
                                    ForEach(1...5, id: \.self) { i in
                                        Image(systemName: i <= stars ? "star.fill" : "star")
                                            .font(.caption)
                                            .foregroundStyle(i <= stars ? Color.yellow : Color.secondary)
                                    }
                                }
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(itemField.name)
                                .accessibilityValue("\(stars) of 5 stars")

                            case .color:
                                let hex = item.stringValue
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(Color(hex: hex))
                                        .frame(width: 14, height: 14)
                                    Text(hex)
                                        .font(.system(.footnote, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(itemField.name)
                                .accessibilityValue(Color.curioAccessibleColorDescription(hex: hex))

                            case .codeBlock:
                                CurioCodeBlockCardView(
                                    rawValue: item.stringValue,
                                    configuredLanguage: itemField.configuration.codeLanguage,
                                    showLineNumbers: itemField.configuration.showCodeLineNumbers
                                )

                            case .barcode:
                                CurioDocumentBarcodeFieldCard(
                                    payload: item.stringValue,
                                    symbology: itemField.configuration.barcodeSymbology,
                                    displaySize: .compact
                                )

                            case .address:
                                CurioDocumentAddressMapCardView(
                                    addressValue: AddressFieldValue.from(item),
                                    fieldDefaultMapDisplay: itemField.configuration.documentMapDisplay,
                                    accentHex: col.accentHex
                                )

                            default:
                                Text(item.formatted(for: itemField))
                                    .font(.subheadline)
                                    .foregroundStyle(.primary)
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 3)
            .contextMenu {
                if itemField.kind != .secret {
                    fieldRowContextMenu(field: field, doc: doc)
                } else if store.isCollectionAccessible(col) {
                    Button {
                        isEditingInline = true
                        store.inlineEditingDocumentID = doc.id
                    } label: {
                        Label("Edit Document", systemImage: "pencil")
                    }
                }
            }
        }
    }
}

private struct MobileDocumentDetailToolbarModifier<MenuItems: View>: ViewModifier {
    let isEditingInline: Bool
    let isRegularWidth: Bool
    var isNoteContainer: Bool = false
    var isNoteKeyboardActive: Bool = false
    let showsNewDocumentButton: Bool
    var showsInlineEditButton: Bool = true
    let isAccessible: Bool
    let isFavorite: Bool
    let shareSummaryText: String
    let onCancelInlineEdit: () -> Void
    let onSaveInlineEdit: () -> Void
    var onDismissNoteKeyboard: () -> Void = {}
    let onStartInlineEdit: () -> Void
    let onNewDocument: () -> Void
    let onOpenFields: () -> Void
    let onTogglePin: () -> Void
    let onShareSheet: () -> Void
    @ViewBuilder let menuContent: () -> MenuItems

    @ViewBuilder
    private var regularTrailingDocumentActions: some View {
        Button {
            withAnimation(CurioSymbolMicroMotion.quickSpring) {
                onTogglePin()
            }
        } label: {
            CurioAppleToolbarIcon(isFavorite ? "pin.fill" : "pin")
                .foregroundStyle(isFavorite ? Color(hex: "#FF9500") : .accentColor)
                .curioPinSymbolEffects(isPinned: isFavorite)
        }
        .accessibilityLabel(isFavorite ? "Unpin" : "Pin")

        ShareLink(item: shareSummaryText) {
            CurioAppleToolbarIcon("square.and.arrow.up")
        }
        .accessibilityLabel("Share")

        Menu {
            menuContent()
        } label: {
            CurioAppleToolbarIcon("ellipsis")
        }
        .accessibilityLabel("Document Options")
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEditingInline {
            content.toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: onCancelInlineEdit) {
                        CurioAppleToolbarIcon("xmark")
                    }
                    .accessibilityLabel("Cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: onSaveInlineEdit) {
                        CurioAppleToolbarIcon("checkmark")
                    }
                    .accessibilityLabel("Done")
                    .keyboardShortcut("e", modifiers: [.command])
                }
            }
        } else if isRegularWidth {
            if #available(iOS 26.0, *), isAccessible {
                if isNoteContainer {
                    content.toolbar {
                        if showsNewDocumentButton {
                            ToolbarItem(placement: .topBarLeading) {
                                Button(action: onNewDocument) {
                                    CurioAppleToolbarIcon("square.and.pencil")
                                }
                                .keyboardShortcut("n", modifiers: [.command])
                                .accessibilityLabel("New Note")
                            }
                        }

                        ToolbarItemGroup(placement: .topBarTrailing) {
                            ShareLink(item: shareSummaryText) {
                                CurioAppleToolbarIcon("square.and.arrow.up")
                            }
                            .accessibilityLabel("Share Note")

                            Menu {
                                menuContent()
                            } label: {
                                CurioAppleToolbarIcon("ellipsis")
                            }
                            .accessibilityLabel("Note Options")
                        }

                        if isNoteKeyboardActive {
                            ToolbarSpacer(.fixed, placement: .topBarTrailing)

                            ToolbarItem(placement: .confirmationAction) {
                                Button(action: onDismissNoteKeyboard) {
                                    CurioAppleToolbarIcon("checkmark")
                                }
                                .accessibilityLabel("Done Editing")
                            }
                        }
                    }
                } else {
                    content.toolbar {
                        ToolbarItemGroup(placement: .topBarTrailing) {
                            if showsNewDocumentButton {
                                Button(action: onNewDocument) {
                                    CurioAppleToolbarIcon("doc.badge.plus")
                                }
                                .keyboardShortcut("n", modifiers: [.command])
                                .accessibilityLabel("New Document")
                            }

                            if showsInlineEditButton {
                                Button(action: onStartInlineEdit) {
                                    CurioAppleToolbarIcon("pencil")
                                }
                                .keyboardShortcut("e", modifiers: [.command])
                                .accessibilityLabel("Edit Document")
                            }
                        }

                        ToolbarSpacer(.fixed, placement: .topBarTrailing)

                        ToolbarItemGroup(placement: .topBarTrailing) {
                            regularTrailingDocumentActions
                        }
                    }
                }
            } else {
                content.toolbar {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        if isAccessible {
                            if showsNewDocumentButton {
                                Button(action: onNewDocument) {
                                    CurioAppleToolbarIcon("doc.badge.plus")
                                }
                                .keyboardShortcut("n", modifiers: [.command])
                                .accessibilityLabel("New Document")
                            }

                            if showsInlineEditButton {
                                Button(action: onStartInlineEdit) {
                                    CurioAppleToolbarIcon("pencil")
                                }
                                .keyboardShortcut("e", modifiers: [.command])
                                .accessibilityLabel("Edit Document")
                            }
                        }

                        regularTrailingDocumentActions

                        if isNoteContainer && isNoteKeyboardActive {
                            Button(action: onDismissNoteKeyboard) {
                                CurioAppleToolbarIcon("checkmark")
                            }
                            .accessibilityLabel("Done Editing")
                        }
                    }
                }
            }
        } else if #available(iOS 26.0, *) {
            if isNoteContainer {
                content.toolbar {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button(action: onShareSheet) {
                            CurioAppleToolbarIcon("square.and.arrow.up")
                        }
                        .accessibilityLabel("Share Note")

                        Menu {
                            menuContent()
                        } label: {
                            CurioAppleToolbarIcon("ellipsis")
                        }
                        .accessibilityLabel("Note Options")
                    }

                    if isNoteKeyboardActive {
                        ToolbarSpacer(.fixed, placement: .topBarTrailing)

                        ToolbarItem(placement: .confirmationAction) {
                            Button(action: onDismissNoteKeyboard) {
                                CurioAppleToolbarIcon("checkmark")
                            }
                            .accessibilityLabel("Done Editing")
                        }
                    }
                }
            } else if isAccessible {
                content.toolbar {
                    if showsNewDocumentButton {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(action: onNewDocument) {
                                CurioAppleToolbarIcon("doc.badge.plus")
                            }
                            .keyboardShortcut("n", modifiers: [.command])
                            .accessibilityLabel("New Document")
                        }

                        ToolbarSpacer(.fixed, placement: .topBarTrailing)
                    }

                    ToolbarItemGroup(placement: .topBarTrailing) {
                        if showsInlineEditButton {
                            Button(action: onStartInlineEdit) {
                                CurioAppleToolbarIcon("pencil")
                            }
                            .keyboardShortcut("e", modifiers: [.command])
                            .accessibilityLabel("Edit Document")
                        }

                        Button(action: onShareSheet) {
                            CurioAppleToolbarIcon("square.and.arrow.up")
                        }
                        .accessibilityLabel("Share")

                        Menu {
                            menuContent()
                        } label: {
                            CurioAppleToolbarIcon("ellipsis")
                        }
                        .accessibilityLabel("Document Options")
                    }
                }
            } else {
                content.toolbar {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button(action: onShareSheet) {
                            CurioAppleToolbarIcon("square.and.arrow.up")
                        }
                        .accessibilityLabel("Share")

                        Menu {
                            menuContent()
                        } label: {
                            CurioAppleToolbarIcon("ellipsis")
                        }
                        .accessibilityLabel("Document Options")
                    }
                }
            }
        } else {
            content.toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if isAccessible {
                        Button(action: onNewDocument) {
                            CurioAppleToolbarIcon(isNoteContainer ? "square.and.pencil" : "doc.badge.plus")
                        }
                        .accessibilityLabel(isNoteContainer ? "New Note" : "New Document")

                        if showsInlineEditButton {
                            Button(action: onStartInlineEdit) {
                                CurioAppleToolbarIcon("pencil")
                            }
                            .accessibilityLabel("Edit Document")
                        }
                    }

                    Button(action: onShareSheet) {
                        CurioAppleToolbarIcon("square.and.arrow.up")
                    }
                    .accessibilityLabel("Share")

                    Menu {
                        menuContent()
                    } label: {
                        CurioAppleToolbarIcon("ellipsis")
                    }
                    .accessibilityLabel("Document Options")
                }
            }
        }
    }
}

private struct MobileDocumentDetailDestinationSheetsModifier: ViewModifier {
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

