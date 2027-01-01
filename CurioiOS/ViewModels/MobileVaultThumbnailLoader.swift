import CurioCore
import SwiftUI
import UIKit

// MARK: - Bounded iOS/iPadOS Thumbnail Memory Cache & Async Loader View

@MainActor
public enum MobileImageMemoryCache {
    private static var hasRegisteredMemoryWarningObserver = false

    public static let shared: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 256
        cache.totalCostLimit = 64 * 1024 * 1024
        return cache
    }()

    private static func ensureMemoryWarningObserver() {
        guard !hasRegisteredMemoryWarningObserver else { return }
        hasRegisteredMemoryWarningObserver = true
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in
                shared.removeAllObjects()
                BarcodeEngine.clearRenderCache()
            }
        }
    }

    public static func cacheKey(
        sha256: String,
        collectionID: UUID,
        preferOriginal: Bool,
        maxPixelDimension: CGFloat?
    ) -> NSString {
        let dimBucket = maxPixelDimension.map { "\(Int($0.rounded()))" } ?? "full"
        return "\(sha256)-\(collectionID.uuidString)-\(preferOriginal ? "orig" : "thumb")-\(dimBucket)" as NSString
    }

    public static func cachedImage(forKey key: NSString) -> UIImage? {
        ensureMemoryWarningObserver()
        return shared.object(forKey: key)
    }

    public static func storeImage(_ image: UIImage, forKey key: NSString) {
        ensureMemoryWarningObserver()
        let pixelWidth = max(1, Int((image.size.width * image.scale).rounded()))
        let pixelHeight = max(1, Int((image.size.height * image.scale).rounded()))
        let cost = max(1024, pixelWidth * pixelHeight * 4)
        shared.setObject(image, forKey: key, cost: cost)
    }

    public static func evictAll() {
        shared.removeAllObjects()
        BarcodeEngine.clearRenderCache()
    }
}

public struct MobileVaultThumbnailView<Content: View, Placeholder: View>: View {
    public let store: MobileWorkspaceStore
    public let mediaRef: MediaReference?
    public let collectionID: UUID
    public var preferOriginal: Bool
    public var maxPixelDimension: CGFloat?
    private let content: (UIImage) -> Content
    private let placeholder: () -> Placeholder

    @State private var asyncLoadedImage: UIImage?
    @State private var loadedTaskIdentity: String = ""

    public init(
        store: MobileWorkspaceStore,
        mediaRef: MediaReference?,
        collectionID: UUID,
        preferOriginal: Bool = false,
        maxPixelDimension: CGFloat? = 320,
        @ViewBuilder content: @escaping (UIImage) -> Content,
        @ViewBuilder placeholder: @escaping () -> Placeholder
    ) {
        self.store = store
        self.mediaRef = mediaRef
        self.collectionID = collectionID
        self.preferOriginal = preferOriginal
        self.maxPixelDimension = maxPixelDimension
        self.content = content
        self.placeholder = placeholder
    }

    private var taskIdentity: String {
        guard let mediaRef else { return "none" }
        let isUnlocked = store.collectionsByID[collectionID].map { store.isCollectionAccessible($0) } ?? true
        let dimTag = maxPixelDimension.map { "\(Int($0.rounded()))" } ?? "full"
        return "\(mediaRef.sha256)|\(collectionID.uuidString)|\(preferOriginal)|\(dimTag)|\(isUnlocked)"
    }

    public var body: some View {
        let currentIdentity = taskIdentity
        let immediateCached: UIImage? = {
            guard let mediaRef else { return nil }
            if let hit = store.cachedThumbnailUIImage(
                for: mediaRef,
                in: collectionID,
                preferOriginal: preferOriginal,
                maxPixelDimension: maxPixelDimension
            ) {
                return hit
            }
            if loadedTaskIdentity == currentIdentity {
                return asyncLoadedImage
            }
            return nil
        }()

        Group {
            if let img = immediateCached {
                content(img)
            } else {
                placeholder()
            }
        }
        .task(id: currentIdentity) {
            guard let mediaRef else {
                asyncLoadedImage = nil
                loadedTaskIdentity = currentIdentity
                return
            }
            if let warm = store.cachedThumbnailUIImage(
                for: mediaRef,
                in: collectionID,
                preferOriginal: preferOriginal,
                maxPixelDimension: maxPixelDimension
            ) {
                asyncLoadedImage = warm
                loadedTaskIdentity = currentIdentity
                return
            }
            let decoded = await store.loadUIImageAsync(
                for: mediaRef,
                in: collectionID,
                preferOriginal: preferOriginal,
                maxPixelDimension: maxPixelDimension
            )
            guard !Task.isCancelled else { return }
            asyncLoadedImage = decoded
            loadedTaskIdentity = currentIdentity
        }
    }
}
