import AppIntents
import CurioCore
import SwiftUI
import WidgetKit

// MARK: - 1. Gallery Slideshow, 3-Cover Shelf & Contact Sheet Entry + Provider

public struct CurioGallerySlideshowEntry: TimelineEntry {
    public let date: Date
    public let snapshot: CurioWidgetSnapshot
    public let items: [CurioWidgetItemPreview]
    public let activeIndex: Int
    public let layoutStyle: CurioGalleryPresentationStyle
    public let selectedCollection: CurioWidgetCollectionSummary?
    public let scopeKey: String

    public init(
        date: Date,
        snapshot: CurioWidgetSnapshot,
        items: [CurioWidgetItemPreview],
        activeIndex: Int,
        layoutStyle: CurioGalleryPresentationStyle,
        selectedCollection: CurioWidgetCollectionSummary?,
        scopeKey: String
    ) {
        self.date = date
        self.snapshot = snapshot
        self.items = items
        self.activeIndex = activeIndex
        self.layoutStyle = layoutStyle
        self.selectedCollection = selectedCollection
        self.scopeKey = scopeKey
    }

    public var activeItem: CurioWidgetItemPreview? {
        guard !items.isEmpty else { return nil }
        return items[activeIndex % items.count]
    }
}

public struct CurioGallerySlideshowProvider: AppIntentTimelineProvider {
    public init() {}

    public func placeholder(in context: Context) -> CurioGallerySlideshowEntry {
        let sample = CurioWidgetSampleSnapshot.placeholderSnapshot()
        return CurioGallerySlideshowEntry(
            date: Date(),
            snapshot: sample,
            items: sample.galleryItems,
            activeIndex: 0,
            layoutStyle: .slideshow,
            selectedCollection: sample.unlockedCollections.first,
            scopeKey: "preview"
        )
    }

    public func snapshot(for configuration: CurioGalleryWidgetConfigurationIntent, in context: Context) async -> CurioGallerySlideshowEntry {
        if context.isPreview {
            let sample = CurioWidgetSampleSnapshot.placeholderSnapshot()
            return buildEntry(from: sample, configuration: configuration, date: Date(), autoStep: 0)
        }
        let loaded = CurioWidgetSnapshot.load() ?? CurioWidgetSnapshot(generatedAt: Date())
        return buildEntry(from: loaded, configuration: configuration, date: Date(), autoStep: 0)
    }

    public func timeline(for configuration: CurioGalleryWidgetConfigurationIntent, in context: Context) async -> Timeline<CurioGallerySlideshowEntry> {
        let now = Date()
        let loaded = CurioWidgetSnapshot.load() ?? CurioWidgetSnapshot(generatedAt: now)
        // Generate 4 gently rotating slideshow entries spaced 20 minutes apart so the gallery feels alive throughout the day
        var entries: [CurioGallerySlideshowEntry] = []
        for step in 0..<4 {
            let entryDate = Calendar.current.date(byAdding: .minute, value: step * 20, to: now) ?? now
            entries.append(buildEntry(from: loaded, configuration: configuration, date: entryDate, autoStep: step))
        }
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 80, to: now) ?? now.addingTimeInterval(4_800)
        return Timeline(entries: entries, policy: .after(nextRefresh))
    }

    public func recommendations() -> [AppIntentRecommendation<CurioGalleryWidgetConfigurationIntent>] {
        [
            AppIntentRecommendation(
                intent: CurioGalleryWidgetConfigurationIntent(collection: nil, layoutStyle: .slideshow),
                description: "Featured Document Slideshow"
            ),
            AppIntentRecommendation(
                intent: CurioGalleryWidgetConfigurationIntent(collection: nil, layoutStyle: .coverShelf),
                description: "3-Cover Collection Shelf"
            ),
            AppIntentRecommendation(
                intent: CurioGalleryWidgetConfigurationIntent(collection: nil, layoutStyle: .contactSheet),
                description: "Visual Vault Contact Sheet"
            )
        ]
    }

    private func buildEntry(
        from snapshot: CurioWidgetSnapshot,
        configuration: CurioGalleryWidgetConfigurationIntent,
        date: Date,
        autoStep: Int
    ) -> CurioGallerySlideshowEntry {
        let scope = configuration.collection?.id.uuidString ?? "all"
        let manualOffset = CurioWidgetInteractiveState.gallerySlideOffset(for: scope)

        let matchedCol: CurioWidgetCollectionSummary? = configuration.collection.flatMap { sel in
            snapshot.collections.first(where: { $0.id == sel.id })
        }

        let pool: [CurioWidgetItemPreview] = {
            if let col = matchedCol {
                guard !col.isPrivacyRedacted else { return [] }
                let colGallery = snapshot.galleryItems.filter { $0.collectionID == col.id }
                return colGallery.isEmpty ? col.recentItems : colGallery
            }
            if !snapshot.galleryItems.isEmpty {
                return snapshot.galleryItems
            }
            return snapshot.pinnedItems.isEmpty
                ? snapshot.unlockedCollections.flatMap(\.recentItems)
                : snapshot.pinnedItems
        }()

        let resolvedIndex = pool.isEmpty ? 0 : (manualOffset + autoStep) % pool.count
        return CurioGallerySlideshowEntry(
            date: date,
            snapshot: snapshot,
            items: pool,
            activeIndex: resolvedIndex,
            layoutStyle: configuration.layoutStyle,
            selectedCollection: matchedCol,
            scopeKey: scope
        )
    }
}

// MARK: - 2. Adaptive Gallery Widget View (Photos Slideshow, Books 3-Cover Shelf & Files Contact Sheet)

struct CurioGallerySlideshowWidgetView: View {
    let entry: CurioGallerySlideshowEntry

    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.colorScheme) private var colorScheme

    private var effectiveMode: CurioGalleryPresentationStyle {
        switch family {
        case .systemSmall:
            return .slideshow
        case .systemMedium:
            return entry.layoutStyle == .contactSheet ? .coverShelf : entry.layoutStyle
        case .systemLarge, .systemExtraLarge:
            return entry.layoutStyle == .slideshow ? .slideshow : .contactSheet
        default:
            return .slideshow
        }
    }

    private var destinationURL: URL {
        if effectiveMode == .slideshow, let item = entry.activeItem {
            return item.deepLinkURL(scheme: entry.snapshot.urlScheme)
        }
        if let col = entry.selectedCollection, !col.isPrivacyRedacted {
            return col.collectionDeepLinkURL(scheme: entry.snapshot.urlScheme)
        }
        if let first = entry.activeItem {
            return first.deepLinkURL(scheme: entry.snapshot.urlScheme)
        }
        return URL(string: "\(entry.snapshot.urlScheme)://collections")!
    }

    var body: some View {
        Group {
            if let col = entry.selectedCollection, col.isPrivacyRedacted {
                redactedVaultView(col)
            } else if entry.items.isEmpty {
                emptyGalleryView
            } else {
                switch effectiveMode {
                case .slideshow:
                    slideshowForegroundView
                case .coverShelf:
                    threeCoverShelfView
                case .contactSheet:
                    contactSheetGridView
                }
            }
        }
        .widgetURL(destinationURL)
        .containerBackground(for: .widget) {
            backgroundSurface
        }
    }

    // MARK: Full-Bleed / Editorial / Stepped Container Backgrounds

    @ViewBuilder
    private var backgroundSurface: some View {
        if let col = entry.selectedCollection, col.isPrivacyRedacted {
            LinearGradient(
                colors: [CurioWidgetColor.obsidianTop, CurioWidgetColor.obsidianBottom],
                startPoint: .top,
                endPoint: .bottom
            )
        } else if entry.items.isEmpty {
            Color.clear
        } else {
            switch effectiveMode {
            case .slideshow:
                slideshowBackdrop
            case .coverShelf:
                shelfGradientBackdrop
            case .contactSheet:
                contactSheetSteppedBackdrop
            }
        }
    }

    @ViewBuilder
    private var slideshowBackdrop: some View {
        if let item = entry.activeItem {
            let accent = CurioWidgetColor.color(hex: item.collectionAccentHex)
            GeometryReader { geo in
                ZStack {
                    if let photo = CurioWidgetImageLoader.loadThumbnail(sha256: item.coverMediaSHA256) {
                        photo
                            .resizable()
                            .scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                    } else {
                        LinearGradient(
                            colors: [
                                accent.opacity(0.92),
                                Color(.sRGB, red: 0.08, green: 0.10, blue: 0.17, opacity: 1.0)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        let watermarkSide = min(geo.size.width, geo.size.height) * 0.44
                        Image(systemName: CurioWidgetColor.outlineIcon(item.collectionIconName))
                            .resizable()
                            .scaledToFit()
                            .fontWeight(.bold)
                            .frame(width: watermarkSide, height: watermarkSide)
                            .foregroundStyle(Color.white.opacity(0.14))
                            .offset(x: geo.size.width * 0.22, y: -geo.size.height * 0.06)
                    }

                    // Unblurred WCAG contrast-solved bottom vignette
                    let vignetteBase: Color = item.usesDarkContrastPill ? .white : .black
                    LinearGradient(
                        stops: [
                            .init(color: vignetteBase.opacity(0.02), location: 0.0),
                            .init(color: vignetteBase.opacity(0.14), location: 0.48),
                            .init(color: vignetteBase.opacity(max(0.54, item.vignettePeakOpacity)), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var shelfGradientBackdrop: some View {
        let hex = entry.selectedCollection?.accentHex ?? entry.activeItem?.collectionAccentHex ?? "#FF9500"
        let base = CurioWidgetColor.color(hex: hex)
        LinearGradient(
            colors: [
                base.opacity(0.95),
                base,
                Color(.sRGB, red: 0.12, green: 0.10, blue: 0.15, opacity: 0.96)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    @ViewBuilder
    private var contactSheetSteppedBackdrop: some View {
        GeometryReader { geo in
            let isDark = colorScheme == .dark
            let base = isDark
                ? Color(.sRGB, red: 0.12, green: 0.125, blue: 0.15, opacity: 1.0)
                : Color(.sRGB, red: 0.915, green: 0.918, blue: 0.941, opacity: 1.0)
            let stepTint: Color = isDark ? .white : .white

            ZStack(alignment: .top) {
                base
                stepTint
                    .opacity(isDark ? 0.04 : 0.36)
                    .frame(height: geo.size.height * 0.34)
                    .offset(y: geo.size.height * 0.31)
                stepTint
                    .opacity(isDark ? 0.08 : 0.62)
                    .frame(height: geo.size.height * 0.28)
                    .offset(y: geo.size.height * 0.65)
                stepTint
                    .opacity(isDark ? 0.12 : 0.85)
                    .frame(height: geo.size.height * 0.09)
                    .offset(y: geo.size.height * 0.91)
            }
        }
    }

    // MARK: Mode A — Photos-Inspired Full-Bleed Slideshow (`Small`, `Medium`, `Large`)

    @ViewBuilder
    private var slideshowForegroundView: some View {
        if let item = entry.activeItem {
            let fullColor = (renderingMode == .fullColor && showsBackground)
            let textInk: Color = fullColor
                ? (item.usesDarkContrastPill ? Color(.sRGB, red: 0.07, green: 0.08, blue: 0.11, opacity: 1.0) : .white)
                : .primary

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    HStack(spacing: 4) {
                        Image(systemName: CurioWidgetColor.outlineIcon(item.collectionIconName))
                            .font(.caption2.weight(.bold))
                        Text("\(item.collectionTitle.uppercased()) — \((entry.activeIndex % max(1, entry.items.count)) + 1)/\(entry.items.count)")
                            .font(.caption2.weight(.semibold))
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                    .foregroundStyle(fullColor ? .white : .primary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        (fullColor ? Color.black.opacity(0.38) : Color.primary.opacity(0.12)),
                        in: Capsule()
                    )
                    .widgetAccentable()

                    Spacer(minLength: 0)
                }

                Spacer(minLength: 4)

                HStack(alignment: .bottom, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font((family == .systemSmall ? Font.callout : .title3).weight(.bold))
                            .foregroundStyle(textInk)
                            .lineLimit(family == .systemSmall ? 2 : 1)
                            .privacySensitive()

                        let meta: String = {
                            var parts: [String] = []
                            if !item.subtitle.isEmpty { parts.append(item.subtitle) }
                            if !item.badgeText.isEmpty && item.badgeText != item.subtitle { parts.append(item.badgeText) }
                            return parts.isEmpty ? item.collectionTitle : parts.joined(separator: " — ")
                        }()
                        Text(meta.uppercased())
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(textInk.opacity(0.82))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 2)

                    if entry.items.count > 1 {
                        let btnSize: CGFloat = family == .systemSmall ? 32 : 38
                        Button(intent: CurioStepGallerySlideIntent(scopeKey: entry.scopeKey)) {
                            Image(systemName: "chevron.right")
                                .font((family == .systemSmall ? Font.caption : .footnote).weight(.bold))
                                .foregroundStyle(fullColor ? .white : .primary)
                                .frame(width: btnSize, height: btnSize)
                                .background(
                                    (fullColor ? Color.white.opacity(0.32) : Color.primary.opacity(0.16)),
                                    in: Circle()
                                )
                                .frame(width: 44, height: 44, alignment: .trailing)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .widgetAccentable()
                        .accessibilityLabel("Next document in slideshow")
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    // MARK: Mode B — Books-Inspired 3-Cover Editorial Shelf (`Medium`)

    @ViewBuilder
    private var threeCoverShelfView: some View {
        let fullColor = (renderingMode == .fullColor && showsBackground)
        let fg: Color = fullColor ? .white : .primary
        let headerTitle = entry.selectedCollection?.displayTitle ?? "Featured Shelf"
        let headerIcon = entry.selectedCollection.map { CurioWidgetColor.outlineIcon($0.iconName) } ?? "books.vertical"
        let shelfItems = Array(entry.items.prefix(3))

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(headerTitle)
                    .font(.system(.subheadline, design: .serif).weight(.bold))
                    .foregroundStyle(fg)
                    .lineLimit(1)
                Spacer()
                Image(systemName: headerIcon)
                    .symbolVariant(.fill)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(fg.opacity(0.9))
                    .widgetAccentable()
            }

            HStack(spacing: 12) {
                ForEach(Array(shelfItems.enumerated()), id: \.element.id) { idx, item in
                    Link(destination: item.deepLinkURL(scheme: entry.snapshot.urlScheme)) {
                        shelfCoverCard(item, fullColor: fullColor)
                    }
                    if idx < shelfItems.count - 1 {
                        Spacer(minLength: 4)
                    }
                }
                if shelfItems.count < 3 {
                    Spacer(minLength: 0)
                }
            }
            .frame(maxHeight: .infinity)

            HStack(spacing: 10) {
                if let progress = entry.selectedCollection?.gaugeProgress {
                    HStack(spacing: 4) {
                        Image(systemName: "circle.lefthalf.filled")
                            .font(.caption2.weight(.semibold))
                            .widgetAccentable()
                        Text("\(Int((progress * 100).rounded()))% completed")
                            .font(.caption2.weight(.semibold))
                    }
                }
                HStack(spacing: 4) {
                    Image(systemName: "square.stack")
                        .font(.caption2.weight(.semibold))
                        .widgetAccentable()
                    Text(entry.selectedCollection?.formattedItemCount ?? "\(entry.items.count) featured items")
                        .font(.caption2.weight(.semibold))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(fg.opacity(0.84))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func shelfCoverCard(_ item: CurioWidgetItemPreview, fullColor: Bool) -> some View {
        let accent = CurioWidgetColor.color(hex: item.collectionAccentHex)
        Group {
            if let img = CurioWidgetImageLoader.loadThumbnail(sha256: item.coverMediaSHA256) {
                img
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack(alignment: .bottomLeading) {
                    LinearGradient(
                        colors: [
                            fullColor ? accent : Color.primary.opacity(0.22),
                            fullColor ? Color.black.opacity(0.75) : Color.primary.opacity(0.10)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Text(item.title)
                        .font(.system(.caption2, design: .serif).weight(.bold))
                        .foregroundStyle(fullColor ? .white : .primary)
                        .lineLimit(3)
                        .padding(5)
                }
            }
        }
        .frame(width: 52, height: 74)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .shadow(color: Color.black.opacity(fullColor ? 0.34 : 0.12), radius: 5, x: 0, y: 3)
    }

    // MARK: Mode C — Files-Inspired Stepped 3x3 / 4x3 Visual Vault Contact Sheet (`Large`, `Extra Large`)

    @ViewBuilder
    private var contactSheetGridView: some View {
        let columnsCount = (family == .systemExtraLarge) ? 4 : 3
        let maxCells = columnsCount * 3
        let cells = Array(entry.items.prefix(maxCells))
        let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: columnsCount)

        LazyVGrid(columns: cols, alignment: .center, spacing: 16) {
            ForEach(Array(cells.enumerated()), id: \.element.id) { idx, item in
                Link(destination: item.deepLinkURL(scheme: entry.snapshot.urlScheme)) {
                    VStack(spacing: 6) {
                        ZStack(alignment: .bottom) {
                            let isPortrait = (idx % 3 == 0)
                            let w: CGFloat = isPortrait ? 46 : 74
                            let h: CGFloat = isPortrait ? 62 : 48
                            contactThumb(item, width: w, height: h)
                        }
                        .frame(height: 64, alignment: .bottom)

                        Text(item.title)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.top, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder
    private func contactThumb(_ item: CurioWidgetItemPreview, width: CGFloat, height: CGFloat) -> some View {
        let accent = CurioWidgetColor.color(hex: item.collectionAccentHex)
        Group {
            if let img = CurioWidgetImageLoader.loadThumbnail(sha256: item.coverMediaSHA256) {
                img
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    (renderingMode == .fullColor ? accent.opacity(0.88) : Color.primary.opacity(0.16))
                    Image(systemName: CurioWidgetColor.outlineIcon(item.collectionIconName))
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(renderingMode == .fullColor ? .white : .primary)
                        .widgetAccentable()
                }
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .shadow(color: Color.black.opacity(0.14), radius: 3, x: 0, y: 2)
    }

    // MARK: Redacted & Empty States

    @ViewBuilder
    private func redactedVaultView(_ col: CurioWidgetCollectionSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "lock.shield.fill")
                .font(.title3)
                .foregroundStyle(.white)
                .widgetAccentable()
            Spacer(minLength: 2)
            Text(col.displayTitle)
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white)
                .privacySensitive()
            Text("Gallery previews stay hidden while protected.")
                .font(.caption2)
                .foregroundStyle(Color.white.opacity(0.65))
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var emptyGalleryView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.title3)
                .foregroundStyle(.tint)
                .widgetAccentable()
            Spacer(minLength: 2)
            Text("Curio Gallery")
                .font(.subheadline.weight(.semibold))
            Text("Add cover artwork to your collections to showcase them here.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - 3. Widget Declaration (`CurioGallerySlideshowWidget`)

public struct CurioGallerySlideshowWidget: Widget {
    public let kind: String = "com.curiodb.widget.gallerySlideshow"

    public init() {}

    public var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: CurioGalleryWidgetConfigurationIntent.self,
            provider: CurioGallerySlideshowProvider()
        ) { entry in
            CurioGallerySlideshowWidgetView(entry: entry)
        }
        .configurationDisplayName("Gallery & Shelf")
        .description("Showcase document cover art as an interactive slideshow, 3-cover shelf, or visual contact sheet.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}
