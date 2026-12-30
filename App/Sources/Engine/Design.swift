import Foundation

enum DesignKind: String, Codable {
    case pattern
    case solid = "3d"
    case text
}

/// What the user is working on. It always holds a pattern, a 3D shape and a text; `kind` says which one shows.
struct Design: Encodable, Equatable {
    var kind = DesignKind.pattern
    var ls: [Layer] = [Layer("wave")]
    var g = PatternSettings()
    var o = SolidSettings()
    var x = TextSettings()
    /// How the design meets what lies behind it when it is one of several layers.
    var mix = LayerMix()

    var isSolid: Bool { kind == .solid }

    var isText: Bool { kind == .text }

    /// Whether the design asks for levels of brightness: a pattern, or the pattern behind a 3D shape.
    var wantsShades: Bool {
        get { isSolid ? o.soft == true : !isText && g.soft == true }
        set {
            switch kind {
            case .pattern: g.soft = newValue ? true : nil
            case .solid: o.soft = newValue ? true : nil
            case .text: break
            }
        }
    }

    /// Whether the badge in use shows this design in levels of brightness. Only the lean firmware has them.
    var isShaded: Bool {
        guard Badge.firmware == .lean, wantsShades else { return false }
        return !isSolid || !o.bg.isEmpty
    }

    // The values that every kind has.
    var name: String {
        get {
            switch kind {
            case .pattern: return g.n
            case .solid: return o.n
            case .text: return x.n.isEmpty ? x.title : x.n
            }
        }
        set {
            switch kind {
            case .pattern: g.n = newValue
            case .solid: o.n = newValue
            case .text: x.n = newValue
            }
        }
    }
    /// For text it follows from what is written and how it moves, so it can not be set.
    var frameCount: Int {
        get {
            // A design may hold more frames than the badge in use takes. Then the loop is sampled less often.
            switch kind {
            case .pattern: return min(g.N, Badge.frameLimit(shaded: isShaded))
            case .solid: return min(o.N, Badge.frameLimit(shaded: isShaded))
            case .text: return max(TextPlan.of(x).frames.count, 1)
            }
        }
        set {
            switch kind {
            case .pattern: g.N = newValue
            case .solid: o.N = newValue
            case .text: break
            }
        }
    }
    var speed: Int {
        get {
            switch kind {
            case .pattern: return g.speed
            case .solid: return o.speed
            case .text: return x.speed
            }
        }
        set {
            switch kind {
            case .pattern: g.speed = newValue
            case .solid: o.speed = newValue
            case .text: x.speed = newValue
            }
        }
    }
    /// The moment a still image shows. Still text has only one.
    var moment: Double {
        get { isText ? 0 : isSolid ? o.at : g.at }
        set {
            switch kind {
            case .pattern: g.at = newValue
            case .solid: o.at = newValue
            case .text: break
            }
        }
    }
    var isStill: Bool {
        get { isText ? x.move == .still : (isSolid ? o.still : g.still) != 0 }
        set {
            switch kind {
            case .pattern: g.still = newValue ? 1 : 0
            case .solid: o.still = newValue ? 1 : 0
            case .text:
                if newValue != (x.move == .still) { x.move = newValue ? .still : .scroll }
            }
        }
    }
    var isInverted: Bool {
        get { isText ? x.inv : isSolid ? o.inv : g.inv }
        set {
            switch kind {
            case .pattern: g.inv = newValue
            case .solid: o.inv = newValue
            case .text: x.inv = newValue
            }
        }
    }

    /// A design replaces its own part and leaves the other kinds alone. How it mixes with other layers stays too.
    func mixed(with other: Design) -> Design {
        var result = self
        result.kind = other.kind
        switch other.kind {
        case .solid:
            result.o = other.o
        case .pattern:
            result.ls = other.ls
            result.g = other.g
        case .text:
            result.x = other.x
        }
        return result
    }

    /// The part that decides what the design looks like, without its name and without how it mixes with other layers.
    func sameLook(as other: Design) -> Bool {
        guard kind == other.kind else { return false }
        if isSolid {
            var a = o, b = other.o
            a.n = ""
            b.n = ""
            return a == b
        }
        if isText {
            var a = x, b = other.x
            a.n = ""
            b.n = ""
            return a == b
        }
        var a = g, b = other.g
        a.n = ""
        b.n = ""
        return a == b && ls == other.ls
    }

    /// Seconds for one loop on the badge.
    var loopSeconds: Double {
        Double(frameCount) / Badge.framesPerSecond[min(max(speed, 1), 8) - 1]
    }

    var loopText: String {
        let s = loopSeconds
        return s < 10 ? String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), JS.fixed(s, 1)) : String(Int(JS.round(s)))
    }
}

extension Design {
    private enum CodingKeys: String, CodingKey {
        case kind, ls, g, o, x
        case mix = "m"
    }

    /// A text that was never touched is left out, so files without text stay as they were before there was any.
    /// The same goes for the mixing, which only says something in a design with several layers.
    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(kind, forKey: .kind)
        try values.encode(ls, forKey: .ls)
        try values.encode(g, forKey: .g)
        try values.encode(o, forKey: .o)
        if isText || x != TextSettings() { try values.encode(x, forKey: .x) }
        if mix != LayerMix() { try values.encode(mix, forKey: .mix) }
    }
}

/// Turns a design into frames.
struct FrameRenderer {
    private let design: Design
    private let signal: PatternSignal?
    private let settings: PatternSettings

    init(_ design: Design) {
        self.design = design
        if design.isText {
            signal = nil
            settings = design.g
        } else if design.isSolid {
            if let backdrop = FrameRenderer.backdrop(of: design) {
                signal = PatternSignal(layers: backdrop.layers, settings: backdrop.settings)
                settings = backdrop.settings
            } else {
                signal = nil
                settings = design.g
            }
        } else {
            signal = PatternSignal(layers: design.ls, settings: design.g)
            settings = design.g
        }
    }

    /// The pattern behind a 3D shape, thinned out so that the shape stays clear.
    static func backdrop(of design: Design) -> (layers: [Layer], settings: PatternSettings)? {
        let o = design.o
        guard !o.bg.isEmpty else { return nil }
        let source: Design
        if o.bg == "mine" {
            source = design
        } else if let preset = Presets.pattern(named: o.bg) {
            source = preset.design
        } else {
            return nil
        }
        var g = source.g
        g.still = 0
        g.amountValue = PatternRender.tuned(layers: source.ls, settings: g, want: o.bga / 100)
        return (source.ls, g)
    }

    func frame(at t: Double) -> Frame {
        if design.isText {
            let all = TextPlan.of(design.x).frames
            return all[min(max(Int((t * Double(all.count) + 1e-6).rounded(.down)), 0), all.count - 1)]
        }
        guard design.isSolid else {
            return PatternRender.frame(signal!, settings, at: t)
        }
        let o = design.o
        let (on, mask) = SolidRender.raster(o, t)
        var f = on
        if let signal = signal {
            var cover = Frame(repeating: 0, count: Badge.width)
            for x in 0..<Badge.width { cover[x] = on[x] | mask[x] }
            let clear = SolidRender.halo(cover)
            let b = PatternRender.frame(signal, settings, at: t)
            for x in 0..<Badge.width { f[x] = on[x] | (b[x] & ~clear[x]) }
        }
        if o.mir {
            let half = f
            for x in (Badge.width / 2)..<Badge.width { f[x] = half[Badge.width - 1 - x] }
        }
        if o.inv {
            for x in 0..<Badge.width { f[x] ^= Badge.allRows }
        }
        return f
    }

    /// The levels of brightness at one moment. Only for a design that `isShaded`.
    func shades(at t: Double) -> Shades {
        guard design.isSolid else {
            return signal.map { PatternRender.shades($0, settings, at: t) } ?? Shade.dark
        }
        let o = design.o
        let (on, mask) = SolidRender.raster(o, t)
        var cover = Frame(repeating: 0, count: Badge.width)
        for x in 0..<Badge.width { cover[x] = on[x] | mask[x] }
        let clear = SolidRender.halo(cover)
        var out = signal.map { PatternRender.shades($0, settings, at: t) } ?? Shade.dark
        for x in 0..<Badge.width {
            for y in 0..<Badge.height {
                let i = x * Badge.height + y
                if (on[x] >> UInt16(y)) & 1 != 0 {
                    out[i] = Shade.full
                } else if (clear[x] >> UInt16(y)) & 1 != 0 {
                    out[i] = 0
                } else {
                    // The pattern stays in the lower half, so that the shape is the brightest thing there is.
                    out[i] = (out[i] + 1) / 2
                }
            }
        }
        if o.mir {
            for x in (Badge.width / 2)..<Badge.width {
                for y in 0..<Badge.height {
                    out[x * Badge.height + y] = out[(Badge.width - 1 - x) * Badge.height + y]
                }
            }
        }
        if o.inv {
            for i in out.indices { out[i] = Shade.full - out[i] }
        }
        return out
    }

    /// All frames of the design. Returns nil if `isCancelled` says so part way.
    func frames(isCancelled: () -> Bool = { false }) -> [Frame]? {
        film(isCancelled: isCancelled)?.frames
    }

    /// All frames of the design, and their levels of brightness if it has them. `count` asks for fewer
    /// frames, spread evenly over the loop, for a first look at a long animation.
    /// Returns nil if `isCancelled` says so part way.
    func film(count wanted: Int? = nil, isCancelled: () -> Bool = { false }) -> (frames: [Frame], shades: [Shades]?)? {
        if design.isText { return (TextPlan.of(design.x).frames, nil) }
        let shaded = design.isShaded
        let count = design.isStill ? 1 : min(wanted ?? design.frameCount, design.frameCount)
        var frames: [Frame] = []
        var shades: [Shades] = []
        frames.reserveCapacity(count)
        if shaded { shades.reserveCapacity(count) }
        for n in 0..<count {
            if isCancelled() { return nil }
            let t = design.isStill ? design.moment : Double(n) / Double(count)
            if shaded {
                let one = self.shades(at: t)
                shades.append(one)
                frames.append(Shade.frame(one))
            } else {
                frames.append(frame(at: t))
            }
        }
        return (frames, shaded ? shades : nil)
    }
}

enum Frames {
    static func of(_ design: Design) -> [Frame] {
        FrameRenderer(design).frames() ?? []
    }

    static func litCount(_ frame: Frame) -> Int {
        frame.reduce(0) { $0 + $1.nonzeroBitCount }
    }

    /// The share of lit LEDs, 0 to 1.
    static func share(_ frames: [Frame]) -> Double {
        guard !frames.isEmpty else { return 0 }
        let lit = frames.reduce(0) { $0 + litCount($1) }
        return Double(lit) / Double(frames.count * Badge.width * Badge.height)
    }

    static func difference(_ a: Frame, _ b: Frame) -> Int {
        zip(a, b).reduce(0) { $0 + ($1.0 ^ $1.1).nonzeroBitCount }
    }
}
