import SwiftUI

/// The details of a pattern: its chain of functions, how their result becomes LEDs, and how it moves.
struct PatternDetailsScreen: View {
    let model: LabModel

    var body: some View {
        let d = model.design
        PanelScroll {
            FunctionChain(model: model)
            PanelBoard {
                BoardLink(title: "LED Output", detail: Editing.outputSummary(d.g), symbol: "circle.grid.3x3.fill", route: .output)
                BoardLink(title: "Signal Scope", detail: "Row \(d.g.row)", symbol: "waveform.path.ecg", route: .scope)
                BoardLink(title: "Space", detail: Editing.spaceSummary(d.g), symbol: "move.3d", route: .space)
                BoardLink(title: "Time", detail: Editing.timeSummary(d), symbol: "timer", route: .time)
            }
            MakeKeys(model: model)
        }
        .panelScreen("Details")
        .editorChrome(model)
    }
}

/// How the signal becomes LEDs: four keys that show the pattern each way, and the knobs that way has.
struct OutputScreen: View {
    let model: LabModel

    var body: some View {
        let g = model.design.g
        PanelScroll {
            PanelGroup("Light an LED When") {
                VStack(spacing: Panel.keySpacing) {
                    modeKeys(0..<2)
                    modeKeys(2..<4)
                }
            }
            PanelGroup {
                PatternKnobs(model: model, controls: PatternSettings.output.filter { control in
                    (control.key != "w" || g.usesBandWidth) && (control.key != "k" || g.mode == 2)
                }, size: 72)
            }
        }
        .panelScreen("LED Output")
        .editorChrome(model)
    }

    private func modeKeys(_ range: Range<Int>) -> some View {
        HStack(spacing: Panel.keySpacing) {
            ForEach(Array(range), id: \.self) { mode in
                modeKey(mode)
            }
        }
    }

    private func modeKey(_ mode: Int) -> some View {
        let titles: [String] = ["ABOVE LEVEL", "OUTLINE", "BANDS", "DITHERED"]
        var shown: Design = model.design
        shown.g.mode = mode
        return PictureKey(title: titles[mode], name: PatternSettings.modes[mode],
                          frame: Thumbnails.picture(of: shown), isLit: model.design.g.mode == mode) {
            model.edit(named: "Change LED Output") { $0.g.mode = mode }
        }
    }
}

/// Where the pattern sits on the badge, and how large and how far turned it is.
struct SpaceScreen: View {
    let model: LabModel

    var body: some View {
        let g = model.design.g
        let isCentred: Bool = g.px == 0 && g.py == 0
        PanelScroll {
            PanelGroup {
                PatternKnobs(model: model, controls: Array(PatternSettings.space[0..<3]), size: 84)
                    .padding(.vertical, 6)
            }
            PanelGroup("Position") {
                PositionPad(x: g.px, y: g.py,
                            reachX: PatternSettings.space[3].high, reachY: PatternSettings.space[4].high,
                            step: PatternSettings.space[3].step,
                            onEditing: { active in model.gesture("g.position", active: active) },
                            onChange: { x, y in move("g.position", x, y) })
            } accessory: {
                PanelActionKey(title: "CENTER", name: "Move to the Center", size: 10) {
                    move(nil, 0, 0)
                }
                .frame(width: 72, height: 34)
                .disabled(isCentred)
            }
        }
        .panelScreen("Space")
        .editorChrome(model)
    }

    private func move(_ key: String?, _ x: Double, _ y: Double) {
        model.edit(key, named: "Change Position") { d in
            d.g.px = x
            d.g.py = y
        }
    }
}

/// Frames, badge speed and repeats, or the moment of a still image. For patterns and 3D.
struct TimeScreen: View {
    let model: LabModel
    @Environment(\.ledTint) private var tint

    var body: some View {
        let d = model.design
        PanelScroll {
            if d.isStill {
                PanelGroup("Still Image") {
                    PanelFader(model, PatternSettings.moment, id: "t.at", value: d.moment,
                               text: ValueText.plain(d.moment)) { $0.moment = $1 }
                }
            } else {
                loopGlass(d)
                length(d)
                if !d.isSolid {
                    direction(d.g)
                }
            }
        }
        .panelScreen("Time")
        .editorChrome(model)
    }

    /// How long one loop takes, large on the glass.
    private func loopGlass(_ d: Design) -> some View {
        ModeGlass {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(d.loopText)
                    .font(Panel.mono(38))
                    .foregroundStyle(Panel.lit(tint))
                Text("SECONDS A LOOP")
                    .font(Panel.mono(10))
                    .foregroundStyle(tint.color(0.75, white: 0.2))
                Spacer(minLength: 0)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(height: 76)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("One loop takes \(d.loopText) seconds on the badge"))
    }

    private func length(_ d: Design) -> some View {
        // How many frames fit follows from the badge: 40 with the original firmware, far more with the lean one,
        // and a third of that when every LED has its own level of brightness.
        let isLean: Bool = model.firmware == .lean
        let limit: Int = isLean ? LeanBadge.maxFrames(shaded: d.isShaded) : Badge.maxFrames
        let frames = Control(key: "N", name: "Frames", low: 4, high: Double(limit), step: 1, start: 40)
        let shades: String = d.isShaded ? " with shades" : ""
        let note: String = isLean
            ? "Your badge takes up to \(limit) frames\(shades). More frames make the loop slower and smoother." : ""
        return PanelGroup(note: note) {
            VStack(spacing: 14) {
                PanelFader(model, frames, id: "t.N", value: Double(d.frameCount), text: "\(d.frameCount)") { $0.frameCount = Int($1) }
                HStack(alignment: .top, spacing: 0) {
                    DesignKnob(model: model, control: PatternSettings.badgeSpeed, id: "t.speed", title: "SPEED",
                               value: Double(d.speed), text: "\(d.speed)",
                               spoken: "\(d.speed) of 8, \(d.loopText) seconds per loop", size: 84) { $0.speed = Int($1) }
                    if !d.isSolid {
                        DesignKnob(model: model, control: PatternSettings.repeats, id: "g.mv", title: "REPEATS",
                                   value: Double(d.g.mv), text: "\(d.g.mv)", size: 84) { $0.g.mv = Int($1) }
                    }
                }
            }
        }
    }

    private static let directions: [ChoiceOption<Int>] = [
        ChoiceOption(value: -1, title: "BACKWARD", name: "Backward", symbol: "backward.fill"),
        ChoiceOption(value: 1, title: "FORWARD", name: "Forward", symbol: "play.fill"),
        ChoiceOption(value: 2, title: "DOUBLE", name: "Double", symbol: "forward.fill")
    ]

    /// The common numbers of repeats by name. None is lit for the others.
    private func direction(_ g: PatternSettings) -> some View {
        PanelGroup("Movement") {
            ChoiceKeys(options: TimeScreen.directions, selected: g.mv, size: 10) { value in
                model.edit(named: "Change Movement") { $0.g.mv = value }
            }
            .frame(height: 46)
        }
    }
}

/// What can be written in a formula.
struct ReferenceScreen: View {
    @Environment(\.ledTint) private var tint

    private let variables: [(String, String)] = [
        ("x, y", "Position from the center: x from -21.5 to 21.5, y from -5 to 5"),
        ("u, v", "The same, scaled to -1 to 1"),
        ("r, th", "Distance and angle from the center"),
        ("t", "Time, 0 to 1 over the loop. Use tau*t with whole multiples for a clean loop"),
        ("a b c d", "The four faders of the function"),
        ("pi, tau", "3.14159 and 6.28318")
    ]

    private let special: [(String, String)] = [
        ("noise(x, y, z, p)", "Repeats every p steps of z"),
        ("cells(x, y, t)", "Distance to the nearest drifting point"),
        ("rnd(x, y, z)", "A fixed random number for each whole position"),
        ("wav(p)", "The wave drawn on the main screen. It repeats every 1 of p and swings between -1 and 1")
    ]

    var body: some View {
        PanelScroll {
            PanelNote(text: "Write any expression. Values above the level light an LED, and most functions swing between -1 and 1.")
            PanelGroup("Variables") {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(variables, id: \.0) { item in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            code(item.0)
                                .frame(width: 70, alignment: .leading)
                            explanation(item.1)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            PanelGroup("Operators") {
                code("+ - * / % ^\n< > <= >= == !=\n&& || ! ?:")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            PanelGroup("Functions") {
                VStack(alignment: .leading, spacing: 12) {
                    code(FormulaFunctions.names.joined(separator: "  "))
                    ForEach(special, id: \.0) { item in
                        VStack(alignment: .leading, spacing: 3) {
                            code(item.0)
                            explanation(item.1)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .panelScreen("Formula Reference")
        .textSelection(.enabled)
    }

    private func code(_ text: String) -> some View {
        Text(text)
            .font(Panel.mono(13))
            .foregroundStyle(Panel.lit(tint))
            .lineSpacing(5)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func explanation(_ text: String) -> some View {
        Text(text)
            .font(Panel.text(12, weight: .regular))
            .foregroundStyle(Panel.label)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
