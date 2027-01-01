import AppKit
import CurioCore
import MapKit
import SwiftUI
import TipKit

// MARK: - WorkspaceStore Home & Rediscover Helpers

extension MainWorkspaceView {
    var sidebarLinkedDevicesShortcutRow: some View {
        let peerCount = store.linkedSyncPeerCount
        let isSyncing = store.isRunningSyncNow

        return Button {
            CurioFocusHelper.resignActiveTextInput()
            store.openLinkedDevicesSheet()
        } label: {
            HStack(spacing: 8) {
                sidebarLeadingGlyph(
                    symbol: "arrow.triangle.2.circlepath",
                    accent: Color.curioSystemIconColor(
                        hex: peerCount > 0 ? "#34C759" : CurioSemanticAccentHex.catalog,
                        colorScheme: colorScheme
                    ),
                    isSelectedAndKey: false,
                    isContainerRow: true
                )

                Text("Device Sync")
                    .font(CurioTypography.rowTitle)
                    .foregroundStyle(.primary)
                    .curioSmoothFadeTruncation(fadeLength: 22)

                Spacer(minLength: 4)

                if isSyncing {
                    ProgressView()
                        .controlSize(.mini)
                } else if peerCount > 0 {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Color(hex: "#34C759"))
                            .frame(width: 6, height: 6)
                        if store.sidebarSettings.showItemCounts {
                            Text("\(peerCount)")
                                .font(CurioTypography.secondaryMeta)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(.leading, 13)
            .padding(.trailing, 12)
            .padding(.vertical, 7.5)
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .curioSidebarRowStyle(isSelected: false, isWindowActive: showsActiveSidebarSelection, cornerRadius: 9)
        .help(store.syncToolbarHelpText)
    }
}

private struct MacHomeQuickActionTile: View {
    let title: String
    let systemImage: String
    let accentHex: String
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering: Bool = false

    var body: some View {
        let iconColor = Color.curioSystemIconColor(hex: accentHex, colorScheme: colorScheme)

        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .symbolVariant(.none)
                    .font(CurioTypography.icon(size: 16, weight: .semibold))
                    .foregroundStyle(iconColor)
                    .frame(width: 24, height: 24)

                Text(title)
                    .font(CurioTypography.rowTitleSemibold)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        colorScheme == .dark
                            ? Color.white.opacity(isHovering ? 0.08 : 0.045)
                            : Color(nsColor: .controlBackgroundColor).opacity(isHovering ? 1.0 : 0.88)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        isHovering
                            ? iconColor.opacity(colorScheme == .dark ? 0.45 : 0.35)
                            : Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.08),
                        lineWidth: 0.75
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(FluidInteractiveCardStyle())
        .onHover { hovering in
            isHovering = hovering
        }
    }
}

struct MacWorkspaceHomeHeaderControls: View {
    @Bindable var store: WorkspaceStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHoveringSyncPill: Bool = false
    @State private var isHoveringSettings: Bool = false
    private let syncStatusTip = CurioHomeSyncStatusTip()

    private var isHomeReadyForSyncTip: Bool {
        store.showingWorkspaceHome && !store.showLinkedDevicesSheet && !store.hasActiveModalSheet
    }

    var body: some View {
        let _ = store.syncStatusRevision
        let isSyncing = store.isRunningSyncNow
        let visualState = store.homeSyncVisualState
        let statusColor = visualState.iconColor(for: colorScheme)

        return HStack(spacing: CurioTopBarMetrics.interGroupSpacing) {
            Button {
                CurioFocusHelper.resignActiveTextInput()
                if CurioHomeSyncStatusTip.hasUsedSyncService {
                    CurioTipKitCoordinator.markHomeSyncStatusTipDismissed()
                }
                store.openLinkedDevicesSheet()
            } label: {
                Image(systemName: visualState.symbolName)
                    .font(CurioTypography.toolbarIcon)
                    .foregroundStyle(statusColor)
                    .symbolEffect(
                        .rotate.byLayer,
                        options: .repeating,
                        isActive: isSyncing && !reduceMotion
                    )
                    .frame(width: CurioTopBarMetrics.controlHeight, height: CurioTopBarMetrics.controlHeight)
                    .background {
                        if isHoveringSyncPill || store.showLinkedDevicesSheet {
                            Circle()
                                .fill(Color.primary.opacity(store.showLinkedDevicesSheet ? 0.12 : 0.06))
                        }
                    }
                    .curioLiquidGlassCircle(interactive: true)
            }
            .buttonStyle(.plain)
            .onHover { isHoveringSyncPill = $0 }
            .help(store.homeSyncStatusTooltip)
            .popoverTip(syncStatusTip, arrowEdge: .top)
            .accessibilityLabel("Sync Status, \(store.homeSyncStatusSummaryTitle)")
            .accessibilityValue(store.homeSyncStatusDetailText)
            .background(CurioToolbarIdentifierProbe(id: "curio.home.syncStatusPill"))
            .onAppear {
                CurioTipKitCoordinator.setHomeSyncTipSurfaceReady(isHomeReadyForSyncTip)
            }
            .onDisappear {
                CurioTipKitCoordinator.setHomeSyncTipSurfaceReady(false)
            }
            .onChange(of: store.showLinkedDevicesSheet) { _, _ in
                CurioTipKitCoordinator.setHomeSyncTipSurfaceReady(isHomeReadyForSyncTip)
            }
            .onChange(of: store.showingWorkspaceHome) { _, _ in
                CurioTipKitCoordinator.setHomeSyncTipSurfaceReady(isHomeReadyForSyncTip)
            }

            Button {
                CurioFocusHelper.resignActiveTextInput()
                store.settingsInitialSubpage = nil
                store.showAppSettingsSheet = true
            } label: {
                Image(systemName: "gearshape")
                    .font(CurioTypography.toolbarIcon)
                    .foregroundStyle(.primary)
                    .frame(width: CurioTopBarMetrics.controlHeight, height: CurioTopBarMetrics.controlHeight)
                    .background {
                        if isHoveringSettings || store.showAppSettingsSheet {
                            Circle()
                                .fill(Color.primary.opacity(store.showAppSettingsSheet ? 0.12 : 0.06))
                        }
                    }
                    .curioLiquidGlassCircle(interactive: true)
            }
            .buttonStyle(.plain)
            .onHover { isHoveringSettings = $0 }
            .help("Settings (⌘,)")
            .accessibilityLabel("Settings")
            .background(CurioToolbarIdentifierProbe(id: "curio.home.settingsButton"))
        }
    }
}

extension WorkspaceStore {
    public func openWorkspaceHome() {
        inlineDocumentEditSession = nil
        showingWorkspaceHome = true
        showingFavoritesOnly = false
        selectedSavedViewID = nil
        isMultiSelectMode = false
        activeIndexFilter = nil
        activeQuickSearchToken = nil
        isViewingDocumentFromGallery = false
        isInspectorVisible = false
        searchQuery = ""
        CurioTrackpadSwipeManager.shared.cancelAndCloseAllRows()
    }

    public func rediscoverSpotlightDocument(seedOffset: Int) -> (document: DocumentRecord, collection: CollectionSchema)? {
        let unlockedCols = collections.filter {
            $0.containerKind == .collection && isCollectionUnlocked($0)
        }
        guard !unlockedCols.isEmpty else { return nil }
        let unlockedByID = Dictionary(uniqueKeysWithValues: unlockedCols.map { ($0.id, $0) })

        let candidates: [(DocumentRecord, CollectionSchema)] = orderedDocumentIDs.compactMap { docID in
            guard let doc = documentsByID[docID],
                  let col = unlockedByID[doc.collectionID] else { return nil }
            let fields = fieldsByCollection[col.id] ?? []
            let title = doc.primaryTitle(fields: fields).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return nil }
            return (doc, col)
        }
        guard !candidates.isEmpty else { return nil }

        let daySeed = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 1
        let index = abs(daySeed &+ seedOffset) % candidates.count
        return candidates[index]
    }
}

// MARK: - Mac Workspace Media & Map Aggregator

struct MacWorkspaceGalleryMediaItem: Identifiable, Equatable {
    let id: String
    let documentID: UUID
    let documentTitle: String
    let collectionID: UUID
    let collectionName: String
    let collectionIconName: String
    let collectionAccentHex: String
    let mediaRef: MediaReference

    static func == (lhs: MacWorkspaceGalleryMediaItem, rhs: MacWorkspaceGalleryMediaItem) -> Bool {
        lhs.id == rhs.id
    }
}

@MainActor
enum MacWorkspaceMediaAndMapResolver {
    static func collectAllGalleryItems(in store: WorkspaceStore) -> [MacWorkspaceGalleryMediaItem] {
        var results: [MacWorkspaceGalleryMediaItem] = []
        let unlockedCollections = store.collections.filter {
            $0.containerKind == .collection && store.isCollectionUnlocked($0)
        }
        guard !unlockedCollections.isEmpty else { return [] }
        let collectionsByID = Dictionary(uniqueKeysWithValues: unlockedCollections.map { ($0.id, $0) })

        for docID in store.orderedDocumentIDs {
            guard let doc = store.documentsByID[docID],
                  let col = collectionsByID[doc.collectionID] else { continue }
            let fields = store.fieldsByCollection[col.id] ?? []
            let docTitle = doc.primaryTitle(fields: fields)
            var seenSHAs = Set<String>()

            if let banner = doc.coverBanner, seenSHAs.insert(banner.sha256).inserted {
                results.append(
                    MacWorkspaceGalleryMediaItem(
                        id: "\(doc.id.uuidString)-banner-\(banner.sha256)",
                        documentID: doc.id,
                        documentTitle: docTitle,
                        collectionID: col.id,
                        collectionName: col.name,
                        collectionIconName: col.iconName,
                        collectionAccentHex: col.accentHex,
                        mediaRef: banner
                    )
                )
            }

            for field in fields {
                guard let val = doc.values[field.id] else { continue }
                switch field.kind {
                case .image:
                    if case .media(let ref) = val, seenSHAs.insert(ref.sha256).inserted {
                        results.append(
                            MacWorkspaceGalleryMediaItem(
                                id: "\(doc.id.uuidString)-\(field.id.uuidString)-\(ref.sha256)",
                                documentID: doc.id,
                                documentTitle: docTitle,
                                collectionID: col.id,
                                collectionName: col.name,
                                collectionIconName: col.iconName,
                                collectionAccentHex: col.accentHex,
                                mediaRef: ref
                            )
                        )
                    }
                case .group:
                    guard (field.configuration.groupItemKind ?? .text) == .image,
                          case .group(let items) = val else { continue }
                    for (idx, item) in items.enumerated() {
                        if case .media(let ref) = item, seenSHAs.insert(ref.sha256).inserted {
                            results.append(
                                MacWorkspaceGalleryMediaItem(
                                    id: "\(doc.id.uuidString)-\(field.id.uuidString)-\(idx)-\(ref.sha256)",
                                    documentID: doc.id,
                                    documentTitle: docTitle,
                                    collectionID: col.id,
                                    collectionName: col.name,
                                    collectionIconName: col.iconName,
                                    collectionAccentHex: col.accentHex,
                                    mediaRef: ref
                                )
                            )
                        }
                    }
                default:
                    continue
                }
            }
        }
        return results
    }

    static func collectWorkspacePins(
        in store: WorkspaceStore
    ) -> (title: String, accentHex: String, entries: [CurioCollectionPinEntry]) {
        let unlockedCollections = store.collections.filter {
            $0.containerKind == .collection && store.isCollectionUnlocked($0)
        }
        guard !unlockedCollections.isEmpty else {
            return ("All Places", CurioSemanticAccentHex.spreadsheets, [])
        }
        let unlockedIDs = Set(unlockedCollections.map(\.id))
        var docsByCollection: [UUID: [DocumentRecord]] = [:]
        for id in store.orderedDocumentIDs {
            guard let d = store.documentsByID[id], unlockedIDs.contains(d.collectionID) else { continue }
            docsByCollection[d.collectionID, default: []].append(d)
        }

        var allEntries: [CurioCollectionPinEntry] = []
        var contributingCollections: [CollectionSchema] = []

        for col in unlockedCollections {
            guard let docs = docsByCollection[col.id], !docs.isEmpty else { continue }
            let fields = store.fieldsByCollection[col.id] ?? []
            let entries = CurioCollectionMapResolver.collectPinEntries(
                documents: docs,
                fields: fields
            )
            if !entries.isEmpty {
                contributingCollections.append(col)
                allEntries.append(contentsOf: entries)
            }
        }

        if contributingCollections.count == 1, let single = contributingCollections.first {
            return (single.name, single.accentHex, allEntries)
        }
        return ("All Places", CurioSemanticAccentHex.spreadsheets, allEntries)
    }
}

private final class MacWorkspaceHomeMemoBox {
    var mediaKey: String = ""
    var galleryItems: [MacWorkspaceGalleryMediaItem] = []
    var pinSummary: (title: String, accentHex: String, entries: [CurioCollectionPinEntry]) = ("All Places", CurioSemanticAccentHex.spreadsheets, [])
}

// MARK: - Dedicated macOS Workspace Home Canvas

enum MacHomeFeaturedVisualMode: String {
    case image
    case map
}

struct MacWorkspaceHomeView: View {
    @Bindable var store: WorkspaceStore

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @AppStorage("curio.mac.homeFeaturedVisualMode") private var preferredVisualModeRaw: String = MacHomeFeaturedVisualMode.image.rawValue
    @State private var rediscoverSeedOffset: Int = 0
    @State private var showWorkspaceMapSheet: Bool = false
    @State private var showWorkspaceGallerySheet: Bool = false
    @State private var showNewEntryCollectionPopover: Bool = false
    @State private var containerWidth: CGFloat = 860
    @State private var homeMemo = MacWorkspaceHomeMemoBox()

    var body: some View {
        let unlockedCollections = store.collections.filter {
            $0.containerKind == .collection && store.isCollectionUnlocked($0)
        }
        let mediaKey = "\(store.coreStore.dataRevision):\(unlockedCollections.map(\.id.uuidString).joined(separator: ","))"
        let (galleryItems, pinSummary): ([MacWorkspaceGalleryMediaItem], (title: String, accentHex: String, entries: [CurioCollectionPinEntry])) = {
            if homeMemo.mediaKey == mediaKey {
                return (homeMemo.galleryItems, homeMemo.pinSummary)
            }
            let items = MacWorkspaceMediaAndMapResolver.collectAllGalleryItems(in: store)
            let pins = MacWorkspaceMediaAndMapResolver.collectWorkspacePins(in: store)
            homeMemo.mediaKey = mediaKey
            homeMemo.galleryItems = items
            homeMemo.pinSummary = pins
            return (items, pins)
        }()
        let hasFeaturedVisual = !galleryItems.isEmpty || !pinSummary.entries.isEmpty
        let spotlight = store.rediscoverSpotlightDocument(seedOffset: rediscoverSeedOffset)

        VStack(spacing: 0) {
            Color.clear
                .frame(height: CurioTopBarMetrics.height)
                .allowsHitTesting(false)

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    MacPinnedHomeGettingStartedTipBanner(store: store)

                    if hasFeaturedVisual || spotlight != nil {
                        heroAndRediscoverSection(
                            galleryItems: galleryItems,
                            pinSummary: pinSummary,
                            spotlight: spotlight
                        )
                    }

                    quickActionsPillRow(unlockedCollections: unlockedCollections)

                    pinnedAndRecentOverviewSection

                    collectionsBentoSection
                }
                .padding(.horizontal, 24)
                .padding(.top, 14)
                .padding(.bottom, 32)
                .frame(maxWidth: 1040, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .top)
            }
            .curioFluidScroll(edgeBlurLength: 24)
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newW in
            if newW > 120, abs(newW - containerWidth) > 1 {
                containerWidth = newW
            }
        }
        .sheet(isPresented: $showWorkspaceMapSheet) {
            CurioCollectionFullMapSheet(
                collectionName: pinSummary.title,
                accentHex: pinSummary.accentHex,
                entries: pinSummary.entries,
                onSelectDocument: { docID in
                    showWorkspaceMapSheet = false
                    openDocumentFromHome(docID)
                },
                onPersistResolvedCoordinates: { docID, fieldID, lat, lon in
                    guard let doc = store.documentsByID[docID] else { return }
                    var addr = AddressFieldValue.from(doc.values[fieldID])
                    guard !addr.hasValidCoordinates, !addr.isEmpty else { return }
                    addr.latitude = lat
                    addr.longitude = lon
                    store.updateDocumentValue(docID: docID, fieldID: fieldID, value: .address(addr))
                }
            )
        }
        .sheet(isPresented: $showWorkspaceGallerySheet) {
            MacWorkspaceImageGallerySheet(store: store, items: galleryItems) { docID in
                showWorkspaceGallerySheet = false
                openDocumentFromHome(docID)
            }
        }
    }

    private func openDocumentFromHome(_ docID: UUID) {
        guard let doc = store.documentsByID[docID] else { return }
        CurioMotion.performPageTransition(reduceMotion: reduceMotion) {
            store.selectCollection(doc.collectionID, selectingDocumentID: docID)
        }
    }

    // MARK: - Two-Row (3×2) Larger Quick-Action Grid Beneath Image/Map

    private func quickActionsPillRow(unlockedCollections: [CollectionSchema]) -> some View {
        let hasCollections = !unlockedCollections.isEmpty
        let columnCount = containerWidth < 460 ? 2 : 3
        let columns = Array(
            repeating: GridItem(.flexible(minimum: 132), spacing: 10),
            count: columnCount
        )

        return LazyVGrid(columns: columns, spacing: 10) {
            MacHomeQuickActionTile(
                title: hasCollections ? "New Entry" : "New Collection",
                systemImage: hasCollections ? "doc.badge.plus" : "folder.badge.plus",
                accentHex: CurioSemanticAccentHex.catalog
            ) {
                if unlockedCollections.isEmpty {
                    store.newCollectionDefaultParentID = nil
                    store.showNewCollectionSheet = true
                } else if unlockedCollections.count == 1, let single = unlockedCollections.first {
                    store.selectCollection(single.id)
                    store.beginNewDocumentSheet(in: single.id)
                } else {
                    showNewEntryCollectionPopover = true
                }
            }
            .popover(isPresented: $showNewEntryCollectionPopover, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Select Collection")
                        .font(CurioTypography.sectionHeader)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.top, 6)
                        .padding(.bottom, 4)

                    ForEach(unlockedCollections) { col in
                        Button {
                            showNewEntryCollectionPopover = false
                            store.selectCollection(col.id)
                            store.beginNewDocumentSheet(in: col.id)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: CurioCollectionIcons.outlineName(for: col.iconName))
                                    .font(CurioTypography.secondaryMetaMedium)
                                    .foregroundStyle(Color.curioSystemIconColor(hex: col.accentHex, colorScheme: colorScheme))
                                    .frame(width: 18)
                                Text(col.name)
                                    .font(CurioTypography.rowTitle)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Spacer(minLength: 8)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(8)
                .frame(minWidth: 210)
            }

            MacHomeQuickActionTile(
                title: "New Note",
                systemImage: "square.and.pencil",
                accentHex: CurioSemanticAccentHex.quickNotes
            ) {
                _ = store.createAndSelectNewNote(in: store.quickNotesCollection?.id)
            }

            MacHomeQuickActionTile(
                title: "Scan Barcode",
                systemImage: "barcode.viewfinder",
                accentHex: CurioSemanticAccentHex.barcodeStudio
            ) {
                store.openBarcodeStudio(tab: .scan)
            }

            MacHomeQuickActionTile(
                title: "Create Barcode",
                systemImage: "qrcode",
                accentHex: CurioSemanticAccentHex.createBarcode
            ) {
                store.openBarcodeStudio(tab: .generate)
            }

            MacHomeQuickActionTile(
                title: "Maps",
                systemImage: "map",
                accentHex: CurioSemanticAccentHex.maps
            ) {
                showWorkspaceMapSheet = true
            }

            MacHomeQuickActionTile(
                title: "Gallery",
                systemImage: "photo.on.rectangle.angled",
                accentHex: CurioSemanticAccentHex.gallery
            ) {
                showWorkspaceGallerySheet = true
            }
        }
    }

    // MARK: - Featured Visual Hero + Rediscover Spotlight Row

    @ViewBuilder
    private func heroAndRediscoverSection(
        galleryItems: [MacWorkspaceGalleryMediaItem],
        pinSummary: (title: String, accentHex: String, entries: [CurioCollectionPinEntry]),
        spotlight: (document: DocumentRecord, collection: CollectionSchema)?
    ) -> some View {
        let hasFeatured = !galleryItems.isEmpty || !pinSummary.entries.isEmpty
        let useSideBySide = hasFeatured && spotlight != nil && containerWidth >= 680

        if useSideBySide, let spotlight {
            HStack(alignment: .top, spacing: 14) {
                MacHomeFeaturedVisualCard(
                    store: store,
                    galleryItems: galleryItems,
                    pinTitle: pinSummary.title,
                    pinEntries: pinSummary.entries,
                    preferredModeRaw: $preferredVisualModeRaw,
                    onOpenGallery: { showWorkspaceGallerySheet = true },
                    onOpenMap: { showWorkspaceMapSheet = true }
                )
                .frame(maxWidth: .infinity)

                MacRediscoverSpotlightCard(
                    store: store,
                    document: spotlight.document,
                    collection: spotlight.collection,
                    fixedHeight: 252,
                    onShuffle: {
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            rediscoverSeedOffset &+= 1
                        }
                    },
                    onOpen: {
                        openDocumentFromHome(spotlight.document.id)
                    }
                )
                .frame(width: min(340, max(272, containerWidth * 0.35)))
            }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                if hasFeatured {
                    MacHomeFeaturedVisualCard(
                        store: store,
                        galleryItems: galleryItems,
                        pinTitle: pinSummary.title,
                        pinEntries: pinSummary.entries,
                        preferredModeRaw: $preferredVisualModeRaw,
                        onOpenGallery: { showWorkspaceGallerySheet = true },
                        onOpenMap: { showWorkspaceMapSheet = true }
                    )
                }

                if let spotlight {
                    MacRediscoverSpotlightCard(
                        store: store,
                        document: spotlight.document,
                        collection: spotlight.collection,
                        fixedHeight: nil,
                        onShuffle: {
                            CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                rediscoverSeedOffset &+= 1
                            }
                        },
                        onOpen: {
                            openDocumentFromHome(spotlight.document.id)
                        }
                    )
                }
            }
        }
    }

    // MARK: - Visual Collections Bento Grid

    private var collectionsBentoSection: some View {
        let rootCols = store.rootCollections
        let columns = [
            GridItem(.adaptive(minimum: 224, maximum: 320), spacing: 14, alignment: .top)
        ]

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Collections")
                    .font(CurioTypography.rowTitleSemibold)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    store.newCollectionDefaultParentID = nil
                    store.showNewCollectionSheet = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(CurioTypography.badge)
                        Text("New")
                            .font(CurioTypography.secondaryMetaMedium)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .curioPillButton(prominent: false, compact: true)
                .fixedSize(horizontal: true, vertical: false)
            }

            if rootCols.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("No Collections Yet")
                        .font(.headline)
                    Text("Create a collection to start organizing documents, places, and media.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .curioGroupedCard(cornerRadius: 14)
            } else {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(rootCols) { col in
                        MacHomeCollectionBentoCard(store: store, collection: col) {
                            CurioMotion.performPageTransition(reduceMotion: reduceMotion) {
                                store.selectCollection(col.id)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Pinned & Recent Workspace Activity Overview (macOS)

    private var recentUnlockedWorkspaceDocuments: [DocumentRecord] {
        let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        let unlockedColIDs = Set(
            store.collections
                .filter { store.isCollectionUnlocked($0) && ($0.containerKind != .webClips || !isOffline) }
                .map(\.id)
        )
        guard !unlockedColIDs.isEmpty else { return [] }
        return Array(
            store.orderedDocumentIDs
                .compactMap { store.documentsByID[$0] }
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
    private var pinnedAndRecentOverviewSection: some View {
        let pinned = Array(store.allPinnedDocuments.prefix(5))
        let recents = recentUnlockedWorkspaceDocuments
        if !pinned.isEmpty || !recents.isEmpty {
            let sideBySide = containerWidth >= 660 && !pinned.isEmpty && !recents.isEmpty
            if sideBySide {
                HStack(alignment: .top, spacing: 14) {
                    macHomeActivityColumnCard(
                        title: "Pinned",
                        symbol: "pin",
                        accentHex: CurioSemanticAccentHex.pinned,
                        docs: pinned,
                        trailingActionTitle: store.allPinnedDocuments.count > 5 ? "See All" : nil,
                        onTrailingAction: {
                            CurioMotion.performPageTransition(reduceMotion: reduceMotion) {
                                store.openPinnedPage()
                            }
                        }
                    )
                    macHomeActivityColumnCard(
                        title: "Recent",
                        symbol: "clock",
                        accentHex: CurioSemanticAccentHex.recent,
                        docs: recents,
                        trailingActionTitle: nil,
                        onTrailingAction: nil
                    )
                }
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    if !pinned.isEmpty {
                        macHomeActivityColumnCard(
                            title: "Pinned",
                            symbol: "pin",
                            accentHex: CurioSemanticAccentHex.pinned,
                            docs: pinned,
                            trailingActionTitle: store.allPinnedDocuments.count > 5 ? "See All" : nil,
                            onTrailingAction: {
                                CurioMotion.performPageTransition(reduceMotion: reduceMotion) {
                                    store.openPinnedPage()
                                }
                            }
                        )
                    }
                    if !recents.isEmpty {
                        macHomeActivityColumnCard(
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

    private func macHomeActivityColumnCard(
        title: String,
        symbol: String,
        accentHex: String,
        docs: [DocumentRecord],
        trailingActionTitle: String?,
        onTrailingAction: (() -> Void)?
    ) -> some View {
        let headerIconColor = Color.curioSystemIconColor(hex: accentHex, colorScheme: colorScheme)
        return VStack(alignment: .leading, spacing: 10) {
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
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.accentColor)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                ForEach(docs) { doc in
                    let col = store.collections.first(where: { $0.id == doc.collectionID })
                    let fields = store.fieldsByCollection[doc.collectionID] ?? []
                    let docTitle: String = {
                        if col?.containerKind.isNoteContainer == true {
                            let noteTitle = store.coreStore.readNotePayload(for: doc).title.trimmingCharacters(in: .whitespacesAndNewlines)
                            return noteTitle.isEmpty ? "Untitled Note" : noteTitle
                        }
                        return doc.primaryTitle(fields: fields)
                    }()

                    Button {
                        openDocumentFromHome(doc.id)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: CurioCollectionIcons.outlineName(for: col?.iconName ?? "doc.text"))
                                .symbolVariant(.none)
                                .font(CurioTypography.sectionHeader)
                                .foregroundStyle(Color(hex: col?.accentHex ?? "#007AFF"))
                                .frame(width: 20, height: 20)

                            Text(docTitle)
                                .font(CurioTypography.rowTitleSelected)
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
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .curioGroupedCard(cornerRadius: 14)
    }
}

// MARK: - Featured Image / Live Map Hero Card (macOS)

private struct MacHomeFeaturedVisualCard: View {
    @Bindable var store: WorkspaceStore
    let galleryItems: [MacWorkspaceGalleryMediaItem]
    let pinTitle: String
    let pinEntries: [CurioCollectionPinEntry]
    @Binding var preferredModeRaw: String
    let onOpenGallery: () -> Void
    let onOpenMap: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var coordinatePins: [CurioCollectionPinEntry] {
        pinEntries.filter { $0.addressValue.latitude != nil && $0.addressValue.longitude != nil }
    }

    private var hasImages: Bool { !galleryItems.isEmpty }
    private var hasMapPins: Bool { !coordinatePins.isEmpty }

    private var activeMode: MacHomeFeaturedVisualMode {
        let preferred = MacHomeFeaturedVisualMode(rawValue: preferredModeRaw) ?? .image
        if preferred == .map && hasMapPins { return .map }
        if preferred == .image && hasImages { return .image }
        return hasImages ? .image : .map
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if activeMode == .image, let featured = galleryItems.first {
                    featuredPhotoButton(featured)
                } else if hasMapPins {
                    featuredMapButton
                }
            }

            if hasImages && hasMapPins {
                HStack(spacing: 2) {
                    modeToggleIconButton(mode: .image, symbol: "photo", helpTitle: "Featured Photo")
                    modeToggleIconButton(mode: .map, symbol: "map", helpTitle: "Places Map")
                }
                .padding(3)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
                )
                .padding(10)
            }
        }
    }

    private func modeToggleIconButton(mode: MacHomeFeaturedVisualMode, symbol: String, helpTitle: String) -> some View {
        let isSelected = (activeMode == mode)
        return Button {
            withAnimation(.snappy(duration: 0.22, extraBounce: 0)) {
                preferredModeRaw = mode.rawValue
            }
        } label: {
            Image(systemName: symbol)
                .symbolVariant(.none)
                .font(isSelected ? CurioTypography.sectionHeader : CurioTypography.secondaryMeta)
                .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                .frame(width: 26, height: 22)
                .background(
                    isSelected ? Color.primary.opacity(colorScheme == .dark ? 0.22 : 0.12) : Color.clear,
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
        .help(helpTitle)
        .accessibilityLabel(helpTitle)
    }

    private func featuredPhotoButton(_ featured: MacWorkspaceGalleryMediaItem) -> some View {
        Button(action: onOpenGallery) {
            Color.clear
                .frame(height: 252)
                .overlay {
                    VaultThumbnailImage(
                        mediaRef: featured.mediaRef,
                        vault: store.mediaVault,
                        preferOriginal: true,
                        contentMode: .fill
                    )
                }
                .clipped()
                .overlay(alignment: .bottom) {
                    LinearGradient(
                        colors: [
                            Color.black.opacity(0.0),
                            Color.black.opacity(0.55)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 82)
                }
                .overlay(alignment: .bottomLeading) {
                    HStack(alignment: .bottom, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Image(systemName: CurioCollectionIcons.outlineName(for: featured.collectionIconName))
                                    .symbolVariant(.none)
                                    .font(CurioTypography.badge)
                                Text(featured.collectionName)
                                    .font(CurioTypography.secondaryMetaMedium)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(Color.white.opacity(0.86))

                            Text(featured.documentTitle)
                                .font(CurioTypography.sheetTitle)
                                .foregroundStyle(Color.white)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 8)

                        HStack(spacing: 4) {
                            Image(systemName: "photo.on.rectangle.angled")
                                .symbolVariant(.none)
                                .font(CurioTypography.badge)
                            Text("\(galleryItems.count)")
                                .font(CurioTypography.badge)
                                .monospacedDigit()
                        }
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(.ultraThinMaterial, in: Capsule())
                    }
                    .padding(14)
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.08), lineWidth: 0.75)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Featured Photo \(featured.documentTitle), Open Image Gallery")
    }

    private var featuredMapButton: some View {
        let coords: [CLLocationCoordinate2D] = coordinatePins.compactMap { entry in
            guard let lat = entry.addressValue.latitude, let lon = entry.addressValue.longitude else { return nil }
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
        let cameraPosition = Self.cameraPosition(for: coords)
        let pinCount = pinEntries.count

        let mapTitleBanner = HStack(spacing: 8) {
            Image(systemName: "map")
                .symbolVariant(.none)
                .font(CurioTypography.sectionHeader)
                .foregroundStyle(Color.curioSystemIconColor(hex: CurioSemanticAccentHex.spreadsheets, colorScheme: colorScheme))

            Text(pinTitle)
                .font(CurioTypography.rowTitleSemibold)
                .foregroundStyle(.primary)
                .lineLimit(1)

            Spacer(minLength: 6)

            Text(pinCount == 1 ? "1 pin" : "\(pinCount) pins")
                .font(CurioTypography.secondaryMetaMedium)
                .foregroundStyle(.secondary)
                .monospacedDigit()

            Image(systemName: "chevron.right")
                .font(CurioTypography.badge)
                .imageScale(.small)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)

        return Button(action: onOpenMap) {
            Map(initialPosition: cameraPosition, interactionModes: []) {
                ForEach(Array(coordinatePins.prefix(24))) { pin in
                    if let lat = pin.addressValue.latitude, let lon = pin.addressValue.longitude {
                        Marker(
                            pin.documentTitle,
                            coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon)
                        )
                        .tint(Color.blue)
                    }
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                Color.clear
                    .frame(height: hasImages ? 38 : 12)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                mapTitleBanner
            }
            .allowsHitTesting(false)
            .frame(maxWidth: .infinity)
            .frame(height: 252)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.08), lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Featured Map, \(pinCount) pins, Open Workspace Map")
    }

    private static func cameraPosition(for coordinates: [CLLocationCoordinate2D]) -> MapCameraPosition {
        guard let first = coordinates.first else { return .automatic }
        if coordinates.count == 1 {
            return .region(
                MKCoordinateRegion(
                    center: first,
                    span: MKCoordinateSpan(latitudeDelta: 0.04, longitudeDelta: 0.04)
                )
            )
        }
        var minLat = first.latitude
        var maxLat = first.latitude
        var minLon = first.longitude
        var maxLon = first.longitude
        for c in coordinates.dropFirst() {
            minLat = min(minLat, c.latitude)
            maxLat = max(maxLat, c.latitude)
            minLon = min(minLon, c.longitude)
            maxLon = max(maxLon, c.longitude)
        }
        let latSpan = max(0.04, (maxLat - minLat) * 1.85)
        let lonSpan = max(0.04, (maxLon - minLon) * 1.85)
        let center = CLLocationCoordinate2D(
            latitude: (minLat + maxLat) * 0.5 + latSpan * 0.06,
            longitude: (minLon + maxLon) * 0.5
        )
        return .region(
            MKCoordinateRegion(
                center: center,
                span: MKCoordinateSpan(latitudeDelta: min(latSpan, 115), longitudeDelta: min(lonSpan, 160))
            )
        )
    }
}

// MARK: - Rediscover Spotlight Card (macOS)

private struct MacRediscoverSpotlightCard: View {
    @Bindable var store: WorkspaceStore
    let document: DocumentRecord
    let collection: CollectionSchema
    let fixedHeight: CGFloat?
    let onShuffle: () -> Void
    let onOpen: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let fields = store.fieldsByCollection[collection.id] ?? []
        let title = document.primaryTitle(fields: fields)
        let subtitle = store.resolvedSubtitle(for: document, fields: fields)
        let colAccent = Color.curioSystemIconColor(hex: collection.accentHex, colorScheme: colorScheme)
        let sparkleAccent = Color.curioSystemIconColor(hex: CurioSemanticAccentHex.rediscover, colorScheme: colorScheme)

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .symbolVariant(.none)
                    .font(CurioTypography.sectionHeader)
                    .foregroundStyle(sparkleAccent)

                Text("Rediscover")
                    .font(CurioTypography.sectionHeader)
                    .foregroundStyle(sparkleAccent)

                Spacer(minLength: 6)

                Button(action: onShuffle) {
                    Image(systemName: "arrow.clockwise")
                        .font(CurioTypography.secondaryMetaMedium)
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Show Another Entry")
                .accessibilityLabel("Show Another Entry")
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: CurioCollectionIcons.outlineName(for: collection.iconName))
                        .symbolVariant(.none)
                        .font(CurioTypography.sectionHeader)
                        .foregroundStyle(colAccent)
                    Text(collection.name)
                        .font(CurioTypography.secondaryMetaMedium)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Text(title)
                    .font(CurioTypography.sectionTitle)
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            Button(action: onOpen) {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.up.right")
                        .font(CurioTypography.badge)
                    Text("Open")
                        .font(CurioTypography.secondaryMetaMedium)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 4)
            }
            .curioPillButton(prominent: false, compact: true)
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: fixedHeight)
        .curioGroupedCard(cornerRadius: 16)
    }
}

// MARK: - Collection Bento Card (macOS Home — Bare Outline Icon, Zero Bullets)

private struct MacHomeCollectionBentoCard: View {
    @Bindable var store: WorkspaceStore
    let collection: CollectionSchema
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered: Bool = false

    var body: some View {
        let isUnlocked = store.isCollectionUnlocked(collection)
        let accent = Color.curioSystemIconColor(hex: collection.accentHex, colorScheme: colorScheme)
        let docCount = store.orderedDocumentIDs.reduce(into: 0) { acc, id in
            if store.documentsByID[id]?.collectionID == collection.id {
                acc += 1
            }
        }
        let childCount = store.childCollections(of: collection.id).count
        let captionText: String? = {
            if !isUnlocked { return "Locked" }
            if childCount > 0 {
                return childCount == 1 ? "1 subcollection" : "\(childCount) subcollections"
            }
            return nil
        }()

        Button(action: action) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center) {
                    Image(systemName: CurioCollectionIcons.outlineName(for: collection.iconName))
                        .symbolVariant(.none)
                        .font(CurioTypography.titleHeading)
                        .foregroundStyle(accent)

                    Spacer(minLength: 8)

                    if isUnlocked {
                        Text("\(docCount)")
                            .font(CurioTypography.sectionTitleRounded)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    } else {
                        Image(systemName: "lock")
                            .symbolVariant(.none)
                            .font(CurioTypography.toolbarIcon)
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(collection.name)
                        .font(CurioTypography.cardTitle)
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if let captionText {
                        Text(captionText)
                            .font(CurioTypography.secondaryMeta)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .curioGroupedCard(cornerRadius: 14)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isHovered ? accent.opacity(0.35) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

// MARK: - Unified macOS Workspace Image Gallery Sheet

private struct MacWorkspaceImageGallerySheet: View {
    @Bindable var store: WorkspaceStore
    let items: [MacWorkspaceGalleryMediaItem]
    let onSelectDocument: (UUID) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedCollectionFilterID: UUID? = nil

    private var contributingCollections: [(id: UUID, name: String, iconName: String, accentHex: String)] {
        var seen = Set<UUID>()
        var result: [(UUID, String, String, String)] = []
        for item in items where seen.insert(item.collectionID).inserted {
            result.append((item.collectionID, item.collectionName, item.collectionIconName, item.collectionAccentHex))
        }
        return result
    }

    private var filteredItems: [MacWorkspaceGalleryMediaItem] {
        guard let filterID = selectedCollectionFilterID else { return items }
        return items.filter { $0.collectionID == filterID }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(CurioTypography.sectionHeader)
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(Color.primary.opacity(0.06), in: Circle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)

                VStack(alignment: .leading, spacing: 1) {
                    Text("Image Gallery")
                        .font(CurioTypography.sheetTitle)
                    Text(filteredItems.count == 1 ? "1 image" : "\(filteredItems.count) images")
                        .font(CurioTypography.secondaryMeta.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            Divider()

            if items.isEmpty {
                ContentUnavailableView(
                    "No Images Yet",
                    systemImage: "photo.on.rectangle.angled",
                    description: Text("Images added to documents across your collections appear here.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if contributingCollections.count > 1 {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    filterChip(
                                        title: "All",
                                        iconName: "square.grid.2x2",
                                        accentHex: CurioSemanticAccentHex.catalog,
                                        isSelected: selectedCollectionFilterID == nil
                                    ) {
                                        selectedCollectionFilterID = nil
                                    }

                                    ForEach(contributingCollections, id: \.id) { col in
                                        filterChip(
                                            title: col.name,
                                            iconName: CurioCollectionIcons.outlineName(for: col.iconName),
                                            accentHex: col.accentHex,
                                            isSelected: selectedCollectionFilterID == col.id
                                        ) {
                                            selectedCollectionFilterID = (selectedCollectionFilterID == col.id) ? nil : col.id
                                        }
                                    }
                                }
                            }
                        }

                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 180, maximum: 260), spacing: 14)],
                            spacing: 14
                        ) {
                            ForEach(filteredItems) { item in
                                Button {
                                    onSelectDocument(item.documentID)
                                } label: {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Color.clear
                                            .frame(height: 148)
                                            .overlay {
                                                VaultThumbnailImage(
                                                    mediaRef: item.mediaRef,
                                                    vault: store.mediaVault,
                                                    preferOriginal: false,
                                                    contentMode: .fill
                                                )
                                            }
                                            .clipped()
                                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.documentTitle)
                                                .font(CurioTypography.rowTitleSemibold)
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)

                                            HStack(spacing: 4) {
                                                Image(systemName: CurioCollectionIcons.outlineName(for: item.collectionIconName))
                                                    .symbolVariant(.none)
                                                    .font(CurioTypography.badge)
                                                    .imageScale(.small)
                                                    .foregroundStyle(Color.curioSystemIconColor(hex: item.collectionAccentHex, colorScheme: colorScheme))
                                                Text(item.collectionName)
                                                    .font(CurioTypography.secondaryMeta)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }
                                        }
                                    }
                                    .padding(8)
                                    .curioGroupedCard(cornerRadius: 14)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(20)
                }
            }
        }
        .frame(minWidth: 680, idealWidth: 880, minHeight: 460, idealHeight: 600)
    }

    private func filterChip(
        title: String,
        iconName: String,
        accentHex: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: iconName)
                    .symbolVariant(.none)
                    .font(CurioTypography.badge)
                    .foregroundStyle(isSelected ? Color.white : Color.curioSystemIconColor(hex: accentHex, colorScheme: colorScheme))
                Text(title)
                    .font(isSelected ? CurioTypography.sectionHeader : CurioTypography.secondaryMetaMedium)
                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                isSelected ? Color(hex: accentHex) : Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06),
                in: Capsule()
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Inline Collection Dashboard View Mode (macOS)

struct MacInlineCollectionDashboardPane: View {
    @Bindable var store: WorkspaceStore
    let collection: CollectionSchema

    var body: some View {
        let _ = collection
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(height: CurioTopBarMetrics.height)
                .allowsHitTesting(false)

            CollectionChartsView(
                store: store,
                showsInlineDashboardChrome: true
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

#if DEBUG
@MainActor
private func makeMacStep5PreviewStore(showHome: Bool) -> WorkspaceStore {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("curio-mac-step5-preview-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let store = (try? WorkspaceStore(storageRootURL: dir, secretStore: InMemorySecretStore()))
        ?? CurioAppEnvironment.shared.store

    let subs = store.createCollectionFromTemplate(
        BuiltInTemplates.subscriptionsTemplate,
        customName: "Subscriptions",
        iconName: "creditcard",
        accentHex: "#FF9500",
        itemSingularName: "Subscription",
        itemPluralName: "Subscriptions"
    )
    let books = store.createCollectionFromTemplate(
        BuiltInTemplates.booksTemplate,
        customName: "Reading List",
        iconName: "book",
        accentHex: "#007AFF"
    )
    let places = store.createCollectionFromTemplate(
        BuiltInTemplates.placesTemplate,
        customName: "Saved Places",
        iconName: "mappin.and.ellipse",
        accentHex: "#34C759"
    )

    if let subs {
        _ = store.createCollectionFromTemplate(
            BuiltInTemplates.subscriptionsTemplate,
            customName: "Creative Tools",
            iconName: "sparkles",
            accentHex: "#5856D6",
            parentID: subs.id
        )

        let subFields = store.fieldsByCollection[subs.id] ?? []
        let sTitle = subFields.first { $0.name == "Service" }
        let sCost = subFields.first { $0.name == "Amount" }
        let sDuration = subFields.first { $0.name == "Duration" }
        let sYearly = subFields.first { $0.name == "Yearly expense" }
        let sampleSubs: [(String, Double, String)] = [
            ("Apple One Premier", 37.95, "Month"),
            ("Linear Workspace", 14.00, "Month"),
            ("Raycast Pro", 96.00, "Year"),
            ("Cloudflare Domains", 42.00, "Year"),
            ("1Password Families", 59.88, "Year")
        ]
        for entry in sampleSubs {
            store.beginNewDocumentSheet(in: subs.id)
            if var session = store.documentEditorSession {
                if let sTitle { session.draftDocument.values[sTitle.id] = .text(entry.0) }
                if let sCost { session.draftDocument.values[sCost.id] = .decimal(entry.1) }
                if let sDuration { session.draftDocument.values[sDuration.id] = .select(entry.2) }
                store.commitDocumentEditorSession(session)
            }
        }
        if var refreshed = store.collections.first(where: { $0.id == subs.id }) {
            refreshed.showSummaryRibbon = true
            refreshed.showItemCountInSummary = true
            if let sYearly, !refreshed.summaryEntries.contains(where: { $0.fieldID == sYearly.id }) {
                refreshed.summaryEntries.append(
                    CollectionSummaryEntry(title: "Yearly Total", fieldID: sYearly.id, function: .sum)
                )
            }
            store.updateCollection(refreshed)
        }
    }

    if let books {
        let bFields = store.fieldsByCollection[books.id] ?? []
        if let bTitle = bFields.first(where: { $0.kind == .text }) {
            for name in ["The Creative Act", "Designing Interfaces", "Invisible Cities"] {
                store.beginNewDocumentSheet(in: books.id)
                if var session = store.documentEditorSession {
                    session.draftDocument.values[bTitle.id] = .text(name)
                    store.commitDocumentEditorSession(session)
                }
            }
        }
    }

    if let places {
        let pFields = store.fieldsByCollection[places.id] ?? []
        let pTitle = pFields.first { $0.kind == .text }
        let pAddr = pFields.first { $0.kind == .address }
        let sampleMedia = makeMacPreviewLandscapeMedia(in: store)
        let samplePlaces: [(String, String, Double, Double)] = [
            ("Blue Bottle Kiyosumi", "1-4-8 Hirano, Koto City, Tokyo", 35.6780, 139.7990),
            ("Tsutaya Books Daikanyama", "17-5 Sarugakucho, Shibuya, Tokyo", 35.6489, 139.6996),
            ("Arashiyama Bamboo Grove", "Ukyo Ward, Kyoto", 35.0169, 135.6713)
        ]
        for (idx, entry) in samplePlaces.enumerated() {
            store.beginNewDocumentSheet(in: places.id)
            if var session = store.documentEditorSession {
                if let pTitle { session.draftDocument.values[pTitle.id] = .text(entry.0) }
                if let pAddr {
                    session.draftDocument.values[pAddr.id] = .address(
                        AddressFieldValue(address: entry.1, label: entry.0, latitude: entry.2, longitude: entry.3)
                    )
                }
                if idx == 0, let sampleMedia {
                    session.draftDocument.coverBanner = sampleMedia
                }
                store.commitDocumentEditorSession(session)
            }
        }
    }

    if showHome {
        store.openWorkspaceHome()
    } else if let subs {
        store.selectCollection(subs.id)
        store.closeActiveDocument()
        store.setInlineWorkspaceMode(.dashboard, for: subs.id)
    }
    return store
}

@MainActor
private func makeMacPreviewLandscapeMedia(in store: WorkspaceStore) -> MediaReference? {
    let size = NSSize(width: 960, height: 480)
    let img = NSImage(size: size, flipped: false) { rect in
        guard let cg = NSGraphicsContext.current?.cgContext else { return false }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let skyColors = [
            NSColor(calibratedRed: 0.92, green: 0.57, blue: 0.42, alpha: 1.0).cgColor,
            NSColor(calibratedRed: 0.45, green: 0.34, blue: 0.54, alpha: 1.0).cgColor,
            NSColor(calibratedRed: 0.14, green: 0.22, blue: 0.42, alpha: 1.0).cgColor
        ] as CFArray
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: skyColors, locations: [0.0, 0.48, 1.0]) {
            cg.drawLinearGradient(
                gradient,
                start: .zero,
                end: CGPoint(x: 0, y: rect.height),
                options: []
            )
        }

        cg.setFillColor(NSColor(calibratedRed: 0.98, green: 0.85, blue: 0.65, alpha: 0.88).cgColor)
        cg.fillEllipse(in: CGRect(x: 640, y: 270, width: 92, height: 92))

        let ridge = NSBezierPath()
        ridge.move(to: NSPoint(x: 0, y: 0))
        ridge.line(to: NSPoint(x: 0, y: 155))
        ridge.curve(
            to: NSPoint(x: 520, y: 205),
            controlPoint1: NSPoint(x: 180, y: 235),
            controlPoint2: NSPoint(x: 350, y: 145)
        )
        ridge.curve(
            to: NSPoint(x: rect.width, y: 165),
            controlPoint1: NSPoint(x: 690, y: 255),
            controlPoint2: NSPoint(x: 830, y: 200)
        )
        ridge.line(to: NSPoint(x: rect.width, y: 0))
        ridge.close()
        NSColor(calibratedRed: 0.12, green: 0.14, blue: 0.23, alpha: 0.95).setFill()
        ridge.fill()
        return true
    }

    guard let tiff = img.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else {
        return nil
    }
    return try? store.mediaVault.ingestImageData(
        png,
        originalFilename: "kiyosumi_mac_preview.png",
        stripMetadata: false
    )
}

#Preview("macOS Workspace Home") {
    let store = makeMacStep5PreviewStore(showHome: true)
    MainWorkspaceView(store: store)
        .frame(width: 1120, height: 760)
}

#Preview("macOS Inline Collection Dashboard") {
    let store = makeMacStep5PreviewStore(showHome: false)
    MainWorkspaceView(store: store)
        .frame(width: 1120, height: 760)
}
#endif
