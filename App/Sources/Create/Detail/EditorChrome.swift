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

/// Keeps the live badge at the top and the send key at the bottom of a screen while its controls scroll.
private struct EditorChrome: ViewModifier {
    let model: LabModel
    let showsSendBar: Bool
    let showsHint: Bool
    @Environment(\.showsChrome) private var showsChrome
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        if showsChrome {
            content
                .safeAreaInset(edge: .top, spacing: 0) {
                    top
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if showsSendBar {
                        bottom
                    }
                }
        } else {
            content
        }
    }

    private var top: some View {
        VStack(spacing: 0) {
            PreviewPanel(model: model, isActive: scenePhase == .active)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            PanelLine()
        }
        .background(Panel.background)
    }

    /// What is happening, and the one key that sends, as on the main screen.
    private var bottom: some View {
        VStack(spacing: 0) {
            PanelLine()
            StatusLine(model: model, showsHint: showsHint)
                .padding(.horizontal, 12)
                .padding(.top, 6)
                .padding(.bottom, 4)
            SendKey(model: model)
                .frame(height: 50)
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
        }
        .background(Panel.background)
    }
}

extension View {
    func editorChrome(_ model: LabModel, showsSendBar: Bool = true, showsHint: Bool = false) -> some View {
        modifier(EditorChrome(model: model, showsSendBar: showsSendBar, showsHint: showsHint))
    }
}
