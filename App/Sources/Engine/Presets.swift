import Foundation

/// A named starting point.
struct Preset: Identifiable {
    let name: String
    let design: Design

    var id: String { design.kind.rawValue + ":" + name }

    /// Whether a layer looks like this preset. A text preset is a style, whatever the text says,
    /// and a 3D preset that brings a pattern behind it is matched by its shape: the pattern is a layer of its own.
    func matches(_ layer: Design) -> Bool {
        var mine = design
        if mine.isText { mine.x.text = layer.x.text }
        if mine.isSolid && layer.o.bg.isEmpty {
            mine.o.bg = ""
            mine.o.soft = nil
        }
        return mine.sameLook(as: layer)
    }
}

enum Presets {
    // Short forms for the layers below.
    private static func noise(_ w: Double, _ h: Double, _ seed: Double, _ changes: Double, _ op: Int = 0, _ amt: Double = 1) -> Layer {
        Layer("noise", [w, h, seed, changes], op: op, amt: amt)
    }

    private static func wave(_ length: Double, _ angle: Double, _ cycles: Double, _ phase: Double = 0, _ op: Int = 0, _ amt: Double = 1) -> Layer {
        Layer("wave", [length, angle, cycles, phase], op: op, amt: amt)
    }

    private static func rings(_ spacing: Double, _ cycles: Double, _ x: Double, _ flatten: Double = 1, _ op: Int = 0, _ amt: Double = 1) -> Layer {
        Layer("rings", [spacing, cycles, x, flatten], op: op, amt: amt)
    }

    private static func rays(_ count: Double, _ cycles: Double, _ x: Double, _ twist: Double, _ op: Int = 0, _ amt: Double = 1) -> Layer {
        Layer("rays", [count, cycles, x, twist], op: op, amt: amt)
    }

    private static func pattern(_ name: String, _ layers: [Layer], _ change: (inout PatternSettings) -> Void) -> Preset {
        var design = Design()
        design.kind = .pattern
        design.ls = layers
        var g = PatternSettings()
        change(&g)
        g.n = name
        design.g = g
        return Preset(name: name, design: design)
    }

    static let patterns: [Preset] = {
        var list: [Preset] = []
        list.append(pattern("Vortex", [Layer("rays", [2, 1, 0, 3])]) { $0.level = 0.35 })
        list.append(pattern("Galaxy", [rays(2, 1, 0, 5), noise(5, 3, 21, 1, 0, 0.5)]) { $0.level = 0.45 })
        list.append(pattern("Pinwheel", [rays(5, 1, 0, 1.5)]) { $0.level = 0.35 })
        list.append(pattern("Spiral plasma", [rays(2, 1, 0, 3), wave(20, 35, -1, 0, 0, 0.8), noise(9, 4, 5, 1, 0, 0.8)]) {
            $0.level = 0.55
            $0.speed = 3
        })
        list.append(pattern("Whirlpool", [noise(10, 5, 8, 1, 5, 0.5), rays(3, 1, 0, 4)]) { $0.level = 0.35 })
        list.append(pattern("Black hole", [rays(3, 1, 0, -5), Layer("custom", [1, 1, 0, 0], op: 3, amt: 1, src: "(r - 3.2)/2")]) { $0.level = 0.3 })
        list.append(pattern("Spiral lines", [rays(2, 1, 0, 4)]) {
            $0.mode = 1
            $0.level = 0
            $0.w = 0.42
        })
        list.append(pattern("Hypnosis", [rays(1, 1, 0, 0, 5, 0.35), rings(9, 1, 0, 1)]) { $0.level = 0.3 })
        list.append(pattern("Plasma", [Layer("wave", [24, 30, 1, 0]), Layer("rings", [20, 1, 8, 1.4]), Layer("noise", [10, 5, 4, 1])]) {
            $0.mode = 2
            $0.k = 0.75
            $0.w = 0.35
            $0.level = 0
        })
        list.append(pattern("Deep plasma", [wave(28, 20, 1), rings(22, 1, 10, 1.5), wave(16, 80, -1), rings(15, -1, -12, 1.2, 0, 0.8)]) {
            $0.level = 0.6
            $0.speed = 3
        })
        list.append(pattern("Plasma lines", [wave(26, 40, 1), rings(18, -1, -8, 1.3), wave(17, -50, 1, 1)]) {
            $0.mode = 1
            $0.level = 0.2
            $0.w = 0.4
            $0.speed = 3
        })
        list.append(pattern("Acid", [noise(12, 6, 2, 1, 5, 1.1), wave(13, 30, 1)]) {
            $0.level = 0.35
            $0.speed = 3
        })
        list.append(pattern("Marble", [noise(9, 5, 31, 1, 5, 0.9), rings(14, 1, 0, 1.2)]) {
            $0.level = 0.35
            $0.speed = 3
        })
        list.append(pattern("Silk", [wave(38, 70, 1, 0, 5, 0.6), wave(24, -20, -1, 0, 5, 0.4), wave(11, 15, 1)]) {
            $0.level = 0.4
            $0.speed = 3
        })
        list.append(pattern("Zebra", [noise(11, 6, 44, 1, 5, 0.9), wave(7, 0, 1)]) {
            $0.level = 0.35
            $0.speed = 3
        })
        list.append(pattern("Contours", [noise(13, 7, 15, 1)]) {
            $0.mode = 2
            $0.k = 1.5
            $0.w = 0.33
            $0.level = 0
            $0.speed = 3
        })
        list.append(pattern("Interference", [Layer("rings", [9, 1, -12, 1]), Layer("rings", [9, 1, 12, 1])]) { $0.level = 0.7 })
        list.append(pattern("Lava", [Layer("noise", [9, 5, 12, 1]), Layer("wave", [30, 0, 1, 0], op: 0, amt: 0.4)]) { $0.level = 0.4 })
        list.append(pattern("Liquid", [Layer("noise", [8, 4, 3, 1], op: 5, amt: 0.9), Layer("wave", [15, 15, 1, 0])]) { $0.level = 0.5 })
        list.append(pattern("Bit rain", [Layer("bits", [3, 3, 0, -1]), Layer("noise", [4, 8, 9, 1], op: 1, amt: 1)]) { $0.level = 0.35 })
        list.append(pattern("Membrane", [Layer("cells", [9, 3, 1, 1.3])]) {
            $0.mode = 1
            $0.level = -0.35
            $0.w = 0.25
        })
        list.append(pattern("Scope", [Layer("scope", [4.5, 22, 1, 0.8]), Layer("scope", [3, 11, -1, 0.8], op: 2, amt: 1)]) { $0.level = 0.2 })
        list.append(pattern("Kaleido", [Layer("wave", [9, 30, 1, 0]), Layer("rings", [14, -1, 0, 1], op: 1, amt: 1)]) {
            $0.sym = 3
            $0.level = 0.25
        })
        list.append(pattern("Pulse", [Layer("shape", [14, 4, 0.6, 1]), Layer("ramp", [8, 0, 1, 0], op: 1, amt: 1)]) { $0.level = 0.12 })
        list.append(pattern("Halftone", [Layer("wave", [40, 10, 1, 0]), Layer("wave", [22, 70, -1, 0], op: 0, amt: 0.5)]) {
            $0.mode = 3
            $0.gain = 0.6
            $0.level = 0.35
        })
        list.append(pattern("Orbit", [Layer("blob", [15, 3, 4.5, 2]), Layer("blob", [15, 3, 4.5, 3], op: 2, amt: 1)]) {
            $0.sym = 0
            $0.level = 0.1
            $0.mode = 1
            $0.w = 0.22
        })
        return list
    }()

    private static func solid(_ name: String, _ shape: String, _ motion: String, _ size: Double,
                              _ change: (inout SolidSettings) -> Void = { _ in }) -> Preset {
        var o = SolidSettings.design(shape, motion)
        o.size = size
        change(&o)
        o.n = name
        var design = Design()
        design.kind = .solid
        design.o = o
        return Preset(name: name, design: design)
    }

    /// The sizes were made with `SolidRender.fit`.
    static let solids: [Preset] = {
        var list: [Preset] = []
        list.append(solid("Cube", "cube", "spin", 3))
        list.append(solid("Zoom rings", "ring", "fly", 4.4) {
            $0.rz = 0
            $0.sz = 0
        })
        list.append(solid("Diamond", "diamond", "spin", 3.1))
        list.append(solid("Infinity", "infinity", "swing", 4) {
            $0.swing = 70
            $0.sway = 0
        })
        list.append(solid("Spiral flight", "spiral", "fly", 4.4))
        list.append(solid("Tumble", "cube", "tumble", 2.6))
        list.append(solid("Ribbon", "ribbon", "still", 3.2))
        list.append(solid("Three cubes", "cube", "spin", 3) {
            $0.num = 3
            $0.off = 30
        })
        list.append(solid("Tunnel", "cube", "fly", 3) {
            $0.rx = 0
            $0.sz = 0
        })
        list.append(solid("Orbit", "diamond", "orbit", 2.2))
        list.append(solid("Helix", "helix", "spin", 4.4))
        list.append(solid("Shape shift", "morph", "spin", 3.2))
        list.append(solid("Heart", "heart", "swing", 3.4))
        list.append(solid("Wavy ring", "wavy", "spin", 3.3))
        list.append(solid("Twist box", "twist", "spin", 3.2))
        list.append(solid("Spring", "spring", "spin", 4.4))
        list.append(solid("Planet", "saturn", "still", 3.9) {
            $0.sway = 14
            $0.ry = 0
        })
        list.append(solid("Hourglass", "hourglass", "spin", 2.8))
        list.append(solid("Twisting tunnel", "cube", "fly", 3) { $0.rx = 0 })
        list.append(solid("Rolling box", "cube", "roll", 2.7))
        list.append(solid("Breathing", "prism", "breathe", 3.4))
        list.append(solid("Cube in plasma", "cube", "spin", 3) { $0.bg = "Deep plasma" })
        list.append(solid("Gem in a vortex", "gem", "spin", 3.4) { $0.bg = "Vortex" })
        return list
    }()

    /// Styles for text. The text inside is only for their picture: choosing one keeps the user's own text.
    static let texts: [Preset] = [
        text("Headline", "NEWS", "headline", .scroll),
        text("Tiny ticker", "ticker text", "tiny", .scroll),
        text("Two lines", "TWO LINES", "micro", .still) { $0.fit = .two },
        text("Two line ticker", "TWO LINES THAT SCROLL", "tiny", .scroll) { $0.fit = .two },
        text("Double height", "TALL", "tiny", .scroll) { $0.fit = .tall },
        text("Stretched", "WIDE", "micro", .scroll) { $0.wide = true },
        text("Poster", "HELLO", "poster", .scroll),
        text("Poster words", "BIG", "poster", .words, speed: 3),
        text("Typewriter", "Dear", "fixed6", .type, speed: 5),
        text("Console", "$ run", "console", .type, speed: 5),
        text("Arcade", "START", "arcade", .blink, speed: 4),
        text("Rolling", "Next", "slab", .roll, speed: 5),
        text("Wave", "wavy", "sansbold", .wave, speed: 6),
        text("Name tag", "Name", "headline", .still),
        text("Book", "Chapter", "serif", .words, speed: 3),
        text("Postcard", "Ciao!", "italic", .scroll)
    ]

    private static func text(_ name: String, _ sample: String, _ font: String, _ move: TextMove, speed: Int = 7,
                             _ change: (inout TextSettings) -> Void = { _ in }) -> Preset {
        var design = Design()
        design.kind = .text
        design.x.text = sample
        design.x.font = font
        design.x.move = move
        design.x.speed = speed
        change(&design.x)
        return Preset(name: name, design: design)
    }

    private static let patternsByName: [String: Preset] = Dictionary(uniqueKeysWithValues: patterns.map { ($0.name, $0) })

    static func pattern(named name: String) -> Preset? {
        patternsByName[name]
    }

    static func all(for kind: DesignKind) -> [Preset] {
        switch kind {
        case .pattern: return patterns
        case .solid: return solids
        case .text: return texts
        }
    }

    /// What the app shows on its first start: the Vortex pattern, with the cube waiting under 3D.
    static var first: Design {
        var design = patterns[0].design
        design.o = solids[0].design.o
        return design
    }

    /// The preset that looks the same as this design, if there is one.
    static func matching(_ design: Design) -> Preset? {
        guard design.isText else { return all(for: design.kind).first { $0.design.sameLook(as: design) } }
        // A text preset is a style, whatever the text says.
        return texts.first { preset in
            var styled = preset.design
            styled.x.text = design.x.text
            return styled.sameLook(as: design)
        }
    }
}
