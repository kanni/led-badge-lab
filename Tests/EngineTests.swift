import XCTest

final class EngineTests: XCTestCase {
    // MARK: Numbers

    func testHashUsesThe32BitOverflowOfTheWebVersion() {
        let numbers = Fixtures.map("numbers")
        let rows = numbers["hash"] as? [[Double]] ?? []
        XCTAssertGreaterThan(rows.count, 50)
        for row in rows {
            XCTAssertEqual(JS.hash(row[0], row[1], row[2]), row[3], "hash(\(row[0]), \(row[1]), \(row[2]))")
        }
    }

    func testNoiseAndCells() {
        let rows = Fixtures.map("numbers")["noise"] as? [[Double]] ?? []
        XCTAssertEqual(rows.count, 40)
        for row in rows {
            XCTAssertEqual(JS.noise(row[0], row[1], row[2], row[3]), row[4], accuracy: 1e-12)
            XCTAssertEqual(JS.cells(row[0], row[1], row[2]), row[5], accuracy: 1e-12)
        }
    }

    func testRounding() {
        let rows = Fixtures.map("numbers")["fixed"] as? [[Double]] ?? []
        XCTAssertEqual(rows.count, 20)
        for row in rows {
            XCTAssertEqual(JS.fixed(row[0], 2), row[1], "\(row[0]) to 2 places")
            XCTAssertEqual(JS.fixed(row[0], 3), row[2], "\(row[0]) to 3 places")
            XCTAssertEqual(JS.fixed(row[0], 1), row[3], "\(row[0]) to 1 place")
            XCTAssertEqual(JS.round(row[0]), row[4], "round \(row[0])")
        }
    }

    // MARK: Formulas

    func testFormulasGiveTheSameValuesAndMessages() {
        let cases = Fixtures.list("formulas")
        let envs = (Fixtures.load("formulaEnvs") as? [[String: Double]] ?? []).map { env in
            Formula.variables.map { env[$0] ?? 0 }
        }
        XCTAssertEqual(envs.count, 6)
        XCTAssertGreaterThan(cases.count, 150)
        var errors = 0, values = 0
        for item in cases {
            let source = item["src"] as? String ?? ""
            let shown = String(source.prefix(60))
            do {
                let formula = try Formula.compile(source)
                guard let expected = item["values"] as? [Double] else {
                    XCTFail("\"\(shown)\" compiled, expected: \(item["error"] ?? "")")
                    continue
                }
                for (env, want) in zip(envs, expected) {
                    let got = env.withUnsafeBufferPointer { formula($0.baseAddress!) }
                    XCTAssertEqual(got, want, accuracy: 1e-9 * Swift.max(1, abs(want)), "\"\(shown)\"")
                    values += 1
                }
            } catch let error as FormulaError {
                XCTAssertEqual(error.message, item["error"] as? String, "\"\(shown)\"")
                errors += 1
            } catch {
                XCTFail("Unexpected error for \"\(shown)\"")
            }
        }
        print("GOLDEN formulas: \(cases.count) formulas, \(values) values and \(errors) messages checked")
    }

    func testEveryFunctionIsListed() {
        XCTAssertEqual(Set(FormulaFunctions.names), Set(FormulaFunctions.table.keys))
        // 34 functions of the web version, and wav, which reads the curve of the design.
        XCTAssertEqual(FormulaFunctions.names.count, 35)
        XCTAssertEqual(FormulaFunctions.table.filter { $0.value.readsCurve }.map { $0.key }, ["wav"])
        for function in LayerFunction.all {
            XCTAssertNil(Formula.problem(in: function.source), function.key)
            XCTAssertEqual(function.sliders.count, 4)
        }
    }

    // MARK: Editing rules

    func testNaturalSizes() {
        let expected = Fixtures.map("edits")["natural"] as? [String: Double] ?? [:]
        XCTAssertEqual(expected.count, Solid.all.count)
        for solid in Solid.all {
            XCTAssertEqual(Editing.naturalSize(of: solid.key), expected[solid.key] ?? -1, accuracy: 0.101, solid.key)
        }
        let exact = Solid.all.filter { abs(Editing.naturalSize(of: $0.key) - (expected[$0.key] ?? -1)) < 1e-9 }.count
        print("GOLDEN natural sizes: \(exact) of \(Solid.all.count) exactly equal")
        XCTAssertGreaterThanOrEqual(exact, Solid.all.count - 2)
    }

    func testAmountFindsTheSameLevel() {
        let rows = Fixtures.map("edits")["tuned"] as? [[Any]] ?? []
        XCTAssertEqual(rows.count, 78)
        var exact = 0
        for row in rows {
            guard let name = row[0] as? String, let want = row[1] as? Double, let expected = row[2] as? Double,
                  let preset = Presets.pattern(named: name) else {
                XCTFail("Bad row")
                continue
            }
            let got = PatternRender.tuned(layers: preset.design.ls, settings: preset.design.g, want: want)
            XCTAssertEqual(got, expected, accuracy: 0.0101, "\(name) at \(want)")
            if got == expected { exact += 1 }
        }
        print("GOLDEN amount: \(exact) of \(rows.count) levels exactly equal")
    }

    private func solid(_ raw: Any?) -> SolidSettings {
        DesignCleaner.clean(["kind": "3d", "o": raw ?? [:]]).o
    }

    func testChoosingAShapeOrMotion() {
        let edits = Fixtures.map("edits")
        let shapes = edits["shape"] as? [[String: Any]] ?? []
        let motions = edits["motion"] as? [[String: Any]] ?? []
        XCTAssertEqual(shapes.count, 60)
        XCTAssertEqual(motions.count, 60)
        for item in shapes {
            var o = solid(item["before"])
            let shape = item["shape"] as? String ?? ""
            Editing.setShape(&o, shape)
            XCTAssertNil(Fixtures.difference(Fixtures.json(o), item["after"]), "shape \(shape)")
        }
        for item in motions {
            var o = solid(item["before"])
            let motion = item["motion"] as? String ?? ""
            Editing.setMotion(&o, motion)
            XCTAssertNil(Fixtures.difference(Fixtures.json(o), item["after"]), "motion \(motion) for \(o.shape)")
        }
        for item in edits["motionOf"] as? [[String: Any]] ?? [] {
            XCTAssertEqual(Motion.key(of: solid(item["o"])), item["is"] as? String)
        }
    }

    func testOddDataIsCleanedLikeTheWebVersion() {
        let cases = Fixtures.map("edits")["clean"] as? [[String: Any]] ?? []
        XCTAssertEqual(cases.count, 12)
        for (i, item) in cases.enumerated() {
            let input = item["input"]
            let design = DesignCleaner.clean(input is NSNull ? nil : input)
            XCTAssertNil(Fixtures.difference(Fixtures.json(design), item["output"]), "case \(i)")
        }
    }

    func testCleaningAgainChangesNothing() {
        for preset in Presets.patterns + Presets.solids {
            let again = DesignCleaner.clean(Fixtures.json(preset.design))
            XCTAssertTrue(again.sameLook(as: preset.design), preset.name)
            XCTAssertEqual(again.name, preset.name)
            XCTAssertEqual(Presets.matching(preset.design)?.name, preset.name)
        }
        XCTAssertEqual(Presets.first.name, "Vortex")
        XCTAssertEqual(Presets.first.o.n, "Cube")
    }

    func testCopiesShrinkTheShape() {
        var o = Presets.solids[0].design.o
        Editing.setCopies(&o, 5)
        XCTAssertEqual(o.size, 3, "five cubes of size 3 just fit")
        o.size = 3.5
        Editing.setCopies(&o, 5)
        XCTAssertEqual(o.num, 5)
        XCTAssertEqual(o.size, 3.03, accuracy: 1e-9)
        Editing.setCopies(&o, 9)
        XCTAssertEqual(o.num, 5)
        XCTAssertEqual(Editing.wrapAngle(190), -170)
        XCTAssertEqual(Editing.zoom(fromSlider: Editing.zoomSliderValue(1)), 1)
        XCTAssertEqual(Editing.zoom(fromSlider: 5), 3)
    }

    // MARK: Random designs

    private func seeded(_ seed: UInt64) -> Randomizer {
        var state = seed
        return Randomizer(random: {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 11) / 9007199254740992
        })
    }

    func testRandomDesignsAreValidAndVisible() {
        var good = 0
        for seed in 1...12 {
            let randomizer = seeded(UInt64(seed))
            for start in [Presets.first, Presets.first.mixed(with: Presets.solids[0].design)] {
                let design = randomizer.surprise(start)
                XCTAssertEqual(design.kind, start.kind)
                XCTAssertTrue(DesignCleaner.clean(Fixtures.json(design)).sameLook(as: design), "a random design must already be valid")
                if Randomizer.isGood(design) { good += 1 }
                let varied = randomizer.vary(design)
                XCTAssertEqual(varied.kind, design.kind)
                XCTAssertEqual(Frames.of(varied).count, varied.frameCount)
            }
        }
        XCTAssertGreaterThanOrEqual(good, 20, "almost every random design should be neither dark nor crowded")
    }

    func testSpeedOfDrawing() {
        // Not a limit, only a number for the log. The tests are built without optimisation, the app is faster.
        var slowest = 0.0, total = 0.0
        var slowestName = ""
        for preset in Presets.patterns + Presets.solids {
            let start = CFAbsoluteTimeGetCurrent()
            _ = Frames.of(preset.design)
            let seconds = CFAbsoluteTimeGetCurrent() - start
            total += seconds
            if seconds > slowest {
                slowest = seconds
                slowestName = preset.name
            }
        }
        let fitStart = CFAbsoluteTimeGetCurrent()
        _ = SolidRender.fit(Presets.solids[0].design.o)
        let fit = CFAbsoluteTimeGetCurrent() - fitStart
        print(String(format: "GOLDEN speed, unoptimised: 49 presets in %.0f ms, slowest %.0f ms (%@), fitting a cube %.0f ms",
                     total * 1000, slowest * 1000, slowestName, fit * 1000))
    }

    func testInfoLine() {
        let design = Presets.first
        let frames = Frames.of(design)
        let info = PreviewInfo.make(for: design, frames: frames, loopEnd: FrameRenderer(design).frame(at: 1))
        XCTAssertEqual(info.text, "Vortex · 6.7 s loop · 39% lit")
        XCTAssertNil(info.warning)
        var broken = design
        broken.ls[0].v[1] = 0.5
        let jump = PreviewInfo.make(for: broken, frames: Frames.of(broken), loopEnd: FrameRenderer(broken).frame(at: 1))
        XCTAssertEqual(jump.warning, "This jumps when it repeats. Use whole numbers for cycles.")
        XCTAssertEqual(Editing.adjustSummary(design), "Forward, no symmetry")
        XCTAssertEqual(Editing.advancedSummary(design), "1 layer, output, time")
    }
}
