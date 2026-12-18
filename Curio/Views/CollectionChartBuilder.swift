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
    /// Safe Metal texture width ceiling (`8,000pt` = `16,000px` at 2x Retina, safely under Metal's `16,384px` texture limit).
    public static let maxSafePlotWidth: CGFloat = 8_000
    /// Maximum individual bars rendered before aggregating remaining items into `"Other"`.
    public static let maxIndividualBarsBeforeOther: Int = 50
    /// Deterministic synthetic ID for the aggregated `"Other"` bar in Top-50 + `"Other"` series.
    public static let otherTailSyntheticID = UUID(uuidString: "00000000-0000-0000-0000-00000000FFFE")!

    private static let fallbackCategoryPalette: [String] = [
        "#007AFF", "#34C759", "#FF9500", "#AF52DE", "#FF2D55",
        "#00C7BE", "#5856D6", "#FFCC00", "#FF3B30", "#32ADE6"
    ]

    public static func numericFields(in fields: [FieldDefinition]) -> [FieldDefinition] {
        fields.filter { field in
            ChartFieldIntelligence.schemaMeasureCapability(for: field) != .none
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
        let profile = ChartFieldIntelligence.analyzeCollection(
            collection: nil,
            fields: fields,
            documents: documents,
            context: nil
        )
        return profile.hasAnyChartableData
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
        let plotWidth = min(maxSafePlotWidth, max(innerViewportWidth, naturalWidth))
        let slotWidth = plotWidth / CGFloat(safeCount)
        let labelWidth = min(136, max(24, slotWidth - 24))
        let barWidth = min(44, max(8, min(max(8, slotWidth - 8), max(24, slotWidth * 0.34))))
        let needsHorizontalScroll = plotWidth > innerViewportWidth + 4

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
        let shouldGroupTail = limit > maxIndividualBarsBeforeOther && orderedItems.count > maxIndividualBarsBeforeOther
        let effectiveCap = shouldGroupTail ? maxIndividualBarsBeforeOther : max(1, limit)
        let sliced = orderedItems.prefix(effectiveCap)
        let tailItems = shouldGroupTail ? orderedItems.dropFirst(effectiveCap) : ArraySlice<RawEntry>()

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
        var bars: [ChartMetricBarDatum] = sliced.map { item in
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

        if !tailItems.isEmpty {
            let otherSum = tailItems.reduce(0.0) { $0 + $1.value }
            let otherLabel = seenCounts["Other"] == nil ? "Other" : "Other (\(tailItems.count))"
            bars.append(
                ChartMetricBarDatum(
                    id: otherTailSyntheticID,
                    label: otherLabel,
                    value: otherSum,
                    formattedValue: formatNumeric(otherSum, for: field),
                    categoryLabel: "\(tailItems.count) more",
                    categoryColorHex: "#8E8E93"
                )
            )
            if colorByField != nil, assignedColors["Other"] == nil {
                assignedColors["Other"] = "#8E8E93"
                legendOrder.append("Other")
            }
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
                let totalSum = sums.values.reduce(0.0, +)
                let totalN = numericCounts.values.reduce(0, +)
                guard totalN > 0 else { return 0 }
                return totalSum / Double(totalN)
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
                let weightedSum = tail.reduce(0.0) { $0 + ($1.value * Double(max(1, $1.count))) }
                return weightedSum / Double(max(1, otherCount))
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

    /// Maps a selected cumulative angle value from `.chartAngleSelection` or polar ring hit-testing back to its exact donut slice.
    public static func sliceForAngle(
        _ angleValue: Double?,
        in slices: [ChartCategoryAggregatedBucketDatum]
    ) -> ChartCategoryAggregatedBucketDatum? {
        guard let angleValue, angleValue >= 0 else { return nil }
        var runningTotal = 0.0
        for slice in slices {
            let weight = max(0.0001, slice.value)
            let nextTotal = runningTotal + weight
            if angleValue >= runningTotal && angleValue <= nextTotal {
                return slice
            }
            runningTotal = nextTotal
        }
        return nil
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
        var runningWeightedSum = 0.0
        var runningNumericCount = 0
        var points: [ChartTimelineRichPointDatum] = []

        for date in sortedDates {
            let c = counts[date] ?? 0
            let periodValue: Double
            switch effectiveAgg {
            case .count:
                periodValue = Double(c)
                runningTotal += periodValue
            case .sum:
                guard (numericCounts[date] ?? 0) > 0 else { continue }
                periodValue = sums[date] ?? 0
                runningTotal += periodValue
            case .average:
                let nc = numericCounts[date] ?? 0
                guard nc > 0 else { continue }
                let periodSum = sums[date] ?? 0
                periodValue = periodSum / Double(nc)
                runningWeightedSum += periodSum
                runningNumericCount += nc
                runningTotal = runningWeightedSum / Double(runningNumericCount)
            }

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
                return "\(FieldValue.clampedInt(runningTotal.rounded()))"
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
        guard value.isFinite else { return "—" }
        if value.truncatingRemainder(dividingBy: 1) == 0, abs(value) < 1e15 {
            return NumberFormatter.localizedString(from: NSNumber(value: FieldValue.clampedInt64(value)), number: .decimal)
        }
        return String(format: "%.2f", value)
    }

    /// Formats Y-axis gridline labels with explicit units (e.g. `$0`, `$100` for currency) without trailing `.00` clutter.
    public static func formatAxisTick(_ value: Double, for field: FieldDefinition) -> String {
        guard value.isFinite else { return "0" }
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

        if abs(value.rounded() - value) < 0.005, abs(value) < 1e15 {
            return NumberFormatter.localizedString(from: NSNumber(value: FieldValue.clampedInt64(value.rounded())), number: .decimal)
        }
        return String(format: "%.1f", value)
    }

    private static func primaryBucketName(for field: FieldDefinition, on doc: DocumentRecord) -> String {
        bucketNames(for: field, on: doc).first ?? "Unassigned"
    }

    private static func bucketNames(for field: FieldDefinition, on doc: DocumentRecord) -> [String] {
        ChartFieldIntelligence.categoryBucketNames(for: field, on: doc)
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

    // MARK: - Exact Mark-Geometry Hit Testing (Zero Padding / Sky / Center-Hole False Positives)

    /// Returns the bar ID strictly when `plotLocation` lies within the rendered bar width (`centerX ± barWidth/2`)
    /// and vertical span (`topY ... bottomY`) of a non-zero rendered bar.
    public static func hitTestBar(
        plotLocation: CGPoint,
        plotSize: CGSize,
        barWidth: CGFloat,
        bars: [(id: String, centerX: CGFloat, topY: CGFloat, bottomY: CGFloat)]
    ) -> String? {
        guard plotLocation.x >= 0, plotLocation.x <= plotSize.width,
              plotLocation.y >= 0, plotLocation.y <= plotSize.height else {
            return nil
        }
        let halfWidth = barWidth * 0.5
        for bar in bars {
            guard abs(plotLocation.x - bar.centerX) <= halfWidth else { continue }
            let lowY = min(bar.topY, bar.bottomY)
            let highY = max(bar.topY, bar.bottomY)
            guard highY - lowY >= 0.5 else { continue }
            if plotLocation.y >= lowY && plotLocation.y <= highY {
                return bar.id
            }
        }
        return nil
    }

    /// Returns the donut bucket strictly when `locationInOverlay` lies on the painted ring (`innerRadius ... outerRadius`).
    public static func hitTestDonutSlice(
        locationInOverlay: CGPoint,
        plotRect: CGRect,
        innerRadiusRatio: CGFloat = 0.62,
        slices: [ChartCategoryAggregatedBucketDatum]
    ) -> String? {
        guard !slices.isEmpty, plotRect.width > 0, plotRect.height > 0 else { return nil }
        let center = CGPoint(x: plotRect.midX, y: plotRect.midY)
        let outerRadius = min(plotRect.width, plotRect.height) * 0.5
        let innerRadius = outerRadius * innerRadiusRatio
        let dx = locationInOverlay.x - center.x
        let dy = locationInOverlay.y - center.y
        let distance = hypot(dx, dy)
        guard distance >= innerRadius, distance <= outerRadius else {
            return nil
        }
        var angleRadians = atan2(dx, -dy)
        if angleRadians < 0 {
            angleRadians += 2 * .pi
        }
        let total = slices.reduce(0.0) { $0 + max(0.0001, $1.value) }
        guard total > 0 else { return nil }
        let valueAngle = (angleRadians / (2 * .pi)) * total
        return sliceForAngle(valueAngle, in: slices)?.bucket
    }

    /// Returns the closest trend point ID strictly within `hitRadius` points of its rendered marker.
    public static func hitTestTrendPoint(
        plotLocation: CGPoint,
        plotSize: CGSize,
        hitRadius: CGFloat = 13,
        points: [(id: String, x: CGFloat, y: CGFloat)]
    ) -> String? {
        guard plotLocation.x >= -hitRadius, plotLocation.x <= plotSize.width + hitRadius,
              plotLocation.y >= -hitRadius, plotLocation.y <= plotSize.height + hitRadius else {
            return nil
        }
        var bestID: String?
        var bestDist = hitRadius
        for pt in points {
            let d = hypot(plotLocation.x - pt.x, plotLocation.y - pt.y)
            if d <= bestDist {
                bestDist = d
                bestID = pt.id
            }
        }
        return bestID
    }
}

// MARK: - VoiceOver Audio Graph Descriptor (`AXChartDescriptorRepresentable`)

struct CurioChartAudioDescriptor: AXChartDescriptorRepresentable, Sendable {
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
            (val.isFinite && val.truncatingRemainder(dividingBy: 1) == 0 && abs(val) < 1e15)
                ? "\(FieldValue.clampedInt64(val))"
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

