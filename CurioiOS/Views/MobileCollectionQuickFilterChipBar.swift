import CurioCore
import SwiftUI

public struct MobileActiveIndexFilter: Equatable, Sendable {
    public let fieldID: UUID
    public let bucket: String

    public init(fieldID: UUID, bucket: String) {
        self.fieldID = fieldID
        self.bucket = bucket
    }
}

// MARK: - MobileWorkspaceStore Quick-Filter & Saved View Coordination

extension MobileWorkspaceStore {
    public func indexBucket(for document: DocumentRecord, field: FieldDefinition) -> String {
        let str = displayString(for: field, on: document).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !str.isEmpty else { return "Empty" }
        switch field.kind {
        case .select, .checkbox, .rating:
            return str
        default:
            let first = String(str.prefix(1)).uppercased()
            return first.rangeOfCharacter(from: .letters) != nil ? first : "#"
        }
    }

    public func resolvedSelectOptionLabels(for field: FieldDefinition) -> [String] {
        if let sharedID = field.configuration.sharedPicklistID,
           let shared = picklists.first(where: { $0.id == sharedID }) {
            return shared.options.map(\.name)
        }
        return field.configuration.inlineOptions.map(\.name)
    }

    public func availableIndexBuckets(for field: FieldDefinition, in collectionID: UUID) -> [String] {
        let docs = documents(in: collectionID)
        guard !docs.isEmpty else { return [] }
        var seen = Set<String>()
        for doc in docs {
            let bucket = indexBucket(for: doc, field: field)
            if bucket != "Empty" {
                seen.insert(bucket)
            }
        }
        if field.kind == .select {
            let optionLabels = resolvedSelectOptionLabels(for: field)
            if !optionLabels.isEmpty {
                let ordered = optionLabels.filter { seen.contains($0) }
                let extras = seen.subtracting(ordered).sorted {
                    $0.localizedStandardCompare($1) == .orderedAscending
                }
                return ordered + extras
            }
        }
        return seen.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    public func hasActiveQuickFilter(in collectionID: UUID) -> Bool {
        activeSavedViewByCollectionID[collectionID] != nil
            || activeIndexFilterByCollectionID[collectionID] != nil
            || activePinnedOnlyCollectionIDs.contains(collectionID)
    }

    public func clearQuickFilters(in collectionID: UUID) {
        activeSavedViewByCollectionID.removeValue(forKey: collectionID)
        activeIndexFilterByCollectionID.removeValue(forKey: collectionID)
        activePinnedOnlyCollectionIDs.remove(collectionID)
    }

    public func togglePinnedQuickFilter(in collectionID: UUID) {
        if activePinnedOnlyCollectionIDs.contains(collectionID) {
            activePinnedOnlyCollectionIDs.remove(collectionID)
        } else {
            activeSavedViewByCollectionID.removeValue(forKey: collectionID)
            activeIndexFilterByCollectionID.removeValue(forKey: collectionID)
            activePinnedOnlyCollectionIDs.insert(collectionID)
        }
    }

    public func toggleIndexQuickFilter(fieldID: UUID, bucket: String, in collectionID: UUID) {
        let candidate = MobileActiveIndexFilter(fieldID: fieldID, bucket: bucket)
        if activeIndexFilterByCollectionID[collectionID] == candidate {
            activeIndexFilterByCollectionID.removeValue(forKey: collectionID)
        } else {
            activeSavedViewByCollectionID.removeValue(forKey: collectionID)
            activePinnedOnlyCollectionIDs.remove(collectionID)
            activeIndexFilterByCollectionID[collectionID] = candidate
        }
    }

    public func toggleSavedView(_ view: SavedViewDefinition, in collectionID: UUID) {
        if activeSavedViewByCollectionID[collectionID] == view.id {
            activeSavedViewByCollectionID.removeValue(forKey: collectionID)
        } else {
            activeIndexFilterByCollectionID.removeValue(forKey: collectionID)
            activePinnedOnlyCollectionIDs.remove(collectionID)
            activeSavedViewByCollectionID[collectionID] = view.id
        }
    }

    public func saveQuickSavedView(_ view: SavedViewDefinition) {
        do {
            try coreStore.saveSavedView(view)
            activeIndexFilterByCollectionID.removeValue(forKey: view.collectionID)
            activePinnedOnlyCollectionIDs.remove(view.collectionID)
            activeSavedViewByCollectionID[view.collectionID] = view.id
        } catch {
            toastMessage = error.localizedDescription
        }
    }

    public func deleteQuickSavedView(_ id: UUID, in collectionID: UUID) {
        do {
            if activeSavedViewByCollectionID[collectionID] == id {
                activeSavedViewByCollectionID.removeValue(forKey: collectionID)
            }
            try coreStore.deleteSavedView(id)
        } catch {
            toastMessage = error.localizedDescription
        }
    }
}

// MARK: - Minimalistic Quick-Filter Chip Resolution

struct MobileResolvedQuickFilters {
    struct FieldBuckets: Identifiable {
        let field: FieldDefinition
        let buckets: [String]
        var id: UUID { field.id }
    }

    struct CategoryChip: Identifiable, Equatable {
        let fieldID: UUID
        let fieldName: String
        let bucket: String
        let showsFieldPrefix: Bool

        var id: String { "\(fieldID.uuidString)-\(bucket)" }
        var displayTitle: String {
            showsFieldPrefix ? "\(fieldName): \(bucket)" : bucket
        }
    }

    let savedViews: [SavedViewDefinition]
    let showsPinnedChip: Bool
    let inlineCategoryChips: [CategoryChip]
    let allFilterableFields: [FieldBuckets]
    let hasActiveFilter: Bool

    var shouldDisplay: Bool {
        hasActiveFilter
            || !savedViews.isEmpty
            || showsPinnedChip
            || !inlineCategoryChips.isEmpty
            || !allFilterableFields.isEmpty
    }

    @MainActor
    static func resolve(
        store: MobileWorkspaceStore,
        collection: CollectionSchema
    ) -> MobileResolvedQuickFilters {
        let colID = collection.id
        let allDocs = store.documents(in: colID)
        let fields = store.fields(for: colID)

        let savedViews = store.savedViews.filter { $0.collectionID == colID }
        let isPinnedActive = store.activePinnedOnlyCollectionIDs.contains(colID)
        let showsPinned = isPinnedActive || allDocs.contains(where: \.isFavorite)
        let activeIdx = store.activeIndexFilterByCollectionID[colID]
        let hasActive = store.hasActiveQuickFilter(in: colID)

        guard !collection.containerKind.isNoteContainer else {
            return MobileResolvedQuickFilters(
                savedViews: savedViews,
                showsPinnedChip: showsPinned && !allDocs.isEmpty,
                inlineCategoryChips: [],
                allFilterableFields: [],
                hasActiveFilter: hasActive
            )
        }

        let candidateFields = fields.filter { field in
            guard field.kind != .image, field.kind != .secret else { return false }
            switch field.kind {
            case .select, .rating, .checkbox:
                return true
            default:
                return field.isPrimaryTitle && allDocs.count >= 6
            }
        }

        var allFieldBuckets: [FieldBuckets] = []
        for field in candidateFields {
            let buckets = store.availableIndexBuckets(for: field, in: colID)
            if buckets.count >= 2 {
                allFieldBuckets.append(FieldBuckets(field: field, buckets: buckets))
            }
        }

        // Pick at most ONE primary categorical field for inline 1-tap chips so the bar stays calm and uncluttered.
        let selectSource = allFieldBuckets.first { $0.field.kind == .select && $0.buckets.count <= 8 }
        let statusSource = allFieldBuckets.first {
            ($0.field.kind == .rating || $0.field.kind == .checkbox) && $0.buckets.count <= 6
        }
        let primarySource: FieldBuckets? = selectSource ?? statusSource

        var inlineChips: [CategoryChip] = []
        if let primarySource {
            for bucket in primarySource.buckets.prefix(5) {
                inlineChips.append(
                    CategoryChip(
                        fieldID: primarySource.field.id,
                        fieldName: primarySource.field.name,
                        bucket: bucket,
                        showsFieldPrefix: false
                    )
                )
            }
        }

        // If an overflow field or bucket is currently active, surface it inline so active filter state is never hidden.
        if let activeIdx,
           !inlineChips.contains(where: { $0.fieldID == activeIdx.fieldID && $0.bucket == activeIdx.bucket }),
           let matchedField = fields.first(where: { $0.id == activeIdx.fieldID }) {
            let needsPrefix = matchedField.id != primarySource?.field.id
            inlineChips.insert(
                CategoryChip(
                    fieldID: matchedField.id,
                    fieldName: matchedField.name,
                    bucket: activeIdx.bucket,
                    showsFieldPrefix: needsPrefix
                ),
                at: 0
            )
        }

        return MobileResolvedQuickFilters(
            savedViews: savedViews,
            showsPinnedChip: showsPinned,
            inlineCategoryChips: inlineChips,
            allFilterableFields: allFieldBuckets,
            hasActiveFilter: hasActive
        )
    }
}

// MARK: - Horizontal Quick-Filter & Saved Views Chip Bar (iOS & iPadOS)

private final class MobileQuickFilterMemoBox {
    var key: String = ""
    var resolved: MobileResolvedQuickFilters?
}

struct MobileCollectionQuickFilterChipBar: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    var horizontalInset: CGFloat = CurioSpacing.lg
    var onRequestNewSavedView: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .subheadline) private var chipMinHeight: CGFloat = 33
    @ScaledMetric(relativeTo: .subheadline) private var chipHorizontalPad: CGFloat = 13
    @State private var filterMemo = MobileQuickFilterMemoBox()

    private func performFilterChange(_ mutation: () -> Void) {
        if reduceMotion {
            mutation()
        } else {
            withAnimation(.snappy(duration: 0.2)) {
                mutation()
            }
        }
    }

    var body: some View {
        let activeSavedViewID = store.activeSavedViewByCollectionID[collection.id]
        let isPinnedOnly = store.activePinnedOnlyCollectionIDs.contains(collection.id)
        let activeIndex = store.activeIndexFilterByCollectionID[collection.id]
        let savedViewSig = store.savedViews.filter { $0.collectionID == collection.id }.map(\.id.uuidString).joined(separator: ",")
        let filterKey = "\(collection.id.uuidString):\(store.coreStore.dataRevision):\(savedViewSig):\(activeSavedViewID?.uuidString ?? ""):\(isPinnedOnly):\(activeIndex?.fieldID.uuidString ?? ""):\(activeIndex?.bucket ?? "")"
        let resolved: MobileResolvedQuickFilters = {
            if filterMemo.key == filterKey, let cached = filterMemo.resolved {
                return cached
            }
            let built = MobileResolvedQuickFilters.resolve(store: store, collection: collection)
            filterMemo.key = filterKey
            filterMemo.resolved = built
            return built
        }()
        if resolved.shouldDisplay {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: CurioSpacing.sm) {
                    chipButton(
                        title: "All",
                        symbolName: nil,
                        isSelected: !resolved.hasActiveFilter
                    ) {
                        performFilterChange {
                            store.clearQuickFilters(in: collection.id)
                        }
                    }

                    ForEach(resolved.savedViews) { savedView in
                        let isSelected = store.activeSavedViewByCollectionID[collection.id] == savedView.id
                        chipButton(
                            title: savedView.name,
                            symbolName: "bookmark.fill",
                            isSelected: isSelected
                        ) {
                            performFilterChange {
                                store.toggleSavedView(savedView, in: collection.id)
                            }
                        }
                        .contextMenu {
                            Button(role: .destructive) {
                                store.deleteQuickSavedView(savedView.id, in: collection.id)
                            } label: {
                                Label("Delete View", systemImage: "trash")
                            }
                        }
                    }

                    if resolved.showsPinnedChip {
                        let isPinnedSelected = store.activePinnedOnlyCollectionIDs.contains(collection.id)
                        chipButton(
                            title: "Pinned",
                            symbolName: isPinnedSelected ? "pin.fill" : "pin",
                            isSelected: isPinnedSelected
                        ) {
                            performFilterChange {
                                store.togglePinnedQuickFilter(in: collection.id)
                            }
                        }
                    }

                    ForEach(resolved.inlineCategoryChips) { chip in
                        let isSelected = store.activeIndexFilterByCollectionID[collection.id]
                            == MobileActiveIndexFilter(fieldID: chip.fieldID, bucket: chip.bucket)
                        chipButton(
                            title: chip.displayTitle,
                            symbolName: nil,
                            isSelected: isSelected
                        ) {
                            performFilterChange {
                                store.toggleIndexQuickFilter(
                                    fieldID: chip.fieldID,
                                    bucket: chip.bucket,
                                    in: collection.id
                                )
                            }
                        }
                    }

                    if collection.containerKind == .collection {
                        trailingFilterMenu(resolved: resolved)
                    }
                }
                .padding(.horizontal, horizontalInset)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Quick Filters and Saved Views")
        }
    }

    private func chipButton(
        title: String,
        symbolName: String?,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let accentHex = collection.accentHex
        let baseTint = Color(hex: accentHex)
        let selectedFg = Color.curioAccessibleForeground(hex: accentHex, colorScheme: colorScheme)

        return Button(action: action) {
            HStack(spacing: CurioSpacing.xs + 1) {
                if let symbolName {
                    Image(systemName: symbolName)
                        .font(.caption.weight(.semibold))
                        .imageScale(.small)
                }
                Text(title)
                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? selectedFg : Color.primary.opacity(0.84))
            .padding(.horizontal, chipHorizontalPad)
            .frame(minHeight: chipMinHeight)
            .background {
                Capsule(style: .continuous)
                    .fill(
                        isSelected
                            ? baseTint.opacity(colorScheme == .dark ? 0.24 : 0.14)
                            : Color(.secondarySystemGroupedBackground)
                    )
            }
            .overlay {
                Capsule(style: .continuous)
                    .strokeBorder(
                        isSelected
                            ? baseTint.opacity(colorScheme == .dark ? 0.48 : 0.32)
                            : Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08),
                        lineWidth: 0.75
                    )
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func trailingFilterMenu(resolved: MobileResolvedQuickFilters) -> some View {
        Menu {
            if resolved.hasActiveFilter {
                Button {
                    performFilterChange {
                        store.clearQuickFilters(in: collection.id)
                    }
                } label: {
                    Label("Show All", systemImage: "xmark.circle")
                }
                Divider()
            }

            if !resolved.allFilterableFields.isEmpty {
                Section("Filter by Field") {
                    ForEach(resolved.allFilterableFields) { pair in
                        Menu(pair.field.name) {
                            ForEach(pair.buckets, id: \.self) { bucket in
                                let isActive = store.activeIndexFilterByCollectionID[collection.id]
                                    == MobileActiveIndexFilter(fieldID: pair.field.id, bucket: bucket)
                                Button {
                                    performFilterChange {
                                        store.toggleIndexQuickFilter(
                                            fieldID: pair.field.id,
                                            bucket: bucket,
                                            in: collection.id
                                        )
                                    }
                                } label: {
                                    if isActive {
                                        Label(bucket, systemImage: "checkmark")
                                    } else {
                                        Text(bucket)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Section("Saved Views") {
                Button {
                    onRequestNewSavedView()
                } label: {
                    Label("New Saved View…", systemImage: "plus")
                }
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(minWidth: chipMinHeight, minHeight: chipMinHeight)
                .background {
                    Capsule(style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                }
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(
                            Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08),
                            lineWidth: 0.75
                        )
                }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("More Filters and Saved Views")
    }
}

// MARK: - InsetGrouped List Section Wrapper

struct MobileCollectionQuickFilterListSection: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    var onRequestNewSavedView: () -> Void

    var body: some View {
        let resolved = MobileResolvedQuickFilters.resolve(store: store, collection: collection)
        if resolved.shouldDisplay {
            Section {
                MobileCollectionQuickFilterChipBar(
                    store: store,
                    collection: collection,
                    horizontalInset: 20,
                    onRequestNewSavedView: onRequestNewSavedView
                )
            }
            .listRowInsets(EdgeInsets(top: 0, leading: -20, bottom: 2, trailing: -20))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
    }
}

// MARK: - Minimalist Native iOS New Saved View Sheet

struct MobileNewSavedViewSheet: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    var activeSortFieldID: UUID?
    var sortAscending: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var viewName: String = ""
    @State private var selectedFieldID: UUID?
    @State private var filterOperator: FilterOperator = .equals
    @State private var filterValue: String = ""
    @State private var includeFilterRule: Bool = false

    var body: some View {
        let fields = store.fields(for: collection.id).filter {
            $0.kind != .image && $0.kind != .secret
        }

        NavigationStack {
            Form {
                Section("View Name") {
                    TextField("e.g. Monthly Active", text: $viewName)
                }

                if !fields.isEmpty {
                    Section("Optional Filter") {
                        Toggle("Filter by Field", isOn: $includeFilterRule)

                        if includeFilterRule {
                            Picker("Field", selection: $selectedFieldID) {
                                ForEach(fields) { field in
                                    Text(field.name).tag(UUID?.some(field.id))
                                }
                            }

                            Picker("Condition", selection: $filterOperator) {
                                Text("Equals").tag(FilterOperator.equals)
                                Text("Contains").tag(FilterOperator.contains)
                                Text("Is Not").tag(FilterOperator.notEquals)
                                Text("Not Empty").tag(FilterOperator.isNotEmpty)
                            }

                            if filterOperator.requiresQueryOperand {
                                if let field = fields.first(where: { $0.id == selectedFieldID }),
                                   field.kind == .select {
                                    let optionLabels = store.resolvedSelectOptionLabels(for: field)
                                    if !optionLabels.isEmpty {
                                        Picker("Value", selection: $filterValue) {
                                            ForEach(optionLabels, id: \.self) { opt in
                                                Text(opt).tag(opt)
                                            }
                                        }
                                    } else {
                                        TextField("Value", text: $filterValue)
                                    }
                                } else {
                                    TextField("Value", text: $filterValue)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("New Saved View")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let trimmed = viewName.trimmingCharacters(in: .whitespacesAndNewlines)
                        let resolvedName = trimmed.isEmpty ? "Saved View" : trimmed
                        var rules: [FilterRule] = []
                        if includeFilterRule, let fieldID = selectedFieldID {
                            rules.append(
                                FilterRule(
                                    fieldID: fieldID,
                                    op: filterOperator,
                                    operand: filterOperator.requiresQueryOperand ? filterValue : ""
                                )
                            )
                        }
                        let layout: ViewLayoutMode = {
                            switch store.inlineMode(for: collection.id) {
                            case .gallery: return .grid
                            case .kanban: return .kanban
                            case .calendar: return .calendar
                            case .dashboard: return .charts
                            case .list, .table: return .table
                            }
                        }()
                        let saved = SavedViewDefinition(
                            collectionID: collection.id,
                            name: resolvedName,
                            layout: layout,
                            sortFieldID: activeSortFieldID,
                            sortAscending: sortAscending,
                            matchAllFilters: true,
                            filters: rules
                        )
                        store.saveQuickSavedView(saved)
                        dismiss()
                    }
                }
            }
            .onAppear {
                if let activeIdx = store.activeIndexFilterByCollectionID[collection.id] {
                    includeFilterRule = true
                    selectedFieldID = activeIdx.fieldID
                    filterOperator = .equals
                    filterValue = activeIdx.bucket
                    if viewName.isEmpty {
                        viewName = activeIdx.bucket
                    }
                } else {
                    selectedFieldID = fields.first(where: { $0.kind == .select })?.id ?? fields.first?.id
                    if let field = fields.first(where: { $0.id == selectedFieldID }),
                       let firstOpt = store.resolvedSelectOptionLabels(for: field).first {
                        filterValue = firstOpt
                    }
                }
            }
        }
    }
}

#if DEBUG
@MainActor
private func makeMobileQuickFilterPreview() -> (MobileWorkspaceStore, CollectionSchema) {
    let previewDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("CurioMobileQuickFilterPreview-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: previewDir, withIntermediateDirectories: true)
    let store = (try? MobileWorkspaceStore(storageRootURL: previewDir, secretStore: InMemorySecretStore()))
        ?? MobileWorkspaceStore.shared

    let subs = store.createCollection(
        blueprint: BuiltInTemplates.subscriptionsTemplate,
        name: "Subscriptions",
        iconName: "creditcard",
        accentHex: "#007AFF",
        parentID: nil,
        isLocked: false,
        localOnly: false,
        autoFillEnabled: false,
        catalogCategory: .generalWiki,
        groupingMode: .dividers,
        itemSingularName: "Subscription",
        itemPluralName: "Subscriptions"
    ) ?? CollectionSchema(name: "Subscriptions", iconName: "creditcard")

    _ = store.createCollection(
        blueprint: BuiltInTemplates.subscriptionsTemplate,
        name: "Creative Tools",
        iconName: "sparkles",
        accentHex: "#5856D6",
        parentID: subs.id,
        isLocked: false,
        localOnly: false,
        autoFillEnabled: false,
        catalogCategory: .generalWiki,
        groupingMode: .dividers
    )

    let fields = store.fields(for: subs.id)
    let serviceField = fields.first { $0.name == "Service" }
    let amountField = fields.first { $0.name == "Amount" }
    let durationField = fields.first { $0.name == "Duration" }
    let yearlyField = fields.first { $0.name == "Yearly expense" }

    let sampleRows: [(String, Double, String, Bool)] = [
        ("Apple One Premier", 37.95, "Month", true),
        ("Linear Workspace", 14.00, "Month", true),
        ("Raycast Pro", 96.00, "Year", false),
        ("Cloudflare Domains", 42.00, "Year", false)
    ]
    for (name, amount, period, pinned) in sampleRows {
        var doc = DocumentRecord(collectionID: subs.id, isFavorite: pinned)
        if let serviceField { doc.values[serviceField.id] = .text(name) }
        if let amountField { doc.values[amountField.id] = .decimal(amount) }
        if let durationField { doc.values[durationField.id] = .select(period) }
        _ = store.saveDocument(doc, isNew: true)
    }

    if let durationField {
        let saved = SavedViewDefinition(
            collectionID: subs.id,
            name: "Annual Renewals",
            layout: .table,
            filters: [FilterRule(fieldID: durationField.id, op: .equals, operand: "Year")]
        )
        try? store.coreStore.saveSavedView(saved)
    }

    var updated = store.collections.first(where: { $0.id == subs.id }) ?? subs
    updated.showSummaryRibbon = true
    updated.showItemCountInSummary = true
    if let yearlyField, !updated.summaryEntries.contains(where: { $0.fieldID == yearlyField.id }) {
        updated.summaryEntries.append(
            CollectionSummaryEntry(title: "Yearly Total", fieldID: yearlyField.id, function: .sum)
        )
    }
    store.updateCollection(updated)
    let resolved = store.collections.first(where: { $0.id == subs.id }) ?? updated
    return (store, resolved)
}

#Preview("iOS Saved Views & Quick-Filter Chips") {
    let (store, col) = makeMobileQuickFilterPreview()
    NavigationStack {
        MobileCollectionDetailScreen(store: store, collection: col)
    }
}
#endif
