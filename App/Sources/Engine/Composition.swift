import Foundation

/// How a layer meets what lies behind it.
enum LayerBlend: String, Codable, CaseIterable {
    /// On top: its lit LEDs win, and it keeps a dark edge around itself.
    case over
    /// Lights add up.
    case add
    /// Its lit LEDs switch off what is behind.
    case cut
    /// Its lit LEDs swap light and dark behind.
    case invert

    var name: String {
        switch self {
        case .over: return "On Top"
        case .add: return "Add"
        case .cut: return "Cut Out"
        case .invert: return "Invert"
        }
    }

    /// The lettering on a panel.
    var title: String {
        switch self {
        case .over: return "ON TOP"
        case .add: return "ADD"
        case .cut: return "CUT"
        case .invert: return "INVERT"
        }
    }
}

/// How one layer is mixed into a design of several layers.
struct LayerMix: Codable, Equatable {
    var blend = LayerBlend.over
    /// Half as bright, on a badge that has levels of brightness.
    var dim = false
    var hidden = false
}

/// A stack of layers, drawn from the back to the front. Every layer is a design; its `kind` says what it shows.
/// One layer alone behaves exactly like its design.
struct Composition: Equatable {
    static let maxLayers = 4

    /// Back to front. Never empty, and never more than `maxLayers`.
    private(set) var layers: [Design]
    /// A name for a composition of several layers. One layer alone is named by its design.
    var title = ""

    /// Exactly that design as the only layer, with nothing changed.
    init(single design: Design) {
        layers = [design]
    }

    /// One layer, or two if the design is a 3D shape with a pattern behind it: the pattern, then the shape.
    init(lifting design: Design) {
        layers = [design]
        normalize()
    }

    /// Layers beyond `maxLayers` are left out. An empty list gives one new design.
    init(layers: [Design], title: String = "") {
        self.layers = layers.isEmpty ? [Design()] : Array(layers.prefix(Composition.maxLayers))
        self.title = title
    }

    /// The design a new layer of a kind starts with.
    static func starter(_ kind: DesignKind) -> Design {
        var design = Presets.first
        switch kind {
        case .pattern: break
        case .solid: design = design.mixed(with: Presets.solids[0].design)
        case .text: design.kind = .text
        }
        return design
    }

    // MARK: What it is

    var front: Design { layers[layers.count - 1] }

    var isSingle: Bool { layers.count == 1 }

    /// The places of the layers that are drawn: those that are not hidden. If all are hidden, the front one.
    var visibleIndices: [Int] {
        let shown = layers.indices.filter { !layers[$0].mix.hidden }
        return shown.isEmpty ? [layers.count - 1] : shown
    }

    /// The layers that are drawn, back to front.
    var visible: [Design] {
        visibleIndices.map { layers[$0] }
    }

    /// The only layer that is drawn, if there is just one. Then the composition is drawn and sent as that design.
    var only: Design? {
        let shown = visibleIndices
        return shown.count == 1 ? layers[shown[0]] : nil
    }

    /// One layer alone has the name of its design. Several have the title, or the name of the front layer without one.
    var name: String {
        get {
            if isSingle { return layers[0].name }
            return title.isEmpty ? front.name : title
        }
        set {
            if isSingle {
                layers[0].name = newValue
            } else {
                title = newValue
            }
        }
    }

    /// True if nothing that is drawn moves.
    var isStill: Bool {
        !visible.contains { !$0.isStill }
    }

    /// The badge speed: that of the front-most layer that moves, or of the front-most that is drawn if none does.
    var speed: Int {
        let shown = visible
        return (shown.last { !$0.isStill } ?? shown[shown.count - 1]).speed
    }

    /// Whether the badge in use shows this in levels of brightness. With several layers that is when a pattern
    /// asks for them, or when a layer is dimmed.
    var isShaded: Bool {
        if let only = only { return only.isShaded }
        guard Badge.firmware == .lean else { return false }
        return visible.contains { ($0.kind == .pattern && $0.g.soft == true) || $0.mix.dim }
    }

    /// The frames of one loop. All layers play in it: it is as long as the longest of them that moves,
    /// and no longer than the badge takes.
    var frameCount: Int {
        if let only = only { return only.frameCount }
        let longest = visible.filter { !$0.isStill }.map { $0.frameCount }.max() ?? 1
        return min(max(longest, 1), Badge.frameLimit(shaded: isShaded))
    }

    /// How often a layer plays in one loop: a layer with fewer frames repeats, so that it keeps about its own pace.
    func repeats(ofLayer index: Int) -> Int {
        guard layers.indices.contains(index), only == nil else { return 1 }
        return Composition.repeats(frames: layers[index].frameCount, in: frameCount)
    }

    static func repeats(frames: Int, in total: Int) -> Int {
        max(1, Int((Double(total) / Double(max(frames, 1))).rounded()))
    }

    /// Where a layer is in its own loop when the whole loop is at `t`, from 0 up to 1.
    /// A still layer among several stays at its moment.
    func phase(ofLayer index: Int, at t: Double) -> Double {
        guard layers.indices.contains(index), only == nil else { return t }
        let layer = layers[index]
        return Composition.phase(at: t, repeats: repeats(ofLayer: index), stillAt: layer.isStill ? layer.moment : nil)
    }

    /// The rule behind `phase(ofLayer:at:)`. The renderer uses it too, with the repeats it worked out once.
    static func phase(at t: Double, repeats: Int, stillAt moment: Double?) -> Double {
        if let moment = moment { return moment }
        if repeats <= 1 { return t }
        let turns: Double = t * Double(repeats)
        return turns - turns.rounded(.down)
    }

    /// Seconds for one loop on the badge.
    var loopSeconds: Double {
        Double(frameCount) / Badge.framesPerSecond[min(max(speed, 1), 8) - 1]
    }

    var loopText: String {
        let s = loopSeconds
        return s < 10 ? String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), JS.fixed(s, 1)) : String(Int(JS.round(s)))
    }

    /// The same number of layers, each with the same look and mixed the same way. Names do not count.
    func sameLook(as other: Composition) -> Bool {
        guard layers.count == other.layers.count else { return false }
        return !zip(layers, other.layers).contains { !$0.sameLook(as: $1) || $0.mix != $1.mix }
    }

    // MARK: Editing

    /// A place outside the stack reads as the front layer, and writing there does nothing.
    subscript(index: Int) -> Design {
        get { layers.indices.contains(index) ? layers[index] : front }
        set {
            guard layers.indices.contains(index) else { return }
            layers[index] = newValue
        }
    }

    var canAdd: Bool { layers.count < Composition.maxLayers }

    /// Puts a design in front of the layer at `index`. Returns its place, or nil if the stack is full.
    @discardableResult
    mutating func insert(_ design: Design, above index: Int) -> Int? {
        guard canAdd else { return nil }
        let place = min(max(index + 1, 0), layers.count)
        layers.insert(design, at: place)
        return place
    }

    /// The last layer that is left stays.
    mutating func remove(at index: Int) {
        guard layers.count > 1, layers.indices.contains(index) else { return }
        layers.remove(at: index)
    }

    /// Moves a layer towards the front, or towards the back if `offset` is negative. It stops at either end.
    mutating func move(from index: Int, by offset: Int) {
        guard layers.indices.contains(index) else { return }
        let place = min(max(index + offset, 0), layers.count - 1)
        guard place != index else { return }
        let layer = layers.remove(at: index)
        layers.insert(layer, at: place)
    }

    /// Puts a copy of a layer in front of it. Returns the copy's place, or nil if the stack is full.
    @discardableResult
    mutating func duplicate(at index: Int) -> Int? {
        guard layers.indices.contains(index) else { return nil }
        return insert(layers[index], above: index)
    }

    /// Lifts every 3D layer that still carries a pattern behind it into a layer of its own, if there is room.
    /// If there is none, the pattern behind the shape is dropped. Returns where the layer at `selected` ends up.
    @discardableResult
    mutating func normalize(selected: Int = 0) -> Int {
        var selected = selected
        var i = 0
        while i < layers.count {
            let layer = layers[i]
            guard layer.isSolid, !layer.o.bg.isEmpty else {
                i += 1
                continue
            }
            let backdrop: Design? = canAdd ? Composition.backdropLayer(of: layer) : nil
            layers[i].o.bg = ""
            layers[i].o.soft = nil
            if let backdrop = backdrop {
                layers.insert(backdrop, at: i)
                if selected >= i { selected += 1 }
                i += 1
            }
            i += 1
        }
        return selected
    }

    /// The pattern behind a 3D shape as a layer of its own. It takes its time from the shape, so both loop together.
    static func backdropLayer(of design: Design) -> Design? {
        guard design.isSolid, let backdrop = FrameRenderer.backdrop(of: design) else { return nil }
        let o = design.o
        var layer = Design()
        layer.kind = .pattern
        layer.ls = backdrop.layers
        layer.g = backdrop.settings
        layer.g.N = o.N
        layer.g.speed = o.speed
        layer.g.still = o.still
        layer.g.at = o.at
        layer.g.soft = o.soft
        layer.g.n = o.bg == "mine" ? "" : o.bg
        layer.mix.dim = o.soft == true
        layer.mix.hidden = design.mix.hidden
        return layer
    }

    /// Gives every layer the same badge speed.
    mutating func setSpeed(_ speed: Int) {
        for i in layers.indices { layers[i].speed = speed }
    }
}

/// Turns a composition into frames.
struct CompositionRenderer {
    /// One layer, with everything that is worked out once.
    private struct Part {
        let design: Design
        let signal: PatternSignal?
        /// The frames of a text.
        let pages: [Frame]
        let repeats: Int
        let moment: Double?
        /// Whether the layer has levels of its own: a soft pattern on a badge that shows them.
        let soft: Bool
        /// The level of a lit LED where the layer has no levels of its own.
        let flat: UInt8
    }

    /// What one layer shows at one moment.
    private struct Picture {
        var on: Frame
        /// What the layer blanks behind itself when it lies on top.
        var clear: Frame
        var levels: Shades?
    }

    private let composition: Composition
    private let single: FrameRenderer?
    private let parts: [Part]
    private let shaded: Bool
    private let still: Bool
    private let count: Int

    init(_ composition: Composition) {
        self.composition = composition
        shaded = composition.isShaded
        still = composition.isStill
        count = composition.frameCount
        if let only = composition.only {
            single = FrameRenderer(only)
            parts = []
            return
        }
        single = nil
        let lean = shaded
        let total = count
        parts = composition.visibleIndices.map { index in
            let design: Design = composition.layers[index]
            var signal: PatternSignal?
            var pages: [Frame] = []
            switch design.kind {
            case .pattern: signal = PatternSignal(layers: design.ls, settings: design.g)
            case .text: pages = TextPlan.of(design.x).frames
            case .solid: break
            }
            let frames: Int = design.isText ? max(pages.count, 1) : design.frameCount
            return Part(design: design, signal: signal, pages: pages,
                        repeats: Composition.repeats(frames: frames, in: total),
                        moment: design.isStill ? design.moment : nil,
                        soft: lean && design.kind == .pattern && design.g.soft == true,
                        flat: design.mix.dim ? (Shade.full + 1) / 2 : Shade.full)
        }
    }

    // MARK: Layers

    private static let everything = Frame(repeating: Badge.allRows, count: Badge.width)

    private func picture(_ part: Part, at t: Double) -> Picture {
        let phase: Double = Composition.phase(at: t, repeats: part.repeats, stillAt: part.moment)
        switch part.design.kind {
        case .pattern: return pattern(part, at: phase)
        case .solid: return solid(part.design.o, at: phase)
        case .text: return text(part, at: phase)
        }
    }

    private func pattern(_ part: Part, at phase: Double) -> Picture {
        let g = part.design.g
        var on = Frame(repeating: 0, count: Badge.width)
        guard let signal = part.signal else { return Picture(on: on, clear: on, levels: nil) }
        guard part.soft else {
            on = PatternRender.frame(signal, g, at: phase)
            return Picture(on: on, clear: on, levels: nil)
        }
        // Every value is worked out once, for on and off and for the level.
        var levels = Shade.dark
        let dim = part.design.mix.dim
        for x in 0..<Badge.width {
            var column: UInt16 = 0
            for y in 0..<Badge.height {
                let v: Double = signal.value(Double(x), Double(y), phase)
                if PatternRender.lit(v, x, y, g) { column |= 1 << UInt16(y) }
                let level: UInt8 = PatternRender.shade(v, g)
                levels[x * Badge.height + y] = dim ? (level + 1) / 2 : level
            }
            on[x] = column
        }
        return Picture(on: on, clear: on, levels: levels)
    }

    private func solid(_ o: SolidSettings, at phase: Double) -> Picture {
        var (on, mask) = SolidRender.raster(o, phase)
        for x in 0..<Badge.width { mask[x] |= on[x] }
        var clear = SolidRender.halo(mask)
        if o.mir {
            for x in (Badge.width / 2)..<Badge.width {
                on[x] = on[Badge.width - 1 - x]
                clear[x] = clear[Badge.width - 1 - x]
            }
        }
        if o.inv {
            for x in 0..<Badge.width { on[x] ^= Badge.allRows }
            clear = CompositionRenderer.everything
        }
        return Picture(on: on, clear: clear, levels: nil)
    }

    private func text(_ part: Part, at phase: Double) -> Picture {
        let pages = part.pages
        guard !pages.isEmpty else {
            let blank = Frame(repeating: 0, count: Badge.width)
            return Picture(on: blank, clear: blank, levels: nil)
        }
        let index: Int = Int((phase * Double(pages.count) + 1e-6).rounded(.down))
        let on: Frame = pages[min(max(index, 0), pages.count - 1)]
        // Dark letters on light fill the badge, so nothing behind them shows.
        let clear: Frame = part.design.x.inv ? CompositionRenderer.everything : SolidRender.halo(on)
        return Picture(on: on, clear: clear, levels: nil)
    }

    // MARK: Mixing

    func frame(at t: Double) -> Frame {
        if let single = single { return single.frame(at: t) }
        if shaded { return Shade.frame(shades(at: t)) }
        var acc = Frame(repeating: 0, count: Badge.width)
        for (i, part) in parts.enumerated() {
            let p = picture(part, at: t)
            if i == 0 {
                acc = p.on
                continue
            }
            switch part.design.mix.blend {
            case .over:
                for x in 0..<Badge.width { acc[x] = p.on[x] | (acc[x] & ~p.clear[x]) }
            case .add:
                for x in 0..<Badge.width { acc[x] |= p.on[x] }
            case .cut:
                for x in 0..<Badge.width { acc[x] &= ~p.on[x] }
            case .invert:
                for x in 0..<Badge.width { acc[x] ^= p.on[x] }
            }
        }
        return acc
    }

    /// The levels of brightness at one moment. Only for a composition that `isShaded`.
    func shades(at t: Double) -> Shades {
        if let single = single { return single.shades(at: t) }
        var acc = Shade.dark
        for (n, part) in parts.enumerated() {
            let p = picture(part, at: t)
            let blend: LayerBlend = n == 0 ? .add : part.design.mix.blend
            for x in 0..<Badge.width {
                let on = p.on[x], clear = p.clear[x]
                if on == 0 && (clear == 0 || blend != .over) && p.levels == nil { continue }
                for y in 0..<Badge.height {
                    let i = x * Badge.height + y
                    let lit = (on >> UInt16(y)) & 1 != 0
                    switch blend {
                    case .over:
                        let level: UInt8 = p.levels?[i] ?? (lit ? part.flat : 0)
                        if level > 0 {
                            acc[i] = level
                        } else if (clear >> UInt16(y)) & 1 != 0 {
                            acc[i] = 0
                        }
                    case .add:
                        let level: UInt8 = p.levels?[i] ?? (lit ? part.flat : 0)
                        if level > acc[i] { acc[i] = level }
                    case .cut:
                        if lit { acc[i] = 0 }
                    case .invert:
                        if lit { acc[i] = Shade.full - acc[i] }
                    }
                }
            }
        }
        return acc
    }

    /// All frames of the composition. Returns nil if `isCancelled` says so part way.
    func frames(isCancelled: () -> Bool = { false }) -> [Frame]? {
        film(isCancelled: isCancelled)?.frames
    }

    /// All frames of the composition, and their levels of brightness if it has them. `count` asks for fewer
    /// frames, spread evenly over the loop, for a first look at a long animation.
    /// Returns nil if `isCancelled` says so part way.
    func film(count wanted: Int? = nil, isCancelled: () -> Bool = { false }) -> (frames: [Frame], shades: [Shades]?)? {
        if let single = single { return single.film(count: wanted, isCancelled: isCancelled) }
        let count = still ? 1 : min(wanted ?? self.count, self.count)
        var frames: [Frame] = []
        var shades: [Shades] = []
        frames.reserveCapacity(count)
        if shaded { shades.reserveCapacity(count) }
        for n in 0..<max(count, 0) {
            if isCancelled() { return nil }
            // Still layers know their own moment, so the time only matters for those that move.
            let t = Double(n) / Double(count)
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

extension Frames {
    static func of(_ composition: Composition) -> [Frame] {
        CompositionRenderer(composition).frames() ?? []
    }
}
