import XCTest

/// The upload and the live mode of the lean firmware, against the examples in its PROTOCOL.md.
final class LeanBadgeTests: XCTestCase {
    override func tearDown() {
        Badge.firmware = .original
        super.tearDown()
    }

    func testChecksum() {
        XCTAssertEqual(LeanBadge.crc32(Array("123456789".utf8)), 0xCBF4_3926)
    }

    /// The worked example: the leftmost column, then the rightmost, half a second each.
    func testWorkedExample() throws {
        var first = Frame(repeating: 0, count: Badge.width), second = first
        first[0] = 0x7FF
        second[43] = 0x7FF
        let container = try XCTUnwrap(LeanBadge.container([BadgeClip(frames: [first, second], milliseconds: 500)]))
        XCTAssertEqual(container.count, 196)
        XCTAssertEqual(Array(container[0..<20]),
                       [0x4C, 0x42, 0x41, 0x31, 1, 1, 0, 0, 0x14, 0, 0, 0, 2, 0, 0xF4, 1, 1, 1, 0, 0])
        XCTAssertEqual(Array(container[20..<24]), [0xFF, 0x07, 0, 0])
        XCTAssertEqual(Array(container[194..<196]), [0xFF, 0x07])
        XCTAssertEqual(LeanBadge.crc32(container), 0xFB62_1FBF)
        XCTAssertNil(LeanBadge.problem(with: container))
        XCTAssertEqual(LeanBadge.begin(container), [0x11, 0xC4, 0, 0, 0, 0xBF, 0x1F, 0x62, 0xFB])

        let writes = LeanBadge.dataWrites(container, largestWrite: 93)
        XCTAssertEqual(writes.count, 3)
        XCTAssertEqual(Array(writes[0].prefix(5)), [0x12, 0, 0, 0, 0])
        XCTAssertEqual(Array(writes[1].prefix(5)), [0x12, 0x58, 0, 0, 0])
        XCTAssertEqual(Array(writes[2].prefix(5)), [0x12, 0xB0, 0, 0, 0])
        XCTAssertEqual(writes.map { $0.count }, [93, 93, 25])
        XCTAssertEqual(writes.flatMap { $0.dropFirst(5) }, container)
    }

    func testFrameWithLevels() {
        var shades = Shade.dark
        shades[0] = 1                         // column 0, row 0
        shades[1] = 15                        // column 0, row 1
        shades[10] = 7                        // column 0, row 10
        shades[43 * 11 + 2] = 9               // column 43, row 2
        let bytes = LeanBadge.bytes(shades)
        XCTAssertEqual(bytes.count, 264)
        XCTAssertEqual(bytes[0], 0xF1)
        XCTAssertEqual(bytes[5], 0x07)
        XCTAssertEqual(bytes[43 * 6 + 1], 0x09)
        XCTAssertEqual(bytes.filter { $0 != 0 }.count, 3)
    }

    func testClipsStartAtMultiplesOfFour() throws {
        let plain = BadgeClip(frames: [Frame(repeating: 1, count: 44)], milliseconds: 27)
        let soft = BadgeClip(shades: [Shade.dark, Shade.dark], milliseconds: 40, plays: 3)
        let container = try XCTUnwrap(LeanBadge.container([plain, soft, plain]))
        // 8 + 3 x 12 = 44 bytes of head, which already is a multiple of 4.
        XCTAssertEqual(container.count, 44 + 88 + 2 * 264 + 88)
        XCTAssertEqual(Array(container[8..<12]), [44, 0, 0, 0])
        XCTAssertEqual(Array(container[20..<32]), [132, 0, 0, 0, 2, 0, 40, 0, 4, 3, 0, 0])
        XCTAssertEqual(Array(container[32..<36]), LeanBadge.little(132 + 528, 4))
        XCTAssertNil(LeanBadge.problem(with: container))
        XCTAssertNotNil(LeanBadge.problem(with: Array(container.dropLast())))
        XCTAssertNil(LeanBadge.container([]))
        XCTAssertNil(LeanBadge.container([BadgeClip()]))
    }

    func testRoom() {
        XCTAssertEqual(LeanBadge.maxFrames(shaded: false), 1395)
        XCTAssertEqual(LeanBadge.maxFrames(shaded: true), 465)
        XCTAssertEqual(Badge.frameLimit(), 40)
        Badge.firmware = .lean
        XCTAssertEqual(Badge.frameLimit(), 1395)
        XCTAssertEqual(Badge.frameLimit(shaded: true), 465)
    }

    func testAbilities() throws {
        let answer: [UInt8] = [0x10, 0, 1, 0x10, 0x5D, 0, 0xF0, 0xDF, 1, 0] + Array("c92d0e5.".utf8)
        let abilities = try XCTUnwrap(BadgeAbilities(answer: answer))
        XCTAssertEqual(abilities.largestWrite, 93)
        XCTAssertEqual(abilities.room, 122_864)
        XCTAssertEqual(abilities.levels, 16)
        XCTAssertEqual(abilities.build, "c92d0e5.")
        XCTAssertNil(BadgeAbilities(answer: [0xFF]))
        XCTAssertNil(BadgeAbilities(answer: [0x10, 1]))
        XCTAssertNil(BadgeAbilities(answer: []))
    }

    func testLiveWrites() {
        var shades = Shade.dark
        shades[5] = 15
        // On and off fits one write.
        let plain = LeanBadge.liveWrites(shades, largestWrite: 93)
        XCTAssertEqual(plain.count, 1)
        XCTAssertEqual(plain[0].count, 89)
        XCTAssertEqual(plain[0][0], 3)
        XCTAssertEqual(Array(plain[0][1..<3]), [0x20, 0])

        shades[6] = 4
        let soft = LeanBadge.liveWrites(shades, largestWrite: 93)
        XCTAssertEqual(soft.map { $0.count }, [92, 92, 86])
        XCTAssertEqual(soft.map { Array($0.prefix(2)) }, [[4, 0], [4, 15], [4, 30]])
        XCTAssertEqual(soft.flatMap { $0.dropFirst(2) }, LeanBadge.bytes(shades))

        // The 20 bytes of an old phone: 3 columns a write, and on and off no longer fits one.
        let small = LeanBadge.liveWrites(Shade.dark, largestWrite: 20)
        XCTAssertEqual(small.count, 15)
        XCTAssertEqual(small.last?.count, 2 + 2 * 6)
    }

    func testOnAndOffAsLevels() {
        var frame = Frame(repeating: 0, count: Badge.width)
        frame[3] = 0b101
        let shades = Shade.of(frame)
        XCTAssertEqual(shades[3 * 11], 15)
        XCTAssertEqual(shades[3 * 11 + 1], 0)
        XCTAssertEqual(shades[3 * 11 + 2], 15)
        XCTAssertTrue(Shade.isPlain(shades))
        XCTAssertEqual(Shade.frame(shades), frame)
        XCTAssertEqual(Shade.screen[0], 0)
        XCTAssertEqual(Shade.screen[15], 1)
    }

    // MARK: Designs

    func testOriginalBadgeKeepsItsLimits() {
        var design = Presets.first
        design.kind = .pattern
        design.g.N = 300
        design.g.soft = true
        XCTAssertEqual(design.frameCount, 40)
        XCTAssertFalse(design.isShaded)
        XCTAssertNil(FrameRenderer(design).film()?.shades)
    }

    func testLongAndShadedPatterns() throws {
        Badge.firmware = .lean
        var design = Presets.first
        design.kind = .pattern
        design.g.still = 0
        design.g.N = 300
        XCTAssertEqual(design.frameCount, 300)
        let plain = try XCTUnwrap(FrameRenderer(design).film())
        XCTAssertEqual(plain.frames.count, 300)
        XCTAssertNil(plain.shades)
        let bytes = try XCTUnwrap(try Export.container(for: design, frames: plain.frames, shades: nil))
        XCTAssertEqual(bytes.count, 20 + 300 * 88)
        XCTAssertEqual(Array(bytes[12..<16]), LeanBadge.little(300, 2) + LeanBadge.little(LeanBadge.frameTime(speed: design.speed), 2))

        design.g.soft = true
        design.g.N = 2000
        XCTAssertTrue(design.isShaded)
        XCTAssertEqual(design.frameCount, 465)
        let draft = try XCTUnwrap(FrameRenderer(design).film(count: 24))
        XCTAssertEqual(draft.frames.count, 24)
        let soft = try XCTUnwrap(FrameRenderer(design).film())
        let shades = try XCTUnwrap(soft.shades)
        XCTAssertEqual(shades.count, 465)
        XCTAssertTrue(shades.allSatisfy { $0.count == Shade.count && ($0.max() ?? 0) <= 15 })
        // Soft edges: there is more than off and fully on.
        XCTAssertTrue(shades[0].contains { $0 > 0 && $0 < 15 })
        XCTAssertEqual(soft.frames[7], Shade.frame(shades[7]))
        let softBytes = try XCTUnwrap(try Export.container(for: design, frames: soft.frames, shades: shades))
        XCTAssertEqual(softBytes.count, 20 + 465 * 264)
        XCTAssertLessThanOrEqual(softBytes.count, LeanBadge.room)
        XCTAssertEqual(softBytes[16], 4)
    }

    func testSoftFlagSurvivesAFile() throws {
        var design = Presets.first
        design.kind = .pattern
        design.g.soft = true
        design.g.N = 900
        let read = try XCTUnwrap(DesignFile.design(from: DesignFile.data(for: design)))
        XCTAssertEqual(read.g.soft, true)
        XCTAssertEqual(read.g.N, 900)
        // Without the flag the file is what it always was.
        design.g.soft = nil
        let text = String(decoding: DesignFile.data(for: design), as: UTF8.self)
        XCTAssertFalse(text.contains("soft"))
    }

    func testLongTextPlaysToItsEnd() {
        var x = TextSettings()
        x.text = String(repeating: "word ", count: 30)
        x.move = .type
        XCTAssertLessThanOrEqual(TextPlan.of(x).frames.count, 40)
        Badge.firmware = .lean
        // One step for each character, a dark frame before and a pause after.
        XCTAssertEqual(TextPlan.of(x).frames.count, 1 + 149 + 8)
    }

    func testStillAndTooLong() throws {
        Badge.firmware = .lean
        var design = Presets.first
        design.kind = .pattern
        design.g.still = 1
        let film = try XCTUnwrap(FrameRenderer(design).film())
        XCTAssertEqual(film.frames.count, 1)
        let bytes = try XCTUnwrap(try Export.container(for: design, frames: film.frames, shades: nil))
        XCTAssertEqual(bytes.count, 20 + 88)
        let many = [Frame](repeating: film.frames[0], count: 1396)
        XCTAssertNil(try Export.container(for: design, frames: many, shades: nil))
    }

    func testFirmwareIsRemembered() throws {
        var state = AppState()
        state.firmware = .lean
        let read = try XCTUnwrap(Store.state(from: try Store.data(for: state)))
        XCTAssertEqual(read.firmware, .lean)
        // A file from before there was a choice means the original firmware.
        let old = "{\"version\":1,\"design\":{\"kind\":\"pattern\"}}"
        XCTAssertEqual(Store.state(from: Data(old.utf8))?.firmware, .original)
    }

    func testSoftBackdropKeepsTheShapeBrightest() throws {
        Badge.firmware = .lean
        var design = Presets.first.mixed(with: Presets.solids[0].design)
        design.o.bg = "mine"
        design.o.soft = true
        design.o.inv = false
        XCTAssertTrue(design.isShaded)
        let renderer = FrameRenderer(design)
        let shades = renderer.shades(at: 0.2)
        let shape = SolidRender.raster(design.o, 0.2).on
        for x in 0..<Badge.width {
            for y in 0..<Badge.height {
                let level = shades[x * Badge.height + y]
                if (shape[x] >> UInt16(y)) & 1 != 0 && !design.o.mir {
                    XCTAssertEqual(level, 15)
                } else if !design.o.mir {
                    XCTAssertLessThanOrEqual(level, 8)
                }
            }
        }
        design.o.bg = ""
        XCTAssertFalse(design.isShaded)
    }

    // MARK: The camera

    private func ramp(width: Int, height: Int) -> GreyImage {
        var pixels = [UInt8](repeating: 0, count: width * height)
        for y in 0..<height {
            for x in 0..<width { pixels[y * width + x] = UInt8(x * 255 / (width - 1)) }
        }
        return GreyImage(width: width, height: height, pixels: pixels)
    }

    func testWindowHasTheShapeOfTheBadge() {
        var look = LiveLook()
        let whole = LiveImage.window(width: 480, height: 640, look: look)
        XCTAssertEqual(whole, LiveImage.Window(x: 0, y: 260, width: 480, height: 120))
        look.zoom = 2
        look.panX = 1
        look.panY = -1
        XCTAssertEqual(LiveImage.window(width: 480, height: 640, look: look),
                       LiveImage.Window(x: 240, y: 0, width: 240, height: 60))
        // A very wide picture is limited by its height.
        XCTAssertEqual(LiveImage.window(width: 1000, height: 100, look: LiveLook()).width, 400)
    }

    func testRampBecomesLevels() {
        var look = LiveLook()
        look.auto = false
        look.dither = false
        let image = ramp(width: 440, height: 330)
        let shades = LiveImage.shades(image, look: look)
        let row = (0..<44).map { shades[$0 * 11 + 5] }
        XCTAssertEqual(row, row.sorted())
        XCTAssertEqual(row.first, 0)
        XCTAssertEqual(row.last, 15)
        XCTAssertGreaterThanOrEqual(Set(row).count, 14)
        // Every row of a column is the same.
        XCTAssertTrue((0..<44).allSatisfy { x in Set(shades[(x * 11)..<(x * 11 + 11)]).count == 1 })

        look.mirror = true
        XCTAssertEqual((0..<44).map { LiveImage.shades(image, look: look)[$0 * 11 + 5] }, row.reversed())
        look.mirror = false
        look.invert = true
        XCTAssertEqual(LiveImage.shades(image, look: look)[5], 15)

        look.invert = false
        look.levels = 2
        XCTAssertTrue(Shade.isPlain(LiveImage.shades(image, look: look)))
        look.levels = 4
        look.dither = true
        XCTAssertTrue(Set(LiveImage.shades(image, look: look)).isSubset(of: [0, 5, 10, 15]))
    }

    func testAutoSpreadsADullPicture() {
        var image = ramp(width: 440, height: 110)
        image.pixels = image.pixels.map { 100 + $0 / 5 }
        var look = LiveLook()
        look.dither = false
        look.auto = false
        XCTAssertLessThan(Set(LiveImage.shades(image, look: look)).count, 6)
        look.auto = true
        let spread = LiveImage.shades(image, look: look)
        XCTAssertEqual(spread.min(), 0)
        XCTAssertEqual(spread.max(), 15)
        XCTAssertTrue(LiveImage.shades(GreyImage(), look: look).allSatisfy { $0 == 0 })
    }
}
