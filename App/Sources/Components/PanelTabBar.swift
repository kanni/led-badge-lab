import SwiftUI

/// One tab of `PanelTabBar`.
struct PanelTab: Identifiable {
    let id: String
    let title: String
    /// An SF Symbol. The selected tab shows its filled form where there is one.
    let symbol: String
    let isSelected: Bool
    /// Why the tab can not open now. Empty when it can. The tab is dim then, but a tap still reports it.
    var obstacle = ""
}

/// The sizes of the tab bar. A phone on its side gets the low set.
struct PanelTabBarMetrics {
    let isCompact: Bool

    var height: CGFloat { isCompact ? 46 : 54 }
    var keyWidth: CGFloat { 116 }
    var keyHeight: CGFloat { isCompact ? 44 : 58 }
    /// How far the middle key stands above the bar.
    var rise: CGFloat { isCompact ? 8 : 16 }
    /// The collar around the middle key.
    var collar: CGFloat { 4 }
    /// What the middle key and its collar cover of the screen above the bar.
    var keyRoom: CGFloat { rise + collar }
    /// On a wide screen the tabs stay near the middle key.
    var widestTab: CGFloat { 136 }

    /// The panel's colour, a little darker.
    static let background = Color(red: 0.057, green: 0.061, blue: 0.073)
}

/// The bar at the bottom of the app: tabs with a symbol above a name, and one raised key in their middle.
/// It belongs at the bottom edge of the window, and its colour goes on under the home indicator.
struct PanelTabBar<MainKey: View>: View {
    let tabs: [PanelTab]
    let isCompact: Bool
    let onTap: (String) -> Void
    let mainKey: MainKey

    init(tabs: [PanelTab], isCompact: Bool = false, onTap: @escaping (String) -> Void,
         @ViewBuilder mainKey: () -> MainKey) {
        self.tabs = tabs
        self.isCompact = isCompact
        self.onTap = onTap
        self.mainKey = mainKey()
    }

    private var metrics: PanelTabBarMetrics { PanelTabBarMetrics(isCompact: isCompact) }

    var body: some View {
        let split: Int = (tabs.count + 1) / 2
        let left: [PanelTab] = Array(tabs.prefix(split))
        let right: [PanelTab] = Array(tabs.dropFirst(split))
        HStack(spacing: 0) {
            side(left, alignment: .trailing)
            slot
            side(right, alignment: .leading)
        }
        .frame(height: metrics.height)
        .frame(maxWidth: .infinity)
        .background(alignment: .top) {
            PanelLine()
                .ignoresSafeArea(edges: .horizontal)
        }
        .background(PanelTabBarMetrics.background, ignoresSafeAreaEdges: .all)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Tab Bar"))
    }

    /// The tabs on one side of the middle key. Both sides are equally wide, so that the key is in the middle.
    private func side(_ tabs: [PanelTab], alignment: Alignment) -> some View {
        HStack(spacing: 0) {
            ForEach(tabs) { tab in
                PanelTabItem(tab: tab, isCompact: isCompact) {
                    onTap(tab.id)
                }
                .frame(maxWidth: metrics.widestTab)
            }
        }
        .frame(maxWidth: .infinity, alignment: alignment)
    }

    /// The middle key in its collar. It is higher than the bar and stands out at the top.
    private var slot: some View {
        let below: CGFloat = metrics.height + metrics.rise - metrics.keyHeight
        return mainKey
            .frame(width: metrics.keyWidth, height: metrics.keyHeight)
            .background {
                PanelKeyCollar()
                    .padding(-metrics.collar)
            }
            .padding(.bottom, below)
            .frame(height: metrics.height, alignment: .bottom)
            .padding(.horizontal, metrics.collar)
    }
}

/// A symbol with its name, without a key face.
private struct PanelTabItem: View {
    let tab: PanelTab
    let isCompact: Bool
    let action: () -> Void
    @Environment(\.ledTint) private var tint

    private var ink: Color {
        if tab.isSelected { return Panel.lit(tint) }
        return tab.obstacle.isEmpty ? Panel.label.opacity(0.68) : Panel.dim.opacity(0.65)
    }

    var body: some View {
        Button(action: action) {
            label
                .foregroundStyle(ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(tab.title))
        .accessibilityHint(Text(tab.obstacle))
        .accessibilityAddTraits(tab.isSelected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Label(tab.title, systemImage: tab.symbol)
        }
    }

    @ViewBuilder
    private var label: some View {
        if isCompact {
            HStack(spacing: 6) {
                symbol(size: 17)
                name(size: 11)
            }
        } else {
            VStack(spacing: 3) {
                symbol(size: 20)
                    .frame(height: 24)
                name(size: 10)
            }
        }
    }

    private func symbol(size: CGFloat) -> some View {
        Image(systemName: tab.symbol)
            .symbolVariant(tab.isSelected ? .fill : .none)
            .font(.system(size: size, weight: .medium))
    }

    private func name(size: CGFloat) -> some View {
        Text(tab.title)
            .font(Panel.text(size, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

/// The raised collar of the bar around the middle key, and the dark gap the key sits in.
private struct PanelKeyCollar: View {
    private var edge: LinearGradient {
        LinearGradient(colors: [Color.white.opacity(0.2), Color.white.opacity(0.03)], startPoint: .top, endPoint: .bottom)
    }

    var body: some View {
        let outer = RoundedRectangle(cornerRadius: 13, style: .continuous)
        ZStack {
            outer
                .fill(PanelTabBarMetrics.background)
            outer
                .strokeBorder(edge, lineWidth: 1)
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.black.opacity(0.9))
                .padding(2)
        }
        .accessibilityHidden(true)
    }
}

private struct TabKeyRiseKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    /// What the middle key of the tab bar covers at the bottom of a screen, in points. Zero where there is no bar.
    var tabKeyRise: CGFloat {
        get { self[TabKeyRiseKey.self] }
        set { self[TabKeyRiseKey.self] = newValue }
    }
}

private struct TabKeyRoom: ViewModifier {
    @Environment(\.tabKeyRise) private var rise

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear
                    .frame(height: rise)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}

extension View {
    /// Keeps the end of a screen clear of the middle key of the tab bar. What scrolls still passes behind the key.
    /// `panelRoot` and `panelScreen` do this already.
    func tabKeyRoom() -> some View {
        modifier(TabKeyRoom())
    }
}
