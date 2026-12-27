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
    func shortcutsAuthenticateBiometrics(for collection: CollectionSchema, reason: String) async -> Bool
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

    var shortcutsCoreVaultStore: CurioVaultSessionStore? { get }
    var shortcutsIsAppLocked: Bool { get }
    func shortcutsUnlockAppForAction(actionName: String, persistForegroundUnlock: Bool) async throws
    func shortcutsOpenSavedView(id: UUID)
    func shortcutsOpenCollectionMap(id: UUID)
    func shortcutsOpenNewDocumentForm(
        collectionID: UUID,
        prefilledTitle: String?,
        namedFields: [String: String]
    )
}

@MainActor
extension CurioShortcutsHostStore {
    public var shortcutsCoreVaultStore: CurioVaultSessionStore? { nil }
    public var shortcutsIsAppLocked: Bool { shortcutsCoreVaultStore?.shortcutsIsAppLocked ?? false }

    public func shortcutsUnlockAppForAction(actionName: String, persistForegroundUnlock: Bool = false) async throws {
        guard shortcutsIsAppLocked else { return }
        if let core = shortcutsCoreVaultStore {
            try await core.shortcutsUnlockAppForAction(
                actionName: actionName,
                persistForegroundUnlock: persistForegroundUnlock
            )
            return
        }
        let ok = await shortcutsAuthenticateBiometrics(
            reason: "Allow Apple Shortcuts to access locked Curio (\(actionName))"
        )
        guard ok else {
            CurioPrivacyPolicy.shared.recordShortcutsActivity(
                actionName: actionName,
                targetLabel: "Curio App Lock",
                status: "Blocked (App Lock Biometrics Cancelled)"
            )
            throw CurioSecurityError.authenticationCancelled
        }
        CurioPrivacyPolicy.shared.recordShortcutsActivity(
            actionName: actionName,
            targetLabel: "Curio App Lock",
            status: "Verified via App Lock Biometrics"
        )
    }

    public func shortcutsOpenSavedView(id: UUID) {
        if let core = shortcutsCoreVaultStore,
           let view = core.savedViews.first(where: { $0.id == id }) {
            shortcutsOpenCollection(id: view.collectionID, openCharts: view.layout == .charts)
        }
    }

    public func shortcutsOpenCollectionMap(id: UUID) {
        shortcutsOpenCollection(id: id, openCharts: false)
    }

    public func shortcutsOpenNewDocumentForm(
        collectionID: UUID,
        prefilledTitle: String? = nil,
        namedFields: [String: String] = [:]
    ) {
        if let core = shortcutsCoreVaultStore {
            if !namedFields.isEmpty || !(prefilledTitle?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) {
                let draft = core.buildPrefilledDraftDocument(
                    in: collectionID,
                    primaryTitle: prefilledTitle,
                    namedFields: namedFields,
                    isPinned: false
                )
                core.hostDelegate?.vaultSessionPresentURLDraft(collectionID: collectionID, draftDocument: draft)
            } else {
                core.hostDelegate?.vaultSessionPresentNewDocumentSheet(collectionID: collectionID)
            }
        } else {
            shortcutsOpenCollection(id: collectionID, openCharts: false)
        }
    }
    public func shortcutsAuthenticateBiometrics(for collection: CollectionSchema, reason: String) async -> Bool {
        _ = collection
        return await shortcutsAuthenticateBiometrics(reason: reason)
    }

    public func shortcutsOpenCollection(id: UUID) {
        shortcutsOpenCollection(id: id, openCharts: false)
    }

    public func shortcutsCollection(id: UUID) -> CollectionSchema? {
        shortcutsCollections().first { $0.id == id }
    }

    /// Collections eligible to appear in Shortcuts entity pickers (excludes `.disabled`, locked/`localOnly` collections unless `.requireBiometrics`, and returns empty while full-app lock is active).
    public func shortcutsEligibleCollections() -> [CollectionSchema] {
        guard !shortcutsIsAppLocked else { return [] }
        return shortcutsCollections().filter { col in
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
        guard !shortcutsIsAppLocked else { return nil }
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

    /// Default collection lookup supporting UUIDs, Blind Alias codes (`CUR-XXXX`), and (only when Blind Alias mode is OFF
    /// and the collection is unlocked) exact names, slugs, and substrings.
    public func shortcutsFindCollection(matching token: String) -> CollectionSchema? {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let pool = shortcutsEligibleCollections()
        let blindOnly = CurioPrivacyPolicy.shared.useBlindShortcutAliases

        if let uuid = UUID(uuidString: trimmed),
           let hit = pool.first(where: { $0.id == uuid }) {
            return hit
        }
        let upper = trimmed.uppercased()
        if let byAlias = pool.first(where: { $0.shortcutsAliasCode.uppercased() == upper }) {
            return byAlias
        }
        guard !blindOnly else { return nil }

        let plaintextAllowedPool = pool.filter { shortcutsIsCollectionUnlocked($0) }
        if let exact = plaintextAllowedPool.first(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return exact
        }
        let slug = trimmed.lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
        if let bySlug = plaintextAllowedPool.first(where: {
            $0.name.lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression) == slug
        }) {
            return bySlug
        }
        return plaintextAllowedPool.first { $0.name.localizedCaseInsensitiveContains(trimmed) }
    }

    /// Default document lookup supporting UUIDs, Blind Alias (`DOC-XXXXXX`), Short IDs, and (only when Blind Alias mode is OFF
    /// and the owning collection is unlocked) document titles across eligible collections.
    public func shortcutsFindDocument(matching token: String, in collectionID: UUID? = nil) -> DocumentRecord? {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let blindOnly = CurioPrivacyPolicy.shared.useBlindShortcutAliases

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
        guard !blindOnly else { return nil }

        let unlockedColIDs = Set(targetCols.filter { shortcutsIsCollectionUnlocked($0) }.map(\.id))
        let plaintextDocs = candidateDocs.filter { unlockedColIDs.contains($0.collectionID) }
        if let exactTitle = plaintextDocs.first(where: { doc in
            let fields = shortcutsFields(for: doc.collectionID)
            return doc.primaryTitle(fields: fields).caseInsensitiveCompare(trimmed) == .orderedSame
        }) {
            return exactTitle
        }
        return plaintextDocs.first { doc in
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

        if shortcutsIsAppLocked {
            try await shortcutsUnlockAppForAction(actionName: actionName, persistForegroundUnlock: false)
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
                for: collection,
                reason: "Allow Apple Shortcuts to access \(label)"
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

    public func shortcutsDisplayString(for field: FieldDefinition, on rawDocument: DocumentRecord) -> String {
        let document: DocumentRecord = {
            guard rawDocument.values.isEmpty else { return rawDocument }
            return shortcutsDocuments(in: rawDocument.collectionID).first(where: { $0.id == rawDocument.id }) ?? rawDocument
        }()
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
                }.joined(separator: ", ")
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
        return snippets.joined(separator: ", ")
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
                        values[field.id] = .integer(FieldValue.clampedInt64(amount.rounded()))
                    } else if field.kind == .currency, let dec = FieldValue.exactDecimal(from: amount) {
                        values[field.id] = .currency(dec)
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
                var isPinned = false
                for (rawKey, rawVal) in rowDict {
                    let cleanKey = FieldValue.stripFormulaEscapePrefix(
                        rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
                    ).trimmingCharacters(in: .whitespacesAndNewlines)
                    let cleanVal = rawVal.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !cleanVal.isEmpty else { continue }

                    let lowerKey = cleanKey.lowercased()
                    if lowerKey == "pinned" || lowerKey == "favorite" || lowerKey == "ispinned" {
                        isPinned = ["true", "yes", "1", "pinned"].contains(cleanVal.lowercased())
                        continue
                    }

                    if let matchedField = fields.first(where: { $0.name.caseInsensitiveCompare(cleanKey) == .orderedSame }),
                       !matchedField.kind.isComputed,
                       matchedField.kind != .secret,
                       !(matchedField.kind == .group && matchedField.configuration.groupItemKind == .secret) {
                        let parsed = SpreadsheetBridgeCodec.resolveIncomingFieldValue(cleanVal, for: matchedField, in: context)
                        if !parsed.isEmpty {
                            values[matchedField.id] = parsed
                        }
                    } else if cleanKey == "__primary__", let primaryField {
                        values[primaryField.id] = .text(FieldValue.stripFormulaEscapePrefix(cleanVal))
                    }
                }
                guard !values.isEmpty else { return nil }
                return DocumentRecord(collectionID: collectionID, isFavorite: isPinned, values: values)
            }
        }
    }

    /// Parses JSON objects/arrays, TSV/CSV/semicolon spreadsheet snippets, `Key: Value` blocks, or plain title lists on-device.
    public static func parseKeyValueOrDelimitedClipboard(
        _ rawClipboard: String,
        targetFields: [FieldDefinition] = []
    ) -> ParsedClipboardBatch {
        let trimmed = rawClipboard.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ParsedClipboardBatch(mode: .plainLines, records: [])
        }

        // 1. JSON Object or Array of Objects (including encodeJSONRecordsData envelopes)
        if let jsonData = trimmed.data(using: .utf8) {
            if trimmed.hasPrefix("{"),
               let rawObj = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] {
                let obj = SpreadsheetBridgeCodec.unwrapRecordJSONEnvelope(rawObj)
                var stringified: [String: String] = [:]
                for (k, v) in obj {
                    stringified[k] = SpreadsheetBridgeCodec.stringifyJSONValue(v)
                }
                return ParsedClipboardBatch(mode: .keyValueRecord, records: stringified.isEmpty ? [] : [stringified])
            }
            if trimmed.hasPrefix("["),
               let arr = try? JSONSerialization.jsonObject(with: jsonData) as? [[String: Any]] {
                let mapped: [[String: String]] = arr.compactMap { rawObj in
                    let obj = SpreadsheetBridgeCodec.unwrapRecordJSONEnvelope(rawObj)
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

        // 2. Tab-separated, comma-separated (including RFC-4180 quoted headers), or semicolon-separated table with header row
        if nonEmptyLines.count >= 2,
           let parsedRows = try? SpreadsheetBridgeCodec.parseDelimitedRows(Data(trimmed.utf8)),
           parsedRows.count >= 2,
           parsedRows[0].count >= 2 {
            let cleanHeaders = parsedRows[0].map {
                FieldValue.stripFormulaEscapePrefix($0.trimmingCharacters(in: .whitespacesAndNewlines))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let firstRaw = nonEmptyLines[0]
            let hasExplicitTabs = firstRaw.contains("\t")
            let schemaHits = cleanHeaders.filter { h in
                !h.isEmpty && targetFields.contains { $0.name.caseInsensitiveCompare(h) == .orderedSame }
            }.count
            let looksTabular = hasExplicitTabs
                || (targetFields.isEmpty ? (!firstRaw.contains(": ") && !firstRaw.contains(" = ")) : schemaHits >= 1)

            if looksTabular && (targetFields.isEmpty || schemaHits >= 1) {
                var usedLowerHeaders = Set<String>()
                let disambiguatedHeaders: [String] = cleanHeaders.map { h in
                    guard !h.isEmpty else { return "" }
                    var candidate = h
                    var dup = 2
                    while !usedLowerHeaders.insert(candidate.lowercased()).inserted {
                        candidate = "\(h) (\(dup))"
                        dup += 1
                    }
                    return candidate
                }

                var rowDicts: [[String: String]] = []
                for row in parsedRows.dropFirst() {
                    var dict: [String: String] = [:]
                    for (idx, header) in disambiguatedHeaders.enumerated() where !header.isEmpty && idx < row.count {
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

        // 3. `Key = Value` or `Key: Value` pairs (splitting at earliest delimiter so `Website: https://.../?v=abc` keeps full URL)
        var kvDict: [String: String] = [:]
        var kvLineHits = 0
        for line in nonEmptyLines {
            if let pair = SpreadsheetBridgeCodec.splitFirstKeyValueDelimiter(in: line),
               !pair.value.isEmpty {
                kvDict[pair.key] = pair.value
                kvLineHits += 1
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

// MARK: - 3. Multi-Step Apple Shortcuts & iPhone Personal Automation Showcase Catalog

public struct CurioShortcutWorkflowStep: Equatable, Sendable {
    public let heading: String
    public let detail: String

    public init(heading: String, detail: String) {
        self.heading = heading
        self.detail = detail
    }
}

/// Metadata for Curio's multi-step signed `.shortcut` showcase workflows and iPhone Personal Automation recipes,
/// shared across macOS and iOS/iPadOS Settings.
public struct CurioShortcutWorkflowSpec: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let badge: String
    public let symbol: String
    public let colorHex: String
    public let shortcutFileName: String
    public let recommendedTemplateID: String?
    public let recommendedTemplateName: String?
    public let summary: String
    public let automationTrigger: String
    public let steps: [CurioShortcutWorkflowStep]

    public init(
        id: String,
        title: String,
        badge: String,
        symbol: String,
        colorHex: String,
        shortcutFileName: String,
        recommendedTemplateID: String? = nil,
        recommendedTemplateName: String? = nil,
        summary: String,
        automationTrigger: String,
        steps: [CurioShortcutWorkflowStep]
    ) {
        self.id = id
        self.title = title
        self.badge = badge
        self.symbol = symbol
        self.colorHex = colorHex
        self.shortcutFileName = shortcutFileName
        self.recommendedTemplateID = recommendedTemplateID
        self.recommendedTemplateName = recommendedTemplateName
        self.summary = summary
        self.automationTrigger = automationTrigger
        self.steps = steps
    }
}

public enum CurioShortcutShowcaseCatalog {
    public static let workflows: [CurioShortcutWorkflowSpec] = [
        CurioShortcutWorkflowSpec(
            id: "water-habit-tracker",
            title: "Water Habit Tracker",
            badge: "Hydration + Live Formulas",
            symbol: "drop.fill",
            colorHex: "#0A84FF",
            shortcutFileName: "Water Habit Tracker in Curio",
            recommendedTemplateID: "hydration",
            recommendedTemplateName: "Water & Habit Log",
            summary: "Picks a drink size (8–32 oz), logs it into Water & Habit Log (auto-computing mL and % of 64 oz daily goal), and shows your updated running total in a banner notification.",
            automationTrigger: "iPhone Automation: Time of Day (9 AM, 1 PM, 5 PM), Wake-Up Alarm Stopped, or Apple Watch Workout Ends → Run Immediately (or assign to Action Button).",
            steps: [
                CurioShortcutWorkflowStep(
                    heading: "Pick Drink Size",
                    detail: "Choose 8, 12, 16, 24, or 32 oz from a 1-tap menu."
                ),
                CurioShortcutWorkflowStep(
                    heading: "Add Document + Live Formulas",
                    detail: "Writes Amount (oz), Beverage, and Logged At into Water & Habit Log while Curio computes mL and 64 oz goal %."
                ),
                CurioShortcutWorkflowStep(
                    heading: "Show Live Running Total",
                    detail: "Chains Calculate Collection Summary (Sum of Amount (oz)) directly into an iOS/macOS notification."
                )
            ]
        ),
        CurioShortcutWorkflowSpec(
            id: "smart-home-away-lock",
            title: "Smart Home Away & Vault Lock",
            badge: "Home Scene + Vault Security",
            symbol: "house.badge.wifi",
            colorHex: "#00C7BE",
            shortcutFileName: "Smart Home Away & Vault Lock in Curio",
            recommendedTemplateID: "smarthome",
            recommendedTemplateName: "Smart Home & Matter",
            summary: "Immediately locks all biometric-protected Curio collections (sealing Matter setup codes & passwords) and logs a timestamped home departure or night-scene event.",
            automationTrigger: "iPhone Automation: Leave (When I Leave Home), Wind Down Begins, or Front-Door NFC Tag → Run Immediately alongside an Apple Home scene.",
            steps: [
                CurioShortcutWorkflowStep(
                    heading: "Lock Protected Collections",
                    detail: "Scrubs volatile session keys and locks every Touch ID / Face ID protected vault in one step."
                ),
                CurioShortcutWorkflowStep(
                    heading: "Log Departure or Scene Event",
                    detail: "Records a timestamped event document into your chosen activity or home log collection."
                ),
                CurioShortcutWorkflowStep(
                    heading: "Pair with Apple Home",
                    detail: "Drop Apple's 'Control My Home' action at step 1 to run your Away scene and lock Curio together."
                )
            ]
        ),
        CurioShortcutWorkflowSpec(
            id: "smart-home-battery-lookup",
            title: "Smart Home Battery & Matter Code Lookup",
            badge: "Matter Codes + Battery Health",
            symbol: "battery.100percent.bolt",
            colorHex: "#34C759",
            shortcutFileName: "Smart Home Battery & Matter Lookup in Curio",
            recommendedTemplateID: "smarthome",
            recommendedTemplateName: "Smart Home & Matter",
            summary: "Picks a device from Smart Home & Matter, stamps Last Battery Swap via Update Field Value (resetting Days Since Battery Swap to 0 and Battery Health to 'Good'), and opens its card for the QR sticker & encrypted Matter PIN.",
            automationTrigger: "iPhone Trigger: Tap an NFC tag on your battery organizer or run from Spotlight / Siri.",
            steps: [
                CurioShortcutWorkflowStep(
                    heading: "Query Smart Home Devices",
                    detail: "Runs Find Documents on your Smart Home & Matter collection."
                ),
                CurioShortcutWorkflowStep(
                    heading: "Stamp Last Battery Swap",
                    detail: "Uses Update Field Value to set Last Battery Swap to today so DAYS_SINCE and Battery Health update live."
                ),
                CurioShortcutWorkflowStep(
                    heading: "Open QR & Encrypted Pairing Code",
                    detail: "Opens the device card in Curio where Touch ID / Face ID reveals the AES-256-GCM encrypted Matter / HomeKit setup code."
                )
            ]
        ),
        CurioShortcutWorkflowSpec(
            id: "smart-home-qr-photo",
            title: "Save Matter QR Sticker Photo",
            badge: "Photos/Camera → EXIF-Safe Cover",
            symbol: "qrcode.viewfinder",
            colorHex: "#32ADE6",
            shortcutFileName: "Save Matter QR Sticker Photo to Curio",
            recommendedTemplateID: "smarthome",
            recommendedTemplateName: "Smart Home & Matter",
            summary: "Picks a Smart Home & Matter device, selects a photo of its physical Matter/HomeKit QR label from Photos, scrubs EXIF GPS metadata, and attaches it straight to Setup Sticker / QR Photo.",
            automationTrigger: "Cross-App Flow: Snap a Matter sticker with iPhone Camera before mounting hardware, then run from Shortcuts or Share Sheet.",
            steps: [
                CurioShortcutWorkflowStep(
                    heading: "Choose Smart Home Device",
                    detail: "Finds devices in Smart Home & Matter and presents a native picker."
                ),
                CurioShortcutWorkflowStep(
                    heading: "Attach EXIF-Scrubbed QR Photo",
                    detail: "Passes the chosen image directly into Set Image Field or Cover ('Setup Sticker / QR Photo')."
                ),
                CurioShortcutWorkflowStep(
                    heading: "Open Updated Card",
                    detail: "Opens the device in Curio with the high-resolution QR label stored offline."
                )
            ]
        ),
        CurioShortcutWorkflowSpec(
            id: "iphone-trigger-event-logger",
            title: "Auto-Log iPhone Trigger or Receipt",
            badge: "Apple Pay, Messages & NFC",
            symbol: "bell.badge.fill",
            colorHex: "#FF9500",
            shortcutFileName: "Auto-Log iPhone Trigger Event to Curio",
            recommendedTemplateID: "expenses",
            recommendedTemplateName: "Expenses",
            summary: "Silently logs incoming iPhone Personal Automation triggers (Apple Pay transactions, Message/Email receipts, CarPlay, Focus mode, or Charger events) into Curio and displays your updated collection summary.",
            automationTrigger: "iPhone Automation: Transaction (Apple Pay), Message or Email Containing 'Receipt'/'Order', CarPlay, Charger, or Focus → New Blank Automation → Run Shortcut → Run Immediately.",
            steps: [
                CurioShortcutWorkflowStep(
                    heading: "Zero-Prompt Trigger Capture",
                    detail: "Reads Shortcut Input passed automatically by iOS Personal Automations without blocking background execution."
                ),
                CurioShortcutWorkflowStep(
                    heading: "Add Timestamped Document",
                    detail: "Creates a structured record with the trigger payload and current date in your chosen collection."
                ),
                CurioShortcutWorkflowStep(
                    heading: "Evaluate Collection Summary",
                    detail: "Runs Calculate Collection Summary (Overview) and delivers an instant rollup banner."
                )
            ]
        ),
        CurioShortcutWorkflowSpec(
            id: "instant-catalog-lookup",
            title: "Instant Vinyl, Film & Media Auto-Fill",
            badge: "Catalog + Cover Art + Open",
            symbol: "sparkles",
            colorHex: "#AF52DE",
            shortcutFileName: "Instant Media & ISBN Lookup into Curio",
            recommendedTemplateID: "vinyl",
            recommendedTemplateName: "Music & Vinyl",
            summary: "Asks for a vinyl album, film, video game, or barcode, auto-fills structured metadata and offline cover artwork, and opens the finished card in Curio.",
            automationTrigger: "Action Button / Back Tap / Share Sheet: Capture media recommendations anywhere on iPhone, iPad, or Mac.",
            steps: [
                CurioShortcutWorkflowStep(
                    heading: "Enter Title or ISBN",
                    detail: "Type or dictate a book ISBN, album, film, or topic."
                ),
                CurioShortcutWorkflowStep(
                    heading: "Auto-Fill Metadata & Cover Art",
                    detail: "Queries OpenLibrary, iTunes, MusicBrainz, TMDB, Discogs, or Wikipedia and stores cover art locally."
                ),
                CurioShortcutWorkflowStep(
                    heading: "Open Finished Card",
                    detail: "Passes the created Document Magic Variable straight into Open Document."
                )
            ]
        ),
        CurioShortcutWorkflowSpec(
            id: "morning-vault-briefing",
            title: "Morning Summary & Pinned Digest",
            badge: "Wake-Up Alarm + Pinned",
            symbol: "sun.horizon.fill",
            colorHex: "#FF2D55",
            shortcutFileName: "Morning Briefing & Pinned Digest from Curio",
            recommendedTemplateID: "subscriptions",
            recommendedTemplateName: "Subscriptions",
            summary: "Evaluates live formula & summary bar rollups on a chosen collection, fetches your Pinned documents, and delivers a morning briefing notification.",
            automationTrigger: "iPhone Automation: Alarm → When My Wake-Up Alarm Is Stopped → Run Immediately.",
            steps: [
                CurioShortcutWorkflowStep(
                    heading: "Compute Live Summary Overview",
                    detail: "Evaluates your collection's live Summary Bar (including MONTHLY_COST and rollup fields)."
                ),
                CurioShortcutWorkflowStep(
                    heading: "Fetch Pinned Items",
                    detail: "Runs Find Documents filtered to Pinned Only (up to 5 priority items)."
                ),
                CurioShortcutWorkflowStep(
                    heading: "Deliver Morning Briefing",
                    detail: "Formats pinned titles cleanly with Combine Text and delivers a single morning digest banner."
                )
            ]
        ),
        CurioShortcutWorkflowSpec(
            id: "apple-maps-directions-bridge",
            title: "Directions to Curio Place in Apple Maps",
            badge: "Typed Location → Apple Maps",
            symbol: "map.fill",
            colorHex: "#30B0C7",
            shortcutFileName: "Navigate to Curio Address in Apple Maps",
            recommendedTemplateID: "places",
            recommendedTemplateName: "Places & Restaurants",
            summary: "Finds saved restaurants, coffee bars, or trip spots with an Address / Map field, extracts a strongly-typed Location via Get Location or Maps Link, and launches turn-by-turn directions in Apple Maps.",
            automationTrigger: "CarPlay / Action Button: Pair with iPhone Automation → CarPlay Connects to pick a saved client, studio, or venue and start navigation.",
            steps: [
                CurioShortcutWorkflowStep(
                    heading: "Pick Saved Place or Contact",
                    detail: "Runs Find Documents and lets you choose a destination from a native list."
                ),
                CurioShortcutWorkflowStep(
                    heading: "Extract Typed Location & Maps URL",
                    detail: "Calls Get Location or Maps Link to read street address, coordinates, and Apple Maps Directions URL."
                ),
                CurioShortcutWorkflowStep(
                    heading: "Launch Apple Maps",
                    detail: "Passes the Location's Directions URL directly into Open URLs."
                )
            ]
        )
    ]
}
