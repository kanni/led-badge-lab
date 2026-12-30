import SwiftUI

/// One line of text to type, in the lettering of a read-out on black glass.
struct PanelTextField: View {
    /// What the field is for. Shown while it is empty, and said by VoiceOver.
    let name: String
    @Binding var text: String
    /// Called when return is pressed.
    let onCommit: () -> Void
    @Environment(\.ledTint) private var tint

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Panel.corner, style: .continuous)
        TextField(name, text: $text)
            .font(Panel.mono(15, weight: .medium))
            .foregroundStyle(Panel.lit(tint))
            .tint(Panel.lit(tint))
            .autocorrectionDisabled()
            .submitLabel(.done)
            .onSubmit(onCommit)
            .padding(.horizontal, 10)
            .frame(maxHeight: .infinity)
            .background(Panel.glass, in: shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.12), lineWidth: 1) }
            .accessibilityLabel(Text(name))
    }
}

/// Several lines of text to type, on the same glass. It grows with the text, and the keyboard gets a Done key,
/// because return starts a new line.
struct PanelTextArea: View {
    /// Shown while it is empty.
    let prompt: String
    /// As VoiceOver says it.
    let name: String
    @Binding var text: String
    let lines: ClosedRange<Int>
    var size: CGFloat = 15
    let isFocused: FocusState<Bool>.Binding
    @Environment(\.ledTint) private var tint

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Panel.corner, style: .continuous)
        let hint: Text = Text(prompt).foregroundColor(Panel.dim)
        TextField(name, text: $text, prompt: hint, axis: .vertical)
            .lineLimit(lines)
            .font(Panel.mono(size, weight: .medium))
            .foregroundStyle(Panel.lit(tint))
            .tint(Panel.lit(tint))
            .focused(isFocused)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(Panel.glass, in: shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.12), lineWidth: 1) }
            .accessibilityLabel(Text(name))
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { isFocused.wrappedValue = false }
                }
            }
    }
}

/// How the panel writes numbers.
enum ValueText {
    static func plain(_ v: Double) -> String { Editing.number(v) }
    static func degrees(_ v: Double) -> String { Editing.number(v) + "°" }
    static func percent(_ v: Double) -> String { "\(Int(JS.round(v)))%" }
}
