import SwiftUI

/// One key of a strip.
struct StripKey: Identifiable {
    let id: String
    /// As the key letters it.
    let title: String
    /// As VoiceOver says it.
    let name: String
}

/// A row of keys that scrolls sideways, of which one at most is lit. Each key is as wide as its name needs.
struct KeyStrip: View {
    let keys: [StripKey]
    /// The id of the lit key. Empty if the design matches none.
    let current: String
    let height: CGFloat
    let action: (String) -> Void
    @Environment(\.ledTint) private var tint

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Panel.keySpacing) {
                    ForEach(keys) { key in
                        keyView(key)
                            .id(key.id)
                    }
                }
            }
            .onChange(of: current) { _, id in
                guard !id.isEmpty else { return }
                withAnimation {
                    scroller.scrollTo(id, anchor: .center)
                }
            }
            .onAppear {
                if !current.isEmpty { scroller.scrollTo(current, anchor: .center) }
            }
        }
    }

    private func keyView(_ key: StripKey) -> some View {
        let isCurrent: Bool = key.id == current
        return Button {
            action(key.id)
        } label: {
            Text(key.title)
                .font(Panel.text(10.5))
                .foregroundStyle(isCurrent ? Panel.lit(tint) : Panel.label)
                .lineLimit(1)
                .padding(.horizontal, 12)
        }
        .buttonStyle(PanelKeyStyle(isLit: isCurrent))
        .frame(minWidth: 64)
        .fixedSize(horizontal: true, vertical: false)
        .frame(height: height)
        .accessibilityLabel(Text(key.name))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Text(key.name)
        }
    }
}

// MARK: 3D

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

/// The lamp keys for a 3D shape: the five switches, the output, and the pattern behind the shape.
struct SolidLampKeys: View {
    let model: LabModel
    /// The backdrop that was on last, to come back to.
    @State private var lastBackdrop = "mine"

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
            backdropKey(design.o.bg)
        }
    }

    /// On puts the user's own pattern behind the shape, or the backdrop that was there before.
    /// Which pattern, and how much of it, is chosen under MORE, Adjust and Edit in Detail.
    private func backdropKey(_ backdrop: String) -> some View {
        let isOn: Bool = !backdrop.isEmpty
        // With the lean firmware the key has a third state: the pattern in dim shades, behind a bright shape.
        let hasShades: Bool = model.firmware == .lean
        let isSoft: Bool = isOn && hasShades && model.design.wantsShades
        var detail = "OFF"
        if isSoft {
            detail = "SHADES"
        } else if backdrop == "mine" {
            detail = "MINE"
        } else if isOn {
            detail = backdrop.uppercased()
        }
        return LampKey(title: "BACKDROP", detail: detail, isOn: isOn, isStepped: hasShades) {
            if isOn && hasShades && !isSoft {
                model.setShades(true)
                return
            }
            let next: String = isOn ? "" : lastBackdrop
            if isOn { lastBackdrop = backdrop }
            model.edit(named: "Change Background") {
                $0.o.bg = next
                $0.o.soft = nil
            }
        }
    }
}

// MARK: Text

/// The key row for a text: the seven movements, and DONE while the keyboard is up.
struct MoveKeys: View {
    let model: LabModel
    let state: PanelState
    var height: CGFloat = 44

    private static let titles: [String: String] = [
        "still": "STILL", "scroll": "SCROLL", "words": "WORDS", "roll": "ROLL UP",
        "type": "TYPE", "wave": "WAVE", "blink": "BLINK"
    ]

    private static let keys: [StripKey] = {
        var list: [StripKey] = []
        for move in TextMove.allCases {
            let title: String = MoveKeys.titles[move.rawValue] ?? move.name.uppercased()
            list.append(StripKey(id: move.rawValue, title: title, name: move.name))
        }
        return list
    }()

    var body: some View {
        let current: String = model.design.x.move.rawValue
        HStack(spacing: Panel.keySpacing) {
            KeyStrip(keys: MoveKeys.keys, current: current, height: height) { key in
                choose(key)
            }
            if state.typing(in: model) {
                doneKey
            }
        }
    }

    private func choose(_ key: String) {
        guard let move = TextMove(rawValue: key) else { return }
        model.edit(named: "Change Movement") { Editing.setMove(&$0.x, move) }
    }

    /// Sends the keyboard away; the rows it made room for come back.
    private var doneKey: some View {
        Button {
            state.isTyping = false
        } label: {
            Text("DONE")
                .font(Panel.text(11, weight: .heavy))
                .foregroundStyle(Panel.sendText)
                .lineLimit(1)
        }
        .buttonStyle(PanelKeyStyle(isLight: true))
        .frame(width: 68)
        .accessibilityLabel(Text("Done Typing"))
        .accessibilityShowsLargeContentViewer {
            Text("Done")
        }
    }
}

/// The lamp keys for a text. Only swapping light and dark applies to a text, so the row holds that
/// and the way to all fonts, shown with the user's own text.
struct TextLampKeys: View {
    let model: LabModel
    @Environment(\.ledTint) private var tint

    var body: some View {
        let design: Design = model.design
        HStack(spacing: Panel.keySpacing) {
            LampKey(title: "INVERT", detail: Instrument.detail(.invert, in: design),
                    isOn: Instrument.isOn(.invert, in: design)) {
                model.edit(named: "Swap Light and Dark") { Instrument.toggle(.invert, in: &$0) }
            }
            fontsKey(design.x.pixelFont.name)
        }
    }

    private func fontsKey(_ fontName: String) -> some View {
        Button {
            model.sheet = .fonts
        } label: {
            VStack(spacing: 3) {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Panel.dim)
                    .frame(height: 5)
                    .accessibilityHidden(true)
                Text("ALL FONTS")
                    .font(Panel.text(9.5))
                    .foregroundStyle(Panel.label)
                    .lineLimit(1)
                Text(fontName.uppercased())
                    .font(Panel.mono(8.5))
                    .foregroundStyle(Panel.lit(tint))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(.horizontal, 2)
        }
        .buttonStyle(PanelKeyStyle())
        .accessibilityLabel(Text("All Fonts"))
        .accessibilityValue(Text(fontName))
        .accessibilityHint(Text("Shows every font with your text"))
        .accessibilityShowsLargeContentViewer {
            Text("All Fonts")
        }
    }
}
