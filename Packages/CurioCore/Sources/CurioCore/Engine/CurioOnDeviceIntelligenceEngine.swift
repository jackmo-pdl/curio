import Foundation
#if canImport(NaturalLanguage)
import NaturalLanguage
#endif
#if canImport(FoundationModels) && (os(iOS) || os(macOS))
import FoundationModels
#endif

// MARK: - 1. On-Device Schema Generation ("Describe Collection -> Auto-Generate Schema")

public struct CurioGeneratedFieldBlueprint: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var kind: FieldKind
    public var isPrimaryTitle: Bool
    public var options: [String]
    public var currencyCode: String?
    public var enableDateAlert: Bool
    public var formulaExpression: String?

    public init(
        id: UUID = UUID(),
        name: String,
        kind: FieldKind,
        isPrimaryTitle: Bool = false,
        options: [String] = [],
        currencyCode: String? = nil,
        enableDateAlert: Bool = false,
        formulaExpression: String? = nil
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.isPrimaryTitle = isPrimaryTitle
        self.options = options
        self.currencyCode = currencyCode
        self.enableDateAlert = enableDateAlert
        self.formulaExpression = formulaExpression
    }

    public func makeFieldDefinition(collectionID: UUID, sortOrder: Int) -> FieldDefinition {
        var config = FieldConfiguration()
        if kind == .currency {
            config.currencyCode = currencyCode ?? "USD"
        }
        if (kind == .select || kind == .multiSelect), !options.isEmpty {
            let palette = ["#007AFF", "#34C759", "#FF9500", "#AF52DE", "#FF2D55", "#5AC8FA"]
            config.inlineOptions = options.enumerated().map { idx, label in
                PicklistOption(name: label, colorHex: palette[idx % palette.count], sortOrder: idx)
            }
        }
        if kind == .date && enableDateAlert {
            config.dateAlertEnabled = true
            config.dateAlertLeadOffset = .oneDayBefore
        }
        if kind == .formula, let expr = formulaExpression, !expr.isEmpty {
            config.formulaExpression = expr
        }
        return FieldDefinition(
            collectionID: collectionID,
            name: name,
            kind: kind,
            sortOrder: sortOrder,
            isPrimaryTitle: isPrimaryTitle,
            configuration: config
        )
    }
}

public struct CurioSchemaGenerationBlueprint: Hashable, Sendable {
    public var collectionName: String
    public var subtitle: String
    public var iconName: String
    public var accentHex: String
    public var itemSingularName: String
    public var itemPluralName: String
    public var fields: [CurioGeneratedFieldBlueprint]
    public var usedOnDeviceFoundationModel: Bool

    public init(
        collectionName: String,
        subtitle: String,
        iconName: String,
        accentHex: String,
        itemSingularName: String,
        itemPluralName: String,
        fields: [CurioGeneratedFieldBlueprint],
        usedOnDeviceFoundationModel: Bool = false
    ) {
        self.collectionName = collectionName
        self.subtitle = subtitle
        self.iconName = iconName
        self.accentHex = accentHex
        self.itemSingularName = itemSingularName
        self.itemPluralName = itemPluralName
        self.fields = fields
        self.usedOnDeviceFoundationModel = usedOnDeviceFoundationModel
    }
}

#if canImport(FoundationModels) && (os(iOS) || os(macOS))
@available(macOS 26.0, iOS 26.0, *)
@Generable
struct CurioFMGeneratedField: Sendable {
    @Guide(description: "Concise Title Case field name, e.g. 'Roast Date', 'Purchase Price', 'Condition'.")
    var name: String
    @Guide(description: "One of: text, multilineText, integer, decimal, currency, date, checkbox, select, multiSelect, rating, url, email, phone, address, barcode, image, attachment.")
    var kind: String
    @Guide(description: "3 to 5 concise option names when kind is select or multiSelect, otherwise empty.")
    var options: [String]
}

@available(macOS 26.0, iOS 26.0, *)
@Generable
struct CurioFMGeneratedSchema: Sendable {
    @Guide(description: "Concise 1 to 3 word plural collection title, e.g. 'Espresso Beans' or 'Vintage Watches'.")
    var collectionName: String
    @Guide(description: "Short 4 to 10 word subtitle describing what this collection tracks.")
    var subtitle: String
    @Guide(description: "Singular lowercase item noun, e.g. 'bag', 'watch', 'appliance'.")
    var singularNoun: String
    @Guide(description: "Plural lowercase item noun, e.g. 'bags', 'watches', 'appliances'.")
    var pluralNoun: String
    @Guide(description: "5 to 8 structured fields tailored to the user's description. First field must be the primary text title.")
    var fields: [CurioFMGeneratedField]
}

@available(macOS 26.0, iOS 26.0, *)
@Generable
struct CurioFMGeneratedFormula: Sendable {
    @Guide(description: "Valid Curio formula referencing exact field names in curly braces like {Price} * 1.0825 or DAYS_UNTIL({Warranty Expires}).")
    var expression: String
    @Guide(description: "One concise sentence explaining what the formula computes.")
    var explanation: String
}

@available(macOS 26.0, iOS 26.0, *)
@Generable
struct CurioFMExtractedPair: Sendable {
    @Guide(description: "Exact target field name from the provided schema.")
    var fieldName: String
    @Guide(description: "Clean extracted value string from the OCR text (plain number for currency/numeric, YYYY-MM-DD for dates).")
    var extractedValue: String
}

@available(macOS 26.0, iOS 26.0, *)
@Generable
struct CurioFMExtractedDocument: Sendable {
    @Guide(description: "Field values confidently found in the receipt, label, or shelf OCR text.")
    var pairs: [CurioFMExtractedPair]
}
#endif

public enum CurioSchemaIntelligenceGenerator {
    public static var isFoundationModelAvailable: Bool {
        CurioSmartChartAIAdvisor.isOnDeviceModelAvailable
    }

    public static func generateSchema(fromPrompt prompt: String) async -> CurioSchemaGenerationBlueprint {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = generateDeterministicSchema(fromPrompt: trimmed)
        guard !trimmed.isEmpty else { return base }

        #if canImport(FoundationModels) && (os(iOS) || os(macOS))
        if #available(macOS 26.0, iOS 26.0, *),
           case .available = SystemLanguageModel.default.availability {
            do {
                let session = LanguageModelSession(
                    instructions: """
                    You design clean, practical personal database schemas inside Curio.
                    Always make the first field a concise primary title of kind 'text'.
                    Use 'currency' for prices/costs/values, 'date' for dates/expirations, 'rating' for scores/ratings, 'select' for discrete status/condition/tier categories, 'attachment' for PDFs/manuals/receipts, 'image' for photos, and 'barcode' for ISBN/UPC/QR codes.
                    Never invent secret/password fields unless explicitly requested.
                    """
                )
                let response = try await session.respond(
                    to: "Create a Curio collection schema for: \(trimmed)",
                    generating: CurioFMGeneratedSchema.self
                )
                let fm = response.content
                var mappedFields: [CurioGeneratedFieldBlueprint] = []
                var seen = Set<String>()
                for (idx, rawField) in fm.fields.enumerated() {
                    let cleanName = rawField.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !cleanName.isEmpty, seen.insert(cleanName.lowercased()).inserted else { continue }
                    let kind = idx == 0 ? .text : mapFieldKind(rawField.kind, fieldName: cleanName)
                    let opts = (kind == .select || kind == .multiSelect)
                        ? (rawField.options.isEmpty ? defaultOptions(for: cleanName) : rawField.options)
                        : []
                    mappedFields.append(
                        CurioGeneratedFieldBlueprint(
                            name: cleanName,
                            kind: kind,
                            isPrimaryTitle: idx == 0,
                            options: opts,
                            currencyCode: kind == .currency ? "USD" : nil,
                            enableDateAlert: kind == .date && shouldEnableDateAlert(fieldName: cleanName)
                        )
                    )
                }
                if mappedFields.count >= 3 {
                    let colName = fm.collectionName.trimmingCharacters(in: .whitespacesAndNewlines)
                    return CurioSchemaGenerationBlueprint(
                        collectionName: colName.isEmpty ? base.collectionName : colName,
                        subtitle: fm.subtitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? base.subtitle : fm.subtitle,
                        iconName: base.iconName,
                        accentHex: base.accentHex,
                        itemSingularName: fm.singularNoun.isEmpty ? base.itemSingularName : fm.singularNoun.lowercased(),
                        itemPluralName: fm.pluralNoun.isEmpty ? base.itemPluralName : fm.pluralNoun.lowercased(),
                        fields: mappedFields,
                        usedOnDeviceFoundationModel: true
                    )
                }
            } catch {
                // Fall back cleanly to deterministic NLP schema generator
            }
        }
        #endif
        return base
    }

    public static func generateDeterministicSchema(fromPrompt prompt: String) -> CurioSchemaGenerationBlueprint {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        let archetype = resolveDomainArchetype(for: lower)
        let extractedTitle = extractSubjectTitle(from: trimmed) ?? archetype.defaultTitle
        let requestedClauses = extractRequestedFieldClauses(from: trimmed)

        var fields: [CurioGeneratedFieldBlueprint] = []
        var seenNames = Set<String>()

        func addField(_ blueprint: CurioGeneratedFieldBlueprint) {
            let key = blueprint.name.lowercased()
            guard !key.isEmpty, seenNames.insert(key).inserted else { return }
            fields.append(blueprint)
        }

        // Primary title field is always index 0
        addField(CurioGeneratedFieldBlueprint(name: archetype.primaryFieldName, kind: .text, isPrimaryTitle: true))

        // Add explicitly mentioned fields from natural-language clauses first
        for clause in requestedClauses {
            let titleName = titleCasedFieldName(clause)
            guard titleName.count >= 2, titleName.count <= 34 else { continue }
            let kind = inferFieldKind(fromName: titleName)
            addField(
                CurioGeneratedFieldBlueprint(
                    name: titleName,
                    kind: kind,
                    options: (kind == .select || kind == .multiSelect) ? defaultOptions(for: titleName) : [],
                    currencyCode: kind == .currency ? "USD" : nil,
                    enableDateAlert: kind == .date && shouldEnableDateAlert(fieldName: titleName)
                )
            )
        }

        // Pad with domain archetype fields up to a balanced 6-8 field schema
        for preset in archetype.presetFields where fields.count < 8 {
            addField(preset)
        }

        return CurioSchemaGenerationBlueprint(
            collectionName: extractedTitle,
            subtitle: trimmed.isEmpty ? archetype.subtitle : String(trimmed.prefix(90)),
            iconName: archetype.iconName,
            accentHex: archetype.accentHex,
            itemSingularName: archetype.singular,
            itemPluralName: archetype.plural,
            fields: fields,
            usedOnDeviceFoundationModel: false
        )
    }

    @MainActor
    @discardableResult
    public static func materializeCollection(
        from blueprint: CurioSchemaGenerationBlueprint,
        in store: CurioVaultSessionStore,
        isLocked: Bool = false,
        localOnly: Bool = false
    ) throws -> CollectionSchema {
        let created = try store.createBlankCollection(
            name: blueprint.collectionName,
            subtitle: blueprint.subtitle,
            iconName: blueprint.iconName,
            showsIcon: true,
            accentHex: blueprint.accentHex,
            isLocked: isLocked,
            localOnly: localOnly,
            autoFillEnabled: false,
            itemSingularName: blueprint.itemSingularName,
            itemPluralName: blueprint.itemPluralName,
            scheduleSync: false
        )
        let existing = store.fields(for: created.id)
        if let firstBlueprint = blueprint.fields.first,
           var primary = existing.first(where: { $0.isPrimaryTitle }) {
            primary.name = firstBlueprint.name
            try store.saveField(primary, scheduleSync: false)
        }
        for (offset, fb) in blueprint.fields.dropFirst().enumerated() {
            try store.saveField(fb.makeFieldDefinition(collectionID: created.id, sortOrder: offset + 1), scheduleSync: false)
        }
        return store.collections.first(where: { $0.id == created.id }) ?? created
    }

    // MARK: - Domain Archetypes & Clause Inference

    private struct DomainArchetype {
        let defaultTitle: String
        let subtitle: String
        let iconName: String
        let accentHex: String
        let singular: String
        let plural: String
        let primaryFieldName: String
        let presetFields: [CurioGeneratedFieldBlueprint]
    }

    private static func resolveDomainArchetype(for lower: String) -> DomainArchetype {
        if lower.contains("coffee") || lower.contains("espresso") || lower.contains("roast") || lower.contains("tea") {
            return DomainArchetype(
                defaultTitle: "Espresso & Coffee",
                subtitle: "Roasters, origins, dial-in ratios, and tasting scores",
                iconName: "cup.and.saucer.fill",
                accentHex: "#A2673B",
                singular: "bag",
                plural: "bags",
                primaryFieldName: "Bean / Blend",
                presetFields: [
                    .init(name: "Roaster", kind: .text),
                    .init(name: "Process", kind: .select, options: ["Washed", "Natural", "Honey", "Anaerobic"]),
                    .init(name: "Roast Date", kind: .date),
                    .init(name: "Bag Price", kind: .currency, currencyCode: "USD"),
                    .init(name: "Tasting Score", kind: .rating),
                    .init(name: "Bag Photo", kind: .image)
                ]
            )
        }
        if lower.contains("watch") || lower.contains("horology") || lower.contains("timepiece") {
            return DomainArchetype(
                defaultTitle: "Watches",
                subtitle: "Reference numbers, movements, service intervals, and provenance",
                iconName: "applewatch.watchface",
                accentHex: "#007AFF",
                singular: "watch",
                plural: "watches",
                primaryFieldName: "Model",
                presetFields: [
                    .init(name: "Brand", kind: .text),
                    .init(name: "Reference Number", kind: .text),
                    .init(name: "Condition", kind: .select, options: ["Mint", "Excellent", "Good", "Service Needed"]),
                    .init(name: "Purchase Price", kind: .currency, currencyCode: "USD"),
                    .init(name: "Service Due", kind: .date, enableDateAlert: true),
                    .init(name: "Papers / Receipt", kind: .attachment)
                ]
            )
        }
        if lower.contains("warranty") || lower.contains("appliance") || lower.contains("home") || lower.contains("equipment") || lower.contains("gear") {
            return DomainArchetype(
                defaultTitle: "Home & Warranties",
                subtitle: "Serial numbers, receipts, manuals, and warranty expirations",
                iconName: "wrench.and.screwdriver.fill",
                accentHex: "#FF9500",
                singular: "item",
                plural: "items",
                primaryFieldName: "Item Name",
                presetFields: [
                    .init(name: "Brand / Manufacturer", kind: .text),
                    .init(name: "Serial Number", kind: .barcode),
                    .init(name: "Purchase Date", kind: .date),
                    .init(name: "Purchase Price", kind: .currency, currencyCode: "USD"),
                    .init(name: "Warranty Expires", kind: .date, enableDateAlert: true),
                    .init(name: "Receipt / Manual PDF", kind: .attachment)
                ]
            )
        }
        if lower.contains("book") || lower.contains("reading") || lower.contains("library") || lower.contains("novel") {
            return DomainArchetype(
                defaultTitle: "Reading Library",
                subtitle: "Books, ISBNs, reading progress, and favorite takeaways",
                iconName: "books.vertical.fill",
                accentHex: "#5856D6",
                singular: "book",
                plural: "books",
                primaryFieldName: "Title",
                presetFields: [
                    .init(name: "Author", kind: .text),
                    .init(name: "Status", kind: .select, options: ["To Read", "Reading", "Finished", "Abandoned"]),
                    .init(name: "Rating", kind: .rating),
                    .init(name: "ISBN", kind: .barcode),
                    .init(name: "Finished Date", kind: .date),
                    .init(name: "Cover", kind: .image)
                ]
            )
        }
        if lower.contains("wine") || lower.contains("whisky") || lower.contains("bourbon") || lower.contains("cellar") || lower.contains("bottle") {
            return DomainArchetype(
                defaultTitle: "Cellar & Bottles",
                subtitle: "Producers, vintages, drink-by windows, and tasting notes",
                iconName: "wineglass.fill",
                accentHex: "#AF52DE",
                singular: "bottle",
                plural: "bottles",
                primaryFieldName: "Bottle / Cuvée",
                presetFields: [
                    .init(name: "Producer", kind: .text),
                    .init(name: "Style", kind: .select, options: ["Red", "White", "Sparkling", "Rosé", "Spirits"]),
                    .init(name: "Vintage", kind: .integer),
                    .init(name: "Bottle Price", kind: .currency, currencyCode: "USD"),
                    .init(name: "Drink By", kind: .date, enableDateAlert: true),
                    .init(name: "Rating", kind: .rating)
                ]
            )
        }
        if lower.contains("subscription") || lower.contains("recurring") || lower.contains("membership") || lower.contains("bill") {
            return DomainArchetype(
                defaultTitle: "Subscriptions",
                subtitle: "Recurring costs, billing cycles, and renewal alerts",
                iconName: "creditcard.fill",
                accentHex: "#34C759",
                singular: "subscription",
                plural: "subscriptions",
                primaryFieldName: "Service",
                presetFields: [
                    .init(name: "Amount", kind: .currency, currencyCode: "USD"),
                    .init(name: "Billing Cycle", kind: .select, options: ["Monthly", "Yearly", "Quarterly", "Weekly"]),
                    .init(name: "Renewal Date", kind: .date, enableDateAlert: true),
                    .init(name: "Monthly Cost", kind: .formula, formulaExpression: "MONTHLY_COST({Amount}, {Billing Cycle})"),
                    .init(name: "Manage URL", kind: .url)
                ]
            )
        }
        return DomainArchetype(
            defaultTitle: "Custom Collection",
            subtitle: "Structured catalog generated on-device",
            iconName: "square.grid.2x2.fill",
            accentHex: "#007AFF",
            singular: "item",
            plural: "items",
            primaryFieldName: "Name",
            presetFields: [
                .init(name: "Category", kind: .select, options: ["Essential", "Active", "Wishlist", "Archived"]),
                .init(name: "Price", kind: .currency, currencyCode: "USD"),
                .init(name: "Acquired Date", kind: .date),
                .init(name: "Rating", kind: .rating),
                .init(name: "Photo", kind: .image),
                .init(name: "Attachment / Receipt", kind: .attachment)
            ]
        )
    }

    private static func extractSubjectTitle(from prompt: String) -> String? {
        guard !prompt.isEmpty else { return nil }
        var cleaned = prompt
        let prefixes = ["track my ", "track ", "catalog my ", "catalog ", "organize my ", "organize ", "collection of ", "a collection for ", "my "]
        for p in prefixes where cleaned.lowercased().hasPrefix(p) {
            cleaned = String(cleaned.dropFirst(p.count))
            break
        }
        let splitters = [" with ", " including ", " tracking ", " that tracks ", ":", " — ", " - "]
        for sp in splitters {
            if let range = cleaned.range(of: sp, options: .caseInsensitive) {
                cleaned = String(cleaned[..<range.lowerBound])
                break
            }
        }
        let words = cleaned
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .prefix(4)
        guard !words.isEmpty else { return nil }
        return words.map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
    }

    private static func extractRequestedFieldClauses(from prompt: String) -> [String] {
        let splitters = [" with ", " including ", " tracking ", " fields: ", ": "]
        var tail: String?
        for sp in splitters {
            if let range = prompt.range(of: sp, options: .caseInsensitive) {
                tail = String(prompt[range.upperBound...])
                break
            }
        }
        guard let rawTail = tail else { return [] }
        let normalized = rawTail
            .replacingOccurrences(of: " and ", with: ", ", options: .caseInsensitive)
            .replacingOccurrences(of: " & ", with: ", ")
            .replacingOccurrences(of: ";", with: ",")
        return normalized
            .split(separator: ",")
            .map {
                $0.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
            }
            .filter { !$0.isEmpty }
    }

    private static func titleCasedFieldName(_ raw: String) -> String {
        let small: Set<String> = ["of", "in", "to", "for", "by", "on", "at", "or"]
        return raw
            .split(separator: " ")
            .enumerated()
            .map { idx, word in
                let w = String(word)
                if w.uppercased() == w && w.count <= 4 { return w }
                if idx > 0 && small.contains(w.lowercased()) { return w.lowercased() }
                return w.prefix(1).uppercased() + w.dropFirst().lowercased()
            }
            .joined(separator: " ")
    }

    private static func mapFieldKind(_ rawKind: String, fieldName: String) -> FieldKind {
        if let exact = FieldKind(rawValue: rawKind.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return exact == .secret ? .text : exact
        }
        return inferFieldKind(fromName: fieldName)
    }

    public static func inferFieldKind(fromName name: String) -> FieldKind {
        let l = name.lowercased()
        if l.contains("price") || l.contains("cost") || l.contains("amount") || l.contains("value") || l.contains("fee") || l.contains("paid") || l.contains("msrp") {
            return .currency
        }
        if l.contains("date") || l.contains("expir") || l.contains("due") || l.contains("renew") || l.contains("acquired") || l.contains("purchased") || l.contains("warranty") {
            return .date
        }
        if l.contains("score") || l.contains("rating") || l.contains("stars") {
            return .rating
        }
        if l.contains("pdf") || l.contains("receipt") || l.contains("manual") || l.contains("invoice") || l.contains("document") || l.contains("attachment") || l.contains("certificate") {
            return .attachment
        }
        if l.contains("photo") || l.contains("image") || l.contains("cover") || l.contains("picture") {
            return .image
        }
        if l.contains("isbn") || l.contains("upc") || l.contains("ean") || l.contains("barcode") || l.contains("qr") {
            return .barcode
        }
        if l.contains("url") || l.contains("website") || l.contains("link") {
            return .url
        }
        if l.contains("email") { return .email }
        if l.contains("phone") { return .phone }
        if l.contains("address") || l.contains("location") && l.contains("street") { return .address }
        if l.contains("tag") || l.contains("flavors") || l.contains("genres") { return .multiSelect }
        if l.contains("status") || l.contains("condition") || l.contains("category") || l.contains("tier") || l.contains("cycle") || l.contains("process") || l.contains("format") {
            return .select
        }
        if l.hasPrefix("is ") || l.hasPrefix("has ") || l.contains("verified") || l.contains("owned") || l.contains("box & papers") {
            return .checkbox
        }
        if l.contains("count") || l.contains("quantity") || l.contains("qty") || l.contains("year") || l.contains("vintage") || l.contains("pages") {
            return .integer
        }
        if l.contains("weight") || l.contains("ratio") || l.contains("abv") || l.contains("percent") || l.contains("grams") {
            return .decimal
        }
        if l.contains("notes") || l.contains("description") || l.contains("summary") || l.contains("review") {
            return .multilineText
        }
        return .text
    }

    private static func shouldEnableDateAlert(fieldName: String) -> Bool {
        let l = fieldName.lowercased()
        return l.contains("expir") || l.contains("due") || l.contains("renew") || l.contains("warranty") || l.contains("deadline") || l.contains("service")
    }

    private static func defaultOptions(for fieldName: String) -> [String] {
        let l = fieldName.lowercased()
        if l.contains("condition") { return ["Mint", "Excellent", "Good", "Fair"] }
        if l.contains("cycle") { return ["Monthly", "Yearly", "Quarterly", "Weekly"] }
        if l.contains("status") { return ["Active", "Pending", "Completed", "Archived"] }
        if l.contains("priority") || l.contains("tier") { return ["High", "Medium", "Low"] }
        return ["Option A", "Option B", "Option C"]
    }
}


// MARK: - 2. On-Device Natural-Language Formula Assistant

public struct CurioFormulaSuggestionResult: Hashable, Sendable {
    public var expression: String
    public var explanation: String
    public var usedOnDeviceFoundationModel: Bool

    public init(expression: String, explanation: String, usedOnDeviceFoundationModel: Bool = false) {
        self.expression = expression
        self.explanation = explanation
        self.usedOnDeviceFoundationModel = usedOnDeviceFoundationModel
    }
}

public enum CurioFormulaIntelligenceAssistant {
    public static func generateFormula(
        prompt: String,
        fields: [FieldDefinition]
    ) async -> CurioFormulaSuggestionResult {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let eligibleFields = fields.filter { $0.kind != .secret && $0.kind != .formula && $0.kind != .summary }
        let fallback = generateDeterministicFormula(prompt: trimmed, fields: eligibleFields)
        guard !trimmed.isEmpty, !eligibleFields.isEmpty else { return fallback }

        #if canImport(FoundationModels) && (os(iOS) || os(macOS))
        if #available(macOS 26.0, iOS 26.0, *),
           case .available = SystemLanguageModel.default.availability {
            let schemaList = eligibleFields.map { "\($0.name) (\($0.kind.rawValue))" }.joined(separator: ", ")
            let catalogNames = FormulaAndSummaryEngine.functionCatalog.map(\.signature).joined(separator: "; ")
            do {
                let session = LanguageModelSession(
                    instructions: """
                    You translate plain-English descriptions into valid Curio database formula expressions.
                    Reference field names inside curly braces exactly as named, e.g. {Price} * {Quantity}.
                    Available built-in functions: \(catalogNames).
                    Never use spreadsheet cell coordinates like A1:B2 or JavaScript syntax.
                    """
                )
                let response = try await session.respond(
                    to: """
                    Collection fields: \(schemaList)
                    User request: \(trimmed)
                    """,
                    generating: CurioFMGeneratedFormula.self
                )
                let expr = response.content.expression.trimmingCharacters(in: .whitespacesAndNewlines)
                if !expr.isEmpty, isValidFormulaSyntax(expr, fields: eligibleFields) {
                    return CurioFormulaSuggestionResult(
                        expression: expr,
                        explanation: response.content.explanation.isEmpty ? "Generated on-device with Apple Intelligence." : response.content.explanation,
                        usedOnDeviceFoundationModel: true
                    )
                }
            } catch {
                // Fall back cleanly to deterministic AST-verified synthesizer
            }
        }
        #endif
        return fallback
    }

    public static func generateDeterministicFormula(
        prompt: String,
        fields: [FieldDefinition]
    ) -> CurioFormulaSuggestionResult {
        let lower = prompt.lowercased()
        let eligible = fields.filter { $0.kind != .secret && $0.kind != .formula && $0.kind != .summary }

        let numericFields = eligible.filter {
            $0.kind == .currency || $0.kind == .decimal || $0.kind == .integer || $0.kind == .rating
        }
        let dateFields = eligible.filter { $0.kind == .date }
        let selectFields = eligible.filter { $0.kind == .select || $0.kind == .text }

        func mentionedFields(in pool: [FieldDefinition]) -> [FieldDefinition] {
            pool.filter { lower.contains($0.name.lowercased()) }
        }

        let mentionedNums = mentionedFields(in: numericFields)
        let mentionedDates = mentionedFields(in: dateFields)
        let primaryNum = mentionedNums.first ?? numericFields.first
        let secondaryNum = (mentionedNums.count >= 2 ? mentionedNums[1] : numericFields.first(where: { $0.id != primaryNum?.id }))
        let primaryDate = mentionedDates.first ?? dateFields.first
        let secondaryDate = (mentionedDates.count >= 2 ? mentionedDates[1] : dateFields.first(where: { $0.id != primaryDate?.id }))

        // 1. Recurring Monthly / Annual Cost
        if (lower.contains("monthly") || lower.contains("per month")),
           let amt = primaryNum,
           let cycle = selectFields.first(where: { $0.name.lowercased().contains("cycle") || $0.name.lowercased().contains("duration") || $0.name.lowercased().contains("frequency") }) {
            return .init(
                expression: "MONTHLY_COST({\(amt.name)}, {\(cycle.name)})",
                explanation: "Normalizes {\(amt.name)} across {\(cycle.name)} into a monthly equivalent."
            )
        }
        if (lower.contains("annual") || lower.contains("yearly") || lower.contains("per year")),
           let amt = primaryNum,
           let cycle = selectFields.first(where: { $0.name.lowercased().contains("cycle") || $0.name.lowercased().contains("duration") || $0.name.lowercased().contains("frequency") }) {
            return .init(
                expression: "ANNUAL_COST({\(amt.name)}, {\(cycle.name)})",
                explanation: "Projects {\(amt.name)} across {\(cycle.name)} into a 12-month annual total."
            )
        }

        // 2. Date countdowns, elapsed days/years, warranty add months, date diff
        if (lower.contains("days until") || lower.contains("countdown") || lower.contains("days remaining") || lower.contains("days left")),
           let dt = primaryDate {
            return .init(
                expression: "DAYS_UNTIL({\(dt.name)})",
                explanation: "Counts whole days remaining from today until {\(dt.name)}."
            )
        }
        if (lower.contains("years since") || lower.contains("age in years") || lower.contains("years old")),
           let dt = primaryDate {
            return .init(
                expression: "YEARS_SINCE({\(dt.name)})",
                explanation: "Computes completed calendar years elapsed since {\(dt.name)}."
            )
        }
        if (lower.contains("days since") || lower.contains("days elapsed") || lower.contains("days ago")),
           let dt = primaryDate {
            return .init(
                expression: "DAYS_SINCE({\(dt.name)})",
                explanation: "Counts whole days elapsed since {\(dt.name)}."
            )
        }
        if (lower.contains("days between") || lower.contains("difference between")),
           let d1 = primaryDate, let d2 = secondaryDate {
            return .init(
                expression: "DATE_DIFF({\(d1.name)}, {\(d2.name)})",
                explanation: "Calculates the number of days between {\(d1.name)} and {\(d2.name)}."
            )
        }
        if (lower.contains("warranty") || lower.contains("add") && lower.contains("month")),
           let dt = primaryDate {
            let months = extractFirstNumber(in: lower).map { Int($0) } ?? 12
            return .init(
                expression: "ADD_MONTHS({\(dt.name)}, \(months))",
                explanation: "Adds \(months) months to {\(dt.name)}."
            )
        }

        // 3. Tax / Markup / Discount Percentage
        if (lower.contains("tax") || lower.contains("vat") || lower.contains("markup")),
           let num = primaryNum {
            let pct = extractFirstNumber(in: lower) ?? 8.25
            let mult = String(format: "%.4f", 1.0 + (pct / 100.0)).replacingOccurrences(of: #"0+$"#, with: "", options: .regularExpression)
            return .init(
                expression: "ROUND({\(num.name)} * \(mult), 2)",
                explanation: "Applies \(pct)% to {\(num.name)}, rounded to 2 decimal places."
            )
        }
        if lower.contains("discount"), let num = primaryNum {
            let pct = extractFirstNumber(in: lower) ?? 15.0
            let mult = String(format: "%.4f", max(0.0, 1.0 - (pct / 100.0)))
            return .init(
                expression: "ROUND({\(num.name)} * \(mult), 2)",
                explanation: "Applies a \(pct)% discount to {\(num.name)}, rounded to 2 decimal places."
            )
        }

        // 4. Profit / Margin / Difference / Multiply / Sum / Average
        if (lower.contains("margin") || (lower.contains("profit") && lower.contains("percent"))),
           let a = primaryNum, let b = secondaryNum {
            return .init(
                expression: "PERCENT(({\(a.name)} - {\(b.name)}) / {\(a.name)}, 1)",
                explanation: "Calculates percentage margin between {\(a.name)} and {\(b.name)}."
            )
        }
        if (lower.contains("profit") || lower.contains("gain") || lower.contains("minus") || lower.contains("difference")),
           let a = primaryNum, let b = secondaryNum {
            return .init(
                expression: "{\(a.name)} - {\(b.name)}",
                explanation: "Subtracts {\(b.name)} from {\(a.name)}."
            )
        }
        if (lower.contains("average") || lower.contains("avg") || lower.contains("mean")),
           numericFields.count >= 2 {
            let targets = (mentionedNums.count >= 2 ? mentionedNums : Array(numericFields.prefix(3)))
            let args = targets.map { "{\($0.name)}" }.joined(separator: ", ")
            return .init(
                expression: "ROUND(AVG(\(args)), 2)",
                explanation: "Computes the arithmetic average across \(args)."
            )
        }
        if (lower.contains("sum") || lower.contains("add") || lower.contains("plus")),
           let a = primaryNum, let b = secondaryNum {
            return .init(
                expression: "SUM({\(a.name)}, {\(b.name)})",
                explanation: "Adds {\(a.name)} and {\(b.name)} together."
            )
        }
        if (lower.contains("total") || lower.contains("multiply") || lower.contains("times")),
           let a = primaryNum, let b = secondaryNum {
            return .init(
                expression: "ROUND({\(a.name)} * {\(b.name)}, 2)",
                explanation: "Multiplies {\(a.name)} by {\(b.name)}."
            )
        }

        // 5. Conditional IF(...)
        if (lower.contains("if ") || lower.contains("when ") || lower.contains("threshold")),
           let num = primaryNum {
            let threshold = extractFirstNumber(in: lower) ?? 4
            return .init(
                expression: "IF({\(num.name)} >= \(Int(threshold)), \"High\", \"Standard\")",
                explanation: "Returns \"High\" when {\(num.name)} is at least \(Int(threshold)), otherwise \"Standard\"."
            )
        }

        // 6. Concatenation / Fallback
        if let f1 = eligible.first, let f2 = eligible.dropFirst().first {
            if let a = primaryNum, let b = secondaryNum {
                return .init(
                    expression: "{\(a.name)} * {\(b.name)}",
                    explanation: "Computes {\(a.name)} multiplied by {\(b.name)}."
                )
            }
            return .init(
                expression: "CONCAT({\(f1.name)}, \" — \", {\(f2.name)})",
                explanation: "Combines {\(f1.name)} and {\(f2.name)} into a formatted label."
            )
        }
        if let solo = eligible.first {
            return .init(
                expression: "{\(solo.name)}",
                explanation: "References {\(solo.name)}."
            )
        }
        return .init(expression: "TODAY()", explanation: "Returns today's calendar date.")
    }

    public static func isValidFormulaSyntax(_ expression: String, fields: [FieldDefinition]) -> Bool {
        let colID = fields.first?.collectionID ?? UUID()
        var dummyValues: [UUID: FieldValue] = [:]
        for f in fields {
            switch f.kind {
            case .currency: dummyValues[f.id] = .currency(100)
            case .integer, .rating: dummyValues[f.id] = .integer(5)
            case .decimal, .timeInterval: dummyValues[f.id] = .decimal(12.5)
            case .date: dummyValues[f.id] = .date(Date())
            case .checkbox: dummyValues[f.id] = .boolean(true)
            default: dummyValues[f.id] = .text("Monthly")
            }
        }
        let doc = DocumentRecord(collectionID: colID, values: dummyValues)
        let ctx = FormulaEvaluationContext(
            fieldsByCollection: [colID: fields],
            documentsByID: [doc.id: doc]
        )
        let evaluated = FormulaAndSummaryEngine.evaluateExpression(expression, on: doc, in: ctx)
        if case .text(let s) = evaluated, (s == "#ERR" || s == "#CYCLE") {
            return false
        }
        return true
    }

    private static func extractFirstNumber(in text: String) -> Double? {
        guard let regex = try? NSRegularExpression(pattern: #"(\d+(?:\.\d+)?)"#) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let r = Range(match.range(at: 1), in: text) else { return nil }
        return Double(text[r])
    }
}

// MARK: - 3. On-Device Vision + Apple Intelligence Receipt, Label & Shelf Field Extractor

public struct CurioExtractedFieldCandidate: Identifiable, Hashable, Sendable {
    public var id: UUID { fieldID }
    public var fieldID: UUID
    public var fieldName: String
    public var fieldKind: FieldKind
    public var value: FieldValue
    public var displayPreview: String

    public init(fieldID: UUID, fieldName: String, fieldKind: FieldKind, value: FieldValue, displayPreview: String) {
        self.fieldID = fieldID
        self.fieldName = fieldName
        self.fieldKind = fieldKind
        self.value = value
        self.displayPreview = displayPreview
    }
}

public struct CurioReceiptShelfScanResult: Hashable, Sendable {
    public var recognizedText: String
    public var candidates: [CurioExtractedFieldCandidate]
    public var usedOnDeviceFoundationModel: Bool

    public init(
        recognizedText: String,
        candidates: [CurioExtractedFieldCandidate],
        usedOnDeviceFoundationModel: Bool = false
    ) {
        self.recognizedText = recognizedText
        self.candidates = candidates
        self.usedOnDeviceFoundationModel = usedOnDeviceFoundationModel
    }
}

public enum CurioReceiptAndShelfExtractor {
    public static func extractFromAttachmentData(
        _ data: Data,
        fileExtension: String,
        fields: [FieldDefinition]
    ) async -> CurioReceiptShelfScanResult {
        let ocr = AttachmentDocumentOCREngine.inspectAttachment(
            data: data,
            fileExtension: fileExtension,
            performVisionOCR: true
        )
        let text = ocr.extractedText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return await extractFromRecognizedText(text, fields: fields)
    }

    public static func extractFromRecognizedText(
        _ rawText: String,
        fields: [FieldDefinition]
    ) async -> CurioReceiptShelfScanResult {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        let eligibleFields = fields.filter {
            $0.kind != .secret && $0.kind != .formula && $0.kind != .summary
                && $0.kind != .inverseRelationship && $0.kind != .image && $0.kind != .attachment
        }
        guard !trimmed.isEmpty, !eligibleFields.isEmpty else {
            return CurioReceiptShelfScanResult(recognizedText: trimmed, candidates: [])
        }

        var byFieldID: [UUID: CurioExtractedFieldCandidate] = [:]
        for c in extractDeterministicCandidates(from: trimmed, fields: eligibleFields) {
            byFieldID[c.fieldID] = c
        }

        var usedFM = false
        #if canImport(FoundationModels) && (os(iOS) || os(macOS))
        if #available(macOS 26.0, iOS 26.0, *),
           case .available = SystemLanguageModel.default.availability {
            let schemaDesc = eligibleFields.map { "\($0.name) [\($0.kind.rawValue)]" }.joined(separator: ", ")
            let clippedOCR = String(trimmed.prefix(3_500))
            do {
                let session = LanguageModelSession(
                    instructions: """
                    Extract structured field values from OCR text of a receipt, product label, book cover, or shelf tag.
                    Only output fields whose values are clearly present in the OCR text.
                    Format dates as YYYY-MM-DD and currency/numbers without currency symbols.
                    """
                )
                let response = try await session.respond(
                    to: """
                    Target schema fields: \(schemaDesc)
                    OCR Text:
                    \(clippedOCR)
                    """,
                    generating: CurioFMExtractedDocument.self
                )
                for pair in response.content.pairs {
                    guard let field = eligibleFields.first(where: {
                        $0.name.caseInsensitiveCompare(pair.fieldName.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
                    }) else { continue }
                    if let coerced = coerceExtractedString(pair.extractedValue, for: field) {
                        byFieldID[field.id] = coerced
                        usedFM = true
                    }
                }
            } catch {
                // Keep deterministic Vision + NSDataDetector candidates
            }
        }
        #endif

        let ordered = eligibleFields.compactMap { byFieldID[$0.id] }
        return CurioReceiptShelfScanResult(
            recognizedText: trimmed,
            candidates: ordered,
            usedOnDeviceFoundationModel: usedFM
        )
    }

    public static func extractDeterministicCandidates(
        from text: String,
        fields: [FieldDefinition]
    ) -> [CurioExtractedFieldCandidate] {
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        // Detect Dates, URLs, Phones, Addresses via NSDataDetector
        var detectedDates: [Date] = []
        var detectedURL: String?
        var detectedEmail: String?
        var detectedPhone: String?

        let types: NSTextCheckingResult.CheckingType = [.date, .link, .phoneNumber]
        if let detector = try? NSDataDetector(types: types.rawValue) {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            for match in detector.matches(in: text, options: [], range: range) {
                if let dt = match.date {
                    detectedDates.append(dt)
                }
                if let url = match.url {
                    if url.scheme?.lowercased() == "mailto" {
                        if detectedEmail == nil {
                            detectedEmail = url.absoluteString.replacingOccurrences(of: "mailto:", with: "")
                        }
                    } else if detectedURL == nil {
                        detectedURL = url.absoluteString
                    }
                }
                if let phone = match.phoneNumber, detectedPhone == nil {
                    detectedPhone = phone
                }
            }
        }

        // Detect Currency / Total Amounts (prefer explicit "Total $XX.XX", else largest $XX.XX decimal)
        let extractedTotalDecimal = extractReceiptTotalDecimal(from: lines)
        // Detect ISBN / UPC / EAN / Serial codes
        let extractedBarcode = extractBarcodeOrSerial(from: text)
        // Top merchant / headline line (skip pure numbers/dates/headers like "RECEIPT")
        let headline = lines.first { line in
            let upper = line.uppercased()
            guard line.count >= 3,
                  upper != "RECEIPT",
                  upper != "INVOICE",
                  upper != "TAX INVOICE",
                  !line.allSatisfy({ $0.isNumber || $0.isPunctuation || $0.isWhitespace }) else {
                return false
            }
            return true
        }

        // Also parse explicit "Key: Value" lines (e.g. "Serial Number: SN-94820", "Author: Frank Herbert")
        var explicitKeyValues: [String: String] = [:]
        for line in lines {
            if let colon = line.firstIndex(of: ":") {
                let k = line[..<colon].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let v = line[line.index(after: colon)...].trimmingCharacters(in: .whitespacesAndNewlines)
                if !k.isEmpty, !v.isEmpty {
                    explicitKeyValues[k] = v
                }
            }
        }

        var results: [CurioExtractedFieldCandidate] = []
        var usedPrimaryHeadline = false

        for field in fields {
            let fl = field.name.lowercased()

            // 1. Explicit Key: Value match
            if let kv = explicitKeyValues.first(where: { fl == $0.key || fl.contains($0.key) || $0.key.contains(fl) }),
               let coerced = coerceExtractedString(kv.value, for: field) {
                results.append(coerced)
                if field.isPrimaryTitle { usedPrimaryHeadline = true }
                continue
            }

            switch field.kind {
            case .currency:
                if let dec = extractedTotalDecimal {
                    results.append(.init(
                        fieldID: field.id,
                        fieldName: field.name,
                        fieldKind: field.kind,
                        value: .currency(dec),
                        displayPreview: "$\(NSDecimalNumber(decimal: dec).stringValue)"
                    ))
                }
            case .decimal:
                if (fl.contains("price") || fl.contains("total") || fl.contains("amount") || fl.contains("cost")),
                   let dec = extractedTotalDecimal {
                    let dbl = NSDecimalNumber(decimal: dec).doubleValue
                    results.append(.init(
                        fieldID: field.id,
                        fieldName: field.name,
                        fieldKind: field.kind,
                        value: .decimal(dbl),
                        displayPreview: String(format: "%.2f", dbl)
                    ))
                }
            case .date:
                if let firstDate = detectedDates.first {
                    let chosen: Date
                    if (fl.contains("expir") || fl.contains("warranty") || fl.contains("due")), detectedDates.count >= 2 {
                        chosen = detectedDates.max() ?? firstDate
                    } else {
                        chosen = firstDate
                    }
                    results.append(.init(
                        fieldID: field.id,
                        fieldName: field.name,
                        fieldKind: field.kind,
                        value: .date(chosen),
                        displayPreview: chosen.formatted(date: .abbreviated, time: .omitted)
                    ))
                }
            case .barcode:
                if let code = extractedBarcode {
                    results.append(.init(
                        fieldID: field.id,
                        fieldName: field.name,
                        fieldKind: field.kind,
                        value: .text(code),
                        displayPreview: code
                    ))
                }
            case .url:
                if let u = detectedURL {
                    results.append(.init(fieldID: field.id, fieldName: field.name, fieldKind: field.kind, value: .text(u), displayPreview: u))
                }
            case .email:
                if let e = detectedEmail {
                    results.append(.init(fieldID: field.id, fieldName: field.name, fieldKind: field.kind, value: .text(e), displayPreview: e))
                }
            case .phone:
                if let ph = detectedPhone {
                    results.append(.init(fieldID: field.id, fieldName: field.name, fieldKind: field.kind, value: .text(ph), displayPreview: ph))
                }
            case .select:
                let matchedOpt = field.configuration.inlineOptions.first { opt in
                    text.range(of: opt.name, options: .caseInsensitive) != nil
                }
                if let opt = matchedOpt {
                    results.append(.init(fieldID: field.id, fieldName: field.name, fieldKind: field.kind, value: .select(opt.name), displayPreview: opt.name))
                }
            case .text:
                if (field.isPrimaryTitle && !usedPrimaryHeadline)
                    || fl.contains("merchant") || fl.contains("vendor") || fl.contains("store") || fl.contains("brand") {
                    if let h = headline {
                        results.append(.init(fieldID: field.id, fieldName: field.name, fieldKind: field.kind, value: .text(h), displayPreview: h))
                        if field.isPrimaryTitle { usedPrimaryHeadline = true }
                    }
                } else if (fl.contains("serial") || fl.contains("isbn") || fl.contains("sku") || fl.contains("upc")),
                          let code = extractedBarcode {
                    results.append(.init(fieldID: field.id, fieldName: field.name, fieldKind: field.kind, value: .text(code), displayPreview: code))
                }
            default:
                break
            }
        }
        return results
    }

    private static func coerceExtractedString(_ raw: String, for field: FieldDefinition) -> CurioExtractedFieldCandidate? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }

        switch field.kind {
        case .text, .multilineText:
            return .init(fieldID: field.id, fieldName: field.name, fieldKind: field.kind, value: .text(s), displayPreview: s)
        case .currency:
            let cleaned = s.replacingOccurrences(of: #"[^0-9.\-]"#, with: "", options: .regularExpression)
            if let dec = Decimal(string: cleaned) {
                return .init(fieldID: field.id, fieldName: field.name, fieldKind: field.kind, value: .currency(dec), displayPreview: "$\(cleaned)")
            }
        case .decimal:
            let cleaned = s.replacingOccurrences(of: #"[^0-9.\-]"#, with: "", options: .regularExpression)
            if let dbl = Double(cleaned) {
                return .init(fieldID: field.id, fieldName: field.name, fieldKind: field.kind, value: .decimal(dbl), displayPreview: cleaned)
            }
        case .integer, .rating:
            let cleaned = s.replacingOccurrences(of: #"[^0-9\-]"#, with: "", options: .regularExpression)
            if let n = Int(cleaned) {
                let clamped = field.kind == .rating ? max(1, min(5, n)) : n
                let val: FieldValue = .integer(Int64(clamped))
                return .init(fieldID: field.id, fieldName: field.name, fieldKind: field.kind, value: val, displayPreview: "\(n)")
            }
        case .date:
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withFullDate]
            if let dt = iso.date(from: String(s.prefix(10))) {
                return .init(fieldID: field.id, fieldName: field.name, fieldKind: field.kind, value: .date(dt), displayPreview: dt.formatted(date: .abbreviated, time: .omitted))
            }
            if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue),
               let m = detector.firstMatch(in: s, range: NSRange(s.startIndex..<s.endIndex, in: s)),
               let dt = m.date {
                return .init(fieldID: field.id, fieldName: field.name, fieldKind: field.kind, value: .date(dt), displayPreview: dt.formatted(date: .abbreviated, time: .omitted))
            }
        case .barcode:
            return .init(
                fieldID: field.id,
                fieldName: field.name,
                fieldKind: field.kind,
                value: .text(s),
                displayPreview: s
            )
        case .url:
            return .init(fieldID: field.id, fieldName: field.name, fieldKind: field.kind, value: .text(s), displayPreview: s)
        case .email:
            return .init(fieldID: field.id, fieldName: field.name, fieldKind: field.kind, value: .text(s), displayPreview: s)
        case .phone:
            return .init(fieldID: field.id, fieldName: field.name, fieldKind: field.kind, value: .text(s), displayPreview: s)
        case .select:
            if let opt = field.configuration.inlineOptions.first(where: { $0.name.caseInsensitiveCompare(s) == .orderedSame }) {
                return .init(fieldID: field.id, fieldName: field.name, fieldKind: field.kind, value: .select(opt.name), displayPreview: opt.name)
            }
        default:
            break
        }
        return nil
    }

    private static func extractReceiptTotalDecimal(from lines: [String]) -> Decimal? {
        let moneyRegex = try? NSRegularExpression(pattern: #"(?:[$€£]\s*)?(\d{1,6}\.\d{2})\b"#)
        var bestTotalLineAmount: Decimal?
        var fallbackAmounts: [Decimal] = []

        for line in lines {
            let lower = line.lowercased()
            let nsRange = NSRange(line.startIndex..<line.endIndex, in: line)
            let matches = moneyRegex?.matches(in: line, range: nsRange) ?? []
            for m in matches {
                guard let r = Range(m.range(at: 1), in: line),
                      let dec = Decimal(string: String(line[r])) else { continue }
                fallbackAmounts.append(dec)
                if (lower.contains("total") || lower.contains("amount due") || lower.contains("paid"))
                    && !lower.contains("subtotal") {
                    bestTotalLineAmount = dec
                }
            }
        }
        return bestTotalLineAmount ?? fallbackAmounts.max()
    }

    private static func extractBarcodeOrSerial(from text: String) -> String? {
        let patterns = [
            #"(?:ISBN(?:-1[03])?:?\s*)([0-9\-X]{10,17})"#,
            #"(?:UPC|EAN|GTIN|SKU|Serial(?:\s*No\.?|\s*Number)?|S/N):?\s*([A-Z0-9\-]{6,22})"#,
            #"\b(\d{12,13})\b"#
        ]
        for pat in patterns {
            guard let rx = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]) else { continue }
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            if let m = rx.firstMatch(in: text, range: range),
               let r = Range(m.range(at: 1), in: text) {
                return String(text[r]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return nil
    }
}
