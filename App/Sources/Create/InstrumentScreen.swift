import SwiftUI

/// What the instrument works on: the layers of a design, or what the badge follows live.
enum InstrumentContent {
    case design
    case live
}

/// The sizes of the panel. They are fixed and do not follow the text size; a low screen gets the tighter sets.
/// The display takes the height that the rows leave.
struct PanelMetrics {
    var spacing: CGFloat = Panel.spacing
    var knobSize: CGFloat = 60
    var waveHeight: CGFloat = 44
    var lampHeight: CGFloat = 50
    var presetHeight: CGFloat = 44
    var top: CGFloat = 6
    var bottom: CGFloat = 6

    /// Two lines of the status line.
    static let statusHeight: CGFloat = 26
    /// The lowest the display gets to make room for the open layer drawer.
    static let lowestDisplay: CGFloat = 62

    /// The height is what lies between the status bar of the phone and the raised key of the tab bar:
    /// about 570 points on the smallest phone, 650 on a small one, 690 on the usual ones and 765 on a large one.
    static func fitting(height: CGFloat) -> PanelMetrics {
        var metrics = PanelMetrics()
        if height < 730 {
            metrics.spacing = 5
            metrics.waveHeight = 42
            metrics.lampHeight = 48
            metrics.presetHeight = 42
            metrics.top = 4
            metrics.bottom = 4
        }
        if height < 665 {
            metrics.knobSize = 54
            metrics.waveHeight = 40
            metrics.lampHeight = 46
            metrics.presetHeight = 40
        }
        if height < 600 {
            metrics.spacing = 4
            metrics.knobSize = 48
            metrics.top = 2
        }
        return metrics
    }

    /// The knobs with their names and values, in their box.
    var knobRowHeight: CGFloat { knobSize + 42 }

    /// The badge in its housing and the tab of the drawer, for the width they get.
    static func badgeHeight(width: CGFloat) -> CGFloat {
        let frame: CGFloat = 20
        let leds: CGFloat = max(width - frame, 0) * CGFloat(Badge.height) / CGFloat(Badge.width)
        return leds + frame + BadgeHousing.lowerEdge + DrawerMetrics.tabHeight
    }

    /// The most height the open layer drawer may take in a column of this size, so that all other rows stay.
    func trayRoom(height: CGFloat, width: CGFloat) -> CGFloat {
        let rows: CGFloat = waveHeight + knobRowHeight + lampHeight + presetHeight + PanelMetrics.statusHeight
        let taken: CGFloat = PanelMetrics.badgeHeight(width: width) + rows + 6 * spacing + top + bottom
        return PanelMetrics.trayRoom(left: height - taken)
    }

    /// The same where only the display shares the height that is left. There is always room for one row.
    static func trayRoom(left: CGFloat) -> CGFloat {
        max(left - lowestDisplay, DrawerMetrics.trayHeight(layers: 1, isAdding: false))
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

/// The instrument on a phone, from the top down: badge, display, controls and status line.
/// What each row holds follows the kind of layer.
struct InstrumentColumn: View {
    let model: LabModel
    let state: PanelState
    let content: InstrumentContent

    private static let side: CGFloat = 10

    var body: some View {
        GeometryReader { proxy in
            column(size: proxy.size)
        }
        .background(Panel.background.ignoresSafeArea())
    }

    private func column(size: CGSize) -> some View {
        let metrics: PanelMetrics = PanelMetrics.fitting(height: size.height)
        let trayRoom: CGFloat = metrics.trayRoom(height: size.height, width: size.width - 2 * InstrumentColumn.side)
        return VStack(spacing: metrics.spacing) {
            InstrumentBadge(model: model, state: state, content: content, trayRoom: trayRoom)
                .zIndex(1)
            InstrumentGlass(model: model, state: state, content: content)
            InstrumentControls(model: model, state: state, metrics: metrics, content: content)
            StatusLine(model: model)
        }
        .padding(.horizontal, InstrumentColumn.side)
        .padding(.top, metrics.top)
        .padding(.bottom, metrics.bottom)
    }
}

/// The badge at the top of the panel, playing at the badge's own speed. For a design it carries the layer drawer.
struct InstrumentBadge: View {
    let model: LabModel
    let state: PanelState
    let content: InstrumentContent
    /// The most height the open drawer may take.
    let trayRoom: CGFloat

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
            BadgeWithDrawer(model: model, trayRoom: trayRoom, showsDrawer: !state.typing(in: model))
        case .live:
            LiveBadge(model: model)
        }
    }
}

/// The display. It takes all the height that the fixed rows leave, up to `maxHeight`.
struct InstrumentGlass: View {
    let model: LabModel
    let state: PanelState
    let content: InstrumentContent
    /// On a wide screen the display stops growing here, so that the curve is not stretched tall.
    var maxHeight: CGFloat = .infinity

    var body: some View {
        // Low enough that a long message in the status line fits as well while the drawer is open.
        let lowest: CGFloat = 40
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

/// The rows of controls below the display.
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

/// On a wide screen, the left side: badge, display and status line, from the top down.
struct InstrumentSidePane: View {
    let model: LabModel
    let state: PanelState
    let content: InstrumentContent

    /// The space around the column. `InstrumentControlsPane` starts at the same height.
    static let topPadding: CGFloat = 6
    static let bottomPadding: CGFloat = 8
    static let sidePadding: CGFloat = 10

    var body: some View {
        GeometryReader { proxy in
            column(size: proxy.size)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background(Panel.background.ignoresSafeArea())
    }

    private func column(size: CGSize) -> some View {
        // The display has the field on top, about a quarter of its width high. The curve below it gets
        // no more height than it is wide, so the wave keeps its shape on a tall screen.
        let inner: CGFloat = max(size.width - 2 * InstrumentSidePane.sidePadding, 0)
        let highest: CGFloat = inner * 1.25
        let fixed: CGFloat = PanelMetrics.badgeHeight(width: inner) + PanelMetrics.statusHeight + 2 * Panel.spacing
        let padding: CGFloat = InstrumentSidePane.topPadding + InstrumentSidePane.bottomPadding
        let trayRoom: CGFloat = PanelMetrics.trayRoom(left: size.height - fixed - padding)
        return VStack(spacing: Panel.spacing) {
            InstrumentBadge(model: model, state: state, content: content, trayRoom: trayRoom)
                .zIndex(1)
            InstrumentGlass(model: model, state: state, content: content, maxHeight: highest)
            StatusLine(model: model)
        }
        .padding(.horizontal, InstrumentSidePane.sidePadding)
        .padding(.top, InstrumentSidePane.topPadding)
        .padding(.bottom, InstrumentSidePane.bottomPadding)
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
                column(roomyMetrics(width: size.width))
                PanelLine()
                BrowserList(model: model, tab: tab, isActive: scenePhase == .active, moves: !reduceMotion)
                    .id(tab)
            }
            .frame(maxWidth: InstrumentControlsPane.maxWidth + 2 * InstrumentSidePane.sidePadding)
        } else {
            ViewThatFits(in: .vertical) {
                column(lowMetrics)
                ScrollView(.vertical) {
                    column(lowMetrics)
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

    private func column(_ metrics: PanelMetrics) -> some View {
        InstrumentControls(model: model, state: state, metrics: metrics, content: content)
            .frame(maxWidth: InstrumentControlsPane.maxWidth)
            .padding(.horizontal, InstrumentSidePane.sidePadding)
            .padding(.top, InstrumentSidePane.topPadding)
            .padding(.bottom, 8)
    }
}
