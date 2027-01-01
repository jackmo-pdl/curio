import CurioCore
import SwiftUI

// MARK: - Minimalist Collection Bento Header (Subcollection Shelf & Horizontal KPI Tiles)

struct CollectionBentoMetricItem: Identifiable, Equatable {
    let id: String
    let label: String
    let value: String
}

/// Calm, minimalist inline shelf displaying direct child subcollections inside a parent collection.
/// Renders nothing when a collection has no subcollections or while searching the workspace.
struct CollectionSubcollectionsBentoStrip: View {
    @Bindable var store: WorkspaceStore
    let collection: CollectionSchema

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var hoveredSubcollectionID: UUID?

    var body: some View {
        let subcollections = store.childCollections(of: collection.id)
        if !subcollections.isEmpty && !store.isSearchingWorkspace {
            VStack(alignment: .leading, spacing: CurioSpacing.xxs + 2) {
                Text("Subcollections")
                    .font(CurioTypography.sectionHeader)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, CurioSpacing.xxs)

                let gridColumns: [GridItem] = dynamicTypeSize.isAccessibilitySize
                    ? [GridItem(.flexible(), spacing: CurioSpacing.xs)]
                    : [GridItem(.adaptive(minimum: 156, maximum: 280), spacing: CurioSpacing.xs)]

                LazyVGrid(columns: gridColumns, alignment: .leading, spacing: CurioSpacing.xs) {
                    ForEach(subcollections) { sub in
                        subcollectionCard(sub)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func subcollectionCard(_ sub: CollectionSchema) -> some View {
        let isHovered = (hoveredSubcollectionID == sub.id)
        let isUnlocked = store.isCollectionUnlocked(sub)
        let count = store.totalDocumentCount(in: sub.id)
        let accent = Color(hex: sub.accentHex)
        let accessibleAccent = Color.curioAccessibleForeground(hex: sub.accentHex, colorScheme: colorScheme)

        Button {
            CurioFocusHelper.resignActiveTextInput()
            CurioMotion.performPageTransition(reduceMotion: reduceMotion) {
                store.selectCollection(sub.id)
            }
        } label: {
            HStack(spacing: CurioSpacing.xs + 1) {
                if sub.showsIcon && !sub.iconName.isEmpty {
                    Image(systemName: CurioCollectionIcons.outlineName(for: sub.iconName))
                        .symbolVariant(.none)
                        .font(CurioTypography.fieldValueMedium)
                        .foregroundStyle(accessibleAccent)
                        .frame(width: 18, height: 18)
                        .accessibilityHidden(true)
                }

                Text(sub.name)
                    .font(CurioTypography.rowTitleSelected)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: CurioSpacing.xxs)

                if sub.isLocked {
                    CurioVaultPadlockIcon(isUnlocked: isUnlocked)
                        .font(CurioTypography.badge)
                        .foregroundStyle(.secondary)
                }

                if !sub.isLocked || isUnlocked {
                    Text("\(count)")
                        .font(CurioTypography.secondaryMeta)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }

                Image(systemName: "chevron.right")
                    .font(CurioTypography.badge)
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, CurioSpacing.sm)
            .padding(.vertical, CurioSpacing.xs + 1)
            .frame(minHeight: 36)
            .contentShape(RoundedRectangle(cornerRadius: CurioConcentricMetrics.listCardRadius, style: .continuous))
            .curioGroupedCard(
                cornerRadius: CurioConcentricMetrics.listCardRadius,
                isHovered: isHovered,
                accentColor: accent
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            CurioMotion.perform(reduceMotion: reduceMotion) {
                if hovering {
                    hoveredSubcollectionID = sub.id
                } else if hoveredSubcollectionID == sub.id {
                    hoveredSubcollectionID = nil
                }
            }
        }
        .accessibilityLabel(
            (!sub.isLocked || isUnlocked)
                ? "\(sub.name), subcollection, \(sub.formattedItemCount(count))"
                : "\(sub.name), protected subcollection"
        )
    }
}

/// Minimalist horizontal Bento KPI tiles replacing the tall vertical summary stack across List and Gallery modes.
struct CollectionSummaryBentoSection: View {
    @Bindable var store: WorkspaceStore
    let collection: CollectionSchema

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var resolvedMetrics: [CollectionBentoMetricItem] {
        var items: [CollectionBentoMetricItem] = []
        let docsCount = store.visibleDocuments.count

        if collection.showItemCountInSummary {
            items.append(
                CollectionBentoMetricItem(
                    id: "item-count",
                    label: collection.resolvedItemPluralCapitalized,
                    value: "\(docsCount)"
                )
            )
        }

        let colFields = store.fieldsByCollection[collection.id] ?? []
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
                CollectionBentoMetricItem(
                    id: entry.id.uuidString,
                    label: label,
                    value: store.evaluateSummaryEntry(entry, in: collection)
                )
            )
        }

        return items
    }

    var body: some View {
        let metrics = resolvedMetrics
        if !metrics.isEmpty {
            VStack(alignment: .leading, spacing: CurioSpacing.xxs + 2) {
                headerBar

                if !store.isSummaryCollapsed {
                    bentoTilesBody(metrics: metrics)
                        .transition(.opacity.combined(with: .scale(scale: 0.985, anchor: .top)))
                }
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: CurioSpacing.xs) {
            Button {
                CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                    store.isSummaryCollapsed.toggle()
                }
            } label: {
                HStack(spacing: CurioSpacing.xxs + 1) {
                    Text("Summary")
                        .font(CurioTypography.sectionHeader)
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.forward")
                        .font(CurioTypography.badge)
                        .rotationEffect(.degrees(store.isSummaryCollapsed ? 0 : 90))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                    Spacer(minLength: CurioSpacing.xs)
                }
                .padding(.horizontal, CurioSpacing.xxs)
                .frame(minHeight: 24)
                .contentShape(Rectangle())
            }
            .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
            .animation(CurioMotion.stateSpring, value: store.isSummaryCollapsed)
            .accessibilityLabel(store.isSummaryCollapsed ? "Expand Summary" : "Collapse Summary")

            ZStack {
                Image(systemName: "ellipsis")
                    .font(CurioTypography.secondaryMetaMedium)
                    .foregroundStyle(.secondary)
                    .allowsHitTesting(false)

                Menu {
                    Button {
                        store.showSummaryConfigSheet = true
                    } label: {
                        Label("Configure Summary…", systemImage: "slider.horizontal.3")
                    }

                    if !collection.containerKind.isNoteContainer
                        && collection.containerKind != .webClips
                        && !store.visibleDocuments.isEmpty {
                        Button {
                            store.setInlineWorkspaceMode(.dashboard, for: collection.id)
                        } label: {
                            Label("Open Dashboard", systemImage: "chart.bar.xaxis")
                        }
                    }

                    Divider()

                    Button {
                        CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                            var updated = collection
                            updated.summaryPinnedToBottom.toggle()
                            store.updateCollection(updated)
                        }
                    } label: {
                        Label(
                            collection.summaryPinnedToBottom ? "Move Summary to Top" : "Pin Summary to Bottom",
                            systemImage: collection.summaryPinnedToBottom ? "pin.slash" : "pin"
                        )
                    }
                } label: {
                    Image(nsImage: CurioHitTargetImage.transparent(width: 26, height: 24))
                        .frame(width: 26, height: 24)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 26, height: 24)
                .accessibilityLabel("Summary Options")
            }
            .frame(width: 26, height: 24)
            .fixedSize()
        }
    }

    @ViewBuilder
    private func bentoTilesBody(metrics: [CollectionBentoMetricItem]) -> some View {
        if metrics.count == 1, let single = metrics.first {
            HStack(spacing: CurioSpacing.sm) {
                Text(single.label)
                    .font(CurioTypography.rowTitleSelected)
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
            .curioGroupedCard(cornerRadius: CurioConcentricMetrics.listCardRadius)
            .accessibilityElement(children: .combine)
        } else {
            let columns: [GridItem] = dynamicTypeSize.isAccessibilitySize
                ? [GridItem(.flexible(), spacing: CurioSpacing.xs)]
                : [GridItem(.adaptive(minimum: 126, maximum: 260), spacing: CurioSpacing.xs)]

            LazyVGrid(columns: columns, alignment: .leading, spacing: CurioSpacing.xs) {
                ForEach(metrics) { metric in
                    VStack(alignment: .leading, spacing: CurioSpacing.xxs) {
                        Text(metric.label)
                            .font(CurioTypography.secondaryMetaMedium)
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
                    .padding(.horizontal, CurioSpacing.md)
                    .padding(.vertical, CurioSpacing.sm)
                    .curioGroupedCard(cornerRadius: CurioConcentricMetrics.listCardRadius)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

#if DEBUG
@MainActor
private func makeMacCollectionBentoPreviewStore() -> WorkspaceStore {
    let previewDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("CurioBentoPreview-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: previewDir, withIntermediateDirectories: true)
    let store = (try? WorkspaceStore(storageRootURL: previewDir, secretStore: InMemorySecretStore()))
        ?? CurioAppEnvironment.shared.store

    if let subs = store.createCollectionFromTemplate(
        BuiltInTemplates.subscriptionsTemplate,
        customName: "Subscriptions",
        iconName: "creditcard.fill",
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

        let sampleRows: [(String, Double, String)] = [
            ("Apple One Premier", 37.95, "Month"),
            ("Raycast Pro", 96.00, "Year"),
            ("Linear Workspace", 12.00, "Month"),
            ("Cloudflare Domains", 42.00, "Year")
        ]
        for (name, amount, period) in sampleRows {
            store.beginNewDocumentSheet(in: subs.id)
            if var session = store.documentEditorSession {
                if let serviceField { session.draftDocument.values[serviceField.id] = .text(name) }
                if let amountField { session.draftDocument.values[amountField.id] = .decimal(amount) }
                if let durationField { session.draftDocument.values[durationField.id] = .select(period) }
                store.commitDocumentEditorSession(session)
            }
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
    }
    return store
}

#Preview("macOS Collection Bento Header") {
    let store = makeMacCollectionBentoPreviewStore()
    MainWorkspaceView(
        store: store,
        initialExpandedParentIDs: Set(store.collections.compactMap(\.parentID))
    )
    .frame(width: 1020, height: 680)
}
#endif
