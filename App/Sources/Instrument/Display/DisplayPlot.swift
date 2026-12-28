import SwiftUI

/// The curve with its level line, the tag in the gutter, and the small texts on top.
struct DisplayPlot: View {
    let reading: Instrument.Reading
    let settings: PatternSettings
    let litPercent: Int
    let readout: Readout?
    let levelActive: Bool
    @Environment(\.ledTint) private var tint
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let painter = PlotPainter(reading: reading, settings: settings, tint: tint,
                                  highContrast: contrast == .increased, levelActive: levelActive)
        Canvas { context, size in
            painter.draw(in: &context, size: size)
        }
        .overlay(alignment: .bottomLeading) { caption }
        .overlay(alignment: .topTrailing) { litFigure }
        .overlay(alignment: .topLeading) { plate }
        .animation(.easeOut(duration: 0.2), value: readout != nil)
        .allowsHitTesting(false)
    }

    private var captionColor: Color {
        tint.color(0.9, white: 0.3).opacity(contrast == .increased ? 1 : 0.8)
    }

    private var caption: some View {
        Text(reading.canShape ? "ONE PERIOD OF THE WAVE" : "LEVEL ONLY")
            .font(Panel.mono(8.5, weight: .semibold))
            .foregroundStyle(captionColor)
            .lineLimit(1)
            .padding(.leading, 4)
            .padding(.bottom, 3)
    }

    private var litFigure: some View {
        Text("\(litPercent)% LIT")
            .font(Panel.mono(8.5, weight: .semibold))
            .foregroundStyle(captionColor)
            .lineLimit(1)
            .padding(.top, 3)
            .padding(.trailing, DisplayLayout.gutter + 4)
    }

    @ViewBuilder
    private var plate: some View {
        if let readout = readout {
            VStack(alignment: .leading, spacing: 1) {
                Text(readout.title)
                    .font(Panel.mono(8.5, weight: .semibold))
                    .foregroundStyle(tint.color(0.9, white: 0.3))
                Text(readout.value)
                    .font(Panel.mono(20, weight: .bold))
                    .foregroundStyle(tint.color(white: 0.4))
            }
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(Color.black.opacity(0.72))
            .padding(3)
            .transition(.opacity)
        }
    }
}

/// Draws the plot. Kept apart from the view so that each step is a small function.
struct PlotPainter {
    let reading: Instrument.Reading
    let settings: PatternSettings
    let tint: LEDTint
    let highContrast: Bool
    let levelActive: Bool

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let scale = PlotScale(size: size, canShape: reading.canShape, gain: settings.gain)
        guard scale.width > 8, scale.height > 8 else { return }
        let level: Double = reading.level.isFinite ? reading.level : 0
        let frame = CGRect(x: 0, y: 0, width: scale.width, height: scale.height)

        var plot: GraphicsContext = context
        plot.clip(to: Path(frame))
        drawGraticule(in: &plot, scale: scale)

        let bottom: Double = scale.value(atY: scale.height + 5)
        let top: Double = scale.value(atY: -5)
        let bands: [LitBands.Band] = LitBands.bands(settings, level: level, from: bottom, to: top)
        var region = Path()
        for band in bands {
            let upper: CGFloat = scale.y(band.high)
            let lower: CGFloat = scale.y(band.low)
            region.addRect(CGRect(x: 0, y: upper, width: scale.width, height: lower - upper))
        }

        if let trace: Path = tracePath(scale: scale) {
            let dithers: Bool = reading.mode == 3
            if !bands.isEmpty {
                var litPart: GraphicsContext = plot
                litPart.clip(to: region)
                drawFill(in: &litPart, trace: trace, frame: frame, dithers: dithers)
                if !dithers { drawGlow(in: &litPart, trace: trace) }
            }
            // Dim everywhere, glowing where it lights LEDs. Dither uses the whole curve.
            let style = StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)
            plot.stroke(trace, with: .color(tint.color(0.72, white: 0.05)), style: style)
            if dithers { drawGlow(in: &plot, trace: trace) }
        }

        drawLevel(in: &plot, scale: scale, level: level)
        drawGutter(in: &context, scale: scale, size: size, level: level)
    }

    private func drawGraticule(in context: inout GraphicsContext, scale: PlotScale) {
        let w: CGFloat = scale.width
        let h: CGFloat = scale.height
        var grid = Path()
        for i in 0...8 {
            let x: CGFloat = min(w - 0.5, (CGFloat(i) * w / 8).rounded() + 0.5)
            grid.move(to: CGPoint(x: x, y: 0))
            grid.addLine(to: CGPoint(x: x, y: h))
        }
        for j in 0...4 {
            let y: CGFloat = min(h - 0.5, (CGFloat(j) * h / 4).rounded() + 0.5)
            grid.move(to: CGPoint(x: 0, y: y))
            grid.addLine(to: CGPoint(x: w, y: y))
        }
        let color: Color = tint.color(white: 0.2)
        context.stroke(grid, with: .color(color.opacity(highContrast ? 0.34 : 0.12)), lineWidth: 1)

        let mid: CGFloat = scale.mid.rounded() + 0.5
        var axis = Path()
        axis.move(to: CGPoint(x: 0, y: mid))
        axis.addLine(to: CGPoint(x: w, y: mid))
        for i in 0...40 {
            let x: CGFloat = CGFloat(i) * w / 40
            axis.move(to: CGPoint(x: x, y: mid - 2))
            axis.addLine(to: CGPoint(x: x, y: mid + 2))
        }
        context.stroke(axis, with: .color(color.opacity(highContrast ? 0.5 : 0.22)), lineWidth: 1)
    }

    /// One period of the curve, or the signal along the middle row when the curve cannot be shaped.
    private func tracePath(scale: PlotScale) -> Path? {
        let samples: [Double] = reading.canShape ? reading.curve : reading.trace
        guard samples.count >= 2 else { return nil }
        let factor: Double = reading.canShape ? scale.gain : 1
        let limit: Double = scale.range * 1.5
        let last: CGFloat = CGFloat(samples.count - 1)
        var path = Path()
        for i in 0..<samples.count {
            let raw: Double = samples[i]
            let v: Double = raw.isFinite ? JS.clamp(raw * factor, -limit, limit) : 0
            let point = CGPoint(x: CGFloat(i) / last * scale.width, y: scale.y(v))
            if i == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        return path
    }

    /// The lit part: a faint wash, and the area from the curve to the level. `context` is clipped to the lit ranges.
    private func drawFill(in context: inout GraphicsContext, trace: Path, frame: CGRect, dithers: Bool) {
        if !dithers {
            context.fill(Path(frame), with: .color(tint.on.opacity(0.07)))
        }
        // In the plain modes turned around, the lit part hangs down from the top.
        let hangs: Bool = settings.inv && (reading.mode == 0 || reading.mode == 3)
        let edge: CGFloat = hangs ? -5 : frame.height + 5
        var area: Path = trace
        area.addLine(to: CGPoint(x: frame.width, y: edge))
        area.addLine(to: CGPoint(x: 0, y: edge))
        area.closeSubpath()
        let strong: Color = tint.on.opacity(dithers ? 0.16 : 0.34)
        let weak: Color = tint.on.opacity(0.04)
        let gradient = Gradient(colors: hangs ? [weak, strong] : [strong, weak])
        context.fill(area, with: .linearGradient(gradient, startPoint: CGPoint(x: 0, y: 0),
                                                 endPoint: CGPoint(x: 0, y: frame.height)))
    }

    /// The glowing trace: wide and faint, narrower, then the bright core.
    private func drawGlow(in context: inout GraphicsContext, trace: Path) {
        let wide = StrokeStyle(lineWidth: 11, lineCap: .round, lineJoin: .round)
        let medium = StrokeStyle(lineWidth: 5.5, lineCap: .round, lineJoin: .round)
        let core = StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
        context.stroke(trace, with: .color(tint.on.opacity(0.13)), style: wide)
        context.stroke(trace, with: .color(tint.on.opacity(0.3)), style: medium)
        context.stroke(trace, with: .color(tint.color(white: 0.45)), style: core)
    }

    private func drawLevel(in context: inout GraphicsContext, scale: PlotScale, level: Double) {
        let w: CGFloat = scale.width
        let h: CGFloat = scale.height
        if reading.mode == 1 || reading.mode == 2 {
            // The far edge of the band, or both edges around the level.
            let k: Double = settings.k > 0.01 ? settings.k : 1
            let width: Double = reading.mode == 1 ? reading.bandWidth : reading.bandWidth / k
            var edges = Path()
            let upper: CGFloat = scale.y(level + width)
            edges.move(to: CGPoint(x: 0, y: upper))
            edges.addLine(to: CGPoint(x: w, y: upper))
            if reading.mode == 1 {
                let lower: CGFloat = scale.y(level - width)
                edges.move(to: CGPoint(x: 0, y: lower))
                edges.addLine(to: CGPoint(x: w, y: lower))
            }
            context.stroke(edges, with: .color(tint.color(white: 0.2).opacity(highContrast ? 0.6 : 0.35)), lineWidth: 1)
        }
        let y: CGFloat = min(max(scale.y(level), 1), max(h - 1, 1))
        var line = Path()
        line.move(to: CGPoint(x: 0, y: y))
        line.addLine(to: CGPoint(x: w, y: y))
        let dashes = StrokeStyle(lineWidth: 1.2, dash: [5, 4])
        context.stroke(line, with: .color(tint.color(white: 0.35).opacity(0.95)), style: dashes)
    }

    /// The strip at the right edge with the tag that moves the level.
    private func drawGutter(in context: inout GraphicsContext, scale: PlotScale, size: CGSize, level: Double) {
        let left: CGFloat = scale.width
        let right: CGFloat = size.width
        let h: CGFloat = scale.height
        let gutter: CGFloat = right - left
        guard gutter > 8 else { return }
        context.fill(Path(CGRect(x: left, y: 0, width: gutter, height: h)), with: .color(Color(white: 0.065)))
        let slot = CGRect(x: left + gutter / 2 - 1.5, y: 6, width: 3, height: max(h - 12, 0))
        context.fill(Path(slot), with: .color(.black))

        let y: CGFloat = scale.tagY(level)
        var tag = Path()
        tag.move(to: CGPoint(x: left - 5, y: y))
        tag.addLine(to: CGPoint(x: left + 3, y: y - 10))
        tag.addLine(to: CGPoint(x: right - 1.5, y: y - 10))
        tag.addLine(to: CGPoint(x: right - 1.5, y: y + 10))
        tag.addLine(to: CGPoint(x: left + 3, y: y + 10))
        tag.closeSubpath()
        let face: Color = levelActive ? tint.color(white: 0.2) : Color(white: 0.18)
        context.fill(tag, with: .color(face))
        context.stroke(tag, with: .color(tint.color(white: 0.2).opacity(0.9)), lineWidth: 1)

        // A fixed size, so that "-0.33" always fits the tag.
        let label = Text(PlotPainter.levelText(level)).font(.system(size: 9, weight: .bold, design: .monospaced))
        var resolved: GraphicsContext.ResolvedText = context.resolve(label)
        resolved.shading = .color(levelActive ? Color.black : tint.color(white: 0.3))
        context.draw(resolved, at: CGPoint(x: left + gutter / 2 + 1.5, y: y), anchor: .center)
    }

    /// The level with two decimals, without a minus sign in front of zero.
    static func levelText(_ level: Double) -> String {
        guard level.isFinite else { return "0.00" }
        let rounded: Double = JS.fixed(level, 2)
        let shown: Double = rounded == 0 ? 0 : rounded
        return String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), shown)
    }
}
