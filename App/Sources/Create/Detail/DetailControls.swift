import SwiftUI

extension PanelFader {
    /// A fader for one setting of the design. One drag is one step for Undo.
    /// `named` is what Undo calls the setting when it is not the title.
    init(_ model: LabModel, _ control: Control, id: String, title: String? = nil, letter: String = "", named: String? = nil,
         value: Double, text: String, spoken: String? = nil, set: @escaping (inout Design, Double) -> Void) {
        let shown: String = title ?? control.name
        let editName: String = "Change " + (named ?? shown)
        self.init(title: shown, letter: letter, value: value, low: control.low, high: control.high, step: control.step,
                  text: text, spoken: spoken,
                  onEditing: { active in model.gesture(id, active: active) },
                  onChange: { v in model.edit(id, named: editName) { set(&$0, v) } })
    }
}

/// A knob for one setting of the design. One drag is one step for Undo, and a double tap puts it back.
struct DesignKnob: View {
    let model: LabModel
    let control: Control
    let id: String
    /// As the panel letters it. The name of the control is what VoiceOver and Undo say.
    let title: String
    let value: Double
    let text: String
    var spoken: String?
    var reset: Double?
    var size: CGFloat = 60
    let change: (inout Design, Double) -> Void

    private var reading: KnobReading {
        let steps: Int = Int(((control.high - control.low) / control.step).rounded())
        let isLeaning: Bool = control.low < 0 && control.high > 0
        var r = KnobReading()
        r.title = title
        r.text = text
        r.spoken = spoken ?? text
        r.value = value
        r.low = control.low
        r.high = control.high
        r.step = control.step
        r.reset = reset ?? control.start
        r.clicks = steps <= 20
        // Few steps get a mark each. A range with zero in the middle gets marks all round and no arc.
        if steps <= 12 {
            r.tickCount = steps + 1
        } else if isLeaning {
            r.tickCount = 9
        }
        r.showsArc = !isLeaning
        r.editKey = id
        r.editName = "Change " + control.name
        return r
    }

    var body: some View {
        let shown: KnobReading = reading
        Knob(reading: shown, size: size,
             onTouch: { active in model.gesture(id, active: active) },
             onChange: { v in model.edit(id, named: shown.editName) { change(&$0, v) } })
            .accessibilityLabel(Text(control.name))
    }
}

/// A row of knobs for pattern settings.
struct PatternKnobs: View {
    let model: LabModel
    let controls: [Control]
    var size: CGFloat = 60

    /// Shorter lettering where the name of a setting is too long for a knob.
    private static let titles: [String: String] = ["w": "WIDTH", "spin": "TURNS"]

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(controls, id: \.key) { control in
                knob(control)
            }
        }
    }

    private func knob(_ control: Control) -> some View {
        let key: String = control.key
        let v: Double = model.design.g[key]
        let text: String = key == "rot" ? ValueText.degrees(v) : ValueText.plain(v)
        return DesignKnob(model: model, control: control, id: "g." + key,
                          title: PatternKnobs.titles[key] ?? control.name.uppercased(),
                          value: v, text: text, size: size) { design, value in
            design.g[key] = value
        }
    }
}

/// A row of knobs for 3D settings.
struct SolidKnobs: View {
    let model: LabModel
    let controls: [Control]
    var size: CGFloat = 60

    /// Shorter lettering where the name of a setting is too long for a knob.
    private static let titles: [String: String] = [
        "sy": "SPIN", "sx": "TUMBLE", "sz": "ROLL", "sway": "NOD", "swing": "SWING", "pulse": "BREATHE", "persp": "DEPTH"
    ]

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(controls, id: \.key) { control in
                knob(control)
            }
        }
    }

    private func knob(_ control: Control) -> some View {
        let key: String = control.key
        let v: Double = model.design.o[key]
        return DesignKnob(model: model, control: control, id: "o." + key,
                          title: SolidKnobs.titles[key] ?? control.name.uppercased(),
                          value: v, text: text(key, v), reset: start(of: key), size: size) { design, value in
            design.o[key] = value
        }
    }

    private func text(_ key: String, _ v: Double) -> String {
        if key == "size" {
            return ValueText.percent(v / Editing.naturalSize(of: model.design.o.shape) * 100)
        }
        return SolidSettings.degrees.contains(key) ? ValueText.degrees(v) : ValueText.plain(v)
    }

    /// Where a double tap puts the settings that start differently for each shape. Nil for the others.
    private func start(of key: String) -> Double? {
        let solid: Solid = model.design.o.solid
        switch key {
        case "size": return Editing.naturalSize(of: model.design.o.shape)
        case "rx": return solid.tilt
        case "rz": return solid.roll
        default: return nil
        }
    }
}

/// A wide key that opens a further screen and says in a few words what is set there.
struct BoardLink: View {
    let title: String
    let detail: String
    let symbol: String
    let route: Route

    var body: some View {
        NavigationLink(value: route) {
            BoardKeyLabel(title: title, detail: detail, symbol: symbol)
        }
        .buttonStyle(PanelKeyStyle())
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(detail))
        .accessibilityShowsLargeContentViewer {
            Text(title)
        }
    }
}

/// The key that opens what can be written in a formula.
struct ReferenceKey: View {
    var body: some View {
        NavigationLink(value: Route.reference) {
            PanelLinkLabel(title: "FORMULA HELP")
        }
        .buttonStyle(PanelKeyStyle())
        .accessibilityLabel(Text("Formula Reference"))
    }
}

/// Still or moving, swapping light and dark, and a small random change. The same for patterns and 3D.
struct MakeKeys: View {
    let model: LabModel

    var body: some View {
        let isStill: Bool = model.design.isStill
        let isInverted: Bool = model.design.isInverted
        HStack(spacing: Panel.keySpacing) {
            LampKey(title: "STILL", detail: isStill ? "ONE PICTURE" : "OFF", isOn: isStill) {
                model.edit(named: "Change Still Image") { $0.isStill = !isStill }
            }
            .accessibilityHint(Text("One picture in place of an animation. Choose its moment under Time."))
            LampKey(title: "INVERT", detail: isInverted ? "ON" : "OFF", isOn: isInverted) {
                model.edit(named: "Swap Light and Dark") { $0.isInverted = !isInverted }
            }
            PanelActionKey(title: "NUDGE", name: "Small Random Change", symbol: "dice") {
                model.vary()
            }
            .disabled(model.isThinking)
        }
        .frame(height: 54)
    }
}
