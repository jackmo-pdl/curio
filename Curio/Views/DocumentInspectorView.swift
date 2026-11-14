import AppKit
import CurioCore
import SwiftUI

// MARK: - Shared Top-Right Global Search Trigger Pill (Apple Notes Unified Top Bar Pattern)

public struct CurioGlobalSearchPill: View {
    @Bindable var store: WorkspaceStore

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        Button {
            CurioFocusHelper.resignActiveTextInput()
            store.commandPaletteInitialTab = 0
            store.showCommandPaletteSheet = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.tertiary)
                Text("Search")
                    .font(.system(size: 12.5, weight: .regular))
                    .foregroundStyle(.secondary.opacity(0.65))
                Spacer(minLength: 10)
                Text("⌘K")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.tertiary.opacity(0.85))
            }
            .padding(.horizontal, 11)
            .frame(width: 148, height: 28)
            .curioLiquidGlassCapsule(interactive: true)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .help("Search All Collections & Online Catalog (⌘K)")
        .accessibilityLabel("Search All Collections")
    }
}

// MARK: - MediaVault In-Memory Decoded Image Cache & Thumbnail Loader

@MainActor
public enum CurioImageMemoryCache {
    public static let shared: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 256
        return cache
    }()

    public static func evictAll() {
        shared.removeAllObjects()
    }
}

/// Lightweight wrapping flow layout (`macOS 15+`) so `Set` tags and chips wrap cleanly during narrow column resizing.
public struct CurioWrappingFlowLayout: Layout {
    public var horizontalSpacing: CGFloat
    public var verticalSpacing: CGFloat

    public init(horizontalSpacing: CGFloat = 6, verticalSpacing: CGFloat = 6) {
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            usedWidth = max(usedWidth, currentX + size.width)
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + horizontalSpacing
        }

        return CGSize(width: proposal.width ?? usedWidth, height: currentY + rowHeight)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                anchor: .topLeading,
                proposal: ProposedViewSize(size)
            )
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + horizontalSpacing
        }
    }
}

public struct VaultThumbnailImage: View {
    public let mediaRef: MediaReference
    public let vault: MediaVault
    public var preferOriginal: Bool = false
    public var contentMode: ContentMode = .fill

    public init(
        mediaRef: MediaReference,
        vault: MediaVault,
        preferOriginal: Bool = false,
        contentMode: ContentMode = .fill
    ) {
        self.mediaRef = mediaRef
        self.vault = vault
        self.preferOriginal = preferOriginal
        self.contentMode = contentMode
    }

    public var body: some View {
        if let nsImage = loadNSImage() {
            Image(nsImage: nsImage)
                .resizable()
                .aspectRatio(contentMode: contentMode)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
                Image(systemName: "photo")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func loadNSImage() -> NSImage? {
        let key = "\(mediaRef.sha256)-\(preferOriginal ? "orig" : "thumb")" as NSString
        if let cached = CurioImageMemoryCache.shared.object(forKey: key) {
            return cached
        }

        let decKey = CurioAppEnvironment.shared.activeStore.vaultKeyManager.unlockedSymmetricKey

        if preferOriginal,
           let origData = try? vault.loadImageData(for: mediaRef, preferOriginal: true, decryptionKey: decKey),
           let img = NSImage(data: origData),
           img.isValid {
            CurioImageMemoryCache.shared.setObject(img, forKey: key)
            return img
        }
        if let thumbData = try? vault.loadImageData(for: mediaRef, preferOriginal: false, decryptionKey: decKey),
           let img = NSImage(data: thumbData),
           img.isValid {
            CurioImageMemoryCache.shared.setObject(img, forKey: key)
            return img
        }
        if let origData = try? vault.loadImageData(for: mediaRef, preferOriginal: true, decryptionKey: decKey),
           let img = NSImage(data: origData),
           img.isValid {
            CurioImageMemoryCache.shared.setObject(img, forKey: key)
            return img
        }
        return nil
    }
}

// MARK: - Column 3: Collections Database Document Detail Column

public struct DocumentDetailColumnView: View {
    @Bindable var store: WorkspaceStore
    @State private var revealedSecrets: [UUID: String] = [:]
    @State private var copiedShortIDFeedback: Bool = false

    public init(store: WorkspaceStore) {
        self.store = store
    }

    public var body: some View {
        Group {
            if let doc = store.primarySelectedDocument,
               let docCol = store.collections.first(where: { $0.id == doc.collectionID }),
               store.isCollectionUnlocked(docCol) {
                populatedDetailView(doc: doc, collection: docCol)
            } else {
                emptyPlaceholderDetailView
            }
        }
    }

    // MARK: - Calm Empty Placeholder State (Preserves Fixed Top-Right Global Search Bar!)

    private var emptyPlaceholderDetailView: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Spacer()
                CurioGlobalSearchPill(store: store)
            }
            .padding(.horizontal, 16)
            .frame(height: CurioTopBarMetrics.height)

            VStack(spacing: 14) {
                RoundedRectangle(cornerRadius: CurioConcentricMetrics.cardRadius, style: .continuous)
                    .fill(Color.primary.opacity(0.035))
                    .frame(height: 78)
                RoundedRectangle(cornerRadius: CurioConcentricMetrics.cardRadius, style: .continuous)
                    .fill(Color.primary.opacity(0.035))
                    .frame(height: 94)
                RoundedRectangle(cornerRadius: CurioConcentricMetrics.cardRadius, style: .continuous)
                    .fill(Color.primary.opacity(0.035))
                    .frame(height: 78)
                RoundedRectangle(cornerRadius: CurioConcentricMetrics.cardRadius, style: .continuous)
                    .fill(Color.primary.opacity(0.035))
                    .frame(height: 52)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
    }

    // MARK: - Populated Read-Mode Grouped Cards View (Full-Height Scroll Beneath Unified Top Bar)

    private func populatedDetailView(doc: DocumentRecord, collection: CollectionSchema) -> some View {
        let fields = store.fieldsByCollection[collection.id] ?? []
        let title = doc.primaryTitle(fields: fields)
        let cardGroups = store.groupedFieldCards(for: collection.id, includeHidden: false, editableOnly: false)

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(cardGroups.enumerated()), id: \.offset) { _, group in
                    VStack(alignment: .leading, spacing: 6) {
                        if collection.groupingMode == .sections,
                           let first = group.first,
                           let secTitle = first.configuration.sectionTitle,
                           !secTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            CurioSectionHeader(secTitle, subtitle: first.configuration.sectionDescription, horizontalInset: 16)
                        }

                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(group.enumerated()), id: \.element.id) { idx, field in
                                detailFieldRow(field: field, doc: doc, collection: collection)
                                if idx < group.count - 1 {
                                    Divider()
                                        .padding(.leading, 16)
                                }
                            }
                        }
                        .curioGroupedCard(cornerRadius: CurioConcentricMetrics.cardRadius)
                    }
                }

                // Bottom Short ID Card (Exact match to Collections Database + unobvious terminology tooltip)
                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Text("Short ID")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.primary)
                        CurioInfoTooltipButton(
                            title: "Short ID",
                            message: "Permanent 6-character record identifier used for curio:// deep links, Siri Shortcuts actions, and duplicate-free Spreadsheet Sync.",
                            example: "curio://document?id=\(doc.shortID)"
                        )
                    }

                    Spacer()

                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(doc.shortID, forType: .string)
                        copiedShortIDFeedback = true
                        Task {
                            try? await Task.sleep(for: .seconds(1.5))
                            copiedShortIDFeedback = false
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(copiedShortIDFeedback ? "Copied" : doc.shortID)
                                .font(.system(size: 13.5, weight: .regular, design: .monospaced))
                                .foregroundStyle(.secondary)
                            Image(systemName: copiedShortIDFeedback ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .help("Click to copy Short ID")
                    .accessibilityLabel("Short ID \(doc.shortID). Click to copy.")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 13)
                .curioGroupedCard(cornerRadius: CurioConcentricMetrics.cardRadius)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .curioFluidScroll {
            detailFloatingHeaderBar(title: title, doc: doc, collection: collection)
        }
        .onChange(of: doc.id) { _, _ in
            revealedSecrets.removeAll()
        }
    }

    // MARK: - Column 3 Unified Top Bar (Pure Single-Row HStack: Title | `[⋯, Edit]` | Global `🔍 Search ⌘K`)

    private func detailFloatingHeaderBar(title: String, doc: DocumentRecord, collection: CollectionSchema) -> some View {
        HStack(spacing: 10) {
            if store.showingFavoritesOnly {
                Button {
                    CurioFocusHelper.resignActiveTextInput()
                    store.selectCollection(collection.id, selectingDocumentID: doc.id)
                } label: {
                    HStack(spacing: 4) {
                        Text(collection.name)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .curioLiquidGlassCapsule()
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .help("Open in \(collection.name)")
                .accessibilityLabel("Open in \(collection.name)")
            }

            Text(title)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)

            Spacer(minLength: 8)

            CurioGlassCluster(spacing: 6) {
                documentActionsMenu(doc: doc, collection: collection)

                Button {
                    CurioFocusHelper.resignActiveTextInput()
                    store.beginEditDocumentSheet(for: doc.id)
                } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 13.5, weight: .medium))
                        .frame(width: 24, height: 22)
                }
                .curioGlassButton(shape: .circle)
                .keyboardShortcut("e", modifiers: [.command])
                .help("Edit Document (⌘E)")
                .accessibilityLabel("Edit Document")
            }

            CurioGlobalSearchPill(store: store)
        }
        .padding(.horizontal, 16)
        .frame(height: CurioTopBarMetrics.height)
    }

    // MARK: - Column 3 `⋯` Document Menu

    private func documentActionsMenu(doc: DocumentRecord, collection: CollectionSchema) -> some View {
        Menu {
            Button {
                store.closeActiveDocument()
            } label: {
                Text("Close")
            }

            Divider()

            Button {
                let text = store.formattedDocumentSummaryText(for: doc)
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                store.alertBannerMessage = "Copied document summary to clipboard."
            } label: {
                Label("Copy Summary", systemImage: "square.and.arrow.up")
            }

            Button {
                let urlStr = "curio://document?id=\(doc.shortID)"
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(urlStr, forType: .string)
                store.alertBannerMessage = "Copied link to clipboard."
            } label: {
                Label("Copy Link", systemImage: "link")
            }

            Button {
                let fields = store.fieldsByCollection[collection.id] ?? []
                let data = SpreadsheetBridgeCodec.encodeJSONRecordsData(
                    collection: collection,
                    fields: fields,
                    documents: [doc],
                    context: store.formulaContext
                )
                if let str = String(data: data, encoding: .utf8) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(str, forType: .string)
                    store.alertBannerMessage = "Copied document JSON to clipboard."
                }
            } label: {
                Label("Copy JSON", systemImage: "curlybraces")
            }

            Button {
                printDocumentSummary(doc)
            } label: {
                Label("Print…", systemImage: "printer")
            }

            Divider()

            Button {
                store.regenerateShortID(docID: doc.id)
            } label: {
                Label("New Short ID", systemImage: "arrow.triangle.2.circlepath.circle")
            }

            Divider()

            Button {
                store.toggleFavorite(docID: doc.id)
            } label: {
                Label(doc.isFavorite ? "Unpin" : "Pin", systemImage: doc.isFavorite ? "pin.slash" : "pin")
            }

            Button {
                _ = store.duplicateDocument(docID: doc.id)
            } label: {
                Label("Duplicate", systemImage: "plus.square.on.square")
            }

            Divider()

            Button(role: .destructive) {
                store.deleteDocuments(ids: [doc.id])
            } label: {
                Label("Delete", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13.5, weight: .medium))
                .frame(width: 24, height: 22)
        }
        .curioGlassButton(shape: .circle)
        .menuIndicator(.hidden)
        .help("Document Actions")
        .accessibilityLabel("Document Actions")
    }

    // MARK: - Individual Read-Mode Field Presentation Inside Grouped Card

    @ViewBuilder
    private func detailFieldRow(field: FieldDefinition, doc: DocumentRecord, collection: CollectionSchema) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text(field.name)
                    .font(.system(size: 12.5, weight: .regular))
                    .foregroundStyle(.secondary)

                if let tooltip = detailFieldTooltipInfo(for: field) {
                    CurioInfoTooltipButton(
                        title: tooltip.title,
                        message: tooltip.message,
                        example: tooltip.example
                    )
                }
            }

            fieldValueBody(field: field, doc: doc, collection: collection)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func detailFieldTooltipInfo(for field: FieldDefinition) -> (title: String, message: String, example: String?)? {
        switch field.kind {
        case .formula:
            let expr = field.configuration.formulaExpression?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return (
                title: "\(field.name) · Formula",
                message: "Computed automatically from this document and any linked relationships.",
                example: expr.isEmpty ? field.kind.tooltipExample : expr
            )
        case .summary:
            let fn = field.configuration.rollupFunction ?? .count
            let colFields = store.fieldsByCollection[field.collectionID] ?? []
            let linkName = colFields.first(where: { $0.id == field.configuration.rollupLinkFieldID })?.name ?? "Linked Documents"
            let targetProp = field.configuration.rollupTargetFieldName ?? ""
            let detail = fn == .count
                ? "Counts linked documents in \"\(linkName)\"."
                : "Computes \(fn.displayName) of \"\(targetProp.isEmpty ? "field" : targetProp)\" across linked documents in \"\(linkName)\"."
            return (
                title: "\(field.name) · Summary Rollup",
                message: detail,
                example: fn == .count ? "COUNT(\(linkName))" : "\(fn.displayName.uppercased())(\(linkName) → \(targetProp))"
            )
        case .inverseRelationship:
            let srcCol = store.collections.first(where: { $0.id == field.configuration.inverseSourceCollectionID })
            let srcFields = srcCol.flatMap { store.fieldsByCollection[$0.id] } ?? []
            let srcField = srcFields.first(where: { $0.id == field.configuration.inverseSourceFieldID })
            let msg: String = {
                if let srcCol, let srcField {
                    return "Automatically lists every document in \"\(srcCol.name)\" whose \"\(srcField.name)\" field links here."
                }
                return field.kind.tooltipExplanation
            }()
            return (
                title: "\(field.name) · Inverse Relationship",
                message: msg,
                example: srcCol != nil && srcField != nil ? "\(srcCol!.name).\(srcField!.name) → This Document" : nil
            )
        default:
            return nil
        }
    }

    @ViewBuilder
    private func fieldValueBody(field: FieldDefinition, doc: DocumentRecord, collection: CollectionSchema) -> some View {
        let rawVal = doc.values[field.id] ?? .empty

        switch field.kind {
        case .image:
            if case .media(let mediaRef) = rawVal {
                let innerRadius = CurioConcentricMetrics.innerRadius(
                    outer: CurioConcentricMetrics.cardRadius,
                    padding: 4,
                    minimum: 10
                )
                VaultThumbnailImage(mediaRef: mediaRef, vault: store.mediaVault, preferOriginal: true, contentMode: .fit)
                    .frame(maxWidth: 164, maxHeight: 124, alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: innerRadius, style: .continuous))
                    .padding(.top, 2)
            } else {
                Text("—")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.tertiary)
            }

        case .checkbox:
            let checked: Bool = {
                if case .boolean(let b) = rawVal { return b }
                return false
            }()
            Button {
                store.updateDocumentValue(docID: doc.id, fieldID: field.id, value: .boolean(!checked))
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(checked ? Color.accentColor : Color.secondary)
                    Text(checked ? "Yes" : "No")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(.primary)
                }
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .accessibilityLabel("\(field.name): \(checked ? "Yes" : "No")")

        case .rating:
            let stars: Int = {
                if case .integer(let i) = rawVal { return max(0, min(5, Int(i))) }
                if case .decimal(let d) = rawVal { return max(0, min(5, Int(d.rounded()))) }
                return 0
            }()
            HStack(spacing: 4) {
                ForEach(1...5, id: \.self) { index in
                    Button {
                        let next = (stars == index) ? 0 : index
                        store.updateDocumentValue(docID: doc.id, fieldID: field.id, value: next == 0 ? .empty : .integer(Int64(next)))
                    } label: {
                        Image(systemName: index <= stars ? "star.fill" : "star")
                            .font(.system(size: 14))
                            .foregroundStyle(index <= stars ? Color.orange : Color.secondary.opacity(0.35))
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .accessibilityLabel("Set \(field.name) to \(index) star\(index == 1 ? "" : "s")")
                }
            }

        case .select:
            let selected = rawVal.stringValue
            if selected.isEmpty {
                Text("—")
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(.tertiary)
            } else {
                let optColor = store.resolvedOptions(for: field).first(where: { $0.name == selected })?.colorHex
                HStack(spacing: 7) {
                    if let optColor {
                        Circle()
                            .fill(Color(hex: optColor))
                            .frame(width: 8, height: 8)
                    }
                    Text(selected)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(.primary)
                }
            }

        case .multiSelect:
            let tags: [String] = {
                if case .multiSelect(let arr) = rawVal { return arr }
                return []
            }()
            if tags.isEmpty {
                Text("—")
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(.tertiary)
            } else {
                let opts = store.resolvedOptions(for: field)
                CurioWrappingFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(tags, id: \.self) { tag in
                        let hex = opts.first(where: { $0.name == tag })?.colorHex ?? "#007AFF"
                        HStack(spacing: 5) {
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 6, height: 6)
                            Text(tag)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color(hex: hex))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3.5)
                        .background(Color(hex: hex).opacity(0.12), in: Capsule())
                    }
                }
            }

        case .color:
            let hex = rawVal.stringValue
            if hex.isEmpty {
                Text("—")
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(.tertiary)
            } else {
                HStack(spacing: 8) {
                    Circle()
                        .fill(Color(hex: hex))
                        .frame(width: 16, height: 16)
                        .overlay(Circle().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75))
                    Text(hex.uppercased())
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                }
            }

        case .url:
            let s = rawVal.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if let url = URL(string: s.contains("://") ? s : "https://\(s)"), !s.isEmpty {
                Link(destination: url) {
                    HStack(spacing: 4) {
                        Text(s)
                            .font(.system(size: 14.5, weight: .semibold))
                            .lineLimit(1)
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundStyle(Color.accentColor)
                }
            } else {
                Text("—").font(.system(size: 14.5, weight: .medium)).foregroundStyle(.tertiary)
            }

        case .email:
            let s = rawVal.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if let url = URL(string: "mailto:\(s)"), !s.isEmpty {
                Link(s, destination: url)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
            } else {
                Text("—").font(.system(size: 14.5, weight: .medium)).foregroundStyle(.tertiary)
            }

        case .secret:
            if case .secret(let env) = rawVal {
                HStack(spacing: 10) {
                    if let clear = revealedSecrets[field.id] {
                        Text(clear)
                            .font(.system(size: 14, weight: .semibold, design: .monospaced))
                            .textSelection(.enabled)
                    } else {
                        Text("••••••••••••")
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(.primary)
                    }
                    Spacer()
                    Button(revealedSecrets[field.id] == nil ? "Reveal" : "Hide") {
                        toggleRevealSecret(field: field, doc: doc, envelope: env)
                    }
                    .curioPillButton(compact: true)

                    if let clear = revealedSecrets[field.id] {
                        Button("Copy") {
                            ConcealedClipboard.copySecret(clear)
                            store.alertBannerMessage = "Copied password (concealed & clears in 30s)."
                        }
                        .curioPillButton(compact: true)
                    }
                }
            } else {
                Text("—")
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(.tertiary)
            }

        case .documentReference, .documents, .inverseRelationship:
            let linkedDocs = FormulaAndSummaryEngine.resolveLinkedDocuments(
                for: field,
                on: doc,
                in: store.formulaContext
            )
            if linkedDocs.isEmpty {
                Text("—")
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(.tertiary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(linkedDocs) { targetDoc in
                        let targetFields = store.fieldsByCollection[targetDoc.collectionID] ?? []
                        let targetCol = store.collections.first(where: { $0.id == targetDoc.collectionID })
                        Button {
                            CurioFocusHelper.resignActiveTextInput()
                            store.navigateToDocument(id: targetDoc.id)
                        } label: {
                            HStack(spacing: 6) {
                                Text(targetDoc.primaryTitle(fields: targetFields))
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Color.accentColor)
                                    .lineLimit(1)
                                if let targetCol, targetCol.id != collection.id {
                                    Text(targetCol.name)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background(Color.primary.opacity(0.055), in: Capsule())
                                }
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(Color.accentColor.opacity(0.75))
                            }
                            .padding(.vertical, 2)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                        .help("Open \(targetDoc.primaryTitle(fields: targetFields))")
                    }
                }
            }

        default:
            let formatted = store.displayString(for: field, on: doc)
            if formatted.isEmpty {
                Text("—")
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(.tertiary)
            } else {
                Text(formatted)
                    .font(.system(size: 14.5, weight: field.kind == .multilineText ? .regular : .semibold))
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func toggleRevealSecret(field: FieldDefinition, doc: DocumentRecord, envelope: EncryptedSecretEnvelope) {
        if revealedSecrets[field.id] != nil {
            revealedSecrets.removeValue(forKey: field.id)
            return
        }
        Task {
            let authed = (try? await BiometricGate.authenticate(reason: "Reveal \"\(field.name)\"")) ?? false
            guard authed else { return }
            if let plaintext = try? store.cipher.decrypt(
                envelope: envelope,
                collectionID: doc.collectionID,
                fieldID: field.id
            ) {
                revealedSecrets[field.id] = plaintext
            }
        }
    }

    private func printDocumentSummary(_ doc: DocumentRecord) {
        let text = store.formattedDocumentSummaryText(for: doc)
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 468, height: 648))
        textView.string = text
        textView.font = NSFont.systemFont(ofSize: 12)
        let printOp = NSPrintOperation(view: textView)
        printOp.run()
    }
}
