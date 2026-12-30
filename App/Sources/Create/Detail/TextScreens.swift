import SwiftUI

/// The details of a text: the text itself with its line breaks, and how it is set.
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
        Form {
            PanelSection("Text", note: textNote(x)) {
                field
            }
            PanelSection {
                if x.pixelFont.isTiny {
                    layout(x)
                }
                Toggle("Double Width", isOn: Binding(get: { x.wide }, set: { v in
                    model.edit(named: "Change Width") { $0.x.wide = v }
                }))
                ValueSlider(model, TextSettings.gaps, id: "x.gap", value: Double(x.gap), text: "+\(x.gap)") { $0.x.gap = Int($1) }
                Toggle("Swap Light and Dark", isOn: Binding(get: { x.inv }, set: { v in
                    model.edit(named: "Swap Light and Dark") { $0.x.inv = v }
                }))
            }
        }
        .panelForm()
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
            return "Two lines use capitals only. Start a new line in the text to choose where it breaks."
        }
        if x.move == .scroll {
            return "The badge scrolls the text itself. Its speed can differ a little from the preview."
        }
        return ""
    }

    private var field: some View {
        TextField("Your text", text: $draft, axis: .vertical)
            .lineLimit(1...4)
            .focused($isTyping)
            .accessibilityLabel("Text")
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { isTyping = false }
                }
            }
    }

    private func layout(_ x: TextSettings) -> some View {
        Picker("Layout", selection: Binding(get: { x.fit }, set: { v in
            model.edit(named: "Change Layout") { $0.x.fit = v }
        })) {
            ForEach(TextFit.allCases, id: \.self) { fit in
                Text(fit.name).tag(fit)
            }
        }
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
