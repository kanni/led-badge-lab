import SwiftUI

private struct ShowsChromeKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// True when each screen carries the preview and the status line itself.
    /// False on wide screens, where they sit beside the controls.
    var showsChrome: Bool {
        get { self[ShowsChromeKey.self] }
        set { self[ShowsChromeKey.self] = newValue }
    }
}

/// Keeps the live badge at the top and the status line at the bottom of a screen while its controls scroll.
/// The title bar of `panelScreen` comes above the badge, whichever of the two modifiers is applied first.
private struct EditorChrome: ViewModifier {
    let model: LabModel
    let showsStatus: Bool
    let showsHint: Bool
    @Environment(\.showsChrome) private var showsChrome
    @Environment(\.isInPanelScreen) private var isInPanelScreen

    private var bars: PinnedBars? {
        guard showsChrome else { return nil }
        let status: AnyView? = showsStatus ? AnyView(ChromeStatus(model: model, showsHint: showsHint)) : nil
        return PinnedBars(top: AnyView(ChromeBadge(model: model)), bottom: status)
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if isInPanelScreen {
            content
                .safeAreaInset(edge: .top, spacing: 0) {
                    if let bars = bars {
                        bars.top
                    }
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if let bottom = bars?.bottom {
                        bottom
                    }
                }
        } else {
            // The title bar is inside of this modifier. It takes the bars and puts them below itself.
            content
                .environment(\.pinnedBars, bars)
        }
    }
}

private struct ChromeBadge: View {
    let model: LabModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 0) {
            PreviewPanel(model: model, isActive: scenePhase == .active)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            PanelLine()
        }
        .background(Panel.background)
    }
}

/// What is happening, as on the main screen.
private struct ChromeStatus: View {
    let model: LabModel
    let showsHint: Bool

    var body: some View {
        VStack(spacing: 0) {
            PanelLine()
            StatusLine(model: model, showsHint: showsHint)
                .padding(.horizontal, 12)
                .padding(.top, 6)
                .padding(.bottom, 4)
        }
        .background(Panel.background, ignoresSafeAreaEdges: .all)
    }
}

extension View {
    /// `showsSendBar` is false while something is typed: the status line makes room then.
    func editorChrome(_ model: LabModel, showsSendBar: Bool = true, showsHint: Bool = false) -> some View {
        modifier(EditorChrome(model: model, showsStatus: showsSendBar, showsHint: showsHint))
    }
}
