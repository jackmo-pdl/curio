import Charts
import CurioCore
import SwiftUI

// MARK: - Chart Perspective & Aggregated Data Models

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
        case .categoryBreakdown: return "chart.bar.doc.horizontal"
        case .timelineTrend: return "chart.xyaxis.line"
        }
    }
}

public struct ChartMetricBarDatum: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let label: String
    public let value: Double
    public let formattedValue: String
}

public struct ChartCategoryBucketDatum: Identifiable, Equatable, Sendable {
    public var id: String { bucket }
    public let bucket: String
    public let count: Int
    public let colorHex: String?
}

public struct ChartTimelinePointDatum: Identifiable, Equatable, Sendable {
    public var id: Date { monthStart }
    public let monthStart: Date
    public let count: Int
}

// MARK: - Pure Chart Data Builder (Testable & Deterministic)

public enum CollectionChartBuilder {
    public static func numericFields(in fields: [FieldDefinition]) -> [FieldDefinition] {
        fields.filter { field in
            switch field.kind {
            case .integer, .decimal, .currency, .timeInterval, .formula, .summary, .rating:
                return true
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

    public static func buildMetricSeries(
        field: FieldDefinition,
        allFields: [FieldDefinition],
        documents: [DocumentRecord],
        context: FormulaEvaluationContext,
        limit: Int = 12
    ) -> (bars: [ChartMetricBarDatum], total: Double, average: Double) {
        var rawItems: [ChartMetricBarDatum] = []
        for doc in documents {
            let evaluated = FormulaAndSummaryEngine.evaluateField(field, for: doc, in: context)
            guard let num = evaluated.numericValue, num.isFinite else { continue }
            let formatted = formatNumeric(num, for: field)
            rawItems.append(
                ChartMetricBarDatum(
                    id: doc.id,
                    label: doc.primaryTitle(fields: allFields),
                    value: num,
                    formattedValue: formatted
                )
            )
        }
        guard !rawItems.isEmpty else { return ([], 0, 0) }
        let total = rawItems.reduce(0.0) { $0 + $1.value }
        let average = total / Double(rawItems.count)
        let sortedTop = rawItems
            .sorted { lhs, rhs in
                if lhs.value != rhs.value { return lhs.value > rhs.value }
                return lhs.label.localizedStandardCompare(rhs.label) == .orderedAscending
            }
            .prefix(limit)
        return (Array(sortedTop), total, average)
    }

    public static func buildCategoryBuckets(
        field: FieldDefinition,
        options: [PicklistOption],
        documents: [DocumentRecord]
    ) -> [ChartCategoryBucketDatum] {
        var counts: [String: Int] = [:]
        var optionColors: [String: String] = [:]
        for opt in options {
            optionColors[opt.name] = opt.colorHex
        }

        for doc in documents {
            let val = doc.values[field.id] ?? .empty
            switch field.kind {
            case .select:
                let name = val.stringValue.isEmpty ? "Unassigned" : val.stringValue
                counts[name, default: 0] += 1
            case .multiSelect:
                if case .multiSelect(let tags) = val, !tags.isEmpty {
                    for tag in tags {
                        counts[tag, default: 0] += 1
                    }
                } else {
                    counts["Unassigned", default: 0] += 1
                }
            case .checkbox:
                let checked: Bool = {
                    if case .boolean(let b) = val { return b }
                    return false
                }()
                counts[checked ? "Yes" : "No", default: 0] += 1
            case .rating:
                let stars = Int((val.numericValue ?? 0).rounded())
                let bucket = stars > 0 ? "\(stars) ★" : "Unrated"
                counts[bucket, default: 0] += 1
            default:
                break
            }
        }

        return counts
            .map { key, count in
                ChartCategoryBucketDatum(bucket: key, count: count, colorHex: optionColors[key])
            }
            .sorted { lhs, rhs in
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs.bucket.localizedStandardCompare(rhs.bucket) == .orderedAscending
            }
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
}

// MARK: - Explorer Charts View (Apple HIG: Charting Data)

public struct CollectionChartsView: View {
    @Bindable var store: WorkspaceStore
    @State private var selectedPerspective: CollectionChartPerspective = .metricComparison
    @State private var selectedMetricFieldID: UUID?
    @State private var selectedCategoryFieldID: UUID?
    @State private var selectedDateFieldID: UUID?

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        let col = store.activeCollection
        let fields = store.activeFields.filter { $0.kind != .secret && !$0.configuration.isHiddenInDetail }
        let docs = store.visibleDocuments
        let accent = col.map { Color(hex: $0.accentHex) } ?? Color.accentColor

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
                // HIG: "Not every collection of data needs to be displayed in a chart."
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "chart.bar.xaxis")
                        .font(.system(size: 30, weight: .regular))
                        .foregroundStyle(.secondary)
                    Text(docs.isEmpty ? "No documents to chart" : "No quantitative or categorical fields")
                        .font(.system(size: 15, weight: .semibold))
                    Text(
                        docs.isEmpty
                            ? "Add documents to visualize trends, totals, and category distributions."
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
                    VStack(alignment: .leading, spacing: 18) {
                        // Progressive-disclosure controls bar
                        HStack(spacing: 12) {
                            if availablePerspectives.count > 1 {
                                Picker("Chart Type", selection: $selectedPerspective) {
                                    ForEach(availablePerspectives) { p in
                                        Label(p.displayName, systemImage: p.symbolName).tag(p)
                                    }
                                }
                                .pickerStyle(.segmented)
                                .labelsHidden()
                                .frame(maxWidth: 300)
                            }

                            Spacer()

                            fieldPicker(
                                for: effectivePerspective,
                                numFields: numFields,
                                catFields: catFields,
                                dtFields: dtFields
                            )
                        }

                        // Chart Card with Descriptive Headline + Accessible Marks
                        switch effectivePerspective {
                        case .metricComparison:
                            if let metricField = resolvedField(selectedID: selectedMetricFieldID, candidates: numFields) {
                                metricBarChartCard(field: metricField, allFields: fields, docs: docs, accent: accent)
                            }
                        case .categoryBreakdown:
                            if let catField = resolvedField(selectedID: selectedCategoryFieldID, candidates: catFields) {
                                categoryBarChartCard(field: catField, docs: docs, accent: accent)
                            }
                        case .timelineTrend:
                            if let dateField = resolvedField(selectedID: selectedDateFieldID, candidates: dtFields) {
                                timelineLineChartCard(field: dateField, docs: docs, accent: accent)
                            }
                        }
                    }
                    .padding(22)
                }
                .curioFluidScroll()
                .onAppear {
                    if !availablePerspectives.contains(selectedPerspective), let first = availablePerspectives.first {
                        selectedPerspective = first
                    }
                }
            }
        }
    }

    private func resolvedField(selectedID: UUID?, candidates: [FieldDefinition]) -> FieldDefinition? {
        if let selectedID, let match = candidates.first(where: { $0.id == selectedID }) {
            return match
        }
        // Prefer collection's first summary field if available for visual continuity with Column 2 Summary!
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
                "Field",
                selection: Binding(
                    get: { resolvedField(selectedID: selectedMetricFieldID, candidates: numFields)?.id ?? numFields[0].id },
                    set: { selectedMetricFieldID = $0 }
                )
            ) {
                ForEach(numFields) { f in
                    Text(f.name).tag(f.id)
                }
            }
            .fixedSize()
        case .categoryBreakdown where catFields.count > 1:
            Picker(
                "Field",
                selection: Binding(
                    get: { resolvedField(selectedID: selectedCategoryFieldID, candidates: catFields)?.id ?? catFields[0].id },
                    set: { selectedCategoryFieldID = $0 }
                )
            ) {
                ForEach(catFields) { f in
                    Text(f.name).tag(f.id)
                }
            }
            .fixedSize()
        case .timelineTrend where dtFields.count > 1:
            Picker(
                "Date Field",
                selection: Binding(
                    get: { resolvedField(selectedID: selectedDateFieldID, candidates: dtFields)?.id ?? dtFields[0].id },
                    set: { selectedDateFieldID = $0 }
                )
            ) {
                ForEach(dtFields) { f in
                    Text(f.name).tag(f.id)
                }
            }
            .fixedSize()
        default:
            EmptyView()
        }
    }

    // MARK: 1. Quantitative Comparison Bar Chart + Average RuleMark

    private func metricBarChartCard(
        field: FieldDefinition,
        allFields: [FieldDefinition],
        docs: [DocumentRecord],
        accent: Color
    ) -> some View {
        let series = CollectionChartBuilder.buildMetricSeries(
            field: field,
            allFields: allFields,
            documents: docs,
            context: store.formulaContext
        )
        let totalStr = CollectionChartBuilder.formatNumeric(series.total, for: field)
        let avgStr = CollectionChartBuilder.formatNumeric(series.average, for: field)
        let topDoc = series.bars.first

        let headline = series.bars.isEmpty
            ? "No numeric values recorded for \(field.name)"
            : "\(field.name) totals \(totalStr)"
        let subtitle: String = {
            guard let topDoc else { return "Enter values in \(field.name) to compare documents." }
            if series.bars.count == 1 {
                return "\(topDoc.label): \(topDoc.formattedValue)"
            }
            return "Average \(avgStr) across \(series.bars.count) documents • Highest: \(topDoc.label) (\(topDoc.formattedValue))"
        }()

        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(headline)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(.secondary)
            }

            if series.bars.isEmpty {
                Text("No numeric data available yet.")
                    .font(.system(size: 13))
                    .foregroundStyle(.tertiary)
                    .frame(height: 220)
                    .frame(maxWidth: .infinity)
            } else {
                Chart {
                    ForEach(series.bars) { item in
                        BarMark(
                            x: .value(field.name, item.value),
                            y: .value("Document", item.label)
                        )
                        .foregroundStyle(accent.gradient)
                        .cornerRadius(5)
                        .annotation(position: .trailing, alignment: .leading, spacing: 6) {
                            Text(item.formattedValue)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityLabel(item.label)
                        .accessibilityValue("\(field.name): \(item.formattedValue)")
                    }

                    if series.bars.count > 1 {
                        RuleMark(x: .value("Average", series.average))
                            .foregroundStyle(.secondary.opacity(0.65))
                            .lineStyle(StrokeStyle(lineWidth: 1.25, dash: [4, 4]))
                            .annotation(position: .top, alignment: .leading, spacing: 4) {
                                Text("Avg \(avgStr)")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                            .accessibilityLabel("Collection average")
                            .accessibilityValue(avgStr)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { _ in
                        AxisValueLabel()
                            .font(.system(size: 12, weight: .medium))
                    }
                }
                .chartXAxis {
                    AxisMarks { _ in
                        AxisGridLine()
                        AxisValueLabel()
                    }
                }
                .frame(height: max(220, CGFloat(series.bars.count) * 38))
                .padding(.top, 6)
                .padding(.trailing, 42)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Bar chart comparing \(field.name). \(headline). \(subtitle)")
            }
        }
        .padding(20)
        .curioGroupedCard(cornerRadius: CurioConcentricMetrics.cardRadius)
    }

    // MARK: 2. Categorical Distribution Bar Chart

    private func categoryBarChartCard(
        field: FieldDefinition,
        docs: [DocumentRecord],
        accent: Color
    ) -> some View {
        let options = store.resolvedOptions(for: field)
        let buckets = CollectionChartBuilder.buildCategoryBuckets(
            field: field,
            options: options,
            documents: docs
        )
        let topBucket = buckets.first
        let headline = "Documents by \(field.name)"
        let subtitle: String = {
            guard let topBucket else { return "No categories recorded yet." }
            return "Most common: \(topBucket.bucket) (\(topBucket.count) of \(docs.count) documents)"
        }()

        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(headline)
                    .font(.system(size: 17, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }

            Chart(buckets) { item in
                BarMark(
                    x: .value("Category", item.bucket),
                    y: .value("Documents", item.count)
                )
                .foregroundStyle(item.colorHex.map { Color(hex: $0).gradient } ?? accent.gradient)
                .cornerRadius(6)
                .annotation(position: .top, spacing: 4) {
                    Text("\(item.count)")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel(item.bucket)
                .accessibilityValue("\(item.count) documents")
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 5))
            }
            .frame(height: 260)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(headline). \(subtitle)")
        }
        .padding(20)
        .curioGroupedCard(cornerRadius: CurioConcentricMetrics.cardRadius)
    }

    // MARK: 3. Timeline Line Chart

    private func timelineLineChartCard(
        field: FieldDefinition,
        docs: [DocumentRecord],
        accent: Color
    ) -> some View {
        let points = CollectionChartBuilder.buildMonthlyTimeline(field: field, documents: docs)
        let totalRecorded = points.reduce(0) { $0 + $1.count }
        let headline = "\(field.name) Timeline"
        let subtitle = points.isEmpty
            ? "Set dates on documents to view activity over time."
            : "\(totalRecorded) dated documents across \(points.count) month\(points.count == 1 ? "" : "s")"

        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(headline)
                    .font(.system(size: 17, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }

            if points.isEmpty {
                Text("No dated documents yet.")
                    .font(.system(size: 13))
                    .foregroundStyle(.tertiary)
                    .frame(height: 220)
                    .frame(maxWidth: .infinity)
            } else {
                Chart(points) { pt in
                    AreaMark(
                        x: .value("Month", pt.monthStart, unit: .month),
                        y: .value("Documents", pt.count)
                    )
                    .foregroundStyle(accent.opacity(0.14).gradient)

                    LineMark(
                        x: .value("Month", pt.monthStart, unit: .month),
                        y: .value("Documents", pt.count)
                    )
                    .foregroundStyle(accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.25))

                    PointMark(
                        x: .value("Month", pt.monthStart, unit: .month),
                        y: .value("Documents", pt.count)
                    )
                    .foregroundStyle(accent)
                    .accessibilityLabel(pt.monthStart.formatted(.dateTime.year().month(.wide)))
                    .accessibilityValue("\(pt.count) documents")
                }
                .frame(height: 260)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("\(headline). \(subtitle)")
            }
        }
        .padding(20)
        .curioGroupedCard(cornerRadius: CurioConcentricMetrics.cardRadius)
    }
}
