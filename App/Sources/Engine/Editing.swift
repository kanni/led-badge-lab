import Foundation

/// The rules that keep a design sensible while it is edited. They match the web version.
enum Editing {
    private static var naturalSizes: [String: Double] = [:]
    private static let lock = NSLock()

    /// The size at which a shape just fills the badge. The Size slider shows sizes relative to it.
    static func naturalSize(of shape: String) -> Double {
        lock.lock()
        if let known = naturalSizes[shape] {
            lock.unlock()
            return known
        }
        lock.unlock()
        let solid = Solid.named(shape)
        let size = SolidRender.fit(SolidSettings.design(solid.key, solid.spinAxis != nil ? "still" : "spin"))
        lock.lock()
        naturalSizes[shape] = size
        lock.unlock()
        return size
    }

    private static func resetAngles(_ o: inout SolidSettings, _ solid: Solid) {
        o.rx = solid.tilt ?? 23
        o.ry = 0
        o.rz = solid.roll ?? 0
    }

    static func setShape(_ o: inout SolidSettings, _ key: String) {
        let solid = Solid.named(key)
        let motion = Motion.key(of: o)
        o.shape = solid.key
        resetAngles(&o, solid)
        o.wide = 1
        if !motion.isEmpty {
            Motion.values(motion, shape: solid.key).apply(to: &o)
        }
        if motion == "fly" {
            o.rx = 0
            o.rz = 0
            o.off = 0
        }
        o.size = SolidRender.fit(o)
        o.n = solid.name
    }

    static func setMotion(_ o: inout SolidSettings, _ motion: String) {
        guard !motion.isEmpty else { return }
        let was = Motion.key(of: o)
        let solid = o.solid
        Motion.values(motion, shape: o.shape).apply(to: &o)
        if motion == "fly" {
            o.num = 4
            o.off = 0
            o.rx = 0
            o.rz = 0
        } else if motion == "orbit" {
            o.num = 2
        } else if motion == "still" && o.ry == 0 && !solid.isFlat && !solid.isLong {
            o.ry = 30
        } else if was == "fly" || was == "orbit" {
            o.num = 1
        }
        if was == "fly" && motion != "fly" {
            o.rx = solid.tilt ?? 23
            o.off = 45
            if let roll = solid.roll { o.rz = roll }
        }
        o.size = SolidRender.fit(o)
    }

    static func setMove(_ x: inout TextSettings, _ move: TextMove) {
        guard move != x.move else { return }
        x.move = move
        x.speed = move.startSpeed
    }

    static func resetAngle(_ o: inout SolidSettings) {
        resetAngles(&o, o.solid)
        if o.go == 4 {
            o.rx = 0
            o.rz = 0
        }
        o.size = SolidRender.fit(o)
    }

    /// More copies need a smaller shape so that they do not touch.
    static func setCopies(_ o: inout SolidSettings, _ count: Int) {
        o.num = min(max(count, 1), 5)
        let room = Double(Badge.width) / Double(o.num)
        if o.num > 1 && o.size * 2.9 * o.wide > room {
            o.size = JS.fixed(JS.max(1, room / 2.9 / o.wide), 2)
        }
    }

    static func wrapAngle(_ v: Double) -> Double {
        JS.md(JS.round(v) + 180, 360) - 180
    }

    /// Turning by dragging: the start angles and how far the finger moved, in points.
    static func turn(_ o: inout SolidSettings, fromTilt rx: Double, turn ry: Double, dx: Double, dy: Double) {
        o.ry = wrapAngle(ry - dx * 0.8)
        o.rx = JS.round(JS.clamp(rx + dy * 0.8, -90, 90))
    }

    // The Size slider of a pattern works in doublings, so that the middle of the slider is 100%.
    static let zoomSlider = Control(key: "zoom", name: "Size", low: -1.7, high: 1.58, step: 0.02, start: 0)

    static func zoomSliderValue(_ zoom: Double) -> Double {
        JS.fixed(log2(zoom), 2)
    }

    static func zoom(fromSlider v: Double) -> Double {
        JS.fixed(JS.clamp(pow(2, v), 0.3, 3), 2)
    }

    // MARK: Short descriptions for the rows that open more settings

    private static func list(_ parts: [String?]) -> String {
        parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private static func times(_ v: Int, _ word: String) -> String? {
        if v == 0 { return nil }
        let plural = abs(v) > 1 ? "s" : ""
        return "\(abs(v)) \(word)\(plural)"
    }

    static func number(_ v: Double) -> String {
        let rounded = JS.fixed(v, 2)
        if rounded == rounded.rounded() && abs(rounded) < 1e9 {
            return String(Int(rounded))
        }
        var text = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), rounded)
        while text.hasSuffix("0") { text.removeLast() }
        return text
    }

    static let movements = ["Backward", "Frozen", "Forward", "Double"]

    static func layerSummary(_ d: Design, _ index: Int) -> String {
        guard index < d.ls.count else { return "" }
        let l = d.ls[index]
        if !l.on { return "Off" }
        if l.op == Layer.bend { return "Bends the next" }
        return index > 0 ? Layer.operations[l.op] : ""
    }

    static func outputSummary(_ g: PatternSettings) -> String {
        ["Above \(number(g.level))", "Outline at \(number(g.level))", "Repeating bands", "Dithered shades"][g.mode]
    }

    static func spaceSummary(_ g: PatternSettings) -> String {
        list(["\(Int(JS.round(g.zoom * 100)))%", "\(number(g.rot))°",
              g.px != 0 || g.py != 0 ? "moved" : nil, g.spin != 0 ? "turning" : nil])
    }

    static func timeSummary(_ d: Design) -> String {
        d.isStill ? "Moment \(number(d.moment))" : "\(d.frameCount) frames, speed \(d.speed)"
    }

    static func angleSummary(_ o: SolidSettings) -> String {
        [o.rx, o.ry, o.rz].map { number($0) + "°" }.joined(separator: ", ")
    }

    static func movementSummary(_ o: SolidSettings) -> String {
        let text = list([times(o.sy, "spin"), times(o.sx, "tumble"), times(o.sz, "roll"),
                         o.go != 0 ? SolidSettings.travels[o.go].lowercased() : nil])
        if !text.isEmpty { return text }
        return o.swing != 0 || o.sway != 0 || o.wob != 0 || o.pulse != 0 ? "Swinging" : "None"
    }

    static func lookSummary(_ o: SolidSettings) -> String {
        list([SolidSettings.surfaces[o.fill], o.num > 1 ? "\(o.num) copies" : nil, o.persp != 0 ? "perspective" : nil])
    }
}

/// What the line under the preview says.
struct PreviewInfo: Equatable {
    var litPercent = 0
    var warning: String?
    var text = ""

    static func make(for design: Design, frames: [Frame], loopEnd: Frame?) -> PreviewInfo {
        if design.isText { return text(for: design) }
        let percent = Int(JS.round(Frames.share(frames) * 100))
        var info = PreviewInfo()
        info.litPercent = percent
        var jumps = false
        if let loopEnd = loopEnd, let first = frames.first, !design.isStill, !design.isSolid {
            jumps = Frames.difference(loopEnd, first) > 8
        }
        if jumps {
            info.warning = "This jumps when it repeats. Use whole numbers for cycles."
        } else if percent > 50 && !design.isInverted && !design.isSolid {
            info.warning = "Crowded. Lower Amount to calm it down."
        } else if percent < 2 {
            info.warning = "Almost dark. Raise \(design.isSolid ? "Size" : "Amount")."
        }
        let name = design.name.isEmpty ? (design.isSolid ? design.o.solid.name : "My pattern") : design.name
        let length = design.isStill ? "still image" : design.loopText + " s loop"
        info.text = "\(name) · \(length) · \(percent)% lit"
        return info
    }

    /// One layer alone is described as its design. Several are described together.
    static func make(for composition: Composition, frames: [Frame], loopEnd: Frame?) -> PreviewInfo {
        if let only = composition.only { return make(for: only, frames: frames, loopEnd: loopEnd) }
        let percent = Int(JS.round(Frames.share(frames) * 100))
        var info = PreviewInfo()
        info.litPercent = percent
        let shown = composition.visible
        let total = composition.frameCount
        if let warning = shown.first(where: { $0.isText }).flatMap({ text(for: $0).warning }) {
            info.warning = warning
        } else if shown.contains(where: { $0.isText && !$0.isStill && $0.frameCount > total }) {
            // The loop is shorter than the text's own, so the text is shown in larger steps.
            info.warning = "The text is too long to move smoothly among layers. Shorten it."
        } else if percent < 2 {
            info.warning = "Almost dark. Make a layer larger or brighter."
        }
        let name = composition.name.isEmpty ? "My design" : composition.name
        let length = composition.isStill ? "still image" : composition.loopText + " s loop"
        info.text = "\(name) · \(composition.layers.count) layers · \(length) · \(percent)% lit"
        return info
    }

    private static func text(for design: Design) -> PreviewInfo {
        let x = design.x
        let plan = TextPlan.of(x)
        var info = PreviewInfo()
        if x.title.isEmpty {
            info.warning = "Type a text to show."
        } else if plan.missing > 0 {
            info.warning = plan.missing == 1 ? "This font lacks 1 character. It is left out."
                : "This font lacks \(plan.missing) characters. They are left out."
        } else if plan.isTooWide {
            info.warning = "Too wide for the badge. Choose Scroll, Word by Word or a smaller font."
        } else if plan.isCut {
            info.warning = "Too long. The end is left out."
        } else if plan.clippedRows > (x.usedFit == .tall ? 2 : 1) {
            info.warning = "The tallest letters are cut off. Choose " + (x.usedFit == .tall ? "One Line." : "a smaller font.")
        }
        info.text = "\(x.pixelFont.name) · \(design.isStill ? "still image" : design.loopText + " s loop")"
        return info
    }
}
