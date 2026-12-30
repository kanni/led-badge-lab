import SwiftUI

/// The title bar of a screen that was opened from another one: a key to go back, the title, and room for more keys.
/// Give those keys a width; their height comes from the bar.
struct PanelTopBar<Trailing: View>: View {
    let title: String
    let trailing: Trailing

    init(title: String, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.trailing = trailing()
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Panel.keySpacing) {
                PanelBackKey()
                    .frame(width: 52)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(title.uppercased())
                    .font(Panel.text(12))
                    .kerning(0.8)
                    .foregroundStyle(Panel.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityLabel(Text(title))
                    .accessibilityAddTraits(.isHeader)
                    .layoutPriority(1)
                HStack(spacing: Panel.keySpacing) {
                    trailing
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(height: 40)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            PanelLine()
        }
        .background(Panel.background, ignoresSafeAreaEdges: .all)
    }
}

/// A view of its own, so that only the key follows what `dismiss` depends on.
private struct PanelBackKey: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PanelActionKey(title: "", name: "Back", symbol: "chevron.left") {
            dismiss()
        }
    }
}

/// What stays in place at the top and the bottom of a screen while the rest scrolls.
struct PinnedBars {
    let top: AnyView
    let bottom: AnyView?
}

private struct PinnedBarsKey: EnvironmentKey {
    static let defaultValue: PinnedBars? = nil
}

private struct IsInPanelScreenKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Bars that a modifier outside of `panelScreen` hands to it, so that they come below its title bar.
    var pinnedBars: PinnedBars? {
        get { self[PinnedBarsKey.self] }
        set { self[PinnedBarsKey.self] = newValue }
    }

    /// True inside of `panelScreen`: the title bar is already above.
    var isInPanelScreen: Bool {
        get { self[IsInPanelScreenKey.self] }
        set { self[IsInPanelScreenKey.self] = newValue }
    }
}

private struct PanelScreenLook: ViewModifier {
    let title: String
    let trailing: AnyView
    @Environment(\.pinnedBars) private var pinned

    func body(content: Content) -> some View {
        content
            .environment(\.isInPanelScreen, true)
            .environment(\.pinnedBars, nil)
            .background(Panel.background.ignoresSafeArea())
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    PanelTopBar(title: title) {
                        trailing
                    }
                    if let bars = pinned {
                        bars.top
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let bottom = pinned?.bottom {
                    bottom
                }
            }
            .tabKeyRoom()
            .navigationTitle(title)
            .toolbar(.hidden, for: .navigationBar)
            .environment(\.colorScheme, .dark)
    }
}

private struct PanelRootLook: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Panel.background.ignoresSafeArea())
            .tabKeyRoom()
            .toolbar(.hidden, for: .navigationBar)
            .environment(\.colorScheme, .dark)
    }
}

extension View {
    /// Gives a screen that is pushed on a navigation stack the panel's background and its title bar with a back key.
    func panelScreen(_ title: String) -> some View {
        modifier(PanelScreenLook(title: title, trailing: AnyView(EmptyView())))
    }

    /// The same with keys at the end of the title bar. Each of them needs a width.
    func panelScreen<Trailing: View>(_ title: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        modifier(PanelScreenLook(title: title, trailing: AnyView(trailing())))
    }

    /// Gives the first screen of a navigation stack the panel's background. It has no title bar.
    func panelRoot() -> some View {
        modifier(PanelRootLook())
    }
}
