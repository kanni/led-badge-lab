import XCTest

final class TextTests: XCTestCase {
    private func settings(_ text: String, _ font: String = "tiny", _ move: TextMove = .still,
                          _ change: (inout TextSettings) -> Void = { _ in }) -> TextSettings {
        var x = TextSettings()
        x.text = text
        x.font = font
        x.move = move
        change(&x)
        return x
    }

    private func design(_ x: TextSettings) -> Design {
        var d = Presets.first
        d.kind = .text
        d.x = x
        return d
    }

    private func picture(_ frame: Frame) -> [String] {
        (0..<Badge.height).map { y in String(frame.map { $0 >> UInt16(y) & 1 != 0 ? "#" : "." }) }
    }

    private func rows(_ frame: Frame) -> UInt16 { frame.reduce(0, |) }

    func testEveryFontHasTheLettersItNeeds() {
        XCTAssertEqual(Set(PixelFont.all.map { $0.key }), Set(FontData.glyphs.keys))
        for font in PixelFont.all {
            for code in UInt32(33)...126 {
                XCTAssertNotNil(font.glyphs[code], "\(font.key) \(code)")
            }
            for character in "ÄÖÜäöüßéèñçåøŁžő€–’…♥⭐→" {
                XCTAssertFalse((font.glyphs(for: character) ?? []).isEmpty, "\(font.key) \(character)")
            }
            let capital = font.glyphs[UInt32(72)]!.columns.reduce(0, |)
            XCTAssertEqual(capital.trailingZeroBitCount, PixelFont.baseline, font.key)
            XCTAssertEqual(16 - capital.leadingZeroBitCount - PixelFont.baseline, font.capHeight, font.key)
            for text in ["Hamburg", "Quiz jyg", "ÄÖÜ"] {
                XCTAssertLessThanOrEqual(TextPlan.of(settings(text, font.key)).clippedRows, 1, "\(font.key) \(text)")
            }
        }
    }

    func testMonospacedFontsAre() {
        for font in PixelFont.all where font.group == .mono || font.key.hasPrefix("fixed") {
            XCTAssertEqual(Set((UInt32(33)...126).map { font.glyphs[$0]!.advance }).count, 1, font.key)
        }
    }

    func testTwoLinesFillTheBadge() {
        let plan = TextPlan.of(settings("led lab", "tiny") { $0.fit = .two })
        XCTAssertEqual(plan.frames.count, 1)
        let lines = picture(plan.frames[0])
        XCTAssertTrue(lines[0].contains("#"))
        XCTAssertFalse(lines[5].contains("#"), "an empty row between the lines")
        XCTAssertTrue(lines[10].contains("#"))
        // Accents stay, because capitals with accents exist in five rows.
        let accents = TextPlan.of(settings("ÄÖÜ\nÄÖÜ", "micro") { $0.fit = .two }).frames[0]
        XCTAssertNotEqual(accents, TextPlan.of(settings("AOU\nAOU", "micro") { $0.fit = .two }).frames[0])
        // A larger font has no room for two lines and ignores the setting.
        XCTAssertEqual(TextPlan.of(settings("led lab", "slab") { $0.fit = .two }).frames,
                       TextPlan.of(settings("led lab", "slab")).frames)
    }

    func testStretching() {
        let plain = TextPlan.of(settings("HI")).frames[0]
        let wide = TextPlan.of(settings("HI") { $0.wide = true }).frames[0]
        let tall = TextPlan.of(settings("HI") { $0.fit = .tall }).frames[0]
        XCTAssertEqual(Frames.litCount(wide), 2 * Frames.litCount(plain))
        XCTAssertEqual(Frames.litCount(tall), 2 * Frames.litCount(plain))
        XCTAssertEqual(rows(tall).nonzeroBitCount, 10)
    }

    func testScrollingIsLeftToTheBadge() throws {
        let d = design(settings("Hello", "tiny", .scroll))
        let frames = Frames.of(d)
        let messages = Export.messages(for: d, frames: frames)
        XCTAssertEqual(messages.map { $0.mode }, [0, 5])
        XCTAssertEqual(frames.count, messages[0].columns.count + Badge.width)
        XCTAssertEqual(rows(frames[0]), 0, "the text starts out of sight")
        XCTAssertEqual(Array(frames[Badge.width].prefix(messages[0].columns.count)), messages[0].columns)
        // One long picture has no gaps every 44 columns, unlike frames.
        XCTAssertEqual(Export.blocks(messages[0]).count, (messages[0].columns.count + 7) / 8)
        let bytes = try Export.encode(messages, year: 2026, month: 1, day: 1, hour: 0, minute: 0, second: 0)
        XCTAssertNil(BadgePacket.problem(with: bytes))
        XCTAssertEqual(bytes[8], UInt8((d.speed - 1) << 4), "mode 0 in the low half")
        XCTAssertTrue(Export.badgeMagicJSON(messages).contains("\"mode\":\"0x00\""))
    }

    func testTheLongestTextsStayBelowTheLimit() throws {
        for font in PixelFont.all {
            for move in TextMove.allCases {
                let d = design(settings(String(repeating: "W", count: 200), font.key, move) {
                    $0.wide = true
                    $0.gap = 4
                    $0.inv = true
                })
                let frames = Frames.of(d)
                XCTAssertFalse(frames.isEmpty)
                XCTAssertEqual(d.frameCount, frames.count)
                if move != .scroll { XCTAssertLessThanOrEqual(frames.count, Badge.maxFrames) }
                let bytes = try Export.encode(Export.messages(for: d, frames: frames))
                XCTAssertLessThanOrEqual(bytes.count, 8192, "\(font.key) \(move)")
            }
        }
    }

    func testEveryMovementTakesAnyText() {
        for text in ["", " \n ", "a", "a b", "👩‍🚀", "Two\nlines", "gypsy ÄÖÜ ♥"] {
            for font in ["tiny", "poster"] {
                for fit in TextFit.allCases {
                    for move in TextMove.allCases {
                        let d = design(settings(text, font, move) { $0.fit = fit })
                        for frame in Frames.of(d) {
                            XCTAssertEqual(frame.count, Badge.width)
                            XCTAssertEqual(rows(frame) & ~Badge.allRows, 0)
                        }
                        XCTAssertNoThrow(try Export.encode(Export.messages(for: d, frames: Frames.of(d))))
                    }
                }
            }
        }
    }

    func testWordsAreNeverTooWide() {
        let plan = TextPlan.of(settings("Hello extraordinarily-long-word there", "headline", .words))
        XCTAssertFalse(plan.isTooWide)
        XCTAssertGreaterThan(Set(plan.frames).count, 3)
        XCTAssertTrue(TextPlan.of(settings("Hello extraordinary", "headline", .still)).isTooWide)
    }

    func testWarnings() {
        func warning(_ x: TextSettings) -> String? {
            PreviewInfo.make(for: design(x), frames: [], loopEnd: nil).warning
        }
        XCTAssertNil(warning(settings("Hello")))
        XCTAssertEqual(warning(settings(" ")), "Type a text to show.")
        XCTAssertEqual(warning(settings("a🦄")), "This font lacks 1 character. It is left out.")
        XCTAssertNil(warning(settings("❤️ ⭐️")), "common emoji turn into symbols")
        XCTAssertNotNil(warning(settings("much too long to show at once")))
    }

    func testTextIsSavedAndCleaned() throws {
        let d = design(settings("Grüße\n♥", "micro", .roll) {
            $0.fit = .two
            $0.gap = 2
            $0.speed = 3
        })
        XCTAssertEqual(DesignFile.design(from: DesignFile.data(for: d)), d)
        // Designs without text are written as before there was any.
        XCTAssertNil((Fixtures.json(Presets.first) as? [String: Any])?["x"])
        let odd = DesignCleaner.clean(["kind": "text", "x": ["text": String(repeating: "a", count: 999), "font": "nope",
                                                             "move": 5, "gap": 99, "speed": 99]])
        XCTAssertEqual(odd.kind, .text)
        XCTAssertEqual(odd.x, TextSettings().with(text: String(repeating: "a", count: 200)))
    }

    func testStyles() {
        for preset in Presets.texts {
            XCTAssertTrue(DesignCleaner.clean(Fixtures.json(preset.design)).sameLook(as: preset.design), preset.name)
            var other = preset.design
            other.x.text = "Something else"
            XCTAssertEqual(Presets.matching(other)?.name, preset.name)
            XCTAssertNil(PreviewInfo.make(for: preset.design, frames: [], loopEnd: nil).warning, preset.name)
        }
        let start = design(settings("Hello", "tiny", .scroll))
        let random = Randomizer().surprise(start)
        XCTAssertEqual(random.x.text, "Hello")
        XCTAssertFalse(random.sameLook(as: start))
        XCTAssertEqual(random.g, start.g)
    }
}
