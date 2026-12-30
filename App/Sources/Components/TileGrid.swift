import SwiftUI

/// One tile of a grid: its name and what its picture is made from.
struct TileItem: Identifiable {
    /// Also the key of the tile's frames in `TileClips`.
    let id: String
    let name: String
    /// Called on the main thread for the still picture and away from it for the moving frames.
    let art: () -> Composition
}

/// A group of tiles with a caption above it.
struct TileSection: Identifiable {
    let id: String
    /// Empty for a group without a caption.
    let title: String
    let items: [TileItem]
}

/// The scrolling grid of every screen where one of several pictures is chosen.
/// Only the tiles on screen exist, so only they are drawn and only their frames are made.
struct TileGrid: View {
    let sections: [TileSection]
    /// The ids of the tiles with a lit border.
    let loaded: Set<String>
    let width: CGFloat
    /// The clock all tiles share, in seconds.
    let time: Double
    /// False with Reduce Motion: the tiles show still pictures then.
    let moves: Bool
    /// While editing, each tile carries a key that deletes it, and a tap edits it in place of choosing it.
    var isEditing = false
    let onTap: (TileItem) -> Void
    var onEdit: (TileItem) -> Void = { _ in }
    var onDelete: (TileItem) -> Void = { _ in }

    /// Three in a row on a phone held upright, more where there is room.
    private var columns: [GridItem] {
        if width < 500 {
            let column = GridItem(.flexible(minimum: 60), spacing: 8, alignment: .top)
            return [column, column, column]
        }
        return [GridItem(.adaptive(minimum: 104), spacing: 8, alignment: .top)]
    }

    var body: some View {
        ScrollView(.vertical) {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(sections) { section in
                    sectionView(section)
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
    }

    @ViewBuilder
    private func sectionView(_ section: TileSection) -> some View {
        if section.title.isEmpty {
            tiles(section.items)
        } else {
            Section {
                tiles(section.items)
            } header: {
                TileSectionTitle(title: section.title)
            }
        }
    }

    private func tiles(_ items: [TileItem]) -> some View {
        ForEach(items) { item in
            Tile(item: item,
                 isLoaded: loaded.contains(item.id),
                 time: time,
                 moves: moves,
                 isEditing: isEditing,
                 action: { tap(item) },
                 delete: { onDelete(item) })
        }
    }

    private func tap(_ item: TileItem) {
        if isEditing {
            onEdit(item)
        } else {
            onTap(item)
        }
    }
}

/// The small lettering above a group of tiles.
struct TileSectionTitle: View {
    let title: String
    @Environment(\.ledTint) private var tint

    var body: some View {
        Text(title)
            .font(Panel.text(10))
            .kerning(1.6)
            .foregroundStyle(tint.color(0.75, white: 0.2))
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 2)
            .padding(.top, 10)
            .accessibilityAddTraits(.isHeader)
    }
}

/// One tile: the picture on black glass and the name below it. The loaded one has a lit border.
struct Tile: View {
    let item: TileItem
    let isLoaded: Bool
    let time: Double
    let moves: Bool
    var isEditing = false
    let action: () -> Void
    var delete: () -> Void = {}
    @Environment(\.ledTint) private var tint

    /// The moving frame for now. Until the frames are made, and when nothing may move, the still picture,
    /// which is there at once: a tile is never empty.
    private func picture() -> Frame {
        let store: TileClips = TileClips.shared
        if moves, let clip = store.clip(for: item.id, at: time, art: item.art) {
            return clip.frame(at: time, moves: true)
        }
        return store.still(for: item.id, art: item.art)
    }

    var body: some View {
        // Read here, so that this tile is drawn again when its moving frames arrive.
        let frame: Frame = picture()
        Button(action: action) {
            VStack(spacing: 4) {
                LEDThumbnail(frame: frame)
                Text(item.name)
                    .font(Panel.text(11, weight: isLoaded ? .bold : .medium))
                    .foregroundStyle(isLoaded ? Panel.lit(tint) : Panel.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
            }
            .padding(5)
        }
        .buttonStyle(TileStyle(isLoaded: isLoaded))
        .accessibilityLabel(Text(item.name))
        .accessibilityValue(Text(isLoaded ? "loaded" : ""))
        .accessibilityHint(Text(isEditing ? "Opens renaming, sharing and deleting" : ""))
        .accessibilityAddTraits(isLoaded ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Text(item.name)
        }
        .overlay(alignment: .topLeading) {
            if isEditing {
                TileDeleteKey(name: item.name, action: delete)
            }
        }
    }
}

/// The small round key on the corner of a tile that is being edited.
private struct TileDeleteKey: View {
    let name: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 9, weight: .heavy))
                .foregroundStyle(Panel.sendText)
                .frame(width: 20, height: 20)
                .background(Panel.sendFace, in: Circle())
                .overlay { Circle().strokeBorder(Color.black.opacity(0.5), lineWidth: 1) }
                .frame(width: 34, height: 34, alignment: .topLeading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .offset(x: -5, y: -5)
        .accessibilityLabel(Text("Delete \(name)"))
    }
}

/// The key cap under a tile, with a border in the LED colour around the loaded one.
private struct TileStyle: ButtonStyle {
    let isLoaded: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(PanelKeyFace(isPressed: configuration.isPressed))
            .overlay { TileBorder(isLoaded: isLoaded) }
            .contentShape(Rectangle())
    }
}

private struct TileBorder: View {
    let isLoaded: Bool
    @Environment(\.ledTint) private var tint

    var body: some View {
        if isLoaded {
            RoundedRectangle(cornerRadius: Panel.corner, style: .continuous)
                .strokeBorder(tint.on, lineWidth: 2)
                .shadow(color: tint.on.opacity(0.6), radius: 3)
                .allowsHitTesting(false)
        }
    }
}
