import AppIntents
import CoreFoundation
import CurioCore
import Foundation
import SwiftUI
import WidgetKit
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - 1. Color, Thumbnail Loader & Interactive State Helpers for Widgets

public enum CurioWidgetColor {
    public static func color(hex: String) -> Color {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        case 3:
            (r, g, b) = (((int >> 8) & 0xF) * 17, ((int >> 4) & 0xF) * 17, (int & 0xF) * 17)
        default:
            (r, g, b) = (0, 122, 255)
        }
        return Color(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: 1.0
        )
    }

    public static let obsidianTop = Color(.sRGB, red: 0.110, green: 0.114, blue: 0.137, opacity: 1.0)
    public static let obsidianBottom = Color(.sRGB, red: 0.071, green: 0.075, blue: 0.094, opacity: 1.0)
    public static let journalIndigoTop = Color(.sRGB, red: 0.245, green: 0.220, blue: 0.388, opacity: 1.0)
    public static let journalIndigoBottom = Color(.sRGB, red: 0.110, green: 0.118, blue: 0.188, opacity: 1.0)
    public static let stocksGreen = Color(.sRGB, red: 0.188, green: 0.820, blue: 0.345, opacity: 1.0)
    public static let stocksAmber = Color(.sRGB, red: 1.000, green: 0.624, blue: 0.039, opacity: 1.0)
    public static let curioPurple = Color(.sRGB, red: 0.686, green: 0.322, blue: 0.871, opacity: 1.0)

    /// Returns a WCAG-balanced foreground accent on light or dark widget surfaces matching Curio's Bento design system.
    public static func accessibleAccent(hex: String, colorScheme: ColorScheme) -> Color {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: Double
        switch cleaned.count {
        case 6:
            r = Double((int >> 16) & 0xFF) / 255.0
            g = Double((int >> 8) & 0xFF) / 255.0
            b = Double(int & 0xFF) / 255.0
        case 3:
            r = Double(((int >> 8) & 0xF) * 17) / 255.0
            g = Double(((int >> 4) & 0xF) * 17) / 255.0
            b = Double((int & 0xF) * 17) / 255.0
        default:
            r = 0.0; g = 0.478; b = 1.0
        }
        let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
        if colorScheme == .dark && luma < 0.36 {
            let boost = min(0.45, 0.40 - luma)
            return Color(
                .sRGB,
                red: min(1.0, r + boost * (1.0 - r)),
                green: min(1.0, g + boost * (1.0 - g)),
                blue: min(1.0, b + boost * (1.0 - b)),
                opacity: 1.0
            )
        } else if colorScheme == .light && luma > 0.62 {
            let factor = max(0.56, 0.58 / max(0.01, luma))
            return Color(.sRGB, red: r * factor, green: g * factor, blue: b * factor, opacity: 1.0)
        }
        return Color(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
    }

    public static func bentoCanvasBackground(colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(.sRGB, red: 0.098, green: 0.102, blue: 0.125, opacity: 1.0)
            : Color(.sRGB, red: 0.953, green: 0.955, blue: 0.973, opacity: 1.0)
    }

    public static func bentoCardSurface(colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(.sRGB, red: 0.153, green: 0.157, blue: 0.188, opacity: 1.0)
            : Color.white
    }

    public static func outlineIcon(_ rawName: String) -> String {
        CurioCollectionIcons.outlineName(for: rawName)
    }
}

public enum CurioWidgetImageLoader {
    public static func loadThumbnail(sha256: String?) -> Image? {
        guard !CurioPrivacyPolicy.shared.effectiveIsAppLockEnabled,
              let url = CurioWidgetSnapshot.widgetThumbnailURL(forSHA256: sha256) else {
            return nil
        }
        #if canImport(UIKit)
        guard let data = try? Data(contentsOf: url),
              let uiImage = UIImage(data: data) else {
            return nil
        }
        return Image(uiImage: uiImage)
        #elseif canImport(AppKit)
        guard let data = try? Data(contentsOf: url),
              let nsImage = NSImage(data: data) else {
            return nil
        }
        return Image(nsImage: nsImage)
        #else
        return nil
        #endif
    }
}

/// Lightweight App Group `UserDefaults` backing zero-launch interactive WidgetKit buttons (`⇄`, `▶`, `↻`).
public enum CurioWidgetInteractiveState {
    private static var defaults: UserDefaults {
        UserDefaults(suiteName: CurioWidgetSnapshot.platformAppGroupIdentifier) ?? .standard
    }

    public static func chartModeIndex(for scopeKey: String) -> Int {
        max(0, defaults.integer(forKey: "curio.widget.chartMode.\(scopeKey)")) % 3
    }

    @discardableResult
    public static func cycleChartMode(for scopeKey: String) -> Int {
        let next = (chartModeIndex(for: scopeKey) + 1) % 3
        defaults.set(next, forKey: "curio.widget.chartMode.\(scopeKey)")
        return next
    }

    public static func gallerySlideOffset(for scopeKey: String) -> Int {
        max(0, defaults.integer(forKey: "curio.widget.galleryOffset.\(scopeKey)"))
    }

    @discardableResult
    public static func stepGallerySlide(for scopeKey: String, delta: Int = 1) -> Int {
        let current = gallerySlideOffset(for: scopeKey)
        let next = max(0, current + delta)
        defaults.set(next, forKey: "curio.widget.galleryOffset.\(scopeKey)")
        return next
    }

    public static func rediscoverOffset(for scopeKey: String) -> Int {
        max(0, defaults.integer(forKey: "curio.widget.rediscoverOffset.\(scopeKey)"))
    }

    @discardableResult
    public static func advanceRediscover(for scopeKey: String) -> Int {
        let next = rediscoverOffset(for: scopeKey) + 1
        defaults.set(next, forKey: "curio.widget.rediscoverOffset.\(scopeKey)")
        return next
    }
}

// MARK: - 2. Rich Sample Snapshot for Widget Gallery & Previews

public enum CurioWidgetSampleSnapshot {
    public static func placeholderSnapshot(now: Date = Date()) -> CurioWidgetSnapshot {
        let subsID = UUID(uuidString: "A1000000-0000-4000-8000-000000000001")!
        let booksID = UUID(uuidString: "A1000000-0000-4000-8000-000000000002")!
        let vinylID = UUID(uuidString: "A1000000-0000-4000-8000-000000000003")!

        let item1 = CurioWidgetItemPreview(
            id: UUID(uuidString: "B1000000-0000-4000-8000-000000000001")!,
            shortID: "SUB001",
            title: "Studio Suite Pro",
            subtitle: "$19.95 / mo",
            collectionID: subsID,
            collectionTitle: "Subscriptions",
            collectionIconName: "clock.arrow.circlepath",
            collectionAccentHex: "#007AFF",
            isPinned: true,
            updatedAt: now,
            badgeText: "$19.95",
            snippetQuote: "Annual creative workstation and cloud workspace plan."
        )
        let item2 = CurioWidgetItemPreview(
            id: UUID(uuidString: "B1000000-0000-4000-8000-000000000002")!,
            shortID: "SUB002",
            title: "Cloud Backup 2TB",
            subtitle: "$9.99 / mo",
            collectionID: subsID,
            collectionTitle: "Subscriptions",
            collectionIconName: "clock.arrow.circlepath",
            collectionAccentHex: "#007AFF",
            isPinned: true,
            updatedAt: now.addingTimeInterval(-600),
            badgeText: "$9.99",
            snippetQuote: "Zero-knowledge encrypted archive relay storage."
        )
        let item3 = CurioWidgetItemPreview(
            id: UUID(uuidString: "B1000000-0000-4000-8000-000000000003")!,
            shortID: "BK0042",
            title: "The Design of Everyday Things",
            subtitle: "Don Norman",
            collectionID: booksID,
            collectionTitle: "Reading List",
            collectionIconName: "book.closed",
            collectionAccentHex: "#FF9500",
            isPinned: true,
            updatedAt: now.addingTimeInterval(-1_800),
            badgeText: "★ 5.0",
            snippetQuote: "Good design is actually a lot harder to notice than poor design, in part because good designs fit our needs so well."
        )
        let item4 = CurioWidgetItemPreview(
            id: UUID(uuidString: "B1000000-0000-4000-8000-000000000004")!,
            shortID: "VN0019",
            title: "Kind of Blue",
            subtitle: "Miles Davis — 1959 First Press",
            collectionID: vinylID,
            collectionTitle: "Vinyl Crate",
            collectionIconName: "opticaldisc",
            collectionAccentHex: "#32ADE6",
            isPinned: true,
            updatedAt: now.addingTimeInterval(-3_600),
            badgeText: "★ 5.0",
            snippetQuote: "Columbia 6-eye mono pressing recorded at 30th Street Studio."
        )

        let subsTrend: [CurioWidgetTrendPoint] = [
            CurioWidgetTrendPoint(index: 0, label: "Jul", value: 54.0, formattedValue: "$54"),
            CurioWidgetTrendPoint(index: 1, label: "Aug", value: 52.0, formattedValue: "$52"),
            CurioWidgetTrendPoint(index: 2, label: "Sep", value: 56.5, formattedValue: "$57"),
            CurioWidgetTrendPoint(index: 3, label: "Oct", value: 51.0, formattedValue: "$51"),
            CurioWidgetTrendPoint(index: 4, label: "Nov", value: 49.9, formattedValue: "$50"),
            CurioWidgetTrendPoint(index: 5, label: "Dec", value: 48.94, formattedValue: "$49")
        ]

        let subsSlices: [CurioWidgetCategorySlice] = [
            CurioWidgetCategorySlice(label: "Cloud & AI", count: 3, value: 22.98, formattedValue: "$23", colorHex: "#007AFF"),
            CurioWidgetCategorySlice(label: "Media", count: 2, value: 15.97, formattedValue: "$16", colorHex: "#2FB0C6"),
            CurioWidgetCategorySlice(label: "Dev Tools", count: 1, value: 9.99, formattedValue: "$10", colorHex: "#FF9500")
        ]

        let subsOutliers = CurioWidgetOutlierSummary(
            metricLabel: "Monthly",
            minimumValue: 4.99,
            averageValue: 9.82,
            medianValue: 9.99,
            maximumValue: 19.95,
            formattedMin: "$4.99",
            formattedAvg: "$9.82",
            formattedMax: "$19.95",
            normalizedSamples: [0.95, 0.34, 0.42, 0.28, 0.38],
            normalizedUpperThreshold: 0.78,
            outlierCount: 1,
            topOutlierTitle: "Studio Suite Pro"
        )

        let health = CurioWidgetHealthArcs(
            completenessRatio: 0.94,
            checkedRatio: 0.72,
            curatedRatio: 0.84,
            overallScore: 94,
            qualityLabel: "Excellent",
            monthlyAddedCounts: [3, 5, 4, 8, 6, 11, 9, 12, 10, 8, 11, 14],
            monthlyUpdatedCounts: [5, 7, 9, 7, 11, 10, 14, 12, 9, 13, 11, 15]
        )

        let subsCard = CurioWidgetCollectionSummary(
            id: subsID,
            displayTitle: "Subscriptions",
            subtitle: "Recurring services",
            iconName: "clock.arrow.circlepath",
            accentHex: "#007AFF",
            itemCount: 6,
            formattedItemCount: "6 items",
            primaryRollupLabel: "Monthly",
            primaryRollupValue: "$48.94",
            secondaryRollups: [
                CurioWidgetMetricPair(label: "Yearly", value: "$587"),
                CurioWidgetMetricPair(label: "Active", value: "6")
            ],
            gaugeProgress: nil,
            recentItems: [item1, item2],
            isPrivacyRedacted: false,
            trendPoints: subsTrend,
            trendDeltaText: "-7.9%",
            trendIsPositive: true,
            categorySlices: subsSlices,
            outlierSummary: subsOutliers,
            healthArcs: health
        )

        let booksCard = CurioWidgetCollectionSummary(
            id: booksID,
            displayTitle: "Reading List",
            subtitle: "Books & notes",
            iconName: "book.closed",
            accentHex: "#FF9500",
            itemCount: 18,
            formattedItemCount: "18 books",
            primaryRollupLabel: "Completed",
            primaryRollupValue: "72%",
            secondaryRollups: [
                CurioWidgetMetricPair(label: "Avg Rating", value: "★ 4.8")
            ],
            gaugeProgress: 0.72,
            recentItems: [item3],
            isPrivacyRedacted: false,
            trendPoints: [
                CurioWidgetTrendPoint(index: 0, label: "Q1", value: 3, formattedValue: "3"),
                CurioWidgetTrendPoint(index: 1, label: "Q2", value: 4, formattedValue: "4"),
                CurioWidgetTrendPoint(index: 2, label: "Q3", value: 5, formattedValue: "5"),
                CurioWidgetTrendPoint(index: 3, label: "Q4", value: 6, formattedValue: "6")
            ],
            trendDeltaText: "+14%",
            trendIsPositive: true,
            categorySlices: [
                CurioWidgetCategorySlice(label: "Design", count: 8, value: 8, formattedValue: "8", colorHex: "#FF9500"),
                CurioWidgetCategorySlice(label: "Systems", count: 6, value: 6, formattedValue: "6", colorHex: "#007AFF"),
                CurioWidgetCategorySlice(label: "History", count: 4, value: 4, formattedValue: "4", colorHex: "#30D158")
            ],
            outlierSummary: nil,
            healthArcs: health
        )

        let vinylCard = CurioWidgetCollectionSummary(
            id: vinylID,
            displayTitle: "Vinyl Crate",
            subtitle: "First pressings",
            iconName: "opticaldisc",
            accentHex: "#32ADE6",
            itemCount: 24,
            formattedItemCount: "24 records",
            primaryRollupLabel: "Est. Value",
            primaryRollupValue: "$1,840",
            secondaryRollups: [
                CurioWidgetMetricPair(label: "Avg Rating", value: "★ 4.9")
            ],
            gaugeProgress: nil,
            recentItems: [item4],
            isPrivacyRedacted: false,
            trendPoints: [
                CurioWidgetTrendPoint(index: 0, label: "Jul", value: 1420, formattedValue: "$1,420"),
                CurioWidgetTrendPoint(index: 1, label: "Sep", value: 1590, formattedValue: "$1,590"),
                CurioWidgetTrendPoint(index: 2, label: "Nov", value: 1710, formattedValue: "$1,710"),
                CurioWidgetTrendPoint(index: 3, label: "Dec", value: 1840, formattedValue: "$1,840")
            ],
            trendDeltaText: "+11%",
            trendIsPositive: true,
            categorySlices: [],
            outlierSummary: nil,
            healthArcs: health
        )

        let sampleClip1 = CurioWidgetItemPreview(
            id: UUID(uuidString: "B1000000-0000-4000-8000-000000000011")!,
            shortID: "WC0001",
            title: "Designing Fluid Interfaces",
            subtitle: "curiodb.app",
            collectionID: WebClipCollectionSpec.collectionID,
            collectionTitle: "Web Clips",
            collectionIconName: "globe",
            collectionAccentHex: "#007AFF",
            isPinned: false,
            updatedAt: now.addingTimeInterval(-300),
            snippetQuote: "Continuous gestures and spring dynamics create responsive interfaces."
        )
        let sampleClip2 = CurioWidgetItemPreview(
            id: UUID(uuidString: "B1000000-0000-4000-8000-000000000012")!,
            shortID: "WC0002",
            title: "Swift 6 Strict Concurrency Guide",
            subtitle: "swift.org",
            collectionID: WebClipCollectionSpec.collectionID,
            collectionTitle: "Web Clips",
            collectionIconName: "globe",
            collectionAccentHex: "#007AFF",
            isPinned: false,
            updatedAt: now.addingTimeInterval(-1_200),
            snippetQuote: "Sendable isolation boundaries eliminate data races at compile time."
        )

        return CurioWidgetSnapshot(
            generatedAt: now,
            urlScheme: "curio",
            hasProtectedVaults: true,
            unlockedProtectedCount: 0,
            collections: [subsCard, booksCard, vinylCard],
            pinnedItems: [item4, item1, item3, item2],
            galleryItems: [item4, item3, item1, item2],
            rediscoverItems: [item3, item4, item1],
            workspaceHealth: health,
            webClipsItems: [sampleClip1, sampleClip2],
            webClipsTotalCount: 2,
            isOfflineModeEnabled: false
        )
    }

    public static func loadCurrentOrEmpty(now: Date = Date()) -> CurioWidgetSnapshot {
        CurioWidgetSnapshot.load() ?? CurioWidgetSnapshot(generatedAt: now)
    }
}

// MARK: - 3. Host App Runtime Action Bridge (`CurioWidgetActionRouter`)

/// Bridges `openAppWhenRun` Control Center / Lock Screen / Widget intents to the live macOS `WorkspaceStore`
/// or iOS/iPadOS `MobileWorkspaceStore` without pulling platform UI types into shared intent definitions.
@MainActor
public final class CurioWidgetActionRouter {
    public static let shared = CurioWidgetActionRouter()

    private var pendingOpenNewDocumentRequests: [UUID?] = []
    private var pendingOpenBarcodeScannerRequests: [UUID?] = []
    private var hasPendingOpenPinnedRequest: Bool = false
    private var hasPendingOpenHomeRequest: Bool = false
    private var hasPendingOpenSearchRequest: Bool = false

    public var onOpenNewDocument: (@MainActor (UUID?) -> Void)? {
        didSet {
            guard let handler = onOpenNewDocument, !pendingOpenNewDocumentRequests.isEmpty else { return }
            let queued = pendingOpenNewDocumentRequests
            pendingOpenNewDocumentRequests.removeAll()
            for targetID in queued where authorizeControlIntent(
                actionName: "Quick Add Item",
                targetCollectionID: targetID,
                recordAllowedAudit: false
            ) {
                handler(targetID)
            }
        }
    }

    public var onOpenBarcodeScanner: (@MainActor (UUID?) -> Void)? {
        didSet {
            guard let handler = onOpenBarcodeScanner, !pendingOpenBarcodeScannerRequests.isEmpty else { return }
            let queued = pendingOpenBarcodeScannerRequests
            pendingOpenBarcodeScannerRequests.removeAll()
            for targetID in queued where authorizeControlIntent(
                actionName: "Scan Barcode or ISBN",
                targetCollectionID: targetID,
                recordAllowedAudit: false
            ) {
                handler(targetID)
            }
        }
    }

    public var onOpenPinned: (@MainActor () -> Void)? {
        didSet {
            guard let handler = onOpenPinned, hasPendingOpenPinnedRequest else { return }
            hasPendingOpenPinnedRequest = false
            if authorizeControlIntent(
                actionName: "Open Pinned Items",
                targetCollectionID: nil,
                recordAllowedAudit: false
            ) {
                handler()
            }
        }
    }

    public var onOpenWorkspaceHome: (@MainActor () -> Void)? {
        didSet {
            guard let handler = onOpenWorkspaceHome, hasPendingOpenHomeRequest else { return }
            hasPendingOpenHomeRequest = false
            if authorizeControlIntent(
                actionName: "Open Workspace Home",
                targetCollectionID: nil,
                recordAllowedAudit: false
            ) {
                handler()
            }
        }
    }

    public var onOpenSearch: (@MainActor () -> Void)? {
        didSet {
            guard let handler = onOpenSearch, hasPendingOpenSearchRequest else { return }
            hasPendingOpenSearchRequest = false
            if authorizeControlIntent(
                actionName: "Search Collections",
                targetCollectionID: nil,
                recordAllowedAudit: false
            ) {
                handler()
            }
        }
    }

    public var onLockProtectedVaults: (@MainActor () -> Bool)?

    private init() {}

    public func routeOpenNewDocument(
        collectionIDString: String?,
        actionName: String = "Quick Add Item"
    ) {
        let trimmed = collectionIDString?.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetID: UUID?
        if let trimmed, !trimmed.isEmpty {
            guard let parsed = UUID(uuidString: trimmed) else {
                CurioPrivacyPolicy.shared.recordShortcutsActivity(
                    actionName: actionName,
                    targetLabel: "Invalid Collection ID",
                    status: "Blocked (Invalid Target)"
                )
                return
            }
            targetID = parsed
        } else {
            targetID = nil
        }

        guard authorizeControlIntent(
            actionName: actionName,
            targetCollectionID: targetID,
            recordAllowedAudit: true
        ) else {
            return
        }

        if let handler = onOpenNewDocument {
            handler(targetID)
        } else {
            pendingOpenNewDocumentRequests.append(targetID)
        }
    }

    public func routeOpenBarcodeScanner(
        collectionIDString: String?,
        actionName: String = "Scan Barcode or ISBN"
    ) {
        let trimmed = collectionIDString?.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetID: UUID?
        if let trimmed, !trimmed.isEmpty {
            guard let parsed = UUID(uuidString: trimmed) else {
                CurioPrivacyPolicy.shared.recordShortcutsActivity(
                    actionName: actionName,
                    targetLabel: "Invalid Collection ID",
                    status: "Blocked (Invalid Target)"
                )
                return
            }
            targetID = parsed
        } else {
            targetID = nil
        }

        guard authorizeControlIntent(
            actionName: actionName,
            targetCollectionID: targetID,
            recordAllowedAudit: true
        ) else {
            return
        }

        if let handler = onOpenBarcodeScanner {
            handler(targetID)
        } else {
            pendingOpenBarcodeScannerRequests.append(targetID)
        }
    }

    public func routeOpenPinned(actionName: String = "Open Pinned Items") {
        guard authorizeControlIntent(
            actionName: actionName,
            targetCollectionID: nil,
            recordAllowedAudit: true
        ) else {
            return
        }

        if let handler = onOpenPinned {
            handler()
        } else {
            hasPendingOpenPinnedRequest = true
        }
    }

    public func routeOpenWorkspaceHome(actionName: String = "Open Workspace Home") {
        guard authorizeControlIntent(
            actionName: actionName,
            targetCollectionID: nil,
            recordAllowedAudit: true
        ) else {
            return
        }

        if let handler = onOpenWorkspaceHome {
            handler()
        } else {
            hasPendingOpenHomeRequest = true
        }
    }

    public func routeOpenSearch(actionName: String = "Search Collections") {
        guard authorizeControlIntent(
            actionName: actionName,
            targetCollectionID: nil,
            recordAllowedAudit: true
        ) else {
            return
        }

        if let handler = onOpenSearch {
            handler()
        } else {
            hasPendingOpenSearchRequest = true
        }
    }

    private func authorizeControlIntent(
        actionName: String,
        targetCollectionID: UUID?,
        recordAllowedAudit: Bool
    ) -> Bool {
        let policy = CurioPrivacyPolicy.shared
        guard policy.allowAppleShortcutsAccess else {
            policy.recordShortcutsActivity(
                actionName: actionName,
                targetLabel: "Workspace",
                status: "Blocked (Shortcuts Disabled)"
            )
            return false
        }

        var targetLabel = "Workspace"
        if let targetCollectionID {
            targetLabel = "Collection"
            if let hostStore = CurioShortcutsRuntimeRegistry.shared.activeStore {
                let allCollections = hostStore.shortcutsCoreVaultStore?.collections ?? hostStore.shortcutsCollections()
                if let col = allCollections.first(where: { $0.id == targetCollectionID }) {
                    let safeTitle = col.shortcutsDisplayTitle(useBlindAlias: policy.useBlindShortcutAliases)
                    let isDisabled = col.isLocked
                        ? (col.shortcutsPolicy == .disabled)
                        : (col.effectiveShortcutsPolicy == .disabled)
                    if isDisabled {
                        policy.recordShortcutsActivity(
                            actionName: actionName,
                            targetLabel: safeTitle,
                            status: "Blocked (Disabled for Collection)"
                        )
                        return false
                    }
                    targetLabel = safeTitle
                } else if !allCollections.isEmpty {
                    policy.recordShortcutsActivity(
                        actionName: actionName,
                        targetLabel: targetLabel,
                        status: "Blocked (Collection Unavailable)"
                    )
                    return false
                }
            }
        }

        if recordAllowedAudit {
            policy.recordShortcutsActivity(
                actionName: actionName,
                targetLabel: targetLabel,
                status: "Opened"
            )
        }
        return true
    }
}

public enum CurioLockVaultsDarwinNotifier {
    public static let localDidReceiveLockSignal = Notification.Name("com.curiodb.local.didReceiveLockVaultsSignal")

    public static func postLockSignal() {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let name = CFNotificationName(CurioWidgetSnapshot.lockVaultsDarwinNotificationName as CFString)
        CFNotificationCenterPostNotification(center, name, nil, nil, true)
    }

    public static func startObserving() {
        _ = observerToken
    }

    private static let observerToken: Bool = {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let name = CurioWidgetSnapshot.lockVaultsDarwinNotificationName as CFString
        CFNotificationCenterAddObserver(
            center,
            nil,
            { _, _, _, _, _ in
                DispatchQueue.main.async {
                    NotificationCenter.default.post(
                        name: CurioLockVaultsDarwinNotifier.localDidReceiveLockSignal,
                        object: nil
                    )
                }
            },
            name,
            nil,
            .deliverImmediately
        )
        return true
    }()
}

// MARK: - 4. Snapshot-Backed Widget Entities & Enums

public struct CurioWidgetCollectionEntity: AppEntity, Identifiable, Sendable {
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Collection")
    public static let defaultQuery = CurioWidgetCollectionEntityQuery()

    /// Never donate private collection names to CoreSpotlight or Siri Biome.
    public static var isEligibleForSearch: Bool { false }

    public let id: UUID
    public let title: String
    public let formattedCount: String
    public let iconName: String

    public init(id: UUID, title: String, formattedCount: String, iconName: String) {
        self.id = id
        self.title = title
        self.formattedCount = formattedCount
        self.iconName = iconName
    }

    public init(summary: CurioWidgetCollectionSummary) {
        self.id = summary.id
        self.title = summary.displayTitle
        self.formattedCount = summary.formattedItemCount
        self.iconName = CurioWidgetColor.outlineIcon(summary.iconName)
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(title)",
            subtitle: "\(formattedCount)",
            image: .init(systemName: iconName)
        )
    }
}

public struct CurioWidgetCollectionEntityQuery: EntityQuery {
    public init() {}

    public func entities(for identifiers: [UUID]) async throws -> [CurioWidgetCollectionEntity] {
        let unlocked = CurioWidgetSampleSnapshot.loadCurrentOrEmpty().unlockedCollections
        let byID = Dictionary(uniqueKeysWithValues: unlocked.map { ($0.id, $0) })
        return identifiers.compactMap { id in
            byID[id].map(CurioWidgetCollectionEntity.init(summary:))
        }
    }

    public func suggestedEntities() async throws -> [CurioWidgetCollectionEntity] {
        CurioWidgetSampleSnapshot.loadCurrentOrEmpty()
            .unlockedCollections
            .map(CurioWidgetCollectionEntity.init(summary:))
    }

    public func defaultResult() async -> CurioWidgetCollectionEntity? {
        CurioWidgetSampleSnapshot.loadCurrentOrEmpty()
            .unlockedCollections
            .first
            .map(CurioWidgetCollectionEntity.init(summary:))
    }
}

public enum CurioGalleryPresentationStyle: String, AppEnum, Sendable {
    case slideshow
    case coverShelf
    case contactSheet

    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Gallery Layout")
    public static let caseDisplayRepresentations: [CurioGalleryPresentationStyle: DisplayRepresentation] = [
        .slideshow: "Full-Bleed Slideshow",
        .coverShelf: "3-Cover Shelf",
        .contactSheet: "Visual Contact Sheet"
    ]
}

public enum CurioStatsSmallFocusStyle: String, AppEnum, Sendable {
    case vaultScore
    case outlierRadar
    case rediscoverPrompt

    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Small Card Focus")
    public static let caseDisplayRepresentations: [CurioStatsSmallFocusStyle: DisplayRepresentation] = [
        .vaultScore: "Vault Completeness Score",
        .outlierRadar: "Outlier Range Strip",
        .rediscoverPrompt: "Rediscover & Quick Capture"
    ]
}

// MARK: - 5. Widget & Control Configuration Intents

// MARK: - 1. Rediscover Spotlight Configuration Intent

public struct CurioSelectRediscoverWidgetIntent: WidgetConfigurationIntent {
    public static let title: LocalizedStringResource = "Choose Rediscover Scope"
    public static let description = IntentDescription("Surface daily highlights from all unlocked collections or a single collection.")

    @Parameter(title: "Collection")
    public var collection: CurioWidgetCollectionEntity?

    public init() {}

    public init(collection: CurioWidgetCollectionEntity?) {
        self.init()
        self.collection = collection
    }
}

public struct SelectWidgetCollectionIntent: WidgetConfigurationIntent {
    public static let title: LocalizedStringResource = "Choose Collection"
    public static let description = IntentDescription("Select an unlocked Curio collection to display in this widget.")

    @Parameter(title: "Collection")
    public var collection: CurioWidgetCollectionEntity?

    public init() {}

    public init(collection: CurioWidgetCollectionEntity?) {
        self.init()
        self.collection = collection
    }
}

public struct CurioGalleryWidgetConfigurationIntent: WidgetConfigurationIntent {
    public static let title: LocalizedStringResource = "Configure Gallery Widget"
    public static let description = IntentDescription("Choose an optional collection and visual gallery layout.")

    @Parameter(title: "Collection")
    public var collection: CurioWidgetCollectionEntity?

    @Parameter(title: "Layout", default: .slideshow)
    public var layoutStyle: CurioGalleryPresentationStyle

    public init() {}

    public init(collection: CurioWidgetCollectionEntity? = nil, layoutStyle: CurioGalleryPresentationStyle = .slideshow) {
        self.init()
        self.collection = collection
        self.layoutStyle = layoutStyle
    }
}

public struct CurioStatsWidgetConfigurationIntent: WidgetConfigurationIntent {
    public static let title: LocalizedStringResource = "Configure Stats & Score Widget"
    public static let description = IntentDescription("Choose an optional collection and small-widget focus style.")

    @Parameter(title: "Collection")
    public var collection: CurioWidgetCollectionEntity?

    @Parameter(title: "Small Widget Focus", default: .vaultScore)
    public var smallFocus: CurioStatsSmallFocusStyle

    public init() {}

    public init(collection: CurioWidgetCollectionEntity? = nil, smallFocus: CurioStatsSmallFocusStyle = .vaultScore) {
        self.init()
        self.collection = collection
        self.smallFocus = smallFocus
    }
}

// MARK: - Yellow-Tab Binder Widget Entities, Color Palette & Configuration Intent

public struct CurioBinderSourceEntity: AppEntity, Identifiable, Sendable {
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Binder Source")
    public static let defaultQuery = CurioBinderSourceEntityQuery()
    public static var isEligibleForSearch: Bool { false }

    public static let pinnedID = UUID(uuidString: "C0B10DE0-0000-4000-8000-000000000001")!
    public static let webClipsID = WebClipCollectionSpec.collectionID

    public let id: UUID
    public let title: String
    public let subtitle: String
    public let iconName: String

    public init(id: UUID, title: String, subtitle: String, iconName: String) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.iconName = iconName
    }

    public init(summary: CurioWidgetCollectionSummary) {
        self.id = summary.id
        self.title = summary.displayTitle
        self.subtitle = summary.formattedItemCount
        self.iconName = CurioWidgetColor.outlineIcon(summary.iconName)
    }

    public static func pinnedEntity(snapshot: CurioWidgetSnapshot) -> CurioBinderSourceEntity {
        let count = snapshot.pinnedItems.count
        let sub = count == 0
            ? "Pinned items across collections"
            : "\(count) pinned \(count == 1 ? "item" : "items")"
        return CurioBinderSourceEntity(
            id: pinnedID,
            title: "Pinned",
            subtitle: sub,
            iconName: "pin"
        )
    }

    public static func webClipsEntity(snapshot: CurioWidgetSnapshot) -> CurioBinderSourceEntity {
        let sub: String
        if snapshot.isOfflineModeEnabled {
            sub = "Paused while Offline Mode is on"
        } else {
            let c = snapshot.webClipsTotalCount
            sub = "\(c) \(c == 1 ? "clip" : "clips")"
        }
        return CurioBinderSourceEntity(
            id: webClipsID,
            title: "Web Clips",
            subtitle: sub,
            iconName: "globe"
        )
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(title)",
            subtitle: "\(subtitle)",
            image: .init(systemName: iconName)
        )
    }
}

public struct CurioBinderSourceEntityQuery: EntityQuery {
    public init() {}

    private func allAvailableEntities(from snapshot: CurioWidgetSnapshot) -> [CurioBinderSourceEntity] {
        var list: [CurioBinderSourceEntity] = [
            CurioBinderSourceEntity.pinnedEntity(snapshot: snapshot),
            CurioBinderSourceEntity.webClipsEntity(snapshot: snapshot)
        ]
        for col in snapshot.unlockedCollections where col.id != CurioBinderSourceEntity.webClipsID {
            list.append(CurioBinderSourceEntity(summary: col))
        }
        return list
    }

    public func entities(for identifiers: [UUID]) async throws -> [CurioBinderSourceEntity] {
        let snap = CurioWidgetSampleSnapshot.loadCurrentOrEmpty()
        let byID = Dictionary(uniqueKeysWithValues: allAvailableEntities(from: snap).map { ($0.id, $0) })
        return identifiers.compactMap { byID[$0] }
    }

    public func suggestedEntities() async throws -> [CurioBinderSourceEntity] {
        let snap = CurioWidgetSampleSnapshot.loadCurrentOrEmpty()
        return allAvailableEntities(from: snap)
    }

    public func defaultResult() async -> CurioBinderSourceEntity? {
        let snap = CurioWidgetSampleSnapshot.loadCurrentOrEmpty()
        return CurioBinderSourceEntity.pinnedEntity(snapshot: snap)
    }
}

public enum CurioBinderTopBarColor: String, AppEnum, CaseIterable, Sendable {
    case yellow
    case collectionAccent
    case blue
    case indigo
    case purple
    case pink
    case red
    case orange
    case green
    case teal
    case graphite

    public static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Top Bar Color")
    public static let caseDisplayRepresentations: [CurioBinderTopBarColor: DisplayRepresentation] = [
        .yellow: "Warm Yellow",
        .collectionAccent: "Match Collection Color",
        .blue: "Blue",
        .indigo: "Indigo",
        .purple: "Purple",
        .pink: "Pink",
        .red: "Red",
        .orange: "Orange",
        .green: "Green",
        .teal: "Teal",
        .graphite: "Graphite"
    ]

    public func gradientHexPair(collectionAccentHex: String?) -> (top: String, bottom: String) {
        switch self {
        case .yellow:
            return ("#FFC700", "#FA9E05")
        case .collectionAccent:
            if let hex = collectionAccentHex?.trimmingCharacters(in: .whitespacesAndNewlines), !hex.isEmpty {
                return (hex, Self.darkenHex(hex, factor: 0.80))
            }
            return ("#FFC700", "#FA9E05")
        case .blue:
            return ("#1A8CFF", "#0066DB")
        case .indigo:
            return ("#6361E8", "#4845C7")
        case .purple:
            return ("#B85EE6", "#953AC4")
        case .pink:
            return ("#FF477E", "#DE235B")
        case .red:
            return ("#FF4D42", "#D92A21")
        case .orange:
            return ("#FF9F1C", "#E67700")
        case .green:
            return ("#32C95A", "#1FA142")
        case .teal:
            return ("#25BDB0", "#17969E")
        case .graphite:
            return ("#4A4D57", "#2F3138")
        }
    }

    public func gradientColors(collectionAccentHex: String?) -> [Color] {
        let pair = gradientHexPair(collectionAccentHex: collectionAccentHex)
        return [
            CurioWidgetColor.color(hex: pair.top),
            CurioWidgetColor.color(hex: pair.bottom)
        ]
    }

    private static func darkenHex(_ hex: String, factor: Double) -> String {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        case 3:
            (r, g, b) = (((int >> 8) & 0xF) * 17, ((int >> 4) & 0xF) * 17, (int & 0xF) * 17)
        default:
            return "#0066DB"
        }
        let dr = max(0, min(255, Int((Double(r) * factor).rounded())))
        let dg = max(0, min(255, Int((Double(g) * factor).rounded())))
        let db = max(0, min(255, Int((Double(b) * factor).rounded())))
        return String(format: "#%02X%02X%02X", dr, dg, db)
    }
}

public struct CurioBinderWidgetConfigurationIntent: WidgetConfigurationIntent {
    public static let title: LocalizedStringResource = "Customize Binder Widget"
    public static let description = IntentDescription("Choose Pinned, Web Clips, or any collection, and customize the top tab color.")

    @Parameter(title: "Collection")
    public var target: CurioBinderSourceEntity?

    @Parameter(title: "Show Web Clips", default: false)
    public var showWebClips: Bool

    @Parameter(title: "Top Bar Color", default: .yellow)
    public var topBarColor: CurioBinderTopBarColor

    public static var parameterSummary: some ParameterSummary {
        When(\.$showWebClips, .equalTo, true) {
            Summary("Show Web Clips (\(\.$showWebClips)) with \(\.$topBarColor)")
        } otherwise: {
            Summary("Show \(\.$target) with \(\.$topBarColor)") {
                \.$showWebClips
            }
        }
    }

    public init() {}

    public init(
        target: CurioBinderSourceEntity? = nil,
        showWebClips: Bool = false,
        topBarColor: CurioBinderTopBarColor = .yellow
    ) {
        self.init()
        self.target = target
        self.showWebClips = showWebClips
        self.topBarColor = topBarColor
    }
}

public struct CurioResolvedBinderPresentation: Sendable {
    public enum ContentKind: Equatable, Sendable {
        case pinned
        case webClips
        case collection(UUID)
    }

    public let kind: ContentKind
    public let headerTitle: String
    public let headerIconName: String
    public let totalCount: Int
    public let items: [CurioWidgetItemPreview]
    public let headerDeepLinkURL: URL
    public let quickAddDeepLinkURL: URL?
    public let collectionAccentHex: String?
    public let emptyTitle: String
    public let emptySubtitle: String

    public static func resolve(
        snapshot: CurioWidgetSnapshot,
        configuration: CurioBinderWidgetConfigurationIntent,
        maxRows: Int
    ) -> CurioResolvedBinderPresentation {
        let wantsWebClips = configuration.showWebClips || configuration.target?.id == CurioBinderSourceEntity.webClipsID

        let allRedactedForLock = snapshot.isAppLockEnabled
            && snapshot.unlockedCollections.isEmpty
            && (!snapshot.collections.isEmpty || snapshot.hasProtectedVaults)

        if wantsWebClips {
            if allRedactedForLock {
                return CurioResolvedBinderPresentation(
                    kind: .webClips,
                    headerTitle: "Web Clips",
                    headerIconName: "lock.fill",
                    totalCount: 0,
                    items: [],
                    headerDeepLinkURL: snapshot.webClipsDeepLinkURL(),
                    quickAddDeepLinkURL: nil,
                    collectionAccentHex: "#007AFF",
                    emptyTitle: "Curio Is Locked",
                    emptySubtitle: "Unlock Curio with biometrics to view saved Web Clips."
                )
            }
            if snapshot.isOfflineModeEnabled {
                return CurioResolvedBinderPresentation(
                    kind: .webClips,
                    headerTitle: "Web Clips",
                    headerIconName: "globe",
                    totalCount: 0,
                    items: [],
                    headerDeepLinkURL: snapshot.webClipsDeepLinkURL(),
                    quickAddDeepLinkURL: nil,
                    collectionAccentHex: "#007AFF",
                    emptyTitle: "Web Clips Paused Offline",
                    emptySubtitle: "Turn off Offline Mode in Curio Settings → Privacy & Security to view saved Web Clips."
                )
            }
            return CurioResolvedBinderPresentation(
                kind: .webClips,
                headerTitle: "Web Clips",
                headerIconName: "globe",
                totalCount: snapshot.webClipsTotalCount,
                items: Array(snapshot.webClipsItems.prefix(maxRows)),
                headerDeepLinkURL: snapshot.webClipsDeepLinkURL(),
                quickAddDeepLinkURL: snapshot.quickAddDeepLinkURL(collectionID: WebClipCollectionSpec.collectionID),
                collectionAccentHex: "#007AFF",
                emptyTitle: "No Web Clips Yet",
                emptySubtitle: "Share any webpage or selected text using Save to Curio in the Share Sheet."
            )
        }

        if let targetID = configuration.target?.id,
           targetID != CurioBinderSourceEntity.pinnedID {
            if let col = snapshot.unlockedCollections.first(where: { $0.id == targetID }) {
                return CurioResolvedBinderPresentation(
                    kind: .collection(col.id),
                    headerTitle: col.displayTitle,
                    headerIconName: CurioWidgetColor.outlineIcon(col.iconName),
                    totalCount: col.itemCount,
                    items: Array(col.recentItems.prefix(maxRows)),
                    headerDeepLinkURL: col.collectionDeepLinkURL(scheme: snapshot.urlScheme),
                    quickAddDeepLinkURL: col.quickAddDeepLinkURL(scheme: snapshot.urlScheme),
                    collectionAccentHex: col.accentHex,
                    emptyTitle: "No Items in \(col.displayTitle)",
                    emptySubtitle: "Tap + to add your first item to this collection."
                )
            } else {
                let isRedactedInSnapshot = snapshot.collections.first(where: { $0.id == targetID })?.isPrivacyRedacted == true
                let safeHeaderTitle = (allRedactedForLock || isRedactedInSnapshot)
                    ? "Locked Collection"
                    : (configuration.target?.title ?? "Collection")
                return CurioResolvedBinderPresentation(
                    kind: .collection(targetID),
                    headerTitle: safeHeaderTitle,
                    headerIconName: "lock.fill",
                    totalCount: 0,
                    items: [],
                    headerDeepLinkURL: snapshot.pinnedDeepLinkURL(),
                    quickAddDeepLinkURL: nil,
                    collectionAccentHex: nil,
                    emptyTitle: (allRedactedForLock || isRedactedInSnapshot) ? "Collection Locked" : "Collection Unavailable",
                    emptySubtitle: (allRedactedForLock || isRedactedInSnapshot)
                        ? "Unlock Curio with biometrics to view items in this collection."
                        : "This collection is locked or hidden from widgets. Edit Widget to choose another collection."
                )
            }
        }

        if allRedactedForLock {
            return CurioResolvedBinderPresentation(
                kind: .pinned,
                headerTitle: "Pinned",
                headerIconName: "lock.fill",
                totalCount: 0,
                items: [],
                headerDeepLinkURL: snapshot.pinnedDeepLinkURL(),
                quickAddDeepLinkURL: nil,
                collectionAccentHex: nil,
                emptyTitle: "Curio Is Locked",
                emptySubtitle: "Unlock Curio with biometrics to view your pinned items."
            )
        }

        return CurioResolvedBinderPresentation(
            kind: .pinned,
            headerTitle: "Pinned",
            headerIconName: "pin",
            totalCount: snapshot.pinnedItems.count,
            items: Array(snapshot.pinnedItems.prefix(maxRows)),
            headerDeepLinkURL: snapshot.pinnedDeepLinkURL(),
            quickAddDeepLinkURL: snapshot.quickAddDeepLinkURL(),
            collectionAccentHex: CurioSemanticAccentHex.pinned,
            emptyTitle: "No Pinned Items Yet",
            emptySubtitle: "Pin important documents or web clips in unlocked collections to keep them one tap away."
        )
    }
}

@available(iOS 18.0, macOS 26.0, *)
public struct CurioControlQuickAddConfiguration: ControlConfigurationIntent {
    public static let title: LocalizedStringResource = "Configure Quick Add Button"
    public static let description = IntentDescription("Choose an optional default collection for Quick Add.")

    @Parameter(title: "Collection")
    public var collection: CurioWidgetCollectionEntity?

    public init() {}

    public init(collection: CurioWidgetCollectionEntity?) {
        self.init()
        self.collection = collection
    }
}

// MARK: - 6. Zero-Launch Interactive Widget Intents (`⇄` Chart Mode, `▶` Slideshow Step, `↻` Rediscover)

public struct CurioCycleChartModeIntent: AppIntent {
    public static let title: LocalizedStringResource = "Switch Chart Perspective"
    public static let description = IntentDescription("Cycles Chart Pulse between Area Trend, Category Breakdown, and Multi-Collection Watchlist.")
    public static let openAppWhenRun: Bool = false
    public static let isDiscoverable: Bool = false

    @Parameter(title: "Scope Key", default: "global")
    public var scopeKey: String

    public init() {}

    public init(scopeKey: String) {
        self.init()
        self.scopeKey = scopeKey
    }

    public func perform() async throws -> some IntentResult {
        CurioWidgetInteractiveState.cycleChartMode(for: scopeKey)
        WidgetCenter.shared.reloadTimelines(ofKind: "com.curiodb.widget.chartPulse")
        return .result()
    }
}

public struct CurioStepGallerySlideIntent: AppIntent {
    public static let title: LocalizedStringResource = "Next Gallery Document"
    public static let description = IntentDescription("Advances the Gallery Slideshow widget to the next document.")
    public static let openAppWhenRun: Bool = false
    public static let isDiscoverable: Bool = false

    @Parameter(title: "Scope Key", default: "global")
    public var scopeKey: String

    public init() {}

    public init(scopeKey: String) {
        self.init()
        self.scopeKey = scopeKey
    }

    public func perform() async throws -> some IntentResult {
        CurioWidgetInteractiveState.stepGallerySlide(for: scopeKey, delta: 1)
        WidgetCenter.shared.reloadTimelines(ofKind: "com.curiodb.widget.gallerySlideshow")
        return .result()
    }
}

public struct CurioShuffleRediscoverIntent: AppIntent {
    public static let title: LocalizedStringResource = "Shuffle Rediscover Item"
    public static let description = IntentDescription("Surfaces another note or memory in the Curio Rediscover widget.")
    public static let openAppWhenRun: Bool = false
    public static let isDiscoverable: Bool = false

    @Parameter(title: "Scope Key", default: "global")
    public var scopeKey: String

    public init() {}

    public init(scopeKey: String) {
        self.init()
        self.scopeKey = scopeKey
    }

    public func perform() async throws -> some IntentResult {
        CurioWidgetInteractiveState.advanceRediscover(for: scopeKey)
        WidgetCenter.shared.reloadTimelines(ofKind: "com.curiodb.widget.vaultStats")
        WidgetCenter.shared.reloadTimelines(ofKind: "com.curiodb.widget.rediscover")
        return .result()
    }
}

// MARK: - 7. Control Center, Lock Screen, Action Button & Siri Intents

public struct CurioControlQuickAddIntent: AppIntent {
    public static let title: LocalizedStringResource = "Quick Add Item"
    public static let description = IntentDescription(
        "Opens Curio directly to the New Item composer for your chosen collection.",
        categoryName: "Open & Navigate"
    )
    public static let openAppWhenRun: Bool = true
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "Collection ID")
    public var collectionIDString: String?

    public static var parameterSummary: some ParameterSummary {
        Summary("Open Quick Add in Curio")
    }

    public init() {}

    public init(collectionIDString: String?) {
        self.init()
        self.collectionIDString = collectionIDString
    }

    @MainActor
    public func perform() async throws -> some IntentResult {
        CurioWidgetActionRouter.shared.routeOpenNewDocument(
            collectionIDString: collectionIDString,
            actionName: "Quick Add Item"
        )
        return .result()
    }
}

public struct CurioControlScanBarcodeIntent: AppIntent {
    public static let title: LocalizedStringResource = "Scan Barcode or ISBN"
    public static let description = IntentDescription(
        "Opens Curio's Barcode Studio to scan or look up books, vinyl, games, or media items.",
        categoryName: "Open & Navigate"
    )
    public static let openAppWhenRun: Bool = true
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "Collection ID")
    public var collectionIDString: String?

    public static var parameterSummary: some ParameterSummary {
        Summary("Scan Barcode or ISBN in Curio")
    }

    public init() {}

    public init(collectionIDString: String? = nil) {
        self.init()
        self.collectionIDString = collectionIDString
    }

    @MainActor
    public func perform() async throws -> some IntentResult {
        CurioWidgetActionRouter.shared.routeOpenBarcodeScanner(
            collectionIDString: collectionIDString,
            actionName: "Scan Barcode or ISBN"
        )
        return .result()
    }
}

public struct CurioControlSearchIntent: AppIntent {
    public static let title: LocalizedStringResource = "Search Collections"
    public static let description = IntentDescription(
        "Opens Curio directly to global workspace search.",
        categoryName: "Open & Navigate"
    )
    public static let openAppWhenRun: Bool = true
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        CurioWidgetActionRouter.shared.routeOpenSearch(actionName: "Search Collections")
        return .result()
    }
}

public struct CurioControlOpenHomeIntent: AppIntent {
    public static let title: LocalizedStringResource = "Open Workspace Home"
    public static let description = IntentDescription(
        "Opens Curio directly to the Workspace Home Bento overview.",
        categoryName: "Open & Navigate"
    )
    public static let openAppWhenRun: Bool = true
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        CurioWidgetActionRouter.shared.routeOpenWorkspaceHome(actionName: "Open Workspace Home")
        return .result()
    }
}

public struct CurioControlOpenPinnedIntent: AppIntent {
    public static let title: LocalizedStringResource = "Open Pinned Items"
    public static let description = IntentDescription(
        "Opens Curio directly to your Pinned items.",
        categoryName: "Open & Navigate"
    )
    public static let openAppWhenRun: Bool = true
    public static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        CurioWidgetActionRouter.shared.routeOpenPinned(actionName: "Open Pinned Items")
        return .result()
    }
}

/// Fail-closed 1-tap vault lock usable from Control Center, Lock Screen, Action Button, Siri, Studio Bento, and Apple Shortcuts.
public struct CurioLockVaultsIntent: AppIntent {
    public static let title: LocalizedStringResource = "Lock Protected Collections"
    public static let description = IntentDescription(
        "Immediately locks all biometric-protected Curio collections and scrubs volatile session keys.",
        categoryName: "Security"
    )
    public static let openAppWhenRun: Bool = false
    public static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        // 1. Durably persist monotonic lock request timestamp in shared App Group defaults & marker file BEFORE updating snapshot state
        // so suspended iOS/macOS host apps deterministically lock upon resume even if Darwin notifications are dropped while suspended.
        CurioWidgetSnapshot.recordExternalVaultLockTimestamp()

        // 2. Synchronously lock any in-process store immediately.
        _ = CurioWidgetActionRouter.shared.onLockProtectedVaults?()
        if let hostStore = CurioShortcutsRuntimeRegistry.shared.activeStore {
            _ = hostStore.shortcutsCoreVaultStore?.lockAllProtectedCollections()
        }

        // 3. Post local/cross-process Darwin notification for active running processes.
        CurioLockVaultsDarwinNotifier.postLockSignal()

        // 4. Scrub persisted widget snapshot and purge any unreferenced WidgetMedia thumbnails.
        CurioWidgetSnapshot.scrubPersistedSnapshotForVaultLock()

        WidgetCenter.shared.reloadAllTimelines()
        if #available(iOS 18.0, macOS 26.0, *) {
            ControlCenter.shared.reloadAllControls()
        }

        CurioPrivacyPolicy.shared.recordShortcutsActivity(
            actionName: "Lock Protected Collections",
            targetLabel: "All Protected Collections",
            status: "Locked"
        )
        return .result(dialog: "Locked all protected Curio collections.")
    }
}
