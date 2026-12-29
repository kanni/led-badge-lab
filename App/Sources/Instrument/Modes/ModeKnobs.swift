import Foundation

/// One step of the LAYOUT knob of a text: how the lines use the rows, and whether every column is doubled.
struct TextLayoutStep {
    let fit: TextFit
    let wide: Bool
    /// As the panel letters it.
    let text: String
    /// As VoiceOver says it.
    let spoken: String

    /// Letters 5 rows high can stand in two lines or be twice as high. From small to large.
    static let tiny: [TextLayoutStep] = [
        TextLayoutStep(fit: .two, wide: false, text: "2 LINES", spoken: "Two lines"),
        TextLayoutStep(fit: .two, wide: true, text: "2 LN WIDE", spoken: "Two lines, double width"),
        TextLayoutStep(fit: .one, wide: false, text: "1 LINE", spoken: "One line"),
        TextLayoutStep(fit: .one, wide: true, text: "WIDE", spoken: "One line, double width"),
        TextLayoutStep(fit: .tall, wide: false, text: "TALL", spoken: "Double height"),
        TextLayoutStep(fit: .tall, wide: true, text: "TALL WIDE", spoken: "Double height, double width")
    ]

    /// Larger fonts always use one line.
    static let plain: [TextLayoutStep] = [
        TextLayoutStep(fit: .one, wide: false, text: "1 LINE", spoken: "One line"),
        TextLayoutStep(fit: .one, wide: true, text: "WIDE", spoken: "One line, double width")
    ]

    static func steps(for font: PixelFont) -> [TextLayoutStep] {
        font.isTiny ? tiny : plain
    }

    /// The place of a text's layout among the steps its font has.
    static func index(of x: TextSettings) -> Int {
        let all: [TextLayoutStep] = steps(for: x.pixelFont)
        let fit: TextFit = x.usedFit
        let wide: Bool = x.wide
        for i in 0..<all.count where all[i].fit == fit && all[i].wide == wide {
            return i
        }
        return 0
    }

    /// One line at single width.
    static func startIndex(for font: PixelFont) -> Int {
        font.isTiny ? 2 : 0
    }
}

// MARK: 3D

extension PanelKnobs {
    static func solidReading(_ knob: KnobID, design: Design) -> KnobReading {
        let o: SolidSettings = design.o
        var r = KnobReading()
        switch knob {
        case .solidShape:
            let all: [Solid] = Solid.all
            var index = 0
            for i in 0..<all.count where all[i].key == o.shape {
                index = i
            }
            let name: String = o.solid.name
            r.title = "SHAPE"
            r.text = name.uppercased()
            r.spoken = name
            r.value = Double(index)
            r.low = 0
            r.high = Double(max(all.count - 1, 1))
            r.step = 1
            r.reset = 0
            r.clicks = true
            r.tickCount = all.count
            r.showsArc = false
            r.editKey = "o.shape"
            r.editName = "Choose Shape"
        case .solidSize:
            let control: Control = SolidSettings.look[0]
            let natural: Double = Editing.naturalSize(of: o.shape)
            // Shown as the Size slider shows it: relative to the size at which the shape just fills the badge.
            r.title = "SIZE"
            r.text = ValueText.percent(o.size / max(natural, 0.01) * 100)
            r.spoken = r.text
            r.value = o.size
            r.low = control.low
            r.high = control.high
            r.step = control.step
            r.reset = natural
            r.editKey = "o.size"
            r.editName = "Change Size"
        case .copies:
            let control: Control = SolidSettings.copies[0]
            r.title = "COPIES"
            r.text = "\(o.num)"
            r.spoken = o.num == 1 ? "1 copy" : "\(o.num) copies"
            r.value = Double(o.num)
            r.low = control.low
            r.high = control.high
            r.step = control.step
            r.reset = control.start
            r.clicks = true
            r.tickCount = 5
            r.editKey = "o.num"
            r.editName = "Change Copies"
        case .roll:
            let control: Control = SolidSettings.angles[2]
            r.title = "ROLL"
            r.text = ValueText.degrees(o.rz)
            r.spoken = "\(Int(o.rz.rounded())) degrees"
            r.value = o.rz
            r.low = control.low
            r.high = control.high
            r.step = control.step
            r.reset = o.solid.roll ?? control.start
            r.tickCount = 9
            r.showsArc = false
            r.editKey = "o.rz"
            r.editName = "Change Roll"
        default:
            break
        }
        return r
    }

    static func setSolid(_ knob: KnobID, to value: Double, key: String, name: String, model: LabModel) {
        switch knob {
        case .solidShape:
            let all: [Solid] = Solid.all
            let index = Int(value.rounded())
            guard index >= 0, index < all.count else { return }
            let shape: String = all[index].key
            if model.design.o.shape == shape { return }
            // The same as `LabModel.setShape`, with a key so that one drag over many shapes is one step for Undo.
            model.edit(key, named: name) { Editing.setShape(&$0.o, shape) }
        case .solidSize:
            model.edit(key, named: name) { $0.o.size = value }
        case .copies:
            let count = Int(value.rounded())
            model.edit(key, named: name) { Editing.setCopies(&$0.o, count) }
        case .roll:
            model.edit(key, named: name) { $0.o.rz = value }
        default:
            break
        }
    }
}

// MARK: Text

extension PanelKnobs {
    static func textReading(_ knob: KnobID, design: Design) -> KnobReading {
        let x: TextSettings = design.x
        var r = KnobReading()
        switch knob {
        case .font:
            let all: [PixelFont] = PixelFont.all
            var index = 0
            var start = 0
            for i in 0..<all.count {
                if all[i].key == x.pixelFont.key { index = i }
                if all[i].key == "headline" { start = i }
            }
            let name: String = x.pixelFont.name
            r.title = "FONT"
            r.text = name.uppercased()
            r.spoken = name
            r.value = Double(index)
            r.low = 0
            r.high = Double(max(all.count - 1, 1))
            r.step = 1
            r.reset = Double(start)
            r.clicks = true
            r.tickCount = all.count
            r.showsArc = false
            r.editKey = "x.font"
            r.editName = "Choose Font"
        case .layout:
            let steps: [TextLayoutStep] = TextLayoutStep.steps(for: x.pixelFont)
            let index: Int = TextLayoutStep.index(of: x)
            r.title = "LAYOUT"
            r.text = steps[index].text
            r.spoken = steps[index].spoken
            r.value = Double(index)
            r.low = 0
            r.high = Double(max(steps.count - 1, 1))
            r.step = 1
            r.reset = Double(TextLayoutStep.startIndex(for: x.pixelFont))
            r.clicks = true
            r.tickCount = steps.count
            r.showsArc = false
            r.editKey = "x.layout"
            r.editName = "Change Layout"
        case .spacing:
            let control: Control = TextSettings.gaps
            r.title = "SPACING"
            r.text = "+\(x.gap)"
            r.spoken = x.gap == 1 ? "1 extra column" : "\(x.gap) extra columns"
            r.value = Double(x.gap)
            r.low = control.low
            r.high = control.high
            r.step = control.step
            r.reset = control.start
            r.clicks = true
            r.tickCount = 5
            r.editKey = "x.gap"
            r.editName = "Change Letter Spacing"
        default:
            break
        }
        return r
    }

    static func setText(_ knob: KnobID, to value: Double, key: String, name: String, model: LabModel) {
        let index = Int(value.rounded())
        switch knob {
        case .font:
            let all: [PixelFont] = PixelFont.all
            guard index >= 0, index < all.count else { return }
            let font: String = all[index].key
            if model.design.x.font == font { return }
            model.edit(key, named: name) { $0.x.font = font }
        case .layout:
            let font: PixelFont = model.design.x.pixelFont
            let steps: [TextLayoutStep] = TextLayoutStep.steps(for: font)
            guard index >= 0, index < steps.count else { return }
            let step: TextLayoutStep = steps[index]
            let setsFit: Bool = font.isTiny
            model.edit(key, named: name) { design in
                design.x.wide = step.wide
                // A larger font has one line whatever is stored, so its choice for a tiny font is kept.
                if setsFit { design.x.fit = step.fit }
            }
        case .spacing:
            model.edit(key, named: name) { $0.x.gap = min(max(index, 0), 4) }
        default:
            break
        }
    }
}
