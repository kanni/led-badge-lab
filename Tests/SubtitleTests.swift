import XCTest

final class SubtitleTests: XCTestCase {
    private func lit(_ frame: Frame) -> Int { Frames.litCount(frame) }

    /// The column of the rightmost lit LED, or -1.
    private func rightEdge(_ frame: Frame) -> Int { frame.lastIndex { $0 != 0 } ?? -1 }

    private func run(_ ticker: inout SubtitleTicker, steps: Int) -> Frame {
        var frame = Frame()
        for _ in 0..<steps { frame = ticker.step() }
        return frame
    }

    func testWordsComeInFromTheRight() {
        var ticker = SubtitleTicker()
        XCTAssertEqual(lit(ticker.step()), 0)
        ticker.hear("Hello", look: SubtitleLook())
        let early = run(&ticker, steps: 6)
        XCTAssertGreaterThan(lit(early), 0)
        XCTAssertNil(early.prefix(30).first { $0 != 0 })
        // Once it has caught up, the end of the word stands at the right edge and stays there.
        let settled = run(&ticker, steps: 120)
        XCTAssertGreaterThanOrEqual(rightEdge(settled), 42)
        XCTAssertEqual(ticker.step(), settled)
    }

    func testMoreWordsPushTheLineLeft() {
        var ticker = SubtitleTicker()
        ticker.hear("one", look: SubtitleLook())
        let one = run(&ticker, steps: 100)
        ticker.hear("one two three four", look: SubtitleLook())
        // Nothing jumps: the step after new words shows the old picture moved by a column at most.
        let next = ticker.step()
        XCTAssertTrue(next == one || Array(next.prefix(43)) == Array(one.suffix(43)))
        let later = run(&ticker, steps: 150)
        XCTAssertNotEqual(later, one)
        XCTAssertGreaterThanOrEqual(rightEdge(later), 42)
    }

    func testCorrectedEndKeepsTheStart() {
        var ticker = SubtitleTicker()
        ticker.hear("I scream", look: SubtitleLook())
        _ = run(&ticker, steps: 150)
        ticker.hear("ice cream", look: SubtitleLook())
        let fixed = run(&ticker, steps: 150)
        XCTAssertGreaterThan(lit(fixed), 0)
        XCTAssertEqual(ticker.text, "ice cream")
    }

    func testLongSpeechLetsOldWordsGo() {
        var ticker = SubtitleTicker()
        var said: [String] = []
        for n in 0..<300 {
            said.append("word\(n)")
            ticker.hear(said.joined(separator: " "), look: SubtitleLook())
            _ = run(&ticker, steps: 20)
        }
        XCTAssertLessThan(ticker.text.count, 600)
        XCTAssertTrue(ticker.text.hasSuffix("word299"))
        let end = run(&ticker, steps: 150)
        XCTAssertGreaterThanOrEqual(rightEdge(end), 42)

        // The caller forgets old words too.
        said.removeFirst(250)
        ticker.dropped(250)
        said.append("fresh")
        ticker.hear(said.joined(separator: " "), look: SubtitleLook())
        XCTAssertTrue(ticker.text.hasSuffix("word299 fresh"))
    }

    func testQuietLineMovesOutAndNewWordsStartFresh() {
        var ticker = SubtitleTicker()
        ticker.hear("old words", look: SubtitleLook())
        _ = run(&ticker, steps: 150)
        XCTAssertFalse(ticker.isEmpty)
        let gone = run(&ticker, steps: Int(SubtitleTicker.patience * SubtitleTicker.rate) + 200)
        XCTAssertEqual(lit(gone), 0)
        XCTAssertTrue(ticker.isEmpty)
        ticker.hear("old words new", look: SubtitleLook())
        XCTAssertEqual(ticker.text, "new")
        let early = run(&ticker, steps: 4)
        XCTAssertNil(early.prefix(30).first { $0 != 0 })
        XCTAssertGreaterThan(lit(run(&ticker, steps: 60)), 0)
    }

    func testLook() {
        var look = SubtitleLook()
        var ticker = SubtitleTicker()
        ticker.hear("abc", look: look)
        let plain = run(&ticker, steps: 150)
        look.invert = true
        ticker.hear("abc", look: look)
        XCTAssertEqual(ticker.step(), plain.map { $0 ^ Badge.allRows })
        look.invert = false
        look.capitals = true
        ticker.hear("abc", look: look)
        XCTAssertNotEqual(run(&ticker, steps: 150), plain)
        ticker.clear()
        XCTAssertEqual(lit(ticker.step()), 0)
    }
}
