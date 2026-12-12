import AppKit
import CurioCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Shared Document Native Sharing Helper (`NSSharingServicePicker`)

@MainActor
public enum CurioDocumentShareHelper {
    public static func normalizedPixelSizeImage(from data: Data) -> NSImage? {
        guard let img = NSImage(data: data), img.isValid else { return nil }
        if let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil),
           cg.width > 0,
           cg.height > 0 {
            img.size = NSSize(width: cg.width, height: cg.height)
        } else if let rep = img.representations.first,
                  rep.pixelsWide > 0,
                  rep.pixelsHigh > 0 {
            img.size = NSSize(width: rep.pixelsWide, height: rep.pixelsHigh)
        }
        return img
    }

    public static func loadNSImage(for mediaRef: MediaReference, vault: MediaVault) -> NSImage? {
        let decKey = vault.isMediaEncryptedOnDisk(mediaRef)
            ? CurioAppEnvironment.shared.activeStore.vaultKeyManager.unlockedSymmetricKey
            : nil
        if let origData = try? vault.loadImageData(for: mediaRef, preferOriginal: true, decryptionKey: decKey),
           let img = normalizedPixelSizeImage(from: origData) {
            return img
        }
        if let thumbData = try? vault.loadImageData(for: mediaRef, preferOriginal: false, decryptionKey: decKey),
           let img = normalizedPixelSizeImage(from: thumbData) {
            return img
        }
        return nil
    }

    public static func shareItems(for doc: DocumentRecord, in store: WorkspaceStore) -> [Any] {
        var items: [Any] = [store.formattedDocumentSummaryText(for: doc)]
        let fields = store.fieldsByCollection[doc.collectionID] ?? []
        if let cover = doc.coverMedia(fields: fields),
           let nsImg = loadNSImage(for: cover, vault: store.mediaVault) {
            items.append(nsImg)
        }
        return items
    }

    public static func presentShare(
        for doc: DocumentRecord,
        in store: WorkspaceStore,
        relativeTo anchorView: NSView? = nil
    ) {
        let items = shareItems(for: doc, in: store)
        CurioSharingPresenter.present(items: items, relativeTo: anchorView)
    }

    public static func exportSingleDocument(_ doc: DocumentRecord, in store: WorkspaceStore, asJSON: Bool) {
        guard let col = store.collections.first(where: { $0.id == doc.collectionID }) else { return }
        let fields = store.fieldsByCollection[col.id] ?? []
        let rawTitle = doc.primaryTitle(fields: fields)
        let safeTitle = rawTitle.replacingOccurrences(of: "[^A-Za-z0-9_-]", with: "_", options: .regularExpression)
        let panel = NSSavePanel()
        if asJSON {
            panel.nameFieldStringValue = "\(safeTitle.isEmpty ? doc.shortID : safeTitle).json"
            panel.allowedContentTypes = [.json]
            if panel.runModal() == .OK, let url = panel.url {
                let data = SpreadsheetBridgeCodec.encodeJSONRecordsData(
                    collection: col,
                    fields: fields,
                    documents: [doc],
                    context: store.formulaContext
                )
                try? data.write(to: url, options: .atomic)
                store.alertBannerMessage = "Exported document JSON."
            }
        } else {
            panel.nameFieldStringValue = "\(safeTitle.isEmpty ? doc.shortID : safeTitle).md"
            panel.allowedContentTypes = [.plainText]
            if panel.runModal() == .OK, let url = panel.url {
                let text = store.formattedDocumentSummaryText(for: doc)
                try? Data(text.utf8).write(to: url, options: .atomic)
                store.alertBannerMessage = "Exported document summary."
            }
        }
    }
}

// MARK: - Unified Apple Notes–Style Top-Right Scoped Search Bar (`🔍▾ Search`, `36pt` Liquid Glass Capsule)

public struct CurioGlobalSearchPill: View {
    @Bindable var store: WorkspaceStore
    public var externalFocusBinding: Binding<Bool>?
    public var availableContainerWidth: CGFloat?
    public var smoothedContainerWidth: CGFloat?
    public var glassNamespace: Namespace.ID?
    public var glassMorphID: String
    public var liquidMotion: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var internalFocused: Bool = false
    @State private var latchedCollapsedState: Bool?

    public init(
        store: WorkspaceStore,
        isSearchFieldFocused: Binding<Bool>? = nil,
        availableContainerWidth: CGFloat? = nil,
        smoothedContainerWidth: CGFloat? = nil,
        glassNamespace: Namespace.ID? = nil,
        glassMorphID: String = "curio.toolbar.search",
        liquidMotion: CGFloat = 0
    ) {
        self.store = store
        self.externalFocusBinding = isSearchFieldFocused
        self.availableContainerWidth = availableContainerWidth
        self.smoothedContainerWidth = smoothedContainerWidth
        self.glassNamespace = glassNamespace
        self.glassMorphID = glassMorphID
        self.liquidMotion = liquidMotion
    }

    private var isFocused: Bool {
        externalFocusBinding?.wrappedValue ?? internalFocused
    }

    private func setFocused(_ val: Bool) {
        CurioMotion.performLiquidToolbar(reduceMotion: reduceMotion) {
            internalFocused = val
            externalFocusBinding?.wrappedValue = val
        }
    }

    private var hasActiveQueryOrToken: Bool {
        !store.searchQuery.isEmpty || store.activeQuickSearchToken != nil
    }

    /// Continuous, step-free width curve (`C¹` smooth blend) so `[Edit]`, `[Share ⋯]`, and `[Search]`
    /// never jump backwards across discrete breakpoints during live window or split-column resizing.
    public static func continuousWidthSpec(
        for containerWidth: CGFloat?,
        liveCeilingWidth: CGFloat? = nil,
        isFocused: Bool = false
    ) -> (min: CGFloat, ideal: CGFloat, max: CGFloat) {
        guard let rawW = containerWidth else {
            return (156, 228, 268)
        }
        let t = max(0.0, min(1.0, (rawW - 360.0) / (780.0 - 360.0)))
        let smoothstep = t * t * (3.0 - 2.0 * t)
        let blended = 0.72 * t + 0.28 * smoothstep
        let baseTarget = 128.0 + (288.0 - 128.0) * blended

        let ceilingW = liveCeilingWidth ?? rawW
        let ceilingT = max(0.0, min(1.0, (ceilingW - 360.0) / (780.0 - 360.0)))
        let minWidth = max(92.0, 96.0 + 44.0 * ceilingT)

        let targetWidth: CGFloat
        if isFocused {
            let focusTarget = max(baseTarget, min(236.0, max(148.0, ceilingW * 0.44)))
            targetWidth = focusTarget
        } else {
            targetWidth = baseTarget
        }
        let resolvedMin = min(targetWidth, minWidth)
        return (min: resolvedMin, ideal: targetWidth, max: targetWidth)
    }

    private var shouldCollapseToIconButton: Bool {
        if isFocused || hasActiveQueryOrToken {
            return false
        }
        guard let w = availableContainerWidth else { return false }
        if let latched = latchedCollapsedState {
            return latched ? (w < 444) : (w < 430)
        }
        return w < 436
    }

    private var widthSpec: (min: CGFloat, ideal: CGFloat, max: CGFloat) {
        Self.continuousWidthSpec(
            for: availableContainerWidth ?? smoothedContainerWidth,
            liveCeilingWidth: availableContainerWidth,
            isFocused: isFocused
        )
    }

    private var placeholderText: String {
        if let token = store.activeQuickSearchToken {
            return token.rawValue
        }
        if store.showingFavoritesOnly {
            return "Search Pinned"
        }
        if store.searchScope == .currentCollection, let col = store.activeCollection {
            return "Search \(col.name)"
        }
        return "Search"
    }

    private var quantizedLiveWidthBucket: Int {
        guard let w = availableContainerWidth else { return -1 }
        return Int((w / 2.0).rounded())
    }

    public var body: some View {
        Group {
            if shouldCollapseToIconButton {
                CurioToolbarCircleButton(
                    systemImage: "magnifyingglass",
                    helpText: "Search (⌘F)",
                    accessibilityTitle: "Search Workspace"
                ) {
                    setFocused(true)
                    DispatchQueue.main.async {
                        store.focusCollectionSearchTrigger += 1
                    }
                }
                .curioGlassMorphID(glassMorphID, in: glassNamespace, transition: .matchedGeometry)
            } else {
                expandedSearchCapsule
                    .curioGlassMorphID(glassMorphID, in: glassNamespace, transition: .matchedGeometry)
            }
        }
        .onChange(of: quantizedLiveWidthBucket) { _, _ in
            guard let w = availableContainerWidth else { return }
            let current = latchedCollapsedState ?? (w < 436)
            let next: Bool
            if current {
                next = w < 444
            } else {
                next = w < 430
            }
            if latchedCollapsedState != next {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    latchedCollapsedState = next
                }
            }
        }
    }

    private var expandedSearchCapsule: some View {
        let spec = widthSpec

        return HStack(spacing: 6) {
            // `🔍▾` Scope & Quick Filter Menu (All Collections vs Current Collection + Suggested Tokens)
            ZStack {
                HStack(spacing: 2.5) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13.5, weight: .medium))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                }
                .foregroundStyle(store.activeQuickSearchToken != nil ? Color.accentColor : Color.secondary)
                .allowsHitTesting(false)

                Menu {
                    Button {
                        store.searchScope = .allCollections
                    } label: {
                        HStack {
                            Text("All Collections")
                            if store.searchScope == .allCollections {
                                Image(systemName: "checkmark")
                            }
                        }
                    }

                    Button {
                        store.searchScope = .currentCollection
                    } label: {
                        HStack {
                            if let col = store.activeCollection, !store.showingFavoritesOnly {
                                Text("Current Collection (\(col.name))")
                            } else {
                                Text("Current Collection")
                            }
                            if store.searchScope == .currentCollection {
                                Image(systemName: "checkmark")
                            }
                        }
                    }

                    Divider()

                    ForEach(WorkspaceQuickSearchToken.allCases) { token in
                        Button {
                            if store.activeQuickSearchToken == token {
                                store.activeQuickSearchToken = nil
                            } else {
                                store.activeQuickSearchToken = token
                            }
                        } label: {
                            Label(
                                token.rawValue,
                                systemImage: store.activeQuickSearchToken == token ? "checkmark" : token.symbolName
                            )
                        }
                    }

                    if store.activeQuickSearchToken != nil {
                        Button("Clear Quick Filter") {
                            store.activeQuickSearchToken = nil
                        }
                    }

                    Divider()

                    Button {
                        CurioFocusHelper.resignActiveTextInput()
                        store.commandPaletteInitialTab = 1
                        store.showCommandPaletteSheet = true
                    } label: {
                        Label("Online Catalog Auto-Fill…", systemImage: "sparkles")
                    }
                } label: {
                    Image(nsImage: CurioHitTargetImage.transparent(width: 28, height: 28))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .focusEffectDisabled()
                .frame(width: 28, height: 28)
                .accessibilityLabel("Search Scope")
            }
            .frame(width: 28, height: 28)
            .help("Search Scope: \(store.searchScope.rawValue)")

            if let activeToken = store.activeQuickSearchToken {
                Button {
                    store.activeQuickSearchToken = nil
                } label: {
                    Image(systemName: activeToken.symbolName)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(Color.accentColor, in: Circle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .help("Active filter: \(activeToken.rawValue) (click to clear)")
            }

            ClickToFocusSearchField(
                placeholder: placeholderText,
                text: $store.searchQuery,
                focusTrigger: store.focusCollectionSearchTrigger,
                onFocusChange: { focused in
                    setFocused(focused)
                }
            )
            .frame(height: 20)
            .accessibilityLabel("Search Workspace")

            if hasActiveQueryOrToken {
                Button {
                    store.searchQuery = ""
                    store.activeQuickSearchToken = nil
                    CurioFocusHelper.resignActiveTextInput()
                    setFocused(false)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13.5))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .accessibilityLabel("Clear Search")
            }
        }
        .padding(.horizontal, 12)
        .frame(minWidth: spec.min, idealWidth: spec.ideal, maxWidth: spec.max)
        .frame(height: CurioTopBarMetrics.controlHeight)
        .layoutPriority(1)
        .curioLiquidGlassCapsule(interactive: true)
        .overlay {
            if isFocused {
                Capsule()
                    .strokeBorder(Color.accentColor.opacity(0.72), lineWidth: 1.75)
                    .allowsHitTesting(false)
            }
        }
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
        if let nsImage = Self.cachedOrLoadedNSImage(mediaRef: mediaRef, vault: vault, preferOriginal: preferOriginal) {
            Image(nsImage: nsImage)
                .resizable()
                .interpolation(.high)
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

    public static func fittedDimensions(
        for imageSize: NSSize,
        maxWidth: CGFloat,
        maxHeight: CGFloat,
        minSide: CGFloat = 18
    ) -> CGSize {
        let rawW = max(1, imageSize.width)
        let rawH = max(1, imageSize.height)
        let scale = min(maxWidth / rawW, maxHeight / rawH)
        let fittedW = max(minSide, min(maxWidth, (rawW * scale * 2).rounded() / 2))
        let fittedH = max(minSide, min(maxHeight, (rawH * scale * 2).rounded() / 2))
        return CGSize(width: fittedW, height: fittedH)
    }

    public static func cachedOrLoadedNSImage(
        mediaRef: MediaReference,
        vault: MediaVault,
        preferOriginal: Bool
    ) -> NSImage? {
        let key = "\(mediaRef.sha256)-\(preferOriginal ? "orig" : "thumb")" as NSString
        if let cached = CurioImageMemoryCache.shared.object(forKey: key) {
            return cached
        }

        let decKey = vault.isMediaEncryptedOnDisk(mediaRef)
            ? CurioAppEnvironment.shared.activeStore.vaultKeyManager.unlockedSymmetricKey
            : nil

        if preferOriginal,
           let origData = try? vault.loadImageData(for: mediaRef, preferOriginal: true, decryptionKey: decKey),
           let img = CurioDocumentShareHelper.normalizedPixelSizeImage(from: origData) {
            CurioImageMemoryCache.shared.setObject(img, forKey: key)
            return img
        }
        if let thumbData = try? vault.loadImageData(for: mediaRef, preferOriginal: false, decryptionKey: decKey),
           let img = CurioDocumentShareHelper.normalizedPixelSizeImage(from: thumbData) {
            CurioImageMemoryCache.shared.setObject(img, forKey: key)
            return img
        }
        if let origData = try? vault.loadImageData(for: mediaRef, preferOriginal: true, decryptionKey: decKey),
           let img = CurioDocumentShareHelper.normalizedPixelSizeImage(from: origData) {
            CurioImageMemoryCache.shared.setObject(img, forKey: key)
            return img
        }
        return nil
    }
}

/// Aspect-preserving cover/photo view that computes exact pixel-true dimensions so portrait book covers,
/// square icons, and landscape cards never get cropped or cut off on the right, left, top, or bottom.
public struct VaultFittedImagePreview: View {
    public let mediaRef: MediaReference
    public let vault: MediaVault
    public var preferOriginal: Bool = false
    public var maxWidth: CGFloat
    public var maxHeight: CGFloat
    public var cornerRadius: CGFloat = 8
    public var showsSubtleBorder: Bool = true
    public var uniformContainer: Bool = false
    public var contentPadding: CGFloat = 0
    @Environment(\.colorScheme) private var colorScheme

    public init(
        mediaRef: MediaReference,
        vault: MediaVault,
        preferOriginal: Bool = false,
        maxWidth: CGFloat,
        maxHeight: CGFloat,
        cornerRadius: CGFloat = 8,
        showsSubtleBorder: Bool = true,
        uniformContainer: Bool = false,
        contentPadding: CGFloat = 0
    ) {
        self.mediaRef = mediaRef
        self.vault = vault
        self.preferOriginal = preferOriginal
        self.maxWidth = maxWidth
        self.maxHeight = maxHeight
        self.cornerRadius = cornerRadius
        self.showsSubtleBorder = showsSubtleBorder
        self.uniformContainer = uniformContainer
        self.contentPadding = contentPadding
    }

    public var body: some View {
        if let nsImage = VaultThumbnailImage.cachedOrLoadedNSImage(
            mediaRef: mediaRef,
            vault: vault,
            preferOriginal: preferOriginal
        ) {
            if uniformContainer {
                let innerMaxW = max(16, maxWidth - contentPadding * 2)
                let innerMaxH = max(16, maxHeight - contentPadding * 2)
                let size = VaultThumbnailImage.fittedDimensions(
                    for: nsImage.size,
                    maxWidth: innerMaxW,
                    maxHeight: innerMaxH,
                    minSide: min(16, min(innerMaxW, innerMaxH))
                )
                let innerRadius = max(4, cornerRadius - max(2, contentPadding * 0.5))
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.065 : 0.04))

                    Image(nsImage: nsImage)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: size.width, height: size.height)
                        .clipShape(RoundedRectangle(cornerRadius: innerRadius, style: .continuous))
                }
                .frame(width: maxWidth, height: maxHeight)
                .overlay {
                    if showsSubtleBorder {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                    }
                }
                .fixedSize()
            } else {
                let size = VaultThumbnailImage.fittedDimensions(
                    for: nsImage.size,
                    maxWidth: maxWidth,
                    maxHeight: maxHeight,
                    minSide: min(22, min(maxWidth, maxHeight))
                )
                Image(nsImage: nsImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: size.width, height: size.height)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    .overlay {
                        if showsSubtleBorder {
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.75)
                        }
                    }
                    .fixedSize()
            }
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
                Image(systemName: "photo")
                    .foregroundStyle(.secondary)
            }
            .frame(
                width: uniformContainer ? maxWidth : min(maxWidth, 44),
                height: uniformContainer ? maxHeight : min(maxHeight, 44)
            )
        }
    }
}

/// Strictly width-bounded Gallery card cover that never overflows its grid cell horizontally
/// and displays portrait book covers uncropped over a soft ambient cover backdrop.
public struct VaultGalleryCoverHeader: View {
    public let mediaRef: MediaReference
    public let vault: MediaVault
    public var height: CGFloat = 144
    public var cornerRadius: CGFloat = 10
    @Environment(\.colorScheme) private var colorScheme

    public init(
        mediaRef: MediaReference,
        vault: MediaVault,
        height: CGFloat = 144,
        cornerRadius: CGFloat = 10
    ) {
        self.mediaRef = mediaRef
        self.vault = vault
        self.height = height
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        Color.clear
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .overlay {
                GeometryReader { proxy in
                    let w = max(1, proxy.size.width)
                    let h = max(1, proxy.size.height)
                    if let nsImage = VaultThumbnailImage.cachedOrLoadedNSImage(
                        mediaRef: mediaRef,
                        vault: vault,
                        preferOriginal: false
                    ) {
                        let imgW = max(1, nsImage.size.width)
                        let imgH = max(1, nsImage.size.height)
                        let imgAspect = imgW / imgH
                        let slotAspect = w / h
                        let aspectDelta = abs(imgAspect - slotAspect) / max(slotAspect, 0.01)

                        if aspectDelta <= 0.12 {
                            Image(nsImage: nsImage)
                                .resizable()
                                .interpolation(.high)
                                .scaledToFill()
                                .frame(width: w, height: h)
                        } else {
                            ZStack {
                                Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045)

                                Image(nsImage: nsImage)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: w, height: h)
                                    .blur(radius: 22)
                                    .opacity(colorScheme == .dark ? 0.34 : 0.26)
                                    .clipped()

                                let fitted = VaultThumbnailImage.fittedDimensions(
                                    for: nsImage.size,
                                    maxWidth: max(24, w - 16),
                                    maxHeight: max(24, h - 12),
                                    minSide: 20
                                )
                                Image(nsImage: nsImage)
                                    .resizable()
                                    .interpolation(.high)
                                    .frame(width: fitted.width, height: fitted.height)
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.65)
                                    )
                                    .shadow(color: Color.black.opacity(0.16), radius: 5, x: 0, y: 2)
                            }
                            .frame(width: w, height: h)
                        }
                    } else {
                        ZStack {
                            Color.primary.opacity(0.05)
                            Image(systemName: "photo")
                                .foregroundStyle(.secondary)
                        }
                        .frame(width: w, height: h)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.65)
            )
    }
}

struct CurioToolbarIdentifierProbe: NSViewRepresentable {
    let id: String

    final class ProbeView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    func makeNSView(context: Context) -> ProbeView {
        let v = ProbeView(frame: .zero)
        v.identifier = NSUserInterfaceItemIdentifier(id)
        return v
    }

    func updateNSView(_ nsView: ProbeView, context: Context) {
        nsView.identifier = NSUserInterfaceItemIdentifier(id)
    }
}

// MARK: - Full-Resolution Image Quick Look Preview Sheet

private struct QuickLookMediaItem: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let mediaRef: MediaReference
}

private struct CurioImageQuickLookSheet: View {
    let item: QuickLookMediaItem
    let vault: MediaVault
    @Environment(\.dismiss) private var dismiss
    @State private var shareAnchorBox = CurioShareAnchorBox()

    var body: some View {
        let nsImage = CurioDocumentShareHelper.loadNSImage(for: item.mediaRef, vault: vault)

        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11.5, weight: .semibold))
                        .frame(width: 22, height: 22)
                }
                .curioGlassButton(shape: .circle)
                .accessibilityLabel("Close Preview")

                Text(item.title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .lineLimit(1)

                Spacer()

                if let nsImage {
                    CurioGlassCluster(spacing: 6) {
                        Button {
                            CurioSharingPresenter.present(items: [nsImage], relativeTo: shareAnchorBox.view)
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 13, weight: .medium))
                                .frame(width: 22, height: 22)
                        }
                        .curioGlassButton(shape: .circle)
                        .background(CurioShareAnchorView(box: shareAnchorBox))
                        .help("Share Image")

                        Button("Save…") {
                            saveImageToDisk(nsImage, defaultName: item.mediaRef.originalFilename)
                        }
                        .curioPillButton(compact: true)
                    }
                }
            }
            .padding(.horizontal, 18)
            .frame(height: 50)

            Divider()

            ZStack {
                Color.black.opacity(0.04)
                if let nsImage {
                    Image(nsImage: nsImage)
                        .resizable()
                        .scaledToFit()
                        .padding(20)
                } else {
                    Text("Unable to load image preview.")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 560, minHeight: 440)
    }

    private func saveImageToDisk(_ image: NSImage, defaultName: String) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = defaultName.isEmpty ? "Image.png" : defaultName
        panel.allowedContentTypes = [.png, .jpeg]
        if panel.runModal() == .OK, let dest = panel.url,
           let tiff = image.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff),
           let pngData = rep.representation(using: .png, properties: [:]) {
            try? pngData.write(to: dest, options: .atomic)
        }
    }
}

// MARK: - Column 3 / Right Panel: Apple Notes Unified Document Detail View & Toolbar Segment

/// Reusable Apple Notes–style `52pt` Document Detail toolbar segment (`[Compose]` | Breadcrumb / Title | `[Edit]` | `[Share  ⋯]` | `🔍▾ Search`).
/// Shared between `MainWorkspaceView`'s split-tracking unified toolbar and standalone / Gallery-opened detail views.
public struct DocumentDetailToolbarSegment: View {
    @Bindable var store: WorkspaceStore
    public var availableWidth: CGFloat
    public var showLeadingWindowControls: Bool
    public var leadingWindowControls: AnyView?
    public var galleryBackInfo: (title: String, countText: String, onBack: () -> Void)?
    public var leadingPadding: CGFloat
    public var trailingPadding: CGFloat
    public var isSearchFieldFocused: Binding<Bool>?
    public var externalGlassNamespace: Namespace.ID?

    @Namespace private var internalGlassNamespace
    @State private var toolbarShareAnchorBox = CurioShareAnchorBox()
    @State private var latchedShowCrossPill: Bool?
    @State private var latchedShowBackLabels: Bool?

    public init(
        store: WorkspaceStore,
        availableWidth: CGFloat = 680,
        showLeadingWindowControls: Bool = false,
        leadingWindowControls: AnyView? = nil,
        galleryBackInfo: (title: String, countText: String, onBack: () -> Void)? = nil,
        leadingPadding: CGFloat = 12,
        trailingPadding: CGFloat = 14,
        isSearchFieldFocused: Binding<Bool>? = nil,
        externalGlassNamespace: Namespace.ID? = nil
    ) {
        self.store = store
        self.availableWidth = availableWidth
        self.showLeadingWindowControls = showLeadingWindowControls
        self.leadingWindowControls = leadingWindowControls
        self.galleryBackInfo = galleryBackInfo
        self.leadingPadding = leadingPadding
        self.trailingPadding = trailingPadding
        self.isSearchFieldFocused = isSearchFieldFocused
        self.externalGlassNamespace = externalGlassNamespace
    }

    private var activeGlassNamespace: Namespace.ID {
        externalGlassNamespace ?? internalGlassNamespace
    }

    private var activeUnlockedDocAndCol: (doc: DocumentRecord, col: CollectionSchema)? {
        guard let doc = store.primarySelectedDocument,
              let col = store.collections.first(where: { $0.id == doc.collectionID }),
              store.isCollectionUnlocked(col) else {
            return nil
        }
        return (doc, col)
    }

    private var canAddDoc: Bool {
        if let pair = activeUnlockedDocAndCol {
            return store.isCollectionUnlocked(pair.col)
        }
        guard let col = store.activeCollection else { return false }
        return store.isCollectionUnlocked(col)
    }

    private var targetNewDocCollectionID: UUID? {
        activeUnlockedDocAndCol?.col.id ?? store.selectedCollectionID
    }

    private var shouldShowInlineTitle: Bool {
        galleryBackInfo == nil
    }

    private var shouldShowCrossCollectionWidth: Bool {
        if let latched = latchedShowCrossPill {
            return latched ? (availableWidth >= 512) : (availableWidth >= 528)
        }
        return availableWidth >= 520
    }

    private var shouldShowBackTitleLabels: Bool {
        if let latched = latchedShowBackLabels {
            return latched ? (availableWidth >= 472) : (availableWidth >= 488)
        }
        return availableWidth >= 480
    }

    private var quantizedWidthBucket: Int {
        Int((availableWidth / 2.0).rounded())
    }

    public var body: some View {
        let itemSpacing = CurioTopBarMetrics.interGroupSpacing

        HStack(spacing: itemSpacing) {
            if showLeadingWindowControls, let leadingWindowControls {
                leadingWindowControls
            }

            if let galleryBackInfo {
                galleryBackHeaderButton(galleryBackInfo, showLabels: shouldShowBackTitleLabels)
            }

            // Leading `36x36pt` Compose / New Document circle locked 1:1 with the split divider
            CurioToolbarCircleButton(
                systemImage: "square.and.pencil",
                isEnabled: canAddDoc,
                helpText: "New Document (⌘N)",
                accessibilityTitle: "New Document"
            ) {
                CurioFocusHelper.resignActiveTextInput()
                store.beginNewDocumentSheet(in: targetNewDocCollectionID)
            }
            .background(CurioToolbarIdentifierProbe(id: "curio.toolbar.composeButton"))
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(2)

            if let pair = activeUnlockedDocAndCol {
                let doc = pair.doc
                let collection = pair.col
                let fields = store.fieldsByCollection[collection.id] ?? []
                let title = doc.primaryTitle(fields: fields)
                let showCrossCollectionPill = (store.showingFavoritesOnly || store.selectedCollectionID != collection.id)
                    && shouldShowCrossCollectionWidth

                if showCrossCollectionPill {
                    Button {
                        CurioFocusHelper.resignActiveTextInput()
                        store.selectCollection(collection.id, selectingDocumentID: doc.id)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: collection.iconName)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color(hex: collection.accentHex))
                            Text(collection.name)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 11)
                        .frame(maxWidth: 168)
                        .frame(height: 30)
                        .curioLiquidGlassCapsule()
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .help("Show in \(collection.name)")
                    .accessibilityLabel("Show in \(collection.name)")
                    .layoutPriority(0.5)
                }

                if shouldShowInlineTitle {
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(minWidth: 0)
                        .layoutPriority(0)
                        .background(CurioToolbarIdentifierProbe(id: "curio.toolbar.documentTitle"))
                }

                Spacer(minLength: 8)
            } else {
                Spacer(minLength: 8)
            }

            // Unified Liquid Glass trailing cluster (`[Edit]` + `[Share]` + `[⋯]` + `[🔍▾ Search]`) with constant spacing
            CurioLiquidGlassToolbarCluster(spacing: itemSpacing) {
                if let pair = activeUnlockedDocAndCol {
                    CurioToolbarTextCapsuleButton(
                        "Edit",
                        helpText: "Edit Document (⌘E)"
                    ) {
                        CurioFocusHelper.resignActiveTextInput()
                        store.beginEditDocumentSheet(for: pair.doc.id)
                    }
                    .background(CurioToolbarIdentifierProbe(id: "curio.toolbar.editButton"))
                    .keyboardShortcut("e", modifiers: [.command])
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(2)

                    CurioToolbarCircleButton(
                        systemImage: "square.and.arrow.up",
                        helpText: "Share Document",
                        accessibilityTitle: "Share Document"
                    ) {
                        CurioFocusHelper.resignActiveTextInput()
                        CurioDocumentShareHelper.presentShare(
                            for: pair.doc,
                            in: store,
                            relativeTo: toolbarShareAnchorBox.view
                        )
                    }
                    .background(CurioShareAnchorView(box: toolbarShareAnchorBox))
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(2)

                    CurioToolbarCircleMenu(
                        systemImage: "ellipsis",
                        helpText: "Document Actions",
                        accessibilityTitle: "Document Actions"
                    ) {
                        documentActionsMenuItems(doc: pair.doc, collection: pair.col)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(2)
                }

                CurioGlobalSearchPill(
                    store: store,
                    isSearchFieldFocused: isSearchFieldFocused,
                    availableContainerWidth: availableWidth,
                    glassNamespace: activeGlassNamespace,
                    glassMorphID: "curio.toolbar.search"
                )
            }
            .layoutPriority(1.5)
        }
        .padding(.leading, showLeadingWindowControls ? CurioTopBarMetrics.trafficLightsClearanceWidth : leadingPadding)
        .padding(.trailing, trailingPadding)
        .frame(maxWidth: .infinity)
        .frame(height: CurioTopBarMetrics.height)
        .onChange(of: quantizedWidthBucket) { _, _ in
            let curCross = latchedShowCrossPill ?? (availableWidth >= 520)
            let nextCross = curCross ? (availableWidth >= 512) : (availableWidth >= 528)

            let curBack = latchedShowBackLabels ?? (availableWidth >= 480)
            let nextBack = curBack ? (availableWidth >= 472) : (availableWidth >= 488)

            if nextCross != latchedShowCrossPill || nextBack != latchedShowBackLabels {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    latchedShowCrossPill = nextCross
                    latchedShowBackLabels = nextBack
                }
            }
        }
    }

    private func galleryBackHeaderButton(
        _ back: (title: String, countText: String, onBack: () -> Void),
        showLabels: Bool
    ) -> some View {
        Button {
            CurioFocusHelper.resignActiveTextInput()
            back.onBack()
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(Color.primary.opacity(0.86))
                }
                .frame(width: CurioTopBarMetrics.controlHeight, height: CurioTopBarMetrics.controlHeight)
                .fixedSize()
                .curioLiquidGlassCircle(interactive: true)

                if showLabels {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(back.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(back.countText)
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .leading)))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .layoutPriority(1.5)
        .help("Back to \(back.title) Gallery (⌘[)")
        .accessibilityLabel("Back to \(back.title)")
    }

    @ViewBuilder
    private func documentActionsMenuItems(doc: DocumentRecord, collection: CollectionSchema) -> some View {
        let otherUnlockedCols = store.collections.filter {
            $0.id != doc.collectionID && store.isCollectionUnlocked($0)
        }

        Button {
            store.toggleFavorite(docID: doc.id)
        } label: {
            Label(
                doc.isFavorite ? "Unpin Document" : "Pin Document",
                systemImage: doc.isFavorite ? "pin.slash" : "pin"
            )
        }

        Button {
            store.beginEditDocumentSheet(for: doc.id)
        } label: {
            Label("Edit Document…", systemImage: "square.and.pencil")
        }

        Button {
            _ = store.duplicateDocument(docID: doc.id)
        } label: {
            Label("Duplicate Document", systemImage: "plus.square.on.square")
        }

        Divider()

        if !otherUnlockedCols.isEmpty {
            Menu {
                ForEach(otherUnlockedCols) { targetCol in
                    Button {
                        _ = store.moveDocument(doc.id, toCollectionID: targetCol.id)
                    } label: {
                        Label(targetCol.name, systemImage: targetCol.iconName)
                    }
                }
            } label: {
                Label("Move to", systemImage: "folder")
            }
        }

        Menu {
            Button {
                _ = store.applyCleanTemplateCloneRecipe(from: doc.id)
            } label: {
                Label("Duplicate as Clean Template", systemImage: "doc.on.doc")
            }

            Divider()

            Button {
                store.openQuickRecipesSheet(kind: .subscriptionQuickAdd, sourceDocumentID: doc.id)
            } label: {
                Label("Quick-Add Subscription…", systemImage: "creditcard.and.123")
            }

            Button {
                store.openQuickRecipesSheet(kind: .urlBookmark, sourceDocumentID: doc.id)
            } label: {
                Label("Save URL Bookmark…", systemImage: "safari")
            }

            Button {
                store.openQuickRecipesSheet(kind: .structuredClipboard, sourceDocumentID: doc.id)
            } label: {
                Label("Paste Key-Value / Spreadsheet Rows…", systemImage: "doc.on.clipboard")
            }
        } label: {
            Label("Quick Recipes", systemImage: "wand.and.stars")
        }

        Divider()

        Menu {
            Button {
                CurioDocumentShareHelper.exportSingleDocument(doc, in: store, asJSON: true)
            } label: {
                Label("Export as JSON…", systemImage: "curlybraces")
            }

            Button {
                CurioDocumentShareHelper.exportSingleDocument(doc, in: store, asJSON: false)
            } label: {
                Label("Export as Markdown…", systemImage: "doc.plaintext")
            }

            Divider()

            Button {
                let text = store.formattedDocumentSummaryText(for: doc)
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                store.alertBannerMessage = "Copied document summary to clipboard."
            } label: {
                Label("Copy Summary", systemImage: "doc.on.doc")
            }

            Button {
                let urlStr = "curio://document?id=\(doc.shortID)"
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(urlStr, forType: .string)
                store.alertBannerMessage = "Copied curio:// deep link."
            } label: {
                Label("Copy Deep Link", systemImage: "link")
            }

            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(doc.shortID, forType: .string)
                store.alertBannerMessage = "Copied Short ID \(doc.shortID)."
            } label: {
                Label("Copy Short ID (\(doc.shortID))", systemImage: "number")
            }

            Button {
                store.regenerateShortID(docID: doc.id)
            } label: {
                Label("New Short ID", systemImage: "arrow.triangle.2.circlepath.circle")
            }

            Divider()

            Button {
                Self.printDocumentSummary(doc, in: store)
            } label: {
                Label("Print…", systemImage: "printer")
            }
        } label: {
            Label("Export & Copy", systemImage: "square.and.arrow.down")
        }

        if galleryBackInfo != nil {
            Button {
                store.setInlineGalleryMode(false, for: collection.id)
            } label: {
                Label("View as List", systemImage: "list.bullet")
            }
        }

        Button {
            store.closeActiveDocument()
        } label: {
            Label("Close Document", systemImage: "xmark.circle")
        }

        Divider()

        Button(role: .destructive) {
            store.deleteDocuments(ids: [doc.id])
        } label: {
            Label("Delete Document", systemImage: "trash")
        }
    }

    @MainActor
    static func printDocumentSummary(_ doc: DocumentRecord, in store: WorkspaceStore) {
        let summary = store.formattedDocumentSummaryText(for: doc)
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 468, height: 648))
        textView.isEditable = false
        textView.font = .systemFont(ofSize: 12)
        textView.string = summary
        let printInfo = NSPrintInfo.shared
        printInfo.topMargin = 48
        printInfo.bottomMargin = 48
        printInfo.leftMargin = 48
        printInfo.rightMargin = 48
        let op = NSPrintOperation(view: textView, printInfo: printInfo)
        op.showsPrintPanel = true
        op.showsProgressPanel = true
        op.run()
    }
}

/// Applies a smooth continuous `14...20pt` horizontal inset directly inside SwiftUI's `Layout` pass
/// so resizing the right pane never triggers `@State` invalidations or formula/field-row re-evaluations.
private struct CurioResponsiveDetailInsetLayout: Layout {
    private static func resolvedInset(for width: CGFloat) -> CGFloat {
        let t = max(0.0, min(1.0, (width - 380.0) / (500.0 - 380.0)))
        return 14.0 + 6.0 * t
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let totalW = max(1, proposal.width ?? 640)
        guard let first = subviews.first else {
            return CGSize(width: totalW, height: 0)
        }
        let inset = Self.resolvedInset(for: totalW)
        let innerW = max(1, totalW - inset * 2)
        let childSize = first.sizeThatFits(ProposedViewSize(width: innerW, height: nil))
        return CGSize(width: totalW, height: childSize.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let first = subviews.first else { return }
        let inset = Self.resolvedInset(for: bounds.width)
        let innerW = max(1, bounds.width - inset * 2)
        let childSize = first.sizeThatFits(ProposedViewSize(width: innerW, height: nil))
        first.place(
            at: CGPoint(x: bounds.minX + inset, y: bounds.minY),
            anchor: .topLeading,
            proposal: ProposedViewSize(width: innerW, height: childSize.height)
        )
    }
}

public struct DocumentDetailColumnView: View {
    @Bindable var store: WorkspaceStore
    public var embedsHeaderBar: Bool
    public var containerWidth: CGFloat?
    public var showLeadingWindowControls: Bool
    public var leadingWindowControls: AnyView?
    public var galleryBackInfo: (title: String, countText: String, onBack: () -> Void)?
    public var isSearchFieldFocused: Binding<Bool>?
    public var externalGlassNamespace: Namespace.ID?

    @State private var fallbackMeasuredWidth: CGFloat = 640
    @State private var revealedSecrets: [UUID: String] = [:]
    @State private var revealedGroupItemSecrets: [String: String] = [:]
    @State private var copiedShortIDFeedback: Bool = false
    @State private var quickLookItem: QuickLookMediaItem?
    @State private var activeImageDropOrPasteFieldID: UUID?
    @State private var showDetailImageImporter: Bool = false

    public init(
        store: WorkspaceStore,
        embedsHeaderBar: Bool = true,
        containerWidth: CGFloat? = nil,
        showLeadingWindowControls: Bool = false,
        leadingWindowControls: AnyView? = nil,
        galleryBackInfo: (title: String, countText: String, onBack: () -> Void)? = nil,
        isSearchFieldFocused: Binding<Bool>? = nil,
        externalGlassNamespace: Namespace.ID? = nil
    ) {
        self.store = store
        self.embedsHeaderBar = embedsHeaderBar
        self.containerWidth = containerWidth
        self.showLeadingWindowControls = showLeadingWindowControls
        self.leadingWindowControls = leadingWindowControls
        self.galleryBackInfo = galleryBackInfo
        self.isSearchFieldFocused = isSearchFieldFocused
        self.externalGlassNamespace = externalGlassNamespace
    }

    private var effectiveHeaderWidth: CGFloat {
        containerWidth ?? fallbackMeasuredWidth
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
        .onGeometryChange(for: CGFloat.self) { proxy in
            (embedsHeaderBar && containerWidth == nil) ? proxy.size.width : 0
        } action: { newW in
            if embedsHeaderBar, containerWidth == nil, newW > 1, abs(fallbackMeasuredWidth - newW) > 0.5 {
                fallbackMeasuredWidth = newW
            }
        }
        .sheet(item: $quickLookItem) { item in
            CurioImageQuickLookSheet(item: item, vault: store.mediaVault)
        }
        .fileImporter(
            isPresented: $showDetailImageImporter,
            allowedContentTypes: [.image],
            allowsMultipleSelection: false
        ) { result in
            guard let doc = store.primarySelectedDocument,
                  let fieldID = activeImageDropOrPasteFieldID,
                  case .success(let urls) = result,
                  let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url) {
                store.attachImageData(data, filename: url.lastPathComponent, to: doc.id, fieldID: fieldID)
            }
        }
    }

    // MARK: - Calm Empty Placeholder State

    private var emptyPlaceholderDetailView: some View {
        let canAddDoc: Bool = {
            guard let col = store.activeCollection else { return false }
            return store.isCollectionUnlocked(col)
        }()

        return VStack(spacing: 0) {
            if embedsHeaderBar {
                ZStack {
                    CurioToolbarWindowDragArea()
                    DocumentDetailToolbarSegment(
                        store: store,
                        availableWidth: effectiveHeaderWidth,
                        showLeadingWindowControls: showLeadingWindowControls,
                        leadingWindowControls: leadingWindowControls,
                        galleryBackInfo: galleryBackInfo,
                        leadingPadding: 14,
                        trailingPadding: 14,
                        isSearchFieldFocused: isSearchFieldFocused,
                        externalGlassNamespace: externalGlassNamespace
                    )
                }
                .frame(height: CurioTopBarMetrics.height)
            } else {
                Color.clear
                    .frame(height: CurioTopBarMetrics.height)
                    .allowsHitTesting(false)
            }

            VStack(spacing: 12) {
                Spacer()
                Image(systemName: "doc.richtext")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(.quaternary)
                Text("Select a document or create a new one")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.tertiary)
                if canAddDoc {
                    Button {
                        CurioFocusHelper.resignActiveTextInput()
                        if let col = store.activeCollection {
                            store.beginNewDocumentSheet(in: col.id)
                        }
                    } label: {
                        Label("New Document", systemImage: "square.and.pencil")
                    }
                    .curioPillButton()
                    .padding(.top, 2)
                }
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Populated Read-Mode Grouped Cards View (Full-Height Scroll Beneath Unified 52pt Top Bar)

    private func populatedDetailView(doc: DocumentRecord, collection: CollectionSchema) -> some View {
        let cardGroups = store.groupedFieldCards(
            for: collection.id,
            includeHidden: false,
            editableOnly: false,
            evaluatingVisibilityFor: doc
        )

        return ScrollView {
            CurioResponsiveDetailInsetLayout {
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

                    // Bottom Short ID Card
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
                    .contextMenu {
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(doc.shortID, forType: .string)
                            store.alertBannerMessage = "Copied Short ID \(doc.shortID)."
                        } label: {
                            Label("Copy Short ID", systemImage: "number")
                        }
                        Button {
                            let urlStr = "curio://document?id=\(doc.shortID)"
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(urlStr, forType: .string)
                            store.alertBannerMessage = "Copied curio:// deep link."
                        } label: {
                            Label("Copy Deep Link", systemImage: "link")
                        }
                        Divider()
                        Button {
                            store.regenerateShortID(docID: doc.id)
                        } label: {
                            Label("Generate New Short ID", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .curioFluidScroll {
            if embedsHeaderBar {
                ZStack {
                    CurioToolbarWindowDragArea()
                    DocumentDetailToolbarSegment(
                        store: store,
                        availableWidth: effectiveHeaderWidth,
                        showLeadingWindowControls: showLeadingWindowControls,
                        leadingWindowControls: leadingWindowControls,
                        galleryBackInfo: galleryBackInfo,
                        leadingPadding: 14,
                        trailingPadding: 14,
                        isSearchFieldFocused: isSearchFieldFocused,
                        externalGlassNamespace: externalGlassNamespace
                    )
                }
                .frame(height: CurioTopBarMetrics.height)
            } else {
                Color.clear
                    .frame(height: CurioTopBarMetrics.height)
                    .allowsHitTesting(false)
            }
        }
        .ignoresSafeArea(.container, edges: .top)
        .onChange(of: doc.id) { _, _ in
            revealedSecrets.removeAll()
            revealedGroupItemSecrets.removeAll()
        }
    }

    // MARK: - Individual Read-Mode Field Presentation Inside Grouped Card + Rich Context Menus

    @ViewBuilder
    private func detailFieldRow(field: FieldDefinition, doc: DocumentRecord, collection: CollectionSchema) -> some View {
        let formattedValue = store.displayString(for: field, on: doc)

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
        .contentShape(Rectangle())
        .contextMenu {
            if field.kind == .image {
                imageFieldContextMenuItems(field: field, doc: doc, collection: collection)
            } else {
                detailFieldContextMenuItems(field: field, doc: doc, formattedValue: formattedValue)
            }
        }
    }

    @ViewBuilder
    private func detailFieldContextMenuItems(
        field: FieldDefinition,
        doc: DocumentRecord,
        formattedValue: String
    ) -> some View {
        if field.kind == .secret {
            if let revealed = revealedSecrets[field.id] {
                Button {
                    ConcealedClipboard.copySecret(revealed)
                    store.alertBannerMessage = "Copied secret (concealed & clears in 30s)."
                } label: {
                    Label("Copy Value", systemImage: "doc.on.doc")
                }
            }
        } else if !formattedValue.isEmpty {
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(formattedValue, forType: .string)
                store.alertBannerMessage = "Copied \(field.name)."
            } label: {
                Label("Copy Value", systemImage: "doc.on.doc")
            }

            Button {
                let pair = "\(field.name): \(formattedValue)"
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(pair, forType: .string)
                store.alertBannerMessage = "Copied \(field.name) & value."
            } label: {
                Label("Copy Field Name & Value", systemImage: "list.clipboard")
            }
        }

        if field.kind == .url {
            let raw = (doc.values[field.id]?.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !raw.isEmpty, let url = URL(string: raw.contains("://") ? raw : "https://\(raw)") {
                Button {
                    NSWorkspace.shared.open(url)
                } label: {
                    Label("Open URL", systemImage: "safari")
                }
            }
        }

        if field.kind == .documentReference || field.kind == .documents || field.kind == .inverseRelationship {
            let linked = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: store.formulaContext)
            if linked.count == 1, let target = linked.first {
                let tFields = store.fieldsByCollection[target.collectionID] ?? []
                Button {
                    store.navigateToDocument(id: target.id)
                } label: {
                    Label("Jump to \(target.primaryTitle(fields: tFields))", systemImage: "arrow.right.circle")
                }
            } else if linked.count > 1 {
                Menu("Jump to Linked Document") {
                    ForEach(linked) { target in
                        let tFields = store.fieldsByCollection[target.collectionID] ?? []
                        Button(target.primaryTitle(fields: tFields)) {
                            store.navigateToDocument(id: target.id)
                        }
                    }
                }
            }
        }

        Divider()

        Button {
            store.beginEditDocumentSheet(for: doc.id)
        } label: {
            Label("Edit Document…", systemImage: "square.and.pencil")
        }
    }

    @ViewBuilder
    private func imageFieldContextMenuItems(
        field: FieldDefinition,
        doc: DocumentRecord,
        collection: CollectionSchema
    ) -> some View {
        let rawVal = doc.values[field.id] ?? .empty
        let mediaRef: MediaReference? = {
            if case .media(let ref) = rawVal { return ref }
            return nil
        }()

        if let mediaRef {
            Button {
                if let img = CurioDocumentShareHelper.loadNSImage(for: mediaRef, vault: store.mediaVault) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.writeObjects([img])
                    store.alertBannerMessage = "Copied image to clipboard."
                }
            } label: {
                Label("Copy Image", systemImage: "doc.on.doc")
            }
        }

        if store.isCollectionUnlocked(collection) {
            Button {
                pasteImageFromClipboard(into: doc.id, fieldID: field.id)
            } label: {
                Label("Paste Image", systemImage: "doc.on.clipboard")
            }

            Button {
                activeImageDropOrPasteFieldID = field.id
                showDetailImageImporter = true
            } label: {
                Label("Choose Image File…", systemImage: "photo.badge.plus")
            }
        }

        if let mediaRef {
            Button {
                if let img = CurioDocumentShareHelper.loadNSImage(for: mediaRef, vault: store.mediaVault) {
                    CurioSharingPresenter.present(items: [img])
                }
            } label: {
                Label("Share…", systemImage: "square.and.arrow.up")
            }
        }

        if field.configuration.allowWebImageSearch && store.isCollectionUnlocked(collection) {
            Menu {
                ForEach(WebImageSearchScope.allCases) { scope in
                    Button {
                        triggerWebImageDiscovery(for: field, on: doc, scope: scope)
                    } label: {
                        Label(scope.displayName, systemImage: scope.symbolName)
                    }
                }
            } label: {
                Label("Search Web Images…", systemImage: "sparkle.magnifyingglass")
            }
        }

        if let mediaRef {
            Divider()

            Button {
                quickLookItem = QuickLookMediaItem(title: field.name, mediaRef: mediaRef)
            } label: {
                Label("Quick Look / View Full Image", systemImage: "eye")
            }

            Button {
                saveMediaReferenceToDisk(mediaRef)
            } label: {
                Label("Save Image…", systemImage: "square.and.arrow.down")
            }

            Divider()

            Button(role: .destructive) {
                store.updateDocumentValue(docID: doc.id, fieldID: field.id, value: .empty)
            } label: {
                Label("Remove Image", systemImage: "trash")
            }
        }
    }

    private func triggerWebImageDiscovery(
        for field: FieldDefinition,
        on doc: DocumentRecord,
        scope: WebImageSearchScope? = nil
    ) {
        let colFields = store.fieldsByCollection[doc.collectionID] ?? []
        let rawTitle = doc.primaryTitle(fields: colFields)
        let seedQuery: String = {
            if rawTitle.hasPrefix("Untitled (") || rawTitle == "New Document" {
                return ""
            }
            return rawTitle
        }()
        store.webImageSearchRequest = WebImageFieldSearchRequest(
            docID: doc.id,
            fieldID: field.id,
            initialQuery: seedQuery,
            initialScope: scope
        )
    }

    private func pasteImageFromClipboard(into docID: UUID, fieldID: UUID) {
        let pb = NSPasteboard.general
        if let pngData = pb.data(forType: .png) {
            store.attachImageData(pngData, filename: "pasted-image.png", to: docID, fieldID: fieldID)
            store.alertBannerMessage = "Pasted image from clipboard."
            return
        }
        if let tiffData = pb.data(forType: .tiff),
           let rep = NSBitmapImageRep(data: tiffData),
           let pngData = rep.representation(using: .png, properties: [:]) {
            store.attachImageData(pngData, filename: "pasted-image.png", to: docID, fieldID: fieldID)
            store.alertBannerMessage = "Pasted image from clipboard."
            return
        }
        if let imgs = pb.readObjects(forClasses: [NSImage.self], options: nil) as? [NSImage],
           let first = imgs.first,
           let tiff = first.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff),
           let pngData = rep.representation(using: .png, properties: [:]) {
            store.attachImageData(pngData, filename: "pasted-image.png", to: docID, fieldID: fieldID)
            store.alertBannerMessage = "Pasted image from clipboard."
            return
        }
        store.alertBannerMessage = "Clipboard does not contain an image."
    }

    private func saveMediaReferenceToDisk(_ mediaRef: MediaReference) {
        guard let nsImage = CurioDocumentShareHelper.loadNSImage(for: mediaRef, vault: store.mediaVault) else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = mediaRef.originalFilename.isEmpty ? "Image.png" : mediaRef.originalFilename
        panel.allowedContentTypes = [.png, .jpeg]
        if panel.runModal() == .OK, let dest = panel.url,
           let tiff = nsImage.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff),
           let pngData = rep.representation(using: .png, properties: [:]) {
            try? pngData.write(to: dest, options: .atomic)
            store.alertBannerMessage = "Saved image to \(dest.lastPathComponent)."
        }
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
        case .group:
            let itemKind = field.configuration.groupItemKind ?? .text
            let modeDesc = field.configuration.groupRepeatMode == .fixedCount
                ? "Fixed \(field.configuration.groupFixedCount)-item group of \(itemKind.displayName) values."
                : "Dynamic repeating group of \(itemKind.displayName) values."
            return (
                title: "\(field.name) · Group",
                message: modeDesc,
                example: "COUNT_ITEMS({\(field.name)})  •  ITEM_AT({\(field.name)}, 1)"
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
            VStack(alignment: .leading, spacing: 8) {
                if case .media(let mediaRef) = rawVal {
                    VaultFittedImagePreview(
                        mediaRef: mediaRef,
                        vault: store.mediaVault,
                        preferOriginal: true,
                        maxWidth: 96,
                        maxHeight: 88,
                        cornerRadius: 9
                    )
                        .padding(.top, 2)
                        .help("Double-click to view full size")
                        .onTapGesture(count: 2) {
                            quickLookItem = QuickLookMediaItem(title: field.name, mediaRef: mediaRef)
                        }
                } else {
                    HStack(spacing: 10) {
                        Text("—")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.tertiary)

                        if field.configuration.allowWebImageSearch {
                            Button {
                                triggerWebImageDiscovery(for: field, on: doc)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "sparkle.magnifyingglass")
                                        .font(.system(size: 11, weight: .semibold))
                                    Text("Find Image…")
                                        .font(.system(size: 12, weight: .medium))
                                }
                            }
                            .curioPillButton(compact: true)
                        }
                    }
                }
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
                                    .truncationMode(.tail)
                                    .layoutPriority(0)
                                if let targetCol, targetCol.id != collection.id {
                                    Text(targetCol.name)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background(Color.primary.opacity(0.055), in: Capsule())
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(Color.accentColor.opacity(0.75))
                                    .fixedSize()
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

        case .group:
            groupFieldValueBody(field: field, doc: doc, collection: collection)

        case .codeBlock:
            let rawCode = doc.values[field.id]?.stringValue ?? ""
            if rawCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("—")
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(.tertiary)
            } else {
                CurioCodeBlockCardView(
                    rawValue: rawCode,
                    configuredLanguage: field.configuration.codeLanguage,
                    showLineNumbers: field.configuration.showCodeLineNumbers
                )
                .padding(.top, 2)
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

    @ViewBuilder
    private func groupFieldValueBody(
        field: FieldDefinition,
        doc: DocumentRecord,
        collection: CollectionSchema
    ) -> some View {
        let rawItems = field.normalizedGroupItems(from: doc.values[field.id])
        let itemField = field.syntheticGroupItemField()
        let indexedVisible: [(slotIndex: Int, displayNumber: Int, value: FieldValue)] = {
            if field.configuration.groupRepeatMode == .fixedCount {
                guard rawItems.contains(where: { !$0.isEmpty }) else { return [] }
                return rawItems.enumerated().map { ($0.offset, $0.offset + 1, $0.element) }
            } else {
                var out: [(Int, Int, FieldValue)] = []
                var num = 1
                for (offset, val) in rawItems.enumerated() where !val.isEmpty {
                    out.append((offset, num, val))
                    num += 1
                }
                return out
            }
        }()

        if indexedVisible.isEmpty {
            Text("—")
                .font(.system(size: 14.5, weight: .medium))
                .foregroundStyle(.tertiary)
        } else {
            VStack(alignment: .leading, spacing: 7) {
                ForEach(indexedVisible, id: \.slotIndex) { entry in
                    HStack(alignment: .center, spacing: 8) {
                        Text("#\(entry.displayNumber)")
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.primary.opacity(0.055), in: Capsule())

                        groupSingleItemReadView(
                            field: field,
                            itemField: itemField,
                            slotIndex: entry.slotIndex,
                            value: entry.value,
                            doc: doc,
                            collection: collection
                        )
                    }
                }
            }
            .padding(.top, 2)
        }
    }

    @ViewBuilder
    private func groupSingleItemReadView(
        field: FieldDefinition,
        itemField: FieldDefinition,
        slotIndex: Int,
        value: FieldValue,
        doc: DocumentRecord,
        collection: CollectionSchema
    ) -> some View {
        if value.isEmpty {
            Text("—")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.tertiary)
        } else {
            switch itemField.kind {
            case .image:
                if case .media(let mediaRef) = value {
                    VaultFittedImagePreview(
                        mediaRef: mediaRef,
                        vault: store.mediaVault,
                        preferOriginal: true,
                        maxWidth: 60,
                        maxHeight: 48,
                        cornerRadius: 7
                    )
                        .onTapGesture(count: 2) {
                            quickLookItem = QuickLookMediaItem(title: "\(field.name) #\(slotIndex + 1)", mediaRef: mediaRef)
                        }
                } else {
                    Text("—").font(.system(size: 13.5)).foregroundStyle(.tertiary)
                }

            case .url:
                let s = value.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                if let url = URL(string: s.contains("://") ? s : "https://\(s)"), !s.isEmpty {
                    Link(destination: url) {
                        HStack(spacing: 4) {
                            Text(s)
                                .font(.system(size: 13.5, weight: .semibold))
                                .lineLimit(1)
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 10.5, weight: .bold))
                        }
                        .foregroundStyle(Color.accentColor)
                    }
                } else {
                    Text(s).font(.system(size: 13.5, weight: .semibold))
                }

            case .email:
                let s = value.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                if let url = URL(string: "mailto:\(s)"), !s.isEmpty {
                    Link(s, destination: url)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                } else {
                    Text(s).font(.system(size: 13.5, weight: .semibold))
                }

            case .phone:
                let s = value.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                let digits = s.replacingOccurrences(of: "[^0-9+]", with: "", options: .regularExpression)
                if let url = URL(string: "tel:\(digits)"), !digits.isEmpty {
                    Link(s, destination: url)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                } else {
                    Text(s).font(.system(size: 13.5, weight: .semibold))
                }

            case .documentReference:
                if case .documentRef(let targetID) = value,
                   let targetDoc = store.documentsByID[targetID] {
                    let targetFields = store.fieldsByCollection[targetDoc.collectionID] ?? []
                    let targetCol = store.collections.first(where: { $0.id == targetDoc.collectionID })
                    Button {
                        CurioFocusHelper.resignActiveTextInput()
                        store.navigateToDocument(id: targetDoc.id)
                    } label: {
                        HStack(spacing: 5) {
                            Text(targetDoc.primaryTitle(fields: targetFields))
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                                .lineLimit(1)
                            if let targetCol, targetCol.id != collection.id {
                                Text(targetCol.name)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(Color.primary.opacity(0.055), in: Capsule())
                            }
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color.accentColor.opacity(0.75))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                } else {
                    Text("—").font(.system(size: 13.5)).foregroundStyle(.tertiary)
                }

            case .secret:
                if case .secret(let env) = value {
                    let secretKey = "\(field.id.uuidString):\(slotIndex)"
                    HStack(spacing: 8) {
                        if let clear = revealedGroupItemSecrets[secretKey] {
                            Text(clear)
                                .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                                .textSelection(.enabled)
                        } else {
                            Text("••••••••••••")
                                .font(.system(size: 13.5, weight: .semibold))
                        }
                        Spacer()
                        Button(revealedGroupItemSecrets[secretKey] == nil ? "Reveal" : "Hide") {
                            toggleRevealGroupSecret(key: secretKey, field: field, doc: doc, envelope: env)
                        }
                        .curioPillButton(compact: true)

                        if let clear = revealedGroupItemSecrets[secretKey] {
                            Button("Copy") {
                                ConcealedClipboard.copySecret(clear)
                                store.alertBannerMessage = "Copied password (concealed & clears in 30s)."
                            }
                            .curioPillButton(compact: true)
                        }
                    }
                } else {
                    Text("—").font(.system(size: 13.5)).foregroundStyle(.tertiary)
                }

            case .select:
                let selected = value.stringValue
                let optColor = store.resolvedOptions(for: field).first(where: { $0.name == selected })?.colorHex
                HStack(spacing: 6) {
                    if let optColor {
                        Circle()
                            .fill(Color(hex: optColor))
                            .frame(width: 7.5, height: 7.5)
                    }
                    Text(selected)
                        .font(.system(size: 13.5, weight: .semibold))
                }

            case .multiSelect:
                let tags: [String] = {
                    if case .multiSelect(let arr) = value { return arr }
                    return []
                }()
                let opts = store.resolvedOptions(for: field)
                CurioWrappingFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    ForEach(tags, id: \.self) { tag in
                        let hex = opts.first(where: { $0.name == tag })?.colorHex ?? "#007AFF"
                        Text(tag)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Color(hex: hex))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(Color(hex: hex).opacity(0.12), in: Capsule())
                    }
                }

            case .rating:
                let stars = max(0, min(5, Int((value.numericValue ?? 0).rounded())))
                HStack(spacing: 3) {
                    ForEach(1...5, id: \.self) { i in
                        Image(systemName: i <= stars ? "star.fill" : "star")
                            .font(.system(size: 12.5))
                            .foregroundStyle(i <= stars ? Color.orange : Color.secondary.opacity(0.35))
                    }
                }

            case .checkbox:
                let checked: Bool = {
                    if case .boolean(let b) = value { return b }
                    return false
                }()
                HStack(spacing: 5) {
                    Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(checked ? Color.accentColor : Color.secondary)
                    Text(checked ? "Yes" : "No")
                        .font(.system(size: 13.5, weight: .semibold))
                }

            case .color:
                let hex = value.stringValue
                HStack(spacing: 7) {
                    Circle()
                        .fill(Color(hex: hex))
                        .frame(width: 14, height: 14)
                        .overlay(Circle().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75))
                    Text(hex.uppercased())
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                }

            case .codeBlock:
                let rawCode = value.stringValue
                if rawCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("—")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(.tertiary)
                } else {
                    CurioCodeBlockCardView(
                        rawValue: rawCode,
                        configuredLanguage: field.configuration.codeLanguage,
                        showLineNumbers: field.configuration.showCodeLineNumbers
                    )
                }

            default:
                let formatted = value.formatted(for: itemField)
                Text(formatted.isEmpty ? "—" : formatted)
                    .font(.system(size: 13.5, weight: itemField.kind == .multilineText ? .regular : .semibold))
                    .foregroundStyle(formatted.isEmpty ? .tertiary : .primary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func toggleRevealGroupSecret(
        key: String,
        field: FieldDefinition,
        doc: DocumentRecord,
        envelope: EncryptedSecretEnvelope
    ) {
        if revealedGroupItemSecrets[key] != nil {
            revealedGroupItemSecrets.removeValue(forKey: key)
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
                revealedGroupItemSecrets[key] = plaintext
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

// MARK: - Craft-Style Syntax-Highlighted Code Block Card (macOS)

public struct CurioCodeBlockCardView: View {
    public let rawValue: String
    public let configuredLanguage: String?
    public let showLineNumbers: Bool

    @Environment(\.colorScheme) private var colorScheme
    @State private var didCopy: Bool = false

    public init(rawValue: String, configuredLanguage: String? = nil, showLineNumbers: Bool = true) {
        self.rawValue = rawValue
        self.configuredLanguage = configuredLanguage
        self.showLineNumbers = showLineNumbers
    }

    public var body: some View {
        let parsed = CodeBlockParsedContent.parse(raw: rawValue, configuredLanguage: configuredLanguage)
        let lines = parsed.lines
        let lang = parsed.resolvedLanguage
        let langColor = Color(hex: lang.accentHex)
        let cardSurface = colorScheme == .dark
            ? Color(red: 0.11, green: 0.12, blue: 0.145)
            : Color(red: 0.962, green: 0.967, blue: 0.978)
        let headerSurface = colorScheme == .dark
            ? Color.white.opacity(0.035)
            : Color.black.opacity(0.028)

        VStack(alignment: .leading, spacing: 0) {
            // Craft-style Top Chrome Bar (Language Pill + Line Count + Copy Button)
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "curlybraces")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(langColor)
                    Text(lang.badgeLabel)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.primary.opacity(0.88))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(langColor.opacity(colorScheme == .dark ? 0.18 : 0.11), in: Capsule())

                Text("\(lines.count) \(lines.count == 1 ? "line" : "lines")")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                Spacer(minLength: 8)

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(parsed.code, forType: .string)
                    didCopy = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                        didCopy = false
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: didCopy ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(didCopy ? "Copied" : "Copy")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(didCopy ? Color(hex: "#10B981") : .secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Color.primary.opacity(0.055), in: Capsule())
                }
                .buttonStyle(.plain)
                .help("Copy code block")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(headerSurface)

            Divider().opacity(0.55)

            // Monospaced Line Gutter + Non-Wrapping Highlighted Code Surface
            HStack(alignment: .top, spacing: 0) {
                if showLineNumbers {
                    VStack(alignment: .trailing, spacing: 3) {
                        ForEach(Array(lines.indices), id: \.self) { idx in
                            Text("\(idx + 1)")
                                .font(.system(size: 12, weight: .regular, design: .monospaced))
                                .foregroundStyle(.tertiary)
                                .frame(height: 17, alignment: .trailing)
                        }
                    }
                    .padding(.leading, 11)
                    .padding(.trailing, 9)
                    .padding(.vertical, 10)
                    .background(Color.primary.opacity(colorScheme == .dark ? 0.025 : 0.018))

                    Rectangle()
                        .fill(Color.primary.opacity(0.06))
                        .frame(width: 1)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                            Text(highlightedAttributedLine(line, language: lang))
                                .font(.system(size: 12.5, weight: .regular, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(height: 17, alignment: .leading)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .background(cardSurface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.085), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    private func highlightedAttributedLine(_ line: String, language: CodeBlockLanguage) -> AttributedString {
        guard !line.isEmpty else { return AttributedString(" ") }
        let spans = CodeBlockSyntaxTokenizer.tokenizeLine(line, language: language)
        var result = AttributedString()
        for span in spans {
            var part = AttributedString(span.text)
            switch span.kind {
            case .plain:
                part.foregroundColor = colorScheme == .dark
                    ? Color(red: 0.90, green: 0.92, blue: 0.96)
                    : Color(red: 0.13, green: 0.16, blue: 0.22)
            case .keyword:
                part.foregroundColor = colorScheme == .dark
                    ? Color(red: 0.96, green: 0.45, blue: 0.71)
                    : Color(red: 0.69, green: 0.14, blue: 0.52)
            case .string:
                part.foregroundColor = colorScheme == .dark
                    ? Color(red: 0.43, green: 0.88, blue: 0.62)
                    : Color(red: 0.07, green: 0.48, blue: 0.31)
            case .comment:
                part.foregroundColor = colorScheme == .dark
                    ? Color(red: 0.52, green: 0.57, blue: 0.65)
                    : Color(red: 0.42, green: 0.47, blue: 0.55)
            case .number:
                part.foregroundColor = colorScheme == .dark
                    ? Color(red: 0.45, green: 0.75, blue: 0.99)
                    : Color(red: 0.02, green: 0.39, blue: 0.78)
            case .typeOrDecorator:
                part.foregroundColor = colorScheme == .dark
                    ? Color(red: 0.55, green: 0.85, blue: 0.95)
                    : Color(red: 0.27, green: 0.22, blue: 0.76)
            }
            result.append(part)
        }
        return result
    }
}
