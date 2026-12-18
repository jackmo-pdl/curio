import Foundation

/// Read-only context supplied to `FormulaAndSummaryEngine` so formulas can traverse cross-document references
/// and inverse relationships without triggering `eval()` or N+1 SQLite locks.
public struct FormulaEvaluationContext: Sendable {
    public let fieldsByCollection: [UUID: [FieldDefinition]]
    public let documentsByID: [UUID: DocumentRecord]
    /// Keyed by `(targetDocID, sourceFieldID)` -> array of source `DocumentRecord.id`s referencing `targetDocID`.
    public let inverseLinksIndex: [InverseLinkKey: [UUID]]

    public struct InverseLinkKey: Hashable, Sendable {
        public let targetDocID: UUID
        public let sourceFieldID: UUID

        public init(targetDocID: UUID, sourceFieldID: UUID) {
            self.targetDocID = targetDocID
            self.sourceFieldID = sourceFieldID
        }
    }

    public init(
        fieldsByCollection: [UUID: [FieldDefinition]],
        documentsByID: [UUID: DocumentRecord],
        inverseLinksIndex: [InverseLinkKey: [UUID]] = [:]
    ) {
        self.fieldsByCollection = fieldsByCollection
        self.documentsByID = documentsByID
        self.inverseLinksIndex = inverseLinksIndex
    }
}

/// Interactive Formula Builder category groupings for Curio Formulas 2.0.
public enum FormulaCategory: String, CaseIterable, Sendable, Identifiable {
    case mathAndFinance = "Math & Finance"
    case datesAndRenewals = "Dates & Renewals"
    case textAndFormatting = "Text & Cleaning"
    case logicAndConditions = "Logic & Conditions"
    case linkedLookups = "Linked Lookups"

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .mathAndFinance: return "dollarsign.circle"
        case .datesAndRenewals: return "calendar.badge.clock"
        case .textAndFormatting: return "textformat.abc"
        case .logicAndConditions: return "arrow.triangle.branch"
        case .linkedLookups: return "link"
        }
    }
}

/// Structured documentation & one-click insertion metadata for a built-in Curio formula function.
public struct FormulaFunctionSpec: Identifiable, Hashable, Sendable {
    public var id: String { name }
    public let name: String
    public let category: FormulaCategory
    public let signature: String
    public let insertSnippet: String
    /// Exact UTF-16 / Character offset inside `insertSnippet` where the editor cursor should land after insertion.
    public let cursorOffsetInSnippet: Int
    public let summary: String
    public let example: String
    public let exampleOutput: String

    public init(
        name: String,
        category: FormulaCategory,
        signature: String,
        insertSnippet: String,
        cursorOffsetInSnippet: Int,
        summary: String,
        example: String,
        exampleOutput: String
    ) {
        self.name = name
        self.category = category
        self.signature = signature
        self.insertSnippet = insertSnippet
        self.cursorOffsetInSnippet = cursorOffsetInSnippet
        self.summary = summary
        self.example = example
        self.exampleOutput = exampleOutput
    }
}

/// Safe AST Formula & Rollup Summary Evaluator (zero `JavaScriptCore` / `eval()`).
///
/// Supported Formula Syntax Examples:
/// - `{Quantity} * {Unit Price}`
/// - `MONTHLY_COST({Amount}, {Duration})`
/// - `NEXT_RENEWAL({Start Date}, {Duration})`
/// - `ROUND({Price} * 1.0825, 2)`
/// - `IF({Rating} >= 4, "Essential", "Standard")`
/// - `SWITCH({Tier}, "Pro", 29, "Team", 79, 0)`
/// - `CONCAT({Title}, " (", {Year}, ")")`
/// - `REF({Author}, "Nationality")`
/// - `LINK_JOIN({Books}, "Title", ", ")`
extension FormulaAndSummaryEngine {
    static let maxRecursionDepth = 8
    static let maxASTDepth = 64
    static let posixLocale = Locale(identifier: "en_US_POSIX")

    // MARK: - Interactive Function Reference Catalog (Formulas 2.0)

    public static let functionCatalog: [FormulaFunctionSpec] = [
        // 1. Math & Finance
        FormulaFunctionSpec(
            name: "MONTHLY_COST",
            category: .mathAndFinance,
            signature: "MONTHLY_COST(amount, cycle)",
            insertSnippet: "MONTHLY_COST(, \"Monthly\")",
            cursorOffsetInSnippet: 13,
            summary: "Converts any recurring billing amount (Yearly, Quarterly, Weekly, Biweekly, or Monthly) into its equivalent monthly cost.",
            example: "MONTHLY_COST({Amount}, {Duration})",
            exampleOutput: "$9.99"
        ),
        FormulaFunctionSpec(
            name: "ANNUAL_COST",
            category: .mathAndFinance,
            signature: "ANNUAL_COST(amount, cycle)",
            insertSnippet: "ANNUAL_COST(, \"Monthly\")",
            cursorOffsetInSnippet: 12,
            summary: "Normalizes any recurring subscription or membership cost into a full 12-month annual total.",
            example: "ANNUAL_COST({Amount}, {Duration})",
            exampleOutput: "$119.88"
        ),
        FormulaFunctionSpec(
            name: "PMT",
            category: .mathAndFinance,
            signature: "PMT(annualRatePct, months, principal)",
            insertSnippet: "PMT(, 60, 25000)",
            cursorOffsetInSnippet: 4,
            summary: "Calculates the fixed monthly payment for a loan or financed purchase given APR %, term in months, and principal.",
            example: "ROUND(PMT(5.9, 60, {Principal}), 2)",
            exampleOutput: "$482.16"
        ),
        FormulaFunctionSpec(
            name: "COMPOUND",
            category: .mathAndFinance,
            signature: "COMPOUND(principal, annualRatePct, years)",
            insertSnippet: "COMPOUND(, 7, 10)",
            cursorOffsetInSnippet: 9,
            summary: "Projects future compounded value from a starting principal, annual growth rate %, and number of years.",
            example: "ROUND(COMPOUND({Value}, 7, 10), 2)",
            exampleOutput: "$1,967.15"
        ),
        FormulaFunctionSpec(
            name: "SUM",
            category: .mathAndFinance,
            signature: "SUM(a, b, ...)",
            insertSnippet: "SUM(, )",
            cursorOffsetInSnippet: 4,
            summary: "Adds two or more numbers or numeric fields together.",
            example: "SUM({Subtotal}, {Shipping}, {Tax})",
            exampleOutput: "148.50"
        ),
        FormulaFunctionSpec(
            name: "AVG",
            category: .mathAndFinance,
            signature: "AVG(a, b, ...)",
            insertSnippet: "AVG(, )",
            cursorOffsetInSnippet: 4,
            summary: "Computes the arithmetic average across multiple numbers or fields on a document.",
            example: "AVG({Score 1}, {Score 2}, {Score 3})",
            exampleOutput: "88.4"
        ),
        FormulaFunctionSpec(
            name: "MEDIAN",
            category: .mathAndFinance,
            signature: "MEDIAN(a, b, ...)",
            insertSnippet: "MEDIAN(, , )",
            cursorOffsetInSnippet: 7,
            summary: "Returns the middle value of a set of numbers so extreme outliers do not skew your estimate.",
            example: "MEDIAN({Low Quote}, {Mid Quote}, {High Quote})",
            exampleOutput: "450"
        ),
        FormulaFunctionSpec(
            name: "ROUND",
            category: .mathAndFinance,
            signature: "ROUND(number, decimals)",
            insertSnippet: "ROUND(, 2)",
            cursorOffsetInSnippet: 6,
            summary: "Rounds a number to the specified number of decimal places (0 for whole numbers, 2 for cents).",
            example: "ROUND({Price} * 1.0825, 2)",
            exampleOutput: "32.48"
        ),
        FormulaFunctionSpec(
            name: "CEIL",
            category: .mathAndFinance,
            signature: "CEIL(number)",
            insertSnippet: "CEIL()",
            cursorOffsetInSnippet: 5,
            summary: "Rounds a number upward to the next whole integer.",
            example: "CEIL({Hours} / 8)",
            exampleOutput: "3"
        ),
        FormulaFunctionSpec(
            name: "FLOOR",
            category: .mathAndFinance,
            signature: "FLOOR(number)",
            insertSnippet: "FLOOR()",
            cursorOffsetInSnippet: 6,
            summary: "Rounds a number downward to the nearest whole integer.",
            example: "FLOOR({Minutes} / 60)",
            exampleOutput: "2"
        ),
        FormulaFunctionSpec(
            name: "CLAMP",
            category: .mathAndFinance,
            signature: "CLAMP(value, min, max)",
            insertSnippet: "CLAMP(, 0, 100)",
            cursorOffsetInSnippet: 6,
            summary: "Restricts a number so it stays safely between a minimum and maximum bound.",
            example: "CLAMP({Progress}, 0, 100)",
            exampleOutput: "100"
        ),
        FormulaFunctionSpec(
            name: "MIN",
            category: .mathAndFinance,
            signature: "MIN(a, b, ...)",
            insertSnippet: "MIN(, )",
            cursorOffsetInSnippet: 4,
            summary: "Returns the smallest value among the provided numbers.",
            example: "MIN({Retail Price}, {Sale Price})",
            exampleOutput: "24.99"
        ),
        FormulaFunctionSpec(
            name: "MAX",
            category: .mathAndFinance,
            signature: "MAX(a, b, ...)",
            insertSnippet: "MAX(, )",
            cursorOffsetInSnippet: 4,
            summary: "Returns the largest value among the provided numbers.",
            example: "MAX({Bid A}, {Bid B})",
            exampleOutput: "120"
        ),
        FormulaFunctionSpec(
            name: "ABS",
            category: .mathAndFinance,
            signature: "ABS(number)",
            insertSnippet: "ABS()",
            cursorOffsetInSnippet: 4,
            summary: "Returns the non-negative magnitude of a number.",
            example: "ABS({Budget} - {Actual})",
            exampleOutput: "45.00"
        ),
        FormulaFunctionSpec(
            name: "POW",
            category: .mathAndFinance,
            signature: "POW(base, exponent)",
            insertSnippet: "POW(, 2)",
            cursorOffsetInSnippet: 4,
            summary: "Raises a base number to an exponent power.",
            example: "POW({Side}, 2)",
            exampleOutput: "64"
        ),
        FormulaFunctionSpec(
            name: "SQRT",
            category: .mathAndFinance,
            signature: "SQRT(number)",
            insertSnippet: "SQRT()",
            cursorOffsetInSnippet: 5,
            summary: "Computes the positive square root of a number.",
            example: "ROUND(SQRT({Area}), 2)",
            exampleOutput: "12.5"
        ),
        FormulaFunctionSpec(
            name: "CURRENCY",
            category: .mathAndFinance,
            signature: "CURRENCY(amount, code)",
            insertSnippet: "CURRENCY(, \"USD\")",
            cursorOffsetInSnippet: 9,
            summary: "Formats a number as a localized currency string (defaults to \"USD\", supports \"EUR\", \"GBP\", \"JPY\", etc.).",
            example: "CURRENCY({Amount}, \"USD\")",
            exampleOutput: "$15.49"
        ),
        FormulaFunctionSpec(
            name: "PERCENT",
            category: .mathAndFinance,
            signature: "PERCENT(ratioOrPct, decimals)",
            insertSnippet: "PERCENT(, 1)",
            cursorOffsetInSnippet: 8,
            summary: "Formats either a 0–1 ratio (e.g. 0.75) or percentage figure (e.g. 75) cleanly with a % sign.",
            example: "PERCENT({Pages Read} / {Pages}, 0)",
            exampleOutput: "75%"
        ),

        // 2. Dates & Renewals
        FormulaFunctionSpec(
            name: "NEXT_RENEWAL",
            category: .datesAndRenewals,
            signature: "NEXT_RENEWAL(startDate, cycle)",
            insertSnippet: "NEXT_RENEWAL(, \"Monthly\")",
            cursorOffsetInSnippet: 13,
            summary: "Advances a start or billing date by its cycle (Monthly, Yearly, Quarterly, Weekly, Biweekly) to find the next renewal on or after today.",
            example: "NEXT_RENEWAL({Start Date}, {Duration})",
            exampleOutput: "Dec 15, 2026"
        ),
        FormulaFunctionSpec(
            name: "TODAY",
            category: .datesAndRenewals,
            signature: "TODAY()",
            insertSnippet: "TODAY()",
            cursorOffsetInSnippet: 7,
            summary: "Returns today's calendar date for live countdowns, age calculations, and status checks.",
            example: "FORMAT_DATE(TODAY(), \"iso\")",
            exampleOutput: "2026-11-19"
        ),
        FormulaFunctionSpec(
            name: "DAYS_UNTIL",
            category: .datesAndRenewals,
            signature: "DAYS_UNTIL(date)",
            insertSnippet: "DAYS_UNTIL()",
            cursorOffsetInSnippet: 11,
            summary: "Counts whole days remaining from today until a future deadline, warranty expiration, or renewal date.",
            example: "DAYS_UNTIL(NEXT_RENEWAL({Start Date}, {Duration}))",
            exampleOutput: "12"
        ),
        FormulaFunctionSpec(
            name: "DAYS_SINCE",
            category: .datesAndRenewals,
            signature: "DAYS_SINCE(date)",
            insertSnippet: "DAYS_SINCE()",
            cursorOffsetInSnippet: 11,
            summary: "Counts whole days elapsed since a past purchase, release, or acquisition date.",
            example: "DAYS_SINCE({Purchased Date})",
            exampleOutput: "184"
        ),
        FormulaFunctionSpec(
            name: "DATE_DIFF",
            category: .datesAndRenewals,
            signature: "DATE_DIFF(startDate, endDate)",
            insertSnippet: "DATE_DIFF(, )",
            cursorOffsetInSnippet: 10,
            summary: "Calculates the number of days between two dates (endDate minus startDate).",
            example: "DATE_DIFF({Started}, {Finished})",
            exampleOutput: "14"
        ),
        FormulaFunctionSpec(
            name: "MONTHS_BETWEEN",
            category: .datesAndRenewals,
            signature: "MONTHS_BETWEEN(startDate, endDate)",
            insertSnippet: "MONTHS_BETWEEN(, )",
            cursorOffsetInSnippet: 15,
            summary: "Computes the number of calendar months between two dates.",
            example: "MONTHS_BETWEEN({Lease Start}, {Lease End})",
            exampleOutput: "12"
        ),
        FormulaFunctionSpec(
            name: "YEARS_SINCE",
            category: .datesAndRenewals,
            signature: "YEARS_SINCE(date)",
            insertSnippet: "YEARS_SINCE()",
            cursorOffsetInSnippet: 12,
            summary: "Computes completed calendar years elapsed since a date (ideal for anniversaries, age, or equipment lifespan).",
            example: "YEARS_SINCE({Acquired Date})",
            exampleOutput: "3"
        ),
        FormulaFunctionSpec(
            name: "ADD_DAYS",
            category: .datesAndRenewals,
            signature: "ADD_DAYS(date, days)",
            insertSnippet: "ADD_DAYS(, 30)",
            cursorOffsetInSnippet: 9,
            summary: "Adds (or subtracts when negative) a number of days to a date.",
            example: "ADD_DAYS({Trial Start}, 14)",
            exampleOutput: "Dec 3, 2026"
        ),
        FormulaFunctionSpec(
            name: "ADD_MONTHS",
            category: .datesAndRenewals,
            signature: "ADD_MONTHS(date, months)",
            insertSnippet: "ADD_MONTHS(, 12)",
            cursorOffsetInSnippet: 11,
            summary: "Adds (or subtracts) calendar months to a date — great for 12-month or 24-month warranty expirations.",
            example: "ADD_MONTHS({Purchase Date}, 24)",
            exampleOutput: "Nov 19, 2028"
        ),
        FormulaFunctionSpec(
            name: "FORMAT_DATE",
            category: .datesAndRenewals,
            signature: "FORMAT_DATE(date, style)",
            insertSnippet: "FORMAT_DATE(, \"iso\")",
            cursorOffsetInSnippet: 12,
            summary: "Formats a date as text using \"iso\" (YYYY-MM-DD), \"short\", or \"medium\".",
            example: "FORMAT_DATE({Release Date}, \"iso\")",
            exampleOutput: "2026-11-19"
        ),
        FormulaFunctionSpec(
            name: "YEAR",
            category: .datesAndRenewals,
            signature: "YEAR(date)",
            insertSnippet: "YEAR()",
            cursorOffsetInSnippet: 5,
            summary: "Extracts the 4-digit calendar year from a date.",
            example: "YEAR({Release Date})",
            exampleOutput: "2026"
        ),
        FormulaFunctionSpec(
            name: "MONTH",
            category: .datesAndRenewals,
            signature: "MONTH(date)",
            insertSnippet: "MONTH()",
            cursorOffsetInSnippet: 6,
            summary: "Extracts the month number (1–12) from a date.",
            example: "MONTH({Date})",
            exampleOutput: "11"
        ),
        FormulaFunctionSpec(
            name: "DAY",
            category: .datesAndRenewals,
            signature: "DAY(date)",
            insertSnippet: "DAY()",
            cursorOffsetInSnippet: 4,
            summary: "Extracts the day of the month (1–31) from a date.",
            example: "DAY({Date})",
            exampleOutput: "19"
        ),

        // 3. Text & Cleaning
        FormulaFunctionSpec(
            name: "CONCAT",
            category: .textAndFormatting,
            signature: "CONCAT(a, b, ...)",
            insertSnippet: "CONCAT(, \" — \", )",
            cursorOffsetInSnippet: 7,
            summary: "Joins multiple text strings, fields, or numbers into one combined label.",
            example: "CONCAT({Title}, \" (\", {Year}, \")\")",
            exampleOutput: "Dune (1965)"
        ),
        FormulaFunctionSpec(
            name: "PROPER",
            category: .textAndFormatting,
            signature: "PROPER(text)",
            insertSnippet: "PROPER()",
            cursorOffsetInSnippet: 7,
            summary: "Capitalizes the first letter of each word for clean Title Case formatting.",
            example: "PROPER({Author})",
            exampleOutput: "Ursula K. Le Guin"
        ),
        FormulaFunctionSpec(
            name: "UPPER",
            category: .textAndFormatting,
            signature: "UPPER(text)",
            insertSnippet: "UPPER()",
            cursorOffsetInSnippet: 6,
            summary: "Converts text to ALL UPPERCASE.",
            example: "UPPER({SKU})",
            exampleOutput: "CUR-4092"
        ),
        FormulaFunctionSpec(
            name: "LOWER",
            category: .textAndFormatting,
            signature: "LOWER(text)",
            insertSnippet: "LOWER()",
            cursorOffsetInSnippet: 6,
            summary: "Converts text to all lowercase (handy for slugs, tags, and email normalization).",
            example: "LOWER({Email})",
            exampleOutput: "hello@curiodb.app"
        ),
        FormulaFunctionSpec(
            name: "TRIM",
            category: .textAndFormatting,
            signature: "TRIM(text)",
            insertSnippet: "TRIM()",
            cursorOffsetInSnippet: 5,
            summary: "Strips accidental leading and trailing spaces or line breaks from imported text.",
            example: "TRIM({Imported Name})",
            exampleOutput: "Clean Title"
        ),
        FormulaFunctionSpec(
            name: "LEFT",
            category: .textAndFormatting,
            signature: "LEFT(text, count)",
            insertSnippet: "LEFT(, 4)",
            cursorOffsetInSnippet: 5,
            summary: "Extracts the first N characters from the start of a text value.",
            example: "LEFT({Catalog Code}, 3)",
            exampleOutput: "ECM"
        ),
        FormulaFunctionSpec(
            name: "RIGHT",
            category: .textAndFormatting,
            signature: "RIGHT(text, count)",
            insertSnippet: "RIGHT(, 4)",
            cursorOffsetInSnippet: 6,
            summary: "Extracts the last N characters from the end of a text value (such as last 4 digits).",
            example: "RIGHT({Card}, 4)",
            exampleOutput: "4821"
        ),
        FormulaFunctionSpec(
            name: "SLICE",
            category: .textAndFormatting,
            signature: "SLICE(text, start, length)",
            insertSnippet: "SLICE(, 0, 5)",
            cursorOffsetInSnippet: 6,
            summary: "Extracts a substring starting at 0-based index `start` for `length` characters.",
            example: "SLICE({ISBN}, 4, 6)",
            exampleOutput: "044117"
        ),
        FormulaFunctionSpec(
            name: "REPLACE",
            category: .textAndFormatting,
            signature: "REPLACE(text, target, replacement)",
            insertSnippet: "REPLACE(, \"\", \"\")",
            cursorOffsetInSnippet: 8,
            summary: "Replaces every occurrence of `target` inside `text` with `replacement`.",
            example: "REPLACE({Website}, \"https://\", \"\")",
            exampleOutput: "curiodb.app"
        ),
        FormulaFunctionSpec(
            name: "LEN",
            category: .textAndFormatting,
            signature: "LEN(text)",
            insertSnippet: "LEN()",
            cursorOffsetInSnippet: 4,
            summary: "Counts the number of characters in a text value.",
            example: "LEN({Notes})",
            exampleOutput: "142"
        ),
        FormulaFunctionSpec(
            name: "REGEX_EXTRACT",
            category: .textAndFormatting,
            signature: "REGEX_EXTRACT(text, pattern)",
            insertSnippet: "REGEX_EXTRACT(, \"([0-9]+)\")",
            cursorOffsetInSnippet: 14,
            summary: "Extracts the first regular-expression match (or first capture group) from text.",
            example: "REGEX_EXTRACT({Website}, \"https?://([^/]+)\")",
            exampleOutput: "netflix.com"
        ),
        FormulaFunctionSpec(
            name: "REGEX_MATCH",
            category: .textAndFormatting,
            signature: "REGEX_MATCH(text, pattern)",
            insertSnippet: "REGEX_MATCH(, \"^[0-9]{13}$\")",
            cursorOffsetInSnippet: 12,
            summary: "Returns true if the text matches the given regular expression pattern.",
            example: "REGEX_MATCH({ISBN}, \"^97[89][0-9]{10}$\")",
            exampleOutput: "Yes"
        ),

        // 4. Logic & Conditions
        FormulaFunctionSpec(
            name: "IF",
            category: .logicAndConditions,
            signature: "IF(condition, whenTrue, whenFalse)",
            insertSnippet: "IF(, \"Yes\", \"No\")",
            cursorOffsetInSnippet: 3,
            summary: "Evaluates a condition and returns the first result when true, or the fallback result when false.",
            example: "IF({Rating} >= 4, \"Essential\", \"Archive\")",
            exampleOutput: "Essential"
        ),
        FormulaFunctionSpec(
            name: "SWITCH",
            category: .logicAndConditions,
            signature: "SWITCH(expr, match1, val1, ..., fallback)",
            insertSnippet: "SWITCH(, \"\", \"\", \"\")",
            cursorOffsetInSnippet: 7,
            summary: "Matches a field against clean value pairs without deeply nested IF statements.",
            example: "SWITCH({Status}, \"Reading\", \"📖 Active\", \"Finished\", \"✅ Done\", \"📚 Queue\")",
            exampleOutput: "📖 Active"
        ),
        FormulaFunctionSpec(
            name: "COALESCE",
            category: .logicAndConditions,
            signature: "COALESCE(a, b, ...)",
            insertSnippet: "COALESCE(, \"—\")",
            cursorOffsetInSnippet: 9,
            summary: "Returns the first non-empty value in the list — great for clean default fallbacks.",
            example: "COALESCE({Nickname}, {Name}, \"Unnamed\")",
            exampleOutput: "Ursula"
        ),
        FormulaFunctionSpec(
            name: "CONTAINS",
            category: .logicAndConditions,
            signature: "CONTAINS(fieldOrText, search)",
            insertSnippet: "CONTAINS(, \"\")",
            cursorOffsetInSnippet: 9,
            summary: "Checks whether a Set (multi-select) includes an option or whether text contains a phrase.",
            example: "CONTAINS({Genres}, \"Sci-Fi\")",
            exampleOutput: "Yes"
        ),
        FormulaFunctionSpec(
            name: "COUNT_ITEMS",
            category: .logicAndConditions,
            signature: "COUNT_ITEMS(field)",
            insertSnippet: "COUNT_ITEMS()",
            cursorOffsetInSnippet: 12,
            summary: "Counts filled items in a Group, selected tags in a Set, or linked documents on a relationship field.",
            example: "COUNT_ITEMS({Phone Numbers})",
            exampleOutput: "3"
        ),
        FormulaFunctionSpec(
            name: "ITEM_AT",
            category: .logicAndConditions,
            signature: "ITEM_AT({Group}, index)",
            insertSnippet: "ITEM_AT(, 1)",
            cursorOffsetInSnippet: 8,
            summary: "Returns the Nth item from a Group, Set, or Documents field (1 = first item #1, -1 = last item).",
            example: "ITEM_AT({Phone Numbers}, 1)",
            exampleOutput: "(555) 019-2834"
        ),
        FormulaFunctionSpec(
            name: "JOIN_ITEMS",
            category: .textAndFormatting,
            signature: "JOIN_ITEMS({Group}, separator)",
            insertSnippet: "JOIN_ITEMS(, \", \")",
            cursorOffsetInSnippet: 11,
            summary: "Joins all non-empty items in a Group or Set field into one clean text string using a custom separator.",
            example: "JOIN_ITEMS({Ingredients}, \", \")",
            exampleOutput: "Espresso, Oat Milk, Cinnamon"
        ),
        FormulaFunctionSpec(
            name: "EMPTY",
            category: .logicAndConditions,
            signature: "EMPTY(field)",
            insertSnippet: "EMPTY()",
            cursorOffsetInSnippet: 6,
            summary: "Returns true when a field has no value set.",
            example: "IF(EMPTY({ISBN}), \"Missing ISBN\", \"Cataloged\")",
            exampleOutput: "Cataloged"
        ),
        FormulaFunctionSpec(
            name: "NOT_EMPTY",
            category: .logicAndConditions,
            signature: "NOT_EMPTY(field)",
            insertSnippet: "NOT_EMPTY()",
            cursorOffsetInSnippet: 10,
            summary: "Returns true when a field is filled in.",
            example: "NOT_EMPTY({Receipt})",
            exampleOutput: "Yes"
        ),
        FormulaFunctionSpec(
            name: "AND",
            category: .logicAndConditions,
            signature: "AND(cond1, cond2, ...)",
            insertSnippet: "AND(, )",
            cursorOffsetInSnippet: 4,
            summary: "Returns true only when every condition inside is true.",
            example: "AND({Insured}, {Total Value} >= 500)",
            exampleOutput: "Yes"
        ),
        FormulaFunctionSpec(
            name: "OR",
            category: .logicAndConditions,
            signature: "OR(cond1, cond2, ...)",
            insertSnippet: "OR(, )",
            cursorOffsetInSnippet: 3,
            summary: "Returns true when at least one condition inside is true.",
            example: "OR({Status} == \"Reading\", {Rating} == 5)",
            exampleOutput: "Yes"
        ),
        FormulaFunctionSpec(
            name: "NOT",
            category: .logicAndConditions,
            signature: "NOT(condition)",
            insertSnippet: "NOT()",
            cursorOffsetInSnippet: 4,
            summary: "Flips true to false and false to true.",
            example: "NOT({Archived})",
            exampleOutput: "Yes"
        ),

        // 5. Linked Lookups
        FormulaFunctionSpec(
            name: "REF",
            category: .linkedLookups,
            signature: "REF({LinkField}, \"TargetField\")",
            insertSnippet: "REF(, \"\")",
            cursorOffsetInSnippet: 4,
            summary: "Reads a field from a linked Document in another collection (also available via {Link.Field} shorthand).",
            example: "REF({Author}, \"Country\")",
            exampleOutput: "Italy"
        ),
        FormulaFunctionSpec(
            name: "LINK_COUNT",
            category: .linkedLookups,
            signature: "LINK_COUNT({LinkField})",
            insertSnippet: "LINK_COUNT()",
            cursorOffsetInSnippet: 11,
            summary: "Counts how many records are connected through a Document, Documents, or Inverse Relationship field.",
            example: "LINK_COUNT({Books in Library})",
            exampleOutput: "4"
        ),
        FormulaFunctionSpec(
            name: "LINK_SUM",
            category: .linkedLookups,
            signature: "LINK_SUM({LinkField}, \"TargetField\")",
            insertSnippet: "LINK_SUM(, \"\")",
            cursorOffsetInSnippet: 9,
            summary: "Totals a numeric or currency field across all linked or backlinked documents.",
            example: "LINK_SUM({Books in Library}, \"Pages\")",
            exampleOutput: "1,382"
        ),
        FormulaFunctionSpec(
            name: "LINK_AVG",
            category: .linkedLookups,
            signature: "LINK_AVG({LinkField}, \"TargetField\")",
            insertSnippet: "LINK_AVG(, \"\")",
            cursorOffsetInSnippet: 9,
            summary: "Computes the average of a numeric or rating field across all linked documents.",
            example: "ROUND(LINK_AVG({Books in Library}, \"Rating\"), 1)",
            exampleOutput: "4.5"
        ),
        FormulaFunctionSpec(
            name: "LINK_MIN",
            category: .linkedLookups,
            signature: "LINK_MIN({LinkField}, \"TargetField\")",
            insertSnippet: "LINK_MIN(, \"\")",
            cursorOffsetInSnippet: 9,
            summary: "Finds the minimum value of a numeric field across linked documents.",
            example: "LINK_MIN({Books in Library}, \"Year\")",
            exampleOutput: "1969"
        ),
        FormulaFunctionSpec(
            name: "LINK_MAX",
            category: .linkedLookups,
            signature: "LINK_MAX({LinkField}, \"TargetField\")",
            insertSnippet: "LINK_MAX(, \"\")",
            cursorOffsetInSnippet: 9,
            summary: "Finds the maximum value of a numeric field across linked documents.",
            example: "LINK_MAX({Books in Library}, \"Pages\")",
            exampleOutput: "487"
        ),
        FormulaFunctionSpec(
            name: "LINK_JOIN",
            category: .linkedLookups,
            signature: "LINK_JOIN({LinkField}, \"TargetField\", \", \")",
            insertSnippet: "LINK_JOIN(, \"Title\", \", \")",
            cursorOffsetInSnippet: 10,
            summary: "Joins a field from all linked documents into a single formatted string using a custom separator.",
            example: "LINK_JOIN({Books in Library}, \"Title\", \" • \")",
            exampleOutput: "The Dispossessed • The Left Hand of Darkness"
        )
    ]

    public static func functions(in category: FormulaCategory) -> [FormulaFunctionSpec] {
        functionCatalog.filter { $0.category == category }
    }

    public static func searchFunctions(_ query: String) -> [FormulaFunctionSpec] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return functionCatalog }
        return functionCatalog.filter { spec in
            spec.name.localizedCaseInsensitiveContains(trimmed)
                || spec.summary.localizedCaseInsensitiveContains(trimmed)
                || spec.category.rawValue.localizedCaseInsensitiveContains(trimmed)
                || spec.example.localizedCaseInsensitiveContains(trimmed)
        }
    }

    static let supportedFunctionNames: Set<String> = {
        var names = Set(functionCatalog.map(\.name))
        // Include convenient aliases supported by the evaluator
        names.formUnion(["AVERAGE", "CEILING", "POWER", "IS_EMPTY", "JOIN", "INCLUDES"])
        return names
    }()

}
