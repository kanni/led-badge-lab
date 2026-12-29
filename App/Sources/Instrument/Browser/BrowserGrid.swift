import SwiftUI

/// The list of one tab. It works out the tiles and which of them is loaded, and gives all of them the same clock.
struct BrowserList: View {
    let model: LabModel
    let tab: BrowserTab
    let isActive: Bool
    /// False with Reduce Motion: the tiles show still pictures then.
    let moves: Bool

    var body: some View {
        let sections: [BrowserSection] = BrowserCatalog.sections(for: tab, model: model)
        let loaded: Set<String> = BrowserCatalog.loaded(in: sections, design: model.design)
        let paused: Bool = !moves || !isActive
        GeometryReader { proxy in
            // One clock for all tiles, about eight pictures a second.
            TimelineView(.animation(minimumInterval: 0.125, paused: paused)) { timeline in
                BrowserGrid(sections: sections,
                            loaded: loaded,
                            width: proxy.size.width,
                            time: timeline.date.timeIntervalSinceReferenceDate,
                            moves: moves,
                            load: { item in BrowserCatalog.load(item.target, into: model) },
                            manage: { model.sheet = .designs })
            }
        }
    }
}

/// The scrolling grid. Only the tiles on screen exist, so only they are drawn and only their frames are made.
struct BrowserGrid: View {
    let sections: [BrowserSection]
    let loaded: Set<String>
    let width: CGFloat
    let time: Double
    let moves: Bool
    let load: (BrowserItem) -> Void
    let manage: () -> Void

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
    private func sectionView(_ section: BrowserSection) -> some View {
        if section.hasManage {
            Section {
                tiles(section.items)
            } header: {
                BrowserSectionTitle(title: section.title)
            } footer: {
                BrowserManageRow(action: manage)
            }
        } else {
            Section {
                tiles(section.items)
            } header: {
                BrowserSectionTitle(title: section.title)
            }
        }
    }

    private func tiles(_ items: [BrowserItem]) -> some View {
        ForEach(items) { item in
            BrowserTile(item: item,
                        isLoaded: loaded.contains(item.id),
                        time: time,
                        moves: moves,
                        action: { load(item) })
        }
    }
}

/// The small lettering above a group of tiles.
private struct BrowserSectionTitle: View {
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

/// The way to the list where kept designs are renamed, shared, deleted and brought in from a file.
private struct BrowserManageRow: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text("MANAGE MY DESIGNS…")
                    .font(Panel.text(10))
                    .foregroundStyle(Panel.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Panel.dim)
            }
            .padding(.horizontal, 10)
        }
        .buttonStyle(PanelKeyStyle())
        .frame(height: 36)
        .accessibilityLabel(Text("Manage My Designs"))
        .accessibilityHint(Text("Rename, share, delete or import designs"))
        .accessibilityShowsLargeContentViewer {
            Text("Manage My Designs")
        }
    }
}

/// One tile: the picture on black glass and the name below it. A tap loads it; the loaded one has a lit border.
private struct BrowserTile: View {
    let item: BrowserItem
    let isLoaded: Bool
    let time: Double
    let moves: Bool
    let action: () -> Void
    @Environment(\.ledTint) private var tint

    /// The moving frame for now. Until the frames are made, and when nothing may move, the still picture,
    /// which is there at once: a tile is never empty.
    private func picture() -> Frame {
        let store: BrowserClips = BrowserClips.shared
        if moves, let clip = store.clip(for: item.id, at: time, design: item.design) {
            return clip.frame(at: time, moves: true)
        }
        return store.still(for: item.id, design: item.design)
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
        .buttonStyle(BrowserTileStyle(isLoaded: isLoaded))
        .accessibilityLabel(Text(item.name))
        .accessibilityValue(Text(isLoaded ? "loaded" : ""))
        .accessibilityAddTraits(isLoaded ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Text(item.name)
        }
    }
}

/// The key cap under a tile, with a border in the LED colour around the loaded one.
private struct BrowserTileStyle: ButtonStyle {
    let isLoaded: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(PanelKeyFace(isPressed: configuration.isPressed))
            .overlay { BrowserTileBorder(isLoaded: isLoaded) }
            .contentShape(Rectangle())
    }
}

private struct BrowserTileBorder: View {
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
