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

/// Safe AST Formula & Rollup Summary Evaluator (zero `JavaScriptCore` / `eval()`).
///
/// Supported Formula Syntax Examples:
/// - `{Quantity} * {Unit Price}`
/// - `ROUND({Price} * 1.0825, 2)`
/// - `IF({Rating} >= 4, "Essential", "Standard")`
/// - `CONCAT({Title}, " (", {Year}, ")")`
/// - `REF({Author}, "Nationality")`  (traverses a `Document Reference` field to another collection!)
/// - `LINK_COUNT({Books})`           (counts linked or backlinked documents!)
/// - `LINK_SUM({Books}, "Pages")`    (sums a numeric field across linked or backlinked documents!)
/// - `DAYS_SINCE({Acquired Date})`
public enum FormulaAndSummaryEngine {
    private static let maxRecursionDepth = 8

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

    /// Resolves the destination collection ID for a `.documentReference`, `.documents`, or `.inverseRelationship` field.
    public static func resolvedTargetCollectionID(for linkField: FieldDefinition) -> UUID? {
        switch linkField.kind {
        case .documentReference, .documents:
            return linkField.configuration.targetCollectionID
        case .inverseRelationship:
            return linkField.configuration.inverseSourceCollectionID
        default:
            return nil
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

    /// Validates a formula expression and returns a user-friendly diagnostic message, or `nil` when valid.
    public static func validateExpression(
        _ expression: String,
        collectionFields: [FieldDefinition],
        fieldsByCollection: [UUID: [FieldDefinition]] = [:]
    ) -> String? {
        let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Quick delimiter sanity checks for clear human feedback
        var openBraces = 0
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
            if ch == "(" { openParens += 1 }
            if ch == ")" { openParens -= 1 }
            if openBraces < 0 { return "Unexpected closing '}' in field reference." }
            if openParens < 0 { return "Unexpected closing ')' in formula." }
        }
        if activeQuote != nil { return "Unclosed quote in text literal." }
        if openBraces != 0 { return "Unclosed '{' — wrap field names like {Amount}." }
        if openParens != 0 { return "Unbalanced parentheses '(' and ')'." }

        do {
            let tokens = try tokenize(trimmed)
            var parser = Parser(tokens: tokens)
            _ = try parser.parseExpression()

            for tok in tokens {
                if case .fieldRef(let refName) = tok {
                    if collectionFields.contains(where: { $0.name.caseInsensitiveCompare(refName) == .orderedSame }) {
                        continue
                    }
                    if let dotIndex = refName.firstIndex(of: ".") {
                        let linkPart = String(refName[..<dotIndex]).trimmingCharacters(in: .whitespaces)
                        let targetPart = String(refName[refName.index(after: dotIndex)...]).trimmingCharacters(in: .whitespaces)
                        guard let linkField = collectionFields.first(where: { $0.name.caseInsensitiveCompare(linkPart) == .orderedSame }) else {
                            return "Unknown link field '{\(linkPart)}' in '{\(refName)}'."
                        }
                        if let targetColID = resolvedTargetCollectionID(for: linkField),
                           let targetFields = fieldsByCollection[targetColID],
                           !targetFields.isEmpty,
                           !targetFields.contains(where: { $0.name.caseInsensitiveCompare(targetPart) == .orderedSame }) {
                            return "Linked collection has no field named '\(targetPart)'."
                        }
                        continue
                    }
                    return "Unknown field '{\(refName)}' in this collection."
                }
            }
            return nil
        } catch {
            return "Check operator or function syntax (e.g. {Amount} * 12 or IF({Done}, 1, 0))."
        }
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
        case syntaxError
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
                    throw FormulaParseError.syntaxError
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
                    throw FormulaParseError.syntaxError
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
                    throw FormulaParseError.syntaxError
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
                switch ident.uppercased() {
                case "AND": tokens.append(.and)
                case "OR": tokens.append(.or)
                case "NOT": tokens.append(.bang)
                default: tokens.append(.identifier(ident))
                }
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
                throw FormulaParseError.syntaxError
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
                throw FormulaParseError.syntaxError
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
                        throw FormulaParseError.syntaxError
                    }
                    advance()
                    return .call(upper, args)
                }
                return .field(ident)
            case .lparen:
                advance()
                let inner = try parseOr()
                guard current == .rparen else {
                    throw FormulaParseError.syntaxError
                }
                advance()
                return inner
            default:
                throw FormulaParseError.syntaxError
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

        var asDouble: Double {
            switch self {
            case .num(let d): return d
            case .bool(let b): return b ? 1 : 0
            case .str(let s): return Double(s.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
            case .date(let d): return d.timeIntervalSince1970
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
                if case .num(let ln) = l, case .num(let rn) = r { return .bool(abs(ln - rn) < 1e-9) }
                return .bool(l.asString.caseInsensitiveCompare(r.asString) == .orderedSame)
            case .neq:
                if case .num(let ln) = l, case .num(let rn) = r { return .bool(abs(ln - rn) >= 1e-9) }
                return .bool(l.asString.caseInsensitiveCompare(r.asString) != .orderedSame)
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
        case "IF":
            guard args.count >= 2 else { return .empty }
            let cond = evalAST(args[0], on: document, in: context, depth: depth).asBool
            if cond {
                return evalAST(args[1], on: document, in: context, depth: depth)
            }
            return args.count >= 3 ? evalAST(args[2], on: document, in: context, depth: depth) : .empty

        case "COALESCE":
            for arg in args {
                let v = evalAST(arg, on: document, in: context, depth: depth)
                if case .empty = v { continue }
                if v.asString.isEmpty { continue }
                return v
            }
            return .empty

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
            let vals = args.map { evalAST($0, on: document, in: context, depth: depth).asDouble }
            return .num(vals.min() ?? 0)

        case "MAX":
            let vals = args.map { evalAST($0, on: document, in: context, depth: depth).asDouble }
            return .num(vals.max() ?? 0)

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

        case "CONCAT", "JOIN":
            let parts = args.map { evalAST($0, on: document, in: context, depth: depth).asString }
            return .str(parts.joined())

        case "CONTAINS", "INCLUDES":
            guard args.count >= 2 else { return .bool(false) }
            let needle = evalAST(args[1], on: document, in: context, depth: depth).asString
            guard !needle.isEmpty else { return .bool(false) }
            if let fName = extractFieldName(from: args[0]),
               let field = lookupField(named: fName, on: document, in: context),
               field.kind == .multiSelect {
                if case .multiSelect(let items) = document.values[field.id] {
                    return .bool(items.contains { $0.caseInsensitiveCompare(needle) == .orderedSame })
                }
                return .bool(false)
            }
            let haystack = evalAST(args[0], on: document, in: context, depth: depth).asString
            return .bool(haystack.localizedCaseInsensitiveContains(needle))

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
                case .documentReference, .documents, .inverseRelationship:
                    return .num(Double(resolveLinkedDocuments(for: field, on: document, in: context).count))
                default:
                    let fv = evaluateField(field, for: document, in: context, depth: depth)
                    return .num(fv.isEmpty ? 0 : 1)
                }
            }
            let s = evalAST(first, on: document, in: context, depth: depth).asString
            return .num(s.isEmpty ? 0 : Double(s.split(separator: ",").count))

        case "REPLACE":
            guard args.count >= 3 else { return .str("") }
            let src = evalAST(args[0], on: document, in: context, depth: depth).asString
            let find = evalAST(args[1], on: document, in: context, depth: depth).asString
            let repl = evalAST(args[2], on: document, in: context, depth: depth).asString
            guard !find.isEmpty else { return .str(src) }
            return .str(src.replacingOccurrences(of: find, with: repl))

        case "UPPER":
            guard let first = args.first else { return .str("") }
            return .str(evalAST(first, on: document, in: context, depth: depth).asString.uppercased())

        case "LOWER":
            guard let first = args.first else { return .str("") }
            return .str(evalAST(first, on: document, in: context, depth: depth).asString.lowercased())

        case "TRIM":
            guard let first = args.first else { return .str("") }
            return .str(evalAST(first, on: document, in: context, depth: depth).asString.trimmingCharacters(in: .whitespacesAndNewlines))

        case "LEN":
            guard let first = args.first else { return .num(0) }
            return .num(Double(evalAST(first, on: document, in: context, depth: depth).asString.count))

        case "YEAR":
            guard let first = args.first else { return .empty }
            let v = evalAST(first, on: document, in: context, depth: depth)
            if case .date(let d) = v {
                return .num(Double(Calendar.current.component(.year, from: d)))
            }
            return .num(v.asDouble)

        case "MONTH":
            guard let first = args.first else { return .empty }
            let v = evalAST(first, on: document, in: context, depth: depth)
            if case .date(let d) = v {
                return .num(Double(Calendar.current.component(.month, from: d)))
            }
            return .empty

        case "DAY":
            guard let first = args.first else { return .empty }
            let v = evalAST(first, on: document, in: context, depth: depth)
            if case .date(let d) = v {
                return .num(Double(Calendar.current.component(.day, from: d)))
            }
            return .empty

        case "DAYS_SINCE":
            guard let first = args.first else { return .num(0) }
            let v = evalAST(first, on: document, in: context, depth: depth)
            if case .date(let d) = v {
                let days = Date().timeIntervalSince(d) / 86_400.0
                return .num(days.rounded(.down))
            }
            return .num(0)

        case "DAYS_UNTIL":
            guard let first = args.first else { return .num(0) }
            let v = evalAST(first, on: document, in: context, depth: depth)
            if case .date(let d) = v {
                let days = d.timeIntervalSince(Date()) / 86_400.0
                return .num(days.rounded(.up))
            }
            return .num(0)

        case "DATE_DIFF":
            guard args.count >= 2 else { return .num(0) }
            let v1 = evalAST(args[0], on: document, in: context, depth: depth)
            let v2 = evalAST(args[1], on: document, in: context, depth: depth)
            if case .date(let d1) = v1, case .date(let d2) = v2 {
                return .num(((d2.timeIntervalSince(d1)) / 86_400.0).rounded())
            }
            return .num(0)

        case "TODAY":
            return .date(Date())

        case "REF":
            // REF({Author}, "Country") — follows a Document Reference or Documents field to target doc!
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

        default:
            return .empty
        }
    }
}
