import SwiftUI

/// A whole number on glass between two keys that step it down and up.
struct CountKeys: View {
    /// As the glass letters it.
    let title: String
    /// As VoiceOver says it.
    let name: String
    let value: Int
    let range: ClosedRange<Int>
    let action: (Int) -> Void
    @Environment(\.ledTint) private var tint

    var body: some View {
        HStack(spacing: Panel.keySpacing) {
            stepKey("arrowtriangle.left.fill", by: -1)
            display
            stepKey("arrowtriangle.right.fill", by: 1)
        }
        .frame(height: 48)
        .sensoryFeedback(.selection, trigger: value)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(name))
        .accessibilityValue(Text("\(value)"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(by: 1)
            case .decrement: step(by: -1)
            @unknown default: break
            }
        }
        .accessibilityShowsLargeContentViewer {
            Text("\(name) \(value)")
        }
    }

    private func step(by change: Int) {
        let next: Int = value + change
        guard range.contains(next) else { return }
        action(next)
    }

    private func stepKey(_ symbol: String, by change: Int) -> some View {
        PanelActionKey(title: "", name: name, symbol: symbol) {
            step(by: change)
        }
        .frame(width: 48)
        .disabled(!range.contains(value + change))
    }

    private var display: some View {
        let shape = RoundedRectangle(cornerRadius: Panel.corner, style: .continuous)
        return VStack(spacing: 1) {
            Text("\(value)")
                .font(Panel.mono(18))
                .foregroundStyle(Panel.lit(tint))
            Text(title)
                .font(Panel.mono(8, weight: .medium))
                .foregroundStyle(tint.color(0.6, white: 0.2))
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Panel.glass, in: shape)
        .overlay { shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1) }
    }
}
