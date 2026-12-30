import XCTest

final class StoreTests: XCTestCase {
    private func temporaryStore() -> Store {
        Store(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }

    func testSaveAndLoad() throws {
        let store = temporaryStore()
        if case .none = store.load() {} else { XCTFail("A new store must be empty") }
        var state = AppState()
        state.design = Presets.first.mixed(with: Presets.solids[3].design)
        state.kept = [KeptDesign(design: Presets.patterns[8].design), KeptDesign(design: Presets.solids[22].design)]
        state.kept[0].name = "Mine"
        state.careful = true
        state.ledTint = .blue
        state.hasSent = true
        try store.save(state)
        guard case .state(let loaded) = store.load() else { return XCTFail("Could not load") }
        XCTAssertEqual(loaded, state)
        XCTAssertEqual(loaded.kept[0].name, "Mine")
    }

    func testAnUnreadableFileStartsClean() throws {
        let store = temporaryStore()
        try FileManager.default.createDirectory(at: store.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        for text in ["", "not json", "[1,2]", "{\"version\":1}", "{\"design\":{}}"] {
            try Data(text.utf8).write(to: store.url)
            if case .broken = store.load() {} else { XCTFail("\"\(text)\" should count as unreadable") }
            if case .none = store.load() {} else { XCTFail("The unreadable file should be moved aside") }
        }
    }

    func testOddValuesInAFileAreReplaced() {
        let text = "{\"version\":1,\"design\":{\"kind\":\"3d\",\"o\":{\"shape\":\"nope\",\"size\":99,\"num\":3}},\"kept\":[5,{\"id\":\"x\",\"design\":{\"kind\":\"pattern\",\"g\":{\"n\":\"A\"}}},{\"design\":null}],\"careful\":\"yes\",\"ledTint\":\"plaid\"}"
        guard let state = Store.state(from: Data(text.utf8)) else { return XCTFail("Should load") }
        XCTAssertEqual(state.design.kind, .solid)
        XCTAssertEqual(state.design.o.shape, "cube")
        XCTAssertEqual(state.design.o.size, 2.85)
        XCTAssertEqual(state.design.o.num, 3)
        XCTAssertEqual(state.kept.count, 1)
        XCTAssertEqual(state.kept[0].name, "A")
        XCTAssertFalse(state.careful)
        XCTAssertEqual(state.ledTint, .yellow)
    }

    func testTakingOverTheWebVersionsStorage() {
        // What version 2 wrote under "led-lab-1": the open design S and the kept designs.
        let presets = Fixtures.map("presets")
        let pattern = (presets["pattern"] as? [[String: Any]] ?? [])[8]["design"] as? [String: Any] ?? [:]
        let solid = (presets["solid"] as? [[String: Any]] ?? [])[4]["design"] as? [String: Any] ?? [:]
        var unnamed = pattern
        unnamed["g"] = ["level": 0.5]
        let stored: [String: Any] = ["S": solid, "favs": [pattern, ["kind": "3d", "o": solid["o"] ?? [:]], unnamed, "junk"]]
        let main = String(data: try! JSONSerialization.data(withJSONObject: stored), encoding: .utf8)
        let state = LegacyImport.state(main: main, pace: "careful", ui: "{\"sent\":true,\"open\":{\"adjust\":true}}")
        XCTAssertEqual(state?.design.kind, .solid)
        XCTAssertEqual(state?.design.o.shape, "spiral")
        XCTAssertEqual(state?.design.name, "Spiral flight")
        XCTAssertEqual(state?.kept.map { $0.name }, ["Plasma", "Spiral flight", "Design 2"])
        XCTAssertEqual(state?.kept[0].design.ls.count, 3)
        XCTAssertEqual(state?.careful, true)
        XCTAssertEqual(state?.hasSent, true)
        XCTAssertEqual(state?.hasTurned, false)

        XCTAssertNil(LegacyImport.state(main: nil, pace: nil, ui: nil))
        XCTAssertNil(LegacyImport.state(main: "", pace: nil, ui: nil))
        XCTAssertNil(LegacyImport.state(main: "{\"S\":5}", pace: nil, ui: nil))
        XCTAssertNil(LegacyImport.state(main: "{{{", pace: nil, ui: "{{{"))
        XCTAssertNotNil(LegacyImport.state(main: "{\"S\":{}}", pace: nil, ui: "{{{"))
    }

    func testNumbersAreReadExactly() {
        // JSONSerialization can be off by the last digit. These must come back exactly.
        for value in [0.35, 2.675, 0.0005, 8.345, 0.1, 1e-7, 123456.789, -0.55, 3.03, 0.030025934102013718] {
            let text = "{\"v\":\(value)}"
            let read = (MiniJSON.parse(text) as? [String: Any])?["v"] as? Double
            XCTAssertEqual(read, value, text)
        }
        let odd = MiniJSON.parse("{\"a\":[true,false,null,-1.5e2,\"x\\n\\u00e9\\ud83d\\ude00\\\"\"],\"b\":{}}") as? [String: Any]
        let list = odd?["a"] as? [Any]
        XCTAssertEqual(list?.count, 5)
        XCTAssertEqual(list?[0] as? Bool, true)
        XCTAssertEqual(list?[3] as? Double, -150)
        XCTAssertEqual(list?[4] as? String, "x\né😀\"")
        XCTAssertTrue(list?[2] is NSNull)
        for bad in ["", "{", "[1,]", "{\"a\":}", "tru", "1 2", "\"abc", "{\"a\":1,}", "01x", "[" + String(repeating: "[", count: 100)] {
            XCTAssertNil(MiniJSON.parse(bad), bad)
        }
        // A saved design keeps the look of its preset through any number of saves.
        var state = AppState()
        for preset in Presets.patterns + Presets.solids {
            state.design = Presets.first.mixed(with: preset.design)
            guard let data = try? Store.data(for: state), let again = Store.state(from: data) else { return XCTFail(preset.name) }
            // A shape with a pattern behind it comes back as two layers: the pattern, then the shape.
            XCTAssertEqual(again.art, Composition(lifting: state.design), preset.name)
            XCTAssertEqual(again.design, Composition(lifting: state.design).front, preset.name)
        }
    }

    func testDesignFiles() {
        let design = Presets.first.mixed(with: Presets.solids[10].design)
        let data = DesignFile.data(for: design)
        XCTAssertEqual(DesignFile.design(from: data), design)
        XCTAssertNil(DesignFile.design(from: Data("{\"messages\":[]}".utf8)), "a Badge Magic file is not a design")
        XCTAssertNil(DesignFile.design(from: Data("nonsense".utf8)))
        XCTAssertNotNil(DesignFile.design(from: Data("{\"kind\":\"pattern\",\"ls\":[]}".utf8)))
    }
}
