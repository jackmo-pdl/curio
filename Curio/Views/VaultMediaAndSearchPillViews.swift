import AppKit
import CryptoKit
import CurioCore
import ImageIO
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

    public static func loadNSImage(for mediaRef: MediaReference, vault: MediaVault, isLockedCollection: Bool? = nil) -> NSImage? {
        let decKey = CurioAppEnvironment.shared.activeStore.vaultKeyManager.unlockedSymmetricKey
        if let origData = try? vault.loadImageData(
            for: mediaRef,
            preferOriginal: true,
            isLockedDomain: isLockedCollection,
            decryptionKey: decKey
        ),
           let img = normalizedPixelSizeImage(from: origData) {
            return img
        }
        if let thumbData = try? vault.loadImageData(
            for: mediaRef,
            preferOriginal: false,
            isLockedDomain: isLockedCollection,
            decryptionKey: decKey
        ),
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
                do {
                    try data.write(to: url, options: .atomic)
                    store.showUndoDeleteBanner = false
                    store.alertBannerMessage = "Exported document JSON."
                } catch {
                    store.showUndoDeleteBanner = false
                    store.alertBannerMessage = error.localizedDescription
                }
            }
        } else {
            panel.nameFieldStringValue = "\(safeTitle.isEmpty ? doc.shortID : safeTitle).md"
            panel.allowedContentTypes = [.plainText]
            if panel.runModal() == .OK, let url = panel.url {
                let text = store.formattedDocumentSummaryText(for: doc)
                do {
                    try Data(text.utf8).write(to: url, options: .atomic)
                    store.showUndoDeleteBanner = false
                    store.alertBannerMessage = "Exported document summary."
                } catch {
                    store.showUndoDeleteBanner = false
                    store.alertBannerMessage = error.localizedDescription
                }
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
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    @State private var internalFocused: Bool = false
    @State private var isCompactSearchHovered: Bool = false
    @State private var isScopeHovered: Bool = false
    @State private var isScopeMenuOpen: Bool = false
    @State private var scopePressBounce: Bool = false
    @State private var isClearHovered: Bool = false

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

    private func setFocused(_ val: Bool, animated: Bool = true) {
        if animated {
            CurioMotion.performLiquidToolbar(reduceMotion: reduceMotion) {
                internalFocused = val
                externalFocusBinding?.wrappedValue = val
            }
        } else {
            var tx = Transaction()
            tx.disablesAnimations = true
            withTransaction(tx) {
                internalFocused = val
                externalFocusBinding?.wrappedValue = val
            }
        }
    }

    private var hasActiveQueryOrToken: Bool {
        !store.searchQuery.isEmpty || store.activeQuickSearchToken != nil
    }

    /// Continuous, step-free width curve (`C¹` smooth blend from `36pt` circle up to `288pt` capsule)
    /// so `[Edit]`, `[Share]`, `[⋯]`, and `[Search]` never jump across discrete breakpoints during live resizing.
    public static func continuousWidthSpec(
        for containerWidth: CGFloat?,
        liveCeilingWidth: CGFloat? = nil,
        isFocused: Bool = false
    ) -> (min: CGFloat, ideal: CGFloat, max: CGFloat) {
        guard let rawW = containerWidth else {
            return (156, 228, 268)
        }
        let baseTarget: CGFloat
        if rawW <= 380.0 {
            baseTarget = CurioTopBarMetrics.controlHeight
        } else if rawW < 500.0 {
            let u = (rawW - 380.0) / 120.0
            let smoothU = u * u * (3.0 - 2.0 * u)
            let blendU = 0.88 * u + 0.12 * smoothU
            baseTarget = CurioTopBarMetrics.controlHeight + (140.0 - CurioTopBarMetrics.controlHeight) * blendU
        } else {
            let v = max(0.0, min(1.0, (rawW - 500.0) / (800.0 - 500.0)))
            let smoothV = v * v * (3.0 - 2.0 * v)
            let blendV = 0.76 * v + 0.24 * smoothV
            baseTarget = 140.0 + (288.0 - 140.0) * blendV
        }

        let ceilingW = liveCeilingWidth ?? rawW
        let targetWidth: CGFloat
        if isFocused {
            let focusTarget = max(baseTarget, min(236.0, max(148.0, ceilingW * 0.44)))
            targetWidth = focusTarget
        } else {
            targetWidth = baseTarget
        }
        let minFloor: CGFloat = (isFocused || targetWidth > 96.0) ? min(targetWidth, 96.0) : targetWidth
        return (min: minFloor, ideal: targetWidth, max: targetWidth)
    }

    private var widthSpec: (min: CGFloat, ideal: CGFloat, max: CGFloat) {
        Self.continuousWidthSpec(
            for: availableContainerWidth ?? smoothedContainerWidth,
            liveCeilingWidth: availableContainerWidth,
            isFocused: isFocused || hasActiveQueryOrToken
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

    public var body: some View {
        let spec = widthSpec
        let isCompactIconMorph = !isFocused && !hasActiveQueryOrToken && spec.ideal <= 54.0

        Group {
            if isCompactIconMorph {
                Button {
                    setFocused(true)
                    DispatchQueue.main.async {
                        store.focusCollectionSearchTrigger += 1
                    }
                } label: {
                    ZStack {
                        Capsule(style: .continuous)
                            .fill(Color.primary.opacity(isCompactSearchHovered ? (colorScheme == .dark ? 0.105 : 0.062) : 0))
                            .padding(2.5)
                        Image(systemName: "magnifyingglass")
                            .font(CurioTypography.toolbarIcon)
                            .imageScale(CurioTopBarMetrics.iconImageScale)
                            .foregroundStyle(Color.primary)
                            .scaleEffect(!reduceMotion && isCompactSearchHovered ? 1.04 : 1.0)
                    }
                    .frame(width: spec.ideal, height: CurioTopBarMetrics.controlHeight)
                    .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
                .frame(width: spec.ideal, height: CurioTopBarMetrics.controlHeight)
                .curioLiquidGlassCapsule(interactive: true)
                .animation(CurioMotion.hoverAnimation, value: isCompactSearchHovered)
                .onHover { hovering in
                    isCompactSearchHovered = hovering
                }
                .help("Search (⌘F)")
                .accessibilityLabel("Search Workspace")
            } else {
                expandedSearchCapsule(spec: spec)
            }
        }
        .curioGlassMorphID(glassMorphID, in: glassNamespace, transition: .matchedGeometry)
        .onChange(of: store.focusCollectionSearchTrigger) { _, _ in
            setFocused(true, animated: false)
        }
    }

    private func expandedSearchCapsule(spec: (min: CGFloat, ideal: CGFloat, max: CGFloat)) -> some View {
        let fieldAlpha: Double = (isFocused || hasActiveQueryOrToken)
            ? 1.0
            : Double(max(0.0, min(1.0, (spec.ideal - 54.0) / 42.0)))
        let hPad: CGFloat = min(12.0, max(8.0, 8.0 + (spec.ideal - 54.0) * 0.12))

        return HStack(spacing: 6) {
            // `🔍▾` Scope & Quick Filter Menu (All Collections vs Current Collection + Suggested Tokens)
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        isScopeMenuOpen
                            ? Color.accentColor.opacity(colorScheme == .dark ? 0.20 : 0.12)
                            : (isScopeHovered ? Color.primary.opacity(colorScheme == .dark ? 0.095 : 0.055) : Color.clear)
                    )
                    .frame(width: 28, height: 24)
                    .allowsHitTesting(false)

                HStack(spacing: 2) {
                    Image(systemName: "magnifyingglass")
                        .font(CurioTypography.toolbarIcon)
                    Image(systemName: "chevron.down")
                        .font(CurioTypography.badge)
                        .imageScale(.small)
                }
                .foregroundStyle(
                    store.activeQuickSearchToken != nil || isScopeMenuOpen
                        ? Color.accentColor
                        : (isScopeHovered ? Color.primary : Color.secondary)
                )
                .allowsHitTesting(false)

                Menu {
                    Section("Search Scope") {
                        Picker("Search Scope", selection: $store.searchScope) {
                            Text("All Collections & Notes").tag(WorkspaceSearchScope.allCollections)
                            if let col = store.activeCollection, !store.showingFavoritesOnly {
                                let scopeNoun = col.containerKind == .notebook
                                    ? "Current Notebook"
                                    : (col.containerKind == .quickNotesInbox ? "Current Notes" : "Current Collection")
                                Text("\(scopeNoun) (\(col.name))").tag(WorkspaceSearchScope.currentCollection)
                            } else {
                                Text("Current Selection").tag(WorkspaceSearchScope.currentCollection)
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }

                    Section("Quick Filters") {
                        Picker(
                            "Quick Filter",
                            selection: Binding<WorkspaceQuickSearchToken?>(
                                get: { store.activeQuickSearchToken },
                                set: { token in
                                    CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                                        store.activeQuickSearchToken = token
                                    }
                                }
                            )
                        ) {
                            Text("All Items").tag(WorkspaceQuickSearchToken?.none)
                            Divider()
                            ForEach(WorkspaceQuickSearchToken.allCases) { token in
                                Label(token.rawValue, systemImage: token.symbolName)
                                    .tag(WorkspaceQuickSearchToken?.some(token))
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }
                } label: {
                    Image(nsImage: CurioHitTargetImage.transparent(width: 28, height: 28))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 28, height: 28)
                .accessibilityLabel("Search Scope")
            }
            .frame(width: 28, height: 28)
            .scaleEffect(!reduceMotion && scopePressBounce ? 0.92 : 1.0)
            .background(CurioMenuTrackingProbe(isMenuOpen: $isScopeMenuOpen, pressBounceActive: $scopePressBounce))
            .animation(CurioMotion.hoverAnimation, value: isScopeHovered)
            .animation(CurioMotion.pressSpring, value: isScopeMenuOpen)
            .onHover { hovering in
                isScopeHovered = hovering
            }
            .help("Search Scope: \(store.searchScope.rawValue)")

            if let activeToken = store.activeQuickSearchToken {
                Button {
                    CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                        store.activeQuickSearchToken = nil
                    }
                } label: {
                    Image(systemName: activeToken.symbolName)
                        .font(CurioTypography.badge)
                        .foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(Color.accentColor, in: Circle())
                }
                .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
                .transition(.scale(scale: 0.85).combined(with: .opacity))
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
            .opacity(fieldAlpha)
            .curioSynchronizeRetinaMaskScale(
                isActive: true,
                token: Int((spec.ideal * 2).rounded()),
                displayScale: displayScale
            )
            .mask(alignment: .leading) {
                LinearGradient(
                    stops: [
                        .init(color: .black, location: 0.0),
                        .init(color: .black, location: 0.76),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }
            .accessibilityLabel("Search Workspace")

            if hasActiveQueryOrToken {
                Button {
                    CurioMotion.performStateChange(reduceMotion: reduceMotion) {
                        store.searchQuery = ""
                        store.activeQuickSearchToken = nil
                    }
                    CurioFocusHelper.resignActiveTextInput()
                    setFocused(false)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(CurioTypography.fieldValue)
                        .foregroundStyle(isClearHovered ? .primary : .secondary)
                }
                .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
                .transition(.scale(scale: 0.85).combined(with: .opacity))
                .animation(CurioMotion.hoverAnimation, value: isClearHovered)
                .onHover { hovering in
                    isClearHovered = hovering
                }
                .accessibilityLabel("Clear Search")
            }
        }
        .padding(.horizontal, hPad)
        .frame(minWidth: spec.min, idealWidth: spec.ideal, maxWidth: spec.max)
        .frame(height: CurioTopBarMetrics.controlHeight)
        .clipped()
        .layoutPriority(1)
        .curioLiquidGlassCapsule(interactive: true)
        .overlay {
            Capsule()
                .strokeBorder(Color.accentColor.opacity(isFocused ? 0.72 : 0), lineWidth: 1.75)
                .allowsHitTesting(false)
                .animation(CurioMotion.hoverAnimation, value: isFocused)
        }
    }
}

// MARK: - MediaVault In-Memory Decoded Image Cache & Thumbnail Loader

@MainActor
public enum CurioImageMemoryCache {
    public final class CGImageEntry: NSObject {
        public let image: CGImage
        public init(_ image: CGImage) { self.image = image }
    }

    public static let shared: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 256
        cache.totalCostLimit = 96 * 1024 * 1024 // 96 MB decoded bitmap cap
        return cache
    }()

    public static let cgImages: NSCache<NSString, CGImageEntry> = {
        let cache = NSCache<NSString, CGImageEntry>()
        cache.countLimit = 256
        cache.totalCostLimit = 48 * 1024 * 1024 // 48 MB decoded CGImage cap
        return cache
    }()

    public static func byteCost(for cgImage: CGImage) -> Int {
        max(1024, cgImage.bytesPerRow * cgImage.height)
    }

    public static func byteCost(for nsImage: NSImage) -> Int {
        if let cg = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            return byteCost(for: cg)
        }
        let w = max(1, Int(nsImage.size.width.rounded()))
        let h = max(1, Int(nsImage.size.height.rounded()))
        return max(1024, w * h * 4)
    }

    public static func store(nsImage: NSImage, forKey key: NSString) {
        shared.setObject(nsImage, forKey: key, cost: byteCost(for: nsImage))
    }

    public static func store(cgImage: CGImage, forKey key: NSString) {
        cgImages.setObject(CGImageEntry(cgImage), forKey: key, cost: byteCost(for: cgImage))
    }

    public static func store(nsImage: NSImage, cgImage: CGImage, forKey key: NSString) {
        let cost = byteCost(for: cgImage)
        shared.setObject(nsImage, forKey: key, cost: cost)
        cgImages.setObject(CGImageEntry(cgImage), forKey: key, cost: cost)
    }

    public static func evictAll() {
        shared.removeAllObjects()
        cgImages.removeAllObjects()
        BarcodeEngine.clearRenderCache()
    }
}

public struct VaultThumbnailImage: View {
    private struct SendableDecodedMedia: @unchecked Sendable {
        let cgImage: CGImage
        let standardContrast: GalleryOverlayContrastSpec?
        let increasedContrast: GalleryOverlayContrastSpec?
    }

    public let mediaRef: MediaReference
    public let vault: MediaVault
    public var preferOriginal: Bool = false
    public var contentMode: ContentMode = .fill

    @State private var asyncLoadedImage: NSImage?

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

    private var cacheKeyString: String {
        "\(mediaRef.sha256)-\(preferOriginal ? "orig" : "thumb")"
    }

    public var body: some View {
        let cached = CurioImageMemoryCache.shared.object(forKey: cacheKeyString as NSString) ?? asyncLoadedImage
        Group {
            if let nsImage = cached {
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
        .task(id: cacheKeyString) {
            if CurioImageMemoryCache.shared.object(forKey: cacheKeyString as NSString) != nil {
                return
            }
            asyncLoadedImage = nil
            let decKey = CurioAppEnvironment.shared.activeStore.vaultKeyManager.unlockedSymmetricKey
            let ref = mediaRef
            let activeVault = vault
            let wantOrig = preferOriginal
            let maxPixel = wantOrig ? 2_048 : 512

            let decoded: SendableDecodedMedia? = await Task.detached(priority: .userInitiated) { () -> SendableDecodedMedia? in
                guard let data = Self.loadRawDataOffMain(
                    mediaRef: ref,
                    vault: activeVault,
                    preferOriginal: wantOrig,
                    decryptionKey: decKey
                ),
                let cg = Self.decodeDownsampledCGImage(from: data, maxPixelSize: maxPixel) else {
                    return nil
                }
                let stdSpec = GalleryCardContrastAnalyzer.analyze(
                    cgImage: cg,
                    bottomFraction: 0.44,
                    increasedContrast: false
                )
                let hiSpec = GalleryCardContrastAnalyzer.analyze(
                    cgImage: cg,
                    bottomFraction: 0.44,
                    increasedContrast: true
                )
                return SendableDecodedMedia(
                    cgImage: cg,
                    standardContrast: stdSpec,
                    increasedContrast: hiSpec
                )
            }.value

            guard !Task.isCancelled, let decoded else { return }
            let nsImg = NSImage(
                cgImage: decoded.cgImage,
                size: NSSize(width: decoded.cgImage.width, height: decoded.cgImage.height)
            )
            let nsKey = cacheKeyString as NSString
            CurioImageMemoryCache.store(nsImage: nsImg, cgImage: decoded.cgImage, forKey: nsKey)
            if let stdSpec = decoded.standardContrast {
                CurioGalleryContrastCache.storePrecomputed(
                    mediaKey: ref.sha256,
                    increasedContrast: false,
                    spec: stdSpec
                )
            }
            if let hiSpec = decoded.increasedContrast {
                CurioGalleryContrastCache.storePrecomputed(
                    mediaKey: ref.sha256,
                    increasedContrast: true,
                    spec: hiSpec
                )
            }
            asyncLoadedImage = nsImg
        }
    }

    nonisolated private static func loadRawDataOffMain(
        mediaRef: MediaReference,
        vault: MediaVault,
        preferOriginal: Bool,
        decryptionKey: SymmetricKey?
    ) -> Data? {
        if preferOriginal,
           let origData = try? vault.loadImageData(for: mediaRef, preferOriginal: true, decryptionKey: decryptionKey) {
            return origData
        }
        if let thumbData = try? vault.loadImageData(for: mediaRef, preferOriginal: false, decryptionKey: decryptionKey) {
            return thumbData
        }
        return try? vault.loadImageData(for: mediaRef, preferOriginal: true, decryptionKey: decryptionKey)
    }

    nonisolated public static func decodeDownsampledCGImage(from data: Data, maxPixelSize: Int) -> CGImage? {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let src = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else {
            return nil
        }
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(64, maxPixelSize)
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, thumbOptions as CFDictionary)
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

    @MainActor
    public static func decodeAndCacheOffMain(
        mediaRef: MediaReference,
        vault: MediaVault,
        preferOriginal: Bool,
        computeOverlayContrast: Bool = false
    ) async -> (nsImage: NSImage, cgImage: CGImage)? {
        let cacheKeyString = "\(mediaRef.sha256)-\(preferOriginal ? "orig" : "thumb")"
        let nsKey = cacheKeyString as NSString
        if let cachedNS = CurioImageMemoryCache.shared.object(forKey: nsKey),
           let cachedCG = CurioImageMemoryCache.cgImages.object(forKey: nsKey)?.image {
            return (cachedNS, cachedCG)
        }

        let decKey = CurioAppEnvironment.shared.activeStore.vaultKeyManager.unlockedSymmetricKey
        let maxPixel = preferOriginal ? 2_048 : 512

        let decoded: SendableDecodedMedia? = await Task.detached(priority: .userInitiated) { () -> SendableDecodedMedia? in
            guard let data = Self.loadRawDataOffMain(
                mediaRef: mediaRef,
                vault: vault,
                preferOriginal: preferOriginal,
                decryptionKey: decKey
            ),
            let cg = Self.decodeDownsampledCGImage(from: data, maxPixelSize: maxPixel) else {
                return nil
            }
            if computeOverlayContrast {
                let stdSpec = GalleryCardContrastAnalyzer.analyze(
                    cgImage: cg,
                    bottomFraction: 0.44,
                    increasedContrast: false
                )
                let hiSpec = GalleryCardContrastAnalyzer.analyze(
                    cgImage: cg,
                    bottomFraction: 0.44,
                    increasedContrast: true
                )
                return SendableDecodedMedia(
                    cgImage: cg,
                    standardContrast: stdSpec,
                    increasedContrast: hiSpec
                )
            }
            return SendableDecodedMedia(
                cgImage: cg,
                standardContrast: nil,
                increasedContrast: nil
            )
        }.value

        guard !Task.isCancelled, let decoded else { return nil }
        let nsImg = NSImage(
            cgImage: decoded.cgImage,
            size: NSSize(width: decoded.cgImage.width, height: decoded.cgImage.height)
        )
        CurioImageMemoryCache.store(nsImage: nsImg, cgImage: decoded.cgImage, forKey: nsKey)
        if let stdSpec = decoded.standardContrast {
            CurioGalleryContrastCache.storePrecomputed(
                mediaKey: mediaRef.sha256,
                increasedContrast: false,
                spec: stdSpec
            )
        }
        if let hiSpec = decoded.increasedContrast {
            CurioGalleryContrastCache.storePrecomputed(
                mediaKey: mediaRef.sha256,
                increasedContrast: true,
                spec: hiSpec
            )
        }
        return (nsImg, decoded.cgImage)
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

        let decKey = CurioAppEnvironment.shared.activeStore.vaultKeyManager.unlockedSymmetricKey

        if preferOriginal,
           let origData = try? vault.loadImageData(for: mediaRef, preferOriginal: true, decryptionKey: decKey),
           let img = CurioDocumentShareHelper.normalizedPixelSizeImage(from: origData) {
            CurioImageMemoryCache.store(nsImage: img, forKey: key)
            return img
        }
        if let thumbData = try? vault.loadImageData(for: mediaRef, preferOriginal: false, decryptionKey: decKey),
           let img = CurioDocumentShareHelper.normalizedPixelSizeImage(from: thumbData) {
            CurioImageMemoryCache.store(nsImage: img, forKey: key)
            return img
        }
        if let origData = try? vault.loadImageData(for: mediaRef, preferOriginal: true, decryptionKey: decKey),
           let img = CurioDocumentShareHelper.normalizedPixelSizeImage(from: origData) {
            CurioImageMemoryCache.store(nsImage: img, forKey: key)
            return img
        }
        return nil
    }

    public static func cachedOrLoadedCGImage(
        mediaRef: MediaReference,
        vault: MediaVault,
        preferOriginal: Bool
    ) -> CGImage? {
        let key = "\(mediaRef.sha256)-\(preferOriginal ? "orig" : "thumb")" as NSString
        if let cachedCG = CurioImageMemoryCache.cgImages.object(forKey: key) {
            return cachedCG.image
        }
        guard let nsImage = cachedOrLoadedNSImage(
            mediaRef: mediaRef,
            vault: vault,
            preferOriginal: preferOriginal
        ),
        let cg = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        CurioImageMemoryCache.store(cgImage: cg, forKey: key)
        return cg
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
    public var placeholderSymbol: String = "photo"
    public var placeholderAccent: Color? = nil
    @Environment(\.colorScheme) private var colorScheme
    @State private var asyncLoadedImage: NSImage?
    @State private var asyncLoadedKey: String = ""

    public init(
        mediaRef: MediaReference,
        vault: MediaVault,
        preferOriginal: Bool = false,
        maxWidth: CGFloat,
        maxHeight: CGFloat,
        cornerRadius: CGFloat = 8,
        showsSubtleBorder: Bool = true,
        uniformContainer: Bool = false,
        contentPadding: CGFloat = 0,
        placeholderSymbol: String = "photo",
        placeholderAccent: Color? = nil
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
        self.placeholderSymbol = placeholderSymbol
        self.placeholderAccent = placeholderAccent
    }

    private var cacheKeyString: String {
        "\(mediaRef.sha256)-\(preferOriginal ? "orig" : "thumb")"
    }

    public var body: some View {
        let key = cacheKeyString
        let resolvedImage = CurioImageMemoryCache.shared.object(forKey: key as NSString)
            ?? (asyncLoadedKey == key ? asyncLoadedImage : nil)

        Group {
            if let nsImage = resolvedImage {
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
                        .fill(placeholderAccent.map { $0.opacity(0.14) } ?? Color.primary.opacity(0.05))
                    Image(systemName: placeholderSymbol)
                        .foregroundStyle(placeholderAccent ?? Color.secondary)
                }
                .frame(
                    width: uniformContainer ? maxWidth : min(maxWidth, 44),
                    height: uniformContainer ? maxHeight : min(maxHeight, 44)
                )
            }
        }
        .task(id: key) {
            if let cached = CurioImageMemoryCache.shared.object(forKey: key as NSString) {
                asyncLoadedImage = cached
                asyncLoadedKey = key
                return
            }
            if let decoded = await VaultThumbnailImage.decodeAndCacheOffMain(
                mediaRef: mediaRef,
                vault: vault,
                preferOriginal: preferOriginal,
                computeOverlayContrast: false
            ) {
                asyncLoadedImage = decoded.nsImage
                asyncLoadedKey = key
            }
        }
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

struct QuickLookMediaItem: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let mediaRef: MediaReference
}

struct CurioImageQuickLookSheet: View {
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
                    CurioMacToolbarIcon("xmark")
                        .frame(width: 24, height: 24)
                }
                .curioGlassButton(shape: .circle)
                .accessibilityLabel("Close Preview")

                Text(item.title)
                    .font(CurioTypography.cardTitle)
                    .lineLimit(1)

                Spacer()

                if let nsImage {
                    CurioGlassCluster(spacing: 6) {
                        Button {
                            CurioSharingPresenter.present(items: [nsImage], relativeTo: shareAnchorBox.view)
                        } label: {
                            CurioMacToolbarIcon("square.and.arrow.up")
                                .frame(width: 24, height: 24)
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
                        .font(CurioTypography.rowTitle)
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
            do {
                try pngData.write(to: dest, options: .atomic)
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }
}

// MARK: - Collection Native Sharing Helper & Grouped `[Share | ⋯]` Liquid Glass Toolbar Capsule

@MainActor
public enum CurioCollectionShareHelper {
    public static func presentShare(
        for col: CollectionSchema,
        in store: WorkspaceStore,
        relativeTo anchorView: NSView? = nil
    ) {
        if let payload = store.exportCollectionTable(
            collectionID: col.id,
            format: .markdownTable,
            useVisibleFilter: true
        ), !payload.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            CurioSharingPresenter.present(items: [payload.content], relativeTo: anchorView)
            return
        }
        let count = store.visibleDocuments.count
        let fallback = "# \(col.name)\n\n\(count) \(count == 1 ? "document" : "documents")"
        CurioSharingPresenter.present(items: [fallback], relativeTo: anchorView)
    }

    public static func presentPinnedShare(
        in store: WorkspaceStore,
        relativeTo anchorView: NSView? = nil
    ) {
        let docs = store.allPinnedDocuments
        if docs.isEmpty {
            CurioSharingPresenter.present(items: ["# Pinned Documents\n\n0 documents"], relativeTo: anchorView)
            return
        }
        let body = docs.map { store.formattedDocumentSummaryText(for: $0) }.joined(separator: "\n\n---\n\n")
        CurioSharingPresenter.present(items: [body], relativeTo: anchorView)
    }
}

/// Grouped `36pt`-tall Liquid Glass capsule pairing `[Share]` (`square.and.arrow.up`) and `[⋯]` (`ellipsis`)
/// side-by-side for both Collection and Document top toolbars, with independent hover states and tooltips.
public struct CurioToolbarShareAndEllipsisCapsule<MenuContent: View>: View {
    public var shareHelpText: String
    public var shareAccessibilityTitle: String
    public var menuHelpText: String
    public var menuAccessibilityTitle: String
    public var isShareEnabled: Bool
    public let onShare: (NSView?) -> Void
    private let menuContent: () -> MenuContent

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShareHovered: Bool = false
    @State private var isMenuHovered: Bool = false
    @State private var isMenuOpen: Bool = false
    @State private var menuPressBounce: Bool = false
    @State private var shareAnchorBox = CurioShareAnchorBox()

    public init(
        shareHelpText: String,
        shareAccessibilityTitle: String? = nil,
        menuHelpText: String,
        menuAccessibilityTitle: String? = nil,
        isShareEnabled: Bool = true,
        onShare: @escaping (NSView?) -> Void,
        @ViewBuilder menuContent: @escaping () -> MenuContent
    ) {
        self.shareHelpText = shareHelpText
        self.shareAccessibilityTitle = shareAccessibilityTitle ?? shareHelpText
        self.menuHelpText = menuHelpText
        self.menuAccessibilityTitle = menuAccessibilityTitle ?? menuHelpText
        self.isShareEnabled = isShareEnabled
        self.onShare = onShare
        self.menuContent = menuContent
    }

    public var body: some View {
        let height = CurioTopBarMetrics.controlHeight
        let slotWidth: CGFloat = 38
        let innerSpacing: CGFloat = 2
        let outerInset: CGFloat = 2
        let shareHighlight = isShareHovered && isShareEnabled
        let menuFill: Color = {
            if isMenuOpen {
                return Color.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.14)
            }
            if isMenuHovered {
                return Color.primary.opacity(colorScheme == .dark ? 0.105 : 0.062)
            }
            return Color.clear
        }()

        HStack(spacing: innerSpacing) {
            Button {
                onShare(shareAnchorBox.view)
            } label: {
                ZStack {
                    Capsule(style: .continuous)
                        .fill(Color.primary.opacity(shareHighlight ? (colorScheme == .dark ? 0.105 : 0.062) : 0))
                        .padding(2.5)
                    Image(systemName: "square.and.arrow.up")
                        .font(CurioTypography.toolbarIcon)
                        .imageScale(CurioTopBarMetrics.iconImageScale)
                        .foregroundStyle(Color.primary.opacity(isShareEnabled ? 1.0 : 0.35))
                        .scaleEffect(!reduceMotion && shareHighlight ? 1.04 : 1.0)
                }
                .frame(width: slotWidth, height: height)
                .contentShape(Rectangle())
            }
            .buttonStyle(CurioToolbarPressButtonStyle(reduceMotion: reduceMotion))
            .disabled(!isShareEnabled)
            .frame(width: slotWidth, height: height)
            .background(CurioShareAnchorView(box: shareAnchorBox))
            .animation(CurioMotion.hoverAnimation, value: isShareHovered)
            .onHover { hovering in
                isShareHovered = hovering
            }
            .help(shareHelpText)
            .accessibilityLabel(shareAccessibilityTitle)

            ZStack {
                Capsule(style: .continuous)
                    .fill(menuFill)
                    .padding(2.5)
                    .allowsHitTesting(false)

                Image(systemName: "ellipsis")
                    .font(CurioTypography.toolbarIcon)
                    .imageScale(CurioTopBarMetrics.iconImageScale)
                    .foregroundStyle(
                        isMenuOpen
                            ? Color.accentColor
                            : Color.primary
                    )
                    .scaleEffect(!reduceMotion && isMenuHovered && !isMenuOpen ? 1.05 : 1.0)
                    .allowsHitTesting(false)

                Menu {
                    menuContent()
                } label: {
                    let hitSide = min(height, max(26, slotWidth - 11))
                    Image(nsImage: CurioHitTargetImage.transparent(width: hitSide, height: hitSide))
                        .frame(width: hitSide, height: hitSide)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: slotWidth, height: height)
                .contentShape(Rectangle())
                .accessibilityLabel(menuAccessibilityTitle)
            }
            .frame(width: slotWidth, height: height)
            .scaleEffect(!reduceMotion && menuPressBounce ? 0.93 : 1.0)
            .background(
                CurioMenuTrackingProbe(
                    isMenuOpen: $isMenuOpen,
                    pressBounceActive: $menuPressBounce,
                    isHovered: $isMenuHovered
                )
            )
            .animation(CurioMotion.hoverAnimation, value: isMenuHovered)
            .animation(CurioMotion.pressSpring, value: isMenuOpen)
            .help(menuHelpText)
        }
        .padding(.horizontal, outerInset)
        .frame(width: slotWidth * 2 + innerSpacing + outerInset * 2, height: height)
        .fixedSize()
        .curioLiquidGlassCapsule(interactive: true)
    }
}

