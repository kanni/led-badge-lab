import SwiftUI

/// The 3D shape: a line drawing that the finger turns on the display.
enum SolidKind {
    static let module = KindModule(
        kind: .solid,
        title: "3D",
        name: "3D",
        symbol: "cube",
        note: "A shape that turns in space",
        presets: Presets.solids,
        knobs: { _ in [.solidShape, .solidSize, .copies, .speed, .roll] },
        ownName: { design in
            let name: String = design.o.n.isEmpty ? design.o.solid.name : design.o.n
            return name + " *"
        },
        layerName: { design in
            design.o.n.isEmpty ? design.o.solid.name : design.o.n
        },
        display: { model, _, readout in
            AnyView(TurnDisplay(model: model, readout: readout))
        },
        keyRow: { model, _, height in
            AnyView(MotionKeys(model: model, height: height))
        },
        lampRow: { model in
            AnyView(SolidLampKeys(model: model))
        })
}

/// The key row for a 3D shape: the motions. None is lit when the movement was set by hand in the detailed screens.
struct MotionKeys: View {
    let model: LabModel
    var height: CGFloat = 44

    private static let titles: [String: String] = [
        "spin": "SPIN", "swing": "SWING", "tumble": "TUMBLE", "wobble": "WOBBLE", "breathe": "BREATHE",
        "bounce": "SIDE TO SIDE", "roll": "ROLL ACROSS", "hover": "FLOAT", "fly": "FLY", "orbit": "ORBIT",
        "still": "NO MOTION"
    ]

    private static let keys: [StripKey] = {
        var list: [StripKey] = []
        for motion in Motion.all {
            let title: String = MotionKeys.titles[motion.key] ?? motion.name.uppercased()
            list.append(StripKey(id: motion.key, title: title, name: motion.name))
        }
        return list
    }()

    var body: some View {
        let current: String = Motion.key(of: model.design.o)
        KeyStrip(keys: MotionKeys.keys, current: current, height: height) { key in
            model.setMotion(key)
        }
    }
}

/// The lamp keys for a 3D shape: the five switches and the output.
struct SolidLampKeys: View {
    let model: LabModel

    var body: some View {
        let design: Design = model.design
        let output: String = Instrument.outputName(design)
        HStack(spacing: Panel.keySpacing) {
            ForEach(Instrument.Modifier.allCases, id: \.rawValue) { modifier in
                LampKey(title: modifier.rawValue.uppercased(),
                        detail: Instrument.detail(modifier, in: design),
                        isOn: Instrument.isOn(modifier, in: design)) {
                    model.edit(named: "Change " + modifier.rawValue.capitalized) { Instrument.toggle(modifier, in: &$0) }
                }
            }
            LampKey(title: "OUTPUT", detail: output, isOn: output != Instrument.solidOutputs[0], isStepped: true) {
                model.edit(named: "Change LED Output") { Instrument.stepOutput(in: &$0) }
            }
        }
    }
}
