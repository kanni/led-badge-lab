import Foundation

/// A compiled formula. It reads the eleven variables from a buffer, in the order of `Formula.variables`.
/// A formula that calls `wav` also reads the baked curve, which follows the variables: see `Formula.environmentCount`.
typealias FormulaNode = (UnsafePointer<Double>) -> Double

struct FormulaError: Error, Equatable {
    let message: String
}

/// The small expression language of the layers. It only does arithmetic and never runs code.
enum Formula {
    static let variables = ["x", "y", "u", "v", "r", "th", "t", "a", "b", "c", "d"]
    static let constants: [String: Double] = ["pi": Double.pi, "tau": JS.tau, "e": M_E]
    /// Where the baked curve starts in the buffer, right after the variables.
    static let curveSlot = variables.count
    /// The size of the buffer a formula is given: the variables, then the baked curve that `wav` reads.
    /// A formula without `wav` only reads the variables.
    static let environmentCount = variables.count + Curve.bakedCount

    /// A buffer for a formula: the variables as given (missing ones are 0), then the curve, or the sine without one.
    static func environment(_ values: [Double] = [], curve: [Double]? = nil) -> [Double] {
        var env = [Double](repeating: 0, count: variables.count)
        for i in 0..<Swift.min(values.count, variables.count) { env[i] = values[i] }
        if let curve = curve, curve.count == Curve.count {
            env += Curve.baked(curve)
        } else {
            env += Curve.bakedSine
        }
        return env
    }

    /// Whether a formula may read the curve.
    static func usesCurve(_ source: String) -> Bool {
        source.contains("wav")
    }

    static func compile(_ source: String) throws -> FormulaNode {
        if source.utf16.count > 300 {
            throw FormulaError(message: "Keep the formula under 300 characters.")
        }
        let parser = FormulaParser(tokens: tokenize(source))
        if parser.tokens.isEmpty {
            throw FormulaError(message: "Type a formula.")
        }
        let root = try parser.ternary()
        if let extra = parser.peek {
            throw FormulaError(message: "\"\(extra)\" does not fit here.")
        }
        return { env in
            let v = root(env)
            return v.isFinite ? v : 0
        }
    }

    /// Nil if the formula is fine, otherwise what is wrong with it.
    static func problem(in source: String) -> String? {
        do {
            _ = try compile(source)
            return nil
        } catch let error as FormulaError {
            return error.message
        } catch {
            return "This formula does not work."
        }
    }

    // MARK: Tokens

    private static func isDigit(_ c: Unicode.Scalar) -> Bool {
        c.value >= 48 && c.value <= 57
    }

    private static func isLetter(_ c: Unicode.Scalar) -> Bool {
        (c.value >= 65 && c.value <= 90) || (c.value >= 97 && c.value <= 122) || c.value == 95
    }

    private static func isSpace(_ c: Unicode.Scalar) -> Bool {
        switch c.value {
        case 9, 10, 11, 12, 13, 32, 0xA0, 0x1680, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF:
            return true
        case 0x2000...0x200A:
            return true
        default:
            return false
        }
    }

    static func tokenize(_ source: String) -> [String] {
        let s = Array(source.unicodeScalars)
        let n = s.count
        var tokens: [String] = []
        var i = 0

        func text(_ from: Int, _ to: Int) -> String {
            var view = String.UnicodeScalarView()
            view.append(contentsOf: s[from..<to])
            return String(view)
        }

        while i < n {
            let c = s[i]
            if isSpace(c) {
                i += 1
                continue
            }
            // A number: digits, optionally a point with digits after it, optionally an exponent.
            var j = i
            while j < n && isDigit(s[j]) { j += 1 }
            var end = -1
            if j + 1 < n && s[j] == "." && isDigit(s[j + 1]) {
                var k = j + 1
                while k < n && isDigit(s[k]) { k += 1 }
                end = k
            } else if j > i {
                end = j
            }
            if end >= 0 {
                if end < n && (s[end] == "e" || s[end] == "E") {
                    var k = end + 1
                    if k < n && (s[k] == "+" || s[k] == "-") { k += 1 }
                    if k < n && isDigit(s[k]) {
                        while k < n && isDigit(s[k]) { k += 1 }
                        end = k
                    }
                }
                tokens.append(text(i, end))
                i = end
                continue
            }
            if isLetter(c) {
                var k = i + 1
                while k < n && (isLetter(s[k]) || isDigit(s[k])) { k += 1 }
                tokens.append(text(i, k))
                i = k
                continue
            }
            if i + 1 < n {
                let d = s[i + 1]
                if (c == "&" && d == "&") || (c == "|" && d == "|")
                    || ((c == "<" || c == ">" || c == "=" || c == "!") && d == "=") {
                    tokens.append(text(i, i + 2))
                    i += 2
                    continue
                }
            }
            tokens.append(text(i, i + 1))
            i += 1
        }
        return tokens
    }
}

/// Reads the tokens with the same rules, and the same messages, as the web version.
final class FormulaParser {
    let tokens: [String]
    private var index = 0
    private var depth = 0

    init(tokens: [String]) {
        self.tokens = tokens
    }

    var peek: String? {
        index < tokens.count ? tokens[index] : nil
    }

    private func fail(_ message: String) -> FormulaError {
        FormulaError(message: message)
    }

    private func need(_ symbol: String) throws {
        guard let found = peek else {
            throw fail("The formula stops early, \"\(symbol)\" is missing.")
        }
        if found != symbol {
            throw fail("Expected \"\(symbol)\" before \"\(found)\".")
        }
        index += 1
    }

    private func atom() throws -> FormulaNode {
        guard let s = peek else {
            throw fail("The formula stops early.")
        }
        index += 1
        let first = s.unicodeScalars.first!
        if (first.value >= 48 && first.value <= 57) || first == "." {
            if s == "." {
                throw fail("\"\(s)\" is not a number.")
            }
            let v = Double(s.hasPrefix(".") ? "0" + s : s) ?? Double.infinity
            return { _ in v }
        }
        if s == "(" {
            let inner = try ternary()
            try need(")")
            return inner
        }
        let isName = (first.value >= 65 && first.value <= 90) || (first.value >= 97 && first.value <= 122) || first.value == 95
        if isName {
            if peek == "(" {
                guard let function = FormulaFunctions.table[s] else {
                    throw fail("There is no function \"\(s)\".")
                }
                index += 1
                var arguments: [FormulaNode] = []
                if peek != ")" {
                    arguments.append(try ternary())
                    while peek == "," {
                        index += 1
                        arguments.append(try ternary())
                    }
                }
                try need(")")
                if arguments.isEmpty {
                    throw fail("\(s)() needs a value.")
                }
                return function.node(arguments)
            }
            if let v = Formula.constants[s] {
                return { _ in v }
            }
            if let slot = Formula.variables.firstIndex(of: s) {
                return { env in env[slot] }
            }
            if FormulaFunctions.table[s] != nil {
                throw fail("\(s) needs brackets, like \(s)(x).")
            }
            throw fail("\"\(s)\" is not known here.")
        }
        throw fail("\"\(s)\" does not fit here.")
    }

    private func power() throws -> FormulaNode {
        let base = try atom()
        if peek == "^" {
            index += 1
            let exponent = try unary()
            return { env in JS.pow(base(env), exponent(env)) }
        }
        return base
    }

    private func unary() throws -> FormulaNode {
        if peek == "-" {
            index += 1
            let q = try unary()
            return { env in -q(env) }
        }
        if peek == "+" {
            index += 1
            return try unary()
        }
        if peek == "!" {
            index += 1
            let q = try unary()
            return { env in JS.truthy(q(env)) ? 0 : 1 }
        }
        return try power()
    }

    private typealias Operation = (Double, Double) -> Double

    private func chain(_ next: () throws -> FormulaNode, _ operations: [String: Operation]) throws -> FormulaNode {
        var left = try next()
        while let symbol = peek, let operation = operations[symbol] {
            index += 1
            let a = left
            let b = try next()
            left = { env in operation(a(env), b(env)) }
        }
        return left
    }

    private static let products: [String: Operation] = {
        var table: [String: Operation] = [:]
        table["*"] = { a, b in a * b }
        table["/"] = { a, b in JS.truthy(b) ? a / b : 0 }
        table["%"] = { a, b in JS.md(a, b) }
        return table
    }()
    private static let sums: [String: Operation] = [
        "+": { a, b in a + b },
        "-": { a, b in a - b }
    ]
    private static let comparisons: [String: Operation] = {
        var table: [String: Operation] = [:]
        table["<"] = { a, b in a < b ? 1 : 0 }
        table[">"] = { a, b in a > b ? 1 : 0 }
        table["<="] = { a, b in a <= b ? 1 : 0 }
        table[">="] = { a, b in a >= b ? 1 : 0 }
        table["=="] = { a, b in a == b ? 1 : 0 }
        table["!="] = { a, b in a != b ? 1 : 0 }
        return table
    }()
    private static let ands: [String: Operation] = [
        "&&": { a, b in JS.truthy(a) && JS.truthy(b) ? 1 : 0 }
    ]
    private static let ors: [String: Operation] = [
        "||": { a, b in JS.truthy(a) || JS.truthy(b) ? 1 : 0 }
    ]

    private func product() throws -> FormulaNode { try chain(unary, Self.products) }
    private func sum() throws -> FormulaNode { try chain(product, Self.sums) }
    private func comparison() throws -> FormulaNode { try chain(sum, Self.comparisons) }
    private func conjunction() throws -> FormulaNode { try chain(comparison, Self.ands) }
    private func disjunction() throws -> FormulaNode { try chain(conjunction, Self.ors) }

    func ternary() throws -> FormulaNode {
        depth += 1
        if depth > 60 {
            throw fail("Too many nested brackets.")
        }
        let condition = try disjunction()
        var result = condition
        if peek == "?" {
            index += 1
            let a = try ternary()
            try need(":")
            let b = try ternary()
            result = { env in JS.truthy(condition(env)) ? a(env) : b(env) }
        }
        depth -= 1
        return result
    }
}

/// Compiled formulas, shared between threads. A formula that does not compile counts as zero.
final class FormulaCache {
    static let shared = FormulaCache()
    private var nodes: [String: FormulaNode] = [:]
    private let lock = NSLock()

    func node(for source: String) -> FormulaNode {
        lock.lock()
        defer { lock.unlock() }
        if let known = nodes[source] { return known }
        if nodes.count > 200 { nodes.removeAll() }
        let node: FormulaNode = (try? Formula.compile(source)) ?? { _ in 0 }
        nodes[source] = node
        return node
    }
}
