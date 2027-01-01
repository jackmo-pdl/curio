import CryptoKit
import Foundation

// MARK: - 1. Share Sheet Input Slots & Incoming Content Bundle

/// Distinct input channels extracted from the system Share Sheet that can be mapped to collection fields.
public enum ShareInputSlotKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case title
    case url
    case selectedText
    case text
    case images

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .title: return "Title"
        case .url: return "URL"
        case .selectedText: return "Selected Text"
        case .text: return "Text / Note"
        case .images: return "Images"
        }
    }

    public var defaultNewFieldName: String {
        switch self {
        case .title: return "Title"
        case .url: return "URL"
        case .selectedText: return "Selected Text"
        case .text: return "Notes"
        case .images: return "Image"
        }
    }

    public var symbolName: String {
        switch self {
        case .title: return "textformat"
        case .url: return "link"
        case .selectedText: return "text.quote"
        case .text: return "doc.text"
        case .images: return "photo.on.rectangle.angled"
        }
    }

    public var sortIndex: Int {
        switch self {
        case .title: return 0
        case .url: return 1
        case .selectedText: return 2
        case .text: return 3
        case .images: return 4
        }
    }
}

/// Normalized bundle of shared inputs captured by macOS / iOS Share Extensions.
public struct ShareIncomingInputBundle: Codable, Equatable, Sendable {
    public var title: String
    public var urlString: String
    public var siteName: String
    public var selectedText: String
    public var text: String
    public var imageDatas: [Data]

    public init(
        title: String = "",
        urlString: String = "",
        siteName: String = "",
        selectedText: String = "",
        text: String = "",
        imageDatas: [Data] = []
    ) {
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.urlString = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        self.siteName = siteName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.selectedText = selectedText.trimmingCharacters(in: .whitespacesAndNewlines)
        self.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        self.imageDatas = imageDatas.filter { !$0.isEmpty }
    }

    public func hasContent(for slot: ShareInputSlotKind) -> Bool {
        switch slot {
        case .title:
            return !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .url:
            return !urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .selectedText:
            return !selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .text:
            return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .images:
            return !imageDatas.isEmpty
        }
    }

    public var nonEmptySlots: [ShareInputSlotKind] {
        ShareInputSlotKind.allCases.filter { hasContent(for: $0) }
    }

    public var hasAnyContent: Bool {
        !nonEmptySlots.isEmpty
    }

    public func textValue(for slot: ShareInputSlotKind) -> String {
        switch slot {
        case .title: return title
        case .url: return urlString
        case .selectedText: return selectedText
        case .text: return text
        case .images:
            return imageDatas.count == 1 ? "1 image" : "\(imageDatas.count) images"
        }
    }

    public mutating func setTextValue(_ newValue: String, for slot: ShareInputSlotKind) {
        switch slot {
        case .title: title = newValue
        case .url: urlString = newValue
        case .selectedText: selectedText = newValue
        case .text: text = newValue
        case .images: break
        }
    }

    public var fallbackDisplayTitle: String {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTitle.isEmpty { return trimmedTitle }
        if !siteName.isEmpty { return siteName }
        let domain = WebClipDraftPayload.cleanDomain(from: urlString)
        if !domain.isEmpty { return domain }
        let firstTextLine = (selectedText.isEmpty ? text : selectedText)
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty }) ?? ""
        if !firstTextLine.isEmpty {
            return String(firstTextLine.prefix(72))
        }
        if !imageDatas.isEmpty {
            return imageDatas.count == 1 ? "Shared Photo" : "Shared Photos (\(imageDatas.count))"
        }
        return "Shared Document"
    }
}

// MARK: - 2. Privacy-Filtered Encrypted Share Target Schema Catalog

public struct ShareTargetFieldDescriptor: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var kind: FieldKind
    public var groupItemKind: FieldKind?
    public var isPrimaryTitle: Bool
    public var isSubtitle: Bool
    public var isCoverImage: Bool
    public var sortOrder: Int
    public var selectOptions: [String]

    public init(
        id: UUID,
        name: String,
        kind: FieldKind,
        groupItemKind: FieldKind? = nil,
        isPrimaryTitle: Bool = false,
        isSubtitle: Bool = false,
        isCoverImage: Bool = false,
        sortOrder: Int = 0,
        selectOptions: [String] = []
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.groupItemKind = groupItemKind
        self.isPrimaryTitle = isPrimaryTitle
        self.isSubtitle = isSubtitle
        self.isCoverImage = isCoverImage
        self.sortOrder = sortOrder
        self.selectOptions = selectOptions
    }

    public var effectiveTypeDisplayName: String {
        if kind == .group {
            let itemName = (groupItemKind ?? .text).displayName
            return "Group (\(itemName))"
        }
        return kind.displayName
    }

    /// Returns whether this field can receive values from the given share input slot.
    public func accepts(_ slot: ShareInputSlotKind) -> Bool {
        switch slot {
        case .images:
            return kind == .image || (kind == .group && groupItemKind == .image)
        case .url:
            switch kind {
            case .url, .text, .multilineText, .codeBlock:
                return true
            case .group:
                let inner = groupItemKind ?? .text
                return inner == .url || inner == .text || inner == .multilineText
            default:
                return false
            }
        case .title, .selectedText, .text:
            switch kind {
            case .text, .multilineText, .codeBlock, .barcode, .url, .email, .phone, .address,
                 .select, .multiSelect, .integer, .decimal, .currency, .color:
                return true
            case .group:
                let inner = groupItemKind ?? .text
                return inner == .text || inner == .multilineText || inner == .codeBlock || inner == .barcode || inner == .url
            default:
                return false
            }
        }
    }
}

public struct ShareTargetCollectionDescriptor: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var iconName: String
    public var accentHex: String
    public var sortOrder: Int
    public var fields: [ShareTargetFieldDescriptor]
    public var isAtFreeTierCap: Bool

    public init(
        id: UUID,
        name: String,
        iconName: String = "folder",
        accentHex: String = "#0088FF",
        sortOrder: Int = 0,
        fields: [ShareTargetFieldDescriptor] = [],
        isAtFreeTierCap: Bool = false
    ) {
        self.id = id
        self.name = name
        self.iconName = iconName
        self.accentHex = accentHex
        self.sortOrder = sortOrder
        self.fields = fields
        self.isAtFreeTierCap = isAtFreeTierCap
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, iconName, accentHex, sortOrder, fields, isAtFreeTierCap
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(UUID.self, forKey: .id)
        self.name = try c.decode(String.self, forKey: .name)
        self.iconName = try c.decodeIfPresent(String.self, forKey: .iconName) ?? "folder"
        self.accentHex = try c.decodeIfPresent(String.self, forKey: .accentHex) ?? "#0088FF"
        self.sortOrder = try c.decodeIfPresent(Int.self, forKey: .sortOrder) ?? 0
        self.fields = try c.decodeIfPresent([ShareTargetFieldDescriptor].self, forKey: .fields) ?? []
        self.isAtFreeTierCap = try c.decodeIfPresent(Bool.self, forKey: .isAtFreeTierCap) ?? false
    }

    public func compatibleFields(for slot: ShareInputSlotKind) -> [ShareTargetFieldDescriptor] {
        fields.filter { $0.accepts(slot) }.sorted { $0.sortOrder < $1.sortOrder }
    }
}

public struct ShareTargetNoteContainerDescriptor: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var iconName: String
    public var accentHex: String
    public var isQuickNotesInbox: Bool
    public var sortOrder: Int
    public var isAtFreeTierCap: Bool

    public init(
        id: UUID,
        name: String,
        iconName: String = "note.text",
        accentHex: String = "#FF9500",
        isQuickNotesInbox: Bool = false,
        sortOrder: Int = 0,
        isAtFreeTierCap: Bool = false
    ) {
        self.id = id
        self.name = name
        self.iconName = iconName
        self.accentHex = accentHex
        self.isQuickNotesInbox = isQuickNotesInbox
        self.sortOrder = sortOrder
        self.isAtFreeTierCap = isAtFreeTierCap
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, iconName, accentHex, isQuickNotesInbox, sortOrder, isAtFreeTierCap
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(UUID.self, forKey: .id)
        self.name = try c.decode(String.self, forKey: .name)
        self.iconName = try c.decodeIfPresent(String.self, forKey: .iconName) ?? "note.text"
        self.accentHex = try c.decodeIfPresent(String.self, forKey: .accentHex) ?? "#FF9500"
        self.isQuickNotesInbox = try c.decodeIfPresent(Bool.self, forKey: .isQuickNotesInbox) ?? false
        self.sortOrder = try c.decodeIfPresent(Int.self, forKey: .sortOrder) ?? 0
        self.isAtFreeTierCap = try c.decodeIfPresent(Bool.self, forKey: .isAtFreeTierCap) ?? false
    }
}

public struct ShareTargetExistingNoteDescriptor: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var containerID: UUID
    public var containerName: String
    public var containerIconName: String
    public var title: String
    public var previewSnippet: String
    public var updatedAt: Date

    public init(
        id: UUID,
        containerID: UUID,
        containerName: String,
        containerIconName: String = "note.text",
        title: String,
        previewSnippet: String = "",
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.containerID = containerID
        self.containerName = containerName
        self.containerIconName = containerIconName
        self.title = title
        self.previewSnippet = previewSnippet
        self.updatedAt = updatedAt
    }
}

public struct ShareTargetCatalog: Codable, Hashable, Sendable {
    public var generatedAt: Date
    public var collections: [ShareTargetCollectionDescriptor]
    public var noteContainers: [ShareTargetNoteContainerDescriptor]
    public var existingNotes: [ShareTargetExistingNoteDescriptor]
    public var isWebClipsAtFreeTierCap: Bool
    public var isAtFreeTierCap: Bool

    public init(
        generatedAt: Date = Date(),
        collections: [ShareTargetCollectionDescriptor] = [],
        noteContainers: [ShareTargetNoteContainerDescriptor] = [],
        existingNotes: [ShareTargetExistingNoteDescriptor] = [],
        isWebClipsAtFreeTierCap: Bool = false,
        isAtFreeTierCap: Bool? = nil
    ) {
        self.generatedAt = generatedAt
        self.collections = collections
        self.noteContainers = noteContainers
        self.existingNotes = existingNotes
        self.isWebClipsAtFreeTierCap = isWebClipsAtFreeTierCap
        self.isAtFreeTierCap = isAtFreeTierCap
            ?? (isWebClipsAtFreeTierCap
                || collections.contains(where: \.isAtFreeTierCap)
                || noteContainers.contains(where: \.isAtFreeTierCap))
    }

    private enum CodingKeys: String, CodingKey {
        case generatedAt
        case collections
        case noteContainers
        case existingNotes
        case isWebClipsAtFreeTierCap
        case isAtFreeTierCap
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.generatedAt = try c.decodeIfPresent(Date.self, forKey: .generatedAt) ?? Date()
        let cols = try c.decodeIfPresent([ShareTargetCollectionDescriptor].self, forKey: .collections) ?? []
        let notes = try c.decodeIfPresent([ShareTargetNoteContainerDescriptor].self, forKey: .noteContainers) ?? []
        self.collections = cols
        self.noteContainers = notes
        self.existingNotes = try c.decodeIfPresent([ShareTargetExistingNoteDescriptor].self, forKey: .existingNotes) ?? []
        let webCap = try c.decodeIfPresent(Bool.self, forKey: .isWebClipsAtFreeTierCap) ?? false
        self.isWebClipsAtFreeTierCap = webCap
        self.isAtFreeTierCap = try c.decodeIfPresent(Bool.self, forKey: .isAtFreeTierCap)
            ?? (webCap || cols.contains(where: \.isAtFreeTierCap) || notes.contains(where: \.isAtFreeTierCap))
    }
}

// MARK: - 3. New-Collection Field Blueprint & Smart Auto-Mapper

public struct ShareNewFieldBlueprint: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var slot: ShareInputSlotKind
    public var fieldName: String
    public var kind: FieldKind
    public var groupItemKind: FieldKind?
    public var isPrimaryTitle: Bool
    public var isSubtitle: Bool
    public var isCoverImage: Bool
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        slot: ShareInputSlotKind,
        fieldName: String,
        kind: FieldKind,
        groupItemKind: FieldKind? = nil,
        isPrimaryTitle: Bool = false,
        isSubtitle: Bool = false,
        isCoverImage: Bool = false,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.slot = slot
        self.fieldName = fieldName
        self.kind = kind
        self.groupItemKind = groupItemKind
        self.isPrimaryTitle = isPrimaryTitle
        self.isSubtitle = isSubtitle
        self.isCoverImage = isCoverImage
        self.isEnabled = isEnabled
    }
}

public enum ShareFieldAutoMapper {
    /// Proposes smart, collision-aware `[ShareInputSlotKind: FieldID]` mappings for an existing collection.
    public static func proposeMappings(
        inputs: ShareIncomingInputBundle,
        for collection: ShareTargetCollectionDescriptor
    ) -> [ShareInputSlotKind: UUID] {
        var mapping: [ShareInputSlotKind: UUID] = [:]
        var claimedSingleValueFieldIDs = Set<UUID>()
        let sortedFields = collection.fields.sorted { $0.sortOrder < $1.sortOrder }

        func nameMatches(_ field: ShareTargetFieldDescriptor, keywords: [String]) -> Bool {
            let lower = field.name.lowercased()
            return keywords.contains { lower.contains($0) }
        }

        // 1. Title -> Primary Title field (always mapped if a primary title exists and either title or fallback title exists)
        let primaryTitleField = sortedFields.first(where: \.isPrimaryTitle)
            ?? sortedFields.first(where: { $0.kind == .text && nameMatches($0, keywords: ["title", "name", "subject", "headline", "topic", "item"]) })
            ?? sortedFields.first(where: { $0.kind == .text })

        if inputs.hasContent(for: .title), let tf = primaryTitleField, tf.accepts(.title) {
            mapping[.title] = tf.id
            claimedSingleValueFieldIDs.insert(tf.id)
        }

        // 2. Images -> Image or Group(Image) field
        if inputs.hasContent(for: .images) {
            let imageCandidates = sortedFields.filter { $0.accepts(.images) }
            let chosenImageField: ShareTargetFieldDescriptor?
            if inputs.imageDatas.count > 1 {
                chosenImageField = imageCandidates.first(where: { $0.kind == .group && $0.groupItemKind == .image })
                    ?? imageCandidates.first(where: \.isCoverImage)
                    ?? imageCandidates.first
            } else {
                chosenImageField = imageCandidates.first(where: \.isCoverImage)
                    ?? imageCandidates.first(where: { $0.kind == .image && nameMatches($0, keywords: ["image", "photo", "cover", "preview", "poster", "thumbnail", "attachment"]) })
                    ?? imageCandidates.first(where: { $0.kind == .image })
                    ?? imageCandidates.first
            }
            if let chosenImageField {
                mapping[.images] = chosenImageField.id
                claimedSingleValueFieldIDs.insert(chosenImageField.id)
            }
        }

        // 3. URL -> Dedicated `.url` field, `.group(.url)`, URL-named `.text` field, or `.multilineText` notes fallback
        if inputs.hasContent(for: .url) {
            let urlField = sortedFields.first(where: { $0.kind == .url && nameMatches($0, keywords: ["url", "link", "web", "site", "source", "page"]) })
                ?? sortedFields.first(where: { $0.kind == .url })
                ?? sortedFields.first(where: { $0.kind == .group && $0.groupItemKind == .url })
                ?? sortedFields.first(where: {
                    $0.kind == .text
                        && !claimedSingleValueFieldIDs.contains($0.id)
                        && !$0.isPrimaryTitle
                        && nameMatches($0, keywords: ["url", "link", "website", "source"])
                })
                ?? sortedFields.first(where: { $0.kind == .multilineText && nameMatches($0, keywords: ["note", "body", "content", "description", "detail", "link"]) })
                ?? sortedFields.first(where: { $0.kind == .multilineText })

            if let urlField, urlField.accepts(.url) {
                mapping[.url] = urlField.id
                if urlField.kind != .multilineText {
                    claimedSingleValueFieldIDs.insert(urlField.id)
                }
            }
        }

        // 4. Selected Text -> Quote/Excerpt/Highlight `.multilineText` (or unclaimed `.multilineText` / `.codeBlock` / `.text`)
        if inputs.hasContent(for: .selectedText) {
            let quoteKeywords = ["quote", "excerpt", "highlight", "selected", "passage", "clip", "snippet"]
            let selectedField = sortedFields.first(where: {
                ($0.kind == .multilineText || $0.kind == .text)
                    && !claimedSingleValueFieldIDs.contains($0.id)
                    && !$0.isPrimaryTitle
                    && nameMatches($0, keywords: quoteKeywords)
            })
            ?? sortedFields.first(where: {
                $0.kind == .multilineText && !claimedSingleValueFieldIDs.contains($0.id)
            })
            ?? sortedFields.first(where: { $0.kind == .multilineText })
            ?? sortedFields.first(where: {
                $0.kind == .codeBlock && !claimedSingleValueFieldIDs.contains($0.id)
            })
            ?? sortedFields.first(where: {
                $0.kind == .text && !claimedSingleValueFieldIDs.contains($0.id) && !$0.isPrimaryTitle
            })

            if let selectedField, selectedField.accepts(.selectedText) {
                mapping[.selectedText] = selectedField.id
                // Reserve this field so `.text` prefers a distinct Notes field when the collection has both Excerpt and Notes
                claimedSingleValueFieldIDs.insert(selectedField.id)
            }
        }

        // 5. Text / Note -> Notes/Body/Description `.multilineText` (can share a `.multilineText` field if only one exists!)
        if inputs.hasContent(for: .text) {
            let noteKeywords = ["note", "body", "content", "text", "description", "summary", "detail", "comment"]
            let textField = sortedFields.first(where: {
                $0.kind == .multilineText
                    && !claimedSingleValueFieldIDs.contains($0.id)
                    && nameMatches($0, keywords: noteKeywords)
            })
            ?? sortedFields.first(where: {
                $0.kind == .multilineText && !claimedSingleValueFieldIDs.contains($0.id)
            })
            ?? sortedFields.first(where: {
                $0.kind == .multilineText && nameMatches($0, keywords: noteKeywords)
            })
            ?? sortedFields.first(where: { $0.kind == .multilineText })
            ?? sortedFields.first(where: {
                $0.kind == .text && !claimedSingleValueFieldIDs.contains($0.id) && !$0.isPrimaryTitle
            })
            ?? sortedFields.first(where: {
                $0.kind == .text && !claimedSingleValueFieldIDs.contains($0.id)
            })

            if let textField, textField.accepts(.text) {
                mapping[.text] = textField.id
                claimedSingleValueFieldIDs.insert(textField.id)
            }
        }

        // Fallback: if no explicit `.title` was shared, ensure primary title still gets populated when there's a primary title field
        // and no text slot claimed it yet.
        if mapping[.title] == nil,
           let tf = primaryTitleField,
           !claimedSingleValueFieldIDs.contains(tf.id),
           inputs.hasAnyContent {
            mapping[.title] = tf.id
        }

        return mapping
    }

    /// Proposes tailored fields for creating a brand-new collection directly from the Share Sheet.
    public static func proposeNewCollectionFields(for inputs: ShareIncomingInputBundle) -> [ShareNewFieldBlueprint] {
        var blueprints: [ShareNewFieldBlueprint] = [
            ShareNewFieldBlueprint(
                slot: .title,
                fieldName: "Title",
                kind: .text,
                isPrimaryTitle: true,
                isEnabled: true
            )
        ]

        if inputs.hasContent(for: .url) {
            blueprints.append(
                ShareNewFieldBlueprint(
                    slot: .url,
                    fieldName: "URL",
                    kind: .url,
                    isSubtitle: true,
                    isEnabled: true
                )
            )
        }

        if inputs.hasContent(for: .selectedText) {
            blueprints.append(
                ShareNewFieldBlueprint(
                    slot: .selectedText,
                    fieldName: "Selected Text",
                    kind: .multilineText,
                    isEnabled: true
                )
            )
        }

        // Always include Notes so any shared text or user-typed note maps cleanly
        if inputs.hasContent(for: .text) || (!inputs.hasContent(for: .selectedText) && !inputs.hasContent(for: .images)) {
            blueprints.append(
                ShareNewFieldBlueprint(
                    slot: .text,
                    fieldName: "Notes",
                    kind: .multilineText,
                    isEnabled: inputs.hasContent(for: .text)
                )
            )
        }

        if inputs.hasContent(for: .images) {
            if inputs.imageDatas.count > 1 {
                blueprints.append(
                    ShareNewFieldBlueprint(
                        slot: .images,
                        fieldName: "Photos",
                        kind: .group,
                        groupItemKind: .image,
                        isEnabled: true
                    )
                )
            } else {
                blueprints.append(
                    ShareNewFieldBlueprint(
                        slot: .images,
                        fieldName: "Image",
                        kind: .image,
                        isCoverImage: true,
                        isEnabled: true
                    )
                )
            }
        }

        return blueprints
    }
}

// MARK: - 4. Encrypted Share Document Spool Payload

public enum ShareDocumentTargetDestination: Codable, Equatable, Sendable {
    case existingCollection(collectionID: UUID, slotToFieldID: [ShareInputSlotKind: UUID])
    case newCollection(name: String, iconName: String, accentHex: String, fields: [ShareNewFieldBlueprint])
}

public struct ShareDocumentDraftPayload: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var destination: ShareDocumentTargetDestination
    public var inputs: ShareIncomingInputBundle
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        destination: ShareDocumentTargetDestination,
        inputs: ShareIncomingInputBundle,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.destination = destination
        self.inputs = inputs
        self.createdAt = createdAt
    }
}

public struct ShareCSVImportDraftPayload: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var suggestedName: String
    public var csvData: Data
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        suggestedName: String,
        csvData: Data,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.suggestedName = suggestedName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.csvData = csvData
        self.createdAt = createdAt
    }
}

public struct ShareDocumentIngestionOutcome: Sendable {
    public let document: DocumentRecord
    public let collection: CollectionSchema
    public let createdNewCollection: Bool

    public init(document: DocumentRecord, collection: CollectionSchema, createdNewCollection: Bool) {
        self.document = document
        self.collection = collection
        self.createdNewCollection = createdNewCollection
    }
}

// MARK: - 5. AES-256-GCM App Group Catalog & Document Queue (`WebClipSpoolQueue`)

private struct SealedShareCatalogEnvelope: Codable, Sendable {
    var version: Int
    var updatedAt: Date
    var combinedSealData: Data
}

private struct SealedShareDocumentEnvelope: Codable, Sendable {
    var version: Int
    var draftID: UUID
    var createdAt: Date
    var combinedSealData: Data
}

private struct BinaryCSVSpoolHeaderMetadata: Codable, Sendable {
    var id: UUID
    var suggestedName: String
    var createdAt: Date
}

private struct BinaryDocSpoolHeaderMetadata: Codable, Sendable {
    var id: UUID
    var destination: ShareDocumentTargetDestination
    var title: String
    var urlString: String
    var siteName: String
    var selectedText: String
    var text: String
    var createdAt: Date
}

extension WebClipSpoolQueue {
    internal static let shareCatalogFileName = "curio_share_catalog_v1.sealed"
    private static let shareDocumentSubdirectory = "PendingShareDocuments"
    private static let shareCSVSubdirectory = "PendingShareSpreadsheets"
    private static let catalogAAD = Data("curio.share.catalog.v1".utf8)
    private static let binaryDocMagic = Data("CDOC2\0".utf8)
    private static let binaryCSVMagic = Data("CCSV2\0".utf8)

    private static func documentAADBytes(for draftID: UUID) -> Data {
        Data("curio.sharedoc.v1.\(draftID.uuidString)".utf8)
    }

    private static func csvAADBytes(for draftID: UUID) -> Data {
        Data("curio.sharecsv.v1.\(draftID.uuidString)".utf8)
    }

    /// Encrypts and writes the privacy-filtered unlocked collection/field catalog into the App Group bridge.
    /// Enforces `SEC-01` fail-closed redaction whenever Full-App Biometric Lock (`isAppLockEnabled`) is active in the shared container.
    public func syncShareTargetCatalog(_ catalog: ShareTargetCatalog) {
        lock.lock()
        defer { lock.unlock() }
        guard let baseDir = resolvedContainerDirectory() else { return }
        let fileURL = baseDir.appendingPathComponent(Self.shareCatalogFileName)
        let effectiveCatalog: ShareTargetCatalog
        if isAppLockEnabledInSharedContainerUnlocked(in: baseDir) {
            securelyRemoveFile(at: fileURL)
            effectiveCatalog = ShareTargetCatalog(
                generatedAt: catalog.generatedAt,
                collections: [],
                noteContainers: [],
                existingNotes: []
            )
        } else {
            effectiveCatalog = catalog
        }
        do {
            try FileManager.default.createDirectory(at: baseDir, withIntermediateDirectories: true)
            let key = try resolveOrCreateSpoolKey(in: baseDir)
            let plaintext = try JSONEncoder().encode(effectiveCatalog)
            let sealedBox = try AES.GCM.seal(plaintext, using: key, authenticating: Self.catalogAAD)
            guard let combined = sealedBox.combined else { return }
            let envelope = SealedShareCatalogEnvelope(
                version: 1,
                updatedAt: effectiveCatalog.generatedAt,
                combinedSealData: combined
            )
            let encoded = try JSONEncoder().encode(envelope)
            try writeProtectedFile(encoded, to: fileURL)
        } catch {
            // Unentitled test or sandboxed environment; safely ignored.
        }
    }

    /// Decrypts and loads the unlocked collection/field catalog inside the Share Extension.
    /// Fails closed to an empty catalog whenever Full-App Biometric Lock (`isAppLockEnabled`) is active (`SEC-01`).
    public func loadShareTargetCatalog() -> ShareTargetCatalog? {
        lock.lock()
        defer { lock.unlock() }
        guard let baseDir = resolvedContainerDirectory() else { return nil }
        if isAppLockEnabledInSharedContainerUnlocked(in: baseDir) {
            return ShareTargetCatalog(collections: [], noteContainers: [], existingNotes: [])
        }
        let fileURL = baseDir.appendingPathComponent(Self.shareCatalogFileName)
        guard let rawData = try? Data(contentsOf: fileURL),
              let envelope = try? JSONDecoder().decode(SealedShareCatalogEnvelope.self, from: rawData),
              envelope.version == 1,
              let key = try? resolveOrCreateSpoolKey(in: baseDir),
              let sealedBox = try? AES.GCM.SealedBox(combined: envelope.combinedSealData),
              let plaintext = openSealedBoxWithCandidates(
                  sealedBox,
                  authenticating: Self.catalogAAD,
                  candidateKeys: candidateDecryptionKeys(primaryKey: key, in: baseDir)
              ),
              let catalog = try? JSONDecoder().decode(ShareTargetCatalog.self, from: plaintext) else {
            return nil
        }
        return catalog
    }

    /// Encrypts and writes a `ShareDocumentDraftPayload` into the App Group spool (`AES-256-GCM` + authenticated AAD)
    /// using compact binary v2 framing (zero Base64 amplification for shared image attachments).
    public func enqueueDocumentDraft(_ draft: ShareDocumentDraftPayload) throws {
        lock.lock()
        defer { lock.unlock() }

        guard let baseDir = resolvedContainerDirectory() else {
            throw CurioSecurityError.encryptionFailed
        }
        let spoolDir = baseDir.appendingPathComponent(Self.shareDocumentSubdirectory, isDirectory: true)
        try FileManager.default.createDirectory(at: spoolDir, withIntermediateDirectories: true)

        let key = try resolveOrCreateSpoolKey(in: baseDir)
        let meta = BinaryDocSpoolHeaderMetadata(
            id: draft.id,
            destination: draft.destination,
            title: draft.inputs.title,
            urlString: draft.inputs.urlString,
            siteName: draft.inputs.siteName,
            selectedText: draft.inputs.selectedText,
            text: draft.inputs.text,
            createdAt: draft.createdAt
        )
        let metaJSON = try JSONEncoder().encode(meta)
        let imagesTotalBytes = draft.inputs.imageDatas.reduce(0) { $0 + 4 + $1.count }
        var framedPlaintext = Data(capacity: 8 + metaJSON.count + imagesTotalBytes)
        Self.appendBigEndianUInt32(UInt32(metaJSON.count), to: &framedPlaintext)
        framedPlaintext.append(metaJSON)
        Self.appendBigEndianUInt32(UInt32(draft.inputs.imageDatas.count), to: &framedPlaintext)
        for img in draft.inputs.imageDatas {
            Self.appendBigEndianUInt32(UInt32(img.count), to: &framedPlaintext)
            framedPlaintext.append(img)
        }

        let aad = Self.documentAADBytes(for: draft.id)
        let sealedBox = try AES.GCM.seal(framedPlaintext, using: key, authenticating: aad)
        guard let combined = sealedBox.combined else {
            throw CurioSecurityError.encryptionFailed
        }

        var binaryEnvelope = Data(capacity: Self.binaryDocMagic.count + 16 + combined.count)
        binaryEnvelope.append(Self.binaryDocMagic)
        withUnsafeBytes(of: draft.id.uuid) { binaryEnvelope.append(contentsOf: $0) }
        binaryEnvelope.append(combined)

        let fileURL = spoolDir.appendingPathComponent("doc-\(draft.id.uuidString).curiodoctask")
        try writeProtectedFile(binaryEnvelope, to: fileURL)
        WebClipDarwinNotifier.postClipQueued()
    }

    /// Non-destructively decrypts and inspects all spooled Share Sheet document drafts (supporting binary v2 & legacy JSON v1).
    public func peekDocumentDrafts() throws -> [SpooledDraftEntry<ShareDocumentDraftPayload>] {
        lock.lock()
        defer { lock.unlock() }

        guard let baseDir = resolvedContainerDirectory() else { return [] }
        let spoolDir = baseDir.appendingPathComponent(Self.shareDocumentSubdirectory, isDirectory: true)
        guard FileManager.default.fileExists(atPath: spoolDir.path) else { return [] }

        let files = (try? FileManager.default.contentsOfDirectory(
            at: spoolDir,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]
        ))?.filter { $0.pathExtension == "curiodoctask" } ?? []

        guard !files.isEmpty else { return [] }
        let key = try resolveOrCreateSpoolKey(in: baseDir)
        let candidateKeys = candidateDecryptionKeys(primaryKey: key, in: baseDir)

        var entries: [SpooledDraftEntry<ShareDocumentDraftPayload>] = []
        for fileURL in files {
            // Do NOT delete fileURL if Data(contentsOf:) fails transiently under iOS file-protection lock!
            guard let rawData = try? Data(contentsOf: fileURL) else {
                continue
            }
            var matchedV2: ShareDocumentDraftPayload?
            for candidateKey in candidateKeys {
                if let decodedV2 = Self.decodeBinaryDocumentEnvelope(rawData, using: candidateKey) {
                    matchedV2 = decodedV2
                    break
                }
            }
            if let decodedV2 = matchedV2 {
                entries.append(SpooledDraftEntry(fileURL: fileURL, payload: decodedV2))
                continue
            }
            guard let envelope = try? JSONDecoder().decode(SealedShareDocumentEnvelope.self, from: rawData),
                  envelope.version == 1 else {
                quarantineCorruptedSpoolFile(at: fileURL, in: baseDir, reason: "Malformed SealedShareDocumentEnvelope")
                continue
            }

            let aad = Self.documentAADBytes(for: envelope.draftID)
            if let sealedBox = try? AES.GCM.SealedBox(combined: envelope.combinedSealData),
               let plaintext = openSealedBoxWithCandidates(sealedBox, authenticating: aad, candidateKeys: candidateKeys),
               let draft = try? JSONDecoder().decode(ShareDocumentDraftPayload.self, from: plaintext),
               draft.id == envelope.draftID {
                entries.append(SpooledDraftEntry(fileURL: fileURL, payload: draft))
            } else {
                quarantineCorruptedSpoolFile(at: fileURL, in: baseDir, reason: "ShareDocumentDraftPayload AES-GCM mismatch")
            }
        }

        entries.sort { $0.payload.createdAt < $1.payload.createdAt }
        return entries
    }

    /// Decrypts, returns, and zero-wipes all spooled Share Sheet document drafts in chronological order.
    public func dequeueAllDocumentDrafts() throws -> [ShareDocumentDraftPayload] {
        let entries = try peekDocumentDrafts()
        for entry in entries {
            acknowledgeProcessedSpoolFile(at: entry.fileURL)
        }
        return entries.map(\.payload)
    }

    /// Encrypts and queues a shared CSV/TSV spreadsheet file using compact binary v2 AES-256-GCM framing
    /// (~1.00x raw CSV size on disk with zero nested Base64-in-JSON memory amplification).
    public func enqueueCSVImportDraft(_ draft: ShareCSVImportDraftPayload) throws {
        lock.lock()
        defer { lock.unlock() }

        guard let baseDir = resolvedContainerDirectory() else {
            throw CurioSecurityError.encryptionFailed
        }
        let spoolDir = baseDir.appendingPathComponent(Self.shareCSVSubdirectory, isDirectory: true)
        try FileManager.default.createDirectory(at: spoolDir, withIntermediateDirectories: true)

        let key = try resolveOrCreateSpoolKey(in: baseDir)
        let meta = BinaryCSVSpoolHeaderMetadata(
            id: draft.id,
            suggestedName: draft.suggestedName,
            createdAt: draft.createdAt
        )
        let metaJSON = try JSONEncoder().encode(meta)
        var framedPlaintext = Data(capacity: 4 + metaJSON.count + draft.csvData.count)
        Self.appendBigEndianUInt32(UInt32(metaJSON.count), to: &framedPlaintext)
        framedPlaintext.append(metaJSON)
        framedPlaintext.append(draft.csvData)

        let aad = Self.csvAADBytes(for: draft.id)
        let sealedBox = try AES.GCM.seal(framedPlaintext, using: key, authenticating: aad)
        guard let combined = sealedBox.combined else {
            throw CurioSecurityError.encryptionFailed
        }

        var binaryEnvelope = Data(capacity: Self.binaryCSVMagic.count + 16 + combined.count)
        binaryEnvelope.append(Self.binaryCSVMagic)
        withUnsafeBytes(of: draft.id.uuid) { binaryEnvelope.append(contentsOf: $0) }
        binaryEnvelope.append(combined)

        let fileURL = spoolDir.appendingPathComponent("csv-\(draft.id.uuidString).curiocsvtask")
        try writeProtectedFile(binaryEnvelope, to: fileURL)
        WebClipDarwinNotifier.postClipQueued()
    }

    /// Non-destructively decrypts and inspects all spooled spreadsheet import drafts (supporting binary v2 & legacy JSON v1).
    public func peekCSVImportDrafts() throws -> [SpooledDraftEntry<ShareCSVImportDraftPayload>] {
        lock.lock()
        defer { lock.unlock() }

        guard let baseDir = resolvedContainerDirectory() else { return [] }
        let spoolDir = baseDir.appendingPathComponent(Self.shareCSVSubdirectory, isDirectory: true)
        guard FileManager.default.fileExists(atPath: spoolDir.path) else { return [] }

        let files = (try? FileManager.default.contentsOfDirectory(
            at: spoolDir,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]
        ))?.filter { $0.pathExtension == "curiocsvtask" } ?? []

        guard !files.isEmpty else { return [] }
        let key = try resolveOrCreateSpoolKey(in: baseDir)
        let candidateKeys = candidateDecryptionKeys(primaryKey: key, in: baseDir)

        var entries: [SpooledDraftEntry<ShareCSVImportDraftPayload>] = []
        for fileURL in files {
            guard let rawData = try? Data(contentsOf: fileURL) else {
                continue
            }
            var matchedV2: ShareCSVImportDraftPayload?
            for candidateKey in candidateKeys {
                if let decodedV2 = Self.decodeBinaryCSVEnvelope(rawData, using: candidateKey) {
                    matchedV2 = decodedV2
                    break
                }
            }
            if let decodedV2 = matchedV2 {
                entries.append(SpooledDraftEntry(fileURL: fileURL, payload: decodedV2))
                continue
            }
            guard let envelope = try? JSONDecoder().decode(SealedShareDocumentEnvelope.self, from: rawData),
                  envelope.version == 1 else {
                quarantineCorruptedSpoolFile(at: fileURL, in: baseDir, reason: "Malformed CSV SealedShareDocumentEnvelope")
                continue
            }
            let aad = Self.csvAADBytes(for: envelope.draftID)
            if let sealedBox = try? AES.GCM.SealedBox(combined: envelope.combinedSealData),
               let plaintext = openSealedBoxWithCandidates(sealedBox, authenticating: aad, candidateKeys: candidateKeys),
               let draft = try? JSONDecoder().decode(ShareCSVImportDraftPayload.self, from: plaintext),
               draft.id == envelope.draftID {
                entries.append(SpooledDraftEntry(fileURL: fileURL, payload: draft))
            } else {
                quarantineCorruptedSpoolFile(at: fileURL, in: baseDir, reason: "ShareCSVImportDraftPayload AES-GCM mismatch")
            }
        }

        entries.sort { $0.payload.createdAt < $1.payload.createdAt }
        return entries
    }

    /// Decrypts, returns, and zero-wipes all spooled spreadsheet import drafts in chronological order.
    public func dequeueAllCSVImportDrafts() throws -> [ShareCSVImportDraftPayload] {
        let entries = try peekCSVImportDrafts()
        for entry in entries {
            acknowledgeProcessedSpoolFile(at: entry.fileURL)
        }
        return entries.map(\.payload)
    }

    private static func appendBigEndianUInt32(_ value: UInt32, to data: inout Data) {
        let be = value.bigEndian
        withUnsafeBytes(of: be) { data.append(contentsOf: $0) }
    }

    private static func readBigEndianUInt32(from data: Data, at offset: Int) -> Int? {
        guard offset >= 0, offset + 4 <= data.count else { return nil }
        var raw: UInt32 = 0
        _ = withUnsafeMutableBytes(of: &raw) { dst in
            data.copyBytes(to: dst, from: (data.startIndex + offset)..<(data.startIndex + offset + 4))
        }
        return Int(UInt32(bigEndian: raw))
    }

    private static func readUUID(from data: Data, at offset: Int) -> UUID? {
        guard offset >= 0, offset + 16 <= data.count else { return nil }
        var uuidBytes: uuid_t = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
        _ = withUnsafeMutableBytes(of: &uuidBytes) { dst in
            data.copyBytes(to: dst, from: (data.startIndex + offset)..<(data.startIndex + offset + 16))
        }
        return UUID(uuid: uuidBytes)
    }

    private static func decodeBinaryCSVEnvelope(_ rawData: Data, using key: SymmetricKey) -> ShareCSVImportDraftPayload? {
        let headerLen = binaryCSVMagic.count + 16
        guard rawData.count > headerLen + 28,
              rawData.prefix(binaryCSVMagic.count) == binaryCSVMagic,
              let draftID = readUUID(from: rawData, at: binaryCSVMagic.count) else {
            return nil
        }
        let combined = rawData.subdata(in: (rawData.startIndex + headerLen)..<rawData.endIndex)
        let aad = csvAADBytes(for: draftID)
        guard let box = try? AES.GCM.SealedBox(combined: combined),
              let clear = try? AES.GCM.open(box, using: key, authenticating: aad),
              let metaLen = readBigEndianUInt32(from: clear, at: 0),
              metaLen > 0,
              4 + metaLen <= clear.count else {
            return nil
        }
        let metaData = clear.subdata(in: 4..<(4 + metaLen))
        guard let meta = try? JSONDecoder().decode(BinaryCSVSpoolHeaderMetadata.self, from: metaData),
              meta.id == draftID else {
            return nil
        }
        let csvBytes = clear.subdata(in: (4 + metaLen)..<clear.count)
        return ShareCSVImportDraftPayload(
            id: meta.id,
            suggestedName: meta.suggestedName,
            csvData: csvBytes,
            createdAt: meta.createdAt
        )
    }

    private static func decodeBinaryDocumentEnvelope(_ rawData: Data, using key: SymmetricKey) -> ShareDocumentDraftPayload? {
        let headerLen = binaryDocMagic.count + 16
        guard rawData.count > headerLen + 28,
              rawData.prefix(binaryDocMagic.count) == binaryDocMagic,
              let draftID = readUUID(from: rawData, at: binaryDocMagic.count) else {
            return nil
        }
        let combined = rawData.subdata(in: (rawData.startIndex + headerLen)..<rawData.endIndex)
        let aad = documentAADBytes(for: draftID)
        guard let box = try? AES.GCM.SealedBox(combined: combined),
              let clear = try? AES.GCM.open(box, using: key, authenticating: aad),
              let metaLen = readBigEndianUInt32(from: clear, at: 0),
              metaLen > 0,
              8 + metaLen <= clear.count else {
            return nil
        }
        let metaData = clear.subdata(in: 4..<(4 + metaLen))
        guard let meta = try? JSONDecoder().decode(BinaryDocSpoolHeaderMetadata.self, from: metaData),
              meta.id == draftID else {
            return nil
        }
        var cursor = 4 + metaLen
        guard let imgCount = readBigEndianUInt32(from: clear, at: cursor), imgCount >= 0, imgCount <= 64 else {
            return nil
        }
        cursor += 4
        var images: [Data] = []
        images.reserveCapacity(imgCount)
        for _ in 0..<imgCount {
            guard let imgLen = readBigEndianUInt32(from: clear, at: cursor),
                  imgLen >= 0,
                  cursor + 4 + imgLen <= clear.count else {
                return nil
            }
            cursor += 4
            images.append(clear.subdata(in: cursor..<(cursor + imgLen)))
            cursor += imgLen
        }
        guard cursor == clear.count else { return nil }
        let inputs = ShareIncomingInputBundle(
            title: meta.title,
            urlString: meta.urlString,
            siteName: meta.siteName,
            selectedText: meta.selectedText,
            text: meta.text,
            imageDatas: images
        )
        return ShareDocumentDraftPayload(
            id: meta.id,
            destination: meta.destination,
            inputs: inputs,
            createdAt: meta.createdAt
        )
    }
}

// MARK: - 6. `CurioVaultSessionStore` Catalog Export & Document Draft Ingestion

extension CurioVaultSessionStore {
    /// Builds an unlocked, secret-free schema catalog for the Share Extension's `Add Document` picker and field mapper.
    /// Redacts the entire catalog whenever Full-App Biometric Lock (`isAppLockEnabled` / `isAppLocked`) is active (`SEC-01`).
    public func buildShareTargetCatalog(
        now: Date = Date(),
        policy: CurioPrivacyPolicy? = nil
    ) -> ShareTargetCatalog {
        let resolvedPolicy = policy ?? privacyPolicy
        if isAppLocked || resolvedPolicy.effectiveIsAppLockEnabled {
            return ShareTargetCatalog(
                generatedAt: now,
                collections: [],
                noteContainers: [],
                existingNotes: []
            )
        }
        let picklistsByID = Dictionary(uniqueKeysWithValues: picklists.map { ($0.id, $0) })
        var descriptors: [ShareTargetCollectionDescriptor] = []

        let eligibleCollections = collections
            .filter { col in
                !col.isLocked
                    && col.containerKind == .collection
                    && col.effectiveShortcutsPolicy != .disabled
            }
            .sorted { $0.sortOrder < $1.sortOrder }

        for col in eligibleCollections {
            let colFields = (fieldsByCollection[col.id] ?? [])
                .filter { field in
                    switch field.kind {
                    case .secret, .formula, .summary, .inverseRelationship, .documentReference, .documents:
                        return false
                    case .group:
                        let inner = field.configuration.groupItemKind ?? .text
                        return inner != .secret && !inner.isComputed
                    default:
                        return true
                    }
                }
                .sorted { $0.sortOrder < $1.sortOrder }

            let fieldDescriptors: [ShareTargetFieldDescriptor] = colFields.map { field in
                let options: [String] = {
                    if let sharedID = field.configuration.sharedPicklistID,
                       let sharedList = picklistsByID[sharedID] {
                        return sharedList.options.sorted { $0.sortOrder < $1.sortOrder }.map(\.name)
                    }
                    return field.configuration.inlineOptions.sorted { $0.sortOrder < $1.sortOrder }.map(\.name)
                }()
                return ShareTargetFieldDescriptor(
                    id: field.id,
                    name: field.name,
                    kind: field.kind,
                    groupItemKind: field.kind == .group ? (field.configuration.groupItemKind ?? .text) : nil,
                    isPrimaryTitle: field.isPrimaryTitle,
                    isSubtitle: field.isSubtitle,
                    isCoverImage: field.isCoverImage,
                    sortOrder: field.sortOrder,
                    selectOptions: options
                )
            }

            let colAtCap: Bool = {
                guard let delegate = hostDelegate else { return false }
                return !delegate.vaultSessionCanInsertDocuments(
                    currentCountInCollection: totalDocumentCount(in: col.id),
                    adding: 1
                )
            }()

            descriptors.append(
                ShareTargetCollectionDescriptor(
                    id: col.id,
                    name: col.name,
                    iconName: col.iconName,
                    accentHex: col.accentHex,
                    sortOrder: col.sortOrder,
                    fields: fieldDescriptors,
                    isAtFreeTierCap: colAtCap
                )
            )
        }

        let noteCatalog = buildShareTargetNoteCatalogEntries()
        let webClipsCapped: Bool = {
            guard let delegate = hostDelegate, let wc = webClipsCollection else { return false }
            return !delegate.vaultSessionCanInsertDocuments(
                currentCountInCollection: totalDocumentCount(in: wc.id),
                adding: 1
            )
        }()
        return ShareTargetCatalog(
            generatedAt: now,
            collections: descriptors,
            noteContainers: noteCatalog.containers,
            existingNotes: noteCatalog.existingNotes,
            isWebClipsAtFreeTierCap: webClipsCapped
        )
    }

    /// Encrypts and mirrors the latest unlocked schema catalog into the App Group spool directory.
    public func syncShareTargetCatalogToSpool(queue: WebClipSpoolQueue = .shared) {
        let catalog = buildShareTargetCatalog()
        queue.syncShareTargetCatalog(catalog)
    }

    /// Ingests a single `ShareDocumentDraftPayload` into an existing unlocked collection or a newly created collection.
    @discardableResult
    public func ingestShareDocumentDraft(
        _ draft: ShareDocumentDraftPayload,
        scheduleSync: Bool = true,
        notifyFreeTierDelegate: Bool = true
    ) throws -> ShareDocumentIngestionOutcome {
        let targetCollection: CollectionSchema
        let slotToFieldID: [ShareInputSlotKind: UUID]
        let createdNewCollection: Bool

        switch draft.destination {
        case .existingCollection(let collectionID, let requestedMap):
            if let existing = collections.first(where: { $0.id == collectionID }),
               !existing.isLocked,
               existing.containerKind == .collection,
               existing.effectiveShortcutsPolicy != .disabled {
                if documentsByID[draft.id] == nil {
                    let currentCount = totalDocumentCount(in: existing.id)
                    if let delegate = hostDelegate,
                       !delegate.vaultSessionCanInsertDocuments(currentCountInCollection: currentCount, adding: 1) {
                        if notifyFreeTierDelegate {
                            delegate.vaultSessionDidHitFreeTierLimit()
                        }
                        throw NSError(
                            domain: "CurioStore",
                            code: 402,
                            userInfo: [NSLocalizedDescriptionKey: "Free Tier document limit reached for \"\(existing.name)\". Unlock Curio Pro for unlimited documents."]
                        )
                    }
                }
                targetCollection = existing
                slotToFieldID = requestedMap
                createdNewCollection = false
            } else {
                // Target collection was locked, disabled for external ingestion, or deleted after opening the Share Sheet; safely create a fallback collection.
                let fallbackResult = try createShareTargetCollection(
                    name: "Shared Items",
                    iconName: "tray.and.arrow.down.fill",
                    accentHex: "#0088FF",
                    blueprints: ShareFieldAutoMapper.proposeNewCollectionFields(for: draft.inputs)
                )
                targetCollection = fallbackResult.collection
                slotToFieldID = fallbackResult.slotToFieldID
                createdNewCollection = true
            }

        case .newCollection(let rawName, let iconName, let accentHex, let blueprints):
            let cleanName = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedName = cleanName.isEmpty ? "Shared Collection" : cleanName
            let resolvedIcon = iconName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "folder.fill" : iconName
            let resolvedAccent = accentHex.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "#0088FF" : accentHex
            let created = try createShareTargetCollection(
                name: resolvedName,
                iconName: resolvedIcon,
                accentHex: resolvedAccent,
                blueprints: blueprints
            )
            targetCollection = created.collection
            slotToFieldID = created.slotToFieldID
            createdNewCollection = true
        }

        let colFields = fieldsByCollection[targetCollection.id] ?? []
        let fieldsByID = Dictionary(uniqueKeysWithValues: colFields.map { ($0.id, $0) })

        // Group slots that map to the exact same target field so multiple text/URL slots concatenate cleanly instead of clobbering.
        var slotsByTargetFieldID: [UUID: [ShareInputSlotKind]] = [:]
        for slot in ShareInputSlotKind.allCases.sorted(by: { $0.sortIndex < $1.sortIndex }) {
            guard let targetFieldID = slotToFieldID[slot], fieldsByID[targetFieldID] != nil else { continue }
            if slot == .title {
                let effectiveTitle = draft.inputs.hasContent(for: .title)
                    ? draft.inputs.title
                    : draft.inputs.fallbackDisplayTitle
                if !effectiveTitle.isEmpty {
                    slotsByTargetFieldID[targetFieldID, default: []].append(slot)
                }
            } else if draft.inputs.hasContent(for: slot) {
                slotsByTargetFieldID[targetFieldID, default: []].append(slot)
            }
        }

        // Ensure primary title field gets a sensible fallback title if nothing else populated it.
        if let primaryField = colFields.first(where: \.isPrimaryTitle) ?? colFields.first(where: { $0.kind == .text }),
           slotsByTargetFieldID[primaryField.id] == nil {
            slotsByTargetFieldID[primaryField.id] = [.title]
        }

        var values: [UUID: FieldValue] = [:]
        for (fieldID, slots) in slotsByTargetFieldID {
            guard let field = fieldsByID[fieldID],
                  field.kind != .secret,
                  !field.kind.isComputed,
                  field.kind != .documentReference,
                  field.kind != .documents else {
                continue
            }
            if let builtValue = buildMappedFieldValue(
                for: field,
                from: slots,
                inputs: draft.inputs,
                draftID: draft.id
            ), !builtValue.isEmpty {
                values[fieldID] = builtValue
            }
        }

        var fallbackCoverBanner: MediaReference?
        let mappedAnImageField = slotsByTargetFieldID.values.contains { $0.contains(.images) }
        if !mappedAnImageField, let firstImage = draft.inputs.imageDatas.first {
            fallbackCoverBanner = try? mediaVault.ingestImageData(
                firstImage,
                originalFilename: "share-cover-\(draft.id.uuidString.prefix(8)).jpg"
            )
        }

        let record = DocumentRecord(
            id: draft.id,
            collectionID: targetCollection.id,
            isFavorite: false,
            createdAt: draft.createdAt,
            updatedAt: draft.createdAt,
            coverBanner: fallbackCoverBanner,
            values: values
        )
        let savedDoc = try upsertDocument(record, editedFieldIDs: Set(values.keys), scheduleSync: scheduleSync)
        return ShareDocumentIngestionOutcome(
            document: savedDoc,
            collection: targetCollection,
            createdNewCollection: createdNewCollection
        )
    }

    /// Drains all encrypted `Add Document` drafts queued by the Share Extension.
    /// Isolates per-entry errors (`SEC-22`) and zero-wipes each spooled `.curiodoctask` file strictly AFTER its SQLite transaction commits.
    @discardableResult
    public func drainPendingShareDocumentSpool(
        queue: WebClipSpoolQueue = .shared
    ) throws -> [ShareDocumentIngestionOutcome] {
        queue.drainShareExtensionAuditEntries()
        let entries = try queue.peekDocumentDrafts()
        guard !entries.isEmpty else { return [] }
        var outcomes: [ShareDocumentIngestionOutcome] = []
        outcomes.reserveCapacity(entries.count)
        var firstError: Error?
        var shouldNotifyFreeTierOnce = false

        for entry in entries {
            do {
                let outcome = try ingestShareDocumentDraft(
                    entry.payload,
                    scheduleSync: false,
                    notifyFreeTierDelegate: false
                )
                queue.acknowledgeProcessedSpoolFile(at: entry.fileURL)
                notifiedFreeTierBlockedSpoolEntryIDs.remove(entry.payload.id)
                outcomes.append(outcome)
            } catch {
                if firstError == nil {
                    firstError = error
                }
                let nsErr = error as NSError
                if nsErr.code == 402 {
                    if notifiedFreeTierBlockedSpoolEntryIDs.insert(entry.payload.id).inserted {
                        shouldNotifyFreeTierOnce = true
                    }
                }
            }
        }

        if shouldNotifyFreeTierOnce {
            hostDelegate?.vaultSessionDidHitFreeTierLimit()
        }
        if !outcomes.isEmpty {
            hostDelegate?.vaultSessionScheduleAutomaticSync()
            syncShareTargetCatalogToSpool(queue: queue)
            return outcomes
        }
        if let firstError {
            throw firstError
        }
        return []
    }

    /// Drains all encrypted CSV/TSV spreadsheet files queued via the Share Extension.
    /// Isolates per-entry errors (`SEC-22`) and zero-wipes each spooled `.curiocsvtask` file strictly AFTER SQLite persistence commits.
    @discardableResult
    public func drainPendingShareCSVSpool(
        freeTierCapPerCollection: Int? = nil,
        queue: WebClipSpoolQueue = .shared
    ) throws -> [CollectionSchema] {
        queue.drainShareExtensionAuditEntries()
        let entries = try queue.peekCSVImportDrafts()
        guard !entries.isEmpty else { return [] }

        let resolvedCap: Int? = {
            if let freeTierCapPerCollection {
                return freeTierCapPerCollection
            }
            if let delegate = hostDelegate,
               !delegate.vaultSessionCanInsertDocuments(currentCountInCollection: 100, adding: 1) {
                return 100
            }
            return nil
        }()

        var createdCollections: [CollectionSchema] = []
        var firstError: Error?
        var shouldNotifyFreeTierOnce = false

        for entry in entries {
            do {
                let draft = entry.payload
                let imported = try importCSVDataAsCollection(
                    draft.csvData,
                    suggestedName: draft.suggestedName.isEmpty ? "Shared Spreadsheet" : draft.suggestedName,
                    freeTierCapPerCollection: resolvedCap
                )
                if imported.didCapRows {
                    shouldNotifyFreeTierOnce = true
                }
                queue.acknowledgeProcessedSpoolFile(at: entry.fileURL)
                notifiedFreeTierBlockedSpoolEntryIDs.remove(entry.payload.id)
                createdCollections.append(imported.collection)
            } catch {
                if firstError == nil {
                    firstError = error
                }
                let nsErr = error as NSError
                if nsErr.code == 402 {
                    if notifiedFreeTierBlockedSpoolEntryIDs.insert(entry.payload.id).inserted {
                        shouldNotifyFreeTierOnce = true
                    }
                }
            }
        }

        if shouldNotifyFreeTierOnce {
            hostDelegate?.vaultSessionDidHitFreeTierLimit()
        }
        if !createdCollections.isEmpty {
            syncShareTargetCatalogToSpool(queue: queue)
            return createdCollections
        }
        if let firstError {
            throw firstError
        }
        return []
    }

    private func createShareTargetCollection(
        name: String,
        iconName: String,
        accentHex: String,
        blueprints: [ShareNewFieldBlueprint]
    ) throws -> (collection: CollectionSchema, slotToFieldID: [ShareInputSlotKind: UUID]) {
        let nextOrder = (collections.filter { $0.containerKind == .collection }.map(\.sortOrder).max() ?? -1) + 1
        let hasImages = blueprints.contains { $0.isEnabled && $0.slot == .images }
        let newCol = CollectionSchema(
            name: name,
            iconName: iconName,
            accentHex: accentHex,
            defaultLayout: hasImages ? .grid : .table,
            sortOrder: nextOrder,
            browsingMode: hasImages ? .gallery : .list
        )
        try updateCollection(newCol, scheduleSync: false)

        var enabledBlueprints = blueprints.filter(\.isEnabled)
        if !enabledBlueprints.contains(where: \.isPrimaryTitle) {
            if let firstTextIdx = enabledBlueprints.firstIndex(where: { $0.kind == .text }) {
                enabledBlueprints[firstTextIdx].isPrimaryTitle = true
            } else {
                enabledBlueprints.insert(
                    ShareNewFieldBlueprint(
                        slot: .title,
                        fieldName: "Title",
                        kind: .text,
                        isPrimaryTitle: true,
                        isEnabled: true
                    ),
                    at: 0
                )
            }
        }

        var slotToFieldID: [ShareInputSlotKind: UUID] = [:]
        for (idx, bp) in enabledBlueprints.enumerated() {
            let trimmedName = bp.fieldName.trimmingCharacters(in: .whitespacesAndNewlines)
            let finalName = trimmedName.isEmpty ? bp.slot.defaultNewFieldName : trimmedName
            let config = FieldConfiguration(
                multipleLinesInList: bp.kind == .multilineText,
                groupItemKind: bp.kind == .group ? (bp.groupItemKind ?? .text) : nil,
                groupRepeatMode: .dynamic
            )
            let fieldDef = FieldDefinition(
                id: bp.id,
                collectionID: newCol.id,
                name: finalName,
                kind: bp.kind,
                sortOrder: idx,
                isPrimaryTitle: bp.isPrimaryTitle,
                isSubtitle: bp.isSubtitle,
                isCoverImage: bp.isCoverImage,
                configuration: config
            )
            try saveField(fieldDef, scheduleSync: false)
            slotToFieldID[bp.slot] = fieldDef.id
        }

        return (newCol, slotToFieldID)
    }

    private func buildMappedFieldValue(
        for field: FieldDefinition,
        from slots: [ShareInputSlotKind],
        inputs: ShareIncomingInputBundle,
        draftID: UUID
    ) -> FieldValue? {
        if field.kind == .image {
            guard slots.contains(.images), let firstImage = inputs.imageDatas.first else {
                return nil
            }
            guard let ref = try? mediaVault.ingestImageData(
                firstImage,
                originalFilename: "share-\(draftID.uuidString.prefix(8))-1.jpg"
            ) else {
                return nil
            }
            return .media(ref)
        }

        if field.kind == .group {
            let itemKind = field.configuration.groupItemKind ?? .text
            if itemKind == .image {
                guard slots.contains(.images) else { return nil }
                var mediaItems: [FieldValue] = []
                for (index, imgData) in inputs.imageDatas.enumerated() {
                    if let ref = try? mediaVault.ingestImageData(
                        imgData,
                        originalFilename: "share-\(draftID.uuidString.prefix(8))-\(index + 1).jpg"
                    ) {
                        mediaItems.append(.media(ref))
                    }
                }
                return mediaItems.isEmpty ? nil : .group(mediaItems)
            } else {
                var groupItems: [FieldValue] = []
                for slot in slots where slot != .images {
                    let raw = resolvedSlotString(slot, from: inputs)
                    guard !raw.isEmpty else { continue }
                    let parsed = FieldValue.parseCSVCell(raw, as: itemKind)
                    if !parsed.isEmpty {
                        groupItems.append(parsed)
                    }
                }
                return groupItems.isEmpty ? nil : .group(groupItems)
            }
        }

        let textSegments: [String] = slots.compactMap { slot in
            guard slot != .images else { return nil }
            let resolved = resolvedSlotString(slot, from: inputs)
            return resolved.isEmpty ? nil : resolved
        }
        guard !textSegments.isEmpty else { return nil }

        let separator = (field.kind == .multilineText || field.kind == .codeBlock) ? "\n\n" : " — "
        let combined = textSegments.joined(separator: separator)

        switch field.kind {
        case .text, .multilineText, .codeBlock, .barcode, .url, .email, .phone:
            return .text(combined)
        case .address:
            return .address(AddressFieldValue.parse(from: combined))
        case .select:
            return .select(textSegments[0])
        case .multiSelect:
            let tags = textSegments
                .flatMap { $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } }
                .filter { !$0.isEmpty }
            return tags.isEmpty ? nil : .multiSelect(tags)
        default:
            guard !field.kind.isComputed,
                  field.kind != .secret,
                  field.kind != .documentReference,
                  field.kind != .documents else {
                return nil
            }
            let parsed = FieldValue.parseCSVCell(combined, as: field.kind)
            return parsed.isEmpty ? nil : parsed
        }
    }

    private func resolvedSlotString(_ slot: ShareInputSlotKind, from inputs: ShareIncomingInputBundle) -> String {
        switch slot {
        case .title:
            let explicit = inputs.title.trimmingCharacters(in: .whitespacesAndNewlines)
            return explicit.isEmpty ? inputs.fallbackDisplayTitle : explicit
        case .url:
            return inputs.urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        case .selectedText:
            return inputs.selectedText.trimmingCharacters(in: .whitespacesAndNewlines)
        case .text:
            return inputs.text.trimmingCharacters(in: .whitespacesAndNewlines)
        case .images:
            return ""
        }
    }
}
