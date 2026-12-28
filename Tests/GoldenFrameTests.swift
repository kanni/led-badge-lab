import XCTest

/// Compares every frame with the frames the web version made.
/// Sines and cosines can differ in their last digit between JavaScript and Swift, which can flip
/// an LED that sits exactly on a threshold. Anything more than a few such LEDs is a real difference.
final class GoldenFrameTests: XCTestCase {
    /// LEDs that may differ in one design, out of up to 19360. Formulas that cut numbers off to whole
    /// numbers, such as bxor on a turned pattern, are the ones that can flip an LED.
    private let allowedPerDesign = 8

    private struct Tally {
        var designs = 0
        var frames = 0
        var leds = 0
        var differing = 0
        var designsWithDifferences = 0
        var worst = 0
        var worstName = ""
    }

    private func compare(_ design: Design, with expected: [String], name: String, tally: inout Tally,
                         file: StaticString = #filePath, line: UInt = #line) {
        let frames = Frames.of(design)
        tally.designs += 1
        guard frames.count == expected.count else {
            XCTFail("\(name): \(frames.count) frames, expected \(expected.count)", file: file, line: line)
            return
        }
        var differing = 0
        var firstBad = -1
        for (i, frame) in frames.enumerated() {
            let d = Frames.difference(frame, Fixtures.frame(expected[i]))
            if d > 0 && firstBad < 0 { firstBad = i }
            differing += d
        }
        tally.frames += frames.count
        tally.leds += frames.count * Badge.width * Badge.height
        tally.differing += differing
        if differing > 0 { tally.designsWithDifferences += 1 }
        if differing > tally.worst {
            tally.worst = differing
            tally.worstName = name
        }
        if differing > allowedPerDesign {
            XCTFail("\(name): \(differing) LEDs differ, first in frame \(firstBad). Got \(Fixtures.hex(frames[firstBad])), expected \(expected[firstBad])",
                    file: file, line: line)
        }
    }

    private func report(_ title: String, _ t: Tally) {
        print("GOLDEN \(title): \(t.designs) designs, \(t.frames) frames, \(t.leds) LEDs, \(t.differing) differ in \(t.designsWithDifferences) designs, worst \(t.worst) (\(t.worstName))")
    }

    func testPatternPresets() {
        let expected = Fixtures.map("presets")["pattern"] as? [[String: Any]] ?? []
        XCTAssertEqual(expected.count, Presets.patterns.count)
        XCTAssertEqual(expected.count, 26)
        var tally = Tally()
        for (preset, item) in zip(Presets.patterns, expected) {
            let name = item["name"] as? String ?? ""
            XCTAssertEqual(preset.name, name)
            let stored = DesignCleaner.clean(item["design"])
            XCTAssertEqual(stored.ls, preset.design.ls, name)
            XCTAssertEqual(stored.g, preset.design.g, name)
            compare(preset.design, with: item["frames"] as? [String] ?? [], name: name, tally: &tally)
            // The frame at the very end of the loop decides whether the app warns about a jump.
            let last = FrameRenderer(preset.design).frame(at: 1)
            XCTAssertLessThanOrEqual(Frames.difference(last, Fixtures.frame(item["last"] as? String ?? "")), 2, name)
            XCTAssertEqual(Frames.share(Frames.of(preset.design)), item["share"] as? Double ?? -1, accuracy: 0.001, name)
        }
        report("pattern presets", tally)
    }

    func testSolidPresets() {
        let expected = Fixtures.map("presets")["solid"] as? [[String: Any]] ?? []
        XCTAssertEqual(expected.count, Presets.solids.count)
        XCTAssertEqual(expected.count, 23)
        var tally = Tally()
        for (preset, item) in zip(Presets.solids, expected) {
            let name = item["name"] as? String ?? ""
            XCTAssertEqual(preset.name, name)
            let stored = DesignCleaner.clean(item["design"])
            XCTAssertNil(Fixtures.difference(Fixtures.json(preset.design.o), Fixtures.json(stored.o)), name)
            // The web version shows a 3D preset over the pattern that is open, here the first one.
            let design = Presets.first.mixed(with: preset.design)
            compare(design, with: item["frames"] as? [String] ?? [], name: name, tally: &tally)
        }
        report("3D presets", tally)
    }

    func testManySettings() {
        let cases = Fixtures.list("cases")
        XCTAssertEqual(cases.count, 300)
        var patterns = Tally(), solids = Tally()
        for (i, item) in cases.enumerated() {
            let design = DesignCleaner.clean(item["design"])
            XCTAssertNil(Fixtures.difference(Fixtures.json(design), item["design"]), "case \(i) changed when it was read")
            let frames = item["frames"] as? [String] ?? []
            if design.isSolid {
                compare(design, with: frames, name: "3D case \(i) \(design.o.shape)", tally: &solids)
            } else {
                compare(design, with: frames, name: "pattern case \(i)", tally: &patterns)
            }
        }
        report("pattern settings", patterns)
        report("3D settings", solids)
    }
}
