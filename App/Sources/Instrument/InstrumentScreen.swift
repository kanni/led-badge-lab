import SwiftUI

extension PanelState {
    /// What the display shows large while a knob turns: its name and value.
    func readout(for model: LabModel) -> Readout? {
        guard let knob = shownKnob else { return nil }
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

/// The main screen for a pattern, as an instrument: the badge, the display with the curve, and the panel of controls.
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
        VStack(spacing: metrics.spacing) {
            InstrumentBadge(model: model)
            InstrumentGlass(model: model, state: state)
            InstrumentControls(model: model, state: state, metrics: metrics)
            StatusLine(model: model)
            BottomKeys(model: model)
                .frame(height: metrics.bottomHeight)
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
        InstrumentDisplay(model: model, readout: state.readout(for: model))
            .frame(maxWidth: .infinity, minHeight: 150, maxHeight: .infinity)
            .layoutPriority(1)
    }
}

/// The rows of controls between the display and the bottom keys.
struct InstrumentControls: View {
    let model: LabModel
    let state: PanelState
    let metrics: PanelMetrics

    var body: some View {
        VStack(spacing: metrics.spacing) {
            WaveKeys(model: model)
                .frame(height: metrics.waveHeight)
            KnobRow(model: model, state: state, knobSize: metrics.knobSize)
            LampKeys(model: model)
                .frame(height: metrics.lampHeight)
            PresetKeys(model: model)
                .frame(height: metrics.presetHeight)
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
            SendKey(model: model)
                .frame(height: 50)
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
        return VStack(spacing: metrics.spacing) {
            InstrumentControls(model: model, state: state, metrics: metrics)
            BottomKeys(model: model, showsSend: false)
                .frame(height: 44)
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
