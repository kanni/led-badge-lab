import SwiftUI

/// A key with its name, a lamp above it and its state in words below, so that on and off never rest on colour alone.
struct LampKey: View {
    let title: String
    let detail: String
    let isOn: Bool
    /// A key that steps through several states says so to VoiceOver.
    var isStepped = false
    let action: () -> Void
    @Environment(\.ledTint) private var tint

    var body: some View {
        let hint: String = isStepped ? "Steps to the next setting" : ""
        Button(action: action) {
            VStack(spacing: 3) {
                PanelLamp(isOn: isOn)
                Text(title)
                    .font(Panel.text(9.5))
                    .foregroundStyle(Panel.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(detail)
                    .font(Panel.mono(8.5))
                    .foregroundStyle(isOn ? Panel.lit(tint) : Panel.dim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(.horizontal, 2)
        }
        .buttonStyle(PanelKeyStyle(isLit: isOn))
        .accessibilityLabel(Text(title.capitalized))
        .accessibilityValue(Text(detail.capitalized))
        .accessibilityHint(Text(hint))
        .accessibilityShowsLargeContentViewer {
            Text(title + " " + detail)
        }
    }
}
