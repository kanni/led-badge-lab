import SwiftUI

/// The Create tab: the instrument with the layers of the design, under a title bar with the design's name
/// and the keys for Undo, Redo, keeping and sharing. The screens with every setting are pushed onto it.
///
/// On a wide screen the badge and the display stay on the left, beside the title bar and whatever is pushed.
struct CreateTab: View {
    @Bindable var model: LabModel
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// What the knobs tell the display. Kept here, because on a wide screen the two are in different panes.
    @State private var state = PanelState()

    init(model: LabModel) {
        _model = Bindable(wrappedValue: model)
    }

    private var title: String {
        let name: String = model.art.name
        return name.isEmpty ? "LED Lab" : name
    }

    var body: some View {
        GeometryReader { proxy in
            layout(size: proxy.size)
        }
        .background(Panel.background.ignoresSafeArea())
        .sheet(item: $model.sheet) { kind in
            sheet(kind)
        }
        .onChange(of: model.design.kind) { _, _ in
            // The screens that are open belong to the other kind of layer.
            if !model.path.isEmpty { model.path = [] }
        }
    }

    private func layout(size: CGSize) -> some View {
        let wide: Bool = InstrumentLayout.isWide(size, verticalSizeClass: verticalSizeClass)
        return HStack(spacing: 0) {
            if wide {
                InstrumentSidePane(model: model, state: state, content: .design)
                    .frame(width: InstrumentLayout.sideWidth(in: size))
                Divider()
                    .ignoresSafeArea()
            }
            stack(wide: wide)
        }
        .environment(\.showsChrome, !wide)
    }

    private func stack(wide: Bool) -> some View {
        NavigationStack(path: $model.path) {
            instrument(wide: wide)
                .panelScreen(title)
                .toolbar {
                    ToolbarItemGroup(placement: .topBarLeading) {
                        undoKey
                        redoKey
                    }
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        keepKey
                        shareKey
                    }
                }
                .navigationDestination(for: Route.self) { route in
                    DetailScreen(model: model, route: route)
                }
        }
    }

    /// The whole instrument on a phone; on a wide screen its controls, with the badge and the display beside them.
    @ViewBuilder
    private func instrument(wide: Bool) -> some View {
        if wide {
            InstrumentControlsPane(model: model, state: state, content: .design)
        } else {
            InstrumentColumn(model: model, state: state, content: .design)
        }
    }

    // MARK: Title bar

    private var undoKey: some View {
        Button {
            model.undo()
        } label: {
            Image(systemName: "arrow.uturn.backward")
        }
        .disabled(!model.canUndo)
        .accessibilityLabel(Text("Undo"))
    }

    private var redoKey: some View {
        Button {
            model.redo()
        } label: {
            Image(systemName: "arrow.uturn.forward")
        }
        .disabled(!model.canRedo)
        .accessibilityLabel(Text("Redo"))
    }

    private var keepKey: some View {
        Button {
            model.keep()
        } label: {
            Image(systemName: "bookmark")
        }
        .accessibilityLabel(Text("Keep in My Designs"))
    }

    private var shareKey: some View {
        Button {
            model.sheet = .share
        } label: {
            Image(systemName: "square.and.arrow.up")
        }
        .accessibilityLabel(Text("Share"))
    }

    // MARK: Sheets

    @ViewBuilder
    private func sheet(_ kind: SheetKind) -> some View {
        switch kind {
        case .shapes:
            ShapePicker(model: model)
        case .fonts:
            FontPicker(model: model)
        case .addLayer:
            AddLayerSheet(model: model)
        case .layer:
            LayerSheet(model: model)
        case .share:
            ShareSheet(model: model)
        }
    }
}
