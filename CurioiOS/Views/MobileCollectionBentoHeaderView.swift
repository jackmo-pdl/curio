import CurioCore
import SwiftUI

// MARK: - Minimalist iOS & iPadOS Collection Bento Header (Subcollection Shelf & Horizontal KPI Tiles)

struct MobileCollectionBentoMetricItem: Identifiable, Equatable {
    let id: String
    let label: String
    let value: String
}

enum MobileCollectionBentoMetricsResolver {
    @MainActor
    static func resolve(
        store: MobileWorkspaceStore,
        collection: CollectionSchema,
        documents: [DocumentRecord]
    ) -> [MobileCollectionBentoMetricItem] {
        var items: [MobileCollectionBentoMetricItem] = []

        if collection.showItemCountInSummary {
            items.append(
                MobileCollectionBentoMetricItem(
                    id: "item-count",
                    label: collection.resolvedItemPluralCapitalized,
                    value: "\(documents.count)"
                )
            )
        }

        let colFields = store.fields(for: collection.id)
        for entry in collection.summaryEntries {
            let trimmedTitle = entry.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let label: String = {
                if !trimmedTitle.isEmpty {
                    return trimmedTitle
                }
                if let fid = entry.fieldID,
                   let field = colFields.first(where: { $0.id == fid }) {
                    return "\(field.name) (\(entry.function.displayName))"
                }
                return entry.function.displayName
            }()
            items.append(
                MobileCollectionBentoMetricItem(
                    id: entry.id.uuidString,
                    label: label,
                    value: store.evaluateSummaryEntry(entry, in: collection, documents: documents)
                )
            )
        }

        return items
    }
}

/// Minimalist `.insetGrouped` List section showing direct child subcollections inside a parent collection.
struct MobileCollectionSubcollectionsListSection: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    let isSplitViewContentColumn: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var badgeSize: CGFloat = 28

    var body: some View {
        let subcollections = store.subcollections(of: collection.id)
        if !subcollections.isEmpty {
            Section {
                ForEach(subcollections) { sub in
                    let accessible = store.isCollectionAccessible(sub)
                    let count = store.documents(in: sub.id).count

                    Button {
                        navigateToSubcollection(sub, accessible: accessible)
                    } label: {
                        HStack(spacing: CurioSpacing.sm - 1) {
                            if sub.showsIcon && !sub.iconName.isEmpty {
                                CurioMobileBadgeIcon(
                                    systemName: CurioCollectionIcons.outlineName(for: sub.iconName),
                                    colorHex: sub.accentHex,
                                    size: min(max(badgeSize, 26), 38)
                                )
                                .symbolVariant(.none)
                            }

                            Text(sub.name)
                                .font(.body)
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            Spacer(minLength: CurioSpacing.xs)

                            if sub.isLocked {
                                CurioVaultPadlockIcon(
                                    isUnlocked: accessible,
                                    failedAttemptCount: store.passphraseFailureRevision
                                )
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            }

                            if !sub.isLocked || accessible {
                                Text("\(count)")
                                    .font(.subheadline)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }

                            CurioAppleDisclosureChevron()
                        }
                        .frame(minHeight: 36)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(CurioMobileInteractiveRowButtonStyle())
                    .hoverEffect(.highlight)
                    .accessibilityLabel(
                        (!sub.isLocked || accessible)
                            ? "\(sub.name), subcollection, \(sub.formattedItemCount(count))"
                            : "\(sub.name), protected subcollection"
                    )
                }
            } header: {
                CurioMobileSectionHeader("Subcollections")
            }
            .textCase(nil)
        }
    }

    private func navigateToSubcollection(_ sub: CollectionSchema, accessible: Bool) {
        CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
            if isSplitViewContentColumn {
                store.selectedCollectionID = sub.id
                if accessible {
                    store.selectedDocumentID = store.documents(in: sub.id).first?.id
                } else {
                    store.selectedDocumentID = nil
                }
            } else {
                store.collectionsNavPath.append(.collection(sub.id))
            }
        }
    }
}

/// Minimalist `.insetGrouped` List section rendering horizontal Bento KPI summary tiles.
struct MobileCollectionSummaryListSection: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    let documents: [DocumentRecord]
    var onConfigureSummary: () -> Void
    var onOpenCharts: () -> Void

    @AppStorage("curio.mobile.summaryCollapsed") private var isSummaryCollapsed: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let metrics = MobileCollectionBentoMetricsResolver.resolve(
            store: store,
            collection: collection,
            documents: documents
        )

        if !metrics.isEmpty {
            Section {
                if !isSummaryCollapsed {
                    if metrics.count == 1, let single = metrics.first {
                        LabeledContent {
                            Text(single.value)
                                .font(.headline)
                                .monospacedDigit()
                                .contentTransition(.numericText())
                                .foregroundStyle(.primary)
                        } label: {
                            Text(single.label)
                                .font(.body)
                                .foregroundStyle(.primary)
                        }
                    } else {
                        let columns: [GridItem] = dynamicTypeSize.isAccessibilitySize
                            ? [GridItem(.flexible(), spacing: CurioSpacing.xs)]
                            : [GridItem(.adaptive(minimum: 132, maximum: 260), spacing: CurioSpacing.xs)]

                        LazyVGrid(columns: columns, alignment: .leading, spacing: CurioSpacing.xs) {
                            ForEach(metrics) { metric in
                                VStack(alignment: .leading, spacing: CurioSpacing.xxs) {
                                    Text(metric.label)
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)

                                    Text(metric.value)
                                        .font(.title3.weight(.semibold))
                                        .monospacedDigit()
                                        .contentTransition(.numericText())
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, CurioSpacing.sm)
                                .padding(.vertical, CurioSpacing.xs + 2)
                                .background(
                                    Color(.tertiarySystemGroupedBackground),
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                )
                                .accessibilityElement(children: .combine)
                            }
                        }
                        .padding(.vertical, CurioSpacing.xxs)
                    }
                }
            } header: {
                MobileCollectionSummaryHeaderRow(
                    store: store,
                    collection: collection,
                    hasDocuments: !documents.isEmpty,
                    isCollapsed: $isSummaryCollapsed,
                    onConfigureSummary: onConfigureSummary,
                    onOpenCharts: onOpenCharts
                )
            }
            .textCase(nil)
        }
    }
}

/// Minimalist inline Bento Header for Gallery mode (`ScrollView`), bringing Subcollection cards
/// and horizontal Summary KPI tiles cleanly to Gallery mode on iPhone & iPad.
struct MobileCollectionGalleryBentoHeader: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    let documents: [DocumentRecord]
    let showsSubcollections: Bool
    let showsSummary: Bool
    let isSplitViewContentColumn: Bool
    var onConfigureSummary: () -> Void
    var onOpenCharts: () -> Void

    @AppStorage("curio.mobile.summaryCollapsed") private var isSummaryCollapsed: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var badgeSize: CGFloat = 26

    var body: some View {
        let subcollections = showsSubcollections ? store.subcollections(of: collection.id) : []
        let metrics = showsSummary
            ? MobileCollectionBentoMetricsResolver.resolve(
                store: store,
                collection: collection,
                documents: documents
            )
            : []

        if !subcollections.isEmpty || !metrics.isEmpty {
            VStack(alignment: .leading, spacing: CurioSpacing.sm) {
                if !subcollections.isEmpty {
                    VStack(alignment: .leading, spacing: CurioSpacing.xs) {
                        CurioMobileSectionHeader("Subcollections")
                            .padding(.horizontal, CurioSpacing.xxs)

                        let subColumns: [GridItem] = dynamicTypeSize.isAccessibilitySize
                            ? [GridItem(.flexible(), spacing: CurioSpacing.xs)]
                            : [GridItem(.adaptive(minimum: 156, maximum: 280), spacing: CurioSpacing.xs)]

                        LazyVGrid(columns: subColumns, alignment: .leading, spacing: CurioSpacing.xs) {
                            ForEach(subcollections) { sub in
                                gallerySubcollectionCard(sub)
                            }
                        }
                    }
                }

                if !metrics.isEmpty {
                    VStack(alignment: .leading, spacing: CurioSpacing.xs) {
                        MobileCollectionSummaryHeaderRow(
                            store: store,
                            collection: collection,
                            hasDocuments: !documents.isEmpty,
                            isCollapsed: $isSummaryCollapsed,
                            onConfigureSummary: onConfigureSummary,
                            onOpenCharts: onOpenCharts
                        )
                        .padding(.horizontal, CurioSpacing.xxs)

                        if !isSummaryCollapsed {
                            galleryMetricsGrid(metrics)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func gallerySubcollectionCard(_ sub: CollectionSchema) -> some View {
        let accessible = store.isCollectionAccessible(sub)
        let count = store.documents(in: sub.id).count

        Button {
            CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                if isSplitViewContentColumn {
                    store.selectedCollectionID = sub.id
                    store.selectedDocumentID = accessible ? store.documents(in: sub.id).first?.id : nil
                } else {
                    store.collectionsNavPath.append(.collection(sub.id))
                }
            }
        } label: {
            HStack(spacing: CurioSpacing.xs + 2) {
                if sub.showsIcon && !sub.iconName.isEmpty {
                    CurioMobileBadgeIcon(
                        systemName: CurioCollectionIcons.outlineName(for: sub.iconName),
                        colorHex: sub.accentHex,
                        size: min(max(badgeSize, 24), 34)
                    )
                    .symbolVariant(.none)
                }

                Text(sub.name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: CurioSpacing.xxs)

                if sub.isLocked {
                    CurioVaultPadlockIcon(
                        isUnlocked: accessible,
                        failedAttemptCount: store.passphraseFailureRevision
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                if !sub.isLocked || accessible {
                    Text("\(count)")
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }

                CurioAppleDisclosureChevron()
            }
            .padding(.horizontal, CurioSpacing.sm)
            .padding(.vertical, CurioSpacing.xs + 2)
            .frame(minHeight: 44)
            .background(
                Color(.secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06),
                        lineWidth: 0.75
                    )
            }
        }
        .buttonStyle(CurioMobileInteractiveCardButtonStyle())
        .accessibilityLabel(
            (!sub.isLocked || accessible)
                ? "\(sub.name), subcollection, \(sub.formattedItemCount(count))"
                : "\(sub.name), protected subcollection"
        )
    }

    @ViewBuilder
    private func galleryMetricsGrid(_ metrics: [MobileCollectionBentoMetricItem]) -> some View {
        if metrics.count == 1, let single = metrics.first {
            HStack(spacing: CurioSpacing.sm) {
                Text(single.label)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: CurioSpacing.xs)
                Text(single.value)
                    .font(.headline)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            .padding(.horizontal, CurioSpacing.md)
            .padding(.vertical, CurioSpacing.sm)
            .background(
                Color(.secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06),
                        lineWidth: 0.75
                    )
            }
            .accessibilityElement(children: .combine)
        } else {
            let columns: [GridItem] = dynamicTypeSize.isAccessibilitySize
                ? [GridItem(.flexible(), spacing: CurioSpacing.xs)]
                : [GridItem(.adaptive(minimum: 138, maximum: 260), spacing: CurioSpacing.xs)]

            LazyVGrid(columns: columns, alignment: .leading, spacing: CurioSpacing.xs) {
                ForEach(metrics) { metric in
                    VStack(alignment: .leading, spacing: CurioSpacing.xxs) {
                        Text(metric.label)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)

                        Text(metric.value)
                            .font(.title3.weight(.semibold))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, CurioSpacing.sm + 2)
                    .padding(.vertical, CurioSpacing.sm - 1)
                    .background(
                        Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(
                                Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06),
                                lineWidth: 0.75
                            )
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

private struct MobileCollectionSummaryHeaderRow: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    let hasDocuments: Bool
    @Binding var isCollapsed: Bool
    var onConfigureSummary: () -> Void
    var onOpenCharts: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: CurioSpacing.xs) {
            Button {
                if reduceMotion {
                    isCollapsed.toggle()
                } else {
                    withAnimation(.snappy(duration: 0.22, extraBounce: 0)) {
                        isCollapsed.toggle()
                    }
                }
            } label: {
                HStack(spacing: CurioSpacing.xxs + 1) {
                    CurioMobileSectionHeader("Summary")
                    Image(systemName: "chevron.forward")
                        .font(.caption2.weight(.semibold))
                        .rotationEffect(.degrees(isCollapsed ? 0 : 90))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Spacer(minLength: CurioSpacing.xs)
                }
                .frame(minHeight: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isCollapsed ? "Expand Summary" : "Collapse Summary")

            Menu {
                Button {
                    onConfigureSummary()
                } label: {
                    Label("Configure Summary…", systemImage: "slider.horizontal.3")
                }

                if !collection.containerKind.isNoteContainer
                    && collection.containerKind != .webClips
                    && hasDocuments {
                    Button {
                        onOpenCharts()
                    } label: {
                        Label("View Charts…", systemImage: "chart.pie")
                    }
                }

                Divider()

                Button {
                    var updated = collection
                    updated.summaryPinnedToBottom.toggle()
                    store.updateCollection(updated)
                } label: {
                    Label(
                        collection.summaryPinnedToBottom ? "Move Summary to Top" : "Pin Summary to Bottom",
                        systemImage: collection.summaryPinnedToBottom ? "pin.slash" : "pin"
                    )
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 44, minHeight: 32, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Summary Options")
        }
    }
}

#if DEBUG
@MainActor
private func makeMobileCollectionBentoPreview() -> (MobileWorkspaceStore, CollectionSchema) {
    let previewDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("CurioMobileBentoPreview-\(UUID().uuidString)", isDirectory: true)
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

    let sampleRows: [(String, Double, String)] = [
        ("Apple One Premier", 37.95, "Month"),
        ("Raycast Pro", 96.00, "Year"),
        ("Linear Workspace", 12.00, "Month"),
        ("Cloudflare Domains", 42.00, "Year")
    ]
    for (name, amount, period) in sampleRows {
        var doc = DocumentRecord(collectionID: subs.id)
        if let serviceField { doc.values[serviceField.id] = .text(name) }
        if let amountField { doc.values[amountField.id] = .decimal(amount) }
        if let durationField { doc.values[durationField.id] = .select(period) }
        _ = store.saveDocument(doc, isNew: true)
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

#Preview("iOS Collection Bento Header") {
    let (store, col) = makeMobileCollectionBentoPreview()
    NavigationStack {
        MobileCollectionDetailScreen(store: store, collection: col)
    }
}
#endif
