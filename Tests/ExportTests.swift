import XCTest

final class ExportTests: XCTestCase {
    private struct Case {
        let design: Design
        let frames: [Frame]
        let date: [Int]
        let bytes: [UInt8]
        let badgeMagic: String
        let code: String
        let seconds: String
    }

    /// The frames come from the web version's own copy code, so these tests do not depend on drawing.
    private func cases() -> [Case] {
        Fixtures.list("export").compactMap { item in
            guard let code = item["code"] as? String,
                  let json = Data(base64Encoded: String(code.dropFirst("BADGE1:".count))),
                  let object = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
                  let message = (object["m"] as? [[String: Any]])?.first,
                  let px = message["px"] as? [Int],
                  let bytes = Data(base64Encoded: item["bytes"] as? String ?? "") else {
                XCTFail("Bad export fixture")
                return nil
            }
            let columns = px.map { UInt16($0) }
            let frames = stride(from: 0, to: columns.count, by: Badge.width).map { Array(columns[$0..<$0 + Badge.width]) }
            return Case(design: DesignCleaner.clean(item["design"]), frames: frames, date: item["date"] as? [Int] ?? [],
                        bytes: [UInt8](bytes), badgeMagic: item["bm"] as? String ?? "", code: code,
                        seconds: item["secs"] as? String ?? "")
        }
    }

    func testBytesForTheBadgeAreIdentical() throws {
        let all = cases()
        XCTAssertEqual(all.count, 7)
        for c in all {
            let messages = Export.messages(for: c.design, frames: c.frames)
            XCTAssertEqual(messages.count, 2, "the animation and the still guard message")
            XCTAssertEqual(messages[1].mode, 5)
            XCTAssertEqual(messages[0].mode, c.design.isStill ? 4 : 5)
            let bytes = try Export.encode(messages, year: c.date[0], month: c.date[1], day: c.date[2],
                                          hour: c.date[3], minute: c.date[4], second: c.date[5])
            XCTAssertEqual(bytes, c.bytes, c.design.name)
            XCTAssertNil(BadgePacket.problem(with: bytes))
            XCTAssertLessThanOrEqual(bytes.count, 8192)
        }
    }

    func testBadgeMagicFileAndEditorCodeAreIdentical() {
        for c in cases() {
            XCTAssertEqual(Export.badgeMagicJSON(Export.messages(for: c.design, frames: c.frames)), c.badgeMagic, c.design.name)
            XCTAssertEqual(Export.editorCode(for: c.design, frames: c.frames), c.code, c.design.name)
            XCTAssertEqual(c.design.loopText, c.seconds, c.design.name)
        }
    }

    func testDrawnFramesGiveTheSameBytes() throws {
        // The whole way from a preset to the bytes, for presets whose frames match exactly.
        guard let c = cases().first else { return XCTFail("No cases") }
        let frames = Frames.of(c.design)
        let differing = zip(frames, c.frames).reduce(0) { $0 + Frames.difference($1.0, $1.1) }
        XCTAssertLessThanOrEqual(differing, 4)
        if differing == 0 {
            let bytes = try Export.encode(Export.messages(for: c.design, frames: frames), year: c.date[0], month: c.date[1],
                                          day: c.date[2], hour: c.date[3], minute: c.date[4], second: c.date[5])
            XCTAssertEqual(bytes, c.bytes)
        }
    }

    func testNothingOver8192BytesIsEverEncoded() {
        let frame = Frame(repeating: 2047, count: Badge.width)
        // 123 frames are 738 blocks, which is exactly the limit. One more frame is over it.
        let fits = [BadgeMessage(columns: Array(repeating: frame, count: 123).flatMap { $0 }, speed: 4, mode: 5)]
        let tooLarge = [BadgeMessage(columns: Array(repeating: frame, count: 124).flatMap { $0 }, speed: 4, mode: 5)]
        XCTAssertEqual(try? Export.encode(fits, year: 2026, month: 1, day: 1, hour: 0, minute: 0, second: 0).count, 8192)
        XCTAssertThrowsError(try Export.encode(tooLarge, year: 2026, month: 1, day: 1, hour: 0, minute: 0, second: 0)) { error in
            XCTAssertEqual((error as? ExportError)?.message, "This is too large for the badge. Use fewer frames.")
        }
        XCTAssertThrowsError(try Export.encode([], year: 2026, month: 1, day: 1, hour: 0, minute: 0, second: 0))
    }

    func testTheLargestDesignStaysFarBelowTheLimit() throws {
        var design = Presets.first
        design.g.N = Badge.maxFrames
        let bytes = try Export.encode(Export.messages(for: design, frames: Frames.of(design)))
        XCTAssertEqual(bytes.count, 2976)
    }

    func testFileNames() {
        XCTAssertEqual(Export.fileName("Vortex"), "Vortex.json")
        XCTAssertEqual(Export.fileName("  a/b:c*  "), "abc.json")
        XCTAssertEqual(Export.fileName("My DATA_file"), "My data file.json")
        XCTAssertEqual(Export.fileName("…"), "Function.json")
        XCTAssertEqual(Export.fileName("Grüße 2"), "Grüße 2.json")
    }
}
