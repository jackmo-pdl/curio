import CryptoKit
import Foundation

public struct CatalogSearchItem: Identifiable, Hashable, Sendable {
    public var id: String
    public var providerName: String
    public var title: String
    public var creator: String
    public var year: Int?
    public var genre: String
    public var summary: String
    public var identifierCode: String
    public var numericMetric: Int?
    public var price: Double?
    public var externalURL: String
    public var artworkURL: URL?

    public init(
        id: String = UUID().uuidString,
        providerName: String,
        title: String,
        creator: String = "",
        year: Int? = nil,
        genre: String = "",
        summary: String = "",
        identifierCode: String = "",
        numericMetric: Int? = nil,
        price: Double? = nil,
        externalURL: String = "",
        artworkURL: URL? = nil
    ) {
        self.id = id
        self.providerName = providerName
        self.title = title
        self.creator = creator
        self.year = year
        self.genre = genre
        self.summary = summary
        self.identifierCode = identifierCode
        self.numericMetric = numericMetric
        self.price = price
        self.externalURL = externalURL
        self.artworkURL = artworkURL
    }
}

/// Safe, SSRF-hardened Online Catalog Auto-Fill Service supporting Zero-Key APIs
/// (OpenLibrary, Apple Books, IMDb, Apple Music, MusicBrainz, Wikipedia),
/// Keychain-backed Pro APIs (TMDB, Discogs, Google Books), and Declarative Custom JSON Endpoints.
public struct CatalogService: Sendable {
    private let cipher: SecretFieldCipher
    private let policy: CurioPrivacyPolicy

    public init(
        cipher: SecretFieldCipher = SecretFieldCipher(),
        policy: CurioPrivacyPolicy = .shared
    ) {
        self.cipher = cipher
        self.policy = policy
    }

    /// Zero-network, sub-2ms SQLite3 FTS5 local catalog search (works 100% offline with air-gap mode enabled).
    public func searchInstantLocal(
        query: String,
        category: CatalogCategory,
        localIndex: LocalCatalogIndex? = nil,
        limit: Int = 16
    ) -> [CatalogSearchItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, limit > 0 else { return [] }
        let idx = localIndex ?? LocalCatalogIndex.sharedSeededInMemory
        let primaryHits = idx.search(query: trimmed, category: category, limit: limit)
        if category == .customREST || primaryHits.count >= min(limit, 6) {
            return primaryHits
        }
        let crossHits = idx.search(query: trimmed, category: nil, limit: limit)
        return Self.mergeLocalAndLiveResults(primary: primaryHits, secondary: crossHits, limit: limit)
    }

    /// Hybrid local-FTS5 + live-online search with automatic read-through caching.
    /// In Offline Mode, returns sub-2ms local catalog hits without creating any network sockets.
    public func searchHybrid(
        query: String,
        category: CatalogCategory,
        customConfig: CustomRESTCatalogConfig? = nil,
        localIndex: LocalCatalogIndex? = nil
    ) async throws -> [CatalogSearchItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let idx = localIndex ?? LocalCatalogIndex.sharedSeededInMemory
        let localHits = searchInstantLocal(query: trimmed, category: category, localIndex: idx, limit: 16)

        if policy.isOfflineModeEnabled {
            return localHits
        }

        do {
            let liveHits = try await search(query: trimmed, category: category, customConfig: customConfig)
            if !liveHits.isEmpty {
                idx.cacheOnlineResults(liveHits, category: category)
            }
            return Self.mergeLocalAndLiveResults(primary: liveHits, secondary: localHits, limit: 20)
        } catch {
            if !localHits.isEmpty {
                return localHits
            }
            throw error
        }
    }

    /// Fetches and decodes an HTTPS `CurioCatalogManifest` via `NetworkBoundaryGuard` (respecting Offline Mode & SSRF protections).
    public func fetchCatalogManifest(from manifestURL: URL) async throws -> CurioCatalogManifest {
        guard manifestURL.scheme?.lowercased() == "https" else {
            throw CurioCatalogPackError.invalidRemoteURL("Manifest URL must use https://")
        }
        var req = URLRequest(url: manifestURL)
        req.timeoutInterval = 12
        req.setValue("Curio/2.9 (https://curiodb.app; Catalog Pack Sync)", forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let data = try await fetchValidatedCatalogData(request: req, providerName: "Catalog Manifest", timeoutInterval: 12)
        let manifest: CurioCatalogManifest
        do {
            manifest = try JSONDecoder().decode(CurioCatalogManifest.self, from: data)
        } catch {
            throw CurioCatalogPackError.invalidJSON(error.localizedDescription)
        }
        guard manifest.manifestVersion == 1 else {
            throw CurioCatalogPackError.unsupportedSchemaVersion(manifest.manifestVersion)
        }
        return manifest
    }

    /// Downloads raw `.curiocatalog.json` or `.curiocatalog.json.gz` shard bytes via `NetworkBoundaryGuard`.
    public func downloadCatalogPackData(from packURL: URL) async throws -> Data {
        guard packURL.scheme?.lowercased() == "https" else {
            throw CurioCatalogPackError.invalidRemoteURL("Pack URL must use https://")
        }
        var req = URLRequest(url: packURL)
        req.timeoutInterval = 25
        req.setValue("Curio/2.9 (https://curiodb.app; Catalog Pack Sync)", forHTTPHeaderField: "User-Agent")
        req.setValue("application/gzip,application/json,*/*;q=0.5", forHTTPHeaderField: "Accept")
        return try await fetchValidatedCatalogData(request: req, providerName: "Catalog Pack", timeoutInterval: 25)
    }

    public func search(
        query: String,
        category: CatalogCategory,
        customConfig: CustomRESTCatalogConfig? = nil
    ) async throws -> [CatalogSearchItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        if policy.isOfflineModeEnabled {
            policy.recordOutboundAttempt(
                host: "catalog-autofill",
                method: "GET",
                outcome: "Blocked (Offline Mode)",
                wasBlocked: true
            )
            throw CurioSecurityError.offlineModeActive
        }

        switch category {
        case .books:
            var attemptedConfiguredProvider = false
            var primaryProviderError: Error?
            if policy.isProviderEnabled(.googleBooks),
               let gKey = cipher.loadAPIKey(for: .googleBooks),
               !gKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                attemptedConfiguredProvider = true
                do {
                    let items = try await searchGoogleBooks(query: trimmed, apiKey: gKey)
                    if !items.isEmpty {
                        return items
                    }
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    primaryProviderError = error
                }
            }
            let allowOL = policy.isProviderEnabled(.openLibrary)
            let allowAppleBooks = policy.isProviderEnabled(.appleITunes)
            guard allowOL || allowAppleBooks else {
                if let primaryProviderError {
                    throw primaryProviderError
                }
                if attemptedConfiguredProvider {
                    return []
                }
                throw CurioSecurityError.providerDisabled(CatalogProviderID.openLibrary.displayName)
            }
            async let olOutcome: Result<[CatalogSearchItem], Error>? = allowOL ? {
                do { return .success(try await searchOpenLibrary(query: trimmed)) }
                catch { return .failure(error) }
            }() : nil
            async let abOutcome: Result<[CatalogSearchItem], Error>? = allowAppleBooks ? {
                do { return .success(try await searchAppleBooks(query: trimmed)) }
                catch { return .failure(error) }
            }() : nil
            let (olRes, abRes) = await (olOutcome, abOutcome)
            if case .failure(let e) = olRes, e is CancellationError { throw CancellationError() }
            if case .failure(let e) = abRes, e is CancellationError { throw CancellationError() }
            var olItems: [CatalogSearchItem] = []
            var abItems: [CatalogSearchItem] = []
            var anyFallbackSucceeded = false
            var fallbackError: Error?
            if let olRes {
                switch olRes {
                case .success(let list): olItems = list; anyFallbackSucceeded = true
                case .failure(let err): fallbackError = err
                }
            }
            if let abRes {
                switch abRes {
                case .success(let list): abItems = list; anyFallbackSucceeded = true
                case .failure(let err): if fallbackError == nil { fallbackError = err }
                }
            }
            if !anyFallbackSucceeded, let err = primaryProviderError ?? fallbackError {
                throw err
            }
            return Self.mergeBookResults(openLibrary: olItems, appleBooks: abItems)

        case .moviesAndTV:
            var attemptedConfiguredProvider = false
            var primaryProviderError: Error?
            let tmdbKey = cipher.loadAPIKey(for: .tmdb)
            let workerProxy = WebImageDiscoveryService.normalizedWorkerProxyBaseURL(cipher.loadAPIKey(for: .catalogProxyBaseURL))
            let hasTMDBSource = (tmdbKey?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) || (workerProxy != nil)
            if policy.isProviderEnabled(.tmdb), hasTMDBSource {
                attemptedConfiguredProvider = true
                do {
                    let items = try await searchTMDB(
                        query: trimmed,
                        tokenOrKey: tmdbKey,
                        workerProxyBaseURL: workerProxy,
                        workerBearerToken: cipher.loadWorkerAuthBearerToken()
                    )
                    if !items.isEmpty {
                        return items
                    }
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    primaryProviderError = error
                }
            }
            let allowIMDb = policy.isProviderEnabled(.imdb)
            let allowApple = policy.isProviderEnabled(.appleITunes)
            guard allowIMDb || allowApple else {
                if let primaryProviderError {
                    throw primaryProviderError
                }
                if attemptedConfiguredProvider {
                    return []
                }
                throw CurioSecurityError.providerDisabled(CatalogProviderID.imdb.displayName)
            }
            var fallbackError: Error?
            var anyFallbackSucceeded = false
            if allowIMDb {
                do {
                    let imdbItems = try await searchIMDb(query: trimmed, gamesOnly: false)
                    anyFallbackSucceeded = true
                    if !imdbItems.isEmpty {
                        return imdbItems
                    }
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    fallbackError = error
                }
            }
            if allowApple {
                do {
                    return try await searchITunes(query: trimmed, media: "tvShow", entity: "tvSeason", providerLabel: "Apple TV")
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    if !anyFallbackSucceeded {
                        throw primaryProviderError ?? fallbackError ?? error
                    }
                }
            }
            if !anyFallbackSucceeded, let err = primaryProviderError ?? fallbackError {
                throw err
            }
            return []

        case .musicAndVinyl:
            var attemptedEnabledProvider = false
            var lastProviderError: Error?
            if policy.isProviderEnabled(.discogs),
               let discogsToken = cipher.loadAPIKey(for: .discogs),
               !discogsToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                attemptedEnabledProvider = true
                do {
                    let items = try await searchDiscogs(query: trimmed, token: discogsToken)
                    if !items.isEmpty {
                        return items
                    }
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    lastProviderError = error
                }
            }
            if policy.isProviderEnabled(.appleITunes) {
                attemptedEnabledProvider = true
                do {
                    let items = try await searchITunes(query: trimmed, media: "music", entity: "album", providerLabel: "Apple Music / iTunes")
                    if !items.isEmpty {
                        return items
                    }
                    lastProviderError = nil
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    if lastProviderError == nil {
                        lastProviderError = error
                    }
                }
            }
            guard policy.isProviderEnabled(.musicBrainz) else {
                if let lastProviderError {
                    throw lastProviderError
                }
                if attemptedEnabledProvider {
                    return []
                }
                throw CurioSecurityError.providerDisabled(CatalogProviderID.musicBrainz.displayName)
            }
            return try await searchMusicBrainz(query: trimmed)

        case .videoGames:
            let allowIMDb = policy.isProviderEnabled(.imdb)
            let allowWiki = policy.isProviderEnabled(.wikipedia)
            let allowApple = policy.isProviderEnabled(.appleITunes)
            guard allowIMDb || allowWiki || allowApple else {
                throw CurioSecurityError.providerDisabled(CatalogProviderID.imdb.displayName)
            }
            async let imdbRes: Result<[CatalogSearchItem], Error>? = allowIMDb ? {
                do { return .success(try await searchIMDb(query: trimmed, gamesOnly: true)) }
                catch { return .failure(error) }
            }() : nil
            async let wikiRes: Result<[CatalogSearchItem], Error>? = allowWiki ? {
                do { return .success(try await searchWikipedia(query: trimmed)) }
                catch { return .failure(error) }
            }() : nil
            async let appRes: Result<[CatalogSearchItem], Error>? = allowApple ? {
                do { return .success(try await searchITunes(query: trimmed, media: "software", entity: "software", providerLabel: "App Store")) }
                catch { return .failure(error) }
            }() : nil
            let (r1, r2, r3) = await (imdbRes, wikiRes, appRes)
            var merged: [CatalogSearchItem] = []
            var anySucceeded = false
            var firstErr: Error?
            for r in [r1, r2, r3].compactMap({ $0 }) {
                switch r {
                case .success(let items):
                    anySucceeded = true
                    merged.append(contentsOf: items)
                case .failure(let err):
                    if err is CancellationError { throw CancellationError() }
                    if firstErr == nil { firstErr = err }
                }
            }
            if !anySucceeded, let firstErr {
                throw firstErr
            }
            return Self.deduplicateCatalogItems(merged)

        case .generalWiki:
            guard policy.isProviderEnabled(.wikipedia) else {
                throw CurioSecurityError.providerDisabled(CatalogProviderID.wikipedia.displayName)
            }
            return try await searchWikipedia(query: trimmed)

        case .customREST:
            guard policy.isProviderEnabled(.customREST) else {
                throw CurioSecurityError.providerDisabled(CatalogProviderID.customREST.displayName)
            }
            guard let customConfig, !customConfig.endpointTemplate.isEmpty else {
                return []
            }
            return try await searchDeclarativeCustomREST(query: trimmed, config: customConfig)
        }
    }

    /// Downloads cover art through `NetworkBoundaryGuard` and ingests it into `MediaVault`, rejecting 1x1 blank placeholders.
    public func downloadAndIngestArtwork(
        from url: URL,
        into vault: MediaVault,
        encryptionKey: SymmetricKey? = nil
    ) async throws -> MediaReference {
        try Task.checkCancellation()
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("Curio/2.8 (https://curiodb.app; macOS/iOS Collection Database)", forHTTPHeaderField: "User-Agent")
        req.setValue("image/png,image/jpeg,image/webp,image/*;q=0.9,*/*;q=0.5", forHTTPHeaderField: "Accept")
        let (data, http) = try await NetworkBoundaryGuard.secureFetch(request: req, policy: policy, timeoutInterval: 8)
        guard (200..<300).contains(http.statusCode) else {
            throw CurioSecurityError.unsafeURL("Artwork HTTP \(http.statusCode)")
        }
        let filename = url.lastPathComponent.isEmpty ? "cover.jpg" : url.lastPathComponent
        let ref = try vault.ingestImageData(
            data,
            originalFilename: filename,
            encryptionKeyForLockedCollection: encryptionKey
        )
        if ref.width < 8 || ref.height < 8 {
            try? vault.deleteUnreferencedMedia(ref)
            throw CurioSecurityError.invalidImagePayload
        }
        return ref
    }

    /// Downloads `item.artworkURL` first, and if missing or unavailable (e.g. 404 archive shard),
    /// automatically falls back to `WebImageDiscoveryService` within a strict 10s deadline while honoring Task cancellation.
    public func resolveAndIngestArtwork(
        for item: CatalogSearchItem,
        category: CatalogCategory,
        into vault: MediaVault,
        encryptionKey: SymmetricKey? = nil
    ) async -> MediaReference? {
        guard !Task.isCancelled else { return nil }
        let deadline = Date().addingTimeInterval(10.0)

        if let artURL = item.artworkURL {
            do {
                try Task.checkCancellation()
                return try await downloadAndIngestArtwork(
                    from: artURL,
                    into: vault,
                    encryptionKey: encryptionKey
                )
            } catch is CancellationError {
                return nil
            } catch {
                if Task.isCancelled { return nil }
            }
        }

        guard !Task.isCancelled,
              !policy.isOfflineModeEnabled,
              Date() < deadline else {
            return nil
        }
        let fallbackScope: WebImageSearchScope = {
            switch category {
            case .books:
                return .books
            case .moviesAndTV, .videoGames:
                return .film
            case .musicAndVinyl:
                return .music
            case .generalWiki, .customREST:
                return .web
            }
        }()
        let queryParts = [item.title, item.creator].filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let fallbackQuery = queryParts.joined(separator: " ")
        guard !fallbackQuery.isEmpty else { return nil }

        let discovery = WebImageDiscoveryService(cipher: cipher, policy: policy)
        let candidates: [WebImageCandidate]
        do {
            try Task.checkCancellation()
            candidates = try await discovery.searchImages(query: fallbackQuery, scope: fallbackScope)
        } catch {
            return nil
        }

        for candidate in candidates.prefix(2) {
            guard !Task.isCancelled, Date() < deadline else { return nil }
            do {
                try Task.checkCancellation()
                return try await discovery.downloadAndIngest(
                    candidate,
                    into: vault,
                    encryptionKey: encryptionKey
                )
            } catch is CancellationError {
                return nil
            } catch {
                if Task.isCancelled { return nil }
            }
        }
        return nil
    }

    /// Maps a `CatalogSearchItem` onto any collection's `FieldDefinition` schema heuristically.
    public static func applyCatalogItem(
        _ item: CatalogSearchItem,
        coverMedia: MediaReference?,
        to fields: [FieldDefinition],
        existingValues: [UUID: FieldValue] = [:]
    ) -> [UUID: FieldValue] {
        var values = existingValues
        let targetCoverFieldID = (fields.first(where: \.isCoverImage) ?? fields.first(where: { $0.kind == .image }))?.id

        for field in fields where !field.kind.isComputed {
            let lower = field.name.lowercased()
            if field.isPrimaryTitle || lower == "title" || lower == "name" || lower == "album" {
                values[field.id] = .text(item.title)
                continue
            }
            if field.id == targetCoverFieldID, let coverMedia {
                values[field.id] = .media(coverMedia)
                continue
            }
            if lower.contains("author") || lower.contains("artist") || lower.contains("director")
                || lower.contains("creator") || lower.contains("developer") || lower.contains("cast")
                || lower.contains("star") || lower.contains("studio") || lower.contains("publisher") || lower.contains("writer") {
                if field.kind == .text && !item.creator.isEmpty {
                    values[field.id] = .text(item.creator)
                }
                continue
            }
            if lower.contains("year") || lower.contains("released") {
                if let yr = item.year {
                    if field.kind == .integer {
                        values[field.id] = .integer(Int64(yr))
                    } else if field.kind == .decimal {
                        values[field.id] = .decimal(Double(yr))
                    } else if field.kind == .text {
                        values[field.id] = .text(String(yr))
                    }
                }
                continue
            }
            if lower.contains("genre") || lower.contains("category") || lower == "type" || lower == "format" {
                if !item.genre.isEmpty {
                    if field.kind == .multiSelect {
                        values[field.id] = .multiSelect([item.genre])
                    } else if field.kind == .select {
                        // Only assign `.select` if field has matching option or no strict options
                        let opts = field.configuration.inlineOptions
                        if opts.isEmpty || opts.contains(where: { $0.name.caseInsensitiveCompare(item.genre) == .orderedSame }) {
                            values[field.id] = .select(item.genre)
                        }
                    } else if field.kind == .text {
                        values[field.id] = .text(item.genre)
                    }
                }
                continue
            }
            if lower.contains("isbn") || lower.contains("barcode") || lower.contains("catalog") || lower.contains("sku") || lower.contains("imdb") {
                if field.kind == .url && !item.externalURL.isEmpty {
                    values[field.id] = .text(item.externalURL)
                } else if !item.identifierCode.isEmpty && field.kind == .text {
                    values[field.id] = .text(item.identifierCode)
                }
                continue
            }
            if lower.contains("page") || lower.contains("track") || lower.contains("runtime") || lower.contains("episode") {
                if let metric = item.numericMetric {
                    if field.kind == .integer {
                        values[field.id] = .integer(Int64(metric))
                    } else if field.kind == .decimal {
                        values[field.id] = .decimal(Double(metric))
                    }
                }
                continue
            }
            if (lower.contains("price") || lower.contains("value") || lower.contains("cost")),
               let price = item.price,
               (field.kind == .currency || field.kind == .decimal) {
                values[field.id] = .decimal(price)
                continue
            }
            if (lower.contains("note") || lower.contains("summary") || lower.contains("synopsis") || lower.contains("description") || lower.contains("plot")),
               !item.summary.isEmpty,
               (field.kind == .multilineText || field.kind == .text) {
                values[field.id] = .text(item.summary)
                continue
            }
            if field.kind == .url && !item.externalURL.isEmpty {
                values[field.id] = .text(item.externalURL)
            }
        }
        return values
    }

    // MARK: - Zero-Key Connectors (OpenLibrary, Apple Books, IMDb, iTunes, MusicBrainz, Wikipedia)

    private func searchOpenLibrary(query: String) async throws -> [CatalogSearchItem] {
        var comps = URLComponents(string: "https://openlibrary.org/search.json")!
        comps.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "limit", value: "12"),
            URLQueryItem(name: "fields", value: "key,title,author_name,first_publish_year,number_of_pages_median,isbn,subject,cover_i,first_sentence")
        ]
        guard let url = comps.url else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("Curio/2.8 (https://curiodb.app; macOS Collection Manager)", forHTTPHeaderField: "User-Agent")

        let data = try await fetchValidatedCatalogData(request: req, providerName: "OpenLibrary", timeoutInterval: 8)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let docs = root["docs"] as? [[String: Any]] else { return [] }

        return docs.compactMap { doc in
            guard let title = doc["title"] as? String, !title.isEmpty else { return nil }
            let authors = (doc["author_name"] as? [String])?.joined(separator: ", ") ?? ""
            let year = doc["first_publish_year"] as? Int
            let pages = doc["number_of_pages_median"] as? Int
            let isbn = (doc["isbn"] as? [String])?.first ?? ""
            let subjects = (doc["subject"] as? [String])?.first ?? ""
            let firstSentence: String = {
                if let arr = doc["first_sentence"] as? [String], let first = arr.first { return first }
                if let s = doc["first_sentence"] as? String { return s }
                return ""
            }()
            let key = (doc["key"] as? String) ?? UUID().uuidString
            let coverID = doc["cover_i"] as? Int
            let coverURL = coverID.flatMap { URL(string: "https://covers.openlibrary.org/b/id/\($0)-L.jpg?default=false") }
            return CatalogSearchItem(
                id: key,
                providerName: "OpenLibrary",
                title: title,
                creator: authors,
                year: year,
                genre: subjects,
                summary: firstSentence,
                identifierCode: isbn,
                numericMetric: pages,
                externalURL: key.hasPrefix("/") ? "https://openlibrary.org\(key)" : "",
                artworkURL: coverURL
            )
        }
    }

    private func searchAppleBooks(query: String) async throws -> [CatalogSearchItem] {
        var comps = URLComponents(string: "https://itunes.apple.com/search")!
        comps.queryItems = [
            URLQueryItem(name: "term", value: query),
            URLQueryItem(name: "media", value: "ebook"),
            URLQueryItem(name: "entity", value: "ebook"),
            URLQueryItem(name: "limit", value: "10")
        ]
        guard let url = comps.url else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 7
        req.setValue("Curio/2.8 (https://curiodb.app; Native Collection Manager)", forHTTPHeaderField: "User-Agent")

        let data = try await fetchValidatedCatalogData(request: req, providerName: "Apple Books", timeoutInterval: 7)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = root["results"] as? [[String: Any]] else { return [] }

        return results.compactMap { item in
            let title = (item["trackName"] as? String) ?? (item["collectionName"] as? String) ?? ""
            guard !title.isEmpty else { return nil }
            let author = (item["artistName"] as? String) ?? ""
            let genres = (item["genres"] as? [String])?.filter { $0.lowercased() != "books" } ?? []
            let genre = genres.first ?? ""
            let rawDesc = (item["description"] as? String) ?? ""
            let cleanDesc = Self.stripHTMLTags(rawDesc)
            let releaseStr = (item["releaseDate"] as? String) ?? ""
            let year = Int(releaseStr.prefix(4))
            let price = item["price"] as? Double
            let viewURL = (item["trackViewUrl"] as? String) ?? ""
            let artRaw = ((item["artworkUrl100"] as? String) ?? "")
                .replacingOccurrences(of: "100x100bb", with: "1000x1000bb")
            let artURL = artRaw.hasPrefix("https://") ? URL(string: artRaw) : nil

            return CatalogSearchItem(
                id: "applebooks-\((item["trackId"] as? Int) ?? title.hashValue)",
                providerName: "Apple Books",
                title: title,
                creator: author,
                year: year,
                genre: genre,
                summary: cleanDesc,
                price: price,
                externalURL: viewURL,
                artworkURL: artURL
            )
        }
    }

    private static func mergeBookResults(
        openLibrary: [CatalogSearchItem],
        appleBooks: [CatalogSearchItem]
    ) -> [CatalogSearchItem] {
        if openLibrary.isEmpty { return appleBooks }
        if appleBooks.isEmpty { return openLibrary }

        var appleByTitle: [String: CatalogSearchItem] = [:]
        for ab in appleBooks {
            let key = normalizeLookupKey(ab.title)
            if appleByTitle[key] == nil {
                appleByTitle[key] = ab
            }
        }

        var merged: [CatalogSearchItem] = []
        var usedKeys: Set<String> = []

        for var ol in openLibrary {
            let key = normalizeLookupKey(ol.title)
            if let match = appleByTitle[key] {
                // Prefer Apple Books CDN cover when OpenLibrary is missing `cover_i`, and enrich summary/genre/price
                if ol.artworkURL == nil, let abArt = match.artworkURL {
                    ol.artworkURL = abArt
                }
                if ol.summary.isEmpty && !match.summary.isEmpty {
                    ol.summary = match.summary
                }
                if ol.genre.isEmpty && !match.genre.isEmpty {
                    ol.genre = match.genre
                }
                if ol.price == nil, let p = match.price {
                    ol.price = p
                }
            }
            merged.append(ol)
            usedKeys.insert(key)
        }

        for ab in appleBooks {
            let key = normalizeLookupKey(ab.title)
            if !usedKeys.contains(key) {
                merged.append(ab)
                usedKeys.insert(key)
            }
        }

        return Array(merged.prefix(16))
    }

    /// Parses IMDb's official zero-key suggestion JSON (`v3.sg.media-imdb.com/suggestion/x/<query>.json`)
    /// into `CatalogSearchItem` records with normalized high-DPI poster URLs and `https://www.imdb.com/title/tt.../` links.
    public static func parseIMDbSuggestionData(
        _ data: Data,
        gamesOnly: Bool = false
    ) throws -> [CatalogSearchItem] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entries = root["d"] as? [[String: Any]] else {
            return []
        }

        return entries.compactMap { entry in
            guard let id = entry["id"] as? String,
                  let title = entry["l"] as? String,
                  !title.isEmpty else {
                return nil
            }
            // Skip actor/person profiles (`nm...`) in title catalog search
            if id.lowercased().hasPrefix("nm") {
                return nil
            }
            let qid = ((entry["qid"] as? String) ?? (entry["q"] as? String) ?? "").lowercased()
            let isGame = qid.contains("game")
            if gamesOnly && !isGame {
                return nil
            }
            if !gamesOnly && isGame {
                return nil
            }

            let year = entry["y"] as? Int
            let starsOrCreators = (entry["s"] as? String) ?? ""
            let readableType: String = {
                switch qid {
                case "movie", "feature": return "Movie"
                case "tvseries": return "TV Series"
                case "tvminiseries": return "TV Mini-Series"
                case "tvmovie": return "TV Movie"
                case "tvspecial": return "TV Special"
                case "short": return "Short Film"
                case "videogame", "video game": return "Video Game"
                case "video": return "Video"
                default: return qid.isEmpty ? "Film / TV" : qid.capitalized
                }
            }()

            let posterURL: URL? = {
                guard let imgObj = entry["i"] as? [String: Any],
                      let rawImg = imgObj["imageUrl"] as? String else {
                    return nil
                }
                return WebImageDiscoveryService.normalizeIMDbImageURL(rawImg, width: 800)
            }()

            let externalURL = id.lowercased().hasPrefix("tt")
                ? "https://www.imdb.com/title/\(id)/"
                : ""

            return CatalogSearchItem(
                id: id,
                providerName: "IMDb",
                title: title,
                creator: starsOrCreators,
                year: year,
                genre: readableType,
                identifierCode: id,
                externalURL: externalURL,
                artworkURL: posterURL
            )
        }
    }

    private func searchIMDb(query: String, gamesOnly: Bool) async throws -> [CatalogSearchItem] {
        let effectiveTerm = WebImageDiscoveryService.extractIMDbTitleID(from: query) ?? query.lowercased()
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_ "))
        let cleaned = effectiveTerm
            .components(separatedBy: allowed.inverted)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty,
              let encoded = Self.encodeRFC3986QueryComponent(cleaned),
              let url = URL(string: "https://v3.sg.media-imdb.com/suggestion/x/\(encoded).json") else {
            return []
        }

        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("Curio/2.8 (https://curiodb.app; Native Collection Database)", forHTTPHeaderField: "User-Agent")

        let data = try await fetchValidatedCatalogData(request: req, providerName: "IMDb", timeoutInterval: 8)
        return try Self.parseIMDbSuggestionData(data, gamesOnly: gamesOnly)
    }

    private func searchITunes(query: String, media: String, entity: String, providerLabel: String) async throws -> [CatalogSearchItem] {
        var comps = URLComponents(string: "https://itunes.apple.com/search")!
        comps.queryItems = [
            URLQueryItem(name: "term", value: query),
            URLQueryItem(name: "media", value: media),
            URLQueryItem(name: "entity", value: entity),
            URLQueryItem(name: "limit", value: "12")
        ]
        guard let url = comps.url else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("Curio/2.8 (https://curiodb.app; Native Collection Database)", forHTTPHeaderField: "User-Agent")

        let data = try await fetchValidatedCatalogData(request: req, providerName: providerLabel, timeoutInterval: 8)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = root["results"] as? [[String: Any]] else { return [] }

        return results.compactMap { item in
            let title = (item["trackName"] as? String) ?? (item["collectionName"] as? String) ?? ""
            guard !title.isEmpty else { return nil }
            let creator = (item["artistName"] as? String) ?? (item["sellerName"] as? String) ?? ""
            let genre = (item["primaryGenreName"] as? String) ?? ""
            let desc = (item["longDescription"] as? String)
                ?? (item["shortDescription"] as? String)
                ?? Self.stripHTMLTags((item["description"] as? String) ?? "")
            let releaseStr = (item["releaseDate"] as? String) ?? ""
            let year = Int(releaseStr.prefix(4))
            let count = (item["trackCount"] as? Int)
            let price = (item["collectionPrice"] as? Double) ?? (item["trackPrice"] as? Double) ?? (item["price"] as? Double)
            let viewURL = (item["trackViewUrl"] as? String) ?? (item["collectionViewUrl"] as? String) ?? ""
            let art512 = (item["artworkUrl512"] as? String) ?? ""
            let artRaw = ((item["artworkUrl100"] as? String) ?? "")
                .replacingOccurrences(of: "100x100bb", with: "1000x1000bb")
            let chosenArt = artRaw.hasPrefix("https://") ? artRaw : art512
            let artURL = chosenArt.hasPrefix("https://") ? URL(string: chosenArt) : nil

            return CatalogSearchItem(
                id: String((item["trackId"] as? Int) ?? (item["collectionId"] as? Int) ?? title.hashValue),
                providerName: providerLabel,
                title: title,
                creator: creator,
                year: year,
                genre: genre,
                summary: desc,
                numericMetric: count,
                price: price,
                externalURL: viewURL,
                artworkURL: artURL
            )
        }
    }

    private func searchMusicBrainz(query: String) async throws -> [CatalogSearchItem] {
        var comps = URLComponents(string: "https://musicbrainz.org/ws/2/release")!
        comps.queryItems = [
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "fmt", value: "json"),
            URLQueryItem(name: "limit", value: "10")
        ]
        guard let url = comps.url else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("Curio/2.8 (https://curiodb.app)", forHTTPHeaderField: "User-Agent")

        let data = try await fetchValidatedCatalogData(request: req, providerName: "MusicBrainz", timeoutInterval: 8)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let releases = root["releases"] as? [[String: Any]] else { return [] }

        return releases.compactMap { rel in
            guard let id = rel["id"] as? String,
                  let title = rel["title"] as? String else { return nil }
            let credits = (rel["artist-credit"] as? [[String: Any]])?.compactMap { $0["name"] as? String }.joined(separator: ", ") ?? ""
            let dateStr = (rel["date"] as? String) ?? ""
            let year = Int(dateStr.prefix(4))
            let barcode = (rel["barcode"] as? String) ?? ""
            let trackCount = rel["track-count"] as? Int
            return CatalogSearchItem(
                id: id,
                providerName: "MusicBrainz",
                title: title,
                creator: credits,
                year: year,
                identifierCode: barcode,
                numericMetric: trackCount,
                externalURL: "https://musicbrainz.org/release/\(id)",
                artworkURL: URL(string: "https://coverartarchive.org/release/\(id)/front-500")
            )
        }
    }

    private func searchWikipedia(query: String) async throws -> [CatalogSearchItem] {
        var comps = URLComponents(string: "https://en.wikipedia.org/w/api.php")!
        comps.queryItems = [
            URLQueryItem(name: "action", value: "query"),
            URLQueryItem(name: "generator", value: "search"),
            URLQueryItem(name: "gsrsearch", value: query),
            URLQueryItem(name: "gsrlimit", value: "10"),
            URLQueryItem(name: "prop", value: "pageimages|extracts|info"),
            URLQueryItem(name: "inprop", value: "url"),
            URLQueryItem(name: "exintro", value: "1"),
            URLQueryItem(name: "explaintext", value: "1"),
            URLQueryItem(name: "exsentences", value: "3"),
            URLQueryItem(name: "piprop", value: "thumbnail"),
            URLQueryItem(name: "pithumbsize", value: "800"),
            URLQueryItem(name: "format", value: "json")
        ]
        guard let url = comps.url else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("Curio/2.8 (https://curiodb.app; macOS Collection Manager)", forHTTPHeaderField: "User-Agent")

        let data = try await fetchValidatedCatalogData(request: req, providerName: "Wikipedia", timeoutInterval: 8)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let qObj = root["query"] as? [String: Any],
              let pages = qObj["pages"] as? [String: [String: Any]] else { return [] }

        return pages.values
            .sorted { (($0["index"] as? Int) ?? 99) < (($1["index"] as? Int) ?? 99) }
            .compactMap { page in
                guard let title = page["title"] as? String else { return nil }
                let extract = (page["extract"] as? String) ?? ""
                let fullURL = (page["fullurl"] as? String) ?? ""
                let thumb = ((page["thumbnail"] as? [String: Any])?["source"] as? String).flatMap {
                    ($0.hasPrefix("https://") && !$0.lowercased().hasSuffix(".svg")) ? URL(string: $0) : nil
                }
                return CatalogSearchItem(
                    id: String((page["pageid"] as? Int) ?? title.hashValue),
                    providerName: "Wikipedia",
                    title: title,
                    summary: extract,
                    externalURL: fullURL,
                    artworkURL: thumb
                )
            }
    }

    // MARK: - Keychain-Backed Pro Connectors

    private func searchTMDB(
        query: String,
        tokenOrKey: String?,
        workerProxyBaseURL: URL? = nil,
        workerBearerToken: String? = nil
    ) async throws -> [CatalogSearchItem] {
        let req: URLRequest = try {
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
            guard let tokenOrKey, !tokenOrKey.isEmpty else {
                throw CurioSecurityError.providerDisabled("TMDB")
            }
            var comps = URLComponents(string: "https://api.themoviedb.org/3/search/multi")!
            var items = [URLQueryItem(name: "query", value: query)]
            let isBearer = tokenOrKey.count > 45
            if !isBearer {
                items.append(URLQueryItem(name: "api_key", value: tokenOrKey))
            }
            comps.queryItems = items
            guard let url = comps.url else { throw CurioSecurityError.unsafeURL("Invalid TMDB URL.") }
            var r = URLRequest(url: url)
            if isBearer {
                r.setValue("Bearer \(tokenOrKey)", forHTTPHeaderField: "Authorization")
            }
            return r
        }()

        let data = try await fetchValidatedCatalogData(request: req, providerName: "TMDB", timeoutInterval: 10)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = root["results"] as? [[String: Any]] else { return [] }

        return results.compactMap { r in
            let title = (r["title"] as? String) ?? (r["name"] as? String) ?? ""
            guard !title.isEmpty else { return nil }
            let dateStr = (r["release_date"] as? String) ?? (r["first_air_date"] as? String) ?? ""
            let year = Int(dateStr.prefix(4))
            let overview = (r["overview"] as? String) ?? ""
            let poster = (r["poster_path"] as? String).flatMap { URL(string: "https://image.tmdb.org/t/p/w780\($0)") }
            let mediaType = (r["media_type"] as? String)?.capitalized ?? "Film"
            let tmdbID = (r["id"] as? Int).map(String.init) ?? ""
            let rawMedia = ((r["media_type"] as? String) ?? "movie").lowercased() == "tv" ? "tv" : "movie"
            let extURL = tmdbID.isEmpty ? "" : "https://www.themoviedb.org/\(rawMedia)/\(tmdbID)"
            return CatalogSearchItem(
                id: tmdbID.isEmpty ? String(title.hashValue) : tmdbID,
                providerName: "TMDB",
                title: title,
                year: year,
                genre: mediaType,
                summary: overview,
                identifierCode: tmdbID,
                externalURL: extURL,
                artworkURL: poster
            )
        }
    }

    private func searchDiscogs(query: String, token: String) async throws -> [CatalogSearchItem] {
        var comps = URLComponents(string: "https://api.discogs.com/database/search")!
        comps.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "type", value: "release"),
            URLQueryItem(name: "per_page", value: "12")
        ]
        guard let url = comps.url else { return [] }
        var req = URLRequest(url: url)
        req.setValue("Discogs token=\(token)", forHTTPHeaderField: "Authorization")
        req.setValue("Curio/2.8", forHTTPHeaderField: "User-Agent")

        let data = try await fetchValidatedCatalogData(request: req, providerName: "Discogs", timeoutInterval: 10)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = root["results"] as? [[String: Any]] else { return [] }

        return results.compactMap { r in
            guard let fullTitle = r["title"] as? String else { return nil }
            let parts = fullTitle.components(separatedBy: " - ")
            let artist = parts.count > 1 ? parts[0] : ""
            let album = parts.count > 1 ? parts.dropFirst().joined(separator: " - ") : fullTitle
            let year: Int?
            if let yInt = r["year"] as? Int { year = yInt }
            else if let yStr = r["year"] as? String { year = Int(yStr) }
            else { year = nil }
            let genre = (r["genre"] as? [String])?.first ?? ""
            let catno = (r["catno"] as? String) ?? ""
            let cover = (r["cover_image"] as? String).flatMap { $0.hasPrefix("https://") ? URL(string: $0) : nil }
            return CatalogSearchItem(
                id: String((r["id"] as? Int) ?? fullTitle.hashValue),
                providerName: "Discogs",
                title: album,
                creator: artist,
                year: year,
                genre: genre,
                identifierCode: catno,
                artworkURL: cover
            )
        }
    }

    private func searchGoogleBooks(query: String, apiKey: String) async throws -> [CatalogSearchItem] {
        var comps = URLComponents(string: "https://www.googleapis.com/books/v1/volumes")!
        comps.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "maxResults", value: "12"),
            URLQueryItem(name: "key", value: apiKey)
        ]
        guard let url = comps.url else { return [] }
        let data = try await fetchValidatedCatalogData(request: URLRequest(url: url), providerName: "Google Books", timeoutInterval: 10)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = root["items"] as? [[String: Any]] else { return [] }

        return items.compactMap { item in
            guard let info = item["volumeInfo"] as? [String: Any],
                  let title = info["title"] as? String else { return nil }
            let authors = (info["authors"] as? [String])?.joined(separator: ", ") ?? ""
            let pubDate = (info["publishedDate"] as? String) ?? ""
            let year = Int(pubDate.prefix(4))
            let pages = info["pageCount"] as? Int
            let desc = (info["description"] as? String) ?? ""
            let cat = (info["categories"] as? [String])?.first ?? ""
            let isbn = ((info["industryIdentifiers"] as? [[String: Any]])?.first?["identifier"] as? String) ?? ""
            let thumbRaw = ((info["imageLinks"] as? [String: Any])?["thumbnail"] as? String)?
                .replacingOccurrences(of: "http://", with: "https://")
                .replacingOccurrences(of: "&edge=curl", with: "")
            return CatalogSearchItem(
                id: (item["id"] as? String) ?? UUID().uuidString,
                providerName: "Google Books",
                title: title,
                creator: authors,
                year: year,
                genre: cat,
                summary: desc,
                identifierCode: isbn,
                numericMetric: pages,
                externalURL: (info["infoLink"] as? String) ?? "",
                artworkURL: thumbRaw.flatMap(URL.init(string:))
            )
        }
    }

    // MARK: - Declarative Custom HTTPS JSON Connector (Zero `eval()`)

    public static let strictRFC3986UnreservedCharacters: CharacterSet = {
        var cs = CharacterSet.alphanumerics
        cs.insert(charactersIn: "-._~")
        return cs
    }()

    public static func encodeRFC3986QueryComponent(_ raw: String) -> String? {
        raw.addingPercentEncoding(withAllowedCharacters: strictRFC3986UnreservedCharacters)
    }

    public func searchDeclarativeCustomREST(
        query: String,
        config: CustomRESTCatalogConfig
    ) async throws -> [CatalogSearchItem] {
        guard let encodedQuery = Self.encodeRFC3986QueryComponent(query) else {
            return []
        }
        let expanded = config.endpointTemplate.replacingOccurrences(of: "{{query}}", with: encodedQuery)
        guard let url = URL(string: expanded) else {
            throw CurioSecurityError.unsafeURL("Malformed custom endpoint URL.")
        }
        let data = try await fetchValidatedCatalogData(request: URLRequest(url: url), providerName: config.name, timeoutInterval: 10)
        let json = try JSONSerialization.jsonObject(with: data)

        let rawItems: [Any]
        if config.resultsArrayPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            rawItems = (json as? [Any]) ?? []
        } else {
            rawItems = (Self.resolveJSONDotPath(config.resultsArrayPath, in: json) as? [Any]) ?? []
        }

        return rawItems.prefix(25).compactMap { entry in
            let title = Self.stringAtDotPath(config.titlePath, in: entry)
            guard !title.isEmpty else { return nil }
            let subtitle = Self.stringAtDotPath(config.subtitlePath, in: entry)
            let yrStr = Self.stringAtDotPath(config.yearPath, in: entry)
            let desc = Self.stringAtDotPath(config.descriptionPath, in: entry)
            let imgStr = Self.stringAtDotPath(config.imageURLPath, in: entry)
                .replacingOccurrences(of: "http://", with: "https://")
            let imgURL = imgStr.hasPrefix("https://") ? URL(string: imgStr) : nil
            return CatalogSearchItem(
                providerName: config.name,
                title: title,
                creator: subtitle,
                year: Int(yrStr.prefix(4)),
                summary: desc,
                artworkURL: imgURL
            )
        }
    }

    public static func resolveJSONDotPath(_ path: String, in object: Any) -> Any? {
        let parts = path.split(separator: ".").map(String.init)
        var current: Any? = object
        for part in parts {
            if let dict = current as? [String: Any] {
                current = dict[part]
            } else if let arr = current as? [Any], let idx = Int(part), idx >= 0, idx < arr.count {
                current = arr[idx]
            } else {
                return nil
            }
        }
        return current
    }

    public static func stringAtDotPath(_ path: String, in object: Any) -> String {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let val = resolveJSONDotPath(trimmed, in: object) else { return "" }
        if let s = val as? String { return s }
        if let n = val as? NSNumber { return n.stringValue }
        if let arr = val as? [String] { return arr.joined(separator: ", ") }
        return ""
    }

    // MARK: - Formatting & Deduplication Helpers

    private static func stripHTMLTags(_ raw: String) -> String {
        guard !raw.isEmpty else { return "" }
        let withoutTags = raw.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        return withoutTags
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func normalizeLookupKey(_ title: String) -> String {
        title
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9]", with: "", options: .regularExpression)
    }

    internal static func parseRetryAfterDelaySeconds(from response: HTTPURLResponse, defaultDelay: TimeInterval = 0.5) -> TimeInterval {
        guard let raw = response.value(forHTTPHeaderField: "Retry-After")?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return defaultDelay
        }
        if let secs = Double(raw), secs.isFinite {
            return min(max(secs, 0.2), 3.0)
        }
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = TimeZone(secondsFromGMT: 0)
        fmt.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        if let retryDate = fmt.date(from: raw) {
            return min(max(retryDate.timeIntervalSinceNow, 0.2), 3.0)
        }
        return defaultDelay
    }

    internal static func makeCatalogHTTPError(providerName: String, statusCode: Int) -> NSError {
        let message: String
        switch statusCode {
        case 401, 403:
            message = "\(providerName) rejected the configured API key or authorization (HTTP \(statusCode))."
        case 429:
            message = "\(providerName) rate limit reached (HTTP 429). Try again shortly."
        default:
            message = "\(providerName) returned HTTP \(statusCode)."
        }
        return NSError(
            domain: "CurioCatalog",
            code: statusCode,
            userInfo: [NSLocalizedDescriptionKey: message]
        )
    }

    private func fetchValidatedCatalogData(
        request: URLRequest,
        providerName: String = "Catalog endpoint",
        timeoutInterval: TimeInterval = 8
    ) async throws -> Data {
        try Task.checkCancellation()
        let (firstData, firstHTTP) = try await NetworkBoundaryGuard.secureFetch(
            request: request,
            policy: policy,
            timeoutInterval: timeoutInterval
        )
        if (200..<300).contains(firstHTTP.statusCode) {
            return firstData
        }
        if firstHTTP.statusCode == 429 || firstHTTP.statusCode == 503 {
            try Task.checkCancellation()
            let boundedSeconds = Self.parseRetryAfterDelaySeconds(from: firstHTTP, defaultDelay: 0.45)
            try await Task.sleep(nanoseconds: UInt64(boundedSeconds * 1_000_000_000))
            try Task.checkCancellation()
            let (retryData, retryHTTP) = try await NetworkBoundaryGuard.secureFetch(
                request: request,
                policy: policy,
                timeoutInterval: timeoutInterval
            )
            if (200..<300).contains(retryHTTP.statusCode) {
                return retryData
            }
            throw Self.makeCatalogHTTPError(providerName: providerName, statusCode: retryHTTP.statusCode)
        }
        throw Self.makeCatalogHTTPError(providerName: providerName, statusCode: firstHTTP.statusCode)
    }

    private static func mergeLocalAndLiveResults(
        primary: [CatalogSearchItem],
        secondary: [CatalogSearchItem],
        limit: Int
    ) -> [CatalogSearchItem] {
        if primary.isEmpty { return Array(secondary.prefix(limit)) }
        if secondary.isEmpty { return Array(primary.prefix(limit)) }

        var merged: [CatalogSearchItem] = []
        var indexByKey: [String: Int] = [:]

        for item in primary + secondary {
            let idKey = item.identifierCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let titleKey = normalizeLookupKey(item.title)
            let compositeKey = !idKey.isEmpty ? "id:\(idKey)" : "t:\(titleKey)"
            guard !titleKey.isEmpty else { continue }

            if let idx = indexByKey[compositeKey] ?? indexByKey["t:\(titleKey)"] {
                if merged[idx].artworkURL == nil, let art = item.artworkURL {
                    merged[idx].artworkURL = art
                }
                if merged[idx].creator.isEmpty && !item.creator.isEmpty {
                    merged[idx].creator = item.creator
                }
                if merged[idx].summary.isEmpty && !item.summary.isEmpty {
                    merged[idx].summary = item.summary
                }
                if merged[idx].year == nil, let yr = item.year {
                    merged[idx].year = yr
                }
                if merged[idx].identifierCode.isEmpty && !item.identifierCode.isEmpty {
                    merged[idx].identifierCode = item.identifierCode
                }
                if merged[idx].numericMetric == nil, let m = item.numericMetric {
                    merged[idx].numericMetric = m
                }
            } else {
                let newIdx = merged.count
                merged.append(item)
                indexByKey[compositeKey] = newIdx
                indexByKey["t:\(titleKey)"] = newIdx
            }
        }
        return Array(merged.prefix(limit))
    }

    private static func deduplicateCatalogItems(_ items: [CatalogSearchItem]) -> [CatalogSearchItem] {
        var indexByKey: [String: Int] = [:]
        var unique: [CatalogSearchItem] = []
        for item in items {
            let key = normalizeLookupKey(item.title)
            guard !key.isEmpty else { continue }
            if let existingIdx = indexByKey[key] {
                if unique[existingIdx].artworkURL == nil, let art = item.artworkURL {
                    unique[existingIdx].artworkURL = art
                }
                if unique[existingIdx].summary.isEmpty && !item.summary.isEmpty {
                    unique[existingIdx].summary = item.summary
                }
            } else {
                indexByKey[key] = unique.count
                unique.append(item)
            }
        }
        return Array(unique.prefix(16))
    }
}
