import AppIntents
import CurioCore
import SwiftUI
import WidgetKit

// MARK: - 1. Workspace Home Bento Widget Entry & Provider

public struct CurioWorkspaceHomeEntry: TimelineEntry {
    public let date: Date
    public let snapshot: CurioWidgetSnapshot
    public let featuredRediscover: CurioWidgetItemPreview?

    public init(
        date: Date,
        snapshot: CurioWidgetSnapshot,
        featuredRediscover: CurioWidgetItemPreview?
    ) {
        self.date = date
        self.snapshot = snapshot
        self.featuredRediscover = featuredRediscover
    }
}

public struct CurioWorkspaceHomeProvider: TimelineProvider {
    public init() {}

    public func placeholder(in context: Context) -> CurioWorkspaceHomeEntry {
        let sample = CurioWidgetSampleSnapshot.placeholderSnapshot()
        return makeEntry(from: sample, date: Date())
    }

    public func getSnapshot(in context: Context, completion: @escaping (CurioWorkspaceHomeEntry) -> Void) {
        if context.isPreview {
            let sample = CurioWidgetSampleSnapshot.placeholderSnapshot()
            completion(makeEntry(from: sample, date: Date()))
            return
        }
        let loaded = CurioWidgetSnapshot.load() ?? CurioWidgetSnapshot(generatedAt: Date())
        completion(makeEntry(from: loaded, date: Date()))
    }

    public func getTimeline(in context: Context, completion: @escaping (Timeline<CurioWorkspaceHomeEntry>) -> Void) {
        let now = Date()
        let loaded = CurioWidgetSnapshot.load() ?? CurioWidgetSnapshot(generatedAt: now)
        let entry = makeEntry(from: loaded, date: now)
        let refresh = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1_800)
        completion(Timeline(entries: [entry], policy: .after(refresh)))
    }

    private func makeEntry(from snapshot: CurioWidgetSnapshot, date: Date) -> CurioWorkspaceHomeEntry {
        let pool: [CurioWidgetItemPreview] = {
            if !snapshot.rediscoverItems.isEmpty { return snapshot.rediscoverItems }
            if !snapshot.pinnedItems.isEmpty { return snapshot.pinnedItems }
            return snapshot.unlockedCollections.flatMap(\.recentItems)
        }()
        let featured: CurioWidgetItemPreview? = {
            guard !pool.isEmpty else { return nil }
            let daySeed = Calendar.current.ordinality(of: .day, in: .year, for: date) ?? 1
            let offset = CurioWidgetInteractiveState.rediscoverOffset(for: "home")
            return pool[abs(daySeed + offset) % pool.count]
        }()
        return CurioWorkspaceHomeEntry(
            date: date,
            snapshot: snapshot,
            featuredRediscover: featured
        )
    }
}

// MARK: - 2. Workspace Home Bento View (`Small`, `Medium`, `Large`, `Extra Large`)

struct CurioWorkspaceHomeWidgetView: View {
    let entry: CurioWorkspaceHomeEntry

    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.colorScheme) private var colorScheme

    private var isAppLockedRedacted: Bool {
        entry.snapshot.isAppLockEnabled
            && entry.snapshot.unlockedCollections.isEmpty
            && (!entry.snapshot.collections.isEmpty || entry.snapshot.hasProtectedVaults)
    }

    private var cardSurface: Color {
        guard renderingMode == .fullColor && showsBackground else {
            return Color.primary.opacity(0.08)
        }
        return CurioWidgetColor.bentoCardSurface(colorScheme: colorScheme)
    }

    private var cardBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.06)
    }

    var body: some View {
        Group {
            if isAppLockedRedacted {
                lockedShieldView
            } else if entry.snapshot.collections.isEmpty {
                emptyWorkspaceView
            } else {
                switch family {
                case .systemSmall:
                    smallHomeBentoView
                case .systemMedium:
                    mediumHomeBentoView
                case .systemLarge:
                    largeHomeBentoView
                case .systemExtraLarge:
                    extraLargeHomeBentoView
                #if os(iOS)
                case .accessoryRectangular:
                    lockScreenHomeSummaryView
                #endif
                default:
                    mediumHomeBentoView
                }
            }
        }
        .widgetURL(entry.snapshot.homeDeepLinkURL())
        .containerBackground(for: .widget) {
            CurioWidgetColor.bentoCanvasBackground(colorScheme: colorScheme)
        }
    }

    // MARK: Small — Workspace Pulse Card

    @ViewBuilder
    private var smallHomeBentoView: some View {
        let unlockedCount = entry.snapshot.unlockedCollections.count
        let totalItems = entry.snapshot.totalUnlockedDocumentsCount
        let pinnedCount = entry.snapshot.pinnedItems.count

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "house")
                    .symbolVariant(.none)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 24, height: 24)
                    .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .widgetAccentable()

                Text("Home")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 2)

                Link(destination: entry.snapshot.quickAddDeepLinkURL()) {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.primary)
                        .frame(width: 24, height: 24)
                        .background(Color.primary.opacity(0.10), in: Circle())
                }
                .widgetAccentable()
            }

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 1) {
                Text("\(totalItems)")
                    .font(.system(.title, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .privacySensitive()

                Text("\(unlockedCount) \(unlockedCount == 1 ? "collection" : "collections")")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            HStack(spacing: 6) {
                miniStatChip(icon: "pin", value: "\(pinnedCount)")
                if !entry.snapshot.isOfflineModeEnabled && entry.snapshot.webClipsTotalCount > 0 {
                    miniStatChip(icon: "globe", value: "\(entry.snapshot.webClipsTotalCount)")
                } else if let score = entry.snapshot.workspaceHealth?.overallScore {
                    miniStatChip(icon: "sparkles", value: "\(score)%")
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: Medium — 2x2 Bento Collections + Quick Actions Strip

    @ViewBuilder
    private var mediumHomeBentoView: some View {
        let topCollections = Array(entry.snapshot.unlockedCollections.prefix(4))

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "house")
                        .symbolVariant(.none)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tint)
                        .widgetAccentable()
                    Text("Workspace")
                        .font(.footnote.weight(.bold))
                        .lineLimit(1)
                    Text("\(entry.snapshot.totalUnlockedDocumentsCount)")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 4)

                HStack(spacing: 6) {
                    quickActionCircleLink(
                        icon: "magnifyingglass",
                        url: entry.snapshot.searchDeepLinkURL(),
                        label: "Search"
                    )
                    quickActionCircleLink(
                        icon: "barcode.viewfinder",
                        url: entry.snapshot.barcodeScanDeepLinkURL(),
                        label: "Scan"
                    )
                    quickActionCircleLink(
                        icon: "plus",
                        url: entry.snapshot.quickAddDeepLinkURL(),
                        label: "New Item"
                    )
                }
            }

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
                spacing: 8
            ) {
                ForEach(topCollections) { col in
                    bentoCollectionTile(col, compact: true)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Large — Workspace Header + 2x2 Bento Collections + Rediscover / Recent Card

    @ViewBuilder
    private var largeHomeBentoView: some View {
        let topCollections = Array(entry.snapshot.unlockedCollections.prefix(4))

        VStack(alignment: .leading, spacing: 10) {
            // Header + Action Strip
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Image(systemName: "house")
                            .symbolVariant(.none)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                            .widgetAccentable()
                        Text("Curio Home")
                            .font(.subheadline.weight(.bold))
                            .lineLimit(1)
                    }
                    Text("\(entry.snapshot.unlockedCollections.count) collections, \(entry.snapshot.totalUnlockedDocumentsCount) items")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                HStack(spacing: 6) {
                    quickActionPillLink(
                        title: "Search",
                        icon: "magnifyingglass",
                        url: entry.snapshot.searchDeepLinkURL()
                    )
                    quickActionPillLink(
                        title: "Add",
                        icon: "plus",
                        url: entry.snapshot.quickAddDeepLinkURL()
                    )
                }
            }

            // 2x2 Bento Collection Cards
            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
                spacing: 8
            ) {
                ForEach(topCollections) { col in
                    bentoCollectionTile(col, compact: false)
                }
            }

            // Bottom Rediscover Spotlight or Pinned Strip
            if let spotlight = entry.featuredRediscover {
                rediscoverBentoBanner(spotlight)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Extra Large — Full Desktop / iPad Workspace Bento Studio

    @ViewBuilder
    private var extraLargeHomeBentoView: some View {
        let topCollections = Array(entry.snapshot.unlockedCollections.prefix(6))
        let recentOrPinned = Array(
            (entry.snapshot.pinnedItems.isEmpty
                ? entry.snapshot.unlockedCollections.flatMap(\.recentItems)
                : entry.snapshot.pinnedItems)
                .prefix(4)
        )

        HStack(alignment: .top, spacing: 12) {
            // Left 62%: Header + 3x2 Collection Bento Grid
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "house")
                        .symbolVariant(.none)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tint)
                        .widgetAccentable()
                    Text("Workspace Home")
                        .font(.headline.weight(.bold))
                    Text("\(entry.snapshot.totalUnlockedDocumentsCount) items")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()

                    Spacer()

                    HStack(spacing: 6) {
                        quickActionPillLink(
                            title: "Search",
                            icon: "magnifyingglass",
                            url: entry.snapshot.searchDeepLinkURL()
                        )
                        quickActionPillLink(
                            title: "Scan",
                            icon: "barcode.viewfinder",
                            url: entry.snapshot.barcodeScanDeepLinkURL()
                        )
                        quickActionPillLink(
                            title: "New Item",
                            icon: "plus",
                            url: entry.snapshot.quickAddDeepLinkURL()
                        )
                    }
                }

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 8),
                        GridItem(.flexible(), spacing: 8),
                        GridItem(.flexible(), spacing: 8)
                    ],
                    spacing: 8
                ) {
                    ForEach(topCollections) { col in
                        bentoCollectionTile(col, compact: false)
                    }
                }

                if let spotlight = entry.featuredRediscover {
                    rediscoverBentoBanner(spotlight)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            // Right 38%: Pinned / Recent Shelf Card
            VStack(alignment: .leading, spacing: 8) {
                Link(destination: entry.snapshot.pinnedDeepLinkURL()) {
                    HStack(spacing: 5) {
                        Image(systemName: entry.snapshot.pinnedItems.isEmpty ? "clock" : "pin")
                            .symbolVariant(.none)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                            .widgetAccentable()
                        Text(entry.snapshot.pinnedItems.isEmpty ? "Recent Items" : "Pinned Items")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.tertiary)
                    }
                }

                ForEach(Array(recentOrPinned.enumerated()), id: \.element.id) { idx, item in
                    let accent = CurioWidgetColor.accessibleAccent(hex: item.collectionAccentHex, colorScheme: colorScheme)
                    Link(destination: item.deepLinkURL(scheme: entry.snapshot.urlScheme)) {
                        HStack(spacing: 8) {
                            if let thumb = CurioWidgetImageLoader.loadThumbnail(sha256: item.coverMediaSHA256) {
                                thumb
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 30, height: 30)
                                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            } else {
                                Image(systemName: CurioWidgetColor.outlineIcon(item.collectionIconName))
                                    .symbolVariant(.none)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(renderingMode == .fullColor ? accent : .primary)
                                    .frame(width: 30, height: 30)
                                    .background(
                                        (renderingMode == .fullColor ? accent.opacity(0.14) : Color.primary.opacity(0.10)),
                                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    )
                                    .widgetAccentable()
                            }

                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                    .privacySensitive()
                                Text(item.subtitle.isEmpty ? item.collectionTitle : item.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    if idx < recentOrPinned.count - 1 {
                        Divider()
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(width: 214)
            .frame(maxHeight: .infinity, alignment: .topLeading)
            .background(cardSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(cardBorder, lineWidth: 0.75)
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Lock Screen Rectangular Summary

    #if os(iOS)
    @ViewBuilder
    private var lockScreenHomeSummaryView: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: "house")
                    .font(.caption2.weight(.semibold))
                    .widgetAccentable()
                Text("Curio Workspace")
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
            }
            Text("\(entry.snapshot.unlockedCollections.count) collections, \(entry.snapshot.totalUnlockedDocumentsCount) items")
                .font(.caption2.weight(.medium))
                .lineLimit(1)
            if let top = entry.snapshot.unlockedCollections.first {
                Text("\(top.displayTitle): \(top.primaryRollupValue)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .privacySensitive()
    }
    #endif

    // MARK: Shared Bento Subviews

    @ViewBuilder
    private func bentoCollectionTile(_ col: CurioWidgetCollectionSummary, compact: Bool) -> some View {
        let accent = CurioWidgetColor.accessibleAccent(hex: col.accentHex, colorScheme: colorScheme)
        let outlineIcon = CurioWidgetColor.outlineIcon(col.iconName)

        Link(destination: col.collectionDeepLinkURL(scheme: entry.snapshot.urlScheme)) {
            VStack(alignment: .leading, spacing: compact ? 4 : 6) {
                HStack(spacing: 6) {
                    Image(systemName: outlineIcon)
                        .symbolVariant(.none)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(renderingMode == .fullColor ? accent : .primary)
                        .frame(width: 22, height: 22)
                        .background(
                            (renderingMode == .fullColor ? accent.opacity(0.15) : Color.primary.opacity(0.10)),
                            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                        )
                        .widgetAccentable()

                    Spacer(minLength: 2)

                    Text(col.primaryRollupValue)
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .privacySensitive()
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(col.displayTitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .privacySensitive()

                    if !compact {
                        Text(col.formattedItemCount)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, compact ? 7 : 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardSurface, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(cardBorder, lineWidth: 0.75)
            )
        }
    }

    @ViewBuilder
    private func rediscoverBentoBanner(_ item: CurioWidgetItemPreview) -> some View {
        let sparkle = CurioWidgetColor.accessibleAccent(hex: "#AF52DE", colorScheme: colorScheme)

        Link(destination: item.deepLinkURL(scheme: entry.snapshot.urlScheme)) {
            HStack(spacing: 10) {
                if let thumb = CurioWidgetImageLoader.loadThumbnail(sha256: item.coverMediaSHA256) {
                    thumb
                        .resizable()
                        .scaledToFill()
                        .frame(width: 36, height: 36)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else {
                    Image(systemName: "sparkles")
                        .symbolVariant(.none)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(renderingMode == .fullColor ? sparkle : .primary)
                        .frame(width: 34, height: 34)
                        .background(
                            (renderingMode == .fullColor ? sparkle.opacity(0.14) : Color.primary.opacity(0.10)),
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                        .widgetAccentable()
                }

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text("REDISCOVER")
                            .font(.caption2.weight(.bold))
                            .tracking(0.4)
                            .foregroundStyle(renderingMode == .fullColor ? sparkle : .secondary)
                        Text("— \(item.collectionTitle)")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Text(item.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .privacySensitive()

                    let detail = item.snippetQuote.isEmpty ? item.subtitle : item.snippetQuote
                    if !detail.isEmpty {
                        Text(detail)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .privacySensitive()
                    }
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(cardBorder, lineWidth: 0.75)
            )
        }
    }

    @ViewBuilder
    private func miniStatChip(icon: String, value: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .symbolVariant(.none)
                .font(.caption2.weight(.semibold))
            Text(value)
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(cardSurface, in: Capsule())
        .overlay(Capsule().strokeBorder(cardBorder, lineWidth: 0.6))
    }

    @ViewBuilder
    private func quickActionCircleLink(icon: String, url: URL, label: String) -> some View {
        Link(destination: url) {
            Image(systemName: icon)
                .symbolVariant(.none)
                .font(.caption2.weight(.bold))
                .foregroundStyle(.primary)
                .frame(width: 24, height: 24)
                .background(cardSurface, in: Circle())
                .overlay(Circle().strokeBorder(cardBorder, lineWidth: 0.75))
        }
        .widgetAccentable()
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private func quickActionPillLink(title: String, icon: String, url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .symbolVariant(.none)
                    .font(.caption2.weight(.bold))
                Text(title)
                    .font(.caption2.weight(.semibold))
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(cardSurface, in: Capsule())
            .overlay(Capsule().strokeBorder(cardBorder, lineWidth: 0.75))
        }
        .widgetAccentable()
    }

    @ViewBuilder
    private var lockedShieldView: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "lock.shield")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.tint)
                .widgetAccentable()
            Spacer(minLength: 2)
            Text("Curio Is Locked")
                .font(.subheadline.weight(.bold))
            Text("Unlock Curio with biometrics to view your Workspace Home.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var emptyWorkspaceView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "house")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.tint)
                .widgetAccentable()
            Spacer(minLength: 2)
            Text("Curio Workspace")
                .font(.subheadline.weight(.semibold))
            Text("Open Curio to populate your collections and quick actions.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - 3. Widget Declaration (`CurioWorkspaceHomeWidget`)

public struct CurioWorkspaceHomeWidget: Widget {
    public let kind: String = "com.curiodb.widget.workspaceHome"

    public init() {}

    private var supportedFamiliesList: [WidgetFamily] {
        #if os(iOS)
        return [.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge, .accessoryRectangular]
        #else
        return [.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge]
        #endif
    }

    public var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: kind,
            provider: CurioWorkspaceHomeProvider()
        ) { entry in
            CurioWorkspaceHomeWidgetView(entry: entry)
        }
        .configurationDisplayName("Workspace Home")
        .description("Bento overview of your top collections, quick capture actions, and daily Rediscover spotlight.")
        .supportedFamilies(supportedFamiliesList)
    }
}
