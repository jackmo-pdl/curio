import CryptoKit
import Foundation
import Security
#if canImport(Network)
import Network
#endif

// MARK: - Opt-In Local macOS MCP Server Engine (#3.6 — Gated by CollectionShortcutsPolicy, SEC-01 App Lock & SEC-20 Vault Locks)

public struct CurioLocalMCPSecurityContext: Sendable, Hashable {
    public var isServerEnabled: Bool
    public var allowWriteOperations: Bool
    public var isAppLocked: Bool
    public var biometricAuthorizedCollectionIDs: Set<UUID>

    public init(
        isServerEnabled: Bool = false,
        allowWriteOperations: Bool = false,
        isAppLocked: Bool = false,
        biometricAuthorizedCollectionIDs: Set<UUID> = []
    ) {
        self.isServerEnabled = isServerEnabled
        self.allowWriteOperations = allowWriteOperations
        self.isAppLocked = isAppLocked
        self.biometricAuthorizedCollectionIDs = biometricAuthorizedCollectionIDs
    }
}

public struct CurioLocalMCPAuditEntry: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let method: String
    public let detail: String
    public let succeeded: Bool

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        method: String,
        detail: String,
        succeeded: Bool
    ) {
        self.id = id
        self.timestamp = timestamp
        self.method = method
        self.detail = detail
        self.succeeded = succeeded
    }
}

public enum CurioMCPCollectionAccessDecision: Equatable, Sendable {
    case allowed
    case hiddenByPolicy
    case blockedVaultLocked
    case blockedBiometricRequired
}

// MARK: - Pure JSON-RPC 2.0 MCP Router

public enum CurioLocalMCPRouter {
    public static let protocolVersion = "2024-11-05"

    @MainActor
    public static func evaluateCollectionAccess(
        _ collection: CollectionSchema,
        in store: CurioVaultSessionStore,
        security: CurioLocalMCPSecurityContext
    ) -> CurioMCPCollectionAccessDecision {
        if collection.shortcutsPolicy == .disabled {
            return .hiddenByPolicy
        }
        if !store.isCollectionUnlocked(collection) {
            return .blockedVaultLocked
        }
        if collection.shortcutsPolicy == .requireBiometrics,
           !security.biometricAuthorizedCollectionIDs.contains(collection.id) {
            return .blockedBiometricRequired
        }
        return .allowed
    }

    @MainActor
    public static func handleRawJSONData(
        _ data: Data,
        in store: CurioVaultSessionStore,
        security: CurioLocalMCPSecurityContext
    ) -> Data? {
        guard let parsed = try? JSONSerialization.jsonObject(with: data) else {
            return encodeJSON(errorResponse(id: NSNull(), code: -32700, message: "Parse error: invalid JSON payload."))
        }

        if let batch = parsed as? [[String: Any]] {
            let responses = batch.compactMap { handleSingleMessage($0, in: store, security: security) }
            guard !responses.isEmpty else { return nil }
            return try? JSONSerialization.data(withJSONObject: responses, options: [.sortedKeys])
        }

        if let single = parsed as? [String: Any] {
            guard let resp = handleSingleMessage(single, in: store, security: security) else {
                return nil
            }
            return encodeJSON(resp)
        }

        return encodeJSON(errorResponse(id: NSNull(), code: -32600, message: "Invalid JSON-RPC 2.0 request."))
    }

    @MainActor
    public static func handleSingleMessage(
        _ request: [String: Any],
        in store: CurioVaultSessionStore,
        security: CurioLocalMCPSecurityContext
    ) -> [String: Any]? {
        let hasID = request.keys.contains("id")
        let reqID: Any = request["id"] ?? NSNull()
        guard let method = request["method"] as? String else {
            return hasID ? errorResponse(id: reqID, code: -32600, message: "Missing 'method' field.") : nil
        }

        // JSON-RPC notifications (no 'id') return no response body
        if !hasID || method.hasPrefix("notifications/") {
            return nil
        }

        guard security.isServerEnabled else {
            return errorResponse(id: reqID, code: -32000, message: "Curio local MCP server is disabled.")
        }

        // Initialize & ping are allowed so MCP clients complete handshake cleanly,
        // while ALL data/tool/resource calls enforce SEC-01 App Lock!
        if method == "initialize" {
            return resultResponse(id: reqID, result: [
                "protocolVersion": protocolVersion,
                "capabilities": [
                    "tools": ["listChanged": false],
                    "resources": ["subscribe": false, "listChanged": false]
                ],
                "serverInfo": [
                    "name": "curio-local-mcp",
                    "version": "1.0.0"
                ]
            ])
        }

        if method == "ping" {
            return resultResponse(id: reqID, result: [:])
        }

        // SEC-01 Hard App Lock Gate
        if security.isAppLocked {
            return errorResponse(
                id: reqID,
                code: -32001,
                message: "Curio vault is locked (App Lock active). Unlock Curio on your Mac to allow local MCP access."
            )
        }

        let params = (request["params"] as? [String: Any]) ?? [:]

        switch method {
        case "tools/list":
            return resultResponse(id: reqID, result: ["tools": toolDefinitions(allowWrites: security.allowWriteOperations)])

        case "tools/call":
            guard let toolName = params["name"] as? String else {
                return errorResponse(id: reqID, code: -32602, message: "Missing tool 'name'.")
            }
            let args = (params["arguments"] as? [String: Any]) ?? [:]
            return dispatchToolCall(id: reqID, name: toolName, arguments: args, in: store, security: security)

        case "resources/list":
            let accessible = store.collections.filter {
                evaluateCollectionAccess($0, in: store, security: security) == .allowed
            }
            let resources: [[String: Any]] = accessible.map { col in
                [
                    "uri": "curio://collection/\(col.id.uuidString)",
                    "name": col.name,
                    "description": col.subtitle.isEmpty ? "Curio collection (\(store.totalDocumentCount(in: col.id)) items)" : col.subtitle,
                    "mimeType": "application/json"
                ]
            }
            return resultResponse(id: reqID, result: ["resources": resources])

        case "resources/read":
            guard let uri = params["uri"] as? String,
                  uri.hasPrefix("curio://collection/"),
                  let colID = UUID(uuidString: String(uri.dropFirst("curio://collection/".count))),
                  let col = store.collections.first(where: { $0.id == colID }) else {
                return errorResponse(id: reqID, code: -32602, message: "Unknown or inaccessible Curio resource URI.")
            }
            switch evaluateCollectionAccess(col, in: store, security: security) {
            case .allowed:
                let payload = serializeCollectionSummary(col, includeFields: true, in: store)
                let text = encodePrettyJSONString(payload)
                return resultResponse(id: reqID, result: [
                    "contents": [[
                        "uri": uri,
                        "mimeType": "application/json",
                        "text": text
                    ]]
                ])
            case .hiddenByPolicy:
                return errorResponse(id: reqID, code: -32602, message: "Unknown or inaccessible Curio resource URI.")
            case .blockedVaultLocked:
                return errorResponse(id: reqID, code: -32002, message: "Collection is encrypted and locked in Curio.")
            case .blockedBiometricRequired:
                return errorResponse(id: reqID, code: -32003, message: "Collection requires biometric approval in Curio before MCP access.")
            }

        default:
            return errorResponse(id: reqID, code: -32601, message: "Method not found: \(method)")
        }
    }

    // MARK: - Tool Schemas & Dispatch

    public static func toolDefinitions(allowWrites: Bool) -> [[String: Any]] {
        var tools: [[String: Any]] = [
            [
                "name": "curio_list_collections",
                "description": "List unlocked Curio collections permitted by CollectionShortcutsPolicy (excludes Hidden collections and Secret fields).",
                "inputSchema": [
                    "type": "object",
                    "properties": [:] as [String: Any]
                ]
            ],
            [
                "name": "curio_get_collection_schema",
                "description": "Return full field definitions (names, types, options, formula expressions) for an accessible Curio collection.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "collection_id": ["type": "string", "description": "UUID of the Curio collection"]
                    ],
                    "required": ["collection_id"]
                ]
            ],
            [
                "name": "curio_query_items",
                "description": "Search or list records across one or all accessible Curio collections, including evaluated formulas and page notes (Secret fields are always omitted).",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "collection_id": ["type": "string", "description": "Optional collection UUID filter"],
                        "query": ["type": "string", "description": "Optional case-insensitive search query"],
                        "limit": ["type": "integer", "description": "Max items to return (1-100, default 25)"]
                    ]
                ]
            ],
            [
                "name": "curio_get_item",
                "description": "Fetch a single Curio record by document_id, including typed fields, Markdown page notes, and physical storage breadcrumb.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "document_id": ["type": "string", "description": "UUID of the Curio record"]
                    ],
                    "required": ["document_id"]
                ]
            ]
        ]

        if allowWrites {
            tools.append([
                "name": "curio_create_item",
                "description": "Create a new record in an accessible Curio collection with field name-to-value pairs and optional Markdown notes.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "collection_id": ["type": "string", "description": "UUID of the target Curio collection"],
                        "fields": ["type": "object", "description": "Dictionary mapping exact field names to values"],
                        "page_notes_markdown": ["type": "string", "description": "Optional Markdown page body"]
                    ],
                    "required": ["collection_id", "fields"]
                ]
            ])
            tools.append([
                "name": "curio_update_item",
                "description": "Update non-secret fields or Markdown page notes on an existing Curio record.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "document_id": ["type": "string", "description": "UUID of the Curio record to update"],
                        "fields": ["type": "object", "description": "Dictionary mapping field names to updated values"],
                        "page_notes_markdown": ["type": "string", "description": "Optional replacement Markdown page body"]
                    ],
                    "required": ["document_id"]
                ]
            ])
        }
        return tools
    }

    @MainActor
    private static func dispatchToolCall(
        id: Any,
        name: String,
        arguments: [String: Any],
        in store: CurioVaultSessionStore,
        security: CurioLocalMCPSecurityContext
    ) -> [String: Any] {
        switch name {
        case "curio_list_collections":
            var visible: [[String: Any]] = []
            var lockedCount = 0
            var biometricPendingCount = 0
            for col in store.collections {
                switch evaluateCollectionAccess(col, in: store, security: security) {
                case .allowed:
                    visible.append(serializeCollectionSummary(col, includeFields: true, in: store))
                case .hiddenByPolicy:
                    break
                case .blockedVaultLocked:
                    lockedCount += 1
                case .blockedBiometricRequired:
                    biometricPendingCount += 1
                }
            }
            return toolSuccess(id: id, payload: [
                "collections": visible,
                "omitted_locked_collections": lockedCount,
                "omitted_biometric_gated_collections": biometricPendingCount
            ])

        case "curio_get_collection_schema":
            guard let idStr = arguments["collection_id"] as? String,
                  let colID = UUID(uuidString: idStr),
                  let col = store.collections.first(where: { $0.id == colID }) else {
                return toolError(id: id, message: "Collection not found.")
            }
            if let gateErr = accessFailureMessage(for: col, in: store, security: security) {
                return toolError(id: id, message: gateErr)
            }
            return toolSuccess(id: id, payload: serializeCollectionSummary(col, includeFields: true, in: store))

        case "curio_query_items":
            let requestedLimit = (arguments["limit"] as? Int) ?? 25
            let limit = max(1, min(100, requestedLimit))
            let query = (arguments["query"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""

            let targetCollections: [CollectionSchema]
            if let colStr = arguments["collection_id"] as? String, !colStr.isEmpty {
                guard let colID = UUID(uuidString: colStr),
                      let col = store.collections.first(where: { $0.id == colID }) else {
                    return toolError(id: id, message: "Collection not found.")
                }
                if let gateErr = accessFailureMessage(for: col, in: store, security: security) {
                    return toolError(id: id, message: gateErr)
                }
                targetCollections = [col]
            } else {
                targetCollections = store.collections.filter {
                    evaluateCollectionAccess($0, in: store, security: security) == .allowed
                }
            }

            let evalCtx = makeSafeFormulaContext(for: targetCollections, in: store)
            var matchedItems: [[String: Any]] = []

            outerLoop: for col in targetCollections {
                let fields = store.fields(for: col.id).filter { $0.kind != .secret }
                for doc in store.documents(in: col.id) {
                    let serialized = serializeDocument(doc, collection: col, safeFields: fields, formulaContext: evalCtx, in: store)
                    if !query.isEmpty {
                        let haystack = encodePrettyJSONString(serialized).lowercased()
                        if !haystack.contains(query) {
                            continue
                        }
                    }
                    matchedItems.append(serialized)
                    if matchedItems.count >= limit {
                        break outerLoop
                    }
                }
            }
            return toolSuccess(id: id, payload: [
                "count": matchedItems.count,
                "items": matchedItems
            ])

        case "curio_get_item":
            guard let docStr = arguments["document_id"] as? String,
                  let docID = UUID(uuidString: docStr),
                  let (col, doc) = locateDocument(docID, in: store) else {
                return toolError(id: id, message: "Record not found.")
            }
            if let gateErr = accessFailureMessage(for: col, in: store, security: security) {
                return toolError(id: id, message: gateErr)
            }
            let safeFields = store.fields(for: col.id).filter { $0.kind != .secret }
            let accessibleCols = store.collections.filter {
                evaluateCollectionAccess($0, in: store, security: security) == .allowed
            }
            let evalCtx = makeSafeFormulaContext(for: accessibleCols, in: store)
            return toolSuccess(
                id: id,
                payload: serializeDocument(doc, collection: col, safeFields: safeFields, formulaContext: evalCtx, in: store)
            )

        case "curio_create_item":
            guard security.allowWriteOperations else {
                return toolError(id: id, message: "Write operations are disabled in Curio Local MCP Settings (read-only mode active).")
            }
            guard let colStr = arguments["collection_id"] as? String,
                  let colID = UUID(uuidString: colStr),
                  let col = store.collections.first(where: { $0.id == colID }) else {
                return toolError(id: id, message: "Collection not found.")
            }
            if let gateErr = accessFailureMessage(for: col, in: store, security: security) {
                return toolError(id: id, message: gateErr)
            }
            let rawFields = (arguments["fields"] as? [String: Any]) ?? [:]
            let allFields = store.fields(for: col.id)
            var values: [UUID: FieldValue] = [:]
            for (k, v) in rawFields {
                guard let field = allFields.first(where: { $0.name.caseInsensitiveCompare(k) == .orderedSame }) else {
                    continue
                }
                if field.kind == .secret {
                    return toolError(id: id, message: "Writing to Secret fields via MCP is prohibited by Curio security policy.")
                }
                if field.kind.isComputed { continue }
                if let coerced = coerceJSONValue(v, for: field) {
                    values[field.id] = coerced
                }
            }
            let notes = arguments["page_notes_markdown"] as? String
            let record = DocumentRecord(
                collectionID: col.id,
                pageBodyMarkdown: (notes?.isEmpty == false) ? notes : nil,
                values: values
            )
            do {
                let saved = try store.upsertDocument(record, editedFieldIDs: Set(values.keys), scheduleSync: true)
                let safeFields = allFields.filter { $0.kind != .secret }
                let ctx = makeSafeFormulaContext(for: [col], in: store)
                return toolSuccess(id: id, payload: serializeDocument(saved, collection: col, safeFields: safeFields, formulaContext: ctx, in: store))
            } catch {
                return toolError(id: id, message: "Failed to create item: \(error.localizedDescription)")
            }

        case "curio_update_item":
            guard security.allowWriteOperations else {
                return toolError(id: id, message: "Write operations are disabled in Curio Local MCP Settings (read-only mode active).")
            }
            guard let docStr = arguments["document_id"] as? String,
                  let docID = UUID(uuidString: docStr),
                  let (col, foundDoc) = locateDocument(docID, in: store) else {
                return toolError(id: id, message: "Record not found.")
            }
            var doc = foundDoc
            if let gateErr = accessFailureMessage(for: col, in: store, security: security) {
                return toolError(id: id, message: gateErr)
            }
            let allFields = store.fields(for: col.id)
            var editedIDs: Set<UUID> = []
            if let rawFields = arguments["fields"] as? [String: Any] {
                for (k, v) in rawFields {
                    guard let field = allFields.first(where: { $0.name.caseInsensitiveCompare(k) == .orderedSame }) else {
                        continue
                    }
                    if field.kind == .secret {
                        return toolError(id: id, message: "Modifying Secret fields via MCP is prohibited by Curio security policy.")
                    }
                    if field.kind.isComputed { continue }
                    if v is NSNull {
                        doc.values.removeValue(forKey: field.id)
                        editedIDs.insert(field.id)
                    } else if let coerced = coerceJSONValue(v, for: field) {
                        doc.values[field.id] = coerced
                        editedIDs.insert(field.id)
                    }
                }
            }
            if let notes = arguments["page_notes_markdown"] as? String {
                doc.pageBodyMarkdown = notes.isEmpty ? nil : notes
            }
            doc.updatedAt = Date()
            do {
                let saved = try store.upsertDocument(doc, editedFieldIDs: editedIDs, scheduleSync: true)
                let safeFields = allFields.filter { $0.kind != .secret }
                let ctx = makeSafeFormulaContext(for: [col], in: store)
                _ = col
                return toolSuccess(id: id, payload: serializeDocument(saved, collection: col, safeFields: safeFields, formulaContext: ctx, in: store))
            } catch {
                return toolError(id: id, message: "Failed to update item: \(error.localizedDescription)")
            }

        default:
            return errorResponse(id: id, code: -32601, message: "Unknown MCP tool: \(name)")
        }
    }

    // MARK: - Serialization & Coercion Helpers

    @MainActor
    private static func accessFailureMessage(
        for col: CollectionSchema,
        in store: CurioVaultSessionStore,
        security: CurioLocalMCPSecurityContext
    ) -> String? {
        switch evaluateCollectionAccess(col, in: store, security: security) {
        case .allowed:
            return nil
        case .hiddenByPolicy:
            return "Collection not found."
        case .blockedVaultLocked:
            return "Collection “\(col.name)” is encrypted and locked in Curio."
        case .blockedBiometricRequired:
            return "Collection “\(col.name)” requires Touch ID / biometric approval in Curio Local MCP Settings."
        }
    }

    @MainActor
    private static func locateDocument(
        _ docID: UUID,
        in store: CurioVaultSessionStore
    ) -> (CollectionSchema, DocumentRecord)? {
        for col in store.collections {
            if col.shortcutsPolicy == .disabled { continue }
            if let doc = store.documents(in: col.id).first(where: { $0.id == docID }) {
                return (col, doc)
            }
        }
        return nil
    }

    @MainActor
    private static func makeSafeFormulaContext(
        for accessibleCollections: [CollectionSchema],
        in store: CurioVaultSessionStore
    ) -> FormulaEvaluationContext {
        var fieldsMap: [UUID: [FieldDefinition]] = [:]
        var docsMap: [UUID: DocumentRecord] = [:]
        for col in accessibleCollections {
            fieldsMap[col.id] = store.fields(for: col.id).filter { $0.kind != .secret }
            for doc in store.documents(in: col.id) {
                docsMap[doc.id] = doc
            }
        }
        return FormulaEvaluationContext(fieldsByCollection: fieldsMap, documentsByID: docsMap)
    }

    @MainActor
    private static func serializeCollectionSummary(
        _ col: CollectionSchema,
        includeFields: Bool,
        in store: CurioVaultSessionStore
    ) -> [String: Any] {
        let safeFields = store.fields(for: col.id).filter { $0.kind != .secret }
        var dict: [String: Any] = [
            "id": col.id.uuidString,
            "name": col.name,
            "subtitle": col.subtitle,
            "container_kind": col.containerKind.rawValue,
            "item_count": store.totalDocumentCount(in: col.id),
            "shortcuts_policy": col.shortcutsPolicy.rawValue
        ]
        if includeFields {
            dict["fields"] = safeFields.map { f -> [String: Any] in
                var fd: [String: Any] = [
                    "id": f.id.uuidString,
                    "name": f.name,
                    "kind": f.kind.rawValue,
                    "is_primary_title": f.isPrimaryTitle
                ]
                if !f.configuration.inlineOptions.isEmpty {
                    fd["options"] = f.configuration.inlineOptions.map(\.name)
                }
                if let curr = f.configuration.currencyCode {
                    fd["currency_code"] = curr
                }
                if f.kind == .formula, let expr = f.configuration.formulaExpression, !expr.isEmpty {
                    fd["formula_expression"] = expr
                }
                return fd
            }
        }
        return dict
    }

    @MainActor
    private static func serializeDocument(
        _ doc: DocumentRecord,
        collection: CollectionSchema,
        safeFields: [FieldDefinition],
        formulaContext: FormulaEvaluationContext,
        in store: CurioVaultSessionStore
    ) -> [String: Any] {
        var fieldValues: [String: Any] = [:]
        for field in safeFields {
            let val: FieldValue
            if field.kind == .formula {
                val = FormulaAndSummaryEngine.evaluateExpression(
                    field.configuration.formulaExpression ?? "",
                    on: doc,
                    in: formulaContext
                )
            } else {
                val = doc.values[field.id] ?? .empty
            }
            if let jsonVal = serializeFieldValue(val) {
                fieldValues[field.name] = jsonVal
            }
        }

        var payload: [String: Any] = [
            "id": doc.id.uuidString,
            "collection_id": collection.id.uuidString,
            "collection_name": collection.name,
            "title": doc.primaryTitle(fields: safeFields),
            "modified_at": ISO8601DateFormatter().string(from: doc.updatedAt),
            "fields": fieldValues
        ]
        if let md = doc.pageBodyMarkdown, !md.isEmpty {
            payload["page_notes_markdown"] = md
        }

        // Include physical storage breadcrumb if linked (#3.5 integration)
        let allowedCols = store.collections.filter { $0.shortcutsPolicy == .allowed && store.isCollectionUnlocked($0) }
        if CurioSpatialStorageEngine.findStorageCollection(
            collections: allowedCols,
            fieldsByCollection: store.fieldsByCollection
        ) != nil {
            var docsByCol: [UUID: [DocumentRecord]] = [:]
            for c in allowedCols { docsByCol[c.id] = store.documents(in: c.id) }
            let roots = CurioSpatialStorageEngine.buildSpatialTree(
                collections: allowedCols,
                fieldsByCollection: store.fieldsByCollection,
                documentsByCollection: docsByCol
            )
            if let node = CurioSpatialStorageEngine.flattenTree(roots).first(where: { $0.id == doc.id }),
               !node.breadcrumbPath.isEmpty {
                payload["storage_location_breadcrumb"] = node.breadcrumbPath
            }
        }

        return payload
    }

    private static func serializeFieldValue(_ value: FieldValue) -> Any? {
        switch value {
        case .empty, .secret:
            return nil
        case .text(let s), .select(let s), .color(let s):
            return s
        case .integer(let n):
            return n
        case .decimal(let d):
            return d
        case .currency(let dec):
            return FieldValue.canonicalDecimalString(dec)
        case .boolean(let b):
            return b
        case .date(let dt):
            return ISO8601DateFormatter().string(from: dt)
        case .timeInterval(let ti):
            return ti
        case .multiSelect(let arr):
            return arr
        case .address(let addr):
            return addr.address
        case .media(let media):
            return media.originalFilename
        case .documentRef(let id):
            return id.uuidString
        case .documentRefs(let ids):
            return ids.map(\.uuidString)
        case .group(let items):
            return items.compactMap { serializeFieldValue($0) }
        }
    }

    private static func coerceJSONValue(_ raw: Any, for field: FieldDefinition) -> FieldValue? {
        switch field.kind {
        case .secret, .formula, .summary, .inverseRelationship:
            return nil
        case .checkbox:
            if let b = raw as? Bool { return .boolean(b) }
            if let s = raw as? String { return .boolean(s.lowercased() == "true" || s == "1") }
            return nil
        case .integer, .rating:
            if let n = raw as? Int { return .integer(Int64(n)) }
            if let n64 = raw as? Int64 { return .integer(n64) }
            if let d = raw as? Double { return .integer(Int64(d)) }
            if let s = raw as? String, let n = Int64(s) { return .integer(n) }
            return nil
        case .decimal, .timeInterval:
            if let d = raw as? Double { return field.kind == .timeInterval ? .timeInterval(d) : .decimal(d) }
            if let n = raw as? Int { return field.kind == .timeInterval ? .timeInterval(Double(n)) : .decimal(Double(n)) }
            if let s = raw as? String, let d = Double(s) { return field.kind == .timeInterval ? .timeInterval(d) : .decimal(d) }
            return nil
        case .currency:
            if let s = raw as? String, let dec = Decimal(string: s.replacingOccurrences(of: "$", with: "")) {
                return .currency(dec)
            }
            if let n = raw as? NSNumber {
                return .currency(n.decimalValue)
            }
            return nil
        case .date:
            if let s = raw as? String {
                let isoFull = ISO8601DateFormatter()
                if let dt = isoFull.date(from: s) { return .date(dt) }
                let isoDate = ISO8601DateFormatter()
                isoDate.formatOptions = [.withFullDate]
                if let dt = isoDate.date(from: String(s.prefix(10))) { return .date(dt) }
            }
            return nil
        case .select:
            if let s = raw as? String { return .select(s) }
            return nil
        case .multiSelect:
            if let arr = raw as? [String] { return .multiSelect(arr) }
            if let s = raw as? String {
                return .multiSelect(s.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) })
            }
            return nil
        case .address:
            if let s = raw as? String { return .address(AddressFieldValue(address: s)) }
            return nil
        case .documentReference:
            if let s = raw as? String, let id = UUID(uuidString: s) { return .documentRef(id) }
            return nil
        case .documents:
            if let arr = raw as? [String] { return .documentRefs(arr.compactMap(UUID.init(uuidString:))) }
            return nil
        default:
            if let s = raw as? String { return .text(s) }
            return .text("\(raw)")
        }
    }

    private static func resultResponse(id: Any, result: [String: Any]) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "result": result]
    }

    private static func errorResponse(id: Any, code: Int, message: String) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]]
    }

    private static func toolSuccess(id: Any, payload: [String: Any]) -> [String: Any] {
        resultResponse(id: id, result: [
            "content": [[
                "type": "text",
                "text": encodePrettyJSONString(payload)
            ]],
            "isError": false
        ])
    }

    private static func toolError(id: Any, message: String) -> [String: Any] {
        resultResponse(id: id, result: [
            "content": [[
                "type": "text",
                "text": message
            ]],
            "isError": true
        ])
    }

    private static func encodeJSON(_ obj: [String: Any]) -> Data? {
        try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])
    }

    private static func encodePrettyJSONString(_ obj: Any) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }
}


// MARK: - Keychain-Backed Bearer Token & Client Configuration Snippet Generator

public enum CurioLocalMCPConfigGenerator {
    public static let defaultPort: UInt16 = 49321
    private static let keychainService = "com.curiodb.app.local-mcp"
    private static let keychainAccount = "loopback-bearer-token"

    public static func generateRandomBearerToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    public static func loadOrCreateKeychainBearerToken() -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        if SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
           let data = item as? Data,
           let existing = String(data: data, encoding: .utf8),
           existing.count >= 32 {
            return existing
        }
        return rotateKeychainBearerToken()
    }

    @discardableResult
    public static func rotateKeychainBearerToken() -> String {
        let fresh = generateRandomBearerToken()
        let deleteQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        SecItemDelete(deleteQuery as CFDictionary)

        if let data = fresh.data(using: .utf8) {
            let addQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: keychainService,
                kSecAttrAccount as String: keychainAccount,
                kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
                kSecValueData as String: data
            ]
            SecItemAdd(addQuery as CFDictionary, nil)
        }
        return fresh
    }

    public static func constantTimeTokensMatch(_ lhs: String, _ rhs: String) -> Bool {
        let a = Array(lhs.utf8)
        let b = Array(rhs.utf8)
        guard a.count == b.count, !a.isEmpty else { return false }
        var diff: UInt8 = 0
        for i in 0..<a.count {
            diff |= (a[i] ^ b[i])
        }
        return diff == 0
    }

    /// Ready-to-paste `claude_desktop_config.json` (`stdio` bridge using macOS built-in `/usr/bin/python3` -> `127.0.0.1`).
    public static func claudeDesktopStdioConfigJSON(port: UInt16, bearerToken: String) -> String {
        let pyBridge = "import sys,urllib.request;u='http://127.0.0.1:\(port)/mcp';h={'Authorization':'Bearer \(bearerToken)','Content-Type':'application/json'}\nfor l in sys.stdin:\n s=l.strip()\n if not s:continue\n r=urllib.request.Request(u,data=s.encode(),headers=h,method='POST')\n with urllib.request.urlopen(r,timeout=15) as resp:\n  b=resp.read().decode().strip()\n  if b:sys.stdout.write(b+'\\n');sys.stdout.flush()"
        let root: [String: Any] = [
            "mcpServers": [
                "curio": [
                    "command": "/usr/bin/python3",
                    "args": ["-u", "-c", pyBridge]
                ]
            ]
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys]),
              let s = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return s
    }

    /// Ready-to-paste `.cursor/mcp.json` / Streamable HTTP MCP config (`127.0.0.1` loopback + Bearer header).
    public static func streamableHTTPConfigJSON(port: UInt16, bearerToken: String) -> String {
        let root: [String: Any] = [
            "mcpServers": [
                "curio": [
                    "url": "http://127.0.0.1:\(port)/mcp",
                    "headers": [
                        "Authorization": "Bearer \(bearerToken)"
                    ]
                ]
            ]
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys]),
              let s = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return s
    }
}

// MARK: - macOS Loopback-Only (`127.0.0.1`) MCP HTTP Server

#if os(macOS) && canImport(Network)
@MainActor
public final class CurioLocalMCPLoopbackServer {
    public private(set) var isRunning: Bool = false
    public private(set) var activePort: UInt16 = CurioLocalMCPConfigGenerator.defaultPort
    public private(set) var lastErrorMessage: String?
    public private(set) var auditEntries: [CurioLocalMCPAuditEntry] = []

    private var listener: NWListener?
    private weak var store: CurioVaultSessionStore?
    private var securityProvider: (@MainActor () -> CurioLocalMCPSecurityContext)?
    private var bearerTokenProvider: (@MainActor () -> String)?

    public init() {}

    public func start(
        port: UInt16 = CurioLocalMCPConfigGenerator.defaultPort,
        store: CurioVaultSessionStore,
        securityProvider: @escaping @MainActor () -> CurioLocalMCPSecurityContext,
        bearerTokenProvider: @escaping @MainActor () -> String
    ) {
        stop()
        self.store = store
        self.securityProvider = securityProvider
        self.bearerTokenProvider = bearerTokenProvider
        self.activePort = port
        self.lastErrorMessage = nil

        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            self.lastErrorMessage = "Invalid TCP port \(port)."
            return
        }

        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        // Strictly bind ONLY to IPv4 127.0.0.1 loopback interface — never reachable from LAN/Wi-Fi!
        params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: nwPort)

        do {
            let nwListener = try NWListener(using: params)
            nwListener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor in
                    guard let self else { return }
                    switch state {
                    case .ready:
                        self.isRunning = true
                        self.lastErrorMessage = nil
                    case .failed(let err):
                        self.isRunning = false
                        self.lastErrorMessage = err.localizedDescription
                    case .cancelled:
                        self.isRunning = false
                    default:
                        break
                    }
                }
            }
            nwListener.newConnectionHandler = { [weak self] conn in
                Task { @MainActor in
                    self?.handleConnection(conn)
                }
            }
            nwListener.start(queue: .global(qos: .userInitiated))
            self.listener = nwListener
            self.isRunning = true
            recordAudit(method: "server/start", detail: "Bound to 127.0.0.1:\(port)", succeeded: true)
        } catch {
            self.isRunning = false
            self.lastErrorMessage = error.localizedDescription
            recordAudit(method: "server/start", detail: error.localizedDescription, succeeded: false)
        }
    }

    public func stop() {
        listener?.cancel()
        listener = nil
        if isRunning {
            recordAudit(method: "server/stop", detail: "Stopped loopback MCP listener", succeeded: true)
        }
        isRunning = false
    }

    private func recordAudit(method: String, detail: String, succeeded: Bool) {
        auditEntries.insert(
            CurioLocalMCPAuditEntry(method: method, detail: detail, succeeded: succeeded),
            at: 0
        )
        if auditEntries.count > 40 {
            auditEntries.removeLast(auditEntries.count - 40)
        }
    }

    private func handleConnection(_ connection: NWConnection) {
        connection.start(queue: .global(qos: .userInitiated))
        receiveHTTPRequest(on: connection, accumulated: Data())
    }

    nonisolated private func receiveHTTPRequest(on connection: NWConnection, accumulated: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] chunk, _, isComplete, error in
            guard error == nil else {
                connection.cancel()
                return
            }
            var buffer = accumulated
            if let chunk { buffer.append(chunk) }

            // Max 1 MB request payload limit
            if buffer.count > 1_048_576 {
                Self.sendRawHTTP(on: connection, status: "413 Payload Too Large", body: Data())
                return
            }

            if let parsed = Self.tryParseHTTPRequest(from: buffer) {
                Task { @MainActor in
                    self?.processParsedHTTPRequest(parsed, on: connection)
                }
            } else if isComplete {
                Self.sendRawHTTP(on: connection, status: "400 Bad Request", body: Data())
            } else {
                self?.receiveHTTPRequest(on: connection, accumulated: buffer)
            }
        }
    }

    private struct ParsedHTTPRequest: Sendable {
        let method: String
        let path: String
        let headers: [String: String]
        let body: Data
    }

    nonisolated private static func tryParseHTTPRequest(from buffer: Data) -> ParsedHTTPRequest? {
        let separator = Data("\r\n\r\n".utf8)
        guard let sepRange = buffer.range(of: separator) else { return nil }
        guard let headerString = String(data: buffer[..<sepRange.lowerBound], encoding: .utf8) else { return nil }
        let lines = headerString.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { return nil }
        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else { return nil }

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            if let colon = line.firstIndex(of: ":") {
                let k = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                let v = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                headers[k] = v
            }
        }

        let contentLength = Int(headers["content-length"] ?? "0") ?? 0
        let bodyStart = sepRange.upperBound
        let availableBody = buffer.count - bodyStart
        guard availableBody >= contentLength else { return nil }
        let body = buffer.subdata(in: bodyStart..<(bodyStart + contentLength))
        return ParsedHTTPRequest(method: String(parts[0]), path: String(parts[1]), headers: headers, body: body)
    }

    private func processParsedHTTPRequest(_ req: ParsedHTTPRequest, on connection: NWConnection) {
        // 1. DNS-rebinding & Origin CSRF protection
        let host = (req.headers["host"] ?? "").lowercased()
        let allowedHostPrefixes = ["127.0.0.1", "localhost"]
        guard allowedHostPrefixes.contains(where: { host == $0 || host.hasPrefix("\($0):") }) else {
            recordAudit(method: "http/blocked", detail: "Rejected non-loopback Host header", succeeded: false)
            Self.sendRawHTTP(on: connection, status: "403 Forbidden", body: Data("{\"error\":\"Forbidden Host\"}".utf8))
            return
        }
        if let origin = req.headers["origin"]?.lowercased(),
           !origin.hasPrefix("http://127.0.0.1"),
           !origin.hasPrefix("http://localhost") {
            recordAudit(method: "http/blocked", detail: "Rejected external browser Origin header", succeeded: false)
            Self.sendRawHTTP(on: connection, status: "403 Forbidden", body: Data("{\"error\":\"Forbidden Origin\"}".utf8))
            return
        }

        // 2. Constant-time 256-bit Bearer Token verification
        let expectedToken = bearerTokenProvider?() ?? ""
        let authHeader = req.headers["authorization"] ?? ""
        let suppliedToken = authHeader.hasPrefix("Bearer ") ? String(authHeader.dropFirst(7)).trimmingCharacters(in: .whitespaces) : ""
        guard !expectedToken.isEmpty,
              CurioLocalMCPConfigGenerator.constantTimeTokensMatch(suppliedToken, expectedToken) else {
            recordAudit(method: "http/unauthorized", detail: "Missing or invalid Bearer token", succeeded: false)
            Self.sendRawHTTP(on: connection, status: "401 Unauthorized", body: Data("{\"error\":\"Unauthorized\"}".utf8))
            return
        }

        guard req.method == "POST", (req.path == "/mcp" || req.path == "/") else {
            Self.sendRawHTTP(on: connection, status: "404 Not Found", body: Data("{\"error\":\"Use POST /mcp\"}".utf8))
            return
        }

        guard let store, let sec = securityProvider?() else {
            Self.sendRawHTTP(on: connection, status: "503 Service Unavailable", body: Data())
            return
        }

        let rpcSummary: String = {
            if let obj = try? JSONSerialization.jsonObject(with: req.body) as? [String: Any],
               let m = obj["method"] as? String {
                if m == "tools/call",
                   let p = obj["params"] as? [String: Any],
                   let tn = p["name"] as? String {
                    return "tools/call (\(tn))"
                }
                return m
            }
            return "jsonrpc"
        }()

        if let responseData = CurioLocalMCPRouter.handleRawJSONData(req.body, in: store, security: sec) {
            let isErr = (String(data: responseData, encoding: .utf8)?.contains("\"error\"") == true)
                || (String(data: responseData, encoding: .utf8)?.contains("\"isError\" : true") == true)
            recordAudit(method: rpcSummary, detail: isErr ? "Denied / Error" : "OK", succeeded: !isErr)
            Self.sendRawHTTP(on: connection, status: "200 OK", body: responseData)
        } else {
            recordAudit(method: rpcSummary, detail: "Accepted notification", succeeded: true)
            Self.sendRawHTTP(on: connection, status: "202 Accepted", body: Data())
        }
    }

    nonisolated private static func sendRawHTTP(on connection: NWConnection, status: String, body: Data) {
        let header = "HTTP/1.1 \(status)\r\nContent-Type: application/json\r\nContent-Length: \(body.count)\r\nConnection: close\r\nX-Content-Type-Options: nosniff\r\n\r\n"
        var packet = Data(header.utf8)
        packet.append(body)
        connection.send(content: packet, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }
}
#endif
