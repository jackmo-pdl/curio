import CryptoKit
import CurioCore
import Foundation
#if !CURIO_APP_STORE
import Network
#endif
import Observation
@testable import Curio

// MARK: - HTTP Request / Response Value Types for Deterministic Testing & Loopback Serving

public struct DataBridgeHTTPRequest: Sendable {
    public var method: String
    public var rawTarget: String
    public var headers: [String: String]
    public var body: Data

    public init(
        method: String,
        rawTarget: String,
        headers: [String: String] = [:],
        body: Data = Data()
    ) {
        self.method = method.uppercased()
        self.rawTarget = rawTarget
        var lowerHeaders: [String: String] = [:]
        for (k, v) in headers {
            lowerHeaders[k.lowercased()] = v
        }
        self.headers = lowerHeaders
        self.body = body
    }
}

public struct DataBridgeHTTPResponse: Sendable {
    public var statusCode: Int
    public var statusText: String
    public var contentType: String
    public var body: Data

    public static func json(_ status: Int, _ object: Any) -> DataBridgeHTTPResponse {
        let sanitized = FieldValue.sanitizeJSONValue(object)
        let data = JSONSerialization.isValidJSONObject(sanitized)
            ? ((try? JSONSerialization.data(withJSONObject: sanitized, options: [.prettyPrinted, .sortedKeys])) ?? Data("{}".utf8))
            : Data("{}".utf8)
        return DataBridgeHTTPResponse(
            statusCode: status,
            statusText: reasonPhrase(for: status),
            contentType: "application/json; charset=utf-8",
            body: data
        )
    }

    public static func text(_ status: Int, contentType: String, content: String) -> DataBridgeHTTPResponse {
        DataBridgeHTTPResponse(
            statusCode: status,
            statusText: reasonPhrase(for: status),
            contentType: contentType,
            body: Data(content.utf8)
        )
    }

    public func serializedHTTPBytes() -> Data {
        var head = "HTTP/1.1 \(statusCode) \(statusText)\r\n"
        head += "Content-Type: \(contentType)\r\n"
        head += "Content-Length: \(body.count)\r\n"
        head += "Cache-Control: no-store\r\n"
        head += "X-Content-Type-Options: nosniff\r\n"
        head += "Connection: close\r\n\r\n"
        var out = Data(head.utf8)
        out.append(body)
        return out
    }

    private static func reasonPhrase(for code: Int) -> String {
        switch code {
        case 200: return "OK"
        case 201: return "Created"
        case 400: return "Bad Request"
        case 401: return "Unauthorized"
        case 402: return "Payment Required"
        case 403: return "Forbidden"
        case 404: return "Not Found"
        case 405: return "Method Not Allowed"
        case 413: return "Payload Too Large"
        case 422: return "Unprocessable Content"
        case 503: return "Service Unavailable"
        default: return "Server Error"
        }
    }
}

// MARK: - Deterministic Data Bridge Router (Loopback API + Live Spreadsheet Feeds)

public enum DataBridgeRouter {
    /// Constant-time string comparison via HMAC-SHA256 digest equality (`/security-and-hardening`).
    public static func constantTimeEquals(_ lhs: String, _ rhs: String) -> Bool {
        guard !lhs.isEmpty, !rhs.isEmpty else { return false }
        let key = SymmetricKey(data: Data("curio-databridge-token-compare".utf8))
        let macA = HMAC<SHA256>.authenticationCode(for: Data(lhs.utf8), using: key)
        let macB = HMAC<SHA256>.authenticationCode(for: Data(rhs.utf8), using: key)
        return macA == macB
    }

    /// Derives a read-only HMAC-SHA256 feed token strictly scoped to a single `(collectionID, format)` pair.
    public static func deriveScopedFeedToken(
        rootFeedToken: String,
        collectionID: UUID,
        format: String
    ) -> String {
        let key = SymmetricKey(data: Data(rootFeedToken.utf8))
        let msg = Data("curio.feed.v1:\(collectionID.uuidString.lowercased()):\(format.lowercased())".utf8)
        let mac = HMAC<SHA256>.authenticationCode(for: msg, using: key)
        let hex = Data(mac).map { String(format: "%02x", $0) }.joined()
        return "curio_feed_s1_\(hex)"
    }

    /// Strict hostname allowlist check blocking DNS rebinding (`localhost.attacker.example`, `127.0.0.1.nip.io`, or missing `Host`).
    public static func isAllowedLoopbackHost(_ rawHost: String?) -> Bool {
        guard let trimmed = rawHost?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !trimmed.isEmpty else {
            return false
        }
        if trimmed == "[::1]" {
            return true
        }
        if trimmed.hasPrefix("[::1]:") {
            let portPart = String(trimmed.dropFirst(6))
            guard let p = UInt16(portPart), p >= 1 else { return false }
            return true
        }
        let parts = trimmed.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 1 || parts.count == 2 else { return false }
        let hostOnly = String(parts[0])
        guard hostOnly == "127.0.0.1" || hostOnly == "localhost" else { return false }
        if parts.count == 2 {
            guard let p = UInt16(parts[1]), p >= 1 else { return false }
        }
        return true
    }

    @MainActor
    public static func handle(
        _ request: DataBridgeHTTPRequest,
        store: WorkspaceStore,
        bearerToken: String,
        feedToken: String,
        allowQueryFeedToken: Bool
    ) -> DataBridgeHTTPResponse {
        // 1. Block browser cross-origin & Sec-Fetch-* requests and enforce exact loopback Host allowlist (anti-DNS-rebinding)
        if request.headers["origin"] != nil || request.headers.keys.contains(where: { $0.hasPrefix("sec-fetch-") }) {
            return .json(403, ["error": "Browser cross-origin requests are forbidden on Curio's local Data Bridge."])
        }
        if !isAllowedLoopbackHost(request.headers["host"]) {
            return .json(403, ["error": "Invalid or missing Host header. Curio Data Bridge only serves 127.0.0.1 / localhost loopback."])
        }

        guard let urlComps = URLComponents(string: "http://127.0.0.1" + (request.rawTarget.hasPrefix("/") ? request.rawTarget : "/" + request.rawTarget)) else {
            return .json(400, ["error": "Malformed request URI."])
        }
        let pathParts = urlComps.path
            .split(separator: "/")
            .map { String($0).removingPercentEncoding ?? String($0) }
        let queryItems = urlComps.queryItems ?? []

        // 2. Authenticate Bearer Token (or read-only Spreadsheet Feed Token on GET table endpoints)
        let suppliedBearer: String = {
            guard let auth = request.headers["authorization"] else { return "" }
            if auth.lowercased().hasPrefix("bearer ") {
                return String(auth.dropFirst(7)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return ""
        }()
        let hasFullAuth = constantTimeEquals(suppliedBearer, bearerToken)

        let suppliedFeedToken = queryItems.first(where: { $0.name == "feed_token" })?.value ?? ""
        let isReadOnlySpreadsheetRoute = request.method == "GET"
            && pathParts.count == 5
            && pathParts[0] == "api" && pathParts[1] == "v1" && pathParts[2] == "collections"
            && ["csv", "tsv", "markdown"].contains(pathParts[4].lowercased())
        let hasFeedAuth: Bool = {
            guard allowQueryFeedToken, isReadOnlySpreadsheetRoute, !suppliedFeedToken.isEmpty else {
                return false
            }
            if suppliedFeedToken.hasPrefix("curio_feed_s1_") {
                guard let targetCol = store.findCollection(matching: pathParts[3], unlockedOnly: true) else {
                    return false
                }
                let expectedScoped = deriveScopedFeedToken(
                    rootFeedToken: feedToken,
                    collectionID: targetCol.id,
                    format: pathParts[4].lowercased()
                )
                return constantTimeEquals(suppliedFeedToken, expectedScoped)
            }
            return constantTimeEquals(suppliedFeedToken, feedToken)
        }()

        guard hasFullAuth || hasFeedAuth else {
            return .json(401, ["error": "Unauthorized. Supply Authorization: Bearer <token> header."])
        }

        // 3. Route `/api/v1/...`
        guard pathParts.count >= 3, pathParts[0] == "api", pathParts[1] == "v1" else {
            return .json(404, ["error": "Not found. Endpoints live under /api/v1/."])
        }

        // GET /api/v1/health
        if pathParts.count == 3 && pathParts[2] == "health" && request.method == "GET" {
            let unlockedCount = store.collections.filter { store.isCollectionUnlocked($0) }.count
            return .json(200, [
                "ok": true,
                "app": "Curio",
                "version": "2.2.0",
                "unlockedCollections": unlockedCount,
                "totalDocuments": store.orderedDocumentIDs.count
            ])
        }

        // GET /api/v1/collections
        if pathParts.count == 3 && pathParts[2] == "collections" && request.method == "GET" {
            let unlocked = store.collections.filter { store.isCollectionUnlocked($0) }
            let list: [[String: Any]] = unlocked.map { col in
                let fields = (store.fieldsByCollection[col.id] ?? []).filter { $0.kind != .secret }
                return [
                    "id": col.id.uuidString,
                    "name": col.name,
                    "icon": col.iconName,
                    "accentHex": col.accentHex,
                    "documentCount": store.totalDocumentCount(in: col.id),
                    "fields": fields.map { [
                        "name": $0.name,
                        "kind": $0.kind.rawValue,
                        "isPrimaryTitle": $0.isPrimaryTitle,
                        "isComputed": $0.kind.isComputed
                    ] },
                    "endpoints": [
                        "documentsJSON": "/api/v1/collections/\(col.id.uuidString)/documents",
                        "spreadsheetCSV": "/api/v1/collections/\(col.id.uuidString)/csv",
                        "spreadsheetTSV": "/api/v1/collections/\(col.id.uuidString)/tsv",
                        "upsert": "/api/v1/collections/\(col.id.uuidString)/upsert"
                    ]
                ]
            }
            return .json(200, ["collections": list])
        }

        // Collection-scoped endpoints: /api/v1/collections/{token}/{subroute}
        if pathParts.count == 5 && pathParts[2] == "collections" {
            let colToken = pathParts[3]
            let subroute = pathParts[4].lowercased()
            guard let col = store.findCollection(matching: colToken, unlockedOnly: true) else {
                return .json(404, ["error": "Unlocked collection '\(colToken)' not found."])
            }

            switch (request.method, subroute) {
            case ("GET", "csv"):
                guard let out = store.exportCollectionTable(collectionID: col.id, format: .csvExcelBOM) else {
                    return .json(404, ["error": "Unable to export CSV."])
                }
                return .text(200, contentType: out.mimeType, content: out.content)

            case ("GET", "tsv"):
                guard let out = store.exportCollectionTable(collectionID: col.id, format: .tsv) else {
                    return .json(404, ["error": "Unable to export TSV."])
                }
                return .text(200, contentType: out.mimeType, content: out.content)

            case ("GET", "markdown"):
                guard let out = store.exportCollectionTable(collectionID: col.id, format: .markdownTable) else {
                    return .json(404, ["error": "Unable to export Markdown."])
                }
                return .text(200, contentType: out.mimeType, content: out.content)

            case ("GET", "documents"):
                let q = queryItems.first(where: { $0.name == "q" })?.value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let limit = max(1, min(5_000, Int(queryItems.first(where: { $0.name == "limit" })?.value ?? "500") ?? 500))
                let fields = store.fieldsByCollection[col.id] ?? []
                var docs = store.orderedDocumentIDs.compactMap { id -> DocumentRecord? in
                    guard let d = store.documentsByID[id], d.collectionID == col.id else { return nil }
                    return d
                }
                if !q.isEmpty {
                    let lower = q.lowercased()
                    docs = docs.filter { doc in
                        if doc.primaryTitle(fields: fields).lowercased().contains(lower) { return true }
                        return fields.contains { f in
                            store.displayString(for: f, on: doc).lowercased().contains(lower)
                        }
                    }
                }
                let sliced = Array(docs.prefix(limit))
                let data = SpreadsheetBridgeCodec.encodeJSONRecordsData(
                    collection: col,
                    fields: fields,
                    documents: sliced,
                    context: store.formulaContext
                )
                return DataBridgeHTTPResponse(
                    statusCode: 200,
                    statusText: "OK",
                    contentType: "application/json; charset=utf-8",
                    body: data
                )

            case ("POST", "documents"):
                guard let obj = (try? JSONSerialization.jsonObject(with: request.body)) as? [String: Any] else {
                    return .json(400, ["error": "Expected JSON object body, e.g. {\"title\": \"Dune\", \"fields\": {\"Rating\": 5}}."])
                }
                let title = obj["title"] as? String
                let pinned = (obj["pinned"] as? Bool) ?? false
                var named: [String: String] = [:]
                if let fieldsObj = obj["fields"] as? [String: Any] {
                    for (k, v) in fieldsObj {
                        named[k] = SpreadsheetBridgeCodec.stringifyJSONValue(v)
                    }
                } else {
                    for (k, v) in obj where k != "title" && k != "pinned" {
                        named[k] = SpreadsheetBridgeCodec.stringifyJSONValue(v)
                    }
                }
                let colFields = store.fieldsByCollection[col.id] ?? []
                let secretNames = Set(colFields.filter { $0.kind == .secret }.map { $0.name.lowercased() })
                if named.keys.contains(where: { secretNames.contains($0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) }) {
                    return .json(403, ["error": "Writing .secret fields over Local Data Bridge is forbidden."])
                }
                do {
                    let created = try store.createDocumentWithNamedFields(
                        in: col.id,
                        primaryTitle: title,
                        namedFields: named,
                        isPinned: pinned
                    )
                    return .json(201, [
                        "ok": true,
                        "uuid": created.id.uuidString,
                        "shortID": created.shortID,
                        "title": created.primaryTitle(fields: colFields),
                        "url": "curio://document?id=\(created.shortID)"
                    ])
                } catch let nsErr as NSError where nsErr.code == 402 {
                    return .json(402, ["error": nsErr.localizedDescription])
                } catch {
                    return .json(422, ["error": error.localizedDescription])
                }

            case ("POST", "upsert"):
                let colFields = store.fieldsByCollection[col.id] ?? []
                let secretNames = Set(colFields.filter { $0.kind == .secret }.map { $0.name.lowercased() })
                let contentType = request.headers["content-type"]?.lowercased() ?? ""
                if contentType.contains("application/json"),
                   let rowsArray = (try? JSONSerialization.jsonObject(with: request.body)) as? [[String: Any]] {
                    var inserted = 0
                    var updated = 0
                    do {
                        for rowObj in rowsArray {
                            let sid = (rowObj["shortID"] as? String) ?? (rowObj["short_id"] as? String)
                            let title = rowObj["title"] as? String
                            let pinned = rowObj["pinned"] as? Bool
                            var named: [String: String] = [:]
                            if let nested = rowObj["fields"] as? [String: Any] {
                                for (k, v) in nested { named[k] = SpreadsheetBridgeCodec.stringifyJSONValue(v) }
                            } else {
                                for (k, v) in rowObj where !["shortid", "short_id", "uuid", "pinned"].contains(k.lowercased()) {
                                    named[k] = SpreadsheetBridgeCodec.stringifyJSONValue(v)
                                }
                            }
                            if named.keys.contains(where: { secretNames.contains($0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) }) {
                                return .json(403, ["error": "Writing .secret fields over Local Data Bridge is forbidden."])
                            }
                            if let token = sid ?? title,
                               let existing = store.findDocument(matching: token, in: col.id, unlockedOnly: true) {
                                _ = try store.updateDocumentWithNamedFields(docID: existing.id, namedFields: named, isPinned: pinned)
                                updated += 1
                            } else {
                                _ = try store.createDocumentWithNamedFields(
                                    in: col.id,
                                    primaryTitle: title,
                                    namedFields: named,
                                    isPinned: pinned ?? false
                                )
                                inserted += 1
                            }
                        }
                        return .json(200, ["ok": true, "inserted": inserted, "updated": updated])
                    } catch let nsErr as NSError where nsErr.code == 402 {
                        return .json(402, ["error": nsErr.localizedDescription])
                    } catch {
                        return .json(422, ["error": error.localizedDescription])
                    }
                } else {
                    do {
                        let plan = try store.upsertSpreadsheetData(request.body, into: col.id, addNewColumns: true)
                        return .json(200, [
                            "ok": true,
                            "inserted": plan.insertedDocuments.count,
                            "updated": plan.updatedDocuments.count,
                            "createdColumns": plan.createdFields.map(\.name)
                        ])
                    } catch let nsErr as NSError where nsErr.code == 402 {
                        return .json(402, ["error": nsErr.localizedDescription])
                    } catch {
                        return .json(422, ["error": error.localizedDescription])
                    }
                }

            default:
                return .json(405, ["error": "Unsupported method or collection subroute."])
            }
        }

        // Document-scoped endpoints: /api/v1/documents/{shortID_or_uuid}
        if pathParts.count == 4 && pathParts[2] == "documents" {
            let docToken = pathParts[3]
            guard let doc = store.findDocument(matching: docToken, unlockedOnly: true),
                  let col = store.collections.first(where: { $0.id == doc.collectionID }) else {
                return .json(404, ["error": "Unlocked document '\(docToken)' not found."])
            }
            let fields = store.fieldsByCollection[col.id] ?? []

            switch request.method {
            case "GET":
                let data = SpreadsheetBridgeCodec.encodeJSONRecordsData(
                    collection: col,
                    fields: fields,
                    documents: [doc],
                    context: store.formulaContext
                )
                return DataBridgeHTTPResponse(statusCode: 200, statusText: "OK", contentType: "application/json; charset=utf-8", body: data)

            case "PATCH":
                guard let obj = (try? JSONSerialization.jsonObject(with: request.body)) as? [String: Any] else {
                    return .json(400, ["error": "Expected JSON object body."])
                }
                let pinned = obj["pinned"] as? Bool
                var named: [String: String] = [:]
                if let fieldsObj = obj["fields"] as? [String: Any] {
                    for (k, v) in fieldsObj { named[k] = SpreadsheetBridgeCodec.stringifyJSONValue(v) }
                } else {
                    for (k, v) in obj where k != "pinned" { named[k] = SpreadsheetBridgeCodec.stringifyJSONValue(v) }
                }
                let secretNames = Set(fields.filter { $0.kind == .secret }.map { $0.name.lowercased() })
                if named.keys.contains(where: { secretNames.contains($0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) }) {
                    return .json(403, ["error": "Writing .secret fields over Local Data Bridge is forbidden."])
                }
                do {
                    let updated = try store.updateDocumentWithNamedFields(docID: doc.id, namedFields: named, isPinned: pinned)
                    return .json(200, [
                        "ok": true,
                        "shortID": updated.shortID,
                        "title": updated.primaryTitle(fields: fields)
                    ])
                } catch {
                    return .json(422, ["error": error.localizedDescription])
                }

            case "DELETE":
                store.deleteDocuments(ids: [doc.id])
                return .json(200, ["ok": true, "deletedShortID": doc.shortID])

            default:
                return .json(405, ["error": "Method not allowed."])
            }
        }

        return .json(404, ["error": "Unknown API endpoint."])
    }
}

// MARK: - Opt-In Loopback HTTP Server (`127.0.0.1` Only, Keychain-Backed Tokens)

@MainActor
@Observable
public final class LocalDataBridgeServer {
    nonisolated public static let maxRequestBytes = 8 * 1024 * 1024
    nonisolated public static let maxHeaderBytes = 65_536
    nonisolated public static let maxConcurrentConnections = 32
    nonisolated public static let connectionReadTimeoutSeconds: TimeInterval = 10

    public enum HTTPBufferParseOutcome: Sendable {
        case incomplete
        case complete(DataBridgeHTTPRequest)
        case invalid(statusCode: Int, message: String)
    }

    #if !CURIO_APP_STORE
    private final class ActiveConnectionPool: @unchecked Sendable {
        private let lock = NSLock()
        private var active: [ObjectIdentifier: NWConnection] = [:]

        func tryRegister(_ conn: NWConnection, maxConnections: Int) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            if active.count >= maxConnections {
                return false
            }
            active[ObjectIdentifier(conn)] = conn
            return true
        }

        func unregister(_ conn: NWConnection) {
            lock.lock()
            active.removeValue(forKey: ObjectIdentifier(conn))
            lock.unlock()
        }

        func cancelAll() {
            lock.lock()
            let all = Array(active.values)
            active.removeAll()
            lock.unlock()
            for c in all {
                c.cancel()
            }
        }
    }
    #endif

    private let secretStore: SecretStoreProtocol
    private let bearerAccount = "curio.databridge.bearer.v1"
    private let feedAccount = "curio.databridge.feed.v1"

    private let enabledDefaultsKey = "curio.databridge.enabled"
    private let portDefaultsKey = "curio.databridge.port"
    private let feedEnabledDefaultsKey = "curio.databridge.allowFeedQueryToken"

    public weak var store: WorkspaceStore?
    #if !CURIO_APP_STORE
    private var listener: NWListener?
    private let connectionPool = ActiveConnectionPool()
    #endif

    public private(set) var isRunning: Bool = false
    public private(set) var statusMessage: String = "Stopped (Opt-in)"
    private var _bearerToken: String?
    private var _feedToken: String?

    public var bearerToken: String {
        if let existing = _bearerToken { return existing }
        let loaded = Self.loadOrGenerateToken(account: bearerAccount, prefix: "curio_sk_", store: secretStore)
        _bearerToken = loaded
        return loaded
    }

    public var feedToken: String {
        if let existing = _feedToken { return existing }
        let loaded = Self.loadOrGenerateToken(account: feedAccount, prefix: "curio_feed_", store: secretStore)
        _feedToken = loaded
        return loaded
    }

    public var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: enabledDefaultsKey)
            if isEnabled {
                startServer()
            } else {
                stopServer()
            }
        }
    }

    public var port: UInt16 {
        didSet {
            let clamped = max(1024, port)
            UserDefaults.standard.set(Int(clamped), forKey: portDefaultsKey)
            if isEnabled {
                restartServer()
            }
        }
    }

    public var allowSpreadsheetFeedToken: Bool {
        didSet {
            UserDefaults.standard.set(allowSpreadsheetFeedToken, forKey: feedEnabledDefaultsKey)
        }
    }

    public init(store: WorkspaceStore?, secretStore: SecretStoreProtocol = KeychainSecretStore()) {
        self.store = store
        self.secretStore = secretStore

        let savedPort = UserDefaults.standard.integer(forKey: portDefaultsKey)
        self.port = (savedPort >= 1024 && savedPort <= 65535) ? UInt16(savedPort) : CurioRuntimeProfile.defaultLoopbackPort
        self.allowSpreadsheetFeedToken = UserDefaults.standard.bool(forKey: feedEnabledDefaultsKey)
        #if CURIO_APP_STORE
        self.isEnabled = false
        self.statusMessage = "Disabled in Mac App Store edition"
        #else
        self.isEnabled = UserDefaults.standard.bool(forKey: enabledDefaultsKey)

        if self.isEnabled {
            _ = self.bearerToken
            _ = self.feedToken
            startServer()
        }
        #endif
    }

    public var baseURLString: String {
        "http://127.0.0.1:\(port)/api/v1"
    }

    public func liveCSVFeedURL(for collection: CollectionSchema) -> String {
        if allowSpreadsheetFeedToken {
            let scoped = DataBridgeRouter.deriveScopedFeedToken(
                rootFeedToken: feedToken,
                collectionID: collection.id,
                format: "csv"
            )
            return "\(baseURLString)/collections/\(collection.id.uuidString)/csv?feed_token=\(scoped)"
        }
        return "\(baseURLString)/collections/\(collection.id.uuidString)/csv"
    }

    public func rotateTokens() {
        _bearerToken = Self.generateAndSaveToken(account: bearerAccount, prefix: "curio_sk_", store: secretStore)
        _feedToken = Self.generateAndSaveToken(account: feedAccount, prefix: "curio_feed_", store: secretStore)
        statusMessage = isRunning ? "Running on 127.0.0.1:\(port) (Tokens rotated)" : "Tokens rotated"
    }

    public func restartServer() {
        stopServer()
        if isEnabled {
            startServer()
        }
    }

    public func startServer() {
        #if CURIO_APP_STORE
        isRunning = false
        statusMessage = "Disabled in Mac App Store edition"
        #else
        stopServer()
        _ = bearerToken
        _ = feedToken
        guard let endpointPort = NWEndpoint.Port(rawValue: port) else {
            statusMessage = "Invalid port \(port)"
            return
        }

        let tcpParams = NWParameters.tcp
        tcpParams.acceptLocalOnly = true
        tcpParams.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: endpointPort)

        do {
            let nwListener = try NWListener(using: tcpParams)
            nwListener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    switch state {
                    case .ready:
                        self.isRunning = true
                        self.statusMessage = "Running on 127.0.0.1:\(self.port)"
                    case .failed(let err):
                        self.isRunning = false
                        self.statusMessage = "Port error: \(err.localizedDescription)"
                    case .cancelled:
                        self.isRunning = false
                        if !self.isEnabled {
                            self.statusMessage = "Stopped (Opt-in)"
                        }
                    default:
                        break
                    }
                }
            }
            nwListener.newConnectionHandler = { [weak self] connection in
                self?.acceptConnection(connection)
            }
            nwListener.start(queue: .global(qos: .userInitiated))
            self.listener = nwListener
        } catch {
            self.isRunning = false
            self.statusMessage = "Unable to bind 127.0.0.1:\(port): \(error.localizedDescription)"
        }
        #endif
    }

    public func stopServer() {
        #if !CURIO_APP_STORE
        listener?.cancel()
        listener = nil
        connectionPool.cancelAll()
        #endif
        isRunning = false
        statusMessage = "Stopped (Opt-in)"
    }

    #if !CURIO_APP_STORE
    nonisolated private func acceptConnection(_ connection: NWConnection) {
        let q = DispatchQueue.global(qos: .userInitiated)
        guard connectionPool.tryRegister(connection, maxConnections: Self.maxConcurrentConnections) else {
            connection.start(queue: q)
            let busy = DataBridgeHTTPResponse.json(503, ["error": "Too many concurrent local connections."]).serializedHTTPBytes()
            connection.send(content: busy, completion: .contentProcessed { _ in connection.cancel() })
            return
        }
        let pool = self.connectionPool
        let timeoutNanos = UInt64(Self.connectionReadTimeoutSeconds * 1_000_000_000)
        let timeoutTask = Task.detached(priority: .utility) { [weak connection] in
            try? await Task.sleep(nanoseconds: timeoutNanos)
            guard !Task.isCancelled, let connection else { return }
            pool.unregister(connection)
            connection.cancel()
        }
        connection.stateUpdateHandler = { [weak connection] state in
            switch state {
            case .cancelled, .failed:
                timeoutTask.cancel()
                if let connection { pool.unregister(connection) }
            default:
                break
            }
        }
        connection.start(queue: q)
        readHTTPRequest(from: connection, accumulated: Data(), timeoutTask: timeoutTask)
    }

    nonisolated private func readHTTPRequest(
        from connection: NWConnection,
        accumulated: Data,
        timeoutTask: Task<Void, Never>
    ) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] chunk, _, isComplete, error in
            guard let self else {
                timeoutTask.cancel()
                connection.cancel()
                return
            }
            if error != nil {
                timeoutTask.cancel()
                self.connectionPool.unregister(connection)
                connection.cancel()
                return
            }
            var buffer = accumulated
            if let chunk {
                buffer.append(chunk)
            }
            if buffer.count > Self.maxRequestBytes + Self.maxHeaderBytes {
                timeoutTask.cancel()
                self.connectionPool.unregister(connection)
                let tooLarge = DataBridgeHTTPResponse.json(413, ["error": "Request payload too large."]).serializedHTTPBytes()
                connection.send(content: tooLarge, completion: .contentProcessed { _ in connection.cancel() })
                return
            }

            switch Self.parseHTTPBuffer(buffer) {
            case .invalid(let status, let msg):
                timeoutTask.cancel()
                self.connectionPool.unregister(connection)
                let errResp = DataBridgeHTTPResponse.json(status, ["error": msg]).serializedHTTPBytes()
                connection.send(content: errResp, completion: .contentProcessed { _ in connection.cancel() })

            case .complete(let parsed):
                timeoutTask.cancel()
                Task { @MainActor [weak self] in
                    let responseBytes: Data
                    if let self, let store = self.store {
                        let resp = DataBridgeRouter.handle(
                            parsed,
                            store: store,
                            bearerToken: self.bearerToken,
                            feedToken: self.feedToken,
                            allowQueryFeedToken: self.allowSpreadsheetFeedToken
                        )
                        responseBytes = resp.serializedHTTPBytes()
                    } else {
                        responseBytes = DataBridgeHTTPResponse.json(500, ["error": "Workspace unavailable."]).serializedHTTPBytes()
                    }
                    self?.connectionPool.unregister(connection)
                    connection.send(content: responseBytes, completion: .contentProcessed { _ in
                        connection.cancel()
                    })
                }

            case .incomplete:
                if isComplete {
                    timeoutTask.cancel()
                    self.connectionPool.unregister(connection)
                    connection.cancel()
                } else {
                    self.readHTTPRequest(from: connection, accumulated: buffer, timeoutTask: timeoutTask)
                }
            }
        }
    }
    #endif

    nonisolated public static func parseHTTPBuffer(_ data: Data) -> HTTPBufferParseOutcome {
        let separator = Data("\r\n\r\n".utf8)
        guard let headerEndRange = data.range(of: separator) else {
            if data.count > maxHeaderBytes {
                return .invalid(statusCode: 413, message: "HTTP request headers exceed 64 KB.")
            }
            return .incomplete
        }
        let headerBytes = data[..<headerEndRange.lowerBound]
        if headerBytes.count > maxHeaderBytes {
            return .invalid(statusCode: 413, message: "HTTP request headers exceed 64 KB.")
        }
        guard let headerString = String(data: headerBytes, encoding: .utf8) else {
            return .invalid(statusCode: 400, message: "Malformed UTF-8 in HTTP headers.")
        }
        let lines = headerString.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            return .invalid(statusCode: 400, message: "Missing HTTP request line.")
        }
        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else {
            return .invalid(statusCode: 400, message: "Malformed HTTP request line.")
        }
        let method = String(parts[0])
        let target = String(parts[1])

        var headers: [String: String] = [:]
        for line in lines.dropFirst() where !line.isEmpty {
            guard let colon = line.firstIndex(of: ":") else {
                return .invalid(statusCode: 400, message: "Malformed HTTP header line.")
            }
            let k = String(line[..<colon]).trimmingCharacters(in: .whitespaces).lowercased()
            let v = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            if (k == "content-length" || k == "host"), headers[k] != nil {
                return .invalid(statusCode: 400, message: "Duplicate \(k) header is forbidden.")
            }
            headers[k] = v
        }

        if headers["transfer-encoding"] != nil {
            return .invalid(statusCode: 400, message: "Transfer-Encoding is not supported; supply exact Content-Length.")
        }

        let expectedBodyLength: Int
        if let rawCL = headers["content-length"]?.trimmingCharacters(in: .whitespacesAndNewlines) {
            guard rawCL.allSatisfy(\.isNumber), let parsedCL = Int(rawCL), parsedCL >= 0 else {
                return .invalid(statusCode: 400, message: "Invalid Content-Length header.")
            }
            if parsedCL > maxRequestBytes {
                return .invalid(statusCode: 413, message: "Content-Length exceeds 8 MB limit.")
            }
            expectedBodyLength = parsedCL
        } else {
            expectedBodyLength = 0
        }

        let bodyStart = headerEndRange.upperBound
        let availableBodyLength = data.count - bodyStart
        guard availableBodyLength >= expectedBodyLength else {
            return .incomplete
        }
        let body = expectedBodyLength > 0
            ? Data(data[bodyStart..<(bodyStart + expectedBodyLength)])
            : Data()
        return .complete(DataBridgeHTTPRequest(method: method, rawTarget: target, headers: headers, body: body))
    }

    private static func loadOrGenerateToken(account: String, prefix: String, store: SecretStoreProtocol) -> String {
        if let existingData = try? store.readData(account: account),
           let str = String(data: existingData, encoding: .utf8),
           str.count >= 24 {
            return str
        }
        return generateAndSaveToken(account: account, prefix: prefix, store: store)
    }

    private static func generateAndSaveToken(account: String, prefix: String, store: SecretStoreProtocol) -> String {
        let key = SymmetricKey(size: .bits192)
        let hex = key.withUnsafeBytes { bytes in
            bytes.map { String(format: "%02x", $0) }.joined()
        }
        let token = prefix + hex
        try? store.writeData(Data(token.utf8), account: account)
        return token
    }
}
