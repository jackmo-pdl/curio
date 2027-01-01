import CurioCore
import SwiftUI

// MARK: - iPhone Home Quick-Capture Strip & Visual Collection Bento Grid (Apple HIG Minimalist Layout)

enum MobileHomeCollectionsLayoutMode: String, CaseIterable {
    case bento
    case list
}

private struct MobileHomeTileButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1.0)
            .opacity(configuration.isPressed ? 0.86 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Content-hugging Apple HIG `Capsule` pill button matching macOS `.curioGlassButton(shape: .capsule)`.
/// Explicitly renders both SF Symbol icon and single-line label so `List` row `LabelStyle` never strips icons.
struct CurioMobileActionPill: View {
    enum Style {
        case prominent(accentHex: String)
        case cardSecondary
        case canvasTintedIcon(accentHex: String)
    }

    let title: String
    let systemImage: String
    let style: Style
    var compact: Bool = false
    var accessibilityLabel: String? = nil
    var accessibilityIdentifier: String? = nil
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: compact ? 4.5 : 6) {
                pillIcon
                Text(title)
                    .font(labelFont)
                    .foregroundStyle(isProminent ? Color.white : Color.primary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, compact ? 10 : 13)
            .padding(.vertical, compact ? 7 : 7.5)
            .background(pillBackground, in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(pillBorderColor, lineWidth: 0.75)
            )
            .padding(.vertical, 2)
            .contentShape(Capsule())
        }
        .buttonStyle(MobileHomeTileButtonStyle())
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(accessibilityLabel ?? title)
        .modifier(OptionalAccessibilityIdentifierModifier(identifier: accessibilityIdentifier))
    }

    private var labelFont: Font {
        if compact {
            return .caption.weight(.semibold)
        }
        return isProminent ? .footnote.weight(.semibold) : .footnote.weight(.medium)
    }

    private var isProminent: Bool {
        if case .prominent = style { return true }
        return false
    }

    @ViewBuilder
    private var pillIcon: some View {
        switch style {
        case .prominent:
            Image(systemName: systemImage)
                .symbolVariant(.none)
                .font(compact ? .caption.weight(.semibold) : .footnote.weight(.semibold))
                .foregroundStyle(Color.white)
        case .cardSecondary:
            Image(systemName: systemImage)
                .symbolVariant(.none)
                .font(compact ? .caption.weight(.medium) : .footnote.weight(.medium))
                .foregroundStyle(Color.primary)
        case .canvasTintedIcon(let accentHex):
            CurioMobileBadgeIcon(
                systemName: systemImage,
                colorHex: accentHex,
                size: compact ? 15 : 18
            )
            .symbolVariant(.none)
        }
    }

    private var pillBackground: Color {
        switch style {
        case .prominent(let accentHex):
            return Color(hex: accentHex)
        case .cardSecondary:
            return colorScheme == .dark
                ? Color.white.opacity(0.10)
                : Color(uiColor: .tertiarySystemFill)
        case .canvasTintedIcon:
            return Color(uiColor: .secondarySystemGroupedBackground)
        }
    }

    private var pillBorderColor: Color {
        switch style {
        case .prominent:
            return Color.white.opacity(0.20)
        case .cardSecondary:
            return Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.09)
        case .canvasTintedIcon:
            return Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06)
        }
    }
}

private struct OptionalAccessibilityIdentifierModifier: ViewModifier {
    let identifier: String?

    func body(content: Content) -> some View {
        if let identifier {
            content.accessibilityIdentifier(identifier)
        } else {
            content
        }
    }
}

/// Spacious Apple HIG quick-action tile used in the 3×2 two-row grid beneath the Home Featured Image/Map card.
struct CurioMobileHomeQuickActionTile: View {
    let title: String
    let systemImage: String
    let accentHex: String
    var horizontalLayout: Bool = true
    var accessibilityLabel: String? = nil
    var accessibilityIdentifier: String? = nil
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: action) {
            Group {
                if horizontalLayout {
                    HStack(spacing: 11) {
                        CurioMobileBadgeIcon(systemName: systemImage, colorHex: accentHex, size: 32)
                            .symbolVariant(.none)

                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)

                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 13)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                } else {
                    VStack(spacing: 7) {
                        CurioMobileBadgeIcon(systemName: systemImage, colorHex: accentHex, size: 32)
                            .symbolVariant(.none)

                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 74)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.06),
                        lineWidth: 0.75
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(MobileHomeTileButtonStyle())
        .accessibilityLabel(accessibilityLabel ?? title)
        .modifier(OptionalAccessibilityIdentifierModifier(identifier: accessibilityIdentifier))
    }
}

/// Top Featured Visual Card (Image or Multi-Pin Map) + 2×3 HIG horizontal quick-action grid on iPhone Home.
struct MobileHomeQuickCaptureSection: View {
    @Bindable var store: MobileWorkspaceStore
    var onNewCollection: () -> Void
    var onNewDocumentInCollection: (UUID) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var showCollectionDestinationSheet: Bool = false
    @State private var showWorkspaceMapSheet: Bool = false
    @State private var showWorkspaceGallerySheet: Bool = false

    private var gridColumns: [GridItem] {
        let columnCount = dynamicTypeSize.isAccessibilitySize ? 1 : 2
        return Array(
            repeating: GridItem(.flexible(minimum: 132), spacing: 10),
            count: columnCount
        )
    }

    var body: some View {
        let unlockedCollections = store.collections.filter {
            $0.containerKind == .collection && store.isCollectionAccessible($0)
        }
        let galleryItems = MobileWorkspaceMediaAndMapResolver.collectAllGalleryItems(in: store)
        let pinSummary = MobileWorkspaceMediaAndMapResolver.collectWorkspacePins(in: store)

        Section {
            VStack(alignment: .leading, spacing: CurioSpacing.sm) {
                if !galleryItems.isEmpty || !pinSummary.entries.isEmpty {
                    MobileHomeFeaturedVisualCard(
                        store: store,
                        galleryItems: galleryItems,
                        pinTitle: pinSummary.title,
                        pinAccentHex: pinSummary.accentHex,
                        pinEntries: pinSummary.entries,
                        onOpenGallery: { showWorkspaceGallerySheet = true },
                        onOpenMap: { showWorkspaceMapSheet = true }
                    )
                }

                LazyVGrid(columns: gridColumns, spacing: 9) {
                    quickCaptureButtons(unlockedCollections: unlockedCollections)
                }
            }
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 4, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
        .sheet(isPresented: $showCollectionDestinationSheet) {
            MobileCollectionDestinationSheet(
                store: store,
                navigationTitle: "Select Collection",
                onCreateCollection: onNewCollection
            ) { selectedCol in
                onNewDocumentInCollection(selectedCol.id)
            }
        }
        .sheet(isPresented: $showWorkspaceMapSheet) {
            MobileWorkspaceMapSheet(store: store) { docID in
                openDocumentFromHomeUtility(docID)
            }
        }
        .sheet(isPresented: $showWorkspaceGallerySheet) {
            MobileWorkspaceImageGallerySheet(store: store) { docID in
                openDocumentFromHomeUtility(docID)
            }
        }
    }

    private func openDocumentFromHomeUtility(_ docID: UUID) {
        if let doc = store.documentsByID[docID] {
            store.selectedCollectionID = doc.collectionID
        }
        store.selectedDocumentID = docID
        store.collectionsNavPath.append(.document(docID))
    }

    @ViewBuilder
    private func quickCaptureButtons(unlockedCollections: [CollectionSchema]) -> some View {
        let hasCollections = !unlockedCollections.isEmpty

        CurioMobileHomeQuickActionTile(
            title: hasCollections ? "New Entry" : "Collection",
            systemImage: hasCollections ? "doc.badge.plus" : "folder.badge.plus",
            accentHex: CurioSemanticAccentHex.catalog,
            accessibilityLabel: hasCollections ? "New Document" : "New Collection",
            accessibilityIdentifier: "homeQuickCapture.newDocument"
        ) {
            if unlockedCollections.isEmpty {
                onNewCollection()
            } else if unlockedCollections.count == 1, let single = unlockedCollections.first {
                onNewDocumentInCollection(single.id)
            } else {
                showCollectionDestinationSheet = true
            }
        }

        CurioMobileHomeQuickActionTile(
            title: "New Note",
            systemImage: "square.and.pencil",
            accentHex: CurioSemanticAccentHex.quickNotes,
            accessibilityLabel: "New Quick Note",
            accessibilityIdentifier: "homeQuickCapture.note"
        ) {
            _ = store.createAndOpenNewNote(
                in: store.quickNotesCollection?.id,
                isSplitView: false
            )
        }

        CurioMobileHomeQuickActionTile(
            title: "Scan Barcode",
            systemImage: "barcode.viewfinder",
            accentHex: CurioSemanticAccentHex.barcodeStudio,
            accessibilityLabel: "Scan Barcode",
            accessibilityIdentifier: "homeQuickCapture.scan"
        ) {
            store.openBarcodeStudio(tab: .scan)
        }

        CurioMobileHomeQuickActionTile(
            title: "Create Barcode",
            systemImage: "qrcode",
            accentHex: CurioSemanticAccentHex.createBarcode,
            accessibilityLabel: "Create Barcode",
            accessibilityIdentifier: "homeQuickCapture.createBarcode"
        ) {
            store.openBarcodeStudio(tab: .generate)
        }

        CurioMobileHomeQuickActionTile(
            title: "Maps",
            systemImage: "map",
            accentHex: CurioSemanticAccentHex.maps,
            accessibilityLabel: "Open Workspace Map",
            accessibilityIdentifier: "homeQuickCapture.maps"
        ) {
            showWorkspaceMapSheet = true
        }

        CurioMobileHomeQuickActionTile(
            title: "Gallery",
            systemImage: "photo.on.rectangle.angled",
            accentHex: CurioSemanticAccentHex.gallery,
            accessibilityLabel: "Open Image Gallery",
            accessibilityIdentifier: "homeQuickCapture.gallery"
        ) {
            showWorkspaceGallerySheet = true
        }
    }
}

/// Visual 2-column Bento grid (with instant 1-tap toggle to classic indented List) for Collections on iPhone Home.
struct MobileHomeCollectionsBentoSection: View {
    @Bindable var store: MobileWorkspaceStore
    @Binding var isExpanded: Bool
    var onNewCollection: () -> Void
    var onNewSubcollection: (UUID) -> Void
    var onEditCollection: (CollectionSchema) -> Void
    var onNewDocumentInCollection: (UUID) -> Void
    var onManageFields: (UUID) -> Void

    @AppStorage("curio.mobile.homeCollectionsLayout") private var rawLayoutMode: String = MobileHomeCollectionsLayoutMode.bento.rawValue
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var bentoIconSize: CGFloat = 24

    private var layoutMode: MobileHomeCollectionsLayoutMode {
        MobileHomeCollectionsLayoutMode(rawValue: rawLayoutMode) ?? .bento
    }

    private var bentoColumns: [GridItem] {
        if dynamicTypeSize.isAccessibilitySize {
            return [GridItem(.flexible(minimum: 200), spacing: 10)]
        }
        return [
            GridItem(.flexible(minimum: 130), spacing: 10),
            GridItem(.flexible(minimum: 130), spacing: 10)
        ]
    }

    var body: some View {
        let roots = store.rootCollections

        Section {
            if isExpanded {
                if roots.isEmpty {
                    emptyCollectionsPromptCard
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                } else if layoutMode == .bento {
                    LazyVGrid(columns: bentoColumns, spacing: 10) {
                        ForEach(roots) { col in
                            collectionBentoCard(col)
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                } else {
                    ForEach(roots) { col in
                        collectionListRow(col, indent: 0)
                        ForEach(store.subcollections(of: col.id)) { sub in
                            collectionListRow(sub, indent: 18)
                        }
                    }
                }
            }
        } header: {
            HStack(spacing: CurioSpacing.xs) {
                CurioMobileCollapsibleSectionHeader("Collections", isExpanded: $isExpanded)

                Spacer(minLength: 8)

                if store.isTutorialStepActive(.makeCollection) {
                    Button(action: onNewCollection) {
                        Label("New", systemImage: "plus")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.blue, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                if isExpanded && !roots.isEmpty {
                    Button {
                        let next: MobileHomeCollectionsLayoutMode = (layoutMode == .bento) ? .list : .bento
                        rawLayoutMode = next.rawValue
                    } label: {
                        Image(systemName: layoutMode == .bento ? "list.bullet" : "square.grid.2x2")
                            .symbolVariant(.none)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 32, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(layoutMode == .bento ? "Show as List" : "Show as Grid")
                }
            }
        }
        .textCase(nil)
    }

    // MARK: - Empty State Prompt

    private var emptyCollectionsPromptCard: some View {
        Button(action: onNewCollection) {
            HStack(spacing: CurioSpacing.sm) {
                CurioMobileBadgeIcon(
                    systemName: "folder.badge.plus",
                    colorHex: CurioSemanticAccentHex.catalog,
                    size: 28
                )
                .symbolVariant(.none)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Create a Collection")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text("Start from a template or build your own")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                CurioAppleDisclosureChevron()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(
                Color(uiColor: .secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05),
                        lineWidth: 0.75
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(MobileHomeTileButtonStyle())
    }

    // MARK: - Visual Bento Card

    private func collectionBentoCard(_ col: CollectionSchema) -> some View {
        let accessible = store.isCollectionAccessible(col)
        let docs = store.documents(in: col.id)
        let count = docs.count
        let subtitle = resolvedBentoSubtitle(for: col, accessible: accessible, documents: docs)

        return Button {
            store.collectionsNavPath.append(.collection(col.id))
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 6) {
                    if col.showsIcon && !col.iconName.isEmpty {
                        CurioMobileBadgeIcon(
                            systemName: CurioCollectionIcons.outlineName(for: col.iconName),
                            colorHex: col.accentHex,
                            size: min(max(bentoIconSize, 22), 34)
                        )
                        .symbolVariant(.none)
                    }

                    Spacer(minLength: 4)

                    HStack(spacing: 5) {
                        if col.isLocked {
                            CurioVaultPadlockIcon(
                                isUnlocked: accessible,
                                failedAttemptCount: store.passphraseFailureRevision
                            )
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        }

                        if !col.isLocked || accessible {
                            Text("\(count)")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.primary)
                                .monospacedDigit()
                                .lineLimit(1)
                        }
                    }
                }

                Spacer(minLength: 10)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(col.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        if col.localOnly {
                            Image(systemName: "iphone.slash")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
            .background(
                Color(uiColor: .secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05),
                        lineWidth: 0.75
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(MobileHomeTileButtonStyle())
        .hoverEffect(.highlight)
        .accessibilityIdentifier("collectionRow.\(col.name)")
        .contextMenu {
            collectionContextMenu(for: col, accessible: accessible)
        }
    }

    private func resolvedBentoSubtitle(
        for col: CollectionSchema,
        accessible: Bool,
        documents: [DocumentRecord]
    ) -> String? {
        if col.isLocked && !accessible {
            return "Locked"
        }

        let subCount = store.subcollections(of: col.id).count
        if !documents.isEmpty && !col.summaryEntries.isEmpty {
            let resolvedMetrics = MobileCollectionBentoMetricsResolver.resolve(
                store: store,
                collection: col,
                documents: documents
            )
            if let primaryMetric = resolvedMetrics.first(where: { $0.id != "item-count" && !$0.value.isEmpty }) {
                return "\(primaryMetric.label) \(primaryMetric.value)"
            }
        }

        if subCount > 0 {
            return "\(subCount) \(subCount == 1 ? "subcollection" : "subcollections")"
        }

        return nil
    }

    // MARK: - Classic Indented List Row

    @ViewBuilder
    private func collectionListRow(_ col: CollectionSchema, indent: CGFloat) -> some View {
        let accessible = store.isCollectionAccessible(col)
        let count = store.documents(in: col.id).count

        Button {
            store.collectionsNavPath.append(.collection(col.id))
        } label: {
            HStack(spacing: 11) {
                if col.showsIcon && !col.iconName.isEmpty {
                    CurioMobileBadgeIcon(
                        systemName: CurioCollectionIcons.outlineName(for: col.iconName),
                        colorHex: col.accentHex,
                        size: 28
                    )
                    .symbolVariant(.none)
                }

                HStack(spacing: 6) {
                    Text(col.name)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if col.localOnly {
                        Image(systemName: "iphone.slash")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 8)

                if col.isLocked {
                    CurioVaultPadlockIcon(isUnlocked: accessible, failedAttemptCount: store.passphraseFailureRevision)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if !col.isLocked || accessible {
                    Text("\(count)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                CurioAppleDisclosureChevron()
            }
            .padding(.vertical, 1)
            .padding(.leading, 2 + indent)
            .contentShape(Rectangle())
        }
        .buttonStyle(CurioMobileInteractiveRowButtonStyle())
        .listRowInsets(EdgeInsets(top: 7, leading: 14, bottom: 7, trailing: 14))
        .hoverEffect(.highlight)
        .accessibilityIdentifier("collectionRow.\(col.name)")
        .contextMenu {
            collectionContextMenu(for: col, accessible: accessible)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                store.requestDeleteCollectionConfirmation(col.id)
            } label: {
                Label("Delete", systemImage: "trash")
            }
            .tint(.red)

            Button {
                onEditCollection(col)
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            .tint(.blue)
        }
    }

    // MARK: - Shared Context Menu

    @ViewBuilder
    private func collectionContextMenu(for col: CollectionSchema, accessible: Bool) -> some View {
        Button {
            if accessible {
                onNewDocumentInCollection(col.id)
            } else {
                store.requestUnlockCollection(col)
            }
        } label: {
            Label("New Document", systemImage: "doc.badge.plus")
        }

        Button {
            onNewSubcollection(col.id)
        } label: {
            Label("New Sub-collection", systemImage: "folder.badge.plus")
        }

        Divider()

        Button {
            onEditCollection(col)
        } label: {
            Label("Edit Collection", systemImage: "pencil")
        }

        Button {
            if accessible {
                onManageFields(col.id)
            } else {
                store.requestUnlockCollection(col)
            }
        } label: {
            Label("Fields", systemImage: "slider.horizontal.3")
        }

        Menu {
            Button {
                var copy = col
                copy.shortcutsPolicy = .allowed
                store.updateCollection(copy)
            } label: {
                if col.shortcutsPolicy == .allowed {
                    Label("Allowed", systemImage: "checkmark")
                } else {
                    Text("Allowed")
                }
            }

            Button {
                var copy = col
                copy.shortcutsPolicy = .requireBiometrics
                store.updateCollection(copy)
            } label: {
                if col.shortcutsPolicy == .requireBiometrics {
                    Label("Require Face ID", systemImage: "checkmark")
                } else {
                    Text("Require Face ID")
                }
            }

            Button {
                var copy = col
                copy.shortcutsPolicy = .disabled
                store.updateCollection(copy)
            } label: {
                if col.shortcutsPolicy == .disabled {
                    Label("Hidden", systemImage: "checkmark")
                } else {
                    Text("Hidden")
                }
            }
        } label: {
            Label("Shortcuts Access", systemImage: "sparkles.rectangle.stack")
        }

        Button {
            if col.isLocked {
                if accessible {
                    store.lockCollectionSession(col.id)
                    store.showToast("Locked \"\(col.name)\"")
                } else {
                    store.requestUnlockCollection(col)
                }
            } else {
                var copy = col
                copy.isLocked = true
                store.updateCollection(copy)
            }
        } label: {
            if col.isLocked && !accessible {
                Label("Unlock", systemImage: "lock.open.fill")
            } else {
                Label("Lock", systemImage: "lock.fill")
            }
        }

        Divider()

        Button(role: .destructive) {
            store.requestDeleteCollectionConfirmation(col.id)
        } label: {
            Label("Delete Collection…", systemImage: "trash")
        }
    }
}

// MARK: - Live Previews

#if DEBUG
@MainActor
private func makeMobileHomeBentoPreviewStore() -> MobileWorkspaceStore {
    let previewDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("CurioMobileHomeBentoPreview-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: previewDir, withIntermediateDirectories: true)
    let store = (try? MobileWorkspaceStore(storageRootURL: previewDir, secretStore: InMemorySecretStore()))
        ?? MobileWorkspaceStore.shared

    for existing in store.rootCollections {
        store.deleteCollection(existing.id)
    }

    let subs = store.createCollection(
        blueprint: BuiltInTemplates.subscriptionsTemplate,
        name: "Subscriptions",
        iconName: "creditcard",
        accentHex: "#007AFF",
        parentID: nil,
        isLocked: false,
        localOnly: false,
        autoFillEnabled: false,
        catalogCategory: .generalWiki,
        groupingMode: .dividers,
        itemSingularName: "Subscription",
        itemPluralName: "Subscriptions"
    ) ?? CollectionSchema(name: "Subscriptions", iconName: "creditcard")

    _ = store.createCollection(
        blueprint: BuiltInTemplates.subscriptionsTemplate,
        name: "Creative Tools",
        iconName: "sparkles",
        accentHex: "#5856D6",
        parentID: subs.id,
        isLocked: false,
        localOnly: false,
        autoFillEnabled: false,
        catalogCategory: .generalWiki,
        groupingMode: .dividers
    )

    let subsFields = store.fields(for: subs.id)
    let serviceField = subsFields.first { $0.name == "Service" }
    let amountField = subsFields.first { $0.name == "Amount" }
    let durationField = subsFields.first { $0.name == "Duration" }
    let yearlyField = subsFields.first { $0.name == "Yearly expense" }

    for (name, amount, period, pinned) in [
        ("Apple One Premier", 37.95, "Month", true),
        ("Linear Workspace", 14.00, "Month", false),
        ("Raycast Pro", 96.00, "Year", false),
        ("Cloudflare Domains", 42.00, "Year", false)
    ] {
        var doc = DocumentRecord(collectionID: subs.id, isFavorite: pinned)
        if let serviceField { doc.values[serviceField.id] = .text(name) }
        if let amountField { doc.values[amountField.id] = .decimal(amount) }
        if let durationField { doc.values[durationField.id] = .select(period) }
        _ = store.saveDocument(doc, isNew: true)
    }

    if var refreshed = store.collections.first(where: { $0.id == subs.id }), let yearlyField {
        refreshed.summaryEntries = [
            CollectionSummaryEntry(title: "Yearly", fieldID: yearlyField.id, function: .sum)
        ]
        store.updateCollection(refreshed)
    }

    let books = store.createCollection(
        blueprint: BuiltInTemplates.booksTemplate,
        name: "Reading List",
        iconName: "book.closed",
        accentHex: "#FF9500",
        parentID: nil,
        isLocked: false,
        localOnly: false,
        autoFillEnabled: false,
        catalogCategory: .books,
        groupingMode: .dividers
    )
    if let books {
        let bFields = store.fields(for: books.id)
        let titleF = bFields.first { $0.kind == .text }
        for bookTitle in ["The Creative Act", "Designing Data-Intensive Applications", "Build"] {
            var doc = DocumentRecord(collectionID: books.id, isFavorite: bookTitle == "The Creative Act")
            if let titleF { doc.values[titleF.id] = .text(bookTitle) }
            _ = store.saveDocument(doc, isNew: true)
        }
    }

    let places = store.createCollection(
        blueprint: BuiltInTemplates.placesTemplate,
        name: "Saved Places",
        iconName: "mappin.and.ellipse",
        accentHex: "#34C759",
        parentID: nil,
        isLocked: false,
        localOnly: false,
        autoFillEnabled: false,
        catalogCategory: .generalWiki,
        groupingMode: .dividers
    )
    if let places {
        let pFields = store.fields(for: places.id)
        let titleF = pFields.first { $0.kind == .text }
        let imageF = pFields.first { $0.kind == .image }
        let addrF = pFields.first { $0.kind == .address }
        let sampleMediaRef = makePreviewFeaturedLandscapeMedia(in: store)

        let samplePlaces: [(String, String, Double, Double, Bool)] = [
            ("Blue Bottle Coffee Kiyosumi", "1-4-8平野, Koto City, Tokyo", 35.6780, 139.7990, true),
            ("Kinokuniya Books Shinjuku", "3-17-7 Shinjuku, Tokyo", 35.6918, 139.7031, false),
            ("Arashiyama Bamboo Grove", "Sagaogurayama, Ukyo Ward, Kyoto", 35.0169, 135.6713, false)
        ]

        for (placeName, street, lat, lon, attachImage) in samplePlaces {
            var doc = DocumentRecord(collectionID: places.id)
            if let titleF { doc.values[titleF.id] = .text(placeName) }
            if let addrF {
                doc.values[addrF.id] = .address(
                    AddressFieldValue(
                        address: street,
                        label: placeName,
                        latitude: lat,
                        longitude: lon
                    )
                )
            }
            if attachImage, let sampleMediaRef {
                if let imageF {
                    doc.values[imageF.id] = .media(sampleMediaRef)
                } else {
                    doc.coverBanner = sampleMediaRef
                }
            }
            _ = store.saveDocument(doc, isNew: true)
        }
    }

    _ = store.createCollection(
        blueprint: BuiltInTemplates.tripsTemplate,
        name: "Personal Vault",
        iconName: "lock.shield",
        accentHex: "#5856D6",
        parentID: nil,
        isLocked: true,
        localOnly: true,
        autoFillEnabled: false,
        catalogCategory: .generalWiki,
        groupingMode: .dividers
    )

    return store
}

@MainActor
private func makePreviewFeaturedLandscapeMedia(in store: MobileWorkspaceStore) -> MediaReference? {
    let size = CGSize(width: 960, height: 480)
    let renderer = UIGraphicsImageRenderer(size: size)
    let img = renderer.image { ctx in
        let cg = ctx.cgContext
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let skyColors = [
            UIColor(red: 0.14, green: 0.22, blue: 0.42, alpha: 1.0).cgColor,
            UIColor(red: 0.48, green: 0.34, blue: 0.52, alpha: 1.0).cgColor,
            UIColor(red: 0.91, green: 0.58, blue: 0.43, alpha: 1.0).cgColor
        ] as CFArray
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: skyColors, locations: [0.0, 0.55, 1.0]) {
            cg.drawLinearGradient(
                gradient,
                start: .zero,
                end: CGPoint(x: 0, y: size.height),
                options: []
            )
        }

        cg.setFillColor(UIColor(red: 0.98, green: 0.84, blue: 0.64, alpha: 0.85).cgColor)
        cg.fillEllipse(in: CGRect(x: 640, y: 95, width: 96, height: 96))

        let backRidge = UIBezierPath()
        backRidge.move(to: CGPoint(x: 0, y: 340))
        backRidge.addCurve(
            to: CGPoint(x: 520, y: 270),
            controlPoint1: CGPoint(x: 170, y: 230),
            controlPoint2: CGPoint(x: 350, y: 325)
        )
        backRidge.addCurve(
            to: CGPoint(x: size.width, y: 300),
            controlPoint1: CGPoint(x: 680, y: 220),
            controlPoint2: CGPoint(x: 820, y: 260)
        )
        backRidge.addLine(to: CGPoint(x: size.width, y: size.height))
        backRidge.addLine(to: CGPoint(x: 0, y: size.height))
        backRidge.close()
        UIColor(red: 0.20, green: 0.21, blue: 0.34, alpha: 0.88).setFill()
        backRidge.fill()

        let frontRidge = UIBezierPath()
        frontRidge.move(to: CGPoint(x: 0, y: 390))
        frontRidge.addCurve(
            to: CGPoint(x: 460, y: 335),
            controlPoint1: CGPoint(x: 160, y: 330),
            controlPoint2: CGPoint(x: 310, y: 380)
        )
        frontRidge.addCurve(
            to: CGPoint(x: size.width, y: 365),
            controlPoint1: CGPoint(x: 640, y: 290),
            controlPoint2: CGPoint(x: 810, y: 345)
        )
        frontRidge.addLine(to: CGPoint(x: size.width, y: size.height))
        frontRidge.addLine(to: CGPoint(x: 0, y: size.height))
        frontRidge.close()
        UIColor(red: 0.11, green: 0.13, blue: 0.22, alpha: 1.0).setFill()
        frontRidge.fill()
    }

    guard let pngData = img.pngData() else { return nil }
    return try? store.mediaVault.ingestImageData(
        pngData,
        originalFilename: "kiyosumi_dusk.png",
        stripMetadata: false
    )
}

#Preview("iPhone Home Bento Collections") {
    let store = makeMobileHomeBentoPreviewStore()
    MobileCollectionsRootView(store: store)
}
#endif
