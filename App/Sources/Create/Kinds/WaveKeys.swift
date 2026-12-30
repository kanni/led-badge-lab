import SwiftUI

/// One period of a curve as a line, for the face of a wave key.
struct WaveIcon: Shape {
    /// Values from -1 to 1, from the start of the period to its end.
    let samples: [Double]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard samples.count > 1 else { return path }
        let last: CGFloat = CGFloat(samples.count - 1)
        for i in 0..<samples.count {
            let x: CGFloat = rect.minX + rect.width * CGFloat(i) / last
            let value: CGFloat = CGFloat(min(max(samples[i], -1), 1))
            let y: CGFloat = rect.midY - value * rect.height / 2
            if i == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
        return path
    }

    /// The curve of a stock wave, read out at 49 places. Made once for each wave.
    static let stock: [Curve.Shape: [Double]] = {
        var result: [Curve.Shape: [Double]] = [:]
        for shape in Curve.Shape.allCases {
            let table: [Double] = Curve.table(shape)
            var samples: [Double] = []
            for i in 0...48 {
                samples.append(Curve.value(table, at: Double(i) / 48))
            }
            result[shape] = samples
        }
        return result
    }()
}

/// The row of keys that set the curve to a stock wave, and SMOOTH, which calms the curve a little with each tap.
struct WaveKeys: View {
    let model: LabModel
    @Environment(\.ledTint) private var tint

    var body: some View {
        let canShape: Bool = Instrument.canShape(model.design)
        let current: [Double] = canShape ? Instrument.curve(of: model.design) : []
        HStack(spacing: Panel.keySpacing) {
            ForEach(Curve.Shape.allCases, id: \.rawValue) { shape in
                waveKey(shape, isCurrent: canShape && current == Curve.table(shape))
            }
            smoothKey
        }
        .disabled(!canShape)
    }

    private func waveKey(_ shape: Curve.Shape, isCurrent: Bool) -> some View {
        let name: String = shape.rawValue.capitalized + " Wave"
        return Button {
            model.edit("g.curve.shape", named: "Set Wave") { Instrument.setCurve(Curve.table(shape), in: &$0) }
        } label: {
            WaveIcon(samples: WaveIcon.stock[shape] ?? [])
                .stroke(isCurrent ? Panel.lit(tint) : Panel.label,
                        style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                .frame(width: 28, height: 12)
        }
        .buttonStyle(PanelKeyStyle(isLit: isCurrent))
        .accessibilityLabel(Text(name))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Text(name)
        }
    }

    private var smoothKey: some View {
        Button {
            model.edit("g.curve.smooth", named: "Smooth Wave") { design in
                let smoothed: [Double] = Curve.smoothed(Instrument.curve(of: design))
                Instrument.setCurve(smoothed, in: &design)
            }
        } label: {
            Text("SMOOTH")
                .font(Panel.text(8.5))
                .foregroundStyle(Panel.label)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 2)
        }
        .buttonStyle(PanelKeyStyle())
        .accessibilityLabel(Text("Smooth the Wave"))
        .accessibilityShowsLargeContentViewer {
            Text("Smooth")
        }
    }
}

/// The row of keys with a lamp: the five modifiers and the output.
struct LampKeys: View {
    let model: LabModel

    var body: some View {
        let design: Design = model.design
        HStack(spacing: Panel.keySpacing) {
            ForEach(Instrument.Modifier.allCases, id: \.rawValue) { modifier in
                LampKey(title: modifier.rawValue.uppercased(),
                        detail: Instrument.detail(modifier, in: design),
                        isOn: Instrument.isOn(modifier, in: design)) {
                    model.edit(named: "Change " + modifier.rawValue.capitalized) { Instrument.toggle(modifier, in: &$0) }
                }
                .disabled(!Instrument.isAvailable(modifier, in: design))
            }
            LampKey(title: "OUTPUT", detail: Instrument.outputName(design), isOn: design.g.mode != 0, isStepped: true) {
                model.edit(named: "Change LED Output") { Instrument.stepOutput(in: &$0) }
            }
            // Levels of brightness in place of on and off. Only the lean firmware shows them.
            if model.firmware == .lean {
                LampKey(title: "SHADES", detail: design.wantsShades ? "16" : "OFF", isOn: design.wantsShades) {
                    model.setShades(!design.wantsShades)
                }
            }
        }
    }
}

/// A key with its name, a lamp above it and its state in words below, so that on and off never rest on colour alone.
struct LampKey: View {
    let title: String
    let detail: String
    let isOn: Bool
    /// A key that steps through several states says so to VoiceOver.
    var isStepped = false
    let action: () -> Void
    @Environment(\.ledTint) private var tint

    var body: some View {
        let hint: String = isStepped ? "Steps to the next setting" : ""
        Button(action: action) {
            VStack(spacing: 3) {
                PanelLamp(isOn: isOn)
                Text(title)
                    .font(Panel.text(9.5))
                    .foregroundStyle(Panel.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(detail)
                    .font(Panel.mono(8.5))
                    .foregroundStyle(isOn ? Panel.lit(tint) : Panel.dim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(.horizontal, 2)
        }
        .buttonStyle(PanelKeyStyle(isLit: isOn))
        .accessibilityLabel(Text(title.capitalized))
        .accessibilityValue(Text(detail.capitalized))
        .accessibilityHint(Text(hint))
        .accessibilityShowsLargeContentViewer {
            Text(title + " " + detail)
        }
    }
}
