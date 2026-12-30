import SwiftUI

/// The sheet of the "+" key: what kind of layer to add.
struct AddLayerSheet: View {
    let model: LabModel

    init(model: LabModel) {
        self.model = model
    }

    var body: some View {
        PanelSheet(title: "ADD LAYER", name: "Add Layer", detents: [.height(260)]) {
            VStack(spacing: 10) {
                HStack(spacing: Panel.keySpacing) {
                    ForEach(KindModules.all, id: \.kind) { module in
                        kindKey(module)
                    }
                }
                .frame(height: 112)
                Text("The new layer goes in front of the one being edited. A design holds up to \(Composition.maxLayers) layers.")
                    .font(Panel.text(11, weight: .regular))
                    .foregroundStyle(Panel.dim)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 10)
            .padding(.top, 12)
        }
    }

    private func kindKey(_ module: KindModule) -> some View {
        Button {
            model.addLayer(module.kind)
            model.sheet = nil
        } label: {
            VStack(spacing: 6) {
                Image(systemName: module.symbol)
                    .font(.system(size: 24, weight: .semibold))
                    .frame(height: 30)
                    .accessibilityHidden(true)
                Text(module.title)
                    .font(Panel.text(13))
                    .lineLimit(1)
                Text(module.note)
                    .font(Panel.text(10, weight: .regular))
                    .foregroundStyle(Panel.dim)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(Panel.label)
            .padding(.horizontal, 6)
        }
        .buttonStyle(PanelKeyStyle())
        .accessibilityLabel(Text(module.name))
        .accessibilityHint(Text(module.note))
        .accessibilityShowsLargeContentViewer {
            Label(module.name, systemImage: module.symbol)
        }
    }
}

/// The options of the layer being edited: its kind, how it meets the layers behind it, and its place in the stack.
struct LayerSheet: View {
    let model: LabModel

    init(model: LabModel) {
        self.model = model
    }

    var body: some View {
        let number: Int = model.selectedLayer + 1
        PanelSheet(title: "LAYER \(number)", name: "Layer \(number)", detents: [.medium, .large]) {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 18) {
                    kindGroup
                    blendGroup
                    if model.firmware == .lean {
                        brightnessGroup
                    }
                    orderGroup
                    layerGroup
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 14)
            }
        }
    }

    // MARK: Kind

    private var kindGroup: some View {
        var options: [ChoiceOption<DesignKind>] = []
        for module in KindModules.all {
            options.append(ChoiceOption(value: module.kind, title: module.title, name: module.name, symbol: module.symbol))
        }
        return SettingsGroup(title: "KIND", name: "Kind",
                             note: Text("Each kind keeps its own settings, so changing back brings them back.")) {
            ChoiceKeys(options: options, selected: model.design.kind) { kind in
                model.setKind(kind)
            }
            .frame(height: 44)
        }
    }

    // MARK: Blend

    /// True when no layer that is drawn lies behind this one: then there is nothing to blend with.
    private var isBackmost: Bool {
        let index: Int = model.selectedLayer
        return !model.art.visibleIndices.contains { $0 < index }
    }

    private static func note(for blend: LayerBlend) -> String {
        switch blend {
        case .over:
            return "On top: the layer covers what is behind it, and a 3D shape or a text keeps a dark edge around itself."
        case .add:
            return "Add: the lights of this layer and of the layers behind it add up."
        case .cut:
            return "Cut out: where this layer is lit, the layers behind it go dark."
        case .invert:
            return "Invert: where this layer is lit, light and dark behind it swap."
        }
    }

    private var blendGroup: some View {
        let blend: LayerBlend = model.design.mix.blend
        let isBack: Bool = isBackmost
        var options: [ChoiceOption<LayerBlend>] = []
        for item in LayerBlend.allCases {
            options.append(ChoiceOption(value: item, title: item.title, name: item.name))
        }
        let note: String = isBack ? "This layer is at the back. It has nothing behind it to blend with."
            : LayerSheet.note(for: blend)
        return SettingsGroup(title: "BLEND", name: "Blend", note: Text(note)) {
            ChoiceKeys(options: options, selected: isBack ? nil : blend) { item in
                model.setBlend(item)
            }
            .frame(height: 44)
            .disabled(isBack)
        }
    }

    // MARK: Brightness

    private var brightnessGroup: some View {
        let options: [ChoiceOption<Bool>] = [
            ChoiceOption(value: false, title: "FULL", name: "Full Brightness"),
            ChoiceOption(value: true, title: "DIM", name: "Dim")
        ]
        return SettingsGroup(title: "BRIGHTNESS", name: "Brightness",
                             note: Text("Dim shows the layer half as bright, so that the other layers stand out.")) {
            ChoiceKeys(options: options, selected: model.design.mix.dim, showsLamp: true) { dim in
                model.setDim(dim)
            }
            .frame(height: 44)
        }
    }

    // MARK: Order

    private var orderGroup: some View {
        let index: Int = model.selectedLayer
        let count: Int = model.art.layers.count
        let note: String = count == 1 ? "This is the only layer."
            : "Layer \(index + 1) of \(count). The keys at the bottom of the panel show the layers from the back, on the left, to the front."
        return SettingsGroup(title: "ORDER", name: "Order", note: Text(note)) {
            HStack(spacing: Panel.keySpacing) {
                PanelActionKey(title: "◂ TO BACK", name: "Move Towards the Back") {
                    model.moveLayer(index, by: -1)
                }
                .disabled(index <= 0)
                PanelActionKey(title: "TO FRONT ▸", name: "Move Towards the Front") {
                    model.moveLayer(index, by: 1)
                }
                .disabled(index >= count - 1)
            }
            .frame(height: 44)
        }
    }

    // MARK: Show, duplicate, delete

    private var layerGroup: some View {
        let index: Int = model.selectedLayer
        let isHidden: Bool = model.design.mix.hidden
        let isOnly: Bool = model.art.layers.count == 1
        let isFull: Bool = !model.canAddLayer
        var note: String = "A hidden layer stays in the design, but it is not drawn and not sent."
        if isFull { note += " A design holds up to \(Composition.maxLayers) layers." }
        return SettingsGroup(title: "THIS LAYER", name: "This Layer", note: Text(note)) {
            HStack(spacing: Panel.keySpacing) {
                PanelActionKey(title: isHidden ? "SHOW" : "HIDE", name: isHidden ? "Show Layer" : "Hide Layer",
                               symbol: isHidden ? "eye" : "eye.slash") {
                    model.setLayerHidden(index, !isHidden)
                }
                PanelActionKey(title: "DUPLICATE", name: "Duplicate Layer") {
                    model.duplicateLayer(index)
                }
                .disabled(isFull)
                PanelActionKey(title: "DELETE", name: "Delete Layer", symbol: "trash") {
                    model.removeLayer(index)
                    model.sheet = nil
                }
                .disabled(isOnly)
            }
            .frame(height: 44)
        }
    }
}
