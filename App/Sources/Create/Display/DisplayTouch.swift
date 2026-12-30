import SwiftUI

/// One finger on the display: either it moves the level, or it brushes the curve.
/// A class, so that collecting the stroke does not make the view redraw by itself.
final class DisplayTouch {
    enum Kind {
        case idle
        /// The touch started outside the plot, or the curve cannot be shaped.
        case ignored
        case level
        case brush
    }

    private(set) var kind: Kind = .idle
    /// The curve as it was when the finger came down.
    private var startTable: [Double] = []
    /// The whole stroke so far.
    private var path: [(phase: Double, value: Double)] = []
    private var canShape = false
    /// How far below the middle of the tag the finger took hold of it.
    private var grabOffset: CGFloat = 0

    /// Call for every change of the drag. `start` and `location` are in the display's coordinates.
    func changed(start: CGPoint, location: CGPoint, layout: DisplayLayout, model: LabModel) {
        if kind == .idle {
            begin(at: start, layout: layout, model: model)
        }
        let point = CGPoint(x: location.x - layout.plot.minX, y: location.y - layout.plot.minY)
        let scale = PlotScale(size: layout.plot.size, canShape: canShape, gain: model.design.g.gain)
        switch kind {
        case .level:
            let v: Double = scale.value(atY: point.y - grabOffset)
            guard v.isFinite else { return }
            model.edit("g.level", named: "Change Level") { $0.g.level = JS.fixed(JS.clamp(v, -2, 2), 2) }
        case .brush:
            brush(to: point, scale: scale, model: model)
        case .idle, .ignored:
            break
        }
    }

    private func begin(at start: CGPoint, layout: DisplayLayout, model: LabModel) {
        let design: Design = model.design
        kind = .ignored
        path = []
        startTable = []
        grabOffset = 0
        guard !design.isText, !design.isSolid else { return }
        let plot: CGRect = layout.plot
        guard plot.width > DisplayLayout.gutter + 8, plot.height > 8 else { return }
        let point = CGPoint(x: start.x - plot.minX, y: start.y - plot.minY)
        // A little more than the plot itself, so that the ends of the range are easy to reach.
        guard point.y >= -10, point.y <= plot.height + 10, point.x >= -6, point.x <= plot.width + 6 else { return }

        canShape = Instrument.canShape(design)
        let scale = PlotScale(size: plot.size, canShape: canShape, gain: design.g.gain)
        let tagY: CGFloat = scale.tagY(design.g.level)
        let inGutter: Bool = point.x > scale.width - 6
        let nearTag: Bool = point.x >= scale.width - 5 - 14 && abs(point.y - tagY) <= 10 + 14
        if inGutter || nearTag {
            kind = .level
            // Taking hold of the tag keeps it under the finger; elsewhere in the gutter the level comes to the finger.
            if nearTag { grabOffset = point.y - tagY }
            model.gesture("g.level", active: true)
        } else if canShape {
            kind = .brush
            startTable = Instrument.curve(of: design)
            model.gesture("g.curve", active: true)
        }
    }

    private func brush(to point: CGPoint, scale: PlotScale, model: LabModel) {
        guard scale.width > 0 else { return }
        // The finger may leave the plot: the value stops at the edge, the phase runs on.
        let phase: Double = Double(point.x / scale.width)
        let value: Double = scale.curveValue(atY: point.y)
        guard phase.isFinite, value.isFinite else { return }
        if let last = path.last {
            let dPhase: Double = phase - last.phase
            let dValue: Double = value - last.value
            // Too small a move to matter. The next one that counts is joined to the last point kept.
            if abs(dPhase) < 1.0 / 192 && abs(dValue) < 0.004 { return }
            // About one point for each 48th of the width, so that a fast stroke leaves no gaps.
            let wanted: Double = (abs(dPhase) * 48).rounded(.up)
            let steps: Int = Int(Swift.min(Swift.max(wanted, 1), 240))
            for step in 1...steps {
                let share: Double = Double(step) / Double(steps)
                path.append((phase: last.phase + dPhase * share, value: last.value + dValue * share))
            }
        } else {
            path.append((phase: phase, value: value))
        }
        let start: [Double] = startTable
        let stroke: [(phase: Double, value: Double)] = path
        model.edit("g.curve", named: "Shape Curve") { design in
            Instrument.setCurve(Curve.brushed(start, path: stroke), in: &design)
        }
    }

    /// Call when the finger lifts, and when the system takes the touch away. Safe to call twice.
    func ended(model: LabModel) {
        let was: Kind = kind
        kind = .idle
        path = []
        startTable = []
        grabOffset = 0
        switch was {
        case .level:
            model.gesture("g.level", active: false)
        case .brush:
            rescue(model: model)
            model.gesture("g.curve", active: false)
        case .idle, .ignored:
            break
        }
    }

    /// A stroke can leave the badge all dark or all lit. Then the amount is set to a third once,
    /// as `LabModel.setAmount(35)` would, but as part of the stroke, so that one Undo takes both back.
    private func rescue(model: LabModel) {
        let design: Design = model.design
        let share: Double = DisplayTouch.litShare(of: design, around: model.moment(at: Date()))
        guard share < 0.02 || share > 0.98 else { return }
        let value: Double = PatternRender.tuned(layers: design.ls, settings: design.g, want: 0.35)
        guard value.isFinite else { return }
        model.edit("g.curve", named: "Shape Curve") { $0.g.amountValue = value }
    }

    /// The share of lit cells, as the mean of three moments of the loop.
    static func litShare(of design: Design, around moment: Double) -> Double {
        var lit: Int = 0
        var total: Int = 0
        for step in 0..<3 {
            let shifted: Double = moment + Double(step) / 3
            let t: Double = design.isStill ? moment : shifted - shifted.rounded(.down)
            let reading = Instrument.Reading(design: design, t: t)
            total += reading.lit.count
            for cell in reading.lit where cell {
                lit += 1
            }
        }
        return total > 0 ? Double(lit) / Double(total) : 0.5
    }
}
