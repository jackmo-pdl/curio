import AppIntents
import Charts
import CurioCore
import SwiftUI
import WidgetKit

// MARK: - 1. Vault Stats, Score Rings, Outliers & Studio Bento Entry + Provider

public struct CurioVaultStatsEntry: TimelineEntry {
    public let date: Date
    public let snapshot: CurioWidgetSnapshot
    public let selectedCollection: CurioWidgetCollectionSummary?
    public let smallFocus: CurioStatsSmallFocusStyle
    public let rediscoverItem: CurioWidgetItemPreview?
    public let scopeKey: String

    public init(
        date: Date,
        snapshot: CurioWidgetSnapshot,
        selectedCollection: CurioWidgetCollectionSummary?,
        smallFocus: CurioStatsSmallFocusStyle,
        rediscoverItem: CurioWidgetItemPreview?,
        scopeKey: String
    ) {
        self.date = date
        self.snapshot = snapshot
        self.selectedCollection = selectedCollection
        self.smallFocus = smallFocus
        self.rediscoverItem = rediscoverItem
        self.scopeKey = scopeKey
    }
}

public struct CurioVaultStatsProvider: AppIntentTimelineProvider {
    public init() {}

    public func placeholder(in context: Context) -> CurioVaultStatsEntry {
        let sample = CurioWidgetSampleSnapshot.placeholderSnapshot()
        return CurioVaultStatsEntry(
            date: Date(),
            snapshot: sample,
            selectedCollection: sample.unlockedCollections.first,
            smallFocus: .vaultScore,
            rediscoverItem: sample.rediscoverItems.first,
            scopeKey: "preview"
        )
    }

    public func snapshot(for configuration: CurioStatsWidgetConfigurationIntent, in context: Context) async -> CurioVaultStatsEntry {
        if context.isPreview {
            let sample = CurioWidgetSampleSnapshot.placeholderSnapshot()
            return makeEntry(from: sample, configuration: configuration, now: Date())
        }
        let loaded = CurioWidgetSnapshot.load() ?? CurioWidgetSnapshot(generatedAt: Date())
        return makeEntry(from: loaded, configuration: configuration, now: Date())
    }

    public func timeline(for configuration: CurioStatsWidgetConfigurationIntent, in context: Context) async -> Timeline<CurioVaultStatsEntry> {
        let now = Date()
        let loaded = CurioWidgetSnapshot.load() ?? CurioWidgetSnapshot(generatedAt: now)
        let entry = makeEntry(from: loaded, configuration: configuration, now: now)
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1_800)
        return Timeline(entries: [entry], policy: .after(next))
    }

    public func recommendations() -> [AppIntentRecommendation<CurioStatsWidgetConfigurationIntent>] {
        [
            AppIntentRecommendation(
                intent: CurioStatsWidgetConfigurationIntent(collection: nil, smallFocus: .vaultScore),
                description: "Vault Completeness & Studio Bento"
            ),
            AppIntentRecommendation(
                intent: CurioStatsWidgetConfigurationIntent(collection: nil, smallFocus: .outlierRadar),
                description: "Outlier Range Strip"
            ),
            AppIntentRecommendation(
                intent: CurioStatsWidgetConfigurationIntent(collection: nil, smallFocus: .rediscoverPrompt),
                description: "Rediscover & Quick Capture"
            )
        ]
    }

    private func makeEntry(
        from snapshot: CurioWidgetSnapshot,
        configuration: CurioStatsWidgetConfigurationIntent,
        now: Date
    ) -> CurioVaultStatsEntry {
        let scope = configuration.collection?.id.uuidString ?? "workspace"
        let matched = configuration.collection.flatMap { sel in
            snapshot.collections.first(where: { $0.id == sel.id })
        } ?? snapshot.unlockedCollections.first

        let rediscoverPool: [CurioWidgetItemPreview] = {
            if let col = matched, !col.isPrivacyRedacted {
                let scoped = snapshot.rediscoverItems.filter { $0.collectionID == col.id }
                if !scoped.isEmpty { return scoped }
                if !col.recentItems.isEmpty { return col.recentItems }
            }
            return snapshot.rediscoverItems.isEmpty ? snapshot.pinnedItems : snapshot.rediscoverItems
        }()

        let offset = CurioWidgetInteractiveState.rediscoverOffset(for: scope)
        let pickedPrompt = rediscoverPool.isEmpty ? nil : rediscoverPool[offset % rediscoverPool.count]

        return CurioVaultStatsEntry(
            date: now,
            snapshot: snapshot,
            selectedCollection: matched,
            smallFocus: configuration.smallFocus,
            rediscoverItem: pickedPrompt,
            scopeKey: scope
        )
    }
}

// MARK: - 2. Multi-Family Stats, Rings, Outliers & Studio Bento View

struct CurioVaultStatsWidgetView: View {
    let entry: CurioVaultStatsEntry

    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground

    private var health: CurioWidgetHealthArcs {
        entry.selectedCollection?.healthArcs
            ?? entry.snapshot.workspaceHealth
            ?? CurioWidgetHealthArcs(
                completenessRatio: 0,
                checkedRatio: 0,
                curatedRatio: 0,
                overallScore: 0,
                qualityLabel: "Empty"
            )
    }

    private var rootURL: URL {
        if family == .systemSmall && entry.smallFocus == .rediscoverPrompt, let item = entry.rediscoverItem {
            return item.deepLinkURL(scheme: entry.snapshot.urlScheme)
        }
        if let col = entry.selectedCollection, !col.isPrivacyRedacted {
            return col.collectionDeepLinkURL(scheme: entry.snapshot.urlScheme)
        }
        return URL(string: "\(entry.snapshot.urlScheme)://collections")!
    }

    var body: some View {
        Group {
            if let col = entry.selectedCollection, col.isPrivacyRedacted {
                vaultShieldSmallView(lockedCount: max(1, entry.snapshot.protectedVaultsCount))
            } else {
                switch family {
                case .systemSmall:
                    smallFocusedView
                case .systemMedium:
                    mediumFitnessRingsView
                case .systemLarge:
                    largeStudioBentoView
                case .systemExtraLarge:
                    extraLargeStudioBentoView
                default:
                    smallVaultScoreView
                }
            }
        }
        .widgetURL(rootURL)
        .containerBackground(for: .widget) {
            backgroundSurface
        }
    }

    @ViewBuilder
    private var backgroundSurface: some View {
        if let col = entry.selectedCollection, col.isPrivacyRedacted {
            LinearGradient(
                colors: [CurioWidgetColor.obsidianTop, CurioWidgetColor.obsidianBottom],
                startPoint: .top,
                endPoint: .bottom
            )
        } else if family == .systemSmall {
            switch entry.smallFocus {
            case .rediscoverPrompt:
                LinearGradient(
                    colors: [CurioWidgetColor.journalIndigoTop, CurioWidgetColor.journalIndigoBottom],
                    startPoint: .top,
                    endPoint: .bottom
                )
            case .vaultScore, .outlierRadar:
                Color(.sRGB, red: 0.99, green: 0.99, blue: 1.0, opacity: 0.01)
                    .background(.fill.tertiary)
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
    private var smallFocusedView: some View {
        switch entry.smallFocus {
        case .vaultScore:
            smallVaultScoreView
        case .outlierRadar:
            smallOutlierRadarView
        case .rediscoverPrompt:
            smallRediscoverPromptView
        }
    }

    // MARK: Small A — Sleep Score–Inspired 3-Arc Vault Completeness Gauge (`158x158`)

    @ViewBuilder
    private var smallVaultScoreView: some View {
        let full = renderingMode == .fullColor
        let arcBlue = full ? Color(.sRGB, red: 0.243, green: 0.384, blue: 0.996, opacity: 1.0) : Color.primary
        let arcTeal = full ? Color(.sRGB, red: 0.0, green: 0.784, blue: 0.702, opacity: 1.0) : Color.primary.opacity(0.75)
        let arcCoral = full ? Color(.sRGB, red: 1.0, green: 0.506, blue: 0.424, opacity: 1.0) : Color.primary.opacity(0.55)

        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.10), lineWidth: 9)

                Circle()
                    .trim(from: 0.03, to: 0.03 + max(0.06, 0.42 * health.completenessRatio))
                    .stroke(arcBlue, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .widgetAccentable()

                Circle()
                    .trim(from: 0.51, to: 0.51 + max(0.05, 0.27 * health.checkedRatio))
                    .stroke(arcTeal, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .widgetAccentable()

                Circle()
                    .trim(from: 0.84, to: 0.84 + max(0.04, 0.12 * health.curatedRatio))
                    .stroke(arcCoral, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))

                Text("\(health.overallScore)")
                    .font(.system(size: 23, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .frame(width: 72, height: 72)

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.selectedCollection?.displayTitle ?? "Vault Completeness")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(health.qualityLabel)
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: Small B — Health Vitals–Inspired Outlier Range Strip (`158x158`)

    @ViewBuilder
    private var smallOutlierRadarView: some View {
        let outlier = entry.selectedCollection?.outlierSummary
            ?? entry.snapshot.unlockedCollections.compactMap(\.outlierSummary).first
        let full = renderingMode == .fullColor
        let pink = full ? Color(.sRGB, red: 1.0, green: 0.22, blue: 0.74, opacity: 1.0) : Color.primary
        let violet = full ? Color(.sRGB, red: 0.729, green: 0.443, blue: 1.0, opacity: 1.0) : Color.primary
        let blue = full ? Color(.sRGB, red: 0.0, green: 0.533, blue: 1.0, opacity: 1.0) : Color.primary

        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { geo in
                let samples = outlier?.normalizedSamples ?? [0.35, 0.48, 0.42, 0.56]
                let fence = outlier?.normalizedUpperThreshold ?? 0.80
                let w = max(60, geo.size.width)

                ZStack(alignment: .topLeading) {
                    VStack(spacing: 4) {
                        Capsule()
                            .fill(pink.opacity(0.24))
                            .frame(height: 7)
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(blue.opacity(0.20))
                            .frame(height: 34)
                        Capsule()
                            .fill(Color.primary.opacity(0.10))
                            .frame(height: 5)
                    }

                    ForEach(Array(samples.enumerated()), id: \.offset) { idx, norm in
                        let step = w / CGFloat(max(2, samples.count + 1))
                        let xPos = step * CGFloat(idx + 1)
                        let isHigh = norm > fence && (outlier?.outlierCount ?? 0) > 0
                        let yPos: CGFloat = isHigh ? 3.5 : (16 + CGFloat(1.0 - min(1.0, norm / max(0.1, fence))) * 22)

                        Circle()
                            .fill(Color.white)
                            .frame(width: 11, height: 11)
                            .overlay {
                                Circle()
                                    .stroke(isHigh ? pink : blue, lineWidth: 3)
                            }
                            .position(x: xPos, y: yPos)
                            .widgetAccentable()
                    }
                }
            }
            .frame(height: 56)

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.selectedCollection?.displayTitle ?? outlier?.metricLabel ?? "Range Check")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                let count = outlier?.outlierCount ?? 0
                Text(count == 0 ? "All Typical" : (count == 1 ? "1 Outlier" : "\(count) Outliers"))
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundStyle(count > 0 ? violet : blue)
                    .lineLimit(1)
                    .widgetAccentable()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: Small C — Journal-Inspired Rediscover & Quick-Capture Prompt (`158x158`)

    @ViewBuilder
    private var smallRediscoverPromptView: some View {
        let full = renderingMode == .fullColor && showsBackground
        let overlineInk = full ? Color(.sRGB, red: 0.812, green: 0.827, blue: 0.965, opacity: 1.0) : Color.secondary
        let promptInk = full ? Color(.sRGB, red: 0.655, green: 0.769, blue: 1.0, opacity: 1.0) : Color.primary
        let btnTint = full ? Color.white : Color.primary

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text(entry.rediscoverItem?.collectionTitle ?? "Rediscover")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(overlineInk)
                    .lineLimit(1)
                Spacer()
                Image(systemName: "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(promptInk)
                    .widgetAccentable()
            }

            Spacer(minLength: 0)

            let snippet: String = {
                if let item = entry.rediscoverItem {
                    return item.snippetQuote.isEmpty ? item.title : "“\(item.snippetQuote)”"
                }
                return "Capture a new note, book, or web clip into your vault."
            }()

            Text(snippet)
                .font(.system(size: 13.5, weight: .bold))
                .foregroundStyle(promptInk)
                .lineLimit(3)
                .minimumScaleFactor(0.85)

            Spacer(minLength: 0)

            HStack {
                Link(destination: entry.snapshot.quickAddDeepLinkURL(collectionID: entry.selectedCollection?.id)) {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(btnTint)
                        .frame(width: 28, height: 28)
                        .background(btnTint.opacity(0.20), in: Circle())
                }
                .widgetAccentable()
                .accessibilityLabel("Quick Add Item")

                Spacer()

                Button(intent: CurioShuffleRediscoverIntent(scopeKey: entry.scopeKey)) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(btnTint)
                        .frame(width: 28, height: 28)
                        .background(btnTint.opacity(0.20), in: Circle())
                }
                .buttonStyle(.plain)
                .widgetAccentable()
                .accessibilityLabel("Shuffle Rediscover Item")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: Medium — Fitness-Inspired Concentric Rings + 12-Month Histograms (`338x158`)

    @ViewBuilder
    private var mediumFitnessRingsView: some View {
        let full = renderingMode == .fullColor
        let fg: Color = (full && showsBackground) ? .white : .primary
        let rPink = full ? Color(.sRGB, red: 0.980, green: 0.067, blue: 0.310, opacity: 1.0) : fg
        let rGreen = full ? Color(.sRGB, red: 0.573, green: 0.910, blue: 0.165, opacity: 1.0) : fg.opacity(0.8)
        let rCyan = full ? Color(.sRGB, red: 0.0, green: 0.851, blue: 1.0, opacity: 1.0) : fg.opacity(0.6)

        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                concentricThreeRings(rPink: rPink, rGreen: rGreen, rCyan: rCyan)
                    .frame(width: 56, height: 56)

                VStack(alignment: .leading, spacing: 1) {
                    Text("\(Int((health.completenessRatio * 100).rounded()))% FILLED")
                        .foregroundStyle(rPink)
                    Text("\(Int((health.checkedRatio * 100).rounded()))% CHECKED")
                        .foregroundStyle(rGreen)
                    Text("\(Int((health.curatedRatio * 100).rounded()))% CURATED")
                        .foregroundStyle(rCyan)
                }
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
            }

            VStack(alignment: .leading, spacing: 10) {
                miniHistogramRow(
                    title: "ITEMS ADDED (12M)",
                    counts: health.monthlyAddedCounts,
                    color: rPink,
                    labelColor: fg.opacity(0.70)
                )
                miniHistogramRow(
                    title: "UPDATED & CHECKED",
                    counts: health.monthlyUpdatedCounts,
                    color: rGreen,
                    labelColor: fg.opacity(0.70)
                )
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: Large — Vertical 2-Zone Studio Bento (`338x354`)

    @ViewBuilder
    private var largeStudioBentoView: some View {
        let full = renderingMode == .fullColor && showsBackground
        let fg: Color = full ? .white : .primary
        let sub: Color = full ? Color.white.opacity(0.60) : .secondary
        let tileFill: Color = full ? Color.white.opacity(0.07) : Color.primary.opacity(0.08)

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("CURIO STUDIO")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(full ? Color.cyan : .secondary)
                        .widgetAccentable()
                    Text("\(entry.snapshot.totalUnlockedDocumentsCount) Documents")
                        .font(.system(size: 22, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(fg)
                }
                Spacer()
                Text("Score \(health.overallScore)")
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(tileFill, in: Capsule())
                    .foregroundStyle(fg)
            }

            let cols = Array(entry.snapshot.unlockedCollections.prefix(4))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(cols) { col in
                    Link(destination: col.collectionDeepLinkURL(scheme: entry.snapshot.urlScheme)) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(col.displayTitle)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(sub)
                                .lineLimit(1)
                            Text(col.primaryRollupValue)
                                .font(.system(.subheadline, design: .rounded).weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(fg)
                                .lineLimit(1)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(tileFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }

            Spacer(minLength: 2)

            miniHistogramRow(
                title: "12-MONTH ACTIVITY",
                counts: health.monthlyUpdatedCounts,
                color: full ? Color.blue : fg,
                labelColor: sub
            )

            studioQuickActionRow(fg: fg, tileFill: tileFill)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: Extra Large — Mac Desktop & iPadOS 3-Zone Studio Bento (`714x354`)

    @ViewBuilder
    private var extraLargeStudioBentoView: some View {
        let full = renderingMode == .fullColor && showsBackground
        let fg: Color = full ? .white : .primary
        let sub: Color = full ? Color.white.opacity(0.60) : .secondary
        let tileFill: Color = full ? Color.white.opacity(0.07) : Color.primary.opacity(0.08)

        HStack(alignment: .top, spacing: 16) {
            // Zone 1: Workspace Header + 2x2 KPI Bento
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("CURIO STUDIO")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(full ? Color(.sRGB, red: 0.04, green: 0.52, blue: 1.0, opacity: 1.0) : .secondary)
                        .widgetAccentable()
                    Text("\(entry.snapshot.totalUnlockedDocumentsCount) Documents")
                        .font(.system(size: 24, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(fg)
                        .lineLimit(1)
                    Text("\(entry.snapshot.unlockedCollections.count) unlocked • \(entry.snapshot.protectedVaultsCount) vaults protected")
                        .font(.caption2)
                        .foregroundStyle(sub)
                        .lineLimit(1)
                }

                Spacer(minLength: 2)

                let kpiCols = Array(entry.snapshot.unlockedCollections.prefix(4))
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(kpiCols) { col in
                        Link(destination: col.collectionDeepLinkURL(scheme: entry.snapshot.urlScheme)) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(col.displayTitle)
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(sub)
                                    .lineLimit(1)
                                Text(col.primaryRollupValue)
                                    .font(.system(size: 15, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(fg)
                                    .lineLimit(1)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(tileFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

            // Zone 2: Category Distribution Donut + 12-Month Growth Histogram
            VStack(alignment: .leading, spacing: 10) {
                Text("Collection Distribution")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(fg)

                let distCols = Array(entry.snapshot.unlockedCollections.prefix(4))
                if !distCols.isEmpty {
                    HStack(spacing: 12) {
                        Chart(distCols) { col in
                            SectorMark(
                                angle: .value("Items", max(1, col.itemCount)),
                                innerRadius: .ratio(0.62),
                                angularInset: 2
                            )
                            .cornerRadius(3)
                            .foregroundStyle(
                                full ? CurioWidgetColor.color(hex: col.accentHex) : fg.opacity(0.85)
                            )
                        }
                        .chartLegend(.hidden)
                        .frame(width: 78, height: 78)
                        .widgetAccentable()

                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(distCols.prefix(3)) { col in
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(full ? CurioWidgetColor.color(hex: col.accentHex) : fg)
                                        .frame(width: 6, height: 6)
                                    Text(col.displayTitle)
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(fg)
                                        .lineLimit(1)
                                    Spacer(minLength: 2)
                                    Text("\(col.itemCount)")
                                        .font(.caption2.weight(.semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(sub)
                                }
                            }
                        }
                    }
                }

                Spacer(minLength: 2)

                miniHistogramRow(
                    title: "12-MONTH GROWTH",
                    counts: health.monthlyAddedCounts,
                    color: full ? Color(.sRGB, red: 0.04, green: 0.52, blue: 1.0, opacity: 1.0) : fg,
                    labelColor: sub
                )
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(tileFill, in: RoundedRectangle(cornerRadius: 17, style: .continuous))

            // Zone 3: Pinned Items + Quick Add / Lock Vaults Action Bar
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "pin.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(full ? Color.orange : fg)
                        .widgetAccentable()
                    Text("Pinned Items")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(fg)
                }

                let pins = Array(entry.snapshot.pinnedItems.prefix(4))
                if pins.isEmpty {
                    Text("Pin documents to keep them one click away.")
                        .font(.caption2)
                        .foregroundStyle(sub)
                } else {
                    VStack(alignment: .leading, spacing: 7) {
                        ForEach(pins) { item in
                            Link(destination: item.deepLinkURL(scheme: entry.snapshot.urlScheme)) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.title)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(fg)
                                        .lineLimit(1)
                                    Text("\(item.collectionTitle) • \(item.badgeText.isEmpty ? item.subtitle : item.badgeText)")
                                        .font(.caption2)
                                        .foregroundStyle(sub)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                }

                Spacer(minLength: 2)

                studioQuickActionRow(fg: fg, tileFill: tileFill)
            }
            .padding(14)
            .frame(width: 192)
            .frame(maxHeight: .infinity, alignment: .leading)
            .background(tileFill, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: Shared Subviews

    @ViewBuilder
    private func studioQuickActionRow(fg: Color, tileFill: Color) -> some View {
        HStack(spacing: 8) {
            Link(destination: entry.snapshot.quickAddDeepLinkURL(collectionID: entry.selectedCollection?.id)) {
                Label("New", systemImage: "plus")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        (renderingMode == .fullColor ? Color.blue.opacity(0.28) : tileFill),
                        in: Capsule()
                    )
                    .foregroundStyle(renderingMode == .fullColor ? Color.cyan : fg)
            }
            .widgetAccentable()

            if entry.snapshot.hasProtectedVaults {
                Button(intent: CurioLockVaultsIntent()) {
                    Label("Lock", systemImage: "lock.shield.fill")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(tileFill, in: Capsule())
                        .foregroundStyle(fg)
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func concentricThreeRings(rPink: Color, rGreen: Color, rCyan: Color) -> some View {
        ZStack {
            Circle().stroke(rPink.opacity(0.22), lineWidth: 5.5)
            Circle()
                .trim(from: 0, to: max(0.08, health.completenessRatio))
                .stroke(rPink, style: StrokeStyle(lineWidth: 5.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()

            Circle().stroke(rGreen.opacity(0.22), lineWidth: 5.5).padding(7.5)
            Circle()
                .trim(from: 0, to: max(0.08, health.checkedRatio))
                .stroke(rGreen, style: StrokeStyle(lineWidth: 5.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(7.5)
                .widgetAccentable()

            Circle().stroke(rCyan.opacity(0.22), lineWidth: 5.5).padding(15)
            Circle()
                .trim(from: 0, to: max(0.08, health.curatedRatio))
                .stroke(rCyan, style: StrokeStyle(lineWidth: 5.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(15)
        }
    }

    @ViewBuilder
    private func miniHistogramRow(title: String, counts: [Int], color: Color, labelColor: Color) -> some View {
        let normalized = counts.isEmpty ? Array(repeating: 1, count: 12) : counts
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(labelColor)
                .lineLimit(1)

            Chart(Array(normalized.enumerated()), id: \.offset) { idx, val in
                BarMark(
                    x: .value("Month", idx),
                    y: .value("Count", max(1, val)),
                    width: .fixed(6)
                )
                .cornerRadius(2)
                .foregroundStyle(val > 0 ? color : color.opacity(0.22))
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .frame(height: 24)
            .widgetAccentable()
        }
    }

    @ViewBuilder
    private func vaultShieldSmallView(lockedCount: Int) -> some View {
        let full = renderingMode == .fullColor && showsBackground
        let fg: Color = full ? .white : .primary
        let sub: Color = full ? Color.white.opacity(0.62) : .secondary

        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "lock.shield.fill")
                .font(.callout.weight(.semibold))
                .foregroundStyle(full ? Color(.sRGB, red: 0.65, green: 0.70, blue: 1.0, opacity: 1.0) : fg)
                .frame(width: 34, height: 34)
                .background(
                    (full ? Color.indigo.opacity(0.28) : Color.primary.opacity(0.14)),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .widgetAccentable()

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 2) {
                Text("\(lockedCount) \(lockedCount == 1 ? "Vault" : "Vaults") Locked")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(fg)
                    .privacySensitive()
                Text("Biometric keys scrubbed")
                    .font(.caption2)
                    .foregroundStyle(sub)
                    .lineLimit(1)
            }

            Text("Zero-Knowledge ✓")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(full ? CurioWidgetColor.stocksGreen : fg)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    (full ? CurioWidgetColor.stocksGreen.opacity(0.18) : Color.primary.opacity(0.12)),
                    in: Capsule()
                )
                .widgetAccentable()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - 3. Widget Declaration (`CurioVaultStatsWidget`)

public struct CurioVaultStatsWidget: Widget {
    public let kind: String = "com.curiodb.widget.vaultStats"

    public init() {}

    public var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: CurioStatsWidgetConfigurationIntent.self,
            provider: CurioVaultStatsProvider()
        ) { entry in
            CurioVaultStatsWidgetView(entry: entry)
        }
        .configurationDisplayName("Stats, Score & Studio Bento")
        .description("Monitor vault completeness rings, outlier ranges, rediscover prompts, or an Extra-Large Studio Bento.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}
