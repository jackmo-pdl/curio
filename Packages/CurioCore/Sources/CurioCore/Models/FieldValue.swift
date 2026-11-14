import Foundation

/// All structured field kinds supported by Curio (clean-room parity with Collections Database).
public enum FieldKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case text
    case multilineText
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
    case color
    case image
    case secret
    case documentReference
    case documents
    case inverseRelationship
    case formula
    case summary

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .text: return "Text"
        case .multilineText: return "Rich / Long Text"
        case .integer: return "Integer Number"
        case .decimal: return "Decimal Number"
        case .currency: return "Currency"
        case .checkbox: return "Checkbox"
        case .rating: return "Rating"
        case .date: return "Date"
        case .timeInterval: return "Duration / Time Unit"
        case .select: return "List Item"
        case .multiSelect: return "Set"
        case .url: return "URL / Link"
        case .email: return "Email"
        case .phone: return "Phone"
        case .color: return "Color Swatch"
        case .image: return "Picture / Cover"
        case .secret: return "Encrypted Password"
        case .documentReference: return "Document"
        case .documents: return "Documents"
        case .inverseRelationship: return "Inverse Relationship"
        case .formula: return "Formula"
        case .summary: return "Summary"
        }
    }

    /// Concise 1-line subtitle clarifying unobvious database field terminology.
    public var shortSubtitle: String {
        switch self {
        case .text: return "Single-line text, title, or identifier"
        case .multilineText: return "Multi-paragraph notes or description"
        case .integer: return "Whole number (e.g. pages, year, quantity)"
        case .decimal: return "Floating-point number (e.g. weight, score)"
        case .currency: return "Monetary amount formatted by currency"
        case .checkbox: return "Yes / No boolean switch"
        case .rating: return "Interactive 0 to 5 star rating"
        case .date: return "Calendar date"
        case .timeInterval: return "Elapsed duration in hours, minutes, and seconds"
        case .select: return "Pick a single option from inline choices or a shared List"
        case .multiSelect: return "Pick multiple tags/items from inline choices or a shared List"
        case .url: return "Clickable web or app URL"
        case .email: return "Clickable email address"
        case .phone: return "Telephone number"
        case .color: return "Visual color swatch & hex code"
        case .image: return "Cover art, icon, or photo stored in MediaVault"
        case .secret: return "AES-256-GCM encrypted secret gated by Touch ID"
        case .documentReference: return "Link to 1 record in another (or this) collection"
        case .documents: return "Link to multiple records in another (or this) collection"
        case .inverseRelationship: return "Automatic backlinks from records that link here"
        case .formula: return "Live computed value using fields, math, logic & lookups"
        case .summary: return "Rollup aggregate (Sum, Avg, Count…) across linked records"
        }
    }

    /// Plain-English tooltip explanation for advanced & unobvious field types.
    public var tooltipExplanation: String {
        switch self {
        case .select:
            return "A List Item field lets each document choose exactly ONE option (such as a Status or Billing Cycle). Options can live directly on this field or come from a reusable Shared List (Settings → Lists) shared across collections. It also powers Kanban Board columns."
        case .multiSelect:
            return "A Set field lets a document hold MULTIPLE distinct items or tags at once (no duplicates), each with its own color badge. Like List Item, a Set can use field-specific options or a Shared List."
        case .documentReference:
            return "A Document (Doc Ref) field creates a many-to-one link pointing to a single document in a target collection. Clicking the linked title in the inspector jumps straight to that record, and Formulas can read its fields via {Field.TargetField} or REF()."
        case .documents:
            return "A Documents field links one document to an ordered list of MANY documents in a target collection—ideal for multi-author books, project tasks, or related items."
        case .inverseRelationship:
            return "An Inverse Relationship automatically lists every document from another collection whose Document or Documents field points to this record. You never have to maintain both sides by hand—linking Book → Author automatically updates Author's Books relationship."
        case .summary:
            return "A Summary (Rollup) field aggregates values across all records connected through a Document, Documents, or Inverse Relationship field—computing Count, Filled, Sum, Average, Min, Max, or % Checked automatically."
        case .formula:
            return "A Formula field computes a live result from other fields on the same document or across linked documents. Reference fields in curly braces like {Amount} * 12, traverse links with {Author.Country}, or call functions like IF(), ROUND(), DAYS_SINCE(), CONTAINS(), and LINK_SUM()."
        case .secret:
            return "Encrypts sensitive passwords, tokens, or recovery keys at rest using 256-bit AES-GCM tied to your macOS Keychain, requiring Touch ID or your login password to reveal."
        case .timeInterval:
            return "Stores an elapsed duration (hours, minutes, seconds) or recurring time unit for workouts, media runtimes, or billing cycles."
        default:
            return shortSubtitle
        }
    }

    /// Concrete example shown inside the `?` tooltip popover.
    public var tooltipExample: String? {
        switch self {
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
        case .summary:
            return "Example: In Authors, Sum \"Pages\" across the \"Books\" relationship"
        case .formula:
            return "IF({Duration} == \"Month\", {Amount} * 12, {Amount})\n{Author.Nationality}\nROUND({Price} * 1.0825, 2)"
        default:
            return nil
        }
    }

    public static var listsAndSetsCases: [FieldKind] {
        [.select, .multiSelect]
    }

    public static var advancedRelationalAndComputedCases: [FieldKind] {
        [.documentReference, .documents, .inverseRelationship, .summary, .formula]
    }

    public static var standardFieldCases: [FieldKind] {
        [
            .text, .multilineText, .integer, .decimal, .currency,
            .checkbox, .rating, .date, .timeInterval,
            .image, .url, .email, .phone, .color, .secret
        ]
    }

    /// Unified `All Fields` catalog order matching Collections Database's clean single-list layout.
    public static var allFieldsCatalogOrder: [FieldKind] {
        [
            .text,
            .multilineText,
            .integer,
            .decimal,
            .currency,
            .checkbox,
            .image,
            .select,
            .multiSelect,
            .date,
            .timeInterval,
            .rating,
            .email,
            .url,
            .phone,
            .color,
            .documentReference,
            .documents,
            .inverseRelationship,
            .formula,
            .summary,
            .secret
        ]
    }

    /// Returns `true` only for field types whose behavior isn't self-evident from their name alone,
    /// avoiding `"i"` button clutter on obvious types like Text, Integer, Date, Email, URL, or Phone.
    public var needsFieldsCatalogInfoButton: Bool {
        switch self {
        case .select, .multiSelect, .timeInterval,
             .documentReference, .documents, .inverseRelationship,
             .formula, .summary, .secret:
            return true
        default:
            return false
        }
    }

    public var symbolName: String {
        switch self {
        case .text: return "textformat"
        case .multilineText: return "text.alignleft"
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
        case .color: return "paintpalette"
        case .image: return "photo"
        case .secret: return "key.fill"
        case .documentReference: return "arrow.turn.up.right"
        case .documents: return "square.stack.3d.up"
        case .inverseRelationship: return "arrow.triangle.branch"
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

/// Content-addressed media asset reference stored safely outside SQLite pages.
public struct MediaReference: Codable, Hashable, Sendable {
    public var sha256: String
    public var fileExtension: String
    public var originalFilename: String
    public var width: Int
    public var height: Int
    public var byteSize: Int

    public init(
        sha256: String,
        fileExtension: String,
        originalFilename: String,
        width: Int = 0,
        height: Int = 0,
        byteSize: Int = 0
    ) {
        self.sha256 = sha256
        self.fileExtension = fileExtension
        self.originalFilename = originalFilename
        self.width = width
        self.height = height
        self.byteSize = byteSize
    }

    public var relativeFileName: String {
        "\(sha256).\(fileExtension)"
    }

    public var relativeThumbnailName: String {
        "\(sha256)_thumb.jpg"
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

/// Strongly-typed value union implementing Curio's runtime value protocols
/// (string conversion, numeric projection, comparable ordering, emptiness).
public enum FieldValue: Codable, Hashable, Sendable {
    case empty
    case text(String)
    case integer(Int64)
    case decimal(Double)
    case boolean(Bool)
    case date(Date)
    case timeInterval(TimeInterval)
    case select(String)
    case multiSelect([String])
    case color(String)
    case media(MediaReference)
    case secret(EncryptedSecretEnvelope)
    case documentRef(UUID)
    case documentRefs([UUID])

    public var isEmpty: Bool {
        switch self {
        case .empty:
            return true
        case .text(let s), .select(let s), .color(let s):
            return s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .multiSelect(let items):
            return items.isEmpty
        case .documentRefs(let ids):
            return ids.isEmpty
        default:
            return false
        }
    }

    public var numericValue: Double? {
        switch self {
        case .integer(let v):
            return Double(v)
        case .decimal(let v):
            return v
        case .timeInterval(let sec):
            return sec
        case .boolean(let b):
            return b ? 1.0 : 0.0
        case .text(let s):
            return Double(s.trimmingCharacters(in: .whitespacesAndNewlines))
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
        case .integer(let v):
            return String(v)
        case .decimal(let v):
            if v.rounded() == v, abs(v) < 1e12 {
                return String(format: "%.2f", v)
            }
            return v.formatted(.number.precision(.fractionLength(0...4)))
        case .boolean(let b):
            return b ? "Yes" : "No"
        case .date(let d):
            return d.formatted(date: .abbreviated, time: .omitted)
        case .timeInterval(let seconds):
            let total = Int(max(0, seconds))
            let hrs = total / 3600
            let mins = (total % 3600) / 60
            let secs = total % 60
            if hrs > 0 {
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
        }
    }

    public func formatted(for field: FieldDefinition) -> String {
        switch (field.kind, self) {
        case (_, .empty):
            return ""
        case (.currency, .decimal(let amount)):
            let code = field.configuration.currencyCode ?? "USD"
            return amount.formatted(.currency(code: code))
        case (.currency, .integer(let amount)):
            let code = field.configuration.currencyCode ?? "USD"
            return Double(amount).formatted(.currency(code: code))
        case (.formula, .decimal(let amount)), (.summary, .decimal(let amount)):
            if field.configuration.formulaFormat == "percent" {
                return String(format: "%.1f%%", amount)
            }
            if field.configuration.formulaFormat == "integer" {
                return String(Int64(amount.rounded()))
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
            let clamped = max(0, min(5, Int(stars)))
            return String(repeating: "★", count: clamped) + String(repeating: "☆", count: 5 - clamped)
        case (.rating, .decimal(let stars)):
            let clamped = max(0, min(5, Int(stars.rounded())))
            return String(repeating: "★", count: clamped) + String(repeating: "☆", count: 5 - clamped)
        default:
            return stringValue
        }
    }

    public static func parseCSVCell(_ raw: String, as kind: FieldKind) -> FieldValue {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }
        switch kind {
        case .integer, .rating:
            if let i = Int64(trimmed) { return .integer(i) }
            if let d = Double(trimmed) { return .integer(Int64(d.rounded())) }
            return .empty
        case .decimal, .currency:
            let cleaned = trimmed.replacingOccurrences(
                of: "[^0-9.-]",
                with: "",
                options: .regularExpression
            )
            if let d = Double(cleaned) { return .decimal(d) }
            return .empty
        case .checkbox:
            let lower = trimmed.lowercased()
            return .boolean(["true", "yes", "1", "y", "checked", "done"].contains(lower))
        case .date:
            let iso = ISO8601DateFormatter()
            if let d = iso.date(from: trimmed) { return .date(d) }
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            for fmt in ["yyyy-MM-dd", "MM/dd/yyyy", "dd/MM/yyyy", "MMM d, yyyy", "yyyy/MM/dd"] {
                df.dateFormat = fmt
                if let d = df.date(from: trimmed) { return .date(d) }
            }
            return .text(trimmed)
        case .timeInterval:
            if let sec = Double(trimmed) { return .timeInterval(sec) }
            let parts = trimmed.split(separator: ":").compactMap { Double($0) }
            if parts.count == 2 { return .timeInterval(parts[0] * 60 + parts[1]) }
            if parts.count == 3 { return .timeInterval(parts[0] * 3600 + parts[1] * 60 + parts[2]) }
            return .empty
        case .select:
            return .select(trimmed)
        case .multiSelect:
            let tags = trimmed
                .split(whereSeparator: { $0 == "," || $0 == ";" || $0 == "|" })
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            return tags.isEmpty ? .empty : .multiSelect(tags)
        case .color:
            return .color(trimmed)
        case .text, .multilineText, .url, .email, .phone:
            return .text(trimmed)
        default:
            return .text(trimmed)
        }
    }
}
