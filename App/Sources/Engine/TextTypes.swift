import Foundation

/// How the text moves.
enum TextMove: String, Codable, CaseIterable {
    case still
    /// The badge scrolls the text itself, so it can be longer than an animation.
    case scroll
    case words
    case roll
    case type
    case wave
    case blink

    var name: String {
        switch self {
        case .still: return "Still"
        case .scroll: return "Scroll"
        case .words: return "Word by Word"
        case .roll: return "Roll Up"
        case .type: return "Typewriter"
        case .wave: return "Wave"
        case .blink: return "Blink"
        }
    }

    /// A badge speed that suits the movement.
    var startSpeed: Int {
        switch self {
        case .scroll: return 7
        case .wave: return 6
        case .roll, .type: return 5
        case .still, .words, .blink: return 4
        }
    }
}

/// How letters 5 rows high use the 11 rows of the badge. Larger fonts always use one line.
enum TextFit: String, Codable, CaseIterable {
    case one
    case two
    case tall

    var name: String {
        switch self {
        case .one: return "One Line"
        case .two: return "Two Lines"
        case .tall: return "Double Height"
        }
    }
}

/// Everything a text design consists of.
struct TextSettings: Codable, Equatable {
    static let maxLength = 200
    static let gaps = Control(key: "gap", name: "Letter Spacing", low: 0, high: 4, step: 1, start: 0)

    var text = "Hello!"
    var font = "headline"
    var fit = TextFit.one
    /// Every column twice.
    var wide = false
    /// Extra columns between letters.
    var gap = 0
    var move = TextMove.scroll
    var speed = 7
    var inv = false
    var n = ""

    var pixelFont: PixelFont { PixelFont.named(font) }
    /// The layout that is really used: only tiny fonts have a choice.
    var usedFit: TextFit { pixelFont.isTiny ? fit : .one }

    /// The same look with another text.
    func with(text: String) -> TextSettings {
        var result = self
        result.text = text
        return result
    }

    /// At most `maxLength` characters, and nothing that is not text.
    static func tidy(_ text: String) -> String {
        let plain = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        return String(plain.prefix(maxLength))
    }

    /// A name for lists and files: the start of the text on one line.
    var title: String {
        let line = text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        return line.count > 24 ? String(line.prefix(23)) + "…" : line
    }
}
