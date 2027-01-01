import AppIntents
import Charts
import CurioCore
import SwiftUI
import WidgetKit

// MARK: - 1. Collection Summary & Rollup Timeline Entry + Provider

public struct CurioCollectionSummaryEntry: TimelineEntry {
    public let date: Date
    public let urlScheme: String
    public let summary: CurioWidgetCollectionSummary?
    public let isEmptyWorkspace: Bool

    public init(
        date: Date,
        urlScheme: String = "curio",
        summary: CurioWidgetCollectionSummary?,
        isEmptyWorkspace: Bool = false
    ) {
        self.date = date
        self.urlScheme = urlScheme
        self.summary = summary
        self.isEmptyWorkspace = isEmptyWorkspace
    }
}

public struct CurioCollectionSummaryProvider: AppIntentTimelineProvider {
    public init() {}

    public func placeholder(in context: Context) -> CurioCollectionSummaryEntry {
        let sample = CurioWidgetSampleSnapshot.placeholderSnapshot()
        return CurioCollectionSummaryEntry(
            date: Date(),
            urlScheme: sample.urlScheme,
            summary: sample.collections.first
        )
    }

    public func snapshot(for configuration: SelectWidgetCollectionIntent, in context: Context) async -> CurioCollectionSummaryEntry {
        if context.isPreview {
            let sample = CurioWidgetSampleSnapshot.placeholderSnapshot()
            let chosen = configuration.collection.flatMap { sel in
                sample.collections.first { $0.id == sel.id }
            } ?? sample.collections.first
            return CurioCollectionSummaryEntry(date: Date(), urlScheme: sample.urlScheme, summary: chosen)
        }
        return makeEntry(for: configuration, now: Date())
    }

    public func timeline(for configuration: SelectWidgetCollectionIntent, in context: Context) async -> Timeline<CurioCollectionSummaryEntry> {
        let now = Date()
        let entry = makeEntry(for: configuration, now: now)
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1_800)
        return Timeline(entries: [entry], policy: .after(nextRefresh))
    }

    public func recommendations() -> [AppIntentRecommendation<SelectWidgetCollectionIntent>] {
        let unlocked = CurioWidgetSampleSnapshot.loadCurrentOrEmpty().unlockedCollections.prefix(4)
        return unlocked.map { col in
            let intent = SelectWidgetCollectionIntent(collection: CurioWidgetCollectionEntity(summary: col))
            return AppIntentRecommendation(intent: intent, description: Text(verbatim: col.displayTitle))
        }
    }

    private func makeEntry(for configuration: SelectWidgetCollectionIntent, now: Date) -> CurioCollectionSummaryEntry {
        guard let loaded = CurioWidgetSnapshot.load() else {
            return CurioCollectionSummaryEntry(
                date: now,
                urlScheme: "curio",
                summary: nil,
                isEmptyWorkspace: true
            )
        }

        if let selectedID = configuration.collection?.id,
           let matched = loaded.collections.first(where: { $0.id == selectedID }) {
            return CurioCollectionSummaryEntry(
                date: now,
                urlScheme: loaded.urlScheme,
                summary: matched,
                isEmptyWorkspace: false
            )
        }

        let fallback = loaded.unlockedCollections.first ?? loaded.collections.first
        return CurioCollectionSummaryEntry(
            date: now,
            urlScheme: loaded.urlScheme,
            summary: fallback,
            isEmptyWorkspace: fallback == nil
        )
    }
}

// MARK: - 2. Adaptive Multi-Family View (`Small`, `Medium`, `Large`, StandBy & Lock Screen)

struct CurioCollectionSummaryWidgetView: View {
    let entry: CurioCollectionSummaryEntry

    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.colorScheme) private var colorScheme

    private var cardSurface: Color {
        guard renderingMode == .fullColor && showsBackground else {
            return Color.primary.opacity(0.08)
        }
        return CurioWidgetColor.bentoCardSurface(colorScheme: colorScheme)
    }

    private var cardBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.06)
    }

    private var rootDeepLink: URL {
        if let summary = entry.summary {
            return summary.collectionDeepLinkURL(scheme: entry.urlScheme)
        }
        return URL(string: "\(entry.urlScheme)://collections")!
    }

    var body: some View {
        Group {
            if let card = entry.summary {
                populatedView(for: card)
            } else {
                emptyWorkspaceView
            }
        }
        .widgetURL(rootDeepLink)
        .containerBackground(for: .widget) {
            CurioWidgetColor.bentoCanvasBackground(colorScheme: colorScheme)
        }
    }

    @ViewBuilder
    private func populatedView(for card: CurioWidgetCollectionSummary) -> some View {
        switch family {
        case .systemSmall:
            smallSystemView(card)
        case .systemMedium:
            mediumSystemView(card)
        case .systemLarge:
            largeSystemView(card)
        #if os(iOS)
        case .accessoryCircular:
            circularLockScreenView(card)
        case .accessoryRectangular:
            rectangularLockScreenView(card)
        case .accessoryInline:
            inlineLockScreenView(card)
        #endif
        default:
            smallSystemView(card)
        }
    }

    // MARK: System Small (Home Screen, Mac Desktop, iPad Lock Screen & iPhone StandBy)

    @ViewBuilder
    private func smallSystemView(_ card: CurioWidgetCollectionSummary) -> some View {
        let accent = CurioWidgetColor.accessibleAccent(hex: card.accentHex, colorScheme: colorScheme)

        if card.isPrivacyRedacted {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "lock.shield.fill")
                    .font(.title3)
                    .foregroundStyle(renderingMode == .fullColor ? accent : .primary)
                    .widgetAccentable()
                Spacer(minLength: 2)
                Text(card.displayTitle)
                    .font(.footnote.weight(.bold))
                    .lineLimit(1)
                    .privacySensitive()
                Text("Protected with biometrics")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 8) {
                    collectionBadge(iconName: card.iconName, accent: accent, size: 28)

                    Spacer(minLength: 4)

                    if showsBackground {
                        Link(destination: card.quickAddDeepLinkURL(scheme: entry.urlScheme)) {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                                .foregroundStyle(renderingMode == .fullColor ? accent : Color.primary)
                                .widgetAccentable()
                        }
                        .accessibilityLabel("Add item to \(card.displayTitle)")
                    }
                }

                Spacer(minLength: 2)

                if let progress = card.gaugeProgress {
                    Text(card.primaryRollupValue)
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    ProgressView(value: progress)
                        .tint(renderingMode == .fullColor ? accent : nil)
                        .widgetAccentable()
                } else {
                    if card.trendPoints.count >= 2 {
                        miniSparkline(card.trendPoints, accent: accent)
                            .frame(height: 22)
                    }
                    Text(card.primaryRollupValue)
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(card.displayTitle)
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)

                    Text("\(card.primaryRollupLabel) — \(card.formattedItemCount)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    // MARK: System Medium (Summary + Sparkline Column & Top Recent Items with Cover Thumbnails)

    @ViewBuilder
    private func mediumSystemView(_ card: CurioWidgetCollectionSummary) -> some View {
        let accent = CurioWidgetColor.accessibleAccent(hex: card.accentHex, colorScheme: colorScheme)

        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    collectionBadge(iconName: card.iconName, accent: accent, size: 26)
                    Text(card.displayTitle)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .privacySensitive()
                }

                Spacer(minLength: 2)

                if !card.isPrivacyRedacted && card.trendPoints.count >= 2 {
                    miniSparkline(card.trendPoints, accent: accent)
                        .frame(height: 24)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(card.primaryRollupValue)
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .privacySensitive()

                    Text(card.primaryRollupLabel)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                if let second = card.secondaryRollups.first, !card.isPrivacyRedacted {
                    Text("\(second.label): \(second.value)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text(card.formattedItemCount)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

            Divider()

            recentItemsColumn(card, accent: accent, limit: 3)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    // MARK: System Large (Hero Summary Strip + Mini Trend + 5 Rich Recent Items)

    @ViewBuilder
    private func largeSystemView(_ card: CurioWidgetCollectionSummary) -> some View {
        let accent = CurioWidgetColor.accessibleAccent(hex: card.accentHex, colorScheme: colorScheme)

        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                collectionBadge(iconName: card.iconName, accent: accent, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(card.displayTitle)
                        .font(.headline.weight(.bold))
                        .lineLimit(1)
                        .privacySensitive()
                    Text(card.subtitle.isEmpty ? card.formattedItemCount : "\(card.formattedItemCount) — \(card.subtitle)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if !card.isPrivacyRedacted {
                    Link(destination: card.chartsDeepLinkURL(scheme: entry.urlScheme)) {
                        Image(systemName: "chart.xyaxis.line")
                            .symbolVariant(.none)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(renderingMode == .fullColor ? accent : .primary)
                            .frame(width: 26, height: 26)
                            .background(cardSurface, in: Circle())
                            .overlay(Circle().strokeBorder(cardBorder, lineWidth: 0.75))
                    }
                    .widgetAccentable()
                    .accessibilityLabel("Open \(card.displayTitle) Dashboard")
                }
            }

            if !card.isPrivacyRedacted {
                HStack(spacing: 8) {
                    bentoMetricTile(
                        label: card.primaryRollupLabel,
                        value: card.primaryRollupValue,
                        accent: accent,
                        progress: card.gaugeProgress
                    )

                    if let second = card.secondaryRollups.first {
                        bentoMetricTile(
                            label: second.label,
                            value: second.value,
                            accent: accent,
                            progress: nil
                        )
                    } else if let health = card.healthArcs {
                        bentoMetricTile(
                            label: "Completeness",
                            value: "\(health.overallScore)%",
                            accent: accent,
                            progress: health.completenessRatio
                        )
                    } else {
                        bentoMetricTile(
                            label: "Items",
                            value: "\(card.itemCount)",
                            accent: accent,
                            progress: nil
                        )
                    }
                }
            }

            if !card.isPrivacyRedacted && card.trendPoints.count >= 2 && card.gaugeProgress == nil {
                miniSparkline(card.trendPoints, accent: accent)
                    .frame(height: 32)
            }

            Divider()

            recentItemsColumn(card, accent: accent, limit: 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func bentoMetricTile(
        label: String,
        value: String,
        accent: Color,
        progress: Double?
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.system(.subheadline, design: .rounded).weight(.bold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .privacySensitive()
            if let progress {
                ProgressView(value: progress)
                    .tint(renderingMode == .fullColor ? accent : nil)
                    .widgetAccentable()
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(cardBorder, lineWidth: 0.75)
        )
    }

    @ViewBuilder
    private func recentItemsColumn(_ card: CurioWidgetCollectionSummary, accent: Color, limit: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(card.isPrivacyRedacted ? "Protected" : "Recent")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if !card.isPrivacyRedacted {
                    Link(destination: card.quickAddDeepLinkURL(scheme: entry.urlScheme)) {
                        Label("Add", systemImage: "plus")
                            .labelStyle(.iconOnly)
                            .font(.caption.weight(.bold))
                            .padding(5)
                            .background(
                                (renderingMode == .fullColor ? accent : Color.primary).opacity(0.14),
                                in: Circle()
                            )
                            .foregroundStyle(renderingMode == .fullColor ? accent : Color.primary)
                            .widgetAccentable()
                    }
                    .accessibilityLabel("Add item to \(card.displayTitle)")
                }
            }

            if card.isPrivacyRedacted {
                Spacer(minLength: 0)
                Label("Unlock in Curio", systemImage: "lock.shield")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else if card.recentItems.isEmpty {
                Spacer(minLength: 0)
                Text("No items yet — tap + to add your first entry.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                Spacer(minLength: 0)
            } else {
                ForEach(card.recentItems.prefix(limit)) { item in
                    Link(destination: item.deepLinkURL(scheme: entry.urlScheme)) {
                        HStack(spacing: 7) {
                            if let thumb = CurioWidgetImageLoader.loadThumbnail(sha256: item.coverMediaSHA256) {
                                thumb
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 22, height: 22)
                                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                            } else {
                                Image(systemName: item.isPinned ? "pin.fill" : "circle.fill")
                                    .font(.caption2)
                                    .imageScale(.small)
                                    .foregroundStyle(renderingMode == .fullColor ? accent : Color.secondary)
                                    .widgetAccentable()
                            }
                            VStack(alignment: .leading, spacing: 0) {
                                Text(item.title)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                if !item.subtitle.isEmpty {
                                    Text(item.subtitle)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private func miniSparkline(_ points: [CurioWidgetTrendPoint], accent: Color) -> some View {
        let color = renderingMode == .fullColor ? accent : Color.primary
        Chart(points) { pt in
            AreaMark(
                x: .value("Idx", pt.index),
                y: .value("Val", pt.value)
            )
            .interpolationMethod(.catmullRom)
            .foregroundStyle(
                LinearGradient(
                    colors: [color.opacity(0.24), color.opacity(0.0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            LineMark(
                x: .value("Idx", pt.index),
                y: .value("Val", pt.value)
            )
            .interpolationMethod(.catmullRom)
            .lineStyle(StrokeStyle(lineWidth: 1.8, lineCap: .round))
            .foregroundStyle(color)
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .widgetAccentable()
    }

    // MARK: Lock Screen Accessory Families (iOS / iPadOS)

    #if os(iOS)
    @ViewBuilder
    private func circularLockScreenView(_ card: CurioWidgetCollectionSummary) -> some View {
        if let progress = card.gaugeProgress, !card.isPrivacyRedacted {
            Gauge(value: progress) {
                Image(systemName: CurioWidgetColor.outlineIcon(card.iconName))
                    .font(.caption2)
                    .widgetAccentable()
            } currentValueLabel: {
                Text(card.primaryRollupValue)
                    .font(.system(.caption2, design: .rounded).weight(.bold))
                    .privacySensitive()
            }
            .gaugeStyle(.accessoryCircular)
        } else {
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 2) {
                    Image(systemName: CurioWidgetColor.outlineIcon(card.iconName))
                        .font(.caption)
                        .widgetAccentable()
                    Text(card.primaryRollupValue)
                        .font(.system(.caption2, design: .rounded).weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .privacySensitive()
                }
                .padding(4)
            }
        }
    }

    @ViewBuilder
    private func rectangularLockScreenView(_ card: CurioWidgetCollectionSummary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: CurioWidgetColor.outlineIcon(card.iconName))
                    .font(.caption.weight(.semibold))
                    .widgetAccentable()
                Text(card.displayTitle)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .privacySensitive()
            }

            Text("\(card.primaryRollupLabel): \(card.primaryRollupValue)")
                .font(.system(.footnote, design: .rounded).weight(.bold))
                .lineLimit(1)
                .privacySensitive()

            if let progress = card.gaugeProgress, !card.isPrivacyRedacted {
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .widgetAccentable()
            } else if let firstItem = card.recentItems.first, !card.isPrivacyRedacted {
                Text(firstItem.title)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                Text(card.formattedItemCount)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func inlineLockScreenView(_ card: CurioWidgetCollectionSummary) -> some View {
        Label("\(card.displayTitle): \(card.primaryRollupValue)", systemImage: CurioWidgetColor.outlineIcon(card.iconName))
            .privacySensitive()
    }
    #endif

    // MARK: Empty / Uninitialized Workspace State

    @ViewBuilder
    private var emptyWorkspaceView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "square.stack.3d.up.fill")
                .font(.title3)
                .foregroundStyle(.tint)
                .widgetAccentable()
            Spacer(minLength: 2)
            Text("Curio Collections")
                .font(.subheadline.weight(.semibold))
            Text("Open Curio to sync your collections with this widget.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func collectionBadge(iconName: String, accent: Color, size: CGFloat) -> some View {
        Image(systemName: CurioWidgetColor.outlineIcon(iconName))
            .symbolVariant(.none)
            .font((size >= 30 ? Font.callout : .footnote).weight(.semibold))
            .foregroundStyle(renderingMode == .fullColor ? accent : .primary)
            .frame(width: size, height: size)
            .background(
                (renderingMode == .fullColor ? accent.opacity(0.16) : Color.primary.opacity(0.12)),
                in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .strokeBorder(renderingMode == .fullColor ? accent.opacity(0.22) : Color.clear, lineWidth: 0.75)
            )
            .widgetAccentable()
    }
}

// MARK: - 3. Widget Declaration (`CurioCollectionSummaryWidget`)

public struct CurioCollectionSummaryWidget: Widget {
    public let kind: String = "com.curiodb.widget.collectionSummary"

    public init() {}

    private var supportedFamiliesList: [WidgetFamily] {
        #if os(iOS)
        return [
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ]
        #else
        return [
            .systemSmall,
            .systemMedium,
            .systemLarge
        ]
        #endif
    }

    public var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: SelectWidgetCollectionIntent.self,
            provider: CurioCollectionSummaryProvider()
        ) { entry in
            CurioCollectionSummaryWidgetView(entry: entry)
        }
        .configurationDisplayName("Collection Summary")
        .description("Track live totals, trend sparklines, progress gauges, and recent items for a Curio collection.")
        .supportedFamilies(supportedFamiliesList)
    }
}
