import CryptoKit
import Foundation

/// Presentation aspect-ratio contract so SwiftUI grids render square albums/icons (`1:1`),
/// theatrical film posters & book covers (`2:3`), and web photos (`4:3`) cleanly without awkward cropping.
public enum ImageAspectRatioStyle: String, Codable, Sendable, Hashable {
    case square = "1x1"
    case portrait2x3 = "2x3"
    case landscape4x3 = "4x3"

    public var numericRatio: Double {
        switch self {
        case .square: return 1.0
        case .portrait2x3: return 2.0 / 3.0
        case .landscape4x3: return 4.0 / 3.0
        }
    }
}

/// Dedicated vertical search tabs (`Music · Film · Books · Logos · Apps · Web`) backed by purpose-built APIs
/// so media covers/logos never rely on noisy general web image search and paid Web API calls only run on the `Web` tab.
public enum WebImageSearchScope: String, CaseIterable, Codable, Sendable, Identifiable {
    case music = "music"
    case film = "film"
    case books = "books"
    case logos = "logos"
    case apps = "apps"
    case web = "web"

    // Backward-compatible static aliases
    public static let appStoreIcons: WebImageSearchScope = .apps
    public static let companyLogos: WebImageSearchScope = .logos
    public static let generalImages: WebImageSearchScope = .web
    public static let braveImages: WebImageSearchScope = .web
    public static let coversAndPosters: WebImageSearchScope = .film
    public static let photosAndCovers: WebImageSearchScope = .web
    public static let all: WebImageSearchScope = .logos

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .music: return "Music"
        case .film: return "Film"
        case .books: return "Books"
        case .logos: return "Logos"
        case .apps: return "Apps"
        case .web: return "Web"
        }
    }

    /// Explicit UI label for tabs, popovers, and menus.
    public var pickerLabel: String {
        displayName
    }

    public var shortLabel: String { pickerLabel }

    public var symbolName: String {
        switch self {
        case .music: return "opticaldisc"
        case .film: return "film"
        case .books: return "book.closed"
        case .logos: return "building.2"
        case .apps: return "app.badge"
        case .web: return "globe"
        }
    }

    public var preferredAspectStyle: ImageAspectRatioStyle {
        switch self {
        case .music, .logos, .apps:
            return .square
        case .film, .books:
            return .portrait2x3
        case .web:
            return .landscape4x3
        }
    }

    public var placeholderPrompt: String {
        switch self {
        case .music:
            return "Search albums or artists (1000×1000 iTunes & Cover Art Archive)…"
        case .film:
            return "Search movies or TV posters (TMDB & IMDb 2:3 theatrical art)…"
        case .books:
            return "Search book titles, authors, or ISBNs (Open Library & Books)…"
        case .logos:
            return "Search company or domain (Brandfetch, Logo.dev & Touch Icons)…"
        case .apps:
            return "Search iOS & Mac App Store icons (e.g. Notion, Procreate)…"
        case .web:
            return "Search Web Images (products, photography, artwork)…"
        }
    }

    public var catalogSummary: String {
        switch self {
        case .music:
            return "Albums & 1000×1000 sleeve art"
        case .film:
            return "Movie & TV 2:3 posters"
        case .books:
            return "Book covers & author photos"
        case .logos:
            return "Brand icons & wordmarks"
        case .apps:
            return "iOS & Mac App Store icons"
        case .web:
            return "Web photos & artwork"
        }
    }

    /// Infers the dedicated vertical tab best suited to a field and collection so users land directly on the right media catalog.
    public static func inferredDefault(
        fieldName: String,
        collectionCategory: CatalogCategory? = nil,
        collectionName: String = "",
        autoFillEnabled: Bool = false
    ) -> WebImageSearchScope {
        let lowerField = fieldName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let lowerCol = collectionName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if lowerField.contains("app icon") || lowerField == "app" || lowerCol.contains("app") {
            return .apps
        }
        if lowerField.contains("logo") || lowerField.contains("brand") || lowerCol.contains("subscription") || lowerCol.contains("company") {
            return .logos
        }
        if lowerField.contains("album") || lowerField.contains("sleeve") || lowerCol.contains("vinyl") || lowerCol.contains("music") {
            return .music
        }
        if lowerField.contains("poster") || lowerCol.contains("movie") || lowerCol.contains("film") || lowerCol.contains("imdb") || lowerCol.contains("tv") {
            return .film
        }
        if lowerField.contains("book") || lowerField.contains("jacket") || lowerCol.contains("book") || lowerCol.contains("library") || lowerCol.contains("read") {
            return .books
        }
        if let cat = collectionCategory, autoFillEnabled {
            switch cat {
            case .books:
                return .books
            case .moviesAndTV, .videoGames:
                return .film
            case .musicAndVinyl:
                return .music
            case .generalWiki, .customREST:
                break
            }
        }
        if lowerField.contains("cover") || lowerField.contains("box art") {
            if let cat = collectionCategory {
                switch cat {
                case .books: return .books
                case .musicAndVinyl: return .music
                case .moviesAndTV, .videoGames: return .film
                case .generalWiki, .customREST: return .books
                }
            }
            return .books
        }
        if lowerField.contains("icon") {
            return .logos
        }
        if lowerField.contains("photo") || lowerField.contains("picture") || lowerField.contains("receipt") || lowerField.contains("snapshot") {
            return .web
        }
        return .logos
    }
}

public typealias SearchCategory = WebImageSearchScope

/// Unified multi-source image result rendered consistently across `LazyVGrid` while preserving native aspect ratios
/// (`1:1` for albums/apps/logos, `2:3` for theatrical posters & book covers, `4:3` for web photography).
public struct WebImageCandidate: Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var subtitle: String
    public var sourceName: String
    public var previewURL: URL
    public var downloadURL: URL
    public var placeholderURL: URL?
    public var fallbackURLs: [URL]
    public var aspectStyle: ImageAspectRatioStyle
    public var isLogo: Bool
    public var badgeLabel: String?
    public var attributionURL: String?

    public var thumbnailURL: URL { previewURL }
    public var fullResURL: URL { downloadURL }

    public init(
        id: String = UUID().uuidString,
        title: String,
        subtitle: String = "",
        sourceName: String,
        previewURL: URL,
        downloadURL: URL,
        placeholderURL: URL? = nil,
        fallbackURLs: [URL] = [],
        aspectStyle: ImageAspectRatioStyle = .square,
        isLogo: Bool = false,
        badgeLabel: String? = nil,
        attributionURL: String? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.sourceName = sourceName
        self.previewURL = previewURL
        self.downloadURL = downloadURL
        self.placeholderURL = placeholderURL
        self.fallbackURLs = fallbackURLs
        self.aspectStyle = aspectStyle
        self.isLogo = isLogo
        self.badgeLabel = badgeLabel ?? (isLogo ? "Logo" : nil)
        self.attributionURL = attributionURL
    }
}

public typealias UnifiedImageResult = WebImageCandidate

public struct WebImageSearchOutcome: Sendable {
    public let candidates: [WebImageCandidate]
    public let usedBraveEngine: Bool
    public let needsBraveKeyNotice: Bool

    public init(
        candidates: [WebImageCandidate],
        usedBraveEngine: Bool = false,
        needsBraveKeyNotice: Bool = false
    ) {
        self.candidates = candidates
        self.usedBraveEngine = usedBraveEngine
        self.needsBraveKeyNotice = needsBraveKeyNotice
    }
}

public enum BraveImageSearchError: LocalizedError, Sendable, Equatable {
    case invalidAPIKey(Int)
    case rateLimited
    case proxyNotConfigured
    case upstreamHTTP(Int)

    public var errorDescription: String? {
        switch self {
        case .invalidAPIKey(let status):
            return "Web image search service returned HTTP \(status). Please try again shortly."
        case .rateLimited:
            return "Web image search rate limit reached (HTTP 429). Please try again shortly."
        case .proxyNotConfigured:
            return "Web Image Search is temporarily unavailable. Please try again shortly."
        case .upstreamHTTP(let status):
            return "Web image search returned HTTP \(status)."
        }
    }
}

/// Multi-source vertical image discovery engine:
/// - **Music**: Apple iTunes Search API (`1000x1000bb` uncompressed square covers) + Cover Art Archive
/// - **Film**: TMDB (`2:3` theatrical/textless posters, `16:9` backdrops & PNG title logos via Keychain key or Worker proxy) + IMDb `2:3` posters
/// - **Books**: Open Library Covers (`-L.jpg`) & Author Photos + Google Books + Apple Books (`1000x1000bb`)
/// - **Logos**: Brandfetch (`512px` light/dark mode icons & wordmarks) + Logo.dev (`pk_...`) + Direct Touch Icons & Wikimedia Vector PNGs
/// - **Apps**: iOS/iPadOS & macOS App Store (`1000x1000bb` / `512px` official app icons)
/// - **Web**: Brave Search Image API (`safesearch=strict`, queried ONLY when `Web` tab is selected) + Wikimedia/LOC fallback
///
/// Every outbound request routes through `NetworkBoundaryGuard.secureFetch` so Offline Mode blocks prior to DNS,
/// SSRF private/loopback/metadata IPs are rejected, and all activity is auditable in the Outbound Request Log.
public struct WebImageDiscoveryService: Sendable {
    private let cipher: SecretFieldCipher
    private let policy: CurioPrivacyPolicy

    public init(
        cipher: SecretFieldCipher = SecretFieldCipher(),
        policy: CurioPrivacyPolicy = .shared
    ) {
        self.cipher = cipher
        self.policy = policy
    }

    /// Official Curio Cloudflare Worker base URL for rate-limited & edge-cached Web Image Search (`/web/images`).
    public static let defaultWorkerProxyBaseURL = URL(string: "https://curiodb.app")!
    /// Live Cloudflare `.workers.dev` deployment URL used automatically if `curiodb.app` custom domain DNS is not active yet.
    public static let fallbackWorkerProxyBaseURL = URL(string: "https://curio-web-images.curiodb.workers.dev")!

    /// True when an explicit custom Brave Search token or custom Cloudflare Worker proxy URL is stored in Keychain.
    public var hasCustomBraveCredential: Bool {
        let key = Self.sanitizeBraveSubscriptionToken(cipher.loadAPIKey(for: .braveSearch))
        let proxy = Self.normalizedWorkerProxyBaseURL(cipher.loadAPIKey(for: .catalogProxyBaseURL))
        return key != nil || proxy != nil
    }

    /// Resolves a direct Brave Search `X-Subscription-Token` from Keychain (`api.brave.key`) or process environment.
    public var resolvedDirectBraveAPIKey: String? {
        if let keychainKey = Self.sanitizeBraveSubscriptionToken(cipher.loadAPIKey(for: .braveSearch)) {
            return keychainKey
        }
        let env = ProcessInfo.processInfo.environment
        return Self.sanitizeBraveSubscriptionToken(
            env["BRAVE_SEARCH_API_KEY"] ?? env["CURIO_BRAVE_API_KEY"]
        )
    }

    /// True whenever Web Image Search has a configured endpoint (custom BYOK key, custom Worker URL, or official Worker + zero-key fallback).
    public var isBraveConfigured: Bool {
        hasCustomBraveCredential || resolvedDirectBraveAPIKey != nil || Self.defaultWorkerProxyBaseURL.scheme == "https"
    }

    /// Normalizes a user-pasted Brave Search subscription token, stripping whitespace and accidental `Bearer ` prefixes.
    public static func sanitizeBraveSubscriptionToken(_ raw: String?) -> String? {
        guard var trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        if trimmed.lowercased().hasPrefix("bearer ") {
            trimmed = String(trimmed.dropFirst(7)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Backward-compatible convenience overload.
    public func searchImages(
        query: String,
        preferLogos: Bool = true
    ) async throws -> [WebImageCandidate] {
        try await searchImages(
            query: query,
            scope: preferLogos ? .logos : .web,
            prefersDarkTheme: false
        )
    }

    /// Executes a dedicated vertical search strictly for the selected `WebImageSearchScope`.
    public func searchImages(
        query: String,
        scope: WebImageSearchScope,
        prefersDarkTheme: Bool = false
    ) async throws -> [WebImageCandidate] {
        try await searchImagesDetailed(
            query: query,
            scope: scope,
            prefersDarkTheme: prefersDarkTheme
        ).candidates
    }

    /// Executes a dedicated vertical search and reports whether the `Brave` scope used live Brave Search or zero-key fallback.
    public func searchImagesDetailed(
        query: String,
        scope: WebImageSearchScope,
        prefersDarkTheme: Bool = false
    ) async throws -> WebImageSearchOutcome {
        if policy.isOfflineModeEnabled {
            policy.recordOutboundAttempt(
                host: "web-image-discovery",
                method: "GET",
                outcome: "Blocked (Offline Mode)",
                wasBlocked: true
            )
            throw CurioSecurityError.offlineModeActive
        }

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return WebImageSearchOutcome(candidates: [])
        }

        var directFirst: [WebImageCandidate] = []
        if let directCandidate = Self.directImageURLCandidate(from: trimmed, defaultAspect: scope.preferredAspectStyle) {
            directFirst.append(directCandidate)
        }

        let fetched: [WebImageCandidate]
        var usedBrave = false
        var needsBraveNotice = false

        switch scope {
        case .music:
            fetched = try await searchMusicArtwork(query: trimmed)
        case .film:
            fetched = try await searchFilmArtwork(query: trimmed)
        case .books:
            fetched = try await searchBookCovers(query: trimmed)
        case .logos:
            fetched = try await searchBrandLogos(query: trimmed, prefersDarkTheme: prefersDarkTheme)
        case .apps:
            fetched = try await searchAppStoreIcons(query: trimmed)
        case .web:
            let webOutcome = try await searchGeneralWebImages(query: trimmed)
            fetched = webOutcome.candidates
            usedBrave = webOutcome.usedBraveEngine
            needsBraveNotice = webOutcome.needsBraveKeyNotice
        }

        return WebImageSearchOutcome(
            candidates: Self.deduplicateCandidates(directFirst + fetched, limit: 36),
            usedBraveEngine: usedBrave,
            needsBraveKeyNotice: needsBraveNotice
        )
    }

    /// Downloads `candidate.downloadURL` (falling back to `previewURL` and `fallbackURLs`) via `NetworkBoundaryGuard.secureFetch`
    /// and ingests it into `MediaVault` (stripping EXIF/GPS metadata and encrypting on disk when `encryptionKey != nil`).
    public func downloadAndIngest(
        _ candidate: WebImageCandidate,
        into vault: MediaVault,
        encryptionKey: SymmetricKey? = nil
    ) async throws -> MediaReference {
        try Task.checkCancellation()
        if policy.isOfflineModeEnabled {
            policy.recordOutboundAttempt(
                host: candidate.downloadURL.host?.lowercased() ?? "web-image-download",
                method: "GET",
                outcome: "Blocked (Offline Mode)",
                wasBlocked: true
            )
            throw CurioSecurityError.offlineModeActive
        }

        var orderedURLs: [URL] = [candidate.downloadURL]
        if candidate.previewURL != candidate.downloadURL {
            orderedURLs.append(candidate.previewURL)
        }
        for fb in candidate.fallbackURLs where !orderedURLs.contains(fb) {
            orderedURLs.append(fb)
        }

        var lastError: Error = CurioSecurityError.invalidImagePayload
        for targetURL in orderedURLs {
            try Task.checkCancellation()
            do {
                var req = URLRequest(url: targetURL)
                req.timeoutInterval = 10
                req.setValue("Curio/2.8 (https://curiodb.app; Apple Native Collection Database)", forHTTPHeaderField: "User-Agent")
                req.setValue("image/png,image/jpeg,image/webp,image/*;q=0.9,*/*;q=0.5", forHTTPHeaderField: "Accept")
                let (data, http) = try await NetworkBoundaryGuard.secureFetch(request: req, policy: policy, timeoutInterval: 10)
                try Task.checkCancellation()
                guard (200..<300).contains(http.statusCode) else {
                    throw CurioSecurityError.unsafeURL("Image HTTP \(http.statusCode)")
                }
                let filenameHint = targetURL.lastPathComponent.isEmpty ? "media-artwork.png" : targetURL.lastPathComponent
                let ref = try vault.ingestImageData(
                    data,
                    originalFilename: filenameHint,
                    encryptionKeyForLockedCollection: encryptionKey
                )
                if ref.width < 8 || ref.height < 8 {
                    try? vault.deleteUnreferencedMedia(ref)
                    throw CurioSecurityError.invalidImagePayload
                }
                return ref
            } catch is CancellationError {
                throw CancellationError()
            } catch let urlErr as URLError where urlErr.code == .cancelled {
                throw CancellationError()
            } catch let secErr as CurioSecurityError where secErr == .offlineModeActive {
                throw secErr
            } catch {
                if Task.isCancelled {
                    throw CancellationError()
                }
                lastError = error
            }
        }
        throw lastError
    }

    // MARK: - 1. Music Tab (`1:1` High-Res 1000×1000 iTunes Album Art + Cover Art Archive)

    private func searchMusicArtwork(query: String) async throws -> [WebImageCandidate] {
        let allowApple = policy.isProviderEnabled(.appleITunes)
        let allowMB = policy.isProviderEnabled(.musicBrainz)
        guard allowApple || allowMB else {
            throw CurioSecurityError.providerDisabled(CatalogProviderID.appleITunes.displayName)
        }
        let policyRef = self.policy

        async let appleAlbums: [WebImageCandidate] = allowApple ? ((try? await Self.fetchITunesArtwork(
            query: query,
            media: "music",
            entity: "album",
            limit: 24,
            sourceLabel: "Apple Music",
            badgeLabel: "1000×1000",
            aspectStyle: .square,
            isLogo: false,
            upgradeSize: 1000,
            policy: policyRef
        )) ?? []) : []

        async let caaAlbums: [WebImageCandidate] = allowMB ? ((try? await Self.fetchCoverArtArchiveAlbums(
            query: query,
            limit: 8,
            policy: policyRef
        )) ?? []) : []

        let (a, b) = await (appleAlbums, caaAlbums)
        return a + b
    }

    private static func fetchCoverArtArchiveAlbums(
        query: String,
        limit: Int,
        policy: CurioPrivacyPolicy
    ) async throws -> [WebImageCandidate] {
        var comps = URLComponents(string: "https://musicbrainz.org/ws/2/release")!
        comps.queryItems = [
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "fmt", value: "json"),
            URLQueryItem(name: "limit", value: String(limit))
        ]
        guard let url = comps.url else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 7
        req.setValue("Curio/2.8 (https://curiodb.app)", forHTTPHeaderField: "User-Agent")

        let data = try await fetchValidatedImageCatalogJSON(request: req, providerName: "MusicBrainz", policy: policy, timeoutInterval: 7)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let releases = root["releases"] as? [[String: Any]] else {
            return []
        }

        return releases.compactMap { rel in
            guard let id = rel["id"] as? String,
                  let title = rel["title"] as? String,
                  let previewURL = URL(string: "https://coverartarchive.org/release/\(id)/front-250"),
                  let downloadURL = URL(string: "https://coverartarchive.org/release/\(id)/front-1200"),
                  let fallback500 = URL(string: "https://coverartarchive.org/release/\(id)/front-500") else {
                return nil
            }
            let artist = (rel["artist-credit"] as? [[String: Any]])?.compactMap { $0["name"] as? String }.joined(separator: ", ") ?? ""
            return WebImageCandidate(
                id: "caa-\(id)",
                title: title,
                subtitle: artist,
                sourceName: "Cover Art Archive",
                previewURL: previewURL,
                downloadURL: downloadURL,
                fallbackURLs: [fallback500],
                aspectStyle: .square,
                isLogo: false,
                badgeLabel: "Sleeve",
                attributionURL: "https://musicbrainz.org/release/\(id)"
            )
        }
    }

    // MARK: - 2. Film Tab (`2:3` TMDB Posters / Textless Art / Title Logos + IMDb Fallback)

    private func searchFilmArtwork(query: String) async throws -> [WebImageCandidate] {
        let allowTMDB = policy.isProviderEnabled(.tmdb)
        let allowIMDb = policy.isProviderEnabled(.imdb)
        guard allowTMDB || allowIMDb else {
            throw CurioSecurityError.providerDisabled(CatalogProviderID.tmdb.displayName)
        }

        let tmdbKey = cipher.loadAPIKey(for: .tmdb)
        let workerProxy = Self.normalizedWorkerProxyBaseURL(cipher.loadAPIKey(for: .catalogProxyBaseURL))

        var results: [WebImageCandidate] = []
        if allowTMDB, (tmdbKey != nil || workerProxy != nil) {
            if let tmdbItems = try? await Self.fetchTMDBArtwork(
                query: query,
                tokenOrKey: tmdbKey,
                workerProxyBaseURL: workerProxy,
                workerBearerToken: cipher.loadWorkerAuthBearerToken(),
                policy: policy
            ), !tmdbItems.isEmpty {
                results.append(contentsOf: tmdbItems)
            }
        }

        if allowIMDb && results.count < 18 {
            let imdbItems = (try? await Self.fetchIMDbPosters(query: query, limit: 16, policy: policy)) ?? []
            results.append(contentsOf: imdbItems)
        }

        return results
    }

    /// Parses TMDB `/3/search/multi` JSON into `2:3` theatrical posters, actor headshots, and `16:9` backdrops.
    public static func parseTMDBMultiArtworkData(_ data: Data) throws -> (candidates: [WebImageCandidate], topMovieID: Int?, topTVID: Int?) {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = root["results"] as? [[String: Any]] else {
            return ([], nil, nil)
        }

        var posters: [WebImageCandidate] = []
        var extras: [WebImageCandidate] = []
        var topMovieID: Int?
        var topTVID: Int?

        for r in results.prefix(16) {
            let mediaType = ((r["media_type"] as? String) ?? "movie").lowercased()
            let title = (r["title"] as? String) ?? (r["name"] as? String) ?? ""
            guard !title.isEmpty else { continue }
            let rawID = (r["id"] as? Int) ?? title.hashValue
            let dateStr = (r["release_date"] as? String) ?? (r["first_air_date"] as? String) ?? ""
            let yearStr = String(dateStr.prefix(4))

            if mediaType == "movie", topMovieID == nil, let mid = r["id"] as? Int {
                topMovieID = mid
            } else if mediaType == "tv", topTVID == nil, let tid = r["id"] as? Int {
                topTVID = tid
            }

            if let posterPath = r["poster_path"] as? String,
               let thumb = URL(string: "https://image.tmdb.org/t/p/w342\(posterPath)"),
               let full = URL(string: "https://image.tmdb.org/t/p/w1280\(posterPath)"),
               let w780 = URL(string: "https://image.tmdb.org/t/p/w780\(posterPath)") {
                let kindLabel = mediaType == "tv" ? "TV Poster" : "Poster"
                posters.append(
                    WebImageCandidate(
                        id: "tmdb-poster-\(mediaType)-\(rawID)",
                        title: title,
                        subtitle: yearStr,
                        sourceName: "TMDB",
                        previewURL: thumb,
                        downloadURL: full,
                        fallbackURLs: [w780],
                        aspectStyle: .portrait2x3,
                        isLogo: false,
                        badgeLabel: kindLabel,
                        attributionURL: "https://www.themoviedb.org/\(mediaType == "tv" ? "tv" : "movie")/\(rawID)"
                    )
                )
            } else if mediaType == "person",
                      let profilePath = r["profile_path"] as? String,
                      let thumb = URL(string: "https://image.tmdb.org/t/p/w342\(profilePath)"),
                      let full = URL(string: "https://image.tmdb.org/t/p/h632\(profilePath)") {
                posters.append(
                    WebImageCandidate(
                        id: "tmdb-person-\(rawID)",
                        title: title,
                        subtitle: "Headshot",
                        sourceName: "TMDB",
                        previewURL: thumb,
                        downloadURL: full,
                        aspectStyle: .portrait2x3,
                        isLogo: false,
                        badgeLabel: "Cast"
                    )
                )
            }

            if let backdropPath = r["backdrop_path"] as? String,
               let thumb = URL(string: "https://image.tmdb.org/t/p/w500\(backdropPath)"),
               let full = URL(string: "https://image.tmdb.org/t/p/w1280\(backdropPath)") {
                extras.append(
                    WebImageCandidate(
                        id: "tmdb-backdrop-\(mediaType)-\(rawID)",
                        title: title,
                        subtitle: [yearStr, "16:9 Still"].filter { !$0.isEmpty }.joined(separator: " • "),
                        sourceName: "TMDB",
                        previewURL: thumb,
                        downloadURL: full,
                        aspectStyle: .landscape4x3,
                        isLogo: false,
                        badgeLabel: "Backdrop"
                    )
                )
            }
        }

        return (posters + extras.prefix(4), topMovieID, topTVID)
    }

    private static func fetchTMDBArtwork(
        query: String,
        tokenOrKey: String?,
        workerProxyBaseURL: URL?,
        workerBearerToken: String? = nil,
        policy: CurioPrivacyPolicy
    ) async throws -> [WebImageCandidate] {
        let searchReq: URLRequest = try {
            if let proxy = workerProxyBaseURL, (tokenOrKey == nil || tokenOrKey?.isEmpty == true) {
                var comps = URLComponents(url: proxy.appendingPathComponent("tmdb/search"), resolvingAgainstBaseURL: false)!
                comps.queryItems = [URLQueryItem(name: "query", value: query)]
                guard let u = comps.url else { throw CurioSecurityError.unsafeURL("Invalid TMDB proxy URL.") }
                var r = URLRequest(url: u)
                r.setValue("application/json", forHTTPHeaderField: "Accept")
                r.setValue("1", forHTTPHeaderField: "X-Curio-Client")
                if let rawBearer = workerBearerToken?.trimmingCharacters(in: .whitespacesAndNewlines), !rawBearer.isEmpty {
                    let clean = rawBearer.lowercased().hasPrefix("bearer ")
                        ? String(rawBearer.dropFirst(7)).trimmingCharacters(in: .whitespacesAndNewlines)
                        : rawBearer
                    if !clean.isEmpty {
                        r.setValue("Bearer \(clean)", forHTTPHeaderField: "Authorization")
                    }
                }
                return r
            }
            guard let key = tokenOrKey, !key.isEmpty else {
                throw CurioSecurityError.providerDisabled("TMDB")
            }
            var comps = URLComponents(string: "https://api.themoviedb.org/3/search/multi")!
            var qItems = [URLQueryItem(name: "query", value: query)]
            let isBearer = key.count > 45
            if !isBearer {
                qItems.append(URLQueryItem(name: "api_key", value: key))
            }
            comps.queryItems = qItems
            guard let u = comps.url else { throw CurioSecurityError.unsafeURL("Invalid TMDB URL.") }
            var req = URLRequest(url: u)
            if isBearer {
                req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            }
            return req
        }()

        let data = try await fetchValidatedImageCatalogJSON(request: searchReq, providerName: "TMDB", policy: policy, timeoutInterval: 8)
        let parsed = try parseTMDBMultiArtworkData(data)
        var combined = parsed.candidates

        // Also fetch textless posters & transparent PNG title logos for the top film/show when direct TMDB key is available
        if let key = tokenOrKey, !key.isEmpty {
            let targetMedia: (kind: String, id: Int)? = parsed.topMovieID.map { ("movie", $0) } ?? parsed.topTVID.map { ("tv", $0) }
            if let targetMedia {
                var imgComps = URLComponents(string: "https://api.themoviedb.org/3/\(targetMedia.kind)/\(targetMedia.id)/images")!
                var items = [URLQueryItem(name: "include_image_language", value: "en,null")]
                let isBearer = key.count > 45
                if !isBearer {
                    items.append(URLQueryItem(name: "api_key", value: key))
                }
                imgComps.queryItems = items
                if let imgURL = imgComps.url {
                    var req = URLRequest(url: imgURL)
                    if isBearer {
                        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
                    }
                    if let (imgData, _) = try? await NetworkBoundaryGuard.secureFetch(request: req, policy: policy, timeoutInterval: 6),
                       let imgRoot = (try? JSONSerialization.jsonObject(with: imgData)) as? [String: Any] {
                        // Textless 2:3 posters (`iso_639_1 == nil`)
                        if let posterArr = imgRoot["posters"] as? [[String: Any]] {
                            let textless = posterArr.filter { $0["iso_639_1"] is NSNull || $0["iso_639_1"] == nil }.prefix(3)
                            for (idx, p) in textless.enumerated() {
                                if let fp = p["file_path"] as? String,
                                   let thumb = URL(string: "https://image.tmdb.org/t/p/w342\(fp)"),
                                   let full = URL(string: "https://image.tmdb.org/t/p/w1280\(fp)") {
                                    combined.insert(
                                        WebImageCandidate(
                                            id: "tmdb-textless-\(targetMedia.id)-\(idx)",
                                            title: query,
                                            subtitle: "Textless 2:3 Poster",
                                            sourceName: "TMDB",
                                            previewURL: thumb,
                                            downloadURL: full,
                                            aspectStyle: .portrait2x3,
                                            isLogo: false,
                                            badgeLabel: "Textless"
                                        ),
                                        at: min(1 + idx, combined.count)
                                    )
                                }
                            }
                        }
                        // Transparent PNG movie title logos
                        if let logoArr = imgRoot["logos"] as? [[String: Any]] {
                            for (idx, lg) in logoArr.prefix(2).enumerated() {
                                if let fp = lg["file_path"] as? String,
                                   !fp.lowercased().hasSuffix(".svg"),
                                   let thumb = URL(string: "https://image.tmdb.org/t/p/w500\(fp)"),
                                   let full = URL(string: "https://image.tmdb.org/t/p/original\(fp)") {
                                    combined.append(
                                        WebImageCandidate(
                                            id: "tmdb-titlelogo-\(targetMedia.id)-\(idx)",
                                            title: query,
                                            subtitle: "Transparent Title Logo",
                                            sourceName: "TMDB",
                                            previewURL: thumb,
                                            downloadURL: full,
                                            aspectStyle: .square,
                                            isLogo: true,
                                            badgeLabel: "Title Logo"
                                        )
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }

        return combined
    }

    // MARK: - 3. Books Tab (`2:3` Open Library Covers & Author Photos + Google Books + Apple Books 1000×1000)

    private func searchBookCovers(query: String) async throws -> [WebImageCandidate] {
        let allowOL = policy.isProviderEnabled(.openLibrary)
        let allowGB = policy.isProviderEnabled(.googleBooks)
        let allowAB = policy.isProviderEnabled(.appleITunes)
        guard allowOL || allowGB || allowAB else {
            throw CurioSecurityError.providerDisabled(CatalogProviderID.openLibrary.displayName)
        }

        let gKey = cipher.loadAPIKey(for: .googleBooks)
        let policyRef = self.policy

        async let olCovers: [WebImageCandidate] = allowOL ? ((try? await Self.fetchOpenLibraryCoversAndAuthors(
            query: query,
            limit: 14,
            policy: policyRef
        )) ?? []) : []

        async let gbCovers: [WebImageCandidate] = allowGB ? ((try? await Self.fetchGoogleBooksCovers(
            query: query,
            apiKey: gKey,
            limit: 8,
            policy: policyRef
        )) ?? []) : []

        async let abCovers: [WebImageCandidate] = allowAB ? ((try? await Self.fetchITunesArtwork(
            query: query,
            media: "ebook",
            entity: "ebook",
            limit: 10,
            sourceLabel: "Apple Books",
            badgeLabel: "Book Cover",
            aspectStyle: .portrait2x3,
            isLogo: false,
            upgradeSize: 1000,
            policy: policyRef
        )) ?? []) : []

        let (ol, gb, ab) = await (olCovers, gbCovers, abCovers)
        return ol + gb + ab
    }

    private static func fetchOpenLibraryCoversAndAuthors(
        query: String,
        limit: Int,
        policy: CurioPrivacyPolicy
    ) async throws -> [WebImageCandidate] {
        var comps = URLComponents(string: "https://openlibrary.org/search.json")!
        comps.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "limit", value: String(limit + 4)),
            URLQueryItem(name: "fields", value: "key,title,author_name,author_key,first_publish_year,cover_i")
        ]
        guard let url = comps.url else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 7
        req.setValue("Curio/2.8 (https://curiodb.app; Native Collection Manager)", forHTTPHeaderField: "User-Agent")

        let data = try await fetchValidatedImageCatalogJSON(request: req, providerName: "OpenLibrary", policy: policy, timeoutInterval: 7)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let docs = root["docs"] as? [[String: Any]] else {
            return []
        }

        var covers: [WebImageCandidate] = []
        var authorPhotos: [WebImageCandidate] = []
        var seenAuthors: Set<String> = []

        for doc in docs {
            let title = (doc["title"] as? String) ?? ""
            let authorName = (doc["author_name"] as? [String])?.first ?? ""
            let year = (doc["first_publish_year"] as? Int).map(String.init) ?? ""

            if !title.isEmpty,
               let coverID = doc["cover_i"] as? Int,
               let downloadURL = URL(string: "https://covers.openlibrary.org/b/id/\(coverID)-L.jpg?default=false"),
               let previewURL = URL(string: "https://covers.openlibrary.org/b/id/\(coverID)-M.jpg?default=false") {
                let sub = [authorName, year].filter { !$0.isEmpty }.joined(separator: " • ")
                covers.append(
                    WebImageCandidate(
                        id: "openlibrary-cover-\(coverID)",
                        title: title,
                        subtitle: sub,
                        sourceName: "Open Library",
                        previewURL: previewURL,
                        downloadURL: downloadURL,
                        aspectStyle: .portrait2x3,
                        isLogo: false,
                        badgeLabel: "Book Cover"
                    )
                )
            }

            if authorPhotos.count < 2,
               let authorKeys = doc["author_key"] as? [String],
               let firstAuthorKey = authorKeys.first,
               !firstAuthorKey.isEmpty,
               !seenAuthors.contains(firstAuthorKey),
               !authorName.isEmpty,
               let authorThumb = URL(string: "https://covers.openlibrary.org/a/olid/\(firstAuthorKey)-M.jpg?default=false"),
               let authorFull = URL(string: "https://covers.openlibrary.org/a/olid/\(firstAuthorKey)-L.jpg?default=false") {
                seenAuthors.insert(firstAuthorKey)
                authorPhotos.append(
                    WebImageCandidate(
                        id: "openlibrary-author-\(firstAuthorKey)",
                        title: authorName,
                        subtitle: "Author Portrait",
                        sourceName: "Open Library",
                        previewURL: authorThumb,
                        downloadURL: authorFull,
                        aspectStyle: .portrait2x3,
                        isLogo: false,
                        badgeLabel: "Author"
                    )
                )
            }
        }

        return Array(covers.prefix(limit)) + authorPhotos
    }

    private static func fetchGoogleBooksCovers(
        query: String,
        apiKey: String?,
        limit: Int,
        policy: CurioPrivacyPolicy
    ) async throws -> [WebImageCandidate] {
        var comps = URLComponents(string: "https://www.googleapis.com/books/v1/volumes")!
        var items = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "maxResults", value: String(limit))
        ]
        if let apiKey, !apiKey.isEmpty {
            items.append(URLQueryItem(name: "key", value: apiKey))
        }
        comps.queryItems = items
        guard let url = comps.url else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 5
        req.setValue("Curio/2.8 (https://curiodb.app; Native Collection Manager)", forHTTPHeaderField: "User-Agent")

        let (data, http) = try await NetworkBoundaryGuard.secureFetch(request: req, policy: policy, timeoutInterval: 5)
        guard (200..<300).contains(http.statusCode),
              let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let volumes = root["items"] as? [[String: Any]] else {
            return []
        }

        return volumes.compactMap { vol in
            guard let info = vol["volumeInfo"] as? [String: Any],
                  let title = info["title"] as? String,
                  let links = info["imageLinks"] as? [String: Any] else {
                return nil
            }
            let rawThumb = ((links["thumbnail"] as? String) ?? (links["smallThumbnail"] as? String) ?? "")
                .replacingOccurrences(of: "http://", with: "https://")
                .replacingOccurrences(of: "&edge=curl", with: "")
            guard rawThumb.hasPrefix("https://"), let thumbURL = URL(string: rawThumb) else {
                return nil
            }
            let hiResStr = rawThumb.replacingOccurrences(of: "zoom=1", with: "zoom=2")
            let fullURL = URL(string: hiResStr) ?? thumbURL
            let author = (info["authors"] as? [String])?.first ?? ""
            let vid = (vol["id"] as? String) ?? UUID().uuidString
            return WebImageCandidate(
                id: "gbooks-\(vid)",
                title: title,
                subtitle: author,
                sourceName: "Google Books",
                previewURL: thumbURL,
                downloadURL: fullURL,
                fallbackURLs: fullURL == thumbURL ? [] : [thumbURL],
                aspectStyle: .portrait2x3,
                isLogo: false,
                badgeLabel: "Book Cover"
            )
        }
    }

    // MARK: - 4. Logos Tab (`1:1` Brandfetch Light/Dark Variants + Logo.dev + Touch Icons + Wikimedia Vector PNGs)

    /// Builds publishable Brandfetch or Logo.dev CDN URLs honoring Dark/Light UI appearance (`/theme/dark` vs `/theme/light`).
    public static func makeBrandCDNLogoCandidates(
        brandName: String,
        domain: String,
        publishableKey: String?,
        prefersDarkTheme: Bool
    ) -> [WebImageCandidate] {
        let cleanKey = (publishableKey ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanKey.isEmpty else { return [] }
        let themeSlug = prefersDarkTheme ? "dark" : "light"

        // Logo.dev publishable keys begin with `pk_`
        if cleanKey.lowercased().hasPrefix("pk_") {
            var comps = URLComponents(string: "https://img.logo.dev/\(domain)")!
            comps.queryItems = [
                URLQueryItem(name: "token", value: cleanKey),
                URLQueryItem(name: "size", value: "512"),
                URLQueryItem(name: "format", value: "png"),
                URLQueryItem(name: "theme", value: themeSlug)
            ]
            guard let url = comps.url else { return [] }
            return [
                WebImageCandidate(
                    id: "logodev-\(domain)-\(themeSlug)",
                    title: brandName,
                    subtitle: "\(domain) • \(prefersDarkTheme ? "Dark" : "Light")",
                    sourceName: "Logo.dev",
                    previewURL: url,
                    downloadURL: url,
                    aspectStyle: .square,
                    isLogo: true,
                    badgeLabel: "Logo"
                )
            ]
        }

        // Brandfetch publishable Client ID (`c=...`) — returns both Square Icon and Full Wordmark with `/theme/<dark|light>`
        guard let encodedKey = CatalogService.encodeRFC3986QueryComponent(cleanKey),
              let encodedDomain = CatalogService.encodeRFC3986QueryComponent(domain),
              let iconURL = URL(string: "https://cdn.brandfetch.io/\(encodedDomain)/w/512/h/512/theme/\(themeSlug)/fallback/lettermark/type/icon.png?c=\(encodedKey)"),
              let wordmarkURL = URL(string: "https://cdn.brandfetch.io/\(encodedDomain)/w/600/h/300/theme/\(themeSlug)/fallback/lettermark/type/logo.png?c=\(encodedKey)") else {
            return []
        }
        return [
            WebImageCandidate(
                id: "brandfetch-icon-\(domain)-\(themeSlug)",
                title: brandName,
                subtitle: "Square Icon • \(domain)",
                sourceName: "Brandfetch",
                previewURL: iconURL,
                downloadURL: iconURL,
                aspectStyle: .square,
                isLogo: true,
                badgeLabel: "Icon"
            ),
            WebImageCandidate(
                id: "brandfetch-wordmark-\(domain)-\(themeSlug)",
                title: brandName,
                subtitle: "Wordmark (\(prefersDarkTheme ? "Dark" : "Light")) • \(domain)",
                sourceName: "Brandfetch",
                previewURL: wordmarkURL,
                downloadURL: wordmarkURL,
                aspectStyle: .square,
                isLogo: true,
                badgeLabel: "Wordmark"
            )
        ]
    }

    private func searchBrandLogos(
        query: String,
        prefersDarkTheme: Bool
    ) async throws -> [WebImageCandidate] {
        let allowBrandfetch = policy.isProviderEnabled(.brandfetch)
        let allowWiki = policy.isProviderEnabled(.wikipedia)
        guard allowBrandfetch || allowWiki else {
            throw CurioSecurityError.providerDisabled(CatalogProviderID.brandfetch.displayName)
        }

        let publishableKey = cipher.loadAPIKey(for: .brandfetchClientID)
        let policyRef = self.policy

        async let brandItems: [WebImageCandidate] = allowBrandfetch ? await Self.fetchBrandfetchAndDomainLogos(
            query: query,
            publishableKey: publishableKey,
            prefersDarkTheme: prefersDarkTheme,
            policy: policyRef
        ) : []

        async let wikiLogos: [WebImageCandidate] = allowWiki ? ((try? await Self.fetchWikimediaCommonsImages(
            query: query,
            forceLogoKeywords: true,
            limit: 10,
            aspectStyle: .square,
            policy: policyRef
        )) ?? []) : []

        let (b, w) = await (brandItems, wikiLogos)
        return b + w
    }

    private static func fetchBrandfetchAndDomainLogos(
        query: String,
        publishableKey: String?,
        prefersDarkTheme: Bool,
        policy: CurioPrivacyPolicy
    ) async -> [WebImageCandidate] {
        let themeSlug = prefersDarkTheme ? "dark" : "light"
        var candidates: [WebImageCandidate] = []
        var resolvedDomains: [(name: String, domain: String, signedIconURL: URL?)] = []
        var seenDomains: Set<String> = []

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains(".") && !trimmed.contains(" "),
           let explicitDomain = deriveCandidateDomain(from: trimmed) {
            seenDomains.insert(explicitDomain)
            resolvedDomains.append((trimmed, explicitDomain, nil))
        }

        // 1. Brandfetch v2 Brand Search API (`https://api.brandfetch.io/v2/search/<query>`)
        // Strictly governed by `CatalogProviderID.brandfetch` — never leak queries to undisclosed Clearbit, Google gstatic, DuckDuckGo, or arbitrary guessed .com domains.
        if let encodedPath = CatalogService.encodeRFC3986QueryComponent(trimmed),
           var bfComps = URLComponents(string: "https://api.brandfetch.io/v2/search/\(encodedPath)") {
            let cleanKey = (publishableKey ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanKey.isEmpty && !cleanKey.lowercased().hasPrefix("pk_") {
                bfComps.queryItems = [URLQueryItem(name: "c", value: cleanKey)]
            }
            if let bfURL = bfComps.url {
                var req = URLRequest(url: bfURL)
                req.timeoutInterval = 4.5
                req.setValue("Curio/2.8 (https://curiodb.app; Brand Discovery)", forHTTPHeaderField: "User-Agent")
                if let data = try? await fetchValidatedImageCatalogJSON(request: req, providerName: "Brandfetch", policy: policy, timeoutInterval: 4.5),
                   let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] {
                    for entry in arr.prefix(5) {
                        guard let domain = (entry["domain"] as? String)?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines),
                              !domain.isEmpty,
                              domain.contains("."),
                              !seenDomains.contains(domain) else { continue }
                        let name = ((entry["name"] as? String) ?? domain).trimmingCharacters(in: .whitespacesAndNewlines)
                        let rawIcon = (entry["icon"] as? String) ?? ""
                        let upgradedIcon = rawIcon
                            .replacingOccurrences(of: "/w/128/h/128/", with: "/w/512/h/512/theme/\(themeSlug)/")
                        let iconURL = upgradedIcon.hasPrefix("https://") ? URL(string: upgradedIcon) : nil
                        seenDomains.insert(domain)
                        resolvedDomains.append((name, domain, iconURL))
                    }
                }
            }
        }

        if resolvedDomains.isEmpty, let guessed = deriveCandidateDomain(from: trimmed) {
            resolvedDomains.append((trimmed, guessed, nil))
        }

        for brand in resolvedDomains.prefix(5) {
            // (a) Publishable Brandfetch / Logo.dev key variants (512px dark/light icon + wordmark)
            let cdnVariants = makeBrandCDNLogoCandidates(
                brandName: brand.name,
                domain: brand.domain,
                publishableKey: publishableKey,
                prefersDarkTheme: prefersDarkTheme
            )
            candidates.append(contentsOf: cdnVariants)

            // (b) Brandfetch search signed 512px icon
            if let signedIcon = brand.signedIconURL {
                candidates.append(
                    WebImageCandidate(
                        id: "brandfetch-search-\(brand.domain)",
                        title: brand.name,
                        subtitle: brand.domain,
                        sourceName: "Brandfetch",
                        previewURL: signedIcon,
                        downloadURL: signedIcon,
                        aspectStyle: .square,
                        isLogo: true,
                        badgeLabel: "Brand"
                    )
                )
            }
        }

        return candidates
    }

    // MARK: - 5. Apps Tab (`1:1` iOS/iPadOS & macOS App Store High-Res 1000×1000 Icons)

    private func searchAppStoreIcons(query: String) async throws -> [WebImageCandidate] {
        guard policy.isProviderEnabled(.appleITunes) else {
            throw CurioSecurityError.providerDisabled(CatalogProviderID.appleITunes.displayName)
        }
        let policyRef = self.policy

        async let iosApps: [WebImageCandidate] = (try? await Self.fetchITunesArtwork(
            query: query,
            entity: "software",
            limit: 16,
            sourceLabel: "App Store",
            badgeLabel: "iOS Icon",
            aspectStyle: .square,
            isLogo: true,
            upgradeSize: 1000,
            policy: policyRef
        )) ?? []

        async let macApps: [WebImageCandidate] = (try? await Self.fetchITunesArtwork(
            query: query,
            entity: "macSoftware",
            limit: 10,
            sourceLabel: "Mac App Store",
            badgeLabel: "Mac Icon",
            aspectStyle: .square,
            isLogo: true,
            upgradeSize: 1000,
            policy: policyRef
        )) ?? []

        let (ios, mac) = await (iosApps, macApps)
        return ios + mac
    }

    // MARK: - 6. Brave Tab (`4:3` Brave Search Image API w/ Strict SafeSearch + Zero-Key Commons Fallback)

    /// Parses Brave Search Image API (`/res/v1/images/search`) JSON into `UnifiedImageResult` (`WebImageCandidate`) items.
    public static func parseBraveImageSearchData(_ data: Data) throws -> [WebImageCandidate] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = root["results"] as? [[String: Any]] else {
            return []
        }

        return results.compactMap { item in
            let title = ((item["title"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let sourceDomain = ((item["source"] as? String) ?? "Web").trimmingCharacters(in: .whitespacesAndNewlines)
            let pageURL = (item["url"] as? String) ?? ""

            let thumbDict = item["thumbnail"] as? [String: Any]
            let propsDict = item["properties"] as? [String: Any]
            let thumbRaw = (thumbDict?["src"] as? String) ?? ""
            let directRaw = (propsDict?["url"] as? String) ?? ""
            let placeholderRaw = (propsDict?["placeholder"] as? String) ?? ""

            let validThumb = normalizeExternalHTTPSImageURL(thumbRaw)
            let validDirect = normalizeExternalHTTPSImageURL(directRaw)
            let validPlaceholder = normalizeExternalHTTPSImageURL(placeholderRaw)

            guard let downloadURL = validDirect ?? validThumb else {
                return nil
            }
            let previewURL = validThumb ?? downloadURL

            let fullW = propsDict?["width"] as? Int
            let fullH = propsDict?["height"] as? Int
            let dimW = fullW ?? (thumbDict?["width"] as? Int)
            let dimH = fullH ?? (thumbDict?["height"] as? Int)

            let aspect: ImageAspectRatioStyle = {
                if let w = dimW, let h = dimH, w > 0, h > 0 {
                    let ratio = Double(w) / Double(h)
                    if ratio >= 0.85 && ratio <= 1.18 { return .square }
                    if ratio < 0.85 { return .portrait2x3 }
                }
                return .landscape4x3
            }()

            let dimensionBadge: String? = {
                if let w = fullW, let h = fullH, w > 0, h > 0 {
                    return "\(w)×\(h)"
                }
                return nil
            }()

            let resolvedSource = sourceDomain.isEmpty ? "Web" : sourceDomain
            return WebImageCandidate(
                id: "brave-\(downloadURL.absoluteString.hashValue)",
                title: title.isEmpty ? resolvedSource : title,
                subtitle: "",
                sourceName: resolvedSource,
                previewURL: previewURL,
                downloadURL: downloadURL,
                placeholderURL: validPlaceholder,
                fallbackURLs: validThumb.map { [$0] } ?? [],
                aspectStyle: aspect,
                isLogo: false,
                badgeLabel: dimensionBadge,
                attributionURL: pageURL.hasPrefix("https://") ? pageURL : nil
            )
        }
    }

    private func searchGeneralWebImages(query: String) async throws -> WebImageSearchOutcome {
        let allowBrave = policy.isProviderEnabled(.braveSearch)
        let allowWiki = policy.isProviderEnabled(.wikipedia)
        guard allowBrave || allowWiki else {
            throw CurioSecurityError.providerDisabled(CatalogProviderID.braveSearch.displayName)
        }

        let directBraveKey = resolvedDirectBraveAPIKey
        let customWorkerProxy = Self.normalizedWorkerProxyBaseURL(cipher.loadAPIKey(for: .catalogProxyBaseURL))

        // 1. Automatic Primary Engine: Web Image Search (`safesearch=strict`) via Curio's stateless Cloudflare Worker proxy
        //    (plus optional environment / Keychain override when present) — zero user API key setup and zero user-tracking tokens.
        if allowBrave {
            let attempts: [(apiKey: String?, proxyURL: URL?)]
            if directBraveKey != nil || customWorkerProxy != nil {
                // Respect user-configured BYOK Brave key or self-hosted proxy exclusively — never leak queries to default Curio workers!
                attempts = [(directBraveKey, customWorkerProxy)]
            } else {
                attempts = [
                    (nil, Self.defaultWorkerProxyBaseURL),
                    (nil, Self.fallbackWorkerProxyBaseURL)
                ]
            }

            let storedBearerToken = cipher.loadWorkerAuthBearerToken()
            var lastBraveError: Error?
            for attempt in attempts {
                try Task.checkCancellation()
                do {
                    let braveResults = try await Self.fetchBraveImages(
                        query: query,
                        apiKey: attempt.apiKey,
                        workerProxyBaseURL: attempt.proxyURL,
                        workerBearerToken: (attempt.apiKey == nil && attempt.proxyURL != nil) ? storedBearerToken : nil,
                        policy: policy
                    )
                    if !braveResults.isEmpty || !allowWiki {
                        return WebImageSearchOutcome(
                            candidates: braveResults,
                            usedBraveEngine: true,
                            needsBraveKeyNotice: false
                        )
                    }
                    // Valid 200 OK with 0 results: break immediately instead of cascading duplicate queries across secondary proxies.
                    break
                } catch is CancellationError {
                    throw CancellationError()
                } catch BraveImageSearchError.rateLimited {
                    lastBraveError = BraveImageSearchError.rateLimited
                    break
                } catch let braveErr as BraveImageSearchError {
                    if case .invalidAPIKey = braveErr {
                        lastBraveError = braveErr
                        break
                    }
                    lastBraveError = braveErr
                } catch {
                    lastBraveError = error
                }
            }
            if !allowWiki, let lastBraveError {
                throw lastBraveError
            }
        }

        // 2. Seamless Zero-Key Public Image Catalogs when proxy is unreachable or returns empty
        guard allowWiki else {
            return WebImageSearchOutcome(
                candidates: [],
                usedBraveEngine: false,
                needsBraveKeyNotice: false
            )
        }
        let policyRef = self.policy
        async let commonsTask: [WebImageCandidate] = (try? await Self.fetchWikimediaCommonsImages(
            query: query,
            forceLogoKeywords: false,
            limit: 20,
            aspectStyle: .landscape4x3,
            policy: policyRef
        )) ?? []

        async let wikiTask: [WebImageCandidate] = (try? await Self.fetchWikipediaPageImages(
            query: query,
            limit: 10,
            policy: policyRef
        )) ?? []

        async let locTask: [WebImageCandidate] = (try? await Self.fetchLibraryOfCongressImages(
            query: query,
            limit: 8,
            policy: policyRef
        )) ?? []

        let (c, w, l) = await (commonsTask, wikiTask, locTask)
        return WebImageSearchOutcome(
            candidates: Self.deduplicateCandidates(c + w + l, limit: 36),
            usedBraveEngine: false,
            needsBraveKeyNotice: false
        )
    }

    public static func makeBraveImageSearchRequest(
        query: String,
        apiKey: String?,
        workerProxyBaseURL: URL?,
        workerBearerToken: String? = nil
    ) throws -> URLRequest {
        if let proxy = workerProxyBaseURL, (apiKey == nil || apiKey?.isEmpty == true) {
            var comps = URLComponents(url: proxy.appendingPathComponent("web/images"), resolvingAgainstBaseURL: false)!
            comps.queryItems = [
                URLQueryItem(name: "q", value: query),
                URLQueryItem(name: "count", value: "36"),
                URLQueryItem(name: "safesearch", value: "strict")
            ]
            guard let u = comps.url else { throw CurioSecurityError.unsafeURL("Invalid Web Image Search proxy URL.") }
            var r = URLRequest(url: u)
            r.setValue("application/json", forHTTPHeaderField: "Accept")
            r.setValue("1", forHTTPHeaderField: "X-Curio-Client")
            if let rawBearer = workerBearerToken?.trimmingCharacters(in: .whitespacesAndNewlines),
               !rawBearer.isEmpty {
                let cleanBearer = rawBearer.lowercased().hasPrefix("bearer ")
                    ? String(rawBearer.dropFirst(7)).trimmingCharacters(in: .whitespacesAndNewlines)
                    : rawBearer
                let isCustomProxy = proxy.host?.lowercased() != Self.defaultWorkerProxyBaseURL.host?.lowercased()
                let isStructuredProToken = cleanBearer.hasPrefix("CURIO1.")
                    || (cleanBearer.hasPrefix("eyJ") && cleanBearer.split(separator: ".", omittingEmptySubsequences: true).count == 3)
                if !cleanBearer.isEmpty && (isStructuredProToken || isCustomProxy) {
                    r.setValue("Bearer \(cleanBearer)", forHTTPHeaderField: "Authorization")
                }
            }
            return r
        }
        guard let key = sanitizeBraveSubscriptionToken(apiKey) else {
            throw CurioSecurityError.providerDisabled("Web Image Search")
        }
        var comps = URLComponents(string: "https://api.search.brave.com/res/v1/images/search")!
        comps.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "count", value: "36"),
            URLQueryItem(name: "safesearch", value: "strict")
        ]
        guard let u = comps.url else { throw CurioSecurityError.unsafeURL("Invalid Brave Search URL.") }
        var r = URLRequest(url: u)
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        r.setValue(key, forHTTPHeaderField: "X-Subscription-Token")
        return r
    }

    private static func fetchBraveImages(
        query: String,
        apiKey: String?,
        workerProxyBaseURL: URL?,
        workerBearerToken: String?,
        policy: CurioPrivacyPolicy
    ) async throws -> [WebImageCandidate] {
        let req = try makeBraveImageSearchRequest(
            query: query,
            apiKey: apiKey,
            workerProxyBaseURL: workerProxyBaseURL,
            workerBearerToken: workerBearerToken
        )

        let (data, http) = try await NetworkBoundaryGuard.secureFetch(request: req, policy: policy, timeoutInterval: 8)
        if http.statusCode == 401 || http.statusCode == 403 {
            throw BraveImageSearchError.invalidAPIKey(http.statusCode)
        }
        if http.statusCode == 429 {
            throw BraveImageSearchError.rateLimited
        }
        if http.statusCode == 503 {
            throw BraveImageSearchError.proxyNotConfigured
        }
        guard (200..<300).contains(http.statusCode) else {
            throw BraveImageSearchError.upstreamHTTP(http.statusCode)
        }
        return try parseBraveImageSearchData(data)
    }

    // MARK: - Shared Helpers & HTML/Domain/iTunes/IMDb/Commons Connectors

    public static func normalizedWorkerProxyBaseURL(_ raw: String?) -> URL? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty,
              trimmed.lowercased().hasPrefix("https://"),
              let url = URL(string: trimmed),
              (try? NetworkBoundaryGuard.validateOutgoingHTTPSURL(url, resolveDNS: false)) != nil else {
            return nil
        }
        return url
    }

    private static func deduplicateCandidates(_ items: [WebImageCandidate], limit: Int) -> [WebImageCandidate] {
        var seenURLs: Set<String> = []
        var unique: [WebImageCandidate] = []
        unique.reserveCapacity(min(items.count, limit))

        for candidate in items {
            let downloadKey = candidate.downloadURL.absoluteString.lowercased()
            let previewKey = candidate.previewURL.absoluteString.lowercased()
            guard !seenURLs.contains(downloadKey), !seenURLs.contains(previewKey) else {
                continue
            }
            seenURLs.insert(downloadKey)
            seenURLs.insert(previewKey)
            unique.append(candidate)
            if unique.count >= limit { break }
        }
        return unique
    }

    private static func directImageURLCandidate(
        from query: String,
        defaultAspect: ImageAspectRatioStyle
    ) -> WebImageCandidate? {
        guard (query.lowercased().hasPrefix("https://") || query.lowercased().hasPrefix("http://")),
              var comps = URLComponents(string: query) else {
            return nil
        }
        comps.scheme = "https"
        guard let url = comps.url,
              !url.path.lowercased().hasSuffix(".svg"),
              (try? NetworkBoundaryGuard.validateOutgoingHTTPSURL(url, resolveDNS: false)) != nil else {
            return nil
        }
        let pathLower = url.path.lowercased()
        let looksLikeImage = pathLower.hasSuffix(".png")
            || pathLower.hasSuffix(".jpg")
            || pathLower.hasSuffix(".jpeg")
            || pathLower.hasSuffix(".webp")
            || pathLower.hasSuffix(".gif")
            || pathLower.hasSuffix(".ico")
            || pathLower.hasSuffix(".heic")
        guard looksLikeImage else { return nil }
        let host = url.host ?? "Direct HTTPS"
        let leaf = url.lastPathComponent.isEmpty ? "Direct Image" : url.lastPathComponent
        return WebImageCandidate(
            id: "direct-url-\(url.absoluteString)",
            title: leaf,
            subtitle: host,
            sourceName: "Direct URL",
            previewURL: url,
            downloadURL: url,
            aspectStyle: defaultAspect,
            isLogo: false,
            badgeLabel: "Direct"
        )
    }

    public static func deriveCandidateDomain(from query: String) -> String? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if (trimmed.lowercased().hasPrefix("https://") || trimmed.lowercased().hasPrefix("http://")),
           let parsed = URL(string: trimmed),
           let host = parsed.host?.lowercased(),
           host.contains(".") {
            return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        }

        let lower = trimmed.lowercased()
        if !lower.contains(" "),
           lower.contains("."),
           lower.range(of: "^[a-z0-9-]+(\\.[a-z0-9-]+)+$", options: .regularExpression) != nil {
            return lower.hasPrefix("www.") ? String(lower.dropFirst(4)) : lower
        }

        let slug = lower.replacingOccurrences(of: "[^a-z0-9]", with: "", options: .regularExpression)
        guard slug.count >= 2, slug.count <= 48 else { return nil }
        return "\(slug).com"
    }

    public static func extractBrandIconsFromHTML(
        _ html: String,
        baseURL: URL,
        brandTitle: String
    ) -> [WebImageCandidate] {
        let hostLabel = baseURL.host?.replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression) ?? "Website"
        var touchIcons: [(sizeScore: Int, url: URL)] = []
        var socialImages: [URL] = []
        var standardIcons: [(sizeScore: Int, url: URL)] = []

        if let linkRegex = try? NSRegularExpression(pattern: "<link\\b[^>]*>", options: [.caseInsensitive]) {
            let matches = linkRegex.matches(in: html, range: NSRange(html.startIndex..<html.endIndex, in: html))
            for m in matches.prefix(60) {
                guard let r = Range(m.range, in: html) else { continue }
                let tag = String(html[r])
                let rel = extractHTMLAttribute("rel", from: tag)?.lowercased() ?? ""
                guard rel.contains("icon") else { continue }
                guard let href = extractHTMLAttribute("href", from: tag),
                      let resolved = resolveSafeImageURL(href, relativeTo: baseURL) else {
                    continue
                }
                let sizesAttr = extractHTMLAttribute("sizes", from: tag) ?? ""
                let sizeScore = parseIconSizeScore(sizesAttr, url: resolved)
                if rel.contains("apple-touch-icon") {
                    touchIcons.append((sizeScore + 1000, resolved))
                } else {
                    standardIcons.append((sizeScore, resolved))
                }
            }
        }

        if let metaRegex = try? NSRegularExpression(pattern: "<meta\\b[^>]*>", options: [.caseInsensitive]) {
            let matches = metaRegex.matches(in: html, range: NSRange(html.startIndex..<html.endIndex, in: html))
            for m in matches.prefix(80) {
                guard let r = Range(m.range, in: html) else { continue }
                let tag = String(html[r])
                let prop = (extractHTMLAttribute("property", from: tag) ?? extractHTMLAttribute("name", from: tag) ?? "").lowercased()
                guard prop == "og:image" || prop == "og:image:secure_url" || prop == "twitter:image" || prop == "twitter:image:src" else {
                    continue
                }
                if let content = extractHTMLAttribute("content", from: tag),
                   let resolved = resolveSafeImageURL(content, relativeTo: baseURL) {
                    socialImages.append(resolved)
                }
            }
        }

        touchIcons.sort { $0.sizeScore > $1.sizeScore }
        standardIcons.sort { $0.sizeScore > $1.sizeScore }

        var candidates: [WebImageCandidate] = []
        for item in touchIcons.prefix(2) {
            candidates.append(
                WebImageCandidate(
                    id: "domain-touch-\(item.url.absoluteString)",
                    title: brandTitle,
                    subtitle: "Touch Icon • \(hostLabel)",
                    sourceName: hostLabel,
                    previewURL: item.url,
                    downloadURL: item.url,
                    aspectStyle: .square,
                    isLogo: true,
                    badgeLabel: "Logo"
                )
            )
        }
        for ogURL in socialImages.prefix(1) {
            candidates.append(
                WebImageCandidate(
                    id: "domain-og-\(ogURL.absoluteString)",
                    title: brandTitle,
                    subtitle: "Brand Card • \(hostLabel)",
                    sourceName: hostLabel,
                    previewURL: ogURL,
                    downloadURL: ogURL,
                    aspectStyle: .square,
                    isLogo: true,
                    badgeLabel: "Brand"
                )
            )
        }
        for item in standardIcons.prefix(1) {
            candidates.append(
                WebImageCandidate(
                    id: "domain-icon-\(item.url.absoluteString)",
                    title: brandTitle,
                    subtitle: "Site Icon • \(hostLabel)",
                    sourceName: hostLabel,
                    previewURL: item.url,
                    downloadURL: item.url,
                    aspectStyle: .square,
                    isLogo: true,
                    badgeLabel: "Logo"
                )
            )
        }
        return candidates
    }

    private static func extractHTMLAttribute(_ attrName: String, from tag: String) -> String? {
        let pattern = "\\b\(NSRegularExpression.escapedPattern(for: attrName))\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s>]+))"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: tag, range: NSRange(tag.startIndex..<tag.endIndex, in: tag)) else {
            return nil
        }
        for idx in 1...3 where idx < match.numberOfRanges {
            let nsRange = match.range(at: idx)
            if nsRange.location != NSNotFound, let swiftRange = Range(nsRange, in: tag) {
                let raw = String(tag[swiftRange])
                    .replacingOccurrences(of: "&amp;", with: "&")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !raw.isEmpty { return raw }
            }
        }
        return nil
    }

    private static func resolveSafeImageURL(_ rawHref: String, relativeTo baseURL: URL) -> URL? {
        let trimmed = rawHref.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.lowercased().hasPrefix("data:"), !trimmed.lowercased().hasPrefix("javascript:") else {
            return nil
        }
        let candidateURL: URL?
        if trimmed.hasPrefix("//") {
            candidateURL = URL(string: "https:" + trimmed)
        } else {
            candidateURL = URL(string: trimmed, relativeTo: baseURL)?.absoluteURL
        }
        guard var resolved = candidateURL else { return nil }
        if resolved.scheme?.lowercased() == "http" {
            var comps = URLComponents(url: resolved, resolvingAgainstBaseURL: true)
            comps?.scheme = "https"
            resolved = comps?.url ?? resolved
        }
        guard resolved.scheme?.lowercased() == "https" else { return nil }
        if resolved.path.lowercased().hasSuffix(".svg") {
            return nil
        }
        guard (try? NetworkBoundaryGuard.validateOutgoingHTTPSURL(resolved, resolveDNS: false)) != nil else {
            return nil
        }
        return resolved
    }

    private static func parseIconSizeScore(_ sizesAttr: String, url: URL) -> Int {
        var score = 0
        if let firstDim = sizesAttr.lowercased().split(separator: "x").first, let px = Int(firstDim) {
            score += px
        }
        let path = url.path.lowercased()
        if path.hasSuffix(".png") || path.hasSuffix(".webp") { score += 200 }
        else if path.hasSuffix(".jpg") || path.hasSuffix(".jpeg") { score += 150 }
        else if path.hasSuffix(".ico") { score += 25 }
        return score
    }

    /// Upgrades Apple `itunes.apple.com/search` `artworkUrl100` (`100x100bb.jpg`) to crisp `1000x1000bb.jpg` full-res artwork.
    private static func fetchITunesArtwork(
        query: String,
        media: String? = nil,
        entity: String,
        limit: Int,
        sourceLabel: String,
        badgeLabel: String?,
        aspectStyle: ImageAspectRatioStyle,
        isLogo: Bool,
        upgradeSize: Int = 1000,
        policy: CurioPrivacyPolicy
    ) async throws -> [WebImageCandidate] {
        var comps = URLComponents(string: "https://itunes.apple.com/search")!
        var qItems = [
            URLQueryItem(name: "term", value: query),
            URLQueryItem(name: "entity", value: entity),
            URLQueryItem(name: "limit", value: String(limit))
        ]
        if let media {
            qItems.append(URLQueryItem(name: "media", value: media))
        }
        comps.queryItems = qItems
        guard let url = comps.url else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 7
        req.setValue("Curio/2.8 (https://curiodb.app; Apple Native Collection Database)", forHTTPHeaderField: "User-Agent")

        let data = try await fetchValidatedImageCatalogJSON(request: req, providerName: sourceLabel, policy: policy, timeoutInterval: 7)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = root["results"] as? [[String: Any]] else {
            return []
        }

        return results.compactMap { item in
            let title = (item["collectionName"] as? String)
                ?? (item["trackName"] as? String)
                ?? ""
            guard !title.isEmpty else { return nil }
            let creator = (item["artistName"] as? String) ?? (item["sellerName"] as? String) ?? ""
            let storeURL = (item["collectionViewUrl"] as? String) ?? (item["trackViewUrl"] as? String)

            let art512 = (item["artworkUrl512"] as? String) ?? ""
            let art100 = (item["artworkUrl100"] as? String) ?? ""
            let upgradedFrom100 = art100
                .replacingOccurrences(of: "100x100bb.jpg", with: "\(upgradeSize)x\(upgradeSize)bb.jpg")
                .replacingOccurrences(of: "100x100bb", with: "\(upgradeSize)x\(upgradeSize)bb")

            let highResStr = upgradedFrom100.hasPrefix("https://")
                ? upgradedFrom100
                : art512
            let previewStr = art100.hasPrefix("https://")
                ? art100.replacingOccurrences(of: "100x100bb", with: "300x300bb")
                : highResStr

            guard highResStr.hasPrefix("https://"),
                  let downloadURL = URL(string: highResStr) else {
                return nil
            }
            let previewURL = (previewStr.hasPrefix("https://") ? URL(string: previewStr) : nil) ?? downloadURL
            let fallback512 = art512.hasPrefix("https://") ? URL(string: art512) : nil
            let rawID = (item["collectionId"] as? Int) ?? (item["trackId"] as? Int) ?? title.hashValue

            return WebImageCandidate(
                id: "itunes-\(entity)-\(rawID)",
                title: title,
                subtitle: creator,
                sourceName: sourceLabel,
                previewURL: previewURL,
                downloadURL: downloadURL,
                fallbackURLs: fallback512.map { [$0] } ?? [],
                aspectStyle: aspectStyle,
                isLogo: isLogo,
                badgeLabel: badgeLabel,
                attributionURL: storeURL
            )
        }
    }

    public static func extractIMDbTitleID(from query: String) -> String? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let regex = try? NSRegularExpression(pattern: "\\b(tt\\d{5,12})\\b", options: [.caseInsensitive]),
              let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)),
              let range = Range(match.range(at: 1), in: trimmed) else {
            return nil
        }
        return String(trimmed[range]).lowercased()
    }

    public static func normalizeIMDbImageURL(_ raw: String, width: Int = 800) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("https://") else { return nil }
        let resized: String
        if let regex = try? NSRegularExpression(pattern: "\\._V1_[^/]*\\.jpg$", options: [.caseInsensitive]) {
            let nsRange = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
            if regex.firstMatch(in: trimmed, range: nsRange) != nil {
                resized = regex.stringByReplacingMatches(in: trimmed, range: nsRange, withTemplate: "._V1_QL90_UX\(width)_.jpg")
            } else {
                resized = trimmed
            }
        } else {
            resized = trimmed.replacingOccurrences(of: "._V1_.jpg", with: "._V1_QL90_UX\(width)_.jpg")
        }
        guard let url = URL(string: resized),
              (try? NetworkBoundaryGuard.validateOutgoingHTTPSURL(url, resolveDNS: false)) != nil else {
            return nil
        }
        return url
    }

    private static func fetchIMDbPosters(
        query: String,
        limit: Int,
        policy: CurioPrivacyPolicy
    ) async throws -> [WebImageCandidate] {
        let effectiveTerm = extractIMDbTitleID(from: query) ?? query.lowercased()
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_ "))
        let normalized = effectiveTerm
            .components(separatedBy: allowed.inverted)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty,
              let encoded = CatalogService.encodeRFC3986QueryComponent(normalized),
              let url = URL(string: "https://v3.sg.media-imdb.com/suggestion/x/\(encoded).json") else {
            return []
        }

        var req = URLRequest(url: url)
        req.timeoutInterval = 7
        req.setValue("Curio/2.8 (https://curiodb.app; Native Collection Database)", forHTTPHeaderField: "User-Agent")

        let data = try await fetchValidatedImageCatalogJSON(request: req, providerName: "IMDb", policy: policy, timeoutInterval: 7)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = root["d"] as? [[String: Any]] else {
            return []
        }

        return list.prefix(limit).compactMap { entry in
            guard let title = entry["l"] as? String, !title.isEmpty,
                  let imgDict = entry["i"] as? [String: Any],
                  let rawImg = imgDict["imageUrl"] as? String,
                  let downloadURL = normalizeIMDbImageURL(rawImg, width: 1000) else {
                return nil
            }
            let previewURL = normalizeIMDbImageURL(rawImg, width: 360) ?? downloadURL
            let id = (entry["id"] as? String) ?? UUID().uuidString
            let year = entry["y"] as? Int
            let qid = ((entry["qid"] as? String) ?? (entry["q"] as? String) ?? "").lowercased()
            let badge: String = {
                if qid.contains("game") { return "Game" }
                if qid.contains("tv") { return "TV Poster" }
                return "Poster"
            }()
            let subParts = [year.map(String.init), entry["s"] as? String].compactMap { $0 }.filter { !$0.isEmpty }
            return WebImageCandidate(
                id: "imdb-\(id)",
                title: title,
                subtitle: subParts.joined(separator: " • "),
                sourceName: "IMDb",
                previewURL: previewURL,
                downloadURL: downloadURL,
                aspectStyle: .portrait2x3,
                isLogo: false,
                badgeLabel: badge,
                attributionURL: id.hasPrefix("tt") ? "https://www.imdb.com/title/\(id)/" : nil
            )
        }
    }

    private static func fetchWikimediaCommonsImages(
        query: String,
        forceLogoKeywords: Bool,
        limit: Int,
        aspectStyle: ImageAspectRatioStyle,
        policy: CurioPrivacyPolicy
    ) async throws -> [WebImageCandidate] {
        let lower = query.lowercased()
        let effectiveSearch = (forceLogoKeywords && !lower.contains("logo") && !lower.contains("icon"))
            ? "\(query) logo"
            : query

        var comps = URLComponents(string: "https://commons.wikimedia.org/w/api.php")!
        comps.queryItems = [
            URLQueryItem(name: "action", value: "query"),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "generator", value: "search"),
            URLQueryItem(name: "gsrnamespace", value: "6"),
            URLQueryItem(name: "gsrsearch", value: effectiveSearch),
            URLQueryItem(name: "gsrlimit", value: String(limit)),
            URLQueryItem(name: "prop", value: "imageinfo"),
            URLQueryItem(name: "iiprop", value: "url|mime"),
            URLQueryItem(name: "iiurlwidth", value: "1000")
        ]
        guard let url = comps.url else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 7
        req.setValue("Curio/2.8 (https://curiodb.app; Native Collection Manager)", forHTTPHeaderField: "User-Agent")

        let data = try await fetchValidatedImageCatalogJSON(request: req, providerName: "Wikimedia Commons", policy: policy, timeoutInterval: 7)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let queryObj = root["query"] as? [String: Any],
              let pages = queryObj["pages"] as? [String: [String: Any]] else {
            return []
        }

        let sortedPages = pages.values.sorted {
            (($0["index"] as? Int) ?? 999) < (($1["index"] as? Int) ?? 999)
        }

        return sortedPages.compactMap { page in
            guard let rawTitle = page["title"] as? String,
                  let infoArr = page["imageinfo"] as? [[String: Any]],
                  let info = infoArr.first else {
                return nil
            }
            let mime = ((info["mime"] as? String) ?? "").lowercased()
            let thumbStr = (info["thumburl"] as? String) ?? ""
            let origStr = (info["url"] as? String) ?? ""

            let chosenDownloadStr: String
            if thumbStr.hasPrefix("https://") {
                chosenDownloadStr = thumbStr
            } else if origStr.hasPrefix("https://"),
                      (mime == "image/png" || mime == "image/jpeg" || mime == "image/webp" || mime == "image/gif") {
                chosenDownloadStr = origStr
            } else {
                return nil
            }

            guard let downloadURL = URL(string: chosenDownloadStr) else { return nil }
            let previewURL = (thumbStr.hasPrefix("https://") ? URL(string: thumbStr) : nil) ?? downloadURL

            let cleanTitle = rawTitle
                .replacingOccurrences(of: "^File:", with: "", options: .regularExpression)
                .replacingOccurrences(of: "\\.[a-zA-Z0-9]{2,5}$", with: "", options: .regularExpression)
                .replacingOccurrences(of: "_", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)

            let looksLikeLogo = forceLogoKeywords
                || cleanTitle.lowercased().contains("logo")
                || cleanTitle.lowercased().contains("icon")
                || mime.contains("svg")

            let formatBadge = mime.contains("svg") ? "Vector PNG" : (mime.contains("png") ? "PNG" : "Commons")
            let pageID = (page["pageid"] as? Int) ?? cleanTitle.hashValue

            return WebImageCandidate(
                id: "wikimedia-\(pageID)",
                title: cleanTitle.isEmpty ? query : cleanTitle,
                subtitle: formatBadge,
                sourceName: "Wikimedia Commons",
                previewURL: previewURL,
                downloadURL: downloadURL,
                aspectStyle: aspectStyle,
                isLogo: looksLikeLogo,
                badgeLabel: looksLikeLogo ? "Logo" : nil
            )
        }
    }

    private static func fetchWikipediaPageImages(
        query: String,
        limit: Int,
        policy: CurioPrivacyPolicy
    ) async throws -> [WebImageCandidate] {
        var comps = URLComponents(string: "https://en.wikipedia.org/w/api.php")!
        comps.queryItems = [
            URLQueryItem(name: "action", value: "query"),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "generator", value: "search"),
            URLQueryItem(name: "gsrsearch", value: query),
            URLQueryItem(name: "gsrlimit", value: String(limit)),
            URLQueryItem(name: "prop", value: "pageimages|description"),
            URLQueryItem(name: "piprop", value: "thumbnail"),
            URLQueryItem(name: "pithumbsize", value: "1000")
        ]
        guard let url = comps.url else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6
        req.setValue("Curio/2.8 (https://curiodb.app; Native Collection Manager)", forHTTPHeaderField: "User-Agent")

        let data = try await fetchValidatedImageCatalogJSON(request: req, providerName: "Wikipedia", policy: policy, timeoutInterval: 6)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let queryObj = root["query"] as? [String: Any],
              let pages = queryObj["pages"] as? [String: [String: Any]] else {
            return []
        }

        return pages.values
            .sorted { (($0["index"] as? Int) ?? 999) < (($1["index"] as? Int) ?? 999) }
            .compactMap { page in
                guard let title = page["title"] as? String,
                      let thumbDict = page["thumbnail"] as? [String: Any],
                      let thumbSrc = thumbDict["source"] as? String,
                      thumbSrc.hasPrefix("https://"),
                      !thumbSrc.lowercased().hasSuffix(".svg"),
                      let thumbURL = URL(string: thumbSrc) else {
                    return nil
                }
                let desc = (page["description"] as? String) ?? ""
                let pageID = (page["pageid"] as? Int) ?? title.hashValue
                return WebImageCandidate(
                    id: "wikipedia-img-\(pageID)",
                    title: title,
                    subtitle: desc,
                    sourceName: "Wikipedia",
                    previewURL: thumbURL,
                    downloadURL: thumbURL,
                    aspectStyle: .landscape4x3,
                    isLogo: false,
                    badgeLabel: nil
                )
            }
    }

    private static func fetchLibraryOfCongressImages(
        query: String,
        limit: Int,
        policy: CurioPrivacyPolicy
    ) async throws -> [WebImageCandidate] {
        var comps = URLComponents(string: "https://www.loc.gov/pictures/search/")!
        comps.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "fo", value: "json"),
            URLQueryItem(name: "c", value: String(limit))
        ]
        guard let url = comps.url else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 4.5
        req.setValue("Curio/2.8 (https://curiodb.app; Native Collection Manager)", forHTTPHeaderField: "User-Agent")

        let data = try await fetchValidatedImageCatalogJSON(request: req, providerName: "Library of Congress", policy: policy, timeoutInterval: 4.5)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = root["results"] as? [[String: Any]] else {
            return []
        }

        return results.compactMap { item in
            guard let imgDict = item["image"] as? [String: Any] else { return nil }
            let rawFull = (imgDict["full"] as? String) ?? ""
            let rawThumb = (imgDict["thumb"] as? String) ?? ""
            guard let downloadURL = normalizeExternalHTTPSImageURL(rawFull) ?? normalizeExternalHTTPSImageURL(rawThumb) else {
                return nil
            }
            let previewURL = normalizeExternalHTTPSImageURL(rawThumb) ?? downloadURL
            let rawTitle = ((item["title"] as? String) ?? query)
                .trimmingCharacters(in: CharacterSet(charactersIn: "[] \t\n"))
            let creator = ((item["creator"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let pk = (item["pk"] as? String) ?? UUID().uuidString
            return WebImageCandidate(
                id: "loc-\(pk)",
                title: rawTitle.isEmpty ? query : rawTitle,
                subtitle: creator.isEmpty ? "Public Domain" : creator,
                sourceName: "LOC Archive",
                previewURL: previewURL,
                downloadURL: downloadURL,
                aspectStyle: .landscape4x3,
                isLogo: false,
                badgeLabel: nil
            )
        }
    }

    private static func fetchValidatedImageCatalogJSON(
        request: URLRequest,
        providerName: String,
        policy: CurioPrivacyPolicy,
        timeoutInterval: TimeInterval
    ) async throws -> Data {
        try Task.checkCancellation()
        let (data, http) = try await NetworkBoundaryGuard.secureFetch(
            request: request,
            policy: policy,
            timeoutInterval: timeoutInterval
        )
        if (200..<300).contains(http.statusCode) {
            return data
        }
        if http.statusCode == 429 || http.statusCode == 503 {
            try Task.checkCancellation()
            let delay = CatalogService.parseRetryAfterDelaySeconds(from: http, defaultDelay: 0.4)
            try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            try Task.checkCancellation()
            let (retryData, retryHTTP) = try await NetworkBoundaryGuard.secureFetch(
                request: request,
                policy: policy,
                timeoutInterval: timeoutInterval
            )
            if (200..<300).contains(retryHTTP.statusCode) {
                return retryData
            }
            throw CatalogService.makeCatalogHTTPError(providerName: providerName, statusCode: retryHTTP.statusCode)
        }
        throw CatalogService.makeCatalogHTTPError(providerName: providerName, statusCode: http.statusCode)
    }

    private static func normalizeExternalHTTPSImageURL(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let normalized: String
        if trimmed.hasPrefix("//") {
            normalized = "https:" + trimmed
        } else if trimmed.lowercased().hasPrefix("http://") {
            normalized = "https://" + trimmed.dropFirst(7)
        } else {
            normalized = trimmed
        }
        guard normalized.hasPrefix("https://"),
              !normalized.lowercased().hasSuffix(".svg"),
              let url = URL(string: normalized),
              (try? NetworkBoundaryGuard.validateOutgoingHTTPSURL(url, resolveDNS: false)) != nil else {
            return nil
        }
        return url
    }
}
