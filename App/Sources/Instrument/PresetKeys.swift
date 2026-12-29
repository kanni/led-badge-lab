import SwiftUI

/// The preset strip: step through the presets of the current kind, see the name, and the keys for a random design, Undo and More.
struct PresetKeys: View {
    let model: LabModel
    /// The place in the list that was chosen last, to step on from after the design has been changed.
    @State private var lastIndex: Int? = nil
    @Environment(\.ledTint) private var tint

    /// The presets made for the instrument, then the patterns the app always had.
    static let all: [Preset] = {
        var list: [Preset] = []
        for item in Instrument.presets {
            list.append(Preset(name: item.name, design: item.design))
        }
        list.append(contentsOf: Presets.patterns)
        return list
    }()

    /// The list the arrows step through: the patterns, the 3D presets or the text styles.
    static func list(for kind: DesignKind) -> [Preset] {
        switch kind {
        case .pattern: return all
        case .solid: return Presets.solids
        case .text: return Presets.texts
        }
    }

    private var presets: [Preset] {
        Self.list(for: model.design.kind)
    }

    private func currentIndex(in list: [Preset]) -> Int? {
        let design: Design = model.design
        guard design.isText else {
            return list.firstIndex { $0.design.sameLook(as: design) }
        }
        // A text preset is a style, whatever the text says.
        let text: String = design.x.text
        return list.firstIndex { preset in
            var styled: Design = preset.design
            styled.x.text = text
            return styled.sameLook(as: design)
        }
    }

    var body: some View {
        let list: [Preset] = presets
        let index: Int? = currentIndex(in: list)
        HStack(spacing: Panel.keySpacing) {
            arrowKey("arrowtriangle.left.fill", name: "Previous Preset") { step(-1, from: index) }
            nameDisplay(index, in: list)
            arrowKey("arrowtriangle.right.fill", name: "Next Preset") { step(1, from: index) }
            textKey("RANDOM", name: "Random Design", width: 50) { model.surprise() }
                .disabled(model.isThinking)
            textKey("UNDO", name: "Undo", width: 42) { model.undo() }
                .disabled(!model.canUndo)
            MoreKey(model: model)
                .frame(width: 42)
        }
        .onChange(of: index) { _, found in
            if let found = found { lastIndex = found }
        }
    }

    private func step(_ by: Int, from index: Int?) {
        let all: [Preset] = presets
        guard !all.isEmpty else { return }
        let base: Int = index ?? lastIndex ?? (by > 0 ? -1 : 0)
        let next: Int = ((base + by) % all.count + all.count) % all.count
        lastIndex = next
        model.choose(all[next])
    }

    private func arrowKey(_ symbol: String, name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Panel.label)
        }
        .buttonStyle(PanelKeyStyle())
        .frame(width: 36)
        .accessibilityLabel(Text(name))
        .accessibilityShowsLargeContentViewer {
            Label(name, systemImage: symbol)
        }
    }

    private func textKey(_ title: String, name: String, width: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Panel.text(8.5))
                .foregroundStyle(Panel.label)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 2)
        }
        .buttonStyle(PanelKeyStyle())
        .frame(width: width)
        .accessibilityLabel(Text(name))
        .accessibilityShowsLargeContentViewer {
            Text(name)
        }
    }

    private func shownName(_ index: Int?, in list: [Preset]) -> String {
        if let index = index, index < list.count { return list[index].name }
        let design: Design = model.design
        switch design.kind {
        case .pattern:
            return design.name.isEmpty ? "My pattern" : design.name + " *"
        case .solid:
            let name: String = design.o.n.isEmpty ? design.o.solid.name : design.o.n
            return name + " *"
        case .text:
            // The name of a text is the text itself, which the display shows already.
            return design.x.pixelFont.name + " *"
        }
    }

    private func shownPlace(_ index: Int?, in list: [Preset]) -> String {
        if model.isThinking { return "LOOKING" }
        guard let index = index else { return "CHANGED" }
        return String(format: "%02d/%02d", index + 1, list.count)
    }

    /// The small display with the name. A tap opens all presets.
    private func nameDisplay(_ index: Int?, in list: [Preset]) -> some View {
        let name: String = shownName(index, in: list)
        let place: String = shownPlace(index, in: list)
        let shape = RoundedRectangle(cornerRadius: Panel.corner, style: .continuous)
        return Button {
            model.sheet = .presets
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
        .accessibilityHint(Text("Shows all presets"))
        .accessibilityShowsLargeContentViewer {
            Text(name)
        }
    }
}

/// The MORE key: the menu the first screen always had, and the ways into the detailed screens.
struct MoreKey: View {
    let model: LabModel

    var body: some View {
        let kind: DesignKind = model.design.kind
        Menu {
            Section {
                Button {
                    model.sheet = .designs
                } label: {
                    Label("My Designs…", systemImage: "square.stack")
                }
                Button {
                    model.path.append(Route.adjust)
                } label: {
                    Label("Adjust…", systemImage: "slider.horizontal.3")
                }
                // A text has no further screen: its Adjust screen holds all there is.
                if kind != .text {
                    Button {
                        model.path.append(Route.advanced)
                    } label: {
                        Label("Edit in Detail…", systemImage: "square.3.layers.3d")
                    }
                }
                if kind == .solid {
                    Button {
                        model.sheet = .shapes
                    } label: {
                        Label("All Shapes…", systemImage: "cube")
                    }
                }
                if kind == .text {
                    Button {
                        model.sheet = .fonts
                    } label: {
                        Label("All Fonts…", systemImage: "textformat")
                    }
                }
            }
            MoreMenuItems(model: model)
        } label: {
            Text("MORE")
                .font(Panel.text(8.5))
                .foregroundStyle(Panel.label)
                .lineLimit(1)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(PanelKeyFace())
                .contentShape(Rectangle())
        }
        .menuOrder(.fixed)
        .accessibilityLabel(Text("More"))
        .accessibilityShowsLargeContentViewer {
            Text("More")
        }
    }
}
