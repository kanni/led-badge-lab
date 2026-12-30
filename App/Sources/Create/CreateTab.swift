import SwiftUI

/// The Create tab: the badge with the layers in a drawer behind it, and the instrument of the layer being edited.
/// The screens with every setting are pushed onto it.
///
/// On a wide screen the badge and the display stay on the left, beside whatever is pushed.
struct CreateTab: View {
    @Bindable var model: LabModel
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// What the knobs tell the display. Kept here, because on a wide screen the two are in different panes.
    @State private var state = PanelState()

    init(model: LabModel) {
        _model = Bindable(wrappedValue: model)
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
                    .tabKeyRoom()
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
                .panelRoot()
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

    // MARK: Sheets

    @ViewBuilder
    private func sheet(_ kind: SheetKind) -> some View {
        switch kind {
        case .shapes:
            ShapePicker(model: model)
        case .fonts:
            FontPicker(model: model)
        case .share:
            ShareSheet(model: model)
        }
    }
}
