import Foundation

enum DesignKind: String, Codable {
    case pattern
    case solid = "3d"
}

/// What the user is working on. It always holds a pattern and a 3D shape; `kind` says which one shows.
struct Design: Codable, Equatable {
    var kind = DesignKind.pattern
    var ls: [Layer] = [Layer("wave")]
    var g = PatternSettings()
    var o = SolidSettings()

    var isSolid: Bool { kind == .solid }

    // The values that both kinds have.
    var name: String {
        get { isSolid ? o.n : g.n }
        set { if isSolid { o.n = newValue } else { g.n = newValue } }
    }
    var frameCount: Int {
        get { isSolid ? o.N : g.N }
        set { if isSolid { o.N = newValue } else { g.N = newValue } }
    }
    var speed: Int {
        get { isSolid ? o.speed : g.speed }
        set { if isSolid { o.speed = newValue } else { g.speed = newValue } }
    }
    var moment: Double {
        get { isSolid ? o.at : g.at }
        set { if isSolid { o.at = newValue } else { g.at = newValue } }
    }
    var isStill: Bool {
        get { (isSolid ? o.still : g.still) != 0 }
        set { if isSolid { o.still = newValue ? 1 : 0 } else { g.still = newValue ? 1 : 0 } }
    }
    var isInverted: Bool {
        get { isSolid ? o.inv : g.inv }
        set { if isSolid { o.inv = newValue } else { g.inv = newValue } }
    }

    /// A design replaces its own half and leaves the other kind alone.
    func mixed(with other: Design) -> Design {
        var result = self
        result.kind = other.kind
        if other.isSolid {
            result.o = other.o
        } else {
            result.ls = other.ls
            result.g = other.g
        }
        return result
    }

    /// The part that decides what the design looks like, without its name.
    func sameLook(as other: Design) -> Bool {
        guard kind == other.kind else { return false }
        if isSolid {
            var a = o, b = other.o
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

/// Turns a design into frames.
struct FrameRenderer {
    private let design: Design
    private let signal: PatternSignal?
    private let settings: PatternSettings

    init(_ design: Design) {
        self.design = design
        if design.isSolid {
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

    /// All frames of the design. Returns nil if `isCancelled` says so part way.
    func frames(isCancelled: () -> Bool = { false }) -> [Frame]? {
        if design.isStill {
            return [frame(at: design.moment)]
        }
        let count = design.frameCount
        var result: [Frame] = []
        result.reserveCapacity(count)
        for n in 0..<count {
            if isCancelled() { return nil }
            result.append(frame(at: Double(n) / Double(count)))
        }
        return result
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
