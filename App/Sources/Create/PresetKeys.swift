import SwiftUI

/// The preset strip of the layer being edited: step through the presets of its kind, see the name,
/// and the keys for a random design and for the screens with every setting.
struct PresetKeys: View {
    let model: LabModel
    /// The place in the list that was chosen last, to step on from after the design has been changed.
    @State private var lastIndex: Int? = nil
    @Environment(\.ledTint) private var tint

    private var module: KindModule {
        KindModules.module(for: model.design.kind)
    }

    private func currentIndex(in list: [Preset]) -> Int? {
        let design: Design = model.design
        return list.firstIndex { $0.matches(design) }
    }

    var body: some View {
        let list: [Preset] = module.presets
        let index: Int? = currentIndex(in: list)
        HStack(spacing: Panel.keySpacing) {
            PanelActionKey(title: "", name: "Previous Preset", symbol: "arrowtriangle.left.fill") {
                step(-1, from: index)
            }
            .frame(width: 36)
            nameDisplay(index, in: list)
            PanelActionKey(title: "", name: "Next Preset", symbol: "arrowtriangle.right.fill") {
                step(1, from: index)
            }
            .frame(width: 36)
            PanelActionKey(title: "RANDOM", name: "Random Design", size: 8.5) {
                model.surprise()
            }
            .frame(width: 54)
            .disabled(model.isThinking)
            PanelActionKey(title: "EDIT", name: "Edit in Detail", size: 8.5, hint: "Shows every setting of this layer") {
                model.path.append(Route.adjust)
            }
            .frame(width: 46)
        }
        .onChange(of: index) { _, found in
            if let found = found { lastIndex = found }
        }
        .sensoryFeedback(.selection, trigger: lastIndex)
    }

    private func step(_ by: Int, from index: Int?) {
        let all: [Preset] = module.presets
        guard !all.isEmpty else { return }
        let base: Int = index ?? lastIndex ?? (by > 0 ? -1 : 0)
        let next: Int = ((base + by) % all.count + all.count) % all.count
        lastIndex = next
        model.choose(all[next])
    }

    private func shownName(_ index: Int?, in list: [Preset]) -> String {
        if let index = index, index < list.count { return list[index].name }
        return module.ownName(model.design)
    }

    private func shownPlace(_ index: Int?, in list: [Preset]) -> String {
        if model.isThinking { return "LOOKING" }
        guard let index = index else { return "CHANGED" }
        return String(format: "%02d/%02d", index + 1, list.count)
    }

    /// The small display with the name. A tap shows all presets of the kind, in the library.
    private func nameDisplay(_ index: Int?, in list: [Preset]) -> some View {
        let name: String = shownName(index, in: list)
        let place: String = shownPlace(index, in: list)
        let shape = RoundedRectangle(cornerRadius: Panel.corner, style: .continuous)
        return Button {
            model.showLibrary()
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(Panel.mono(13))
                    .foregroundStyle(Panel.lit(tint))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(place)
                    .font(Panel.mono(8, weight: .medium))
                    .foregroundStyle(tint.color(0.6, white: 0.2))
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(Panel.glass, in: shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Preset"))
        .accessibilityValue(Text(name))
        .accessibilityHint(Text("Shows the library"))
        .accessibilityShowsLargeContentViewer {
            Text(name)
        }
    }
}
