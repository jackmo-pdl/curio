import CryptoKit
import CurioCore
import Foundation
#if !CURIO_APP_STORE
import Network
#endif
import Observation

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
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]))
            ?? Data("{}".utf8)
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
        case 403: return "Forbidden"
        case 404: return "Not Found"
        case 405: return "Method Not Allowed"
        case 413: return "Payload Too Large"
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

    @MainActor
    public static func handle(
        _ request: DataBridgeHTTPRequest,
        store: WorkspaceStore,
        bearerToken: String,
        feedToken: String,
        allowQueryFeedToken: Bool
    ) -> DataBridgeHTTPResponse {
        // 1. Block cross-origin browser requests (CSRF & DNS-rebinding defense)
        if request.headers["origin"] != nil {
            return .json(403, ["error": "Browser cross-origin requests are forbidden on Curio's local Data Bridge."])
        }
        if let host = request.headers["host"]?.lowercased(),
           !host.hasPrefix("127.0.0.1") && !host.hasPrefix("localhost") {
            return .json(403, ["error": "Invalid Host header. Curio Data Bridge only serves 127.0.0.1 loopback."])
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
            && ["csv", "tsv", "markdown", "documents"].contains(pathParts[4].lowercased())
        let hasFeedAuth = allowQueryFeedToken
            && isReadOnlySpreadsheetRoute
            && constantTimeEquals(suppliedFeedToken, feedToken)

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
                do {
                    let created = try store.createDocumentWithNamedFields(
                        in: col.id,
                        primaryTitle: title,
                        namedFields: named,
                        isPinned: pinned
                    )
                    let fields = store.fieldsByCollection[col.id] ?? []
                    return .json(201, [
                        "ok": true,
                        "uuid": created.id.uuidString,
                        "shortID": created.shortID,
                        "title": created.primaryTitle(fields: fields),
                        "url": "curio://document?id=\(created.shortID)"
                    ])
                } catch {
                    return .json(400, ["error": error.localizedDescription])
                }

            case ("POST", "upsert"):
                let contentType = request.headers["content-type"]?.lowercased() ?? ""
                if contentType.contains("application/json"),
                   let rowsArray = (try? JSONSerialization.jsonObject(with: request.body)) as? [[String: Any]] {
                    var inserted = 0
                    var updated = 0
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
                        if let token = sid ?? title,
                           let existing = store.findDocument(matching: token, in: col.id, unlockedOnly: true) {
                            _ = try? store.updateDocumentWithNamedFields(docID: existing.id, namedFields: named, isPinned: pinned)
                            updated += 1
                        } else {
                            _ = try? store.createDocumentWithNamedFields(
                                in: col.id,
                                primaryTitle: title,
                                namedFields: named,
                                isPinned: pinned ?? false
                            )
                            inserted += 1
                        }
                    }
                    return .json(200, ["ok": true, "inserted": inserted, "updated": updated])
                } else {
                    do {
                        let plan = try store.upsertSpreadsheetData(request.body, into: col.id, addNewColumns: true)
                        return .json(200, [
                            "ok": true,
                            "inserted": plan.insertedDocuments.count,
                            "updated": plan.updatedDocuments.count,
                            "createdColumns": plan.createdFields.map(\.name)
                        ])
                    } catch {
                        return .json(400, ["error": error.localizedDescription])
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
                do {
                    let updated = try store.updateDocumentWithNamedFields(docID: doc.id, namedFields: named, isPinned: pinned)
                    return .json(200, [
                        "ok": true,
                        "shortID": updated.shortID,
                        "title": updated.primaryTitle(fields: fields)
                    ])
                } catch {
                    return .json(400, ["error": error.localizedDescription])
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
    private let secretStore: SecretStoreProtocol
    private let bearerAccount = "curio.databridge.bearer.v1"
    private let feedAccount = "curio.databridge.feed.v1"

    private let enabledDefaultsKey = "curio.databridge.enabled"
    private let portDefaultsKey = "curio.databridge.port"
    private let feedEnabledDefaultsKey = "curio.databridge.allowFeedQueryToken"

    public weak var store: WorkspaceStore?
    #if !CURIO_APP_STORE
    private var listener: NWListener?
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
        self.port = (savedPort >= 1024 && savedPort <= 65535) ? UInt16(savedPort) : 51420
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
            return "\(baseURLString)/collections/\(collection.id.uuidString)/csv?feed_token=\(feedToken)"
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
        #endif
        isRunning = false
        statusMessage = "Stopped (Opt-in)"
    }

    #if !CURIO_APP_STORE
    nonisolated private func acceptConnection(_ connection: NWConnection) {
        connection.start(queue: .global(qos: .userInitiated))
        readHTTPRequest(from: connection, accumulated: Data())
    }

    nonisolated private func readHTTPRequest(from connection: NWConnection, accumulated: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] chunk, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }
            if error != nil {
                connection.cancel()
                return
            }
            var buffer = accumulated
            if let chunk {
                buffer.append(chunk)
            }
            if buffer.count > Self.maxRequestBytes {
                let tooLarge = DataBridgeHTTPResponse.json(413, ["error": "Request payload too large."]).serializedHTTPBytes()
                connection.send(content: tooLarge, completion: .contentProcessed { _ in connection.cancel() })
                return
            }

            if let parsed = Self.tryParseCompleteHTTPRequest(from: buffer) {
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
                    connection.send(content: responseBytes, completion: .contentProcessed { _ in
                        connection.cancel()
                    })
                }
            } else if isComplete {
                connection.cancel()
            } else {
                self.readHTTPRequest(from: connection, accumulated: buffer)
            }
        }
    }

    nonisolated private static func tryParseCompleteHTTPRequest(from data: Data) -> DataBridgeHTTPRequest? {
        let separator = Data("\r\n\r\n".utf8)
        guard let headerEndRange = data.range(of: separator) else {
            return nil
        }
        let headerBytes = data[..<headerEndRange.lowerBound]
        guard let headerString = String(data: headerBytes, encoding: .utf8) else {
            return DataBridgeHTTPRequest(method: "INVALID", rawTarget: "/")
        }
        let lines = headerString.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { return nil }
        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else { return nil }
        let method = String(parts[0])
        let target = String(parts[1])

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            if let colon = line.firstIndex(of: ":") {
                let k = String(line[..<colon]).trimmingCharacters(in: .whitespaces).lowercased()
                let v = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
                headers[k] = v
            }
        }

        let expectedBodyLength = Int(headers["content-length"] ?? "0") ?? 0
        let bodyStart = headerEndRange.upperBound
        let availableBodyLength = data.count - bodyStart
        guard availableBodyLength >= expectedBodyLength else {
            return nil // Wait for remaining body bytes
        }
        let body = expectedBodyLength > 0
            ? Data(data[bodyStart..<(bodyStart + expectedBodyLength)])
            : Data()
        return DataBridgeHTTPRequest(method: method, rawTarget: target, headers: headers, body: body)
    }
    #endif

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
