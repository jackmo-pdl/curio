import Accessibility
import Charts
import CryptoKit
import CurioCore
import PhotosUI
import SwiftUI
import TipKit
import UIKit

public enum MobileWorkspaceInlineMode: String, CaseIterable, Sendable, Identifiable {
    case list
    case gallery
    case table
    case kanban
    case calendar
    case dashboard

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .list: return "List"
        case .gallery: return "Gallery"
        case .table: return "Table"
        case .kanban: return "Board"
        case .calendar: return "Calendar"
        case .dashboard: return "Dashboard"
        }
    }

    public var symbolName: String {
        switch self {
        case .list: return "list.bullet"
        case .gallery: return "square.grid.2x2"
        case .table: return "tablecells"
        case .kanban: return "rectangle.split.3x1"
        case .calendar: return "calendar"
        case .dashboard: return "chart.bar.xaxis"
        }
    }

    public static func from(viewLayoutMode: ViewLayoutMode) -> MobileWorkspaceInlineMode {
        switch viewLayoutMode {
        case .table: return .table
        case .grid: return .gallery
        case .kanban: return .kanban
        case .calendar: return .calendar
        case .charts: return .dashboard
        }
    }
}

// MARK: - Native Apple-Style Full-Bleed Table View (Pinned Header + Clamped Orthogonal Scroll)

private final class MobileTableWidthMemoBox {
    var key = ""
    var widths: [UUID: CGFloat] = [:]
}

struct MobileInlineTableView: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    let docs: [DocumentRecord]
    let fields: [FieldDefinition]
    @Binding var activeSortFieldID: UUID?
    @Binding var sortAscending: Bool
    let isSplitViewContentColumn: Bool
    var onNewDocument: () -> Void
    var onQuickRecipes: (DocumentRecord) -> Void
    var onShareDocument: (DocumentRecord) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var groupByFieldOverride: UUID?? = nil
    @State private var widthMemo = MobileTableWidthMemoBox()

    private func memoizedFittedColumnWidths(for cols: [FieldDefinition]) -> [UUID: CGFloat] {
        let key = "\(collection.id.uuidString):\(store.coreStore.dataRevision):\(docs.count):\(docs.first?.id.uuidString ?? ""):\(docs.last?.id.uuidString ?? ""):\(cols.map(\.id.uuidString).joined(separator: ","))"
        if widthMemo.key == key { return widthMemo.widths }
        let computed = fittedColumnWidths(for: cols)
        widthMemo.key = key; widthMemo.widths = computed
        return computed
    }

    private func fittedColumnWidths(for cols: [FieldDefinition]) -> [UUID: CGFloat] {
        let sampleDocs = Array(docs.prefix(40))
        let hasInlineTitleThumb = !cols.contains(where: { $0.kind == .image })
            && sampleDocs.contains(where: { $0.resolvedCardPreviewMedia(in: collection, fields: fields) != nil })
        let titleFont = UIFont.preferredFont(forTextStyle: .body)
        let cellFont = UIFont.preferredFont(forTextStyle: .subheadline)
        let headerFont = UIFont.preferredFont(forTextStyle: .caption1)

        var out: [UUID: CGFloat] = [:]
        out.reserveCapacity(cols.count)

        for f in cols {
            if f.kind == .image {
                out[f.id] = 84
                continue
            }
            if f.kind == .checkbox || f.kind == .rating {
                out[f.id] = 112
                continue
            }

            let headerW = ceil((f.name as NSString).size(withAttributes: [.font: headerFont]).width) + 42
            var maxContentW = headerW
            let measureFont = f.isPrimaryTitle ? titleFont : cellFont

            for doc in sampleDocs {
                let raw = store.displayString(for: f, on: doc)
                    .replacingOccurrences(of: "\n", with: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !raw.isEmpty else { continue }
                var w = ceil((raw as NSString).size(withAttributes: [.font: measureFont]).width) + 34
                if f.isPrimaryTitle {
                    if hasInlineTitleThumb { w += 54 }
                    if doc.isFavorite { w += 20 }
                    w += 8
                } else if f.kind == .select {
                    w += 20
                }
                if w > maxContentW {
                    maxContentW = w
                }
            }

            if f.isPrimaryTitle {
                out[f.id] = min(460, max(296, maxContentW))
            } else {
                switch f.kind {
                case .integer, .decimal, .currency, .date:
                    out[f.id] = min(260, max(136, maxContentW))
                case .select:
                    out[f.id] = min(280, max(156, maxContentW))
                case .barcode:
                    out[f.id] = min(320, max(228, maxContentW + 76))
                case .multiSelect, .address, .multilineText, .url, .email:
                    out[f.id] = min(420, max(216, maxContentW))
                default:
                    out[f.id] = min(360, max(172, maxContentW))
                }
            }
        }
        return out
    }

    var body: some View {
        let cols = fields.filter {
            guard $0.kind != .secret else { return false }
            if $0.kind == .image {
                return $0.showInTable
            }
            return $0.isPrimaryTitle || $0.showInList || $0.showInDocument
        }
        let colWidths = memoizedFittedColumnWidths(for: cols)
        let selectCandidates = fields.filter { $0.kind == .select }
        let activeGroupField: FieldDefinition? = {
            if let explicit = groupByFieldOverride {
                guard let chosenID = explicit else { return nil }
                return selectCandidates.first(where: { $0.id == chosenID })
            }
            return CurioTableGroupingResolver.defaultGroupField(in: fields)
        }()

        VStack(spacing: 0) {
            if !selectCandidates.isEmpty && !docs.isEmpty {
                HStack {
                    Text("Group By")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Menu {
                        Button {
                            groupByFieldOverride = .some(nil)
                        } label: {
                            if activeGroupField == nil {
                                Label("None", systemImage: "checkmark")
                            } else {
                                Text("None")
                            }
                        }
                        Divider()
                        ForEach(selectCandidates) { candidate in
                            Button {
                                groupByFieldOverride = .some(candidate.id)
                            } label: {
                                if activeGroupField?.id == candidate.id {
                                    Label(candidate.name, systemImage: "checkmark")
                                } else {
                                    Text(candidate.name)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(activeGroupField?.name ?? "None")
                                .font(.footnote.weight(.semibold))
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.bold))
                        }
                        .foregroundStyle(activeGroupField != nil ? Color.accentColor : Color.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4.5)
                        .background(
                            (activeGroupField != nil ? Color.accentColor : Color.primary).opacity(0.11),
                            in: Capsule()
                        )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 7)
                .background(Color(.systemGroupedBackground))

                Divider().opacity(0.45)
            }

            GeometryReader { geo in
            let viewportW = max(240, geo.size.width)
            let viewportH = max(120, geo.size.height)
            let naturalW = cols.reduce(CGFloat(0)) { $0 + (colWidths[$1.id] ?? 180) }
            let canvasWidth = max(viewportW, naturalW)
            let trailingFill = max(0, viewportW - naturalW)

            ScrollView(.horizontal, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 0) {
                    // Pinned Column Header Bar — stays anchored at top; never pulls down with vertical scroll!
                    HStack(spacing: 0) {
                        ForEach(Array(cols.enumerated()), id: \.element.id) { idx, f in
                            let isLast = (idx == cols.count - 1)
                            let colW = (colWidths[f.id] ?? 180) + (isLast ? trailingFill : 0)
                            let isNumeric = (f.kind == .integer || f.kind == .decimal || f.kind == .currency)

                            Button {
                                if activeSortFieldID == f.id {
                                    sortAscending.toggle()
                                } else {
                                    activeSortFieldID = f.id
                                    sortAscending = true
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    if isNumeric { Spacer(minLength: 0) }
                                    Text(f.name)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(activeSortFieldID == f.id ? .primary : .secondary)
                                        .lineLimit(1)
                                    if activeSortFieldID == f.id {
                                        Image(systemName: sortAscending ? "chevron.up" : "chevron.down")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(Color.accentColor)
                                    }
                                    if !isNumeric { Spacer(minLength: 0) }
                                }
                                .padding(.horizontal, 14)
                                .frame(width: colW, height: 38)
                                .overlay(alignment: .trailing) {
                                    Rectangle()
                                        .fill(Color.primary.opacity(0.06))
                                        .frame(width: 1, height: 20)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(width: canvasWidth, height: 38)
                    .background(Color(.secondarySystemGroupedBackground))

                    Divider()
                        .frame(width: canvasWidth)

                    // Orthogonal Clamped Vertical Scroll
                    ScrollView(.vertical) {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            if let groupField = activeGroupField {
                                let sections = CurioTableGroupingResolver.buildSections(
                                    documents: docs,
                                    groupField: groupField,
                                    options: store.resolvedOptions(for: groupField)
                                )
                                ForEach(sections) { section in
                                    HStack(spacing: 7) {
                                        Circle()
                                            .fill(section.colorHex.map { Color(hex: $0) } ?? Color.secondary.opacity(0.5))
                                            .frame(width: 8, height: 8)
                                        Text("\(groupField.name): \(section.title)")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.primary)
                                        Text("\(section.documents.count)")
                                            .font(.caption2.weight(.semibold).monospacedDigit())
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 6.5)
                                            .padding(.vertical, 2)
                                            .background(Color.primary.opacity(0.07), in: Capsule())
                                        Spacer()
                                    }
                                    .padding(.horizontal, 14)
                                    .frame(width: canvasWidth, height: 32, alignment: .leading)
                                    .background(Color(.tertiarySystemGroupedBackground))

                                    Divider()
                                        .opacity(0.45)
                                        .frame(width: canvasWidth)

                                    ForEach(Array(section.documents.enumerated()), id: \.element.id) { idx, doc in
                                        mobileTableInteractiveRow(
                                            idx: idx,
                                            doc: doc,
                                            cols: cols,
                                            colWidths: colWidths,
                                            trailingFill: trailingFill,
                                            canvasWidth: canvasWidth
                                        )
                                    }
                                }
                            } else {
                                ForEach(Array(docs.enumerated()), id: \.element.id) { idx, doc in
                                    mobileTableInteractiveRow(
                                        idx: idx,
                                        doc: doc,
                                        cols: cols,
                                        colWidths: colWidths,
                                        trailingFill: trailingFill,
                                        canvasWidth: canvasWidth
                                    )
                                }
                            }
                        }
                        .frame(width: canvasWidth, alignment: .topLeading)
                    }
                    .frame(width: canvasWidth, height: max(60, viewportH - 39))
                    .curioMobileClampedScroll(axes: .vertical)
                }
                .frame(width: canvasWidth, height: viewportH, alignment: .topLeading)
            }
            .curioMobileClampedScroll(axes: .horizontal)
        }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(.systemGroupedBackground))
    }

    @ViewBuilder
    private func mobileTableInteractiveRow(
        idx: Int,
        doc: DocumentRecord,
        cols: [FieldDefinition],
        colWidths: [UUID: CGFloat],
        trailingFill: CGFloat,
        canvasWidth: CGFloat
    ) -> some View {
        let isSelectedOnPad = isSplitViewContentColumn && store.selectedDocumentID == doc.id
        let rowBg: Color = {
            if isSelectedOnPad { return Color.accentColor.opacity(0.14) }
            return idx.isMultiple(of: 2)
                ? Color(.systemBackground)
                : Color(.secondarySystemGroupedBackground).opacity(0.65)
        }()

        Group {
            if isSplitViewContentColumn {
                Button {
                    CurioMobileAppleMotion.performSelection {
                        store.selectedDocumentID = doc.id
                    }
                } label: {
                    tableRowContent(doc: doc, cols: cols, colWidths: colWidths, trailingFill: trailingFill, canvasWidth: canvasWidth)
                        .background(rowBg)
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
            } else {
                NavigationLink {
                    MobileDocumentDetailView(store: store, documentID: doc.id)
                } label: {
                    tableRowContent(doc: doc, cols: cols, colWidths: colWidths, trailingFill: trailingFill, canvasWidth: canvasWidth)
                        .background(rowBg)
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
            }
        }
        .contextMenu {
            MobileDocumentContextMenuActions(
                store: store,
                document: doc,
                showsShowInCollection: false,
                onEditDocument: { target in
                    store.inlineEditingDocumentID = target.id
                    if isSplitViewContentColumn {
                        store.selectedDocumentID = target.id
                    } else {
                        store.collectionsNavPath.append(.document(target.id))
                    }
                },
                onNewDocument: { _ in onNewDocument() },
                onQuickRecipes: onQuickRecipes,
                onShareDocument: onShareDocument
            )
        } preview: {
            MobileDocumentContextPreviewCard(store: store, document: doc)
        }

        Divider()
            .opacity(0.45)
            .frame(width: canvasWidth)
    }

    private func tableRowContent(
        doc: DocumentRecord,
        cols: [FieldDefinition],
        colWidths: [UUID: CGFloat],
        trailingFill: CGFloat,
        canvasWidth: CGFloat
    ) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(cols.enumerated()), id: \.element.id) { idx, f in
                let isLast = (idx == cols.count - 1)
                let colW = (colWidths[f.id] ?? 180) + (isLast ? trailingFill : 0)
                let isNumeric = (f.kind == .integer || f.kind == .decimal || f.kind == .currency)
                let isVis = store.isFieldConditionallyVisible(f, on: doc)
                let isEmpty = !isVis || store.coreStore.isFieldValueEmpty(f, on: doc)
                let hideEmptyCell = !f.isPrimaryTitle && f.configuration.hideIfEmpty && isEmpty
                let val = (!isVis || isEmpty) ? "" : store.displayString(for: f, on: doc)
                let emptyPlaceholder = hideEmptyCell ? "" : "—"
                let isLink: Bool = {
                    switch f.kind {
                    case .documentReference, .documents, .inverseRelationship: return true
                    case .group: return (f.configuration.groupItemKind ?? .text) == .documentReference
                    default: return false
                    }
                }()

                HStack(spacing: 10) {
                    if !isVis || (f.kind == .checkbox && hideEmptyCell) {
                        EmptyView()
                    } else if f.kind == .image {
                        if case .media(let mediaRef) = doc.values[f.id] {
                            MobileVaultThumbnailView(
                                store: store,
                                mediaRef: mediaRef,
                                collectionID: collection.id,
                                preferOriginal: false,
                                maxPixelDimension: 180
                            ) { uiImg in
                                Image(uiImage: uiImg)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 44, height: 44)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            } placeholder: {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color(.tertiarySystemGroupedBackground))
                                    .frame(width: 44, height: 44)
                            }
                        } else if case .text(let rawSrc) = doc.values[f.id],
                                  FieldValue.normalizedRemoteImageURL(from: rawSrc) != nil {
                            if store.coreStore.isHydratingRemoteImages(in: doc.collectionID) {
                                ProgressView()
                                    .controlSize(.mini)
                            } else {
                                Image(systemName: CurioPrivacyPolicy.shared.isOfflineModeEnabled ? "wifi.slash" : "photo.badge.arrow.down")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            Text(emptyPlaceholder)
                                .font(.subheadline)
                                .foregroundStyle(Color.secondary.opacity(0.45))
                        }
                    } else if f.kind == .checkbox {
                        let checked: Bool = {
                            if case .boolean(let b) = doc.values[f.id] { return b }
                            return false
                        }()
                        CurioAnimatedCheckboxGlyph(
                            isChecked: checked,
                            font: .body,
                            checkedColor: .blue,
                            uncheckedColor: Color.secondary.opacity(0.4)
                        )
                    } else if f.kind == .select && !val.isEmpty {
                        let hex = store.resolvedOptions(for: f).first(where: { $0.name == val })?.colorHex ?? "#007AFF"
                        Text(val)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Color.curioAccessibleForeground(hex: hex, colorScheme: colorScheme))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                            .background(Color(hex: hex).opacity(colorScheme == .dark ? 0.22 : 0.13), in: Capsule())
                            .lineLimit(1)
                    } else if f.kind == .attachment {
                        if case .media(let mediaRef) = doc.values[f.id] {
                            HStack(spacing: 5) {
                                Image(systemName: mediaRef.attachmentSymbolName)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Text(mediaRef.originalFilename)
                                    .font(.subheadline)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                            }
                        } else {
                            Text(emptyPlaceholder)
                                .font(.subheadline)
                                .foregroundStyle(Color.secondary.opacity(0.45))
                        }
                    } else if f.kind == .barcode {
                        let rawCode = (doc.values[f.id]?.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        if rawCode.isEmpty {
                            Text(emptyPlaceholder)
                                .font(.subheadline)
                                .foregroundStyle(Color.secondary.opacity(0.45))
                        } else {
                            CurioTableBarcodeCellBadgeView(
                                payload: rawCode,
                                symbology: f.configuration.barcodeSymbology
                            )
                        }
                    } else if isNumeric {
                        Spacer(minLength: 4)
                        Text(val.isEmpty ? emptyPlaceholder : val)
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(val.isEmpty ? Color.secondary.opacity(0.45) : Color.primary)
                            .lineLimit(1)
                    } else {
                        if f.isPrimaryTitle,
                           !cols.contains(where: { $0.kind == .image }),
                           let previewMedia = doc.resolvedCardPreviewMedia(in: collection, fields: fields) {
                            MobileVaultThumbnailView(
                                store: store,
                                mediaRef: previewMedia,
                                collectionID: collection.id,
                                preferOriginal: false,
                                maxPixelDimension: 180
                            ) { uiImg in
                                Image(uiImage: uiImg)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 44, height: 44)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            } placeholder: {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color(.tertiarySystemGroupedBackground))
                                    .frame(width: 44, height: 44)
                            }
                        }
                        Text(val.isEmpty ? emptyPlaceholder : val)
                            .font(f.isPrimaryTitle ? .body.weight(.medium) : .subheadline)
                            .foregroundStyle(val.isEmpty ? Color.secondary.opacity(0.45) : (isLink ? Color.blue : Color.primary))
                            .lineLimit(1)
                        if f.isPrimaryTitle && doc.isFavorite {
                            Image(systemName: "pin.fill")
                                .font(.caption2)
                                .foregroundStyle(Color.curioAccessibleForeground(hex: CurioSemanticAccentHex.pinned, colorScheme: colorScheme))
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(minHeight: 56)
                .frame(width: colW, alignment: isNumeric ? .trailing : .leading)
                .overlay(alignment: .trailing) {
                    Rectangle()
                        .fill(Color.primary.opacity(0.04))
                        .frame(width: 1)
                }
            }
        }
        .frame(width: canvasWidth, alignment: .leading)
    }
}

// MARK: - Native Reminders-Style Kanban Board Mode (Pinned Lane Headers + Clamped Scroll)

struct MobileInlineBoardView: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    let docs: [DocumentRecord]
    let fields: [FieldDefinition]
    let isSplitViewContentColumn: Bool
    var onNewDocument: () -> Void
    var onQuickRecipes: (DocumentRecord) -> Void
    var onShareDocument: (DocumentRecord) -> Void

    @State private var boardFieldID: UUID?

    var body: some View {
        let boardCandidates = fields.filter { $0.kind == .select || $0.kind == .checkbox }
        let activeBoardField = boardCandidates.first(where: { $0.id == boardFieldID }) ?? boardCandidates.first
        let lanes: [(title: String, colorHex: String?)] = {
            guard let bf = activeBoardField else { return [("All Documents", "#007AFF")] }
            if bf.kind == .checkbox { return [("Checked", "#34C759"), ("Unchecked", "#8E8E93")] }
            let opts = store.resolvedOptions(for: bf).map { ($0.name, Optional($0.colorHex)) }
            return opts.isEmpty ? [("All Documents", "#007AFF")] : opts + [("Uncategorized", nil)]
        }()

        GeometryReader { boardGeo in
            let hasGroupPicker = boardCandidates.count > 1
            let pickerReserve: CGFloat = hasGroupPicker ? 44 : 0
            let laneMaxHeight = max(220, boardGeo.size.height - pickerReserve - 24)

            VStack(alignment: .leading, spacing: 0) {
                if hasGroupPicker {
                    HStack {
                        Text("Group By")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Picker("Group By", selection: Binding(
                            get: { activeBoardField?.id },
                            set: { boardFieldID = $0 }
                        )) {
                            ForEach(boardCandidates) { bf in
                                Text(bf.name).tag(UUID?.some(bf.id))
                            }
                        }
                        .labelsHidden()
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                    Divider().opacity(0.45)
                }

                let docsByLane: [String: [DocumentRecord]] = {
                    guard let bf = activeBoardField else { return lanes.reduce(into: [:]) { $0[$1.title] = docs } }
                    var grouped: [String: [DocumentRecord]] = [:]
                    for d in docs {
                        let key: String
                        if bf.kind == .checkbox {
                            let checked = if case .boolean(let b) = d.values[bf.id] { b } else { false }
                            key = checked ? "Checked" : "Unchecked"
                        } else {
                            let raw = store.displayString(for: bf, on: d)
                            key = raw.isEmpty ? "Uncategorized" : raw
                        }
                        grouped[key, default: []].append(d)
                    }
                    return grouped
                }()

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(lanes, id: \.title) { lane in
                            let laneDocs = docsByLane[lane.title] ?? []
                            if lane.title != "Uncategorized" || !laneDocs.isEmpty {
                                VStack(alignment: .leading, spacing: 0) {
                                    // Pinned Lane Header (never scrolls out of view)
                                    HStack(spacing: 7) {
                                        Circle()
                                            .fill(lane.colorHex.map { Color(hex: $0) } ?? Color.secondary.opacity(0.5))
                                            .frame(width: 8.5, height: 8.5)
                                        Text(lane.title)
                                            .font(.subheadline.weight(.semibold))
                                            .lineLimit(1)
                                        Spacer()
                                        Text("\(laneDocs.count)")
                                            .font(.caption.weight(.semibold).monospacedDigit())
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(Color.primary.opacity(0.06), in: Capsule())
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)

                                    Divider().opacity(0.45)

                                    if laneDocs.isEmpty {
                                        Text("No items")
                                            .font(.footnote)
                                            .foregroundStyle(.tertiary)
                                            .frame(maxWidth: .infinity, alignment: .center)
                                            .padding(.vertical, 22)
                                    } else {
                                        ScrollView(.vertical, showsIndicators: false) {
                                            LazyVStack(spacing: 8) {
                                                ForEach(laneDocs) { doc in
                                                    let isSelectedOnPad = isSplitViewContentColumn && store.selectedDocumentID == doc.id

                                                    Group {
                                                        if isSplitViewContentColumn {
                                                            Button {
                                                                CurioMobileAppleMotion.performSelection {
                                                                    store.selectedDocumentID = doc.id
                                                                }
                                                            } label: {
                                                                boardCardContent(doc: doc, activeBoardField: activeBoardField, isSelected: isSelectedOnPad)
                                                            }
                                                            .buttonStyle(CurioMobileInteractiveCardButtonStyle())
                                                        } else {
                                                            NavigationLink {
                                                                MobileDocumentDetailView(store: store, documentID: doc.id)
                                                            } label: {
                                                                boardCardContent(doc: doc, activeBoardField: activeBoardField, isSelected: false)
                                                            }
                                                            .buttonStyle(CurioMobileInteractiveCardButtonStyle())
                                                        }
                                                    }
                                                    .contextMenu {
                                                        MobileDocumentContextMenuActions(
                                                            store: store,
                                                            document: doc,
                                                            showsShowInCollection: false,
                                                            onEditDocument: { target in
                                                                store.inlineEditingDocumentID = target.id
                                                                if isSplitViewContentColumn {
                                                                    store.selectedDocumentID = target.id
                                                                } else {
                                                                    store.collectionsNavPath.append(.document(target.id))
                                                                }
                                                            },
                                                            onNewDocument: { _ in onNewDocument() },
                                                            onQuickRecipes: onQuickRecipes,
                                                            onShareDocument: onShareDocument
                                                        )
                                                    } preview: {
                                                        MobileDocumentContextPreviewCard(store: store, document: doc)
                                                    }
                                                }
                                            }
                                            .padding(10)
                                        }
                                        .curioMobileClampedScroll(axes: .vertical)
                                    }
                                }
                                .frame(width: 264)
                                .frame(maxHeight: laneMaxHeight, alignment: .top)
                                .fixedSize(horizontal: false, vertical: laneDocs.count <= 3)
                                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
                                )
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                }
                .curioMobileClampedScroll(axes: .horizontal)
            }
            .frame(width: boardGeo.size.width, height: boardGeo.size.height, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(.systemGroupedBackground))
    }

    private func boardCardContent(doc: DocumentRecord, activeBoardField: FieldDefinition?, isSelected: Bool) -> some View {
        let activeFields = fields.filter { store.isFieldConditionallyVisible($0, on: doc) }
        let previewMedia = doc.resolvedCardPreviewMedia(in: collection, fields: activeFields)
        let previewAddress = (previewMedia == nil) ? doc.resolvedCardPreviewAddress(in: collection, fields: activeFields) : nil
        let summaryFields = fields.filter {
            $0.id != activeBoardField?.id
                && store.coreStore.shouldDisplayFieldInList($0, on: doc, collectionFields: fields)
        }

        return VStack(alignment: .leading, spacing: 7) {
            if let previewMedia {
                MobileVaultThumbnailView(
                    store: store,
                    mediaRef: previewMedia,
                    collectionID: collection.id,
                    preferOriginal: false,
                    maxPixelDimension: 320
                ) { uiImg in
                    Image(uiImage: uiImg)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 108)
                        .padding(4)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                } placeholder: {
                    EmptyView()
                }
            } else if let previewAddress {
                GeometryReader { proxy in
                    CurioCardMapPreviewStage(
                        addressValue: previewAddress,
                        accentHex: collection.accentHex,
                        stageSize: CGSize(width: max(1, proxy.size.width), height: 108)
                    )
                }
                .frame(height: 108)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(doc.primaryTitle(fields: fields))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                Spacer(minLength: 0)
                if doc.isFavorite {
                    Image(systemName: "pin.fill")
                        .font(.caption2)
                        .foregroundStyle(Color(hex: "#FF9500"))
                }
            }

            if !summaryFields.isEmpty {
                VStack(alignment: .leading, spacing: 2.5) {
                    ForEach(summaryFields) { sf in
                        let isEmpty = store.coreStore.isFieldValueEmpty(sf, on: doc)
                        let formatted = isEmpty ? "—" : store.displayString(for: sf, on: doc)
                        let lineText = sf.configuration.showCaptionInList ? "\(sf.name): \(formatted)" : formatted
                        Text(lineText)
                            .font(.caption)
                            .foregroundStyle(isEmpty ? .tertiary : .secondary)
                            .lineLimit(sf.configuration.multipleLinesInList ? 2 : 1)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(
            isSelected ? Color.accentColor.opacity(0.14) : Color(.tertiarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(isSelected ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.05), lineWidth: 1)
        )
    }
}

// MARK: - Dedicated Popup Modal Sheet for Charts on iPhone & iPad (`⋯ → Charts`)

struct MobileCollectionChartsSheet: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    let docs: [DocumentRecord]
    let fields: [FieldDefinition]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                MobileInlineChartsView(
                    store: store,
                    collection: collection,
                    docs: docs,
                    fields: fields
                )
            }
            .navigationTitle("\(collection.name) — Charts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        CurioAppleToolbarIcon("xmark")
                    }
                    .accessibilityLabel("Done")
                }
            }
        }
        .presentationSizing(.page)
        .onAppear {
            store.notifyTutorialChartsSheetVisibilityChanged(isOpen: true)
        }
        .onDisappear {
            store.notifyTutorialChartsSheetVisibilityChanged(isOpen: false)
        }
    }
}

// MARK: - Inline Workspace Charts Mode (Sentence-Bar [Bar | Donut | Trend] + Show [Metric] by [Field])

private enum MobileSimpleChartStyle: String, CaseIterable, Identifiable {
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

private enum MobileChartMetricMode: Equatable {
    case count
    case sum(UUID)
    case average(UUID)
}

private enum MobileChartGroupTarget: Equatable {
    case field(UUID)
    case eachItem
}

private final class MobileChartMemoBox {
    var profileKey: String = ""
    var profile: ChartCollectionIntelligenceProfile?
}

struct MobileInlineChartsView: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    let docs: [DocumentRecord]
    let fields: [FieldDefinition]
    var showsInlineDashboardChrome: Bool = false

    @State private var initializedCollectionID: UUID?
    @State private var visualStyle: MobileSimpleChartStyle = .bar
    @State private var metricMode: MobileChartMetricMode = .count
    @State private var groupTarget: MobileChartGroupTarget?
    @State private var selectedChartCategory: String?
    @State private var hoveredDonutCategory: String?
    @State private var showAllBreakdownRows: Bool = false
    @State private var aiRefinedProfile: ChartCollectionIntelligenceProfile?
    @State private var chartMemo = MobileChartMemoBox()
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var groupByFieldOverride: UUID?? = nil
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let accent = Color.blue
        let accessibleAccent = Color.curioAccessibleForeground(hex: "#007AFF", colorScheme: colorScheme)
        let profileKey = "\(collection.id.uuidString):\(store.coreStore.dataRevision):\(docs.count):\(docs.first?.id.uuidString ?? ""):\(docs.last?.id.uuidString ?? ""):\(fields.count)"
        let baseProfile: ChartCollectionIntelligenceProfile = {
            if chartMemo.profileKey == profileKey, let cached = chartMemo.profile { return cached }
            let analyzed = ChartFieldIntelligence.analyzeCollection(collection: collection, fields: fields, documents: docs, context: store.formulaContext)
            chartMemo.profileKey = profileKey; chartMemo.profile = analyzed
            return analyzed
        }()
        let activeProfile = (aiRefinedProfile != nil && initializedCollectionID == collection.id)
            ? (aiRefinedProfile ?? baseProfile)
            : baseProfile
        let catCandidates = activeProfile.categoryFields
        let dateCandidates = activeProfile.dateFields
        let summableCandidates = activeProfile.summableFields
        let averagableCandidates = activeProfile.averagableFields
        let numericCandidates = activeProfile.itemComparableFields

        let resolvedGroup: MobileChartGroupTarget = {
            if let current = groupTarget {
                switch current {
                case .field(let id):
                    if (catCandidates + dateCandidates).contains(where: { $0.id == id }) {
                        return current
                    }
                case .eachItem:
                    if !numericCandidates.isEmpty {
                        return .eachItem
                    }
                }
            }
            if let firstCat = catCandidates.first { return .field(firstCat.id) }
            if let firstDate = dateCandidates.first { return .field(firstDate.id) }
            return .eachItem
        }()

        let activeGroupField: FieldDefinition? = {
            if case .field(let id) = resolvedGroup {
                return (catCandidates + dateCandidates).first(where: { $0.id == id })
            }
            return nil
        }()

        let resolvedMetric: (mode: MobileChartMetricMode, field: FieldDefinition?) = {
            if resolvedGroup == .eachItem {
                switch metricMode {
                case .sum(let id), .average(let id):
                    if let f = numericCandidates.first(where: { $0.id == id }) {
                        return (.sum(f.id), f)
                    }
                case .count:
                    break
                }
                if let first = summableCandidates.first ?? numericCandidates.first {
                    return (.sum(first.id), first)
                }
                return (.count, nil)
            }
            switch metricMode {
            case .count:
                return (.count, nil)
            case .sum(let id):
                if let f = summableCandidates.first(where: { $0.id == id }), f.id != activeGroupField?.id {
                    return (.sum(f.id), f)
                }
                if let f = averagableCandidates.first(where: { $0.id == id }), f.id != activeGroupField?.id {
                    return (.average(f.id), f)
                }
            case .average(let id):
                if let f = averagableCandidates.first(where: { $0.id == id }), f.id != activeGroupField?.id {
                    return (.average(f.id), f)
                }
            }
            return (.count, nil)
        }()

        let isAverageNow: Bool = {
            if case .average = resolvedMetric.mode { return true }
            return false
        }()

        // Donut charts strictly display part-to-whole composition (Count or Total/Sum), never Averages.
        let availableStyles: [MobileSimpleChartStyle] = {
            var styles: [MobileSimpleChartStyle] = [.bar]
            if !isAverageNow {
                styles.append(.donut)
            }
            if !dateCandidates.isEmpty {
                styles.append(.trend)
            }
            return styles
        }()

        let effectiveStyle: MobileSimpleChartStyle = {
            guard availableStyles.contains(visualStyle) else { return .bar }
            if visualStyle == .trend && activeGroupField?.kind != .date {
                return .bar
            }
            if visualStyle == .donut && isAverageNow {
                return .bar
            }
            return visualStyle
        }()

        let resolvedCurrencyCode: String? = {
            guard let mf = resolvedMetric.field else { return nil }
            if let code = mf.configuration.currencyCode, !code.isEmpty {
                return code
            }
            return mf.kind == .currency ? "USD" : nil
        }()
        let formatVal: (Double) -> String = { val in
            if let code = resolvedCurrencyCode {
                return val.formatted(.currency(code: code))
            }
            return (val.isFinite && val.truncatingRemainder(dividingBy: 1) == 0 && abs(val) < 1e15)
                ? FieldValue.clampedInt64(val).formatted(.number)
                : String(format: "%.2f", val)
        }

        let singularCap = collection.resolvedItemSingularCapitalized
        let pluralCap = collection.resolvedItemPluralCapitalized
        let pluralLower = collection.resolvedItemPlural
        let countSummaryText = collection.formattedItemCount(docs.count)

        let computed = buildMobilePoints(
            resolvedGroup: resolvedGroup,
            activeGroupField: activeGroupField,
            resolvedMetric: resolvedMetric,
            temporalYearFieldIDs: activeProfile.temporalYearFieldIDs,
            formatVal: formatVal
        )
        let points = computed.points
        let totalValue = computed.overallTotal
        let totalFormatted = formatVal(totalValue)
        let isAverageMetric: Bool = {
            if case .average = resolvedMetric.mode { return true }
            return false
        }()

        let metricTitle: String = {
            if let mf = resolvedMetric.field {
                if resolvedGroup == .eachItem { return mf.name }
                return isAverageMetric ? "Avg \(mf.name)" : "Total \(mf.name)"
            }
            return "\(pluralCap) Count"
        }()
        let groupTitle = activeGroupField?.name ?? "Each \(singularCap)"
        let chartTitle = resolvedGroup == .eachItem
            ? "\(resolvedMetric.field?.name ?? pluralCap) by \(singularCap)"
            : "\(metricTitle) by \(groupTitle)"

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if showsInlineDashboardChrome && store.hasActiveQuickFilter(in: collection.id) {
                    mobileActiveFilterBanner(accessibleAccent: accessibleAccent)
                }

                mobileOverviewKPIGridSection(
                    pluralCap: pluralCap,
                    resolvedMetric: resolvedMetric,
                    isAverageMetric: isAverageMetric,
                    totalFormatted: totalFormatted,
                    activeGroupField: activeGroupField,
                    resolvedGroup: resolvedGroup,
                    points: points,
                    highestPoint: computed.highestPoint
                )

                // Section 2: Self-Contained Chart Card
                VStack(alignment: .leading, spacing: 0) {
                    let effectiveHeaderCategory = hoveredDonutCategory ?? selectedChartCategory

                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .center, spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(chartTitle)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Group {
                                    if let selCat = effectiveHeaderCategory,
                                       let selItem = points.first(where: { $0.label == selCat }) {
                                        HStack(spacing: 6) {
                                            Text("\(selItem.label): \(selItem.formatted)")
                                                .font(.footnote.weight(.medium))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            if selectedChartCategory != nil {
                                                Button {
                                                    selectedChartCategory = nil
                                                } label: {
                                                    Image(systemName: "xmark.circle.fill")
                                                        .font(.caption)
                                                        .foregroundStyle(.tertiary)
                                                }
                                                .buttonStyle(.plain)
                                                .accessibilityLabel("Clear chart selection")
                                            }
                                        }
                                    } else {
                                        let groupNoun = points.count == 1 ? "group" : "groups"
                                        Text(
                                            points.isEmpty
                                                ? countSummaryText
                                                : "\(countSummaryText) across \(points.count) \(groupNoun)"
                                        )
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                    }
                                }
                            }

                            Spacer(minLength: 4)

                            if horizontalSizeClass == .regular {
                                Picker("Chart Style", selection: Binding(
                                    get: { effectiveStyle },
                                    set: { newStyle in
                                        selectedChartCategory = nil
                                        visualStyle = newStyle
                                        if newStyle == .trend, activeGroupField?.kind != .date, let firstDate = dateCandidates.first {
                                            groupTarget = .field(firstDate.id)
                                        } else if newStyle == .donut, activeGroupField?.kind == .date, let firstCat = catCandidates.first {
                                            groupTarget = .field(firstCat.id)
                                        }
                                    }
                                )) {
                                    ForEach(availableStyles) { st in
                                        Text(st.title).tag(st)
                                    }
                                }
                                .pickerStyle(.segmented)
                                .frame(maxWidth: 220)
                                .accessibilityLabel("Chart Style")
                            }
                        }

                        if horizontalSizeClass != .regular {
                            Picker("Chart Style", selection: Binding(
                                get: { effectiveStyle },
                                set: { newStyle in
                                    selectedChartCategory = nil
                                    visualStyle = newStyle
                                    if newStyle == .trend, activeGroupField?.kind != .date, let firstDate = dateCandidates.first {
                                        groupTarget = .field(firstDate.id)
                                    } else if newStyle == .donut, activeGroupField?.kind == .date, let firstCat = catCandidates.first {
                                        groupTarget = .field(firstCat.id)
                                    }
                                }
                            )) {
                                ForEach(availableStyles) { st in
                                    Text(st.title).tag(st)
                                }
                            }
                            .pickerStyle(.segmented)
                            .accessibilityLabel("Chart Style")
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 13)

                    Divider()
                        .opacity(0.5)

                    // Integrated Single-Row Control Strip (Metric, Group by, Presets)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            HStack(spacing: 6) {
                                Text("Metric")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)

                                Menu {
                                    if !catCandidates.isEmpty || !dateCandidates.isEmpty {
                                        Button {
                                            selectedChartCategory = nil
                                            metricMode = .count
                                            if groupTarget == .eachItem {
                                                if let firstCat = catCandidates.first {
                                                    groupTarget = .field(firstCat.id)
                                                } else if let firstDate = dateCandidates.first {
                                                    groupTarget = .field(firstDate.id)
                                                }
                                            }
                                        } label: {
                                            if resolvedMetric.field == nil {
                                                Label("\(pluralCap) Count", systemImage: "checkmark")
                                            } else {
                                                Text("\(pluralCap) Count")
                                            }
                                        }
                                    }

                                    if resolvedGroup == .eachItem {
                                        if !numericCandidates.isEmpty {
                                            Section("Value Field") {
                                                ForEach(numericCandidates) { mf in
                                                    Button {
                                                        selectedChartCategory = nil
                                                        metricMode = .sum(mf.id)
                                                    } label: {
                                                        if resolvedMetric.field?.id == mf.id {
                                                            Label(mf.name, systemImage: "checkmark")
                                                        } else {
                                                            Text(mf.name)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    } else {
                                        let validSummable = summableCandidates.filter { $0.id != activeGroupField?.id }
                                        let validAveragable = averagableCandidates.filter { $0.id != activeGroupField?.id }

                                        if !validSummable.isEmpty {
                                            Section("Total (Sum)") {
                                                ForEach(validSummable) { mf in
                                                    Button {
                                                        selectedChartCategory = nil
                                                        metricMode = .sum(mf.id)
                                                    } label: {
                                                        if resolvedMetric.field?.id == mf.id && !isAverageMetric {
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
                                                        selectedChartCategory = nil
                                                        metricMode = .average(mf.id)
                                                        if visualStyle == .donut {
                                                            visualStyle = (activeGroupField?.kind == .date) ? .trend : .bar
                                                        }
                                                    } label: {
                                                        if resolvedMetric.field?.id == mf.id && isAverageMetric {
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
                                    mobileControlPillLabel(text: metricTitle)
                                }
                                .accessibilityLabel("Show metric: \(metricTitle)")
                            }

                            HStack(spacing: 6) {
                                Text("Group by")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)

                                Menu {
                                    if !catCandidates.isEmpty {
                                        Section("Categories") {
                                            ForEach(catCandidates) { cf in
                                                Button {
                                                    selectedChartCategory = nil
                                                    groupTarget = .field(cf.id)
                                                    if visualStyle == .trend { visualStyle = .bar }
                                                    if resolvedMetric.field?.id == cf.id {
                                                        metricMode = .count
                                                    }
                                                } label: {
                                                    if activeGroupField?.id == cf.id {
                                                        Label(cf.name, systemImage: "checkmark")
                                                    } else {
                                                        Text(cf.name)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    if !dateCandidates.isEmpty {
                                        Section("Dates") {
                                            ForEach(dateCandidates) { df in
                                                Button {
                                                    selectedChartCategory = nil
                                                    groupTarget = .field(df.id)
                                                    if visualStyle == .donut { visualStyle = .trend }
                                                } label: {
                                                    if activeGroupField?.id == df.id {
                                                        Label(df.name, systemImage: "checkmark")
                                                    } else {
                                                        Text(df.name)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    if !numericCandidates.isEmpty {
                                        Divider()
                                        Button {
                                            selectedChartCategory = nil
                                            groupTarget = .eachItem
                                            if visualStyle == .trend { visualStyle = .bar }
                                            if resolvedMetric.field == nil, let firstNum = numericCandidates.first {
                                                metricMode = .sum(firstNum.id)
                                            }
                                        } label: {
                                            if resolvedGroup == .eachItem {
                                                Label("Each \(singularCap)", systemImage: "checkmark")
                                            } else {
                                                Text("Each \(singularCap)")
                                            }
                                        }
                                    }
                                } label: {
                                    mobileControlPillLabel(text: groupTitle)
                                }
                                .accessibilityLabel("Group by: \(groupTitle)")
                            }

                            if activeProfile.suggestions.count >= 2 {
                                Menu {
                                    Section("Chart Presets") {
                                        ForEach(activeProfile.suggestions) { suggestion in
                                            let isCurrentSuggestion = isSuggestionActive(
                                                suggestion,
                                                effectiveStyle: effectiveStyle,
                                                resolvedMetric: resolvedMetric,
                                                resolvedGroup: resolvedGroup
                                            )
                                            Button {
                                                withAnimation(reduceMotion ? nil : .snappy(duration: 0.22, extraBounce: 0)) {
                                                    applySmartSuggestion(suggestion)
                                                }
                                            } label: {
                                                if isCurrentSuggestion {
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
                                            .font(.caption2.weight(.semibold))
                                            .symbolVariant(.none)
                                            .foregroundStyle(accessibleAccent)
                                        Text("Presets")
                                            .font(.footnote.weight(.medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Image(systemName: "chevron.down")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(.secondary)
                                    }
                                    .fixedSize(horizontal: true, vertical: false)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .background(Color(.tertiarySystemGroupedBackground), in: Capsule())
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.07), lineWidth: 0.5)
                                    )
                                }
                                .accessibilityLabel("Chart presets")
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                    }

                    Divider()
                        .opacity(0.4)

                    // Plot Canvas
                    Group {
                        if points.isEmpty {
                            Text("Add \(pluralLower) or a chartable field to visualize this collection.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, minHeight: 180)
                        } else if effectiveStyle == .donut {
                            let donutPoints = Array(points.prefix(6))
                            let effectiveDonutCategory = hoveredDonutCategory ?? selectedChartCategory
                            let activeDonutItem = effectiveDonutCategory.flatMap { sel in donutPoints.first(where: { $0.label == sel }) }

                            Chart(donutPoints, id: \.label) { item in
                                let isDimmed = effectiveDonutCategory != nil && effectiveDonutCategory != item.label
                                SectorMark(
                                    angle: .value(metricTitle, max(0.0001, item.value)),
                                    innerRadius: .ratio(0.62),
                                    angularInset: 2.0
                                )
                                .cornerRadius(5)
                                .foregroundStyle(by: .value("Category", item.label))
                                .opacity(isDimmed ? 0.34 : 1.0)
                                .accessibilityLabel(item.label)
                                .accessibilityValue("\(metricTitle): \(item.formatted)")
                            }
                            .chartBackground { proxy in
                                GeometryReader { geo in
                                    if let plotFrame = proxy.plotFrame {
                                        let rect = geo[plotFrame]
                                        CurioDonutCenterAnnotationView(
                                            plotRect: rect,
                                            innerRadiusRatio: 0.62,
                                            caption: activeDonutItem?.label ?? (isAverageMetric ? "Avg" : "Total"),
                                            valueText: activeDonutItem?.formatted ?? totalFormatted,
                                            valueColor: activeDonutItem != nil ? accessibleAccent : .primary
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
                                                    let hit = Self.hitTestMobileDonutSlice(
                                                        location: loc,
                                                        plotRect: plotRect,
                                                        innerRadiusRatio: 0.62,
                                                        slices: donutPoints
                                                    )
                                                    if hoveredDonutCategory != hit {
                                                        hoveredDonutCategory = hit
                                                    }
                                                case .ended:
                                                    if hoveredDonutCategory != nil {
                                                        hoveredDonutCategory = nil
                                                    }
                                                }
                                            }
                                            .gesture(
                                                SpatialTapGesture(coordinateSpace: .local)
                                                    .onEnded { event in
                                                        let hit = Self.hitTestMobileDonutSlice(
                                                            location: event.location,
                                                            plotRect: plotRect,
                                                            innerRadiusRatio: 0.62,
                                                            slices: donutPoints
                                                        )
                                                        if let hit {
                                                            UISelectionFeedbackGenerator().selectionChanged()
                                                            selectedChartCategory = (selectedChartCategory == hit) ? nil : hit
                                                        } else {
                                                            selectedChartCategory = nil
                                                        }
                                                    }
                                            )
                                    }
                                }
                            }
                            .frame(height: 244)
                            .onDisappear { hoveredDonutCategory = nil }
                        } else {
                            MobileResponsiveBarLineChartView(
                                points: points.map { ($0.label, $0.value, $0.formatted) },
                                metricLabel: metricTitle,
                                isLineTrend: effectiveStyle == .trend,
                                accent: accent,
                                differentiateWithoutColor: differentiateWithoutColor,
                                selectedCategory: $selectedChartCategory
                            )
                        }
                    }
                    .padding(16)
                }
                .background(
                    Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.05), lineWidth: 0.5)
                )
                .accessibilityElement(children: .contain)
                .accessibilityLabel("\(chartTitle) totaling \(totalFormatted) across \(countSummaryText).")
                .accessibilityChartDescriptor(
                    MobileChartAudioDescriptor(
                        title: chartTitle,
                        metricLabel: metricTitle,
                        totalFormatted: totalFormatted,
                        isContinuousLine: effectiveStyle == .trend,
                        points: points.map { ($0.label, $0.value, $0.formatted) }
                    )
                )

                // Section 3: Separate Breakdown Card
                if !points.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Breakdown")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(isAverageMetric ? "Average" : "Total") \(totalFormatted)")
                                .font(.caption.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }

                        mobileRankedBreakdownRows(
                            points: points,
                            totalValue: computed.shareDenominator,
                            showPercentage: !isAverageMetric,
                            accent: accent,
                            accessibleAccent: accessibleAccent
                        )
                        .background(
                            Color(.secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.05), lineWidth: 0.5)
                        )
                    }
                }
            }
            .padding(16)
        }
        .curioMobileFluidScroll(axes: .vertical, edgeFadeLength: 24)
        .background(Color(.systemGroupedBackground))
        .onAppear {
            applyMobileSmartDefaults(profile: activeProfile)
        }
        .onChange(of: collection.id) { _, _ in
            aiRefinedProfile = nil
            applyMobileSmartDefaults(profile: baseProfile, force: true)
        }
        .task(id: "\(collection.id.uuidString):\(fields.count):\(docs.count)") {
            let refined = await CurioSmartChartAIAdvisor.shared.refinedProfile(
                baseProfile: baseProfile,
                collection: collection,
                fields: fields,
                documentCount: docs.count
            )
            if !Task.isCancelled {
                aiRefinedProfile = refined
            }
        }
    }

    private func isSuggestionActive(
        _ suggestion: SmartChartSuggestion,
        effectiveStyle: MobileSimpleChartStyle,
        resolvedMetric: (mode: MobileChartMetricMode, field: FieldDefinition?),
        resolvedGroup: MobileChartGroupTarget
    ) -> Bool {
        let targetStyle: MobileSimpleChartStyle = {
            switch suggestion.style {
            case .bar: return .bar
            case .donut: return .donut
            case .trend: return .trend
            }
        }()
        guard effectiveStyle == targetStyle else { return false }
        if suggestion.usesEachItemGrouping {
            return resolvedGroup == .eachItem && resolvedMetric.field?.id == suggestion.measureFieldID
        }
        guard case .field(let gid) = resolvedGroup, gid == suggestion.groupFieldID else {
            return false
        }
        switch suggestion.aggregation {
        case .count:
            return resolvedMetric.field == nil
        case .sum:
            if case .sum(let mid) = resolvedMetric.mode { return mid == suggestion.measureFieldID }
            return false
        case .average:
            if case .average(let mid) = resolvedMetric.mode { return mid == suggestion.measureFieldID }
            return false
        }
    }

    private func applySmartSuggestion(_ suggestion: SmartChartSuggestion) {
        selectedChartCategory = nil
        hoveredDonutCategory = nil
        showAllBreakdownRows = false

        if suggestion.usesEachItemGrouping {
            groupTarget = .eachItem
        } else if let gid = suggestion.groupFieldID {
            groupTarget = .field(gid)
        }

        switch suggestion.aggregation {
        case .count:
            metricMode = .count
        case .sum:
            if let mid = suggestion.measureFieldID {
                metricMode = .sum(mid)
            } else {
                metricMode = .count
            }
        case .average:
            if let mid = suggestion.measureFieldID {
                metricMode = .average(mid)
            } else {
                metricMode = .count
            }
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

    private func applyMobileSmartDefaults(
        profile: ChartCollectionIntelligenceProfile,
        force: Bool = false
    ) {
        guard force || initializedCollectionID != collection.id else { return }
        initializedCollectionID = collection.id
        selectedChartCategory = nil
        hoveredDonutCategory = nil
        showAllBreakdownRows = false

        let catCandidates = profile.categoryFields
        let dateCandidates = profile.dateFields
        let summableCandidates = profile.summableFields
        let averagableCandidates = profile.averagableFields

        if let sumFieldID = collection.summaryEntries.compactMap(\.fieldID).first {
            if let sumMatch = summableCandidates.first(where: { $0.id == sumFieldID }) {
                metricMode = .sum(sumMatch.id)
            } else if let avgMatch = averagableCandidates.first(where: { $0.id == sumFieldID }) {
                metricMode = .average(avgMatch.id)
            } else if let curr = summableCandidates.first(where: { $0.kind == .currency }) {
                metricMode = .sum(curr.id)
            } else {
                metricMode = .count
            }
        } else if let curr = summableCandidates.first(where: { $0.kind == .currency }) {
            metricMode = .sum(curr.id)
        } else if catCandidates.isEmpty && dateCandidates.isEmpty {
            if let firstSum = summableCandidates.first {
                metricMode = .sum(firstSum.id)
            } else if let firstAvg = averagableCandidates.first {
                metricMode = .average(firstAvg.id)
            } else {
                metricMode = .count
            }
        } else {
            metricMode = .count
        }

        let chosenMeasureID: UUID? = {
            switch metricMode {
            case .count: return nil
            case .sum(let id), .average(let id): return id
            }
        }()

        if let firstCat = catCandidates.first(where: { $0.id != chosenMeasureID }) ?? catCandidates.first {
            groupTarget = .field(firstCat.id)
            visualStyle = .bar
        } else if let firstDate = dateCandidates.first {
            groupTarget = .field(firstDate.id)
            visualStyle = .trend
        } else {
            groupTarget = .eachItem
            visualStyle = .bar
        }
    }

    private struct MobilePointRow {
        let label: String
        let value: Double
        let formatted: String
        let representativeDocID: UUID?
    }

    private func buildMobilePoints(
        resolvedGroup: MobileChartGroupTarget,
        activeGroupField: FieldDefinition?,
        resolvedMetric: (mode: MobileChartMetricMode, field: FieldDefinition?),
        temporalYearFieldIDs: Set<UUID>,
        formatVal: (Double) -> String
    ) -> (points: [MobilePointRow], overallTotal: Double, shareDenominator: Double, highestPoint: MobilePointRow?) {
        let isAvg: Bool = {
            if case .average = resolvedMetric.mode { return true }
            return false
        }()

        if let df = activeGroupField, df.kind == .date {
            let cal = Calendar.current
            var minDate: Date?
            var maxDate: Date?
            for d in docs {
                if case .date(let dt) = d.values[df.id] {
                    if minDate == nil || dt < minDate! { minDate = dt }
                    if maxDate == nil || dt > maxDate! { maxDate = dt }
                }
            }
            let useYear: Bool = {
                guard let minDate, let maxDate else { return false }
                let m = cal.dateComponents([.month], from: minDate, to: maxDate).month ?? 0
                return m > 36
            }()

            var buckets: [Date: (sum: Double, count: Int, repDoc: UUID)] = [:]
            for d in docs {
                guard case .date(let raw) = d.values[df.id] else { continue }
                let comps = useYear ? cal.dateComponents([.year], from: raw) : cal.dateComponents([.year, .month], from: raw)
                guard let start = cal.date(from: comps) else { continue }
                let val: Double = {
                    if let mf = resolvedMetric.field {
                        let n = FormulaAndSummaryEngine.evaluateField(mf, for: d, in: store.formulaContext).numericValue ?? 0
                        return n.isFinite ? n : 0
                    }
                    return 1
                }()
                if var existing = buckets[start] {
                    existing.sum += val
                    existing.count += 1
                    buckets[start] = existing
                } else {
                    buckets[start] = (val, 1, d.id)
                }
            }

            let dateFmt = DateFormatter()
            dateFmt.dateFormat = useYear ? "yyyy" : "MMM yyyy"

            let orderedDates = buckets.keys.sorted()
            let rows: [MobilePointRow] = orderedDates.compactMap { dt in
                guard let b = buckets[dt] else { return nil }
                let v = isAvg ? (b.sum / Double(max(1, b.count))) : b.sum
                return MobilePointRow(
                    label: dateFmt.string(from: dt),
                    value: v,
                    formatted: formatVal(v),
                    representativeDocID: b.repDoc
                )
            }
            let capped = Array(rows.suffix(50))
            let totalSum = buckets.values.reduce(0.0) { $0 + $1.sum }
            let totalN = buckets.values.reduce(0) { $0 + $1.count }
            let overall = isAvg ? (totalN > 0 ? totalSum / Double(totalN) : 0) : totalSum
            let highest = capped.max(by: { $0.value < $1.value })
            return (capped, overall, max(0.0001, capped.reduce(0.0) { $0 + max(0, $1.value) }), highest)
        }

        if let gf = activeGroupField {
            var sums: [String: Double] = [:]
            var counts: [String: Int] = [:]
            var numericCounts: [String: Int] = [:]
            var reps: [String: UUID] = [:]
            for d in docs {
                let buckets = ChartFieldIntelligence.categoryBucketNames(
                    for: gf,
                    on: d,
                    temporalYearFieldIDs: temporalYearFieldIDs
                )
                let evalVal: Double? = {
                    guard let mf = resolvedMetric.field else { return 1.0 }
                    let v = FormulaAndSummaryEngine.evaluateField(mf, for: d, in: store.formulaContext).numericValue
                    return (v != nil && v!.isFinite) ? v : nil
                }()
                for rawBucket in buckets {
                    let key = (rawBucket == "Unassigned") ? "Uncategorized" : rawBucket
                    if reps[key] == nil { reps[key] = d.id }
                    counts[key, default: 0] += 1
                    if let evalVal {
                        sums[key, default: 0] += evalVal
                        numericCounts[key, default: 0] += 1
                    }
                }
            }
            let isYearGroup = temporalYearFieldIDs.contains(gf.id)
            let sorted = counts.keys.compactMap { key -> MobilePointRow? in
                if resolvedMetric.field != nil && (numericCounts[key] ?? 0) == 0 {
                    return nil
                }
                let denom = max(1, resolvedMetric.field != nil ? (numericCounts[key] ?? 1) : (counts[key] ?? 1))
                let s = sums[key] ?? 0
                let v = isAvg ? (s / Double(denom)) : s
                return MobilePointRow(label: key, value: v, formatted: formatVal(v), representativeDocID: reps[key])
            }
            .sorted { lhs, rhs in
                if isYearGroup, let ly = Int(lhs.label), let ry = Int(rhs.label), ly != ry {
                    return ly < ry
                }
                if lhs.value != rhs.value { return lhs.value > rhs.value }
                return lhs.label.localizedStandardCompare(rhs.label) == .orderedAscending
            }

            let capped: [MobilePointRow] = {
                guard sorted.count > 51 else { return sorted }
                let top = Array(sorted.prefix(50))
                let tailVal = sorted.dropFirst(50).reduce(0.0) { $0 + $1.value }
                return top + [MobilePointRow(label: "Other", value: tailVal, formatted: formatVal(tailVal), representativeDocID: nil)]
            }()

            let totalSum = sums.values.reduce(0.0, +)
            let totalN = counts.values.reduce(0, +)
            let overall = isAvg ? (totalN > 0 ? totalSum / Double(totalN) : 0) : (resolvedMetric.field == nil ? Double(docs.count) : totalSum)
            return (capped, overall, max(0.0001, capped.reduce(0.0) { $0 + max(0, $1.value) }), capped.first)
        }

        guard let mf = resolvedMetric.field else {
            return ([], 0, 1, nil)
        }
        var seen: [String: Int] = [:]
        let rawRows: [MobilePointRow] = docs.compactMap { (d: DocumentRecord) -> MobilePointRow? in
            let v = FormulaAndSummaryEngine.evaluateField(mf, for: d, in: store.formulaContext).numericValue ?? 0
            guard v.isFinite else { return nil }
            let base = d.primaryTitle(fields: fields)
            return MobilePointRow(label: base, value: v, formatted: formatVal(v), representativeDocID: d.id)
        }
        .sorted { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            return lhs.label.localizedStandardCompare(rhs.label) == .orderedAscending
        }
        .map { item in
            let next = (seen[item.label] ?? 0) + 1
            seen[item.label] = next
            let unique = next == 1 ? item.label : "\(item.label) (\(next))"
            return MobilePointRow(label: unique, value: item.value, formatted: item.formatted, representativeDocID: item.representativeDocID)
        }

        let capped: [MobilePointRow] = {
            guard rawRows.count > 11 else { return rawRows }
            let top = Array(rawRows.prefix(10))
            let tailSum = rawRows.dropFirst(10).reduce(0.0) { $0 + $1.value }
            return top + [MobilePointRow(label: "Other", value: tailSum, formatted: formatVal(tailSum), representativeDocID: nil)]
        }()
        let overall = rawRows.reduce(0.0) { $0 + $1.value }
        return (capped, overall, max(0.0001, overall), capped.first)
    }

    private struct MobileDashboardKPICardItem: Identifiable {
        let id: String
        let label: String
        let value: String
        let footnote: String?
    }

    private func mobileActiveFilterBanner(accessibleAccent: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal.decrease")
                .font(.caption.weight(.semibold))
                .symbolVariant(.none)
                .foregroundStyle(accessibleAccent)
                .accessibilityHidden(true)

            Text("Showing filtered subset")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer(minLength: 8)

            Button {
                store.clearQuickFilters(in: collection.id)
            } label: {
                Text("Clear Filter")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(accessibleAccent)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color(.tertiarySystemGroupedBackground), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            Color(.secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.05), lineWidth: 0.5)
        )
    }

    private func mobileOverviewKPIGridSection(
        pluralCap: String,
        resolvedMetric: (mode: MobileChartMetricMode, field: FieldDefinition?),
        isAverageMetric: Bool,
        totalFormatted: String,
        activeGroupField: FieldDefinition?,
        resolvedGroup: MobileChartGroupTarget,
        points: [MobilePointRow],
        highestPoint: MobilePointRow?
    ) -> some View {
        let baseMetrics = MobileCollectionBentoMetricsResolver.resolve(
            store: store,
            collection: collection,
            documents: docs
        )
        let kpiItems: [MobileDashboardKPICardItem] = {
            var items: [MobileDashboardKPICardItem] = []
            if baseMetrics.isEmpty {
                items.append(
                    MobileDashboardKPICardItem(
                        id: "items-count",
                        label: pluralCap,
                        value: "\(docs.count)",
                        footnote: nil
                    )
                )
            } else {
                for m in baseMetrics.prefix(3) {
                    items.append(
                        MobileDashboardKPICardItem(
                            id: m.id,
                            label: m.label,
                            value: m.value,
                            footnote: nil
                        )
                    )
                }
            }

            if let mf = resolvedMetric.field, items.count < 4 {
                let chartLabel = isAverageMetric ? "Avg \(mf.name)" : "Total \(mf.name)"
                if !items.contains(where: { $0.value == totalFormatted }) {
                    items.append(
                        MobileDashboardKPICardItem(
                            id: "active-chart-total",
                            label: chartLabel,
                            value: totalFormatted,
                            footnote: nil
                        )
                    )
                }
            }

            if items.count < 4,
               resolvedGroup != .eachItem,
               points.count >= 2,
               let top = highestPoint ?? points.first {
                let topLabel = activeGroupField.map { "Top \($0.name)" } ?? "Top Group"
                items.append(
                    MobileDashboardKPICardItem(
                        id: "top-group",
                        label: topLabel,
                        value: top.label,
                        footnote: top.formatted
                    )
                )
            }

            return Array(items.prefix(4))
        }()

        let columnCount = (horizontalSizeClass == .regular)
            ? min(max(2, kpiItems.count), 4)
            : 2
        let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: columnCount)

        return VStack(alignment: .leading, spacing: 8) {
            Text("Overview")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            LazyVGrid(columns: gridColumns, spacing: 10) {
                ForEach(kpiItems) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.label)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)

                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(item.value)
                                .font(.title3.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)

                            if let footnote = item.footnote {
                                Spacer(minLength: 4)
                                Text(footnote)
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(
                        Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.05), lineWidth: 0.5)
                    )
                }
            }
        }
    }

    private func mobileControlPillLabel(text: String) -> some View {
        HStack(spacing: 5) {
            Text(text)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Image(systemName: "chevron.up.chevron.down")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(Color(.tertiarySystemGroupedBackground), in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.07), lineWidth: 0.5)
        )
    }

    private func mobileRankedBreakdownRows(
        points: [MobilePointRow],
        totalValue: Double,
        showPercentage: Bool,
        accent: Color,
        accessibleAccent: Color
    ) -> some View {
        let cappedPoints = Array(points.prefix(20))
        let visiblePoints = showAllBreakdownRows ? cappedPoints : Array(cappedPoints.prefix(6))
        let maxPointVal = max(0.0001, cappedPoints.map { max(0, $0.value) }.max() ?? 1)

        return VStack(spacing: 0) {
            ForEach(Array(visiblePoints.enumerated()), id: \.element.label) { idx, item in
                let pct = (showPercentage && totalValue > 0)
                    ? FieldValue.clampedInt((max(0, item.value) / totalValue * 100).rounded())
                    : nil
                let fillFraction = min(1.0, max(0.04, max(0, item.value) / maxPointVal))
                let isSelected = (selectedChartCategory == item.label)

                Button {
                    if selectedChartCategory == item.label {
                        if let docID = item.representativeDocID {
                            store.selectedDocumentID = docID
                        } else {
                            selectedChartCategory = nil
                        }
                    } else {
                        selectedChartCategory = item.label
                    }
                } label: {
                    HStack(spacing: 10) {
                        Text("\(idx + 1)")
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? accessibleAccent : .secondary)
                            .frame(width: 18, alignment: .leading)

                        Text(item.label)
                            .font(.subheadline.weight(isSelected ? .semibold : .regular))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Spacer(minLength: 8)

                        if showPercentage && horizontalSizeClass == .regular {
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06))
                                    .frame(width: 72, height: 5)
                                Capsule()
                                    .fill(accent.opacity(isSelected ? 0.95 : 0.72))
                                    .frame(width: round(72 * fillFraction), height: 5)
                            }
                            .accessibilityHidden(true)
                        }

                        if let pct {
                            Text("\(pct)%")
                                .font(.footnote)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 40, alignment: .trailing)
                        }

                        Text(item.formatted)
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? accessibleAccent : .primary)
                            .frame(minWidth: 68, alignment: .trailing)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(isSelected ? accent.opacity(colorScheme == .dark ? 0.12 : 0.06) : Color.clear)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if idx < visiblePoints.count - 1 {
                    Divider().padding(.leading, 44)
                }
            }

            if cappedPoints.count > 6 {
                Divider().padding(.leading, 16)
                Button {
                    withAnimation(.spring(duration: 0.25)) {
                        showAllBreakdownRows.toggle()
                    }
                } label: {
                    HStack {
                        Text(showAllBreakdownRows ? "Show Less" : "Show All (\(cappedPoints.count))")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(accessibleAccent)
                        Spacer()
                        Image(systemName: showAllBreakdownRows ? "chevron.up" : "chevron.down")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private static func hitTestMobileDonutSlice(
        location: CGPoint,
        plotRect: CGRect,
        innerRadiusRatio: CGFloat,
        slices: [MobilePointRow]
    ) -> String? {
        guard !slices.isEmpty, plotRect.width > 0, plotRect.height > 0 else { return nil }
        let center = CGPoint(x: plotRect.midX, y: plotRect.midY)
        let outerRadius = min(plotRect.width, plotRect.height) * 0.5
        let innerRadius = outerRadius * innerRadiusRatio
        let dx = location.x - center.x
        let dy = location.y - center.y
        let dist = hypot(dx, dy)
        guard dist >= innerRadius, dist <= outerRadius else { return nil }
        var angleRadians = atan2(dx, -dy)
        if angleRadians < 0 { angleRadians += 2 * .pi }
        let total = slices.reduce(0.0) { $0 + max(0.0001, $1.value) }
        guard total > 0 else { return nil }
        let targetAngle = (angleRadians / (2 * .pi)) * total
        var running = 0.0
        for slice in slices {
            let next = running + max(0.0001, slice.value)
            if targetAngle >= running && targetAngle <= next {
                return slice.label
            }
            running = next
        }
        return nil
    }
}

struct MobileResponsiveBarLineChartView: View {
    let points: [(label: String, value: Double, formatted: String)]
    let metricLabel: String
    let isLineTrend: Bool
    let accent: Color
    let differentiateWithoutColor: Bool
    @Binding var selectedCategory: String?

    @State private var containerWidth: CGFloat = 340
    @State private var hoveredCategory: String?

    private func categoryCenterX(for label: String, in proxy: ChartProxy) -> CGFloat? {
        if let range = proxy.positionRange(forX: label) {
            return (range.lowerBound + range.upperBound) * 0.5
        }
        return proxy.position(forX: label)
    }

    private func hitTestMark(
        at loc: CGPoint,
        in plotRect: CGRect,
        barWidth: CGFloat,
        barGeometries: [(label: String, centerX: CGFloat, topY: CGFloat, bottomY: CGFloat)],
        pointCoords: [(label: String, x: CGFloat, y: CGFloat)]
    ) -> String? {
        let plotX = loc.x - plotRect.minX
        let plotY = loc.y - plotRect.minY
        if isLineTrend {
            let hitRadius: CGFloat = 13
            guard plotX >= -hitRadius, plotX <= plotRect.width + hitRadius,
                  plotY >= -hitRadius, plotY <= plotRect.height + hitRadius else {
                return nil
            }
            var bestLabel: String?
            var bestDist = hitRadius
            for pt in pointCoords {
                let d = hypot(plotX - pt.x, plotY - pt.y)
                if d <= bestDist {
                    bestDist = d
                    bestLabel = pt.label
                }
            }
            return bestLabel
        } else {
            guard plotX >= 0, plotX <= plotRect.width,
                  plotY >= 0, plotY <= plotRect.height else {
                return nil
            }
            let halfWidth = barWidth * 0.5
            for bar in barGeometries {
                guard abs(plotX - bar.centerX) <= halfWidth else { continue }
                let lowY = min(bar.topY, bar.bottomY)
                let highY = max(bar.topY, bar.bottomY)
                guard highY - lowY >= 0.5 else { continue }
                if plotY >= lowY && plotY <= highY {
                    return bar.label
                }
            }
            return nil
        }
    }

    var body: some View {
        let count = max(1, points.count)
        let yAxisReserve: CGFloat = 48
        let minCategoryStep: CGFloat = 118
        let naturalWidth = CGFloat(count) * minCategoryStep + yAxisReserve
        let plotWidth = min(5_400, max(containerWidth, naturalWidth))
        let actualStep = max(48, (plotWidth - yAxisReserve) / CGFloat(count))
        let labelWidth = min(104, max(32, actualStep - 16))
        let barWidth = min(40, max(12, actualStep * 0.36))
        let needsScroll = plotWidth > containerWidth + 4
        let maxVal = points.map(\.value).max() ?? 0
        let yUpper = maxVal > 0 ? maxVal * 1.22 : 1.0
        let emphasizedCategory = hoveredCategory ?? selectedCategory

        let chartPlot = Chart(points, id: \.label) { item in
            let isSelected = (emphasizedCategory == item.label)
            let isDimmed = (emphasizedCategory != nil && !isSelected)

            if isLineTrend {
                AreaMark(
                    x: .value("Category", item.label),
                    y: .value(metricLabel, max(0, item.value))
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(
                    LinearGradient(
                        colors: [accent.opacity(0.24), accent.opacity(0.01)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                LineMark(
                    x: .value("Category", item.label),
                    y: .value(metricLabel, max(0, item.value))
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(accent)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))

                PointMark(
                    x: .value("Category", item.label),
                    y: .value(metricLabel, max(0, item.value))
                )
                .symbolSize(isSelected ? 92 : 50)
                .foregroundStyle(accent)
                .opacity(isDimmed ? 0.42 : 1.0)
                .accessibilityLabel(item.label)
                .accessibilityValue("\(metricLabel): \(item.formatted)")
            } else {
                BarMark(
                    x: .value("Category", item.label),
                    y: .value(metricLabel, max(0, item.value)),
                    width: .fixed(barWidth)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [accent.opacity(isDimmed ? 0.32 : 0.96), accent.opacity(isDimmed ? 0.20 : 0.70)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .cornerRadius(7, style: .continuous)
                .accessibilityLabel(item.label)
                .accessibilityValue("\(metricLabel): \(item.formatted)")
            }
        }
        .chartYScale(domain: 0...yUpper)
        .chartOverlay { proxy in
            GeometryReader { geo in
                if let plotFrame = proxy.plotFrame {
                    let plotRect = geo[plotFrame]
                    let yZero = proxy.position(forY: 0.0) ?? plotRect.height
                    let barGeoms: [(label: String, centerX: CGFloat, topY: CGFloat, bottomY: CGFloat)] = points.compactMap { pt in
                        guard let cx = categoryCenterX(for: pt.label, in: proxy),
                              let yTop = proxy.position(forY: max(0, pt.value)) else { return nil }
                        return (pt.label, cx, yTop, yZero)
                    }
                    let ptCoords: [(label: String, x: CGFloat, y: CGFloat)] = points.compactMap { pt in
                        guard let cx = categoryCenterX(for: pt.label, in: proxy),
                              let py = proxy.position(forY: max(0, pt.value)) else { return nil }
                        return (pt.label, cx, py)
                    }

                    ZStack {
                        Color.clear
                            .contentShape(Rectangle())
                            .onContinuousHover(coordinateSpace: .local) { phase in
                                switch phase {
                                case .active(let loc):
                                    let hit = hitTestMark(
                                        at: loc,
                                        in: plotRect,
                                        barWidth: barWidth,
                                        barGeometries: barGeoms,
                                        pointCoords: ptCoords
                                    )
                                    if hoveredCategory != hit {
                                        hoveredCategory = hit
                                    }
                                case .ended:
                                    if hoveredCategory != nil {
                                        hoveredCategory = nil
                                    }
                                }
                            }
                            .gesture(
                                SpatialTapGesture(coordinateSpace: .local)
                                    .onEnded { event in
                                        let hit = hitTestMark(
                                            at: event.location,
                                            in: plotRect,
                                            barWidth: barWidth,
                                            barGeometries: barGeoms,
                                            pointCoords: ptCoords
                                        )
                                        if let hit {
                                            UISelectionFeedbackGenerator().selectionChanged()
                                            selectedCategory = (selectedCategory == hit) ? nil : hit
                                        } else {
                                            selectedCategory = nil
                                        }
                                    }
                            )

                        if let activeCat = emphasizedCategory,
                           let pt = points.first(where: { $0.label == activeCat }) {
                            let anchor: CGPoint? = {
                                if isLineTrend, let c = ptCoords.first(where: { $0.label == activeCat }) {
                                    return CGPoint(x: plotRect.minX + c.x, y: plotRect.minY + c.y)
                                }
                                if let b = barGeoms.first(where: { $0.label == activeCat }) {
                                    return CGPoint(x: plotRect.minX + b.centerX, y: plotRect.minY + min(b.topY, b.bottomY))
                                }
                                return nil
                            }()
                            if let anchor {
                                let clampedX = min(max(56, anchor.x), max(56, geo.size.width - 56))
                                let clampedY = max(14, anchor.y - 16)
                                HStack(spacing: 4) {
                                    Text(pt.label)
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                    Text(pt.formatted)
                                        .font(.caption2.weight(.bold))
                                        .monospacedDigit()
                                        .foregroundStyle(accent)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(Color(.tertiarySystemBackground), in: Capsule())
                                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75))
                                .position(x: clampedX, y: clampedY)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                            }
                        }
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.75, dash: [3, 4]))
                    .foregroundStyle(Color.primary.opacity(0.10))
                AxisValueLabel()
                    .font(.caption2)
            }
        }
        .chartXAxis {
            AxisMarks(values: points.map(\.label)) { value in
                if let label = value.as(String.self) {
                    let isSelected = (selectedCategory == label)
                    AxisValueLabel {
                        Text(label)
                            .font(.caption2.weight(isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .truncationMode(.tail)
                            .frame(width: labelWidth, alignment: .top)
                            .padding(.top, 5)
                    }
                }
            }
        }
        .frame(width: plotWidth, height: 274)
        .padding(.top, 8)

        Group {
            if needsScroll {
                ScrollView(.horizontal, showsIndicators: false) {
                    chartPlot
                }
                .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 28)
            } else {
                chartPlot
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            if newWidth > 120, abs(newWidth - containerWidth) > 0.5 {
                containerWidth = newWidth
            }
        }
    }
}
