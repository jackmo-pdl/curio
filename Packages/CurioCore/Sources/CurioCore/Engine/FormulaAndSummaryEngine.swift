import Foundation

/// Read-only context supplied to `FormulaAndSummaryEngine` so formulas can traverse cross-document references
/// and inverse relationships without triggering `eval()` or N+1 SQLite locks.
public enum FormulaAndSummaryEngine {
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
            let evaluatedValues = documents.map { evaluateField(field, for: $0, in: context, depth: depth) }
            let isCurrencyMode: Bool = {
                if field.kind == .currency { return true }
                if let code = field.configuration.currencyCode, !code.isEmpty { return true }
                return evaluatedValues.contains {
                    if case .currency = $0 { return true }
                    return false
                }
            }()

            if isCurrencyMode {
                let decs = evaluatedValues.compactMap(\.decimalValue)
                guard !decs.isEmpty else { return .currency(.zero) }
                let decResult: Decimal
                switch function {
                case .sum:
                    decResult = decs.reduce(.zero, +)
                case .average:
                    decResult = decs.reduce(.zero, +) / Decimal(decs.count)
                case .minimum:
                    decResult = decs.min() ?? .zero
                case .maximum:
                    decResult = decs.max() ?? .zero
                default:
                    decResult = .zero
                }
                guard !decResult.isNaN else { return .empty }
                return .currency(decResult)
            }

            let nums = evaluatedValues.compactMap { val -> Double? in
                guard let n = val.numericValue, n.isFinite else { return nil }
                return n
            }
            guard !nums.isEmpty else { return .decimal(0) }
            let result: Double
            switch function {
            case .sum:
                result = nums.reduce(0, +)
            case .average:
                result = nums.reduce(0, +) / Double(nums.count)
            case .minimum:
                result = nums.min() ?? 0
            case .maximum:
                result = nums.max() ?? 0
            default:
                result = 0
            }
            guard result.isFinite else { return .empty }
            return .decimal(result)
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

        // Only clone `fieldsByCollection` / `documentsByID` when evaluating an unsaved draft or missing schema,
        // avoiding O(N) Copy-on-Write dictionary copies on every saved-document visibility check.
        let needsFieldsOverride = (context.fieldsByCollection[document.collectionID]?.isEmpty ?? true)
        let needsDocOverride = (context.documentsByID[document.id] != document)
        let effectiveContext: FormulaEvaluationContext
        if needsFieldsOverride || needsDocOverride {
            var fieldsMap = context.fieldsByCollection
            if needsFieldsOverride {
                fieldsMap[document.collectionID] = collectionFields
            }
            var docsMap = context.documentsByID
            if needsDocOverride {
                docsMap[document.id] = document
            }
            effectiveContext = FormulaEvaluationContext(
                fieldsByCollection: fieldsMap,
                documentsByID: docsMap,
                inverseLinksIndex: context.inverseLinksIndex
            )
        } else {
            effectiveContext = context
        }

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
        case .currency(let dec):
            return dec != .zero && !dec.isNaN
        case .timeInterval(let sec):
            return sec != 0
        case .text(let s), .select(let s), .color(let s):
            let lower = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return !lower.isEmpty && lower != "false" && lower != "no" && lower != "0" && lower != "#err" && lower != "#cycle"
        case .address(let addr):
            return !addr.isEmpty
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

    private static func stripNonNumericCharacters(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.utf8.count)
        for scalar in s.unicodeScalars {
            let v = scalar.value
            if (v >= 48 && v <= 57) || v == 46 || v == 45 {
                out.unicodeScalars.append(scalar)
            }
        }
        return out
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

        let isLinkField = sourceField.kind == .documentReference
            || sourceField.kind == .documents
            || sourceField.kind == .inverseRelationship
            || (sourceField.kind == .group && sourceField.configuration.groupItemKind == .documentReference)

        var _cachedIsSourceEmpty: Bool?
        func isSourceEmpty() -> Bool {
            if let cached = _cachedIsSourceEmpty { return cached }
            let empty = isLinkField
                ? resolveLinkedDocuments(for: sourceField, on: document, in: context).isEmpty
                : rawValue.isEmpty
            _cachedIsSourceEmpty = empty
            return empty
        }

        var _cachedRenderedString: String?
        func renderedString() -> String {
            if let cached = _cachedRenderedString { return cached }
            let resolved: String
            if isLinkField {
                let linked = resolveLinkedDocuments(for: sourceField, on: document, in: context)
                resolved = linked.map { targetDoc in
                    let tf = context.fieldsByCollection[targetDoc.collectionID] ?? []
                    return targetDoc.primaryTitle(fields: tf)
                }.joined(separator: ", ")
            } else {
                let fmt = rawValue.formatted(for: sourceField)
                resolved = fmt.isEmpty ? rawValue.stringValue : fmt
            }
            _cachedRenderedString = resolved
            return resolved
        }

        switch clause.op {
        case .isEmpty:
            return isSourceEmpty()

        case .isNotEmpty:
            return !isSourceEmpty()

        case .isTrue:
            if case .boolean(let b) = rawValue { return b }
            return (rawValue.numericValue ?? 0) != 0

        case .isFalse:
            if case .boolean(let b) = rawValue { return !b }
            return isSourceEmpty() || (rawValue.numericValue ?? 0) == 0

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
                hasMatch = !target.isEmpty && renderedString().localizedCaseInsensitiveContains(target)
            }
            return clause.op == .includesOption ? hasMatch : !hasMatch

        case .equals, .notEquals:
            let isEqual: Bool
            if target.isEmpty && isSourceEmpty() {
                isEqual = true
            } else if case .select(let opt) = rawValue {
                isEqual = opt.caseInsensitiveCompare(target) == .orderedSame
            } else if case .multiSelect(let opts) = rawValue {
                isEqual = opts.count == 1 && opts[0].caseInsensitiveCompare(target) == .orderedSame
            } else if !target.isEmpty,
                      let lhsNum = rawValue.numericValue,
                      let rhsNum = Double(stripNonNumericCharacters(target)) {
                isEqual = abs(lhsNum - rhsNum) < 1e-9
            } else {
                isEqual = renderedString().caseInsensitiveCompare(target) == .orderedSame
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
                found = renderedString().localizedCaseInsensitiveContains(target)
                    || rawValue.stringValue.localizedCaseInsensitiveContains(target)
            }
            return clause.op == .contains ? found : !found

        case .startsWith:
            guard !target.isEmpty else { return false }
            let lowerTarget = target.lowercased()
            return renderedString().lowercased().hasPrefix(lowerTarget)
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
            let cleanNumericTarget = stripNonNumericCharacters(target)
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
            let ast = try parsedAST(for: expression)
            let val = evalAST(ast, on: document, in: context, depth: depth)
            return val.toFieldValue()
        } catch {
            return .text("#ERR")
        }
    }

    private final class ParsedASTCache: @unchecked Sendable {
        private let lock = NSLock()
        private var entries: [String: Result<ASTNode, Error>] = [:]
        private let maxEntries: Int

        init(maxEntries: Int = 512) {
            self.maxEntries = maxEntries
        }

        func resolve(_ expression: String, builder: () throws -> ASTNode) throws -> ASTNode {
            if let cached = lock.withLock({ entries[expression] }) {
                return try cached.get()
            }
            let built = Result { try builder() }
            lock.withLock {
                if entries.count >= maxEntries {
                    entries.removeAll(keepingCapacity: true)
                }
                entries[expression] = built
            }
            return try built.get()
        }
    }

    private static let astCache = ParsedASTCache(maxEntries: 512)

    private static func parsedAST(for expression: String) throws -> ASTNode {
        try astCache.resolve(expression) {
            let tokens = try tokenize(expression)
            var parser = Parser(tokens: tokens)
            return try parser.parseExpression()
        }
    }

    private enum Token: Equatable, Sendable {
        case number(Double, Decimal?)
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
        case expressionTooDeep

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
            case .expressionTooDeep:
                return "Formula exceeds maximum nesting depth (\(FormulaAndSummaryEngine.maxASTDepth) levels)."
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
                if i < chars.count && (chars[i] == "e" || chars[i] == "E") {
                    var expProbe = i + 1
                    if expProbe < chars.count && (chars[expProbe] == "+" || chars[expProbe] == "-") {
                        expProbe += 1
                    }
                    if expProbe < chars.count && chars[expProbe].isNumber {
                        numStr.append(chars[i])
                        i += 1
                        if chars[i] == "+" || chars[i] == "-" {
                            numStr.append(chars[i])
                            i += 1
                        }
                        while i < chars.count && chars[i].isNumber {
                            numStr.append(chars[i])
                            i += 1
                        }
                    }
                }
                guard let val = Double(numStr) else {
                    throw FormulaParseError.malformedNumber(numStr)
                }
                let exactDec: Decimal? = {
                    guard abs(val) < 1e35,
                          let d = Decimal(string: numStr, locale: posixLocale),
                          !d.isNaN else {
                        return nil
                    }
                    return d
                }()
                tokens.append(.number(val, exactDec))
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

    private indirect enum ASTNode: Sendable {
        case number(Double, Decimal?)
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
            let expr = try parsePrecedence(minPrec: 1, depth: 0)
            guard current == .eof else {
                throw FormulaParseError.trailingInput
            }
            return expr
        }

        private static func binaryPrecedence(of token: Token) -> Int? {
            switch token {
            case .or: return 1
            case .and: return 2
            case .eq, .neq: return 3
            case .gt, .gte, .lt, .lte: return 4
            case .plus, .minus: return 5
            case .star, .slash, .percent: return 6
            default: return nil
            }
        }

        mutating func parsePrecedence(minPrec: Int, depth: Int) throws -> ASTNode {
            guard depth < FormulaAndSummaryEngine.maxASTDepth else {
                throw FormulaParseError.expressionTooDeep
            }
            var left = try parseUnaryOrPrimary(depth: depth)
            while let prec = Self.binaryPrecedence(of: current), prec >= minPrec {
                let op = current
                advance()
                let right = try parsePrecedence(minPrec: prec + 1, depth: depth + 1)
                left = .binary(op, left, right)
            }
            return left
        }

        mutating func parseUnaryOrPrimary(depth: Int) throws -> ASTNode {
            guard depth < FormulaAndSummaryEngine.maxASTDepth else {
                throw FormulaParseError.expressionTooDeep
            }
            if current == .minus {
                advance()
                return .unaryMinus(try parseUnaryOrPrimary(depth: depth + 1))
            }
            if current == .bang {
                advance()
                return .unaryNot(try parseUnaryOrPrimary(depth: depth + 1))
            }
            switch current {
            case .number(let n, let dec):
                advance()
                return .number(n, dec)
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
                            args.append(try parsePrecedence(minPrec: 1, depth: depth + 1))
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
                let inner = try parsePrecedence(minPrec: 1, depth: depth + 1)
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
        case num(Double, Decimal?)
        case str(String)
        case bool(Bool)
        case date(Date)
        case error(String)
        indirect case list([RuntimeVal])

        static func number(_ d: Double) -> RuntimeVal {
            .num(d, FieldValue.exactDecimal(from: d))
        }

        static func decimal(_ dec: Decimal) -> RuntimeVal {
            .num(NSDecimalNumber(decimal: dec).doubleValue, dec)
        }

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
            case .empty, .error:
                return []
            case .list(let items):
                return items.flatMap(\.flattenedNumericValues)
            default:
                return [asDouble]
            }
        }

        var flattenedDecimalValues: [Decimal]? {
            switch self {
            case .empty:
                return []
            case .error:
                return nil
            case .num(_, let dec):
                guard let dec, !dec.isNaN else { return nil }
                return [dec]
            case .bool(let b):
                return [b ? Decimal(1) : .zero]
            case .str(let s):
                guard let norm = FieldValue.parseFlexibleNumberString(s),
                      let dec = Decimal(string: norm, locale: FormulaAndSummaryEngine.posixLocale) else {
                    return [.zero]
                }
                return [dec]
            case .list(let items):
                var out: [Decimal] = []
                for item in items {
                    guard let sub = item.flattenedDecimalValues else { return nil }
                    out.append(contentsOf: sub)
                }
                return out
            case .date:
                return nil
            }
        }

        var exactDecimal: Decimal? {
            switch self {
            case .num(_, let dec):
                return dec
            case .bool(let b):
                return b ? Decimal(1) : .zero
            case .empty:
                return .zero
            case .str(let s):
                guard let norm = FieldValue.parseFlexibleNumberString(s) else { return nil }
                return Decimal(string: norm, locale: FormulaAndSummaryEngine.posixLocale)
            case .list:
                guard let vals = flattenedDecimalValues else { return nil }
                return vals.reduce(.zero, +)
            default:
                return nil
            }
        }

        var asDouble: Double {
            switch self {
            case .num(let d, _): return d
            case .bool(let b): return b ? 1 : 0
            case .str(let s):
                if let norm = FieldValue.parseFlexibleNumberString(s), let d = Double(norm) {
                    return d
                }
                return 0
            case .date(let d): return d.timeIntervalSince1970
            case .list(let items):
                return items.flatMap(\.flattenedNumericValues).reduce(0, +)
            case .empty, .error:
                return 0
            }
        }

        var asString: String {
            switch self {
            case .empty: return ""
            case .error(let code): return code
            case .num(let d, let dec):
                if let dec, !dec.isNaN {
                    var roundedWhole = Decimal()
                    var src = dec
                    NSDecimalRound(&roundedWhole, &src, 0, .plain)
                    if roundedWhole == dec, abs(d) < 1e12 {
                        return String(FieldValue.clampedInt64(d))
                    }
                }
                guard d.isFinite else { return "" }
                if d.rounded() == d, abs(d) < 1e12 {
                    return String(FieldValue.clampedInt64(d))
                }
                return String(format: "%.2f", d)
            case .str(let s): return s
            case .bool(let b): return b ? "true" : "false"
            case .date(let d): return d.formatted(date: .abbreviated, time: .omitted)
            case .list(let items):
                return items
                    .filter { !$0.isEffectivelyEmpty }
                    .map(\.asString)
                    .filter { !$0.isEmpty }
                    .joined(separator: ", ")
            }
        }

        var asBool: Bool {
            switch self {
            case .empty, .error: return false
            case .bool(let b): return b
            case .num(let d, let dec):
                if let dec { return dec != .zero && !dec.isNaN }
                return d != 0 && !d.isNaN
            case .str(let s): return !s.isEmpty && s.lowercased() != "false"
            case .date: return true
            case .list(let items): return !items.allSatisfy(\.isEffectivelyEmpty)
            }
        }

        func toFieldValue() -> FieldValue {
            switch self {
            case .empty: return .empty
            case .error(let msg): return .text(msg)
            case .num(let d, let dec):
                if d.isNaN || d.isInfinite { return .empty }
                if let dec, !dec.isNaN {
                    return .currency(dec)
                }
                return .decimal(d)
            case .str(let s): return .text(s)
            case .bool(let b): return .boolean(b)
            case .date(let d): return .date(d)
            case .list(let items):
                let converted = items.map { $0.toFieldValue() }
                return converted.allSatisfy(\.isEmpty) ? .empty : .group(converted)
            }
        }
    }

    private static func runtimeValuesEqual(_ lhs: RuntimeVal, _ rhs: RuntimeVal) -> Bool {
        if case .error = lhs { return false }
        if case .error = rhs { return false }
        if case .num(let ln, let lDec) = lhs, case .num(let rn, let rDec) = rhs {
            if let lDec, let rDec {
                return lDec == rDec
            }
            return abs(ln - rn) < 1e-9
        }
        return lhs.asString.caseInsensitiveCompare(rhs.asString) == .orderedSame
    }

    private static let formulaDateFormatterLock = NSLock()
    nonisolated(unsafe) private static let formulaISOFormatter = ISO8601DateFormatter()
    private static let formulaDateParseFormatters: [DateFormatter] = {
        let posix = Locale(identifier: "en_US_POSIX")
        return ["yyyy-MM-dd", "MM/dd/yyyy", "MMM d, yyyy", "MMMM d, yyyy", "yyyy/MM/dd", "dd/MM/yyyy"].map { fmt in
            let df = DateFormatter()
            df.locale = posix
            df.dateFormat = fmt
            return df
        }
    }()
    private static let formulaISODayFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd"
        return df
    }()
    nonisolated(unsafe) private static let formulaRegexCache: NSCache<NSString, NSRegularExpression> = {
        let c = NSCache<NSString, NSRegularExpression>()
        c.countLimit = 128
        return c
    }()

    private static func cachedFormulaRegex(pattern: String) -> NSRegularExpression? {
        let key = pattern as NSString
        if let hit = formulaRegexCache.object(forKey: key) {
            return hit
        }
        guard let compiled = try? NSRegularExpression(pattern: pattern) else { return nil }
        formulaRegexCache.setObject(compiled, forKey: key)
        return compiled
    }

    private static func formatFormulaISODate(_ date: Date) -> String {
        formulaDateFormatterLock.lock()
        defer { formulaDateFormatterLock.unlock() }
        let tz = Calendar.current.timeZone
        if formulaISODayFormatter.timeZone != tz {
            formulaISODayFormatter.timeZone = tz
        }
        return formulaISODayFormatter.string(from: date)
    }

    private static func resolveDate(_ val: RuntimeVal) -> Date? {
        switch val {
        case .date(let d):
            return d
        case .str(let raw):
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            formulaDateFormatterLock.lock()
            defer { formulaDateFormatterLock.unlock() }
            if let d = formulaISOFormatter.date(from: trimmed) {
                return d
            }
            let tz = Calendar.current.timeZone
            for df in formulaDateParseFormatters {
                if df.timeZone != tz {
                    df.timeZone = tz
                }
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
            case "one-time", "onetime", "one time", "once", "single", "perpetual", "lifetime":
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

        func toMonthlyDecimal(amount: Decimal) -> Decimal {
            switch self {
            case .yearly: return amount / Decimal(12)
            case .semiannual: return amount / Decimal(6)
            case .quarterly: return amount / Decimal(3)
            case .monthly: return amount
            case .biweekly: return (amount * Decimal(26)) / Decimal(12)
            case .weekly: return (amount * Decimal(52)) / Decimal(12)
            case .daily: return (amount * Decimal(365)) / Decimal(12)
            case .oneTime: return .zero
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

        func toAnnualDecimal(amount: Decimal) -> Decimal {
            switch self {
            case .yearly: return amount
            case .semiannual: return amount * Decimal(2)
            case .quarterly: return amount * Decimal(4)
            case .monthly: return amount * Decimal(12)
            case .biweekly: return amount * Decimal(26)
            case .weekly: return amount * Decimal(52)
            case .daily: return amount * Decimal(365)
            case .oneTime: return .zero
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
        case .integer(let i): return .num(Double(i), Decimal(i))
        case .decimal(let d): return .num(d, FieldValue.exactDecimal(from: d))
        case .currency(let dec): return .decimal(dec)
        case .timeInterval(let sec): return .num(sec, FieldValue.exactDecimal(from: sec))
        case .boolean(let b): return .bool(b)
        case .date(let d): return .date(d)
        case .text(let s):
            if s == "#CYCLE" || s == "#ERR" {
                return .error(s)
            }
            return .str(s)
        case .select(let s), .color(let s): return .str(s)
        case .address(let addr): return addr.isEmpty ? .empty : .str(addr.singleLineSummary)
        case .multiSelect(let arr): return .str(arr.joined(separator: ", "))
        case .media(let m): return .str(m.originalFilename)
        case .secret: return .empty // Never expose encrypted secret payloads to formulas!
        case .documentRef(let id): return .str(id.uuidString)
        case .documentRefs(let ids): return .num(Double(ids.count), Decimal(ids.count))
        case .group(let items): return .list(items.map(fieldValueToRuntime))
        }
    }

    private static func evalAST(
        _ node: ASTNode,
        on document: DocumentRecord,
        in context: FormulaEvaluationContext,
        depth: Int,
        astDepth: Int = 0
    ) -> RuntimeVal {
        var currentNode = node
        var currentASTDepth = astDepth

        while true {
            guard currentASTDepth < maxASTDepth else {
                return .error("#ERR")
            }
            switch currentNode {
            case .number(let n, let dec):
                return .num(n, dec)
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
                let v = evalAST(inner, on: document, in: context, depth: depth, astDepth: currentASTDepth + 1)
                if case .error = v { return v }
                if let dec = v.exactDecimal {
                    return .decimal(-dec)
                }
                return .num(-v.asDouble, nil)

            case .unaryNot(let inner):
                let v = evalAST(inner, on: document, in: context, depth: depth, astDepth: currentASTDepth + 1)
                if case .error = v { return v }
                return .bool(!v.asBool)

            case .binary(let op, let lhsNode, let rhsNode):
                if op == .and {
                    let l = evalAST(lhsNode, on: document, in: context, depth: depth, astDepth: currentASTDepth + 1)
                    if case .error = l { return l }
                    if !l.asBool { return .bool(false) }
                    let r = evalAST(rhsNode, on: document, in: context, depth: depth, astDepth: currentASTDepth + 1)
                    if case .error = r { return r }
                    return .bool(r.asBool)
                }
                if op == .or {
                    let l = evalAST(lhsNode, on: document, in: context, depth: depth, astDepth: currentASTDepth + 1)
                    if case .error = l { return l }
                    if l.asBool { return .bool(true) }
                    let r = evalAST(rhsNode, on: document, in: context, depth: depth, astDepth: currentASTDepth + 1)
                    if case .error = r { return r }
                    return .bool(r.asBool)
                }
                let l = evalAST(lhsNode, on: document, in: context, depth: depth, astDepth: currentASTDepth + 1)
                if case .error = l { return l }
                let r = evalAST(rhsNode, on: document, in: context, depth: depth, astDepth: currentASTDepth + 1)
                if case .error = r { return r }
                switch op {
                case .plus:
                    if case .str = l { return .str(l.asString + r.asString) }
                    if case .str = r { return .str(l.asString + r.asString) }
                    if let ld = l.exactDecimal, let rd = r.exactDecimal {
                        return .decimal(ld + rd)
                    }
                    return .num(l.asDouble + r.asDouble, nil)
                case .minus:
                    if let ld = l.exactDecimal, let rd = r.exactDecimal {
                        return .decimal(ld - rd)
                    }
                    return .num(l.asDouble - r.asDouble, nil)
                case .star:
                    if let ld = l.exactDecimal, let rd = r.exactDecimal {
                        return .decimal(ld * rd)
                    }
                    return .num(l.asDouble * r.asDouble, nil)
                case .slash:
                    let denom = r.asDouble
                    guard denom != 0, denom.isFinite else { return .empty }
                    if let ld = l.exactDecimal, let rd = r.exactDecimal, rd != .zero {
                        return .decimal(ld / rd)
                    }
                    return .num(l.asDouble / denom, nil)
                case .percent:
                    let denom = r.asDouble
                    guard denom != 0, denom.isFinite else { return .empty }
                    return .number(l.asDouble.truncatingRemainder(dividingBy: denom))
                case .eq:
                    return .bool(runtimeValuesEqual(l, r))
                case .neq:
                    return .bool(!runtimeValuesEqual(l, r))
                case .gt:
                    if let ld = l.exactDecimal, let rd = r.exactDecimal { return .bool(ld > rd) }
                    return .bool(l.asDouble > r.asDouble)
                case .gte:
                    if let ld = l.exactDecimal, let rd = r.exactDecimal { return .bool(ld >= rd) }
                    return .bool(l.asDouble >= r.asDouble)
                case .lt:
                    if let ld = l.exactDecimal, let rd = r.exactDecimal { return .bool(ld < rd) }
                    return .bool(l.asDouble < r.asDouble)
                case .lte:
                    if let ld = l.exactDecimal, let rd = r.exactDecimal { return .bool(ld <= rd) }
                    return .bool(l.asDouble <= r.asDouble)
                default:
                    return .empty
                }

            case .call(let fn, let args):
                // Tail-evaluate control-flow functions (`IF`, `SWITCH`, `COALESCE`) in O(1) stack space so deep nesting never overflows 512 KB worker threads!
                if fn == "IF" {
                    guard args.count >= 2 else { return .empty }
                    let condVal = evalAST(args[0], on: document, in: context, depth: depth, astDepth: currentASTDepth + 1)
                    if case .error = condVal { return condVal }
                    if condVal.asBool {
                        currentNode = args[1]
                        currentASTDepth += 1
                        continue
                    } else if args.count >= 3 {
                        currentNode = args[2]
                        currentASTDepth += 1
                        continue
                    }
                    return .empty
                }
                if fn == "SWITCH" {
                    guard !args.isEmpty else { return .empty }
                    let exprVal = evalAST(args[0], on: document, in: context, depth: depth, astDepth: currentASTDepth + 1)
                    if case .error = exprVal { return exprVal }
                    let rest = Array(args.dropFirst())
                    var idx = 0
                    var matchedBranch: ASTNode?
                    while idx + 1 < rest.count {
                        let matchVal = evalAST(rest[idx], on: document, in: context, depth: depth, astDepth: currentASTDepth + 1)
                        if runtimeValuesEqual(exprVal, matchVal) {
                            matchedBranch = rest[idx + 1]
                            break
                        }
                        idx += 2
                    }
                    if let matchedBranch {
                        currentNode = matchedBranch
                        currentASTDepth += 1
                        continue
                    }
                    if rest.count % 2 == 1, let fallbackNode = rest.last {
                        currentNode = fallbackNode
                        currentASTDepth += 1
                        continue
                    }
                    return .empty
                }
                return evalFunctionCall(fn, args: args, on: document, in: context, depth: depth, astDepth: currentASTDepth + 1)
            }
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
        depth: Int,
        astDepth: Int = 0
    ) -> RuntimeVal {
        guard astDepth < maxASTDepth else {
            return .error("#ERR")
        }
        @inline(__always)
        func eval(_ node: ASTNode) -> RuntimeVal {
            evalAST(node, on: document, in: context, depth: depth, astDepth: astDepth + 1)
        }

        switch fn {
        // MARK: Logic & Conditions
        case "IF":
            guard args.count >= 2 else { return .empty }
            let condVal = eval(args[0])
            if case .error = condVal { return condVal }
            if condVal.asBool {
                return eval(args[1])
            }
            return args.count >= 3 ? eval(args[2]) : .empty

        case "SWITCH":
            guard !args.isEmpty else { return .empty }
            let exprVal = eval(args[0])
            if case .error = exprVal { return exprVal }
            let rest = Array(args.dropFirst())
            var idx = 0
            while idx + 1 < rest.count {
                let matchVal = eval(rest[idx])
                if runtimeValuesEqual(exprVal, matchVal) {
                    return eval(rest[idx + 1])
                }
                idx += 2
            }
            if rest.count % 2 == 1, let fallbackNode = rest.last {
                return eval(fallbackNode)
            }
            return .empty

        case "COALESCE":
            for arg in args {
                let v = eval(arg)
                if case .error = v { return v }
                if case .empty = v { continue }
                if v.asString.isEmpty { continue }
                return v
            }
            return .empty

        case "AND":
            for arg in args {
                let v = eval(arg)
                if case .error = v { return v }
                if !v.asBool { return .bool(false) }
            }
            return .bool(true)

        case "OR":
            for arg in args {
                let v = eval(arg)
                if case .error = v { return v }
                if v.asBool { return .bool(true) }
            }
            return .bool(false)

        case "NOT":
            guard let first = args.first else { return .bool(true) }
            let v = eval(first)
            if case .error = v { return v }
            return .bool(!v.asBool)

        case "EMPTY", "IS_EMPTY":
            guard let first = args.first else { return .bool(true) }
            if let fName = extractFieldName(from: first),
               let field = lookupField(named: fName, on: document, in: context) {
                if field.kind == .documentReference || field.kind == .documents || field.kind == .inverseRelationship {
                    return .bool(resolveLinkedDocuments(for: field, on: document, in: context).isEmpty)
                }
                return .bool(evaluateField(field, for: document, in: context, depth: depth).isEmpty)
            }
            let v = eval(first)
            if case .empty = v { return .bool(true) }
            return .bool(v.asString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        case "NOT_EMPTY":
            guard let first = args.first else { return .bool(false) }
            if case .bool(let empty) = evalFunctionCall("EMPTY", args: [first], on: document, in: context, depth: depth, astDepth: astDepth + 1) {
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
            guard let first = args.first else { return .number(0) }
            if let fName = extractFieldName(from: first),
               let field = lookupField(named: fName, on: document, in: context) {
                switch field.kind {
                case .multiSelect:
                    if case .multiSelect(let items) = document.values[field.id] {
                        return .number(Double(items.count))
                    }
                    return .number(0)
                case .group:
                    if case .group(let items) = document.values[field.id] {
                        return .number(Double(items.filter { !$0.isEmpty }.count))
                    }
                    return .number(0)
                case .documentReference, .documents, .inverseRelationship:
                    return .number(Double(resolveLinkedDocuments(for: field, on: document, in: context).count))
                default:
                    let fv = evaluateField(field, for: document, in: context, depth: depth)
                    return .number(fv.isEmpty ? 0 : 1)
                }
            }
            let evaluated = evalAST(first, on: document, in: context, depth: depth, astDepth: astDepth + 1)
            if case .list(let items) = evaluated {
                return .number(Double(items.filter { !$0.isEffectivelyEmpty }.count))
            }
            let s = evaluated.asString
            return .number(s.isEmpty ? 0 : Double(s.split(separator: ",").count))

        case "ITEM_AT":
            guard args.count >= 2 else { return .empty }
            let rawDouble = evalAST(args[1], on: document, in: context, depth: depth).asDouble
            guard rawDouble.isFinite else { return .empty }
            let rawIndex = FieldValue.clampedInt(rawDouble.rounded())
            guard rawIndex != 0 else { return .empty }
            func resolveItemIndex(count: Int) -> Int? {
                if rawIndex > 0 {
                    let idx = rawIndex - 1
                    return idx < count ? idx : nil
                } else {
                    let (idx, overflow) = count.addingReportingOverflow(rawIndex)
                    return (!overflow && idx >= 0 && idx < count) ? idx : nil
                }
            }

            if let fName = extractFieldName(from: args[0]),
               let field = lookupField(named: fName, on: document, in: context) {
                switch field.kind {
                case .group:
                    if field.configuration.groupItemKind == .documentReference {
                        let linked = resolveLinkedDocuments(for: field, on: document, in: context)
                        guard let idx = resolveItemIndex(count: linked.count) else { return .empty }
                        let target = linked[idx]
                        let tf = context.fieldsByCollection[target.collectionID] ?? []
                        return .str(target.primaryTitle(fields: tf))
                    }
                    if case .group(let items) = document.values[field.id] {
                        guard let idx = resolveItemIndex(count: items.count) else { return .empty }
                        return fieldValueToRuntime(items[idx])
                    }
                    return .empty
                case .multiSelect:
                    if case .multiSelect(let tags) = document.values[field.id] {
                        guard let idx = resolveItemIndex(count: tags.count) else { return .empty }
                        return .str(tags[idx])
                    }
                    return .empty
                case .documentReference, .documents, .inverseRelationship:
                    let linked = resolveLinkedDocuments(for: field, on: document, in: context)
                    guard let idx = resolveItemIndex(count: linked.count) else { return .empty }
                    let target = linked[idx]
                    let tf = context.fieldsByCollection[target.collectionID] ?? []
                    return .str(target.primaryTitle(fields: tf))
                default:
                    break
                }
            }

            let val = evalAST(args[0], on: document, in: context, depth: depth)
            if case .list(let items) = val {
                guard let idx = resolveItemIndex(count: items.count) else { return .empty }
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
            guard let first = args.first else { return .decimal(.zero) }
            let amountVal = eval(first)
            if case .error = amountVal { return amountVal }
            let cycleRaw = args.count >= 2 ? eval(args[1]).asString : "Monthly"
            let norm = BillingCycleNorm(cycleRaw)
            if let dec = amountVal.exactDecimal {
                return .decimal(norm.toMonthlyDecimal(amount: dec))
            }
            return .number(norm.toMonthly(amount: amountVal.asDouble))

        case "ANNUAL_COST":
            guard let first = args.first else { return .decimal(.zero) }
            let amountVal = eval(first)
            if case .error = amountVal { return amountVal }
            let cycleRaw = args.count >= 2 ? eval(args[1]).asString : "Monthly"
            let norm = BillingCycleNorm(cycleRaw)
            if let dec = amountVal.exactDecimal {
                return .decimal(norm.toAnnualDecimal(amount: dec))
            }
            return .number(norm.toAnnual(amount: amountVal.asDouble))

        case "PMT":
            guard args.count >= 3 else { return .number(0) }
            let annualRatePct = eval(args[0]).asDouble
            let months = eval(args[1]).asDouble
            let principal = eval(args[2]).asDouble
            guard months > 0 else { return .number(0) }
            let r = (annualRatePct / 100.0) / 12.0
            if abs(r) < 1e-12 {
                return .number(principal / months)
            }
            let factor = pow(1.0 + r, months)
            guard factor != 1.0 else { return .number(principal / months) }
            return .number(principal * (r * factor) / (factor - 1.0))

        case "COMPOUND":
            guard args.count >= 3 else { return .number(0) }
            let principal = eval(args[0]).asDouble
            let annualRatePct = eval(args[1]).asDouble
            let years = eval(args[2]).asDouble
            let periodsPerYear = args.count >= 4
                ? max(1.0, eval(args[3]).asDouble)
                : 1.0
            let rate = annualRatePct / 100.0
            return .number(principal * pow(1.0 + (rate / periodsPerYear), periodsPerYear * years))

        case "SUM":
            let evaluatedArgs = args.map { eval($0) }
            if let firstErr = evaluatedArgs.first(where: { if case .error = $0 { return true }; return false }) {
                return firstErr
            }
            var decAccum: Decimal? = .zero
            for val in evaluatedArgs {
                if let sub = val.flattenedDecimalValues, let current = decAccum {
                    decAccum = sub.reduce(current, +)
                } else {
                    decAccum = nil
                }
            }
            if let decAccum {
                return .decimal(decAccum)
            }
            let total = evaluatedArgs.flatMap(\.flattenedNumericValues).reduce(0, +)
            return .number(total)

        case "AVG", "AVERAGE":
            let evaluatedArgs = args.map { eval($0) }
            if let firstErr = evaluatedArgs.first(where: { if case .error = $0 { return true }; return false }) {
                return firstErr
            }
            let nums = evaluatedArgs.flatMap(\.flattenedNumericValues)
            guard !nums.isEmpty else { return .number(0) }
            return .number(nums.reduce(0, +) / Double(nums.count))

        case "MEDIAN":
            let nums = args
                .flatMap { eval($0).flattenedNumericValues }
                .sorted()
            guard !nums.isEmpty else { return .number(0) }
            let mid = nums.count / 2
            if nums.count % 2 == 1 {
                return .number(nums[mid])
            }
            return .number((nums[mid - 1] + nums[mid]) / 2.0)

        case "CLAMP":
            guard args.count >= 3 else { return .number(0) }
            let val = eval(args[0]).asDouble
            let boundA = eval(args[1]).asDouble
            let boundB = eval(args[2]).asDouble
            let lo = min(boundA, boundB)
            let hi = max(boundA, boundB)
            return .number(min(max(val, lo), hi))

        case "ROUND":
            guard let first = args.first else { return .number(0) }
            let rawVal = eval(first)
            if case .error = rawVal { return rawVal }
            let places = args.count >= 2 ? max(0, min(8, FieldValue.clampedInt(eval(args[1]).asDouble.rounded()))) : 0
            if var decSrc = rawVal.exactDecimal {
                var roundedDec = Decimal()
                NSDecimalRound(&roundedDec, &decSrc, places, .plain)
                return .decimal(roundedDec)
            }
            let val = rawVal.asDouble
            let factor = pow(10.0, Double(places))
            return .number((val * factor).rounded() / factor)

        case "CEIL", "CEILING":
            guard let first = args.first else { return .number(0) }
            return .number(ceil(eval(first).asDouble))

        case "FLOOR":
            guard let first = args.first else { return .number(0) }
            return .number(floor(eval(first).asDouble))

        case "SQRT":
            guard let first = args.first else { return .number(0) }
            let v = eval(first).asDouble
            return .number(v >= 0 ? sqrt(v) : 0)

        case "POW", "POWER":
            guard args.count >= 2 else { return .number(0) }
            let base = eval(args[0]).asDouble
            let exp = eval(args[1]).asDouble
            return .number(pow(base, exp))

        case "ABS":
            guard let first = args.first else { return .number(0) }
            let v = eval(first)
            if let dec = v.exactDecimal {
                return .decimal(dec < .zero ? -dec : dec)
            }
            return .number(abs(v.asDouble))

        case "MIN":
            let vals = args.flatMap { eval($0).flattenedNumericValues }
            return .number(vals.min() ?? 0)

        case "MAX":
            let vals = args.flatMap { eval($0).flattenedNumericValues }
            return .number(vals.max() ?? 0)

        case "CURRENCY":
            guard let first = args.first else { return .str("") }
            let evaluated = eval(first)
            let rawCode = args.count >= 2
                ? eval(args[1]).asString.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                : "USD"
            let code = rawCode.isEmpty ? "USD" : rawCode
            if let dec = evaluated.exactDecimal {
                return .str(dec.formatted(.currency(code: code)))
            }
            return .str(evaluated.asDouble.formatted(.currency(code: code)))

        case "PERCENT":
            guard let first = args.first else { return .str("0%") }
            let raw = eval(first).asDouble
            guard raw.isFinite else { return .str("0%") }
            let pctValue = raw * 100.0
            let decimals: Int
            if args.count >= 2 {
                decimals = max(0, min(6, FieldValue.clampedInt(eval(args[1]).asDouble.rounded())))
            } else {
                decimals = abs(pctValue - pctValue.rounded()) < 1e-9 ? 0 : 1
            }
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
            let count = args.count >= 2 ? min(src.count, max(0, FieldValue.clampedInt(evalAST(args[1], on: document, in: context, depth: depth).asDouble.rounded()))) : 1
            return .str(String(src.prefix(count)))

        case "RIGHT":
            guard let first = args.first else { return .str("") }
            let src = evalAST(first, on: document, in: context, depth: depth).asString
            let count = args.count >= 2 ? min(src.count, max(0, FieldValue.clampedInt(evalAST(args[1], on: document, in: context, depth: depth).asDouble.rounded()))) : 1
            return .str(String(src.suffix(count)))

        case "SLICE":
            guard args.count >= 2 else { return .str("") }
            let chars = Array(evalAST(args[0], on: document, in: context, depth: depth).asString)
            guard !chars.isEmpty else { return .str("") }
            let rawStart = FieldValue.clampedInt(evalAST(args[1], on: document, in: context, depth: depth).asDouble.rounded())
            let start: Int
            if rawStart < 0 {
                let (sum, overflow) = chars.count.addingReportingOverflow(rawStart)
                start = overflow ? 0 : max(0, sum)
            } else {
                start = min(chars.count, rawStart)
            }
            let remaining = chars.count - start
            let length = args.count >= 3
                ? min(remaining, max(0, FieldValue.clampedInt(evalAST(args[2], on: document, in: context, depth: depth).asDouble.rounded())))
                : remaining
            let end = start + length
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
            guard let first = args.first else { return .number(0) }
            return .number(Double(eval(first).asString.count))

        case "REGEX_EXTRACT":
            guard args.count >= 2 else { return .str("") }
            let src = evalAST(args[0], on: document, in: context, depth: depth).asString
            let pattern = evalAST(args[1], on: document, in: context, depth: depth).asString
            guard !src.isEmpty, !pattern.isEmpty,
                  let regex = cachedFormulaRegex(pattern: pattern) else {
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
                  let regex = cachedFormulaRegex(pattern: pattern) else {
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
            let v = eval(first)
            if let d = resolveDate(v) {
                return .number(Double(Calendar.current.component(.year, from: d)))
            }
            if case .empty = v { return .empty }
            return .number(v.asDouble)

        case "MONTH":
            guard let first = args.first else { return .empty }
            let v = eval(first)
            if let d = resolveDate(v) {
                return .number(Double(Calendar.current.component(.month, from: d)))
            }
            return .empty

        case "DAY":
            guard let first = args.first else { return .empty }
            let v = eval(first)
            if let d = resolveDate(v) {
                return .number(Double(Calendar.current.component(.day, from: d)))
            }
            return .empty

        case "DAYS_SINCE":
            guard let first = args.first else { return .number(0) }
            let v = eval(first)
            if let d = resolveDate(v) {
                let cal = Calendar.current
                let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: Date())).day ?? 0
                return .number(Double(days))
            }
            return .number(0)

        case "DAYS_UNTIL":
            guard let first = args.first else { return .number(0) }
            let v = eval(first)
            if let d = resolveDate(v) {
                let cal = Calendar.current
                let days = cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: cal.startOfDay(for: d)).day ?? 0
                return .number(Double(days))
            }
            return .number(0)

        case "DATE_DIFF":
            guard args.count >= 2 else { return .number(0) }
            let v1 = eval(args[0])
            let v2 = eval(args[1])
            if let d1 = resolveDate(v1), let d2 = resolveDate(v2) {
                let cal = Calendar.current
                let days = cal.dateComponents([.day], from: cal.startOfDay(for: d1), to: cal.startOfDay(for: d2)).day ?? 0
                return .number(Double(days))
            }
            return .number(0)

        case "MONTHS_BETWEEN":
            guard args.count >= 2 else { return .number(0) }
            let v1 = eval(args[0])
            let v2 = eval(args[1])
            if let d1 = resolveDate(v1), let d2 = resolveDate(v2) {
                let cal = Calendar.current
                let months = cal.dateComponents([.month], from: cal.startOfDay(for: d1), to: cal.startOfDay(for: d2)).month ?? 0
                return .number(Double(months))
            }
            return .number(0)

        case "YEARS_SINCE":
            guard let first = args.first else { return .number(0) }
            let v = eval(first)
            if let d = resolveDate(v) {
                let cal = Calendar.current
                let years = cal.dateComponents([.year], from: cal.startOfDay(for: d), to: cal.startOfDay(for: Date())).year ?? 0
                return .number(Double(years))
            }
            return .number(0)

        case "ADD_DAYS":
            guard args.count >= 2 else { return .empty }
            let v = evalAST(args[0], on: document, in: context, depth: depth)
            guard let d = resolveDate(v) else { return .empty }
            let rawDays = evalAST(args[1], on: document, in: context, depth: depth).asDouble
            guard rawDays.isFinite else { return .date(d) }
            let days = max(-3_650_000, min(3_650_000, FieldValue.clampedInt(rawDays.rounded())))
            guard let shifted = Calendar.current.date(byAdding: .day, value: days, to: d) else { return .date(d) }
            return .date(shifted)

        case "ADD_MONTHS":
            guard args.count >= 2 else { return .empty }
            let v = evalAST(args[0], on: document, in: context, depth: depth)
            guard let d = resolveDate(v) else { return .empty }
            let rawMonths = evalAST(args[1], on: document, in: context, depth: depth).asDouble
            guard rawMonths.isFinite else { return .date(d) }
            let months = max(-120_000, min(120_000, FieldValue.clampedInt(rawMonths.rounded())))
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
                return .str(formatFormulaISODate(d))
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
                return .number(0)
            }
            return .number(Double(resolveLinkedDocuments(for: linkField, on: document, in: context).count))

        case "LINK_SUM", "LINK_AVG", "LINK_MIN", "LINK_MAX":
            guard args.count >= 2,
                  let linkFieldName = extractFieldName(from: args[0]),
                  let linkField = lookupField(named: linkFieldName, on: document, in: context) else {
                return .number(0)
            }
            let targetFieldName = eval(args[1]).asString
            let linkedDocs = resolveLinkedDocuments(for: linkField, on: document, in: context)
            let targetColID = resolvedTargetCollectionID(for: linkField) ?? linkedDocs.first?.collectionID
            let targetFields = targetColID.flatMap { context.fieldsByCollection[$0] } ?? []
            guard let targetField = targetFields.first(where: { $0.name.caseInsensitiveCompare(targetFieldName) == .orderedSame }) else {
                return .number(0)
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
