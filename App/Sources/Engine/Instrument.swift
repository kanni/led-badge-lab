import Foundation

/// One way to sweep the curve over the badge.
struct Geometry: Equatable {
    let key: String
    let name: String
}

extension Geometry {
    /// The formula of the layer. It reads the curve with `wav`.
    var source: String { Instrument.patches[key]?.source ?? "" }
    /// The values of a, b, c and d a new layer starts with.
    var start: [Double] { Instrument.patches[key]?.start ?? [0, 0, 0, 0] }
    /// The stock function the layer is filed under. Its sliders give the ranges of a, b, c and d,
    /// and an app that does not know `wav` shows that function in place of the layer.
    var layerKey: String { Instrument.patches[key]?.layerKey ?? "custom" }
    /// A new layer of this kind.
    var layer: Layer { Layer(layerKey, start, src: source) }
}

/// The pattern as an instrument: one curve, swept over the badge by one layer, and a few switches.
enum Instrument {
    struct Patch {
        let layerKey: String
        let source: String
        let start: [Double]
    }

    static let geometries: [Geometry] = [
        Geometry(key: "lines", name: "Lines"),
        Geometry(key: "rings", name: "Rings"),
        Geometry(key: "rays", name: "Rays"),
        Geometry(key: "spiral", name: "Spiral"),
        Geometry(key: "diamonds", name: "Diamonds"),
        Geometry(key: "boxes", name: "Boxes"),
        Geometry(key: "checks", name: "Checks"),
        Geometry(key: "plasma", name: "Plasma"),
        Geometry(key: "cells", name: "Cells")
    ]

    /// The start values all lie inside the slider ranges of the stock function, so the cleaner keeps them.
    static let patches: [String: Patch] = [
        "lines": Patch(layerKey: "wave", source: "wav((x*cos(rad(b)) + y*sin(rad(b)))/a - c*t + d)", start: [16, 0, 1, 0]),
        "rings": Patch(layerKey: "rings", source: "wav(hypot(x - c, y*d)/a - b*t)", start: [12, 1, 0, 1]),
        "rays": Patch(layerKey: "rays", source: "wav(a*atan2(y, x - c)/tau - b*t)", start: [3, 1, 0, 0]),
        "spiral": Patch(layerKey: "rays", source: "wav(a*atan2(y, x)/tau + hypot(x, y)/c - b*t)", start: [2, 1, 14, 0]),
        "diamonds": Patch(layerKey: "rings", source: "wav((abs(x) + abs(y)*d)/a - b*t)", start: [12, 1, 0, 1.5]),
        "boxes": Patch(layerKey: "rings", source: "wav(max(abs(x), abs(y)*d)/a - b*t)", start: [10, 1, 0, 2]),
        "checks": Patch(layerKey: "checks", source: "wav((floor((x + .25)/a) + floor((y + .25)/b))/d - c*t)", start: [5.5, 5.5, 1, 2]),
        "plasma": Patch(layerKey: "noise", source: "wav(c*noise(x/a + 31, y/b, 2*t, 2) + d*t)", start: [9, 4.5, 3, 1]),
        "cells": Patch(layerKey: "cells", source: "wav(cells(x/a + 3, y/a, c*t)*d - b*t)", start: [8, 1, 1, 2])
    ]

    private static let geometryBySource: [String: Geometry] = Dictionary(
        uniqueKeysWithValues: geometries.map { ($0.source, $0) })

    static func geometry(named key: String) -> Geometry? {
        geometries.first { $0.key == key }
    }

    /// The stock layers that are built on a sine, and their formula with the curve in its place.
    /// With a sine as the curve they look the same.
    static let carriers: [String: String] = [
        "wave": "wav((x*cos(rad(b)) + y*sin(rad(b)))/a - c*t + d/tau)",
        "rings": "wav(hypot(x - c, y*d)/a - b*t)",
        "rays": "wav((a*atan2(y, x - c) + d*hypot(x - c, y)/5)/tau - b*t)",
        "scope": "1 - abs(y - a*wav(x/b - c*t)*cos(pi*x/88))/d"
    ]

    // MARK: Ripple

    /// The layer the RIPPLE switch adds: noise that bends the layers after it.
    static let rippleLayer = Layer("noise", [10, 5, 8, 1], op: Layer.bend, amt: 0.5)

    /// Whether the pattern starts with a ripple: a stock noise layer that bends, whatever its values.
    static func hasRippleLayer(_ design: Design) -> Bool {
        guard let first = design.ls.first else { return false }
        return first.f == rippleLayer.f && first.op == Layer.bend && first.src == rippleLayer.src
    }

    /// The layers without the ripple.
    private static func body(of design: Design) -> ArraySlice<Layer> {
        hasRippleLayer(design) ? design.ls.dropFirst() : design.ls[...]
    }

    // MARK: Geometry and curve

    /// Nil when the pattern is not an instrument patch: one layer that sweeps the curve, with or without a ripple before it.
    static func geometry(of design: Design) -> Geometry? {
        let layers = body(of: design)
        guard layers.count == 1, let layer = layers.first, layer.on, layer.op != Layer.bend else { return nil }
        return geometryBySource[layer.src]
    }

    /// Replaces the layers by one layer that sweeps the curve. The settings, the curve and a ripple stay.
    static func setGeometry(_ geometry: Geometry, in design: inout Design) {
        guard patches[geometry.key] != nil else { return }
        let ripple = hasRippleLayer(design) ? design.ls.first : nil
        design.ls = (ripple.map { [$0] } ?? []) + [geometry.layer]
    }

    private static func isStockSine(_ layer: Layer) -> Bool {
        carriers[layer.f] != nil && layer.src == LayerFunction.named(layer.f).source
    }

    /// Whether the curve can be shaped: a layer that is switched on reads it, or would after `setCurve`
    /// (a stock wave, rings, rays or scope layer).
    static func canShape(_ design: Design) -> Bool {
        design.ls.contains { $0.on && (Formula.usesCurve($0.src) || isStockSine($0)) }
    }

    /// The curve of the design, or the sine it has without one.
    static func curve(of design: Design) -> [Double] {
        if let curve = design.g.curve, curve.count == Curve.count { return curve }
        return Curve.sine
    }

    /// Stores the curve, and gives stock sine layers the curve in place of their sine.
    /// A table that is not 24 finite values changes nothing.
    static func setCurve(_ table: [Double], in design: inout Design) {
        guard let cleaned = Curve.cleaned(table) else { return }
        for i in design.ls.indices where isStockSine(design.ls[i]) {
            design.ls[i].src = carriers[design.ls[i].f] ?? design.ls[i].src
        }
        design.g.curve = cleaned
    }

    // MARK: Switches

    enum Modifier: String, CaseIterable {
        case mirror, twist, ripple, pulse, invert
    }

    /// What the switches set when they turn something on.
    static let patternPulse = 0.25
    static let solidWobble = 22.0
    static let solidPulse = 0.45

    static func isAvailable(_ modifier: Modifier, in design: Design) -> Bool {
        switch design.kind {
        case .text:
            return modifier == .invert
        case .solid:
            return true
        case .pattern:
            if modifier == .ripple { return hasRippleLayer(design) || design.ls.count < 6 }
            return true
        }
    }

    static func isOn(_ modifier: Modifier, in design: Design) -> Bool {
        guard isAvailable(modifier, in: design) else { return false }
        if modifier == .invert { return design.isInverted }
        if design.isSolid {
            let o = design.o
            switch modifier {
            case .mirror: return o.mir
            case .twist: return o.sz != 0
            case .ripple: return o.wob != 0
            default: return o.pulse != 0
            }
        }
        let g = design.g
        switch modifier {
        case .mirror: return g.sym != 0
        case .twist: return g.spin != 0
        case .ripple: return hasRippleLayer(design) && design.ls[0].on
        default: return (g.pulse ?? 0) != 0
        }
    }

    /// Turns a switch on or off. MIRROR of a pattern steps through its four states.
    static func toggle(_ modifier: Modifier, in design: inout Design) {
        guard isAvailable(modifier, in: design) else { return }
        let on = isOn(modifier, in: design)
        if modifier == .invert {
            design.isInverted = !on
            return
        }
        if design.isSolid {
            switch modifier {
            case .mirror: design.o.mir = !on
            case .twist: design.o.sz = on ? 0 : 1
            case .ripple: design.o.wob = on ? 0 : solidWobble
            default: design.o.pulse = on ? 0 : solidPulse
            }
            return
        }
        switch modifier {
        case .mirror:
            design.g.sym = (design.g.sym + 1) % PatternSettings.symmetries.count
        case .twist:
            design.g.spin = on ? 0 : 1
        case .pulse:
            design.g.pulse = on ? nil : patternPulse
        default:
            if !hasRippleLayer(design) {
                design.ls.insert(rippleLayer, at: 0)
            } else if !on {
                design.ls[0].on = true
            } else if design.ls[0] == rippleLayer && design.ls.count > 1 {
                // Exactly the layer the switch added: it goes again.
                design.ls.removeFirst()
            } else {
                // A ripple with values of its own is kept for the next time.
                design.ls[0].on = false
            }
        }
    }

    /// Short text for the state of a switch.
    static func detail(_ modifier: Modifier, in design: Design) -> String {
        if modifier == .mirror && design.kind == .pattern {
            return ["OFF", "L-R", "4 SIDES", "KALEIDO"][min(max(design.g.sym, 0), 3)]
        }
        return isOn(modifier, in: design) ? "ON" : "OFF"
    }

    // MARK: Output

    static let patternOutputs = ["SOLID", "OUTLINE", "BANDS", "DITHER"]
    static let solidOutputs = ["OUTLINE", "DOTTED", "SHOWN", "SOLID"]

    /// 3D: outline with the far edges hidden, dotted or shown, then the filled surface.
    private static func solidOutput(_ o: SolidSettings) -> Int {
        o.fill == 1 && o.solid.canFill ? 3 : min(max(o.back, 0), 2)
    }

    /// The name of the output. Text has none.
    static func outputName(_ design: Design) -> String {
        switch design.kind {
        case .pattern: return patternOutputs[min(max(design.g.mode, 0), 3)]
        case .solid: return solidOutputs[solidOutput(design.o)]
        case .text: return ""
        }
    }

    static func stepOutput(in design: inout Design) {
        switch design.kind {
        case .pattern:
            design.g.mode = (design.g.mode + 1) % PatternSettings.modes.count
        case .solid:
            var next = solidOutput(design.o) + 1
            if next > 3 || (next == 3 && !design.o.solid.canFill) { next = 0 }
            design.o.fill = next == 3 ? 1 : 0
            design.o.back = next == 3 ? 0 : next
        case .text:
            break
        }
    }

    // MARK: Amount

    /// The share of the badge the pattern lights, 0 to 1, over the same moments the Amount setting uses.
    static func litShare(_ design: Design) -> Double {
        let samples = PatternRender.samples(layers: design.ls, settings: design.g)
        guard !samples.values.isEmpty else { return 0 }
        var count = 0
        for i in 0..<samples.values.count where PatternRender.lit(samples.values[i], samples.xs[i], samples.ys[i], design.g) {
            count += 1
        }
        return Double(count) / Double(samples.values.count)
    }

    /// For the end of a stroke on the curve: the level stays where it is unless the badge went dark or full.
    /// Then it is tuned to light the wanted share. Returns whether it changed anything.
    @discardableResult
    static func rescueLevel(in design: inout Design, want: Double = 0.3) -> Bool {
        let share = litShare(design)
        guard share < 0.02 || share > 0.98 else { return false }
        let tuned = PatternRender.tuned(layers: design.ls, settings: design.g, want: want)
        guard tuned != design.g.amountValue else { return false }
        design.g.amountValue = tuned
        return true
    }

    // MARK: Presets

    private static func preset(_ name: String, _ key: String, _ shape: Curve.Shape, _ values: [Double] = [],
                               ripple: Bool = false, _ change: (inout PatternSettings) -> Void = { _ in }) -> (name: String, design: Design) {
        var design = Design()
        design.kind = .pattern
        var layer = (geometry(named: key) ?? geometries[0]).layer
        for (i, v) in values.enumerated() where i < layer.v.count { layer.v[i] = v }
        design.ls = (ripple ? [rippleLayer] : []) + [layer]
        var g = PatternSettings()
        g.level = 0
        change(&g)
        g.n = name
        g.curve = Curve.table(shape)
        design.g = g
        return (name, design)
    }

    /// New instrument presets (name + ready design), shown before the app's own presets.
    /// The smooth ones start in dithered shades, where the whole curve shows as brightness.
    static let presets: [(name: String, design: Design)] = [
        preset("Sweep", "lines", .sine, [16, -25]) { $0.mode = 3 },
        preset("Sonar", "rings", .pulse, [13]),
        preset("Fan", "rays", .triangle, [4]) { $0.level = 0.1; $0.mode = 3 },
        preset("Snail", "spiral", .saw) { $0.level = 0.1; $0.mode = 3 },
        preset("Facets", "diamonds", .steps) { $0.mode = 3 },
        preset("Blocks", "checks", .square),
        preset("Soft plasma", "plasma", .sine) { $0.mode = 3; $0.speed = 3 },
        preset("Bubbles", "cells", .triangle) { $0.mode = 1; $0.w = 0.3 },
        preset("Chevrons", "lines", .triangle, [10, 35]) { $0.sym = 1; $0.level = 0.1 },
        preset("Wobble rings", "rings", .sine, [9], ripple: true) { $0.level = 0.1 },
        preset("Star", "boxes", .sine, [8]) { $0.sym = 3; $0.mode = 2; $0.k = 1; $0.w = 0.4 }
    ]

    // MARK: The display

    /// What the display draws for the pattern at loop time t (0..<1). Cheap enough for 30 calls a second:
    /// one signal, 88 x 22 values for the field, and the trace only when there is no curve to show.
    struct Reading {
        static let fieldWidth = 88, fieldHeight = 22
        static let curveSamples = 97
        static let traceSamples = 133
        static let traceRange = 2.2

        /// Row by row, the signal value (after gain) on a grid twice as fine as the LEDs.
        let field: [Double]
        /// The same grid: whether the LED the cell lies in would be lit by that value.
        let lit: [Bool]
        /// 97 samples of one period, -1...1, from phase 0 to phase 1. Empty if the curve can not be shaped.
        let curve: [Double]
        /// Only when the curve can not be shaped: the signal along the marked row (g.row),
        /// three samples for each LED, clamped to -2.2...2.2.
        let trace: [Double]
        let level: Double
        let mode: Int
        let bandWidth: Double
        let canShape: Bool

        init(design: Design, t: Double) {
            let g = design.g
            let signal = PatternSignal(layers: design.ls, settings: g)
            let width = Self.fieldWidth, height = Self.fieldHeight
            var field = [Double](repeating: 0, count: width * height)
            var lit = [Bool](repeating: false, count: width * height)
            var k = 0
            for y in 0..<height {
                let py = (Double(y) + 0.5) / 2 - 0.5
                for x in 0..<width {
                    let v = signal.value((Double(x) + 0.5) / 2 - 0.5, py, t)
                    field[k] = v
                    lit[k] = PatternRender.lit(v, x / 2, y / 2, g)
                    k += 1
                }
            }
            self.field = field
            self.lit = lit
            canShape = Instrument.canShape(design)
            if canShape {
                let table = Instrument.curve(of: design)
                let last = Double(Self.curveSamples - 1)
                curve = (0..<Self.curveSamples).map { Curve.value(table, at: Double($0) / last) }
                trace = []
            } else {
                curve = []
                let row = Double(g.row)
                trace = (0..<Self.traceSamples).map {
                    JS.clamp(signal.value(Double($0) / 3 - 0.5, row, t), -Self.traceRange, Self.traceRange)
                }
            }
            level = g.level
            mode = g.mode
            bandWidth = g.w
        }
    }
}
