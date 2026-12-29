import Foundation

/// The badge: 44 columns of 11 LEDs. A frame holds one number for each column, bit 0 is the top LED.
typealias Frame = [UInt16]

enum Badge {
    static let width = 44
    static let height = 11
}

/// What the badge in the window shows. It is a sign that mirrors the state of the flash.
/// Pure: every frame has 44 columns and uses rows 0 to 10 only.
enum PixelSign {
    /// What the sign shows in one state.
    enum Content: Equatable {
        case still(String)
        case scroll(String)
        case bar(Double?)
        case done

        /// True when the picture changes with time.
        var moves: Bool {
            switch self {
            case .scroll, .bar(nil): return true
            default: return false
            }
        }

        /// Changes when the movement has to start from the beginning.
        var restartKey: String {
            switch self {
            case .still(let text): return "still " + text
            case .scroll(let text): return "scroll " + text
            case .bar: return "bar"
            case .done: return "done"
            }
        }
    }

    /// Columns a scrolling text moves in one second.
    static let ticksPerSecond = 20.0
    /// The tick that shows the moving block in the middle, for a still picture.
    static let middleTick = 18

    static func content(phase: FlashModel.Phase, hasFile: Bool, reduceMotion: Bool) -> Content {
        switch phase {
        case .idle:
            if hasFile { return .still("READY") }
            return reduceMotion ? .still("NO FILE") : .scroll("DROP FIRMWARE HERE")
        case .waiting:
            return reduceMotion ? .still("WAITING") : .scroll("HOLD KEY2 FOR 3 SECONDS")
        case .flashing(let progress):
            return .bar(progress.fraction)
        case .done:
            return .done
        case .failed:
            return .still("FAILED")
        }
    }

    static func frame(_ content: Content, tick: Int) -> Frame {
        switch content {
        case .still(let text): return still(text)
        case .scroll(let text): return scroll(text, offset: tick)
        case .bar(let fraction): return bar(fraction: fraction, tick: tick)
        case .done: return done()
        }
    }

    // MARK: Pictures

    /// The text in the middle of the badge. Text that is too wide loses its ends.
    static func still(_ text: String) -> Frame {
        centered(columns(text))
    }

    /// The text moved `offset` columns to the left. It comes round again after a gap.
    static func scroll(_ text: String, offset: Int) -> Frame {
        let strip = columns(text)
        let period = max(strip.count + scrollGap, Badge.width + 1)
        var frame = Frame(repeating: 0, count: Badge.width)
        for x in 0..<Badge.width {
            let index = (((offset + x) % period) + period) % period
            if index < strip.count { frame[x] = strip[index] }
        }
        return frame
    }

    /// A progress bar: an outline around rows 2 to 8, filled from the left in rows 3 to 7.
    /// Without a fraction a block of 8 columns moves back and forth.
    static func bar(fraction: Double?, tick: Int) -> Frame {
        let fill: UInt16 = 0b000_1111_1000   // rows 3...7
        let edge: UInt16 = 0b001_0000_0100   // rows 2 and 8
        let side: UInt16 = 0b001_1111_1100   // rows 2...8
        var frame = Frame(repeating: edge, count: Badge.width)
        frame[0] = side
        frame[Badge.width - 1] = side
        let lit: Range<Int>
        if let fraction = fraction {
            lit = 0..<barColumns(fraction)
        } else {
            let travel = Badge.width - sweepWidth
            let step = ((tick % (2 * travel)) + 2 * travel) % (2 * travel)
            let start = step <= travel ? step : 2 * travel - step
            lit = start..<(start + sweepWidth)
        }
        for x in lit { frame[x] |= fill }
        return frame
    }

    /// How many columns of the bar are filled for a fraction from 0 to 1.
    static func barColumns(_ fraction: Double) -> Int {
        guard fraction.isFinite else { return 0 }
        return Int(min(max(fraction, 0), 1) * Double(Badge.width))
    }

    /// A check mark and the word DONE.
    static func done() -> Frame {
        var strip: [UInt16] = []
        for x in 0..<7 {
            var column: UInt16 = 0
            for (row, line) in check.enumerated() where Array(line)[x] == "#" {
                column |= 1 << UInt16(checkTop + row)
            }
            strip.append(column)
        }
        strip += [0, 0]
        strip += columns("DONE")
        return centered(strip)
    }

    // MARK: Text

    /// The columns of a text: each letter 5 wide, one dark column between letters, rows 2 to 8.
    static func columns(_ text: String) -> [UInt16] {
        var strip: [UInt16] = []
        for character in text.uppercased() {
            if !strip.isEmpty { strip.append(0) }
            guard let rows = glyphs[character] else {
                // A space, and anything the font does not have.
                strip += [0, 0, 0]
                continue
            }
            let lines = rows.map { Array($0) }
            for x in 0..<5 {
                var column: UInt16 = 0
                for y in 0..<7 where lines[y][x] == "#" {
                    column |= 1 << UInt16(textTop + y)
                }
                strip.append(column)
            }
        }
        return strip
    }

    private static func centered(_ strip: [UInt16]) -> Frame {
        var frame = Frame(repeating: 0, count: Badge.width)
        // Positive when there is room on both sides, negative when the ends are cut off.
        let left = strip.count <= Badge.width ? (Badge.width - strip.count) / 2 : -((strip.count - Badge.width) / 2)
        for x in 0..<Badge.width {
            let index = x - left
            if index >= 0 && index < strip.count { frame[x] = strip[index] }
        }
        return frame
    }

    private static let textTop = 2
    private static let scrollGap = 16
    private static let sweepWidth = 8
    private static let checkTop = 3

    private static let check = [
        "......#",
        ".....#.",
        "#...#..",
        ".#.#...",
        "..#....",
    ]

    /// Capital letters and digits, 5 wide and 7 high.
    private static let glyphs: [Character: [String]] = [
        "A": [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
        "B": ["####.", "#...#", "#...#", "####.", "#...#", "#...#", "####."],
        "C": [".###.", "#...#", "#....", "#....", "#....", "#...#", ".###."],
        "D": ["####.", "#...#", "#...#", "#...#", "#...#", "#...#", "####."],
        "E": ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
        "F": ["#####", "#....", "#....", "####.", "#....", "#....", "#...."],
        "G": [".###.", "#...#", "#....", "#.###", "#...#", "#...#", ".###."],
        "H": ["#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
        "I": [".###.", "..#..", "..#..", "..#..", "..#..", "..#..", ".###."],
        "J": ["..###", "...#.", "...#.", "...#.", "...#.", "#..#.", ".##.."],
        "K": ["#...#", "#..#.", "#.#..", "##...", "#.#..", "#..#.", "#...#"],
        "L": ["#....", "#....", "#....", "#....", "#....", "#....", "#####"],
        "M": ["#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#"],
        "N": ["#...#", "#...#", "##..#", "#.#.#", "#..##", "#...#", "#...#"],
        "O": [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
        "P": ["####.", "#...#", "#...#", "####.", "#....", "#....", "#...."],
        "Q": [".###.", "#...#", "#...#", "#...#", "#.#.#", "#..#.", ".##.#"],
        "R": ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
        "S": [".####", "#....", "#....", ".###.", "....#", "....#", "####."],
        "T": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
        "U": ["#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
        "V": ["#...#", "#...#", "#...#", "#...#", "#...#", ".#.#.", "..#.."],
        "W": ["#...#", "#...#", "#...#", "#.#.#", "#.#.#", "##.##", "#...#"],
        "X": ["#...#", "#...#", ".#.#.", "..#..", ".#.#.", "#...#", "#...#"],
        "Y": ["#...#", "#...#", ".#.#.", "..#..", "..#..", "..#..", "..#.."],
        "Z": ["#####", "....#", "...#.", "..#..", ".#...", "#....", "#####"],
        "0": [".###.", "#...#", "#..##", "#.#.#", "##..#", "#...#", ".###."],
        "1": ["..#..", ".##..", "..#..", "..#..", "..#..", "..#..", ".###."],
        "2": [".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####"],
        "3": [".###.", "#...#", "....#", "..##.", "....#", "#...#", ".###."],
        "4": ["...#.", "..##.", ".#.#.", "#..#.", "#####", "...#.", "...#."],
        "5": ["#####", "#....", "####.", "....#", "....#", "#...#", ".###."],
        "6": ["..##.", ".#...", "#....", "####.", "#...#", "#...#", ".###."],
        "7": ["#####", "....#", "...#.", "..#..", ".#...", ".#...", ".#..."],
        "8": [".###.", "#...#", "#...#", ".###.", "#...#", "#...#", ".###."],
        "9": [".###.", "#...#", "#...#", ".####", "....#", "...#.", ".##.."],
    ]
}
