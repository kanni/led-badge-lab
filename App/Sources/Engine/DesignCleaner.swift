import Foundation

/// Every design that comes from storage or from a file passes through here.
/// Anything odd falls back to a default, so a broken file can never break the app.
enum DesignCleaner {
    private static func number(_ value: Any?) -> Double? {
        guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
        let v = n.doubleValue
        return v.isFinite ? v : nil
    }

    private static func isTrue(_ value: Any?) -> Bool {
        guard let n = value as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() else { return false }
        return n.boolValue
    }

    private static func isFalse(_ value: Any?) -> Bool {
        guard let n = value as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() else { return false }
        return !n.boolValue
    }

    private static func isTruthy(_ value: Any?) -> Bool {
        guard let value = value, !(value is NSNull) else { return false }
        if let n = value as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return n.boolValue }
            return JS.truthy(n.doubleValue)
        }
        if let s = value as? String { return !s.isEmpty }
        return true
    }

    private static func num(_ value: Any?, _ low: Double, _ high: Double, _ fallback: Double) -> Double {
        guard let v = number(value), v >= low, v <= high else { return fallback }
        return v
    }

    private static func num(_ value: Any?, _ control: Control) -> Double {
        num(value, control.low, control.high, control.start)
    }

    private static func int(_ value: Any?, _ count: Int, _ fallback: Int = 0) -> Int {
        guard let v = number(value), v == v.rounded(), v >= 0, v < Double(count) else { return fallback }
        return Int(v)
    }

    /// A text of at most 60 characters.
    static func word(_ value: Any?) -> String {
        guard let s = value as? String else { return "" }
        var result = ""
        var length = 0
        for character in s {
            length += character.utf16.count
            if length > 60 { break }
            result.append(character)
        }
        return result
    }

    private static func whole(_ v: Double) -> Int {
        Int(JS.round(v))
    }

    static func clean(_ raw: Any?) -> Design {
        let s = raw as? [String: Any] ?? [:]
        var design = Design()
        design.kind = (s["kind"] as? String).flatMap(DesignKind.init(rawValue:)) ?? .pattern
        design.g = settings(s["g"] as? [String: Any] ?? [:])
        design.ls = layers(s["ls"])
        design.o = solid(s["o"])
        design.x = text(s["x"])
        design.mix = mix(s["m"])
        return design
    }

    private static func mix(_ raw: Any?) -> LayerMix {
        var mix = LayerMix()
        guard let e = raw as? [String: Any] else { return mix }
        mix.blend = (e["blend"] as? String).flatMap(LayerBlend.init(rawValue:)) ?? mix.blend
        mix.dim = isTrue(e["dim"])
        mix.hidden = isTrue(e["hidden"])
        return mix
    }

    private static func settings(_ i: [String: Any]) -> PatternSettings {
        var g = PatternSettings()
        for control in PatternSettings.output + PatternSettings.space {
            g[control.key] = num(i[control.key], control)
        }
        g.N = whole(num(i["N"], PatternSettings.frames))
        g.speed = whole(num(i["speed"], PatternSettings.badgeSpeed))
        g.at = num(i["at"], PatternSettings.moment)
        g.mv = whole(num(i["mv"], PatternSettings.repeats))
        g.mode = int(i["mode"], PatternSettings.modes.count)
        g.sym = int(i["sym"], PatternSettings.symmetries.count)
        g.still = int(i["still"], 2)
        g.inv = isTrue(i["inv"])
        g.row = int(i["row"], Badge.height, 5)
        g.n = word(i["n"])
        g.curve = curve(i["curve"])
        let pulse = num(i["pulse"], PatternSettings.pulseDepth.low, PatternSettings.pulseDepth.high, 0)
        g.pulse = pulse != 0 ? pulse : nil
        g.soft = isTrue(i["soft"]) ? true : nil
        return g
    }

    /// A curve is kept only if it is a list of exactly 24 numbers.
    private static func curve(_ raw: Any?) -> [Double]? {
        guard let list = raw as? [Any], list.count == Curve.count else { return nil }
        var values: [Double] = []
        for item in list {
            guard let v = number(item) else { return nil }
            values.append(v)
        }
        return Curve.cleaned(values)
    }

    private static func text(_ raw: Any?) -> TextSettings {
        var x = TextSettings()
        guard let e = raw as? [String: Any] else { return x }
        if let text = e["text"] as? String { x.text = TextSettings.tidy(text) }
        if let font = e["font"] as? String, PixelFont.byKey[font] != nil { x.font = font }
        x.fit = (e["fit"] as? String).flatMap(TextFit.init(rawValue:)) ?? x.fit
        x.move = (e["move"] as? String).flatMap(TextMove.init(rawValue:)) ?? x.move
        x.wide = isTrue(e["wide"])
        x.gap = whole(num(e["gap"], TextSettings.gaps))
        x.speed = whole(num(e["speed"], 1, 8, Double(x.speed)))
        x.inv = isTrue(e["inv"])
        x.n = word(e["n"])
        return x
    }

    private static func layers(_ raw: Any?) -> [Layer] {
        var result: [Layer] = []
        for item in (raw as? [Any] ?? []).prefix(6) {
            guard let l = item as? [String: Any], let key = l["f"] as? String,
                  let function = LayerFunction.byKey[key] else { continue }
            var layer = Layer(key)
            if let source = l["src"] as? String, Formula.problem(in: source) == nil {
                layer.src = source
            }
            layer.v = function.sliders.enumerated().map { j, p in
                var value: Any?
                if let list = l["v"] as? [Any] {
                    value = j < list.count ? list[j] : nil
                } else if let map = l["v"] as? [String: Any] {
                    value = map[String(j)]
                }
                return num(value, p.low, p.high, p.start)
            }
            layer.op = int(l["op"], Layer.operations.count)
            layer.amt = num(l["amt"], -2, 2, 1)
            layer.on = !isFalse(l["on"])
            result.append(layer)
        }
        return result.isEmpty ? [Layer("wave")] : result
    }

    private static func solid(_ raw: Any?) -> SolidSettings {
        guard isTruthy(raw) else {
            // No 3D part at all: start with the cube preset.
            var o = SolidSettings()
            o.size = 3
            return o
        }
        let e = raw as? [String: Any] ?? [:]
        var o = SolidSettings()
        if let shape = e["shape"] as? String, Solid.byKey[shape] != nil {
            o.shape = shape
        }
        let controls = SolidSettings.look + SolidSettings.angles + SolidSettings.movement + SolidSettings.copies
        for control in controls where !["sy", "sx", "sz", "num"].contains(control.key) {
            o[control.key] = num(e[control.key], control)
        }
        o.sy = whole(num(e["sy"], -3, 3, 1))
        o.sx = whole(num(e["sx"], -3, 3, 0))
        o.sz = whole(num(e["sz"], -3, 3, 0))
        o.num = whole(num(e["num"], 1, 5, 1))
        o.N = whole(num(e["N"], PatternSettings.frames))
        o.speed = whole(num(e["speed"], PatternSettings.badgeSpeed))
        o.at = num(e["at"], PatternSettings.moment)
        o.bga = num(e["bga"], 3, 50, 14)
        o.fill = int(e["fill"], SolidSettings.surfaces.count)
        o.back = int(e["back"], SolidSettings.farEdges.count)
        o.go = int(e["go"], SolidSettings.travels.count)
        o.still = int(e["still"], 2)
        o.inv = isTrue(e["inv"])
        o.mir = isTrue(e["mir"])
        o.short = !isFalse(e["short"])
        if let bg = e["bg"] as? String, bg == "mine" || Presets.pattern(named: bg) != nil {
            o.bg = bg
        }
        o.n = word(e["n"])
        o.soft = isTrue(e["soft"]) ? true : nil
        return o
    }

    /// Reads a design from JSON data. Nil if the data is not JSON at all.
    static func design(fromJSON data: Data) -> Design? {
        guard let object = MiniJSON.parse(data) else { return nil }
        return clean(object)
    }
}
