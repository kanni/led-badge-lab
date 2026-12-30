import SwiftUI

extension LiveSourceModule {
    /// What is said, as a line of text that follows the voice.
    static let subtitles = LiveSourceModule(
        source: .subtitles,
        mode: AppModes.subtitles,
        title: "SUBTITLES",
        name: "Subtitles",
        spoken: "What you say, as moving text",
        knobs: [.liveFont, .liveSpeed],
        display: { AnyView(SubtitleDisplay(model: $0, readout: $1)) },
        extraKeyCount: 1,
        extraKeys: { model in
            AnyView(PanelActionKey(title: "CLEAR", name: "Clear the Text", size: 10.5) {
                model.live.clearSubtitles()
            })
        },
        lowerRow: { AnyView(SubtitleLampKeys(model: $0)) },
        lowerRowExtra: { _ in 0 })
}

/// What was said last, in plain letters, with the language that is listened for.
struct SubtitleDisplay: View {
    let model: LabModel
    var readout: Readout?
    @Environment(\.ledTint) private var tint

    var body: some View {
        let live: LiveController = model.live
        let caption: String = live.caption
        ModeGlass {
            ZStack(alignment: .bottomLeading) {
                Color.clear
                if let problem = live.problem {
                    Text(problem)
                        .font(Panel.text(12, weight: .medium))
                        .foregroundStyle(Panel.label)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if caption.isEmpty {
                    Text("Say something.")
                        .font(Panel.text(12, weight: .medium))
                        .foregroundStyle(Panel.dim)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    // The newest words are at the bottom. Older ones leave at the top.
                    Text(caption)
                        .font(Panel.mono(15, weight: .medium))
                        .foregroundStyle(tint.color(white: 0.4))
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .padding(.horizontal, 12)
                        .padding(.top, 10)
                        .padding(.bottom, 24)
                        .clipped()
                }
            }
            .overlay(alignment: .topLeading) {
                ReadoutPlate(readout: readout)
            }
            .overlay(alignment: .bottomLeading) {
                GlassCaption(text: live.problem == nil ? "LISTENING" : "MICROPHONE")
                    .padding(.leading, 10)
                    .padding(.bottom, 6)
            }
            .overlay(alignment: .bottomTrailing) {
                GlassCaption(text: live.language.uppercased())
                    .padding(.trailing, 10)
                    .padding(.bottom, 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("What Was Said")
        .accessibilityValue(live.problem ?? (caption.isEmpty ? "Nothing yet" : caption))
    }
}

/// The lamp keys of the subtitles: how the words are lettered, and the language that is listened for.
struct SubtitleLampKeys: View {
    let model: LabModel

    var body: some View {
        let live: LiveController = model.live
        let look: SubtitleLook = live.subtitleLook
        HStack(spacing: Panel.keySpacing) {
            LampKey(title: "CAPITALS", detail: look.capitals ? "ON" : "OFF", isOn: look.capitals) {
                live.editSubtitles { $0.capitals.toggle() }
            }
            LampKey(title: "INVERT", detail: look.invert ? "ON" : "OFF", isOn: look.invert) {
                live.editSubtitles { $0.invert.toggle() }
            }
            LampKey(title: "LANGUAGE", detail: live.language.uppercased(), isOn: live.languages.count > 1, isStepped: true) {
                live.nextLanguage()
            }
            .disabled(live.languages.count < 2)
        }
    }
}
