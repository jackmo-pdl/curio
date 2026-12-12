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
public enum FormulaAndSummaryEngine {
    private static let maxRecursionDepth = 8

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

    private static let supportedFunctionNames: Set<String> = {
        var names = Set(functionCatalog.map(\.name))
        // Include convenient aliases supported by the evaluator
        names.formUnion(["AVERAGE", "CEILING", "POWER", "IS_EMPTY", "JOIN", "INCLUDES"])
        return names
    }()

    // MARK: - Public Entry Points

    public static func evaluateField(
        _ field: FieldDefinition,
        for document: DocumentRecord,
        in context: FormulaEvaluationContext,
        depth: Int = 0
    ) -> FieldValue {
        guard depth < maxRecursionDepth else {
            return .text("#CYCLE")
        }

        switch field.kind {
        case .inverseRelationship:
            let linked = resolveLinkedDocuments(for: field, on: document, in: context)
            return linked.isEmpty ? .empty : .documentRefs(linked.map(\.id))

        case .summary:
            return evaluateSummaryRollupField(field, for: document, in: context, depth: depth)

        case .formula:
            guard let expr = field.configuration.formulaExpression?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !expr.isEmpty else {
                return .empty
            }
            return evaluateExpression(expr, on: document, in: context, depth: depth + 1)

        default:
            return document.values[field.id] ?? .empty
        }
    }

    public static func resolveLinkedDocuments(
        for field: FieldDefinition,
        on document: DocumentRecord,
        in context: FormulaEvaluationContext
    ) -> [DocumentRecord] {
        switch field.kind {
        case .documentReference:
            if case .documentRef(let targetID) = document.values[field.id],
               let target = context.documentsByID[targetID] {
                return [target]
            }
            return []

        case .documents:
            if case .documentRefs(let ids) = document.values[field.id] {
                return ids.compactMap { context.documentsByID[$0] }
            }
            return []

        case .inverseRelationship:
            guard let sourceFieldID = field.configuration.inverseSourceFieldID else {
                return []
            }
            let key = FormulaEvaluationContext.InverseLinkKey(
                targetDocID: document.id,
                sourceFieldID: sourceFieldID
            )
            let ids = context.inverseLinksIndex[key] ?? []
            return ids.compactMap { context.documentsByID[$0] }

        case .group:
            guard field.configuration.groupItemKind == .documentReference,
                  case .group(let items) = document.values[field.id] else {
                return []
            }
            return items.compactMap { item in
                if case .documentRef(let id) = item {
                    return context.documentsByID[id]
                }
                return nil
            }

        default:
            return []
        }
    }

    /// Computes a Summary function across an arbitrary list of documents & target field.
    public static func computeAggregate(
        function: SummaryFunction,
        field: FieldDefinition?,
        documents: [DocumentRecord],
        context: FormulaEvaluationContext,
        depth: Int = 0
    ) -> FieldValue {
        switch function {
        case .count:
            return .integer(Int64(documents.count))

        case .countNotEmpty:
            guard let field else { return .integer(Int64(documents.count)) }
            let filled = documents.filter {
                !evaluateField(field, for: $0, in: context, depth: depth).isEmpty
            }.count
            return .integer(Int64(filled))

        case .percentTrue:
            guard let field, !documents.isEmpty else { return .decimal(0) }
            let trues = documents.filter {
                if case .boolean(true) = evaluateField(field, for: $0, in: context, depth: depth) {
                    return true
                }
                return false
            }.count
            let pct = (Double(trues) / Double(documents.count)) * 100.0
            return .decimal((pct * 10).rounded() / 10)

        case .sum, .average, .minimum, .maximum:
            guard let field else { return .decimal(0) }
            let nums = documents.compactMap {
                evaluateField(field, for: $0, in: context, depth: depth).numericValue
            }
            guard !nums.isEmpty else { return .decimal(0) }
            switch function {
            case .sum:
                return .decimal(nums.reduce(0, +))
            case .average:
                return .decimal(nums.reduce(0, +) / Double(nums.count))
            case .minimum:
                return .decimal(nums.min() ?? 0)
            case .maximum:
                return .decimal(nums.max() ?? 0)
            default:
                return .decimal(0)
            }
        }
    }

    /// Resolves the destination collection ID for a `.documentReference`, `.documents`, `.inverseRelationship`, or `.group` (of `.documentReference`) field.
    public static func resolvedTargetCollectionID(for linkField: FieldDefinition) -> UUID? {
        switch linkField.kind {
        case .documentReference, .documents:
            return linkField.configuration.targetCollectionID
        case .group where linkField.configuration.groupItemKind == .documentReference:
            return linkField.configuration.targetCollectionID
        case .inverseRelationship:
            return linkField.configuration.inverseSourceCollectionID
        default:
            return nil
        }
    }

    // MARK: - Conditional Field Visibility Engine ("Show Only When…")

    /// Evaluates whether `field` should be visible on `document` given its `ConditionalVisibilityRule` (if any).
    /// Primary Title fields always remain visible so documents never lose their identity row.
    public static func isFieldConditionallyVisible(
        _ field: FieldDefinition,
        on document: DocumentRecord,
        collectionFields: [FieldDefinition],
        context: FormulaEvaluationContext,
        depth: Int = 0
    ) -> Bool {
        if field.isPrimaryTitle {
            return true
        }
        guard let rule = field.configuration.conditionalVisibility, rule.isEnabled else {
            return true
        }
        guard depth < maxRecursionDepth else {
            return true
        }

        // Ensure draft/unsaved document & collection schema are present in evaluation context for live form reactivity
        var fieldsMap = context.fieldsByCollection
        if fieldsMap[document.collectionID] == nil || fieldsMap[document.collectionID]?.isEmpty == true {
            fieldsMap[document.collectionID] = collectionFields
        }
        var docsMap = context.documentsByID
        docsMap[document.id] = document
        let effectiveContext = FormulaEvaluationContext(
            fieldsByCollection: fieldsMap,
            documentsByID: docsMap,
            inverseLinksIndex: context.inverseLinksIndex
        )

        switch rule.mode {
        case .rules:
            guard !rule.clauses.isEmpty else { return true }
            let evaluator: (VisibilityConditionClause) -> Bool = { clause in
                guard clause.sourceFieldID != field.id,
                      let sourceField = collectionFields.first(where: { $0.id == clause.sourceFieldID }) else {
                    return true
                }
                return evaluateVisibilityClause(
                    clause,
                    sourceField: sourceField,
                    on: document,
                    in: effectiveContext,
                    depth: depth + 1
                )
            }
            switch rule.matchLogic {
            case .all:
                return rule.clauses.allSatisfy(evaluator)
            case .any:
                return rule.clauses.contains(where: evaluator)
            }

        case .formula:
            let expr = rule.formulaCondition.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !expr.isEmpty else { return true }
            let result = evaluateExpression(expr, on: document, in: effectiveContext, depth: depth + 1)
            return isFieldValueTruthyForVisibility(result)
        }
    }

    /// Convenience filter returning all fields in `collectionFields` whose conditional visibility rules pass on `document`.
    public static func visibleFields(
        in collectionFields: [FieldDefinition],
        on document: DocumentRecord,
        context: FormulaEvaluationContext
    ) -> [FieldDefinition] {
        collectionFields.filter {
            isFieldConditionallyVisible($0, on: document, collectionFields: collectionFields, context: context)
        }
    }

    private static func isFieldValueTruthyForVisibility(_ value: FieldValue) -> Bool {
        switch value {
        case .empty, .secret:
            return false
        case .boolean(let b):
            return b
        case .integer(let i):
            return i != 0
        case .decimal(let d):
            return d != 0 && !d.isNaN
        case .timeInterval(let sec):
            return sec != 0
        case .text(let s), .select(let s), .color(let s):
            let lower = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return !lower.isEmpty && lower != "false" && lower != "no" && lower != "0" && lower != "#err" && lower != "#cycle"
        case .multiSelect(let arr):
            return !arr.isEmpty
        case .documentRefs(let ids):
            return !ids.isEmpty
        case .group(let items):
            return !items.allSatisfy(\.isEmpty)
        case .date, .media, .documentRef:
            return true
        }
    }

    private static func evaluateVisibilityClause(
        _ clause: VisibilityConditionClause,
        sourceField: FieldDefinition,
        on document: DocumentRecord,
        in context: FormulaEvaluationContext,
        depth: Int
    ) -> Bool {
        let rawValue = evaluateField(sourceField, for: document, in: context, depth: depth)
        let target = clause.comparisonValue.trimmingCharacters(in: .whitespacesAndNewlines)

        let isSourceEmpty: Bool = {
            if sourceField.kind == .documentReference || sourceField.kind == .documents || sourceField.kind == .inverseRelationship {
                return resolveLinkedDocuments(for: sourceField, on: document, in: context).isEmpty
            }
            if sourceField.kind == .group && sourceField.configuration.groupItemKind == .documentReference {
                return resolveLinkedDocuments(for: sourceField, on: document, in: context).isEmpty
            }
            return rawValue.isEmpty
        }()

        let renderedString: String = {
            if sourceField.kind == .documentReference || sourceField.kind == .documents || sourceField.kind == .inverseRelationship
                || (sourceField.kind == .group && sourceField.configuration.groupItemKind == .documentReference) {
                let linked = resolveLinkedDocuments(for: sourceField, on: document, in: context)
                return linked.map { targetDoc in
                    let tf = context.fieldsByCollection[targetDoc.collectionID] ?? []
                    return targetDoc.primaryTitle(fields: tf)
                }.joined(separator: ", ")
            }
            let fmt = rawValue.formatted(for: sourceField)
            return fmt.isEmpty ? rawValue.stringValue : fmt
        }()

        switch clause.op {
        case .isEmpty:
            return isSourceEmpty

        case .isNotEmpty:
            return !isSourceEmpty

        case .isTrue:
            if case .boolean(let b) = rawValue { return b }
            return (rawValue.numericValue ?? 0) != 0

        case .isFalse:
            if case .boolean(let b) = rawValue { return !b }
            return isSourceEmpty || (rawValue.numericValue ?? 0) == 0

        case .includesOption, .excludesOption:
            let hasMatch: Bool
            switch rawValue {
            case .multiSelect(let options):
                hasMatch = options.contains { $0.caseInsensitiveCompare(target) == .orderedSame }
            case .select(let option):
                hasMatch = option.caseInsensitiveCompare(target) == .orderedSame
            case .group(let items):
                let itemField = sourceField.syntheticGroupItemField()
                hasMatch = items.contains { item in
                    guard !item.isEmpty else { return false }
                    if case .multiSelect(let nested) = item {
                        return nested.contains { $0.caseInsensitiveCompare(target) == .orderedSame }
                    }
                    return item.stringValue.caseInsensitiveCompare(target) == .orderedSame
                        || item.formatted(for: itemField).caseInsensitiveCompare(target) == .orderedSame
                }
            default:
                hasMatch = !target.isEmpty && renderedString.localizedCaseInsensitiveContains(target)
            }
            return clause.op == .includesOption ? hasMatch : !hasMatch

        case .equals, .notEquals:
            let isEqual: Bool
            if isSourceEmpty && target.isEmpty {
                isEqual = true
            } else if case .select(let opt) = rawValue {
                isEqual = opt.caseInsensitiveCompare(target) == .orderedSame
            } else if case .multiSelect(let opts) = rawValue {
                isEqual = opts.count == 1 && opts[0].caseInsensitiveCompare(target) == .orderedSame
            } else if !target.isEmpty,
                      let lhsNum = rawValue.numericValue,
                      let rhsNum = Double(target.replacingOccurrences(of: "[^0-9.-]", with: "", options: .regularExpression)) {
                isEqual = abs(lhsNum - rhsNum) < 1e-9
            } else {
                isEqual = renderedString.caseInsensitiveCompare(target) == .orderedSame
                    || rawValue.stringValue.caseInsensitiveCompare(target) == .orderedSame
            }
            return clause.op == .equals ? isEqual : !isEqual

        case .contains, .notContains:
            guard !target.isEmpty else {
                return clause.op == .notContains
            }
            let found: Bool
            switch rawValue {
            case .multiSelect(let opts):
                found = opts.contains { $0.localizedCaseInsensitiveContains(target) }
            case .group(let items):
                let itemField = sourceField.syntheticGroupItemField()
                found = items.contains { item in
                    !item.isEmpty && (
                        item.stringValue.localizedCaseInsensitiveContains(target)
                            || item.formatted(for: itemField).localizedCaseInsensitiveContains(target)
                    )
                }
            default:
                found = renderedString.localizedCaseInsensitiveContains(target)
                    || rawValue.stringValue.localizedCaseInsensitiveContains(target)
            }
            return clause.op == .contains ? found : !found

        case .startsWith:
            guard !target.isEmpty else { return false }
            let lowerTarget = target.lowercased()
            return renderedString.lowercased().hasPrefix(lowerTarget)
                || rawValue.stringValue.lowercased().hasPrefix(lowerTarget)

        case .greaterThan, .greaterOrEqual, .lessThan, .lessOrEqual:
            if case .date(let lhsDate) = rawValue,
               case .date(let rhsDate) = FieldValue.parseCSVCell(target, as: .date) {
                switch clause.op {
                case .greaterThan: return lhsDate > rhsDate
                case .greaterOrEqual: return lhsDate >= rhsDate
                case .lessThan: return lhsDate < rhsDate
                case .lessOrEqual: return lhsDate <= rhsDate
                default: return false
                }
            }
            let cleanNumericTarget = target.replacingOccurrences(of: "[^0-9.-]", with: "", options: .regularExpression)
            guard !cleanNumericTarget.isEmpty,
                  let lhsNum = rawValue.numericValue,
                  let rhsNum = Double(cleanNumericTarget) else {
                return false
            }
            switch clause.op {
            case .greaterThan: return lhsNum > rhsNum
            case .greaterOrEqual: return lhsNum >= rhsNum - 1e-9
            case .lessThan: return lhsNum < rhsNum
            case .lessOrEqual: return lhsNum <= rhsNum + 1e-9
            default: return false
            }
        }
    }

    private static func evaluateSummaryRollupField(
        _ field: FieldDefinition,
        for document: DocumentRecord,
        in context: FormulaEvaluationContext,
        depth: Int
    ) -> FieldValue {
        let collectionFields = context.fieldsByCollection[document.collectionID] ?? []
        guard let linkFieldID = field.configuration.rollupLinkFieldID,
              let linkField = collectionFields.first(where: { $0.id == linkFieldID }) else {
            return .empty
        }
        let linkedDocs = resolveLinkedDocuments(for: linkField, on: document, in: context)
        let fn = field.configuration.rollupFunction ?? .count
        if fn == .count {
            return .integer(Int64(linkedDocs.count))
        }
        guard let targetName = field.configuration.rollupTargetFieldName?.trimmingCharacters(in: .whitespacesAndNewlines),
              !targetName.isEmpty else {
            return .decimal(0)
        }
        let targetColID = resolvedTargetCollectionID(for: linkField) ?? linkedDocs.first?.collectionID
        let targetFields = targetColID.flatMap { context.fieldsByCollection[$0] } ?? []
        let targetField = targetFields.first {
            $0.name.caseInsensitiveCompare(targetName) == .orderedSame
        }
        return computeAggregate(
            function: fn,
            field: targetField,
            documents: linkedDocs,
            context: context,
            depth: depth + 1
        )
    }

    // MARK: - Expression Validation & Tokenizer / Recursive-Descent AST Parser

    /// Validates a formula expression and returns a clear, human-friendly diagnostic message, or `nil` when valid.
    public static func validateExpression(
        _ expression: String,
        collectionFields: [FieldDefinition],
        fieldsByCollection: [UUID: [FieldDefinition]] = [:]
    ) -> String? {
        let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Delimiter checks with actionable guidance
        var openBraces = 0
        var openBrackets = 0
        var openParens = 0
        var activeQuote: Character?
        var prevBackslash = false

        for ch in trimmed {
            if let q = activeQuote {
                if ch == q && !prevBackslash {
                    activeQuote = nil
                }
                prevBackslash = (ch == "\\" && !prevBackslash)
                continue
            }
            if ch == "\"" || ch == "'" {
                activeQuote = ch
                continue
            }
            if ch == "{" { openBraces += 1 }
            if ch == "}" { openBraces -= 1 }
            if ch == "[" { openBrackets += 1 }
            if ch == "]" { openBrackets -= 1 }
            if ch == "(" { openParens += 1 }
            if ch == ")" { openParens -= 1 }

            if openBraces < 0 {
                return "Unexpected closing '}' in field reference — open field names with '{' like {Amount}."
            }
            if openBrackets < 0 {
                return "Unexpected closing ']' in field reference."
            }
            if openParens < 0 {
                return "Unbalanced parentheses — unexpected closing ')'."
            }
        }

        if let q = activeQuote {
            return "Unclosed quote (\(q)) in text literal — wrap text in matching quotes."
        }
        if openBraces != 0 {
            return "Unclosed '{' in field reference — close field names like {Amount}."
        }
        if openBrackets != 0 {
            return "Unclosed '[' in field reference."
        }
        if openParens > 0 {
            let suffix = openParens == 1 ? "missing ')'" : "missing \(openParens) closing ')'s"
            return "Unbalanced parentheses — \(suffix)."
        }

        do {
            let tokens = try tokenize(trimmed)
            var parser = Parser(tokens: tokens)
            let ast = try parser.parseExpression()
            return validateASTNode(
                ast,
                collectionFields: collectionFields,
                fieldsByCollection: fieldsByCollection
            )
        } catch let err as FormulaParseError {
            return err.friendlyMessage
        } catch {
            return "Check operator or function syntax — e.g. {Amount} * 12 or MONTHLY_COST({Amount}, {Duration})."
        }
    }

    private static func validateASTNode(
        _ node: ASTNode,
        collectionFields: [FieldDefinition],
        fieldsByCollection: [UUID: [FieldDefinition]]
    ) -> String? {
        switch node {
        case .number, .string, .bool:
            return nil

        case .field(let refName):
            return validateFieldReference(
                refName,
                collectionFields: collectionFields,
                fieldsByCollection: fieldsByCollection
            )

        case .unaryMinus(let inner), .unaryNot(let inner):
            return validateASTNode(inner, collectionFields: collectionFields, fieldsByCollection: fieldsByCollection)

        case .binary(_, let lhs, let rhs):
            if let lErr = validateASTNode(lhs, collectionFields: collectionFields, fieldsByCollection: fieldsByCollection) {
                return lErr
            }
            return validateASTNode(rhs, collectionFields: collectionFields, fieldsByCollection: fieldsByCollection)

        case .call(let fnName, let args):
            if !supportedFunctionNames.contains(fnName) {
                if let suggestion = closestFunctionSuggestion(for: fnName) {
                    return "Unknown function '\(fnName)()'. Did you mean '\(suggestion)()'?"
                }
                return "Unknown function '\(fnName)()'. Browse the Function Reference below to insert a built-in function."
            }
            for arg in args {
                if let argErr = validateASTNode(arg, collectionFields: collectionFields, fieldsByCollection: fieldsByCollection) {
                    return argErr
                }
            }
            return nil
        }
    }

    private static func validateFieldReference(
        _ refName: String,
        collectionFields: [FieldDefinition],
        fieldsByCollection: [UUID: [FieldDefinition]]
    ) -> String? {
        let cleaned = refName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            return "Empty field reference '{}' — choose a field name like {Title}."
        }
        if collectionFields.contains(where: { $0.name.caseInsensitiveCompare(cleaned) == .orderedSame }) {
            return nil
        }
        if let dotIndex = cleaned.firstIndex(of: ".") {
            let linkPart = String(cleaned[..<dotIndex]).trimmingCharacters(in: .whitespaces)
            let targetPart = String(cleaned[cleaned.index(after: dotIndex)...]).trimmingCharacters(in: .whitespaces)
            guard let linkField = collectionFields.first(where: { $0.name.caseInsensitiveCompare(linkPart) == .orderedSame }) else {
                let availableLinks = collectionFields
                    .filter { $0.kind == .documentReference || $0.kind == .documents || $0.kind == .inverseRelationship }
                    .map(\.name)
                let hint = availableLinks.isEmpty
                    ? ""
                    : " Available link fields: \(availableLinks.joined(separator: ", "))."
                return "Unknown link field '{\(linkPart)}' in '{\(cleaned)}'.\(hint)"
            }
            if let targetColID = resolvedTargetCollectionID(for: linkField),
               let targetFields = fieldsByCollection[targetColID],
               !targetFields.isEmpty,
               !targetFields.contains(where: { $0.name.caseInsensitiveCompare(targetPart) == .orderedSame }) {
                let targetList = targetFields.map(\.name).prefix(6).joined(separator: ", ")
                let ellipsis = targetFields.count > 6 ? "…" : ""
                return "Linked collection has no field named '\(targetPart)'. Available fields: \(targetList)\(ellipsis)."
            }
            return nil
        }

        let availableNames = collectionFields.map(\.name)
        let preview = availableNames.prefix(6).joined(separator: ", ")
        let ellipsis = availableNames.count > 6 ? "…" : ""
        let hint = preview.isEmpty ? "" : " Available fields: \(preview)\(ellipsis)."
        return "Unknown field '{\(cleaned)}'.\(hint)"
    }

    private static func closestFunctionSuggestion(for raw: String) -> String? {
        let upper = raw.uppercased()
        var bestName: String?
        var bestScore = Int.max
        for candidate in supportedFunctionNames {
            if candidate.hasPrefix(upper) || upper.hasPrefix(candidate) {
                return candidate
            }
            let dist = levenshteinDistance(upper, candidate)
            if dist < bestScore && dist <= 3 {
                bestScore = dist
                bestName = candidate
            }
        }
        return bestName
    }

    private static func levenshteinDistance(_ lhs: String, _ rhs: String) -> Int {
        let a = Array(lhs)
        let b = Array(rhs)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var prev = Array(0...b.count)
        for (i, ca) in a.enumerated() {
            var curr = [i + 1] + Array(repeating: 0, count: b.count)
            for (j, cb) in b.enumerated() {
                let cost = (ca == cb) ? 0 : 1
                curr[j + 1] = min(
                    curr[j] + 1,
                    min(prev[j + 1] + 1, prev[j] + cost)
                )
            }
            prev = curr
        }
        return prev[b.count]
    }

    public static func evaluateExpression(
        _ expression: String,
        on document: DocumentRecord,
        in context: FormulaEvaluationContext,
        depth: Int = 0
    ) -> FieldValue {
        do {
            let tokens = try tokenize(expression)
            var parser = Parser(tokens: tokens)
            let ast = try parser.parseExpression()
            let val = evalAST(ast, on: document, in: context, depth: depth)
            return val.toFieldValue()
        } catch {
            return .text("#ERR")
        }
    }

    private enum Token: Equatable {
        case number(Double)
        case string(String)
        case fieldRef(String)
        case identifier(String)
        case lparen, rparen, comma
        case plus, minus, star, slash, percent
        case eq, neq, gt, gte, lt, lte
        case and, or, bang
        case eof
    }

    private enum FormulaParseError: Error {
        case unexpectedCharacter(Character)
        case malformedNumber(String)
        case missingOperand
        case trailingInput

        var friendlyMessage: String {
            switch self {
            case .unexpectedCharacter(let ch):
                return "Unexpected character '\(ch)' in formula — wrap field names in {Braces} and text in \"Quotes\"."
            case .malformedNumber(let num):
                return "Invalid number '\(num)' in formula."
            case .missingOperand:
                return "Incomplete expression — missing a field, number, or argument after an operator or comma."
            case .trailingInput:
                return "Missing an operator (+, -, *, /, ==, AND, OR) between values."
            }
        }
    }

    private static func tokenize(_ src: String) throws -> [Token] {
        var tokens: [Token] = []
        let chars = Array(src)
        var i = 0

        while i < chars.count {
            let c = chars[i]
            if c.isWhitespace {
                i += 1
                continue
            }
            if c == "{" || c == "[" {
                let closing: Character = (c == "{") ? "}" : "]"
                i += 1
                var name = ""
                while i < chars.count && chars[i] != closing {
                    name.append(chars[i])
                    i += 1
                }
                guard i < chars.count && chars[i] == closing else {
                    throw FormulaParseError.missingOperand
                }
                i += 1
                tokens.append(.fieldRef(name.trimmingCharacters(in: .whitespaces)))
                continue
            }
            if c == "\"" || c == "'" {
                let quote = c
                i += 1
                var str = ""
                while i < chars.count && chars[i] != quote {
                    if chars[i] == "\\" && i + 1 < chars.count {
                        i += 1
                    }
                    str.append(chars[i])
                    i += 1
                }
                guard i < chars.count && chars[i] == quote else {
                    throw FormulaParseError.missingOperand
                }
                i += 1
                tokens.append(.string(str))
                continue
            }
            if c.isNumber || (c == "." && i + 1 < chars.count && chars[i + 1].isNumber) {
                var numStr = ""
                while i < chars.count && (chars[i].isNumber || chars[i] == ".") {
                    numStr.append(chars[i])
                    i += 1
                }
                guard let val = Double(numStr) else {
                    throw FormulaParseError.malformedNumber(numStr)
                }
                tokens.append(.number(val))
                continue
            }
            if c.isLetter || c == "_" {
                var ident = ""
                while i < chars.count && (chars[i].isLetter || chars[i].isNumber || chars[i] == "_") {
                    ident.append(chars[i])
                    i += 1
                }
                // Check if followed by '(' — if `AND(...)`, `OR(...)`, `NOT(...)` is called in function form, emit `.identifier`!
                var peek = i
                while peek < chars.count && chars[peek].isWhitespace { peek += 1 }
                let isCallSyntax = peek < chars.count && chars[peek] == "("
                if !isCallSyntax {
                    switch ident.uppercased() {
                    case "AND": tokens.append(.and); continue
                    case "OR": tokens.append(.or); continue
                    case "NOT": tokens.append(.bang); continue
                    default: break
                    }
                }
                tokens.append(.identifier(ident))
                continue
            }
            // Two-char operators
            if i + 1 < chars.count {
                let pair = String([c, chars[i + 1]])
                switch pair {
                case "==": tokens.append(.eq); i += 2; continue
                case "!=", "<>": tokens.append(.neq); i += 2; continue
                case ">=": tokens.append(.gte); i += 2; continue
                case "<=": tokens.append(.lte); i += 2; continue
                case "&&": tokens.append(.and); i += 2; continue
                case "||": tokens.append(.or); i += 2; continue
                default: break
                }
            }
            switch c {
            case "(": tokens.append(.lparen)
            case ")": tokens.append(.rparen)
            case ",": tokens.append(.comma)
            case "+": tokens.append(.plus)
            case "-": tokens.append(.minus)
            case "*": tokens.append(.star)
            case "/": tokens.append(.slash)
            case "%": tokens.append(.percent)
            case "=": tokens.append(.eq)
            case ">": tokens.append(.gt)
            case "<": tokens.append(.lt)
            case "!": tokens.append(.bang)
            default:
                throw FormulaParseError.unexpectedCharacter(c)
            }
            i += 1
        }

        tokens.append(.eof)
        return tokens
    }

    private indirect enum ASTNode {
        case number(Double)
        case string(String)
        case bool(Bool)
        case field(String)
        case unaryMinus(ASTNode)
        case unaryNot(ASTNode)
        case binary(Token, ASTNode, ASTNode)
        case call(String, [ASTNode])
    }

    private struct Parser {
        let tokens: [Token]
        var pos: Int = 0

        var current: Token {
            pos < tokens.count ? tokens[pos] : .eof
        }

        mutating func advance() {
            if pos < tokens.count { pos += 1 }
        }

        mutating func parseExpression() throws -> ASTNode {
            let expr = try parseOr()
            guard current == .eof else {
                throw FormulaParseError.trailingInput
            }
            return expr
        }

        mutating func parseOr() throws -> ASTNode {
            var left = try parseAnd()
            while current == .or {
                let op = current
                advance()
                let right = try parseAnd()
                left = .binary(op, left, right)
            }
            return left
        }

        mutating func parseAnd() throws -> ASTNode {
            var left = try parseEquality()
            while current == .and {
                let op = current
                advance()
                let right = try parseEquality()
                left = .binary(op, left, right)
            }
            return left
        }

        mutating func parseEquality() throws -> ASTNode {
            var left = try parseComparison()
            while current == .eq || current == .neq {
                let op = current
                advance()
                let right = try parseComparison()
                left = .binary(op, left, right)
            }
            return left
        }

        mutating func parseComparison() throws -> ASTNode {
            var left = try parseAdditive()
            while current == .gt || current == .gte || current == .lt || current == .lte {
                let op = current
                advance()
                let right = try parseAdditive()
                left = .binary(op, left, right)
            }
            return left
        }

        mutating func parseAdditive() throws -> ASTNode {
            var left = try parseMultiplicative()
            while current == .plus || current == .minus {
                let op = current
                advance()
                let right = try parseMultiplicative()
                left = .binary(op, left, right)
            }
            return left
        }

        mutating func parseMultiplicative() throws -> ASTNode {
            var left = try parseUnary()
            while current == .star || current == .slash || current == .percent {
                let op = current
                advance()
                let right = try parseUnary()
                left = .binary(op, left, right)
            }
            return left
        }

        mutating func parseUnary() throws -> ASTNode {
            if current == .minus {
                advance()
                return .unaryMinus(try parseUnary())
            }
            if current == .bang {
                advance()
                return .unaryNot(try parseUnary())
            }
            return try parsePrimary()
        }

        mutating func parsePrimary() throws -> ASTNode {
            switch current {
            case .number(let n):
                advance()
                return .number(n)
            case .string(let s):
                advance()
                return .string(s)
            case .fieldRef(let name):
                advance()
                return .field(name)
            case .identifier(let ident):
                advance()
                let upper = ident.uppercased()
                if upper == "TRUE" { return .bool(true) }
                if upper == "FALSE" { return .bool(false) }
                if current == .lparen {
                    advance()
                    var args: [ASTNode] = []
                    if current != .rparen {
                        while true {
                            args.append(try parseOr())
                            if current == .comma {
                                advance()
                            } else {
                                break
                            }
                        }
                    }
                    guard current == .rparen else {
                        throw FormulaParseError.missingOperand
                    }
                    advance()
                    return .call(upper, args)
                }
                return .field(ident)
            case .lparen:
                advance()
                let inner = try parseOr()
                guard current == .rparen else {
                    throw FormulaParseError.missingOperand
                }
                advance()
                return inner
            default:
                throw FormulaParseError.missingOperand
            }
        }
    }

    private enum RuntimeVal {
        case empty
        case num(Double)
        case str(String)
        case bool(Bool)
        case date(Date)
        case fieldRefResolved(FieldDefinition)
        indirect case list([RuntimeVal])

        var isEffectivelyEmpty: Bool {
            switch self {
            case .empty:
                return true
            case .str(let s):
                return s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            case .list(let items):
                return items.allSatisfy(\.isEffectivelyEmpty)
            default:
                return false
            }
        }

        var flattenedNumericValues: [Double] {
            switch self {
            case .empty:
                return []
            case .list(let items):
                return items.flatMap(\.flattenedNumericValues)
            default:
                return [asDouble]
            }
        }

        var asDouble: Double {
            switch self {
            case .num(let d): return d
            case .bool(let b): return b ? 1 : 0
            case .str(let s):
                let cleaned = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    .replacingOccurrences(of: ",", with: "")
                return Double(cleaned) ?? 0
            case .date(let d): return d.timeIntervalSince1970
            case .list(let items):
                return items.flatMap(\.flattenedNumericValues).reduce(0, +)
            default: return 0
            }
        }

        var asString: String {
            switch self {
            case .empty: return ""
            case .num(let d):
                if d.rounded() == d, abs(d) < 1e12 {
                    return String(Int64(d))
                }
                return String(format: "%.2f", d)
            case .str(let s): return s
            case .bool(let b): return b ? "true" : "false"
            case .date(let d): return d.formatted(date: .abbreviated, time: .omitted)
            case .fieldRefResolved(let f): return f.name
            case .list(let items):
                return items
                    .filter { !$0.isEffectivelyEmpty }
                    .map(\.asString)
                    .filter { !$0.isEmpty }
                    .joined(separator: " • ")
            }
        }

        var asBool: Bool {
            switch self {
            case .empty: return false
            case .bool(let b): return b
            case .num(let d): return d != 0
            case .str(let s): return !s.isEmpty && s.lowercased() != "false"
            case .date: return true
            case .fieldRefResolved: return true
            case .list(let items): return !items.allSatisfy(\.isEffectivelyEmpty)
            }
        }

        func toFieldValue() -> FieldValue {
            switch self {
            case .empty: return .empty
            case .num(let d):
                if d.isNaN || d.isInfinite { return .decimal(0) }
                return .decimal(d)
            case .str(let s): return .text(s)
            case .bool(let b): return .boolean(b)
            case .date(let d): return .date(d)
            case .fieldRefResolved(let f): return .text(f.name)
            case .list(let items):
                let converted = items.map { $0.toFieldValue() }
                return converted.allSatisfy(\.isEmpty) ? .empty : .group(converted)
            }
        }
    }

    private static func runtimeValuesEqual(_ lhs: RuntimeVal, _ rhs: RuntimeVal) -> Bool {
        if case .num(let ln) = lhs, case .num(let rn) = rhs {
            return abs(ln - rn) < 1e-9
        }
        return lhs.asString.caseInsensitiveCompare(rhs.asString) == .orderedSame
    }

    private static func resolveDate(_ val: RuntimeVal) -> Date? {
        switch val {
        case .date(let d):
            return d
        case .str(let raw):
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            let isoFull = ISO8601DateFormatter()
            if let d = isoFull.date(from: trimmed) {
                return d
            }
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.timeZone = Calendar.current.timeZone
            for fmt in ["yyyy-MM-dd", "MM/dd/yyyy", "MMM d, yyyy", "MMMM d, yyyy", "yyyy/MM/dd", "dd/MM/yyyy"] {
                df.dateFormat = fmt
                if let d = df.date(from: trimmed) {
                    return d
                }
            }
            return nil
        default:
            return nil
        }
    }

    private enum BillingCycleNorm {
        case yearly
        case semiannual
        case quarterly
        case monthly
        case biweekly
        case weekly
        case daily
        case oneTime

        init(_ raw: String) {
            let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            switch cleaned {
            case "yearly", "annual", "annually", "year", "yr", "12 months", "12mo":
                self = .yearly
            case "semiannual", "semi-annual", "biannual", "6 months", "6mo":
                self = .semiannual
            case "quarterly", "quarter", "qtr", "3 months", "3mo":
                self = .quarterly
            case "biweekly", "bi-weekly", "fortnightly", "fortnight", "2 weeks":
                self = .biweekly
            case "weekly", "week", "wk":
                self = .weekly
            case "daily", "day":
                self = .daily
            case "one-time", "onetime", "once", "lifetime":
                self = .oneTime
            default:
                self = .monthly
            }
        }

        func toMonthly(amount: Double) -> Double {
            switch self {
            case .yearly: return amount / 12.0
            case .semiannual: return amount / 6.0
            case .quarterly: return amount / 3.0
            case .monthly: return amount
            case .biweekly: return (amount * 26.0) / 12.0
            case .weekly: return (amount * 52.0) / 12.0
            case .daily: return (amount * 365.0) / 12.0
            case .oneTime: return 0.0
            }
        }

        func toAnnual(amount: Double) -> Double {
            switch self {
            case .yearly: return amount
            case .semiannual: return amount * 2.0
            case .quarterly: return amount * 4.0
            case .monthly: return amount * 12.0
            case .biweekly: return amount * 26.0
            case .weekly: return amount * 52.0
            case .daily: return amount * 365.0
            case .oneTime: return 0.0
            }
        }

        func nextRenewal(from startDate: Date, referenceDate: Date = Date()) -> Date {
            let cal = Calendar.current
            let today = cal.startOfDay(for: referenceDate)
            let anchor = cal.startOfDay(for: startDate)
            if anchor >= today {
                return anchor
            }
            switch self {
            case .oneTime:
                return anchor
            case .daily:
                return today
            case .weekly, .biweekly:
                let stepDays = (self == .weekly) ? 7 : 14
                let diffDays = max(0, cal.dateComponents([.day], from: anchor, to: today).day ?? 0)
                var periods = max(1, diffDays / stepDays)
                while let candidate = cal.date(byAdding: .day, value: periods * stepDays, to: anchor) {
                    if candidate >= today { return candidate }
                    periods += 1
                    if periods > 10_000 { break }
                }
                return today
            case .monthly, .quarterly, .semiannual:
                let stepMonths: Int = {
                    switch self {
                    case .quarterly: return 3
                    case .semiannual: return 6
                    default: return 1
                    }
                }()
                let diffMonths = max(0, cal.dateComponents([.month], from: anchor, to: today).month ?? 0)
                var periods = max(1, diffMonths / stepMonths)
                while let candidate = cal.date(byAdding: .month, value: periods * stepMonths, to: anchor) {
                    if candidate >= today { return candidate }
                    periods += 1
                    if periods > 2_000 { break }
                }
                return today
            case .yearly:
                let diffYears = max(0, cal.dateComponents([.year], from: anchor, to: today).year ?? 0)
                var periods = max(1, diffYears)
                while let candidate = cal.date(byAdding: .year, value: periods, to: anchor) {
                    if candidate >= today { return candidate }
                    periods += 1
                    if periods > 500 { break }
                }
                return today
            }
        }
    }

    private static func lookupField(named name: String, on document: DocumentRecord, in context: FormulaEvaluationContext) -> FieldDefinition? {
        let fields = context.fieldsByCollection[document.collectionID] ?? []
        return fields.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    private static func fieldValueToRuntime(_ fv: FieldValue) -> RuntimeVal {
        switch fv {
        case .empty: return .empty
        case .integer(let i): return .num(Double(i))
        case .decimal(let d): return .num(d)
        case .timeInterval(let sec): return .num(sec)
        case .boolean(let b): return .bool(b)
        case .date(let d): return .date(d)
        case .text(let s), .select(let s), .color(let s): return .str(s)
        case .multiSelect(let arr): return .str(arr.joined(separator: ", "))
        case .media(let m): return .str(m.originalFilename)
        case .secret: return .empty // Never expose encrypted secret payloads to formulas!
        case .documentRef(let id): return .str(id.uuidString)
        case .documentRefs(let ids): return .num(Double(ids.count))
        case .group(let items): return .list(items.map(fieldValueToRuntime))
        }
    }

    private static func evalAST(
        _ node: ASTNode,
        on document: DocumentRecord,
        in context: FormulaEvaluationContext,
        depth: Int
    ) -> RuntimeVal {
        switch node {
        case .number(let n):
            return .num(n)
        case .string(let s):
            return .str(s)
        case .bool(let b):
            return .bool(b)
        case .field(let name):
            if let field = lookupField(named: name, on: document, in: context) {
                if field.kind == .documentReference || field.kind == .documents || field.kind == .inverseRelationship {
                    let targets = resolveLinkedDocuments(for: field, on: document, in: context)
                    if targets.isEmpty { return .empty }
                    let titles = targets.map { target in
                        let tf = context.fieldsByCollection[target.collectionID] ?? []
                        return target.primaryTitle(fields: tf)
                    }
                    return .str(titles.joined(separator: ", "))
                }
                let fv = evaluateField(field, for: document, in: context, depth: depth)
                return fieldValueToRuntime(fv)
            }
            // Dot-notation cross-reference shorthand: `{Author.Nationality}` or `{Books.Title}`
            if let dotIndex = name.firstIndex(of: ".") {
                let linkName = String(name[..<dotIndex]).trimmingCharacters(in: .whitespaces)
                let targetFieldName = String(name[name.index(after: dotIndex)...]).trimmingCharacters(in: .whitespaces)
                if let linkField = lookupField(named: linkName, on: document, in: context) {
                    let targets = resolveLinkedDocuments(for: linkField, on: document, in: context)
                    guard let firstTarget = targets.first,
                          let targetField = lookupField(named: targetFieldName, on: firstTarget, in: context) else {
                        return .empty
                    }
                    if targets.count == 1 {
                        let resolved = evaluateField(targetField, for: firstTarget, in: context, depth: depth + 1)
                        return fieldValueToRuntime(resolved)
                    } else {
                        let rendered = targets.compactMap { tDoc -> String? in
                            let val = evaluateField(targetField, for: tDoc, in: context, depth: depth + 1)
                            let s = val.formatted(for: targetField)
                            return s.isEmpty ? nil : s
                        }
                        return rendered.isEmpty ? .empty : .str(rendered.joined(separator: ", "))
                    }
                }
            }
            return .empty

        case .unaryMinus(let inner):
            return .num(-evalAST(inner, on: document, in: context, depth: depth).asDouble)

        case .unaryNot(let inner):
            return .bool(!evalAST(inner, on: document, in: context, depth: depth).asBool)

        case .binary(let op, let lhsNode, let rhsNode):
            if op == .and {
                let l = evalAST(lhsNode, on: document, in: context, depth: depth)
                return l.asBool ? .bool(evalAST(rhsNode, on: document, in: context, depth: depth).asBool) : .bool(false)
            }
            if op == .or {
                let l = evalAST(lhsNode, on: document, in: context, depth: depth)
                return l.asBool ? .bool(true) : .bool(evalAST(rhsNode, on: document, in: context, depth: depth).asBool)
            }
            let l = evalAST(lhsNode, on: document, in: context, depth: depth)
            let r = evalAST(rhsNode, on: document, in: context, depth: depth)
            switch op {
            case .plus:
                if case .str = l { return .str(l.asString + r.asString) }
                if case .str = r { return .str(l.asString + r.asString) }
                return .num(l.asDouble + r.asDouble)
            case .minus:
                return .num(l.asDouble - r.asDouble)
            case .star:
                return .num(l.asDouble * r.asDouble)
            case .slash:
                let denom = r.asDouble
                return denom == 0 ? .num(0) : .num(l.asDouble / denom)
            case .percent:
                let denom = r.asDouble
                return denom == 0 ? .num(0) : .num(l.asDouble.truncatingRemainder(dividingBy: denom))
            case .eq:
                return .bool(runtimeValuesEqual(l, r))
            case .neq:
                return .bool(!runtimeValuesEqual(l, r))
            case .gt:
                return .bool(l.asDouble > r.asDouble)
            case .gte:
                return .bool(l.asDouble >= r.asDouble)
            case .lt:
                return .bool(l.asDouble < r.asDouble)
            case .lte:
                return .bool(l.asDouble <= r.asDouble)
            default:
                return .empty
            }

        case .call(let fn, let args):
            return evalFunctionCall(fn, args: args, on: document, in: context, depth: depth)
        }
    }

    private static func extractFieldName(from node: ASTNode) -> String? {
        switch node {
        case .field(let name), .string(let name):
            return name
        default:
            return nil
        }
    }

    private static func evalFunctionCall(
        _ fn: String,
        args: [ASTNode],
        on document: DocumentRecord,
        in context: FormulaEvaluationContext,
        depth: Int
    ) -> RuntimeVal {
        switch fn {
        // MARK: Logic & Conditions
        case "IF":
            guard args.count >= 2 else { return .empty }
            let cond = evalAST(args[0], on: document, in: context, depth: depth).asBool
            if cond {
                return evalAST(args[1], on: document, in: context, depth: depth)
            }
            return args.count >= 3 ? evalAST(args[2], on: document, in: context, depth: depth) : .empty

        case "SWITCH":
            guard !args.isEmpty else { return .empty }
            let exprVal = evalAST(args[0], on: document, in: context, depth: depth)
            let rest = Array(args.dropFirst())
            var idx = 0
            while idx + 1 < rest.count {
                let matchVal = evalAST(rest[idx], on: document, in: context, depth: depth)
                if runtimeValuesEqual(exprVal, matchVal) {
                    return evalAST(rest[idx + 1], on: document, in: context, depth: depth)
                }
                idx += 2
            }
            if rest.count % 2 == 1, let fallbackNode = rest.last {
                return evalAST(fallbackNode, on: document, in: context, depth: depth)
            }
            return .empty

        case "COALESCE":
            for arg in args {
                let v = evalAST(arg, on: document, in: context, depth: depth)
                if case .empty = v { continue }
                if v.asString.isEmpty { continue }
                return v
            }
            return .empty

        case "AND":
            return .bool(args.allSatisfy { evalAST($0, on: document, in: context, depth: depth).asBool })

        case "OR":
            return .bool(args.contains { evalAST($0, on: document, in: context, depth: depth).asBool })

        case "NOT":
            guard let first = args.first else { return .bool(true) }
            return .bool(!evalAST(first, on: document, in: context, depth: depth).asBool)

        case "EMPTY", "IS_EMPTY":
            guard let first = args.first else { return .bool(true) }
            if let fName = extractFieldName(from: first),
               let field = lookupField(named: fName, on: document, in: context) {
                if field.kind == .documentReference || field.kind == .documents || field.kind == .inverseRelationship {
                    return .bool(resolveLinkedDocuments(for: field, on: document, in: context).isEmpty)
                }
                return .bool(evaluateField(field, for: document, in: context, depth: depth).isEmpty)
            }
            let v = evalAST(first, on: document, in: context, depth: depth)
            if case .empty = v { return .bool(true) }
            return .bool(v.asString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        case "NOT_EMPTY":
            guard let first = args.first else { return .bool(false) }
            if case .bool(let empty) = evalFunctionCall("EMPTY", args: [first], on: document, in: context, depth: depth) {
                return .bool(!empty)
            }
            return .bool(false)

        case "CONTAINS", "INCLUDES":
            guard args.count >= 2 else { return .bool(false) }
            let needle = evalAST(args[1], on: document, in: context, depth: depth).asString
            guard !needle.isEmpty else { return .bool(false) }
            if let fName = extractFieldName(from: args[0]),
               let field = lookupField(named: fName, on: document, in: context) {
                if field.kind == .multiSelect {
                    if case .multiSelect(let items) = document.values[field.id] {
                        return .bool(items.contains { $0.caseInsensitiveCompare(needle) == .orderedSame })
                    }
                    return .bool(false)
                }
                if field.kind == .group {
                    if field.configuration.groupItemKind == .documentReference {
                        let linked = resolveLinkedDocuments(for: field, on: document, in: context)
                        return .bool(linked.contains { targetDoc in
                            let tf = context.fieldsByCollection[targetDoc.collectionID] ?? []
                            return targetDoc.primaryTitle(fields: tf).localizedCaseInsensitiveContains(needle)
                        })
                    }
                    if case .group(let items) = document.values[field.id] {
                        let itemField = field.syntheticGroupItemField()
                        return .bool(items.contains { item in
                            guard !item.isEmpty else { return false }
                            if case .multiSelect(let nested) = item {
                                return nested.contains { $0.caseInsensitiveCompare(needle) == .orderedSame }
                            }
                            return item.stringValue.caseInsensitiveCompare(needle) == .orderedSame
                                || item.formatted(for: itemField).localizedCaseInsensitiveContains(needle)
                                || item.stringValue.localizedCaseInsensitiveContains(needle)
                        })
                    }
                    return .bool(false)
                }
            }
            let haystackVal = evalAST(args[0], on: document, in: context, depth: depth)
            if case .list(let items) = haystackVal {
                return .bool(items.contains { !$0.isEffectivelyEmpty && $0.asString.localizedCaseInsensitiveContains(needle) })
            }
            return .bool(haystackVal.asString.localizedCaseInsensitiveContains(needle))

        case "COUNT_ITEMS":
            guard let first = args.first else { return .num(0) }
            if let fName = extractFieldName(from: first),
               let field = lookupField(named: fName, on: document, in: context) {
                switch field.kind {
                case .multiSelect:
                    if case .multiSelect(let items) = document.values[field.id] {
                        return .num(Double(items.count))
                    }
                    return .num(0)
                case .group:
                    if case .group(let items) = document.values[field.id] {
                        return .num(Double(items.filter { !$0.isEmpty }.count))
                    }
                    return .num(0)
                case .documentReference, .documents, .inverseRelationship:
                    return .num(Double(resolveLinkedDocuments(for: field, on: document, in: context).count))
                default:
                    let fv = evaluateField(field, for: document, in: context, depth: depth)
                    return .num(fv.isEmpty ? 0 : 1)
                }
            }
            let evaluated = evalAST(first, on: document, in: context, depth: depth)
            if case .list(let items) = evaluated {
                return .num(Double(items.filter { !$0.isEffectivelyEmpty }.count))
            }
            let s = evaluated.asString
            return .num(s.isEmpty ? 0 : Double(s.split(separator: ",").count))

        case "ITEM_AT":
            guard args.count >= 2 else { return .empty }
            let rawIndex = Int(evalAST(args[1], on: document, in: context, depth: depth).asDouble.rounded())
            guard rawIndex != 0 else { return .empty }

            if let fName = extractFieldName(from: args[0]),
               let field = lookupField(named: fName, on: document, in: context) {
                switch field.kind {
                case .group:
                    if field.configuration.groupItemKind == .documentReference {
                        let linked = resolveLinkedDocuments(for: field, on: document, in: context)
                        let idx = rawIndex > 0 ? (rawIndex - 1) : (linked.count + rawIndex)
                        guard idx >= 0 && idx < linked.count else { return .empty }
                        let target = linked[idx]
                        let tf = context.fieldsByCollection[target.collectionID] ?? []
                        return .str(target.primaryTitle(fields: tf))
                    }
                    if case .group(let items) = document.values[field.id] {
                        let idx = rawIndex > 0 ? (rawIndex - 1) : (items.count + rawIndex)
                        guard idx >= 0 && idx < items.count else { return .empty }
                        return fieldValueToRuntime(items[idx])
                    }
                    return .empty
                case .multiSelect:
                    if case .multiSelect(let tags) = document.values[field.id] {
                        let idx = rawIndex > 0 ? (rawIndex - 1) : (tags.count + rawIndex)
                        guard idx >= 0 && idx < tags.count else { return .empty }
                        return .str(tags[idx])
                    }
                    return .empty
                case .documentReference, .documents, .inverseRelationship:
                    let linked = resolveLinkedDocuments(for: field, on: document, in: context)
                    let idx = rawIndex > 0 ? (rawIndex - 1) : (linked.count + rawIndex)
                    guard idx >= 0 && idx < linked.count else { return .empty }
                    let target = linked[idx]
                    let tf = context.fieldsByCollection[target.collectionID] ?? []
                    return .str(target.primaryTitle(fields: tf))
                default:
                    break
                }
            }

            let val = evalAST(args[0], on: document, in: context, depth: depth)
            if case .list(let items) = val {
                let idx = rawIndex > 0 ? (rawIndex - 1) : (items.count + rawIndex)
                guard idx >= 0 && idx < items.count else { return .empty }
                return items[idx]
            }
            return rawIndex == 1 || rawIndex == -1 ? val : .empty

        case "JOIN_ITEMS":
            guard let first = args.first else { return .str("") }
            let sep = args.count >= 2 ? evalAST(args[1], on: document, in: context, depth: depth).asString : ", "
            if let fName = extractFieldName(from: first),
               let field = lookupField(named: fName, on: document, in: context) {
                switch field.kind {
                case .group:
                    if field.configuration.groupItemKind == .documentReference {
                        let linked = resolveLinkedDocuments(for: field, on: document, in: context)
                        let titles = linked.map { target in
                            let tf = context.fieldsByCollection[target.collectionID] ?? []
                            return target.primaryTitle(fields: tf)
                        }.filter { !$0.isEmpty }
                        return .str(titles.joined(separator: sep))
                    }
                    if case .group(let items) = document.values[field.id] {
                        let itemField = field.syntheticGroupItemField()
                        let rendered = items
                            .filter { !$0.isEmpty }
                            .compactMap { item -> String? in
                                if case .secret = item { return nil }
                                let s = item.formatted(for: itemField).trimmingCharacters(in: .whitespacesAndNewlines)
                                return s.isEmpty ? nil : s
                            }
                        return .str(rendered.joined(separator: sep))
                    }
                    return .str("")
                case .multiSelect:
                    if case .multiSelect(let tags) = document.values[field.id] {
                        return .str(tags.filter { !$0.isEmpty }.joined(separator: sep))
                    }
                    return .str("")
                case .documentReference, .documents, .inverseRelationship:
                    let linked = resolveLinkedDocuments(for: field, on: document, in: context)
                    let titles = linked.map { target in
                        let tf = context.fieldsByCollection[target.collectionID] ?? []
                        return target.primaryTitle(fields: tf)
                    }.filter { !$0.isEmpty }
                    return .str(titles.joined(separator: sep))
                default:
                    break
                }
            }
            let evaluated = evalAST(first, on: document, in: context, depth: depth)
            if case .list(let items) = evaluated {
                let parts = items.filter { !$0.isEffectivelyEmpty }.map(\.asString).filter { !$0.isEmpty }
                return .str(parts.joined(separator: sep))
            }
            return .str(evaluated.asString)

        // MARK: Finance & Subscriptions + Math
        case "MONTHLY_COST":
            guard let first = args.first else { return .num(0) }
            let amount = evalAST(first, on: document, in: context, depth: depth).asDouble
            let cycleRaw = args.count >= 2 ? evalAST(args[1], on: document, in: context, depth: depth).asString : "Monthly"
            return .num(BillingCycleNorm(cycleRaw).toMonthly(amount: amount))

        case "ANNUAL_COST":
            guard let first = args.first else { return .num(0) }
            let amount = evalAST(first, on: document, in: context, depth: depth).asDouble
            let cycleRaw = args.count >= 2 ? evalAST(args[1], on: document, in: context, depth: depth).asString : "Monthly"
            return .num(BillingCycleNorm(cycleRaw).toAnnual(amount: amount))

        case "PMT":
            guard args.count >= 3 else { return .num(0) }
            let annualRatePct = evalAST(args[0], on: document, in: context, depth: depth).asDouble
            let months = evalAST(args[1], on: document, in: context, depth: depth).asDouble
            let principal = evalAST(args[2], on: document, in: context, depth: depth).asDouble
            guard months > 0 else { return .num(0) }
            let r = (annualRatePct / 100.0) / 12.0
            if abs(r) < 1e-12 {
                return .num(principal / months)
            }
            let factor = pow(1.0 + r, months)
            guard factor != 1.0 else { return .num(principal / months) }
            return .num(principal * (r * factor) / (factor - 1.0))

        case "COMPOUND":
            guard args.count >= 3 else { return .num(0) }
            let principal = evalAST(args[0], on: document, in: context, depth: depth).asDouble
            let annualRatePct = evalAST(args[1], on: document, in: context, depth: depth).asDouble
            let years = evalAST(args[2], on: document, in: context, depth: depth).asDouble
            let periodsPerYear = args.count >= 4
                ? max(1.0, evalAST(args[3], on: document, in: context, depth: depth).asDouble)
                : 1.0
            let rate = annualRatePct / 100.0
            return .num(principal * pow(1.0 + (rate / periodsPerYear), periodsPerYear * years))

        case "SUM":
            let total = args
                .flatMap { evalAST($0, on: document, in: context, depth: depth).flattenedNumericValues }
                .reduce(0, +)
            return .num(total)

        case "AVG", "AVERAGE":
            let nums = args.flatMap { evalAST($0, on: document, in: context, depth: depth).flattenedNumericValues }
            guard !nums.isEmpty else { return .num(0) }
            return .num(nums.reduce(0, +) / Double(nums.count))

        case "MEDIAN":
            let nums = args
                .flatMap { evalAST($0, on: document, in: context, depth: depth).flattenedNumericValues }
                .sorted()
            guard !nums.isEmpty else { return .num(0) }
            let mid = nums.count / 2
            if nums.count % 2 == 1 {
                return .num(nums[mid])
            }
            return .num((nums[mid - 1] + nums[mid]) / 2.0)

        case "CLAMP":
            guard args.count >= 3 else { return .num(0) }
            let val = evalAST(args[0], on: document, in: context, depth: depth).asDouble
            let boundA = evalAST(args[1], on: document, in: context, depth: depth).asDouble
            let boundB = evalAST(args[2], on: document, in: context, depth: depth).asDouble
            let lo = min(boundA, boundB)
            let hi = max(boundA, boundB)
            return .num(min(max(val, lo), hi))

        case "ROUND":
            guard let first = args.first else { return .num(0) }
            let val = evalAST(first, on: document, in: context, depth: depth).asDouble
            let places = args.count >= 2 ? Int(evalAST(args[1], on: document, in: context, depth: depth).asDouble) : 0
            let factor = pow(10.0, Double(max(0, min(8, places))))
            return .num((val * factor).rounded() / factor)

        case "CEIL", "CEILING":
            guard let first = args.first else { return .num(0) }
            return .num(ceil(evalAST(first, on: document, in: context, depth: depth).asDouble))

        case "FLOOR":
            guard let first = args.first else { return .num(0) }
            return .num(floor(evalAST(first, on: document, in: context, depth: depth).asDouble))

        case "SQRT":
            guard let first = args.first else { return .num(0) }
            let v = evalAST(first, on: document, in: context, depth: depth).asDouble
            return .num(v >= 0 ? sqrt(v) : 0)

        case "POW", "POWER":
            guard args.count >= 2 else { return .num(0) }
            let base = evalAST(args[0], on: document, in: context, depth: depth).asDouble
            let exp = evalAST(args[1], on: document, in: context, depth: depth).asDouble
            return .num(pow(base, exp))

        case "ABS":
            guard let first = args.first else { return .num(0) }
            return .num(abs(evalAST(first, on: document, in: context, depth: depth).asDouble))

        case "MIN":
            let vals = args.flatMap { evalAST($0, on: document, in: context, depth: depth).flattenedNumericValues }
            return .num(vals.min() ?? 0)

        case "MAX":
            let vals = args.flatMap { evalAST($0, on: document, in: context, depth: depth).flattenedNumericValues }
            return .num(vals.max() ?? 0)

        case "CURRENCY":
            guard let first = args.first else { return .str("") }
            let amount = evalAST(first, on: document, in: context, depth: depth).asDouble
            let rawCode = args.count >= 2
                ? evalAST(args[1], on: document, in: context, depth: depth).asString.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                : "USD"
            let code = rawCode.isEmpty ? "USD" : rawCode
            return .str(amount.formatted(.currency(code: code)))

        case "PERCENT":
            guard let first = args.first else { return .str("0%") }
            let raw = evalAST(first, on: document, in: context, depth: depth).asDouble
            let decimals = args.count >= 2
                ? max(0, min(6, Int(evalAST(args[1], on: document, in: context, depth: depth).asDouble)))
                : 1
            let pctValue = abs(raw) <= 1.0 ? (raw * 100.0) : raw
            return .str(String(format: "%.\(decimals)f%%", pctValue))

        // MARK: Text & Cleaning
        case "CONCAT", "JOIN":
            let parts = args.map { evalAST($0, on: document, in: context, depth: depth).asString }
            return .str(parts.joined())

        case "PROPER":
            guard let first = args.first else { return .str("") }
            let raw = evalAST(first, on: document, in: context, depth: depth).asString
            return .str(raw.localizedCapitalized)

        case "UPPER":
            guard let first = args.first else { return .str("") }
            return .str(evalAST(first, on: document, in: context, depth: depth).asString.uppercased())

        case "LOWER":
            guard let first = args.first else { return .str("") }
            return .str(evalAST(first, on: document, in: context, depth: depth).asString.lowercased())

        case "TRIM":
            guard let first = args.first else { return .str("") }
            return .str(evalAST(first, on: document, in: context, depth: depth).asString.trimmingCharacters(in: .whitespacesAndNewlines))

        case "LEFT":
            guard let first = args.first else { return .str("") }
            let src = evalAST(first, on: document, in: context, depth: depth).asString
            let count = args.count >= 2 ? max(0, Int(evalAST(args[1], on: document, in: context, depth: depth).asDouble)) : 1
            return .str(String(src.prefix(count)))

        case "RIGHT":
            guard let first = args.first else { return .str("") }
            let src = evalAST(first, on: document, in: context, depth: depth).asString
            let count = args.count >= 2 ? max(0, Int(evalAST(args[1], on: document, in: context, depth: depth).asDouble)) : 1
            return .str(String(src.suffix(count)))

        case "SLICE":
            guard args.count >= 2 else { return .str("") }
            let chars = Array(evalAST(args[0], on: document, in: context, depth: depth).asString)
            guard !chars.isEmpty else { return .str("") }
            let rawStart = Int(evalAST(args[1], on: document, in: context, depth: depth).asDouble)
            let start = rawStart < 0 ? max(0, chars.count + rawStart) : min(chars.count, rawStart)
            let length = args.count >= 3
                ? max(0, Int(evalAST(args[2], on: document, in: context, depth: depth).asDouble))
                : (chars.count - start)
            let end = min(chars.count, start + length)
            guard start < end else { return .str("") }
            return .str(String(chars[start..<end]))

        case "REPLACE":
            guard args.count >= 3 else { return .str("") }
            let src = evalAST(args[0], on: document, in: context, depth: depth).asString
            let find = evalAST(args[1], on: document, in: context, depth: depth).asString
            let repl = evalAST(args[2], on: document, in: context, depth: depth).asString
            guard !find.isEmpty else { return .str(src) }
            return .str(src.replacingOccurrences(of: find, with: repl))

        case "LEN":
            guard let first = args.first else { return .num(0) }
            return .num(Double(evalAST(first, on: document, in: context, depth: depth).asString.count))

        case "REGEX_EXTRACT":
            guard args.count >= 2 else { return .str("") }
            let src = evalAST(args[0], on: document, in: context, depth: depth).asString
            let pattern = evalAST(args[1], on: document, in: context, depth: depth).asString
            guard !src.isEmpty, !pattern.isEmpty,
                  let regex = try? NSRegularExpression(pattern: pattern) else {
                return .str("")
            }
            let nsRange = NSRange(src.startIndex..<src.endIndex, in: src)
            guard let match = regex.firstMatch(in: src, range: nsRange) else {
                return .str("")
            }
            if match.numberOfRanges > 1 {
                let captureRange = match.range(at: 1)
                if captureRange.location != NSNotFound, let swiftRange = Range(captureRange, in: src) {
                    return .str(String(src[swiftRange]))
                }
            }
            if let fullRange = Range(match.range(at: 0), in: src) {
                return .str(String(src[fullRange]))
            }
            return .str("")

        case "REGEX_MATCH":
            guard args.count >= 2 else { return .bool(false) }
            let src = evalAST(args[0], on: document, in: context, depth: depth).asString
            let pattern = evalAST(args[1], on: document, in: context, depth: depth).asString
            guard !pattern.isEmpty,
                  let regex = try? NSRegularExpression(pattern: pattern) else {
                return .bool(false)
            }
            let nsRange = NSRange(src.startIndex..<src.endIndex, in: src)
            return .bool(regex.firstMatch(in: src, range: nsRange) != nil)

        // MARK: Dates & Renewals
        case "NEXT_RENEWAL":
            guard let first = args.first else { return .empty }
            let startVal = evalAST(first, on: document, in: context, depth: depth)
            guard let startDate = resolveDate(startVal) else { return .empty }
            let cycleStr = args.count >= 2 ? evalAST(args[1], on: document, in: context, depth: depth).asString : "Monthly"
            let refDate: Date = {
                if args.count >= 3, let customRef = resolveDate(evalAST(args[2], on: document, in: context, depth: depth)) {
                    return customRef
                }
                return Date()
            }()
            return .date(BillingCycleNorm(cycleStr).nextRenewal(from: startDate, referenceDate: refDate))

        case "TODAY":
            return .date(Calendar.current.startOfDay(for: Date()))

        case "YEAR":
            guard let first = args.first else { return .empty }
            let v = evalAST(first, on: document, in: context, depth: depth)
            if let d = resolveDate(v) {
                return .num(Double(Calendar.current.component(.year, from: d)))
            }
            if case .empty = v { return .empty }
            return .num(v.asDouble)

        case "MONTH":
            guard let first = args.first else { return .empty }
            let v = evalAST(first, on: document, in: context, depth: depth)
            if let d = resolveDate(v) {
                return .num(Double(Calendar.current.component(.month, from: d)))
            }
            return .empty

        case "DAY":
            guard let first = args.first else { return .empty }
            let v = evalAST(first, on: document, in: context, depth: depth)
            if let d = resolveDate(v) {
                return .num(Double(Calendar.current.component(.day, from: d)))
            }
            return .empty

        case "DAYS_SINCE":
            guard let first = args.first else { return .num(0) }
            let v = evalAST(first, on: document, in: context, depth: depth)
            if let d = resolveDate(v) {
                let days = Date().timeIntervalSince(d) / 86_400.0
                return .num(days.rounded(.down))
            }
            return .num(0)

        case "DAYS_UNTIL":
            guard let first = args.first else { return .num(0) }
            let v = evalAST(first, on: document, in: context, depth: depth)
            if let d = resolveDate(v) {
                let days = d.timeIntervalSince(Date()) / 86_400.0
                return .num(days.rounded(.up))
            }
            return .num(0)

        case "DATE_DIFF":
            guard args.count >= 2 else { return .num(0) }
            let v1 = evalAST(args[0], on: document, in: context, depth: depth)
            let v2 = evalAST(args[1], on: document, in: context, depth: depth)
            if let d1 = resolveDate(v1), let d2 = resolveDate(v2) {
                return .num(((d2.timeIntervalSince(d1)) / 86_400.0).rounded())
            }
            return .num(0)

        case "MONTHS_BETWEEN":
            guard args.count >= 2 else { return .num(0) }
            let v1 = evalAST(args[0], on: document, in: context, depth: depth)
            let v2 = evalAST(args[1], on: document, in: context, depth: depth)
            if let d1 = resolveDate(v1), let d2 = resolveDate(v2) {
                let cal = Calendar.current
                let months = cal.dateComponents([.month], from: cal.startOfDay(for: d1), to: cal.startOfDay(for: d2)).month ?? 0
                return .num(Double(months))
            }
            return .num(0)

        case "YEARS_SINCE":
            guard let first = args.first else { return .num(0) }
            let v = evalAST(first, on: document, in: context, depth: depth)
            if let d = resolveDate(v) {
                let cal = Calendar.current
                let years = cal.dateComponents([.year], from: cal.startOfDay(for: d), to: cal.startOfDay(for: Date())).year ?? 0
                return .num(Double(years))
            }
            return .num(0)

        case "ADD_DAYS":
            guard args.count >= 2 else { return .empty }
            let v = evalAST(args[0], on: document, in: context, depth: depth)
            guard let d = resolveDate(v) else { return .empty }
            let days = Int(evalAST(args[1], on: document, in: context, depth: depth).asDouble.rounded())
            guard let shifted = Calendar.current.date(byAdding: .day, value: days, to: d) else { return .date(d) }
            return .date(shifted)

        case "ADD_MONTHS":
            guard args.count >= 2 else { return .empty }
            let v = evalAST(args[0], on: document, in: context, depth: depth)
            guard let d = resolveDate(v) else { return .empty }
            let months = Int(evalAST(args[1], on: document, in: context, depth: depth).asDouble.rounded())
            guard let shifted = Calendar.current.date(byAdding: .month, value: months, to: d) else { return .date(d) }
            return .date(shifted)

        case "FORMAT_DATE":
            guard let first = args.first else { return .str("") }
            let v = evalAST(first, on: document, in: context, depth: depth)
            guard let d = resolveDate(v) else { return .str("") }
            let style = args.count >= 2
                ? evalAST(args[1], on: document, in: context, depth: depth).asString.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                : "medium"
            switch style {
            case "iso", "yyyy-mm-dd":
                let df = DateFormatter()
                df.locale = Locale(identifier: "en_US_POSIX")
                df.timeZone = Calendar.current.timeZone
                df.dateFormat = "yyyy-MM-dd"
                return .str(df.string(from: d))
            case "short":
                return .str(d.formatted(date: .numeric, time: .omitted))
            case "long", "full":
                return .str(d.formatted(date: .long, time: .omitted))
            default:
                return .str(d.formatted(date: .abbreviated, time: .omitted))
            }

        // MARK: Linked Collection Rollups & References
        case "REF":
            guard args.count >= 2,
                  let linkFieldName = extractFieldName(from: args[0]),
                  let linkField = lookupField(named: linkFieldName, on: document, in: context) else {
                return .empty
            }
            let targetFieldName = evalAST(args[1], on: document, in: context, depth: depth).asString
            let targets = resolveLinkedDocuments(for: linkField, on: document, in: context)
            guard let targetDoc = targets.first,
                  let targetField = lookupField(named: targetFieldName, on: targetDoc, in: context) else {
                return .empty
            }
            let resolved = evaluateField(targetField, for: targetDoc, in: context, depth: depth + 1)
            return fieldValueToRuntime(resolved)

        case "LINK_COUNT":
            guard let first = args.first,
                  let linkFieldName = extractFieldName(from: first),
                  let linkField = lookupField(named: linkFieldName, on: document, in: context) else {
                return .num(0)
            }
            return .num(Double(resolveLinkedDocuments(for: linkField, on: document, in: context).count))

        case "LINK_SUM", "LINK_AVG", "LINK_MIN", "LINK_MAX":
            guard args.count >= 2,
                  let linkFieldName = extractFieldName(from: args[0]),
                  let linkField = lookupField(named: linkFieldName, on: document, in: context) else {
                return .num(0)
            }
            let targetFieldName = evalAST(args[1], on: document, in: context, depth: depth).asString
            let linkedDocs = resolveLinkedDocuments(for: linkField, on: document, in: context)
            let targetColID = resolvedTargetCollectionID(for: linkField) ?? linkedDocs.first?.collectionID
            let targetFields = targetColID.flatMap { context.fieldsByCollection[$0] } ?? []
            guard let targetField = targetFields.first(where: { $0.name.caseInsensitiveCompare(targetFieldName) == .orderedSame }) else {
                return .num(0)
            }
            let summaryFn: SummaryFunction = {
                switch fn {
                case "LINK_AVG": return .average
                case "LINK_MIN": return .minimum
                case "LINK_MAX": return .maximum
                default: return .sum
                }
            }()
            let agg = computeAggregate(
                function: summaryFn,
                field: targetField,
                documents: linkedDocs,
                context: context,
                depth: depth + 1
            )
            return fieldValueToRuntime(agg)

        case "LINK_JOIN":
            guard let first = args.first,
                  let linkFieldName = extractFieldName(from: first),
                  let linkField = lookupField(named: linkFieldName, on: document, in: context) else {
                return .str("")
            }
            let linkedDocs = resolveLinkedDocuments(for: linkField, on: document, in: context)
            guard !linkedDocs.isEmpty else { return .str("") }
            let targetFieldName = args.count >= 2
                ? evalAST(args[1], on: document, in: context, depth: depth).asString.trimmingCharacters(in: .whitespacesAndNewlines)
                : ""
            let separator = args.count >= 3
                ? evalAST(args[2], on: document, in: context, depth: depth).asString
                : ", "

            let targetColID = resolvedTargetCollectionID(for: linkField) ?? linkedDocs.first?.collectionID
            let targetFields = targetColID.flatMap { context.fieldsByCollection[$0] } ?? []
            let matchedTargetField = targetFields.first {
                $0.name.caseInsensitiveCompare(targetFieldName) == .orderedSame
            }

            let joinedItems: [String] = linkedDocs.compactMap { lDoc in
                if let matchedTargetField {
                    let evaluated = evaluateField(matchedTargetField, for: lDoc, in: context, depth: depth + 1)
                    let text = evaluated.formatted(for: matchedTargetField).trimmingCharacters(in: .whitespacesAndNewlines)
                    return text.isEmpty ? nil : text
                }
                let fallbackFields = context.fieldsByCollection[lDoc.collectionID] ?? []
                let title = lDoc.primaryTitle(fields: fallbackFields).trimmingCharacters(in: .whitespacesAndNewlines)
                return title.isEmpty ? nil : title
            }
            return .str(joinedItems.joined(separator: separator))

        default:
            return .empty
        }
    }
}
