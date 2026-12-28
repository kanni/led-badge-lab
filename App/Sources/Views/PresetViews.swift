import SwiftUI

/// A preset, shape or kept design as a small picture with its name.
/// Custom, because the picture is a dot matrix. The rest is a plain system button.
struct DesignTile: View {
    let name: String
    let frame: Frame?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                LEDThumbnail(frame: frame)
                    .overlay {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(.tint, lineWidth: 2.5)
                                .padding(-3.5)
                        }
                    }
                Text(name)
                    .font(.caption)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            .padding(4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The presets of the current kind in one row that scrolls sideways, starting with a random design.
struct PresetStrip: View {
    let model: LabModel
    @ScaledMetric(relativeTo: .caption) private var tileWidth = 104.0

    var body: some View {
        let presets = Presets.all(for: model.design.kind)
        let selected = model.selectedPreset?.id
        ScrollViewReader { scroller in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 6) {
                    randomTile
                        .frame(width: tileWidth)
                    ForEach(presets) { preset in
                        DesignTile(name: preset.name,
                                   frame: model.thumbnails.frame(for: preset.id) { preset.design },
                                   isSelected: preset.id == selected) {
                            model.choose(preset)
                        }
                        .frame(width: tileWidth)
                        .id(preset.id)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .onChange(of: selected) { _, id in
                if let id = id {
                    withAnimation { scroller.scrollTo(id, anchor: .center) }
                }
            }
        }
    }

    private var randomTile: some View {
        Button {
            model.surprise()
        } label: {
            VStack(spacing: 5) {
                // An invisible thumbnail gives the tile the size of its neighbours.
                LEDThumbnail(frame: nil)
                    .hidden()
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(.fill.tertiary)
                    }
                    .overlay {
                        if model.isThinking {
                            ProgressView()
                        } else {
                            Image(systemName: "dice")
                                .font(.title3)
                                .foregroundStyle(.tint)
                        }
                    }
                Text("Random")
                    .font(.caption)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            .padding(4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.isThinking)
        .accessibilityLabel("Random Design")
    }
}

/// All presets of the current kind in a grid.
struct PresetsSheet: View {
    let model: LabModel
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    var body: some View {
        let all = Presets.all(for: model.design.kind)
        let presets = search.isEmpty ? all : all.filter { $0.name.localizedCaseInsensitiveContains(search) }
        let selected = model.selectedPreset?.id
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 12) {
                    ForEach(presets) { preset in
                        DesignTile(name: preset.name,
                                   frame: model.thumbnails.frame(for: preset.id) { preset.design },
                                   isSelected: preset.id == selected) {
                            model.choose(preset)
                            dismiss()
                        }
                    }
                }
                .padding()
            }
            .overlay {
                if presets.isEmpty {
                    ContentUnavailableView.search(text: search)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(model.design.isText ? "Text Styles" : model.design.isSolid ? "3D Presets" : "Pattern Presets")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .automatic))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// All 3D shapes in a grid.
struct ShapesSheet: View {
    let model: LabModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 12) {
                    ForEach(Solid.all, id: \.key) { solid in
                        DesignTile(name: solid.name,
                                   frame: model.thumbnails.frame(for: "shape:" + solid.key) { Thumbnails.shapeDesign(solid) },
                                   isSelected: solid.key == model.design.o.shape) {
                            model.setShape(solid.key)
                            dismiss()
                        }
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Shape")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
