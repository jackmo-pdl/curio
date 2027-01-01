import CurioCore
import SwiftUI
import TipKit
import UIKit
import UniformTypeIdentifiers

// MARK: - Shared Uniform 4:3 iOS & iPadOS Gallery Card (`Framed` Default + WCAG `Pill Overlay`)

struct MobileUniformGalleryCardView: View {
    @Bindable var store: MobileWorkspaceStore
    let document: DocumentRecord
    let collection: CollectionSchema
    let fields: [FieldDefinition]
    let cardStyle: GalleryCardStyle
    var isSelected: Bool = false
    var showCollectionSubtitle: Bool = false
    var showsPinBadge: Bool? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    private let cardRadius: CGFloat = 14
    private let framedPadding: CGFloat = 8
    private let pillOverlayPadding: CGFloat = 7
    private let footerHeight: CGFloat = 44

    private func computeSubtitle(context: FormulaEvaluationContext) -> (text: String, isRelatedLink: Bool)? {
        if showCollectionSubtitle {
            return (collection.name, false)
        }
        let visibleListFields = fields.filter {
            store.coreStore.shouldDisplayFieldInList($0, on: document, collectionFields: fields, context: context)
        }
        let subField = visibleListFields.first(where: { !store.coreStore.isFieldValueEmpty($0, on: document, context: context) })
            ?? visibleListFields.first
        guard let sf = subField else { return nil }
        let isEmpty = store.coreStore.isFieldValueEmpty(sf, on: document, context: context)
        let fieldVal: String
        if isEmpty {
            fieldVal = sf.configuration.showCaptionInList ? "\(sf.name): —" : "—"
        } else {
            let raw = store.displayString(for: sf, on: document).trimmingCharacters(in: .whitespacesAndNewlines)
            if raw.isEmpty {
                fieldVal = sf.configuration.showCaptionInList ? "\(sf.name): —" : "—"
            } else {
                fieldVal = sf.configuration.showCaptionInList ? "\(sf.name): \(raw)" : raw
            }
        }
        guard !fieldVal.isEmpty else { return nil }
        let isLink: Bool = {
            guard !isEmpty else { return false }
            switch sf.kind {
            case .documentReference, .documents, .inverseRelationship: return true
            case .group: return (sf.configuration.groupItemKind ?? .text) == .documentReference
            default: return false
            }
        }()
        return (fieldVal, isLink)
    }

    private func computePreviewSnippets(context: FormulaEvaluationContext) -> [CurioGallerySnippetLine] {
        var out: [CurioGallerySnippetLine] = []
        out.reserveCapacity(4)
        for f in fields {
            guard !f.isPrimaryTitle,
                  !f.isSubtitle,
                  f.kind != .image,
                  f.kind != .secret,
                  !(f.kind == .group && f.configuration.groupItemKind == .secret),
                  (store.coreStore.shouldDisplayFieldInList(f, on: document, collectionFields: fields, context: context)
                      || store.coreStore.shouldDisplayFieldInDocument(f, on: document, collectionFields: fields, context: context)) else {
                continue
            }
            let val = store.displayString(for: f, on: document).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !val.isEmpty else { continue }
            if f.kind == .multilineText || f.kind == .codeBlock {
                let prose = val
                    .components(separatedBy: .newlines)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                for line in prose.prefix(2) {
                    out.append(CurioGallerySnippetLine(label: nil, value: line))
                    if out.count >= 4 { break }
                }
            } else {
                out.append(
                    CurioGallerySnippetLine(
                        label: f.configuration.showCaptionInList ? f.name : nil,
                        value: val
                    )
                )
            }
            if out.count >= 4 { break }
        }
        return out
    }

    var body: some View {
        let ctx = store.formulaContext
        let activeFields = FormulaAndSummaryEngine.visibleFields(in: fields, on: document, context: ctx)
        let title = document.primaryTitle(fields: fields)
        let subInfo = computeSubtitle(context: ctx)
        let isOverlayStyle = (cardStyle == .pillOverlay)
        let outerPad = isOverlayStyle ? pillOverlayPadding : framedPadding
        let padDiff = framedPadding - pillOverlayPadding
        let extraOverlayHeight: CGFloat = isOverlayStyle ? (8 + footerHeight + 2 * padDiff) : 0
        let aspectWidthDelta: CGFloat = isOverlayStyle ? (-2 * padDiff) : 0
        let stageRadius = max(8, cardRadius - outerPad)
        let media = showCollectionSubtitle
            ? document.coverMedia(fields: activeFields)
            : document.resolvedCardPreviewMedia(in: collection, fields: activeFields)
        let mapAddress: AddressFieldValue? = (showCollectionSubtitle && media != nil)
            ? nil
            : document.resolvedCardPreviewAddress(in: collection, fields: activeFields)
        let snippets = (media == nil && mapAddress == nil) ? computePreviewSnippets(context: ctx) : []

        VStack(alignment: .leading, spacing: isOverlayStyle ? 0 : 8) {
            CurioUniformFourThreeStage(
                cornerRadius: stageRadius,
                additionalHeight: extraOverlayHeight,
                widthOffsetForAspect: aspectWidthDelta
            ) { stageSize in
                MobileVaultThumbnailView(
                    store: store,
                    mediaRef: media,
                    collectionID: collection.id,
                    preferOriginal: false,
                    maxPixelDimension: 480
                ) { uiImg in
                    let cgImg = uiImg.cgImage
                    ZStack(alignment: .topTrailing) {
                        if let cgImg {
                            CurioUniformCGImageStageContent(
                                cgImage: cgImg,
                                stageSize: stageSize,
                                reservesBottomOverlaySpace: isOverlayStyle
                            )
                        } else if let mapAddress {
                            CurioCardMapPreviewStage(
                                addressValue: mapAddress,
                                accentHex: collection.accentHex,
                                stageSize: stageSize,
                                reservesBottomOverlaySpace: isOverlayStyle
                            )
                        } else {
                            CurioCraftDocumentPreviewStage(
                                snippets: snippets,
                                fallbackSymbol: collection.iconName,
                                accentHex: collection.accentHex,
                                stageSize: stageSize,
                                reservesBottomOverlaySpace: isOverlayStyle
                            )
                        }

                        if isOverlayStyle {
                            let contrastSpec = CurioGalleryContrastCache.spec(
                                mediaKey: media?.sha256,
                                cgImage: cgImg,
                                colorScheme: colorScheme,
                                increasedContrast: colorSchemeContrast == .increased
                            )
                            CurioPillOverlayBottomBar(
                                title: title,
                                subtitle: subInfo?.text,
                                cgImage: cgImg,
                                contrastSpec: contrastSpec,
                                stageSize: stageSize
                            )
                        }

                        if document.isFavorite && (showsPinBadge ?? !showCollectionSubtitle) {
                            pinBadge
                        }
                    }
                } placeholder: {
                    ZStack(alignment: .topTrailing) {
                        if let mapAddress {
                            CurioCardMapPreviewStage(
                                addressValue: mapAddress,
                                accentHex: collection.accentHex,
                                stageSize: stageSize,
                                reservesBottomOverlaySpace: isOverlayStyle
                            )
                        } else {
                            CurioCraftDocumentPreviewStage(
                                snippets: snippets,
                                fallbackSymbol: collection.iconName,
                                accentHex: collection.accentHex,
                                stageSize: stageSize,
                                reservesBottomOverlaySpace: isOverlayStyle
                            )
                        }

                        if isOverlayStyle {
                            let contrastSpec = CurioGalleryContrastCache.spec(
                                mediaKey: nil,
                                cgImage: nil,
                                colorScheme: colorScheme,
                                increasedContrast: colorSchemeContrast == .increased
                            )
                            CurioPillOverlayBottomBar(
                                title: title,
                                subtitle: subInfo?.text,
                                cgImage: nil,
                                contrastSpec: contrastSpec,
                                stageSize: stageSize
                            )
                        }

                        if document.isFavorite && (showsPinBadge ?? !showCollectionSubtitle) {
                            pinBadge
                        }
                    }
                }
            }

            if !isOverlayStyle {
                VStack(alignment: .leading, spacing: 2.5) {
                    if let subInfo {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .curioSmoothFadeTruncation(fadeLength: 20)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Text(subInfo.text)
                            .font(.caption)
                            .foregroundStyle(subInfo.isRelatedLink ? Color.accentColor : Color.secondary)
                            .curioSmoothFadeTruncation(fadeLength: 20)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .truncationMode(.tail)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Spacer(minLength: 0)
                }
                .frame(height: footerHeight, alignment: .topLeading)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(.horizontal, 2)
            }
        }
        .padding(outerPad)
        .background(
            Color(.secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                .strokeBorder(
                    isSelected ? Color.accentColor : Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05),
                    lineWidth: isSelected ? 2 : 0.75
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: cardRadius, style: .continuous))
    }

    private var pinBadge: some View {
        Image(systemName: "pin.fill")
            .font(.caption2.weight(.bold))
            .imageScale(.small)
            .foregroundStyle(.white)
            .frame(width: 20, height: 20)
            .background(Color(hex: "#FF9500").opacity(0.92), in: Circle())
            .padding(7)
    }
}

// MARK: - Pinned Documents Screen & Detached iOS 26 Search Tab

struct MobilePinnedTabView: View {
    @Bindable var store: MobileWorkspaceStore
    var wrapsInNavigationStack: Bool = true

    @State private var editingDoc: DocumentRecord?
    @State private var newDocTargetCollection: IdentifiedCollectionSheetTarget?
    @State private var quickRecipeDoc: DocumentRecord?
    @State private var sharePayload: MobileSharePayload?
    @State private var pendingTempExportURLs: [URL] = []

    var body: some View {
        if wrapsInNavigationStack {
            NavigationStack {
                pinnedScreenBody
            }
        } else {
            pinnedScreenBody
        }
    }

    private var pinnedScreenBody: some View {
        let pinned = store.pinnedDocuments
        let isGallery = (store.pinnedLayoutMode == .masonry)

        return Group {
            if pinned.isEmpty {
                ContentUnavailableView(
                    "No Pinned Documents",
                    systemImage: "pin",
                    description: Text("Swipe right on any document to pin it for instant access here.")
                )
            } else if isGallery {
                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 158, maximum: 224), spacing: 12)],
                        spacing: 12
                    ) {
                        ForEach(pinned) { doc in
                            if let col = store.collections.first(where: { $0.id == doc.collectionID }) {
                                NavigationLink {
                                    MobileDocumentDetailView(store: store, documentID: doc.id)
                                } label: {
                                    MobileUniformGalleryCardView(
                                        store: store,
                                        document: doc,
                                        collection: col,
                                        fields: store.fields(for: col.id),
                                        cardStyle: doc.cardStyle ?? store.pinnedCardStyle,
                                        showCollectionSubtitle: true
                                    )
                                }
                                .buttonStyle(CurioMobileInteractiveCardButtonStyle())
                                .contextMenu {
                                    MobileDocumentContextMenuActions(
                                        store: store,
                                        document: doc,
                                        showsShowInCollection: true,
                                        onEditDocument: { editingDoc = $0 },
                                        onNewDocument: { colID in newDocTargetCollection = IdentifiedCollectionSheetTarget(id: colID) },
                                        onQuickRecipes: { quickRecipeDoc = $0 },
                                        onShareDocument: { target in
                                            sharePayload = MobileSharePayload(
                                                items: [store.formattedDocumentSummaryText(for: target)]
                                            )
                                        }
                                    )
                                } preview: {
                                    MobileDocumentContextPreviewCard(store: store, document: doc)
                                }
                            }
                        }
                    }
                    .padding(14)
                }
                .curioMobileFluidScroll(axes: .vertical, edgeFadeLength: 24)
            } else {
                List(pinned) { doc in
                    NavigationLink {
                        MobileDocumentDetailView(store: store, documentID: doc.id)
                    } label: {
                        let col = store.collectionsByID[doc.collectionID]
                        let colFields = store.fields(for: doc.collectionID)
                        HStack(alignment: .center, spacing: 12) {
                            if let col {
                                CurioMobileBadgeIcon(systemName: col.iconName, colorHex: col.accentHex, size: 28)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(doc.primaryTitle(fields: colFields))
                                    .font(.body.weight(.medium))
                                    .lineLimit(1)
                                if let col {
                                    CurioMobileDocumentListDetailLinesView(
                                        store: store,
                                        document: doc,
                                        collection: col,
                                        fields: colFields,
                                        showCollectionSubtitle: true
                                    )
                                }
                            }
                        }
                    }
                    .hoverEffect(.highlight)
                    .swipeActions(edge: .leading, allowsFullSwipe: false) {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            store.toggleFavorite(doc.id)
                        } label: {
                            Label("Unpin", systemImage: "pin.slash.fill")
                        }
                        .tint(Color(hex: CurioSemanticAccentHex.pinned))
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            store.deleteDocument(doc.id)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }

                        Button {
                            sharePayload = MobileSharePayload(
                                items: [store.formattedDocumentSummaryText(for: doc)]
                            )
                        } label: {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                        .tint(.blue)
                    }
                    .contextMenu {
                        MobileDocumentContextMenuActions(
                            store: store,
                            document: doc,
                            showsShowInCollection: true,
                            onEditDocument: { editingDoc = $0 },
                            onNewDocument: { colID in newDocTargetCollection = IdentifiedCollectionSheetTarget(id: colID) },
                            onQuickRecipes: { quickRecipeDoc = $0 },
                            onShareDocument: { target in
                                sharePayload = MobileSharePayload(
                                    items: [store.formattedDocumentSummaryText(for: target)]
                                )
                            }
                        )
                    } preview: {
                        MobileDocumentContextPreviewCard(store: store, document: doc)
                    }
                }
                .listStyle(.insetGrouped)
                .curioMobileListEdgeBlur()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Pinned")
        .navigationBarTitleDisplayMode(wrapsInNavigationStack ? .large : .inline)
        .curioMobileCompactNavigationTitle("Pinned")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Menu {
                    Button {
                        withAnimation(CurioMobileAppleMotion.selectionSpring) {
                            store.pinnedLayoutMode = (isGallery ? .list : .masonry)
                        }
                    } label: {
                        Label(
                            isGallery ? "View as List" : "View as Gallery",
                            systemImage: isGallery ? "list.bullet" : "square.grid.2x2"
                        )
                    }

                    if isGallery {
                        Menu {
                            ForEach(GalleryCardStyle.allCases) { style in
                                Button {
                                    withAnimation(CurioMobileAppleMotion.selectionSpring) {
                                        store.pinnedCardStyle = style
                                    }
                                } label: {
                                    if store.pinnedCardStyle == style {
                                        Label(style.displayName, systemImage: "checkmark")
                                    } else {
                                        Label(style.displayName, systemImage: style.symbolName)
                                    }
                                }
                            }
                        } label: {
                            Label("Card Style (\(store.pinnedCardStyle.displayName))", systemImage: store.pinnedCardStyle.symbolName)
                        }
                    }
                } label: {
                    CurioAppleToolbarIcon("ellipsis")
                }
                .accessibilityLabel("Pinned Options")
            }
        }
        .sheet(item: $editingDoc) { doc in
            MobileDocumentEditorSheet(store: store, collectionID: doc.collectionID, existingDocument: doc)
        }
        .sheet(item: $newDocTargetCollection) { target in
            MobileDocumentEditorSheet(store: store, collectionID: target.id)
        }
        .sheet(item: $quickRecipeDoc) { doc in
            MobileQuickRecipesSheet(
                store: store,
                initialCollectionID: doc.collectionID,
                initialSourceDocumentID: doc.id
            )
        }
        .sheet(item: $sharePayload) { payload in
            MobileActivityShareSheet(payload: payload)
                .presentationDetents([.medium, .large])
        }
    }
}

enum MobileSearchFeedItemID: Hashable {
    case collection(UUID)
    case document(UUID)
}

enum MobileSearchFeedItem: Identifiable {
    case collection(CollectionSchema)
    case document(DocumentRecord, CollectionSchema)

    var id: MobileSearchFeedItemID {
        switch self {
        case .collection(let col):
            return .collection(col.id)
        case .document(let doc, _):
            return .document(doc.id)
        }
    }

    var updatedAt: Date {
        switch self {
        case .collection(let col):
            return col.updatedAt
        case .document(let doc, _):
            return doc.updatedAt
        }
    }

    var createdAt: Date {
        switch self {
        case .collection(let col):
            return col.createdAt
        case .document(let doc, _):
            return doc.createdAt
        }
    }

    var stableTieBreakKey: String {
        switch self {
        case .collection(let col):
            return col.id.uuidString
        case .document(let doc, _):
            return doc.id.uuidString
        }
    }
}

struct MobileCollectionGalleryCardView: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    let parentCollectionName: String?

    @Environment(\.colorScheme) private var colorScheme

    private let cardRadius: CGFloat = 14
    private let framedPadding: CGFloat = 8
    private let footerHeight: CGFloat = 44

    private struct PreviewEntry: Identifiable {
        let id: UUID
        let title: String
    }

    var body: some View {
        let accessible = store.isCollectionAccessible(collection)
        let docs = accessible ? store.documents(in: collection.id) : []
        let fields = accessible ? store.fields(for: collection.id) : []
        let previewEntries: [PreviewEntry] = {
            guard accessible, !docs.isEmpty else { return [] }
            let recent = docs.sorted { lhs, rhs in
                if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt > rhs.updatedAt }
                return lhs.createdAt > rhs.createdAt
            }
            return recent.prefix(4).map { doc in
                PreviewEntry(id: doc.id, title: doc.primaryTitle(fields: fields))
            }
        }()
        let stackLayers = (collection.isLocked && !accessible) ? 1 : min(2, max(0, docs.count - 1))
        let accent = Color(hex: collection.accentHex)
        let stageRadius = max(8, cardRadius - framedPadding)
        let sheetSurface = colorScheme == .dark
            ? Color(.tertiarySystemGroupedBackground)
            : Color.white.opacity(0.96)
        let sheetStroke = Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.065)
        let footerSubtitle: String = {
            if collection.isLocked && !accessible {
                return "Locked"
            }
            let countLabel = collection.formattedItemCount(docs.count)
            if let parentCollectionName, !parentCollectionName.isEmpty {
                return "\(parentCollectionName), \(countLabel)"
            }
            return countLabel
        }()

        VStack(alignment: .leading, spacing: 8) {
            CurioUniformFourThreeStage(cornerRadius: stageRadius) { stageSize in
                let maxFittingItems = stageSize.height >= 128 ? 4 : 3
                let visibleEntries = Array(previewEntries.prefix(maxFittingItems))
                let backPeekTop: CGFloat = stackLayers == 2 ? 7 : (stackLayers == 1 ? 3.5 : 0)

                ZStack(alignment: .topLeading) {
                    LinearGradient(
                        colors: [
                            accent.opacity(colorScheme == .dark ? 0.22 : 0.13),
                            accent.opacity(colorScheme == .dark ? 0.09 : 0.05)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .center, spacing: 6) {
                            CurioMobileBadgeIcon(
                                systemName: (collection.isLocked && !accessible)
                                    ? "lock.fill"
                                    : (collection.containerKind == .quickNotesInbox ? "bolt.horizontal.fill" : collection.iconName),
                                colorHex: collection.accentHex,
                                size: 24
                            )
                            Spacer(minLength: 4)
                            if collection.isLocked {
                                CurioVaultPadlockIcon(isUnlocked: accessible, failedAttemptCount: store.passphraseFailureRevision)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 9)
                        .padding(.top, 8)

                        ZStack(alignment: .top) {
                            if stackLayers >= 2 {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(sheetSurface.opacity(colorScheme == .dark ? 0.44 : 0.54))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .strokeBorder(sheetStroke, lineWidth: 0.55)
                                    )
                                    .padding(.horizontal, 11)
                            }

                            if stackLayers >= 1 {
                                RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                    .fill(sheetSurface.opacity(colorScheme == .dark ? 0.70 : 0.78))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                            .strokeBorder(sheetStroke, lineWidth: 0.55)
                                    )
                                    .padding(.horizontal, 5.5)
                                    .padding(.top, stackLayers >= 2 ? 3.5 : 0)
                            }

                            VStack(alignment: .leading, spacing: 0) {
                                Rectangle()
                                    .fill(accent.opacity(colorScheme == .dark ? 0.65 : 0.55))
                                    .frame(height: 2)

                                if collection.isLocked && !accessible {
                                    HStack(spacing: 5) {
                                        Image(systemName: "lock.shield.fill")
                                            .font(.caption2)
                                        Text("Locked Collection")
                                            .font(.caption2.weight(.medium))
                                            .lineLimit(1)
                                    }
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                                    .padding(.horizontal, 8)
                                } else if !visibleEntries.isEmpty {
                                    VStack(alignment: .leading, spacing: 3.5) {
                                        ForEach(visibleEntries) { entry in
                                            HStack(spacing: 5.5) {
                                                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                                    .fill(accent.opacity(0.75))
                                                    .frame(width: 3, height: 9)
                                                Text(entry.title)
                                                    .font(.caption2.weight(.medium))
                                                    .foregroundStyle(.primary.opacity(0.88))
                                                    .curioSmoothFadeTruncation(fadeLength: 16)
                                            }
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.top, 6)
                                    .padding(.bottom, 5)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                                } else {
                                    Text("No items yet")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                                        .padding(.horizontal, 8)
                                }
                            }
                            .background(sheetSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(sheetStroke, lineWidth: 0.65)
                            )
                            .shadow(
                                color: .black.opacity(colorScheme == .dark ? 0.22 : 0.045),
                                radius: 3,
                                x: 0,
                                y: 1.5
                            )
                            .padding(.top, backPeekTop)
                        }
                        .padding(.horizontal, 8)
                        .padding(.bottom, 7)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(width: max(1, stageSize.width), height: max(1, stageSize.height), alignment: .topLeading)
                }
                .overlay(
                    RoundedRectangle(cornerRadius: stageRadius, style: .continuous)
                        .strokeBorder(accent.opacity(colorScheme == .dark ? 0.18 : 0.10), lineWidth: 0.65)
                )
            }

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 4) {
                    Text(collection.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .curioSmoothFadeTruncation(fadeLength: 20)
                    if collection.localOnly {
                        Image(systemName: "iphone.slash")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(footerSubtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .curioSmoothFadeTruncation(fadeLength: 20)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer(minLength: 0)
            }
            .frame(height: footerHeight, alignment: .topLeading)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(.horizontal, 2)
        }
        .padding(framedPadding)
        .background(
            Color(.secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                .strokeBorder(
                    Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05),
                    lineWidth: 0.75
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: cardRadius, style: .continuous))
    }
}

private struct MobileSearchFeedCardCell: View {
    @Bindable var store: MobileWorkspaceStore
    let item: MobileSearchFeedItem
    let parentCollectionName: String?
    let onNewDocument: (UUID) -> Void
    let onNewSubcollection: (UUID) -> Void
    let onEditCollection: (CollectionSchema) -> Void
    let onFieldsCollection: (UUID) -> Void
    let onShareCollection: (CollectionSchema) -> Void
    let onExportCollection: (CollectionSchema, SpreadsheetExportFormat) -> Void
    let onEditDocument: (DocumentRecord) -> Void
    let onQuickRecipes: (DocumentRecord) -> Void
    let onShareDocument: (DocumentRecord) -> Void
    let onExportDocument: (DocumentRecord, MobileDocumentExportFormat) -> Void

    var body: some View {
        VStack(spacing: 0) {
            switch item {
            case .collection(let col):
                let accessible = store.isCollectionAccessible(col)
                NavigationLink(value: MobileNavigationRoute.collection(col.id)) {
                    MobileCollectionGalleryCardView(
                        store: store,
                        collection: col,
                        parentCollectionName: parentCollectionName
                    )
                    .accessibilityElement(children: .combine)
                }
                .buttonStyle(CurioMobileInteractiveCardButtonStyle())
                .accessibilityIdentifier("searchCard.collection.\(col.name)")
                .contextMenu {
                    Button {
                        if accessible {
                            onNewDocument(col.id)
                        } else {
                            store.requestUnlockCollection(col)
                        }
                    } label: {
                        Label("New Document", systemImage: "doc.badge.plus")
                    }

                    if col.containerKind == .collection {
                        Button {
                            onNewSubcollection(col.id)
                        } label: {
                            Label("New Sub-collection", systemImage: "folder.badge.plus")
                        }

                        Button {
                            onEditCollection(col)
                        } label: {
                            Label("Edit Collection", systemImage: "pencil")
                        }

                        Button {
                            if accessible {
                                onFieldsCollection(col.id)
                            } else {
                                store.requestUnlockCollection(col)
                            }
                        } label: {
                            Label("Fields", systemImage: "slider.horizontal.3")
                        }

                        Button {
                            if col.isLocked {
                                if accessible {
                                    store.lockCollectionSession(col.id)
                                    store.showToast("Locked \"\(col.name)\"")
                                } else {
                                    store.requestUnlockCollection(col)
                                }
                            } else {
                                var copy = col
                                copy.isLocked = true
                                store.updateCollection(copy)
                            }
                        } label: {
                            if col.isLocked && !accessible {
                                Label("Unlock", systemImage: "lock.open.fill")
                            } else {
                                Label("Lock", systemImage: "lock.fill")
                            }
                        }
                    }

                    Divider()

                    Button {
                        if accessible {
                            onShareCollection(col)
                        } else {
                            store.requestUnlockCollection(col)
                        }
                    } label: {
                        Label("Share Collection…", systemImage: "square.and.arrow.up")
                    }

                    if accessible {
                        Menu {
                            Button {
                                onExportCollection(col, .csvExcelBOM)
                            } label: {
                                Label("CSV (.csv)", systemImage: "tablecells")
                            }
                            Button {
                                onExportCollection(col, .tsv)
                            } label: {
                                Label("TSV (.tsv)", systemImage: "tablecells.badge.ellipsis")
                            }
                            Button {
                                onExportCollection(col, .markdownTable)
                            } label: {
                                Label("Markdown (.md)", systemImage: "doc.plaintext")
                            }
                            Button {
                                onExportCollection(col, .jsonRecords)
                            } label: {
                                Label("JSON (.json)", systemImage: "curlybraces")
                            }
                        } label: {
                            Label("Export Collection", systemImage: "arrow.up.doc")
                        }
                    }

                    if col.containerKind == .collection {
                        Divider()

                        Button(role: .destructive) {
                            store.requestDeleteCollectionConfirmation(col.id)
                        } label: {
                            Label("Delete Collection…", systemImage: "trash")
                        }
                    }
                }

            case .document(let doc, let col):
                NavigationLink(value: MobileNavigationRoute.document(doc.id)) {
                    MobileUniformGalleryCardView(
                        store: store,
                        document: doc,
                        collection: col,
                        fields: store.fields(for: col.id),
                        cardStyle: .framed,
                        showCollectionSubtitle: true,
                        showsPinBadge: true
                    )
                    .accessibilityElement(children: .combine)
                }
                .buttonStyle(CurioMobileInteractiveCardButtonStyle())
                .accessibilityIdentifier("searchCard.document.\(doc.shortID)")
                .contextMenu {
                    MobileDocumentContextMenuActions(
                        store: store,
                        document: doc,
                        showsShowInCollection: true,
                        showsNewDocument: false,
                        showsCardAppearanceOptions: false,
                        showsCopyShortID: false,
                        groupsShowInCollectionWithActions: true,
                        onEditDocument: onEditDocument,
                        onNewDocument: onNewDocument,
                        onQuickRecipes: onQuickRecipes,
                        onShareDocument: onShareDocument,
                        onExportDocument: onExportDocument
                    )
                } preview: {
                    MobileDocumentContextPreviewCard(store: store, document: doc)
                }
            }
        }
    }
}

enum MobileSearchSectionKind: String, CaseIterable, Identifiable {
    case pinned = "Pinned"
    case documents = "Documents"
    case collections = "Collections"
    case notesAndNotebooks = "Notes & Notebooks"
    case webClips = "Web Clips"

    var id: String { rawValue }
}

struct MobileSearchSectionBucket: Identifiable {
    let kind: MobileSearchSectionKind
    let items: [MobileSearchFeedItem]

    var id: MobileSearchSectionKind { kind }
    var isEmpty: Bool { items.isEmpty }
}

@MainActor
enum MobileSearchSectionBuilder {
    private struct CacheKey: Equatable {
        let storeID: ObjectIdentifier
        let dataRev: Int
        let unlockedIDs: Set<UUID>
        let isOffline: Bool
        let query: String
    }
    private static var lastKey: CacheKey?
    private static var lastResult: (sections: [MobileSearchSectionBucket], collectionsByID: [UUID: CollectionSchema])?

    static func buildSections(
        store: MobileWorkspaceStore,
        trimmedQuery: String
    ) -> (sections: [MobileSearchSectionBucket], collectionsByID: [UUID: CollectionSchema]) {
        let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        let cacheKey = CacheKey(
            storeID: ObjectIdentifier(store),
            dataRev: store.coreStore.dataRevision &+ store.privacyRefreshRevision,
            unlockedIDs: store.unlockedCollectionIDs,
            isOffline: isOffline,
            query: trimmedQuery
        )
        if lastKey == cacheKey, let cached = lastResult {
            return cached
        }
        let collectionsByID = Dictionary(uniqueKeysWithValues: store.collections.map { ($0.id, $0) })

        let matchesCollectionQuery: (CollectionSchema) -> Bool = { col in
            guard !trimmedQuery.isEmpty else { return true }
            return col.name.localizedCaseInsensitiveContains(trimmedQuery)
                || col.subtitle.localizedCaseInsensitiveContains(trimmedQuery)
        }

        let matchingCollections = store.collections
            .filter { $0.containerKind == .collection && matchesCollectionQuery($0) }
            .sorted { $0.sortOrder < $1.sortOrder }

        let matchingNoteContainers = store.collections
            .filter { $0.containerKind.isNoteContainer && matchesCollectionQuery($0) }
            .sorted { lhs, rhs in
                if lhs.containerKind == .quickNotesInbox && rhs.containerKind != .quickNotesInbox { return true }
                if rhs.containerKind == .quickNotesInbox && lhs.containerKind != .quickNotesInbox { return false }
                return lhs.sortOrder < rhs.sortOrder
            }

        let ftsIDs: Set<UUID> = trimmedQuery.isEmpty
            ? []
            : Set((try? store.database.searchDocumentIDsFTS(query: trimmedQuery)) ?? [])

        var pinnedItems: [MobileSearchFeedItem] = []
        var documentItems: [MobileSearchFeedItem] = []
        var noteItems: [MobileSearchFeedItem] = []
        var webClipItems: [MobileSearchFeedItem] = []

        for id in store.orderedDocumentIDs {
            guard let doc = store.documentsByID[id],
                  let col = collectionsByID[doc.collectionID],
                  store.isCollectionAccessible(col) else { continue }
            if col.containerKind == .webClips && isOffline { continue }

            let matchesDoc: Bool = {
                guard !trimmedQuery.isEmpty else { return true }
                if ftsIDs.contains(id) { return true }
                let fields = store.fields(for: col.id)
                if doc.primaryTitle(fields: fields).localizedCaseInsensitiveContains(trimmedQuery) { return true }
                if doc.shortID.localizedCaseInsensitiveContains(trimmedQuery) { return true }
                if col.name.localizedCaseInsensitiveContains(trimmedQuery) { return true }
                if doc.normalizedPageBodyMarkdown?.localizedCaseInsensitiveContains(trimmedQuery) == true { return true }
                return fields.contains(where: { store.displayString(for: $0, on: doc).localizedCaseInsensitiveContains(trimmedQuery) })
            }()
            guard matchesDoc else { continue }

            let feedItem = MobileSearchFeedItem.document(doc, col)
            if doc.isFavorite {
                pinnedItems.append(feedItem)
            }
            switch col.containerKind {
            case .collection:
                documentItems.append(feedItem)
            case .notebook, .quickNotesInbox:
                noteItems.append(feedItem)
            case .webClips:
                webClipItems.append(feedItem)
            }
        }

        let sortRecency: (MobileSearchFeedItem, MobileSearchFeedItem) -> Bool = { lhs, rhs in
            if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt > rhs.updatedAt }
            if lhs.createdAt != rhs.createdAt { return lhs.createdAt > rhs.createdAt }
            return lhs.stableTieBreakKey < rhs.stableTieBreakKey
        }

        pinnedItems.sort(by: sortRecency)
        documentItems.sort(by: sortRecency)
        noteItems.sort(by: sortRecency)
        webClipItems.sort(by: sortRecency)

        let collectionItems = matchingCollections.map { MobileSearchFeedItem.collection($0) }
        let combinedNotesAndNotebooks = matchingNoteContainers.map { MobileSearchFeedItem.collection($0) } + noteItems

        var buckets: [MobileSearchSectionBucket] = [
            MobileSearchSectionBucket(kind: .pinned, items: pinnedItems),
            MobileSearchSectionBucket(kind: .documents, items: documentItems),
            MobileSearchSectionBucket(kind: .collections, items: collectionItems),
            MobileSearchSectionBucket(kind: .notesAndNotebooks, items: combinedNotesAndNotebooks)
        ]

        let hasAnyWebClipContainer = store.collections.contains { $0.containerKind == .webClips }
        if !isOffline && (hasAnyWebClipContainer || !webClipItems.isEmpty) {
            buckets.append(MobileSearchSectionBucket(kind: .webClips, items: webClipItems))
        }

        let result = (buckets, collectionsByID)
        lastKey = cacheKey
        lastResult = result
        return result
    }
}

struct PadSidebarGlobalSearchSectionsView: View {
    @Bindable var store: MobileWorkspaceStore
    let trimmedQuery: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var collapsedSections: Set<MobileSearchSectionKind> = []

    var body: some View {
        let built = MobileSearchSectionBuilder.buildSections(store: store, trimmedQuery: trimmedQuery)

        ForEach(built.sections) { bucket in
            let isInactive = bucket.items.isEmpty
            let isExpanded = !isInactive && !collapsedSections.contains(bucket.kind)

            Section {
                if isExpanded {
                    ForEach(bucket.items) { item in
                        switch item {
                        case .collection(let col):
                            let isSelected = (store.selectedTab == 0 && store.selectedCollectionID == col.id && store.selectedDocumentID == nil)
                            Button {
                                CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                                    store.selectedTab = 0
                                    store.selectedCollectionID = col.id
                                    store.selectedDocumentID = store.documents(in: col.id).first?.id
                                }
                            } label: {
                                HStack(spacing: 11) {
                                    CurioMobileBadgeIcon(
                                        systemName: col.containerKind == .quickNotesInbox ? "bolt.horizontal.fill" : col.iconName,
                                        colorHex: col.accentHex,
                                        size: 26
                                    )
                                    Text(col.name)
                                        .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Spacer(minLength: 4)
                                    Text("\(store.documents(in: col.id).count)")
                                        .font(.footnote.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                    CurioAppleDisclosureChevron(isSelected: isSelected)
                                }
                                .padding(.leading, 6)
                                .padding(.trailing, 4)
                                .padding(.vertical, 3.5)
                            }
                            .buttonStyle(CurioMobileInteractiveRowButtonStyle(cornerRadius: 11, showsHoverFill: !isSelected))

                        case .document(let doc, let col):
                            let isSelected = (store.selectedTab == 0 && store.selectedDocumentID == doc.id)
                            Button {
                                CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                                    store.selectedTab = 0
                                    store.selectedCollectionID = doc.collectionID
                                    store.selectedDocumentID = doc.id
                                }
                            } label: {
                                HStack(spacing: 11) {
                                    CurioMobileBadgeIcon(
                                        systemName: col.containerKind == .quickNotesInbox ? "bolt.horizontal.fill" : col.iconName,
                                        colorHex: col.accentHex,
                                        size: 26
                                    )
                                    VStack(alignment: .leading, spacing: 1.5) {
                                        Text(doc.primaryTitle(fields: store.fields(for: doc.collectionID)))
                                            .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Text(col.name)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: 4)
                                    CurioAppleDisclosureChevron(isSelected: isSelected)
                                }
                                .padding(.leading, 6)
                                .padding(.trailing, 4)
                                .padding(.vertical, 3.5)
                            }
                            .buttonStyle(CurioMobileInteractiveRowButtonStyle(cornerRadius: 11, showsHoverFill: !isSelected))
                        }
                    }
                }
            } header: {
                Button {
                    guard !isInactive else { return }
                    withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .snappy(duration: 0.2, extraBounce: 0)) {
                        if collapsedSections.contains(bucket.kind) {
                            collapsedSections.remove(bucket.kind)
                        } else {
                            collapsedSections.insert(bucket.kind)
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(bucket.kind.rawValue)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isInactive ? Color.secondary.opacity(0.42) : Color.primary)
                        Spacer(minLength: 4)
                        Text("\(bucket.items.count)")
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(isInactive ? Color.secondary.opacity(0.35) : Color.secondary)
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.forward")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(isInactive ? Color.secondary.opacity(0.35) : Color.secondary)
                    }
                    .padding(.leading, 6)
                    .padding(.trailing, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isInactive)
            }
            .textCase(nil)
        }
    }
}

struct MobileSearchTabView: View {
    private final class SearchFeedMemoBox {
        var key: String = ""
        var sections: [MobileSearchSectionBucket] = []
        var collectionsByID: [UUID: CollectionSchema] = [:]
    }

    @Bindable var store: MobileWorkspaceStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var searchText: String = ""
    @State private var collapsedSections: Set<MobileSearchSectionKind> = []
    @State private var expandedFullSections: Set<MobileSearchSectionKind> = []
    @State private var feedMemo = SearchFeedMemoBox()
    @State private var navPath: [MobileNavigationRoute] = []
    @State private var showNewCollectionSheet: Bool = false
    @State private var showNewNotebookSheet: Bool = false
    @State private var newSubcollectionParentID: UUID?
    @State private var editingCollection: CollectionSchema?
    @State private var fieldsTargetCollection: IdentifiedCollectionSheetTarget?
    @State private var editingDoc: DocumentRecord?
    @State private var newDocTargetCollection: IdentifiedCollectionSheetTarget?
    @State private var quickRecipeDoc: DocumentRecord?
    @State private var sharePayload: MobileSharePayload?
    @State private var pendingTempExportURLs: [URL] = []

    var body: some View {
        let dataRev = store.coreStore.dataRevision
        let privRev = store.privacyRefreshRevision
        let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let memoKey = "\(dataRev):\(privRev):\(isOffline):\(trimmed)"
        let feed: (sections: [MobileSearchSectionBucket], collectionsByID: [UUID: CollectionSchema]) = {
            if feedMemo.key == memoKey {
                return (feedMemo.sections, feedMemo.collectionsByID)
            }
            let built = MobileSearchSectionBuilder.buildSections(store: store, trimmedQuery: trimmed)
            feedMemo.key = memoKey
            feedMemo.sections = built.sections
            feedMemo.collectionsByID = built.collectionsByID
            return built
        }()
        let totalItemCount = feed.sections.reduce(0) { $0 + $1.items.count }
        let defaultSectionLimit = trimmed.isEmpty ? 24 : 60

        NavigationStack(path: $navPath) {
            Group {
                if totalItemCount == 0 && trimmed.isEmpty && store.collections.isEmpty {
                    ContentUnavailableView {
                        Label("No Items Yet", systemImage: "square.grid.2x2")
                    } description: {
                        Text("Tap + to create a collection, document, or note.")
                    } actions: {
                        Button("New Collection") {
                            newSubcollectionParentID = nil
                            showNewCollectionSheet = true
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .transition(.opacity)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            ForEach(feed.sections) { bucket in
                                searchSectionView(
                                    bucket: bucket,
                                    collectionsByID: feed.collectionsByID,
                                    defaultSectionLimit: defaultSectionLimit
                                )
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                    }
                    .transition(.opacity)
                    .scrollDismissesKeyboard(.interactively)
                    .curioMobileFluidScroll(axes: .vertical, edgeFadeLength: 24)
                    .background(Color(.systemGroupedBackground))
                }
            }
            .onChange(of: trimmed) { _, _ in
                if !expandedFullSections.isEmpty {
                    expandedFullSections.removeAll()
                }
            }
            .onAppear {
                if let q = store.pendingGlobalSearchQuery {
                    searchText = q
                    store.pendingGlobalSearchQuery = nil
                }
            }
            .onChange(of: store.pendingGlobalSearchQuery) { _, nextQuery in
                if let nextQuery {
                    searchText = nextQuery
                    store.pendingGlobalSearchQuery = nil
                }
            }
            .onDisappear {
                cleanupPendingTempExportFiles()
            }
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.large)
            .curioMobileCompactNavigationTitle("Search")
            .searchable(
                text: $searchText,
                isPresented: $store.isGlobalSearchPresented,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search"
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    MobileSidebarPlusCreateMenu(
                        store: store,
                        isSplitView: horizontalSizeClass == .regular,
                        onNewCollection: {
                            newSubcollectionParentID = nil
                            showNewCollectionSheet = true
                        },
                        onNewDocumentInCollection: { colID in
                            newDocTargetCollection = IdentifiedCollectionSheetTarget(id: colID)
                        },
                        onNewNotebook: {
                            showNewNotebookSheet = true
                        }
                    )
                }
            }
            .navigationDestination(for: MobileNavigationRoute.self) { route in
                switch route {
                case .collection(let colID):
                    if let col = store.collections.first(where: { $0.id == colID }) {
                        MobileCollectionDetailScreen(
                            store: store,
                            collection: col,
                            isSplitViewContentColumn: false
                        )
                    }
                case .document(let docID):
                    MobileDocumentDetailView(store: store, documentID: docID)
                case .allPinned:
                    MobilePinnedTabView(store: store, wrapsInNavigationStack: false)
                }
            }
        }
        .sheet(isPresented: $showNewCollectionSheet) {
            MobileNewCollectionSheet(
                store: store,
                editingCollection: nil,
                initialParentID: newSubcollectionParentID
            )
        }
        .sheet(isPresented: $showNewNotebookSheet) {
            MobileNotebookEditorSheet(store: store, existingNotebook: nil)
        }
        .sheet(item: $editingCollection) { col in
            MobileNewCollectionSheet(store: store, editingCollection: col)
        }
        .sheet(item: $fieldsTargetCollection) { target in
            MobileFieldsManagerSheet(store: store, collectionID: target.id)
        }
        .sheet(item: $editingDoc) { doc in
            MobileDocumentEditorSheet(store: store, collectionID: doc.collectionID, existingDocument: doc)
        }
        .sheet(item: $newDocTargetCollection) { target in
            MobileDocumentEditorSheet(store: store, collectionID: target.id)
        }
        .sheet(item: $quickRecipeDoc) { doc in
            MobileQuickRecipesSheet(
                store: store,
                initialCollectionID: doc.collectionID,
                initialSourceDocumentID: doc.id
            )
        }
        .sheet(item: $sharePayload, onDismiss: {
            cleanupPendingTempExportFiles()
        }) { payload in
            MobileActivityShareSheet(payload: payload)
                .presentationDetents([.medium, .large])
        }
    }

    @ViewBuilder
    private func searchSectionView(
        bucket: MobileSearchSectionBucket,
        collectionsByID: [UUID: CollectionSchema],
        defaultSectionLimit: Int
    ) -> some View {
        let isInactive = bucket.items.isEmpty
        let isExpanded = !isInactive && !collapsedSections.contains(bucket.kind)
        let showsAll = expandedFullSections.contains(bucket.kind)
        let visibleItems = (showsAll || bucket.items.count <= defaultSectionLimit)
            ? bucket.items
            : Array(bucket.items.prefix(defaultSectionLimit))

        VStack(alignment: .leading, spacing: 10) {
            Button {
                guard !isInactive else { return }
                withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .snappy(duration: 0.2, extraBounce: 0)) {
                    if collapsedSections.contains(bucket.kind) {
                        collapsedSections.remove(bucket.kind)
                    } else {
                        collapsedSections.insert(bucket.kind)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(bucket.kind.rawValue)
                        .font(.headline)
                        .foregroundStyle(isInactive ? Color.secondary.opacity(0.42) : Color.primary)

                    Spacer(minLength: 8)

                    Text("\(bucket.items.count)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(isInactive ? Color.secondary.opacity(0.35) : Color.secondary)

                    Image(systemName: isExpanded ? "chevron.down" : "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(isInactive ? Color.secondary.opacity(0.35) : Color.secondary)
                }
                .padding(.horizontal, isInactive ? 14 : 4)
                .padding(.vertical, isInactive ? 12 : 4)
                .background {
                    if isInactive {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(.secondarySystemGroupedBackground).opacity(0.55))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isInactive)
            .accessibilityLabel("\(bucket.kind.rawValue), \(bucket.items.count) \(bucket.items.count == 1 ? "item" : "items")")

            if isExpanded {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 154, maximum: 240), spacing: 12)],
                    spacing: 12
                ) {
                    ForEach(visibleItems) { item in
                        let parentName: String? = {
                            guard case .collection(let col) = item,
                                  let pid = col.parentID else { return nil }
                            return collectionsByID[pid]?.name
                        }()
                        MobileSearchFeedCardCell(
                            store: store,
                            item: item,
                            parentCollectionName: parentName,
                            onNewDocument: { colID in
                                newDocTargetCollection = IdentifiedCollectionSheetTarget(id: colID)
                            },
                            onNewSubcollection: { parentID in
                                newSubcollectionParentID = parentID
                                showNewCollectionSheet = true
                            },
                            onEditCollection: { editingCollection = $0 },
                            onFieldsCollection: { colID in
                                fieldsTargetCollection = IdentifiedCollectionSheetTarget(id: colID)
                            },
                            onShareCollection: { col in
                                if let exported = store.exportCollectionTable(collectionID: col.id, format: .markdownTable) {
                                    sharePayload = MobileSharePayload(items: [exported.content])
                                }
                            },
                            onExportCollection: { col, format in
                                presentExportedCollectionFile(col, format: format)
                            },
                            onEditDocument: { editingDoc = $0 },
                            onQuickRecipes: { quickRecipeDoc = $0 },
                            onShareDocument: { target in
                                sharePayload = MobileSharePayload(
                                    items: [store.formattedDocumentSummaryText(for: target)]
                                )
                            },
                            onExportDocument: { target, format in
                                presentExportedDocumentFile(target, format: format)
                            }
                        )
                    }
                }

                if !showsAll && bucket.items.count > defaultSectionLimit {
                    Button {
                        withAnimation(reduceMotion ? .easeOut(duration: 0.12) : CurioMobileAppleMotion.tabFadeAnimation) {
                            _ = expandedFullSections.insert(bucket.kind)
                        }
                    } label: {
                        Text("Show All (\(bucket.items.count))")
                            .font(.subheadline)
                            .foregroundStyle(Color.blue)
                            .padding(.leading, 4)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private static func sanitizedExportBaseName(_ raw: String, fallback: String) -> String {
        CurioVaultSessionStore.sanitizedExportFilenameBase(raw, fallback: fallback)
    }

    private func cleanupPendingTempExportFiles() {
        let urls = pendingTempExportURLs
        pendingTempExportURLs.removeAll()
        for url in urls {
            try? FileManager.default.removeItem(at: url)
        }
    }

    private func writeProtectedTempExportFile(filename: String, content: String) -> URL? {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("CurioExports", isDirectory: true)
        try? fm.createDirectory(
            at: dir,
            withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.complete]
        )
        try? fm.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: dir.path)
        var dirValues = URLResourceValues()
        dirValues.isExcludedFromBackup = true
        var mutableDir = dir
        try? mutableDir.setResourceValues(dirValues)

        let fileURL = dir.appendingPathComponent(filename)
        do {
            try Data(content.utf8).write(to: fileURL, options: [.atomic, .completeFileProtection])
            try? fm.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: fileURL.path)
            var fileValues = URLResourceValues()
            fileValues.isExcludedFromBackup = true
            var mutableFile = fileURL
            try? mutableFile.setResourceValues(fileValues)
            pendingTempExportURLs.append(fileURL)
            return fileURL
        } catch {
            return nil
        }
    }

    private func presentExportedCollectionFile(_ col: CollectionSchema, format: SpreadsheetExportFormat) {
        guard let exported = store.exportCollectionTable(collectionID: col.id, format: format) else {
            return
        }
        if let fileURL = writeProtectedTempExportFile(filename: exported.filename, content: exported.content) {
            sharePayload = MobileSharePayload(items: [fileURL])
        } else {
            sharePayload = MobileSharePayload(items: [exported.content])
        }
    }

    private func presentExportedDocumentFile(_ doc: DocumentRecord, format: MobileDocumentExportFormat) {
        let fields = store.fields(for: doc.collectionID)
        let baseName = Self.sanitizedExportBaseName(doc.primaryTitle(fields: fields), fallback: doc.shortID)
        let filename = "\(baseName).\(format.fileExtension)"
        let content: String = {
            switch format {
            case .json:
                return store.documentJSONString(for: doc)
            case .markdown:
                return store.formattedDocumentSummaryText(for: doc)
            }
        }()
        if let fileURL = writeProtectedTempExportFile(filename: filename, content: content) {
            sharePayload = MobileSharePayload(items: [fileURL])
        } else {
            sharePayload = MobileSharePayload(items: [content])
        }
    }
}

// MARK: - New collection / Edit collection Sheet (1:1 Mac Verbiage & Low-Density)

struct MobileNewCollectionSheet: View {
    @Bindable var store: MobileWorkspaceStore
    let editingCollection: CollectionSchema?
    @Environment(\.dismiss) private var dismiss

    @State private var selectedBlueprint: CollectionTemplateBlueprint?
    @State private var showFormStep: Bool
    @State private var showCSVImporter: Bool = false
    @State private var name: String
    @State private var iconName: String
    @State private var accentHex: String
    @State private var parentID: UUID?
    @State private var isLocked: Bool
    @State private var localOnly: Bool
    @State private var autoFillEnabled: Bool
    @State private var catalogCategory: CatalogCategory
    @State private var customEndpoint: String
    @State private var groupingMode: CollectionGroupingMode
    @State private var shortcutsPolicy: CollectionShortcutsPolicy
    @State private var itemSingularName: String
    @State private var itemPluralName: String
    @State private var browsingMode: CollectionBrowsingMode
    @State private var galleryCardStyle: GalleryCardStyle
    @State private var cardPreviewMode: CollectionCardPreviewMode
    @State private var cardPreviewFieldID: UUID?
    @State private var showMoreOptions: Bool = false

    private let iconChoices = CurioCollectionIcons.all
    private let colorChoices = CurioCollectionIcons.swatches.map(\.hex)

    init(
        store: MobileWorkspaceStore,
        editingCollection: CollectionSchema?,
        initialParentID: UUID? = nil
    ) {
        self.store = store
        self.editingCollection = editingCollection
        if let col = editingCollection {
            _showFormStep = State(initialValue: true)
            _name = State(initialValue: col.name)
            _iconName = State(initialValue: CurioCollectionIcons.outlineName(for: col.iconName))
            _accentHex = State(initialValue: col.accentHex)
            _parentID = State(initialValue: col.parentID)
            _isLocked = State(initialValue: col.isLocked)
            _localOnly = State(initialValue: col.localOnly)
            _autoFillEnabled = State(initialValue: col.autoFillEnabled)
            _catalogCategory = State(initialValue: col.catalogCategory)
            _customEndpoint = State(initialValue: col.customCatalogConfig?.endpointTemplate ?? "")
            _groupingMode = State(initialValue: col.groupingMode)
            _shortcutsPolicy = State(initialValue: col.shortcutsPolicy)
            _itemSingularName = State(initialValue: col.itemSingularName ?? "")
            _itemPluralName = State(initialValue: col.itemPluralName ?? "")
            _browsingMode = State(initialValue: col.browsingMode)
            _galleryCardStyle = State(initialValue: col.galleryCardStyle)
            _cardPreviewMode = State(initialValue: col.cardPreviewMode)
            _cardPreviewFieldID = State(initialValue: col.cardPreviewFieldID)
        } else {
            let isTutorialSneaker = store.isTutorialStepActive(.makeCollection)
            _showFormStep = State(initialValue: isTutorialSneaker)
            _name = State(initialValue: isTutorialSneaker ? SneakerTutorialSpec.defaultCollectionName : "")
            _iconName = State(initialValue: isTutorialSneaker ? SneakerTutorialSpec.defaultIconName : CurioCollectionIcons.defaultIconName)
            _accentHex = State(initialValue: isTutorialSneaker ? SneakerTutorialSpec.defaultAccentHex : "#007AFF")
            _parentID = State(initialValue: initialParentID)
            _isLocked = State(initialValue: false)
            _localOnly = State(initialValue: false)
            _autoFillEnabled = State(initialValue: false)
            _catalogCategory = State(initialValue: .generalWiki)
            _customEndpoint = State(initialValue: "")
            _groupingMode = State(initialValue: .dividers)
            _shortcutsPolicy = State(initialValue: .allowed)
            _itemSingularName = State(initialValue: "")
            _itemPluralName = State(initialValue: "")
            _browsingMode = State(initialValue: .list)
            _galleryCardStyle = State(initialValue: .framed)
            _cardPreviewMode = State(initialValue: .automatic)
            _cardPreviewFieldID = State(initialValue: nil)
        }
    }

    var body: some View {
        NavigationStack {
            if !showFormStep {
                List {
                    MobileAISchemaGeneratorSection(store: store, onCreated: { dismiss() })
                    Section {
                        Button {
                            selectedBlueprint = nil
                            name = ""
                            browsingMode = .list
                            galleryCardStyle = .framed
                            showFormStep = true
                        } label: {
                            HStack(spacing: 12) {
                                CurioMobileBadgeIcon(systemName: "plus", colorHex: "#007AFF")
                                Text("Custom")
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                Spacer()
                                CurioAppleDisclosureChevron()
                            }
                        }
                        .hoverEffect(.highlight)

                        Button {
                            showCSVImporter = true
                        } label: {
                            HStack(spacing: 12) {
                                CurioMobileBadgeIcon(systemName: "tablecells.fill", colorHex: CurioSemanticAccentHex.spreadsheets)
                                Text("Import CSV")
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                Spacer()
                                CurioAppleDisclosureChevron()
                            }
                        }
                        .hoverEffect(.highlight)
                    }

                    Section {
                        ForEach(BuiltInTemplates.all) { bp in
                            Button {
                                selectedBlueprint = bp
                                name = bp.name
                                iconName = bp.iconName
                                accentHex = bp.accentHex
                                autoFillEnabled = bp.autoFillEnabled
                                catalogCategory = bp.catalogCategory
                                browsingMode = bp.defaultLayout == .grid ? .gallery : .list
                                galleryCardStyle = .framed
                                showFormStep = true
                            } label: {
                                HStack(spacing: 12) {
                                    CurioMobileBadgeIcon(systemName: bp.iconName, colorHex: bp.accentHex)
                                    Text(bp.name)
                                        .font(.body)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    CurioAppleDisclosureChevron()
                                }
                            }
                            .hoverEffect(.highlight)
                        }
                    } header: {
                        CurioMobileSectionHeader("Templates")
                    }
                    .textCase(nil)
                }
                .listStyle(.insetGrouped)
                .curioMobileListEdgeBlur()
                .navigationTitle("New collection")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button {
                            dismiss()
                        } label: {
                            CurioAppleToolbarIcon("xmark")
                        }
                        .accessibilityLabel("Cancel")
                    }
                }
                .fileImporter(
                    isPresented: $showCSVImporter,
                    allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .plainText],
                    allowsMultipleSelection: false
                ) { res in
                    if case .success(let urls) = res, let url = urls.first {
                        if store.importCSVFile(from: url) != nil {
                            dismiss()
                        }
                    }
                }
            } else {
                Form {
                    Section {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text("Name")
                                .frame(minWidth: 72, alignment: .leading)
                            TextField(selectedBlueprint?.name ?? "Collection name", text: $name)
                                .multilineTextAlignment(.trailing)
                        }

                        Picker("Location", selection: $parentID) {
                            Text("Root").tag(UUID?.none)
                            ForEach(store.collections.filter { cand in
                                guard cand.id != editingCollection?.id else { return false }
                                if let eid = editingCollection?.id {
                                    return !store.coreStore.isDescendantCollection(cand.id, of: eid)
                                }
                                return true
                            }) { cand in
                                Text(cand.name).tag(UUID?.some(cand.id))
                            }
                        }
                    }

                    if editingCollection == nil && store.isTutorialStepActive(.makeCollection) {
                        Section {
                            ForEach(Array(SneakerTutorialSpec.presetFieldsPreview.enumerated()), id: \.offset) { _, item in
                                HStack(spacing: 12) {
                                    Image(systemName: item.symbolName)
                                        .foregroundStyle(Color.accentColor)
                                        .frame(width: 22)
                                    Text(item.name)
                                        .font(.body.weight(.medium))
                                    Spacer()
                                    Text(item.typeBadge)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        } header: {
                            CurioMobileSectionHeader("Preset Starter Fields")
                        }
                        .textCase(nil)
                    }

                    Section {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(iconChoices, id: \.self) { sym in
                                    let isSelected = CurioCollectionIcons.outlineName(for: iconName) == sym
                                    Button {
                                        iconName = sym
                                    } label: {
                                        Image(systemName: sym)
                                            .symbolVariant(.fill)
                                            .font(.headline)
                                            .foregroundStyle(isSelected ? .white : .primary)
                                            .frame(width: 38, height: 38)
                                            .background(
                                                isSelected ? Color(hex: accentHex) : Color(.tertiarySystemGroupedBackground),
                                                in: Circle()
                                            )
                                            .frame(width: 44, height: 44)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(CurioCollectionIcons.label(for: sym))
                                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 2)
                        }
                        .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 26)
                        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(colorChoices, id: \.self) { hex in
                                    Button {
                                        accentHex = hex
                                    } label: {
                                        ZStack {
                                            Circle()
                                                .fill(Color(hex: hex))
                                                .frame(width: 30, height: 30)
                                            if accentHex.caseInsensitiveCompare(hex) == .orderedSame {
                                                Image(systemName: "checkmark")
                                                    .font(.caption.weight(.bold))
                                                    .foregroundStyle(hex.uppercased() == "#FFCC00" ? Color.black.opacity(0.82) : .white)
                                            }
                                        }
                                        .frame(width: 44, height: 44)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Accent color \(CurioColorAccessibility.colorName(forHex: hex))")
                                    .accessibilityAddTraits(accentHex.caseInsensitiveCompare(hex) == .orderedSame ? .isSelected : [])
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 2)
                        }
                        .curioMobileFluidScroll(axes: .horizontal, edgeFadeLength: 26)
                        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                    } header: {
                        CurioMobileSectionHeader("Icon")
                    }
                    .textCase(nil)

                    Section {
                        Toggle("Protect with password / Face ID", isOn: $isLocked)
                        Toggle("Keep on this device only", isOn: $localOnly)

                        Picker("Shortcuts Access", selection: $shortcutsPolicy) {
                            Text("Allowed").tag(CollectionShortcutsPolicy.allowed)
                            Text("Require Face ID").tag(CollectionShortcutsPolicy.requireBiometrics)
                            Text("Hidden").tag(CollectionShortcutsPolicy.disabled)
                        }
                    }

                    Section {
                        Picker("Grouping", selection: $groupingMode) {
                            ForEach(CollectionGroupingMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }
                    } header: {
                        CurioMobileSectionHeader("Grouping")
                    }
                    .textCase(nil)

                    Section {
                        Toggle("Auto-Fill from Online Catalog", isOn: $autoFillEnabled)

                        if autoFillEnabled {
                            Picker("Catalog Source", selection: $catalogCategory) {
                                ForEach(CatalogCategory.allCases) { cat in
                                    Label(cat.displayName, systemImage: cat.symbolName).tag(cat)
                                }
                            }

                            if catalogCategory == .customREST {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("REST Endpoint URL")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    TextField("https://api.example.com/search?q={query}", text: $customEndpoint)
                                        .font(.system(.footnote, design: .monospaced))
                                        .keyboardType(.URL)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                }
                            }
                        }
                    } header: {
                        CurioMobileSectionHeader("Online Catalog")
                    }
                    .textCase(nil)

                    Section {
                        DisclosureGroup("Advanced Display & Terminology", isExpanded: $showMoreOptions) {
                            let editColFields: [FieldDefinition] = editingCollection.map { store.fields(for: $0.id) } ?? []
                            let addressFields = CurioCollectionMapResolver.anyAddressFields(in: editColFields)
                            let hasAddressField: Bool = {
                                if editingCollection != nil {
                                    return !addressFields.isEmpty
                                }
                                return selectedBlueprint?.makeSchema().fields.contains(where: { $0.kind == .address }) == true
                            }()
                            let allowedPreviewModes = CollectionCardPreviewMode.allCases.filter {
                                $0 != .mapPreview || hasAddressField || cardPreviewMode == .mapPreview
                            }

                            Picker("Card Preview", selection: $cardPreviewMode) {
                                ForEach(allowedPreviewModes) { previewMode in
                                    Text(previewMode.displayName).tag(previewMode)
                                }
                            }

                            if cardPreviewMode == .specificImageField,
                               editingCollection != nil {
                                let imgFields = editColFields.filter { $0.kind == .image }
                                if !imgFields.isEmpty {
                                    Picker("Image Field", selection: $cardPreviewFieldID) {
                                        Text("Automatic").tag(UUID?.none)
                                        ForEach(imgFields) { imgF in
                                            Text(imgF.name).tag(UUID?.some(imgF.id))
                                        }
                                    }
                                }
                            } else if cardPreviewMode == .mapPreview,
                                      addressFields.count > 1 {
                                Picker("Map Field", selection: $cardPreviewFieldID) {
                                    Text("Automatic").tag(UUID?.none)
                                    ForEach(addressFields) { addrF in
                                        Text(addrF.name).tag(UUID?.some(addrF.id))
                                    }
                                }
                            }

                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text("Singular Label")
                                    .frame(minWidth: 100, alignment: .leading)
                                TextField("Document", text: $itemSingularName)
                                    .multilineTextAlignment(.trailing)
                            }

                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text("Plural Label")
                                    .frame(minWidth: 100, alignment: .leading)
                                TextField("Documents", text: $itemPluralName)
                                    .multilineTextAlignment(.trailing)
                            }
                        }
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                .curioMobileListEdgeBlur()
                .navigationTitle(editingCollection != nil ? "Edit collection" : "New collection")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        if editingCollection == nil {
                            Button {
                                withAnimation(CurioMobileAppleMotion.selectionSpring) {
                                    showFormStep = false
                                }
                            } label: {
                                CurioAppleToolbarIcon("chevron.backward")
                            }
                            .accessibilityLabel("Back")
                        } else {
                            Button {
                                dismiss()
                            } label: {
                                CurioAppleToolbarIcon("xmark")
                            }
                            .accessibilityLabel("Cancel")
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        MobileInfoGuideButton(
                            title: "Collection Options",
                            summary: "Customize how documents in this collection are organized, protected, and synced.",
                            steps: [
                                ("Protect with password / Face ID", "Encrypts every document and media attachment in this collection on disk with AES-256-GCM and hides it from search until unlocked."),
                                ("Keep on this device only", "Excludes this collection from multi-device QR sync so sensitive local collections never leave this device."),
                                ("Shortcuts Access", "Choose Allowed, Require Face ID, or Hidden to control whether this collection is available to Apple Shortcuts and Siri."),
                                ("Auto fill from online catalog", "Enables title and ISBN/barcode lookups from public catalogs when adding or editing documents."),
                                ("Grouping", "Choose Dividers for clean card breaks or Sections to show named section headers above field groups.")
                            ]
                        )
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            saveCollection()
                        } label: {
                            CurioAppleToolbarIcon("checkmark")
                        }
                        .accessibilityLabel(editingCollection != nil ? "Save" : "Create")
                    }
                }
            }
        }
    }

    private func saveCollection() {
        let cleanedSingular = itemSingularName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedPlural = itemPluralName.trimmingCharacters(in: .whitespacesAndNewlines)
        if var existing = editingCollection {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            existing.name = trimmed.isEmpty ? existing.name : trimmed
            existing.iconName = iconName
            existing.accentHex = accentHex
            existing.parentID = parentID
            existing.isLocked = isLocked
            existing.localOnly = localOnly
            existing.autoFillEnabled = autoFillEnabled
            existing.catalogCategory = catalogCategory
            existing.groupingMode = groupingMode
            existing.shortcutsPolicy = shortcutsPolicy
            existing.itemSingularName = cleanedSingular.isEmpty ? nil : cleanedSingular
            existing.itemPluralName = cleanedPlural.isEmpty ? nil : cleanedPlural
            existing.browsingMode = browsingMode
            existing.defaultLayout = browsingMode == .gallery ? .grid : .table
            existing.galleryCardStyle = galleryCardStyle
            existing.cardPreviewMode = cardPreviewMode
            existing.cardPreviewFieldID = (cardPreviewMode == .specificImageField || cardPreviewMode == .mapPreview) ? cardPreviewFieldID : nil
            if catalogCategory == .customREST {
                var cfg = existing.customCatalogConfig ?? CustomRESTCatalogConfig()
                cfg.endpointTemplate = customEndpoint
                existing.customCatalogConfig = cfg
            }
            store.updateCollection(existing)
            dismiss()
        } else if store.isTutorialStepActive(.makeCollection) {
            if let created = store.createTutorialSneakerCollectionFromSheet(
                name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? SneakerTutorialSpec.defaultCollectionName : name,
                iconName: iconName,
                accentHex: accentHex,
                parentID: parentID
            ) {
                let createdID = created.id
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.20) {
                    store.tutorialPresentedFieldsCollectionID = createdID
                }
            }
        } else {
            if var created = store.createCollection(
                blueprint: selectedBlueprint,
                name: name,
                iconName: iconName,
                accentHex: accentHex,
                parentID: parentID,
                isLocked: isLocked,
                localOnly: localOnly,
                autoFillEnabled: autoFillEnabled,
                catalogCategory: catalogCategory,
                groupingMode: groupingMode,
                shortcutsPolicy: shortcutsPolicy,
                itemSingularName: cleanedSingular.isEmpty ? nil : cleanedSingular,
                itemPluralName: cleanedPlural.isEmpty ? nil : cleanedPlural,
                browsingMode: browsingMode,
                galleryCardStyle: galleryCardStyle
            ) {
                var needsUpdate = false
                if created.cardPreviewMode != cardPreviewMode || created.cardPreviewFieldID != cardPreviewFieldID {
                    created.cardPreviewMode = cardPreviewMode
                    created.cardPreviewFieldID = (cardPreviewMode == .specificImageField || cardPreviewMode == .mapPreview) ? cardPreviewFieldID : nil
                    needsUpdate = true
                }
                if autoFillEnabled && catalogCategory == .customREST {
                    var cfg = created.customCatalogConfig ?? CustomRESTCatalogConfig()
                    cfg.endpointTemplate = customEndpoint
                    created.customCatalogConfig = cfg
                    needsUpdate = true
                }
                if needsUpdate {
                    store.updateCollection(created)
                }
                dismiss()
            }
        }
    }
}

// MARK: - Main Home Tab Dynamic Sections: Daily Home Tip, Unified Full-Width Pinned Cards & Horizontal Recent Gallery Shelf

private struct MobileHomeDirectTapStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        MobileHomeDirectTapBody(configuration: configuration)
    }

    private struct MobileHomeDirectTapBody: View {
        let configuration: Configuration
        @State private var isPressed: Bool = false

        var body: some View {
            configuration.label
                .scaleEffect(isPressed ? 0.985 : 1.0)
                .opacity(isPressed ? 0.92 : 1.0)
                .animation(.easeOut(duration: 0.12), value: isPressed)
                .onTapGesture {
                    isPressed = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) {
                        isPressed = false
                    }
                    configuration.trigger()
                }
        }
    }
}

struct MobileHomeTipSection: View {
    @Bindable var store: MobileWorkspaceStore

    var body: some View {
        if !store.isOnboardingTutorialActive {
            CurioNativeHomeGettingStartedTipView(
                onOpenGettingStarted: {
                    store.openGettingStartedGuide()
                },
                onStartGuidedTour: {
                    store.startInteractiveGuidedTour()
                }
            )
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
    }
}

struct MobileHomePinnedShowcaseSection: View {
    @Bindable var store: MobileWorkspaceStore
    @Binding var isExpanded: Bool
    var onEditDocument: (DocumentRecord) -> Void
    var onNewDocument: (UUID) -> Void
    var onQuickRecipes: (DocumentRecord) -> Void
    var onShareDocument: (DocumentRecord) -> Void

    @Environment(\.colorScheme) private var colorScheme

    private let columns: [GridItem] = [
        GridItem(.flexible(minimum: 120), spacing: 8),
        GridItem(.flexible(minimum: 120), spacing: 8)
    ]

    var body: some View {
        let pins = store.pinnedDocuments
        if !pins.isEmpty {
            Section {
                if isExpanded {
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(pins) { doc in
                            pinnedGridTile(for: doc)
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            } header: {
                CurioMobileCollapsibleSectionHeader("Pinned", isExpanded: $isExpanded)
            }
            .textCase(nil)
        }
    }

    private func pinnedGridTile(for doc: DocumentRecord) -> some View {
        let col = store.collections.first(where: { $0.id == doc.collectionID })
        let fields = store.fields(for: doc.collectionID)
        let activeFields = fields.filter { store.isFieldConditionallyVisible($0, on: doc) }
        let media = doc.coverMedia(fields: activeFields)
        let title = doc.primaryTitle(fields: fields)
        let mapAddress: AddressFieldValue? = activeFields
            .first(where: { $0.kind == .address })
            .flatMap { f in
                let addr = AddressFieldValue.from(doc.values[f.id])
                return addr.isEmpty ? nil : addr
            }
        let fallbackSymbol = col?.iconName ?? "doc.text.fill"
        let accentHex = col?.accentHex ?? "#007AFF"

        return Button {
            store.selectedCollectionID = doc.collectionID
            store.selectedDocumentID = doc.id
            store.collectionsNavPath.append(.document(doc.id))
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                GeometryReader { geo in
                    let stageSize = CGSize(width: max(1, geo.size.width), height: 82)
                    MobileVaultThumbnailView(
                        store: store,
                        mediaRef: media,
                        collectionID: doc.collectionID,
                        preferOriginal: false,
                        maxPixelDimension: 360
                    ) { uiImg in
                        if let cgImg = uiImg.cgImage {
                            CurioUniformCGImageStageContent(
                                cgImage: cgImg,
                                stageSize: stageSize,
                                reservesBottomOverlaySpace: false
                            )
                        }
                    } placeholder: {
                        if let mapAddress {
                            CurioCardMapPreviewStage(
                                addressValue: mapAddress,
                                accentHex: accentHex,
                                stageSize: stageSize,
                                reservesBottomOverlaySpace: false
                            )
                        } else {
                            CurioCraftDocumentPreviewStage(
                                snippets: [],
                                fallbackSymbol: fallbackSymbol,
                                accentHex: accentHex,
                                stageSize: stageSize,
                                reservesBottomOverlaySpace: false
                            )
                        }
                    }
                }
                .frame(height: 82)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                HStack(alignment: .center, spacing: 6) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 4)

                    CurioAppleDisclosureChevron()
                }
                .frame(height: 38, alignment: .center)
                .padding(.horizontal, 2)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(
                Color(.secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05),
                        lineWidth: 0.75
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(MobileHomeDirectTapStyle())
        .contextMenu {
            MobileDocumentContextMenuActions(
                store: store,
                document: doc,
                showsShowInCollection: true,
                onEditDocument: onEditDocument,
                onNewDocument: onNewDocument,
                onQuickRecipes: onQuickRecipes,
                onShareDocument: onShareDocument
            )
        } preview: {
            MobileDocumentContextPreviewCard(store: store, document: doc)
        }
    }
}

struct MobileHomeRecentGallerySection: View {
    @Bindable var store: MobileWorkspaceStore
    @Binding var isExpanded: Bool
    var onEditDocument: (DocumentRecord) -> Void
    var onNewDocument: (UUID) -> Void
    var onQuickRecipes: (DocumentRecord) -> Void
    var onShareDocument: (DocumentRecord) -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let recent = store.recentDocuments(limit: 10)
        if !recent.isEmpty {
            Section {
                if isExpanded {
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 10) {
                            ForEach(recent) { doc in
                                if let col = store.collectionsByID[doc.collectionID] {
                                    recentGalleryCard(doc: doc, col: col)
                                }
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .scrollTargetBehavior(.viewAligned)
                    .scrollClipDisabled()
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            } header: {
                CurioMobileCollapsibleSectionHeader("Recent", isExpanded: $isExpanded)
            }
            .textCase(nil)
        }
    }

    private func recentGalleryCard(doc: DocumentRecord, col: CollectionSchema) -> some View {
        let fields = store.fields(for: col.id)
        let activeFields = fields.filter { store.isFieldConditionallyVisible($0, on: doc) }
        let media = doc.coverMedia(fields: activeFields)
        let mapAddress = (media == nil) ? doc.resolvedCardPreviewAddress(in: col, fields: activeFields) : nil
        let title = doc.primaryTitle(fields: fields)

        return Button {
            store.selectedCollectionID = doc.collectionID
            store.selectedDocumentID = doc.id
            store.collectionsNavPath.append(.document(doc.id))
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                CurioUniformFourThreeStage(cornerRadius: 9) { stageSize in
                    MobileVaultThumbnailView(
                        store: store,
                        mediaRef: media,
                        collectionID: col.id,
                        preferOriginal: false,
                        maxPixelDimension: 420
                    ) { uiImg in
                        if let cgImg = uiImg.cgImage {
                            CurioUniformCGImageStageContent(
                                cgImage: cgImg,
                                stageSize: stageSize,
                                reservesBottomOverlaySpace: false
                            )
                        }
                    } placeholder: {
                        if let mapAddress {
                            CurioCardMapPreviewStage(
                                addressValue: mapAddress,
                                accentHex: col.accentHex,
                                stageSize: stageSize,
                                reservesBottomOverlaySpace: false
                            )
                        } else {
                            CurioCraftDocumentPreviewStage(
                                snippets: [],
                                fallbackSymbol: col.iconName,
                                accentHex: col.accentHex,
                                stageSize: stageSize,
                                reservesBottomOverlaySpace: false
                            )
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(col.name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    Spacer(minLength: 0)
                }
                .frame(height: 54, alignment: .topLeading)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(.horizontal, 2)
            }
            .padding(8)
            .frame(width: 176)
            .background(
                Color(.secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05),
                        lineWidth: 0.75
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(MobileHomeDirectTapStyle())
        .contextMenu {
            MobileDocumentContextMenuActions(
                store: store,
                document: doc,
                showsShowInCollection: true,
                onEditDocument: onEditDocument,
                onNewDocument: onNewDocument,
                onQuickRecipes: onQuickRecipes,
                onShareDocument: onShareDocument
            )
        } preview: {
            MobileDocumentContextPreviewCard(store: store, document: doc)
        }
    }
}
