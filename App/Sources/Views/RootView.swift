import SwiftUI

private struct ShowsChromeKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// True when each screen carries the preview and the send button itself.
    /// False on wide screens, where they sit beside the controls.
    var showsChrome: Bool {
        get { self[ShowsChromeKey.self] }
        set { self[ShowsChromeKey.self] = newValue }
    }
}

struct RootView: View {
    @Bindable var model: LabModel
    @ObservedObject private var sender: BadgeSender
    @Environment(\.undoManager) private var undoManager
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasAppeared = false
    /// What the knobs of the instrument panel tell its display, when the two sit side by side.
    @State private var panelState = PanelState()

    init(model: LabModel) {
        _model = Bindable(wrappedValue: model)
        _sender = ObservedObject(wrappedValue: model.send.sender)
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let wide = size.width >= 700 || (verticalSizeClass == .compact && size.width > size.height)
            Group {
                if wide {
                    HStack(spacing: 0) {
                        sidePane
                            .frame(width: min(max(size.width * 0.44, 300), 520))
                        Divider().ignoresSafeArea()
                        editor(wide: true)
                    }
                } else {
                    editor(wide: false)
                }
            }
            .environment(\.showsChrome, !wide)
        }
        .sheet(item: $model.sheet) { kind in
            switch kind {
            case .presets: PresetsSheet(model: model)
            case .shapes: ShapesSheet(model: model)
            case .fonts: FontsSheet(model: model)
            case .designs: DesignsSheet(model: model)
            case .settings: SettingsSheet(model: model)
            }
        }
        .sheet(isPresented: $sender.isChoosing, onDismiss: { sender.pickerDismissed() }) {
            BadgePickerView(sender: sender)
        }
        .environment(\.ledTint, model.ledTint) // After the sheets, so that they get it too.
        .onAppear {
            model.use(undoManager)
            if !hasAppeared {
                hasAppeared = true
                // With Reduce Motion the preview waits for its play button.
                if reduceMotion { model.setPlaying(false) }
            }
            #if DEBUG
            Demo.applyOrientation()
            #endif
        }
        .onChange(of: undoManager) { _, manager in model.use(manager) }
        .onChange(of: model.design.kind) { _, _ in
            // The screens that are open belong to the other kind of design.
            if !model.path.isEmpty { model.path = [] }
        }
        .sensoryFeedback(.success, trigger: model.send.successes)
        .sensoryFeedback(.error, trigger: model.send.failures)
        .sensoryFeedback(.success, trigger: model.noticeCount)
        .sensoryFeedback(trigger: model.selectedPreset?.id) { _, new in new == nil ? nil : .selection }
    }

    private func editor(wide: Bool) -> some View {
        NavigationStack(path: $model.path) {
            home(wide: wide)
                .navigationDestination(for: Route.self) { route in
                    destination(route)
                }
        }
    }

    /// A pattern is made on the instrument panel. 3D and text keep the earlier first screen for now.
    @ViewBuilder
    private func home(wide: Bool) -> some View {
        if model.design.kind != .pattern {
            HomeScreen(model: model)
        } else if wide {
            InstrumentControlsPane(model: model, state: panelState)
        } else {
            InstrumentScreen(model: model)
        }
    }

    /// Beside the controls on a wide screen: the badge with the display for a pattern, the preview alone otherwise.
    @ViewBuilder
    private var sidePane: some View {
        if model.design.kind == .pattern {
            InstrumentSidePane(model: model, state: panelState)
        } else {
            SidePane(model: model)
        }
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .adjust:
            switch model.design.kind {
            case .pattern: PatternAdjustScreen(model: model)
            case .solid: SolidAdjustScreen(model: model)
            case .text: TextAdjustScreen(model: model)
            }
        case .advanced:
            if model.design.isSolid { SolidAdvancedScreen(model: model) } else { PatternAdvancedScreen(model: model) }
        case .layer(let index): LayerScreen(model: model, index: index)
        case .output: OutputScreen(model: model)
        case .scope: ScopeScreen(model: model)
        case .space: SpaceScreen(model: model)
        case .time: TimeScreen(model: model)
        case .reference: ReferenceScreen()
        case .angle: AngleScreen(model: model)
        case .movement: MovementScreen(model: model)
        case .look: LookScreen(model: model)
        case .background: BackgroundScreen(model: model)
        }
    }
}

/// The preview and the send button beside the controls, on iPad and on an iPhone held sideways.
struct SidePane: View {
    let model: LabModel

    var body: some View {
        VStack(spacing: 0) {
            PreviewPanel(model: model)
                .padding([.horizontal, .top])
            SendBar(model: model)
            Spacer(minLength: 0)
        }
        .background(Color(.systemGroupedBackground))
    }
}

/// Keeps the preview at the top and the send button at the bottom of a screen while its controls scroll.
private struct EditorChrome: ViewModifier {
    let model: LabModel
    let showsSendBar: Bool
    let showsHint: Bool
    @Environment(\.showsChrome) private var showsChrome

    func body(content: Content) -> some View {
        if showsChrome {
            content
                .safeAreaInset(edge: .top, spacing: 0) {
                    PreviewPanel(model: model)
                        .padding(.horizontal)
                        .padding(.vertical, 8)
                        .background(.bar)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if showsSendBar {
                        SendBar(model: model, showsHint: showsHint)
                            .background(.bar)
                    }
                }
        } else {
            content
        }
    }
}

extension View {
    func editorChrome(_ model: LabModel, showsSendBar: Bool = true, showsHint: Bool = false) -> some View {
        modifier(EditorChrome(model: model, showsSendBar: showsSendBar, showsHint: showsHint))
    }
}
