import CryptoKit
import Foundation
#if canImport(NaturalLanguage)
import NaturalLanguage
#endif
#if canImport(UniformTypeIdentifiers)
import UniformTypeIdentifiers

public extension UTType {
    /// Curio's portable encrypted/lossless workspace archive content type (`com.curiodb.archive`, `.curioarchive`).
    static var curioArchive: UTType {
        UTType("com.curiodb.archive") ?? UTType(filenameExtension: "curioarchive") ?? .data
    }
}
#endif

/// Summary/aggregation function usable in both Summary Rollup fields and Collection Summary cards.
public enum SummaryFunction: String, Codable, CaseIterable, Sendable, Identifiable {
    case count
    case countNotEmpty
    case sum
    case average
    case minimum
    case maximum
    case percentTrue

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .count: return "Count"
        case .countNotEmpty: return "Filled"
        case .sum: return "Sum"
        case .average: return "Average"
        case .minimum: return "Min"
        case .maximum: return "Max"
        case .percentTrue: return "% Checked"
        }
    }
}

/// Presentation style of a field when shown inside Column 2's Document List (`Title` vs `Detail`).
public enum FieldListStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case title
    case detail

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .title: return "Title"
        case .detail: return "Detail"
        }
    }
}

/// Collection field grouping mode (`Dividers` vs `Sections`).
public enum CollectionGroupingMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case dividers
    case sections

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .dividers: return "Dividers"
        case .sections: return "Sections"
        }
    }

    public var subtitle: String {
        switch self {
        case .dividers: return "Use dividers to group fields into clean cards."
        case .sections: return "Use sections with titles and descriptions."
        }
    }
}

/// Configurable summary row rendered inside Column 2's collapsible `SUMMARY` card.
public struct CollectionSummaryEntry: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var title: String
    public var fieldID: UUID?
    public var function: SummaryFunction

    public init(
        id: UUID = UUID(),
        title: String,
        fieldID: UUID? = nil,
        function: SummaryFunction = .sum
    ) {
        self.id = id
        self.title = title
        self.fieldID = fieldID
        self.function = function
    }
}

/// Reusable option item inside a Picklist (`Lists` in Collections Database).
public struct PicklistOption: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var colorHex: String
    public var sortOrder: Int

    public init(
        id: UUID = UUID(),
        name: String,
        colorHex: String = "#0088FF",
        sortOrder: Int = 0
    ) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.sortOrder = sortOrder
    }
}

/// Shared or collection-scoped list of selectable options.
public struct PicklistDefinition: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var options: [PicklistOption]

    public init(id: UUID = UUID(), name: String, options: [PicklistOption] = []) {
        self.id = id
        self.name = name
        self.options = options
    }
}

/// Repeat cardinality mode for `FieldKind.group` fields.
public enum GroupRepeatMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case dynamic
    case fixedCount

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .dynamic: return "User Can Add Any Number"
        case .fixedCount: return "Fixed Number of Fields"
        }
    }

    public var subtitle: String {
        switch self {
        case .dynamic:
            return "Shows a '+ Add' button so each document can hold as many items as needed."
        case .fixedCount:
            return "Displays an exact number of numbered slots (#1, #2, #3…) on every document."
        }
    }
}

/// Combinator (`AND` vs `OR`) for visual conditional field visibility clauses.
public enum VisibilityMatchLogic: String, Codable, CaseIterable, Sendable, Identifiable {
    case all
    case any

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .all: return "All conditions match (AND)"
        case .any: return "Any condition matches (OR)"
        }
    }
}

/// Comparison operators for Conditional Field Visibility (`Show Only When…`).
public enum VisibilityConditionOperator: String, Codable, CaseIterable, Sendable, Identifiable {
    case equals
    case notEquals
    case contains
    case notContains
    case startsWith
    case greaterThan
    case greaterOrEqual
    case lessThan
    case lessOrEqual
    case isEmpty
    case isNotEmpty
    case isTrue
    case isFalse
    case includesOption
    case excludesOption

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .equals: return "is"
        case .notEquals: return "is not"
        case .contains: return "contains"
        case .notContains: return "does not contain"
        case .startsWith: return "starts with"
        case .greaterThan: return ">"
        case .greaterOrEqual: return "≥"
        case .lessThan: return "<"
        case .lessOrEqual: return "≤"
        case .isEmpty: return "is empty"
        case .isNotEmpty: return "is not empty"
        case .isTrue: return "is checked"
        case .isFalse: return "is unchecked"
        case .includesOption: return "includes"
        case .excludesOption: return "does not include"
        }
    }

    public var requiresComparisonValue: Bool {
        switch self {
        case .isEmpty, .isNotEmpty, .isTrue, .isFalse:
            return false
        default:
            return true
        }
    }

    /// Returns the intuitive subset of operators tailored to a sibling source field's `FieldKind`.
    public static func supportedOperators(for kind: FieldKind) -> [VisibilityConditionOperator] {
        switch kind {
        case .select:
            return [.equals, .notEquals, .isEmpty, .isNotEmpty]
        case .multiSelect:
            return [.includesOption, .excludesOption, .isEmpty, .isNotEmpty]
        case .checkbox:
            return [.isTrue, .isFalse]
        case .integer, .decimal, .currency, .rating, .timeInterval, .date:
            return [.equals, .notEquals, .greaterThan, .greaterOrEqual, .lessThan, .lessOrEqual, .isEmpty, .isNotEmpty]
        case .text, .multilineText, .codeBlock, .barcode, .url, .email, .phone, .address, .color:
            return [.equals, .notEquals, .contains, .notContains, .startsWith, .isEmpty, .isNotEmpty]
        case .group, .documentReference, .documents, .inverseRelationship, .image, .attachment, .secret:
            return [.isNotEmpty, .isEmpty, .contains]
        case .formula, .summary:
            return [.equals, .notEquals, .contains, .greaterThan, .greaterOrEqual, .lessThan, .lessOrEqual, .isEmpty, .isNotEmpty]
        }
    }
}

/// Single visual comparison clause inside `ConditionalVisibilityRule`.
public struct VisibilityConditionClause: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var sourceFieldID: UUID
    public var op: VisibilityConditionOperator
    public var comparisonValue: String

    public init(
        id: UUID = UUID(),
        sourceFieldID: UUID,
        op: VisibilityConditionOperator = .equals,
        comparisonValue: String = ""
    ) {
        self.id = id
        self.sourceFieldID = sourceFieldID
        self.op = op
        self.comparisonValue = comparisonValue
    }
}

/// Authoring mode for Conditional Field Visibility (`Visual Rules` vs `Formula`).
public enum ConditionalVisibilityMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case rules
    case formula

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .rules: return "Visual Rules"
        case .formula: return "Formula"
        }
    }
}

/// Complete per-field Conditional Visibility specification (`Show Only When…`).
public struct ConditionalVisibilityRule: Codable, Hashable, Sendable {
    public var isEnabled: Bool
    public var mode: ConditionalVisibilityMode
    public var matchLogic: VisibilityMatchLogic
    public var clauses: [VisibilityConditionClause]
    public var formulaCondition: String

    public init(
        isEnabled: Bool = false,
        mode: ConditionalVisibilityMode = .rules,
        matchLogic: VisibilityMatchLogic = .all,
        clauses: [VisibilityConditionClause] = [],
        formulaCondition: String = ""
    ) {
        self.isEnabled = isEnabled
        self.mode = mode
        self.matchLogic = matchLogic
        self.clauses = clauses
        self.formulaCondition = formulaCondition
    }
}

/// Type-specific & presentation configuration attached to a `FieldDefinition`.
/// Lead-time offset for opt-in local `UNUserNotificationCenter` & Apple Reminders alerts on `.date` fields.
public enum DateAlertLeadOffset: String, Codable, CaseIterable, Sendable, Identifiable {
    case sameDay
    case oneDayBefore
    case threeDaysBefore
    case oneWeekBefore
    case thirtyDaysBefore

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .sameDay: return "On Day (9:00 AM)"
        case .oneDayBefore: return "1 Day Before"
        case .threeDaysBefore: return "3 Days Before"
        case .oneWeekBefore: return "1 Week Before"
        case .thirtyDaysBefore: return "30 Days Before"
        }
    }

    public var dayOffset: Int {
        switch self {
        case .sameDay: return 0
        case .oneDayBefore: return -1
        case .threeDaysBefore: return -3
        case .oneWeekBefore: return -7
        case .thirtyDaysBefore: return -30
        }
    }
}

/// Optional recurrence rule for annual/monthly date fields (warranties, subscriptions, renewals, birthdays).
public enum DateAlertRepeatRule: String, Codable, CaseIterable, Sendable, Identifiable {
    case none
    case monthly
    case yearly

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return "Never"
        case .monthly: return "Monthly"
        case .yearly: return "Yearly"
        }
    }
}

public struct FieldConfiguration: Codable, Hashable, Sendable {
    /// Currency ISO code (e.g. "USD", "EUR") for `.currency` and numeric formulas.
    public var currencyCode: String?
    /// Inline picklist options for `.select` / `.multiSelect` if not bound to a shared picklist.
    public var inlineOptions: [PicklistOption]
    /// Optional shared `PicklistDefinition.id`.
    public var sharedPicklistID: UUID?
    /// Target collection ID for `.documentReference` or `.documents`.
    public var targetCollectionID: UUID?
    /// Source collection ID and field ID for `.inverseRelationship` backlinks.
    public var inverseSourceCollectionID: UUID?
    public var inverseSourceFieldID: UUID?
    /// Expression string for `.formula`, e.g. `{Quantity} * {Unit Price}` or `REF({Author}, "Country")`.
    public var formulaExpression: String?
    /// Optional numeric display format for `.formula` / `.summary` (`"integer"`, `"percent"`, or `nil` for auto/currency).
    public var formulaFormat: String?
    /// Rollup configuration for `.summary` across a `.documents` or `.inverseRelationship` link field.
    public var rollupLinkFieldID: UUID?
    public var rollupTargetFieldName: String?
    public var rollupFunction: SummaryFunction?

    // MARK: - Collections Database Presentation Attributes
    /// Splits Column 3 Detail & Edit Document form into a new grouped card after this field (`Add divider`).
    public var addDividerAfter: Bool
    /// Optional section header title & description when collection `groupingMode == .sections`.
    public var sectionTitle: String?
    public var sectionDescription: String?
    /// `VISIBILITY`: hides field from Column 3 Detail view when `true` (`Hidden` vs `Visible`).
    public var isHiddenInDetail: Bool
    /// `VISIBILITY`: hides field on both the Collection page (list/cards) and Document detail page when its value is empty.
    public var hideIfEmptyInList: Bool
    /// Unified alias for `hideIfEmptyInList` — hides empty fields on both Collection and Document Detail views.
    public var hideIfEmpty: Bool {
        get { hideIfEmptyInList }
        set { hideIfEmptyInList = newValue }
    }
    /// `LIST`: shows field name caption alongside value in Column 2 Document List (e.g. `Amount $10.00`).
    public var showCaptionInList: Bool
    /// `LIST`: allows value to wrap across multiple lines in Column 2 Document List.
    public var multipleLinesInList: Bool
    /// Enables in-app Web Image, App Icon & Brand Logo Discovery for `.image` fields (`true` by default).
    public var allowWebImageSearch: Bool
    /// When `true` on an `.image` field, renders this image as a Notion-style top document cover banner (`false` by default so regular images stay compact).
    public var showAsDocumentBanner: Bool

    // MARK: - Group Field & Conditional Visibility Attributes (`Curio 2.9`)
    /// Underlying item `FieldKind` when `field.kind == .group` (defaults to `.text` when `nil`).
    public var groupItemKind: FieldKind?
    /// Whether the user can add any number of items (`.dynamic`) or edits an exact slot count (`.fixedCount`).
    public var groupRepeatMode: GroupRepeatMode
    /// Exact repeating slot count (`1...50`) when `groupRepeatMode == .fixedCount`.
    public var groupFixedCount: Int
    /// Optional singular label for `+ Add <Label>` buttons and numbered rows inside a `.group` field.
    public var groupItemLabel: String?
    /// Optional dynamic visibility rule (`Show Only When…`) evaluated live while editing and viewing documents.
    public var conditionalVisibility: ConditionalVisibilityRule?
    /// Default syntax language identifier for `.codeBlock` fields (e.g. `"auto"`, `"swift"`, `"sql"`, `"shell"`).
    public var codeLanguage: String?
    /// Shows a left monospaced line-number gutter inside `.codeBlock` cards (`true` by default).
    public var showCodeLineNumbers: Bool
    /// Map preview size (`Off`, `Small`, `Large`) displayed inside Document Detail for `.address` fields (`.small` by default).
    public var documentMapDisplay: AddressMapDisplaySize
    /// Optional multi-pin Collection Map display (`Off`, `Small`, `Large`) shown across the collection for `.address` fields (`.none` by default).
    public var collectionMapDisplay: AddressMapDisplaySize
    /// Default 1D/2D symbology for `.barcode` fields (`.auto` by default).
    public var barcodeSymbology: BarcodeSymbologyKind
    /// Visual card height preset for `.barcode` fields inside Document Detail (`.standard` by default).
    public var barcodeDisplaySize: BarcodeDisplaySize
    /// Enables opt-in on-device local notifications (`UNUserNotificationCenter`) for `.date` fields (`false` by default).
    public var dateAlertEnabled: Bool
    /// How far in advance to fire local `.date` alerts (`.sameDay` at 9:00 AM by default).
    public var dateAlertLeadOffset: DateAlertLeadOffset
    /// Optional monthly or yearly recurrence for `.date` alerts (`.none` by default).
    public var dateAlertRepeatRule: DateAlertRepeatRule

    public init(
        currencyCode: String? = nil,
        inlineOptions: [PicklistOption] = [],
        sharedPicklistID: UUID? = nil,
        targetCollectionID: UUID? = nil,
        inverseSourceCollectionID: UUID? = nil,
        inverseSourceFieldID: UUID? = nil,
        formulaExpression: String? = nil,
        formulaFormat: String? = nil,
        rollupLinkFieldID: UUID? = nil,
        rollupTargetFieldName: String? = nil,
        rollupFunction: SummaryFunction? = nil,
        addDividerAfter: Bool = false,
        sectionTitle: String? = nil,
        sectionDescription: String? = nil,
        isHiddenInDetail: Bool = false,
        hideIfEmptyInList: Bool = false,
        showCaptionInList: Bool = true,
        multipleLinesInList: Bool = false,
        allowWebImageSearch: Bool = true,
        showAsDocumentBanner: Bool = false,
        groupItemKind: FieldKind? = nil,
        groupRepeatMode: GroupRepeatMode = .dynamic,
        groupFixedCount: Int = 3,
        groupItemLabel: String? = nil,
        conditionalVisibility: ConditionalVisibilityRule? = nil,
        codeLanguage: String? = nil,
        showCodeLineNumbers: Bool = true,
        documentMapDisplay: AddressMapDisplaySize = .small,
        collectionMapDisplay: AddressMapDisplaySize = .none,
        barcodeSymbology: BarcodeSymbologyKind = .auto,
        barcodeDisplaySize: BarcodeDisplaySize = .standard,
        dateAlertEnabled: Bool = false,
        dateAlertLeadOffset: DateAlertLeadOffset = .sameDay,
        dateAlertRepeatRule: DateAlertRepeatRule = .none
    ) {
        self.currencyCode = currencyCode
        self.inlineOptions = inlineOptions
        self.sharedPicklistID = sharedPicklistID
        self.targetCollectionID = targetCollectionID
        self.inverseSourceCollectionID = inverseSourceCollectionID
        self.inverseSourceFieldID = inverseSourceFieldID
        self.formulaExpression = formulaExpression
        self.formulaFormat = formulaFormat
        self.rollupLinkFieldID = rollupLinkFieldID
        self.rollupTargetFieldName = rollupTargetFieldName
        self.rollupFunction = rollupFunction
        self.addDividerAfter = addDividerAfter
        self.sectionTitle = sectionTitle
        self.sectionDescription = sectionDescription
        self.isHiddenInDetail = isHiddenInDetail
        self.hideIfEmptyInList = hideIfEmptyInList
        self.showCaptionInList = showCaptionInList
        self.multipleLinesInList = multipleLinesInList
        self.allowWebImageSearch = allowWebImageSearch
        self.showAsDocumentBanner = showAsDocumentBanner
        self.groupItemKind = groupItemKind
        self.groupRepeatMode = groupRepeatMode
        self.groupFixedCount = max(1, min(50, groupFixedCount))
        self.groupItemLabel = groupItemLabel
        self.conditionalVisibility = conditionalVisibility
        self.codeLanguage = codeLanguage
        self.showCodeLineNumbers = showCodeLineNumbers
        self.documentMapDisplay = documentMapDisplay
        self.collectionMapDisplay = collectionMapDisplay
        self.barcodeSymbology = barcodeSymbology
        self.barcodeDisplaySize = barcodeDisplaySize
        self.dateAlertEnabled = dateAlertEnabled
        self.dateAlertLeadOffset = dateAlertLeadOffset
        self.dateAlertRepeatRule = dateAlertRepeatRule
    }

    enum CodingKeys: String, CodingKey {
        case currencyCode, inlineOptions, sharedPicklistID, targetCollectionID
        case inverseSourceCollectionID, inverseSourceFieldID
        case formulaExpression, formulaFormat, rollupLinkFieldID, rollupTargetFieldName, rollupFunction
        case addDividerAfter, sectionTitle, sectionDescription
        case isHiddenInDetail, hideIfEmptyInList, showCaptionInList, multipleLinesInList
        case allowWebImageSearch, showAsDocumentBanner
        case groupItemKind, groupRepeatMode, groupFixedCount, groupItemLabel, conditionalVisibility
        case codeLanguage, showCodeLineNumbers
        case documentMapDisplay, collectionMapDisplay
        case barcodeSymbology, barcodeDisplaySize
        case dateAlertEnabled, dateAlertLeadOffset, dateAlertRepeatRule
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.currencyCode = try c.decodeIfPresent(String.self, forKey: .currencyCode)
        self.inlineOptions = try c.decodeIfPresent([PicklistOption].self, forKey: .inlineOptions) ?? []
        self.sharedPicklistID = try c.decodeIfPresent(UUID.self, forKey: .sharedPicklistID)
        self.targetCollectionID = try c.decodeIfPresent(UUID.self, forKey: .targetCollectionID)
        self.inverseSourceCollectionID = try c.decodeIfPresent(UUID.self, forKey: .inverseSourceCollectionID)
        self.inverseSourceFieldID = try c.decodeIfPresent(UUID.self, forKey: .inverseSourceFieldID)
        self.formulaExpression = try c.decodeIfPresent(String.self, forKey: .formulaExpression)
        self.formulaFormat = try c.decodeIfPresent(String.self, forKey: .formulaFormat)
        self.rollupLinkFieldID = try c.decodeIfPresent(UUID.self, forKey: .rollupLinkFieldID)
        self.rollupTargetFieldName = try c.decodeIfPresent(String.self, forKey: .rollupTargetFieldName)
        self.rollupFunction = try c.decodeIfPresent(SummaryFunction.self, forKey: .rollupFunction)
        self.addDividerAfter = try c.decodeIfPresent(Bool.self, forKey: .addDividerAfter) ?? false
        self.sectionTitle = try c.decodeIfPresent(String.self, forKey: .sectionTitle)
        self.sectionDescription = try c.decodeIfPresent(String.self, forKey: .sectionDescription)
        self.isHiddenInDetail = try c.decodeIfPresent(Bool.self, forKey: .isHiddenInDetail) ?? false
        self.hideIfEmptyInList = try c.decodeIfPresent(Bool.self, forKey: .hideIfEmptyInList) ?? false
        self.showCaptionInList = try c.decodeIfPresent(Bool.self, forKey: .showCaptionInList) ?? true
        self.multipleLinesInList = try c.decodeIfPresent(Bool.self, forKey: .multipleLinesInList) ?? false
        self.allowWebImageSearch = try c.decodeIfPresent(Bool.self, forKey: .allowWebImageSearch) ?? true
        self.showAsDocumentBanner = try c.decodeIfPresent(Bool.self, forKey: .showAsDocumentBanner) ?? false
        self.groupItemKind = try c.decodeIfPresent(FieldKind.self, forKey: .groupItemKind)
        self.groupRepeatMode = try c.decodeIfPresent(GroupRepeatMode.self, forKey: .groupRepeatMode) ?? .dynamic
        let rawFixed = try c.decodeIfPresent(Int.self, forKey: .groupFixedCount) ?? 3
        self.groupFixedCount = max(1, min(50, rawFixed))
        self.groupItemLabel = try c.decodeIfPresent(String.self, forKey: .groupItemLabel)
        self.conditionalVisibility = try c.decodeIfPresent(ConditionalVisibilityRule.self, forKey: .conditionalVisibility)
        self.codeLanguage = try c.decodeIfPresent(String.self, forKey: .codeLanguage)
        self.showCodeLineNumbers = try c.decodeIfPresent(Bool.self, forKey: .showCodeLineNumbers) ?? true
        self.documentMapDisplay = try c.decodeIfPresent(AddressMapDisplaySize.self, forKey: .documentMapDisplay) ?? .small
        self.collectionMapDisplay = try c.decodeIfPresent(AddressMapDisplaySize.self, forKey: .collectionMapDisplay) ?? .none
        self.barcodeSymbology = try c.decodeIfPresent(BarcodeSymbologyKind.self, forKey: .barcodeSymbology) ?? .auto
        self.barcodeDisplaySize = try c.decodeIfPresent(BarcodeDisplaySize.self, forKey: .barcodeDisplaySize) ?? .standard
        self.dateAlertEnabled = try c.decodeIfPresent(Bool.self, forKey: .dateAlertEnabled) ?? false
        self.dateAlertLeadOffset = try c.decodeIfPresent(DateAlertLeadOffset.self, forKey: .dateAlertLeadOffset) ?? .sameDay
        self.dateAlertRepeatRule = try c.decodeIfPresent(DateAlertRepeatRule.self, forKey: .dateAlertRepeatRule) ?? .none
    }
}

/// Schema definition of a single field within a collection.
public struct FieldDefinition: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var collectionID: UUID
    public var name: String
    public var kind: FieldKind
    public var sortOrder: Int
    public var isPrimaryTitle: Bool
    public var isSubtitle: Bool
    public var isCoverImage: Bool
    public var isRequired: Bool
    public var showInTable: Bool
    public var showInCard: Bool
    public var footerSummary: SummaryFunction?
    public var configuration: FieldConfiguration

    /// Resolved singular item label for `FieldKind.group` buttons (e.g. `"Phone Numbers"` -> `"Phone Number"`, `"+ Add Phone Number"`).
    public var groupSingularItemLabel: String {
        if let custom = configuration.groupItemLabel?.trimmingCharacters(in: .whitespacesAndNewlines),
           !custom.isEmpty {
            return custom
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        if !trimmed.isEmpty && lower != "group" && lower != "untitled" {
            let vowels: Set<Character> = ["a", "e", "i", "o", "u"]
            if lower.hasSuffix("ies"), trimmed.count > 4, !lower.hasSuffix("movies"), !lower.hasSuffix("cookies"), !lower.hasSuffix("series") {
                let beforeIES = Array(lower)[lower.count - 4]
                if !vowels.contains(beforeIES) {
                    return String(trimmed.dropLast(3)) + "y"
                }
            }
            for esSuffix in ["ses", "xes", "zes", "ches", "shes"] where lower.hasSuffix(esSuffix) && trimmed.count > esSuffix.count + 1 {
                return String(trimmed.dropLast(2))
            }
            if lower.hasSuffix("s"),
               !lower.hasSuffix("ss"),
               !lower.hasSuffix("us"),
               !lower.hasSuffix("is"),
               trimmed.count > 2 {
                return String(trimmed.dropLast())
            }
            return trimmed
        }
        return (configuration.groupItemKind ?? .text).displayName
    }

    /// Builds a synthetic scalar `FieldDefinition` representing a single slot inside a `.group` field.
    public func syntheticGroupItemField() -> FieldDefinition {
        let resolvedKind: FieldKind = {
            let k = configuration.groupItemKind ?? .text
            return (k == .group || k.isComputed) ? .text : k
        }()
        return FieldDefinition(
            id: id,
            collectionID: collectionID,
            name: groupSingularItemLabel,
            kind: resolvedKind,
            sortOrder: sortOrder,
            configuration: configuration
        )
    }

    /// Extracts or pre-sizes `.group([FieldValue])` items for editing (automatically padding/trimming to `groupFixedCount` in `.fixedCount` mode).
    public func normalizedGroupItems(from rawValue: FieldValue?) -> [FieldValue] {
        var items: [FieldValue]
        if let rawValue {
            switch rawValue {
            case .group(let existing):
                items = existing
            case .empty:
                items = []
            default:
                items = [rawValue]
            }
        } else {
            items = []
        }

        if configuration.groupRepeatMode == .fixedCount {
            let targetCount = max(1, min(50, configuration.groupFixedCount))
            if items.count < targetCount {
                items.append(contentsOf: Array(repeating: .empty, count: targetCount - items.count))
            } else if items.count > targetCount {
                items = Array(items.prefix(targetCount))
            }
        }
        return items
    }

    /// Maps cleanly to `Show in list` in Collections Database's `Edit field` sheet.
    public var showInList: Bool {
        get { showInTable }
        set {
            showInTable = newValue
            showInCard = newValue
            if !newValue && isPrimaryTitle {
                isPrimaryTitle = false
            }
        }
    }

    /// Maps cleanly to `Show in document` (`!configuration.isHiddenInDetail`) for the Document Detail page.
    public var showInDocument: Bool {
        get { !configuration.isHiddenInDetail }
        set { configuration.isHiddenInDetail = !newValue }
    }

    /// Maps cleanly to `STYLE: Title / Detail` in Collections Database's `Edit field` sheet.
    public var listStyle: FieldListStyle {
        get { isPrimaryTitle ? .title : .detail }
        set {
            switch newValue {
            case .title:
                isPrimaryTitle = true
                isSubtitle = false
                showInTable = true
                showInCard = true
            case .detail:
                isPrimaryTitle = false
            }
        }
    }

    public init(
        id: UUID = UUID(),
        collectionID: UUID,
        name: String,
        kind: FieldKind,
        sortOrder: Int = 0,
        isPrimaryTitle: Bool = false,
        isSubtitle: Bool = false,
        isCoverImage: Bool = false,
        isRequired: Bool = false,
        showInTable: Bool = true,
        showInCard: Bool = true,
        footerSummary: SummaryFunction? = nil,
        configuration: FieldConfiguration = FieldConfiguration()
    ) {
        self.id = id
        self.collectionID = collectionID
        self.name = name
        self.kind = kind
        self.sortOrder = sortOrder
        self.isPrimaryTitle = isPrimaryTitle
        self.isSubtitle = isSubtitle
        self.isCoverImage = isCoverImage
        self.isRequired = isRequired
        self.showInTable = showInTable
        self.showInCard = showInCard
        self.footerSummary = footerSummary
        self.configuration = configuration
    }
}

/// Default catalog source category bound to a collection for 1-click Auto-Fill.
public enum CatalogCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case books
    case moviesAndTV
    case musicAndVinyl
    case videoGames
    case generalWiki
    case customREST

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .books: return "Books (OpenLibrary / Apple Books)"
        case .moviesAndTV: return "Movies & TV (IMDb / TMDB)"
        case .musicAndVinyl: return "Music & Vinyl (iTunes / MusicBrainz / Discogs)"
        case .videoGames: return "Video Games (IMDb / Wikipedia)"
        case .generalWiki: return "Encyclopedia / General (Wikipedia)"
        case .customREST: return "Custom HTTPS JSON Endpoint"
        }
    }

    public var shortName: String {
        switch self {
        case .books: return "Books"
        case .moviesAndTV: return "IMDb — Movies & TV"
        case .musicAndVinyl: return "Music & Vinyl"
        case .videoGames: return "Video Games"
        case .generalWiki: return "Wikipedia"
        case .customREST: return "Custom API"
        }
    }

    public var symbolName: String {
        switch self {
        case .books: return "book.closed"
        case .moviesAndTV: return "film"
        case .musicAndVinyl: return "opticaldisc"
        case .videoGames: return "gamecontroller"
        case .generalWiki: return "globe"
        case .customREST: return "curlybraces"
        }
    }
}

/// Declarative, zero-`eval` custom REST JSON endpoint configuration (App Store 2.5.2 compliant).
public struct CustomRESTCatalogConfig: Codable, Hashable, Sendable {
    public var name: String
    /// HTTPS URL containing `{{query}}`, e.g. `https://openlibrary.org/search.json?q={{query}}&limit=10`
    public var endpointTemplate: String
    /// Dot-path to array of results (empty if root is array), e.g. `docs` or `results`
    public var resultsArrayPath: String
    public var titlePath: String
    public var subtitlePath: String
    public var yearPath: String
    public var descriptionPath: String
    public var imageURLPath: String

    public init(
        name: String = "Custom JSON API",
        endpointTemplate: String = "",
        resultsArrayPath: String = "results",
        titlePath: String = "title",
        subtitlePath: String = "subtitle",
        yearPath: String = "year",
        descriptionPath: String = "description",
        imageURLPath: String = "image"
    ) {
        self.name = name
        self.endpointTemplate = endpointTemplate
        self.resultsArrayPath = resultsArrayPath
        self.titlePath = titlePath
        self.subtitlePath = subtitlePath
        self.yearPath = yearPath
        self.descriptionPath = descriptionPath
        self.imageURLPath = imageURLPath
    }
}

/// Per-collection Apple Shortcuts & Siri exposure policy protecting sensitive collections from iCloud Shortcut graph leakage.
public enum CollectionShortcutsPolicy: String, Codable, CaseIterable, Sendable, Identifiable {
    case allowed
    case requireBiometrics
    case disabled

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .allowed: return "Allowed"
        case .requireBiometrics: return "Require Biometrics"
        case .disabled: return "Hidden from Shortcuts"
        }
    }

    public var subtitle: String {
        switch self {
        case .allowed:
            return "Accessible to Shortcuts and Siri while unlocked."
        case .requireBiometrics:
            return "Requires Touch ID or Face ID before Shortcuts can read or edit records."
        case .disabled:
            return "Never exposed to Apple Shortcuts, Siri, or iCloud workflow sync."
        }
    }

    public var symbolName: String {
        switch self {
        case .allowed: return "checkmark.circle"
        case .requireBiometrics: return "touchid"
        case .disabled: return "eye.slash"
        }
    }
}

/// Canonical cross-platform collection icon catalog & accent swatches (`CurioCore`).
/// Stores base outline SF Symbol names (default `"folder"`); UI surfaces apply `.symbolVariant(.none)` in macOS outline sidebars
/// and `.symbolVariant(.fill)` inside filled badge icons on iOS/Widgets, excluding `"lock.shield"` from decorative choices so Vault security badges remain unambiguous.
public enum CurioCollectionIcons {
    public static let defaultIconName: String = "folder"

    public static let all: [String] = [
        "folder",
        "shoe",
        "fork.knife",
        "gift",
        "flame",
        "cup.and.saucer",
        "wineglass",
        "sparkles",
        "airplane",
        "mappin.and.ellipse",
        "clock.arrow.circlepath",
        "opticaldisc",
        "film",
        "gamecontroller",
        "creditcard",
        "shippingbox",
        "key",
        "person.crop.circle",
        "book.closed",
        "note.text",
        "book.pages",
        "bubble.left.and.text.bubble.right",
        "pencil.and.scribble",
        "star",
        "tag",
        "briefcase",
        "house",
        "heart",
        "camera",
        "music.note.list",
        "graduationcap",
        "globe"
    ]

    public static let swatches: [(name: String, hex: String)] = [
        ("Red", "#FF383C"),
        ("Orange", "#FF8D28"),
        ("Yellow", "#FFCC00"),
        ("Green", "#34C759"),
        ("Mint", "#00C8B3"),
        ("Teal", "#00C3D0"),
        ("Cyan", "#00C0E8"),
        ("Blue", "#0088FF"),
        ("Indigo", "#6155F5"),
        ("Purple", "#CB30E0"),
        ("Pink", "#FF2D55"),
        ("Brown", "#AC7F5E")
    ]
}

/// Apple HIG 12 System Color specification with exact Light and Dark sRGB tuples.
public struct CurioSystemColorSpec: Sendable, Equatable {
    public let name: String
    public let lightR: UInt8
    public let lightG: UInt8
    public let lightB: UInt8
    public let darkR: UInt8
    public let darkG: UInt8
    public let darkB: UInt8
    public let lightHex: String
    public let darkHex: String

    public init(
        name: String,
        light: (UInt8, UInt8, UInt8),
        dark: (UInt8, UInt8, UInt8),
        lightHex: String,
        darkHex: String
    ) {
        self.name = name
        self.lightR = light.0
        self.lightG = light.1
        self.lightB = light.2
        self.darkR = dark.0
        self.darkG = dark.1
        self.darkB = dark.2
        self.lightHex = lightHex
        self.darkHex = darkHex
    }
}

extension CurioCollectionIcons {
    public static let systemColors: [CurioSystemColorSpec] = [
        CurioSystemColorSpec(name: "Red", light: (255, 56, 60), dark: (255, 66, 69), lightHex: "#FF383C", darkHex: "#FF4245"),
        CurioSystemColorSpec(name: "Orange", light: (255, 141, 40), dark: (255, 146, 48), lightHex: "#FF8D28", darkHex: "#FF9230"),
        CurioSystemColorSpec(name: "Yellow", light: (255, 204, 0), dark: (255, 214, 0), lightHex: "#FFCC00", darkHex: "#FFD600"),
        CurioSystemColorSpec(name: "Green", light: (52, 199, 89), dark: (48, 209, 88), lightHex: "#34C759", darkHex: "#30D158"),
        CurioSystemColorSpec(name: "Mint", light: (0, 200, 179), dark: (0, 218, 195), lightHex: "#00C8B3", darkHex: "#00DAC3"),
        CurioSystemColorSpec(name: "Teal", light: (0, 195, 208), dark: (0, 210, 224), lightHex: "#00C3D0", darkHex: "#00D2E0"),
        CurioSystemColorSpec(name: "Cyan", light: (0, 192, 232), dark: (60, 211, 254), lightHex: "#00C0E8", darkHex: "#3CD3FE"),
        CurioSystemColorSpec(name: "Blue", light: (0, 136, 255), dark: (0, 145, 255), lightHex: "#0088FF", darkHex: "#0091FF"),
        CurioSystemColorSpec(name: "Indigo", light: (97, 85, 245), dark: (109, 124, 255), lightHex: "#6155F5", darkHex: "#6D7CFF"),
        CurioSystemColorSpec(name: "Purple", light: (203, 48, 224), dark: (219, 52, 242), lightHex: "#CB30E0", darkHex: "#DB34F2"),
        CurioSystemColorSpec(name: "Pink", light: (255, 45, 85), dark: (255, 55, 95), lightHex: "#FF2D55", darkHex: "#FF375F"),
        CurioSystemColorSpec(name: "Brown", light: (172, 127, 94), dark: (183, 138, 102), lightHex: "#AC7F5E", darkHex: "#B78A66")
    ]

    public static func resolvedSystemColor(forHex rawHex: String) -> CurioSystemColorSpec? {
        let trimmed = rawHex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let fullHex = trimmed.hasPrefix("#") ? trimmed : "#\(trimmed)"
        if let exact = systemColors.first(where: { $0.lightHex == fullHex || $0.darkHex == fullHex }) {
            return exact
        }
        switch fullHex {
        case "#FF3B30", "#FF453A":
            return systemColors[0] // Red
        case "#FF9500", "#FF9F0A", "#FF6B35":
            return systemColors[1] // Orange
        case "#FFD60A":
            return systemColors[2] // Yellow
        case "#00C7BE", "#63E6E2", "#0D9488":
            return systemColors[4] // Mint
        case "#30B0C7", "#40C8E0":
            return systemColors[5] // Teal
        case "#32ADE6", "#64D2FF":
            return systemColors[6] // Cyan
        case "#007AFF", "#0A84FF":
            return systemColors[7] // Blue
        case "#5856D6", "#5E5CE6":
            return systemColors[8] // Indigo
        case "#AF52DE", "#BF5AF2":
            return systemColors[9] // Purple
        case "#FF6B8B":
            return systemColors[10] // Pink
        case "#A2845E", "#AC8E68", "#64748B":
            return systemColors[11] // Brown
        default:
            return nil
        }
    }
}

/// Canonical Apple HIG semantic accent palette shared across macOS, iOS, and iPadOS
/// for built-in sidebar containers, tools, and System Settings categories.
public enum CurioSemanticAccentHex {
    // MARK: - Sidebar & Home System Containers
    public static let home = "#0088FF"
    public static let pinned = "#FF8D28"
    public static let quickNotes = "#FFCC00"
    public static let webClips = "#00C0E8"
    public static let barcodeStudio = "#6155F5"
    public static let createBarcode = "#00C8B3"
    public static let maps = "#34C759"
    public static let gallery = "#FF2D55"
    public static let recent = "#00C3D0"
    public static let rediscover = "#CB30E0"
    public static let offlineMuted = "#8E8E93"

    // MARK: - Unified System Settings Categories (macOS, iOS & iPadOS)
    public static let settingsClassicBlue = "#0088FF"
    public static let spreadsheets = "#34C759"
    public static let automation = "#6155F5"
    public static let catalog = "#0088FF"
    public static let lists = "#00C8B3"
    public static let privacyAndSecurity = "#0088FF"
    public static let storage = "#AC7F5E"
    public static let curioPro = "#6155F5"
    public static let helpNeutral = "#AC7F5E"
}

extension CurioCollectionIcons {

    /// Normalizes legacy `.fill` collection symbol names (e.g. `"folder.fill"` -> `"folder"`, `"book.fill"` -> `"book.closed"`)
    /// to their canonical base outline symbol so macOS sidebars and iOS badges render uniformly across synced devices.
    public static func outlineName(for symbol: String) -> String {
        let trimmed = symbol.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return defaultIconName }
        switch trimmed {
        case "book.fill", "book":
            return "book.closed"
        default:
            if trimmed.hasSuffix(".fill") {
                return String(trimmed.dropLast(5))
            }
            return trimmed
        }
    }

    public static func label(for symbol: String) -> String {
        switch outlineName(for: symbol) {
        case "folder": return "Folder"
        case "shoe": return "Sneakers & Footwear"
        case "fork.knife": return "Dining & Places"
        case "gift": return "Wishlist & Gifts"
        case "flame": return "Recipes & Cooking"
        case "cup.and.saucer": return "Coffee & Tasting"
        case "wineglass": return "Wine & Spirits"
        case "sparkles": return "Grails & Collectibles"
        case "airplane": return "Trips & Travel"
        case "mappin.and.ellipse": return "Map Pin"
        case "clock.arrow.circlepath": return "Subscriptions"
        case "book.closed": return "Book"
        case "person.crop.circle": return "Person"
        case "creditcard": return "Card"
        case "shippingbox": return "Box"
        case "key": return "Key"
        case "opticaldisc": return "Disc"
        case "film": return "Film"
        case "gamecontroller": return "Controller"
        case "note.text": return "Note"
        case "book.pages": return "Notebook"
        case "bubble.left.and.text.bubble.right": return "Meeting"
        case "pencil.and.scribble": return "Sketch"
        case "star": return "Star"
        case "tag": return "Tag"
        case "briefcase": return "Work"
        case "house": return "Home"
        case "heart": return "Heart"
        case "camera": return "Camera"
        case "music.note.list": return "Music"
        case "graduationcap": return "Study"
        case "globe": return "Web"
        case "lock.shield": return "Protected Vault"
        default: return "Icon"
        }
    }
}

/// Distinguishes structured Collections from Craft-style Notebooks, Quick Notes, and system Web Clips.
public enum CollectionContainerKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case collection
    case notebook
    case quickNotesInbox
    case webClips

    public var id: String { rawValue }

    public var isNoteContainer: Bool {
        self == .notebook || self == .quickNotesInbox
    }

    public var isWebClips: Bool {
        self == .webClips
    }
}

/// Top-level customizable sections displayed in the left sidebar (`Web Clips` sits permanently between `Pinned` and `Notes`/`Collections`).
public enum SidebarSectionKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case pinned
    case notes
    case collections

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .pinned: return "Pinned"
        case .notes: return "Notes"
        case .collections: return "Collections"
        }
    }

    public var symbolName: String {
        switch self {
        case .pinned: return "pin.fill"
        case .notes: return "note.text"
        case .collections: return "folder"
        }
    }
}

/// Visual layout style for the left sidebar (`Cards` inspired by Craft vs. `Classic` flat source list).
public enum SidebarVisualStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case cards
    case classic

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .cards: return "Cards"
        case .classic: return "Classic"
        }
    }

    public var subtitle: String {
        switch self {
        case .cards: return "Groups Pinned and Collections into tactile rounded cards."
        case .classic: return "Flat macOS sidebar list without section card backgrounds."
        }
    }
}

/// Controls how icons or minimal accent indicators appear in the left sidebar.
public enum SidebarIconMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case containersOnly
    case allIcons
    case minimalDots
    case none

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .containersOnly: return "Collections Only"
        case .allIcons: return "All Items"
        case .minimalDots: return "Minimal Dots"
        case .none: return "Text Only"
        }
    }

    public var subtitle: String {
        switch self {
        case .containersOnly: return "Colored icons on Collections; clean dots on Pinned preview items."
        case .allIcons: return "Show icons across all sections and items."
        case .minimalDots: return "Replace icons with subtle colored accent dots."
        case .none: return "Hide all sidebar icons for pure typography."
        }
    }
}

public struct SidebarSectionPreference: Codable, Hashable, Sendable, Identifiable {
    public var kind: SidebarSectionKind
    public var isVisible: Bool

    public var id: String { kind.rawValue }

    public init(kind: SidebarSectionKind, isVisible: Bool = true) {
        self.kind = kind
        self.isVisible = isVisible
    }
}

/// User-customizable sidebar configuration persisted locally.
public struct SidebarCustomizationSettings: Codable, Hashable, Sendable {
    public var visualStyle: SidebarVisualStyle
    public var iconMode: SidebarIconMode
    public var sections: [SidebarSectionPreference]
    public var pinnedPreviewLimit: Int
    public var showItemCounts: Bool

    public init(
        visualStyle: SidebarVisualStyle = .cards,
        iconMode: SidebarIconMode = .containersOnly,
        sections: [SidebarSectionPreference] = [
            SidebarSectionPreference(kind: .pinned, isVisible: true),
            SidebarSectionPreference(kind: .notes, isVisible: true),
            SidebarSectionPreference(kind: .collections, isVisible: true)
        ],
        pinnedPreviewLimit: Int = 5,
        showItemCounts: Bool = true
    ) {
        self.visualStyle = visualStyle
        self.iconMode = iconMode
        var normalized = sections
        for required in SidebarSectionKind.allCases where !normalized.contains(where: { $0.kind == required }) {
            if required == .notes, let colIdx = normalized.firstIndex(where: { $0.kind == .collections }) {
                normalized.insert(SidebarSectionPreference(kind: .notes, isVisible: true), at: colIdx)
            } else {
                normalized.append(SidebarSectionPreference(kind: required, isVisible: true))
            }
        }
        self.sections = normalized
        self.pinnedPreviewLimit = max(0, min(15, pinnedPreviewLimit))
        self.showItemCounts = showItemCounts
    }

    private struct RawSectionEntry: Decodable {
        var kind: String
        var isVisible: Bool?
    }

    enum CodingKeys: String, CodingKey {
        case visualStyle, iconMode, sections, pinnedPreviewLimit, showItemCounts
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let style = try c.decodeIfPresent(SidebarVisualStyle.self, forKey: .visualStyle) ?? .cards
        let mode = try c.decodeIfPresent(SidebarIconMode.self, forKey: .iconMode) ?? .containersOnly
        let rawSections = try c.decodeIfPresent([RawSectionEntry].self, forKey: .sections) ?? []
        var parsed: [SidebarSectionPreference] = []
        for entry in rawSections {
            guard let kind = SidebarSectionKind(rawValue: entry.kind),
                  !parsed.contains(where: { $0.kind == kind }) else { continue }
            parsed.append(SidebarSectionPreference(kind: kind, isVisible: entry.isVisible ?? true))
        }
        let pinLimit = try c.decodeIfPresent(Int.self, forKey: .pinnedPreviewLimit) ?? 5
        let counts = try c.decodeIfPresent(Bool.self, forKey: .showItemCounts) ?? true
        self.init(
            visualStyle: style,
            iconMode: mode,
            sections: parsed,
            pinnedPreviewLimit: pinLimit,
            showItemCounts: counts
        )
    }
}

/// Collection schema supporting hierarchical Sub-collections (`parentID`), Craft-style Notebooks (`containerKind`),
/// optional sidebar icons (`showsIcon`), Touch ID locking (`isLocked`), Grouping mode (`Dividers` / `Sections`),
/// and customizable `SUMMARY` card (`Pin to bottom`).
public struct CollectionSchema: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var parentID: UUID?
    public var containerKind: CollectionContainerKind
    public var name: String
    public var subtitle: String
    public var iconName: String
    public var showsIcon: Bool
    public var accentHex: String
    public var isLocked: Bool
    /// When `true`, this collection and its records/media stay strictly on this physical device and are never included in multi-device sync envelopes.
    public var localOnly: Bool
    public var defaultLayout: ViewLayoutMode
    public var catalogCategory: CatalogCategory
    public var autoFillEnabled: Bool
    public var customCatalogConfig: CustomRESTCatalogConfig?
    public var showSummaryRibbon: Bool
    public var showItemCountInSummary: Bool
    public var summaryEntries: [CollectionSummaryEntry]
    public var summaryPinnedToBottom: Bool
    public var groupingMode: CollectionGroupingMode
    public var sortOrder: Int
    public var createdAt: Date
    public var updatedAt: Date
    public var shortcutsPolicy: CollectionShortcutsPolicy
    public var shortcutsAliasCode: String
    /// Optional user-specified singular noun for items in this collection (e.g. `"subscription"`, `"book"`, `"bottle"`). When `nil`, inferred automatically on-device.
    public var itemSingularName: String?
    /// Optional user-specified plural noun for items in this collection (e.g. `"subscriptions"`, `"books"`, `"bottles"`). When `nil`, inferred automatically on-device.
    public var itemPluralName: String?
    /// Persistent primary browsing layout (`List` vs `Gallery`), separated from analytical `Explore` views (`Table`, `Board`, `Charts`).
    public var browsingMode: CollectionBrowsingMode
    /// Per-collection card presentation style when viewing in `Gallery` (`Framed` footer default vs `Pill Overlay`).
    public var galleryCardStyle: GalleryCardStyle
    /// Controls which image or text snippet source is displayed on cards in List, Gallery, and Board views.
    public var cardPreviewMode: CollectionCardPreviewMode
    /// Specific `.image` field ID used when `cardPreviewMode == .specificImageField`.
    public var cardPreviewFieldID: UUID?

    public static func defaultShortcutsAliasCode(for id: UUID) -> String {
        "CUR-" + String(id.uuidString.prefix(4)).uppercased()
    }

    /// Smart on-device singular/plural item unit inferred from the collection's name, container kind, and catalog category (zero network calls).
    public var inferredItemUnit: (singular: String, plural: String) {
        CollectionUnitInflector.inferUnit(
            collectionName: name,
            containerKind: containerKind,
            catalogCategory: autoFillEnabled ? catalogCategory : nil
        )
    }

    /// True when the user has explicitly customized either the singular or plural item unit.
    public var hasCustomItemUnit: Bool {
        let s = itemSingularName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let p = itemPluralName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return !s.isEmpty || !p.isEmpty
    }

    /// Resolved singular item noun (e.g. `"subscription"`), honoring user overrides and falling back to on-device linguistic inference.
    public var resolvedItemSingular: String {
        let customSingular = itemSingularName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let customPlural = itemPluralName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !customSingular.isEmpty {
            return customSingular
        }
        if !customPlural.isEmpty {
            return CollectionUnitInflector.singularizePhrase(customPlural)
        }
        return inferredItemUnit.singular
    }

    /// Resolved plural item noun (e.g. `"subscriptions"`), honoring user overrides and falling back to on-device linguistic inference.
    public var resolvedItemPlural: String {
        let customSingular = itemSingularName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let customPlural = itemPluralName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !customPlural.isEmpty {
            return customPlural
        }
        if !customSingular.isEmpty {
            return CollectionUnitInflector.pluralizePhrase(customSingular)
        }
        return inferredItemUnit.plural
    }

    /// Title-cased singular item noun for headers, buttons, and axis titles (e.g. `"Subscription"`).
    public var resolvedItemSingularCapitalized: String {
        CollectionUnitInflector.displayCapitalized(resolvedItemSingular)
    }

    /// Title-cased plural item noun for headers, KPI pills, and axis titles (e.g. `"Subscriptions"`).
    public var resolvedItemPluralCapitalized: String {
        CollectionUnitInflector.displayCapitalized(resolvedItemPlural)
    }

    /// Formats a count with the collection's singular or plural item noun (e.g. `"1 subscription"`, `"6 subscriptions"`).
    public func formattedItemCount(_ count: Int, capitalized: Bool = false) -> String {
        let unit: String
        if count == 1 {
            unit = capitalized ? resolvedItemSingularCapitalized : resolvedItemSingular
        } else {
            unit = capitalized ? resolvedItemPluralCapitalized : resolvedItemPlural
        }
        return "\(count) \(unit)"
    }

    /// Protects locked and `localOnly` collections from iCloud Shortcuts by default unless `.requireBiometrics` was explicitly selected.
    public var effectiveShortcutsPolicy: CollectionShortcutsPolicy {
        if (isLocked || localOnly) && shortcutsPolicy == .allowed {
            return .disabled
        }
        return shortcutsPolicy
    }

    /// Returns the opaque `CUR-XXXX` alias when Blind Shortcut Aliases are enabled so iCloud-synced `.shortcut` plists never leak real collection names.
    public func shortcutsDisplayTitle(useBlindAlias: Bool = CurioPrivacyPolicy.shared.useBlindShortcutAliases) -> String {
        if useBlindAlias || (isLocked && effectiveShortcutsPolicy == .requireBiometrics) {
            return shortcutsAliasCode.isEmpty ? Self.defaultShortcutsAliasCode(for: id) : shortcutsAliasCode
        }
        return name
    }

    public init(
        id: UUID = UUID(),
        parentID: UUID? = nil,
        containerKind: CollectionContainerKind = .collection,
        name: String,
        subtitle: String = "",
        iconName: String = "folder",
        showsIcon: Bool = true,
        accentHex: String = "#0088FF",
        isLocked: Bool = false,
        localOnly: Bool = false,
        defaultLayout: ViewLayoutMode = .table,
        catalogCategory: CatalogCategory = .books,
        autoFillEnabled: Bool = true,
        customCatalogConfig: CustomRESTCatalogConfig? = nil,
        showSummaryRibbon: Bool = false,
        showItemCountInSummary: Bool = false,
        summaryEntries: [CollectionSummaryEntry] = [],
        summaryPinnedToBottom: Bool = false,
        groupingMode: CollectionGroupingMode = .dividers,
        sortOrder: Int = 0,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        shortcutsPolicy: CollectionShortcutsPolicy = .allowed,
        shortcutsAliasCode: String? = nil,
        itemSingularName: String? = nil,
        itemPluralName: String? = nil,
        browsingMode: CollectionBrowsingMode? = nil,
        galleryCardStyle: GalleryCardStyle = .framed,
        cardPreviewMode: CollectionCardPreviewMode = .automatic,
        cardPreviewFieldID: UUID? = nil
    ) {
        self.id = id
        self.parentID = parentID
        self.containerKind = containerKind
        self.name = name
        self.subtitle = subtitle
        self.iconName = iconName
        self.showsIcon = showsIcon
        self.accentHex = accentHex
        self.isLocked = isLocked
        self.localOnly = localOnly
        self.defaultLayout = defaultLayout
        self.catalogCategory = catalogCategory
        self.autoFillEnabled = autoFillEnabled
        self.customCatalogConfig = customCatalogConfig
        self.showSummaryRibbon = showSummaryRibbon
        self.showItemCountInSummary = showItemCountInSummary
        self.summaryEntries = summaryEntries
        self.summaryPinnedToBottom = summaryPinnedToBottom
        self.groupingMode = groupingMode
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.shortcutsPolicy = shortcutsPolicy
        let cleanedAlias = shortcutsAliasCode?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.shortcutsAliasCode = cleanedAlias.isEmpty ? Self.defaultShortcutsAliasCode(for: id) : cleanedAlias
        let cleanedSingular = itemSingularName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.itemSingularName = cleanedSingular.isEmpty ? nil : cleanedSingular
        let cleanedPlural = itemPluralName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.itemPluralName = cleanedPlural.isEmpty ? nil : cleanedPlural
        self.browsingMode = browsingMode ?? (containerKind == .webClips ? .gallery : .list)
        self.galleryCardStyle = galleryCardStyle
        self.cardPreviewMode = cardPreviewMode
        self.cardPreviewFieldID = cardPreviewFieldID
    }

    enum CodingKeys: String, CodingKey {
        case id, parentID, containerKind, name, subtitle, iconName, showsIcon, accentHex, isLocked, localOnly
        case defaultLayout, catalogCategory, autoFillEnabled, customCatalogConfig
        case showSummaryRibbon, showItemCountInSummary, summaryEntries, summaryPinnedToBottom, groupingMode
        case sortOrder, createdAt, updatedAt
        case shortcutsPolicy, shortcutsAliasCode
        case itemSingularName, itemPluralName
        case browsingMode, galleryCardStyle, cardPreviewMode, cardPreviewFieldID
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decodedID = try c.decode(UUID.self, forKey: .id)
        self.id = decodedID
        self.parentID = try c.decodeIfPresent(UUID.self, forKey: .parentID)
        let decodedContainerKind = try c.decodeIfPresent(CollectionContainerKind.self, forKey: .containerKind) ?? .collection
        self.containerKind = decodedContainerKind
        self.name = try c.decode(String.self, forKey: .name)
        self.subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle) ?? ""
        self.iconName = try c.decodeIfPresent(String.self, forKey: .iconName) ?? "folder"
        self.showsIcon = try c.decodeIfPresent(Bool.self, forKey: .showsIcon) ?? true
        self.accentHex = try c.decodeIfPresent(String.self, forKey: .accentHex) ?? "#0088FF"
        self.isLocked = try c.decodeIfPresent(Bool.self, forKey: .isLocked) ?? false
        self.localOnly = try c.decodeIfPresent(Bool.self, forKey: .localOnly) ?? false
        self.defaultLayout = try c.decodeIfPresent(ViewLayoutMode.self, forKey: .defaultLayout) ?? .table
        self.catalogCategory = try c.decodeIfPresent(CatalogCategory.self, forKey: .catalogCategory) ?? .books
        self.autoFillEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoFillEnabled) ?? true
        self.customCatalogConfig = try c.decodeIfPresent(CustomRESTCatalogConfig.self, forKey: .customCatalogConfig)
        self.showSummaryRibbon = try c.decodeIfPresent(Bool.self, forKey: .showSummaryRibbon) ?? false
        self.showItemCountInSummary = try c.decodeIfPresent(Bool.self, forKey: .showItemCountInSummary) ?? false
        self.summaryEntries = try c.decodeIfPresent([CollectionSummaryEntry].self, forKey: .summaryEntries) ?? []
        self.summaryPinnedToBottom = try c.decodeIfPresent(Bool.self, forKey: .summaryPinnedToBottom) ?? false
        self.groupingMode = try c.decodeIfPresent(CollectionGroupingMode.self, forKey: .groupingMode) ?? .dividers
        self.sortOrder = try c.decodeIfPresent(Int.self, forKey: .sortOrder) ?? 0
        self.createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        self.updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        self.shortcutsPolicy = try c.decodeIfPresent(CollectionShortcutsPolicy.self, forKey: .shortcutsPolicy) ?? .allowed
        let decodedAlias = try c.decodeIfPresent(String.self, forKey: .shortcutsAliasCode)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.shortcutsAliasCode = decodedAlias.isEmpty ? Self.defaultShortcutsAliasCode(for: decodedID) : decodedAlias
        let decodedSingular = try c.decodeIfPresent(String.self, forKey: .itemSingularName)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.itemSingularName = decodedSingular.isEmpty ? nil : decodedSingular
        let decodedPlural = try c.decodeIfPresent(String.self, forKey: .itemPluralName)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.itemPluralName = decodedPlural.isEmpty ? nil : decodedPlural
        self.browsingMode = try c.decodeIfPresent(CollectionBrowsingMode.self, forKey: .browsingMode)
            ?? (decodedContainerKind == .webClips ? .gallery : .list)
        self.galleryCardStyle = try c.decodeIfPresent(GalleryCardStyle.self, forKey: .galleryCardStyle) ?? .framed
        self.cardPreviewMode = try c.decodeIfPresent(CollectionCardPreviewMode.self, forKey: .cardPreviewMode) ?? .automatic
        self.cardPreviewFieldID = try c.decodeIfPresent(UUID.self, forKey: .cardPreviewFieldID)
    }
}

/// Pure on-device linguistic inflector (`NaturalLanguage` lemmatizer + deterministic morphology)
/// that derives singular and plural item nouns from collection names without any network calls.
public enum CollectionUnitInflector {
    private static let irregularSingularToPlural: [String: String] = [
        "person": "people",
        "child": "children",
        "man": "men",
        "woman": "women",
        "tooth": "teeth",
        "foot": "feet",
        "mouse": "mice",
        "knife": "knives",
        "leaf": "leaves",
        "shelf": "shelves",
        "life": "lives",
        "wolf": "wolves",
        "half": "halves",
        "loaf": "loaves",
        "index": "indices",
        "matrix": "matrices",
        "vertex": "vertices",
        "criterion": "criteria",
        "phenomenon": "phenomena",
        "lens": "lenses",
        "bus": "buses",
        "alias": "aliases",
        "status": "statuses",
        "canvas": "canvases",
        "atlas": "atlases",
        "quiz": "quizzes",
        "hero": "heroes",
        "potato": "potatoes",
        "tomato": "tomatoes",
        "series": "series",
        "species": "species",
        "aircraft": "aircraft"
    ]

    private static let irregularPluralToSingular: [String: String] = {
        var map: [String: String] = [:]
        for (sing, plur) in irregularSingularToPlural {
            map[plur] = sing
        }
        map["indexes"] = "index"
        map["matrices"] = "matrix"
        return map
    }()

    private static let uncountableNouns: Set<String> = [
        "gear", "equipment", "inventory", "software", "hardware", "furniture",
        "jewelry", "luggage", "apparel", "clothing", "tech", "media", "music",
        "art", "data", "stuff", "research", "merch", "memorabilia", "stationery",
        "produce", "cash", "money", "realestate", "information", "work",
        "stress", "verification", "audit", "overview", "dashboard", "inbox",
        "backlog", "setup", "admin", "compliance", "security", "analytics", "telemetry"
    ]

    private static let leadingStopWords: Set<String> = [
        "my", "our", "the", "all", "personal", "private", "shared", "family",
        "home", "work", "office", "favorite", "favourite", "saved", "active", "new"
    ]

    private static let trailingContainerWords: Set<String> = [
        "collection", "collections", "database", "db", "tracker", "catalog",
        "catalogue", "log", "logs", "list", "lists", "archive", "archives",
        "directory", "registry", "manager", "hub", "organizer", "ledger",
        "portfolio", "tracker", "stack", "index", "guide"
    ]

    private static let domainContainerFallbacks: [String: (singular: String, plural: String)] = [
        "library": ("book", "books"),
        "bookshelf": ("book", "books"),
        "reading": ("book", "books"),
        "cellar": ("bottle", "bottles"),
        "watchlist": ("title", "titles"),
        "wishlist": ("item", "items"),
        "cinema": ("movie", "movies"),
        "filmography": ("film", "films"),
        "discography": ("album", "albums"),
        "vinyl": ("record", "records"),
        "vinyls": ("record", "records"),
        "vault": ("entry", "entries"),
        "wardrobe": ("piece", "pieces"),
        "closet": ("piece", "pieces"),
        "pantry": ("ingredient", "ingredients")
    ]

    public static func inferUnit(
        collectionName: String,
        containerKind: CollectionContainerKind = .collection,
        catalogCategory: CatalogCategory? = nil
    ) -> (singular: String, plural: String) {
        if containerKind.isNoteContainer {
            return ("note", "notes")
        }

        let trimmed = collectionName.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowerFull = trimmed.lowercased()
        if trimmed.isEmpty
            || lowerFull == "untitled"
            || lowerFull == "untitled collection"
            || lowerFull == "new collection"
            || lowerFull == "collection"
            || lowerFull == "general" {
            return ("document", "documents")
        }

        // Take the primary clause before conjunctions/separators (e.g. "Subscriptions & Bills" -> "Subscriptions").
        let primaryClause = extractPrimaryClause(from: trimmed)
        var tokens = primaryClause
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }

        while let first = tokens.first, tokens.count > 1, leadingStopWords.contains(first) {
            tokens.removeFirst()
        }

        // Check domain-specific last word before stripping container suffixes (e.g. "Personal Library" -> book, "Wine Cellar" -> bottle).
        if let last = tokens.last, let mapped = domainContainerFallbacks[last] {
            if tokens.count == 1 || leadingStopWords.contains(tokens[0]) || last == "library" || last == "bookshelf" || last == "cellar" || last == "vault" || last == "watchlist" || last == "wishlist" || last == "vinyl" || last == "vinyls" {
                return mapped
            }
        }

        while let last = tokens.last, tokens.count > 1, trailingContainerWords.contains(last) {
            tokens.removeLast()
        }

        guard let headWord = tokens.last else {
            return fallbackForCategory(catalogCategory) ?? ("document", "documents")
        }

        if let mapped = domainContainerFallbacks[headWord] {
            return mapped
        }

        if trailingContainerWords.contains(headWord) || leadingStopWords.contains(headWord) {
            return fallbackForCategory(catalogCategory) ?? ("item", "items")
        }

        if uncountableNouns.contains(headWord) {
            if headWord == "music", catalogCategory == .musicAndVinyl {
                return ("album", "albums")
            }
            return ("item", "items")
        }

        let singular = singularizeWord(headWord)
        if uncountableNouns.contains(singular) {
            return ("item", "items")
        }
        let plural = pluralizeWord(singular)
        return (singular, plural)
    }

    public static func singularizePhrase(_ phrase: String) -> String {
        let trimmed = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "document" }
        var parts = trimmed.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard let last = parts.last else { return trimmed }
        parts[parts.count - 1] = matchCasing(of: last, with: singularizeWord(last.lowercased()))
        return parts.joined(separator: " ")
    }

    public static func pluralizePhrase(_ phrase: String) -> String {
        let trimmed = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "documents" }
        var parts = trimmed.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard let last = parts.last else { return trimmed }
        parts[parts.count - 1] = matchCasing(of: last, with: pluralizeWord(last.lowercased()))
        return parts.joined(separator: " ")
    }

    public static func displayCapitalized(_ phrase: String) -> String {
        let trimmed = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Documents" }
        // Preserve intentional uppercase acronyms (e.g. "API", "LP", "PC") while capitalizing lowercase words.
        return trimmed
            .split(separator: " ", omittingEmptySubsequences: true)
            .map { word -> String in
                let str = String(word)
                if str.uppercased() == str && str.count > 1 {
                    return str
                }
                return str.prefix(1).uppercased() + str.dropFirst()
            }
            .joined(separator: " ")
    }

    public static func singularizeWord(_ lowerWord: String) -> String {
        let w = lowerWord.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard w.count > 1 else { return w }

        if let irreg = irregularPluralToSingular[w] {
            return irreg
        }
        if irregularSingularToPlural[w] != nil {
            return w
        }
        if w.hasSuffix("ss") || w.hasSuffix("us") || w.hasSuffix("is") {
            return w
        }

        let vowels: Set<Character> = ["a", "e", "i", "o", "u"]
        if w.hasSuffix("ies"), w.count > 4,
           !w.hasSuffix("movies"), !w.hasSuffix("cookies"), !w.hasSuffix("brownies"), !w.hasSuffix("rookies"), !w.hasSuffix("hoodies") {
            let chars = Array(w)
            let beforeIES = chars[chars.count - 4]
            if !vowels.contains(beforeIES) {
                return String(w.dropLast(3)) + "y"
            }
        }

        for esSuffix in ["ches", "shes", "xes", "zes", "sses"] where w.hasSuffix(esSuffix) && w.count > esSuffix.count + 1 {
            return String(w.dropLast(2))
        }

        if w.hasSuffix("ses"), w.count > 4 {
            // Words like "licenses", "courses", "houses", "expenses", "leases", "cases", "releases" end in silent 'e' in singular;
            // words like "buses", "gases", "lenses", "viruses", "bonuses" drop "-es".
            let dropOne = String(w.dropLast(1)) // e.g. "expense", "license", "course", "release"
            let dropTwo = String(w.dropLast(2)) // e.g. "bus", "gas", "lens", "bonus"
            if dropTwo.hasSuffix("us") || dropTwo.hasSuffix("is") || dropTwo == "gas" {
                return dropTwo
            }
            #if canImport(NaturalLanguage)
            if let lemma = nlLemma(for: w), (lemma == dropOne || lemma == dropTwo) {
                return lemma
            }
            #endif
            return dropOne
        }

        #if canImport(NaturalLanguage)
        if w.hasSuffix("s"), let lemma = nlLemma(for: w), !lemma.isEmpty, lemma.count >= 2, lemma != w {
            return lemma
        }
        #endif

        if w.hasSuffix("s"), w.count > 2 {
            return String(w.dropLast(1))
        }
        return w
    }

    public static func pluralizeWord(_ lowerSingular: String) -> String {
        let w = lowerSingular.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !w.isEmpty else { return "documents" }

        if let irreg = irregularSingularToPlural[w] {
            return irreg
        }
        if irregularPluralToSingular[w] != nil {
            return w
        }

        let vowels: Set<Character> = ["a", "e", "i", "o", "u"]
        if w.hasSuffix("y"), w.count > 2 {
            let chars = Array(w)
            let beforeY = chars[chars.count - 2]
            if !vowels.contains(beforeY) {
                return String(w.dropLast(1)) + "ies"
            }
        }

        if w.hasSuffix("s") || w.hasSuffix("x") || w.hasSuffix("z") || w.hasSuffix("ch") || w.hasSuffix("sh") {
            return w + "es"
        }

        return w + "s"
    }

    private static func extractPrimaryClause(from raw: String) -> String {
        let separators = [" & ", " / ", " • ", " · ", " — ", " – ", " - ", ": ", " | ", " and "]
        var current = raw
        for sep in separators {
            if let range = current.range(of: sep, options: [.caseInsensitive]) {
                let prefix = String(current[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !prefix.isEmpty {
                    current = prefix
                }
            }
        }
        if current.contains("&") {
            let parts = current.split(separator: "&").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            if let first = parts.first, !first.isEmpty {
                current = first
            }
        }
        return current
    }

    private static func fallbackForCategory(_ category: CatalogCategory?) -> (singular: String, plural: String)? {
        guard let category else { return nil }
        switch category {
        case .books: return ("book", "books")
        case .moviesAndTV: return ("title", "titles")
        case .musicAndVinyl: return ("album", "albums")
        case .videoGames: return ("game", "games")
        case .generalWiki, .customREST: return nil
        }
    }

    private static func matchCasing(of original: String, with transformedLower: String) -> String {
        guard !original.isEmpty else { return transformedLower }
        if original.uppercased() == original && original.count > 1 {
            return transformedLower.uppercased()
        }
        if original.first?.isUppercase == true {
            return transformedLower.prefix(1).uppercased() + transformedLower.dropFirst()
        }
        return transformedLower
    }

    #if canImport(NaturalLanguage)
    private static func nlLemma(for word: String) -> String? {
        // Phrase context ("many <word>") ensures NLTagger treats ambiguous noun/verb tokens (like "watches", "releases", "accounts") as plural nouns.
        let context = "many \(word)"
        let tagger = NLTagger(tagSchemes: [.lemma])
        tagger.string = context
        let wordStart = context.index(context.startIndex, offsetBy: 5)
        let (tag, _) = tagger.tag(at: wordStart, unit: .word, scheme: .lemma)
        return tag?.rawValue.lowercased()
    }
    #endif
}

/// Primary collection browsing layout (`List` vs `Gallery`), separated from analytical Explore views.
public enum CollectionBrowsingMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case list
    case gallery

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .list: return "List"
        case .gallery: return "Gallery"
        }
    }

    public var symbolName: String {
        switch self {
        case .list: return "list.bullet"
        case .gallery: return "square.grid.2x2"
        }
    }

    public var opposite: CollectionBrowsingMode {
        self == .list ? .gallery : .list
    }
}

/// Controls what image, map, or text preview appears on collection cards across List, Gallery, and Board views.
public enum CollectionCardPreviewMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case automatic
    case documentCover
    case specificImageField
    case mapPreview
    case contentPreview

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .automatic: return "Automatic"
        case .documentCover: return "Document Cover"
        case .specificImageField: return "Image Field"
        case .mapPreview: return "Map"
        case .contentPreview: return "Content / Text Preview"
        }
    }

    public var symbolName: String {
        switch self {
        case .automatic: return "sparkles.rectangle.stack"
        case .documentCover: return "rectangle.topthird.inset.filled"
        case .specificImageField: return "photo"
        case .mapPreview: return "map"
        case .contentPreview: return "text.alignleft"
        }
    }
}

/// Visual card face style used when viewing a collection or Pinned items in `Gallery` mode.
public enum GalleryCardStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case framed
    case pillOverlay

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .framed: return "Framed"
        case .pillOverlay: return "Pill Overlay"
        }
    }

    public var subtitle: String {
        switch self {
        case .framed:
            return "Padded 4:3 image stage with a clean segregated footer below."
        case .pillOverlay:
            return "Full padded card image with a WCAG contrast-checked title pill."
        }
    }

    public var symbolName: String {
        switch self {
        case .framed: return "rectangle.topthird.inset.filled"
        case .pillOverlay: return "rectangle.bottomthird.inset.filled"
        }
    }
}

/// Layout mode for the Pinned view.
public enum PinnedLayoutMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case masonry
    case list

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .masonry: return "Cards"
        case .list: return "List"
        }
    }

    public var symbolName: String {
        switch self {
        case .masonry: return "rectangle.grid.2x2"
        case .list: return "list.bullet"
        }
    }
}

/// Explorer layout mode (`Table`, `Gallery`, `Board`, `Calendar`, `Charts`).
public enum ViewLayoutMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case table
    case grid
    case kanban
    case calendar
    case charts

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .table: return "Table"
        case .grid: return "Gallery"
        case .kanban: return "Board"
        case .calendar: return "Calendar"
        case .charts: return "Charts"
        }
    }

    public var symbolName: String {
        switch self {
        case .table: return "tablecells"
        case .grid: return "square.grid.2x2"
        case .kanban: return "rectangle.split.3x1"
        case .calendar: return "calendar"
        case .charts: return "chart.bar.xaxis"
        }
    }
}

public enum FilterOperator: String, Codable, CaseIterable, Sendable, Identifiable {
    case contains
    case equals
    case notEquals
    case greaterThan
    case lessThan
    case isTrue
    case isFalse
    case isEmpty
    case isNotEmpty

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .contains: return "contains"
        case .equals: return "equals"
        case .notEquals: return "is not"
        case .greaterThan: return ">"
        case .lessThan: return "<"
        case .isTrue: return "is checked"
        case .isFalse: return "is unchecked"
        case .isEmpty: return "is empty"
        case .isNotEmpty: return "is not empty"
        }
    }

    public var requiresQueryOperand: Bool {
        switch self {
        case .isTrue, .isFalse, .isEmpty, .isNotEmpty:
            return false
        default:
            return true
        }
    }
}

public struct FilterRule: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var fieldID: UUID
    public var op: FilterOperator
    public var operand: String

    public init(id: UUID = UUID(), fieldID: UUID, op: FilterOperator = .contains, operand: String = "") {
        self.id = id
        self.fieldID = fieldID
        self.op = op
        self.operand = operand
    }
}

/// Saved Smart View attached to a collection (`Views` in Collections Database).
public struct SavedViewDefinition: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var collectionID: UUID
    public var name: String
    public var iconName: String
    public var layout: ViewLayoutMode
    public var kanbanFieldID: UUID?
    public var sortFieldID: UUID?
    public var sortAscending: Bool
    public var matchAllFilters: Bool
    public var filters: [FilterRule]

    public init(
        id: UUID = UUID(),
        collectionID: UUID,
        name: String,
        iconName: String = "eye",
        layout: ViewLayoutMode = .table,
        kanbanFieldID: UUID? = nil,
        sortFieldID: UUID? = nil,
        sortAscending: Bool = true,
        matchAllFilters: Bool = true,
        filters: [FilterRule] = []
    ) {
        self.id = id
        self.collectionID = collectionID
        self.name = name
        self.iconName = iconName
        self.layout = layout
        self.kanbanFieldID = kanbanFieldID
        self.sortFieldID = sortFieldID
        self.sortAscending = sortAscending
        self.matchAllFilters = matchAllFilters
        self.filters = filters
    }
}

/// Controls whether a Note's optional cover banner renders as a tall hero stage (`large`) or a compact strip (`small`) inside the Note canvas.
public enum NoteCoverDisplaySize: String, Codable, Hashable, Sendable, CaseIterable, Identifiable {
    case large
    case small

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .large: return "Large Cover"
        case .small: return "Small Cover"
        }
    }

    public var shortTitle: String {
        switch self {
        case .large: return "Large"
        case .small: return "Small"
        }
    }

    public var symbolName: String {
        switch self {
        case .large: return "rectangle.expand.vertical"
        case .small: return "rectangle.compress.vertical"
        }
    }
}

/// Document record hydrated from normalized SQLite `documents`, `document_values`, and `document_links` tables.
public struct DocumentRecord: Codable, Hashable, Sendable, Identifiable {
    /// Deterministic AAD UUID used when sealing `coverBanner` inside locked collections.
    public static let coverBannerEncryptionContextID = UUID(uuidString: "00000000-0000-4000-8000-00000000C07E")!
    /// Deterministic AAD UUID used when sealing presentation metadata (`coverBanner` + card layout columns + `pageBodyMarkdown`) inside locked collections (`SEC-20`).
    public static let presentationEncryptionContextID = UUID(uuidString: "00000000-0000-4000-8000-00000000C07F")!
    /// Synthetic per-field HLC tracking UUID for the unified Rich Markdown & Checklist Page Body (`Item 3A`).
    public static let pageBodyFieldID = UUID(uuidString: "00000000-0000-4000-8000-00000000B0D1")!

    public static let maxPinnedDocuments: Int = Int.max

    public var id: UUID
    public var shortID: String
    public var collectionID: UUID
    public var isFavorite: Bool
    public var createdAt: Date
    public var updatedAt: Date
    public var coverBanner: MediaReference?
    public var coverDisplaySize: NoteCoverDisplaySize?
    public var cardStyle: GalleryCardStyle?
    public var cardPreviewMode: CollectionCardPreviewMode?
    public var cardPreviewFieldID: UUID?
    /// Optional Notion/Craft-style rich Markdown & interactive Checklist body attached to any collection item (`Item 3A`).
    public var pageBodyMarkdown: String?
    public var values: [UUID: FieldValue]

    public init(
        id: UUID = UUID(),
        shortID: String? = nil,
        collectionID: UUID,
        isFavorite: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        coverBanner: MediaReference? = nil,
        coverDisplaySize: NoteCoverDisplaySize? = nil,
        cardStyle: GalleryCardStyle? = nil,
        cardPreviewMode: CollectionCardPreviewMode? = nil,
        cardPreviewFieldID: UUID? = nil,
        pageBodyMarkdown: String? = nil,
        values: [UUID: FieldValue] = [:]
    ) {
        self.id = id
        self.shortID = shortID ?? Self.makeShortID(from: id)
        self.collectionID = collectionID
        self.isFavorite = isFavorite
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.coverBanner = coverBanner
        self.coverDisplaySize = coverDisplaySize
        self.cardStyle = cardStyle
        self.cardPreviewMode = cardPreviewMode
        self.cardPreviewFieldID = cardPreviewFieldID
        self.pageBodyMarkdown = Self.cleanPageBody(pageBodyMarkdown)
        self.values = values
    }

    public static func cleanPageBody(_ raw: String?) -> String? {
        guard let raw else { return nil }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : raw
    }

    /// Returns `pageBodyMarkdown` only when it contains non-whitespace content, or `nil` when empty.
    public var normalizedPageBodyMarkdown: String? {
        Self.cleanPageBody(pageBodyMarkdown)
    }

    public var hasPageBody: Bool {
        normalizedPageBodyMarkdown != nil
    }

    public var pageBodyString: String {
        get { pageBodyMarkdown ?? "" }
        set { pageBodyMarkdown = Self.cleanPageBody(newValue) }
    }

    enum CodingKeys: String, CodingKey {
        case id, shortID, collectionID, isFavorite, createdAt, updatedAt, coverBanner, coverDisplaySize
        case cardStyle, cardPreviewMode, cardPreviewFieldID, pageBodyMarkdown, values
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decodedID = try c.decode(UUID.self, forKey: .id)
        self.id = decodedID
        self.shortID = try c.decodeIfPresent(String.self, forKey: .shortID) ?? Self.makeShortID(from: decodedID)
        self.collectionID = try c.decode(UUID.self, forKey: .collectionID)
        self.isFavorite = try c.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        self.createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        self.updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        self.coverBanner = try c.decodeIfPresent(MediaReference.self, forKey: .coverBanner)
        self.coverDisplaySize = try c.decodeIfPresent(NoteCoverDisplaySize.self, forKey: .coverDisplaySize)
        self.cardStyle = try c.decodeIfPresent(GalleryCardStyle.self, forKey: .cardStyle)
        self.cardPreviewMode = try c.decodeIfPresent(CollectionCardPreviewMode.self, forKey: .cardPreviewMode)
        self.cardPreviewFieldID = try c.decodeIfPresent(UUID.self, forKey: .cardPreviewFieldID)
        self.pageBodyMarkdown = Self.cleanPageBody(try c.decodeIfPresent(String.self, forKey: .pageBodyMarkdown))
        self.values = try c.decodeIfPresent([UUID: FieldValue].self, forKey: .values) ?? [:]
    }

    private static let shortIDAlphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    /// Deterministic 6-character alphanumeric Short ID (e.g. `UQO6FR`) derived uniformly from `SHA-256(UUID)` (30 bits of entropy).
    public static func makeShortID(from uuid: UUID) -> String {
        let rawBytes = withUnsafeBytes(of: uuid.uuid) { Data($0) }
        let digest = Array(SHA256.hash(data: rawBytes))
        var chars: [Character] = []
        chars.reserveCapacity(6)
        for i in 0..<6 {
            let idx = Int(digest[i]) % shortIDAlphabet.count
            chars.append(shortIDAlphabet[idx])
        }
        return String(chars)
    }

    /// Generates a fresh random 6-character Short ID (`New Short ID` action).
    public static func generateRandomShortID() -> String {
        String((0..<6).map { _ in shortIDAlphabet.randomElement()! })
    }

    public func primaryTitle(fields: [FieldDefinition]) -> String {
        let titleFields = fields.filter(\.isPrimaryTitle)
        if !titleFields.isEmpty {
            let joined = titleFields
                .map { values[$0.id]?.formatted(for: $0).trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            if !joined.isEmpty { return joined }
        }
        if let firstText = fields.first(where: { $0.kind == .text }) {
            let val = values[firstText.id]?.stringValue.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !val.isEmpty { return val }
        }
        return "Untitled (\(shortID))"
    }

    public func subtitle(fields: [FieldDefinition]) -> String {
        if let subField = fields.first(where: \.isSubtitle) {
            return values[subField.id]?.formatted(for: subField) ?? ""
        }
        return ""
    }

    public func coverMedia(fields: [FieldDefinition]) -> MediaReference? {
        if let coverField = fields.first(where: \.isCoverImage) ?? fields.first(where: { $0.kind == .image }),
           case .media(let ref) = values[coverField.id] {
            return ref
        }
        if let coverBanner {
            return coverBanner
        }
        return nil
    }

    /// Resolves the Notion-style top banner image for Document Detail.
    /// Regular `.image` fields NEVER become full-width document banners unless `showAsDocumentBanner == true`.
    public func resolvedDocumentBannerMedia(fields: [FieldDefinition]) -> (media: MediaReference, sourceField: FieldDefinition?)? {
        if let coverBanner {
            return (coverBanner, nil)
        }
        if let bannerField = fields.first(where: { $0.kind == .image && $0.configuration.showAsDocumentBanner }),
           case .media(let ref) = values[bannerField.id] {
            return (ref, bannerField)
        }
        return nil
    }

    /// Resolves the Gallery card face style for this document, preferring the document's own `cardStyle`.
    public func resolvedGalleryCardStyle(in collection: CollectionSchema) -> GalleryCardStyle {
        cardStyle ?? collection.galleryCardStyle
    }

    /// Resolves the card preview image for List, Gallery, and Board views honoring per-document `cardPreviewMode` (falling back to collection default).
    public func resolvedCardPreviewMedia(in collection: CollectionSchema, fields: [FieldDefinition]) -> MediaReference? {
        let effectiveMode = cardPreviewMode ?? collection.cardPreviewMode
        if collection.containerKind.isNoteContainer {
            return (effectiveMode == .contentPreview) ? nil : coverBanner
        }
        let effectiveFieldID: UUID? = (cardPreviewMode != nil) ? cardPreviewFieldID : (cardPreviewFieldID ?? collection.cardPreviewFieldID)

        switch effectiveMode {
        case .contentPreview, .mapPreview:
            return nil
        case .documentCover:
            if let coverBanner { return coverBanner }
            if let bannerField = fields.first(where: { $0.kind == .image && $0.configuration.showAsDocumentBanner }),
               case .media(let ref) = values[bannerField.id] {
                return ref
            }
            return nil
        case .specificImageField:
            if let targetID = effectiveFieldID,
               let field = fields.first(where: { $0.id == targetID }),
               case .media(let ref) = values[field.id] {
                return ref
            }
            return nil
        case .automatic:
            if let targetID = effectiveFieldID,
               let field = fields.first(where: { $0.id == targetID }),
               case .media(let ref) = values[field.id] {
                return ref
            }
            if let preferred = fields.first(where: \.isCoverImage),
               case .media(let ref) = values[preferred.id] {
                return ref
            }
            if let coverBanner {
                return coverBanner
            }
            if let anyImg = fields.first(where: { $0.kind == .image }),
               case .media(let ref) = values[anyImg.id] {
                return ref
            }
            if let groupImg = fields.first(where: { $0.kind == .group && $0.configuration.groupItemKind == .image }) {
                for item in groupImg.normalizedGroupItems(from: values[groupImg.id]) {
                    if case .media(let ref) = item { return ref }
                }
            }
            return nil
        }
    }

    /// Resolves a map/address card preview value when `cardPreviewMode == .mapPreview`,
    /// or automatically when `cardPreviewMode == .automatic` and the document has no image preview.
    public func resolvedCardPreviewAddress(in collection: CollectionSchema, fields: [FieldDefinition]) -> AddressFieldValue? {
        let effectiveMode = cardPreviewMode ?? collection.cardPreviewMode
        let effectiveFieldID: UUID? = (cardPreviewMode != nil) ? cardPreviewFieldID : (cardPreviewFieldID ?? collection.cardPreviewFieldID)

        func firstNonEmptyAddress(in candidateFields: [FieldDefinition]) -> AddressFieldValue? {
            for field in candidateFields {
                if field.kind == .address {
                    let addr = AddressFieldValue.from(values[field.id])
                    if !addr.isEmpty { return addr }
                } else if field.kind == .group, field.configuration.groupItemKind == .address {
                    for item in field.normalizedGroupItems(from: values[field.id]) {
                        let addr = AddressFieldValue.from(item)
                        if !addr.isEmpty { return addr }
                    }
                }
            }
            return nil
        }

        switch effectiveMode {
        case .mapPreview:
            if let targetID = effectiveFieldID,
               let field = fields.first(where: { $0.id == targetID }),
               let chosen = firstNonEmptyAddress(in: [field]) {
                return chosen
            }
            return firstNonEmptyAddress(in: fields)
        case .automatic:
            guard resolvedCardPreviewMedia(in: collection, fields: fields) == nil else {
                return nil
            }
            return firstNonEmptyAddress(in: fields)
        case .documentCover, .specificImageField, .contentPreview:
            return nil
        }
    }
}

/// Content-addressed media payload bundled inside `.curioarchive` backups so photos and cover art restore losslessly across devices.
public struct BundledArchiveMediaAsset: Codable, Hashable, Sendable {
    public var reference: MediaReference
    public var originalBase64: String?
    public var thumbnailBase64: String?

    public init(
        reference: MediaReference,
        originalBase64: String? = nil,
        thumbnailBase64: String? = nil
    ) {
        self.reference = reference
        self.originalBase64 = originalBase64
        self.thumbnailBase64 = thumbnailBase64
    }
}

/// Portable lossless archive format (`.curiojson` / `.curioarchive`) preserving collections, sub-collections, lists, fields, docs, media, and cross-links.
public struct CurioWorkspaceArchive: Codable, Sendable {
    public var formatVersion: Int
    public var exportedAt: Date
    public var collections: [CollectionSchema]
    public var picklists: [PicklistDefinition]
    public var fields: [FieldDefinition]
    public var savedViews: [SavedViewDefinition]
    public var documents: [DocumentRecord]
    /// Present ONLY inside PBKDF2 + AES-256-GCM encrypted `.curioarchive` payloads so locked vaults and `"curio.vault.hkdf.v2"` secrets restore onto fresh devices.
    public var vaultKeyMaterialBase64: String?
    /// Content-addressed `MediaVault` images bundled inside `.curioarchive` encrypted backups.
    public var mediaAssets: [BundledArchiveMediaAsset]?

    public init(
        formatVersion: Int = 3,
        exportedAt: Date = Date(),
        collections: [CollectionSchema],
        picklists: [PicklistDefinition],
        fields: [FieldDefinition],
        savedViews: [SavedViewDefinition],
        documents: [DocumentRecord],
        vaultKeyMaterialBase64: String? = nil,
        mediaAssets: [BundledArchiveMediaAsset]? = nil
    ) {
        self.formatVersion = formatVersion
        self.exportedAt = exportedAt
        self.collections = collections
        self.picklists = picklists
        self.fields = fields
        self.savedViews = savedViews
        self.documents = documents
        self.vaultKeyMaterialBase64 = vaultKeyMaterialBase64
        self.mediaAssets = mediaAssets
    }
}
