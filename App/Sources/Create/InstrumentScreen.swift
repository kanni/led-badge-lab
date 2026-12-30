import SwiftUI

/// What the instrument works on: the layers of a design, or what the badge follows live.
enum InstrumentContent {
    case design
    case live
}

/// The sizes of the panel. They are fixed and do not follow the text size; a low screen gets the tighter sets.
struct PanelMetrics {
    var spacing: CGFloat = Panel.spacing
    var knobSize: CGFloat = 60
    var waveHeight: CGFloat = 44
    var lampHeight: CGFloat = 50
    var presetHeight: CGFloat = 44
    var bottomHeight: CGFloat = 56
    var top: CGFloat = 6
    var bottom: CGFloat = 8

    /// The height is what the title bar and the tab bar leave: about 550 points on the smallest phone,
    /// about 635 on a small one and 665 or more on the others.
    static func fitting(height: CGFloat) -> PanelMetrics {
        var metrics = PanelMetrics()
        if height < 660 {
            metrics.spacing = 5
            metrics.knobSize = 52
            metrics.top = 2
            metrics.bottom = 4
        }
        if height < 580 {
            metrics.spacing = 4
            metrics.knobSize = 48
            metrics.waveHeight = 40
            metrics.lampHeight = 46
            metrics.presetHeight = 40
            metrics.bottomHeight = 48
        }
        return metrics
    }

    /// The lowest the display gets in a column of this height, while nothing is typed.
    static func lowestDisplay(height: CGFloat) -> CGFloat {
        height < 660 ? 100 : 150
    }
}

/// Where the instrument is one column and where it is two panes side by side.
enum InstrumentLayout {
    /// Two panes on a tablet, and on a phone that lies on its side.
    static func isWide(_ size: CGSize, verticalSizeClass: UserInterfaceSizeClass?) -> Bool {
        size.width >= 700 || (verticalSizeClass == .compact && size.width > size.height)
    }

    /// The width of the left pane. Upright it takes half; lying down a little less,
    /// but enough that the controls beside it do not get wider than they can use (about 540 points).
    static func sideWidth(in size: CGSize) -> CGFloat {
        let share: CGFloat = size.height > size.width ? 0.5 : 0.44
        let wanted: CGFloat = max(size.width * share, 300, size.width - 541)
        return min(wanted, 640)
    }
}

/// The instrument: the badge, the display, and the panel of controls. One column on a phone,
/// two panes on a wide screen. It brings no title bar; the tab it is in does.
struct InstrumentScreen: View {
    let model: LabModel
    let content: InstrumentContent
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var state = PanelState()

    init(model: LabModel, content: InstrumentContent) {
        self.model = model
        self.content = content
    }

    var body: some View {
        GeometryReader { proxy in
            layout(size: proxy.size)
        }
        .background(Panel.background.ignoresSafeArea())
    }

    @ViewBuilder
    private func layout(size: CGSize) -> some View {
        if InstrumentLayout.isWide(size, verticalSizeClass: verticalSizeClass) {
            HStack(spacing: 0) {
                InstrumentSidePane(model: model, state: state, content: content)
                    .frame(width: InstrumentLayout.sideWidth(in: size))
                Divider()
                InstrumentControlsPane(model: model, state: state, content: content)
            }
        } else {
            InstrumentColumn(model: model, state: state, content: content)
        }
    }
}

/// The instrument on a phone, from the top down: badge, display, controls, status line and bottom row.
/// The rows are the same for every kind of layer; what each row holds follows the kind.
struct InstrumentColumn: View {
    let model: LabModel
    let state: PanelState
    let content: InstrumentContent

    var body: some View {
        GeometryReader { proxy in
            column(height: proxy.size.height)
        }
        .background(Panel.background.ignoresSafeArea())
    }

    private func column(height: CGFloat) -> some View {
        let metrics: PanelMetrics = PanelMetrics.fitting(height: height)
        let typing: Bool = content == .design && state.typing(in: model)
        return VStack(spacing: metrics.spacing) {
            InstrumentBadge(model: model, content: content)
            InstrumentGlass(model: model, state: state, content: content,
                            minHeight: PanelMetrics.lowestDisplay(height: height))
            InstrumentControls(model: model, state: state, metrics: metrics, content: content)
            StatusLine(model: model)
            if !typing {
                InstrumentBottomRow(model: model, content: content)
                    .frame(height: metrics.bottomHeight)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, metrics.top)
        .padding(.bottom, metrics.bottom)
    }
}

/// The bottom row of the column: the layers of the design and the one key that sends. Live has the send key alone.
struct InstrumentBottomRow: View {
    let model: LabModel
    let content: InstrumentContent

    var body: some View {
        switch content {
        case .design:
            HStack(spacing: Panel.keySpacing) {
                LayerStrip(model: model)
                SendKey(model: model)
                    .frame(minWidth: 110)
            }
        case .live:
            SendKey(model: model)
        }
    }
}

/// The badge at the top of the panel, playing at the badge's own speed.
struct InstrumentBadge: View {
    let model: LabModel
    let content: InstrumentContent
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        // The badge keeps its own height for the width it gets; the display below takes what is left.
        badge
            .fixedSize(horizontal: false, vertical: true)
            .layoutPriority(2)
    }

    /// The design at the badge's own speed, or what goes to the badge right now.
    @ViewBuilder
    private var badge: some View {
        switch content {
        case .design:
            LEDPreview(model: model, isActive: scenePhase == .active)
        case .live:
            LiveBadge(model: model)
        }
    }
}

/// The display. It takes all the height that the fixed rows leave, between `minHeight` and `maxHeight`.
struct InstrumentGlass: View {
    let model: LabModel
    let state: PanelState
    let content: InstrumentContent
    var minHeight: CGFloat = 150
    /// On a wide screen the display stops growing here, so that the curve is not stretched tall.
    var maxHeight: CGFloat = .infinity

    var body: some View {
        // With the keyboard up the display may get low: the text line is what has to stay.
        let typing: Bool = content == .design && state.typing(in: model)
        let lowest: CGFloat = typing ? 64 : minHeight
        let highest: CGFloat = max(maxHeight, lowest)
        display
            .frame(maxWidth: .infinity, minHeight: lowest, maxHeight: highest)
            .layoutPriority(1)
    }

    /// The display of the layer's kind: the curve for a pattern, the turning pad for a 3D shape,
    /// the text line and its tape for a text.
    @ViewBuilder
    private var display: some View {
        let readout: Readout? = state.readout(for: model)
        switch content {
        case .design:
            // What a finger has begun on the display belongs to one layer.
            KindModules.module(for: model.design.kind).display(model, state, readout)
                .id(model.selectedLayer)
        case .live:
            LiveDisplay(model: model, readout: readout)
        }
    }
}

/// The rows of controls between the display and the bottom row.
struct InstrumentControls: View {
    let model: LabModel
    let state: PanelState
    let metrics: PanelMetrics
    let content: InstrumentContent

    var body: some View {
        switch content {
        case .design:
            designControls
        case .live:
            LiveControls(model: model, state: state, metrics: metrics)
        }
    }

    /// The key row, the knobs, the lamp keys and the presets of the layer being edited.
    private var designControls: some View {
        let kind: DesignKind = model.design.kind
        let module: KindModule = KindModules.module(for: kind)
        // Each layer and each kind has its own list of presets, so the place in it is not carried over.
        let place: String = "\(model.selectedLayer) " + kind.rawValue
        return VStack(spacing: metrics.spacing) {
            module.keyRow(model, state, metrics.waveHeight)
                .frame(height: metrics.waveHeight)
            if !state.typing(in: model) {
                KnobRow(model: model, state: state, knobSize: metrics.knobSize)
                module.lampRow(model)
                    .frame(height: metrics.lampHeight)
                PresetKeys(model: model)
                    .id(place)
                    .frame(height: metrics.presetHeight)
            }
        }
    }
}

/// On a wide screen, the left side: badge, display, and the send key with its status line, from the top down.
struct InstrumentSidePane: View {
    let model: LabModel
    let state: PanelState
    let content: InstrumentContent

    /// The space around the column. `InstrumentControlsPane` starts at the same height.
    static let topPadding: CGFloat = 6
    static let sidePadding: CGFloat = 10

    var body: some View {
        GeometryReader { proxy in
            column(width: proxy.size.width)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background(Panel.background.ignoresSafeArea())
    }

    private func column(width: CGFloat) -> some View {
        // The display has the field on top, about a quarter of its width high. The curve below it gets
        // no more height than it is wide, so the wave keeps its shape on a tall screen.
        let inner: CGFloat = max(width - 2 * InstrumentSidePane.sidePadding, 0)
        let highest: CGFloat = inner * 1.25
        let typing: Bool = content == .design && state.typing(in: model)
        return VStack(spacing: Panel.spacing) {
            InstrumentBadge(model: model, content: content)
            InstrumentGlass(model: model, state: state, content: content, minHeight: 100, maxHeight: highest)
            StatusLine(model: model)
            if !typing {
                SendKey(model: model)
                    .frame(height: 50)
            }
        }
        .padding(.horizontal, InstrumentSidePane.sidePadding)
        .padding(.top, InstrumentSidePane.topPadding)
        .padding(.bottom, 8)
    }
}

/// On a wide screen, the right side: the controls. Where the screen is high, the presets of the layer's kind
/// fill the rest below them; where it is low, the controls scroll if they have to.
struct InstrumentControlsPane: View {
    let model: LabModel
    let state: PanelState
    let content: InstrumentContent
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The widest the controls get. Wider keys and knobs would only drift apart.
    private static let maxWidth: CGFloat = 520
    /// From this height on there is room for bigger controls and for the presets below them.
    private static let roomyHeight: CGFloat = 620

    var body: some View {
        GeometryReader { proxy in
            pane(size: proxy.size)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background(Panel.background.ignoresSafeArea())
    }

    @ViewBuilder
    private func pane(size: CGSize) -> some View {
        let typing: Bool = content == .design && state.typing(in: model)
        if size.height >= InstrumentControlsPane.roomyHeight && !typing && content == .design {
            let tab: BrowserTab = BrowserTab(kind: model.design.kind)
            VStack(spacing: 0) {
                column(roomyMetrics(width: size.width), bottomHeight: 48)
                PanelLine()
                BrowserList(model: model, tab: tab, isActive: scenePhase == .active, moves: !reduceMotion)
                    .id(tab)
            }
            .frame(maxWidth: InstrumentControlsPane.maxWidth + 2 * InstrumentSidePane.sidePadding)
        } else {
            ViewThatFits(in: .vertical) {
                column(lowMetrics, bottomHeight: 44)
                ScrollView(.vertical) {
                    column(lowMetrics, bottomHeight: 44)
                }
            }
        }
    }

    private var lowMetrics: PanelMetrics {
        var metrics = PanelMetrics()
        metrics.knobSize = 56
        return metrics
    }

    /// Bigger knobs and keys where the pane is high. The knobs follow the width: five of them share a row.
    private func roomyMetrics(width: CGFloat) -> PanelMetrics {
        var metrics = PanelMetrics()
        let inner: CGFloat = min(width - 2 * InstrumentSidePane.sidePadding, InstrumentControlsPane.maxWidth)
        let slot: CGFloat = (inner - 8) / 5
        metrics.knobSize = min(max(slot - 16, 56), 76)
        metrics.waveHeight = 50
        metrics.lampHeight = 54
        metrics.presetHeight = 50
        return metrics
    }

    /// The controls, and below them the layers. The send key is in the other pane.
    private func column(_ metrics: PanelMetrics, bottomHeight: CGFloat) -> some View {
        let showsLayers: Bool = content == .design && !state.typing(in: model)
        return VStack(spacing: metrics.spacing) {
            InstrumentControls(model: model, state: state, metrics: metrics, content: content)
            if showsLayers {
                LayerStrip(model: model, fills: true)
                    .frame(height: bottomHeight)
            }
        }
        .frame(maxWidth: InstrumentControlsPane.maxWidth)
        .padding(.horizontal, InstrumentSidePane.sidePadding)
        .padding(.top, InstrumentSidePane.topPadding)
        .padding(.bottom, 8)
    }
}
