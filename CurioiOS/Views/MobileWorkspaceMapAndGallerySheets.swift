import CurioCore
import MapKit
import SwiftUI

// MARK: - Workspace-Wide Media & Map Pin Resolver + Featured Home Visual Card + Sheets

@MainActor
enum MobileWorkspaceMediaAndMapResolver {
    static func collectWorkspacePins(
        in store: MobileWorkspaceStore
    ) -> (title: String, accentHex: String, entries: [CurioCollectionPinEntry]) {
        let unlocked = store.collections.filter {
            $0.containerKind == .collection && store.isCollectionAccessible($0)
        }
        var allEntries: [CurioCollectionPinEntry] = []
        var matchingCollections: [CollectionSchema] = []

        for col in unlocked {
            let fields = store.fields(for: col.id)
            let docs = store.documents(in: col.id)
            let colEntries = CurioCollectionMapResolver.collectPinEntries(documents: docs, fields: fields)
            if !colEntries.isEmpty {
                matchingCollections.append(col)
                allEntries.append(contentsOf: colEntries)
            }
        }

        if matchingCollections.count == 1, let single = matchingCollections.first {
            return (single.name, single.accentHex, allEntries)
        }
        return ("All Collections", CurioSemanticAccentHex.spreadsheets, allEntries)
    }

    static func collectAllGalleryItems(
        in store: MobileWorkspaceStore
    ) -> [MobileWorkspaceGalleryMediaItem] {
        let unlocked = store.collections.filter { store.isCollectionAccessible($0) }
        var items: [MobileWorkspaceGalleryMediaItem] = []

        for col in unlocked {
            let fields = store.fields(for: col.id)
            let docs = store.documents(in: col.id)

            for doc in docs {
                let title = doc.primaryTitle(fields: fields)
                var seenShas = Set<String>()

                if let banner = doc.coverBanner, seenShas.insert(banner.sha256).inserted {
                    items.append(
                        MobileWorkspaceGalleryMediaItem(
                            id: "\(doc.id.uuidString)-banner-\(banner.sha256)",
                            documentID: doc.id,
                            collectionID: col.id,
                            collectionName: col.name,
                            collectionAccentHex: col.accentHex,
                            documentTitle: title,
                            mediaRef: banner
                        )
                    )
                }

                for field in fields where store.isFieldConditionallyVisible(field, on: doc) {
                    if field.kind == .image,
                       case .media(let ref) = doc.values[field.id],
                       seenShas.insert(ref.sha256).inserted {
                        items.append(
                            MobileWorkspaceGalleryMediaItem(
                                id: "\(doc.id.uuidString)-\(field.id.uuidString)-\(ref.sha256)",
                                documentID: doc.id,
                                collectionID: col.id,
                                collectionName: col.name,
                                collectionAccentHex: col.accentHex,
                                documentTitle: title,
                                mediaRef: ref
                            )
                        )
                    } else if field.kind == .group, field.configuration.groupItemKind == .image {
                        for (idx, groupItem) in field.normalizedGroupItems(from: doc.values[field.id]).enumerated() {
                            if case .media(let ref) = groupItem,
                               seenShas.insert(ref.sha256).inserted {
                                items.append(
                                    MobileWorkspaceGalleryMediaItem(
                                        id: "\(doc.id.uuidString)-\(field.id.uuidString)-\(idx)-\(ref.sha256)",
                                        documentID: doc.id,
                                        collectionID: col.id,
                                        collectionName: col.name,
                                        collectionAccentHex: col.accentHex,
                                        documentTitle: title,
                                        mediaRef: ref
                                    )
                                )
                            }
                        }
                    }
                }
            }
        }

        return items
    }
}

// MARK: - Featured Home Visual Card (Featured Photo or Multi-Pin Places Map)

enum MobileHomeFeaturedVisualMode: String {
    case image
    case map
}

struct MobileHomeFeaturedVisualCard: View {
    @Bindable var store: MobileWorkspaceStore
    let galleryItems: [MobileWorkspaceGalleryMediaItem]
    let pinTitle: String
    let pinAccentHex: String
    let pinEntries: [CurioCollectionPinEntry]
    var onOpenGallery: () -> Void
    var onOpenMap: () -> Void

    @AppStorage("curio.mobile.homeFeaturedVisualMode") private var preferredModeRaw: String = MobileHomeFeaturedVisualMode.image.rawValue
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var heroHeight: CGFloat = 236

    private var hasImages: Bool { !galleryItems.isEmpty }
    private var hasPins: Bool { !pinEntries.isEmpty }

    private var effectiveMode: MobileHomeFeaturedVisualMode {
        let preferred = MobileHomeFeaturedVisualMode(rawValue: preferredModeRaw) ?? .image
        if hasImages && hasPins {
            return preferred
        }
        return hasImages ? .image : .map
    }

    var body: some View {
        let cardShape = RoundedRectangle(cornerRadius: 16, style: .continuous)

        ZStack(alignment: .topTrailing) {
            Group {
                if effectiveMode == .image, let featured = galleryItems.first {
                    featuredImageButton(featured: featured, totalCount: galleryItems.count)
                } else if hasPins {
                    featuredMapButton()
                }
            }
            .clipShape(cardShape)
            .overlay(
                cardShape
                    .strokeBorder(
                        Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06),
                        lineWidth: 0.75
                    )
            )

            if hasImages && hasPins {
                modeToggleCapsule
                    .padding(10)
            }
        }
    }

    private func featuredImageButton(
        featured: MobileWorkspaceGalleryMediaItem,
        totalCount: Int
    ) -> some View {
        Button(action: onOpenGallery) {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: heroHeight)
                .overlay {
                    MobileVaultThumbnailView(
                        store: store,
                        mediaRef: featured.mediaRef,
                        collectionID: featured.collectionID,
                        preferOriginal: true,
                        maxPixelDimension: 800
                    ) { uiImg in
                        Image(uiImage: uiImg)
                            .resizable()
                            .scaledToFill()
                    } placeholder: {
                        LinearGradient(
                            colors: [
                                Color(hex: featured.collectionAccentHex).opacity(0.45),
                                Color(hex: featured.collectionAccentHex).opacity(0.18)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    }
                }
                .clipped()
                .overlay(alignment: .bottom) {
                    LinearGradient(
                        colors: [.clear, Color.black.opacity(0.64)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 76)
                }
                .overlay(alignment: .bottomLeading) {
                    HStack(alignment: .bottom, spacing: CurioSpacing.sm) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(featured.collectionName)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Color.white.opacity(0.84))
                                .lineLimit(1)

                            Text(featured.documentTitle)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.white)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 8)

                        HStack(spacing: 4) {
                            Image(systemName: "photo.on.rectangle.angled")
                                .symbolVariant(.none)
                                .font(.caption2.weight(.semibold))
                            Text("\(totalCount)")
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                        }
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(Color.black.opacity(0.42), in: Capsule())
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Featured photo \(featured.documentTitle) in \(featured.collectionName). Opens Image Gallery.")
    }

    private func featuredMapButton() -> some View {
        let coords = plottedCoordinates
        let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        let pinWord = pinEntries.count == 1 ? "pin" : "pins"

        let mapTitleBanner = HStack(spacing: 8) {
            CurioMobileBadgeIcon(
                systemName: "map",
                colorHex: pinAccentHex,
                size: 20
            )
            .symbolVariant(.none)

            VStack(alignment: .leading, spacing: 1) {
                Text(pinTitle == "All Collections" ? "Places Map" : "\(pinTitle) Map")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text("\(pinEntries.count) \(pinWord)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            CurioAppleDisclosureChevron()
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
        .background(.ultraThinMaterial)

        return Button(action: onOpenMap) {
            Group {
                if isOffline || coords.isEmpty {
                    ZStack(alignment: .bottom) {
                        ZStack {
                            LinearGradient(
                                colors: [
                                    Color(hex: pinAccentHex).opacity(0.20),
                                    Color(uiColor: .secondarySystemGroupedBackground)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            CurioMobileBadgeIcon(
                                systemName: "map",
                                colorHex: pinAccentHex,
                                size: 34
                            )
                            .symbolVariant(.none)
                            .offset(y: -18)
                        }
                        mapTitleBanner
                    }
                } else {
                    Map(initialPosition: resolvedMapCameraPosition(for: coords), interactionModes: []) {
                        ForEach(Array(coords.enumerated()), id: \.offset) { _, item in
                            Marker(item.title, coordinate: item.coordinate)
                                .tint(Color(hex: pinAccentHex))
                        }
                    }
                    .safeAreaInset(edge: .top, spacing: 0) {
                        Color.clear
                            .frame(height: hasImages ? 40 : 12)
                    }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        mapTitleBanner
                    }
                    .allowsHitTesting(false)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: heroHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Workspace Map with \(pinEntries.count) \(pinWord). Opens Map.")
    }

    private var modeToggleCapsule: some View {
        HStack(spacing: 2) {
            modeToggleIconButton(mode: .image, systemImage: "photo", label: "Show Featured Photo")
            modeToggleIconButton(mode: .map, systemImage: "map", label: "Show Places Map")
        }
        .padding(3)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5)
        )
    }

    private func modeToggleIconButton(
        mode: MobileHomeFeaturedVisualMode,
        systemImage: String,
        label: String
    ) -> some View {
        let isSelected = (effectiveMode == mode)
        return Button {
            CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                preferredModeRaw = mode.rawValue
            }
        } label: {
            Image(systemName: systemImage)
                .symbolVariant(.none)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                .frame(width: 28, height: 24)
                .background(
                    isSelected
                        ? Color(uiColor: .systemBackground).opacity(0.92)
                        : Color.clear,
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var plottedCoordinates: [(title: String, coordinate: CLLocationCoordinate2D)] {
        pinEntries.compactMap { entry in
            guard entry.addressValue.hasValidCoordinates,
                  let lat = entry.addressValue.latitude,
                  let lon = entry.addressValue.longitude else {
                return nil
            }
            return (entry.documentTitle, CLLocationCoordinate2D(latitude: lat, longitude: lon))
        }
    }

    private func resolvedMapCameraPosition(
        for coords: [(title: String, coordinate: CLLocationCoordinate2D)]
    ) -> MapCameraPosition {
        guard let first = coords.first else { return .automatic }
        if coords.count == 1 {
            return .region(
                MKCoordinateRegion(
                    center: first.coordinate,
                    span: MKCoordinateSpan(latitudeDelta: 0.035, longitudeDelta: 0.035)
                )
            )
        }
        var minLat = first.coordinate.latitude
        var maxLat = first.coordinate.latitude
        var minLon = first.coordinate.longitude
        var maxLon = first.coordinate.longitude
        for item in coords.dropFirst() {
            minLat = min(minLat, item.coordinate.latitude)
            maxLat = max(maxLat, item.coordinate.latitude)
            minLon = min(minLon, item.coordinate.longitude)
            maxLon = max(maxLon, item.coordinate.longitude)
        }
        let rawLatSpan = max(0.03, (maxLat - minLat) * 1.85)
        let rawLonSpan = max(0.03, (maxLon - minLon) * 1.85)
        let center = CLLocationCoordinate2D(
            latitude: (minLat + maxLat) * 0.5 + rawLatSpan * 0.06,
            longitude: (minLon + maxLon) * 0.5
        )
        let span = MKCoordinateSpan(
            latitudeDelta: min(115, rawLatSpan),
            longitudeDelta: min(160, rawLonSpan)
        )
        return .region(MKCoordinateRegion(center: center, span: span))
    }
}

// MARK: - Unified Workspace Maps Sheet

struct MobileWorkspaceMapSheet: View {
    @Bindable var store: MobileWorkspaceStore
    var onOpenDocument: (UUID) -> Void

    var body: some View {
        let resolved = MobileWorkspaceMediaAndMapResolver.collectWorkspacePins(in: store)
        CurioCollectionFullMapSheet(
            collectionName: resolved.title,
            accentHex: resolved.accentHex,
            entries: resolved.entries,
            onSelectDocument: { docID in
                onOpenDocument(docID)
            },
            onPersistResolvedCoordinates: { docID, fieldID, lat, lon in
                MobileCollectionMapActions.persistCoordinates(
                    docID: docID,
                    fieldID: fieldID,
                    lat: lat,
                    lon: lon,
                    in: store
                )
            }
        )
    }
}

// MARK: - Unified Workspace Image Gallery Sheet

struct MobileWorkspaceGalleryMediaItem: Identifiable, Equatable {
    let id: String
    let documentID: UUID
    let collectionID: UUID
    let collectionName: String
    let collectionAccentHex: String
    let documentTitle: String
    let mediaRef: MediaReference
}

struct MobileWorkspaceImageGallerySheet: View {
    @Bindable var store: MobileWorkspaceStore
    var onOpenDocument: (UUID) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selectedCollectionFilterID: UUID?

    private var gridColumns: [GridItem] {
        if dynamicTypeSize.isAccessibilitySize {
            return [GridItem(.flexible(minimum: 200), spacing: 12)]
        }
        return [
            GridItem(.flexible(minimum: 140), spacing: 12),
            GridItem(.flexible(minimum: 140), spacing: 12)
        ]
    }

    var body: some View {
        let allItems = MobileWorkspaceMediaAndMapResolver.collectAllGalleryItems(in: store)
        let collectionsWithMedia = resolveCollectionsWithMedia(from: allItems)
        let filteredItems: [MobileWorkspaceGalleryMediaItem] = {
            guard let filterID = selectedCollectionFilterID else { return allItems }
            return allItems.filter { $0.collectionID == filterID }
        }()

        NavigationStack {
            Group {
                if allItems.isEmpty {
                    ContentUnavailableView(
                        "No Images Yet",
                        systemImage: "photo.on.rectangle.angled",
                        description: Text("Photos and cover images added to your documents appear here across all unlocked collections.")
                    )
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: CurioSpacing.md) {
                            if collectionsWithMedia.count >= 2 {
                                collectionFilterBar(
                                    collections: collectionsWithMedia,
                                    totalCount: allItems.count
                                )
                            }

                            LazyVGrid(columns: gridColumns, spacing: 12) {
                                ForEach(filteredItems) { item in
                                    galleryMediaTile(item)
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                        .padding(.vertical, 12)
                    }
                    .background(Color(uiColor: .systemGroupedBackground))
                }
            }
            .navigationTitle("Image Gallery")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        CurioAppleToolbarIcon("xmark")
                    }
                    .accessibilityLabel("Done")
                }
            }
        }
    }

    private func collectionFilterBar(
        collections: [(collection: CollectionSchema, count: Int)],
        totalCount: Int
    ) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: CurioSpacing.xs) {
                galleryFilterChip(
                    title: "All \(totalCount)",
                    iconName: nil,
                    accentHex: CurioSemanticAccentHex.catalog,
                    isSelected: selectedCollectionFilterID == nil
                ) {
                    selectedCollectionFilterID = nil
                }

                ForEach(collections, id: \.collection.id) { entry in
                    galleryFilterChip(
                        title: "\(entry.collection.name) \(entry.count)",
                        iconName: entry.collection.showsIcon && !entry.collection.iconName.isEmpty
                            ? CurioCollectionIcons.outlineName(for: entry.collection.iconName)
                            : nil,
                        accentHex: entry.collection.accentHex,
                        isSelected: selectedCollectionFilterID == entry.collection.id
                    ) {
                        if selectedCollectionFilterID == entry.collection.id {
                            selectedCollectionFilterID = nil
                        } else {
                            selectedCollectionFilterID = entry.collection.id
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func galleryFilterChip(
        title: String,
        iconName: String?,
        accentHex: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let iconName {
                    if isSelected {
                        Image(systemName: iconName)
                            .symbolVariant(.none)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.white)
                    } else {
                        CurioMobileBadgeIcon(
                            systemName: iconName,
                            colorHex: accentHex,
                            size: 17
                        )
                        .symbolVariant(.none)
                    }
                }

                Text(title)
                    .font(isSelected ? .footnote.weight(.semibold) : .footnote.weight(.medium))
                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                isSelected
                    ? Color(hex: accentHex)
                    : Color(uiColor: .secondarySystemGroupedBackground),
                in: Capsule()
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        isSelected
                            ? Color.white.opacity(0.20)
                            : Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06),
                        lineWidth: 0.75
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private func galleryMediaTile(_ item: MobileWorkspaceGalleryMediaItem) -> some View {
        Button {
            dismiss()
            onOpenDocument(item.documentID)
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: 124)
                    .overlay {
                        MobileVaultThumbnailView(
                            store: store,
                            mediaRef: item.mediaRef,
                            collectionID: item.collectionID,
                            preferOriginal: false,
                            maxPixelDimension: 420
                        ) { uiImg in
                            Image(uiImage: uiImg)
                                .resizable()
                                .scaledToFill()
                        } placeholder: {
                            ZStack {
                                Color(uiColor: .tertiarySystemFill)
                                Image(systemName: "photo")
                                    .font(.title3)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.documentTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(item.collectionName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 2)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .topLeading)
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
        .buttonStyle(.plain)
    }

    private func resolveCollectionsWithMedia(
        from items: [MobileWorkspaceGalleryMediaItem]
    ) -> [(collection: CollectionSchema, count: Int)] {
        var countsByID: [UUID: Int] = [:]
        for item in items {
            countsByID[item.collectionID, default: 0] += 1
        }
        return store.collections.compactMap { col in
            guard let c = countsByID[col.id], c > 0 else { return nil }
            return (col, c)
        }
    }
}
