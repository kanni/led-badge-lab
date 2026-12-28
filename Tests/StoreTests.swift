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
        let text = "{\"version\":1,\"design\":{\"kind\":\"3d\",\"o\":{\"shape\":\"nope\",\"size\":99,\"num\":3}},\"kept\":[5,{\"id\":\"x\",\"design\":{\"kind\":\"pattern\",\"g\":{\"n\":\"A\"}}},{\"design\":null}],\"careful\":\"yes\"}"
        guard let state = Store.state(from: Data(text.utf8)) else { return XCTFail("Should load") }
        XCTAssertEqual(state.design.kind, .solid)
        XCTAssertEqual(state.design.o.shape, "cube")
        XCTAssertEqual(state.design.o.size, 2.85)
        XCTAssertEqual(state.design.o.num, 3)
        XCTAssertEqual(state.kept.count, 1)
        XCTAssertEqual(state.kept[0].name, "A")
        XCTAssertFalse(state.careful)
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

    func testDesignFiles() {
        let design = Presets.first.mixed(with: Presets.solids[10].design)
        let data = DesignFile.data(for: design)
        XCTAssertEqual(DesignFile.design(from: data), design)
        XCTAssertNil(DesignFile.design(from: Data("{\"messages\":[]}".utf8)), "a Badge Magic file is not a design")
        XCTAssertNil(DesignFile.design(from: Data("nonsense".utf8)))
        XCTAssertNotNil(DesignFile.design(from: Data("{\"kind\":\"pattern\",\"ls\":[]}".utf8)))
    }
}
