import AppKit
import CurioCore
import SwiftUI

// MARK: - 1. macOS Document Link vs. Live Preview Card Picker Popover

public enum MacNoteDocumentInsertMode: String, CaseIterable, Identifiable, Sendable {
    case inlineLink
    case previewCard

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .inlineLink: return "Text Link"
        case .previewCard: return "Preview Card"
        }
    }

    public var systemImage: String {
        switch self {
        case .inlineLink: return "link"
        case .previewCard: return "doc.richtext"
        }
    }
}

struct MacNoteDocumentLinkPickerPopover: View {
    @Bindable var store: WorkspaceStore
    let note: DocumentRecord
    @Binding var insertMode: MacNoteDocumentInsertMode
    @Binding var isPresented: Bool
    let onSendAction: (MacNoteEditorToolbarAction) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var searchText: String = ""
    @State private var selectedFilterCollectionID: UUID?

    var body: some View {
        let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        let unlockedCollections = store.collections.filter {
            $0.containerKind == .collection
                && store.isCollectionUnlocked($0)
                && !(isOffline && $0.containerKind == .webClips)
        }
        let candidates: [(doc: DocumentRecord, col: CollectionSchema, title: String, subtitle: String)] = {
            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            var items: [(DocumentRecord, CollectionSchema, String, String)] = []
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
                if q.isEmpty
                    || t.lowercased().contains(q)
                    || c.name.lowercased().contains(q)
                    || d.shortID.lowercased().contains(q) {
                    let sub = store.coreStore.resolvedSubtitle(for: d, fields: f)
                        .replacingOccurrences(of: "\n", with: " ")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    items.append((d, c, t, sub))
                }
                if items.count >= 45 { break }
            }
            return items
        }()

        let activeFilterCol = selectedFilterCollectionID.flatMap { fid in
            unlockedCollections.first(where: { $0.id == fid })
        }

        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                Text(insertMode == .previewCard ? "Embed Document Card" : "Link Document")
                    .font(CurioTypography.cardTitle)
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
                                .font(CurioTypography.sectionHeader)
                                .foregroundStyle(
                                    Color.curioAccessibleForeground(
                                        hex: activeFilterCol?.accentHex ?? "#007AFF",
                                        colorScheme: colorScheme
                                    )
                                )
                            Text(activeFilterCol?.name ?? "All Collections")
                                .font(CurioTypography.secondaryMetaMedium)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .frame(maxWidth: 184, alignment: .leading)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(CurioTypography.badge)
                                .imageScale(.small)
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

            // Mode Switcher (`Text Link` vs `Preview Card`)
            HStack(spacing: 4) {
                ForEach(MacNoteDocumentInsertMode.allCases) { mode in
                    let isSelected = (insertMode == mode)
                    Button {
                        withAnimation(.snappy(duration: 0.16, extraBounce: 0)) {
                            insertMode = mode
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: mode.systemImage)
                                .font(CurioTypography.badge)
                            Text(mode.title)
                                .font(isSelected ? CurioTypography.sectionHeader : CurioTypography.secondaryMetaMedium)
                        }
                        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5.5)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.08))
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .curioGroupedCard(cornerRadius: 10)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(CurioTypography.toolbarIcon)
                    .foregroundStyle(.secondary)

                TextField(
                    "",
                    text: $searchText,
                    prompt: Text(activeFilterCol.map { "Search in \($0.name)…" } ?? "Search documents…")
                        .foregroundStyle(.secondary.opacity(0.6))
                )
                .textFieldStyle(.plain)
                .font(CurioTypography.rowTitle)

                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(CurioTypography.rowTitle)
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
                            .font(CurioTypography.rowTitle)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 24)
                            .frame(maxWidth: .infinity, alignment: .center)
                    } else {
                        ForEach(candidates, id: \.doc.id) { item in
                            Button {
                                insertSelectedDocument(item.doc)
                            } label: {
                                HStack(spacing: 11) {
                                    CurioSettingsBadgeIcon(systemName: item.col.iconName, colorHex: item.col.accentHex)
                                    VStack(alignment: .leading, spacing: 1.5) {
                                        Text(item.title)
                                            .font(CurioTypography.rowTitleSelected)
                                            .foregroundStyle(.primary)
                                            .curioSmoothFadeTruncation(fadeLength: 22)
                                        HStack(spacing: 6) {
                                            Text(item.col.name)
                                                .font(CurioTypography.secondaryMetaMedium)
                                                .foregroundStyle(.secondary)
                                            if !item.subtitle.isEmpty {
                                                Text(item.subtitle)
                                                    .font(CurioTypography.secondaryMeta)
                                                    .foregroundStyle(.tertiary)
                                                    .lineLimit(1)
                                            }
                                        }
                                        .curioSmoothFadeTruncation(fadeLength: 20)
                                    }
                                    Spacer(minLength: 4)
                                    Image(systemName: insertMode == .previewCard ? "plus.rectangle.on.rectangle" : "arrow.up.right")
                                        .font(CurioTypography.captionMetaMedium)
                                        .foregroundStyle(.tertiary)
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
        .frame(width: 424)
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

// MARK: - 2. macOS Live Inline Document Preview Card Block View (`[[card:...]]`)

struct MacNoteDocumentPreviewCardView: View {
    @Bindable var store: WorkspaceStore
    let cardRef: CurioNoteDocumentCardRef
    let onOpenDocument: (UUID) -> Void
    let onOpenCollection: (UUID) -> Void
    let onConvertToInlineLink: () -> Void
    let onRemoveCard: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering: Bool = false

    var body: some View {
        let state = store.coreStore.resolveNoteDocumentCardPreview(cardRef, maxFieldCount: 3)

        Group {
            switch state {
            case .resolved(
                let documentID,
                _,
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
        .onHover { isHovering = $0 }
    }

    private func resolvedCardContent(
        documentID: UUID,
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
        let fillOpacity: Double = colorScheme == .dark
            ? (isHovering ? 0.068 : 0.045)
            : (isHovering ? 0.042 : 0.025)
        let borderColor: Color = isHovering
            ? rawAccent.opacity(colorScheme == .dark ? 0.42 : 0.32)
            : Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.08)

        return HStack(alignment: .center, spacing: 13) {
            Button {
                onOpenDocument(documentID)
            } label: {
                HStack(alignment: .center, spacing: 13) {
                    resolvedLeadingVisual(
                        thumbnailMedia: thumbnailMedia,
                        collectionIconName: collectionIconName,
                        accentColor: accentColor,
                        rawAccent: rawAccent
                    )

                    VStack(alignment: .leading, spacing: 5) {
                        resolvedHeaderRow(
                            title: title,
                            isFavorite: isFavorite,
                            collectionName: collectionName,
                            collectionIconName: collectionIconName,
                            accentColor: accentColor,
                            rawAccent: rawAccent
                        )

                        resolvedFieldChipsRow(
                            fieldPreviews: fieldPreviews,
                            collectionName: collectionName
                        )
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .pointerStyle(.link)

            Menu {
                resolvedCardMenuItems(documentID: documentID, collectionName: collectionName)
            } label: {
                let circleOpacity: Double = isHovering ? (colorScheme == .dark ? 0.14 : 0.08) : 0.0
                Image(systemName: "ellipsis")
                    .font(CurioTypography.sectionHeader)
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Color.primary.opacity(circleOpacity)))
                    .contentShape(Circle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .opacity(isHovering ? 1.0 : 0.55)
            .accessibilityLabel("Preview card actions")
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(colorScheme == .dark ? Color.white.opacity(fillOpacity) : Color.black.opacity(fillOpacity))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(borderColor, lineWidth: 1)
        )
        .contextMenu {
            resolvedCardMenuItems(documentID: documentID, collectionName: collectionName)
        }
    }

    @ViewBuilder
    private func resolvedLeadingVisual(
        thumbnailMedia: MediaReference?,
        collectionIconName: String,
        accentColor: Color,
        rawAccent: Color
    ) -> some View {
        if let thumbnailMedia {
            VaultThumbnailImage(
                mediaRef: thumbnailMedia,
                vault: store.mediaVault,
                preferOriginal: false,
                contentMode: .fill
            )
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.75)
            )
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(rawAccent.opacity(colorScheme == .dark ? 0.22 : 0.13))
                    .frame(width: 44, height: 44)
                Image(systemName: collectionIconName)
                    .font(CurioTypography.icon(size: 17, weight: .semibold))
                    .foregroundStyle(accentColor)
            }
        }
    }

    private func resolvedHeaderRow(
        title: String,
        isFavorite: Bool,
        collectionName: String,
        collectionIconName: String,
        accentColor: Color,
        rawAccent: Color
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text(title)
                .font(CurioTypography.cardTitle)
                .foregroundStyle(.primary)
                .lineLimit(1)

            if isFavorite {
                Image(systemName: "star.fill")
                    .font(CurioTypography.badge)
                    .imageScale(.small)
                    .foregroundStyle(.yellow)
            }

            HStack(spacing: 4) {
                Image(systemName: collectionIconName)
                    .font(CurioTypography.badge)
                    .imageScale(.small)
                Text(collectionName)
                    .font(CurioTypography.captionMetaMedium)
                    .lineLimit(1)
            }
            .foregroundStyle(accentColor)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(
                Capsule(style: .continuous)
                    .fill(rawAccent.opacity(colorScheme == .dark ? 0.18 : 0.11))
            )
        }
    }

    @ViewBuilder
    private func resolvedFieldChipsRow(
        fieldPreviews: [CurioNoteDocumentCardFieldPreview],
        collectionName: String
    ) -> some View {
        if !fieldPreviews.isEmpty {
            HStack(spacing: 7) {
                ForEach(fieldPreviews) { preview in
                    HStack(spacing: 4) {
                        Text(preview.label)
                            .font(CurioTypography.secondaryMetaMedium)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                        Text(preview.valueText)
                            .font(CurioTypography.secondaryMetaMedium)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 2.5)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                    )
                }
            }
            .curioSmoothFadeTruncation(fadeLength: 18)
        } else {
            Text("Click to open in \(collectionName)")
                .font(CurioTypography.secondaryMeta)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private func resolvedCardMenuItems(documentID: UUID, collectionName: String) -> some View {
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

    private func lockedCardContent(
        collectionID: UUID?,
        collectionName: String?,
        shortID: String?
    ) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.06))
                    .frame(width: 40, height: 40)
                Image(systemName: "lock.fill")
                    .font(CurioTypography.sheetTitle)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 2.5) {
                Text(collectionName.map { "Locked Item in \($0)" } ?? "Protected Vault Item")
                    .font(CurioTypography.rowTitleSemibold)
                    .foregroundStyle(.primary)
                Text(shortID.map { "Unlock collection to view live preview (\($0))" } ?? "Unlock collection to view live preview")
                    .font(CurioTypography.secondaryMeta)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            if let collectionID {
                Button {
                    onOpenCollection(collectionID)
                } label: {
                    Label("Unlock", systemImage: "lock.open")
                        .font(CurioTypography.secondaryMetaMedium)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .curioLiquidGlassCapsule(interactive: true)
                }
                .buttonStyle(.plain)
            }

            if isHovering {
                Button {
                    onRemoveCard()
                } label: {
                    Image(systemName: "xmark")
                        .font(CurioTypography.badge)
                        .imageScale(.small)
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .help("Remove Preview Card")
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10.5)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.04 : 0.025))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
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
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.05))
                    .frame(width: 40, height: 40)
                Image(systemName: icon)
                    .font(CurioTypography.icon(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 2.5) {
                Text(title)
                    .font(CurioTypography.rowTitleSelected)
                    .foregroundStyle(.secondary)
                Text(subtitle)
                    .font(CurioTypography.secondaryMeta)
                    .foregroundStyle(.tertiary)
            }

            Spacer(minLength: 8)

            Button {
                onRemoveCard()
            } label: {
                Image(systemName: "xmark")
                    .font(CurioTypography.badge)
                    .imageScale(.small)
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .opacity(isHovering ? 1.0 : 0.5)
            .help("Remove Preview Card")
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10.5)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.035 : 0.02))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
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
// MARK: - 3. macOS Embedded Collection / Saved View Picker Popover (`Step 4B`)

struct MacNoteEmbeddedCollectionViewPickerPopover: View {
    @Bindable var store: WorkspaceStore
    @Binding var isPresented: Bool
    let onEmbedView: (CurioNoteEmbeddedViewRef) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedCollectionID: UUID?
    @State private var selectedSavedViewID: UUID?
    @State private var displayStyle: CurioNoteEmbeddedViewDisplayStyle = .table
    @State private var rowLimit: Int = 5
    @State private var filterQuery: String = ""

    private var eligibleCollections: [CollectionSchema] {
        let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        return store.collections.filter { col in
            guard !col.containerKind.isNoteContainer else { return false }
            guard store.isCollectionUnlocked(col) else { return false }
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
        return store.savedViews.filter { $0.collectionID == col.id }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("Embed Collection View")
                .font(CurioTypography.rowTitleSemibold)

            if eligibleCollections.isEmpty {
                emptyStateView
            } else {
                collectionPickerSection
                savedViewPickerSection
                styleAndLimitRow
                filterInputField
                embedActionRow
            }
        }
        .padding(13)
        .frame(width: 348)
        .onAppear {
            if selectedCollectionID == nil {
                selectedCollectionID = eligibleCollections.first?.id
            }
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 8) {
            Image(systemName: "tablecells")
                .font(CurioTypography.featureIcon)
                .foregroundStyle(.secondary)
            Text("No unlocked collections available to embed.")
                .font(CurioTypography.secondaryMeta)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
    }

    private var collectionPickerSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Collection")
                .font(CurioTypography.badge)
                .foregroundStyle(.secondary)

            Menu {
                ForEach(eligibleCollections) { col in
                    Button {
                        selectedCollectionID = col.id
                        selectedSavedViewID = nil
                    } label: {
                        Label(col.name, systemImage: CurioCollectionIcons.outlineName(for: col.iconName))
                    }
                }
            } label: {
                HStack(spacing: 7) {
                    if let col = activeCollection {
                        Image(systemName: CurioCollectionIcons.outlineName(for: col.iconName))
                            .font(CurioTypography.sectionHeader)
                            .foregroundStyle(Color(hex: col.accentHex))
                        Text(col.name)
                            .font(CurioTypography.rowTitleSelected)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(CurioTypography.badge)
                        .imageScale(.small)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.05))
                )
            }
            .menuStyle(.borderlessButton)
        }
    }

    private var savedViewPickerSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Saved View")
                .font(CurioTypography.badge)
                .foregroundStyle(.secondary)

            Menu {
                Button {
                    selectedSavedViewID = nil
                } label: {
                    Label("All Items", systemImage: selectedSavedViewID == nil ? "checkmark" : "tray.full")
                }
                if !savedViewsForActiveCollection.isEmpty {
                    Divider()
                    ForEach(savedViewsForActiveCollection) { sv in
                        Button {
                            selectedSavedViewID = sv.id
                        } label: {
                            Label(sv.name, systemImage: selectedSavedViewID == sv.id ? "checkmark" : sv.iconName)
                        }
                    }
                }
            } label: {
                let activeName = savedViewsForActiveCollection.first(where: { $0.id == selectedSavedViewID })?.name ?? "All Items"
                HStack(spacing: 7) {
                    Image(systemName: selectedSavedViewID == nil ? "tray.full" : "line.3.horizontal.decrease.circle")
                        .font(CurioTypography.secondaryMetaMedium)
                        .foregroundStyle(.secondary)
                    Text(activeName)
                        .font(CurioTypography.rowTitleSelected)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(CurioTypography.badge)
                        .imageScale(.small)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.05))
                )
            }
            .menuStyle(.borderlessButton)
        }
    }

    private var styleAndLimitRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 3) {
                ForEach(CurioNoteEmbeddedViewDisplayStyle.allCases) { mode in
                    let isSelected = (displayStyle == mode)
                    Button {
                        displayStyle = mode
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: mode.systemImage)
                                .font(CurioTypography.badge)
                                .imageScale(.small)
                            Text(mode.title)
                                .font(isSelected ? CurioTypography.sectionHeader : CurioTypography.secondaryMetaMedium)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? Color.accentColor.opacity(colorScheme == .dark ? 0.24 : 0.15) : Color.clear)
                        )
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2.5)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.05))
            )

            Spacer(minLength: 4)

            Menu {
                ForEach([5, 10, 25], id: \.self) { count in
                    Button {
                        rowLimit = count
                    } label: {
                        Label("\(count) rows", systemImage: rowLimit == count ? "checkmark" : "list.number")
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text("\(rowLimit) rows")
                        .font(CurioTypography.secondaryMetaMedium)
                    Image(systemName: "chevron.down")
                        .font(CurioTypography.badge)
                        .imageScale(.small)
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.05))
                )
            }
            .menuStyle(.borderlessButton)
        }
    }

    private var filterInputField: some View {
        HStack(spacing: 6) {
            Image(systemName: "line.3.horizontal.decrease")
                .font(CurioTypography.captionMetaMedium)
                .foregroundStyle(.secondary)
            TextField("Optional inline filter…", text: $filterQuery)
                .textFieldStyle(.plain)
                .font(CurioTypography.secondaryMeta)
            if !filterQuery.isEmpty {
                Button {
                    filterQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(CurioTypography.captionMeta)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.09 : 0.045))
        )
    }

    private var embedActionRow: some View {
        HStack {
            Spacer()
            Button("Cancel") {
                isPresented = false
            }
            .buttonStyle(.plain)
            .font(CurioTypography.secondaryMetaMedium)
            .foregroundStyle(.secondary)
            .padding(.trailing, 8)

            Button {
                guard let col = activeCollection else { return }
                let ref = CurioNoteEmbeddedViewRef(
                    collectionID: col.id,
                    savedViewID: selectedSavedViewID,
                    displayStyle: displayStyle,
                    rowLimit: rowLimit,
                    filterQuery: filterQuery
                )
                isPresented = false
                onEmbedView(ref)
            } label: {
                Text("Embed View")
                    .font(CurioTypography.sectionHeader)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 6)
                    .background(Capsule(style: .continuous).fill(Color.accentColor))
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 2)
    }
}

// MARK: - 4. macOS Live Embedded Filtered Collection / Saved View Canvas Block (`Step 4B`)

struct MacNoteEmbeddedCollectionViewBlock: View {
    @Bindable var store: WorkspaceStore
    let viewRef: CurioNoteEmbeddedViewRef
    let onUpdateRef: (CurioNoteEmbeddedViewRef) -> Void
    let onOpenDocument: (UUID) -> Void
    let onOpenCollection: (UUID) -> Void
    let onRemoveBlock: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHoveringBlock: Bool = false
    @State private var isEditingFilter: Bool = false
    @State private var filterDraft: String = ""

    var body: some View {
        let _ = store.coreStore.dataRevision
        let resolution = store.coreStore.resolveNoteEmbeddedView(viewRef, maxColumnCount: 3)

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
                resolvedBlockBody(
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
                lockedBlockBody(collectionID: collectionID, collectionName: collectionName)

            case .offlineHiddenWebClip(let collectionName):
                unavailableBlockBody(
                    icon: "wifi.slash",
                    title: "\(collectionName) Hidden in Offline Mode",
                    subtitle: "Turn off Offline Mode in Privacy & Security to view embedded Web Clips."
                )

            case .missingCollection:
                unavailableBlockBody(
                    icon: "questionmark.folder",
                    title: "Embedded Collection Unavailable",
                    subtitle: "This collection was deleted from your workspace."
                )
            }
        }
        .onHover { isHoveringBlock = $0 }
        .onAppear { filterDraft = viewRef.filterQuery }
        .onChange(of: viewRef.filterQuery) { _, next in
            if filterDraft != next { filterDraft = next }
        }
    }

    private func resolvedBlockBody(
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
                inlineFilterBar
            }

            Divider().opacity(0.45)

            if rows.isEmpty {
                emptyRowsView
            } else if viewRef.displayStyle == .table {
                tableContent(columns: columns, rows: rows, collectionIconName: collectionIconName, rawAccent: rawAccent)
            } else {
                cardsContent(rows: rows, collectionIconName: collectionIconName, rawAccent: rawAccent, accentColor: accentColor)
            }

            if totalMatchingCount > rows.count {
                footerMoreBar(collectionID: collectionID, shownCount: rows.count, totalCount: totalMatchingCount, accentColor: accentColor)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.05 : 0.025))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.09), lineWidth: 1)
        )
        .contextMenu {
            blockMenuItems(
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
                onOpenCollection(collectionID)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: CurioCollectionIcons.outlineName(for: collectionIconName))
                        .font(CurioTypography.sectionHeader)
                        .foregroundStyle(accentColor)
                    Text(collectionName)
                        .font(CurioTypography.rowTitleSemibold)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
            }
            .buttonStyle(.plain)
            .pointerStyle(.link)

            savedViewSwitcherMenu(
                activeSavedViewID: activeSavedViewID,
                activeSavedViewName: activeSavedViewName,
                availableSavedViews: availableSavedViews,
                rawAccent: rawAccent,
                accentColor: accentColor
            )

            let countLabel = totalMatchingCount > shownCount ? "\(shownCount) of \(totalMatchingCount)" : "\(totalMatchingCount)"
            Text(countLabel)
                .font(CurioTypography.badge)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2)
                .background(Capsule(style: .continuous).fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.055)))

            Spacer(minLength: 6)

            Button {
                isEditingFilter.toggle()
            } label: {
                Image(systemName: !viewRef.filterQuery.isEmpty ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    .font(CurioTypography.toolbarIcon)
                    .foregroundStyle(!viewRef.filterQuery.isEmpty ? accentColor : .secondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .help("Filter Embedded Items")

            Button {
                var next = viewRef
                next.displayStyle = (viewRef.displayStyle == .table) ? .cards : .table
                onUpdateRef(next)
            } label: {
                Image(systemName: viewRef.displayStyle == .table ? "tablecells" : "rectangle.grid.1x2")
                    .font(CurioTypography.secondaryMetaMedium)
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .help("Switch between Table and Cards")

            Menu {
                blockMenuItems(
                    collectionID: collectionID,
                    collectionName: collectionName,
                    activeSavedViewID: activeSavedViewID,
                    availableSavedViews: availableSavedViews
                )
            } label: {
                Image(systemName: "ellipsis")
                    .font(CurioTypography.sectionHeader)
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private func savedViewSwitcherMenu(
        activeSavedViewID: UUID?,
        activeSavedViewName: String?,
        availableSavedViews: [CurioNoteEmbeddedViewSavedViewOption],
        rawAccent: Color,
        accentColor: Color
    ) -> some View {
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
                    .font(CurioTypography.badge)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(CurioTypography.badge)
                    .imageScale(.small)
            }
            .foregroundStyle(accentColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule(style: .continuous).fill(rawAccent.opacity(colorScheme == .dark ? 0.22 : 0.12)))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private var inlineFilterBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(CurioTypography.captionMetaMedium)
                .foregroundStyle(.secondary)
            TextField("Filter embedded items…", text: $filterDraft)
                .textFieldStyle(.plain)
                .font(CurioTypography.secondaryMeta)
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
                        .font(CurioTypography.captionMeta)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private var emptyRowsView: some View {
        HStack(spacing: 8) {
            Image(systemName: "tray")
                .font(CurioTypography.rowTitle)
                .foregroundStyle(.tertiary)
            Text(viewRef.filterQuery.isEmpty ? "No items in this view yet." : "No items match \"\(viewRef.filterQuery)\".")
                .font(CurioTypography.secondaryMeta)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
    }

    private func tableContent(
        columns: [CurioNoteEmbeddedViewColumn],
        rows: [CurioNoteEmbeddedViewRow],
        collectionIconName: String,
        rawAccent: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text("Title")
                    .font(CurioTypography.badge)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                ForEach(columns) { col in
                    Text(col.name)
                        .font(CurioTypography.badge)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(width: 122, alignment: .leading)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(colorScheme == .dark ? 0.04 : 0.02))

            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 {
                    Divider().opacity(0.35)
                }
                Button {
                    onOpenDocument(row.documentID)
                } label: {
                    HStack(spacing: 10) {
                        HStack(spacing: 6) {
                            if row.isFavorite {
                                Image(systemName: "star.fill")
                                    .font(CurioTypography.captionMeta)
                                    .imageScale(.small)
                                    .foregroundStyle(.yellow)
                            }
                            Text(row.title)
                                .font(CurioTypography.rowTitleSelected)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        ForEach(columns) { col in
                            let val = row.cellValues[col.id] ?? "—"
                            Text(val)
                                .font(CurioTypography.secondaryMeta)
                                .foregroundStyle(row.cellValues[col.id] == nil ? .tertiary : .secondary)
                                .lineLimit(1)
                                .frame(width: 122, alignment: .leading)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7.5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pointerStyle(.link)
            }
        }
    }

    private func cardsContent(
        rows: [CurioNoteEmbeddedViewRow],
        collectionIconName: String,
        rawAccent: Color,
        accentColor: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(rows) { row in
                Button {
                    onOpenDocument(row.documentID)
                } label: {
                    HStack(spacing: 10) {
                        if let media = row.thumbnailMedia {
                            VaultThumbnailImage(
                                mediaRef: media,
                                vault: store.mediaVault,
                                preferOriginal: false,
                                contentMode: .fill
                            )
                            .frame(width: 34, height: 34)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        } else {
                            ZStack {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(rawAccent.opacity(colorScheme == .dark ? 0.20 : 0.11))
                                    .frame(width: 34, height: 34)
                                Image(systemName: CurioCollectionIcons.outlineName(for: collectionIconName))
                                    .font(CurioTypography.rowTitleSemibold)
                                    .foregroundStyle(accentColor)
                            }
                        }

                        VStack(alignment: .leading, spacing: 2.5) {
                            HStack(spacing: 5) {
                                Text(row.title)
                                    .font(CurioTypography.rowTitleSemibold)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                if row.isFavorite {
                                    Image(systemName: "star.fill")
                                        .font(CurioTypography.captionMeta)
                                        .imageScale(.small)
                                        .foregroundStyle(.yellow)
                                }
                            }
                            if !row.fieldPreviews.isEmpty {
                                HStack(spacing: 6) {
                                    ForEach(row.fieldPreviews.prefix(2)) { chip in
                                        Text("\(chip.label): \(chip.valueText)")
                                            .font(CurioTypography.captionMeta)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                            }
                        }
                        Spacer(minLength: 4)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6.5)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.03))
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pointerStyle(.link)
            }
        }
        .padding(9)
    }

    private func footerMoreBar(
        collectionID: UUID,
        shownCount: Int,
        totalCount: Int,
        accentColor: Color
    ) -> some View {
        HStack {
            Text("Showing \(shownCount) of \(totalCount) items")
                .font(CurioTypography.captionMeta)
                .foregroundStyle(.secondary)
            Spacer()
            Button {
                onOpenCollection(collectionID)
            } label: {
                Text("Open Full Collection")
                    .font(CurioTypography.badge)
                    .foregroundStyle(accentColor)
            }
            .buttonStyle(.plain)
            .pointerStyle(.link)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color.primary.opacity(colorScheme == .dark ? 0.04 : 0.02))
    }

    @ViewBuilder
    private func blockMenuItems(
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

    private func lockedBlockBody(collectionID: UUID, collectionName: String) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.06))
                    .frame(width: 40, height: 40)
                Image(systemName: "lock.fill")
                    .font(CurioTypography.sheetTitle)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 2.5) {
                Text("Protected Collection View")
                    .font(CurioTypography.rowTitleSemibold)
                Text("Unlock \(collectionName) to display embedded items.")
                    .font(CurioTypography.secondaryMeta)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Button {
                onOpenCollection(collectionID)
            } label: {
                Text("Unlock")
                    .font(CurioTypography.sectionHeader)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background(Capsule(style: .continuous).fill(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.08)))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.04 : 0.025))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.09), lineWidth: 1)
        )
    }

    private func unavailableBlockBody(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(CurioTypography.icon(size: 16, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(CurioTypography.rowTitleSelected)
                    .foregroundStyle(.secondary)
                Text(subtitle)
                    .font(CurioTypography.secondaryMeta)
                    .foregroundStyle(.tertiary)
            }
            Spacer(minLength: 8)
            Button {
                onRemoveBlock()
            } label: {
                Image(systemName: "xmark")
                    .font(CurioTypography.badge)
                    .imageScale(.small)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.035 : 0.02))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}

// MARK: - 5. Step 4C: 1-Tap "Turn Note Selection into Collection Item" Sheet (macOS)

struct MacPromoteNoteSelectionSheet: View {
    @Bindable var store: WorkspaceStore
    let sourceNoteContainerID: UUID?
    let analysis: CurioNoteSelectionAnalysis
    var onPromoted: (CurioPromotedNoteDocumentResult, Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedCollectionID: UUID?
    @State private var itemTitle: String = ""
    @State private var bodyNotes: String = ""
    @State private var replacementMode: CurioNoteSelectionReplacementMode = .inlineLink
    @State private var openAfterCreating: Bool = false
    @State private var errorMessage: String?

    private var eligibleCollections: [CollectionSchema] {
        store.collections.filter { col in
            col.containerKind == .collection && store.isCollectionUnlocked(col)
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
        let colFields = store.coreStore.fields(for: col.id)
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
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack(spacing: 10) {
                Image(systemName: "doc.badge.plus")
                    .font(CurioTypography.sectionTitle)
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 32, height: 32)
                    .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text("Turn into Collection Item")
                        .font(CurioTypography.sheetTitle)
                    Text("Create a database item from this note excerpt and leave a live link behind.")
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            if eligibleCollections.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "folder.badge.plus")
                        .font(CurioTypography.heroIcon)
                        .foregroundStyle(.secondary)
                    Text("No Unlocked Collections Available")
                        .font(CurioTypography.cardTitle)
                    Text("Create or unlock a collection first to convert note lines into database items.")
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    // Destination Collection Picker
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Destination Collection")
                            .font(CurioTypography.sectionHeader)
                            .foregroundStyle(.secondary)

                        Menu {
                            ForEach(eligibleCollections) { col in
                                Button {
                                    selectedCollectionID = col.id
                                } label: {
                                    Label(col.name, systemImage: col.iconName)
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                if let col = activeCollection {
                                    Image(systemName: col.iconName)
                                        .font(CurioTypography.rowTitleSemibold)
                                        .foregroundStyle(
                                            Color.curioAccessibleForeground(
                                                hex: col.accentHex,
                                                colorScheme: colorScheme
                                            )
                                        )
                                    Text(col.name)
                                        .font(CurioTypography.rowTitleSelected)
                                        .foregroundStyle(.primary)
                                }
                                Spacer()
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(CurioTypography.badge)
                                    .imageScale(.small)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 11)
                            .frame(height: 32)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    // Primary Title Field
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Item Title")
                            .font(CurioTypography.sectionHeader)
                            .foregroundStyle(.secondary)

                        TextField("Item title", text: $itemTitle)
                            .textFieldStyle(.plain)
                            .font(CurioTypography.fieldValue)
                            .padding(.horizontal, 11)
                            .frame(height: 32)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                            )
                    }

                    // Auto-Matched Field Badges (when `Field: Value` lines match target schema)
                    if !matchedSchemaFields.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Auto-Mapped Fields")
                                .font(CurioTypography.sectionHeader)
                                .foregroundStyle(.secondary)

                            FlowLayoutChips(items: matchedSchemaFields)
                        }
                    }

                    // Optional Body / Notes Field
                    if !bodyNotes.isEmpty || !analysis.bodyNotes.isEmpty {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Additional Notes / Description")
                                .font(CurioTypography.sectionHeader)
                                .foregroundStyle(.secondary)

                            TextField("Optional notes…", text: $bodyNotes, axis: .vertical)
                                .textFieldStyle(.plain)
                                .font(CurioTypography.rowTitle)
                                .lineLimit(2...5)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                                )
                        }
                    }

                    // Replacement Style in Note
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Replace Selection in Note With")
                            .font(CurioTypography.sectionHeader)
                            .foregroundStyle(.secondary)

                        HStack(spacing: 6) {
                            ForEach(CurioNoteSelectionReplacementMode.allCases) { mode in
                                let isSelected = (replacementMode == mode)
                                Button {
                                    replacementMode = mode
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: mode.systemImage)
                                            .font(CurioTypography.badge)
                                        Text(mode.title)
                                            .font(CurioTypography.secondaryMetaMedium)
                                    }
                                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 30)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(
                                                isSelected
                                                    ? Color.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.13)
                                                    : Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.035)
                                            )
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Toggle("Open item after creating", isOn: $openAfterCreating)
                        .font(CurioTypography.rowTitle)
                        .toggleStyle(.checkbox)
                }
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(CurioTypography.secondaryMeta)
                    .foregroundStyle(.red)
            }

            HStack {
                Button("Cancel") {
                    dismiss()
                }
                .curioPillButton()

                Spacer()

                if let col = activeCollection {
                    Button("Create Item") {
                        createPromotedItem(in: col.id)
                    }
                    .curioPillButton(prominent: true)
                    .disabled(itemTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .curioFlexibleSheetFrame(idealWidth: 440, idealHeight: 460)
        .onAppear {
            if selectedCollectionID == nil {
                selectedCollectionID = eligibleCollections.first?.id
            }
            itemTitle = analysis.suggestedTitle
            bodyNotes = analysis.bodyNotes
        }
    }

    @ViewBuilder
    private func FlowLayoutChips(items: [(field: FieldDefinition, value: String)]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(items, id: \.field.id) { pair in
                    HStack(spacing: 4) {
                        Text(pair.field.name + ":")
                            .font(CurioTypography.badge)
                            .foregroundStyle(.secondary)
                        Text(pair.value)
                            .font(CurioTypography.captionMetaMedium)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.accentColor.opacity(colorScheme == .dark ? 0.16 : 0.10))
                    )
                }
            }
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
            store.invalidateCachedSidebarDocumentSnapshots()
            store.scheduleWidgetSnapshotRefresh()
            let shouldOpen = openAfterCreating
            dismiss()
            onPromoted(result, shouldOpen)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

