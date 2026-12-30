import Charts
import SwiftUI

/// Shows the raw signal of the pattern, and its value along one row with the level line, on one glass.
struct ScopeScreen: View {
    let model: LabModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let g = model.design.g
        PanelScroll {
            VStack(alignment: .leading, spacing: 6) {
                glass(row: g.row)
                PanelNote(text: "Above, the raw signal. Below, its value along the line: drag there to move the level.")
            }
            PanelGroup {
                VStack(spacing: 14) {
                    CountKeys(title: "ROW", name: "Row to Plot", value: g.row, range: 0...(Badge.height - 1)) { row in
                        model.edit(named: "Change Row") { $0.g.row = row }
                    }
                    PanelFader(model, PatternSettings.output[0], id: "g.level", value: g.level,
                               text: ValueText.plain(g.level)) { $0.g.level = $1 }
                }
            }
        }
        .panelScreen("Signal Scope")
        .editorChrome(model)
    }

    private func glass(row: Int) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12, paused: !model.isAnimating || scenePhase != .active)) { timeline in
            let reading = ScopeReading(design: model.design, t: model.moment(at: timeline.date))
            VStack(spacing: 4) {
                SignalField(reading: reading, row: row)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                RowChart(model: model, reading: reading)
            }
        }
        .padding(8)
        .background {
            ModeGlass { Color.clear }
        }
    }
}

/// The numbers both pictures of the scope are drawn from, taken at one moment.
struct ScopeReading {
    struct Sample: Identifiable {
        let id: Int
        let x: Double
        let value: Double
    }

    static let range = 2.2
    static let fieldWidth = 88
    static let fieldHeight = 22

    /// Signal values on a grid twice as fine as the LEDs, row by row.
    let field: [Double]
    /// The signal along the chosen row, three samples for each LED.
    let line: [Sample]
    /// Which LEDs of the row are lit.
    let lit: [Bool]
    let level: Double

    init(design: Design, t: Double) {
        let g = design.g
        let signal = PatternSignal(layers: design.ls, settings: g)
        var field: [Double] = []
        field.reserveCapacity(Self.fieldWidth * Self.fieldHeight)
        for y in 0..<Self.fieldHeight {
            for x in 0..<Self.fieldWidth {
                field.append(signal.value((Double(x) + 0.5) / 2 - 0.5, (Double(y) + 0.5) / 2 - 0.5, t))
            }
        }
        self.field = field
        let row = Double(g.row)
        line = (0...132).map { i in
            let x = Double(i) / 3 - 0.5
            return Sample(id: i, x: x, value: JS.clamp(signal.value(x, row, t), -Self.range, Self.range))
        }
        lit = (0..<Badge.width).map { x in
            PatternRender.lit(signal.value(Double(x), row, t), x, g.row, g)
        }
        level = g.level
    }
}

/// The raw signal as a picture, bright where it is high, with a line on the plotted row.
/// Custom, because it is a picture made of numbers.
struct SignalField: View {
    let reading: ScopeReading
    let row: Int
    @Environment(\.ledTint) private var tint

    var body: some View {
        Canvas { context, size in
            let w = size.width / CGFloat(ScopeReading.fieldWidth)
            let h = size.height / CGFloat(ScopeReading.fieldHeight)
            for y in 0..<ScopeReading.fieldHeight {
                for x in 0..<ScopeReading.fieldWidth {
                    let raw: Double = reading.field[y * ScopeReading.fieldWidth + x]
                    let v: Double = JS.clamp((raw + 1.2) / 2.4, 0, 1)
                    let left: CGFloat = CGFloat(x) * w
                    let top: CGFloat = CGFloat(y) * h
                    let cell = CGRect(x: left, y: top, width: w + 0.5, height: h + 0.5)
                    context.fill(Path(cell), with: .color(tint.heat(v)))
                }
            }
            let y: CGFloat = (CGFloat(row) + 0.5) / CGFloat(Badge.height) * size.height
            var line = Path()
            line.move(to: CGPoint(x: 0, y: y))
            line.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(line, with: .color(.white.opacity(0.55)), lineWidth: 1)
        }
        .aspectRatio(4, contentMode: .fit)
        .background(LEDColor.panel)
        .accessibilityElement()
        .accessibilityLabel("Raw signal")
        .accessibilityAddTraits(.isImage)
    }
}

/// The signal along one row as a chart. Dragging on it moves the level.
struct RowChart: View {
    let model: LabModel
    let reading: ScopeReading
    @Environment(\.ledTint) private var tint

    var body: some View {
        Chart {
            ForEach(reading.line) { sample in
                LineMark(x: .value("Position", sample.x), y: .value("Signal", sample.value))
                    .foregroundStyle(tint.line)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            RuleMark(y: .value("Level", reading.level))
                .foregroundStyle(tint.color(white: 0.6))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [6, 5]))
            ForEach(0..<Badge.width, id: \.self) { x in
                if reading.lit[x] {
                    PointMark(x: .value("Position", Double(x)), y: .value("Signal", -ScopeReading.range * 0.96))
                        .symbol(.square)
                        .symbolSize(18)
                        .foregroundStyle(tint.on)
                }
            }
        }
        .chartXScale(domain: -0.5...43.5)
        .chartYScale(domain: -ScopeReading.range...ScopeReading.range)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .leading, values: [-2, -1, 0, 1, 2]) { _ in
                AxisGridLine().foregroundStyle(tint.color(0.25))
                AxisValueLabel()
                    .font(Panel.mono(9))
                    .foregroundStyle(tint.color(0.75, white: 0.2))
            }
        }
        .chartPlotStyle { plot in
            plot.background(Panel.glass)
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .highPriorityGesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                guard let frame = proxy.plotFrame else { return }
                                let y = value.location.y - geometry[frame].origin.y
                                guard let v: Double = proxy.value(atY: y) else { return }
                                model.gesture("g.level", active: true)
                                model.edit("g.level", named: "Change Level") { $0.g.level = JS.fixed(JS.clamp(v, -2, 2), 2) }
                            }
                            .onEnded { _ in model.gesture("g.level", active: false) }
                    )
            }
        }
        .frame(height: 170)
        .padding(.vertical, 6)
        .environment(\.colorScheme, .dark)
        .accessibilityLabel("Signal along row \(model.design.g.row), with the level at \(Editing.number(reading.level))")
    }
}
