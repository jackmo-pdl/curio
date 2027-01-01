import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - Zero-Knowledge Cross-Platform Widget & Control Snapshot (`CurioWidgetSnapshot`)

/// Formatted label/value metric pair rendered in Collection Summary & Bento widgets.
public struct CurioWidgetMetricPair: Codable, Hashable, Sendable {
    public var label: String
    public var value: String

    public init(label: String, value: String) {
        self.label = label
        self.value = value
    }
}

/// Compact time-series or ranked point for Swift Charts sparklines, area curves, and micro-bars inside widgets.
public struct CurioWidgetTrendPoint: Codable, Hashable, Sendable, Identifiable {
    public var id: String { "\(index)-\(label)" }
    public var index: Int
    public var label: String
    public var value: Double
    public var formattedValue: String

    public init(index: Int, label: String, value: Double, formattedValue: String) {
        self.index = index
        self.label = label
        self.value = value
        self.formattedValue = formattedValue
    }
}

/// Category breakdown slice colored by `PicklistOption.colorHex` for Swift Charts stacked bars and donut rings.
public struct CurioWidgetCategorySlice: Codable, Hashable, Sendable, Identifiable {
    public var id: String { label }
    public var label: String
    public var count: Int
    public var value: Double
    public var formattedValue: String
    public var colorHex: String

    public init(label: String, count: Int, value: Double, formattedValue: String, colorHex: String) {
        self.label = label
        self.count = count
        self.value = value
        self.formattedValue = formattedValue
        self.colorHex = colorHex
    }
}

/// Statistical range & outlier summary powering Stocks `Min / Avg / Max` columns and Health Vitals–style Outlier Radar cards.
public struct CurioWidgetOutlierSummary: Codable, Hashable, Sendable {
    public var metricLabel: String
    public var minimumValue: Double
    public var averageValue: Double
    public var medianValue: Double
    public var maximumValue: Double
    public var formattedMin: String
    public var formattedAvg: String
    public var formattedMax: String
    /// Normalized `0.0...1.0` sample values (`<= 7` recent items) for plotting inside the normal vs. outlier range strip.
    public var normalizedSamples: [Double]
    /// Normalized `0.0...1.0` upper threshold above which points are flagged as high outliers.
    public var normalizedUpperThreshold: Double
    public var outlierCount: Int
    public var topOutlierTitle: String?

    public init(
        metricLabel: String,
        minimumValue: Double,
        averageValue: Double,
        medianValue: Double,
        maximumValue: Double,
        formattedMin: String,
        formattedAvg: String,
        formattedMax: String,
        normalizedSamples: [Double],
        normalizedUpperThreshold: Double = 0.82,
        outlierCount: Int,
        topOutlierTitle: String? = nil
    ) {
        self.metricLabel = metricLabel
        self.minimumValue = minimumValue
        self.averageValue = averageValue
        self.medianValue = medianValue
        self.maximumValue = maximumValue
        self.formattedMin = formattedMin
        self.formattedAvg = formattedAvg
        self.formattedMax = formattedMax
        self.normalizedSamples = normalizedSamples
        self.normalizedUpperThreshold = normalizedUpperThreshold
        self.outlierCount = outlierCount
        self.topOutlierTitle = topOutlierTitle
    }
}

/// Multi-arc completeness & activity rollup powering Sleep Score–style 3-Arc gauges and Fitness–style Concentric Rings + 12-Month Histograms.
public struct CurioWidgetHealthArcs: Codable, Hashable, Sendable {
    /// `0.0...1.0` fraction of non-empty safe field values across documents.
    public var completenessRatio: Double
    /// `0.0...1.0` fraction of checked `.checkbox` items (or categorized/rated items when no checkbox field exists).
    public var checkedRatio: Double
    /// `0.0...1.0` fraction of curated items (pinned, cover-imaged, or rich metadata).
    public var curatedRatio: Double
    /// Composite `0...100` Vault Completeness score.
    public var overallScore: Int
    public var qualityLabel: String
    /// Last 12 monthly buckets of created documents.
    public var monthlyAddedCounts: [Int]
    /// Last 12 monthly buckets of updated/completed documents.
    public var monthlyUpdatedCounts: [Int]

    public init(
        completenessRatio: Double,
        checkedRatio: Double,
        curatedRatio: Double,
        overallScore: Int,
        qualityLabel: String,
        monthlyAddedCounts: [Int] = [],
        monthlyUpdatedCounts: [Int] = []
    ) {
        self.completenessRatio = max(0, min(1, completenessRatio))
        self.checkedRatio = max(0, min(1, checkedRatio))
        self.curatedRatio = max(0, min(1, curatedRatio))
        self.overallScore = max(0, min(100, overallScore))
        self.qualityLabel = qualityLabel
        self.monthlyAddedCounts = monthlyAddedCounts
        self.monthlyUpdatedCounts = monthlyUpdatedCounts
    }
}

/// Secret-free document preview row rendered in Summary, Pinned Binder, Gallery Slideshow, 3-Cover Shelf, Contact Sheet, and Rediscover widgets.
public struct CurioWidgetItemPreview: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var shortID: String
    public var title: String
    public var subtitle: String
    public var collectionID: UUID
    public var collectionTitle: String
    public var collectionIconName: String
    public var collectionAccentHex: String
    public var isPinned: Bool
    public var updatedAt: Date
    /// SHA-256 of an unlocked cover image exported to `<AppGroup>/WidgetMedia/<sha256>_w360.jpg` (`nil` for locked or imageless docs).
    public var coverMediaSHA256: String?
    /// Pre-solved WCAG 2.1 contrast flag from `GalleryCardContrastAnalyzer` (`true` -> dark pill over bright bottom image strip).
    public var usesDarkContrastPill: Bool
    /// Pre-solved linear bottom vignette opacity (`0.24...0.88`) from `GalleryCardContrastAnalyzer`.
    public var vignettePeakOpacity: Double
    /// Compact formatted metric/rating badge (e.g. `"$9.99/mo"`, `"★ 5.0"`).
    public var badgeText: String
    /// Short non-secret note/excerpt for Journal-style Rediscover Prompt cards.
    public var snippetQuote: String

    public init(
        id: UUID,
        shortID: String,
        title: String,
        subtitle: String,
        collectionID: UUID,
        collectionTitle: String,
        collectionIconName: String,
        collectionAccentHex: String,
        isPinned: Bool,
        updatedAt: Date,
        coverMediaSHA256: String? = nil,
        usesDarkContrastPill: Bool = false,
        vignettePeakOpacity: Double = 0.56,
        badgeText: String = "",
        snippetQuote: String = ""
    ) {
        self.id = id
        self.shortID = shortID
        self.title = title
        self.subtitle = subtitle
        self.collectionID = collectionID
        self.collectionTitle = collectionTitle
        self.collectionIconName = collectionIconName
        self.collectionAccentHex = collectionAccentHex
        self.isPinned = isPinned
        self.updatedAt = updatedAt
        self.coverMediaSHA256 = coverMediaSHA256
        self.usesDarkContrastPill = usesDarkContrastPill
        self.vignettePeakOpacity = vignettePeakOpacity
        self.badgeText = badgeText
        self.snippetQuote = snippetQuote
    }

    public func deepLinkURL(scheme: String = "curio") -> URL {
        var comps = URLComponents()
        comps.scheme = scheme
        comps.host = "document"
        comps.queryItems = [URLQueryItem(name: "id", value: shortID)]
        return comps.url ?? URL(string: "\(scheme)://collections")!
    }
}

/// Pre-computed, privacy-redacted collection summary card for Home Screen, Desktop, StandBy, and Lock Screen widgets.
public struct CurioWidgetCollectionSummary: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var displayTitle: String
    public var subtitle: String
    public var iconName: String
    public var accentHex: String
    public var itemCount: Int
    public var formattedItemCount: String
    public var primaryRollupLabel: String
    public var primaryRollupValue: String
    public var secondaryRollups: [CurioWidgetMetricPair]
    /// Optional `0.0...1.0` completion progress (e.g. `percentTrue` habit/checklist completion).
    public var gaugeProgress: Double?
    public var recentItems: [CurioWidgetItemPreview]
    /// `true` when the collection is a locked vault; never exposes real titles, counts, charts, or item previews.
    public var isPrivacyRedacted: Bool
    /// Time-series or ranked numeric points for Stocks-style Chart Pulse widgets.
    public var trendPoints: [CurioWidgetTrendPoint]
    public var trendDeltaText: String
    public var trendIsPositive: Bool
    /// Top category breakdown slices for Screen Time–style stacked bars & Studio Bento donut rings.
    public var categorySlices: [CurioWidgetCategorySlice]
    /// Range & outlier summary for Stocks `Min / Avg` readouts and Health Vitals–style Outlier Radar cards.
    public var outlierSummary: CurioWidgetOutlierSummary?
    /// 3-Arc completeness & 12-month histogram metrics for Sleep Score & Fitness ring widgets.
    public var healthArcs: CurioWidgetHealthArcs?

    public init(
        id: UUID,
        displayTitle: String,
        subtitle: String = "",
        iconName: String,
        accentHex: String,
        itemCount: Int,
        formattedItemCount: String,
        primaryRollupLabel: String,
        primaryRollupValue: String,
        secondaryRollups: [CurioWidgetMetricPair] = [],
        gaugeProgress: Double? = nil,
        recentItems: [CurioWidgetItemPreview] = [],
        isPrivacyRedacted: Bool = false,
        trendPoints: [CurioWidgetTrendPoint] = [],
        trendDeltaText: String = "",
        trendIsPositive: Bool = true,
        categorySlices: [CurioWidgetCategorySlice] = [],
        outlierSummary: CurioWidgetOutlierSummary? = nil,
        healthArcs: CurioWidgetHealthArcs? = nil
    ) {
        self.id = id
        self.displayTitle = displayTitle
        self.subtitle = subtitle
        self.iconName = iconName
        self.accentHex = accentHex
        self.itemCount = itemCount
        self.formattedItemCount = formattedItemCount
        self.primaryRollupLabel = primaryRollupLabel
        self.primaryRollupValue = primaryRollupValue
        self.secondaryRollups = secondaryRollups
        self.gaugeProgress = gaugeProgress
        self.recentItems = recentItems
        self.isPrivacyRedacted = isPrivacyRedacted
        self.trendPoints = trendPoints
        self.trendDeltaText = trendDeltaText
        self.trendIsPositive = trendIsPositive
        self.categorySlices = categorySlices
        self.outlierSummary = outlierSummary
        self.healthArcs = healthArcs
    }

    public func collectionDeepLinkURL(scheme: String = "curio") -> URL {
        var comps = URLComponents()
        comps.scheme = scheme
        comps.host = "collection"
        comps.queryItems = [URLQueryItem(name: "id", value: id.uuidString)]
        return comps.url ?? URL(string: "\(scheme)://collections")!
    }

    public func chartsDeepLinkURL(scheme: String = "curio") -> URL {
        var comps = URLComponents()
        comps.scheme = scheme
        comps.host = "collection"
        comps.queryItems = [
            URLQueryItem(name: "id", value: id.uuidString),
            URLQueryItem(name: "charts", value: "true")
        ]
        return comps.url ?? collectionDeepLinkURL(scheme: scheme)
    }

    public func quickAddDeepLinkURL(scheme: String = "curio") -> URL {
        var comps = URLComponents()
        comps.scheme = scheme
        comps.host = "new-sheet"
        comps.queryItems = [URLQueryItem(name: "collection", value: id.uuidString)]
        return comps.url ?? URL(string: "\(scheme)://new-sheet")!
    }
}

/// Shared WidgetKit & ControlWidget snapshot written to the platform App Group container (`group.com.curiodb.app`).
///
/// Security invariant:
/// - Widget extensions never open `CurioLibrary.sqlite` or read Keychain keys.
/// - Collections with `isLocked == true` are **always** redacted (`isPrivacyRedacted = true`) even while unlocked in volatile RAM.
/// - Collections with `effectiveShortcutsPolicy == .disabled` are omitted completely.
/// - Fields of kind `.secret` (or `.group` of `.secret`) are scrubbed before formatting.
/// - Exported widget cover thumbnails (`WidgetMedia/<sha256>_w360.jpg`) include only unlocked plaintext assets and purge stale files automatically.
public struct CurioWidgetSnapshot: Codable, Hashable, Sendable {
    public static let productionAppGroupIdentifier = "group.com.curiodb.app"
    public static let macOSAppGroupIdentifier = "52ZFU5Q53N.group.com.curiodb.app"
    public static let snapshotFileName = "curio_widget_snapshot_v1.json"
    public static let widgetMediaFolderName = "WidgetMedia"

    private static let categoryPalette: [String] = [
        "#007AFF", "#2FB0C6", "#FF9500", "#30D158", "#AF52DE", "#FF2D55"
    ]

    /// Fail-closed local Darwin notification name allowing Control Center / Lock Screen buttons to lock volatile RAM vaults instantly.
    public static let lockVaultsDarwinNotificationName = "com.curiodb.app.command.lockVaults"
    /// Monotonic Unix timestamp key persisted in shared App Group `UserDefaults` whenever an external Control/Widget lock is requested.
    public static let lastRequestedVaultLockTimestampDefaultsKey = "curio.security.lastRequestedVaultLockTimestamp"
    /// File-backed monotonic lock marker in the App Group / fallback directory for suspended processes and sandboxed test containers.
    public static let externalVaultLockMarkerFileName = "curio_external_vault_lock_v1.txt"

    public static var platformAppGroupIdentifier: String {
        #if os(macOS)
        macOSAppGroupIdentifier
        #else
        productionAppGroupIdentifier
        #endif
    }

    public var generatedAt: Date
    public var urlScheme: String
    public var hasProtectedVaults: Bool
    public var unlockedProtectedCount: Int
    public var collections: [CurioWidgetCollectionSummary]
    public var pinnedItems: [CurioWidgetItemPreview]
    /// Visual cover-art documents across unlocked collections for Slideshow, 3-Cover Shelf, and 3×3 Contact Sheet widgets.
    public var galleryItems: [CurioWidgetItemPreview]
    /// Quote & memory documents across unlocked collections for Journal-style Rediscover widgets.
    public var rediscoverItems: [CurioWidgetItemPreview]
    /// Aggregate workspace health arcs & 12-month activity histograms for Extra-Large Studio Bento widgets.
    public var workspaceHealth: CurioWidgetHealthArcs?
    /// Saved Web Clips available for the customizable Notes-style Binder widget when Online Mode is active.
    public var webClipsItems: [CurioWidgetItemPreview]
    /// Total count of saved Web Clips when Online Mode is active (`0` while Offline Mode is enabled).
    public var webClipsTotalCount: Int
    /// Mirrors whether Curio's Offline Mode is currently active so Web Clips widget views fail closed cleanly.
    public var isOfflineModeEnabled: Bool
    /// Mirrors whether Full-App Biometric Lock is enabled so out-of-process Widget/Control lock actions redact all collections.
    public var isAppLockEnabled: Bool

    public init(
        generatedAt: Date = Date(),
        urlScheme: String = CurioRuntimeProfile.primaryURLScheme,
        hasProtectedVaults: Bool = false,
        unlockedProtectedCount: Int = 0,
        collections: [CurioWidgetCollectionSummary] = [],
        pinnedItems: [CurioWidgetItemPreview] = [],
        galleryItems: [CurioWidgetItemPreview] = [],
        rediscoverItems: [CurioWidgetItemPreview] = [],
        workspaceHealth: CurioWidgetHealthArcs? = nil,
        webClipsItems: [CurioWidgetItemPreview] = [],
        webClipsTotalCount: Int = 0,
        isOfflineModeEnabled: Bool = false,
        isAppLockEnabled: Bool = false
    ) {
        self.generatedAt = generatedAt
        self.urlScheme = urlScheme
        self.hasProtectedVaults = hasProtectedVaults
        self.unlockedProtectedCount = unlockedProtectedCount
        self.collections = collections
        self.pinnedItems = pinnedItems
        self.galleryItems = galleryItems
        self.rediscoverItems = rediscoverItems
        self.workspaceHealth = workspaceHealth
        self.webClipsItems = webClipsItems
        self.webClipsTotalCount = webClipsTotalCount
        self.isOfflineModeEnabled = isOfflineModeEnabled
        self.isAppLockEnabled = isAppLockEnabled
    }

    enum CodingKeys: String, CodingKey {
        case generatedAt
        case urlScheme
        case hasProtectedVaults
        case unlockedProtectedCount
        case collections
        case pinnedItems
        case galleryItems
        case rediscoverItems
        case workspaceHealth
        case webClipsItems
        case webClipsTotalCount
        case isOfflineModeEnabled
        case isAppLockEnabled
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.generatedAt = try c.decodeIfPresent(Date.self, forKey: .generatedAt) ?? Date()
        self.urlScheme = try c.decodeIfPresent(String.self, forKey: .urlScheme) ?? CurioRuntimeProfile.primaryURLScheme
        self.hasProtectedVaults = try c.decodeIfPresent(Bool.self, forKey: .hasProtectedVaults) ?? false
        self.unlockedProtectedCount = try c.decodeIfPresent(Int.self, forKey: .unlockedProtectedCount) ?? 0
        self.collections = try c.decodeIfPresent([CurioWidgetCollectionSummary].self, forKey: .collections) ?? []
        self.pinnedItems = try c.decodeIfPresent([CurioWidgetItemPreview].self, forKey: .pinnedItems) ?? []
        self.galleryItems = try c.decodeIfPresent([CurioWidgetItemPreview].self, forKey: .galleryItems) ?? []
        self.rediscoverItems = try c.decodeIfPresent([CurioWidgetItemPreview].self, forKey: .rediscoverItems) ?? []
        self.workspaceHealth = try c.decodeIfPresent(CurioWidgetHealthArcs.self, forKey: .workspaceHealth)
        self.webClipsItems = try c.decodeIfPresent([CurioWidgetItemPreview].self, forKey: .webClipsItems) ?? []
        self.webClipsTotalCount = try c.decodeIfPresent(Int.self, forKey: .webClipsTotalCount) ?? self.webClipsItems.count
        self.isOfflineModeEnabled = try c.decodeIfPresent(Bool.self, forKey: .isOfflineModeEnabled) ?? false
        self.isAppLockEnabled = try c.decodeIfPresent(Bool.self, forKey: .isAppLockEnabled) ?? false
    }

    /// Eligible unlocked collections available for Widget / Control pickers and default display.
    public var unlockedCollections: [CurioWidgetCollectionSummary] {
        collections.filter { !$0.isPrivacyRedacted }
    }

    public var totalUnlockedDocumentsCount: Int {
        unlockedCollections.reduce(0) { $0 + $1.itemCount }
    }

    public var protectedVaultsCount: Int {
        collections.filter(\.isPrivacyRedacted).count
    }

    public func pinnedDeepLinkURL() -> URL {
        URL(string: "\(urlScheme)://pinned")!
    }

    public func webClipsDeepLinkURL() -> URL {
        URL(string: "\(urlScheme)://webclips")!
    }

    public func homeDeepLinkURL() -> URL {
        URL(string: "\(urlScheme)://home")!
    }

    public func searchDeepLinkURL(collectionID: UUID? = nil, query: String? = nil) -> URL {
        var comps = URLComponents()
        comps.scheme = urlScheme
        comps.host = "search"
        var items: [URLQueryItem] = []
        if let collectionID {
            items.append(URLQueryItem(name: "collection", value: collectionID.uuidString))
        }
        if let trimmedQuery = query?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmedQuery.isEmpty {
            items.append(URLQueryItem(name: "q", value: trimmedQuery))
        }
        if !items.isEmpty {
            comps.queryItems = items
        }
        return comps.url ?? URL(string: "\(urlScheme)://search")!
    }

    public func quickAddDeepLinkURL(collectionID: UUID? = nil) -> URL {
        var comps = URLComponents()
        comps.scheme = urlScheme
        comps.host = "new-sheet"
        if let collectionID {
            comps.queryItems = [URLQueryItem(name: "collection", value: collectionID.uuidString)]
        }
        return comps.url ?? URL(string: "\(urlScheme)://new-sheet")!
    }

    public func barcodeScanDeepLinkURL(collectionID: UUID? = nil) -> URL {
        var comps = URLComponents()
        comps.scheme = urlScheme
        comps.host = "scan"
        if let collectionID {
            comps.queryItems = [URLQueryItem(name: "collection", value: collectionID.uuidString)]
        }
        return comps.url ?? URL(string: "\(urlScheme)://scan")!
    }

    // MARK: - Snapshot Builder

    public static func build(
        collections: [CollectionSchema],
        fieldsByCollection: [UUID: [FieldDefinition]],
        documentsByCollection: [UUID: [DocumentRecord]],
        formulaContext: FormulaEvaluationContext,
        unlockedCollectionIDs: Set<UUID>,
        mediaVault: MediaVault? = nil,
        isAppLocked: Bool = false,
        isAppLockEnabled: Bool = CurioPrivacyPolicy.shared.effectiveIsAppLockEnabled,
        useBlindAliases: Bool = CurioPrivacyPolicy.shared.useBlindShortcutAliases,
        isOfflineModeEnabled: Bool = CurioPrivacyPolicy.shared.isOfflineModeEnabled,
        urlScheme: String = CurioRuntimeProfile.primaryURLScheme,
        now: Date = Date()
    ) -> CurioWidgetSnapshot {
        // SEC-01: Full-App Biometric Lock always redacts persisted WidgetKit snapshots and WidgetMedia thumbnails,
        // even while Curio is unlocked in the foreground, so Lock Screen / Desktop / App Group disk caches never store plaintext.
        let appLockRedactsAll = isAppLocked || isAppLockEnabled
        let protectedCollections = collections.filter(\.isLocked)
        let unlockedProtectedCount = appLockRedactsAll
            ? 0
            : protectedCollections.filter { unlockedCollectionIDs.contains($0.id) }.count

        var builtSummaries: [CurioWidgetCollectionSummary] = []
        var candidatePinned: [CurioWidgetItemPreview] = []
        var candidateGallery: [CurioWidgetItemPreview] = []
        var candidateRediscover: [CurioWidgetItemPreview] = []
        var candidateWebClips: [CurioWidgetItemPreview] = []
        var resolvedWebClipsTotalCount = 0
        var contrastCache: [String: (darkPill: Bool, peak: Double)] = [:]

        var allUnlockedCreatedDates: [Date] = []
        var allUnlockedUpdatedDates: [Date] = []
        var weightedScoreSum = 0.0
        var weightedDocTotal = 0
        var aggCompletenessSum = 0.0
        var aggCheckedSum = 0.0
        var aggCuratedSum = 0.0

        for col in collections.sorted(by: { $0.sortOrder < $1.sortOrder }) {
            if col.containerKind == .webClips {
                if !isOfflineModeEnabled && !col.isLocked && !appLockRedactsAll {
                    let safeWebFields = (fieldsByCollection[col.id] ?? [])
                        .filter { field in
                            guard field.kind != .secret else { return false }
                            if field.kind == .group && field.configuration.groupItemKind == .secret {
                                return false
                            }
                            return true
                        }
                        .sorted { $0.sortOrder < $1.sortOrder }
                    let webDocs = (documentsByCollection[col.id] ?? []).sorted { lhs, rhs in
                        if lhs.isFavorite != rhs.isFavorite {
                            return lhs.isFavorite && !rhs.isFavorite
                        }
                        return lhs.updatedAt > rhs.updatedAt
                    }
                    resolvedWebClipsTotalCount = webDocs.count
                    candidateWebClips = webDocs.prefix(10).map { doc in
                        makeItemPreview(
                            for: doc,
                            in: col,
                            safeFields: safeWebFields,
                            measureField: nil,
                            measureValue: nil,
                            formulaContext: formulaContext,
                            mediaVault: mediaVault,
                            contrastCache: &contrastCache
                        )
                    }
                }
                continue
            }

            if !col.isLocked && col.effectiveShortcutsPolicy == .disabled {
                continue
            }

            if col.isLocked || appLockRedactsAll {
                // Never persist decrypted titles, counts, charts, or media of locked vaults (or any collection while full-app biometric lock is enabled)
                // into WidgetKit's timeline cache.
                if col.shortcutsPolicy == .disabled {
                    continue
                }
                let safeLabel = useBlindAliases ? col.shortcutsDisplayTitle(useBlindAlias: true) : "Locked Collection"
                builtSummaries.append(
                    CurioWidgetCollectionSummary(
                        id: col.id,
                        displayTitle: safeLabel,
                        subtitle: "Protected with biometrics",
                        iconName: "lock.fill",
                        accentHex: col.accentHex,
                        itemCount: 0,
                        formattedItemCount: "Locked",
                        primaryRollupLabel: "Status",
                        primaryRollupValue: "Locked",
                        secondaryRollups: [],
                        gaugeProgress: nil,
                        recentItems: [],
                        isPrivacyRedacted: true
                    )
                )
                continue
            }

            let safeFields = (fieldsByCollection[col.id] ?? [])
                .filter { field in
                    guard field.kind != .secret else { return false }
                    if field.kind == .group && field.configuration.groupItemKind == .secret {
                        return false
                    }
                    return true
                }
                .sorted { $0.sortOrder < $1.sortOrder }

            let docs = (documentsByCollection[col.id] ?? []).sorted { lhs, rhs in
                if lhs.isFavorite != rhs.isFavorite {
                    return lhs.isFavorite && !rhs.isFavorite
                }
                return lhs.updatedAt > rhs.updatedAt
            }
            let countLabel = col.formattedItemCount(docs.count)

            for doc in docs {
                allUnlockedCreatedDates.append(doc.createdAt)
                allUnlockedUpdatedDates.append(doc.updatedAt)
            }

            var primaryLabel = col.resolvedItemPluralCapitalized
            var primaryValue = "\(docs.count)"
            var secondaryMetrics: [CurioWidgetMetricPair] = []
            var gauge: Double? = nil

            if !col.summaryEntries.isEmpty {
                for (index, entry) in col.summaryEntries.prefix(3).enumerated() {
                    let targetField = entry.fieldID.flatMap { fid in safeFields.first(where: { $0.id == fid }) }
                    if entry.fieldID != nil && targetField == nil {
                        continue
                    }
                    let agg = FormulaAndSummaryEngine.computeAggregate(
                        function: entry.function,
                        field: targetField,
                        documents: docs,
                        context: formulaContext
                    )
                    let formattedVal: String
                    if entry.function == .percentTrue, let pct = agg.numericValue {
                        formattedVal = "\(Int(pct.rounded()))%"
                        if index == 0 {
                            gauge = max(0, min(1, pct / 100.0))
                        }
                    } else if let targetField {
                        formattedVal = agg.formatted(for: targetField)
                    } else {
                        formattedVal = agg.stringValue
                    }

                    if index == 0 {
                        primaryLabel = entry.title
                        primaryValue = formattedVal
                    } else {
                        secondaryMetrics.append(CurioWidgetMetricPair(label: entry.title, value: formattedVal))
                    }
                }
            } else if let checkboxField = safeFields.first(where: { $0.kind == .checkbox }), !docs.isEmpty {
                let agg = FormulaAndSummaryEngine.computeAggregate(
                    function: .percentTrue,
                    field: checkboxField,
                    documents: docs,
                    context: formulaContext
                )
                if let pct = agg.numericValue {
                    primaryLabel = checkboxField.name
                    primaryValue = "\(Int(pct.rounded()))%"
                    gauge = max(0, min(1, pct / 100.0))
                }
            } else if let currencyField = safeFields.first(where: { $0.kind == .currency }), !docs.isEmpty {
                let agg = FormulaAndSummaryEngine.computeAggregate(
                    function: .sum,
                    field: currencyField,
                    documents: docs,
                    context: formulaContext
                )
                primaryLabel = currencyField.name
                primaryValue = agg.formatted(for: currencyField)
            }

            let primaryMeasureField = resolvePrimaryMeasureField(for: col, safeFields: safeFields)
            var measureValuesByDocID: [UUID: Double] = [:]
            if let mf = primaryMeasureField {
                measureValuesByDocID.reserveCapacity(docs.count)
                let isFormula = (mf.kind == .formula)
                for doc in docs {
                    let val = isFormula
                        ? FormulaAndSummaryEngine.evaluateField(mf, for: doc, in: formulaContext)
                        : (doc.values[mf.id] ?? .empty)
                    if let num = val.numericValue, num.isFinite {
                        measureValuesByDocID[doc.id] = num
                    }
                }
            }
            let (trendPts, deltaText, deltaPositive) = buildCollectionTrend(
                docs: docs,
                safeFields: safeFields,
                measureField: primaryMeasureField,
                measureValuesByDocID: measureValuesByDocID,
                now: now
            )
            let catSlices = buildCategorySlices(
                docs: docs,
                safeFields: safeFields,
                measureField: primaryMeasureField,
                measureValuesByDocID: measureValuesByDocID,
                fallbackAccentHex: col.accentHex
            )
            let outliers = buildOutlierSummary(
                docs: docs,
                safeFields: safeFields,
                measureField: primaryMeasureField,
                measureValuesByDocID: measureValuesByDocID
            )
            let health = buildHealthArcs(
                docs: docs,
                col: col,
                safeFields: safeFields,
                now: now
            )

            if !docs.isEmpty {
                weightedScoreSum += Double(health.overallScore * docs.count)
                aggCompletenessSum += health.completenessRatio * Double(docs.count)
                aggCheckedSum += health.checkedRatio * Double(docs.count)
                aggCuratedSum += health.curatedRatio * Double(docs.count)
                weightedDocTotal += docs.count
            }

            var previews: [CurioWidgetItemPreview] = []
            previews.reserveCapacity(min(8, docs.count))
            for (idx, doc) in docs.prefix(16).enumerated() {
                let preview = makeItemPreview(
                    for: doc,
                    in: col,
                    safeFields: safeFields,
                    measureField: primaryMeasureField,
                    measureValue: measureValuesByDocID[doc.id],
                    formulaContext: formulaContext,
                    mediaVault: mediaVault,
                    contrastCache: &contrastCache
                )
                if idx < 8 {
                    previews.append(preview)
                }
                if doc.isFavorite {
                    candidatePinned.append(preview)
                }
                if preview.coverMediaSHA256 != nil {
                    candidateGallery.append(preview)
                }
                if !preview.snippetQuote.isEmpty || !preview.subtitle.isEmpty {
                    candidateRediscover.append(preview)
                }
            }

            if docHasAdditionalPinnedBeyondPrefix(docs: docs) {
                for doc in docs.dropFirst(16) where doc.isFavorite {
                    candidatePinned.append(
                        makeItemPreview(
                            for: doc,
                            in: col,
                            safeFields: safeFields,
                            measureField: primaryMeasureField,
                            measureValue: measureValuesByDocID[doc.id],
                            formulaContext: formulaContext,
                            mediaVault: mediaVault,
                            contrastCache: &contrastCache
                        )
                    )
                }
            }

            if builtSummaries.count < 24 {
                builtSummaries.append(
                    CurioWidgetCollectionSummary(
                        id: col.id,
                        displayTitle: col.name,
                        subtitle: col.subtitle,
                        iconName: col.iconName,
                        accentHex: col.accentHex,
                        itemCount: docs.count,
                        formattedItemCount: countLabel,
                        primaryRollupLabel: primaryLabel,
                        primaryRollupValue: primaryValue,
                        secondaryRollups: secondaryMetrics,
                        gaugeProgress: gauge,
                        recentItems: previews,
                        isPrivacyRedacted: false,
                        trendPoints: trendPts,
                        trendDeltaText: deltaText,
                        trendIsPositive: deltaPositive,
                        categorySlices: catSlices,
                        outlierSummary: outliers,
                        healthArcs: health
                    )
                )
            }
        }

        let topPinned = Array(
            candidatePinned
                .sorted { $0.updatedAt > $1.updatedAt }
                .prefix(10)
        )

        // Prioritize cover-imaged items for Gallery widgets; fall back to recent unlocked items so gallery shelves never look blank.
        var topGallery = Array(
            candidateGallery
                .sorted { lhs, rhs in
                    if lhs.isPinned != rhs.isPinned { return lhs.isPinned && !rhs.isPinned }
                    return lhs.updatedAt > rhs.updatedAt
                }
                .prefix(12)
        )
        if topGallery.count < 9 {
            let existingIDs = Set(topGallery.map(\.id))
            let supplemental = builtSummaries
                .filter { !$0.isPrivacyRedacted }
                .flatMap(\.recentItems)
                .filter { !existingIDs.contains($0.id) }
                .sorted { $0.updatedAt > $1.updatedAt }
            topGallery.append(contentsOf: supplemental.prefix(max(0, 12 - topGallery.count)))
        }

        let topRediscover = Array(
            candidateRediscover
                .sorted { lhs, rhs in
                    if lhs.isPinned != rhs.isPinned { return lhs.isPinned && !rhs.isPinned }
                    return lhs.updatedAt > rhs.updatedAt
                }
                .prefix(10)
        )

        let workspaceHealth: CurioWidgetHealthArcs? = {
            guard weightedDocTotal > 0 else { return nil }
            let denom = Double(weightedDocTotal)
            let comp = aggCompletenessSum / denom
            let chk = aggCheckedSum / denom
            let cur = aggCuratedSum / denom
            let score = Int((weightedScoreSum / denom).rounded())
            return CurioWidgetHealthArcs(
                completenessRatio: comp,
                checkedRatio: chk,
                curatedRatio: cur,
                overallScore: score,
                qualityLabel: qualityLabel(forScore: score),
                monthlyAddedCounts: monthlyBuckets(for: allUnlockedCreatedDates, months: 12, now: now),
                monthlyUpdatedCounts: monthlyBuckets(for: allUnlockedUpdatedDates, months: 12, now: now)
            )
        }()

        return CurioWidgetSnapshot(
            generatedAt: now,
            urlScheme: urlScheme,
            hasProtectedVaults: appLockRedactsAll || !protectedCollections.isEmpty,
            unlockedProtectedCount: unlockedProtectedCount,
            collections: builtSummaries,
            pinnedItems: appLockRedactsAll ? [] : topPinned,
            galleryItems: appLockRedactsAll ? [] : topGallery,
            rediscoverItems: appLockRedactsAll ? [] : topRediscover,
            workspaceHealth: appLockRedactsAll ? nil : workspaceHealth,
            webClipsItems: appLockRedactsAll ? [] : candidateWebClips,
            webClipsTotalCount: appLockRedactsAll ? 0 : resolvedWebClipsTotalCount,
            isOfflineModeEnabled: isOfflineModeEnabled,
            isAppLockEnabled: appLockRedactsAll
        )
    }

    /// Returns a 100% privacy-redacted copy of this snapshot whenever Full-App Biometric Lock is active (`SEC-01`).
    public func redactedForAppLock() -> CurioWidgetSnapshot {
        let redactedSummaries = collections.map { summary in
            CurioWidgetCollectionSummary(
                id: summary.id,
                displayTitle: "Locked Collection",
                subtitle: "Protected with biometrics",
                iconName: "lock.fill",
                accentHex: summary.accentHex,
                itemCount: 0,
                formattedItemCount: "Locked",
                primaryRollupLabel: "Status",
                primaryRollupValue: "Locked",
                secondaryRollups: [],
                gaugeProgress: nil,
                recentItems: [],
                isPrivacyRedacted: true
            )
        }
        return CurioWidgetSnapshot(
            generatedAt: generatedAt,
            urlScheme: urlScheme,
            hasProtectedVaults: true,
            unlockedProtectedCount: 0,
            collections: redactedSummaries,
            pinnedItems: [],
            galleryItems: [],
            rediscoverItems: [],
            workspaceHealth: nil,
            webClipsItems: [],
            webClipsTotalCount: 0,
            isOfflineModeEnabled: isOfflineModeEnabled,
            isAppLockEnabled: true
        )
    }

    private static func docHasAdditionalPinnedBeyondPrefix(docs: [DocumentRecord]) -> Bool {
        docs.count > 16 && docs.dropFirst(16).contains(where: \.isFavorite)
    }

    // MARK: - Chart, Outlier & Health Builders

    private static func resolvePrimaryMeasureField(
        for col: CollectionSchema,
        safeFields: [FieldDefinition]
    ) -> FieldDefinition? {
        if let firstSummaryID = col.summaryEntries.first?.fieldID,
           let matched = safeFields.first(where: { $0.id == firstSummaryID && isNumericMeasureKind($0.kind) }) {
            return matched
        }
        return safeFields.first(where: { $0.kind == .currency })
            ?? safeFields.first(where: { isNumericMeasureKind($0.kind) })
    }

    private static func isNumericMeasureKind(_ kind: FieldKind) -> Bool {
        switch kind {
        case .currency, .decimal, .integer, .timeInterval, .formula, .summary, .rating:
            return true
        default:
            return false
        }
    }

    private final class WidgetContrastAnalysisCache: @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [String: (darkPill: Bool, peak: Double)] = [:]
        private let maxEntries = 512

        func get(_ sha256: String) -> (darkPill: Bool, peak: Double)? {
            lock.lock()
            defer { lock.unlock() }
            return storage[sha256]
        }

        func set(_ sha256: String, value: (darkPill: Bool, peak: Double)) {
            lock.lock()
            defer { lock.unlock() }
            if storage.count >= maxEntries {
                storage.removeAll(keepingCapacity: true)
            }
            storage[sha256] = value
        }
    }

    private static let sharedContrastCache = WidgetContrastAnalysisCache()

    private static func formatMeasure(_ value: Double, field: FieldDefinition?) -> String {
        guard let field else {
            return "\(Int(value.rounded()))"
        }
        if field.kind == .currency || !(field.configuration.currencyCode ?? "").isEmpty {
            let code = (field.configuration.currencyCode?.isEmpty == false) ? (field.configuration.currencyCode ?? "USD") : "USD"
            if abs(value) >= 1000 {
                return value.formatted(.currency(code: code).precision(.fractionLength(0)))
            }
            return value.formatted(.currency(code: code))
        }
        if field.kind == .rating {
            return String(format: "★ %.1f", value)
        }
        if field.kind == .timeInterval {
            let mins = Int((value / 60.0).rounded())
            if mins >= 60 {
                return "\(mins / 60)h \(mins % 60)m"
            }
            return "\(max(1, mins))m"
        }
        if abs(value - value.rounded()) < 0.005 {
            return "\(Int(value.rounded()))"
        }
        return String(format: "%.2f", value)
    }

    private static func buildCollectionTrend(
        docs: [DocumentRecord],
        safeFields: [FieldDefinition],
        measureField: FieldDefinition?,
        measureValuesByDocID: [UUID: Double],
        now: Date
    ) -> (points: [CurioWidgetTrendPoint], deltaText: String, isPositive: Bool) {
        guard !docs.isEmpty else { return ([], "", true) }

        let cal = Calendar.current
        let shortMonths = cal.shortMonthSymbols
        let dateField = safeFields.first(where: { $0.kind == .date })

        @inline(__always)
        func monthLabel(for monthKey: Int) -> String {
            let monthIdx = ((monthKey % 12) + 12) % 12
            return monthIdx < shortMonths.count ? shortMonths[monthIdx] : ""
        }

        // Bucket by integer (year * 12 + (month - 1)) to avoid constructing a Calendar Date per document.
        var monthSums: [Int: Double] = [:]
        var monthCounts: [Int: Int] = [:]
        for doc in docs {
            let rawDate: Date = {
                if let df = dateField, case .date(let d) = doc.values[df.id] { return d }
                return doc.createdAt
            }()
            let comps = cal.dateComponents([.year, .month], from: rawDate)
            guard let y = comps.year, let m = comps.month else { continue }
            let monthKey = y * 12 + (m - 1)
            monthCounts[monthKey, default: 0] += 1
            if let num = measureValuesByDocID[doc.id] {
                monthSums[monthKey, default: 0] += num
            }
        }

        if monthCounts.keys.count >= 3 {
            let orderedMonths = monthCounts.keys.sorted().suffix(8)
            var points: [CurioWidgetTrendPoint] = []
            for (idx, mKey) in orderedMonths.enumerated() {
                let val = (measureField != nil) ? (monthSums[mKey] ?? 0) : Double(monthCounts[mKey] ?? 0)
                points.append(
                    CurioWidgetTrendPoint(
                        index: idx,
                        label: monthLabel(for: mKey),
                        value: val,
                        formattedValue: formatMeasure(val, field: measureField)
                    )
                )
            }
            let (deltaStr, pos) = computeDelta(for: points, measureField: measureField)
            return (points, deltaStr, pos)
        }

        if let mf = measureField {
            let chronological = docs.sorted { $0.createdAt < $1.createdAt }.suffix(8)
            var points: [CurioWidgetTrendPoint] = []
            for doc in chronological {
                guard let num = measureValuesByDocID[doc.id] else { continue }
                let shortTitle = String(doc.primaryTitle(fields: safeFields).prefix(8))
                points.append(
                    CurioWidgetTrendPoint(
                        index: points.count,
                        label: shortTitle.isEmpty ? "#\(points.count + 1)" : shortTitle,
                        value: num,
                        formattedValue: formatMeasure(num, field: mf)
                    )
                )
            }
            if points.count >= 2 {
                let (deltaStr, pos) = computeDelta(for: points, measureField: mf)
                return (points, deltaStr, pos)
            }
        }

        // Fallback: 6-month cumulative item growth curve so even brand-new collections render a clean sparkline
        let nowComps = cal.dateComponents([.year, .month], from: now)
        let currentMonthKey = (nowComps.year ?? 2026) * 12 + ((nowComps.month ?? 1) - 1)
        var running = 0
        var fallbackPoints: [CurioWidgetTrendPoint] = []
        for offset in stride(from: -5, through: 0, by: 1) {
            let mKey = currentMonthKey + offset
            running += monthCounts[mKey] ?? 0
            let effectiveVal = (offset == 0 && running == 0) ? Double(docs.count) : Double(running)
            fallbackPoints.append(
                CurioWidgetTrendPoint(
                    index: fallbackPoints.count,
                    label: monthLabel(for: mKey),
                    value: effectiveVal,
                    formattedValue: "\(Int(effectiveVal))"
                )
            )
        }
        return (fallbackPoints, "+\(docs.count)", true)
    }

    private static func computeDelta(
        for points: [CurioWidgetTrendPoint],
        measureField: FieldDefinition?
    ) -> (String, Bool) {
        guard points.count >= 2,
              let last = points.last?.value else {
            return ("", true)
        }
        let priorAvg = points.dropLast().map(\.value).reduce(0, +) / Double(max(1, points.count - 1))
        guard abs(priorAvg) > 0.0001 else {
            return (formatMeasure(last, field: measureField), last >= 0)
        }
        let pct = ((last - priorAvg) / abs(priorAvg)) * 100.0
        let rounded = Int(pct.rounded())
        if rounded == 0 {
            return ("0%", true)
        }
        let sign = rounded > 0 ? "+" : ""
        return ("\(sign)\(rounded)%", rounded >= 0)
    }

    private static func buildCategorySlices(
        docs: [DocumentRecord],
        safeFields: [FieldDefinition],
        measureField: FieldDefinition?,
        measureValuesByDocID: [UUID: Double],
        fallbackAccentHex: String
    ) -> [CurioWidgetCategorySlice] {
        guard !docs.isEmpty else { return [] }
        let catField = safeFields.first(where: { $0.kind == .select || $0.kind == .multiSelect })
            ?? safeFields.first(where: { $0.kind == .rating || $0.kind == .checkbox })

        guard let catField else {
            return [
                CurioWidgetCategorySlice(
                    label: "All Items",
                    count: docs.count,
                    value: Double(docs.count),
                    formattedValue: "\(docs.count)",
                    colorHex: fallbackAccentHex
                )
            ]
        }

        var optionColors: [String: String] = [:]
        for opt in catField.configuration.inlineOptions {
            optionColors[opt.name] = opt.colorHex
        }

        var counts: [String: Int] = [:]
        var sums: [String: Double] = [:]

        for doc in docs {
            let names = categoryBucketNames(for: catField, on: doc)
            let numVal = measureValuesByDocID[doc.id]
            for name in names {
                counts[name, default: 0] += 1
                if let numVal {
                    sums[name, default: 0] += numVal
                }
            }
        }

        let useSums = (measureField != nil && !sums.isEmpty)
        let sorted = counts.keys.sorted { lhs, rhs in
            let lv = useSums ? (sums[lhs] ?? 0) : Double(counts[lhs] ?? 0)
            let rv = useSums ? (sums[rhs] ?? 0) : Double(counts[rhs] ?? 0)
            if lv != rv { return lv > rv }
            return lhs.localizedStandardCompare(rhs) == .orderedAscending
        }

        var slices: [CurioWidgetCategorySlice] = []
        for (idx, bucket) in sorted.prefix(4).enumerated() {
            let c = counts[bucket] ?? 0
            let val = useSums ? (sums[bucket] ?? 0) : Double(c)
            let hex = optionColors[bucket] ?? categoryPalette[idx % categoryPalette.count]
            let fmt = useSums ? formatMeasure(val, field: measureField) : "\(c)"
            slices.append(
                CurioWidgetCategorySlice(
                    label: bucket,
                    count: c,
                    value: max(0.01, val),
                    formattedValue: fmt,
                    colorHex: hex
                )
            )
        }

        if sorted.count > 4 {
            let tail = sorted.dropFirst(4)
            let otherCount = tail.reduce(0) { $0 + (counts[$1] ?? 0) }
            let otherVal = useSums ? tail.reduce(0.0) { $0 + (sums[$1] ?? 0) } : Double(otherCount)
            if otherVal > 0 {
                slices.append(
                    CurioWidgetCategorySlice(
                        label: "Other",
                        count: otherCount,
                        value: otherVal,
                        formattedValue: useSums ? formatMeasure(otherVal, field: measureField) : "\(otherCount)",
                        colorHex: "#8E8E93"
                    )
                )
            }
        }
        return slices
    }

    private static func categoryBucketNames(for field: FieldDefinition, on doc: DocumentRecord) -> [String] {
        let raw = doc.values[field.id] ?? .empty
        switch raw {
        case .text(let s), .select(let s):
            let clean = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return [clean.isEmpty ? "Unassigned" : clean]
        case .multiSelect(let arr):
            let cleaned = arr.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            return cleaned.isEmpty ? ["Unassigned"] : cleaned
        case .boolean(let flag):
            return [flag ? "Done" : "Open"]
        case .integer(let n):
            return n > 0 ? ["\(n)★"] : ["Unrated"]
        default:
            return ["Unassigned"]
        }
    }

    private static func buildOutlierSummary(
        docs: [DocumentRecord],
        safeFields: [FieldDefinition],
        measureField: FieldDefinition?,
        measureValuesByDocID: [UUID: Double]
    ) -> CurioWidgetOutlierSummary? {
        guard let mf = measureField, !docs.isEmpty else { return nil }
        var pairs: [(title: String, val: Double)] = []
        pairs.reserveCapacity(min(docs.count, measureValuesByDocID.count))
        for doc in docs {
            if let num = measureValuesByDocID[doc.id] {
                pairs.append((doc.primaryTitle(fields: safeFields), num))
            }
        }
        guard pairs.count >= 2 else { return nil }

        let asc = pairs.map(\.val).sorted()
        let count = asc.count
        let minV = asc.first ?? 0
        let maxV = asc.last ?? 0
        let avgV = asc.reduce(0, +) / Double(count)
        let medV = (count % 2 == 1) ? asc[count / 2] : (asc[count / 2 - 1] + asc[count / 2]) * 0.5

        let q1 = asc[max(0, Int((Double(count - 1) * 0.25).rounded()))]
        let q3 = asc[min(count - 1, Int((Double(count - 1) * 0.75).rounded()))]
        let iqr = max(0.0001, q3 - q1)
        let rawFence = (q3 > q1) ? (q3 + 1.35 * iqr) : (avgV * 1.45)

        let span = max(0.0001, maxV - minV)
        let normFence = max(0.68, min(0.92, (rawFence - minV) / span))

        let highOutliers = pairs.filter { $0.val > rawFence && maxV > minV }.sorted { $0.val > $1.val }
        let sampleSlice = pairs.prefix(6).map { pair in
            max(0.04, min(0.98, (pair.val - minV) / span))
        }

        return CurioWidgetOutlierSummary(
            metricLabel: mf.name,
            minimumValue: minV,
            averageValue: avgV,
            medianValue: medV,
            maximumValue: maxV,
            formattedMin: formatMeasure(minV, field: mf),
            formattedAvg: formatMeasure(avgV, field: mf),
            formattedMax: formatMeasure(maxV, field: mf),
            normalizedSamples: sampleSlice,
            normalizedUpperThreshold: normFence,
            outlierCount: highOutliers.count,
            topOutlierTitle: highOutliers.first?.title
        )
    }

    private static func buildHealthArcs(
        docs: [DocumentRecord],
        col: CollectionSchema,
        safeFields: [FieldDefinition],
        now: Date
    ) -> CurioWidgetHealthArcs {
        guard !docs.isEmpty else {
            return CurioWidgetHealthArcs(
                completenessRatio: 0,
                checkedRatio: 0,
                curatedRatio: 0,
                overallScore: 0,
                qualityLabel: "Empty",
                monthlyAddedCounts: Array(repeating: 0, count: 12),
                monthlyUpdatedCounts: Array(repeating: 0, count: 12)
            )
        }

        let inspectableFields = safeFields.filter { $0.kind != .formula && $0.kind != .summary && $0.kind != .inverseRelationship }
        var filledCells = 0
        let totalCells = max(1, docs.count * max(1, inspectableFields.count))
        for doc in docs {
            for field in inspectableFields {
                if let val = doc.values[field.id], !val.isEmpty {
                    filledCells += 1
                }
            }
        }
        let completeness = Double(filledCells) / Double(totalCells)

        let checked: Double = {
            if let cb = safeFields.first(where: { $0.kind == .checkbox }) {
                let trues = docs.filter {
                    if case .boolean(true) = $0.values[cb.id] { return true }
                    return false
                }.count
                return Double(trues) / Double(docs.count)
            }
            if let sel = safeFields.first(where: { $0.kind == .select || $0.kind == .rating }) {
                let tagged = docs.filter { !($0.values[sel.id] ?? .empty).isEmpty }.count
                return Double(tagged) / Double(docs.count)
            }
            return min(1.0, completeness * 0.95)
        }()

        let curatedCount = docs.filter { doc in
            doc.isFavorite
                || doc.resolvedCardPreviewMedia(in: col, fields: safeFields) != nil
                || doc.coverMedia(fields: safeFields) != nil
                || doc.values.values.filter({ !$0.isEmpty }).count >= max(2, inspectableFields.count / 2)
        }.count
        let curated = Double(curatedCount) / Double(docs.count)

        let rawScore = (completeness * 0.50 + checked * 0.25 + curated * 0.25) * 100.0
        let score = max(0, min(100, Int(rawScore.rounded())))

        return CurioWidgetHealthArcs(
            completenessRatio: completeness,
            checkedRatio: checked,
            curatedRatio: curated,
            overallScore: score,
            qualityLabel: qualityLabel(forScore: score),
            monthlyAddedCounts: monthlyBuckets(for: docs.map(\.createdAt), months: 12, now: now),
            monthlyUpdatedCounts: monthlyBuckets(for: docs.map(\.updatedAt), months: 12, now: now)
        )
    }

    private static func qualityLabel(forScore score: Int) -> String {
        switch score {
        case 85...100: return "Excellent"
        case 68..<85: return "Strong"
        case 45..<68: return "Growing"
        case 1..<45: return "Partial"
        default: return "Empty"
        }
    }

    private static func monthlyBuckets(for dates: [Date], months: Int, now: Date) -> [Int] {
        let cal = Calendar.current
        let currentMonth = cal.date(from: cal.dateComponents([.year, .month], from: now)) ?? now
        var countsByMonth: [Date: Int] = [:]
        for d in dates {
            if let m = cal.date(from: cal.dateComponents([.year, .month], from: d)) {
                countsByMonth[m, default: 0] += 1
            }
        }
        return stride(from: -(months - 1), through: 0, by: 1).map { offset in
            let target = cal.date(byAdding: .month, value: offset, to: currentMonth) ?? currentMonth
            return countsByMonth[target] ?? 0
        }
    }

    private static func makeItemPreview(
        for doc: DocumentRecord,
        in col: CollectionSchema,
        safeFields: [FieldDefinition],
        measureField: FieldDefinition?,
        measureValue: Double?,
        formulaContext: FormulaEvaluationContext,
        mediaVault: MediaVault?,
        contrastCache: inout [String: (darkPill: Bool, peak: Double)]
    ) -> CurioWidgetItemPreview {
        let title = doc.primaryTitle(fields: safeFields)
        var resolvedSubtitle = doc.subtitle(fields: safeFields).trimmingCharacters(in: .whitespacesAndNewlines)

        if resolvedSubtitle.isEmpty {
            for field in safeFields where !field.isPrimaryTitle && field.kind != .image && field.kind != .multilineText && field.kind != .codeBlock {
                let formatted: String
                switch field.kind {
                case .formula, .summary:
                    formatted = FormulaAndSummaryEngine.evaluateField(field, for: doc, in: formulaContext).formatted(for: field)
                case .documentReference, .documents, .inverseRelationship:
                    let targets = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: doc, in: formulaContext)
                    formatted = targets.map { t in
                        let tf = formulaContext.fieldsByCollection[t.collectionID] ?? []
                        return t.primaryTitle(fields: tf)
                    }.joined(separator: ", ")
                default:
                    formatted = (doc.values[field.id] ?? .empty).scrubbedForPlaintextExport.formatted(for: field)
                }
                let trimmed = formatted.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    resolvedSubtitle = trimmed
                    break
                }
            }
        }

        // Badge text (primary currency/rating/numeric value)
        var badge = ""
        if let mf = measureField, let num = measureValue {
            badge = formatMeasure(num, field: mf)
        } else if let ratingField = safeFields.first(where: { $0.kind == .rating }),
                  case .integer(let stars) = doc.values[ratingField.id], stars > 0 {
            badge = "★ \(stars).0"
        }

        // Non-secret snippet quote for Rediscover widget
        var quote = ""
        if let noteField = safeFields.first(where: { $0.kind == .multilineText || ($0.kind == .text && !$0.isPrimaryTitle && !$0.isSubtitle) }),
           case .text(let rawNote) = doc.values[noteField.id] {
            let cleaned = rawNote.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            if !cleaned.isEmpty {
                quote = String(cleaned.prefix(110))
            }
        }
        if quote.isEmpty && !resolvedSubtitle.isEmpty {
            quote = "\(title) — \(resolvedSubtitle)"
        }

        // Unlocked cover image reference + optional WCAG bottom contrast solve
        let coverRef = doc.resolvedCardPreviewMedia(in: col, fields: safeFields) ?? doc.coverMedia(fields: safeFields)
        var coverSHA: String? = nil
        var usesDarkPill = false
        var peakOpacity = 0.56

        if let ref = coverRef, !col.isLocked {
            coverSHA = ref.sha256
            if let cached = contrastCache[ref.sha256] ?? Self.sharedContrastCache.get(ref.sha256) {
                usesDarkPill = cached.darkPill
                peakOpacity = cached.peak
                contrastCache[ref.sha256] = cached
            } else if let mediaVault,
                      let imgBytes = try? mediaVault.loadImageData(
                          for: ref,
                          preferOriginal: false,
                          isLockedDomain: false,
                          decryptionKey: nil
                      ),
                      let src = CGImageSourceCreateWithData(imgBytes as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
                      let cgImg = CGImageSourceCreateThumbnailAtIndex(
                          src,
                          0,
                          [
                              kCGImageSourceCreateThumbnailFromImageAlways: true,
                              kCGImageSourceShouldCacheImmediately: false,
                              kCGImageSourceCreateThumbnailWithTransform: true,
                              kCGImageSourceThumbnailMaxPixelSize: 256
                          ] as CFDictionary
                      ) {
                let spec = GalleryCardContrastAnalyzer.analyze(cgImage: cgImg)
                usesDarkPill = spec.usesDarkPill
                peakOpacity = spec.vignettePeakOpacity
                let entry = (usesDarkPill, peakOpacity)
                contrastCache[ref.sha256] = entry
                Self.sharedContrastCache.set(ref.sha256, value: entry)
            }
        }

        return CurioWidgetItemPreview(
            id: doc.id,
            shortID: doc.shortID,
            title: title,
            subtitle: resolvedSubtitle,
            collectionID: col.id,
            collectionTitle: col.name,
            collectionIconName: col.iconName,
            collectionAccentHex: col.accentHex,
            isPinned: doc.isFavorite,
            updatedAt: doc.updatedAt,
            coverMediaSHA256: coverSHA,
            usesDarkContrastPill: usesDarkPill,
            vignettePeakOpacity: peakOpacity,
            badgeText: badge,
            snippetQuote: quote
        )
    }

    // MARK: - Persistence (`App Group` + Fallback Container + Unlocked `WidgetMedia/` Cache)

    public func referencedUnlockedMediaSHAs() -> Set<String> {
        var shas = Set<String>()
        for col in collections where !col.isPrivacyRedacted {
            for item in col.recentItems {
                if let sha = item.coverMediaSHA256, sha.count == 64 { shas.insert(sha) }
            }
        }
        for item in pinnedItems + galleryItems + rediscoverItems + webClipsItems {
            if let sha = item.coverMediaSHA256, sha.count == 64 { shas.insert(sha) }
        }
        return shas
    }

    /// Immediately scrubs newly-locked (or all protected / app-locked) collection items and metadata from this snapshot in place.
    /// Pass `nil` for `lockedCollectionIDs` when locking all protected vaults, or set `scrubAllCollectionsForAppLock: true` when full-app biometric lock engages.
    public mutating func scrubLockedCollections(
        lockedCollectionIDs: Set<UUID>? = nil,
        scrubAllCollectionsForAppLock: Bool = false,
        useBlindAliases: Bool = CurioPrivacyPolicy.shared.useBlindShortcutAliases,
        now: Date = Date()
    ) {
        let targetIDs: Set<UUID>
        if scrubAllCollectionsForAppLock {
            unlockedProtectedCount = 0
            hasProtectedVaults = true
            targetIDs = Set(collections.map(\.id))
        } else if let lockedCollectionIDs {
            targetIDs = lockedCollectionIDs
            let newlyLockedCount = collections.filter { lockedCollectionIDs.contains($0.id) }.count
            unlockedProtectedCount = max(0, unlockedProtectedCount - max(1, newlyLockedCount))
            if !lockedCollectionIDs.isEmpty {
                hasProtectedVaults = true
            }
        } else {
            unlockedProtectedCount = 0
            targetIDs = Set(collections.filter(\.isPrivacyRedacted).map(\.id))
        }

        let redactedTitle = useBlindAliases ? "Vault" : "Locked Collection"
        collections = collections.enumerated().map { idx, summary in
            guard scrubAllCollectionsForAppLock
                || targetIDs.contains(summary.id)
                || (lockedCollectionIDs == nil && summary.isPrivacyRedacted) else {
                return summary
            }
            let resolvedLabel = useBlindAliases && summary.isPrivacyRedacted
                ? summary.displayTitle
                : (useBlindAliases ? "\(redactedTitle) \(idx + 1)" : "Locked Collection")
            return CurioWidgetCollectionSummary(
                id: summary.id,
                displayTitle: resolvedLabel,
                subtitle: "Protected with biometrics",
                iconName: "lock.fill",
                accentHex: summary.accentHex,
                itemCount: 0,
                formattedItemCount: "Locked",
                primaryRollupLabel: "Status",
                primaryRollupValue: "Locked",
                secondaryRollups: [],
                gaugeProgress: nil,
                recentItems: [],
                isPrivacyRedacted: true,
                trendPoints: [],
                trendDeltaText: "",
                trendIsPositive: true,
                categorySlices: [],
                outlierSummary: nil,
                healthArcs: nil
            )
        }

        if scrubAllCollectionsForAppLock {
            pinnedItems.removeAll()
            galleryItems.removeAll()
            rediscoverItems.removeAll()
            webClipsItems.removeAll()
            webClipsTotalCount = 0
            workspaceHealth = nil
        } else if !targetIDs.isEmpty {
            pinnedItems.removeAll { targetIDs.contains($0.collectionID) }
            galleryItems.removeAll { targetIDs.contains($0.collectionID) }
            rediscoverItems.removeAll { targetIDs.contains($0.collectionID) }
            if targetIDs.contains(WebClipCollectionSpec.collectionID) {
                webClipsItems.removeAll()
                webClipsTotalCount = 0
            } else {
                webClipsItems.removeAll { targetIDs.contains($0.collectionID) }
            }
        }
        generatedAt = now
    }

    /// Loads, scrubs, purges orphaned `WidgetMedia/` thumbnails, and atomically re-saves the shared widget snapshot on vault lock.
    public static func scrubPersistedSnapshotForVaultLock(
        lockedCollectionIDs: Set<UUID>? = nil,
        scrubAllCollectionsForAppLock: Bool = CurioPrivacyPolicy.shared.isAppLockEnabled,
        appGroupIdentifier: String = Self.platformAppGroupIdentifier,
        fallbackDirectoryURL: URL? = nil,
        preferFallbackInTests: Bool = false
    ) {
        guard var snap = load(appGroupIdentifier: appGroupIdentifier, fallbackDirectoryURL: fallbackDirectoryURL) else {
            return
        }
        snap.scrubLockedCollections(
            lockedCollectionIDs: lockedCollectionIDs,
            scrubAllCollectionsForAppLock: scrubAllCollectionsForAppLock || snap.isAppLockEnabled
        )
        purgeUnreferencedWidgetThumbnails(
            allowedSHAs: snap.referencedUnlockedMediaSHAs(),
            appGroupIdentifier: appGroupIdentifier,
            fallbackDirectoryURL: fallbackDirectoryURL,
            preferFallbackInTests: preferFallbackInTests
        )
        try? snap.save(
            appGroupIdentifier: appGroupIdentifier,
            fallbackDirectoryURL: fallbackDirectoryURL,
            preferFallbackInTests: preferFallbackInTests
        )
    }

    /// Persists an authoritative, monotonic external lock request timestamp into shared App Group `UserDefaults` and marker file
    /// so a suspended host app locks live RAM vaults immediately upon foreground resume even when Darwin notifications were coalesced or dropped.
    @discardableResult
    public static func recordExternalVaultLockTimestamp(
        _ timestamp: TimeInterval = Date().timeIntervalSince1970,
        appGroupIdentifier: String = Self.platformAppGroupIdentifier,
        fallbackDirectoryURL: URL? = nil,
        preferFallbackInTests: Bool = false
    ) -> TimeInterval {
        let existing = lastRequestedVaultLockTimestamp(
            appGroupIdentifier: appGroupIdentifier,
            fallbackDirectoryURL: fallbackDirectoryURL,
            preferFallbackInTests: preferFallbackInTests
        )
        let monotonic = (existing > 0 && timestamp <= existing) ? (existing + 0.000_001) : timestamp
        let payload = Data(String(format: "%.6f", monotonic).utf8)

        if !preferFallbackInTests {
            if let suite = UserDefaults(suiteName: appGroupIdentifier) {
                suite.set(monotonic, forKey: Self.lastRequestedVaultLockTimestampDefaultsKey)
            }
            if let groupDir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) {
                try? FileManager.default.createDirectory(at: groupDir, withIntermediateDirectories: true)
                let markerURL = groupDir.appendingPathComponent(Self.externalVaultLockMarkerFileName, isDirectory: false)
                try? payload.write(to: markerURL, options: .atomic)
                markExcludedFromBackup(markerURL)
            }
        }
        if let fallbackDirectoryURL {
            try? FileManager.default.createDirectory(at: fallbackDirectoryURL, withIntermediateDirectories: true)
            let markerURL = fallbackDirectoryURL.appendingPathComponent(Self.externalVaultLockMarkerFileName, isDirectory: false)
            try? payload.write(to: markerURL, options: .atomic)
            markExcludedFromBackup(markerURL)
        }
        return monotonic
    }

    /// Reads the latest monotonic external vault lock request timestamp recorded in the shared App Group container.
    public static func lastRequestedVaultLockTimestamp(
        appGroupIdentifier: String = Self.platformAppGroupIdentifier,
        fallbackDirectoryURL: URL? = nil,
        preferFallbackInTests: Bool = false
    ) -> TimeInterval {
        var latest: TimeInterval = 0
        if !preferFallbackInTests {
            if let suite = UserDefaults(suiteName: appGroupIdentifier) {
                latest = max(latest, suite.double(forKey: Self.lastRequestedVaultLockTimestampDefaultsKey))
            }
            if let groupDir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) {
                let markerURL = groupDir.appendingPathComponent(Self.externalVaultLockMarkerFileName, isDirectory: false)
                if let raw = try? String(contentsOf: markerURL, encoding: .utf8),
                   let parsed = TimeInterval(raw.trimmingCharacters(in: .whitespacesAndNewlines)),
                   parsed.isFinite {
                    latest = max(latest, parsed)
                }
            }
        }
        if let fallbackDirectoryURL {
            let markerURL = fallbackDirectoryURL.appendingPathComponent(Self.externalVaultLockMarkerFileName, isDirectory: false)
            if let raw = try? String(contentsOf: markerURL, encoding: .utf8),
               let parsed = TimeInterval(raw.trimmingCharacters(in: .whitespacesAndNewlines)),
               parsed.isFinite {
                latest = max(latest, parsed)
            }
        }
        return latest
    }

    private static func markExcludedFromBackup(_ url: URL) {
        var mutableURL = url
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try? mutableURL.setResourceValues(resourceValues)
    }

    private static func purgeUnreferencedWidgetThumbnails(
        allowedSHAs: Set<String>,
        appGroupIdentifier: String,
        fallbackDirectoryURL: URL?,
        preferFallbackInTests: Bool
    ) {
        var targetRoots: [URL] = []
        if !preferFallbackInTests,
           let groupDir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) {
            targetRoots.append(groupDir.appendingPathComponent(Self.widgetMediaFolderName, isDirectory: true))
        }
        if let fallbackDirectoryURL {
            targetRoots.append(fallbackDirectoryURL.appendingPathComponent(Self.widgetMediaFolderName, isDirectory: true))
        }
        let fm = FileManager.default
        for mediaDir in targetRoots {
            guard let existing = try? fm.contentsOfDirectory(at: mediaDir, includingPropertiesForKeys: nil) else {
                continue
            }
            for url in existing {
                let prefix = url.lastPathComponent.replacingOccurrences(of: "_w360.jpg", with: "")
                if !allowedSHAs.contains(prefix) {
                    try? fm.removeItem(at: url)
                }
            }
        }
    }

    /// Exports downsampled (`max 360px`) JPEG cover thumbnails for unlocked widget items into `<Container>/WidgetMedia/`
    /// and immediately wipes any unreferenced or newly-locked thumbnail files.
    public func syncWidgetThumbnails(
        from mediaVault: MediaVault,
        appGroupIdentifier: String = Self.platformAppGroupIdentifier,
        fallbackDirectoryURL: URL? = nil,
        preferFallbackInTests: Bool = false
    ) {
        let allowedSHAs = referencedUnlockedMediaSHAs()
        var targetRoots: [URL] = []
        if !preferFallbackInTests,
           let groupDir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) {
            targetRoots.append(groupDir.appendingPathComponent(Self.widgetMediaFolderName, isDirectory: true))
        }
        if let fallbackDirectoryURL {
            targetRoots.append(fallbackDirectoryURL.appendingPathComponent(Self.widgetMediaFolderName, isDirectory: true))
        }
        guard !targetRoots.isEmpty else { return }

        // Build ref lookup for allowed SHAs using lightweight default `.jpg` lookup via plaintext domain only (`decryptionKey: nil`)
        let fm = FileManager.default
        for mediaDir in targetRoots {
            try? fm.createDirectory(at: mediaDir, withIntermediateDirectories: true)
            Self.markExcludedFromBackup(mediaDir)

            // 1. Purge stale / newly-locked thumbnails first
            var existingSHAs = Set<String>()
            if let existing = try? fm.contentsOfDirectory(at: mediaDir, includingPropertiesForKeys: nil) {
                for url in existing {
                    let leaf = url.lastPathComponent
                    let prefix = leaf.replacingOccurrences(of: "_w360.jpg", with: "")
                    if !allowedSHAs.contains(prefix) {
                        try? fm.removeItem(at: url)
                    } else {
                        existingSHAs.insert(prefix)
                    }
                }
            }

            // 2. Write missing downsampled 360px unlocked thumbnails
            for sha in allowedSHAs {
                if existingSHAs.contains(sha) {
                    continue
                }
                let destURL = mediaDir.appendingPathComponent("\(sha)_w360.jpg", isDirectory: false)
                guard !fm.fileExists(atPath: destURL.path) else {
                    continue
                }

                let ref = MediaReference(sha256: sha, fileExtension: "jpg", originalFilename: "thumb.jpg", width: 360, height: 360, byteSize: 0)
                guard let plainBytes = try? mediaVault.loadImageData(
                    for: ref,
                    preferOriginal: false,
                    isLockedDomain: false,
                    decryptionKey: nil
                ),
                !plainBytes.starts(with: MediaVault.encryptedFileMagic),
                let downsampled = Self.downsampleWidgetJPEG(from: plainBytes, maxPixelSize: 360) else {
                    continue
                }
                try? downsampled.write(to: destURL, options: .atomic)
                Self.markExcludedFromBackup(destURL)
            }
        }
    }

    public static func widgetThumbnailURL(
        forSHA256 sha256: String?,
        appGroupIdentifier: String = Self.platformAppGroupIdentifier,
        fallbackDirectoryURL: URL? = nil
    ) -> URL? {
        guard let sha256, sha256.count == 64,
              sha256.allSatisfy({ $0.isHexDigit }) else {
            return nil
        }
        let leaf = "\(sha256)_w360.jpg"
        let fm = FileManager.default
        if let groupDir = fm.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) {
            let candidate = groupDir
                .appendingPathComponent(Self.widgetMediaFolderName, isDirectory: true)
                .appendingPathComponent(leaf, isDirectory: false)
            if fm.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        if let fallbackDirectoryURL {
            let candidate = fallbackDirectoryURL
                .appendingPathComponent(Self.widgetMediaFolderName, isDirectory: true)
                .appendingPathComponent(leaf, isDirectory: false)
            if fm.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        return nil
    }

    private static func downsampleWidgetJPEG(from data: Data, maxPixelSize: Int) -> Data? {
        let srcOpts: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let src = CGImageSourceCreateWithData(data as CFData, srcOpts as CFDictionary) else {
            return nil
        }
        let thumbOpts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgThumb = CGImageSourceCreateThumbnailAtIndex(src, 0, thumbOpts as CFDictionary) else {
            return nil
        }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        let props: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.82]
        CGImageDestinationAddImage(dest, cgThumb, props as CFDictionary)
        guard CGImageDestinationFinalize(dest), out.length > 0 else {
            return nil
        }
        return out as Data
    }

    public func save(
        appGroupIdentifier: String = Self.platformAppGroupIdentifier,
        fallbackDirectoryURL: URL? = nil,
        preferFallbackInTests: Bool = false
    ) throws {
        // Detect unlocked -> locked transitions so any out-of-process snapshot lock mutation also records a monotonic external lock timestamp.
        let existingSnapshot: CurioWidgetSnapshot? = {
            if !preferFallbackInTests {
                return Self.load(appGroupIdentifier: appGroupIdentifier, fallbackDirectoryURL: fallbackDirectoryURL)
            }
            if let fallbackDirectoryURL,
               let raw = try? Data(contentsOf: fallbackDirectoryURL.appendingPathComponent(Self.snapshotFileName)) {
                return try? JSONDecoder().decode(CurioWidgetSnapshot.self, from: raw)
            }
            return nil
        }()
        if let existingSnapshot,
           existingSnapshot.unlockedProtectedCount > 0,
           self.unlockedProtectedCount == 0 {
            Self.recordExternalVaultLockTimestamp(
                appGroupIdentifier: appGroupIdentifier,
                fallbackDirectoryURL: fallbackDirectoryURL,
                preferFallbackInTests: preferFallbackInTests
            )
            NotificationCenter.default.post(name: .curioExternalWidgetLockSnapshotSaved, object: nil)
        }

        let data = try JSONEncoder().encode(self)
        if !preferFallbackInTests,
           let groupDir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) {
            do {
                try FileManager.default.createDirectory(at: groupDir, withIntermediateDirectories: true)
                Self.markExcludedFromBackup(groupDir)
                let fileURL = groupDir.appendingPathComponent(Self.snapshotFileName)
                try data.write(to: fileURL, options: .atomic)
                Self.markExcludedFromBackup(fileURL)
                if let fallbackDirectoryURL {
                    try? FileManager.default.createDirectory(at: fallbackDirectoryURL, withIntermediateDirectories: true)
                    Self.markExcludedFromBackup(fallbackDirectoryURL)
                    let fallbackFileURL = fallbackDirectoryURL.appendingPathComponent(Self.snapshotFileName)
                    try? data.write(to: fallbackFileURL, options: .atomic)
                    Self.markExcludedFromBackup(fallbackFileURL)
                }
                return
            } catch {
                // Unentitled ad-hoc / CI build; fall through to fallbackDirectoryURL
            }
        }
        guard let fallbackDirectoryURL else { return }
        try FileManager.default.createDirectory(at: fallbackDirectoryURL, withIntermediateDirectories: true)
        Self.markExcludedFromBackup(fallbackDirectoryURL)
        let fileURL = fallbackDirectoryURL.appendingPathComponent(Self.snapshotFileName)
        try data.write(to: fileURL, options: .atomic)
        Self.markExcludedFromBackup(fileURL)
    }

    public static func load(
        appGroupIdentifier: String = Self.platformAppGroupIdentifier,
        fallbackDirectoryURL: URL? = nil,
        policy: CurioPrivacyPolicy = .shared
    ) -> CurioWidgetSnapshot? {
        let appLockActive = policy.effectiveIsAppLockEnabled
        if let groupDir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier),
           let data = try? Data(contentsOf: groupDir.appendingPathComponent(Self.snapshotFileName)),
           let decoded = try? JSONDecoder().decode(CurioWidgetSnapshot.self, from: data) {
            return (decoded.isAppLockEnabled || appLockActive) ? decoded.redactedForAppLock() : decoded
        }
        guard let fallbackDirectoryURL,
              let data = try? Data(contentsOf: fallbackDirectoryURL.appendingPathComponent(Self.snapshotFileName)),
              let decoded = try? JSONDecoder().decode(CurioWidgetSnapshot.self, from: data) else {
            return nil
        }
        return (decoded.isAppLockEnabled || appLockActive) ? decoded.redactedForAppLock() : decoded
    }
}
