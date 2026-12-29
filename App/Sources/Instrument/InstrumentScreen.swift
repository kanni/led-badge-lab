import SwiftUI

extension PanelState {
    /// What the display shows large while a knob turns: its name and value.
    func readout(for model: LabModel) -> Readout? {
        guard let knob = shownKnob else { return nil }
        if model.isLive {
            guard LiveKnobs.knobs(for: model.live.source).contains(knob) else { return nil }
            let reading: KnobReading = LiveKnobs.reading(knob, live: model.live)
            return Readout(title: reading.title, value: reading.text)
        }
        guard PanelKnobs.knobs(for: model.design).contains(knob) else { return nil }
        let reading: KnobReading = PanelKnobs.reading(knob, model: model, state: self)
        return Readout(title: reading.title, value: reading.text)
    }
}

/// The sizes of the panel. They are fixed and do not follow the text size; a small phone gets the tighter set.
struct PanelMetrics {
    var spacing: CGFloat = Panel.spacing
    var knobSize: CGFloat = 60
    var waveHeight: CGFloat = 44
    var lampHeight: CGFloat = 50
    var presetHeight: CGFloat = 44
    var bottomHeight: CGFloat = 56
    var top: CGFloat = 6
    var bottom: CGFloat = 8

    static func fitting(height: CGFloat) -> PanelMetrics {
        var metrics = PanelMetrics()
        if height < 700 {
            metrics.spacing = 5
            metrics.knobSize = 52
            metrics.top = 2
            metrics.bottom = 4
        }
        return metrics
    }
}

extension PanelState {
    /// True while the keyboard is up for the text line. Then only the badge, the display and the key row stay,
    /// so that they fit above the keyboard.
    func typing(in model: LabModel) -> Bool {
        isTyping && model.design.isText && !model.isLive
    }
}

/// The main screen, as an instrument: the badge, the display, and the panel of controls.
/// The rows are the same for a pattern, a 3D shape and a text; what each row holds follows the kind.
struct InstrumentScreen: View {
    let model: LabModel
    @State private var state = PanelState()

    var body: some View {
        GeometryReader { proxy in
            column(PanelMetrics.fitting(height: proxy.size.height))
        }
        .instrumentPanel()
    }

    private func column(_ metrics: PanelMetrics) -> some View {
        let typing: Bool = state.typing(in: model)
        return VStack(spacing: metrics.spacing) {
            InstrumentBadge(model: model)
            InstrumentGlass(model: model, state: state)
            InstrumentControls(model: model, state: state, metrics: metrics)
            StatusLine(model: model)
            if !typing {
                BottomKeys(model: model)
                    .frame(height: metrics.bottomHeight)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, metrics.top)
        .padding(.bottom, metrics.bottom)
    }
}

/// The badge at the top of the panel, playing at the badge's own speed.
struct InstrumentBadge: View {
    let model: LabModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        // The badge keeps its own height for the width it gets; the display below takes what is left.
        badge
            .fixedSize(horizontal: false, vertical: true)
            .layoutPriority(2)
    }

    /// The design at the badge's own speed, or on the Live screen what goes to the badge right now.
    @ViewBuilder
    private var badge: some View {
        if model.isLive {
            LiveBadge(model: model)
        } else {
            LEDPreview(model: model, isActive: scenePhase == .active)
        }
    }
}

/// The display. It takes all the height that the fixed rows leave, up to `maxHeight`.
struct InstrumentGlass: View {
    let model: LabModel
    let state: PanelState
    /// On a wide screen the display stops growing here, so that the curve is not stretched tall.
    var maxHeight: CGFloat = .infinity

    var body: some View {
        // With the keyboard up the display may get low: the text line is what has to stay.
        let lowest: CGFloat = state.typing(in: model) ? 64 : 150
        let highest: CGFloat = max(maxHeight, lowest)
        display
            .frame(maxWidth: .infinity, minHeight: lowest, maxHeight: highest)
            .layoutPriority(1)
    }

    /// The curve for a pattern, the turning pad for a 3D shape, the text line and its tape for a text.
    @ViewBuilder
    private var display: some View {
        let readout: Readout? = state.readout(for: model)
        if model.isLive {
            LiveDisplay(model: model, readout: readout)
        } else {
            switch model.design.kind {
            case .pattern:
                InstrumentDisplay(model: model, readout: readout)
            case .solid:
                TurnDisplay(model: model, readout: readout)
            case .text:
                TextDisplay(model: model, readout: readout, state: state)
            }
        }
    }
}

/// The rows of controls between the display and the bottom keys.
struct InstrumentControls: View {
    let model: LabModel
    let state: PanelState
    let metrics: PanelMetrics

    var body: some View {
        if model.isLive {
            LiveControls(model: model, state: state, metrics: metrics)
        } else {
            designControls
        }
    }

    private var designControls: some View {
        let kind: DesignKind = model.design.kind
        return VStack(spacing: metrics.spacing) {
            keyRow(kind)
                .frame(height: metrics.waveHeight)
            if !state.typing(in: model) {
                KnobRow(model: model, state: state, knobSize: metrics.knobSize)
                lampRow(kind)
                    .frame(height: metrics.lampHeight)
                // Each kind has its own list, so the place in it is not carried over.
                PresetKeys(model: model)
                    .id(kind)
                    .frame(height: metrics.presetHeight)
            }
        }
    }

    /// Wave shapes for a pattern, motions for a 3D shape, movements for a text.
    @ViewBuilder
    private func keyRow(_ kind: DesignKind) -> some View {
        switch kind {
        case .pattern:
            WaveKeys(model: model)
        case .solid:
            MotionKeys(model: model, height: metrics.waveHeight)
        case .text:
            MoveKeys(model: model, state: state, height: metrics.waveHeight)
        }
    }

    @ViewBuilder
    private func lampRow(_ kind: DesignKind) -> some View {
        switch kind {
        case .pattern:
            LampKeys(model: model)
        case .solid:
            SolidLampKeys(model: model)
        case .text:
            TextLampKeys(model: model)
        }
    }
}

/// On a wide screen, the left side: badge, display, and the send key with its status line, from the top down.
struct InstrumentSidePane: View {
    let model: LabModel
    let state: PanelState

    /// The space around the column. `InstrumentControlsPane` starts at the same height.
    static let topPadding: CGFloat = 6
    static let sidePadding: CGFloat = 10

    var body: some View {
        GeometryReader { proxy in
            column(width: proxy.size.width)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .instrumentPanel()
    }

    private func column(width: CGFloat) -> some View {
        // The display has the field on top, about a quarter of its width high. The curve below it gets
        // no more height than it is wide, so the wave keeps its shape on a tall screen.
        let inner: CGFloat = max(width - 2 * InstrumentSidePane.sidePadding, 0)
        let highest: CGFloat = inner * 1.25
        return VStack(spacing: Panel.spacing) {
            InstrumentBadge(model: model)
            InstrumentGlass(model: model, state: state, maxHeight: highest)
            StatusLine(model: model)
            if !state.typing(in: model) {
                SendKey(model: model)
                    .frame(height: 50)
            }
        }
        .padding(.horizontal, InstrumentSidePane.sidePadding)
        .padding(.top, InstrumentSidePane.topPadding)
        .padding(.bottom, 8)
    }
}

/// On a wide screen, the right side: the controls, starting level with the badge. Where the screen is high,
/// the preset overview fills the rest below them; where it is low, the controls scroll if they have to.
struct InstrumentControlsPane: View {
    let model: LabModel
    let state: PanelState
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The widest the controls get. Wider keys and knobs would only drift apart.
    private static let maxWidth: CGFloat = 520
    /// From this height on there is room for bigger controls and for the overview below them.
    private static let roomyHeight: CGFloat = 700

    var body: some View {
        GeometryReader { proxy in
            content(size: proxy.size)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .instrumentPanel()
    }

    @ViewBuilder
    private func content(size: CGSize) -> some View {
        let typing: Bool = state.typing(in: model)
        if size.height >= InstrumentControlsPane.roomyHeight && !typing && !model.isLive {
            let tab: BrowserTab = BrowserTab(kind: model.design.kind)
            VStack(spacing: 0) {
                column(roomyMetrics(width: size.width), bottomHeight: 48)
                Rectangle()
                    .fill(Color.black.opacity(0.6))
                    .frame(height: 1)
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

    private func column(_ metrics: PanelMetrics, bottomHeight: CGFloat) -> some View {
        let typing: Bool = state.typing(in: model)
        return VStack(spacing: metrics.spacing) {
            InstrumentControls(model: model, state: state, metrics: metrics)
            if !typing {
                BottomKeys(model: model, showsSend: false)
                    .frame(height: bottomHeight)
            }
        }
        .frame(maxWidth: InstrumentControlsPane.maxWidth)
        .padding(.horizontal, InstrumentSidePane.sidePadding)
        .padding(.top, InstrumentSidePane.topPadding)
        .padding(.bottom, 8)
    }
}

/// The dark panel from edge to edge, whatever the appearance of the phone, with a light status bar and no title bar.
private struct InstrumentPanelLook: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Panel.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .environment(\.colorScheme, .dark)
            .preferredColorScheme(.dark)
    }
}

extension View {
    func instrumentPanel() -> some View {
        modifier(InstrumentPanelLook())
    }
}
