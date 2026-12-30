import Foundation

/// The lists of the library: the user's own designs, and what the app brings for each kind of layer.
enum BrowserTab: String, CaseIterable, Identifiable {
    case mine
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

    /// The kind of layer the list is for. Nil for the user's own designs, which may be of every kind.
    var kind: DesignKind? {
        switch self {
        case .mine: return nil
        case .pattern: return .pattern
        case .solid: return .solid
        case .text: return .text
        }
    }

    /// The lettering on the key.
    var title: String {
        switch self {
        case .mine: return "MY DESIGNS"
        case .pattern: return "PATTERN"
        case .solid: return "3D"
        case .text: return "TEXT"
        }
    }

    /// What VoiceOver says.
    var name: String {
        switch self {
        case .mine: return "My Designs"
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

/// One tile of the library: how it shows, and what it loads.
struct BrowserItem: Identifiable {
    let tile: TileItem
    let target: BrowserTarget

    var id: String { tile.id }

    init(id: String, name: String, target: BrowserTarget, art: @escaping () -> Composition) {
        tile = TileItem(id: id, name: name, art: art)
        self.target = target
    }
}

struct BrowserSection: Identifiable {
    let id: String
    let title: String
    let items: [BrowserItem]

    /// The section as the grid draws it.
    var tiles: TileSection {
        TileSection(id: id, title: title, items: items.map { $0.tile })
    }
}

/// Builds the lists, tells which tile is loaded, and loads one.
enum BrowserCatalog {
    static func sections(for tab: BrowserTab, model: LabModel) -> [BrowserSection] {
        switch tab {
        case .mine:
            return [BrowserSection(id: "mine", title: "", items: keptItems(model.kept))]
        case .pattern:
            return [BrowserSection(id: "instrument", title: "INSTRUMENT", items: instrumentItems()),
                    BrowserSection(id: "patterns", title: "PATTERNS", items: presetItems(Presets.patterns))]
        case .solid:
            return [BrowserSection(id: "solids", title: "PRESETS", items: presetItems(Presets.solids)),
                    shapes()]
        case .text:
            return [BrowserSection(id: "styles", title: "STYLES", items: presetItems(Presets.texts)),
                    fonts(for: model)]
        }
    }

    /// All shapes, as the 3D list and the shape picker show them.
    static func shapes() -> BrowserSection {
        BrowserSection(id: "shapes", title: "SHAPES", items: shapeItems())
    }

    /// All fonts, each showing the start of the user's own text, as the text list and the font picker show them.
    static func fonts(for model: LabModel) -> BrowserSection {
        let title: String = model.design.x.title
        let sample: String = title.isEmpty ? "Hello" : String(title.prefix(12))
        return BrowserSection(id: "fonts", title: "FONTS", items: fontItems(sample: sample))
    }

    private static func keptItems(_ kept: [KeptDesign]) -> [BrowserItem] {
        var items: [BrowserItem] = []
        for entry in kept {
            let art: Composition = entry.art
            let name: String = entry.name.isEmpty ? "Design" : entry.name
            items.append(BrowserItem(id: keptID(entry.id), name: name, target: .kept(entry), art: { art }))
        }
        return items
    }

    /// The id of the tile of a kept design.
    static func keptID(_ id: UUID) -> String {
        "kept:" + id.uuidString
    }

    private static func instrumentItems() -> [BrowserItem] {
        var items: [BrowserItem] = []
        for entry in Instrument.presets {
            let preset = Preset(name: entry.name, design: entry.design)
            let design: Design = entry.design
            items.append(BrowserItem(id: "instrument:" + entry.name, name: entry.name, target: .preset(preset),
                                     art: { Composition(single: design) }))
        }
        return items
    }

    private static func presetItems(_ presets: [Preset]) -> [BrowserItem] {
        var items: [BrowserItem] = []
        for preset in presets {
            let design: Design = preset.design
            items.append(BrowserItem(id: "preset:" + preset.id, name: preset.name, target: .preset(preset),
                                     art: { Composition(single: design) }))
        }
        return items
    }

    private static func shapeItems() -> [BrowserItem] {
        var items: [BrowserItem] = []
        for solid in Solid.all {
            let key: String = solid.key
            items.append(BrowserItem(id: "shape:" + key, name: solid.name, target: .shape(key),
                                     art: { Composition(single: Thumbnails.shapeDesign(Solid.named(key))) }))
        }
        return items
    }

    private static func fontItems(sample: String) -> [BrowserItem] {
        var items: [BrowserItem] = []
        for font in PixelFont.all {
            let key: String = font.key
            items.append(BrowserItem(id: "font:" + key + ":" + sample, name: font.name, target: .font(key),
                                     art: { Composition(single: Thumbnails.fontDesign(PixelFont.named(key), text: sample)) }))
        }
        return items
    }

    // MARK: Which tile is loaded

    static func loaded(in sections: [BrowserSection], model: LabModel) -> Set<String> {
        var result: Set<String> = []
        let art: Composition = model.art
        let design: Design = model.design
        for section in sections {
            for item in section.items where isLoaded(item.target, art: art, design: design) {
                result.insert(item.id)
            }
        }
        return result
    }

    /// A kept design is loaded when everything that shows looks like it. A preset, a shape and a font
    /// are loaded when the layer being edited has them.
    static func isLoaded(_ target: BrowserTarget, art: Composition, design: Design) -> Bool {
        switch target {
        case .preset(let preset):
            return preset.matches(design)
        case .kept(let entry):
            return art.sameLook(as: entry.art)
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
