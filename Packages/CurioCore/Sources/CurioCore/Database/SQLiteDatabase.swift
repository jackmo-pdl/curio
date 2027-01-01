import Foundation
import SQLite3

public enum CurioDatabaseError: LocalizedError, Sendable {
    case openFailed(String)
    case executionFailed(String)
    case prepareFailed(String)
    case encodingFailed

    public var errorDescription: String? {
        switch self {
        case .openFailed(let msg): return "Database open failed: \(msg)"
        case .executionFailed(let msg): return "Database query failed: \(msg)"
        case .prepareFailed(let msg): return "SQLite statement prepare failed: \(msg)"
        case .encodingFailed: return "Data serialization failed."
        }
    }
}

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public struct SyncChangeRecord: Codable, Hashable, Sendable {
    public var seq: Int64
    public var entityType: String
    public var entityID: UUID
    public var operation: String
    public var changedAt: Date

    public init(seq: Int64, entityType: String, entityID: UUID, operation: String, changedAt: Date) {
        self.seq = seq
        self.entityType = entityType
        self.entityID = entityID
        self.operation = operation
        self.changedAt = changedAt
    }
}

/// Monotonic Hybrid Logical Clock stamp `(physicalMillis, counter, deviceID)` for deterministic per-field conflict resolution.
public struct FieldHLCStamp: Codable, Hashable, Sendable, Comparable {
    public var physicalMillis: Int64
    public var counter: Int32
    public var deviceID: String

    public init(physicalMillis: Int64, counter: Int32 = 0, deviceID: String) {
        self.physicalMillis = physicalMillis
        self.counter = counter
        self.deviceID = deviceID
    }

    public static func < (lhs: FieldHLCStamp, rhs: FieldHLCStamp) -> Bool {
        if lhs.physicalMillis != rhs.physicalMillis {
            return lhs.physicalMillis < rhs.physicalMillis
        }
        if lhs.counter != rhs.counter {
            return lhs.counter < rhs.counter
        }
        return lhs.deviceID < rhs.deviceID
    }
}

/// Encrypted presentation envelope stored inside `documents.cover_media_blob` (`cover_media_tag = 'vault_meta_enc'`)
/// for locked collections so `card_style`, `card_preview_mode`, `card_preview_field_id`, `cover_display_size`,
/// and `page_body_markdown` remain `NULL` in plaintext SQLite columns at rest (`SEC-20`).
internal struct LockedDocumentPresentationEnvelope: Codable {
    var coverBanner: MediaReference?
    var coverDisplaySize: NoteCoverDisplaySize?
    var cardStyle: GalleryCardStyle?
    var cardPreviewMode: CollectionCardPreviewMode?
    var cardPreviewFieldID: UUID?
    var pageBodyMarkdown: String?
}

/// Normalized SQLite3 + FTS5 + Cross-Document Graph persistence engine (`CKSyncEngine` & Signal-Sync ready).
public final class CurioDatabase: @unchecked Sendable {
    internal static let queueSpecificKey = DispatchSpecificKey<ObjectIdentifier>()
    internal let queue = DispatchQueue(label: "com.curiodb.sqlite.serial", qos: .userInitiated)
    internal let remoteSyncApplyLock = NSLock()
    internal let localHLC = HybridLogicalClock()
    internal let jsonEncoder = JSONEncoder()
    internal let jsonDecoder = JSONDecoder()
    internal var cachedLocalSyncDeviceID: String?
    internal var transactionDepth: Int = 0
    internal var db: OpaquePointer?
    internal var suppressChangeLog: Bool = false
    public private(set) var isClosed: Bool = false
    public let databaseURL: URL
    public let vaultCipher: VaultRecordCipherProtocol?

    public init(databaseURL: URL, vaultCipher: VaultRecordCipherProtocol? = nil) throws {
        self.databaseURL = databaseURL
        self.vaultCipher = vaultCipher
        queue.setSpecific(key: Self.queueSpecificKey, value: ObjectIdentifier(self))
        let parent = databaseURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)

        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX
        if sqlite3_open_v2(databaseURL.path, &handle, flags, nil) != SQLITE_OK {
            let msg = handle.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown SQLite error"
            if let handle { sqlite3_close(handle) }
            throw CurioDatabaseError.openFailed(msg)
        }
        self.db = handle
        try configureAndMigrate()
    }

    deinit {
        if let db {
            sqlite3_close_v2(db)
        }
    }

    /// Deterministically checkpoints WAL sidecars and closes the underlying SQLite3 file descriptor
    /// on the database serial queue so temporary test directories and rotated stores can be unlinked
    /// immediately with zero `libsqlite3` `vnode unlinked while in use` warnings.
    public func close() {
        withSerialQueue {
            guard let handle = db else { return }
            _ = sqlite3_wal_checkpoint_v2(handle, nil, SQLITE_CHECKPOINT_TRUNCATE, nil, nil)
            sqlite3_close_v2(handle)
            db = nil
            isClosed = true
        }
    }

    // MARK: - Schema & Migrations

    private func configureAndMigrate() throws {
        try withSerialQueue {
            try execRaw("""
            PRAGMA busy_timeout = 5000;
            PRAGMA journal_mode = WAL;
            PRAGMA synchronous = NORMAL;
            PRAGMA foreign_keys = ON;
            PRAGMA secure_delete = ON;
            PRAGMA temp_store = MEMORY;
            PRAGMA cache_size = -16000;
            CREATE TABLE IF NOT EXISTS schema_migrations (
                version INTEGER PRIMARY KEY,
                applied_at REAL NOT NULL
            );
            """)

            let currentVersion = try querySingleInt("SELECT COALESCE(MAX(version), 0) FROM schema_migrations;")
            if currentVersion < 1 {
                try applyMigrationV1()
                try runPrepared(
                    "INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?);",
                    bindings: [.int(1), .double(Date().timeIntervalSince1970)]
                )
            }
            if currentVersion < 2 {
                try applyMigrationV2()
                try runPrepared(
                    "INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?);",
                    bindings: [.int(2), .double(Date().timeIntervalSince1970)]
                )
            }
            if currentVersion < 3 {
                try applyMigrationV3()
                try runPrepared(
                    "INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?);",
                    bindings: [.int(3), .double(Date().timeIntervalSince1970)]
                )
            }
            if currentVersion < 4 {
                try applyMigrationV4()
                try runPrepared(
                    "INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?);",
                    bindings: [.int(4), .double(Date().timeIntervalSince1970)]
                )
            }
            if currentVersion < 5 {
                try applyMigrationV5()
                try runPrepared(
                    "INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?);",
                    bindings: [.int(5), .double(Date().timeIntervalSince1970)]
                )
            }
            if currentVersion < 6 {
                try applyMigrationV6()
                try runPrepared(
                    "INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?);",
                    bindings: [.int(6), .double(Date().timeIntervalSince1970)]
                )
            }
            if currentVersion < 7 {
                try applyMigrationV7()
                try runPrepared(
                    "INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?);",
                    bindings: [.int(7), .double(Date().timeIntervalSince1970)]
                )
            }
            if currentVersion < 8 {
                try applyMigrationV8()
                try runPrepared(
                    "INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?);",
                    bindings: [.int(8), .double(Date().timeIntervalSince1970)]
                )
            }
            if currentVersion < 9 {
                try applyMigrationV9()
                try runPrepared(
                    "INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?);",
                    bindings: [.int(9), .double(Date().timeIntervalSince1970)]
                )
            }
            if currentVersion < 10 {
                try applyMigrationV10()
                try runPrepared(
                    "INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?);",
                    bindings: [.int(10), .double(Date().timeIntervalSince1970)]
                )
            }
            if currentVersion < 11 {
                try applyMigrationV11()
                try runPrepared(
                    "INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?);",
                    bindings: [.int(11), .double(Date().timeIntervalSince1970)]
                )
            }
            if currentVersion < 12 {
                try applyMigrationV12()
                try runPrepared(
                    "INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?);",
                    bindings: [.int(12), .double(Date().timeIntervalSince1970)]
                )
            }
            if currentVersion < 13 {
                try applyMigrationV13()
                try runPrepared(
                    "INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?);",
                    bindings: [.int(13), .double(Date().timeIntervalSince1970)]
                )
            }
            if currentVersion < 14 {
                // Self-heal any database that recorded overlapping V8–V13 version numbers across dev builds
                // once before recording the V14 schema sentinel, then build the O(log N) FTS5 rowid map.
                try ensureLatestSchemaIntegrity()
                try applyMigrationV14()
                try runPrepared(
                    "INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?);",
                    bindings: [.int(14), .double(Date().timeIntervalSince1970)]
                )
            } else {
                // Fast O(1) sqlite_master guard so databases with missing `deleted_entities` still self-heal.
                let hasDeletedEntities = try querySingleInt(
                    "SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name = 'deleted_entities';"
                ) > 0
                if !hasDeletedEntities {
                    try ensureLatestSchemaIntegrity()
                }
            }
        }
    }

    private func applyMigrationV14() throws {
        try execRaw("""
        CREATE TABLE IF NOT EXISTS documents_fts_map (
            doc_id TEXT PRIMARY KEY,
            collection_id TEXT NOT NULL,
            fts_rowid INTEGER NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_documents_fts_map_collection
            ON documents_fts_map(collection_id);
        """)
        let hasFTSTable = try querySingleInt(
            "SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name = 'documents_fts';"
        ) > 0
        if hasFTSTable {
            try execRaw("""
            INSERT OR REPLACE INTO documents_fts_map (doc_id, collection_id, fts_rowid)
            SELECT doc_id, collection_id, rowid FROM documents_fts;
            """)
        }
    }

    private func ensureLatestSchemaIntegrity() throws {
        try applyMigrationV8()
        try applyMigrationV9()
        try applyMigrationV10()
        try applyMigrationV11()
        try applyMigrationV12()
        try applyMigrationV13()
    }

    private func applyMigrationV13() throws {
        let hasDocumentsTable = try querySingleInt(
            "SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name = 'documents';"
        ) > 0
        guard hasDocumentsTable else { return }

        var docColumns = Set<String>()
        try queryPrepared("PRAGMA table_info(documents);") { stmt in
            if let colName = colText(stmt, 1) {
                docColumns.insert(colName)
            }
        }
        if !docColumns.contains("page_body_markdown") {
            try execRaw("ALTER TABLE documents ADD COLUMN page_body_markdown TEXT;")
        }
    }

    private func applyMigrationV12() throws {
        let hasDocumentsTable = try querySingleInt(
            "SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name = 'documents';"
        ) > 0
        guard hasDocumentsTable else { return }

        var docColumns = Set<String>()
        try queryPrepared("PRAGMA table_info(documents);") { stmt in
            if let colName = colText(stmt, 1) {
                docColumns.insert(colName)
            }
        }
        if !docColumns.contains("card_style") {
            try execRaw("ALTER TABLE documents ADD COLUMN card_style TEXT;")
        }
        if !docColumns.contains("card_preview_mode") {
            try execRaw("ALTER TABLE documents ADD COLUMN card_preview_mode TEXT;")
        }
        if !docColumns.contains("card_preview_field_id") {
            try execRaw("ALTER TABLE documents ADD COLUMN card_preview_field_id TEXT;")
        }
        if !docColumns.contains("cover_display_size") {
            try execRaw("ALTER TABLE documents ADD COLUMN cover_display_size TEXT;")
        }
    }

    private func applyMigrationV11() throws {
        let hasCollectionsTable = try querySingleInt(
            "SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name = 'collections';"
        ) > 0
        if hasCollectionsTable {
            var colColumns = Set<String>()
            try queryPrepared("PRAGMA table_info(collections);") { stmt in
                if let colName = colText(stmt, 1) {
                    colColumns.insert(colName)
                }
            }
            if !colColumns.contains("card_preview_mode") {
                try execRaw("ALTER TABLE collections ADD COLUMN card_preview_mode TEXT NOT NULL DEFAULT 'automatic';")
            }
            if !colColumns.contains("card_preview_field_id") {
                try execRaw("ALTER TABLE collections ADD COLUMN card_preview_field_id TEXT;")
            }
        }

        let hasDocumentsTable = try querySingleInt(
            "SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name = 'documents';"
        ) > 0
        if hasDocumentsTable {
            var docColumns = Set<String>()
            try queryPrepared("PRAGMA table_info(documents);") { stmt in
                if let colName = colText(stmt, 1) {
                    docColumns.insert(colName)
                }
            }
            if !docColumns.contains("cover_media_tag") {
                try execRaw("ALTER TABLE documents ADD COLUMN cover_media_tag TEXT;")
            }
            if !docColumns.contains("cover_media_blob") {
                try execRaw("ALTER TABLE documents ADD COLUMN cover_media_blob BLOB;")
            }
        }
    }

    private func applyMigrationV10() throws {
        let hasCollectionsTable = try querySingleInt(
            "SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name = 'collections';"
        ) > 0
        guard hasCollectionsTable else { return }

        var existingColumns = Set<String>()
        try queryPrepared("PRAGMA table_info(collections);") { stmt in
            if let colName = colText(stmt, 1) {
                existingColumns.insert(colName)
            }
        }
        if !existingColumns.contains("browsing_mode") {
            try execRaw("ALTER TABLE collections ADD COLUMN browsing_mode TEXT;")
        }
        if !existingColumns.contains("gallery_card_style") {
            try execRaw("ALTER TABLE collections ADD COLUMN gallery_card_style TEXT NOT NULL DEFAULT 'framed';")
        }
        try execRaw("""
        UPDATE collections
           SET browsing_mode = CASE
               WHEN container_kind = 'webClips' OR id = 'C2000000-0000-4000-8000-000000000003' THEN 'gallery'
               ELSE 'list'
           END
         WHERE browsing_mode IS NULL OR browsing_mode = '';
        """)
    }

    private func applyMigrationV9() throws {
        try execRaw("""
        CREATE TABLE IF NOT EXISTS deleted_entities (
            entity_type TEXT NOT NULL,
            entity_id TEXT NOT NULL,
            deleted_at REAL NOT NULL,
            physical_ms INTEGER NOT NULL,
            counter INTEGER NOT NULL DEFAULT 0,
            device_id TEXT NOT NULL DEFAULT '',
            PRIMARY KEY (entity_type, entity_id)
        );

        CREATE INDEX IF NOT EXISTS idx_deleted_entities_type
            ON deleted_entities(entity_type);
        """)
    }

    private func applyMigrationV8() throws {
        let hasCollectionsTable = try querySingleInt(
            "SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name = 'collections';"
        ) > 0
        guard hasCollectionsTable else { return }

        var existingColumns = Set<String>()
        try queryPrepared("PRAGMA table_info(collections);") { stmt in
            if let colName = colText(stmt, 1) {
                existingColumns.insert(colName)
            }
        }
        if !existingColumns.contains("item_singular_name") {
            try execRaw("ALTER TABLE collections ADD COLUMN item_singular_name TEXT;")
        }
        if !existingColumns.contains("item_plural_name") {
            try execRaw("ALTER TABLE collections ADD COLUMN item_plural_name TEXT;")
        }
    }

    private func applyMigrationV7() throws {
        let hasFieldsTable = try querySingleInt(
            "SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name = 'fields';"
        ) > 0
        guard hasFieldsTable else { return }

        let decoder = JSONDecoder()
        let encoder = JSONEncoder()
        var updates: [(id: String, blob: Data)] = []

        try queryPrepared("SELECT id, kind, config_json FROM fields;") { stmt in
            guard let idStr = colText(stmt, 0),
                  let kindStr = colText(stmt, 1) else { return }
            var cfg = colBlob(stmt, 2).flatMap { try? decoder.decode(FieldConfiguration.self, from: $0) } ?? FieldConfiguration()
            let isImageCapable = (kindStr == FieldKind.image.rawValue)
                || (kindStr == FieldKind.group.rawValue && cfg.groupItemKind == .image)
            if isImageCapable && !cfg.allowWebImageSearch {
                cfg.allowWebImageSearch = true
                if let encoded = try? encoder.encode(cfg) {
                    updates.append((idStr, encoded))
                }
            }
        }

        for item in updates {
            try runPrepared(
                "UPDATE fields SET config_json = ? WHERE id = ?;",
                bindings: [.blob(item.blob), .text(item.id)]
            )
        }
    }

    private func applyMigrationV6() throws {
        try execRaw("""
        ALTER TABLE collections ADD COLUMN container_kind TEXT NOT NULL DEFAULT 'collection';
        ALTER TABLE collections ADD COLUMN shows_icon INTEGER NOT NULL DEFAULT 1;
        """)
    }

    private func applyMigrationV5() throws {
        try execRaw("""
        ALTER TABLE collections ADD COLUMN shortcuts_policy TEXT NOT NULL DEFAULT 'allowed';
        ALTER TABLE collections ADD COLUMN shortcuts_alias_code TEXT NOT NULL DEFAULT '';
        UPDATE collections
           SET shortcuts_alias_code = 'CUR-' || UPPER(SUBSTR(id, 1, 4))
         WHERE shortcuts_alias_code = '';
        """)
    }

    private func applyMigrationV4() throws {
        try execRaw("""
        ALTER TABLE collections ADD COLUMN local_only INTEGER NOT NULL DEFAULT 0;

        CREATE TABLE IF NOT EXISTS field_hlc (
            doc_id TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE,
            field_id TEXT NOT NULL,
            physical_ms INTEGER NOT NULL,
            counter INTEGER NOT NULL DEFAULT 0,
            device_id TEXT NOT NULL,
            PRIMARY KEY (doc_id, field_id)
        );

        CREATE INDEX IF NOT EXISTS idx_field_hlc_doc
            ON field_hlc(doc_id);
        """)
    }

    private func applyMigrationV3() throws {
        try execRaw("""
        ALTER TABLE collections ADD COLUMN summary_entries_json BLOB;
        ALTER TABLE collections ADD COLUMN summary_pinned_bottom INTEGER NOT NULL DEFAULT 0;
        ALTER TABLE collections ADD COLUMN grouping_mode TEXT NOT NULL DEFAULT 'dividers';
        ALTER TABLE collections ADD COLUMN autofill_enabled INTEGER NOT NULL DEFAULT 1;
        """)
    }

    private func applyMigrationV2() throws {
        try execRaw("""
        ALTER TABLE collections ADD COLUMN show_summary_ribbon INTEGER NOT NULL DEFAULT 0;
        ALTER TABLE collections ADD COLUMN show_item_count_summary INTEGER NOT NULL DEFAULT 1;
        """)
    }

    private func applyMigrationV1() throws {
        try execRaw("""
        CREATE TABLE IF NOT EXISTS collections (
            id TEXT PRIMARY KEY NOT NULL,
            parent_id TEXT REFERENCES collections(id) ON DELETE SET NULL,
            name TEXT NOT NULL,
            subtitle TEXT NOT NULL DEFAULT '',
            icon_name TEXT NOT NULL,
            accent_hex TEXT NOT NULL,
            is_locked INTEGER NOT NULL DEFAULT 0,
            default_layout TEXT NOT NULL DEFAULT 'grid',
            catalog_category TEXT NOT NULL DEFAULT 'books',
            custom_catalog_json BLOB,
            sort_order INTEGER NOT NULL DEFAULT 0,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL
        );

        CREATE INDEX IF NOT EXISTS idx_collections_parent
            ON collections(parent_id, sort_order);

        CREATE TABLE IF NOT EXISTS picklists (
            id TEXT PRIMARY KEY NOT NULL,
            name TEXT NOT NULL,
            options_json BLOB NOT NULL
        );

        CREATE TABLE IF NOT EXISTS fields (
            id TEXT PRIMARY KEY NOT NULL,
            collection_id TEXT NOT NULL REFERENCES collections(id) ON DELETE CASCADE,
            name TEXT NOT NULL,
            kind TEXT NOT NULL,
            sort_order INTEGER NOT NULL DEFAULT 0,
            is_primary_title INTEGER NOT NULL DEFAULT 0,
            is_subtitle INTEGER NOT NULL DEFAULT 0,
            is_cover_image INTEGER NOT NULL DEFAULT 0,
            is_required INTEGER NOT NULL DEFAULT 0,
            show_in_table INTEGER NOT NULL DEFAULT 1,
            show_in_card INTEGER NOT NULL DEFAULT 1,
            footer_summary TEXT,
            config_json BLOB NOT NULL
        );

        CREATE INDEX IF NOT EXISTS idx_fields_collection
            ON fields(collection_id, sort_order);

        CREATE TABLE IF NOT EXISTS saved_views (
            id TEXT PRIMARY KEY NOT NULL,
            collection_id TEXT NOT NULL REFERENCES collections(id) ON DELETE CASCADE,
            payload_json BLOB NOT NULL
        );

        CREATE INDEX IF NOT EXISTS idx_saved_views_collection
            ON saved_views(collection_id);

        CREATE TABLE IF NOT EXISTS documents (
            id TEXT PRIMARY KEY NOT NULL,
            short_id TEXT NOT NULL,
            collection_id TEXT NOT NULL REFERENCES collections(id) ON DELETE CASCADE,
            is_favorite INTEGER NOT NULL DEFAULT 0,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL
        );

        CREATE INDEX IF NOT EXISTS idx_documents_collection
            ON documents(collection_id, updated_at DESC);
        CREATE UNIQUE INDEX IF NOT EXISTS idx_documents_short_id
            ON documents(short_id);

        CREATE TABLE IF NOT EXISTS document_values (
            doc_id TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE,
            field_id TEXT NOT NULL REFERENCES fields(id) ON DELETE CASCADE,
            value_tag TEXT NOT NULL,
            text_val TEXT,
            num_val REAL,
            int_val INTEGER,
            blob_val BLOB,
            PRIMARY KEY (doc_id, field_id)
        );

        CREATE INDEX IF NOT EXISTS idx_doc_values_field_text
            ON document_values(field_id, text_val);
        CREATE INDEX IF NOT EXISTS idx_doc_values_field_num
            ON document_values(field_id, num_val);

        CREATE TABLE IF NOT EXISTS document_links (
            source_doc_id TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE,
            field_id TEXT NOT NULL REFERENCES fields(id) ON DELETE CASCADE,
            target_doc_id TEXT NOT NULL REFERENCES documents(id) ON DELETE CASCADE,
            position INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY (source_doc_id, field_id, target_doc_id)
        );

        CREATE INDEX IF NOT EXISTS idx_doc_links_source
            ON document_links(source_doc_id, field_id, position);
        CREATE INDEX IF NOT EXISTS idx_doc_links_target
            ON document_links(target_doc_id, field_id);

        CREATE VIRTUAL TABLE IF NOT EXISTS documents_fts USING fts5(
            doc_id UNINDEXED,
            collection_id UNINDEXED,
            title_text,
            body_text,
            tokenize = 'unicode61 remove_diacritics 2'
        );

        CREATE TABLE IF NOT EXISTS sync_change_log (
            seq INTEGER PRIMARY KEY AUTOINCREMENT,
            entity_type TEXT NOT NULL,
            entity_id TEXT NOT NULL,
            operation TEXT NOT NULL,
            changed_at REAL NOT NULL
        );
        """)
    }

    // MARK: - Forensic Hygiene & Verification

    /// Verifies live SQLite `PRAGMA secure_delete` state (`true` means deleted rows are overwritten with zeroes).
    public var isSecureDeleteEnabled: Bool {
        ((try? withSerialQueue { try querySingleInt("PRAGMA secure_delete;") }) ?? 0) != 0
    }

    /// Rebuilds the FTS5 index (purging deleted/locked shadow tokens), checkpoints & truncates the WAL journal, and runs `VACUUM`.
    public func compactAndWipeFreeSpace() throws {
        try withSerialQueue {
            try execRaw("INSERT INTO documents_fts(documents_fts) VALUES('rebuild');")
            try execRaw("PRAGMA wal_checkpoint(TRUNCATE);")
            try execRaw("VACUUM;")
            try execRaw("""
            DELETE FROM documents_fts_map;
            INSERT OR REPLACE INTO documents_fts_map (doc_id, collection_id, fts_rowid)
            SELECT doc_id, collection_id, rowid FROM documents_fts;
            """)
            try execRaw("PRAGMA wal_checkpoint(TRUNCATE);")
        }
    }

    private func deleteFTSDocumentLocked(docID: String) throws {
        var rowids: [Int64] = []
        try queryPrepared(
            "SELECT fts_rowid FROM documents_fts_map WHERE doc_id = ?;",
            bindings: [.text(docID)]
        ) { stmt in
            rowids.append(sqlite3_column_int64(stmt, 0))
        }
        guard !rowids.isEmpty else { return }
        for rid in rowids {
            try runPrepared("DELETE FROM documents_fts WHERE rowid = ?;", bindings: [.int(rid)])
        }
        try runPrepared("DELETE FROM documents_fts_map WHERE doc_id = ?;", bindings: [.text(docID)])
    }

    private func deleteFTSCollectionLocked(collectionID: String) throws {
        var rowids: [Int64] = []
        try queryPrepared(
            "SELECT fts_rowid FROM documents_fts_map WHERE collection_id = ?;",
            bindings: [.text(collectionID)]
        ) { stmt in
            rowids.append(sqlite3_column_int64(stmt, 0))
        }
        for rid in rowids {
            try runPrepared("DELETE FROM documents_fts WHERE rowid = ?;", bindings: [.int(rid)])
        }
        try runPrepared("DELETE FROM documents_fts_map WHERE collection_id = ?;", bindings: [.text(collectionID)])
    }

    private func upsertFTSDocumentLocked(
        docID: String,
        collectionID: String,
        title: String,
        body: String
    ) throws {
        try deleteFTSDocumentLocked(docID: docID)
        try runPrepared(
            "INSERT INTO documents_fts (doc_id, collection_id, title_text, body_text) VALUES (?, ?, ?, ?);",
            bindings: [
                .text(docID),
                .text(collectionID),
                .text(title),
                .text(body)
            ]
        )
        if let handle = db {
            let rowid = sqlite3_last_insert_rowid(handle)
            try runPrepared(
                "INSERT OR REPLACE INTO documents_fts_map (doc_id, collection_id, fts_rowid) VALUES (?, ?, ?);",
                bindings: [.text(docID), .text(collectionID), .int(rowid)]
            )
        }
    }

    // MARK: - Collections CRUD

    /// Returns `[documentID: collectionID]` directly from SQLite `documents` without decrypting payloads,
    /// including documents residing inside session-locked protected collections (`SEC-05`).
    public func fetchDocumentCollectionMap() throws -> [UUID: UUID] {
        try withSerialQueue {
            var map: [UUID: UUID] = [:]
            try queryPrepared("SELECT id, collection_id FROM documents;") { stmt in
                guard let docStr = colText(stmt, 0),
                      let colStr = colText(stmt, 1),
                      let docID = UUID(uuidString: docStr),
                      let colID = UUID(uuidString: colStr) else {
                    return
                }
                map[docID] = colID
            }
            return map
        }
    }

    public func fetchAllCollections() throws -> [CollectionSchema] {
        try withSerialQueue {
            let decoder = JSONDecoder()
            var items: [CollectionSchema] = []
            try queryPrepared(
                """
                SELECT id, parent_id, name, subtitle, icon_name, accent_hex, is_locked,
                       default_layout, catalog_category, custom_catalog_json, sort_order, created_at, updated_at,
                       show_summary_ribbon, show_item_count_summary,
                       summary_entries_json, summary_pinned_bottom, grouping_mode, autofill_enabled, local_only,
                       shortcuts_policy, shortcuts_alias_code, container_kind, shows_icon,
                       item_singular_name, item_plural_name, browsing_mode, gallery_card_style,
                       card_preview_mode, card_preview_field_id
                FROM collections
                ORDER BY sort_order ASC, created_at ASC;
                """
            ) { stmt in
                guard let idStr = colText(stmt, 0), let id = UUID(uuidString: idStr) else { return }
                let parentID = colText(stmt, 1).flatMap(UUID.init(uuidString:))
                let name = colText(stmt, 2) ?? "Untitled"
                let subtitle = colText(stmt, 3) ?? ""
                let iconName = colText(stmt, 4) ?? "folder"
                let accentHex = colText(stmt, 5) ?? "#0088FF"
                let isLocked = sqlite3_column_int64(stmt, 6) != 0
                let layout = ViewLayoutMode(rawValue: colText(stmt, 7) ?? "table") ?? .table
                let cat = CatalogCategory(rawValue: colText(stmt, 8) ?? "books") ?? .books
                let customConfig: CustomRESTCatalogConfig? = colBlob(stmt, 9).flatMap {
                    try? decoder.decode(CustomRESTCatalogConfig.self, from: $0)
                }
                let sortOrder = Int(sqlite3_column_int64(stmt, 10))
                let createdAt = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 11))
                let updatedAt = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 12))
                let showSummaryRibbon = sqlite3_column_int64(stmt, 13) != 0
                let showItemCountInSummary = sqlite3_column_int64(stmt, 14) != 0
                let summaryEntries: [CollectionSummaryEntry] = colBlob(stmt, 15).flatMap {
                    try? decoder.decode([CollectionSummaryEntry].self, from: $0)
                } ?? []
                let summaryPinnedToBottom = sqlite3_column_int64(stmt, 16) != 0
                let groupingMode = CollectionGroupingMode(rawValue: colText(stmt, 17) ?? "dividers") ?? .dividers
                let autoFillEnabled = sqlite3_column_int64(stmt, 18) != 0
                let localOnly = sqlite3_column_int64(stmt, 19) != 0
                let shortcutsPolicy = CollectionShortcutsPolicy(rawValue: colText(stmt, 20) ?? "allowed") ?? .allowed
                let rawAlias = colText(stmt, 21)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let shortcutsAliasCode = rawAlias.isEmpty ? CollectionSchema.defaultShortcutsAliasCode(for: id) : rawAlias
                let containerKind = CollectionContainerKind(rawValue: colText(stmt, 22) ?? "collection") ?? .collection
                let showsIcon = sqlite3_column_type(stmt, 23) == SQLITE_NULL ? true : (sqlite3_column_int64(stmt, 23) != 0)
                let itemSingularName = colText(stmt, 24)
                let itemPluralName = colText(stmt, 25)
                let browsingMode = colText(stmt, 26).flatMap(CollectionBrowsingMode.init(rawValue:))
                    ?? (containerKind == .webClips ? .gallery : .list)
                let galleryCardStyle = colText(stmt, 27).flatMap(GalleryCardStyle.init(rawValue:)) ?? .framed
                let cardPreviewMode = colText(stmt, 28).flatMap(CollectionCardPreviewMode.init(rawValue:)) ?? .automatic
                let cardPreviewFieldID = colText(stmt, 29).flatMap(UUID.init(uuidString:))

                items.append(
                    CollectionSchema(
                        id: id,
                        parentID: parentID,
                        containerKind: containerKind,
                        name: name,
                        subtitle: subtitle,
                        iconName: iconName,
                        showsIcon: showsIcon,
                        accentHex: accentHex,
                        isLocked: isLocked,
                        localOnly: localOnly,
                        defaultLayout: layout,
                        catalogCategory: cat,
                        autoFillEnabled: autoFillEnabled,
                        customCatalogConfig: customConfig,
                        showSummaryRibbon: showSummaryRibbon,
                        showItemCountInSummary: showItemCountInSummary,
                        summaryEntries: summaryEntries,
                        summaryPinnedToBottom: summaryPinnedToBottom,
                        groupingMode: groupingMode,
                        sortOrder: sortOrder,
                        createdAt: createdAt,
                        updatedAt: updatedAt,
                        shortcutsPolicy: shortcutsPolicy,
                        shortcutsAliasCode: shortcutsAliasCode,
                        itemSingularName: itemSingularName,
                        itemPluralName: itemPluralName,
                        browsingMode: browsingMode,
                        galleryCardStyle: galleryCardStyle,
                        cardPreviewMode: cardPreviewMode,
                        cardPreviewFieldID: cardPreviewFieldID
                    )
                )
            }
            return items
        }
    }

    public func upsertCollection(_ collection: CollectionSchema) throws {
        try withSerialQueue {
            try inTransaction {
                try upsertCollectionLocked(collection)
            }
        }
    }

    private func fetchCollectionIsLockedFlagLocked(_ id: UUID) throws -> Bool? {
        var existingLocked: Bool?
        try queryPrepared(
            "SELECT is_locked FROM collections WHERE id = ? LIMIT 1;",
            bindings: [.text(id.uuidString)]
        ) { stmt in
            existingLocked = sqlite3_column_int64(stmt, 0) != 0
        }
        return existingLocked
    }

    private func upsertCollectionLocked(
        _ collection: CollectionSchema,
        allowLockStateTransition: Bool = false
    ) throws {
        var effectiveCollection = collection
        if let wasLocked = try fetchCollectionIsLockedFlagLocked(collection.id) {
            if wasLocked && !collection.isLocked && !allowLockStateTransition {
                if let cipher = vaultCipher, !cipher.isVaultKeyAvailable {
                    throw CurioSecurityError.vaultLocked
                }
                effectiveCollection.isLocked = true
            } else if !wasLocked && collection.isLocked && !allowLockStateTransition {
                if let cipher = vaultCipher, !cipher.isVaultKeyAvailable {
                    var hasExistingDocs = false
                    try queryPrepared(
                        "SELECT 1 FROM documents WHERE collection_id = ? LIMIT 1;",
                        bindings: [.text(collection.id.uuidString)]
                    ) { _ in
                        hasExistingDocs = true
                    }
                    if hasExistingDocs {
                        throw CurioSecurityError.vaultLocked
                    }
                }
            }
        }
        let encoder = JSONEncoder()
        let customBlob = try effectiveCollection.customCatalogConfig.map { try encoder.encode($0) }
        let summaryBlob = try encoder.encode(effectiveCollection.summaryEntries)
        let resolvedAlias = effectiveCollection.shortcutsAliasCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? CollectionSchema.defaultShortcutsAliasCode(for: effectiveCollection.id)
            : effectiveCollection.shortcutsAliasCode.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedSingular = effectiveCollection.itemSingularName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cleanedPlural = effectiveCollection.itemPluralName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        try runPrepared(
            """
            INSERT INTO collections (
                id, parent_id, name, subtitle, icon_name, accent_hex, is_locked,
                default_layout, catalog_category, custom_catalog_json, sort_order, created_at, updated_at,
                show_summary_ribbon, show_item_count_summary,
                summary_entries_json, summary_pinned_bottom, grouping_mode, autofill_enabled, local_only,
                shortcuts_policy, shortcuts_alias_code, container_kind, shows_icon,
                item_singular_name, item_plural_name, browsing_mode, gallery_card_style,
                card_preview_mode, card_preview_field_id
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                parent_id = excluded.parent_id,
                name = excluded.name,
                subtitle = excluded.subtitle,
                icon_name = excluded.icon_name,
                accent_hex = excluded.accent_hex,
                is_locked = excluded.is_locked,
                default_layout = excluded.default_layout,
                catalog_category = excluded.catalog_category,
                custom_catalog_json = excluded.custom_catalog_json,
                sort_order = excluded.sort_order,
                updated_at = excluded.updated_at,
                show_summary_ribbon = excluded.show_summary_ribbon,
                show_item_count_summary = excluded.show_item_count_summary,
                summary_entries_json = excluded.summary_entries_json,
                summary_pinned_bottom = excluded.summary_pinned_bottom,
                grouping_mode = excluded.grouping_mode,
                autofill_enabled = excluded.autofill_enabled,
                local_only = excluded.local_only,
                shortcuts_policy = excluded.shortcuts_policy,
                shortcuts_alias_code = excluded.shortcuts_alias_code,
                container_kind = excluded.container_kind,
                shows_icon = excluded.shows_icon,
                item_singular_name = excluded.item_singular_name,
                item_plural_name = excluded.item_plural_name,
                browsing_mode = excluded.browsing_mode,
                gallery_card_style = excluded.gallery_card_style,
                card_preview_mode = excluded.card_preview_mode,
                card_preview_field_id = excluded.card_preview_field_id;
            """,
            bindings: [
                .text(effectiveCollection.id.uuidString),
                effectiveCollection.parentID.map { .text($0.uuidString) } ?? .null,
                .text(effectiveCollection.name),
                .text(effectiveCollection.subtitle),
                .text(effectiveCollection.iconName),
                .text(effectiveCollection.accentHex),
                .int(effectiveCollection.isLocked ? 1 : 0),
                .text(effectiveCollection.defaultLayout.rawValue),
                .text(effectiveCollection.catalogCategory.rawValue),
                customBlob.map { .blob($0) } ?? .null,
                .int(Int64(effectiveCollection.sortOrder)),
                .double(effectiveCollection.createdAt.timeIntervalSince1970),
                .double(effectiveCollection.updatedAt.timeIntervalSince1970),
                .int(effectiveCollection.showSummaryRibbon ? 1 : 0),
                .int(effectiveCollection.showItemCountInSummary ? 1 : 0),
                .blob(summaryBlob),
                .int(effectiveCollection.summaryPinnedToBottom ? 1 : 0),
                .text(effectiveCollection.groupingMode.rawValue),
                .int(effectiveCollection.autoFillEnabled ? 1 : 0),
                .int(effectiveCollection.localOnly ? 1 : 0),
                .text(effectiveCollection.shortcutsPolicy.rawValue),
                .text(resolvedAlias),
                .text(effectiveCollection.containerKind.rawValue),
                .int(effectiveCollection.showsIcon ? 1 : 0),
                cleanedSingular.isEmpty ? .null : .text(cleanedSingular),
                cleanedPlural.isEmpty ? .null : .text(cleanedPlural),
                .text(effectiveCollection.browsingMode.rawValue),
                .text(effectiveCollection.galleryCardStyle.rawValue),
                .text(effectiveCollection.cardPreviewMode.rawValue),
                effectiveCollection.cardPreviewFieldID.map { .text($0.uuidString) } ?? .null
            ]
        )

        if effectiveCollection.isLocked {
            try runPrepared(
                "DELETE FROM documents_fts WHERE collection_id = ?;",
                bindings: [.text(effectiveCollection.id.uuidString)]
            )
        }
        try clearDeletedEntityTombstoneLocked(entityType: "collection", entityID: effectiveCollection.id)
        try recordChangeLog(entityType: "collection", entityID: effectiveCollection.id, op: "upsert")
    }

    /// Atomically updates a collection schema and re-encrypts or decrypts all its documents inside a single SQLite transaction.
    /// Throws `CurioSecurityError.vaultLocked` before touching any row if unprotecting while the vault or collection session is locked.
    public func transitionCollectionLockState(
        _ collection: CollectionSchema,
        fields: [FieldDefinition],
        isCollectionSessionUnlocked: Bool
    ) throws {
        try withSerialQueue {
            let wasLocked = (try fetchCollectionIsLockedFlagLocked(collection.id)) ?? false
            if wasLocked != collection.isLocked {
                guard let cipher = vaultCipher, cipher.isVaultKeyAvailable else {
                    throw CurioSecurityError.vaultLocked
                }
                if wasLocked && !collection.isLocked && !isCollectionSessionUnlocked {
                    throw CurioSecurityError.vaultLocked
                }
                let (allHydrated, _) = try fetchAllDocumentsLocked(unlockedCollectionIDs: nil)
                let targetDocs = allHydrated.filter { $0.collectionID == collection.id }
                try inTransaction {
                    try upsertCollectionLocked(collection, allowLockStateTransition: true)
                    for doc in targetDocs {
                        _ = try upsertDocumentLocked(doc, collectionFields: fields, collectionIsLocked: collection.isLocked)
                    }
                }
            } else {
                try inTransaction {
                    try upsertCollectionLocked(collection)
                }
            }
        }
    }

    public func deleteCollection(id: UUID) throws {
        try withSerialQueue {
            try inTransaction {
                try runPrepared("DELETE FROM documents_fts WHERE collection_id = ?;", bindings: [.text(id.uuidString)])
                try runPrepared("DELETE FROM collections WHERE id = ?;", bindings: [.text(id.uuidString)])
                try recordDeletedEntityTombstoneLocked(entityType: "collection", entityID: id)
                try recordChangeLog(entityType: "collection", entityID: id, op: "delete")
            }
        }
    }

    // MARK: - Picklists CRUD

    public func fetchAllPicklists() throws -> [PicklistDefinition] {
        try withSerialQueue {
            let decoder = JSONDecoder()
            var lists: [PicklistDefinition] = []
            try queryPrepared("SELECT id, name, options_json FROM picklists ORDER BY name ASC;") { stmt in
                guard let idStr = colText(stmt, 0),
                      let id = UUID(uuidString: idStr),
                      let name = colText(stmt, 1),
                      let blob = colBlob(stmt, 2),
                      let opts = try? decoder.decode([PicklistOption].self, from: blob) else { return }
                lists.append(PicklistDefinition(id: id, name: name, options: opts))
            }
            return lists
        }
    }

    public func upsertPicklist(_ list: PicklistDefinition) throws {
        try withSerialQueue {
            try inTransaction {
                try upsertPicklistLocked(list)
            }
        }
    }

    private func upsertPicklistLocked(_ list: PicklistDefinition) throws {
        let blob = try JSONEncoder().encode(list.options)
        try runPrepared(
            """
            INSERT INTO picklists (id, name, options_json) VALUES (?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET name = excluded.name, options_json = excluded.options_json;
            """,
            bindings: [.text(list.id.uuidString), .text(list.name), .blob(blob)]
        )
        try clearDeletedEntityTombstoneLocked(entityType: "picklist", entityID: list.id)
        try recordChangeLog(entityType: "picklist", entityID: list.id, op: "upsert")
    }

    public func deletePicklist(id: UUID) throws {
        try withSerialQueue {
            try inTransaction {
                try runPrepared("DELETE FROM picklists WHERE id = ?;", bindings: [.text(id.uuidString)])
                try recordDeletedEntityTombstoneLocked(entityType: "picklist", entityID: id)
                try recordChangeLog(entityType: "picklist", entityID: id, op: "delete")
            }
        }
    }

    // MARK: - Fields CRUD

    public func fetchAllFields() throws -> [FieldDefinition] {
        try withSerialQueue {
            let decoder = JSONDecoder()
            var fields: [FieldDefinition] = []
            try queryPrepared(
                """
                SELECT id, collection_id, name, kind, sort_order, is_primary_title, is_subtitle,
                       is_cover_image, is_required, show_in_table, show_in_card, footer_summary, config_json
                FROM fields
                ORDER BY sort_order ASC;
                """
            ) { stmt in
                guard let idStr = colText(stmt, 0), let id = UUID(uuidString: idStr),
                      let colStr = colText(stmt, 1), let colID = UUID(uuidString: colStr),
                      let name = colText(stmt, 2),
                      let kindStr = colText(stmt, 3), let kind = FieldKind(rawValue: kindStr) else { return }
                let sortOrder = Int(sqlite3_column_int64(stmt, 4))
                let isPrimaryTitle = sqlite3_column_int64(stmt, 5) != 0
                let isSubtitle = sqlite3_column_int64(stmt, 6) != 0
                let isCoverImage = sqlite3_column_int64(stmt, 7) != 0
                let isRequired = sqlite3_column_int64(stmt, 8) != 0
                let showInTable = sqlite3_column_int64(stmt, 9) != 0
                let showInCard = sqlite3_column_int64(stmt, 10) != 0
                let footer = colText(stmt, 11).flatMap(SummaryFunction.init(rawValue:))
                let config = colBlob(stmt, 12).flatMap {
                    try? decoder.decode(FieldConfiguration.self, from: $0)
                } ?? FieldConfiguration()

                fields.append(
                    FieldDefinition(
                        id: id,
                        collectionID: colID,
                        name: name,
                        kind: kind,
                        sortOrder: sortOrder,
                        isPrimaryTitle: isPrimaryTitle,
                        isSubtitle: isSubtitle,
                        isCoverImage: isCoverImage,
                        isRequired: isRequired,
                        showInTable: showInTable,
                        showInCard: showInCard,
                        footerSummary: footer,
                        configuration: config
                    )
                )
            }
            return fields
        }
    }

    public func upsertField(_ field: FieldDefinition) throws {
        try withSerialQueue {
            try inTransaction {
                try upsertFieldLocked(field)
            }
        }
    }

    private func upsertFieldLocked(_ field: FieldDefinition) throws {
        let configData = try JSONEncoder().encode(field.configuration)
        try runPrepared(
            """
            INSERT INTO fields (
                id, collection_id, name, kind, sort_order, is_primary_title, is_subtitle,
                is_cover_image, is_required, show_in_table, show_in_card, footer_summary, config_json
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                name = excluded.name,
                kind = excluded.kind,
                sort_order = excluded.sort_order,
                is_primary_title = excluded.is_primary_title,
                is_subtitle = excluded.is_subtitle,
                is_cover_image = excluded.is_cover_image,
                is_required = excluded.is_required,
                show_in_table = excluded.show_in_table,
                show_in_card = excluded.show_in_card,
                footer_summary = excluded.footer_summary,
                config_json = excluded.config_json;
            """,
            bindings: [
                .text(field.id.uuidString),
                .text(field.collectionID.uuidString),
                .text(field.name),
                .text(field.kind.rawValue),
                .int(Int64(field.sortOrder)),
                .int(field.isPrimaryTitle ? 1 : 0),
                .int(field.isSubtitle ? 1 : 0),
                .int(field.isCoverImage ? 1 : 0),
                .int(field.isRequired ? 1 : 0),
                .int(field.showInTable ? 1 : 0),
                .int(field.showInCard ? 1 : 0),
                field.footerSummary.map { .text($0.rawValue) } ?? .null,
                .blob(configData)
            ]
        )
        try clearDeletedEntityTombstoneLocked(entityType: "field", entityID: field.id)
        try recordChangeLog(entityType: "field", entityID: field.id, op: "upsert")
    }

    public func deleteField(id: UUID) throws {
        try withSerialQueue {
            try inTransaction {
                try runPrepared("DELETE FROM fields WHERE id = ?;", bindings: [.text(id.uuidString)])
                try recordDeletedEntityTombstoneLocked(entityType: "field", entityID: id)
                try recordChangeLog(entityType: "field", entityID: id, op: "delete")
            }
        }
    }

    // MARK: - Saved Views CRUD

    public func fetchAllSavedViews() throws -> [SavedViewDefinition] {
        try withSerialQueue {
            let decoder = JSONDecoder()
            var views: [SavedViewDefinition] = []
            try queryPrepared("SELECT payload_json FROM saved_views;") { stmt in
                if let blob = colBlob(stmt, 0),
                   let v = try? decoder.decode(SavedViewDefinition.self, from: blob) {
                    views.append(v)
                }
            }
            return views
        }
    }

    public func upsertSavedView(_ view: SavedViewDefinition) throws {
        try withSerialQueue {
            try inTransaction {
                try upsertSavedViewLocked(view)
            }
        }
    }

    private func upsertSavedViewLocked(_ view: SavedViewDefinition) throws {
        let blob = try JSONEncoder().encode(view)
        try runPrepared(
            """
            INSERT INTO saved_views (id, collection_id, payload_json) VALUES (?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET payload_json = excluded.payload_json;
            """,
            bindings: [.text(view.id.uuidString), .text(view.collectionID.uuidString), .blob(blob)]
        )
        try clearDeletedEntityTombstoneLocked(entityType: "saved_view", entityID: view.id)
        try recordChangeLog(entityType: "saved_view", entityID: view.id, op: "upsert")
    }

    public func deleteSavedView(id: UUID) throws {
        try withSerialQueue {
            try inTransaction {
                try runPrepared("DELETE FROM saved_views WHERE id = ?;", bindings: [.text(id.uuidString)])
                try recordDeletedEntityTombstoneLocked(entityType: "saved_view", entityID: id)
                try recordChangeLog(entityType: "saved_view", entityID: id, op: "delete")
            }
        }
    }

    // MARK: - Documents, Normalized Values, Links & FTS5

    public func fetchAllDocuments(unlockedCollectionIDs: Set<UUID>? = nil) throws -> (
        documents: [DocumentRecord],
        inverseIndex: [FormulaEvaluationContext.InverseLinkKey: [UUID]]
    ) {
        try withSerialQueue {
            try fetchAllDocumentsLocked(unlockedCollectionIDs: unlockedCollectionIDs)
        }
    }

    private func fetchAllDocumentsLocked(unlockedCollectionIDs: Set<UUID>?) throws -> (
        documents: [DocumentRecord],
        inverseIndex: [FormulaEvaluationContext.InverseLinkKey: [UUID]]
    ) {
        let decoder = jsonDecoder
        var lockedCollectionIDs: Set<UUID> = []
        try queryPrepared("SELECT id, is_locked FROM collections;") { stmt in
            guard let idStr = colText(stmt, 0), let id = UUID(uuidString: idStr) else { return }
            if sqlite3_column_int64(stmt, 1) != 0 {
                lockedCollectionIDs.insert(id)
            }
        }

        func isCollectionHydrationAllowed(_ colID: UUID) -> Bool {
            guard lockedCollectionIDs.contains(colID) else { return true }
            if let unlockedSet = unlockedCollectionIDs, !unlockedSet.contains(colID) {
                return false
            }
            if let cipher = vaultCipher {
                return cipher.isVaultKeyAvailable
            }
            return true
        }

        var docOrder: [UUID] = []
        var docMap: [UUID: DocumentRecord] = [:]

        try queryPrepared(
            """
            SELECT id, short_id, collection_id, is_favorite, created_at, updated_at,
                   cover_media_tag, cover_media_blob, card_style, card_preview_mode, card_preview_field_id,
                   cover_display_size, page_body_markdown
            FROM documents
            ORDER BY created_at DESC;
            """
        ) { stmt in
            guard let idStr = colText(stmt, 0), let id = UUID(uuidString: idStr),
                  let shortID = colText(stmt, 1),
                  let colStr = colText(stmt, 2), let colID = UUID(uuidString: colStr) else { return }
            let fav = sqlite3_column_int64(stmt, 3) != 0
            let created = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 4))
            let updated = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 5))
            let allowHydration = isCollectionHydrationAllowed(colID)
            var coverBanner: MediaReference? = nil
            var docCardStyle = allowHydration ? colText(stmt, 8).flatMap(GalleryCardStyle.init(rawValue:)) : nil
            var docCardPreviewMode = allowHydration ? colText(stmt, 9).flatMap(CollectionCardPreviewMode.init(rawValue:)) : nil
            var docCardPreviewFieldID = allowHydration ? colText(stmt, 10).flatMap(UUID.init(uuidString:)) : nil
            var docCoverDisplaySize = allowHydration ? colText(stmt, 11).flatMap(NoteCoverDisplaySize.init(rawValue:)) : nil
            var docPageBodyMarkdown = allowHydration ? DocumentRecord.cleanPageBody(colText(stmt, 12)) : nil
            if allowHydration,
               let coverTag = colText(stmt, 6),
               let coverBlob = colBlob(stmt, 7) {
                if coverTag == "vault_meta_enc" {
                    if let cipher = vaultCipher,
                       let decrypted = try? cipher.decryptRecordValue(
                           coverBlob,
                           collectionID: colID,
                           docID: id,
                           fieldID: DocumentRecord.presentationEncryptionContextID
                       ),
                       let meta = try? decoder.decode(LockedDocumentPresentationEnvelope.self, from: decrypted) {
                        coverBanner = meta.coverBanner
                        docCoverDisplaySize = meta.coverDisplaySize ?? docCoverDisplaySize
                        docCardStyle = meta.cardStyle ?? docCardStyle
                        docCardPreviewMode = meta.cardPreviewMode ?? docCardPreviewMode
                        docCardPreviewFieldID = meta.cardPreviewFieldID ?? docCardPreviewFieldID
                        docPageBodyMarkdown = DocumentRecord.cleanPageBody(meta.pageBodyMarkdown) ?? docPageBodyMarkdown
                    }
                } else if coverTag == "vault_enc" {
                    if let cipher = vaultCipher,
                       let decrypted = try? cipher.decryptRecordValue(
                           coverBlob,
                           collectionID: colID,
                           docID: id,
                           fieldID: DocumentRecord.coverBannerEncryptionContextID
                       ) {
                        coverBanner = try? decoder.decode(MediaReference.self, from: decrypted)
                    }
                } else if coverTag == "media_json" {
                    coverBanner = try? decoder.decode(MediaReference.self, from: coverBlob)
                }
            }
            let rec = DocumentRecord(
                id: id,
                shortID: shortID,
                collectionID: colID,
                isFavorite: fav,
                createdAt: created,
                updatedAt: updated,
                coverBanner: coverBanner,
                coverDisplaySize: docCoverDisplaySize,
                cardStyle: docCardStyle,
                cardPreviewMode: docCardPreviewMode,
                cardPreviewFieldID: docCardPreviewFieldID,
                pageBodyMarkdown: docPageBodyMarkdown,
                values: [:]
            )
            docOrder.append(id)
            docMap[id] = rec
        }

        // Hydrate normalized cross-document links & build O(1) inverse relationship index (excluding currently locked collections!)
        var linksBySourceField: [UUID: [UUID: [UUID]]] = [:]
        var inverseRanked: [FormulaEvaluationContext.InverseLinkKey: [(pos: Int, uuidUpper: String, id: UUID)]] = [:]

        func recordHydratedLink(sourceID: UUID, fieldID: UUID, targetID: UUID, position: Int, populateForwardField: Bool) {
            guard docMap[targetID] != nil,
                  let sourceColID = docMap[sourceID]?.collectionID,
                  isCollectionHydrationAllowed(sourceColID) else {
                return
            }
            if populateForwardField {
                var current = linksBySourceField[sourceID, default: [:]][fieldID, default: []]
                if !current.contains(targetID) {
                    current.append(targetID)
                    linksBySourceField[sourceID, default: [:]][fieldID] = current
                }
            }
            if let targetColID = docMap[targetID]?.collectionID, isCollectionHydrationAllowed(targetColID) {
                let invKey = FormulaEvaluationContext.InverseLinkKey(targetDocID: targetID, sourceFieldID: fieldID)
                inverseRanked[invKey, default: []].append((position, sourceID.uuidString, sourceID))
            }
        }

        try queryPrepared(
            "SELECT doc_id, field_id, value_tag, text_val, num_val, int_val, blob_val FROM document_values;"
        ) { stmt in
            guard let docStr = colText(stmt, 0), let docID = UUID(uuidString: docStr),
                  let colID = docMap[docID]?.collectionID,
                  isCollectionHydrationAllowed(colID),
                  let fieldStr = colText(stmt, 1), let fieldID = UUID(uuidString: fieldStr),
                  let tag = colText(stmt, 2) else { return }
            if tag == "vault_enc" {
                guard let blob = colBlob(stmt, 6),
                      let cipher = vaultCipher,
                      let decryptedJSON = try? cipher.decryptRecordValue(
                          blob,
                          collectionID: colID,
                          docID: docID,
                          fieldID: fieldID
                      ),
                      let fv = try? decoder.decode(FieldValue.self, from: decryptedJSON) else {
                    return
                }
                switch fv {
                case .documentRef(let targetID):
                    recordHydratedLink(sourceID: docID, fieldID: fieldID, targetID: targetID, position: 0, populateForwardField: true)
                case .documentRefs(let targetIDs):
                    var pos = 0
                    var seen = Set<UUID>()
                    for targetID in targetIDs where docMap[targetID] != nil && seen.insert(targetID).inserted {
                        recordHydratedLink(sourceID: docID, fieldID: fieldID, targetID: targetID, position: pos, populateForwardField: true)
                        pos += 1
                    }
                case .group(let items):
                    docMap[docID]?.values[fieldID] = .group(items)
                    var pos = 0
                    var seen = Set<UUID>()
                    for item in items {
                        if case .documentRef(let targetID) = item,
                           docMap[targetID] != nil,
                           seen.insert(targetID).inserted {
                            recordHydratedLink(sourceID: docID, fieldID: fieldID, targetID: targetID, position: pos, populateForwardField: false)
                            pos += 1
                        }
                    }
                default:
                    docMap[docID]?.values[fieldID] = fv
                }
            } else {
                let fv = decodeValueRow(tag: tag, stmt: stmt, decoder: decoder)
                docMap[docID]?.values[fieldID] = fv
            }
        }

        try queryPrepared(
            "SELECT source_doc_id, field_id, target_doc_id, position FROM document_links ORDER BY position ASC, source_doc_id ASC;"
        ) { stmt in
            guard let sStr = colText(stmt, 0), let sourceID = UUID(uuidString: sStr),
                  let fStr = colText(stmt, 1), let fieldID = UUID(uuidString: fStr),
                  let tStr = colText(stmt, 2), let targetID = UUID(uuidString: tStr),
                  let sourceColID = docMap[sourceID]?.collectionID,
                  isCollectionHydrationAllowed(sourceColID) else { return }
            let pos = Int(sqlite3_column_int64(stmt, 3))
            let isGroupField: Bool = {
                if case .group = docMap[sourceID]?.values[fieldID] { return true }
                return false
            }()
            recordHydratedLink(
                sourceID: sourceID,
                fieldID: fieldID,
                targetID: targetID,
                position: pos,
                populateForwardField: !isGroupField
            )
        }

        var inverseIndex: [FormulaEvaluationContext.InverseLinkKey: [UUID]] = [:]
        for (invKey, entries) in inverseRanked {
            let sorted = entries.sorted {
                if $0.pos != $1.pos { return $0.pos < $1.pos }
                return $0.uuidUpper < $1.uuidUpper
            }
            var seenSources = Set<UUID>()
            var orderedSources: [UUID] = []
            orderedSources.reserveCapacity(sorted.count)
            for item in sorted where seenSources.insert(item.id).inserted {
                orderedSources.append(item.id)
            }
            if !orderedSources.isEmpty {
                inverseIndex[invKey] = orderedSources
            }
        }

        let fieldsByID = try Dictionary(uniqueKeysWithValues: fetchAllFieldsLocked().map { ($0.id, $0) })
        // Seamlessly upgrade legacy `.decimal` SQLite rows on `.currency` fields to exact base-10 `FieldValue.currency(Decimal)`
        for docID in docOrder {
            guard var doc = docMap[docID] else { continue }
            var didUpgrade = false
            for (fid, val) in doc.values {
                guard let f = fieldsByID[fid] else { continue }
                if f.kind == .currency, case .decimal(let d) = val, let dec = FieldValue.exactDecimal(from: d) {
                    doc.values[fid] = .currency(dec)
                    didUpgrade = true
                } else if f.kind == .group, f.configuration.groupItemKind == .currency, case .group(let items) = val {
                    var upgradedItems = items
                    var itemChanged = false
                    for (idx, item) in items.enumerated() {
                        if case .decimal(let d) = item, let dec = FieldValue.exactDecimal(from: d) {
                            upgradedItems[idx] = .currency(dec)
                            itemChanged = true
                        }
                    }
                    if itemChanged {
                        doc.values[fid] = .group(upgradedItems)
                        didUpgrade = true
                    }
                }
            }
            if didUpgrade {
                docMap[docID] = doc
            }
        }
        for (sourceID, fieldDict) in linksBySourceField {
            guard let sourceColID = docMap[sourceID]?.collectionID,
                  isCollectionHydrationAllowed(sourceColID) else { continue }
            for (fieldID, targets) in fieldDict {
                guard let field = fieldsByID[fieldID] else { continue }
                if field.kind == .documentReference, let first = targets.first {
                    docMap[sourceID]?.values[fieldID] = .documentRef(first)
                } else if field.kind == .documents, !targets.isEmpty {
                    docMap[sourceID]?.values[fieldID] = .documentRefs(targets)
                }
            }
        }

        let orderedDocs = docOrder.compactMap { docMap[$0] }
        return (orderedDocs, inverseIndex)
    }

    @discardableResult
    public func upsertDocument(
        _ document: DocumentRecord,
        collectionFields: [FieldDefinition],
        collectionIsLocked: Bool
    ) throws -> String {
        try withSerialQueue {
            var resolvedShortID = document.shortID
            try inTransaction {
                resolvedShortID = try upsertDocumentLocked(
                    document,
                    collectionFields: collectionFields,
                    collectionIsLocked: collectionIsLocked
                )
            }
            return resolvedShortID
        }
    }

    private func documentExistsLocked(_ targetID: UUID) throws -> Bool {
        var exists = false
        try queryPrepared(
            "SELECT 1 FROM documents WHERE id = ? LIMIT 1;",
            bindings: [.text(targetID.uuidString)]
        ) { _ in
            exists = true
        }
        return exists
    }

    private func shortIDOwnedByOtherDocumentLocked(_ shortID: String, excludingDocID: UUID) throws -> Bool {
        var colliding = false
        try queryPrepared(
            "SELECT 1 FROM documents WHERE short_id = ? AND id != ? LIMIT 1;",
            bindings: [.text(shortID), .text(excludingDocID.uuidString)]
        ) { _ in
            colliding = true
        }
        return colliding
    }

    @discardableResult
    private func upsertDocumentLocked(
        _ document: DocumentRecord,
        collectionFields: [FieldDefinition],
        collectionIsLocked: Bool,
        deferredLinkFieldIDs: Set<UUID> = []
    ) throws -> String {
        // Hard safety guard: never allow overwriting encrypted `vault_enc` rows when the vault key is locked,
        // or writing a locked document when `vaultCipher.isVaultKeyAvailable == false`.
        var existingHasVaultCiphertext = false
        try queryPrepared(
            """
            SELECT 1 FROM document_values WHERE doc_id = ? AND value_tag = 'vault_enc'
            UNION ALL
            SELECT 1 FROM documents WHERE id = ? AND cover_media_tag IN ('vault_enc', 'vault_meta_enc')
            LIMIT 1;
            """,
            bindings: [.text(document.id.uuidString), .text(document.id.uuidString)]
        ) { _ in
            existingHasVaultCiphertext = true
        }
        // SEC-05: Fail closed unconditionally whenever touching a locked collection or existing vault ciphertext
        // if vaultCipher is nil OR its vault key is currently locked/unavailable!
        if collectionIsLocked || existingHasVaultCiphertext {
            guard let cipher = vaultCipher, cipher.isVaultKeyAvailable else {
                throw CurioSecurityError.vaultLocked
            }
        }

        let encoder = jsonEncoder
        var coverTagText: String? = nil
        var coverBlobData: Data? = nil
        if collectionIsLocked {
            let hasAnyPresentationMeta =
                document.coverBanner != nil ||
                document.coverDisplaySize != nil ||
                document.cardStyle != nil ||
                document.cardPreviewMode != nil ||
                document.cardPreviewFieldID != nil ||
                document.normalizedPageBodyMarkdown != nil
            if hasAnyPresentationMeta {
                guard let cipher = vaultCipher, cipher.isVaultKeyAvailable else {
                    throw CurioSecurityError.vaultLocked
                }
                let metaEnv = LockedDocumentPresentationEnvelope(
                    coverBanner: document.coverBanner,
                    coverDisplaySize: document.coverDisplaySize,
                    cardStyle: document.cardStyle,
                    cardPreviewMode: document.cardPreviewMode,
                    cardPreviewFieldID: document.cardPreviewFieldID,
                    pageBodyMarkdown: document.normalizedPageBodyMarkdown
                )
                let plainMetaJSON = try encoder.encode(metaEnv)
                let sealedMeta = try cipher.encryptRecordValue(
                    plainMetaJSON,
                    collectionID: document.collectionID,
                    docID: document.id,
                    fieldID: DocumentRecord.presentationEncryptionContextID
                )
                coverTagText = "vault_meta_enc"
                coverBlobData = sealedMeta
            }
        } else if let coverBanner = document.coverBanner {
            let plainCoverJSON = try encoder.encode(coverBanner)
            coverTagText = "media_json"
            coverBlobData = plainCoverJSON
        }
        var effectiveShortID = document.shortID.trimmingCharacters(in: .whitespacesAndNewlines)
        if effectiveShortID.isEmpty {
            effectiveShortID = DocumentRecord.generateRandomShortID()
        }
        for attempt in 0..<32 {
            let needsFreshShortID: Bool
            if attempt > 0 {
                needsFreshShortID = true
            } else {
                needsFreshShortID = try shortIDOwnedByOtherDocumentLocked(effectiveShortID, excludingDocID: document.id)
            }
            if needsFreshShortID {
                var candidate = DocumentRecord.generateRandomShortID()
                var probe = 0
                while probe < 64 {
                    let taken = try shortIDOwnedByOtherDocumentLocked(candidate, excludingDocID: document.id)
                    if !taken { break }
                    candidate = DocumentRecord.generateRandomShortID()
                    probe += 1
                }
                effectiveShortID = candidate
            }
            do {
                try runPrepared(
                    """
                    INSERT INTO documents (
                        id, short_id, collection_id, is_favorite, created_at, updated_at,
                        cover_media_tag, cover_media_blob, card_style, card_preview_mode, card_preview_field_id,
                        cover_display_size, page_body_markdown
                    )
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET
                        short_id = excluded.short_id,
                        collection_id = excluded.collection_id,
                        is_favorite = excluded.is_favorite,
                        updated_at = excluded.updated_at,
                        cover_media_tag = excluded.cover_media_tag,
                        cover_media_blob = excluded.cover_media_blob,
                        card_style = excluded.card_style,
                        card_preview_mode = excluded.card_preview_mode,
                        card_preview_field_id = excluded.card_preview_field_id,
                        cover_display_size = excluded.cover_display_size,
                        page_body_markdown = excluded.page_body_markdown;
                    """,
                    bindings: [
                        .text(document.id.uuidString),
                        .text(effectiveShortID),
                        .text(document.collectionID.uuidString),
                        .int(document.isFavorite ? 1 : 0),
                        .double(document.createdAt.timeIntervalSince1970),
                        .double(document.updatedAt.timeIntervalSince1970),
                        coverTagText.map { .text($0) } ?? .null,
                        coverBlobData.map { .blob($0) } ?? .null,
                        collectionIsLocked ? .null : (document.cardStyle.map { .text($0.rawValue) } ?? .null),
                        collectionIsLocked ? .null : (document.cardPreviewMode.map { .text($0.rawValue) } ?? .null),
                        collectionIsLocked ? .null : (document.cardPreviewFieldID.map { .text($0.uuidString) } ?? .null),
                        collectionIsLocked ? .null : (document.coverDisplaySize.map { .text($0.rawValue) } ?? .null),
                        collectionIsLocked ? .null : (document.normalizedPageBodyMarkdown.map { .text($0) } ?? .null)
                    ]
                )
                break
            } catch {
                guard error.localizedDescription.contains("documents.short_id"), attempt < 31 else {
                    throw error
                }
            }
        }

        // Track previously populated field IDs so clearing a field locally always records a monotonic field_hlc stamp
        var previouslyPopulatedFieldIDs = Set<UUID>()
        if !isSuppressingChangeLog {
            try queryPrepared(
                "SELECT field_id FROM document_values WHERE doc_id = ? UNION SELECT field_id FROM document_links WHERE source_doc_id = ?;",
                bindings: [.text(document.id.uuidString), .text(document.id.uuidString)]
            ) { stmt in
                if let fidStr = colText(stmt, 0), let fid = UUID(uuidString: fidStr) {
                    previouslyPopulatedFieldIDs.insert(fid)
                }
            }
        }

        try runPrepared("DELETE FROM document_values WHERE doc_id = ?;", bindings: [.text(document.id.uuidString)])
        try runPrepared("DELETE FROM document_links WHERE source_doc_id = ?;", bindings: [.text(document.id.uuidString)])
        try clearDeletedEntityTombstoneLocked(entityType: "document", entityID: document.id)

        let validFieldIDs = Set(collectionFields.map(\.id))
        var searchableChunks: [String] = []
        var stillPopulatedFieldIDs = Set<UUID>()

        for (fieldID, val) in document.values where validFieldIDs.contains(fieldID) {
            guard !val.isEmpty else { continue }
            stillPopulatedFieldIDs.insert(fieldID)
            switch val {
            case .documentRef(let targetID):
                if collectionIsLocked, let cipher = vaultCipher {
                    let targetValid = (targetID == document.id) ? true : (try documentExistsLocked(targetID))
                    if targetValid {
                        let plainJSON = try encoder.encode(FieldValue.documentRef(targetID))
                        let sealedBlob = try cipher.encryptRecordValue(
                            plainJSON,
                            collectionID: document.collectionID,
                            docID: document.id,
                            fieldID: fieldID
                        )
                        try runPrepared(
                            """
                            INSERT INTO document_values (doc_id, field_id, value_tag, text_val, num_val, int_val, blob_val)
                            VALUES (?, ?, 'vault_enc', NULL, NULL, NULL, ?);
                            """,
                            bindings: [
                                .text(document.id.uuidString),
                                .text(fieldID.uuidString),
                                .blob(sealedBlob)
                            ]
                        )
                    }
                } else {
                    _ = try insertLinkIfTargetExists(sourceID: document.id, fieldID: fieldID, targetID: targetID, position: 0)
                }

            case .documentRefs(let targetIDs):
                if collectionIsLocked, let cipher = vaultCipher {
                    var seen = Set<UUID>()
                    var validTargets: [UUID] = []
                    for targetID in targetIDs where seen.insert(targetID).inserted {
                        let targetValid = (targetID == document.id) ? true : (try documentExistsLocked(targetID))
                        if targetValid {
                            validTargets.append(targetID)
                        }
                    }
                    if !validTargets.isEmpty {
                        let plainJSON = try encoder.encode(FieldValue.documentRefs(validTargets))
                        let sealedBlob = try cipher.encryptRecordValue(
                            plainJSON,
                            collectionID: document.collectionID,
                            docID: document.id,
                            fieldID: fieldID
                        )
                        try runPrepared(
                            """
                            INSERT INTO document_values (doc_id, field_id, value_tag, text_val, num_val, int_val, blob_val)
                            VALUES (?, ?, 'vault_enc', NULL, NULL, NULL, ?);
                            """,
                            bindings: [
                                .text(document.id.uuidString),
                                .text(fieldID.uuidString),
                                .blob(sealedBlob)
                            ]
                        )
                    }
                } else {
                    var pos = 0
                    for targetID in targetIDs {
                        if try insertLinkIfTargetExists(sourceID: document.id, fieldID: fieldID, targetID: targetID, position: pos) {
                            pos += 1
                        }
                    }
                }

            default:
                if !(collectionIsLocked && vaultCipher != nil), case .group(let groupItems) = val {
                    var pos = 0
                    for gItem in groupItems {
                        if case .documentRef(let targetID) = gItem {
                            if try insertLinkIfTargetExists(sourceID: document.id, fieldID: fieldID, targetID: targetID, position: pos) {
                                pos += 1
                            }
                        }
                    }
                }
                if collectionIsLocked, let cipher = vaultCipher {
                    let plainJSON = try encoder.encode(val)
                    let sealedBlob = try cipher.encryptRecordValue(
                        plainJSON,
                        collectionID: document.collectionID,
                        docID: document.id,
                        fieldID: fieldID
                    )
                    try runPrepared(
                        """
                        INSERT INTO document_values (doc_id, field_id, value_tag, text_val, num_val, int_val, blob_val)
                        VALUES (?, ?, 'vault_enc', NULL, NULL, NULL, ?);
                        """,
                        bindings: [
                            .text(document.id.uuidString),
                            .text(fieldID.uuidString),
                            .blob(sealedBlob)
                        ]
                    )
                } else {
                    let encoded = try encodeValueRow(val, encoder: encoder)
                    try runPrepared(
                        """
                        INSERT INTO document_values (doc_id, field_id, value_tag, text_val, num_val, int_val, blob_val)
                        VALUES (?, ?, ?, ?, ?, ?, ?);
                        """,
                        bindings: [
                            .text(document.id.uuidString),
                            .text(fieldID.uuidString),
                            .text(encoded.tag),
                            encoded.text.map { .text($0) } ?? .null,
                            encoded.num.map { .double($0) } ?? .null,
                            encoded.int.map { .int($0) } ?? .null,
                            encoded.blob.map { .blob($0) } ?? .null
                        ]
                    )
                    switch val {
                    case .secret:
                        break
                    case .group(let items):
                        for item in items {
                            if case .secret = item { continue }
                            if case .documentRef = item { continue }
                            let s = item.fullTextSearchableString
                            if !s.isEmpty { searchableChunks.append(s) }
                        }
                    default:
                        let s = val.fullTextSearchableString
                        if !s.isEmpty { searchableChunks.append(s) }
                    }
                }
            }
        }

        if !collectionIsLocked {
            if let pageBody = document.normalizedPageBodyMarkdown {
                searchableChunks.append(pageBody)
            }
            let title = document.primaryTitle(fields: collectionFields)
            let body = searchableChunks.joined(separator: " ")
            try upsertFTSDocumentLocked(
                docID: document.id.uuidString,
                collectionID: document.collectionID.uuidString,
                title: title,
                body: body
            )
        } else {
            try deleteFTSDocumentLocked(docID: document.id.uuidString)
        }

        let clearedFieldIDs = previouslyPopulatedFieldIDs
            .subtracting(stillPopulatedFieldIDs)
            .subtracting(deferredLinkFieldIDs)
        if !isSuppressingChangeLog && !clearedFieldIDs.isEmpty {
            let minMs = FieldValue.clampedInt64(max(Date().timeIntervalSince1970, document.updatedAt.timeIntervalSince1970) * 1000.0)
            let clearStamp = nextLocalFieldHLCStampLocked(minimumPhysicalMillis: minMs)
            for fid in clearedFieldIDs {
                try upsertMonotonicFieldHLCStampLocked(docID: document.id, fieldID: fid, stamp: clearStamp)
            }
        }

        try recordChangeLog(entityType: "document", entityID: document.id, op: "upsert")
        return effectiveShortID
    }

    /// Single-transaction bulk upsert for an entire `CurioWorkspaceArchive` (`<0.8s` for 2,500+ linked documents),
    /// resolving self-referential `collections.parent_id` foreign keys and cross-document links in lightweight two-pass steps.
    @discardableResult
    public func bulkUpsertArchive(_ archive: CurioWorkspaceArchive) throws -> [UUID: String] {
        try withSerialQueue {
            var resolvedShortIDs: [UUID: String] = [:]
            // SEC-05: Pre-flight fail-closed check before beginning transaction or mutating any collection/field/document row!
            var existingLockedColIDs = Set<UUID>()
            try queryPrepared("SELECT id FROM collections WHERE is_locked != 0;") { stmt in
                if let idStr = colText(stmt, 0), let id = UUID(uuidString: idStr) {
                    existingLockedColIDs.insert(id)
                }
            }
            let incomingLockedColIDs = Set(archive.collections.filter(\.isLocked).map(\.id))
            let allProtectedColIDs = existingLockedColIDs.union(incomingLockedColIDs)
            let touchesProtectedCollection =
                archive.collections.contains(where: { allProtectedColIDs.contains($0.id) }) ||
                archive.fields.contains(where: { allProtectedColIDs.contains($0.collectionID) }) ||
                archive.savedViews.contains(where: { allProtectedColIDs.contains($0.collectionID) }) ||
                archive.documents.contains(where: { allProtectedColIDs.contains($0.collectionID) })
            if touchesProtectedCollection {
                guard let cipher = vaultCipher, cipher.isVaultKeyAvailable else {
                    throw CurioSecurityError.vaultLocked
                }
            }

            try inTransaction {
                var existingColIDs = Set<UUID>()
                var parentByColID: [UUID: UUID] = [:]
                try queryPrepared("SELECT id, parent_id FROM collections;") { stmt in
                    guard let idStr = colText(stmt, 0), let id = UUID(uuidString: idStr) else { return }
                    existingColIDs.insert(id)
                    if let pStr = colText(stmt, 1), let pid = UUID(uuidString: pStr) {
                        parentByColID[id] = pid
                    }
                }

                let archiveColIDs = Set(archive.collections.map(\.id))
                let validParentIDs = existingColIDs.union(archiveColIDs)
                var deferredParents: [(id: UUID, parentID: UUID)] = []

                for var col in archive.collections {
                    if let pid = col.parentID, pid != col.id, validParentIDs.contains(pid) {
                        if !existingColIDs.contains(pid) {
                            deferredParents.append((col.id, pid))
                            col.parentID = nil
                        } else {
                            parentByColID[col.id] = pid
                        }
                    } else {
                        col.parentID = nil
                        parentByColID.removeValue(forKey: col.id)
                    }
                    try upsertCollectionLocked(col)
                    existingColIDs.insert(col.id)
                }

                for link in deferredParents where existingColIDs.contains(link.parentID) {
                    var createsCycle = false
                    var cursor: UUID? = link.parentID
                    var visited: Set<UUID> = [link.id]
                    while let current = cursor {
                        if !visited.insert(current).inserted {
                            createsCycle = true
                            break
                        }
                        cursor = parentByColID[current]
                    }
                    guard !createsCycle else { continue }
                    try runPrepared(
                        "UPDATE collections SET parent_id = ? WHERE id = ?;",
                        bindings: [.text(link.parentID.uuidString), .text(link.id.uuidString)]
                    )
                    parentByColID[link.id] = link.parentID
                }

                for list in archive.picklists {
                    try upsertPicklistLocked(list)
                }
                for field in archive.fields where existingColIDs.contains(field.collectionID) {
                    try upsertFieldLocked(field)
                }
                for view in archive.savedViews where existingColIDs.contains(view.collectionID) {
                    try upsertSavedViewLocked(view)
                }

                var lockedColIDs: Set<UUID> = []
                try queryPrepared("SELECT id, is_locked FROM collections;") { stmt in
                    guard let idStr = colText(stmt, 0), let id = UUID(uuidString: idStr) else { return }
                    if sqlite3_column_int64(stmt, 1) != 0 {
                        lockedColIDs.insert(id)
                    }
                }
                let allFields = try fetchAllFieldsLocked()
                let fieldsByCol = Dictionary(grouping: allFields, by: \.collectionID)
                let validDocuments = archive.documents.filter { existingColIDs.contains($0.collectionID) }

                resolvedShortIDs = try bulkUpsertDocumentsLocked(
                    validDocuments,
                    fieldsByCollection: fieldsByCol,
                    lockedCollectionIDs: lockedColIDs
                )
            }
            return resolvedShortIDs
        }
    }

    /// Single-transaction bulk document upsert supporting arbitrary cross-document link cycles and returning resolved Short IDs.
    @discardableResult
    public func bulkUpsertDocuments(
        _ documents: [DocumentRecord],
        fieldsByCollection: [UUID: [FieldDefinition]],
        lockedCollectionIDs: Set<UUID>
    ) throws -> [UUID: String] {
        guard !documents.isEmpty else { return [:] }
        return try withSerialQueue {
            var resolved: [UUID: String] = [:]
            try inTransaction {
                resolved = try bulkUpsertDocumentsLocked(
                    documents,
                    fieldsByCollection: fieldsByCollection,
                    lockedCollectionIDs: lockedCollectionIDs
                )
            }
            return resolved
        }
    }

    /// Atomically commits newly created schema fields and upserted documents in a single SQLite transaction.
    @discardableResult
    public func bulkUpsertFieldsAndDocuments(
        fields: [FieldDefinition],
        documents: [DocumentRecord],
        fieldsByCollection: [UUID: [FieldDefinition]],
        lockedCollectionIDs: Set<UUID>
    ) throws -> [UUID: String] {
        try withSerialQueue {
            var resolved: [UUID: String] = [:]
            try inTransaction {
                for field in fields {
                    try upsertFieldLocked(field)
                }
                resolved = try bulkUpsertDocumentsLocked(
                    documents,
                    fieldsByCollection: fieldsByCollection,
                    lockedCollectionIDs: lockedCollectionIDs
                )
            }
            return resolved
        }
    }

    @discardableResult
    private func bulkUpsertDocumentsLocked(
        _ documents: [DocumentRecord],
        fieldsByCollection: [UUID: [FieldDefinition]],
        lockedCollectionIDs: Set<UUID>
    ) throws -> [UUID: String] {
        guard !documents.isEmpty else { return [:] }
        var docsWithDeferredLinks: [(doc: DocumentRecord, validFieldIDs: Set<UUID>, isLocked: Bool)] = []
        var resolvedShortIDs: [UUID: String] = [:]
        resolvedShortIDs.reserveCapacity(documents.count)

        for doc in documents {
            let fields = fieldsByCollection[doc.collectionID] ?? []
            let validIDs = Set(fields.map(\.id))
            let isLocked = lockedCollectionIDs.contains(doc.collectionID)
            var hasLinks = false
            var deferredLinkFields = Set<UUID>()
            var scalarDoc = doc
            var scalarVals: [UUID: FieldValue] = [:]
            scalarVals.reserveCapacity(doc.values.count)

            for (fid, v) in doc.values where validIDs.contains(fid) {
                switch v {
                case .documentRef, .documentRefs:
                    if !v.isEmpty {
                        hasLinks = true
                        deferredLinkFields.insert(fid)
                    }
                case .group(let items):
                    if items.contains(where: { if case .documentRef = $0 { return true }; return false }) {
                        hasLinks = true
                        deferredLinkFields.insert(fid)
                    }
                    scalarVals[fid] = v
                default:
                    scalarVals[fid] = v
                }
            }
            scalarDoc.values = scalarVals
            let effectiveShort = try upsertDocumentLocked(
                scalarDoc,
                collectionFields: fields,
                collectionIsLocked: isLocked,
                deferredLinkFieldIDs: deferredLinkFields
            )
            resolvedShortIDs[doc.id] = effectiveShort
            if hasLinks {
                docsWithDeferredLinks.append((doc, validIDs, isLocked))
            }
        }

        for entry in docsWithDeferredLinks {
            try insertDocumentLinksOnlyLocked(
                entry.doc,
                validFieldIDs: entry.validFieldIDs,
                collectionIsLocked: entry.isLocked
            )
        }
        return resolvedShortIDs
    }

    private func insertDocumentLinksOnlyLocked(
        _ document: DocumentRecord,
        validFieldIDs: Set<UUID>,
        collectionIsLocked: Bool
    ) throws {
        try runPrepared("DELETE FROM document_links WHERE source_doc_id = ?;", bindings: [.text(document.id.uuidString)])
        if collectionIsLocked, let cipher = vaultCipher {
            let encoder = jsonEncoder
            for (fieldID, val) in document.values where validFieldIDs.contains(fieldID) && !val.isEmpty {
                switch val {
                case .documentRef(let targetID):
                    let targetValid = (targetID == document.id) ? true : (try documentExistsLocked(targetID))
                    guard targetValid else { continue }
                    let plainJSON = try encoder.encode(FieldValue.documentRef(targetID))
                    let sealedBlob = try cipher.encryptRecordValue(
                        plainJSON,
                        collectionID: document.collectionID,
                        docID: document.id,
                        fieldID: fieldID
                    )
                    try runPrepared(
                        """
                        INSERT INTO document_values (doc_id, field_id, value_tag, text_val, num_val, int_val, blob_val)
                        VALUES (?, ?, 'vault_enc', NULL, NULL, NULL, ?)
                        ON CONFLICT(doc_id, field_id) DO UPDATE SET
                            value_tag = 'vault_enc',
                            text_val = NULL,
                            num_val = NULL,
                            int_val = NULL,
                            blob_val = excluded.blob_val;
                        """,
                        bindings: [
                            .text(document.id.uuidString),
                            .text(fieldID.uuidString),
                            .blob(sealedBlob)
                        ]
                    )

                case .documentRefs(let targetIDs):
                    var seen = Set<UUID>()
                    var validTargets: [UUID] = []
                    for targetID in targetIDs where seen.insert(targetID).inserted {
                        let targetValid = (targetID == document.id) ? true : (try documentExistsLocked(targetID))
                        if targetValid {
                            validTargets.append(targetID)
                        }
                    }
                    guard !validTargets.isEmpty else { continue }
                    let plainJSON = try encoder.encode(FieldValue.documentRefs(validTargets))
                    let sealedBlob = try cipher.encryptRecordValue(
                        plainJSON,
                        collectionID: document.collectionID,
                        docID: document.id,
                        fieldID: fieldID
                    )
                    try runPrepared(
                        """
                        INSERT INTO document_values (doc_id, field_id, value_tag, text_val, num_val, int_val, blob_val)
                        VALUES (?, ?, 'vault_enc', NULL, NULL, NULL, ?)
                        ON CONFLICT(doc_id, field_id) DO UPDATE SET
                            value_tag = 'vault_enc',
                            text_val = NULL,
                            num_val = NULL,
                            int_val = NULL,
                            blob_val = excluded.blob_val;
                        """,
                        bindings: [
                            .text(document.id.uuidString),
                            .text(fieldID.uuidString),
                            .blob(sealedBlob)
                        ]
                    )

                default:
                    break
                }
            }
            return
        }

        for (fieldID, val) in document.values where validFieldIDs.contains(fieldID) && !val.isEmpty {
            switch val {
            case .documentRef(let targetID):
                _ = try insertLinkIfTargetExists(sourceID: document.id, fieldID: fieldID, targetID: targetID, position: 0)
            case .documentRefs(let targetIDs):
                var pos = 0
                for targetID in targetIDs {
                    if try insertLinkIfTargetExists(sourceID: document.id, fieldID: fieldID, targetID: targetID, position: pos) {
                        pos += 1
                    }
                }
            case .group(let items):
                var pos = 0
                for item in items {
                    if case .documentRef(let targetID) = item {
                        if try insertLinkIfTargetExists(sourceID: document.id, fieldID: fieldID, targetID: targetID, position: pos) {
                            pos += 1
                        }
                    }
                }
            default:
                break
            }
        }
    }

    public func deleteDocuments(ids: [UUID]) throws {
        guard !ids.isEmpty else { return }
        try withSerialQueue {
            try inTransaction {
                for id in ids {
                    try deleteFTSDocumentLocked(docID: id.uuidString)
                    try runPrepared("DELETE FROM documents WHERE id = ?;", bindings: [.text(id.uuidString)])
                    try recordDeletedEntityTombstoneLocked(entityType: "document", entityID: id)
                    try recordChangeLog(entityType: "document", entityID: id, op: "delete")
                }
            }
        }
    }

    /// Instant SQLite FTS5 prefix search returning matching `DocumentRecord.id`s ranked by BM25 relevance.
    public func searchDocumentIDsFTS(query: String, collectionID: UUID? = nil) throws -> [UUID] {
        let boundedQuery = String(query.prefix(512))
        var seenLower = Set<String>()
        var sanitizedTokens: [String] = []
        sanitizedTokens.reserveCapacity(16)
        for rawToken in boundedQuery.components(separatedBy: CharacterSet.alphanumerics.inverted) {
            let clean = String(rawToken.trimmingCharacters(in: .whitespacesAndNewlines).prefix(64))
            guard !clean.isEmpty else { continue }
            let lower = clean.lowercased()
            if seenLower.insert(lower).inserted {
                sanitizedTokens.append(clean)
                if sanitizedTokens.count >= 16 {
                    break
                }
            }
        }
        guard !sanitizedTokens.isEmpty else { return [] }

        let ftsQuery = sanitizedTokens.map { "\"\($0)\"*" }.joined(separator: " AND ")

        return try withSerialQueue {
            var matched: [UUID] = []
            if let collectionID {
                try queryPrepared(
                    """
                    SELECT doc_id FROM documents_fts
                    WHERE documents_fts MATCH ? AND collection_id = ?
                    ORDER BY bm25(documents_fts) ASC
                    LIMIT 250;
                    """,
                    bindings: [.text(ftsQuery), .text(collectionID.uuidString)]
                ) { stmt in
                    if let s = colText(stmt, 0), let id = UUID(uuidString: s) {
                        matched.append(id)
                    }
                }
            } else {
                try queryPrepared(
                    """
                    SELECT doc_id FROM documents_fts
                    WHERE documents_fts MATCH ?
                    ORDER BY bm25(documents_fts) ASC
                    LIMIT 250;
                    """,
                    bindings: [.text(ftsQuery)]
                ) { stmt in
                    if let s = colText(stmt, 0), let id = UUID(uuidString: s) {
                        matched.append(id)
                    }
                }
            }
            return matched
        }
    }

    @discardableResult
    private func insertLinkIfTargetExists(sourceID: UUID, fieldID: UUID, targetID: UUID, position: Int) throws -> Bool {
        var exists = false
        try queryPrepared(
            "SELECT 1 FROM documents WHERE id = ? LIMIT 1;",
            bindings: [.text(targetID.uuidString)]
        ) { _ in exists = true }
        guard exists else { return false }

        var alreadyLinked = false
        try queryPrepared(
            "SELECT 1 FROM document_links WHERE source_doc_id = ? AND field_id = ? AND target_doc_id = ? LIMIT 1;",
            bindings: [.text(sourceID.uuidString), .text(fieldID.uuidString), .text(targetID.uuidString)]
        ) { _ in alreadyLinked = true }
        guard !alreadyLinked else { return false }

        try runPrepared(
            """
            INSERT INTO document_links (source_doc_id, field_id, target_doc_id, position)
            VALUES (?, ?, ?, ?);
            """,
            bindings: [
                .text(sourceID.uuidString),
                .text(fieldID.uuidString),
                .text(targetID.uuidString),
                .int(Int64(position))
            ]
        )
        return true
    }

    internal func fetchAllFieldsLocked() throws -> [FieldDefinition] {
        let decoder = jsonDecoder
        var fields: [FieldDefinition] = []
        try queryPrepared("SELECT id, collection_id, name, kind, config_json FROM fields;") { stmt in
            guard let idStr = colText(stmt, 0), let id = UUID(uuidString: idStr),
                  let cStr = colText(stmt, 1), let colID = UUID(uuidString: cStr),
                  let name = colText(stmt, 2),
                  let kStr = colText(stmt, 3), let kind = FieldKind(rawValue: kStr) else { return }
            let cfg = colBlob(stmt, 4).flatMap { try? decoder.decode(FieldConfiguration.self, from: $0) } ?? FieldConfiguration()
            fields.append(FieldDefinition(id: id, collectionID: colID, name: name, kind: kind, configuration: cfg))
        }
        return fields
    }
}
