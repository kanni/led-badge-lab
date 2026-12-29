import XCTest

final class DoomTests: XCTestCase {
    func testGreysFollowTheBrightnessOfAColour() {
        let pixels: [UInt32] = [0x000000, 0xFFFFFF, 0xFF0000, 0x00FF00, 0x0000FF, 0x808080]
        let image = DoomPicture.grey(pixels, width: 3, height: 2)
        XCTAssertEqual(image.pixels, [0, 255, 53, 182, 18, 128])
        XCTAssertTrue(DoomPicture.grey(pixels, width: 4, height: 2).isEmpty)
    }

    func testTheStripLiesInTheViewAboveTheStatusBar() {
        let part = LiveImage.window(width: DoomPicture.width, height: DoomPicture.height, look: DoomPicture.startLook)
        XCTAssertEqual(part.width, 320)
        XCTAssertEqual(part.height, 80)
        XCTAssertEqual(part.x, 0)
        XCTAssertEqual(part.y, 44, accuracy: 0.001)
    }

    func testAPictureBecomesShades() {
        // Dark on the left, bright on the right, as wide as the game draws.
        var pixels = [UInt32](repeating: 0, count: DoomPicture.width * DoomPicture.height)
        for y in 0..<DoomPicture.height {
            for x in 160..<DoomPicture.width { pixels[y * DoomPicture.width + x] = 0xFFFFFF }
        }
        var look = DoomPicture.startLook
        look.dither = false
        let shades = LiveImage.shades(DoomPicture.grey(pixels), look: look)
        XCTAssertEqual(shades.count, Shade.count)
        XCTAssertEqual(shades[5], 0)
        XCTAssertEqual(shades[43 * 11 + 5], 15)
    }

    /// A game file with these parts, each empty.
    private func wad(_ kind: String, _ names: [String]) -> [UInt8] {
        var bytes: [UInt8] = Array(kind.utf8) + LeanBadge.little(names.count, 4) + LeanBadge.little(12, 4)
        for name in names {
            bytes += LeanBadge.little(12, 4) + LeanBadge.little(0, 4)
            bytes += Array(name.utf8) + [UInt8](repeating: 0, count: 8 - name.utf8.count)
        }
        return bytes
    }

    private func problem(_ bytes: [UInt8], size: Int? = nil) -> String? {
        DoomFile.problem(head: Array(bytes.prefix(12)), size: size ?? bytes.count) { offset, length in
            offset + length <= bytes.count ? Array(bytes[offset..<(offset + length)]) : nil
        }
    }

    func testGameFiles() {
        XCTAssertNil(problem(wad("IWAD", ["PLAYPAL", "COLORMAP", "E1M1", "THINGS"])))
        XCTAssertNil(problem(wad("IWAD", ["PLAYPAL", "MAP01"])))
        // Freedoom calls itself an add-on and is a whole game all the same.
        XCTAssertNil(problem(wad("PWAD", ["playpal", "E1M1"])))
        XCTAssertEqual(problem(wad("PWAD", ["MAP01", "THINGS"])).map { $0.contains("add-on") }, true)
        XCTAssertEqual(problem(wad("IWAD", ["PLAYPAL", "TITLE"])).map { $0.contains("not one of Doom") }, true)
        XCTAssertEqual(problem(Array("PK\u{3}\u{4}0123456789".utf8)).map { $0.contains("not a Doom game file") }, true)
        XCTAssertEqual(problem([]).map { $0.contains("not a Doom game file") }, true)
        // Cut off in the middle of the list.
        let whole = wad("IWAD", ["PLAYPAL", "E1M1"])
        XCTAssertEqual(problem(Array(whole.dropLast(10))).map { $0.contains("damaged") }, true)
        // A part that lies outside the file.
        var wrong = whole
        wrong[12 + 4] = 200
        XCTAssertEqual(problem(wrong).map { $0.contains("damaged") }, true)
    }

    func testGameNames() {
        XCTAssertTrue(DoomFile.hasGameName("DOOM1.WAD"))
        XCTAssertTrue(DoomFile.hasGameName("freedoom1.wad"))
        XCTAssertFalse(DoomFile.hasGameName(".wad"))
        XCTAssertFalse(DoomFile.hasGameName("doom.zip"))
    }
}
