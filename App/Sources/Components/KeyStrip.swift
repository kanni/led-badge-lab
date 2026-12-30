import SwiftUI

/// One key of a strip.
struct StripKey: Identifiable {
    let id: String
    /// As the key letters it.
    let title: String
    /// As VoiceOver says it.
    let name: String
}

/// A row of keys that scrolls sideways, of which one at most is lit. Each key is as wide as its name needs.
struct KeyStrip: View {
    let keys: [StripKey]
    /// The id of the lit key. Empty if none of them applies.
    let current: String
    let height: CGFloat
    let action: (String) -> Void
    @Environment(\.ledTint) private var tint

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Panel.keySpacing) {
                    ForEach(keys) { key in
                        keyView(key)
                            .id(key.id)
                    }
                }
            }
            .onChange(of: current) { _, id in
                guard !id.isEmpty else { return }
                withAnimation {
                    scroller.scrollTo(id, anchor: .center)
                }
            }
            .onAppear {
                if !current.isEmpty { scroller.scrollTo(current, anchor: .center) }
            }
        }
    }

    private func keyView(_ key: StripKey) -> some View {
        let isCurrent: Bool = key.id == current
        return Button {
            action(key.id)
        } label: {
            Text(key.title)
                .font(Panel.text(10.5))
                .foregroundStyle(isCurrent ? Panel.lit(tint) : Panel.label)
                .lineLimit(1)
                .padding(.horizontal, 12)
        }
        .buttonStyle(PanelKeyStyle(isLit: isCurrent))
        .frame(minWidth: 64)
        .fixedSize(horizontal: true, vertical: false)
        .frame(height: height)
        .accessibilityLabel(Text(key.name))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Text(key.name)
        }
    }
}
