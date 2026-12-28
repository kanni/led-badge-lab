import Foundation

/// The three lists of the browser.
enum BrowserTab: String, CaseIterable, Identifiable {
    case pattern
    case solid
    case text

    var id: String { rawValue }

    init(kind: DesignKind) {
        switch kind {
        case .pattern: self = .pattern
        case .solid: self = .solid
        case .text: self = .text
        }
    }

    var kind: DesignKind {
        switch self {
        case .pattern: return .pattern
        case .solid: return .solid
        case .text: return .text
        }
    }

    /// The lettering on the key.
    var title: String {
        switch self {
        case .pattern: return "PATTERN"
        case .solid: return "3D"
        case .text: return "TEXT"
        }
    }

    /// What VoiceOver says.
    var name: String {
        switch self {
        case .pattern: return "Patterns"
        case .solid: return "3D"
        case .text: return "Text"
        }
    }
}

/// What a tap on a tile loads.
enum BrowserTarget {
    case preset(Preset)
    case kept(KeptDesign)
    case shape(String)
    case font(String)
}

/// One tile: a name, what it loads, and the design its picture is made from.
struct BrowserItem: Identifiable {
    /// Also the key of the tile's frames in `BrowserClips`.
    let id: String
    let name: String
    let target: BrowserTarget
    /// Called on the main thread for the still picture and away from it for the moving frames.
    let design: () -> Design
}

struct BrowserSection: Identifiable {
    let id: String
    let title: String
    let items: [BrowserItem]
    /// The row that opens My Designs follows the tiles.
    let hasManage: Bool
}

/// Builds the lists, tells which tile is loaded, and loads one.
enum BrowserCatalog {
    static func sections(for tab: BrowserTab, model: LabModel) -> [BrowserSection] {
        var result: [BrowserSection] = []
        let mine: [BrowserItem] = keptItems(model.kept, kind: tab.kind)
        if !mine.isEmpty {
            result.append(BrowserSection(id: "mine", title: "MY DESIGNS", items: mine, hasManage: true))
        }
        switch tab {
        case .pattern:
            result.append(BrowserSection(id: "instrument", title: "INSTRUMENT", items: instrumentItems(), hasManage: false))
            result.append(BrowserSection(id: "patterns", title: "PATTERNS",
                                         items: presetItems(Presets.patterns), hasManage: false))
        case .solid:
            result.append(BrowserSection(id: "solids", title: "PRESETS",
                                         items: presetItems(Presets.solids), hasManage: false))
            result.append(BrowserSection(id: "shapes", title: "SHAPES", items: shapeItems(), hasManage: false))
        case .text:
            result.append(BrowserSection(id: "styles", title: "STYLES",
                                         items: presetItems(Presets.texts), hasManage: false))
            let title: String = model.design.x.title
            let sample: String = title.isEmpty ? "Hello" : String(title.prefix(12))
            result.append(BrowserSection(id: "fonts", title: "FONTS", items: fontItems(sample: sample), hasManage: false))
        }
        if mine.isEmpty {
            // Nothing kept of this kind: the way to My Designs (keep, import) is still here, at the end.
            result.append(BrowserSection(id: "mine", title: "MY DESIGNS", items: [], hasManage: true))
        }
        return result
    }

    private static func keptItems(_ kept: [KeptDesign], kind: DesignKind) -> [BrowserItem] {
        var items: [BrowserItem] = []
        for entry in kept where entry.design.kind == kind {
            let design: Design = entry.design
            let name: String = entry.name.isEmpty ? "Design" : entry.name
            items.append(BrowserItem(id: "kept:" + entry.id.uuidString, name: name, target: .kept(entry), design: { design }))
        }
        return items
    }

    private static func instrumentItems() -> [BrowserItem] {
        var items: [BrowserItem] = []
        for entry in Instrument.presets {
            let preset = Preset(name: entry.name, design: entry.design)
            let design: Design = entry.design
            items.append(BrowserItem(id: "instrument:" + entry.name, name: entry.name, target: .preset(preset), design: { design }))
        }
        return items
    }

    private static func presetItems(_ presets: [Preset]) -> [BrowserItem] {
        var items: [BrowserItem] = []
        for preset in presets {
            let design: Design = preset.design
            items.append(BrowserItem(id: "preset:" + preset.id, name: preset.name, target: .preset(preset), design: { design }))
        }
        return items
    }

    private static func shapeItems() -> [BrowserItem] {
        var items: [BrowserItem] = []
        for solid in Solid.all {
            let key: String = solid.key
            items.append(BrowserItem(id: "shape:" + key, name: solid.name, target: .shape(key),
                                     design: { Thumbnails.shapeDesign(Solid.named(key)) }))
        }
        return items
    }

    private static func fontItems(sample: String) -> [BrowserItem] {
        var items: [BrowserItem] = []
        for font in PixelFont.all {
            let key: String = font.key
            items.append(BrowserItem(id: "font:" + key + ":" + sample, name: font.name, target: .font(key),
                                     design: { Thumbnails.fontDesign(PixelFont.named(key), text: sample) }))
        }
        return items
    }

    // MARK: Which tile is loaded

    static func loaded(in sections: [BrowserSection], design: Design) -> Set<String> {
        var result: Set<String> = []
        for section in sections {
            for item in section.items where isLoaded(item.target, design: design) {
                result.insert(item.id)
            }
        }
        return result
    }

    static func isLoaded(_ target: BrowserTarget, design: Design) -> Bool {
        switch target {
        case .preset(let preset):
            guard preset.design.isText else { return preset.design.sameLook(as: design) }
            // A text preset is a style, whatever the text says.
            var styled: Design = preset.design
            styled.x.text = design.x.text
            return styled.sameLook(as: design)
        case .kept(let entry):
            let kept: Design = entry.design
            guard kept.sameLook(as: design) else { return false }
            // A shape over "My pattern" brings its pattern along.
            if kept.isSolid && kept.o.bg == "mine" {
                return kept.ls == design.ls && kept.g == design.g
            }
            return true
        case .shape(let key):
            return design.isSolid && design.o.shape == key
        case .font(let key):
            return design.isText && design.x.font == key
        }
    }

    // MARK: Loading

    static func load(_ target: BrowserTarget, into model: LabModel) {
        switch target {
        case .preset(let preset):
            model.choose(preset)
        case .kept(let entry):
            model.open(entry)
        case .shape(let key):
            if model.design.isSolid {
                model.setShape(key)
            } else {
                // From a pattern or a text: show the shape, as one step for Undo.
                model.edit(named: "Choose Shape") { design in
                    design.kind = .solid
                    Editing.setShape(&design.o, key)
                }
            }
        case .font(let key):
            if model.design.isText {
                model.setFont(key)
            } else {
                model.edit(named: "Choose Font") { design in
                    design.kind = .text
                    design.x.font = key
                }
            }
        }
    }
}
