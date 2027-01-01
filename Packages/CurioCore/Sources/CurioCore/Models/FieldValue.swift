import Foundation

/// All structured field kinds supported by Curio (27 field types including `File / PDF`, `Barcode / QR Code`, `Address / Map`, `Code Block`, and repeating `Group` fields).
public enum FieldKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case text
    case multilineText
    case codeBlock
    case barcode
    case integer
    case decimal
    case currency
    case checkbox
    case rating
    case date
    case timeInterval
    case select
    case multiSelect
    case url
    case email
    case phone
    case address
    case color
    case image
    case attachment
    case secret
    case documentReference
    case documents
    case inverseRelationship
    case group
    case formula
    case summary

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .text: return "Short Text"
        case .multilineText: return "Long Text"
        case .codeBlock: return "Code Block"
        case .barcode: return "Barcode / QR Code"
        case .integer: return "Integer Number"
        case .decimal: return "Decimal Number"
        case .currency: return "Currency"
        case .checkbox: return "Checkbox"
        case .rating: return "Rating"
        case .date: return "Date"
        case .timeInterval: return "Duration / Time Unit"
        case .select: return "Single-Select"
        case .multiSelect: return "Multi-Select"
        case .url: return "URL / Link"
        case .email: return "Email"
        case .phone: return "Phone"
        case .address: return "Address / Map"
        case .color: return "Color Swatch"
        case .image: return "Image"
        case .attachment: return "File / PDF"
        case .secret: return "Encrypted Password"
        case .documentReference: return "Document"
        case .documents: return "Documents"
        case .inverseRelationship: return "Inverse Relationship"
        case .group: return "Group"
        case .formula: return "Formula"
        case .summary: return "Summary"
        }
    }

    /// Concise 1-line subtitle clarifying unobvious database field terminology.
    public var shortSubtitle: String {
        switch self {
        case .text: return "Single-line plain text, title, or identifier"
        case .multilineText: return "Rich-text paragraphs, headings, lists, checklists & links"
        case .codeBlock: return "Syntax-highlighted monospaced code block with language & copy"
        case .barcode: return "Scannable QR, product barcode, ISBN, or equipment label"
        case .integer: return "Whole number (e.g. pages, year, quantity)"
        case .decimal: return "Floating-point number (e.g. weight, score)"
        case .currency: return "Monetary amount formatted by currency"
        case .checkbox: return "Yes / No boolean switch"
        case .rating: return "Interactive 0 to 5 star rating"
        case .date: return "Calendar date"
        case .timeInterval: return "Elapsed duration in hours, minutes, and seconds"
        case .select: return "Pick a single option from inline choices or a shared List"
        case .multiSelect: return "Pick multiple options or tags from inline choices or a shared List"
        case .url: return "Clickable web or app URL"
        case .email: return "Clickable email address"
        case .phone: return "Telephone number"
        case .address: return "Street address or coordinates with optional small or large map"
        case .color: return "Visual color swatch & hex code"
        case .image: return "Photo, icon, or image stored locally"
        case .attachment: return "PDF, receipt, warranty, manual, or file with on-device OCR search"
        case .secret: return "AES-256-GCM encrypted secret gated by Touch ID"
        case .documentReference: return "Link to 1 record in another (or this) collection"
        case .documents: return "Link to multiple records in another (or this) collection"
        case .inverseRelationship: return "Automatic backlinks from records that link here"
        case .group: return "Fixed or dynamic list of repeating values"
        case .formula: return "Live computed value using fields, math, logic & lookups"
        case .summary: return "Rollup aggregate (Sum, Avg, Count…) across linked records"
        }
    }

    /// Plain-English tooltip explanation for advanced & unobvious field types.
    public var tooltipExplanation: String {
        switch self {
        case .multilineText:
            return "A Long Text field automatically includes rich-text formatting—supporting Bold, Italic, Strikethrough, Inline Code, Headings, Bullets, Numbered Lists, Interactive Checklists, Blockquotes, and Links—stored cleanly as portable Markdown."
        case .select:
            return "A Single-Select field lets each document choose one option from a dropdown (such as a Status or Billing Cycle). Options can live directly on this field or come from a reusable Shared List (Settings → Lists) shared across collections. It also powers Kanban Board columns."
        case .multiSelect:
            return "A Multi-Select field lets a document hold multiple distinct options or color-coded tags at once (no duplicates). Like Single-Select, Multi-Select can use field-specific options or a Shared List."
        case .documentReference:
            return "A Document (Doc Ref) field creates a many-to-one link pointing to a single document in a target collection. Clicking the linked title in the inspector jumps straight to that record, and Formulas can read its fields via {Field.TargetField} or REF()."
        case .documents:
            return "A Documents field links one document to an ordered list of MANY documents in a target collection—ideal for multi-author books, project tasks, or related items."
        case .inverseRelationship:
            return "An Inverse Relationship automatically lists every document from another collection whose Document or Documents field points to this record. You never have to maintain both sides by hand—linking Book → Author automatically updates Author's Books relationship."
        case .group:
            return "A Group field stores a repeating list of typed values right inside a document—such as multiple Phone Numbers, Recipe Ingredients, Steps, Measurements, or Photos. Choose Fixed Number of Fields for exact numbered slots (#1, #2, #3…) or User Can Add Any Number for an expandable '+ Add' list."
        case .summary:
            return "A Summary (Rollup) field aggregates values across all records connected through a Document, Documents, or Inverse Relationship field—computing Count, Filled, Sum, Average, Min, Max, or % Checked automatically."
        case .formula:
            return "A Formula field computes a live result from other fields on the same document or across linked documents. Reference fields in curly braces like {Amount} * 12, traverse links with {Author.Country}, or call functions like IF(), ROUND(), DAYS_SINCE(), CONTAINS(), and LINK_SUM()."
        case .secret:
            return "Encrypts sensitive passwords, tokens, or recovery keys at rest using 256-bit AES-GCM tied to your macOS Keychain, requiring Touch ID or your login password to reveal."
        case .timeInterval:
            return "Stores an elapsed duration (hours, minutes, seconds) or recurring time unit for workouts, media runtimes, or billing cycles."
        case .codeBlock:
            return "Stores source code, CLI/cURL commands, SQL queries, JSON payloads, or design tokens in a Craft-style monospaced block with language header, line numbers, syntax highlighting, and one-tap copy."
        case .barcode:
            return "Displays a clean, scannable QR code or product barcode directly on the document, with camera/image scanning and 1-click image export."
        case .address:
            return "Stores a street address, place name, or GPS coordinates and optionally displays an interactive Small or Large Apple Map inside the document or across the collection. Respects Offline Mode so zero network requests are made until enabled."
        case .attachment:
            return "Stores PDFs, receipts, warranties, manuals, tickets, or files locally inside Curio's encrypted MediaVault, renders first-page PDF previews, and indexes selectable PDF text plus on-device Apple Vision OCR for instant offline search."
        default:
            return shortSubtitle
        }
    }

    /// Concrete example shown inside the `?` tooltip popover.
    public var tooltipExample: String? {
        switch self {
        case .multilineText:
            return "Example: \"Tasting Notes\", \"Summary\", or \"Preparation Steps\" with bold highlights & checklists"
        case .select:
            return "Example: \"Reading Status\" → To Read, Reading, Finished"
        case .multiSelect:
            return "Example: \"Genres\" → Sci-Fi, Classic, Philosophy"
        case .documentReference:
            return "Example: In Books, add \"Author\" (Document → Authors)"
        case .documents:
            return "Example: In Projects, add \"Tasks\" (Documents → Tasks)"
        case .inverseRelationship:
            return "Example: In Authors, add \"Books\" pointing to Books → Author"
        case .group:
            return "Example: \"Phone Numbers\" (Dynamic Group of Phone) or \"Dimensions\" (Fixed 3 Decimal fields)"
        case .summary:
            return "Example: In Authors, Sum \"Pages\" across the \"Books\" relationship"
        case .formula:
            return "IF({Duration} == \"Month\", {Amount} * 12, {Amount})\n{Author.Nationality}\nROUND({Price} * 1.0825, 2)"
        case .codeBlock:
            return "Example: \"Source Code\", \"cURL Request\", or \"SwiftUI Token\""
        case .barcode:
            return "Example: \"9780441172719\" (ISBN), \"ITEM-00101\" (Barcode), or \"https://example.com\" (QR)"
        case .address:
            return "Example: \"One Apple Park Way, Cupertino, CA\" or \"37.3349, -122.0090\""
        case .attachment:
            return "Example: \"Receipt & Warranty\" (PDF / Scanned Receipt) or \"Manuals\" (Group of File / PDF)"
        default:
            return nil
        }
    }

    public static var listsAndSetsCases: [FieldKind] {
        [.select, .multiSelect]
    }

    public static var advancedRelationalAndComputedCases: [FieldKind] {
        [.documentReference, .documents, .inverseRelationship, .group, .summary, .formula]
    }

    public static var standardFieldCases: [FieldKind] {
        [
            .text, .multilineText, .codeBlock, .barcode, .integer, .decimal, .currency,
            .checkbox, .rating, .date, .timeInterval,
            .image, .attachment, .url, .email, .phone, .address, .color, .secret
        ]
    }

    /// All non-computed, non-nested-group item kinds supported inside a `FieldKind.group` field.
    public static var allowedGroupItemKinds: [FieldKind] {
        [
            .text,
            .multilineText,
            .codeBlock,
            .barcode,
            .integer,
            .decimal,
            .currency,
            .checkbox,
            .image,
            .attachment,
            .select,
            .multiSelect,
            .date,
            .timeInterval,
            .rating,
            .email,
            .url,
            .phone,
            .address,
            .color,
            .documentReference,
            .secret
        ]
    }

    /// Unified `All Fields` catalog order (27 field types).
    public static var allFieldsCatalogOrder: [FieldKind] {
        [
            .text,
            .multilineText,
            .codeBlock,
            .barcode,
            .integer,
            .decimal,
            .currency,
            .checkbox,
            .image,
            .attachment,
            .select,
            .multiSelect,
            .date,
            .timeInterval,
            .rating,
            .email,
            .url,
            .phone,
            .address,
            .color,
            .documentReference,
            .documents,
            .inverseRelationship,
            .group,
            .formula,
            .summary,
            .secret
        ]
    }

    /// Returns `true` only for field types whose behavior isn't self-evident from their name alone,
    /// avoiding `"i"` button clutter on obvious types like Text, Integer, Date, Email, URL, or Phone.
    public var needsFieldsCatalogInfoButton: Bool {
        switch self {
        case .multilineText, .select, .multiSelect, .timeInterval, .codeBlock, .barcode, .address, .attachment,
             .documentReference, .documents, .inverseRelationship,
             .group, .formula, .summary, .secret:
            return true
        default:
            return false
        }
    }

    public var symbolName: String {
        switch self {
        case .text: return "textformat"
        case .multilineText: return "doc.richtext"
        case .codeBlock: return "curlybraces"
        case .barcode: return "barcode.viewfinder"
        case .integer: return "number"
        case .decimal: return "numbersign"
        case .currency: return "dollarsign.circle"
        case .checkbox: return "checkmark.square"
        case .rating: return "star.fill"
        case .date: return "calendar"
        case .timeInterval: return "timer"
        case .select: return "tag"
        case .multiSelect: return "tag.square"
        case .url: return "link"
        case .email: return "envelope"
        case .phone: return "phone"
        case .address: return "mappin.and.ellipse"
        case .color: return "paintpalette"
        case .image: return "photo"
        case .attachment: return "paperclip"
        case .secret: return "key.fill"
        case .documentReference: return "arrow.turn.up.right"
        case .documents: return "square.stack.3d.up"
        case .inverseRelationship: return "arrow.triangle.branch"
        case .group: return "square.3.layers.3d"
        case .formula: return "function"
        case .summary: return "sum"
        }
    }

    /// True if value is computed dynamically rather than persisted directly on the document.
    public var isComputed: Bool {
        switch self {
        case .inverseRelationship, .formula, .summary:
            return true
        default:
            return false
        }
    }
}

/// Content-addressed media & attachment asset reference stored safely outside SQLite pages.
public struct MediaReference: Codable, Hashable, Sendable {
    public var sha256: String
    public var fileExtension: String
    public var originalFilename: String
    public var width: Int
    public var height: Int
    public var byteSize: Int
    public var pageCount: Int?
    public var extractedOCRText: String?

    public init(
        sha256: String,
        fileExtension: String,
        originalFilename: String,
        width: Int = 0,
        height: Int = 0,
        byteSize: Int = 0,
        pageCount: Int? = nil,
        extractedOCRText: String? = nil
    ) {
        self.sha256 = sha256
        self.fileExtension = fileExtension
        self.originalFilename = originalFilename
        self.width = width
        self.height = height
        self.byteSize = byteSize
        self.pageCount = pageCount
        self.extractedOCRText = extractedOCRText
    }

    public var relativeFileName: String {
        "\(sha256).\(fileExtension)"
    }

    public var relativeThumbnailName: String {
        "\(sha256)_thumb.jpg"
    }

    public var encryptedRelativeFileName: String {
        "\(sha256).cenc"
    }

    public var encryptedRelativeThumbnailName: String {
        "\(sha256)_thumb.cenc"
    }

    public var isPDF: Bool {
        fileExtension.lowercased() == "pdf"
    }

    public var isImageAsset: Bool {
        ["jpg", "jpeg", "png", "webp", "heic", "gif", "tiff"].contains(fileExtension.lowercased())
    }

    public var attachmentSymbolName: String {
        switch fileExtension.lowercased() {
        case "pdf":
            return "doc.richtext"
        case "jpg", "jpeg", "png", "webp", "heic", "gif", "tiff":
            return "photo"
        case "csv", "tsv", "xls", "xlsx", "numbers":
            return "tablecells"
        case "json", "xml", "yaml", "yml", "html", "htm":
            return "chevron.left.forwardslash.chevron.right"
        case "zip":
            return "doc.zipper"
        case "txt", "md", "markdown", "rtf", "doc", "docx", "pages":
            return "doc.text"
        default:
            return "doc"
        }
    }

    public var formattedByteSize: String {
        guard byteSize > 0 else { return "" }
        if byteSize < 1024 {
            return "\(byteSize) B"
        }
        let kb = Double(byteSize) / 1024.0
        if kb < 1024.0 {
            return kb >= 100 ? String(format: "%.0f KB", kb) : String(format: "%.1f KB", kb)
        }
        let mb = kb / 1024.0
        return String(format: "%.1f MB", mb)
    }

    /// Clean, comma-separated metadata subtitle without inline bullet characters.
    public var attachmentMetadataSubtitle: String {
        var parts: [String] = []
        let upperExt = fileExtension.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if !upperExt.isEmpty {
            parts.append(upperExt)
        }
        if let pages = pageCount, pages > 0 {
            parts.append(pages == 1 ? "1 page" : "\(pages) pages")
        }
        let sizeStr = formattedByteSize
        if !sizeStr.isEmpty {
            parts.append(sizeStr)
        }
        return parts.joined(separator: ", ")
    }
}

/// Authenticated AES-GCM ciphertext envelope for `secret` fields.
public struct EncryptedSecretEnvelope: Codable, Hashable, Sendable {
    public var combinedCiphertextBase64: String
    public var keyIdentifier: String

    public init(combinedCiphertextBase64: String, keyIdentifier: String = "curio.default.aes256") {
        self.combinedCiphertextBase64 = combinedCiphertextBase64
        self.keyIdentifier = keyIdentifier
    }
}

/// Optional map preview size (`Off`, `Small`, or `Large`) for `FieldKind.address` inside a Document or Collection.
public enum AddressMapDisplaySize: String, Codable, CaseIterable, Sendable, Identifiable {
    case none
    case small
    case large

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return "Off (Address Only)"
        case .small: return "Small Map"
        case .large: return "Large Map"
        }
    }

    public var shortName: String {
        switch self {
        case .none: return "Off"
        case .small: return "Small"
        case .large: return "Large"
        }
    }

    public var symbolName: String {
        switch self {
        case .none: return "text.alignleft"
        case .small: return "map"
        case .large: return "map.fill"
        }
    }
}

/// Structured address & optional geocoded coordinate payload for `FieldKind.address`.
public struct AddressFieldValue: Codable, Hashable, Sendable {
    public var address: String
    public var label: String?
    public var latitude: Double?
    public var longitude: Double?
    public var mapDisplayOverride: AddressMapDisplaySize?

    public init(
        address: String,
        label: String? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil,
        mapDisplayOverride: AddressMapDisplaySize? = nil
    ) {
        self.address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedLabel = label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.label = cleanedLabel.isEmpty ? nil : cleanedLabel
        if let lat = latitude, let lon = longitude,
           lat.isFinite, lon.isFinite,
           (-90.0...90.0).contains(lat),
           (-180.0...180.0).contains(lon) {
            self.latitude = lat
            self.longitude = lon
        } else {
            self.latitude = nil
            self.longitude = nil
        }
        self.mapDisplayOverride = mapDisplayOverride
    }

    enum CodingKeys: String, CodingKey {
        case address, label, latitude, longitude, mapDisplayOverride
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let rawAddr = try c.decodeIfPresent(String.self, forKey: .address) ?? ""
        let rawLabel = try c.decodeIfPresent(String.self, forKey: .label)
        let rawLat = try c.decodeIfPresent(Double.self, forKey: .latitude)
        let rawLon = try c.decodeIfPresent(Double.self, forKey: .longitude)
        let rawOverride = try c.decodeIfPresent(AddressMapDisplaySize.self, forKey: .mapDisplayOverride)
        self.init(
            address: rawAddr,
            label: rawLabel,
            latitude: rawLat,
            longitude: rawLon,
            mapDisplayOverride: rawOverride
        )
    }

    public var hasValidCoordinates: Bool {
        guard let lat = latitude, let lon = longitude else { return false }
        return lat.isFinite && lon.isFinite && (-90.0...90.0).contains(lat) && (-180.0...180.0).contains(lon)
    }

    public var isEmpty: Bool {
        address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (label?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
            && !hasValidCoordinates
    }

    public var formattedCoordinates: String? {
        guard hasValidCoordinates, let lat = latitude, let lon = longitude else { return nil }
        return String(format: "%.5f, %.5f", lat, lon)
    }

    public var displayAddressBody: String {
        let trimmedAddr = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedAddr.isEmpty { return trimmedAddr }
        return formattedCoordinates ?? ""
    }

    public var displayString: String {
        let cleanLabel = label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cleanAddr = displayAddressBody
        if !cleanLabel.isEmpty && !cleanAddr.isEmpty {
            if cleanAddr.localizedCaseInsensitiveContains(cleanLabel) {
                return cleanAddr
            }
            return "\(cleanLabel)\n\(cleanAddr)"
        }
        if !cleanLabel.isEmpty { return cleanLabel }
        return cleanAddr
    }

    public var singleLineSummary: String {
        let cleanLabel = label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let singleAddr = displayAddressBody
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
        if !cleanLabel.isEmpty && !singleAddr.isEmpty {
            if singleAddr.localizedCaseInsensitiveContains(cleanLabel) {
                return singleAddr
            }
            return "\(cleanLabel) — \(singleAddr)"
        }
        if !cleanLabel.isEmpty { return cleanLabel }
        return singleAddr
    }

    public var geocodingQueryString: String {
        let cleanAddr = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanAddr.isEmpty { return cleanAddr }
        return label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    public func resolvedMapDisplay(fieldDefault: AddressMapDisplaySize) -> AddressMapDisplaySize {
        mapDisplayOverride ?? fieldDefault
    }

    public var appleMapsURL: URL? {
        guard !isEmpty else { return nil }
        var comps = URLComponents(string: "https://maps.apple.com/")
        var items: [URLQueryItem] = []
        let q = singleLineSummary
        if hasValidCoordinates, let lat = latitude, let lon = longitude {
            items.append(URLQueryItem(name: "ll", value: String(format: "%.6f,%.6f", lat, lon)))
            items.append(URLQueryItem(name: "q", value: q.isEmpty ? "Pinned Location" : q))
        } else if !q.isEmpty {
            items.append(URLQueryItem(name: "q", value: q))
        } else {
            return nil
        }
        comps?.queryItems = items
        return comps?.url
    }

    public var appleMapsDirectionsURL: URL? {
        guard !isEmpty else { return nil }
        var comps = URLComponents(string: "https://maps.apple.com/")
        if hasValidCoordinates, let lat = latitude, let lon = longitude {
            comps?.queryItems = [URLQueryItem(name: "daddr", value: String(format: "%.6f,%.6f", lat, lon))]
        } else {
            let dest = geocodingQueryString.isEmpty ? singleLineSummary : geocodingQueryString
            guard !dest.isEmpty else { return nil }
            comps?.queryItems = [URLQueryItem(name: "daddr", value: dest)]
        }
        return comps?.url
    }

    /// Parses explicit `"37.3349, -122.0090"` coordinate pairs completely offline without network calls.
    public static func parseCoordinates(from raw: String) -> (latitude: Double, longitude: Double)? {
        let trimmed = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "()[]"))
        guard !trimmed.isEmpty else { return nil }
        let parts: [String]
        if trimmed.contains(",") {
            parts = trimmed.split(separator: ",", omittingEmptySubsequences: false).map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        } else {
            parts = trimmed.split(whereSeparator: \.isWhitespace).map(String.init)
        }
        guard parts.count == 2,
              let lat = Double(parts[0]),
              let lon = Double(parts[1]),
              lat.isFinite, lon.isFinite,
              (-90.0...90.0).contains(lat),
              (-180.0...180.0).contains(lon) else {
            return nil
        }
        return (lat, lon)
    }

    /// Parses a free-form address string, extracting optional `"Label · "` prefix and direct `"lat, lon"` or trailing `"(lat, lon)"` coordinates offline.
    public static func parse(from raw: String) -> AddressFieldValue {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return AddressFieldValue(address: "") }
        if let sepRange = trimmed.range(of: " — ") ?? trimmed.range(of: " · ") {
            let candidateLabel = String(trimmed[..<sepRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let candidateBody = String(trimmed[sepRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !candidateLabel.isEmpty && !candidateBody.isEmpty {
                var parsedBody = parseBodyAndCoordinates(from: candidateBody)
                parsedBody.label = candidateLabel
                return parsedBody
            }
        }
        return parseBodyAndCoordinates(from: trimmed)
    }

    private static func parseBodyAndCoordinates(from trimmed: String) -> AddressFieldValue {
        guard !trimmed.isEmpty else { return AddressFieldValue(address: "") }
        if let direct = parseCoordinates(from: trimmed) {
            return AddressFieldValue(
                address: String(format: "%.5f, %.5f", direct.latitude, direct.longitude),
                latitude: direct.latitude,
                longitude: direct.longitude
            )
        }
        if trimmed.hasSuffix(")"),
           let openParen = trimmed.lastIndex(of: "("),
           openParen > trimmed.startIndex {
            let inside = String(trimmed[trimmed.index(after: openParen)..<trimmed.index(before: trimmed.endIndex)])
            if let coords = parseCoordinates(from: inside) {
                let prefix = String(trimmed[..<openParen]).trimmingCharacters(in: .whitespacesAndNewlines)
                return AddressFieldValue(
                    address: prefix,
                    latitude: coords.latitude,
                    longitude: coords.longitude
                )
            }
        }
        return AddressFieldValue(address: trimmed)
    }

    /// Hydrates an `AddressFieldValue` losslessly from `.address` or `.text` `FieldValue` cases.
    public static func from(_ value: FieldValue?) -> AddressFieldValue {
        guard let value else { return AddressFieldValue(address: "") }
        switch value {
        case .address(let addr):
            return addr
        case .text(let s):
            return parse(from: s)
        default:
            return AddressFieldValue(address: "")
        }
    }
}

/// Strongly-typed value union implementing Curio's runtime value protocols
/// (string conversion, numeric projection, comparable ordering, emptiness, and repeating groups).
public enum FieldValue: Codable, Hashable, Sendable {
    case empty
    case text(String)
    case integer(Int64)
    case decimal(Double)
    case currency(Decimal)
    case boolean(Bool)
    case date(Date)
    case timeInterval(TimeInterval)
    case select(String)
    case multiSelect([String])
    case color(String)
    case address(AddressFieldValue)
    case media(MediaReference)
    case secret(EncryptedSecretEnvelope)
    case documentRef(UUID)
    case documentRefs([UUID])
    indirect case group([FieldValue])

    private static let posixLocale = Locale(identifier: "en_US_POSIX")
    private static let decimalBridgeMagnitudeLimit = Decimal(sign: .plus, exponent: 35, significand: 1)

    /// Locale-independent canonical base-10 string for exact `Decimal` persistence, hashing, and equality.
    public static func canonicalDecimalString(_ value: Decimal) -> String {
        if value.isNaN { return "NaN" }
        var compacted = value
        NSDecimalCompact(&compacted)
        if compacted == .zero { return "0" }
        return NSDecimalNumber(decimal: compacted).description(withLocale: posixLocale)
    }

    /// Converts a finite `Double` into its shortest exact base-10 `Decimal` representation when within `Decimal` range.
    public static func exactDecimal(from doubleValue: Double) -> Decimal? {
        guard doubleValue.isFinite, abs(doubleValue) < 1e35 else { return nil }
        if doubleValue == 0 { return .zero }
        guard let dec = Decimal(string: String(doubleValue), locale: posixLocale), !dec.isNaN else {
            return nil
        }
        return dec
    }

    /// Canonical POSIX `.` decimal string for `.currency` spreadsheet/CSV exports (at least 2 fractional digits, zero precision loss for >2 fractional digits, no grouping).
    public static func canonicalCurrencyExportString(_ value: Decimal) -> String {
        guard !value.isNaN else { return "" }
        let raw = canonicalDecimalString(value)
        if raw.contains("e") || raw.contains("E") {
            return raw
        }
        if let dotIdx = raw.firstIndex(of: ".") {
            let fracCount = raw.distance(from: raw.index(after: dotIdx), to: raw.endIndex)
            if fracCount == 0 { return raw + "00" }
            if fracCount == 1 { return raw + "0" }
            return raw
        }
        return raw + ".00"
    }

    /// Canonical POSIX `.` decimal string for `.decimal` spreadsheet/CSV exports without locale grouping or 4-digit rounding.
    public static func canonicalDecimalExportString(_ doubleValue: Double) -> String {
        guard doubleValue.isFinite else { return "" }
        if let dec = exactDecimal(from: doubleValue) {
            return canonicalDecimalString(dec)
        }
        return String(doubleValue)
    }

    /// Returns the validated public HTTPS `URL` when this value stores an unhydrated pending remote image URL.
    public var pendingRemoteImageURL: URL? {
        if case .text(let raw) = self {
            return Self.normalizedRemoteImageURL(from: raw)
        }
        return nil
    }

    /// Wraps a `.group` export item in quotes when it contains group delimiters (`;`, `•`) or leading/trailing quotes.
    public static func quoteGroupExportTokenIfNeeded(_ token: String) -> String {
        CSVAndJSONCodec.quoteGroupExportTokenIfNeeded(token)
    }

    /// Splits a serialized `.group` cell on unquoted `•` (preferred) or unquoted `;`, unwrapping quoted tokens.
    public static func splitQuotedGroupTokens(_ raw: String, allowSemicolonSplit: Bool = true) -> [String] {
        CSVAndJSONCodec.splitQuotedGroupTokens(raw, allowSemicolonSplit: allowSemicolonSplit)
    }

    /// Normalizes user-entered or imported URLs (`apple.com` -> `https://apple.com`) while strictly allowlisting
    /// safe clickable schemes (`https`, `http`, `curio`) to block `file://`, `smb://`, `javascript:`, or `data:` URI injection.
    public static func safeClickableURL(from raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let hasSchemePrefix: Bool = {
            if trimmed.contains("://") { return true }
            if let colon = trimmed.firstIndex(of: ":") {
                let prefix = String(trimmed[..<colon])
                if !prefix.isEmpty, prefix.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "+" || $0 == "-" || $0 == "." }) {
                    let isHostCandidate = prefix.contains(".") || prefix.caseInsensitiveCompare("localhost") == .orderedSame
                    if isHostCandidate {
                        let afterColon = trimmed[trimmed.index(after: colon)...]
                        let portDigits = afterColon.prefix(while: { $0.isASCII && $0.isNumber })
                        if !portDigits.isEmpty, portDigits.count <= 5,
                           let port = UInt16(portDigits), port >= 1 {
                            let remainder = afterColon.dropFirst(portDigits.count)
                            if remainder.isEmpty || remainder.first == "/" || remainder.first == "?" || remainder.first == "#" {
                                return false
                            }
                        }
                    }
                    return true
                }
            }
            return false
        }()
        let candidate = hasSchemePrefix ? trimmed : "https://\(trimmed)"
        guard let comps = URLComponents(string: candidate),
              comps.user == nil,
              comps.password == nil,
              let scheme = comps.scheme?.lowercased(),
              let url = comps.url else {
            return nil
        }
        switch scheme {
        case "https", "http":
            guard let host = comps.host?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !host.isEmpty,
                  (host.contains(".") || host.caseInsensitiveCompare("localhost") == .orderedSame || host.contains(":")) else {
                return nil
            }
            return url
        case "curio":
            return url
        default:
            return nil
        }
    }

    // MARK: - Imported Image URL & Inline Data-URI Detection / Normalization

    private static let supportedBitmapExtensions: Set<String> = [
        "jpg", "jpeg", "png", "webp", "gif", "heic", "heif", "avif", "tiff", "tif", "bmp", "ico"
    ]

    private static let emptyPlaceholderCellTokens: Set<String> = [
        "n/a", "na", "none", "null", "nil", "-", "—"
    ]

    private static let imageHeaderNounTokens: Set<String> = [
        "image", "images", "img", "photo", "photos", "picture", "pictures", "pic", "pics",
        "cover", "covers", "artwork", "artworks", "poster", "posters", "thumbnail", "thumbnails",
        "thumb", "thumbs", "avatar", "avatars", "logo", "logos", "icon", "icons",
        "banner", "banners", "headshot", "headshots", "screenshot", "screenshots", "boxart", "sleeve"
    ]

    private static let imageHeaderDisqualifierTokens: Set<String> = [
        "credit", "credits", "attribution", "photographer", "artist", "author", "designer",
        "license", "copyright", "alt", "caption", "width", "height", "size", "count",
        "type", "format", "name", "prompt"
    ]

    private static let explicitEmptyImageHeaders: Set<String> = [
        "image url", "img url", "photo url", "picture url", "cover url", "cover image",
        "thumbnail url", "thumb url", "poster url", "artwork url", "avatar url",
        "logo url", "icon url", "banner url", "image link", "photo link", "cover link"
    ]

    /// Decodes an inline `data:image/<subtype>;base64,...` URI entirely offline with zero network calls.
    public static func decodeInlineDataImageURI(_ raw: String) -> (data: Data, filename: String)? {
        let trimmed = stripFormulaEscapePrefix(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        guard trimmed.lowercased().hasPrefix("data:image/"),
              let commaIndex = trimmed.firstIndex(of: ",") else {
            return nil
        }
        let header = String(trimmed[..<commaIndex]).lowercased()
        guard header.contains(";base64") else { return nil }
        let subtypeSlice = header.dropFirst("data:image/".count)
        let rawSubtype = String(subtypeSlice.split(separator: ";").first ?? "")
        let ext: String
        switch rawSubtype {
        case "jpeg", "jpg": ext = "jpg"
        case "png": ext = "png"
        case "webp": ext = "webp"
        case "gif": ext = "gif"
        case "heic", "heif": ext = "heic"
        case "avif": ext = "avif"
        case "bmp": ext = "bmp"
        case "tiff", "tif": ext = "tiff"
        case "x-icon", "vnd.microsoft.icon", "ico": ext = "ico"
        default: return nil
        }
        let base64Body = String(trimmed[trimmed.index(after: commaIndex)...])
        let maxBase64Chars = (MediaVault.maxImageBytes * 4 / 3) + 128
        guard !base64Body.isEmpty, base64Body.count <= maxBase64Chars,
              let decoded = Data(base64Encoded: base64Body, options: [.ignoreUnknownCharacters]),
              !decoded.isEmpty,
              decoded.count <= MediaVault.maxImageBytes else {
            return nil
        }
        return (decoded, "imported-image.\(ext)")
    }

    /// Extracts and validates a safe public HTTPS image URL from a raw URL, `http://` link (upgraded to `https://`),
    /// Markdown `![alt](https://...)` link, or Airtable `file.jpg (https://...)` attachment string without performing DNS lookups.
    public static func normalizedRemoteImageURL(from raw: String) -> URL? {
        let unescaped = stripFormulaEscapePrefix(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !unescaped.isEmpty, unescaped.count <= 4096, !unescaped.lowercased().hasPrefix("data:") else {
            return nil
        }

        let extractedCandidate: String = {
            if unescaped.hasPrefix("//") && !unescaped.contains(where: \.isWhitespace) {
                return "https:" + unescaped
            }
            let lower = unescaped.lowercased()
            if (lower.hasPrefix("https://") || lower.hasPrefix("http://")) && !unescaped.contains(where: \.isWhitespace) {
                return unescaped
            }
            // Handle Markdown `![alt](https://...)`, `[label](https://...)`, or Airtable `shoe.jpg (https://...)`
            if let regex = Self.cachedRemoteURLRegex,
               let match = regex.firstMatch(in: unescaped, range: NSRange(unescaped.startIndex..<unescaped.endIndex, in: unescaped)),
               let range = Range(match.range, in: unescaped) {
                return String(unescaped[range]).trimmingCharacters(in: CharacterSet(charactersIn: ".,;"))
            }
            if lower.hasPrefix("https://") || lower.hasPrefix("http://") {
                return unescaped.replacingOccurrences(of: " ", with: "%20")
            }
            return ""
        }()

        guard !extractedCandidate.isEmpty else { return nil }
        guard var comps = URLComponents(string: extractedCandidate)
                ?? URLComponents(string: extractedCandidate.replacingOccurrences(of: " ", with: "%20")),
              let scheme = comps.scheme?.lowercased(),
              (scheme == "https" || scheme == "http") else {
            return nil
        }
        comps.scheme = "https"
        guard let httpsURL = comps.url,
              !httpsURL.path.lowercased().hasSuffix(".svg"),
              (try? NetworkBoundaryGuard.validateOutgoingHTTPSURL(httpsURL, resolveDNS: false)) != nil else {
            return nil
        }
        return httpsURL
    }

    private static let cachedRemoteURLRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"https?://[^\s<>"')\]]+"#,
        options: [.caseInsensitive]
    )

    /// True if `url` carries a known bitmap extension in its path or CDN format query parameter (`format=jpg`, `fm=webp`, etc.).
    public static func hasExplicitBitmapImageExtension(_ url: URL) -> Bool {
        let ext = (url.path as NSString).pathExtension.lowercased()
        if supportedBitmapExtensions.contains(ext) {
            return true
        }
        if let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let items = comps.queryItems {
            for item in items {
                let key = item.name.lowercased()
                if key == "format" || key == "fm" || key == "ext" {
                    let val = (item.value ?? "").lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
                    if supportedBitmapExtensions.contains(val) {
                        return true
                    }
                }
            }
        }
        return false
    }

    /// True when `raw` holds either a valid `data:image/...;base64,...` payload or a safe remote HTTPS image URL.
    public static func hasPendingImageSource(_ raw: String) -> Bool {
        decodeInlineDataImageURI(raw) != nil || normalizedRemoteImageURL(from: raw) != nil
    }

    /// True when `raw` is a `data:image/...` URI or a valid remote HTTPS URL carrying an explicit bitmap file extension / format query.
    public static func isDirectImageAssetCell(_ raw: String) -> Bool {
        if decodeInlineDataImageURI(raw) != nil { return true }
        guard let url = normalizedRemoteImageURL(from: raw) else { return false }
        return hasExplicitBitmapImageExtension(url)
    }

    /// Splits multiple image URLs or `data:image/` URIs in a group cell while keeping commas inside Cloudinary/Imgix URLs intact.
    public static func extractMultipleImageSources(from raw: String) -> [String] {
        let trimmed = stripFormulaEscapePrefix(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !trimmed.isEmpty else { return [] }
        if decodeInlineDataImageURI(trimmed) != nil {
            return [trimmed]
        }

        let primaryChunks: [String]
        if trimmed.contains("•") {
            primaryChunks = trimmed.components(separatedBy: "•")
        } else if trimmed.contains(";") && !trimmed.lowercased().hasPrefix("data:image/") {
            primaryChunks = trimmed.components(separatedBy: ";")
        } else if trimmed.contains("\n") {
            primaryChunks = trimmed.components(separatedBy: .newlines)
        } else {
            primaryChunks = [trimmed]
        }

        var results: [String] = []
        let multiURLRegex = Self.cachedRemoteURLRegex
        for chunk in primaryChunks {
            let c = chunk.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !c.isEmpty else { continue }
            if decodeInlineDataImageURI(c) != nil {
                results.append(c)
                continue
            }
            if let multiURLRegex {
                let matches = multiURLRegex.matches(in: c, range: NSRange(c.startIndex..<c.endIndex, in: c))
                if matches.count > 1 {
                    for m in matches {
                        if let r = Range(m.range, in: c) {
                            let token = String(c[r]).trimmingCharacters(in: CharacterSet(charactersIn: ".,;"))
                            if let norm = normalizedRemoteImageURL(from: token) {
                                results.append(norm.absoluteString)
                            }
                        }
                    }
                    continue
                }
            }
            if let single = normalizedRemoteImageURL(from: c) {
                results.append(single.absoluteString)
            }
        }
        return results
    }

    private static func splitHeaderTokens(_ header: String) -> [String] {
        let camelExpanded = header.replacingOccurrences(
            of: "([a-z0-9])([A-Z])",
            with: "$1 $2",
            options: .regularExpression
        )
        return camelExpanded
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    public static func isImageColumnHeader(_ header: String) -> Bool {
        let tokens = Set(splitHeaderTokens(header))
        guard !tokens.isEmpty else { return false }
        return !tokens.isDisjoint(with: imageHeaderNounTokens)
            && tokens.isDisjoint(with: imageHeaderDisqualifierTokens)
    }

    /// Infers whether a CSV/TSV column should become `FieldKind.image` from its column header and sample non-empty cells.
    public static func shouldInferImageField(header: String, samples: [String]) -> Bool {
        let tokens = splitHeaderTokens(header)
        let joinedHeader = tokens.joined(separator: " ")
        let meaningful = samples
            .map { stripFormulaEscapePrefix($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            .filter { !$0.isEmpty && !emptyPlaceholderCellTokens.contains($0.lowercased()) }

        if meaningful.isEmpty {
            return explicitEmptyImageHeaders.contains(joinedHeader)
        }
        if isImageColumnHeader(header) && meaningful.allSatisfy({ hasPendingImageSource($0) }) {
            return true
        }
        let pageOnlyTokens: Set<String> = ["website", "homepage", "webpage", "site", "profile", "canonical"]
        if Set(tokens).isDisjoint(with: pageOnlyTokens) && meaningful.allSatisfy({ isDirectImageAssetCell($0) }) {
            return true
        }
        return false
    }

    private var canonicalNumericEqualityKey: String? {
        switch self {
        case .currency(let dec):
            guard !dec.isNaN else { return "nan" }
            let mag = dec < .zero ? -dec : dec
            guard mag < Self.decimalBridgeMagnitudeLimit else { return nil }
            return Self.canonicalDecimalString(dec)
        case .decimal(let dbl):
            guard let dec = Self.exactDecimal(from: dbl) else { return nil }
            return Self.canonicalDecimalString(dec)
        default:
            return nil
        }
    }

    public static func == (lhs: FieldValue, rhs: FieldValue) -> Bool {
        switch (lhs, rhs) {
        case (.empty, .empty):
            return true
        case (.text(let a), .text(let b)):
            return a == b
        case (.integer(let a), .integer(let b)):
            return a == b
        case (.decimal(let a), .decimal(let b)):
            if a.isNaN && b.isNaN { return true }
            return a == b
        case (.currency(let a), .currency(let b)):
            if a.isNaN && b.isNaN { return true }
            return a == b
        case (.currency(let dec), .decimal(let d)), (.decimal(let d), .currency(let dec)):
            guard !dec.isNaN, let rhsDec = Self.exactDecimal(from: d) else { return false }
            return dec == rhsDec
        case (.boolean(let a), .boolean(let b)):
            return a == b
        case (.date(let a), .date(let b)):
            return a == b
        case (.timeInterval(let a), .timeInterval(let b)):
            return a == b
        case (.select(let a), .select(let b)):
            return a == b
        case (.multiSelect(let a), .multiSelect(let b)):
            return a == b
        case (.color(let a), .color(let b)):
            return a == b
        case (.address(let a), .address(let b)):
            return a == b
        case (.media(let a), .media(let b)):
            return a == b
        case (.secret(let a), .secret(let b)):
            return a == b
        case (.documentRef(let a), .documentRef(let b)):
            return a == b
        case (.documentRefs(let a), .documentRefs(let b)):
            return a == b
        case (.group(let a), .group(let b)):
            return a == b
        default:
            return false
        }
    }

    public func hash(into hasher: inout Hasher) {
        switch self {
        case .empty:
            hasher.combine(0)
        case .text(let s):
            hasher.combine(1); hasher.combine(s)
        case .integer(let i):
            hasher.combine(2); hasher.combine(i)
        case .decimal(let d):
            if let numKey = canonicalNumericEqualityKey {
                hasher.combine("num_dec")
                hasher.combine(numKey)
            } else {
                hasher.combine(3); hasher.combine(d.isNaN ? Double.nan.bitPattern : d.bitPattern)
            }
        case .currency(let dec):
            if let numKey = canonicalNumericEqualityKey {
                hasher.combine("num_dec")
                hasher.combine(numKey)
            } else {
                hasher.combine(4); hasher.combine(Self.canonicalDecimalString(dec))
            }
        case .boolean(let b):
            hasher.combine(5); hasher.combine(b)
        case .date(let d):
            hasher.combine(6); hasher.combine(d)
        case .timeInterval(let sec):
            hasher.combine(7); hasher.combine(sec)
        case .select(let s):
            hasher.combine(8); hasher.combine(s)
        case .multiSelect(let arr):
            hasher.combine(9); hasher.combine(arr)
        case .color(let s):
            hasher.combine(10); hasher.combine(s)
        case .address(let addr):
            hasher.combine(16); hasher.combine(addr)
        case .media(let ref):
            hasher.combine(11); hasher.combine(ref)
        case .secret(let env):
            hasher.combine(12); hasher.combine(env)
        case .documentRef(let id):
            hasher.combine(13); hasher.combine(id)
        case .documentRefs(let ids):
            hasher.combine(14); hasher.combine(ids)
        case .group(let items):
            hasher.combine(15); hasher.combine(items)
        }
    }

    public static let maxExactInt64Double: Double = Double(Int64.max).nextDown
    public static let minExactInt64Double: Double = Double(Int64.min)

    /// Clamps any IEEE-754 `Double` (`NaN`, `±∞`, `1e30`, `2^63`) into `Int64` without trapping (`SIGTRAP`).
    public static func clampedInt64(_ value: Double) -> Int64 {
        guard !value.isNaN else { return 0 }
        if value >= maxExactInt64Double { return Int64.max }
        if value <= minExactInt64Double { return Int64.min }
        return Int64(value)
    }

    /// Clamps any IEEE-754 `Double` (`NaN`, `±∞`, `1e30`) into `Int` without trapping (`SIGTRAP`).
    public static func clampedInt(_ value: Double) -> Int {
        let c64 = clampedInt64(value)
        if c64 >= Int64(Int.max) { return Int.max }
        if c64 <= Int64(Int.min) { return Int.min }
        return Int(c64)
    }

    /// Recursively sanitizes `NaN` and `±Infinity` floating-point values into `NSNull()` so `JSONSerialization.data` never throws `NSInvalidArgumentException`.
    public static func sanitizeJSONValue(_ value: Any) -> Any {
        if let dict = value as? [String: Any] {
            var cleaned: [String: Any] = [:]
            cleaned.reserveCapacity(dict.count)
            for (k, v) in dict {
                cleaned[k] = sanitizeJSONValue(v)
            }
            return cleaned
        }
        if let arr = value as? [Any] {
            return arr.map { sanitizeJSONValue($0) }
        }
        if let dbl = value as? Double {
            return dbl.isFinite ? dbl : NSNull()
        }
        if let flt = value as? Float {
            return flt.isFinite ? flt : NSNull()
        }
        if let num = value as? NSNumber {
            if CFGetTypeID(num) == CFBooleanGetTypeID() {
                return num
            }
            let dbl = num.doubleValue
            return dbl.isFinite ? num : NSNull()
        }
        return value
    }

    public var isEmpty: Bool {
        switch self {
        case .empty:
            return true
        case .text(let s), .select(let s), .color(let s):
            return s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .address(let addr):
            return addr.isEmpty
        case .multiSelect(let items):
            return items.isEmpty
        case .documentRefs(let ids):
            return ids.isEmpty
        case .group(let items):
            return items.allSatisfy(\.isEmpty)
        default:
            return false
        }
    }

    public var decimalValue: Decimal? {
        switch self {
        case .currency(let dec):
            return dec.isNaN ? nil : dec
        case .integer(let v):
            return Decimal(v)
        case .decimal(let v):
            return Self.exactDecimal(from: v)
        case .timeInterval(let sec):
            return Self.exactDecimal(from: sec)
        case .boolean(let b):
            return b ? Decimal(1) : .zero
        case .text(let s):
            guard let norm = Self.parseFlexibleNumberString(s) else { return nil }
            return Decimal(string: norm, locale: Self.posixLocale)
        case .group(let items):
            let decs = items.compactMap(\.decimalValue)
            return decs.isEmpty ? nil : decs.reduce(.zero, +)
        default:
            return nil
        }
    }

    public var numericValue: Double? {
        switch self {
        case .integer(let v):
            return Double(v)
        case .decimal(let v):
            return v
        case .currency(let dec):
            guard !dec.isNaN else { return nil }
            return NSDecimalNumber(decimal: dec).doubleValue
        case .timeInterval(let sec):
            return sec
        case .boolean(let b):
            return b ? 1.0 : 0.0
        case .text(let s):
            return Double(s.trimmingCharacters(in: .whitespacesAndNewlines))
        case .group(let items):
            let nums = items.compactMap(\.numericValue)
            return nums.isEmpty ? nil : nums.reduce(0, +)
        default:
            return nil
        }
    }

    public var stringValue: String {
        switch self {
        case .empty:
            return ""
        case .text(let s), .select(let s), .color(let s):
            return s
        case .address(let addr):
            return addr.singleLineSummary
        case .integer(let v):
            return String(v)
        case .decimal(let v):
            if v.rounded() == v, abs(v) < 1e12 {
                return String(format: "%.2f", v)
            }
            return v.formatted(.number.precision(.fractionLength(0...4)))
        case .currency(let dec):
            var roundedWhole = Decimal()
            var src = dec
            NSDecimalRound(&roundedWhole, &src, 0, .plain)
            if roundedWhole == dec {
                return dec.formatted(.number.precision(.fractionLength(2)).grouping(.never))
            }
            return dec.formatted(.number.precision(.fractionLength(2...4)).grouping(.never))
        case .boolean(let b):
            return b ? "Yes" : "No"
        case .date(let d):
            return d.formatted(date: .abbreviated, time: .omitted)
        case .timeInterval(let seconds):
            let total = Self.clampedInt(max(0, seconds.isFinite ? seconds : 0))
            let hrs = total / 3600
            let mins = (total % 3600) / 60
            let secs = total % 60
            if hrs > 0 {
                if secs > 0 {
                    return String(format: "%dh %02dm %02ds", hrs, mins, secs)
                }
                return String(format: "%dh %02dm", hrs, mins)
            }
            return String(format: "%dm %02ds", mins, secs)
        case .multiSelect(let tags):
            return tags.joined(separator: ", ")
        case .media(let ref):
            return ref.originalFilename
        case .secret:
            return "••••••••"
        case .documentRef(let id):
            return id.uuidString
        case .documentRefs(let ids):
            return ids.map(\.uuidString).joined(separator: ", ")
        case .group(let items):
            return items
                .filter { !$0.isEmpty }
                .map(\.stringValue)
                .filter { !$0.isEmpty }
                .joined(separator: ", ")
        }
    }

    /// Full-text searchable text combining visible field value + extracted attachment/PDF OCR text
    /// (excluding `.secret` and raw `.documentRef` UUIDs).
    public var fullTextSearchableString: String {
        switch self {
        case .empty, .secret, .documentRef, .documentRefs:
            return ""
        case .media(let ref):
            if let ocr = ref.extractedOCRText?.trimmingCharacters(in: .whitespacesAndNewlines),
               !ocr.isEmpty {
                return "\(ref.originalFilename) \(ocr)"
            }
            return ref.originalFilename
        case .group(let items):
            return items
                .compactMap { item -> String? in
                    let chunk = item.fullTextSearchableString.trimmingCharacters(in: .whitespacesAndNewlines)
                    return chunk.isEmpty ? nil : chunk
                }
                .joined(separator: " ")
        default:
            return stringValue
        }
    }

    /// Removes `.secret` payloads from scalar or `.group` values before plaintext CSV, JSON, or Shortcuts export.
    public var scrubbedForPlaintextExport: FieldValue {
        switch self {
        case .secret:
            return .empty
        case .group(let items):
            let safe = items.compactMap { item -> FieldValue? in
                if case .secret = item { return nil }
                let cleaned = item.scrubbedForPlaintextExport
                return cleaned.isEmpty ? nil : cleaned
            }
            return safe.isEmpty ? .empty : .group(safe)
        default:
            return self
        }
    }

    public func formatted(for field: FieldDefinition) -> String {
        switch (field.kind, self) {
        case (_, .empty):
            return ""
        case (_, .group(let items)):
            let syntheticItemField = field.syntheticGroupItemField()
            return items
                .filter { !$0.isEmpty }
                .map { $0.formatted(for: syntheticItemField) }
                .filter { !$0.isEmpty }
                .joined(separator: ", ")
        case (.currency, .currency(let amount)):
            let code = field.configuration.currencyCode ?? "USD"
            return amount.formatted(.currency(code: code))
        case (.currency, .decimal(let amount)):
            let code = field.configuration.currencyCode ?? "USD"
            if let dec = Self.exactDecimal(from: amount) {
                return dec.formatted(.currency(code: code))
            }
            return amount.formatted(.currency(code: code))
        case (.currency, .integer(let amount)):
            let code = field.configuration.currencyCode ?? "USD"
            return Decimal(amount).formatted(.currency(code: code))
        case (.formula, .currency(let amount)), (.summary, .currency(let amount)):
            if field.configuration.formulaFormat == "percent" {
                let dbl = NSDecimalNumber(decimal: amount).doubleValue
                return String(format: "%.1f%%", dbl)
            }
            if field.configuration.formulaFormat == "integer" {
                let dbl = NSDecimalNumber(decimal: amount).doubleValue
                return String(Self.clampedInt64(dbl.rounded()))
            }
            if let code = field.configuration.currencyCode, !code.isEmpty {
                return amount.formatted(.currency(code: code))
            }
            return stringValue
        case (.formula, .decimal(let amount)), (.summary, .decimal(let amount)):
            if field.configuration.formulaFormat == "percent" {
                return String(format: "%.1f%%", amount)
            }
            if field.configuration.formulaFormat == "integer" {
                return String(Self.clampedInt64(amount.rounded()))
            }
            if let code = field.configuration.currencyCode, !code.isEmpty {
                return amount.formatted(.currency(code: code))
            }
            return stringValue
        case (.formula, .integer(let amount)), (.summary, .integer(let amount)):
            if field.configuration.formulaFormat == "percent" {
                return "\(amount)%"
            }
            if field.configuration.formulaFormat == "integer" {
                return String(amount)
            }
            if let code = field.configuration.currencyCode, !code.isEmpty {
                return Double(amount).formatted(.currency(code: code))
            }
            return stringValue
        case (.rating, .integer(let stars)):
            let clamped = max(0, min(5, Self.clampedInt(Double(stars))))
            return String(repeating: "★", count: clamped) + String(repeating: "☆", count: 5 - clamped)
        case (.rating, .decimal(let stars)):
            let clamped = max(0, min(5, Self.clampedInt(stars.rounded())))
            return String(repeating: "★", count: clamped) + String(repeating: "☆", count: 5 - clamped)
        case (.rating, .currency(let stars)):
            let dbl = NSDecimalNumber(decimal: stars).doubleValue
            let clamped = max(0, min(5, Self.clampedInt(dbl.rounded())))
            return String(repeating: "★", count: clamped) + String(repeating: "☆", count: 5 - clamped)
        default:
            return stringValue
        }
    }

    public static func parseGroupCSVCell(_ raw: String, itemKind: FieldKind) -> FieldValue {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }
        let effectiveKind = (itemKind == .group || itemKind.isComputed) ? .text : itemKind
        if effectiveKind == .image {
            let sources = extractMultipleImageSources(from: trimmed)
            let items = sources.map { FieldValue.text($0) }
            return items.isEmpty ? .empty : .group(items)
        }
        let rawTokens = splitQuotedGroupTokens(trimmed, allowSemicolonSplit: effectiveKind != .codeBlock)
        let parsed = rawTokens
            .map { parseCSVCell($0, as: effectiveKind) }
            .filter { !$0.isEmpty }
        return parsed.isEmpty ? .empty : .group(parsed)
    }

    public static func stripFormulaEscapePrefix(_ raw: String) -> String {
        CSVAndJSONCodec.stripFormulaEscapePrefixImpl(raw)
    }

    public static func parseFlexibleNumberString(_ raw: String) -> String? {
        CSVAndJSONCodec.parseFlexibleNumberStringImpl(raw, treatThreeDigitCommaAsThousands: false)
    }

    internal static func parseFlexibleNumberString(
        _ raw: String,
        treatThreeDigitCommaAsThousands: Bool
    ) -> String? {
        CSVAndJSONCodec.parseFlexibleNumberStringImpl(
            raw,
            treatThreeDigitCommaAsThousands: treatThreeDigitCommaAsThousands
        )
    }

    public static func parseDurationSeconds(_ raw: String) -> TimeInterval? {
        let trimmed = stripFormulaEscapePrefix(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !trimmed.isEmpty else { return nil }
        if let sec = Double(trimmed), sec.isFinite {
            return max(0, sec)
        }
        if trimmed.contains(":") {
            let rawParts = trimmed.split(separator: ":", omittingEmptySubsequences: false)
            let parts = rawParts.compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            if parts.count == rawParts.count {
                if parts.count == 2 { return max(0, parts[0] * 60 + parts[1]) }
                if parts.count == 3 { return max(0, parts[0] * 3600 + parts[1] * 60 + parts[2]) }
            }
        }

        // Parse human-readable unit tokens such as "1h 05m", "45m 00s", "2d 4h", "1.5h", "90s"
        let pattern = #"([0-9]+(?:\.[0-9]+)?)\s*(days?|d|hours?|hrs?|hr|h|minutes?|mins?|min|m|seconds?|secs?|sec|s)\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let nsRange = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        let matches = regex.matches(in: trimmed, options: [], range: nsRange)
        guard !matches.isEmpty else { return nil }

        // Ensure there are no unexpected alphabetic words outside matched units
        var remainder = trimmed
        for match in matches.reversed() {
            if let r = Range(match.range, in: remainder) {
                remainder.removeSubrange(r)
            }
        }
        if remainder.contains(where: { $0.isLetter || $0.isNumber }) {
            return nil
        }

        var totalSeconds: TimeInterval = 0
        for match in matches {
            guard let numRange = Range(match.range(at: 1), in: trimmed),
                  let unitRange = Range(match.range(at: 2), in: trimmed),
                  let value = Double(trimmed[numRange]),
                  value.isFinite else {
                return nil
            }
            let unit = trimmed[unitRange].lowercased()
            let multiplier: TimeInterval
            if unit.hasPrefix("d") {
                multiplier = 86_400
            } else if unit.hasPrefix("h") {
                multiplier = 3_600
            } else if unit.hasPrefix("m") {
                multiplier = 60
            } else {
                multiplier = 1
            }
            totalSeconds += value * multiplier
        }
        return max(0, totalSeconds)
    }

    public static func formatISODateOnly(_ date: Date) -> String {
        CSVAndJSONCodec.formatISODateOnlyImpl(date)
    }

    public static func parseStarGlyphRating(_ raw: String) -> Int64? {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, cleaned.count <= 32 else { return nil }
        var filled: Int64 = 0
        var sawStarGlyph = false
        for ch in cleaned {
            if ch == "★" || ch == "⭐" || ch == "⭑" {
                filled += 1
                sawStarGlyph = true
            } else if ch == "☆" || ch == "✩" || ch == "⭒" || ch.isWhitespace {
                if !ch.isWhitespace { sawStarGlyph = true }
            } else {
                return nil
            }
        }
        guard sawStarGlyph else { return nil }
        return max(0, min(5, filled))
    }

    public static func parseCSVCell(_ raw: String, as kind: FieldKind, groupItemKind: FieldKind = .text) -> FieldValue {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }
        let unescaped = stripFormulaEscapePrefix(trimmed)
        switch kind {
        case .group:
            return parseGroupCSVCell(trimmed, itemKind: groupItemKind)
        case .rating:
            guard unescaped.count <= 128 else { return .empty }
            if let stars = parseStarGlyphRating(unescaped) {
                return .integer(stars)
            }
            if let i = Int64(unescaped) {
                return .integer(max(0, min(5, i)))
            }
            if let normalized = parseFlexibleNumberString(unescaped),
               let d = Double(normalized),
               d.isFinite {
                return .integer(max(0, min(5, clampedInt64(d.rounded()))))
            }
            return .empty
        case .integer:
            guard unescaped.count <= 128 else { return .empty }
            if let i = Int64(unescaped) { return .integer(i) }
            if let normalized = parseFlexibleNumberString(unescaped, treatThreeDigitCommaAsThousands: true),
               let d = Double(normalized),
               d.isFinite {
                return .integer(clampedInt64(d.rounded()))
            }
            return .empty
        case .currency:
            guard trimmed.count <= 128 else { return .empty }
            if let normalized = parseFlexibleNumberString(trimmed),
               let dec = Decimal(string: normalized, locale: posixLocale),
               !dec.isNaN {
                return .currency(dec)
            }
            return .empty
        case .decimal:
            guard trimmed.count <= 128 else { return .empty }
            if let normalized = parseFlexibleNumberString(trimmed),
               let d = Double(normalized),
               d.isFinite {
                return .decimal(d)
            }
            return .empty
        case .checkbox:
            let lower = unescaped.lowercased()
            return .boolean(["true", "yes", "1", "y", "checked", "done"].contains(lower))
        case .date:
            if let d = Self.parseCachedCSVDate(unescaped) {
                return .date(d)
            }
            return .empty
        case .timeInterval:
            guard unescaped.count <= 128 else { return .empty }
            if let sec = parseDurationSeconds(unescaped) {
                return .timeInterval(sec)
            }
            return .empty
        case .select:
            return .select(unescaped)
        case .multiSelect:
            let tags = unescaped
                .split(whereSeparator: { $0 == "," || $0 == ";" || $0 == "|" })
                .map { stripFormulaEscapePrefix($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
                .filter { !$0.isEmpty }
            return tags.isEmpty ? .empty : .multiSelect(tags)
        case .color:
            return .color(unescaped)
        case .address:
            let parsed = AddressFieldValue.parse(from: unescaped)
            return parsed.isEmpty ? .empty : .address(parsed)
        case .image:
            if decodeInlineDataImageURI(unescaped) != nil {
                return .text(unescaped)
            }
            if let url = normalizedRemoteImageURL(from: unescaped) {
                return .text(url.absoluteString)
            }
            return .empty
        case .attachment:
            return .empty
        case .text, .multilineText, .codeBlock, .barcode, .url, .email, .phone:
            return .text(unescaped)
        default:
            return .text(unescaped)
        }
    }

    private static func parseCachedCSVDate(_ raw: String) -> Date? {
        CSVAndJSONCodec.parseFlexibleCalendarDate(raw)
    }
}

// MARK: - Craft-Style Code Block Language & Deterministic Syntax Tokenizer

public enum CodeBlockLanguage: String, Codable, CaseIterable, Sendable, Identifiable {
    case auto
    case swift
    case typescript
    case javascript
    case python
    case sql
    case shell
    case rust
    case go
    case json
    case css
    case html
    case yaml
    case plain

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: return "Auto-Detect"
        case .swift: return "Swift"
        case .typescript: return "TypeScript"
        case .javascript: return "JavaScript"
        case .python: return "Python"
        case .sql: return "SQL"
        case .shell: return "Shell / cURL"
        case .rust: return "Rust"
        case .go: return "Go"
        case .json: return "JSON"
        case .css: return "CSS / Tokens"
        case .html: return "HTML / XML"
        case .yaml: return "YAML"
        case .plain: return "Plain Code"
        }
    }

    public var badgeLabel: String {
        switch self {
        case .auto: return "CODE"
        case .swift: return "Swift"
        case .typescript: return "TypeScript"
        case .javascript: return "JavaScript"
        case .python: return "Python"
        case .sql: return "SQL"
        case .shell: return "Shell"
        case .rust: return "Rust"
        case .go: return "Go"
        case .json: return "JSON"
        case .css: return "CSS"
        case .html: return "HTML"
        case .yaml: return "YAML"
        case .plain: return "Code"
        }
    }

    public var accentHex: String {
        switch self {
        case .auto, .plain: return "#6366F1"
        case .swift: return "#F05138"
        case .typescript: return "#3178C6"
        case .javascript: return "#D97706"
        case .python: return "#2563EB"
        case .sql: return "#0284C7"
        case .shell: return "#10B981"
        case .rust: return "#C2410C"
        case .go: return "#00ADD8"
        case .json: return "#7C3AED"
        case .css: return "#AF52DE"
        case .html: return "#EA580C"
        case .yaml: return "#0D9488"
        }
    }

    public static func fromAlias(_ raw: String?) -> CodeBlockLanguage? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !trimmed.isEmpty else { return nil }
        if let direct = CodeBlockLanguage(rawValue: trimmed) { return direct }
        switch trimmed {
        case "ts", "tsx": return .typescript
        case "js", "jsx": return .javascript
        case "py": return .python
        case "sqlite", "postgres", "postgresql", "fts5": return .sql
        case "sh", "bash", "zsh", "curl", "cli": return .shell
        case "rs": return .rust
        case "golang": return .go
        case "jsonc": return .json
        case "scss", "tokens", "swiftui": return .css
        case "xml", "svg": return .html
        case "yml": return .yaml
        case "text", "txt": return .plain
        default: return nil
        }
    }

    public static func detect(from code: String) -> CodeBlockLanguage {
        let sample = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sample.isEmpty else { return .plain }
        let upper = sample.uppercased()

        if sample.hasPrefix("#!/") || sample.hasPrefix("curl ") || sample.contains("\ncurl ") || sample.hasPrefix("xcrun ") || sample.hasPrefix("xcodebuild ") {
            return .shell
        }
        if sample.hasPrefix("{") && sample.hasSuffix("}") && sample.contains("\":") {
            return .json
        }
        if upper.hasPrefix("SELECT ") || upper.hasPrefix("PRAGMA ") || upper.hasPrefix("CREATE TABLE") || upper.hasPrefix("INSERT INTO") || upper.hasPrefix("WITH ") {
            return .sql
        }
        if sample.contains("pub fn ") || sample.contains("#[inline]") || sample.contains("&mut self") || sample.contains("let mut ") {
            return .rust
        }
        if sample.contains("public actor ") || sample.contains("extension View") || sample.contains("import SwiftUI") || sample.contains("import Foundation") || sample.contains("guard ") || sample.contains("URLRequest(") || sample.contains("@MainActor") {
            return .swift
        }
        if sample.contains("export async function") || sample.contains(": Promise<") || sample.contains("interface ") || sample.contains("Uint8Array") {
            return .typescript
        }
        if sample.contains(":root {") || sample.contains("--surface-") || sample.contains("font-variant-numeric:") || sample.contains("@media ") {
            return .css
        }
        if sample.hasPrefix("def ") || sample.contains("\ndef ") || sample.hasPrefix("async def ") {
            return .python
        }
        if sample.hasPrefix("func ") && sample.contains(":=") {
            return .go
        }
        return .swift
    }
}

public enum CodeBlockTokenKind: Sendable, Equatable {
    case plain
    case keyword
    case string
    case comment
    case number
    case typeOrDecorator
}

public struct CodeBlockTokenSpan: Sendable, Equatable {
    public let text: String
    public let kind: CodeBlockTokenKind

    public init(text: String, kind: CodeBlockTokenKind) {
        self.text = text
        self.kind = kind
    }
}

public struct CodeBlockParsedContent: Sendable, Equatable {
    public let code: String
    public let explicitFenceLanguage: CodeBlockLanguage?
    public let resolvedLanguage: CodeBlockLanguage

    public var lines: [String] {
        guard !code.isEmpty else { return [""] }
        return code.components(separatedBy: "\n")
    }

    /// Parses optional fenced ```` ```lang\n...\n``` ```` headers cleanly while falling back to `configuredLanguage` or heuristic detection.
    public static func parse(raw: String, configuredLanguage: String? = nil) -> CodeBlockParsedContent {
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n")
        var explicitLang: CodeBlockLanguage?
        var cleanBody = normalized

        if normalized.hasPrefix("```") {
            let parts = normalized.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
            if let firstLine = parts.first {
                let tag = String(firstLine.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                explicitLang = CodeBlockLanguage.fromAlias(tag)
                if parts.count > 1 {
                    var remainder = String(parts[1])
                    if remainder.hasSuffix("\n```") {
                        remainder = String(remainder.dropLast(4))
                    } else if remainder.hasSuffix("```") {
                        remainder = String(remainder.dropLast(3))
                    }
                    cleanBody = remainder
                } else {
                    cleanBody = ""
                }
            }
        }

        let configLang = CodeBlockLanguage.fromAlias(configuredLanguage)
        let resolved: CodeBlockLanguage
        if let explicitLang, explicitLang != .auto {
            resolved = explicitLang
        } else if let configLang, configLang != .auto {
            resolved = configLang
        } else {
            resolved = CodeBlockLanguage.detect(from: cleanBody)
        }

        return CodeBlockParsedContent(
            code: cleanBody,
            explicitFenceLanguage: explicitLang,
            resolvedLanguage: resolved
        )
    }

    /// Encodes `code` with an optional per-document language override fence when `overrideLanguage` differs from field configuration.
    public static func encode(code: String, overrideLanguage: CodeBlockLanguage?) -> String {
        let stripped = parse(raw: code).code
        guard !stripped.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            if let overrideLanguage, overrideLanguage != .auto {
                return "```\(overrideLanguage.rawValue)\n"
            }
            return ""
        }
        guard let overrideLanguage, overrideLanguage != .auto else {
            return stripped
        }
        return "```\(overrideLanguage.rawValue)\n\(stripped)\n```"
    }
}

public enum CodeBlockSyntaxTokenizer {
    private static let commonKeywords: Set<String> = [
        // Swift / Rust / Go / TS / Python
        "actor", "async", "await", "break", "case", "catch", "class", "const", "continue",
        "def", "default", "defer", "do", "else", "enum", "export", "extension", "false",
        "fn", "for", "from", "func", "function", "guard", "if", "impl", "import", "in",
        "inout", "interface", "let", "match", "mut", "mutating", "nil", "null", "package",
        "private", "protocol", "pub", "public", "repeat", "return", "self", "Self", "some",
        "static", "struct", "switch", "throw", "throws", "true", "try", "type", "typealias",
        "var", "where", "while",
        // SQL
        "SELECT", "FROM", "WHERE", "JOIN", "LEFT", "INNER", "ON", "AND", "OR", "NOT", "IN",
        "ORDER", "BY", "GROUP", "LIMIT", "INSERT", "INTO", "VALUES", "UPDATE", "SET",
        "DELETE", "CREATE", "TABLE", "INDEX", "PRAGMA", "AS", "ASC", "DESC", "WITH",
        // Shell / cURL
        "curl", "set", "echo", "fi", "done", "then", "elif", "xcrun", "xcodebuild", "sqlite3", "zstd"
    ]

    public static func tokenizeLine(_ line: String, language: CodeBlockLanguage) -> [CodeBlockTokenSpan] {
        guard !line.isEmpty else { return [CodeBlockTokenSpan(text: "", kind: .plain)] }
        let chars = Array(line)
        let count = chars.count
        var spans: [CodeBlockTokenSpan] = []
        var plainBuffer = ""

        func flushPlain() {
            if !plainBuffer.isEmpty {
                spans.append(CodeBlockTokenSpan(text: plainBuffer, kind: .plain))
                plainBuffer.removeAll(keepingCapacity: true)
            }
        }

        var i = 0
        while i < count {
            let ch = chars[i]

            // 1. Line comments: `//`, `--` (SQL/CSS custom prop check), or `#` (Shell/Python/YAML, excluding `#HEX` colors & `#[attr]`)
            if ch == "/" && i + 1 < count && (chars[i + 1] == "/" || chars[i + 1] == "*") {
                flushPlain()
                spans.append(CodeBlockTokenSpan(text: String(chars[i..<count]), kind: .comment))
                break
            }
            if ch == "-" && i + 1 < count && chars[i + 1] == "-" && language == .sql {
                flushPlain()
                spans.append(CodeBlockTokenSpan(text: String(chars[i..<count]), kind: .comment))
                break
            }
            if ch == "#" && (language == .shell || language == .python || language == .yaml) {
                if i == 0 || chars[i - 1].isWhitespace {
                    flushPlain()
                    spans.append(CodeBlockTokenSpan(text: String(chars[i..<count]), kind: .comment))
                    break
                }
            }

            // 2. Quoted strings `"..."` or `'...'`
            if ch == "\"" || ch == "'" {
                flushPlain()
                let quote = ch
                var j = i + 1
                while j < count {
                    if chars[j] == "\\" {
                        j += 2
                        continue
                    }
                    if chars[j] == quote {
                        j += 1
                        break
                    }
                    j += 1
                }
                spans.append(CodeBlockTokenSpan(text: String(chars[i..<min(j, count)]), kind: .string))
                i = min(j, count)
                continue
            }

            // 3. Attributes / decorators / Shell env vars / CSS vars: `@MainActor`, `#[inline]`, `$TOKEN`, `--var-name`
            if (ch == "@" || ch == "$") && i + 1 < count && (chars[i + 1].isLetter || chars[i + 1] == "_") {
                flushPlain()
                var j = i + 1
                while j < count && (chars[j].isLetter || chars[j].isNumber || chars[j] == "_" || chars[j] == "-") {
                    j += 1
                }
                spans.append(CodeBlockTokenSpan(text: String(chars[i..<j]), kind: .typeOrDecorator))
                i = j
                continue
            }
            if ch == "#" && i + 1 < count && chars[i + 1] == "[" {
                flushPlain()
                var j = i + 2
                while j < count && chars[j] != "]" { j += 1 }
                if j < count { j += 1 }
                spans.append(CodeBlockTokenSpan(text: String(chars[i..<j]), kind: .typeOrDecorator))
                i = j
                continue
            }

            // 4. Hex color literals `#7C3AED` or CSS custom properties `--token-name`
            if ch == "-" && i + 2 < count && chars[i + 1] == "-" && chars[i + 2].isLetter {
                flushPlain()
                var j = i + 2
                while j < count && (chars[j].isLetter || chars[j].isNumber || chars[j] == "-") {
                    j += 1
                }
                spans.append(CodeBlockTokenSpan(text: String(chars[i..<j]), kind: .typeOrDecorator))
                i = j
                continue
            }

            // 5. Identifiers, Keywords, and UpperCamelCase Types
            if ch.isLetter || ch == "_" {
                var j = i + 1
                while j < count && (chars[j].isLetter || chars[j].isNumber || chars[j] == "_") {
                    j += 1
                }
                let word = String(chars[i..<j])
                if commonKeywords.contains(word) || (language == .sql && commonKeywords.contains(word.uppercased())) {
                    flushPlain()
                    spans.append(CodeBlockTokenSpan(text: word, kind: .keyword))
                } else if let first = word.first, first.isUppercase, word.contains(where: \.isLowercase) {
                    flushPlain()
                    spans.append(CodeBlockTokenSpan(text: word, kind: .typeOrDecorator))
                } else {
                    plainBuffer.append(word)
                }
                i = j
                continue
            }

            // 6. Numbers & CLI flags (`-X`, `-H`, `--cert`)
            if ch.isNumber {
                flushPlain()
                var j = i + 1
                while j < count && (chars[j].isNumber || chars[j] == "." || chars[j] == "_" || chars[j] == "x" || chars[j] == "f") {
                    j += 1
                }
                spans.append(CodeBlockTokenSpan(text: String(chars[i..<j]), kind: .number))
                i = j
                continue
            }
            if ch == "-" && language == .shell && (i == 0 || chars[i - 1].isWhitespace) && i + 1 < count && (chars[i + 1].isLetter || chars[i + 1] == "-") {
                flushPlain()
                var j = i + 1
                while j < count && !chars[j].isWhitespace && chars[j] != "=" {
                    j += 1
                }
                spans.append(CodeBlockTokenSpan(text: String(chars[i..<j]), kind: .keyword))
                i = j
                continue
            }

            plainBuffer.append(ch)
            i += 1
        }

        flushPlain()
        return spans
    }
}
