import Foundation

/// A grey picture, row after row from the top, each value a grey from 0 to 255 as a camera gives it.
struct GreyImage {
    var width = 0
    var height = 0
    var pixels: [UInt8] = []

    var isEmpty: Bool { width <= 0 || height <= 0 || pixels.count < width * height }
}

/// How a picture becomes a frame of the badge.
struct LiveLook: Equatable {
    /// 1 shows the widest strip that fits; larger values show a smaller part, larger.
    var zoom = 1.0
    /// Where the part lies in the picture, -1 to 1 each way. 0 is the middle.
    var panX = 0.0
    var panY = 0.0
    /// -1 to 1.
    var brightness = 0.0
    /// 1 leaves the picture as it is.
    var contrast = 1.0
    /// 16, 4 or 2 levels of brightness.
    var levels = 16
    /// Mixes neighbouring levels in a fixed grain, so that few levels still show shades.
    var dither = true
    var invert = false
    var mirror = false
    /// Spreads the darkest and the brightest part of each frame over the whole range.
    var auto = true

    static let zooms = Control(key: "zoom", name: "Zoom", low: 1, high: 8, step: 0.05, start: 1)
    static let brightnesses = Control(key: "brightness", name: "Brightness", low: -1, high: 1, step: 0.02, start: 0)
    static let contrasts = Control(key: "contrast", name: "Contrast", low: 0.4, high: 3, step: 0.05, start: 1)
    static let levelSteps = [2, 4, 16]
}

/// Turns a part of a picture into the 44 x 11 LEDs of the badge.
enum LiveImage {
    struct Window: Equatable {
        var x = 0.0
        var y = 0.0
        var width = 0.0
        var height = 0.0
    }

    /// The part of a picture that the badge shows, in pixels of the picture. It has the badge's shape: 4 to 1.
    static func window(width: Int, height: Int, look: LiveLook) -> Window {
        let w = Double(width), h = Double(height)
        let shape = Double(Badge.width) / Double(Badge.height)
        let widest = min(w, h * shape)
        let part = widest / min(max(look.zoom, 1), 64)
        let tall = part / shape
        let x = (w - part) / 2 * (1 + min(max(look.panX, -1), 1))
        let y = (h - tall) / 2 * (1 + min(max(look.panY, -1), 1))
        return Window(x: x, y: y, width: part, height: tall)
    }

    /// The greys of the 484 LEDs, 0 to 1, column after column: each one the average of its part of the picture.
    static func greys(_ image: GreyImage, look: LiveLook) -> [Double] {
        var out = [Double](repeating: 0, count: Shade.count)
        guard !image.isEmpty else { return out }
        let part = window(width: image.width, height: image.height, look: look)
        let cellWidth = part.width / Double(Badge.width), cellHeight = part.height / Double(Badge.height)
        image.pixels.withUnsafeBufferPointer { pixels in
            for column in 0..<Badge.width {
                let x = look.mirror ? Badge.width - 1 - column : column
                let left = part.x + Double(x) * cellWidth
                let x0 = min(max(Int(left), 0), image.width - 1)
                let x1 = min(max(Int((left + cellWidth).rounded(.up)), x0 + 1), image.width)
                for row in 0..<Badge.height {
                    let top = part.y + Double(row) * cellHeight
                    let y0 = min(max(Int(top), 0), image.height - 1)
                    let y1 = min(max(Int((top + cellHeight).rounded(.up)), y0 + 1), image.height)
                    var sum = 0
                    for y in y0..<y1 {
                        let line = y * image.width
                        for x in x0..<x1 { sum += Int(pixels[line + x]) }
                    }
                    out[column * Badge.height + row] = Double(sum) / Double((x1 - x0) * (y1 - y0) * 255)
                }
            }
        }
        return out
    }

    /// Brightness, contrast and the choice of levels, for greys from 0 to 1.
    static func shades(greys: [Double], look: LiveLook) -> Shades {
        var out = Shade.dark
        guard greys.count >= Shade.count else { return out }
        var low = 0.0, span = 1.0
        if look.auto {
            // The 2nd and the 98th of a hundred, so that one glint or one black corner does not set the range.
            let sorted = greys.sorted()
            let dark = sorted[Shade.count / 50], bright = sorted[Shade.count - 1 - Shade.count / 50]
            // A flat picture is not pulled apart into noise.
            span = max(bright - dark, 0.12)
            low = min(dark, 1 - span)
        }
        let steps = Double(max(look.levels, 2) - 1)
        for i in 0..<Shade.count {
            var v = (greys[i] - low) / span
            v = (v - 0.5) * look.contrast + 0.5 + look.brightness * 0.5
            if look.invert { v = 1 - v }
            var step = Shade.level(forGrey: v) / 15 * steps
            if look.dither {
                let x = i / Badge.height, y = i % Badge.height
                step += (Badge.bayer[(y & 3) * 4 + (x & 3)] + 0.5) / 16 - 0.5
            }
            let whole = min(max(step.rounded(), 0), steps)
            out[i] = UInt8((whole * 15 / steps).rounded())
        }
        return out
    }

    static func shades(_ image: GreyImage, look: LiveLook) -> Shades {
        shades(greys: greys(image, look: look), look: look)
    }
}
