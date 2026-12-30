import Foundation

/// A design the user kept, with its own name. It may have several layers.
struct KeptDesign: Identifiable, Equatable {
    let id: UUID
    var art: Composition

    /// A 3D shape with a pattern behind it is kept as two layers.
    init(id: UUID = UUID(), design: Design) {
        self.id = id
        art = Composition(lifting: design)
    }

    init(id: UUID = UUID(), art: Composition) {
        self.id = id
        self.art = art
    }

    /// The front layer.
    var design: Design { art.front }

    var name: String {
        get { art.name }
        set { art.name = DesignCleaner.word(newValue) }
    }
}

/// Everything the app remembers between starts.
struct AppState: Equatable {
    var art = Composition(single: Presets.first)
    /// The place of the layer that is being edited. Whoever reads it keeps it inside the stack.
    var selected = 0
    var kept: [KeptDesign] = []
    var careful = false
    var hasSent = false
    var hasTurned = false
    var ledTint = LEDTint.yellow
    /// The firmware of the user's badge. The app follows what it finds when it connects.
    var firmware = Firmware.original
    /// The ids of the app's modes that the user switched off.
    var disabledModes: Set<String> = []

    static let maxKept = 100
    static let maxDisabledModes = 32

    /// The layer that is being edited.
    var design: Design {
        get { art[selectedLayer] }
        set { art[selectedLayer] = newValue }
    }

    /// `selected`, kept inside the stack.
    var selectedLayer: Int {
        min(max(selected, 0), art.layers.count - 1)
    }
}

/// The app's file: versioned JSON in Application Support, written in one step so that it is never half saved.
final class Store {
    static let version = 1

    enum LoadResult {
        case none
        case state(AppState)
        case broken
    }

    private struct File: Encodable {
        struct Kept: Encodable {
            let id: String
            let design: Design
            let layers: [Design]?
            let title: String?
        }

        let version: Int
        /// The layer that is being edited. Older versions of the app read only this.
        let design: Design
        let layers: [Design]?
        let selected: Int?
        let title: String?
        let kept: [Kept]
        let careful: Bool
        let hasSent: Bool
        let hasTurned: Bool
        let ledTint: String
        let firmware: String
        let disabledModes: [String]?
    }

    let url: URL

    init(directory: URL? = nil) {
        let base = directory
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        url = base.appendingPathComponent("LEDLab", isDirectory: true).appendingPathComponent("state.json")
    }

    func load() -> LoadResult {
        guard FileManager.default.fileExists(atPath: url.path) else { return .none }
        guard let data = try? Data(contentsOf: url), let state = Store.state(from: data) else {
            // Keep the unreadable file for a later look, and start clean.
            let aside = url.deletingLastPathComponent().appendingPathComponent("state-unreadable.json")
            try? FileManager.default.removeItem(at: aside)
            try? FileManager.default.moveItem(at: url, to: aside)
            return .broken
        }
        return .state(state)
    }

    /// Reads a state. Every design is checked value by value, so odd data can not get in.
    static func state(from data: Data) -> AppState? {
        guard data.count < 4_000_000,
              let root = MiniJSON.parse(data) as? [String: Any],
              let version = root["version"] as? Int, version >= 1,
              root["design"] is [String: Any] else { return nil }
        var state = AppState()
        (state.art, state.selected) = StoredLayers.read(root)
        for item in (root["kept"] as? [Any] ?? []).prefix(AppState.maxKept) {
            guard let entry = item as? [String: Any], entry["design"] is [String: Any] else { continue }
            let id = (entry["id"] as? String).flatMap { UUID(uuidString: $0) } ?? UUID()
            if state.kept.contains(where: { $0.id == id }) { continue }
            state.kept.append(KeptDesign(id: id, art: StoredLayers.read(entry).art))
        }
        state.careful = root["careful"] as? Bool ?? false
        state.hasSent = root["hasSent"] as? Bool ?? false
        state.hasTurned = root["hasTurned"] as? Bool ?? false
        state.ledTint = (root["ledTint"] as? String).flatMap { LEDTint(rawValue: $0) } ?? .yellow
        state.firmware = (root["firmware"] as? String).flatMap { Firmware(rawValue: $0) } ?? .original
        for item in (root["disabledModes"] as? [Any] ?? []).prefix(AppState.maxDisabledModes) {
            guard let mode = item as? String, !mode.isEmpty, mode.count <= 32 else { continue }
            state.disabledModes.insert(mode)
        }
        return state
    }

    static func data(for state: AppState) throws -> Data {
        let plain = state.art.isPlain
        let modes: [String] = state.disabledModes.filter { !$0.isEmpty && $0.count <= 32 }.sorted()
        let file = File(version: version, design: state.design,
                        layers: plain ? nil : state.art.layers,
                        selected: plain ? nil : state.selectedLayer,
                        title: plain ? nil : state.art.title,
                        kept: state.kept.map { kept in
                            let plain = kept.art.isPlain
                            return File.Kept(id: kept.id.uuidString, design: kept.design,
                                             layers: plain ? nil : kept.art.layers, title: plain ? nil : kept.art.title)
                        },
                        careful: state.careful, hasSent: state.hasSent, hasTurned: state.hasTurned,
                        ledTint: state.ledTint.rawValue, firmware: state.firmware.rawValue,
                        disabledModes: modes.isEmpty ? nil : Array(modes.prefix(AppState.maxDisabledModes)))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(file)
    }

    func save(_ state: AppState) throws {
        let data = try Store.data(for: state)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}

extension Composition {
    /// One layer that mixes the usual way. It is written as a design alone, as before there were layers.
    var isPlain: Bool {
        isSingle && front.mix == LayerMix()
    }
}

/// Layers as the app's file and a design file hold them, next to the one design that older versions read.
private enum StoredLayers {
    /// The layers under "layers" if there are any, otherwise the design under "design". Every design is cleaned.
    /// A 3D shape that still has a pattern behind it becomes two layers. Also returns the layer to edit.
    static func read(_ entry: [String: Any]) -> (art: Composition, selected: Int) {
        let stored: [Any] = (entry["layers"] as? [Any] ?? []).filter { $0 is [String: Any] }
        guard !stored.isEmpty else {
            let art = Composition(lifting: DesignCleaner.clean(entry["design"]))
            return (art, art.layers.count - 1)
        }
        let layers: [Design] = stored.prefix(Composition.maxLayers).map { DesignCleaner.clean($0) }
        var art = Composition(layers: layers, title: DesignCleaner.word(entry["title"]))
        var selected = entry["selected"] as? Int ?? layers.count - 1
        selected = min(max(selected, 0), layers.count - 1)
        selected = art.normalize(selected: selected)
        return (art, selected)
    }
}

/// Reads what version 2 of the app, which was a web page, kept in its web storage.
enum LegacyImport {
    /// `main` is the text stored under "led-lab-1", `pace` under "ledlab-pace" and `ui` under "ledlab-ui".
    static func state(main: String?, pace: String?, ui: String?) -> AppState? {
        guard let main = main, main.utf8.count < 2_000_000,
              let root = MiniJSON.parse(main) as? [String: Any],
              root["S"] is [String: Any] else { return nil }
        var state = AppState()
        state.art = Composition(lifting: DesignCleaner.clean(root["S"]))
        state.selected = state.art.layers.count - 1
        let kept = Array((root["favs"] as? [Any] ?? []).prefix(24))
        for (i, item) in kept.enumerated() where item is [String: Any] {
            var design = DesignCleaner.clean(item)
            if design.name.isEmpty { design.name = "Design \(kept.count - i)" }
            state.kept.append(KeptDesign(design: design))
        }
        state.careful = pace == "careful"
        if let ui = ui, ui.utf8.count < 100_000, let flags = MiniJSON.parse(ui) as? [String: Any] {
            state.hasSent = flags["sent"] as? Bool ?? false
            state.hasTurned = flags["dragged"] as? Bool ?? false
        }
        return state
    }
}

/// A design as a file that can be shared and opened again.
enum DesignFile {
    static func data(for design: Design) -> Data {
        struct File: Encodable {
            let app = "LED Lab"
            let version = 1
            let design: Design
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (try? encoder.encode(File(design: design))) ?? Data()
    }

    /// One layer that mixes the usual way gives the same file as its design. Otherwise the file also holds
    /// all layers; "design" is the front one, for versions of the app that know no layers.
    static func data(for composition: Composition) -> Data {
        guard !composition.isPlain else { return data(for: composition.front) }
        struct File: Encodable {
            let app = "LED Lab"
            let version = 1
            let design: Design
            let layers: [Design]
            let title: String
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let file = File(design: composition.front, layers: composition.layers, title: composition.title)
        return (try? encoder.encode(file)) ?? Data()
    }

    /// Reads a design file with all its layers. Nil if the file holds something else, such as a Badge Magic file.
    static func composition(from data: Data) -> Composition? {
        guard data.count < 1_000_000,
              let root = MiniJSON.parse(data) as? [String: Any] else { return nil }
        if let inner = root["design"] as? [String: Any] {
            guard isDesign(inner) else { return nil }
            return StoredLayers.read(root).art
        }
        guard isDesign(root) else { return nil }
        return Composition(lifting: DesignCleaner.clean(root))
    }

    private static func isDesign(_ inner: [String: Any]) -> Bool {
        inner["kind"] is String && (inner["ls"] is [Any] || inner["o"] is [String: Any])
    }

    /// Reads the one design of a design file, as it is: the front layer if the file has several. Nil if the file holds something else, such as a Badge Magic file.
    static func design(from data: Data) -> Design? {
        guard data.count < 1_000_000,
              let root = MiniJSON.parse(data) as? [String: Any] else { return nil }
        let inner = root["design"] as? [String: Any] ?? root
        guard inner["kind"] is String, inner["ls"] is [Any] || inner["o"] is [String: Any] else { return nil }
        return DesignCleaner.clean(inner)
    }
}
