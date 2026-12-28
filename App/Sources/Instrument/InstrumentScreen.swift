import SwiftUI

extension PanelState {
    /// What the display shows large while a knob turns: its name and value.
    func readout(for model: LabModel) -> Readout? {
        guard let knob = shownKnob, PanelKnobs.knobs(for: model.design).contains(knob) else { return nil }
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
        isTyping && model.design.isText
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
        LEDPreview(model: model, isActive: scenePhase == .active)
            .fixedSize(horizontal: false, vertical: true)
            .layoutPriority(2)
    }
}

/// The display. It takes all the height that the fixed rows leave.
struct InstrumentGlass: View {
    let model: LabModel
    let state: PanelState

    var body: some View {
        // With the keyboard up the display may get low: the text line is what has to stay.
        let lowest: CGFloat = state.typing(in: model) ? 64 : 150
        display
            .frame(maxWidth: .infinity, minHeight: lowest, maxHeight: .infinity)
            .layoutPriority(1)
    }

    /// The curve for a pattern, the turning pad for a 3D shape, the text line and its tape for a text.
    @ViewBuilder
    private var display: some View {
        let readout: Readout? = state.readout(for: model)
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

/// The rows of controls between the display and the bottom keys.
struct InstrumentControls: View {
    let model: LabModel
    let state: PanelState
    let metrics: PanelMetrics

    var body: some View {
        let kind: DesignKind = model.design.kind
        VStack(spacing: metrics.spacing) {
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

/// On a wide screen, the left side: badge, display, and the send key with its status line.
struct InstrumentSidePane: View {
    let model: LabModel
    let state: PanelState

    var body: some View {
        VStack(spacing: Panel.spacing) {
            InstrumentBadge(model: model)
            InstrumentGlass(model: model, state: state)
            StatusLine(model: model)
            if !state.typing(in: model) {
                SendKey(model: model)
                    .frame(height: 50)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 6)
        .padding(.bottom, 8)
        .instrumentPanel()
    }
}

/// On a wide screen, the right side: the controls, in a column that scrolls only if the screen is too low for it.
struct InstrumentControlsPane: View {
    let model: LabModel
    let state: PanelState

    var body: some View {
        ViewThatFits(in: .vertical) {
            column
            ScrollView(.vertical) {
                column
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .instrumentPanel()
    }

    private var column: some View {
        var metrics = PanelMetrics()
        metrics.knobSize = 56
        let typing: Bool = state.typing(in: model)
        return VStack(spacing: metrics.spacing) {
            InstrumentControls(model: model, state: state, metrics: metrics)
            if !typing {
                BottomKeys(model: model, showsSend: false)
                    .frame(height: 44)
            }
        }
        .frame(maxWidth: 520)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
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
