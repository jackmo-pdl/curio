import CurioCore
import SwiftUI

// MARK: - WorkspaceStore Quick-Filter & Saved View Helpers

extension WorkspaceStore {
    public var hasActiveCollectionQuickFilter: Bool {
        selectedSavedViewID != nil
            || activeIndexFilter != nil
            || activeQuickSearchToken != nil
            || !activeFilters.isEmpty
    }

    public func clearActiveCollectionQuickFilters() {
        selectedSavedViewID = nil
        activeIndexFilter = nil
        activeQuickSearchToken = nil
        activeFilters = []
    }

    public func togglePinnedCollectionQuickFilter() {
        if activeQuickSearchToken == .pinned {
            activeQuickSearchToken = nil
        } else {
            selectedSavedViewID = nil
            activeIndexFilter = nil
            activeFilters = []
            activeQuickSearchToken = .pinned
        }
    }

    public func toggleIndexCollectionQuickFilter(fieldID: UUID, bucket: String) {
        let candidate = ActiveIndexFilter(fieldID: fieldID, bucket: bucket)
        if activeIndexFilter == candidate {
            activeIndexFilter = nil
        } else {
            selectedSavedViewID = nil
            activeQuickSearchToken = nil
            activeFilters = []
            activeIndexFilter = candidate
        }
    }

    public func toggleCollectionSavedView(_ view: SavedViewDefinition) {
        if selectedSavedViewID == view.id {
            clearActiveCollectionQuickFilters()
        } else {
            activeQuickSearchToken = nil
            applySavedView(view)
        }
    }

    public func resolvedSelectOptionLabels(for field: FieldDefinition) -> [String] {
        if let sharedID = field.configuration.sharedPicklistID,
           let shared = picklists.first(where: { $0.id == sharedID }) {
            return shared.options.map(\.name)
        }
        return field.configuration.inlineOptions.map(\.name)
    }

    public func nonEmptyIndexBuckets(for field: FieldDefinition, in collectionID: UUID) -> [String] {
        let docs = coreStore.documents(in: collectionID)
        guard !docs.isEmpty else { return [] }
        let ctx = formulaContext
        var seen = Set<String>()
        for doc in docs {
            let bucket = indexBucket(for: doc, field: field, context: ctx)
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
}

// MARK: - Minimalistic Quick-Filter Chip Resolution (macOS)

struct MacResolvedCollectionQuickFilters {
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
        store: WorkspaceStore,
        collection: CollectionSchema
    ) -> MacResolvedCollectionQuickFilters {
        let colID = collection.id
        let allDocs = store.coreStore.documents(in: colID)
        let fields = store.fieldsByCollection[colID] ?? []

        let savedViews = store.savedViews.filter { $0.collectionID == colID }
        let isPinnedActive = (store.activeQuickSearchToken == .pinned)
        let showsPinned = isPinnedActive || allDocs.contains(where: \.isFavorite)
        let activeIdx = store.activeIndexFilter
        let hasActive = store.hasActiveCollectionQuickFilter

        guard !collection.containerKind.isNoteContainer else {
            return MacResolvedCollectionQuickFilters(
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
            let buckets = store.nonEmptyIndexBuckets(for: field, in: colID)
            if buckets.count >= 2 {
                allFieldBuckets.append(FieldBuckets(field: field, buckets: buckets))
            }
        }

        // Surface at most ONE primary categorical field inline so the strip remains calm and spacious.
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

        // Keep any active overflow index filter visible as a selected pill so state is always clear.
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

        return MacResolvedCollectionQuickFilters(
            savedViews: savedViews,
            showsPinnedChip: showsPinned,
            inlineCategoryChips: inlineChips,
            allFilterableFields: allFieldBuckets,
            hasActiveFilter: hasActive
        )
    }
}

// MARK: - Minimalistic Horizontal Saved Views & Quick-Filter Chip Bar (macOS)

struct CollectionQuickFilterChipBar: View {
    @Bindable var store: WorkspaceStore
    let collection: CollectionSchema

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoveredChipID: String?

    var body: some View {
        if !store.isSearchingWorkspace && store.isCollectionUnlocked(collection) {
            let resolved = MacResolvedCollectionQuickFilters.resolve(store: store, collection: collection)
            if resolved.shouldDisplay {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: CurioSpacing.xs + 2) {
                        chipButton(
                            id: "all",
                            title: "All",
                            symbolName: nil,
                            isSelected: !resolved.hasActiveFilter
                        ) {
                            CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                store.clearActiveCollectionQuickFilters()
                            }
                        }

                        ForEach(resolved.savedViews) { savedView in
                            let isSelected = (store.selectedSavedViewID == savedView.id)
                            chipButton(
                                id: "view-\(savedView.id.uuidString)",
                                title: savedView.name,
                                symbolName: "bookmark.fill",
                                isSelected: isSelected
                            ) {
                                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                    store.toggleCollectionSavedView(savedView)
                                }
                            }
                            .contextMenu {
                                Button(role: .destructive) {
                                    store.deleteSavedView(savedView.id)
                                } label: {
                                    Label("Delete View", systemImage: "trash")
                                }
                            }
                        }

                        if resolved.showsPinnedChip {
                            let isPinnedSelected = (store.activeQuickSearchToken == .pinned)
                            chipButton(
                                id: "pinned",
                                title: "Pinned",
                                symbolName: isPinnedSelected ? "pin.fill" : "pin",
                                isSelected: isPinnedSelected
                            ) {
                                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                    store.togglePinnedCollectionQuickFilter()
                                }
                            }
                        }

                        ForEach(resolved.inlineCategoryChips) { chip in
                            let isSelected = (store.activeIndexFilter == ActiveIndexFilter(fieldID: chip.fieldID, bucket: chip.bucket))
                            chipButton(
                                id: "cat-\(chip.id)",
                                title: chip.displayTitle,
                                symbolName: nil,
                                isSelected: isSelected
                            ) {
                                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                    store.toggleIndexCollectionQuickFilter(
                                        fieldID: chip.fieldID,
                                        bucket: chip.bucket
                                    )
                                }
                            }
                        }

                        if let activeToken = store.activeQuickSearchToken, activeToken != .pinned {
                            chipButton(
                                id: "token-\(activeToken.id)",
                                title: activeToken.rawValue,
                                symbolName: activeToken.symbolName,
                                isSelected: true
                            ) {
                                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                    store.activeQuickSearchToken = nil
                                }
                            }
                        }

                        if collection.containerKind == .collection {
                            trailingFilterMenu(resolved: resolved)
                        }
                    }
                    .padding(.vertical, 1)
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Quick Filters and Saved Views")
            }
        }
    }

    private func chipButton(
        id: String,
        title: String,
        symbolName: String?,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let isHovered = (hoveredChipID == id)
        let accentHex = collection.accentHex
        let baseTint = Color(hex: accentHex)
        let selectedFg = Color.curioAccessibleForeground(hex: accentHex, colorScheme: colorScheme)

        let fillStyle: Color = {
            if isSelected {
                return baseTint.opacity(colorScheme == .dark ? 0.24 : 0.14)
            }
            if isHovered {
                return Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.065)
            }
            return Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.038)
        }()

        let borderStyle: Color = {
            if isSelected {
                return baseTint.opacity(colorScheme == .dark ? 0.48 : 0.32)
            }
            return Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08)
        }()

        return Button(action: action) {
            HStack(spacing: CurioSpacing.xxs + 1) {
                if let symbolName {
                    Image(systemName: symbolName)
                        .font(CurioTypography.badge)
                        .imageScale(.small)
                }
                Text(title)
                    .font(isSelected ? CurioTypography.secondaryMetaMedium : CurioTypography.secondaryMeta)
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? selectedFg : Color.primary.opacity(0.84))
            .padding(.horizontal, CurioSpacing.sm + 3)
            .frame(minHeight: 28)
            .background {
                Capsule(style: .continuous)
                    .fill(fillStyle)
            }
            .overlay {
                Capsule(style: .continuous)
                    .strokeBorder(borderStyle, lineWidth: 0.75)
            }
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredChipID = hovering ? id : (hoveredChipID == id ? nil : hoveredChipID)
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func trailingFilterMenu(resolved: MacResolvedCollectionQuickFilters) -> some View {
        ZStack {
            Image(systemName: "line.3.horizontal.decrease")
                .font(CurioTypography.secondaryMetaMedium)
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .background {
                    Capsule(style: .continuous)
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.038))
                }
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(
                            Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08),
                            lineWidth: 0.75
                        )
                }
                .allowsHitTesting(false)

            Menu {
            if resolved.hasActiveFilter {
                Button {
                    CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                        store.clearActiveCollectionQuickFilters()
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
                                let isActive = (store.activeIndexFilter == ActiveIndexFilter(fieldID: pair.field.id, bucket: bucket))
                                Button {
                                    CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                        store.toggleIndexCollectionQuickFilter(
                                            fieldID: pair.field.id,
                                            bucket: bucket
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
                if let idxFilter = store.activeIndexFilter {
                    Button {
                        let view = SavedViewDefinition(
                            collectionID: collection.id,
                            name: idxFilter.bucket,
                            layout: store.activeLayout,
                            kanbanFieldID: store.activeKanbanFieldID,
                            sortFieldID: store.activeSortFieldID,
                            sortAscending: store.sortAscending,
                            matchAllFilters: true,
                            filters: [FilterRule(fieldID: idxFilter.fieldID, op: .equals, operand: idxFilter.bucket)]
                        )
                        store.saveSmartView(view)
                    } label: {
                        Label("Save \"\(idxFilter.bucket)\" as View", systemImage: "bookmark")
                    }
                }

                Button {
                    store.showNewViewSheet = true
                } label: {
                    Label("New Saved View…", systemImage: "plus")
                }
            }
            } label: {
                Image(nsImage: CurioHitTargetImage.transparent(width: 28, height: 28))
                    .frame(width: 28, height: 28)
                    .contentShape(Capsule(style: .continuous))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 28, height: 28)
            .accessibilityLabel("More Filters and Saved Views")
        }
        .frame(width: 28, height: 28)
        .fixedSize()
        .help("More Filters and Saved Views")
    }
}

#if DEBUG
@MainActor
private func makeMacQuickFilterPreviewStore() -> WorkspaceStore {
    let previewDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("CurioMacQuickFilterPreview-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: previewDir, withIntermediateDirectories: true)
    let store = (try? WorkspaceStore(storageRootURL: previewDir, secretStore: InMemorySecretStore()))
        ?? CurioAppEnvironment.shared.store

    if let subs = store.createCollectionFromTemplate(
        BuiltInTemplates.subscriptionsTemplate,
        customName: "Subscriptions",
        iconName: "creditcard",
        accentHex: "#007AFF",
        itemSingularName: "Subscription",
        itemPluralName: "Subscriptions"
    ) {
        _ = store.createCollectionFromTemplate(
            BuiltInTemplates.subscriptionsTemplate,
            customName: "Creative Tools",
            iconName: "sparkles",
            accentHex: "#5856D6",
            parentID: subs.id
        )
        _ = store.createCollectionFromTemplate(
            BuiltInTemplates.subscriptionsTemplate,
            customName: "Cloud & Hosting",
            iconName: "globe",
            accentHex: "#00C7BE",
            parentID: subs.id
        )

        let fields = store.fieldsByCollection[subs.id] ?? []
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
            store.beginNewDocumentSheet(in: subs.id)
            if var session = store.documentEditorSession {
                session.draftDocument.isFavorite = pinned
                if let serviceField { session.draftDocument.values[serviceField.id] = .text(name) }
                if let amountField { session.draftDocument.values[amountField.id] = .decimal(amount) }
                if let durationField { session.draftDocument.values[durationField.id] = .select(period) }
                store.commitDocumentEditorSession(session)
            }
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

        if var refreshed = store.collections.first(where: { $0.id == subs.id }) {
            refreshed.showSummaryRibbon = true
            refreshed.showItemCountInSummary = true
            if let yearlyField, !refreshed.summaryEntries.contains(where: { $0.fieldID == yearlyField.id }) {
                refreshed.summaryEntries.append(
                    CollectionSummaryEntry(title: "Yearly Total", fieldID: yearlyField.id, function: .sum)
                )
            }
            store.updateCollection(refreshed)
        }

        store.selectCollection(subs.id)
        if let durationField {
            store.toggleIndexCollectionQuickFilter(fieldID: durationField.id, bucket: "Month")
        }
        store.closeActiveDocument()
    }
    return store
}

#Preview("macOS Saved Views & Quick-Filter Chips") {
    let store = makeMacQuickFilterPreviewStore()
    MainWorkspaceView(
        store: store,
        initialExpandedParentIDs: Set(store.collections.compactMap(\.parentID))
    )
    .frame(width: 1020, height: 680)
}
#endif
