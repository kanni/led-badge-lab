import SwiftUI

/// A sheet in the look of the panel: its title, a DONE key, and the content below a dark line.
/// Every sheet of the app is one of these, so that they open, look and close alike.
struct PanelSheet<Content: View>: View {
    /// As the panel letters it, such as "LAYER".
    let title: String
    /// As VoiceOver says it, such as "Layer".
    let name: String
    let detents: Set<PresentationDetent>
    let content: Content
    @Environment(\.dismiss) private var dismiss

    init(title: String, name: String, detents: Set<PresentationDetent> = [.large], @ViewBuilder content: () -> Content) {
        self.title = title
        self.name = name
        self.detents = detents
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .frame(height: 40)
                .padding(.horizontal, 10)
                .padding(.top, 18)
                .padding(.bottom, 8)
            PanelLine()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background(Panel.background.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .presentationDetents(detents)
        .presentationDragIndicator(.visible)
        .presentationBackground(Panel.background)
    }

    private var header: some View {
        HStack(spacing: Panel.keySpacing) {
            Text(title)
                .font(Panel.text(12))
                .foregroundStyle(Panel.label)
                .lineLimit(1)
                .accessibilityLabel(Text(name))
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 4)
            PanelActionKey(title: "DONE", name: "Done") {
                dismiss()
            }
            .frame(width: 64)
        }
    }
}

/// The dark line between the part of a screen that stays and the part that scrolls.
struct PanelLine: View {
    var body: some View {
        Rectangle()
            .fill(Color.black.opacity(0.6))
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

/// A screen with a title bar in the look of the panel: the system's bar with its back button,
/// on the dark panel in light and dark mode alike.
private struct PanelScreenLook: ViewModifier {
    let title: String

    func body(content: Content) -> some View {
        content
            .background(Panel.background.ignoresSafeArea())
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Panel.background, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            #endif
            .environment(\.colorScheme, .dark)
    }
}

extension View {
    /// Gives a screen inside a navigation stack the panel's background and a title bar.
    func panelScreen(_ title: String) -> some View {
        modifier(PanelScreenLook(title: title))
    }
}
