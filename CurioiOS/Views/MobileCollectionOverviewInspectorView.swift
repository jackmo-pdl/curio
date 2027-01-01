import CurioCore
import SwiftUI

// MARK: - Minimalistic Collection Overview Inspector (iPadOS Split Detail & iOS Sheet)

struct MobileCollectionCategoryBucketCount: Identifiable, Equatable {
    let bucket: String
    let count: Int
    let fraction: Double
    let isActiveFilter: Bool

    var id: String { bucket }
}

struct MobileResolvedCollectionOverview {
    let totalCount: Int
    let pinnedItems: [DocumentRecord]
    let recentItems: [DocumentRecord]
    let primaryBreakdownField: FieldDefinition?
    let breakdownBuckets: [MobileCollectionCategoryBucketCount]
    let fieldCount: Int
    let savedViewCount: Int
    let subcollectionCount: Int

    @MainActor
    static func resolve(for collection: CollectionSchema, in store: MobileWorkspaceStore) -> MobileResolvedCollectionOverview {
        let allDocs = store.documents(in: collection.id)
        let fields = store.fields(for: collection.id)
        let savedViews = store.savedViews.filter { $0.collectionID == collection.id }
        let subcollections = store.subcollections(of: collection.id)

        let pinned = allDocs
            .filter(\.isFavorite)
            .sorted { $0.updatedAt > $1.updatedAt }
        let recent = allDocs
            .sorted { $0.updatedAt > $1.updatedAt }

        var chosenField: FieldDefinition?
        var bucketCounts: [MobileCollectionCategoryBucketCount] = []

        if !collection.containerKind.isNoteContainer && !allDocs.isEmpty {
            let candidateFields = fields
                .sorted { $0.sortOrder < $1.sortOrder }
                .filter { field in
                    switch field.kind {
                    case .select, .checkbox:
                        return true
                    case .text:
                        return field.name.localizedCaseInsensitiveContains("category")
                            || field.name.localizedCaseInsensitiveContains("status")
                            || field.name.localizedCaseInsensitiveContains("type")
                    default:
                        return false
                    }
                }

            let activeIdx = store.activeIndexFilterByCollectionID[collection.id]
            for field in candidateFields {
                let orderedBuckets = store.availableIndexBuckets(for: field, in: collection.id)
                guard orderedBuckets.count >= 2 || (activeIdx?.fieldID == field.id && !orderedBuckets.isEmpty) else {
                    continue
                }
                var tally: [String: Int] = [:]
                for doc in allDocs {
                    let b = store.indexBucket(for: doc, field: field)
                    if b != "Empty" {
                        tally[b, default: 0] += 1
                    }
                }
                let denom = Double(max(1, allDocs.count))
                let ranked = orderedBuckets
                    .compactMap { b -> (String, Int)? in
                        guard let c = tally[b], c > 0 else { return nil }
                        return (b, c)
                    }
                    .sorted { lhs, rhs in
                        if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
                        return lhs.0.localizedStandardCompare(rhs.0) == .orderedAscending
                    }
                    .prefix(5)

                if !ranked.isEmpty {
                    chosenField = field
                    bucketCounts = ranked.map { pair in
                        MobileCollectionCategoryBucketCount(
                            bucket: pair.0,
                            count: pair.1,
                            fraction: min(1.0, max(0.06, Double(pair.1) / denom)),
                            isActiveFilter: activeIdx == MobileActiveIndexFilter(fieldID: field.id, bucket: pair.0)
                        )
                    }
                    break
                }
            }
        }

        return MobileResolvedCollectionOverview(
            totalCount: allDocs.count,
            pinnedItems: Array(pinned.prefix(3)),
            recentItems: Array(recent.prefix(3)),
            primaryBreakdownField: chosenField,
            breakdownBuckets: bucketCounts,
            fieldCount: fields.count,
            savedViewCount: savedViews.count,
            subcollectionCount: subcollections.count
        )
    }
}

/// Calm, minimalist Apple HIG right-hand Inspector shown in iPad 3-column split view when no document is selected.
struct MobileCollectionOverviewInspectorView: View {
    @Bindable var store: MobileWorkspaceStore
    var onNewDocument: ((CollectionSchema) -> Void)?
    var onOpenFields: ((CollectionSchema) -> Void)?
    var onEditCollection: ((CollectionSchema) -> Void)?
    var onSelectDocument: ((DocumentRecord) -> Void)?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title3) private var headerIconSize: CGFloat = 32

    var body: some View {
        if store.selectedTab == 1 {
            pinnedWorkspaceOverview
                .navigationTitle("Pinned")
                .navigationBarTitleDisplayMode(.inline)
        } else if let col = store.activeCollection, store.isCollectionAccessible(col) {
            collectionOverviewList(for: col)
                .navigationTitle("Overview")
                .navigationBarTitleDisplayMode(.inline)
        } else {
            let isNoteCol = store.activeCollection?.containerKind.isNoteContainer == true
            ContentUnavailableView {
                Label(
                    isNoteCol ? "Select a Note" : "Select a Collection",
                    systemImage: isNoteCol ? "note.text" : "folder"
                )
            } description: {
                Text(
                    store.activeCollection?.isLocked == true
                        ? "Unlock this collection to browse its overview and items."
                        : "Choose a collection in the sidebar to see its overview."
                )
            }
            .navigationTitle(store.activeCollection?.name ?? "Collections")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: - Collection Overview List

    private func collectionOverviewList(for col: CollectionSchema) -> some View {
        let overview = MobileResolvedCollectionOverview.resolve(for: col, in: store)
        let fields = store.fields(for: col.id)
        let accessibleAccent = Color.curioAccessibleForeground(hex: col.accentHex, colorScheme: colorScheme)
        let isNoteContainer = col.containerKind.isNoteContainer

        return List {
            Section {
                VStack(alignment: .leading, spacing: CurioSpacing.sm + 2) {
                    HStack(spacing: CurioSpacing.sm) {
                        if col.showsIcon && !col.iconName.isEmpty {
                            CurioMobileBadgeIcon(
                                systemName: CurioCollectionIcons.outlineName(for: col.iconName),
                                colorHex: col.accentHex,
                                size: min(max(headerIconSize, 28), 44)
                            )
                            .symbolVariant(.none)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(col.name)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(2)

                            Text(col.formattedItemCount(overview.totalCount))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }

                        Spacer(minLength: 0)
                    }

                    if onNewDocument != nil || onOpenFields != nil || onEditCollection != nil {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: CurioSpacing.xs + 2) {
                                overviewQuickActionButtons(for: col, isNoteContainer: isNoteContainer)
                                Spacer(minLength: 0)
                            }
                            VStack(alignment: .leading, spacing: CurioSpacing.xs) {
                                overviewQuickActionButtons(for: col, isNoteContainer: isNoteContainer)
                            }
                        }
                    }
                }
                .padding(.vertical, CurioSpacing.xxs)
            }

            if let breakdownField = overview.primaryBreakdownField,
               !overview.breakdownBuckets.isEmpty {
                let hasActiveOnField = (store.activeIndexFilterByCollectionID[col.id]?.fieldID == breakdownField.id)

                Section {
                    ForEach(overview.breakdownBuckets) { item in
                        Button {
                            CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                                store.toggleIndexQuickFilter(
                                    fieldID: breakdownField.id,
                                    bucket: item.bucket,
                                    in: col.id
                                )
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: CurioSpacing.xs) {
                                    Text(item.bucket)
                                        .font(item.isActiveFilter ? .body.weight(.semibold) : .body)
                                        .foregroundStyle(item.isActiveFilter ? accessibleAccent : .primary)
                                        .lineLimit(1)

                                    Spacer(minLength: CurioSpacing.xs)

                                    Text("\(item.count)")
                                        .font(.subheadline)
                                        .monospacedDigit()
                                        .foregroundStyle(item.isActiveFilter ? accessibleAccent : .secondary)
                                }

                                ProgressView(value: item.fraction)
                                    .progressViewStyle(.linear)
                                    .tint(accessibleAccent.opacity(item.isActiveFilter ? 0.95 : 0.65))
                            }
                            .frame(minHeight: 40)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(CurioMobileInteractiveRowButtonStyle())
                        .listRowBackground(
                            item.isActiveFilter
                                ? Color(hex: col.accentHex).opacity(colorScheme == .dark ? 0.18 : 0.10)
                                : Color(.secondarySystemGroupedBackground)
                        )
                        .accessibilityLabel("\(breakdownField.name) \(item.bucket), \(col.formattedItemCount(item.count))")
                        .accessibilityAddTraits(item.isActiveFilter ? .isSelected : [])
                    }
                } header: {
                    HStack {
                        Text("By \(breakdownField.name)")
                        Spacer()
                        if hasActiveOnField {
                            Button("Show All") {
                                CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                                    store.clearQuickFilters(in: col.id)
                                }
                            }
                            .font(.footnote.weight(.medium))
                            .textCase(nil)
                        }
                    }
                }
            }

            let spotlightDocs = !overview.pinnedItems.isEmpty ? overview.pinnedItems : overview.recentItems
            let spotlightTitle = !overview.pinnedItems.isEmpty ? "Pinned" : "Recent Activity"
            if !spotlightDocs.isEmpty {
                Section(spotlightTitle) {
                    ForEach(spotlightDocs) { doc in
                        Button {
                            CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                                if let onSelectDocument {
                                    onSelectDocument(doc)
                                } else {
                                    store.selectedDocumentID = doc.id
                                }
                            }
                        } label: {
                            HStack(spacing: CurioSpacing.xs + 2) {
                                Text(doc.primaryTitle(fields: fields))
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                if doc.isFavorite {
                                    Image(systemName: "pin.fill")
                                        .font(.caption2)
                                        .foregroundStyle(
                                            Color.curioAccessibleForeground(
                                                hex: CurioSemanticAccentHex.pinned,
                                                colorScheme: colorScheme
                                            )
                                        )
                                        .accessibilityHidden(true)
                                }

                                Spacer(minLength: CurioSpacing.xs)

                                Text(doc.updatedAt.formatted(.relative(presentation: .named)))
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)

                                CurioAppleDisclosureChevron()
                            }
                            .frame(minHeight: 40)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(CurioMobileInteractiveRowButtonStyle())
                    }
                }
            }

            Section("Overview") {
                if !isNoteContainer {
                    LabeledContent("Fields", value: "\(overview.fieldCount) \(overview.fieldCount == 1 ? "field" : "fields")")
                }
                if overview.savedViewCount > 0 {
                    LabeledContent("Saved Views", value: "\(overview.savedViewCount) \(overview.savedViewCount == 1 ? "view" : "views")")
                }
                if overview.subcollectionCount > 0 {
                    LabeledContent("Subcollections", value: "\(overview.subcollectionCount)")
                }
                if col.isLocked {
                    LabeledContent("Protection", value: "Unlocked Vault")
                }
                if col.localOnly {
                    LabeledContent("Sync", value: "This Device Only")
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    @ViewBuilder
    private func overviewQuickActionButtons(for col: CollectionSchema, isNoteContainer: Bool) -> some View {
        if let onNewDocument {
            CurioMobileActionPill(
                title: "New",
                systemImage: isNoteContainer ? "square.and.pencil" : "plus",
                style: .prominent(accentHex: col.accentHex)
            ) {
                onNewDocument(col)
            }
        }

        if !isNoteContainer, let onOpenFields {
            CurioMobileActionPill(
                title: "Fields",
                systemImage: "slider.horizontal.3",
                style: .cardSecondary
            ) {
                onOpenFields(col)
            }
        }

        if let onEditCollection {
            CurioMobileActionPill(
                title: "Edit",
                systemImage: "pencil",
                style: .cardSecondary
            ) {
                onEditCollection(col)
            }
        }
    }

    // MARK: - Pinned Workspace Overview (iPad Tab 1)

    private var pinnedWorkspaceOverview: some View {
        let pinnedDocs = store.pinnedDocuments

        return List {
            Section {
                HStack(spacing: CurioSpacing.sm) {
                    CurioMobileBadgeIcon(
                        systemName: "pin",
                        colorHex: CurioSemanticAccentHex.pinned,
                        size: min(max(headerIconSize, 28), 44)
                    )
                    .symbolVariant(.none)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Pinned")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text("\(pinnedDocs.count) \(pinnedDocs.count == 1 ? "pinned item" : "pinned items")")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                .padding(.vertical, CurioSpacing.xxs)
            }

            if !pinnedDocs.isEmpty {
                Section("Recently Updated") {
                    ForEach(Array(pinnedDocs.sorted { $0.updatedAt > $1.updatedAt }.prefix(4))) { doc in
                        let docFields = store.fields(for: doc.collectionID)
                        Button {
                            CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                                store.selectedCollectionID = doc.collectionID
                                store.selectedDocumentID = doc.id
                            }
                        } label: {
                            HStack(spacing: CurioSpacing.xs + 2) {
                                Text(doc.primaryTitle(fields: docFields))
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Spacer(minLength: CurioSpacing.xs)
                                Text(doc.updatedAt.formatted(.relative(presentation: .named)))
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                CurioAppleDisclosureChevron()
                            }
                            .frame(minHeight: 40)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(CurioMobileInteractiveRowButtonStyle())
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }
}

/// Compact iPhone sheet presentation for viewing a collection's interactive overview.
struct MobileCollectionOverviewSheet: View {
    @Bindable var store: MobileWorkspaceStore
    let collectionID: UUID
    var onSelectDocument: ((DocumentRecord) -> Void)?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            MobileCollectionOverviewInspectorView(
                store: store,
                onSelectDocument: { doc in
                    dismiss()
                    onSelectDocument?(doc)
                }
            )
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear {
            if store.selectedCollectionID != collectionID {
                store.selectedCollectionID = collectionID
            }
        }
    }
}

#if DEBUG
@MainActor
private func makeMobileOverviewPreviewStore() -> (MobileWorkspaceStore, CollectionSchema) {
    let previewDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("CurioMobileOverviewPreview-\(UUID().uuidString)", isDirectory: true)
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
    _ = store.createCollection(
        blueprint: BuiltInTemplates.subscriptionsTemplate,
        name: "Cloud & Hosting",
        iconName: "globe",
        accentHex: "#00C7BE",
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
        store.saveQuickSavedView(saved)
        store.clearQuickFilters(in: subs.id)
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

    store.selectedTab = 0
    store.selectedCollectionID = subs.id
    store.selectedDocumentID = nil
    return (store, store.collections.first(where: { $0.id == subs.id }) ?? subs)
}

#Preview("iOS Collection Overview Inspector") {
    let (store, _) = makeMobileOverviewPreviewStore()
    NavigationStack {
        MobileCollectionOverviewInspectorView(
            store: store,
            onNewDocument: { _ in },
            onOpenFields: { _ in },
            onEditCollection: { _ in }
        )
    }
}

#Preview("iPhone Bare-Icon Subcollections") {
    let (store, subs) = makeMobileOverviewPreviewStore()
    NavigationStack {
        MobileCollectionDetailScreen(
            store: store,
            collection: subs,
            isSplitViewContentColumn: false
        )
    }
}
#endif
