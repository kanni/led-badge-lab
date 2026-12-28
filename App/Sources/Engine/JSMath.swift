import Foundation

/// Number rules of the original JavaScript, reproduced exactly so that every pattern
/// looks the same as it did in the web version.
enum JS {
    static let tau = 2 * Double.pi

    static func truthy(_ v: Double) -> Bool {
        v != 0 && !v.isNaN
    }

    /// The same as `v | 0`.
    static func toInt32(_ v: Double) -> Int32 {
        guard v.isFinite else { return 0 }
        let whole = v.rounded(.towardZero)
        let wrapped = fmod(whole, 4294967296.0)
        return Int32(truncatingIfNeeded: Int64(wrapped))
    }

    /// A fixed pseudo random number from 0 up to 1 for three whole numbers. Uses 32 bit overflow.
    static func hash(_ i: Double, _ j: Double, _ k: Double = 0) -> Double {
        let a = UInt32(bitPattern: toInt32(i)) &* 374761393
        let b = UInt32(bitPattern: toInt32(j)) &* 668265263
        let c = UInt32(bitPattern: toInt32(Double(toInt32(k)) + 11)) &* 1274126177
        var h = a ^ b ^ c
        h = (h ^ (h >> 13)) &* 1103515245
        h = (h ^ (h >> 16)) &* 2246822519
        return Double(h ^ (h >> 15)) / 4294967296
    }

    /// Remainder that is never negative for a positive divisor.
    static func md(_ a: Double, _ b: Double) -> Double {
        truthy(b) ? a - b * (a / b).rounded(.down) : 0
    }

    static func min(_ a: Double, _ b: Double) -> Double {
        if a.isNaN || b.isNaN { return .nan }
        return a < b ? a : b
    }

    static func max(_ a: Double, _ b: Double) -> Double {
        if a.isNaN || b.isNaN { return .nan }
        return a > b ? a : b
    }

    static func clamp(_ v: Double, _ a: Double, _ b: Double) -> Double {
        min(b, max(a, v))
    }

    static func smooth(_ v: Double) -> Double {
        v * v * (3 - 2 * v)
    }

    /// Math.round: halves go up.
    static func round(_ v: Double) -> Double {
        let low = v.rounded(.down)
        return v - low >= 0.5 ? low + 1 : low
    }

    static func sign(_ v: Double) -> Double {
        v > 0 ? 1 : v < 0 ? -1 : v
    }

    /// Math.hypot as the JavaScript engine computes it, which is not always what C gives.
    static func hypot(_ a: Double, _ b: Double) -> Double {
        hypot(a, b, 0, count: 2)
    }

    static func hypot(_ a: Double, _ b: Double, _ c: Double, count: Int = 3) -> Double {
        let x = abs(a), y = abs(b), z = count > 2 ? abs(c) : 0
        var largest = x
        if y > largest { largest = y }
        if z > largest { largest = z }
        if x == .infinity || y == .infinity || z == .infinity { return .infinity }
        if x.isNaN || y.isNaN || z.isNaN { return .nan }
        if largest == 0 { return 0 }
        var sum = 0.0, compensation = 0.0
        let parts = count > 2 ? [x, y, z] : [x, y]
        for part in parts {
            let n = part / largest
            let summand = n * n - compensation
            let preliminary = sum + summand
            compensation = (preliminary - sum) - summand
            sum = preliminary
        }
        return sum.squareRoot() * largest
    }

    /// Math.pow, which differs from C for a base of 1 or -1.
    static func pow(_ a: Double, _ b: Double) -> Double {
        if b.isNaN { return .nan }
        if b.isInfinite && abs(a) == 1 { return .nan }
        return Foundation.pow(a, b)
    }

    /// The number that `v.toFixed(digits)` would give when read back: the nearest decimal to the
    /// exact value of `v`, with an exact half going up. Worked out without printing, because the
    /// system's number formatting rounds the short written form instead of the exact value.
    static func fixed(_ v: Double, _ digits: Int) -> Double {
        guard v.isFinite else { return v }
        if v < 0 { return -fixed(-v, digits) }
        var scale = 1.0
        for _ in 0..<digits { scale *= 10 }
        guard v * scale < 4503599627370496 else { return v }
        var whole = (v * scale).rounded(.down)
        // The rest of v * scale beyond `whole`, from the exact product.
        var rest = fma(v, scale, -whole)
        if rest < 0 {
            whole -= 1
            rest = fma(v, scale, -whole)
        } else if rest >= 1 {
            whole += 1
            rest = fma(v, scale, -whole)
        }
        return (rest >= 0.5 ? whole + 1 : whole) / scale
    }

    static func noise(_ x: Double, _ y: Double, _ z: Double, _ p: Double) -> Double {
        let i = x.rounded(.down), j = y.rounded(.down), k = z.rounded(.down)
        let a = smooth(x - i), b = smooth(y - j), c = smooth(z - k)
        let q = p >= 1 ? round(p) : 0
        func layer(_ n: Double) -> Double {
            let kk = truthy(q) ? md(n, q) : n
            let low = hash(i, j, kk) * (1 - a) + hash(i + 1, j, kk) * a
            let high = hash(i, j + 1, kk) * (1 - a) + hash(i + 1, j + 1, kk) * a
            return low * (1 - b) + high * b
        }
        return layer(k) * (1 - c) + layer(k + 1) * c
    }

    static func cells(_ x: Double, _ y: Double, _ t: Double) -> Double {
        let i = x.rounded(.down), j = y.rounded(.down)
        var m = 9.0
        for a in -1...1 {
            for b in -1...1 {
                let ia = i + Double(a), jb = j + Double(b)
                let px = ia + 0.5 + 0.4 * sin(tau * (t + hash(ia, jb, 1)))
                let py = jb + 0.5 + 0.4 * cos(tau * (t + hash(ia, jb, 2)))
                m = min(m, hypot(x - px, y - py))
            }
        }
        return m
    }
}
