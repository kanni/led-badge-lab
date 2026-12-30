import SwiftUI

/// The sizes and the movement of the layer drawer.
enum DrawerMetrics {
    static let rowHeight: CGFloat = 34
    static let rowSpacing: CGFloat = 3
    static let addKeysHeight: CGFloat = 48
    /// The space around the pile of rows.
    static let inset: CGFloat = 5
    static let tabHeight: CGFloat = 22
    /// How far the tray is set in from the sides of the badge.
    static let side: CGFloat = 8

    /// The height of the tray when every row shows.
    static func trayHeight(layers: Int, isAdding: Bool) -> CGFloat {
        let rows: CGFloat = CGFloat(max(layers, 1))
        let pile: CGFloat = rows * rowHeight + (rows - 1) * rowSpacing
        let adding: CGFloat = isAdding ? addKeysHeight + inset : 0
        return pile + adding + 2 * inset
    }

    /// Opening springs a little. Closing does not, because the tray can not go further than shut.
    static func slide(opens: Bool, reduceMotion: Bool) -> Animation? {
        if reduceMotion { return nil }
        return opens ? Animation.spring(response: 0.36, dampingFraction: 0.8) : Animation.smooth(duration: 0.26)
    }
}

/// The badge at the top of the Create panel with the layer drawer behind it.
struct BadgeWithDrawer: View {
    let model: LabModel
    /// The most height the open tray may take. Its rows scroll when they need more.
    let trayRoom: CGFloat
    /// False while the keyboard needs the room.
    let showsDrawer: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            BadgeHousing(model: model) {
                if showsDrawer { pull(opens: !model.isDrawerOpen) }
            }
            .zIndex(1)
            if showsDrawer {
                LayerDrawer(model: model, room: trayRoom, onPull: { opens in pull(opens: opens) })
            }
        }
    }

    private func pull(opens: Bool) {
        withAnimation(DrawerMetrics.slide(opens: opens, reduceMotion: reduceMotion)) {
            model.setDrawer(open: opens)
        }
    }
}

/// The drawer with the layers of the design. Closed, only its tab sticks out under the badge.
struct LayerDrawer: View {
    let model: LabModel
    let room: CGFloat
    let onPull: (Bool) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// With Reduce Motion the tray fades in where it is, in place of sliding.
    @State private var fade: Double = 0

    var body: some View {
        let isOpen: Bool = model.isDrawerOpen
        let whole: CGFloat = DrawerMetrics.trayHeight(layers: model.art.layers.count, isAdding: model.isAddingLayer)
        let height: CGFloat = min(whole, room)
        VStack(spacing: 0) {
            // The tray hangs from its lower end, so that it comes out from behind the badge as its room grows.
            LayerTray(model: model, scrolls: whole > height + 0.5)
                .frame(height: height)
                .padding(.horizontal, DrawerMetrics.side)
                .frame(height: isOpen ? height : 0, alignment: .bottom)
                .clipShape(DrawerSlot())
                .opacity(reduceMotion ? fade : 1)
                .allowsHitTesting(isOpen)
                .accessibilityHidden(!isOpen)
                .zIndex(1)
            DrawerTab(model: model, onPull: onPull)
        }
        .onAppear { fade = isOpen ? 1 : 0 }
        .onChange(of: isOpen) { _, opens in
            withAnimation(.easeInOut(duration: 0.25)) {
                fade = opens ? 1 : 0
            }
        }
    }
}

/// The part of the tray that can be seen: what has come out, and a little that lies behind the badge.
private struct DrawerSlot: Shape {
    static let behind: CGFloat = 14

    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX, y: rect.minY - DrawerSlot.behind,
                    width: rect.width, height: rect.height + DrawerSlot.behind))
    }
}

// MARK: The tab

/// The pull of the drawer. Closed it shows how many layers there are; open it closes the drawer and adds a layer.
/// A tap works it, and so does pulling it down or pushing it up.
struct DrawerTab: View {
    let model: LabModel
    let onPull: (Bool) -> Void
    @Environment(\.ledTint) private var tint
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let shape = UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 9,
                                                      bottomTrailingRadius: 9, topTrailingRadius: 0, style: .continuous)
    /// How far below its face the tab can be touched.
    private static let reach: CGFloat = 12

    var body: some View {
        let isOpen: Bool = model.isDrawerOpen
        HStack(spacing: 0) {
            pullPart(isOpen: isOpen)
            if isOpen {
                Rectangle()
                    .fill(Color.black.opacity(0.5))
                    .frame(width: 1, height: 12)
                    .accessibilityHidden(true)
                addPart
            }
        }
        .frame(height: DrawerMetrics.tabHeight)
        .background { face }
        .gesture(pulling)
    }

    /// The face goes on behind the badge or the tray, so that the tab hangs from it.
    private var face: some View {
        let fill = LinearGradient(colors: [Color(red: 0.135, green: 0.14, blue: 0.16), Color(red: 0.2, green: 0.208, blue: 0.235)],
                                  startPoint: .top, endPoint: .bottom)
        return Self.shape
            .fill(fill)
            .overlay { Self.shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 1) }
            .overlay(alignment: .top) {
                LinearGradient(colors: [Color.black.opacity(0.55), Color.clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 14)
            }
            .padding(.top, -8)
    }

    private var pulling: some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .onChanged { value in
                let way: CGFloat = value.translation.height
                if way > 12 && !model.isDrawerOpen {
                    onPull(true)
                } else if way < -12 && model.isDrawerOpen {
                    onPull(false)
                }
            }
    }

    private func pullPart(isOpen: Bool) -> some View {
        let count: Int = model.art.layers.count
        return HStack(spacing: 6) {
            if !isOpen {
                Image(systemName: "square.3.layers.3d")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Panel.label)
                Text("\(count)")
                    .font(Panel.mono(13))
                    .foregroundStyle(Panel.lit(tint))
            }
            Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                .font(.system(size: 9, weight: .heavy))
                .foregroundStyle(isOpen ? Panel.label : Panel.dim)
        }
        .frame(width: isOpen ? 46 : 92, height: DrawerMetrics.tabHeight)
        .modifier(TabTouch(reach: DrawerTab.reach) { onPull(!isOpen) })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Layers"))
        .accessibilityValue(Text("\(count), " + (isOpen ? "expanded" : "collapsed")))
        .accessibilityHint(Text(isOpen ? "Closes the layers" : "Opens the layers"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onPull(!isOpen) }
        .accessibilityShowsLargeContentViewer {
            Label("Layers", systemImage: "square.3.layers.3d")
        }
    }

    private var addPart: some View {
        let canAdd: Bool = model.canAddLayer
        let isAdding: Bool = model.isAddingLayer
        return Text("+ LAYER")
            .font(Panel.text(10))
            .foregroundStyle(isAdding ? Panel.lit(tint) : Panel.label)
            .lineLimit(1)
            .opacity(canAdd ? 1 : 0.38)
            .frame(width: 80, height: DrawerMetrics.tabHeight)
            .modifier(TabTouch(reach: DrawerTab.reach) { toggleAdding() })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Add Layer"))
            .accessibilityHint(Text(canAdd ? "Shows the kinds of layer" : DrawerTab.fullReason))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { toggleAdding() }
            .accessibilityShowsLargeContentViewer {
                Text("Add Layer")
            }
    }

    private static let fullReason = "A design holds up to \(Composition.maxLayers) layers."

    private func toggleAdding() {
        guard model.canAddLayer else {
            model.say(DrawerTab.fullReason, isRefusal: true)
            return
        }
        let shows: Bool = !model.isAddingLayer
        withAnimation(DrawerMetrics.slide(opens: shows, reduceMotion: reduceMotion)) {
            model.isAddingLayer = shows
        }
    }
}

/// Makes a part of the tab react to a tap on its face and a little below it.
private struct TabTouch: ViewModifier {
    let reach: CGFloat
    let action: () -> Void

    func body(content: Content) -> some View {
        content
            .padding(.bottom, reach)
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
            .padding(.bottom, -reach)
    }
}

// MARK: The tray

/// A row on its way to another place in the pile. Places count from the top.
private struct RowDrag: Equatable {
    let place: Int
    var offset: CGFloat = 0
    /// How many places down the row would land.
    var steps = 0
    /// The finger has left, and the row slides to where it lands.
    var isLanding = false
}

/// The pile of layers, the front one on top, and below it the keys that add one.
struct LayerTray: View {
    let model: LabModel
    /// True when there is less room than the rows need.
    let scrolls: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The layer whose keys show beside its row, by its place in the design.
    @State private var swiped: Int?
    @State private var drag: RowDrag?

    private static let pitch: CGFloat = DrawerMetrics.rowHeight + DrawerMetrics.rowSpacing
    private static let addKeysID = "add"

    private var quick: Animation? {
        reduceMotion ? nil : Animation.snappy(duration: 0.22)
    }

    var body: some View {
        let count: Int = model.art.layers.count
        ScrollViewReader { scroller in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    pile(count: count)
                    if model.isAddingLayer {
                        AddLayerKeys(model: model)
                            .frame(height: DrawerMetrics.addKeysHeight)
                            .padding(.top, DrawerMetrics.inset)
                            .id(LayerTray.addKeysID)
                            .transition(.opacity)
                    }
                }
                .padding(DrawerMetrics.inset)
            }
            .scrollDisabled(!scrolls || drag != nil)
            .onAppear {
                scroller.scrollTo(count - 1 - model.selectedLayer)
            }
            .onChange(of: model.selectedLayer) { _, selected in
                let place: Int = model.art.layers.count - 1 - selected
                withAnimation(quick) { scroller.scrollTo(place) }
            }
            .onChange(of: model.isAddingLayer) { _, shows in
                guard shows else { return }
                // The keys are there after this update.
                DispatchQueue.main.async {
                    withAnimation(quick) { scroller.scrollTo(LayerTray.addKeysID, anchor: .bottom) }
                }
            }
        }
        .background { face }
        .onChange(of: count) { _, _ in
            swiped = nil
            drag = nil
        }
        .onChange(of: model.isDrawerOpen) { _, _ in
            swiped = nil
        }
        .sensoryFeedback(.selection, trigger: drag?.steps ?? 0)
    }

    /// A recess that goes on behind the badge, with the badge's shadow on its upper end.
    private var face: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 10,
                                           bottomTrailingRadius: 10, topTrailingRadius: 0, style: .continuous)
        return shape
            .fill(Panel.well)
            .overlay { shape.strokeBorder(Color.white.opacity(0.12), lineWidth: 1) }
            .overlay(alignment: .top) {
                LinearGradient(colors: [Color.black.opacity(0.75), Color.clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 24)
            }
            .padding(.top, -DrawerSlot.behind)
    }

    // MARK: Rows

    private func pile(count: Int) -> some View {
        VStack(spacing: DrawerMetrics.rowSpacing) {
            ForEach(0..<count, id: \.self) { place in
                row(at: place, count: count)
            }
        }
    }

    private func row(at place: Int, count: Int) -> some View {
        // The front layer is the last of the design and the first of the pile.
        let index: Int = count - 1 - place
        let isLifted: Bool = drag?.place == place
        return LayerRow(model: model, index: index, isSwiped: swiped == index, isLifted: isLifted,
                        onSwipe: { shows in swipe(index, shows: shows) },
                        onGrip: { way in grip(place, way: way, count: count) },
                        onDrop: { drop() })
            .offset(x: 0, y: shift(of: place))
            .zIndex(isLifted ? 1 : 0)
    }

    private func swipe(_ index: Int, shows: Bool) {
        withAnimation(quick) {
            if shows {
                swiped = index
            } else if swiped == index {
                swiped = nil
            }
        }
    }

    /// The row under the finger follows it. The rows it passes make room for it.
    private func shift(of place: Int) -> CGFloat {
        guard let now = drag else { return 0 }
        if place == now.place { return now.offset }
        let target: Int = now.place + now.steps
        if place > now.place && place <= target { return -LayerTray.pitch }
        if place < now.place && place >= target { return LayerTray.pitch }
        return 0
    }

    private func grip(_ place: Int, way: CGFloat, count: Int) {
        var now: RowDrag = drag ?? RowDrag(place: place)
        guard count > 1, now.place == place, !now.isLanding else { return }
        let highest: CGFloat = -CGFloat(place) * LayerTray.pitch
        let lowest: CGFloat = CGFloat(count - 1 - place) * LayerTray.pitch
        now.offset = min(max(way, highest), lowest)
        let steps = Int((now.offset / LayerTray.pitch).rounded())
        if steps == now.steps {
            drag = now
        } else {
            now.steps = steps
            withAnimation(quick) { drag = now }
        }
        if swiped != nil { swipe(place, shows: false) }
    }

    /// The row slides to its new place first. Then the design changes, once for the whole drag, so that one Undo
    /// takes it back, and the shifted rows are where the changed design has them.
    private func drop() {
        guard var now = drag, !now.isLanding else { return }
        now.isLanding = true
        now.offset = CGFloat(now.steps) * LayerTray.pitch
        guard !reduceMotion else {
            land(now)
            return
        }
        withAnimation(quick) {
            drag = now
        } completion: {
            if drag == now { land(now) }
        }
    }

    private func land(_ now: RowDrag) {
        drag = nil
        guard now.steps != 0 else { return }
        let index: Int = model.art.layers.count - 1 - now.place
        model.moveLayer(index, by: -now.steps)
    }
}

/// The instruments to choose from for a new layer.
private struct AddLayerKeys: View {
    let model: LabModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: Panel.keySpacing) {
            ForEach(KindModules.all, id: \.kind) { module in
                kindKey(module)
            }
        }
    }

    private func kindKey(_ module: KindModule) -> some View {
        Button {
            withAnimation(DrawerMetrics.slide(opens: true, reduceMotion: reduceMotion)) {
                model.isAddingLayer = false
                model.addLayer(module.kind)
            }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: module.symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .frame(height: 18)
                Text(module.title)
                    .font(Panel.text(9.5))
                    .lineLimit(1)
            }
            .foregroundStyle(Panel.label)
        }
        .buttonStyle(PanelKeyStyle())
        .accessibilityLabel(Text("Add " + module.name))
        .accessibilityHint(Text(module.note))
        .accessibilityShowsLargeContentViewer {
            Label(module.name, systemImage: module.symbol)
        }
    }
}
