import Foundation

/// A design the user kept, with its own name.
struct KeptDesign: Identifiable, Equatable {
    let id: UUID
    var design: Design

    init(id: UUID = UUID(), design: Design) {
        self.id = id
        self.design = design
    }

    var name: String {
        get { design.name }
        set { design.name = DesignCleaner.word(newValue) }
    }
}

/// Everything the app remembers between starts.
struct AppState: Equatable {
    var design = Presets.first
    var kept: [KeptDesign] = []
    var careful = false
    var hasSent = false
    var hasTurned = false
    var ledTint = LEDTint.yellow
    /// The firmware of the user's badge. The app follows what it finds when it connects.
    var firmware = Firmware.original

    static let maxKept = 100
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
        state.design = DesignCleaner.clean(root["design"])
        for item in (root["kept"] as? [Any] ?? []).prefix(AppState.maxKept) {
            guard let entry = item as? [String: Any], entry["design"] is [String: Any] else { continue }
            let id = (entry["id"] as? String).flatMap { UUID(uuidString: $0) } ?? UUID()
            if state.kept.contains(where: { $0.id == id }) { continue }
            state.kept.append(KeptDesign(id: id, design: DesignCleaner.clean(entry["design"])))
        }
        state.careful = root["careful"] as? Bool ?? false
        state.hasSent = root["hasSent"] as? Bool ?? false
        state.hasTurned = root["hasTurned"] as? Bool ?? false
        state.ledTint = (root["ledTint"] as? String).flatMap { LEDTint(rawValue: $0) } ?? .yellow
        state.firmware = (root["firmware"] as? String).flatMap { Firmware(rawValue: $0) } ?? .original
        return state
    }

    static func data(for state: AppState) throws -> Data {
        let file = File(version: version, design: state.design,
                        kept: state.kept.map { File.Kept(id: $0.id.uuidString, design: $0.design) },
                        careful: state.careful, hasSent: state.hasSent, hasTurned: state.hasTurned,
                        ledTint: state.ledTint.rawValue, firmware: state.firmware.rawValue)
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

/// Reads what version 2 of the app, which was a web page, kept in its web storage.
enum LegacyImport {
    /// `main` is the text stored under "led-lab-1", `pace` under "ledlab-pace" and `ui` under "ledlab-ui".
    static func state(main: String?, pace: String?, ui: String?) -> AppState? {
        guard let main = main, main.utf8.count < 2_000_000,
              let root = MiniJSON.parse(main) as? [String: Any],
              root["S"] is [String: Any] else { return nil }
        var state = AppState()
        state.design = DesignCleaner.clean(root["S"])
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

    /// Reads a design file. Nil if the file holds something else, such as a Badge Magic file.
    static func design(from data: Data) -> Design? {
        guard data.count < 1_000_000,
              let root = MiniJSON.parse(data) as? [String: Any] else { return nil }
        let inner = root["design"] as? [String: Any] ?? root
        guard inner["kind"] is String, inner["ls"] is [Any] || inner["o"] is [String: Any] else { return nil }
        return DesignCleaner.clean(inner)
    }
}
