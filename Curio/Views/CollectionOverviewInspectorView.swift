import CurioCore
import SwiftUI

// MARK: - Minimalistic Collection Overview Inspector (macOS)

struct MacCollectionCategoryBucketCount: Identifiable, Equatable {
    let bucket: String
    let count: Int
    let fraction: Double
    let isActiveFilter: Bool

    var id: String { bucket }
}

struct MacResolvedCollectionOverview {
    let totalCount: Int
    let visibleCount: Int
    let pinnedItems: [DocumentRecord]
    let recentItems: [DocumentRecord]
    let primaryBreakdownField: FieldDefinition?
    let breakdownBuckets: [MacCollectionCategoryBucketCount]
    let fieldCount: Int
    let savedViewCount: Int
    let subcollectionCount: Int

    @MainActor
    static func resolve(for collection: CollectionSchema, in store: WorkspaceStore) -> MacResolvedCollectionOverview {
        let allDocs = store.coreStore.documents(in: collection.id)
        let visibleDocs = store.visibleDocuments
        let fields = store.fieldsByCollection[collection.id] ?? []
        let savedViews = store.savedViews.filter { $0.collectionID == collection.id }
        let subcollections = store.childCollections(of: collection.id)

        let pinned = allDocs
            .filter(\.isFavorite)
            .sorted { $0.updatedAt > $1.updatedAt }
        let recent = allDocs
            .sorted { $0.updatedAt > $1.updatedAt }

        var chosenField: FieldDefinition?
        var bucketCounts: [MacCollectionCategoryBucketCount] = []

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

            let ctx = store.formulaContext
            for field in candidateFields {
                let orderedBuckets = store.nonEmptyIndexBuckets(for: field, in: collection.id)
                guard orderedBuckets.count >= 2 || (store.activeIndexFilter?.fieldID == field.id && !orderedBuckets.isEmpty) else {
                    continue
                }
                var tally: [String: Int] = [:]
                for doc in allDocs {
                    let b = store.indexBucket(for: doc, field: field, context: ctx)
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
                        MacCollectionCategoryBucketCount(
                            bucket: pair.0,
                            count: pair.1,
                            fraction: min(1.0, max(0.06, Double(pair.1) / denom)),
                            isActiveFilter: store.activeIndexFilter == ActiveIndexFilter(fieldID: field.id, bucket: pair.0)
                        )
                    }
                    break
                }
            }
        }

        return MacResolvedCollectionOverview(
            totalCount: allDocs.count,
            visibleCount: visibleDocs.count,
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

/// Calm, minimalist Apple HIG right-hand Inspector shown when no document is selected.
struct CollectionOverviewInspectorView: View {
    @Bindable var store: WorkspaceStore

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hoveredBucketID: String?
    @State private var hoveredDocID: UUID?

    var body: some View {
        if store.showingFavoritesOnly {
            pinnedOverviewBody
        } else if let col = store.activeCollection, store.isCollectionUnlocked(col) {
            collectionOverviewBody(for: col)
        } else {
            calmFallbackPlaceholder
        }
    }

    // MARK: - Collection Overview Body

    private func collectionOverviewBody(for col: CollectionSchema) -> some View {
        let overview = MacResolvedCollectionOverview.resolve(for: col, in: store)
        let fields = store.fieldsByCollection[col.id] ?? []
        let accent = Color(hex: col.accentHex)
        let accessibleAccent = Color.curioAccessibleForeground(hex: col.accentHex, colorScheme: colorScheme)
        let isNoteContainer = col.containerKind.isNoteContainer

        return ScrollView {
            CurioResponsiveDetailInsetLayout {
                VStack(alignment: .leading, spacing: CurioSpacing.md + 2) {
                    identityHeaderSection(
                        for: col,
                        overview: overview,
                        accessibleAccent: accessibleAccent,
                        isNoteContainer: isNoteContainer
                    )

                    if let breakdownField = overview.primaryBreakdownField,
                       !overview.breakdownBuckets.isEmpty {
                        categoryBreakdownCard(
                            collection: col,
                            field: breakdownField,
                            buckets: overview.breakdownBuckets,
                            accent: accent,
                            accessibleAccent: accessibleAccent
                        )
                    }

                    let spotlightDocs = !overview.pinnedItems.isEmpty ? overview.pinnedItems : overview.recentItems
                    let spotlightTitle = !overview.pinnedItems.isEmpty ? "Pinned" : "Recent Activity"
                    if !spotlightDocs.isEmpty {
                        spotlightItemsCard(
                            title: spotlightTitle,
                            documents: spotlightDocs,
                            fields: fields,
                            accent: accent
                        )
                    }

                    overviewMetadataCard(
                        for: col,
                        overview: overview,
                        isNoteContainer: isNoteContainer
                    )
                }
                .frame(maxWidth: 520, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, CurioSpacing.sm)
                .padding(.bottom, CurioSpacing.xl)
            }
        }
    }

    // MARK: - Identity Header

    @ViewBuilder
    private func identityHeaderSection(
        for col: CollectionSchema,
        overview: MacResolvedCollectionOverview,
        accessibleAccent: Color,
        isNoteContainer: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: CurioSpacing.sm) {
            HStack(alignment: .center, spacing: CurioSpacing.xs + 2) {
                if col.showsIcon && !col.iconName.isEmpty {
                    Image(systemName: CurioCollectionIcons.outlineName(for: col.iconName))
                        .symbolVariant(.none)
                        .font(CurioTypography.featureIcon)
                        .foregroundStyle(accessibleAccent)
                        .frame(width: 24, height: 24)
                        .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(col.name)
                        .font(CurioTypography.titleHeading)
                        .foregroundStyle(.primary)
                        .lineLimit(2)

                    Text(resolvedCountSubtitle(for: col, overview: overview))
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Spacer(minLength: 0)
            }

            HStack(spacing: CurioSpacing.xs) {
                Button {
                    CurioFocusHelper.resignActiveTextInput()
                    if isNoteContainer {
                        _ = store.createAndSelectNewNote(in: col.id)
                    } else {
                        store.beginNewDocumentSheet(in: col.id)
                    }
                } label: {
                    Label("New", systemImage: isNoteContainer ? "square.and.pencil" : "plus")
                        .font(CurioTypography.secondaryMetaMedium)
                        .lineLimit(1)
                }
                .curioGlassButton(prominent: true)
                .controlSize(.small)
                .fixedSize(horizontal: true, vertical: false)

                if !isNoteContainer {
                    Button {
                        CurioFocusHelper.resignActiveTextInput()
                        store.openFieldsInEditMode = false
                        store.showSchemaDesignerSheet = true
                    } label: {
                        Label("Fields", systemImage: "slider.horizontal.3")
                            .font(CurioTypography.secondaryMetaMedium)
                            .lineLimit(1)
                    }
                    .curioGlassButton(prominent: false)
                    .controlSize(.small)
                    .fixedSize(horizontal: true, vertical: false)
                }

                Button {
                    CurioFocusHelper.resignActiveTextInput()
                    store.editingCollection = col
                } label: {
                    Label("Edit", systemImage: "pencil")
                        .font(CurioTypography.secondaryMetaMedium)
                        .lineLimit(1)
                }
                .curioGlassButton(prominent: false)
                .controlSize(.small)
                .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    private func resolvedCountSubtitle(for col: CollectionSchema, overview: MacResolvedCollectionOverview) -> String {
        if store.hasActiveCollectionQuickFilter && overview.visibleCount != overview.totalCount {
            return "\(overview.visibleCount) of \(col.formattedItemCount(overview.totalCount)) shown"
        }
        return col.formattedItemCount(overview.totalCount)
    }

    // MARK: - Interactive Category Breakdown Card

    @ViewBuilder
    private func categoryBreakdownCard(
        collection: CollectionSchema,
        field: FieldDefinition,
        buckets: [MacCollectionCategoryBucketCount],
        accent: Color,
        accessibleAccent: Color
    ) -> some View {
        let hasActiveOnField = (store.activeIndexFilter?.fieldID == field.id)

        VStack(alignment: .leading, spacing: CurioSpacing.xs) {
            HStack {
                Text("By \(field.name)")
                    .font(CurioTypography.sectionHeader)
                    .foregroundStyle(.secondary)

                Spacer(minLength: CurioSpacing.xs)

                if hasActiveOnField {
                    Button("Show All") {
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            store.clearActiveCollectionQuickFilters()
                        }
                    }
                    .buttonStyle(.plain)
                    .font(CurioTypography.secondaryMetaMedium)
                    .foregroundStyle(accessibleAccent)
                }
            }
            .padding(.horizontal, CurioSpacing.xxs)

            VStack(spacing: 2) {
                ForEach(buckets) { item in
                    let isHovered = (hoveredBucketID == item.id)
                    Button {
                        CurioFocusHelper.resignActiveTextInput()
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            store.toggleIndexCollectionQuickFilter(fieldID: field.id, bucket: item.bucket)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: CurioSpacing.xs) {
                                Text(item.bucket)
                                    .font(item.isActiveFilter ? CurioTypography.rowTitleSelected : CurioTypography.rowTitle)
                                    .foregroundStyle(item.isActiveFilter ? accessibleAccent : .primary)
                                    .lineLimit(1)

                                Spacer(minLength: CurioSpacing.xs)

                                Text("\(item.count)")
                                    .font(CurioTypography.secondaryMeta)
                                    .monospacedDigit()
                                    .foregroundStyle(item.isActiveFilter ? accessibleAccent : .secondary)
                            }

                            GeometryReader { barGeo in
                                let width = max(6, barGeo.size.width * item.fraction)
                                ZStack(alignment: .leading) {
                                    Capsule(style: .continuous)
                                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06))
                                        .frame(height: 5)

                                    Capsule(style: .continuous)
                                        .fill(accessibleAccent.opacity(item.isActiveFilter ? 0.95 : 0.62))
                                        .frame(width: width, height: 5)
                                }
                            }
                            .frame(height: 5)
                        }
                        .padding(.horizontal, CurioSpacing.sm)
                        .padding(.vertical, CurioSpacing.xs + 1)
                        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(
                                    item.isActiveFilter
                                        ? accent.opacity(colorScheme == .dark ? 0.18 : 0.10)
                                        : (isHovered ? Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.035) : Color.clear)
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        if hovering {
                            hoveredBucketID = item.id
                        } else if hoveredBucketID == item.id {
                            hoveredBucketID = nil
                        }
                    }
                    .accessibilityLabel("\(field.name) \(item.bucket), \(collection.formattedItemCount(item.count))")
                    .accessibilityAddTraits(item.isActiveFilter ? .isSelected : [])
                }
            }
            .padding(6)
            .curioGroupedCard(cornerRadius: CurioConcentricMetrics.listCardRadius)
        }
    }

    // MARK: - Pinned / Recent Activity Card

    @ViewBuilder
    private func spotlightItemsCard(
        title: String,
        documents: [DocumentRecord],
        fields: [FieldDefinition],
        accent: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: CurioSpacing.xs) {
            Text(title)
                .font(CurioTypography.sectionHeader)
                .foregroundStyle(.secondary)
                .padding(.horizontal, CurioSpacing.xxs)

            VStack(spacing: 2) {
                ForEach(documents) { doc in
                    let isHovered = (hoveredDocID == doc.id)
                    let docTitle = doc.primaryTitle(fields: fields)

                    Button {
                        CurioFocusHelper.resignActiveTextInput()
                        CurioMotion.perform(reduceMotion: reduceMotion) {
                            store.selectedDocumentIDs = [doc.id]
                            store.isInspectorVisible = true
                        }
                    } label: {
                        HStack(spacing: CurioSpacing.xs + 2) {
                            Text(docTitle)
                                .font(CurioTypography.rowTitle)
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            if doc.isFavorite {
                                Image(systemName: "pin.fill")
                                    .font(CurioTypography.captionMeta)
                                    .imageScale(.small)
                                    .foregroundStyle(Color.curioAccessibleForeground(hex: CurioSemanticAccentHex.pinned, colorScheme: colorScheme))
                                    .accessibilityHidden(true)
                            }

                            Spacer(minLength: CurioSpacing.xs)

                            Text(doc.updatedAt.formatted(.relative(presentation: .named)))
                                .font(CurioTypography.secondaryMeta)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)

                            Image(systemName: "chevron.right")
                                .font(CurioTypography.badge)
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, CurioSpacing.sm)
                        .padding(.vertical, CurioSpacing.xs + 1)
                        .frame(minHeight: 34)
                        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(isHovered ? accent.opacity(colorScheme == .dark ? 0.14 : 0.07) : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        if hovering {
                            hoveredDocID = doc.id
                        } else if hoveredDocID == doc.id {
                            hoveredDocID = nil
                        }
                    }
                }
            }
            .padding(6)
            .curioGroupedCard(cornerRadius: CurioConcentricMetrics.listCardRadius)
        }
    }

    // MARK: - Quiet Metadata Card

    @ViewBuilder
    private func overviewMetadataCard(
        for col: CollectionSchema,
        overview: MacResolvedCollectionOverview,
        isNoteContainer: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: CurioSpacing.xs) {
            Text("Overview")
                .font(CurioTypography.sectionHeader)
                .foregroundStyle(.secondary)
                .padding(.horizontal, CurioSpacing.xxs)

            VStack(spacing: 0) {
                if !isNoteContainer {
                    metadataKeyValueRow(
                        label: "Fields",
                        value: "\(overview.fieldCount) \(overview.fieldCount == 1 ? "field" : "fields")"
                    )
                }

                if overview.savedViewCount > 0 {
                    Divider().opacity(0.45).padding(.horizontal, CurioSpacing.sm)
                    metadataKeyValueRow(
                        label: "Saved Views",
                        value: "\(overview.savedViewCount) \(overview.savedViewCount == 1 ? "view" : "views")"
                    )
                }

                if overview.subcollectionCount > 0 {
                    Divider().opacity(0.45).padding(.horizontal, CurioSpacing.sm)
                    metadataKeyValueRow(
                        label: "Subcollections",
                        value: "\(overview.subcollectionCount)"
                    )
                }

                if col.isLocked {
                    Divider().opacity(0.45).padding(.horizontal, CurioSpacing.sm)
                    metadataKeyValueRow(label: "Protection", value: "Unlocked Vault")
                }

                if col.localOnly {
                    Divider().opacity(0.45).padding(.horizontal, CurioSpacing.sm)
                    metadataKeyValueRow(label: "Sync", value: "This Mac Only")
                }
            }
            .padding(.vertical, 4)
            .curioGroupedCard(cornerRadius: CurioConcentricMetrics.listCardRadius)
        }
    }

    private func metadataKeyValueRow(label: String, value: String) -> some View {
        HStack(spacing: CurioSpacing.sm) {
            Text(label)
                .font(CurioTypography.rowTitle)
                .foregroundStyle(.secondary)

            Spacer(minLength: CurioSpacing.xs)

            Text(value)
                .font(CurioTypography.secondaryMetaMedium)
                .monospacedDigit()
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, CurioSpacing.sm + 2)
        .padding(.vertical, CurioSpacing.xs + 2)
    }

    // MARK: - Pinned Workspace Overview & Fallback

    private var pinnedOverviewBody: some View {
        let docs = store.visibleDocuments
        let pinnedAccent = Color.curioAccessibleForeground(hex: CurioSemanticAccentHex.pinned, colorScheme: colorScheme)

        return ScrollView {
            CurioResponsiveDetailInsetLayout {
                VStack(alignment: .leading, spacing: CurioSpacing.md + 2) {
                    HStack(spacing: CurioSpacing.xs + 2) {
                        Image(systemName: "pin")
                            .font(CurioTypography.featureIcon)
                            .foregroundStyle(pinnedAccent)
                            .frame(width: 24, height: 24)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Pinned")
                                .font(CurioTypography.titleHeading)
                                .foregroundStyle(.primary)
                            Text("\(docs.count) \(docs.count == 1 ? "pinned item" : "pinned items")")
                                .font(CurioTypography.secondaryMeta)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }

                    if !docs.isEmpty {
                        VStack(alignment: .leading, spacing: CurioSpacing.xs) {
                            Text("Recently Updated")
                                .font(CurioTypography.sectionHeader)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, CurioSpacing.xxs)

                            VStack(spacing: 2) {
                                ForEach(Array(docs.sorted { $0.updatedAt > $1.updatedAt }.prefix(4))) { doc in
                                    let docFields = store.fieldsByCollection[doc.collectionID] ?? []
                                    Button {
                                        CurioMotion.perform(reduceMotion: reduceMotion) {
                                            store.selectedDocumentIDs = [doc.id]
                                            store.isInspectorVisible = true
                                        }
                                    } label: {
                                        HStack(spacing: CurioSpacing.xs) {
                                            Text(doc.primaryTitle(fields: docFields))
                                                .font(CurioTypography.rowTitle)
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            Spacer(minLength: CurioSpacing.xs)
                                            Text(doc.updatedAt.formatted(.relative(presentation: .named)))
                                                .font(CurioTypography.secondaryMeta)
                                                .foregroundStyle(.secondary)
                                            Image(systemName: "chevron.right")
                                                .font(CurioTypography.badge)
                                                .foregroundStyle(.tertiary)
                                        }
                                        .padding(.horizontal, CurioSpacing.sm)
                                        .padding(.vertical, CurioSpacing.xs + 1)
                                        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(6)
                            .curioGroupedCard(cornerRadius: CurioConcentricMetrics.listCardRadius)
                        }
                    }
                }
                .frame(maxWidth: 520, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, CurioSpacing.sm)
                .padding(.bottom, CurioSpacing.xl)
            }
        }
    }

    private var calmFallbackPlaceholder: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "folder")
                .font(CurioTypography.emptyStateIcon)
                .foregroundStyle(.quaternary)
            Text("Select a collection in the sidebar")
                .font(CurioTypography.rowTitleSelected)
                .foregroundStyle(.tertiary)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#if DEBUG
@MainActor
private func makeMacOverviewAndWideListPreviewStore(showInspector: Bool) -> WorkspaceStore {
    let previewDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("CurioMacOverviewPreview-\(UUID().uuidString)", isDirectory: true)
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
            ("Cloudflare Domains", 42.00, "Year", false),
            ("1Password Families", 59.88, "Year", false),
            ("Setapp Desktop", 9.99, "Month", false)
        ]
        for (name, amount, period, pinned) in sampleRows {
            store.beginNewDocumentSheet(in: subs.id)
            if var session = store.documentEditorSession {
                if let serviceField { session.draftDocument.values[serviceField.id] = .text(name) }
                if let amountField { session.draftDocument.values[amountField.id] = .decimal(amount) }
                if let durationField { session.draftDocument.values[durationField.id] = .select(period) }
                session.draftDocument.isFavorite = pinned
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
        store.closeActiveDocument()
        store.isInspectorVisible = showInspector
    }
    return store
}

#Preview("macOS 2-Column Wide List") {
    let store = makeMacOverviewAndWideListPreviewStore(showInspector: false)
    MainWorkspaceView(
        store: store,
        initialExpandedParentIDs: Set(store.collections.compactMap(\.parentID))
    )
    .frame(width: 1120, height: 740)
}

#Preview("macOS Collection Overview Inspector") {
    let store = makeMacOverviewAndWideListPreviewStore(showInspector: true)
    MainWorkspaceView(
        store: store,
        initialExpandedParentIDs: Set(store.collections.compactMap(\.parentID))
    )
    .frame(width: 1180, height: 740)
}
#endif
