import SwiftUI

/// The layers of the design as a row of keys, back to front from left to right, and a key that adds one.
/// A tap chooses the layer the controls work on; a tap on the chosen one shows its options.
struct LayerStrip: View {
    let model: LabModel
    /// True where the strip has a row to itself: its keys share the whole width then.
    var fills = false

    var body: some View {
        let layers: [Design] = model.art.layers
        // Three or four keys have no room for a name beside the symbol.
        let isShort: Bool = layers.count > 2
        HStack(spacing: Panel.keySpacing) {
            ForEach(0..<layers.count, id: \.self) { index in
                layerKey(index, layer: layers[index], isShort: isShort)
            }
            if model.canAddLayer {
                addKey
            }
        }
    }

    private func layerKey(_ index: Int, layer: Design, isShort: Bool) -> some View {
        let module: KindModule = KindModules.module(for: layer.kind)
        let isSelected: Bool = index == model.selectedLayer
        let isHidden: Bool = layer.mix.hidden
        let title: String = isShort ? "\(index + 1)" : module.title
        let width: CGFloat = isShort ? 46 : 88
        return PanelActionKey(title: title, name: "Layer \(index + 1), " + module.name,
                              symbol: isHidden ? "eye.slash" : module.symbol, size: 9.5, isLit: isSelected,
                              hint: "Tap again for the layer’s options") {
            if isSelected {
                model.sheet = .layer
            } else {
                model.selectLayer(index)
            }
        }
        .opacity(isHidden ? 0.55 : 1)
        .frame(width: fills ? nil : width)
        .frame(maxWidth: fills ? CGFloat.infinity : nil)
        // The lit key is spoken as selected by itself.
        .accessibilityValue(Text(isHidden ? "hidden" : ""))
    }

    private var addKey: some View {
        PanelActionKey(title: "", name: "Add Layer", symbol: "plus", size: 11,
                       hint: "Puts a pattern, a 3D shape or a text in front of the layer being edited") {
            model.sheet = .addLayer
        }
        .frame(width: fills ? 56 : 40)
    }
}
