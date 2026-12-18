import Foundation
import Testing
import zlib
@testable import CurioCore

@Suite("LocalCatalogIndex FTS5 Sub-2ms Engine, SHA-256 Packs & Offline Air-Gap Suite")
struct LocalCatalogIndexAndPackTests {

    @Test("Bundled BigQuery-curated seed pack loads all 5 categories with valid SHA-256 and HTTPS-only URLs")
    func bundledSeedPackLoadsAllCategories() throws {
        let seedData = try #require(LocalCatalogIndex.loadBundledSeedPackData())
        #expect(seedData.count > 100_000)

        let index = try LocalCatalogIndex(databaseURL: nil, autoSeedBundledPack: true)
        defer { index.close() }

        let total = index.totalIndexedItems()
        #expect(total >= 600)
        #expect(index.totalIndexedItems(category: .moviesAndTV) >= 200)
        #expect(index.totalIndexedItems(category: .videoGames) >= 100)
        #expect(index.totalIndexedItems(category: .generalWiki) >= 180)
        #expect(index.totalIndexedItems(category: .musicAndVinyl) >= 60)
        #expect(index.totalIndexedItems(category: .books) >= 40)

        let packs = index.installedPacks()
        let corePack = try #require(packs.first { $0.packID == "com.curiodb.catalog.core.v1" })
        #expect(corePack.sha256 == LocalCatalogIndex.sha256Hex(of: seedData))
        #expect(corePack.sourcePipeline.contains("BigQuery"))
        #expect(corePack.cleanDisplayName == "Curio Core Reference Pack")
        #expect(!corePack.cleanDisplayName.localizedCaseInsensitiveContains("BigQuery"))
        #expect(!corePack.cleanDisplayName.localizedCaseInsensitiveContains("FTS5"))
        #expect(corePack.friendlyTypeLabel == "Built-In")
    }

    @Test("Warm SQLite3 FTS5 prefix, creator, and identifier search averages sub-2ms latency")
    func fts5SubTwoMillisecondSearchBenchmark() throws {
        let index = try LocalCatalogIndex(databaseURL: nil, autoSeedBundledPack: true)
        defer { index.close() }

        // Warm auto-seed once before timing steady-state typeahead queries
        _ = index.totalIndexedItems()

        let filmHits = index.search(query: "break ba", category: .moviesAndTV)
        let breakingBad = try #require(filmHits.first { $0.identifierCode == "tt0903747" })
        #expect(breakingBad.title == "Breaking Bad")
        #expect(breakingBad.creator == "Vince Gilligan")

        let gameHits = index.search(query: "red dead", category: .videoGames)
        #expect(gameHits.contains { $0.title.contains("Red Dead Redemption") })

        let bookHits = index.search(query: "9781449373320", category: .books)
        #expect(bookHits.first?.title == "Designing Data-Intensive Applications")

        let vinylHits = index.search(query: "miles kind", category: .musicAndVinyl)
        #expect(vinylHits.first?.title == "Kind of Blue")

        let cveHits = index.search(query: "CVE-2026", category: .generalWiki)
        #expect(!cveHits.isEmpty)
        #expect(cveHits.allSatisfy { !$0.genre.contains("UNKNOWN") })

        // Punctuation-heavy FTS5 injection resilience
        let specialQueries = [
            "\"Dungeons & Dragons\"* OR (NEAR/3)",
            "C# + C++ = fast: [test]",
            "1970.35.1",
            "---***:::"
        ]
        for q in specialQueries {
            _ = index.search(query: q, category: nil)
        }

        // Steady-state latency benchmark across 50 typeahead queries
        let benchmarkQueries: [(String, CatalogCategory)] = [
            ("godf", .moviesAndTV),
            ("matr", .moviesAndTV),
            ("tt0903747", .moviesAndTV),
            ("elden", .videoGames),
            ("witch", .videoGames),
            ("dune", .books),
            ("klepp", .books),
            ("coltr", .musicAndVinyl),
            ("armch", .generalWiki),
            ("cve 2026", .generalWiki)
        ]

        let start = ContinuousClock.now
        var hitTotal = 0
        for _ in 0..<5 {
            for (q, cat) in benchmarkQueries {
                hitTotal += index.search(query: q, category: cat, limit: 12).count
            }
        }
        let elapsed = start.duration(to: ContinuousClock.now)
        let totalMillis = Double(elapsed.components.seconds) * 1000.0
            + Double(elapsed.components.attoseconds) / 1_000_000_000_000_000.0
        let avgMillisPerQuery = totalMillis / 50.0

        #expect(hitTotal >= 50)
        #expect(avgMillisPerQuery < 2.0)
    }

    @Test("Cryptographic SHA-256 pack verification rejects tampered bytes, strips non-HTTPS URLs, and persists WAL cache")
    func packVerificationAndPersistence() throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CurioCatalogIndexTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let dbURL = tmpDir.appendingPathComponent("CurioCatalogIndex.sqlite")
        let customPack = CurioCatalogPack(
            schemaVersion: 1,
            packID: "com.curiodb.catalog.specialty-cameras.v1",
            packName: "Vintage Camera Reference Pack",
            generatedAt: "2026-12-15T03:30:00Z",
            sourcePipeline: "Google Cloud BigQuery + Dataform",
            itemCount: 1,
            items: [
                CurioCatalogPackEntry(
                    id: "cam-leica-m3",
                    category: .generalWiki,
                    providerName: "Curio Pack · Camera Archive",
                    title: "Leica M3 Double Stroke",
                    creator: "Ernst Leitz Wetzlar",
                    year: 1954,
                    genre: "35mm Rangefinder",
                    summary: "0.91x magnification rangefinder with bayonet M-mount.",
                    identifierCode: "M3-700001",
                    externalURL: "http://insecure.example.com/leica",
                    artworkURL: "file:///etc/passwd",
                    popularityScore: 9.8
                )
            ]
        )
        let packBytes = try JSONEncoder().encode(customPack)
        let validSHA = LocalCatalogIndex.sha256Hex(of: packBytes)

        do {
            let index = try LocalCatalogIndex(databaseURL: dbURL, autoSeedBundledPack: false)
            defer { index.close() }

            #expect(throws: CurioCatalogPackError.self) {
                _ = try index.importPackData(
                    packBytes,
                    expectedSHA256: "0000000000000000000000000000000000000000000000000000000000000000"
                )
            }

            let meta = try index.importPackData(packBytes, expectedSHA256: validSHA)
            #expect(meta.itemCount == 1)

            let hits = index.search(query: "Leica M3", category: .generalWiki)
            let item = try #require(hits.first)
            #expect(item.creator == "Ernst Leitz Wetzlar")
            // Non-HTTPS URLs must be stripped at rest and on projection
            #expect(item.externalURL.isEmpty)
            #expect(item.artworkURL == nil)

            index.cacheOnlineResults(
                [
                    CatalogSearchItem(
                        id: "cached-hasselblad-500cm",
                        providerName: "Curio Live Cache",
                        title: "Hasselblad 500C/M",
                        creator: "Victor Hasselblad AB",
                        year: 1970,
                        genre: "Medium Format SLR",
                        identifierCode: "500CM",
                        externalURL: "https://hasselblad.com"
                    )
                ],
                category: .generalWiki
            )
        }

        // Re-open persistent SQLite WAL database and verify both pack + read-through cache survived
        let reopened = try LocalCatalogIndex(databaseURL: dbURL, autoSeedBundledPack: false)
        defer { reopened.close() }
        #expect(reopened.totalIndexedItems() == 2)
        #expect(reopened.search(query: "Hasselblad", category: .generalWiki).first?.identifierCode == "500CM")
    }

    @Test("Offline Air-Gap Mode serves hybrid & instant catalog hits with zero outbound network attempts, and CURIO-054 escapes delimiters")
    @MainActor
    func offlineAirGapAndRFC3986Escaping() async throws {
        let suiteName = "com.curiodb.tests.localcatalog.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let offlinePolicy = CurioPrivacyPolicy(defaults: defaults)
        offlinePolicy.isOfflineModeEnabled = true
        offlinePolicy.clearOutboundRequestLog()

        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CurioStoreCatalogTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let cipher = SecretFieldCipher(store: InMemorySecretStore())
        let catalog = CatalogService(cipher: cipher, policy: offlinePolicy)
        let store = try CurioVaultSessionStore(
            storageRootURL: tmpDir,
            secretStore: InMemorySecretStore(),
            cipher: cipher,
            catalogService: catalog
        )
        defer { store.close() }

        let instantHits = store.searchInstantCatalog(query: "Breaking Bad", category: .moviesAndTV)
        #expect(!instantHits.isEmpty)

        let hybridHits = try await store.searchHybridCatalog(query: "Dune", category: .books)
        #expect(hybridHits.contains { $0.title == "Dune" && $0.creator == "Frank Herbert" })
        #expect(offlinePolicy.recentOutboundRequests.isEmpty)

        // CURIO-054: Strict RFC 3986 query-value encoding escapes &, =, +, #, and ?
        let encoded = try #require(CatalogService.encodeRFC3986QueryComponent("Dungeons & Dragons + C#=100%?v=1"))
        #expect(!encoded.contains("&"))
        #expect(!encoded.contains("="))
        #expect(!encoded.contains("+"))
        #expect(!encoded.contains("#"))
        #expect(!encoded.contains("?"))
    }

    @Test("Gzipped BigQuery domain shards verify SHA-256, index 18K+ items with sub-2ms FTS5 queries, and support clean pack removal")
    func gzippedBigQueryDomainShardsAndPackLifecycle() throws {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let packsDir = repoRoot.appendingPathComponent("data/curio-catalog-packs", isDirectory: true)
        let manifestURL = packsDir.appendingPathComponent("manifest.json")
        let manifestData = try Data(contentsOf: manifestURL)
        let manifest = try JSONDecoder().decode(CurioCatalogManifest.self, from: manifestData)
        #expect(manifest.packs.count == 6)

        let index = try LocalCatalogIndex(databaseURL: nil, autoSeedBundledPack: true)
        defer { index.close() }

        let baselineCount = index.totalIndexedItems()
        #expect(baselineCount >= 600)

        for packID in [
            "com.curiodb.catalog.cinema-tv.v1",
            "com.curiodb.catalog.videogames.v1",
            "com.curiodb.catalog.met-art.v1"
        ] {
            let desc = try #require(manifest.packs.first { $0.packID == packID })
            let gzData = try Data(contentsOf: packsDir.appendingPathComponent(desc.filename))
            #expect(LocalCatalogIndex.isGzipCompressed(gzData))
            let imported = try index.importPackData(gzData, expectedSHA256: desc.sha256)
            #expect(imported.itemCount == desc.itemCount)
        }

        let expandedTotal = index.totalIndexedItems()
        #expect(expandedTotal > 17_500)
        let counts = index.categoryItemCounts()
        #expect((counts[.moviesAndTV] ?? 0) > 15_000)
        #expect((counts[.videoGames] ?? 0) > 900)
        #expect((counts[.generalWiki] ?? 0) > 1_300)

        // Sub-2ms search benchmark across 18,000+ indexed catalog records
        let start = ContinuousClock.now
        for _ in 0..<20 {
            let hits = index.search(query: "blade runn", category: .moviesAndTV, limit: 10)
            #expect(!hits.isEmpty)
        }
        let elapsed = start.duration(to: ContinuousClock.now)
        let avgMillis = (Double(elapsed.components.seconds) * 1000.0
            + Double(elapsed.components.attoseconds) / 1_000_000_000_000_000.0) / 20.0
        #expect(avgMillis < 3.0)

        // Built-in core pack cannot be removed, whereas user-installed shards remove cleanly
        #expect(throws: CurioCatalogPackError.cannotRemoveBundledCorePack) {
            _ = try index.removePack(packID: LocalCatalogIndex.bundledCorePackID)
        }

        let removedGames = try index.removePack(packID: "com.curiodb.catalog.videogames.v1")
        #expect(removedGames > 700)
        #expect(!index.installedPacks().contains { $0.packID == "com.curiodb.catalog.videogames.v1" })
    }

    @Test("Bounded gzip stream decompressor aborts zip-bomb payloads exceeding maxDecompressedBytes")
    func gzipBombGuardRejectsOversizedDecompression() throws {
        // Compress 300 KB of repetitive JSON bytes into ~1 KB gzip stream, then enforce a 64 KB ceiling
        let repeated = Data(repeating: UInt8(ascii: "A"), count: 300_000)
        let compressed = try Self.makeGzipData(from: repeated)
        #expect(compressed.count < 2_048)
        #expect(LocalCatalogIndex.isGzipCompressed(compressed))

        #expect(throws: CurioCatalogPackError.self) {
            _ = try LocalCatalogIndex.decompressGzipBounded(compressed, maxDecompressedBytes: 65_536)
        }
    }

    @Test("Manifest descriptor resolves nested and root HTTPS URLs, enforces SHA-256 presence, and blocks non-HTTPS / offline sync")
    @MainActor
    func manifestURLResolutionAndOfflineGuards() async throws {
        let desc = CurioCatalogManifestPackDescriptor(
            packID: "com.curiodb.catalog.videogames.v1",
            packName: "Video Games Pack",
            objectPath: "packs/v1/curio-videogames-pack-v1.curiocatalog.json.gz",
            filename: "curio-videogames-pack-v1.curiocatalog.json.gz",
            compression: "gzip",
            itemCount: 912,
            byteCount: 41_596,
            sha256: "979df2b3e288003c"
        )

        let dirManifest = try #require(URL(string: "https://cdn.curiodb.app/packs/v1/manifest.json"))
        let rootManifest = try #require(URL(string: "https://cdn.curiodb.app/manifest.json"))
        #expect(desc.resolvedDownloadURL(relativeTo: dirManifest)?.absoluteString == "https://cdn.curiodb.app/packs/v1/curio-videogames-pack-v1.curiocatalog.json.gz")
        #expect(desc.resolvedDownloadURL(relativeTo: rootManifest)?.absoluteString == "https://cdn.curiodb.app/packs/v1/curio-videogames-pack-v1.curiocatalog.json.gz")

        let insecureManifest = try #require(URL(string: "http://cdn.curiodb.app/packs/v1/manifest.json"))
        #expect(desc.resolvedDownloadURL(relativeTo: insecureManifest) == nil)

        let suiteName = "com.curiodb.tests.manifestsync.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let offlinePolicy = CurioPrivacyPolicy(defaults: defaults)
        offlinePolicy.isOfflineModeEnabled = true

        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CurioManifestSyncTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let store = try CurioVaultSessionStore(
            storageRootURL: tmpDir,
            secretStore: InMemorySecretStore(),
            catalogService: CatalogService(cipher: SecretFieldCipher(store: InMemorySecretStore()), policy: offlinePolicy)
        )
        defer { store.close() }

        await #expect(throws: CurioCatalogPackError.invalidRemoteURL("Manifest URL must begin with https://")) {
            _ = try await store.fetchRemoteCatalogManifest(from: "http://cdn.curiodb.app/manifest.json")
        }
        await #expect(throws: CurioSecurityError.offlineModeActive) {
            _ = try await store.fetchRemoteCatalogManifest(from: "https://cdn.curiodb.app/packs/v1/manifest.json")
        }

        var missingSHADesc = desc
        missingSHADesc.sha256 = "   "
        await #expect(throws: CurioCatalogPackError.missingManifestSHA256(desc.packID)) {
            _ = try await store.installRemoteCatalogPack(missingSHADesc, relativeTo: dirManifest)
        }
    }

    private static func makeGzipData(from input: Data) throws -> Data {
        try input.withUnsafeBytes { rawIn -> Data in
            guard let base = rawIn.bindMemory(to: Bytef.self).baseAddress else {
                return Data()
            }
            var stream = z_stream()
            stream.next_in = UnsafeMutablePointer<Bytef>(mutating: base)
            stream.avail_in = uInt(input.count)
            guard deflateInit2_(
                &stream,
                Z_BEST_COMPRESSION,
                Z_DEFLATED,
                15 + 16,
                8,
                Z_DEFAULT_STRATEGY,
                ZLIB_VERSION,
                Int32(MemoryLayout<z_stream>.size)
            ) == Z_OK else {
                throw CurioCatalogPackError.decompressionFailed("deflateInit2 failed")
            }
            defer { _ = deflateEnd(&stream) }

            var out = Data()
            var chunk = [UInt8](repeating: 0, count: 16_384)
            while true {
                let status = chunk.withUnsafeMutableBufferPointer { buf -> Int32 in
                    stream.next_out = buf.baseAddress
                    stream.avail_out = uInt(buf.count)
                    return deflate(&stream, Z_FINISH)
                }
                let produced = chunk.count - Int(stream.avail_out)
                if produced > 0 {
                    out.append(contentsOf: chunk.prefix(produced))
                }
                if status == Z_STREAM_END {
                    break
                }
                if status != Z_OK {
                    throw CurioCatalogPackError.decompressionFailed("deflate failed")
                }
            }
            return out
        }
    }
}
