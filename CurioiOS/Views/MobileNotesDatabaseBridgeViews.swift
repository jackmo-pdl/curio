import CurioCore
import SwiftUI
import UIKit

// MARK: - 1. iPhone & iPad Document Link vs. Live Preview Card Picker Sheet

public enum MobileNoteDocumentInsertMode: String, CaseIterable, Identifiable, Sendable {
    case inlineLink
    case previewCard

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .inlineLink: return "Text Link"
        case .previewCard: return "Preview Card"
        }
    }
}

struct MobileNoteDocumentLinkPickerSheet: View {
    @Bindable var store: MobileWorkspaceStore
    let note: DocumentRecord
    @Binding var insertMode: MobileNoteDocumentInsertMode
    @Binding var isPresented: Bool
    let onSendAction: (MobileNoteEditorAction) -> Void

    @State private var searchQuery: String = ""
    @State private var selectedFilterCollectionID: UUID?

    var body: some View {
        let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        let unlockedCollections = store.collections.filter {
            $0.containerKind == .collection
                && store.coreStore.isCollectionUnlocked($0)
                && !(isOffline && $0.containerKind == .webClips)
        }
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let items: [(doc: DocumentRecord, col: CollectionSchema, title: String)] = store.orderedDocumentIDs.compactMap { id in
            guard let d = store.documentsByID[id],
                  d.id != note.id,
                  let c = unlockedCollections.first(where: { $0.id == d.collectionID }) else {
                return nil
            }
            if let filterID = selectedFilterCollectionID, c.id != filterID {
                return nil
            }
            let colFields = store.fields(for: c.id)
            let t = d.primaryTitle(fields: colFields)
            guard q.isEmpty
                || t.lowercased().contains(q)
                || c.name.lowercased().contains(q)
                || d.shortID.lowercased().contains(q) else {
                return nil
            }
            return (d, c, t)
        }

        let activeFilterCol = selectedFilterCollectionID.flatMap { fid in
            unlockedCollections.first(where: { $0.id == fid })
        }

        return NavigationStack {
            List {
                Section {
                    Picker("Insert As", selection: $insertMode) {
                        ForEach(MobileNoteDocumentInsertMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                }

                if items.isEmpty {
                    Section {
                        ContentUnavailableView(
                            "No Matching Items",
                            systemImage: "magnifyingglass",
                            description: Text("Try a different search query or collection filter.")
                        )
                    }
                } else {
                    ForEach(unlockedCollections) { col in
                        let colItems = items.filter { $0.col.id == col.id }
                        if !colItems.isEmpty {
                            Section {
                                ForEach(colItems, id: \.doc.id) { item in
                                    Button {
                                        insertSelectedDocument(item.doc)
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
            }
            .listStyle(.insetGrouped)
            .curioMobileListEdgeBlur()
            .scrollDismissesKeyboard(.interactively)
            .curioDismissKeyboardOnTapOutside()
            .searchable(
                text: $searchQuery,
                prompt: activeFilterCol.map { "Search in \($0.name)…" } ?? "Search documents…"
            )
            .navigationTitle(insertMode == .previewCard ? "Document Card" : "Link Document")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { isPresented = false }
                }
                if !unlockedCollections.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button {
                                selectedFilterCollectionID = nil
                            } label: {
                                Label(
                                    "All Collections",
                                    systemImage: selectedFilterCollectionID == nil ? "checkmark" : "square.stack.3d.up"
                                )
                            }
                            Divider()
                            ForEach(unlockedCollections) { col in
                                Button {
                                    selectedFilterCollectionID = col.id
                                } label: {
                                    Label(
                                        col.name,
                                        systemImage: selectedFilterCollectionID == col.id ? "checkmark" : col.iconName
                                    )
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

    private func insertSelectedDocument(_ targetDoc: DocumentRecord) {
        let latestNote = store.documentsByID[note.id] ?? note
        switch insertMode {
        case .inlineLink:
            let spec = store.coreStore.makeInlineDocumentLinkSpec(
                for: targetDoc,
                inNoteContainerID: latestNote.collectionID
            )
            onSendAction(
                .insertInlineLink(
                    displayTitle: spec.displayTitle,
                    target: spec.target
                )
            )
        case .previewCard:
            let cardRef = store.coreStore.makeDocumentCardRef(
                for: targetDoc,
                inNoteContainerID: latestNote.collectionID
            )
            onSendAction(.insertBlock(.documentCard(cardRef)))
        }
        isPresented = false
    }
}

// MARK: - 2. iPhone & iPad Live Inline Document Preview Card View (`[[card:...]]`)

struct MobileNoteDocumentPreviewCardView: View {
    @Bindable var store: MobileWorkspaceStore
    let cardRef: CurioNoteDocumentCardRef
    let onOpenDocument: (UUID) -> Void
    let onOpenCollection: (UUID) -> Void
    let onConvertToInlineLink: () -> Void
    let onRemoveCard: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var thumbSize: CGFloat = 52
    @ScaledMetric(relativeTo: .body) private var badgeSize: CGFloat = 42

    var body: some View {
        let state = store.coreStore.resolveNoteDocumentCardPreview(cardRef, maxFieldCount: 3)

        Group {
            switch state {
            case .resolved(
                let documentID,
                let collectionID,
                _,
                let title,
                let collectionName,
                let collectionIconName,
                let accentHex,
                let isFavorite,
                let thumbnailMedia,
                let fieldPreviews,
                _
            ):
                resolvedCardContent(
                    documentID: documentID,
                    collectionID: collectionID,
                    title: title,
                    collectionName: collectionName,
                    collectionIconName: collectionIconName,
                    accentHex: accentHex,
                    isFavorite: isFavorite,
                    thumbnailMedia: thumbnailMedia,
                    fieldPreviews: fieldPreviews
                )

            case .lockedVault(let collectionID, let collectionName, let shortID):
                lockedCardContent(
                    collectionID: collectionID,
                    collectionName: collectionName,
                    shortID: shortID
                )

            case .offlineHiddenWebClip(let title):
                unavailableCardContent(
                    icon: "wifi.slash",
                    title: title,
                    subtitle: "Web Clips are hidden while Offline Mode is enabled"
                )

            case .missing(let fallbackTitle, _):
                unavailableCardContent(
                    icon: "questionmark.folder",
                    title: fallbackTitle,
                    subtitle: "Referenced item is no longer in this vault"
                )
            }
        }
        .padding(.vertical, 3)
    }

    private func resolvedCardContent(
        documentID: UUID,
        collectionID: UUID,
        title: String,
        collectionName: String,
        collectionIconName: String,
        accentHex: String,
        isFavorite: Bool,
        thumbnailMedia: MediaReference?,
        fieldPreviews: [CurioNoteDocumentCardFieldPreview]
    ) -> some View {
        let accentColor = Color.curioAccessibleForeground(hex: accentHex, colorScheme: colorScheme)
        let rawAccent = Color(hex: accentHex)
        let clampedThumb = min(thumbSize, 76)
        let clampedBadge = min(badgeSize, 58)

        return HStack(alignment: .center, spacing: 12) {
            Button {
                CurioSymbolMicroMotion.fireLightImpact()
                onOpenDocument(documentID)
            } label: {
                HStack(alignment: .center, spacing: 12) {
                    if let thumbnailMedia {
                        MobileVaultThumbnailView(
                            store: store,
                            mediaRef: thumbnailMedia,
                            collectionID: collectionID,
                            preferOriginal: false,
                            maxPixelDimension: 220
                        ) { uiImage in
                            Image(uiImage: uiImage)
                                .resizable()
                                .scaledToFill()
                                .frame(width: clampedThumb, height: clampedThumb)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        } placeholder: {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(rawAccent.opacity(colorScheme == .dark ? 0.20 : 0.12))
                                Image(systemName: collectionIconName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(accentColor)
                            }
                            .frame(width: clampedThumb, height: clampedThumb)
                        }
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                        )
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(rawAccent.opacity(colorScheme == .dark ? 0.22 : 0.13))
                                .frame(width: clampedBadge, height: clampedBadge)
                            Image(systemName: collectionIconName)
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(accentColor)
                        }
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        if dynamicTypeSize.isAccessibilitySize {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                                collectionBadgeView(
                                    collectionName: collectionName,
                                    collectionIconName: collectionIconName,
                                    accentColor: accentColor,
                                    rawAccent: rawAccent
                                )
                            }
                        } else {
                            HStack(alignment: .center, spacing: 6) {
                                Text(title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                if isFavorite {
                                    Image(systemName: "star.fill")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.yellow)
                                }

                                collectionBadgeView(
                                    collectionName: collectionName,
                                    collectionIconName: collectionIconName,
                                    accentColor: accentColor,
                                    rawAccent: rawAccent
                                )
                            }
                        }

                        if !fieldPreviews.isEmpty {
                            if dynamicTypeSize.isAccessibilitySize {
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(fieldPreviews) { preview in
                                        fieldChipView(preview)
                                    }
                                }
                            } else {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach(fieldPreviews) { preview in
                                            fieldChipView(preview)
                                        }
                                    }
                                }
                                .allowsHitTesting(false)
                            }
                        } else {
                            Text("Tap to open in \(collectionName)")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 2)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Menu {
                Button {
                    onOpenDocument(documentID)
                } label: {
                    Label("Open in \(collectionName)", systemImage: "arrow.up.right.square")
                }

                Button {
                    onConvertToInlineLink()
                } label: {
                    Label("Convert to Text Link", systemImage: "link")
                }

                Divider()

                Button(role: .destructive) {
                    onRemoveCard()
                } label: {
                    Label("Remove Preview Card", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 34, minHeight: 34)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Preview card actions")
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    colorScheme == .dark
                        ? Color.white.opacity(0.058)
                        : Color.black.opacity(0.032)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08),
                    lineWidth: 1
                )
        )
        .contextMenu {
            Button {
                onOpenDocument(documentID)
            } label: {
                Label("Open in \(collectionName)", systemImage: "arrow.up.right.square")
            }

            Button {
                onConvertToInlineLink()
            } label: {
                Label("Convert to Text Link", systemImage: "link")
            }

            Divider()

            Button(role: .destructive) {
                onRemoveCard()
            } label: {
                Label("Remove Preview Card", systemImage: "trash")
            }
        }
    }

    private func collectionBadgeView(
        collectionName: String,
        collectionIconName: String,
        accentColor: Color,
        rawAccent: Color
    ) -> some View {
        HStack(spacing: 4) {
            Image(systemName: collectionIconName)
                .font(.caption2.weight(.semibold))
            Text(collectionName)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
        }
        .foregroundStyle(accentColor)
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(
            Capsule(style: .continuous)
                .fill(rawAccent.opacity(colorScheme == .dark ? 0.20 : 0.12))
        )
    }

    private func fieldChipView(_ preview: CurioNoteDocumentCardFieldPreview) -> some View {
        HStack(spacing: 4) {
            Text(preview.label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
            Text(preview.valueText)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 7.5)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.09 : 0.048))
        )
    }

    private func lockedCardContent(
        collectionID: UUID?,
        collectionName: String?,
        shortID: String?
    ) -> some View {
        let clampedBadge = min(badgeSize, 54)
        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.06))
                    .frame(width: clampedBadge, height: clampedBadge)
                Image(systemName: "lock.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(collectionName.map { "Locked Item in \($0)" } ?? "Protected Vault Item")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(shortID.map { "Unlock collection to view live preview (\($0))" } ?? "Unlock collection to view live preview")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 6)

            if let collectionID {
                Button {
                    onOpenCollection(collectionID)
                } label: {
                    Label("Unlock", systemImage: "lock.open")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.08))
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.09), lineWidth: 1)
        )
        .contextMenu {
            if let collectionID {
                Button {
                    onOpenCollection(collectionID)
                } label: {
                    Label("Unlock Collection", systemImage: "lock.open")
                }
                Divider()
            }
            Button(role: .destructive) {
                onRemoveCard()
            } label: {
                Label("Remove Preview Card", systemImage: "trash")
            }
        }
    }

    private func unavailableCardContent(
        icon: String,
        title: String,
        subtitle: String
    ) -> some View {
        let clampedBadge = min(badgeSize, 54)
        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.05))
                    .frame(width: clampedBadge, height: clampedBadge)
                Image(systemName: icon)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            Spacer(minLength: 6)

            Button(role: .destructive) {
                onRemoveCard()
            } label: {
                Image(systemName: "trash")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 32, minHeight: 32)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove Preview Card")
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.035 : 0.02))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .contextMenu {
            Button(role: .destructive) {
                onRemoveCard()
            } label: {
                Label("Remove Preview Card", systemImage: "trash")
            }
        }
    }
}

// MARK: - 3. Mobile Note Tag Editor Half-Sheet

struct MobileNoteTagEditorSheet: View {
    @Binding var tagsDraft: [String]
    @Binding var isPresented: Bool
    let onPersist: () -> Void

    @State private var newTagText: String = ""

    var body: some View {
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
                                onPersist()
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
                            onPersist()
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
                            onPersist()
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
                ToolbarItem(placement: .cancellationAction) {
                    Button { isPresented = false } label: { CurioAppleToolbarIcon("xmark") }
                        .accessibilityLabel("Done")
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - 4. Mobile Embedded Collection / Saved View Picker Sheet (`Step 4B`)

struct MobileNoteEmbeddedCollectionViewPickerSheet: View {
    @Bindable var store: MobileWorkspaceStore
    @Binding var isPresented: Bool
    let onEmbedView: (CurioNoteEmbeddedViewRef) -> Void

    @State private var selectedCollectionID: UUID?
    @State private var selectedSavedViewID: UUID?
    @State private var displayStyle: CurioNoteEmbeddedViewDisplayStyle = .table
    @State private var rowLimit: Int = 5
    @State private var filterQuery: String = ""

    private var eligibleCollections: [CollectionSchema] {
        let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        return store.collections.filter { col in
            guard !col.containerKind.isNoteContainer else { return false }
            guard store.coreStore.isCollectionUnlocked(col) else { return false }
            if isOffline && col.containerKind == .webClips { return false }
            return true
        }
    }

    private var activeCollection: CollectionSchema? {
        let cols = eligibleCollections
        if let selectedCollectionID, let found = cols.first(where: { $0.id == selectedCollectionID }) {
            return found
        }
        return cols.first
    }

    private var savedViewsForActiveCollection: [SavedViewDefinition] {
        guard let col = activeCollection else { return [] }
        return store.coreStore.savedViews.filter { $0.collectionID == col.id }
    }

    var body: some View {
        NavigationStack {
            List {
                if eligibleCollections.isEmpty {
                    Section {
                        ContentUnavailableView(
                            "No Unlocked Collections",
                            systemImage: "tablecells",
                            description: Text("Unlock or create a collection to embed a live database view inside this note.")
                        )
                    }
                } else {
                    sourceSection
                    displayOptionsSection
                    inlineFilterSection
                }
            }
            .listStyle(.insetGrouped)
            .scrollDismissesKeyboard(.interactively)
            .curioDismissKeyboardOnTapOutside()
            .navigationTitle("Embed Collection View")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { isPresented = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Embed") {
                        guard let col = activeCollection else { return }
                        let ref = CurioNoteEmbeddedViewRef(
                            collectionID: col.id,
                            savedViewID: selectedSavedViewID,
                            displayStyle: displayStyle,
                            rowLimit: rowLimit,
                            filterQuery: filterQuery
                        )
                        CurioSymbolMicroMotion.fireLightImpact()
                        isPresented = false
                        onEmbedView(ref)
                    }
                    .fontWeight(.semibold)
                    .disabled(activeCollection == nil)
                }
            }
            .onAppear {
                if selectedCollectionID == nil {
                    selectedCollectionID = eligibleCollections.first?.id
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var sourceSection: some View {
        Section {
            Picker("Collection", selection: Binding(
                get: { activeCollection?.id ?? UUID() },
                set: { nextID in
                    selectedCollectionID = nextID
                    selectedSavedViewID = nil
                }
            )) {
                ForEach(eligibleCollections) { col in
                    Label(col.name, systemImage: CurioCollectionIcons.outlineName(for: col.iconName))
                        .tag(col.id)
                }
            }

            Picker("Saved View", selection: $selectedSavedViewID) {
                Text("All Items").tag(UUID?.none)
                ForEach(savedViewsForActiveCollection) { sv in
                    Text(sv.name).tag(UUID?.some(sv.id))
                }
            }
        } header: {
            CurioMobileSectionHeader("Source")
        }
        .textCase(nil)
    }

    private var displayOptionsSection: some View {
        Section {
            Picker("Layout", selection: $displayStyle) {
                ForEach(CurioNoteEmbeddedViewDisplayStyle.allCases) { style in
                    Text(style.title).tag(style)
                }
            }
            .pickerStyle(.segmented)

            Picker("Row Limit", selection: $rowLimit) {
                Text("5 items").tag(5)
                Text("10 items").tag(10)
                Text("25 items").tag(25)
            }
        } header: {
            CurioMobileSectionHeader("Display")
        }
        .textCase(nil)
    }

    private var inlineFilterSection: some View {
        Section {
            HStack(spacing: 8) {
                Image(systemName: "line.3.horizontal.decrease")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                TextField("Optional inline filter…", text: $filterQuery)
                if !filterQuery.isEmpty {
                    Button {
                        filterQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        } header: {
            CurioMobileSectionHeader("Filter")
        }
        .textCase(nil)
    }
}

// MARK: - 5. Mobile Live Embedded Filtered Collection / Saved View Block (`Step 4B`)

struct MobileNoteEmbeddedCollectionViewBlock: View {
    @Bindable var store: MobileWorkspaceStore
    let viewRef: CurioNoteEmbeddedViewRef
    let onUpdateRef: (CurioNoteEmbeddedViewRef) -> Void
    let onOpenDocument: (UUID) -> Void
    let onOpenCollection: (UUID) -> Void
    let onRemoveBlock: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @ScaledMetric(relativeTo: .subheadline) private var miniThumbSize: CGFloat = 38
    @ScaledMetric(relativeTo: .subheadline) private var lockBadgeSize: CGFloat = 40

    @State private var isEditingFilter: Bool = false
    @State private var filterDraft: String = ""

    var body: some View {
        let _ = store.coreStore.dataRevision
        let _ = store.privacyRefreshRevision
        let maxCols = (horizontalSizeClass == .regular && !dynamicTypeSize.isAccessibilitySize) ? 3 : 1
        let resolution = store.coreStore.resolveNoteEmbeddedView(viewRef, maxColumnCount: maxCols)

        Group {
            switch resolution {
            case .resolved(
                let collectionID,
                let collectionName,
                let collectionIconName,
                let accentHex,
                let activeSavedViewID,
                let activeSavedViewName,
                let availableSavedViews,
                let totalMatchingCount,
                let columns,
                let rows
            ):
                resolvedBlockContent(
                    collectionID: collectionID,
                    collectionName: collectionName,
                    collectionIconName: collectionIconName,
                    accentHex: accentHex,
                    activeSavedViewID: activeSavedViewID,
                    activeSavedViewName: activeSavedViewName,
                    availableSavedViews: availableSavedViews,
                    totalMatchingCount: totalMatchingCount,
                    columns: columns,
                    rows: rows
                )

            case .lockedVault(let collectionID, let collectionName):
                lockedBlockContent(collectionID: collectionID, collectionName: collectionName)

            case .offlineHiddenWebClip(let collectionName):
                unavailableBlockContent(
                    icon: "wifi.slash",
                    title: "\(collectionName) Hidden Offline",
                    subtitle: "Turn off Offline Mode to display embedded Web Clips."
                )

            case .missingCollection:
                unavailableBlockContent(
                    icon: "questionmark.folder",
                    title: "Collection Unavailable",
                    subtitle: "This collection was removed from your vault."
                )
            }
        }
        .padding(.vertical, 3)
        .onAppear { filterDraft = viewRef.filterQuery }
        .onChange(of: viewRef.filterQuery) { _, next in
            if filterDraft != next { filterDraft = next }
        }
    }

    private func resolvedBlockContent(
        collectionID: UUID,
        collectionName: String,
        collectionIconName: String,
        accentHex: String,
        activeSavedViewID: UUID?,
        activeSavedViewName: String?,
        availableSavedViews: [CurioNoteEmbeddedViewSavedViewOption],
        totalMatchingCount: Int,
        columns: [CurioNoteEmbeddedViewColumn],
        rows: [CurioNoteEmbeddedViewRow]
    ) -> some View {
        let rawAccent = Color(hex: accentHex)
        let accentColor = Color.curioAccessibleForeground(hex: accentHex, colorScheme: colorScheme)

        return VStack(alignment: .leading, spacing: 0) {
            resolvedHeaderBar(
                collectionID: collectionID,
                collectionName: collectionName,
                collectionIconName: collectionIconName,
                rawAccent: rawAccent,
                accentColor: accentColor,
                activeSavedViewID: activeSavedViewID,
                activeSavedViewName: activeSavedViewName,
                availableSavedViews: availableSavedViews,
                totalMatchingCount: totalMatchingCount,
                shownCount: rows.count
            )

            if isEditingFilter || !viewRef.filterQuery.isEmpty {
                mobileFilterBar
            }

            Divider().opacity(0.45)

            if rows.isEmpty {
                emptyStateRow
            } else if viewRef.displayStyle == .table && !dynamicTypeSize.isAccessibilitySize {
                tableRowsContent(columns: columns, rows: rows)
            } else {
                cardRowsContent(
                    collectionID: collectionID,
                    collectionIconName: collectionIconName,
                    rawAccent: rawAccent,
                    accentColor: accentColor,
                    rows: rows
                )
            }

            if totalMatchingCount > rows.count {
                moreItemsFooter(
                    collectionID: collectionID,
                    shownCount: rows.count,
                    totalCount: totalMatchingCount,
                    accentColor: accentColor
                )
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.055 : 0.028))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.09), lineWidth: 1)
        )
        .contextMenu {
            mobileBlockMenuItems(
                collectionID: collectionID,
                collectionName: collectionName,
                activeSavedViewID: activeSavedViewID,
                availableSavedViews: availableSavedViews
            )
        }
    }

    private func resolvedHeaderBar(
        collectionID: UUID,
        collectionName: String,
        collectionIconName: String,
        rawAccent: Color,
        accentColor: Color,
        activeSavedViewID: UUID?,
        activeSavedViewName: String?,
        availableSavedViews: [CurioNoteEmbeddedViewSavedViewOption],
        totalMatchingCount: Int,
        shownCount: Int
    ) -> some View {
        HStack(spacing: 8) {
            Button {
                CurioSymbolMicroMotion.fireLightImpact()
                onOpenCollection(collectionID)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: CurioCollectionIcons.outlineName(for: collectionIconName))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(accentColor)
                    Text(collectionName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
            }
            .buttonStyle(.plain)

            Menu {
                Button {
                    var next = viewRef
                    next.savedViewID = nil
                    onUpdateRef(next)
                } label: {
                    Label("All Items", systemImage: activeSavedViewID == nil ? "checkmark" : "tray.full")
                }
                if !availableSavedViews.isEmpty {
                    Divider()
                    ForEach(availableSavedViews) { opt in
                        Button {
                            var next = viewRef
                            next.savedViewID = opt.id
                            onUpdateRef(next)
                        } label: {
                            Label(opt.name, systemImage: activeSavedViewID == opt.id ? "checkmark" : opt.iconName)
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(activeSavedViewName ?? "All Items")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                }
                .foregroundStyle(accentColor)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(Capsule(style: .continuous).fill(rawAccent.opacity(colorScheme == .dark ? 0.22 : 0.12)))
            }

            let badgeText = totalMatchingCount > shownCount ? "\(shownCount)/\(totalMatchingCount)" : "\(totalMatchingCount)"
            Text(badgeText)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2.5)
                .background(Capsule(style: .continuous).fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.055)))

            Spacer(minLength: 4)

            Button {
                isEditingFilter.toggle()
            } label: {
                Image(systemName: !viewRef.filterQuery.isEmpty ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    .font(.subheadline)
                    .foregroundStyle(!viewRef.filterQuery.isEmpty ? accentColor : .secondary)
                    .frame(minWidth: 30, minHeight: 30)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Filter Embedded View")

            Menu {
                mobileBlockMenuItems(
                    collectionID: collectionID,
                    collectionName: collectionName,
                    activeSavedViewID: activeSavedViewID,
                    availableSavedViews: availableSavedViews
                )
            } label: {
                Image(systemName: "ellipsis")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 30, minHeight: 30)
            }
            .accessibilityLabel("Embedded View Actions")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private var mobileFilterBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            TextField("Filter embedded items…", text: $filterDraft)
                .font(.footnote)
                .onChange(of: filterDraft) { _, updated in
                    var next = viewRef
                    next.filterQuery = CurioNoteEmbeddedViewRef.sanitizeFilterQuery(updated)
                    if next != viewRef {
                        onUpdateRef(next)
                    }
                }
            if !filterDraft.isEmpty {
                Button {
                    filterDraft = ""
                    var next = viewRef
                    next.filterQuery = ""
                    onUpdateRef(next)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private var emptyStateRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "tray")
                .font(.footnote)
                .foregroundStyle(.tertiary)
            Text(viewRef.filterQuery.isEmpty ? "No items in this view yet." : "No items match \"\(viewRef.filterQuery)\".")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 13)
        .padding(.vertical, 13)
    }

    private func tableRowsContent(
        columns: [CurioNoteEmbeddedViewColumn],
        rows: [CurioNoteEmbeddedViewRow]
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("Title")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                ForEach(columns) { col in
                    Text(col.name)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(width: horizontalSizeClass == .regular ? 124 : 98, alignment: .leading)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(colorScheme == .dark ? 0.04 : 0.02))

            ForEach(Array(rows.enumerated()), id: \.element.id) { idx, row in
                if idx > 0 {
                    Divider().opacity(0.35)
                }
                Button {
                    CurioSymbolMicroMotion.fireLightImpact()
                    onOpenDocument(row.documentID)
                } label: {
                    HStack(spacing: 8) {
                        HStack(spacing: 5) {
                            if row.isFavorite {
                                Image(systemName: "star.fill")
                                    .font(.caption2)
                                    .foregroundStyle(.yellow)
                            }
                            Text(row.title)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        ForEach(columns) { col in
                            let val = row.cellValues[col.id] ?? "—"
                            Text(val)
                                .font(.caption)
                                .foregroundStyle(row.cellValues[col.id] == nil ? .tertiary : .secondary)
                                .lineLimit(1)
                                .frame(width: horizontalSizeClass == .regular ? 124 : 98, alignment: .leading)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8.5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func cardRowsContent(
        collectionID: UUID,
        collectionIconName: String,
        rawAccent: Color,
        accentColor: Color,
        rows: [CurioNoteEmbeddedViewRow]
    ) -> some View {
        let clampedThumb = min(miniThumbSize, 52)
        return VStack(alignment: .leading, spacing: 6) {
            ForEach(rows) { row in
                Button {
                    CurioSymbolMicroMotion.fireLightImpact()
                    onOpenDocument(row.documentID)
                } label: {
                    HStack(spacing: 10) {
                        if let media = row.thumbnailMedia {
                            MobileVaultThumbnailView(
                                store: store,
                                mediaRef: media,
                                collectionID: collectionID,
                                preferOriginal: false,
                                maxPixelDimension: 180
                            ) { uiImage in
                                Image(uiImage: uiImage)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: clampedThumb, height: clampedThumb)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            } placeholder: {
                                fallbackRowBadge(icon: collectionIconName, size: clampedThumb, rawAccent: rawAccent, accentColor: accentColor)
                            }
                            .frame(width: clampedThumb, height: clampedThumb)
                        } else {
                            fallbackRowBadge(icon: collectionIconName, size: clampedThumb, rawAccent: rawAccent, accentColor: accentColor)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(row.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                                if row.isFavorite {
                                    Image(systemName: "star.fill")
                                        .font(.caption2)
                                        .foregroundStyle(.yellow)
                                }
                            }
                            if let firstChip = row.fieldPreviews.first {
                                Text("\(firstChip.label): \(firstChip.valueText)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 4)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.03))
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(9)
    }

    private func fallbackRowBadge(icon: String, size: CGFloat, rawAccent: Color, accentColor: Color) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(rawAccent.opacity(colorScheme == .dark ? 0.20 : 0.12))
                .frame(width: size, height: size)
            Image(systemName: CurioCollectionIcons.outlineName(for: icon))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(accentColor)
        }
    }

    private func moreItemsFooter(
        collectionID: UUID,
        shownCount: Int,
        totalCount: Int,
        accentColor: Color
    ) -> some View {
        HStack {
            Text("Showing \(shownCount) of \(totalCount) items")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button {
                CurioSymbolMicroMotion.fireLightImpact()
                onOpenCollection(collectionID)
            } label: {
                Text("Open Collection")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accentColor)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(colorScheme == .dark ? 0.04 : 0.02))
    }

    @ViewBuilder
    private func mobileBlockMenuItems(
        collectionID: UUID,
        collectionName: String,
        activeSavedViewID: UUID?,
        availableSavedViews: [CurioNoteEmbeddedViewSavedViewOption]
    ) -> some View {
        Button {
            onOpenCollection(collectionID)
        } label: {
            Label("Open \(collectionName)", systemImage: "arrow.up.forward.app")
        }

        Divider()

        Menu("Display Layout") {
            ForEach(CurioNoteEmbeddedViewDisplayStyle.allCases) { style in
                Button {
                    var next = viewRef
                    next.displayStyle = style
                    onUpdateRef(next)
                } label: {
                    Label(style.title, systemImage: viewRef.displayStyle == style ? "checkmark" : style.systemImage)
                }
            }
        }

        Menu("Row Limit") {
            ForEach([5, 10, 25], id: \.self) { count in
                Button {
                    var next = viewRef
                    next.rowLimit = count
                    onUpdateRef(next)
                } label: {
                    Label("\(count) items", systemImage: viewRef.rowLimit == count ? "checkmark" : "list.number")
                }
            }
        }

        if !availableSavedViews.isEmpty {
            Menu("Saved View") {
                Button {
                    var next = viewRef
                    next.savedViewID = nil
                    onUpdateRef(next)
                } label: {
                    Label("All Items", systemImage: activeSavedViewID == nil ? "checkmark" : "tray.full")
                }
                Divider()
                ForEach(availableSavedViews) { opt in
                    Button {
                        var next = viewRef
                        next.savedViewID = opt.id
                        onUpdateRef(next)
                    } label: {
                        Label(opt.name, systemImage: activeSavedViewID == opt.id ? "checkmark" : opt.iconName)
                    }
                }
            }
        }

        Button {
            isEditingFilter.toggle()
        } label: {
            Label(isEditingFilter ? "Hide Filter Bar" : "Filter Items…", systemImage: "line.3.horizontal.decrease")
        }

        Divider()

        Button(role: .destructive) {
            onRemoveBlock()
        } label: {
            Label("Remove Embedded View", systemImage: "trash")
        }
    }

    private func lockedBlockContent(collectionID: UUID, collectionName: String) -> some View {
        let clampedBadge = min(lockBadgeSize, 54)
        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.06))
                    .frame(width: clampedBadge, height: clampedBadge)
                Image(systemName: "lock.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Protected Collection View")
                    .font(.subheadline.weight(.semibold))
                Text("Unlock \(collectionName) to view embedded items.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 6)

            Button {
                CurioSymbolMicroMotion.fireLightImpact()
                onOpenCollection(collectionID)
            } label: {
                Text("Unlock")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule(style: .continuous).fill(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.08)))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.04 : 0.025))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.09), lineWidth: 1)
        )
    }

    private func unavailableBlockContent(icon: String, title: String, subtitle: String) -> some View {
        let clampedBadge = min(lockBadgeSize, 54)
        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.05))
                    .frame(width: clampedBadge, height: clampedBadge)
                Image(systemName: icon)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            Spacer(minLength: 6)

            Button(role: .destructive) {
                onRemoveBlock()
            } label: {
                Image(systemName: "trash")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 32, minHeight: 32)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.035 : 0.02))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}

// MARK: - 5. Extracted Web URL Link Sheet (Keeps `CameraScannerSheet.swift` < 2,500 Lines)

public struct MobileNoteWebURLLinkSheet: View {
    public var onInsertLink: (String, CurioNoteInlineLinkTarget) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var displayTitle: String = ""
    @State private var rawURL: String = ""

    public init(onInsertLink: @escaping (String, CurioNoteInlineLinkTarget) -> Void) {
        self.onInsertLink = onInsertLink
    }

    public var body: some View {
        let cleanTitle = displayTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanURL = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedURL: String = {
            guard !cleanURL.isEmpty else { return "" }
            return cleanURL.contains("://") ? cleanURL : "https://\(cleanURL)"
        }()
        let canInsert = !cleanTitle.isEmpty && !normalizedURL.isEmpty

        NavigationStack {
            Form {
                Section {
                    TextField("Display Text", text: $displayTitle)
                    TextField("https://example.com", text: $rawURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle("Insert Web Link")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { CurioAppleToolbarIcon("xmark") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Insert") {
                        guard canInsert else { return }
                        onInsertLink(cleanTitle, .externalURL(normalizedURL))
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(!canInsert)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - 6. Step 4C: 1-Tap "Turn Note Selection into Collection Item" Sheet (`CurioiOS`)

struct MobilePromoteNoteSelectionSheet: View {
    @Bindable var store: MobileWorkspaceStore
    let sourceNoteContainerID: UUID?
    let analysis: CurioNoteSelectionAnalysis
    var onPromoted: (CurioPromotedNoteDocumentResult, Bool) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var selectedCollectionID: UUID?
    @State private var itemTitle: String = ""
    @State private var bodyNotes: String = ""
    @State private var replacementMode: CurioNoteSelectionReplacementMode = .inlineLink
    @State private var openAfterCreating: Bool = false
    @State private var errorMessage: String?

    private var eligibleCollections: [CollectionSchema] {
        store.collections.filter { col in
            col.containerKind == .collection && store.coreStore.isCollectionUnlocked(col)
        }
    }

    private var activeCollection: CollectionSchema? {
        if let id = selectedCollectionID,
           let match = eligibleCollections.first(where: { $0.id == id }) {
            return match
        }
        return eligibleCollections.first
    }

    private var matchedSchemaFields: [(field: FieldDefinition, value: String)] {
        guard let col = activeCollection else { return [] }
        let colFields = store.fields(for: col.id)
        var matches: [(FieldDefinition, String)] = []
        for (key, val) in analysis.detectedKeyValues.sorted(by: { $0.key < $1.key }) {
            if let field = colFields.first(where: {
                !$0.isPrimaryTitle
                    && !$0.kind.isComputed
                    && $0.kind != .secret
                    && !($0.kind == .group && $0.configuration.groupItemKind == .secret)
                    && $0.name.caseInsensitiveCompare(key) == .orderedSame
            }) {
                matches.append((field, val))
            }
        }
        return matches
    }

    var body: some View {
        let canCreate = activeCollection != nil
            && !itemTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        NavigationStack {
            Group {
                if eligibleCollections.isEmpty {
                    ContentUnavailableView(
                        "No Unlocked Collections",
                        systemImage: "folder.badge.plus",
                        description: Text("Create or unlock a collection first to convert note excerpts into items.")
                    )
                } else {
                    Form {
                        Section("Destination Collection") {
                            Picker("Collection", selection: Binding(
                                get: { activeCollection?.id ?? UUID() },
                                set: { selectedCollectionID = $0 }
                            )) {
                                ForEach(eligibleCollections) { col in
                                    Label(col.name, systemImage: col.iconName)
                                        .tag(col.id)
                                }
                            }
                        }

                        Section("Item Details") {
                            TextField("Item Title", text: $itemTitle, axis: .vertical)
                                .font(.body)

                            if !bodyNotes.isEmpty || !analysis.bodyNotes.isEmpty {
                                TextField("Additional Notes", text: $bodyNotes, axis: .vertical)
                                    .font(.subheadline)
                                    .lineLimit(2...5)
                            }
                        }

                        if !matchedSchemaFields.isEmpty {
                            Section("Auto-Mapped Fields") {
                                ForEach(matchedSchemaFields, id: \.field.id) { pair in
                                    LabeledContent(pair.field.name) {
                                        Text(pair.value)
                                            .font(.subheadline)
                                            .foregroundStyle(.primary)
                                            .multilineTextAlignment(.trailing)
                                    }
                                }
                            }
                        }

                        Section {
                            Picker("Replace Selection With", selection: $replacementMode) {
                                ForEach(CurioNoteSelectionReplacementMode.allCases) { mode in
                                    Label(mode.title, systemImage: mode.systemImage)
                                        .tag(mode)
                                }
                            }

                            Toggle("Open Item After Creating", isOn: $openAfterCreating)
                        } header: {
                            Text("Note Link Back")
                        } footer: {
                            Text("Leaves a live bidirectional link or preview card inside this note.")
                        }

                        if let errorMessage {
                            Section {
                                Text(errorMessage)
                                    .font(.footnote)
                                    .foregroundStyle(.red)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Turn into Item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        CurioAppleToolbarIcon("xmark")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        if let col = activeCollection {
                            createPromotedItem(in: col.id)
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(!canCreate)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear {
            if selectedCollectionID == nil {
                selectedCollectionID = eligibleCollections.first?.id
            }
            itemTitle = analysis.suggestedTitle
            bodyNotes = analysis.bodyNotes
        }
    }

    private func createPromotedItem(in collectionID: UUID) {
        do {
            let result = try store.coreStore.promoteNoteSelectionToDocument(
                analysis: analysis,
                inNoteContainerID: sourceNoteContainerID,
                targetCollectionID: collectionID,
                overrideTitle: itemTitle,
                overrideBodyNotes: bodyNotes,
                replacementMode: replacementMode
            )
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            store.privacyRefreshRevision &+= 1
            store.scheduleWidgetSnapshotRefresh()
            let shouldOpen = openAfterCreating
            dismiss()
            onPromoted(result, shouldOpen)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
