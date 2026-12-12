import Accessibility
import Charts
import CurioCore
import SwiftUI

// MARK: - Chart Perspective, Analytical Controls & Aggregated Data Models

public enum CollectionChartPerspective: String, CaseIterable, Identifiable, Sendable {
    case metricComparison
    case categoryBreakdown
    case timelineTrend

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .metricComparison: return "Values"
        case .categoryBreakdown: return "Breakdown"
        case .timelineTrend: return "Timeline"
        }
    }

    public var symbolName: String {
        switch self {
        case .metricComparison: return "chart.bar.xaxis"
        case .categoryBreakdown: return "chart.pie"
        case .timelineTrend: return "chart.xyaxis.line"
        }
    }

    public var accessibilityDescription: String {
        switch self {
        case .metricComparison: return "Compare numeric or formula values across items"
        case .categoryBreakdown: return "Group items or totals by category or status"
        case .timelineTrend: return "View activity or value trends over time"
        }
    }
}

public enum ChartMetricSortOrder: String, CaseIterable, Identifiable, Sendable {
    case descending
    case ascending
    case alphabetical

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .descending: return "Highest First"
        case .ascending: return "Lowest First"
        case .alphabetical: return "Title (A–Z)"
        }
    }
}

public enum ChartMetricItemLimit: Int, CaseIterable, Identifiable, Sendable {
    case top10 = 10
    case top25 = 25
    case all = 10_000

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .top10: return "Top 10"
        case .top25: return "Top 25"
        case .all: return "All"
        }
    }
}

public enum ChartReferenceRuleMode: String, CaseIterable, Identifiable, Sendable {
    case average
    case median
    case both
    case none

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .average: return "Average Line"
        case .median: return "Median Line"
        case .both: return "Avg & Median"
        case .none: return "No Reference Line"
        }
    }

    public var shortLabel: String {
        switch self {
        case .average: return "Avg"
        case .median: return "Median"
        case .both: return "Avg + Med"
        case .none: return "Off"
        }
    }
}

public enum ChartBreakdownVisualStyle: String, CaseIterable, Identifiable, Sendable {
    case columns
    case horizontalBars
    case donut

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .columns: return "Columns"
        case .horizontalBars: return "Bars"
        case .donut: return "Donut"
        }
    }

    public var symbolName: String {
        switch self {
        case .columns: return "chart.bar.xaxis"
        case .horizontalBars: return "chart.bar.doc.horizontal"
        case .donut: return "chart.pie"
        }
    }
}

public enum ChartAggregationKind: String, CaseIterable, Identifiable, Sendable {
    case count
    case sum
    case average

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .count: return "Count"
        case .sum: return "Sum"
        case .average: return "Average"
        }
    }
}

public enum ChartTimelineGranularity: String, CaseIterable, Identifiable, Sendable {
    case month
    case quarter
    case year

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .month: return "Month"
        case .quarter: return "Quarter"
        case .year: return "Year"
        }
    }

    public var singularNoun: String {
        rawValue
    }

    public var pluralNoun: String {
        rawValue + "s"
    }
}

public enum ChartTimelineMarkStyle: String, CaseIterable, Identifiable, Sendable {
    case areaLine
    case columns

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .areaLine: return "Trend"
        case .columns: return "Columns"
        }
    }

    public var symbolName: String {
        switch self {
        case .areaLine: return "chart.xyaxis.line"
        case .columns: return "chart.bar.xaxis"
        }
    }
}

public struct ChartMetricSummaryStats: Equatable, Sendable {
    public let count: Int
    public let total: Double
    public let average: Double
    public let median: Double
    public let minimum: Double
    public let maximum: Double

    public static let zero = ChartMetricSummaryStats(
        count: 0,
        total: 0,
        average: 0,
        median: 0,
        minimum: 0,
        maximum: 0
    )
}

public struct ChartMetricBarDatum: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let label: String
    public let value: Double
    public let formattedValue: String
    public let categoryLabel: String?
    public let categoryColorHex: String?

    public init(
        id: UUID,
        label: String,
        value: Double,
        formattedValue: String,
        categoryLabel: String? = nil,
        categoryColorHex: String? = nil
    ) {
        self.id = id
        self.label = label
        self.value = value
        self.formattedValue = formattedValue
        self.categoryLabel = categoryLabel
        self.categoryColorHex = categoryColorHex
    }
}

public struct ChartCategoryBucketDatum: Identifiable, Equatable, Sendable {
    public var id: String { bucket }
    public let bucket: String
    public let count: Int
    public let colorHex: String?
}

public struct ChartCategoryAggregatedBucketDatum: Identifiable, Equatable, Sendable {
    public var id: String { bucket }
    public let bucket: String
    public let count: Int
    public let value: Double
    public let formattedValue: String
    public let colorHex: String?
}

public struct ChartTimelinePointDatum: Identifiable, Equatable, Sendable {
    public var id: Date { monthStart }
    public let monthStart: Date
    public let count: Int
}

public struct ChartTimelineRichPointDatum: Identifiable, Equatable, Sendable {
    public var id: Date { periodStart }
    public let periodStart: Date
    public let periodLabel: String
    public let shortLabel: String
    public let count: Int
    public let value: Double
    public let cumulativeValue: Double
    public let formattedValue: String
    public let formattedCumulativeValue: String
}

public struct ChartSlotMetrics: Equatable, Sendable {
    public let innerViewportWidth: CGFloat
    public let plotWidth: CGFloat
    public let slotWidth: CGFloat
    public let labelWidth: CGFloat
    public let barWidth: CGFloat
    public let needsHorizontalScroll: Bool
}

// MARK: - Pure Chart Data Builder (Testable & Deterministic)

public enum CollectionChartBuilder {
    private static let fallbackCategoryPalette: [String] = [
        "#007AFF", "#34C759", "#FF9500", "#AF52DE", "#FF2D55",
        "#00C7BE", "#5856D6", "#FFCC00", "#FF3B30", "#32ADE6"
    ]

    public static func numericFields(in fields: [FieldDefinition]) -> [FieldDefinition] {
        fields.filter { field in
            switch field.kind {
            case .integer, .decimal, .currency, .timeInterval, .formula, .summary, .rating:
                return true
            case .group:
                let ik = field.configuration.groupItemKind ?? .text
                return ik == .integer || ik == .decimal || ik == .currency || ik == .timeInterval || ik == .rating
            default:
                return false
            }
        }
    }

    public static func categoricalFields(in fields: [FieldDefinition]) -> [FieldDefinition] {
        fields.filter { field in
            switch field.kind {
            case .select, .multiSelect, .checkbox, .rating:
                return true
            default:
                return false
            }
        }
    }

    public static func dateFields(in fields: [FieldDefinition]) -> [FieldDefinition] {
        fields.filter { $0.kind == .date }
    }

    public static func hasChartableData(fields: [FieldDefinition], documents: [DocumentRecord]) -> Bool {
        guard !documents.isEmpty else { return false }
        return !numericFields(in: fields).isEmpty
            || !categoricalFields(in: fields).isEmpty
            || !dateFields(in: fields).isEmpty
    }

    /// Computes responsive plot geometry so charts always fill 100% of the card width when items fit,
    /// scroll horizontally only when needed, and guarantee >= 24pt horizontal gutter between X-axis labels.
    public static func slotMetrics(
        itemCount: Int,
        availableCardWidth: CGFloat,
        cardHorizontalPadding: CGFloat = 44,
        minSlotWidth: CGFloat = 132
    ) -> ChartSlotMetrics {
        let safeCount = max(1, itemCount)
        let innerViewportWidth = max(460, availableCardWidth - cardHorizontalPadding)
        let naturalWidth = CGFloat(safeCount) * minSlotWidth
        let plotWidth = max(innerViewportWidth, naturalWidth)
        let slotWidth = plotWidth / CGFloat(safeCount)
        let labelWidth = min(136, max(88, slotWidth - 24))
        let barWidth = min(44, max(24, slotWidth * 0.34))
        let needsHorizontalScroll = naturalWidth > innerViewportWidth + 4

        return ChartSlotMetrics(
            innerViewportWidth: innerViewportWidth,
            plotWidth: plotWidth,
            slotWidth: slotWidth,
            labelWidth: labelWidth,
            barWidth: barWidth,
            needsHorizontalScroll: needsHorizontalScroll
        )
    }

    public static func integerAxisTicks(maxCount: Int, desiredSteps: Int = 4) -> [Int] {
        let clampedMax = max(1, maxCount)
        let step = max(1, Int(ceil(Double(clampedMax) / Double(max(1, desiredSteps)))))
        var ticks: [Int] = []
        var current = 0
        while current < clampedMax {
            ticks.append(current)
            current += step
        }
        ticks.append(current)
        return ticks
    }

    /// Backward-compatible metric series builder used by tests and callers.
    public static func buildMetricSeries(
        field: FieldDefinition,
        allFields: [FieldDefinition],
        documents: [DocumentRecord],
        context: FormulaEvaluationContext,
        limit: Int = 24
    ) -> (bars: [ChartMetricBarDatum], total: Double, average: Double) {
        let rich = buildRichMetricSeries(
            field: field,
            allFields: allFields,
            documents: documents,
            context: context,
            sortOrder: .descending,
            limit: limit,
            colorByField: nil,
            colorOptions: []
        )
        return (rich.bars, rich.stats.total, rich.stats.average)
    }

    /// Rich statistical metric series supporting custom sort orders, Top-N limits, Median/Min/Max stats, and secondary category color encoding.
    public static func buildRichMetricSeries(
        field: FieldDefinition,
        allFields: [FieldDefinition],
        documents: [DocumentRecord],
        context: FormulaEvaluationContext,
        sortOrder: ChartMetricSortOrder = .descending,
        limit: Int = 25,
        colorByField: FieldDefinition? = nil,
        colorOptions: [PicklistOption] = []
    ) -> (bars: [ChartMetricBarDatum], stats: ChartMetricSummaryStats, legend: [(label: String, colorHex: String)]) {
        var optionColorMap: [String: String] = [:]
        for opt in colorOptions {
            optionColorMap[opt.name] = opt.colorHex
        }

        struct RawEntry {
            let id: UUID
            let baseLabel: String
            let value: Double
            let formattedValue: String
            let categoryLabel: String?
        }

        var rawItems: [RawEntry] = []
        for doc in documents {
            let evaluated = FormulaAndSummaryEngine.evaluateField(field, for: doc, in: context)
            guard let num = evaluated.numericValue, num.isFinite else { continue }
            let formatted = formatNumeric(num, for: field)
            let rawTitle = doc.primaryTitle(fields: allFields).trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanTitle = rawTitle.isEmpty ? "Untitled" : rawTitle
            let catLabel = colorByField.map { primaryBucketName(for: $0, on: doc) }
            rawItems.append(
                RawEntry(
                    id: doc.id,
                    baseLabel: cleanTitle,
                    value: num,
                    formattedValue: formatted,
                    categoryLabel: catLabel
                )
            )
        }

        guard !rawItems.isEmpty else {
            return ([], .zero, [])
        }

        let sortedValuesAsc = rawItems.map(\.value).sorted()
        let count = sortedValuesAsc.count
        let total = sortedValuesAsc.reduce(0.0, +)
        let average = total / Double(count)
        let median: Double = {
            if count % 2 == 1 {
                return sortedValuesAsc[count / 2]
            }
            let mid = count / 2
            return (sortedValuesAsc[mid - 1] + sortedValuesAsc[mid]) / 2.0
        }()
        let stats = ChartMetricSummaryStats(
            count: count,
            total: total,
            average: average,
            median: median,
            minimum: sortedValuesAsc.first ?? 0,
            maximum: sortedValuesAsc.last ?? 0
        )

        let orderedItems: [RawEntry] = rawItems.sorted { lhs, rhs in
            switch sortOrder {
            case .descending:
                if lhs.value != rhs.value { return lhs.value > rhs.value }
                return lhs.baseLabel.localizedStandardCompare(rhs.baseLabel) == .orderedAscending
            case .ascending:
                if lhs.value != rhs.value { return lhs.value < rhs.value }
                return lhs.baseLabel.localizedStandardCompare(rhs.baseLabel) == .orderedAscending
            case .alphabetical:
                let cmp = lhs.baseLabel.localizedStandardCompare(rhs.baseLabel)
                if cmp != .orderedSame { return cmp == .orderedAscending }
                return lhs.value > rhs.value
            }
        }
        let sliced = orderedItems.prefix(max(1, limit))

        // Assign deterministic colors for secondary category encoding if enabled.
        var assignedColors: [String: String] = [:]
        var legendOrder: [String] = []
        if colorByField != nil {
            for item in sliced {
                guard let cat = item.categoryLabel else { continue }
                if assignedColors[cat] == nil {
                    if let optHex = optionColorMap[cat] {
                        assignedColors[cat] = optHex
                    } else if cat == "Unassigned" || cat == "Unrated" {
                        assignedColors[cat] = "#8E8E93"
                    } else {
                        let paletteIdx = legendOrder.count % fallbackCategoryPalette.count
                        assignedColors[cat] = fallbackCategoryPalette[paletteIdx]
                    }
                    legendOrder.append(cat)
                }
            }
        }

        // Disambiguate identical titles so categorical X-axis marks never silently stack into one bar.
        var seenCounts: [String: Int] = [:]
        let bars: [ChartMetricBarDatum] = sliced.map { item in
            let nextIndex = (seenCounts[item.baseLabel] ?? 0) + 1
            seenCounts[item.baseLabel] = nextIndex
            let uniqueLabel = nextIndex == 1 ? item.baseLabel : "\(item.baseLabel) · \(nextIndex)"
            let hex = item.categoryLabel.flatMap { assignedColors[$0] }
            return ChartMetricBarDatum(
                id: item.id,
                label: uniqueLabel,
                value: item.value,
                formattedValue: item.formattedValue,
                categoryLabel: item.categoryLabel,
                categoryColorHex: hex
            )
        }

        let legend = legendOrder.compactMap { cat -> (label: String, colorHex: String)? in
            guard let hex = assignedColors[cat] else { return nil }
            return (cat, hex)
        }
        return (bars, stats, legend)
    }

    public static func buildCategoryBuckets(
        field: FieldDefinition,
        options: [PicklistOption],
        documents: [DocumentRecord]
    ) -> [ChartCategoryBucketDatum] {
        let rich = buildAggregatedCategoryBuckets(
            categoryField: field,
            options: options,
            documents: documents,
            aggregation: .count,
            measureField: nil,
            context: nil
        )
        return rich.buckets.map {
            ChartCategoryBucketDatum(bucket: $0.bucket, count: $0.count, colorHex: $0.colorHex)
        }
    }

    /// Aggregates categories by item count, sum of a numeric/currency/formula field, or average of a field.
    public static func buildAggregatedCategoryBuckets(
        categoryField: FieldDefinition,
        options: [PicklistOption],
        documents: [DocumentRecord],
        aggregation: ChartAggregationKind,
        measureField: FieldDefinition?,
        context: FormulaEvaluationContext?
    ) -> (buckets: [ChartCategoryAggregatedBucketDatum], totalValue: Double) {
        var counts: [String: Int] = [:]
        var sums: [String: Double] = [:]
        var numericCounts: [String: Int] = [:]
        var optionColors: [String: String] = [:]
        for opt in options {
            optionColors[opt.name] = opt.colorHex
        }

        let effectiveAgg: ChartAggregationKind = (measureField == nil) ? .count : aggregation

        for doc in documents {
            let bucketNames = bucketNames(for: categoryField, on: doc)
            let numericVal: Double? = {
                guard effectiveAgg != .count, let mf = measureField, let context else { return nil }
                let evaluated = FormulaAndSummaryEngine.evaluateField(mf, for: doc, in: context)
                guard let v = evaluated.numericValue, v.isFinite else { return nil }
                return v
            }()

            for name in bucketNames {
                counts[name, default: 0] += 1
                if let numericVal {
                    sums[name, default: 0] += numericVal
                    numericCounts[name, default: 0] += 1
                }
            }
        }

        let rawBuckets: [(bucket: String, count: Int, value: Double)] = counts.compactMap { key, count in
            switch effectiveAgg {
            case .count:
                return (key, count, Double(count))
            case .sum:
                let sumVal = sums[key] ?? 0
                guard (numericCounts[key] ?? 0) > 0 else { return nil }
                return (key, count, sumVal)
            case .average:
                let nCount = numericCounts[key] ?? 0
                guard nCount > 0 else { return nil }
                return (key, count, (sums[key] ?? 0) / Double(nCount))
            }
        }
        .sorted { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            return lhs.bucket.localizedStandardCompare(rhs.bucket) == .orderedAscending
        }

        var fallbackIdx = 0
        let enriched: [ChartCategoryAggregatedBucketDatum] = rawBuckets.map { entry in
            let resolvedHex: String = {
                if let explicit = optionColors[entry.bucket] {
                    return explicit
                }
                if entry.bucket == "Unassigned" || entry.bucket == "Unrated" {
                    return "#8E8E93"
                }
                let hex = fallbackCategoryPalette[fallbackIdx % fallbackCategoryPalette.count]
                fallbackIdx += 1
                return hex
            }()
            let formatted: String = {
                if effectiveAgg != .count, let mf = measureField {
                    return formatNumeric(entry.value, for: mf)
                }
                return "\(entry.count)"
            }()
            return ChartCategoryAggregatedBucketDatum(
                bucket: entry.bucket,
                count: entry.count,
                value: entry.value,
                formattedValue: formatted,
                colorHex: optionColors[entry.bucket] ?? resolvedHex
            )
        }

        let totalValue: Double = {
            switch effectiveAgg {
            case .count:
                return Double(documents.count)
            case .sum:
                return enriched.reduce(0.0) { $0 + $1.value }
            case .average:
                guard !enriched.isEmpty else { return 0 }
                return enriched.reduce(0.0) { $0 + $1.value } / Double(enriched.count)
            }
        }()

        return (enriched, totalValue)
    }

    /// Limits donut charts to positive-value slices and groups smaller tail slices beyond `maxSlices` into `"Other"`.
    public static func groupDonutSlices(
        _ buckets: [ChartCategoryAggregatedBucketDatum],
        maxSlices: Int = 6,
        measureField: FieldDefinition?,
        aggregation: ChartAggregationKind
    ) -> [ChartCategoryAggregatedBucketDatum] {
        let positive = buckets.filter { $0.value > 0 }
        guard positive.count > maxSlices else { return positive }

        let keepCount = max(1, maxSlices - 1)
        let top = Array(positive.prefix(keepCount))
        let tail = positive.dropFirst(keepCount)
        let otherCount = tail.reduce(0) { $0 + $1.count }
        let otherValue: Double = {
            if aggregation == .average {
                return tail.reduce(0.0) { $0 + $1.value } / Double(max(1, tail.count))
            }
            return tail.reduce(0.0) { $0 + $1.value }
        }()
        guard otherValue > 0 else { return top }

        let formattedOther: String = {
            if aggregation != .count, let mf = measureField {
                return formatNumeric(otherValue, for: mf)
            }
            return "\(otherCount)"
        }()
        let otherDatum = ChartCategoryAggregatedBucketDatum(
            bucket: "Other",
            count: otherCount,
            value: otherValue,
            formattedValue: formattedOther,
            colorHex: "#8E8E93"
        )
        return top + [otherDatum]
    }

    /// Maps a selected cumulative angle value from `.chartAngleSelection` back to its exact donut slice.
    public static func sliceForAngle(
        _ angleValue: Double?,
        in slices: [ChartCategoryAggregatedBucketDatum]
    ) -> ChartCategoryAggregatedBucketDatum? {
        guard let angleValue, angleValue >= 0 else { return nil }
        var runningTotal = 0.0
        for slice in slices {
            let nextTotal = runningTotal + slice.value
            if angleValue >= runningTotal && angleValue <= nextTotal {
                return slice
            }
            runningTotal = nextTotal
        }
        return nil
    }

    public static func buildMonthlyTimeline(
        field: FieldDefinition,
        documents: [DocumentRecord]
    ) -> [ChartTimelinePointDatum] {
        let cal = Calendar.current
        var buckets: [Date: Int] = [:]
        for doc in documents {
            guard case .date(let d) = doc.values[field.id] else { continue }
            let comps = cal.dateComponents([.year, .month], from: d)
            if let monthDate = cal.date(from: comps) {
                buckets[monthDate, default: 0] += 1
            }
        }
        return buckets
            .map { ChartTimelinePointDatum(monthStart: $0.key, count: $0.value) }
            .sorted { $0.monthStart < $1.monthStart }
    }

    /// Builds a multi-granularity (`Month` / `Quarter` / `Year`) timeline supporting Count, Sum, Average, and Cumulative Running Totals.
    public static func buildRichTimeline(
        dateField: FieldDefinition,
        documents: [DocumentRecord],
        granularity: ChartTimelineGranularity = .month,
        aggregation: ChartAggregationKind = .count,
        measureField: FieldDefinition? = nil,
        context: FormulaEvaluationContext? = nil
    ) -> [ChartTimelineRichPointDatum] {
        let cal = Calendar.current
        let effectiveAgg: ChartAggregationKind = (measureField == nil) ? .count : aggregation

        var counts: [Date: Int] = [:]
        var sums: [Date: Double] = [:]
        var numericCounts: [Date: Int] = [:]

        for doc in documents {
            guard case .date(let rawDate) = doc.values[dateField.id],
                  let bucketDate = normalizedPeriodStart(for: rawDate, granularity: granularity, calendar: cal) else {
                continue
            }
            counts[bucketDate, default: 0] += 1
            if effectiveAgg != .count, let mf = measureField, let context {
                let evaluated = FormulaAndSummaryEngine.evaluateField(mf, for: doc, in: context)
                if let v = evaluated.numericValue, v.isFinite {
                    sums[bucketDate, default: 0] += v
                    numericCounts[bucketDate, default: 0] += 1
                }
            }
        }

        let sortedDates = counts.keys.sorted()
        var runningTotal = 0.0
        var points: [ChartTimelineRichPointDatum] = []

        for date in sortedDates {
            let c = counts[date] ?? 0
            let periodValue: Double
            switch effectiveAgg {
            case .count:
                periodValue = Double(c)
            case .sum:
                guard (numericCounts[date] ?? 0) > 0 else { continue }
                periodValue = sums[date] ?? 0
            case .average:
                let nc = numericCounts[date] ?? 0
                guard nc > 0 else { continue }
                periodValue = (sums[date] ?? 0) / Double(nc)
            }

            runningTotal += periodValue

            let fmtPeriod: String = {
                if effectiveAgg != .count, let mf = measureField {
                    return formatNumeric(periodValue, for: mf)
                }
                return "\(c)"
            }()
            let fmtCumulative: String = {
                if effectiveAgg != .count, let mf = measureField {
                    return formatNumeric(runningTotal, for: mf)
                }
                return "\(Int(runningTotal.rounded()))"
            }()

            let labels = formattedPeriodLabels(for: date, granularity: granularity, calendar: cal)
            points.append(
                ChartTimelineRichPointDatum(
                    periodStart: date,
                    periodLabel: labels.wide,
                    shortLabel: labels.short,
                    count: c,
                    value: periodValue,
                    cumulativeValue: runningTotal,
                    formattedValue: fmtPeriod,
                    formattedCumulativeValue: fmtCumulative
                )
            )
        }
        return points
    }

    public static func formatNumeric(_ value: Double, for field: FieldDefinition) -> String {
        if let code = field.configuration.currencyCode, !code.isEmpty {
            let fmt = NumberFormatter()
            fmt.numberStyle = .currency
            fmt.currencyCode = code
            if let str = fmt.string(from: NSNumber(value: value)) {
                return str
            }
        }
        if field.kind == .currency {
            let fmt = NumberFormatter()
            fmt.numberStyle = .currency
            fmt.currencyCode = field.configuration.currencyCode ?? "USD"
            if let str = fmt.string(from: NSNumber(value: value)) {
                return str
            }
        }
        if value.truncatingRemainder(dividingBy: 1) == 0 {
            return NumberFormatter.localizedString(from: NSNumber(value: Int64(value)), number: .decimal)
        }
        return String(format: "%.2f", value)
    }

    /// Formats Y-axis gridline labels with explicit units (e.g. `$0`, `$100` for currency) without trailing `.00` clutter.
    public static func formatAxisTick(_ value: Double, for field: FieldDefinition) -> String {
        let resolvedCurrencyCode: String? = {
            if let code = field.configuration.currencyCode, !code.isEmpty {
                return code
            }
            if field.kind == .currency {
                return "USD"
            }
            return nil
        }()

        if let code = resolvedCurrencyCode {
            let fmt = NumberFormatter()
            fmt.numberStyle = .currency
            fmt.currencyCode = code
            let isWhole = abs(value.rounded() - value) < 0.005
            fmt.minimumFractionDigits = isWhole ? 0 : 2
            fmt.maximumFractionDigits = isWhole ? 0 : 2
            if let str = fmt.string(from: NSNumber(value: value)) {
                return str
            }
        }

        if abs(value.rounded() - value) < 0.005 {
            return NumberFormatter.localizedString(from: NSNumber(value: Int64(value.rounded())), number: .decimal)
        }
        return String(format: "%.1f", value)
    }

    private static func primaryBucketName(for field: FieldDefinition, on doc: DocumentRecord) -> String {
        bucketNames(for: field, on: doc).first ?? "Unassigned"
    }

    private static func bucketNames(for field: FieldDefinition, on doc: DocumentRecord) -> [String] {
        let val = doc.values[field.id] ?? .empty
        switch field.kind {
        case .select:
            let name = val.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            return [name.isEmpty ? "Unassigned" : name]
        case .multiSelect:
            if case .multiSelect(let tags) = val, !tags.isEmpty {
                return tags
            }
            return ["Unassigned"]
        case .checkbox:
            let checked: Bool = {
                if case .boolean(let b) = val { return b }
                return false
            }()
            return [checked ? "Yes" : "No"]
        case .rating:
            let stars = Int((val.numericValue ?? 0).rounded())
            return [stars > 0 ? "\(stars) ★" : "Unrated"]
        default:
            return ["Unassigned"]
        }
    }

    private static func normalizedPeriodStart(
        for date: Date,
        granularity: ChartTimelineGranularity,
        calendar: Calendar
    ) -> Date? {
        switch granularity {
        case .month:
            let comps = calendar.dateComponents([.year, .month], from: date)
            return calendar.date(from: comps)
        case .quarter:
            let comps = calendar.dateComponents([.year, .month], from: date)
            guard let year = comps.year, let month = comps.month else { return nil }
            let quarterStartMonth = ((month - 1) / 3) * 3 + 1
            return calendar.date(from: DateComponents(year: year, month: quarterStartMonth, day: 1))
        case .year:
            let comps = calendar.dateComponents([.year], from: date)
            return calendar.date(from: DateComponents(year: comps.year, month: 1, day: 1))
        }
    }

    private static func formattedPeriodLabels(
        for date: Date,
        granularity: ChartTimelineGranularity,
        calendar: Calendar
    ) -> (wide: String, short: String) {
        switch granularity {
        case .month:
            return (
                date.formatted(.dateTime.year().month(.wide)),
                date.formatted(.dateTime.year(.twoDigits).month(.abbreviated))
            )
        case .quarter:
            let comps = calendar.dateComponents([.year, .month], from: date)
            let year = comps.year ?? 2026
            let quarter = ((comps.month ?? 1) - 1) / 3 + 1
            return ("Q\(quarter) \(year)", "Q\(quarter) '\(String(format: "%02d", year % 100))")
        case .year:
            let year = calendar.component(.year, from: date)
            return ("\(year)", "\(year)")
        }
    }
}

// MARK: - VoiceOver Audio Graph Descriptor (`AXChartDescriptorRepresentable`)

private struct CurioChartAudioDescriptor: AXChartDescriptorRepresentable, Sendable {
    let title: String
    let summary: String
    let xTitle: String
    let yTitle: String
    let isContinuous: Bool
    let points: [(label: String, value: Double)]

    func makeChartDescriptor() -> AXChartDescriptor {
        let labels = points.map(\.label)
        let values = points.map(\.value)
        let minVal = min(0, values.min() ?? 0)
        let maxVal = max(minVal + 1, values.max() ?? 1)

        let xAxis = AXCategoricalDataAxisDescriptor(
            title: xTitle,
            categoryOrder: labels
        )
        let yAxis = AXNumericDataAxisDescriptor(
            title: yTitle,
            range: minVal...maxVal,
            gridlinePositions: []
        ) { val in
            val.truncatingRemainder(dividingBy: 1) == 0
                ? "\(Int(val))"
                : String(format: "%.2f", val)
        }

        let series = AXDataSeriesDescriptor(
            name: title,
            isContinuous: isContinuous,
            dataPoints: points.map { pt in
                AXDataPoint(x: pt.label, y: pt.value, label: pt.label)
            }
        )

        return AXChartDescriptor(
            title: title,
            summary: summary,
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: [series]
        )
    }
}

// MARK: - Apple HIG Explorer Charts View (Unit-Aware Analytics, Multi-Chart Styles & Deep Customizations)

public struct CollectionChartsView: View {
    @Bindable var store: WorkspaceStore
    @State private var selectedPerspective: CollectionChartPerspective = .metricComparison
    @State private var selectedMetricFieldID: UUID?
    @State private var selectedCategoryFieldID: UUID?
    @State private var selectedDateFieldID: UUID?

    // Values Perspective Customizations
    @State private var metricSortOrder: ChartMetricSortOrder = .descending
    @State private var metricItemLimit: ChartMetricItemLimit = .top25
    @State private var metricReferenceRule: ChartReferenceRuleMode = .average
    @State private var metricColorByFieldID: UUID?

    @State private var selectedBarLabel: String?
    @State private var hoveredBarLabel: String?

    // Breakdown Perspective Customizations
    @State private var breakdownVisualStyle: ChartBreakdownVisualStyle = .columns
    @State private var breakdownAggregation: ChartAggregationKind = .count
    @State private var breakdownMeasureFieldID: UUID?
    @State private var selectedBucketName: String?
    @State private var hoveredBucketName: String?
    @State private var selectedSectorAngle: Double?

    // Timeline Perspective Customizations
    @State private var timelineGranularity: ChartTimelineGranularity = .month
    @State private var timelineMarkStyle: ChartTimelineMarkStyle = .areaLine
    @State private var timelineAggregation: ChartAggregationKind = .count
    @State private var timelineMeasureFieldID: UUID?
    @State private var timelineCumulative: Bool = false
    @State private var selectedTimelinePeriodLabel: String?
    @State private var hoveredTimelinePeriodLabel: String?

    // Inline Item Unit Customizer Popover
    @State private var showUnitEditorPopover: Bool = false
    @State private var draftSingularUnit: String = ""
    @State private var draftPluralUnit: String = ""

    @State private var availableCardWidth: CGFloat = 880

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @ScaledMetric(relativeTo: .title3) private var headlineSize: CGFloat = 20
    @ScaledMetric(relativeTo: .subheadline) private var labelSize: CGFloat = 12.5

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        let col = store.activeCollection
        let fields = store.activeFields.filter { $0.kind != .secret && !$0.configuration.isHiddenInDetail }
        let docs = store.visibleDocuments
        let accent = col.map { Color(hex: $0.accentHex) } ?? Color.accentColor

        let singularUnit = col?.resolvedItemSingular ?? "document"
        let pluralUnit = col?.resolvedItemPlural ?? "documents"
        let singularCap = col?.resolvedItemSingularCapitalized ?? "Document"
        let pluralCap = col?.resolvedItemPluralCapitalized ?? "Documents"

        let numFields = CollectionChartBuilder.numericFields(in: fields)
        let catFields = CollectionChartBuilder.categoricalFields(in: fields)
        let dtFields = CollectionChartBuilder.dateFields(in: fields)

        let availablePerspectives: [CollectionChartPerspective] = {
            var list: [CollectionChartPerspective] = []
            if !numFields.isEmpty { list.append(.metricComparison) }
            if !catFields.isEmpty { list.append(.categoryBreakdown) }
            if !dtFields.isEmpty { list.append(.timelineTrend) }
            return list
        }()

        return Group {
            if docs.isEmpty || availablePerspectives.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "chart.bar.xaxis")
                        .font(.system(size: 32, weight: .regular))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text(docs.isEmpty ? "No \(pluralUnit) to chart" : "No quantitative or categorical fields")
                        .font(.system(size: 15.5, weight: .semibold))
                    Text(
                        docs.isEmpty
                            ? "Add \(pluralUnit) to visualize trends, totals, and category distributions."
                            : "Add a Number, Currency, Formula, Dropdown, Checkbox, Rating, or Date field in Fields to visualize patterns."
                    )
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let effectivePerspective = availablePerspectives.contains(selectedPerspective)
                    ? selectedPerspective
                    : availablePerspectives[0]

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        // Primary Toolbar: Perspective Switcher + Field Selector + Item Unit Pill
                        HStack(spacing: 10) {
                            if availablePerspectives.count > 1 {
                                Picker("Chart Perspective", selection: $selectedPerspective) {
                                    ForEach(availablePerspectives) { p in
                                        Label(p.displayName, systemImage: p.symbolName)
                                            .tag(p)
                                    }
                                }
                                .pickerStyle(.segmented)
                                .labelsHidden()
                                .frame(maxWidth: 320)
                                .accessibilityLabel("Chart Perspective")
                                .accessibilityHint(effectivePerspective.accessibilityDescription)
                            }

                            Spacer(minLength: 8)

                            fieldPicker(
                                for: effectivePerspective,
                                numFields: numFields,
                                catFields: catFields,
                                dtFields: dtFields
                            )

                            if let col {
                                unitCustomizerButton(for: col, pluralCap: pluralCap, accent: accent)
                            }
                        }

                        // Contextual Analytics Customization Strip
                        analyticsCustomizationBar(
                            for: effectivePerspective,
                            numFields: numFields,
                            catFields: catFields,
                            singularCap: singularCap,
                            pluralCap: pluralCap,
                            accent: accent
                        )

                        switch effectivePerspective {
                        case .metricComparison:
                            if let metricField = resolvedField(selectedID: selectedMetricFieldID, candidates: numFields) {
                                metricComparisonStage(
                                    field: metricField,
                                    allFields: fields,
                                    catFields: catFields,
                                    docs: docs,
                                    accent: accent,
                                    singularUnit: singularUnit,
                                    pluralUnit: pluralUnit,
                                    singularCap: singularCap
                                )
                            }
                        case .categoryBreakdown:
                            if let catField = resolvedField(selectedID: selectedCategoryFieldID, candidates: catFields) {
                                categoryBreakdownStage(
                                    field: catField,
                                    numFields: numFields,
                                    docs: docs,
                                    accent: accent,
                                    singularUnit: singularUnit,
                                    pluralUnit: pluralUnit,
                                    singularCap: singularCap,
                                    pluralCap: pluralCap
                                )
                            }
                        case .timelineTrend:
                            if let dateField = resolvedField(selectedID: selectedDateFieldID, candidates: dtFields) {
                                timelineTrendStage(
                                    field: dateField,
                                    numFields: numFields,
                                    docs: docs,
                                    accent: accent,
                                    singularUnit: singularUnit,
                                    pluralUnit: pluralUnit,
                                    singularCap: singularCap,
                                    pluralCap: pluralCap
                                )
                            }
                        }
                    }
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.width
                    } action: { newWidth in
                        if newWidth > 160, abs(newWidth - availableCardWidth) > 0.5 {
                            availableCardWidth = newWidth
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 20)
                }
                .curioFluidScroll(edgeBlurLength: 28)
                .onAppear {
                    if !availablePerspectives.contains(selectedPerspective), let first = availablePerspectives.first {
                        selectedPerspective = first
                    }
                }
            }
        }
    }

    // MARK: - Toolbar Pickers, Unit Customizer & Contextual Analytics Controls

    private func unitCustomizerButton(for col: CollectionSchema, pluralCap: String, accent: Color) -> some View {
        Button {
            draftSingularUnit = col.itemSingularName ?? ""
            draftPluralUnit = col.itemPluralName ?? ""
            showUnitEditorPopover = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: col.hasCustomItemUnit ? "tag.fill" : "tag")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(col.hasCustomItemUnit ? accent : .secondary)
                Text("Unit: \(pluralCap)")
                    .font(.system(size: 12, weight: .medium))
            }
        }
        .curioPillButton(prominent: false, compact: true)
        .help("Customize singular and plural item unit for charts (e.g. subscription / subscriptions)")
        .accessibilityLabel("Item unit: \(pluralCap). Click to customize.")
        .popover(isPresented: $showUnitEditorPopover, arrowEdge: .bottom) {
            let inferred = col.inferredItemUnit
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Chart Item Unit")
                        .font(.system(size: 13.5, weight: .semibold))
                    Text("Auto-detected as “\(inferred.singular)” / “\(inferred.plural)” from \(col.name).")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Text("Singular")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 56, alignment: .leading)
                        TextField(inferred.singular, text: $draftSingularUnit)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12.5))
                    }
                    HStack(spacing: 8) {
                        Text("Plural")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 56, alignment: .leading)
                        TextField(inferred.plural, text: $draftPluralUnit)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12.5))
                    }
                }

                HStack {
                    if col.hasCustomItemUnit || !draftSingularUnit.isEmpty || !draftPluralUnit.isEmpty {
                        Button("Auto-Detect") {
                            draftSingularUnit = ""
                            draftPluralUnit = ""
                            var updated = col
                            updated.itemSingularName = nil
                            updated.itemPluralName = nil
                            store.updateCollection(updated)
                            showUnitEditorPopover = false
                        }
                        .curioPillButton(prominent: false, compact: true)
                    }

                    Spacer()

                    Button("Save") {
                        var updated = col
                        let cleanS = draftSingularUnit.trimmingCharacters(in: .whitespacesAndNewlines)
                        let cleanP = draftPluralUnit.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.itemSingularName = cleanS.isEmpty ? nil : cleanS
                        updated.itemPluralName = cleanP.isEmpty ? nil : cleanP
                        store.updateCollection(updated)
                        showUnitEditorPopover = false
                    }
                    .curioPillButton(prominent: true, compact: true)
                }
            }
            .padding(14)
            .frame(width: 286)
        }
    }

    @ViewBuilder
    private func analyticsCustomizationBar(
        for perspective: CollectionChartPerspective,
        numFields: [FieldDefinition],
        catFields: [FieldDefinition],
        singularCap: String,
        pluralCap: String,
        accent: Color
    ) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                switch perspective {
                case .metricComparison:
                    // Sort Order Menu
                    Menu {
                        ForEach(ChartMetricSortOrder.allCases) { order in
                            Button {
                                metricSortOrder = order
                                selectedBarLabel = nil
                            } label: {
                                if metricSortOrder == order {
                                    Label(order.displayName, systemImage: "checkmark")
                                } else {
                                    Text(order.displayName)
                                }
                            }
                        }
                    } label: {
                        controlChipLabel(icon: "arrow.up.arrow.down", prefix: "Sort", value: metricSortOrder.displayName)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()

                    // Item Scope / Limit Menu
                    Menu {
                        ForEach(ChartMetricItemLimit.allCases) { lim in
                            Button {
                                metricItemLimit = lim
                                selectedBarLabel = nil
                            } label: {
                                if metricItemLimit == lim {
                                    Label(lim.displayName, systemImage: "checkmark")
                                } else {
                                    Text(lim.displayName)
                                }
                            }
                        }
                    } label: {
                        controlChipLabel(icon: "number", prefix: "Scope", value: metricItemLimit.displayName)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()

                    // Reference Line Menu
                    Menu {
                        ForEach(ChartReferenceRuleMode.allCases) { mode in
                            Button {
                                metricReferenceRule = mode
                            } label: {
                                if metricReferenceRule == mode {
                                    Label(mode.displayName, systemImage: "checkmark")
                                } else {
                                    Text(mode.displayName)
                                }
                            }
                        }
                    } label: {
                        controlChipLabel(icon: "line.diagonal", prefix: "Line", value: metricReferenceRule.shortLabel)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()

                    // Secondary Color-By Category Encoding
                    if !catFields.isEmpty {
                        let activeColorField = catFields.first(where: { $0.id == metricColorByFieldID })
                        Menu {
                            Button {
                                metricColorByFieldID = nil
                            } label: {
                                if activeColorField == nil {
                                    Label("None (Collection Accent)", systemImage: "checkmark")
                                } else {
                                    Text("None (Collection Accent)")
                                }
                            }
                            Divider()
                            ForEach(catFields) { cf in
                                Button {
                                    metricColorByFieldID = cf.id
                                } label: {
                                    if activeColorField?.id == cf.id {
                                        Label(cf.name, systemImage: "checkmark")
                                    } else {
                                        Text(cf.name)
                                    }
                                }
                            }
                        } label: {
                            controlChipLabel(
                                icon: "paintpalette",
                                prefix: "Color",
                                value: activeColorField?.name ?? "Accent",
                                highlighted: activeColorField != nil,
                                accent: accent
                            )
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }

                case .categoryBreakdown:
                    // Chart Style (Columns / Horizontal Bars / Donut)
                    HStack(spacing: 3) {
                        ForEach(ChartBreakdownVisualStyle.allCases) { style in
                            let selected = (breakdownVisualStyle == style)
                            Button {
                                breakdownVisualStyle = style
                                selectedSectorAngle = nil
                            } label: {
                                Label(style.displayName, systemImage: style.symbolName)
                                    .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                                    .foregroundStyle(selected ? accent : .secondary)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(
                                        Capsule()
                                            .fill(selected ? accent.opacity(colorScheme == .dark ? 0.18 : 0.12) : Color.clear)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(
                        Capsule()
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.065 : 0.04))
                    )

                    // Measure / Value Aggregation Picker
                    if !numFields.isEmpty {
                        measurePickerMenu(
                            aggregation: $breakdownAggregation,
                            measureFieldID: $breakdownMeasureFieldID,
                            numFields: numFields,
                            singularCap: singularCap,
                            pluralCap: pluralCap,
                            accent: accent
                        ) {
                            selectedBucketName = nil
                            hoveredBucketName = nil
                            selectedSectorAngle = nil
                        }
                    }

                case .timelineTrend:
                    // Mark Style (Area+Line vs Columns)
                    HStack(spacing: 3) {
                        ForEach(ChartTimelineMarkStyle.allCases) { style in
                            let selected = (timelineMarkStyle == style)
                            Button {
                                timelineMarkStyle = style
                            } label: {
                                Label(style.displayName, systemImage: style.symbolName)
                                    .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                                    .foregroundStyle(selected ? accent : .secondary)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(
                                        Capsule()
                                            .fill(selected ? accent.opacity(colorScheme == .dark ? 0.18 : 0.12) : Color.clear)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(
                        Capsule()
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.065 : 0.04))
                    )

                    // Time Granularity (Month / Quarter / Year)
                    Menu {
                        ForEach(ChartTimelineGranularity.allCases) { gran in
                            Button {
                                timelineGranularity = gran
                                selectedTimelinePeriodLabel = nil
                                hoveredTimelinePeriodLabel = nil
                            } label: {
                                if timelineGranularity == gran {
                                    Label(gran.displayName, systemImage: "checkmark")
                                } else {
                                    Text(gran.displayName)
                                }
                            }
                        }
                    } label: {
                        controlChipLabel(icon: "calendar", prefix: "Period", value: timelineGranularity.displayName)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()

                    // Measure Picker
                    if !numFields.isEmpty {
                        measurePickerMenu(
                            aggregation: $timelineAggregation,
                            measureFieldID: $timelineMeasureFieldID,
                            numFields: numFields,
                            singularCap: singularCap,
                            pluralCap: pluralCap,
                            accent: accent
                        ) {
                            selectedTimelinePeriodLabel = nil
                            hoveredTimelinePeriodLabel = nil
                        }
                    }

                    // Cumulative Running Total Toggle
                    Button {
                        timelineCumulative.toggle()
                    } label: {
                        controlChipLabel(
                            icon: "chart.line.uptrend.xyaxis",
                            prefix: nil,
                            value: "Cumulative",
                            highlighted: timelineCumulative,
                            accent: accent
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Cumulative running total")
                    .accessibilityAddTraits(timelineCumulative ? .isSelected : [])
                }
            }
        }
    }

    private func measurePickerMenu(
        aggregation: Binding<ChartAggregationKind>,
        measureFieldID: Binding<UUID?>,
        numFields: [FieldDefinition],
        singularCap: String,
        pluralCap: String,
        accent: Color,
        onChange: @escaping () -> Void
    ) -> some View {
        let activeMeasureField: FieldDefinition? = {
            guard aggregation.wrappedValue != .count else { return nil }
            if let id = measureFieldID.wrappedValue, let match = numFields.first(where: { $0.id == id }) {
                return match
            }
            return numFields.first
        }()
        let summaryLabel: String = {
            if let mf = activeMeasureField {
                let verb = aggregation.wrappedValue == .average ? "Avg" : "Sum"
                return "\(verb) · \(mf.name)"
            }
            return "\(pluralCap) Count"
        }()

        return Menu {
            Button {
                aggregation.wrappedValue = .count
                measureFieldID.wrappedValue = nil
                onChange()
            } label: {
                if activeMeasureField == nil {
                    Label("Count (\(pluralCap))", systemImage: "checkmark")
                } else {
                    Text("Count (\(pluralCap))")
                }
            }

            Divider()

            Section("Total (Sum)") {
                ForEach(numFields) { mf in
                    Button {
                        aggregation.wrappedValue = .sum
                        measureFieldID.wrappedValue = mf.id
                        onChange()
                    } label: {
                        if aggregation.wrappedValue == .sum && activeMeasureField?.id == mf.id {
                            Label("Sum of \(mf.name)", systemImage: "checkmark")
                        } else {
                            Text("Sum of \(mf.name)")
                        }
                    }
                }
            }

            Section("Average") {
                ForEach(numFields) { mf in
                    Button {
                        aggregation.wrappedValue = .average
                        measureFieldID.wrappedValue = mf.id
                        onChange()
                    } label: {
                        if aggregation.wrappedValue == .average && activeMeasureField?.id == mf.id {
                            Label("Average \(mf.name)", systemImage: "checkmark")
                        } else {
                            Text("Average \(mf.name)")
                        }
                    }
                }
            }
        } label: {
            controlChipLabel(
                icon: "function",
                prefix: "Measure",
                value: summaryLabel,
                highlighted: activeMeasureField != nil,
                accent: accent
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private func controlChipLabel(
        icon: String,
        prefix: String?,
        value: String,
        highlighted: Bool = false,
        accent: Color = .accentColor
    ) -> some View {
        let bgFill: Color = highlighted
            ? accent.opacity(colorScheme == .dark ? 0.18 : 0.11)
            : Color.primary.opacity(colorScheme == .dark ? 0.065 : 0.04)
        let strokeColor: Color = highlighted
            ? accent.opacity(colorScheme == .dark ? 0.34 : 0.22)
            : Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.075)

        return HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(highlighted ? accent : .secondary)
            if let prefix {
                Text("\(prefix):")
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(highlighted ? accent : .primary)
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.system(size: 8.5, weight: .bold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5.5)
        .background(Capsule().fill(bgFill))
        .overlay(Capsule().strokeBorder(strokeColor, lineWidth: 0.75))
    }

    private func resolvedField(selectedID: UUID?, candidates: [FieldDefinition]) -> FieldDefinition? {
        if let selectedID, let match = candidates.first(where: { $0.id == selectedID }) {
            return match
        }
        if let summaryFieldID = store.activeCollection?.summaryEntries.compactMap(\.fieldID).first,
           let match = candidates.first(where: { $0.id == summaryFieldID }) {
            return match
        }
        return candidates.first
    }

    @ViewBuilder
    private func fieldPicker(
        for perspective: CollectionChartPerspective,
        numFields: [FieldDefinition],
        catFields: [FieldDefinition],
        dtFields: [FieldDefinition]
    ) -> some View {
        switch perspective {
        case .metricComparison where numFields.count > 1:
            Picker(
                "Metric Field",
                selection: Binding(
                    get: { resolvedField(selectedID: selectedMetricFieldID, candidates: numFields)?.id ?? numFields[0].id },
                    set: {
                        selectedMetricFieldID = $0
                        selectedBarLabel = nil
                        hoveredBarLabel = nil
                    }
                )
            ) {
                ForEach(numFields) { f in
                    Text(f.name).tag(f.id)
                }
            }
            .fixedSize()
            .accessibilityLabel("Metric Field")
        case .categoryBreakdown where catFields.count > 1:
            Picker(
                "Category Field",
                selection: Binding(
                    get: { resolvedField(selectedID: selectedCategoryFieldID, candidates: catFields)?.id ?? catFields[0].id },
                    set: {
                        selectedCategoryFieldID = $0
                        selectedBucketName = nil
                        hoveredBucketName = nil
                        selectedSectorAngle = nil
                    }
                )
            ) {
                ForEach(catFields) { f in
                    Text(f.name).tag(f.id)
                }
            }
            .fixedSize()
            .accessibilityLabel("Category Field")
        case .timelineTrend where dtFields.count > 1:
            Picker(
                "Date Field",
                selection: Binding(
                    get: { resolvedField(selectedID: selectedDateFieldID, candidates: dtFields)?.id ?? dtFields[0].id },
                    set: {
                        selectedDateFieldID = $0
                        selectedTimelinePeriodLabel = nil
                        hoveredTimelinePeriodLabel = nil
                    }
                )
            ) {
                ForEach(dtFields) { f in
                    Text(f.name).tag(f.id)
                }
            }
            .fixedSize()
            .accessibilityLabel("Date Field")
        default:
            EmptyView()
        }
    }

    // MARK: 1. Quantitative Values Stage (Stats, Reference Lines, Secondary Color Encoding & Ranked Breakdown)

    private func metricComparisonStage(
        field: FieldDefinition,
        allFields: [FieldDefinition],
        catFields: [FieldDefinition],
        docs: [DocumentRecord],
        accent: Color,
        singularUnit: String,
        pluralUnit: String,
        singularCap: String
    ) -> some View {
        let activeColorField = catFields.first(where: { $0.id == metricColorByFieldID })
        let colorOptions = activeColorField.map { store.resolvedOptions(for: $0) } ?? []
        let rich = CollectionChartBuilder.buildRichMetricSeries(
            field: field,
            allFields: allFields,
            documents: docs,
            context: store.formulaContext,
            sortOrder: metricSortOrder,
            limit: metricItemLimit.rawValue,
            colorByField: activeColorField,
            colorOptions: colorOptions
        )
        let stats = rich.stats
        let totalStr = CollectionChartBuilder.formatNumeric(stats.total, for: field)
        let avgStr = CollectionChartBuilder.formatNumeric(stats.average, for: field)
        let medianStr = CollectionChartBuilder.formatNumeric(stats.median, for: field)
        let minStr = CollectionChartBuilder.formatNumeric(stats.minimum, for: field)
        let maxStr = CollectionChartBuilder.formatNumeric(stats.maximum, for: field)

        let highestBar = rich.bars.max(by: { $0.value < $1.value })
        let activeLabel = selectedBarLabel ?? hoveredBarLabel
        let activeBar = rich.bars.first(where: { $0.label == activeLabel })

        let headline = rich.bars.isEmpty
            ? "No numeric values recorded for \(field.name)"
            : "\(field.name)"
        let subtitle: String = {
            if let activeBar {
                let share = stats.total > 0 ? Int((activeBar.value / stats.total * 100).rounded()) : 0
                let catSuffix = activeBar.categoryLabel.map { " · \($0)" } ?? ""
                return "\(activeBar.label)\(catSuffix) · \(activeBar.formattedValue) (\(share)% of total)"
            }
            guard let highestBar else { return "Enter values in \(field.name) to compare \(pluralUnit)." }
            if stats.count == 1 {
                return "1 \(singularUnit) · \(highestBar.label): \(highestBar.formattedValue)"
            }
            let shownNote = rich.bars.count < stats.count ? "Showing \(rich.bars.count) of \(stats.count) \(pluralUnit)" : "Across \(stats.count) \(pluralUnit)"
            return "\(shownNote) · Highest: \(highestBar.label) (\(highestBar.formattedValue))"
        }()

        let metrics = CollectionChartBuilder.slotMetrics(
            itemCount: rich.bars.count,
            availableCardWidth: availableCardWidth
        )
        let maxBarVal = max(rich.bars.map(\.value).max() ?? 0, max(stats.average, stats.median))
        let yUpper = maxBarVal > 0 ? maxBarVal * 1.24 : 1.0
        let rightmostLabel = rich.bars.last?.label
        let leftmostLabel = rich.bars.first?.label

        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(headline.uppercased())
                            .font(.system(size: 11, weight: .semibold))
                            .tracking(0.5)
                            .foregroundStyle(.secondary)
                        if !rich.bars.isEmpty {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(activeBar?.formattedValue ?? totalStr)
                                    .font(.system(size: headlineSize + 5, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(.primary)
                                Text(activeBar != nil ? "selected" : "total")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Text(subtitle)
                            .font(.system(size: labelSize, weight: activeBar != nil ? .semibold : .regular))
                            .foregroundStyle(activeBar != nil ? accent : .secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    if let pinnedBar = rich.bars.first(where: { $0.label == selectedBarLabel }) {
                        HStack(spacing: 8) {
                            Button {
                                selectedBarLabel = nil
                            } label: {
                                Text("Clear")
                                    .font(.system(size: 12, weight: .medium))
                            }
                            .curioPillButton(prominent: false, compact: true)
                            .accessibilityLabel("Clear bar selection")

                            Button {
                                store.selectedDocumentIDs = [pinnedBar.id]
                            } label: {
                                Label("Select \(singularCap)", systemImage: "arrow.up.right.circle.fill")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .curioPillButton(prominent: true, compact: true)
                            .accessibilityLabel("Select \(singularUnit) \(pinnedBar.label)")
                        }
                    } else if !rich.bars.isEmpty {
                        HStack(spacing: 7) {
                            kpiPill(title: "Average", value: avgStr, tint: accent)
                            if stats.count > 1 {
                                kpiPill(title: "Median", value: medianStr, tint: .secondary)
                                kpiPill(title: "Range", value: "\(minStr)–\(maxStr)", tint: .secondary)
                            }
                        }
                    }
                }

                // Inline Legend when secondary Color-By Category is active
                if !rich.legend.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(rich.legend, id: \.label) { entry in
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(Color(hex: entry.colorHex))
                                        .frame(width: 8, height: 8)
                                    Text(entry.label)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                if rich.bars.isEmpty {
                    Text("No numeric data available yet.")
                        .font(.system(size: 13.5))
                        .foregroundStyle(.secondary)
                        .frame(height: 220)
                        .frame(maxWidth: .infinity)
                } else {
                    let chartPlot = metricChartCanvas(
                        bars: rich.bars,
                        stats: stats,
                        field: field,
                        singularCap: singularCap,
                        accent: accent,
                        activeLabel: activeLabel,
                        avgStr: avgStr,
                        medianStr: medianStr,
                        leftmostLabel: leftmostLabel,
                        rightmostLabel: rightmostLabel,
                        metrics: metrics,
                        yUpper: yUpper
                    )

                    Group {
                        if metrics.needsHorizontalScroll {
                            ScrollView(.horizontal, showsIndicators: false) {
                                chartPlot
                            }
                            .curioFluidScroll(axes: .horizontal, edgeBlurLength: 28)
                        } else {
                            chartPlot
                        }
                    }
                    .accessibilityChartDescriptor(
                        CurioChartAudioDescriptor(
                            title: "\(field.name) · \(totalStr)",
                            summary: subtitle,
                            xTitle: singularCap,
                            yTitle: field.name,
                            isContinuous: false,
                            points: rich.bars.map { ($0.label, $0.value) }
                        )
                    )
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Column chart comparing \(field.name). Total \(totalStr). \(subtitle)")
                    .accessibilityHint("Hover or click a column to inspect its exact value.")
                }
            }
            .padding(22)
            .curioGroupedCard(cornerRadius: 16)

            if !rich.bars.isEmpty {
                metricBreakdownCard(
                    bars: rich.bars,
                    total: stats.total,
                    maxValue: max(rich.bars.map(\.value).max() ?? 1, 0.0001),
                    fieldName: field.name,
                    singularUnit: singularUnit,
                    pluralUnit: pluralUnit,
                    accent: accent,
                    activeLabel: activeLabel
                )
            }
        }
    }

    private func metricChartCanvas(
        bars: [ChartMetricBarDatum],
        stats: ChartMetricSummaryStats,
        field: FieldDefinition,
        singularCap: String,
        accent: Color,
        activeLabel: String?,
        avgStr: String,
        medianStr: String,
        leftmostLabel: String?,
        rightmostLabel: String?,
        metrics: ChartSlotMetrics,
        yUpper: Double
    ) -> some View {
        let showAvgRule = bars.count > 1 && (metricReferenceRule == .average || metricReferenceRule == .both)
        let showMedRule = bars.count > 1 && (metricReferenceRule == .median || metricReferenceRule == .both)

        return Chart {
            if showAvgRule {
                RuleMark(y: .value("Average", stats.average))
                    .foregroundStyle(Color.primary.opacity(contrast == .increased ? 0.48 : 0.24))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    .annotation(
                        position: .top,
                        alignment: .trailing,
                        spacing: 6,
                        overflowResolution: .init(x: .fit(to: .plot), y: .fit(to: .plot))
                    ) {
                        if activeLabel == nil || activeLabel != rightmostLabel {
                            opaqueChartBadge(
                                prefix: "Avg",
                                value: avgStr,
                                tint: nil,
                                emphasized: false
                            )
                        }
                    }
                    .accessibilityLabel("Collection average")
                    .accessibilityValue(avgStr)
            }

            if showMedRule {
                RuleMark(y: .value("Median", stats.median))
                    .foregroundStyle(accent.opacity(contrast == .increased ? 0.65 : 0.40))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                    .annotation(
                        position: .bottom,
                        alignment: .leading,
                        spacing: 6,
                        overflowResolution: .init(x: .fit(to: .plot), y: .fit(to: .plot))
                    ) {
                        if activeLabel == nil || activeLabel != leftmostLabel {
                            opaqueChartBadge(
                                prefix: "Med",
                                value: medianStr,
                                tint: accent,
                                emphasized: false
                            )
                        }
                    }
                    .accessibilityLabel("Collection median")
                    .accessibilityValue(medianStr)
            }

            ForEach(Array(bars.enumerated()), id: \.element.id) { idx, item in
                let isSelected = (activeLabel == item.label)
                let isDimmed = (activeLabel != nil && !isSelected)
                let barTint = item.categoryColorHex.map { Color(hex: $0) } ?? accent

                BarMark(
                    x: .value(singularCap, item.label),
                    y: .value(field.name, item.value),
                    width: .fixed(metrics.barWidth)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            barTint.opacity(contrast == .increased ? 1.0 : (isDimmed ? 0.30 : 0.96)),
                            barTint.opacity(contrast == .increased ? 0.88 : (isDimmed ? 0.18 : 0.72))
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .cornerRadius(7, style: .continuous)
                .annotation(
                    position: .top,
                    alignment: .center,
                    spacing: 7,
                    overflowResolution: .init(x: .fit(to: .plot), y: .fit(to: .plot))
                ) {
                    if isSelected {
                        opaqueChartBadge(
                            prefix: differentiateWithoutColor ? "#\(idx + 1)" : nil,
                            value: item.formattedValue,
                            tint: barTint,
                            emphasized: true
                        )
                    } else if differentiateWithoutColor {
                        Text("#\(idx + 1)")
                            .font(.system(size: 10.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityLabel(item.label)
                .accessibilityValue("\(field.name): \(item.formattedValue)")
            }
        }
        .chartYScale(domain: 0...yUpper)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.75, dash: [3, 4]))
                    .foregroundStyle(Color.primary.opacity(contrast == .increased ? 0.20 : 0.08))
                AxisValueLabel {
                    if let numericVal = value.as(Double.self) {
                        Text(CollectionChartBuilder.formatAxisTick(numericVal, for: field))
                            .font(.system(size: 11, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: bars.map(\.label)) { value in
                if let label = value.as(String.self) {
                    let isSelected = (activeLabel == label)
                    AxisValueLabel {
                        Text(label)
                            .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .truncationMode(.tail)
                            .frame(width: metrics.labelWidth, alignment: .top)
                            .padding(.top, 6)
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                Color.clear
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location):
                            guard let plotFrame = proxy.plotFrame else { return }
                            let origin = geo[plotFrame].origin
                            let plotX = location.x - origin.x
                            let plotRect = geo[plotFrame]
                            guard plotX >= 0, plotX <= plotRect.width else {
                                hoveredBarLabel = nil
                                return
                            }
                            if let hit = proxy.value(atX: plotX, as: String.self),
                               bars.contains(where: { $0.label == hit }) {
                                hoveredBarLabel = hit
                            } else {
                                hoveredBarLabel = nil
                            }
                        case .ended:
                            hoveredBarLabel = nil
                        }
                    }
                    .onTapGesture { location in
                        guard let plotFrame = proxy.plotFrame else { return }
                        let origin = geo[plotFrame].origin
                        let plotX = location.x - origin.x
                        if let hit = proxy.value(atX: plotX, as: String.self),
                           bars.contains(where: { $0.label == hit }) {
                            selectedBarLabel = (selectedBarLabel == hit) ? nil : hit
                        } else {
                            selectedBarLabel = nil
                        }
                    }
            }
        }
        .frame(width: metrics.plotWidth, height: 288)
        .padding(.top, 6)
    }

    private func metricBreakdownCard(
        bars: [ChartMetricBarDatum],
        total: Double,
        maxValue: Double,
        fieldName: String,
        singularUnit: String,
        pluralUnit: String,
        accent: Color,
        activeLabel: String?
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Ranked Breakdown")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer()
                Text("\(bars.count) \(bars.count == 1 ? singularUnit : pluralUnit)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 13)

            Divider()
                .opacity(0.6)

            ForEach(Array(bars.enumerated()), id: \.element.id) { idx, item in
                let isSelected = (activeLabel == item.label)
                let ratio = maxValue > 0 ? min(1, max(0, item.value / maxValue)) : 0
                let sharePct = total > 0 ? Int((item.value / total * 100).rounded()) : 0
                let rowTint = item.categoryColorHex.map { Color(hex: $0) } ?? accent

                Button {
                    if selectedBarLabel == item.label {
                        store.selectedDocumentIDs = [item.id]
                    } else {
                        selectedBarLabel = item.label
                    }
                } label: {
                    HStack(spacing: 12) {
                        Text("\(idx + 1)")
                            .font(.system(size: 11.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? rowTint : .secondary)
                            .frame(width: 22, alignment: .trailing)

                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 8) {
                                Text(item.label)
                                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                if let cat = item.categoryLabel {
                                    Text(cat)
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundStyle(rowTint)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background(rowTint.opacity(0.12), in: Capsule())
                                }
                                Spacer(minLength: 8)
                                if total > 0 {
                                    Text("\(sharePct)%")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                }
                                Text(item.formattedValue)
                                    .font(.system(size: 13, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(isSelected ? rowTint : .primary)
                            }

                            GeometryReader { barGeo in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.055))
                                    Capsule()
                                        .fill(rowTint.opacity(isSelected ? 0.95 : 0.72))
                                        .frame(width: max(4, barGeo.size.width * ratio))
                                }
                            }
                            .frame(height: 5)
                        }

                        Image(systemName: "chevron.right")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(
                        isSelected
                            ? rowTint.opacity(colorScheme == .dark ? 0.13 : 0.07)
                            : Color.clear
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    if hovering {
                        hoveredBarLabel = item.label
                    } else if hoveredBarLabel == item.label {
                        hoveredBarLabel = nil
                    }
                }
                .accessibilityLabel("\(idx + 1). \(item.label), \(fieldName) \(item.formattedValue), \(sharePct) percent of total")
                .accessibilityHint("Click to highlight in chart, or click again to select \(singularUnit)")

                if idx < bars.count - 1 {
                    Divider()
                        .padding(.leading, 52)
                        .opacity(0.45)
                }
            }
        }
        .curioGroupedCard(cornerRadius: 16)
    }

    // MARK: 2. Category Breakdown Stage (Columns, Horizontal Bars & Donut SectorMark + Count/Sum/Average)

    private func categoryBreakdownStage(
        field: FieldDefinition,
        numFields: [FieldDefinition],
        docs: [DocumentRecord],
        accent: Color,
        singularUnit: String,
        pluralUnit: String,
        singularCap: String,
        pluralCap: String
    ) -> some View {
        let activeMeasureField: FieldDefinition? = {
            guard breakdownAggregation != .count else { return nil }
            if let id = breakdownMeasureFieldID, let match = numFields.first(where: { $0.id == id }) {
                return match
            }
            return numFields.first
        }()
        let effectiveAgg: ChartAggregationKind = (activeMeasureField == nil) ? .count : breakdownAggregation

        let options = store.resolvedOptions(for: field)
        let aggregated = CollectionChartBuilder.buildAggregatedCategoryBuckets(
            categoryField: field,
            options: options,
            documents: docs,
            aggregation: effectiveAgg,
            measureField: activeMeasureField,
            context: store.formulaContext
        )
        let buckets = aggregated.buckets
        let donutSlices = CollectionChartBuilder.groupDonutSlices(
            buckets,
            maxSlices: 6,
            measureField: activeMeasureField,
            aggregation: effectiveAgg
        )

        let angleHoveredSlice = CollectionChartBuilder.sliceForAngle(selectedSectorAngle, in: donutSlices)
        let activeBucketKey = selectedBucketName ?? hoveredBucketName ?? angleHoveredSlice?.bucket
        let activeBucket = buckets.first(where: { $0.bucket == activeBucketKey })
            ?? donutSlices.first(where: { $0.bucket == activeBucketKey })

        let measureAxisTitle: String = {
            if let mf = activeMeasureField {
                return effectiveAgg == .average ? "Avg \(mf.name)" : mf.name
            }
            return pluralCap
        }()
        let headline: String = {
            if let mf = activeMeasureField {
                let prefix = effectiveAgg == .average ? "Average \(mf.name)" : "\(mf.name)"
                return "\(prefix) by \(field.name)"
            }
            return "\(pluralCap) by \(field.name)"
        }()
        let totalDisplay: String = {
            if let mf = activeMeasureField {
                return CollectionChartBuilder.formatNumeric(aggregated.totalValue, for: mf)
            }
            return "\(docs.count)"
        }()

        let denominator = max(0.0001, buckets.reduce(0.0) { $0 + $1.value })
        let subtitle: String = {
            if let activeBucket {
                let pct = aggregated.totalValue > 0
                    ? Int((activeBucket.value / (effectiveAgg == .count ? Double(max(1, docs.count)) : denominator) * 100).rounded())
                    : 0
                if activeMeasureField != nil {
                    let countNote = "\(activeBucket.count) \(activeBucket.count == 1 ? singularUnit : pluralUnit)"
                    return "\(activeBucket.bucket) · \(activeBucket.formattedValue) (\(pct)% · \(countNote))"
                }
                return "\(activeBucket.bucket) · \(activeBucket.count) \(activeBucket.count == 1 ? singularUnit : pluralUnit) (\(pct)%)"
            }
            guard let topBucket = buckets.first else { return "No categories recorded yet." }
            if activeMeasureField != nil {
                return "Highest: \(topBucket.bucket) (\(topBucket.formattedValue) across \(topBucket.count) \(topBucket.count == 1 ? singularUnit : pluralUnit))"
            }
            return "Most common: \(topBucket.bucket) (\(topBucket.count) of \(docs.count) \(docs.count == 1 ? singularUnit : pluralUnit))"
        }()

        let maxVal = buckets.map(\.value).max() ?? 1

        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(field.name.uppercased())
                            .font(.system(size: 11, weight: .semibold))
                            .tracking(0.5)
                            .foregroundStyle(.secondary)
                        Text(headline)
                            .font(.system(size: headlineSize, weight: .bold))
                        Text(subtitle)
                            .font(.system(size: labelSize, weight: activeBucket != nil ? .semibold : .regular))
                            .foregroundStyle(activeBucket != nil ? accent : .secondary)
                    }
                    Spacer()
                    kpiPill(
                        title: activeMeasureField != nil ? (effectiveAgg == .average ? "Overall Avg" : "Total") : pluralCap,
                        value: totalDisplay,
                        tint: accent
                    )
                }

                if buckets.isEmpty {
                    Text("No categorical values available yet.")
                        .font(.system(size: 13.5))
                        .foregroundStyle(.secondary)
                        .frame(height: 220)
                        .frame(maxWidth: .infinity)
                } else {
                    Group {
                        switch breakdownVisualStyle {
                        case .columns:
                            categoryVerticalColumnsPlot(
                                field: field,
                                buckets: buckets,
                                measureField: activeMeasureField,
                                effectiveAgg: effectiveAgg,
                                measureAxisTitle: measureAxisTitle,
                                singularUnit: singularUnit,
                                pluralUnit: pluralUnit,
                                docsCount: docs.count,
                                denominator: denominator,
                                accent: accent,
                                activeBucketKey: activeBucketKey
                            )
                        case .horizontalBars:
                            categoryHorizontalBarsPlot(
                                field: field,
                                buckets: buckets,
                                measureField: activeMeasureField,
                                effectiveAgg: effectiveAgg,
                                measureAxisTitle: measureAxisTitle,
                                singularUnit: singularUnit,
                                pluralUnit: pluralUnit,
                                docsCount: docs.count,
                                denominator: denominator,
                                accent: accent,
                                activeBucketKey: activeBucketKey
                            )
                        case .donut:
                            categoryDonutPlot(
                                slices: donutSlices,
                                measureAxisTitle: measureAxisTitle,
                                totalDisplay: totalDisplay,
                                totalSubtitle: activeMeasureField != nil ? (effectiveAgg == .average ? "Avg" : "Total") : pluralCap,
                                singularUnit: singularUnit,
                                pluralUnit: pluralUnit,
                                denominator: max(0.0001, donutSlices.reduce(0.0) { $0 + $1.value }),
                                accent: accent,
                                activeBucketKey: activeBucketKey
                            )
                        }
                    }
                    .accessibilityChartDescriptor(
                        CurioChartAudioDescriptor(
                            title: headline,
                            summary: subtitle,
                            xTitle: field.name,
                            yTitle: measureAxisTitle,
                            isContinuous: false,
                            points: buckets.map { ($0.bucket, $0.value) }
                        )
                    )
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("\(headline). \(subtitle)")
                }
            }
            .padding(22)
            .curioGroupedCard(cornerRadius: 16)

            if !buckets.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Category Share")
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Text("\(buckets.count) \(buckets.count == 1 ? "category" : "categories")")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 13)

                    Divider().opacity(0.6)

                    ForEach(Array(buckets.enumerated()), id: \.element.id) { idx, item in
                        let barColor = item.colorHex.map { Color(hex: $0) } ?? accent
                        let isSelected = (activeBucketKey == item.bucket)
                        let ratio = maxVal > 0 ? min(1, max(0, item.value / maxVal)) : 0
                        let pct = Int(((item.value / (effectiveAgg == .count ? Double(max(1, docs.count)) : denominator)) * 100).rounded())

                        Button {
                            selectedBucketName = (selectedBucketName == item.bucket) ? nil : item.bucket
                        } label: {
                            HStack(spacing: 12) {
                                Circle()
                                    .fill(barColor)
                                    .frame(width: 9, height: 9)

                                VStack(alignment: .leading, spacing: 5) {
                                    HStack(spacing: 8) {
                                        Text(item.bucket)
                                            .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                                            .foregroundStyle(.primary)
                                        if activeMeasureField != nil {
                                            Text("\(item.count) \(item.count == 1 ? singularUnit : pluralUnit)")
                                                .font(.system(size: 11, weight: .regular))
                                                .foregroundStyle(.tertiary)
                                        }
                                        Spacer()
                                        Text("\(pct)%")
                                            .font(.system(size: 11.5, weight: .medium))
                                            .monospacedDigit()
                                            .foregroundStyle(.secondary)
                                        Text(item.formattedValue)
                                            .font(.system(size: 13, weight: .semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(isSelected ? barColor : .primary)
                                    }

                                    GeometryReader { barGeo in
                                        ZStack(alignment: .leading) {
                                            Capsule()
                                                .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.055))
                                            Capsule()
                                                .fill(barColor.opacity(isSelected ? 0.95 : 0.75))
                                                .frame(width: max(4, barGeo.size.width * ratio))
                                        }
                                    }
                                    .frame(height: 5)
                                }
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .background(
                                isSelected
                                    ? barColor.opacity(colorScheme == .dark ? 0.13 : 0.07)
                                    : Color.clear
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .onHover { hovering in
                            if hovering {
                                hoveredBucketName = item.bucket
                            } else if hoveredBucketName == item.bucket {
                                hoveredBucketName = nil
                            }
                        }

                        if idx < buckets.count - 1 {
                            Divider()
                                .padding(.leading, 39)
                                .opacity(0.45)
                        }
                    }
                }
                .curioGroupedCard(cornerRadius: 16)
            }
        }
    }

    @ViewBuilder
    private func categoryVerticalColumnsPlot(
        field: FieldDefinition,
        buckets: [ChartCategoryAggregatedBucketDatum],
        measureField: FieldDefinition?,
        effectiveAgg: ChartAggregationKind,
        measureAxisTitle: String,
        singularUnit: String,
        pluralUnit: String,
        docsCount: Int,
        denominator: Double,
        accent: Color,
        activeBucketKey: String?
    ) -> some View {
        let metrics = CollectionChartBuilder.slotMetrics(
            itemCount: buckets.count,
            availableCardWidth: availableCardWidth
        )
        let maxVal = buckets.map(\.value).max() ?? 1
        let intTicks = CollectionChartBuilder.integerAxisTicks(maxCount: Int(ceil(maxVal)))
        let yUpper: Double = (effectiveAgg == .count)
            ? Double(max(1, intTicks.last ?? 1)) * 1.18
            : max(maxVal * 1.22, 1.0)

        let chartPlot = Chart(buckets) { item in
            let barColor = item.colorHex.map { Color(hex: $0) } ?? accent
            let isSelected = (activeBucketKey == item.bucket)
            let isDimmed = (activeBucketKey != nil && !isSelected)
            let pct = Int(((item.value / (effectiveAgg == .count ? Double(max(1, docsCount)) : denominator)) * 100).rounded())

            BarMark(
                x: .value(field.name, item.bucket),
                y: .value(measureAxisTitle, item.value),
                width: .fixed(metrics.barWidth)
            )
            .foregroundStyle(
                LinearGradient(
                    colors: [
                        barColor.opacity(isDimmed ? 0.30 : 0.96),
                        barColor.opacity(isDimmed ? 0.18 : 0.72)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .cornerRadius(7, style: .continuous)
            .annotation(
                position: .top,
                alignment: .center,
                spacing: 7,
                overflowResolution: .init(x: .fit(to: .plot), y: .fit(to: .plot))
            ) {
                if isSelected || differentiateWithoutColor {
                    opaqueChartBadge(
                        prefix: nil,
                        value: "\(item.formattedValue) (\(pct)%)",
                        tint: barColor,
                        emphasized: isSelected
                    )
                }
            }
            .accessibilityLabel(item.bucket)
            .accessibilityValue(
                measureField != nil
                    ? "\(item.formattedValue), \(pct) percent"
                    : "\(item.count) \(item.count == 1 ? singularUnit : pluralUnit), \(pct) percent"
            )
        }
        .chartYScale(domain: 0...yUpper)
        .chartYAxis {
            if let mf = measureField, effectiveAgg != .count {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.75, dash: [3, 4]))
                        .foregroundStyle(Color.primary.opacity(contrast == .increased ? 0.20 : 0.08))
                    AxisValueLabel {
                        if let dbl = value.as(Double.self) {
                            Text(CollectionChartBuilder.formatAxisTick(dbl, for: mf))
                                .font(.system(size: 11, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } else {
                AxisMarks(position: .leading, values: intTicks) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.75, dash: [3, 4]))
                        .foregroundStyle(Color.primary.opacity(contrast == .increased ? 0.20 : 0.08))
                    AxisValueLabel {
                        if let intVal = value.as(Int.self) {
                            Text("\(intVal)")
                                .font(.system(size: 11, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: buckets.map(\.bucket)) { value in
                if let label = value.as(String.self) {
                    let isSelected = (activeBucketKey == label)
                    AxisValueLabel {
                        Text(label)
                            .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .truncationMode(.tail)
                            .frame(width: metrics.labelWidth, alignment: .top)
                            .padding(.top, 6)
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                Color.clear
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location):
                            guard let plotFrame = proxy.plotFrame else { return }
                            let plotX = location.x - geo[plotFrame].origin.x
                            guard plotX >= 0, plotX <= geo[plotFrame].width else {
                                hoveredBucketName = nil
                                return
                            }
                            if let hit = proxy.value(atX: plotX, as: String.self),
                               buckets.contains(where: { $0.bucket == hit }) {
                                hoveredBucketName = hit
                            } else {
                                hoveredBucketName = nil
                            }
                        case .ended:
                            hoveredBucketName = nil
                        }
                    }
                    .onTapGesture { location in
                        guard let plotFrame = proxy.plotFrame else { return }
                        let plotX = location.x - geo[plotFrame].origin.x
                        if let hit = proxy.value(atX: plotX, as: String.self),
                           buckets.contains(where: { $0.bucket == hit }) {
                            selectedBucketName = (selectedBucketName == hit) ? nil : hit
                        } else {
                            selectedBucketName = nil
                        }
                    }
            }
        }
        .frame(width: metrics.plotWidth, height: 276)
        .padding(.top, 6)

        if metrics.needsHorizontalScroll {
            ScrollView(.horizontal, showsIndicators: false) {
                chartPlot
            }
            .curioFluidScroll(axes: .horizontal, edgeBlurLength: 28)
        } else {
            chartPlot
        }
    }

    private func categoryHorizontalBarsPlot(
        field: FieldDefinition,
        buckets: [ChartCategoryAggregatedBucketDatum],
        measureField: FieldDefinition?,
        effectiveAgg: ChartAggregationKind,
        measureAxisTitle: String,
        singularUnit: String,
        pluralUnit: String,
        docsCount: Int,
        denominator: Double,
        accent: Color,
        activeBucketKey: String?
    ) -> some View {
        let visibleBuckets = Array(buckets.prefix(14))
        let maxVal = visibleBuckets.map(\.value).max() ?? 1
        let xUpper = max(maxVal * 1.24, 1.0)
        let dynamicHeight = CGFloat(max(200, min(460, visibleBuckets.count * 38 + 28)))

        return Chart(visibleBuckets) { item in
            let barColor = item.colorHex.map { Color(hex: $0) } ?? accent
            let isSelected = (activeBucketKey == item.bucket)
            let isDimmed = (activeBucketKey != nil && !isSelected)
            let pct = Int(((item.value / (effectiveAgg == .count ? Double(max(1, docsCount)) : denominator)) * 100).rounded())

            BarMark(
                x: .value(measureAxisTitle, item.value),
                y: .value(field.name, item.bucket),
                height: .fixed(20)
            )
            .foregroundStyle(
                LinearGradient(
                    colors: [
                        barColor.opacity(isDimmed ? 0.25 : 0.78),
                        barColor.opacity(isDimmed ? 0.35 : 0.96)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .cornerRadius(6, style: .continuous)
            .annotation(position: .trailing, alignment: .leading, spacing: 8) {
                Text("\(item.formattedValue) · \(pct)%")
                    .font(.system(size: 11.5, weight: isSelected ? .bold : .medium))
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? barColor : .secondary)
            }
            .accessibilityLabel(item.bucket)
            .accessibilityValue(
                measureField != nil
                    ? "\(item.formattedValue), \(pct) percent"
                    : "\(item.count) \(item.count == 1 ? singularUnit : pluralUnit), \(pct) percent"
            )
        }
        .chartXScale(domain: 0...xUpper)
        .chartXAxis {
            AxisMarks(position: .bottom, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.75, dash: [3, 4]))
                    .foregroundStyle(Color.primary.opacity(contrast == .increased ? 0.20 : 0.08))
                AxisValueLabel {
                    if let dbl = value.as(Double.self) {
                        if let mf = measureField, effectiveAgg != .count {
                            Text(CollectionChartBuilder.formatAxisTick(dbl, for: mf))
                                .font(.system(size: 11, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        } else if abs(dbl.rounded() - dbl) < 0.01 {
                            Text("\(Int(dbl.rounded()))")
                                .font(.system(size: 11, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                if let label = value.as(String.self) {
                    let isSelected = (activeBucketKey == label)
                    AxisValueLabel {
                        Text(label)
                            .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: dynamicHeight)
        .padding(.top, 4)
    }

    private func categoryDonutPlot(
        slices: [ChartCategoryAggregatedBucketDatum],
        measureAxisTitle: String,
        totalDisplay: String,
        totalSubtitle: String,
        singularUnit: String,
        pluralUnit: String,
        denominator: Double,
        accent: Color,
        activeBucketKey: String?
    ) -> some View {
        let focusedSlice = slices.first(where: { $0.bucket == activeBucketKey })

        return HStack(alignment: .center, spacing: 28) {
            Chart(slices) { slice in
                let sliceColor = slice.colorHex.map { Color(hex: $0) } ?? accent
                let isSelected = (activeBucketKey == slice.bucket)
                let isDimmed = (activeBucketKey != nil && !isSelected)
                let pct = Int(((slice.value / denominator) * 100).rounded())

                SectorMark(
                    angle: .value(measureAxisTitle, slice.value),
                    innerRadius: .ratio(0.618),
                    outerRadius: isSelected ? .inset(2) : .inset(8),
                    angularInset: 1.5
                )
                .cornerRadius(5)
                .foregroundStyle(sliceColor.opacity(isDimmed ? 0.34 : 0.94))
                .accessibilityLabel(slice.bucket)
                .accessibilityValue("\(slice.formattedValue), \(pct) percent")
            }
            .chartAngleSelection(value: $selectedSectorAngle)
            .chartBackground { proxy in
                GeometryReader { geo in
                    if let plotFrame = proxy.plotFrame {
                        let rect = geo[plotFrame]
                        VStack(spacing: 2) {
                            Text(focusedSlice?.bucket ?? totalSubtitle)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .frame(maxWidth: rect.width * 0.52)
                            Text(focusedSlice?.formattedValue ?? totalDisplay)
                                .font(.system(size: 19, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(
                                    focusedSlice.flatMap { $0.colorHex.map { Color(hex: $0) } } ?? Color.primary
                                )
                            if let focusedSlice {
                                let pct = Int(((focusedSlice.value / denominator) * 100).rounded())
                                Text("\(pct)%")
                                    .font(.system(size: 11, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .multilineTextAlignment(.center)
                        .position(x: rect.midX, y: rect.midY)
                        .allowsHitTesting(false)
                    }
                }
            }
            .frame(width: 248, height: 248)

            // Compact Interactive Legend alongside the Donut
            VStack(alignment: .leading, spacing: 8) {
                ForEach(slices) { slice in
                    let sliceColor = slice.colorHex.map { Color(hex: $0) } ?? accent
                    let isSelected = (activeBucketKey == slice.bucket)
                    let pct = Int(((slice.value / denominator) * 100).rounded())

                    Button {
                        selectedBucketName = (selectedBucketName == slice.bucket) ? nil : slice.bucket
                        selectedSectorAngle = nil
                    } label: {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(sliceColor)
                                .frame(width: 9, height: 9)
                            Text(slice.bucket)
                                .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            Text("\(pct)%")
                                .font(.system(size: 11.5, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                            Text(slice.formattedValue)
                                .font(.system(size: 12.5, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(isSelected ? sliceColor : .primary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(isSelected ? sliceColor.opacity(colorScheme == .dark ? 0.16 : 0.09) : Color.clear)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        if hovering {
                            hoveredBucketName = slice.bucket
                        } else if hoveredBucketName == slice.bucket {
                            hoveredBucketName = nil
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }

    // MARK: 3. Timeline Stage (Month / Quarter / Year, Count / Sum / Average, Cumulative Running Total)

    private func timelineTrendStage(
        field: FieldDefinition,
        numFields: [FieldDefinition],
        docs: [DocumentRecord],
        accent: Color,
        singularUnit: String,
        pluralUnit: String,
        singularCap: String,
        pluralCap: String
    ) -> some View {
        let activeMeasureField: FieldDefinition? = {
            guard timelineAggregation != .count else { return nil }
            if let id = timelineMeasureFieldID, let match = numFields.first(where: { $0.id == id }) {
                return match
            }
            return numFields.first
        }()
        let effectiveAgg: ChartAggregationKind = (activeMeasureField == nil) ? .count : timelineAggregation

        let points = CollectionChartBuilder.buildRichTimeline(
            dateField: field,
            documents: docs,
            granularity: timelineGranularity,
            aggregation: effectiveAgg,
            measureField: activeMeasureField,
            context: store.formulaContext
        )
        let totalDatedItems = points.reduce(0) { $0 + $1.count }
        let activeKey = selectedTimelinePeriodLabel ?? hoveredTimelinePeriodLabel
        let activePoint = points.first(where: { $0.shortLabel == activeKey || $0.periodLabel == activeKey })

        let yAxisTitle: String = {
            let base: String
            if let mf = activeMeasureField {
                base = effectiveAgg == .average ? "Avg \(mf.name)" : mf.name
            } else {
                base = pluralCap
            }
            return timelineCumulative ? "Cumulative \(base)" : base
        }()

        let headline: String = {
            if let mf = activeMeasureField {
                let prefix = timelineCumulative ? "Cumulative \(mf.name)" : "\(mf.name) Over Time"
                return "\(prefix) (\(field.name))"
            }
            return timelineCumulative ? "Cumulative \(pluralCap) (\(field.name))" : "\(field.name) Timeline"
        }()

        let plottedValue: (ChartTimelineRichPointDatum) -> Double = { pt in
            timelineCumulative ? pt.cumulativeValue : pt.value
        }
        let plottedFormatted: (ChartTimelineRichPointDatum) -> String = { pt in
            timelineCumulative ? pt.formattedCumulativeValue : pt.formattedValue
        }

        let subtitle: String = {
            if let activePoint {
                let valText = plottedFormatted(activePoint)
                if activeMeasureField != nil {
                    return "\(activePoint.periodLabel) · \(valText) (\(activePoint.count) \(activePoint.count == 1 ? singularUnit : pluralUnit))"
                }
                let noun = (timelineCumulative ? Int(activePoint.cumulativeValue.rounded()) : activePoint.count) == 1 ? singularUnit : pluralUnit
                return "\(activePoint.periodLabel) · \(valText) \(noun)"
            }
            if points.isEmpty {
                return "Set dates on \(pluralUnit) to view activity over time."
            }
            let periodNoun = points.count == 1 ? timelineGranularity.singularNoun : timelineGranularity.pluralNoun
            return "\(totalDatedItems) dated \(totalDatedItems == 1 ? singularUnit : pluralUnit) across \(points.count) \(periodNoun)"
        }()

        let metrics = CollectionChartBuilder.slotMetrics(
            itemCount: points.count,
            availableCardWidth: availableCardWidth,
            minSlotWidth: 96
        )
        let maxPlotted = points.map(plottedValue).max() ?? 1
        let intTicks = CollectionChartBuilder.integerAxisTicks(maxCount: Int(ceil(maxPlotted)))
        let yUpper: Double = (effectiveAgg == .count)
            ? Double(max(1, intTicks.last ?? 1)) * 1.20
            : max(maxPlotted * 1.22, 1.0)

        let totalOrLatestDisplay: String = {
            guard let last = points.last else { return "0" }
            if timelineCumulative {
                return last.formattedCumulativeValue
            }
            if let mf = activeMeasureField {
                let sumAll = points.reduce(0.0) { $0 + $1.value }
                let aggVal = effectiveAgg == .average ? (sumAll / Double(max(1, points.count))) : sumAll
                return CollectionChartBuilder.formatNumeric(aggVal, for: mf)
            }
            return "\(totalDatedItems)"
        }()
        let peakPoint = points.max(by: { $0.value < $1.value })

        return VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(field.name.uppercased())
                        .font(.system(size: 11, weight: .semibold))
                        .tracking(0.5)
                        .foregroundStyle(.secondary)
                    Text(headline)
                        .font(.system(size: headlineSize, weight: .bold))
                    Text(subtitle)
                        .font(.system(size: labelSize, weight: activePoint != nil ? .semibold : .regular))
                        .foregroundStyle(activePoint != nil ? accent : .secondary)
                }
                Spacer()
                if !points.isEmpty {
                    HStack(spacing: 7) {
                        kpiPill(
                            title: timelineCumulative ? "Running Total" : (activeMeasureField != nil ? (effectiveAgg == .average ? "Avg" : "Total") : "Dated"),
                            value: totalOrLatestDisplay,
                            tint: accent
                        )
                        if !timelineCumulative, let peakPoint, points.count > 1 {
                            kpiPill(
                                title: "Peak (\(peakPoint.shortLabel))",
                                value: peakPoint.formattedValue,
                                tint: .secondary
                            )
                        }
                    }
                }
            }

            if points.isEmpty {
                Text("No dated \(pluralUnit) yet.")
                    .font(.system(size: 13.5))
                    .foregroundStyle(.secondary)
                    .frame(height: 220)
                    .frame(maxWidth: .infinity)
            } else {
                let interpolation: InterpolationMethod = timelineCumulative ? .monotone : .catmullRom

                let chartPlot = Chart(points) { pt in
                    let isSelected = (activePoint?.periodStart == pt.periodStart)
                    let isDimmed = (activePoint != nil && !isSelected)
                    let yVal = plottedValue(pt)
                    let yText = plottedFormatted(pt)

                    if timelineMarkStyle == .columns {
                        BarMark(
                            x: .value(timelineGranularity.displayName, pt.shortLabel),
                            y: .value(yAxisTitle, yVal),
                            width: .fixed(metrics.barWidth)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [
                                    accent.opacity(isDimmed ? 0.30 : 0.96),
                                    accent.opacity(isDimmed ? 0.18 : 0.72)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .cornerRadius(7, style: .continuous)
                        .annotation(
                            position: .top,
                            alignment: .center,
                            spacing: 7,
                            overflowResolution: .init(x: .fit(to: .plot), y: .fit(to: .plot))
                        ) {
                            if isSelected || points.count <= 6 || differentiateWithoutColor {
                                opaqueChartBadge(
                                    prefix: nil,
                                    value: yText,
                                    tint: accent,
                                    emphasized: isSelected
                                )
                            }
                        }
                        .accessibilityLabel(pt.periodLabel)
                        .accessibilityValue("\(yAxisTitle): \(yText)")
                    } else {
                        AreaMark(
                            x: .value(timelineGranularity.displayName, pt.shortLabel),
                            y: .value(yAxisTitle, yVal)
                        )
                        .interpolationMethod(interpolation)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [accent.opacity(0.24), accent.opacity(0.01)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        LineMark(
                            x: .value(timelineGranularity.displayName, pt.shortLabel),
                            y: .value(yAxisTitle, yVal)
                        )
                        .interpolationMethod(interpolation)
                        .foregroundStyle(accent)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))

                        PointMark(
                            x: .value(timelineGranularity.displayName, pt.shortLabel),
                            y: .value(yAxisTitle, yVal)
                        )
                        .foregroundStyle(accent)
                        .symbolSize(isSelected ? 88 : 48)
                        .annotation(
                            position: .top,
                            alignment: .center,
                            spacing: 7,
                            overflowResolution: .init(x: .fit(to: .plot), y: .fit(to: .plot))
                        ) {
                            if isSelected || points.count <= 6 || differentiateWithoutColor {
                                opaqueChartBadge(
                                    prefix: nil,
                                    value: yText,
                                    tint: accent,
                                    emphasized: isSelected
                                )
                            }
                        }
                        .accessibilityLabel(pt.periodLabel)
                        .accessibilityValue("\(yAxisTitle): \(yText)")
                    }
                }
                .chartYScale(domain: 0...yUpper)
                .chartYAxis {
                    if let mf = activeMeasureField, effectiveAgg != .count {
                        AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.75, dash: [3, 4]))
                                .foregroundStyle(Color.primary.opacity(contrast == .increased ? 0.20 : 0.08))
                            AxisValueLabel {
                                if let dbl = value.as(Double.self) {
                                    Text(CollectionChartBuilder.formatAxisTick(dbl, for: mf))
                                        .font(.system(size: 11, weight: .medium))
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    } else {
                        AxisMarks(position: .leading, values: intTicks) { value in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.75, dash: [3, 4]))
                                .foregroundStyle(Color.primary.opacity(contrast == .increased ? 0.20 : 0.08))
                            AxisValueLabel {
                                if let intVal = value.as(Int.self) {
                                    Text("\(intVal)")
                                        .font(.system(size: 11, weight: .medium))
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: points.map(\.shortLabel)) { value in
                        if let label = value.as(String.self) {
                            let isSelected = (activePoint?.shortLabel == label)
                            AxisValueLabel {
                                Text(label)
                                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                                    .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                                    .lineLimit(1)
                                    .padding(.top, 6)
                            }
                        }
                    }
                }
                .chartOverlay { proxy in
                    GeometryReader { geo in
                        Color.clear
                            .contentShape(Rectangle())
                            .onContinuousHover { phase in
                                switch phase {
                                case .active(let location):
                                    guard let plotFrame = proxy.plotFrame else { return }
                                    let plotX = location.x - geo[plotFrame].origin.x
                                    guard plotX >= 0, plotX <= geo[plotFrame].width else {
                                        hoveredTimelinePeriodLabel = nil
                                        return
                                    }
                                    if let hit = proxy.value(atX: plotX, as: String.self),
                                       points.contains(where: { $0.shortLabel == hit }) {
                                        hoveredTimelinePeriodLabel = hit
                                    } else {
                                        hoveredTimelinePeriodLabel = nil
                                    }
                                case .ended:
                                    hoveredTimelinePeriodLabel = nil
                                }
                            }
                            .onTapGesture { location in
                                guard let plotFrame = proxy.plotFrame else { return }
                                let plotX = location.x - geo[plotFrame].origin.x
                                if let hit = proxy.value(atX: plotX, as: String.self),
                                   points.contains(where: { $0.shortLabel == hit }) {
                                    selectedTimelinePeriodLabel = (selectedTimelinePeriodLabel == hit) ? nil : hit
                                } else {
                                    selectedTimelinePeriodLabel = nil
                                }
                            }
                    }
                }
                .frame(width: metrics.plotWidth, height: 276)
                .padding(.top, 6)

                Group {
                    if metrics.needsHorizontalScroll {
                        ScrollView(.horizontal, showsIndicators: false) {
                            chartPlot
                        }
                        .curioFluidScroll(axes: .horizontal, edgeBlurLength: 28)
                    } else {
                        chartPlot
                    }
                }
                .accessibilityChartDescriptor(
                    CurioChartAudioDescriptor(
                        title: headline,
                        summary: subtitle,
                        xTitle: timelineGranularity.displayName,
                        yTitle: yAxisTitle,
                        isContinuous: timelineMarkStyle == .areaLine,
                        points: points.map { ($0.periodLabel, plottedValue($0)) }
                    )
                )
                .accessibilityElement(children: .contain)
                .accessibilityLabel("\(headline). \(subtitle)")
            }
        }
        .padding(22)
        .curioGroupedCard(cornerRadius: 16)
    }

    // MARK: - Solid Semantic Badges & KPI Chips (Zero CABackdropLayer / Glass Artifacts Inside Swift Charts)

    private func opaqueChartBadge(
        prefix: String?,
        value: String,
        tint: Color?,
        emphasized: Bool
    ) -> some View {
        let surfaceFill: Color = colorScheme == .dark
            ? Color(red: 0.205, green: 0.214, blue: 0.252)
            : Color(red: 0.985, green: 0.987, blue: 0.994)
        let borderStroke: Color = {
            if emphasized, let tint {
                return tint.opacity(colorScheme == .dark ? 0.55 : 0.35)
            }
            return colorScheme == .dark
                ? Color.white.opacity(0.16)
                : Color.black.opacity(0.11)
        }()

        return HStack(spacing: 4) {
            if let prefix {
                Text(prefix)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.system(size: emphasized ? 11.5 : 11, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(emphasized ? (tint ?? Color.primary) : Color.primary.opacity(0.82))
        }
        .padding(.horizontal, emphasized ? 9 : 8)
        .padding(.vertical, emphasized ? 4 : 3)
        .background(
            Capsule()
                .fill(surfaceFill)
        )
        .overlay(
            Capsule()
                .strokeBorder(borderStroke, lineWidth: emphasized ? 1.0 : 0.75)
        )
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.28 : 0.08),
            radius: emphasized ? 4 : 2.5,
            x: 0,
            y: 1
        )
    }

    private func kpiPill(title: String, value: String, tint: Color) -> some View {
        let isNeutral = (tint == .secondary)
        let bgFill: Color = isNeutral
            ? Color.primary.opacity(colorScheme == .dark ? 0.07 : 0.045)
            : tint.opacity(colorScheme == .dark ? 0.16 : 0.10)
        let borderStroke: Color = isNeutral
            ? Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08)
            : tint.opacity(colorScheme == .dark ? 0.28 : 0.18)

        return HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 12.5, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(isNeutral ? Color.primary : tint)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(Capsule().fill(bgFill))
        .overlay(Capsule().strokeBorder(borderStroke, lineWidth: 0.75))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title): \(value)")
    }
}
