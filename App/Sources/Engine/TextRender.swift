import Foundation

/// A text turned into LEDs, with what the user should know about it.
struct TextPlan {
    /// What the preview shows, one frame after the other.
    var frames: [Frame] = []
    /// For Scroll: the whole text as one long picture, which the badge moves by itself.
    var strip: [UInt16]?
    /// Characters that no glyph was found for.
    var missing = 0
    /// Rows of the letters that do not fit on the badge.
    var clippedRows = 0
    /// The text is wider than the badge, and this movement can not show the rest.
    var isTooWide = false
    /// The end of the text is left out because it takes too much room.
    var isCut = false

    // MARK: Making

    private static var recent: [(settings: TextSettings, limit: Int, plan: TextPlan)] = []
    private static let lock = NSLock()

    /// The plan for a text. The latest ones are kept, because the preview asks for them all the time.
    static func of(_ settings: TextSettings) -> TextPlan {
        // How long an animation may get follows from the badge, so a plan is only good for one limit.
        let limit = Badge.frameLimit()
        lock.lock()
        if let known = recent.first(where: { $0.settings == settings && $0.limit == limit }) {
            lock.unlock()
            return known.plan
        }
        lock.unlock()
        let plan = TextRender(settings).plan()
        lock.lock()
        recent.insert((settings, limit, plan), at: 0)
        if recent.count > 6 { recent.removeLast() }
        lock.unlock()
        return plan
    }
}

/// Sets a text in a pixel font.
struct TextRender {
    /// Columns that fit into one message next to the message that follows it, well below the badge's limit.
    static let maxColumns = 5600
    /// The row of the second line's capitals.
    private static let secondLine = 6

    private let x: TextSettings
    private let font: PixelFont
    private let fit: TextFit

    /// One line of letters. The columns use the bits of the font, twice as many for double height.
    private struct Line {
        var columns: [UInt32] = []
        var width: Int { columns.count }
        var ink: UInt32 { columns.reduce(0, |) }
    }

    init(_ settings: TextSettings) {
        x = settings
        font = settings.pixelFont
        fit = settings.usedFit
    }

    // MARK: Letters

    private func glyphs(for character: Character) -> [PixelGlyph]? {
        guard fit == .two else { return font.glyphs(for: character) }
        // Two lines leave no room for tails or for accents above capitals.
        let limit = UInt16(1) << UInt16(PixelFont.baseline + font.capHeight)
        var result: [PixelGlyph] = []
        for capital in String(character).uppercased() {
            guard let own = font.glyphs(for: capital) else { return nil }
            if own.contains(where: { $0.columns.contains { $0 >= limit } }),
               let low = PixelFont.named("fixed4").glyphs(for: capital) {
                result += low
            } else {
                result += own
            }
        }
        return result
    }

    private func line<S: Sequence>(_ text: S) -> Line where S.Element == Character {
        var dots: [Int: UInt32] = [:]
        var pen = 0
        for character in text {
            for glyph in glyphs(for: character) ?? [] {
                for (i, column) in glyph.columns.enumerated() where column != 0 {
                    dots[pen + glyph.left + i, default: 0] |= UInt32(column)
                }
                pen += glyph.advance + x.gap
            }
        }
        guard let first = dots.keys.min(), let last = dots.keys.max() else { return Line() }
        var line = Line()
        for i in first...last {
            var column = dots[i] ?? 0
            if fit == .tall { column = TextRender.doubled(column) }
            line.columns.append(column)
            if x.wide { line.columns.append(column) }
        }
        return line
    }

    private static func doubled(_ column: UInt32) -> UInt32 {
        var result: UInt32 = 0
        for bit in 0..<UInt32(16) where column >> bit & 1 != 0 { result |= 3 << (2 * bit) }
        return result
    }

    // MARK: Rows

    /// The bit that lands on row 0 of the badge when capitals start at `top`.
    private func topBit(capitalsAt top: Int) -> Int {
        let scale = fit == .tall ? 2 : 1
        return (PixelFont.baseline + font.capHeight) * scale - 1 + top
    }

    private static func column(_ bits: UInt32, topBit: Int) -> UInt16 {
        var result: UInt16 = 0
        for row in 0..<Badge.height {
            let bit = topBit - row
            if bit >= 0 && bit < 32 && bits >> UInt32(bit) & 1 != 0 { result |= 1 << UInt16(row) }
        }
        return result
    }

    /// Centres the capitals, then moves the text so that as much of it as possible shows.
    private func place(_ ink: UInt32) -> (topBit: Int, clipped: Int) {
        let height = font.capHeight * (fit == .tall ? 2 : 1)
        var top = topBit(capitalsAt: (Badge.height - height) / 2)
        guard ink != 0 else { return (top, 0) }
        let high = 31 - ink.leadingZeroBitCount, low = ink.trailingZeroBitCount
        let over = high - low + 1 - Badge.height
        if over > 0 {
            // Better to lose a row of a tail than of an accent.
            top = high - over / 2
            return (top, over)
        }
        top = min(max(top, high), low + Badge.height - 1)
        return (top, 0)
    }

    private func picture(_ line: Line, topBit: Int) -> [UInt16] {
        line.columns.map { TextRender.column($0, topBit: topBit) }
    }

    /// Two lines above each other, centred or starting together.
    private func stack(_ upper: Line, _ lower: Line, centred: Bool) -> [UInt16] {
        let width = max(upper.width, lower.width)
        var result = [UInt16](repeating: 0, count: width)
        let upperRows = Badge.allRows >> UInt16(Badge.height - TextRender.secondLine)
        let lowerRows = Badge.allRows & ~(upperRows >> 1)
        for (line, top, rows) in [(upper, 0, upperRows), (lower, TextRender.secondLine, lowerRows)] {
            let start = centred ? (width - line.width) / 2 : 0
            for (i, bits) in line.columns.enumerated() {
                result[start + i] |= TextRender.column(bits, topBit: topBit(capitalsAt: top)) & rows
            }
        }
        return result
    }

    // MARK: Text

    private var words: [String] {
        x.text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }

    /// The text on two lines: split where the user started a new line, or so that both are about as long.
    private func halves() -> (Line, Line) {
        let typed = x.text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if typed.count > 1 {
            return (line(typed[0]), line(typed.dropFirst().joined(separator: " ")))
        }
        let words = self.words
        var best = (line(words.joined(separator: " ")), Line())
        for i in words.indices.dropFirst() {
            let pair = (line(words[..<i].joined(separator: " ")), line(words[i...].joined(separator: " ")))
            if max(pair.0.width, pair.1.width) < max(best.0.width, best.1.width) { best = pair }
        }
        return best
    }

    /// The whole text as one picture.
    private func whole(centred: Bool) -> (picture: [UInt16], clipped: Int) {
        if fit == .two {
            let (upper, lower) = halves()
            if lower.width > 0 { return (stack(upper, lower, centred: centred), 0) }
            return (picture(upper, topBit: place(upper.ink).topBit), 0)
        }
        let all = line(words.joined(separator: " "))
        let spot = place(all.ink)
        return (picture(all, topBit: spot.topBit), spot.clipped)
    }

    /// The text in pieces that each fit on the badge: as many words as fit, and long words broken.
    private func pages() -> (pictures: [[UInt16]], clipped: Int) {
        var lines: [Line] = []
        var open = ""
        func fits(_ text: String) -> Bool { line(text).width <= Badge.width }
        for word in words {
            let longer = open.isEmpty ? word : open + " " + word
            if fits(longer) {
                open = longer
                continue
            }
            if !open.isEmpty { lines.append(line(open)) }
            open = ""
            for character in word {
                if !open.isEmpty && !fits(open + String(character)) {
                    lines.append(line(open))
                    open = ""
                }
                open.append(character)
            }
        }
        if !open.isEmpty { lines.append(line(open)) }
        lines.removeAll { $0.width == 0 }
        let spot = place(lines.reduce(0) { $0 | $1.ink })
        guard fit == .two else { return (lines.map { picture($0, topBit: spot.topBit) }, spot.clipped) }
        return (stride(from: 0, to: lines.count, by: 2).map { i in
            i + 1 < lines.count ? stack(lines[i], lines[i + 1], centred: true) : picture(lines[i], topBit: spot.topBit)
        }, 0)
    }

    // MARK: Movement

    private static let blank = Frame(repeating: 0, count: Badge.width)

    /// The part of a picture that shows when its first column is at `left`.
    private static func window(_ picture: [UInt16], left: Int) -> Frame {
        (0..<Badge.width).map { i in
            let from = i - left
            return from >= 0 && from < picture.count ? picture[from] : 0
        }
    }

    /// Centred, or from its start if it is too wide.
    private static func centred(_ picture: [UInt16]) -> Frame {
        window(picture, left: max(0, (Badge.width - picture.count) / 2))
    }

    /// Moves a picture down, or up if `rows` is negative.
    private static func shifted(_ column: UInt16, _ rows: Int) -> UInt16 {
        rows >= 0 ? (column << UInt16(rows)) & Badge.allRows : column >> UInt16(-rows)
    }

    func plan() -> TextPlan {
        var plan = TextPlan()
        plan.missing = x.text.filter { !$0.isWhitespace && glyphs(for: $0) == nil }.count
        switch x.move {
        case .scroll: scroll(&plan)
        case .words, .roll: turnPages(&plan)
        case .type: typewriter(&plan)
        case .still, .wave, .blink: inPlace(&plan)
        }
        if x.inv && x.move != .scroll {
            plan.frames = plan.frames.map { $0.map { $0 ^ Badge.allRows } }
        }
        return plan
    }

    private func scroll(_ plan: inout TextPlan) {
        var (strip, clipped) = whole(centred: false)
        plan.clippedRows = clipped
        if strip.count > TextRender.maxColumns - 2 {
            strip = Array(strip.prefix(TextRender.maxColumns - 2))
            plan.isCut = true
        }
        if strip.isEmpty { strip = [0] }
        if x.inv { strip = ([0] + strip + [0]).map { $0 ^ Badge.allRows } }
        plan.strip = strip
        plan.frames = (0..<strip.count + Badge.width).map { TextRender.window(strip, left: Badge.width - $0) }
    }

    private func turnPages(_ plan: inout TextPlan) {
        let (pictures, clipped) = pages()
        plan.clippedRows = clipped
        let limit = Badge.frameLimit()
        // With room to spare every page gets its full time, so a long text plays to its end.
        plan.isCut = pictures.count > limit
        let shown = pictures.prefix(limit).map(TextRender.centred)
        guard !shown.isEmpty else {
            plan.frames = [TextRender.blank]
            return
        }
        let rolls = x.move == .roll
        let each = min(rolls ? 16 : 8, limit / shown.count)
        let steps = rolls ? min(6, each / 2) : 0
        for (i, page) in shown.enumerated() {
            let before = shown[(i + shown.count - 1) % shown.count]
            // The pages are 12 rows apart, so that an empty row stays between them.
            for step in 0..<steps {
                let moved = (Badge.height + 1) * (step + 1) / (steps + 1)
                plan.frames.append((0..<Badge.width).map {
                    TextRender.shifted(before[$0], -moved) | TextRender.shifted(page[$0], Badge.height + 1 - moved)
                })
            }
            plan.frames += Array(repeating: page, count: each - steps)
        }
    }

    private func typewriter(_ plan: inout TextPlan) {
        let text = Array(words.joined(separator: " "))
        let all = line(text)
        let spot = place(all.ink)
        plan.clippedRows = spot.clipped
        guard all.width > 0 else {
            plan.frames = [TextRender.blank]
            return
        }
        let pause = 8, first = 1
        let steps = min(text.count, Badge.frameLimit() - pause - first)
        plan.frames = Array(repeating: TextRender.blank, count: first)
        for step in 1...steps {
            let typed = picture(line(text.prefix(text.count * step / steps)), topBit: spot.topBit)
            // The end of a long text stays in view, as in a text field.
            let left = all.width <= Badge.width ? (Badge.width - all.width) / 2 : min(0, Badge.width - typed.count)
            plan.frames.append(TextRender.window(typed, left: left))
        }
        plan.frames += Array(repeating: plan.frames[plan.frames.count - 1], count: pause)
    }

    private func inPlace(_ plan: inout TextPlan) {
        let (all, clipped) = whole(centred: true)
        plan.clippedRows = clipped
        plan.isTooWide = all.count > Badge.width
        let still = TextRender.centred(all)
        switch x.move {
        case .blink:
            plan.frames = Array(repeating: still, count: 5) + Array(repeating: TextRender.blank, count: 3)
        case .wave:
            let ink = all.reduce(0, |)
            let height = Badge.height - ink.trailingZeroBitCount - max(ink.leadingZeroBitCount - (16 - Badge.height), 0)
            let swing = max(1, Double((Badge.height - height) / 2))
            // Start from the middle, so that the letters have the same room above and below.
            let middle = ink == 0 ? 0 : (Badge.height - height) / 2 - ink.trailingZeroBitCount
            let count = 20
            plan.frames = (0..<count).map { n in
                (0..<Badge.width).map { i in
                    let angle = 2 * Double.pi * (Double(i) / Double(Badge.width / 2) - Double(n) / Double(count))
                    return TextRender.shifted(still[i], middle + Int((swing * sin(angle)).rounded()))
                }
            }
        default:
            plan.frames = [still]
        }
    }
}
