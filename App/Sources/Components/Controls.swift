import SwiftUI

/// A system slider with its name and value above it.
struct ValueSlider: View {
    let title: String
    let value: Double
    let low: Double
    let high: Double
    let step: Double
    let text: String
    var spoken: String?
    let onEditing: (Bool) -> Void
    let onChange: (Double) -> Void

    private var snapped: Binding<Double> {
        Binding(
            get: { min(max(value, low), high) },
            set: { raw in
                // Steps count from the low end, as they did in the web version.
                let stepped = low + ((raw - low) / step).rounded() * step
                let tidy = JS.fixed(min(max(stepped, low), high), 4)
                if tidy != value { onChange(tidy) }
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                Spacer(minLength: 8)
                Text(text)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .accessibilityHidden(true)
            slider
                .accessibilityLabel(title)
                .accessibilityValue(spoken ?? text)
        }
    }

    @ViewBuilder
    private var slider: some View {
        // Few steps: let the system snap, and mark them where it does so. Many steps: a smooth slider.
        if (high - low) / step <= 12 {
            Slider(value: snapped, in: low...high, step: step, onEditingChanged: onEditing)
        } else {
            Slider(value: snapped, in: low...high, onEditingChanged: onEditing)
        }
    }
}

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

enum ValueText {
    static func plain(_ v: Double) -> String { Editing.number(v) }
    static func degrees(_ v: Double) -> String { Editing.number(v) + "°" }
    static func percent(_ v: Double) -> String { "\(Int(JS.round(v)))%" }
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
        if key == "bga" { return ValueText.percent(v) }
        return SolidSettings.degrees.contains(key) ? ValueText.degrees(v) : ValueText.plain(v)
    }
}

/// Speed while the design moves, or the moment to show when it is a still image.
struct PaceSlider: View {
    let model: LabModel

    var body: some View {
        let d = model.design
        if d.isStill {
            ValueSlider(model, PatternSettings.moment, id: "t.at", value: d.moment, text: ValueText.plain(d.moment)) { $0.moment = $1 }
        } else {
            ValueSlider(model, PatternSettings.badgeSpeed, id: "t.speed", title: "Speed", value: Double(d.speed),
                        text: d.loopText + " s", spoken: "\(d.speed) of 8, \(d.loopText) seconds per loop") { $0.speed = Int($1) }
        }
    }
}

/// How much of the badge is lit. While a finger is on it, it shows what was asked for, not what came out.
struct AmountSlider: View {
    let model: LabModel
    @State private var isEditing = false
    @State private var wanted = 0.0

    var body: some View {
        let shown = isEditing ? wanted : model.amount
        ValueSlider(title: "Amount", value: shown, low: 2, high: 70, step: 1, text: ValueText.percent(shown),
                    onEditing: { editing in
                        if editing { wanted = model.amount }
                        isEditing = editing
                        model.gesture("amount", active: editing)
                    },
                    onChange: { v in
                        wanted = v
                        model.setAmount(v)
                    })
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
