import AppIntents
import CurioCore
import SwiftUI
import WidgetKit

// MARK: - 1. Binder Timeline Entry & Provider (`AppIntentTimelineProvider`)

public struct CurioPinnedItemsEntry: TimelineEntry {
    public let date: Date
    public let snapshot: CurioWidgetSnapshot
    public let configuration: CurioBinderWidgetConfigurationIntent
    public let relevance: TimelineEntryRelevance?

    public init(
        date: Date,
        snapshot: CurioWidgetSnapshot,
        configuration: CurioBinderWidgetConfigurationIntent = CurioBinderWidgetConfigurationIntent(),
        relevance: TimelineEntryRelevance? = nil
    ) {
        self.date = date
        self.snapshot = snapshot
        self.configuration = configuration
        self.relevance = relevance ?? Self.computeRelevance(snapshot: snapshot, configuration: configuration, now: date)
    }

    private static func computeRelevance(
        snapshot: CurioWidgetSnapshot,
        configuration: CurioBinderWidgetConfigurationIntent,
        now: Date
    ) -> TimelineEntryRelevance? {
        let presentation = CurioResolvedBinderPresentation.resolve(
            snapshot: snapshot,
            configuration: configuration,
            maxRows: 6
        )
        guard !presentation.items.isEmpty else { return nil }
        let recentlyRefreshed = abs(now.timeIntervalSince(snapshot.generatedAt)) <= 7_200
        let baseScore: Float = presentation.kind == .pinned ? 65 : 45
        let countBoost = min(20, Float(presentation.totalCount) * 3)
        let recencyBoost: Float = recentlyRefreshed ? 15 : 0
        return TimelineEntryRelevance(score: baseScore + countBoost + recencyBoost, duration: 1_800)
    }
}

public struct CurioPinnedItemsProvider: AppIntentTimelineProvider {
    public init() {}

    public func placeholder(in context: Context) -> CurioPinnedItemsEntry {
        CurioPinnedItemsEntry(
            date: Date(),
            snapshot: CurioWidgetSampleSnapshot.placeholderSnapshot(),
            configuration: CurioBinderWidgetConfigurationIntent()
        )
    }

    public func snapshot(
        for configuration: CurioBinderWidgetConfigurationIntent,
        in context: Context
    ) async -> CurioPinnedItemsEntry {
        if context.isPreview {
            return CurioPinnedItemsEntry(
                date: Date(),
                snapshot: CurioWidgetSampleSnapshot.placeholderSnapshot(),
                configuration: configuration
            )
        }
        let loaded = CurioWidgetSampleSnapshot.loadCurrentOrEmpty()
        return CurioPinnedItemsEntry(
            date: Date(),
            snapshot: loaded,
            configuration: configuration
        )
    }

    public func timeline(
        for configuration: CurioBinderWidgetConfigurationIntent,
        in context: Context
    ) async -> Timeline<CurioPinnedItemsEntry> {
        let now = Date()
        let loaded = CurioWidgetSampleSnapshot.loadCurrentOrEmpty(now: now)
        let entry = CurioPinnedItemsEntry(
            date: now,
            snapshot: loaded,
            configuration: configuration
        )
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1_800)
        return Timeline(entries: [entry], policy: .after(nextRefresh))
    }
}

// MARK: - 2. Customizable Apple Notes–Inspired Binder View (`Medium` & `Large`)

struct CurioPinnedItemsWidgetView: View {
    let entry: CurioPinnedItemsEntry

    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.colorScheme) private var colorScheme

    private var maxRows: Int {
        family == .systemLarge ? 6 : 3
    }

    var body: some View {
        let presentation = CurioResolvedBinderPresentation.resolve(
            snapshot: entry.snapshot,
            configuration: entry.configuration,
            maxRows: maxRows
        )
        let items = presentation.items
        let fullColor = renderingMode == .fullColor && showsBackground
        let headerGradientColors = entry.configuration.topBarColor.gradientColors(
            collectionAccentHex: presentation.collectionAccentHex
        )

        VStack(alignment: .leading, spacing: 0) {
            // Top Edge-to-Edge Customizable Binder Header Tab
            HStack(spacing: 8) {
                Link(destination: presentation.headerDeepLinkURL) {
                    HStack(spacing: 6) {
                        Image(systemName: presentation.headerIconName)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(fullColor ? .white : .primary)
                            .widgetAccentable()
                        Text(presentation.headerTitle)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(fullColor ? .white : .primary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)

                if presentation.totalCount > 0 {
                    Text("\(presentation.totalCount)")
                        .font(.caption2.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(fullColor ? Color.white.opacity(0.94) : .secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(
                            (fullColor ? Color.black.opacity(0.16) : Color.primary.opacity(0.10)),
                            in: Capsule()
                        )
                }

                if let quickAddURL = presentation.quickAddDeepLinkURL {
                    Link(destination: quickAddURL) {
                        Image(systemName: "plus.circle.fill")
                            .font(.callout)
                            .foregroundStyle(fullColor ? .white : .primary)
                            .widgetAccentable()
                    }
                    .accessibilityLabel("Quick Add Item")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(
                fullColor
                    ? LinearGradient(
                        colors: headerGradientColors,
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    : LinearGradient(
                        colors: [Color.primary.opacity(0.10), Color.primary.opacity(0.08)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
            )

            // Subtle Perforation Hairline
            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(height: 0.5)

            // Ruled Document Rows with Trailing Cover Thumbnails
            if items.isEmpty {
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 4) {
                    Text(presentation.emptyTitle)
                        .font(.footnote.weight(.semibold))
                    Text(presentation.emptySubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                .padding(.horizontal, 16)
                Spacer(minLength: 0)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                        binderRow(item, kind: presentation.kind)
                        if idx < items.count - 1 {
                            Rectangle()
                                .fill(Color.primary.opacity(0.08))
                                .frame(height: 0.5)
                                .padding(.leading, 16)
                        }
                    }
                }
                .padding(.top, 2)
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(presentation.headerDeepLinkURL)
        .containerBackground(for: .widget) {
            if colorScheme == .dark {
                Color(.sRGB, red: 0.118, green: 0.122, blue: 0.145, opacity: 1.0)
            } else {
                Color.white
            }
        }
    }

    @ViewBuilder
    private func binderRow(
        _ item: CurioWidgetItemPreview,
        kind: CurioResolvedBinderPresentation.ContentKind
    ) -> some View {
        let accent = CurioWidgetColor.accessibleAccent(hex: item.collectionAccentHex, colorScheme: colorScheme)

        Link(destination: item.deepLinkURL(scheme: entry.snapshot.urlScheme)) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .privacySensitive()

                    if family == .systemLarge {
                        let detail = rowSubtitle(for: item, kind: kind)
                        if !detail.isEmpty {
                            Text(detail)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }

                Spacer(minLength: 6)

                if kind != .pinned && !item.badgeText.isEmpty && family == .systemMedium {
                    Text(item.badgeText)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                if let thumb = CurioWidgetImageLoader.loadThumbnail(sha256: item.coverMediaSHA256) {
                    thumb
                        .resizable()
                        .scaledToFill()
                        .frame(width: 26, height: 26)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else {
                    Image(systemName: CurioWidgetColor.outlineIcon(item.collectionIconName))
                        .symbolVariant(.none)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(renderingMode == .fullColor ? accent : .primary)
                        .frame(width: 24, height: 24)
                        .background(
                            (renderingMode == .fullColor ? accent.opacity(0.15) : Color.primary.opacity(0.12)),
                            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                        )
                        .widgetAccentable()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, family == .systemLarge ? 7 : 6.5)
        }
    }

    private func rowSubtitle(
        for item: CurioWidgetItemPreview,
        kind: CurioResolvedBinderPresentation.ContentKind
    ) -> String {
        switch kind {
        case .pinned:
            return item.subtitle.isEmpty ? item.collectionTitle : "\(item.collectionTitle) — \(item.subtitle)"
        case .webClips:
            if !item.subtitle.isEmpty && !item.snippetQuote.isEmpty && item.snippetQuote != "\(item.title) — \(item.subtitle)" {
                return "\(item.subtitle) — \(item.snippetQuote)"
            }
            return !item.subtitle.isEmpty ? item.subtitle : item.snippetQuote
        case .collection:
            if !item.subtitle.isEmpty && !item.badgeText.isEmpty && item.subtitle != item.badgeText {
                return "\(item.subtitle) — \(item.badgeText)"
            }
            return !item.subtitle.isEmpty ? item.subtitle : item.badgeText
        }
    }
}

// MARK: - 3. Widget Declaration (`CurioPinnedItemsWidget`)

public struct CurioPinnedItemsWidget: Widget {
    public let kind: String = "com.curiodb.widget.pinnedItems"

    public init() {}

    public var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: CurioBinderWidgetConfigurationIntent.self,
            provider: CurioPinnedItemsProvider()
        ) { entry in
            CurioPinnedItemsWidgetView(entry: entry)
        }
        .configurationDisplayName("Collection Binder")
        .description("View Pinned items, Web Clips, or any collection in a lined binder with a customizable top bar color.")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}
