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

/// Normalized SQLite3 + FTS5 + Cross-Document Graph persistence engine (`CKSyncEngine` & Signal-Sync ready).
public final class CurioDatabase: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.curiodb.sqlite.serial", qos: .userInitiated)
    private var db: OpaquePointer?
    private var suppressChangeLog: Bool = false
    public let databaseURL: URL
    public let vaultCipher: VaultRecordCipherProtocol?

    public init(databaseURL: URL, vaultCipher: VaultRecordCipherProtocol? = nil) throws {
        self.databaseURL = databaseURL
        self.vaultCipher = vaultCipher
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

    // MARK: - Schema & Migrations

    private func configureAndMigrate() throws {
        try queue.sync {
            try execRaw("PRAGMA journal_mode = WAL;")
            try execRaw("PRAGMA synchronous = NORMAL;")
            try execRaw("PRAGMA foreign_keys = ON;")
            try execRaw("PRAGMA secure_delete = ON;")

            try execRaw("""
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
        }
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
        ((try? queue.sync { try querySingleInt("PRAGMA secure_delete;") }) ?? 0) != 0
    }

    /// Checkpoints & truncates the WAL journal and runs `VACUUM` so unallocated free pages are wiped from disk.
    public func compactAndWipeFreeSpace() throws {
        try queue.sync {
            try execRaw("PRAGMA wal_checkpoint(TRUNCATE);")
            try execRaw("VACUUM;")
            try execRaw("PRAGMA wal_checkpoint(TRUNCATE);")
        }
    }

    // MARK: - Collections CRUD

    public func fetchAllCollections() throws -> [CollectionSchema] {
        try queue.sync {
            let decoder = JSONDecoder()
            var items: [CollectionSchema] = []
            try queryPrepared(
                """
                SELECT id, parent_id, name, subtitle, icon_name, accent_hex, is_locked,
                       default_layout, catalog_category, custom_catalog_json, sort_order, created_at, updated_at,
                       show_summary_ribbon, show_item_count_summary,
                       summary_entries_json, summary_pinned_bottom, grouping_mode, autofill_enabled, local_only,
                       shortcuts_policy, shortcuts_alias_code, container_kind, shows_icon,
                       item_singular_name, item_plural_name
                FROM collections
                ORDER BY sort_order ASC, created_at ASC;
                """
            ) { stmt in
                guard let idStr = colText(stmt, 0), let id = UUID(uuidString: idStr) else { return }
                let parentID = colText(stmt, 1).flatMap(UUID.init(uuidString:))
                let name = colText(stmt, 2) ?? "Untitled"
                let subtitle = colText(stmt, 3) ?? ""
                let iconName = colText(stmt, 4) ?? "folder"
                let accentHex = colText(stmt, 5) ?? "#007AFF"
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
                        itemPluralName: itemPluralName
                    )
                )
            }
            return items
        }
    }

    public func upsertCollection(_ collection: CollectionSchema) throws {
        try queue.sync {
            let encoder = JSONEncoder()
            let customBlob = try collection.customCatalogConfig.map { try encoder.encode($0) }
            let summaryBlob = try encoder.encode(collection.summaryEntries)
            let resolvedAlias = collection.shortcutsAliasCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? CollectionSchema.defaultShortcutsAliasCode(for: collection.id)
                : collection.shortcutsAliasCode.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanedSingular = collection.itemSingularName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let cleanedPlural = collection.itemPluralName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            try inTransaction {
                try runPrepared(
                    """
                    INSERT INTO collections (
                        id, parent_id, name, subtitle, icon_name, accent_hex, is_locked,
                        default_layout, catalog_category, custom_catalog_json, sort_order, created_at, updated_at,
                        show_summary_ribbon, show_item_count_summary,
                        summary_entries_json, summary_pinned_bottom, grouping_mode, autofill_enabled, local_only,
                        shortcuts_policy, shortcuts_alias_code, container_kind, shows_icon,
                        item_singular_name, item_plural_name
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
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
                        item_plural_name = excluded.item_plural_name;
                    """,
                    bindings: [
                        .text(collection.id.uuidString),
                        collection.parentID.map { .text($0.uuidString) } ?? .null,
                        .text(collection.name),
                        .text(collection.subtitle),
                        .text(collection.iconName),
                        .text(collection.accentHex),
                        .int(collection.isLocked ? 1 : 0),
                        .text(collection.defaultLayout.rawValue),
                        .text(collection.catalogCategory.rawValue),
                        customBlob.map { .blob($0) } ?? .null,
                        .int(Int64(collection.sortOrder)),
                        .double(collection.createdAt.timeIntervalSince1970),
                        .double(collection.updatedAt.timeIntervalSince1970),
                        .int(collection.showSummaryRibbon ? 1 : 0),
                        .int(collection.showItemCountInSummary ? 1 : 0),
                        .blob(summaryBlob),
                        .int(collection.summaryPinnedToBottom ? 1 : 0),
                        .text(collection.groupingMode.rawValue),
                        .int(collection.autoFillEnabled ? 1 : 0),
                        .int(collection.localOnly ? 1 : 0),
                        .text(collection.shortcutsPolicy.rawValue),
                        .text(resolvedAlias),
                        .text(collection.containerKind.rawValue),
                        .int(collection.showsIcon ? 1 : 0),
                        cleanedSingular.isEmpty ? .null : .text(cleanedSingular),
                        cleanedPlural.isEmpty ? .null : .text(cleanedPlural)
                    ]
                )

                // Purge FTS5 entries immediately if collection is locked so locked data never leaks in search!
                if collection.isLocked {
                    try runPrepared(
                        "DELETE FROM documents_fts WHERE collection_id = ?;",
                        bindings: [.text(collection.id.uuidString)]
                    )
                }
                try recordChangeLog(entityType: "collection", entityID: collection.id, op: "upsert")
            }
        }
    }

    public func deleteCollection(id: UUID) throws {
        try queue.sync {
            try inTransaction {
                try runPrepared("DELETE FROM documents_fts WHERE collection_id = ?;", bindings: [.text(id.uuidString)])
                try runPrepared("DELETE FROM collections WHERE id = ?;", bindings: [.text(id.uuidString)])
                try recordChangeLog(entityType: "collection", entityID: id, op: "delete")
            }
        }
    }

    // MARK: - Picklists CRUD

    public func fetchAllPicklists() throws -> [PicklistDefinition] {
        try queue.sync {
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
        try queue.sync {
            let blob = try JSONEncoder().encode(list.options)
            try runPrepared(
                """
                INSERT INTO picklists (id, name, options_json) VALUES (?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET name = excluded.name, options_json = excluded.options_json;
                """,
                bindings: [.text(list.id.uuidString), .text(list.name), .blob(blob)]
            )
        }
    }

    public func deletePicklist(id: UUID) throws {
        try queue.sync {
            try runPrepared("DELETE FROM picklists WHERE id = ?;", bindings: [.text(id.uuidString)])
        }
    }

    // MARK: - Fields CRUD

    public func fetchAllFields() throws -> [FieldDefinition] {
        try queue.sync {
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
        try queue.sync {
            let configData = try JSONEncoder().encode(field.configuration)
            try inTransaction {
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
                try recordChangeLog(entityType: "field", entityID: field.id, op: "upsert")
            }
        }
    }

    public func deleteField(id: UUID) throws {
        try queue.sync {
            try inTransaction {
                try runPrepared("DELETE FROM fields WHERE id = ?;", bindings: [.text(id.uuidString)])
                try recordChangeLog(entityType: "field", entityID: id, op: "delete")
            }
        }
    }

    // MARK: - Saved Views CRUD

    public func fetchAllSavedViews() throws -> [SavedViewDefinition] {
        try queue.sync {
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
        try queue.sync {
            try inTransaction {
                let blob = try JSONEncoder().encode(view)
                try runPrepared(
                    """
                    INSERT INTO saved_views (id, collection_id, payload_json) VALUES (?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET payload_json = excluded.payload_json;
                    """,
                    bindings: [.text(view.id.uuidString), .text(view.collectionID.uuidString), .blob(blob)]
                )
                try recordChangeLog(entityType: "saved_view", entityID: view.id, op: "upsert")
            }
        }
    }

    public func deleteSavedView(id: UUID) throws {
        try queue.sync {
            try inTransaction {
                try runPrepared("DELETE FROM saved_views WHERE id = ?;", bindings: [.text(id.uuidString)])
                try recordChangeLog(entityType: "saved_view", entityID: id, op: "delete")
            }
        }
    }

    // MARK: - Documents, Normalized Values, Links & FTS5

    public func fetchAllDocuments() throws -> (
        documents: [DocumentRecord],
        inverseIndex: [FormulaEvaluationContext.InverseLinkKey: [UUID]]
    ) {
        try queue.sync {
            let decoder = JSONDecoder()
            var docOrder: [UUID] = []
            var docMap: [UUID: DocumentRecord] = [:]

            try queryPrepared(
                """
                SELECT id, short_id, collection_id, is_favorite, created_at, updated_at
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
                let rec = DocumentRecord(
                    id: id,
                    shortID: shortID,
                    collectionID: colID,
                    isFavorite: fav,
                    createdAt: created,
                    updatedAt: updated,
                    values: [:]
                )
                docOrder.append(id)
                docMap[id] = rec
            }

            try queryPrepared(
                "SELECT doc_id, field_id, value_tag, text_val, num_val, int_val, blob_val FROM document_values;"
            ) { stmt in
                guard let docStr = colText(stmt, 0), let docID = UUID(uuidString: docStr),
                      let fieldStr = colText(stmt, 1), let fieldID = UUID(uuidString: fieldStr),
                      let tag = colText(stmt, 2) else { return }
                if tag == "vault_enc" {
                    guard let colID = docMap[docID]?.collectionID,
                          let blob = colBlob(stmt, 6),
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
                    docMap[docID]?.values[fieldID] = fv
                } else {
                    let fv = decodeValueRow(tag: tag, stmt: stmt, decoder: decoder)
                    docMap[docID]?.values[fieldID] = fv
                }
            }

            // Hydrate normalized cross-document links & build O(1) inverse relationship index
            var linksBySourceField: [UUID: [UUID: [UUID]]] = [:]
            var inverseIndex: [FormulaEvaluationContext.InverseLinkKey: [UUID]] = [:]

            try queryPrepared(
                "SELECT source_doc_id, field_id, target_doc_id FROM document_links ORDER BY position ASC;"
            ) { stmt in
                guard let sStr = colText(stmt, 0), let sourceID = UUID(uuidString: sStr),
                      let fStr = colText(stmt, 1), let fieldID = UUID(uuidString: fStr),
                      let tStr = colText(stmt, 2), let targetID = UUID(uuidString: tStr) else { return }
                linksBySourceField[sourceID, default: [:]][fieldID, default: []].append(targetID)
                let invKey = FormulaEvaluationContext.InverseLinkKey(targetDocID: targetID, sourceFieldID: fieldID)
                inverseIndex[invKey, default: []].append(sourceID)
            }

            let fieldsByID = try Dictionary(uniqueKeysWithValues: fetchAllFieldsLocked().map { ($0.id, $0) })
            for (sourceID, fieldDict) in linksBySourceField {
                for (fieldID, targets) in fieldDict {
                    guard let field = fieldsByID[fieldID] else { continue }
                    if field.kind == .documentReference, let first = targets.first {
                        docMap[sourceID]?.values[fieldID] = .documentRef(first)
                    } else if field.kind == .documents {
                        docMap[sourceID]?.values[fieldID] = .documentRefs(targets)
                    }
                }
            }

            let orderedDocs = docOrder.compactMap { docMap[$0] }
            return (orderedDocs, inverseIndex)
        }
    }

    public func upsertDocument(
        _ document: DocumentRecord,
        collectionFields: [FieldDefinition],
        collectionIsLocked: Bool
    ) throws {
        try queue.sync {
            let encoder = JSONEncoder()
            try inTransaction {
                try runPrepared(
                    """
                    INSERT INTO documents (id, short_id, collection_id, is_favorite, created_at, updated_at)
                    VALUES (?, ?, ?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET
                        short_id = excluded.short_id,
                        collection_id = excluded.collection_id,
                        is_favorite = excluded.is_favorite,
                        updated_at = excluded.updated_at;
                    """,
                    bindings: [
                        .text(document.id.uuidString),
                        .text(document.shortID),
                        .text(document.collectionID.uuidString),
                        .int(document.isFavorite ? 1 : 0),
                        .double(document.createdAt.timeIntervalSince1970),
                        .double(document.updatedAt.timeIntervalSince1970)
                    ]
                )

                try runPrepared("DELETE FROM document_values WHERE doc_id = ?;", bindings: [.text(document.id.uuidString)])
                try runPrepared("DELETE FROM document_links WHERE source_doc_id = ?;", bindings: [.text(document.id.uuidString)])

                let validFieldIDs = Set(collectionFields.map(\.id))
                var searchableChunks: [String] = []

                for (fieldID, val) in document.values where validFieldIDs.contains(fieldID) {
                    guard !val.isEmpty else { continue }
                    switch val {
                    case .documentRef(let targetID):
                        try insertLinkIfTargetExists(sourceID: document.id, fieldID: fieldID, targetID: targetID, position: 0)
                    case .documentRefs(let targetIDs):
                        for (idx, targetID) in targetIDs.enumerated() {
                            try insertLinkIfTargetExists(sourceID: document.id, fieldID: fieldID, targetID: targetID, position: idx)
                        }
                    default:
                        if case .group(let groupItems) = val {
                            for (idx, gItem) in groupItems.enumerated() {
                                if case .documentRef(let targetID) = gItem {
                                    try insertLinkIfTargetExists(sourceID: document.id, fieldID: fieldID, targetID: targetID, position: idx)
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
                            // Index only non-secret text/tags/group items into FTS5
                            switch val {
                            case .secret:
                                break // Strictly excluded from FTS5!
                            case .group(let items):
                                for item in items {
                                    if case .secret = item { continue }
                                    if case .documentRef = item { continue }
                                    let s = item.stringValue
                                    if !s.isEmpty { searchableChunks.append(s) }
                                }
                            default:
                                let s = val.stringValue
                                if !s.isEmpty { searchableChunks.append(s) }
                            }
                        }
                    }
                }

                try runPrepared("DELETE FROM documents_fts WHERE doc_id = ?;", bindings: [.text(document.id.uuidString)])
                if !collectionIsLocked {
                    let title = document.primaryTitle(fields: collectionFields)
                    let body = searchableChunks.joined(separator: " ")
                    try runPrepared(
                        "INSERT INTO documents_fts (doc_id, collection_id, title_text, body_text) VALUES (?, ?, ?, ?);",
                        bindings: [
                            .text(document.id.uuidString),
                            .text(document.collectionID.uuidString),
                            .text(title),
                            .text(body)
                        ]
                    )
                }

                try recordChangeLog(entityType: "document", entityID: document.id, op: "upsert")
            }
        }
    }

    public func deleteDocuments(ids: [UUID]) throws {
        guard !ids.isEmpty else { return }
        try queue.sync {
            try inTransaction {
                for id in ids {
                    try runPrepared("DELETE FROM documents_fts WHERE doc_id = ?;", bindings: [.text(id.uuidString)])
                    try runPrepared("DELETE FROM documents WHERE id = ?;", bindings: [.text(id.uuidString)])
                    try recordChangeLog(entityType: "document", entityID: id, op: "delete")
                }
            }
        }
    }

    /// Instant SQLite FTS5 prefix search returning matching `DocumentRecord.id`s ranked by BM25 relevance.
    public func searchDocumentIDsFTS(query: String, collectionID: UUID? = nil) throws -> [UUID] {
        let sanitizedTokens = query
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !sanitizedTokens.isEmpty else { return [] }

        let ftsQuery = sanitizedTokens.map { "\"\($0)\"*" }.joined(separator: " AND ")

        return try queue.sync {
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

    // MARK: - Private SQLite Helpers

    private enum SQLBind {
        case null
        case int(Int64)
        case double(Double)
        case text(String)
        case blob(Data)
    }

    private struct EncodedValueRow {
        var tag: String
        var text: String?
        var num: Double?
        var int: Int64?
        var blob: Data?
    }

    private func encodeValueRow(_ val: FieldValue, encoder: JSONEncoder) throws -> EncodedValueRow {
        switch val {
        case .empty:
            return EncodedValueRow(tag: "empty")
        case .text(let s):
            return EncodedValueRow(tag: "text", text: s)
        case .integer(let i):
            return EncodedValueRow(tag: "integer", num: Double(i), int: i)
        case .decimal(let d):
            return EncodedValueRow(tag: "decimal", num: d)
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
                .joined(separator: " • ")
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

    private func decodeValueRow(tag: String, stmt: OpaquePointer, decoder: JSONDecoder) -> FieldValue {
        switch tag {
        case "text":
            return .text(colText(stmt, 3) ?? "")
        case "integer":
            return .integer(sqlite3_column_int64(stmt, 5))
        case "decimal":
            return .decimal(sqlite3_column_double(stmt, 4))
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

    private func insertLinkIfTargetExists(sourceID: UUID, fieldID: UUID, targetID: UUID, position: Int) throws {
        var exists = false
        try queryPrepared(
            "SELECT 1 FROM documents WHERE id = ? LIMIT 1;",
            bindings: [.text(targetID.uuidString)]
        ) { _ in exists = true }
        guard exists else { return }

        try runPrepared(
            """
            INSERT OR IGNORE INTO document_links (source_doc_id, field_id, target_doc_id, position)
            VALUES (?, ?, ?, ?);
            """,
            bindings: [
                .text(sourceID.uuidString),
                .text(fieldID.uuidString),
                .text(targetID.uuidString),
                .int(Int64(position))
            ]
        )
    }

    private func fetchAllFieldsLocked() throws -> [FieldDefinition] {
        let decoder = JSONDecoder()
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

    // MARK: - Sync Change Log & Hybrid Logical Clock (HLC) Persistence

    public func maxChangeLogSequence() throws -> Int64 {
        try queue.sync {
            Int64(try querySingleInt("SELECT COALESCE(MAX(seq), 0) FROM sync_change_log;"))
        }
    }

    public func fetchChangeLogEntries(afterSeq: Int64) throws -> [SyncChangeRecord] {
        try queue.sync {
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

    public func fetchFieldHLCMap(for docID: UUID) throws -> [UUID: FieldHLCStamp] {
        try queue.sync {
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

    public func upsertFieldHLCMap(_ map: [UUID: FieldHLCStamp], for docID: UUID) throws {
        try queue.sync {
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

    /// Executes incoming remote sync mutations without echoing them back into `sync_change_log`.
    public func performRemoteSyncApply(_ block: () throws -> Void) throws {
        queue.sync { suppressChangeLog = true }
        defer { queue.sync { suppressChangeLog = false } }
        try block()
    }

    private func recordChangeLog(entityType: String, entityID: UUID, op: String) throws {
        guard !suppressChangeLog else { return }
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

    private func inTransaction(_ block: () throws -> Void) throws {
        try execRaw("BEGIN IMMEDIATE TRANSACTION;")
        do {
            try block()
            try execRaw("COMMIT;")
        } catch {
            try? execRaw("ROLLBACK;")
            throw error
        }
    }

    private func execRaw(_ sql: String) throws {
        guard let db else { throw CurioDatabaseError.openFailed("Closed") }
        var errMsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &errMsg) != SQLITE_OK {
            let msg = errMsg.map { String(cString: $0) } ?? "SQLite exec error"
            sqlite3_free(errMsg)
            throw CurioDatabaseError.executionFailed(msg)
        }
    }

    private func querySingleInt(_ sql: String) throws -> Int {
        var result = 0
        try queryPrepared(sql) { stmt in
            result = Int(sqlite3_column_int64(stmt, 0))
        }
        return result
    }

    private func runPrepared(_ sql: String, bindings: [SQLBind] = []) throws {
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

    private func queryPrepared(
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
        while sqlite3_step(stmt) == SQLITE_ROW {
            rowHandler(stmt)
        }
    }

    private func applyBindings(_ bindings: [SQLBind], to stmt: OpaquePointer) throws {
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
                rc = data.withUnsafeBytes { rawBuf in
                    sqlite3_bind_blob(stmt, col, rawBuf.baseAddress, Int32(data.count), sqliteTransient)
                }
            }
            if rc != SQLITE_OK {
                throw CurioDatabaseError.executionFailed("Bind failed at parameter \(col)")
            }
        }
    }

    private func colText(_ stmt: OpaquePointer, _ index: Int32) -> String? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL,
              let ptr = sqlite3_column_text(stmt, index) else { return nil }
        return String(cString: ptr)
    }

    private func colBlob(_ stmt: OpaquePointer, _ index: Int32) -> Data? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL,
              let ptr = sqlite3_column_blob(stmt, index) else { return nil }
        let count = Int(sqlite3_column_bytes(stmt, index))
        return Data(bytes: ptr, count: count)
    }
}
