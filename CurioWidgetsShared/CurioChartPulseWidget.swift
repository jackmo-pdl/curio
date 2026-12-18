import AppIntents
import Charts
import CurioCore
import SwiftUI
import WidgetKit

// MARK: - 1. Chart Pulse Entry & Provider (iOS 27 Stocks + Screen Time Archetype)

public struct CurioChartPulseEntry: TimelineEntry {
    public let date: Date
    public let snapshot: CurioWidgetSnapshot
    public let selectedCollection: CurioWidgetCollectionSummary?
    public let modeIndex: Int
    public let scopeKey: String

    public init(
        date: Date,
        snapshot: CurioWidgetSnapshot,
        selectedCollection: CurioWidgetCollectionSummary?,
        modeIndex: Int,
        scopeKey: String
    ) {
        self.date = date
        self.snapshot = snapshot
        self.selectedCollection = selectedCollection
        self.modeIndex = modeIndex
        self.scopeKey = scopeKey
    }
}

public struct CurioChartPulseProvider: AppIntentTimelineProvider {
    public init() {}

    public func placeholder(in context: Context) -> CurioChartPulseEntry {
        let sample = CurioWidgetSampleSnapshot.placeholderSnapshot()
        return CurioChartPulseEntry(
            date: Date(),
            snapshot: sample,
            selectedCollection: sample.unlockedCollections.first,
            modeIndex: 0,
            scopeKey: "preview"
        )
    }

    public func snapshot(for configuration: SelectWidgetCollectionIntent, in context: Context) async -> CurioChartPulseEntry {
        if context.isPreview {
            let sample = CurioWidgetSampleSnapshot.placeholderSnapshot()
            let picked = configuration.collection.flatMap { sel in
                sample.collections.first(where: { $0.id == sel.id })
            } ?? sample.unlockedCollections.first
            return CurioChartPulseEntry(
                date: Date(),
                snapshot: sample,
                selectedCollection: picked,
                modeIndex: 0,
                scopeKey: "preview"
            )
        }
        return makeEntry(for: configuration, now: Date())
    }

    public func timeline(for configuration: SelectWidgetCollectionIntent, in context: Context) async -> Timeline<CurioChartPulseEntry> {
        let now = Date()
        let entry = makeEntry(for: configuration, now: now)
        let refresh = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1_800)
        return Timeline(entries: [entry], policy: .after(refresh))
    }

    public func recommendations() -> [AppIntentRecommendation<SelectWidgetCollectionIntent>] {
        CurioWidgetSampleSnapshot.loadCurrentOrEmpty()
            .unlockedCollections
            .prefix(4)
            .map { col in
                AppIntentRecommendation(
                    intent: SelectWidgetCollectionIntent(collection: CurioWidgetCollectionEntity(summary: col)),
                    description: "\(col.displayTitle) Charts"
                )
            }
    }

    private func makeEntry(for configuration: SelectWidgetCollectionIntent, now: Date) -> CurioChartPulseEntry {
        let loaded = CurioWidgetSnapshot.load() ?? CurioWidgetSnapshot(generatedAt: now)
        let scope = configuration.collection?.id.uuidString ?? "default"
        let mode = CurioWidgetInteractiveState.chartModeIndex(for: scope)

        let chosen: CurioWidgetCollectionSummary? = {
            if let id = configuration.collection?.id,
               let match = loaded.collections.first(where: { $0.id == id }) {
                return match
            }
            return loaded.unlockedCollections.first ?? loaded.collections.first
        }()

        return CurioChartPulseEntry(
            date: now,
            snapshot: loaded,
            selectedCollection: chosen,
            modeIndex: mode,
            scopeKey: scope
        )
    }
}

// MARK: - 2. Chart Pulse View (`Small`, `Medium` Interactive Area/Donut/Watchlist, `Large` Screen Time Split)

struct CurioChartPulseWidgetView: View {
    let entry: CurioChartPulseEntry

    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.colorScheme) private var colorScheme

    private var usesObsidianBackdrop: Bool {
        renderingMode == .fullColor && showsBackground && family != .systemLarge
    }

    private var primaryInk: Color {
        usesObsidianBackdrop ? .white : .primary
    }

    private var secondaryInk: Color {
        usesObsidianBackdrop ? Color.white.opacity(0.60) : .secondary
    }

    private var rootURL: URL {
        if let col = entry.selectedCollection {
            return col.chartsDeepLinkURL(scheme: entry.snapshot.urlScheme)
        }
        return URL(string: "\(entry.snapshot.urlScheme)://collections")!
    }

    var body: some View {
        Group {
            if let card = entry.selectedCollection {
                if card.isPrivacyRedacted {
                    redactedShieldView(card)
                } else {
                    contentView(for: card)
                }
            } else {
                emptyStateView
            }
        }
        .widgetURL(rootURL)
        .containerBackground(for: .widget) {
            widgetBackground
        }
    }

    @ViewBuilder
    private var widgetBackground: some View {
        if family == .systemLarge {
            if colorScheme == .dark {
                Color(.sRGB, red: 0.118, green: 0.122, blue: 0.145, opacity: 1.0)
            } else {
                Color(.sRGB, red: 0.949, green: 0.949, blue: 0.965, opacity: 1.0)
            }
        } else {
            LinearGradient(
                colors: [CurioWidgetColor.obsidianTop, CurioWidgetColor.obsidianBottom],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    @ViewBuilder
    private func contentView(for card: CurioWidgetCollectionSummary) -> some View {
        switch family {
        case .systemSmall:
            smallStocksChartView(card)
        case .systemMedium:
            mediumInteractiveChartView(card)
        case .systemLarge:
            largeScreenTimeBreakdownView(card)
        #if os(iOS)
        case .accessoryRectangular:
            lockScreenSparklineView(card)
        #endif
        default:
            smallStocksChartView(card)
        }
    }

    // MARK: Small (158x158 Stocks Sparkline Card)

    @ViewBuilder
    private func smallStocksChartView(_ card: CurioWidgetCollectionSummary) -> some View {
        let lineColor = renderingMode == .fullColor ? CurioWidgetColor.stocksGreen : primaryInk

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text("\(card.trendIsPositive ? "▲" : "▼") \(card.displayTitle.uppercased())")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(primaryInk)
                    .lineLimit(1)
                    .privacySensitive(card.isPrivacyRedacted)

                Spacer(minLength: 2)

                if !card.trendDeltaText.isEmpty {
                    Text(card.trendDeltaText)
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(lineColor)
                        .widgetAccentable()
                }
            }

            sparklinePlot(points: card.trendPoints, color: lineColor, showArea: true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(alignment: .leading, spacing: 1) {
                Text(card.primaryRollupValue)
                    .font(.system(.title3, design: .default).weight(.regular))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(primaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .privacySensitive(card.isPrivacyRedacted)

                Text("\(card.primaryRollupLabel) • \(card.formattedItemCount)")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(secondaryInk)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: Medium (338x158 Interactive Area / Donut / Multi-Collection Watchlist)

    @ViewBuilder
    private func mediumInteractiveChartView(_ card: CurioWidgetCollectionSummary) -> some View {
        let mode = entry.modeIndex
        if mode == 2 && entry.snapshot.unlockedCollections.count >= 2 {
            mediumWatchlistView
        } else if mode == 1 && !card.categorySlices.isEmpty {
            mediumCategoryDonutView(card)
        } else {
            mediumStocksAreaView(card)
        }
    }

    @ViewBuilder
    private func mediumStocksAreaView(_ card: CurioWidgetCollectionSummary) -> some View {
        let lineColor = renderingMode == .fullColor ? CurioWidgetColor.stocksGreen : primaryInk

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(card.trendIsPositive ? "▲" : "▼") \(card.displayTitle.uppercased())")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(primaryInk)
                        .lineLimit(1)
                        .privacySensitive(card.isPrivacyRedacted)
                    Text("\(card.primaryRollupLabel) • \(card.formattedItemCount)")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(secondaryInk)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if !card.trendDeltaText.isEmpty {
                    Text(card.trendDeltaText)
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(lineColor)
                        .widgetAccentable()
                }

                cycleModeButton
            }

            HStack(alignment: .bottom, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    if let out = card.outlierSummary {
                        statPairRow(label: "Min", value: out.formattedMin)
                        statPairRow(label: "Avg", value: out.formattedAvg)
                    } else if let sec = card.secondaryRollups.first {
                        statPairRow(label: sec.label, value: sec.value)
                    }

                    Text(card.primaryRollupValue)
                        .font(.system(size: 26, weight: .regular, design: .default))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(primaryInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.68)
                        .privacySensitive(card.isPrivacyRedacted)
                }
                .frame(width: 108, alignment: .leading)

                sparklinePlot(points: card.trendPoints, color: lineColor, showArea: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func mediumCategoryDonutView(_ card: CurioWidgetCollectionSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(card.displayTitle)
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(primaryInk)
                        .lineLimit(1)
                    Text("Category Breakdown")
                        .font(.caption2)
                        .foregroundStyle(secondaryInk)
                }
                Spacer()
                cycleModeButton
            }

            HStack(spacing: 16) {
                Chart(card.categorySlices) { slice in
                    SectorMark(
                        angle: .value("Value", slice.value),
                        innerRadius: .ratio(0.62),
                        angularInset: 2
                    )
                    .cornerRadius(3)
                    .foregroundStyle(
                        renderingMode == .fullColor
                            ? CurioWidgetColor.color(hex: slice.colorHex)
                            : primaryInk.opacity(0.85)
                    )
                }
                .chartLegend(.hidden)
                .frame(width: 78, height: 78)
                .widgetAccentable()

                VStack(alignment: .leading, spacing: 5) {
                    ForEach(card.categorySlices.prefix(3)) { slice in
                        HStack(spacing: 6) {
                            Circle()
                                .fill(renderingMode == .fullColor ? CurioWidgetColor.color(hex: slice.colorHex) : primaryInk)
                                .frame(width: 7, height: 7)
                                .widgetAccentable()
                            Text(slice.label)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(primaryInk)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text(slice.formattedValue)
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(secondaryInk)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var mediumWatchlistView: some View {
        let rows = Array(entry.snapshot.unlockedCollections.prefix(3))
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { idx, col in
                let accent = renderingMode == .fullColor ? CurioWidgetColor.color(hex: col.accentHex) : primaryInk
                Link(destination: col.chartsDeepLinkURL(scheme: entry.snapshot.urlScheme)) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(col.displayTitle)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(primaryInk)
                                .lineLimit(1)
                            Text(col.formattedItemCount)
                                .font(.caption2)
                                .foregroundStyle(secondaryInk)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        sparklinePlot(points: col.trendPoints, color: accent, showArea: false)
                            .frame(width: 72, height: 24)

                        VStack(alignment: .trailing, spacing: 1) {
                            Text(col.primaryRollupValue)
                                .font(.caption.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(primaryInk)
                                .lineLimit(1)
                            if idx == 0 {
                                Text(col.trendDeltaText.isEmpty ? col.primaryRollupLabel : col.trendDeltaText)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(accent)
                                    .lineLimit(1)
                            } else {
                                Text(col.trendDeltaText.isEmpty ? col.primaryRollupLabel : col.trendDeltaText)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(accent)
                                    .lineLimit(1)
                            }
                        }
                        .frame(width: 68, alignment: .trailing)
                    }
                }
                if idx < rows.count - 1 {
                    Rectangle()
                        .fill(primaryInk.opacity(0.10))
                        .frame(height: 0.5)
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            cycleModeButton
                .offset(y: -4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Large (338x354 Screen Time Split Chart Stage + 2x3 Top Items Tray)

    @ViewBuilder
    private func largeScreenTimeBreakdownView(_ card: CurioWidgetCollectionSummary) -> some View {
        let accent = CurioWidgetColor.color(hex: card.accentHex)
        let topSurface: Color = {
            guard renderingMode == .fullColor && showsBackground else { return .clear }
            return colorScheme == .dark
                ? Color(.sRGB, red: 0.155, green: 0.160, blue: 0.192, opacity: 1.0)
                : Color.white
        }()

        VStack(alignment: .leading, spacing: 10) {
            // Top Elevated Chart Stage
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: card.iconName)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(renderingMode == .fullColor ? .white : .primary)
                        .frame(width: 28, height: 28)
                        .background(
                            (renderingMode == .fullColor ? accent : Color.primary.opacity(0.16)),
                            in: Circle()
                        )
                        .widgetAccentable()

                    Text(card.primaryRollupValue)
                        .font(.system(size: 26, weight: .regular, design: .default))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .privacySensitive(card.isPrivacyRedacted)

                    Spacer()

                    Text(card.displayTitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                // Category or Trend Bars
                if !card.categorySlices.isEmpty {
                    Chart(card.categorySlices) { slice in
                        BarMark(
                            x: .value("Category", slice.label),
                            y: .value("Value", slice.value)
                        )
                        .cornerRadius(4)
                        .foregroundStyle(
                            renderingMode == .fullColor
                                ? CurioWidgetColor.color(hex: slice.colorHex)
                                : Color.primary
                        )
                    }
                    .chartXAxis(.hidden)
                    .chartYAxis {
                        AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                            AxisValueLabel()
                                .font(.system(size: 10))
                        }
                    }
                    .frame(height: 68)
                    .widgetAccentable()

                    HStack(spacing: 10) {
                        ForEach(card.categorySlices.prefix(3)) { slice in
                            VStack(alignment: .leading, spacing: 1) {
                                Text(slice.label)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(
                                        renderingMode == .fullColor
                                            ? CurioWidgetColor.color(hex: slice.colorHex)
                                            : .secondary
                                    )
                                    .lineLimit(1)
                                Text(slice.formattedValue)
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                } else {
                    sparklinePlot(
                        points: card.trendPoints,
                        color: renderingMode == .fullColor ? accent : .primary,
                        showArea: true
                    )
                    .frame(height: 92)
                }
            }
            .padding(12)
            .background(topSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            // Bottom 2-Column Top Documents Tray
            let items = Array(card.recentItems.prefix(6))
            if items.isEmpty {
                Spacer(minLength: 0)
                Text("Add items in Curio to populate top contributors.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else {
                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                    alignment: .leading,
                    spacing: 10
                ) {
                    ForEach(items) { item in
                        Link(destination: item.deepLinkURL(scheme: entry.snapshot.urlScheme)) {
                            HStack(spacing: 8) {
                                itemThumbnailOrBadge(item, accent: accent)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.title)
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(item.badgeText.isEmpty ? item.subtitle : item.badgeText)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                        }
                    }
                }
                .padding(.horizontal, 4)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: Lock Screen Accessory Rectangular Sparkline (iOS / iPadOS)

    #if os(iOS)
    @ViewBuilder
    private func lockScreenSparklineView(_ card: CurioWidgetCollectionSummary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: card.iconName)
                    .font(.caption2.weight(.bold))
                    .widgetAccentable()
                Text(card.displayTitle)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Text(card.primaryRollupValue)
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
            }
            sparklinePlot(points: card.trendPoints, color: .primary, showArea: false)
                .frame(height: 22)
        }
        .privacySensitive(card.isPrivacyRedacted)
    }
    #endif

    // MARK: Shared Chart & Control Subviews

    private var cycleModeButton: some View {
        Button(intent: CurioCycleChartModeIntent(scopeKey: entry.scopeKey)) {
            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(primaryInk)
                .frame(width: 26, height: 26)
                .background(primaryInk.opacity(0.16), in: Circle())
        }
        .buttonStyle(.plain)
        .widgetAccentable()
        .accessibilityLabel("Switch chart view")
    }

    @ViewBuilder
    private func statPairRow(label: String, value: String) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(secondaryInk)
            Spacer(minLength: 2)
            Text(value)
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(primaryInk.opacity(0.85))
        }
    }

    @ViewBuilder
    private func sparklinePlot(points: [CurioWidgetTrendPoint], color: Color, showArea: Bool) -> some View {
        if points.count >= 2 {
            let avg = points.map(\.value).reduce(0, +) / Double(points.count)
            Chart {
                RuleMark(y: .value("Avg", avg))
                    .lineStyle(StrokeStyle(lineWidth: 0.8, dash: [3, 3]))
                    .foregroundStyle(color.opacity(0.45))

                ForEach(points) { pt in
                    if showArea {
                        AreaMark(
                            x: .value("Period", pt.index),
                            y: .value("Value", pt.value)
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [color.opacity(0.32), color.opacity(0.0)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    }
                    LineMark(
                        x: .value("Period", pt.index),
                        y: .value("Value", pt.value)
                    )
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(color)
                }
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .widgetAccentable()
        } else {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(color.opacity(0.12))
                .overlay {
                    Text("Add entries to plot trend")
                        .font(.caption2)
                        .foregroundStyle(secondaryInk)
                }
        }
    }

    @ViewBuilder
    private func itemThumbnailOrBadge(_ item: CurioWidgetItemPreview, accent: Color) -> some View {
        if let thumb = CurioWidgetImageLoader.loadThumbnail(sha256: item.coverMediaSHA256) {
            thumb
                .resizable()
                .scaledToFill()
                .frame(width: 28, height: 28)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        } else {
            Image(systemName: item.collectionIconName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(renderingMode == .fullColor ? .white : .primary)
                .frame(width: 28, height: 28)
                .background(
                    (renderingMode == .fullColor ? accent : Color.primary.opacity(0.14)),
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
                .widgetAccentable()
        }
    }

    @ViewBuilder
    private func redactedShieldView(_ card: CurioWidgetCollectionSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "lock.shield.fill")
                .font(.title3)
                .foregroundStyle(primaryInk)
                .widgetAccentable()
            Spacer(minLength: 2)
            Text(card.displayTitle)
                .font(.footnote.weight(.bold))
                .foregroundStyle(primaryInk)
                .privacySensitive()
            Text("Protected with biometrics — unlock in Curio.")
                .font(.caption2)
                .foregroundStyle(secondaryInk)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var emptyStateView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "chart.xyaxis.line")
                .font(.title3)
                .foregroundStyle(CurioWidgetColor.stocksGreen)
                .widgetAccentable()
            Spacer(minLength: 2)
            Text("Curio Chart Pulse")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(primaryInk)
            Text("Open Curio to generate live collection charts.")
                .font(.caption)
                .foregroundStyle(secondaryInk)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - 3. Widget Declaration (`CurioChartPulseWidget`)

public struct CurioChartPulseWidget: Widget {
    public let kind: String = "com.curiodb.widget.chartPulse"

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
            intent: SelectWidgetCollectionIntent.self,
            provider: CurioChartPulseProvider()
        ) { entry in
            CurioChartPulseWidgetView(entry: entry)
        }
        .configurationDisplayName("Chart Pulse")
        .description("View live area trends, category breakdowns, and multi-collection sparklines.")
        .supportedFamilies(supportedFamiliesList)
    }
}
