import Foundation

// MARK: - 1. Cross-Platform Shortcuts Host Store Protocol & Runtime Registry

/// Platform-agnostic host interface implemented by both macOS `WorkspaceStore` and iOS/iPadOS `MobileWorkspaceStore`
/// so `CurioAppIntents` runs identically across Mac, iPhone, and iPad without exposing iCloud Shortcut graphs to locked vaults.
@MainActor
public protocol CurioShortcutsHostStore: AnyObject {
    func shortcutsCollections() -> [CollectionSchema]
    func shortcutsFields(for collectionID: UUID) -> [FieldDefinition]
    func shortcutsDocuments(in collectionID: UUID) -> [DocumentRecord]
    func shortcutsFormulaContext() -> FormulaEvaluationContext
    func shortcutsIsCollectionUnlocked(_ collection: CollectionSchema) -> Bool
    func shortcutsAuthenticateBiometrics(reason: String) async -> Bool
    func shortcutsFindCollection(matching token: String) -> CollectionSchema?
    func shortcutsFindDocument(matching token: String, in collectionID: UUID?) -> DocumentRecord?

    @discardableResult
    func shortcutsCreateDocument(
        in collectionID: UUID,
        primaryTitle: String?,
        namedFields: [String: String],
        isPinned: Bool
    ) throws -> DocumentRecord

    @discardableResult
    func shortcutsAutoFillDocument(
        in collectionID: UUID,
        query: String
    ) async throws -> DocumentRecord

    @discardableResult
    func shortcutsUpdateDocument(
        id: UUID,
        namedFields: [String: String],
        isPinned: Bool?
    ) throws -> DocumentRecord

    func shortcutsDeleteDocument(id: UUID) throws

    @discardableResult
    func shortcutsCreateCollection(
        name: String,
        templateID: String?
    ) throws -> CollectionSchema

    func shortcutsOpenCollection(id: UUID, openCharts: Bool)
    func shortcutsOpenDocument(id: UUID)

    func shortcutsExportSpreadsheet(
        collectionID: UUID,
        format: SpreadsheetExportFormat
    ) throws -> (filename: String, mimeType: String, content: String)

    @discardableResult
    func shortcutsUpsertSpreadsheet(
        data: Data,
        into collectionID: UUID,
        addNewColumns: Bool
    ) throws -> SpreadsheetUpsertPlan
}

@MainActor
extension CurioShortcutsHostStore {
    public func shortcutsOpenCollection(id: UUID) {
        shortcutsOpenCollection(id: id, openCharts: false)
    }

    public func shortcutsCollection(id: UUID) -> CollectionSchema? {
        shortcutsCollections().first { $0.id == id }
    }

    /// Collections eligible to appear in Shortcuts entity pickers (excludes `.disabled` and locked/`localOnly` collections unless `.requireBiometrics`).
    public func shortcutsEligibleCollections() -> [CollectionSchema] {
        shortcutsCollections().filter { col in
            switch col.effectiveShortcutsPolicy {
            case .disabled:
                return false
            case .requireBiometrics:
                return true
            case .allowed:
                return shortcutsIsCollectionUnlocked(col)
            }
        }
    }

    public func shortcutsDocument(id: UUID) -> DocumentRecord? {
        let ctx = shortcutsFormulaContext()
        if let hit = ctx.documentsByID[id] {
            return hit
        }
        for col in shortcutsCollections() {
            if let hit = shortcutsDocuments(in: col.id).first(where: { $0.id == id }) {
                return hit
            }
        }
        return nil
    }

    /// Default collection lookup supporting UUIDs, Blind Alias codes (`CUR-XXXX`), exact names, slugs, and substrings.
    public func shortcutsFindCollection(matching token: String) -> CollectionSchema? {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let pool = shortcutsEligibleCollections()

        if let uuid = UUID(uuidString: trimmed),
           let hit = pool.first(where: { $0.id == uuid }) {
            return hit
        }
        let upper = trimmed.uppercased()
        if let byAlias = pool.first(where: { $0.shortcutsAliasCode.uppercased() == upper }) {
            return byAlias
        }
        if let exact = pool.first(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return exact
        }
        let slug = trimmed.lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
        if let bySlug = pool.first(where: {
            $0.name.lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression) == slug
        }) {
            return bySlug
        }
        return pool.first { $0.name.localizedCaseInsensitiveContains(trimmed) }
    }

    /// Default document lookup supporting UUIDs, Blind Alias (`DOC-XXXXXX`), Short IDs, and titles across eligible collections.
    public func shortcutsFindDocument(matching token: String, in collectionID: UUID? = nil) -> DocumentRecord? {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let targetCols: [CollectionSchema]
        if let collectionID {
            targetCols = shortcutsEligibleCollections().filter { $0.id == collectionID }
        } else {
            targetCols = shortcutsEligibleCollections()
        }
        let candidateDocs = targetCols.flatMap { shortcutsDocuments(in: $0.id) }

        if let uuid = UUID(uuidString: trimmed),
           let hit = candidateDocs.first(where: { $0.id == uuid }) {
            return hit
        }
        let strippedUpper = trimmed.uppercased().replacingOccurrences(of: "^DOC-", with: "", options: .regularExpression)
        if let byShort = candidateDocs.first(where: { $0.shortID.uppercased() == strippedUpper }) {
            return byShort
        }
        if let exactTitle = candidateDocs.first(where: { doc in
            let fields = shortcutsFields(for: doc.collectionID)
            return doc.primaryTitle(fields: fields).caseInsensitiveCompare(trimmed) == .orderedSame
        }) {
            return exactTitle
        }
        return candidateDocs.first { doc in
            let fields = shortcutsFields(for: doc.collectionID)
            return doc.primaryTitle(fields: fields).localizedCaseInsensitiveContains(trimmed)
        }
    }

    /// Enforces global Shortcuts access, per-collection `effectiveShortcutsPolicy`, and Touch ID / Face ID authentication,
    /// recording an ephemeral RAM-only entry in `CurioPrivacyPolicy.shortcutsActivityLog`.
    public func authorizeShortcutsAccess(
        to collection: CollectionSchema,
        actionName: String,
        policy: CurioPrivacyPolicy = .shared
    ) async throws {
        let label = collection.shortcutsDisplayTitle(useBlindAlias: policy.useBlindShortcutAliases)

        guard policy.allowAppleShortcutsAccess else {
            policy.recordShortcutsActivity(
                actionName: actionName,
                targetLabel: label,
                status: "Blocked (Shortcuts Disabled)"
            )
            throw CurioSecurityError.externalAccessDisabled("Apple Shortcuts & Siri")
        }

        switch collection.effectiveShortcutsPolicy {
        case .disabled:
            policy.recordShortcutsActivity(
                actionName: actionName,
                targetLabel: label,
                status: "Blocked (Hidden from Shortcuts)"
            )
            throw CurioSecurityError.externalAccessDisabled("Hidden Collection (\(collection.shortcutsAliasCode))")

        case .requireBiometrics:
            let ok = await shortcutsAuthenticateBiometrics(
                reason: "Allow Apple Shortcuts to access \(collection.name)"
            )
            guard ok else {
                policy.recordShortcutsActivity(
                    actionName: actionName,
                    targetLabel: label,
                    status: "Blocked (Biometrics Cancelled)"
                )
                throw CurioSecurityError.authenticationCancelled
            }
            policy.recordShortcutsActivity(
                actionName: actionName,
                targetLabel: label,
                status: "Verified via Biometrics"
            )

        case .allowed:
            guard shortcutsIsCollectionUnlocked(collection) else {
                policy.recordShortcutsActivity(
                    actionName: actionName,
                    targetLabel: label,
                    status: "Blocked (Collection Locked)"
                )
                throw CurioSecurityError.vaultLocked
            }
            policy.recordShortcutsActivity(
                actionName: actionName,
                targetLabel: label,
                status: "Allowed"
            )
        }
    }

    public func shortcutsDisplayString(for field: FieldDefinition, on document: DocumentRecord) -> String {
        let ctx = shortcutsFormulaContext()
        switch field.kind {
        case .documentReference, .documents, .inverseRelationship:
            let targets = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: document, in: ctx)
            return targets.map { target in
                let targetFields = ctx.fieldsByCollection[target.collectionID] ?? []
                return target.primaryTitle(fields: targetFields)
            }.joined(separator: ", ")
        case .formula, .summary:
            return FormulaAndSummaryEngine.evaluateField(field, for: document, in: ctx).formatted(for: field)
        case .group:
            if field.configuration.groupItemKind == .secret {
                return ""
            }
            if field.configuration.groupItemKind == .documentReference {
                let targets = FormulaAndSummaryEngine.resolveLinkedDocuments(for: field, on: document, in: ctx)
                return targets.map { target in
                    let targetFields = ctx.fieldsByCollection[target.collectionID] ?? []
                    return target.primaryTitle(fields: targetFields)
                }.joined(separator: " • ")
            }
            return (document.values[field.id] ?? .empty).scrubbedForPlaintextExport.formatted(for: field)
        case .secret:
            return ""
        default:
            return (document.values[field.id] ?? .empty).scrubbedForPlaintextExport.formatted(for: field)
        }
    }

    public func shortcutsFormattedDocumentSummary(for document: DocumentRecord) -> String {
        let fields = shortcutsFields(for: document.collectionID)
        var snippets: [String] = []
        for field in fields where !field.isPrimaryTitle && field.kind != .secret && field.kind != .image {
            let text = shortcutsDisplayString(for: field, on: document).trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                snippets.append("\(field.name): \(text)")
            }
            if snippets.count >= 4 { break }
        }
        return snippets.joined(separator: " • ")
    }
}

/// Shared `@MainActor` registry connecting `AppIntents` to the live macOS `WorkspaceStore` or iOS `MobileWorkspaceStore`.
@MainActor
public final class CurioShortcutsRuntimeRegistry {
    public static let shared = CurioShortcutsRuntimeRegistry()

    public weak var activeStore: (any CurioShortcutsHostStore)?

    private init() {}

    public func requireAuthorizedStore(
        policy: CurioPrivacyPolicy = .shared
    ) throws -> any CurioShortcutsHostStore {
        guard policy.allowAppleShortcutsAccess else {
            policy.recordShortcutsActivity(
                actionName: "Shortcuts Request",
                targetLabel: "Workspace",
                status: "Blocked (Shortcuts Disabled)"
            )
            throw CurioSecurityError.externalAccessDisabled("Apple Shortcuts & Siri")
        }
        guard let activeStore else {
            throw CurioSecurityError.vaultLocked
        }
        return activeStore
    }
}

// MARK: - 2. Zero-iCloud On-Device Quick Recipes (`QuickRecipeEngine`)

/// Built-in 100% local Quick Recipes usable directly inside Curio on Mac, iPhone, and iPad without Apple Shortcuts or iCloud sync.
public enum QuickRecipeKind: String, CaseIterable, Sendable, Identifiable {
    case subscriptionQuickAdd
    case urlBookmark
    case structuredClipboard
    case cloneCleanTemplate

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .subscriptionQuickAdd: return "Quick-Add Subscription"
        case .urlBookmark: return "Save URL Bookmark"
        case .structuredClipboard: return "Import Clipboard Key=Value / Table"
        case .cloneCleanTemplate: return "Clone Document as Clean Template"
        }
    }

    public var subtitle: String {
        switch self {
        case .subscriptionQuickAdd:
            return "Parses natural shorthand like \"Netflix $15.49/mo\" into Service, Amount, Billing Cycle & Start Date."
        case .urlBookmark:
            return "Extracts clean URL, host domain, and readable title from any link or Markdown bookmark."
        case .structuredClipboard:
            return "Turns Key: Value text, JSON, or copied spreadsheet rows into structured Curio documents."
        case .cloneCleanTemplate:
            return "Duplicates a record's category & structure while scrubbing secrets, unique IDs, and stale dates."
        }
    }

    public var symbolName: String {
        switch self {
        case .subscriptionQuickAdd: return "creditcard.and.123"
        case .urlBookmark: return "safari"
        case .structuredClipboard: return "doc.on.clipboard"
        case .cloneCleanTemplate: return "doc.on.doc"
        }
    }

    public var placeholderExample: String {
        switch self {
        case .subscriptionQuickAdd: return "Netflix $15.49/mo"
        case .urlBookmark: return "https://curiodb.app/guide — Curio Field Reference"
        case .structuredClipboard: return "Title: Dune\nAuthor: Frank Herbert\nPages: 412"
        case .cloneCleanTemplate: return "Select any document to clone cleanly"
        }
    }
}

public enum QuickRecipeEngine {

    // MARK: Recipe 1 — Subscription Natural Shorthand Parser

    public struct ParsedSubscriptionDraft: Equatable, Sendable {
        public var serviceName: String
        public var amount: Double?
        public var currencyCode: String
        /// Canonical billing cycle (`"Monthly"`, `"Yearly"`, `"Quarterly"`, `"Weekly"`, `"Biweekly"`).
        public var billingCycle: String
        public var startDate: Date

        public init(
            serviceName: String,
            amount: Double?,
            currencyCode: String = "USD",
            billingCycle: String = "Monthly",
            startDate: Date = Date()
        ) {
            self.serviceName = serviceName
            self.amount = amount
            self.currencyCode = currencyCode
            self.billingCycle = billingCycle
            self.startDate = startDate
        }

        /// Resolves `billingCycle` against a collection field's picklist options (e.g. matching `"Yearly"` to `"Year"` or `"Annual"`).
        public func resolvedSelectOption(in options: [PicklistOption]) -> String {
            guard !options.isEmpty else { return billingCycle }
            if let exact = options.first(where: { $0.name.caseInsensitiveCompare(billingCycle) == .orderedSame }) {
                return exact.name
            }
            let lower = billingCycle.lowercased()
            let synonyms: [String]
            switch lower {
            case "yearly": synonyms = ["year", "annual", "annually", "12 months"]
            case "quarterly": synonyms = ["quarter", "3 months", "qtr"]
            case "weekly": synonyms = ["week", "wk"]
            case "biweekly": synonyms = ["bi-weekly", "2 weeks", "fortnightly"]
            default: synonyms = ["month", "monthly", "mo"]
            }
            for syn in synonyms {
                if let hit = options.first(where: { $0.name.caseInsensitiveCompare(syn) == .orderedSame }) {
                    return hit.name
                }
            }
            return options.first?.name ?? billingCycle
        }

        /// Maps the parsed subscription fields directly onto any Curio collection schema.
        public func buildFieldValues(
            for fields: [FieldDefinition],
            sharedPicklists: [PicklistDefinition] = [],
            existingValues: [UUID: FieldValue] = [:]
        ) -> [UUID: FieldValue] {
            var values = existingValues
            let primaryField = fields.first(where: \.isPrimaryTitle) ?? fields.first(where: { $0.kind == .text })
            if let primaryField, !serviceName.isEmpty {
                values[primaryField.id] = .text(serviceName)
            }

            for field in fields where !field.kind.isComputed && field.id != primaryField?.id {
                let lower = field.name.lowercased()
                if let amount,
                   (field.kind == .currency || field.kind == .decimal || lower.contains("amount") || lower.contains("price") || lower.contains("cost")) {
                    if field.kind == .integer {
                        values[field.id] = .integer(Int64(amount.rounded()))
                    } else {
                        values[field.id] = .decimal(amount)
                    }
                    continue
                }
                if lower.contains("duration") || lower.contains("cycle") || lower.contains("billing") || lower.contains("period") || lower.contains("frequency") {
                    if field.kind == .select {
                        let opts: [PicklistOption] = {
                            if let pid = field.configuration.sharedPicklistID,
                               let shared = sharedPicklists.first(where: { $0.id == pid }) {
                                return shared.options
                            }
                            return field.configuration.inlineOptions
                        }()
                        values[field.id] = .select(resolvedSelectOption(in: opts))
                    } else if field.kind == .text {
                        values[field.id] = .text(billingCycle)
                    }
                    continue
                }
                if field.kind == .date && (lower.contains("start") || lower.contains("date") || lower.contains("renew") || lower.contains("billed")) {
                    values[field.id] = .date(startDate)
                }
            }
            return values
        }
    }

    /// Parses natural subscription shorthand such as `"Netflix $15.49/mo"`, `"Apple Developer 99 yearly"`, or `"Raycast €8 / month"`.
    public static func parseSubscriptionQuickAdd(
        _ rawInput: String,
        defaultDate: Date = Date()
    ) -> ParsedSubscriptionDraft {
        var working = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !working.isEmpty else {
            return ParsedSubscriptionDraft(serviceName: "New Subscription", amount: nil, startDate: defaultDate)
        }

        // 1. Detect currency symbol
        var currency = "USD"
        if working.contains("€") || working.range(of: "\\bEUR\\b", options: [.regularExpression, .caseInsensitive]) != nil {
            currency = "EUR"
        } else if working.contains("£") || working.range(of: "\\bGBP\\b", options: [.regularExpression, .caseInsensitive]) != nil {
            currency = "GBP"
        } else if working.contains("¥") || working.range(of: "\\bJPY\\b", options: [.regularExpression, .caseInsensitive]) != nil {
            currency = "JPY"
        }

        // 2. Detect billing cycle keywords/slashes (`/mo`, `/yr`, `yearly`, `annual`, `quarterly`, `weekly`, `biweekly`, `monthly`)
        var cycle = "Monthly"
        let cyclePatterns: [(pattern: String, canonical: String)] = [
            ("(?:/|\\bper\\s+)?\\b(?:bi-?weekly|fortnightly|2\\s*weeks)\\b", "Biweekly"),
            ("(?:/|\\bper\\s+)?\\b(?:yearly|annual|annually|year|yr)\\b", "Yearly"),
            ("(?:/|\\bper\\s+)?\\b(?:quarterly|quarter|qtr)\\b", "Quarterly"),
            ("(?:/|\\bper\\s+)?\\b(?:weekly|week|wk)\\b", "Weekly"),
            ("(?:/|\\bper\\s+)?\\b(?:monthly|month|mo)\\b", "Monthly")
        ]
        for entry in cyclePatterns {
            if let regex = try? NSRegularExpression(pattern: entry.pattern, options: [.caseInsensitive]),
               let match = regex.firstMatch(in: working, range: NSRange(working.startIndex..<working.endIndex, in: working)),
               let r = Range(match.range, in: working) {
                cycle = entry.canonical
                working.removeSubrange(r)
                break
            }
        }

        // 3. Extract optional ISO date (`YYYY-MM-DD`) if included
        var parsedDate = defaultDate
        if let dateRegex = try? NSRegularExpression(pattern: "\\b(\\d{4}-\\d{2}-\\d{2})\\b"),
           let match = dateRegex.firstMatch(in: working, range: NSRange(working.startIndex..<working.endIndex, in: working)),
           let r = Range(match.range(at: 1), in: working) {
            let isoStr = String(working[r])
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = "yyyy-MM-dd"
            if let dt = df.date(from: isoStr) {
                parsedDate = dt
                if let fullR = Range(match.range, in: working) {
                    working.removeSubrange(fullR)
                }
            }
        }

        // 4. Extract monetary amount (`$15.49`, `15.49`, `1,200.00`)
        var extractedAmount: Double?
        if let priceRegex = try? NSRegularExpression(pattern: "(?:[$€£¥]\\s*)?(\\d{1,3}(?:,\\d{3})*(?:\\.\\d{1,2})?|\\d+(?:\\.\\d{1,2})?)(?:\\s*(?:USD|EUR|GBP|JPY))?", options: [.caseInsensitive]) {
            let matches = priceRegex.matches(in: working, range: NSRange(working.startIndex..<working.endIndex, in: working))
            // Prefer a match with currency symbol or the last numeric token so digits in brand names like "1Password" stay intact!
            let chosenMatch = matches.first { m in
                guard let r = Range(m.range, in: working) else { return false }
                let s = working[r]
                return s.contains("$") || s.contains("€") || s.contains("£") || s.contains("¥") || s.contains(".")
            } ?? matches.last

            if let match = chosenMatch,
               let numRange = Range(match.range(at: 1), in: working),
               let fullRange = Range(match.range, in: working) {
                let rawNum = String(working[numRange]).replacingOccurrences(of: ",", with: "")
                if let val = Double(rawNum) {
                    extractedAmount = val
                    working.removeSubrange(fullRange)
                }
            }
        }

        let cleanService = working
            .replacingOccurrences(of: "\\b(?:per|every|at|for)\\b", with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "[/\\-–—•|,]+$", with: "", options: .regularExpression)
            .replacingOccurrences(of: "^[/\\-–—•|,]+", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\s{2,}", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return ParsedSubscriptionDraft(
            serviceName: cleanService.isEmpty ? "Subscription" : cleanService,
            amount: extractedAmount,
            currencyCode: currency,
            billingCycle: cycle,
            startDate: parsedDate
        )
    }

    // MARK: Recipe 2 — URL & Markdown Bookmark Parser

    public struct ParsedURLBookmarkDraft: Equatable, Sendable {
        public var urlString: String
        public var hostDomain: String
        public var suggestedTitle: String
        public var notes: String

        public init(
            urlString: String,
            hostDomain: String,
            suggestedTitle: String,
            notes: String = ""
        ) {
            self.urlString = urlString
            self.hostDomain = hostDomain
            self.suggestedTitle = suggestedTitle
            self.notes = notes
        }

        public func buildFieldValues(
            for fields: [FieldDefinition],
            existingValues: [UUID: FieldValue] = [:]
        ) -> [UUID: FieldValue] {
            var values = existingValues
            let primaryField = fields.first(where: \.isPrimaryTitle) ?? fields.first(where: { $0.kind == .text })
            if let primaryField {
                values[primaryField.id] = .text(suggestedTitle)
            }
            for field in fields where !field.kind.isComputed && field.id != primaryField?.id {
                let lower = field.name.lowercased()
                if field.kind == .url || lower.contains("url") || lower.contains("website") || lower.contains("link") {
                    values[field.id] = .text(urlString)
                    continue
                }
                if field.kind == .text && (lower.contains("domain") || lower.contains("site") || lower.contains("source") || lower.contains("company")) {
                    values[field.id] = .text(hostDomain)
                    continue
                }
                if !notes.isEmpty && (field.kind == .multilineText || lower.contains("note") || lower.contains("summary")) {
                    values[field.id] = .text(notes)
                }
            }
            return values
        }
    }

    /// Parses a raw URL, `"Title — https://..."` line, or `[Title](https://...)` Markdown link entirely offline.
    public static func parseURLBookmark(_ rawInput: String) -> ParsedURLBookmarkDraft? {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Check Markdown `[Title](https://...)` first
        if let mdRegex = try? NSRegularExpression(pattern: "\\[([^\\]]+)\\]\\((https?://[^\\s)]+)\\)", options: [.caseInsensitive]),
           let match = mdRegex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)),
           let tRange = Range(match.range(at: 1), in: trimmed),
           let uRange = Range(match.range(at: 2), in: trimmed),
           let url = URL(string: String(trimmed[uRange])),
           let host = url.host?.lowercased() {
            let cleanHost = host.replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression)
            let mdTitle = String(trimmed[tRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            return ParsedURLBookmarkDraft(
                urlString: url.absoluteString,
                hostDomain: cleanHost,
                suggestedTitle: mdTitle.isEmpty ? humanizeURLTitle(url, cleanHost: cleanHost) : mdTitle
            )
        }

        // Detect `https://...` or `http://...` inside text
        if let urlRegex = try? NSRegularExpression(pattern: "https?://[^\\s<>\"']+", options: [.caseInsensitive]),
           let match = urlRegex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)),
           let uRange = Range(match.range, in: trimmed) {
            let rawURLStr = String(trimmed[uRange]).trimmingCharacters(in: CharacterSet(charactersIn: ".,;)]"))
            guard let url = URL(string: rawURLStr), let host = url.host?.lowercased() else { return nil }
            let cleanHost = host.replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression)

            var remainder = trimmed
            remainder.removeSubrange(uRange)
            let explicitTitle = remainder
                .replacingOccurrences(of: "^[\\s\\-–—:|•]+", with: "", options: .regularExpression)
                .replacingOccurrences(of: "[\\s\\-–—:|•]+$", with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)

            return ParsedURLBookmarkDraft(
                urlString: url.absoluteString,
                hostDomain: cleanHost,
                suggestedTitle: explicitTitle.isEmpty ? humanizeURLTitle(url, cleanHost: cleanHost) : explicitTitle
            )
        }

        // Bare domain/path like `linear.app/features` or `curiodb.app`
        if !trimmed.contains(" "),
           trimmed.contains("."),
           let url = URL(string: "https://" + trimmed),
           let host = url.host?.lowercased(),
           host.contains(".") {
            let cleanHost = host.replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression)
            return ParsedURLBookmarkDraft(
                urlString: url.absoluteString,
                hostDomain: cleanHost,
                suggestedTitle: humanizeURLTitle(url, cleanHost: cleanHost)
            )
        }

        return nil
    }

    private static func humanizeURLTitle(_ url: URL, cleanHost: String) -> String {
        let components = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        if let slug = components.last {
            let withoutExt = slug.replacingOccurrences(of: "\\.[a-zA-Z0-9]{2,5}$", with: "", options: .regularExpression)
            let words = withoutExt
                .replacingOccurrences(of: "[-_]+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if words.count >= 2 && words.lowercased() != "index" {
                return words.localizedCapitalized
            }
        }
        let brandPart = cleanHost.split(separator: ".").first.map(String.init) ?? cleanHost
        return brandPart.localizedCapitalized
    }

    // MARK: Recipe 3 — Key=Value / JSON / Delimited Clipboard Parser

    public struct ParsedClipboardBatch: Equatable, Sendable {
        public enum Mode: String, Equatable, Sendable {
            case keyValueRecord
            case tabularRows
            case plainLines
        }

        public var mode: Mode
        public var records: [[String: String]]

        public init(mode: Mode, records: [[String: String]]) {
            self.mode = mode
            self.records = records
        }

        /// Converts parsed clipboard records into typed `DocumentRecord`s for a target collection.
        public func buildDocuments(
            in collectionID: UUID,
            fields: [FieldDefinition],
            context: FormulaEvaluationContext = FormulaEvaluationContext(fieldsByCollection: [:], documentsByID: [:])
        ) -> [DocumentRecord] {
            let primaryField = fields.first(where: \.isPrimaryTitle) ?? fields.first(where: { $0.kind == .text })
            return records.compactMap { rowDict in
                var values: [UUID: FieldValue] = [:]
                for (rawKey, rawVal) in rowDict {
                    let cleanKey = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
                    let cleanVal = rawVal.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !cleanVal.isEmpty else { continue }

                    if let matchedField = fields.first(where: { $0.name.caseInsensitiveCompare(cleanKey) == .orderedSame }),
                       !matchedField.kind.isComputed,
                       matchedField.kind != .secret,
                       matchedField.kind != .image {
                        let parsed = SpreadsheetBridgeCodec.resolveIncomingFieldValue(cleanVal, for: matchedField, in: context)
                        if !parsed.isEmpty {
                            values[matchedField.id] = parsed
                        }
                    } else if cleanKey == "__primary__", let primaryField {
                        values[primaryField.id] = .text(cleanVal)
                    }
                }
                guard !values.isEmpty else { return nil }
                return DocumentRecord(collectionID: collectionID, values: values)
            }
        }
    }

    /// Parses JSON objects/arrays, TSV/CSV spreadsheet snippets, `Key: Value` blocks, or plain title lists on-device.
    public static func parseKeyValueOrDelimitedClipboard(
        _ rawClipboard: String,
        targetFields: [FieldDefinition] = []
    ) -> ParsedClipboardBatch {
        let trimmed = rawClipboard.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ParsedClipboardBatch(mode: .plainLines, records: [])
        }

        // 1. JSON Object or Array of Objects
        if let jsonData = trimmed.data(using: .utf8) {
            if trimmed.hasPrefix("{"),
               let obj = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] {
                var stringified: [String: String] = [:]
                for (k, v) in obj {
                    stringified[k] = SpreadsheetBridgeCodec.stringifyJSONValue(v)
                }
                return ParsedClipboardBatch(mode: .keyValueRecord, records: stringified.isEmpty ? [] : [stringified])
            }
            if trimmed.hasPrefix("["),
               let arr = try? JSONSerialization.jsonObject(with: jsonData) as? [[String: Any]] {
                let mapped: [[String: String]] = arr.compactMap { obj in
                    var row: [String: String] = [:]
                    for (k, v) in obj {
                        row[k] = SpreadsheetBridgeCodec.stringifyJSONValue(v)
                    }
                    return row.isEmpty ? nil : row
                }
                return ParsedClipboardBatch(mode: .tabularRows, records: mapped)
            }
        }

        let nonEmptyLines = trimmed
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        // 2. Tab-separated or multi-column CSV table with header row
        if nonEmptyLines.count >= 2 {
            let firstLine = nonEmptyLines[0]
            let hasTabs = firstLine.contains("\t")
            let commaHeaders = firstLine.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            let matchesSchemaHeaders = commaHeaders.count >= 2 && (
                targetFields.isEmpty
                    ? !firstLine.contains(": ") && !firstLine.contains(" = ")
                    : commaHeaders.filter { h in
                        targetFields.contains { $0.name.caseInsensitiveCompare(h) == .orderedSame }
                    }.count >= 1
            )

            if hasTabs || matchesSchemaHeaders,
               let parsedRows = try? SpreadsheetBridgeCodec.parseDelimitedRows(Data(trimmed.utf8)),
               parsedRows.count >= 2 {
                let headers = parsedRows[0].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                var rowDicts: [[String: String]] = []
                for row in parsedRows.dropFirst() {
                    var dict: [String: String] = [:]
                    for (idx, header) in headers.enumerated() where !header.isEmpty && idx < row.count {
                        let cell = row[idx].trimmingCharacters(in: .whitespacesAndNewlines)
                        if !cell.isEmpty {
                            dict[header] = cell
                        }
                    }
                    if !dict.isEmpty {
                        rowDicts.append(dict)
                    }
                }
                if !rowDicts.isEmpty {
                    return ParsedClipboardBatch(mode: .tabularRows, records: rowDicts)
                }
            }
        }

        // 3. `Key = Value` or `Key: Value` pairs (ignoring `http://` / `https://` scheme colons)
        var kvDict: [String: String] = [:]
        var kvLineHits = 0
        for line in nonEmptyLines {
            if let eqRange = line.range(of: "=") {
                let k = String(line[..<eqRange.lowerBound]).trimmingCharacters(in: .whitespaces)
                let v = String(line[eqRange.upperBound...]).trimmingCharacters(in: .whitespaces)
                if !k.isEmpty && !v.isEmpty {
                    kvDict[k] = v
                    kvLineHits += 1
                    continue
                }
            }
            if let colonRange = line.range(of: ":") {
                let k = String(line[..<colonRange.lowerBound]).trimmingCharacters(in: .whitespaces)
                let after = String(line[colonRange.upperBound...])
                if !after.hasPrefix("//"), !k.isEmpty {
                    let v = after.trimmingCharacters(in: .whitespaces)
                    if !v.isEmpty {
                        kvDict[k] = v
                        kvLineHits += 1
                    }
                }
            }
        }
        if kvLineHits >= 1 && kvLineHits * 2 >= nonEmptyLines.count {
            return ParsedClipboardBatch(mode: .keyValueRecord, records: [kvDict])
        }

        // 4. Plain list of lines -> one document per line mapped to primary title
        let primaryHeader = targetFields.first(where: \.isPrimaryTitle)?.name
            ?? targetFields.first(where: { $0.kind == .text })?.name
            ?? "__primary__"
        let lineRecords = nonEmptyLines.map { [primaryHeader: $0] }
        return ParsedClipboardBatch(mode: .plainLines, records: lineRecords)
    }

    // MARK: Recipe 4 — Clone Document as Clean Template

    /// Clones an existing `DocumentRecord` into a clean new template draft:
    /// - Assigns a fresh `UUID` and `shortID` (`isFavorite = false`)
    /// - Never copies `.secret` encrypted password payloads or unique barcode/ISBN/serial identifiers
    /// - Optionally resets `.date` fields to `now` and appends `titleSuffix` (or clears the primary title)
    public static func cloneDocumentAsCleanTemplate(
        _ source: DocumentRecord,
        fields: [FieldDefinition],
        clearPrimaryTitle: Bool = false,
        titleSuffix: String = " (Template)",
        resetDatesToToday: Bool = true,
        now: Date = Date()
    ) -> DocumentRecord {
        let primaryField = fields.first(where: \.isPrimaryTitle) ?? fields.first(where: { $0.kind == .text })
        let fieldsByID = Dictionary(uniqueKeysWithValues: fields.map { ($0.id, $0) })

        var cleanValues: [UUID: FieldValue] = [:]
        for (fieldID, val) in source.values {
            guard let field = fieldsByID[fieldID] else { continue }
            if field.kind.isComputed || field.kind == .secret || (field.kind == .group && field.configuration.groupItemKind == .secret) {
                continue // Never duplicate computed caches or encrypted secrets
            }
            let lowerName = field.name.lowercased()
            let isUniqueCodeField = lowerName.contains("isbn")
                || lowerName.contains("serial")
                || lowerName.contains("barcode")
                || lowerName.contains("sku")
                || lowerName.contains("tracking")
            if isUniqueCodeField {
                continue
            }

            if field.id == primaryField?.id {
                if !clearPrimaryTitle {
                    let baseTitle = val.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !baseTitle.isEmpty {
                        cleanValues[fieldID] = .text(baseTitle + titleSuffix)
                    }
                }
                continue
            }

            if field.kind == .date && resetDatesToToday {
                cleanValues[fieldID] = .date(now)
                continue
            }

            cleanValues[fieldID] = val
        }

        return DocumentRecord(
            collectionID: source.collectionID,
            isFavorite: false,
            createdAt: now,
            updatedAt: now,
            values: cleanValues
        )
    }
}
