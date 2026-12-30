import Foundation

/// The badge: 44 columns of 11 LEDs. A frame holds one number for each column, bit 0 is the top LED.
/// This file stands alone, so that the Mac app can draw the same badge without the rest of the engine.
typealias Frame = [UInt16]

enum Badge {
    static let width = 44
    static let height = 11
}

/// The brightness of every LED of one frame: 44 columns of 11 levels from 0 (off) to 15 (fully on),
/// column after column from the left, each from the top.
typealias Shades = [UInt8]

enum Shade {
    static let count = Badge.width * Badge.height
    static let full: UInt8 = 15
    static let dark = Shades(repeating: 0, count: count)

    /// How bright a screen draws each level so that it looks as it does on the badge, 0 to 1.
    /// The light of the badge follows (level / 15) ^ 2.6; a screen adds a gamma of about 2.2 itself.
    static let screen: [Double] = (0...15).map { pow(Double($0) / 15, 2.6 / 2.2) }

    /// The level whose light on the badge comes closest to a grey of a picture, 0 to 1.
    /// A picture holds greys with a gamma of 2.2.
    static func level(forGrey grey: Double) -> Double {
        15 * pow(min(max(grey, 0), 1), 2.2 / 2.6)
    }

    /// On and off as levels.
    static func of(_ frame: Frame) -> Shades {
        var out = dark
        for x in 0..<min(Badge.width, frame.count) {
            for y in 0..<Badge.height where (frame[x] >> UInt16(y)) & 1 != 0 {
                out[x * Badge.height + y] = full
            }
        }
        return out
    }

    /// The upper half of the levels as on, for everything that only knows on and off.
    static func frame(_ shades: Shades) -> Frame {
        var out = Frame(repeating: 0, count: Badge.width)
        guard shades.count >= count else { return out }
        for x in 0..<Badge.width {
            var column: UInt16 = 0
            for y in 0..<Badge.height where shades[x * Badge.height + y] >= 8 {
                column |= 1 << UInt16(y)
            }
            out[x] = column
        }
        return out
    }

    /// True if every LED is off or fully on.
    static func isPlain(_ shades: Shades) -> Bool {
        !shades.contains { $0 != 0 && $0 != full }
    }
}
