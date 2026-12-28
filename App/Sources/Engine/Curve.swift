import Foundation

/// The curve of a design: one period of a wave as 24 values from -1 to 1. Value i sits at phase i / 24,
/// so the sine and the triangle have a point on each crest and reach 1 and -1.
/// The formula function `wav(p)` reads it.
enum Curve {
    static let count = 24

    enum Shape: String, CaseIterable {
        case sine, triangle, saw, square, pulse, steps
    }

    private static func round3(_ v: Double) -> Double {
        // Adding zero turns a negative zero into a plain one.
        JS.fixed(JS.clamp(v, -1, 1), 3) + 0
    }

    /// 24 values, -1 to 1, rounded to 3 decimals.
    static func table(_ shape: Shape) -> [Double] {
        (0..<count).map { i in
            let u = Double(i) / Double(count)
            let v: Double
            switch shape {
            case .sine: v = sin(JS.tau * u)
            case .triangle: v = 2 / Double.pi * asin(sin(JS.tau * u))
            // From -1 at the first point to 1 at the last; the drop back is between the last and the first.
            case .saw: v = 2 * Double(i) / Double(count - 1) - 1
            case .square: v = u < 0.5 ? 1 : -1
            case .pulse: v = u < 0.25 ? 1 : -1
            case .steps: v = (u * 4).rounded(.down) / 1.5 - 1
            }
            return round3(v)
        }
    }

    /// What `wav` reads when a design has no curve of its own.
    static let sine = table(.sine)

    /// Steffen's tangent at a point: no overshoot, and a flat run stays flat.
    @inline(__always)
    private static func tangent(_ before: Double, _ here: Double, _ after: Double) -> Double {
        let d0 = here - before, d1 = after - here
        if d0 * d1 <= 0 { return 0 }
        let m = Swift.min(2 * abs(d0), 2 * abs(d1), abs(d0 + d1) / 2)
        return d0 < 0 ? -m : m
    }

    /// The curve at a phase. It repeats with period 1 and never leaves -1 to 1.
    static func value(_ table: [Double], at phase: Double) -> Double {
        let n = table.count
        guard n > 0, phase.isFinite else { return 0 }
        let f = (phase - phase.rounded(.down)) * Double(n)
        let whole = f.rounded(.down)
        let u = f - whole
        // f lies between 0 and n. Rounding can make it n itself, which is point 0 again.
        let i = Int(whole) % n
        let before = table[(i + n - 1) % n], c0 = table[i], c1 = table[(i + 1) % n], after = table[(i + 2) % n]
        let m0 = tangent(before, c0, c1), m1 = tangent(c0, c1, after)
        let u2 = u * u, u3 = u2 * u
        let h0: Double = 2 * u3 - 3 * u2 + 1
        let h1: Double = u3 - 2 * u2 + u
        let h2: Double = 3 * u2 - 2 * u3
        let h3: Double = u3 - u2
        let y: Double = h0 * c0 + h1 * m0 + h2 * c1 + h3 * m1
        return y < -1 ? -1 : y > 1 ? 1 : y
    }

    /// One pass of (1, 2, 1) / 4 around the period.
    static func smoothed(_ table: [Double]) -> [Double] {
        let n = table.count
        guard n > 0 else { return table }
        var result = table
        for i in 0..<n {
            let before: Double = table[(i + n - 1) % n], after: Double = table[(i + 1) % n]
            let sum: Double = before + 2 * table[i] + after
            result[i] = round3(sum / 4)
        }
        return result
    }

    /// Nil unless these are exactly 24 finite values. They are clamped to -1...1 and rounded to 3 decimals.
    static func cleaned(_ table: [Double]) -> [Double]? {
        guard table.count == count, table.allSatisfy({ $0.isFinite }) else { return nil }
        return table.map(round3)
    }

    // MARK: The brush

    /// How far the pull of the brush reaches, in points.
    static let brushWidth = 0.07 * Double(count)

    /// The soft brush. `start` is the table at touch-down; `path` is the whole stroke so far,
    /// phase 0...1 (wraps when it leaves the range) and value -1...1 (clamped).
    /// Every point the finger passed takes the finger's height. The points beside the stroke follow its nearer end,
    /// less the further away they are. All of it is measured from `start`, so nothing piles up while the finger rests.
    static func brushed(_ start: [Double], path: [(phase: Double, value: Double)]) -> [Double] {
        let n = start.count
        let points = path.filter { $0.phase.isFinite && $0.value.isFinite }
        guard n > 0, let first = points.first else { return start.map(round3) }
        var target = [Double](repeating: 0, count: n)
        var covered = [Bool](repeating: false, count: n)
        var any = false
        var f0 = first.phase * Double(n), v0 = JS.clamp(first.value, -1, 1)
        for point in points {
            let f1 = point.phase * Double(n), v1 = JS.clamp(point.value, -1, 1)
            let low = Swift.min(f0, f1), high = Swift.max(f0, f1)
            // A stroke longer than a whole period covers every point once.
            let from = (low - 0.5).rounded(.up), to = Swift.min((high + 0.5).rounded(.down), from + Double(n - 1))
            if abs(from) < 1e9, from <= to {
                for step in Int(from)...Int(to) {
                    let u = f1 == f0 ? 1 : JS.clamp((Double(step) - f0) / (f1 - f0), 0, 1)
                    let i = ((step % n) + n) % n
                    target[i] = v0 + (v1 - v0) * u
                    covered[i] = true
                    any = true
                }
            }
            f0 = f1
            v0 = v1
        }
        guard any else { return start.map(round3) }
        let sigma = 0.07 * Double(n)
        var result = start
        for j in 0..<n {
            if covered[j] {
                result[j] = round3(target[j])
                continue
            }
            // The nearest covered point on each side, going around the period.
            var back = 1, ahead = 1
            while !covered[(j - back + n) % n] { back += 1 }
            while !covered[(j + ahead) % n] { ahead += 1 }
            let d = Double(Swift.min(back, ahead))
            let end: Int = back <= ahead ? (j - back + n) % n : (j + ahead) % n
            let pull: Double = exp(-d * d / (sigma * sigma))
            let moved: Double = target[end] - start[end]
            result[j] = round3(start[j] + pull * moved)
        }
        return result
    }

    // MARK: The table the formulas read

    /// `wav` reads the curve from a table of this many steps, with straight lines between them.
    static let steps = 1024
    /// The slots a baked table takes: one for every step, the end, and one more for a phase of exactly 1.
    static let bakedCount = steps + 2

    static func bake(_ table: [Double], into slots: UnsafeMutablePointer<Double>) {
        for k in 0...steps {
            slots[k] = value(table, at: Double(k) / Double(steps))
        }
        // Phase 1 is phase 0.
        slots[steps] = slots[0]
        slots[steps + 1] = slots[0]
    }

    static func baked(_ table: [Double]) -> [Double] {
        var result = [Double](repeating: 0, count: bakedCount)
        result.withUnsafeMutableBufferPointer { bake(table, into: $0.baseAddress!) }
        return result
    }

    static let bakedSine = baked(sine)

    /// The baked curve at a phase. This is `wav`.
    @inline(__always)
    static func read(_ slots: UnsafePointer<Double>, _ phase: Double) -> Double {
        let p = phase - phase.rounded(.down)
        // Not a number, or endless: no value.
        guard p >= 0 else { return 0 }
        let f = p * Double(steps)
        let i = Int(f)
        return slots[i] + (slots[i + 1] - slots[i]) * (f - Double(i))
    }
}
