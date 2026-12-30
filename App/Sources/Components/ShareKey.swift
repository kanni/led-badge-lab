import SwiftUI

/// A key that opens the system's share sheet for one thing. Drawn like every other key of the panel.
struct PanelShareKey<Item: Transferable>: View {
    /// As the key letters it.
    let title: String
    /// As VoiceOver says it.
    let name: String
    let item: Item
    /// The name the share sheet shows for the thing.
    let preview: String

    var body: some View {
        // A share link is not a button, so it draws the key cap itself.
        ShareLink(item: item, preview: SharePreview(preview)) {
            HStack(spacing: 5) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 13, weight: .bold))
                    .accessibilityHidden(true)
                Text(title)
                    .font(Panel.text(11))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(Panel.label)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(PanelKeyFace())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(name))
        .accessibilityShowsLargeContentViewer {
            Text(name)
        }
    }
}
