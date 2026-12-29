import Foundation

/// How spoken words are lettered on the badge.
struct SubtitleLook: Equatable {
    var font = "headline"
    /// 1 to 4: how fast the line moves when it has words to catch up with.
    var speed = 2
    var capitals = false
    var invert = false

    static let speeds = Control(key: "speed", name: "Speed", low: 1, high: 4, step: 1, start: 2)
}

/// A line of text that grows at its end while someone speaks, shown as a ticker: new words come in from
/// the right, and the line moves left just fast enough to keep up. What was said stays until the line
/// has been quiet for a while; then it moves out.
///
/// `hear` takes everything that was said so far, each time it changes. A speech recogniser corrects its
/// last words as it goes, so the end of the text may change; the line then follows without a jump at its start.
struct SubtitleTicker {
    /// Steps a second that `step` is made for.
    static let rate = 30.0
    /// Seconds without a new word before the line moves out.
    static let patience = 6.0
    /// Columns that are kept to the left of the badge before old words are let go.
    private static let kept = 160

    private var words: [String] = []
    /// The first word that is still lettered.
    private var first = 0
    private var strip: [UInt16] = []
    private var look = SubtitleLook()
    /// Columns at the end of the strip that have not come into view yet. Below zero the line is moving out.
    private var lag = 0.0
    private var quiet = 0

    /// The words that are lettered now.
    var text: String { words.dropFirst(first).joined(separator: " ") }

    /// True when nothing is in view and nothing is on its way.
    var isEmpty: Bool { strip.isEmpty || lag <= Double(-Badge.width) }

    mutating func clear() {
        words = []
        first = 0
        strip = []
        lag = 0
        quiet = 0
    }

    /// The caller dropped this many words from the start of what it hands to `hear`.
    mutating func dropped(_ count: Int) {
        first = max(first - count, 0)
        words = Array(words.dropFirst(count))
    }

    mutating func hear(_ transcript: String, look next: SubtitleLook) {
        let all = transcript.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard all != words || next != look else { return }
        let hadWords = words.count
        let before = strip.count
        let sameLook = next.font == look.font && next.capitals == look.capitals
        // A corrected word counts as speech too.
        if all != words || !sameLook { quiet = 0 }
        words = all
        look = next
        if first > all.count { first = 0 }
        if lag <= Double(-Badge.width) || strip.isEmpty {
            // The badge is dark: only what is new comes in, from the right.
            first = strip.isEmpty ? min(first, all.count) : min(hadWords, all.count)
            strip = letter()
            lag = Double(strip.count)
            return
        }
        strip = letter()
        if sameLook {
            // The start of the strip stays where it is; what was added, or taken back, is at its end.
            lag += Double(strip.count - before)
        }
        // Words that left the badge long ago are let go. The lag counts from the end, so nothing moves.
        while words.count - first > 6 && Double(strip.count) - max(lag, 0) > Double(Badge.width + 2 * Self.kept) {
            first += 3
            strip = letter()
        }
        lag = min(lag, Double(strip.count))
    }

    private func letter() -> [UInt16] {
        var x = TextSettings()
        let line = words.dropFirst(first).joined(separator: " ")
        x.text = look.capitals ? line.uppercased() : line
        x.font = look.font
        x.fit = .one
        x.move = .scroll
        x.inv = false
        guard !x.text.isEmpty else { return [] }
        return TextPlan.of(x).strip ?? []
    }

    /// Moves the line on by one step and returns what the badge shows.
    mutating func step() -> Frame {
        quiet += 1
        if lag > 0 {
            // A column or so a step, and faster the further the line is behind the voice.
            let pace = 0.25 * Double(min(max(look.speed, 1), 4)) * max(1, lag / 40)
            lag = max(lag - pace, 0)
        } else if Double(quiet) > Self.patience * Self.rate && lag > Double(-Badge.width) {
            lag = max(lag - 0.5, Double(-Badge.width))
        }
        var frame = Frame(repeating: 0, count: Badge.width)
        let start = strip.count - Int(lag.rounded(.up)) - Badge.width
        for i in 0..<Badge.width {
            let column = start + i
            if column >= 0 && column < strip.count { frame[i] = strip[column] & Badge.allRows }
        }
        if look.invert {
            for i in 0..<Badge.width { frame[i] ^= Badge.allRows }
        }
        return frame
    }
}
