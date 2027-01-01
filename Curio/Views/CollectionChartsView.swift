import Accessibility
import Charts
import CurioCore
import SwiftUI

// MARK: - Simplified Apple-Style Sentence-Bar Charts View (macOS)

private enum SimpleChartVisualStyle: String, CaseIterable, Identifiable, Sendable {
    case bar
    case donut
    case trend

    var id: String { rawValue }

    var title: String {
        switch self {
        case .bar: return "Bar"
        case .donut: return "Donut"
        case .trend: return "Trend"
        }
    }

    var symbolName: String {
        switch self {
        case .bar: return "chart.bar.xaxis"
        case .donut: return "chart.pie"
        case .trend: return "chart.xyaxis.line"
        }
    }
}

private enum SimpleChartGroupingTarget: Equatable, Hashable {
    case field(UUID)
    case eachItem
}

private struct UnifiedChartPoint: Identifiable, Equatable {
    let id: String
    let label: String
    let shortLabel: String
    let value: Double
    let formattedValue: String
    let count: Int
    let colorHex: String?
    let representativeDocID: UUID?
    let periodDate: Date?
}

public struct CollectionChartsView: View {
    private final class DatasetMemoBox {
        var profileKey: String = ""
        var profile: ChartCollectionIntelligenceProfile?
        var key: String = ""
        var dataset: UnifiedChartDataset?
    }

    @Bindable var store: WorkspaceStore
    var showsInlineDashboardChrome: Bool

    @State private var initializedCollectionID: UUID?
    @State private var visualStyle: SimpleChartVisualStyle = .bar
    @State private var aggregation: ChartAggregationKind = .count
    @State private var measureFieldID: UUID?
    @State private var groupingTarget: SimpleChartGroupingTarget?
    @State private var hoveredPointID: String?
    @State private var selectedPointID: String?
    @State private var showAllBreakdownRows: Bool = false
    @State private var availableCardWidth: CGFloat = 880
    @State private var datasetMemo = DatasetMemoBox()
    @State private var aiRefinedProfile: ChartCollectionIntelligenceProfile?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(store: WorkspaceStore, showsInlineDashboardChrome: Bool = false) {
        self.store = store
        self.showsInlineDashboardChrome = showsInlineDashboardChrome
    }

    public var body: some View {
        let col = store.activeCollection
        let fields = store.activeFields.filter { $0.kind != .secret && !$0.configuration.isHiddenInDetail }
        let docs = store.visibleDocuments
        let accentHex = "#007AFF"
        let accent = Color(hex: accentHex)
        let accessibleAccent = Color.curioAccessibleForeground(hex: accentHex, colorScheme: colorScheme)

        let singularUnit = col?.resolvedItemSingular ?? "item"
        let pluralUnit = col?.resolvedItemPlural ?? "items"
        let singularCap = col?.resolvedItemSingularCapitalized ?? "Item"
        let pluralCap = col?.resolvedItemPluralCapitalized ?? "Items"

        let profileKey = "\(col?.id.uuidString ?? ""):\(store.coreStore.dataRevision):\(docs.count):\(docs.first?.id.uuidString ?? ""):\(docs.last?.id.uuidString ?? ""):\(fields.count)"
        let baseProfile: ChartCollectionIntelligenceProfile = {
            if datasetMemo.profileKey == profileKey, let cached = datasetMemo.profile {
                return cached
            }
            let analyzed = ChartFieldIntelligence.analyzeCollection(
                collection: col,
                fields: fields,
                documents: docs,
                context: store.formulaContext
            )
            datasetMemo.profileKey = profileKey
            datasetMemo.profile = analyzed
            return analyzed
        }()
        let activeProfile = (aiRefinedProfile != nil && initializedCollectionID == col?.id)
            ? (aiRefinedProfile ?? baseProfile)
            : baseProfile
        let summableFields = activeProfile.summableFields
        let averagableFields = activeProfile.averagableFields
        let numFields = activeProfile.itemComparableFields
        let catFields = activeProfile.categoryFields
        let dtFields = activeProfile.dateFields
        let hasChartableFields = activeProfile.hasAnyChartableData

        return Group {
            if docs.isEmpty || !hasChartableFields {
                emptyChartsPlaceholder(
                    isEmptyDocs: docs.isEmpty,
                    pluralUnit: pluralUnit
                )
            } else {
                let resolved = resolveActiveConfiguration(
                    collection: col,
                    summableFields: summableFields,
                    averagableFields: averagableFields,
                    numFields: numFields,
                    catFields: catFields,
                    dtFields: dtFields
                )
                let datasetKey = "\(col?.id.uuidString ?? ""):\(store.coreStore.dataRevision):\(docs.count):\(docs.first?.id.uuidString ?? ""):\(docs.last?.id.uuidString ?? ""):\(resolved.style.rawValue):\(resolved.aggregation.rawValue):\(resolved.measureField?.id.uuidString ?? ""):\(resolved.groupField?.id.uuidString ?? "each")"
                let dataset: UnifiedChartDataset = {
                    if datasetMemo.key == datasetKey, let cached = datasetMemo.dataset {
                        return cached
                    }
                    let built = buildUnifiedDataset(
                        resolved: resolved,
                        allFields: fields,
                        docs: docs,
                        accentHex: accentHex,
                        pluralUnit: pluralUnit
                    )
                    datasetMemo.key = datasetKey
                    datasetMemo.dataset = built
                    return built
                }()

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if showsInlineDashboardChrome, let col {
                            CollectionSubcollectionsBentoStrip(store: store, collection: col)

                            if store.hasActiveCollectionQuickFilter {
                                activeFilterBanner(accessibleAccent: accessibleAccent)
                            }
                        }

                        overviewKPIGridSection(
                            collection: col,
                            fields: fields,
                            docsCount: docs.count,
                            pluralCap: pluralCap,
                            dataset: dataset,
                            resolved: resolved
                        )

                        structuredChartCard(
                            dataset: dataset,
                            resolved: resolved,
                            summableFields: summableFields,
                            averagableFields: averagableFields,
                            numFields: numFields,
                            catFields: catFields,
                            dtFields: dtFields,
                            suggestions: activeProfile.suggestions,
                            docsCount: docs.count,
                            singularUnit: singularUnit,
                            pluralUnit: pluralUnit,
                            singularCap: singularCap,
                            pluralCap: pluralCap,
                            accent: accent,
                            accessibleAccent: accessibleAccent
                        )

                        if !dataset.allPoints.isEmpty {
                            breakdownCardSection(
                                dataset: dataset,
                                resolved: resolved,
                                accent: accent,
                                accessibleAccent: accessibleAccent
                            )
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
                    .padding(.top, 14)
                    .padding(.bottom, 26)
                }
                .curioFluidScroll(edgeBlurLength: 28)
                .onAppear {
                    applySmartDefaultsIfNeeded(
                        collection: col,
                        summableFields: summableFields,
                        averagableFields: averagableFields,
                        catFields: catFields,
                        dtFields: dtFields
                    )
                }
                .onChange(of: col?.id) { _, _ in
                    aiRefinedProfile = nil
                    applySmartDefaultsIfNeeded(
                        collection: store.activeCollection,
                        summableFields: baseProfile.summableFields,
                        averagableFields: baseProfile.averagableFields,
                        catFields: baseProfile.categoryFields,
                        dtFields: baseProfile.dateFields,
                        force: true
                    )
                }
                .task(id: "\(col?.id.uuidString ?? ""):\(fields.count):\(docs.count)") {
                    let refined = await CurioSmartChartAIAdvisor.shared.refinedProfile(
                        baseProfile: baseProfile,
                        collection: col,
                        fields: fields,
                        documentCount: docs.count
                    )
                    if !Task.isCancelled {
                        aiRefinedProfile = refined
                    }
                }
            }
        }
    }

    // MARK: - Smart Defaults & Configuration Resolution

    private struct ResolvedChartConfiguration {
        let style: SimpleChartVisualStyle
        let aggregation: ChartAggregationKind
        let measureField: FieldDefinition?
        let grouping: SimpleChartGroupingTarget
        let groupField: FieldDefinition?
        let availableStyles: [SimpleChartVisualStyle]
    }

    private func preferredDefaultMeasure(
        collection: CollectionSchema?,
        summableFields: [FieldDefinition],
        averagableFields: [FieldDefinition],
        hasGroupFields: Bool
    ) -> (ChartAggregationKind, UUID?) {
        if let summaryFieldID = collection?.summaryEntries.compactMap(\.fieldID).first {
            if let sumMatch = summableFields.first(where: { $0.id == summaryFieldID }) {
                return (.sum, sumMatch.id)
            }
            if let avgMatch = averagableFields.first(where: { $0.id == summaryFieldID }) {
                return (.average, avgMatch.id)
            }
        }
        if let currencyField = summableFields.first(where: { $0.kind == .currency }) {
            return (.sum, currencyField.id)
        }
        if !hasGroupFields {
            if let firstSum = summableFields.first {
                return (.sum, firstSum.id)
            }
            if let firstAvg = averagableFields.first {
                return (.average, firstAvg.id)
            }
        }
        return (.count, nil)
    }

    private func applySmartDefaultsIfNeeded(
        collection: CollectionSchema?,
        summableFields: [FieldDefinition],
        averagableFields: [FieldDefinition],
        catFields: [FieldDefinition],
        dtFields: [FieldDefinition],
        force: Bool = false
    ) {
        let colID = collection?.id
        guard force || initializedCollectionID != colID else { return }
        initializedCollectionID = colID
        hoveredPointID = nil
        selectedPointID = nil
        showAllBreakdownRows = false

        let hasGroups = !catFields.isEmpty || !dtFields.isEmpty
        let (defAgg, defMeasureID) = preferredDefaultMeasure(
            collection: collection,
            summableFields: summableFields,
            averagableFields: averagableFields,
            hasGroupFields: hasGroups
        )
        aggregation = defAgg
        measureFieldID = defMeasureID

        if let firstCat = catFields.first(where: { $0.id != defMeasureID }) ?? catFields.first {
            groupingTarget = .field(firstCat.id)
            visualStyle = .bar
        } else if let firstDate = dtFields.first {
            groupingTarget = .field(firstDate.id)
            visualStyle = .trend
        } else {
            groupingTarget = .eachItem
            visualStyle = .bar
        }
    }

    private func resolveActiveConfiguration(
        collection: CollectionSchema?,
        summableFields: [FieldDefinition],
        averagableFields: [FieldDefinition],
        numFields: [FieldDefinition],
        catFields: [FieldDefinition],
        dtFields: [FieldDefinition]
    ) -> ResolvedChartConfiguration {
        let allGroupFields = catFields + dtFields

        let resolvedGrouping: SimpleChartGroupingTarget = {
            if let current = groupingTarget {
                switch current {
                case .field(let id):
                    if allGroupFields.contains(where: { $0.id == id }) {
                        return current
                    }
                case .eachItem:
                    if !numFields.isEmpty {
                        return .eachItem
                    }
                }
            }
            if let firstCat = catFields.first { return .field(firstCat.id) }
            if let firstDate = dtFields.first { return .field(firstDate.id) }
            return .eachItem
        }()

        let groupField: FieldDefinition? = {
            if case .field(let id) = resolvedGrouping {
                return allGroupFields.first(where: { $0.id == id })
            }
            return nil
        }()

        let resolvedMeasureAndAgg: (FieldDefinition?, ChartAggregationKind) = {
            if resolvedGrouping == .eachItem {
                if let id = measureFieldID, let match = numFields.first(where: { $0.id == id }) {
                    return (match, .sum)
                }
                return (summableFields.first ?? numFields.first, .sum)
            }
            guard aggregation != .count else { return (nil, .count) }
            if aggregation == .sum {
                if let id = measureFieldID {
                    if let match = summableFields.first(where: { $0.id == id }), match.id != groupField?.id {
                        return (match, .sum)
                    }
                    if let avgFallback = averagableFields.first(where: { $0.id == id }), avgFallback.id != groupField?.id {
                        return (avgFallback, .average)
                    }
                }
                if let firstSum = summableFields.first(where: { $0.id != groupField?.id }) {
                    return (firstSum, .sum)
                }
                return (nil, .count)
            } else {
                if let id = measureFieldID,
                   let match = averagableFields.first(where: { $0.id == id }),
                   match.id != groupField?.id {
                    return (match, .average)
                }
                if let firstAvg = averagableFields.first(where: { $0.id != groupField?.id }) {
                    return (firstAvg, .average)
                }
                return (nil, .count)
            }
        }()

        let resolvedMeasureField = resolvedMeasureAndAgg.0
        let resolvedAgg = resolvedMeasureAndAgg.1

        let availableStyles: [SimpleChartVisualStyle] = {
            var styles: [SimpleChartVisualStyle] = [.bar]
            if resolvedAgg != .average {
                styles.append(.donut)
            }
            if !dtFields.isEmpty {
                styles.append(.trend)
            }
            return styles
        }()

        let resolvedStyle: SimpleChartVisualStyle = {
            if !availableStyles.contains(visualStyle) {
                return .bar
            }
            if visualStyle == .trend && groupField?.kind != .date {
                return .bar
            }
            if visualStyle == .donut && resolvedAgg == .average {
                return .bar
            }
            return visualStyle
        }()

        return ResolvedChartConfiguration(
            style: resolvedStyle,
            aggregation: resolvedAgg,
            measureField: resolvedMeasureField,
            grouping: resolvedGrouping,
            groupField: groupField,
            availableStyles: availableStyles
        )
    }

    // MARK: - Overview KPI Section & Integrated Chart Controls

    private struct DashboardKPICardItem: Identifiable {
        let id: String
        let label: String
        let value: String
        let footnote: String?
    }

    private func activeFilterBanner(accessibleAccent: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal.decrease")
                .font(CurioTypography.sectionHeader)
                .foregroundStyle(accessibleAccent)
                .symbolVariant(.none)
                .accessibilityHidden(true)

            Text("Showing filtered subset")
                .font(CurioTypography.rowTitleSelected)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer(minLength: 8)

            Button {
                store.clearActiveCollectionQuickFilters()
            } label: {
                Text("Clear Filter")
                    .font(CurioTypography.secondaryMetaMedium)
                    .foregroundStyle(accessibleAccent)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .curioGroupedCard(cornerRadius: 12)
    }

    private func overviewKPIGridSection(
        collection: CollectionSchema?,
        fields: [FieldDefinition],
        docsCount: Int,
        pluralCap: String,
        dataset: UnifiedChartDataset,
        resolved: ResolvedChartConfiguration
    ) -> some View {
        let kpiItems: [DashboardKPICardItem] = {
            var items: [DashboardKPICardItem] = [
                DashboardKPICardItem(
                    id: "items-count",
                    label: pluralCap,
                    value: "\(docsCount)",
                    footnote: nil
                )
            ]

            if let col = collection {
                for entry in col.summaryEntries.prefix(2) {
                    let entryLabel: String = {
                        let trimmed = entry.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty { return trimmed }
                        if let fid = entry.fieldID,
                           let f = fields.first(where: { $0.id == fid }) {
                            return "\(f.name) (\(entry.function.displayName))"
                        }
                        return entry.function.displayName
                    }()
                    let evaluated = store.evaluateSummaryEntry(entry, in: col)
                    items.append(
                        DashboardKPICardItem(
                            id: entry.id.uuidString,
                            label: entryLabel,
                            value: evaluated,
                            footnote: nil
                        )
                    )
                }
            }

            let chartKPIValue = dataset.totalDisplay
            let chartKPILabel: String = {
                if resolved.aggregation == .average {
                    if let mf = resolved.measureField { return "Avg \(mf.name)" }
                    return "Average"
                }
                if let mf = resolved.measureField {
                    return "Total \(mf.name)"
                }
                return "Plotted Total"
            }()

            if resolved.measureField != nil,
               !items.contains(where: { $0.value == chartKPIValue }),
               items.count < 4 {
                items.append(
                    DashboardKPICardItem(
                        id: "active-chart-total",
                        label: chartKPILabel,
                        value: chartKPIValue,
                        footnote: nil
                    )
                )
            }

            if items.count < 4,
               resolved.grouping != .eachItem,
               dataset.allPoints.count >= 2,
               let top = dataset.allPoints.first {
                let groupTitle = resolved.groupField.map { "Top \($0.name)" } ?? "Top Group"
                items.append(
                    DashboardKPICardItem(
                        id: "top-group",
                        label: groupTitle,
                        value: top.label,
                        footnote: top.formattedValue
                    )
                )
            } else if items.count < 4,
                      let secLabel = dataset.secondaryStatLabel,
                      let secVal = dataset.secondaryStatValue {
                items.append(
                    DashboardKPICardItem(
                        id: "secondary-stat",
                        label: secLabel,
                        value: secVal,
                        footnote: nil
                    )
                )
            }

            return Array(items.prefix(4))
        }()

        let colCount = min(max(2, kpiItems.count), availableCardWidth < 540 ? 2 : kpiItems.count)
        let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 12), count: colCount)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Overview")
                    .font(CurioTypography.rowTitleSemibold)
                    .foregroundStyle(.secondary)

                Spacer()

                if collection != nil {
                    Button {
                        store.showSummaryConfigSheet = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "slider.horizontal.3")
                                .font(CurioTypography.captionMetaMedium)
                                .symbolVariant(.none)
                            Text("Edit Summaries")
                                .font(CurioTypography.secondaryMetaMedium)
                                .lineLimit(1)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            LazyVGrid(columns: gridColumns, spacing: 12) {
                ForEach(kpiItems) { item in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(item.label)
                            .font(CurioTypography.secondaryMetaMedium)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)

                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(item.value)
                                .font(CurioTypography.titleHeading)
                                .monospacedDigit()
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)

                            if let footnote = item.footnote {
                                Spacer(minLength: 4)
                                Text(footnote)
                                    .font(CurioTypography.secondaryMetaMedium)
                                    .monospacedDigit()
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 13)
                    .curioGroupedCard(cornerRadius: 14)
                }
            }
        }
    }

    private func chartStyleSegmentedPicker(
        resolved: ResolvedChartConfiguration,
        catFields: [FieldDefinition],
        dtFields: [FieldDefinition],
        accent: Color,
        accessibleAccent: Color
    ) -> some View {
        HStack(spacing: 2) {
            ForEach(resolved.availableStyles) { style in
                let isSelected = (resolved.style == style)
                Button {
                    clearSelection()
                    visualStyle = style
                    if style == .trend, resolved.groupField?.kind != .date, let firstDate = dtFields.first {
                        groupingTarget = .field(firstDate.id)
                    } else if style == .donut, resolved.groupField?.kind == .date, let firstCat = catFields.first {
                        groupingTarget = .field(firstCat.id)
                    }
                } label: {
                    Label(style.title, systemImage: style.symbolName)
                        .symbolVariant(.none)
                        .font(isSelected ? CurioTypography.sectionHeader : CurioTypography.secondaryMetaMedium)
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(
                                    isSelected
                                        ? Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.09)
                                        : Color.clear
                                )
                        )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(
            Capsule()
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.07 : 0.04))
        )
        .accessibilityLabel("Chart style")
        .fixedSize(horizontal: true, vertical: false)
    }

    private func chartControlsToolbarRow(
        resolved: ResolvedChartConfiguration,
        summableFields: [FieldDefinition],
        averagableFields: [FieldDefinition],
        numFields: [FieldDefinition],
        catFields: [FieldDefinition],
        dtFields: [FieldDefinition],
        suggestions: [SmartChartSuggestion],
        singularCap: String,
        pluralCap: String,
        accent: Color,
        accessibleAccent: Color
    ) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Text("Metric")
                    .font(CurioTypography.secondaryMetaMedium)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                metricMenu(
                    resolved: resolved,
                    summableFields: summableFields,
                    averagableFields: averagableFields,
                    numFields: numFields,
                    catFields: catFields,
                    dtFields: dtFields,
                    pluralCap: pluralCap,
                    accent: accent,
                    accessibleAccent: accessibleAccent
                )
            }

            HStack(spacing: 6) {
                Text("Group by")
                    .font(CurioTypography.secondaryMetaMedium)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                groupingMenu(
                    resolved: resolved,
                    numFields: numFields,
                    catFields: catFields,
                    dtFields: dtFields,
                    singularCap: singularCap,
                    accent: accent,
                    accessibleAccent: accessibleAccent
                )
            }

            Spacer(minLength: 8)

            if suggestions.count >= 2 {
                Menu {
                    Section("Chart Presets") {
                        ForEach(suggestions) { suggestion in
                            let isCurrent = isMacSuggestionActive(suggestion, resolved: resolved)
                            Button {
                                applyMacSuggestion(suggestion)
                            } label: {
                                if isCurrent {
                                    Label(suggestion.title, systemImage: "checkmark")
                                } else {
                                    Text(suggestion.title)
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(CurioTypography.captionMetaMedium)
                            .symbolVariant(.none)
                            .foregroundStyle(accessibleAccent)
                        Text("Presets")
                            .font(CurioTypography.secondaryMetaMedium)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(CurioTypography.badge)
                            .imageScale(.small)
                            .foregroundStyle(.secondary)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        Capsule()
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.08), lineWidth: 0.5)
                    )
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("Chart presets")
            }
        }
    }

    private func isMacSuggestionActive(
        _ suggestion: SmartChartSuggestion,
        resolved: ResolvedChartConfiguration
    ) -> Bool {
        let targetStyle: SimpleChartVisualStyle = {
            switch suggestion.style {
            case .bar: return .bar
            case .donut: return .donut
            case .trend: return .trend
            }
        }()
        guard resolved.style == targetStyle else { return false }
        if suggestion.usesEachItemGrouping {
            return resolved.grouping == .eachItem && resolved.measureField?.id == suggestion.measureFieldID
        }
        guard resolved.groupField?.id == suggestion.groupFieldID else { return false }
        switch suggestion.aggregation {
        case .count:
            return resolved.aggregation == .count && resolved.measureField == nil
        case .sum:
            return resolved.aggregation == .sum && resolved.measureField?.id == suggestion.measureFieldID
        case .average:
            return resolved.aggregation == .average && resolved.measureField?.id == suggestion.measureFieldID
        }
    }

    private func applyMacSuggestion(_ suggestion: SmartChartSuggestion) {
        clearSelection()
        if suggestion.usesEachItemGrouping {
            groupingTarget = .eachItem
        } else if let gid = suggestion.groupFieldID {
            groupingTarget = .field(gid)
        }
        switch suggestion.aggregation {
        case .count:
            aggregation = .count
            measureFieldID = nil
        case .sum:
            aggregation = .sum
            measureFieldID = suggestion.measureFieldID
        case .average:
            aggregation = .average
            measureFieldID = suggestion.measureFieldID
        }
        switch suggestion.style {
        case .bar:
            visualStyle = .bar
        case .donut:
            visualStyle = (suggestion.aggregation == .average) ? .bar : .donut
        case .trend:
            visualStyle = .trend
        }
    }

    private func metricMenu(
        resolved: ResolvedChartConfiguration,
        summableFields: [FieldDefinition],
        averagableFields: [FieldDefinition],
        numFields: [FieldDefinition],
        catFields: [FieldDefinition],
        dtFields: [FieldDefinition],
        pluralCap: String,
        accent: Color,
        accessibleAccent: Color
    ) -> some View {
        let canUseCount = !catFields.isEmpty || !dtFields.isEmpty
        let labelText: String = {
            if let mf = resolved.measureField {
                if resolved.grouping == .eachItem {
                    return mf.name
                }
                return resolved.aggregation == .average ? "Avg \(mf.name)" : "Total \(mf.name)"
            }
            return "\(pluralCap) Count"
        }()

        return Menu {
            if canUseCount {
                Button {
                    clearSelection()
                    aggregation = .count
                    measureFieldID = nil
                    if groupingTarget == .eachItem {
                        if let firstCat = catFields.first {
                            groupingTarget = .field(firstCat.id)
                        } else if let firstDate = dtFields.first {
                            groupingTarget = .field(firstDate.id)
                        }
                    }
                } label: {
                    if resolved.measureField == nil {
                        Label("\(pluralCap) Count", systemImage: "checkmark")
                    } else {
                        Text("\(pluralCap) Count")
                    }
                }
            }

            if resolved.grouping == .eachItem {
                if !numFields.isEmpty {
                    if canUseCount { Divider() }
                    Section("Value Field") {
                        ForEach(numFields) { mf in
                            Button {
                                clearSelection()
                                aggregation = .sum
                                measureFieldID = mf.id
                            } label: {
                                if resolved.measureField?.id == mf.id {
                                    Label(mf.name, systemImage: "checkmark")
                                } else {
                                    Text(mf.name)
                                }
                            }
                        }
                    }
                }
            } else {
                let validSummable = summableFields.filter { $0.id != resolved.groupField?.id }
                let validAveragable = averagableFields.filter { $0.id != resolved.groupField?.id }

                if (!validSummable.isEmpty || !validAveragable.isEmpty) && canUseCount {
                    Divider()
                }

                if !validSummable.isEmpty {
                    Section("Total (Sum)") {
                        ForEach(validSummable) { mf in
                            Button {
                                clearSelection()
                                aggregation = .sum
                                measureFieldID = mf.id
                            } label: {
                                if resolved.measureField?.id == mf.id && resolved.aggregation == .sum {
                                    Label("Total \(mf.name)", systemImage: "checkmark")
                                } else {
                                    Text("Total \(mf.name)")
                                }
                            }
                        }
                    }
                }

                if !validAveragable.isEmpty {
                    Section("Average") {
                        ForEach(validAveragable) { mf in
                            Button {
                                clearSelection()
                                aggregation = .average
                                measureFieldID = mf.id
                                if visualStyle == .donut {
                                    visualStyle = (resolved.groupField?.kind == .date) ? .trend : .bar
                                }
                            } label: {
                                if resolved.measureField?.id == mf.id && resolved.aggregation == .average {
                                    Label("Average \(mf.name)", systemImage: "checkmark")
                                } else {
                                    Text("Average \(mf.name)")
                                }
                            }
                        }
                    }
                }
            }
        } label: {
            sentencePillLabel(text: labelText, accent: accent, accessibleAccent: accessibleAccent)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Show metric: \(labelText)")
    }

    private func groupingMenu(
        resolved: ResolvedChartConfiguration,
        numFields: [FieldDefinition],
        catFields: [FieldDefinition],
        dtFields: [FieldDefinition],
        singularCap: String,
        accent: Color,
        accessibleAccent: Color
    ) -> some View {
        let labelText: String = {
            if let gf = resolved.groupField {
                return gf.name
            }
            return "Each \(singularCap)"
        }()

        return Menu {
            if !catFields.isEmpty {
                Section("Categories") {
                    ForEach(catFields) { cf in
                        Button {
                            clearSelection()
                            groupingTarget = .field(cf.id)
                            if visualStyle == .trend {
                                visualStyle = .bar
                            }
                            if measureFieldID == cf.id {
                                aggregation = .count
                                measureFieldID = nil
                            }
                        } label: {
                            if resolved.groupField?.id == cf.id {
                                Label(cf.name, systemImage: "checkmark")
                            } else {
                                Text(cf.name)
                            }
                        }
                    }
                }
            }

            if !dtFields.isEmpty {
                Section("Dates") {
                    ForEach(dtFields) { df in
                        Button {
                            clearSelection()
                            groupingTarget = .field(df.id)
                            if visualStyle == .donut {
                                visualStyle = .trend
                            }
                        } label: {
                            if resolved.groupField?.id == df.id {
                                Label(df.name, systemImage: "checkmark")
                            } else {
                                Text(df.name)
                            }
                        }
                    }
                }
            }

            if !numFields.isEmpty {
                Divider()
                Button {
                    clearSelection()
                    groupingTarget = .eachItem
                    if visualStyle == .trend {
                        visualStyle = .bar
                    }
                    if measureFieldID == nil, let firstNum = numFields.first {
                        measureFieldID = firstNum.id
                        aggregation = .sum
                    }
                } label: {
                    if resolved.grouping == .eachItem {
                        Label("Each \(singularCap)", systemImage: "checkmark")
                    } else {
                        Text("Each \(singularCap)")
                    }
                }
            }
        } label: {
            sentencePillLabel(text: labelText, accent: accent, accessibleAccent: accessibleAccent)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Group by: \(labelText)")
    }

    private func sentencePillLabel(
        text: String,
        accent: Color,
        accessibleAccent: Color
    ) -> some View {
        let _ = (accent, accessibleAccent)
        return HStack(spacing: 5) {
            Text(text)
                .font(CurioTypography.secondaryMetaMedium)
                .foregroundStyle(.primary)
                .lineLimit(1)
            Image(systemName: "chevron.up.chevron.down")
                .font(CurioTypography.badge)
                .imageScale(.small)
                .foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045))
        )
        .overlay(
            Capsule()
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.08), lineWidth: 0.5)
        )
    }

    private func clearSelection() {
        hoveredPointID = nil
        selectedPointID = nil
        showAllBreakdownRows = false
    }

    // MARK: - Unified Dataset Builder (Powered by CollectionChartBuilder)

    private struct UnifiedChartDataset {
        let title: String
        let metricAxisLabel: String
        let totalDisplay: String
        let secondaryStatLabel: String?
        let secondaryStatValue: String?
        let allPoints: [UnifiedChartPoint]
        let plottedPoints: [UnifiedChartPoint]
        let donutBuckets: [ChartCategoryAggregatedBucketDatum]
        let totalSumForShare: Double
    }

    private func buildUnifiedDataset(
        resolved: ResolvedChartConfiguration,
        allFields: [FieldDefinition],
        docs: [DocumentRecord],
        accentHex: String,
        pluralUnit: String
    ) -> UnifiedChartDataset {
        let singularCap = store.activeCollection?.resolvedItemSingularCapitalized ?? "Item"
        let pluralCap = store.activeCollection?.resolvedItemPluralCapitalized ?? "Items"

        // Case 1: Date Field Grouping (Auto Month vs Year Granularity)
        if let dateField = resolved.groupField, dateField.kind == .date {
            let granularity = automaticDateGranularity(for: dateField, in: docs)
            let timeline = CollectionChartBuilder.buildRichTimeline(
                dateField: dateField,
                documents: docs,
                granularity: granularity,
                aggregation: resolved.aggregation,
                measureField: resolved.measureField,
                context: store.formulaContext
            )

            let cal = Calendar.current
            let points: [UnifiedChartPoint] = timeline.map { pt in
                let repDocID = docs.first { doc in
                    guard case .date(let d) = doc.values[dateField.id] else { return false }
                    switch granularity {
                    case .year:
                        return cal.isDate(d, equalTo: pt.periodStart, toGranularity: .year)
                    case .quarter, .month:
                        return cal.isDate(d, equalTo: pt.periodStart, toGranularity: .month)
                    }
                }?.id
                return UnifiedChartPoint(
                    id: pt.periodLabel,
                    label: pt.periodLabel,
                    shortLabel: pt.shortLabel,
                    value: pt.value,
                    formattedValue: pt.formattedValue,
                    count: pt.count,
                    colorHex: accentHex,
                    representativeDocID: repDocID,
                    periodDate: pt.periodStart
                )
            }

            let metricName: String = {
                if let mf = resolved.measureField {
                    return resolved.aggregation == .average ? "Average \(mf.name)" : "Total \(mf.name)"
                }
                return "\(pluralCap) Count"
            }()

            let totalVal: Double = {
                if resolved.aggregation == .average {
                    let weighted = points.reduce(0.0) { $0 + $1.value * Double(max(1, $1.count)) }
                    let n = points.reduce(0) { $0 + max(1, $1.count) }
                    return n > 0 ? weighted / Double(n) : 0
                }
                return points.reduce(0.0) { $0 + $1.value }
            }()

            let totalStr: String = {
                if let mf = resolved.measureField {
                    return CollectionChartBuilder.formatNumeric(totalVal, for: mf)
                }
                return "\(FieldValue.clampedInt(totalVal.rounded()))"
            }()

            let avgPerPeriod: Double = points.isEmpty ? 0 : (points.reduce(0.0) { $0 + $1.value } / Double(points.count))
            let avgStr: String? = points.count > 1 ? {
                if let mf = resolved.measureField {
                    return CollectionChartBuilder.formatNumeric(avgPerPeriod, for: mf)
                }
                return String(format: "%.1f", avgPerPeriod)
            }() : nil

            let asBuckets = points.map {
                ChartCategoryAggregatedBucketDatum(
                    bucket: $0.label,
                    count: $0.count,
                    value: $0.value,
                    formattedValue: $0.formattedValue,
                    colorHex: $0.colorHex
                )
            }
            let donut = CollectionChartBuilder.groupDonutSlices(
                asBuckets,
                maxSlices: 6,
                measureField: resolved.measureField,
                aggregation: resolved.aggregation
            )

            return UnifiedChartDataset(
                title: "\(metricName) by \(dateField.name)",
                metricAxisLabel: resolved.measureField?.name ?? pluralCap,
                totalDisplay: totalStr,
                secondaryStatLabel: avgStr != nil ? "Avg / \(granularity.displayName)" : nil,
                secondaryStatValue: avgStr,
                allPoints: points,
                plottedPoints: Array(points.suffix(CollectionChartBuilder.maxIndividualBarsBeforeOther)),
                donutBuckets: donut,
                totalSumForShare: max(0.0001, points.reduce(0.0) { $0 + max(0, $1.value) })
            )
        }

        // Case 2: Categorical Field Grouping (Select, Multi-Select, Checkbox, Rating)
        if let catField = resolved.groupField {
            let options = store.resolvedOptions(for: catField)
            let aggregated = CollectionChartBuilder.buildAggregatedCategoryBuckets(
                categoryField: catField,
                options: options,
                documents: docs,
                aggregation: resolved.aggregation,
                measureField: resolved.measureField,
                context: store.formulaContext
            )
            let cappedBuckets = CollectionChartBuilder.groupDonutSlices(
                aggregated.buckets,
                maxSlices: CollectionChartBuilder.maxIndividualBarsBeforeOther + 1,
                measureField: resolved.measureField,
                aggregation: resolved.aggregation
            )
            let donut = CollectionChartBuilder.groupDonutSlices(
                aggregated.buckets,
                maxSlices: 6,
                measureField: resolved.measureField,
                aggregation: resolved.aggregation
            )

            let mapBucket: (ChartCategoryAggregatedBucketDatum) -> UnifiedChartPoint = { b in
                let repID = docs.first { doc in
                    let names = store.displayString(for: catField, on: doc)
                    return names.localizedCaseInsensitiveContains(b.bucket) || (b.bucket == "Unassigned" && names.isEmpty)
                }?.id
                return UnifiedChartPoint(
                    id: b.bucket,
                    label: b.bucket,
                    shortLabel: b.bucket,
                    value: b.value,
                    formattedValue: b.formattedValue,
                    count: b.count,
                    colorHex: b.colorHex ?? accentHex,
                    representativeDocID: repID,
                    periodDate: nil
                )
            }

            let allPts = aggregated.buckets.map(mapBucket)
            let plottedPts = cappedBuckets.map(mapBucket)

            let metricName: String = {
                if let mf = resolved.measureField {
                    return resolved.aggregation == .average ? "Average \(mf.name)" : "Total \(mf.name)"
                }
                return "\(pluralCap) Count"
            }()

            let totalStr: String = {
                if let mf = resolved.measureField {
                    return CollectionChartBuilder.formatNumeric(aggregated.totalValue, for: mf)
                }
                return "\(docs.count)"
            }()

            let topPoint = allPts.first
            return UnifiedChartDataset(
                title: "\(metricName) by \(catField.name)",
                metricAxisLabel: resolved.measureField?.name ?? pluralCap,
                totalDisplay: totalStr,
                secondaryStatLabel: topPoint.map { _ in "Highest" },
                secondaryStatValue: topPoint.map { "\($0.label) (\($0.formattedValue))" },
                allPoints: allPts,
                plottedPoints: plottedPts,
                donutBuckets: donut,
                totalSumForShare: max(0.0001, allPts.reduce(0.0) { $0 + max(0, $1.value) })
            )
        }

        // Case 3: Individual Item Ranking ("Each Item")
        guard let metricField = resolved.measureField else {
            return UnifiedChartDataset(
                title: pluralCap,
                metricAxisLabel: pluralCap,
                totalDisplay: "\(docs.count)",
                secondaryStatLabel: nil,
                secondaryStatValue: nil,
                allPoints: [],
                plottedPoints: [],
                donutBuckets: [],
                totalSumForShare: 1
            )
        }

        let rich = CollectionChartBuilder.buildRichMetricSeries(
            field: metricField,
            allFields: allFields,
            documents: docs,
            context: store.formulaContext,
            sortOrder: .descending,
            limit: ChartMetricItemLimit.top10.rawValue
        )

        let plottedPts: [UnifiedChartPoint] = rich.bars.map { bar in
            let isOther = (bar.id == CollectionChartBuilder.otherTailSyntheticID)
            return UnifiedChartPoint(
                id: bar.label,
                label: bar.label,
                shortLabel: bar.label,
                value: bar.value,
                formattedValue: bar.formattedValue,
                count: 1,
                colorHex: isOther ? "#8E8E93" : accentHex,
                representativeDocID: isOther ? nil : bar.id,
                periodDate: nil
            )
        }

        let asBuckets: [ChartCategoryAggregatedBucketDatum] = plottedPts.map {
            ChartCategoryAggregatedBucketDatum(
                bucket: $0.label,
                count: 1,
                value: $0.value,
                formattedValue: $0.formattedValue,
                colorHex: $0.colorHex
            )
        }
        let donut = CollectionChartBuilder.groupDonutSlices(
            asBuckets,
            maxSlices: 6,
            measureField: metricField,
            aggregation: .sum
        )

        let totalStr = CollectionChartBuilder.formatNumeric(rich.stats.total, for: metricField)
        let avgStr = rich.stats.count > 1
            ? CollectionChartBuilder.formatNumeric(rich.stats.average, for: metricField)
            : nil

        return UnifiedChartDataset(
            title: "\(metricField.name) by \(singularCap)",
            metricAxisLabel: metricField.name,
            totalDisplay: totalStr,
            secondaryStatLabel: avgStr != nil ? "Average" : nil,
            secondaryStatValue: avgStr,
            allPoints: plottedPts,
            plottedPoints: plottedPts,
            donutBuckets: donut,
            totalSumForShare: max(0.0001, rich.stats.total)
        )
    }

    private func automaticDateGranularity(for dateField: FieldDefinition, in docs: [DocumentRecord]) -> ChartTimelineGranularity {
        var minDate: Date?
        var maxDate: Date?
        for doc in docs {
            if case .date(let d) = doc.values[dateField.id] {
                if minDate == nil || d < minDate! { minDate = d }
                if maxDate == nil || d > maxDate! { maxDate = d }
            }
        }
        guard let minDate, let maxDate else { return .month }
        let months = Calendar.current.dateComponents([.month], from: minDate, to: maxDate).month ?? 0
        if months > 36 { return .year }
        return .month
    }

    // MARK: - Structured Self-Contained Chart Card & Separate Breakdown Card

    private func structuredChartCard(
        dataset: UnifiedChartDataset,
        resolved: ResolvedChartConfiguration,
        summableFields: [FieldDefinition],
        averagableFields: [FieldDefinition],
        numFields: [FieldDefinition],
        catFields: [FieldDefinition],
        dtFields: [FieldDefinition],
        suggestions: [SmartChartSuggestion],
        docsCount: Int,
        singularUnit: String,
        pluralUnit: String,
        singularCap: String,
        pluralCap: String,
        accent: Color,
        accessibleAccent: Color
    ) -> some View {
        let emphasizedID = hoveredPointID ?? selectedPointID
        let activePoint: UnifiedChartPoint? = {
            guard let targetID = emphasizedID else { return nil }
            return dataset.allPoints.first(where: { $0.id == targetID })
                ?? dataset.plottedPoints.first(where: { $0.id == targetID })
        }()

        return VStack(alignment: .leading, spacing: 0) {
            // 1. Card Header: Title + Quiet Context Subtitle on Left, Style Switcher on Right
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(dataset.title)
                        .font(CurioTypography.sectionTitle)
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Group {
                        if let activePoint {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(Color(hex: activePoint.colorHex ?? "#007AFF"))
                                    .frame(width: 7, height: 7)
                                Text("\(activePoint.label): \(activePoint.formattedValue)")
                                    .font(CurioTypography.secondaryMetaMedium)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                if selectedPointID == activePoint.id {
                                    if let docID = activePoint.representativeDocID {
                                        Button("Inspect") {
                                            store.selectedDocumentIDs = [docID]
                                            store.isInspectorVisible = true
                                        }
                                        .font(CurioTypography.sectionHeader)
                                        .buttonStyle(.plain)
                                        .foregroundStyle(accessibleAccent)
                                    }
                                    Button {
                                        selectedPointID = nil
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(CurioTypography.secondaryMeta)
                                            .foregroundStyle(.tertiary)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Clear selection")
                                }
                            }
                        } else {
                            let groupNoun = dataset.allPoints.count == 1 ? "group" : "groups"
                            let countPhrase = "\(docsCount) \(docsCount == 1 ? singularCap : pluralCap)"
                            Text(
                                dataset.allPoints.isEmpty
                                    ? countPhrase
                                    : "\(countPhrase) across \(dataset.allPoints.count) \(groupNoun)"
                            )
                            .font(CurioTypography.secondaryMeta)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        }
                    }
                    .frame(minHeight: 17, alignment: .leading)
                }

                Spacer(minLength: 8)

                chartStyleSegmentedPicker(
                    resolved: resolved,
                    catFields: catFields,
                    dtFields: dtFields,
                    accent: accent,
                    accessibleAccent: accessibleAccent
                )
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 13)

            Divider()
                .opacity(0.45)

            // 2. Integrated Single-Row Control Bar (Metric, Group by, Presets)
            chartControlsToolbarRow(
                resolved: resolved,
                summableFields: summableFields,
                averagableFields: averagableFields,
                numFields: numFields,
                catFields: catFields,
                dtFields: dtFields,
                suggestions: suggestions,
                singularCap: singularCap,
                pluralCap: pluralCap,
                accent: accent,
                accessibleAccent: accessibleAccent
            )
            .padding(.horizontal, 20)
            .padding(.vertical, 10)

            Divider()
                .opacity(0.35)

            // 3. Clean Plot Canvas
            if dataset.plottedPoints.isEmpty {
                Text("No values available for this selection yet.")
                    .font(CurioTypography.rowTitle)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 190)
                    .padding(.horizontal, 20)
            } else {
                Group {
                    switch resolved.style {
                    case .bar:
                        barPlotView(
                            points: dataset.plottedPoints,
                            resolved: resolved,
                            metricAxisLabel: dataset.metricAxisLabel,
                            accent: accent,
                            accessibleAccent: accessibleAccent
                        )
                    case .donut:
                        donutPlotView(
                            slices: dataset.donutBuckets,
                            totalDisplay: dataset.totalDisplay,
                            overallLabel: resolved.aggregation == .average ? "Avg" : "Total",
                            metricAxisLabel: dataset.metricAxisLabel,
                            accessibleAccent: accessibleAccent
                        )
                    case .trend:
                        trendPlotView(
                            points: dataset.plottedPoints,
                            resolved: resolved,
                            metricAxisLabel: dataset.metricAxisLabel,
                            accent: accent,
                            accessibleAccent: accessibleAccent
                        )
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 18)
                .accessibilityChartDescriptor(
                    SimpleMacChartAudioDescriptor(
                        title: dataset.title,
                        metricLabel: dataset.metricAxisLabel,
                        isContinuous: resolved.style == .trend,
                        points: resolved.style == .donut
                            ? dataset.donutBuckets.map { ($0.bucket, $0.value) }
                            : dataset.plottedPoints.map { ($0.label, $0.value) }
                    )
                )
            }
        }
        .curioGroupedCard(cornerRadius: 16)
    }

    private func breakdownCardSection(
        dataset: UnifiedChartDataset,
        resolved: ResolvedChartConfiguration,
        accent: Color,
        accessibleAccent: Color
    ) -> some View {
        let summaryPrefix = resolved.aggregation == .average ? "Average" : "Total"
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Breakdown")
                    .font(CurioTypography.rowTitleSemibold)
                    .foregroundStyle(.secondary)

                Spacer()

                Text("\(summaryPrefix) \(dataset.totalDisplay)")
                    .font(CurioTypography.secondaryMetaMedium)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            rankedRowsSection(
                points: Array(dataset.allPoints.prefix(25)),
                totalSum: dataset.totalSumForShare,
                isAverageMode: resolved.aggregation == .average,
                accent: accent,
                accessibleAccent: accessibleAccent
            )
            .curioGroupedCard(cornerRadius: 14)
        }
    }

    private func categoryCenterX(for label: String, in proxy: ChartProxy) -> CGFloat? {
        if let range = proxy.positionRange(forX: label) {
            return (range.lowerBound + range.upperBound) * 0.5
        }
        return proxy.position(forX: label)
    }

    private func handleMarkClick(_ hitID: String?, in points: [UnifiedChartPoint]) {
        guard let hitID else {
            selectedPointID = nil
            return
        }
        if selectedPointID == hitID {
            if let docID = points.first(where: { $0.id == hitID })?.representativeDocID {
                store.selectedDocumentIDs = [docID]
                store.isInspectorVisible = true
            } else {
                selectedPointID = nil
            }
        } else {
            selectedPointID = hitID
            if let docID = points.first(where: { $0.id == hitID })?.representativeDocID {
                store.selectedDocumentIDs = [docID]
            }
        }
    }

    private func floatingMarkCallout(
        label: String,
        value: String,
        at anchor: CGPoint,
        in containerSize: CGSize,
        accessibleAccent: Color
    ) -> some View {
        let clampedX = min(max(64, anchor.x), max(64, containerSize.width - 64))
        let clampedY = max(14, anchor.y - 16)
        return HStack(spacing: 5) {
            Text(label)
                .font(CurioTypography.captionMetaMedium)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(CurioTypography.badge)
                .monospacedDigit()
                .foregroundStyle(accessibleAccent)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(colorScheme == .dark ? Color(white: 0.16) : Color.white)
                .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.35 : 0.10), radius: 4, x: 0, y: 2)
        )
        .overlay(
            Capsule()
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
        )
        .position(x: clampedX, y: clampedY)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func barPlotView(
        points: [UnifiedChartPoint],
        resolved: ResolvedChartConfiguration,
        metricAxisLabel: String,
        accent: Color,
        accessibleAccent: Color
    ) -> some View {
        let metrics = CollectionChartBuilder.slotMetrics(
            itemCount: points.count,
            availableCardWidth: max(320, availableCardWidth - 44)
        )
        let maxCount = points.map { Int($0.value.rounded()) }.max() ?? 1
        let emphasizedID = hoveredPointID ?? selectedPointID

        let plot = Chart(points) { pt in
            let isEmphasized = emphasizedID == pt.id
            let isDimmed = emphasizedID != nil && !isEmphasized
            let barColor = pt.colorHex.map { Color(hex: $0) } ?? accent

            BarMark(
                x: .value("Group", pt.shortLabel),
                y: .value(metricAxisLabel, max(0, pt.value)),
                width: .fixed(metrics.barWidth)
            )
            .cornerRadius(6)
            .foregroundStyle(barColor.opacity(isDimmed ? 0.36 : (isEmphasized || differentiateWithoutColor ? 0.98 : 0.86)))
            .accessibilityLabel(pt.label)
            .accessibilityValue("\(metricAxisLabel): \(pt.formattedValue)")
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: emphasizedID)
        .chartOverlay { proxy in
            GeometryReader { geo in
                if let plotFrame = proxy.plotFrame {
                    let plotRect = geo[plotFrame]
                    let yZero = proxy.position(forY: 0.0) ?? plotRect.height
                    let barGeometries: [(id: String, centerX: CGFloat, topY: CGFloat, bottomY: CGFloat)] = points.compactMap { pt in
                        guard let cx = categoryCenterX(for: pt.shortLabel, in: proxy),
                              let yTop = proxy.position(forY: max(0, pt.value)) else {
                            return nil
                        }
                        return (pt.id, cx, yTop, yZero)
                    }

                    ZStack {
                        Color.clear
                            .contentShape(Rectangle())
                            .onContinuousHover(coordinateSpace: .local) { phase in
                                switch phase {
                                case .active(let loc):
                                    let plotLoc = CGPoint(x: loc.x - plotRect.minX, y: loc.y - plotRect.minY)
                                    let hit = CollectionChartBuilder.hitTestBar(
                                        plotLocation: plotLoc,
                                        plotSize: plotRect.size,
                                        barWidth: metrics.barWidth,
                                        bars: barGeometries
                                    )
                                    if hoveredPointID != hit {
                                        hoveredPointID = hit
                                    }
                                case .ended:
                                    if hoveredPointID != nil {
                                        hoveredPointID = nil
                                    }
                                }
                            }
                            .gesture(
                                SpatialTapGesture(coordinateSpace: .local)
                                    .onEnded { event in
                                        let plotLoc = CGPoint(x: event.location.x - plotRect.minX, y: event.location.y - plotRect.minY)
                                        let hit = CollectionChartBuilder.hitTestBar(
                                            plotLocation: plotLoc,
                                            plotSize: plotRect.size,
                                            barWidth: metrics.barWidth,
                                            bars: barGeometries
                                        )
                                        handleMarkClick(hit, in: points)
                                    }
                            )

                        if let activeID = emphasizedID,
                           let pt = points.first(where: { $0.id == activeID }),
                           let geom = barGeometries.first(where: { $0.id == activeID }) {
                            floatingMarkCallout(
                                label: pt.shortLabel,
                                value: pt.formattedValue,
                                at: CGPoint(x: plotRect.minX + geom.centerX, y: plotRect.minY + min(geom.topY, geom.bottomY)),
                                in: geo.size,
                                accessibleAccent: accessibleAccent
                            )
                        }
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks { value in
                AxisValueLabel {
                    if let label = value.as(String.self) {
                        Text(label)
                            .font(CurioTypography.captionMeta)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(maxWidth: metrics.labelWidth)
                    }
                }
            }
        }
        .chartYAxis {
            if let mf = resolved.measureField {
                AxisMarks(position: .leading) { val in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                        .foregroundStyle(Color.primary.opacity(0.08))
                    AxisValueLabel {
                        if let d = val.as(Double.self) {
                            Text(CollectionChartBuilder.formatAxisTick(d, for: mf))
                                .font(CurioTypography.captionMeta)
                                .monospacedDigit()
                        }
                    }
                }
            } else {
                let ticks = CollectionChartBuilder.integerAxisTicks(maxCount: maxCount)
                AxisMarks(position: .leading, values: ticks) { val in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                        .foregroundStyle(Color.primary.opacity(0.08))
                    AxisValueLabel {
                        if let i = val.as(Int.self) {
                            Text("\(i)")
                                .font(CurioTypography.captionMeta)
                                .monospacedDigit()
                        }
                    }
                }
            }
        }
        .frame(width: metrics.plotWidth, height: 240)

        return Group {
            if metrics.needsHorizontalScroll {
                ScrollView(.horizontal, showsIndicators: true) {
                    plot.padding(.bottom, 6)
                }
                .curioSmoothScrollFade(axes: .horizontal, fadeLength: 22)
            } else {
                plot
            }
        }
    }

    private func donutPlotView(
        slices: [ChartCategoryAggregatedBucketDatum],
        totalDisplay: String,
        overallLabel: String,
        metricAxisLabel: String,
        accessibleAccent: Color
    ) -> some View {
        let emphasizedID = hoveredPointID ?? selectedPointID
        let activeSlice = emphasizedID.flatMap { id in slices.first(where: { $0.bucket == id }) }

        return Chart(slices) { slice in
            let isEmphasized = emphasizedID == slice.bucket
            let isDimmed = emphasizedID != nil && !isEmphasized
            SectorMark(
                angle: .value(metricAxisLabel, max(0.0001, slice.value)),
                innerRadius: .ratio(0.62),
                angularInset: 2.0
            )
            .cornerRadius(5)
            .foregroundStyle(Color(hex: slice.colorHex ?? "#007AFF").opacity(isDimmed ? 0.34 : (isEmphasized ? 1.0 : 0.90)))
            .accessibilityLabel(slice.bucket)
            .accessibilityValue("\(metricAxisLabel): \(slice.formattedValue)")
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: emphasizedID)
        .chartBackground { proxy in
            GeometryReader { geo in
                if let plotFrame = proxy.plotFrame {
                    let rect = geo[plotFrame]
                    CurioDonutCenterAnnotationView(
                        plotRect: rect,
                        innerRadiusRatio: 0.62,
                        caption: activeSlice?.bucket ?? overallLabel,
                        valueText: activeSlice?.formattedValue ?? totalDisplay,
                        valueColor: activeSlice != nil ? accessibleAccent : .primary
                    )
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                if let plotFrame = proxy.plotFrame {
                    let plotRect = geo[plotFrame]
                    Color.clear
                        .contentShape(Rectangle())
                        .onContinuousHover(coordinateSpace: .local) { phase in
                            switch phase {
                            case .active(let loc):
                                let hit = CollectionChartBuilder.hitTestDonutSlice(
                                    locationInOverlay: loc,
                                    plotRect: plotRect,
                                    innerRadiusRatio: 0.62,
                                    slices: slices
                                )
                                if hoveredPointID != hit {
                                    hoveredPointID = hit
                                }
                            case .ended:
                                if hoveredPointID != nil {
                                    hoveredPointID = nil
                                }
                            }
                        }
                        .gesture(
                            SpatialTapGesture(coordinateSpace: .local)
                                .onEnded { event in
                                    let hit = CollectionChartBuilder.hitTestDonutSlice(
                                        locationInOverlay: event.location,
                                        plotRect: plotRect,
                                        innerRadiusRatio: 0.62,
                                        slices: slices
                                    )
                                    if let hit {
                                        selectedPointID = (selectedPointID == hit) ? nil : hit
                                    } else {
                                        selectedPointID = nil
                                    }
                                }
                        )
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 240)
    }

    private func trendPlotView(
        points: [UnifiedChartPoint],
        resolved: ResolvedChartConfiguration,
        metricAxisLabel: String,
        accent: Color,
        accessibleAccent: Color
    ) -> some View {
        let maxCount = points.map { Int($0.value.rounded()) }.max() ?? 1
        let emphasizedID = hoveredPointID ?? selectedPointID

        return Chart(points) { pt in
            AreaMark(
                x: .value("Period", pt.shortLabel),
                y: .value(metricAxisLabel, max(0, pt.value))
            )
            .interpolationMethod(.catmullRom)
            .foregroundStyle(
                LinearGradient(
                    colors: [accent.opacity(0.24), accent.opacity(0.02)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            LineMark(
                x: .value("Period", pt.shortLabel),
                y: .value(metricAxisLabel, max(0, pt.value))
            )
            .interpolationMethod(.catmullRom)
            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            .foregroundStyle(accent)

            PointMark(
                x: .value("Period", pt.shortLabel),
                y: .value(metricAxisLabel, max(0, pt.value))
            )
            .symbolSize(emphasizedID == pt.id ? 78 : 34)
            .foregroundStyle(accent)
            .accessibilityLabel(pt.label)
            .accessibilityValue("\(metricAxisLabel): \(pt.formattedValue)")
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: emphasizedID)
        .chartOverlay { proxy in
            GeometryReader { geo in
                if let plotFrame = proxy.plotFrame {
                    let plotRect = geo[plotFrame]
                    let markerCoords: [(id: String, x: CGFloat, y: CGFloat)] = points.compactMap { pt in
                        guard let px = categoryCenterX(for: pt.shortLabel, in: proxy),
                              let py = proxy.position(forY: max(0, pt.value)) else {
                            return nil
                        }
                        return (pt.id, px, py)
                    }

                    ZStack {
                        Color.clear
                            .contentShape(Rectangle())
                            .onContinuousHover(coordinateSpace: .local) { phase in
                                switch phase {
                                case .active(let loc):
                                    let plotLoc = CGPoint(x: loc.x - plotRect.minX, y: loc.y - plotRect.minY)
                                    let hit = CollectionChartBuilder.hitTestTrendPoint(
                                        plotLocation: plotLoc,
                                        plotSize: plotRect.size,
                                        hitRadius: 13,
                                        points: markerCoords
                                    )
                                    if hoveredPointID != hit {
                                        hoveredPointID = hit
                                    }
                                case .ended:
                                    if hoveredPointID != nil {
                                        hoveredPointID = nil
                                    }
                                }
                            }
                            .gesture(
                                SpatialTapGesture(coordinateSpace: .local)
                                    .onEnded { event in
                                        let plotLoc = CGPoint(x: event.location.x - plotRect.minX, y: event.location.y - plotRect.minY)
                                        let hit = CollectionChartBuilder.hitTestTrendPoint(
                                            plotLocation: plotLoc,
                                            plotSize: plotRect.size,
                                            hitRadius: 13,
                                            points: markerCoords
                                        )
                                        handleMarkClick(hit, in: points)
                                    }
                            )

                        if let activeID = emphasizedID,
                           let pt = points.first(where: { $0.id == activeID }),
                           let coord = markerCoords.first(where: { $0.id == activeID }) {
                            floatingMarkCallout(
                                label: pt.shortLabel,
                                value: pt.formattedValue,
                                at: CGPoint(x: plotRect.minX + coord.x, y: plotRect.minY + coord.y),
                                in: geo.size,
                                accessibleAccent: accessibleAccent
                            )
                        }
                    }
                }
            }
        }
        .chartYAxis {
            if let mf = resolved.measureField {
                AxisMarks(position: .leading) { val in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                        .foregroundStyle(Color.primary.opacity(0.08))
                    AxisValueLabel {
                        if let d = val.as(Double.self) {
                            Text(CollectionChartBuilder.formatAxisTick(d, for: mf))
                                .font(CurioTypography.captionMeta)
                                .monospacedDigit()
                        }
                    }
                }
            } else {
                let ticks = CollectionChartBuilder.integerAxisTicks(maxCount: maxCount)
                AxisMarks(position: .leading, values: ticks) { val in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                        .foregroundStyle(Color.primary.opacity(0.08))
                    AxisValueLabel {
                        if let i = val.as(Int.self) {
                            Text("\(i)")
                                .font(CurioTypography.captionMeta)
                                .monospacedDigit()
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 240)
    }

    private func rankedRowsSection(
        points: [UnifiedChartPoint],
        totalSum: Double,
        isAverageMode: Bool,
        accent: Color,
        accessibleAccent: Color
    ) -> some View {
        let _ = accent
        let emphasizedID = hoveredPointID ?? selectedPointID
        let visiblePoints = showAllBreakdownRows ? points : Array(points.prefix(6))
        let maxPointVal = max(0.0001, points.map { max(0, $0.value) }.max() ?? 1)

        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(visiblePoints.enumerated()), id: \.element.id) { idx, item in
                let isEmphasized = (emphasizedID == item.id)
                let sharePct = (!isAverageMode && totalSum > 0)
                    ? FieldValue.clampedInt((max(0, item.value) / totalSum * 100).rounded())
                    : nil
                let fillFraction = min(1.0, max(0.04, max(0, item.value) / maxPointVal))
                let rowHex = item.colorHex ?? "#007AFF"
                let rowTint = Color(hex: rowHex)

                Button {
                    handleMarkClick(item.id, in: points)
                } label: {
                    HStack(spacing: 12) {
                        Circle()
                            .fill(rowTint)
                            .frame(width: 8, height: 8)

                        Text(item.label)
                            .font(isEmphasized ? CurioTypography.rowTitleSemibold : CurioTypography.rowTitle)
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Spacer(minLength: 12)

                        if !isAverageMode && availableCardWidth >= 460 {
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.055))
                                    .frame(width: 76, height: 5)
                                Capsule()
                                    .fill(rowTint.opacity(isEmphasized ? 0.95 : 0.72))
                                    .frame(width: round(76 * fillFraction), height: 5)
                            }
                            .accessibilityHidden(true)
                        }

                        if let sharePct {
                            Text("\(sharePct)%")
                                .font(CurioTypography.secondaryMeta)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(minWidth: 40, alignment: .trailing)
                        }

                        Text(item.formattedValue)
                            .font(CurioTypography.rowTitleSemibold)
                            .monospacedDigit()
                            .foregroundStyle(isEmphasized ? accessibleAccent : .primary)
                            .frame(minWidth: 74, alignment: .trailing)

                        if item.representativeDocID != nil {
                            Image(systemName: "chevron.forward")
                                .font(CurioTypography.badge)
                                .imageScale(.small)
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(
                        isEmphasized
                            ? rowTint.opacity(colorScheme == .dark ? 0.12 : 0.065)
                            : Color.clear
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(item.label), \(item.formattedValue)")

                if idx < visiblePoints.count - 1 {
                    Divider()
                        .padding(.leading, 38)
                        .opacity(0.45)
                }
            }

            if points.count > 6 {
                Divider()
                    .padding(.leading, 39)
                    .opacity(0.45)

                Button {
                    withAnimation(reduceMotion ? nil : CurioMotion.microSpring) {
                        showAllBreakdownRows.toggle()
                    }
                } label: {
                    HStack {
                        Text(showAllBreakdownRows ? "Show Less" : "Show All (\(points.count))")
                            .font(CurioTypography.rowTitleSelected)
                            .foregroundStyle(accessibleAccent)
                        Spacer()
                        Image(systemName: showAllBreakdownRows ? "chevron.up" : "chevron.down")
                            .font(CurioTypography.badge)
                            .imageScale(.small)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 9.5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func emptyChartsPlaceholder(isEmptyDocs: Bool, pluralUnit: String) -> some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "chart.bar.xaxis")
                .font(CurioTypography.icon(size: 32, weight: .regular))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(isEmptyDocs ? "No \(pluralUnit) to chart" : "No chartable fields yet")
                .font(CurioTypography.sectionTitle)
            Text(
                isEmptyDocs
                    ? "Add \(pluralUnit) to see automatic totals, breakdowns, and trends."
                    : "Add a Category, Checkbox, Date, Currency, or Number field to visualize this collection."
            )
            .font(CurioTypography.rowTitle)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: 400)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct SimpleMacChartAudioDescriptor: AXChartDescriptorRepresentable {
    let title: String
    let metricLabel: String
    var isContinuous: Bool = false
    let points: [(label: String, value: Double)]

    func makeChartDescriptor() -> AXChartDescriptor {
        let xAxis = AXCategoricalDataAxisDescriptor(
            title: "Group",
            categoryOrder: points.map(\.label)
        )
        let values = points.map(\.value)
        let minVal = min(0, values.min() ?? 0)
        let maxVal = max(1, values.max() ?? 1)
        let yAxis = AXNumericDataAxisDescriptor(
            title: metricLabel,
            range: minVal...maxVal,
            gridlinePositions: []
        ) { val in
            String(format: "%.2f", val)
        }
        let series = AXDataSeriesDescriptor(
            name: metricLabel,
            isContinuous: isContinuous,
            dataPoints: points.map { AXDataPoint(x: $0.label, y: $0.value) }
        )
        return AXChartDescriptor(
            title: title,
            summary: "\(points.count) groups plotted for \(metricLabel).",
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: [series]
        )
    }
}
