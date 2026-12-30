import SwiftUI

/// What the flasher's window needs beyond the panel's components, which it shares with the iOS app.
enum FlasherLook {
    /// The red of a message about something that went wrong. Lighter than the red LED, so that it reads on the panel.
    static let warning = Color(red: 1, green: 0.47, blue: 0.42)
    /// The space between the edge of the window and its content.
    static let margin: CGFloat = 16
}

/// One sentence about what is happening, in the small lettering of the panel.
struct StatusLine: View {
    let text: String
    var color = Panel.dim

    var body: some View {
        Text(text)
            .font(Panel.text(11, weight: .regular))
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// One fact in a group: its name in the panel's lettering on the left, and its value on the right.
struct FactRow<Value: View>: View {
    let title: String
    let value: Value

    init(_ title: String, @ViewBuilder value: () -> Value) {
        self.title = title
        self.value = value()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title.uppercased())
                .font(Panel.text(10))
                .foregroundStyle(Panel.dim)
                .accessibilityLabel(Text(title))
            Spacer(minLength: 0)
            value
                .font(Panel.mono(11, weight: .medium))
                .foregroundStyle(Panel.label)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}
