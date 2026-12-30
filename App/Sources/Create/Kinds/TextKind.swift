import SwiftUI

/// The text: a line to type in, and the tape that shows how it moves over the badge.
enum TextKind {
    static let module = KindModule(
        kind: .text,
        title: "TEXT",
        name: "Text",
        symbol: "textformat",
        note: "Words that scroll or stand still",
        presets: Presets.texts,
        // Still text has no speed, so the knob goes.
        knobs: { design in
            let still: [KnobID] = [.font, .layout, .spacing]
            return design.isStill ? still : still + [.speed]
        },
        // The name of a text is the text itself, which the display shows already.
        ownName: { design in
            design.x.pixelFont.name + " *"
        },
        layerName: { design in
            let text: String = design.x.title
            return text.isEmpty ? "No text yet" : text
        },
        display: { model, state, readout in
            AnyView(TextDisplay(model: model, readout: readout, state: state))
        },
        keyRow: { model, state, height in
            AnyView(MoveKeys(model: model, state: state, height: height))
        },
        lampRow: { model in
            AnyView(TextLampKeys(model: model))
        })
}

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
        PanelActionKey(title: "DONE", name: "Done Typing", isLight: true) {
            state.isTyping = false
        }
        .frame(width: 68)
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
