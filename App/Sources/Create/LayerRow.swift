import SwiftUI

/// One layer in the drawer: whether it shows, its picture, its name, how it meets what lies behind it, and a grip.
/// A tap chooses it. A swipe to the left, or holding it, brings out the keys to dim, copy and delete it.
struct LayerRow: View {
    let model: LabModel
    /// The place of the layer in the design, from the back.
    let index: Int
    let isSwiped: Bool
    /// True while the row is dragged to another place.
    let isLifted: Bool
    let onSwipe: (Bool) -> Void
    /// How far the finger on the grip has moved down, in points.
    let onGrip: (CGFloat) -> Void
    let onDrop: () -> Void

    @Environment(\.ledTint) private var tint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState(resetTransaction: Transaction(animation: .snappy(duration: 0.22))) private var pull: CGFloat = 0
    @GestureState private var isGripped = false

    private static let shape = RoundedRectangle(cornerRadius: Panel.corner, style: .continuous)
    private static let sideKey: CGFloat = 46
    private static let deleteKey: CGFloat = 60

    private var layer: Design { model.art[index] }
    private var module: KindModule { KindModules.module(for: layer.kind) }
    private var name: String { module.layerName(layer) }
    private var isSelected: Bool { model.selectedLayer == index }
    private var isOnly: Bool { model.art.isSingle }
    /// Only the lean firmware shows levels of brightness.
    private var canDim: Bool { model.firmware == .lean }
    /// With nothing drawn behind the layer there is nothing to blend with.
    private var hasBlend: Bool {
        model.art.visibleIndices.contains { $0 < index }
    }

    var body: some View {
        let offset: CGFloat = min(max((isSwiped ? -keysWidth : 0) + pull, -keysWidth), 0)
        ZStack(alignment: .trailing) {
            if offset < 0 {
                keys
            }
            front
                .offset(x: offset, y: 0)
        }
        .frame(height: DrawerMetrics.rowHeight)
        .clipShape(Self.shape)
        .onChange(of: isGripped) { _, gripped in
            // Also reached when the system takes the touch away, which does not end the drag in the usual way.
            if !gripped { onDrop() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(module.name + " layer, " + name))
        .accessibilityValue(Text(spoken))
        .accessibilityHint(Text(isSelected ? "" : "Shows its controls"))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { model.selectLayer(index) }
        .accessibilityActions { actions }
        .accessibilityShowsLargeContentViewer {
            Label(name, systemImage: module.symbol)
        }
    }

    // MARK: The row

    private var front: some View {
        HStack(spacing: 6) {
            eye
            LayerPicture(layer: layer)
                .equatable()
                .opacity(layer.mix.hidden ? 0.35 : 1)
            Image(systemName: module.symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(ink)
                .frame(width: 16)
            Text(name)
                .font(Panel.text(11.5, weight: .semibold))
                .foregroundStyle(ink)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            if hasBlend {
                blendWord
            }
            if !isOnly {
                grip
            }
        }
        .padding(.leading, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { face }
        .contentShape(Rectangle())
        .onTapGesture { tap() }
        .onLongPressGesture(minimumDuration: 0.4) { onSwipe(true) }
        .simultaneousGesture(swiping)
    }

    private var ink: Color {
        if layer.mix.hidden { return Panel.dim }
        return isSelected ? Panel.lit(tint) : Panel.label
    }

    private var face: some View {
        PanelKeyFace(isPressed: !isSelected && !isLifted)
            .overlay {
                Self.shape.strokeBorder(isSelected ? tint.on : Color.white.opacity(isLifted ? 0.35 : 0), lineWidth: 1.2)
            }
    }

    /// The first tap puts the keys away when they are out.
    private func tap() {
        if isSwiped {
            onSwipe(false)
        } else {
            model.selectLayer(index)
        }
    }

    private var eye: some View {
        let shows: Bool = !layer.mix.hidden
        return Image(systemName: shows ? "eye.fill" : "eye.slash.fill")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(shows ? Panel.lit(tint) : Panel.dim)
            .shadow(color: shows ? tint.on.opacity(0.7) : Color.clear, radius: 3)
            .frame(width: 30, height: 26)
            .background { PanelKeyFace() }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { toggleHidden() }
    }

    private var blendWord: some View {
        Text(layer.mix.blend.title)
            .font(Panel.mono(9))
            .foregroundStyle(Panel.lit(tint))
            .lineLimit(1)
            .frame(minWidth: 44, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { stepBlend() }
    }

    private var grip: some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(isLifted ? Panel.lit(tint) : Panel.dim)
            .frame(width: 36)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(gripping)
    }

    // MARK: Gestures

    // Both measure in the coordinates of the screen, because the row itself moves with the finger.

    private var gripping: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($isGripped) { _, gripped, _ in
                gripped = true
            }
            .onChanged { value in
                onGrip(value.translation.height)
            }
            .onEnded { _ in
                onDrop()
            }
    }

    private var swiping: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .updating($pull) { value, pull, _ in
                guard !isLifted, pull != 0 || LayerRow.isSideways(value.translation) else { return }
                pull = value.translation.width
            }
            .onEnded { value in
                guard !isLifted, LayerRow.isSideways(value.translation) else { return }
                let rest: CGFloat = (isSwiped ? -keysWidth : 0) + value.translation.width
                onSwipe(rest < -keysWidth / 2)
            }
    }

    private static func isSideways(_ way: CGSize) -> Bool {
        abs(way.width) > abs(way.height) * 1.5
    }

    // MARK: The keys beside the row

    private var keysWidth: CGFloat {
        var width: CGFloat = LayerRow.sideKey + 4
        if canDim { width += LayerRow.sideKey + 4 }
        if !isOnly { width += LayerRow.deleteKey + 4 }
        return width
    }

    private var keys: some View {
        HStack(spacing: 4) {
            if canDim {
                dimKey
                    .frame(width: LayerRow.sideKey)
            }
            PanelActionKey(title: "COPY", name: "Duplicate Layer", size: 9) {
                duplicate()
            }
            .frame(width: LayerRow.sideKey)
            .disabled(!model.canAddLayer)
            if !isOnly {
                removeKey
                    .frame(width: LayerRow.deleteKey)
            }
        }
    }

    private var dimKey: some View {
        let isDim: Bool = layer.mix.dim
        return Button {
            model.setDim(!isDim, ofLayer: index)
        } label: {
            VStack(spacing: 4) {
                PanelLamp(isOn: isDim)
                Text("DIM")
                    .font(Panel.text(9))
                    .foregroundStyle(isDim ? Panel.lit(tint) : Panel.label)
            }
        }
        .buttonStyle(PanelKeyStyle())
    }

    /// The only lamp of the panel that is red in every colour of the LEDs.
    private var removeKey: some View {
        let red = Color(red: 1, green: 0.23, blue: 0.19)
        return Button {
            remove()
        } label: {
            VStack(spacing: 4) {
                Capsule()
                    .fill(red)
                    .shadow(color: red.opacity(0.9), radius: 4)
                    .frame(width: 18, height: 5)
                Text("DELETE")
                    .font(Panel.text(9))
                    .foregroundStyle(Panel.label)
            }
        }
        .buttonStyle(PanelKeyStyle())
    }

    // MARK: What it does

    private func toggleHidden() {
        model.setLayerHidden(index, !layer.mix.hidden)
    }

    private func stepBlend() {
        let all: [LayerBlend] = LayerBlend.allCases
        let place: Int = all.firstIndex(of: layer.mix.blend) ?? 0
        model.setBlend(all[(place + 1) % all.count], ofLayer: index)
    }

    private func duplicate() {
        withAnimation(DrawerMetrics.slide(opens: true, reduceMotion: reduceMotion)) {
            model.duplicateLayer(index)
        }
    }

    private func remove() {
        withAnimation(DrawerMetrics.slide(opens: false, reduceMotion: reduceMotion)) {
            model.removeLayer(index)
        }
    }

    // MARK: VoiceOver

    private var spoken: String {
        var parts: [String] = []
        if layer.mix.hidden { parts.append("hidden") }
        if hasBlend { parts.append(layer.mix.blend.name) }
        if canDim && layer.mix.dim { parts.append("dim") }
        return parts.joined(separator: ", ")
    }

    @ViewBuilder
    private var actions: some View {
        Button(layer.mix.hidden ? "Show" : "Hide") { toggleHidden() }
        if hasBlend {
            Button("Change Blend") { stepBlend() }
        }
        if canDim {
            Button(layer.mix.dim ? "Full Brightness" : "Dim") { model.setDim(!layer.mix.dim, ofLayer: index) }
        }
        if index < model.art.layers.count - 1 {
            Button("Move Up") { model.moveLayer(index, by: 1) }
        }
        if index > 0 {
            Button("Move Down") { model.moveLayer(index, by: -1) }
        }
        if model.canAddLayer {
            Button("Duplicate") { duplicate() }
        }
        if !isOnly {
            Button("Delete") { remove() }
        }
    }
}

/// A small still picture of one layer on its own. It is drawn again only when the layer changes.
private struct LayerPicture: View, Equatable {
    let layer: Design

    var body: some View {
        LEDThumbnail(frame: Thumbnails.picture(of: layer))
            .frame(width: 84)
            .fixedSize(horizontal: false, vertical: true)
            // The thumbnail has more black above and below than a row has room for.
            .frame(height: 24)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}
