import Foundation
import SQLite3

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

extension CurioDatabase {
    // MARK: - Internal SQLite Value Row Codec & Statement Helpers

    internal enum SQLBind {
        case null
        case int(Int64)
        case double(Double)
        case text(String)
        case blob(Data)
    }

    internal struct EncodedValueRow {
        var tag: String
        var text: String?
        var num: Double?
        var int: Int64?
        var blob: Data?
    }

    internal func encodeValueRow(_ val: FieldValue, encoder: JSONEncoder) throws -> EncodedValueRow {
        switch val {
        case .empty:
            return EncodedValueRow(tag: "empty")
        case .text(let s):
            return EncodedValueRow(tag: "text", text: s)
        case .integer(let i):
            return EncodedValueRow(tag: "integer", num: Double(i), int: i)
        case .decimal(let d):
            return EncodedValueRow(tag: "decimal", num: d)
        case .currency(let dec):
            let dbl = NSDecimalNumber(decimal: dec).doubleValue
            return EncodedValueRow(
                tag: "currency",
                text: FieldValue.canonicalDecimalString(dec),
                num: dbl.isFinite ? dbl : nil
            )
        case .boolean(let b):
            return EncodedValueRow(tag: "boolean", num: b ? 1 : 0, int: b ? 1 : 0)
        case .date(let d):
            return EncodedValueRow(tag: "date", num: d.timeIntervalSince1970)
        case .timeInterval(let sec):
            return EncodedValueRow(tag: "interval", num: sec)
        case .select(let s):
            return EncodedValueRow(tag: "select", text: s)
        case .multiSelect(let arr):
            return EncodedValueRow(tag: "multiSelect", text: arr.joined(separator: ", "), blob: try encoder.encode(arr))
        case .color(let hex):
            return EncodedValueRow(tag: "color", text: hex)
        case .address(let addr):
            return EncodedValueRow(
                tag: "address",
                text: addr.singleLineSummary,
                blob: try encoder.encode(addr)
            )
        case .media(let ref):
            return EncodedValueRow(tag: "media", text: ref.originalFilename, blob: try encoder.encode(ref))
        case .secret(let env):
            return EncodedValueRow(tag: "secret", blob: try encoder.encode(env))
        case .group(let items):
            let nonSecretText = items
                .compactMap { item -> String? in
                    if case .secret = item { return nil }
                    if case .documentRef = item { return nil }
                    let s = item.stringValue
                    return s.isEmpty ? nil : s
                }
                .joined(separator: ", ")
            return EncodedValueRow(
                tag: "group",
                text: nonSecretText.isEmpty ? nil : nonSecretText,
                num: val.numericValue,
                blob: try encoder.encode(items)
            )
        case .documentRef, .documentRefs:
            return EncodedValueRow(tag: "empty")
        }
    }

    internal func decodeValueRow(tag: String, stmt: OpaquePointer, decoder: JSONDecoder) -> FieldValue {
        switch tag {
        case "text":
            return .text(colText(stmt, 3) ?? "")
        case "integer":
            return .integer(sqlite3_column_int64(stmt, 5))
        case "decimal":
            return .decimal(sqlite3_column_double(stmt, 4))
        case "currency":
            if let txt = colText(stmt, 3),
               let dec = Decimal(string: txt, locale: Locale(identifier: "en_US_POSIX")),
               !dec.isNaN {
                return .currency(dec)
            }
            let fallback = sqlite3_column_double(stmt, 4)
            if let dec = FieldValue.exactDecimal(from: fallback) {
                return .currency(dec)
            }
            return .decimal(fallback)
        case "boolean":
            return .boolean(sqlite3_column_int64(stmt, 5) != 0)
        case "date":
            return .date(Date(timeIntervalSince1970: sqlite3_column_double(stmt, 4)))
        case "interval":
            return .timeInterval(sqlite3_column_double(stmt, 4))
        case "select":
            return .select(colText(stmt, 3) ?? "")
        case "multiSelect":
            if let blob = colBlob(stmt, 6), let arr = try? decoder.decode([String].self, from: blob) {
                return .multiSelect(arr)
            }
            return .empty
        case "color":
            return .color(colText(stmt, 3) ?? "#4F7CAC")
        case "address":
            if let blob = colBlob(stmt, 6), let addr = try? decoder.decode(AddressFieldValue.self, from: blob) {
                return addr.isEmpty ? .empty : .address(addr)
            }
            if let txt = colText(stmt, 3), !txt.isEmpty {
                let parsed = AddressFieldValue.parse(from: txt)
                return parsed.isEmpty ? .empty : .address(parsed)
            }
            return .empty
        case "media":
            if let blob = colBlob(stmt, 6), let ref = try? decoder.decode(MediaReference.self, from: blob) {
                return .media(ref)
            }
            return .empty
        case "secret":
            if let blob = colBlob(stmt, 6), let env = try? decoder.decode(EncryptedSecretEnvelope.self, from: blob) {
                return .secret(env)
            }
            return .empty
        case "group":
            if let blob = colBlob(stmt, 6), let items = try? decoder.decode([FieldValue].self, from: blob) {
                return .group(items)
            }
            return .empty
        default:
            return .empty
        }
    }

    // MARK: - Sync Change Log & Hybrid Logical Clock (HLC) Persistence

    public func maxChangeLogSequence() throws -> Int64 {
        try withSerialQueue {
            Int64(try querySingleInt("SELECT COALESCE(MAX(seq), 0) FROM sync_change_log;"))
        }
    }

    public func fetchChangeLogEntries(afterSeq: Int64) throws -> [SyncChangeRecord] {
        try withSerialQueue {
            var rows: [SyncChangeRecord] = []
            try queryPrepared(
                """
                SELECT seq, entity_type, entity_id, operation, changed_at
                FROM sync_change_log
                WHERE seq > ?
                ORDER BY seq ASC;
                """,
                bindings: [.int(afterSeq)]
            ) { stmt in
                let seq = sqlite3_column_int64(stmt, 0)
                guard let et = colText(stmt, 1),
                      let eidStr = colText(stmt, 2),
                      let eid = UUID(uuidString: eidStr),
                      let op = colText(stmt, 3) else { return }
                let dt = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 4))
                rows.append(SyncChangeRecord(seq: seq, entityType: et, entityID: eid, operation: op, changedAt: dt))
            }
            return rows
        }
    }

    /// Compacts `sync_change_log` rows at or below the minimum confirmed peer sequence watermark (`SEC-20`),
    /// always preserving the single highest `seq` watermark row so `maxChangeLogSequence()` never resets to `0`.
    public func pruneChangeLog(throughSeq: Int64) throws {
        guard throughSeq > 0 else { return }
        try withSerialQueue {
            try inTransaction {
                try runPrepared(
                    "DELETE FROM sync_change_log WHERE seq <= ? AND seq < (SELECT COALESCE(MAX(seq), 0) FROM sync_change_log);",
                    bindings: [.int(throughSeq)]
                )
            }
        }
    }

    /// Ensures at least one positive sequence watermark exists in `sync_change_log` when bootstrapping
    /// a newly paired peer (`startSeq == 0`) from a workspace populated via inbound sync.
    public func ensureNonZeroChangeLogWatermark() throws -> Int64 {
        try withSerialQueue {
            var resolvedSeq: Int64 = 0
            try inTransaction {
                let current = Int64(try querySingleInt("SELECT COALESCE(MAX(seq), 0) FROM sync_change_log;"))
                if current > 0 {
                    resolvedSeq = current
                    return
                }
                try runPrepared(
                    "INSERT INTO sync_change_log (entity_type, entity_id, operation, changed_at) VALUES (?, ?, ?, ?);",
                    bindings: [
                        .text("watermark"),
                        .text("00000000-0000-0000-0000-000000000000"),
                        .text("bootstrap"),
                        .double(Date().timeIntervalSince1970)
                    ]
                )
                resolvedSeq = Int64(try querySingleInt("SELECT COALESCE(MAX(seq), 0) FROM sync_change_log;"))
            }
            return resolvedSeq
        }
    }

    /// Compacts aged `deleted_entities` tombstones older than `olderThanPhysicalMillis` (`SEC-20`).
    public func pruneTombstones(olderThanPhysicalMillis: Int64) throws {
        guard olderThanPhysicalMillis > 0 else { return }
        try withSerialQueue {
            try inTransaction {
                try runPrepared(
                    "DELETE FROM deleted_entities WHERE physical_ms > 0 AND physical_ms < ?;",
                    bindings: [.int(olderThanPhysicalMillis)]
                )
            }
        }
    }

    /// Persists the local sync device identifier used when database-level field clear operations tick `field_hlc` (`SEC-19`).
    public func setLocalSyncDeviceID(_ deviceID: String) {
        let trimmed = deviceID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        withSerialQueue {
            cachedLocalSyncDeviceID = trimmed
            try? runPrepared(
                """
                INSERT INTO sync_meta (key, value_text) VALUES ('local_hlc_device_id', ?)
                ON CONFLICT(key) DO UPDATE SET value_text = excluded.value_text;
                """,
                bindings: [.text(trimmed)]
            )
        }
    }

    internal func resolvedLocalSyncDeviceIDLocked() -> String {
        if let cached = cachedLocalSyncDeviceID, !cached.isEmpty {
            return cached
        }
        var stored: String?
        try? queryPrepared(
            "SELECT value_text FROM sync_meta WHERE key = 'local_hlc_device_id' LIMIT 1;"
        ) { stmt in
            stored = colText(stmt, 0)
        }
        if let stored, !stored.isEmpty {
            cachedLocalSyncDeviceID = stored
            return stored
        }
        let generated = UUID().uuidString
        cachedLocalSyncDeviceID = generated
        try? runPrepared(
            """
            INSERT INTO sync_meta (key, value_text) VALUES ('local_hlc_device_id', ?)
            ON CONFLICT(key) DO UPDATE SET value_text = excluded.value_text;
            """,
            bindings: [.text(generated)]
        )
        return generated
    }

    internal func nextLocalFieldHLCStampLocked(minimumPhysicalMillis: Int64 = 0) -> FieldHLCStamp {
        let deviceID = resolvedLocalSyncDeviceIDLocked()
        if minimumPhysicalMillis > 0 {
            localHLC.observe(FieldHLCStamp(physicalMillis: minimumPhysicalMillis, counter: 0, deviceID: ""))
        }
        return localHLC.next(deviceID: deviceID)
    }

    internal func upsertMonotonicFieldHLCStampLocked(docID: UUID, fieldID: UUID, stamp: FieldHLCStamp) throws {
        try runPrepared(
            """
            INSERT INTO field_hlc (doc_id, field_id, physical_ms, counter, device_id)
            VALUES (?, ?, ?, ?, ?)
            ON CONFLICT(doc_id, field_id) DO UPDATE SET
                device_id = CASE
                    WHEN excluded.physical_ms > field_hlc.physical_ms
                      OR (excluded.physical_ms = field_hlc.physical_ms AND excluded.counter > field_hlc.counter)
                      OR (excluded.physical_ms = field_hlc.physical_ms AND excluded.counter = field_hlc.counter AND excluded.device_id > field_hlc.device_id)
                    THEN excluded.device_id
                    ELSE field_hlc.device_id
                END,
                counter = CASE
                    WHEN excluded.physical_ms > field_hlc.physical_ms THEN excluded.counter
                    WHEN excluded.physical_ms = field_hlc.physical_ms THEN MAX(field_hlc.counter, excluded.counter)
                    ELSE field_hlc.counter
                END,
                physical_ms = MAX(field_hlc.physical_ms, excluded.physical_ms);
            """,
            bindings: [
                .text(docID.uuidString),
                .text(fieldID.uuidString),
                .int(stamp.physicalMillis),
                .int(Int64(stamp.counter)),
                .text(stamp.deviceID)
            ]
        )
    }

    public func fetchFieldHLCMap(for docID: UUID) throws -> [UUID: FieldHLCStamp] {
        try withSerialQueue {
            var map: [UUID: FieldHLCStamp] = [:]
            try queryPrepared(
                "SELECT field_id, physical_ms, counter, device_id FROM field_hlc WHERE doc_id = ?;",
                bindings: [.text(docID.uuidString)]
            ) { stmt in
                guard let fStr = colText(stmt, 0),
                      let fid = UUID(uuidString: fStr),
                      let dev = colText(stmt, 3) else { return }
                let phys = sqlite3_column_int64(stmt, 1)
                let ctr = Int32(sqlite3_column_int64(stmt, 2))
                map[fid] = FieldHLCStamp(physicalMillis: phys, counter: ctr, deviceID: dev)
            }
            return map
        }
    }

    public func bulkStampFieldHLC(
        _ entries: [(docID: UUID, fieldIDs: Set<UUID>)],
        stamp: FieldHLCStamp
    ) throws {
        guard !entries.isEmpty else { return }
        localHLC.observe(stamp)
        try withSerialQueue {
            try inTransaction {
                for entry in entries where !entry.fieldIDs.isEmpty {
                    for fid in entry.fieldIDs {
                        try upsertMonotonicFieldHLCStampLocked(docID: entry.docID, fieldID: fid, stamp: stamp)
                    }
                }
            }
        }
    }

    public func upsertFieldHLCMap(_ map: [UUID: FieldHLCStamp], for docID: UUID) throws {
        for stamp in map.values {
            localHLC.observe(stamp)
        }
        try withSerialQueue {
            try inTransaction {
                for (fid, stamp) in map {
                    try runPrepared(
                        """
                        INSERT INTO field_hlc (doc_id, field_id, physical_ms, counter, device_id)
                        VALUES (?, ?, ?, ?, ?)
                        ON CONFLICT(doc_id, field_id) DO UPDATE SET
                            physical_ms = excluded.physical_ms,
                            counter = excluded.counter,
                            device_id = excluded.device_id;
                        """,
                        bindings: [
                            .text(docID.uuidString),
                            .text(fid.uuidString),
                            .int(stamp.physicalMillis),
                            .int(Int64(stamp.counter)),
                            .text(stamp.deviceID)
                        ]
                    )
                }
            }
        }
    }

    internal static let remoteSyncThreadKey = "com.curiodb.sqlite.remoteSyncSuppressChangeLog"

    internal var isSuppressingChangeLog: Bool {
        suppressChangeLog || ((Thread.current.threadDictionary[Self.remoteSyncThreadKey] as? Bool) == true)
    }

    /// Executes incoming remote sync mutations without echoing them back into `sync_change_log`,
    /// scoped strictly to the applying thread so concurrent local UI writes are never suppressed.
    public func performRemoteSyncApply(_ block: () throws -> Void) throws {
        remoteSyncApplyLock.lock()
        Thread.current.threadDictionary[Self.remoteSyncThreadKey] = true
        defer {
            Thread.current.threadDictionary.removeObject(forKey: Self.remoteSyncThreadKey)
            remoteSyncApplyLock.unlock()
        }
        try block()
    }

    /// Executes a multi-entity operation atomically inside a single SQLite `BEGIN IMMEDIATE` transaction (`SEC-18`).
    @discardableResult
    public func performInTransaction<T>(_ block: () throws -> T) throws -> T {
        try withSerialQueue {
            var outcome: Result<T, Error>!
            try inTransaction {
                outcome = Result { try block() }
                if case .failure(let err) = outcome {
                    throw err
                }
            }
            return try outcome.get()
        }
    }

    internal func withSerialQueue<T>(_ body: () throws -> T) rethrows -> T {
        if DispatchQueue.getSpecific(key: Self.queueSpecificKey) == ObjectIdentifier(self) {
            return try body()
        }
        return try queue.sync(execute: body)
    }

    public func fetchDeletedEntityTombstones(entityType: String) throws -> [UUID: FieldHLCStamp] {
        try withSerialQueue {
            var map: [UUID: FieldHLCStamp] = [:]
            try queryPrepared(
                "SELECT entity_id, physical_ms, counter, device_id FROM deleted_entities WHERE entity_type = ?;",
                bindings: [.text(entityType)]
            ) { stmt in
                guard let idStr = colText(stmt, 0), let id = UUID(uuidString: idStr) else { return }
                let phys = sqlite3_column_int64(stmt, 1)
                let ctr = Int32(sqlite3_column_int64(stmt, 2))
                let dev = colText(stmt, 3) ?? ""
                map[id] = FieldHLCStamp(physicalMillis: phys, counter: ctr, deviceID: dev)
            }
            return map
        }
    }

    public func upsertDeletedEntityTombstone(entityType: String, entityID: UUID, stamp: FieldHLCStamp) throws {
        localHLC.observe(stamp)
        try withSerialQueue {
            try inTransaction {
                try recordDeletedEntityTombstoneLocked(entityType: entityType, entityID: entityID, explicitStamp: stamp)
            }
        }
    }

    internal func recordDeletedEntityTombstoneLocked(
        entityType: String,
        entityID: UUID,
        explicitStamp: FieldHLCStamp? = nil
    ) throws {
        let nowSec = Date().timeIntervalSince1970
        let resolvedStamp = explicitStamp ?? nextLocalFieldHLCStampLocked(
            minimumPhysicalMillis: FieldValue.clampedInt64(nowSec * 1000.0)
        )
        let phys = resolvedStamp.physicalMillis
        let ctr = Int64(resolvedStamp.counter)
        let dev = resolvedStamp.deviceID
        try runPrepared(
            """
            INSERT INTO deleted_entities (entity_type, entity_id, deleted_at, physical_ms, counter, device_id)
            VALUES (?, ?, ?, ?, ?, ?)
            ON CONFLICT(entity_type, entity_id) DO UPDATE SET
                deleted_at = MAX(deleted_entities.deleted_at, excluded.deleted_at),
                device_id = CASE
                    WHEN excluded.physical_ms > deleted_entities.physical_ms
                      OR (excluded.physical_ms = deleted_entities.physical_ms AND excluded.counter > deleted_entities.counter)
                      OR (excluded.physical_ms = deleted_entities.physical_ms AND excluded.counter = deleted_entities.counter AND excluded.device_id > deleted_entities.device_id)
                    THEN excluded.device_id
                    ELSE deleted_entities.device_id
                END,
                counter = CASE
                    WHEN excluded.physical_ms > deleted_entities.physical_ms THEN excluded.counter
                    WHEN excluded.physical_ms = deleted_entities.physical_ms THEN MAX(deleted_entities.counter, excluded.counter)
                    ELSE deleted_entities.counter
                END,
                physical_ms = MAX(deleted_entities.physical_ms, excluded.physical_ms);
            """,
            bindings: [
                .text(entityType),
                .text(entityID.uuidString),
                .double(nowSec),
                .int(phys),
                .int(ctr),
                .text(dev)
            ]
        )
    }

    internal func clearDeletedEntityTombstoneLocked(entityType: String, entityID: UUID) throws {
        try runPrepared(
            "DELETE FROM deleted_entities WHERE entity_type = ? AND entity_id = ?;",
            bindings: [.text(entityType), .text(entityID.uuidString)]
        )
    }

    internal func recordChangeLog(entityType: String, entityID: UUID, op: String) throws {
        guard !isSuppressingChangeLog else { return }
        try runPrepared(
            "INSERT INTO sync_change_log (entity_type, entity_id, operation, changed_at) VALUES (?, ?, ?, ?);",
            bindings: [
                .text(entityType),
                .text(entityID.uuidString),
                .text(op),
                .double(Date().timeIntervalSince1970)
            ]
        )
    }

    internal func inTransaction(_ block: () throws -> Void) throws {
        if transactionDepth == 0 {
            try execRaw("BEGIN IMMEDIATE TRANSACTION;")
            transactionDepth = 1
            do {
                try block()
                transactionDepth = 0
                try execRaw("COMMIT;")
            } catch {
                transactionDepth = 0
                try? execRaw("ROLLBACK;")
                throw error
            }
        } else {
            let savepoint = "curio_sp_\(transactionDepth)"
            try execRaw("SAVEPOINT \(savepoint);")
            transactionDepth += 1
            do {
                try block()
                transactionDepth -= 1
                try execRaw("RELEASE SAVEPOINT \(savepoint);")
            } catch {
                transactionDepth -= 1
                try? execRaw("ROLLBACK TO SAVEPOINT \(savepoint);")
                try? execRaw("RELEASE SAVEPOINT \(savepoint);")
                throw error
            }
        }
    }

    internal func execRaw(_ sql: String) throws {
        guard let db else { throw CurioDatabaseError.openFailed("Closed") }
        var errMsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &errMsg) != SQLITE_OK {
            let msg = errMsg.map { String(cString: $0) } ?? "SQLite exec error"
            sqlite3_free(errMsg)
            throw CurioDatabaseError.executionFailed(msg)
        }
    }

    internal func querySingleInt(_ sql: String) throws -> Int {
        var result = 0
        try queryPrepared(sql) { stmt in
            result = Int(sqlite3_column_int64(stmt, 0))
        }
        return result
    }

    internal func runPrepared(_ sql: String, bindings: [SQLBind] = []) throws {
        guard let db else { throw CurioDatabaseError.openFailed("Closed") }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            let msg = String(cString: sqlite3_errmsg(db))
            throw CurioDatabaseError.prepareFailed(msg)
        }
        defer { sqlite3_finalize(stmt) }
        try applyBindings(bindings, to: stmt)
        let rc = sqlite3_step(stmt)
        guard rc == SQLITE_DONE || rc == SQLITE_ROW else {
            let msg = String(cString: sqlite3_errmsg(db))
            throw CurioDatabaseError.executionFailed(msg)
        }
    }

    internal func queryPrepared(
        _ sql: String,
        bindings: [SQLBind] = [],
        rowHandler: (OpaquePointer) -> Void
    ) throws {
        guard let db else { throw CurioDatabaseError.openFailed("Closed") }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            let msg = String(cString: sqlite3_errmsg(db))
            throw CurioDatabaseError.prepareFailed(msg)
        }
        defer { sqlite3_finalize(stmt) }
        try applyBindings(bindings, to: stmt)
        var rc = sqlite3_step(stmt)
        while rc == SQLITE_ROW {
            rowHandler(stmt)
            rc = sqlite3_step(stmt)
        }
        guard rc == SQLITE_DONE else {
            let msg = String(cString: sqlite3_errmsg(db))
            throw CurioDatabaseError.executionFailed(msg)
        }
    }

    internal func applyBindings(_ bindings: [SQLBind], to stmt: OpaquePointer) throws {
        for (idx, bind) in bindings.enumerated() {
            let col = Int32(idx + 1)
            let rc: Int32
            switch bind {
            case .null:
                rc = sqlite3_bind_null(stmt, col)
            case .int(let v):
                rc = sqlite3_bind_int64(stmt, col, v)
            case .double(let d):
                rc = sqlite3_bind_double(stmt, col, d)
            case .text(let s):
                rc = s.withCString { cStr in
                    sqlite3_bind_text(stmt, col, cStr, -1, sqliteTransient)
                }
            case .blob(let data):
                if data.isEmpty {
                    var emptyByte: UInt8 = 0
                    rc = withUnsafePointer(to: &emptyByte) { ptr in
                        sqlite3_bind_blob(stmt, col, ptr, 0, sqliteTransient)
                    }
                } else {
                    rc = data.withUnsafeBytes { rawBuf in
                        if let base = rawBuf.baseAddress {
                            return sqlite3_bind_blob(stmt, col, base, Int32(data.count), sqliteTransient)
                        }
                        var emptyByte: UInt8 = 0
                        return withUnsafePointer(to: &emptyByte) { ptr in
                            sqlite3_bind_blob(stmt, col, ptr, 0, sqliteTransient)
                        }
                    }
                }
            }
            if rc != SQLITE_OK {
                throw CurioDatabaseError.executionFailed("Bind failed at parameter \(col)")
            }
        }
    }

    internal func colText(_ stmt: OpaquePointer, _ index: Int32) -> String? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL,
              let ptr = sqlite3_column_text(stmt, index) else { return nil }
        return String(cString: ptr)
    }

    internal func colBlob(_ stmt: OpaquePointer, _ index: Int32) -> Data? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL,
              let ptr = sqlite3_column_blob(stmt, index) else { return nil }
        let count = Int(sqlite3_column_bytes(stmt, index))
        return Data(bytes: ptr, count: count)
    }
}
