import Foundation

/// Random designs, and small random changes to a design.
struct Randomizer {
    /// Gives numbers from 0 up to 1. Tests replace it to get the same result every time.
    var random: () -> Double = { Double.random(in: 0..<1) }

    private func pick<T>(_ items: [T]) -> T {
        items[min(Int(random() * Double(items.count)), items.count - 1)]
    }

    private func whole(_ limit: Double) -> Int {
        Int((random() * limit).rounded(.down))
    }

    /// A random value for a slider, or one close to `near`.
    func value(_ p: Control, near: Double? = nil) -> Double {
        var low = p.randomLow, high = p.randomHigh
        if let near = near {
            let w = (p.high - p.low) * 0.12
            low = JS.max(p.low, near - w)
            high = JS.min(p.high, near + w)
            if p.step >= 1 && p.high - p.low <= 12 {
                low = near
                high = near
            }
        }
        let stepped = JS.round((low + random() * (high - low)) / p.step) * p.step
        return JS.fixed(JS.clamp(stepped, p.low, p.high), 3)
    }

    /// Not too dark, not too crowded, and it moves.
    static func isGood(_ design: Design) -> Bool {
        let frames = Frames.of(design)
        let share = Frames.share(frames)
        let moves = design.isStill || Set(frames).count > 6
        return share > 0.03 && share < 0.42 && moves
    }

    func surprise(_ current: Design) -> Design {
        switch current.kind {
        case .pattern: return randomPattern(current)
        case .solid: return randomSolid(current)
        case .text: return randomText(current)
        }
    }

    /// Another font and movement for the same text.
    private func randomText(_ current: Design) -> Design {
        var result = current
        for _ in 0..<30 {
            result.x.font = pick(PixelFont.all).key
            result.x.fit = pick(TextFit.allCases)
            result.x.move = pick(TextMove.allCases)
            result.x.wide = random() < 0.15
            result.x.gap = 0
            result.x.speed = result.x.move.startSpeed
            let plan = TextPlan.of(result.x)
            if !plan.isTooWide && !plan.isCut && plan.clippedRows < 2 && !result.sameLook(as: current) { break }
        }
        return result
    }

    private func randomSolid(_ current: Design) -> Design {
        var result = current
        for _ in 0..<30 {
            let solid = pick(Solid.all)
            let motions = Motion.all.map { $0.key }.filter { m in
                m != "still" && (!solid.isLong || ["spin", "swing", "wobble"].contains(m))
            }
            let motion = pick(motions)
            var o = SolidSettings.design(solid.key, motion)
            o.still = current.o.still
            o.at = current.o.at
            o.speed = 3 + whole(2)
            if motion != "fly" {
                o.ry = JS.round(random() * 90 - 45)
                if !solid.isLong && !["bounce", "roll", "orbit"].contains(motion) && random() < 0.35 {
                    o.num = 2 + whole(2)
                    o.off = 30
                }
            } else {
                o.rx = 0
                o.rz = 0
            }
            if random() < 0.2 {
                o.bg = pick(["Vortex", "Deep plasma", "Silk", "Marble"])
            }
            o.size = SolidRender.fit(o)
            if o.num > 1 && motion != "fly" && motion != "orbit" {
                o.size = JS.fixed(JS.min(o.size, Double(Badge.width) / Double(o.num) / 2.9), 2)
            }
            o.n = "Random " + solid.name.lowercased()
            result.o = o
            if Randomizer.isGood(result) { break }
        }
        return result
    }

    private func randomPattern(_ current: Design) -> Design {
        let keys = LayerFunction.all.map { $0.key }.filter { $0 != "custom" && $0 != "random" }
        var candidate = current
        for _ in 0..<30 {
            let count = 1 + whole(2.6)
            var layers: [Layer] = []
            for j in 0..<count {
                let function = LayerFunction.named(pick(keys))
                let bends = j < count - 1 && random() < 0.3
                var op = 0
                var amount = 1.0
                if bends {
                    op = Layer.bend
                    amount = JS.fixed(0.2 + random() * 0.8, 2)
                } else if j > 0 {
                    op = whole(5)
                    amount = JS.fixed(0.4 + random() * 0.6, 2)
                }
                layers.append(Layer(function.key, function.sliders.map { value($0) }, op: op, amt: amount))
            }
            var g = PatternSettings()
            g.still = current.g.still
            g.at = current.g.at
            g.speed = 3 + whole(2)
            g.sym = random() < 0.3 ? 1 + whole(3) : 0
            g.mode = pick([0, 0, 0, 1, 2])
            g.w = 0.25
            g.amountValue = PatternRender.tuned(layers: layers, settings: g, want: 0.2 + random() * 0.1)
            candidate.kind = .pattern
            candidate.ls = layers
            candidate.g = g
            if Randomizer.isGood(candidate) { break }
        }
        candidate.g.n = "Random pattern"
        return candidate
    }

    /// The same design with its angles, or its slider values, moved a little.
    func vary(_ original: Design) -> Design {
        if original.isText { return randomText(original) }
        var result = original
        for _ in 0..<20 {
            result = original
            if result.isSolid {
                func nudge(_ v: Double, _ w: Double, _ low: Double, _ high: Double) -> Double {
                    JS.round(JS.clamp(v + (random() * 2 - 1) * w, low, high))
                }
                var q = result.o
                q.rx = nudge(q.rx, 16, -90, 90)
                q.ry = Editing.wrapAngle(q.ry + random() * 50 - 25)
                q.rz = nudge(q.rz, 14, -180, 180)
                if q.swing != 0 { q.swing = nudge(q.swing, 14, 10, 90) }
                if q.wob != 0 { q.wob = nudge(q.wob, 8, 5, 45) }
                if q.go != 4 { q.size = JS.min(q.size, SolidRender.fit(q)) }
                result.o = q
            } else {
                for i in result.ls.indices {
                    let sliders = result.ls[i].function.sliders
                    result.ls[i].v = result.ls[i].v.enumerated().map { j, v in
                        j < sliders.count ? value(sliders[j], near: v) : v
                    }
                }
            }
            if Randomizer.isGood(result) { break }
        }
        return result
    }
}
