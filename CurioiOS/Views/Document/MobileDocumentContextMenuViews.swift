import CurioCore
import SwiftUI
import UIKit

// MARK: - 0. Document Context Menu Preview Helpers

/// Crisp, calm preview card displayed when long-pressing any Document row or Gallery card.
public struct MobileDocumentContextPreviewCard: View {
    @Bindable var store: MobileWorkspaceStore
    public let document: DocumentRecord

    public init(store: MobileWorkspaceStore, document: DocumentRecord) {
        self.store = store
        self.document = document
    }

    public var body: some View {
        let col = store.collections.first(where: { $0.id == document.collectionID })
        let fields = store.fields(for: document.collectionID)
        let visibleDocFields = fields.filter {
            store.coreStore.shouldDisplayFieldInDocument($0, on: document, collectionFields: fields)
        }
        let coverField = visibleDocFields.first(where: \.isCoverImage) ?? visibleDocFields.first(where: { $0.kind == .image })
        let previewFields = visibleDocFields.filter {
            !$0.isPrimaryTitle
                && $0.kind != .image
                && $0.kind != .secret
                && !($0.kind == .group && $0.configuration.groupItemKind == .secret)
        }.prefix(4)

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                if let cf = coverField,
                   case .media(let ref) = document.values[cf.id] {
                    MobileVaultThumbnailView(
                        store: store,
                        mediaRef: ref,
                        collectionID: document.collectionID,
                        preferOriginal: false,
                        maxPixelDimension: 180
                    ) { img in
                        let rawW = max(1, img.size.width)
                        let rawH = max(1, img.size.height)
                        let scale = min(58.0 / rawW, 76.0 / rawH)
                        Image(uiImage: img)
                            .resizable()
                            .frame(width: max(22, rawW * scale), height: max(22, rawH * scale))
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    } placeholder: {
                        if let col {
                            CurioMobileBadgeIcon(systemName: col.iconName, colorHex: col.accentHex, size: 40)
                        }
                    }
                } else if let col {
                    CurioMobileBadgeIcon(systemName: col.iconName, colorHex: col.accentHex, size: 40)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(document.primaryTitle(fields: fields))
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                        if document.isFavorite {
                            Image(systemName: "pin.fill")
                                .font(.caption)
                                .foregroundStyle(Color(hex: "#FF9500"))
                        }
                    }

                    if let col {
                        Text(col.name)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }

                    Text(document.shortID)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(.tertiary)
                }
                Spacer(minLength: 0)
            }

            let nonEmptyPairs = previewFields.compactMap { f -> (String, String)? in
                let val = store.displayString(for: f, on: document)
                return val.isEmpty ? nil : (f.name, val)
            }

            if !nonEmptyPairs.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(nonEmptyPairs.enumerated()), id: \.offset) { _, pair in
                        HStack(alignment: .firstTextBaseline) {
                            Text(pair.0)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer(minLength: 8)
                            Text(pair.1)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 300, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
    }
}

public enum MobileDocumentExportFormat: String, CaseIterable, Identifiable {
    case json
    case markdown

    public var id: String { rawValue }

    public var menuTitle: String {
        switch self {
        case .json: return "JSON (.json)"
        case .markdown: return "Markdown (.md)"
        }
    }

    public var symbolName: String {
        switch self {
        case .json: return "curlybraces"
        case .markdown: return "doc.plaintext"
        }
    }

    public var fileExtension: String {
        switch self {
        case .json: return "json"
        case .markdown: return "md"
        }
    }
}

/// Standard long-press context menu actions shared across Document rows and Gallery cards.
public struct MobileDocumentContextMenuActions: View {
    @Bindable var store: MobileWorkspaceStore
    public let document: DocumentRecord
    public var showsShowInCollection: Bool = false
    public var showsNewDocument: Bool = true
    public var showsCardAppearanceOptions: Bool = true
    public var showsCopyShortID: Bool = true
    public var groupsShowInCollectionWithActions: Bool = false
    public var onEditDocument: (DocumentRecord) -> Void
    public var onNewDocument: (UUID) -> Void
    public var onQuickRecipes: (DocumentRecord) -> Void
    public var onShareDocument: (DocumentRecord) -> Void
    public var onExportDocument: ((DocumentRecord, MobileDocumentExportFormat) -> Void)? = nil

    public init(
        store: MobileWorkspaceStore,
        document: DocumentRecord,
        showsShowInCollection: Bool = false,
        showsNewDocument: Bool = true,
        showsCardAppearanceOptions: Bool = true,
        showsCopyShortID: Bool = true,
        groupsShowInCollectionWithActions: Bool = false,
        onEditDocument: @escaping (DocumentRecord) -> Void,
        onNewDocument: @escaping (UUID) -> Void,
        onQuickRecipes: @escaping (DocumentRecord) -> Void,
        onShareDocument: @escaping (DocumentRecord) -> Void,
        onExportDocument: ((DocumentRecord, MobileDocumentExportFormat) -> Void)? = nil
    ) {
        self.store = store
        self.document = document
        self.showsShowInCollection = showsShowInCollection
        self.showsNewDocument = showsNewDocument
        self.showsCardAppearanceOptions = showsCardAppearanceOptions
        self.showsCopyShortID = showsCopyShortID
        self.groupsShowInCollectionWithActions = groupsShowInCollectionWithActions
        self.onEditDocument = onEditDocument
        self.onNewDocument = onNewDocument
        self.onQuickRecipes = onQuickRecipes
        self.onShareDocument = onShareDocument
        self.onExportDocument = onExportDocument
    }

    public var body: some View {
        let docCol = store.collections.first(where: { $0.id == document.collectionID })
        let isNote = docCol?.containerKind.isNoteContainer == true

        if showsShowInCollection {
            Button {
                store.openDocumentInUI(document.id)
            } label: {
                Label(
                    isNote ? "Show in \(docCol?.name ?? "Notebook")" : "Show in Collection",
                    systemImage: isNote ? (docCol?.iconName ?? "book.pages") : "folder"
                )
            }
            if !groupsShowInCollectionWithActions {
                Divider()
            }
        }

        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            store.toggleFavorite(document.id)
        } label: {
            Label(
                document.isFavorite ? (isNote ? "Unpin Note" : "Unpin Document") : (isNote ? "Pin Note" : "Pin Document"),
                systemImage: document.isFavorite ? "pin.slash.fill" : "pin.fill"
            )
        }

        if isNote, let docCol, store.isCollectionAccessible(docCol) {
            MobileNoteTagsEllipsisSubmenu(store: store, note: document, showsManageTagsAction: false)
        }

        if !isNote {
            Button {
                onEditDocument(document)
            } label: {
                Label("Edit Document", systemImage: "pencil")
            }
        }

        if showsNewDocument {
            Button {
                if isNote {
                    _ = store.createAndOpenNewNote(in: document.collectionID, isSplitView: false)
                } else {
                    onNewDocument(document.collectionID)
                }
            } label: {
                Label(isNote ? "New Note" : "New Document", systemImage: isNote ? "square.and.pencil" : "doc.badge.plus")
            }
        }

        Button {
            _ = store.duplicateDocument(document.id)
        } label: {
            Label(isNote ? "Duplicate Note" : "Duplicate Document", systemImage: "plus.square.on.square")
        }

        if showsCardAppearanceOptions,
           let docCol,
           store.inlineMode(for: docCol.id) != .table {
            let docColFields = store.fields(for: docCol.id)
            let imageFields = isNote ? [] : docColFields.filter { $0.kind == .image }
            let addressFields = isNote ? [] : CurioCollectionMapResolver.anyAddressFields(in: docColFields)
            let effectivePreview = document.cardPreviewMode ?? docCol.cardPreviewMode
            let effectivePreviewFieldID = document.cardPreviewFieldID ?? docCol.cardPreviewFieldID
            let effectiveStyle = document.resolvedGalleryCardStyle(in: docCol)
            let previewTagBinding = Binding<String>(
                get: {
                    if effectivePreview == .specificImageField, let fid = effectivePreviewFieldID {
                        return "field:\(fid.uuidString)"
                    }
                    if effectivePreview == .mapPreview {
                        let resolvedMapID = effectivePreviewFieldID ?? addressFields.first?.id
                        if let mid = resolvedMapID {
                            return "map:\(mid.uuidString)"
                        }
                    }
                    return effectivePreview.rawValue
                },
                set: { tag in
                    if tag.hasPrefix("field:"),
                       let fid = UUID(uuidString: String(tag.dropFirst("field:".count))) {
                        store.setDocumentCardPreviewMode(.specificImageField, fieldID: fid, for: document.id)
                    } else if tag.hasPrefix("map:"),
                              let mid = UUID(uuidString: String(tag.dropFirst("map:".count))) {
                        store.setDocumentCardPreviewMode(.mapPreview, fieldID: mid, for: document.id)
                    } else if let mode = CollectionCardPreviewMode(rawValue: tag) {
                        store.setDocumentCardPreviewMode(mode, fieldID: nil, for: document.id)
                    }
                }
            )

            Divider()

            Menu {
                Section("Card Preview") {
                    Picker("Card Preview", selection: previewTagBinding) {
                        Label("Automatic", systemImage: "sparkles")
                            .tag(CollectionCardPreviewMode.automatic.rawValue)
                        Label(isNote ? "Note Cover" : "Document Cover", systemImage: "photo.artframe")
                            .tag(CollectionCardPreviewMode.documentCover.rawValue)
                        ForEach(imageFields) { imgF in
                            Label(imgF.name, systemImage: "photo")
                                .tag("field:\(imgF.id.uuidString)")
                        }
                        ForEach(addressFields) { addrF in
                            Label(addressFields.count == 1 ? "Map (\(addrF.name))" : "Map — \(addrF.name)", systemImage: "map")
                                .tag("map:\(addrF.id.uuidString)")
                        }
                        Label("Content / Text Preview", systemImage: "text.alignleft")
                            .tag(CollectionCardPreviewMode.contentPreview.rawValue)
                    }
                }

                if store.inlineMode(for: docCol.id) == .gallery {
                    Section("Gallery Style") {
                        Picker(
                            "Card Style",
                            selection: Binding<GalleryCardStyle>(
                                get: { effectiveStyle },
                                set: { store.setDocumentCardStyle($0, for: document.id) }
                            )
                        ) {
                            ForEach(GalleryCardStyle.allCases) { style in
                                Label(style.displayName, systemImage: style.symbolName).tag(style)
                            }
                        }
                    }
                }
            } label: {
                Label("Card Appearance", systemImage: effectivePreview.symbolName)
            }
        }

        Divider()

        Button {
            onShareDocument(document)
        } label: {
            Label(isNote ? "Share Note…" : "Share Document…", systemImage: "square.and.arrow.up")
        }

        if let onExportDocument {
            Menu {
                ForEach(MobileDocumentExportFormat.allCases) { fmt in
                    Button {
                        onExportDocument(document, fmt)
                    } label: {
                        Label(fmt.menuTitle, systemImage: fmt.symbolName)
                    }
                }
            } label: {
                Label(isNote ? "Export Note" : "Export Document", systemImage: "arrow.up.doc")
            }
        }

        if showsCopyShortID {
            Button {
                UIPasteboard.general.string = document.shortID
                store.showToast("Copied Short ID")
            } label: {
                Label("Copy Short ID", systemImage: "number")
            }
        }

        let moveTargets = store.unlockedCollections.filter { target in
            guard target.id != document.collectionID else { return false }
            return isNote ? target.containerKind.isNoteContainer : target.containerKind == .collection
        }
        if !moveTargets.isEmpty {
            Menu {
                ForEach(moveTargets) { target in
                    Button {
                        _ = store.moveDocument(document.id, toCollectionID: target.id)
                    } label: {
                        Label(target.name, systemImage: target.iconName)
                    }
                }
            } label: {
                Label(isNote ? "Move to Notebook" : "Move to Collection", systemImage: isNote ? "book.pages" : "folder.badge.gearshape")
            }
        }

        Divider()

        Button(role: .destructive) {
            store.deleteDocument(document.id)
        } label: {
            Label(isNote ? "Delete Note" : "Delete Document", systemImage: "trash")
        }
    }
}

/// Shared `Tags` submenu for iOS & iPadOS Note `⋯` and long-press context menus.
public struct MobileNoteTagsEllipsisSubmenu: View {
    @Bindable var store: MobileWorkspaceStore
    public let note: DocumentRecord
    public var showsManageTagsAction: Bool

    public init(store: MobileWorkspaceStore, note: DocumentRecord, showsManageTagsAction: Bool = true) {
        self.store = store
        self.note = note
        self.showsManageTagsAction = showsManageTagsAction
    }

    public var body: some View {
        let latestDoc = store.documentsByID[note.id] ?? note
        let currentTags = store.coreStore.readNotePayload(for: latestDoc).tags
        let customTags = currentTags.filter { tag in
            !NotesCollectionSpec.defaultTagPresets.contains(where: { $0.name.caseInsensitiveCompare(tag) == .orderedSame })
        }

        Menu {
            ForEach(NotesCollectionSpec.defaultTagPresets) { opt in
                let isApplied = currentTags.contains(where: { $0.caseInsensitiveCompare(opt.name) == .orderedSame })
                Button {
                    CurioSymbolMicroMotion.fireLightImpact()
                    MobileNoteCanvasDetailView.toggleNoteTag(opt.name, for: latestDoc, in: store)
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
                        CurioSymbolMicroMotion.fireLightImpact()
                        MobileNoteCanvasDetailView.toggleNoteTag(custom, for: latestDoc, in: store)
                    } label: {
                        Label("#\(custom)", systemImage: "checkmark")
                    }
                }
            }

            if showsManageTagsAction {
                Divider()
                Button {
                    CurioSymbolMicroMotion.fireLightImpact()
                    MobileNoteCanvasDetailView.requestPresentTagEditor(for: latestDoc.id)
                } label: {
                    Label("Manage Tags…", systemImage: "plus")
                }
            }
        } label: {
            Label(
                currentTags.isEmpty ? "Tags" : "Tags (\(currentTags.count))",
                systemImage: "tag"
            )
        }
    }
}
