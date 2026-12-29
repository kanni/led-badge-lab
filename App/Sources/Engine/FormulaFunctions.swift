import Foundation

/// A function of the formula language. Missing values arrive as "not a number", as in JavaScript.
struct FormulaFunction {
    typealias Body = (_ count: Int, _ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double

    var body: Body?
    /// Set for min and max, which take any number of values.
    var fold: ((Double, Double) -> Double)?
    /// Set for wav, which reads the curve of the design from the buffer.
    var readsCurve = false

    func node(_ arguments: [FormulaNode]) -> FormulaNode {
        let count = arguments.count
        let nan = Double.nan
        if readsCurve {
            let a = arguments[0]
            let slot = Formula.curveSlot
            return { env in Curve.read(env + slot, a(env)) }
        }
        if let fold = fold {
            if count == 1 {
                let a = arguments[0]
                return { env in a(env) }
            }
            if count == 2 {
                let a = arguments[0], b = arguments[1]
                return { env in fold(a(env), b(env)) }
            }
            return { env in
                var result = arguments[0](env)
                for index in 1..<count {
                    result = fold(result, arguments[index](env))
                }
                return result
            }
        }
        guard let f = body else { return { _ in 0 } }
        let a = arguments[0]
        if count == 1 {
            return { env in f(1, a(env), nan, nan, nan) }
        }
        let b = arguments[1]
        if count == 2 {
            return { env in f(2, a(env), b(env), nan, nan) }
        }
        let c = arguments[2]
        if count == 3 {
            return { env in f(3, a(env), b(env), c(env), nan) }
        }
        let d = arguments[3]
        return { env in f(count, a(env), b(env), c(env), d(env)) }
    }
}

enum FormulaFunctions {
    /// In the order shown in the formula reference.
    static let names = [
        "sin", "cos", "tan", "asin", "acos", "atan", "atan2", "abs", "sign", "floor", "ceil", "round",
        "sqrt", "exp", "log", "pow", "hypot", "min", "max", "mod", "fract", "clamp", "mix", "step",
        "smooth", "rad", "tri", "saw", "wav", "bxor", "band", "bor", "noise", "cells", "rnd"
    ]

    private static func one(_ f: @escaping (Double) -> Double) -> FormulaFunction {
        FormulaFunction(body: { _, a, _, _, _ in f(a) }, fold: nil)
    }

    private static func make(_ f: @escaping FormulaFunction.Body) -> FormulaFunction {
        FormulaFunction(body: f, fold: nil)
    }

    private static func bits(_ f: @escaping (Int32, Int32) -> Int32) -> FormulaFunction {
        FormulaFunction(body: { _, a, b, _, _ in Double(f(JS.toInt32(a), JS.toInt32(b))) }, fold: nil)
    }

    static let table: [String: FormulaFunction] = {
        var table: [String: FormulaFunction] = [:]
        table["sin"] = one { sin($0) }
        table["cos"] = one { cos($0) }
        table["tan"] = one { tan($0) }
        table["asin"] = one { asin($0) }
        table["acos"] = one { acos($0) }
        table["atan"] = one { atan($0) }
        table["atan2"] = make { _, a, b, _, _ in atan2(a, b) }
        table["abs"] = one { abs($0) }
        table["sign"] = one { JS.sign($0) }
        table["floor"] = one { $0.rounded(.down) }
        table["ceil"] = one { $0.rounded(.up) }
        table["round"] = one { JS.round($0) }
        table["sqrt"] = one { sqrt(JS.max(0, $0)) }
        table["exp"] = one { exp($0) }
        table["log"] = one { log($0) }
        table["pow"] = make { _, a, b, _, _ in JS.pow(a, b) }
        table["hypot"] = make { n, a, b, _, _ in JS.hypot(a, n > 1 ? b : 0) }
        table["min"] = FormulaFunction(body: nil, fold: { a, b in JS.min(a, b) })
        table["max"] = FormulaFunction(body: nil, fold: { a, b in JS.max(a, b) })
        table["mod"] = make { _, a, b, _, _ in JS.md(a, b) }
        table["fract"] = one { $0 - $0.rounded(.down) }
        table["clamp"] = make { n, v, a, b, _ in JS.clamp(v, n > 1 ? a : 0, n > 2 ? b : 1) }
        table["mix"] = make { _, a, b, k, _ in a + (b - a) * k }
        table["step"] = make { _, e, v, _, _ in v >= e ? 1 : 0 }
        table["smooth"] = make { _, a, b, v, _ in
            let width = JS.truthy(b - a) ? b - a : 1
            return JS.smooth(JS.clamp((v - a) / width, 0, 1))
        }
        table["rad"] = one { $0 * JS.tau / 360 }
        table["tri"] = one { 4 * abs($0 - ($0 + 0.5).rounded(.down)) - 1 }
        table["saw"] = one { 2 * ($0 - ($0 + 1e-9).rounded(.down)) - 1 }
        table["wav"] = FormulaFunction(body: nil, fold: nil, readsCurve: true)
        table["bxor"] = bits { $0 ^ $1 }
        table["band"] = bits { $0 & $1 }
        table["bor"] = bits { $0 | $1 }
        table["noise"] = make { n, x, y, z, p in JS.noise(x, n > 1 ? y : 0, n > 2 ? z : 0, n > 3 ? p : 0) }
        table["cells"] = make { n, x, y, t, _ in JS.cells(x, y, n > 2 ? t : 0) }
        table["rnd"] = make { n, a, b, c, _ in
            JS.hash((a + 1e-6).rounded(.down), ((n > 1 ? b : 0) + 1e-6).rounded(.down), ((n > 2 ? c : 0) + 1e-6).rounded(.down))
        }
        return table
    }()
}
