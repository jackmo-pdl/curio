import Accessibility
import Charts
import CryptoKit
import CurioCore
import PhotosUI
import SwiftUI
import UIKit

// MARK: - 0. Shared Share Sheet & Document Context Menu Preview Helpers

public struct MobileSharePayload: Identifiable {
    public let id = UUID()
    public let items: [Any]

    public init(items: [Any]) {
        self.items = items
    }
}

public struct MobileActivityShareSheet: UIViewControllerRepresentable {
    public let payload: MobileSharePayload

    public init(payload: MobileSharePayload) {
        self.payload = payload
    }

    public func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: payload.items, applicationActivities: nil)
    }

    public func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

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
        let activeFields = fields.filter { store.isFieldConditionallyVisible($0, on: document) }
        let coverField = activeFields.first(where: \.isCoverImage) ?? activeFields.first(where: { $0.kind == .image })
        let previewFields = activeFields.filter {
            !$0.isPrimaryTitle
                && !$0.configuration.isHiddenInDetail
                && $0.kind != .image
                && $0.kind != .secret
                && !($0.kind == .group && $0.configuration.groupItemKind == .secret)
        }.prefix(4)

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                if let cf = coverField,
                   case .media(let ref) = document.values[cf.id],
                   let img = store.loadUIImage(for: ref, in: document.collectionID, preferOriginal: false) {
                    let rawW = max(1, img.size.width)
                    let rawH = max(1, img.size.height)
                    let scale = min(58.0 / rawW, 76.0 / rawH)
                    Image(uiImage: img)
                        .resizable()
                        .frame(width: max(22, rawW * scale), height: max(22, rawH * scale))
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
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

/// Standard long-press context menu actions shared across Document rows and Gallery cards.
public struct MobileDocumentContextMenuActions: View {
    @Bindable var store: MobileWorkspaceStore
    public let document: DocumentRecord
    public var showsShowInCollection: Bool = false
    public var onEditDocument: (DocumentRecord) -> Void
    public var onNewDocument: (UUID) -> Void
    public var onQuickRecipes: (DocumentRecord) -> Void
    public var onShareDocument: (DocumentRecord) -> Void

    public init(
        store: MobileWorkspaceStore,
        document: DocumentRecord,
        showsShowInCollection: Bool = false,
        onEditDocument: @escaping (DocumentRecord) -> Void,
        onNewDocument: @escaping (UUID) -> Void,
        onQuickRecipes: @escaping (DocumentRecord) -> Void,
        onShareDocument: @escaping (DocumentRecord) -> Void
    ) {
        self.store = store
        self.document = document
        self.showsShowInCollection = showsShowInCollection
        self.onEditDocument = onEditDocument
        self.onNewDocument = onNewDocument
        self.onQuickRecipes = onQuickRecipes
        self.onShareDocument = onShareDocument
    }

    public var body: some View {
        if showsShowInCollection {
            Button {
                store.openDocumentInUI(document.id)
            } label: {
                Label("Show in Collection", systemImage: "folder")
            }
            Divider()
        }

        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            store.toggleFavorite(document.id)
        } label: {
            Label(
                document.isFavorite ? "Unpin Document" : "Pin Document",
                systemImage: document.isFavorite ? "pin.slash.fill" : "pin.fill"
            )
        }

        Button {
            onEditDocument(document)
        } label: {
            Label("Edit Document", systemImage: "pencil")
        }

        Button {
            onNewDocument(document.collectionID)
        } label: {
            Label("New Document", systemImage: "square.and.pencil")
        }

        Button {
            _ = store.duplicateDocument(document.id)
        } label: {
            Label("Duplicate Document", systemImage: "plus.square.on.square")
        }

        Button {
            onQuickRecipes(document)
        } label: {
            Label("Quick Recipes…", systemImage: "wand.and.stars")
        }

        Divider()

        Button {
            onShareDocument(document)
        } label: {
            Label("Share Document…", systemImage: "square.and.arrow.up")
        }

        Button {
            UIPasteboard.general.string = document.shortID
            store.showToast("Copied Short ID")
        } label: {
            Label("Copy Short ID", systemImage: "number")
        }

        let moveTargets = store.unlockedCollections.filter { $0.id != document.collectionID }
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
                Label("Move to", systemImage: "folder.badge.gearshape")
            }
        }

        Divider()

        Button(role: .destructive) {
            store.deleteDocument(document.id)
        } label: {
            Label("Delete Document", systemImage: "trash")
        }
    }
}

// MARK: - 1. Native iOS Document Detail View (Calm, Low-Density, 1:1 Mac Verbiage)

public struct MobileDocumentDetailView: View {
    @Bindable var store: MobileWorkspaceStore
    public let documentID: UUID

    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.colorScheme) private var colorScheme
    @State private var showEditorSheet: Bool = false
    @State private var showNewDocSheet: Bool = false
    @State private var showQuickRecipesSheet: Bool = false
    @State private var sharePayload: MobileSharePayload?
    @State private var revealedSecrets: [UUID: String] = [:]
    @State private var revealedGroupSecrets: [String: String] = [:]
    @State private var duplicatedDocumentID: UUID?
    @State private var webImageTargetField: FieldDefinition?
    @State private var pendingOfflineWebImageField: FieldDefinition?

    public init(store: MobileWorkspaceStore, documentID: UUID) {
        self.store = store
        self.documentID = documentID
    }

    public var body: some View {
        if let doc = store.documentsByID[documentID],
           let col = store.collections.first(where: { $0.id == doc.collectionID }) {
            let fields = store.fields(for: col.id)
            let visibleFields = fields.filter {
                !$0.configuration.isHiddenInDetail && store.isFieldConditionallyVisible($0, on: doc)
            }
            let coverField = visibleFields.first(where: \.isCoverImage) ?? visibleFields.first(where: { $0.kind == .image })
            let hasCoverMedia: Bool = {
                guard let cf = coverField,
                      case .media(let ref) = doc.values[cf.id],
                      store.loadUIImage(for: ref, in: col.id, preferOriginal: true) != nil else {
                    return false
                }
                return true
            }()

            let groups = groupedFields(
                visibleFields.filter { !(hasCoverMedia && $0.id == coverField?.id) },
                groupingMode: col.groupingMode
            )

            Group {
                if horizontalSizeClass == .regular {
                    padInspectorDetailBody(
                        doc: doc,
                        col: col,
                        fields: fields,
                        coverField: coverField,
                        hasCoverMedia: hasCoverMedia,
                        groups: groups
                    )
                } else {
                    List {
                        if let cf = coverField,
                           case .media(let ref) = doc.values[cf.id],
                           let img = store.loadUIImage(for: ref, in: col.id, preferOriginal: true) {
                            Section {
                                ZStack {
                                    Image(uiImage: img)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 184)
                                        .blur(radius: 24)
                                        .opacity(colorScheme == .dark ? 0.30 : 0.20)
                                        .clipped()

                                    Image(uiImage: img)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(maxHeight: 160)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .shadow(color: .black.opacity(0.16), radius: 6, y: 3)
                                        .padding(.vertical, 12)
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 184)
                                .listRowInsets(EdgeInsets())
                                .contextMenu {
                                    detailImageContextMenu(field: cf, image: img, doc: doc, col: col)
                                } preview: {
                                    Image(uiImage: img)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(maxWidth: 300, maxHeight: 300)
                                        .padding(8)
                                }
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
            .navigationTitle(horizontalSizeClass == .regular ? "" : doc.primaryTitle(fields: fields))
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(item: $duplicatedDocumentID) { newID in
                MobileDocumentDetailView(store: store, documentID: newID)
            }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        showNewDocSheet = true
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .accessibilityLabel("New document")

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        store.toggleFavorite(doc.id)
                    } label: {
                        Image(systemName: doc.isFavorite ? "pin.fill" : "pin")
                            .foregroundStyle(doc.isFavorite ? Color(hex: "#FF9500") : .accentColor)
                    }
                    .accessibilityLabel(doc.isFavorite ? "Unpin" : "Pin")

                    ShareLink(item: store.formattedDocumentSummaryText(for: doc)) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Share")

                    Button("Edit") {
                        showEditorSheet = true
                    }
                    .fontWeight(.semibold)

                    Menu {
                        Button {
                            sharePayload = MobileSharePayload(items: [store.formattedDocumentSummaryText(for: doc)])
                        } label: {
                            Label("Share Document…", systemImage: "square.and.arrow.up")
                        }

                        Button {
                            showQuickRecipesSheet = true
                        } label: {
                            Label("Quick Recipes…", systemImage: "wand.and.stars")
                        }

                        Divider()

                        Button {
                            UIPasteboard.general.string = store.formattedDocumentSummaryText(for: doc)
                            store.showToast("Copied summary")
                        } label: {
                            Label("Copy Summary", systemImage: "doc.on.doc")
                        }

                        Button {
                            UIPasteboard.general.string = "curio://open?id=\(doc.shortID)"
                            store.showToast("Copied curio:// link")
                        } label: {
                            Label("Copy Link", systemImage: "link")
                        }

                        Button {
                            UIPasteboard.general.string = store.documentJSONString(for: doc)
                            store.showToast("Copied JSON")
                        } label: {
                            Label("Copy JSON", systemImage: "curlybraces")
                        }

                        Divider()

                        Button {
                            if let copy = store.duplicateDocument(doc.id) {
                                duplicatedDocumentID = copy.id
                            }
                        } label: {
                            Label("Duplicate Document", systemImage: "plus.square.on.square")
                        }

                        let moveTargets = store.unlockedCollections.filter { $0.id != col.id }
                        if !moveTargets.isEmpty {
                            Menu {
                                ForEach(moveTargets) { target in
                                    Button {
                                        _ = store.moveDocument(doc.id, toCollectionID: target.id)
                                    } label: {
                                        Label(target.name, systemImage: target.iconName)
                                    }
                                }
                            } label: {
                                Label("Move to", systemImage: "folder.badge.gearshape")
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
                            Label("Delete Document", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Document Options")
                }
            }
            .sheet(isPresented: $showEditorSheet) {
                MobileDocumentEditorSheet(
                    store: store,
                    collectionID: col.id,
                    existingDocument: doc
                )
            }
            .sheet(isPresented: $showNewDocSheet) {
                MobileDocumentEditorSheet(
                    store: store,
                    collectionID: col.id
                )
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
            .sheet(item: $webImageTargetField) { targetField in
                let rawTitle = doc.primaryTitle(fields: fields)
                let prefill = rawTitle == "Untitled" ? "" : rawTitle
                MobileWebImageSearchSheet(
                    store: store,
                    collectionID: col.id,
                    initialQuery: prefill,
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
                Button("Turn Off Offline Mode & Search") {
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
            let key = col.isLocked ? (try? store.vaultKeyManager.resolveOrCreateActiveKey()) : nil
            if let ref = try? store.mediaVault.ingestImageData(
                data,
                originalFilename: "pasted.png",
                encryptionKeyForLockedCollection: key
            ) {
                var updated = doc
                updated.values[field.id] = .media(ref)
                _ = store.saveDocument(updated, isNew: false)
                store.showToast("Pasted image")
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
                Label("Find Web Image / Logo…", systemImage: "globe")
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
            return store.displayString(for: field, on: doc)
        }()

        if !plainValue.isEmpty {
            Button {
                if field.kind == .secret {
                    store.copySensitiveSecret(plainValue)
                } else {
                    UIPasteboard.general.string = plainValue
                    store.showToast("Copied \(field.name)")
                }
            } label: {
                Label("Copy Value", systemImage: "doc.on.doc")
            }

            Button {
                let pair = "\(field.name): \(plainValue)"
                if field.kind == .secret {
                    store.copySensitiveSecret(pair)
                } else {
                    UIPasteboard.general.string = pair
                    store.showToast("Copied field & value")
                }
            } label: {
                Label("Copy Field & Value", systemImage: "list.clipboard")
            }

            Divider()
        }

        Button {
            showEditorSheet = true
        } label: {
            Label("Edit Document", systemImage: "pencil")
        }
    }

    private struct FieldGroup {
        var header: String?
        var fields: [FieldDefinition]
    }

    @ViewBuilder
    private func padInspectorDetailBody(
        doc: DocumentRecord,
        col: CollectionSchema,
        fields: [FieldDefinition],
        coverField: FieldDefinition?,
        hasCoverMedia: Bool,
        groups: [FieldGroup]
    ) -> some View {
        let docTitle = doc.primaryTitle(fields: fields)
        let cardBorderColor = colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.055)

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Hero Cover & Document Title Stage
                if let cf = coverField,
                   hasCoverMedia,
                   case .media(let ref) = doc.values[cf.id],
                   let img = store.loadUIImage(for: ref, in: col.id, preferOriginal: true) {
                    VStack(alignment: .leading, spacing: 0) {
                        ZStack {
                            Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.035)

                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(maxWidth: .infinity)
                                .frame(height: 224)
                                .blur(radius: 28)
                                .opacity(colorScheme == .dark ? 0.34 : 0.24)
                                .clipped()

                            Image(uiImage: img)
                                .resizable()
                                .scaledToFit()
                                .frame(maxHeight: 192)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75)
                                )
                                .shadow(color: .black.opacity(0.20), radius: 12, y: 5)
                                .padding(.horizontal, 24)
                                .padding(.vertical, 16)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 224)
                        .clipped()
                        .contextMenu {
                            detailImageContextMenu(field: cf, image: img, doc: doc, col: col)
                        } preview: {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: 320, maxHeight: 320)
                                .padding(8)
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
                                    if doc.isFavorite {
                                        Image(systemName: "pin.fill")
                                            .font(.caption)
                                            .foregroundStyle(Color(hex: "#FF9500"))
                                    }
                                }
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
                                    .font(.title2.weight(.bold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                                if doc.isFavorite {
                                    Image(systemName: "pin.fill")
                                        .font(.footnote)
                                        .foregroundStyle(Color(hex: "#FF9500"))
                                }
                            }
                            Text(col.name)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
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
                        store.showToast("Copied Short ID")
                    } label: {
                        HStack(spacing: 6) {
                            Text("Short ID")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.secondary)
                            Text(doc.shortID)
                                .font(.system(.footnote, design: .monospaced).weight(.semibold))
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color(.tertiarySystemGroupedBackground), in: Capsule())
                            Image(systemName: "doc.on.doc")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Text("Updated \(doc.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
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
                let loadedImage: UIImage? = {
                    guard case .media(let ref) = doc.values[field.id] else { return nil }
                    return store.loadUIImage(for: ref, in: col.id, preferOriginal: true)
                }()
                if let loadedImage {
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
                } else if field.configuration.allowWebImageSearch {
                    Button {
                        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
                            pendingOfflineWebImageField = field
                        } else {
                            webImageTargetField = field
                        }
                    } label: {
                        Label("Find Image…", systemImage: "globe")
                            .font(.footnote.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                } else {
                    Text("—").font(.body).foregroundStyle(.tertiary)
                }

            case .secret:
                HStack(spacing: 10) {
                    if case .secret(let env) = evalVal {
                        if let plain = revealedSecrets[field.id] {
                            Text(plain)
                                .font(.system(.body, design: .monospaced))
                                .textSelection(.enabled)
                            Button {
                                store.copySensitiveSecret(plain)
                            } label: {
                                Image(systemName: "doc.on.doc")
                            }
                            .buttonStyle(.borderless)
                            Button {
                                revealedSecrets.removeValue(forKey: field.id)
                            } label: {
                                Image(systemName: "eye.slash")
                            }
                            .buttonStyle(.borderless)
                        } else {
                            Text("••••••••••••")
                                .font(.body)
                            Button("Reveal") {
                                Task {
                                    let ok = await store.authenticateBiometricsOrPasscode(reason: "Reveal \"\(field.name)\"")
                                    guard ok else { return }
                                    if let plain = try? store.cipher.decrypt(envelope: env, collectionID: col.id, fieldID: field.id) {
                                        revealedSecrets[field.id] = plain
                                    }
                                }
                            }
                            .font(.caption.weight(.semibold))
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    } else {
                        Text("—").font(.body).foregroundStyle(.tertiary)
                    }
                }

            case .documentReference, .documents, .inverseRelationship:
                let linkedDocs = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: store.formulaContext)
                if linkedDocs.isEmpty {
                    Text("—").font(.body).foregroundStyle(.tertiary)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(linkedDocs) { linked in
                                NavigationLink {
                                    MobileDocumentDetailView(store: store, documentID: linked.id)
                                } label: {
                                    HStack(spacing: 5) {
                                        Text(linked.primaryTitle(fields: store.fields(for: linked.collectionID)))
                                            .font(.subheadline.weight(.semibold))
                                        Image(systemName: "arrow.up.right")
                                            .font(.caption2.weight(.bold))
                                    }
                                    .foregroundStyle(Color.accentColor)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color.accentColor.opacity(0.11), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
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

            case .multiSelect:
                let selected: [String] = {
                    if case .multiSelect(let arr) = evalVal { return arr }
                    return []
                }()
                if selected.isEmpty {
                    Text("—").font(.body).foregroundStyle(.tertiary)
                } else {
                    let options = store.resolvedOptions(for: field)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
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

            case .rating:
                let stars = Int(evalVal.numericValue ?? 0)
                if stars <= 0 {
                    Text("—").font(.body).foregroundStyle(.tertiary)
                } else {
                    HStack(spacing: 3) {
                        ForEach(1...5, id: \.self) { idx in
                            Image(systemName: idx <= stars ? "star.fill" : "star")
                                .font(.subheadline)
                                .foregroundStyle(idx <= stars ? Color.yellow : Color.secondary.opacity(0.45))
                        }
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
                }

            case .url:
                let str = store.displayString(for: field, on: doc)
                if let url = URL(string: str), !str.isEmpty {
                    Link(destination: url) {
                        HStack(spacing: 5) {
                            Text(str)
                                .font(.subheadline.weight(.medium))
                                .lineLimit(1)
                            Image(systemName: "arrow.up.right.square")
                                .font(.caption)
                        }
                    }
                } else {
                    Text("—").font(.body).foregroundStyle(.tertiary)
                }

            case .email:
                let str = store.displayString(for: field, on: doc)
                if let url = URL(string: "mailto:\(str)"), !str.isEmpty {
                    Link(str, destination: url)
                        .font(.subheadline.weight(.medium))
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
                    MobileCodeBlockCardView(
                        rawValue: rawCode,
                        configuredLanguage: field.configuration.codeLanguage,
                        showLineNumbers: field.configuration.showCodeLineNumbers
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
        } else if itemField.kind == .image || itemField.kind == .secret || itemField.kind == .documentReference || itemField.kind == .color || itemField.kind == .codeBlock {
            detailGroupFieldRow(field: field, doc: doc, col: col)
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
        }
    }

    private func groupedFields(_ fields: [FieldDefinition], groupingMode: CollectionGroupingMode) -> [FieldGroup] {
        var result: [FieldGroup] = []
        var currentHeader: String?
        var currentItems: [FieldDefinition] = []

        for f in fields {
            let sec = groupingMode == .sections ? f.configuration.sectionTitle : nil
            if let sec, !sec.isEmpty, !currentItems.isEmpty {
                result.append(FieldGroup(header: currentHeader, fields: currentItems))
                currentItems = []
                currentHeader = sec
            } else if let sec, !sec.isEmpty {
                currentHeader = sec
            }
            currentItems.append(f)
            if f.configuration.addDividerAfter {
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
            let loadedImage: UIImage? = {
                guard case .media(let ref) = doc.values[field.id] else { return nil }
                return store.loadUIImage(for: ref, in: col.id, preferOriginal: true)
            }()
            HStack(spacing: 12) {
                Text(field.name)
                    .foregroundStyle(.secondary)
                Spacer()
                if let loadedImage {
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
                } else if field.configuration.allowWebImageSearch {
                    Button {
                        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
                            pendingOfflineWebImageField = field
                        } else {
                            webImageTargetField = field
                        }
                    } label: {
                        Label("Find Image…", systemImage: "globe")
                            .font(.footnote.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                } else {
                    Text("—").foregroundStyle(.tertiary)
                }
            }
            .contextMenu {
                detailImageContextMenu(field: field, image: loadedImage, doc: doc, col: col)
            }

        case .secret:
            HStack {
                Text(field.name)
                    .foregroundStyle(.secondary)
                Spacer()
                if case .secret(let env) = evalVal {
                    if let plain = revealedSecrets[field.id] {
                        Text(plain)
                            .font(.system(.subheadline, design: .monospaced))
                            .textSelection(.enabled)
                        Button {
                            store.copySensitiveSecret(plain)
                        } label: {
                            Image(systemName: "doc.on.doc")
                        }
                        .buttonStyle(.borderless)
                        Button {
                            revealedSecrets.removeValue(forKey: field.id)
                        } label: {
                            Image(systemName: "eye.slash")
                        }
                        .buttonStyle(.borderless)
                    } else {
                        Text("••••••••")
                            .font(.subheadline)
                        Button("Reveal") {
                            Task {
                                let ok = await store.authenticateBiometricsOrPasscode(reason: "Reveal \"\(field.name)\"")
                                guard ok else { return }
                                if let plain = try? store.cipher.decrypt(envelope: env, collectionID: col.id, fieldID: field.id) {
                                    revealedSecrets[field.id] = plain
                                }
                            }
                        }
                        .font(.footnote.weight(.semibold))
                        .buttonStyle(.bordered)
                    }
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

        case .url:
            let str = store.displayString(for: field, on: doc)
            Group {
                if let url = URL(string: str), !str.isEmpty {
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

        case .email:
            let str = store.displayString(for: field, on: doc)
            Group {
                if let url = URL(string: "mailto:\(str)"), !str.isEmpty {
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
                    MobileCodeBlockCardView(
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
    private func detailGroupFieldRow(field: FieldDefinition, doc: DocumentRecord, col: CollectionSchema) -> some View {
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
                Text(field.name)
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                if itemField.kind == .image {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(indexedNonEmpty, id: \.offset) { _, item in
                                if case .media(let ref) = item,
                                   let img = store.loadUIImage(for: ref, in: col.id, preferOriginal: true) {
                                    Image(uiImage: img)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 72, height: 72)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .contextMenu {
                                            Button {
                                                UIPasteboard.general.image = img
                                                store.showToast("Copied image")
                                            } label: {
                                                Label("Copy Image", systemImage: "doc.on.doc")
                                            }
                                            Button {
                                                sharePayload = MobileSharePayload(items: [img])
                                            } label: {
                                                Label("Share Image…", systemImage: "square.and.arrow.up")
                                            }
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
                                    if let plain = revealedGroupSecrets[key] {
                                        Text(plain)
                                            .font(.system(.subheadline, design: .monospaced))
                                            .textSelection(.enabled)
                                        Spacer(minLength: 4)
                                        Button {
                                            store.copySensitiveSecret(plain)
                                        } label: {
                                            Image(systemName: "doc.on.doc")
                                        }
                                        .buttonStyle(.borderless)
                                        Button {
                                            revealedGroupSecrets.removeValue(forKey: key)
                                        } label: {
                                            Image(systemName: "eye.slash")
                                        }
                                        .buttonStyle(.borderless)
                                    } else {
                                        Text("••••••••")
                                            .font(.subheadline)
                                        Spacer(minLength: 4)
                                        Button("Reveal") {
                                            Task {
                                                let ok = await store.authenticateBiometricsOrPasscode(reason: "Reveal \"\(field.name) #\(slotIdx + 1)\"")
                                                guard ok else { return }
                                                if let plain = try? store.cipher.decrypt(envelope: env, collectionID: col.id, fieldID: field.id) {
                                                    revealedGroupSecrets[key] = plain
                                                }
                                            }
                                        }
                                        .font(.caption.weight(.semibold))
                                        .buttonStyle(.bordered)
                                    }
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
                                if let u = URL(string: s), !s.isEmpty {
                                    Link(s, destination: u)
                                        .font(.subheadline)
                                        .lineLimit(1)
                                } else {
                                    Text(s).font(.subheadline)
                                }

                            case .email:
                                let s = item.formatted(for: itemField)
                                if let u = URL(string: "mailto:\(s)"), !s.isEmpty {
                                    Link(s, destination: u)
                                        .font(.subheadline)
                                        .lineLimit(1)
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
                                let stars = Int(item.numericValue ?? 0)
                                HStack(spacing: 3) {
                                    ForEach(1...5, id: \.self) { i in
                                        Image(systemName: i <= stars ? "star.fill" : "star")
                                            .font(.caption)
                                            .foregroundStyle(i <= stars ? Color.yellow : Color.secondary)
                                    }
                                }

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

                            case .codeBlock:
                                MobileCodeBlockCardView(
                                    rawValue: item.stringValue,
                                    configuredLanguage: itemField.configuration.codeLanguage,
                                    showLineNumbers: itemField.configuration.showCodeLineNumbers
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
                } else {
                    Button {
                        showEditorSheet = true
                    } label: {
                        Label("Edit Document", systemImage: "pencil")
                    }
                }
            }
        }
    }
}

// MARK: - 2. Native iOS Document Editor Sheet (`New document` / `Edit document`)

public struct MobileDocumentEditorSheet: View {
    private struct EditorImageSlotTarget: Identifiable, Equatable {
        let field: FieldDefinition
        let groupIndex: Int?
        var scope: WebImageSearchScope? = nil
        var id: String { "\(field.id.uuidString):\(groupIndex.map(String.init) ?? "scalar"):\(scope?.rawValue ?? "auto")" }
    }

    @Bindable var store: MobileWorkspaceStore
    public let collectionID: UUID
    public let isNewDocument: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var draft: DocumentRecord
    @State private var secretInputs: [UUID: String] = [:]
    @State private var groupSecretInputs: [String: String] = [:]
    @State private var numericInputs: [UUID: String] = [:]
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var activeImageSlotTarget: EditorImageSlotTarget?
    @State private var autoFillQuery: String = ""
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

    private let swatchChoices = [
        "#007AFF", "#5856D6", "#AF52DE", "#FF2D55", "#FF3B30",
        "#FF9500", "#FFCC00", "#34C759", "#00C7BE", "#8E8E93"
    ]

    public init(
        store: MobileWorkspaceStore,
        collectionID: UUID,
        existingDocument: DocumentRecord? = nil,
        prefillCatalogQuery: String? = nil
    ) {
        self.store = store
        self.collectionID = collectionID
        if let existingDocument {
            self.isNewDocument = false
            self._draft = State(initialValue: existingDocument)
        } else {
            self.isNewDocument = true
            self._draft = State(initialValue: DocumentRecord(collectionID: collectionID))
        }
        self._autoFillQuery = State(initialValue: prefillCatalogQuery ?? "")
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
        let allCollectionFields = store.fields(for: collectionID)
        let liveDoc = liveDraftForVisibility
        let liveCtx = liveFormulaContextForDraft
        let editableFields = allCollectionFields.filter { f in
            !f.kind.isComputed && FormulaAndSummaryEngine.isFieldConditionallyVisible(
                f,
                on: liveDoc,
                collectionFields: allCollectionFields,
                context: liveCtx
            )
        }
        let groups = editorFieldGroups(editableFields, groupingMode: col?.groupingMode ?? .dividers)

        return NavigationStack {
            Form {
                if let col, !col.containerKind.isNoteContainer {
                    let activeCategory = autoFillCategoryOverride ?? col.catalogCategory
                    Section {
                        HStack(spacing: 8) {
                            Menu {
                                ForEach(CatalogCategory.allCases.filter { $0 != .customREST || col.customCatalogConfig != nil }) { cat in
                                    Button {
                                        autoFillCategoryOverride = cat
                                        if !autoFillQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                            triggerCatalogLookup(in: col)
                                        }
                                    } label: {
                                        Label(cat.displayName, systemImage: cat.symbolName)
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
                                .textInputAutocapitalization(.words)
                                .submitLabel(.search)
                                .onSubmit { triggerCatalogLookup(in: col) }

                            Button {
                                showBarcodeScanner = true
                            } label: {
                                Image(systemName: "barcode.viewfinder")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Scan Barcode")

                            Button {
                                triggerCatalogLookup(in: col)
                            } label: {
                                if isSearchingCatalog || isDownloadingCover {
                                    ProgressView()
                                } else {
                                    Image(systemName: "sparkles")
                                }
                            }
                            .buttonStyle(.borderless)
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
                                        ].compactMap { $0 }.joined(separator: " • ")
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
                    } header: {
                        CurioMobileSectionHeader("Auto fill from online catalog")
                    }
                    .textCase(nil)
                }

                ForEach(Array(groups.enumerated()), id: \.offset) { idx, group in
                    Section {
                        ForEach(group.fields) { field in
                            editorControl(for: field, in: col)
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

                Section {
                    Toggle("Pin", isOn: $draft.isFavorite)
                }

                if !isNewDocument {
                    Section {
                        Button(role: .destructive) {
                            store.deleteDocument(draft.id)
                            dismiss()
                        } label: {
                            Label("Delete document", systemImage: "trash")
                        }
                    }
                }
            }
            .curioMobileListEdgeBlur()
            .animation(.snappy(duration: 0.24), value: editableFields.map(\.id))
            .navigationTitle(isNewDocument ? "New document" : "Edit document")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        commitSave()
                    }
                    .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showBarcodeScanner) {
                CameraScannerSheet(mode: .catalogBarcode) { scannedCode in
                    autoFillQuery = scannedCode
                    if let col {
                        triggerCatalogLookup(in: col)
                    }
                }
            }
            .alert("Offline Mode Is On", isPresented: $showOfflineConsentAlert) {
                Button("Keep Offline", role: .cancel) {}
                Button("Allow Auto-Fill") {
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
                Button("Turn Off Offline Mode & Search") {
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
                let rawTitle = draft.primaryTitle(fields: allCollectionFields)
                let fallbackSeed = autoFillQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                let prefill = (rawTitle == "Untitled" || rawTitle.isEmpty) ? fallbackSeed : rawTitle
                MobileWebImageSearchSheet(
                    store: store,
                    collectionID: collectionID,
                    initialQuery: prefill,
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
                    if let data = try? await newItem.loadTransferable(type: Data.self) {
                        let isLocked = col?.isLocked ?? false
                        let key = isLocked ? (try? store.vaultKeyManager.resolveOrCreateActiveKey()) : nil
                        if let ref = try? store.mediaVault.ingestImageData(
                            data,
                            originalFilename: "photo.jpg",
                            encryptionKeyForLockedCollection: key
                        ) {
                            assignImageMedia(ref, to: slotTarget)
                        }
                    }
                }
            }
            .onAppear {
                if !autoFillQuery.isEmpty, let col {
                    triggerCatalogLookup(in: col)
                }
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

    @ViewBuilder
    private func editorControl(for field: FieldDefinition, in col: CollectionSchema?) -> some View {
        let current = draft.values[field.id] ?? .empty

        switch field.kind {
        case .text, .timeInterval:
            TextField(field.name, text: Binding(
                get: { current.stringValue },
                set: { draft.values[field.id] = $0.isEmpty ? .empty : .text($0) }
            ))

        case .email:
            TextField(field.name, text: Binding(
                get: { current.stringValue },
                set: { draft.values[field.id] = $0.isEmpty ? .empty : .text($0) }
            ))
            .keyboardType(.emailAddress)
            .textContentType(.emailAddress)
            .textInputAutocapitalization(.never)

        case .url:
            TextField(field.name, text: Binding(
                get: { current.stringValue },
                set: { draft.values[field.id] = $0.isEmpty ? .empty : .text($0) }
            ))
            .keyboardType(.URL)
            .textContentType(.URL)
            .textInputAutocapitalization(.never)

        case .phone:
            TextField(field.name, text: Binding(
                get: { current.stringValue },
                set: { draft.values[field.id] = $0.isEmpty ? .empty : .text($0) }
            ))
            .keyboardType(.phonePad)
            .textContentType(.telephoneNumber)

        case .multilineText:
            VStack(alignment: .leading, spacing: 4) {
                Text(field.name)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextEditor(text: Binding(
                    get: { current.stringValue },
                    set: { draft.values[field.id] = $0.isEmpty ? .empty : .text($0) }
                ))
                .frame(minHeight: 84)
            }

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

        case .integer:
            TextField(field.name, text: Binding(
                get: {
                    if let raw = numericInputs[field.id] { return raw }
                    if case .integer(let v) = current { return String(v) }
                    return ""
                },
                set: { str in
                    numericInputs[field.id] = str
                    let trimmed = str.trimmingCharacters(in: .whitespaces)
                    if let parsed = Int64(trimmed) {
                        draft.values[field.id] = .integer(parsed)
                    } else if trimmed.isEmpty {
                        draft.values.removeValue(forKey: field.id)
                    }
                }
            ))
            .keyboardType(.numberPad)

        case .decimal, .currency:
            TextField(field.name, text: Binding(
                get: {
                    if let raw = numericInputs[field.id] { return raw }
                    if let n = current.numericValue {
                        return n.truncatingRemainder(dividingBy: 1) == 0
                            ? String(Int64(n))
                            : String(n)
                    }
                    return ""
                },
                set: { str in
                    numericInputs[field.id] = str
                    let cleaned = str.replacingOccurrences(of: "[^0-9.-]", with: "", options: .regularExpression)
                    if let parsed = Double(cleaned) {
                        draft.values[field.id] = .decimal(parsed)
                    } else if cleaned.isEmpty {
                        draft.values.removeValue(forKey: field.id)
                    }
                }
            ))
            .keyboardType(.decimalPad)

        case .checkbox:
            Toggle(field.name, isOn: Binding(
                get: {
                    if case .boolean(let b) = current { return b }
                    return false
                },
                set: { draft.values[field.id] = .boolean($0) }
            ))

        case .rating:
            HStack {
                Text(field.name)
                Spacer()
                let stars = Int(current.numericValue ?? 0)
                ForEach(1...5, id: \.self) { idx in
                    Button {
                        draft.values[field.id] = .integer(Int64(idx == stars ? 0 : idx))
                    } label: {
                        Image(systemName: idx <= stars ? "star.fill" : "star")
                            .foregroundStyle(idx <= stars ? Color.yellow : Color.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

        case .date:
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

        case .color:
            HStack {
                Text(field.name)
                Spacer()
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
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
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Color \(hex)")
                        }
                    }
                    .padding(.horizontal, 4)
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
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Text(field.name)
                    Spacer()
                    if let img = loadedImage {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 46, height: 46)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Text(current.isEmpty ? "Choose Photo" : "Replace")
                            .font(.subheadline)
                    }
                    .buttonStyle(.borderless)
                    .simultaneousGesture(TapGesture().onEnded {
                        activeImageSlotTarget = EditorImageSlotTarget(field: field, groupIndex: nil)
                    })
                }

                if field.configuration.allowWebImageSearch {
                    HStack {
                        Spacer()
                        Button {
                            triggerWebImageSearch(for: field, groupIndex: nil)
                        } label: {
                            Label("Find Image…", systemImage: "globe")
                                .font(.footnote.weight(.medium))
                        }
                        .buttonStyle(.bordered)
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
                    let isLocked = col?.isLocked ?? false
                    let key = isLocked ? (try? store.vaultKeyManager.resolveOrCreateActiveKey()) : nil
                    if let ref = try? store.mediaVault.ingestImageData(
                        data,
                        originalFilename: "pasted.png",
                        encryptionKeyForLockedCollection: key
                    ) {
                        draft.values[field.id] = .media(ref)
                        store.showToast("Pasted image")
                    }
                } label: {
                    Label("Paste Image", systemImage: "doc.on.clipboard")
                }

                if field.configuration.allowWebImageSearch {
                    Button {
                        triggerWebImageSearch(for: field, groupIndex: nil)
                    } label: {
                        Label("Find Web Image / Logo…", systemImage: "globe")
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

        case .secret:
            SecureField(
                current.isEmpty ? field.name : "\(field.name) (••••••)",
                text: Binding(
                    get: { secretInputs[field.id] ?? "" },
                    set: { secretInputs[field.id] = $0 }
                )
            )
            .textContentType(.password)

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

            ForEach(Array(items.enumerated()), id: \.offset) { idx, slotVal in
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
        case .text, .timeInterval:
            TextField(placeholder, text: Binding(
                get: { value.stringValue },
                set: { updateGroupSlot(for: field, at: slotIndex, to: $0.isEmpty ? .empty : .text($0)) }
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

        case .multilineText, .codeBlock:
            TextEditor(text: Binding(
                get: { value.stringValue },
                set: { updateGroupSlot(for: field, at: slotIndex, to: $0.isEmpty ? .empty : .text($0)) }
            ))
            .font(itemKind == .codeBlock ? .system(size: 13, design: .monospaced) : .body)
            .textInputAutocapitalization(itemKind == .codeBlock ? .never : .sentences)
            .autocorrectionDisabled(itemKind == .codeBlock)
            .frame(minHeight: 64)

        case .integer:
            TextField(placeholder, text: Binding(
                get: {
                    if case .integer(let v) = value { return String(v) }
                    return ""
                },
                set: {
                    if let parsed = Int64($0.trimmingCharacters(in: .whitespaces)) {
                        updateGroupSlot(for: field, at: slotIndex, to: .integer(parsed))
                    } else if $0.isEmpty {
                        updateGroupSlot(for: field, at: slotIndex, to: .empty)
                    }
                }
            ))
            .keyboardType(.numberPad)

        case .decimal, .currency:
            TextField(placeholder, text: Binding(
                get: {
                    if let n = value.numericValue { return String(n) }
                    return ""
                },
                set: {
                    if let parsed = Double($0.trimmingCharacters(in: .whitespaces)) {
                        updateGroupSlot(for: field, at: slotIndex, to: .decimal(parsed))
                    } else if $0.isEmpty {
                        updateGroupSlot(for: field, at: slotIndex, to: .empty)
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
                let stars = Int(value.numericValue ?? 0)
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
            HStack(spacing: 10) {
                if let img = loadedImage {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Text(value.isEmpty ? "Choose Photo" : "Replace")
                        .font(.subheadline)
                }
                .buttonStyle(.borderless)
                .simultaneousGesture(TapGesture().onEnded {
                    activeImageSlotTarget = EditorImageSlotTarget(field: field, groupIndex: slotIndex)
                })

                Spacer()

                if field.configuration.allowWebImageSearch {
                    Button {
                        triggerWebImageSearch(for: field, groupIndex: slotIndex)
                    } label: {
                        Label("Find Image…", systemImage: "globe")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                }
            }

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

    private func assignImageMedia(_ mediaRef: MediaReference, to target: EditorImageSlotTarget) {
        if let idx = target.groupIndex {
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

    private func appendGroupSlot(for field: FieldDefinition) {
        var items = field.normalizedGroupItems(from: draft.values[field.id])
        items.append(.empty)
        draft.values[field.id] = .group(items)
    }

    private func removeGroupSlot(for field: FieldDefinition, at index: Int) {
        var items = field.normalizedGroupItems(from: draft.values[field.id])
        guard items.indices.contains(index) else { return }
        items.remove(at: index)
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

    private func triggerCatalogLookup(in col: CollectionSchema) {
        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            showOfflineConsentAlert = true
            return
        }
        executeCatalogLookup(in: col)
    }

    private func executeCatalogLookup(in col: CollectionSchema) {
        let q = autoFillQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        let activeCategory = autoFillCategoryOverride ?? col.catalogCategory
        isSearchingCatalog = true
        Task {
            do {
                autoFillResults = try await store.catalogService.search(
                    query: q,
                    category: activeCategory,
                    customConfig: col.customCatalogConfig
                )
            } catch {
                store.showToast(error.localizedDescription)
                autoFillResults = []
            }
            isSearchingCatalog = false
        }
    }

    private func applyCatalogResult(_ item: CatalogSearchItem, in col: CollectionSchema) {
        var cFields = store.fields(for: col.id)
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
            store.saveField(newCover)
            cFields = store.fields(for: col.id)
        }

        numericInputs.removeAll()
        draft.values = CatalogService.applyCatalogItem(
            item,
            coverMedia: nil,
            to: cFields,
            existingValues: draft.values
        )
        autoFillResults = []

        isDownloadingCover = true
        Task { @MainActor in
            defer { isDownloadingCover = false }
            let encKey = col.isLocked ? (try? store.vaultKeyManager.resolveOrCreateActiveKey()) : nil
            if let coverRef = await store.catalogService.resolveAndIngestArtwork(
                for: item,
                category: activeCategory,
                into: store.mediaVault,
                encryptionKey: encKey
            ) {
                let latestFields = store.fields(for: col.id)
                if let targetCover = latestFields.first(where: \.isCoverImage) ?? latestFields.first(where: { $0.kind == .image }) {
                    draft.values[targetCover.id] = .media(coverRef)
                }
            }
        }
    }

    private func commitSave() {
        for (fid, plain) in secretInputs where !plain.isEmpty {
            if let env = try? store.cipher.encrypt(plaintext: plain, collectionID: collectionID, fieldID: fid) {
                draft.values[fid] = .secret(env)
            }
        }
        let allFields = store.fields(for: collectionID)
        for groupField in allFields where groupField.kind == .group && groupField.configuration.groupItemKind == .secret {
            let prefix = "\(groupField.id.uuidString):"
            var items = groupField.normalizedGroupItems(from: draft.values[groupField.id])
            var didEncryptAny = false
            for (secKey, plain) in groupSecretInputs where secKey.hasPrefix(prefix) && !plain.isEmpty {
                if let idx = Int(secKey.dropFirst(prefix.count)),
                   let env = try? store.cipher.encrypt(plaintext: plain, collectionID: collectionID, fieldID: groupField.id) {
                    while items.count <= idx { items.append(.empty) }
                    items[idx] = .secret(env)
                    didEncryptAny = true
                }
            }
            if didEncryptAny {
                draft.values[groupField.id] = .group(items)
            }
        }
        if store.saveDocument(draft, isNew: isNewDocument) {
            dismiss()
        }
    }
}

// MARK: - 3. Fields Manager Sheet (`Fields` -> `Edit field` / `New field`, 1:1 Mac Verbiage)

public struct MobileFieldsManagerSheet: View {
    @Bindable var store: MobileWorkspaceStore
    public let collectionID: UUID
    @Environment(\.dismiss) private var dismiss

    @State private var isEditMode: Bool
    @State private var editingField: FieldDefinition?
    @State private var isAddingNewField: Bool = false
    @State private var infoKind: FieldKind?

    public init(store: MobileWorkspaceStore, collectionID: UUID, initialEditMode: Bool = false) {
        self.store = store
        self.collectionID = collectionID
        self._isEditMode = State(initialValue: initialEditMode)
    }

    public var body: some View {
        let existing = store.fields(for: collectionID)

        return NavigationStack {
            List {
                if !existing.isEmpty {
                    Section {
                        ForEach(existing) { field in
                            HStack(spacing: 12) {
                                if isEditMode && existing.count > 1 {
                                    Button {
                                        withAnimation(.spring(duration: 0.25)) {
                                            store.deleteField(field.id)
                                        }
                                    } label: {
                                        Image(systemName: "minus.circle.fill")
                                            .foregroundStyle(.red)
                                            .font(.title3)
                                    }
                                    .buttonStyle(.plain)
                                }

                                Image(systemName: field.kind.symbolName)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 22)

                                Text(field.name)
                                    .font(.body)

                                Spacer()

                                if !isEditMode {
                                    Text(field.kind.displayName)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                    Button {
                                        isAddingNewField = false
                                        editingField = field
                                    } label: {
                                        Image(systemName: "chevron.right")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.tertiary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .onMove { indices, newOffset in
                            var updated = existing
                            updated.move(fromOffsets: indices, toOffset: newOffset)
                            store.reorderFields(in: collectionID, orderedFields: updated)
                        }
                    }
                }

                Section {
                    ForEach(FieldKind.allFieldsCatalogOrder) { kind in
                        HStack(spacing: 12) {
                            Button {
                                beginNewField(of: kind, sortOrder: existing.count)
                            } label: {
                                HStack(spacing: 12) {
                                    if isEditMode {
                                        Image(systemName: "plus.circle.fill")
                                            .foregroundStyle(.green)
                                            .font(.title3)
                                    }
                                    Image(systemName: kind.symbolName)
                                        .foregroundStyle(.secondary)
                                        .frame(width: 22)
                                    Text(kind.displayName)
                                        .font(.body)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                }
                            }
                            .buttonStyle(.plain)

                            if kind.needsFieldsCatalogInfoButton && !isEditMode {
                                Button {
                                    infoKind = kind
                                } label: {
                                    Image(systemName: "info.circle")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                } header: {
                    CurioMobileSectionHeader("All Fields")
                }
                .textCase(nil)
            }
            .listStyle(.insetGrouped)
            .curioMobileListEdgeBlur()
            .environment(\.editMode, .constant(isEditMode ? .active : .inactive))
            .navigationTitle("Fields")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditMode ? "Done" : "Edit") {
                        withAnimation(.spring(duration: 0.25)) {
                            isEditMode.toggle()
                        }
                    }
                    .fontWeight(.semibold)
                }
            }
            .sheet(item: $editingField) { field in
                MobileEditSingleFieldSheet(
                    store: store,
                    field: field,
                    isNew: isAddingNewField,
                    canDelete: existing.count > 1
                )
            }
            .sheet(item: $infoKind) { kind in
                MobileInfoGuideSheet(
                    title: kind.displayName,
                    summary: kind.tooltipExplanation
                        .replacingOccurrences(of: "Touch ID", with: "Face ID")
                        .replacingOccurrences(of: "macOS Keychain", with: "Keychain")
                        .replacingOccurrences(of: "records", with: "documents")
                        .replacingOccurrences(of: "record", with: "document"),
                    steps: [],
                    example: kind.tooltipExample
                )
                .presentationDetents([.medium])
            }
        }
    }

    private func beginNewField(of kind: FieldKind, sortOrder: Int) {
        var config = FieldConfiguration()
        if kind == .currency { config.currencyCode = "USD" }
        if kind == .documentReference || kind == .documents {
            config.targetCollectionID = store.collections.first(where: { $0.id != collectionID })?.id ?? collectionID
        }
        if kind == .group {
            config.groupItemKind = .text
            config.groupRepeatMode = .dynamic
            config.groupFixedCount = 3
        }
        if kind == .codeBlock {
            config.codeLanguage = "auto"
            config.showCodeLineNumbers = true
        }
        let draft = FieldDefinition(
            collectionID: collectionID,
            name: kind.displayName,
            kind: kind,
            sortOrder: sortOrder,
            showInTable: kind != .image && kind != .secret && kind != .multilineText && kind != .codeBlock,
            configuration: config
        )
        isAddingNewField = true
        editingField = draft
    }
}

private struct MobileEditSingleFieldSheet: View {
    @Bindable var store: MobileWorkspaceStore
    @State var field: FieldDefinition
    let isNew: Bool
    let canDelete: Bool
    @Environment(\.dismiss) private var dismiss

    @State private var newOptionText: String = ""
    @State private var addInverseRelationship: Bool = true
    @State private var formulaSelectedRange: NSRange = NSRange(location: 0, length: 0)
    @State private var formulaFocusTrigger: Int = 0
    @State private var quickFormulaCategory: FormulaCategory = .mathAndFinance
    @State private var visibilityFormulaRange: NSRange = NSRange(location: 0, length: 0)
    @State private var visibilityFormulaFocusTrigger: Int = 0

    private let currencyChoices = ["USD", "EUR", "GBP", "CAD", "AUD", "JPY", "CHF"]

    private var formulaVariableTokens: [String] {
        let sibs = store.fields(for: field.collectionID).filter { $0.id != field.id }
        var tokens: [String] = sibs
            .filter { $0.kind != .image && $0.kind != .secret }
            .map(\.name)
        for linkField in sibs where (linkField.kind == .documentReference || linkField.kind == .documents || linkField.kind == .inverseRelationship) {
            let targetFields = store.targetFieldsForRelationshipField(linkField)
                .filter { $0.kind != .image && $0.kind != .secret && $0.kind != .inverseRelationship }
            for tf in targetFields.prefix(8) {
                tokens.append("\(linkField.name).\(tf.name)")
            }
        }
        return tokens
    }

    private func insertFormulaToken(_ snippet: String, cursorOffsetInSnippet: Int? = nil) {
        let current = field.configuration.formulaExpression ?? ""
        let currentNS = current as NSString
        let safeLoc = min(max(0, formulaSelectedRange.location), currentNS.length)
        let safeLen = min(max(0, formulaSelectedRange.length), currentNS.length - safeLoc)
        let replaceRange = NSRange(location: safeLoc, length: safeLen)
        let updated = currentNS.replacingCharacters(in: replaceRange, with: snippet)
        let snippetLen = (snippet as NSString).length
        let offset = cursorOffsetInSnippet.map { min(max(0, $0), snippetLen) } ?? snippetLen
        field.configuration.formulaExpression = updated
        formulaSelectedRange = NSRange(location: safeLoc + offset, length: 0)
        formulaFocusTrigger &+= 1
    }

    private func applyFullFormulaExample(_ example: String) {
        field.configuration.formulaExpression = example
        formulaSelectedRange = NSRange(location: (example as NSString).length, length: 0)
        formulaFocusTrigger &+= 1
    }

    private func insertVisibilityFormulaToken(_ snippet: String) {
        var rule = field.configuration.conditionalVisibility ?? ConditionalVisibilityRule(isEnabled: true, mode: .formula)
        let currentNS = rule.formulaCondition as NSString
        let safeLoc = min(max(0, visibilityFormulaRange.location), currentNS.length)
        let safeLen = min(max(0, visibilityFormulaRange.length), currentNS.length - safeLoc)
        let replaceRange = NSRange(location: safeLoc, length: safeLen)
        rule.formulaCondition = currentNS.replacingCharacters(in: replaceRange, with: snippet)
        field.configuration.conditionalVisibility = rule
        visibilityFormulaRange = NSRange(location: safeLoc + (snippet as NSString).length, length: 0)
        visibilityFormulaFocusTrigger &+= 1
    }

    private func makeDefaultVisibilityClause(from siblings: [FieldDefinition]) -> VisibilityConditionClause? {
        guard let firstSib = siblings.first else { return nil }
        let defaultOp = VisibilityConditionOperator.supportedOperators(for: firstSib.kind).first ?? .equals
        let defaultVal: String = {
            if firstSib.kind == .select || firstSib.kind == .multiSelect {
                return store.resolvedOptions(for: firstSib).first?.name ?? ""
            }
            return ""
        }()
        return VisibilityConditionClause(sourceFieldID: firstSib.id, op: defaultOp, comparisonValue: defaultVal)
    }

    var body: some View {
        let col = store.collections.first(where: { $0.id == field.collectionID })
        let siblingFields = store.fields(for: field.collectionID).filter { $0.id != field.id }

        return NavigationStack {
            Form {
                Section {
                    TextField("Field name", text: $field.name)
                }

                // Type-specific configuration
                switch field.kind {
                case .currency:
                    Section {
                        Picker("Currency", selection: Binding(
                            get: { field.configuration.currencyCode ?? "USD" },
                            set: { field.configuration.currencyCode = $0 }
                        )) {
                            ForEach(currencyChoices, id: \.self) { code in
                                Text(code).tag(code)
                            }
                        }
                    }

                case .codeBlock:
                    Section {
                        Picker("Default Language", selection: Binding(
                            get: { CodeBlockLanguage.fromAlias(field.configuration.codeLanguage) ?? .auto },
                            set: { field.configuration.codeLanguage = $0.rawValue }
                        )) {
                            ForEach(CodeBlockLanguage.allCases) { lang in
                                Text(lang.displayName).tag(lang)
                            }
                        }
                        Toggle("Show Line Numbers", isOn: $field.configuration.showCodeLineNumbers)
                    } header: {
                        CurioMobileSectionHeader("Code Block")
                    }
                    .textCase(nil)

                case .select, .multiSelect:
                    Section {
                        Picker("List Source", selection: Binding<UUID?>(
                            get: { field.configuration.sharedPicklistID },
                            set: { field.configuration.sharedPicklistID = $0 }
                        )) {
                            Text("Custom Options").tag(UUID?.none)
                            ForEach(store.picklists) { list in
                                Text(list.name).tag(UUID?.some(list.id))
                            }
                        }

                        if field.configuration.sharedPicklistID == nil {
                            ForEach(field.configuration.inlineOptions) { opt in
                                HStack {
                                    Circle()
                                        .fill(Color(hex: opt.colorHex))
                                        .frame(width: 10, height: 10)
                                    Text(opt.name)
                                    Spacer()
                                    Button(role: .destructive) {
                                        field.configuration.inlineOptions.removeAll { $0.id == opt.id }
                                    } label: {
                                        Image(systemName: "minus.circle")
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                            HStack {
                                TextField("New option", text: $newOptionText)
                                Button("Add") {
                                    let trimmed = newOptionText.trimmingCharacters(in: .whitespacesAndNewlines)
                                    guard !trimmed.isEmpty else { return }
                                    field.configuration.inlineOptions.append(
                                        PicklistOption(name: trimmed, sortOrder: field.configuration.inlineOptions.count)
                                    )
                                    newOptionText = ""
                                }
                                .disabled(newOptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            }
                        }
                    } header: {
                        CurioMobileSectionHeader("Options")
                    }
                    .textCase(nil)

                case .documentReference, .documents:
                    Section {
                        Picker("Target Collection", selection: Binding<UUID?>(
                            get: { field.configuration.targetCollectionID ?? field.collectionID },
                            set: { field.configuration.targetCollectionID = $0 }
                        )) {
                            ForEach(store.unlockedCollections) { target in
                                Text(target.name).tag(UUID?.some(target.id))
                            }
                        }
                        Toggle("Add Inverse Relationship", isOn: $addInverseRelationship)
                    } header: {
                        CurioMobileSectionHeader("Relationship")
                    }
                    .textCase(nil)

                case .inverseRelationship:
                    let candidates = store.incomingReferenceCandidates(for: field.collectionID)
                    Section {
                        if candidates.isEmpty {
                            Text("Add a Document or Documents field targeting this collection first.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        } else {
                            Picker("Relationship", selection: Binding<UUID?>(
                                get: { field.configuration.inverseSourceFieldID },
                                set: { fid in
                                    field.configuration.inverseSourceFieldID = fid
                                    field.configuration.inverseSourceCollectionID = candidates.first(where: { $0.field.id == fid })?.collection.id
                                }
                            )) {
                                Text("Select…").tag(UUID?.none)
                                ForEach(candidates, id: \.field.id) { pair in
                                    Text("\(pair.collection.name) → \(pair.field.name)").tag(UUID?.some(pair.field.id))
                                }
                            }
                        }
                    } header: {
                        CurioMobileSectionHeader("Backlink Source")
                    }
                    .textCase(nil)

                case .image:
                    Section {
                        Toggle("Allow Web Image & Logo Search", isOn: $field.configuration.allowWebImageSearch)
                    } header: {
                        CurioMobileSectionHeader("Web Image Discovery")
                    }
                    .textCase(nil)

                case .group:
                    groupConfigurationSections

                case .formula:
                    let allCollectionFields = store.fields(for: field.collectionID)
                    let expr = field.configuration.formulaExpression ?? ""
                    let trimmedExpr = expr.trimmingCharacters(in: .whitespacesAndNewlines)
                    let validationError = trimmedExpr.isEmpty ? nil : FormulaAndSummaryEngine.validateExpression(
                        expr,
                        collectionFields: allCollectionFields,
                        fieldsByCollection: store.fieldsByCollection
                    )
                    let sampleDoc = store.documents(in: field.collectionID).first

                    Section {
                        ZStack(alignment: .topLeading) {
                            if expr.isEmpty {
                                Text("MONTHLY_COST({Amount}, {Duration})")
                                    .font(.system(.subheadline, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                                    .padding(.top, 8)
                                    .padding(.leading, 4)
                                    .allowsHitTesting(false)
                            }
                            MobileCursorFormulaTextView(
                                text: Binding(
                                    get: { field.configuration.formulaExpression ?? "" },
                                    set: { field.configuration.formulaExpression = $0 }
                                ),
                                selectedRange: $formulaSelectedRange,
                                focusTrigger: $formulaFocusTrigger
                            )
                            .frame(minHeight: 74)
                        }

                        if !trimmedExpr.isEmpty {
                            if let validationError {
                                Label(validationError, systemImage: "exclamationmark.triangle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            } else {
                                HStack {
                                    Label("Valid formula", systemImage: "checkmark.circle.fill")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.green)
                                    Spacer()
                                    if let sampleDoc {
                                        let preview = FormulaAndSummaryEngine.evaluateField(
                                            field,
                                            for: sampleDoc,
                                            in: store.formulaContext
                                        ).formatted(for: field)
                                        if !preview.isEmpty {
                                            Text("Preview: \(preview)")
                                                .font(.system(.caption, design: .monospaced))
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                    }
                                }
                            }
                        }

                        if !formulaVariableTokens.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Insert Field at Cursor")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach(formulaVariableTokens, id: \.self) { token in
                                            Button("{\(token)}") {
                                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                                insertFormulaToken("{\(token)}")
                                            }
                                            .font(.caption.monospaced())
                                            .buttonStyle(.bordered)
                                        }
                                    }
                                }
                                .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 16)
                            }
                            .padding(.vertical, 2)
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Insert Function at Cursor")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Menu {
                                    ForEach(FormulaCategory.allCases) { cat in
                                        Button {
                                            quickFormulaCategory = cat
                                        } label: {
                                            Label(cat.rawValue, systemImage: cat.symbolName)
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Text(quickFormulaCategory.rawValue)
                                        Image(systemName: "chevron.up.chevron.down")
                                    }
                                    .font(.caption.weight(.medium))
                                }
                            }

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(FormulaAndSummaryEngine.functions(in: quickFormulaCategory)) { spec in
                                        Button("\(spec.name)(…)") {
                                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                            insertFormulaToken(
                                                spec.insertSnippet,
                                                cursorOffsetInSnippet: spec.cursorOffsetInSnippet
                                            )
                                        }
                                        .font(.caption.monospaced())
                                        .buttonStyle(.bordered)
                                    }
                                }
                            }
                            .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 16)
                        }
                        .padding(.vertical, 2)

                        NavigationLink {
                            MobileFormulaGuidePage(
                                collectionFields: allCollectionFields,
                                fieldsByCollection: store.fieldsByCollection,
                                currentExpression: field.configuration.formulaExpression ?? "",
                                onInsertSnippet: { spec in
                                    insertFormulaToken(
                                        spec.insertSnippet,
                                        cursorOffsetInSnippet: spec.cursorOffsetInSnippet
                                    )
                                },
                                onUseExample: { example in
                                    applyFullFormulaExample(example)
                                }
                            )
                        } label: {
                            HStack(spacing: 10) {
                                CurioMobileBadgeIcon(systemName: "function", colorHex: "#5856D6", size: 26)
                                Text("Formula Guide & Examples")
                                Spacer()
                                Text("\(FormulaAndSummaryEngine.functionCatalog.count)")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }

                        Picker("Number Format", selection: Binding(
                            get: { field.configuration.formulaFormat ?? "" },
                            set: { field.configuration.formulaFormat = $0.isEmpty ? nil : $0 }
                        )) {
                            Text("Automatic").tag("")
                            Text("Whole Number").tag("integer")
                            Text("Percent").tag("percent")
                        }
                    } header: {
                        CurioMobileSectionHeader("Formula")
                    }
                    .textCase(nil)

                case .summary:
                    let linkFields = siblingFields.filter {
                        $0.kind == .documentReference || $0.kind == .documents || $0.kind == .inverseRelationship
                    }
                    Section {
                        Picker("Relationship", selection: Binding<UUID?>(
                            get: { field.configuration.rollupLinkFieldID ?? linkFields.first?.id },
                            set: { field.configuration.rollupLinkFieldID = $0 }
                        )) {
                            Text("Select…").tag(UUID?.none)
                            ForEach(linkFields) { lf in
                                Text(lf.name).tag(UUID?.some(lf.id))
                            }
                        }

                        Picker("Function", selection: Binding(
                            get: { field.configuration.rollupFunction ?? .count },
                            set: { field.configuration.rollupFunction = $0 }
                        )) {
                            ForEach(SummaryFunction.allCases) { fn in
                                Text(fn.displayName).tag(fn)
                            }
                        }

                        if let lfid = field.configuration.rollupLinkFieldID ?? linkFields.first?.id,
                           let lf = linkFields.first(where: { $0.id == lfid }) {
                            let tFields = store.targetFieldsForRelationshipField(lf)
                            if !tFields.isEmpty {
                                Picker("Target Field", selection: Binding(
                                    get: { field.configuration.rollupTargetFieldName ?? "" },
                                    set: { field.configuration.rollupTargetFieldName = $0.isEmpty ? nil : $0 }
                                )) {
                                    Text("Document Count").tag("")
                                    ForEach(tFields) { tf in
                                        Text(tf.name).tag(tf.name)
                                    }
                                }
                            }
                        }
                    } header: {
                        CurioMobileSectionHeader("Summary Rollup")
                    }
                    .textCase(nil)

                default:
                    EmptyView()
                }

                // Presentation & List Settings (1:1 with Mac `Edit field`)
                Section {
                    Toggle("Show in list", isOn: $field.showInList)

                    if field.showInList {
                        Picker("Style", selection: $field.listStyle) {
                            ForEach(FieldListStyle.allCases) { style in
                                Text(style.displayName).tag(style)
                            }
                        }
                    }

                    Toggle("Add divider", isOn: $field.configuration.addDividerAfter)

                    if col?.groupingMode == .sections {
                        TextField("Section title", text: Binding(
                            get: { field.configuration.sectionTitle ?? "" },
                            set: { field.configuration.sectionTitle = $0.isEmpty ? nil : $0 }
                        ))
                    }

                    Picker("Visibility", selection: Binding(
                        get: { field.configuration.isHiddenInDetail },
                        set: { field.configuration.isHiddenInDetail = $0 }
                    )) {
                        Text("Visible").tag(false)
                        Text("Hidden").tag(true)
                    }
                }

                if !field.isPrimaryTitle && !siblingFields.isEmpty {
                    conditionalVisibilitySection(siblingFields: siblingFields)
                }

                if field.showInList && field.listStyle == .detail {
                    Section {
                        Toggle("Hide if empty", isOn: $field.configuration.hideIfEmptyInList)
                        Toggle("Show caption", isOn: $field.configuration.showCaptionInList)
                        Toggle("Multiple lines", isOn: $field.configuration.multipleLinesInList)
                    } header: {
                        CurioMobileSectionHeader("List")
                    }
                    .textCase(nil)
                }

                if !isNew && canDelete {
                    Section {
                        Button(role: .destructive) {
                            store.deleteField(field.id)
                            dismiss()
                        } label: {
                            Label("Delete Field", systemImage: "trash")
                        }
                    }
                }
            }
            .curioMobileListEdgeBlur()
            .navigationTitle(isNew ? "New field" : "Edit field")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if field.kind.needsFieldsCatalogInfoButton {
                        MobileInfoGuideButton(
                            title: field.kind.displayName,
                            summary: field.kind.tooltipExplanation
                                .replacingOccurrences(of: "Touch ID", with: "Face ID")
                                .replacingOccurrences(of: "macOS Keychain", with: "Keychain")
                                .replacingOccurrences(of: "records", with: "documents")
                                .replacingOccurrences(of: "record", with: "document"),
                            example: field.kind.tooltipExample
                        )
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.saveField(field)
                        if (field.kind == .documentReference || field.kind == .documents) && addInverseRelationship {
                            store.createReciprocalInverseFieldIfNeeded(
                                sourceCollectionID: field.collectionID,
                                sourceField: field
                            )
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                let len = ((field.configuration.formulaExpression ?? "") as NSString).length
                formulaSelectedRange = NSRange(location: len, length: 0)
                let visLen = ((field.configuration.conditionalVisibility?.formulaCondition ?? "") as NSString).length
                visibilityFormulaRange = NSRange(location: visLen, length: 0)
            }
        }
    }

    @ViewBuilder
    private var groupConfigurationSections: some View {
        let activeItemKind = field.configuration.groupItemKind ?? .text

        Section {
            Picker("Item Type", selection: Binding<FieldKind>(
                get: { field.configuration.groupItemKind ?? .text },
                set: { newKind in
                    field.configuration.groupItemKind = newKind
                    if newKind == .currency && field.configuration.currencyCode == nil {
                        field.configuration.currencyCode = "USD"
                    }
                    if newKind == .documentReference && field.configuration.targetCollectionID == nil {
                        field.configuration.targetCollectionID = store.collections.first(where: { $0.id != field.collectionID })?.id ?? field.collectionID
                    }
                }
            )) {
                ForEach(FieldKind.allowedGroupItemKinds) { kind in
                    Label(kind.displayName, systemImage: kind.symbolName).tag(kind)
                }
            }

            TextField("Item Label (e.g. \(field.groupSingularItemLabel))", text: Binding(
                get: { field.configuration.groupItemLabel ?? "" },
                set: { field.configuration.groupItemLabel = $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
            ))

            Picker("Repeat Mode", selection: $field.configuration.groupRepeatMode) {
                ForEach(GroupRepeatMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }

            if field.configuration.groupRepeatMode == .fixedCount {
                Stepper(
                    "Number of Fields: \(field.configuration.groupFixedCount)",
                    value: $field.configuration.groupFixedCount,
                    in: 1...50
                )
            } else {
                LabeledContent("Add Button", value: "+ Add \(field.groupSingularItemLabel)")
            }
        } header: {
            CurioMobileSectionHeader("Group")
        }
        .textCase(nil)

        switch activeItemKind {
        case .currency:
            Section {
                Picker("Currency", selection: Binding(
                    get: { field.configuration.currencyCode ?? "USD" },
                    set: { field.configuration.currencyCode = $0 }
                )) {
                    ForEach(currencyChoices, id: \.self) { code in
                        Text(code).tag(code)
                    }
                }
            } header: {
                CurioMobileSectionHeader("Currency")
            }
            .textCase(nil)

        case .select, .multiSelect:
            Section {
                Picker("List Source", selection: Binding<UUID?>(
                    get: { field.configuration.sharedPicklistID },
                    set: { field.configuration.sharedPicklistID = $0 }
                )) {
                    Text("Custom Options").tag(UUID?.none)
                    ForEach(store.picklists) { list in
                        Text(list.name).tag(UUID?.some(list.id))
                    }
                }

                if field.configuration.sharedPicklistID == nil {
                    ForEach(field.configuration.inlineOptions) { opt in
                        HStack {
                            Circle()
                                .fill(Color(hex: opt.colorHex))
                                .frame(width: 10, height: 10)
                            Text(opt.name)
                            Spacer()
                            Button(role: .destructive) {
                                field.configuration.inlineOptions.removeAll { $0.id == opt.id }
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    HStack {
                        TextField("New option", text: $newOptionText)
                        Button("Add") {
                            let trimmed = newOptionText.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            field.configuration.inlineOptions.append(
                                PicklistOption(name: trimmed, sortOrder: field.configuration.inlineOptions.count)
                            )
                            newOptionText = ""
                        }
                        .disabled(newOptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            } header: {
                CurioMobileSectionHeader("Group Item Options")
            }
            .textCase(nil)

        case .documentReference:
            Section {
                Picker("Target Collection", selection: Binding<UUID?>(
                    get: { field.configuration.targetCollectionID ?? field.collectionID },
                    set: { field.configuration.targetCollectionID = $0 }
                )) {
                    ForEach(store.unlockedCollections) { target in
                        Text(target.name).tag(UUID?.some(target.id))
                    }
                }
            } header: {
                CurioMobileSectionHeader("Target Collection")
            }
            .textCase(nil)

        case .image:
            Section {
                Toggle("Allow Web Image & Logo Search", isOn: $field.configuration.allowWebImageSearch)
            } header: {
                CurioMobileSectionHeader("Web Image Discovery")
            }
            .textCase(nil)

        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func conditionalVisibilitySection(siblingFields: [FieldDefinition]) -> some View {
        let isEnabled = field.configuration.conditionalVisibility?.isEnabled ?? false
        let currentRule = field.configuration.conditionalVisibility ?? ConditionalVisibilityRule()

        Section {
            Toggle("Show Only When Conditions Match", isOn: Binding(
                get: { isEnabled },
                set: { enabled in
                    var next = field.configuration.conditionalVisibility ?? ConditionalVisibilityRule()
                    next.isEnabled = enabled
                    if enabled && next.clauses.isEmpty,
                       let defaultClause = makeDefaultVisibilityClause(from: siblingFields) {
                        next.clauses = [defaultClause]
                    }
                    field.configuration.conditionalVisibility = next
                }
            ))

            if isEnabled {
                Picker("Condition Mode", selection: Binding(
                    get: { currentRule.mode },
                    set: { mode in
                        var next = currentRule
                        next.mode = mode
                        field.configuration.conditionalVisibility = next
                    }
                )) {
                    ForEach(ConditionalVisibilityMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                if currentRule.mode == .rules {
                    if currentRule.clauses.count > 1 {
                        Picker("Match", selection: Binding(
                            get: { currentRule.matchLogic },
                            set: { logic in
                                var next = currentRule
                                next.matchLogic = logic
                                field.configuration.conditionalVisibility = next
                            }
                        )) {
                            ForEach(VisibilityMatchLogic.allCases) { logic in
                                Text(logic.displayName).tag(logic)
                            }
                        }
                    }

                    ForEach(Array(currentRule.clauses.enumerated()), id: \.element.id) { idx, clause in
                        let sourceField = siblingFields.first(where: { $0.id == clause.sourceFieldID }) ?? siblingFields[0]
                        let ops = VisibilityConditionOperator.supportedOperators(for: sourceField.kind)

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Condition #\(idx + 1)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button(role: .destructive) {
                                    var next = currentRule
                                    next.clauses.removeAll { $0.id == clause.id }
                                    field.configuration.conditionalVisibility = next
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .foregroundStyle(.red)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Remove condition #\(idx + 1)")
                            }

                            Picker("Field", selection: Binding<UUID>(
                                get: { sourceField.id },
                                set: { newSourceID in
                                    guard let chosen = siblingFields.first(where: { $0.id == newSourceID }) else { return }
                                    var next = currentRule
                                    guard next.clauses.indices.contains(idx) else { return }
                                    next.clauses[idx].sourceFieldID = chosen.id
                                    let validOps = VisibilityConditionOperator.supportedOperators(for: chosen.kind)
                                    if !validOps.contains(next.clauses[idx].op) {
                                        next.clauses[idx].op = validOps.first ?? .equals
                                    }
                                    if chosen.kind == .select || chosen.kind == .multiSelect {
                                        let opts = store.resolvedOptions(for: chosen)
                                        if !opts.contains(where: { $0.name == next.clauses[idx].comparisonValue }) {
                                            next.clauses[idx].comparisonValue = opts.first?.name ?? ""
                                        }
                                    } else {
                                        next.clauses[idx].comparisonValue = ""
                                    }
                                    field.configuration.conditionalVisibility = next
                                }
                            )) {
                                ForEach(siblingFields) { sib in
                                    Text(sib.name).tag(sib.id)
                                }
                            }

                            Picker("Operator", selection: Binding<VisibilityConditionOperator>(
                                get: { ops.contains(clause.op) ? clause.op : (ops.first ?? .equals) },
                                set: { newOp in
                                    var next = currentRule
                                    guard next.clauses.indices.contains(idx) else { return }
                                    next.clauses[idx].op = newOp
                                    field.configuration.conditionalVisibility = next
                                }
                            )) {
                                ForEach(ops) { op in
                                    Text(op.displayName).tag(op)
                                }
                            }

                            if clause.op.requiresComparisonValue {
                                let isOptionBackedField = sourceField.kind == .select
                                    || sourceField.kind == .multiSelect
                                    || (sourceField.kind == .group && (sourceField.configuration.groupItemKind == .select || sourceField.configuration.groupItemKind == .multiSelect))
                                let sourceOptions = isOptionBackedField ? store.resolvedOptions(for: sourceField) : []

                                if !sourceOptions.isEmpty {
                                    Picker("Option", selection: Binding<String>(
                                        get: {
                                            if sourceOptions.contains(where: { $0.name == clause.comparisonValue }) {
                                                return clause.comparisonValue
                                            }
                                            return sourceOptions.first?.name ?? ""
                                        },
                                        set: { chosenOpt in
                                            var next = currentRule
                                            guard next.clauses.indices.contains(idx) else { return }
                                            next.clauses[idx].comparisonValue = chosenOpt
                                            field.configuration.conditionalVisibility = next
                                        }
                                    )) {
                                        ForEach(sourceOptions) { opt in
                                            Text(opt.name).tag(opt.name)
                                        }
                                    }
                                } else {
                                    let isNumericSource = sourceField.kind == .integer
                                        || sourceField.kind == .decimal
                                        || sourceField.kind == .currency
                                        || sourceField.kind == .rating
                                    TextField("Value", text: Binding<String>(
                                        get: { clause.comparisonValue },
                                        set: { newVal in
                                            var next = currentRule
                                            guard next.clauses.indices.contains(idx) else { return }
                                            next.clauses[idx].comparisonValue = newVal
                                            field.configuration.conditionalVisibility = next
                                        }
                                    ))
                                    .keyboardType(isNumericSource ? .decimalPad : .default)
                                }
                            }
                        }
                        .padding(10)
                        .background(
                            Color(.tertiarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                    }

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        var next = currentRule
                        if let newClause = makeDefaultVisibilityClause(from: siblingFields) {
                            next.clauses.append(newClause)
                        }
                        field.configuration.conditionalVisibility = next
                    } label: {
                        Label("Add Condition", systemImage: "plus.circle.fill")
                            .font(.subheadline.weight(.medium))
                    }
                } else {
                    let allCollectionFields = store.fields(for: field.collectionID)
                    let trimmedCond = currentRule.formulaCondition.trimmingCharacters(in: .whitespacesAndNewlines)
                    let condDiag = trimmedCond.isEmpty ? nil : FormulaAndSummaryEngine.validateExpression(
                        currentRule.formulaCondition,
                        collectionFields: allCollectionFields,
                        fieldsByCollection: store.fieldsByCollection
                    )

                    ZStack(alignment: .topLeading) {
                        if currentRule.formulaCondition.isEmpty {
                            Text("{Amount} > 50 AND {Status} == \"Active\"")
                                .font(.system(.subheadline, design: .monospaced))
                                .foregroundStyle(.tertiary)
                                .padding(.top, 8)
                                .padding(.leading, 4)
                                .allowsHitTesting(false)
                        }
                        MobileCursorFormulaTextView(
                            text: Binding(
                                get: { currentRule.formulaCondition },
                                set: { updated in
                                    var next = currentRule
                                    next.formulaCondition = updated
                                    field.configuration.conditionalVisibility = next
                                }
                            ),
                            selectedRange: $visibilityFormulaRange,
                            focusTrigger: $visibilityFormulaFocusTrigger
                        )
                        .frame(minHeight: 64)
                    }

                    if !trimmedCond.isEmpty {
                        if let condDiag {
                            Label(condDiag, systemImage: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        } else {
                            Label("Valid visibility condition", systemImage: "checkmark.circle.fill")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.green)
                        }
                    }

                    if !formulaVariableTokens.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(formulaVariableTokens, id: \.self) { token in
                                    Button("{\(token)}") {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        insertVisibilityFormulaToken("{\(token)}")
                                    }
                                    .font(.caption.monospaced())
                                    .buttonStyle(.bordered)
                                }
                            }
                        }
                        .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 16)
                    }
                }
            }
        } header: {
            CurioMobileSectionHeader("Conditional Visibility")
        }
        .textCase(nil)
    }
}

// MARK: - 4. Shared `Lists` Manager View (Used by both Collection `⋯ → Lists` and `Settings → Lists`)

public struct MobileListsManagerView: View {
    @Bindable var store: MobileWorkspaceStore
    public var showsDoneButton: Bool = false

    @Environment(\.dismiss) private var dismiss
    @State private var editingList: PicklistDefinition?

    public init(store: MobileWorkspaceStore, showsDoneButton: Bool = false) {
        self.store = store
        self.showsDoneButton = showsDoneButton
    }

    public var body: some View {
        List {
            if store.picklists.isEmpty {
                Section {
                    Text("No shared lists yet.")
                        .foregroundStyle(.secondary)
                }
            } else {
                Section {
                    ForEach(store.picklists) { list in
                        NavigationLink {
                            MobileEditPicklistPage(store: store, picklist: list, isNew: false)
                        } label: {
                            HStack {
                                Text(list.name)
                                Spacer()
                                Text("\(list.options.count)")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                store.deletePicklist(list.id)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            }

            Section {
                Button {
                    editingList = PicklistDefinition(name: "New List", options: [])
                } label: {
                    Label("New List", systemImage: "plus")
                }
            }
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Lists")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MobileInfoGuideButton(
                    title: "Lists",
                    summary: "Create reusable option lists that can be shared across List Item and Set fields in multiple collections."
                )
            }
            if showsDoneButton {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .sheet(item: $editingList) { draft in
            NavigationStack {
                MobileEditPicklistPage(store: store, picklist: draft, isNew: true)
            }
        }
    }
}

private struct MobileEditPicklistPage: View {
    @Bindable var store: MobileWorkspaceStore
    @State var picklist: PicklistDefinition
    let isNew: Bool
    @Environment(\.dismiss) private var dismiss

    @State private var newOptionName: String = ""
    @State private var selectedColorHex: String = "#007AFF"

    private let colorChoices = [
        "#007AFF", "#5856D6", "#AF52DE", "#FF2D55",
        "#FF9500", "#34C759", "#00C7BE", "#8E8E93"
    ]

    var body: some View {
        Form {
            Section {
                TextField("List Name", text: $picklist.name)
            }

            Section {
                ForEach(picklist.options.sorted(by: { $0.sortOrder < $1.sortOrder })) { opt in
                    HStack(spacing: 10) {
                        Circle()
                            .fill(Color(hex: opt.colorHex))
                            .frame(width: 12, height: 12)
                        Text(opt.name)
                        Spacer()
                        Button(role: .destructive) {
                            picklist.options.removeAll { $0.id == opt.id }
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        TextField("Add item", text: $newOptionName)
                        Button("Add") {
                            let trimmed = newOptionName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            picklist.options.append(
                                PicklistOption(
                                    name: trimmed,
                                    colorHex: selectedColorHex,
                                    sortOrder: picklist.options.count
                                )
                            )
                            newOptionName = ""
                        }
                        .disabled(newOptionName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(colorChoices, id: \.self) { hex in
                                Button {
                                    selectedColorHex = hex
                                } label: {
                                    Circle()
                                        .fill(Color(hex: hex))
                                        .frame(width: 24, height: 24)
                                        .overlay(
                                            Circle().strokeBorder(
                                                selectedColorHex == hex ? Color.primary : .clear,
                                                lineWidth: 2
                                            )
                                        )
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Color \(hex)")
                            }
                        }
                    }
                    .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 16)
                }
            } header: {
                CurioMobileSectionHeader("Items")
            }
            .textCase(nil)

            if !isNew {
                Section {
                    Button(role: .destructive) {
                        store.deletePicklist(picklist.id)
                        dismiss()
                    } label: {
                        Label("Delete List", systemImage: "trash")
                    }
                }
            }
        }
        .curioMobileListEdgeBlur()
        .navigationTitle(isNew ? "New List" : picklist.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isNew {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    store.savePicklist(picklist)
                    dismiss()
                }
                .fontWeight(.semibold)
            }
        }
    }
}

// MARK: - 5. Collection `Summary` Configuration Sheet (1:1 Mac Verbiage)

public struct MobileSummaryConfigSheet: View {
    @Bindable var store: MobileWorkspaceStore
    public let collectionID: UUID
    @Environment(\.dismiss) private var dismiss

    @State private var draftCollection: CollectionSchema?
    @State private var newFieldID: UUID?
    @State private var newFunction: SummaryFunction = .sum
    @State private var newCustomLabel: String = ""

    public init(store: MobileWorkspaceStore, collectionID: UUID) {
        self.store = store
        self.collectionID = collectionID
    }

    public var body: some View {
        let fields = store.fields(for: collectionID).filter { $0.kind != .image && $0.kind != .secret }

        return NavigationStack {
            Group {
                if var col = draftCollection {
                    Form {
                        Section {
                            Toggle("Show Summary", isOn: Binding(
                                get: { col.showSummaryRibbon },
                                set: { col.showSummaryRibbon = $0; draftCollection = col }
                            ))
                            Toggle("Include Document Count", isOn: Binding(
                                get: { col.showItemCountInSummary },
                                set: { col.showItemCountInSummary = $0; draftCollection = col }
                            ))
                            Toggle("Pin to Bottom", isOn: Binding(
                                get: { col.summaryPinnedToBottom },
                                set: { col.summaryPinnedToBottom = $0; draftCollection = col }
                            ))
                        }

                        if !col.summaryEntries.isEmpty {
                            Section {
                                ForEach(col.summaryEntries) { entry in
                                    let fName = fields.first(where: { $0.id == entry.fieldID })?.name ?? "Documents"
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(entry.title.isEmpty ? fName : entry.title)
                                                .font(.body)
                                            Text("\(fName) • \(entry.function.displayName)")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Button(role: .destructive) {
                                            col.summaryEntries.removeAll { $0.id == entry.id }
                                            draftCollection = col
                                        } label: {
                                            Image(systemName: "minus.circle")
                                        }
                                        .buttonStyle(.borderless)
                                    }
                                }
                            } header: {
                                CurioMobileSectionHeader("Summary Metrics")
                            }
                            .textCase(nil)
                        }

                        if !fields.isEmpty {
                            Section {
                                Picker("Field", selection: Binding<UUID?>(
                                    get: { newFieldID ?? fields.first?.id },
                                    set: { newFieldID = $0 }
                                )) {
                                    ForEach(fields) { f in
                                        Text(f.name).tag(UUID?.some(f.id))
                                    }
                                }

                                Picker("Function", selection: $newFunction) {
                                    ForEach(SummaryFunction.allCases) { fn in
                                        Text(fn.displayName).tag(fn)
                                    }
                                }

                                TextField("Custom label (optional)", text: $newCustomLabel)

                                Button("Add Metric") {
                                    guard let fid = newFieldID ?? fields.first?.id else { return }
                                    let entry = CollectionSummaryEntry(
                                        title: newCustomLabel.trimmingCharacters(in: .whitespacesAndNewlines),
                                        fieldID: fid,
                                        function: newFunction
                                    )
                                    col.summaryEntries.append(entry)
                                    col.showSummaryRibbon = true
                                    draftCollection = col
                                    newCustomLabel = ""
                                }
                            } header: {
                                CurioMobileSectionHeader("Add Summary Metric")
                            }
                            .textCase(nil)
                        }
                    }
                } else {
                    ContentUnavailableView("Collection Unavailable", systemImage: "folder")
                }
            }
            .curioMobileListEdgeBlur()
            .navigationTitle("Summary")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let col = draftCollection {
                            store.updateCollection(col)
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                draftCollection = store.collections.first(where: { $0.id == collectionID })
                newFieldID = fields.first?.id
            }
        }
    }
}

// MARK: - 6. Collection `Explorer` Sheet (`Table`, `Gallery`, `Board`, `Charts` — 1:1 with Mac)

public struct MobileCollectionExplorerSheet: View {
    @Bindable var store: MobileWorkspaceStore
    public let collectionID: UUID
    @Environment(\.dismiss) private var dismiss

    @State private var layout: ViewLayoutMode
    @State private var searchText: String = ""
    @State private var sortFieldID: UUID?
    @State private var sortAscending: Bool = true
    @State private var boardFieldID: UUID?
    @State private var chartGroupFieldID: UUID?
    @State private var chartMeasureFieldID: UUID?
    @State private var chartMarkKind: Int = 0 // 0 Bar, 1 Line, 2 Donut
    @State private var selectedChartCategory: String?
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @State private var editingDoc: DocumentRecord?
    @State private var showNewDocSheet: Bool = false
    @State private var quickRecipeDoc: DocumentRecord?
    @State private var sharePayload: MobileSharePayload?

    public init(
        store: MobileWorkspaceStore,
        collectionID: UUID,
        initialLayout: ViewLayoutMode = .table
    ) {
        self.store = store
        self.collectionID = collectionID
        self._layout = State(initialValue: initialLayout)
    }

    public var body: some View {
        let col = store.collections.first(where: { $0.id == collectionID })
        let fields = store.fields(for: collectionID)
        let rawDocs = store.documents(in: collectionID)
        let docs: [DocumentRecord] = {
            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            let filtered = q.isEmpty ? rawDocs : rawDocs.filter { d in
                if d.primaryTitle(fields: fields).localizedCaseInsensitiveContains(q) { return true }
                return fields.contains { f in store.displayString(for: f, on: d).localizedCaseInsensitiveContains(q) }
            }
            guard let sid = sortFieldID, let sf = fields.first(where: { $0.id == sid }) else {
                return filtered
            }
            return filtered.sorted { lhs, rhs in
                let cmp = store.compareDocuments(lhs, rhs, by: sf)
                return sortAscending ? (cmp != .orderedDescending) : (cmp == .orderedDescending)
            }
        }()

        return NavigationStack {
            VStack(spacing: 0) {
                Picker("View", selection: $layout) {
                    ForEach(ViewLayoutMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(.systemGroupedBackground))

                if docs.isEmpty {
                    ContentUnavailableView(
                        "No documents",
                        systemImage: col?.iconName ?? "doc",
                        description: Text("Add documents to explore \(layout.displayName.lowercased()).")
                    )
                } else {
                    switch layout {
                    case .table:
                        explorerTableView(docs: docs, fields: fields)
                    case .grid:
                        explorerGalleryView(docs: docs, fields: fields, col: col)
                    case .kanban:
                        explorerBoardView(docs: docs, fields: fields)
                    case .charts:
                        explorerChartsView(docs: docs, fields: fields)
                    }
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(col.map { "\($0.name) — Explorer" } ?? "Explorer")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Filter documents")
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button {
                        showNewDocSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("New document")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .sheet(item: $editingDoc) { doc in
                MobileDocumentEditorSheet(store: store, collectionID: doc.collectionID, existingDocument: doc)
            }
            .sheet(isPresented: $showNewDocSheet) {
                MobileDocumentEditorSheet(store: store, collectionID: collectionID)
            }
            .sheet(item: $quickRecipeDoc) { doc in
                MobileQuickRecipesSheet(store: store, initialCollectionID: doc.collectionID, initialSourceDocumentID: doc.id)
            }
            .sheet(item: $sharePayload) { payload in
                MobileActivityShareSheet(payload: payload)
                    .presentationDetents([.medium, .large])
            }
        }
    }

    private func explorerTableView(docs: [DocumentRecord], fields: [FieldDefinition]) -> some View {
        let cols = fields.filter { $0.kind != .image && $0.kind != .secret }
        return ScrollView([.horizontal, .vertical]) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(cols) { f in
                        Button {
                            if sortFieldID == f.id {
                                sortAscending.toggle()
                            } else {
                                sortFieldID = f.id
                                sortAscending = true
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(f.name)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                if sortFieldID == f.id {
                                    Image(systemName: sortAscending ? "chevron.up" : "chevron.down")
                                        .font(.caption2)
                                        .foregroundStyle(Color.accentColor)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .frame(width: f.isPrimaryTitle ? 190 : 140, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .background(Color(.secondarySystemGroupedBackground))

                Divider()

                ForEach(docs) { doc in
                    NavigationLink {
                        MobileDocumentDetailView(store: store, documentID: doc.id)
                    } label: {
                        HStack(spacing: 0) {
                            ForEach(cols) { f in
                                let val = store.displayString(for: f, on: doc)
                                let isLink: Bool = {
                                    switch f.kind {
                                    case .documentReference, .documents, .inverseRelationship: return true
                                    case .group: return (f.configuration.groupItemKind ?? .text) == .documentReference
                                    default: return false
                                    }
                                }()
                                Text(val.isEmpty ? "—" : val)
                                    .font(f.isPrimaryTitle ? .subheadline.weight(.medium) : .subheadline)
                                    .foregroundStyle(val.isEmpty ? Color.secondary.opacity(0.45) : (isLink ? Color.accentColor : Color.primary))
                                    .lineLimit(1)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 11)
                                    .frame(width: f.isPrimaryTitle ? 190 : 140, alignment: .leading)
                            }
                        }
                        .background(Color(.systemBackground))
                    }
                    .buttonStyle(.plain)
                    Divider()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(14)
        }
        .curioMobileFluidScroll(axes: [.horizontal, .vertical], edgeFadeLength: 24)
    }

    private func explorerGalleryView(docs: [DocumentRecord], fields: [FieldDefinition], col: CollectionSchema?) -> some View {
        return ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 188, maximum: 260), spacing: 14)], spacing: 14) {
                ForEach(docs) { doc in
                    let activeFields = fields.filter { store.isFieldConditionallyVisible($0, on: doc) }
                    let coverField = activeFields.first(where: \.isCoverImage) ?? activeFields.first(where: { $0.kind == .image })
                    let subField = activeFields.first(where: {
                        !$0.isPrimaryTitle
                            && $0.showInList
                            && $0.kind != .image
                            && $0.kind != .secret
                            && !($0.kind == .group && $0.configuration.groupItemKind == .secret)
                    })
                    NavigationLink {
                        MobileDocumentDetailView(store: store, documentID: doc.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            if let cf = coverField,
                               case .media(let ref) = doc.values[cf.id],
                               let img = store.loadUIImage(for: ref, in: collectionID, preferOriginal: false) {
                                Color.clear
                                    .frame(height: 152)
                                    .frame(maxWidth: .infinity)
                                    .overlay {
                                        GeometryReader { proxy in
                                            let w = max(1, proxy.size.width)
                                            let h = max(1, proxy.size.height)
                                            let imgAspect = max(1, img.size.width) / max(1, img.size.height)
                                            let slotAspect = w / h
                                            if abs(imgAspect - slotAspect) / max(slotAspect, 0.01) <= 0.12 {
                                                Image(uiImage: img)
                                                    .resizable()
                                                    .scaledToFill()
                                                    .frame(width: w, height: h)
                                            } else {
                                                ZStack {
                                                    Image(uiImage: img)
                                                        .resizable()
                                                        .scaledToFill()
                                                        .frame(width: w, height: h)
                                                        .blur(radius: 20)
                                                        .opacity(0.28)
                                                        .clipped()
                                                    let scale = min(max(24, w - 16) / max(1, img.size.width), max(24, h - 12) / max(1, img.size.height))
                                                    Image(uiImage: img)
                                                        .resizable()
                                                        .frame(
                                                            width: max(20, img.size.width * scale),
                                                            height: max(20, img.size.height * scale)
                                                        )
                                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                                        .shadow(color: .black.opacity(0.14), radius: 4, x: 0, y: 2)
                                                }
                                                .frame(width: w, height: h)
                                            }
                                        }
                                    }
                                    .clipped()
                            } else {
                                ZStack {
                                    Color(hex: col?.accentHex ?? "#007AFF").opacity(0.14)
                                    Image(systemName: col?.iconName ?? "doc.fill")
                                        .font(.title2)
                                        .foregroundStyle(Color(hex: col?.accentHex ?? "#007AFF"))
                                }
                                .frame(height: 108)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(doc.primaryTitle(fields: fields))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                                if let sf = subField {
                                    let s = store.displayString(for: sf, on: doc)
                                    if !s.isEmpty {
                                        let isLink = sf.kind == .documentReference
                                            || sf.kind == .documents
                                            || sf.kind == .inverseRelationship
                                            || (sf.kind == .group && sf.configuration.groupItemKind == .documentReference)
                                        Text(s)
                                            .font(.caption)
                                            .foregroundStyle(isLink ? Color.accentColor : Color.secondary)
                                            .lineLimit(1)
                                    }
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.bottom, 10)
                        }
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        MobileDocumentContextMenuActions(
                            store: store,
                            document: doc,
                            showsShowInCollection: false,
                            onEditDocument: { editingDoc = $0 },
                            onNewDocument: { _ in showNewDocSheet = true },
                            onQuickRecipes: { quickRecipeDoc = $0 },
                            onShareDocument: { target in
                                sharePayload = MobileSharePayload(items: [store.formattedDocumentSummaryText(for: target)])
                            }
                        )
                    } preview: {
                        MobileDocumentContextPreviewCard(store: store, document: doc)
                    }
                }
            }
            .padding(14)
        }
        .curioMobileFluidScroll(axes: .vertical, edgeFadeLength: 24)
    }

    private func explorerBoardView(docs: [DocumentRecord], fields: [FieldDefinition]) -> some View {
        let boardCandidates = fields.filter { $0.kind == .select || $0.kind == .checkbox }
        let activeBoardField = boardCandidates.first(where: { $0.id == boardFieldID }) ?? boardCandidates.first
        let lanes: [String] = {
            guard let bf = activeBoardField else { return ["All Documents"] }
            if bf.kind == .checkbox { return ["Yes", "No"] }
            let opts = store.resolvedOptions(for: bf).map(\.name)
            return opts.isEmpty ? ["All Documents"] : opts + ["Uncategorized"]
        }()

        return VStack(spacing: 0) {
            if boardCandidates.count > 1 {
                HStack {
                    Text("Group By")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Picker("Group By", selection: Binding(
                        get: { activeBoardField?.id },
                        set: { boardFieldID = $0 }
                    )) {
                        ForEach(boardCandidates) { bf in
                            Text(bf.name).tag(UUID?.some(bf.id))
                        }
                    }
                    .labelsHidden()
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 6)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(lanes, id: \.self) { lane in
                        let laneDocs = docs.filter { d in
                            guard let bf = activeBoardField else { return true }
                            let raw = store.displayString(for: bf, on: d)
                            if lane == "Uncategorized" { return raw.isEmpty }
                            if bf.kind == .checkbox {
                                return lane == "Yes" ? (raw == "Yes" || raw == "✓") : (raw != "Yes" && raw != "✓")
                            }
                            return raw == lane
                        }
                        if lane != "Uncategorized" || !laneDocs.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(lane)
                                        .font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Text("\(laneDocs.count)")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 4)

                                ScrollView {
                                    VStack(spacing: 8) {
                                        ForEach(laneDocs) { doc in
                                            NavigationLink {
                                                MobileDocumentDetailView(store: store, documentID: doc.id)
                                            } label: {
                                                Text(doc.primaryTitle(fields: fields))
                                                    .font(.subheadline.weight(.medium))
                                                    .foregroundStyle(.primary)
                                                    .frame(maxWidth: .infinity, alignment: .leading)
                                                    .padding(12)
                                                    .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                                .curioMobileFluidScroll(axes: .vertical, edgeFadeLength: 18)
                            }
                            .padding(12)
                            .frame(width: 248)
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                    }
                }
                .padding(14)
            }
            .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 24)
        }
    }

    private func explorerChartsView(docs: [DocumentRecord], fields: [FieldDefinition]) -> some View {
        let col = store.collections.first(where: { $0.id == collectionID })
        let accent = col.map { Color(hex: $0.accentHex) } ?? Color.accentColor

        // Prioritize categorical & date fields before raw title text so charts are meaningful on first open
        let categoricalFirst = fields.filter {
            $0.kind == .select || $0.kind == .multiSelect || $0.kind == .rating || $0.kind == .checkbox || $0.kind == .date
        }
        let textFallback = fields.filter { $0.kind == .text }
        let groupCandidates = categoricalFirst + textFallback

        let numericCandidates = fields.filter {
            $0.kind == .currency || $0.kind == .formula || $0.kind == .summary || $0.kind == .decimal || $0.kind == .integer || $0.kind == .rating
        }
        let activeGroup = groupCandidates.first(where: { $0.id == chartGroupFieldID }) ?? groupCandidates.first

        // Default to the collection's primary summary metric or first currency/formula field when user hasn't explicitly chosen yet
        let resolvedMeasure: FieldDefinition? = {
            if let explicitID = chartMeasureFieldID {
                return numericCandidates.first(where: { $0.id == explicitID })
            }
            if let sumFieldID = col?.summaryEntries.compactMap(\.fieldID).first,
               let match = numericCandidates.first(where: { $0.id == sumFieldID }) {
                return match
            }
            return numericCandidates.first
        }()

        let formatVal: (Double) -> String = { val in
            if let mf = resolvedMeasure {
                if let code = mf.configuration.currencyCode, !code.isEmpty {
                    let fmt = NumberFormatter()
                    fmt.numberStyle = .currency
                    fmt.currencyCode = code
                    if let s = fmt.string(from: NSNumber(value: val)) { return s }
                }
                if mf.kind == .currency {
                    let fmt = NumberFormatter()
                    fmt.numberStyle = .currency
                    fmt.currencyCode = "USD"
                    if let s = fmt.string(from: NSNumber(value: val)) { return s }
                }
            }
            return val.truncatingRemainder(dividingBy: 1) == 0
                ? NumberFormatter.localizedString(from: NSNumber(value: Int64(val)), number: .decimal)
                : String(format: "%.2f", val)
        }

        let points: [(label: String, value: Double, formatted: String)] = {
            guard let gf = activeGroup else { return [] }
            var sums: [String: Double] = [:]
            for d in docs {
                let raw = store.displayString(for: gf, on: d)
                let key = raw.isEmpty ? "Uncategorized" : raw
                if let mf = resolvedMeasure {
                    let val = FormulaAndSummaryEngine.evaluateField(mf, for: d, in: store.formulaContext).numericValue ?? 0
                    if val.isFinite {
                        sums[key, default: 0] += val
                    }
                } else {
                    sums[key, default: 0] += 1
                }
            }
            return sums
                .map { ($0.key, $0.value, formatVal($0.value)) }
                .sorted { lhs, rhs in
                    if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
                    return lhs.0.localizedStandardCompare(rhs.0) == .orderedAscending
                }
        }()

        let totalValue = points.reduce(0.0) { $0 + $1.value }
        let totalFormatted = formatVal(totalValue)
        let pluralCap = col?.resolvedItemPluralCapitalized ?? "Documents"
        let singularCap = col?.resolvedItemSingularCapitalized ?? "Document"
        let pluralLower = col?.resolvedItemPlural ?? "documents"
        let countSummaryText = col?.formattedItemCount(docs.count) ?? "\(docs.count) documents"
        let metricLabel = resolvedMeasure?.name ?? pluralCap

        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Easy-to-use Controls Card
                VStack(spacing: 12) {
                    Picker("Chart Style", selection: $chartMarkKind) {
                        Label("Columns", systemImage: "chart.bar.xaxis").tag(0)
                        Label("Trend", systemImage: "chart.xyaxis.line").tag(1)
                        Label("Donut", systemImage: "chart.pie").tag(2)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityLabel("Chart Style")

                    HStack(spacing: 12) {
                        if !groupCandidates.isEmpty {
                            Menu {
                                ForEach(groupCandidates) { gf in
                                    Button {
                                        chartGroupFieldID = gf.id
                                    } label: {
                                        if activeGroup?.id == gf.id {
                                            Label(gf.name, systemImage: "checkmark")
                                        } else {
                                            Text(gf.name)
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Text("Group:")
                                        .foregroundStyle(.secondary)
                                    Text(activeGroup?.name ?? "Field")
                                        .fontWeight(.semibold)
                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(.caption2.weight(.bold))
                                }
                                .font(.subheadline)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color(.tertiarySystemGroupedBackground), in: Capsule())
                            }
                            .accessibilityLabel("Group by \(activeGroup?.name ?? "Field")")
                        }

                        Spacer(minLength: 4)

                        Menu {
                            Button {
                                chartMeasureFieldID = nil
                            } label: {
                                if resolvedMeasure == nil {
                                    Label("\(singularCap) Count", systemImage: "checkmark")
                                } else {
                                    Text("\(singularCap) Count")
                                }
                            }
                            ForEach(numericCandidates) { mf in
                                Button {
                                    chartMeasureFieldID = mf.id
                                } label: {
                                    if resolvedMeasure?.id == mf.id {
                                        Label("Sum of \(mf.name)", systemImage: "checkmark")
                                    } else {
                                        Text("Sum of \(mf.name)")
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text(resolvedMeasure.map { $0.name } ?? pluralCap)
                                    .fontWeight(.semibold)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.caption2.weight(.bold))
                            }
                            .font(.subheadline)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color(.tertiarySystemGroupedBackground), in: Capsule())
                        }
                        .accessibilityLabel("Metric: \(metricLabel)")
                    }
                }
                .padding(14)
                .background(
                    Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                )

                // Clean Semantic Content-Card Chart Stage (Apple HIG Charting Data)
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(metricLabel) by \(activeGroup?.name ?? "Category")")
                                .font(.headline)
                            if let top = points.first {
                                Text("Highest: \(top.label) (\(top.formatted))")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer()
                        Text(totalFormatted)
                            .font(.headline.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(accent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(accent.opacity(0.12), in: Capsule())
                    }

                    if points.isEmpty {
                        Text("Add \(pluralLower) or a category field to visualize charts.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 180)
                    } else if chartMarkKind == 2 {
                        Chart(points, id: \.label) { item in
                            SectorMark(
                                angle: .value(metricLabel, max(0.001, item.value)),
                                innerRadius: .ratio(0.618),
                                angularInset: 2.0
                            )
                            .cornerRadius(5)
                            .foregroundStyle(by: .value("Category", item.label))
                            .accessibilityLabel(item.label)
                            .accessibilityValue("\(metricLabel): \(item.formatted)")
                        }
                        .chartBackground { proxy in
                            GeometryReader { geo in
                                if let plotFrame = proxy.plotFrame {
                                    let rect = geo[plotFrame]
                                    VStack(spacing: 2) {
                                        Text("Total")
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(.secondary)
                                        Text(totalFormatted)
                                            .font(.headline.weight(.bold))
                                            .monospacedDigit()
                                    }
                                    .multilineTextAlignment(.center)
                                    .position(x: rect.midX, y: rect.midY)
                                    .allowsHitTesting(false)
                                    .accessibilityHidden(true)
                                }
                            }
                        }
                        .frame(height: 260)

                        mobileRankedBreakdownRows(points: points, totalValue: totalValue, accent: accent)
                    } else {
                        if let selCat = selectedChartCategory,
                           let selItem = points.first(where: { $0.label == selCat }) {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(accent)
                                    .frame(width: 8, height: 8)
                                Text(selItem.label)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                                Spacer()
                                Text(selItem.formatted)
                                    .font(.subheadline.weight(.bold))
                                    .monospacedDigit()
                                    .foregroundStyle(accent)
                                Button {
                                    selectedChartCategory = nil
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.tertiary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Clear chart selection")
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }

                        MobileResponsiveBarLineChartView(
                            points: points,
                            metricLabel: metricLabel,
                            isLineTrend: chartMarkKind == 1,
                            accent: accent,
                            differentiateWithoutColor: differentiateWithoutColor,
                            selectedCategory: $selectedChartCategory
                        )

                        Divider()
                            .padding(.top, 2)

                        mobileRankedBreakdownRows(points: points, totalValue: totalValue, accent: accent)
                    }
                }
                .padding(18)
                .background(
                    Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                )
                .accessibilityElement(children: .contain)
                .accessibilityLabel("\(metricLabel) chart totaling \(totalFormatted) across \(countSummaryText).")
                .accessibilityChartDescriptor(
                    MobileChartAudioDescriptor(
                        title: "\(metricLabel) by \(activeGroup?.name ?? "Category")",
                        metricLabel: metricLabel,
                        totalFormatted: totalFormatted,
                        isContinuousLine: chartMarkKind == 1,
                        points: points
                    )
                )
            }
            .padding(16)
        }
        .curioMobileFluidScroll(axes: .vertical, edgeFadeLength: 24)
    }

    private func mobileRankedBreakdownRows(
        points: [(label: String, value: Double, formatted: String)],
        totalValue: Double,
        accent: Color
    ) -> some View {
        let maxVal = max(points.first?.value ?? 1, 0.0001)
        return VStack(spacing: 10) {
            ForEach(Array(points.prefix(8).enumerated()), id: \.element.label) { idx, item in
                let pct = totalValue > 0 ? Int((item.value / totalValue * 100).rounded()) : 0
                let ratio = min(1, max(0, item.value / maxVal))
                let isSelected = (selectedChartCategory == item.label)

                Button {
                    selectedChartCategory = (selectedChartCategory == item.label) ? nil : item.label
                } label: {
                    VStack(spacing: 5) {
                        HStack(spacing: 8) {
                            Text("\(idx + 1).")
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(isSelected ? accent : .secondary)
                                .frame(width: 20, alignment: .leading)
                            Text(item.label)
                                .font(.subheadline.weight(isSelected ? .semibold : .medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Spacer()
                            Text("\(pct)%")
                                .font(.caption.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                            Text(item.formatted)
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(isSelected ? accent : .primary)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.primary.opacity(0.06))
                                Capsule()
                                    .fill(accent.opacity(isSelected ? 0.95 : 0.72))
                                    .frame(width: max(4, geo.size.width * ratio))
                            }
                        }
                        .frame(height: 4)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 4)
    }
}

private struct MobileResponsiveBarLineChartView: View {
    let points: [(label: String, value: Double, formatted: String)]
    let metricLabel: String
    let isLineTrend: Bool
    let accent: Color
    let differentiateWithoutColor: Bool
    @Binding var selectedCategory: String?

    @State private var containerWidth: CGFloat = 340

    var body: some View {
        let count = max(1, points.count)
        let yAxisReserve: CGFloat = 48
        let minCategoryStep: CGFloat = 118
        let naturalWidth = CGFloat(count) * minCategoryStep + yAxisReserve
        let plotWidth = max(containerWidth, naturalWidth)
        let actualStep = max(72, (plotWidth - yAxisReserve) / CGFloat(count))
        let labelWidth = min(104, max(54, actualStep - 16))
        let barWidth = min(40, max(22, actualStep * 0.36))
        let needsScroll = naturalWidth > containerWidth + 4
        let maxVal = points.map(\.value).max() ?? 0
        let yUpper = maxVal > 0 ? maxVal * 1.22 : 1.0

        let chartPlot = Chart(points, id: \.label) { item in
            let isSelected = (selectedCategory == item.label)
            let isDimmed = (selectedCategory != nil && !isSelected)

            if isLineTrend {
                AreaMark(
                    x: .value("Category", item.label),
                    y: .value(metricLabel, item.value)
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(
                    LinearGradient(
                        colors: [accent.opacity(0.24), accent.opacity(0.01)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                LineMark(
                    x: .value("Category", item.label),
                    y: .value(metricLabel, item.value)
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(accent)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))

                PointMark(
                    x: .value("Category", item.label),
                    y: .value(metricLabel, item.value)
                )
                .symbolSize(isSelected ? 92 : 50)
                .foregroundStyle(accent)
                .opacity(isDimmed ? 0.42 : 1.0)
                .annotation(
                    position: .top,
                    alignment: .center,
                    spacing: 6,
                    overflowResolution: .init(x: .fit(to: .plot), y: .fit(to: .plot))
                ) {
                    if isSelected || points.count <= 4 || differentiateWithoutColor {
                        Text(item.formatted)
                            .font(.caption2.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? accent : .primary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color(.tertiarySystemBackground), in: Capsule())
                    }
                }
                .accessibilityLabel(item.label)
                .accessibilityValue("\(metricLabel): \(item.formatted)")
            } else {
                BarMark(
                    x: .value("Category", item.label),
                    y: .value(metricLabel, item.value),
                    width: .fixed(barWidth)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [accent.opacity(isDimmed ? 0.32 : 0.96), accent.opacity(isDimmed ? 0.20 : 0.70)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .cornerRadius(7, style: .continuous)
                .annotation(
                    position: .top,
                    alignment: .center,
                    spacing: 6,
                    overflowResolution: .init(x: .fit(to: .plot), y: .fit(to: .plot))
                ) {
                    if isSelected || differentiateWithoutColor {
                        Text(item.formatted)
                            .font(.caption2.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(accent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color(.tertiarySystemBackground), in: Capsule())
                    }
                }
                .accessibilityLabel(item.label)
                .accessibilityValue("\(metricLabel): \(item.formatted)")
            }
        }
        .chartYScale(domain: 0...yUpper)
        .chartXSelection(value: $selectedCategory)
        .onChange(of: selectedCategory) { _, newVal in
            if newVal != nil {
                UISelectionFeedbackGenerator().selectionChanged()
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.75, dash: [3, 4]))
                    .foregroundStyle(Color.primary.opacity(0.10))
                AxisValueLabel()
                    .font(.caption2)
            }
        }
        .chartXAxis {
            AxisMarks(values: points.map(\.label)) { value in
                if let label = value.as(String.self) {
                    let isSelected = (selectedCategory == label)
                    AxisValueLabel {
                        Text(label)
                            .font(.caption2.weight(isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .truncationMode(.tail)
                            .frame(width: labelWidth, alignment: .top)
                            .padding(.top, 5)
                    }
                }
            }
        }
        .frame(width: plotWidth, height: 274)
        .padding(.top, 8)

        Group {
            if needsScroll {
                ScrollView(.horizontal, showsIndicators: false) {
                    chartPlot
                }
                .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 28)
            } else {
                chartPlot
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            if newWidth > 120, abs(newWidth - containerWidth) > 0.5 {
                containerWidth = newWidth
            }
        }
    }
}

private struct MobileChartAudioDescriptor: AXChartDescriptorRepresentable, Sendable {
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


// MARK: - 7. Formulas 2.0 Cursor-Aware Editor & Categorized Explainers Subpage

public struct MobileCursorFormulaTextView: UIViewRepresentable {
    @Binding public var text: String
    @Binding public var selectedRange: NSRange
    @Binding public var focusTrigger: Int

    public init(
        text: Binding<String>,
        selectedRange: Binding<NSRange>,
        focusTrigger: Binding<Int>
    ) {
        self._text = text
        self._selectedRange = selectedRange
        self._focusTrigger = focusTrigger
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    public func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.delegate = context.coordinator
        tv.font = UIFont.monospacedSystemFont(ofSize: 15, weight: .regular)
        tv.textColor = .label
        tv.backgroundColor = .clear
        tv.textContainerInset = UIEdgeInsets(top: 8, left: 0, bottom: 8, right: 0)
        tv.textContainer.lineFragmentPadding = 4
        tv.autocapitalizationType = .none
        tv.autocorrectionType = .no
        tv.smartQuotesType = .no
        tv.smartDashesType = .no
        tv.smartInsertDeleteType = .no
        tv.spellCheckingType = .no
        tv.keyboardType = .asciiCapable
        tv.isScrollEnabled = true
        tv.text = text
        let safeRange = Self.clampedRange(selectedRange, in: text)
        tv.selectedRange = safeRange
        return tv
    }

    public func updateUIView(_ uiView: UITextView, context: Context) {
        context.coordinator.parent = self
        let safeRange = Self.clampedRange(selectedRange, in: text)

        if uiView.text != text {
            context.coordinator.isProgrammaticUpdate = true
            uiView.text = text
            uiView.selectedRange = safeRange
            context.coordinator.isProgrammaticUpdate = false
        } else if uiView.selectedRange != safeRange && context.coordinator.lastFocusTrigger != focusTrigger {
            context.coordinator.isProgrammaticUpdate = true
            uiView.selectedRange = safeRange
            context.coordinator.isProgrammaticUpdate = false
        }

        if context.coordinator.lastFocusTrigger != focusTrigger {
            context.coordinator.lastFocusTrigger = focusTrigger
            if !uiView.isFirstResponder {
                uiView.becomeFirstResponder()
            }
            context.coordinator.isProgrammaticUpdate = true
            uiView.selectedRange = safeRange
            context.coordinator.isProgrammaticUpdate = false
        }
    }

    private static func clampedRange(_ range: NSRange, in string: String) -> NSRange {
        let utf16Len = (string as NSString).length
        let loc = min(max(0, range.location), utf16Len)
        let len = min(max(0, range.length), utf16Len - loc)
        return NSRange(location: loc, length: len)
    }

    public final class Coordinator: NSObject, UITextViewDelegate {
        var parent: MobileCursorFormulaTextView
        var isProgrammaticUpdate = false
        var lastFocusTrigger = 0

        init(_ parent: MobileCursorFormulaTextView) {
            self.parent = parent
        }

        public func textViewDidChange(_ textView: UITextView) {
            guard !isProgrammaticUpdate else { return }
            let updatedText = textView.text ?? ""
            let updatedRange = textView.selectedRange
            parent.text = updatedText
            parent.selectedRange = updatedRange
        }

        public func textViewDidChangeSelection(_ textView: UITextView) {
            guard !isProgrammaticUpdate else { return }
            let updatedRange = textView.selectedRange
            if parent.selectedRange != updatedRange {
                parent.selectedRange = updatedRange
            }
        }
    }
}

public struct MobileFormulaGuidePage: View {
    public let collectionFields: [FieldDefinition]
    public let fieldsByCollection: [UUID: [FieldDefinition]]
    public let currentExpression: String
    public var onInsertSnippet: (FormulaFunctionSpec) -> Void
    public var onUseExample: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText: String = ""
    @State private var selectedCategory: FormulaCategory?

    public init(
        collectionFields: [FieldDefinition],
        fieldsByCollection: [UUID: [FieldDefinition]],
        currentExpression: String,
        onInsertSnippet: @escaping (FormulaFunctionSpec) -> Void,
        onUseExample: @escaping (String) -> Void
    ) {
        self.collectionFields = collectionFields
        self.fieldsByCollection = fieldsByCollection
        self.currentExpression = currentExpression
        self.onInsertSnippet = onInsertSnippet
        self.onUseExample = onUseExample
    }

    private var displayedCategories: [FormulaCategory] {
        if let selectedCategory {
            return [selectedCategory]
        }
        return FormulaCategory.allCases
    }

    public var body: some View {
        let matched = FormulaAndSummaryEngine.searchFunctions(searchText)
        let trimmedCurrent = currentExpression.trimmingCharacters(in: .whitespacesAndNewlines)
        let currentDiag = trimmedCurrent.isEmpty ? nil : FormulaAndSummaryEngine.validateExpression(
            currentExpression,
            collectionFields: collectionFields,
            fieldsByCollection: fieldsByCollection
        )

        List {
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button {
                            selectedCategory = nil
                        } label: {
                            Text("All (\(FormulaAndSummaryEngine.functionCatalog.count))")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(
                                    selectedCategory == nil ? Color.accentColor : Color(.tertiarySystemGroupedBackground),
                                    in: Capsule()
                                )
                                .foregroundStyle(selectedCategory == nil ? .white : .primary)
                        }
                        .buttonStyle(.plain)

                        ForEach(FormulaCategory.allCases) { cat in
                            let isSelected = selectedCategory == cat
                            Button {
                                selectedCategory = isSelected ? nil : cat
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: cat.symbolName)
                                        .font(.caption2)
                                    Text(cat.rawValue)
                                        .font(.caption.weight(.semibold))
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(
                                    isSelected ? Color.accentColor : Color(.tertiarySystemGroupedBackground),
                                    in: Capsule()
                                )
                                .foregroundStyle(isSelected ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 18)

                if !trimmedCurrent.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(currentExpression)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                        if let currentDiag {
                            Label(currentDiag, systemImage: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                        } else {
                            Label("Current syntax is valid", systemImage: "checkmark.circle.fill")
                                .font(.caption2)
                                .foregroundStyle(.green)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            ForEach(displayedCategories) { category in
                let specs = matched.filter { $0.category == category }
                if !specs.isEmpty {
                    Section {
                        ForEach(specs) { spec in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(spec.signature)
                                    .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                                    .foregroundStyle(.primary)

                                Text(spec.summary)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)

                                HStack(spacing: 6) {
                                    Text(spec.example)
                                        .font(.system(.caption, design: .monospaced))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Image(systemName: "arrow.right")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                    Text(spec.exampleOutput)
                                        .font(.system(.caption, design: .monospaced).weight(.semibold))
                                        .foregroundStyle(Color.accentColor)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                                HStack(spacing: 10) {
                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        onInsertSnippet(spec)
                                        dismiss()
                                    } label: {
                                        Label("Insert", systemImage: "plus.circle.fill")
                                            .font(.caption.weight(.semibold))
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)

                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        onUseExample(spec.example)
                                        dismiss()
                                    } label: {
                                        Text("Use Example")
                                            .font(.caption.weight(.medium))
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                                .padding(.top, 2)
                            }
                            .padding(.vertical, 4)
                        }
                    } header: {
                        CurioMobileSectionHeader(category.rawValue)
                    }
                    .textCase(nil)
                }
            }
        }
        .listStyle(.insetGrouped)
        .curioMobileListEdgeBlur()
        .navigationTitle("Formula Guide & Examples")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: "Search functions or examples")
    }
}

// MARK: - 8. Per-Field In-App Web Image & Brand Logo Search Sheet (`WebImageDiscoveryService`)

@MainActor
private enum MobileRemoteThumbnailCache {
    static let shared: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.countLimit = 96
        return cache
    }()
}

private struct MobileSecureRemoteThumbnailView: View {
    let url: URL
    var placeholderURL: URL? = nil
    var fillFrame: Bool = false
    var insetPadding: CGFloat = 12

    @State private var loadedImage: UIImage?
    @State private var placeholderImage: UIImage?
    @State private var didFail: Bool = false

    var body: some View {
        ZStack {
            Color(.tertiarySystemGroupedBackground)
            if let loadedImage {
                if fillFrame {
                    Image(uiImage: loadedImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(uiImage: loadedImage)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .padding(insetPadding)
                }
            } else if let placeholderImage {
                Image(uiImage: placeholderImage)
                    .resizable()
                    .scaledToFit()
                    .blur(radius: 6)
                    .opacity(0.85)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .padding(insetPadding)
            } else if didFail {
                Image(systemName: "photo")
                    .font(.title3)
                    .foregroundStyle(.tertiary)
            } else {
                ProgressView()
                    .controlSize(.small)
            }
        }
        .task(id: placeholderURL) {
            guard loadedImage == nil, let pURL = placeholderURL else { return }
            if let cached = MobileRemoteThumbnailCache.shared.object(forKey: pURL as NSURL) {
                placeholderImage = cached
                return
            }
            var req = URLRequest(url: pURL)
            req.timeoutInterval = 4
            if let (data, http) = try? await NetworkBoundaryGuard.secureFetch(request: req, timeoutInterval: 4),
               (200..<300).contains(http.statusCode),
               let img = UIImage(data: data) {
                MobileRemoteThumbnailCache.shared.setObject(img, forKey: pURL as NSURL)
                if loadedImage == nil {
                    placeholderImage = img
                }
            }
        }
        .task(id: url) {
            if let cached = MobileRemoteThumbnailCache.shared.object(forKey: url as NSURL) {
                loadedImage = cached
                return
            }
            var req = URLRequest(url: url)
            req.timeoutInterval = 8
            req.setValue("Curio/2.8 (https://curiodb.app; Apple Native Collection Database)", forHTTPHeaderField: "User-Agent")
            req.setValue("image/png,image/jpeg,image/webp,image/*;q=0.9", forHTTPHeaderField: "Accept")
            do {
                let (data, http) = try await NetworkBoundaryGuard.secureFetch(request: req, timeoutInterval: 8)
                if (200..<300).contains(http.statusCode), let img = UIImage(data: data) {
                    MobileRemoteThumbnailCache.shared.setObject(img, forKey: url as NSURL)
                    loadedImage = img
                } else {
                    didFail = true
                }
            } catch {
                didFail = true
            }
        }
    }
}

public struct MobileWebImageSearchSheet: View {
    @Bindable var store: MobileWorkspaceStore
    public let collectionID: UUID
    public var onSelectedMedia: (MediaReference) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var query: String
    @State private var selectedScope: WebImageSearchScope?
    @State private var candidates: [WebImageCandidate] = []
    @State private var isSearching: Bool = false
    @State private var ingestingCandidateID: String?
    @State private var errorMessage: String?
    @State private var showScopePromptDialog: Bool = false

    private let columns = [
        GridItem(.adaptive(minimum: 140, maximum: 204), spacing: 12)
    ]

    public init(
        store: MobileWorkspaceStore,
        collectionID: UUID,
        initialQuery: String = "",
        initialScope: WebImageSearchScope? = nil,
        onSelectedMedia: @escaping (MediaReference) -> Void
    ) {
        self.store = store
        self.collectionID = collectionID
        self._query = State(initialValue: initialQuery)
        self._selectedScope = State(initialValue: initialScope)
        self.onSelectedMedia = onSelectedMedia
    }

    private var searchPlaceholder: String {
        selectedScope?.placeholderPrompt ?? "Enter search term, then choose a search source…"
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(.secondary)
                            TextField(searchPlaceholder, text: $query)
                                .textInputAutocapitalization(.words)
                                .autocorrectionDisabled()
                                .submitLabel(.search)
                                .onSubmit { handleSearchTrigger() }
                            if !query.isEmpty {
                                Button {
                                    query = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.tertiary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                        Button("Search") {
                            handleSearchTrigger()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isSearching || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    // Segmented Category Bar: Music · Film · Books · Logos · Apps · Web (no default selected initially)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(WebImageSearchScope.allCases) { scope in
                                let isSelected = selectedScope == scope
                                Button {
                                    chooseScopeAndSearch(scope)
                                } label: {
                                    Label(scope.displayName, systemImage: scope.symbolName)
                                        .font(.caption.weight(isSelected ? .semibold : .medium))
                                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 6.5)
                                        .background(
                                            isSelected ? Color.accentColor : Color(.secondarySystemGroupedBackground),
                                            in: Capsule()
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 16)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color(.systemGroupedBackground))

                Divider()

                if isSearching && candidates.isEmpty {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("Searching \(selectedScope?.displayName ?? "image") catalog…")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorMessage, candidates.isEmpty {
                    ContentUnavailableView {
                        Label("Search Unavailable", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(errorMessage)
                    }
                } else if selectedScope == nil {
                    mobileScopeSelectionPromptView
                } else if let activeScope = selectedScope, candidates.isEmpty {
                    ContentUnavailableView(
                        activeScope.displayName,
                        systemImage: activeScope.symbolName,
                        description: Text("Dedicated vertical search: Music (1:1) · Film (2:3) · Books (2:3) · Logos · Apps · Web.")
                    )
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(candidates) { candidate in
                                let thumbRadius: CGFloat = 12
                                Button {
                                    selectCandidate(candidate)
                                } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        ZStack(alignment: .topTrailing) {
                                            MobileSecureRemoteThumbnailView(
                                                url: candidate.previewURL,
                                                placeholderURL: candidate.placeholderURL,
                                                fillFrame: false,
                                                insetPadding: candidate.isLogo ? 12 : 4
                                            )
                                            .frame(height: 108)
                                            .frame(maxWidth: .infinity)
                                            .clipShape(RoundedRectangle(cornerRadius: thumbRadius, style: .continuous))

                                            if let badge = candidate.badgeLabel, !badge.isEmpty {
                                                Text(badge)
                                                    .font(.system(size: 9.5, weight: .semibold))
                                                    .foregroundStyle(.white)
                                                    .padding(.horizontal, 5.5)
                                                    .padding(.vertical, 2)
                                                    .background(Color.black.opacity(0.62), in: Capsule())
                                                    .padding(5)
                                            }

                                            if ingestingCandidateID == candidate.id {
                                                RoundedRectangle(cornerRadius: thumbRadius, style: .continuous)
                                                    .fill(.ultraThinMaterial)
                                                    .frame(height: 108)
                                                    .overlay(ProgressView())
                                            }
                                        }

                                        Text(candidate.title)
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)

                                        Text(candidate.sourceName)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    .padding(8)
                                    .background(
                                        Color(.secondarySystemGroupedBackground),
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    )
                                }
                                .buttonStyle(.plain)
                                .disabled(ingestingCandidateID != nil)
                            }
                        }
                        .padding(16)
                    }
                    .curioMobileFluidScroll(axes: .vertical, edgeFadeLength: 24)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Find Artwork")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .confirmationDialog(
                "Which search would you like to use?",
                isPresented: $showScopePromptDialog,
                titleVisibility: .visible
            ) {
                ForEach(WebImageSearchScope.allCases) { scope in
                    Button(scope.displayName) {
                        chooseScopeAndSearch(scope)
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
            .onAppear {
                if selectedScope != nil,
                   !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   candidates.isEmpty {
                    performSearch()
                }
            }
            .onChange(of: colorScheme) { _, _ in
                if selectedScope == .logos && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    performSearch()
                }
            }
        }
    }

    private var mobileScopeSelectionPromptView: some View {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

        return ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 6) {
                    Image(systemName: "sparkle.magnifyingglass")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                    Text("Which search would you like to use?")
                        .font(.headline)
                    Text(
                        trimmed.isEmpty
                            ? "Enter a search term above, then choose a search source."
                            : "Select a search source to look up \"\(trimmed)\"."
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                }
                .padding(.top, 20)

                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(WebImageSearchScope.allCases) { scope in
                        Button {
                            chooseScopeAndSearch(scope)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Label(scope.displayName, systemImage: scope.symbolName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text(scope.catalogSummary)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                Color(.secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
    }

    private func chooseScopeAndSearch(_ scope: WebImageSearchScope) {
        selectedScope = scope
        candidates = []
        errorMessage = nil
        if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            performSearch()
        }
    }

    private func handleSearchTrigger() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if selectedScope == nil {
            showScopePromptDialog = true
        } else {
            performSearch()
        }
    }

    private func performSearch() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let activeScope = selectedScope else {
            showScopePromptDialog = true
            return
        }
        isSearching = true
        errorMessage = nil
        Task {
            do {
                let results = try await WebImageDiscoveryService(cipher: store.cipher).searchImages(
                    query: trimmed,
                    scope: activeScope,
                    prefersDarkTheme: colorScheme == .dark
                )
                candidates = results
                if results.isEmpty {
                    errorMessage = "No matching images found in \(activeScope.displayName) for \"\(trimmed)\"."
                }
            } catch {
                errorMessage = error.localizedDescription
                candidates = []
            }
            isSearching = false
        }
    }

    private func selectCandidate(_ candidate: WebImageCandidate) {
        ingestingCandidateID = candidate.id
        let isLocked = store.collections.first(where: { $0.id == collectionID })?.isLocked ?? false
        Task {
            do {
                let key = isLocked ? (try? store.vaultKeyManager.resolveOrCreateActiveKey()) : nil
                let ref = try await WebImageDiscoveryService(cipher: store.cipher).downloadAndIngest(
                    candidate,
                    into: store.mediaVault,
                    encryptionKey: key
                )
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                onSelectedMedia(ref)
                dismiss()
            } catch {
                store.showToast(error.localizedDescription)
                ingestingCandidateID = nil
            }
        }
    }
}

// MARK: - 9. Built-In Zero-iCloud On-Device `Quick Recipes` Sheet (`QuickRecipeEngine`)

public struct MobileQuickRecipesSheet: View {
    @Bindable var store: MobileWorkspaceStore
    public let initialCollectionID: UUID?
    public let initialSourceDocumentID: UUID?

    @Environment(\.dismiss) private var dismiss
    @State private var targetCollectionID: UUID?

    public init(
        store: MobileWorkspaceStore,
        initialCollectionID: UUID? = nil,
        initialSourceDocumentID: UUID? = nil
    ) {
        self.store = store
        self.initialCollectionID = initialCollectionID
        self.initialSourceDocumentID = initialSourceDocumentID
        self._targetCollectionID = State(initialValue: initialCollectionID)
    }

    private var resolvedCollection: CollectionSchema? {
        let unlocked = store.unlockedCollections
        if let id = targetCollectionID, let hit = unlocked.first(where: { $0.id == id }) {
            return hit
        }
        if let initID = initialCollectionID, let hit = unlocked.first(where: { $0.id == initID }) {
            return hit
        }
        if let active = store.activeCollection, store.isCollectionAccessible(active) {
            return active
        }
        return unlocked.first
    }

    public var body: some View {
        let unlocked = store.unlockedCollections
        let activeCol = resolvedCollection

        NavigationStack {
            List {
                if !unlocked.isEmpty {
                    Section {
                        Picker("Target Collection", selection: Binding<UUID?>(
                            get: { activeCol?.id },
                            set: { targetCollectionID = $0 }
                        )) {
                            ForEach(unlocked) { col in
                                Text(col.name).tag(UUID?.some(col.id))
                            }
                        }
                    }
                }

                if let col = activeCol {
                    Section {
                        NavigationLink {
                            MobileSubscriptionQuickRecipePage(store: store, collection: col) {
                                dismiss()
                            }
                        } label: {
                            recipeRow(
                                symbol: "creditcard.and.123",
                                hex: "#007AFF",
                                title: "Subscription & Service Quick-Add",
                                subtitle: "Parse \"Netflix $15.49/mo\" into Service, Amount & Cycle"
                            )
                        }

                        NavigationLink {
                            MobileURLBookmarkQuickRecipePage(store: store, collection: col) {
                                dismiss()
                            }
                        } label: {
                            recipeRow(
                                symbol: "safari",
                                hex: "#34C759",
                                title: "Webpage / URL Capture",
                                subtitle: "Extract clean title, domain & URL from any link"
                            )
                        }

                        NavigationLink {
                            MobileClipboardQuickRecipePage(store: store, collection: col) {
                                dismiss()
                            }
                        } label: {
                            recipeRow(
                                symbol: "doc.on.clipboard",
                                hex: "#00C7BE",
                                title: "Paste Key-Value / Spreadsheet Rows",
                                subtitle: "Turn Key: Value lines, JSON, or TSV rows into documents"
                            )
                        }

                        NavigationLink {
                            MobileCleanTemplateQuickRecipePage(
                                store: store,
                                collection: col,
                                initialSourceDocumentID: initialSourceDocumentID
                            ) {
                                dismiss()
                            }
                        } label: {
                            recipeRow(
                                symbol: "doc.on.doc",
                                hex: "#5856D6",
                                title: "Duplicate as Clean Template",
                                subtitle: "Clone structure while scrubbing secrets, codes & dates"
                            )
                        }
                    } header: {
                        CurioMobileSectionHeader("On-Device Quick Recipes")
                    }
                    .textCase(nil)
                } else {
                    ContentUnavailableView(
                        "No Unlocked Collections",
                        systemImage: "lock.fill",
                        description: Text("Unlock or create a collection first to run Quick Recipes.")
                    )
                }
            }
            .listStyle(.insetGrouped)
            .curioMobileListEdgeBlur()
            .navigationTitle("Quick Recipes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    MobileInfoGuideButton(
                        title: "Quick Recipes",
                        summary: "Quick Recipes run 100% locally inside Curio with zero iCloud sync or external automation setup.",
                        steps: [
                            ("Subscription Quick-Add", "Type natural shorthand like 'Apple Developer $99 yearly' to populate Service, Amount, Billing Cycle, and Start Date."),
                            ("Webpage / URL Capture", "Paste any URL or Markdown link to populate Title, Website URL, and Domain."),
                            ("Paste Key-Value / Rows", "Paste Key: Value lines, JSON objects, or copied spreadsheet cells directly into structured fields."),
                            ("Clean Template Copy", "Clones a document's categories and shared values while scrubbing encrypted passwords, serials/ISBNs, and resetting dates.")
                        ]
                    )
                }
            }
        }
    }

    private func recipeRow(symbol: String, hex: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            CurioMobileBadgeIcon(systemName: symbol, colorHex: hex, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct MobileSubscriptionQuickRecipePage: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    var onCompleted: () -> Void

    @State private var input: String = ""

    var body: some View {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed = QuickRecipeEngine.parseSubscriptionQuickAdd(trimmed)

        Form {
            Section {
                TextField("Netflix $15.49/mo or Raycast $96 yearly", text: $input)
                    .textInputAutocapitalization(.words)

                Button {
                    if let clip = UIPasteboard.general.string {
                        input = clip
                    }
                } label: {
                    Label("Paste from Clipboard", systemImage: "doc.on.clipboard")
                }
            } header: {
                CurioMobileSectionHeader("Shorthand Input")
            }
            .textCase(nil)

            if !trimmed.isEmpty {
                Section {
                    LabeledContent("Service", value: parsed.serviceName)
                    LabeledContent("Amount", value: parsed.amount.map { String(format: "%.2f %@", $0, parsed.currencyCode) } ?? "—")
                    LabeledContent("Cycle", value: parsed.billingCycle)
                    LabeledContent("Start Date", value: parsed.startDate.formatted(date: .abbreviated, time: .omitted))
                } header: {
                    CurioMobileSectionHeader("Parsed Preview")
                }
                .textCase(nil)
            }

            Section {
                Button {
                    if let created = store.runSubscriptionQuickAddRecipe(trimmed, in: collection.id) {
                        store.openDocumentInUI(created.id)
                        onCompleted()
                    }
                } label: {
                    Text("Add to \(collection.name)")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
                .disabled(trimmed.isEmpty)
            }
        }
        .curioMobileListEdgeBlur()
        .navigationTitle("Subscription Quick-Add")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct MobileURLBookmarkQuickRecipePage: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    var onCompleted: () -> Void

    @State private var input: String = ""

    var body: some View {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed = QuickRecipeEngine.parseURLBookmark(trimmed)

        Form {
            Section {
                TextField("https://curiodb.app/docs — Curio Guide", text: $input)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                Button {
                    if let url = UIPasteboard.general.url {
                        input = url.absoluteString
                    } else if let clip = UIPasteboard.general.string {
                        input = clip
                    }
                } label: {
                    Label("Paste Link from Clipboard", systemImage: "doc.on.clipboard")
                }
            } header: {
                CurioMobileSectionHeader("Webpage or Markdown Link")
            }
            .textCase(nil)

            if let parsed {
                Section {
                    LabeledContent("Title", value: parsed.suggestedTitle)
                    LabeledContent("Domain", value: parsed.hostDomain)
                    LabeledContent("URL", value: parsed.urlString)
                } header: {
                    CurioMobileSectionHeader("Parsed Preview")
                }
                .textCase(nil)
            }

            Section {
                Button {
                    if let created = store.runURLBookmarkRecipe(trimmed, in: collection.id) {
                        store.openDocumentInUI(created.id)
                        onCompleted()
                    }
                } label: {
                    Text("Save Bookmark in \(collection.name)")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
                .disabled(parsed == nil)
            }
        }
        .curioMobileListEdgeBlur()
        .navigationTitle("Webpage / URL Capture")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct MobileClipboardQuickRecipePage: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    var onCompleted: () -> Void

    @State private var input: String = ""

    var body: some View {
        let cFields = store.fields(for: collection.id)
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let batch = QuickRecipeEngine.parseKeyValueOrDelimitedClipboard(trimmed, targetFields: cFields)
        let previewDocs = batch.buildDocuments(in: collection.id, fields: cFields, context: store.formulaContext)

        Form {
            Section {
                ZStack(alignment: .topLeading) {
                    if input.isEmpty {
                        Text("Title: Dune\nAuthor: Frank Herbert\nRating: 5")
                            .font(.system(.footnote, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .padding(.top, 8)
                            .padding(.leading, 4)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $input)
                        .font(.system(.footnote, design: .monospaced))
                        .frame(minHeight: 120)
                }

                Button {
                    if let clip = UIPasteboard.general.string {
                        input = clip
                    }
                } label: {
                    Label("Paste from Clipboard", systemImage: "doc.on.clipboard")
                }
            } header: {
                CurioMobileSectionHeader("Key-Value Lines, JSON, or TSV Rows")
            }
            .textCase(nil)

            if !trimmed.isEmpty {
                let modeLabel: String = {
                    switch batch.mode {
                    case .keyValueRecord: return "Key-Value Document"
                    case .tabularRows: return "Spreadsheet Rows"
                    case .plainLines: return "Title List"
                    }
                }()
                Section {
                    LabeledContent("Detected Format", value: modeLabel)
                    LabeledContent("Documents Ready", value: "\(previewDocs.count)")
                } header: {
                    CurioMobileSectionHeader("Import Summary")
                }
                .textCase(nil)
            }

            Section {
                Button {
                    let created = store.runStructuredClipboardRecipe(trimmed, into: collection.id)
                    if let first = created.first {
                        store.openDocumentInUI(first.id)
                        onCompleted()
                    }
                } label: {
                    Text("Import into \(collection.name)")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
                .disabled(previewDocs.isEmpty)
            }
        }
        .curioMobileListEdgeBlur()
        .navigationTitle("Paste Key-Value / Rows")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct MobileCleanTemplateQuickRecipePage: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    let initialSourceDocumentID: UUID?
    var onCompleted: () -> Void

    @State private var selectedDocID: UUID?
    @State private var clearPrimaryTitle: Bool = false
    @State private var resetDatesToToday: Bool = true

    var body: some View {
        let docs = store.documents(in: collection.id)
        let cFields = store.fields(for: collection.id)
        let resolvedDocID = selectedDocID ?? initialSourceDocumentID ?? docs.first?.id

        Form {
            if docs.isEmpty {
                Section {
                    Text("Add at least one document to \(collection.name) first.")
                        .foregroundStyle(.secondary)
                }
            } else {
                Section {
                    Picker("Source Document", selection: Binding<UUID?>(
                        get: { resolvedDocID },
                        set: { selectedDocID = $0 }
                    )) {
                        ForEach(docs) { doc in
                            Text(doc.primaryTitle(fields: cFields)).tag(UUID?.some(doc.id))
                        }
                    }

                    Toggle("Clear Primary Title", isOn: $clearPrimaryTitle)
                    Toggle("Reset Dates to Today", isOn: $resetDatesToToday)
                } header: {
                    CurioMobileSectionHeader("Template Options")
                }
                .textCase(nil)

                Section {
                    Button {
                        guard let sourceID = resolvedDocID else { return }
                        if let cloned = store.runCloneCleanTemplateRecipe(
                            sourceDocumentID: sourceID,
                            clearPrimaryTitle: clearPrimaryTitle,
                            resetDatesToToday: resetDatesToToday
                        ) {
                            store.openDocumentInUI(cloned.id)
                            onCompleted()
                        }
                    } label: {
                        Text("Create Clean Template Copy")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .curioMobileListEdgeBlur()
        .navigationTitle("Duplicate as Clean Template")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            selectedDocID = initialSourceDocumentID ?? docs.first?.id
        }
    }
}

// MARK: - Craft-Style Syntax-Highlighted Code Block Card & Editor (iOS / iPadOS)

public struct MobileCodeBlockCardView: View {
    public let rawValue: String
    public let configuredLanguage: String?
    public let showLineNumbers: Bool

    @Environment(\.colorScheme) private var colorScheme
    @State private var didCopy: Bool = false

    public init(rawValue: String, configuredLanguage: String? = nil, showLineNumbers: Bool = true) {
        self.rawValue = rawValue
        self.configuredLanguage = configuredLanguage
        self.showLineNumbers = showLineNumbers
    }

    public var body: some View {
        let parsed = CodeBlockParsedContent.parse(raw: rawValue, configuredLanguage: configuredLanguage)
        let lines = parsed.lines
        let lang = parsed.resolvedLanguage
        let langColor = Color(hex: lang.accentHex)
        let cardSurface = colorScheme == .dark
            ? Color(red: 0.10, green: 0.11, blue: 0.135)
            : Color(red: 0.958, green: 0.964, blue: 0.976)

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "curlybraces")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(langColor)
                    Text(lang.badgeLabel)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.primary.opacity(0.9))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(langColor.opacity(colorScheme == .dark ? 0.20 : 0.12), in: Capsule())

                Text("\(lines.count) \(lines.count == 1 ? "line" : "lines")")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                Spacer(minLength: 8)

                Button {
                    UIPasteboard.general.string = parsed.code
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    didCopy = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                        didCopy = false
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: didCopy ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(didCopy ? "Copied" : "Copy")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(didCopy ? Color(hex: "#10B981") : .secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.06), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7.5)
            .background(Color.primary.opacity(colorScheme == .dark ? 0.035 : 0.025))

            Divider().opacity(0.55)

            HStack(alignment: .top, spacing: 0) {
                if showLineNumbers {
                    VStack(alignment: .trailing, spacing: 3) {
                        ForEach(Array(lines.indices), id: \.self) { idx in
                            Text("\(idx + 1)")
                                .font(.system(size: 12, weight: .regular, design: .monospaced))
                                .foregroundStyle(.tertiary)
                                .frame(height: 18, alignment: .trailing)
                        }
                    }
                    .padding(.leading, 10)
                    .padding(.trailing, 8)
                    .padding(.vertical, 10)
                    .background(Color.primary.opacity(colorScheme == .dark ? 0.025 : 0.018))

                    Rectangle()
                        .fill(Color.primary.opacity(0.06))
                        .frame(width: 1)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                            Text(highlightedAttributedLine(line, language: lang))
                                .font(.system(size: 12.5, weight: .regular, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(height: 18, alignment: .leading)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .background(cardSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.15 : 0.085), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func highlightedAttributedLine(_ line: String, language: CodeBlockLanguage) -> AttributedString {
        guard !line.isEmpty else { return AttributedString(" ") }
        let spans = CodeBlockSyntaxTokenizer.tokenizeLine(line, language: language)
        var result = AttributedString()
        for span in spans {
            var part = AttributedString(span.text)
            switch span.kind {
            case .plain:
                part.foregroundColor = colorScheme == .dark
                    ? Color(red: 0.90, green: 0.92, blue: 0.96)
                    : Color(red: 0.13, green: 0.16, blue: 0.22)
            case .keyword:
                part.foregroundColor = colorScheme == .dark
                    ? Color(red: 0.96, green: 0.45, blue: 0.71)
                    : Color(red: 0.69, green: 0.14, blue: 0.52)
            case .string:
                part.foregroundColor = colorScheme == .dark
                    ? Color(red: 0.43, green: 0.88, blue: 0.62)
                    : Color(red: 0.07, green: 0.48, blue: 0.31)
            case .comment:
                part.foregroundColor = colorScheme == .dark
                    ? Color(red: 0.52, green: 0.57, blue: 0.65)
                    : Color(red: 0.42, green: 0.47, blue: 0.55)
            case .number:
                part.foregroundColor = colorScheme == .dark
                    ? Color(red: 0.45, green: 0.75, blue: 0.99)
                    : Color(red: 0.02, green: 0.39, blue: 0.78)
            case .typeOrDecorator:
                part.foregroundColor = colorScheme == .dark
                    ? Color(red: 0.55, green: 0.85, blue: 0.95)
                    : Color(red: 0.27, green: 0.22, blue: 0.76)
            }
            result.append(part)
        }
        return result
    }
}

struct MobileCodeBlockEditorCard: View {
    let title: String
    let configuredLanguage: String?
    let showLineNumbers: Bool
    @Binding var rawText: String

    @Environment(\.colorScheme) private var colorScheme
    @State private var isPreviewingHighlight: Bool = false

    var body: some View {
        let parsed = CodeBlockParsedContent.parse(raw: rawText, configuredLanguage: configuredLanguage)
        let activeOverride = parsed.explicitFenceLanguage
        let displayLang = parsed.resolvedLanguage
        let langColor = Color(hex: displayLang.accentHex)
        let lines = parsed.lines
        let charCount = parsed.code.count
        let cardSurface = colorScheme == .dark
            ? Color(red: 0.10, green: 0.11, blue: 0.135)
            : Color(red: 0.958, green: 0.964, blue: 0.976)

        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: "curlybraces")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Menu {
                        Button {
                            rawText = CodeBlockParsedContent.encode(code: parsed.code, overrideLanguage: nil)
                        } label: {
                            Label("Auto-Detect", systemImage: activeOverride == nil ? "checkmark" : "")
                        }
                        Divider()
                        ForEach(CodeBlockLanguage.allCases.filter { $0 != .auto }) { lang in
                            Button {
                                rawText = CodeBlockParsedContent.encode(code: parsed.code, overrideLanguage: lang)
                            } label: {
                                if activeOverride == lang {
                                    Label(lang.displayName, systemImage: "checkmark")
                                } else {
                                    Text(lang.displayName)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "curlybraces")
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(langColor)
                            Text(displayLang.displayName)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.primary)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(langColor.opacity(colorScheme == .dark ? 0.20 : 0.12), in: Capsule())
                    }

                    Spacer(minLength: 6)

                    Button {
                        isPreviewingHighlight.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isPreviewingHighlight ? "pencil" : "sparkles")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(isPreviewingHighlight ? "Edit" : "Highlight")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(isPreviewingHighlight ? Color.accentColor : .secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        if let clip = UIPasteboard.general.string, !clip.isEmpty {
                            rawText = CodeBlockParsedContent.encode(code: clip, overrideLanguage: activeOverride)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "doc.on.clipboard")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text("Paste")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(Color.primary.opacity(colorScheme == .dark ? 0.035 : 0.025))

                Divider().opacity(0.55)

                if isPreviewingHighlight && !parsed.code.isEmpty {
                    MobileCodeBlockCardView(
                        rawValue: rawText,
                        configuredLanguage: configuredLanguage,
                        showLineNumbers: showLineNumbers
                    )
                    .padding(8)
                } else {
                    HStack(alignment: .top, spacing: 0) {
                        if showLineNumbers {
                            VStack(alignment: .trailing, spacing: 3) {
                                ForEach(1...max(1, lines.count), id: \.self) { num in
                                    Text("\(num)")
                                        .font(.system(size: 12, weight: .regular, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                        .frame(height: 18, alignment: .trailing)
                                }
                            }
                            .padding(.leading, 10)
                            .padding(.trailing, 8)
                            .padding(.vertical, 10)
                            .background(Color.primary.opacity(colorScheme == .dark ? 0.025 : 0.018))

                            Rectangle()
                                .fill(Color.primary.opacity(0.06))
                                .frame(width: 1)
                        }

                        TextField(
                            "// Enter code, cURL command, SQL query, or tokens…",
                            text: Binding(
                                get: { parsed.code },
                                set: { updatedBody in
                                    rawText = CodeBlockParsedContent.encode(code: updatedBody, overrideLanguage: activeOverride)
                                }
                            ),
                            axis: .vertical
                        )
                        .lineLimit(5...16)
                        .font(.system(size: 13, weight: .regular, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                Divider().opacity(0.45)

                HStack {
                    Text("SF Mono · \(lines.count) \(lines.count == 1 ? "line" : "lines")")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.tertiary)
                    Spacer()
                    Text("\(charCount) chars")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(Color.primary.opacity(colorScheme == .dark ? 0.02 : 0.015))
            }
            .background(cardSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.15 : 0.09), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}
