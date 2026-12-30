import XCTest

/// Designs of several layers: how they are mixed, timed, sent and saved.
final class CompositionTests: XCTestCase {
    override func tearDown() {
        Badge.firmware = .original
        super.tearDown()
    }

    // MARK: Designs to test with

    private func solid(_ name: String) -> Design {
        Presets.first.mixed(with: Presets.solids.first { $0.name == name }!.design)
    }

    /// A pattern that lights every LED, or none.
    private func flood(_ lit: Bool) -> Design {
        var design = Design()
        design.g.level = lit ? -1000 : 1000
        design.g.still = 1
        return design
    }

    private func text(_ words: String = "HI", _ move: TextMove = .still, blend: LayerBlend = .over) -> Design {
        var design = Design()
        design.kind = .text
        design.x.text = words
        design.x.font = "micro"
        design.x.move = move
        design.mix.blend = blend
        return design
    }

    private func film(_ composition: Composition) -> (frames: [Frame], shades: [Shades]?) {
        CompositionRenderer(composition).film() ?? ([], nil)
    }

    private let all = Frame(repeating: Badge.allRows, count: Badge.width)
    private let none = Frame(repeating: 0, count: Badge.width)

    private func isLit(_ frame: Frame, _ x: Int, _ y: Int) -> Bool {
        (frame[x] >> UInt16(y)) & 1 != 0
    }

    // MARK: One layer

    func testOneLayerIsItsDesign() throws {
        var scroll = text("Hello there", .scroll)
        scroll.mix = LayerMix(blend: .cut, dim: true, hidden: false)
        var still = Presets.patterns[3].design
        still.g.still = 1
        still.g.at = 0.3
        for design in [Presets.first, Presets.patterns[5].design, still, solid("Cube"), solid("Cube in plasma"), scroll, text()] {
            let composition = Composition(single: design)
            XCTAssertEqual(composition.layers, [design])
            XCTAssertTrue(composition.isSingle)
            XCTAssertEqual(composition.front, design)
            XCTAssertEqual(composition.name, design.name)
            XCTAssertEqual(composition.frameCount, design.frameCount)
            XCTAssertEqual(composition.speed, design.speed)
            XCTAssertEqual(composition.isStill, design.isStill)
            XCTAssertEqual(composition.isShaded, design.isShaded)
            XCTAssertEqual(composition.loopText, design.loopText)
            XCTAssertEqual(composition.phase(ofLayer: 0, at: 0.37), 0.37)
            let old = try XCTUnwrap(FrameRenderer(design).film())
            let new = film(composition)
            XCTAssertEqual(new.frames, old.frames, design.name)
            XCTAssertNil(new.shades)
            XCTAssertEqual(Frames.of(composition), old.frames)
            let renderer = CompositionRenderer(composition)
            XCTAssertEqual(renderer.frame(at: 0.4), FrameRenderer(design).frame(at: 0.4))
            XCTAssertEqual(renderer.film(count: 7)?.frames, FrameRenderer(design).film(count: 7)?.frames)

            let messages = Export.messages(for: composition, frames: old.frames)
            let expected = Export.messages(for: design, frames: old.frames)
            XCTAssertEqual(messages.map { $0.columns }, expected.map { $0.columns })
            XCTAssertEqual(messages.map { $0.mode }, expected.map { $0.mode })
            XCTAssertEqual(messages.map { $0.speed }, expected.map { $0.speed })
            XCTAssertEqual(messages.map { $0.isFrames }, expected.map { $0.isFrames })
            XCTAssertEqual(Export.editorCode(for: composition, frames: old.frames), Export.editorCode(for: design, frames: old.frames))
            XCTAssertEqual(PreviewInfo.make(for: composition, frames: old.frames, loopEnd: nil),
                           PreviewInfo.make(for: design, frames: old.frames, loopEnd: nil))
        }
        // A shaded design stays shaded.
        Badge.firmware = .lean
        var soft = Presets.first
        soft.g.soft = true
        var behind = solid("Gem in a vortex")
        behind.o.soft = true
        for design in [soft, behind] {
            let composition = Composition(single: design)
            XCTAssertTrue(composition.isShaded)
            XCTAssertEqual(composition.frameCount, design.frameCount)
            let old = try XCTUnwrap(FrameRenderer(design).film())
            let new = film(composition)
            XCTAssertEqual(new.frames, old.frames)
            XCTAssertEqual(new.shades, old.shades)
            XCTAssertNotNil(new.shades)
            XCTAssertEqual(try Export.container(for: composition, frames: new.frames, shades: new.shades),
                           try Export.container(for: design, frames: old.frames, shades: old.shades))
        }
    }

    // MARK: The pattern behind a 3D shape

    private var withBackdrops: [Design] {
        var mine = solid("Diamond")
        mine.ls = Presets.patterns[4].design.ls
        mine.g = Presets.patterns[4].design.g
        mine.o.bg = "mine"
        mine.o.bga = 20
        var still = solid("Cube in plasma")
        still.o.still = 1
        still.o.at = 0.35
        var long = solid("Gem in a vortex")
        long.o.N = 64
        return [solid("Cube in plasma"), solid("Gem in a vortex"), mine, still, long]
    }

    func testLiftingTheBackdropKeepsThePicture() throws {
        for design in withBackdrops {
            let lifted = Composition(lifting: design)
            XCTAssertEqual(lifted.layers.count, 2, design.name)
            XCTAssertEqual(lifted.layers[0].kind, .pattern)
            XCTAssertEqual(lifted.layers[0].name, design.o.bg == "mine" ? "" : design.o.bg)
            XCTAssertEqual(lifted.layers[0].mix, LayerMix())
            XCTAssertEqual(lifted.layers[1].kind, .solid)
            XCTAssertEqual(lifted.layers[1].o.bg, "")
            XCTAssertEqual(lifted.name, design.name)
            // Several layers that are all still are one frame.
            XCTAssertEqual(lifted.frameCount, design.isStill ? 1 : design.frameCount)
            XCTAssertEqual(lifted.speed, design.speed)
            XCTAssertEqual(lifted.isStill, design.isStill)
            XCTAssertFalse(lifted.isShaded)
            let old = try XCTUnwrap(FrameRenderer(design).film())
            let new = film(lifted)
            XCTAssertEqual(new.frames.count, design.isStill ? 1 : min(design.o.N, Badge.maxFrames))
            XCTAssertEqual(new.frames, old.frames, design.name)
            XCTAssertNil(new.shades)
            // Lifting again changes nothing.
            var again = lifted
            XCTAssertEqual(again.normalize(selected: 1), 1)
            XCTAssertEqual(again, lifted)
        }
        // A design without a pattern behind it stays one layer.
        XCTAssertEqual(Composition(lifting: solid("Cube")), Composition(single: solid("Cube")))
        XCTAssertEqual(Composition(lifting: Presets.first), Composition(single: Presets.first))
    }

    func testLiftingTheBackdropKeepsItsLevels() throws {
        Badge.firmware = .lean
        for var design in withBackdrops {
            let plain = Composition(lifting: design)
            XCTAssertFalse(plain.isShaded)
            XCTAssertEqual(film(plain).frames, FrameRenderer(design).film()?.frames, design.name)

            design.o.soft = true
            let lifted = Composition(lifting: design)
            XCTAssertEqual(lifted.layers[0].mix, LayerMix(blend: .over, dim: true, hidden: false))
            XCTAssertEqual(lifted.layers[0].g.soft, true)
            XCTAssertNil(lifted.layers[1].o.soft)
            XCTAssertTrue(lifted.isShaded)
            XCTAssertEqual(lifted.frameCount, design.isStill ? 1 : design.frameCount)
            let old = try XCTUnwrap(FrameRenderer(design).film())
            let new = film(lifted)
            XCTAssertNotNil(old.shades)
            XCTAssertEqual(new.shades, old.shades, design.name)
            XCTAssertEqual(new.frames, old.frames, design.name)
        }
    }

    // MARK: Mixing

    func testBlends() {
        let letters = Frames.of(text())[0]
        let lit = Frames.litCount(letters)
        XCTAssertGreaterThan(lit, 10)
        let edge = SolidRender.halo(letters)

        func mixed(_ back: Design, _ blend: LayerBlend) -> Frame {
            let frames = film(Composition(layers: [back, text(blend: blend)])).frames
            XCTAssertEqual(frames.count, 1)
            return frames.first ?? none
        }
        // On top of a lit badge the letters keep a dark edge, one LED wide.
        let over = mixed(flood(true), .over)
        for x in 0..<Badge.width {
            XCTAssertEqual(over[x], letters[x] | (Badge.allRows & ~edge[x]))
        }
        XCTAssertEqual(Frames.litCount(over), Badge.width * Badge.height - Frames.litCount(edge) + lit)
        XCTAssertGreaterThan(Frames.litCount(edge), lit * 2)
        var found = false
        for x in 1..<Badge.width - 1 {
            for y in 1..<Badge.height - 1 where isLit(letters, x, y) && !isLit(letters, x + 1, y) && !found {
                XCTAssertFalse(isLit(over, x + 1, y), "the LED next to a letter is dark")
                found = true
            }
        }
        XCTAssertTrue(found)
        XCTAssertEqual(mixed(flood(false), .over), letters)

        XCTAssertEqual(mixed(flood(true), .add), all)
        XCTAssertEqual(mixed(flood(false), .add), letters)

        XCTAssertEqual(mixed(flood(true), .cut), letters.map { ~$0 & Badge.allRows })
        XCTAssertEqual(mixed(flood(false), .cut), none)

        XCTAssertEqual(mixed(flood(true), .invert), letters.map { ~$0 & Badge.allRows })
        XCTAssertEqual(mixed(flood(false), .invert), letters)

        // The layer at the back is taken as it is.
        for blend in LayerBlend.allCases {
            var back = flood(true)
            back.mix.blend = blend
            XCTAssertEqual(mixed(back, .cut), letters.map { ~$0 & Badge.allRows }, blend.name)
        }
        // Dark letters on light cover everything behind them.
        var swapped = text()
        swapped.x.inv = true
        XCTAssertEqual(film(Composition(layers: [flood(true), swapped])).frames, [letters.map { ~$0 & Badge.allRows }])
        // Three layers: the cut out letters, then a shape on top with its own dark edge.
        var cube = solid("Cube")
        cube.o.still = 1
        let (on, mask) = SolidRender.raster(cube.o, cube.o.at)
        let clear = SolidRender.halo(zip(on, mask).map { $0 | $1 })
        let three = film(Composition(layers: [flood(true), text(blend: .cut), cube])).frames[0]
        for x in 0..<Badge.width {
            XCTAssertEqual(three[x], on[x] | (~letters[x] & Badge.allRows & ~clear[x]))
        }
    }

    func testNamesOfBlends() {
        XCTAssertEqual(LayerBlend.allCases.map { $0.name }, ["On Top", "Add", "Cut Out", "Invert"])
        XCTAssertEqual(LayerBlend.allCases.map { $0.title }, ["ON TOP", "ADD", "CUT", "INVERT"])
        XCTAssertEqual(LayerBlend.allCases.map { $0.rawValue }, ["over", "add", "cut", "invert"])
    }

    func testAMirroredOrSwappedShape() {
        var cube = solid("Tumble")
        cube.o.still = 1
        cube.o.at = 0.2
        cube.o.mir = true
        let alone = Frames.of(cube)[0]
        let onDark = film(Composition(layers: [flood(false), cube])).frames[0]
        XCTAssertEqual(onDark, alone)
        cube.o.inv = true
        // A swapped shape fills the badge, so it hides what is behind it.
        XCTAssertEqual(film(Composition(layers: [flood(true), cube])).frames[0], Frames.of(cube)[0])
    }

    // MARK: Time

    func testLayersShareOneLoop() {
        var pattern = Presets.patterns[2].design
        pattern.g.N = 40
        pattern.g.speed = 3
        var cube = solid("Cube")
        cube.o.N = 10
        cube.o.speed = 6
        cube.mix.blend = .add
        let composition = Composition(layers: [pattern, cube])
        XCTAssertEqual(composition.frameCount, 40)
        XCTAssertEqual(composition.repeats(ofLayer: 0), 1)
        XCTAssertEqual(composition.repeats(ofLayer: 1), 4)
        XCTAssertEqual(composition.phase(ofLayer: 0, at: 0.3), 0.3)
        XCTAssertEqual(composition.phase(ofLayer: 1, at: 0.3), 0.2, accuracy: 1e-9)
        XCTAssertEqual(composition.phase(ofLayer: 1, at: 0.75), 0)
        XCTAssertEqual(composition.phase(ofLayer: 7, at: 0.3), 0.3)
        XCTAssertEqual(composition.speed, 6, "the front layer that moves sets the pace")
        XCTAssertFalse(composition.isStill)
        XCTAssertEqual(composition.loopSeconds, 40 / Badge.framesPerSecond[5])

        let frames = film(composition).frames
        XCTAssertEqual(frames.count, 40)
        let back = FrameRenderer(pattern)
        for n in [0, 3, 10, 17, 39] {
            let t = Double(n) / 40
            let shape = SolidRender.raster(cube.o, composition.phase(ofLayer: 1, at: t)).on
            XCTAssertEqual(frames[n], zip(back.frame(at: t), shape).map { $0 | $1 }, "frame \(n)")
        }
        // The shape is the same every 10 frames.
        XCTAssertEqual(SolidRender.raster(cube.o, composition.phase(ofLayer: 1, at: 13.0 / 40)).on,
                       SolidRender.raster(cube.o, 0.3).on)
        // A first look with fewer frames is spread over the loop.
        let few = CompositionRenderer(composition).film(count: 8)?.frames
        XCTAssertEqual(few, stride(from: 0, to: 40, by: 5).map { frames[$0] })
        XCTAssertNil(CompositionRenderer(composition).film(isCancelled: { true }))

        // Counts that do not divide: the shorter layer plays a whole number of times all the same.
        cube.o.N = 15
        XCTAssertEqual(Composition(layers: [pattern, cube]).repeats(ofLayer: 1), 3)
        cube.o.N = 30
        XCTAssertEqual(Composition(layers: [pattern, cube]).repeats(ofLayer: 1), 1)
    }

    func testStillLayers() {
        var pattern = Presets.patterns[2].design
        pattern.g.still = 1
        pattern.g.at = 0.6
        pattern.g.speed = 2
        var cube = solid("Cube")
        cube.o.still = 1
        cube.o.at = 0.25
        cube.o.speed = 5
        var composition = Composition(layers: [pattern, cube, text(blend: .add)])
        XCTAssertTrue(composition.isStill)
        XCTAssertEqual(composition.frameCount, 1)
        XCTAssertEqual(composition.speed, text().speed, "nothing moves, so the front layer says it")
        XCTAssertEqual(composition.phase(ofLayer: 0, at: 0.1), 0.6)
        XCTAssertEqual(composition.phase(ofLayer: 1, at: 0.1), 0.25)
        let one = film(composition).frames
        XCTAssertEqual(one.count, 1)
        XCTAssertEqual(Export.messages(for: composition, frames: one).first?.mode, 4)
        XCTAssertTrue(PreviewInfo.make(for: composition, frames: one, loopEnd: nil).text.contains("still image"))

        // One layer that moves makes it a loop. The still ones stay at their moment.
        composition[1].o.still = 0
        composition[1].o.N = 12
        XCTAssertFalse(composition.isStill)
        XCTAssertEqual(composition.frameCount, 12)
        XCTAssertEqual(composition.speed, 5)
        XCTAssertEqual(composition.phase(ofLayer: 0, at: 0.9), 0.6)
        let frames = film(composition).frames
        XCTAssertEqual(frames.count, 12)
        XCTAssertGreaterThan(Set(frames).count, 6)
        let alone = film(Composition(layers: [composition[0], flood(false)])).frames
        XCTAssertEqual(alone, [FrameRenderer(pattern).frame(at: 0.6)])
        composition.setSpeed(7)
        XCTAssertEqual(composition.layers.map { $0.speed }, [7, 7, 7])
        XCTAssertEqual(composition.speed, 7)
    }

    func testTheLoopIsNoLongerThanTheBadgeTakes() {
        var pattern = Presets.first
        pattern.g.N = 2000
        let long = text("A text that takes far more than forty frames to pass", .scroll, blend: .add)
        var composition = Composition(layers: [pattern, long])
        XCTAssertGreaterThan(long.frameCount, 100)
        XCTAssertEqual(composition.frameCount, Badge.maxFrames)
        XCTAssertEqual(composition.repeats(ofLayer: 1), 1)
        let frames = film(composition).frames
        XCTAssertEqual(frames.count, 40)
        XCTAssertEqual(PreviewInfo.make(for: composition, frames: frames, loopEnd: nil).warning,
                       "The text is too long to move smoothly among layers. Shorten it.")
        // The text passes once, in larger steps.
        let own = Frames.of(long)
        let back = FrameRenderer(pattern)
        for n in [0, 13, 39] {
            let at = Int((Double(n) / 40 * Double(own.count) + 1e-6).rounded(.down))
            XCTAssertEqual(frames[n], zip(back.frame(at: Double(n) / 40), own[at]).map { $0 | $1 })
        }

        Badge.firmware = .lean
        XCTAssertEqual(composition.frameCount, LeanBadge.maxFrames(shaded: false))
        XCTAssertEqual(composition.frameCount, 1395)
        XCTAssertNil(PreviewInfo.make(for: composition, frames: [all], loopEnd: nil).warning)
        composition[0].mix.dim = true
        XCTAssertTrue(composition.isShaded)
        XCTAssertEqual(composition.frameCount, LeanBadge.maxFrames(shaded: true))
        XCTAssertEqual(composition.frameCount, 465)
        XCTAssertEqual(CompositionRenderer(composition).film(count: 3)?.shades?.count, 3)
    }

    // MARK: Hidden layers

    func testHiddenLayers() throws {
        var cube = solid("Cube")
        cube.mix.hidden = true
        let pattern = Presets.patterns[1].design
        var composition = Composition(layers: [pattern, cube])
        XCTAssertEqual(composition.visible, [pattern])
        XCTAssertEqual(composition.visibleIndices, [0])
        XCTAssertEqual(composition.only, pattern)
        XCTAssertEqual(composition.frameCount, pattern.frameCount)
        XCTAssertEqual(composition.speed, pattern.speed)
        XCTAssertEqual(film(composition).frames, Frames.of(pattern))
        XCTAssertEqual(PreviewInfo.make(for: composition, frames: [all], loopEnd: nil),
                       PreviewInfo.make(for: pattern, frames: [all], loopEnd: nil))
        // With every layer hidden the front one shows.
        composition[0].mix.hidden = true
        XCTAssertEqual(composition.visible, [cube])
        XCTAssertEqual(film(composition).frames, Frames.of(cube))
        // A hidden layer in the middle takes no part, and a hidden scrolling text does not set the length.
        var scroll = text("A long text that scrolls by", .scroll)
        scroll.mix.hidden = true
        let three = Composition(layers: [flood(true), scroll, text(blend: .cut)])
        XCTAssertTrue(three.isStill)
        XCTAssertEqual(film(three).frames, film(Composition(layers: [flood(true), text(blend: .cut)])).frames)
        // A scrolling text that is the only layer to show still scrolls on the badge itself.
        scroll.mix.hidden = false
        var back = flood(true)
        back.mix.hidden = true
        let alone = Composition(layers: [back, scroll])
        XCTAssertEqual(Export.messages(for: alone, frames: Frames.of(alone)).map { $0.mode }, [0, 5])
    }

    // MARK: Levels of brightness

    func testLevelsOnlyOnTheLeanFirmware() throws {
        var dim = text(blend: .add)
        dim.mix.dim = true
        var soft = Presets.patterns[0].design
        soft.g.soft = true
        soft.g.N = 6
        let letters = Frames.of(text())[0]

        let dimmed = Composition(layers: [flood(false), dim])
        let smooth = Composition(layers: [soft, text(blend: .invert)])
        XCTAssertFalse(dimmed.isShaded)
        XCTAssertFalse(smooth.isShaded)
        XCTAssertNil(film(dimmed).shades)
        XCTAssertEqual(film(dimmed).frames, [letters])
        let plain = film(smooth).frames

        Badge.firmware = .lean
        XCTAssertTrue(dimmed.isShaded)
        XCTAssertTrue(smooth.isShaded)
        XCTAssertFalse(Composition(layers: [flood(false), text()]).isShaded)
        var softShape = solid("Cube")
        softShape.o.soft = true
        XCTAssertFalse(Composition(layers: [flood(false), softShape]).isShaded, "only a pattern has levels of its own")

        // A dimmed layer is half as bright, which still counts as on.
        let half = film(dimmed)
        XCTAssertEqual(half.shades, [Shade.of(letters).map { $0 == 0 ? 0 : 8 }])
        XCTAssertEqual(half.frames, [letters])
        XCTAssertNotNil(try Export.container(for: dimmed, frames: half.frames, shades: half.shades))

        // Swapping behind the letters works on the levels.
        let got = film(smooth)
        XCTAssertEqual(got.frames.count, 6)
        let levels = try XCTUnwrap(got.shades)
        let signal = PatternSignal(layers: soft.ls, settings: soft.g)
        for n in 0..<6 {
            let behind = PatternRender.shades(signal, soft.g, at: Double(n) / 6)
            for x in 0..<Badge.width {
                for y in 0..<Badge.height {
                    let i = x * Badge.height + y
                    XCTAssertEqual(levels[n][i], isLit(letters, x, y) ? Shade.full - behind[i] : behind[i])
                }
            }
            XCTAssertEqual(got.frames[n], Shade.frame(levels[n]))
        }
        XCTAssertEqual(got.frames.count, plain.count)

        // With levels: on top takes the layer's level, blanks its edge and keeps the rest.
        var dimPattern = soft
        dimPattern.mix.dim = true
        let top = film(Composition(layers: [dimPattern, text()]))
        let edge = SolidRender.halo(letters)
        let first = try XCTUnwrap(top.shades?.first)
        let behind = PatternRender.shades(signal, soft.g, at: 0)
        for x in 0..<Badge.width {
            for y in 0..<Badge.height {
                let i = x * Badge.height + y
                let expected: UInt8 = isLit(letters, x, y) ? Shade.full : isLit(edge, x, y) ? 0 : (behind[i] + 1) / 2
                XCTAssertEqual(first[i], expected)
            }
        }
        // Add takes the brighter one, and cut switches off.
        var added = film(Composition(layers: [soft, text(blend: .add)])).shades?.first ?? []
        XCTAssertEqual(added, zip(behind, Shade.of(letters)).map { max($0, $1) })
        added = film(Composition(layers: [soft, text(blend: .cut)])).shades?.first ?? []
        XCTAssertEqual(added, zip(behind, Shade.of(letters)).map { $1 > 0 ? 0 : $0 })
    }

    // MARK: Sending

    func testSendingOneLayerAndSeveral() throws {
        let scroll = text("Hello", .scroll)
        let single = Composition(single: scroll)
        let strip = try XCTUnwrap(TextPlan.of(scroll.x).strip)
        var messages = Export.messages(for: single, frames: Frames.of(single))
        XCTAssertEqual(messages.map { $0.mode }, [0, 5])
        XCTAssertEqual(messages[0].columns, strip)
        XCTAssertFalse(messages[0].isFrames)

        // With a pattern behind it the text is part of an animation.
        var pattern = Presets.first
        pattern.g.speed = 2
        let both = Composition(layers: [pattern, scroll])
        let frames = Frames.of(both)
        messages = Export.messages(for: both, frames: frames)
        XCTAssertEqual(messages.map { $0.mode }, [5, 5])
        XCTAssertTrue(messages[0].isFrames)
        XCTAssertEqual(messages[0].columns, frames.flatMap { $0 })
        XCTAssertEqual(messages[0].speed, scroll.x.speed)
        let bytes = try Export.encode(messages, year: 2026, month: 1, day: 1, hour: 0, minute: 0, second: 0)
        XCTAssertNil(BadgePacket.problem(with: bytes))
        XCTAssertEqual(bytes[8], UInt8((scroll.x.speed - 1) << 4 | 5))
        let code = Export.editorCode(for: both, frames: frames)
        XCTAssertTrue(code.hasPrefix("BADGE1:"))
        let json = String(decoding: Data(base64Encoded: String(code.dropFirst(7))) ?? Data(), as: UTF8.self)
        XCTAssertTrue(json.contains("\"mode\":5,\"speed\":\(scroll.x.speed),"), json)

        Badge.firmware = .lean
        let lean = film(both)
        let container = try XCTUnwrap(try Export.container(for: both, frames: lean.frames, shades: lean.shades))
        XCTAssertNil(LeanBadge.problem(with: container))
        XCTAssertEqual(Array(container[12..<16]), LeanBadge.little(lean.frames.count, 2) + LeanBadge.little(LeanBadge.frameTime(speed: scroll.x.speed), 2))
    }

    func testTheLineUnderThePreview() {
        var composition = Composition(layers: [Presets.first, text()])
        let frames = film(composition).frames
        var info = PreviewInfo.make(for: composition, frames: frames, loopEnd: nil)
        let percent = Int(JS.round(Frames.share(frames) * 100))
        XCTAssertEqual(info.litPercent, percent)
        XCTAssertNil(info.warning)
        XCTAssertEqual(info.text, "HI · 2 layers · \(composition.loopText) s loop · \(percent)% lit")
        composition.name = "Sign"
        XCTAssertEqual(composition.title, "Sign")
        XCTAssertEqual(composition.front.name, "HI")
        info = PreviewInfo.make(for: composition, frames: frames, loopEnd: nil)
        XCTAssertTrue(info.text.hasPrefix("Sign · 2 layers · "))

        // A text layer's own warning comes first.
        composition[1].x.text = " "
        XCTAssertEqual(PreviewInfo.make(for: composition, frames: [none], loopEnd: nil).warning, "Type a text to show.")
        composition = Composition(layers: [flood(false), solid("Cube")])
        XCTAssertEqual(PreviewInfo.make(for: composition, frames: [none], loopEnd: nil).warning,
                       "Almost dark. Make a layer larger or brighter.")
        var unnamed = Composition(layers: [flood(false), flood(true)])
        XCTAssertEqual(unnamed.name, "")
        XCTAssertEqual(PreviewInfo.make(for: unnamed, frames: [all], loopEnd: nil).text, "My design · 2 layers · still image · 100% lit")
        unnamed.title = "Both"
        XCTAssertEqual(unnamed.name, "Both")
    }

    // MARK: Editing

    func testTheStackKeepsOneToFourLayers() {
        XCTAssertEqual(Composition.maxLayers, 4)
        XCTAssertEqual(Composition(layers: []).layers, [Design()])
        let six = (0..<6).map { n -> Design in
            var design = Design()
            design.g.n = "L\(n)"
            return design
        }
        var composition = Composition(layers: six, title: "Six")
        XCTAssertEqual(composition.layers.map { $0.name }, ["L0", "L1", "L2", "L3"])
        XCTAssertEqual(composition.name, "Six")
        XCTAssertFalse(composition.canAdd)
        XCTAssertNil(composition.insert(Design(), above: 0))
        XCTAssertNil(composition.duplicate(at: 1))
        XCTAssertEqual(composition.layers.count, 4)

        composition.remove(at: 9)
        composition.remove(at: -1)
        XCTAssertEqual(composition.layers.count, 4)
        composition.remove(at: 1)
        XCTAssertEqual(composition.layers.map { $0.name }, ["L0", "L2", "L3"])
        XCTAssertTrue(composition.canAdd)
        XCTAssertEqual(composition.duplicate(at: 0), 1)
        XCTAssertEqual(composition.layers.map { $0.name }, ["L0", "L0", "L2", "L3"])
        composition.remove(at: 0)

        composition.move(from: 0, by: 1)
        XCTAssertEqual(composition.layers.map { $0.name }, ["L2", "L0", "L3"])
        composition.move(from: 0, by: 9)
        XCTAssertEqual(composition.layers.map { $0.name }, ["L0", "L3", "L2"])
        composition.move(from: 2, by: -1)
        XCTAssertEqual(composition.layers.map { $0.name }, ["L0", "L2", "L3"])
        composition.move(from: 0, by: -3)
        composition.move(from: 5, by: 1)
        XCTAssertEqual(composition.layers.map { $0.name }, ["L0", "L2", "L3"])

        // Subscripts outside the stack read the front layer and write nothing.
        XCTAssertEqual(composition[7].name, "L3")
        composition[7] = Design()
        composition[-1] = Design()
        XCTAssertEqual(composition.layers.map { $0.name }, ["L0", "L2", "L3"])
        composition[1].g.n = "Middle"
        XCTAssertEqual(composition.layers.map { $0.name }, ["L0", "Middle", "L3"])
        XCTAssertEqual(composition.front.name, "L3")

        for _ in 0..<5 { composition.remove(at: 0) }
        XCTAssertEqual(composition.layers.map { $0.name }, ["L3"])
        XCTAssertTrue(composition.isSingle)
        composition.name = "Alone"
        XCTAssertEqual(composition.layers[0].g.n, "Alone", "one layer is named by its design")
        XCTAssertEqual(composition.insert(text(), above: -5), 0)
        XCTAssertEqual(composition.insert(solid("Cube"), above: 99), 2)
        XCTAssertEqual(composition.layers.map { $0.kind }, [.text, .pattern, .solid])
        XCTAssertEqual(composition.insert(flood(true), above: 0), 1)
        XCTAssertEqual(composition.layers.count, 4)
    }

    func testLiftingInsideAStack() {
        let plasma = solid("Cube in plasma")
        // With room, the pattern goes right behind its shape, and the selection follows its layer.
        var composition = Composition(layers: [flood(false), plasma, text()])
        XCTAssertEqual(composition.normalize(selected: 2), 3)
        XCTAssertEqual(composition.layers.map { $0.kind }, [.pattern, .pattern, .solid, .text])
        XCTAssertEqual(composition.layers[1].name, "Deep plasma")
        XCTAssertEqual(composition.layers[2].o.bg, "")
        XCTAssertEqual(composition.layers[1], Composition(lifting: plasma).layers[0])

        composition = Composition(layers: [flood(false), plasma, text()])
        XCTAssertEqual(composition.normalize(selected: 1), 2, "the shape stays selected")
        composition = Composition(layers: [flood(false), plasma, text()])
        XCTAssertEqual(composition.normalize(selected: 0), 0)

        // At the limit the pattern behind the shape is dropped.
        var soft = plasma
        soft.o.soft = true
        composition = Composition(layers: [flood(false), text(), soft, text()])
        XCTAssertEqual(composition.normalize(selected: 3), 3)
        XCTAssertEqual(composition.layers.count, 4)
        XCTAssertEqual(composition.layers[2].o.bg, "")
        XCTAssertNil(composition.layers[2].o.soft)
        XCTAssertEqual(composition.layers.map { $0.kind }, [.pattern, .text, .solid, .text])

        // Room for one of two: the one further back is lifted.
        composition = Composition(layers: [plasma, text(), solid("Gem in a vortex")])
        XCTAssertEqual(composition.normalize(selected: 2), 3)
        XCTAssertEqual(composition.layers.map { $0.kind }, [.pattern, .solid, .text, .solid])
        XCTAssertFalse(composition.layers.contains { !$0.o.bg.isEmpty })

        // Inside a stack that was not lifted, the pattern behind a shape is not drawn.
        var cube = plasma
        cube.o.bg = ""
        XCTAssertEqual(film(Composition(layers: [flood(false), plasma])).frames, film(Composition(layers: [flood(false), cube])).frames)
    }

    func testTheSameLook() {
        var a = Composition(layers: [Presets.first, text()], title: "A")
        var b = Composition(layers: [Presets.first, text()], title: "B")
        b[0].name = "Other"
        XCTAssertTrue(a.sameLook(as: b))
        b[1].mix.blend = .add
        XCTAssertFalse(a.sameLook(as: b))
        XCTAssertTrue(a[1].sameLook(as: b[1]), "a design alone looks the same however it is mixed")
        a[1].mix.blend = .add
        XCTAssertTrue(a.sameLook(as: b))
        XCTAssertFalse(a.sameLook(as: Composition(single: Presets.first)))
        a[0].g.level += 0.1
        XCTAssertFalse(a.sameLook(as: b))
        // Mixing in another design keeps how the layer is mixed.
        var layer = text(blend: .invert)
        layer.mix.dim = true
        XCTAssertEqual(layer.mixed(with: Presets.solids[0].design).mix, layer.mix)
    }

    func testStarters() {
        XCTAssertEqual(Composition.starter(.pattern), Presets.first)
        XCTAssertEqual(Composition.starter(.solid), Presets.first.mixed(with: Presets.solids[0].design))
        var text = Presets.first
        text.kind = .text
        XCTAssertEqual(Composition.starter(.text), text)
    }

    // MARK: Files

    func testMixingIsSavedAndCleaned() {
        // A design that mixes the usual way is written as before.
        XCTAssertNil((Fixtures.json(Presets.first) as? [String: Any])?["m"])
        var design = text(blend: .invert)
        design.mix.dim = true
        let stored = Fixtures.json(design) as? [String: Any]
        let mix = stored?["m"] as? [String: Any]
        XCTAssertEqual(mix?["blend"] as? String, "invert")
        XCTAssertEqual(mix?["dim"] as? Bool, true)
        XCTAssertEqual(mix?["hidden"] as? Bool, false)
        XCTAssertEqual(DesignCleaner.clean(stored), design)
        design.mix = LayerMix(blend: .cut, dim: false, hidden: true)
        XCTAssertEqual(DesignCleaner.clean(Fixtures.json(design)), design)

        XCTAssertEqual(DesignCleaner.clean(["m": ["blend": "nope", "dim": 1, "hidden": "yes"]]).mix, LayerMix())
        XCTAssertEqual(DesignCleaner.clean(["m": "add"]).mix, LayerMix())
        XCTAssertEqual(DesignCleaner.clean(["m": ["blend": "add"]]).mix, LayerMix(blend: .add, dim: false, hidden: false))
    }

    /// The app's file as it was written before there were layers.
    private struct OldFile: Encodable {
        struct Kept: Encodable {
            let id: String
            let design: Design
        }

        let version: Int
        let design: Design
        let kept: [Kept]
        let careful: Bool
        let hasSent: Bool
        let hasTurned: Bool
        let ledTint: String
        let firmware: String
    }

    func testOneLayerIsSavedAsBefore() throws {
        var state = AppState()
        state.design = solid("Cube in plasma")
        state.kept = [KeptDesign(design: Presets.patterns[8].design), KeptDesign(art: Composition(single: text("Hello", .scroll)))]
        state.careful = true
        XCTAssertTrue(state.art.isSingle)
        let data = try Store.data(for: state)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let old = try encoder.encode(OldFile(version: 1, design: state.design,
                                             kept: state.kept.map { OldFile.Kept(id: $0.id.uuidString, design: $0.design) },
                                             careful: true, hasSent: false, hasTurned: false, ledTint: "yellow", firmware: "original"))
        XCTAssertEqual(data, old)
        let written = String(decoding: data, as: UTF8.self)
        for key in ["\"layers\"", "\"selected\"", "\"title\"", "\"disabledModes\"", "\"m\""] {
            XCTAssertFalse(written.contains(key), key)
        }
        XCTAssertEqual(DesignFile.data(for: Composition(single: state.design)), DesignFile.data(for: state.design))

        // Read again, the shape with a pattern behind it is two layers, and the shape is the one to edit.
        let loaded = try XCTUnwrap(Store.state(from: data))
        XCTAssertEqual(loaded.art, Composition(lifting: state.design))
        XCTAssertEqual(loaded.art.layers.count, 2)
        XCTAssertEqual(loaded.selected, 1)
        XCTAssertEqual(loaded.design.kind, .solid)
        XCTAssertEqual(loaded.kept, state.kept)
        XCTAssertEqual(film(loaded.art).frames, Frames.of(state.design))
    }

    func testSeveralLayersAreSavedAndLoaded() throws {
        var state = AppState()
        var top = text("Hi there", .wave, blend: .invert)
        top.mix.dim = true
        var hidden = solid("Diamond")
        hidden.mix.hidden = true
        state.art = Composition(layers: [Presets.patterns[6].design, hidden, top], title: "Sign")
        state.selected = 1
        var kept = Composition(lifting: solid("Gem in a vortex"))
        kept.title = "Gem"
        var mixed = Presets.first
        mixed.mix.blend = .add
        state.kept = [KeptDesign(art: kept), KeptDesign(design: Presets.first), KeptDesign(art: Composition(single: mixed))]
        state.disabledModes = ["live", "doom", "something new"]
        XCTAssertEqual(state.design, hidden)
        state.design.o.size = 2
        XCTAssertEqual(state.art[1].o.size, 2)

        let data = try Store.data(for: state)
        let loaded = try XCTUnwrap(Store.state(from: data))
        XCTAssertEqual(loaded, state)
        XCTAssertEqual(loaded.art.title, "Sign")
        XCTAssertEqual(loaded.kept[0].name, "Gem")
        XCTAssertEqual(loaded.kept[2].art.front.mix.blend, .add)
        XCTAssertEqual(try Store.data(for: loaded), data)

        let root = try XCTUnwrap(MiniJSON.parse(data) as? [String: Any])
        XCTAssertEqual((root["layers"] as? [Any])?.count, 3)
        XCTAssertEqual(root["selected"] as? Int, 1)
        XCTAssertEqual(root["title"] as? String, "Sign")
        XCTAssertEqual(root["disabledModes"] as? [String], ["doom", "live", "something new"])
        // The version before layers reads the layer that was being edited.
        XCTAssertEqual(DesignCleaner.clean(root["design"]), state.design)
        let entries = root["kept"] as? [[String: Any]] ?? []
        XCTAssertEqual(entries.map { ($0["layers"] as? [Any])?.count ?? 0 }, [2, 0, 1])
        XCTAssertEqual(DesignCleaner.clean(entries[0]["design"]), kept.front)

        // A selection outside the stack is read as the nearest layer.
        state.selected = 9
        XCTAssertEqual(state.selectedLayer, 2)
        XCTAssertEqual(state.design, state.art.front)
        XCTAssertEqual(try XCTUnwrap(Store.state(from: try Store.data(for: state))).selected, 2)
        state.selected = -4
        XCTAssertEqual(state.design, state.art[0])
    }

    func testOddLayersInAFile() throws {
        let cube = String(decoding: try JSONEncoder().encode(solid("Cube in plasma")), as: UTF8.self)
        // Too many layers, things that are no layers, and a shape that still has its pattern behind it.
        let text = "{\"version\":1,\"design\":{},\"layers\":[5,{\"kind\":\"text\",\"m\":{\"blend\":\"cut\"}},\(cube),{},{},{},{}],"
            + "\"selected\":2,\"title\":7,\"disabledModes\":[\"live\",3,\"\",\"\(String(repeating: "x", count: 33))\",\"live\"],"
            + "\"kept\":[{\"design\":{},\"layers\":[]},{\"design\":{\"kind\":\"3d\"},\"layers\":\"none\"}]}"
        let state = try XCTUnwrap(Store.state(from: Data(text.utf8)))
        XCTAssertEqual(state.art.layers.map { $0.kind }, [.text, .solid, .pattern, .pattern])
        XCTAssertEqual(state.art.layers[0].mix.blend, .cut)
        XCTAssertEqual(state.art.layers[1].o.bg, "", "no room to lift the pattern, so it is dropped")
        XCTAssertEqual(state.art.title, "")
        XCTAssertEqual(state.selected, 2)
        XCTAssertEqual(state.disabledModes, ["live"])
        XCTAssertEqual(state.kept.map { $0.art.layers.count }, [1, 1])
        XCTAssertEqual(state.kept[1].design.kind, .solid)

        let many = (0..<40).map { "\"mode\($0)\"" }.joined(separator: ",")
        let full = try XCTUnwrap(Store.state(from: Data("{\"version\":1,\"design\":{},\"disabledModes\":[\(many)]}".utf8)))
        XCTAssertEqual(full.disabledModes.count, 32)
        XCTAssertEqual(full.art, Composition(single: DesignCleaner.clean(nil)))
        XCTAssertEqual(full.selected, 0)

        // Three layers with room: the pattern is lifted and the selection follows.
        let room = "{\"version\":1,\"design\":{},\"layers\":[\(cube),{\"kind\":\"text\"}],\"selected\":1}"
        let lifted = try XCTUnwrap(Store.state(from: Data(room.utf8)))
        XCTAssertEqual(lifted.art.layers.map { $0.kind }, [.pattern, .solid, .text])
        XCTAssertEqual(lifted.selected, 2)
    }

    func testDesignFilesWithLayers() throws {
        var top = text(blend: .add)
        top.x.n = "Top"
        let composition = Composition(layers: [Presets.patterns[3].design, top], title: "Two")
        let data = DesignFile.data(for: composition)
        XCTAssertEqual(DesignFile.composition(from: data), composition)
        XCTAssertEqual(DesignFile.design(from: data), top, "the version before layers reads the front layer")

        // A file with one design, as before: a shape with a pattern behind it becomes two layers.
        let plasma = solid("Cube in plasma")
        let old = DesignFile.data(for: plasma)
        XCTAssertEqual(DesignFile.composition(from: old), Composition(lifting: plasma))
        XCTAssertEqual(DesignFile.design(from: old), plasma)
        XCTAssertEqual(DesignFile.composition(from: DesignFile.data(for: Presets.first)), Composition(single: Presets.first))
        XCTAssertNotNil(DesignFile.composition(from: Data("{\"kind\":\"pattern\",\"ls\":[]}".utf8)))
        XCTAssertNil(DesignFile.composition(from: Data("{\"messages\":[]}".utf8)))
        XCTAssertNil(DesignFile.composition(from: Data("{\"design\":{},\"layers\":[{}]}".utf8)))
        XCTAssertNil(DesignFile.composition(from: Data("nonsense".utf8)))
    }

    func testTakingOverTheWebVersionLiftsTheBackdrop() throws {
        let plasma = solid("Cube in plasma")
        let stored = String(decoding: try JSONEncoder().encode(plasma), as: UTF8.self)
        let state = try XCTUnwrap(LegacyImport.state(main: "{\"S\":\(stored),\"favs\":[\(stored)]}", pace: nil, ui: nil))
        XCTAssertEqual(state.art, Composition(lifting: plasma))
        XCTAssertEqual(state.selected, 1)
        XCTAssertEqual(state.design.kind, .solid)
        XCTAssertEqual(state.kept.map { $0.art }, [Composition(lifting: plasma)])
        XCTAssertEqual(state.kept[0].name, "Cube in plasma")
    }

    // MARK: Speed

    func testSpeed() {
        var wave = text("Wavy", .wave, blend: .invert)
        wave.mix.dim = true
        var pattern = Presets.pattern(named: "Deep plasma")!.design
        pattern.g.N = 200
        pattern.g.soft = true
        let composition = Composition(layers: [pattern, Presets.patterns[0].design, solid("Cube"), wave])
        for firmware in Firmware.allCases {
            Badge.firmware = firmware
            let start = Date()
            let got = film(composition)
            XCTAssertEqual(got.frames.count, firmware == .lean ? 200 : 40)
            let each = Date().timeIntervalSince(start) * 1000 / Double(got.frames.count)
            print("GOLDEN layers, unoptimised, \(firmware.rawValue): 4 layers, \(got.frames.count) frames, \(String(format: "%.2f", each)) ms a frame")
        }
    }
}
