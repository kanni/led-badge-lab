import SwiftUI

/// The list of one tab of the library. It works out the tiles and which of them is loaded.
struct BrowserList: View {
    let model: LabModel
    let tab: BrowserTab
    let isActive: Bool
    /// False with Reduce Motion: the tiles show still pictures then.
    let moves: Bool
    /// For the user's own designs: each tile can be deleted, and a tap edits it in place of opening it.
    var isEditing = false
    var onEdit: (KeptDesign) -> Void = { _ in }
    var onDelete: (KeptDesign) -> Void = { _ in }

    var body: some View {
        BrowserTiles(model: model,
                     sections: BrowserCatalog.sections(for: tab, model: model),
                     isActive: isActive,
                     moves: moves,
                     isEditing: isEditing,
                     onEdit: onEdit,
                     onDelete: onDelete)
    }
}

/// Sections of the library as a grid: a tap loads a tile, and the loaded ones are lit.
/// All tiles share one clock.
struct BrowserTiles: View {
    let model: LabModel
    let sections: [BrowserSection]
    let isActive: Bool
    let moves: Bool
    var isEditing = false
    var onEdit: (KeptDesign) -> Void = { _ in }
    var onDelete: (KeptDesign) -> Void = { _ in }

    var body: some View {
        let tiles: [TileSection] = sections.map { $0.tiles }
        let loaded: Set<String> = BrowserCatalog.loaded(in: sections, model: model)
        let paused: Bool = !moves || !isActive
        GeometryReader { proxy in
            // One clock for all tiles, about eight pictures a second.
            TimelineView(.animation(minimumInterval: 0.125, paused: paused)) { timeline in
                TileGrid(sections: tiles,
                         loaded: loaded,
                         width: proxy.size.width,
                         time: timeline.date.timeIntervalSinceReferenceDate,
                         moves: moves,
                         isEditing: isEditing,
                         onTap: { tile in load(tile) },
                         onEdit: { tile in edit(tile, with: onEdit) },
                         onDelete: { tile in edit(tile, with: onDelete) })
            }
        }
    }

    private func target(of tile: TileItem) -> BrowserTarget? {
        for section in sections {
            if let item = section.items.first(where: { $0.id == tile.id }) { return item.target }
        }
        return nil
    }

    private func load(_ tile: TileItem) {
        guard let target = target(of: tile) else { return }
        BrowserCatalog.load(target, into: model)
    }

    /// Only the user's own designs can be edited.
    private func edit(_ tile: TileItem, with action: (KeptDesign) -> Void) {
        guard let target = target(of: tile), case .kept(let entry) = target else { return }
        action(entry)
    }
}
