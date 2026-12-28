import Foundation

/// One letter: columns of dots. Bit 0 is four rows below the baseline, bit 4 is the row on it.
struct PixelGlyph {
    let advance: Int
    let left: Int
    let columns: [UInt16]
}

/// A pixel font made for a badge with 11 rows.
struct PixelFont {
    enum Group: String, CaseIterable {
        case tiny = "Tiny"
        case mono = "Monospaced"
        case proportional = "Proportional"
        case big = "Big"
    }

    /// The bit of the row on the baseline.
    static let baseline = 4

    let key: String
    let name: String
    let group: Group
    /// Rows from the baseline to the top of a capital.
    let capHeight: Int

    /// Letters 5 rows high leave room for a second line, or for twice the height.
    var isTiny: Bool { capHeight <= 5 }

    static let all: [PixelFont] = [
        PixelFont(key: "tiny", name: "Tiny", group: .tiny, capHeight: 5),
        PixelFont(key: "micro", name: "Micro", group: .tiny, capHeight: 5),
        PixelFont(key: "fixed4", name: "Fixed Tiny", group: .tiny, capHeight: 5),
        PixelFont(key: "caps", name: "Small Caps", group: .tiny, capHeight: 5),
        PixelFont(key: "fixed5", name: "Fixed Small", group: .mono, capHeight: 6),
        PixelFont(key: "fixed6", name: "Fixed", group: .mono, capHeight: 7),
        PixelFont(key: "dots", name: "Dots", group: .mono, capHeight: 6),
        PixelFont(key: "console", name: "Console", group: .mono, capHeight: 8),
        PixelFont(key: "arcade", name: "Arcade", group: .mono, capHeight: 7),
        PixelFont(key: "sans", name: "Sans", group: .proportional, capHeight: 6),
        PixelFont(key: "sansbold", name: "Sans Bold", group: .proportional, capHeight: 6),
        PixelFont(key: "serif", name: "Serif", group: .proportional, capHeight: 7),
        PixelFont(key: "serifbold", name: "Serif Bold", group: .proportional, capHeight: 7),
        PixelFont(key: "italic", name: "Italic", group: .proportional, capHeight: 7),
        PixelFont(key: "slab", name: "Slab", group: .big, capHeight: 8),
        PixelFont(key: "headline", name: "Headline", group: .big, capHeight: 8),
        PixelFont(key: "fixedbold", name: "Fixed Bold", group: .big, capHeight: 9),
        PixelFont(key: "poster", name: "Poster", group: .big, capHeight: 10)
    ]

    static let byKey: [String: PixelFont] = Dictionary(uniqueKeysWithValues: all.map { ($0.key, $0) })

    static func named(_ key: String) -> PixelFont { byKey[key] ?? all[0] }

    // MARK: Glyphs

    private static var tables: [String: [UInt32: PixelGlyph]] = [:]
    private static let lock = NSLock()

    /// The glyphs by Unicode number, read from `FontData` when the font is first used.
    var glyphs: [UInt32: PixelGlyph] {
        PixelFont.lock.lock()
        defer { PixelFont.lock.unlock() }
        if let known = PixelFont.tables[key] { return known }
        let table = PixelFont.parse(FontData.glyphs[key] ?? "")
        PixelFont.tables[key] = table
        return table
    }

    private static func parse(_ text: String) -> [UInt32: PixelGlyph] {
        var result: [UInt32: PixelGlyph] = [:]
        for part in text.split(separator: " ") {
            let fields = part.split(separator: ":", omittingEmptySubsequences: false)
            guard fields.count == 4, let code = UInt32(fields[0], radix: 16),
                  let advance = Int(fields[1]), let left = Int(fields[2]) else { continue }
            let digits = Array(fields[3].utf8)
            var columns: [UInt16] = []
            columns.reserveCapacity(digits.count / 4)
            for i in stride(from: 0, to: digits.count - 3, by: 4) {
                var column: UInt16 = 0
                for digit in digits[i..<i + 4] {
                    column = column << 4 | UInt16(digit < 58 ? digit - 48 : digit - 87)
                }
                columns.append(column)
            }
            result[code] = PixelGlyph(advance: advance, left: left, columns: columns)
        }
        return result
    }

    private static let replacements: [UInt32: String] = [
        0xA0: " ", 0x2009: " ", 0x202F: " ", 0x09: " ", 0xAD: "", 0x2010: "-", 0x2011: "-", 0x2012: "-", 0x2013: "-",
        0x2014: "-", 0x2212: "-", 0x2018: "'", 0x2019: "'", 0x201A: ",", 0x201C: "\"", 0x201D: "\"", 0x201E: "\"",
        0x2026: "...", 0x1E9E: "SS", 0x2122: "TM", 0x2022: "\u{B7}",
        // Letters whose stroke is not an accent, for the fonts that lack them.
        0x141: "L", 0x142: "l", 0x110: "D", 0x111: "d", 0x126: "H", 0x127: "h", 0x131: "i", 0xD8: "O", 0xF8: "o",
        0x152: "OE", 0x153: "oe", 0xC6: "AE", 0xE6: "ae"
    ]

    /// The glyphs for one character. Nil if neither this font nor the symbols have it.
    func glyphs(for character: Character) -> [PixelGlyph]? {
        guard let scalar = String(character).precomposedStringWithCanonicalMapping.unicodeScalars.first else { return nil }
        let table = glyphs
        if let glyph = table[scalar.value] { return [glyph] }
        if let text = PixelFont.replacements[scalar.value] {
            return text.unicodeScalars.compactMap { table[$0.value] }
        }
        if let symbol = PixelSymbols.glyph(for: scalar, small: isTiny) { return [symbol] }
        // A letter with an accent the font does not have: use the plain letter.
        if let base = String(character).decomposedStringWithCanonicalMapping.unicodeScalars.first,
           base != scalar, let glyph = table[base.value] {
            return [glyph]
        }
        return nil
    }
}

/// A few symbols that work with every font. Common emoji turn into them.
enum PixelSymbols {
    private static let characters: [(name: String, all: String)] = [
        ("heart", "♥❤♡💕💖💗💓💘💙💚💛🧡💜🖤🤍🤎💞💝🩷🩵🩶"),
        ("star", "★☆⭐🌟✨"),
        ("smile", "☺🙂😊😀😃😄😁😆😂🤣😍🥰😎"),
        ("note", "♪♫♬🎵🎶"),
        ("right", "→➡▶👉"),
        ("left", "←⬅◀👈"),
        ("up", "↑⬆▲👆"),
        ("down", "↓⬇▼👇"),
        ("check", "✓✔✅☑"),
        ("bolt", "⚡🌩")
    ]

    private static let names: [UInt32: String] = {
        var result: [UInt32: String] = [:]
        for item in characters {
            for scalar in item.all.unicodeScalars { result[scalar.value] = item.name }
        }
        return result
    }()

    private static let small: [String: PixelGlyph] = [
        "heart": art(".#.#. ##### ##### .###. ..#.."),
        "star": art("..#.. ##### .###. .###. #...#"),
        "smile": art(".#.#. .#.#. ..... #...# .###."),
        "note": art("..##. ..#.# ..#.. ###.. ##..."),
        "right": art("..#.. ...#. ##### ...#. ..#.."),
        "left": art("..#.. .#... ##### .#... ..#.."),
        "up": art("..#.. .###. #.#.# ..#.. ..#.."),
        "down": art("..#.. ..#.. #.#.# .###. ..#.."),
        "check": art("....# ...#. #.#.. .#... ....."),
        "bolt": art("..#. .#.. #### ..#. .#..")
    ]

    private static let large: [String: PixelGlyph] = [
        "heart": art(".##.##. ####### ####### ####### .#####. ..###.. ...#..."),
        "star": art("...#... ...#... ####### .#####. ..###.. .##.##. .#...#."),
        "smile": art(".#####. #.....# #.#.#.# #.....# #.###.# #.....# .#####."),
        "note": art("..#### ..#..# ..#..# ..#..# .##.## ###### ##.##."),
        "right": art("...#... ....#.. .....#. ####### .....#. ....#.. ...#..."),
        "left": art("...#... ..#.... .#..... ####### .#..... ..#.... ...#..."),
        "up": art("...#... ..###.. .#.#.#. #..#..# ...#... ...#... ...#..."),
        "down": art("...#... ...#... ...#... #..#..# .#.#.#. ..###.. ...#..."),
        "check": art("......# .....## #...##. ##.##.. .###... ..#.... ......."),
        "bolt": art("...##. ..##.. .##... ###### ...##. ..##.. .##...")
    ]

    static func glyph(for scalar: Unicode.Scalar, small isSmall: Bool) -> PixelGlyph? {
        guard let name = names[scalar.value] else { return nil }
        return (isSmall ? small : large)[name]
    }

    /// Reads rows from top to bottom. The last row stands on the baseline.
    private static func art(_ text: String) -> PixelGlyph {
        let rows = text.split(separator: " ").map(Array.init)
        let width = rows.map { $0.count }.max() ?? 0
        var columns = [UInt16](repeating: 0, count: width)
        for (y, row) in rows.enumerated() {
            for (x, dot) in row.enumerated() where dot == "#" {
                columns[x] |= 1 << UInt16(PixelFont.baseline + rows.count - 1 - y)
            }
        }
        return PixelGlyph(advance: width + 1, left: 0, columns: columns)
    }
}
