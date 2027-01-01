import CurioCore
import SwiftUI
import TipKit
import UIKit

// MARK: - MobileWorkspaceStore Home & Rediscover Helpers

extension MobileWorkspaceStore {
    public func openPadWorkspaceHome() {
        showingPadWorkspaceHome = true
        selectedTab = 0
        selectedDocumentID = nil
        collectionsNavPath.removeAll()
    }

    public func rediscoverSpotlightDocument(
        seedOffset: Int
    ) -> (document: DocumentRecord, collection: CollectionSchema)? {
        let unlockedCollections = collections.filter {
            $0.containerKind == .collection && isCollectionAccessible($0)
        }
        guard !unlockedCollections.isEmpty else { return nil }

        var candidates: [(DocumentRecord, CollectionSchema)] = []
        for col in unlockedCollections {
            let colFields = fields(for: col.id)
            for doc in documents(in: col.id) {
                let title = doc.primaryTitle(fields: colFields).trimmingCharacters(in: .whitespacesAndNewlines)
                if !title.isEmpty {
                    candidates.append((doc, col))
                }
            }
        }
        guard candidates.count >= 2 else { return candidates.first }

        let daySeed = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 1
        let index = abs(daySeed &+ seedOffset) % candidates.count
        return candidates[index]
    }
}

// MARK: - Shared Rediscover Spotlight Card (iPhone Home & iPad Workspace Home)

struct MobileRediscoverSpotlightCard: View {
    @Bindable var store: MobileWorkspaceStore
    let document: DocumentRecord
    let collection: CollectionSchema
    var fixedHeight: CGFloat? = nil
    let onShuffle: () -> Void
    let onOpen: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let colFields = store.fields(for: collection.id)
        let title = document.primaryTitle(fields: colFields)
        let subtitle: String = {
            if let subField = colFields.first(where: \.isSubtitle) {
                let s = store.displayString(for: subField, on: document).trimmingCharacters(in: .whitespacesAndNewlines)
                if !s.isEmpty { return s }
            }
            return ""
        }()
        let sparkleColor = Color.curioSystemIconColor(hex: CurioSemanticAccentHex.rediscover, colorScheme: colorScheme)
        let colAccent = Color.curioSystemIconColor(hex: collection.accentHex, colorScheme: colorScheme)

        VStack(alignment: .leading, spacing: CurioSpacing.sm) {
            HStack(spacing: CurioSpacing.xs) {
                Image(systemName: "sparkles")
                    .symbolVariant(.none)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(sparkleColor)

                Text("Rediscover")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(sparkleColor)

                Spacer(minLength: 6)

                Button(action: onShuffle) {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Show Another Entry")
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: CurioCollectionIcons.outlineName(for: collection.iconName))
                        .symbolVariant(.none)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(colAccent)

                    Text(collection.name)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            if fixedHeight != nil {
                Spacer(minLength: 4)
            }

            CurioMobileActionPill(
                title: "Open",
                systemImage: "arrow.up.right",
                style: .cardSecondary,
                compact: true,
                action: onOpen
            )
        }
        .padding(CurioSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: fixedHeight)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.06),
                    lineWidth: 0.5
                )
        )
    }
}

/// Calm iPhone Home section displaying a single "Rediscover" entry when unlocked collections have entries.
struct MobileHomeRediscoverSection: View {
    @Bindable var store: MobileWorkspaceStore

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var seedOffset: Int = 0

    var body: some View {
        let totalDocs = store.collections
            .filter { $0.containerKind == .collection && store.isCollectionAccessible($0) }
            .reduce(0) { $0 + store.documents(in: $1.id).count }

        if totalDocs >= 2, let spotlight = store.rediscoverSpotlightDocument(seedOffset: seedOffset) {
            Section {
                MobileRediscoverSpotlightCard(
                    store: store,
                    document: spotlight.document,
                    collection: spotlight.collection,
                    fixedHeight: nil,
                    onShuffle: {
                        CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                            seedOffset &+= 1
                        }
                    },
                    onOpen: {
                        CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                            store.collectionsNavPath.append(.document(spotlight.document.id))
                        }
                    }
                )
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
        }
    }
}

// MARK: - Compact Live Home Header Sync Status Icon & Settings Button

struct MobileHomeSyncStatusPillButton: View {
    @Bindable var store: MobileWorkspaceStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let syncStatusTip = CurioHomeSyncStatusTip()

    private var isHomeReadyForSyncTip: Bool {
        !store.showSyncHubSheet && !store.showSettingsSheet
    }

    var body: some View {
        let _ = store.syncStatusRevision
        let isSyncing = store.isSynchronizingInFlight
        let visualState = store.homeSyncVisualState
        let statusColor = visualState.iconColor(for: colorScheme)

        return Button {
            if CurioHomeSyncStatusTip.hasUsedSyncService {
                CurioTipKitCoordinator.markHomeSyncStatusTipDismissed()
            }
            store.openSyncHubModal()
        } label: {
            Image(systemName: visualState.symbolName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(statusColor)
                .symbolEffect(
                    .rotate.byLayer,
                    options: .repeating,
                    isActive: isSyncing && !reduceMotion
                )
        }
        .help(store.homeSyncStatusTooltip)
        .popoverTip(syncStatusTip, arrowEdge: .top)
        .contextMenu {
            Section {
                Label(store.homeSyncStatusSummaryTitle, systemImage: visualState.symbolName)
                Text(store.homeSyncStatusDetailText)
            }
            if store.hasLinkedSyncPeers {
                Button {
                    Task {
                        await store.synchronizeLinkedDevicesNow()
                    }
                } label: {
                    Label(isSyncing ? "Syncing…" : "Sync Now", systemImage: "arrow.triangle.2.circlepath")
                }
                .disabled(isSyncing)
            }
            Button {
                store.openSyncHubModal()
            } label: {
                Label("Open Sync Settings", systemImage: "qrcode")
            }
        }
        .accessibilityIdentifier("curio.home.syncStatusPill")
        .accessibilityLabel("Sync Status, \(store.homeSyncStatusSummaryTitle)")
        .accessibilityValue(store.homeSyncStatusDetailText)
        .onAppear {
            CurioTipKitCoordinator.setHomeSyncTipSurfaceReady(isHomeReadyForSyncTip)
        }
        .onDisappear {
            CurioTipKitCoordinator.setHomeSyncTipSurfaceReady(false)
        }
        .onChange(of: store.showSyncHubSheet) { _, _ in
            CurioTipKitCoordinator.setHomeSyncTipSurfaceReady(isHomeReadyForSyncTip)
        }
        .onChange(of: store.showSettingsSheet) { _, _ in
            CurioTipKitCoordinator.setHomeSyncTipSurfaceReady(isHomeReadyForSyncTip)
        }
    }
}

struct MobileHomeSettingsButton: View {
    @Bindable var store: MobileWorkspaceStore

    var body: some View {
        Button {
            store.openSettingsModal()
        } label: {
            Image(systemName: "gearshape")
                .font(.subheadline.weight(.medium))
        }
        .accessibilityIdentifier("curio.home.settingsButton")
        .accessibilityLabel("Settings")
    }
}

// MARK: - Dedicated iPad Workspace Home Canvas

struct PadWorkspaceHomeView: View {
    @Bindable var store: MobileWorkspaceStore
    let onNewCollection: () -> Void
    let onNewDocumentInCollection: (UUID) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var rediscoverSeedOffset: Int = 0
    @State private var showCollectionDestinationSheet: Bool = false
    @State private var showWorkspaceMapSheet: Bool = false
    @State private var showWorkspaceGallerySheet: Bool = false
    @State private var containerWidth: CGFloat = 820

    var body: some View {
        let unlockedCollections = store.collections.filter {
            $0.containerKind == .collection && store.isCollectionAccessible($0)
        }
        let galleryItems = MobileWorkspaceMediaAndMapResolver.collectAllGalleryItems(in: store)
        let pinSummary = MobileWorkspaceMediaAndMapResolver.collectWorkspacePins(in: store)
        let hasFeaturedVisual = !galleryItems.isEmpty || !pinSummary.entries.isEmpty
        let spotlight = store.rediscoverSpotlightDocument(seedOffset: rediscoverSeedOffset)

        ScrollView {
            VStack(alignment: .leading, spacing: CurioSpacing.lg) {
                if hasFeaturedVisual || spotlight != nil {
                    heroAndSpotlightRow(
                        galleryItems: galleryItems,
                        pinSummary: pinSummary,
                        spotlight: spotlight
                    )
                }

                quickActionPillsBar(unlockedCollections: unlockedCollections)

                padPinnedAndRecentOverviewSection

                collectionsBentoGridSection
            }
            .padding(.horizontal, CurioSpacing.lg)
            .padding(.top, CurioSpacing.sm)
            .padding(.bottom, CurioSpacing.xl)
            .frame(maxWidth: 1080, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Home")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                MobileHomeSyncStatusPillButton(store: store)
                MobileHomeSettingsButton(store: store)
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            if newWidth > 120, abs(newWidth - containerWidth) > 1 {
                containerWidth = newWidth
            }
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
                openDocumentFromPadHome(docID)
            }
        }
        .sheet(isPresented: $showWorkspaceGallerySheet) {
            MobileWorkspaceImageGallerySheet(store: store) { docID in
                openDocumentFromPadHome(docID)
            }
        }
    }

    private func openDocumentFromPadHome(_ docID: UUID) {
        guard let doc = store.documentsByID[docID] else { return }
        CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
            store.showingPadWorkspaceHome = false
            store.selectedTab = 0
            store.selectedCollectionID = doc.collectionID
            store.selectedDocumentID = docID
        }
    }

    // MARK: - Two-Row (3×2) Larger Quick-Action Grid Beneath Image/Map

    private func quickActionPillsBar(unlockedCollections: [CollectionSchema]) -> some View {
        let hasCollections = !unlockedCollections.isEmpty
        let useHorizontalTiles = true
        let columnCount = containerWidth < 560 ? 2 : 3
        let columns = Array(
            repeating: GridItem(.flexible(minimum: 140), spacing: 10),
            count: columnCount
        )

        return LazyVGrid(columns: columns, spacing: 10) {
            CurioMobileHomeQuickActionTile(
                title: hasCollections ? "New Entry" : "Collection",
                systemImage: hasCollections ? "doc.badge.plus" : "folder.badge.plus",
                accentHex: CurioSemanticAccentHex.catalog,
                horizontalLayout: useHorizontalTiles,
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
                horizontalLayout: useHorizontalTiles,
                accessibilityLabel: "New Quick Note",
                accessibilityIdentifier: "homeQuickCapture.note"
            ) {
                CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                    store.showingPadWorkspaceHome = false
                    _ = store.createAndOpenNewNote(
                        in: store.quickNotesCollection?.id,
                        isSplitView: true
                    )
                }
            }

            CurioMobileHomeQuickActionTile(
                title: "Scan Barcode",
                systemImage: "barcode.viewfinder",
                accentHex: CurioSemanticAccentHex.barcodeStudio,
                horizontalLayout: useHorizontalTiles,
                accessibilityLabel: "Scan Barcode",
                accessibilityIdentifier: "homeQuickCapture.scan"
            ) {
                store.openBarcodeStudio(tab: .scan)
            }

            CurioMobileHomeQuickActionTile(
                title: "Create Barcode",
                systemImage: "qrcode",
                accentHex: CurioSemanticAccentHex.createBarcode,
                horizontalLayout: useHorizontalTiles,
                accessibilityLabel: "Create Barcode",
                accessibilityIdentifier: "homeQuickCapture.createBarcode"
            ) {
                store.openBarcodeStudio(tab: .generate)
            }

            CurioMobileHomeQuickActionTile(
                title: "Maps",
                systemImage: "map",
                accentHex: CurioSemanticAccentHex.maps,
                horizontalLayout: useHorizontalTiles,
                accessibilityLabel: "Open Workspace Map",
                accessibilityIdentifier: "homeQuickCapture.maps"
            ) {
                showWorkspaceMapSheet = true
            }

            CurioMobileHomeQuickActionTile(
                title: "Gallery",
                systemImage: "photo.on.rectangle.angled",
                accentHex: CurioSemanticAccentHex.gallery,
                horizontalLayout: useHorizontalTiles,
                accessibilityLabel: "Open Image Gallery",
                accessibilityIdentifier: "homeQuickCapture.gallery"
            ) {
                showWorkspaceGallerySheet = true
            }
        }
    }

    // MARK: - Featured Visual Card + Rediscover Spotlight Card

    @ViewBuilder
    private func heroAndSpotlightRow(
        galleryItems: [MobileWorkspaceGalleryMediaItem],
        pinSummary: (title: String, accentHex: String, entries: [CurioCollectionPinEntry]),
        spotlight: (document: DocumentRecord, collection: CollectionSchema)?
    ) -> some View {
        let hasFeaturedVisual = !galleryItems.isEmpty || !pinSummary.entries.isEmpty
        let sideBySide = hasFeaturedVisual && spotlight != nil && containerWidth >= 660

        if sideBySide, let spotlight {
            HStack(alignment: .top, spacing: CurioSpacing.md) {
                MobileHomeFeaturedVisualCard(
                    store: store,
                    galleryItems: galleryItems,
                    pinTitle: pinSummary.title,
                    pinAccentHex: pinSummary.accentHex,
                    pinEntries: pinSummary.entries,
                    onOpenGallery: { showWorkspaceGallerySheet = true },
                    onOpenMap: { showWorkspaceMapSheet = true }
                )
                .frame(maxWidth: .infinity)

                MobileRediscoverSpotlightCard(
                    store: store,
                    document: spotlight.document,
                    collection: spotlight.collection,
                    fixedHeight: 236,
                    onShuffle: {
                        CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                            rediscoverSeedOffset &+= 1
                        }
                    },
                    onOpen: {
                        openDocumentFromPadHome(spotlight.document.id)
                    }
                )
                .frame(width: min(336, max(264, containerWidth * 0.36)))
            }
        } else {
            VStack(alignment: .leading, spacing: CurioSpacing.md) {
                if hasFeaturedVisual {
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

                if let spotlight {
                    MobileRediscoverSpotlightCard(
                        store: store,
                        document: spotlight.document,
                        collection: spotlight.collection,
                        fixedHeight: nil,
                        onShuffle: {
                            CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                                rediscoverSeedOffset &+= 1
                            }
                        },
                        onOpen: {
                            openDocumentFromPadHome(spotlight.document.id)
                        }
                    )
                }
            }
        }
    }

    // MARK: - Responsive Visual Collections Bento Grid

    private var collectionsBentoGridSection: some View {
        let rootCols = store.rootCollections
        let columns = [
            GridItem(.adaptive(minimum: 224, maximum: 330), spacing: CurioSpacing.md, alignment: .top)
        ]

        return VStack(alignment: .leading, spacing: CurioSpacing.sm) {
            HStack {
                Text("Collections")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                CurioMobileActionPill(
                    title: "New",
                    systemImage: "plus",
                    style: .cardSecondary,
                    compact: true,
                    action: onNewCollection
                )
            }

            if rootCols.isEmpty {
                VStack(alignment: .leading, spacing: CurioSpacing.xs) {
                    Text("No Collections Yet")
                        .font(.headline)
                    Text("Create a collection to start organizing documents, places, and media.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(CurioSpacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                )
            } else {
                LazyVGrid(columns: columns, spacing: CurioSpacing.md) {
                    ForEach(rootCols) { col in
                        PadHomeCollectionBentoCard(store: store, collection: col) {
                            CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                                store.showingPadWorkspaceHome = false
                                store.selectedTab = 0
                                store.selectedCollectionID = col.id
                                store.selectedDocumentID = store.documents(in: col.id).first?.id
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Pinned & Recent Workspace Activity Overview (iPadOS)

    private var padRecentUnlockedDocuments: [DocumentRecord] {
        let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        let unlockedColIDs = Set(
            store.collections
                .filter { store.isCollectionAccessible($0) && ($0.containerKind != .webClips || !isOffline) }
                .map(\.id)
        )
        guard !unlockedColIDs.isEmpty else { return [] }
        return Array(
            store.documentsByID.values
                .filter { unlockedColIDs.contains($0.collectionID) }
                .sorted(by: { (lhs: DocumentRecord, rhs: DocumentRecord) -> Bool in
                    if lhs.updatedAt != rhs.updatedAt {
                        return lhs.updatedAt > rhs.updatedAt
                    }
                    return lhs.id.uuidString < rhs.id.uuidString
                })
                .prefix(5)
        )
    }

    @ViewBuilder
    private var padPinnedAndRecentOverviewSection: some View {
        let allPins = store.pinnedDocuments
        let pinned = Array(allPins.prefix(5))
        let recents = padRecentUnlockedDocuments
        if !pinned.isEmpty || !recents.isEmpty {
            let sideBySide = containerWidth >= 660 && !pinned.isEmpty && !recents.isEmpty
            if sideBySide {
                HStack(alignment: .top, spacing: CurioSpacing.md) {
                    padHomeActivityColumnCard(
                        title: "Pinned",
                        symbol: "pin",
                        accentHex: CurioSemanticAccentHex.pinned,
                        docs: pinned,
                        trailingActionTitle: allPins.count > 5 ? "See All" : nil,
                        onTrailingAction: {
                            CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                                store.showingPadWorkspaceHome = false
                                store.selectedTab = CurioMobileTab.padAllPinned
                            }
                        }
                    )
                    padHomeActivityColumnCard(
                        title: "Recent",
                        symbol: "clock",
                        accentHex: CurioSemanticAccentHex.recent,
                        docs: recents,
                        trailingActionTitle: nil,
                        onTrailingAction: nil
                    )
                }
            } else {
                VStack(alignment: .leading, spacing: CurioSpacing.md) {
                    if !pinned.isEmpty {
                        padHomeActivityColumnCard(
                            title: "Pinned",
                            symbol: "pin",
                            accentHex: CurioSemanticAccentHex.pinned,
                            docs: pinned,
                            trailingActionTitle: allPins.count > 5 ? "See All" : nil,
                            onTrailingAction: {
                                CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                                    store.showingPadWorkspaceHome = false
                                    store.selectedTab = CurioMobileTab.padAllPinned
                                }
                            }
                        )
                    }
                    if !recents.isEmpty {
                        padHomeActivityColumnCard(
                            title: "Recent",
                            symbol: "clock",
                            accentHex: CurioSemanticAccentHex.recent,
                            docs: recents,
                            trailingActionTitle: nil,
                            onTrailingAction: nil
                        )
                    }
                }
            }
        }
    }

    private func padHomeActivityColumnCard(
        title: String,
        symbol: String,
        accentHex: String,
        docs: [DocumentRecord],
        trailingActionTitle: String?,
        onTrailingAction: (() -> Void)?
    ) -> some View {
        let headerIconColor = Color.curioSystemIconColor(hex: accentHex, colorScheme: colorScheme)
        return VStack(alignment: .leading, spacing: CurioSpacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: symbol)
                    .symbolVariant(.none)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(headerIconColor)

                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                if let trailingActionTitle, let onTrailingAction {
                    Button(trailingActionTitle, action: onTrailingAction)
                        .buttonStyle(.plain)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.accentColor)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                ForEach(docs) { doc in
                    let col = store.collections.first(where: { $0.id == doc.collectionID })
                    let fields = store.fields(for: doc.collectionID)
                    let docTitle: String = {
                        if col?.containerKind.isNoteContainer == true {
                            let noteTitle = store.coreStore.readNotePayload(for: doc).title.trimmingCharacters(in: .whitespacesAndNewlines)
                            return noteTitle.isEmpty ? "Untitled Note" : noteTitle
                        }
                        return doc.primaryTitle(fields: fields)
                    }()

                    Button {
                        openDocumentFromPadHome(doc.id)
                    } label: {
                        HStack(spacing: 10) {
                            CurioMobileBadgeIcon(
                                systemName: CurioCollectionIcons.outlineName(for: col?.iconName ?? "doc.text"),
                                colorHex: col?.accentHex ?? "#007AFF",
                                size: 24
                            )
                            .symbolVariant(.none)

                            Text(docTitle)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            Spacer(minLength: 8)

                            if let colName = col?.name {
                                Text(colName)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .padding(.vertical, 5)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                }
            }
        }
        .padding(CurioSpacing.md)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }
}

private struct PadHomeCollectionBentoCard: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let accessible = store.isCollectionAccessible(collection)
        let accent = Color.curioSystemIconColor(hex: collection.accentHex, colorScheme: colorScheme)
        let count = store.documents(in: collection.id).count
        let subCount = store.subcollections(of: collection.id).count
        let captionText: String? = {
            if !accessible { return "Locked" }
            if subCount > 0 {
                return subCount == 1 ? "1 subcollection" : "\(subCount) subcollections"
            }
            return nil
        }()

        Button(action: action) {
            VStack(alignment: .leading, spacing: CurioSpacing.md) {
                HStack(alignment: .center) {
                    Image(systemName: CurioCollectionIcons.outlineName(for: collection.iconName))
                        .symbolVariant(.none)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(accent)

                    Spacer(minLength: 8)

                    if accessible {
                        Text("\(count)")
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    } else {
                        Image(systemName: "lock")
                            .symbolVariant(.none)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(collection.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if let captionText {
                        Text(captionText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .padding(CurioSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.06),
                        lineWidth: 0.5
                    )
            )
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
    }
}

// MARK: - Inline Collection Dashboard View Mode (iPhone & iPad)

struct MobileInlineCollectionDashboardPane: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    let docs: [DocumentRecord]
    let fields: [FieldDefinition]
    let showQuickFilterBar: Bool
    var onRequestNewSavedView: () -> Void

    var body: some View {
        let _ = (showQuickFilterBar, onRequestNewSavedView)
        VStack(alignment: .leading, spacing: 0) {
            MobileOptionalInlineTourHeader(store: store, collectionID: collection.id)

            MobileInlineChartsView(
                store: store,
                collection: collection,
                docs: docs,
                fields: fields,
                showsInlineDashboardChrome: true
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(.systemGroupedBackground))
    }
}

#if DEBUG
@MainActor
private func makeMobileStep5PreviewStore() -> MobileWorkspaceStore {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("curio-mobile-step5-preview-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    guard let store = try? MobileWorkspaceStore(storageRootURL: dir, secretStore: InMemorySecretStore()) else {
        fatalError("Preview MobileWorkspaceStore failed to initialize")
    }

    let subs = store.createCollection(
        blueprint: BuiltInTemplates.subscriptionsTemplate,
        name: "Subscriptions",
        iconName: "creditcard",
        accentHex: "#FF9500",
        parentID: nil,
        isLocked: false,
        localOnly: false,
        autoFillEnabled: false,
        catalogCategory: .generalWiki,
        groupingMode: .dividers,
        itemSingularName: "Subscription",
        itemPluralName: "Subscriptions"
    )

    let books = store.createCollection(
        blueprint: BuiltInTemplates.booksTemplate,
        name: "Reading List",
        iconName: "book.closed",
        accentHex: "#007AFF",
        parentID: nil,
        isLocked: false,
        localOnly: false,
        autoFillEnabled: false,
        catalogCategory: .books,
        groupingMode: .dividers
    )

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

    if let subs {
        let sFields = store.fields(for: subs.id)
        let serviceField = sFields.first { $0.name == "Service" }
        let amountField = sFields.first { $0.name == "Amount" }
        let durationField = sFields.first { $0.name == "Duration" }
        let yearlyField = sFields.first { $0.name == "Yearly expense" }

        let sampleSubs: [(String, Double, String)] = [
            ("Apple One Premier", 37.95, "Month"),
            ("Linear Workspace", 14.00, "Month"),
            ("Raycast Pro", 96.00, "Year"),
            ("Cloudflare Domains", 42.00, "Year")
        ]
        for entry in sampleSubs {
            var doc = DocumentRecord(collectionID: subs.id)
            if let serviceField { doc.values[serviceField.id] = .text(entry.0) }
            if let amountField { doc.values[amountField.id] = .decimal(entry.1) }
            if let durationField { doc.values[durationField.id] = .select(entry.2) }
            _ = store.saveDocument(doc, isNew: true)
        }
        if var refreshed = store.collections.first(where: { $0.id == subs.id }), let yearlyField {
            refreshed.summaryEntries = [
                CollectionSummaryEntry(title: "Yearly", fieldID: yearlyField.id, function: .sum)
            ]
            store.updateCollection(refreshed)
        }
        store.selectedCollectionID = subs.id
    }

    if let books {
        let bFields = store.fields(for: books.id)
        let titleF = bFields.first { $0.kind == .text }
        for bookTitle in ["The Creative Act", "Designing Data-Intensive Applications", "Invisible Cities"] {
            var doc = DocumentRecord(collectionID: books.id)
            if let titleF { doc.values[titleF.id] = .text(bookTitle) }
            _ = store.saveDocument(doc, isNew: true)
        }
    }

    if let places {
        let pFields = store.fields(for: places.id)
        let titleF = pFields.first { $0.kind == .text }
        let addrF = pFields.first { $0.kind == .address }
        let sampleMedia = makeMobileStep5LandscapeMedia(in: store)
        let samplePlaces: [(String, String, Double, Double)] = [
            ("Blue Bottle Kiyosumi", "1-4-8 Hirano, Koto City, Tokyo", 35.6780, 139.7990),
            ("Tsutaya Books Daikanyama", "17-5 Sarugakucho, Shibuya, Tokyo", 35.6489, 139.6996),
            ("Arashiyama Bamboo Grove", "Ukyo Ward, Kyoto", 35.0169, 135.6713)
        ]
        for (idx, entry) in samplePlaces.enumerated() {
            var doc = DocumentRecord(collectionID: places.id)
            if let titleF { doc.values[titleF.id] = .text(entry.0) }
            if let addrF {
                doc.values[addrF.id] = .address(
                    AddressFieldValue(address: entry.1, label: entry.0, latitude: entry.2, longitude: entry.3)
                )
            }
            if idx == 0, let sampleMedia {
                doc.coverBanner = sampleMedia
            }
            _ = store.saveDocument(doc, isNew: true)
        }
    }

    return store
}

@MainActor
private func makeMobileStep5LandscapeMedia(in store: MobileWorkspaceStore) -> MediaReference? {
    let size = CGSize(width: 960, height: 480)
    let renderer = UIGraphicsImageRenderer(size: size)
    let image = renderer.image { ctx in
        let cg = ctx.cgContext
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let skyColors = [
            UIColor(red: 0.14, green: 0.22, blue: 0.42, alpha: 1.0).cgColor,
            UIColor(red: 0.45, green: 0.34, blue: 0.54, alpha: 1.0).cgColor,
            UIColor(red: 0.92, green: 0.57, blue: 0.42, alpha: 1.0).cgColor
        ] as CFArray
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: skyColors, locations: [0.0, 0.52, 1.0]) {
            cg.drawLinearGradient(
                gradient,
                start: .zero,
                end: CGPoint(x: 0, y: size.height),
                options: []
            )
        }
        cg.setFillColor(UIColor(red: 0.98, green: 0.85, blue: 0.65, alpha: 0.88).cgColor)
        cg.fillEllipse(in: CGRect(x: 640, y: 110, width: 92, height: 92))

        let ridge = UIBezierPath()
        ridge.move(to: CGPoint(x: 0, y: size.height))
        ridge.addLine(to: CGPoint(x: 0, y: 315))
        ridge.addCurve(
            to: CGPoint(x: 520, y: 270),
            controlPoint1: CGPoint(x: 180, y: 240),
            controlPoint2: CGPoint(x: 350, y: 330)
        )
        ridge.addCurve(
            to: CGPoint(x: size.width, y: 305),
            controlPoint1: CGPoint(x: 690, y: 220),
            controlPoint2: CGPoint(x: 830, y: 275)
        )
        ridge.addLine(to: CGPoint(x: size.width, y: size.height))
        ridge.close()
        UIColor(red: 0.12, green: 0.14, blue: 0.23, alpha: 0.95).setFill()
        ridge.fill()
    }
    guard let png = image.pngData() else { return nil }
    return try? store.mediaVault.ingestImageData(
        png,
        originalFilename: "kiyosumi_step5_preview.png",
        stripMetadata: false
    )
}

#Preview("iOS Inline Collection Dashboard") {
    let store = makeMobileStep5PreviewStore()
    let col = store.collections.first(where: { $0.name == "Subscriptions" }) ?? store.collections[0]
    let docs = store.documents(in: col.id)
    let fields = store.fields(for: col.id)
    NavigationStack {
        MobileInlineCollectionDashboardPane(
            store: store,
            collection: col,
            docs: docs,
            fields: fields,
            showQuickFilterBar: true,
            onRequestNewSavedView: {}
        )
        .navigationTitle(col.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview("iPad Workspace Home") {
    let store = makeMobileStep5PreviewStore()
    NavigationStack {
        PadWorkspaceHomeView(
            store: store,
            onNewCollection: {},
            onNewDocumentInCollection: { _ in }
        )
    }
}
#endif

// MARK: - Isolated Root Feedback Overlays (Avoid Invalidating CurioiOSRootView.body)

struct MobileRootToastOverlay: View {
    let store: MobileWorkspaceStore
    let bottomPadding: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let feedback = store.transientFeedback
        ZStack(alignment: .bottom) {
            if let toast = feedback.toastMessage {
                HStack(spacing: 10) {
                    Text(toast)
                        .font(.footnote.weight(.semibold))
                    if feedback.showUndoDeleteToast && !store.undoDeletedStack.isEmpty {
                        Button("Undo") {
                            store.undoLastDelete()
                        }
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Color.accentColor)
                    }
                }
                .padding(.horizontal, CurioSpacing.md)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
                .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
                .padding(.bottom, bottomPadding)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.14) : .snappy(duration: 0.22, extraBounce: 0), value: feedback.toastMessage)
    }
}

struct MobileRootGlassNoticeOverlay: View {
    let store: MobileWorkspaceStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let feedback = store.transientFeedback
        ZStack {
            if let glassNotice = feedback.centerGlassNotice {
                MobileCenterLiquidGlassNoticeOverlay(notice: glassNotice) {
                    withAnimation(reduceMotion ? .easeOut(duration: 0.14) : .snappy(duration: 0.22, extraBounce: 0)) {
                        if feedback.centerGlassNotice?.id == glassNotice.id {
                            feedback.centerGlassNotice = nil
                        }
                    }
                }
                .transition(reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.14) : .snappy(duration: 0.24, extraBounce: 0), value: feedback.centerGlassNotice)
    }
}
