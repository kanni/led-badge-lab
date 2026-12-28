import XCTest

/// The curve, `wav`, and the rules of the instrument interface.
final class InstrumentTests: XCTestCase {
    private func seeded(_ seed: UInt64) -> () -> Double {
        var state = seed
        return {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 11) / 9007199254740992
        }
    }

    private func randomTable(_ random: () -> Double) -> [Double] {
        Curve.cleaned((0..<Curve.count).map { _ in random() * 2 - 1 }) ?? []
    }

    private func frames(_ design: Design, every step: Int = 4) -> [Frame] {
        let renderer = FrameRenderer(design)
        return stride(from: 0, to: design.g.N, by: step).map { renderer.frame(at: Double($0) / Double(design.g.N)) }
    }

    private func differing(_ a: [Frame], _ b: [Frame]) -> Int {
        zip(a, b).reduce(0) { $0 + Frames.difference($1.0, $1.1) }
    }

    private func cleaned(_ design: Design) -> Design {
        DesignCleaner.clean(Fixtures.json(design))
    }

    private var solidDesign: Design { Presets.first.mixed(with: Presets.solids[0].design) }

    private var textDesign: Design {
        var design = Presets.first
        design.kind = .text
        design.x.text = "HELLO"
        return design
    }

    // MARK: The curve

    func testTablesOfTheShapes() {
        XCTAssertEqual(Curve.Shape.allCases.map { $0.rawValue }, ["sine", "triangle", "saw", "square", "pulse", "steps"])
        for shape in Curve.Shape.allCases {
            let table = Curve.table(shape)
            XCTAssertEqual(table.count, 24, shape.rawValue)
            XCTAssertEqual(Curve.cleaned(table), table, shape.rawValue)
            XCTAssertEqual(table.max() ?? 0, shape == .sine || shape == .triangle || shape == .saw ? table.max()! : 1, shape.rawValue)
            XCTAssertTrue(table.allSatisfy { $0 >= -1 && $0 <= 1 }, shape.rawValue)
        }
        XCTAssertEqual(Curve.table(.square), [Double](repeating: 1, count: 12) + [Double](repeating: -1, count: 12))
        XCTAssertEqual(Curve.table(.pulse), [Double](repeating: 1, count: 6) + [Double](repeating: -1, count: 18))
        XCTAssertEqual(Set(Curve.table(.steps)).sorted(), [-1, -0.333, 0.333, 1])
        XCTAssertEqual(Curve.table(.saw)[0], -1)
        XCTAssertEqual(Curve.table(.saw)[23], 1)
        XCTAssertEqual(Curve.table(.sine)[5], 0.966)
        // The sine and the triangle have a point on each crest.
        XCTAssertEqual(Curve.table(.sine)[6], 1)
        XCTAssertEqual(Curve.table(.sine)[18], -1)
        XCTAssertEqual(Curve.table(.triangle)[6], 1)
        XCTAssertEqual(Curve.table(.triangle)[18], -1)
        XCTAssertEqual(Curve.sine, Curve.table(.sine))
    }

    func testSineTableGivesTheSine() {
        var worst = 0.0
        for k in 0...2000 {
            let p = Double(k) / 2000 * 3 - 1
            worst = max(worst, abs(Curve.value(Curve.sine, at: p) - sin(JS.tau * p)))
        }
        print(String(format: "GOLDEN curve: the 24 point sine is within %.5f of the sine", worst))
        // A point sits on each crest, so the curve is round there and reaches 1 and -1.
        XCTAssertLessThan(worst, 0.001)
        XCTAssertEqual(Curve.value(Curve.sine, at: 0.25), 1)
        XCTAssertEqual(Curve.value(Curve.sine, at: 0.75), -1)
        // No flat top: a 48th of a period beside the crest it is already lower.
        XCTAssertLessThan(Curve.value(Curve.sine, at: 0.25 + 1.0 / 48), 0.995)
        XCTAssertLessThan(Curve.value(Curve.sine, at: 0.25 - 1.0 / 48), 0.995)
    }

    func testInterpolationIsPeriodicClampedAndWithoutOvershoot() {
        let random = seeded(7)
        for _ in 0..<40 {
            let table = randomTable(random)
            for i in 0..<24 {
                // It passes through the points.
                XCTAssertEqual(Curve.value(table, at: Double(i) / 24), table[i], accuracy: 1e-12)
            }
            for k in 0..<480 {
                let p = (Double(k) + 0.37) / 480
                let v = Curve.value(table, at: p)
                XCTAssertTrue(v >= -1 && v <= 1)
                XCTAssertEqual(Curve.value(table, at: p + 3), v, accuracy: 1e-9)
                XCTAssertEqual(Curve.value(table, at: p - 2), v, accuracy: 1e-9)
                // Never beyond the two points it lies between.
                let f = p * 24
                let i = Int(f.rounded(.down))
                let a = table[(i + 24) % 24], b = table[(i + 1) % 24]
                XCTAssertTrue(v >= min(a, b) - 1e-12 && v <= max(a, b) + 1e-12, "overshoot at \(p)")
            }
        }
        XCTAssertEqual(Curve.value(Curve.sine, at: 0), Curve.value(Curve.sine, at: 1), accuracy: 1e-12)
        XCTAssertEqual(Curve.value(Curve.sine, at: .nan), 0)
        XCTAssertEqual(Curve.value(Curve.sine, at: .infinity), 0)
        XCTAssertEqual(Curve.value([], at: 0.3), 0)
    }

    func testFlatStaysFlat() {
        let flat = [Double](repeating: 0.4, count: 24)
        let square = Curve.table(.square)
        for k in 0..<500 {
            let p = Double(k) / 500
            XCTAssertEqual(Curve.value(flat, at: p), 0.4, accuracy: 1e-12)
            // Between two equal points the curve does not move: the square has two flat runs.
            let f = p * 24
            if f > 0 && f < 11 { XCTAssertEqual(Curve.value(square, at: p), 1) }
            if f > 12 && f < 23 { XCTAssertEqual(Curve.value(square, at: p), -1) }
        }
    }

    func testCleaningACurve() {
        XCTAssertNil(Curve.cleaned([]))
        XCTAssertNil(Curve.cleaned([Double](repeating: 0, count: 23)))
        XCTAssertNil(Curve.cleaned([Double](repeating: 0, count: 25)))
        var odd = [Double](repeating: 0, count: 24)
        odd[3] = .nan
        XCTAssertNil(Curve.cleaned(odd))
        odd[3] = .infinity
        XCTAssertNil(Curve.cleaned(odd))
        odd[3] = 7
        odd[4] = -1.5
        odd[5] = 0.12345
        odd[6] = -0.0001
        let once = Curve.cleaned(odd) ?? []
        XCTAssertEqual(Array(once[3...6]), [1, -1, 0.123, 0])
        XCTAssertEqual(once[6].sign, .plus)
        XCTAssertEqual(Curve.cleaned(once), once)
        let random = seeded(3)
        for _ in 0..<20 {
            let table = randomTable(random)
            XCTAssertEqual(Curve.cleaned(table), table)
            let smooth = Curve.smoothed(table)
            XCTAssertEqual(Curve.cleaned(smooth), smooth)
            // Smoothing never widens the range.
            XCTAssertLessThanOrEqual(smooth.max()!, table.max()! + 0.0005)
            XCTAssertGreaterThanOrEqual(smooth.min()!, table.min()! - 0.0005)
        }
        XCTAssertEqual(Curve.smoothed([Double](repeating: -0.7, count: 24)), [Double](repeating: -0.7, count: 24))
        var spike = [Double](repeating: 0, count: 24)
        spike[0] = 1
        let soft = Curve.smoothed(spike)
        XCTAssertEqual([soft[23], soft[0], soft[1], soft[2]], [0.25, 0.5, 0.25, 0])
    }

    // MARK: The brush

    func testBrushPullsTheNeighboursLessAndLess() {
        let start = [Double](repeating: 0, count: 24)
        let dent = Curve.brushed(start, path: [(phase: 10.0 / 24, value: 1)])
        XCTAssertEqual(dent[10], 1)
        for d in 1..<12 {
            XCTAssertLessThanOrEqual(dent[10 + d], dent[10 + d - 1], "to the right, \(d)")
            XCTAssertLessThanOrEqual(dent[(10 - d + 24) % 24], dent[(10 - d + 25) % 24], "to the left, \(d)")
            XCTAssertEqual(dent[10 + d], dent[(10 - d + 24) % 24], "the same on both sides")
        }
        XCTAssertEqual(dent[11], 0.702, accuracy: 0.001)
        XCTAssertGreaterThan(dent[12], 0.1)
        // A point far from the stroke stays as it was.
        for j in [0, 1, 2, 3, 4, 16, 17, 18, 22, 23] {
            XCTAssertEqual(dent[j], 0, accuracy: 0.001, "point \(j)")
        }
        XCTAssertEqual(Curve.cleaned(dent), dent)
    }

    func testBrushKeepsFarPointsOfAnyCurve() {
        let random = seeded(11)
        for _ in 0..<30 {
            let start = randomTable(random)
            let at = Int(random() * 24)
            let result = Curve.brushed(start, path: [(phase: Double(at) / 24, value: random() * 2 - 1)])
            for j in 0..<24 {
                let d = min(abs(j - at), 24 - abs(j - at))
                if d >= 5 { XCTAssertEqual(result[j], start[j], accuracy: 0.001) }
                XCTAssertTrue(result[j] >= -1 && result[j] <= 1)
            }
        }
    }

    func testBrushStrokes() {
        let start = Curve.sine
        // A fast stroke skips no point: every point between two touches lies on the line between them.
        let fast = Curve.brushed(start, path: [(phase: 2.0 / 24, value: -1), (phase: 14.0 / 24, value: 1)])
        for i in 2...14 {
            XCTAssertEqual(fast[i], -1 + 2 * Double(i - 2) / 12, accuracy: 0.0006, "point \(i)")
        }
        // Nothing piles up while the finger rests.
        let tap = [(phase: 0.3, value: 0.8)]
        XCTAssertEqual(Curve.brushed(start, path: tap + tap + tap + tap), Curve.brushed(start, path: tap))
        // It always starts from the table at touch-down: drawing the points back gives the start again.
        XCTAssertEqual(Curve.brushed(start, path: []), start)
        // A stroke over the edge goes around.
        let zero = [Double](repeating: 0, count: 24)
        let around = Curve.brushed(zero, path: [(phase: 0.94, value: 0.5), (phase: 1.02, value: 0.5)])
        XCTAssertEqual(around[23], 0.5)
        XCTAssertEqual(around[0], 0.5)
        XCTAssertEqual(around[12], 0, accuracy: 0.001)
        XCTAssertEqual(around[1], around[22])
        XCTAssertEqual(Curve.brushed(zero, path: [(phase: -0.06, value: 0.5), (phase: 0.02, value: 0.5)]), around)
        // A stroke over everything leaves only the stroke.
        let all = Curve.brushed(start, path: [(phase: 0, value: 0.2), (phase: 1, value: 0.2)])
        XCTAssertEqual(all, [Double](repeating: 0.2, count: 24))
    }

    func testBrushNeverGivesOddNumbers() {
        let random = seeded(5)
        for round in 0..<60 {
            let start = randomTable(random)
            var path: [(phase: Double, value: Double)] = []
            for _ in 0..<Int(random() * 12) {
                path.append((phase: random() * 3 - 1, value: random() * 6 - 3))
            }
            if round % 4 == 0 { path.append((phase: .nan, value: 0.5)) }
            if round % 5 == 0 { path.append((phase: 0.5, value: .infinity)) }
            if round % 6 == 0 { path.append((phase: 1e300, value: 0.5)) }
            if round % 7 == 0 { path.append((phase: -1e12, value: -9)) }
            let result = Curve.brushed(start, path: path)
            XCTAssertEqual(result.count, 24)
            XCTAssertTrue(result.allSatisfy { $0.isFinite && $0 >= -1 && $0 <= 1 }, "round \(round)")
            XCTAssertEqual(Curve.cleaned(result), result)
        }
    }

    // MARK: wav

    func testWavReadsTheCurve() throws {
        let formula = try Formula.compile("wav(x)")
        let random = seeded(9)
        var worst = 0.0
        for table in [Curve.sine, Curve.table(.square), Curve.table(.steps), randomTable(random), randomTable(random)] {
            var env = Formula.environment(curve: table)
            XCTAssertEqual(env.count, Formula.environmentCount)
            for k in 0..<700 {
                let p = Double(k) / 100 - 3.003
                env[0] = p
                let got = env.withUnsafeBufferPointer { formula($0.baseAddress!) }
                worst = max(worst, abs(got - Curve.value(table, at: p)))
            }
        }
        print(String(format: "GOLDEN wav: the baked table is within %.5f of the curve", worst))
        XCTAssertLessThan(worst, 0.002)

        // Without a curve it is a sine.
        func value(_ source: String, _ variables: [Double] = []) throws -> Double {
            let node = try Formula.compile(source)
            return Formula.environment(variables).withUnsafeBufferPointer { node($0.baseAddress!) }
        }
        XCTAssertEqual(try value("wav(0.25)"), 1, accuracy: 1e-9)
        XCTAssertEqual(try value("wav(x/4 + 3)", [3]), -1, accuracy: 1e-9)
        XCTAssertEqual(try value("wav(x)", [0.1]), sin(JS.tau * 0.1), accuracy: 0.002)
        XCTAssertEqual(try value("2*wav(-.25) + 1"), -1, accuracy: 1e-9)
        XCTAssertEqual(try value("wav(1)"), try value("wav(0)"))
        XCTAssertEqual(try value("wav(-1e-20)"), try value("wav(0)"), accuracy: 1e-9)
        XCTAssertEqual(try value("wav(.5, 7)"), try value("wav(.5)"))
        // Values that are not numbers give 0 and never read outside the table.
        XCTAssertEqual(try value("wav(log(-1))"), 0)
        XCTAssertEqual(try value("wav(exp(999))"), 0)
        XCTAssertEqual(try value("wav(-exp(999))"), 0)
        XCTAssertEqual(try value("wav(1e300)"), try value("wav(0)"))

        XCTAssertNil(Formula.problem(in: "wav(x)"))
        XCTAssertEqual(Formula.problem(in: "wav"), "wav needs brackets, like wav(x).")
        XCTAssertEqual(Formula.problem(in: "wav()"), "wav() needs a value.")
        XCTAssertTrue(FormulaFunctions.names.contains("wav"))
        for geometry in Instrument.geometries {
            XCTAssertNil(Formula.problem(in: geometry.source), geometry.key)
            XCTAssertTrue(Formula.usesCurve(geometry.source))
        }
        for (key, source) in Instrument.carriers {
            XCTAssertNil(Formula.problem(in: source), key)
            XCTAssertTrue(Formula.usesCurve(source))
            XCTAssertFalse(Formula.usesCurve(LayerFunction.named(key).source), key)
        }
        // No stock layer reads the curve, so designs made before there was one do not change.
        XCTAssertTrue(LayerFunction.all.allSatisfy { !Formula.usesCurve($0.source) })
    }

    // MARK: Old designs stay as they are

    func testDesignsWithoutACurveAreUntouched() {
        for preset in Presets.patterns {
            let g = (Fixtures.json(preset.design) as? [String: Any])?["g"] as? [String: Any] ?? [:]
            XCTAssertEqual(g.count, 19, preset.name)
            XCTAssertNil(g["curve"], preset.name)
            XCTAssertNil(g["pulse"], preset.name)
            XCTAssertNil(preset.design.g.curve)
            XCTAssertNil(preset.design.g.pulse)
        }
        // A curve that no layer reads changes no LED.
        for name in ["Vortex", "Plasma", "Bit rain"] {
            let design = Presets.pattern(named: name)!.design
            var with = design
            with.g.curve = Curve.table(.saw)
            XCTAssertEqual(Frames.of(with), Frames.of(design), name)
        }
    }

    func testAnAppWithoutWavShowsThePlainLayer() {
        // An older version does not know wav. Its cleaner then takes the stock formula of the layer's function,
        // which is what happens here with a function this version does not know.
        let design = DesignCleaner.clean(["ls": [["f": "rings", "src": "later(hypot(x - c, y*d)/a - b*t)", "v": [12, 1, 0, 1]]],
                                          "g": ["curve": Curve.table(.saw)]] as [String: Any])
        XCTAssertEqual(design.ls, [Layer("rings", [12, 1, 0, 1])])
        for geometry in Instrument.geometries {
            XCTAssertNotNil(LayerFunction.byKey[geometry.layerKey], geometry.key)
            XCTAssertNotEqual(geometry.layerKey, "custom")
        }
    }

    // MARK: The curve in place of the sine

    func testCarrierReplacementKeepsThePresets() {
        var shapeable = 0, total = 0, worst = 0
        var worstName = ""
        var fixed: [String] = []
        for preset in Presets.patterns {
            let design = preset.design
            XCTAssertNil(Instrument.geometry(of: design), preset.name)
            XCTAssertEqual(Instrument.curve(of: design), Curve.sine)
            guard Instrument.canShape(design) else {
                fixed.append(preset.name)
                var same = design
                Instrument.setCurve(Curve.table(.square), in: &same)
                XCTAssertEqual(same.ls, design.ls, preset.name)
                continue
            }
            shapeable += 1
            var swapped = design
            Instrument.setCurve(Curve.sine, in: &swapped)
            XCTAssertNotEqual(swapped.ls, design.ls, preset.name)
            XCTAssertEqual(swapped.g.curve, Curve.sine)
            XCTAssertTrue(Instrument.canShape(swapped), preset.name)
            XCTAssertEqual(swapped.ls.map { $0.f }, design.ls.map { $0.f })
            XCTAssertEqual(swapped.ls.map { $0.v }, design.ls.map { $0.v })
            // A second call only stores the curve.
            var again = swapped
            Instrument.setCurve(Curve.sine, in: &again)
            XCTAssertEqual(again, swapped)
            XCTAssertTrue(cleaned(swapped).sameLook(as: swapped), preset.name)
            let d = differing(frames(design), frames(swapped))
            total += d
            if d > worst {
                worst = d
                worstName = preset.name
            }
            // 10 frames of 484 LEDs.
            XCTAssertLessThanOrEqual(d, 20, "\(preset.name): \(d) LEDs differ with a sine curve")
            // Another curve does change the picture.
            Instrument.setCurve(Curve.table(.pulse), in: &swapped)
            XCTAssertGreaterThan(differing(frames(design), frames(swapped)), 100, preset.name)
        }
        print("GOLDEN carrier: \(shapeable) presets take the curve, \(total) of \(shapeable * 4840) LEDs differ with a sine, worst \(worst) (\(worstName))")
        XCTAssertEqual(fixed.sorted(), ["Bit rain", "Contours", "Membrane", "Orbit", "Pulse"])
        XCTAssertEqual(shapeable, 21)
    }

    func testSetCurveRefusesOddTables() {
        var design = Presets.first
        Instrument.setCurve([1, 2, 3], in: &design)
        XCTAssertEqual(design, Presets.first)
        Instrument.setCurve([Double](repeating: 3, count: 24), in: &design)
        XCTAssertEqual(design.g.curve, [Double](repeating: 1, count: 24))
        design.g.curve = [1, 2]
        XCTAssertEqual(Instrument.curve(of: design), Curve.sine)
        XCTAssertEqual(Frames.of(design).count, 40)
    }

    // MARK: Geometries

    func testGeometryRoundTrip() {
        XCTAssertEqual(Instrument.geometries.map { $0.key },
                       ["lines", "rings", "rays", "spiral", "diamonds", "boxes", "checks", "plasma", "cells"])
        XCTAssertEqual(Instrument.geometries.map { $0.name },
                       ["Lines", "Rings", "Rays", "Spiral", "Diamonds", "Boxes", "Checks", "Plasma", "Cells"])
        XCTAssertEqual(Set(Instrument.geometries.map { $0.source }).count, 9)
        let starts = [Presets.first, Presets.pattern(named: "Deep plasma")!.design, Presets.pattern(named: "Whirlpool")!.design,
                      Instrument.presets[1].design]
        for geometry in Instrument.geometries {
            XCTAssertEqual(Instrument.geometry(named: geometry.key), geometry)
            for start in starts {
                var design = start
                Instrument.setGeometry(geometry, in: &design)
                XCTAssertEqual(Instrument.geometry(of: design), geometry, geometry.key)
                XCTAssertEqual(design.g, start.g, "the settings and the curve stay")
                XCTAssertEqual(design.o, start.o)
                let ripple = Instrument.isOn(.ripple, in: start)
                XCTAssertEqual(design.ls.count, ripple ? 2 : 1)
                XCTAssertEqual(Instrument.isOn(.ripple, in: design), ripple)
                XCTAssertEqual(design.ls.last, geometry.layer)
                XCTAssertEqual(design.ls.last?.v, geometry.start)
                XCTAssertEqual(design.ls.last?.src, geometry.source)
                XCTAssertTrue(Instrument.canShape(design))
                // The cleaner keeps it exactly, also the second time.
                let once = cleaned(design)
                XCTAssertEqual(once.ls, design.ls, geometry.key)
                XCTAssertEqual(once.g, design.g, geometry.key)
                XCTAssertEqual(cleaned(once), once)
                XCTAssertEqual(Instrument.geometry(of: once), geometry)
                // With and without a ripple it is the same geometry.
                Instrument.toggle(.ripple, in: &design)
                XCTAssertEqual(Instrument.geometry(of: design), geometry)
                XCTAssertGreaterThan(Frames.share(frames(design)), 0, geometry.key)
            }
        }
        // A second layer, a layer switched off, or another formula is no instrument patch.
        var design = Presets.first
        Instrument.setGeometry(Instrument.geometries[1], in: &design)
        var more = design
        more.ls.append(Layer("wave"))
        XCTAssertNil(Instrument.geometry(of: more))
        more = design
        more.ls[0].on = false
        XCTAssertNil(Instrument.geometry(of: more))
        more = design
        more.ls[0].src = "wav(x/a)"
        XCTAssertNil(Instrument.geometry(of: more))
        XCTAssertTrue(Instrument.canShape(more), "any layer that reads the curve can be shaped")
        // An unknown geometry changes nothing.
        more = design
        Instrument.setGeometry(Geometry(key: "none", name: "None"), in: &more)
        XCTAssertEqual(more, design)
    }

    func testInstrumentPresets() {
        XCTAssertEqual(Instrument.presets.map { $0.name },
                       ["Sweep", "Sonar", "Fan", "Snail", "Facets", "Blocks", "Soft plasma", "Bubbles", "Chevrons", "Wobble rings", "Star"])
        var used = Set<String>()
        for preset in Instrument.presets {
            let design = preset.design
            XCTAssertEqual(design.kind, .pattern)
            XCTAssertEqual(design.name, preset.name)
            XCTAssertNil(Presets.pattern(named: preset.name), "the name is not taken by a preset of the app")
            guard let geometry = Instrument.geometry(of: design) else {
                XCTFail("\(preset.name) is no instrument patch")
                continue
            }
            used.insert(geometry.key)
            XCTAssertTrue(Instrument.canShape(design))
            XCTAssertEqual(Curve.cleaned(design.g.curve ?? []), design.g.curve, preset.name)
            let once = cleaned(design)
            XCTAssertEqual(once.ls, design.ls, preset.name)
            XCTAssertEqual(once.g, design.g, preset.name)
            let all = Frames.of(design)
            let share = Frames.share(all)
            XCTAssertTrue(share > 0.15 && share < 0.7, "\(preset.name) lights \(share)")
            // Blocks only blinks: a square curve on checks has two pictures.
            XCTAssertGreaterThan(Set(all).count, preset.name == "Blocks" ? 1 : 6, "\(preset.name) moves")
            XCTAssertEqual(Instrument.litShare(design), share, accuracy: 0.08, preset.name)
        }
        XCTAssertEqual(used.count, 9, "every geometry has a preset")
    }

    // MARK: Switches

    func testSwitchesGoOnAndOffAgain() {
        let designs: [(String, Design)] = [
            ("Vortex", Presets.first), ("Deep plasma", Presets.pattern(named: "Deep plasma")!.design),
            ("Sweep", Instrument.presets[0].design), ("Cube", solidDesign), ("Text", textDesign)
        ]
        for (name, original) in designs {
            for modifier in Instrument.Modifier.allCases {
                var design = original
                guard Instrument.isAvailable(modifier, in: design) else {
                    XCTAssertTrue(original.isText && modifier != .invert, "\(modifier) is missing for \(name)")
                    Instrument.toggle(modifier, in: &design)
                    XCTAssertEqual(design, original)
                    XCTAssertFalse(Instrument.isOn(modifier, in: design))
                    XCTAssertEqual(Instrument.detail(modifier, in: design), "OFF")
                    continue
                }
                XCTAssertFalse(Instrument.isOn(modifier, in: design), "\(modifier) of \(name)")
                XCTAssertEqual(Instrument.detail(modifier, in: design), "OFF")
                if modifier == .mirror && original.kind == .pattern {
                    for expected in ["L-R", "4 SIDES", "KALEIDO"] {
                        Instrument.toggle(modifier, in: &design)
                        XCTAssertTrue(Instrument.isOn(modifier, in: design))
                        XCTAssertEqual(Instrument.detail(modifier, in: design), expected)
                    }
                } else {
                    Instrument.toggle(modifier, in: &design)
                    XCTAssertTrue(Instrument.isOn(modifier, in: design), "\(modifier) of \(name)")
                    XCTAssertEqual(Instrument.detail(modifier, in: design), "ON")
                }
                XCTAssertNotEqual(design, original)
                // Only the part that shows changes, and the design stays valid.
                XCTAssertEqual(design.kind, original.kind)
                XCTAssertTrue(cleaned(design).sameLook(as: design), "\(modifier) of \(name)")
                XCTAssertNotEqual(Frames.of(design), Frames.of(original), "\(modifier) of \(name) shows")
                Instrument.toggle(modifier, in: &design)
                XCTAssertEqual(design, original, "\(modifier) of \(name)")
            }
        }
    }

    func testWhatTheSwitchesSet() {
        var design = Presets.first
        Instrument.toggle(.twist, in: &design)
        XCTAssertEqual(design.g.spin, 1)
        Instrument.toggle(.pulse, in: &design)
        XCTAssertEqual(design.g.pulse, 0.25)
        Instrument.toggle(.ripple, in: &design)
        XCTAssertEqual(design.ls.count, 2)
        XCTAssertEqual(design.ls[0], Layer("noise", [10, 5, 8, 1], op: Layer.bend, amt: 0.5))
        Instrument.toggle(.invert, in: &design)
        XCTAssertTrue(design.g.inv)
        design.g.spin = -2
        XCTAssertTrue(Instrument.isOn(.twist, in: design))
        Instrument.toggle(.twist, in: &design)
        XCTAssertEqual(design.g.spin, 0)

        var solid = solidDesign
        for modifier in Instrument.Modifier.allCases { Instrument.toggle(modifier, in: &solid) }
        XCTAssertTrue(solid.o.mir)
        XCTAssertEqual(solid.o.sz, 1)
        XCTAssertEqual(solid.o.wob, 22)
        XCTAssertEqual(solid.o.pulse, 0.45)
        XCTAssertTrue(solid.o.inv)
        XCTAssertEqual(solid.ls, Presets.first.ls, "the pattern behind it is left alone")
        XCTAssertEqual(solid.g, Presets.first.g)

        var text = textDesign
        Instrument.toggle(.invert, in: &text)
        XCTAssertTrue(text.x.inv)
        XCTAssertFalse(text.g.inv)
    }

    func testRippleOfThePresets() {
        // Whirlpool starts with exactly the layer the switch adds.
        let whirlpool = Presets.pattern(named: "Whirlpool")!.design
        XCTAssertTrue(Instrument.isOn(.ripple, in: whirlpool))
        var design = whirlpool
        Instrument.toggle(.ripple, in: &design)
        XCTAssertEqual(design.ls, [whirlpool.ls[1]])
        XCTAssertFalse(Instrument.isOn(.ripple, in: design))
        Instrument.toggle(.ripple, in: &design)
        XCTAssertEqual(design, whirlpool)
        // Acid bends with values of its own: they are kept while it is off.
        let acid = Presets.pattern(named: "Acid")!.design
        XCTAssertTrue(Instrument.isOn(.ripple, in: acid))
        design = acid
        Instrument.toggle(.ripple, in: &design)
        XCTAssertEqual(design.ls.count, 2)
        XCTAssertFalse(design.ls[0].on)
        XCTAssertFalse(Instrument.isOn(.ripple, in: design))
        XCTAssertEqual(Frames.of(design), Frames.of({ var d = acid; d.ls.removeFirst(); return d }()))
        Instrument.toggle(.ripple, in: &design)
        XCTAssertEqual(design, acid)
        // A design that is only a ripple keeps its layer.
        design = Presets.first
        design.ls = [Instrument.rippleLayer]
        Instrument.toggle(.ripple, in: &design)
        XCTAssertEqual(design.ls.count, 1)
        XCTAssertFalse(design.ls[0].on)
        // Six layers are the most there can be.
        design = Presets.first
        design.ls = [Layer](repeating: Layer("wave"), count: 6)
        XCTAssertFalse(Instrument.isAvailable(.ripple, in: design))
        let full = design
        Instrument.toggle(.ripple, in: &design)
        XCTAssertEqual(design, full)
        design.ls[0] = Instrument.rippleLayer
        XCTAssertTrue(Instrument.isAvailable(.ripple, in: design))
        Instrument.toggle(.ripple, in: &design)
        XCTAssertEqual(design.ls.count, 5)
        Instrument.toggle(.ripple, in: &design)
        XCTAssertEqual(design.ls.count, 6)
        XCTAssertEqual(cleaned(design).ls, design.ls)
    }

    func testOutput() {
        var design = Presets.first
        var names: [String] = []
        for _ in 0..<4 {
            names.append(Instrument.outputName(design))
            Instrument.stepOutput(in: &design)
        }
        XCTAssertEqual(names, ["SOLID", "OUTLINE", "BANDS", "DITHER"])
        XCTAssertEqual(design, Presets.first)

        var solid = solidDesign
        XCTAssertTrue(solid.o.solid.canFill)
        names = []
        for _ in 0..<4 {
            names.append(Instrument.outputName(solid))
            XCTAssertTrue(cleaned(solid).sameLook(as: solid))
            Instrument.stepOutput(in: &solid)
        }
        XCTAssertEqual(names, ["OUTLINE", "DOTTED", "SHOWN", "SOLID"])
        XCTAssertEqual(solid, solidDesign)
        // A shape made of lines has no surface to fill.
        if let wire = Solid.all.first(where: { !$0.canFill }) {
            solid.o.shape = wire.key
            solid.o.fill = 1
            names = []
            for _ in 0..<4 {
                names.append(Instrument.outputName(solid))
                Instrument.stepOutput(in: &solid)
            }
            XCTAssertEqual(names, ["OUTLINE", "DOTTED", "SHOWN", "OUTLINE"])
        }
        var text = textDesign
        XCTAssertEqual(Instrument.outputName(text), "")
        Instrument.stepOutput(in: &text)
        XCTAssertEqual(text, textDesign)
    }

    // MARK: Pulse

    func testPulseBreathes() {
        let design = Instrument.presets[1].design
        var pulsing = design
        pulsing.g.pulse = 0.25
        let a = FrameRenderer(design), b = FrameRenderer(pulsing)
        // The size is the plain one at the start and in the middle of the loop, larger in between and then smaller.
        XCTAssertEqual(b.frame(at: 0), a.frame(at: 0))
        XCTAssertNotEqual(b.frame(at: 0.25), a.frame(at: 0.25))
        var larger = design
        larger.g.zoom = 1.25
        XCTAssertEqual(b.frame(at: 0.25), FrameRenderer(larger).frame(at: 0.25))
        var smaller = design
        smaller.g.zoom = 0.75
        XCTAssertEqual(b.frame(at: 0.75), FrameRenderer(smaller).frame(at: 0.75))
        // The loop still closes.
        XCTAssertLessThanOrEqual(Frames.difference(b.frame(at: 1), b.frame(at: 0)), 2)
    }

    // MARK: Files

    func testFilesWithCurveAndPulse() {
        var design = Presets.pattern(named: "Plasma")!.design
        Instrument.setCurve(Curve.table(.triangle), in: &design)
        design.g.pulse = 0.4
        let json = Fixtures.json(design)
        let g = (json as? [String: Any])?["g"] as? [String: Any] ?? [:]
        XCTAssertEqual(g.count, 21)
        XCTAssertEqual((g["curve"] as? [Any])?.count, 24)
        let once = DesignCleaner.clean(json)
        XCTAssertEqual(once.g, design.g)
        XCTAssertEqual(once.ls, design.ls)
        XCTAssertNil(Fixtures.difference(Fixtures.json(once), json))
        XCTAssertEqual(DesignCleaner.clean(Fixtures.json(once)), once)
        XCTAssertEqual(Frames.of(once), Frames.of(design))

        func settings(_ extra: [String: Any]) -> PatternSettings {
            let once = DesignCleaner.clean(["g": extra])
            XCTAssertEqual(DesignCleaner.clean(Fixtures.json(once)), once, "cleaning twice")
            return once.g
        }
        let zeros = [Double](repeating: 0, count: 24)
        XCTAssertEqual(settings(["curve": zeros]).curve, zeros)
        XCTAssertNil(settings(["curve": [Double](repeating: 0, count: 23)]).curve)
        XCTAssertNil(settings(["curve": [Double](repeating: 0, count: 25)]).curve)
        XCTAssertNil(settings(["curve": "sine"]).curve)
        XCTAssertNil(settings(["curve": NSNull()]).curve)
        XCTAssertNil(settings(["curve": ["0": 1]]).curve)
        var mixed: [Any] = zeros
        mixed[4] = "1"
        XCTAssertNil(settings(["curve": mixed]).curve)
        mixed[4] = true
        XCTAssertNil(settings(["curve": mixed]).curve)
        mixed[4] = NSNull()
        XCTAssertNil(settings(["curve": mixed]).curve)
        mixed[4] = 12.5
        mixed[5] = -0.33333
        XCTAssertEqual(settings(["curve": mixed]).curve?[4], 1)
        XCTAssertEqual(settings(["curve": mixed]).curve?[5], -0.333)

        XCTAssertEqual(settings(["pulse": 0.3]).pulse, 0.3)
        XCTAssertEqual(settings(["pulse": 0.8]).pulse, 0.8)
        for odd: Any in [0, 0.01, 0.9, -0.3, "0.3", true, NSNull()] {
            XCTAssertNil(settings(["pulse": odd]).pulse, "\(odd)")
        }
        // The text form, as a file or the clipboard holds it.
        let text = #"{"kind":"pattern","ls":[{"f":"rings","src":"wav(hypot(x - c, y*d)/a - b*t)","v":[12,1,0,1],"op":0,"amt":1,"on":true}],"g":{"level":0,"curve":[1,1,1,1,1,1,1,1,1,1,1,1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1],"pulse":0.5}}"#
        let read = DesignCleaner.design(fromJSON: Data(text.utf8))
        XCTAssertEqual(read?.g.curve, Curve.table(.square))
        XCTAssertEqual(read?.g.pulse, 0.5)
        XCTAssertEqual(read.flatMap { Instrument.geometry(of: $0) }?.key, "rings")
    }

    // MARK: The display

    func testReading() {
        let design = Instrument.presets[0].design
        let reading = Instrument.Reading(design: design, t: 0.3)
        XCTAssertEqual(Instrument.Reading.fieldWidth, 88)
        XCTAssertEqual(Instrument.Reading.fieldHeight, 22)
        XCTAssertEqual(reading.field.count, 88 * 22)
        XCTAssertEqual(reading.lit.count, 88 * 22)
        XCTAssertTrue(reading.canShape)
        XCTAssertEqual(reading.curve.count, 97)
        XCTAssertTrue(reading.trace.isEmpty)
        XCTAssertEqual(reading.curve[0], reading.curve[96], accuracy: 1e-12)
        XCTAssertEqual(reading.curve[24], 1, accuracy: 1e-9)
        XCTAssertEqual(reading.curve[72], -1, accuracy: 1e-9)
        XCTAssertEqual(reading.level, design.g.level)
        XCTAssertEqual(reading.mode, 3)
        XCTAssertEqual(reading.bandWidth, design.g.w)
        // The field is the signal on a grid twice as fine as the LEDs, and "lit" follows the rule of the badge.
        let signal = PatternSignal(layers: design.ls, settings: design.g)
        for (x, y) in [(0, 0), (87, 21), (40, 11), (13, 7)] {
            let v = signal.value((Double(x) + 0.5) / 2 - 0.5, (Double(y) + 0.5) / 2 - 0.5, 0.3)
            XCTAssertEqual(reading.field[y * 88 + x], v)
            XCTAssertEqual(reading.lit[y * 88 + x], PatternRender.lit(v, x / 2, y / 2, design.g))
        }
        // One layer of the curve with gain 1: the field never leaves the range of the curve.
        XCTAssertTrue(reading.field.allSatisfy { $0 >= -1 && $0 <= 1 })
        let share = Double(reading.lit.filter { $0 }.count) / Double(reading.lit.count)
        XCTAssertEqual(share, 0.5, accuracy: 0.15)

        // A preset without a sine layer shows its signal along the marked row.
        let contours = Presets.pattern(named: "Contours")!.design
        let fixed = Instrument.Reading(design: contours, t: 0.3)
        XCTAssertFalse(fixed.canShape)
        XCTAssertTrue(fixed.curve.isEmpty)
        XCTAssertEqual(fixed.trace.count, 133)
        XCTAssertTrue(fixed.trace.allSatisfy { abs($0) <= 2.2 })
        let other = PatternSignal(layers: contours.ls, settings: contours.g)
        XCTAssertEqual(fixed.trace[4], JS.clamp(other.value(4.0 / 3 - 0.5, Double(contours.g.row), 0.3), -2.2, 2.2))
        // A preset of the app that can take the curve shows the sine before it is touched.
        let vortex = Instrument.Reading(design: Presets.first, t: 0)
        XCTAssertTrue(vortex.canShape)
        XCTAssertEqual(vortex.curve.count, 97)

        var slowest = 0.0
        var slowestName = ""
        for (name, design) in Instrument.presets + Presets.patterns.map({ (name: $0.name, design: $0.design) }) {
            let start = Date()
            for i in 0..<5 { _ = Instrument.Reading(design: design, t: Double(i) / 5) }
            let seconds = Date().timeIntervalSince(start) / 5
            if seconds > slowest {
                slowest = seconds
                slowestName = name
            }
        }
        print(String(format: "GOLDEN reading, unoptimised: slowest %.1f ms (%@)", slowest * 1000, slowestName))
    }

    func testLevelIsRescuedOnlyWhenDarkOrFull() {
        var design = Instrument.presets[1].design
        let before = design
        XCTAssertFalse(Instrument.rescueLevel(in: &design))
        XCTAssertEqual(design, before)
        // Dark: no part of the curve is above the level.
        design.g.level = 1.5
        XCTAssertEqual(Instrument.litShare(design), 0)
        XCTAssertTrue(Instrument.rescueLevel(in: &design))
        XCTAssertGreaterThan(Instrument.litShare(design), 0.1)
        XCTAssertLessThan(Instrument.litShare(design), 0.6)
        XCTAssertFalse(Instrument.rescueLevel(in: &design))
        // Full.
        design.g.level = -1.5
        XCTAssertEqual(Instrument.litShare(design), 1)
        XCTAssertTrue(Instrument.rescueLevel(in: &design))
        XCTAssertLessThan(Instrument.litShare(design), 0.6)
        // A flat curve can not be rescued by any level; nothing loops.
        design.g.curve = [Double](repeating: 0, count: 24)
        design.g.level = 0.5
        _ = Instrument.rescueLevel(in: &design)
        XCTAssertTrue(design.g.level >= -2 && design.g.level <= 2)
        for preset in Presets.patterns {
            XCTAssertEqual(Instrument.litShare(preset.design), Frames.share(Frames.of(preset.design)), accuracy: 0.06, preset.name)
        }
    }
}
