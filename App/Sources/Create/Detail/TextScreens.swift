import SwiftUI

/// The details of a text: the text itself on a large glass, where return starts a new line.
/// How it looks and moves is on the main panel.
struct TextDetailsScreen: View {
    let model: LabModel
    @State private var draft: String
    @FocusState private var isTyping: Bool

    init(model: LabModel) {
        self.model = model
        _draft = State(initialValue: model.design.x.text)
    }

    var body: some View {
        let x = model.design.x
        PanelScroll {
            PanelGroup("Text", note: textNote(x)) {
                PanelTextArea(prompt: "Type your text", name: "Text", text: $draft, lines: 3...8, size: 20,
                              isFocused: $isTyping)
            } accessory: {
                count(x)
            }
        }
        .panelScreen("Details")
        .editorChrome(model, showsSendBar: !isTyping)
        .onChange(of: draft) { _, text in
            let tidy = TextSettings.tidy(text)
            if tidy != text { draft = tidy }
            if tidy != model.design.x.text { model.setText(tidy) }
        }
        .onChange(of: x.text) { _, text in
            // Undo, or another design, changed the text from outside.
            if text != draft { draft = text }
        }
    }

    private func textNote(_ x: TextSettings) -> String {
        if x.usedFit == .two {
            return "Two lines use capitals only. Start a new line to choose where the text breaks."
        }
        if x.move == .scroll {
            return "The badge scrolls the text itself. Its speed can differ a little from the preview."
        }
        return ""
    }

    /// How much of the longest text is used.
    private func count(_ x: TextSettings) -> some View {
        Text("\(x.text.count)/\(TextSettings.maxLength)")
            .font(Panel.mono(10))
            .foregroundStyle(Panel.dim)
            .padding(.trailing, 4)
            .accessibilityLabel(Text("\(x.text.count) of \(TextSettings.maxLength) characters"))
    }
}

/// A text that comes with the app, such as the notices that licences ask for, to read and to copy.
struct LicenseScreen: View {
    let title: String
    /// The name of the text file in the app, without its ending.
    let resource: String

    /// The text of a file in the app. Empty if the app does not have it.
    static func text(of resource: String) -> String {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "txt") else { return "" }
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }

    var body: some View {
        ScrollView {
            Text(LicenseScreen.text(of: resource))
                .font(.caption2.monospaced())
                .foregroundStyle(Panel.label)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .panelScreen(title)
    }
}

/// The notices that the fonts' licences ask for.
struct FontLicensesScreen: View {
    var body: some View {
        LicenseScreen(title: "Font Licenses", resource: "FontLicenses")
    }
}
