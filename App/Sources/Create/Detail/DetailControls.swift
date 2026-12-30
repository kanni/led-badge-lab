import SwiftUI

extension ValueSlider {
    /// A slider for one setting of the design. One drag is one step for Undo.
    init(_ model: LabModel, _ control: Control, id: String, title: String? = nil, value: Double, text: String,
         spoken: String? = nil, set: @escaping (inout Design, Double) -> Void) {
        self.init(title: title ?? control.name, value: value, low: control.low, high: control.high, step: control.step,
                  text: text, spoken: spoken,
                  onEditing: { model.gesture(id, active: $0) },
                  onChange: { v in model.edit(id, named: "Change \(title ?? control.name)") { set(&$0, v) } })
    }
}

/// Sliders for a list of pattern settings.
struct PatternSliders: View {
    let model: LabModel
    let controls: [Control]

    var body: some View {
        ForEach(controls, id: \.key) { control in
            let v = model.design.g[control.key]
            ValueSlider(model, control, id: "g." + control.key, value: v,
                        text: control.key == "rot" ? ValueText.degrees(v) : ValueText.plain(v)) { $0.g[control.key] = $1 }
        }
    }
}

/// Sliders for a list of 3D settings.
struct SolidSliders: View {
    let model: LabModel
    let controls: [Control]

    var body: some View {
        ForEach(controls, id: \.key) { control in
            let v = model.design.o[control.key]
            ValueSlider(model, control, id: "o." + control.key, value: v, text: text(control.key, v)) { $0.o[control.key] = $1 }
        }
    }

    private func text(_ key: String, _ v: Double) -> String {
        if key == "size" {
            return ValueText.percent(v / Editing.naturalSize(of: model.design.o.shape) * 100)
        }
        return SolidSettings.degrees.contains(key) ? ValueText.degrees(v) : ValueText.plain(v)
    }
}

/// A row that opens a further screen and says in a few words what is set there.
struct SummaryLink: View {
    let title: String
    let summary: String
    let route: Route

    var body: some View {
        NavigationLink(value: route) {
            LabeledContent(title) {
                Text(summary)
                    .lineLimit(1)
            }
        }
    }
}
