import SwiftUI

/// The first screen's controls for text: what it says, its font and how it moves.
struct TextSections: View {
    let model: LabModel
    var isTyping: FocusState<Bool>.Binding
    @State private var draft: String

    init(model: LabModel, isTyping: FocusState<Bool>.Binding) {
        self.model = model
        self.isTyping = isTyping
        _draft = State(initialValue: model.design.x.text)
    }

    var body: some View {
        let x = model.design.x
        Section {
            TextField("Your text", text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .focused(isTyping)
                .accessibilityLabel("Text")
                .toolbar {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Done") { isTyping.wrappedValue = false }
                    }
                }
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

        Section {
            Button {
                model.sheet = .fonts
            } label: {
                LabeledContent {
                    HStack(spacing: 6) {
                        Text(x.pixelFont.name)
                        Image(systemName: "chevron.up.chevron.down")
                            .imageScale(.small)
                    }
                    .foregroundStyle(Color.secondary)
                } label: {
                    Text("Font")
                        .foregroundStyle(Color.primary)
                }
            }
            if x.pixelFont.isTiny {
                Picker("Layout", selection: Binding(get: { x.fit }, set: { v in
                    model.edit(named: "Change Layout") { $0.x.fit = v }
                })) {
                    ForEach(TextFit.allCases, id: \.self) { fit in
                        Text(fit.name).tag(fit)
                    }
                }
            }
            Picker("Movement", selection: Binding(get: { x.move }, set: { v in
                model.edit(named: "Change Movement") { Editing.setMove(&$0.x, v) }
            })) {
                ForEach(TextMove.allCases, id: \.self) { move in
                    Text(move.name).tag(move)
                }
            }
            if x.move != .still {
                PaceSlider(model: model)
            }
        } footer: {
            if x.usedFit == .two {
                Text("Two lines use capitals only. Start a new line in the text to choose where it breaks.")
            } else if x.move == .scroll {
                Text("The badge scrolls the text itself. Its speed can differ a little from the preview.")
            }
        }
    }
}

/// The second step for text.
struct TextAdjustScreen: View {
    let model: LabModel

    var body: some View {
        let x = model.design.x
        Form {
            Section {
                Toggle("Double Width", isOn: Binding(get: { x.wide }, set: { v in
                    model.edit(named: "Change Width") { $0.x.wide = v }
                }))
                ValueSlider(model, TextSettings.gaps, id: "x.gap", value: Double(x.gap), text: "+\(x.gap)") { $0.x.gap = Int($1) }
                Toggle("Swap Light and Dark", isOn: Binding(get: { x.inv }, set: { v in
                    model.edit(named: "Swap Light and Dark") { $0.x.inv = v }
                }))
            }
        }
        .navigationTitle("Adjust")
        .navigationBarTitleDisplayMode(.inline)
        .editorChrome(model)
    }
}

/// All fonts, each showing the start of the user's own text.
struct FontsSheet: View {
    let model: LabModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let title = model.design.x.title
        let sample = title.isEmpty ? "Hello" : String(title.prefix(12))
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 144), spacing: 8)], alignment: .leading, spacing: 12) {
                    ForEach(PixelFont.Group.allCases, id: \.self) { group in
                        Section {
                            ForEach(PixelFont.all.filter { $0.group == group }, id: \.key) { font in
                                DesignTile(name: font.name,
                                           frame: model.thumbnails.frame(for: "font:\(font.key):\(sample)") {
                                               Thumbnails.fontDesign(font, text: sample)
                                           },
                                           isSelected: font.key == model.design.x.font) {
                                    model.setFont(font.key)
                                    dismiss()
                                }
                            }
                        } header: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(group.rawValue)
                                    .font(.headline)
                                if group == .tiny {
                                    Text("Small enough for two lines, or for double height.")
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.top, 8)
                        }
                    }
                }
                .padding()
                NavigationLink("Font Licenses") { FontLicensesScreen() }
                    .font(.footnote)
                    .padding(.bottom)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Font")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// The notices that the fonts' licences ask for.
struct FontLicensesScreen: View {
    private static let text: String = {
        guard let url = Bundle.main.url(forResource: "FontLicenses", withExtension: "txt") else { return "" }
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }()

    var body: some View {
        ScrollView {
            Text(Self.text)
                .font(.caption2.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .navigationTitle("Font Licenses")
        .navigationBarTitleDisplayMode(.inline)
    }
}
