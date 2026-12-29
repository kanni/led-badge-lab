import Foundation

/// The value of a pattern at any LED and time, before it is turned into on or off.
final class PatternSignal {
    private struct Compiled {
        let f: FormulaNode
        let op: Int
        let m: Double
        let v: [Double]
    }

    private let layers: [Compiled]
    private let g: PatternSettings
    private let rotation: Double
    private let pulse: Double
    private let env: UnsafeMutablePointer<Double>

    init(layers: [Layer], settings: PatternSettings) {
        self.layers = layers.filter { $0.on }.map { layer in
            var v = layer.v
            while v.count < 4 { v.append(0) }
            return Compiled(f: FormulaCache.shared.node(for: layer.src), op: layer.op, m: layer.amt, v: v)
        }
        g = settings
        rotation = settings.rot * JS.tau / 360
        pulse = settings.pulse ?? 0
        env = UnsafeMutablePointer<Double>.allocate(capacity: Formula.environmentCount)
        env.initialize(repeating: 0, count: Formula.variables.count)
        // The curve follows the variables. It is only worked out when a layer reads it.
        let slots = env + Formula.curveSlot
        if layers.contains(where: { $0.on && Formula.usesCurve($0.src) }) {
            if let curve = settings.curve, curve.count == Curve.count {
                Curve.bake(curve, into: slots)
            } else {
                Curve.bakedSine.withUnsafeBufferPointer { slots.initialize(from: $0.baseAddress!, count: Curve.bakedCount) }
            }
        } else {
            slots.initialize(repeating: 0, count: Curve.bakedCount)
        }
    }

    deinit {
        env.deallocate()
    }

    /// x from 0 to 43, y from 0 to 10, t from 0 to 1.
    func value(_ px: Double, _ py: Double, _ time: Double) -> Double {
        var t = time
        if g.mv != 1 {
            t = t == 1 ? 1 : JS.md(Double(g.mv) * t, 1)
        }
        var x = px - 21.5 - g.px
        var y = py - 5 - g.py
        let q = rotation + JS.tau * g.spin * t
        if q != 0 {
            let c = cos(q), s = sin(q)
            let turned = x * c + y * s
            y = y * c - x * s
            x = turned
        }
        if pulse != 0 {
            let zoom = g.zoom * (1 + pulse * sin(JS.tau * t))
            x /= zoom
            y /= zoom
        } else {
            x /= g.zoom
            y /= g.zoom
        }
        if g.sym == 1 || g.sym == 2 { x = -abs(x) }
        if g.sym == 2 { y = -abs(y) }
        if g.sym == 3 {
            let r = JS.hypot(x, y), w = JS.tau / 6
            let h = abs(JS.md(atan2(y, x) + w / 2, w) - w / 2)
            x = r * cos(h)
            y = r * sin(h)
        }
        var o = 0.0
        var first = true
        env[6] = t
        for layer in layers {
            env[0] = x
            env[1] = y
            env[2] = x / 21.5
            env[3] = y / 5
            env[4] = JS.hypot(x, y)
            env[5] = atan2(y, x)
            env[7] = layer.v[0]
            env[8] = layer.v[1]
            env[9] = layer.v[2]
            env[10] = layer.v[3]
            let v = layer.f(UnsafePointer(env))
            if layer.op == Layer.bend {
                x += v * layer.m * 6
                y += v * layer.m * 3
                continue
            }
            let w = v * layer.m
            if first {
                o = w
                first = false
                continue
            }
            switch layer.op {
            case 0: o = o + w
            case 1: o = o * w
            case 2: o = JS.max(o, w)
            case 3: o = JS.min(o, w)
            default: o = abs(o - w) - 0.5
            }
        }
        return o * g.gain
    }
}

enum PatternRender {
    /// Whether a signal value lights the LED at x, y.
    static func lit(_ v: Double, _ x: Int, _ y: Int, _ g: PatternSettings) -> Bool {
        let on: Bool
        switch g.mode {
        case 0:
            on = v > g.level
        case 1:
            on = abs(v - g.level) < g.w
        case 2:
            let bands = (v - g.level) * g.k + 1e-9
            on = bands - bands.rounded(.down) < g.w
        default:
            let threshold: Double = (Badge.bayer[(y & 3) * 4 + (x & 3)] + 0.5) / 16
            let shade: Double = (v - g.level + 1) / 2
            on = shade > threshold
        }
        return on != g.inv
    }

    /// The brightness a signal value gives an LED, 0 to 15: the same four outputs as `lit`, with soft edges.
    static func shade(_ v: Double, _ g: PatternSettings) -> UInt8 {
        var s: Double
        switch g.mode {
        case 0:
            s = 0.5 + (v - g.level) / 0.8
        case 1:
            s = 1.5 - abs(v - g.level) / g.w
        case 2:
            let bands = (v - g.level) * g.k + 1e-9
            var away = abs(bands - bands.rounded(.down) - g.w / 2)
            away = min(away, 1 - away)
            s = 1.5 - 2 * away / g.w
        default:
            s = (v - g.level + 1) / 2
        }
        s = min(max(s, 0), 1)
        if g.inv { s = 1 - s }
        return UInt8(min(max(Shade.level(forGrey: s).rounded(), 0), 15))
    }

    static func shades(_ signal: PatternSignal, _ g: PatternSettings, at t: Double) -> Shades {
        var out = Shade.dark
        for x in 0..<Badge.width {
            for y in 0..<Badge.height {
                out[x * Badge.height + y] = shade(signal.value(Double(x), Double(y), t), g)
            }
        }
        return out
    }

    static func frame(_ signal: PatternSignal, _ g: PatternSettings, at t: Double) -> Frame {
        var frame = Frame(repeating: 0, count: Badge.width)
        for x in 0..<Badge.width {
            var column: UInt16 = 0
            for y in 0..<Badge.height where lit(signal.value(Double(x), Double(y), t), x, y, g) {
                column |= 1 << UInt16(y)
            }
            frame[x] = column
        }
        return frame
    }

    /// Signal values at a spread of moments, used to find the level for a wanted share of lit LEDs.
    struct Samples {
        var values: [Double] = []
        var xs: [Int] = []
        var ys: [Int] = []
    }

    static func samples(layers: [Layer], settings g: PatternSettings) -> Samples {
        let signal = PatternSignal(layers: layers, settings: g)
        var result = Samples()
        let moments: [Double] = g.still != 0 ? [g.at] : [0, 0.13, 0.29, 0.41, 0.57, 0.71, 0.88]
        for t in moments {
            for x in 0..<Badge.width {
                for y in 0..<Badge.height {
                    result.values.append(signal.value(Double(x), Double(y), t))
                    result.xs.append(x)
                    result.ys.append(y)
                }
            }
        }
        return result
    }

    /// The level, or band width, that lights the wanted share of the badge, 0 to 1.
    static func tuned(_ samples: Samples, settings g: PatternSettings, want: Double) -> Double {
        var q = g
        let control = g.amountControl
        let up = g.usesBandWidth != g.inv
        var a = control.low, b = control.high
        let total = Double(samples.values.count)
        for _ in 0..<11 {
            q.amountValue = (a + b) / 2
            var count = 0
            for i in 0..<samples.values.count where lit(samples.values[i], samples.xs[i], samples.ys[i], q) {
                count += 1
            }
            if (Double(count) / total > want) == up {
                b = q.amountValue
            } else {
                a = q.amountValue
            }
        }
        return JS.fixed((a + b) / 2, 2)
    }

    static func tuned(layers: [Layer], settings g: PatternSettings, want: Double) -> Double {
        tuned(samples(layers: layers, settings: g), settings: g, want: want)
    }
}
