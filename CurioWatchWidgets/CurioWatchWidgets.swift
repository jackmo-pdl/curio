import CurioCore
import SwiftUI
import WidgetKit

// MARK: - Timeline Entry & Budgeted Provider

struct CurioWatchComplicationEntry: TimelineEntry {
    let date: Date
    let snapshot: WatchComplicationSnapshot

    var primaryCard: WatchComplicationCollectionCard {
        snapshot.cards.first ?? WatchComplicationCollectionCard(
            id: UUID(),
            displayTitle: "Curio",
            iconName: "Checkmark.circle.fill".lowercased(),
            accentHex: "#007AFF",
            itemCount: 0,
            formattedItemCount: "Ready",
            primaryRollupLabel: "Collections",
            primaryRollupValue: "0",
            gaugeProgress: 0.65,
            topItemPreview: "Tap to open Curio",
            isPrivacyRedacted: false
        )
    }
}

struct CurioWatchTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> CurioWatchComplicationEntry {
        let sampleCard = WatchComplicationCollectionCard(
            id: UUID(),
            displayTitle: "Daily Habits",
            iconName: "checkmark.circle.fill",
            accentHex: "#34C759",
            itemCount: 5,
            formattedItemCount: "5 habits",
            primaryRollupLabel: "Done",
            primaryRollupValue: "80%",
            gaugeProgress: 0.8,
            topItemPreview: "30m Movement",
            isPrivacyRedacted: false
        )
        return CurioWatchComplicationEntry(
            date: Date(),
            snapshot: WatchComplicationSnapshot(
                cards: [sampleCard],
                topWorkflowTitle: "+1 Cup Water"
            )
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (CurioWatchComplicationEntry) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
            return
        }
        let loaded = WatchComplicationSnapshot.load() ?? placeholder(in: context).snapshot
        completion(CurioWatchComplicationEntry(date: Date(), snapshot: loaded))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CurioWatchComplicationEntry>) -> Void) {
        let now = Date()
        let loaded = WatchComplicationSnapshot.load() ?? placeholder(in: context).snapshot
        let entry = CurioWatchComplicationEntry(date: now, snapshot: loaded)
        // Budget-friendly 30-minute refresh; instant reloads are triggered on local mutations via WidgetCenter
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }
}

// MARK: - 1. Collection Rollup & Active Timer Complication (`CurioRollupComplicationWidget`)

struct CurioRollupComplicationView: View {
    let entry: CurioWatchComplicationEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var deepLinkURL: URL {
        if entry.snapshot.activeStopwatchTitle != nil {
            return URL(string: "curio://timer")!
        }
        let card = entry.primaryCard
        return URL(string: "curio://collection?id=\(card.id.uuidString)")!
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                circularView
            case .accessoryCorner:
                cornerView
            case .accessoryInline:
                inlineView
            case .accessoryRectangular:
                rectangularSmartStackView
            default:
                circularView
            }
        }
        .widgetURL(deepLinkURL)
        .containerBackground(.fill.tertiary, for: .widget)
    }

    @ViewBuilder
    private var circularView: some View {
        let card = entry.primaryCard
        if let anchor = entry.snapshot.activeStopwatchAnchorDate {
            VStack(spacing: 1) {
                Image(systemName: "stopwatch.fill")
                    .font(.caption2)
                Text(timerInterval: anchor...Date.distantFuture, countsDown: false)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .minimumScaleFactor(0.7)
            }
        } else if let progress = card.gaugeProgress {
            Gauge(value: progress) {
                Image(systemName: card.iconName)
                    .font(.caption2)
            } currentValueLabel: {
                Text(card.primaryRollupValue)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .privacySensitive(card.isPrivacyRedacted)
            }
            .gaugeStyle(.accessoryCircular)
        } else {
            VStack(spacing: 2) {
                Image(systemName: card.iconName)
                    .font(.caption)
                Text(card.primaryRollupValue)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .privacySensitive(card.isPrivacyRedacted)
            }
        }
    }

    @ViewBuilder
    private var cornerView: some View {
        let card = entry.primaryCard
        Text(card.primaryRollupValue)
            .font(.system(.headline, design: .rounded).weight(.bold))
            .privacySensitive(card.isPrivacyRedacted)
            .widgetCurvesContent()
            .widgetLabel {
                if let progress = card.gaugeProgress {
                    Gauge(value: progress) {
                        Text(card.displayTitle)
                    }
                    .gaugeStyle(.accessoryLinearCapacity)
                } else {
                    Text(card.displayTitle)
                        .privacySensitive(card.isPrivacyRedacted)
                }
            }
    }

    @ViewBuilder
    private var inlineView: some View {
        let card = entry.primaryCard
        if let title = entry.snapshot.activeStopwatchTitle {
            Label(title, systemImage: "stopwatch.fill")
        } else {
            Label("\(card.displayTitle): \(card.primaryRollupValue)", systemImage: card.iconName)
                .privacySensitive(card.isPrivacyRedacted)
        }
    }

    @ViewBuilder
    private var rectangularSmartStackView: some View {
        let card = entry.primaryCard
        if let timerTitle = entry.snapshot.activeStopwatchTitle {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: "stopwatch.fill")
                        .foregroundStyle(renderingMode == .fullColor ? Color.orange : Color.primary)
                    Text(timerTitle)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                if let anchor = entry.snapshot.activeStopwatchAnchorDate {
                    Text(timerInterval: anchor...Date.distantFuture, countsDown: false)
                        .font(.system(.title3, design: .monospaced).weight(.bold))
                } else if let paused = entry.snapshot.activeStopwatchPausedElapsed {
                    Text(FieldValue.timeInterval(paused).stringValue)
                        .font(.system(.headline, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Text("Tap to manage session")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: card.iconName)
                    Text(card.displayTitle)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .privacySensitive(card.isPrivacyRedacted)
                }
                Text("\(card.primaryRollupLabel): \(card.primaryRollupValue)")
                    .font(.system(.footnote, design: .rounded).weight(.bold))
                    .lineLimit(1)
                    .privacySensitive(card.isPrivacyRedacted)

                if let progress = card.gaugeProgress {
                    ProgressView(value: progress)
                        .progressViewStyle(.linear)
                } else if let topItem = card.topItemPreview {
                    Text(topItem)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .privacySensitive(card.isPrivacyRedacted)
                } else {
                    Text(card.formattedItemCount)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

public struct CurioRollupComplicationWidget: Widget {
    public let kind: String = "com.curiodb.watch.rollup"

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CurioWatchTimelineProvider()) { entry in
            CurioRollupComplicationView(entry: entry)
        }
        .configurationDisplayName("Curio Summary & Timer")
        .description("View live collection rollups, habit progress gauges, or active stopwatches on your Watch face and Smart Stack.")
        .supportedFamilies([
            .accessoryCircular,
            .accessoryCorner,
            .accessoryInline,
            .accessoryRectangular
        ])
    }
}

// MARK: - 2. 1-Tap Wrist Workflow Launcher Complication (`CurioWorkflowLauncherWidget`)

struct CurioWorkflowLauncherComplicationView: View {
    let entry: CurioWatchComplicationEntry
    @Environment(\.widgetFamily) private var family

    private var workflowDeepLink: URL {
        if let wfID = entry.snapshot.topWorkflowID {
            return URL(string: "curio://workflow?id=\(wfID.uuidString)")!
        }
        return URL(string: "curio://workflows")!
    }

    var body: some View {
        let title = entry.snapshot.topWorkflowTitle ?? "Workflows"
        Group {
            switch family {
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 3) {
                    Label("Curio Workflow", systemImage: "bolt.circle.fill")
                        .font(.caption2.weight(.semibold))
                    Text(title)
                        .font(.footnote.weight(.bold))
                        .lineLimit(1)
                    Text("Tap to run instantly")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                Label(title, systemImage: "bolt.fill")
            default:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "bolt.fill")
                        .font(.headline)
                }
            }
        }
        .widgetURL(workflowDeepLink)
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

public struct CurioWorkflowLauncherWidget: Widget {
    public let kind: String = "com.curiodb.watch.workflow"

    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CurioWatchTimelineProvider()) { entry in
            CurioWorkflowLauncherComplicationView(entry: entry)
        }
        .configurationDisplayName("Curio Quick Workflow")
        .description("One-tap Watch face button to trigger your primary Curio workflow.")
        .supportedFamilies([
            .accessoryCircular,
            .accessoryCorner,
            .accessoryInline,
            .accessoryRectangular
        ])
    }
}

@main
struct CurioWatchWidgetBundle: WidgetBundle {
    var body: some Widget {
        CurioRollupComplicationWidget()
        CurioWorkflowLauncherWidget()
    }
}
