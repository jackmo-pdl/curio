import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
#if canImport(CoreText)
import CoreText
#endif

// MARK: - 1. Spatial Container Hierarchy Models (Room → Shelf → Box → Item)

public enum CurioStorageContainerTier: String, Codable, CaseIterable, Sendable, Identifiable {
    case room = "Room"
    case shelf = "Shelf / Zone"
    case box = "Box / Bin"
    case drawer = "Drawer / Case"

    public var id: String { rawValue }

    public var displayName: String { rawValue }

    public var shortPrefix: String {
        switch self {
        case .room: return "RM"
        case .shelf: return "SH"
        case .box: return "BOX"
        case .drawer: return "CASE"
        }
    }

    public var symbolName: String {
        switch self {
        case .room: return "door.left.hand.closed"
        case .shelf: return "cabinet"
        case .box: return "shippingbox.fill"
        case .drawer: return "archivebox.fill"
        }
    }

    public var accentHex: String {
        switch self {
        case .room: return "#007AFF"
        case .shelf: return "#5856D6"
        case .box: return "#FF9500"
        case .drawer: return "#34C759"
        }
    }

    public static func from(rawLabel: String?) -> CurioStorageContainerTier {
        guard let trimmed = rawLabel?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return .box
        }
        if let exact = Self(rawValue: trimmed) {
            return exact
        }
        let lower = trimmed.lowercased()
        if lower.contains("room") || lower.contains("garage") || lower.contains("closet") || lower.contains("attic") || lower.contains("basement") {
            return .room
        }
        if lower.contains("shelf") || lower.contains("rack") || lower.contains("zone") || lower.contains("cabinet") {
            return .shelf
        }
        if lower.contains("drawer") || lower.contains("case") || lower.contains("tote") {
            return .drawer
        }
        return .box
    }
}

public struct CurioSpatialAssignedItem: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let collectionID: UUID
    public let collectionName: String
    public let collectionIconName: String
    public let title: String
    public let containerID: UUID

    public init(
        id: UUID,
        collectionID: UUID,
        collectionName: String,
        collectionIconName: String,
        title: String,
        containerID: UUID
    ) {
        self.id = id
        self.collectionID = collectionID
        self.collectionName = collectionName
        self.collectionIconName = collectionIconName
        self.title = title
        self.containerID = containerID
    }
}

public struct CurioSpatialNode: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let storageCollectionID: UUID
    public let title: String
    public let tier: CurioStorageContainerTier
    public let containerCode: String
    public let parentContainerID: UUID?
    public let breadcrumbPath: String
    public let qrDeepLink: String
    public let notes: String
    public let directItems: [CurioSpatialAssignedItem]
    public let recursiveItemCount: Int
    public let children: [CurioSpatialNode]

    public var directItemCount: Int { directItems.count }

    public init(
        id: UUID,
        storageCollectionID: UUID,
        title: String,
        tier: CurioStorageContainerTier,
        containerCode: String,
        parentContainerID: UUID?,
        breadcrumbPath: String,
        qrDeepLink: String,
        notes: String,
        directItems: [CurioSpatialAssignedItem],
        recursiveItemCount: Int,
        children: [CurioSpatialNode]
    ) {
        self.id = id
        self.storageCollectionID = storageCollectionID
        self.title = title
        self.tier = tier
        self.containerCode = containerCode
        self.parentContainerID = parentContainerID
        self.breadcrumbPath = breadcrumbPath
        self.qrDeepLink = qrDeepLink
        self.notes = notes
        self.directItems = directItems
        self.recursiveItemCount = recursiveItemCount
        self.children = children
    }
}

// MARK: - 2. Spatial Storage Engine

public enum CurioSpatialStorageEngine {
    public static let canonicalStorageCollectionName = "Storage Locations"
    public static let containerTypeFieldName = "Container Type"
    public static let parentLocationFieldName = "Parent Location"
    public static let boxCodeFieldName = "Box / Label Code"
    public static let qrLabelFieldName = "QR Box Label"
    public static let notesFieldName = "Notes / Access"
    public static let itemStorageLocationFieldName = "Storage Location"

    /// Finds an existing `Storage Locations` collection in the workspace (matching by canonical name or self-referencing `Parent Location` + `QR Box Label` schema).
    public static func findStorageCollection(
        collections: [CollectionSchema],
        fieldsByCollection: [UUID: [FieldDefinition]]
    ) -> CollectionSchema? {
        let activeCollections = collections.filter { $0.containerKind == .collection }
        if let exact = activeCollections.first(where: {
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines)
                .caseInsensitiveCompare(canonicalStorageCollectionName) == .orderedSame
        }) {
            return exact
        }
        return activeCollections.first { col in
            let fields = fieldsByCollection[col.id] ?? []
            let hasParentSelfRef = fields.contains {
                $0.kind == .documentReference && $0.configuration.targetCollectionID == col.id
            }
            let hasTierOrQR = fields.contains {
                $0.name.caseInsensitiveCompare(containerTypeFieldName) == .orderedSame
                    || $0.name.caseInsensitiveCompare(qrLabelFieldName) == .orderedSame
            }
            return hasParentSelfRef && hasTierOrQR
        }
    }

    /// Ensures the canonical `Storage Locations` collection and its `Room → Shelf → Box` schema exist on `CurioVaultSessionStore`.
    @MainActor
    @discardableResult
    public static func ensureStorageCollection(in store: CurioVaultSessionStore) throws -> CollectionSchema {
        if let existing = findStorageCollection(
            collections: store.collections,
            fieldsByCollection: store.fieldsByCollection
        ) {
            try ensureCanonicalStorageFields(for: existing.id, in: store)
            return existing
        }

        let created = try store.createBlankCollection(
            name: canonicalStorageCollectionName,
            subtitle: "Physical rooms, shelves, bins, and printable QR box labels",
            iconName: "shippingbox.fill",
            showsIcon: true,
            accentHex: "#FF9500",
            isLocked: false,
            localOnly: false,
            autoFillEnabled: false,
            itemSingularName: "Container",
            itemPluralName: "Containers",
            scheduleSync: false
        )
        try ensureCanonicalStorageFields(for: created.id, in: store)
        return store.collections.first(where: { $0.id == created.id }) ?? created
    }

    @MainActor
    private static func ensureCanonicalStorageFields(
        for storageCollectionID: UUID,
        in store: CurioVaultSessionStore
    ) throws {
        var existingFields = store.fields(for: storageCollectionID)
        if var primaryTitle = existingFields.first(where: { $0.isPrimaryTitle }),
           primaryTitle.name == "Title" {
            primaryTitle.name = "Location Name"
            try store.saveField(primaryTitle, scheduleSync: false)
            existingFields = store.fields(for: storageCollectionID)
        }

        var nextOrder = (existingFields.map(\.sortOrder).max() ?? 0) + 1

        if !existingFields.contains(where: { $0.name.caseInsensitiveCompare(containerTypeFieldName) == .orderedSame }) {
            let options = CurioStorageContainerTier.allCases.enumerated().map { idx, tier in
                PicklistOption(name: tier.displayName, colorHex: tier.accentHex, sortOrder: idx)
            }
            let tierField = FieldDefinition(
                collectionID: storageCollectionID,
                name: containerTypeFieldName,
                kind: .select,
                                sortOrder: nextOrder,
                configuration: FieldConfiguration(inlineOptions: options)
            )
            nextOrder += 1
            try store.saveField(tierField, scheduleSync: false)
        }

        existingFields = store.fields(for: storageCollectionID)
        if !existingFields.contains(where: {
            $0.kind == .documentReference && $0.configuration.targetCollectionID == storageCollectionID
        }) {
            let parentField = FieldDefinition(
                collectionID: storageCollectionID,
                name: parentLocationFieldName,
                kind: .documentReference,
                                sortOrder: nextOrder,
                configuration: FieldConfiguration(targetCollectionID: storageCollectionID)
            )
            nextOrder += 1
            try store.saveField(parentField, scheduleSync: false)
        }

        existingFields = store.fields(for: storageCollectionID)
        if !existingFields.contains(where: { $0.name.caseInsensitiveCompare(boxCodeFieldName) == .orderedSame }) {
            let codeField = FieldDefinition(
                collectionID: storageCollectionID,
                name: boxCodeFieldName,
                kind: .text,
                sortOrder: nextOrder
            )
            nextOrder += 1
            try store.saveField(codeField, scheduleSync: false)
        }

        existingFields = store.fields(for: storageCollectionID)
        if !existingFields.contains(where: { $0.kind == .barcode }) {
            let qrField = FieldDefinition(
                collectionID: storageCollectionID,
                name: qrLabelFieldName,
                kind: .barcode,
                                sortOrder: nextOrder,
                configuration: FieldConfiguration(
                    addDividerAfter: true,
                    barcodeSymbology: .qr,
                    barcodeDisplaySize: .standard
                )
            )
            nextOrder += 1
            try store.saveField(qrField, scheduleSync: false)
        }

        existingFields = store.fields(for: storageCollectionID)
        if !existingFields.contains(where: { $0.name.caseInsensitiveCompare(notesFieldName) == .orderedSame }) {
            let notesField = FieldDefinition(
                collectionID: storageCollectionID,
                name: notesFieldName,
                kind: .multilineText,
                                sortOrder: nextOrder,
                configuration: FieldConfiguration(hideIfEmptyInList: true)
            )
            try store.saveField(notesField, scheduleSync: true)
        }
    }

    /// Links any item collection to `Storage Locations` via a `Storage Location` (`.documentReference`) field and reciprocal `.inverseRelationship` backlink.
    @MainActor
    @discardableResult
    public static func linkCollectionToStorage(
        collectionID: UUID,
        in store: CurioVaultSessionStore
    ) throws -> FieldDefinition {
        let storageCol = try ensureStorageCollection(in: store)
        let itemFields = store.fields(for: collectionID)

        let linkField: FieldDefinition
        if let existing = itemFields.first(where: {
            $0.kind == .documentReference && $0.configuration.targetCollectionID == storageCol.id
        }) {
            linkField = existing
        } else {
            let nextOrder = (itemFields.map(\.sortOrder).max() ?? 0) + 1
            let created = FieldDefinition(
                collectionID: collectionID,
                name: itemStorageLocationFieldName,
                kind: .documentReference,
                                sortOrder: nextOrder,
                configuration: FieldConfiguration(targetCollectionID: storageCol.id)
            )
            try store.saveField(created, scheduleSync: false)
            linkField = created
        }

        if collectionID != storageCol.id,
           let itemCollection = store.collections.first(where: { $0.id == collectionID }) {
            let storageFields = store.fields(for: storageCol.id)
            let hasInverse = storageFields.contains {
                $0.kind == .inverseRelationship
                    && $0.configuration.inverseSourceCollectionID == collectionID
                    && $0.configuration.inverseSourceFieldID == linkField.id
            }
            if !hasInverse {
                let nextStorageOrder = (storageFields.map(\.sortOrder).max() ?? 0) + 1
                let inverseField = FieldDefinition(
                    collectionID: storageCol.id,
                    name: "Stored \(itemCollection.name)",
                    kind: .inverseRelationship,
                                        sortOrder: nextStorageOrder,
                configuration: FieldConfiguration(
                        inverseSourceCollectionID: collectionID,
                        inverseSourceFieldID: linkField.id,
                        hideIfEmptyInList: true
                    )
                )
                try store.saveField(inverseField, scheduleSync: true)
            }
        }
        return linkField
    }

    /// Creates a new `Room`, `Shelf / Zone`, `Box / Bin`, or `Drawer / Case` container inside `Storage Locations`, auto-generating its sequential code and `curio://` QR deep link.
    @MainActor
    @discardableResult
    public static func createStorageContainer(
        name: String,
        tier: CurioStorageContainerTier,
        parentContainerID: UUID? = nil,
        customCode: String? = nil,
        notes: String = "",
        in store: CurioVaultSessionStore
    ) throws -> DocumentRecord? {
        let storageCol = try ensureStorageCollection(in: store)
        let fields = store.fields(for: storageCol.id)
        let existingDocs = store.documents(in: storageCol.id)

        let titleField = fields.first(where: { $0.isPrimaryTitle })
        let tierField = fields.first(where: { $0.name.caseInsensitiveCompare(containerTypeFieldName) == .orderedSame })
        let parentField = fields.first(where: {
            $0.kind == .documentReference && $0.configuration.targetCollectionID == storageCol.id
        })
        let codeField = fields.first(where: { $0.name.caseInsensitiveCompare(boxCodeFieldName) == .orderedSame })
        let qrField = fields.first(where: { $0.kind == .barcode })
        let notesField = fields.first(where: { $0.name.caseInsensitiveCompare(notesFieldName) == .orderedSame })

        let docID = UUID()
        let cleanedTitle = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = cleanedTitle.isEmpty ? "New \(tier.displayName)" : cleanedTitle

        let resolvedCode: String = {
            let trimmedCustom = customCode?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !trimmedCustom.isEmpty { return trimmedCustom }
            let tierCount = existingDocs.filter { doc in
                guard let tf = tierField, case .select(let s) = doc.values[tf.id] else { return false }
                return CurioStorageContainerTier.from(rawLabel: s) == tier
            }.count + 1
            return BarcodeEngine.generateSequentialSKU(prefix: tier.shortPrefix, sequenceNumber: tierCount, digitCount: 3)
        }()

        let deepLink = BarcodeEngine.makeCurioDocumentDeepLink(documentID: docID, collectionID: storageCol.id)

        var values: [UUID: FieldValue] = [:]
        if let titleField { values[titleField.id] = .text(finalTitle) }
        if let tierField { values[tierField.id] = .select(tier.displayName) }
        if let parentField, let parentContainerID, parentContainerID != docID {
            values[parentField.id] = .documentRef(parentContainerID)
        }
        if let codeField { values[codeField.id] = .text(resolvedCode) }
        if let qrField { values[qrField.id] = .text(deepLink) }
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if let notesField, !trimmedNotes.isEmpty {
            values[notesField.id] = .text(trimmedNotes)
        }

        let record = DocumentRecord(
            id: docID,
            collectionID: storageCol.id,
            values: values
        )
        return try store.upsertDocument(record, editedFieldIDs: Set(values.keys), scheduleSync: true)
    }

    /// Assigns (or clears when `containerID == nil`) a document's physical `Storage Location`.
    @MainActor
    public static func assignItemToStorageContainer(
        documentID: UUID,
        collectionID: UUID,
        containerID: UUID?,
        in store: CurioVaultSessionStore
    ) throws {
        let linkField = try linkCollectionToStorage(collectionID: collectionID, in: store)
        let newValue: FieldValue = containerID.map { .documentRef($0) } ?? .empty
        try store.updateDocumentValue(docID: documentID, fieldID: linkField.id, value: newValue, scheduleSync: true)
    }

    /// Builds the cycle-safe `Room → Shelf → Box → Item` spatial tree and flattened lookup list across the workspace.
    public static func buildSpatialTree(
        collections: [CollectionSchema],
        fieldsByCollection: [UUID: [FieldDefinition]],
        documentsByCollection: [UUID: [DocumentRecord]]
    ) -> [CurioSpatialNode] {
        guard let storageCol = findStorageCollection(
            collections: collections,
            fieldsByCollection: fieldsByCollection
        ) else {
            return []
        }

        let storageFields = fieldsByCollection[storageCol.id] ?? []
        let storageDocs = documentsByCollection[storageCol.id] ?? []
        guard !storageDocs.isEmpty else { return [] }

        let titleField = storageFields.first(where: { $0.isPrimaryTitle })
        let tierField = storageFields.first(where: { $0.name.caseInsensitiveCompare(containerTypeFieldName) == .orderedSame })
        let parentField = storageFields.first(where: {
            $0.kind == .documentReference && $0.configuration.targetCollectionID == storageCol.id
        })
        let codeField = storageFields.first(where: { $0.name.caseInsensitiveCompare(boxCodeFieldName) == .orderedSame })
        let qrField = storageFields.first(where: { $0.kind == .barcode })
        let notesField = storageFields.first(where: { $0.name.caseInsensitiveCompare(notesFieldName) == .orderedSame })

        struct RawContainer {
            let id: UUID
            let title: String
            let tier: CurioStorageContainerTier
            let code: String
            let parentID: UUID?
            let qrLink: String
            let notes: String
        }

        var rawByID: [UUID: RawContainer] = [:]
        var orderedIDs: [UUID] = []

        for doc in storageDocs {
            let title: String = {
                if let tf = titleField, let v = doc.values[tf.id] {
                    let s = v.formatted(for: tf).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !s.isEmpty { return s }
                }
                return "Untitled Container"
            }()
            let tier: CurioStorageContainerTier = {
                if let tf = tierField, case .select(let s) = doc.values[tf.id] {
                    return CurioStorageContainerTier.from(rawLabel: s)
                }
                return .box
            }()
            let rawParent: UUID? = {
                guard let pf = parentField else { return nil }
                if case .documentRef(let pid) = doc.values[pf.id], pid != doc.id {
                    return pid
                }
                return nil
            }()
            let code: String = {
                if let cf = codeField, case .text(let s) = doc.values[cf.id] {
                    return s.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                return ""
            }()
            let qr: String = {
                if let qf = qrField, case .text(let s) = doc.values[qf.id], !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return s.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                return BarcodeEngine.makeCurioDocumentDeepLink(documentID: doc.id, collectionID: storageCol.id)
            }()
            let notes: String = {
                if let nf = notesField, case .text(let s) = doc.values[nf.id] {
                    return s.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                return ""
            }()

            rawByID[doc.id] = RawContainer(
                id: doc.id,
                title: title,
                tier: tier,
                code: code,
                parentID: rawParent,
                qrLink: qr,
                notes: notes
            )
            orderedIDs.append(doc.id)
        }

        // Cycle-safe parent map & breadcrumb builder
        func effectiveParentID(for id: UUID) -> UUID? {
            guard let pid = rawByID[id]?.parentID, rawByID[pid] != nil else { return nil }
            var visited: Set<UUID> = [id]
            var cursor: UUID? = pid
            while let cur = cursor {
                if visited.contains(cur) {
                    return nil // break cycle safely
                }
                visited.insert(cur)
                cursor = rawByID[cur]?.parentID
            }
            return pid
        }

        func breadcrumb(for id: UUID) -> String {
            var parts: [String] = []
            var visited: Set<UUID> = []
            var cursor: UUID? = id
            while let cur = cursor, !visited.contains(cur), let raw = rawByID[cur] {
                visited.insert(cur)
                parts.append(raw.title)
                cursor = effectiveParentID(for: cur)
            }
            return parts.reversed().joined(separator: " → ")
        }

        // Gather assigned items across all non-storage collections (skipping locked collections if values are empty)
        var assignedItemsByContainer: [UUID: [CurioSpatialAssignedItem]] = [:]
        for col in collections where col.containerKind == .collection && col.id != storageCol.id {
            let fields = fieldsByCollection[col.id] ?? []
            let storageRefFields = fields.filter {
                ($0.kind == .documentReference || $0.kind == .documents)
                    && $0.configuration.targetCollectionID == storageCol.id
            }
            guard !storageRefFields.isEmpty else { continue }
            let primaryField = fields.first(where: { $0.isPrimaryTitle })
            let docs = documentsByCollection[col.id] ?? []

            for doc in docs {
                let docTitle: String = {
                    if let pf = primaryField, let val = doc.values[pf.id] {
                        let formatted = val.formatted(for: pf).trimmingCharacters(in: .whitespacesAndNewlines)
                        if !formatted.isEmpty { return formatted }
                    }
                    return "Untitled Item"
                }()
                var matchedContainers: Set<UUID> = []
                for rf in storageRefFields {
                    switch doc.values[rf.id] {
                    case .documentRef(let cid) where rawByID[cid] != nil:
                        matchedContainers.insert(cid)
                    case .documentRefs(let cids):
                        for cid in cids where rawByID[cid] != nil {
                            matchedContainers.insert(cid)
                        }
                    default:
                        break
                    }
                }
                for cid in matchedContainers {
                    assignedItemsByContainer[cid, default: []].append(
                        CurioSpatialAssignedItem(
                            id: doc.id,
                            collectionID: col.id,
                            collectionName: col.name,
                            collectionIconName: col.iconName,
                            title: docTitle,
                            containerID: cid
                        )
                    )
                }
            }
        }

        var childrenByParent: [UUID?: [UUID]] = [:]
        for id in orderedIDs {
            let pid = effectiveParentID(for: id)
            childrenByParent[pid, default: []].append(id)
        }

        func buildNode(_ id: UUID, ancestry: Set<UUID>) -> CurioSpatialNode? {
            guard !ancestry.contains(id), let raw = rawByID[id] else { return nil }
            var nextAncestry = ancestry
            nextAncestry.insert(id)
            let childIDs = childrenByParent[id] ?? []
            let childNodes = childIDs.compactMap { buildNode($0, ancestry: nextAncestry) }
            let direct = (assignedItemsByContainer[id] ?? []).sorted {
                $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
            let recursiveCount = direct.count + childNodes.reduce(0) { $0 + $1.recursiveItemCount }
            return CurioSpatialNode(
                id: raw.id,
                storageCollectionID: storageCol.id,
                title: raw.title,
                tier: raw.tier,
                containerCode: raw.code,
                parentContainerID: effectiveParentID(for: id),
                breadcrumbPath: breadcrumb(for: id),
                qrDeepLink: raw.qrLink,
                notes: raw.notes,
                directItems: direct,
                recursiveItemCount: recursiveCount,
                children: childNodes
            )
        }

        let rootIDs = childrenByParent[nil] ?? []
        return rootIDs.compactMap { buildNode($0, ancestry: []) }
    }

    public static func flattenTree(_ roots: [CurioSpatialNode]) -> [CurioSpatialNode] {
        var result: [CurioSpatialNode] = []
        func visit(_ nodes: [CurioSpatialNode]) {
            for node in nodes {
                result.append(node)
                visit(node.children)
            }
        }
        visit(roots)
        return result
    }
}

// MARK: - 3. 1-Tap Lending / Check-Out & Return Workflow ("Lent To / Due Back")

public enum CurioLendingStatus: String, Codable, CaseIterable, Sendable {
    case available = "Available"
    case lentOut = "Lent Out"
    case overdue = "Overdue"

    public var badgeColorHex: String {
        switch self {
        case .available: return "#34C759"
        case .lentOut: return "#FF9500"
        case .overdue: return "#FF3B30"
        }
    }

    public var symbolName: String {
        switch self {
        case .available: return "checkmark.circle.fill"
        case .lentOut: return "arrow.up.right.circle.fill"
        case .overdue: return "exclamationmark.triangle.fill"
        }
    }
}

public struct CurioLendingLoanItem: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let collectionID: UUID
    public let collectionName: String
    public let title: String
    public let borrower: String
    public let lentOutDate: Date?
    public let dueBackDate: Date?
    public let status: CurioLendingStatus
    public let dayDeltaFromToday: Int?

    public init(
        id: UUID,
        collectionID: UUID,
        collectionName: String,
        title: String,
        borrower: String,
        lentOutDate: Date?,
        dueBackDate: Date?,
        status: CurioLendingStatus,
        dayDeltaFromToday: Int?
    ) {
        self.id = id
        self.collectionID = collectionID
        self.collectionName = collectionName
        self.title = title
        self.borrower = borrower
        self.lentOutDate = lentOutDate
        self.dueBackDate = dueBackDate
        self.status = status
        self.dayDeltaFromToday = dayDeltaFromToday
    }
}

public enum CurioLendingWorkflowEngine {
    public static let lendingStatusFieldName = "Lending Status"
    public static let lentToFieldName = "Lent To"
    public static let lentDateFieldName = "Lent Date"
    public static let dueBackFieldName = "Due Back"

    public struct ResolvedLendingFields: Sendable {
        public let statusField: FieldDefinition
        public let lentToField: FieldDefinition
        public let lentDateField: FieldDefinition
        public let dueBackField: FieldDefinition
    }

    /// Provisions `Lending Status`, `Lent To`, `Lent Date`, and `Due Back` (with `dateAlertEnabled: true` 1 day before) on any collection.
    @MainActor
    @discardableResult
    public static func ensureLendingFields(
        for collectionID: UUID,
        in store: CurioVaultSessionStore
    ) throws -> ResolvedLendingFields {
        var existing = store.fields(for: collectionID)
        var nextOrder = (existing.map(\.sortOrder).max() ?? 0) + 1

        let statusField: FieldDefinition
        if let found = existing.first(where: { $0.name.caseInsensitiveCompare(lendingStatusFieldName) == .orderedSame }) {
            statusField = found
        } else {
            let options = [
                PicklistOption(name: "Available", colorHex: "#34C759", sortOrder: 0),
                PicklistOption(name: "Lent Out", colorHex: "#FF9500", sortOrder: 1)
            ]
            let created = FieldDefinition(
                collectionID: collectionID,
                name: lendingStatusFieldName,
                kind: .select,
                                sortOrder: nextOrder,
                configuration: FieldConfiguration(inlineOptions: options, hideIfEmptyInList: true)
            )
            nextOrder += 1
            try store.saveField(created, scheduleSync: false)
            statusField = created
        }

        existing = store.fields(for: collectionID)
        let lentToField: FieldDefinition
        if let found = existing.first(where: { $0.name.caseInsensitiveCompare(lentToFieldName) == .orderedSame }) {
            lentToField = found
        } else {
            let created = FieldDefinition(
                collectionID: collectionID,
                name: lentToFieldName,
                kind: .text,
                                sortOrder: nextOrder,
                configuration: FieldConfiguration(hideIfEmptyInList: true)
            )
            nextOrder += 1
            try store.saveField(created, scheduleSync: false)
            lentToField = created
        }

        existing = store.fields(for: collectionID)
        let lentDateField: FieldDefinition
        if let found = existing.first(where: { $0.name.caseInsensitiveCompare(lentDateFieldName) == .orderedSame }) {
            lentDateField = found
        } else {
            let created = FieldDefinition(
                collectionID: collectionID,
                name: lentDateFieldName,
                kind: .date,
                                sortOrder: nextOrder,
                configuration: FieldConfiguration(hideIfEmptyInList: true)
            )
            nextOrder += 1
            try store.saveField(created, scheduleSync: false)
            lentDateField = created
        }

        existing = store.fields(for: collectionID)
        let dueBackField: FieldDefinition
        if let found = existing.first(where: { $0.name.caseInsensitiveCompare(dueBackFieldName) == .orderedSame }) {
            dueBackField = found
        } else {
            let created = FieldDefinition(
                collectionID: collectionID,
                name: dueBackFieldName,
                kind: .date,
                                sortOrder: nextOrder,
                configuration: FieldConfiguration(
                    hideIfEmptyInList: true,
                    dateAlertEnabled: true,
                    dateAlertLeadOffset: .oneDayBefore,
                    dateAlertRepeatRule: .none
                )
            )
            try store.saveField(created, scheduleSync: true)
            dueBackField = created
        }

        return ResolvedLendingFields(
            statusField: statusField,
            lentToField: lentToField,
            lentDateField: lentDateField,
            dueBackField: dueBackField
        )
    }

    /// 1-tap Check-Out: records borrower, lent date, optional due-back date, and appends an audit bullet to the item's `pageBodyMarkdown`.
    @MainActor
    @discardableResult
    public static func checkOutItem(
        documentID: UUID,
        collectionID: UUID,
        borrower: String,
        lentDate: Date = Date(),
        dueBackDate: Date?,
        note: String = "",
        in store: CurioVaultSessionStore
    ) throws -> DocumentRecord? {
        let lendingFields = try ensureLendingFields(for: collectionID, in: store)
        guard var doc = store.documents(in: collectionID).first(where: { $0.id == documentID }) else {
            return nil
        }
        let cleanedBorrower = borrower.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveBorrower = cleanedBorrower.isEmpty ? "Borrower" : cleanedBorrower

        doc.values[lendingFields.statusField.id] = .select("Lent Out")
        doc.values[lendingFields.lentToField.id] = .text(effectiveBorrower)
        doc.values[lendingFields.lentDateField.id] = .date(lentDate)
        if let dueBackDate {
            doc.values[lendingFields.dueBackField.id] = .date(dueBackDate)
        } else {
            doc.values.removeValue(forKey: lendingFields.dueBackField.id)
        }

        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        var logEntry = "- **Lent out** to \(effectiveBorrower) on \(fmt.string(from: lentDate))"
        if let dueBackDate {
            logEntry += " (Due back \(fmt.string(from: dueBackDate)))"
        }
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedNote.isEmpty {
            logEntry += " — \(trimmedNote)"
        }
        doc.pageBodyMarkdown = appendLendingAuditLine(logEntry, to: doc.pageBodyMarkdown ?? "")
        doc.updatedAt = Date()

        let edited: Set<UUID> = [
            lendingFields.statusField.id,
            lendingFields.lentToField.id,
            lendingFields.lentDateField.id,
            lendingFields.dueBackField.id
        ]
        return try store.upsertDocument(doc, editedFieldIDs: edited, scheduleSync: true)
    }

    /// 1-tap Return: marks the item `Available`, clears active borrower/due-back fields, and appends a return timestamp to `pageBodyMarkdown`.
    @MainActor
    @discardableResult
    public static func returnItem(
        documentID: UUID,
        collectionID: UUID,
        returnedDate: Date = Date(),
        in store: CurioVaultSessionStore
    ) throws -> DocumentRecord? {
        let lendingFields = try ensureLendingFields(for: collectionID, in: store)
        guard var doc = store.documents(in: collectionID).first(where: { $0.id == documentID }) else {
            return nil
        }

        let previousBorrower: String = {
            if case .text(let b) = doc.values[lendingFields.lentToField.id],
               !b.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return b.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return "borrower"
        }()

        doc.values[lendingFields.statusField.id] = .select("Available")
        doc.values.removeValue(forKey: lendingFields.lentToField.id)
        doc.values.removeValue(forKey: lendingFields.lentDateField.id)
        doc.values.removeValue(forKey: lendingFields.dueBackField.id)

        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        let logEntry = "- **Returned** from \(previousBorrower) on \(fmt.string(from: returnedDate))"
        doc.pageBodyMarkdown = appendLendingAuditLine(logEntry, to: doc.pageBodyMarkdown ?? "")
        doc.updatedAt = Date()

        let edited: Set<UUID> = [
            lendingFields.statusField.id,
            lendingFields.lentToField.id,
            lendingFields.lentDateField.id,
            lendingFields.dueBackField.id
        ]
        return try store.upsertDocument(doc, editedFieldIDs: edited, scheduleSync: true)
    }

    private static func appendLendingAuditLine(_ line: String, to existingMarkdown: String) -> String {
        let trimmed = existingMarkdown.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return "### Lending History\n\(line)"
        }
        if trimmed.contains("### Lending History") {
            return "\(trimmed)\n\(line)"
        }
        return "\(trimmed)\n\n### Lending History\n\(line)"
    }

    /// Evaluates active & overdue loans across the given collections, sorted urgency-first (`Overdue` → `Due Soonest` → `Borrower`).
    public static func activeLoans(
        collections: [CollectionSchema],
        fieldsByCollection: [UUID: [FieldDefinition]],
        documentsByCollection: [UUID: [DocumentRecord]],
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> [CurioLendingLoanItem] {
        let todayStart = calendar.startOfDay(for: referenceDate)
        var results: [CurioLendingLoanItem] = []

        for col in collections where col.containerKind == .collection {
            let fields = fieldsByCollection[col.id] ?? []
            let statusField = fields.first { $0.name.caseInsensitiveCompare(lendingStatusFieldName) == .orderedSame }
            let lentToField = fields.first { $0.name.caseInsensitiveCompare(lentToFieldName) == .orderedSame }
            guard statusField != nil || lentToField != nil else { continue }

            let lentDateField = fields.first { $0.name.caseInsensitiveCompare(lentDateFieldName) == .orderedSame }
            let dueBackField = fields.first { $0.name.caseInsensitiveCompare(dueBackFieldName) == .orderedSame }
            let primaryField = fields.first(where: { $0.isPrimaryTitle })

            for doc in documentsByCollection[col.id] ?? [] {
                let statusText: String = {
                    guard let sf = statusField else { return "" }
                    if case .select(let s) = doc.values[sf.id] { return s }
                    if case .text(let s) = doc.values[sf.id] { return s }
                    return ""
                }()
                let borrowerText: String = {
                    guard let lf = lentToField else { return "" }
                    if case .text(let s) = doc.values[lf.id] {
                        return s.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                    return ""
                }()

                let isExplicitlyAvailable = statusText.caseInsensitiveCompare("Available") == .orderedSame
                let isLent = statusText.caseInsensitiveCompare("Lent Out") == .orderedSame
                    || (!isExplicitlyAvailable && !borrowerText.isEmpty)
                guard isLent else { continue }

                let lentOutDate: Date? = {
                    guard let ldf = lentDateField, case .date(let d) = doc.values[ldf.id] else { return nil }
                    return d
                }()
                let dueBackDate: Date? = {
                    guard let dbf = dueBackField, case .date(let d) = doc.values[dbf.id] else { return nil }
                    return d
                }()

                var dayDelta: Int? = nil
                var resolvedStatus: CurioLendingStatus = .lentOut
                if let dueBackDate {
                    let dueDay = calendar.startOfDay(for: dueBackDate)
                    let delta = calendar.dateComponents([.day], from: todayStart, to: dueDay).day ?? 0
                    dayDelta = delta
                    if delta < 0 {
                        resolvedStatus = .overdue
                    }
                }

                let title: String = {
                    if let pf = primaryField, let val = doc.values[pf.id] {
                        let s = val.formatted(for: pf).trimmingCharacters(in: .whitespacesAndNewlines)
                        if !s.isEmpty { return s }
                    }
                    return "Untitled Item"
                }()

                results.append(
                    CurioLendingLoanItem(
                        id: doc.id,
                        collectionID: col.id,
                        collectionName: col.name,
                        title: title,
                        borrower: borrowerText.isEmpty ? "Borrower" : borrowerText,
                        lentOutDate: lentOutDate,
                        dueBackDate: dueBackDate,
                        status: resolvedStatus,
                        dayDeltaFromToday: dayDelta
                    )
                )
            }
        }

        return results.sorted { lhs, rhs in
            if lhs.status != rhs.status {
                return lhs.status == .overdue
            }
            switch (lhs.dueBackDate, rhs.dueBackDate) {
            case let (l?, r?) where l != r:
                return l < r
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            default:
                return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
        }
    }
}

// MARK: - 4. Printable Multi-Up PDF / Avery curio:// QR Box Label Sheet Renderer

public enum CurioLabelSheetPreset: String, Codable, CaseIterable, Sendable, Identifiable {
    /// US Letter (`8.5" × 11"`), `3 × 10` = 30 labels/page (`2.625" × 1.0"`).
    case avery5160 = "avery_5160"
    /// US Letter (`8.5" × 11"`), `2 × 5` = 10 large box labels/page (`4.0" × 2.0"`).
    case avery5163 = "avery_5163"
    /// US Letter (`8.5" × 11"`), `3 × 4` = 12 square QR labels/page (`2.0" × 2.0"`).
    case avery22806Square = "avery_22806"
    /// ISO A4 (`210mm × 297mm`), `2 × 7` = 14 storage labels/page (`99.1mm × 38.1mm`, Avery L7163).
    case averyL7163A4 = "avery_l7163_a4"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .avery5160:
            return "Avery 5160 / 8160 — Small Bin Labels (30 per page)"
        case .avery5163:
            return "Avery 5163 / 8163 — Large Storage Box Labels (10 per page)"
        case .avery22806Square:
            return "Avery 22806 — Square 2×2\" QR Stickers (12 per page)"
        case .averyL7163A4:
            return "Avery L7163 (A4) — Metric Storage Labels (14 per page)"
        }
    }

    public var shortName: String {
        switch self {
        case .avery5160: return "Avery 5160 (30-up)"
        case .avery5163: return "Avery 5163 Box (10-up)"
        case .avery22806Square: return "Square 2×2\" (12-up)"
        case .averyL7163A4: return "A4 L7163 (14-up)"
        }
    }

    public var columns: Int {
        switch self {
        case .avery5160, .avery22806Square: return 3
        case .avery5163, .averyL7163A4: return 2
        }
    }

    public var rows: Int {
        switch self {
        case .avery5160: return 10
        case .avery5163: return 5
        case .avery22806Square: return 4
        case .averyL7163A4: return 7
        }
    }

    public var labelsPerPage: Int { columns * rows }

    /// Page size in PDF points (`72 pt = 1 inch`).
    public var pageSizePoints: (width: Double, height: Double) {
        switch self {
        case .avery5160, .avery5163, .avery22806Square:
            return (612.0, 792.0) // US Letter 8.5" x 11"
        case .averyL7163A4:
            return (595.28, 841.89) // ISO A4 210mm x 297mm
        }
    }

    /// Exact physical sheet geometry in PDF points (`72 pt = 1 inch`).
    public var layoutGeometryPoints: (
        marginLeft: Double,
        marginTop: Double,
        labelWidth: Double,
        labelHeight: Double,
        horizontalPitch: Double,
        verticalPitch: Double
    ) {
        switch self {
        case .avery5160:
            // 0.1875" left, 0.5" top, 2.625" x 1.0" label, 2.75" h-pitch, 1.0" v-pitch
            return (13.5, 36.0, 189.0, 72.0, 198.0, 72.0)
        case .avery5163:
            // 0.15625" left, 0.5" top, 4.0" x 2.0" label, 4.1875" h-pitch, 2.0" v-pitch
            return (11.25, 36.0, 288.0, 144.0, 301.5, 144.0)
        case .avery22806Square:
            // 0.625" left, 0.625" top, 2.0" x 2.0" label, 2.625" h-pitch, 2.5" v-pitch
            return (45.0, 45.0, 144.0, 144.0, 189.0, 180.0)
        case .averyL7163A4:
            // 4.65mm left (13.18pt), 15.15mm top (42.94pt), 99.1mm x 38.1mm (280.91pt x 108.0pt), 2.5mm h-gap (288.0pt h-pitch)
            return (13.18, 42.94, 280.91, 108.0, 288.0, 108.0)
        }
    }
}

public struct CurioQRLabelCardSpec: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let codeBadge: String
    public let breadcrumbSubtitle: String
    public let contentsSummary: String
    public let qrPayload: String

    public init(
        id: UUID = UUID(),
        title: String,
        codeBadge: String = "",
        breadcrumbSubtitle: String = "",
        contentsSummary: String = "",
        qrPayload: String
    ) {
        self.id = id
        self.title = title
        self.codeBadge = codeBadge
        self.breadcrumbSubtitle = breadcrumbSubtitle
        self.contentsSummary = contentsSummary
        self.qrPayload = qrPayload
    }

    public static func fromSpatialNode(_ node: CurioSpatialNode) -> CurioQRLabelCardSpec {
        let previewNames = node.directItems.prefix(4).map(\.title)
        let contents: String = {
            if node.recursiveItemCount == 0 {
                return node.tier.displayName
            }
            let countStr = node.recursiveItemCount == 1 ? "1 item" : "\(node.recursiveItemCount) items"
            if previewNames.isEmpty {
                return countStr
            }
            return "\(countStr): \(previewNames.joined(separator: ", "))"
        }()
        return CurioQRLabelCardSpec(
            id: node.id,
            title: node.title,
            codeBadge: node.containerCode,
            breadcrumbSubtitle: node.breadcrumbPath,
            contentsSummary: contents,
            qrPayload: node.qrDeepLink
        )
    }
}

public enum CurioLabelSheetError: LocalizedError, Equatable, Sendable {
    case emptyLabels
    case encryptedCollectionLocked
    case pdfContextCreationFailed

    public var errorDescription: String? {
        switch self {
        case .emptyLabels:
            return "Select at least one storage container or item to generate a QR label sheet."
        case .encryptedCollectionLocked:
            return "Unlock this protected collection first before generating printable QR labels."
        case .pdfContextCreationFailed:
            return "Unable to initialize the CoreGraphics PDF label renderer."
        }
    }
}

public enum CurioQRLabelSheetRenderer {
    /// Renders a multi-page printable vector + high-DPI QR PDF label sheet (`Data`) for standard Avery / ISO A4 label stocks.
    public static func renderPDFData(
        labels: [CurioQRLabelCardSpec],
        preset: CurioLabelSheetPreset = .avery5163,
        showCutGuides: Bool = true,
        startSlotOffset: Int = 0,
        isCollectionLockedAndUnauthenticated: Bool = false
    ) throws -> Data {
        if isCollectionLockedAndUnauthenticated {
            throw CurioLabelSheetError.encryptedCollectionLocked
        }
        guard !labels.isEmpty else {
            throw CurioLabelSheetError.emptyLabels
        }

        #if canImport(CoreGraphics) && canImport(CoreText)
        let pageDims = preset.pageSizePoints
        var mediaBox = CGRect(x: 0, y: 0, width: pageDims.width, height: pageDims.height)
        let pdfData = NSMutableData()

        guard let consumer = CGDataConsumer(data: pdfData as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw CurioLabelSheetError.pdfContextCreationFailed
        }

        let safeOffset = max(0, startSlotOffset)
        let totalSlots = safeOffset + labels.count
        let perPage = max(1, preset.labelsPerPage)
        let pageCount = Int(ceil(Double(totalSlots) / Double(perPage)))
        let geom = preset.layoutGeometryPoints

        for pageIndex in 0..<pageCount {
            ctx.beginPDFPage(nil)

            for slotOnPage in 0..<perPage {
                let globalSlot = pageIndex * perPage + slotOnPage
                let labelIdx = globalSlot - safeOffset
                guard labelIdx >= 0, labelIdx < labels.count else { continue }

                let row = slotOnPage / preset.columns
                let col = slotOnPage % preset.columns

                let x = geom.marginLeft + Double(col) * geom.horizontalPitch
                // PDF origin is bottom-left; convert from top-left margin:
                let yFromTop = geom.marginTop + Double(row) * geom.verticalPitch
                let y = pageDims.height - yFromTop - geom.labelHeight
                let cellRect = CGRect(x: x, y: y, width: geom.labelWidth, height: geom.labelHeight)

                drawSingleLabel(
                    labels[labelIdx],
                    in: cellRect,
                    preset: preset,
                    showCutGuides: showCutGuides,
                    context: ctx
                )
            }

            ctx.endPDFPage()
        }

        ctx.closePDF()
        return pdfData as Data
        #else
        throw CurioLabelSheetError.pdfContextCreationFailed
        #endif
    }

    #if canImport(CoreGraphics) && canImport(CoreText)
    private static func drawSingleLabel(
        _ spec: CurioQRLabelCardSpec,
        in cellRect: CGRect,
        preset: CurioLabelSheetPreset,
        showCutGuides: Bool,
        context ctx: CGContext
    ) {
        ctx.saveGState()
        defer { ctx.restoreGState() }

        if showCutGuides {
            ctx.saveGState()
            ctx.setStrokeColor(red: 0.80, green: 0.82, blue: 0.85, alpha: 1.0)
            ctx.setLineWidth(0.5)
            ctx.setLineDash(phase: 0, lengths: [3.0, 2.5])
            let insetRect = cellRect.insetBy(dx: 0.5, dy: 0.5)
            let path = CGPath(roundedRect: insetRect, cornerWidth: 4.0, cornerHeight: 4.0, transform: nil)
            ctx.addPath(path)
            ctx.strokePath()
            ctx.restoreGState()
        }

        let pad: CGFloat = preset == .avery5160 ? 6.0 : 10.0
        let contentRect = cellRect.insetBy(dx: pad, dy: pad)
        ctx.clip(to: contentRect)

        let payload = spec.qrPayload.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "curio://open"
            : spec.qrPayload

        if preset == .avery22806Square {
            // Square 2"x2": centered large QR on top, title & code badge below
            let qrSide = min(contentRect.width * 0.66, contentRect.height * 0.66)
            let qrRect = CGRect(
                x: contentRect.midX - qrSide * 0.5,
                y: contentRect.maxY - qrSide,
                width: qrSide,
                height: qrSide
            )
            if let qrImage = BarcodeEngine.renderCGImage(
                payload: payload,
                symbology: .qr,
                qrCorrectionLevel: .medium,
                targetPixelWidth: 480
            ) {
                ctx.interpolationQuality = .none
                ctx.draw(qrImage, in: qrRect)
            }
            let textRect = CGRect(
                x: contentRect.minX,
                y: contentRect.minY,
                width: contentRect.width,
                height: max(14, qrRect.minY - contentRect.minY - 4)
            )
            let header = spec.codeBadge.isEmpty ? spec.title : "[\(spec.codeBadge)] \(spec.title)"
            drawTextBlock(
                lines: [
                    (header, 9.5, true, (0.08, 0.09, 0.11)),
                    (spec.breadcrumbSubtitle, 7.5, false, (0.38, 0.40, 0.44))
                ],
                in: textRect,
                centered: true,
                context: ctx
            )
            return
        }

        // Horizontal QR-left + Text-right layout (Avery 5160, 5163, L7163)
        let qrSide = min(contentRect.height, contentRect.width * 0.36)
        let qrRect = CGRect(
            x: contentRect.minX,
            y: contentRect.midY - qrSide * 0.5,
            width: qrSide,
            height: qrSide
        )
        if let qrImage = BarcodeEngine.renderCGImage(
            payload: payload,
            symbology: .qr,
            qrCorrectionLevel: .medium,
            targetPixelWidth: 480
        ) {
            ctx.interpolationQuality = .none
            ctx.draw(qrImage, in: qrRect)
        }

        let gap: CGFloat = preset == .avery5160 ? 6.0 : 10.0
        let textX = qrRect.maxX + gap
        let textRect = CGRect(
            x: textX,
            y: contentRect.minY,
            width: max(20, contentRect.maxX - textX),
            height: contentRect.height
        )

        var lines: [(String, CGFloat, Bool, (CGFloat, CGFloat, CGFloat))] = []
        let isLargeBox = (preset == .avery5163 || preset == .averyL7163A4)

        if !spec.codeBadge.isEmpty {
            lines.append((spec.codeBadge.uppercased(), isLargeBox ? 9.0 : 7.5, true, (0.82, 0.42, 0.0)))
        }
        lines.append((spec.title, isLargeBox ? 13.0 : 10.0, true, (0.07, 0.08, 0.10)))
        if !spec.breadcrumbSubtitle.isEmpty && spec.breadcrumbSubtitle != spec.title {
            lines.append((spec.breadcrumbSubtitle, isLargeBox ? 9.0 : 7.5, false, (0.34, 0.36, 0.40)))
        }
        if isLargeBox && !spec.contentsSummary.isEmpty {
            lines.append((spec.contentsSummary, 8.5, false, (0.22, 0.24, 0.28)))
        }
        lines.append(("Scan with Camera or Curio", isLargeBox ? 7.5 : 6.5, false, (0.50, 0.53, 0.57)))

        drawTextBlock(lines: lines, in: textRect, centered: false, context: ctx)
    }

    private static func drawTextBlock(
        lines: [(text: String, size: CGFloat, bold: Bool, rgb: (CGFloat, CGFloat, CGFloat))],
        in rect: CGRect,
        centered: Bool,
        context ctx: CGContext
    ) {
        var cursorY = rect.maxY - 2.0
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        for entry in lines {
            let trimmed = entry.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let lineHeight = entry.size * 1.28
            if cursorY - lineHeight < rect.minY - 2.0 {
                break
            }

            let fontName: CFString = (entry.bold ? "Helvetica-Bold" : "Helvetica") as CFString
            let font = CTFontCreateWithName(fontName, entry.size, nil)
            let comps: [CGFloat] = [entry.rgb.0, entry.rgb.1, entry.rgb.2, 1.0]
            let cgColor = CGColor(colorSpace: colorSpace, components: comps) ?? CGColor(gray: 0, alpha: 1)

            let attrs: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): cgColor
            ]
            let attrString = NSAttributedString(string: trimmed, attributes: attrs)
            let fullLine = CTLineCreateWithAttributedString(attrString)
            let truncToken = CTLineCreateWithAttributedString(NSAttributedString(string: "…", attributes: attrs))
            let line = CTLineCreateTruncatedLine(fullLine, Double(rect.width), .end, truncToken) ?? fullLine

            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            var leading: CGFloat = 0
            let lineWidth = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))

            let baselineY = cursorY - ascent
            let drawX = centered ? max(rect.minX, rect.midX - lineWidth * 0.5) : rect.minX

            ctx.textMatrix = .identity
            ctx.textPosition = CGPoint(x: drawX, y: baselineY)
            CTLineDraw(line, ctx)

            cursorY -= (ascent + descent + max(2.0, leading) + 2.0)
        }
    }
    #endif
}
