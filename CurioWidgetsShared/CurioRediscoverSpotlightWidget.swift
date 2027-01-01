import AppIntents
import CurioCore
import SwiftUI
import WidgetKit

// MARK: - 2. Rediscover Spotlight Entry & Timeline Provider

public struct CurioRediscoverSpotlightEntry: TimelineEntry {
    public let date: Date
    public let snapshot: CurioWidgetSnapshot
    public let item: CurioWidgetItemPreview?
    public let scopeKey: String
    public let scopedCollectionTitle: String?

    public init(
        date: Date,
        snapshot: CurioWidgetSnapshot,
        item: CurioWidgetItemPreview?,
        scopeKey: String,
        scopedCollectionTitle: String?
    ) {
        self.date = date
        self.snapshot = snapshot
        self.item = item
        self.scopeKey = scopeKey
        self.scopedCollectionTitle = scopedCollectionTitle
    }
}

public struct CurioRediscoverSpotlightProvider: AppIntentTimelineProvider {
    public typealias Entry = CurioRediscoverSpotlightEntry
    public typealias Intent = CurioSelectRediscoverWidgetIntent

    public init() {}

    public func placeholder(in context: Context) -> CurioRediscoverSpotlightEntry {
        let sample = CurioWidgetSampleSnapshot.placeholderSnapshot()
        return makeEntry(from: sample, configuration: CurioSelectRediscoverWidgetIntent(), date: Date())
    }

    public func snapshot(for configuration: CurioSelectRediscoverWidgetIntent, in context: Context) async -> CurioRediscoverSpotlightEntry {
        if context.isPreview {
            let sample = CurioWidgetSampleSnapshot.placeholderSnapshot()
            return makeEntry(from: sample, configuration: configuration, date: Date())
        }
        let loaded = CurioWidgetSnapshot.load() ?? CurioWidgetSnapshot(generatedAt: Date())
        return makeEntry(from: loaded, configuration: configuration, date: Date())
    }

    public func timeline(for configuration: CurioSelectRediscoverWidgetIntent, in context: Context) async -> Timeline<CurioRediscoverSpotlightEntry> {
        let now = Date()
        let loaded = CurioWidgetSnapshot.load() ?? CurioWidgetSnapshot(generatedAt: now)
        let entry = makeEntry(from: loaded, configuration: configuration, date: now)
        let refresh = Calendar.current.date(byAdding: .hour, value: 1, to: now) ?? now.addingTimeInterval(3_600)
        return Timeline(entries: [entry], policy: .after(refresh))
    }

    private func makeEntry(
        from snapshot: CurioWidgetSnapshot,
        configuration: CurioSelectRediscoverWidgetIntent,
        date: Date
    ) -> CurioRediscoverSpotlightEntry {
        let scopeID = configuration.collection?.id
        let scopeKey = scopeID.map { "rediscover.\($0.uuidString)" } ?? "rediscover.all"

        let scopedCol = scopeID.flatMap { id in
            snapshot.unlockedCollections.first(where: { $0.id == id })
        }

        let pool: [CurioWidgetItemPreview] = {
            if let scopedCol {
                return scopedCol.recentItems
            }
            if !snapshot.rediscoverItems.isEmpty {
                return snapshot.rediscoverItems
            }
            if !snapshot.galleryItems.isEmpty {
                return snapshot.galleryItems
            }
            return snapshot.unlockedCollections.flatMap(\.recentItems)
        }()

        let chosen: CurioWidgetItemPreview? = {
            guard !pool.isEmpty else { return nil }
            let daySeed = Calendar.current.ordinality(of: .day, in: .year, for: date) ?? 1
            let offset = CurioWidgetInteractiveState.rediscoverOffset(for: scopeKey)
            return pool[abs(daySeed + offset) % pool.count]
        }()

        return CurioRediscoverSpotlightEntry(
            date: date,
            snapshot: snapshot,
            item: chosen,
            scopeKey: scopeKey,
            scopedCollectionTitle: scopedCol?.displayTitle
        )
    }
}

// MARK: - 3. Rediscover Spotlight Widget View (`Small`, `Medium`, `Large`)

struct CurioRediscoverSpotlightWidgetView: View {
    let entry: CurioRediscoverSpotlightEntry

    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.colorScheme) private var colorScheme

    private var isAppLockedRedacted: Bool {
        entry.snapshot.isAppLockEnabled
            && entry.snapshot.unlockedCollections.isEmpty
            && (!entry.snapshot.collections.isEmpty || entry.snapshot.hasProtectedVaults)
    }

    private var destinationURL: URL {
        entry.item?.deepLinkURL(scheme: entry.snapshot.urlScheme) ?? entry.snapshot.homeDeepLinkURL()
    }

    private var sparkleAccent: Color {
        CurioWidgetColor.accessibleAccent(hex: "#AF52DE", colorScheme: colorScheme)
    }

    var body: some View {
        Group {
            if isAppLockedRedacted {
                lockedShieldView
            } else if let item = entry.item {
                switch family {
                case .systemSmall:
                    smallSpotlightCard(item)
                case .systemMedium:
                    mediumSpotlightCard(item)
                case .systemLarge:
                    largeSpotlightCard(item)
                #if os(iOS)
                case .accessoryRectangular:
                    lockScreenSpotlightView(item)
                #endif
                default:
                    mediumSpotlightCard(item)
                }
            } else {
                emptySpotlightView
            }
        }
        .widgetURL(destinationURL)
        .containerBackground(for: .widget) {
            spotlightContainerBackground
        }
    }

    @ViewBuilder
    private var spotlightContainerBackground: some View {
        if renderingMode == .fullColor {
            if family == .systemLarge,
               let item = entry.item,
               let cover = CurioWidgetImageLoader.loadThumbnail(sha256: item.coverMediaSHA256) {
                GeometryReader { proxy in
                    ZStack {
                        cover
                            .resizable()
                            .scaledToFill()
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .clipped()

                        LinearGradient(
                            colors: [
                                Color.black.opacity(0.28),
                                Color.black.opacity(0.42),
                                Color.black.opacity(max(0.76, item.vignettePeakOpacity))
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                }
            } else {
                ZStack {
                    CurioWidgetColor.bentoCanvasBackground(colorScheme: colorScheme)
                    LinearGradient(
                        colors: [
                            sparkleAccent.opacity(colorScheme == .dark ? 0.16 : 0.08),
                            Color.clear
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
        } else {
            Color.clear
        }
    }

    // MARK: Small — Editorial Rediscover Card

    @ViewBuilder
    private func smallSpotlightCard(_ item: CurioWidgetItemPreview) -> some View {
        let colAccent = CurioWidgetColor.accessibleAccent(hex: item.collectionAccentHex, colorScheme: colorScheme)

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .symbolVariant(.none)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(renderingMode == .fullColor ? sparkleAccent : .primary)
                Text("Rediscover")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(renderingMode == .fullColor ? sparkleAccent : .secondary)
                    .lineLimit(1)

                Spacer(minLength: 2)

                shuffleButton
            }

            Spacer(minLength: 0)

            Text(item.title)
                .font(.footnote.weight(.bold))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .privacySensitive()

            if !item.subtitle.isEmpty {
                Text(item.subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .privacySensitive()
            }

            HStack(spacing: 4) {
                Image(systemName: CurioWidgetColor.outlineIcon(item.collectionIconName))
                    .symbolVariant(.none)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(renderingMode == .fullColor ? colAccent : .secondary)
                Text(item.collectionTitle)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .privacySensitive()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: Medium — Workspace Home Rediscover Card + Cover Art + Shuffle

    @ViewBuilder
    private func mediumSpotlightCard(_ item: CurioWidgetItemPreview) -> some View {
        let colAccent = CurioWidgetColor.accessibleAccent(hex: item.collectionAccentHex, colorScheme: colorScheme)
        let cover = CurioWidgetImageLoader.loadThumbnail(sha256: item.coverMediaSHA256)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .symbolVariant(.none)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(renderingMode == .fullColor ? sparkleAccent : .primary)

                Text("Rediscover")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(renderingMode == .fullColor ? sparkleAccent : .secondary)

                HStack(spacing: 4) {
                    Image(systemName: CurioWidgetColor.outlineIcon(item.collectionIconName))
                        .symbolVariant(.none)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(renderingMode == .fullColor ? colAccent : .secondary)
                    Text(item.collectionTitle)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .privacySensitive()
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(
                    (renderingMode == .fullColor ? colAccent.opacity(0.13) : Color.primary.opacity(0.08)),
                    in: Capsule()
                )

                Spacer(minLength: 4)

                shuffleButton
            }

            HStack(alignment: .center, spacing: 12) {
                if let cover {
                    cover
                        .resizable()
                        .scaledToFill()
                        .frame(width: 66, height: 66)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.6)
                        )
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .privacySensitive()

                    let excerpt = item.snippetQuote.isEmpty ? item.subtitle : item.snippetQuote
                    if !excerpt.isEmpty {
                        Text(excerpt)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .privacySensitive()
                    }

                    if !item.badgeText.isEmpty {
                        Text(item.badgeText)
                            .font(.caption2.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(renderingMode == .fullColor ? colAccent : .secondary)
                            .lineLimit(1)
                            .privacySensitive()
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: Large — Full Editorial Feature Poster or Clean Bento Card

    @ViewBuilder
    private func largeSpotlightCard(_ item: CurioWidgetItemPreview) -> some View {
        let hasFullBleedCover = renderingMode == .fullColor && CurioWidgetImageLoader.loadThumbnail(sha256: item.coverMediaSHA256) != nil
        let fgPrimary: Color = hasFullBleedCover ? .white : .primary
        let fgSecondary: Color = hasFullBleedCover ? .white.opacity(0.84) : .secondary
        let colAccent = CurioWidgetColor.accessibleAccent(hex: item.collectionAccentHex, colorScheme: hasFullBleedCover ? .dark : colorScheme)

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .symbolVariant(.none)
                        .font(.caption2.weight(.bold))
                    Text("REDISCOVER")
                        .font(.caption2.weight(.bold))
                        .tracking(0.5)
                }
                .foregroundStyle(hasFullBleedCover ? .white : (renderingMode == .fullColor ? sparkleAccent : .primary))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    hasFullBleedCover ? Color.black.opacity(0.42) : sparkleAccent.opacity(0.14),
                    in: Capsule()
                )

                Spacer()

                Button(intent: CurioShuffleRediscoverIntent(scopeKey: entry.scopeKey)) {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(fgPrimary)
                        .frame(width: 28, height: 28)
                        .background(
                            hasFullBleedCover ? Color.black.opacity(0.42) : Color.primary.opacity(0.10),
                            in: Circle()
                        )
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 8)

            if !hasFullBleedCover {
                Image(systemName: CurioWidgetColor.outlineIcon(item.collectionIconName))
                    .symbolVariant(.none)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(renderingMode == .fullColor ? colAccent : .primary)
                    .frame(width: 54, height: 54)
                    .background(
                        (renderingMode == .fullColor ? colAccent.opacity(0.15) : Color.primary.opacity(0.10)),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Image(systemName: CurioWidgetColor.outlineIcon(item.collectionIconName))
                        .symbolVariant(.none)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(hasFullBleedCover ? .white.opacity(0.9) : colAccent)
                    Text(item.collectionTitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(fgSecondary)
                        .lineLimit(1)
                        .privacySensitive()
                    if !item.badgeText.isEmpty {
                        Text("— \(item.badgeText)")
                            .font(.caption.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(fgPrimary)
                            .lineLimit(1)
                            .privacySensitive()
                    }
                }

                Text(item.title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(fgPrimary)
                    .lineLimit(2)
                    .privacySensitive()

                let excerpt = item.snippetQuote.isEmpty ? item.subtitle : item.snippetQuote
                if !excerpt.isEmpty {
                    Text(excerpt)
                        .font(.footnote)
                        .foregroundStyle(fgSecondary)
                        .lineLimit(3)
                        .privacySensitive()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    #if os(iOS)
    @ViewBuilder
    private func lockScreenSpotlightView(_ item: CurioWidgetItemPreview) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.caption2.weight(.bold))
                    .widgetAccentable()
                Text(item.collectionTitle)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text(item.title)
                .font(.caption.weight(.bold))
                .lineLimit(1)
            let sub = item.subtitle.isEmpty ? item.snippetQuote : item.subtitle
            if !sub.isEmpty {
                Text(sub)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .privacySensitive()
    }
    #endif

    @ViewBuilder
    private var shuffleButton: some View {
        Button(intent: CurioShuffleRediscoverIntent(scopeKey: entry.scopeKey)) {
            Image(systemName: "arrow.clockwise")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .background(Color.primary.opacity(0.08), in: Circle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var lockedShieldView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "lock.shield")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.tint)
                .widgetAccentable()
            Spacer(minLength: 2)
            Text("Curio Is Locked")
                .font(.footnote.weight(.bold))
            Text("Unlock Curio with biometrics to view Rediscover highlights.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var emptySpotlightView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "sparkles")
                .font(.title3.weight(.semibold))
                .foregroundStyle(renderingMode == .fullColor ? sparkleAccent : .primary)
                .widgetAccentable()
            Spacer(minLength: 2)
            Text("Rediscover")
                .font(.subheadline.weight(.semibold))
            Text("Add documents or notes to surface daily highlights from your library.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - 4. Widget Declaration (`CurioRediscoverSpotlightWidget`)

public struct CurioRediscoverSpotlightWidget: Widget {
    public let kind: String = "com.curiodb.widget.rediscover"

    public init() {}

    private var supportedFamiliesList: [WidgetFamily] {
        #if os(iOS)
        return [.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular]
        #else
        return [.systemSmall, .systemMedium, .systemLarge]
        #endif
    }

    public var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: CurioSelectRediscoverWidgetIntent.self,
            provider: CurioRediscoverSpotlightProvider()
        ) { entry in
            CurioRediscoverSpotlightWidgetView(entry: entry)
        }
        .configurationDisplayName("Rediscover Spotlight")
        .description("Daily spotlight card with instant shuffle to revisit notes, quotes, books, and items from your library.")
        .supportedFamilies(supportedFamiliesList)
    }
}
