import SwiftUI

/// Where the parts of the display lie inside the glass, in the display's own coordinates.
struct DisplayLayout: Equatable {
    /// The width of the strip at the right edge of the plot that holds the level tag.
    static let gutter: CGFloat = 36
    /// The glass keeps this much black around the plot.
    static let inset: CGFloat = 5
    /// The field is set in as far as the LEDs of the badge are from the edge of its frame.
    static let fieldInset: CGFloat = 10

    let size: CGSize
    let field: CGRect
    /// The plot with its gutter.
    let plot: CGRect

    init(size: CGSize) {
        self.size = size
        let width: CGFloat = max(size.width, 0)
        let height: CGFloat = max(size.height, 0)
        let fieldWidth: CGFloat = max(width - 2 * Self.fieldInset, 0)
        // 4:1 when there is room, a strip in a short display.
        // A low display leaves it out: the curve is what a finger works on, and the badge above shows the picture.
        let showsField: Bool = height >= 120
        let fieldHeight: CGFloat = showsField ? max(28, min(fieldWidth / 4, height * 0.22)) : 0
        let fieldTop: CGFloat = 8
        field = CGRect(x: Self.fieldInset, y: fieldTop, width: fieldWidth, height: fieldHeight)
        let plotTop: CGFloat = showsField ? fieldTop + fieldHeight + 8 : Self.inset
        let plotWidth: CGFloat = max(width - 2 * Self.inset, 0)
        let plotHeight: CGFloat = max(height - plotTop - Self.inset, 0)
        plot = CGRect(x: Self.inset, y: plotTop, width: plotWidth, height: plotHeight)
    }
}

/// The scale of the plot: values to points and back. `width` is the plot without the gutter.
struct PlotScale {
    let width: CGFloat
    let height: CGFloat
    /// The value at the top of the scale (a little above the highest value the curve can take).
    let range: Double
    /// What a value of the curve is multiplied by before it meets the level.
    let gain: Double

    /// `size` is the plot with its gutter.
    init(size: CGSize, canShape: Bool, gain: Double) {
        width = max(size.width - DisplayLayout.gutter, 0)
        height = max(size.height, 0)
        let safeGain: Double = gain.isFinite && gain > 0 ? gain : 1
        if canShape {
            // The level is compared with curve x gain, so that is what is drawn; the range grows with it.
            self.gain = safeGain
            range = 1.15 * Swift.max(1, safeGain)
        } else {
            self.gain = 1
            range = 2.2
        }
    }

    var mid: CGFloat { height / 2 }

    /// Points for a value of 1.
    var unit: CGFloat { max(height / 2 - 7, 1) / CGFloat(range) }

    func y(_ value: Double) -> CGFloat {
        mid - CGFloat(value) * unit
    }

    func value(atY y: CGFloat) -> Double {
        Double((mid - y) / unit)
    }

    /// The value of the curve itself (before gain) under a finger at height `y`.
    func curveValue(atY y: CGFloat) -> Double {
        JS.clamp(value(atY: y) / gain, -1, 1)
    }

    /// The middle of the level tag: on the level, but always inside the plot.
    func tagY(_ level: Double) -> CGFloat {
        let low: CGFloat = 11
        let high: CGFloat = max(height - 11, low)
        return min(max(y(level), low), high)
    }
}

/// The ranges of signal values that light an LED, as `PatternRender.lit` decides (dither counts as solid here).
enum LitBands {
    struct Band {
        var low: Double
        var high: Double
    }

    static func bands(_ g: PatternSettings, level: Double, from bottom: Double, to top: Double) -> [Band] {
        guard top > bottom, level.isFinite else { return [] }
        var raw: [Band] = []
        switch g.mode {
        case 1:
            raw.append(Band(low: level - g.w, high: level + g.w))
        case 2:
            let k: Double = g.k.isFinite && g.k > 0.01 ? g.k : 1
            if g.w >= 1 {
                raw.append(Band(low: bottom, high: top))
            } else if g.w > 0 {
                var j: Double = ((bottom - level) * k).rounded(.down) - 1
                var count: Int = 0
                while level + j / k < top && count < 400 {
                    let low: Double = level + j / k
                    raw.append(Band(low: low, high: low + g.w / k))
                    j += 1
                    count += 1
                }
            }
        default:
            raw.append(Band(low: level, high: top))
        }
        var inside: [Band] = []
        for band in raw {
            let low: Double = Swift.max(band.low, bottom)
            let high: Double = Swift.min(band.high, top)
            if high > low { inside.append(Band(low: low, high: high)) }
        }
        guard g.inv else { return inside }
        var outside: [Band] = []
        var cursor: Double = bottom
        for band in inside {
            if band.low > cursor { outside.append(Band(low: cursor, high: band.low)) }
            cursor = Swift.max(cursor, band.high)
        }
        if cursor < top { outside.append(Band(low: cursor, high: top)) }
        return outside
    }
}
