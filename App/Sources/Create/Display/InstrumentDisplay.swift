import SwiftUI

/// What a control is being set to, shown large on the display while it is turned.
struct Readout: Equatable {
    var title: String
    var value: String
}

/// The glass: the field on top (the same columns as the badge above it), below it the curve with the level line.
/// A finger on the curve shapes it; the tag in the gutter at the right edge moves the level.
/// Custom, because no system control shows or edits a wave.
struct InstrumentDisplay: View {
    let model: LabModel
    var readout: Readout?

    @Environment(\.scenePhase) private var scenePhase
    @State private var touch = DisplayTouch()
    @State private var levelActive = false
    /// True while a finger is down. Falls back by itself when the system takes the touch away.
    @GestureState private var isPressed = false

    private static let glass = RoundedRectangle(cornerRadius: 14, style: .continuous)

    init(model: LabModel, readout: Readout?) {
        self.model = model
        self.readout = readout
    }

    var body: some View {
        // Read here, so that the display is redrawn when the design changes while the loop stands still.
        let design: Design = model.design
        let litPercent: Int = model.info.litPercent
        let paused: Bool = !model.isAnimating || scenePhase != .active
        GeometryReader { proxy in
            glassView(layout: DisplayLayout(size: proxy.size), design: design, litPercent: litPercent, paused: paused)
        }
        .onChange(of: isPressed) { _, pressed in
            if !pressed { endTouch() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Curve display")
        .accessibilityValue(spokenValue(design: design, litPercent: litPercent))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                nudgeLevel(by: 0.05)
            case .decrement:
                nudgeLevel(by: -0.05)
            @unknown default:
                break
            }
        }
        .accessibilityActions {
            if Instrument.canShape(design) {
                Button("Smooth curve") { smoothCurve() }
                ForEach(Curve.Shape.allCases, id: \.self) { shape in
                    Button(InstrumentDisplay.actionName(shape)) { setCurve(shape) }
                }
            }
        }
    }

    // MARK: The parts

    private func glassView(layout: DisplayLayout, design: Design, litPercent: Int, paused: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            Panel.glass
            TimelineView(.animation(minimumInterval: 1.0 / 20, paused: paused)) { timeline in
                picture(layout: layout, design: design, litPercent: litPercent, date: timeline.date)
            }
            reflection
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .clipShape(Self.glass)
        .overlay { edge }
        .contentShape(Rectangle())
        .gesture(drag(layout: layout))
    }

    /// The field and the plot at one moment of the loop.
    private func picture(layout: DisplayLayout, design: Design, litPercent: Int, date: Date) -> some View {
        let reading = Instrument.Reading(design: design, t: model.moment(at: date))
        return ZStack(alignment: .topLeading) {
            DisplayField(reading: reading)
                .frame(width: layout.field.width, height: layout.field.height)
                .offset(x: layout.field.minX, y: layout.field.minY)
            DisplayPlot(reading: reading, settings: design.g, litPercent: litPercent,
                        readout: readout, levelActive: levelActive)
                .frame(width: layout.plot.width, height: layout.plot.height)
                .offset(x: layout.plot.minX, y: layout.plot.minY)
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
    }

    /// One soft reflection on the glass, as on the cover of the badge.
    private var reflection: some View {
        Rectangle()
            .fill(LinearGradient(stops: [.init(color: .white.opacity(0.07), location: 0),
                                         .init(color: .white.opacity(0.02), location: 0.3),
                                         .init(color: .clear, location: 0.305)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .allowsHitTesting(false)
    }

    /// The edge of the glass, which catches the light at the top.
    private var edge: some View {
        Self.glass
            .strokeBorder(LinearGradient(colors: [.white.opacity(0.4), .white.opacity(0.12)],
                                         startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
            .allowsHitTesting(false)
    }

    // MARK: Touch

    private func drag(layout: DisplayLayout) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($isPressed) { _, state, _ in
                state = true
            }
            .onChanged { value in
                touch.changed(start: value.startLocation, location: value.location, layout: layout, model: model)
                let active: Bool = touch.kind == .level
                if active != levelActive { levelActive = active }
            }
            .onEnded { _ in
                endTouch()
            }
    }

    private func endTouch() {
        touch.ended(model: model)
        if levelActive { levelActive = false }
    }

    // MARK: Accessibility

    private func spokenValue(design: Design, litPercent: Int) -> String {
        let level: String = "Level \(PlotPainter.levelText(design.g.level)), \(litPercent) percent lit"
        return Instrument.canShape(design) ? level : level + ", level only"
    }

    private func nudgeLevel(by step: Double) {
        model.edit("g.level", named: "Change Level") {
            $0.g.level = JS.fixed(JS.clamp($0.g.level + step, -2, 2), 2)
        }
    }

    private func smoothCurve() {
        model.edit(named: "Smooth Curve") { design in
            let table: [Double] = Curve.smoothed(Instrument.curve(of: design))
            Instrument.setCurve(table, in: &design)
        }
    }

    private func setCurve(_ shape: Curve.Shape) {
        model.edit(named: "Choose Wave") { design in
            Instrument.setCurve(Curve.table(shape), in: &design)
        }
    }

    private static let waveNames: [String: String] = [
        "sine": "sine", "triangle": "triangle", "saw": "sawtooth", "square": "square", "pulse": "pulse", "steps": "stepped"
    ]

    static func actionName(_ shape: Curve.Shape) -> String {
        "Set \(waveNames[shape.rawValue] ?? shape.rawValue) wave"
    }
}
