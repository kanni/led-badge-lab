import SwiftUI

/// Wide keys, two in a row: the way from one screen to the screens behind it.
struct PanelBoard<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        let column = GridItem(.flexible(minimum: 60), spacing: Panel.keySpacing)
        LazyVGrid(columns: [column, column], spacing: Panel.keySpacing) {
            content
        }
    }
}

/// The lettering of a key that opens a further screen: a symbol, a name, and what is set there in lit letters.
/// The label of a navigation link with `PanelKeyStyle`.
struct BoardKeyLabel: View {
    let title: String
    let detail: String
    let symbol: String
    @Environment(\.ledTint) private var tint

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Panel.label)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title.uppercased())
                    .font(Panel.text(11))
                    .foregroundStyle(Panel.label)
                Text(detail.uppercased())
                    .font(Panel.mono(9.5))
                    .foregroundStyle(Panel.lit(tint))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Panel.dim)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 10)
        .frame(height: 60)
    }
}

/// A key that shows a small picture of what it sets, with the name below it.
struct PictureKey: View {
    let title: String
    /// As VoiceOver says it.
    let name: String
    let frame: Frame?
    let isLit: Bool
    let action: () -> Void
    @Environment(\.ledTint) private var tint

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                LEDThumbnail(frame: frame)
                Text(title)
                    .font(Panel.text(10.5))
                    .foregroundStyle(isLit ? Panel.lit(tint) : Panel.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 6)
            .padding(.top, 6)
            .padding(.bottom, 10)
        }
        .buttonStyle(PanelKeyStyle(isLit: isLit))
        .accessibilityLabel(Text(name))
        .accessibilityAddTraits(isLit ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Text(name)
        }
    }
}
