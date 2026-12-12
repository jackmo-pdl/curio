import Foundation

/// All structured field kinds supported by Curio (24 field types including `Code Block` and repeating `Group` fields).
public enum FieldKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case text
    case multilineText
    case codeBlock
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
    case group
    case formula
    case summary

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .text: return "Text"
        case .multilineText: return "Rich / Long Text"
        case .codeBlock: return "Code Block"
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
        case .group: return "Group"
        case .formula: return "Formula"
        case .summary: return "Summary"
        }
    }

    /// Concise 1-line subtitle clarifying unobvious database field terminology.
    public var shortSubtitle: String {
        switch self {
        case .text: return "Single-line text, title, or identifier"
        case .multilineText: return "Multi-paragraph notes or description"
        case .codeBlock: return "Syntax-highlighted monospaced code block with language & copy"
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
        case .group: return "Fixed or dynamic list of repeating values"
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
        case .group:
            return "Example: \"Phone Numbers\" (Dynamic Group of Phone) or \"Dimensions\" (Fixed 3 Decimal fields)"
        case .summary:
            return "Example: In Authors, Sum \"Pages\" across the \"Books\" relationship"
        case .formula:
            return "IF({Duration} == \"Month\", {Amount} * 12, {Amount})\n{Author.Nationality}\nROUND({Price} * 1.0825, 2)"
        case .codeBlock:
            return "Example: \"Source Code\", \"cURL Request\", or \"SwiftUI Token\""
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
            .text, .multilineText, .codeBlock, .integer, .decimal, .currency,
            .checkbox, .rating, .date, .timeInterval,
            .image, .url, .email, .phone, .color, .secret
        ]
    }

    /// All non-computed, non-nested-group item kinds supported inside a `FieldKind.group` field.
    public static var allowedGroupItemKinds: [FieldKind] {
        [
            .text,
            .multilineText,
            .codeBlock,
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
            .secret
        ]
    }

    /// Unified `All Fields` catalog order (24 field types).
    public static var allFieldsCatalogOrder: [FieldKind] {
        [
            .text,
            .multilineText,
            .codeBlock,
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
        case .select, .multiSelect, .timeInterval, .codeBlock,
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
        case .multilineText: return "text.alignleft"
        case .codeBlock: return "curlybraces"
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
/// (string conversion, numeric projection, comparable ordering, emptiness, and repeating groups).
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
    indirect case group([FieldValue])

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
        case .group(let items):
            return items.allSatisfy(\.isEmpty)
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
        case .group(let items):
            return items
                .filter { !$0.isEmpty }
                .map(\.stringValue)
                .filter { !$0.isEmpty }
                .joined(separator: " • ")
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
                .joined(separator: " • ")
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

    public static func parseGroupCSVCell(_ raw: String, itemKind: FieldKind) -> FieldValue {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }
        let rawTokens: [String]
        if trimmed.contains("•") {
            rawTokens = trimmed.components(separatedBy: "•")
        } else if trimmed.contains(";") {
            rawTokens = trimmed.components(separatedBy: ";")
        } else {
            rawTokens = [trimmed]
        }
        let effectiveKind = (itemKind == .group || itemKind.isComputed) ? .text : itemKind
        let parsed = rawTokens
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { parseCSVCell($0, as: effectiveKind) }
            .filter { !$0.isEmpty }
        return parsed.isEmpty ? .empty : .group(parsed)
    }

    public static func parseCSVCell(_ raw: String, as kind: FieldKind, groupItemKind: FieldKind = .text) -> FieldValue {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }
        switch kind {
        case .group:
            return parseGroupCSVCell(trimmed, itemKind: groupItemKind)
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
        case .text, .multilineText, .codeBlock, .url, .email, .phone:
            return .text(trimmed)
        default:
            return .text(trimmed)
        }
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
